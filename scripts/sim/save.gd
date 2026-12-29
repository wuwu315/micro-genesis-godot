extends RefCounted
## 版本化存档/读档模块（P0-Core A4）。
##
## 格式：
##   - 文档：{"format": "micro-genesis-sim-save", "version": 1/2, "content_schema": 1,
##            "world": {cols, rows, tiles}, "time": {...}, "resources": {...}, "ids": {...},
##            "houses": [...], "structures": [...], "sites": [...], "persons": [...],
##            "logs": [...], "pending_toasts": [...], "rng": {...}, "scheduler": {...}}
##     version 1 = legacy 48×30（P0-Core 兼容）；version 2 = P0-World 6 区大世界，
##     额外含 mode/world_seed/world_config/biomes。
##   - 文件：UTF-8 JSON；浮点用 {"$float": "8 字节 IEEE754 double 的 base64"}、超 2^53 整数用
##     {"$int": "十进制字符串"}、Vector2i 用 {"$vec2i": [x,y]} 包装，避免 JSON
##     数字精度丢失；读档时恢复为 int/float/Vector2i。
##   - 派生状态（house_map/structure_map/site_map）不入档，读档后由
##     rebuild_occupancy() 重建。
##
## 版本策略（详见 docs/03 第 7 节与 docs/06 §9）：
##   - 支持 version=1（legacy）与 version=2（P0-World 大世界）；更高版本拒绝；
##   - 旧版本迁移留给 P1 I3：当前 version 1 与 2 各自直接读取，不做字段迁移；
##   - content_schema 必须与当前内容注册表一致，否则拒绝（内容 ID 稳定性由 A2 保证）。
##
## 读档流程：先完整校验并构造新对象，再替换 Sim 状态（校验失败不污染当前存档状态）。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Content = preload("res://scripts/sim/content_registry.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site

const FORMAT := "micro-genesis-sim-save"
const VERSION := 2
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
		houses_out.append({"id": h.id, "hx": h.hx, "hy": h.hy, "owner_id": h.owner_id})

	var structures_out: Array = []
	for st in sim.structures:
		structures_out.append({"id": st.id, "hx": st.hx, "hy": st.hy, "kind": st.kind})

	var sites_out: Array = []
	for s in sim.sites:
		sites_out.append({
			"id": s.id, "hx": s.hx, "hy": s.hy, "owner_id": s.owner_id,
			"progress": s.progress, "kind": s.kind, "is_blueprint": s.is_blueprint,
			"wood_required": s.wood_required, "wood_paid": s.wood_paid,
			"wood_announced": s.wood_announced, "no_wood_logged": s.no_wood_logged,
		})

	var persons_out: Array = []
	for p in sim.persons:
		var path_out: Array = []
		for pt in p.path:
			path_out.append([pt.x, pt.y])
		persons_out.append({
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
		})

	var doc: Dictionary = {
		"format": FORMAT,
		"version": VERSION if sim.world_mode == "big" else LEGACY_VERSION,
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
	if sim.world_mode == "big":
		doc["mode"] = "big"
		doc["world_seed"] = int(sim.world_seed)
		doc["world_config"] = sim.world_config.duplicate(true)
		doc["biomes"] = sim.biome_map.duplicate(true)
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
	if version > VERSION:
		return _fail("存档版本 %d 高于当前支持的 %d，无法读取。" % [version, VERSION])
	if version != LEGACY_VERSION and version != VERSION:
		return _fail("暂不支持从存档版本 %d 迁移（当前支持版本 %d/%d；完整迁移见 I3）。" % [version, LEGACY_VERSION, VERSION])
	var is_big_save: bool = version >= 2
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

	if not errors.is_empty():
		var shown: PackedStringArray = PackedStringArray(errors.slice(0, 8))
		return _fail("存档校验失败：" + "；".join(shown) + (("（共 %d 项）" % errors.size()) if errors.size() > 8 else ""))

	# 先切换运行模式并注册对应系统（legacy 用 core.population，大世界用 region.*），
	# 再按系统 id 恢复调度器累加器/ticks。
	if is_big_save:
		sim._prepare_mode_for_load("big", world_config_new)
	else:
		sim._prepare_mode_for_load("legacy")
	# 先恢复 RNG（失败不改其他状态）；scheduler 状态随后恢复
	if not sim._rngs.from_dict(doc["rng"]):
		return _fail("存档 RNG 数据无效。")
	sim._scheduler.import_state(doc["scheduler"])

	# 全部通过后替换 Sim 状态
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
	if is_big_save:
		sim._rebuild_region_tick_lists()
		sim.spatial_rebuild()
	return {"ok": true, "reason": ""}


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


static func _normalize_world_config(cfg_v: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (cfg_v is Dictionary):
		return out
	for k in (cfg_v as Dictionary).keys():
		out[str(k)] = (cfg_v as Dictionary)[k]
	for k in ["seed", "population"]:
		if out.has(k) and _is_int_like(out[k]):
			out[k] = int(out[k])
	for k in ["population_hz", "ecology_hz"]:
		if out.has(k) and _is_number(out[k]):
			out[k] = float(out[k])
	if out.has("housing"):
		out["housing"] = String(out["housing"])
	if out.has("track_person_ticks"):
		out["track_person_ticks"] = bool(out["track_person_ticks"])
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
