extends SceneTree
## P0-Core 新增自动化测试（headless）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_core.gd
##
## 覆盖：模块基础（A1）、内容注册表/数据校验（A2）、多速率调度与确定性（A3）、
## 独立 RNG 流与版本化存档/读档（A4）、性质/长跑基础（I1）。
## 不改变 v1 的 tests/test_sim.gd（206 项）与 tests/test_ui.gd（126 项）。

const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Scheduler = preload("res://scripts/sim/scheduler.gd")
const TimeModule = preload("res://scripts/sim/time.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const Save = preload("res://scripts/sim/save.gd")

const SAVE_A := "user://p0_core_test_a.json"
const SAVE_B := "user://p0_core_test_b.json"
const SAVE_BAD := "user://p0_core_test_bad.json"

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


func _signature(sim) -> String:
	return JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true)


func _read_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _cleanup(path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)
	var tmp_abs := ProjectSettings.globalize_path(path + ".tmp")
	if FileAccess.file_exists(path + ".tmp"):
		DirAccess.remove_absolute(tmp_abs)


func _fail_names_contain(errors: Array, needle: String) -> bool:
	for e in errors:
		if String(e).find(needle) != -1:
			return true
	return false


func _init() -> void:
	_test_modules()
	_test_content()
	_test_scheduler()
	_test_rng()
	_test_save()
	_test_property_longrun()
	print("CORE_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	cleanup_files()
	quit(1 if failed > 0 else 0)


func cleanup_files() -> void:
	_cleanup(SAVE_A)
	_cleanup(SAVE_B)
	_cleanup(SAVE_BAD)


# ------------------------------------------------------------
# A1：模块基础
# ------------------------------------------------------------

func _test_modules() -> void:
	print("[modules]")
	check("Time.hour_at(0) = 06:00", is_equal_approx(TimeModule.hour_at(0.0), 6.0))
	check("Time.hour_at(DAY_LENGTH) = 20:00", is_equal_approx(TimeModule.hour_at(Sim.DAY_LENGTH), 20.0))
	check("Time.format_clock 清晨", TimeModule.format_clock(0.0, 0.0) == "06:00", TimeModule.format_clock(0.0, 0.0))
	check("Time.format_clock 20:00", TimeModule.format_clock(Sim.DAY_LENGTH, -1.0) == "20:00")
	check("Time.is_night 边界", TimeModule.is_night(Sim.DAY_LENGTH - 0.001) == false and TimeModule.is_night(Sim.DAY_LENGTH) == true)
	check("Time.get_phase 四阶段", TimeModule.get_phase(0.0) == "清晨" and TimeModule.get_phase(10.0) == "白昼" and TimeModule.get_phase(41.0) == "黄昏" and TimeModule.get_phase(45.0) == "夜晚")
	check("Time.darkness_at 白昼=0", is_equal_approx(TimeModule.darkness_at(0.0), 0.0))
	check("Time.darkness_at 午夜=NIGHT_ALPHA", is_equal_approx(TimeModule.darkness_at(Sim.DAY_LENGTH + 1.0), Sim.NIGHT_ALPHA))
	check("Time.darkness_at CYCLE=0", absf(TimeModule.darkness_at(Sim.CYCLE)) < 0.000001)

	var h1 := Hashing.hash01(3, 4, 5)
	var h2 := Hashing.hash01(3, 4, 5)
	check("Hashing.hash01 确定性", h1 == h2 and h1 >= 0.0 and h1 < 1.0)
	check("Hashing.hash01 对坐标敏感", Hashing.hash01(3, 4, 5) != Hashing.hash01(4, 3, 5))
	check("Hashing.hash_string 稳定且区分", Hashing.hash_string("main") == Hashing.hash_string("main") and Hashing.hash_string("main") != Hashing.hash_string("ecology"))
	check("Hashing.hash01 与 v1 一致", is_equal_approx(Hashing.hash01(1, 2, 3), 0.27080129086971283), "%.17f" % Hashing.hash01(1, 2, 3))

	check("实体默认值保持 v1", Entities_defaults_ok())
	check("Site 默认木材成本来自内容数据", integer_equals(Site_default_cost(), Sim.WOOD_COST))

	var sim = Sim.new()
	check("Sim 门面常量可用", sim.COLS == 48 and sim.ROWS == 30 and sim.SIM_STEP == 1.0 / 30.0 and sim.TILE == 20)
	check("Sim.new 初始状态保持 v1", sim.persons.size() == 3 and sim.houses.size() == 1 and sim.wood == 4 and sim.era == 1 and sim.day == 1)
	check("Sim 门面方法可用", sim.get_tile_info(0, 0).has("terrain") and sim.compute_stats()["population"] == 3 and sim.count_berries_now() == sim.total_berries)
	check("Sim.rng 兼容对象可写 seed", sim.rng != null)
	check("Sim 模块文件无 Node/全局随机依赖", _sim_modules_no_global_random())


func Entities_defaults_ok() -> bool:
	var t = Sim.Tile.new()
	var p = Sim.Person.new()
	var h = Sim.House.new()
	var st = Sim.Structure.new()
	var s = Sim.Site.new()
	return t.terrain == "grass" and p.hunger == 50.0 and p.energy == 82.0 and p.state == "idle" and h.owner_id == -1 and st.kind == "storehouse" and s.kind == "house" and s.is_blueprint == false


func Site_default_cost() -> int:
	return Sim.Site.new().wood_required


func integer_equals(a: int, b: int) -> bool:
	return a == b


func _sim_modules_no_global_random() -> bool:
	# 模拟层允许的随机入口：rng_streams.gd 的 RandomNumberGenerator 与 Sim 初始 randomize；
	# 其余模块不应出现原生全局 randi()/randf()/randf_range()/randi_range() 调用。
	var re := RegEx.new()
	re.compile("(?<![.\\w])(randi|randf|randi_range|randf_range|randomize)\\s*\\(")
	var files := ["constants.gd", "entities.gd", "time.gd", "events.gd", "hash.gd", "world.gd", "pathfinding.gd", "technology.gd", "economy.gd", "population.gd", "content_registry.gd", "scheduler.gd", "save.gd", "rng_streams.gd"]
	for f in files:
		var text := FileAccess.get_file_as_string("res://scripts/sim/" + f)
		if f == "rng_streams.gd":
			continue
		if re.search(text) != null:
			print("    global random found in ", f)
			return false
		if text.find("extends Node") != -1:
			return false
	return true


# ------------------------------------------------------------
# A2：内容注册表与数据校验
# ------------------------------------------------------------

func _test_content() -> void:
	print("[content]")
	check("注册表已加载且无错误", Content.is_loaded() and Content.get_errors().is_empty(), str(Content.get_errors()))
	check("科技顺序保持 v1", Content.TECH_ORDER == ["gathering", "carpentry", "storage", "farming", "writing", "machinery", "law"])
	check("科技定义数量=7 且全在 order", Content.TECH_DEFS.size() == 7 and Content.TECH_DEFS.has("gathering") and Content.TECH_DEFS.has("law"))
	check("科技字段类型归一化", typeof(Content.TECH_DEFS["gathering"]["era"]) == TYPE_INT and typeof(Content.TECH_DEFS["gathering"]["cost"]) == TYPE_INT and typeof(Content.TECH_DEFS["gathering"]["time"]) == TYPE_FLOAT and Content.TECH_DEFS["gathering"]["prereqs"] is Array)
	check("科技关键数值保持 v1", int(Content.TECH_DEFS["gathering"]["cost"]) == 10 and is_equal_approx(float(Content.TECH_DEFS["gathering"]["time"]), 15.0) and Content.TECH_DEFS["law"]["prereqs"] == ["farming", "writing"])
	check("Sim.TECH_DEFS / TECH_ORDER 镜像", Sim.TECH_DEFS == Content.TECH_DEFS and Sim.TECH_ORDER == Content.TECH_ORDER)

	check("时代键为 int 且名称保持 v1", typeof(Content.ERA_DEFS.keys()[0]) == TYPE_INT and String(Content.ERA_NAMES[1]) == "黎明时代" and String(Content.ERA_DEFS[2]["name"]) == "聚落时代")
	check("Sim.ERA_NAMES / ERA_DEFS 镜像", Sim.ERA_NAMES.size() == 3 and String(Sim.ERA_DEFS[3]["name"]) == "城邦时代" and String(Sim.ERA_DEFS[1]["image"]) == "dawn")
	check("工具 ID 保持 v1", Sim.TOOL_IDS == ["inspect", "grass", "forest", "water", "house", "food", "person", "mountain"] and Sim.TERRAIN_TOOLS == ["grass", "forest", "water", "mountain"])
	check("地形数据保持 v1", String(Content.terrain_name("grass")) == "草地" and String(Content.terrain_verb("water")) == "冲毁" and is_equal_approx(Content.terrain_walk_cost("mountain"), 2.0) and is_equal_approx(Content.terrain_walk_cost("grass"), 1.0) and Content.terrain_def("water")["buildable"] == false and Content.terrain_def("grass")["buildable"] == true)
	check("建筑数据保持 v1", Sim.WOOD_COST == 4 and Sim.STOREHOUSE_COST == 4 and Sim.TOWER_COST == 4 and Sim.MINE_COST == 4 and String(Content.building_name("storehouse")) == "仓库" and String(Content.building_name("unknown_kind")) == "房屋")
	check("名字池保持 v1", Sim.NAMES.size() == 18 and String(Sim.NAMES[0]) == "阿赤")
	check("Sim 内容镜像为静态变量（可与注册表同步刷新）", String(Sim.TECH_DEFS["gathering"]["name"]) == "采集术")

	# 新增数据（仅改 JSON）在 schema 内被接受：
	var tech: Dictionary = (_read_json("res://data/tech.json") as Dictionary).duplicate(true)
	tech["order"].append("probe")
	tech["defs"]["probe"] = {"name": "测试科技", "era": 1, "icon": "book", "cost": 5, "time": 3.5, "prereqs": ["gathering"], "effect": "验证数据驱动扩展。"}
	var tv: Dictionary = Content.validate_dataset("tech", tech)
	check("新增科技无需改核心逻辑（schema 接受）", bool(tv["ok"]) and (tv["value"]["defs"] as Dictionary).has("probe") and typeof(tv["value"]["defs"]["probe"]["cost"]) == TYPE_INT and typeof(tv["value"]["defs"]["probe"]["time"]) == TYPE_FLOAT, str(tv["errors"]))

	var terrain: Dictionary = (_read_json("res://data/terrain.json") as Dictionary).duplicate(true)
	terrain["defs"]["swamp"] = {"name": "沼泽", "verb": "淹没", "walk_cost": 1.5, "buildable": false}
	var terv: Dictionary = Content.validate_dataset("terrain", terrain)
	check("新增地形定义被接受", bool(terv["ok"]) and (terv["value"]["defs"] as Dictionary).has("swamp"), str(terv["errors"]))

	var buildings: Dictionary = (_read_json("res://data/buildings.json") as Dictionary).duplicate(true)
	buildings["kinds"].append("well")
	buildings["defs"]["well"] = {"name": "水井", "cost": 2}
	var bv: Dictionary = Content.validate_dataset("buildings", buildings)
	check("新增建筑定义被接受（行为需另扩展）", bool(bv["ok"]) and (bv["value"]["defs"] as Dictionary).has("well"), str(bv["errors"]))

	# 负例：错误可读、指出字段/原因
	var bad: Dictionary = tech.duplicate(true)
	bad["defs"]["gathering"].erase("time")
	var r1: Dictionary = Content.validate_dataset("tech", bad)
	check("校验：缺少 time 字段报错", not bool(r1["ok"]) and _fail_names_contain(r1["errors"], "gathering.time"), str(r1["errors"]))

	var bad2: Dictionary = tech.duplicate(true)
	bad2["defs"]["gathering"]["prereqs"] = ["no_such_tech"]
	var r2: Dictionary = Content.validate_dataset("tech", bad2)
	check("校验：未知前置科技报错", not bool(r2["ok"]) and _fail_names_contain(r2["errors"], "未知科技"), str(r2["errors"]))

	var bad3: Dictionary = tech.duplicate(true)
	bad3["defs"]["gathering"]["prereqs"] = ["carpentry"]
	var r3: Dictionary = Content.validate_dataset("tech", bad3)
	check("校验：前置循环依赖报错", not bool(r3["ok"]) and _fail_names_contain(r3["errors"], "循环"), str(r3["errors"]))

	var bad4: Dictionary = tech.duplicate(true)
	bad4["order"].append("gathering")
	var r4: Dictionary = Content.validate_dataset("tech", bad4)
	check("校验：order 重复 id 报错", not bool(r4["ok"]) and _fail_names_contain(r4["errors"], "重复"), str(r4["errors"]))

	var bad5: Dictionary = tech.duplicate(true)
	bad5["version"] = 2
	var r5: Dictionary = Content.validate_dataset("tech", bad5)
	check("校验：version 不匹配报错", not bool(r5["ok"]) and _fail_names_contain(r5["errors"], "version"), str(r5["errors"]))

	var eras: Dictionary = (_read_json("res://data/eras.json") as Dictionary).duplicate(true)
	eras["names"].erase("2")
	eras["defs"].erase("2")
	var r6: Dictionary = Content.validate_dataset("eras", eras)
	check("校验：时代编号不连续报错", not bool(r6["ok"]) and _fail_names_contain(r6["errors"], "连续"), str(r6["errors"]))

	var badb: Dictionary = buildings.duplicate(true)
	badb["kinds"].erase("tower")
	badb["defs"].erase("tower")
	var r7: Dictionary = Content.validate_dataset("buildings", badb)
	check("校验：缺少 v1 必需建筑报错", not bool(r7["ok"]) and _fail_names_contain(r7["errors"], "tower"), str(r7["errors"]))

	var tools: Dictionary = (_read_json("res://data/tools.json") as Dictionary).duplicate(true)
	tools["terrain_tools"].append("lava")
	var r8: Dictionary = Content.validate_dataset("tools", tools)
	check("校验：地形工具未在工具列表报错", not bool(r8["ok"]) and _fail_names_contain(r8["errors"], "lava"), str(r8["errors"]))

	var badt: Dictionary = terrain.duplicate(true)
	badt["defs"]["grass"]["walk_cost"] = "fast"
	var r9: Dictionary = Content.validate_dataset("terrain", badt)
	check("校验：地形字段类型错误报错", not bool(r9["ok"]) and _fail_names_contain(r9["errors"], "walk_cost"), str(r9["errors"]))

	var names: Dictionary = (_read_json("res://data/names.json") as Dictionary).duplicate(true)
	names["names"].append("阿赤")
	var r10: Dictionary = Content.validate_dataset("names", names)
	check("校验：名字重复报错", not bool(r10["ok"]) and _fail_names_contain(r10["errors"], "重复"), str(r10["errors"]))

	var r11: Dictionary = Content.validate_dataset("tech", [])
	check("校验：顶层类型错误报错", not bool(r11["ok"]) and not (r11["errors"] as Array).is_empty(), str(r11["errors"]))

	var rr: Dictionary = Sim.reload_content()
	check("reload_content 后镜像仍一致且无错误", bool(rr["ok"]) and Content.get_errors().is_empty() and Sim.TECH_DEFS == Content.TECH_DEFS and Sim.TOOL_IDS == Content.TOOL_IDS)


# ------------------------------------------------------------
# A3：多速率调度器与确定性
# ------------------------------------------------------------

func _test_scheduler() -> void:
	print("[scheduler]")
	var log: Dictionary = {"items": []}
	var sch = Scheduler.new()
	check("注册连续系统", sch.register("cont", 0.0, func(dt): log["items"].append("cont:%.3f" % dt), 0))
	check("注册 4Hz 系统", sch.register("b4", 4.0, func(dt): log["items"].append("b4:%.3f" % dt), 1))
	check("注册 2Hz 系统", sch.register("c2", 2.0, func(dt): log["items"].append("c2:%.3f" % dt), 2))
	check("重复 id 被拒绝", not sch.register("cont", 1.0, func(_dt): pass, 9))
	check("空 id 被拒绝", not sch.register("", 1.0, func(_dt): pass, 9))
	check("负 hz 被拒绝", not sch.register("neg", -1.0, func(_dt): pass, 9))
	check("无效 Callable 被拒绝", not sch.register("invalid_cb", 1.0, Callable(), 9))
	check("执行顺序按 order", _system_ids(sch) == ["cont", "b4", "c2"])

	sch.advance(1.0)
	var info_cont: Dictionary = sch.get_system_info("cont")
	var info_b4: Dictionary = sch.get_system_info("b4")
	var info_c2: Dictionary = sch.get_system_info("c2")
	check("推进 1s：连续系统 1 次", int(info_cont["ticks"]) == 1)
	check("推进 1s：4Hz 系统 4 次", int(info_b4["ticks"]) == 4)
	check("推进 1s：2Hz 系统 2 次", int(info_c2["ticks"]) == 2)
	check("回调收到的 dt 正确", log["items"][0] == "cont:1.000" and log["items"][1] == "b4:0.250" and log["items"][5] == "c2:0.500", str(log["items"]))
	check("同一步内按 order 连续执行完", log["items"][1] == "b4:0.250" and log["items"][4] == "b4:0.250" and log["items"][5] == "c2:0.500")

	sch.advance(0.3)
	sch.advance(0.3)
	check("累积器跨步累计（4Hz→2 tick、2Hz→1 tick）", int(sch.get_system_info("b4")["ticks"]) == 6 and int(sch.get_system_info("c2")["ticks"]) == 3)
	check("累积器余量保留", is_equal_approx(sch.get_accumulator("b4"), 0.1) and is_equal_approx(sch.get_accumulator("c2"), 0.1), "%s / %s" % [str(sch.get_accumulator("b4")), str(sch.get_accumulator("c2"))])

	# 同操作序列 → 逐 tick 可复现
	var log_a: Dictionary = {"items": []}
	var log_b: Dictionary = {"items": []}
	var sa = Scheduler.new()
	var sb = Scheduler.new()
	for pair in [["x", 4.0, log_a], ["y", 3.0, log_a], ["z", 0.0, log_a]]:
		var cb_a: Callable = _make_logger(pair[2], String(pair[0]))
		sa.register(String(pair[0]), float(pair[1]), cb_a, 0)
		var cb_b: Callable = _make_logger(log_b, String(pair[0]))
		sb.register(String(pair[0]), float(pair[1]), cb_b, 0)
	for dt in [0.016, 0.033, 0.41, 0.2, 0.7, 0.05, 0.9]:
		sa.advance(dt)
		sb.advance(dt)
	check("相同调用序列调度结果完全一致", log_a["items"] == log_b["items"] and sa.get_systems() == sb.get_systems(), "%s vs %s" % [str(log_a["items"].size()), str(log_b["items"].size())])

	# 同 order 注册顺序、注销后重排
	var order_log: Dictionary = {"items": []}
	var so = Scheduler.new()
	so.register("z", 0.0, _make_logger(order_log, "z"), 0)
	so.register("a", 0.0, _make_logger(order_log, "a"), 0)
	so.advance(0.1)
	check("同 order 先注册先执行", order_log["items"] == ["z", "a"])
	so.unregister("z")
	so.register("z", 0.0, _make_logger(order_log, "z"), 0)
	order_log["items"].clear()
	so.advance(0.1)
	check("注销后重新注册排到同 order 末尾", order_log["items"] == ["a", "z"])
	check("注销不存在系统返回 false", not so.unregister("nope"))

	# 暂停 / 单步 / 加速
	var pause_log: Dictionary = {"items": []}
	var sp = Scheduler.new()
	sp.register("cont", 0.0, _make_logger(pause_log, "cont"), 0)
	sp.register("h4", 4.0, _make_logger(pause_log, "h4"), 1)
	sp.set_paused(true)
	sp.advance(1.0)
	check("暂停时 advance 不执行", pause_log["items"].is_empty() and sp.is_paused())
	sp.step_once(0.25)
	check("暂停时 step_once 仍精确推进（连续 1 次、4Hz 1 次）", pause_log["items"].size() == 2 and int(sp.get_system_info("h4")["ticks"]) == 1 and int(sp.get_system_info("cont")["ticks"]) == 1)
	sp.step_once(0.25)
	check("单步可连续累计", int(sp.get_system_info("h4")["ticks"]) == 2 and int(sp.get_system_info("cont")["ticks"]) == 2)
	sp.advance(1.0)
	check("暂停期间 advance 仍无效", int(sp.get_system_info("h4")["ticks"]) == 2)
	sp.set_paused(false)
	sp.advance(1.0)
	check("取消暂停后恢复推进", int(sp.get_system_info("h4")["ticks"]) == 6 and int(sp.get_system_info("cont")["ticks"]) == 3)

	var ss = Scheduler.new()
	ss.register("h2", 2.0, func(_dt): pass, 0)
	check("set_speed 接受正数", ss.set_speed(2.0) and is_equal_approx(ss.get_speed(), 2.0))
	check("set_speed 拒绝 0/负数", not ss.set_speed(0.0) and not ss.set_speed(-1.0) and is_equal_approx(ss.get_speed(), 2.0))
	ss.advance(0.5)
	check("加速按实时 dt×speed 执行", int(ss.get_system_info("h2")["ticks"]) == 2)

	# 状态导出/恢复（存档用）
	var se = Scheduler.new()
	se.register("h4", 4.0, func(_dt): pass, 0)
	se.advance(0.4)
	se.set_paused(true)
	se.set_speed(2.0)
	var st: Dictionary = se.export_state()
	var sr = Scheduler.new()
	sr.register("h4", 4.0, func(_dt): pass, 0)
	sr.import_state(st)
	check("调度状态导出/恢复", sr.is_paused() and is_equal_approx(sr.get_speed(), 2.0) and int(sr.get_system_info("h4")["ticks"]) == 1 and is_equal_approx(sr.get_accumulator("h4"), 0.15), str(sr.get_system_info("h4")))

	# Sim 门面集成
	var sim = Sim.new()
	var sys_ids: Array = []
	var all_zero := true
	for s in sim.get_systems():
		sys_ids.append(s["id"])
		if float(s["hz"]) != 0.0:
			all_zero = false
	check("Sim 注册 6 个 v1 兼容核心系统（hz=0）", sim.system_count() == 6 and sys_ids == ["core.time", "core.berries", "core.wood", "core.knowledge", "core.research", "core.population"] and all_zero)
	check("Sim 暴露调度器对象", sim.get_scheduler() != null)

	sim.set_paused(true)
	var t0: float = sim.sim_time
	var d0: int = sim.day
	var tod0: float = sim.tod
	sim.simulate(Sim.SIM_STEP)
	check("Sim 暂停时 simulate 不推进", sim.sim_time == t0 and sim.day == d0 and sim.tod == tod0)
	sim.step_once()
	check("Sim.step_once 暂停时推进一个 SIM_STEP", is_equal_approx(sim.sim_time, t0 + Sim.SIM_STEP) and sim.is_paused())
	sim.simulate(Sim.SIM_STEP)
	check("单步后仍保持暂停", is_equal_approx(sim.sim_time, t0 + Sim.SIM_STEP))
	sim.set_paused(false)
	sim.set_speed(2.0)
	var t1: float = sim.sim_time
	sim.simulate(Sim.SIM_STEP)
	check("Sim 加速 2× 时 dt 翻倍", is_equal_approx(sim.sim_time - t1, Sim.SIM_STEP * 2.0), "%s" % str(sim.sim_time - t1))
	sim.set_speed(1.0)

	var hits: Array = []
	check("Sim 注册自定义系统", sim.register_system("test.sys", 2.0, func(dt): hits.append(dt), 100))
	check("Sim 自定义系统重名被拒绝", not sim.register_system("test.sys", 1.0, func(_dt): pass, 100))
	for i in range(30):
		sim.simulate(Sim.SIM_STEP)
	check("自定义定频系统按频率触发", hits.size() == 2 and is_equal_approx(float(hits[0]), 0.5), str(hits))
	check("Sim 注销自定义系统", sim.unregister_system("test.sys") and not sim.has_system("test.sys"))

	# 同种子 + 同操作序列 → 核心模拟确定性（含调度器 tick 计数）
	var da = Sim.new()
	var db = Sim.new()
	da.set_seed(20261229)
	db.set_seed(20261229)
	_advance(da, 20.0)
	_advance(db, 20.0)
	check("同种子同操作 Sim 状态完全一致", _signature(da) == _signature(db))


func _system_ids(sch) -> Array:
	var out: Array = []
	for s in sch.get_systems():
		out.append(s["id"])
	return out


func _make_logger(log: Dictionary, label: String) -> Callable:
	return func(dt): log["items"].append(label)


# ------------------------------------------------------------
# A4：独立 RNG 流
# ------------------------------------------------------------

func _test_rng() -> void:
	print("[rng]")
	var sim = Sim.new()
	sim.set_seed(2026)
	check("set_seed/get_seed", sim.get_seed() == 2026 and sim.rng.seed == 2026)
	var a: RandomNumberGenerator = sim.rng_stream("a")
	var b: RandomNumberGenerator = sim.rng_stream("b")
	check("命名流为独立对象", a != sim.rng and b != sim.rng and a != b)
	check("命名流确定性派生种子", a.seed == ((2026 + Hashing.hash_string("a")) & 0x7FFFFFFF) and b.seed == ((2026 + Hashing.hash_string("b")) & 0x7FFFFFFF))
	check("同名流返回同一对象", sim.rng_stream("a") == a and a.seed == sim.rng_stream("a").seed)
	var first_draw: int = a.randi()
	var b_state: int = b.state
	a.randi()
	a.randf()
	check("使用 a 流不改变 b 流状态", b.state == b_state)

	var s1 = Sim.new()
	var s2 = Sim.new()
	s1.set_seed(99)
	s2.set_seed(99)
	var seq1: Array = []
	var seq2: Array = []
	for i in range(10):
		seq1.append(s1.rng_stream("population").randi())
		seq1.append(s1.rng_stream("ecology").randf())
		seq1.append(s1.rng.randi())
		seq2.append(s2.rng_stream("population").randi())
		seq2.append(s2.rng_stream("ecology").randf())
		seq2.append(s2.rng.randi())
	check("同基种子各流序列一致", seq1 == seq2)
	sim.set_seed(2026)
	check("set_seed 可重播已存在流", sim.rng_stream("a").randi() == first_draw)

	var ref = RandomNumberGenerator.new()
	ref.seed = 1001
	var sim3 = Sim.new()
	sim3.rng.seed = 1001
	check("v1 兼容 sim.rng.seed 用法结果一致", sim3.rng.randi() == ref.randi())


# ------------------------------------------------------------
# A4：存档 / 读档
# ------------------------------------------------------------

func _test_save() -> void:
	print("[save]")
	_cleanup(SAVE_A)
	_cleanup(SAVE_B)
	_cleanup(SAVE_BAD)
	var sim = Sim.new()
	sim.set_seed(555)
	sim.knowledge = 40.0
	sim.start_research("gathering")
	_advance(sim, 25.0)
	var spawned: Dictionary = sim.spawn_person_at_tile(20, 14)
	check("存档前准备：造人成功", bool(spawned.get("ok", false)))
	_advance(sim, 12.0)
	sim.knowledge = 30.0
	sim.place_blueprint_at_tile(27, 15, "storehouse")
	_advance(sim, 6.0)
	sim.jump_time()
	_advance(sim, 3.0)

	var doc: Dictionary = sim.to_save_dict()
	check("存档文档格式/版本", String(doc["format"]) == "micro-genesis-sim-save" and int(doc["version"]) == 1 and int(doc["content_schema"]) == 1)
	check("存档包含完整状态条目", (doc["world"]["tiles"] as Array).size() == Sim.ROWS and (doc["world"]["tiles"][0] as Array).size() == Sim.COLS and (doc["persons"] as Array).size() == sim.persons.size() and (doc["houses"] as Array).size() == sim.houses.size() and (doc["sites"] as Array).size() == sim.sites.size())
	check("存档包含 RNG 流与调度状态", (doc["rng"] as Dictionary).has("base_seed") and (doc["rng"]["streams"] as Dictionary).has("main") and (doc["scheduler"] as Dictionary).has("systems"))
	check("存档包含日志/Toast", (doc["logs"] as Array).size() == sim.logs.size() and (doc["pending_toasts"] as Array).size() == sim.pending_toasts.size())

	var sim2 = Sim.new()
	var main_rng_ref: RandomNumberGenerator = sim2.rng
	var r: Dictionary = sim2.load_from_save_dict(doc)
	check("内存态读档成功", bool(r.get("ok", false)), String(r.get("reason", "")))
	check("读档后完整状态一致（规范签名）", bool(r.get("ok", false)) and _signature(sim2) == _signature(sim))
	check("读档保留 Sim.rng 对象同一性", sim2.rng == main_rng_ref)
	check("读档后数值字段一致", sim2.wood == sim.wood and sim2.knowledge == sim.knowledge and sim2.day == sim.day and is_equal_approx(sim2.tod, sim.tod) and is_equal_approx(sim2.sim_time, sim.sim_time) and sim2.era == sim.era and sim2.researched_techs == sim.researched_techs)
	check("读档后实体/地形引用重建", sim2.persons.size() == sim.persons.size() and sim2.houses.size() == sim.houses.size() and sim2.world[10][10] != sim.world[10][10] and sim2.world[10][10].terrain == sim.world[10][10].terrain and sim2.house_map == sim.house_map)

	# 存档后继续：原对象与读档对象同输入 → 一致
	_advance(sim, 10.0)
	_advance(sim2, 10.0)
	check("读档后继续模拟 10s 与未读档对象一致", _signature(sim) == _signature(sim2))

	# 文件存档
	var w: Dictionary = sim.save_game(SAVE_A)
	check("文件存档成功", bool(w.get("ok", false)) and FileAccess.file_exists(SAVE_A), String(w.get("reason", "")))
	check("存档文件为版本化 JSON", FileAccess.get_file_as_string(SAVE_A).find("\"format\":\"micro-genesis-sim-save\"") != -1 and FileAccess.get_file_as_string(SAVE_A).find("\"version\":1") != -1)
	var sim4 = Sim.new()
	var lr: Dictionary = sim4.load_game(SAVE_A)
	check("文件读档成功", bool(lr.get("ok", false)), String(lr.get("reason", "")))
	check("文件读档后状态一致", bool(lr.get("ok", false)) and _signature(sim4) == _signature(sim))

	# 同一状态二次写盘 → 文件内容确定一致
	var wb: Dictionary = sim.save_game(SAVE_B)
	check("二次存档成功", bool(wb.get("ok", false)))
	check("同状态存档文件逐字节一致", FileAccess.get_file_as_string(SAVE_A) == FileAccess.get_file_as_string(SAVE_B))

	_advance(sim, 8.0)
	_advance(sim4, 8.0)
	check("文件读档后继续模拟 8s 一致", _signature(sim) == _signature(sim4))

	# 精度：读取后浮点值逐位保持（以存档规范签名相等验证）
	var sci: Dictionary = sim.save_game(SAVE_A)
	var sim5 = Sim.new()
	var lr5: Dictionary = sim5.load_game(SAVE_A)
	check("float 精度安全编码往返", bool(sci.get("ok", false)) and bool(lr5.get("ok", false)) and _signature(sim5) == _signature(sim))

	# 失败路径：不污染当前状态
	var bad_sim = Sim.new()
	bad_sim.set_seed(31415)
	_advance(bad_sim, 5.0)
	var bad_before := _signature(bad_sim)
	var missing: Dictionary = bad_sim.load_game("user://p0_core_test_missing.json")
	check("读不存在存档返回错误", not bool(missing.get("ok", true)) and String(missing.get("reason", "")) != "")
	check("失败读档不污染状态", _signature(bad_sim) == bad_before)

	var f := FileAccess.open(SAVE_BAD, FileAccess.WRITE)
	f.store_string("{not valid json")
	f.close()
	var corrupt: Dictionary = bad_sim.load_game(SAVE_BAD)
	check("损坏 JSON 存档返回可读错误", not bool(corrupt.get("ok", true)) and String(corrupt.get("reason", "")).find("JSON") != -1, String(corrupt.get("reason", "")))
	check("损坏存档不污染状态", _signature(bad_sim) == bad_before)

	var doc_v: Dictionary = doc.duplicate(true)
	doc_v["version"] = 99
	var rv: Dictionary = bad_sim.load_from_save_dict(doc_v)
	check("高版本存档被拒绝", not bool(rv.get("ok", true)) and String(rv.get("reason", "")).find("高于") != -1, String(rv.get("reason", "")))
	var doc_f: Dictionary = doc.duplicate(true)
	doc_f["format"] = "other"
	check("错误 format 被拒绝", not bool(bad_sim.load_from_save_dict(doc_f).get("ok", true)))
	var doc_c: Dictionary = doc.duplicate(true)
	doc_c["content_schema"] = 2
	check("内容数据版本不一致被拒绝", not bool(bad_sim.load_from_save_dict(doc_c).get("ok", true)))
	var doc_m: Dictionary = doc.duplicate(true)
	doc_m.erase("persons")
	check("缺少字段被拒绝", not bool(bad_sim.load_from_save_dict(doc_m).get("ok", true)))
	var doc_w: Dictionary = doc.duplicate(true)
	doc_w["world"]["cols"] = 10
	check("地图尺寸不匹配被拒绝", not bool(bad_sim.load_from_save_dict(doc_w).get("ok", true)))
	var doc_t: Dictionary = doc.duplicate(true)
	doc_t["persons"][0]["state"] = 123
	check("字段类型错误被拒绝", not bool(bad_sim.load_from_save_dict(doc_t).get("ok", true)))
	var doc_k: Dictionary = doc.duplicate(true)
	doc_k["resources"]["researched_techs"].append("unknown_tech")
	check("未知科技 ID 被拒绝", not bool(bad_sim.load_from_save_dict(doc_k).get("ok", true)))
	check("多次失败读档后状态仍不变", _signature(bad_sim) == bad_before)


# ------------------------------------------------------------
# I1：性质/长跑基础
# ------------------------------------------------------------

func _invariants_ok(sim) -> String:
	if sim.wood < 0 or sim.stone < 0 or sim.iron < 0:
		return "负库存"
	if sim.knowledge < -0.000001:
		return "负知识"
	if sim.day < 1 or sim.tod < 0.0 or sim.tod >= Sim.CYCLE:
		return "时间越界"
	if sim.persons.size() != sim.person_by_id.size():
		return "person_by_id 不一致"
	for p in sim.persons:
		if not p.alive:
			return "persons 中存在已死亡居民"
		if p.px < 0.0 or p.px > Sim.COLS * Sim.TILE or p.py < 0.0 or p.py > Sim.ROWS * Sim.TILE:
			return "居民越界"
		if p.hunger < -0.0001 or p.hunger > 100.0001 or p.energy < -0.0001 or p.energy > 100.0001:
			return "需求数值越界"
		if p.site_id != -1 and not sim.site_by_id.has(p.site_id):
			return "site_id 悬空"
		if p.home_id != -1 and not sim.house_by_id.has(p.home_id):
			return "home_id 悬空"
	for h in sim.houses:
		if not sim.house_by_id.has(h.id):
			return "house_by_id 不一致"
		if h.owner_id != -1 and not sim.person_by_id.has(h.owner_id):
			return "房屋归属悬空"
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			var t = sim.world[y][x]
			if t.berries < 0 or t.berries > t.berry_cap:
				return "浆果越界"
			if t.wood_left < 0 or t.wood_left > t.wood_cap:
				return "木材越界"
			if t.ore < 0 or t.ore > t.ore_cap:
				return "矿石越界"
			if t.regrow < -0.000001 or t.wood_regrow < -0.000001:
				return "再生计时为负"
	return ""


func _test_property_longrun() -> void:
	print("[property/longrun]")
	var seeds := [101, 202]
	var all_ok := true
	for sd in seeds:
		var sim = Sim.new()
		sim.set_seed(int(sd))
		var ok := true
		var bad_reason := ""
		var steps := int(round(144.0 / Sim.SIM_STEP))
		for i in range(steps):
			sim.simulate(Sim.SIM_STEP)
			if (i + 1) % 30 == 0:
				var reason: String = _invariants_ok(sim)
				if reason != "":
					ok = false
					bad_reason = reason
					break
			if (i % 97) == 0:
				sim.pending_toasts.clear()
		if ok:
			var r2: String = _invariants_ok(sim)
			if r2 != "":
				ok = false
				bad_reason = r2
			if sim.total_berries != sim.count_berries_now():
				ok = false
				bad_reason = "total_berries 计数不一致"
		check("长跑 144s（种子 %d）不变量成立" % int(sd), ok, bad_reason)
		all_ok = all_ok and ok

	var la = Sim.new()
	var lb = Sim.new()
	la.set_seed(303)
	lb.set_seed(303)
	_advance(la, 72.0)
	_advance(lb, 72.0)
	check("同种子长跑 72s 两局状态完全一致", _signature(la) == _signature(lb))
	check("长跑后居民/房屋状态有效", all_ok and la.persons.size() >= 3 and la.houses.size() >= 1)
	check("长跑后仍可存档/读档", all_ok and bool(la.load_from_save_dict(la.to_save_dict()).get("ok", false)))
