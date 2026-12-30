extends SceneTree
## P1-Pop 自测：D1 需求/健康/体温/庇护、D2 生命周期/家庭/户/继承、
## D3 职业/技能/生产链/搬运、E2 三族差异、多势力、存档/确定性、边界与 E-R2 接线。
## 运行：
##   $env:APPDATA='D:\creative\tmp\godot_appdata'
##   & 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_population.gd'

const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const TimeModule = preload("res://scripts/sim/time.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const FactionModule = preload("res://scripts/sim/faction.gd")
const House = preload("res://scripts/sim/entities.gd").House
const Save = preload("res://scripts/sim/save.gd")

const SEED := 20261229
const SAVE_POP := "user://p1_pop_selftest.json"
var passed: int = 0
var failed: int = 0
var fail_names: Array[String] = []


func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("  PASS  ", name)
	else:
		failed += 1
		fail_names.append(name)
		print("  FAIL  ", name, (" | " + extra) if extra != "" else "")


func _make(population: int = 20, opts: Dictionary = {}):
	var sim = Sim.new()
	var cfg: Dictionary = {
		"seed": SEED, "population": population, "ecology": true,
		"population_systems": true, "auto_marry": false,
	}
	for k in opts.keys():
		cfg[k] = opts[k]
	sim.set_seed(int(cfg["seed"]))
	sim.configure_big_world(cfg)
	return sim


func _advance(sim, seconds: float, step: float = Sim.SIM_STEP) -> void:
	var n: int = int(ceil(seconds / step - 0.000001))
	for i in range(n):
		sim.simulate(step)


func _pop_ticks(sim, n: int, dt: float = 1.0) -> void:
	for i in range(n):
		sim._pop_step(dt)


func _sig(sim) -> String:
	return JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true)


func _cleanup(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _init() -> void:
	_test_contract_gating()
	_test_d1_needs_health_temp()
	_test_d1_food_eating_heating()
	_test_d2_family_birth_growth()
	_test_d2_inheritance_orphan()
	_test_d3_chain_and_blocking()
	_test_e2_races()
	_test_e2_reproduction()
	_test_polities_and_migration()
	_test_pop_food_reserve_and_spread()
	_test_save_determinism()
	_test_boundaries_and_er2()
	print("POP_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	_cleanup(SAVE_POP)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------
# 契约 / 数据 / 门控
# ------------------------------------------------------------

func _test_contract_gating() -> void:
	print("[contract/gating]")
	Content.ensure_loaded()
	check("内容注册表加载无错误（含 population.json）", Content.get_errors().is_empty(), str(Content.get_errors()))
	check("population 数据加载/镜像", not Content.POPULATION.is_empty() and Sim.POPULATION == Content.POPULATION and Sim.POP_JOBS_ORDER == Content.POP_JOBS_ORDER and Sim.POP_RECIPE_ORDER == Content.POP_RECIPE_ORDER)
	check("9 职业/3 配方/4 物品", Content.POP_JOBS_ORDER.size() == 9 and Content.POP_RECIPE_ORDER.size() == 3 and Content.POP_ITEMS.size() == 4)
	check("3 游戏日成年/人口上限 500", is_equal_approx(float(Content.POPULATION["lifecycle"]["adult_age_days"]), 3.0) and int(Content.POPULATION["lifecycle"]["population_cap"]) == 500)
	check("validate_dataset(population) 正例", bool(Content.validate_dataset("population", Content.POPULATION.duplicate(true)).get("ok", false)))
	var bad: Dictionary = Content.POPULATION.duplicate(true)
	bad["version"] = 2
	check("validate_dataset(population) 负例：version", not bool(Content.validate_dataset("population", bad).get("ok", true)))
	var bad2: Dictionary = Content.POPULATION.duplicate(true)
	bad2["jobs"]["defs"]["carpenter"]["recipe"] = "missing_recipe"
	check("validate_dataset(population) 负例：未知配方引用", not bool(Content.validate_dataset("population", bad2).get("ok", true)))
	var bad3: Dictionary = Content.POPULATION.duplicate(true)
	bad3["recipes"]["defs"]["saw_planks"]["outputs"] = {"unknown_item": 1}
	check("validate_dataset(population) 负例：未知产出物品", not bool(Content.validate_dataset("population", bad3).get("ok", true)))
	check("不新增 Sim.marry/give_birth/spawn_child 门面", not Sim.new().has_method("marry") and not Sim.new().has_method("give_birth") and not Sim.new().has_method("spawn_child"))
	# legacy / 默认大世界 / Eco-only 均不启用 Pop、不写 population 字段。
	var legacy = Sim.new()
	_advance(legacy, 1.5)
	check("legacy 默认不启用 Pop", not legacy.is_population_enabled() and not legacy.to_save_dict().has("population") and legacy.system_count() == 6)
	var big = Sim.new()
	big.configure_big_world({"seed": SEED, "population": 30})
	_advance(big, 1.0)
	var big_doc: Dictionary = big.to_save_dict()
	check("默认大世界不启用 Pop（系统 12/无 population 块）", not big.is_population_enabled() and big.system_count() == 12 and not big_doc.has("population") and int(big_doc.get("version", -1)) == 2)
	var eco = Sim.new()
	eco.configure_big_world({"seed": SEED, "population": 20, "ecology": true})
	_advance(eco, 2.0)
	var eco_doc: Dictionary = eco.to_save_dict()
	check("Eco-only 不启用 Pop（系统 11/v4 无 population 块/个体无 pop 字段）", not eco.is_population_enabled() and eco.system_count() == 11 and int(eco_doc.get("version", -1)) == 4 and eco_doc.has("ecology") and not eco_doc.has("population") and not eco_doc["persons"][0].has("pop"))
	# 后置 enable_population：自动启用 Eco、写 v4 + population、系统 12。
	var sim = Sim.new()
	sim.configure_big_world({"seed": SEED, "population": 12})
	var er: Dictionary = sim.enable_population({"auto_marry": false})
	check("enable_population 自动启用 Eco 并登记系统", bool(er.get("ok", false)) and sim.is_population_enabled() and sim.is_ecology_enabled() and sim.system_count() == 12, str(er))
	var doc: Dictionary = sim.to_save_dict()
	check("Pop 后置启用写 v4 + ecology + population", int(doc.get("version", -1)) == 4 and doc.has("ecology") and doc.has("population") and doc["world_config"].get("population_systems", false) == true)
	check("Pop 后置启用：个体有 pop 块/岗位已分配", doc["persons"][0].has("pop") and sim.population_employment(1).get("jobs", {}).size() == 9)


# ------------------------------------------------------------
# D1：健康 / 体温 / 庇护 / 季节 / 死因 / 轻病伤（不秒杀）
# ------------------------------------------------------------

func _test_d1_needs_health_temp() -> void:
	print("[D1 health/temp/shelter]")
	var sim = _make(6)
	var p_in = sim.persons[0]
	var p_out = sim.persons[1]
	sim.day = 76  # winter
	sim.tod = 50.0
	var center: Vector2i = _center_tile(sim, 0)
	p_out.px = float(center.x) * Sim.TILE + Sim.TILE * 0.5
	p_out.py = float(center.y) * Sim.TILE + Sim.TILE * 0.5
	p_in.inside = true
	p_in.body_temp = 34.8
	p_out.body_temp = 34.8
	p_in.health = 80.0
	p_out.health = 80.0
	p_out.hunger = 40.0
	p_in.hunger = 40.0
	p_out.energy = 80.0
	p_in.energy = 80.0
	_pop_ticks(sim, 6, 1.0)
	check("庇护：在屋内者体温回升且高于野外者", p_in.body_temp > p_out.body_temp and p_in.body_temp > 34.8, "in=%f out=%f" % [p_in.body_temp, p_out.body_temp])
	check("失温扣健康且可追溯（庇护者健康更高）", p_out.health < p_in.health and p_out.health_cause == "cold", "in_hp=%f out_hp=%f cause=%s" % [p_in.health, p_out.health, p_out.health_cause])
	check("person 档案含体温/庇护/需求", bool(sim.population_person(p_in).get("sheltered", false)) and bool(sim.population_person(p_out).get("sheltered", true)) == false and float(sim.population_person(p_in).get("body_temp", 0.0)) > 0.0)
	# 季节差异：同一个人、无庇护，夏季体温高于冬季。
	var sum_sim = _make(4)
	var win_sim = _make(4)
	sum_sim.day = 26  # summer
	win_sim.day = 76
	for s in [sum_sim, win_sim]:
		s.tod = 10.0
		var p0 = s.persons[0]
		p0.inside = false
		p0.body_temp = 36.5
		p0.health = 100.0
		p0.hunger = 40.0
		p0.profession = ""
		var c: Vector2i = _center_tile(s, 0)
		p0.px = float(c.x) * Sim.TILE + Sim.TILE * 0.5
		p0.py = float(c.y) * Sim.TILE + Sim.TILE * 0.5
		_pop_ticks(s, 6, 1.0)
	check("季节影响体温目标（夏 > 冬）", sum_sim.persons[0].body_temp > win_sim.persons[0].body_temp + 0.15, "summer=%f winter=%f" % [sum_sim.persons[0].body_temp, win_sim.persons[0].body_temp])
	# 不随机秒杀：低体温/轻病只逐步扣健康，不会一跳直接死亡。
	var dis = _make(4)
	dis.day = 1
	dis.tod = 10.0
	var pd = dis.persons[0]
	pd.inside = true
	pd.health = 90.0
	pd.body_temp = 36.5
	pd.hunger = 40.0
	pd.illness_days = 1.5
	_pop_ticks(dis, 1, 1.0)
	check("轻病只逐步扣健康、不秒杀（历史/剩余天数）", pd.alive and pd.health < 90.0 and pd.health > 85.0 and pd.illness_days < 1.5 and pd.health_cause == "illness", "hp=%f days=%f" % [pd.health, pd.illness_days])
	pd.injury_days = 1.0
	_pop_ticks(dis, 1, 1.0)
	check("轻伤叠加扣健康、仍存活（渐进非秒杀）", pd.alive and pd.health < 89.9 and pd.health > 75.0, "hp=%f" % pd.health)
	# 饥饿致死：健康→0 才死；死因/墓碑/生命史可追溯。
	var starve = _make(4)
	starve.day = 1
	starve.tod = 10.0
	var ps = starve.persons[0]
	ps.inside = true
	ps.hunger = 100.0
	ps.health = 0.2
	ps.body_temp = 36.5
	ps.energy = 80.0
	_pop_ticks(starve, 2, 1.0)
	var dec: Dictionary = starve.population_state["deceased"].get(str(int(ps.id)), {})
	var st_after: Dictionary = starve.population_state
	check("饥饿健康→0 才死亡且移除个体", not starve.person_by_id.has(int(ps.id)) and dec.get("cause", "") == "starvation", str(dec))
	check("死因/死亡事件/墓碑/生命史可追溯", int(st_after["counters"].get("deaths", 0)) >= 1 and int(st_after["counters"].get("deaths_starvation", 0)) >= 1 and not dec.is_empty() and str(dec.get("name", "")) != "" and starve.population_person(int(ps.id)).get("death_cause", "") == "starvation" and starve.population_person(int(ps.id)).get("history", []).size() > 0)
	check("死亡事件进入 causes", _causes_has(starve, "death", "starvation"))
	# 老死：年龄达到种族寿命（人 80 日）。
	var old = _make(4)
	old.day = 1
	old.tod = 10.0
	var po = old.persons[0]
	po.inside = true
	po.health = 100.0
	po.hunger = 30.0
	po.body_temp = 36.5
	po.age_days = 79.99
	po.life_stage = "elder"
	_pop_ticks(old, 2, 1.0)
	var od: Dictionary = old.population_state["deceased"].get(str(int(po.id)), {})
	check("老死按种族寿命触发（80 日）", od.get("cause", "") == "old_age" and not old.person_by_id.has(int(po.id)), str(od))
	# Pop：夜间长途回家者天亮才到且精力低时，允许白天留在屋内补觉到 rest_energy_threshold。
	var rest = _make(4)
	rest.day = 1
	rest.tod = 10.0
	var pr = rest.persons[0]
	pr.inside = true
	pr.state = "inside"
	pr.energy = 20.0
	pr.hunger = 30.0
	pr.health = 100.0
	pr.body_temp = 36.5
	_advance(rest, 2.0)
	check("Pop 白天低精力补觉：留在屋内且精力回升", pr.inside and pr.energy > 20.5, "inside=%s energy=%f" % [str(pr.inside), pr.energy])


func _center_tile(sim, ridx: int) -> Vector2i:
	var r: Dictionary = sim.get_region(ridx)
	return Vector2i(int(r["x0"]) + int(r["w"]) / 2, int(r["y0"]) + int(r["h"]) / 2)


func _causes_has(sim, kind: String, cause: String) -> bool:
	for c in sim.population_causes(120):
		if String(c.get("kind", "")) == kind and String(c.get("data", {}).get("cause", "")) == cause:
			return true
	return false


func _test_d1_food_eating_heating() -> void:
	print("[D1 food/heating]")
	# meal 优先于 Eco 食物、浆果：夜间在屋内饿醒 → 消耗 1 份餐食。
	var sim = _make(6)
	sim.day = 1
	sim.tod = 50.0
	sim.population_state["stock"]["1"]["meal"] = 2
	var p = sim.persons[0]
	p.inside = true
	p.hunger = 95.0
	p.energy = 80.0
	p.health = 100.0
	p.body_temp = 36.5
	p.think_timer = 0.0
	_advance(sim, 4.0)
	check("餐食进食：meal −1、饥饿下降、计数", int(sim.population_state["stock"]["1"]["meal"]) == 1 and p.hunger < 80.0 and int(sim.population_state["counters"].get("meals_consumed", 0)) >= 1, "hunger=%f meals=%d" % [p.hunger, sim.population_state["stock"]["1"]["meal"]])
	check("meal 进食不误扣 Eco 动物食物", float(sim.population_state["stats"].get("animal_food_eaten", 0.0)) <= 0.001)
	# Eco 动物食物：meal=0 时经 ecology_consume_food 折抵饥饿。
	var eco = _make(4)
	eco.day = 1
	eco.tod = 50.0
	var pe = eco.persons[0]
	pe.inside = true
	pe.hunger = 95.0
	pe.energy = 80.0
	pe.health = 100.0
	pe.body_temp = 36.5
	pe.think_timer = 0.0
	var food0: float = float(eco.ecology_food_stock(1))
	_advance(eco, 4.0)
	check("Eco 动物食物进食：consume_food 折抵饥饿", float(eco.population_state["stats"].get("animal_food_eaten", 0.0)) > 0.0 and pe.hunger < 90.0 and float(eco.ecology_food_stock(1)) < food0, "eaten=%f hunger=%f food %f->%f" % [float(eco.population_state["stats"].get("animal_food_eaten", 0.0)), pe.hunger, food0, float(eco.ecology_food_stock(1))])
	# 取暖：每聚落每游戏日至多一次；缺薪柴有 shortfall/原因。
	var heat = _make(6, {"auto_marry": false})
	heat.day = 76
	heat.tod = 10.0
	_pop_ticks(heat, 1, 1.0)
	var h1: Dictionary = heat.population_state["heating"]["1"]
	var c1: float = float(heat.population_state["stats"].get("heating_consumed", 0.0))
	_pop_ticks(heat, 1, 1.0)
	check("冬季取暖按日一次（不重复扣木）", int(h1.get("last_day", -1)) == 76 and float(h1.get("demand", 0.0)) > 0.0 and float(h1.get("consumed", 0.0)) > 0.0 and absf(float(heat.population_state["stats"].get("heating_consumed", 0.0)) - c1) < 0.0001, str(h1))
	var heat2 = _make(6)
	heat2.day = 76
	heat2.tod = 10.0
	heat2.default_settlement().wood = 0
	_pop_ticks(heat2, 1, 1.0)
	var h2: Dictionary = heat2.population_state["heating"]["1"]
	check("缺薪柴：取暖 shortfall 入档并记原因", float(h2.get("shortfall", 0.0)) > 0.0 and int(heat2.population_state["stats"].get("heating_shortfall_days", 0)) >= 1 and not heat2.population_causes(20).is_empty())


# ------------------------------------------------------------
# D2：同族婚配/出生/3 日成年/老年/异族负测
# ------------------------------------------------------------

func _test_d2_family_birth_growth() -> void:
	print("[D2 marriage/birth/growth]")
	var sim = _make(4)
	sim.day = 1
	sim.tod = 9.0
	var a = sim.persons[0]
	var b = sim.persons[1]
	var c = sim.persons[2]
	for p in [a, b, c]:
		p.age_days = 20.0
		p.life_stage = "adult"
		p.health = 100.0
		p.hunger = 30.0
		p.body_temp = 36.5
	# 跨族负测：b 改族为 fairy 后与人类 a 婚配必须拒绝；改回人类后可成婚。
	check("单户单身者可改族（测试前置）", bool(sim.set_person_race(b, "fairy").get("ok", false)))
	var xr: Dictionary = sim.population_marry(a, b)
	check("禁止跨族通婚（人类+妖精）", not bool(xr.get("ok", true)) and a.spouse_id == -1 and b.spouse_id == -1 and a.race_id == "human" and b.race_id == "fairy", str(xr))
	sim.set_person_race(b, "human")
	var mr: Dictionary = sim.population_marry(a, b)
	check("同族同聚落成年单身者婚配成功", bool(mr.get("ok", false)) and a.spouse_id == int(b.id) and b.spouse_id == int(a.id), str(mr))
	check("成家后拒绝改族（防跨族家庭）", not bool(sim.set_person_race(a, "orc").get("ok", true)))
	check("婚配后同户、只保留一套住房", int(a.household_id) == int(b.household_id) and a.home_id == b.home_id and sim.house_by_id.has(a.home_id), "hh a=%d b=%d home=%d/%d" % [a.household_id, b.household_id, a.home_id, b.home_id])
	var wife = b if b.sex == "female" else a
	var husband = a if b.sex == "female" else b
	wife.next_birth_at = sim.sim_time + 0.001
	wife.hunger = 30.0
	wife.health = 100.0
	_advance(sim, 30.0)
	var child = _find_child(sim, wife.id)
	check("同族婚配妊娠并出生（30s 内）", child != null and int(sim.population_state["counters"].get("births", 0)) >= 1, "births=%d"%int(sim.population_state["counters"].get("births", 0)))
	if child != null:
		check("出生信息：儿童/随母族/父母双全/同户有房", child.life_stage == "child" and child.race_id == wife.race_id and child.race_id == husband.race_id and child.parent_ids.has(int(wife.id)) and child.parent_ids.has(int(husband.id)) and int(child.household_id) == int(wife.household_id) and child.home_id != -1 and child.age_days < 1.0)
		check("父母 child_ids 与子女 parent_ids 对称", (wife.child_ids as Array).has(int(child.id)) and (husband.child_ids as Array).has(int(child.id)))
		# 3 游戏日成年（测试值）：2.99 日仍儿童，跨过 3 日后成年；成年后获得岗位。
		child.age_days = 2.98
		child.life_stage = "child"
		_pop_ticks(sim, 1, 1.0)
		var still_child: bool = child.life_stage == "child"
		child.age_days = 2.99
		_pop_ticks(sim, 1, 1.0)
		check("3 日成年阈值：2.98 日仍儿童→2.99+1s 跨 3 日成年", still_child and child.life_stage == "adult" and int(sim.population_state["counters"].get("adult_transitions", 0)) >= 1, "still_child=%s stage=%s" % [str(still_child), child.life_stage])
		check("成年后分配岗位", String(child.profession) != "" and Content.POP_JOB_DEFS.has(child.profession), child.profession)
	if child != null:
		check("出生写入生命史/事件与命名流", not sim.population_person_history(int(child.id), 20).is_empty())
	else:
		check("出生写入生命史/事件与命名流", false)
	# 老年阈值与寿命：人类 80 日 × 0.72 = 57.6 日进入老年。
	var life = _make(4)
	life.day = 1
	life.tod = 10.0
	var pl = life.persons[0]
	pl.inside = true
	pl.health = 100.0
	pl.hunger = 30.0
	pl.body_temp = 36.5
	pl.age_days = 57.59
	pl.life_stage = "adult"
	_pop_ticks(life, 1, 1.0)
	check("老年阈值（人类 57.6 日）", pl.life_stage == "elder" and int(life.population_state["counters"].get("elder_transitions", 0)) >= 1, "age=%f stage=%s" % [pl.age_days, pl.life_stage])
	# 人口随食物/住房/健康条件：饥饿超阈值时不妊娠；补足后进入妊娠。
	var nofood = _make(4)
	nofood.day = 1
	nofood.tod = 9.0
	var na = nofood.persons[0]
	var nb = nofood.persons[1]
	for q in [na, nb]:
		q.age_days = 20.0
		q.health = 100.0
		q.hunger = 30.0
	nofood.population_marry(na, nb)
	var nw = nb if nb.sex == "female" else na
	nw.next_birth_at = nofood.sim_time + 0.001
	nw.hunger = 90.0
	nw.health = 50.0
	_pop_ticks(nofood, 2, 1.0)
	check("健康不足/饥饿时不妊娠（生育意愿受条件约束）", nw.pregnant_until < 0.0)
	nw.hunger = 30.0
	nw.health = 100.0
	_advance(nofood, 2.0)
	check("条件恢复后进入妊娠", nw.pregnant_until > 0.0, "pregnant_until=%f" % nw.pregnant_until)
	# 住房条件：无房不妊娠/不进入妊娠（用固定 sim_time 单元式驱动 Pop tick，避免 v1 空屋认领干扰）。
	var hsim = _make(4)
	hsim.sim_time = 10.0
	var ha = hsim.persons[0]
	var hb = hsim.persons[1]
	for q in [ha, hb]:
		q.age_days = 20.0
		q.life_stage = "adult"
		q.health = 100.0
		q.hunger = 30.0
		q.body_temp = 36.5
	hsim.population_marry(ha, hb)
	var hw = hb if hb.sex == "female" else ha
	hw.next_birth_at = 9.9
	var hhh: Dictionary = hsim.population_state["households"][str(int(hw.household_id))]
	var hhouse: House = hsim.house_by_id.get(int(hhh.get("house_id", -1)))
	if hhouse != null:
		hhouse.owner_id = -1
	hhh["house_id"] = -1
	for q in [ha, hb]:
		q.home_id = -1
	_pop_ticks(hsim, 1, 1.0)
	var no_house_ok: bool = hw.pregnant_until < 0.0
	# 恢复住房（同一户）后再驱动：应可进入妊娠。
	if hhouse != null:
		hhouse.owner_id = int(hhh.get("head_id", ha.id))
		hhh["house_id"] = int(hhouse.id)
		for q in [ha, hb]:
			q.home_id = int(hhouse.id)
	_pop_ticks(hsim, 1, 1.0)
	check("住房条件：无房不妊娠，恢复住房后可妊娠", no_house_ok and hw.pregnant_until > 0.0, "pregnant_until=%f" % hw.pregnant_until)
	# 人口上限：达到上限时不妊娠；出现空缺后可妊娠。
	var capsim = _make(4, {"population_cap": 4})
	capsim.sim_time = 10.0
	var ca = capsim.persons[0]
	var cb = capsim.persons[1]
	for q in [ca, cb]:
		q.age_days = 20.0
		q.life_stage = "adult"
		q.health = 100.0
		q.hunger = 30.0
		q.body_temp = 36.5
	capsim.population_marry(ca, cb)
	var cw = cb if cb.sex == "female" else ca
	cw.next_birth_at = 9.9
	_pop_ticks(capsim, 1, 1.0)
	var cap_blocked: bool = cw.pregnant_until < 0.0
	var extra = capsim.persons[3]
	if extra.id == ca.id or extra.id == cb.id:
		extra = capsim.persons[2]
	capsim._kill_person(extra, "pop_frailty")
	_pop_ticks(capsim, 1, 1.0)
	check("人口上限：满员不妊娠，出现空缺后可妊娠", cap_blocked and cw.pregnant_until > 0.0, "blocked=%s preg=%f" % [str(cap_blocked), cw.pregnant_until])


func _find_child(sim, mother_id: int):
	for p in sim.persons:
		if p.alive and p.life_stage == "child" and (p.parent_ids as Array).has(int(mother_id)):
			return p
	return null


# ------------------------------------------------------------
# D2：继承/丧偶/孤儿/住房
# ------------------------------------------------------------

func _test_d2_inheritance_orphan() -> void:
	print("[D2 inheritance/widow/orphan]")
	var sim = _make(5)
	sim.day = 1
	sim.tod = 9.0
	var father = sim.persons[0]
	var mother = sim.persons[1]
	var other1 = sim.persons[2]
	var other2 = sim.persons[3]
	var other3 = sim.persons[4]
	for p in [father, mother, other1, other2, other3]:
		p.age_days = 20.0
		p.life_stage = "adult"
		p.health = 100.0
		p.hunger = 30.0
	sim.population_marry(father, mother)
	if father.sex == "female":
		var tmp = father
		father = mother
		mother = tmp
	mother.next_birth_at = sim.sim_time + 0.001
	mother.hunger = 30.0
	mother.health = 100.0
	_advance(sim, 30.0)
	var child = _find_child(sim, mother.id)
	check("继承测试前置：已出生一个孩子", child != null)
	if child == null:
		return
	var home_before: int = int(child.home_id)
	var house_before: House = sim.house_by_id.get(int(home_before))
	sim._kill_person(father, "pop_injury")
	check("丧偶：配偶清空、房屋归配偶、子女仍在原户", mother.spouse_id == -1 and house_before != null and house_before.owner_id == int(mother.id) and int(child.household_id) == int(mother.household_id) and int(child.home_id) == home_before)
	# 母亲去世：未成年子女继承房屋，并获同族合格监护人（不搬离继承住房）。
	sim._kill_person(mother, "pop_injury")
	var child_after: Dictionary = sim.population_person(child)
	check("孤儿监护：同族、有房、健康达标者担任监护人", child.alive and int(child.guardian_id) != -1 and sim.person_by_id.has(int(child.guardian_id)) and String(sim.person_by_id[int(child.guardian_id)].race_id) == child.race_id, str(child.guardian_id))
	check("房屋继承：未成年子女成为产权人/户主并保留住房", house_before != null and house_before.owner_id == int(child.id) and int(child.home_id) == home_before and child.household_id != 0)
	check("继承/丧偶/死亡写入生命史与 counters", int(sim.population_state["counters"].get("deaths", 0)) >= 2 and int(sim.population_state["counters"].get("orphan_guardianships", 0)) >= 1 and _hist_has(sim, child.id, "inherit_home") and _hist_has(sim, child.id, "guardian") and not child_after.is_empty(), str(sim.population_state["counters"]))
	# 配偶/子女引用一致性（在读档前就检查 verify_links 能通过）。
	var errs: Array[String] = []
	pop_graph_probe(sim, errs)
	check("户/配偶/亲子引用一致（validate_links 通过）", errs.is_empty(), "；".join(errs))
	# 住房分配/搬迁：整户迁移到另聚落（使用不同 seed 的 3 势力世界在下一测试覆盖）。
	check("空屋被释放（原配偶去世后其旧房无主）", _empty_house_count(sim) >= 1)
	# 监护人去世：未成年改派同族合格监护人，避免悬空/跨族引用。
	var old_gid: int = int(child.guardian_id)
	var old_gp = sim.person_by_id.get(old_gid)
	if old_gp != null:
		sim._kill_person(old_gp, "pop_injury")
		var new_gid: int = int(child.guardian_id)
		var new_gp = sim.person_by_id.get(new_gid) if new_gid != -1 else null
		check("原监护人去世：未成年改派同族监护人（无悬空/跨族）", new_gid != old_gid and (new_gid == -1 or (new_gp != null and new_gp.alive and new_gp.race_id == child.race_id)))


func pop_graph_probe(sim, errs: Array[String]) -> void:
	var persons_by_id: Dictionary = {}
	for p in sim.persons:
		persons_by_id[int(p.id)] = p
	# 仅在测试中复制归档结构；直接调用 PopSystems 静态校验。
	var PopRef = load("res://scripts/sim/population_systems.gd")
	PopRef.validate_links(persons_by_id, sim.population_state["households"], errs)


func _hist_has(sim, pid: int, kind: String) -> bool:
	for h in sim.population_person_history(int(pid), 20):
		if String(h.get("kind", "")) == kind:
			return true
	return false


func _empty_house_count(sim) -> int:
	var n: int = 0
	for h in sim.houses:
		if h.owner_id == -1:
			n += 1
	return n


# ------------------------------------------------------------
# D3：生产链/技能/搬运/缺料缺工/无树/生态工作
# ------------------------------------------------------------

func _test_d3_chain_and_blocking() -> void:
	print("[D3 work/chain/blocking]")
	# 3 人：woodcutter → carpenter → toolmaker（首 3 个岗位各 1 人），60s 内跑通链。
	var sim = _make(3)
	var emp: Dictionary = sim.population_employment(1)
	check("3 人岗位：伐木/木匠/工具匠各 1 人", int(emp["jobs"]["woodcutter"].get("staffed", 0)) == 1 and int(emp["jobs"]["carpenter"].get("staffed", 0)) == 1 and int(emp["jobs"]["toolmaker"].get("staffed", 0)) == 1, str(emp.get("unassigned", [])))
	var before_skills: Dictionary = {}
	for p in sim.persons:
		before_skills[int(p.id)] = float(p.skills.get("crafting", 1.0))
	_advance(sim, 60.0)
	var st: Dictionary = sim.population_state["stats"]
	var items: Dictionary = sim.population_stock(1)["items"]
	check("搬运：伐木并入库（wood_gathered/wood_delivered > 0）", float(st.get("wood_gathered", 0.0)) > 0.0 and float(st.get("wood_delivered", 0.0)) > 0.0, str(st))
	check("生产链：木材→木板→工具均产出", int(items.get("plank", 0)) > 0 and int(items.get("tool", 0)) > 0 and int(st.get("planks_made", 0)) > 0 and int(st.get("tools_made", 0)) > 0, str(items))
	check("技能成长：实际工作者技能 > 1.0", int(st.get("work_batches", 0)) > 0 and _any_skill_grew(sim, before_skills))
	check("岗位/工效/工作点只读可读", emp.has("jobs") and float(emp["jobs"]["carpenter"]["workers"][0].get("efficiency", 0.0)) > 0.0 and String(emp["jobs"]["carpenter"].get("workplace", "")) == "home" and bool(sim.population_work_status(sim.persons[0]).has("job_name")))
	check("Pop 生产期间 Eco 账本仍守恒", bool(sim.ecology_ledger_check().get("ok", false)))
	# 缺料：只有木匠且无木料/无伐木工 → 停工原因可解释；同时出现岗位空缺（缺工）。
	var b = _make(2)
	var w0: int = int(b.default_settlement().wood)
	b.default_settlement().wood = 0
	var p_wc = null
	var p_car = null
	for p in b.persons:
		if p.profession == "woodcutter":
			p_wc = p
		elif p.profession == "carpenter":
			p_car = p
	check("缺料测试前置：初始木匠/伐木工已分配", p_wc != null and p_car != null and w0 > 0)
	if p_wc != null:
		sim_assign(b, p_wc, "scholar")
	_advance(b, 12.0)
	var be: Dictionary = b.population_employment(1)
	var blocked: Array = be.get("blocked", [])
	var cmp_reason: String = ""
	for e in blocked:
		if int(e.get("person_id", -1)) == int(p_car.id):
			cmp_reason = String(e.get("reason", ""))
	check("缺料停工：木匠可解释停工且原因含“缺木材”", p_car != null and String(p_car.work_blocked).find("缺木材") != -1 and cmp_reason.find("缺木材") != -1, cmp_reason + " / " + (p_car.work_blocked if p_car != null else ""))
	check("缺工：伐木工岗位空缺（target>0, staffed=0）且无木板产出", int(be["jobs"]["woodcutter"].get("open", 0)) >= 1 and int(b.population_stock(1)["items"].get("plank", 0)) == 0, str(be["jobs"]["woodcutter"]))
	check("停工事件进入 causes/生命史", _causes_kind(b, "work_blocked") and _hist_has(b, p_car.id, "work_blocked"))
	# 无树：边界不崩，伐木工给出原因并重试。
	var nt = _make(1)
	for y in range(nt.rows):
		for x in range(nt.cols):
			nt.world[y][x].wood_left = 0
			nt.world[y][x].wood_cap = 0
	_advance(nt, 6.0)
	var ntp = nt.persons[0]
	check("无树：伐木工停工并解释“没有可采伐的树木”", ntp.alive and String(ntp.work_blocked).find("树木") != -1, str(ntp.work_blocked))
	# Eco C4 工作：20 人世界 40s 内渔猎/养殖至少一种成功；raise 不直接增加聚落食物。
	var eco = _make(20)
	_advance(eco, 40.0)
	var es: Dictionary = eco.population_state["stats"]
	var eco_any: bool = float(es.get("eco_work_hunt", 0.0)) > 0.0 or float(es.get("eco_work_fish", 0.0)) > 0.0 or float(es.get("eco_work_raise", 0.0)) > 0.0
	check("C4 工作接口：渔猎/养殖至少一类成功", eco_any, str(es))
	check("Eco 账本/C4 工作后守恒", bool(eco.ecology_ledger_check().get("ok", false)))
	check("生态工作无预留但失败可重试（有 blocked 事件或成功）", eco_any and not eco.population_employment(1).is_empty())


func sim_assign(sim, p, job: String) -> void:
	sim.population_assign_job(p, job)


func _any_skill_grew(sim, before: Dictionary) -> bool:
	for p in sim.persons:
		var lvl: float = float(p.skills.get("crafting", 1.0))
		if lvl > float(before.get(int(p.id), 1.0)) + 0.0001:
			return true
	return false


func _causes_kind(sim, kind: String) -> bool:
	for c in sim.population_causes(120):
		if String(c.get("kind", "")) == kind:
			return true
	return false


func _test_e2_races() -> void:
	print("[E2 race differences]")
	var races: Array = ["human", "fairy", "orc"]
	var hunger_avg: Dictionary = {}
	var energy_avg: Dictionary = {}
	var research: Dictionary = {}
	var speed_avg: Dictionary = {}
	var forest_mult: Dictionary = {}
	for rid in races:
		var sim = _make(6, {"race_mix": {rid: 1.0}})
		check("E2 %s 族分配生效" % rid, sim.settlement_race_counts(1).get(rid, 0) == 6, str(sim.settlement_race_counts(1)))
		# 饥饿/精力：同起点、6s 白天，不进食/不睡眠。
		sim.day = 1
		sim.tod = 9.0
		for p in sim.persons:
			p.hunger = 20.0
			p.energy = 80.0
			p.health = 100.0
			p.body_temp = 36.5
			sim.population_assign_job(p, "")
		_advance(sim, 6.0)
		var hsum: float = 0.0
		var esum: float = 0.0
		for p in sim.persons:
			hsum += p.hunger
			esum += p.energy
		hunger_avg[rid] = hsum / float(sim.persons.size())
		energy_avg[rid] = esum / float(sim.persons.size())
		# 工作速度：全体木匠、同一块草地；比较平均值。
		var tile: Vector2i = _find_region_terrain_tile(sim, 0, "grass")
		if tile.x < 0:
			tile = _center_tile(sim, 0)
		for p in sim.persons:
			p.px = float(tile.x) * Sim.TILE + Sim.TILE * 0.5
			p.py = float(tile.y) * Sim.TILE + Sim.TILE * 0.5
			sim.population_assign_job(p, "carpenter")
		var emp: Dictionary = sim.population_employment(1)
		var ssum: float = 0.0
		for w in emp["jobs"]["carpenter"]["workers"]:
			ssum += float(w.get("efficiency", 0.0))
		speed_avg[rid] = ssum / float(maxi(1, emp["jobs"]["carpenter"]["workers"].size()))
		# 研究速率：全体学者，看 race summary。
		var forest_tile: Vector2i = _find_region_terrain_tile(sim, 1, "forest")
		if forest_tile.x < 0:
			forest_tile = _find_terrain_tile(sim, "forest")
		if forest_tile.x >= 0:
			for p in sim.persons:
				p.px = float(forest_tile.x) * Sim.TILE + Sim.TILE * 0.5
				p.py = float(forest_tile.y) * Sim.TILE + Sim.TILE * 0.5
		for p in sim.persons:
			sim.population_assign_job(p, "scholar")
		var rs: Dictionary = sim.population_race_summary(1).get(rid, {})
		research[rid] = float(rs.get("research_per_second", 0.0))
		# 森林地形亲和（读档案 race_effects；实际用于 advance_path）。
		var ftile: Vector2i = _find_region_terrain_tile(sim, 1, "forest")
		if ftile.x < 0:
			ftile = _find_terrain_tile(sim, "forest")
		if ftile.x >= 0:
			for p in sim.persons:
				p.px = float(ftile.x) * Sim.TILE + Sim.TILE * 0.5
				p.py = float(ftile.y) * Sim.TILE + Sim.TILE * 0.5
			forest_mult[rid] = float(sim.population_person(sim.persons[0]).get("race_effects", {}).get("terrain_mult_now", 0.0))
		# 寿命/老年差异：50 日时 orc 已老年，人类/妖精仍成年。
		var pl = sim.persons[0]
		pl.age_days = 50.0
		pl.life_stage = "adult"
		pl.inside = true
		pl.health = 100.0
		pl.hunger = 30.0
		pl.body_temp = 36.5
		_pop_ticks(sim, 1, 1.0)
		if rid == "orc":
			check("E2 orc 50 日进入老年（寿命 60）", pl.life_stage == "elder" and pl.alive)
		else:
			check("E2 %s 50 日仍成年（寿命 80/130）" % rid, pl.life_stage == "adult" and pl.alive)
	check("E2 食量：6s 饥饿增量 orc > human > fairy", hunger_avg["orc"] > hunger_avg["human"] + 0.5 and hunger_avg["human"] > hunger_avg["fairy"] + 0.5, str(hunger_avg))
	check("E2 精力消耗：orc 更快 > human > fairy", energy_avg["orc"] < energy_avg["human"] - 0.15 and energy_avg["human"] < energy_avg["fairy"] - 0.15, str(energy_avg))
	check("E2 工效差异（木匠/草地）且非全等", absf(speed_avg["orc"] - speed_avg["fairy"]) > 0.03 and speed_avg["human"] > speed_avg["fairy"] and speed_avg["orc"] > speed_avg["fairy"], str(speed_avg))
	check("E2 研究亲和差异：fairy > human > orc（同条件学者）", research["fairy"] > research["human"] + 0.002 and research["human"] > research["orc"] + 0.002, str(research))
	check("E2 地形移动亲和：forest 下 fairy 1.2 / human 1.0 / orc 0.9", is_equal_approx(float(forest_mult.get("fairy", 0.0)), 1.2) and is_equal_approx(float(forest_mult.get("human", 0.0)), 1.0) and is_equal_approx(float(forest_mult.get("orc", 0.0)), 0.9), str(forest_mult))
	# 展示用倾向（不做冲突行为）：aggression 数据驱动可读。
	var mix = _make(12, {"race_mix": {"human": 0.4, "fairy": 0.2, "orc": 0.4}})
	var rs_all: Dictionary = mix.population_race_summary(1)
	check("E2 race_summary 暴露三族数据/倾向（仅展示）", rs_all.has("human") and rs_all.has("fairy") and rs_all.has("orc") and float(rs_all["orc"].get("aggression", 0.0)) > float(rs_all["fairy"].get("aggression", 0.0)) and rs_all["orc"].has("conflict_tendency"))
	# 混合聚居自动婚配也必须同族（无跨族配偶）。
	var mix2 = _make(16, {"race_mix": {"human": 0.5, "fairy": 0.25, "orc": 0.25}, "auto_marry": true})
	_advance(mix2, 2.0)
	var cross_spouse: int = 0
	for p in mix2.persons:
		if p.spouse_id != -1:
			var sp = mix2.person_by_id.get(int(p.spouse_id))
			if sp == null or sp.race_id != p.race_id:
				cross_spouse += 1
	check("混合聚居自动婚配：无跨族配偶/无混血", cross_spouse == 0 and int(mix2.population_state["counters"].get("marriages", 0)) > 0)


func _find_terrain_tile(sim, terrain: String) -> Vector2i:
	for y in range(sim.rows):
		for x in range(sim.cols):
			if String(sim.world[y][x].terrain) == terrain:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _find_region_terrain_tile(sim, ridx: int, terrain: String) -> Vector2i:
	var r: Dictionary = sim.get_region(ridx)
	for y in range(int(r["y0"]), int(r["y1"]) + 1):
		for x in range(int(r["x0"]), int(r["x1"]) + 1):
			if String(sim.world[y][x].terrain) == terrain:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _test_e2_reproduction() -> void:
	print("[E2 reproduction rate]")
	for rid in ["human", "fairy", "orc"]:
		var sim = _make(2, {"race_mix": {rid: 1.0}})
		var a = sim.persons[0]
		var b = sim.persons[1]
		for p in [a, b]:
			p.age_days = 20.0
			p.life_stage = "adult"
			p.health = 100.0
			p.hunger = 30.0
			p.body_temp = 36.5
		sim.population_marry(a, b)
		var w = b if b.sex == "female" else a
		w.next_birth_at = sim.sim_time + 0.001
		var guard: int = 0
		while int(sim.population_state["counters"].get("births", 0)) == 0 and guard < 2600:
			sim.simulate(Sim.SIM_STEP)
			guard += 1
		var birth_sim: float = -1.0
		for c in sim.population_causes(120):
			if String(c.get("kind", "")) == "birth" and int(c.get("data", {}).get("mother_id", -1)) == int(w.id):
				birth_sim = float(c.get("sim_time", -1.0))
				break
		var interval: float = 2.0 * 72.0 / float(Content.race_def(rid).get("physiology", {}).get("reproduction_rate", 1.0))
		var actual: float = w.next_birth_at - birth_sim
		check("E2 生育率：%s 下一胎间隔≈%.1fs（出生 %s）" % [rid, interval, str(birth_sim > 0.0)], birth_sim > 0.0 and absf(actual - interval) < 0.05, "actual=%.3f expect=%.3f" % [actual, interval])


# ------------------------------------------------------------
# 1–3 势力/聚落：归属、种族、独立岗位/库存、整户搬迁
# ------------------------------------------------------------

func _test_polities_and_migration() -> void:
	print("[polities/migration]")
	var sim = _make(24, {"polities": 3, "auto_marry": true})
	_advance(sim, 12.0)
	var ov: Dictionary = sim.population_overview()
	check("3 势力/3 聚落容器建立", sim.faction_count() == 3 and sim.settlement_count() == 3, "f=%d s=%d" % [sim.faction_count(), sim.settlement_count()])
	check("3 势力：三族分别归属且人数 8/8/8", int(sim.settlement_race_counts(1).get("human", 0)) == 8 and int(sim.settlement_race_counts(2).get("fairy", 0)) == 8 and int(sim.settlement_race_counts(3).get("orc", 0)) == 8, "r1=%s r2=%s r3=%s" % [str(sim.settlement_race_counts(1)), str(sim.settlement_race_counts(2)), str(sim.settlement_race_counts(3))])
	check("区域领土：每势力 2 区且无重复", _region_claims_ok(sim))
	check("每体 tick/需求/岗位/库存独立：三聚落均有 tick 与 targets", int(sim.population_state["tick_count"]) > 0 and int(ov["by_settlement"]["1"]["population"]) == 8 and int(ov["by_settlement"]["2"]["population"]) == 8 and int(ov["by_settlement"]["3"]["population"]) == 8 and int(ov["by_settlement"]["2"]["employment"]["jobs"]["woodcutter"].get("target", 0)) > 0)
	# 无跨族通婚/混血（3 势力同族聚居）与户/房归属。
	var cross: bool = false
	for p in sim.persons:
		var hh: Dictionary = sim.population_household(int(p.household_id))
		if p.spouse_id != -1:
			var sp = sim.person_by_id.get(int(p.spouse_id))
			if sp == null or sp.race_id != p.race_id:
				cross = true
		if int(p.settlement_id) != int(hh.get("settlement_id", -1)):
			cross = true
		var h: House = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
		if h != null and (int(h.settlement_id) != int(p.settlement_id) or int(h.faction_id) != int(p.faction_id)):
			cross = true
	check("归属一致/无跨族配偶/无人在 A 家在 B", not cross)
	check("各聚落库存独立可读（木/石/铁+Pop stock）", sim.population_stock(1).has("items") and sim.population_stock(2).has("raw") and sim.population_stock(3).has("raw") and sim.ecology_ledger_check().get("ok", false))
	var caps: Dictionary = sim.population_overview().get("caps", {})
	check("多聚落人口上限按初始人口分区且总和=500", int(caps.get("1", 0)) + int(caps.get("2", 0)) + int(caps.get("3", 0)) == 500 and int(caps.get("1", 0)) >= 167 and int(caps.get("2", 0)) >= 167 and int(caps.get("3", 0)) >= 166, str(caps))
	# 整户搬迁：sid2 的一个户 → sid1；全部成员/房屋/归属一致，旧房释放、目标空屋入住。
	var head = null
	for p in sim.persons:
		if p.alive and int(p.settlement_id) == 2 and int(p.household_id) != 0:
			head = p
			break
	check("搬迁测试前置：存在 sid2 居民", head != null)
	if head == null:
		return
	var hid: int = int(head.household_id)
	var hh0: Dictionary = sim.population_household(hid)
	var member_ids: Array = (hh0.get("member_ids", []) as Array).duplicate()
	var old_house_id: int = int(hh0.get("house_id", -1))
	var mr: Dictionary = sim.assign_person_to_settlement(head, 1)
	check("assign_person_to_settlement 在 Pop 下整户搬迁", bool(mr.get("ok", false)) and int(mr.get("moved", 0)) == member_ids.size(), str(mr))
	var ok_after: bool = true
	for mid in member_ids:
		var mp = sim.person_by_id.get(int(mid))
		if mp == null or int(mp.settlement_id) != 1 or int(mp.faction_id) != 1 or int(mp.household_id) != hid:
			ok_after = false
		var mh: House = sim.house_by_id.get(mp.home_id) if mp != null and mp.home_id != -1 else null
		if mh == null or int(mh.settlement_id) != 1 or int(mh.owner_id) == -1:
			ok_after = false
	check("整户搬迁：成员/聚落/户/住房全部更新且无悬空", ok_after and sim.house_by_id.has(int(head.home_id)) and old_house_id != int(head.home_id), "old=%d new=%d" % [old_house_id, int(head.home_id)])
	var old_h: House = sim.house_by_id.get(old_house_id) if old_house_id != -1 else null
	check("旧房释放回 sid2 空屋池", old_h == null or (old_h.owner_id == -1 and int(old_h.settlement_id) == 2), "old owner=%d" % (old_h.owner_id if old_h != null else -99))
	check("搬迁写入 migration 事件/生命史", int(sim.population_state["counters"].get("migrations", 0)) >= 1 and _hist_has(sim, head.id, "migration") and _causes_kind(sim, "migration") and sim.population_overview()["by_settlement"]["1"]["population"] == 8 + member_ids.size())
	# 多势力/分区 cap/搬迁后的存档 round-trip。
	var doc3: Dictionary = sim.to_save_dict()
	var reader3 = Sim.new()
	var lr3: Dictionary = reader3.load_from_save_dict(doc3)
	check("多势力/迁移后 v4 Pop 读档成功且签名一致", bool(lr3.get("ok", false)) and reader3.is_population_enabled() and reader3.faction_count() == 3 and reader3.settlement_count() == 3 and _sig(reader3) == _sig(sim), str(lr3))


func _region_claims_ok(sim) -> bool:
	var seen: Dictionary = {}
	for fid in sim.factions.keys():
		for r in sim.factions[fid].region_ids:
			if seen.has(int(r)):
				return false
			seen[int(r)] = true
	return seen.size() == sim.region_count() and sim.factions.size() == 3


# ------------------------------------------------------------
# 确定性 / 存档 v4 / 坏档不污染 / 旧 v4 兼容
# ------------------------------------------------------------

func _test_pop_food_reserve_and_spread() -> void:
	print("[Pop food reserve / spread]")
	# 默认 500 夹具的初始性别按区域奇偶分布；自动婚配应把新婚户均衡留在各区域住房，
	# 否则半数区域（及其浆果/野羊/鱼）被闲置。
	var sim = _make(60, {"polities": 3, "auto_marry": true})
	var per_region: Dictionary = {}
	for p in sim.persons:
		var ridx: int = sim.region_at_point(p.px, p.py)
		per_region[ridx] = int(per_region.get(ridx, 0)) + 1
	var spread_ok: bool = true
	for r in range(6):
		if int(per_region.get(r, 0)) <= 0:
			spread_ok = false
	check("自动婚配后人口仍分布于 6 区（不空置半数区域）", spread_ok, str(per_region))
	var all_cross: bool = true
	var claimed: Dictionary = {}
	for sid in sim.settlements.keys():
		if int(sim.settlements[sid].region_id) != -1:
			all_cross = false
	for fid in sim.factions.keys():
		for r2 in sim.factions[fid].region_ids:
			claimed[int(r2)] = true
	check("多势力聚落跨区(region=-1)且三势力领土覆盖 6 区", all_cross and claimed.size() == 6, str(claimed))
	# 采集者：采浆果入库；浆果库计入食物安全并可就近食用。
	var f = _make(3)
	f.day = 1
	f.tod = 10.0
	for p2 in f.persons:
		p2.hunger = 30.0
		p2.health = 100.0
		p2.inside = false
	var forager = null
	for p3 in f.persons:
		if p3.profession == "woodcutter":
			forager = p3
			break
	check("采集测试前置：存在可改派的伐木工", forager != null)
	if forager != null:
		sim_assign(f, forager, "forager")
		_advance(f, 20.0)
		var fs: Dictionary = f.population_food_security(1)
		var stock_b: int = int(f.population_stock(1)["items"].get("berries", 0))
		check("采集者：浆果入库（berries_foraged>0，食物安全计入 stock）", float(f.population_state["stats"].get("berries_foraged", 0.0)) > 0.0 and int(fs.get("components", {}).get("berries_stocked", -1)) == stock_b and stock_b >= 0, "stock=%d stats=%s" % [stock_b, str(f.population_state["stats"].get("berries_foraged", 0.0))])
	# 储藏浆果进食：优先于 Eco 动物食物，库存-1、饥饿下降。
	var b = _make(4)
	b.day = 1
	b.tod = 50.0
	b.population_state["stock"]["1"]["berries"] = 2
	var pb = b.persons[0]
	pb.inside = true
	pb.hunger = 95.0
	pb.energy = 80.0
	pb.health = 100.0
	pb.body_temp = 36.5
	pb.think_timer = 0.0
	_advance(b, 4.0)
	check("储藏浆果进食：库存−1、饥饿下降、计数", int(b.population_state["stock"]["1"]["berries"]) == 1 and pb.hunger < 80.0 and int(b.population_state["counters"].get("berry_stock_consumed", 0)) >= 1, "berries=%d hunger=%f" % [int(b.population_state["stock"]["1"]["berries"]), pb.hunger])
	# 采集者/储藏浆果参与存档 round-trip。
	var doc: Dictionary = f.to_save_dict()
	var rd = Sim.new()
	var lr: Dictionary = rd.load_from_save_dict(doc)
	check("采集者/浆果库存档 round-trip 签名一致", bool(lr.get("ok", false)) and _sig(rd) == _sig(f), str(lr))


func _test_save_determinism() -> void:
	print("[save/determinism]")
	var a = _make(20, {"auto_marry": true})
	var b = _make(20, {"auto_marry": true})
	_advance(a, 40.0)
	_advance(b, 40.0)
	check("同种子/同操作序列 40s 签名一致", _sig(a) == _sig(b))
	var c = _make(20, {"auto_marry": true, "seed": 77})
	_advance(c, 5.0)
	check("不同种子初始/模拟状态不同", _sig(a) != _sig(c))
	var doc: Dictionary = a.to_save_dict()
	check("v4 + ecology + population + 命名流", int(doc.get("version", -1)) == 4 and doc.has("ecology") and doc.has("population") and int(doc["world_config"].get("population_systems", 0)) == 1 and doc["rng"]["streams"].has("population") and doc["rng"]["streams"].has("lifecycle"))
	check("v4 persons 均含 pop 块", (doc["persons"] as Array).size() > 0 and doc["persons"][0].has("pop") and doc["world_config"].get("ecology", false) == true)
	var a2 = Sim.new()
	var lr: Dictionary = a2.load_from_save_dict(doc)
	check("v4 Pop 内存读档成功/系统 12/Pop 启用", bool(lr.get("ok", false)) and a2.is_population_enabled() and a2.is_ecology_enabled() and a2.system_count() == 12, str(lr))
	check("读档后即时签名逐字节一致", bool(lr.get("ok", false)) and _sig(a2) == _sig(a))
	_advance(a, 15.0)
	_advance(a2, 15.0)
	check("读档后续跑 15s 签名一致/账本守恒", _sig(a) == _sig(a2) and bool(a2.ecology_ledger_check().get("ok", false)))
	var wr: Dictionary = a.save_game(SAVE_POP)
	var a3 = Sim.new()
	var lr3: Dictionary = a3.load_game(SAVE_POP)
	check("v4 Pop 文件存档/读档成功且签名一致", bool(wr.get("ok", false)) and bool(lr3.get("ok", false)) and _sig(a3) == _sig(a), str(lr3))
	_cleanup(SAVE_POP)
	# 坏档拒绝且不污染当前状态。
	var base = _make(12)
	_advance(base, 5.0)
	var base_sig: String = _sig(base)
	var bad_house: Dictionary = doc.duplicate(true)
	bad_house["population"]["households"]["1"]["member_ids"].append(999999)
	check("坏档：户成员未知个体被拒绝", not bool(base.load_from_save_dict(bad_house).get("ok", true)))
	var bad_stock: Dictionary = doc.duplicate(true)
	bad_stock["population"]["stock"]["1"]["plank"] = -1
	check("坏档：负库存被拒绝", not bool(base.load_from_save_dict(bad_stock).get("ok", true)))
	var bad_job: Dictionary = doc.duplicate(true)
	bad_job["persons"][0]["pop"]["profession"] = "dragon_tamer"
	check("坏档：未知岗位被拒绝", not bool(base.load_from_save_dict(bad_job).get("ok", true)))
	var bad_missing: Dictionary = doc.duplicate(true)
	bad_missing.erase("population")
	check("world_config 标 Pop 但缺 population 块被拒绝", not bool(base.load_from_save_dict(bad_missing).get("ok", true)))
	var bad_cross: Dictionary = doc.duplicate(true)
	bad_cross["persons"][0]["race_id"] = "orc"
	check("坏档：跨族配偶/归属校验被拒绝", not bool(base.load_from_save_dict(bad_cross).get("ok", true)))
	check("多次坏档不污染当前状态/仍可继续", _sig(base) == base_sig and base.is_population_enabled() and bool(base.ecology_ledger_check().get("ok", false)))
	# 旧 v4（Eco-only，无 population 块）仍可读；Pop 关闭、系统 11。
	var eco = Sim.new()
	eco.configure_big_world({"seed": 4242, "population": 12, "ecology": true})
	_advance(eco, 2.0)
	var eco_doc: Dictionary = eco.to_save_dict()
	var old_reader = _make(4)
	var lr4: Dictionary = old_reader.load_from_save_dict(eco_doc)
	check("旧 v4 无 population 兼容：读入后 Pop 关闭/系统 11/签名一致", bool(lr4.get("ok", false)) and not old_reader.is_population_enabled() and old_reader.is_ecology_enabled() and old_reader.system_count() == 11 and _sig(old_reader) == _sig(eco), str(lr4))
	# v4 缺 ecology 仍拒绝（Eco 冻结契约）。
	var no_eco: Dictionary = eco_doc.duplicate(true)
	no_eco.erase("ecology")
	compat_probe(base, no_eco, "v4 缺 ecology 仍拒绝")


func compat_probe(sim, bad: Dictionary, label: String) -> void:
	var r: Dictionary = sim.load_from_save_dict(bad)
	check(label, not bool(r.get("ok", true)) and (String(r.get("reason", "")).find("高于") != -1 or String(r.get("reason", "")).find("ecology") != -1), String(r.get("reason", "")))


# ------------------------------------------------------------
# 边界 / E-R2-2 清地 / E-R2-6 死亡携带物
# ------------------------------------------------------------

func _test_boundaries_and_er2() -> void:
	print("[boundaries/ER2]")
	# 无岗位/无食物（全图浆果与 Eco 食物耗尽）不崩；仍能 tick。
	var empty_world = _make(0)
	_advance(empty_world, 2.0)
	check("0 人口边界：tick/系统正常", empty_world.is_population_enabled() and empty_world.system_count() == 12 and empty_world.population_overview()["population"] == 0)
	var nofood = _make(4)
	for y in range(nofood.rows):
		for x in range(nofood.cols):
			nofood.world[y][x].berries = 0
			nofood.world[y][x].berry_cap = 0
	nofood.ecology_consume_food(1, 100000.0)
	nofood.day = 30
	nofood.tod = 10.0
	_advance(nofood, 6.0)
	check("无食物边界：不崩且食物安全为 false", nofood.is_population_enabled() and not bool(nofood.population_food_security(1).get("ok", true)) and nofood.persons.size() == 4)
	# 无房边界：无房者仍可被 tick/尝试找房，不崩。
	var homeless = _make(4)
	var ph = homeless.persons[0]
	ph.home_id = -1
	# 保留户（无房）状态，但把原房屋置空；让 v1 空屋认领/自建逻辑运行。
	for h in homeless.houses:
		if int(h.owner_id) == int(ph.id):
			h.owner_id = -1
	var hh: Dictionary = homeless.population_household(int(ph.household_id))
	if not hh.is_empty():
		homeless.population_state["households"][str(int(hh["id"]))]["house_id"] = -1
	_advance(homeless, 6.0)
	check("无房边界：个体存活且无归属/索引越界（住房可恢复）", ph.alive and homeless.person_by_id.has(int(ph.id)) and bool(homeless.ecology_ledger_check().get("ok", false)))
	# E-R2-6：死亡携带物退回本聚落（不丢池、不改归属）。
	var er6 = _make(4)
	er6.set_paused(true)
	var pd = er6.persons[0]
	var s = er6.default_settlement()
	var wood0: int = int(s.wood)
	var stone0: int = int(s.stone)
	var iron0: int = int(s.iron)
	pd.held_wood = 2
	pd.held_stone = 1
	pd.held_iron = 1
	er6._kill_person(pd, "pop_old_age")
	check("E-R2-6 死亡携带物退回本聚落木/石/铁", int(s.wood) == wood0 + 2 and int(s.stone) == stone0 + 1 and int(s.iron) == iron0 + 1 and float(er6.population_state["stats"].get("inherited_wood", 0.0)) >= 2.0)
	check("E-R2-6 死亡后账本仍守恒", bool(er6.ecology_ledger_check().get("ok", false)))
	# E-R2-2：蓝图落位实际清除立木/浆果时按 disturbance 入账，不误记 harvest。
	var blue = Sim.new()
	blue.configure_big_world({"seed": SEED, "population": 0, "ecology": true, "ecology_hz": 1.0})
	_advance(blue, 1.0)
	var spot: Dictionary = _find_clear_spot(blue)
	check("清地测试前置：找到可放蓝图的森林/浆果区", not spot.is_empty())
	if not spot.is_empty():
		var acct0: Dictionary = blue.ecology_resource_account("wood")
		var berr0: Dictionary = blue.ecology_resource_account("berries")
		var w0: float = float(acct0.get("sinks", {}).get("disturbance", 0.0))
		var b0: float = float(berr0.get("sinks", {}).get("disturbance", 0.0))
		var h0: float = float(acct0.get("flows", {}).get("harvest", 0.0))
		var r: Dictionary = blue.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]), "house")
		var acct1: Dictionary = blue.ecology_resource_account("wood")
		var berr1: Dictionary = blue.ecology_resource_account("berries")
		check("E-R2-2 蓝图落位成功", bool(r.get("ok", false)), str(r))
		check("E-R2-2 清地立木/浆果记 disturbance（非 harvest）", float(acct1.get("sinks", {}).get("disturbance", 0.0)) >= w0 + float(spot["wood"]) - 0.001 and float(berr1.get("sinks", {}).get("disturbance", 0.0)) >= b0 + float(spot["berries"]) - 0.001 and absf(float(acct1.get("flows", {}).get("harvest", 0.0)) - h0) < 0.001, "wood %f->%f berries %f->%f harvest %f->%f" % [w0, float(acct1.get("sinks", {}).get("disturbance", 0.0)), b0, float(berr1.get("sinks", {}).get("disturbance", 0.0)), h0, float(acct1.get("flows", {}).get("harvest", 0.0))])
		_advance(blue, 1.5)
		check("E-R2-2 清地后下一 tick 账本仍守恒", bool(blue.ecology_ledger_check().get("ok", false)))


func _find_clear_spot(sim) -> Dictionary:
	for hy in range(0, sim.rows - 3):
		for hx in range(0, sim.cols - 3):
			var w: int = 0
			var b: int = 0
			for yy in range(hy, hy + 3):
				for xx in range(hx, hx + 3):
					var t = sim.world[yy][xx]
					w += int(t.wood_left)
					b += int(t.berries)
			if w <= 0:
				continue
			# 门前 1 格需可走；is_porch_or_work 会在 can_place_house 中检查。
			if not bool(sim.can_place_house(hx, hy, "house").get("ok", false)):
				continue
			return {"cx": hx + 1, "cy": hy + 1, "wood": w, "berries": b}
	return {}
