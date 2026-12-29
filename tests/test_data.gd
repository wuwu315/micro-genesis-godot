extends SceneTree
## P0-Data E1 自动测试（headless）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_data.gd
##
## 覆盖：data/races.json（human/fairy/orc）加载/字段/默认值、schema 校验负例、
## Content/Sim 访问器与镜像、Person.race_id 默认 human、多族成员/势力种族计数、
## “无种族行为”断言、种族状态存档 round-trip。

const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Save = preload("res://scripts/sim/save.gd")
const RaceModule = preload("res://scripts/sim/race.gd")

const SAVE_RACE := "user://p0_data_test_race.json"

var passed := 0
var failed := 0
var fail_names: Array[String] = []


func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("  PASS  ", name)
	else:
		failed += 1
		fail_names.append(name)
		print("  FAIL  ", name, (" | " + extra) if extra != "" else "")


func _advance(sim, seconds: float) -> void:
	var steps := int(round(seconds / Sim.SIM_STEP))
	for i in range(steps):
		sim.simulate(Sim.SIM_STEP)


func _cleanup(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if FileAccess.file_exists(path + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))


func _read_json(path: String) -> Variant:
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _init() -> void:
	_test_content()
	_test_members()
	_test_no_behavior()
	_test_validation()
	_test_save()
	print("DATA_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	_cleanup(SAVE_RACE)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------
# races.json 内容与访问器
# ------------------------------------------------------------

func _test_content() -> void:
	print("[races content]")
	check("内容注册表无错误（含 races.json）", Content.is_loaded() and Content.get_errors().is_empty(), str(Content.get_errors()))
	check("races 顺序 human/fairy/orc", Content.RACE_ORDER == ["human", "fairy", "orc"] and Content.RACE_DEFS.size() == 3)
	check("races 默认种族 human", Content.RACE_DEFAULT == "human" and Content.default_race_id() == "human")
	check("Sim 镜像 RACE_ORDER/RACE_DEFS/RACE_DEFAULT", Sim.RACE_ORDER == Content.RACE_ORDER and Sim.RACE_DEFS == Content.RACE_DEFS and Sim.RACE_DEFAULT == "human")
	check("Content 访问器", Content.has_race("human") and Content.has_race("fairy") and Content.has_race("orc") and not Content.has_race("dragon")
		and Content.race_name("human") == "人类" and Content.race_name("fairy") == "妖精" and Content.race_name("orc") == "兽人"
		and Content.race_color("human") == "#d64b3f" and Content.race_color("fairy") == "#8e5ad6" and Content.race_color("orc") == "#4b9c4b")

	var colors: Array = []
	check("三族名称/颜色名", Content.race_def("human").get("name", "") == "人类" and Content.race_def("human").get("color_name", "") == "红"
		and Content.race_def("fairy").get("name", "") == "妖精" and Content.race_def("fairy").get("color_name", "") == "紫"
		and Content.race_def("orc").get("name", "") == "兽人" and Content.race_def("orc").get("color_name", "") == "绿")
	var colors_ok := true
	for rid in ["human", "fairy", "orc"]:
		var col: String = String(Content.race_def(rid).get("color", ""))
		if col.length() != 7 or not col.begins_with("#"):
			colors_ok = false
		colors.append(col)
	check("三族颜色为不同 hex（红/紫/绿）", colors_ok and colors[0] != colors[1] and colors[1] != colors[2] and colors[0] != colors[2])

	var fields_ok := true
	for rid in ["human", "fairy", "orc"]:
		var d: Dictionary = Content.race_def(rid)
		for key in ["name", "color", "color_name", "description", "physiology", "skills", "tech_affinity", "ecology", "society"]:
			if not d.has(key):
				fields_ok = false
		var phys: Dictionary = d.get("physiology", {})
		for key in ["lifespan_days", "reproduction_rate", "food_need", "energy_need", "strength", "dexterity", "perception", "terrain_affinity"]:
			if not phys.has(key):
				fields_ok = false
		var skills: Dictionary = d.get("skills", {})
		for key in ["gathering", "building", "mining", "farming", "crafting", "research", "trade", "combat"]:
			if not skills.has(key):
				fields_ok = false
		var tech: Dictionary = d.get("tech_affinity", {})
		for tid in Content.TECH_ORDER:
			if not tech.has(tid):
				fields_ok = false
		var eco: Dictionary = d.get("ecology", {})
		for key in ["habitat", "forest_dependency", "pollution_sensitivity"]:
			if not eco.has(key):
				fields_ok = false
		for b in eco.get("habitat", []):
			if not Content.BIOME_DEFS.has(b):
				fields_ok = false
		var soc: Dictionary = d.get("society", {})
		for key in ["trade_bias", "diplomacy_bias", "aggression", "cohesion", "expansion"]:
			if not soc.has(key):
				fields_ok = false
	check("三族原型字段完整（生理/技能/科技亲和/生态/社会）", fields_ok)

	# 原型默认值（P1 E2 调参基线）
	var human: Dictionary = Content.race_def("human")
	var fairy: Dictionary = Content.race_def("fairy")
	var orc: Dictionary = Content.race_def("orc")
	check("原型默认数值：寿命/食量/力量", is_equal_approx(float(human["physiology"]["lifespan_days"]), 80.0)
		and is_equal_approx(float(fairy["physiology"]["lifespan_days"]), 130.0)
		and is_equal_approx(float(orc["physiology"]["lifespan_days"]), 60.0)
		and is_equal_approx(float(fairy["physiology"]["food_need"]), 0.8)
		and is_equal_approx(float(orc["physiology"]["strength"]), 1.3))
	check("原型倾向：技能/科技/生态/社会方向符合设计",
		float(fairy["skills"]["gathering"]) > float(human["skills"]["gathering"])
		and float(orc["skills"]["mining"]) > float(human["skills"]["mining"])
		and float(human["skills"]["farming"]) > float(orc["skills"]["farming"])
		and float(fairy["tech_affinity"]["writing"]) > float(human["tech_affinity"]["writing"])
		and float(orc["tech_affinity"]["machinery"]) > float(human["tech_affinity"]["machinery"])
		and float(fairy["ecology"]["forest_dependency"]) > float(human["ecology"]["forest_dependency"])
		and human["ecology"]["habitat"].has("grassland") and fairy["ecology"]["habitat"].has("forest")
		and orc["ecology"]["habitat"].has("alpine") and orc["ecology"]["habitat"].has("hills"))

	# Sim 门面访问器 + Race 数据对象
	var sim = Sim.new()
	check("Sim 种族访问器", sim.race_ids() == ["human", "fairy", "orc"] and sim.default_race_id() == "human"
		and sim.has_race("human") and not sim.has_race("dragon") and sim.race_name("fairy") == "妖精"
		and sim.race_color("orc") == "#4b9c4b" and sim.race_def("human").get("name", "") == "人类")
	var race = RaceModule.from_def("fairy")
	check("Race 数据对象", race != null and race.id == "fairy" and race.name == "妖精" and race.color == "#8e5ad6"
		and race.physiology.has("lifespan_days") and race.skills.has("research") and race.tech_affinity.has("writing")
		and race.ecology.has("habitat") and race.society.has("trade_bias"))
	check("Race.from_def 深拷贝（不污染注册表）", _race_copy_independent())

	# 数据驱动：Schema 接受新增种族（不改核心逻辑）
	var doc: Dictionary = (_read_json("res://data/races.json") as Dictionary).duplicate(true)
	var extra: Dictionary = (doc["defs"]["human"] as Dictionary).duplicate(true)
	extra["name"] = "矮人"
	extra["color"] = "#888888"
	extra["color_name"] = "灰"
	doc["order"].append("dwarf")
	doc["defs"]["dwarf"] = extra
	var vr: Dictionary = Content.validate_dataset("races", doc)
	check("新增种族由 schema 接受（数据驱动）", bool(vr.get("ok", false)) and (vr["value"]["defs"] as Dictionary).has("dwarf")
		and (vr["value"]["order"] as Array).size() == 4, str(vr.get("errors", "")))
	var rr: Dictionary = Sim.reload_content()
	check("reload_content 后种族镜像仍一致", bool(rr.get("ok", false)) and Content.get_errors().is_empty()
		and Sim.RACE_DEFS == Content.RACE_DEFS and Sim.RACE_ORDER == Content.RACE_ORDER and Sim.RACE_DEFAULT == Content.RACE_DEFAULT)


func _race_copy_independent() -> bool:
	var r = RaceModule.from_def("human")
	r.physiology["lifespan_days"] = 1.0
	r.skills["gathering"] = 9.0
	var a: bool = is_equal_approx(float(Content.race_def("human")["physiology"]["lifespan_days"]), 80.0)
	var b: bool = is_equal_approx(float(Content.race_def("human")["skills"]["gathering"]), 1.0)
	return a and b


# ------------------------------------------------------------
# 成员表达 / 多种族
# ------------------------------------------------------------

func _test_members() -> void:
	print("[race members]")
	check("Person 默认 race_id=human", Sim.Person.new().race_id == "human")
	var sim = Sim.new()
	var all_human := true
	for p in sim.persons:
		if p.race_id != "human":
			all_human = false
	check("legacy 初始居民全部 human", all_human and int(sim.default_faction().race_counts.get("human", 0)) == 3)
	check("默认势力无其他种族计数", not sim.default_faction().race_counts.has("fairy") and not sim.default_faction().race_counts.has("orc"))

	var p0 = sim.persons[0]
	var r1: Dictionary = sim.set_person_race(p0, "fairy")
	check("设置妖精成功", bool(r1.get("ok", false)) and p0.race_id == "fairy")
	check("势力种族计数更新（human=2 fairy=1）", int(sim.faction_race_counts(1).get("human", 0)) == 2 and int(sim.faction_race_counts(1).get("fairy", 0)) == 1)
	var r_bad: Dictionary = sim.set_person_race(p0, "dragon")
	check("未知种族被拒绝且不改状态", not bool(r_bad.get("ok", true)) and p0.race_id == "fairy" and int(sim.faction_race_counts(1).get("fairy", 0)) == 1)

	# 多族共居：同一势力/聚落内 human/fairy/orc 并存
	sim.set_person_race(sim.persons[1], "orc")
	check("同聚落多族共居", int(sim.faction_race_counts(1).get("human", 0)) == 1
		and int(sim.faction_race_counts(1).get("fairy", 0)) == 1 and int(sim.faction_race_counts(1).get("orc", 0)) == 1
		and int(sim.settlement_race_counts(1).get("orc", 0)) == 1)

	# 多族势力：第二势力含 orc/fairy
	sim.create_faction({"name": "混合势力", "culture": "human"})
	sim.create_settlement({"faction_id": 2, "name": "混合聚落", "wood": 3})
	sim.assign_person_to_settlement(sim.persons[0], 2)
	sim.assign_person_to_settlement(sim.persons[1], 2)
	check("多族成员归属第二势力/聚落", sim.faction_population(2) == 2 and sim.settlement_population(2) == 2
		and int(sim.faction_race_counts(2).get("fairy", 0)) == 1 and int(sim.faction_race_counts(2).get("orc", 0)) == 1)
	check("原势力种族计数随成员移出更新", int(sim.faction_race_counts(1).get("human", 0)) == 1
		and not sim.faction_race_counts(1).has("fairy") and not sim.faction_race_counts(1).has("orc")
		and int(sim.settlement_race_counts(2).get("fairy", 0)) == 1 and int(sim.settlement_race_counts(2).get("orc", 0)) == 1)
	check("默认聚落/势力不受第二势力种族影响", sim.default_faction().race_counts == {"human": 1} and sim.default_settlement().wood == 4)

	# 新居民：默认 human；显式 opts 可指定种族/聚落（P0 仅数据表达）
	var spawned: Dictionary = sim.spawn_person_at_tile(20, 14)
	check("神之手新居民默认 human/默认聚落", bool(spawned.get("ok", false)) and spawned["person"].race_id == "human"
		and spawned["person"].settlement_id == 1 and spawned["person"].faction_id == 1)
	var p_new = sim._add_person({"tx": 21, "ty": 14, "race_id": "orc", "settlement_id": 2})
	check("_add_person 可指定种族/聚落", p_new != null and p_new.race_id == "orc" and p_new.settlement_id == 2
		and p_new.faction_id == 2 and int(sim.faction_race_counts(2).get("orc", 0)) == 2)
	var fstats = sim.faction_stats(2)
	check("势力统计含多种族构成", int(fstats.get("population", -1)) == 3
		and int(fstats.get("race_counts", {}).get("fairy", 0)) == 1 and int(fstats.get("race_counts", {}).get("orc", 0)) == 2)


# ------------------------------------------------------------
# 无种族行为：P0-Data 只做数据/成员
# ------------------------------------------------------------

func _test_no_behavior() -> void:
	print("[no behavior]")
	var sim = Sim.new()
	sim.set_seed(20261229)
	var chop0: float = sim.chop_time()
	var build0: float = sim.build_time()
	var base0: int = sim.base_storage()
	var wh0: int = sim.warehouse_storage()
	var regrow0: float = sim.berry_regrow_time()
	var popcap0: int = sim.population_cap()
	var cap0: int = sim.personal_cap()
	for p in sim.persons:
		sim.set_person_race(p, "orc")
	_advance(sim, 2.0)
	check("种族数据不改变工作/科技/人口经济数值", is_equal_approx(sim.chop_time(), chop0) and is_equal_approx(sim.build_time(), build0)
		and sim.base_storage() == base0 and sim.warehouse_storage() == wh0 and is_equal_approx(sim.berry_regrow_time(), regrow0)
		and sim.population_cap() == popcap0 and sim.personal_cap() == cap0)
	check("种族数据不改变科技/时代状态", sim.researched_techs.is_empty() and sim.era == 1 and sim.current_research == "")
	check("种族数据不改变居民状态机约定", sim.persons.size() == 3 and sim.houses.size() == 1)
	var no_family_api: bool = not sim.has_method("marry") and not sim.has_method("give_birth") and not sim.has_method("spawn_child")
	check("未新增跨族通婚/家庭/生育 API", no_family_api)
	check("Races 模块不引用人口/经济/科技行为模块（纯数据）", _race_module_no_behavior())


func _race_module_no_behavior() -> bool:
	var text: String = FileAccess.get_file_as_string("res://scripts/sim/race.gd")
	return text.find("population.gd") == -1 and text.find("economy.gd") == -1 and text.find("technology.gd") == -1


# ------------------------------------------------------------
# schema 校验负例（错误可读、指出字段）
# ------------------------------------------------------------

func _test_validation() -> void:
	print("[races validation]")
	var base: Dictionary = (_read_json("res://data/races.json") as Dictionary).duplicate(true)
	var ok_r: Dictionary = Content.validate_dataset("races", base)
	check("合法 races 数据校验通过", bool(ok_r.get("ok", false)) and (ok_r["value"]["order"] as Array) == ["human", "fairy", "orc"], str(ok_r.get("errors", "")))
	check("合法 races 数据：default/defs 归一化", ok_r["value"].get("default", "") == "human" and (ok_r["value"]["defs"] as Dictionary).size() == 3
		and typeof(ok_r["value"]["defs"]["fairy"]["physiology"]["lifespan_days"]) == TYPE_FLOAT)

	var t1: Dictionary = base.duplicate(true)
	t1.erase("version")
	var r1: Dictionary = Content.validate_dataset("races", t1)
	check("校验：缺少 version 报错", not bool(r1["ok"]) and _has(r1["errors"], "version"), str(r1["errors"]))

	var t2: Dictionary = base.duplicate(true)
	(t2["order"] as Array).erase("orc")
	(t2["defs"] as Dictionary).erase("orc")
	var r2: Dictionary = Content.validate_dataset("races", t2)
	check("校验：缺少三族之一（orc）报错", not bool(r2["ok"]) and _has(r2["errors"], "orc"), str(r2["errors"]))

	var t3: Dictionary = base.duplicate(true)
	t3["default"] = "dwarf"
	var r3: Dictionary = Content.validate_dataset("races", t3)
	check("校验：default 未知种族报错", not bool(r3["ok"]) and _has(r3["errors"], "default") and _has(r3["errors"], "dwarf"), str(r3["errors"]))

	var t4: Dictionary = base.duplicate(true)
	(t4["defs"]["human"] as Dictionary).erase("name")
	var r4: Dictionary = Content.validate_dataset("races", t4)
	check("校验：缺少 name 报错", not bool(r4["ok"]) and _has(r4["errors"], "name"), str(r4["errors"]))

	var t5: Dictionary = base.duplicate(true)
	t5["defs"]["human"]["color"] = "red"
	var r5: Dictionary = Content.validate_dataset("races", t5)
	check("校验：非法颜色格式报错", not bool(r5["ok"]) and _has(r5["errors"], "color"), str(r5["errors"]))

	var t6: Dictionary = base.duplicate(true)
	(t6["defs"]["fairy"]["physiology"] as Dictionary).erase("lifespan_days")
	var r6: Dictionary = Content.validate_dataset("races", t6)
	check("校验：缺少 lifespan_days 报错", not bool(r6["ok"]) and _has(r6["errors"], "lifespan_days"), str(r6["errors"]))

	var t7: Dictionary = base.duplicate(true)
	t7["defs"]["fairy"]["physiology"] = []
	var r7: Dictionary = Content.validate_dataset("races", t7)
	check("校验：physiology 类型错误报错", not bool(r7["ok"]) and _has(r7["errors"], "physiology"), str(r7["errors"]))

	var t8: Dictionary = base.duplicate(true)
	(t8["defs"]["orc"]["skills"] as Dictionary).erase("combat")
	var r8: Dictionary = Content.validate_dataset("races", t8)
	check("校验：缺少技能字段报错", not bool(r8["ok"]) and _has(r8["errors"], "combat"), str(r8["errors"]))

	var t9: Dictionary = base.duplicate(true)
	t9["defs"]["orc"]["tech_affinity"]["magic"] = 1.0
	var r9: Dictionary = Content.validate_dataset("races", t9)
	check("校验：tech_affinity 未知科技报错", not bool(r9["ok"]) and _has(r9["errors"], "magic"), str(r9["errors"]))

	var t10: Dictionary = base.duplicate(true)
	(t10["defs"]["human"]["tech_affinity"] as Dictionary).erase("law")
	var r10: Dictionary = Content.validate_dataset("races", t10)
	check("校验：tech_affinity 缺少科技树 id 报错", not bool(r10["ok"]) and _has(r10["errors"], "law"), str(r10["errors"]))

	var t11: Dictionary = base.duplicate(true)
	t11["defs"]["fairy"]["ecology"]["habitat"] = ["moon"]
	var r11: Dictionary = Content.validate_dataset("races", t11)
	check("校验：生态栖息地未知群系报错", not bool(r11["ok"]) and _has(r11["errors"], "moon"), str(r11["errors"]))

	var t12: Dictionary = base.duplicate(true)
	(t12["defs"]["human"]["society"] as Dictionary).erase("trade_bias")
	var r12: Dictionary = Content.validate_dataset("races", t12)
	check("校验：缺少社会倾向字段报错", not bool(r12["ok"]) and _has(r12["errors"], "trade_bias"), str(r12["errors"]))

	var t13: Dictionary = base.duplicate(true)
	(t13["order"] as Array).append("human")
	var r13: Dictionary = Content.validate_dataset("races", t13)
	check("校验：order 重复 id 报错", not bool(r13["ok"]) and _has(r13["errors"], "重复"), str(r13["errors"]))

	var t14: Dictionary = base.duplicate(true)
	t14["defs"]["human"]["skills"]["gathering"] = "fast"
	var r14: Dictionary = Content.validate_dataset("races", t14)
	check("校验：技能数值类型错误报错", not bool(r14["ok"]) and _has(r14["errors"], "gathering"), str(r14["errors"]))

	var t15: Dictionary = base.duplicate(true)
	t15["order"] = []
	var r15: Dictionary = Content.validate_dataset("races", t15)
	check("校验：空 order 报错", not bool(r15["ok"]) and _has(r15["errors"], "order"), str(r15["errors"]))

	var r16: Dictionary = Content.validate_dataset("races", [])
	check("校验：顶层类型错误报错", not bool(r16["ok"]) and not (r16["errors"] as Array).is_empty(), str(r16["errors"]))

	var t17: Dictionary = base.duplicate(true)
	t17["default"] = 3
	var r17: Dictionary = Content.validate_dataset("races", t17)
	check("校验：default 类型错误报错", not bool(r17["ok"]) and _has(r17["errors"], "default"), str(r17["errors"]))

	var t18: Dictionary = base.duplicate(true)
	(t18["defs"] as Dictionary).erase("fairy")
	var r18: Dictionary = Content.validate_dataset("races", t18)
	check("校验：defs 缺少 order 中的种族报错", not bool(r18["ok"]) and _has(r18["errors"], "fairy"), str(r18["errors"]))

	check("负例校验不污染已加载种族", Content.RACE_DEFS.size() == 3 and Content.RACE_ORDER == ["human", "fairy", "orc"] and Content.get_errors().is_empty())


func _has(errors: Array, needle: String) -> bool:
	for e in errors:
		if String(e).find(needle) != -1:
			return true
	return false


# ------------------------------------------------------------
# 种族状态存档 round-trip
# ------------------------------------------------------------

func _test_save() -> void:
	print("[race save]")
	_cleanup(SAVE_RACE)
	var sim = Sim.new()
	sim.set_seed(20261229)
	sim.set_person_race(sim.persons[0], "fairy")
	sim.set_person_race(sim.persons[1], "orc")
	var doc: Dictionary = sim.to_save_dict()
	check("非默认种族写 v3 存档", int(doc.get("version", -1)) == 3 and doc.has("factions"))
	check("v3 存档写出 person.race_id", String(doc["persons"][0]["race_id"]) == "fairy" and String(doc["persons"][1]["race_id"]) == "orc"
		and String(doc["persons"][2]["race_id"]) == "human")
	check("v3 存档写出势力 race_counts", int(doc["factions"][0]["race_counts"].get("fairy", 0)) == 1
		and int(doc["factions"][0]["race_counts"].get("orc", 0)) == 1 and int(doc["factions"][0]["race_counts"].get("human", 0)) == 1)
	var w: Dictionary = sim.save_game(SAVE_RACE)
	check("种族存档文件写盘成功", bool(w.get("ok", false)), str(w.get("reason", "")))
	var sim2 = Sim.new()
	var lr: Dictionary = sim2.load_game(SAVE_RACE)
	check("种族存档读档成功", bool(lr.get("ok", false)), str(lr.get("reason", "")))
	check("读档恢复种族与势力计数", sim2.persons[0].race_id == "fairy" and sim2.persons[1].race_id == "orc"
		and sim2.persons[2].race_id == "human" and int(sim2.faction_race_counts(1).get("fairy", 0)) == 1
		and int(sim2.faction_race_counts(1).get("orc", 0)) == 1 and int(sim2.faction_race_counts(1).get("human", 0)) == 1)
	check("读档完整签名一致", JSON.stringify(Save.encode_value(sim2.to_save_dict()), "", true) == JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true))

	# 默认全员人类 → 仍 v1（保持旧存档版本断言），读档后默认 human
	var plain = Sim.new()
	var doc_plain: Dictionary = plain.to_save_dict()
	check("全员人类默认状态仍写 v1", int(doc_plain.get("version", -1)) == 1 and not doc_plain.has("factions"))
	var plain2 = Sim.new()
	var lr2: Dictionary = plain2.load_from_save_dict(doc_plain)
	check("v1 读档默认人类且种族计数正确", bool(lr2.get("ok", false)) and plain2.persons[0].race_id == "human"
		and int(plain2.faction_race_counts(1).get("human", 0)) == plain2.persons.size())
	_cleanup(SAVE_RACE)
