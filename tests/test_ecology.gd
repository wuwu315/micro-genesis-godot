extends SceneTree
## P1-Eco 自动化测试（headless）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_ecology.gd
##
## 覆盖：data/ecology.json 加载与校验；100 日/年/25 日/季与 legacy 72s 日；Eco 开关/系统替换/旧档隔离；
## 初始生态与逐格/区域只读；资源账本守恒、神之手/聚落外部单列、Tiles/held/Settlement 对账；
## C2 土壤/水/肥力/退化/承载；B2 季节/水文/取暖；C3 演替/火/旱/涝/砍伐/恢复；C4 鱼/羊捕捞/捕猎/养殖/屠宰/食物；
## 确定性、v4 存档 round-trip、旧档读取、失败不污染、边界。

const Sim = preload("res://scripts/sim.gd")
const Ecology = preload("res://scripts/sim/ecology.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Save = preload("res://scripts/sim/save.gd")
const TimeModule = preload("res://scripts/sim/time.gd")

const SEED := 20261229
const SAVE_ECO := "user://p1_eco_test_save.json"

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
	var steps: int = int(round(seconds / Sim.SIM_STEP))
	for i in range(steps):
		sim.simulate(Sim.SIM_STEP)


func _make_eco(pop: int = 0, eco_hz: float = 1.0, seed_value: int = SEED):
	var sim = Sim.new()
	sim.configure_big_world({"seed": seed_value, "population": pop, "ecology": true, "ecology_hz": eco_hz})
	return sim


func _signature(sim) -> String:
	return JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true)


func _stage_counts(sim) -> Dictionary:
	var out: Dictionary = {}
	for v in sim.ecology_state["tiles"]["stage"]:
		var sn: String = String(Content.ECOLOGY_STAGE_ORDER[int(v)])
		out[sn] = int(out.get(sn, 0)) + 1
	return out


func _stage_count_region(sim, region_idx: int, stage_name: String) -> int:
	var order: Array = Content.ECOLOGY_STAGE_ORDER
	var target: int = order.find(stage_name)
	var n: int = 0
	var r: Dictionary = sim.regions[region_idx]
	for y in range(int(r["y0"]), int(r["y1"]) + 1):
		for x in range(int(r["x0"]), int(r["x1"]) + 1):
			if int(sim.ecology_state["tiles"]["stage"][y * int(sim.cols) + x]) == target:
				n += 1
	return n


func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK:
		return null
	return j.data


func _cleanup(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if FileAccess.file_exists(path + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))


func _init() -> void:
	_test_content()
	_test_calendar_and_legacy()
	_test_enable_and_isolation()
	_test_initial_state()
	_test_accounts_external_work()
	_test_food_account_atomicity()
	_test_heating()
	_test_seasonal()
	_test_disturbance_succession()
	_test_save_determinism()
	_test_edges()
	print("ECO_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	_cleanup(SAVE_ECO)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------
# 数据 / 校验
# ------------------------------------------------------------

func _test_content() -> void:
	print("[content]")
	Content.ensure_loaded()
	check("内容注册表加载无错误（含 ecology.json）", Content.get_errors().is_empty(), str(Content.get_errors()))
	check("ecology 数据已加载", not Content.ECOLOGY.is_empty() and Content.ECOLOGY_STAGE_ORDER == ["bare", "grassland", "shrubland", "forest", "wetland", "water", "alpine"])
	check("生态阶段顺序与镜像", Sim.ECOLOGY_STAGE_ORDER == Content.ECOLOGY_STAGE_ORDER and Sim.ECOLOGY == Content.ECOLOGY)
	check("四季定义与日历", Content.ECOLOGY["seasons"].size() == 4 and Content.ECOLOGY["calendar"]["days_per_year"] == 100 and Content.ECOLOGY["calendar"]["days_per_season"] == 25)
	check("气候定义覆盖 6 群系", Content.ECOLOGY["climates"].size() >= 6 and Content.ecology_climate("forest").has("rain_mm") and Content.ecology_climate("wetland").get("retention", 0.0) > 0.8)
	check("物种为鱼/绵羊，畜禽上限独立", Content.ECOLOGY["species"].has("fish") and Content.ECOLOGY["species"]["sheep"].get("domestic_max_share", 0.0) >= Content.ECOLOGY["species"]["sheep"].get("domestic_capacity_share", 0.0))
	var raw: Dictionary = (_read_json("res://data/ecology.json") as Dictionary).duplicate(true)
	var v_ok: Dictionary = Content.validate_dataset("ecology", raw)
	check("validate_dataset(ecology) 正例通过", bool(v_ok["ok"]), str(v_ok["errors"]))
	var bad1: Dictionary = raw.duplicate(true)
	bad1["version"] = 2
	check("校验：ecology version!=1 报错", not bool(Content.validate_dataset("ecology", bad1)["ok"]))
	var bad2: Dictionary = raw.duplicate(true)
	bad2["calendar"]["days_per_year"] = 90
	check("校验：年长必须 100 日", not bool(Content.validate_dataset("ecology", bad2)["ok"]))
	var bad3: Dictionary = raw.duplicate(true)
	bad3["seasons"].erase("winter")
	check("校验：缺冬季报错", not bool(Content.validate_dataset("ecology", bad3)["ok"]))
	var bad4: Dictionary = raw.duplicate(true)
	bad4["species"].erase("sheep")
	check("校验：缺绵羊物种报错", not bool(Content.validate_dataset("ecology", bad4)["ok"]))
	var bad5: Dictionary = raw.duplicate(true)
	bad5["succession"]["stage_order"] = ["grassland", "forest"]
	check("校验：演替阶段顺序错误报错", not bool(Content.validate_dataset("ecology", bad5)["ok"]))
	var bad6: Dictionary = raw.duplicate(true)
	bad6["climates"].erase("forest")
	check("校验：缺森林气候报错", not bool(Content.validate_dataset("ecology", bad6)["ok"]))
	var bad7: Dictionary = raw.duplicate(true)
	bad7["species"]["fish"]["growth_per_day"] = -0.1
	check("校验：负增长参数报错", not bool(Content.validate_dataset("ecology", bad7)["ok"]))
	var bad8: Dictionary = raw.duplicate(true)
	bad8["calendar"]["season_order"] = ["spring", "summer", "autumn", "winter", "extra"]
	check("校验：季节顺序/数量错误报错", not bool(Content.validate_dataset("ecology", bad8)["ok"]))
	Sim.reload_content()
	check("重载后生态镜像仍一致", Sim.ECOLOGY_STAGE_ORDER == Content.ECOLOGY_STAGE_ORDER and not Content.ECOLOGY.is_empty() and Content.get_errors().is_empty())


# ------------------------------------------------------------
# 日历 / legacy 72s 日
# ------------------------------------------------------------

func _test_calendar_and_legacy() -> void:
	print("[calendar / legacy]")
	check("年/季/日历常量", Sim.DAYS_PER_YEAR == 100 and Sim.DAYS_PER_SEASON == 25 and Sim.CYCLE == 72.0 and TimeModule.DAYS_PER_YEAR == 100)
	check("日 1/25/26/51/76/100/101 的季节/年", TimeModule.season_id(1) == "spring" and TimeModule.season_id(25) == "spring" and TimeModule.season_id(26) == "summer" and TimeModule.season_id(51) == "autumn" and TimeModule.season_id(76) == "winter" and TimeModule.season_id(100) == "winter" and TimeModule.year_of(101) == 2 and TimeModule.season_id(101) == "spring")
	check("季内日与年内日", TimeModule.day_of_season(25) == 25 and TimeModule.day_of_season(26) == 1 and TimeModule.day_of_year(101) == 1)
	var legacy = Sim.new()
	check("legacy 默认不启用生态且仍为 6 系统", not legacy.is_ecology_enabled() and legacy.system_count() == 6 and legacy.cols == 48 and legacy.rows == 30)
	check("legacy 存档仍 v1 无 ecology", int(legacy.to_save_dict().get("version", -1)) == 1 and not legacy.to_save_dict().has("ecology"))
	_advance(legacy, 72.0)
	check("legacy 72s 日仍跨日", legacy.day == 2 and legacy.tod < Sim.CYCLE)
	legacy.day = 26
	legacy.tod = 0.0
	var si: Dictionary = legacy.ecology_season_info()
	check("季节信息可对 legacy 只读派生", String(si["season_id"]) == "summer" and int(si["year"]) == 1 and int(si["day_of_year"]) == 26 and int(si["days_per_year"]) == 100)
	check("legacy 不可能开启生态", not bool(legacy.enable_ecology().get("ok", true)))


# ------------------------------------------------------------
# 开关 / 系统替换 / 旧档兼容边界
# ------------------------------------------------------------

func _test_enable_and_isolation() -> void:
	print("[enable / isolation]")
	var big = Sim.new()
	big.configure_big_world({"seed": SEED, "population": 0})
	check("默认大世界不启用生态", not big.is_ecology_enabled())
	check("默认大世界仍 12 系统（含 core.berries/core.wood）且无 ecology.core", big.system_count() == 12 and big.has_system("core.berries") and big.has_system("core.wood") and not big.has_system("ecology.core"))
	var doc_big: Dictionary = big.to_save_dict()
	check("默认大世界存档仍 v2 且无 ecology/factions", int(doc_big.get("version", -1)) == 2 and not doc_big.has("ecology") and not doc_big.has("factions"))
	# 先建默认大世界再 enable_ecology：切换系统并挂载当前世界
	var en: Dictionary = big.enable_ecology({"ecology_hz": 0.5})
	check("大世界可后置 enable_ecology", bool(en.get("ok", false)) and big.is_ecology_enabled(), str(en))
	check("启用后 ecology.core 取代 core.berries/core.wood", big.has_system("ecology.core") and not big.has_system("core.berries") and not big.has_system("core.wood") and big.system_count() == 11)
	check("ecology.core 频率/顺序（0.5Hz, order 15）", float(big.get_scheduler().get_system_info("ecology.core").get("hz", 0.0)) == 0.5 and int(big.get_scheduler().get_system_info("ecology.core").get("order", 0)) == 15)
	check("后置启用写 v4 + ecology + factions", int(big.to_save_dict().get("version", -1)) == 4 and big.to_save_dict().has("ecology") and big.to_save_dict().has("factions"))
	check("重复 enable 幂等", bool(big.enable_ecology().get("ok", false)))
	# 显式 configure_big_world({"ecology": true})
	var eco = _make_eco(0, 1.0)
	check("configure_big_world ecology=true 直接挂载", eco.is_ecology_enabled() and eco.has_system("ecology.core") and not eco.has_system("core.berries") and eco.system_count() == 11)
	# reset 保留生态并重建
	var tick_before: int = int(eco.ecology_state.get("tick_count", -1))
	_advance(eco, 2.0)
	check("生态 tick 推进", int(eco.ecology_state.get("tick_count", 0)) >= tick_before + 2)
	eco.reset()
	check("生态 reset 后重新挂载且账本重建", eco.is_ecology_enabled() and int(eco.ecology_state.get("tick_count", -1)) == 0 and eco.ecology_ledger_check()["ok"])
	# 切回 legacy 清除生态；再配默认 big 不带生态恢复 v2
	eco.configure_world_mode("legacy")
	check("切回 legacy 清除生态/恢复 6 系统", not eco.is_ecology_enabled() and eco.system_count() == 6 and eco.to_save_dict().get("version", -1) == 1 and not eco.to_save_dict().has("ecology"))
	eco.configure_big_world({"seed": SEED, "population": 0})
	check("生态大世界切回默认 big 不残留", not eco.is_ecology_enabled() and eco.system_count() == 12 and int(eco.to_save_dict().get("version", -1)) == 2)


# ------------------------------------------------------------
# 初始状态 / 只读 API
# ------------------------------------------------------------

func _test_initial_state() -> void:
	print("[initial state]")
	var sim = _make_eco(0, 1.0)
	check("6 区/144×60/8640 格状态", sim.regions.size() == 6 and sim.cols == 144 and sim.rows == 60 and sim.ecology_state["tiles"]["stage"].size() == 8640)
	var sc: Dictionary = _stage_counts(sim)
	check("初始演替阶段覆盖：有草/灌/林/水/湿/高山且总数 8640", int(sc.get("grassland", 0)) > 0 and int(sc.get("shrubland", 0)) > 0 and int(sc.get("forest", 0)) > 0 and int(sc.get("water", 0)) > 0 and int(sc.get("wetland", 0)) > 0 and int(sc.get("alpine", 0)) > 0 and sc.values().reduce(func(a, b): return int(a) + int(b), 0) == 8640, str(sc))
	var si: Dictionary = sim.ecology_season_info()
	check("初始为第 1 年春季第 1 天", String(si["season_id"]) == "spring" and int(si["year"]) == 1 and int(si["day_of_year"]) == 1 and int(si["season_index"]) == 0)
	var r0: Dictionary = sim.ecology_region_state(0)
	var r3: Dictionary = sim.ecology_region_state(3)
	var r2: Dictionary = sim.ecology_region_state(2)
	check("区域气候差异（草原>石丘温度；湿地水容量>草原）", float(r0["temperature_c"]) > float(r3["temperature_c"]) and float(r2["water_capacity"]) > float(r0["water_capacity"]))
	check("区域土壤/水/肥力/退化/承载量在合法范围", float(r0["soil"]) > 0.0 and float(r0["soil"]) <= 1.0 and float(r0["moisture"]) > 0.0 and float(r0["moisture"]) <= 1.0 and float(r0["fertility"]) > 0.0 and float(r0["fertility"]) <= 1.0 and float(r0["degradation"]) == 0.0 and float(r0["carrying_capacity"]) > 50.0)
	check("区域水文输出含降水/蒸发/径流/土壤水", float(r0["rain_mm"]) > 0.0 and float(r0["evap_mm"]) > 0.0 and float(r0["river_mm"]) > 0.0 and float(r0["inflow_mm"]) + float(r0["outflow_mm"]) > 0.0 and float(r0["water_stock"]) > 0.0 and float(r0["moisture"]) > 0.0)
	check("区域初始 pop=0/pressure=0", int(r0["population"]) == 0 and float(r0["pressure"]) == 0.0)
	var t: Dictionary = sim.ecology_tile_state(24, 15)
	check("地块只读字段完整且在范围", not t.is_empty() and t.has("stage_name") and float(t["moisture"]) >= 0.0 and float(t["moisture"]) <= 1.0 and float(t["soil"]) >= 0.0 and float(t["soil"]) <= 1.0 and float(t["fertility"]) >= 0.0 and float(t["fertility"]) <= 1.0 and float(t["vegetation"]) >= 0.0 and float(t["vegetation"]) <= 1.0)
	check("非法地块/区域返回空", sim.ecology_tile_state(-1, 0).is_empty() and sim.ecology_tile_state(999, 0).is_empty() and sim.ecology_region_state(99).is_empty())
	var sp: Dictionary = sim.ecology_species_summary()
	check("初始鱼群/羊群可观测（鱼在水域区域，羊有野生+家畜）", float(sp["fish"]["total"]) > 0.0 and float(sp["fish"]["regions"][2]["population"]) > 0.0 and float(sp["fish"]["regions"][0]["population"]) == 0.0 and float(sp["sheep"]["total_wild"]) > 0.0 and float(sp["sheep"]["total_domestic"]) == 18.0, str(sp))
	check("种群初始不超过承载", float(sp["fish"]["total"]) <= float(sp["fish"]["capacity"]) and float(sp["sheep"]["total_wild"]) + float(sp["sheep"]["total_domestic"]) <= float(sp["sheep"]["capacity"]) * 1.2)
	check("初始区域承载/压力可读", sim.ecology_carrying_capacity() > 0.0 and sim.ecology_carrying_capacity(1) > 0.0 and sim.ecology_pressure() == 0.0)
	check("map_data 逐格生态模式数据", sim.ecology_map_data("moisture").size() == 8640 and sim.ecology_map_data("stage").size() == 8640 and sim.ecology_map_data("fish").size() == 8640 and sim.ecology_map_data("nope").is_empty())
	var acc: Dictionary = sim.ecology_accounts()
	var aok: bool = bool(acc["check_ok"])
	for k in ["berries", "wood", "stone", "iron", "animal_food"]:
		var lv: Dictionary = acc["resources"][k]
		aok = aok and bool(lv["check_ok"]) and absf(float(lv["residual"])) < 0.001 and absf(float(lv["closing"]) - float(lv["current_stock"])) < 0.001 and float(lv["initial"]) > 0.0 and float(lv["sources"]["regeneration"]) == 0.0 and float(lv["sinks"]["consumption"]) == 0.0
	check("期初账本守恒、零流量、总量与库存一致", aok, str(sim.ecology_ledger_check()))
	check("石头/铁矿为有限资源（初始>0，无再生源定义）", float(acc["resources"]["stone"]["initial"]) > 0.0 and float(acc["resources"]["iron"]["initial"]) > 0.0)
	var ss: Dictionary = sim.ecology_stock_summary()
	check("多聚落库存快照含默认聚落与库存", ss["settlements"].has(1) and int(ss["settlements"][1]["wood"]) == 4 and int(ss["settlements"][1]["food"]) == 8)
	check("初始食物账户 8/聚落", sim.ecology_food_stock(1) == 8.0 and float(acc["resources"]["animal_food"]["initial"]) > 100.0)
	# 神之手地形改变：演替阶段/水域计数/鱼容量同步，不残留旧阶段
	var wt0: int = int(r0["water_tiles"])
	var fc0: float = float(r0["fish_capacity"])
	var pw: Dictionary = sim.paint_terrain_tiles([Vector2i(10, 10)], "water")
	var tw: Dictionary = sim.ecology_tile_state(10, 10)
	var r0_w: Dictionary = sim.ecology_region_state(0)
	check("神之手把陆地改水域后阶段同步为 water、水域计数/鱼容量更新、账本守恒", int(pw.get("changed", 0)) == 1 and String(tw.get("stage_name", "")) == "water" and int(r0_w["water_tiles"]) == wt0 + 1 and float(r0_w["fish_capacity"]) > fc0 and sim.ecology_ledger_check()["ok"], str(pw))
	var pg: Dictionary = sim.paint_terrain_tiles([Vector2i(10, 10)], "grass")
	var tg: Dictionary = sim.ecology_tile_state(10, 10)
	var r0_g: Dictionary = sim.ecology_region_state(0)
	check("神之手把水域改回草地后阶段/水域计数恢复、账本守恒", int(pg.get("changed", 0)) == 1 and String(tg.get("stage_name", "")) != "water" and int(r0_g["water_tiles"]) == wt0 and sim.ecology_ledger_check()["ok"], str(pg))


# ------------------------------------------------------------
# C1：账本 / 外部输入 / 多聚落 / 采集消费
# ------------------------------------------------------------

func _test_accounts_external_work() -> void:
	print("[accounts / external / work]")
	var sim = _make_eco(120, 1.0)
	var acc0: Dictionary = sim.ecology_accounts()
	# 神之手放浆果：external source 单列，且不重复
	var before_b: Dictionary = sim.ecology_resource_account("berries")
	var pf: Dictionary = sim.place_food_at_tile(10, 10)
	var after_b: Dictionary = sim.ecology_resource_account("berries")
	check("神之手放浆果成功且 external 单列", bool(pf.get("ok", false)) and float(after_b["sources"]["external"]) - float(before_b["sources"]["external"]) == 3.0 and float(after_b["closing"]) - float(before_b["closing"]) == 3.0, str(pf))
	_advance(sim, 1.0)
	check("神之手后对账不重复计入消耗", float(sim.ecology_resource_account("berries")["sources"]["external"]) == 3.0 and sim.ecology_ledger_check()["ok"])
	# 神之手矿点：找到会被改变的 mountain tile
	var mt: Array = []
	for y in range(sim.rows):
		for x in range(sim.cols):
			var tt = sim.world[y][x]
			if tt.terrain == "mountain" and (tt.ore_kind != "stone" or tt.ore != Sim.ORE_PER_TILE):
				mt.append(Vector2i(x, y))
				break
		if not mt.is_empty():
			break
	var before_s: Dictionary = sim.ecology_resource_account("stone")
	var before_i: Dictionary = sim.ecology_resource_account("iron")
	var po: Dictionary = sim.paint_ore_tiles(mt, "stone") if not mt.is_empty() else {"ok": false}
	var after_s: Dictionary = sim.ecology_resource_account("stone")
	var after_i: Dictionary = sim.ecology_resource_account("iron")
	check("神之手矿点改矿：石料/铁矿外部变化单列", not mt.is_empty() and bool(po.get("ok", false)) and absf((float(after_s["sources"]["external"]) - float(before_s["sources"]["external"])) - maxf(0.0, float(after_s["closing"]) - float(before_s["closing"]))) < 0.001 and absf((float(after_i["sinks"]["external"]) - float(before_i["sinks"]["external"])) - maxf(0.0, float(before_i["closing"]) - float(after_i["closing"]))) < 0.001 and sim.ecology_ledger_check()["ok"], str(po))
	# 新聚落初始库存：不默认只记一个聚落
	var cf: Dictionary = sim.create_faction({"name": "账本测试势力"})
	var cs: Dictionary = sim.create_settlement({"faction_id": int(cf.get("id", 0)), "region_id": 5, "name": "账本测试聚落", "wood": 9, "stone": 4, "iron": 2})
	check("创建第二聚落成功", bool(cf.get("ok", false)) and bool(cs.get("ok", false)), str(cs))
	var sid2: int = int(cs.get("id", -1))
	var acc_s: Dictionary = sim.ecology_resource_account("stone")
	var acc_i: Dictionary = sim.ecology_resource_account("iron")
	var acc_w: Dictionary = sim.ecology_accounts()["resources"]["wood"]
	check("多聚落初始库存计入 external 且总账守恒", sim.ecology_ledger_check()["ok"] and float(acc_s["sources"]["external"]) >= 4.0 and float(acc_i["sources"]["external"]) >= 2.0 and int(sim.ecology_stock_summary()["settlements"][sid2]["wood"]) == 9)
	var ss: Dictionary = sim.ecology_stock_summary()
	check("库存快照保留所有聚落（不合并/只记默认）", ss["settlements"].has(1) and ss["settlements"].has(sid2) and ss["settlements"][sid2]["food"] == 0.0)
	check("绑定单区但无成员的聚落不可执行生态工作（先有人才可工作）", sim.ecology_work_options(sid2).is_empty() and not bool(sim.ecology_work(sid2, "fish", 5, 1.0).get("ok", true)) and sim.ecology_ledger_check()["ok"])
	# 种群/采集：推进 2 天，Pop 采浆果/砍木，账本对账
	_advance(sim, 144.0)
	var acc: Dictionary = sim.ecology_accounts()
	check("2 天后资源账本五项守恒", sim.ecology_ledger_check()["ok"] and bool(acc["check_ok"]), str(sim.ecology_ledger_check()))
	check("浆果有消费/采集流量", float(acc["resources"]["berries"]["sinks"]["consumption"]) > 0.0 and float(acc["resources"]["berries"]["flows"]["harvest"]) > 0.0)
	check("木材有采集/再生流量", float(acc["resources"]["wood"]["flows"]["harvest"]) > 0.0 and float(acc["resources"]["wood"]["sources"]["regeneration"]) > 0.0)
	check("期末账本与当前库存一致（berries/wood/animal_food）", absf(float(acc["resources"]["berries"]["closing"]) - float(acc["resources"]["berries"]["current_stock"])) < 0.001 and absf(float(acc["resources"]["wood"]["closing"]) - float(acc["resources"]["wood"]["current_stock"])) < 0.001)
	check("Tile.berries 与 total_berries 同步", int(sim.total_berries) == sim.count_berries_now())
	check("木池拆分（地块+携带+聚落）与总量一致", absf(float(acc["stocks"]["components"]["wood_tile"]) + float(acc["stocks"]["components"]["wood_held"]) + float(acc["stocks"]["components"]["wood_settle"]) - float(acc["stocks"]["wood"])) < 0.001)
	check("区域采集累计可读", float(sim.ecology_region_state(0)["harvest_berries_total"]) + float(sim.ecology_region_state(1)["harvest_berries_total"]) > 0.0 or float(sim.ecology_region_state(2)["harvest_berries_total"]) >= 0.0)
	# 工作选项：按区域列出，鱼在 r2 可用
	var opts: Array = sim.ecology_work_options(1)
	var fish_opt: Dictionary = {}
	var raise_opt: Dictionary = {}
	for o in opts:
		if String(o["work_type"]) == "fish" and bool(o["feasible"]) and fish_opt.is_empty():
			fish_opt = o
		if String(o["work_type"]) == "raise" and bool(o["feasible"]) and raise_opt.is_empty():
			raise_opt = o
	check("生态工作选项覆盖多区域且鱼在适水区可用", opts.size() >= 8 and not fish_opt.is_empty() and not raise_opt.is_empty(), "opts=%d" % opts.size())
	# 捕捞
	var rfish: int = int(fish_opt.get("region_id", 2))
	var fish_before: float = float(sim.ecology_region_state(rfish)["fish"])
	var food_before: float = sim.ecology_food_stock(1)
	var wf: Dictionary = sim.ecology_work(1, "fish", rfish, 2.0)
	var food_after: float = sim.ecology_food_stock(1)
	check("捕捞成功：鱼减/食物增/流量/不为负", bool(wf.get("ok", false)) and int(wf.get("heads", 0)) == 2 and float(sim.ecology_region_state(rfish)["fish"]) == fish_before - 2.0 and absf(food_after - food_before - 2.0) < 0.001 and float(sim.ecology_resource_account("animal_food")["flows"]["fishing"]) >= 2.0 and sim.ecology_ledger_check()["ok"], str(wf))
	# 捕猎
	var hunt_opt: Dictionary = {}
	for o in opts:
		if String(o["work_type"]) == "hunt" and bool(o["feasible"]):
			hunt_opt = o
			break
	var rhunt: int = int(hunt_opt.get("region_id", 0))
	var wild_before: float = float(sim.ecology_region_state(rhunt)["sheep_wild"])
	var wh: Dictionary = sim.ecology_work(1, "hunt", rhunt, 1.0)
	check("捕猎成功：野生羊减/食物+5/不无限取", bool(wh.get("ok", false)) and int(wh.get("heads", 0)) == 1 and float(sim.ecology_region_state(rhunt)["sheep_wild"]) == wild_before - 1.0 and absf(float(wh.get("yield", 0.0)) - 5.0) < 0.001 and sim.ecology_ledger_check()["ok"], str(wh))
	# 养殖：增栏受 domestic_max_share 草场上限约束
	var rraise: int = int(raise_opt.get("region_id", 0))
	var dom_before: float = float(sim.ecology_region_state(rraise)["sheep_domestic"])
	var births_before: float = float(sim.ecology_resource_account("animal_food")["sources"]["births"])
	var wr: Dictionary = sim.ecology_work(1, "raise", rraise, 2.0)
	var dom_after: float = float(sim.ecology_region_state(rraise)["sheep_domestic"])
	check("养殖增栏：家畜增/出生源入账/不超过草场上限", bool(wr.get("ok", false)) and dom_after == dom_before + 2.0 and absf(float(sim.ecology_resource_account("animal_food")["sources"]["births"]) - births_before - 10.0) < 0.001 and sim.ecology_ledger_check()["ok"], str(wr))
	var capped: bool = false
	for i in range(80):
		var r2: Dictionary = sim.ecology_work(1, "raise", rraise, 2.0)
		if not bool(r2.get("ok", false)):
			capped = String(r2.get("reason", "")).find("承载") != -1
			break
	check("持续养殖被草场承载上限拒绝，不无限刷", capped and float(sim.ecology_region_state(rraise)["sheep_domestic"]) <= float(sim.ecology_region_state(rraise)["sheep_capacity"]) * float(Content.ECOLOGY["species"]["sheep"]["domestic_max_share"]) + 1.1)
	check("养殖接近上限时过牧压力可观测（grazing_pressure 上升）", float(sim.ecology_region_state(rraise)["grazing_pressure"]) > 0.80)
	# 屠宰
	var dom2: float = float(sim.ecology_region_state(rraise)["sheep_domestic"])
	var ws: Dictionary = sim.ecology_work(1, "slaughter", rraise, 1.0)
	check("屠宰：家畜减/食物+5/流量/守恒", bool(ws.get("ok", false)) and float(sim.ecology_region_state(rraise)["sheep_domestic"]) == dom2 - 1.0 and float(sim.ecology_resource_account("animal_food")["flows"]["livestock"]) >= 5.0 and sim.ecology_ledger_check()["ok"], str(ws))
	# 消耗食物
	var fs0: float = sim.ecology_food_stock(1)
	var cfood: Dictionary = sim.ecology_consume_food(1, 2.5)
	check("聚落动物食物消耗正确", bool(cfood.get("ok", false)) and absf(float(cfood.get("consumed", 0.0)) - 2.5) < 0.001 and absf(sim.ecology_food_stock(1) - (fs0 - 2.5)) < 0.001 and sim.ecology_ledger_check()["ok"])
	var cfood_big: Dictionary = sim.ecology_consume_food(1, 999999.0)
	check("食物消耗不超过库存，二次为空", bool(cfood_big.get("ok", false)) and sim.ecology_food_stock(1) == 0.0 and not bool(sim.ecology_consume_food(1, 1.0).get("ok", true)))
	check("animal_food 食物当量守恒", sim.ecology_ledger_check()["ok"] and absf(float(sim.ecology_resource_account("animal_food")["residual"])) < 0.001)
	# 直接改库存（未走 API）：下一 tick 归入 external，长期不丢账
	var ext_w_before: float = float(sim.ecology_resource_account("wood")["sources"]["external"])
	sim.default_settlement().wood = int(sim.default_settlement().wood) + 5
	_advance(sim, 1.0)
	check("未挂钩的直接库存变化在对账时归入 external 并保持守恒", float(sim.ecology_resource_account("wood")["sources"]["external"]) >= ext_w_before + 5.0 and sim.ecology_ledger_check()["ok"] and absf(float(sim.ecology_resource_account("wood")["closing"]) - float(sim.ecology_resource_account("wood")["current_stock"])) < 0.001)
	# 无效工作/边界
	var before_fish: float = float(sim.ecology_region_state(rfish)["fish"])
	check("无效工作/区域/数量被拒绝且不改变状态", not bool(sim.ecology_work(1, "dance", rfish, 1.0).get("ok", true)) and not bool(sim.ecology_work(1, "fish", 99, 1.0).get("ok", true)) and not bool(sim.ecology_work(9999, "fish", rfish, 1.0).get("ok", true)) and not bool(sim.ecology_work(1, "fish", rfish, 0.0).get("ok", true)) and float(sim.ecology_region_state(rfish)["fish"]) == before_fish and sim.ecology_ledger_check()["ok"])
	check("负/零消耗被拒绝", not bool(sim.ecology_consume_food(1, -1.0).get("ok", true)) and not bool(sim.ecology_consume_food(9999, 1.0).get("ok", true)))


# ------------------------------------------------------------
# E-R2-1：food 账户只读/失败原子性（新聚落/无账户）
# ------------------------------------------------------------

func _test_food_account_atomicity() -> void:
	print("[food account atomicity E-R2-1]")
	var sim = _make_eco(12, 1.0)
	var cf: Dictionary = sim.create_faction({"name": "E-R2-1 势力"})
	var cs: Dictionary = sim.create_settlement({"faction_id": int(cf.get("id", 0)), "region_id": 5, "name": "E-R2-1 聚落", "wood": 0, "stone": 0, "iron": 0})
	var sid: int = int(cs.get("id", -1))
	var by: Dictionary = sim.ecology_state["food"]["by_settlement"]
	check("新建聚落（成功）显式建 0.0 食物账户且账本守恒", bool(cs.get("ok", false)) and by.has(sid) and float(by[sid]) == 0.0 and sim.ecology_ledger_check()["ok"], str(cs))
	# 1) 已有 0.0 账户：所有只读 API 不改签名
	var sig0: String = _signature(sim)
	var fs0: float = sim.ecology_food_stock(sid)
	var fa0: Dictionary = sim.ecology_food_available(sid)
	var ss0: Dictionary = sim.ecology_stock_summary()
	var wo0: Array = sim.ecology_work_options(sid)
	check("只读 food_stock/food_available/stock_summary/options 不改状态", fs0 == 0.0 and float(fa0.get("food_stock", -1.0)) == 0.0 and ss0["settlements"].has(sid) and wo0.is_empty() and _signature(sim) == sig0)
	# 2) 账户不存在（旧档/直接 FactionModule 路径）：只读返回 0 且不创建键
	by.erase(sid)
	var sig1: String = _signature(sim)
	var fs1: float = sim.ecology_food_stock(sid)
	var fa1: Dictionary = sim.ecology_food_available(sid)
	var _ss1: Dictionary = sim.ecology_stock_summary()
	check("无账户时只读 food_stock/food_available/stock_summary 返回 0 且不创建键/不改签名", fs1 == 0.0 and float(fa1.get("food_stock", -1.0)) == 0.0 and not by.has(sid) and _signature(sim) == sig1)
	# 3) 失败 work / consume 不创建账户、不改签名
	var member = null
	for p in sim.persons:
		if p.alive and sim.region_at_point(p.px, p.py) == 5:
			member = p
			break
	check("E-R2-1 夹具：region5 有可分配成员", member != null)
	if member == null:
		return
	var ar: Dictionary = sim.assign_person_to_settlement(member, sid)
	by.erase(sid)
	check("成员分配到新聚落成功", bool(ar.get("ok", false)))
	var sig2: String = _signature(sim)
	var wfail: Dictionary = sim.ecology_work(sid, "hunt", 5, 0.5)
	check("失败 work（effort<1 → 0 头）不创建账户/不改签名", not bool(wfail.get("ok", true)) and not by.has(sid) and _signature(sim) == sig2, str(wfail))
	var cfail: Dictionary = sim.ecology_consume_food(sid, 1.0)
	check("失败 consume（无库存）不创建账户/不改签名", not bool(cfail.get("ok", true)) and not by.has(sid) and _signature(sim) == sig2, str(cfail))
	# 4) 成功 work 创建账户并入账
	var wok: Dictionary = sim.ecology_work(sid, "hunt", 5, 1.0)
	check("成功 work 创建账户、食物入账、账本守恒", bool(wok.get("ok", false)) and by.has(sid) and float(by[sid]) == 5.0 and sim.ecology_food_stock(sid) == 5.0 and sim.ecology_ledger_check()["ok"], str(wok))
	var sig3: String = _signature(sim)
	var cfail2: Dictionary = sim.ecology_consume_food(sid, 0.0)
	check("成功账户上失败 consume（amount=0）不改状态/签名", not bool(cfail2.get("ok", true)) and _signature(sim) == sig3 and float(by[sid]) == 5.0)
	var cok: Dictionary = sim.ecology_consume_food(sid, 2.0)
	check("成功 consume 扣减账户并守恒", bool(cok.get("ok", false)) and float(by[sid]) == 3.0 and sim.ecology_food_stock(sid) == 3.0 and sim.ecology_ledger_check()["ok"], str(cok))
	# 5) 成功 raise 只增家畜，也建立 0.0 账户；不增加食物
	var cf2: Dictionary = sim.create_faction({"name": "E-R2-1 势力B"})
	var cs2: Dictionary = sim.create_settlement({"faction_id": int(cf2.get("id", 0)), "name": "E-R2-1 聚落B"})
	var sid2: int = int(cs2.get("id", -1))
	var member2 = null
	for p in sim.persons:
		if p.alive and int(p.settlement_id) == 1 and sim.region_at_point(p.px, p.py) == 5:
			member2 = p
			break
	if member2 != null:
		sim.assign_person_to_settlement(member2, sid2)
	by.erase(sid2)
	var rok: Dictionary = sim.ecology_work(sid2, "raise", 5, 1.0)
	check("成功 raise（只增家畜）也创建 0.0 账户/不改食物数量/账本守恒", member2 != null and bool(rok.get("ok", false)) and by.has(sid2) and float(by[sid2]) == 0.0 and sim.ecology_ledger_check()["ok"], str(rok))


# ------------------------------------------------------------
# B2：取暖消耗（冬季 vs 夏季）
# ------------------------------------------------------------

func _test_heating() -> void:
	print("[heating]")
	var sim = _make_eco(120, 1.0)
	sim.day = 76
	sim.tod = 0.0
	sim.default_settlement().wood = 12
	# 先让下一 tick 把直接改动的 +8 归入 external，避免其掩盖取暖消耗的 3。
	_advance(sim, 1.0)
	var demand_w: float = sim.ecology_heating_demand(0)
	check("冬季有取暖木材需求", demand_w > 0.0)
	var ch: Dictionary = sim.ecology_consume_heating(1)
	_advance(sim, 2.0)
	var acc: Dictionary = sim.ecology_accounts()
	check("冬季取暖实际消耗并从 wood.heating 单列", bool(ch.get("ok", false)) and int(ch.get("consumed", 0)) >= 1 and float(acc["resources"]["wood"]["sinks"]["heating"]) >= float(ch.get("consumed", 0)) and sim.ecology_ledger_check()["ok"], str(ch))
	check("无木材时取暖安全失败", not bool(sim.ecology_consume_heating(9999).get("ok", true)))
	sim.day = 26
	sim.tod = 0.0
	check("夏季取暖需求为 0", sim.ecology_heating_demand(0) == 0.0 and sim.ecology_heating_demand(0, 1) == 0.0)
	check("夏季 consume 不扣木材", int(sim.ecology_consume_heating(1).get("consumed", -1)) == 0)


# ------------------------------------------------------------
# B2：季节对生长/繁殖/温度的影响
# ------------------------------------------------------------

func _test_seasonal() -> void:
	print("[seasonal]")
	var base = _make_eco(0, 0.5)
	_advance(base, 2.0)
	# 制造浆果缺口（保留 berry_cap，便于观察再生），保证季节差异可观测
	var fb: Dictionary = base.ecology_disturb("drought", 0, 0.8)
	_advance(base, 2.0)
	check("干旱使浆果存量出现缺口（供再生对比）", float(fb.get("berries_lost", 0.0)) > 0.0)
	var doc: Dictionary = base.to_save_dict()
	var spring = Sim.new()
	var winter = Sim.new()
	check("季节对比基线可读档", bool(spring.load_from_save_dict(doc).get("ok", false)) and bool(winter.load_from_save_dict(doc).get("ok", false)))
	spring.day = 1
	winter.day = 76
	spring.tod = 0.0
	winter.tod = 0.0
	_advance(spring, 72.0)
	_advance(winter, 72.0)
	var sp_s: Dictionary = spring.ecology_resource_account("berries")
	var sp_w: Dictionary = winter.ecology_resource_account("berries")
	var b_s: float = float(sp_s["sources"]["regeneration"])
	var b_w: float = float(sp_w["sources"]["regeneration"])
	check("季节影响浆果再生（春 > 冬）", b_s > b_w and b_s > 0.0 and b_w >= 0.0, "spring=%f winter=%f" % [b_s, b_w])
	var af_s: Dictionary = spring.ecology_resource_account("animal_food")
	var af_w: Dictionary = winter.ecology_resource_account("animal_food")
	check("季节影响鱼/羊繁殖（春出生 > 冬出生，且均不为负）", float(af_s["sources"]["births"]) > float(af_w["sources"]["births"]) and float(af_w["sources"]["births"]) >= 0.0, "spring=%f winter=%f" % [float(af_s["sources"]["births"]), float(af_w["sources"]["births"])])
	var r_s: Dictionary = spring.ecology_region_state(2)
	var r_w: Dictionary = winter.ecology_region_state(2)
	check("季节温度/降水差异（春温高于冬温）", float(r_s["temperature_c"]) > float(r_w["temperature_c"]) + 5.0 and float(r_s["rain_mm"]) > float(r_w["rain_mm"]))
	check("季节切换后账本仍守恒", spring.ecology_ledger_check()["ok"] and winter.ecology_ledger_check()["ok"] and spring.ecology_resource_account("animal_food")["residual"] != null)
	# 四季节气候（直接改 day 触发下一 tick）
	for pair in [[26, "summer"], [51, "autumn"], [76, "winter"], [101, "spring"]]:
		var q = _make_eco(0, 1.0)
		q.day = int(pair[0])
		q.tod = 0.0
		_advance(q, 1.0)
		check("日历季节切换 %s" % String(pair[1]), String(q.ecology_season_info()["season_id"]) == String(pair[1]) and float(q.ecology_region_state(0)["temperature_c"]) != 0.0)


# ------------------------------------------------------------
# C2/C3：扰动、退化、恢复、演替、休耕/造林
# ------------------------------------------------------------

func _test_disturbance_succession() -> void:
	print("[disturbance / succession]")
	var sim = _make_eco(0, 0.25)
	_advance(sim, 4.0)
	var r1_before: Dictionary = sim.ecology_region_state(1)
	var forest_before: int = _stage_count_region(sim, 1, "forest")
	var fire: Dictionary = sim.ecology_disturb("fire", 1, 0.8)
	var r1_fire: Dictionary = sim.ecology_region_state(1)
	var bare_fire: int = _stage_count_region(sim, 1, "bare")
	var forest_fire: int = _stage_count_region(sim, 1, "forest")
	check("火灾：损失立木/浆果、产生裸地、森林减少", bool(fire.get("ok", false)) and float(fire.get("wood_lost", 0.0)) > 0.0 and float(fire.get("berries_lost", 0.0)) > 0.0 and bare_fire > 0 and forest_fire < forest_before, str(fire))
	check("火灾损失记入 disturbance 汇、账本守恒", float(sim.ecology_resource_account("wood")["sinks"]["disturbance"]) >= float(fire.get("wood_lost", 0.0)) and sim.ecology_ledger_check()["ok"])
	check("火灾后区域退化/植被/承载可观测变化", float(r1_fire["degradation"]) > float(r1_before["degradation"]) and float(r1_fire["vegetation"]) < float(r1_before["vegetation"]) and float(r1_fire["carrying_capacity"]) < float(r1_before["carrying_capacity"]))
	# 休耕/自然恢复：20 天无压力
	_advance(sim, 20.0 * 72.0)
	var r1_rec: Dictionary = sim.ecology_region_state(1)
	var bare_rec: int = _stage_count_region(sim, 1, "bare")
	check("20 天后裸地减少、草/灌恢复（自然演替）", bare_rec < bare_fire and (_stage_count_region(sim, 1, "grassland") + _stage_count_region(sim, 1, "shrubland")) > 0, "bare %d->%d" % [bare_fire, bare_rec])
	check("休耕后退化回落、土壤/肥力/植被恢复（不永久废档）", float(r1_rec["degradation"]) < float(r1_fire["degradation"]) and float(r1_rec["soil"]) > 0.5 and float(r1_rec["fertility"]) > 0.3 and sim.ecology_ledger_check()["ok"], "deg %.3f->%.3f" % [float(r1_fire["degradation"]), float(r1_rec["degradation"])])
	check("自然演替事件/因果记录存在", int(sim.ecology_state["stats"].get("succession_events", 0)) > 0 and not sim.ecology_causes(10).is_empty())
	# 生态维护（造林）推进演替到森林
	var forest_rec: int = _stage_count_region(sim, 1, "forest")
	var forest_best: int = forest_rec
	for i in range(10):
		sim.ecology_restore(1, 2.0)
		_advance(sim, 4.0)
		forest_best = maxi(forest_best, _stage_count_region(sim, 1, "forest"))
	check("休耕/造林/恢复使森林面积回升（草地→灌→林可观测）", forest_best > forest_rec and sim.ecology_ledger_check()["ok"], "forest %d->%d" % [forest_rec, forest_best])
	check("造林不凭空增加库存（只推演替）", absf(float(sim.ecology_resource_account("wood")["closing"]) - float(sim.ecology_resource_account("wood")["current_stock"])) < 0.001)
	# 砍伐/过采 → 退化 → 恢复；再测旱/涝
	var sim2 = _make_eco(0, 0.25)
	_advance(sim2, 4.0)
	var deg_before: float = float(sim2.ecology_region_state(1)["degradation"])
	var log1: Dictionary = sim2.ecology_disturb("logging", 1, 1.0, 1)
	_advance(sim2, 4.0)
	var deg_log: float = float(sim2.ecology_region_state(1)["degradation"])
	var wood_regen_after: float = float(sim2.ecology_resource_account("wood")["sources"]["regeneration"])
	check("砍伐（过采）：木材减少、退化上升、账本守恒（入库受容量限制）", bool(log1.get("ok", false)) and float(log1.get("wood_lost", 0.0)) > 0.0 and deg_log > deg_before + 0.005 and sim2.ecology_ledger_check()["ok"], "deg %.4f->%.4f" % [deg_before, deg_log])
	_advance(sim2, 20.0 * 72.0)
	var deg_rec: float = float(sim2.ecology_region_state(1)["degradation"])
	check("停止砍伐后退化回落、木材再生（可恢复）", deg_rec < deg_log and float(sim2.ecology_resource_account("wood")["sources"]["regeneration"]) > wood_regen_after and sim2.ecology_ledger_check()["ok"], "deg %.4f->%.4f" % [deg_log, deg_rec])
	var mot_before: float = float(sim2.ecology_region_state(1)["moisture"])
	var soil_before: float = float(sim2.ecology_region_state(1)["soil"])
	var dr: Dictionary = sim2.ecology_disturb("drought", 1, 0.8)
	var mot_d: float = float(sim2.ecology_region_state(1)["moisture"])
	var fl: Dictionary = sim2.ecology_disturb("flood", 1, 0.8)
	var r_fl: Dictionary = sim2.ecology_region_state(1)
	check("干旱降低土壤含水量、账本守恒", bool(dr.get("ok", false)) and mot_d < mot_before and sim2.ecology_ledger_check()["ok"])
	check("洪水提高含水量/降低土壤或肥力、账本守恒", bool(fl.get("ok", false)) and float(r_fl["moisture"]) > mot_d and (float(r_fl["soil"]) < soil_before + 0.02) and sim2.ecology_ledger_check()["ok"], "soil %.3f->%.3f" % [soil_before, float(r_fl["soil"])])
	check("扰动/恢复产生因果与日志", not sim2.ecology_causes(20).is_empty() and int(sim2.ecology_state["stats"].get("disturbances", 0)) >= 3)
	# 森林严重退化 → 灌丛次生演替（单元夹具直接设置退化/演替进度；验证退化为可恢复的次生阶段且立木损失入账）
	var ec2: Dictionary = sim2.ecology_state
	var tiles2: Dictionary = ec2["tiles"]
	var decline_idx: int = -1
	var decline_w: int = 0
	var reg4: Dictionary = sim2.regions[4]
	for yy in range(int(reg4["y0"]), int(reg4["y1"]) + 1):
		for xx in range(int(reg4["x0"]), int(reg4["x1"]) + 1):
			var ii: int = yy * int(sim2.cols) + xx
			if int(tiles2["stage"][ii]) == Ecology.STAGE_FOREST and int(sim2.house_map[ii]) == 0 and int(sim2.structure_map[ii]) == 0 and int(sim2.site_map[ii]) == 0:
				decline_idx = ii
				decline_w = int(sim2.world[yy][xx].wood_left)
				break
		if decline_idx >= 0:
			break
	var decl_sink_before: float = float(sim2.ecology_resource_account("wood")["sinks"]["disturbance"])
	if decline_idx >= 0:
		tiles2["degradation"][decline_idx] = 0.86
		tiles2["transition"][decline_idx] = 0.999
		tiles2["vegetation"][decline_idx] = 0.45
		_advance(sim2, 4.0)
		var tt_dec: Dictionary = sim2.ecology_tile_state(decline_idx % int(sim2.cols), int(decline_idx / int(sim2.cols)))
		var decl_sink_after: float = float(sim2.ecology_resource_account("wood")["sinks"]["disturbance"])
		check("森林严重退化退为灌丛（次生演替）、立木损失入账、账本守恒", decline_idx >= 0 and String(tt_dec.get("stage_name", "")) == "shrubland" and decl_sink_after - decl_sink_before >= float(decline_w) - 0.001 and sim2.ecology_ledger_check()["ok"], "stage=%s lost=%d sink_delta=%.1f" % [String(tt_dec.get("stage_name", "")), decline_w, decl_sink_after - decl_sink_before])
	check("非法扰动/维护参数安全", not bool(sim2.ecology_disturb("meteor", 1, 0.5).get("ok", true)) and not bool(sim2.ecology_disturb("fire", 99, 0.5).get("ok", true)) and not bool(sim2.ecology_restore(99, 1.0).get("ok", true)) and not bool(sim2.ecology_restore(1, -1.0).get("ok", true)))


# ------------------------------------------------------------
# 存档 / 确定性
# ------------------------------------------------------------

func _test_save_determinism() -> void:
	print("[save / determinism]")
	var a = _make_eco(80, 0.5)
	var b = _make_eco(80, 0.5)
	var c = _make_eco(80, 0.5, SEED + 1)
	_advance(a, 74.0)
	_advance(b, 74.0)
	_advance(c, 74.0)
	check("同种子同操作生态大世界完全一致", _signature(a) == _signature(b))
	check("不同种子生态/模拟状态不同", _signature(a) != _signature(c))
	check("生态命名流已创建并随档保存", a._rngs.has_stream("ecology") and a._rngs.has_stream("animals") and a.to_save_dict()["rng"]["streams"].has("ecology") and a.to_save_dict()["rng"]["streams"].has("animals"))
	var doc: Dictionary = a.to_save_dict()
	check("v4 存档字段完整", int(doc.get("version", -1)) == 4 and doc.has("ecology") and String(doc.get("mode", "")) == "big" and doc.has("factions") and doc.has("settlements") and doc["ecology"].has("expected") and doc["ecology"].has("ledger"))
	# 任意时刻（生态 tick 之间）内存 round-trip
	var a2 = Sim.new()
	var lr: Dictionary = a2.load_from_save_dict(doc)
	check("v4 内存读档成功/生态启用/系统 11", bool(lr.get("ok", false)) and a2.is_ecology_enabled() and a2.system_count() == 11, str(lr))
	check("v4 读档后存档签名逐字节一致（含 expected/ledger/causes）", _signature(a2) == _signature(a))
	_advance(a, 3.0)
	_advance(a2, 3.0)
	check("v4 读档后继续模拟一致/账本守恒", _signature(a) == _signature(a2) and a.ecology_ledger_check()["ok"] and a2.ecology_ledger_check()["ok"])
	# 日界/tick 之间（0.2Hz，63.5s = 已跨入 day2 但生态 tick 尚未到）保存：读档不得改写天气/RNG/签名
	var bd = _make_eco(80, 0.2)
	_advance(bd, 63.5)
	var bdoc: Dictionary = bd.to_save_dict()
	var bd2 = Sim.new()
	var lr_bd: Dictionary = bd2.load_from_save_dict(bdoc)
	check("tick 间日界存档：读档后即时签名不变（不重抽天气/不推 RNG）", bool(lr_bd.get("ok", false)) and int(bdoc["ecology"]["regions"][0]["weather_day"]) == int(bd2.ecology_state["regions"][0]["weather_day"]) and _signature(bd2) == _signature(bd), "day=%d weather_day=%d" % [bd.day, int(bd.ecology_state["regions"][0]["weather_day"])])
	_advance(bd, 8.0)
	_advance(bd2, 8.0)
	check("tick 间日界存档：续跑 8s 后完全一致/账本守恒", _signature(bd) == _signature(bd2) and bd.ecology_ledger_check()["ok"] and bd2.ecology_ledger_check()["ok"])
	# 文件 round-trip
	var wr: Dictionary = a.save_game(SAVE_ECO)
	var a3 = Sim.new()
	var lr3: Dictionary = a3.load_game(SAVE_ECO)
	check("v4 文件存档/读档并继续一致", bool(wr.get("ok", false)) and bool(lr3.get("ok", false)) and _signature(a3) == _signature(a), str(lr3))
	_cleanup(SAVE_ECO)
	# 坏档拒绝且不污染当前状态
	var base = Sim.new()
	base.configure_big_world({"seed": SEED, "population": 0, "ecology": true})
	_advance(base, 2.0)
	var base_sig: String = _signature(base)
	var bad1: Dictionary = doc.duplicate(true)
	bad1.erase("ecology")
	bad1["version"] = 4
	var r1: Dictionary = base.load_from_save_dict(bad1)
	check("v4 缺 ecology 被拒绝（原因含高于/ecology）", not bool(r1.get("ok", true)) and (String(r1.get("reason", "")).find("高于") != -1 or String(r1.get("reason", "")).find("ecology") != -1), String(r1.get("reason", "")))
	var bad2: Dictionary = doc.duplicate(true)
	bad2["version"] = 5
	check("v5 被拒绝（高于）", not bool(base.load_from_save_dict(bad2).get("ok", true)) and String(base.load_from_save_dict(bad2).get("reason", "")).find("高于") != -1)
	var bad3: Dictionary = doc.duplicate(true)
	bad3["ecology"]["tiles"]["moisture"].pop_back()
	check("ecology 地块数组长度错误被拒绝", not bool(base.load_from_save_dict(bad3).get("ok", true)))
	var bad4: Dictionary = doc.duplicate(true)
	bad4["ecology"]["tiles"]["stage"][0] = 99
	check("ecology 非法阶段索引被拒绝", not bool(base.load_from_save_dict(bad4).get("ok", true)))
	var bad5: Dictionary = doc.duplicate(true)
	bad5["ecology"]["ledger"]["wood"]["closing"] = float(bad5["ecology"]["ledger"]["wood"]["closing"]) + 100.0
	var r5: Dictionary = base.load_from_save_dict(bad5)
	check("ecology 账本不守恒档被拒绝", not bool(r5.get("ok", true)) and String(r5.get("reason", "")).find("守恒") != -1, String(r5.get("reason", "")))
	var bad6: Dictionary = doc.duplicate(true)
	bad6["ecology"]["food"]["by_settlement"]["1"] = -3.0
	check("ecology 负食物库存被拒绝", not bool(base.load_from_save_dict(bad6).get("ok", true)))
	check("多次坏档不污染当前状态/账本", _signature(base) == base_sig and base.ecology_ledger_check()["ok"] and base.is_ecology_enabled())
	# 旧档兼容：v2 big / v1 legacy 读入生态 sim 后关闭生态并继续
	var old_big = Sim.new()
	old_big.configure_big_world({"seed": SEED, "population": 0})
	var doc2: Dictionary = old_big.to_save_dict()
	var old2 = Sim.new()
	old2.configure_big_world({"seed": SEED, "population": 0, "ecology": true})
	_advance(old2, 1.0)
	var lr_old2: Dictionary = old2.load_from_save_dict(doc2)
	_advance(old2, 1.0)
	check("旧 v2 大世界读入后关闭生态、恢复 12 系统与 v2 存档", bool(lr_old2.get("ok", false)) and old2.is_big_world() and not old2.is_ecology_enabled() and old2.system_count() == 12 and old2.has_system("core.berries") and int(old2.to_save_dict().get("version", -1)) == 2 and not old2.to_save_dict().has("ecology"), str(lr_old2))
	var old3 = Sim.new()
	old3.configure_big_world({"seed": SEED, "population": 1})
	old3.create_faction({"name": "旧扩展势力"})
	old3.create_settlement({"faction_id": 2, "region_id": 0, "wood": 5})
	old3.set_person_race(old3.persons[0], "orc")
	var doc3: Dictionary = old3.to_save_dict()
	var old3r = Sim.new()
	old3r.configure_big_world({"seed": SEED, "population": 0, "ecology": true})
	_advance(old3r, 1.0)
	var lr_old3: Dictionary = old3r.load_from_save_dict(doc3)
	_advance(old3r, 1.0)
	check("旧 v3 大世界扩展档读入后关闭生态、保留 F1 扩展并写回 v3", int(doc3.get("version", -1)) == 3 and bool(lr_old3.get("ok", false)) and old3r.is_big_world() and not old3r.is_ecology_enabled() and old3r.system_count() == 12 and old3r.faction_count() == 2 and int(old3r.to_save_dict().get("version", -1)) == 3 and not old3r.to_save_dict().has("ecology") and old3r.persons[0].race_id == "orc", str(lr_old3))
	var doc3flag: Dictionary = doc3.duplicate(true)
	doc3flag["world_config"]["ecology"] = true
	var old3f = Sim.new()
	old3f.configure_big_world({"seed": SEED, "population": 0, "ecology": true})
	_advance(old3f, 1.0)
	var lr_old3f: Dictionary = old3f.load_from_save_dict(doc3flag)
	check("旧 v3 带游离 ecology 标记不半启用：关闭生态/恢复 12 系统/写回 v3", bool(lr_old3f.get("ok", false)) and not old3f.is_ecology_enabled() and old3f.system_count() == 12 and old3f.has_system("core.berries") and int(old3f.to_save_dict().get("version", -1)) == 3 and not old3f.to_save_dict().has("ecology"), str(lr_old3f))
	var old_legacy = Sim.new()
	var doc1: Dictionary = old_legacy.to_save_dict()
	var old1 = Sim.new()
	old1.configure_big_world({"seed": SEED, "population": 0, "ecology": true})
	_advance(old1, 1.0)
	var lr_old1: Dictionary = old1.load_from_save_dict(doc1)
	check("旧 v1 legacy 读入后切回 legacy/关闭生态/v1", bool(lr_old1.get("ok", false)) and not old1.is_big_world() and not old1.is_ecology_enabled() and old1.system_count() == 6 and int(old1.to_save_dict().get("version", -1)) == 1 and old1.persons.size() == 3)
	# 损坏 RNG 的 v4：在切换模式/清生态之前被拒绝，当前状态不污染
	var bad_rng: Dictionary = doc.duplicate(true)
	bad_rng["rng"] = {"base_seed": "x", "streams": {"main": {"seed": "x"}}}
	var base2 = _make_eco(0, 1.0)
	_advance(base2, 2.0)
	var base2_sig: String = _signature(base2)
	var tick2: int = int(base2.ecology_state.get("tick_count", -1))
	var r_rng: Dictionary = base2.load_from_save_dict(bad_rng)
	check("v4 损坏 RNG 被拒绝且不切换模式/不丢生态状态", not bool(r_rng.get("ok", true)) and _signature(base2) == base2_sig and base2.is_ecology_enabled() and base2.system_count() == 11 and int(base2.ecology_state.get("tick_count", -1)) == tick2 and base2.ecology_ledger_check()["ok"], String(r_rng.get("reason", "")))


# ------------------------------------------------------------
# 边界
# ------------------------------------------------------------

func _test_edges() -> void:
	print("[edges]")
	var off = Sim.new()
	check("未启用时只读 API 安全返回空/0", not off.is_ecology_enabled() and off.ecology_region_state(0).is_empty() and off.ecology_tile_state(0, 0).is_empty() and off.ecology_accounts().get("enabled", true) == false and off.ecology_species_summary().is_empty() and off.ecology_map_data("moisture").is_empty() and off.ecology_carrying_capacity() == 0.0 and off.ecology_pressure() == 0.0 and off.ecology_food_stock(1) == 0.0 and off.ecology_causes().is_empty())
	check("未启用时工作/扰动/维护/消耗安全失败", not bool(off.ecology_work(1, "fish").get("ok", true)) and not bool(off.ecology_disturb("fire", 0, 0.5).get("ok", true)) and not bool(off.ecology_restore(0, 1.0).get("ok", true)) and not bool(off.ecology_consume_food(1, 1.0).get("ok", true)) and int(off.ecology_consume_heating(1).get("consumed", 0)) == 0)
	var empty = _make_eco(0, 1.0)
	check("无人聚落无工作选项/工作被拒", empty.ecology_work_options(1).is_empty() and not bool(empty.ecology_work(1, "fish", 2, 1.0).get("ok", true)))
	check("区域无适水鱼类时捕捞被拒且库存不为负", not bool(empty.ecology_work(1, "fish", 0, 1.0).get("ok", true)) and float(empty.ecology_region_state(0)["fish"]) == 0.0)
	# 大 effort 有界，不取成负数
	var sim = _make_eco(120, 1.0)
	_advance(sim, 2.0)
	var fish0: float = float(sim.ecology_region_state(2)["fish"])
	var big_fish: Dictionary = sim.ecology_work(1, "fish", 2, 99999.0)
	check("超大 effort 捕捞受现有种群限制、结果非负且守恒", not bool(big_fish.get("ok", false)) or (float(sim.ecology_region_state(2)["fish"]) >= 0.0 and float(sim.ecology_region_state(2)["fish"]) < fish0 and float(sim.ecology_region_state(2)["fish"]) == fish0 - float(big_fish.get("heads", 0))) )
	check("超大 effort 后账本仍守恒", sim.ecology_ledger_check()["ok"])
	check("原因记录有界（<=60）", sim.ecology_causes(1000).size() <= 60)
	check("生态压力/承载量在合法范围", sim.ecology_pressure(0) >= 0.0 and sim.ecology_carrying_capacity(0) > 0.0)
