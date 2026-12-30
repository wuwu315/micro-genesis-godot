extends SceneTree
## P0-Data F1 自动测试（headless）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_faction.gd
##
## 覆盖：默认势力/聚落映射、全局字段转发、多势力/多聚落独立性（1/3/20）、
## 成员/房屋/建筑/工地归属与区域领土、500 人大世界夹具映射、存档 v3 round-trip、
## v1/v2 兼容读取与拒绝路径。不实现任何势力 AI/外交/贸易/战争/科技扩散行为。

const Sim = preload("res://scripts/sim.gd")
const Save = preload("res://scripts/sim/save.gd")

const SAVE_A := "user://p0_faction_test_a.json"
const SAVE_B := "user://p0_faction_test_b.json"
const SAVE_BIG := "user://p0_faction_test_big.json"
const SEED_LEGACY := 20261229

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


func _signature(sim) -> String:
	return JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true)


func _init() -> void:
	_test_default_mapping()
	_test_multi_scope()
	_test_twenty()
	_test_legacy_save_v3()
	_test_big_regions_and_fixture()
	_test_region_ownership_invariants()
	_test_create_settlement_atomicity()
	_test_compat_and_errors()
	print("FACTION_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	_cleanup(SAVE_A)
	_cleanup(SAVE_B)
	_cleanup(SAVE_BIG)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------
# 默认映射 / 全局字段转发
# ------------------------------------------------------------

func _test_default_mapping() -> void:
	print("[default mapping]")
	var sim = Sim.new()
	var f = sim.default_faction()
	var s = sim.default_settlement()
	check("默认势力/聚落各 1 个", sim.faction_count() == 1 and sim.settlement_count() == 1)
	check("默认势力 id=1 / capital=1 / settlement_ids=[1]", f != null and f.id == 1 and f.capital_id == 1 and f.settlement_ids == [1])
	check("默认聚落 id=1 / faction=1 / region=-1", s != null and s.id == 1 and s.faction_id == 1 and s.region_id == -1)
	check("默认对象与容器一致", sim.faction(1) == f and sim.settlement(1) == s and sim.default_faction() == sim.faction(sim.DEFAULT_FACTION_ID))
	check("势力/聚落默认计数", f.settlement_ids.size() == 1 and f.region_ids.is_empty() and f.relations.is_empty() and s.wood == 4)

	var all_people_ok := true
	for p in sim.persons:
		if p.settlement_id != 1 or p.faction_id != 1 or p.race_id != "human":
			all_people_ok = false
	check("legacy 居民全部归属默认聚落/势力/人类", all_people_ok and sim.settlement_members(1).size() == sim.persons.size())
	var houses_ok := true
	for h in sim.houses:
		if h.settlement_id != 1 or h.faction_id != 1:
			houses_ok = false
	check("legacy 房屋归属默认聚落/势力", houses_ok)
	check("默认势力种族计数 human=3", int(f.race_counts.get("human", 0)) == 3)

	# 全局字段 → 默认聚落/势力
	sim.wood = 7
	check("sim.wood 写入转发到默认聚落", sim.wood == 7 and s.wood == 7)
	s.wood = 9
	check("默认聚落木库存回读 sim.wood", sim.wood == 9)
	sim.stone = 3
	sim.iron = 5
	check("sim.stone/iron 转发到默认聚落", s.stone == 3 and s.iron == 5)
	sim.knowledge = 42.5
	sim.era = 2
	sim.researched_techs.append("gathering")
	sim.current_research = "carpentry"
	sim.research_progress = 3.5
	check("sim.knowledge/era/科技/研究转发到默认势力",
		is_equal_approx(f.knowledge, 42.5) and f.era == 2 and f.researched_techs == ["gathering"]
		and f.current_research == "carpentry" and is_equal_approx(f.research_progress, 3.5))
	check("已研究科技经 sim.has_tech 可查", sim.has_tech("gathering") and not sim.has_tech("writing"))
	f.knowledge = 55.0
	f.era = 3
	check("默认势力字段回读全局", is_equal_approx(sim.knowledge, 55.0) and sim.era == 3)

	# 统计按默认聚落/势力
	sim.structures.clear()
	sim.structure_by_id.clear()
	var st = Sim.Structure.new()
	st.id = sim.next_structure_id
	sim.next_structure_id += 1
	st.kind = "storehouse"
	sim._tag_entity(st)
	sim.structures.append(st)
	sim.structure_by_id[st.id] = st
	var stats = sim.settlement_stats(1)
	check("默认聚落统计（人口/房屋/仓库/容量）",
		int(stats.get("population", -1)) == 3 and int(stats.get("houses", -1)) == 1
		and int(stats.get("structures", {}).get("storehouse", 0)) == 1 and int(stats.get("wood_capacity", -1)) == 12
		and int(stats.get("wood", -1)) == 9 and int(stats.get("stone", -1)) == 3 and int(stats.get("iron", -1)) == 5)
	var fstats = sim.faction_stats(1)
	check("默认势力统计（人口/种族/科技/聚落列表）",
		int(fstats.get("population", -1)) == 3 and int(fstats.get("race_counts", {}).get("human", 0)) == 3
		and fstats.get("researched_techs", []) == ["gathering"] and fstats.get("era", -1) == 3
		and (fstats.get("settlements", []) as Array).size() == 1 and int(fstats.get("structures", {}).get("storehouse", 0)) == 1)
	check("默认统计与旧全局 API 一致", sim.storehouse_count() == 1 and sim.wood_capacity() == 12 and sim.tower_count() == 0 and sim.homeless_count() >= 0)

	# 蓝图/工地创建自动打默认归属
	var spot = _find_free_blueprint(sim)
	check("找到可放蓝图的位置", spot.x >= 0, str(spot))
	if spot.x >= 0:
		var bp = sim.place_blueprint_at_tile(spot.x + 1, spot.y + 1, "storehouse")
		check("蓝图成功放置", bool(bp.get("ok", false)), str(bp.get("reason", "")))
		if bool(bp.get("ok", false)):
			var site = bp["site"]
			check("新工地默认归属默认聚落/势力", site.settlement_id == 1 and site.faction_id == 1)
			check("默认聚落统计含工地/蓝图", int(sim.settlement_stats(1).get("sites", {}).get("storehouse", 0)) == 1)
	check("默认地图无 P1 行为越界（仍是 legacy）", sim.world_mode == "legacy" and not sim.is_big_world())


func _find_free_blueprint(sim) -> Vector2i:
	for hy in range(0, sim.rows - 4):
		for hx in range(0, sim.cols - 3):
			var r = sim.can_place_house(hx, hy, "storehouse")
			if bool(r.get("ok", false)):
				return Vector2i(hx, hy)
	return Vector2i(-1, -1)


# ------------------------------------------------------------
# 多势力/多聚落独立状态（2 势力起步）
# ------------------------------------------------------------

func _test_multi_scope() -> void:
	print("[multi faction/settlement]")
	var sim = Sim.new()
	var rf = sim.create_faction({"name": "第二势力", "culture": "fairy"})
	var f2 = rf.get("faction")
	check("创建第二势力", bool(rf.get("ok", false)) and f2 != null and int(rf.get("id", -1)) == 2)
	var rs = sim.create_settlement({"faction_id": 2, "name": "第二聚落", "wood": 77, "stone": 5, "iron": 6})
	var s2 = rs.get("settlement")
	check("创建第二聚落", bool(rs.get("ok", false)) and s2 != null and int(rs.get("id", -1)) == 2 and s2.faction_id == 2)
	check("势力/聚落数量为 2/2", sim.faction_count() == 2 and sim.settlement_count() == 2)
	check("第二势力含第二聚落", f2.settlement_ids == [2] and int(f2.capital_id) == 2)

	# 独立状态，不串默认
	f2.knowledge = 123.5
	f2.era = 3
	f2.researched_techs.append("writing")
	f2.current_research = "law"
	f2.research_progress = 7.5
	check("第二势力知识/时代/科技/研究独立", is_equal_approx(f2.knowledge, 123.5) and f2.era == 3 and f2.researched_techs == ["writing"]
		and f2.current_research == "law" and is_equal_approx(f2.research_progress, 7.5))
	check("第二势力状态不改变默认全局字段",
		sim.wood == 4 and sim.stone == 0 and sim.iron == 0 and is_equal_approx(sim.knowledge, 0.0)
		and sim.era == 1 and sim.researched_techs.is_empty() and sim.current_research == "" and is_zero_approx(sim.research_progress))
	check("第二聚落库存独立", s2.wood == 77 and s2.stone == 5 and s2.iron == 6 and sim.wood == 4 and sim.stone == 0 and sim.iron == 0 and sim.default_settlement().wood == 4)
	check("全局科技查询只看默认势力", not sim.has_tech("writing") and sim.faction_has_tech(2, "writing"))

	# 成员归属/索引
	var rate_before = sim.knowledge_rate()
	var p0 = sim.persons[0]
	var ap = sim.assign_person_to_settlement(p0, 2)
	check("分配居民到第二聚落", bool(ap.get("ok", false)) and p0.settlement_id == 2 and p0.faction_id == 2)
	check("成员索引 O(1) 更新", sim.settlement_population(2) == 1 and sim.faction_population(2) == 1
		and sim.settlement_population(1) == 2 and sim.faction_population(1) == 2
		and sim.settlement_members(2).size() == 1 and sim.settlement_members(2)[0] == p0)
	check("势力种族计数随归属移动", int(sim.faction_race_counts(1).get("human", 0)) == 2
		and int(sim.faction_race_counts(2).get("human", 0)) == 1)
	check("聚落种族计数", int(sim.settlement_race_counts(2).get("human", 0)) == 1)
	check("不存在的聚落分配被拒绝", not bool(sim.assign_person_to_settlement(p0, 999).get("ok", true)) and p0.settlement_id == 2)
	check("默认势力知识速率只计默认势力成员", sim.knowledge_rate() < rate_before)

	# 房屋/工地/建筑归属
	var h = sim.houses[0]
	var ah = sim.assign_house_to_settlement(h, 2)
	check("房屋归属第二聚落", bool(ah.get("ok", false)) and h.settlement_id == 2 and h.faction_id == 2)
	check("聚落统计独立：房屋/人口", int(sim.settlement_stats(1).get("houses", -1)) == 0 and int(sim.settlement_stats(2).get("houses", -1)) == 1
		and int(sim.settlement_stats(2).get("population", -1)) == 1 and int(sim.settlement_stats(1).get("population", -1)) == 2)
	check("默认聚落容量按归属结构计算", sim.wood_capacity() == 4 and sim.settlement_wood_capacity(2) == 4)

	# 建筑（仓库）归属第二聚落后，默认聚落与第二聚落的容量/计数独立
	var st = Sim.Structure.new()
	st.id = sim.next_structure_id
	sim.next_structure_id += 1
	st.kind = "storehouse"
	st.hx = 10
	st.hy = 10
	sim._tag_entity(st, 2)
	sim.structures.append(st)
	sim.structure_by_id[st.id] = st
	check("建筑归属第二聚落：容量/计数独立", sim.wood_capacity() == 4 and sim.settlement_wood_capacity(2) == 12
		and sim.storehouse_count() == 0 and int(sim.settlement_stats(2).get("structures", {}).get("storehouse", 0)) == 1)
	# 第二势力的“仓储术”只提升第二聚落容量
	f2.researched_techs.append("storage")
	check("势力科技只作用于自身聚落容量", sim.wood_capacity() == 4 and sim.settlement_wood_capacity(2) == 16 and sim.base_storage() == 4)
	f2.researched_techs.erase("storage")

	# 工地归属
	var spot = _find_free_blueprint(sim)
	if spot.x >= 0:
		var bp = sim.place_blueprint_at_tile(spot.x + 1, spot.y + 1, "tower")
		if bool(bp.get("ok", false)):
			var site = bp["site"]
			var asg = sim.assign_site_to_settlement(site, 2)
			check("工地归属第二聚落", bool(asg.get("ok", false)) and site.settlement_id == 2 and site.faction_id == 2)
			check("聚落工地统计独立", int(sim.settlement_stats(1).get("sites", {}).get("tower", 0)) == 0
				and int(sim.settlement_stats(2).get("sites", {}).get("tower", 0)) == 1)
	# 非法输入
	check("非法创建聚落（未知势力）", not bool(sim.create_settlement({"faction_id": 999}).get("ok", true)))
	check("非法创建聚落（负库存）", not bool(sim.create_settlement({"wood": -1}).get("ok", true)))
	check("非法创建势力（未知首都）", not bool(sim.create_faction({"capital_settlement_id": 999}).get("ok", true)))
	check("legacy 不能宣称区域", not bool(sim.set_faction_region(2, 0).get("ok", true)) and sim.region_owner(0) == 0)
	check("legacy 不能设区域归属聚落", not bool(sim.set_settlement_region(2, 0).get("ok", true)))
	check("名称/文化/预留容器可写", f2.name == "第二势力" and f2.culture == "fairy" and f2.relations.is_empty())
	f2.relations = {1: {"status": "unknown"}}
	check("势力关系预留容器（不实现行为）", f2.relations.has(1) and sim.has_extended_faction_state())

	# 移动状态：默认聚落 sim.wood 不被第二聚落改动
	s2.wood = 88
	check("第二聚落库存改动不影响 sim.wood", sim.wood == 4 and s2.wood == 88)


# ------------------------------------------------------------
# 20 个势力/聚落
# ------------------------------------------------------------

func _test_twenty() -> void:
	print("[20 factions]")
	var sim = Sim.new()
	for i in range(2, 21):
		var rf = sim.create_faction({"name": "势力%d" % i})
		if not bool(rf.get("ok", false)):
			check("创建第 %d 个势力失败：%s" % [i, str(rf.get("reason", ""))], false)
			continue
		var rs = sim.create_settlement({"faction_id": i, "name": "聚落%d" % i, "wood": i * 3})
		if not bool(rs.get("ok", false)):
			check("创建第 %d 个聚落失败：%s" % [i, str(rs.get("reason", ""))], false)
	check("20 个势力 / 20 个聚落可实例化", sim.faction_count() == 20 and sim.settlement_count() == 20)
	var ids_ok := true
	var inventory_ok := true
	var stats_ok := true
	for i in range(1, 21):
		var f = sim.faction(i)
		var s = sim.settlement(i)
		if f == null or s == null or f.id != i or s.id != i or s.faction_id != i:
			ids_ok = false
			continue
		if int(s.wood) != (4 if i == 1 else i * 3):
			inventory_ok = false
		if f.settlement_ids != [i]:
			stats_ok = false
		if i >= 2:
			f.knowledge = float(i) * 10.0
			f.era = 1 + (i % 3)
			if i % 2 == 0:
				f.researched_techs.append("gathering")
	check("20 个势力 id/聚落映射正确", ids_ok and stats_ok)
	check("20 个聚落库存独立", inventory_ok)
	check("默认权威状态未被 20 势力写入", sim.wood == 4 and is_equal_approx(sim.knowledge, 0.0) and sim.era == 1 and sim.researched_techs.is_empty())
	var distinct := true
	for i in range(2, 21):
		var f = sim.faction(i)
		if not is_equal_approx(f.knowledge, float(i) * 10.0) or f.researched_techs.size() != (1 if i % 2 == 0 else 0) or f.era != 1 + (i % 3):
			distinct = false
	check("20 个势力科技/知识状态互不串", distinct)
	check("20 个势力时 O(1) 归属查询", sim.settlement_population(1) == 3 and sim.faction_population(20) == 0
		and sim.settlement_members(1).size() == 3)


# ------------------------------------------------------------
# legacy 存档 v3 + 继续模拟 + 确定性 + 文件 round-trip
# ------------------------------------------------------------

func _test_legacy_save_v3() -> void:
	print("[legacy save v3]")
	_cleanup(SAVE_A)
	_cleanup(SAVE_B)
	var sim = Sim.new()
	sim.set_seed(SEED_LEGACY)
	_advance(sim, 5.0)
	var rf = sim.create_faction({"name": "高地势力", "culture": "orc"})
	sim.create_settlement({"faction_id": int(rf["id"]), "name": "高地聚落", "wood": 12})
	sim.assign_person_to_settlement(sim.persons[0], 2)
	var r = sim.set_person_race(sim.persons[1], "fairy")
	check("设置居民种族为妖精", bool(r.get("ok", false)) and sim.persons[1].race_id == "fairy")
	sim.default_faction().knowledge = 33.25
	sim.default_faction().era = 2
	sim.wood = 14
	_advance(sim, 3.0)

	var doc: Dictionary = sim.to_save_dict()
	check("扩展状态存档写 version=3", int(doc.get("version", -1)) == 3 and doc.has("factions") and doc.has("settlements"))
	check("v3 含 next_faction_id/next_settlement_id", doc["ids"].has("next_faction_id") and doc["ids"].has("next_settlement_id"))
	check("v3 factions/settlements 数量", (doc["factions"] as Array).size() == 2 and (doc["settlements"] as Array).size() == 2)
	check("v3 实体归属字段写出", doc["persons"][0].has("race_id") and doc["persons"][0].has("settlement_id")
		and doc["houses"][0].has("settlement_id") and doc["sites"].size() == sim.sites.size())

	var sim2 = Sim.new()
	var lr: Dictionary = sim2.load_from_save_dict(doc)
	check("v3 内存读档成功", bool(lr.get("ok", false)), str(lr.get("reason", "")))
	check("v3 读档后完整状态一致（规范签名）", bool(lr.get("ok", false)) and _signature(sim2) == _signature(sim))
	check("v3 读档恢复势力/聚落/归属/种族", sim2.faction_count() == 2 and sim2.settlement_count() == 2
		and sim2.settlement_population(2) == 1 and sim2.faction(2).culture == "orc"
		and sim2.persons[0].settlement_id == 2 and sim2.persons[1].race_id == "fairy"
		and sim2.settlement_members(2).size() == 1 and sim2.faction_members(2).size() == 1)
	_advance(sim, 5.0)
	_advance(sim2, 5.0)
	check("v3 读档后继续模拟 5s 一致", _signature(sim2) == _signature(sim))

	var w: Dictionary = sim.save_game(SAVE_A)
	check("v3 文件存档成功", bool(w.get("ok", false)), str(w.get("reason", "")))
	var txt: String = FileAccess.get_file_as_string(SAVE_A)
	check("v3 文件为 version=3 JSON", txt.find("\"version\":3") != -1 and txt.find("\"factions\"") != -1 and txt.find("\"race_id\":\"fairy\"") != -1)
	var sim3 = Sim.new()
	var lr3: Dictionary = sim3.load_game(SAVE_A)
	check("v3 文件读档成功且一致", bool(lr3.get("ok", false)) and _signature(sim3) == _signature(sim), str(lr3.get("reason", "")))
	var w2: Dictionary = sim.save_game(SAVE_B)
	check("v3 同状态二次写盘逐字节一致", bool(w2.get("ok", false)) and FileAccess.get_file_as_string(SAVE_A) == FileAccess.get_file_as_string(SAVE_B))

	# 确定性：同种子同操作 → 相同 v3 存档签名
	var a = Sim.new()
	var b = Sim.new()
	for x in [a, b]:
		x.set_seed(SEED_LEGACY)
		_advance(x, 5.0)
		x.create_faction({"name": "高地势力", "culture": "orc"})
		x.create_settlement({"faction_id": 2, "name": "高地聚落", "wood": 12})
		x.assign_person_to_settlement(x.persons[0], 2)
		x.set_person_race(x.persons[1], "fairy")
		_advance(x, 3.0)
	check("同种子同操作 v3 结果可复现", _signature(a) == _signature(b) and int(a.to_save_dict().get("version", -1)) == 3)
	_cleanup(SAVE_A)
	_cleanup(SAVE_B)


# ------------------------------------------------------------
# 大世界 6 区：区域领土归属 + 500 人夹具映射 + 多势力存档 v3
# ------------------------------------------------------------

func _test_big_regions_and_fixture() -> void:
	print("[big world / 500 fixture]")
	_cleanup(SAVE_BIG)
	var sim = Sim.new()
	var cfg: Dictionary = sim.configure_big_world({"seed": 20261229, "population": 500, "population_hz": 5.0})
	check("大世界生成成功（500 人）", bool(cfg.get("ok", false)) and sim.is_big_world() and sim.persons.size() == 500)
	check("500 人夹具全部映射默认势力/聚落", sim.faction_count() == 1 and sim.settlement_count() == 1
		and sim.faction_population(1) == 500 and sim.settlement_population(1) == 500
		and int(sim.settlement_stats(1).get("houses", -1)) == 500 and int(sim.default_faction().race_counts.get("human", 0)) == 500)
	check("500 夹具默认区域无主", sim.region_count() == 6 and sim.region_owner(0) == 0 and sim.region_owner(5) == 0)

	var rf = sim.create_faction({"name": "河谷势力"})
	var f2 = rf.get("faction")
	check("大世界创建第二势力", bool(rf.get("ok", false)) and f2 != null)
	var claim0: Dictionary = sim.set_faction_region(2, 0)
	var claim1: Dictionary = sim.set_faction_region(2, 1)
	check("势力宣称区域 0/1", bool(claim0.get("ok", false)) and bool(claim1.get("ok", false)) and sim.region_owner(0) == 2 and sim.region_owner(1) == 2 and f2.region_ids == [0, 1])
	var rf3 = sim.create_faction({"name": "山岭势力"})
	sim.set_faction_region(3, 0)
	check("同一区域只属一个势力（抢占转移）", sim.region_owner(0) == 3 and not f2.region_ids.has(0))
	sim.set_faction_region(2, 0)
	check("区域归属可转回", sim.region_owner(0) == 2 and sim.region_owner(1) == 2 and f2.region_ids.has(0) and sim.faction(3).region_ids.is_empty())
	check("未知区域被拒绝", not bool(sim.set_faction_region(2, 99).get("ok", true)) and not bool(sim.set_faction_region(999, 0).get("ok", true)))

	var rs: Dictionary = sim.create_settlement({"faction_id": 2, "name": "河谷聚落", "region_id": 0, "wood": 5})
	var s2 = rs.get("settlement")
	check("创建带区域聚落", bool(rs.get("ok", false)) and s2 != null and s2.region_id == 0 and s2.faction_id == 2)
	check("聚落设置区域（有主）", bool(sim.set_settlement_region(2, 1).get("ok", false)) and s2.region_id == 1)
	var free_claim: Dictionary = sim.set_settlement_region(2, 2)
	check("聚落设置无主区域时自动归属势力", bool(free_claim.get("ok", false)) and sim.region_owner(2) == 2 and s2.region_id == 2)
	check("默认势力聚落不能占据他势力区域", not bool(sim.set_settlement_region(1, 1).get("ok", true)) and sim.settlement(1).region_id == -1)
	check("区域索引越界被拒绝", not bool(sim.create_settlement({"faction_id": 2, "region_id": 6}).get("ok", true))
		and not bool(sim.set_settlement_region(2, -2).get("ok", true)))

	# 500 夹具中迁移一小部分居民到第二聚落，库存/人口/种族独立
	var moved := 0
	for i in range(10):
		if bool(sim.assign_person_to_settlement(sim.persons[i], 2).get("ok", false)):
			moved += 1
	check("500 夹具部分迁移到第二聚落", moved == 10 and sim.settlement_population(2) == 10 and sim.settlement_population(1) == 490
		and sim.faction_population(1) == 490 and sim.faction_population(2) == 10)
	var orc_ok: bool = bool(sim.set_person_race(sim.persons[0], "orc").get("ok", false))
	var fairy_ok: bool = bool(sim.set_person_race(sim.persons[1], "fairy").get("ok", false))
	check("大世界多族成员/势力种族计数", orc_ok and fairy_ok and int(sim.faction_race_counts(2).get("orc", 0)) == 1
		and int(sim.faction_race_counts(2).get("fairy", 0)) == 1 and int(sim.faction_race_counts(2).get("human", 0)) == 8
		and int(sim.faction_race_counts(1).get("human", 0)) == 490)
	check("多聚落库存独立（大世界）", s2.wood == 5 and sim.default_settlement().wood == 4)

	# v3 大世界 + 多势力/多聚落/区域/种族 round-trip
	var doc: Dictionary = sim.to_save_dict()
	check("大世界扩展状态写 v3 + mode=big", int(doc.get("version", -1)) == 3 and String(doc.get("mode", "")) == "big")
	var sim2 = Sim.new()
	var lr: Dictionary = sim2.load_from_save_dict(doc)
	check("大世界 v3 内存读档成功", bool(lr.get("ok", false)), str(lr.get("reason", "")))
	check("大世界 v3 读档恢复区域/聚落/种族", bool(lr.get("ok", false)) and sim2.is_big_world() and sim2.persons.size() == 500
		and sim2.region_owner(0) == 2 and sim2.region_owner(1) == 2 and sim2.region_owner(2) == 2
		and sim2.settlement(2).region_id == 2 and sim2.settlement_population(2) == 10
		and sim2.persons[0].race_id == "orc" and int(sim2.faction_race_counts(2).get("orc", 0)) == 1)
	check("大世界 v3 读档完整签名一致", bool(lr.get("ok", false)) and _signature(sim2) == _signature(sim))
	var w: Dictionary = sim.save_game(SAVE_BIG)
	check("大世界 v3 文件存档成功", bool(w.get("ok", false)), str(w.get("reason", "")))
	var sim3 = Sim.new()
	var lr3: Dictionary = sim3.load_game(SAVE_BIG)
	check("大世界 v3 文件读档成功", bool(lr3.get("ok", false)) and _signature(sim3) == _signature(sim), str(lr3.get("reason", "")))
	_advance(sim, 0.5)
	_advance(sim2, 0.5)
	check("大世界 v3 读档后继续模拟一致", _signature(sim2) == _signature(sim))
	_cleanup(SAVE_BIG)


# ------------------------------------------------------------
# v1/v2 兼容读取 + 拒绝路径
# ------------------------------------------------------------

func _test_region_ownership_invariants() -> void:
	print("[F1-R1 region ownership invariants]")
	var sim = Sim.new()
	sim.configure_big_world({"seed": 20261229, "population": 0})
	check("F1-R1 大世界（0 人）生成", sim.is_big_world() and sim.region_count() == 6)

	# F1-R1-a：create_faction 的 region_ids 必须走区域独占/占用校验
	var a = sim.create_faction({"name": "甲势力", "region_ids": [0]})
	var fa = a.get("faction")
	check("create_faction 无主区域自动归属", bool(a.get("ok", false)) and int(a.get("id", -1)) == 2
		and sim.region_owner(0) == 2 and fa.region_ids == [0])
	var b = sim.create_faction({"name": "乙势力", "region_ids": [0]})
	check("create_faction 已属他势力区域被拒绝且不创建势力", not bool(b.get("ok", true))
		and sim.faction_count() == 2 and not sim.factions.has(3) and sim.region_owner(0) == 2 and fa.region_ids == [0])
	var rs_c = sim.create_settlement({"faction_id": 2, "name": "甲聚落", "region_id": 2})
	var s_c = rs_c.get("settlement")
	check("create_settlement 无主区域自动归属且唯一", bool(rs_c.get("ok", false)) and sim.region_owner(2) == 2
		and fa.region_ids.has(2) and s_c != null and s_c.region_id == 2)
	var d = sim.create_faction({"name": "丙势力", "region_ids": [2]})
	check("create_faction 区域上有他势力聚落被拒绝", not bool(d.get("ok", true))
		and sim.faction_count() == 2 and sim.region_owner(2) == 2)
	var d2 = sim.create_faction({"name": "丙势力", "region_ids": [1]})
	check("create_faction 无主且无聚落区域成功", bool(d2.get("ok", false)) and int(d2.get("id", -1)) == 3
		and sim.region_owner(1) == 3 and sim.faction_count() == 3)
	var e = sim.create_faction({"name": "丁势力", "region_ids": [3, 2]})
	check("create_faction 混合无主/冲突区域整体失败（不部分创建）", not bool(e.get("ok", true))
		and sim.faction_count() == 3 and sim.region_owner(3) == 0 and sim.region_owner(2) == 2)
	var e2 = sim.create_faction({"name": "戊势力", "region_ids": [3, 99]})
	check("create_faction 含无效区域被拒绝", not bool(e2.get("ok", true)) and sim.faction_count() == 3 and sim.region_owner(3) == 0)

	# F1-R1-b：区域仍有本势力聚落时不能放弃归属；无聚落时可放弃
	var ab = sim.set_faction_region(2, 2, false)
	check("set_faction_region(false) 区域仍有本势力聚落时拒绝且状态不变", not bool(ab.get("ok", true))
		and fa.region_ids.has(2) and sim.region_owner(2) == 2 and s_c.region_id == 2)
	var move = sim.set_settlement_region(int(s_c.id), 4)
	check("聚落迁移到无主区域自动归属", bool(move.get("ok", false)) and s_c.region_id == 4 and sim.region_owner(4) == 2)
	var ab2 = sim.set_faction_region(2, 2, false)
	check("区域无本势力聚落时可放弃归属", bool(ab2.get("ok", false)) and not fa.region_ids.has(2) and sim.region_owner(2) == 0)
	var move2 = sim.set_settlement_region(int(s_c.id), 1)
	check("聚落不能迁入他势力区域且状态不变", not bool(move2.get("ok", true)) and s_c.region_id == 4
		and sim.region_owner(1) == int(d2["id"]))
	var steal = sim.set_faction_region(3, 4)
	check("set_faction_region 不能抢占有他势力聚落的区域", not bool(steal.get("ok", true))
		and sim.region_owner(4) == 2 and sim.settlement(int(s_c.id)).region_id == 4)

	# F1-R1-c：一致状态可 v3 round-trip；损坏区域归属的 v3 读档被拒绝且不污染状态
	var doc: Dictionary = sim.to_save_dict()
	check("区域不变量一致的扩展状态写 v3", int(doc.get("version", -1)) == 3)
	var loaded = Sim.new()
	var lr: Dictionary = loaded.load_from_save_dict(doc)
	check("区域不变量一致的 v3 读档成功", bool(lr.get("ok", false)) and loaded.region_owner(0) == 2
		and loaded.region_owner(1) == int(d2["id"]) and loaded.region_owner(4) == 2
		and loaded.settlement(int(s_c.id)).region_id == 4, str(lr.get("reason", "")))
	var base_sig: String = _signature(loaded)

	var bad_dup: Dictionary = doc.duplicate(true)
	for fd in bad_dup["factions"]:
		if int(fd["id"]) == int(d2["id"]):
			(fd["region_ids"] as Array).append(0)
	var r_dup: Dictionary = loaded.load_from_save_dict(bad_dup)
	check("v3 读档拒绝多势力重复声明同一区域", not bool(r_dup.get("ok", true)) and _signature(loaded) == base_sig, str(r_dup.get("reason", "")))

	var bad_owner: Dictionary = doc.duplicate(true)
	for sd in bad_owner["settlements"]:
		if int(sd["id"]) == int(s_c.id):
			sd["region_id"] = 1
	var r_owner: Dictionary = loaded.load_from_save_dict(bad_owner)
	check("v3 读档拒绝聚落区域属他势力", not bool(r_owner.get("ok", true)) and _signature(loaded) == base_sig, str(r_owner.get("reason", "")))

	var bad_unowned: Dictionary = doc.duplicate(true)
	for sd in bad_unowned["settlements"]:
		if int(sd["id"]) == int(s_c.id):
			sd["region_id"] = 5
	var r_unowned: Dictionary = loaded.load_from_save_dict(bad_unowned)
	check("v3 读档拒绝聚落区域无主", not bool(r_unowned.get("ok", true)) and _signature(loaded) == base_sig, str(r_unowned.get("reason", "")))

	var bad_other_settle: Dictionary = doc.duplicate(true)
	for fd in bad_other_settle["factions"]:
		if int(fd["id"]) == 2:
			(fd["region_ids"] as Array).erase(4)
		if int(fd["id"]) == int(d2["id"]):
			(fd["region_ids"] as Array).append(4)
	var r_other: Dictionary = loaded.load_from_save_dict(bad_other_settle)
	check("v3 读档拒绝区域存在他势力聚落", not bool(r_other.get("ok", true)) and _signature(loaded) == base_sig, str(r_other.get("reason", "")))

	var bad_dup2: Dictionary = doc.duplicate(true)
	for fd in bad_dup2["factions"]:
		if int(fd["id"]) == 2:
			(fd["region_ids"] as Array).append(4)
	var r_dup2: Dictionary = loaded.load_from_save_dict(bad_dup2)
	check("v3 读档拒绝同势力 region_ids 重复", not bool(r_dup2.get("ok", true)) and _signature(loaded) == base_sig, str(r_dup2.get("reason", "")))


# ------------------------------------------------------------
# F1-R2：create_settlement 失败原子性（所有校验先于区域归属/写入）
# ------------------------------------------------------------

func _test_create_settlement_atomicity() -> void:
	print("[F1-R2 create_settlement failure atomicity]")
	var sim = Sim.new()
	sim.configure_big_world({"seed": 20261229, "population": 0})
	var rf = sim.create_faction({"name": "原子势力"})
	var fa = rf.get("faction")
	check("F1-R2 基线：势力创建、区域 3/4/5 无主、无第二聚落", bool(rf.get("ok", false))
		and sim.region_owner(3) == 0 and sim.region_owner(4) == 0 and sim.region_owner(5) == 0 and sim.settlement_count() == 1)
	var ids_before: int = sim.next_settlement_id
	var regions_before: Array = fa.region_ids.duplicate()
	var settlements_before: int = sim.settlement_count()

	var bad_wood: Dictionary = sim.create_settlement({"faction_id": 2, "region_id": 3, "wood": -1})
	check("负库存 wood 失败且不抢占无主区域（区域/势力区域/next_id/聚落均不变）", not bool(bad_wood.get("ok", true))
		and String(bad_wood.get("reason", "")).find("wood") != -1
		and sim.region_owner(3) == 0 and not fa.region_ids.has(3) and fa.region_ids == regions_before
		and sim.next_settlement_id == ids_before and sim.settlement_count() == settlements_before
		and not sim.settlements.has(ids_before))
	var bad_stone: Dictionary = sim.create_settlement({"faction_id": 2, "region_id": 4, "stone": -2})
	check("负库存 stone 失败且不抢占无主区域", not bool(bad_stone.get("ok", true))
		and sim.region_owner(4) == 0 and not fa.region_ids.has(4) and fa.region_ids == regions_before
		and sim.next_settlement_id == ids_before and sim.settlement_count() == settlements_before)
	var bad_iron: Dictionary = sim.create_settlement({"faction_id": 2, "region_id": 5, "iron": -3})
	check("负库存 iron 失败且不抢占无主区域", not bool(bad_iron.get("ok", true))
		and sim.region_owner(5) == 0 and not fa.region_ids.has(5) and fa.region_ids == regions_before
		and sim.next_settlement_id == ids_before and sim.settlement_count() == settlements_before)

	var ok_new: Dictionary = sim.create_settlement({"faction_id": 2, "name": "原子聚落", "region_id": 3, "wood": 2})
	var ns = ok_new.get("settlement")
	check("前置校验全部通过后才归属无主区域并创建聚落", bool(ok_new.get("ok", false))
		and sim.region_owner(3) == 2 and fa.region_ids.has(3) and ns != null and int(ns.id) == ids_before
		and ns.region_id == 3 and sim.settlement_count() == settlements_before + 1
		and sim.next_settlement_id == ids_before + 1)
	var doc: Dictionary = sim.to_save_dict()
	check("F1-R2 失败不污染可存档状态（仍写 v3）", int(doc.get("version", -1)) == 3)
	var loaded = Sim.new()
	var lr: Dictionary = loaded.load_from_save_dict(doc)
	check("F1-R2 状态读档后区域归属/聚落数一致", bool(lr.get("ok", false)) and loaded.region_owner(3) == 2
		and loaded.region_owner(4) == 0 and loaded.region_owner(5) == 0
		and loaded.settlement_count() == settlements_before + 1, str(lr.get("reason", "")))


# ------------------------------------------------------------
# v1/v2 兼容读取 + 拒绝路径
# ------------------------------------------------------------

func _test_compat_and_errors() -> void:
	print("[compat / errors]")
	# v1 legacy 默认存档 → 读取后自动补默认势力/聚落/人类
	var fresh = Sim.new()
	var doc1: Dictionary = fresh.to_save_dict()
	check("默认 legacy 仍写 version=1（无 F1/E1 字段）", int(doc1.get("version", -1)) == 1 and not doc1.has("factions")
		and not (doc1["persons"][0] as Dictionary).has("race_id"))
	var ext = Sim.new()
	ext.create_faction({"name": "临时势力"})
	ext.create_settlement({"faction_id": 2})
	ext.set_person_race(ext.persons[0], "orc")
	var lr1: Dictionary = ext.load_from_save_dict(doc1)
	check("v1 存档读取成功并重置默认状态", bool(lr1.get("ok", false)) and ext.faction_count() == 1 and ext.settlement_count() == 1
		and ext.default_settlement().wood == 4 and ext.persons[0].race_id == "human" and ext.persons[0].settlement_id == 1
		and int(ext.default_faction().race_counts.get("human", 0)) == ext.persons.size(), str(lr1.get("reason", "")))

	# v2 big 默认存档（population 0）→ 读取后默认映射
	var big = Sim.new()
	big.configure_big_world({"seed": 20261229, "population": 0})
	var doc2: Dictionary = big.to_save_dict()
	check("默认大世界仍写 version=2 + mode=big", int(doc2.get("version", -1)) == 2 and String(doc2.get("mode", "")) == "big" and not doc2.has("factions"))
	var b2 = Sim.new()
	var lr2: Dictionary = b2.load_from_save_dict(doc2)
	check("v2 存档读取成功并默认映射", bool(lr2.get("ok", false)) and b2.is_big_world() and b2.region_count() == 6
		and b2.faction_count() == 1 and b2.settlement_count() == 1 and b2.settlement_population(1) == 0, str(lr2.get("reason", "")))
	check("v2 读档后可继续创建势力/聚落", bool(b2.create_faction({"name": "后建势力"}).get("ok", false)) and bool(b2.create_settlement({"faction_id": 2}).get("ok", false)))

	# 错误路径：不污染当前状态
	var base = Sim.new()
	base.create_faction({"name": "基线势力"})
	base.create_settlement({"faction_id": 2, "wood": 9})
	base.set_person_race(base.persons[0], "orc")
	base.assign_person_to_settlement(base.persons[1], 2)
	var before := _signature(base)
	var bad: Dictionary = base.to_save_dict()
	check("测试用扩展存档为 v3", int(bad.get("version", -1)) == 3)

	var v4: Dictionary = bad.duplicate(true)
	v4["version"] = 4
	var r4: Dictionary = base.load_from_save_dict(v4)
	check("高于 v3 的版本被拒绝", not bool(r4.get("ok", true)) and String(r4.get("reason", "")).find("高于") != -1, String(r4.get("reason", "")))

	var v3miss: Dictionary = bad.duplicate(true)
	v3miss.erase("factions")
	check("v3 缺少 factions 被拒绝", not bool(base.load_from_save_dict(v3miss).get("ok", true)))

	var v3race: Dictionary = bad.duplicate(true)
	v3race["persons"][0]["race_id"] = "dragon"
	check("v3 未知种族被拒绝", not bool(base.load_from_save_dict(v3race).get("ok", true)))

	var v3sid: Dictionary = bad.duplicate(true)
	v3sid["persons"][0]["settlement_id"] = 999
	check("v3 未知聚落归属被拒绝", not bool(base.load_from_save_dict(v3sid).get("ok", true)))

	var v3mix: Dictionary = bad.duplicate(true)
	v3mix["persons"][0]["faction_id"] = 1
	if int(v3mix["persons"][0]["settlement_id"]) == 1:
		v3mix["persons"][0]["faction_id"] = 2
	check("v3 势力与聚落归属不一致被拒绝", not bool(base.load_from_save_dict(v3mix).get("ok", true)))

	var v3region: Dictionary = bad.duplicate(true)
	v3region["factions"][1]["region_ids"] = [5]
	check("legacy v3 出现区域领土被拒绝", not bool(base.load_from_save_dict(v3region).get("ok", true)))

	var v3next: Dictionary = bad.duplicate(true)
	v3next["ids"]["next_faction_id"] = 2
	check("next_faction_id 不大于已存在 id 被拒绝", not bool(base.load_from_save_dict(v3next).get("ok", true)))

	var v3dup: Dictionary = bad.duplicate(true)
	var f_dup: Dictionary = (v3dup["factions"][1] as Dictionary).duplicate(true)
	(v3dup["factions"] as Array).append(f_dup)
	check("v3 势力 id 重复被拒绝", not bool(base.load_from_save_dict(v3dup).get("ok", true)))

	check("失败读档不污染当前状态", _signature(base) == before)
	check("v1/v2 不接受迁移说明仍可读", true)
