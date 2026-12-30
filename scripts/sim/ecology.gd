extends RefCounted
## P1-Eco 生态模块（B2 / C1 / C2 / C3 / C4）。
##
## 设计边界：
##   - 只作用于大世界（6 区 / 144×60）；legacy 48×30 行为不变。
##   - 大世界默认不启用生态；configure_big_world({"ecology": true}) 或 sim.enable_ecology() 显式启用。
##     启用后由本模块的 `ecology.core` 低 Hz 系统接管浆果/木材再生（旧 core.berries/core.wood 注销）。
##   - 资源账本：地块池（Tile.berries/wood_left/ore）+ 携带池（Person.held_*）+ 聚落库存池
##     （Settlement.wood/stone/iron）统一盘点；一只资源任一时刻只属于一个池，池间转移不重复计源/汇。
##     账本按资源记录 initial / sources / sinks / flows / closing；守恒式：
##       closing = initial + regeneration + births + external_in - consumption - heating - spoilage
##                 - mortality - disturbance - external_out
##   - 神之手/外部输入通过 Sim 门面包装（paint_terrain_tiles / paint_ore_tiles / place_food_at_tile /
##     create_settlement）调用 external_begin/external_end 单列入账；不明来源的池变化在下一 tick
##     对账时归入 external（保持守恒式，但会标记 unclassified_adjustments）。
##   - 动物食物账户 `animal_food` 以食物当量计：鱼 1 食物/尾、绵羊 5 食物/头；鱼/羊种群 + 聚落食物库存
##     同属该账户，捕猎/捕捞/屠宰为池间转移（flows），繁殖为 births 源，自然死亡/腐败/食用为 sinks。
##   - 聚落食物由 Eco 账户按 settlement_id 记录（F1 Settlement 无 food 字段，不改 F1 语义）；
##     Pop/D3 通过 ecology_work / ecology_consume_food 接入，避免与 Tile.berries 双重计数。
##   - 日历：72s/日（Cfg.CYCLE 不变）、100 日/年、25 日/季；day 从 1 起，第 1 天为春。
##   - 确定性：天气用命名流 "ecology"；不调用任何全局随机。

const Cfg = preload("res://scripts/sim/constants.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const Events = preload("res://scripts/sim/events.gd")
const TimeModule = preload("res://scripts/sim/time.gd")

const RESOURCE_IDS := ["berries", "wood", "stone", "iron", "animal_food"]
const STOCK_RESOURCES := ["berries", "wood", "stone", "iron"]
const SOURCE_KEYS := ["regeneration", "births", "external"]
const SINK_KEYS := ["consumption", "heating", "spoilage", "mortality", "disturbance", "external"]
const FLOW_KEYS := ["harvest", "extracted", "fishing", "hunting", "livestock"]
const MAX_CAUSES := 60

# stage_order 固定为 data/ecology.json 的 succession.stage_order。
const STAGE_BARE := 0
const STAGE_GRASSLAND := 1
const STAGE_SHRUBLAND := 2
const STAGE_FOREST := 3
const STAGE_WETLAND := 4
const STAGE_WATER := 5
const STAGE_ALPINE := 6


# ------------------------------------------------------------
# 生命周期 / 开关
# ------------------------------------------------------------

static func is_active(sim) -> bool:
	if sim == null:
		return false
	return bool(sim.ecology_enabled) and sim.ecology_state is Dictionary and not (sim.ecology_state as Dictionary).is_empty()


static func clear(sim) -> void:
	if sim == null:
		return
	sim.ecology_enabled = false
	sim.ecology_state = {}


## 在大世界显式启用生态（重新安装调度系统并挂载当前世界；不改动现有地块/库存）。
static func enable(sim, options: Dictionary = {}) -> Dictionary:
	if sim == null or sim.world_mode != "big":
		return {"ok": false, "reason": "生态仅支持 6 区/144×60 大世界；请先 configure_big_world()。"}
	if is_active(sim):
		return {"ok": true, "already": true, "reason": ""}
	if Content.ECOLOGY.is_empty():
		Content.ensure_loaded()
		if Content.ECOLOGY.is_empty():
			return {"ok": false, "reason": "生态数据 data/ecology.json 未加载：" + str(Content.get_errors())}
	sim.world_config["ecology"] = true
	if options.has("ecology_hz"):
		sim.world_config["ecology_hz"] = float(options["ecology_hz"])
	if options.has("tick_hz"):
		sim.world_config["ecology_hz"] = float(options["tick_hz"])
	sim._install_big_systems()
	return attach(sim)


## 挂载生态状态（由 configure/reset 或 enable 调用；不改世界生成结果）。
static func attach(sim) -> Dictionary:
	if sim == null or sim.world_mode != "big":
		return {"ok": false, "reason": "生态仅支持大世界。"}
	if Content.ECOLOGY.is_empty():
		return {"ok": false, "reason": "生态数据未加载。"}
	if is_active(sim):
		return {"ok": true, "already": true, "reason": ""}
	sim.ecology_enabled = true
	var ec: Dictionary = _new_state(sim)
	sim.ecology_state = ec
	# 预留命名流：天气/生态随机用 "ecology"；物种随机扩展用 "animals"（当前物种为确定性公式）。
	sim.rng_stream("ecology")
	sim.rng_stream("animals")
	_refresh_static_fields(sim, ec, true)
	_init_regions(sim, ec)
	_init_tiles(sim, ec)
	_recompute_region_aggregates(sim, ec)
	_init_species(sim, ec)
	_init_food_accounts(sim, ec)
	_refresh_species_region_fields(sim, ec)
	_init_ledger(sim, ec)
	_add_cause(sim, ec, "attach", -1, "生态循环接入：%d 区/%d 格，资源期初已盘点并入账。" % [sim.regions.size(), sim.cols * sim.rows])
	Events.log(sim, "生态循环启动：春回大地，万物开始生长。", "nature")
	return {"ok": true, "already": false, "reason": "", "tick_hz": float(sim.world_config.get("ecology_hz", 1.0))}


# ------------------------------------------------------------
# 只读 API（供 Pop / Observer / H3 / 测试）
# ------------------------------------------------------------

static func season_info(sim) -> Dictionary:
	var day: int = maxi(1, int(sim.day))
	var sid: String = TimeModule.season_id(day)
	var season: Dictionary = Content.ECOLOGY.get("seasons", {}).get(sid, {})
	return {
		"enabled": is_active(sim),
		"day": day,
		"year": TimeModule.year_of(day),
		"day_of_year": TimeModule.day_of_year(day),
		"season_id": sid,
		"season_name": String(season.get("name", TimeModule.season_name(day))),
		"season_index": TimeModule.season_index(day),
		"season_day": TimeModule.day_of_season(day),
		"season_progress": TimeModule.season_progress(day, float(sim.tod)),
		"days_per_year": TimeModule.DAYS_PER_YEAR,
		"days_per_season": TimeModule.DAYS_PER_SEASON,
		"cycle_seconds": float(Cfg.CYCLE),
	}


static func region_state(sim, region_idx: int = -1) -> Dictionary:
	if not is_active(sim):
		return {}
	var ec: Dictionary = sim.ecology_state
	if region_idx < 0:
		region_idx = 0
	if region_idx >= int(sim.regions.size()):
		return {}
	_refresh_region_view(sim, ec, region_idx)
	var reg: Dictionary = ec["regions"][region_idx]
	var rdef: Dictionary = sim.regions[region_idx]
	return {
		"region_id": region_idx,
		"key": String(reg.get("key", rdef.get("key", ""))),
		"name": String(rdef.get("name", "")),
		"theme": String(rdef.get("theme", "")),
		"season_id": String(reg.get("season_id", "")),
		"temperature_c": float(reg.get("temperature_c", 0.0)),
		"rain_mm": float(reg.get("rain_mm", 0.0)),
		"evap_mm": float(reg.get("evap_mm", 0.0)),
		"inflow_mm": float(reg.get("inflow_mm", 0.0)),
		"outflow_mm": float(reg.get("outflow_mm", 0.0)),
		"river_mm": float(reg.get("river_mm", 0.0)),
		"water_stock": float(reg.get("water_stock", 0.0)),
		"water_capacity": float(reg.get("water_capacity", 1.0)),
		"water_index": float(reg.get("water_index", 0.0)),
		"soil": float(reg.get("soil", 0.0)),
		"moisture": float(reg.get("moisture", 0.0)),
		"fertility": float(reg.get("fertility", 0.0)),
		"degradation": float(reg.get("degradation", 0.0)),
		"vegetation": float(reg.get("vegetation", 0.0)),
		"carrying_capacity": float(reg.get("carrying_capacity", 0.0)),
		"population": int(reg.get("population", 0)),
		"pressure": float(reg.get("pressure", 0.0)),
		"harvest_pressure": float(reg.get("harvest_pressure", 0.0)),
		"grazing_pressure": float(reg.get("grazing_pressure", 0.0)),
		"human_pressure": float(reg.get("human_pressure", 0.0)),
		"harvest_berries": float(reg.get("harvest_berries", 0.0)),
		"harvest_wood": float(reg.get("harvest_wood", 0.0)),
		"harvest_berries_total": float(reg.get("harvest_berries_total", 0.0)),
		"harvest_wood_total": float(reg.get("harvest_wood_total", 0.0)),
		"fish": float(reg.get("fish", 0.0)),
		"fish_capacity": float(reg.get("fish_capacity", 0.0)),
		"sheep_wild": float(reg.get("sheep_wild", 0.0)),
		"sheep_domestic": float(reg.get("sheep_domestic", 0.0)),
		"sheep_total": float(reg.get("sheep_total", 0.0)),
		"sheep_capacity": float(reg.get("sheep_capacity", 0.0)),
		"land_tiles": int(reg.get("land_tiles", 0)),
		"water_tiles": int(reg.get("water_tiles", 0)),
		"wetland_tiles": int(reg.get("wetland_tiles", 0)),
	}


static func tile_state(sim, x: int, y: int) -> Dictionary:
	if not is_active(sim) or x < 0 or y < 0 or x >= int(sim.cols) or y >= int(sim.rows):
		return {}
	var ec: Dictionary = sim.ecology_state
	var idx: int = y * int(sim.cols) + x
	var tiles: Dictionary = ec["tiles"]
	var st: int = int(tiles["stage"][idx])
	var stages: Array = Content.ECOLOGY_STAGE_ORDER
	var biome: String = sim.biome_at(x, y)
	return {
		"x": x, "y": y,
		"region_id": int(sim.region_at_tile(x, y)),
		"biome": biome,
		"stage": st,
		"stage_name": String(stages[st]) if st >= 0 and st < stages.size() else "",
		"moisture": float(tiles["moisture"][idx]),
		"soil": float(tiles["soil"][idx]),
		"fertility": float(tiles["fertility"][idx]),
		"degradation": float(tiles["degradation"][idx]),
		"vegetation": float(tiles["vegetation"][idx]),
		"transition": float(tiles["transition"][idx]),
		"carrying": float(ec["carrying"][idx]),
		"water_prox": float(ec["static"]["water_prox"][idx]),
		"retention": float(ec["static"]["retention"][idx]),
	}


## 地图模式数据（H2）：返回按行主序的数组；kind = moisture/soil/fertility/degradation/vegetation/
## carrying/stage/fish/sheep。非法 kind 返回空数组。
static func map_data(sim, kind: String) -> Array:
	if not is_active(sim):
		return []
	var ec: Dictionary = sim.ecology_state
	var n: int = int(sim.cols) * int(sim.rows)
	var out: Array = []
	match kind:
		"moisture", "soil", "fertility", "degradation", "vegetation":
			for v in ec["tiles"][kind]:
				out.append(float(v))
		"carrying":
			for v in ec["carrying"]:
				out.append(float(v))
		"stage":
			for v in ec["tiles"]["stage"]:
				out.append(int(v))
		"fish", "sheep":
			for y in range(int(sim.rows)):
				for x in range(int(sim.cols)):
					var r: int = int(sim.region_of_tile[y * int(sim.cols) + x])
					if r < 0 or r >= int(ec["regions"].size()):
						out.append(0.0)
					elif kind == "fish":
						out.append(float(ec["regions"][r].get("fish", 0.0)))
					else:
						out.append(float(ec["regions"][r].get("sheep_total", 0.0)))
		_:
			return []
	if out.size() != n:
		return []
	return out


## 账本：返回全部资源的期初/来源/去向/流量/期末/守恒校验 + 当前实际存量。
static func accounts(sim) -> Dictionary:
	if not is_active(sim):
		return {"enabled": false, "resources": {}, "check_ok": true, "errors": []}
	var ec: Dictionary = sim.ecology_state
	_update_ledger_checks(ec)
	var live: Dictionary = _live_totals(sim, ec)
	var out: Dictionary = {}
	var ok: bool = true
	var errors: Array = []
	for res in RESOURCE_IDS:
		var l: Dictionary = ec["ledger"].get(res, {})
		var e: Dictionary = l.duplicate(true)
		e["current_stock"] = float(live.get(res, 0.0))
		e["check_ok"] = bool(l.get("check_ok", false))
		e["residual"] = float(l.get("residual", 0.0))
		out[res] = e
		if not bool(e["check_ok"]):
			ok = false
			errors.append("%s 账本不守恒：residual=%.6f" % [res, float(e["residual"])])
	return {"enabled": true, "resources": out, "check_ok": ok, "errors": errors, "stocks": live}


static func resource_account(sim, resource_id: String) -> Dictionary:
	var a: Dictionary = accounts(sim)
	if not bool(a.get("enabled", false)):
		return {}
	return a["resources"].get(resource_id, {})


static func ledger_check(sim) -> Dictionary:
	var a: Dictionary = accounts(sim)
	return {
		"ok": bool(a.get("check_ok", false)),
		"errors": a.get("errors", []).duplicate(),
		"residuals": {
			"berries": float(a["resources"].get("berries", {}).get("residual", 0.0)) if bool(a.get("enabled", false)) else 0.0,
			"wood": float(a["resources"].get("wood", {}).get("residual", 0.0)) if bool(a.get("enabled", false)) else 0.0,
			"stone": float(a["resources"].get("stone", {}).get("residual", 0.0)) if bool(a.get("enabled", false)) else 0.0,
			"iron": float(a["resources"].get("iron", {}).get("residual", 0.0)) if bool(a.get("enabled", false)) else 0.0,
			"animal_food": float(a["resources"].get("animal_food", {}).get("residual", 0.0)) if bool(a.get("enabled", false)) else 0.0,
		},
	}


## 多聚落库存快照（不假设只有默认聚落）：F1 wood/stone/iron + Eco 食物账户。
static func stock_summary(sim) -> Dictionary:
	if not is_active(sim):
		return {}
	var ec: Dictionary = sim.ecology_state
	var held_wood: int = 0
	var held_stone: int = 0
	var held_iron: int = 0
	for p in sim.persons:
		if p.alive:
			held_wood += int(p.held_wood)
			held_stone += int(p.held_stone)
			held_iron += int(p.held_iron)
	var sids: Array = sim.settlements.keys()
	sids.sort()
	var by_sid: Dictionary = {}
	for sid in sids:
		var s = sim.settlements[sid]
		var food: float = float(ec["food"]["by_settlement"].get(int(sid), 0.0))
		by_sid[int(sid)] = {
			"settlement_id": int(sid), "name": String(s.name), "faction_id": int(s.faction_id),
			"region_id": int(s.region_id),
			"wood": int(s.wood), "stone": int(s.stone), "iron": int(s.iron), "food": food,
		}
	return {"settlements": by_sid, "held": {"wood": held_wood, "stone": held_stone, "iron": held_iron}}


static func species_summary(sim) -> Dictionary:
	if not is_active(sim):
		return {}
	var ec: Dictionary = sim.ecology_state
	var fish_cfg: Dictionary = Content.ECOLOGY["species"]["fish"]
	var sheep_cfg: Dictionary = Content.ECOLOGY["species"]["sheep"]
	var out: Dictionary = {
		"fish": {"name": String(fish_cfg.get("name", "河鱼")), "kind": "fish", "total": 0.0, "capacity": 0.0, "regions": []},
		"sheep": {"name": String(sheep_cfg.get("name", "绵羊")), "kind": "livestock", "total_wild": 0.0, "total_domestic": 0.0, "capacity": 0.0, "regions": []},
	}
	for r in range(ec["regions"].size()):
		var reg: Dictionary = ec["regions"][r]
		var fish: float = float(reg.get("fish", 0.0))
		var wild: float = float(reg.get("sheep_wild", 0.0))
		var dom: float = float(reg.get("sheep_domestic", 0.0))
		out["fish"]["total"] = float(out["fish"]["total"]) + fish
		out["fish"]["capacity"] = float(out["fish"]["capacity"]) + float(reg.get("fish_capacity", 0.0))
		out["fish"]["regions"].append({"region_id": r, "population": fish, "capacity": float(reg.get("fish_capacity", 0.0))})
		out["sheep"]["total_wild"] = float(out["sheep"]["total_wild"]) + wild
		out["sheep"]["total_domestic"] = float(out["sheep"]["total_domestic"]) + dom
		out["sheep"]["capacity"] = float(out["sheep"]["capacity"]) + float(reg.get("sheep_capacity", 0.0))
		out["sheep"]["regions"].append({"region_id": r, "wild": wild, "domestic": dom, "capacity": float(reg.get("sheep_capacity", 0.0))})
	return out


static func causes(sim, limit: int = 20) -> Array:
	if not is_active(sim):
		return []
	var arr: Array = sim.ecology_state["causes"]
	var out: Array = []
	var i: int = arr.size() - 1
	while i >= 0 and out.size() < maxi(1, limit):
		out.append((arr[i] as Dictionary).duplicate(true))
		i -= 1
	return out


## 累计统计快照（只读；H3/A7 用）：捕捞/捕猎/屠宰/养殖、迁徙、扰动、外部事件、未分类调整等。
static func stats_snapshot(sim) -> Dictionary:
	if not is_active(sim):
		return {}
	return (sim.ecology_state["stats"] as Dictionary).duplicate(true)


## 供 Pop/Integration 在建筑完工清地（Population._complete_site）时调用：
## 把被清掉的立木/浆果按 disturbance 入账并同步 expected，避免下一 tick 被误记为“采集 + 消费”而抬高
## harvest_pressure / 过采退化归因。Eco 不修改 Population；在 Pop 接线前，该归因问题记录在 docs/18 §10。
static func note_building_clearing(sim, region_idx: int, wood_removed: float, berries_removed: float) -> void:
	if not is_active(sim):
		return
	var ec: Dictionary = sim.ecology_state
	if region_idx < 0 or region_idx >= ec["regions"].size():
		return
	var w: float = maxf(0.0, wood_removed)
	var b: float = maxf(0.0, berries_removed)
	if w <= 0.0 and b <= 0.0:
		return
	var exp: Dictionary = ec["expected"]
	if w > 0.0:
		exp["region"]["wood"][region_idx] = maxf(0.0, float(exp["region"]["wood"][region_idx]) - w)
		exp["total"]["wood"] = maxf(0.0, float(exp["total"]["wood"]) - w)
		_add_sink(ec, "wood", "disturbance", w)
	if b > 0.0:
		exp["region"]["berries"][region_idx] = maxf(0.0, float(exp["region"]["berries"][region_idx]) - b)
		exp["total"]["berries"] = maxf(0.0, float(exp["total"]["berries"]) - b)
		_add_sink(ec, "berries", "disturbance", b)
	_update_ledger_checks(ec)
	_add_cause(sim, ec, "building_clearing", region_idx, "建筑清地：区域 %d 清理立木 %.0f、浆果 %.0f，按 disturbance 入账。" % [region_idx, w, b], {"wood": w, "berries": b})


static func carrying_capacity(sim, region_idx: int = -1) -> float:
	if not is_active(sim):
		return 0.0
	var ec: Dictionary = sim.ecology_state
	if region_idx >= 0 and region_idx < ec["regions"].size():
		return float(ec["regions"][region_idx].get("carrying_capacity", 0.0))
	var total: float = 0.0
	for reg in ec["regions"]:
		total += float(reg.get("carrying_capacity", 0.0))
	return total


static func pressure(sim, region_idx: int = -1) -> float:
	if not is_active(sim):
		return 0.0
	var ec: Dictionary = sim.ecology_state
	if region_idx >= 0 and region_idx < ec["regions"].size():
		return float(ec["regions"][region_idx].get("pressure", 0.0))
	var pop: int = 0
	var cap: float = 0.0
	for reg in ec["regions"]:
		pop += int(reg.get("population", 0))
		cap += float(reg.get("carrying_capacity", 0.0))
	return float(pop) / maxf(1.0, cap)


static func food_stock(sim, settlement_id: int = -1) -> float:
	if not is_active(sim):
		return 0.0
	var sid: int = settlement_id
	if sid < 0:
		sid = int(sim.default_settlement_id)
	# 只读：账户不存在时返回 0，不创建/不修改 by_settlement（E-R2-1）。
	return float(sim.ecology_state["food"]["by_settlement"].get(sid, 0.0))


static func food_available(sim, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {}
	var sid: int = settlement_id
	if sid < 0:
		sid = int(sim.default_settlement_id)
	return {
		"settlement_id": sid,
		"food_stock": food_stock(sim, sid),
		"berries_on_tiles": int(sim.total_berries),
		"note": "浆果为地块直食（Pop）；动物食物在 Eco 聚落食物账户，不重复计入 berries。",
	}


static func heating_demand(sim, region_idx: int = -1, settlement_id: int = -1) -> float:
	if not is_active(sim):
		return 0.0
	var s: Dictionary = season_info(sim)
	var sid: String = String(s["season_id"])
	var season: Dictionary = Content.ECOLOGY["seasons"].get(sid, {})
	var heat: float = float(season.get("heating", 0.0))
	var rate: float = float(Content.ECOLOGY["food"].get("heating_wood_per_person_per_day", 0.0))
	if heat <= 0.0 or rate <= 0.0:
		return 0.0
	var ec: Dictionary = sim.ecology_state
	var total: float = 0.0
	for r in range(ec["regions"].size()):
		if region_idx >= 0 and r != region_idx:
			continue
		var n: int = 0
		if settlement_id >= 0:
			for p in sim.persons:
				if p.alive and int(p.settlement_id) == settlement_id:
					if not sim.is_big_world() or sim.region_at_point(p.px, p.py) == r:
						n += 1
		else:
			n = int(ec["regions"][r].get("population", 0))
		total += float(n) * rate * heat
	return total


## 消耗取暖木材：仅按当前季节取暖系数从聚落木库存提取整数木材；返回消耗/需求/剩余。
## 实际扣减会在下一次生态 tick 对账时从 wood 的消耗中拆分为 heating（并在 stats.heating_wood_total 累计）。
static func consume_heating(sim, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "生态未启用。", "consumed": 0, "demand": 0.0}
	var sid: int = settlement_id
	if sid < 0:
		sid = int(sim.default_settlement_id)
	var s = sim.settlements.get(sid)
	if s == null:
		return {"ok": false, "reason": "聚落不存在：%d" % sid, "consumed": 0, "demand": 0.0}
	var demand: float = heating_demand(sim, -1, sid)
	var want: int = int(ceil(demand - 0.000001))
	if want <= 0:
		return {"ok": true, "consumed": 0, "demand": demand, "remaining": int(s.wood), "reason": ""}
	var consumed: int = mini(want, int(s.wood))
	if consumed <= 0:
		return {"ok": false, "consumed": 0, "demand": demand, "remaining": int(s.wood), "reason": "聚落没有可用取暖木材。"}
	# 如果木库存上限会阻止扣减？取出不受容量限制。
	var ec: Dictionary = sim.ecology_state
	s.wood = int(s.wood) - consumed
	ec["food"]["pending_heating"] = float(ec["food"].get("pending_heating", 0.0)) + float(consumed)
	ec["stats"]["heating_wood_total"] = float(ec["stats"].get("heating_wood_total", 0.0)) + float(consumed)
	_add_cause(sim, ec, "heating", -1, "取暖消耗木材 %d（聚落 %d，需求 %.2f/日）。" % [consumed, sid, demand], {"wood": consumed})
	return {"ok": true, "consumed": consumed, "demand": demand, "remaining": int(s.wood), "reason": ""}


## 生态维护：休耕/造林/恢复。提升区域内地块的演替进度并略微降低退化；不凭空增加存量。
static func restore(sim, region_idx: int = 0, effort: float = 1.0) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "生态未启用。"}
	var ec: Dictionary = sim.ecology_state
	if region_idx < 0 or region_idx >= ec["regions"].size():
		return {"ok": false, "reason": "区域索引无效。"}
	if effort <= 0.0 or is_nan(effort) or is_inf(effort):
		return {"ok": false, "reason": "effort 必须为正数。"}
	effort = clampf(effort, 0.05, 10.0)
	var rdef: Dictionary = sim.regions[region_idx]
	var tiles: Dictionary = ec["tiles"]
	var transitions: PackedFloat32Array = tiles["transition"]
	var stages: PackedInt32Array = tiles["stage"]
	var degraded: PackedFloat32Array = tiles["degradation"]
	var touched: int = 0
	var advanced: int = 0
	for y in range(int(rdef["y0"]), int(rdef["y1"]) + 1):
		for x in range(int(rdef["x0"]), int(rdef["x1"]) + 1):
			var idx: int = y * int(sim.cols) + x
			if int(sim.house_map[idx]) != 0 or int(sim.structure_map[idx]) != 0 or int(sim.site_map[idx]) != 0:
				continue
			var st: int = int(stages[idx])
			if st == STAGE_BARE or st == STAGE_GRASSLAND or st == STAGE_SHRUBLAND:
				transitions[idx] = clampf(float(transitions[idx]) + effort * 0.18, 0.0, 1.0)
				degraded[idx] = maxf(0.0, float(degraded[idx]) - 0.01 * effort)
				touched += 1
				if st == STAGE_BARE:
					stages[idx] = STAGE_GRASSLAND
					advanced += 1
			elif st == STAGE_FOREST:
				degraded[idx] = maxf(0.0, float(degraded[idx]) - 0.01 * effort)
				touched += 1
	tiles["transition"] = transitions
	tiles["stage"] = stages
	tiles["degradation"] = degraded
	_recompute_region_aggregates(sim, ec)
	_add_cause(sim, ec, "restore", region_idx, "生态维护（休耕/造林/恢复）：区域 %d 投入 %.2f，%d 格受益，%d 格进入恢复。" % [region_idx, effort, touched, advanced], {"effort": effort, "touched": touched})
	return {"ok": true, "region_id": region_idx, "touched": touched, "advanced": advanced, "effort": effort}


# ------------------------------------------------------------
# 工作/食物接口（供 D3 / Pop 调用；Eco 不驱动个体工作）
# ------------------------------------------------------------

## 列出聚落当前可执行的生态工作（不修改状态）。
static func work_options(sim, settlement_id: int = -1) -> Array:
	if not is_active(sim):
		return []
	var sid: int = settlement_id
	if sid < 0:
		sid = int(sim.default_settlement_id)
	if not sim.settlements.has(sid):
		return []
	var ec: Dictionary = sim.ecology_state
	var out: Array = []
	var regions: Array = _work_regions(sim, sid)
	var fish_min: float = float(Content.ECOLOGY["species"]["fish"].get("min_harvest_stock", 1.0))
	var sheep_min: float = float(Content.ECOLOGY["species"]["sheep"].get("min_harvest_stock", 1.0))
	for reg_v in regions:
		var reg: int = int(reg_v)
		var r: Dictionary = ec["regions"][reg]
		var wild: float = float(r.get("sheep_wild", 0.0))
		var dom: float = float(r.get("sheep_domestic", 0.0))
		var fish: float = float(r.get("fish", 0.0))
		var sheep_cap: float = float(r.get("sheep_capacity", 0.0))
		var dom_cap: float = sheep_cap * float(Content.ECOLOGY["species"]["sheep"].get("domestic_max_share", 0.62))
		out.append({"work_type": "hunt", "region_id": reg, "available": wild, "feasible": wild >= sheep_min, "yield_per_unit": float(Content.ECOLOGY["species"]["sheep"].get("yield_food", 5.0)), "reason": "" if wild >= sheep_min else "野生绵羊不足"})
		out.append({"work_type": "fish", "region_id": reg, "available": fish, "feasible": fish >= fish_min, "yield_per_unit": float(Content.ECOLOGY["species"]["fish"].get("yield_food", 1.0)), "reason": "" if fish >= fish_min else "鱼类不足"})
		out.append({"work_type": "raise", "region_id": reg, "available": maxf(0.0, dom_cap - dom), "feasible": dom_cap - dom >= 1.0, "yield_per_unit": float(Content.ECOLOGY["species"]["sheep"].get("yield_food", 5.0)), "reason": "" if dom_cap - dom >= 1.0 else "草场承载已满"})
		out.append({"work_type": "slaughter", "region_id": reg, "available": dom, "feasible": dom >= sheep_min, "yield_per_unit": float(Content.ECOLOGY["species"]["sheep"].get("yield_food", 5.0)), "reason": "" if dom >= sheep_min else "家畜不足"})
	return out


## 执行一次生态工作：hunt（捕猎野生绵羊）/ fish（捕捞）/ raise（养殖增栏）/ slaughter（屠宰家畜）。
## 返回 {ok, reason, work_type, region_id, heads, yield, food_stock}；失败不产生任何状态变化。
static func work(sim, settlement_id: int, work_type: String, region_idx: int = -1, effort: float = 1.0) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "生态未启用。", "work_type": work_type}
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "聚落不存在：%d" % settlement_id, "work_type": work_type}
	if not ["hunt", "fish", "raise", "slaughter"].has(work_type):
		return {"ok": false, "reason": "未知生态工作：%s" % work_type, "work_type": work_type}
	if is_nan(effort) or is_inf(effort) or effort <= 0.0:
		return {"ok": false, "reason": "effort 必须为正数。", "work_type": work_type}
	var ec: Dictionary = sim.ecology_state
	var reg: int = _resolve_work_region(sim, settlement_id, region_idx, work_type)
	if reg < 0:
		return {"ok": false, "reason": "该聚落没有位于任何区域的成员，无法执行生态工作。", "work_type": work_type}
	var r: Dictionary = ec["regions"][reg]
	var heads: int = 0
	var food_yield: float = 0.0
	var fish_cfg: Dictionary = Content.ECOLOGY["species"]["fish"]
	var sheep_cfg: Dictionary = Content.ECOLOGY["species"]["sheep"]
	if work_type == "hunt":
		var y: float = float(sheep_cfg.get("yield_food", 5.0))
		var avail: float = float(r.get("sheep_wild", 0.0))
		heads = mini(int(floor(effort + 0.000001)), int(floor(avail + 0.000001)))
		if heads <= 0:
			return {"ok": false, "reason": "野生绵羊不足（当前 %.2f）。" % avail, "work_type": work_type, "region_id": reg}
		r["sheep_wild"] = maxf(0.0, avail - float(heads))
		food_yield = float(heads) * y
		ec["species"]["sheep"]["wild"][reg] = float(r["sheep_wild"])
		_add_flow(ec, "animal_food", "hunting", food_yield)
		ec["stats"]["sheep_hunted"] = float(ec["stats"].get("sheep_hunted", 0.0)) + float(heads)
	elif work_type == "fish":
		var y2: float = float(fish_cfg.get("yield_food", 1.0))
		var avail2: float = float(r.get("fish", 0.0))
		heads = mini(int(floor(effort + 0.000001)), int(floor(avail2 + 0.000001)))
		if heads <= 0:
			return {"ok": false, "reason": "鱼类不足（当前 %.2f）。" % avail2, "work_type": work_type, "region_id": reg}
		r["fish"] = maxf(0.0, avail2 - float(heads))
		food_yield = float(heads) * y2
		ec["species"]["fish"]["regions"][reg] = float(r["fish"])
		_add_flow(ec, "animal_food", "fishing", food_yield)
		ec["stats"]["fish_caught"] = float(ec["stats"].get("fish_caught", 0.0)) + float(heads)
	elif work_type == "raise":
		var y3: float = float(sheep_cfg.get("yield_food", 5.0))
		var dom: float = float(r.get("sheep_domestic", 0.0))
		var cap: float = float(r.get("sheep_capacity", 0.0)) * float(sheep_cfg.get("domestic_max_share", 0.62))
		heads = mini(int(floor(effort + 0.000001)), int(floor(maxf(0.0, cap - dom) + 0.000001)))
		if heads <= 0:
			return {"ok": false, "reason": "草场承载已满（家畜 %.2f / 上限 %.2f）。" % [dom, cap], "work_type": work_type, "region_id": reg}
		r["sheep_domestic"] = dom + float(heads)
		ec["species"]["sheep"]["domestic"][reg] = float(r["sheep_domestic"])
		food_yield = float(heads) * y3
		_add_source(ec, "animal_food", "births", food_yield)
		ec["stats"]["domestic_raised"] = float(ec["stats"].get("domestic_raised", 0.0)) + float(heads)
	else:
		var y4: float = float(sheep_cfg.get("yield_food", 5.0))
		var dom2: float = float(r.get("sheep_domestic", 0.0))
		heads = mini(int(floor(effort + 0.000001)), int(floor(dom2 + 0.000001)))
		if heads <= 0:
			return {"ok": false, "reason": "家畜不足（当前 %.2f）。" % dom2, "work_type": work_type, "region_id": reg}
		r["sheep_domestic"] = maxf(0.0, dom2 - float(heads))
		ec["species"]["sheep"]["domestic"][reg] = float(r["sheep_domestic"])
		food_yield = float(heads) * y4
		_add_flow(ec, "animal_food", "livestock", food_yield)
		ec["stats"]["livestock_slaughtered"] = float(ec["stats"].get("livestock_slaughtered", 0.0)) + float(heads)
	# 收成进入聚落食物账户：animal_food 内部转移（捕猎/捕捞/屠宰），或 births 已入账（养殖）。
	# 账户只在成功写入路径创建/修改（E-R2-1）；所有校验与 heads 计算已在上方完成，失败路径未改任何状态。
	ensure_settlement_account(sim, settlement_id)
	if work_type != "raise":
		ec["food"]["by_settlement"][settlement_id] = float(ec["food"]["by_settlement"].get(settlement_id, 0.0)) + food_yield
	_refresh_species_region_fields(sim, ec)
	_update_ledger_checks(ec)
	_add_cause(sim, ec, "work_" + work_type, reg, "区域 %d 聚落 %d 执行 %s：%d 头/尾，产出 %.1f 食物。" % [reg, settlement_id, work_type, heads, food_yield], {"settlement_id": settlement_id, "heads": heads, "food": food_yield})
	return {"ok": true, "reason": "", "work_type": work_type, "region_id": reg, "heads": heads, "yield": food_yield, "food_stock": food_stock(sim, settlement_id)}


## 消耗聚落动物食物（D1/D3 用）。返回实际消耗量；不为负、不超库存。
static func consume_food(sim, settlement_id: int = -1, amount: float = 1.0) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "生态未启用。", "consumed": 0.0, "remaining": 0.0}
	var sid: int = settlement_id
	if sid < 0:
		sid = int(sim.default_settlement_id)
	if not sim.settlements.has(sid):
		return {"ok": false, "reason": "聚落不存在：%d" % sid, "consumed": 0.0, "remaining": 0.0}
	if is_nan(amount) or is_inf(amount) or amount <= 0.0:
		return {"ok": false, "reason": "amount 必须为正数。", "consumed": 0.0, "remaining": food_stock(sim, sid)}
	var ec: Dictionary = sim.ecology_state
	# 只读检查库存；不存在账户/库存为 0 时失败且不创建账户（E-R2-1）。
	var stock: float = float(ec["food"]["by_settlement"].get(sid, 0.0))
	var consumed: float = minf(stock, amount)
	if consumed <= 0.0:
		return {"ok": false, "reason": "聚落食物库存为空。", "consumed": 0.0, "remaining": stock}
	ec["food"]["by_settlement"][sid] = stock - consumed
	_add_sink(ec, "animal_food", "consumption", consumed)
	_update_ledger_checks(ec)
	_add_cause(sim, ec, "food_consumed", -1, "聚落 %d 消耗动物食物 %.2f（余 %.2f）。" % [sid, consumed, stock - consumed], {"settlement_id": sid, "amount": consumed})
	return {"ok": true, "reason": "", "consumed": consumed, "remaining": stock - consumed}


# ------------------------------------------------------------
# 最小扰动：火 / 洪水 / 干旱 / 砍伐（区域级，确定性；不做完整灾害系统）
# ------------------------------------------------------------

static func disturb(sim, kind: String, region_idx: int = 0, severity: float = 0.5, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "生态未启用。"}
	if not ["fire", "flood", "drought", "logging"].has(kind):
		return {"ok": false, "reason": "未知扰动类型：%s" % kind}
	var ec: Dictionary = sim.ecology_state
	if region_idx < 0 or region_idx >= ec["regions"].size():
		return {"ok": false, "reason": "区域索引无效。"}
	if is_nan(severity) or is_inf(severity):
		return {"ok": false, "reason": "severity 无效。"}
	severity = clampf(severity, 0.05, 1.0)
	var rdef: Dictionary = sim.regions[region_idx]
	var tiles: Dictionary = ec["tiles"]
	var stages: PackedInt32Array = tiles["stage"]
	var moisture: PackedFloat32Array = tiles["moisture"]
	var soil: PackedFloat32Array = tiles["soil"]
	var fertility: PackedFloat32Array = tiles["fertility"]
	var degradation: PackedFloat32Array = tiles["degradation"]
	var vegetation: PackedFloat32Array = tiles["vegetation"]
	var transitions: PackedFloat32Array = tiles["transition"]
	var berries_lost: float = 0.0
	var wood_lost: float = 0.0
	var wood_washed: float = 0.0
	var deposited: int = 0
	var target_sid: int = settlement_id
	if target_sid < 0:
		target_sid = int(sim.default_settlement_id)
	var s_target = sim.settlements.get(target_sid) if kind == "logging" else null
	var deg_cap: float = float(Content.ECOLOGY["soil"].get("degradation_cap", 0.85))
	var wood_remaining_log: int = 0
	var salt: int = 7700 + int(sim.world_seed) * 131 + int(ec["tick_count"]) * 31 + region_idx * 17
	if kind == "logging":
		var total_wood_here: int = 0
		for y in range(int(rdef["y0"]), int(rdef["y1"]) + 1):
			for x in range(int(rdef["x0"]), int(rdef["x1"]) + 1):
				var idx0: int = y * int(sim.cols) + x
				var t0 = sim.world[y][x]
				if t0.terrain == "forest" and t0.wood_left > 0:
					total_wood_here += int(t0.wood_left)
		wood_remaining_log = int(ceil(float(total_wood_here) * severity))
	for y in range(int(rdef["y0"]), int(rdef["y1"]) + 1):
		for x in range(int(rdef["x0"]), int(rdef["x1"]) + 1):
			var idx: int = y * int(sim.cols) + x
			var t = sim.world[y][x]
			var st: int = int(stages[idx])
			if kind == "drought":
				if st == STAGE_WATER:
					continue
				moisture[idx] = clampf(float(moisture[idx]) * (1.0 - 0.55 * severity), 0.0, 1.0)
				vegetation[idx] = clampf(float(vegetation[idx]) * (1.0 - 0.22 * severity), 0.0, 1.0)
				transitions[idx] = clampf(float(transitions[idx]) * (1.0 - 0.35 * severity), 0.0, 1.0)
				if t.berries > 0:
					var lost_b: int = mini(int(t.berries), int(ceil(float(t.berries) * 0.25 * severity)))
					if lost_b > 0:
						t.berries -= lost_b
						berries_lost += float(lost_b)
				continue
			if kind == "logging":
				if t.terrain != "forest" or t.wood_left <= 0 or wood_remaining_log <= 0:
					continue
				var cut: int = mini(int(t.wood_left), wood_remaining_log)
				t.wood_left -= cut
				wood_remaining_log -= cut
				wood_lost += float(cut)
				# 砍伐造成林地退化/林下植被受损；反复高强度砍伐会使森林退化为灌丛。
				degradation[idx] = clampf(float(degradation[idx]) + 0.045 * severity, 0.0, deg_cap)
				vegetation[idx] = clampf(float(vegetation[idx]) * (1.0 - 0.08 * severity), 0.0, 1.0)
				transitions[idx] = 0.0
				continue
			var roll: float = Hashing.hash01(x, y, salt)
			if kind == "fire":
				if st == STAGE_WATER or st == STAGE_ALPINE:
					continue
				if roll < 0.30 + 0.55 * severity:
					var lb: int = int(t.berries)
					var lw: int = int(t.wood_left)
					berries_lost += float(lb)
					wood_lost += float(lw)
					t.berries = 0
					t.berry_cap = 0
					t.bush = false
					t.regrow = 0.0
					t.wood_left = 0
					t.wood_cap = 0
					t.wood_regrow = 0.0
					if t.terrain == "forest":
						t.terrain = "grass"
					stages[idx] = STAGE_BARE
					transitions[idx] = 0.0
					fertility[idx] = clampf(float(fertility[idx]) * (1.0 - 0.25 * severity), 0.0, 1.0)
					soil[idx] = clampf(float(soil[idx]) * (1.0 - 0.15 * severity), 0.0, 1.0)
					vegetation[idx] = clampf(float(vegetation[idx]) * (1.0 - 0.65 * severity), 0.0, 1.0)
					degradation[idx] = clampf(float(degradation[idx]) + 0.22 * severity, 0.0, deg_cap)
			elif kind == "flood":
				if st == STAGE_WATER:
					continue
				if roll < 0.25 + 0.55 * severity:
					moisture[idx] = clampf(float(moisture[idx]) + 0.30 * severity, 0.0, 1.0)
					fertility[idx] = clampf(float(fertility[idx]) * (1.0 - 0.18 * severity), 0.0, 1.0)
					soil[idx] = clampf(float(soil[idx]) * (1.0 - 0.12 * severity), 0.0, 1.0)
					vegetation[idx] = clampf(float(vegetation[idx]) * (1.0 - 0.30 * severity), 0.0, 1.0)
					degradation[idx] = clampf(float(degradation[idx]) + 0.10 * severity, 0.0, deg_cap)
					if t.berries > 0:
						var lb2: int = mini(int(t.berries), int(ceil(float(t.berries) * 0.30 * severity)))
						if lb2 > 0:
							t.berries -= lb2
							berries_lost += float(lb2)
					if st == STAGE_FOREST and severity >= 0.5:
						berries_lost += float(t.berries)
						wood_lost += float(t.wood_left)
						t.berries = 0
						t.berry_cap = 0
						t.wood_left = 0
						t.wood_cap = 0
						t.wood_regrow = 0.0
						t.bush = false
						if t.terrain == "forest":
							t.terrain = "grass"
						stages[idx] = STAGE_GRASSLAND
						transitions[idx] = 0.0
					elif st == STAGE_SHRUBLAND and severity >= 0.7:
						stages[idx] = STAGE_GRASSLAND
						transitions[idx] = 0.0
	tiles["moisture"] = moisture
	tiles["soil"] = soil
	tiles["fertility"] = fertility
	tiles["degradation"] = degradation
	tiles["vegetation"] = vegetation
	tiles["transition"] = transitions
	tiles["stage"] = stages
	var exp: Dictionary = ec["expected"]
	var de: Dictionary = Content.ECOLOGY
	# 直接损失/转移入账，并同步 expected（避免下一 tick 把扰动损失误判为采集）。
	if kind == "logging":
		if wood_lost > 0.0:
			# 砍伐先按 flows.harvest 记流量；入库受聚落木容量限制，超出/无收储部分按 disturbance 损失。
			exp["region"]["wood"][region_idx] = maxf(0.0, float(exp["region"]["wood"][region_idx]) - wood_lost)
			_add_flow(ec, "wood", "harvest", wood_lost)
			var room: int = 0
			if s_target != null:
				room = maxi(0, int(sim.settlement_wood_capacity(target_sid)) - int(s_target.wood))
			deposited = mini(int(wood_lost), room)
			if deposited > 0:
				s_target.wood = int(s_target.wood) + deposited
			var lost_unstored: float = wood_lost - float(deposited)
			if lost_unstored > 0.0:
				exp["total"]["wood"] = maxf(0.0, float(exp["total"]["wood"]) - lost_unstored)
				_add_sink(ec, "wood", "disturbance", lost_unstored)
	else:
		if berries_lost > 0.0:
			exp["region"]["berries"][region_idx] = maxf(0.0, float(exp["region"]["berries"][region_idx]) - berries_lost)
			exp["total"]["berries"] = maxf(0.0, float(exp["total"]["berries"]) - berries_lost)
			_add_sink(ec, "berries", "disturbance", berries_lost)
		if wood_lost > 0.0:
			exp["region"]["wood"][region_idx] = maxf(0.0, float(exp["region"]["wood"][region_idx]) - wood_lost)
			exp["total"]["wood"] = maxf(0.0, float(exp["total"]["wood"]) - wood_lost)
			_add_sink(ec, "wood", "disturbance", wood_lost)
	sim.total_berries = _count_berries(sim)
	tiles["stage"] = stages
	ec["stats"]["disturbances"] = int(ec["stats"].get("disturbances", 0)) + 1
	_recompute_region_aggregates(sim, ec)
	_update_ledger_checks(ec)
	_add_cause(sim, ec, "disturb_" + kind, region_idx, "区域 %d 发生%s（强度 %.2f）：损失浆果 %.0f、木材 %.0f%s。" % [region_idx, _disturb_name(kind), severity, berries_lost, wood_lost, ("，入库 %d" % deposited) if deposited > 0 else ""], {"kind": kind, "severity": severity, "berries_lost": berries_lost, "wood_lost": wood_lost, "deposited": deposited})
	Events.log(sim, "区域 %s 发生%s，生态受到扰动。" % [String(rdef.get("name", str(region_idx))), _disturb_name(kind)], "nature")
	return {"ok": true, "kind": kind, "region_id": region_idx, "severity": severity, "berries_lost": berries_lost, "wood_lost": wood_lost, "wood_deposited": deposited}


static func _disturb_name(kind: String) -> String:
	match kind:
		"fire": return "火灾"
		"flood": return "洪水"
		"drought": return "干旱"
		"logging": return "砍伐"
	return kind


# ------------------------------------------------------------
# 外部输入/神之手段（由 Sim 门面在改动地块/创建聚落前后调用）
# ------------------------------------------------------------

static func external_begin(sim) -> void:
	if not is_active(sim):
		return
	sim.ecology_state["_external_before"] = _measure(sim)


## 结束一次外部改动：比较前后实际池，记录 external 来源/去向并同步 expected。
## refresh_terrain=true 用于地形编辑后重建静态派生（邻水、保留率、基础土肥、区域水容量）。
static func external_end(sim, cause: String = "神之手", refresh_terrain: bool = false) -> void:
	if not is_active(sim):
		return
	var ec: Dictionary = sim.ecology_state
	var before: Variant = ec.get("_external_before", null)
	if not (before is Dictionary):
		return
	ec.erase("_external_before")
	var after: Dictionary = _measure(sim)
	var b: Dictionary = before
	var exp: Dictionary = ec["expected"]
	var total_changed: bool = false
	for res in STOCK_RESOURCES:
		var d: float = float(after[res]) - float(b.get(res, 0.0))
		if absf(d) <= 0.0000001:
			continue
		if d > 0.0:
			_add_source(ec, res, "external", d)
		else:
			_add_sink(ec, res, "external", -d)
		exp["total"][res] = float(exp["total"].get(res, 0.0)) + d
		total_changed = true
	for res in STOCK_RESOURCES:
		for r in range(ec["regions"].size()):
			var d2: float = float(after["region_" + res][r]) - float(b.get("region_" + res, [])[r])
			if absf(d2) > 0.0000001:
				exp["region"][res][r] = float(exp["region"][res][r]) + d2
				total_changed = true
	if refresh_terrain:
		_refresh_static_fields(sim, ec, true)
		_resync_stages_after_edit(sim, ec)
		_refresh_region_view_all(sim, ec)
	if total_changed:
		ec["stats"]["external_events"] = int(ec["stats"].get("external_events", 0)) + 1
		var summary: Array = []
		for res in STOCK_RESOURCES:
			var d3: float = float(after[res]) - float(b.get(res, 0.0))
			if absf(d3) > 0.0000001:
				summary.append("%s %+d" % [_res_name(res), int(round(d3))])
		_add_cause(sim, ec, "external", -1, "%s：%s。" % [cause, "、".join(summary)], {"cause": cause})
	_update_ledger_checks(ec)


# ------------------------------------------------------------
# Tick：对账 -> 气候/水文 -> 地块 -> 物种 -> 食物 -> 归类/校验
# ------------------------------------------------------------

static func tick(sim, dt: float) -> void:
	if not is_active(sim):
		return
	if is_nan(dt) or is_inf(dt) or dt <= 0.0:
		return
	var ec: Dictionary = sim.ecology_state
	var dt_days: float = dt / float(Cfg.CYCLE)
	ec["tick_count"] = int(ec.get("tick_count", 0)) + 1
	# 1) 期初对账：把上次 tick 之后 Pop 的采集/食用/消耗/建造与未知外部变化归类入账。
	_reconcile_tick(sim, ec, dt)
	# 2) 天气与水文
	_update_hydrology(sim, ec, dt_days, true)
	# 3) 压力（用本 tick 对账得到的采集量与上一 tick 的产能/承载）
	_refresh_population_fields(sim, ec)
	for r in range(ec["regions"].size()):
		_compute_region_pressure(sim, ec, r, dt)
	# 4) 地块：含水量/退化/演替/土壤肥力/植被/承载/再生
	_update_tiles(sim, ec, dt, dt_days)
	# 5) 区域汇总（承载、种群容量、压力）
	_recompute_region_aggregates(sim, ec)
	# 6) 物种：繁殖/死亡/迁徙/过度放牧死亡
	_update_species(sim, ec, dt_days)
	_refresh_species_region_fields(sim, ec)
	# 7) 食物腐败
	_update_food_spoilage(sim, ec, dt_days)
	# 8) 期末同步 expected / 账本 closing / 校验
	_finalize_tick(sim, ec)
	# 9) 季节切换原因/日志
	var sid_now: String = TimeModule.season_id(int(sim.day))
	if String(ec["stats"].get("last_season", "")) != sid_now:
		ec["stats"]["last_season"] = sid_now
		ec["stats"]["last_year"] = TimeModule.year_of(int(sim.day))
		ec["stats"]["season_changes"] = int(ec["stats"].get("season_changes", 0)) + 1
		var season_name: String = TimeModule.season_name(int(sim.day))
		_add_cause(sim, ec, "season", -1, "季节更替：进入%s（第 %d 年第 %d 天）。" % [season_name, TimeModule.year_of(int(sim.day)), TimeModule.day_of_year(int(sim.day))], {"season_id": sid_now})
		Events.log(sim, "季节更替：进入%s。" % season_name, "nature")


static func _reconcile_tick(sim, ec: Dictionary, dt: float) -> void:
	var actual: Dictionary = _measure(sim)
	var exp: Dictionary = ec["expected"]
	var dt_days: float = maxf(dt / float(Cfg.CYCLE), 0.000001)
	for res in STOCK_RESOURCES:
		var e: float = float(exp["total"].get(res, 0.0))
		var a: float = float(actual[res])
		var unrec: float = e - a
		if unrec > 0.000001:
			if res == "wood":
				var pending: float = float(ec["food"].get("pending_heating", 0.0))
				var heat: float = minf(pending, unrec)
				if heat > 0.0:
					_add_sink(ec, "wood", "heating", heat)
					ec["food"]["pending_heating"] = maxf(0.0, pending - heat)
				var rest: float = unrec - heat
				if rest > 0.000001:
					_add_sink(ec, "wood", "consumption", rest)
			else:
				_add_sink(ec, res, "consumption", unrec)
		elif unrec < -0.000001:
			_add_source(ec, res, "external", -unrec)
			if res == "wood":
				ec["food"]["pending_heating"] = 0.0
		exp["total"][res] = a
	# 区域地块池变化：减少 = 采集/开采；增加 = 未入账外部输入
	var wood_harvest_sum: float = 0.0
	var berry_harvest_sum: float = 0.0
	var stone_extract_sum: float = 0.0
	var iron_extract_sum: float = 0.0
	for r in range(ec["regions"].size()):
		var reg: Dictionary = ec["regions"][r]
		var hb: float = maxf(0.0, float(exp["region"]["berries"][r]) - float(actual["region_berries"][r]))
		var hw: float = maxf(0.0, float(exp["region"]["wood"][r]) - float(actual["region_wood"][r]))
		var hs: float = maxf(0.0, float(exp["region"]["stone"][r]) - float(actual["region_stone"][r]))
		var hi: float = maxf(0.0, float(exp["region"]["iron"][r]) - float(actual["region_iron"][r]))
		reg["harvest_berries"] = hb
		reg["harvest_wood"] = hw
		reg["harvest_stone"] = hs
		reg["harvest_iron"] = hi
		reg["harvest_berries_total"] = float(reg.get("harvest_berries_total", 0.0)) + hb
		reg["harvest_wood_total"] = float(reg.get("harvest_wood_total", 0.0)) + hw
		berry_harvest_sum += hb
		wood_harvest_sum += hw
		stone_extract_sum += hs
		iron_extract_sum += hi
		exp["region"]["berries"][r] = float(actual["region_berries"][r])
		exp["region"]["wood"][r] = float(actual["region_wood"][r])
		exp["region"]["stone"][r] = float(actual["region_stone"][r])
		exp["region"]["iron"][r] = float(actual["region_iron"][r])
		# 采集压力在 _compute_region_pressure 中使用（按日折算）。
		reg["harvest_berries_per_day"] = hb / dt_days
		reg["harvest_wood_per_day"] = hw / dt_days
	_add_flow(ec, "berries", "harvest", berry_harvest_sum)
	_add_flow(ec, "wood", "harvest", wood_harvest_sum)
	_add_flow(ec, "stone", "extracted", stone_extract_sum)
	_add_flow(ec, "iron", "extracted", iron_extract_sum)


static func _compute_region_pressure(sim, ec: Dictionary, r: int, dt: float) -> void:
	var reg: Dictionary = ec["regions"][r]
	var E: Dictionary = Content.ECOLOGY
	var soil_cfg: Dictionary = E["soil"]
	var sheep_cfg: Dictionary = E["species"]["sheep"]
	var dt_days: float = maxf(dt / float(Cfg.CYCLE), 0.000001)
	var sustainable_berry: float = maxf(1.0, float(reg.get("berry_cap_sum", 1.0)) * 0.35)
	var sustainable_wood: float = maxf(1.0, float(reg.get("wood_cap_sum", 1.0)) * 0.12)
	var p_berry: float = float(reg.get("harvest_berries_per_day", 0.0)) / sustainable_berry
	var p_wood: float = float(reg.get("harvest_wood_per_day", 0.0)) / sustainable_wood
	var harvest_pressure: float = maxf(p_berry, p_wood)
	var sheep_units: float = float(reg.get("sheep_wild", 0.0)) + float(reg.get("sheep_domestic", 0.0))
	var sheep_cap: float = maxf(1.0, float(reg.get("sheep_capacity", 1.0)))
	var grazing_pressure: float = sheep_units / sheep_cap
	var human_pressure: float = float(reg.get("population", 0)) / maxf(1.0, float(reg.get("carrying_capacity", 1.0)))
	reg["harvest_pressure"] = harvest_pressure
	reg["grazing_pressure"] = grazing_pressure
	reg["human_pressure"] = human_pressure
	var graz_threshold: float = float(soil_cfg.get("grazing_pressure_threshold", 0.90))
	var over: float = maxf(0.0, harvest_pressure - 1.0) + maxf(0.0, human_pressure - 1.0)
	var graz_over: float = maxf(0.0, grazing_pressure - graz_threshold)
	var gain: float = float(soil_cfg["degradation_gain_per_day"]) * over + float(sheep_cfg.get("grazing_degradation_scale", 0.0)) * graz_over
	var recovery: float = 0.0
	if harvest_pressure < 0.85 and human_pressure < 1.0 and grazing_pressure < graz_threshold:
		recovery = float(soil_cfg["degradation_recovery_per_day"])
	reg["degradation_delta"] = (gain - recovery) * dt_days
	# 记录每 tick 的实际增减（用于原因日志/可解释）。
	reg["_deg_gain"] = gain * dt_days
	reg["_deg_recovery"] = recovery * dt_days


static func _update_tiles(sim, ec: Dictionary, dt: float, dt_days: float) -> void:
	var E: Dictionary = Content.ECOLOGY
	var tiles: Dictionary = ec["tiles"]
	var stages: PackedInt32Array = tiles["stage"]
	var moisture: PackedFloat32Array = tiles["moisture"]
	var soil: PackedFloat32Array = tiles["soil"]
	var fertility: PackedFloat32Array = tiles["fertility"]
	var degradation: PackedFloat32Array = tiles["degradation"]
	var vegetation: PackedFloat32Array = tiles["vegetation"]
	var transitions: PackedFloat32Array = tiles["transition"]
	var static_arr: Dictionary = ec["static"]
	var retention: PackedFloat32Array = static_arr["retention"]
	var base_soil: PackedFloat32Array = static_arr["base_soil"]
	var base_fertility: PackedFloat32Array = static_arr["base_fertility"]
	var regrowth: PackedFloat32Array = static_arr["regrowth"]
	var water_prox: PackedFloat32Array = static_arr["water_prox"]
	var season: Dictionary = E["seasons"].get(TimeModule.season_id(int(sim.day)), {})
	var growth_mult: float = float(season.get("growth_mult", 1.0))
	var berry_mult: float = float(season.get("berry_mult", 1.0))
	var wood_mult: float = float(season.get("wood_mult", 1.0))
	var soil_cfg: Dictionary = E["soil"]
	var succ: Dictionary = E["succession"]
	var succ_days: Dictionary = {"bare": maxf(0.1, float(succ.get("bare_to_grass_days", 8.0))), "grass": maxf(0.1, float(succ.get("grass_to_shrub_days", 10.0))), "shrub": maxf(0.1, float(succ.get("shrub_to_forest_days", 22.0)))}
	var cond_g2s: Dictionary = succ.get("grass_to_shrub", {})
	var cond_s2f: Dictionary = succ.get("shrub_to_forest", {})
	var cond_b2g: Dictionary = succ.get("bare_to_grass", {})
	var targets: Dictionary = succ.get("vegetation_targets", {})
	var stage_names: Array = Content.ECOLOGY_STAGE_ORDER
	var deg_cap: float = float(soil_cfg.get("degradation_cap", 0.85))
	var base_fert_mult: float = float(soil_cfg.get("base_fertility_mult", 1.0))
	var ber_rg: float = 24.0
	if sim.has_method("berry_regrow_time"):
		ber_rg = maxf(1.0, float(sim.berry_regrow_time()))
	var wood_rg: float = maxf(1.0, float(Cfg.WOOD_REGROW_TIME))
	var growth_berries: float = 0.0
	var growth_wood: float = 0.0
	var lost_wood_by_decline: float = 0.0
	var transition_events: Array = []
	var cols: int = int(sim.cols)
	# 每 tick 预计算一次松弛系数/阈值/权重，避免在 8640 格循环内重复 exp()/字典查找。
	var hd: Dictionary = E["hydrology"]
	var km: float = 1.0 - exp(-float(hd.get("moisture_relax_per_day", 0.45)) * dt_days)
	var kv: float = 1.0 - exp(-0.15 * dt_days)
	var kf_rec: float = 1.0 - exp(-float(soil_cfg.get("fertility_recovery_per_day", 0.04)) * dt_days)
	var kf_rel: float = 1.0 - exp(-float(soil_cfg.get("fertility_relax_per_day", 0.06)) * dt_days)
	var ks: float = 1.0 - exp(-float(soil_cfg.get("soil_relax_per_day", 0.03)) * dt_days)
	var stage_veg: Array = []
	for sn in stage_names:
		stage_veg.append(float(targets.get(String(sn), 0.45)))
	var wi_w: float = float(hd.get("water_index_weight", 0.3))
	var rain_w: float = float(hd.get("rain_weight", 0.3))
	var prox_w: float = float(hd.get("water_prox_weight", 0.35))
	var ret_w: float = float(hd.get("retention_weight", 0.15))
	var rain_scale: float = maxf(0.001, float(hd.get("rain_index_scale", 3.5)))
	var m_floor: float = float(hd.get("moisture_floor", 0.08))
	var m_ceil: float = float(hd.get("moisture_ceiling", 0.98))
	var g2s_m: float = float(cond_g2s.get("min_moisture", 0.34))
	var g2s_f: float = float(cond_g2s.get("min_fertility", 0.32))
	var g2s_d: float = float(cond_g2s.get("max_degradation", 0.40))
	var g2s_v: float = float(cond_g2s.get("min_vegetation", 0.40))
	var s2f_m: float = float(cond_s2f.get("min_moisture", 0.42))
	var s2f_f: float = float(cond_s2f.get("min_fertility", 0.45))
	var s2f_d: float = float(cond_s2f.get("max_degradation", 0.25))
	var s2f_v: float = float(cond_s2f.get("min_vegetation", 0.58))
	var b2g_m: float = float(cond_b2g.get("min_moisture", 0.22))
	var b2g_f: float = float(cond_b2g.get("min_fertility", 0.12))
	var b2g_d: float = float(cond_b2g.get("max_degradation", 0.65))
	var inv_b2g: float = 1.0 / float(succ_days["bare"])
	var inv_g2s: float = 1.0 / float(succ_days["grass"])
	var inv_s2f: float = 1.0 / float(succ_days["shrub"])
	var inv_forest: float = 1.0 / 18.0
	for r in range(ec["regions"].size()):
		var rdef: Dictionary = sim.regions[r]
		var reg: Dictionary = ec["regions"][r]
		var deg_delta: float = float(reg.get("degradation_delta", 0.0))
		var temp_c: float = float(reg.get("temperature_c", 12.0))
		var reg_wcap: float = maxf(1.0, float(reg.get("water_capacity", 1.0)))
		var reg_wi: float = clampf(float(reg.get("water_stock", 0.0)) / reg_wcap, 0.0, 1.0)
		var reg_ri: float = clampf(float(reg.get("rain_mm", 0.0)) / rain_scale, 0.0, 1.5)
		var reg_m_base: float = reg_wi * wi_w + reg_ri * rain_w
		var temp_low: bool = temp_c < 0.0
		for y in range(int(rdef["y0"]), int(rdef["y1"]) + 1):
			for x in range(int(rdef["x0"]), int(rdef["x1"]) + 1):
				var idx: int = y * cols + x
				var t = sim.world[y][x]
				var st: int = int(stages[idx])
				var built: bool = int(sim.house_map[idx]) != 0 or int(sim.structure_map[idx]) != 0 or int(sim.site_map[idx]) != 0
				# 建筑完工清地（Pop._complete_site，非 Eco 写范围）会把森林/灌丛/湿地改为草地并清资源；
				# 这里在下一 tick 纠正被占用格的演替阶段，避免承载/羊栖息地/地图模式仍按旧植被计。
				if built and (st == STAGE_FOREST or st == STAGE_SHRUBLAND or st == STAGE_WETLAND):
					st = STAGE_GRASSLAND
					stages[idx] = st
					transitions[idx] = 0.0
				if st == STAGE_WATER:
					moisture[idx] = 1.0
					vegetation[idx] = 0.0
					degradation[idx] = 0.0
					soil[idx] = 0.0
					fertility[idx] = 0.0
					transitions[idx] = 0.0
					continue
				# 含水量向目标松弛
				var m_target: float = reg_m_base + float(water_prox[idx]) * prox_w + float(retention[idx]) * ret_w
				if temp_low:
					m_target *= 0.82
				m_target = clampf(m_target, m_floor, m_ceil)
				var m_now: float = float(moisture[idx]) + (m_target - float(moisture[idx])) * km
				moisture[idx] = clampf(m_now, 0.0, 1.0)
				# 退化速率（区域压力 × 地块干燥/低植被放大）
				if st != STAGE_ALPINE and absf(deg_delta) > 0.0000001:
					var local_factor: float = 0.75 + 0.5 * maxf(0.0, 1.0 - m_now)
					degradation[idx] = clampf(float(degradation[idx]) + deg_delta * local_factor, 0.0, deg_cap)
				# 演替/退化
				if st == STAGE_BARE or st == STAGE_GRASSLAND or st == STAGE_SHRUBLAND or st == STAGE_FOREST:
					if st == STAGE_BARE:
						if not built and m_now >= b2g_m and float(fertility[idx]) >= b2g_f and float(degradation[idx]) <= b2g_d:
							transitions[idx] = float(transitions[idx]) + dt_days * inv_b2g
						else:
							transitions[idx] = maxf(0.0, float(transitions[idx]) - dt_days * inv_b2g * 0.5)
						if float(transitions[idx]) >= 1.0:
							stages[idx] = STAGE_GRASSLAND
							transitions[idx] = 0.0
							t.terrain = "grass"
							transition_events.append([r, x, y, "bare_to_grass"])
					elif st == STAGE_GRASSLAND:
						if not built and m_now >= g2s_m and float(fertility[idx]) >= g2s_f and float(degradation[idx]) <= g2s_d and float(vegetation[idx]) >= g2s_v:
							transitions[idx] = float(transitions[idx]) + dt_days * inv_g2s
						else:
							transitions[idx] = maxf(0.0, float(transitions[idx]) - dt_days * inv_g2s * 0.5)
						if float(transitions[idx]) >= 1.0:
							stages[idx] = STAGE_SHRUBLAND
							transitions[idx] = 0.0
							if t.berry_cap < 1:
								t.berry_cap = 1
							t.bush = true
							transition_events.append([r, x, y, "grass_to_shrub"])
					elif st == STAGE_SHRUBLAND:
						if not built and m_now >= s2f_m and float(fertility[idx]) >= s2f_f and float(degradation[idx]) <= s2f_d and float(vegetation[idx]) >= s2f_v:
							transitions[idx] = float(transitions[idx]) + dt_days * inv_s2f
						else:
							transitions[idx] = maxf(0.0, float(transitions[idx]) - dt_days * inv_s2f * 0.5)
						if float(transitions[idx]) >= 1.0:
							stages[idx] = STAGE_FOREST
							transitions[idx] = 0.0
							t.terrain = "forest"
							t.wood_cap = maxi(int(t.wood_cap), int(Cfg.WOOD_PER_TREE))
							t.bush = false
							transition_events.append([r, x, y, "shrub_to_forest"])
					elif st == STAGE_FOREST and not built:
						# 森林严重退化 -> 灌丛（次生演替）；损失残存立木按 disturbance 记账。
						if float(degradation[idx]) >= 0.72:
							transitions[idx] = float(transitions[idx]) + dt_days * inv_forest
						else:
							transitions[idx] = maxf(0.0, float(transitions[idx]) - dt_days * inv_forest)
						if float(transitions[idx]) >= 1.0:
							var lost_w: int = int(t.wood_left)
							if lost_w > 0:
								lost_wood_by_decline += float(lost_w)
							t.wood_left = 0
							t.wood_cap = 0
							t.wood_regrow = 0.0
							if t.terrain == "forest":
								t.terrain = "grass"
							if t.berry_cap < 1:
								t.berry_cap = 1
							t.bush = true
							stages[idx] = STAGE_SHRUBLAND
							transitions[idx] = 0.0
							transition_events.append([r, x, y, "forest_decline_to_shrub"])
				# 植被/土壤/肥力向目标松弛
				var veg_target: float = float(stage_veg[st]) if st >= 0 and st < stage_veg.size() else 0.45
				veg_target *= 0.55 + 0.45 * clampf(float(moisture[idx]) / 0.50, 0.0, 1.0)
				veg_target *= 0.70 + 0.30 * clampf(float(fertility[idx]) / 0.50, 0.0, 1.0)
				veg_target *= 1.0 - 0.25 * float(degradation[idx])
				veg_target = clampf(veg_target, 0.0, 1.0)
				vegetation[idx] = clampf(float(vegetation[idx]) + (veg_target - float(vegetation[idx])) * kv, 0.0, 1.0)
				var fert_target: float = float(base_fertility[idx]) * base_fert_mult
				fert_target *= maxf(0.0, 1.0 - 0.55 * float(degradation[idx]))
				fert_target *= 0.70 + 0.30 * clampf(float(soil[idx]), 0.0, 1.0)
				fert_target *= 0.80 + 0.20 * clampf(float(moisture[idx]) / 0.60, 0.0, 1.0)
				fert_target = clampf(fert_target, 0.0, 1.0)
				var kf: float = kf_rec if fert_target > float(fertility[idx]) else kf_rel
				fertility[idx] = clampf(float(fertility[idx]) + (fert_target - float(fertility[idx])) * kf, 0.0, 1.0)
				var soil_target: float = float(base_soil[idx]) * maxf(0.0, 1.0 - float(soil_cfg.get("soil_degradation_loss", 0.35)) * float(degradation[idx]))
				soil_target *= 0.75 + 0.25 * float(vegetation[idx])
				soil_target = clampf(soil_target, 0.0, 1.0)
				soil[idx] = clampf(float(soil[idx]) + (soil_target - float(soil[idx])) * ks, 0.0, 1.0)
				# 再生：浆果/木材
				var site_factor: float = clampf(float(moisture[idx]) / 0.45, 0.0, 1.2) * clampf(float(fertility[idx]) / 0.50, 0.0, 1.2) * (1.0 - 0.55 * float(degradation[idx])) * float(regrowth[idx])
				if t.berry_cap > 0 and t.berries < t.berry_cap:
					var bfactor: float = site_factor * growth_mult * berry_mult
					t.regrow = float(t.regrow) + dt * bfactor
					if t.regrow >= ber_rg:
						var gain_b: int = mini(int(t.berry_cap) - int(t.berries), int(floor(t.regrow / ber_rg)))
						if gain_b > 0:
							t.regrow -= float(gain_b) * ber_rg
							t.berries += gain_b
							growth_berries += float(gain_b)
					elif t.regrow < 0.0:
						t.regrow = 0.0
				elif t.berries >= t.berry_cap:
					t.regrow = 0.0
				if (st == STAGE_FOREST or t.terrain == "forest") and t.wood_cap > 0 and t.wood_left < t.wood_cap:
					var wfactor: float = site_factor * growth_mult * wood_mult
					t.wood_regrow = float(t.wood_regrow) + dt * wfactor
					if t.wood_regrow >= wood_rg:
						var gain_w: int = mini(int(t.wood_cap) - int(t.wood_left), int(floor(t.wood_regrow / wood_rg)))
						if gain_w > 0:
							t.wood_regrow -= float(gain_w) * wood_rg
							t.wood_left += gain_w
							growth_wood += float(gain_w)
					elif t.wood_regrow < 0.0:
						t.wood_regrow = 0.0
				elif t.wood_left >= t.wood_cap:
					t.wood_regrow = 0.0
	# 回写阶段/转移数组（局部引用修改后重新赋值，保险）
	tiles["stage"] = stages
	tiles["transition"] = transitions
	tiles["moisture"] = moisture
	tiles["soil"] = soil
	tiles["fertility"] = fertility
	tiles["degradation"] = degradation
	tiles["vegetation"] = vegetation
	ec["static"] = static_arr
	# 记录再生源 / 损失汇；更新 expected（期末统一设置）。
	if growth_berries > 0.0:
		_add_source(ec, "berries", "regeneration", growth_berries)
		sim.total_berries = int(sim.total_berries) + int(growth_berries)
	if growth_wood > 0.0:
		_add_source(ec, "wood", "regeneration", growth_wood)
	if lost_wood_by_decline > 0.0:
		_add_sink(ec, "wood", "disturbance", lost_wood_by_decline)
		ec["stats"]["forest_decline"] = int(ec["stats"].get("forest_decline", 0)) + 1
		_add_cause(sim, ec, "forest_decline", -1, "严重退化导致森林退为灌丛，损失立木 %.0f。" % lost_wood_by_decline, {"wood_lost": lost_wood_by_decline})
	if not transition_events.is_empty():
		var n_g2s: int = 0
		var n_s2f: int = 0
		var n_b2g: int = 0
		var n_dec: int = 0
		for ev in transition_events:
			var kind2: String = String(ev[3])
			if kind2 == "grass_to_shrub":
				n_g2s += 1
			elif kind2 == "shrub_to_forest":
				n_s2f += 1
			elif kind2 == "bare_to_grass":
				n_b2g += 1
			elif kind2 == "forest_decline_to_shrub":
				n_dec += 1
		ec["stats"]["succession_events"] = int(ec["stats"].get("succession_events", 0)) + transition_events.size()
		if n_g2s > 0 or n_s2f > 0 or n_b2g > 0 or n_dec > 0:
			var bits: Array = []
			if n_b2g > 0: bits.append("裸地→草地 %d" % n_b2g)
			if n_g2s > 0: bits.append("草地→灌丛 %d" % n_g2s)
			if n_s2f > 0: bits.append("灌丛→森林 %d" % n_s2f)
			if n_dec > 0: bits.append("森林退化→灌丛 %d" % n_dec)
			_add_cause(sim, ec, "succession", -1, "演替推进：" + "、".join(bits) + "。", {"grass_to_shrub": n_g2s, "shrub_to_forest": n_s2f, "bare_to_grass": n_b2g, "forest_decline": n_dec})


static func _update_species(sim, ec: Dictionary, dt_days: float) -> void:
	var E: Dictionary = Content.ECOLOGY
	var season: Dictionary = E["seasons"].get(TimeModule.season_id(int(sim.day)), {})
	var fish_cfg: Dictionary = E["species"]["fish"]
	var sheep_cfg: Dictionary = E["species"]["sheep"]
	var fish_y: float = float(fish_cfg.get("yield_food", 1.0))
	var sheep_y: float = float(sheep_cfg.get("yield_food", 5.0))
	var fish_arr: Array = ec["species"]["fish"]["regions"]
	var wild_arr: Array = ec["species"]["sheep"]["wild"]
	var dom_arr: Array = ec["species"]["sheep"]["domestic"]
	var n: int = ec["regions"].size()
	var wild_after: Array = []
	var dom_after: Array = []
	var births_units: float = 0.0
	var deaths_units: float = 0.0
	var fish_out: Array = []
	var fish_in: Array = []
	for i in range(n):
		fish_out.append(0.0)
		fish_in.append(0.0)
		wild_after.append(0.0)
		dom_after.append(0.0)
	# --- 鱼 ---
	for r in range(n):
		var reg: Dictionary = ec["regions"][r]
		var pop: float = float(fish_arr[r])
		var cap: float = float(reg.get("fish_capacity", 0.0))
		var wi: float = float(reg.get("water_index", 0.0))
		if pop <= 0.0:
			fish_arr[r] = 0.0
			continue
		var births: float = 0.0
		var deaths: float = 0.0
		if cap > 0.01:
			births = pop * float(fish_cfg["growth_per_day"]) * float(season.get("fish_mult", 1.0)) * maxf(0.0, 1.0 - pop / cap) * dt_days
			var mort: float = pop * float(fish_cfg["mortality_per_day"]) * dt_days
			if String(TimeModule.season_id(int(sim.day))) == "winter":
				mort += pop * float(fish_cfg.get("winter_mortality", 0.0)) * dt_days
			var drought_th: float = float(fish_cfg.get("drought_threshold", 0.22))
			if wi < drought_th:
				var d: float = 1.0 - wi / maxf(0.001, drought_th)
				mort += pop * float(fish_cfg.get("drought_mortality", 0.0)) * d * dt_days
			if wi <= 0.05:
				mort += pop * 0.25 * dt_days
			var after: float = pop + births
			var excess: float = maxf(0.0, after - cap)
			mort += excess * minf(1.0, 0.25 * dt_days)
			deaths = minf(after, mort)
			pop = maxf(0.0, after - deaths)
		else:
			deaths = pop
			pop = 0.0
		fish_arr[r] = pop
		births_units += births * fish_y
		deaths_units += deaths * fish_y
		# 干旱/过密时鱼群向邻区迁徙（内部转移，总量不变）。
		var move: float = 0.0
		if wi < 0.30:
			move = pop * 0.15 * (1.0 - wi / 0.30)
		if cap > 0.01 and pop > cap:
			move = maxf(move, pop - cap)
		move = minf(pop * 0.12, maxf(0.0, move))
		if move > 0.0:
			var adj: Array = sim.regions[r].get("adjacent", [])
			var best: int = -1
			var best_wi: float = -1.0
			for j in adj:
				var wj: float = float(ec["regions"][int(j)].get("water_index", 0.0))
				if wj > best_wi:
					best_wi = wj
					best = int(j)
			if best >= 0 and best != r:
				fish_out[r] = float(fish_out[r]) + move
				fish_in[best] = float(fish_in[best]) + move
	var migrated_fish: float = 0.0
	for r in range(n):
		var before_m: float = float(fish_arr[r])
		var after_m: float = before_m - float(fish_out[r]) + float(fish_in[r])
		after_m = maxf(0.0, after_m)
		migrated_fish += absf(after_m - before_m) * 0.5
		fish_arr[r] = after_m
		ec["regions"][r]["fish"] = after_m
	ec["stats"]["migrated_fish"] = float(ec["stats"].get("migrated_fish", 0.0)) + migrated_fish
	# --- 羊：野生 + 家畜 ---
	var total_wild_units: float = 0.0
	var total_dom_units: float = 0.0
	var wild_out: Array = []
	var wild_in: Array = []
	for i in range(n):
		wild_out.append(0.0)
		wild_in.append(0.0)
	for r in range(n):
		var reg2: Dictionary = ec["regions"][r]
		var cap_total: float = float(reg2.get("sheep_capacity", 0.0))
		var wpop: float = float(wild_arr[r])
		var dpop: float = float(dom_arr[r])
		var wtarget: float = cap_total * float(sheep_cfg.get("wild_capacity_share", 0.45))
		var dtarget: float = cap_total * float(sheep_cfg.get("domestic_capacity_share", 0.35))
		var wbirth: float = 0.0
		var dbirth: float = 0.0
		if wpop > 0.0 and wtarget > 0.01:
			wbirth = wpop * float(sheep_cfg["wild_growth_per_day"]) * float(season.get("sheep_mult", 1.0)) * maxf(0.0, 1.0 - wpop / wtarget) * dt_days
		if dpop > 0.0 and dtarget > 0.01:
			dbirth = dpop * float(sheep_cfg["domestic_growth_per_day"]) * float(season.get("sheep_mult", 1.0)) * maxf(0.0, 1.0 - dpop / dtarget) * dt_days
		var wa: float = wpop + wbirth
		var da: float = dpop + dbirth
		var wm: float = wpop * float(sheep_cfg["wild_mortality_per_day"]) * dt_days + (wpop * float(sheep_cfg.get("winter_mortality", 0.0)) * dt_days if String(TimeModule.season_id(int(sim.day))) == "winter" else 0.0)
		var dm: float = dpop * float(sheep_cfg["domestic_mortality_per_day"]) * dt_days + (dpop * float(sheep_cfg.get("winter_mortality", 0.0)) * dt_days if String(TimeModule.season_id(int(sim.day))) == "winter" else 0.0)
		var total_after: float = wa + da
		if cap_total > 0.01 and total_after > cap_total:
			var excess2: float = (total_after - cap_total) * minf(1.0, 0.22 * dt_days)
			var share_w: float = wa / maxf(0.001, total_after)
			wm += excess2 * share_w
			dm += excess2 * (1.0 - share_w)
		elif cap_total <= 0.01:
			wm = wa
			dm = da
		var wdeaths: float = minf(wa, wm)
		var ddeaths: float = minf(da, dm)
		var wnew: float = maxf(0.0, wa - wdeaths)
		var dnew: float = maxf(0.0, da - ddeaths)
		wild_after[r] = wnew
		dom_after[r] = dnew
		total_wild_units += wnew
		total_dom_units += dnew
		births_units += (wbirth + dbirth) * sheep_y
		deaths_units += (wdeaths + ddeaths) * sheep_y
		# 过牧/冬季压力时野生羊向邻区迁徙（内部转移）。
		var graz: float = (wnew + dnew) / maxf(1.0, cap_total)
		var move_s: float = 0.0
		if graz > 0.95:
			move_s = wnew * 0.08 * minf(1.0, graz - 0.95)
		move_s = minf(wnew * 0.10, maxf(0.0, move_s))
		if move_s > 0.0:
			var adj2: Array = sim.regions[r].get("adjacent", [])
			var best2: int = -1
			var best_score: float = 1e9
			for j2 in adj2:
				var j3: int = int(j2)
				var capj: float = maxf(1.0, float(ec["regions"][j3].get("sheep_capacity", 1.0)))
				var score: float = (float(ec["regions"][j3].get("sheep_wild", 0.0)) + float(ec["regions"][j3].get("sheep_domestic", 0.0))) / capj
				if score < best_score:
					best_score = score
					best2 = j3
			if best2 >= 0 and best2 != r:
				wild_out[r] = float(wild_out[r]) + move_s
				wild_in[best2] = float(wild_in[best2]) + move_s
	var migrated_sheep: float = 0.0
	for r in range(n):
		var before_w: float = float(wild_after[r])
		var after_w: float = maxf(0.0, before_w - float(wild_out[r]) + float(wild_in[r]))
		migrated_sheep += absf(after_w - before_w) * 0.5
		wild_after[r] = after_w
		wild_arr[r] = after_w
		dom_arr[r] = dom_after[r]
		ec["regions"][r]["sheep_wild"] = after_w
		ec["regions"][r]["sheep_domestic"] = float(dom_arr[r])
	ec["stats"]["migrated_sheep"] = float(ec["stats"].get("migrated_sheep", 0.0)) + migrated_sheep
	if births_units > 0.0:
		_add_source(ec, "animal_food", "births", births_units)
	if deaths_units > 0.0:
		_add_sink(ec, "animal_food", "mortality", deaths_units)


static func _update_food_spoilage(sim, ec: Dictionary, dt_days: float) -> void:
	var E: Dictionary = Content.ECOLOGY
	var season: Dictionary = E["seasons"].get(TimeModule.season_id(int(sim.day)), {})
	var rate: float = float(E["food"].get("spoilage_per_day", 0.0)) * float(season.get("spoilage_mult", 1.0))
	if rate <= 0.0:
		return
	var by_sid: Dictionary = ec["food"]["by_settlement"]
	for sid in by_sid.keys():
		var stock: float = float(by_sid[sid])
		if stock <= 0.0:
			continue
		var spoil: float = minf(stock, stock * rate * dt_days)
		if spoil > 0.0:
			by_sid[sid] = stock - spoil
			_add_sink(ec, "animal_food", "spoilage", spoil)


static func _finalize_tick(sim, ec: Dictionary) -> void:
	# expected 对齐到期末实际池（tick 内的再生、扰动、捕获已入账）。
	var actual: Dictionary = _measure(sim)
	var exp: Dictionary = ec["expected"]
	for res in STOCK_RESOURCES:
		exp["total"][res] = float(actual[res])
		for r in range(ec["regions"].size()):
			exp["region"][res][r] = float(actual["region_" + res][r])
	sim.total_berries = int(round(float(actual["berries"])))
	# 若本 tick 有未识别差额（理论上不应发生），按 external 兜底并计数，保证长期不丢账。
	_align_ledger_closing(sim, ec, actual)
	_update_ledger_checks(ec)


static func _align_ledger_closing(sim, ec: Dictionary, actual: Dictionary) -> void:
	var live: Dictionary = {
		"berries": float(actual["berries"]),
		"wood": float(actual["wood"]),
		"stone": float(actual["stone"]),
		"iron": float(actual["iron"]),
		"animal_food": _animal_total(ec) + _food_total(ec),
	}
	for res in RESOURCE_IDS:
		var l: Dictionary = ec["ledger"].get(res, {})
		if l.is_empty():
			continue
		var d: float = float(live[res]) - float(l.get("closing", 0.0))
		if absf(d) > 0.0001:
			if d > 0.0:
				_add_source(ec, res, "external", d)
			else:
				_add_sink(ec, res, "external", -d)
			ec["stats"]["unclassified_adjustments"] = int(ec["stats"].get("unclassified_adjustments", 0)) + 1


# ------------------------------------------------------------
# 状态初始化 / 派生字段
# ------------------------------------------------------------

static func _new_state(sim) -> Dictionary:
	var n: int = int(sim.cols) * int(sim.rows)
	var tiles: Dictionary = {
		"moisture": _zero_f32(n),
		"soil": _zero_f32(n),
		"fertility": _zero_f32(n),
		"degradation": _zero_f32(n),
		"vegetation": _zero_f32(n),
		"transition": _zero_f32(n),
		"stage": _zero_i32(n),
	}
	var regions: Array = []
	for r in range(sim.regions.size()):
		regions.append({
			"key": String(sim.regions[r].get("key", "r%d" % r)),
			"water_stock": 0.0,
			"water_capacity": 1.0,
			"weather_day": -1,
			"rain_factor": 1.0,
			"harvest_berries_total": 0.0,
			"harvest_wood_total": 0.0,
		})
	var rcount: int = sim.regions.size()
	return {
		"enabled": true,
		"tick_count": 0,
		"region_order": Content.REGION_ORDER.duplicate(),
		"tiles": tiles,
		"regions": regions,
		"species": {
			"fish": {"regions": _zeros_arr(rcount)},
			"sheep": {"wild": _zeros_arr(rcount), "domestic": _zeros_arr(rcount)},
		},
		"food": {"by_settlement": {}, "pending_heating": 0.0},
		"ledger": {},
		"causes": [],
		"stats": {
			"last_season": TimeModule.season_id(int(sim.day)),
			"last_year": TimeModule.year_of(int(sim.day)),
			"season_changes": 0,
			"heating_wood_total": 0.0,
			"disturbances": 0,
			"unclassified_adjustments": 0,
			"external_events": 0,
			"succession_events": 0,
			"forest_decline": 0,
			"fish_caught": 0.0,
			"sheep_hunted": 0.0,
			"livestock_slaughtered": 0.0,
			"domestic_raised": 0.0,
			"migrated_fish": 0.0,
			"migrated_sheep": 0.0,
		},
		"expected": {
			"total": {},
			"region": {
				"berries": _zeros_arr(rcount),
				"wood": _zeros_arr(rcount),
				"stone": _zeros_arr(rcount),
				"iron": _zeros_arr(rcount),
			},
		},
		"static": {
			"water_prox": _zero_f32(n),
			"retention": _zero_f32(n),
			"base_soil": _zero_f32(n),
			"base_fertility": _zero_f32(n),
			"regrowth": _zero_f32(n),
		},
		"carrying": _zero_f32(n),
	}


## 重建静态派生：邻水距离、保留率、基础土肥、植被再生倍率、区域水容量；可重复调用（神之手段后）。
static func _refresh_static_fields(sim, ec: Dictionary, recompute_capacities: bool) -> void:
	var E: Dictionary = Content.ECOLOGY
	var n: int = int(sim.cols) * int(sim.rows)
	var st: Dictionary = ec["static"]
	var retention: PackedFloat32Array = _zero_f32(n)
	var base_soil: PackedFloat32Array = _zero_f32(n)
	var base_fertility: PackedFloat32Array = _zero_f32(n)
	var regrowth: PackedFloat32Array = _zero_f32(n)
	var water_prox: PackedFloat32Array = _zero_f32(n)
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	# BFS 邻水距离（水源：terrain == water）
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	var queue: Array = []
	for y in range(rows):
		for x in range(cols):
			if String(sim.world[y][x].terrain) == "water":
				dist[y * cols + x] = 0
				queue.append(y * cols + x)
	var reach: int = int(E["hydrology"].get("riparian_reach", 5))
	var head: int = 0
	while head < queue.size():
		var cur: int = int(queue[head])
		head += 1
		var d: int = int(dist[cur])
		if d >= reach:
			continue
		var cx: int = cur % cols
		var cy: int = int(cur / cols)
		for dir in Cfg.DIRS:
			var nx: int = cx + int(dir[0])
			var ny: int = cy + int(dir[1])
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var ni: int = ny * cols + nx
			if dist[ni] < 0:
				dist[ni] = d + 1
				queue.append(ni)
	for i in range(n):
		var dd: int = int(dist[i])
		if dd < 0:
			water_prox[i] = 0.0
		elif dd == 0:
			water_prox[i] = 1.0
		else:
			water_prox[i] = clampf(1.0 - float(dd) / float(reach + 1), 0.0, 1.0)
	for y in range(rows):
		for x in range(cols):
			var idx: int = y * cols + x
			var biome: String = String(sim.biome_map[y][x]) if y < sim.biome_map.size() and x < sim.biome_map[y].size() else "grassland"
			var bdef: Dictionary = Content.biome_def(biome)
			var eco: Dictionary = bdef.get("ecology", {}) if bdef.get("ecology", {}) is Dictionary else {}
			var climate: Dictionary = Content.ecology_climate(biome)
			retention[idx] = clampf(float(eco.get("water_retention", climate.get("retention", 0.5))), 0.0, 1.0)
			base_soil[idx] = clampf(float(eco.get("soil", climate.get("soil", 0.6))), 0.0, 1.0)
			base_fertility[idx] = clampf(float(eco.get("fertility", climate.get("fertility", 0.5))), 0.0, 1.0)
			regrowth[idx] = clampf(float(eco.get("regrowth", 1.0)), 0.1, 2.0)
	st["water_prox"] = water_prox
	st["retention"] = retention
	st["base_soil"] = base_soil
	st["base_fertility"] = base_fertility
	st["regrowth"] = regrowth
	ec["static"] = st
	if recompute_capacities:
		var water_counts: Array = []
		var wet_counts: Array = []
		for r in range(sim.regions.size()):
			water_counts.append(0)
			wet_counts.append(0)
		for y in range(rows):
			for x in range(cols):
				var r: int = int(sim.region_of_tile[y * cols + x])
				if r < 0 or r >= water_counts.size():
					continue
				if String(sim.world[y][x].terrain) == "water":
					water_counts[r] = int(water_counts[r]) + 1
				if sim.biome_at(x, y) == "wetland":
					wet_counts[r] = int(wet_counts[r]) + 1
		var area: float = maxf(1.0, float(cols * rows) / float(maxi(1, sim.regions.size())))
		for r in range(sim.regions.size()):
			var reg: Dictionary = ec["regions"][r]
			var theme: String = String(sim.regions[r].get("theme", "grassland"))
			var clim: Dictionary = Content.ecology_climate(theme)
			var base_cap: float = float(clim.get("water_capacity", 55.0))
			var wfrac: float = float(water_counts[r]) / area
			var wfrac2: float = float(wet_counts[r]) / area
			var cap: float = clampf(base_cap * (1.0 + 0.3 * wfrac + 0.2 * wfrac2), 10.0, 500.0)
			reg["water_capacity"] = cap
			if float(reg.get("water_stock", 0.0)) <= 0.0:
				reg["water_stock"] = cap * float(E["hydrology"].get("initial_water_fraction", 0.6))
			reg["water_stock"] = clampf(float(reg["water_stock"]), 0.0, cap)


static func _init_regions(sim, ec: Dictionary) -> void:
	for r in range(ec["regions"].size()):
		_roll_weather(sim, ec, r)
		_refresh_region_climate(sim, ec, r)
	_update_hydrology(sim, ec, 0.0, false)


static func _roll_weather(sim, ec: Dictionary, r: int) -> void:
	var reg: Dictionary = ec["regions"][r]
	if int(reg.get("weather_day", -1)) == int(sim.day):
		return
	var rng: RandomNumberGenerator = sim.rng_stream("ecology")
	var amp: float = clampf(float(Content.ECOLOGY["hydrology"].get("rain_variation", 0.12)), 0.0, 0.45)
	reg["rain_factor"] = clampf(1.0 - amp + rng.randf() * 2.0 * amp, 0.4, 1.6)
	reg["weather_day"] = int(sim.day)


static func _refresh_region_climate(sim, ec: Dictionary, r: int) -> void:
	var E: Dictionary = Content.ECOLOGY
	var season_id: String = TimeModule.season_id(int(sim.day))
	var season: Dictionary = E["seasons"].get(season_id, {})
	var reg: Dictionary = ec["regions"][r]
	var theme: String = String(sim.regions[r].get("theme", "grassland"))
	var climate: Dictionary = Content.ecology_climate(theme)
	if climate.is_empty():
		climate = {"base_temp": 11.0, "rain_mm": 2.5, "evap_mm": 1.7, "water_capacity": 55.0}
	var temp_c: float = float(climate.get("base_temp", 11.0)) + float(season.get("temperature_delta", 0.0))
	var rain: float = float(climate.get("rain_mm", 2.5)) * float(season.get("rain_mult", 1.0)) * float(reg.get("rain_factor", 1.0))
	var evap: float = float(climate.get("evap_mm", 1.7)) * float(season.get("evap_mult", 1.0)) * (0.80 + 0.20 * clampf((temp_c + 5.0) / 35.0, 0.0, 1.0))
	reg["season_id"] = season_id
	reg["temperature_c"] = temp_c
	reg["rain_mm"] = rain
	reg["evap_mm"] = evap


static func _update_hydrology(sim, ec: Dictionary, dt_days: float, apply: bool, roll_weather: bool = true) -> void:
	var E: Dictionary = Content.ECOLOGY
	var hd: Dictionary = E["hydrology"]
	var n: int = ec["regions"].size()
	var out_base: Array = []
	var inflow: Array = []
	for r in range(n):
		out_base.append(0.0)
		inflow.append(0.0)
	for r in range(n):
		if roll_weather:
			_roll_weather(sim, ec, r)
		_refresh_region_climate(sim, ec, r)
		var reg: Dictionary = ec["regions"][r]
		out_base[r] = float(reg.get("water_stock", 0.0)) * float(hd.get("base_drain_per_day", 0.06))
	var receive: float = float(hd.get("neighbor_receive", 0.3))
	for r in range(n):
		var adj: Array = sim.regions[r].get("adjacent", [])
		if adj.is_empty():
			continue
		var share: float = receive / float(adj.size())
		for j in adj:
			var j2: int = int(j)
			inflow[j2] = float(inflow[j2]) + float(out_base[r]) * share
	for r in range(n):
		var reg2: Dictionary = ec["regions"][r]
		var cap: float = maxf(1.0, float(reg2.get("water_capacity", 1.0)))
		var stock: float = float(reg2.get("water_stock", 0.0))
		var net: float = float(reg2.get("rain_mm", 0.0)) - float(reg2.get("evap_mm", 0.0)) - float(out_base[r]) + float(inflow[r])
		var new_stock: float = stock
		var overflow: float = 0.0
		if apply and dt_days > 0.0:
			new_stock = stock + net * dt_days
			if new_stock > cap:
				overflow = new_stock - cap
				new_stock = cap
			elif new_stock < 0.0:
				new_stock = 0.0
		reg2["water_stock"] = new_stock
		reg2["inflow_mm"] = float(inflow[r])
		var ov_day: float = overflow / dt_days if (apply and dt_days > 0.0) else 0.0
		reg2["outflow_mm"] = float(out_base[r]) + ov_day
		reg2["river_mm"] = float(inflow[r]) + float(out_base[r]) + ov_day
		reg2["water_index"] = clampf(new_stock / cap, 0.0, 1.0)


static func _init_tiles(sim, ec: Dictionary) -> void:
	var E: Dictionary = Content.ECOLOGY
	var tiles: Dictionary = ec["tiles"]
	var stages: PackedInt32Array = tiles["stage"]
	var moisture: PackedFloat32Array = tiles["moisture"]
	var soil: PackedFloat32Array = tiles["soil"]
	var fertility: PackedFloat32Array = tiles["fertility"]
	var degradation: PackedFloat32Array = tiles["degradation"]
	var vegetation: PackedFloat32Array = tiles["vegetation"]
	var transitions: PackedFloat32Array = tiles["transition"]
	var retention: PackedFloat32Array = ec["static"]["retention"]
	var base_soil: PackedFloat32Array = ec["static"]["base_soil"]
	var base_fertility: PackedFloat32Array = ec["static"]["base_fertility"]
	var targets: Dictionary = E["succession"]["vegetation_targets"]
	var stage_names: Array = Content.ECOLOGY_STAGE_ORDER
	var cols: int = int(sim.cols)
	for y in range(int(sim.rows)):
		for x in range(cols):
			var idx: int = y * cols + x
			var t = sim.world[y][x]
			var r: int = int(sim.region_of_tile[idx])
			var biome: String = sim.biome_at(x, y)
			var st: int = _initial_stage(t, biome)
			stages[idx] = st
			var h1: float = Hashing.hash01(x, y, 9100 + int(sim.world_seed) * 131 + r * 17)
			var h2: float = Hashing.hash01(x, y, 9200 + int(sim.world_seed) * 131 + r * 19)
			soil[idx] = clampf(float(base_soil[idx]) * (0.88 + 0.24 * h1), 0.0, 1.0)
			fertility[idx] = clampf(float(base_fertility[idx]) * (0.88 + 0.24 * h2), 0.0, 1.0)
			degradation[idx] = 0.0
			transitions[idx] = 0.0
			var stage_name: String = String(stage_names[st])
			if st == STAGE_WATER:
				moisture[idx] = 1.0
				vegetation[idx] = 0.0
				soil[idx] = 0.0
				fertility[idx] = 0.0
			else:
				moisture[idx] = _moisture_target(sim, ec, r, idx)
				var vt: float = float(targets.get(stage_name, 0.45))
				vegetation[idx] = clampf(vt * (0.84 + 0.32 * h1), 0.0, 1.0)
	tiles["stage"] = stages
	tiles["moisture"] = moisture
	tiles["soil"] = soil
	tiles["fertility"] = fertility
	tiles["degradation"] = degradation
	tiles["vegetation"] = vegetation
	tiles["transition"] = transitions


static func _initial_stage(t, biome: String) -> int:
	if String(t.terrain) == "water" or biome == "lake":
		return STAGE_WATER
	if biome == "alpine" or String(t.terrain) == "mountain":
		return STAGE_ALPINE
	if biome == "wetland":
		return STAGE_WETLAND
	if String(t.terrain) == "forest" or biome == "forest":
		return STAGE_FOREST
	if bool(t.bush):
		return STAGE_SHRUBLAND
	return STAGE_GRASSLAND


## 神之手改地形后的阶段同步：以当前 terrain/群系重建该格演替阶段与基础状态，
## 避免“水面仍按森林计 / 新水域仍按草地计”导致水域计数、鱼容量、承载与地图模式失真。
static func _post_edit_stage(t, biome: String) -> int:
	if String(t.terrain) == "water":
		return STAGE_WATER
	if String(t.terrain) == "mountain":
		return STAGE_ALPINE
	if String(t.terrain) == "forest":
		return STAGE_FOREST
	if biome == "wetland":
		return STAGE_WETLAND
	if bool(t.bush):
		return STAGE_SHRUBLAND
	return STAGE_GRASSLAND


static func _resync_stages_after_edit(sim, ec: Dictionary) -> void:
	var tiles: Dictionary = ec["tiles"]
	var stages: PackedInt32Array = tiles["stage"]
	var moisture: PackedFloat32Array = tiles["moisture"]
	var soil: PackedFloat32Array = tiles["soil"]
	var fertility: PackedFloat32Array = tiles["fertility"]
	var degradation: PackedFloat32Array = tiles["degradation"]
	var vegetation: PackedFloat32Array = tiles["vegetation"]
	var transitions: PackedFloat32Array = tiles["transition"]
	var base_soil: PackedFloat32Array = ec["static"]["base_soil"]
	var base_fertility: PackedFloat32Array = ec["static"]["base_fertility"]
	var targets: Dictionary = Content.ECOLOGY["succession"]["vegetation_targets"]
	var stage_names: Array = Content.ECOLOGY_STAGE_ORDER
	var changed: int = 0
	var cols: int = int(sim.cols)
	for y in range(int(sim.rows)):
		for x in range(cols):
			var idx: int = y * cols + x
			var t = sim.world[y][x]
			var biome: String = sim.biome_at(x, y)
			var want: int = _post_edit_stage(t, biome)
			if want == int(stages[idx]):
				continue
			stages[idx] = want
			transitions[idx] = 0.0
			changed += 1
			var r: int = int(sim.region_of_tile[idx])
			var target: float = float(targets.get(String(stage_names[want]), 0.45))
			if want == STAGE_WATER:
				moisture[idx] = 1.0
				soil[idx] = 0.0
				fertility[idx] = 0.0
				vegetation[idx] = 0.0
				degradation[idx] = 0.0
			else:
				var m_target: float = _moisture_target(sim, ec, r, idx)
				moisture[idx] = clampf(m_target, 0.0, 1.0)
				soil[idx] = clampf(float(base_soil[idx]), 0.0, 1.0)
				fertility[idx] = clampf(float(base_fertility[idx]), 0.0, 1.0)
				if want == STAGE_GRASSLAND:
					vegetation[idx] = target * 0.9
					degradation[idx] = minf(float(degradation[idx]), 0.2)
				elif want == STAGE_SHRUBLAND:
					vegetation[idx] = maxf(float(vegetation[idx]), target * 0.85)
					degradation[idx] = minf(float(degradation[idx]), 0.25)
				elif want == STAGE_FOREST:
					vegetation[idx] = maxf(float(vegetation[idx]), target * 0.90)
					degradation[idx] = minf(float(degradation[idx]), 0.2)
				elif want == STAGE_WETLAND:
					moisture[idx] = maxf(float(moisture[idx]), 0.80)
					vegetation[idx] = maxf(float(vegetation[idx]), target * 0.9)
					degradation[idx] = 0.0
				elif want == STAGE_ALPINE:
					vegetation[idx] = target * 0.85
					degradation[idx] = 0.0
	if changed > 0:
		tiles["stage"] = stages
		tiles["moisture"] = moisture
		tiles["soil"] = soil
		tiles["fertility"] = fertility
		tiles["degradation"] = degradation
		tiles["vegetation"] = vegetation
		tiles["transition"] = transitions


static func _moisture_target(sim, ec: Dictionary, r: int, idx: int) -> float:
	var hd: Dictionary = Content.ECOLOGY["hydrology"]
	var reg: Dictionary = ec["regions"][r]
	var cap: float = maxf(1.0, float(reg.get("water_capacity", 1.0)))
	var wi: float = clampf(float(reg.get("water_stock", 0.0)) / cap, 0.0, 1.0)
	var ri: float = clampf(float(reg.get("rain_mm", 0.0)) / maxf(0.001, float(hd.get("rain_index_scale", 3.5))), 0.0, 1.5)
	var target: float = wi * float(hd.get("water_index_weight", 0.3)) + ri * float(hd.get("rain_weight", 0.3)) + float(ec["static"]["water_prox"][idx]) * float(hd.get("water_prox_weight", 0.35)) + float(ec["static"]["retention"][idx]) * float(hd.get("retention_weight", 0.15))
	if float(reg.get("temperature_c", 12.0)) < 0.0:
		target *= 0.82
	return clampf(target, float(hd.get("moisture_floor", 0.08)), float(hd.get("moisture_ceiling", 0.98)))


static func _init_species(sim, ec: Dictionary) -> void:
	var E: Dictionary = Content.ECOLOGY
	var fish_cfg: Dictionary = E["species"]["fish"]
	var sheep_cfg: Dictionary = E["species"]["sheep"]
	var weights: Dictionary = sheep_cfg.get("habitat_weights", {})
	var stage_names: Array = Content.ECOLOGY_STAGE_ORDER
	var fish_arr: Array = ec["species"]["fish"]["regions"]
	var wild_arr: Array = ec["species"]["sheep"]["wild"]
	var dom_arr: Array = ec["species"]["sheep"]["domestic"]
	for r in range(ec["regions"].size()):
		var reg: Dictionary = ec["regions"][r]
		var fcap: float = float(reg.get("fish_capacity", 0.0))
		var scap: float = float(reg.get("sheep_capacity", 0.0))
		fish_arr[r] = fcap * float(fish_cfg.get("initial_fraction", 0.45))
		wild_arr[r] = scap * float(sheep_cfg.get("initial_wild_fraction", 0.24))
		var dom_init: float = float(sheep_cfg.get("initial_domestic_per_region", 0.0))
		dom_arr[r] = minf(dom_init, scap * float(sheep_cfg.get("domestic_max_share", 0.62)))
		ec["regions"][r]["fish"] = fish_arr[r]
		ec["regions"][r]["sheep_wild"] = wild_arr[r]
		ec["regions"][r]["sheep_domestic"] = dom_arr[r]


static func _init_food_accounts(sim, ec: Dictionary) -> void:
	var initial_food: float = float(Content.ECOLOGY["food"].get("initial_per_settlement", 8.0))
	var sids: Array = sim.settlements.keys()
	sids.sort()
	for sid in sids:
		ec["food"]["by_settlement"][int(sid)] = initial_food


static func _init_ledger(sim, ec: Dictionary) -> void:
	var actual: Dictionary = _measure(sim)
	var live: Dictionary = {
		"berries": float(actual["berries"]),
		"wood": float(actual["wood"]),
		"stone": float(actual["stone"]),
		"iron": float(actual["iron"]),
		"animal_food": _animal_total(ec) + _food_total(ec),
	}
	for res in RESOURCE_IDS:
		ec["ledger"][res] = _new_ledger_entry(float(live[res]))
	var exp: Dictionary = ec["expected"]
	for res in STOCK_RESOURCES:
		exp["total"][res] = float(actual[res])
		for r in range(ec["regions"].size()):
			exp["region"][res][r] = float(actual["region_" + res][r])
	_update_ledger_checks(ec)


static func _new_ledger_entry(initial: float) -> Dictionary:
	var sources: Dictionary = {}
	for k in SOURCE_KEYS:
		sources[k] = 0.0
	var sinks: Dictionary = {}
	for k in SINK_KEYS:
		sinks[k] = 0.0
	var flows: Dictionary = {}
	for k in FLOW_KEYS:
		flows[k] = 0.0
	return {
		"initial": initial,
		"sources": sources,
		"sinks": sinks,
		"flows": flows,
		"closing": initial,
		"residual": 0.0,
		"check_ok": true,
	}


static func _recompute_region_aggregates(sim, ec: Dictionary) -> void:
	var E: Dictionary = Content.ECOLOGY
	var tiles: Dictionary = ec["tiles"]
	var stages: PackedInt32Array = tiles["stage"]
	var moisture: PackedFloat32Array = tiles["moisture"]
	var soil: PackedFloat32Array = tiles["soil"]
	var fertility: PackedFloat32Array = tiles["fertility"]
	var degradation: PackedFloat32Array = tiles["degradation"]
	var vegetation: PackedFloat32Array = tiles["vegetation"]
	var carrying: PackedFloat32Array = _zero_f32(int(sim.cols) * int(sim.rows))
	var carry_cfg: Dictionary = E["carrying"]
	var scale: float = float(carry_cfg.get("per_tile_scale", 0.22))
	var w_soil: float = float(carry_cfg.get("soil_weight", 0.3))
	var w_fert: float = float(carry_cfg.get("fertility_weight", 0.3))
	var w_moist: float = float(carry_cfg.get("moisture_weight", 0.2))
	var w_veg: float = float(carry_cfg.get("vegetation_weight", 0.2))
	var d_loss: float = float(carry_cfg.get("degradation_loss", 0.5))
	var fish_cfg: Dictionary = E["species"]["fish"]
	var sheep_cfg: Dictionary = E["species"]["sheep"]
	var weights: Dictionary = sheep_cfg.get("habitat_weights", {})
	var stage_names: Array = Content.ECOLOGY_STAGE_ORDER
	var stage_weight: Array = []
	for sn in stage_names:
		stage_weight.append(float(weights.get(String(sn), 0.0)))
	var cols: int = int(sim.cols)
	var pop_by_region: Array = []
	for r in range(ec["regions"].size()):
		pop_by_region.append(0)
	for p in sim.persons:
		if p.alive:
			var pr: int = sim.region_at_point(p.px, p.py)
			if pr >= 0 and pr < pop_by_region.size():
				pop_by_region[pr] = int(pop_by_region[pr]) + 1
	for r in range(ec["regions"].size()):
		var rdef: Dictionary = sim.regions[r]
		var reg: Dictionary = ec["regions"][r]
		var land: int = 0
		var water_tiles: int = 0
		var wetland_tiles: int = 0
		var sum_m: float = 0.0
		var sum_s: float = 0.0
		var sum_f: float = 0.0
		var sum_d: float = 0.0
		var sum_v: float = 0.0
		var carry_sum: float = 0.0
		var berry_cap_sum: float = 0.0
		var wood_cap_sum: float = 0.0
		var sheep_hab: float = 0.0
		for y in range(int(rdef["y0"]), int(rdef["y1"]) + 1):
			for x in range(int(rdef["x0"]), int(rdef["x1"]) + 1):
				var idx: int = y * cols + x
				var st: int = int(stages[idx])
				var t = sim.world[y][x]
				berry_cap_sum += float(t.berry_cap)
				wood_cap_sum += float(t.wood_cap)
				if st == STAGE_WATER:
					water_tiles += 1
					carrying[idx] = 0.0
					continue
				if st == STAGE_ALPINE:
					carrying[idx] = 0.0
					continue
				if st == STAGE_WETLAND:
					wetland_tiles += 1
				var cval: float = (w_soil * float(soil[idx]) + w_fert * float(fertility[idx]) + w_moist * float(moisture[idx]) + w_veg * float(vegetation[idx])) * scale
				cval *= maxf(0.0, 1.0 - d_loss * float(degradation[idx]))
				cval = maxf(0.0, cval)
				carrying[idx] = cval
				carry_sum += cval
				land += 1
				sum_m += float(moisture[idx])
				sum_s += float(soil[idx])
				sum_f += float(fertility[idx])
				sum_d += float(degradation[idx])
				sum_v += float(vegetation[idx])
				sheep_hab += float(stage_weight[st] if st >= 0 and st < stage_weight.size() else 0.0) * float(vegetation[idx])
		ec["carrying"] = carrying
		reg["land_tiles"] = land
		reg["water_tiles"] = water_tiles
		reg["wetland_tiles"] = wetland_tiles
		reg["moisture"] = sum_m / float(maxi(1, land))
		reg["soil"] = sum_s / float(maxi(1, land))
		reg["fertility"] = sum_f / float(maxi(1, land))
		reg["degradation"] = sum_d / float(maxi(1, land))
		reg["vegetation"] = sum_v / float(maxi(1, land))
		reg["carrying_capacity"] = carry_sum
		reg["berry_cap_sum"] = berry_cap_sum
		reg["wood_cap_sum"] = wood_cap_sum
		reg["population"] = int(pop_by_region[r])
		reg["pressure"] = float(pop_by_region[r]) / maxf(1.0, carry_sum)
		reg["human_pressure"] = float(reg["pressure"])
		var water_index: float = float(reg.get("water_index", 0.0))
		var fish_base: float = float(water_tiles) * float(fish_cfg.get("capacity_water", 6.5)) + float(wetland_tiles) * float(fish_cfg.get("capacity_wetland", 2.0))
		# 鱼容量随水位下降，但保留 70% 基底（枯水期鱼类迁入/死亡由 drought_mortality 与过密死亡处理）。
		reg["fish_capacity"] = fish_base * (0.70 + 0.30 * water_index)
		reg["sheep_capacity"] = sheep_hab
		reg["grazing_pressure"] = (float(reg.get("sheep_wild", 0.0)) + float(reg.get("sheep_domestic", 0.0))) / maxf(1.0, sheep_hab)


static func _refresh_population_fields(sim, ec: Dictionary) -> void:
	var counts: Array = []
	for r in range(ec["regions"].size()):
		counts.append(0)
	for p in sim.persons:
		if p.alive:
			var pr: int = sim.region_at_point(p.px, p.py)
			if pr >= 0 and pr < counts.size():
				counts[pr] = int(counts[pr]) + 1
	for r in range(ec["regions"].size()):
		ec["regions"][r]["population"] = int(counts[r])
		ec["regions"][r]["pressure"] = float(counts[r]) / maxf(1.0, float(ec["regions"][r].get("carrying_capacity", 1.0)))


static func _refresh_species_region_fields(sim, ec: Dictionary) -> void:
	var fish_arr: Array = ec["species"]["fish"]["regions"]
	var wild_arr: Array = ec["species"]["sheep"]["wild"]
	var dom_arr: Array = ec["species"]["sheep"]["domestic"]
	for r in range(ec["regions"].size()):
		var reg: Dictionary = ec["regions"][r]
		reg["fish"] = float(fish_arr[r])
		reg["sheep_wild"] = float(wild_arr[r])
		reg["sheep_domestic"] = float(dom_arr[r])
		reg["sheep_total"] = float(wild_arr[r]) + float(dom_arr[r])
		reg["grazing_pressure"] = float(reg["sheep_total"]) / maxf(1.0, float(reg.get("sheep_capacity", 1.0)))


static func _refresh_region_view_all(sim, ec: Dictionary) -> void:
	_recompute_region_aggregates(sim, ec)
	_refresh_species_region_fields(sim, ec)


static func _refresh_region_view(sim, ec: Dictionary, r: int) -> void:
	# 只更新单区摘要（供 region_state 在无 tick 时读）；开销低但会写派生字段，不改变持久状态。
	if r < 0 or r >= ec["regions"].size():
		return
	if not ec["regions"][r].has("season_id"):
		_refresh_region_climate(sim, ec, r)


# ------------------------------------------------------------
# 测量 / 账本辅助
# ------------------------------------------------------------

static func _measure(sim) -> Dictionary:
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	var rcount: int = sim.regions.size()
	var rb: Array = []; var rw: Array = []; var rs: Array = []; var ri: Array = []
	for r in range(rcount):
		rb.append(0.0); rw.append(0.0); rs.append(0.0); ri.append(0.0)
	var berries_tile: float = 0.0
	var wood_tile: float = 0.0
	var stone_tile: float = 0.0
	var iron_tile: float = 0.0
	for y in range(rows):
		var row: Array = sim.world[y]
		for x in range(cols):
			var t = row[x]
			var r: int = int(sim.region_of_tile[y * cols + x]) if y * cols + x < sim.region_of_tile.size() else -1
			var b: int = int(t.berries)
			var w: int = int(t.wood_left)
			berries_tile += float(b)
			wood_tile += float(w)
			if r >= 0 and r < rcount:
				rb[r] = float(rb[r]) + float(b)
				rw[r] = float(rw[r]) + float(w)
			if String(t.ore_kind) == "stone":
				var o: int = int(t.ore)
				stone_tile += float(o)
				if r >= 0 and r < rcount:
					rs[r] = float(rs[r]) + float(o)
			elif String(t.ore_kind) == "iron":
				var o2: int = int(t.ore)
				iron_tile += float(o2)
				if r >= 0 and r < rcount:
					ri[r] = float(ri[r]) + float(o2)
	var wood_held: float = 0.0
	var stone_held: float = 0.0
	var iron_held: float = 0.0
	for p in sim.persons:
		if p.alive:
			wood_held += float(p.held_wood)
			stone_held += float(p.held_stone)
			iron_held += float(p.held_iron)
	var wood_settle: float = 0.0
	var stone_settle: float = 0.0
	var iron_settle: float = 0.0
	for sid in sim.settlements.keys():
		var s = sim.settlements[sid]
		wood_settle += float(s.wood)
		stone_settle += float(s.stone)
		iron_settle += float(s.iron)
	return {
		"berries": berries_tile,
		"wood": wood_tile + wood_held + wood_settle,
		"stone": stone_tile + stone_held + stone_settle,
		"iron": iron_tile + iron_held + iron_settle,
		"region_berries": rb, "region_wood": rw, "region_stone": rs, "region_iron": ri,
		"components": {
			"berries_tile": berries_tile,
			"wood_tile": wood_tile, "wood_held": wood_held, "wood_settle": wood_settle,
			"stone_tile": stone_tile, "stone_held": stone_held, "stone_settle": stone_settle,
			"iron_tile": iron_tile, "iron_held": iron_held, "iron_settle": iron_settle,
		},
	}


static func _live_totals(sim, ec: Dictionary) -> Dictionary:
	var m: Dictionary = _measure(sim)
	return {
		"berries": float(m["berries"]),
		"wood": float(m["wood"]),
		"stone": float(m["stone"]),
		"iron": float(m["iron"]),
		"animal_food": _animal_total(ec) + _food_total(ec),
		"components": m["components"],
	}


static func _animal_total(ec: Dictionary) -> float:
	var E: Dictionary = Content.ECOLOGY
	var fy: float = float(E["species"]["fish"].get("yield_food", 1.0))
	var sy: float = float(E["species"]["sheep"].get("yield_food", 5.0))
	var total: float = 0.0
	for v in ec["species"]["fish"]["regions"]:
		total += float(v) * fy
	for v in ec["species"]["sheep"]["wild"]:
		total += float(v) * sy
	for v in ec["species"]["sheep"]["domestic"]:
		total += float(v) * sy
	return total


static func _food_total(ec: Dictionary) -> float:
	var total: float = 0.0
	for sid in ec["food"]["by_settlement"].keys():
		total += float(ec["food"]["by_settlement"][sid])
	return total


static func _add_source(ec: Dictionary, res: String, key: String, amount: float) -> void:
	if absf(amount) <= 0.0:
		return
	var l: Dictionary = ec["ledger"].get(res, {})
	if l.is_empty():
		return
	l["sources"][key] = float(l["sources"].get(key, 0.0)) + amount
	l["closing"] = float(l.get("closing", 0.0)) + amount


static func _add_sink(ec: Dictionary, res: String, key: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var l: Dictionary = ec["ledger"].get(res, {})
	if l.is_empty():
		return
	l["sinks"][key] = float(l["sinks"].get(key, 0.0)) + amount
	l["closing"] = float(l.get("closing", 0.0)) - amount


static func _add_flow(ec: Dictionary, res: String, key: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var l: Dictionary = ec["ledger"].get(res, {})
	if l.is_empty():
		return
	l["flows"][key] = float(l["flows"].get(key, 0.0)) + amount


static func _update_ledger_checks(ec: Dictionary) -> void:
	for res in RESOURCE_IDS:
		var l: Dictionary = ec["ledger"].get(res, {})
		if l.is_empty():
			continue
		var total: float = float(l.get("initial", 0.0))
		for k in l["sources"].keys():
			total += float(l["sources"][k])
		for k2 in l["sinks"].keys():
			total -= float(l["sinks"][k2])
		var residual: float = float(l.get("closing", 0.0)) - total
		l["residual"] = residual
		l["check_ok"] = absf(residual) <= 0.0005


## 仅在成功写入路径（Sim.create_settlement 包装层的成功新建、ecology_work 成功）调用；
## 只读/失败路径绝不调用，账户不存在时保持不存在（E-R2-1）。
static func ensure_settlement_account(sim, sid: int) -> void:
	if not is_active(sim):
		return
	if not sim.settlements.has(sid):
		return
	var by_sid: Dictionary = sim.ecology_state["food"]["by_settlement"]
	if not by_sid.has(sid):
		by_sid[sid] = 0.0


## 聚落可工作的区域：若聚落绑定单一区域则仅该区；否则返回有成员的区域（升序）。
static func _work_regions(sim, settlement_id: int) -> Array:
	var s = sim.settlements.get(settlement_id)
	if s == null:
		return []
	if int(s.region_id) >= 0:
		# 生态工作由该聚落位于该区的成员执行；绑定区域但没有成员的聚落不可工作。
		return [int(s.region_id)] if _settlement_has_member_in_region(sim, settlement_id, int(s.region_id)) else []
	var counts: Array = []
	for r in range(sim.regions.size()):
		counts.append(0)
	for p in sim.persons:
		if p.alive and int(p.settlement_id) == settlement_id:
			var pr: int = sim.region_at_point(p.px, p.py)
			if pr >= 0 and pr < counts.size():
				counts[pr] = int(counts[pr]) + 1
	var out: Array = []
	for r in range(counts.size()):
		if int(counts[r]) > 0:
			out.append(r)
	return out


static func _work_available_for(sim, ec: Dictionary, reg: int, work_type: String) -> float:
	if reg < 0 or reg >= ec["regions"].size():
		return 0.0
	var r: Dictionary = ec["regions"][reg]
	match work_type:
		"hunt":
			return float(r.get("sheep_wild", 0.0))
		"fish":
			return float(r.get("fish", 0.0))
		"raise":
			var cap: float = float(r.get("sheep_capacity", 0.0)) * float(Content.ECOLOGY["species"]["sheep"].get("domestic_max_share", 0.62))
			return maxf(0.0, cap - float(r.get("sheep_domestic", 0.0)))
		"slaughter":
			return float(r.get("sheep_domestic", 0.0))
	return 0.0


static func _resolve_work_region(sim, settlement_id: int, requested: int, work_type: String = "") -> int:
	if requested >= 0:
		if requested >= int(sim.regions.size()):
			return -1
		if not _settlement_has_member_in_region(sim, settlement_id, requested):
			return -1
		return requested
	var s = sim.settlements.get(settlement_id)
	if s != null and int(s.region_id) >= 0:
		return int(s.region_id) if _settlement_has_member_in_region(sim, settlement_id, int(s.region_id)) else -1
	var ec: Dictionary = sim.ecology_state
	var regions: Array = _work_regions(sim, settlement_id)
	var counts: Array = []
	for r in range(sim.regions.size()):
		counts.append(0)
	for p in sim.persons:
		if p.alive and int(p.settlement_id) == settlement_id:
			var pr: int = sim.region_at_point(p.px, p.py)
			if pr >= 0 and pr < counts.size():
				counts[pr] = int(counts[pr]) + 1
	var best: int = -1
	var best_n: int = 0
	if work_type != "":
		# 优先：有该工作可用的区域中成员最多者；否则回退到成员最多区域。
		for rv in regions:
			var r2: int = int(rv)
			if _work_available_for(sim, ec, r2, work_type) >= 1.0 and int(counts[r2]) > best_n:
				best_n = int(counts[r2])
				best = r2
		if best >= 0:
			return best
	for r in range(counts.size()):
		if int(counts[r]) > best_n:
			best_n = int(counts[r])
			best = r
	return best


static func _settlement_has_member_in_region(sim, settlement_id: int, region: int) -> bool:
	for p in sim.persons:
		if p.alive and int(p.settlement_id) == settlement_id and sim.region_at_point(p.px, p.py) == region:
			return true
	return false


static func _count_berries(sim) -> int:
	var total: int = 0
	for y in range(int(sim.rows)):
		var row: Array = sim.world[y]
		for x in range(int(sim.cols)):
			total += int(row[x].berries)
	return total


static func _add_cause(sim, ec: Dictionary, kind: String, region_idx: int, text: String, extra: Dictionary = {}) -> void:
	var day: int = maxi(1, int(sim.day))
	var c: Dictionary = {
		"kind": kind,
		"text": text,
		"day": day,
		"year": TimeModule.year_of(day),
		"day_of_year": TimeModule.day_of_year(day),
		"season_id": TimeModule.season_id(day),
		"region_id": region_idx,
		"tick": int(ec.get("tick_count", 0)),
	}
	if not extra.is_empty():
		c["data"] = extra.duplicate(true)
	var arr: Array = ec["causes"]
	arr.append(c)
	while arr.size() > MAX_CAUSES:
		arr.pop_front()
	ec["causes"] = arr


static func _res_name(res: String) -> String:
	match res:
		"berries": return "浆果"
		"wood": return "木材"
		"stone": return "石料"
		"iron": return "铁矿"
		"animal_food": return "动物食物"
	return res


# ------------------------------------------------------------
# 存档：export / parse / apply（由 save.gd 调用；v4 的 ecology 字段）
# ------------------------------------------------------------

static func export_state(sim) -> Dictionary:
	if not is_active(sim):
		return {}
	var ec: Dictionary = sim.ecology_state
	var tiles: Dictionary = ec["tiles"]
	var stage_out: Array = []
	for v in tiles["stage"]:
		stage_out.append(int(v))
	var regions_out: Array = []
	for r in range(ec["regions"].size()):
		var reg: Dictionary = ec["regions"][r]
		regions_out.append({
			"key": String(reg.get("key", "r%d" % r)),
			"water_stock": float(reg.get("water_stock", 0.0)),
			"water_capacity": float(reg.get("water_capacity", 1.0)),
			"weather_day": int(reg.get("weather_day", -1)),
			"rain_factor": float(reg.get("rain_factor", 1.0)),
			"harvest_berries_total": float(reg.get("harvest_berries_total", 0.0)),
			"harvest_wood_total": float(reg.get("harvest_wood_total", 0.0)),
		})
	var fish_out: Array = []
	for v in ec["species"]["fish"]["regions"]:
		fish_out.append(float(v))
	var wild_out: Array = []
	for v in ec["species"]["sheep"]["wild"]:
		wild_out.append(float(v))
	var dom_out: Array = []
	for v in ec["species"]["sheep"]["domestic"]:
		dom_out.append(float(v))
	var food_out: Dictionary = {}
	var sids: Array = ec["food"]["by_settlement"].keys()
	sids.sort()
	for sid in sids:
		food_out[str(int(sid))] = float(ec["food"]["by_settlement"][sid])
	var exp: Dictionary = ec["expected"]
	var exp_out: Dictionary = {
		"total": {},
		"region": {"berries": [], "wood": [], "stone": [], "iron": []},
	}
	for res in STOCK_RESOURCES:
		exp_out["total"][res] = float(exp["total"].get(res, 0.0))
		for v in exp["region"][res]:
			exp_out["region"][res].append(float(v))
	return {
		"enabled": true,
		"tick_count": int(ec.get("tick_count", 0)),
		"region_order": ec["region_order"].duplicate(),
		"tiles": {
			"moisture": _arr_from_f32(tiles["moisture"]),
			"soil": _arr_from_f32(tiles["soil"]),
			"fertility": _arr_from_f32(tiles["fertility"]),
			"degradation": _arr_from_f32(tiles["degradation"]),
			"vegetation": _arr_from_f32(tiles["vegetation"]),
			"transition": _arr_from_f32(tiles["transition"]),
			"stage": stage_out,
		},
		"regions": regions_out,
		"species": {"fish": {"regions": fish_out}, "sheep": {"wild": wild_out, "domestic": dom_out}},
		"food": {"by_settlement": food_out, "pending_heating": float(ec["food"].get("pending_heating", 0.0))},
		"expected": exp_out,
		"ledger": ec["ledger"].duplicate(true),
		# 统一将 int 转成 float 后入库：Godot JSON 读回数字为 float，避免文件 round-trip 与内存态类型不一致。
		"causes": _json_num_normalize(ec["causes"]),
		"stats": _json_num_normalize(ec["stats"]),
	}


## 校验并规范化 v4 存档里的 ecology 字段；不修改 sim。返回 {ok, errors, state}。
static func parse_state(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["ecology 必须是对象"], "state": {}}
	var d: Dictionary = data
	var E: Dictionary = Content.ECOLOGY
	if E.is_empty():
		Content.ensure_loaded()
		E = Content.ECOLOGY
	if E.is_empty():
		return {"ok": false, "errors": ["生态数据未加载，无法读取 v4 存档"], "state": {}}
	var n: int = Cfg.COLS * 3 * Cfg.ROWS * 2
	var rcount: int = Content.REGION_ORDER.size()
	if not (d.get("enabled", false) is bool) or not bool(d.get("enabled", false)):
		errors.append("ecology.enabled 必须为 true")
	var regions_v: Variant = d.get("regions", null)
	if not (regions_v is Array) or (regions_v as Array).size() != rcount:
		errors.append("ecology.regions 必须为 %d 个区域" % rcount)
	var tiles_v: Variant = d.get("tiles", null)
	var tiles_out: Dictionary = {}
	if not (tiles_v is Dictionary):
		errors.append("ecology.tiles 必须是对象")
	else:
		var tv: Dictionary = tiles_v
		for key in ["moisture", "soil", "fertility", "degradation", "vegetation", "transition"]:
			var arr_v: Variant = tv.get(key, null)
			if not (arr_v is Array) or (arr_v as Array).size() != n:
				errors.append("ecology.tiles.%s 必须是长度 %d 的数组" % [key, n])
				tiles_out[key] = _zero_f32(n)
			else:
				var parsed: PackedFloat32Array = _zero_f32(n)
				for i in range(n):
					var val: Variant = (arr_v as Array)[i]
					if not _is_num(val):
						if errors.size() < 12:
							errors.append("ecology.tiles.%s[%d] 必须是数字" % [key, i])
						parsed[i] = 0.0
					else:
						var f: float = float(val)
						if is_nan(f) or is_inf(f) or f < -0.0001 or f > 1.5:
							if errors.size() < 12:
								errors.append("ecology.tiles.%s[%d] 超出范围 0..1.5" % [key, i])
						parsed[i] = clampf(f, 0.0, 1.5 if key == "transition" else 1.0)
				tiles_out[key] = parsed
		var st_v: Variant = tv.get("stage", null)
		if not (st_v is Array) or (st_v as Array).size() != n:
			errors.append("ecology.tiles.stage 必须是长度 %d 的数组" % n)
			tiles_out["stage"] = _zero_i32(n)
		else:
			var stages: PackedInt32Array = _zero_i32(n)
			for i in range(n):
				var sv: Variant = (st_v as Array)[i]
				if not _is_int(sv) or int(sv) < 0 or int(sv) >= Content.ECOLOGY_STAGE_ORDER.size():
					if errors.size() < 12:
						errors.append("ecology.tiles.stage[%d] 必须是合法阶段索引" % i)
					stages[i] = 0
				else:
					stages[i] = int(sv)
			tiles_out["stage"] = stages
	var regions_out: Array = []
	if regions_v is Array and (regions_v as Array).size() == rcount:
		for r in range(rcount):
			var rv: Variant = (regions_v as Array)[r]
			if not (rv is Dictionary):
				errors.append("ecology.regions[%d] 必须是对象" % r)
				regions_out.append(_new_region_state("r%d" % r))
				continue
			var rd: Dictionary = rv
			var key: String = String(rd.get("key", ""))
			if key != String(Content.REGION_ORDER[r]):
				errors.append("ecology.regions[%d].key 应为 %s（实际 %s）" % [r, String(Content.REGION_ORDER[r]), key])
			var ws: Variant = rd.get("water_stock", null)
			var wc: Variant = rd.get("water_capacity", null)
			if not _is_num(ws) or float(ws) < 0.0 or is_nan(float(ws)) or is_inf(float(ws)):
				errors.append("ecology.regions[%d].water_stock 必须是非负数字" % r)
				ws = 0.0
			if not _is_num(wc) or float(wc) <= 0.0 or is_nan(float(wc)) or is_inf(float(wc)):
				errors.append("ecology.regions[%d].water_capacity 必须是正数" % r)
				wc = 1.0
			var wd: Variant = rd.get("weather_day", -1)
			if not _is_int(wd):
				errors.append("ecology.regions[%d].weather_day 必须是整数" % r)
				wd = -1
			var rf: Variant = rd.get("rain_factor", 1.0)
			if not _is_num(rf) or is_nan(float(rf)) or is_inf(float(rf)):
				errors.append("ecology.regions[%d].rain_factor 必须是数字" % r)
				rf = 1.0
			var hbt: Variant = rd.get("harvest_berries_total", 0.0)
			var hwt: Variant = rd.get("harvest_wood_total", 0.0)
			if not _is_num(hbt) or not _is_num(hwt):
				errors.append("ecology.regions[%d] 采集累计必须是数字" % r)
				hbt = 0.0
				hwt = 0.0
			regions_out.append({
				"key": key, "water_stock": float(ws), "water_capacity": float(wc),
				"weather_day": int(wd), "rain_factor": float(rf),
				"harvest_berries_total": float(hbt), "harvest_wood_total": float(hwt),
			})
	var species_v: Variant = d.get("species", null)
	var fish_out: Array = _zeros_arr(rcount)
	var wild_out: Array = _zeros_arr(rcount)
	var dom_out: Array = _zeros_arr(rcount)
	if not (species_v is Dictionary):
		errors.append("ecology.species 必须是对象")
	else:
		var sp: Dictionary = species_v
		var fish_v: Variant = (sp.get("fish", {}) as Dictionary).get("regions", null) if sp.get("fish", {}) is Dictionary else null
		var sheep_v: Variant = sp.get("sheep", null) if sp.get("sheep", null) is Dictionary else null
		if not (fish_v is Array) or (fish_v as Array).size() != rcount:
			errors.append("ecology.species.fish.regions 必须是长度 %d 的数组" % rcount)
		else:
			for r in range(rcount):
				var fv: Variant = (fish_v as Array)[r]
				if not _is_nonneg_num(fv):
					errors.append("ecology.species.fish.regions[%d] 必须是非负数字" % r)
				else:
					fish_out[r] = float(fv)
		if sheep_v == null or not (sheep_v is Dictionary):
			errors.append("ecology.species.sheep 必须是对象")
		else:
			var wv: Variant = (sheep_v as Dictionary).get("wild", null)
			var dv: Variant = (sheep_v as Dictionary).get("domestic", null)
			for pair in [["wild", wv, wild_out], ["domestic", dv, dom_out]]:
				var arr2: Variant = pair[1]
				if not (arr2 is Array) or (arr2 as Array).size() != rcount:
					errors.append("ecology.species.sheep.%s 必须是长度 %d 的数组" % [String(pair[0]), rcount])
				else:
					for r in range(rcount):
						var qv: Variant = (arr2 as Array)[r]
						if not _is_nonneg_num(qv):
							errors.append("ecology.species.sheep.%s[%d] 必须是非负数字" % [String(pair[0]), r])
						else:
							(pair[2] as Array)[r] = float(qv)
	var food_v: Variant = d.get("food", null)
	var food_out: Dictionary = {"by_settlement": {}, "pending_heating": 0.0}
	if not (food_v is Dictionary):
		errors.append("ecology.food 必须是对象")
	else:
		var fd: Dictionary = food_v
		var by_v: Variant = fd.get("by_settlement", null)
		if not (by_v is Dictionary):
			errors.append("ecology.food.by_settlement 必须是对象")
		else:
			for k in (by_v as Dictionary).keys():
				var ks: String = str(k)
				var sid_i: int = ks.to_int()
				var fv2: Variant = (by_v as Dictionary)[k]
				if not _is_nonneg_num(fv2):
					errors.append("ecology.food.by_settlement[%s] 必须是非负数字" % ks)
				else:
					food_out["by_settlement"][sid_i] = float(fv2)
		var ph: Variant = fd.get("pending_heating", 0.0)
		if not _is_nonneg_num(ph):
			errors.append("ecology.food.pending_heating 必须是非负数字")
		else:
			food_out["pending_heating"] = float(ph)
	var exp_v: Variant = d.get("expected", null)
	var exp_out: Dictionary = {"total": {}, "region": {"berries": [], "wood": [], "stone": [], "iron": []}}
	if not (exp_v is Dictionary):
		errors.append("ecology.expected 必须是对象")
	else:
		var ed: Dictionary = exp_v
		var et_v: Variant = ed.get("total", null)
		if not (et_v is Dictionary):
			errors.append("ecology.expected.total 必须是对象")
		else:
			for res in STOCK_RESOURCES:
				var tv2: Variant = (et_v as Dictionary).get(res, null)
				if not _is_nonneg_num(tv2):
					errors.append("ecology.expected.total.%s 必须是非负数字" % res)
				else:
					exp_out["total"][res] = float(tv2)
		var er_v: Variant = ed.get("region", null)
		if not (er_v is Dictionary):
			errors.append("ecology.expected.region 必须是对象")
		else:
			for res2 in STOCK_RESOURCES:
				var arr3: Variant = (er_v as Dictionary).get(res2, null)
				if not (arr3 is Array) or (arr3 as Array).size() != rcount:
					errors.append("ecology.expected.region.%s 必须是长度 %d 的数组" % [res2, rcount])
				else:
					for r in range(rcount):
						var ev: Variant = (arr3 as Array)[r]
						if not _is_nonneg_num(ev):
							errors.append("ecology.expected.region.%s[%d] 必须是非负数字" % [res2, r])
						else:
							exp_out["region"][res2].append(float(ev))
	var ledger_v: Variant = d.get("ledger", null)
	var ledger_out: Dictionary = {}
	if not (ledger_v is Dictionary):
		errors.append("ecology.ledger 必须是对象")
	else:
		for res3 in RESOURCE_IDS:
			var lv: Variant = (ledger_v as Dictionary).get(res3, null)
			if not (lv is Dictionary):
				errors.append("ecology.ledger.%s 必须是对象" % res3)
				continue
			var ld: Dictionary = lv
			var le: Dictionary = {"initial": 0.0, "sources": {}, "sinks": {}, "flows": {}, "closing": 0.0, "residual": 0.0, "check_ok": true}
			for fld in ["initial", "closing"]:
				if not _is_num(ld.get(fld, null)):
					errors.append("ecology.ledger.%s.%s 必须是数字" % [res3, fld])
				else:
					le[fld] = float(ld[fld])
			for section in ["sources", "sinks", "flows"]:
				var sv2: Variant = ld.get(section, null)
				if not (sv2 is Dictionary):
					errors.append("ecology.ledger.%s.%s 必须是对象" % [res3, section])
					continue
				var keys: Array = SOURCE_KEYS if section == "sources" else (SINK_KEYS if section == "sinks" else FLOW_KEYS)
				for k2 in keys:
					var nv: Variant = (sv2 as Dictionary).get(k2, 0.0)
					if not _is_nonneg_num(nv):
						errors.append("ecology.ledger.%s.%s.%s 必须是非负数字" % [res3, section, k2])
						nv = 0.0
					le[section][k2] = float(nv)
			var tot: float = float(le["initial"])
			for k3 in le["sources"].keys():
				tot += float(le["sources"][k3])
			for k4 in le["sinks"].keys():
				tot -= float(le["sinks"][k4])
			var resid: float = float(le["closing"]) - tot
			le["residual"] = resid
			le["check_ok"] = absf(resid) <= 0.001
			if not bool(le["check_ok"]):
				errors.append("ecology.ledger.%s 不守恒（residual=%.6f）" % [res3, resid])
			ledger_out[res3] = le
	var causes_out: Array = []
	var causes_v: Variant = d.get("causes", [])
	if causes_v is Array:
		for cv in causes_v:
			if cv is Dictionary:
				causes_out.append((cv as Dictionary).duplicate(true))
	if causes_out.size() > MAX_CAUSES:
		causes_out = causes_out.slice(causes_out.size() - MAX_CAUSES, causes_out.size())
	var stats_out: Dictionary = {}
	var stats_v: Variant = d.get("stats", {})
	if stats_v is Dictionary:
		for sk in (stats_v as Dictionary).keys():
			var sv3: Variant = (stats_v as Dictionary)[sk]
			if _is_num(sv3) or sv3 is String:
				stats_out[String(sk)] = sv3
	var state_copy: Dictionary = {
		"enabled": true,
		"tick_count": int(d.get("tick_count", 0)) if _is_int(d.get("tick_count", 0)) else 0,
		"region_order": Content.REGION_ORDER.duplicate(),
		"tiles": tiles_out,
		"regions": regions_out,
		"species": {"fish": {"regions": fish_out}, "sheep": {"wild": wild_out, "domestic": dom_out}},
		"food": food_out,
		"expected": exp_out,
		"ledger": ledger_out,
		"causes": causes_out,
		"stats": stats_out,
	}
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "state": {}}
	return {"ok": true, "errors": [], "state": state_copy}


## 将 parse_state 的结果应用到 sim（在 Save.apply_document 已替换 world/biome/settlements 后调用）。
static func apply_state(sim, parsed: Dictionary) -> void:
	var ec: Dictionary = parsed.duplicate(true)
	var n: int = int(sim.cols) * int(sim.rows)
	# 运行时派生容器（不入档）：邻水/保留率/基础土肥/再生倍率与承载。
	ec["static"] = {
		"water_prox": _zero_f32(n),
		"retention": _zero_f32(n),
		"base_soil": _zero_f32(n),
		"base_fertility": _zero_f32(n),
		"regrowth": _zero_f32(n),
	}
	ec["carrying"] = _zero_f32(n)
	# 补全 stats 默认字段，避免旧/缺字段读取问题。
	var def_stats: Dictionary = _new_state(sim)["stats"]
	for k in def_stats.keys():
		if not ec["stats"].has(k):
			ec["stats"][k] = def_stats[k]
	sim.ecology_enabled = true
	sim.ecology_state = ec
	_refresh_static_fields(sim, ec, false)
	# 补全运行时派生字段（不进入存档）。
	for r in range(ec["regions"].size()):
		var reg: Dictionary = ec["regions"][r]
		reg["weather_day"] = int(reg.get("weather_day", -1))
		reg["rain_factor"] = float(reg.get("rain_factor", 1.0))
		reg["harvest_berries"] = 0.0
		reg["harvest_wood"] = 0.0
		reg["harvest_stone"] = 0.0
		reg["harvest_iron"] = 0.0
		reg["harvest_berries_per_day"] = 0.0
		reg["harvest_wood_per_day"] = 0.0
		reg["harvest_pressure"] = 0.0
		reg["grazing_pressure"] = 0.0
		reg["human_pressure"] = 0.0
		reg["degradation_delta"] = 0.0
		reg["_deg_gain"] = 0.0
		reg["_deg_recovery"] = 0.0
	# 读档不重新抽天气/推进 RNG：保留存档 weather_day/rain_factor，下一次生态 tick 才按新一天抽取；
	# 这样 tick 间（含日界）读档的即时签名与续跑结果均与未读档一致。
	_update_hydrology(sim, ec, 0.0, false, false)
	_recompute_region_aggregates(sim, ec)
	_refresh_species_region_fields(sim, ec)
	_update_ledger_checks(ec)


# ------------------------------------------------------------
# 小工具
# ------------------------------------------------------------

static func _zero_f32(n: int) -> PackedFloat32Array:
	var a: PackedFloat32Array = PackedFloat32Array()
	a.resize(n)
	a.fill(0.0)
	return a


static func _zero_i32(n: int) -> PackedInt32Array:
	var a: PackedInt32Array = PackedInt32Array()
	a.resize(n)
	a.fill(0)
	return a


static func _zeros_arr(n: int) -> Array:
	var a: Array = []
	for i in range(n):
		a.append(0.0)
	return a


static func _arr_from_f32(src: PackedFloat32Array) -> Array:
	var out: Array = []
	for v in src:
		out.append(float(v))
	return out


## 存档辅助：将嵌套字典/数组中的 int 统一转为 float（JSON 读回数字为 float；避免类型漂移）。
static func _json_num_normalize(v: Variant) -> Variant:
	if v is Dictionary:
		var out_d: Dictionary = {}
		for k in (v as Dictionary).keys():
			out_d[k] = _json_num_normalize((v as Dictionary)[k])
		return out_d
	if v is Array:
		var out_a: Array = []
		for item in v:
			out_a.append(_json_num_normalize(item))
		return out_a
	if typeof(v) == TYPE_INT:
		return float(v)
	return v


static func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _is_int(v: Variant) -> bool:
	if typeof(v) == TYPE_INT:
		return true
	if typeof(v) == TYPE_FLOAT:
		return absf(float(v) - round(float(v))) < 0.000001 and not is_nan(float(v)) and not is_inf(float(v))
	return false


static func _is_nonneg_num(v: Variant) -> bool:
	if not _is_num(v):
		return false
	var f: float = float(v)
	return not is_nan(f) and not is_inf(f) and f >= -0.000001


static func _new_region_state(key: String) -> Dictionary:
	return {"key": key, "water_stock": 0.0, "water_capacity": 1.0, "weather_day": -1, "rain_factor": 1.0, "harvest_berries_total": 0.0, "harvest_wood_total": 0.0}
