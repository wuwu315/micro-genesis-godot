extends RefCounted
## 版本化存档/读档模块（P0-Core A4；P1-Eco v4；P1-Pop 可选 population；I3 显式迁移）。
##
## 格式：
##   - 文档：{"format": "micro-genesis-sim-save", "version": 1/2/3/4, "content_schema": 1,
##            "world": {cols, rows, tiles}, "time": {...}, "resources": {...}, "ids": {...},
##            "houses": [...], "structures": [...], "sites": [...], "persons": [...],
##            "logs": [...], "pending_toasts": [...], "rng": {...}, "scheduler": {...}}
##     version 1 = legacy 48×30（P0-Core 兼容）；version 2 = P0-World 6 区大世界，
##     额外含 mode/world_seed/world_config/biomes。
##     version 3 = P0-Data F1/E1 扩展状态（多势力/多聚落/种族/归属/区域领土等）；
##     额外含 factions/settlements、实体归属字段（race_id/settlement_id/faction_id）与
##     ids.next_faction_id/next_settlement_id。默认 legacy/大世界单势力单聚落且全员人类时
##     仍写 v1/v2（保持旧版本断言）；存在扩展状态才写 v3。
##     version 4 = P1 当前版本（大世界 + ecology 字段；Eco 或 Pop 显式启用时写 v4）；
##     仍包含 factions/settlements 与 big 字段。v4 必须带 ecology；缺 ecology 的 v4 被拒绝。
##     v4 可选顶层 population（Eco+Pop 时写出）；缺 population 的 v4 读入后 Pop 关闭。
##     写版本规则：Eco/Pop active → v4；否则 F1 扩展 → v3；否则 big → v2；否则 legacy → v1。
##     常量语义（E-R2-5）：VERSION=3 是“非生态写版本”，**不是**最大支持版本；
##     ECOLOGY_VERSION=4 才是 P1 当前版本/读上限（读档接受 1–4）。
##   - 文件：UTF-8 JSON；浮点用 {"$float": "8 字节 IEEE754 double 的 base64"}、超 2^53 整数用
##     {"$int": "十进制字符串"}、Vector2i 用 {"$vec2i": [x,y]} 包装，避免 JSON
##     数字精度丢失；读档时恢复为 int/float/Vector2i。
##   - 派生状态（house_map/structure_map/site_map）不入档，读档后由
##     rebuild_occupancy() 重建。
##
## 版本策略（E-R2-5 定稿，详见 docs/17 §9、docs/20 §8、docs/25 §7）：
##   - 默认读档不迁移、不自动启用 Eco/Pop：v1 保持 legacy/v1；v2/v3 大世界读入后仍非生态
##     （写回 v2/v3）；v4 eco-only 读入后 Pop 关闭；只有显式 migrate API/读档选项才升级到 v4。
##   - 显式迁移（I3）：Save.migrate_document(scratch, doc, options) / Sim.migrate_save_document；
##     v2/v3 大世界 → v4（默认 eco-only；population_systems=true 为 full）；v1、v3 legacy、v4
##     原样保留（校验后返回原档）。迁移在 scratch Sim 上进行：先按既有规则读档，再显式
##     enable_ecology()/enable_population() 后导出（期初建立，非历史重建；详见 docs/25 §7）。
##   - content_schema 必须与当前内容注册表一致，否则拒绝（内容 ID 稳定性由 A2 保证），
##     且不随存档版本递增（v4 仍为 1）。
##   - P1 命名流清理：任何读档都会移除存档 rng.streams 中不存在的 ecology/animals/
##     population/lifecycle 流，使旧档读入 Eco/Pop 运行时后重存签名与源档一致。
##   - world_config 已知字段类型校验：畸形类型 clean reject（存档校验失败：world_config.X …），
##     不触发脚本错误、不改当前状态。
##
## 读档流程：先完整校验并构造新对象，再替换 Sim 状态（校验失败不污染当前存档状态）。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const FactionModule = preload("res://scripts/sim/faction.gd")
const Ecology = preload("res://scripts/sim/ecology.gd")
const PopSystems = preload("res://scripts/sim/population_systems.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site

const FORMAT := "micro-genesis-sim-save"
## 非生态/P0 兼容写版本（legacy=1 / 默认大世界=2 / F1 扩展=3）；**不是**最大支持版本。
const VERSION := 3
## P1 当前版本/读上限：Eco-only 或 Eco+Pop 均写 4；读档接受 1–4。
const ECOLOGY_VERSION := 4
const BIG_VERSION := 2
const LEGACY_VERSION := 1
const SAFE_INT := 9007199254740991

const TOP_KEYS := [
	"format", "version", "content_schema", "world", "time", "resources", "ids",
	"houses", "structures", "sites", "persons", "logs", "pending_toasts", "rng", "scheduler",
]
const BIG_KEYS := ["mode", "world_seed", "world_config", "biomes"]


# ------------------------------------------------------------
# 构建存档文档（内存态；文件层再做精度安全编码）
# ------------------------------------------------------------

static func build_document(sim) -> Dictionary:
	var extended_state: bool = FactionModule.has_extended_state(sim)
	var eco_active: bool = Ecology.is_active(sim)
	var pop_active: bool = PopSystems.is_active(sim)
	# v4（生态）同时写 F1 归属字段与 factions/settlements；v3 语义保持。
	var extended_save: bool = extended_state or eco_active or pop_active
	var is_big: bool = sim.world_mode == "big"
	var version: int = VERSION
	if eco_active or pop_active:
		version = ECOLOGY_VERSION
	elif not extended_state:
		version = BIG_VERSION if is_big else LEGACY_VERSION
	var tiles_out: Array = []
	for y in range(sim.world.size()):
		var row_out: Array = []
		for x in range(sim.world[y].size()):
			var t: Tile = sim.world[y][x]
			row_out.append({
				"terrain": t.terrain,
				"berries": t.berries,
				"berry_cap": t.berry_cap,
				"bush": t.bush,
				"regrow": t.regrow,
				"wood_left": t.wood_left,
				"wood_cap": t.wood_cap,
				"wood_regrow": t.wood_regrow,
				"ore_kind": t.ore_kind,
				"ore": t.ore,
				"ore_cap": t.ore_cap,
			})
		tiles_out.append(row_out)

	var houses_out: Array = []
	for h in sim.houses:
		var hd: Dictionary = {"id": h.id, "hx": h.hx, "hy": h.hy, "owner_id": h.owner_id}
		if extended_save:
			hd["settlement_id"] = h.settlement_id
			hd["faction_id"] = h.faction_id
		houses_out.append(hd)

	var structures_out: Array = []
	for st in sim.structures:
		var sd: Dictionary = {"id": st.id, "hx": st.hx, "hy": st.hy, "kind": st.kind}
		if extended_save:
			sd["settlement_id"] = st.settlement_id
			sd["faction_id"] = st.faction_id
		structures_out.append(sd)

	var sites_out: Array = []
	for s in sim.sites:
		var sdoc: Dictionary = {
			"id": s.id, "hx": s.hx, "hy": s.hy, "owner_id": s.owner_id,
			"progress": s.progress, "kind": s.kind, "is_blueprint": s.is_blueprint,
			"wood_required": s.wood_required, "wood_paid": s.wood_paid,
			"wood_announced": s.wood_announced, "no_wood_logged": s.no_wood_logged,
		}
		if extended_save:
			sdoc["settlement_id"] = s.settlement_id
			sdoc["faction_id"] = s.faction_id
		sites_out.append(sdoc)

	var persons_out: Array = []
	for p in sim.persons:
		var path_out: Array = []
		for pt in p.path:
			path_out.append([pt.x, pt.y])
		var pdoc: Dictionary = {
			"id": p.id, "name": p.name, "alive": p.alive,
			"px": p.px, "py": p.py, "hunger": p.hunger, "energy": p.energy,
			"state": p.state, "path": path_out,
			"food_target": [p.food_target.x, p.food_target.y],
			"wood_target": [p.wood_target.x, p.wood_target.y],
			"held_wood": p.held_wood, "held_stone": p.held_stone, "held_iron": p.held_iron,
			"ore_kind": p.ore_kind,
			"ore_target": [p.ore_target.x, p.ore_target.y],
			"mine_id": p.mine_id, "home_id": p.home_id, "site_id": p.site_id,
			"target_house_id": p.target_house_id, "inside": p.inside,
			"idle_timer": p.idle_timer, "think_timer": p.think_timer,
			"bite_timer": p.bite_timer, "chop_timer": p.chop_timer, "mine_timer": p.mine_timer,
			"food_cooldown": p.food_cooldown,
			"last_food_log": p.last_food_log, "last_reserve_log": p.last_reserve_log,
			"last_ore_log": p.last_ore_log, "walk_phase": p.walk_phase,
			"starve_timer": p.starve_timer, "warned85": p.warned85, "warned100": p.warned100,
		}
		if extended_save:
			pdoc["race_id"] = p.race_id
			pdoc["settlement_id"] = p.settlement_id
			pdoc["faction_id"] = p.faction_id
		if pop_active:
			pdoc["pop"] = PopSystems.export_person(p)
		persons_out.append(pdoc)

	var doc: Dictionary = {
		"format": FORMAT,
		"version": version,
		"content_schema": Content.SCHEMA_VERSION,
		"world": {"cols": sim.cols, "rows": sim.rows, "tiles": tiles_out},
		"time": {"day": sim.day, "tod": sim.tod, "sim_time": sim.sim_time, "terrain_rev": sim.terrain_rev},
		"resources": {
			"wood": sim.wood, "stone": sim.stone, "iron": sim.iron, "knowledge": sim.knowledge,
			"era": sim.era, "researched_techs": sim.researched_techs.duplicate(),
			"current_research": sim.current_research, "research_progress": sim.research_progress,
			"total_berries": sim.total_berries,
		},
		"ids": {
			"next_house_id": sim.next_house_id, "next_structure_id": sim.next_structure_id,
			"next_site_id": sim.next_site_id, "next_person_id": sim.next_person_id,
			"name_cursor": sim.name_cursor,
		},
		"houses": houses_out,
		"structures": structures_out,
		"sites": sites_out,
		"persons": persons_out,
		"logs": sim.logs.duplicate(true),
		"pending_toasts": sim.pending_toasts.duplicate(true),
		"rng": sim._rngs.to_dict(),
		"scheduler": sim._scheduler.export_state(),
	}
	if extended_save:
		var ids_out: Dictionary = doc["ids"]
		ids_out["next_faction_id"] = sim.next_faction_id
		ids_out["next_settlement_id"] = sim.next_settlement_id
		var fstate: Dictionary = FactionModule.export_state(sim)
		doc["factions"] = fstate["factions"]
		doc["settlements"] = fstate["settlements"]
	if sim.world_mode == "big":
		doc["mode"] = "big"
		doc["world_seed"] = int(sim.world_seed)
		doc["world_config"] = sim.world_config.duplicate(true)
		doc["biomes"] = sim.biome_map.duplicate(true)
	if eco_active:
		doc["ecology"] = Ecology.export_state(sim)
	if pop_active:
		doc["population"] = PopSystems.export_state(sim)
	return doc


# ------------------------------------------------------------
# 读档应用（校验 + 重建；失败不修改 sim）
# ------------------------------------------------------------

static func apply_document(sim, doc: Dictionary) -> Dictionary:
	if not (doc is Dictionary):
		return _fail("存档顶层必须是对象。")
	if String(doc.get("format", "")) != FORMAT:
		return _fail("不是本游戏的模拟存档（format 不匹配）。")
	if not doc.has("version") or not _is_number(doc["version"]) or not _is_int_like(doc["version"]):
		return _fail("存档缺少有效的 version。")
	var version: int = int(doc["version"])
	if version > ECOLOGY_VERSION:
		return _fail("存档版本 %d 高于当前支持的 %d，无法读取。" % [version, ECOLOGY_VERSION])
	var eco_save: bool = version == ECOLOGY_VERSION
	if eco_save and (not doc.has("ecology") or not (doc["ecology"] is Dictionary)):
		# 兼容 P0 测试：缺 ecology 的 v4 仍被拒绝，且原因包含“高于”。
		return _fail("存档版本 4 高于当前非生态支持的 %d，且缺少 ecology 字段，无法读取。" % VERSION)
	if version < LEGACY_VERSION:
		# O-6（I3 批准）：清理过期文案；不再提“完整迁移见 I3”，0/负数版本视为无效版本。
		return _fail("存档版本 %d 无效（当前支持版本 %d–%d）。" % [version, LEGACY_VERSION, ECOLOGY_VERSION])
	var extended_save: bool = version >= VERSION and version <= ECOLOGY_VERSION
	var is_big_save: bool = version == BIG_VERSION
	if extended_save:
		if not doc.has("factions") or not doc.has("settlements"):
			return _fail("存档缺少字段：factions/settlements。")
		if not (doc["factions"] is Array) or not (doc["settlements"] is Array):
			return _fail("存档 factions/settlements 必须是数组。")
		if doc.has("mode"):
			if String(doc.get("mode", "")) != "big":
				return _fail("存档 mode 必须为 big。")
			is_big_save = true
	if eco_save:
		if String(doc.get("mode", "")) != "big":
			return _fail("v4 生态存档必须为 big 模式。")
		is_big_save = true
	if not doc.has("content_schema") or not _is_int_like(doc.get("content_schema", null)) or int(doc["content_schema"]) != Content.SCHEMA_VERSION:
		return _fail("存档内容数据版本与当前不一致（存档 %s，当前 %d）。" % [str(doc.get("content_schema", "?")), Content.SCHEMA_VERSION])
	for key in TOP_KEYS:
		if not doc.has(key):
			return _fail("存档缺少字段：%s。" % key)
	if is_big_save:
		for key in BIG_KEYS:
			if not doc.has(key):
				return _fail("大世界存档缺少字段：%s。" % key)
		if String(doc.get("mode", "")) != "big":
			return _fail("存档 mode 必须为 big。")
		if not (doc["world_config"] is Dictionary) or not (doc["biomes"] is Array):
			return _fail("大世界存档 world_config/biomes 类型无效。")
		if not _is_int_like(doc.get("world_seed", null)):
			return _fail("大世界存档 world_seed 必须为整数。")

	var errors: Array[String] = []
	var pop_parsed: Dictionary = {}
	# --- F-2（I3 批准）：大世界 world_config 已知字段类型校验，先于 ecology/pop 判定与归一化。
	# 畸形类型 clean reject（不触发 bool()/String() 脚本错误、不改 sim）；规范存档（含全部既有夹具）类型不变。
	if is_big_save:
		_validate_world_config_types(doc.get("world_config", null), errors)
		if not errors.is_empty():
			return _fail_validation(errors)
	# --- P1-Eco v4：先完整解析/校验 ecology 字段，再解析世界；失败不改 sim ---
	var eco_parsed: Dictionary = {}
	if eco_save:
		var ep: Dictionary = Ecology.parse_state(doc.get("ecology", null))
		if not bool(ep.get("ok", false)):
			var errs: Array = ep.get("errors", [])
			var shown: PackedStringArray = PackedStringArray(errs.slice(0, 6))
			return _fail("ecology 字段校验失败：" + "；".join(shown) + (("（共 %d 项）" % errs.size()) if errs.size() > 6 else ""))
		eco_parsed = ep["state"]

	# --- P1-Pop：v4 可选 population 块（仅生态/大世界 v4 支持）；先判定是否含 Pop 状态 ---
	var pop_save: bool = false
	if eco_save:
		var wc_peek: Variant = doc.get("world_config", null)
		var wc_flag: bool = false
		if wc_peek is Dictionary:
			# 类型安全：非 bool 的 population_systems 由 _validate_world_config_types 干净拒绝（不在此报脚本错误）。
			var ps_peek: Variant = (wc_peek as Dictionary).get("population_systems", false)
			wc_flag = typeof(ps_peek) == TYPE_BOOL and bool(ps_peek)
		pop_save = doc.has("population") or wc_flag
	elif doc.has("population"):
		return _fail("population 字段仅支持 v4 大世界生态存档（当前 version=%d）。" % version)
	if pop_save and not doc.has("population"):
		return _fail("world_config.population_systems=true 但存档缺少 population 字段。")

	# --- world ---
	var world_new: Array = []
	var world_v: Variant = doc["world"]
	if not (world_v is Dictionary):
		return _fail("存档 world 必须是对象。")
	var expected_cols: int = Cfg.COLS * 3 if is_big_save else Cfg.COLS
	var expected_rows: int = Cfg.ROWS * 2 if is_big_save else Cfg.ROWS
	if int(world_v.get("cols", -1)) != expected_cols or int(world_v.get("rows", -1)) != expected_rows:
		return _fail("存档地图尺寸与当前世界不匹配（需要 %d×%d）。" % [expected_cols, expected_rows])
	var rows_v: Variant = world_v.get("tiles", null)
	if not (rows_v is Array) or rows_v.size() != expected_rows:
		return _fail("存档 world.tiles 行数不匹配。")
	for y in range(expected_rows):
		var row_v: Variant = rows_v[y]
		if not (row_v is Array) or row_v.size() != expected_cols:
			return _fail("存档 world.tiles 第 %d 行列数不匹配。" % y)
		var row_new: Array = []
		for x in range(expected_cols):
			var td: Variant = row_v[x]
			if not (td is Dictionary):
				errors.append("world.tiles[%d][%d] 必须是对象" % [y, x])
				row_new.append(Tile.new())
				continue
			var terrain: String = _read_string(td, "terrain", "world.tiles[%d][%d]" % [y, x], errors)
			if not Content.TERRAIN_DEFS.has(terrain):
				errors.append("world.tiles[%d][%d].terrain 未知地形：%s" % [y, x, terrain])
			var t := Tile.new()
			t.terrain = terrain
			t.berries = _read_int(td, "berries", "world.tiles[%d][%d]" % [y, x], errors)
			t.berry_cap = _read_int(td, "berry_cap", "world.tiles[%d][%d]" % [y, x], errors)
			t.bush = _read_bool(td, "bush", "world.tiles[%d][%d]" % [y, x], errors)
			t.regrow = _read_float(td, "regrow", "world.tiles[%d][%d]" % [y, x], errors)
			t.wood_left = _read_int(td, "wood_left", "world.tiles[%d][%d]" % [y, x], errors)
			t.wood_cap = _read_int(td, "wood_cap", "world.tiles[%d][%d]" % [y, x], errors)
			t.wood_regrow = _read_float(td, "wood_regrow", "world.tiles[%d][%d]" % [y, x], errors)
			t.ore_kind = _read_string(td, "ore_kind", "world.tiles[%d][%d]" % [y, x], errors)
			if not ["", "stone", "iron"].has(t.ore_kind):
				errors.append("world.tiles[%d][%d].ore_kind 未知矿种：%s" % [y, x, t.ore_kind])
			t.ore = _read_int(td, "ore", "world.tiles[%d][%d]" % [y, x], errors)
			t.ore_cap = _read_int(td, "ore_cap", "world.tiles[%d][%d]" % [y, x], errors)
			row_new.append(t)
		world_new.append(row_new)

	# --- 大世界附加字段（version>=2）---
	var world_seed_new: int = 0
	var world_config_new: Dictionary = {}
	var biomes_new: Array = []
	if is_big_save:
		world_seed_new = int(doc["world_seed"])
		world_config_new = _normalize_world_config(doc["world_config"])
		# 非 v4 的旧档即使带有游离的 ecology 标记也不得半启用生态（必须恢复旧再生/旧档版本）；
		# 若原档已带该键则保留键并置 false，避免改变 P0 大世界存档签名（默认大世界写 ecology:false）。
		if not eco_save and world_config_new.has("ecology"):
			world_config_new["ecology"] = false
		var biomes_v: Array = doc["biomes"]
		if biomes_v.size() != expected_rows:
			errors.append("大世界 biomes 行数不匹配")
		else:
			for by in range(expected_rows):
				var brow_v: Variant = biomes_v[by]
				if not (brow_v is Array) or (brow_v as Array).size() != expected_cols:
					errors.append("大世界 biomes 第 %d 行列数不匹配" % by)
					biomes_new.append([])
					continue
				var brow_new: Array = []
				for bx in range(expected_cols):
					var bv: Variant = (brow_v as Array)[bx]
					if not (bv is String) or not Content.BIOME_DEFS.has(String(bv)):
						errors.append("大世界 biomes[%d][%d] 未知群系：%s" % [by, bx, str(bv)])
						brow_new.append("grassland")
					else:
						brow_new.append(String(bv))
				biomes_new.append(brow_new)

	# --- time / resources / ids ---
	var time_v: Variant = doc["time"]
	if not (time_v is Dictionary):
		return _fail("存档 time 必须是对象。")
	var day_new: int = _read_int(time_v, "day", "time", errors)
	var tod_new: float = _read_float(time_v, "tod", "time", errors)
	var sim_time_new: float = _read_float(time_v, "sim_time", "time", errors)
	var terrain_rev_new: int = _read_int(time_v, "terrain_rev", "time", errors)

	var res_v: Variant = doc["resources"]
	if not (res_v is Dictionary):
		return _fail("存档 resources 必须是对象。")
	var wood_new: int = _read_int(res_v, "wood", "resources", errors)
	var stone_new: int = _read_int(res_v, "stone", "resources", errors)
	var iron_new: int = _read_int(res_v, "iron", "resources", errors)
	var knowledge_new: float = _read_float(res_v, "knowledge", "resources", errors)
	var era_new: int = _read_int(res_v, "era", "resources", errors)
	if not Content.ERA_NAMES.has(era_new):
		errors.append("resources.era 超出时代定义：%d" % era_new)
	var researched_new: Array[String] = []
	var rt_v: Variant = res_v.get("researched_techs", null)
	if not (rt_v is Array):
		errors.append("resources.researched_techs 必须是数组")
	else:
		for id in rt_v:
			if not (id is String) or not Content.TECH_DEFS.has(id):
				errors.append("resources.researched_techs 含有未知科技：%s" % str(id))
				continue
			if researched_new.has(id):
				errors.append("resources.researched_techs 中科技重复：%s" % String(id))
				continue
			researched_new.append(String(id))
	var research_new: String = _read_string(res_v, "current_research", "resources", errors)
	if research_new != "" and not Content.TECH_DEFS.has(research_new):
		errors.append("resources.current_research 是未知科技：%s" % research_new)
	var progress_new: float = _read_float(res_v, "research_progress", "resources", errors)
	var berries_new: int = _read_int(res_v, "total_berries", "resources", errors)

	var ids_v: Variant = doc["ids"]
	if not (ids_v is Dictionary):
		return _fail("存档 ids 必须是对象。")
	var next_house_new: int = _read_int(ids_v, "next_house_id", "ids", errors)
	var next_structure_new: int = _read_int(ids_v, "next_structure_id", "ids", errors)
	var next_site_new: int = _read_int(ids_v, "next_site_id", "ids", errors)
	var next_person_new: int = _read_int(ids_v, "next_person_id", "ids", errors)
	var name_cursor_new: int = _read_int(ids_v, "name_cursor", "ids", errors)
	var next_faction_new: int = 2
	var next_settlement_new: int = 2
	var factions_new: Dictionary = {}
	var settlements_new: Dictionary = {}
	if extended_save:
		next_faction_new = _read_int(ids_v, "next_faction_id", "ids", errors)
		next_settlement_new = _read_int(ids_v, "next_settlement_id", "ids", errors)
		var fs: Dictionary = _parse_factions_and_settlements(doc, is_big_save, errors)
		factions_new = fs["factions"]
		settlements_new = fs["settlements"]
		if not factions_new.has(FactionModule.DEFAULT_FACTION_ID) or not settlements_new.has(FactionModule.DEFAULT_SETTLEMENT_ID):
			errors.append("factions/settlements 必须包含默认势力 1 与默认聚落 1")
		for fid_k in factions_new.keys():
			if next_faction_new <= int(fid_k):
				errors.append("ids.next_faction_id 必须大于已存在的势力 id")
		for sid_k in settlements_new.keys():
			if next_settlement_new <= int(sid_k):
				errors.append("ids.next_settlement_id 必须大于已存在的聚落 id")

	# --- houses ---
	var houses_new: Array[House] = []
	var house_by_id_new: Dictionary = {}
	if not (doc["houses"] is Array):
		return _fail("存档 houses 必须是数组。")
	for i in range(doc["houses"].size()):
		var hd: Variant = doc["houses"][i]
		if not (hd is Dictionary):
			errors.append("houses[%d] 必须是对象" % i)
			continue
		var h := House.new()
		h.id = _read_int(hd, "id", "houses[%d]" % i, errors)
		h.hx = _read_int(hd, "hx", "houses[%d]" % i, errors)
		h.hy = _read_int(hd, "hy", "houses[%d]" % i, errors)
		h.owner_id = _read_int(hd, "owner_id", "houses[%d]" % i, errors)
		if extended_save:
			h.settlement_id = _read_int(hd, "settlement_id", "houses[%d]" % i, errors)
			h.faction_id = _read_int(hd, "faction_id", "houses[%d]" % i, errors)
			_check_entity_affiliation(h.settlement_id, h.faction_id, settlements_new, "houses[%d]" % i, errors)
		if house_by_id_new.has(h.id):
			errors.append("houses 中 id 重复：%d" % h.id)
		house_by_id_new[h.id] = h
		houses_new.append(h)

	# --- structures ---
	var structures_new: Array[Structure] = []
	var structure_by_id_new: Dictionary = {}
	if not (doc["structures"] is Array):
		return _fail("存档 structures 必须是数组。")
	for i in range(doc["structures"].size()):
		var sd: Variant = doc["structures"][i]
		if not (sd is Dictionary):
			errors.append("structures[%d] 必须是对象" % i)
			continue
		var st := Structure.new()
		st.id = _read_int(sd, "id", "structures[%d]" % i, errors)
		st.hx = _read_int(sd, "hx", "structures[%d]" % i, errors)
		st.hy = _read_int(sd, "hy", "structures[%d]" % i, errors)
		st.kind = _read_string(sd, "kind", "structures[%d]" % i, errors)
		if not ["storehouse", "tower", "mine"].has(st.kind):
			errors.append("structures[%d].kind 未知建筑：%s" % [i, st.kind])
		if extended_save:
			st.settlement_id = _read_int(sd, "settlement_id", "structures[%d]" % i, errors)
			st.faction_id = _read_int(sd, "faction_id", "structures[%d]" % i, errors)
			_check_entity_affiliation(st.settlement_id, st.faction_id, settlements_new, "structures[%d]" % i, errors)
		if structure_by_id_new.has(st.id):
			errors.append("structures 中 id 重复：%d" % st.id)
		structure_by_id_new[st.id] = st
		structures_new.append(st)

	# --- sites ---
	var sites_new: Array[Site] = []
	var site_by_id_new: Dictionary = {}
	if not (doc["sites"] is Array):
		return _fail("存档 sites 必须是数组。")
	for i in range(doc["sites"].size()):
		var td2: Variant = doc["sites"][i]
		if not (td2 is Dictionary):
			errors.append("sites[%d] 必须是对象" % i)
			continue
		var s := Site.new()
		s.id = _read_int(td2, "id", "sites[%d]" % i, errors)
		s.hx = _read_int(td2, "hx", "sites[%d]" % i, errors)
		s.hy = _read_int(td2, "hy", "sites[%d]" % i, errors)
		s.owner_id = _read_int(td2, "owner_id", "sites[%d]" % i, errors)
		s.progress = _read_float(td2, "progress", "sites[%d]" % i, errors)
		s.kind = _read_string(td2, "kind", "sites[%d]" % i, errors)
		if not Content.BUILDING_KINDS.has(s.kind):
			errors.append("sites[%d].kind 未知建筑：%s" % [i, s.kind])
		s.is_blueprint = _read_bool(td2, "is_blueprint", "sites[%d]" % i, errors)
		s.wood_required = _read_int(td2, "wood_required", "sites[%d]" % i, errors)
		s.wood_paid = _read_bool(td2, "wood_paid", "sites[%d]" % i, errors)
		s.wood_announced = _read_bool(td2, "wood_announced", "sites[%d]" % i, errors)
		s.no_wood_logged = _read_bool(td2, "no_wood_logged", "sites[%d]" % i, errors)
		if extended_save:
			s.settlement_id = _read_int(td2, "settlement_id", "sites[%d]" % i, errors)
			s.faction_id = _read_int(td2, "faction_id", "sites[%d]" % i, errors)
			_check_entity_affiliation(s.settlement_id, s.faction_id, settlements_new, "sites[%d]" % i, errors)
		if site_by_id_new.has(s.id):
			errors.append("sites 中 id 重复：%d" % s.id)
		site_by_id_new[s.id] = s
		sites_new.append(s)

	# --- persons ---
	var persons_new: Array[Person] = []
	var person_by_id_new: Dictionary = {}
	if not (doc["persons"] is Array):
		return _fail("存档 persons 必须是数组。")
	for i in range(doc["persons"].size()):
		var pd: Variant = doc["persons"][i]
		if not (pd is Dictionary):
			errors.append("persons[%d] 必须是对象" % i)
			continue
		var pf: String = "persons[%d]" % i
		var p := Person.new()
		p.id = _read_int(pd, "id", pf, errors)
		p.name = _read_string(pd, "name", pf, errors)
		p.alive = _read_bool(pd, "alive", pf, errors)
		if extended_save:
			p.race_id = _read_string(pd, "race_id", pf, errors)
			if not Content.has_race(p.race_id):
				errors.append("%s.race_id 未知种族：%s" % [pf, p.race_id])
			p.settlement_id = _read_int(pd, "settlement_id", pf, errors)
			p.faction_id = _read_int(pd, "faction_id", pf, errors)
			_check_entity_affiliation(p.settlement_id, p.faction_id, settlements_new, pf, errors)
		if pop_save:
			if not pd.has("pop"):
				errors.append("%s 缺少 pop 字段（存档标记 population_systems=true）" % pf)
			else:
				PopSystems.parse_person_into(sim, p, pd["pop"], errors, pf)
		p.px = _read_float(pd, "px", pf, errors)
		p.py = _read_float(pd, "py", pf, errors)
		p.hunger = _read_float(pd, "hunger", pf, errors)
		p.energy = _read_float(pd, "energy", pf, errors)
		p.state = _read_string(pd, "state", pf, errors)
		var path_v: Variant = pd.get("path", null)
		if not (path_v is Array):
			errors.append("%s.path 必须是数组" % pf)
		else:
			var path_new: Array[Vector2i] = []
			for e in path_v:
				if not (e is Array) or e.size() != 2 or not _is_int_like(e[0]) or not _is_int_like(e[1]):
					errors.append("%s.path 元素必须是 [x, y] 整数" % pf)
					continue
				path_new.append(Vector2i(int(e[0]), int(e[1])))
			p.path = path_new
		p.food_target = _read_vec2i(pd, "food_target", pf, errors)
		p.wood_target = _read_vec2i(pd, "wood_target", pf, errors)
		p.held_wood = _read_int(pd, "held_wood", pf, errors)
		p.held_stone = _read_int(pd, "held_stone", pf, errors)
		p.held_iron = _read_int(pd, "held_iron", pf, errors)
		p.ore_kind = _read_string(pd, "ore_kind", pf, errors)
		p.ore_target = _read_vec2i(pd, "ore_target", pf, errors)
		p.mine_id = _read_int(pd, "mine_id", pf, errors)
		p.home_id = _read_int(pd, "home_id", pf, errors)
		p.site_id = _read_int(pd, "site_id", pf, errors)
		p.target_house_id = _read_int(pd, "target_house_id", pf, errors)
		p.inside = _read_bool(pd, "inside", pf, errors)
		p.idle_timer = _read_float(pd, "idle_timer", pf, errors)
		p.think_timer = _read_float(pd, "think_timer", pf, errors)
		p.bite_timer = _read_float(pd, "bite_timer", pf, errors)
		p.chop_timer = _read_float(pd, "chop_timer", pf, errors)
		p.mine_timer = _read_float(pd, "mine_timer", pf, errors)
		p.food_cooldown = _read_float(pd, "food_cooldown", pf, errors)
		p.last_food_log = _read_float(pd, "last_food_log", pf, errors)
		p.last_reserve_log = _read_float(pd, "last_reserve_log", pf, errors)
		p.last_ore_log = _read_float(pd, "last_ore_log", pf, errors)
		p.walk_phase = _read_float(pd, "walk_phase", pf, errors)
		p.starve_timer = _read_float(pd, "starve_timer", pf, errors)
		p.warned85 = _read_bool(pd, "warned85", pf, errors)
		p.warned100 = _read_bool(pd, "warned100", pf, errors)
		if person_by_id_new.has(p.id):
			errors.append("persons 中 id 重复：%d" % p.id)
		person_by_id_new[p.id] = p
		persons_new.append(p)

	# --- logs / toasts ---
	var logs_new: Array[Dictionary] = []
	if not (doc["logs"] is Array):
		return _fail("存档 logs 必须是数组。")
	for i in range(doc["logs"].size()):
		var ld: Variant = doc["logs"][i]
		if not (ld is Dictionary) or not ld.has("text") or not ld.has("type") or not ld.has("time"):
			errors.append("logs[%d] 必须是 {text, type, time} 对象" % i)
			continue
		logs_new.append({"text": String(ld["text"]), "type": String(ld["type"]), "time": String(ld["time"])})
	var toasts_new: Array[Dictionary] = []
	if not (doc["pending_toasts"] is Array):
		return _fail("存档 pending_toasts 必须是数组。")
	for i in range(doc["pending_toasts"].size()):
		var tt: Variant = doc["pending_toasts"][i]
		if not (tt is Dictionary) or not tt.has("text") or not tt.has("tone"):
			errors.append("pending_toasts[%d] 必须是 {text, tone} 对象" % i)
			continue
		toasts_new.append({"text": String(tt["text"]), "tone": String(tt["tone"])})

	if not (doc["rng"] is Dictionary):
		errors.append("rng 必须是对象")
	if not (doc["scheduler"] is Dictionary):
		errors.append("scheduler 必须是对象")

	# --- P1-Pop：population 块与个体 pop 字段在提交前校验；失败不污染 ---
	if pop_save:
		var pv2: Variant = doc.get("population", null)
		if not (pv2 is Dictionary):
			errors.append("population 字段必须是对象")
		else:
			var vp: Dictionary = {}
			for pid_k in person_by_id_new.keys():
				vp[int(pid_k)] = true
			var vs: Dictionary = {}
			for sid_k in settlements_new.keys():
				vs[int(sid_k)] = true
			var pparsed: Dictionary = PopSystems.parse_state(pv2, vp, house_by_id_new, vs)
			if not bool(pparsed.get("ok", false)):
				for pe in pparsed.get("errors", []):
					errors.append("population 字段校验失败：%s" % String(pe))
			else:
				pop_parsed = pparsed["value"]
				PopSystems.validate_links(person_by_id_new, pop_parsed["households"], errors)

	if not errors.is_empty():
		return _fail_validation(errors)

	# 先校验/恢复 RNG（失败不改其他状态；此前不切换模式/不清生态），
	# 再切换运行模式并注册对应系统，最后按系统 id 恢复调度器累加器/ticks。
	if not sim._rngs.from_dict(doc["rng"]):
		return _fail("存档 RNG 数据无效。")
	if is_big_save:
		if eco_save:
			world_config_new["ecology"] = true
		if pop_save or world_config_new.has("population_systems"):
			world_config_new["population_systems"] = pop_save
		sim._prepare_mode_for_load("big", world_config_new)
	else:
		sim._prepare_mode_for_load("legacy")
	sim._scheduler.import_state(doc["scheduler"])

	# 全部通过后替换 Sim 状态
	if extended_save:
		sim.factions = factions_new
		sim.settlements = settlements_new
		sim.next_faction_id = next_faction_new
		sim.next_settlement_id = next_settlement_new
		sim._refresh_default_refs()
	else:
		FactionModule.reset_for_world(sim)
	sim.world = world_new
	sim.houses.clear()
	for h2 in houses_new:
		sim.houses.append(h2)
	sim.house_by_id = house_by_id_new
	sim.structures.clear()
	for st2 in structures_new:
		sim.structures.append(st2)
	sim.structure_by_id = structure_by_id_new
	sim.sites.clear()
	for s2 in sites_new:
		sim.sites.append(s2)
	sim.site_by_id = site_by_id_new
	sim.persons.clear()
	for p2 in persons_new:
		sim.persons.append(p2)
	sim.person_by_id = person_by_id_new

	sim.day = day_new
	sim.tod = tod_new
	sim.sim_time = sim_time_new
	sim.terrain_rev = terrain_rev_new
	sim.wood = wood_new
	sim.stone = stone_new
	sim.iron = iron_new
	sim.knowledge = knowledge_new
	sim.era = era_new
	sim.researched_techs = researched_new
	sim.current_research = research_new
	sim.research_progress = progress_new
	sim.total_berries = berries_new
	sim.next_house_id = next_house_new
	sim.next_structure_id = next_structure_new
	sim.next_site_id = next_site_new
	sim.next_person_id = next_person_new
	sim.name_cursor = name_cursor_new
	sim.logs = logs_new
	sim.pending_toasts = toasts_new
	if is_big_save:
		sim.world_seed = world_seed_new
		sim.world_config = world_config_new
		sim.biome_map = biomes_new
		sim._region_person_ticks = {}
		sim._spatial_ready = false
		sim._spatial_person_buckets = {}
	else:
		sim.world_seed = 0
		sim.world_config = {}
		sim.biome_map = []
		sim._region_person_ticks = {}

	sim.rebuild_occupancy()
	sim.rebuild_affiliation_indexes()
	if is_big_save:
		sim._rebuild_region_tick_lists()
		sim.spatial_rebuild()
	if eco_save:
		Ecology.apply_state(sim, eco_parsed)
	if pop_save:
		PopSystems.apply_state(sim, pop_parsed)
	else:
		PopSystems.clear(sim)
	# F-1（I3 批准）：任何读档都移除存档 rng.streams 中不存在的 P1 命名流
	# （ecology/animals/population/lifecycle）。这样 v1–v3 旧档读入 Eco/Pop 运行时、
	# v4 Eco-only 读入 Pop 运行时后，重存 rng.streams 与源档一致（读档签名一致）。
	# from_dict 已校验 doc["rng"]["streams"] 是 Dictionary；其余（非 P1）流不动。
	var saved_streams: Dictionary = (doc["rng"] as Dictionary)["streams"]
	for sn in ["ecology", "animals", "population", "lifecycle"]:
		if not saved_streams.has(sn):
			sim._rngs.remove_stream(sn)
	return {"ok": true, "reason": ""}


# ------------------------------------------------------------
# I3：显式迁移（v2/v3 大世界 → v4；v1/v3-legacy 保持；v4 原样校验不改写）
# ------------------------------------------------------------
#
# 公开入口：Sim.migrate_save_document(doc, options)（内部创建全新 scratch Sim 并调用本函数，
# 改写结果返回前再重载自检）；读档选项：Sim.load_from_save_dict/load_game(..., {"migrate": true})。
# 本函数不读写文件；只修改传入的 scratch（调用方当前 Sim 不被触碰）；失败不返回 value。
# 语义（docs/25 §7，Lead 批准）：
#   - 先按既有 apply_document 完整校验/载入 scratch（坏档 reason 原样透传，既有文案不变）；
#   - v1 legacy / v3 legacy（48×30，非大世界）：保持原版本，原档逐字节返回（migrated=false）；
#   - v4（eco-only 或 Pop）：只校验，不改写（migrated=false；population_systems 选项对 v4 无效）；
#   - v2/v3 大世界：enable_ecology() →（population_systems=true 时）enable_population() → to_save_dict()；
#     默认 eco-only；迁移是“迁移时刻的期初建立”（账本期初=当时实际库存、每既有聚落 8 食物、
#     鱼/羊新生、Pop 库存 0/户/岗位新建），不是历史重建。
# options（未知键/polities/类型错/未启用 Pop 却给 Pop 专属键 均 clean fail）：
#   population_systems(bool=false) / ecology_hz(number>0) /
#   population_systems_hz(number>0) / auto_marry(bool) / race_mix(Dictionary 已知种族→正数) /
#   population_cap(int>=1，仅 Pop)。
# 返回：
#   改写 {ok:true, reason:"", migrated:true, from_version:2|3, to_version:4, value:<v4 doc>, notes:[...]}
#   保持 {ok:true, reason:"", migrated:false, from_version, to_version, value:<原 doc 原样>, notes:[...]}
#   失败 {ok:false, reason:"...", migrated:false}（无 value）
static func migrate_document(scratch, doc: Dictionary, options: Dictionary = {}) -> Dictionary:
	var ores: Dictionary = _validate_migrate_options(options)
	if not bool(ores.get("ok", false)):
		return _migrate_fail(String(ores.get("reason", "")))
	var opt: Dictionary = ores["options"]
	# 所有输入先在 scratch 上走既有读档校验（坏档/未知版本/缺 ecology 等既有文案原样透传；
	# 失败不触碰调用方 Sim；v1–v3 的“population 字段仅支持 v4…”等也在此拒绝）。
	var loaded: Dictionary = apply_document(scratch, doc)
	if not bool(loaded.get("ok", false)):
		return _migrate_fail(String(loaded.get("reason", "")))
	var from_version: int = int(doc.get("version", 0))
	# v1 legacy：保持 v1（v4 仅支持大世界）。
	if from_version == LEGACY_VERSION:
		return _migrate_kept(doc, LEGACY_VERSION, LEGACY_VERSION, ["v1 legacy 保持 v1（v4 仅支持 6 区大世界）；未启用 Eco/Pop。"])
	# v4：当前版本，不改写（不因 population_systems:true 把 eco-only 升为 Pop，也不降级 Pop）。
	if from_version == ECOLOGY_VERSION:
		return _migrate_kept(doc, ECOLOGY_VERSION, ECOLOGY_VERSION, ["已是 v4；未改动（迁移不改变既有 v4 的 Eco-only/Pop 状态）。"])
	# 仅剩 v2/v3。v3 可能是 legacy（48×30 + F1，非大世界）：保持 v3（生态/Pop 仅支持大世界）。
	if not scratch.is_big_world():
		return _migrate_kept(doc, from_version, from_version, ["v%d legacy（48×30，非大世界）保持 v%d；未启用 Eco/Pop。" % [from_version, from_version]])
	# v2/v3 大世界 → v4：显式启用生态（期初账本=当前实际库存；每个既有聚落新建 8.0 食物账户）。
	var eco_opts: Dictionary = {}
	if opt.has("ecology_hz"):
		eco_opts["ecology_hz"] = opt["ecology_hz"]
	var er: Dictionary = scratch.enable_ecology(eco_opts)
	if not bool(er.get("ok", false)):
		return _migrate_fail("迁移失败：启用生态失败：%s" % String(er.get("reason", "")))
	var pop_on: bool = bool(opt.get("population_systems", false))
	if pop_on:
		# 迁移保留既有 F1 势力/聚落：不传用户 polities，内部固定 polities=1（不会调用 _setup_polities 新建势力/聚落）。
		var pop_opts: Dictionary = {"polities": 1}
		for k in ["population_systems_hz", "auto_marry", "race_mix", "population_cap"]:
			if opt.has(k):
				pop_opts[k] = opt[k]
		var pr: Dictionary = scratch.enable_population(pop_opts)
		if not bool(pr.get("ok", false)):
			return _migrate_fail("迁移失败：启用 Pop 失败：%s" % String(pr.get("reason", "")))
	var out: Dictionary = scratch.to_save_dict()
	if int(out.get("version", -1)) != ECOLOGY_VERSION or String(out.get("mode", "")) != "big":
		return _migrate_fail("迁移结果不是 v4 大世界存档。")
	if pop_on and not (out.has("population") and out["population"] is Dictionary):
		return _migrate_fail("迁移结果缺少 population 字段。")
	var notes: Array = ["已在迁移时刻初始化生态：账本期初=当时实际库存，每个既有聚落新建 8.0 食物账户，鱼/羊为新生种群；" + ("已启用 Pop。" if pop_on else "未启用 Pop。")]
	if pop_on:
		notes.append("已初始化 Pop：每聚落库存 0，户/岗位/上限/个体字段按现有聚落与人口生成；既有势力/聚落保持不变。")
	return {"ok": true, "reason": "", "migrated": true, "from_version": from_version, "to_version": ECOLOGY_VERSION, "value": out, "notes": notes}


static func _migrate_fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "migrated": false}


static func _migrate_kept(doc: Dictionary, from_version: int, to_version: int, notes: Array) -> Dictionary:
	return {"ok": true, "reason": "", "migrated": false, "from_version": from_version, "to_version": to_version, "value": doc, "notes": notes}


## 校验/归一迁移选项。未知键、polities、类型错误、未启用 Pop 却给 Pop 专属键 → clean fail；
## 成功返回 {"ok":true, "options":{仅已提供的合法键}}（不补默认值，交由 enable_* 的既有默认）。
static func _validate_migrate_options(options: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var allowed: Array = ["population_systems", "ecology_hz", "population_systems_hz", "auto_marry", "race_mix", "population_cap"]
	for k in options.keys():
		var key: String = String(k)
		if key == "polities":
			return _fail("迁移不支持 polities 选项：迁移保留既有势力/聚落，不新建多势力；如需多势力请新开大世界。")
		if not allowed.has(key):
			return _fail("未知迁移选项：%s（支持：population_systems/ecology_hz/population_systems_hz/auto_marry/race_mix/population_cap）。" % key)
		out[key] = options[k]
	if out.has("population_systems") and typeof(out["population_systems"]) != TYPE_BOOL:
		return _fail("迁移选项 population_systems 必须为布尔值。")
	for k in ["ecology_hz", "population_systems_hz"]:
		if out.has(k):
			var nv: Variant = out[k]
			if not _is_number(nv) or is_nan(float(nv)) or is_inf(float(nv)) or float(nv) <= 0.0:
				return _fail("迁移选项 %s 必须为正数。" % k)
			out[k] = float(nv)
	if out.has("auto_marry") and typeof(out["auto_marry"]) != TYPE_BOOL:
		return _fail("迁移选项 auto_marry 必须为布尔值。")
	if out.has("population_cap"):
		if not _is_int_like(out["population_cap"]) or int(out["population_cap"]) < 1:
			return _fail("迁移选项 population_cap 必须为正整数。")
		out["population_cap"] = int(out["population_cap"])
	if out.has("race_mix"):
		var rm: Variant = out["race_mix"]
		if not (rm is Dictionary) or (rm as Dictionary).is_empty():
			return _fail("迁移选项 race_mix 必须为非空对象（已知种族→正数权重）。")
		for rk in (rm as Dictionary).keys():
			if not (rk is String) or not Content.has_race(String(rk)):
				return _fail("迁移选项 race_mix 含未知种族：%s。" % str(rk))
			var rv: Variant = (rm as Dictionary)[rk]
			if not _is_number(rv) or is_nan(float(rv)) or is_inf(float(rv)) or float(rv) <= 0.0:
				return _fail("迁移选项 race_mix.%s 必须为正数。" % str(rk))
		out["race_mix"] = (rm as Dictionary).duplicate(true)
	var pop_on: bool = bool(out.get("population_systems", false))
	for k in ["population_systems_hz", "auto_marry", "race_mix", "population_cap"]:
		if out.has(k) and not pop_on:
			return _fail("迁移选项 %s 仅在 population_systems=true 时有效。" % k)
	return {"ok": true, "reason": "", "options": out}


# ------------------------------------------------------------
# F1 势力/聚落存档解析与校验（version 3）
# ------------------------------------------------------------

static func _check_entity_affiliation(settlement_id: int, faction_id: int, settlements: Dictionary, field: String, errors: Array[String]) -> void:
	if not settlements.has(settlement_id):
		errors.append("%s.settlement_id 未知聚落：%d" % [field, settlement_id])
		return
	if int(settlements[settlement_id].faction_id) != faction_id:
		errors.append("%s.faction_id 与聚落 %d 所属势力不一致" % [field, settlement_id])


static func _parse_factions_and_settlements(doc: Dictionary, is_big_save: bool, errors: Array[String]) -> Dictionary:
	var settlements_out: Dictionary = {}
	var factions_out: Dictionary = {}
	var region_count: int = Content.REGION_ORDER.size() if is_big_save else 0

	# --- settlements ---
	var sdefs: Array = doc["settlements"]
	for i in range(sdefs.size()):
		var sd: Variant = sdefs[i]
		if not (sd is Dictionary):
			errors.append("settlements[%d] 必须是对象" % i)
			continue
		var sf: String = "settlements[%d]" % i
		var s := FactionModule.Settlement.new()
		s.id = _read_int(sd, "id", sf, errors)
		if s.id <= 0:
			errors.append("%s.id 必须是正整数" % sf)
		s.name = _read_string(sd, "name", sf, errors)
		if s.name == "":
			errors.append("%s.name 不能为空" % sf)
		s.faction_id = _read_int(sd, "faction_id", sf, errors)
		s.region_id = _read_int(sd, "region_id", sf, errors)
		if s.region_id != -1 and (s.region_id < 0 or s.region_id >= region_count):
			errors.append("%s.region_id 无效：%d" % [sf, s.region_id])
		s.wood = _read_int(sd, "wood", sf, errors)
		s.stone = _read_int(sd, "stone", sf, errors)
		s.iron = _read_int(sd, "iron", sf, errors)
		if s.wood < 0 or s.stone < 0 or s.iron < 0:
			errors.append("%s 库存不能为负数" % sf)
		if not sd.has("tags") or not (sd["tags"] is Dictionary):
			errors.append("%s.tags 必须是对象" % sf)
		else:
			s.tags = (sd["tags"] as Dictionary).duplicate(true)
		if settlements_out.has(s.id):
			errors.append("settlements 中 id 重复：%d" % s.id)
			continue
		settlements_out[s.id] = s

	# --- factions ---
	var fdefs: Array = doc["factions"]
	for i in range(fdefs.size()):
		var fd: Variant = fdefs[i]
		if not (fd is Dictionary):
			errors.append("factions[%d] 必须是对象" % i)
			continue
		var ff: String = "factions[%d]" % i
		var f := FactionModule.Faction.new()
		f.id = _read_int(fd, "id", ff, errors)
		if f.id <= 0:
			errors.append("%s.id 必须是正整数" % ff)
		f.name = _read_string(fd, "name", ff, errors)
		if f.name == "":
			errors.append("%s.name 不能为空" % ff)
		f.capital_id = _read_int(fd, "capital_id", ff, errors)
		f.culture = _read_string(fd, "culture", ff, errors)
		if f.culture == "":
			errors.append("%s.culture 不能为空" % ff)
		# 聚落列表
		var sids_v: Variant = fd.get("settlement_ids", null)
		if not (sids_v is Array):
			errors.append("%s.settlement_ids 必须是数组" % ff)
		else:
			for sv in sids_v:
				if not _is_int_like(sv):
					errors.append("%s.settlement_ids 只能包含整数" % ff)
					continue
				var sid_i: int = int(sv)
				if f.settlement_ids.has(sid_i):
					errors.append("%s.settlement_ids 重复：%d" % [ff, sid_i])
					continue
				if not settlements_out.has(sid_i):
					errors.append("%s.settlement_ids 引用未知聚落：%d" % [ff, sid_i])
					continue
				if int(settlements_out[sid_i].faction_id) != f.id:
					errors.append("%s.settlement_ids 中聚落 %d 不属于该势力" % [ff, sid_i])
					continue
				f.settlement_ids.append(sid_i)
		if f.capital_id != -1:
			if not settlements_out.has(f.capital_id):
				errors.append("%s.capital_id 引用未知聚落：%d" % [ff, f.capital_id])
			elif int(settlements_out[f.capital_id].faction_id) != f.id:
				errors.append("%s.capital_id 聚落 %d 不属于该势力" % [ff, f.capital_id])
		# 领土区域
		var rids_v: Variant = fd.get("region_ids", null)
		if not (rids_v is Array):
			errors.append("%s.region_ids 必须是数组" % ff)
		else:
			for rv in rids_v:
				if not _is_int_like(rv):
					errors.append("%s.region_ids 只能包含整数" % ff)
					continue
				var ri: int = int(rv)
				if ri < 0 or ri >= region_count:
					errors.append("%s.region_ids 区域索引无效：%d" % [ff, ri])
					continue
				if f.region_ids.has(ri):
					errors.append("%s.region_ids 重复：%d" % [ff, ri])
					continue
				f.region_ids.append(ri)
		# 科技/时代
		f.knowledge = _read_float(fd, "knowledge", ff, errors)
		f.era = _read_int(fd, "era", ff, errors)
		if not Content.ERA_NAMES.has(f.era):
			errors.append("%s.era 超出时代定义：%d" % [ff, f.era])
		var rt_v: Variant = fd.get("researched_techs", null)
		if not (rt_v is Array):
			errors.append("%s.researched_techs 必须是数组" % ff)
		else:
			for tid in rt_v:
				if not (tid is String) or not Content.TECH_DEFS.has(tid):
					errors.append("%s.researched_techs 含有未知科技：%s" % [ff, str(tid)])
					continue
				if f.researched_techs.has(tid):
					errors.append("%s.researched_techs 中科技重复：%s" % [ff, String(tid)])
					continue
				f.researched_techs.append(String(tid))
		f.current_research = _read_string(fd, "current_research", ff, errors)
		if f.current_research != "" and not Content.TECH_DEFS.has(f.current_research):
			errors.append("%s.current_research 是未知科技：%s" % [ff, f.current_research])
		f.research_progress = _read_float(fd, "research_progress", ff, errors)
		if not fd.has("race_counts") or not (fd["race_counts"] is Dictionary):
			errors.append("%s.race_counts 必须是对象" % ff)
		else:
			for rid in (fd["race_counts"] as Dictionary).keys():
				if not Content.has_race(rid):
					errors.append("%s.race_counts 含未知种族：%s" % [ff, str(rid)])
					continue
				var cv: Variant = (fd["race_counts"] as Dictionary)[rid]
				if not _is_int_like(cv) or int(cv) < 0:
					errors.append("%s.race_counts.%s 必须是非负整数" % [ff, str(rid)])
					continue
				f.race_counts[String(rid)] = int(cv)
		if not fd.has("relations") or not (fd["relations"] is Dictionary):
			errors.append("%s.relations 必须是对象" % ff)
		else:
			f.relations = (fd["relations"] as Dictionary).duplicate(true)
		if not fd.has("tags") or not (fd["tags"] is Dictionary):
			errors.append("%s.tags 必须是对象" % ff)
		else:
			f.tags = (fd["tags"] as Dictionary).duplicate(true)
		if factions_out.has(f.id):
			errors.append("factions 中 id 重复：%d" % f.id)
			continue
		factions_out[f.id] = f

	# 聚落 → 势力 引用校验
	for sid in settlements_out.keys():
		var s2 = settlements_out[sid]
		if not factions_out.has(int(s2.faction_id)):
			errors.append("settlements[%d].faction_id 引用未知势力：%d" % [int(sid), int(s2.faction_id)])
	# F1-R1：区域归属交叉校验（与 faction.gd 的 API 不变量保持一致）：
	# 1) 同一区域最多被一个势力声明；2) 聚落区域必须归属其势力，不能无主或属他势力。
	var region_claims: Dictionary = {}
	for fid_k in factions_out.keys():
		var f2: FactionModule.Faction = factions_out[fid_k]
		for rid in f2.region_ids:
			if region_claims.has(rid):
				errors.append("factions 中多个势力声明了同一区域 %d（势力 %d 与势力 %d）" % [int(rid), int(region_claims[rid]), int(fid_k)])
			else:
				region_claims[rid] = int(fid_k)
	for sid_k in settlements_out.keys():
		var s3: FactionModule.Settlement = settlements_out[sid_k]
		if int(s3.region_id) != -1:
			var owner_fk: int = int(region_claims.get(int(s3.region_id), 0))
			if owner_fk == 0:
				errors.append("settlement %d 的 region_id 区域 %d 无主，但聚落属于势力 %d" % [int(s3.id), int(s3.region_id), int(s3.faction_id)])
			elif owner_fk != int(s3.faction_id):
				errors.append("settlement %d 的 region_id 区域 %d 归属势力 %d，与聚落所属势力 %d 不一致" % [int(s3.id), int(s3.region_id), owner_fk, int(s3.faction_id)])
	return {"factions": factions_out, "settlements": settlements_out}


# ------------------------------------------------------------
# 文件读写
# ------------------------------------------------------------

static func write_file(doc: Dictionary, path: String) -> Dictionary:
	var json_text: String = JSON.stringify(encode_value(doc), "", true)
	var tmp_path: String = path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return _fail("无法写入存档临时文件：%s（%s）" % [tmp_path, error_string(FileAccess.get_open_error())])
	f.store_string(json_text)
	f.close()
	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(path):
		var rm_err: int = DirAccess.remove_absolute(abs_path)
		if rm_err != OK:
			DirAccess.remove_absolute(abs_tmp)
			return _fail("无法替换旧存档：%s（%s）" % [path, error_string(rm_err)])
	var rename_err: int = DirAccess.rename_absolute(abs_tmp, abs_path)
	if rename_err != OK:
		DirAccess.remove_absolute(abs_tmp)
		return _fail("无法完成存档写入：%s（%s）" % [path, error_string(rename_err)])
	return {"ok": true, "reason": "", "path": path, "bytes": json_text.length()}


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("存档不存在：%s" % path)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _fail("无法读取存档：%s（%s）" % [path, error_string(FileAccess.get_open_error())])
	var text: String = f.get_as_text()
	f.close()
	if text.strip_edges() == "":
		return _fail("存档文件为空：%s" % path)
	var json := JSON.new()
	var err: int = json.parse(text)
	if err != OK:
		return _fail("存档 JSON 解析失败（第 %d 行：%s）。" % [json.get_error_line(), json.get_error_message()])
	var decoded: Variant = decode_value(json.data)
	if not (decoded is Dictionary):
		return _fail("存档顶层不是对象。")
	return {"ok": true, "value": decoded, "reason": ""}


# ------------------------------------------------------------
# 精度安全编码：float / 大 int / Vector2i
# ------------------------------------------------------------

static func encode_value(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v.keys():
				out[str(k)] = encode_value(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for item in v:
				arr.append(encode_value(item))
			return arr
		TYPE_FLOAT:
			return {"$float": _float_to_b64(float(v))}
		TYPE_INT:
			if int(v) > SAFE_INT or int(v) < -SAFE_INT:
				return {"$int": str(int(v))}
			return v
		TYPE_VECTOR2I:
			return {"$vec2i": [int(v.x), int(v.y)]}
		_:
			return v


static func decode_value(v: Variant) -> Variant:
	if v is Dictionary:
		if v.size() == 1:
			if v.has("$float") and v["$float"] is String:
				return _b64_to_float(String(v["$float"]))
			if v.has("$int") and v["$int"] is String:
				return String(v["$int"]).to_int()
			if v.has("$vec2i") and v["$vec2i"] is Array and v["$vec2i"].size() == 2:
				return Vector2i(int(v["$vec2i"][0]), int(v["$vec2i"][1]))
		var out: Dictionary = {}
		for k in v.keys():
			out[k] = decode_value(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for item in v:
			arr.append(decode_value(item))
		return arr
	return v


static func _float_to_b64(value: float) -> String:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_double(0, value)
	return Marshalls.raw_to_base64(b)


static func _b64_to_float(text: String) -> float:
	var b: PackedByteArray = Marshalls.base64_to_raw(text)
	if b.size() != 8:
		return 0.0
	return b.decode_double(0)


# ------------------------------------------------------------
# 校验辅助
# ------------------------------------------------------------

static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


## 汇总校验错误（与既有“存档校验失败：…”文案一致；前 8 条 + 总数）。
static func _fail_validation(errors: Array[String]) -> Dictionary:
	var shown: PackedStringArray = PackedStringArray(errors.slice(0, 8))
	return _fail("存档校验失败：" + "；".join(shown) + (("（共 %d 项）" % errors.size()) if errors.size() > 8 else ""))


## F-2（I3 批准）：大世界 world_config 已知字段类型校验。
## 仅校验“存在且类型不合法”的字段；未知键忽略（保持 P0 宽松扩展性）。
## 规范存档类型（configure_big_world/_normalize_world_config 写出）：bool=ecology/population_systems/
## auto_marry/track_person_ticks；number=ecology_hz/population_hz/population_systems_hz；
## int=seed/population/population_cap/polities；string=housing；object=race_mix（已知种族→正数权重）。
static func _validate_world_config_types(wc: Variant, errors: Array[String]) -> void:
	if not (wc is Dictionary):
		return  # world_config 非对象由调用方已有的“world_config/biomes 类型无效”清理
	var d: Dictionary = wc
	for k in ["ecology", "population_systems", "auto_marry", "track_person_ticks"]:
		if d.has(k) and typeof(d[k]) != TYPE_BOOL:
			errors.append("world_config.%s 必须为布尔值" % k)
	for k in ["ecology_hz", "population_hz", "population_systems_hz"]:
		if d.has(k):
			var nv: Variant = d[k]
			if not _is_number(nv) or is_nan(float(nv)) or is_inf(float(nv)):
				errors.append("world_config.%s 必须为数字" % k)
	for k in ["seed", "population", "population_cap", "polities"]:
		if d.has(k) and not _is_int_like(d[k]):
			errors.append("world_config.%s 必须为整数" % k)
	if d.has("housing") and not (d["housing"] is String):
		errors.append("world_config.housing 必须为字符串")
	if d.has("race_mix"):
		var rm: Variant = d["race_mix"]
		if not (rm is Dictionary):
			errors.append("world_config.race_mix 必须为对象")
		else:
			for rk in (rm as Dictionary).keys():
				if not (rk is String) or not Content.has_race(String(rk)):
					errors.append("world_config.race_mix 含未知种族：%s" % str(rk))
					continue
				var rv: Variant = (rm as Dictionary)[rk]
				if not _is_number(rv) or is_nan(float(rv)) or is_inf(float(rv)) or float(rv) <= 0.0:
					errors.append("world_config.race_mix.%s 必须为正数" % str(rk))


static func _normalize_world_config(cfg_v: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (cfg_v is Dictionary):
		return out
	for k in (cfg_v as Dictionary).keys():
		out[str(k)] = (cfg_v as Dictionary)[k]
	for k in ["seed", "population"]:
		if out.has(k) and _is_int_like(out[k]):
			out[k] = int(out[k])
	for k in ["population_hz", "ecology_hz", "population_systems_hz"]:
		if out.has(k) and _is_number(out[k]):
			out[k] = float(out[k])
	if out.has("housing"):
		out["housing"] = String(out["housing"])
	if out.has("track_person_ticks"):
		out["track_person_ticks"] = bool(out["track_person_ticks"])
	if out.has("ecology"):
		out["ecology"] = bool(out["ecology"])
	if out.has("population_systems"):
		out["population_systems"] = bool(out["population_systems"])
	if out.has("auto_marry"):
		out["auto_marry"] = bool(out["auto_marry"])
	if out.has("polities") and _is_int_like(out["polities"]):
		out["polities"] = clampi(int(out["polities"]), 1, 3)
	if out.has("population_cap") and _is_int_like(out["population_cap"]):
		out["population_cap"] = int(out["population_cap"])
	return out


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _is_int_like(v: Variant) -> bool:
	return _is_number(v) and is_equal_approx(float(v), floor(float(v)))


static func _read_int(d: Dictionary, key: String, field: String, errors: Array[String]) -> int:
	if not d.has(key) or not _is_int_like(d[key]):
		errors.append("%s.%s 必须为整数" % [field, key])
		return 0
	return int(d[key])


static func _read_float(d: Dictionary, key: String, field: String, errors: Array[String]) -> float:
	if not d.has(key) or not _is_number(d[key]):
		errors.append("%s.%s 必须为数字" % [field, key])
		return 0.0
	return float(d[key])


static func _read_string(d: Dictionary, key: String, field: String, errors: Array[String]) -> String:
	if not d.has(key) or not (d[key] is String):
		errors.append("%s.%s 必须为字符串" % [field, key])
		return ""
	return String(d[key])


static func _read_bool(d: Dictionary, key: String, field: String, errors: Array[String]) -> bool:
	if not d.has(key) or typeof(d[key]) != TYPE_BOOL:
		errors.append("%s.%s 必须为布尔值" % [field, key])
		return false
	return bool(d[key])


static func _read_vec2i(d: Dictionary, key: String, field: String, errors: Array[String]) -> Vector2i:
	var v: Variant = d.get(key, null)
	if not (v is Array) or v.size() != 2 or not _is_int_like(v[0]) or not _is_int_like(v[1]):
		errors.append("%s.%s 必须为 [x, y] 整数" % [field, key])
		return Vector2i(-1, -1)
	return Vector2i(int(v[0]), int(v[1]))
