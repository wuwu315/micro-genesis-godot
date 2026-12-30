extends RefCounted
## P1-Pop：需求/健康/体温/庇护（D1）、生命周期/家庭/户/继承（D2）、
## 职业/岗位/技能/生产链/搬运（D3）、三族差异生效（E2）。
##
## 设计约束（docs/20）：
##   - 仅在大世界 + 显式 population_systems=true 时启用；默认 legacy/大世界/Eco-only 路径不变。
##   - 必须与 Eco 同时启用（v4；复用 C1/C4/取暖/食物/清地接口）。
##   - 个体仍真实存储在 sim.persons；不聚合、不删除个体；死亡仍走 Population._kill_person。
##   - 新增 RNG 流 population/lifecycle；派生缓存放 sim._pop_runtime，不入档。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const TimeModule = preload("res://scripts/sim/time.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const Paths = preload("res://scripts/sim/pathfinding.gd")
const Economy = preload("res://scripts/sim/economy.gd")
const Events = preload("res://scripts/sim/events.gd")
const FactionModule = preload("res://scripts/sim/faction.gd")
const Ecology = preload("res://scripts/sim/ecology.gd")
const Population = preload("res://scripts/sim/population.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site
const SKILL_FALLBACK := ["gathering", "building", "mining", "farming", "crafting", "research", "trade", "combat"]
const DEATH_CAUSES := ["starvation", "exhaustion", "cold", "heat", "illness", "injury", "old_age", "frailty", "drowning"]


# ------------------------------------------------------------
# 基础状态 / 配置
# ------------------------------------------------------------

static func is_active(sim) -> bool:
	return bool(sim.population_enabled) and sim.population_state is Dictionary and not (sim.population_state as Dictionary).is_empty()


static func clear(sim) -> void:
	sim.population_enabled = false
	sim.population_state = {}
	sim._pop_runtime = {}


static func _section(key: String) -> Dictionary:
	return Content.POPULATION.get(key, {})


static func _life(key: String, fallback: float = 0.0) -> float:
	return float(_section("lifecycle").get(key, fallback))


static func _need(key: String, fallback: float = 0.0) -> float:
	return float(_section("needs").get(key, fallback))


static func _work_cfg(key: String, fallback: float = 0.0) -> float:
	return float(_section("work").get(key, fallback))


static func _pop_cap(sim) -> int:
	if sim.world_config.has("population_cap"):
		return maxi(1, int(sim.world_config["population_cap"]))
	return maxi(1, int(_life("population_cap", 500.0)))


static func _sid(sim, settlement_id: int = -1) -> int:
	return settlement_id if settlement_id >= 0 else int(sim.default_settlement_id)


static func _default_polities(sim) -> int:
	return clampi(int(sim.world_config.get("polities", 1)), 1, 3)


static func _auto_marry(sim) -> bool:
	return bool(sim.world_config.get("auto_marry", true))


static func _new_state() -> Dictionary:
	return {
		"enabled": true,
		"tick_count": 0,
		"next_household_id": 1,
		"caps": {},
		"households": {},
		"stock": {},
		"heating": {},
		"counters": {
			"births": 0, "deaths": 0, "marriages": 0, "adult_transitions": 0,
			"elder_transitions": 0, "orphan_guardianships": 0, "migrations": 0,
			"berries_foraged": 0, "berry_stock_consumed": 0,
		},
		"stats": {
			"work_batches": 0, "work_blocked_events": 0, "wood_gathered": 0.0,
			"wood_delivered": 0.0, "planks_made": 0, "tools_made": 0, "meals_made": 0,
			"meals_consumed": 0, "animal_food_eaten": 0.0, "research_done": 0.0,
			"heating_consumed": 0.0, "heating_shortfall_days": 0,
			"berries_foraged": 0.0, "berry_stock_eaten": 0.0,
		},
		"causes": [],
		"histories": {},
		"deceased": {},
	}


# ------------------------------------------------------------
# 启用 / 挂载 / 初始化
# ------------------------------------------------------------

static func enable(sim, options: Dictionary = {}) -> Dictionary:
	if sim.world_mode != "big":
		return {"ok": false, "reason": "P1-Pop 仅支持大世界（请先 configure_big_world）。"}
	if is_active(sim):
		return {"ok": true, "already": true, "reason": ""}
	if not Content.ensure_loaded() or Content.POPULATION.is_empty():
		return {"ok": false, "reason": "population.json 未加载或校验失败：%s" % str(Content.get_errors())}
	var polities: int = int(options.get("polities", sim.world_config.get("polities", 1)))
	if polities < 1 or polities > 3:
		return {"ok": false, "reason": "polities 必须为 1..3。"}
	if options.has("race_mix") and not _valid_race_mix(options["race_mix"]):
		return {"ok": false, "reason": "race_mix 必须是已知种族→正数权重的对象。"}
	# Pop 依赖 Eco 的 v4 / 食物 / 工作接口；未启用则自动启用。
	if not sim.is_ecology_enabled():
		var er: Dictionary = sim.enable_ecology({})
		if not bool(er.get("ok", false)):
			return {"ok": false, "reason": "启用 Eco 失败：%s" % String(er.get("reason", ""))}
	sim.world_config["population_systems"] = true
	sim.world_config["population_systems_hz"] = float(options.get("population_systems_hz", sim.world_config.get("population_systems_hz", 1.0)))
	sim.world_config["polities"] = polities
	sim.world_config["auto_marry"] = bool(options.get("auto_marry", sim.world_config.get("auto_marry", true)))
	if options.has("population_cap"):
		sim.world_config["population_cap"] = int(options["population_cap"])
	if options.get("race_mix", null) is Dictionary:
		sim.world_config["race_mix"] = (options["race_mix"] as Dictionary).duplicate(true)
	sim._install_population_systems()
	var r: Dictionary = attach(sim)
	if not bool(r.get("ok", false)):
		sim.population_enabled = false
		sim.population_state = {}
		sim._pop_runtime = {}
		sim.world_config["population_systems"] = false
		sim.unregister_system("population.core")
		return r
	return {"ok": true, "already": false, "reason": "", "systems": sim.system_count()}


static func attach(sim) -> Dictionary:
	if sim.world_mode != "big":
		return {"ok": false, "reason": "P1-Pop 仅支持大世界。"}
	if Content.POPULATION.is_empty():
		return {"ok": false, "reason": "population.json 未加载。"}
	if not sim.is_ecology_enabled():
		return {"ok": false, "reason": "P1-Pop 需要先启用生态（v4 存档/食物/工作接口）。"}
	sim.population_enabled = true
	sim.population_state = _new_state()
	sim._pop_runtime = {}
	sim.rng_stream("population")
	sim.rng_stream("lifecycle")
	var polities: int = _default_polities(sim)
	if polities > 1:
		var pr: Dictionary = _setup_polities(sim, polities)
		if not bool(pr.get("ok", false)):
			sim.population_enabled = false
			sim.population_state = {}
			return pr
	_assign_races(sim)
	_init_persons(sim)
	_init_stock(sim)
	_init_caps(sim)
	_init_households(sim)
	_init_heating(sim)
	_ensure_jobs(sim)
	if _auto_marry(sim):
		_auto_pair(sim)
	_refresh_runtime(sim)
	return {"ok": true, "reason": "", "persons": sim.persons.size(), "households": sim.population_state["households"].size()}


static func _valid_race_mix(v: Variant) -> bool:
	if not (v is Dictionary) or (v as Dictionary).is_empty():
		return false
	var total: float = 0.0
	for k in (v as Dictionary).keys():
		if not Content.has_race(String(k)):
			return false
		var n: Variant = (v as Dictionary)[k]
		if typeof(n) != TYPE_INT and typeof(n) != TYPE_FLOAT:
			return false
		if float(n) <= 0.0:
			return false
		total += float(n)
	return total > 0.0


static func _setup_polities(sim, n: int) -> Dictionary:
	var rc: int = sim.region_count()
	var groups: Array = []
	for g in range(n):
		groups.append([])
	for ridx in range(rc):
		(groups[ridx % n] as Array).append(ridx)
	var fids: Array = [int(sim.default_faction_id)]
	var sids: Array = [int(sim.default_settlement_id)]
	# 先创建新势力/聚落（各自锚点区域此时无主，先避免默认势力抢占地盘）。
	for g in range(1, n):
		var fr: Dictionary = sim.create_faction({"name": "势力 %d" % (g + 1)})
		if not bool(fr.get("ok", false)):
			return {"ok": false, "reason": "创建势力失败：%s" % String(fr.get("reason", ""))}
		var fid: int = int(fr["id"])
		var sr: Dictionary = sim.create_settlement({
			"faction_id": fid, "name": "聚落 %d" % (g + 1), "region_id": -1,
			"wood": 8, "stone": 2, "iron": 0,
		})
		if not bool(sr.get("ok", false)):
			return {"ok": false, "reason": "创建聚落失败：%s" % String(sr.get("reason", ""))}
		fids.append(fid)
		sids.append(int(sr["id"]))
	# 区域领土由势力持有；各聚落跨区（region_id=-1），人口/住宅/资源分散在其势力各区，
	# Eco 工作选项按“本聚落成员所在区域”汇总（F1：-1 = 无单一区域/跨区）。
	var g0: Array = groups[0]
	var claim0: Dictionary = sim.set_faction_region(int(fids[0]), int(g0[0]), true)
	if not bool(claim0.get("ok", false)):
		return claim0
	for i in range(1, g0.size()):
		var c0: Dictionary = sim.set_faction_region(int(fids[0]), int(g0[i]), true)
		if not bool(c0.get("ok", false)):
			return c0
	# 新势力的其它区域。
	for g in range(1, n):
		var gg: Array = groups[g]
		for i in range(0, gg.size()):
			var cg: Dictionary = sim.set_faction_region(int(fids[g]), int(gg[i]), true)
			if not bool(cg.get("ok", false)):
				return cg
	# 人员/房屋/工地/建筑按区域分组归属（直接 F1 原始 API，避免触发 Pop 搬迁钩子）。
	for p in sim.persons:
		var ridx: int = sim.region_at_point(p.px, p.py)
		if ridx < 0:
			continue
		var gidx: int = ridx % n
		FactionModule.assign_person(sim, p, int(sids[gidx]))
	for h in sim.houses:
		var rh: int = sim.region_at_tile(h.hx + 1, h.hy + 1)
		if rh >= 0:
			FactionModule.assign_house(sim, h, int(sids[rh % n]))
	for st in sim.structures:
		var rs: int = sim.region_at_tile(st.hx + 1, st.hy + 1)
		if rs >= 0:
			FactionModule.assign_structure(sim, st, int(sids[rs % n]))
	for site in sim.sites:
		var rt: int = sim.region_at_tile(site.hx + 1, site.hy + 1)
		if rt >= 0:
			FactionModule.assign_site(sim, site, int(sids[rt % n]))
	sim.rebuild_affiliation_indexes()
	# 保存分组供 _assign_races 使用。
	sim._pop_runtime["polity_groups"] = groups.duplicate(true)
	return {"ok": true, "factions": fids, "settlements": sids}


static func _assign_races(sim) -> void:
	var mixed: Variant = sim.world_config.get("race_mix", null)
	var order: Array = sim.race_ids()
	if order.is_empty():
		order = ["human"]
	if mixed is Dictionary and not (mixed as Dictionary).is_empty():
		_assign_mixed_races(sim, mixed, order)
		return
	var n: int = _default_polities(sim)
	if n > 1:
		var polity_races: Array = sim.world_config.get("polity_races", order)
		var groups: Array = sim._pop_runtime.get("polity_groups", [])
		for g in range(mini(groups.size(), n)):
			var race_id: String = String(polity_races[g % polity_races.size()])
			if not Content.has_race(race_id):
				race_id = Content.default_race_id()
			var riders: Dictionary = {}
			for ridx in (groups[g] as Array):
				riders[int(ridx)] = true
			for p in sim.persons:
				if riders.has(sim.region_at_point(p.px, p.py)):
					FactionModule.set_person_race(sim, p, race_id)
		return
	# 单聚落且未给 race_mix：保留既有 race_id（P0 夹具默认 human）。
	for p in sim.persons:
		if not Content.has_race(p.race_id):
			FactionModule.set_person_race(sim, p, Content.default_race_id())


static func _assign_mixed_races(sim, mix: Dictionary, order: Array) -> void:
	var ids: Array = []
	for k in mix.keys():
		ids.append(String(k))
	ids.sort()
	var total_w: float = 0.0
	for rid in ids:
		total_w += float(mix[rid])
	# 按聚落分组，组内按 id 顺序分配，保证各族至少有比例对应的人数（确定性）。
	var by_sid: Dictionary = {}
	for p in sim.persons:
		var sid: int = int(p.settlement_id)
		if not by_sid.has(sid):
			by_sid[sid] = []
		(by_sid[sid] as Array).append(p)
	for sid in by_sid.keys():
		var arr: Array = by_sid[sid]
		arr.sort_custom(func(a, b): return int(a.id) < int(b.id))
		var n: int = arr.size()
		var counts: Dictionary = {}
		var assigned: int = 0
		for rid in ids:
			var c: int = int(floor(float(n) * float(mix[rid]) / total_w + 0.000001))
			counts[rid] = c
			assigned += c
		var left: int = n - assigned
		# 余数按权重从大到小补齐（稳定按 ids 顺序）。
		var sorted_ids: Array = ids.duplicate()
		sorted_ids.sort_custom(func(a, b): return float(mix[a]) > float(mix[b]))
		var k: int = 0
		while left > 0 and sorted_ids.size() > 0:
			var rid2: String = String(sorted_ids[k % sorted_ids.size()])
			counts[rid2] = int(counts[rid2]) + 1
			left -= 1
			k += 1
		var idx: int = 0
		for rid3 in ids:
			for j in range(int(counts[rid3])):
				if idx < n:
					FactionModule.set_person_race(sim, arr[idx], String(rid3))
					idx += 1


static func _skills_template(race_id: String) -> Dictionary:
	var rd: Dictionary = Content.race_def(race_id)
	var out: Dictionary = {}
	var sks: Dictionary = rd.get("skills", {})
	for k in (sks.keys() if not sks.is_empty() else SKILL_FALLBACK):
		out[String(k)] = 1.0
	if not out.has("research"):
		out["research"] = 1.0
	return out


static func _init_person_fields(sim, p, age_days: float = -1.0, sex: String = "") -> void:
	var rd: Dictionary = Content.race_def(p.race_id)
	var phys: Dictionary = rd.get("physiology", {})
	var lifespan: float = maxf(float(phys.get("lifespan_days", 80.0)), 1.0)
	var adult_age: float = maxf(_life("adult_age_days", 3.0), 0.01)
	if age_days < 0.0:
		var max_age: float = maxf(adult_age, lifespan * _life("initial_age_max_ratio", 0.72))
		var h: float = Hashing.hash01(int(p.id), 71, int(sim.world_seed) * 131 + 11)
		age_days = clampf(adult_age + h * (max_age - adult_age), adult_age, max_age)
	p.age_days = age_days
	var elder_age: float = lifespan * _life("elder_ratio", 0.72)
	if age_days < adult_age:
		p.life_stage = "child"
	elif age_days >= elder_age:
		p.life_stage = "elder"
	else:
		p.life_stage = "adult"
	if sex == "":
		sex = "female" if (int(p.id) % 2 == 0) else "male"
	p.sex = sex
	p.skills = _skills_template(p.race_id)
	p.health = maxf(0.0, _need("health_max", 100.0))
	p.body_temp = _need("body_temp_normal", 36.5)
	p.illness_days = 0.0
	p.injury_days = 0.0
	p.health_cause = ""
	p.profession = ""
	p.household_id = 0
	p.spouse_id = -1
	p.parent_ids.clear()
	p.child_ids.clear()
	p.guardian_id = -1
	p.next_birth_at = 0.0
	p.pregnant_until = -1.0
	p.work_phase = ""
	p.work_target = Vector2i(-1, -1)
	p.work_timer = 0.0
	p.work_blocked = ""
	p.eat_source = ""


static func _init_persons(sim) -> void:
	for p in sim.persons:
		_init_person_fields(sim, p)


static func _init_stock(sim) -> void:
	var st: Dictionary = sim.population_state
	for sid in sim.settlements.keys():
		var d: Dictionary = {}
		for iid in Content.POP_ITEMS.keys():
			d[String(iid)] = 0
		st["stock"][str(sid)] = d


## 每聚落人口上限：多聚落时把全局人口上限按初始人口比例分给各聚落（总和=全局上限）；
## 避免“全球一个坑位”被先到聚落抢占导致弱繁殖/短寿种族被挤出（长期三族/多势力稳定）。
static func _init_caps(sim) -> void:
	var st: Dictionary = sim.population_state
	var global_cap: int = _pop_cap(sim)
	var sids: Array = sim.settlements.keys()
	sids.sort()
	var caps: Dictionary = {}
	if sids.size() <= 1:
		if not sids.is_empty():
			caps[str(int(sids[0]))] = global_cap
		st["caps"] = caps
		return
	var total: int = 0
	for sid in sids:
		total += sim.settlement_population(int(sid))
	if total <= 0:
		for sid2 in sids:
			caps[str(int(sid2))] = 0
		st["caps"] = caps
		return
	var assigned: int = 0
	var fracs: Array = []
	for sid3 in sids:
		var p: int = sim.settlement_population(int(sid3))
		var raw: float = float(global_cap) * float(p) / float(total)
		var fl: int = int(floor(raw))
		caps[str(int(sid3))] = fl
		assigned += fl
		fracs.append({"sid": int(sid3), "frac": raw - float(fl)})
	var left: int = global_cap - assigned
	fracs.sort_custom(func(a, b):
		if absf(float(a["frac"]) - float(b["frac"])) > 0.0000001:
			return float(a["frac"]) > float(b["frac"])
		return int(a["sid"]) < int(b["sid"])
	)
	var k: int = 0
	while left > 0 and fracs.size() > 0:
		var sid4: int = int(fracs[k % fracs.size()]["sid"])
		caps[str(sid4)] = int(caps[str(sid4)]) + 1
		left -= 1
		k += 1
	st["caps"] = caps


static func _settlement_cap(sim, sid: int) -> int:
	var caps: Dictionary = sim.population_state.get("caps", {})
	if caps.has(str(sid)):
		return maxi(0, int(caps[str(sid)]))
	return _pop_cap(sim)


static func _init_heating(sim) -> void:
	var st: Dictionary = sim.population_state
	for sid in sim.settlements.keys():
		st["heating"][str(sid)] = {"last_day": -1, "shortfall": 0.0, "demand": 0.0, "consumed": 0.0}


static func _new_household(sim, head: Person, settlement_id: int, house_id: int) -> Dictionary:
	var st: Dictionary = sim.population_state
	var hid: int = int(st.get("next_household_id", 1))
	st["next_household_id"] = hid + 1
	var hh: Dictionary = {
		"id": hid, "settlement_id": settlement_id, "house_id": house_id,
		"head_id": int(head.id), "member_ids": [int(head.id)], "founded_day": int(sim.day),
	}
	st["households"][str(hid)] = hh
	head.household_id = hid
	return hh


## 搬家/入籍后把成员实际安置到新家门口（避免“人还在旧区域、家在另一区域”导致夜间无法回家/长期通勤耗尽精力）。
static func _settle_member_at_house(sim, p, house) -> void:
	if p == null or house == null:
		return
	p.inside = false
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.px = float(house.hx + 1) * float(Cfg.TILE) + float(Cfg.TILE) * 0.5
	p.py = float(house.hy + 3) * float(Cfg.TILE) + float(Cfg.TILE) * 0.5
	p.state = "idle"
	p.idle_timer = 0.05
	p.work_phase = ""
	p.work_target = Vector2i(-1, -1)
	p.work_timer = 0.0
	p.work_blocked = ""


static func _init_households(sim) -> void:
	var st: Dictionary = sim.population_state
	var sorted_persons: Array = sim.persons.duplicate()
	sorted_persons.sort_custom(func(a, b): return int(a.id) < int(b.id))
	var house_to_hid: Dictionary = {}
	for p in sorted_persons:
		var house: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
		if house != null and house_to_hid.has(house.id):
			var hid0: int = int(house_to_hid[house.id])
			var hh0: Dictionary = st["households"][str(hid0)]
			(hh0["member_ids"] as Array).append(int(p.id))
			p.household_id = hid0
			continue
		var new_house_id: int = -1
		if house != null:
			new_house_id = int(house.id)
			if house.owner_id == -1 or house.owner_id == p.id or not sim.person_by_id.has(house.owner_id):
				house.owner_id = int(p.id)
		var hh: Dictionary = _new_household(sim, p, int(p.settlement_id), new_house_id)
		if house != null:
			house_to_hid[house.id] = int(hh["id"])
	# 户内所有有房成员统一 home_id；无房户保持 -1。
	for p in sim.persons:
		var hh2: Dictionary = st["households"].get(str(p.household_id), {})
		if not hh2.is_empty():
			var h2: House = sim.house_by_id.get(int(hh2["house_id"])) if int(hh2["house_id"]) != -1 else null
			if h2 != null:
				p.home_id = int(h2.id)
			elif p.home_id != -1 and not sim.house_by_id.has(p.home_id):
				p.home_id = -1


# ------------------------------------------------------------
# 只读门面辅助
# ------------------------------------------------------------

static func _household_of(sim, p) -> Dictionary:
	if p == null or int(p.household_id) == 0:
		return {}
	var st: Dictionary = sim.population_state
	return st["households"].get(str(int(p.household_id)), {})


static func _household_has_house(hh: Dictionary) -> bool:
	return int(hh.get("house_id", -1)) != -1


static func _person_in_household(hh: Dictionary, pid: int) -> bool:
	return (hh.get("member_ids", []) as Array).has(pid)


static func _children_in_household(sim, hh: Dictionary) -> Array:
	var out: Array = []
	for pid in hh.get("member_ids", []):
		var p = sim.person_by_id.get(int(pid))
		if p != null and p.alive and p.life_stage == "child":
			out.append(p)
	return out


static func _tile_of(sim, p) -> Vector2i:
	return sim.person_tile(p)


static func _is_sheltered(sim, p) -> bool:
	if p.inside:
		return true
	var house: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
	if house == null:
		return false
	var pt: Vector2i = sim.person_tile(p)
	return pt.x == house.hx + 1 and pt.y == house.hy + 3


static func _ambient_temp(sim, p) -> float:
	var base: float = 12.0
	if sim.world_mode == "big":
		var ridx: int = sim.person_region(p)
		if ridx >= 0 and ridx < sim.regions.size():
			var theme: String = String(sim.regions[ridx].get("theme", ""))
			var clim: Dictionary = Content.ecology_climate(theme)
			base = float(clim.get("base_temp", 12.0))
	var season_id: String = TimeModule.season_id(sim.day)
	var sdef: Dictionary = Content.ecology_season(season_id)
	return base + float(sdef.get("temperature_delta", 0.0))


static func _heating_shortfall(sim, sid: int) -> float:
	var st: Dictionary = sim.population_state
	var h: Dictionary = st.get("heating", {}).get(str(sid), {})
	return maxf(0.0, float(h.get("shortfall", 0.0)))


static func _raw_wood_cap(sim, sid: int) -> int:
	var pop: int = sim.settlement_population(sid)
	return maxi(int(ceil(_work_cfg("raw_wood_cap_min", 12.0))), int(ceil(float(pop) * _work_cfg("raw_wood_cap_per_person", 0.5))))


static func _item_count(sim, sid: int, item_id: String) -> int:
	var st: Dictionary = sim.population_state
	return int((st.get("stock", {}).get(str(sid), {}) as Dictionary).get(item_id, 0))


static func _add_item(sim, sid: int, item_id: String, qty: int) -> void:
	if qty <= 0:
		return
	var st: Dictionary = sim.population_state
	if not st["stock"].has(str(sid)):
		st["stock"][str(sid)] = {}
	var d: Dictionary = st["stock"][str(sid)]
	d[item_id] = int(d.get(item_id, 0)) + qty


static func _sub_item(sim, sid: int, item_id: String, qty: int) -> bool:
	if qty <= 0:
		return true
	var st: Dictionary = sim.population_state
	var d: Dictionary = st.get("stock", {}).get(str(sid), {})
	if int(d.get(item_id, 0)) < qty:
		return false
	d[item_id] = int(d.get(item_id, 0)) - qty
	return true


static func _food_security_calc(sim, sid: int) -> Dictionary:
	var rt: Dictionary = sim._pop_runtime.get("food", {})
	if rt.has(str(sid)):
		return rt[str(sid)]
	return {"supply": 0.0, "per_capita": 0.0, "threshold": _life("food_per_person_min", 1.0), "ok": false, "components": {}}


static func _refresh_runtime(sim) -> void:
	var rt: Dictionary = {}
	# 区域资源快照（浆果）与退化（给食物安全/污染工效用）。
	var region_berries: Dictionary = {}
	var region_deg: Dictionary = {}
	if sim.world_mode == "big":
		for ridx in range(sim.regions.size()):
			var r: Dictionary = sim.regions[ridx]
			var bcount: int = 0
			for y in range(int(r["y0"]), int(r["y1"]) + 1):
				for x in range(int(r["x0"]), int(r["x1"]) + 1):
					bcount += int(sim.world[y][x].berries)
			region_berries[ridx] = bcount
			if Ecology.is_active(sim):
				var rs: Dictionary = sim.ecology_region_state(ridx)
				region_deg[ridx] = float(rs.get("degradation", 0.0))
			else:
				region_deg[ridx] = 0.0
	rt["region_berries"] = region_berries
	rt["region_degradation"] = region_deg
	# 每聚落区域集合、食物安全、Eco 工作选项快照。
	var regions_by_sid: Dictionary = {}
	for p in sim.persons:
		if not p.alive:
			continue
		var ridx2: int = sim.person_region(p)
		if ridx2 < 0:
			continue
		var sid: int = int(p.settlement_id)
		if not regions_by_sid.has(sid):
			regions_by_sid[sid] = {}
		(regions_by_sid[sid] as Dictionary)[ridx2] = true
	rt["regions_by_sid"] = regions_by_sid
	var food_out: Dictionary = {}
	var opt_out: Dictionary = {}
	for sid in sim.settlements.keys():
		var sid_i: int = int(sid)
		var berries: int = 0
		var rset: Dictionary = regions_by_sid.get(sid_i, {})
		for ridx3 in rset.keys():
			berries += int(region_berries.get(int(ridx3), 0))
		var meat: float = 0.0
		if Ecology.is_active(sim):
			meat = float(sim.ecology_food_stock(sid_i))
			opt_out[str(sid_i)] = sim.ecology_work_options(sid_i)
		var meals: int = _item_count(sim, sid_i, "meal")
		var stored_berries: int = _item_count(sim, sid_i, "berries")
		var popn: int = sim.settlement_population(sid_i)
		var supply: float = float(berries) + meat + float(meals) + float(stored_berries)
		var percap: float = supply / float(maxi(1, popn))
		var threshold: float = _life("food_per_person_min", 1.0)
		food_out[str(sid_i)] = {
			"supply": supply, "per_capita": percap, "threshold": threshold,
			"ok": percap >= threshold,
			"components": {"berries_on_tiles": berries, "berries_stocked": stored_berries, "animal_food": meat, "meals": meals, "population": popn},
		}
	rt["food"] = food_out
	rt["options"] = opt_out
	sim._pop_runtime = rt


static func _add_history(sim, p_or_id, kind: String, text: String, data: Dictionary = {}) -> void:
	if not is_active(sim):
		return
	var pid: int = int(p_or_id.id) if p_or_id is Object else int(p_or_id)
	var ev: Dictionary = {"kind": kind, "text": text, "day": int(sim.day), "sim_time": float(sim.sim_time), "data": data.duplicate(true)}
	var st: Dictionary = sim.population_state
	if not st["histories"].has(str(pid)):
		st["histories"][str(pid)] = []
	var arr: Array = st["histories"][str(pid)]
	arr.append(ev)
	while arr.size() > 20:
		arr.pop_front()


static func _add_cause(sim, kind: String, text: String, data: Dictionary = {}, person_id: int = -1, settlement_id: int = -1, race_id: String = "") -> void:
	if not is_active(sim):
		return
	var ev: Dictionary = {
		"kind": kind, "text": text, "day": int(sim.day), "sim_time": float(sim.sim_time),
		"person_id": person_id, "settlement_id": settlement_id, "race_id": race_id,
		"data": data.duplicate(true),
	}
	var st: Dictionary = sim.population_state
	var arr: Array = st["causes"]
	arr.append(ev)
	while arr.size() > 120:
		arr.pop_front()


static func _inc_counter(sim, key: String, n: int = 1) -> void:
	var c: Dictionary = sim.population_state["counters"]
	c[key] = int(c.get(key, 0)) + n


static func _add_stat(sim, key: String, val: float) -> void:
	var s: Dictionary = sim.population_state["stats"]
	s[key] = float(s.get(key, 0.0)) + val


# ------------------------------------------------------------
# 种族倍率 / 工效（E2）
# ------------------------------------------------------------

static func hunger_rate_mult(sim, p) -> float:
	if not is_active(sim):
		return 1.0
	var rd: Dictionary = Content.race_def(p.race_id)
	var phys: Dictionary = rd.get("physiology", {})
	var m: float = float(phys.get("food_need", 1.0))
	if p.life_stage == "child":
		m *= _life("child_food_mult", 0.6)
	elif p.life_stage == "elder":
		m *= _life("elder_food_mult", 0.85)
	return clampf(m, 0.1, 5.0)


static func energy_rate_mult(sim, p) -> float:
	if not is_active(sim):
		return 1.0
	var rd: Dictionary = Content.race_def(p.race_id)
	var phys: Dictionary = rd.get("physiology", {})
	var m: float = float(phys.get("energy_need", 1.0))
	if p.life_stage == "child":
		m *= _life("child_energy_mult", 0.7)
	elif p.life_stage == "elder":
		m *= _life("elder_energy_mult", 0.85)
	return clampf(m, 0.1, 5.0)


static func terrain_speed_mult(sim, p, terrain: String) -> float:
	if not is_active(sim):
		return 1.0
	var rd: Dictionary = Content.race_def(p.race_id)
	var aff: Dictionary = (rd.get("physiology", {}) as Dictionary).get("terrain_affinity", {})
	return clampf(float(aff.get(terrain, 1.0)), 0.5, 1.6)


static func _terrain_mult(sim, p) -> float:
	var pt: Vector2i = sim.person_tile(p)
	if sim._in_bounds(pt.x, pt.y):
		return terrain_speed_mult(sim, p, String(sim.world[pt.y][pt.x].terrain))
	return 1.0


static func _habitat_mult(sim, p) -> float:
	var ridx: int = sim.person_region(p)
	if ridx < 0 or ridx >= sim.regions.size():
		return 1.0
	var theme: String = String(sim.regions[ridx].get("theme", ""))
	var eco: Dictionary = (Content.race_def(p.race_id).get("ecology", {}) as Dictionary)
	var habitats: Array = eco.get("habitat", [])
	if habitats.has(theme):
		return 1.05
	var dep: float = clampf(float(eco.get("forest_dependency", 0.0)), 0.0, 1.0)
	return clampf(1.0 - (0.06 + 0.10 * dep), 0.5, 1.0)


static func _pollution_mult(sim, p) -> float:
	var ridx: int = sim.person_region(p)
	if ridx < 0:
		return 1.0
	var deg: float = float(sim._pop_runtime.get("region_degradation", {}).get(ridx, 0.0))
	var eco: Dictionary = Content.race_def(p.race_id).get("ecology", {})
	var sens: float = float(eco.get("pollution_sensitivity", 0.0))
	return clampf(1.0 - 0.2 * sens * deg, 0.5, 1.0)


static func _tool_bonus(sim, sid: int) -> float:
	var tools: int = _item_count(sim, sid, "tool")
	return minf(_work_cfg("tool_bonus_max", 0.10), float(tools) * _work_cfg("tool_bonus_per_tool", 0.005))


static func work_speed(sim, p, job_id: String = "") -> float:
	if not is_active(sim):
		return 1.0
	var jid: String = job_id if job_id != "" else String(p.profession)
	var jdef: Dictionary = Content.pop_job_def(jid)
	if jdef.is_empty():
		return 1.0
	var rd: Dictionary = Content.race_def(p.race_id)
	var phys: Dictionary = rd.get("physiology", {})
	var rskills: Dictionary = rd.get("skills", {})
	var attr: Dictionary = jdef.get("attr", {})
	var strength: float = maxf(0.01, float(phys.get("strength", 1.0)))
	var dexterity: float = maxf(0.01, float(phys.get("dexterity", 1.0)))
	var perception: float = maxf(0.01, float(phys.get("perception", 1.0)))
	var attr_mult: float = pow(strength, float(attr.get("strength", 0.0))) * pow(dexterity, float(attr.get("dexterity", 0.0))) * pow(perception, float(attr.get("perception", 0.0)))
	var skill_name: String = String(jdef.get("skill", "gathering"))
	var race_skill: float = pow(maxf(0.1, float(rskills.get(skill_name, 1.0))), float(jdef.get("skill_affinity", 0.3)))
	var lvl: float = float(p.skills.get(skill_name, 1.0))
	var skill_factor: float = 0.80 + 0.08 * (lvl - 1.0)
	var health_factor: float = 0.60 + 0.40 * clampf(p.health / maxf(1.0, _need("health_max", 100.0)), 0.0, 1.0)
	var stage_factor: float = 1.0
	if p.life_stage == "child":
		stage_factor = 0.0
	elif p.life_stage == "elder":
		stage_factor = _work_cfg("elder_speed_mult", 0.75)
	var total: float = attr_mult * race_skill * skill_factor * health_factor * stage_factor * _terrain_mult(sim, p) * _habitat_mult(sim, p) * _pollution_mult(sim, p)
	total *= 1.0 + _tool_bonus(sim, int(p.settlement_id))
	return clampf(total, 0.05, 5.0)


static func _job_duration(sim, p, job_def: Dictionary) -> float:
	var base: float = float(job_def.get("work_seconds", 2.4))
	if String(job_def.get("action", "")) == "recipe":
		var rdef: Dictionary = Content.pop_recipe_def(String(job_def.get("recipe", "")))
		if not rdef.is_empty():
			base = float(rdef.get("work_seconds", base))
	return base / maxf(0.05, work_speed(sim, p, String(p.profession)))


# ------------------------------------------------------------
# 1Hz 主 tick：取暖 → 需求/健康 → 年龄/寿命 → 出生 → 婚配/岗位
# ------------------------------------------------------------

static func tick(sim, dt: float) -> void:
	if not is_active(sim):
		return
	var st: Dictionary = sim.population_state
	st["tick_count"] = int(st.get("tick_count", 0)) + 1
	_refresh_runtime(sim)
	_update_heating(sim)
	var dt_days: float = dt / float(Cfg.CYCLE)
	var snapshot: Array = sim.persons.duplicate()
	for p in snapshot:
		if p.alive:
			_update_needs(sim, p, dt, dt_days)
	snapshot = sim.persons.duplicate()
	for p in snapshot:
		if p.alive:
			_lifecycle_person(sim, p, dt_days)
	_process_births(sim)
	if _auto_marry(sim):
		_auto_pair(sim)
	_ensure_jobs(sim)


static func _update_heating(sim) -> void:
	var st: Dictionary = sim.population_state
	if not (st["heating"] is Dictionary):
		st["heating"] = {}
	for sid in sim.settlements.keys():
		var sid_i: int = int(sid)
		var key: String = str(sid_i)
		if not st["heating"].has(key):
			st["heating"][key] = {"last_day": -1, "shortfall": 0.0, "demand": 0.0, "consumed": 0.0}
		var h: Dictionary = st["heating"][key]
		if int(h.get("last_day", -1)) == int(sim.day):
			continue
		var demand: float = 0.0
		if Ecology.is_active(sim):
			demand = float(sim.ecology_heating_demand(-1, sid_i))
		var consumed: float = 0.0
		if demand > 0.0 and Ecology.is_active(sim):
			var res: Dictionary = sim.ecology_consume_heating(sid_i)
			consumed = float(res.get("consumed", 0.0))
		var shortfall: float = maxf(0.0, demand - consumed)
		# 浮点需求（500×0.02×0.2=2.0000000000000004）与整数木材消耗的微小尾差按满足处理。
		if shortfall < 0.001:
			shortfall = 0.0
		h["last_day"] = int(sim.day)
		h["demand"] = demand
		h["consumed"] = consumed
		h["shortfall"] = shortfall
		if demand > 0.0:
			_add_stat(sim, "heating_consumed", consumed)
		if shortfall > 0.0:
			_add_stat(sim, "heating_shortfall_days", 1.0)
			_add_cause(sim, "heating_shortfall", "聚落 %d 第 %d 日取暖薪柴不足（需求 %.2f，实际 %.2f）。" % [sid_i, int(sim.day), demand, consumed],
				{"settlement_id": sid_i, "demand": demand, "consumed": consumed, "shortfall": shortfall}, -1, sid_i, "")


static func _update_needs(sim, p, dt: float, dt_days: float) -> void:
	if not p.alive:
		return
	var sheltered: bool = _is_sheltered(sim, p)
	var target_temp: float = _need("body_temp_normal", 36.5)
	if sheltered:
		if _heating_shortfall(sim, int(p.settlement_id)) > 0.0:
			target_temp -= _need("unheated_shelter_temp_penalty", 1.0)
	else:
		var ambient: float = _ambient_temp(sim, p)
		var raw_target: float = _need("body_temp_normal", 36.5) + (ambient - _need("ambient_temp_ref", 12.0)) * _need("ambient_body_scale", 0.12)
		target_temp = clampf(raw_target, _need("body_temp_min", 34.8), _need("body_temp_max", 38.0))
	var relax: float = clampf(_need("body_temp_relax_per_day", 3.0) * dt_days, 0.0, 1.0)
	p.body_temp += (target_temp - p.body_temp) * relax

	var cause: String = ""
	var dmg: float = 0.0
	var rng: RandomNumberGenerator = sim.rng_stream("lifecycle")
	var health_max: float = maxf(1.0, _need("health_max", 100.0))

	# 已有病/伤：按日扣健康，并递减剩余天数。
	if p.illness_days > 0.0:
		p.illness_days = maxf(0.0, p.illness_days - dt_days)
		dmg += _need("illness_hp_per_day", 2.0) * dt_days
		cause = "illness"
	if p.injury_days > 0.0:
		p.injury_days = maxf(0.0, p.injury_days - dt_days)
		dmg += _need("injury_hp", 8.0) / maxf(1.0, _need("injury_days", 1.0)) * dt_days
		if cause == "":
			cause = "injury"

	# 轻病/轻伤事件：只扣健康/降低工效，不直接致死（D5 完整疾病/事故留 P2）。
	var ill_roll: float = rng.randf()
	if p.illness_days <= 0.0:
		var ill_chance: float = _need("illness_chance_per_day", 0.008) * dt_days
		if p.health < 60.0 or p.body_temp < _need("cold_threshold", 35.8):
			ill_chance *= 2.0
		if ill_roll < ill_chance:
			p.illness_days = _need("illness_days", 1.5)
			p.health_cause = "illness"
			var txt_i: String = "%s 染上了轻病（%s）。" % [p.name, TimeModule.season_name(sim.day)]
			_add_history(sim, p, "illness", txt_i)
			_add_cause(sim, "illness", txt_i, {"race_id": p.race_id}, int(p.id), int(p.settlement_id), String(p.race_id))
	var job_def: Dictionary = Content.pop_job_def(String(p.profession))
	if bool(job_def.get("physical", false)) and p.state == "popWork" and p.work_phase != "" and p.work_phase != "blocked":
		var inj_roll: float = rng.randf()
		if p.injury_days <= 0.0 and inj_roll < _need("injury_chance_per_day", 0.006) * dt_days:
			var inj_dmg: float = _need("injury_hp", 8.0)
			p.injury_days = _need("injury_days", 1.0)
			p.health = maxf(0.0, p.health - inj_dmg)
			p.health_cause = "injury"
			var txt_j: String = "%s 在%s中受了轻伤。" % [p.name, String(job_def.get("name", "工作"))]
			_add_history(sim, p, "injury", txt_j)
			_add_cause(sim, "injury", txt_j, {"job_id": p.profession}, int(p.id), int(p.settlement_id), String(p.race_id))

	if p.hunger >= 100.0:
		dmg += _need("starvation_hp_per_day", 24.0) * dt_days
		if cause == "":
			cause = "starvation"
	if p.energy <= 0.001:
		dmg += _need("exhaustion_hp_per_day", 6.0) * dt_days
		if cause == "":
			cause = "exhaustion"
	var cold_th: float = _need("cold_threshold", 35.8)
	if p.body_temp < cold_th:
		dmg += _need("cold_hp_per_day", 6.0) * dt_days * (cold_th - p.body_temp + 0.15)
		if cause == "":
			cause = "cold"
	var heat_th: float = _need("heat_threshold", 37.6)
	if p.body_temp > heat_th:
		dmg += _need("heat_hp_per_day", 6.0) * dt_days * (p.body_temp - heat_th + 0.15)
		if cause == "":
			cause = "heat"

	if dmg > 0.0:
		p.health = maxf(0.0, p.health - dmg)
		if cause != "":
			p.health_cause = cause
	else:
		# 恢复：无病/伤/饥/冷/热且饥饿<90 时缓慢回血。
		if p.hunger < 90.0 and p.health < health_max:
			p.health = minf(health_max, p.health + _need("health_regen_per_day", 8.0) * dt_days)
	if p.health <= 0.0:
		var dc: String = cause if cause != "" else String(p.health_cause)
		if dc == "":
			dc = "frailty"
		_die(sim, p, dc)


static func _lifecycle_person(sim, p, dt_days: float) -> void:
	if not p.alive:
		return
	p.age_days += dt_days
	var rd: Dictionary = Content.race_def(p.race_id)
	var phys: Dictionary = rd.get("physiology", {})
	var lifespan: float = maxf(1.0, float(phys.get("lifespan_days", 80.0)))
	var adult_age: float = _life("adult_age_days", 3.0)
	var elder_age: float = lifespan * _life("elder_ratio", 0.72)
	if p.life_stage == "child" and p.age_days >= adult_age:
		p.life_stage = "adult"
		p.guardian_id = -1
		_inc_counter(sim, "adult_transitions")
		var t1: String = "%s 成年了（%d 日）。" % [p.name, adult_age]
		_add_history(sim, p, "adult", t1)
		_add_cause(sim, "adulthood", t1, {"age_days": p.age_days}, int(p.id), int(p.settlement_id), String(p.race_id))
	elif p.life_stage == "adult" and p.age_days >= elder_age:
		p.life_stage = "elder"
		_inc_counter(sim, "elder_transitions")
		var t2: String = "%s 步入老年。" % p.name
		_add_history(sim, p, "elder", t2)
		_add_cause(sim, "elder", t2, {"age_days": p.age_days}, int(p.id), int(p.settlement_id), String(p.race_id))
	if p.age_days >= lifespan:
		_die(sim, p, "old_age")


static func _can_conceive(sim, p) -> bool:
	if not p.alive or p.sex != "female" or p.life_stage != "adult":
		return false
	if p.spouse_id == -1:
		return false
	var sp = sim.person_by_id.get(p.spouse_id)
	if sp == null or not sp.alive or sp.race_id != p.race_id or int(sp.settlement_id) != int(p.settlement_id):
		return false
	if p.health < _life("min_birth_health", 65.0) or p.hunger > _life("max_birth_hunger", 75.0):
		return false
	if sim.settlement_population(int(p.settlement_id)) >= _settlement_cap(sim, int(p.settlement_id)):
		return false
	var hh: Dictionary = _household_of(sim, p)
	if hh.is_empty() or not _household_has_house(hh):
		return false
	if _children_in_household(sim, hh).size() >= int(_life("max_children_per_household", 4)):
		return false
	var fs: Dictionary = _food_security_calc(sim, int(p.settlement_id))
	if not bool(fs.get("ok", false)):
		return false
	return true


static func _birth_delay_seconds(sim, p) -> float:
	var interval: float = _life("birth_interval_days", 2.0) * float(Cfg.CYCLE)
	var rd: Dictionary = Content.race_def(p.race_id)
	var rate: float = maxf(0.1, float((rd.get("physiology", {}) as Dictionary).get("reproduction_rate", 1.0)))
	return interval / rate


static func _process_births(sim) -> void:
	var candidates: Array = sim.persons.duplicate()
	for p in candidates:
		if not p.alive or p.sex != "female":
			continue
		if p.pregnant_until < 0.0:
			if not _can_conceive(sim, p):
				continue
			if p.next_birth_at <= 0.0:
				p.next_birth_at = sim.sim_time + _birth_delay_seconds(sim, p) * (0.35 + 0.30 * Hashing.hash01(int(p.id), 91, int(sim.world_seed) * 131 + 7))
				continue
			if sim.sim_time < p.next_birth_at:
				continue
			var gest: float = _life("gestation_days", 0.25) * float(Cfg.CYCLE)
			p.pregnant_until = sim.sim_time + gest
			_add_history(sim, p, "pregnant", "有了身孕。")
		elif sim.sim_time >= p.pregnant_until:
			if sim.settlement_population(int(p.settlement_id)) >= _settlement_cap(sim, int(p.settlement_id)):
				continue
			if p.health < 30.0 or p.hunger > 95.0:
				continue
			var hh: Dictionary = _household_of(sim, p)
			if hh.is_empty() or not _household_has_house(hh):
				continue
			if not bool(_food_security_calc(sim, int(p.settlement_id)).get("ok", false)):
				continue
			_birth(sim, p)


static func _birth(sim, mother) -> void:
	if not mother.alive:
		return
	var father = sim.person_by_id.get(int(mother.spouse_id)) if mother.spouse_id != -1 else null
	if father != null and (not father.alive or father.race_id != mother.race_id):
		father = null
	var hh: Dictionary = _household_of(sim, mother)
	var house: House = sim.house_by_id.get(int(hh.get("house_id", -1))) if not hh.is_empty() else null
	var tx: int = house.hx + 1 if house != null else sim.person_tile(mother).x
	var ty: int = house.hy + 3 if house != null else sim.person_tile(mother).y
	var prng: RandomNumberGenerator = sim.rng_stream("population")
	var child_sex: String = "female" if prng.randf() < 0.5 else "male"
	var parent_ids: Array = [int(mother.id)]
	if father != null:
		parent_ids.append(int(father.id))
	var opts: Dictionary = {
		"tx": tx, "ty": ty, "race_id": mother.race_id, "settlement_id": int(mother.settlement_id),
		"home_id": int(house.id) if house != null else -1,
		"hunger": 20.0, "energy": 80.0, "idle_timer": 0.05,
		"pop_birth": true, "household_id": int(hh.get("id", 0)), "parent_ids": parent_ids,
		"sex": child_sex, "age_days": 0.0,
	}
	var child = sim._add_person(opts)
	if child == null:
		return
	mother.pregnant_until = -1.0
	mother.next_birth_at = sim.sim_time + _birth_delay_seconds(sim, mother)
	_inc_counter(sim, "births")
	var txt: String = "%s 生下了一个%s（%s）。" % [mother.name, "女儿" if child_sex == "female" else "儿子", child.name]
	_add_history(sim, mother, "birth", txt, {"child_id": int(child.id)})
	if father != null:
		_add_history(sim, father, "birth", txt, {"child_id": int(child.id)})
	_add_history(sim, child, "born", "出生于聚落 %d，母亲 %s。" % [int(mother.settlement_id), mother.name], {"mother_id": int(mother.id), "father_id": int(father.id) if father != null else -1})
	_add_cause(sim, "birth", txt, {"mother_id": int(mother.id), "father_id": int(father.id) if father != null else -1, "child_id": int(child.id), "race_id": child.race_id}, int(child.id), int(child.settlement_id), String(child.race_id))
	Events.log(sim, "%s 出生了（%s）。" % [child.name, Content.race_name(child.race_id)], "nature")


static func _die(sim, p, cause: String) -> void:
	if not p.alive:
		return
	if not is_active(sim):
		sim._kill_person(p, "starve" if cause == "starvation" else cause)
		return
	sim._kill_person(p, "pop_" + cause)


static func kill_with_reason(sim, p, reason: String) -> void:
	var cause: String = "frailty"
	match reason:
		"starve":
			cause = "starvation"
		"drown":
			cause = "drowning"
		"cold":
			cause = "cold"
		"injury":
			cause = "injury"
		_:
			cause = reason
	sim._kill_person(p, "pop_" + cause)


# ------------------------------------------------------------
# 家庭：同族婚配（无跨族/无混血）、户合并
# ------------------------------------------------------------

static func _single_ready(sim, p) -> bool:
	if not p.alive or p.spouse_id != -1 or not (p.child_ids as Array).is_empty():
		return false
	if not (p.life_stage == "adult" or p.life_stage == "elder"):
		return false
	if p.health < _life("min_marriage_health", 40.0):
		return false
	var hh: Dictionary = _household_of(sim, p)
	if hh.is_empty():
		return false
	return true


static func _auto_pair(sim) -> void:
	if not is_active(sim):
		return
	# 先在同聚落、同区域内的单身者中配对：初始 500 人分布 6 区（每区约 83 人），
	# 若跨区任意配对会把人口全部吸进少数区域（旧实现按 id 小者留房→全部集中到偶数区），
	# 导致其余区域的住房/浆果/野羊/鱼闲置，冬季局部过载与食物追逐。跨区配对仅作兜底。
	var by_area: Dictionary = {}
	for p in sim.persons:
		if not _single_ready(sim, p):
			continue
		var sid: int = int(p.settlement_id)
		var ridx: int = sim.region_at_point(p.px, p.py)
		var key: int = sid * 1000 + ridx
		if not by_area.has(key):
			by_area[key] = {"female": [], "male": []}
		(by_area[key][p.sex] as Array).append(p)
	var keys: Array = by_area.keys()
	keys.sort()
	for key2 in keys:
		_pair_lists(sim, by_area[key2]["female"], by_area[key2]["male"])
	# 兜底：同聚落内剩余的单身者跨区域补齐（同族/无近亲/不同户仍由 _pair 校验）。
	var by_sid: Dictionary = {}
	for p2 in sim.persons:
		if not _single_ready(sim, p2):
			continue
		var sid2: int = int(p2.settlement_id)
		if not by_sid.has(sid2):
			by_sid[sid2] = {"female": [], "male": []}
		(by_sid[sid2][p2.sex] as Array).append(p2)
	var sid_keys: Array = by_sid.keys()
	sid_keys.sort()
	for sid3 in sid_keys:
		_pair_lists(sim, by_sid[sid3]["female"], by_sid[sid3]["male"])


static func _pair_lists(sim, females_in: Array, males_in: Array) -> void:
	var females: Array = females_in.duplicate()
	var males: Array = males_in.duplicate()
	females.sort_custom(func(a, b): return int(a.id) < int(b.id))
	males.sort_custom(func(a, b): return int(a.id) < int(b.id))
	for f in females:
		if not f.alive or f.spouse_id != -1:
			continue
		for m in males:
			if not m.alive or m.spouse_id != -1:
				continue
			if int(f.household_id) == int(m.household_id):
				continue
			var r: Dictionary = _pair(sim, f, m, true)
			if bool(r.get("ok", false)):
				break


static func marry(sim, a, b) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "P1-Pop 未启用。"}
	return _pair(sim, a, b, false)


static func _pair(sim, a, b, auto_mode: bool) -> Dictionary:
	if a == null or b == null or not (a is Object) or not (b is Object):
		return {"ok": false, "reason": "婚配双方不存在。"}
	if sim.person_by_id.get(int(a.id)) != a or not a.alive or sim.person_by_id.get(int(b.id)) != b or not b.alive:
		return {"ok": false, "reason": "婚配双方必须存活。"}
	if int(a.id) == int(b.id):
		return {"ok": false, "reason": "不能与自身婚配。"}
	if a.sex == b.sex:
		return {"ok": false, "reason": "P1 配偶需为一男一女。"}
	if a.race_id != b.race_id:
		return {"ok": false, "reason": "禁止跨族通婚（%s 与 %s）。" % [a.race_id, b.race_id]}
	if int(a.settlement_id) != int(b.settlement_id):
		return {"ok": false, "reason": "婚配双方需在同一聚落。"}
	if not _single_ready(sim, a) or not _single_ready(sim, b):
		return {"ok": false, "reason": "需成年/非老弱且未婚、无子女、健康达标。"}
	if (a.parent_ids as Array).has(int(b.id)) or (b.parent_ids as Array).has(int(a.id)):
		return {"ok": false, "reason": "直系亲属不能婚配。"}
	if int(a.household_id) == int(b.household_id):
		return {"ok": false, "reason": "同一户成员不能婚配（含同胞）。"}
	var hha: Dictionary = _household_of(sim, a)
	var hhb: Dictionary = _household_of(sim, b)
	if hha.is_empty() or hhb.is_empty():
		return {"ok": false, "reason": "双方必须已入某户。"}
	var ha: bool = _household_has_house(hha)
	var hb: bool = _household_has_house(hhb)
	if not ha and not hb:
		return {"ok": false, "reason": "没有住房，不能成家。"}
	# 选择保留的户：优先有房者；双方都有房时保留 id 较小者；mover 加入 target。
	var target_p: Person = a
	var mover: Person = b
	var target_hh: Dictionary = hha
	if not ha and hb:
		target_p = b
		mover = a
		target_hh = hhb
	elif ha and hb:
		# 自动婚配时按区域现有人口均衡选择婚房所在区：默认夹具每个区域初始为单一性别，
		# 若总是保留 id 较小者的房屋，全部新婚户会被吸进半数区域（其余区域房屋/浆果/野羊闲置）。
		var prefer_a: bool = int(a.id) < int(b.id)
		if auto_mode:
			var ra: int = sim.region_at_tile(sim.house_by_id[int(hha["house_id"])].hx + 1, sim.house_by_id[int(hha["house_id"])].hy + 1)
			var rb: int = sim.region_at_tile(sim.house_by_id[int(hhb["house_id"])].hx + 1, sim.house_by_id[int(hhb["house_id"])].hy + 1)
			if ra != rb:
				var load_a: int = 0
				var load_b: int = 0
				for q in sim.persons:
					if not q.alive or int(q.settlement_id) != int(a.settlement_id):
						continue
					var qr: int = sim.region_at_point(q.px, q.py)
					if qr == ra:
						load_a += 1
					elif qr == rb:
						load_b += 1
				prefer_a = load_a < load_b or (load_a == load_b and int(a.id) < int(b.id))
		if not prefer_a:
			target_p = b
			mover = a
			target_hh = hhb
	var old_hh: Dictionary = _household_of(sim, mover)
	var old_hh_id: int = int(mover.household_id)
	_remove_member_from_household(sim, mover, old_hh)
	# 加入 target 户（若 mover 若是 target_p 的户已被删除？不同户不会）。
	var tid: int = int(target_hh.get("id", 0))
	if tid == 0 or not sim.population_state["households"].has(str(tid)):
		# 极端：恢复性失败（不应发生）。回滚 mover 到旧户。
		if old_hh_id != 0 and sim.population_state["households"].has(str(old_hh_id)):
			sim.population_state["households"][str(old_hh_id)]["member_ids"].append(int(mover.id))
			mover.household_id = old_hh_id
		return {"ok": false, "reason": "婚配户合并失败。"}
	(target_hh["member_ids"] as Array).append(int(mover.id))
	mover.household_id = tid
	target_p.spouse_id = int(mover.id)
	mover.spouse_id = int(target_p.id)
	var hid_house: int = int(target_hh.get("house_id", -1))
	if hid_house != -1:
		var target_house: House = sim.house_by_id.get(hid_house)
		for pid in target_hh["member_ids"]:
			var mp = sim.person_by_id.get(int(pid))
			if mp != null:
				mp.home_id = hid_house
		# 迁入方实际搬到新家（尤其跨区域成家）；否则仍按旧区域工作，夜间可能来不及回家。
		if target_house != null:
			_settle_member_at_house(sim, mover, target_house)
	_inc_counter(sim, "marriages")
	var txt: String = "%s 与 %s 结为同族伴侣。" % [a.name, b.name]
	_add_history(sim, a, "marriage", txt, {"spouse_id": int(b.id)})
	_add_history(sim, b, "marriage", txt, {"spouse_id": int(a.id)})
	_add_cause(sim, "marriage", txt, {"a": int(a.id), "b": int(b.id), "race_id": a.race_id}, int(a.id), int(a.settlement_id), String(a.race_id))
	Events.log(sim, "%s 与 %s 成家了。" % [a.name, b.name], "nature")
	# 新婚女性排一个较早的首次生育窗口（确定性 hash）。
	for pp in [a, b]:
		if pp.sex == "female" and pp.next_birth_at <= 0.0:
			pp.next_birth_at = sim.sim_time + _birth_delay_seconds(sim, pp) * (0.25 + 0.25 * Hashing.hash01(int(pp.id), 93, int(sim.world_seed) * 131 + 3))
	return {"ok": true, "reason": "", "household_id": tid, "head_id": int(target_hh.get("head_id", target_p.id))}


static func _remove_member_from_household(sim, p, hh: Dictionary) -> void:
	if hh.is_empty():
		p.household_id = 0
		return
	var hid: int = int(hh.get("id", 0))
	(hh["member_ids"] as Array).erase(int(p.id))
	p.household_id = 0
	if int(hh.get("head_id", -1)) == int(p.id):
		hh["head_id"] = -1
	var house: House = sim.house_by_id.get(int(hh.get("house_id", -1))) if int(hh.get("house_id", -1)) != -1 else null
	if (hh["member_ids"] as Array).is_empty():
		if house != null and house.owner_id == int(p.id):
			house.owner_id = -1
		hh["house_id"] = -1
		sim.population_state["households"].erase(str(hid))
		return
	if int(hh.get("head_id", -1)) == -1:
		# 户主迁出：优先成年成员，其次第一个成员。
		var new_head_id: int = -1
		var best_age: float = -1.0
		for mid in hh["member_ids"]:
			var mp = sim.person_by_id.get(int(mid))
			if mp == null:
				continue
			if mp.life_stage != "child" and mp.age_days > best_age:
				best_age = mp.age_days
				new_head_id = int(mid)
		if new_head_id == -1:
			new_head_id = int((hh["member_ids"] as Array)[0])
		hh["head_id"] = new_head_id
		if house != null:
			house.owner_id = new_head_id
	if house != null:
		for mid2 in hh["member_ids"]:
			var mp2 = sim.person_by_id.get(int(mid2))
			if mp2 != null:
				mp2.home_id = int(house.id)


# ------------------------------------------------------------
# 岗位：目标岗位/在岗/空缺/匹配；成人（含老年）按种族技能补齐
# ------------------------------------------------------------

static func _job_targets(sim, sid: int, adults_n: int) -> Dictionary:
	var out: Dictionary = {}
	var active: Array = []
	var order: Array = Content.POP_JOBS_ORDER.duplicate()
	for jid in order:
		out[String(jid)] = 0
		var jd: Dictionary = Content.pop_job_def(String(jid))
		if jd.is_empty():
			continue
		if bool(jd.get("requires_ecology", false)) and not Ecology.is_active(sim):
			continue
		active.append(jid)
	if active.is_empty() or adults_n <= 0:
		return out
	var remaining: int = adults_n
	for jid2 in active:
		var mn: int = mini(int(Content.pop_job_def(String(jid2)).get("min_slots", 0)), remaining)
		out[jid2] = mn
		remaining -= mn
	if remaining > 0:
		var share_sum: float = 0.0
		for jid3 in active:
			share_sum += float(Content.pop_job_def(String(jid3)).get("share", 0.0))
		if share_sum <= 0.0:
			share_sum = float(active.size())
		var fracs: Array = []
		var assigned: int = 0
		for jid4 in active:
			var jd4: Dictionary = Content.pop_job_def(String(jid4))
			var sh: float = float(jd4.get("share", 1.0 / float(active.size())))
			var raw: float = float(remaining) * sh / share_sum
			var fl: int = int(floor(raw))
			out[jid4] = int(out[jid4]) + fl
			assigned += fl
			fracs.append({"jid": jid4, "frac": raw - float(fl)})
		var left: int = remaining - assigned
		fracs.sort_custom(func(x, y):
			if absf(float(x["frac"]) - float(y["frac"])) > 0.0000001:
				return float(x["frac"]) > float(y["frac"])
			return order.find(x["jid"]) < order.find(y["jid"])
		)
		var k: int = 0
		while left > 0 and fracs.size() > 0:
			out[String(fracs[k % fracs.size()]["jid"])] = int(out[String(fracs[k % fracs.size()]["jid"])]) + 1
			left -= 1
			k += 1
	return out


static func _job_candidate_score(sim, p, jid: String) -> float:
	var jd: Dictionary = Content.pop_job_def(jid)
	var rd: Dictionary = Content.race_def(p.race_id)
	var rskills: Dictionary = rd.get("skills", {})
	var base: float = float(rskills.get(String(jd.get("skill", "gathering")), 1.0))
	var tie: float = Hashing.hash01(int(p.id), String(jid).hash() & 0x7fffffff, int(sim.world_seed) * 131 + 17)
	return base + tie * 0.01


static func _clear_work_state(p) -> void:
	if p.state == "popWork":
		p.state = "idle"
		p.idle_timer = 0.05
	p.work_phase = ""
	p.work_target = Vector2i(-1, -1)
	p.work_timer = 0.0
	p.work_blocked = ""


static func _ensure_jobs(sim) -> void:
	if not is_active(sim):
		return
	for sid in sim.settlements.keys():
		var sid_i: int = int(sid)
		var adults: Array = []
		for p in sim.persons:
			if p.alive and int(p.settlement_id) == sid_i and p.life_stage != "child":
				adults.append(p)
		if adults.is_empty():
			continue
		var targets: Dictionary = _job_targets(sim, sid_i, adults.size())
		var counts: Dictionary = {}
		var unassigned: Array = []
		for p in adults:
			if p.profession != "" and Content.POP_JOB_DEFS.has(p.profession):
				counts[p.profession] = int(counts.get(p.profession, 0)) + 1
			else:
				p.profession = ""
				unassigned.append(p)
		if unassigned.is_empty():
			continue
		unassigned.sort_custom(func(a, b): return int(a.id) < int(b.id))
		for jid in Content.POP_JOBS_ORDER:
			var target: int = int(targets.get(String(jid), 0))
			var have: int = int(counts.get(String(jid), 0))
			while have < target and not unassigned.is_empty():
				var best_idx: int = -1
				var best_score: float = -1.0
				for i in range(unassigned.size()):
					var cand = unassigned[i]
					var sc: float = _job_candidate_score(sim, cand, String(jid))
					if sc > best_score + 0.0000001 or (absf(sc - best_score) <= 0.0000001 and (best_idx == -1 or int(cand.id) < int(unassigned[best_idx].id))):
						best_score = sc
						best_idx = i
				if best_idx == -1:
					break
				var chosen = unassigned[best_idx]
				unassigned.remove_at(best_idx)
				var old_job: String = String(chosen.profession)
				chosen.profession = String(jid)
				_clear_work_state(chosen)
				counts[jid] = int(counts.get(jid, 0)) + 1
				have += 1
				if old_job != String(jid):
					_add_history(sim, chosen, "job", "受雇为%s。" % String(Content.pop_job_def(String(jid)).get("name", jid)), {"job_id": String(jid)})


static func assign_job(sim, p, job_id: String) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "P1-Pop 未启用。"}
	if p == null or sim.person_by_id.get(int(p.id)) != p or not p.alive:
		return {"ok": false, "reason": "居民不存在。"}
	if p.life_stage == "child":
		return {"ok": false, "reason": "儿童不能就业。"}
	if job_id != "":
		if not Content.POP_JOB_DEFS.has(job_id):
			return {"ok": false, "reason": "未知岗位：%s" % job_id}
		var jd: Dictionary = Content.pop_job_def(job_id)
		if bool(jd.get("requires_ecology", false)) and not Ecology.is_active(sim):
			return {"ok": false, "reason": "岗位 %s 需要生态启用。" % job_id}
	var old: String = String(p.profession)
	p.profession = job_id
	_clear_work_state(p)
	if old != job_id:
		var text: String = "岗位调整为%s。" % ("待业" if job_id == "" else String(Content.pop_job_def(job_id).get("name", job_id)))
		_add_history(sim, p, "job", text, {"from": old, "to": job_id})
		_add_cause(sim, "job_assigned", "%s %s" % [p.name, text], {"from": old, "to": job_id}, int(p.id), int(p.settlement_id), String(p.race_id))
	return {"ok": true, "reason": "", "job_id": job_id}


# ------------------------------------------------------------
# 新个体 / 房屋钩子
# ------------------------------------------------------------

static func on_person_added(sim, p, opts: Dictionary) -> void:
	if not is_active(sim):
		return
	if bool(opts.get("pop_birth", false)):
		_init_person_fields(sim, p, 0.0, String(opts.get("sex", "female")))
		p.profession = ""
		p.parent_ids.clear()
		for pid in opts.get("parent_ids", []):
			p.parent_ids.append(int(pid))
		var hid: int = int(opts.get("household_id", 0))
		var hh: Dictionary = sim.population_state["households"].get(str(hid), {})
		if not hh.is_empty():
			if not (hh["member_ids"] as Array).has(int(p.id)):
				(hh["member_ids"] as Array).append(int(p.id))
			p.household_id = hid
			if int(hh.get("house_id", -1)) != -1:
				p.home_id = int(hh["house_id"])
				var house: House = sim.house_by_id.get(int(hh["house_id"]))
				if house != null and house.owner_id == -1:
					house.owner_id = int(hh.get("head_id", -1))
		for pid2 in p.parent_ids:
			var par = sim.person_by_id.get(int(pid2))
			if par != null and par.alive and not (par.child_ids as Array).has(int(p.id)):
				(par.child_ids as Array).append(int(p.id))
		return
	_init_person_fields(sim, p, float(opts.get("age_days", -1.0)), String(opts.get("sex", "")))
	_attach_new_person_to_household(sim, p)
	_ensure_jobs(sim)


static func _attach_new_person_to_household(sim, p) -> void:
	if int(p.household_id) != 0 and sim.population_state["households"].has(str(int(p.household_id))):
		return
	var h: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
	if h != null:
		# 已有同房户则加入；否则以自己为户主建户。
		var found_hid: int = 0
		for hidk in sim.population_state["households"].keys():
			var hh0: Dictionary = sim.population_state["households"][hidk]
			if int(hh0.get("house_id", -1)) == int(h.id):
				found_hid = int(hh0["id"])
				break
		if found_hid != 0:
			var hh1: Dictionary = sim.population_state["households"][str(found_hid)]
			(hh1["member_ids"] as Array).append(int(p.id))
			p.household_id = found_hid
			p.home_id = int(h.id)
			if h.owner_id == -1:
				h.owner_id = int(hh1.get("head_id", p.id))
			return
		if h.owner_id == -1 or h.owner_id == int(p.id):
			h.owner_id = int(p.id)
		var hh2: Dictionary = _new_household(sim, p, int(p.settlement_id), int(h.id))
		p.home_id = int(h.id)
		return
	p.home_id = -1
	_new_household(sim, p, int(p.settlement_id), -1)


static func house_allows(sim, p, house) -> bool:
	if not is_active(sim) or p == null or house == null:
		return false
	var hh: Dictionary = _household_of(sim, p)
	if hh.is_empty():
		return false
	if int(hh.get("house_id", -1)) != int(house.id):
		return false
	if not _person_in_household(hh, int(p.id)):
		return false
	return int(house.settlement_id) == int(p.settlement_id)


static func on_house_built(sim, p, house, had_home: bool) -> void:
	if not is_active(sim) or p == null or house == null:
		return
	if had_home:
		house.owner_id = -1
		return
	var hh: Dictionary = _household_of(sim, p)
	if hh.is_empty():
		_attach_new_person_to_household(sim, p)
		hh = _household_of(sim, p)
	if hh.is_empty():
		return
	hh["house_id"] = int(house.id)
	hh["head_id"] = int(p.id)
	house.owner_id = int(p.id)
	for mid in hh["member_ids"]:
		var mp = sim.person_by_id.get(int(mid))
		if mp != null:
			mp.home_id = int(house.id)
			_settle_member_at_house(sim, mp, house)
	_add_history(sim, p, "home", "有了自己的房子（房屋 #%d）。" % int(house.id), {"house_id": int(house.id)})


static func on_house_claimed(sim, p, house) -> void:
	if not is_active(sim) or p == null or house == null:
		return
	var hh: Dictionary = _household_of(sim, p)
	if hh.is_empty():
		_attach_new_person_to_household(sim, p)
		hh = _household_of(sim, p)
	if hh.is_empty():
		return
	hh["house_id"] = int(house.id)
	hh["head_id"] = int(p.id)
	house.owner_id = int(p.id)
	for mid in hh["member_ids"]:
		var mp = sim.person_by_id.get(int(mid))
		if mp != null:
			mp.home_id = int(house.id)
			_settle_member_at_house(sim, mp, house)
	_add_history(sim, p, "home", "搬进了房屋 #%d。" % int(house.id), {"house_id": int(house.id)})


static func on_site_completed(sim, p) -> void:
	# 保留钩子；建筑完工的岗位恢复由 _decide 自然触发。
	pass


# ------------------------------------------------------------
# 死亡：携带物退回、房屋继承、丧偶、孤儿监护、墓碑/生命史（E-R2-6）
# ------------------------------------------------------------

static func _has_other_parent_alive(sim, child, dead_id: int) -> bool:
	for pid in child.parent_ids:
		if int(pid) == dead_id:
			continue
		var par = sim.person_by_id.get(int(pid))
		if par != null and par.alive:
			return true
	return false


static func _find_guardian(sim, child, dead_id: int, hh: Dictionary) -> int:
	# 1) 同户成年成员优先（祖辈/成年兄姐等），孩子不必搬家。
	var head: int = int(hh.get("head_id", -1))
	var headp = sim.person_by_id.get(head)
	if headp != null and headp.alive and headp.life_stage != "child" and int(headp.id) != dead_id and headp.health >= _life("orphan_guardian_min_health", 40.0):
		return int(headp.id)
	for mid in hh.get("member_ids", []):
		var mp = sim.person_by_id.get(int(mid))
		if mp != null and mp.alive and mp.life_stage != "child" and int(mp.id) != dead_id and mp.health >= _life("orphan_guardian_min_health", 40.0):
			return int(mp.id)
	# 2) 同聚落同族合格成人（有房、健康达标）；按 id 稳定选取。
	var best_id: int = -1
	for p in sim.persons:
		if not p.alive or int(p.id) == dead_id or int(p.id) == int(child.id):
			continue
		if int(p.settlement_id) != int(child.settlement_id) or p.race_id != child.race_id:
			continue
		if p.life_stage == "child":
			continue
		if p.health < _life("orphan_guardian_min_health", 40.0):
			continue
		var phh: Dictionary = _household_of(sim, p)
		if phh.is_empty() or not _household_has_house(phh):
			continue
		if best_id == -1 or int(p.id) < best_id:
			best_id = int(p.id)
	return best_id


static func prepare_death(sim, p, cause: String) -> void:
	if not is_active(sim) or p == null:
		return
	var st: Dictionary = sim.population_state
	var c: String = cause if cause != "" else "frailty"
	# E-R2-6：携带物退回本聚落（不改变 Eco 总池；避免被误记为损耗/consumption）。
	var s = sim.settlements.get(int(p.settlement_id))
	if s != null:
		if p.held_wood > 0 or p.held_stone > 0 or p.held_iron > 0:
			s.wood = int(s.wood) + p.held_wood
			s.stone = int(s.stone) + p.held_stone
			s.iron = int(s.iron) + p.held_iron
			_add_stat(sim, "inherited_wood", float(p.held_wood))
			_add_stat(sim, "inherited_stone", float(p.held_stone))
			_add_stat(sim, "inherited_iron", float(p.held_iron))
			p.held_wood = 0
			p.held_stone = 0
			p.held_iron = 0
	# 记录墓碑（person 即将被移除；保留生命史/死因供 Observer 查询）。
	var hh: Dictionary = _household_of(sim, p)
	var hid: int = int(p.household_id)
	var house: House = sim.house_by_id.get(int(hh.get("house_id", -1))) if not hh.is_empty() else null
	if house == null and p.home_id != -1:
		house = sim.house_by_id.get(int(p.home_id))
	var household_members_before: Array = (hh.get("member_ids", []) as Array).duplicate()
	var deceased: Dictionary = {
		"id": int(p.id), "name": p.name, "race_id": p.race_id, "sex": p.sex,
		"settlement_id": int(p.settlement_id), "faction_id": int(p.faction_id),
		"profession": p.profession, "age_days": p.age_days, "life_stage": p.life_stage,
		"death_day": int(sim.day), "death_sim_time": float(sim.sim_time), "cause": c,
		"household_id": hid, "spouse_id": int(p.spouse_id),
		"parent_ids": (p.parent_ids as Array).duplicate(), "child_ids": (p.child_ids as Array).duplicate(),
	}
	# 丧偶。
	var spouse = sim.person_by_id.get(int(p.spouse_id)) if p.spouse_id != -1 else null
	if spouse != null and spouse.alive:
		spouse.spouse_id = -1
		_add_history(sim, spouse, "widowed", "失去了配偶 %s。" % p.name, {"deceased_id": int(p.id)})
	p.spouse_id = -1
	# 从户成员中移除死亡者；决定继承/户主。
	var old_head_id: int = int(hh.get("head_id", -1)) if not hh.is_empty() else -1
	var was_house_owner: bool = house != null and (house.owner_id == int(p.id) or old_head_id == int(p.id))
	if not hh.is_empty():
		(hh["member_ids"] as Array).erase(int(p.id))
	p.household_id = 0
	p.home_id = -1
	var members_left: Array = hh.get("member_ids", []) if not hh.is_empty() else []
	var heir_id: int = -1
	if not hh.is_empty():
		if members_left.is_empty():
			if house != null and house.owner_id == int(p.id):
				house.owner_id = -1
			hh["house_id"] = -1
			st["households"].erase(str(hid))
		elif was_house_owner or old_head_id == int(p.id):
			# 继承序：存活配偶 → 最年长成年成员 → 最年长未成年成员。
			if spouse != null and spouse.alive and members_left.has(int(spouse.id)):
				heir_id = int(spouse.id)
			else:
				var best_adult: int = -1
				var best_age: float = -1.0
				for mid in members_left:
					var mp = sim.person_by_id.get(int(mid))
					if mp == null or not mp.alive or mp.life_stage == "child":
						continue
					if mp.age_days > best_age + 0.000001:
						best_age = mp.age_days
						best_adult = int(mid)
				if best_adult != -1:
					heir_id = best_adult
				else:
					var best_child: int = -1
					var best_cage: float = -1.0
					for mid2 in members_left:
						var mp2 = sim.person_by_id.get(int(mid2))
						if mp2 == null or not mp2.alive:
							continue
						if mp2.age_days > best_cage + 0.000001:
							best_cage = mp2.age_days
							best_child = int(mid2)
					heir_id = best_child
			if heir_id != -1:
				hh["head_id"] = heir_id
				if house != null:
					house.owner_id = heir_id
			else:
				# 无继承人但仍有成员（极端）：重新选第一个成员为户主；无房。
				hh["head_id"] = int(members_left[0])
				if house != null:
					house.owner_id = -1
					hh["house_id"] = -1
			if heir_id != -1 and house != null:
				for mid3 in members_left:
					var mp3 = sim.person_by_id.get(int(mid3))
					if mp3 != null:
						mp3.home_id = int(house.id)
				var heir = sim.person_by_id.get(heir_id)
				if heir != null:
					_add_history(sim, heir, "inherit_home", "继承了房屋 #%d（%s 去世）。" % [int(house.id), p.name], {"house_id": int(house.id), "from_id": int(p.id)})
	# 未成年子女：若失去双亲，指定同族监护人（保留其继承住房；无合格监护人则标记聚落监护）。
	for cid in p.child_ids:
		var child = sim.person_by_id.get(int(cid))
		if child == null or not child.alive or child.life_stage != "child":
			continue
		if _has_other_parent_alive(sim, child, int(p.id)):
			continue
		# 孩子当前所在户（可能仍在原户）。
		var chh: Dictionary = _household_of(sim, child)
		var gid: int = _find_guardian(sim, child, int(p.id), chh)
		child.guardian_id = gid
		if gid != -1:
			_inc_counter(sim, "orphan_guardianships")
			var gp = sim.person_by_id.get(gid)
			_add_history(sim, child, "guardian", "由 %s 担任同族监护人。" % (gp.name if gp != null else "同族成人"), {"guardian_id": gid})
			_add_cause(sim, "guardianship", "%s 成为 %s 的同族监护人（不改变继承住房）。" % [gp.name if gp != null else "同族成人", child.name], {"child_id": int(child.id), "guardian_id": gid}, int(child.id), int(child.settlement_id), String(child.race_id))
		else:
			_add_history(sim, child, "guardian", "暂无合格同族监护人，由聚落监护。", {"guardian_id": -1})
	_add_history(sim, p, "death", "死亡，死因：%s。" % c, {"cause": c})
	_add_cause(sim, "death", "%s 死亡（%s，%d 日）。" % [p.name, c, int(sim.day)], {"cause": c, "age_days": p.age_days, "race_id": p.race_id, "profession": p.profession}, int(p.id), int(p.settlement_id), String(p.race_id))
	_inc_counter(sim, "deaths")
	_inc_counter(sim, "deaths_" + c)
	st["deceased"][str(int(p.id))] = deceased
	# 记录在世亲属的生命史。
	for cid2 in p.child_ids:
		if sim.person_by_id.has(int(cid2)):
			_add_history(sim, int(cid2), "parent_death", "失去了亲代 %s。" % p.name, {"deceased_id": int(p.id)})
	# 若死者是某未成年人的监护人：改派同族合格监护人；已成年者清空 guardian_id（避免悬空/跨族引用）。
	for q in sim.persons:
		if not q.alive or int(q.guardian_id) != int(p.id):
			continue
		if q.life_stage == "child":
			var qhh2: Dictionary = _household_of(sim, q)
			var new_gid: int = _find_guardian(sim, q, int(p.id), qhh2)
			q.guardian_id = new_gid
			if new_gid != -1:
				_inc_counter(sim, "orphan_guardianships")
				var ngp = sim.person_by_id.get(new_gid)
				_add_history(sim, q, "guardian", "原监护人 %s 去世，改由 %s 监护。" % [p.name, ngp.name if ngp != null else "同族成人"], {"guardian_id": new_gid})
				_add_cause(sim, "guardianship", "%s 改由 %s 担任同族监护人。" % [q.name, ngp.name if ngp != null else "同族成人"], {"child_id": int(q.id), "guardian_id": new_gid}, int(q.id), int(q.settlement_id), String(q.race_id))
			else:
				_add_history(sim, q, "guardian", "原监护人 %s 去世，暂由聚落监护。" % p.name, {"guardian_id": -1})
		else:
			q.guardian_id = -1


# ------------------------------------------------------------
# 搬迁：人/户/房归属一致（F1 known limitation 的 P1 处理）
# ------------------------------------------------------------

static func _empty_house_in(sim, sid: int, near: Vector2i) -> House:
	var best: House = null
	var best_dist: int = 0x7fffffff
	for h in sim.houses:
		if h.owner_id != -1 or int(h.settlement_id) != sid:
			continue
		var d: int = absi(h.hx - near.x) + absi(h.hy - near.y)
		if d < best_dist or (d == best_dist and (best == null or int(h.id) < int(best.id))):
			best = h
			best_dist = d
	return best


static func migrate_household(sim, household_id: int, settlement_id: int) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "P1-Pop 未启用。"}
	return _migrate_household_impl(sim, household_id, settlement_id, false)


static func _migrate_household_impl(sim, household_id: int, settlement_id: int, keep_house: bool) -> Dictionary:
	var st: Dictionary = sim.population_state
	var hh: Dictionary = st["households"].get(str(household_id), {})
	if hh.is_empty():
		return {"ok": false, "reason": "户不存在：%d" % household_id}
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "目标聚落不存在：%d" % settlement_id}
	var old_sid: int = int(hh.get("settlement_id", -1))
	if old_sid == settlement_id:
		return {"ok": true, "reason": "", "household_id": household_id, "moved": 0}
	var members: Array = []
	for pid in hh.get("member_ids", []):
		var mp = sim.person_by_id.get(int(pid))
		if mp != null and mp.alive:
			members.append(mp)
	if members.is_empty():
		return {"ok": false, "reason": "户内没有存活成员。"}
	var head = sim.person_by_id.get(int(hh.get("head_id", -1)))
	if head == null or not head.alive:
		head = members[0]
	var old_house: House = sim.house_by_id.get(int(hh.get("house_id", -1))) if int(hh.get("house_id", -1)) != -1 else null
	var new_house: House = null
	if keep_house and old_house != null:
		new_house = old_house
	else:
		var near: Vector2i = Vector2i(old_house.hx, old_house.hy) if old_house != null else sim.person_tile(head)
		new_house = _empty_house_in(sim, settlement_id, near)
		if new_house == null:
			# 目标聚落无空房：整户搬迁原子失败，不释放旧房/不改归属。
			return {"ok": false, "reason": "目标聚落 %d 没有空房，无法整户搬迁。" % settlement_id}
	# 目标空房已确认，再释放旧房（留在原聚落空屋池）。
	if not keep_house and old_house != null:
		old_house.owner_id = -1
		hh["house_id"] = -1
		for mp2 in members:
			mp2.home_id = -1
	for mp3 in members:
		FactionModule.assign_person(sim, mp3, settlement_id)
		_clear_work_state(mp3)
	hh["settlement_id"] = settlement_id
	if new_house != null:
		new_house.owner_id = int(head.id)
		FactionModule.assign_house(sim, new_house, settlement_id)
		hh["house_id"] = int(new_house.id)
		hh["head_id"] = int(head.id)
		for mp4 in members:
			mp4.home_id = int(new_house.id)
			_settle_member_at_house(sim, mp4, new_house)
		for site in sim.sites:
			if int(site.owner_id) == int(head.id):
				FactionModule.assign_site(sim, site, settlement_id)
	else:
		hh["house_id"] = -1
		for mp5 in members:
			mp5.home_id = -1
	_inc_counter(sim, "migrations")
	var txt: String = "迁往聚落 %d（%d 人）。" % [settlement_id, members.size()]
	for mp6 in members:
		_add_history(sim, mp6, "migration", txt, {"from": old_sid, "to": settlement_id, "household_id": household_id})
	_add_cause(sim, "migration", txt, {"household_id": household_id, "from": old_sid, "to": settlement_id, "members": members.size()}, int(head.id), settlement_id, String(head.race_id))
	sim.rebuild_affiliation_indexes()
	return {"ok": true, "reason": "", "household_id": household_id, "moved": members.size(), "house_id": int(new_house.id) if new_house != null else -1}


static func migrate_person(sim, p, settlement_id: int) -> Dictionary:
	if not is_active(sim):
		return {"ok": false, "reason": "P1-Pop 未启用。"}
	if p == null or sim.person_by_id.get(int(p.id)) != p or not p.alive:
		return {"ok": false, "reason": "居民不存在。"}
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "目标聚落不存在：%d" % settlement_id}
	if int(p.household_id) == 0:
		return {"ok": false, "reason": "居民不属于任何户。"}
	return _migrate_household_impl(sim, int(p.household_id), settlement_id, false)


static func assign_person_to_settlement(sim, p, settlement_id: int) -> Dictionary:
	if p == null or sim.person_by_id.get(int(p.id)) != p:
		return {"ok": false, "reason": "居民不存在。"}
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "聚落不存在：%d" % settlement_id}
	if int(p.settlement_id) == settlement_id:
		return {"ok": true, "reason": ""}
	# Pop 启用：整户搬迁（不允许人在 A、家在 B）；返回 {ok, moved_household?}。
	return migrate_person(sim, p, settlement_id)


static func assign_house_to_settlement(sim, h, settlement_id: int) -> Dictionary:
	if h == null or not sim.house_by_id.has(int(h.id)):
		return {"ok": false, "reason": "房屋不存在。"}
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "聚落不存在：%d" % settlement_id}
	var st: Dictionary = sim.population_state
	var owning_hid: int = 0
	for hid in st["households"].keys():
		var hh: Dictionary = st["households"][hid]
		if int(hh.get("house_id", -1)) == int(h.id):
			owning_hid = int(hid)
			break
	if owning_hid != 0:
		var r: Dictionary = _migrate_household_impl(sim, owning_hid, settlement_id, true)
		if bool(r.get("ok", false)):
			FactionModule.assign_house(sim, h, settlement_id)
		return r
	return FactionModule.assign_house(sim, h, settlement_id)


static func set_person_race(sim, p, race_id: String) -> Dictionary:
	if p == null or sim.person_by_id.get(int(p.id)) != p:
		return {"ok": false, "reason": "居民不存在。"}
	if not Content.has_race(race_id):
		return {"ok": false, "reason": "未知种族：%s" % race_id}
	if String(p.race_id) == race_id:
		return {"ok": true, "reason": ""}
	if p.spouse_id != -1 or not (p.child_ids as Array).is_empty():
		return {"ok": false, "reason": "已成家/有子女者不能改族（防止跨族家庭/混血）。"}
	var hh: Dictionary = _household_of(sim, p)
	if not hh.is_empty() and (hh.get("member_ids", []) as Array).size() > 1:
		return {"ok": false, "reason": "与家人同户者不能单独改族；请先独立成户。"}
	return FactionModule.set_person_race(sim, p, race_id)


# ------------------------------------------------------------
# D1：进食（Pop 餐食 / Eco 动物食物；不足回退 v1 浆果）
# ------------------------------------------------------------

static func _home_door(sim, p) -> Vector2i:
	var house: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
	if house == null:
		return Vector2i(-1, -1)
	return Vector2i(house.hx + 1, house.hy + 3)


static func try_start_meal(sim, p) -> bool:
	if not is_active(sim) or p == null or not p.alive:
		return false
	if p.hunger < Cfg.HUNGER_SEEK:
		return false
	var house: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
	if house == null:
		return false
	var source: String = ""
	if _item_count(sim, int(p.settlement_id), "meal") > 0:
		source = "meal"
	elif _item_count(sim, int(p.settlement_id), "berries") > 0:
		source = "berries"
	elif Ecology.is_active(sim) and sim.ecology_food_stock(int(p.settlement_id)) >= 1.0:
		source = "eco"
	if source == "":
		return false
	var target: Vector2i = Vector2i(house.hx + 1, house.hy + 3)
	# 只在家附近才为餐食/动物食物回家：木工在远处林带时先就近吃浆果，
	# 避免长途回家却发现食物已被吃光（反复空跑→饥饿/夜间无眠/精力耗尽）。
	var here0: Vector2i = sim.person_tile(p)
	if absi(here0.x - target.x) + absi(here0.y - target.y) > int(_need("meal_search_radius_tiles", 6.0)):
		return false
	var path: Array[Vector2i] = []
	if sim.person_tile(p) != target:
		var here: Vector2i = sim.person_tile(p)
		var res: Dictionary = Paths._bfs(sim, here.x, here.y, 0, target.x, target.y)
		if res.is_empty():
			return false
		path = Paths._copy_path(sim, res["path"])
	p.inside = false
	p.state = "popEat"
	p.eat_source = source
	p.food_target = target
	p.path = path
	p.target_house_id = -1
	p.walk_phase = 0.0
	return true


static func update_meal(sim, p, dt: float) -> void:
	if not is_active(sim) or not p.alive:
		return
	if p.eat_source == "":
		Population.reset_to_idle(sim, p, 0.05)
		return
	var target: Vector2i = p.food_target
	if target.x < 0:
		p.eat_source = ""
		Population.reset_to_idle(sim, p, 0.05)
		return
	var here: Vector2i = sim.person_tile(p)
	if here != target:
		var r: String = Paths.advance_path(sim, p, dt)
		if r == "blocked":
			p.eat_source = ""
			Population.reset_to_idle(sim, p, 0.05)
			return
		if r != "arrived":
			return
		if sim.person_tile(p) != target:
			return
	# 到达住址门廊后进食。
	var sid: int = int(p.settlement_id)
	var ate: bool = false
	if p.eat_source == "meal":
		if _sub_item(sim, sid, "meal", 1):
			p.hunger = maxf(0.0, p.hunger - _need("meal_relief", 55.0))
			_inc_counter(sim, "meals_consumed")
			_add_stat(sim, "meals_consumed", 1.0)
			ate = true
	elif p.eat_source == "berries":
		if _sub_item(sim, sid, "berries", 1):
			p.hunger = maxf(0.0, p.hunger - _need("berry_stock_relief", 42.0))
			_inc_counter(sim, "berry_stock_consumed")
			_add_stat(sim, "berry_stock_eaten", 1.0)
			ate = true
	elif p.eat_source == "eco":
		if Ecology.is_active(sim):
			var cr: Dictionary = sim.ecology_consume_food(sid, 1.0)
			var got: float = float(cr.get("consumed", 0.0))
			if got > 0.0:
				p.hunger = maxf(0.0, p.hunger - _need("eco_food_relief", 36.0) * got)
				_add_stat(sim, "animal_food_eaten", got)
				ate = true
	if not ate:
		p.eat_source = ""
		Population.reset_to_idle(sim, p, 0.1)
		return
	p.eat_source = ""
	p.food_target = Vector2i(-1, -1)
	Population.reset_to_idle(sim, p, 0.05)


# ------------------------------------------------------------
# D3：岗位工作状态机（5Hz dt；`popWork`）
# ------------------------------------------------------------

static func _block_work(sim, p, reason: String) -> void:
	p.state = "popWork"
	p.path.clear()
	if p.work_blocked != reason:
		_add_stat(sim, "work_blocked_events", 1.0)
		_add_cause(sim, "work_blocked", "%s 停工（%s）：%s" % [p.name, String(Content.pop_job_def(String(p.profession)).get("name", p.profession)), reason],
			{"job_id": p.profession, "reason": reason}, int(p.id), int(p.settlement_id), String(p.race_id))
		_add_history(sim, p, "work_blocked", "停工待料：%s" % reason, {"job_id": p.profession})
		p.work_blocked = reason
	p.work_phase = "blocked"
	p.work_timer = _work_cfg("work_retry_seconds", 2.0)


static func _begin_warm(sim, p, house: House) -> void:
	var target: Vector2i = Vector2i(house.hx + 1, house.hy + 3)
	p.state = "popWork"
	p.work_target = target
	p.work_blocked = ""
	p.work_phase = "warm"
	p.work_timer = 6.0
	var here: Vector2i = sim.person_tile(p)
	if here == target:
		p.path.clear()
		return
	var res: Dictionary = Paths._bfs(sim, here.x, here.y, 0, target.x, target.y)
	if res.is_empty():
		_block_work(sim, p, "无法回到住址取暖")
		return
	p.path = Paths._copy_path(sim, res["path"])
	if p.path.is_empty():
		p.work_phase = "warm"
	else:
		p.work_phase = "warm"


static func _start_woodcut(sim, p, house: House) -> bool:
	p.work_blocked = ""
	var carry_goal: int = maxi(1, int(_work_cfg("carry_wood", 2.0)))
	var cap: int = Economy.personal_cap(sim)
	if p.held_wood >= mini(carry_goal, cap):
		_begin_haul(sim, p, house)
		return true
	var res: Dictionary = Paths._find_wood_path_for(sim, p)
	if res.is_empty():
		_block_work(sim, p, "附近没有可采伐的树木")
		return true
	var tx: int = int(res["x"])
	var ty: int = int(res["y"])
	p.state = "popWork"
	p.work_target = Vector2i(tx, ty)
	var new_path: Array = Paths._copy_path(sim, res["path"])
	if new_path.is_empty():
		p.state = "popWork"
		p.work_phase = "cut"
		p.path.clear()
		p.work_timer = _job_duration(sim, p, Content.pop_job_def(String(p.profession)))
	else:
		p.state = "popWork"
		p.work_phase = "commute"
		p.path = new_path
	p.work_blocked = ""
	return true


## 采集者的可采集区域：优先势力领土；默认势力（无领土列表）用本聚落成员所在区域。
static func _forage_regions(sim, p) -> Dictionary:
	var allowed: Dictionary = {}
	var f = sim.factions.get(int(p.faction_id))
	if f != null and not (f.region_ids as Array).is_empty():
		for r in f.region_ids:
			allowed[int(r)] = true
	else:
		var rbs: Dictionary = sim._pop_runtime.get("regions_by_sid", {}).get(int(p.settlement_id), {})
		for r2 in rbs.keys():
			allowed[int(r2)] = true
	if allowed.is_empty():
		for r3 in range(sim.regions.size()):
			allowed[r3] = true
	return allowed


## D3 采集：到本势力区域的浆果丛采集并存入聚落浆果库（原型简化：采集后直接记入库存；
## 木材已有完整搬运链）。浆果库上限见 needs.berry_storage_cap。
static func _start_forage(sim, p, house: House) -> bool:
	p.work_blocked = ""
	var sid: int = int(p.settlement_id)
	if _item_count(sim, sid, "berries") >= int(_need("berry_storage_cap", 2400.0)):
		_block_work(sim, p, "浆果库已满")
		return true
	var here: Vector2i = sim.person_tile(p)
	var res: Dictionary = Paths._search(sim, here.x, here.y, 1, -1, -1, _forage_regions(sim, p))
	if res.is_empty():
		_block_work(sim, p, "本势力区域没有可采集的浆果")
		return true
	var tx: int = int(res["x"])
	var ty: int = int(res["y"])
	p.state = "popWork"
	p.work_target = Vector2i(tx, ty)
	p.path = Paths._copy_path(sim, res["path"])
	if p.path.is_empty():
		p.work_phase = "forage"
		p.work_timer = _job_duration(sim, p, Content.pop_job_def(String(p.profession)))
	else:
		p.work_phase = "commute"
	p.work_blocked = ""
	return true


static func _begin_haul(sim, p, house: House) -> void:
	var target: Vector2i = Vector2i(house.hx + 1, house.hy + 3)
	p.state = "popWork"
	p.work_target = target
	p.work_phase = "haul"
	p.work_timer = 0.0
	p.work_blocked = ""
	var here: Vector2i = sim.person_tile(p)
	if here == target:
		p.path.clear()
		return
	var res: Dictionary = Paths._bfs(sim, here.x, here.y, 0, target.x, target.y)
	if res.is_empty():
		_block_work(sim, p, "无法把木材搬回住址")
		return
	p.path = Paths._copy_path(sim, res["path"])
	if p.path.is_empty():
		p.work_phase = "haul"


static func try_start_work(sim, p) -> bool:
	if not is_active(sim) or p == null or not p.alive:
		return false
	if p.site_id != -1:
		return false
	var jid: String = String(p.profession)
	if jid == "" or not Content.POP_JOB_DEFS.has(jid):
		return false
	if p.life_stage == "child":
		return false
	var jdef: Dictionary = Content.pop_job_def(jid)
	if p.health < _work_cfg("health_min", 20.0):
		_block_work(sim, p, "健康不足，无法工作")
		return true
	var house: House = sim._get_owned_house(p)
	if house == null:
		return false
	# 体温过低：先回家取暖（需求阈值驱动行为）。
	if p.body_temp < _need("warmup_temp_threshold", 35.65):
		_begin_warm(sim, p, house)
		return true
	var action: String = String(jdef.get("action", ""))
	if action == "woodcut":
		return _start_woodcut(sim, p, house)
	if action == "forage":
		return _start_forage(sim, p, house)
	if action == "eco":
		var pick: Dictionary = _pick_eco_option(sim, p, String(jdef.get("eco_work", "")))
		if pick.is_empty():
			_block_work(sim, p, "暂无可用渔猎/养殖工作")
			return true
	if action == "recipe":
		var miss: String = _recipe_missing_reason(sim, int(p.settlement_id), String(jdef.get("recipe", "")))
		if miss != "":
			_block_work(sim, p, miss)
			return true
	var target: Vector2i = Vector2i(house.hx + 1, house.hy + 3)
	p.state = "popWork"
	p.work_target = target
	p.work_blocked = ""
	p.work_timer = _job_duration(sim, p, jdef)
	if sim.person_tile(p) == target:
		p.work_phase = "work"
		p.path.clear()
	else:
		var here: Vector2i = sim.person_tile(p)
		var res: Dictionary = Paths._bfs(sim, here.x, here.y, 0, target.x, target.y)
		if res.is_empty():
			_block_work(sim, p, "无法到达工作地点")
			return true
		p.work_phase = "commute"
		p.path = Paths._copy_path(sim, res["path"])
		if p.path.is_empty():
			p.work_phase = "work"
	return true


static func update_work(sim, p, dt: float) -> void:
	if not is_active(sim) or not p.alive:
		return
	if p.work_phase == "":
		Population.reset_to_idle(sim, p, 0.05)
		return
	if TimeModule.is_night(sim.tod):
		Population.reset_to_idle(sim, p, 0.02)
		return
	var jdef: Dictionary = Content.pop_job_def(String(p.profession))
	if jdef.is_empty() or p.life_stage == "child":
		Population.reset_to_idle(sim, p, 0.05)
		return
	if p.health < _work_cfg("health_min", 20.0):
		_block_work(sim, p, "健康不足，无法工作")
		return
	match p.work_phase:
		"blocked":
			p.work_timer -= dt
			if p.work_timer <= 0.0:
				p.state = "idle"
				p.work_phase = ""
				p.work_timer = 0.0
				p.idle_timer = 0.05
		"warm":
			var door: Vector2i = _home_door(sim, p)
			if door.x < 0 or p.work_target != door:
				Population.reset_to_idle(sim, p, 0.05)
				return
			if sim.person_tile(p) != door:
				var rw: String = Paths.advance_path(sim, p, dt)
				if rw == "blocked":
					Population.reset_to_idle(sim, p, 0.05)
				return
			p.work_timer -= dt
			if p.work_timer <= 0.0 or p.body_temp >= _need("body_temp_normal", 36.5) - 0.05:
				Population.reset_to_idle(sim, p, 0.05)
		"commute":
			var r: String = Paths.advance_path(sim, p, dt)
			if r == "blocked":
				Population.reset_to_idle(sim, p, 0.04)
				return
			if r != "arrived":
				return
			if sim.person_tile(p) != p.work_target:
				Population.reset_to_idle(sim, p, 0.04)
				return
			if String(jdef.get("action", "")) == "woodcut":
				var t: Tile = sim.world[p.work_target.y][p.work_target.x]
				if t.terrain == "forest" and t.wood_left > 0:
					p.work_phase = "cut"
					p.work_timer = _job_duration(sim, p, jdef)
				else:
					Population.reset_to_idle(sim, p, 0.03)
			elif String(jdef.get("action", "")) == "forage":
				var tf: Tile = sim.world[p.work_target.y][p.work_target.x] if sim._in_bounds(p.work_target.x, p.work_target.y) else null
				if tf != null and tf.berries > 0:
					p.work_phase = "forage"
					p.work_timer = _job_duration(sim, p, jdef)
				else:
					Population.reset_to_idle(sim, p, 0.03)
			else:
				var home: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
				if home == null or p.work_target != Vector2i(home.hx + 1, home.hy + 3):
					Population.reset_to_idle(sim, p, 0.04)
					return
				p.work_phase = "work"
				p.work_timer = _job_duration(sim, p, jdef)
		"cut":
			var t2: Tile = sim.world[p.work_target.y][p.work_target.x] if sim._in_bounds(p.work_target.x, p.work_target.y) else null
			if t2 == null or t2.terrain != "forest" or t2.wood_left <= 0 or sim.person_tile(p) != p.work_target:
				if p.held_wood > 0:
					var hcw: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
					if hcw != null:
						_begin_haul(sim, p, hcw)
					else:
						Population.reset_to_idle(sim, p, 0.04)
				else:
					Population.reset_to_idle(sim, p, 0.04)
				return
			p.work_timer -= dt
			if p.work_timer > 0.0:
				return
			t2.wood_left -= 1
			p.held_wood = mini(Economy.personal_cap(sim), p.held_wood + 1)
			_add_stat(sim, "wood_gathered", 1.0)
			_gain_skill(sim, p, String(jdef.get("skill", "gathering")), 0.5)
			p.work_blocked = ""
			var carry_goal: int = maxi(1, int(_work_cfg("carry_wood", 2.0)))
			if p.held_wood >= mini(carry_goal, Economy.personal_cap(sim)) or t2.wood_left <= 0:
				var hc: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
				if hc != null:
					_begin_haul(sim, p, hc)
				else:
					Population.reset_to_idle(sim, p, 0.04)
			else:
				p.work_timer = _job_duration(sim, p, jdef)
		"forage":
			var tf2: Tile = sim.world[p.work_target.y][p.work_target.x] if sim._in_bounds(p.work_target.x, p.work_target.y) else null
			if tf2 == null or tf2.berries <= 0 or sim.person_tile(p) != p.work_target:
				Population.reset_to_idle(sim, p, 0.04)
				return
			p.work_timer -= dt
			if p.work_timer > 0.0:
				return
			var sidf: int = int(p.settlement_id)
			var cap_f: int = int(_need("berry_storage_cap", 2400.0))
			var take: int = mini(int(_work_cfg("forage_yield", 1.0)), tf2.berries)
			take = mini(take, maxi(0, cap_f - _item_count(sim, sidf, "berries")))
			if take <= 0:
				_block_work(sim, p, "浆果库已满")
				return
			tf2.berries -= take
			sim.total_berries = maxi(0, sim.total_berries - take)
			_add_item(sim, sidf, "berries", take)
			_add_stat(sim, "berries_foraged", float(take))
			_inc_counter(sim, "berries_foraged", take)
			_gain_skill(sim, p, String(jdef.get("skill", "gathering")), 0.5)
			p.work_blocked = ""
			Population.reset_to_idle(sim, p, 0.05)
		"haul":
			if p.path.size() > 0:
				var rh: String = Paths.advance_path(sim, p, dt)
				if rh == "blocked":
					Population.reset_to_idle(sim, p, 0.04)
				return
			if sim.person_tile(p) != p.work_target:
				Population.reset_to_idle(sim, p, 0.04)
				return
			var s = sim.settlements.get(int(p.settlement_id))
			if s == null:
				Population.reset_to_idle(sim, p, 0.04)
				return
			var room: int = maxi(0, _raw_wood_cap(sim, int(p.settlement_id)) - int(s.wood))
			var moved: int = mini(p.held_wood, room)
			if moved <= 0:
				_block_work(sim, p, "聚落原料仓已满（木材无处堆放）")
				return
			p.held_wood -= moved
			s.wood = int(s.wood) + moved
			_add_stat(sim, "wood_delivered", float(moved))
			p.work_blocked = ""
			if p.held_wood > 0:
				_block_work(sim, p, "聚落原料仓已满（木材无处堆放）")
				return
			p.state = "idle"
			p.work_phase = ""
			p.work_timer = 0.0
			p.idle_timer = 0.05
			p.path.clear()
		"work":
			p.work_timer -= dt
			if p.work_timer > 0.0:
				return
			var ok: bool = _finish_home_batch(sim, p, jdef)
			if ok:
				p.work_blocked = ""
				_add_stat(sim, "work_batches", 1.0)
				_gain_skill(sim, p, String(jdef.get("skill", "crafting")), 1.0)
				p.work_timer = _job_duration(sim, p, jdef)
			# 失败时 _finish_home_batch 已设置 blocked/原因。
		_:
			Population.reset_to_idle(sim, p, 0.05)


static func _finish_home_batch(sim, p, jdef: Dictionary) -> bool:
	var sid: int = int(p.settlement_id)
	var action: String = String(jdef.get("action", ""))
	if action == "recipe":
		var rid: String = String(jdef.get("recipe", ""))
		var rdef: Dictionary = Content.pop_recipe_def(rid)
		if rdef.is_empty():
			_block_work(sim, p, "未知配方")
			return false
		var miss: String = _recipe_missing_reason(sim, sid, rid)
		if miss != "":
			_block_work(sim, p, miss)
			return false
		if not _consume_inputs(sim, sid, rdef.get("inputs", {})):
			_block_work(sim, p, "原料不足（并发扣料失败）")
			return false
		for out_id in (rdef.get("outputs", {}) as Dictionary).keys():
			var q: int = int(rdef["outputs"][out_id])
			_add_item(sim, sid, String(out_id), q)
			match String(out_id):
				"plank":
					_add_stat(sim, "planks_made", float(q))
				"tool":
					_add_stat(sim, "tools_made", float(q))
				"meal":
					_add_stat(sim, "meals_made", float(q))
		return true
	if action == "research":
		var faction = sim.factions.get(int(p.faction_id))
		if faction != null:
			var rd: Dictionary = Content.race_def(p.race_id)
			var rskills: Dictionary = rd.get("skills", {})
			var tech_aff: Dictionary = rd.get("tech_affinity", {})
			var focus: String = String(faction.current_research)
			if focus == "":
				focus = "gathering"
			var aff: float = float(tech_aff.get(focus, 1.0))
			var rs: float = float(rskills.get("research", 1.0))
			var lvl: float = float(p.skills.get("research", 1.0))
			var gain: float = float(jdef.get("research_per_batch", 0.12)) * aff * (0.7 + 0.3 * rs) * (0.8 + 0.08 * (lvl - 1.0))
			faction.knowledge = float(faction.knowledge) + gain
			_add_stat(sim, "research_done", gain)
		return true
	if action == "eco":
		var wt: String = String(jdef.get("eco_work", ""))
		var pick: Dictionary = _pick_eco_option(sim, p, wt)
		if pick.is_empty():
			_block_work(sim, p, "暂无可用%s工作" % wt)
			return false
		var opt: Dictionary = pick["option"]
		var res: Dictionary = sim.ecology_work(sid, wt, int(opt.get("region_id", -1)), 1.0)
		if not bool(res.get("ok", false)):
			_block_work(sim, p, String(res.get("reason", "生态工作失败")))
			return false
		_add_stat(sim, "eco_work_" + wt, 1.0)
		_add_stat(sim, "eco_yield_" + wt, float(res.get("yield", 0.0)))
		return true
	_block_work(sim, p, "岗位动作未实现")
	return false


static func _resource_label(item_id: String) -> String:
	match item_id:
		"wood":
			return "木材"
		"stone":
			return "石料"
		"iron":
			return "铁矿"
		"animal_food":
			return "动物食物"
	var idef: Dictionary = Content.pop_item_def(item_id)
	return String(idef.get("name", item_id))


static func _resource_available(sim, sid: int, item_id: String) -> int:
	match item_id:
		"wood", "stone", "iron":
			var s = sim.settlements.get(sid)
			if s == null:
				return 0
			return int(s.wood) if item_id == "wood" else (int(s.stone) if item_id == "stone" else int(s.iron))
		"animal_food":
			if not Ecology.is_active(sim):
				return 0
			return int(floor(sim.ecology_food_stock(sid)))
	return _item_count(sim, sid, item_id)


static func _recipe_missing_reason(sim, sid: int, recipe_id: String) -> String:
	var rdef: Dictionary = Content.pop_recipe_def(recipe_id)
	if rdef.is_empty():
		return "未知配方：%s" % recipe_id
	var inputs: Dictionary = rdef.get("inputs", {})
	for item_id in inputs.keys():
		var need: int = int(inputs[item_id])
		var have: int = _resource_available(sim, sid, String(item_id))
		if have < need:
			return "缺%s（需 %d，有 %d）" % [_resource_label(String(item_id)), need, have]
	return ""


static func _consume_inputs(sim, sid: int, inputs: Dictionary) -> bool:
	# 先校验全部原料，再实际扣除；单线程调用，避免半扣状态。
	for item_id in inputs.keys():
		if _resource_available(sim, sid, String(item_id)) < int(inputs[item_id]):
			return false
	var s = sim.settlements.get(sid)
	for item_id2 in inputs.keys():
		var q: int = int(inputs[item_id2])
		match String(item_id2):
			"wood", "stone", "iron":
				if s == null:
					return false
				if item_id2 == "wood":
					s.wood = maxi(0, int(s.wood) - q)
				elif item_id2 == "stone":
					s.stone = maxi(0, int(s.stone) - q)
				else:
					s.iron = maxi(0, int(s.iron) - q)
			"animal_food":
				var cr: Dictionary = sim.ecology_consume_food(sid, float(q))
				if float(cr.get("consumed", 0.0)) + 0.000001 < float(q):
					return false
			_:
				if not _sub_item(sim, sid, String(item_id2), q):
					return false
	return true


static func _pick_eco_option(sim, p, work_type: String) -> Dictionary:
	if not Ecology.is_active(sim):
		return {}
	var sid: int = int(p.settlement_id)
	var opts: Variant = sim._pop_runtime.get("options", {}).get(str(sid), null)
	if not (opts is Array):
		opts = sim.ecology_work_options(sid)
	var preferred: int = sim.person_region(p)
	for o in (opts as Array):
		if String(o.get("work_type", "")) == work_type and bool(o.get("feasible", false)) and int(o.get("region_id", -1)) == preferred:
			return {"option": o}
	for o2 in (opts as Array):
		if String(o2.get("work_type", "")) == work_type and bool(o2.get("feasible", false)):
			return {"option": o2}
	return {}


static func _gain_skill(sim, p, skill_name: String, scale: float) -> void:
	var rd: Dictionary = Content.race_def(p.race_id)
	var dext: float = float((rd.get("physiology", {}) as Dictionary).get("dexterity", 1.0))
	var gain: float = _work_cfg("skill_gain_per_batch", 0.02) * scale * (0.7 + 0.6 * dext)
	var cur: float = float(p.skills.get(skill_name, 1.0))
	p.skills[skill_name] = minf(_work_cfg("skill_max", 5.0), cur + gain)


# ------------------------------------------------------------
# 只读门面实现（Observer H3 / 测试）
# ------------------------------------------------------------

static func _resolve_person(sim, p_or_id):
	if p_or_id is Object:
		return p_or_id
	var pid: int = int(p_or_id)
	return sim.person_by_id.get(pid)


static func work_status(sim, p) -> Dictionary:
	if p == null:
		return {}
	var jid: String = String(p.profession)
	var jdef: Dictionary = Content.pop_job_def(jid)
	var home: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
	var out: Dictionary = {
		"job_id": jid, "job_name": String(jdef.get("name", "待业")),
		"action": String(jdef.get("action", "")), "workplace": String(jdef.get("workplace", "")),
		"workplace_tile": [p.work_target.x, p.work_target.y] if p.work_target.x >= 0 else [],
		"home_id": p.home_id, "home_door": [home.hx + 1, home.hy + 3] if home != null else [],
		"phase": p.work_phase, "timer": p.work_timer, "blocked_reason": p.work_blocked,
		"efficiency": work_speed(sim, p, jid) if jid != "" else 0.0,
		"tool_bonus": _tool_bonus(sim, int(p.settlement_id)),
		"skill": p.skills.get(String(jdef.get("skill", "")), 1.0) if not jdef.is_empty() else 1.0,
	}
	if p.state == "popEat":
		out["phase"] = "meal"
		out["eating_source"] = p.eat_source
	return out


static func person_info(sim, p_or_id) -> Dictionary:
	if not is_active(sim):
		return {}
	var p = _resolve_person(sim, p_or_id)
	var st: Dictionary = sim.population_state
	if p == null:
		var pid: int = int(p_or_id) if (p_or_id is int or p_or_id is float) else -1
		var dec: Dictionary = st.get("deceased", {}).get(str(pid), {})
		if dec.is_empty():
			return {}
		return {
			"id": pid, "name": dec.get("name", ""), "alive": false,
			"race_id": dec.get("race_id", ""), "race_name": Content.race_name(String(dec.get("race_id", ""))),
			"sex": dec.get("sex", ""), "settlement_id": dec.get("settlement_id", -1), "faction_id": dec.get("faction_id", -1),
			"profession": dec.get("profession", ""), "age_days": dec.get("age_days", 0.0), "life_stage": dec.get("life_stage", ""),
			"death_day": dec.get("death_day", 0), "death_cause": dec.get("cause", ""), "death_sim_time": dec.get("death_sim_time", 0.0),
			"household_id": dec.get("household_id", 0), "spouse_id": dec.get("spouse_id", -1),
			"parent_ids": (dec.get("parent_ids", []) as Array).duplicate(), "child_ids": (dec.get("child_ids", []) as Array).duplicate(),
			"history": person_history(sim, pid, 20),
		}
	var hh: Dictionary = _household_of(sim, p)
	var spouse = sim.person_by_id.get(int(p.spouse_id)) if p.spouse_id != -1 else null
	var out: Dictionary = {
		"id": int(p.id), "name": p.name, "alive": true, "race_id": p.race_id, "race_name": Content.race_name(p.race_id),
		"sex": p.sex, "settlement_id": int(p.settlement_id), "faction_id": int(p.faction_id),
		"age_days": p.age_days, "life_stage": p.life_stage, "profession": p.profession,
		"job_name": String(Content.pop_job_def(String(p.profession)).get("name", "待业")),
		"health": p.health, "hunger": p.hunger, "energy": p.energy, "body_temp": p.body_temp,
		"sheltered": _is_sheltered(sim, p), "illness_days": p.illness_days, "injury_days": p.injury_days, "health_cause": p.health_cause,
		"household_id": int(p.household_id), "home_id": int(p.home_id), "spouse_id": int(p.spouse_id),
		"spouse_name": spouse.name if spouse != null else "",
		"parent_ids": (p.parent_ids as Array).duplicate(), "child_ids": (p.child_ids as Array).duplicate(),
		"guardian_id": int(p.guardian_id),
		"skills": p.skills.duplicate(true), "work": work_status(sim, p),
		"household": hh.duplicate(true) if not hh.is_empty() else {},
		"race_effects": {
			"food_need": float((Content.race_def(p.race_id).get("physiology", {}) as Dictionary).get("food_need", 1.0)),
			"energy_need": float((Content.race_def(p.race_id).get("physiology", {}) as Dictionary).get("energy_need", 1.0)),
			"lifespan_days": float((Content.race_def(p.race_id).get("physiology", {}) as Dictionary).get("lifespan_days", 80.0)),
			"reproduction_rate": float((Content.race_def(p.race_id).get("physiology", {}) as Dictionary).get("reproduction_rate", 1.0)),
			"terrain_mult_now": _terrain_mult(sim, p), "habitat_mult": _habitat_mult(sim, p), "pollution_mult": _pollution_mult(sim, p),
		},
		"history": person_history(sim, int(p.id), 20),
	}
	return out


static func person_history(sim, person_id: int, limit: int = 20) -> Array:
	if not is_active(sim):
		return []
	var st: Dictionary = sim.population_state
	var arr: Array = st.get("histories", {}).get(str(person_id), [])
	var lim: int = clampi(limit, 1, 100)
	var start: int = maxi(0, arr.size() - lim)
	var out: Array = []
	for i in range(start, arr.size()):
		out.append((arr[i] as Dictionary).duplicate(true))
	return out


static func household_info(sim, household_id: int) -> Dictionary:
	if not is_active(sim):
		return {}
	var hh: Dictionary = sim.population_state["households"].get(str(household_id), {})
	return hh.duplicate(true) if not hh.is_empty() else {}


static func household_list(sim, settlement_id: int = -1) -> Array:
	if not is_active(sim):
		return []
	var out: Array = []
	for hid in sim.population_state["households"].keys():
		var hh: Dictionary = sim.population_state["households"][hid]
		if settlement_id >= 0 and int(hh.get("settlement_id", -1)) != settlement_id:
			continue
		out.append(hh.duplicate(true))
	out.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	return out


static func _employment_for(sim, sid: int) -> Dictionary:
	var jd_order: Array = Content.POP_JOBS_ORDER
	var adults: Array = []
	for p in sim.persons:
		if p.alive and int(p.settlement_id) == sid and p.life_stage != "child":
			adults.append(p)
	var targets: Dictionary = _job_targets(sim, sid, adults.size())
	var desired: Dictionary = _job_desired(sim, sid, sim.settlement_population(sid))
	var jobs_out: Dictionary = {}
	var blocked: Array = []
	for jid in jd_order:
		var jdef: Dictionary = Content.pop_job_def(String(jid))
		var workers: Array = []
		for p in adults:
			if String(p.profession) == String(jid):
				workers.append({
					"id": int(p.id), "name": p.name, "race_id": p.race_id, "efficiency": work_speed(sim, p, String(jid)),
					"phase": p.work_phase, "blocked_reason": p.work_blocked,
					"health": p.health, "skill": p.skills.get(String(jdef.get("skill", "")), 1.0),
				})
				if p.work_blocked != "":
					blocked.append({"person_id": int(p.id), "name": p.name, "job_id": String(jid), "reason": p.work_blocked})
		workers.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
		var target: int = int(targets.get(String(jid), 0))
		var want: int = int(desired.get(String(jid), 0))
		jobs_out[String(jid)] = {
			"job_id": String(jid), "name": String(jdef.get("name", jid)),
			"action": String(jdef.get("action", "")), "skill": String(jdef.get("skill", "")),
			"workplace": String(jdef.get("workplace", "")), "requires_ecology": bool(jdef.get("requires_ecology", false)),
			"share": float(jdef.get("share", 0.0)), "min_slots": int(jdef.get("min_slots", 0)),
			"target": target, "desired": want, "staffed": workers.size(), "open": maxi(0, want - workers.size()),
			"surplus": maxi(0, workers.size() - target), "workers": workers,
		}
	var unassigned: Array = []
	for p in adults:
		if String(p.profession) == "":
			unassigned.append({"id": int(p.id), "name": p.name, "race_id": p.race_id})
	return {
		"settlement_id": sid, "population": sim.settlement_population(sid), "adults": adults.size(),
		"jobs": jobs_out, "unassigned": unassigned, "blocked": blocked,
		"open_slots_total": _sum_open(jobs_out),
	}


## 需求岗位（用于“缺工/空岗”解释）：按聚落总人口（含儿童）与 share/min_slots 计算；
## 实际可雇用成人不足时会在 employment 中表现为 open（target/staffed 仍按在岗成人分配）。
static func _job_desired(sim, sid: int, popn: int) -> Dictionary:
	var out: Dictionary = {}
	var active: Array = []
	for jid in Content.POP_JOBS_ORDER:
		out[String(jid)] = 0
		var jd: Dictionary = Content.pop_job_def(String(jid))
		if jd.is_empty():
			continue
		if bool(jd.get("requires_ecology", false)) and not Ecology.is_active(sim):
			continue
		active.append(jid)
	if popn <= 0 or active.is_empty():
		return out
	var share_sum: float = 0.0
	for jid2 in active:
		share_sum += float(Content.pop_job_def(String(jid2)).get("share", 0.0))
	if share_sum <= 0.0:
		share_sum = float(active.size())
	for jid3 in active:
		var jd3: Dictionary = Content.pop_job_def(String(jid3))
		var by_share: int = int(round(float(popn) * float(jd3.get("share", 0.0)) / share_sum))
		out[jid3] = maxi(int(jd3.get("min_slots", 0)), by_share)
	return out


static func _sum_open(jobs_out: Dictionary) -> int:
	var n: int = 0
	for jid in jobs_out.keys():
		n += int((jobs_out[jid] as Dictionary).get("open", 0))
	return n


static func employment(sim, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {}
	if settlement_id >= 0:
		if not sim.settlements.has(settlement_id):
			return {}
		return _employment_for(sim, settlement_id)
	var per: Dictionary = {}
	for sid in sim.settlements.keys():
		per[str(int(sid))] = _employment_for(sim, int(sid))
	return {"settlements": per}


static func stock_info(sim, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {}
	var sid: int = _sid(sim, settlement_id)
	if not sim.settlements.has(sid):
		return {}
	var s = sim.settlements[sid]
	var st: Dictionary = sim.population_state
	var items: Dictionary = {}
	for iid in Content.POP_ITEMS.keys():
		items[String(iid)] = int(st.get("stock", {}).get(str(sid), {}).get(String(iid), 0))
	return {
		"settlement_id": sid, "items": items,
		"raw": {"wood": int(s.wood), "stone": int(s.stone), "iron": int(s.iron)},
		"raw_wood_cap": _raw_wood_cap(sim, sid),
		"v1_wood_capacity": Economy.wood_capacity(sim, sid),
		"animal_food": float(sim.ecology_food_stock(sid)) if Ecology.is_active(sim) else 0.0,
		"stock_cap": -1,
	}


static func causes(sim, limit: int = 20) -> Array:
	if not is_active(sim):
		return []
	var arr: Array = sim.population_state.get("causes", [])
	var lim: int = clampi(limit, 1, 120)
	var out: Array = []
	var i: int = arr.size() - 1
	while i >= 0 and out.size() < lim:
		out.append((arr[i] as Dictionary).duplicate(true))
		i -= 1
	return out


static func food_security(sim, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {}
	var sid: int = _sid(sim, settlement_id)
	if not sim.settlements.has(sid):
		return {}
	if not sim._pop_runtime.has("food"):
		_refresh_runtime(sim)
	var fs: Dictionary = _food_security_calc(sim, sid)
	var out: Dictionary = fs.duplicate(true)
	out["settlement_id"] = sid
	return out


static func overview(sim) -> Dictionary:
	if not is_active(sim):
		return {}
	var st: Dictionary = sim.population_state
	var alive: int = 0
	var homeless: int = 0
	var sum_health: float = 0.0
	var sum_hunger: float = 0.0
	var sum_temp: float = 0.0
	var by_stage: Dictionary = {"child": 0, "adult": 0, "elder": 0}
	var by_race: Dictionary = {}
	var by_sid: Dictionary = {}
	for p in sim.persons:
		if not p.alive:
			continue
		alive += 1
		sum_health += p.health
		sum_hunger += p.hunger
		sum_temp += p.body_temp
		by_stage[p.life_stage] = int(by_stage.get(p.life_stage, 0)) + 1
		by_race[p.race_id] = int(by_race.get(p.race_id, 0)) + 1
		var sidk: String = str(int(p.settlement_id))
		if not by_sid.has(sidk):
			by_sid[sidk] = {"population": 0, "capacity": _settlement_cap(sim, int(p.settlement_id)), "births": 0, "deaths": 0}
		by_sid[sidk]["population"] = int(by_sid[sidk]["population"]) + 1
		var h: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
		if h == null:
			homeless += 1
	for k in by_sid.keys():
		var sid2: int = int(k)
		by_sid[k]["households"] = 0
		for hid in st["households"].keys():
			if int((st["households"][hid] as Dictionary).get("settlement_id", -1)) == sid2:
				by_sid[k]["households"] = int(by_sid[k]["households"]) + 1
		by_sid[k]["food_security"] = food_security(sim, sid2)
		by_sid[k]["employment"] = _employment_for(sim, sid2)
		by_sid[k]["stock"] = stock_info(sim, sid2)
	var n: float = float(maxi(1, alive))
	return {
		"enabled": true, "tick_count": int(st.get("tick_count", 0)),
		"population": alive, "capacity": _pop_cap(sim), "households": st["households"].size(),
		"caps": (st.get("caps", {}) as Dictionary).duplicate(true),
		"homeless": homeless, "births": int(st["counters"].get("births", 0)), "deaths": int(st["counters"].get("deaths", 0)),
		"marriages": int(st["counters"].get("marriages", 0)),
		"adult_transitions": int(st["counters"].get("adult_transitions", 0)), "elder_transitions": int(st["counters"].get("elder_transitions", 0)),
		"orphan_guardianships": int(st["counters"].get("orphan_guardianships", 0)), "migrations": int(st["counters"].get("migrations", 0)),
		"avg_health": sum_health / n, "avg_hunger": sum_hunger / n, "avg_body_temp": sum_temp / n,
		"by_stage": by_stage, "by_race": by_race, "by_settlement": by_sid,
		"counters": st["counters"].duplicate(true), "stats": st["stats"].duplicate(true),
		"deceased_count": st["deceased"].size(),
	}


static func race_summary(sim, settlement_id: int = -1) -> Dictionary:
	if not is_active(sim):
		return {}
	var out: Dictionary = {}
	var focus_cache: Dictionary = {}
	for race_id in Content.RACE_ORDER:
		var list: Array = []
		for p in sim.persons:
			if not p.alive or p.race_id != race_id:
				continue
			if settlement_id >= 0 and int(p.settlement_id) != settlement_id:
				continue
			list.append(p)
		if list.is_empty():
			continue
		var rd: Dictionary = Content.race_def(race_id)
		var phys: Dictionary = rd.get("physiology", {})
		var eco: Dictionary = rd.get("ecology", {})
		var soc: Dictionary = rd.get("society", {})
		var sum_h: float = 0.0
		var sum_hung: float = 0.0
		var sum_temp: float = 0.0
		var sum_age: float = 0.0
		var sum_speed: float = 0.0
		var n_speed: int = 0
		var research_rate: float = 0.0
		var habitat_ok: int = 0
		var active_adults: int = 0
		var working: int = 0
		var research_workers: int = 0
		for p in list:
			sum_h += p.health
			sum_hung += p.hunger
			sum_temp += p.body_temp
			sum_age += p.age_days
			if p.life_stage != "child":
				active_adults += 1
			if String(p.profession) != "":
				working += 1
				var sp: float = work_speed(sim, p)
				sum_speed += sp
				n_speed += 1
			var ridx: int = sim.person_region(p)
			if ridx >= 0 and ridx < sim.regions.size():
				if (eco.get("habitat", []) as Array).has(String(sim.regions[ridx].get("theme", ""))):
					habitat_ok += 1
			if p.profession == "scholar":
				research_workers += 1
				var faction = sim.factions.get(int(p.faction_id))
				var focus: String = String(faction.current_research) if faction != null else ""
				if focus == "":
					focus = "gathering"
				if not focus_cache.has(focus):
					focus_cache[focus] = 0.0
				var jdef: Dictionary = Content.pop_job_def("scholar")
				var aff: float = float((rd.get("tech_affinity", {}) as Dictionary).get(focus, 1.0))
				var rs: float = float((rd.get("skills", {}) as Dictionary).get("research", 1.0))
				var lvl: float = float(p.skills.get("research", 1.0))
				var gain: float = float(jdef.get("research_per_batch", 0.12)) * aff * (0.7 + 0.3 * rs) * (0.8 + 0.08 * (lvl - 1.0))
				var dur: float = _job_duration(sim, p, jdef)
				research_rate += gain / maxf(0.05, dur)
		var n: float = float(list.size())
		out[race_id] = {
			"race_id": race_id, "name": Content.race_name(race_id), "count": list.size(),
			"avg_health": sum_h / n, "avg_hunger": sum_hung / n, "avg_body_temp": sum_temp / n, "avg_age_days": sum_age / n,
			"lifespan_days": float(phys.get("lifespan_days", 80.0)),
			"reproduction_rate": float(phys.get("reproduction_rate", 1.0)),
			"food_need": float(phys.get("food_need", 1.0)), "energy_need": float(phys.get("energy_need", 1.0)),
			"strength": float(phys.get("strength", 1.0)), "dexterity": float(phys.get("dexterity", 1.0)), "perception": float(phys.get("perception", 1.0)),
			"terrain_affinity": (phys.get("terrain_affinity", {}) as Dictionary).duplicate(true),
			"skills": (rd.get("skills", {}) as Dictionary).duplicate(true),
			"tech_affinity": (rd.get("tech_affinity", {}) as Dictionary).duplicate(true),
			"habitat": (eco.get("habitat", []) as Array).duplicate(), "forest_dependency": float(eco.get("forest_dependency", 0.0)),
			"pollution_sensitivity": float(eco.get("pollution_sensitivity", 0.0)),
			"aggression": float(soc.get("aggression", 1.0)), "conflict_tendency": float(soc.get("aggression", 1.0)),
			"trade_bias": float(soc.get("trade_bias", 1.0)), "cohesion": float(soc.get("cohesion", 1.0)),
			"avg_work_speed": sum_speed / float(maxi(1, n_speed)), "working": working,
			"research_workers": research_workers, "research_per_second": research_rate,
			"habitat_fit_ratio": float(habitat_ok) / n, "adults": active_adults,
		}
	return out


# ------------------------------------------------------------
# 存档：Pop 块 + 个体 pop 字段（v4 增量；读档先校验、失败不污染）
# ------------------------------------------------------------

static func export_person(p) -> Dictionary:
	return {
		"sex": p.sex, "age_days": p.age_days, "life_stage": p.life_stage,
		"health": p.health, "body_temp": p.body_temp, "illness_days": p.illness_days,
		"injury_days": p.injury_days, "health_cause": p.health_cause,
		"profession": p.profession, "skills": p.skills.duplicate(true),
		"household_id": p.household_id, "spouse_id": p.spouse_id,
		"parent_ids": (p.parent_ids as Array).duplicate(), "child_ids": (p.child_ids as Array).duplicate(),
		"guardian_id": p.guardian_id, "next_birth_at": p.next_birth_at, "pregnant_until": p.pregnant_until,
		"work_phase": p.work_phase, "work_target": [p.work_target.x, p.work_target.y],
		"work_timer": p.work_timer, "work_blocked": p.work_blocked, "eat_source": p.eat_source,
	}


## v4 文件读回后 JSON 小整数会变成 float；对 Pop 自适应统计/事件数据统一导出为 float，
## 保证内存/文件 round-trip 的规范签名逐字节一致（消费方按数字处理，不依赖 int）。
static func _norm_nums(v):
	if v is Dictionary:
		var out: Dictionary = {}
		for k in (v as Dictionary).keys():
			out[k] = _norm_nums((v as Dictionary)[k])
		return out
	if v is Array:
		var arr: Array = []
		for it in v:
			arr.append(_norm_nums(it))
		return arr
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v)
	return v


static func export_state(sim) -> Dictionary:
	var st: Dictionary = sim.population_state
	return {
		"enabled": true,
		"tick_count": int(st.get("tick_count", 0)),
		"next_household_id": int(st.get("next_household_id", 1)),
		"caps": (st.get("caps", {}) as Dictionary).duplicate(true),
		"households": (st.get("households", {}) as Dictionary).duplicate(true),
		"stock": (st.get("stock", {}) as Dictionary).duplicate(true),
		"heating": (st.get("heating", {}) as Dictionary).duplicate(true),
		"counters": (st.get("counters", {}) as Dictionary).duplicate(true),
		"stats": _norm_nums(st.get("stats", {})),
		"causes": _norm_nums(st.get("causes", [])),
		"histories": _norm_nums(st.get("histories", {})),
		"deceased": _norm_nums(st.get("deceased", {})),
	}


static func _p_num(d: Dictionary, key: String, pf: String, errors: Array[String], lo: float, hi: float) -> float:
	if not d.has(key) or not (typeof(d[key]) == TYPE_INT or typeof(d[key]) == TYPE_FLOAT):
		errors.append("%s.pop.%s 必须是数字" % [pf, key])
		return 0.0
	var v: float = float(d[key])
	if is_nan(v) or v < lo or v > hi:
		errors.append("%s.pop.%s 超出范围 [%s, %s]" % [pf, key, str(lo), str(hi)])
		return 0.0
	return v


static func _p_int(d: Dictionary, key: String, pf: String, errors: Array[String], lo: int, hi: int) -> int:
	if not d.has(key) or not (typeof(d[key]) == TYPE_INT or typeof(d[key]) == TYPE_FLOAT) or not is_equal_approx(float(d[key]), floor(float(d[key]))):
		errors.append("%s.pop.%s 必须是整数" % [pf, key])
		return 0
	var v: int = int(d[key])
	if v < lo or v > hi:
		errors.append("%s.pop.%s 超出范围 [%d, %d]" % [pf, key, lo, hi])
		return 0
	return v


static func _p_str(d: Dictionary, key: String, pf: String, errors: Array[String]) -> String:
	if not d.has(key) or not (d[key] is String):
		errors.append("%s.pop.%s 必须是字符串" % [pf, key])
		return ""
	return String(d[key])


static func _p_ids(d: Dictionary, key: String, pf: String, errors: Array[String]) -> Array[int]:
	var out: Array[int] = []
	var v: Variant = d.get(key, null)
	if not (v is Array):
		errors.append("%s.pop.%s 必须是整数数组" % [pf, key])
		return out
	for e in v:
		if typeof(e) != TYPE_INT and typeof(e) != TYPE_FLOAT:
			errors.append("%s.pop.%s 只能包含整数" % [pf, key])
			continue
		if not is_equal_approx(float(e), floor(float(e))) or int(e) <= 0:
			errors.append("%s.pop.%s 只能包含正整数" % [pf, key])
			continue
		if out.has(int(e)):
			errors.append("%s.pop.%s 存在重复 id %d" % [pf, key, int(e)])
			continue
		out.append(int(e))
	return out


static func parse_person_into(sim, p, pop: Variant, errors: Array[String], pf: String) -> void:
	if not (pop is Dictionary):
		errors.append("%s.pop 必须是对象" % pf)
		return
	var d: Dictionary = pop
	var sex: String = _p_str(d, "sex", pf, errors)
	if sex != "female" and sex != "male":
		errors.append("%s.pop.sex 必须是 female/male" % pf)
		sex = "female"
	p.sex = sex
	p.age_days = _p_num(d, "age_days", pf, errors, 0.0, 1000000.0)
	var stage: String = _p_str(d, "life_stage", pf, errors)
	if not ["child", "adult", "elder"].has(stage):
		errors.append("%s.pop.life_stage 未知：%s" % [pf, stage])
		stage = "adult"
	p.life_stage = stage
	p.health = _p_num(d, "health", pf, errors, 0.0, _need("health_max", 100.0))
	p.body_temp = _p_num(d, "body_temp", pf, errors, 0.0, 100.0)
	p.illness_days = _p_num(d, "illness_days", pf, errors, 0.0, 10000.0)
	p.injury_days = _p_num(d, "injury_days", pf, errors, 0.0, 10000.0)
	p.health_cause = _p_str(d, "health_cause", pf, errors)
	if p.health_cause != "" and not DEATH_CAUSES.has(p.health_cause):
		errors.append("%s.pop.health_cause 未知：%s" % [pf, p.health_cause])
	var prof: String = _p_str(d, "profession", pf, errors)
	if prof != "" and not Content.POP_JOB_DEFS.has(prof):
		errors.append("%s.pop.profession 未知岗位：%s" % [pf, prof])
	p.profession = prof
	var sv: Variant = d.get("skills", null)
	if not (sv is Dictionary):
		errors.append("%s.pop.skills 必须是对象" % pf)
	else:
		var sk_out: Dictionary = {}
		for k in (sv as Dictionary).keys():
			var qv: Variant = (sv as Dictionary)[k]
			if not (typeof(qv) == TYPE_INT or typeof(qv) == TYPE_FLOAT) or float(qv) < 0.0 or float(qv) > _work_cfg("skill_max", 5.0) + 0.0001:
				errors.append("%s.pop.skills.%s 超出范围" % [pf, String(k)])
				continue
			sk_out[String(k)] = float(qv)
		p.skills = sk_out
	p.household_id = _p_int(d, "household_id", pf, errors, 0, 100000000)
	p.spouse_id = _p_int(d, "spouse_id", pf, errors, -1, 100000000)
	p.parent_ids = _p_ids(d, "parent_ids", pf, errors)
	p.child_ids = _p_ids(d, "child_ids", pf, errors)
	p.guardian_id = _p_int(d, "guardian_id", pf, errors, -1, 100000000)
	p.next_birth_at = _p_num(d, "next_birth_at", pf, errors, 0.0, 1.0e12)
	p.pregnant_until = _p_num(d, "pregnant_until", pf, errors, -1.0, 1.0e12)
	var wp: String = _p_str(d, "work_phase", pf, errors)
	if not ["", "commute", "work", "cut", "forage", "haul", "warm", "blocked"].has(wp):
		errors.append("%s.pop.work_phase 未知：%s" % [pf, wp])
	p.work_phase = wp
	var wt: Variant = d.get("work_target", null)
	if not (wt is Array) or (wt as Array).size() != 2 or not _is_intlike((wt as Array)[0]) or not _is_intlike((wt as Array)[1]):
		errors.append("%s.pop.work_target 必须是 [x,y] 整数" % pf)
	else:
		p.work_target = Vector2i(int((wt as Array)[0]), int((wt as Array)[1]))
	p.work_timer = _p_num(d, "work_timer", pf, errors, 0.0, 1.0e9)
	p.work_blocked = _p_str(d, "work_blocked", pf, errors)
	var es: String = _p_str(d, "eat_source", pf, errors)
	if not ["", "meal", "berries", "eco"].has(es):
		errors.append("%s.pop.eat_source 未知：%s" % [pf, es])
	p.eat_source = es


static func _is_intlike(v: Variant) -> bool:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return false
	return is_equal_approx(float(v), floor(float(v)))


static func _parse_event(ev: Variant, pf: String, errors: Array[String]) -> Dictionary:
	if not (ev is Dictionary):
		errors.append("%s 必须是对象" % pf)
		return {}
	var d: Dictionary = ev
	if not d.has("kind") or not (d["kind"] is String) or not d.has("text") or not (d["text"] is String):
		errors.append("%s 缺少字符串 kind/text" % pf)
		return {}
	if not d.has("day") or not _is_intlike(d["day"]):
		errors.append("%s.day 必须是整数" % pf)
		return {}
	if not d.has("sim_time") or not (typeof(d["sim_time"]) == TYPE_INT or typeof(d["sim_time"]) == TYPE_FLOAT):
		errors.append("%s.sim_time 必须是数字" % pf)
		return {}
	var out: Dictionary = {"kind": String(d["kind"]), "text": String(d["text"]), "day": int(d["day"]), "sim_time": float(d["sim_time"])}
	for ik in ["person_id", "settlement_id"]:
		if d.has(ik):
			if not _is_intlike(d[ik]):
				errors.append("%s.%s 必须是整数" % [pf, ik])
			else:
				out[ik] = int(d[ik])
	if d.has("race_id"):
		if not (d["race_id"] is String):
			errors.append("%s.race_id 必须是字符串" % pf)
		else:
			out["race_id"] = String(d["race_id"])
	if d.has("data"):
		if not (d["data"] is Dictionary):
			errors.append("%s.data 必须是对象" % pf)
			return {}
		out["data"] = (d["data"] as Dictionary).duplicate(true)
	return out


static func parse_state(data: Variant, valid_persons: Dictionary = {}, valid_houses: Dictionary = {}, valid_sids: Dictionary = {}) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["population 字段必须是对象"], "value": {}}
	var d: Dictionary = data
	if not bool(d.get("enabled", false)):
		errors.append("population.enabled 必须为 true")
	var tick_count: int = 0
	if not _is_intlike(d.get("tick_count", null)) or int(d.get("tick_count", -1)) < 0:
		errors.append("population.tick_count 必须是非负整数")
	else:
		tick_count = int(d["tick_count"])
	var next_hid: int = 1
	if not _is_intlike(d.get("next_household_id", null)) or int(d.get("next_household_id", 0)) < 1:
		errors.append("population.next_household_id 必须是正整数")
	else:
		next_hid = int(d["next_household_id"])
	# caps（每聚落人口上限）
	var caps_out: Dictionary = {}
	var capsv: Variant = d.get("caps", null)
	if not (capsv is Dictionary):
		errors.append("population.caps 必须是对象")
	else:
		for ck in (capsv as Dictionary).keys():
			if not String(ck).is_valid_int():
				errors.append("population.caps 键必须是聚落 id")
				continue
			var csid: int = int(ck)
			if not valid_sids.is_empty() and not valid_sids.has(csid):
				errors.append("population.caps 引用未知聚落：%d" % csid)
			var cvv: Variant = (capsv as Dictionary)[ck]
			if not _is_intlike(cvv) or int(cvv) < 0:
				errors.append("population.caps.%s 必须是非负整数" % String(ck))
				continue
			caps_out[str(csid)] = int(cvv)
	for csid2 in valid_sids.keys():
		if not caps_out.has(str(int(csid2))):
			errors.append("population.caps 缺少聚落 %d 的上限" % int(csid2))
	# households
	var households_out: Dictionary = {}
	var hv: Variant = d.get("households", null)
	var max_hid: int = 0
	if not (hv is Dictionary):
		errors.append("population.households 必须是对象")
	else:
		for k in (hv as Dictionary).keys():
			var hk: String = String(k)
			var hh: Variant = (hv as Dictionary)[k]
			if not _is_intlike(k) and not String(k).is_valid_int():
				errors.append("population.households 键必须是户 id")
				continue
			var hid: int = int(hk)
			if hid <= 0 or not (hh is Dictionary):
				errors.append("population.households.%s 必须是有效户对象" % hk)
				continue
			var h: Dictionary = hh
			if not _is_intlike(h.get("id", null)) or int(h.get("id", -1)) != hid:
				errors.append("households.%s.id 与键不一致/无效" % hk)
			var sid: int = int(h.get("settlement_id", -1)) if _is_intlike(h.get("settlement_id", null)) else -1
			var house_id: int = int(h.get("house_id", -1)) if _is_intlike(h.get("house_id", null)) else -1
			var head_id: int = int(h.get("head_id", -1)) if _is_intlike(h.get("head_id", null)) else -1
			if not valid_sids.is_empty() and not valid_sids.has(sid):
				errors.append("households.%s.settlement_id 无效：%d" % [hk, sid])
			if house_id != -1:
				if not valid_houses.is_empty() and not valid_houses.has(house_id):
					errors.append("households.%s.house_id 引用未知房屋：%d" % [hk, house_id])
			if head_id <= 0 or (not valid_persons.is_empty() and not valid_persons.has(head_id)):
				errors.append("households.%s.head_id 引用未知个体：%d" % [hk, head_id])
			var mv: Variant = h.get("member_ids", null)
			var members_out: Array = []
			if not (mv is Array) or (mv as Array).is_empty():
				errors.append("households.%s.member_ids 必须是非空数组" % hk)
			else:
				for m in (mv as Array):
					if not _is_intlike(m) or int(m) <= 0:
						errors.append("households.%s.member_ids 只能包含正整数" % hk)
						continue
					var mi: int = int(m)
					if members_out.has(mi):
						errors.append("households.%s.member_ids 重复：%d" % [hk, mi])
						continue
					if not valid_persons.is_empty() and not valid_persons.has(mi):
						errors.append("households.%s.member_ids 引用未知个体：%d" % [hk, mi])
						continue
					members_out.append(mi)
			if not members_out.has(head_id):
				errors.append("households.%s.head_id 必须在 member_ids 内" % hk)
			var founded: int = int(h.get("founded_day", 1)) if _is_intlike(h.get("founded_day", null)) else -1
			if founded < 0:
				errors.append("households.%s.founded_day 无效" % hk)
			households_out[str(hid)] = {
				"id": hid, "settlement_id": sid, "house_id": house_id, "head_id": head_id,
				"member_ids": members_out, "founded_day": founded,
			}
			max_hid = maxi(max_hid, hid)
	if next_hid <= max_hid:
		errors.append("population.next_household_id 必须大于已存在户 id")
	# stock
	var stock_out: Dictionary = {}
	var sv2: Variant = d.get("stock", null)
	if not (sv2 is Dictionary):
		errors.append("population.stock 必须是对象")
	else:
		for k2 in (sv2 as Dictionary).keys():
			if not String(k2).is_valid_int():
				errors.append("population.stock 键必须是聚落 id")
				continue
			var sid2: int = int(k2)
			if not valid_sids.is_empty() and not valid_sids.has(sid2):
				errors.append("population.stock 引用未知聚落：%d" % sid2)
			var iv: Variant = (sv2 as Dictionary)[k2]
			if not (iv is Dictionary):
				errors.append("population.stock.%s 必须是对象" % String(k2))
				continue
			var items_out: Dictionary = {}
			for iid in (iv as Dictionary).keys():
				if not Content.POP_ITEMS.has(String(iid)):
					errors.append("population.stock.%s.%s 是未知物品" % [String(k2), String(iid)])
					continue
				var qv: Variant = (iv as Dictionary)[iid]
				if not _is_intlike(qv) or int(qv) < 0:
					errors.append("population.stock.%s.%s 必须是非负整数" % [String(k2), String(iid)])
					continue
				items_out[String(iid)] = int(qv)
			stock_out[str(sid2)] = items_out
	for sid3 in valid_sids.keys():
		if not stock_out.has(str(int(sid3))):
			errors.append("population.stock 缺少聚落 %d" % int(sid3))
	# heating
	var heat_out: Dictionary = {}
	var hv2: Variant = d.get("heating", null)
	if not (hv2 is Dictionary):
		errors.append("population.heating 必须是对象")
	else:
		for k3 in (hv2 as Dictionary).keys():
			if not String(k3).is_valid_int():
				errors.append("population.heating 键必须是聚落 id")
				continue
			var sid4: int = int(k3)
			if not valid_sids.is_empty() and not valid_sids.has(sid4):
				errors.append("population.heating 引用未知聚落：%d" % sid4)
			var htv: Variant = (hv2 as Dictionary)[k3]
			if not (htv is Dictionary):
				errors.append("population.heating.%s 必须是对象" % String(k3))
				continue
			var htd: Dictionary = htv
			for fld in ["last_day", "demand", "consumed", "shortfall"]:
				if not htd.has(fld) or not (typeof(htd[fld]) == TYPE_INT or typeof(htd[fld]) == TYPE_FLOAT):
					errors.append("population.heating.%s.%s 必须是数字" % [String(k3), fld])
			heat_out[str(sid4)] = {
				"last_day": int(htd.get("last_day", -1)), "demand": maxf(0.0, float(htd.get("demand", 0.0))),
				"consumed": maxf(0.0, float(htd.get("consumed", 0.0))), "shortfall": maxf(0.0, float(htd.get("shortfall", 0.0))),
			}
	for sid5 in valid_sids.keys():
		if not heat_out.has(str(int(sid5))):
			errors.append("population.heating 缺少聚落 %d" % int(sid5))
	# counters / stats
	var counters_out: Dictionary = {}
	var cv: Variant = d.get("counters", null)
	if not (cv is Dictionary):
		errors.append("population.counters 必须是对象")
	else:
		for k4 in (cv as Dictionary).keys():
			var q4: Variant = (cv as Dictionary)[k4]
			if not _is_intlike(q4) or int(q4) < 0:
				errors.append("population.counters.%s 必须是非负整数" % String(k4))
				continue
			counters_out[String(k4)] = int(q4)
	var stats_out: Dictionary = {}
	var statv: Variant = d.get("stats", null)
	if not (statv is Dictionary):
		errors.append("population.stats 必须是对象")
	else:
		for k5 in (statv as Dictionary).keys():
			var q5: Variant = (statv as Dictionary)[k5]
			if not (typeof(q5) == TYPE_INT or typeof(q5) == TYPE_FLOAT) or is_nan(float(q5)):
				errors.append("population.stats.%s 必须是数字" % String(k5))
				continue
			stats_out[String(k5)] = q5
	# causes
	var causes_out: Array = []
	var csv: Variant = d.get("causes", null)
	if not (csv is Array):
		errors.append("population.causes 必须是数组")
	else:
		if (csv as Array).size() > 120:
			errors.append("population.causes 超过 120 条")
		for ce in (csv as Array):
			var cev: Dictionary = _parse_event(ce, "population.causes", errors)
			if not cev.is_empty():
				causes_out.append(cev)
	# histories
	var hist_out: Dictionary = {}
	var histv: Variant = d.get("histories", null)
	if not (histv is Dictionary):
		errors.append("population.histories 必须是对象")
	else:
		for k6 in (histv as Dictionary).keys():
			if not String(k6).is_valid_int():
				errors.append("population.histories 键必须是个体 id")
				continue
			var hv3: Variant = (histv as Dictionary)[k6]
			if not (hv3 is Array):
				errors.append("population.histories.%s 必须是数组" % String(k6))
				continue
			if (hv3 as Array).size() > 20:
				errors.append("population.histories.%s 超过 20 条" % String(k6))
			var arr_out: Array = []
			for he in (hv3 as Array):
				var hev: Dictionary = _parse_event(he, "population.histories.%s" % String(k6), errors)
				if not hev.is_empty():
					arr_out.append(hev)
			hist_out[String(k6)] = arr_out
	# deceased
	var dec_out: Dictionary = {}
	var decv: Variant = d.get("deceased", null)
	if not (decv is Dictionary):
		errors.append("population.deceased 必须是对象")
	else:
		for k7 in (decv as Dictionary).keys():
			if not String(k7).is_valid_int():
				errors.append("population.deceased 键必须是个体 id")
				continue
			var dv: Variant = (decv as Dictionary)[k7]
			if not (dv is Dictionary):
				errors.append("population.deceased.%s 必须是对象" % String(k7))
				continue
			var dd: Dictionary = dv
			if not dd.has("name") or not (dd["name"] is String) or not dd.has("cause") or not (dd["cause"] is String) or not dd.has("race_id") or not (dd["race_id"] is String):
				errors.append("population.deceased.%s 缺少 name/cause/race_id" % String(k7))
				continue
			if not Content.has_race(String(dd["race_id"])):
				errors.append("population.deceased.%s.race_id 未知" % String(k7))
			if valid_persons.has(int(k7)):
				errors.append("population.deceased.%s 与存活个体 id 冲突" % String(k7))
			dec_out[String(k7)] = dd.duplicate(true)
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "value": {}}
	return {
		"ok": true, "errors": [], "value": {
			"enabled": true, "tick_count": tick_count, "next_household_id": next_hid,
			"caps": caps_out, "households": households_out, "stock": stock_out, "heating": heat_out,
			"counters": counters_out, "stats": stats_out, "causes": causes_out,
			"histories": hist_out, "deceased": dec_out,
		},
	}


static func validate_links(persons_by_id: Dictionary, households: Dictionary, errors: Array[String]) -> void:
	# 户成员 ↔ 个体 household_id 一致性。
	for pid in persons_by_id.keys():
		var p = persons_by_id[pid]
		var hid: int = int(p.household_id)
		if hid != 0:
			if not households.has(str(hid)):
				errors.append("persons[%s].pop.household_id 引用未知户：%d" % [str(pid), hid])
			elif not (households[str(hid)].get("member_ids", []) as Array).has(int(pid)):
				errors.append("persons[%s].pop.household_id 户 %d 未包含该成员" % [str(pid), hid])
	# 户成员反向。
	for hid2 in households.keys():
		var hh: Dictionary = households[hid2]
		for mid in hh.get("member_ids", []):
			var mp = persons_by_id.get(mid)
			if mp == null:
				continue
			if int(mp.household_id) != int(hh["id"]):
				errors.append("households.%s 成员 %d 的 household_id 不一致" % [str(hid2), int(mid)])
			if int(mp.settlement_id) != int(hh["settlement_id"]):
				errors.append("households.%s 成员 %d 聚落与户不一致" % [str(hid2), int(mid)])
	# 配偶/亲子引用。
	for pid2 in persons_by_id.keys():
		var p2 = persons_by_id[pid2]
		if p2.spouse_id != -1:
			var sp = persons_by_id.get(int(p2.spouse_id))
			if sp == null:
				errors.append("persons[%s].pop.spouse_id 引用未知/已故个体：%d" % [str(pid2), int(p2.spouse_id)])
			elif int(sp.spouse_id) != int(pid2):
				errors.append("persons[%s].pop.spouse_id 未互指" % str(pid2))
			elif sp.race_id != p2.race_id:
				errors.append("persons[%s].pop.spouse_id 出现跨族配偶" % str(pid2))
		for cid in p2.child_ids:
			var ch = persons_by_id.get(int(cid))
			if ch != null and not (ch.parent_ids as Array).has(int(pid2)):
				errors.append("persons[%s].pop.child_ids 与子女 parent_ids 不一致" % str(pid2))
		for par in p2.parent_ids:
			var pp = persons_by_id.get(int(par))
			if pp != null and not (pp.child_ids as Array).has(int(pid2)):
				errors.append("persons[%s].pop.parent_ids 与亲代 child_ids 不一致" % str(pid2))


static func apply_state(sim, state: Dictionary) -> void:
	sim.population_state = state.duplicate(true)
	sim.population_enabled = true
	sim._pop_runtime = {}
	# 兼容缺省字段（新聚落/旧 v4 增量）。
	var st: Dictionary = sim.population_state
	for k in ["tick_count", "next_household_id", "caps", "households", "stock", "heating", "counters", "stats", "causes", "histories", "deceased"]:
		if not st.has(k):
			st[k] = _new_state()[k]
	if not st.has("caps") or (st["caps"] as Dictionary).is_empty():
		_init_caps(sim)
	for sid in sim.settlements.keys():
		if not st["stock"].has(str(int(sid))):
			st["stock"][str(int(sid))] = {}
		for iid in Content.POP_ITEMS.keys():
			if not (st["stock"][str(int(sid))] as Dictionary).has(String(iid)):
				st["stock"][str(int(sid))][String(iid)] = 0
		if not st["heating"].has(str(int(sid))):
			st["heating"][str(int(sid))] = {"last_day": -1, "shortfall": 0.0, "demand": 0.0, "consumed": 0.0}
	_refresh_runtime(sim)
