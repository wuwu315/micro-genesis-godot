extends SceneTree
## P0-World 自动化测试（headless）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_world.gd
##
## 覆盖：B3 群系/区域数据、B1 6 区世界生成与校验、A5 区域容器/500 个体分区调度/
## 大世界存取、A6 空间索引。v1 回归仍由 test_sim.gd(206)/test_ui.gd(126)/test_core.gd(131) 负责。

const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Save = preload("res://scripts/sim/save.gd")
const Regions = preload("res://scripts/sim/regions.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const WorldGen = preload("res://scripts/sim/worldgen.gd")

const SAVE_BIG := "user://p0_world_test_big.json"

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


func _world_signature(sim) -> String:
	var data: Dictionary = sim.to_save_dict()
	# 只取世界/区域/群系部分，避免 RNG 等差异影响生成确定性断言。
	var tiles: Array = data["world"]["tiles"]
	return JSON.stringify(Save.encode_value({
		"cols": sim.cols,
		"rows": sim.rows,
		"regions": sim.regions,
		"biomes": sim.biome_map,
		"tiles": tiles,
	}), "", true)


func _init() -> void:
	_test_content()
	_test_generation()
	_test_regions()
	_test_paths()
	_test_fixture()
	print("WORLD_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	_cleanup(SAVE_BIG)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------
# B3：群系/区域数据
# ------------------------------------------------------------

func _test_content() -> void:
	print("[content]")
	Content.ensure_loaded()
	check("内容注册表加载无错误", Content.get_errors().is_empty(), str(Content.get_errors()))
	check("biomes.json 加载 6 个群系", Content.BIOME_ORDER.size() == 6 and Content.BIOME_DEFS.size() == 6)
	check("regions.json 加载 6 区", Content.REGION_ORDER.size() == 6 and Content.REGION_DEFS.size() == 6)
	check("区域网格为 3×2", int(Content.REGION_GRID.get("cols", 0)) == 3 and int(Content.REGION_GRID.get("rows", 0)) == 2)
	for id in Content.BIOME_ORDER:
		check("群系 %s 字段完整" % String(id), Content.biome_def(id).has("terrain") and Content.biome_def(id).has("walk_cost") and Content.biome_def(id).has("buildable") and Content.biome_def(id).has("resources"))
	for id in Content.REGION_ORDER:
		var def: Dictionary = Content.region_def(id)
		check("区域 %s 主题群系有效" % String(id), Content.BIOME_DEFS.has(String(def.get("theme", ""))))
	var bad: Dictionary = Content.validate_dataset("biomes", {
		"version": 1,
		"order": ["x"],
		"defs": {"x": {"name": "x", "terrain": "water", "walk_cost": 1.0, "buildable": true, "elev_min": 0.5, "elev_max": 0.2, "moist_min": 0.0, "moist_max": 1.0, "resources": {"wood": {"chance": 0, "cap": 0}, "berries": {"chance": 0, "cap_min": 1, "cap_max": 2}, "ores": []}}}
	})
	check("群系数据非法范围被校验拒绝", not bool(bad.get("ok", true)) and not (bad.get("errors", []) as Array).is_empty())
	var bad_r: Dictionary = Content.validate_dataset("regions", {
		"version": 1, "grid": {"cols": 3, "rows": 2},
		"order": ["a", "b"],
		"defs": {"a": {"name": "A", "gx": 0, "gy": 0, "theme": "grassland", "elevation_bias": 0.0, "moisture_bias": 0.0}}
	})
	check("区域数据不足 6 区被校验拒绝", not bool(bad_r.get("ok", true)))


# ------------------------------------------------------------
# B1：大世界生成
# ------------------------------------------------------------

func _test_generation() -> void:
	print("[worldgen]")
	var legacy = Sim.new()
	check("默认仍为 legacy 48×30", legacy.world_mode == "legacy" and legacy.cols == 48 and legacy.rows == 30 and legacy.persons.size() == 3)
	check("legacy 无区域/群系", legacy.regions.is_empty() and legacy.biome_map.is_empty())

	var sim = Sim.new()
	var r: Dictionary = sim.configure_big_world({"seed": 20261229, "population": 0})
	check("大世界配置成功", bool(r.get("ok", false)), str(r))
	check("大世界尺寸 144×60", sim.cols == 144 and sim.rows == 60 and sim.world.size() == 60 and sim.world[0].size() == 144)
	check("legacy 常量保持 48×30", Sim.COLS == 48 and Sim.ROWS == 30)
	check("6 个区域矩形 48×30", sim.regions.size() == 6 and int(sim.regions[0]["w"]) == 48 and int(sim.regions[0]["h"]) == 30)
	check("区域查表尺寸正确", sim.region_of_tile.size() == 144 * 60)
	check("左上/右下归属正确", sim.region_at_tile(0, 0) == 0 and sim.region_at_tile(143, 59) == 5)
	check("越界区域归属为 -1", sim.region_at_tile(-1, 0) == -1 and sim.region_at_tile(144, 0) == -1)
	check("biome_map 144×60", sim.biome_map.size() == 60 and sim.biome_map[0].size() == 144)
	var v: Dictionary = sim.world_generation_summary()
	check("世界生成校验通过", bool(v.get("ok", false)), str(v.get("errors", [])))
	var st: Dictionary = v.get("stats", {})
	check("6 区中心互相连通", bool(st.get("region_centers_connected", false)))
	check("生成森林/木材", int(st.get("wood_tiles", 0)) > 0 and int(st.get("wood_total", 0)) > 0)
	check("生成浆果", int(st.get("berry_tiles", 0)) > 0 and int(st.get("berry_total", 0)) > 0)
	check("生成矿点", int(st.get("ore_tiles", 0)) > 0)
	check("生成可居地", int(st.get("buildable_tiles", 0)) > 100)
	check("生成水域/山地", int((st.get("terrains", {}) as Dictionary).get("water", 0)) > 0 and int((st.get("terrains", {}) as Dictionary).get("mountain", 0)) > 0)
	check("群系覆盖草地/森林/湿地/丘陵", int((st.get("biomes", {}) as Dictionary).get("grassland", 0)) > 0 and int((st.get("biomes", {}) as Dictionary).get("forest", 0)) > 0 and int((st.get("biomes", {}) as Dictionary).get("wetland", 0)) > 0 and int((st.get("biomes", {}) as Dictionary).get("hills", 0)) > 0)

	# 同种子确定性 + 不同种子差异
	var sim_a = Sim.new()
	sim_a.configure_big_world({"seed": 555001, "population": 0})
	var sim_b = Sim.new()
	sim_b.configure_big_world({"seed": 555001, "population": 0})
	var sim_c = Sim.new()
	sim_c.configure_big_world({"seed": 555002, "population": 0})
	check("同种子生成逐字节一致", _world_signature(sim_a) == _world_signature(sim_b))
	check("不同种子生成不同", _world_signature(sim_a) != _world_signature(sim_c))

	# 多 seed 连通/可居性
	var all_ok: bool = true
	for s in [1, 7, 42, 20261229, 999983]:
		var t = Sim.new()
		t.configure_big_world({"seed": s, "population": 0})
		var tv: Dictionary = t.world_generation_summary()
		if not bool(tv.get("ok", false)):
			all_ok = false
			check("seed %d 生成校验" % s, false, str(tv.get("errors", [])))
	check("多 seed 生成校验全部通过", all_ok)

	# legacy 世界生成未被修改
	var legacy2 = Sim.new()
	check("legacy 初始地图/居民保持", legacy2.persons.size() == 3 and legacy2.houses.size() == 1 and legacy2.world[0].size() == 48)


# ------------------------------------------------------------
# A5：区域容器
# ------------------------------------------------------------

func _test_regions() -> void:
	print("[regions]")
	var sim = Sim.new()
	sim.configure_big_world({"seed": 424242, "population": 0})
	check("region_count=6", sim.region_count() == 6)
	var adj: Array = sim.region_adjacency()
	check("区域邻接 6 项", adj.size() == 6)
	check("r0 邻接 r1/r3", (adj[0] as Array).has(1) and (adj[0] as Array).has(3))
	check("r5 邻接 r2/r4", (adj[5] as Array).has(2) and (adj[5] as Array).has(4))
	check("区域内点归属", sim.region_at_tile(10, 10) == 0 and sim.region_at_tile(50, 10) == 1 and sim.region_at_tile(100, 40) == 5)
	var path: Array = sim.region_path(0, 5)
	check("区域图路径 r0→r5", path == [0, 1, 2, 5] or path == [0, 3, 4, 5], str(path))
	check("区域路径含起终点", path.size() >= 3 and int(path[0]) == 0 and int(path[path.size() - 1]) == 5)
	check("区域矩形边界", int(sim.get_region(0)["x0"]) == 0 and int(sim.get_region(0)["y0"]) == 0 and int(sim.get_region(5)["x1"]) == 143 and int(sim.get_region(5)["y1"]) == 59)


# ------------------------------------------------------------
# A6：区域图/层级寻路/成本/确定性
# ------------------------------------------------------------

func _path_valid(sim, path: Array, sx: int, sy: int, gx: int, gy: int) -> bool:
	var cur: Vector2i = Vector2i(sx, sy)
	for pt in path:
		var p: Vector2i = pt
		if absi(p.x - cur.x) + absi(p.y - cur.y) != 1:
			return false
		if not sim.can_walk(p.x, p.y):
			return false
		cur = p
	return cur.x == gx and cur.y == gy


func _path_in_region(sim, path: Array, ridx: int) -> bool:
	for p in path:
		if sim.region_at_tile(p.x, p.y) != ridx:
			return false
	return true


func _count_persons_rect(sim, x0: int, y0: int, x1: int, y1: int) -> int:
	var n: int = 0
	for p in sim.persons:
		var q: Vector2i = sim.person_tile(p)
		if q.x >= x0 and q.x <= x1 and q.y >= y0 and q.y <= y1:
			n += 1
	return n


func _test_paths() -> void:
	print("[paths]")
	var sim = Sim.new()
	sim.configure_big_world({"seed": 20261229, "population": 0})
	var s0: Vector2i = Regions.region_center_tile(sim, 0)
	var s5: Vector2i = Regions.region_center_tile(sim, 5)
	check("区域 0/5 中心可走", sim.can_walk(s0.x, s0.y) and sim.can_walk(s5.x, s5.y))
	var res: Dictionary = sim.find_path(s0.x, s0.y, s5.x, s5.y)
	check("跨区寻路返回目标", not res.is_empty() and int(res["x"]) == s5.x and int(res["y"]) == s5.y)
	if not res.is_empty():
		var path: Array = res["path"]
		check("跨区路径逐格可走且相邻", _path_valid(sim, path, s0.x, s0.y, s5.x, s5.y))
		var crosses: bool = false
		for pt in path:
			if sim.region_at_tile(pt.x, pt.y) == 5:
				crosses = true
				break
		check("跨区路径确实进入目标区域", crosses)
		var res2: Dictionary = sim.find_path(s0.x, s0.y, s5.x, s5.y)
		check("跨区路径确定性", res2.get("path", []) == path)
		# 区域内路径
		var near_goal: Vector2i = Vector2i(clamp(s0.x + 5, 0, 47), clamp(s0.y + 3, 0, 29))
		var local: Dictionary = sim.find_path(s0.x, s0.y, near_goal.x, near_goal.y)
		if not local.is_empty():
			check("区域内路径有效", _path_valid(sim, local["path"], s0.x, s0.y, near_goal.x, near_goal.y))
			check("区域内路径不越出区域", _path_in_region(sim, local["path"], 0))
	# 最近食物/木材
	var fp: Dictionary = sim.find_food_path(s0.x, s0.y)
	check("最近食物寻路返回", not fp.is_empty())
	if not fp.is_empty():
		var fpos: Vector2i = Vector2i(int(fp["x"]), int(fp["y"]))
		check("最近食物目标有浆果", sim.world[fpos.y][fpos.x].berries > 0)
		check("最近食物路径有效", _path_valid(sim, fp["path"], s0.x, s0.y, fpos.x, fpos.y))
	var wp: Dictionary = sim.find_wood_path(s0.x, s0.y)
	check("最近木材寻路返回", not wp.is_empty())
	if not wp.is_empty():
		var wpos: Vector2i = Vector2i(int(wp["x"]), int(wp["y"]))
		check("最近木材目标有木材", sim.world[wpos.y][wpos.x].terrain == "forest" and sim.world[wpos.y][wpos.x].wood_left > 0)
		check("最近木材路径有效", _path_valid(sim, wp["path"], s0.x, s0.y, wpos.x, wpos.y))
	# 水域不可走 / 山地 2× 成本
	var water_found: bool = false
	var mountain_found: bool = false
	for y in range(sim.rows):
		for x in range(sim.cols):
			var t = sim.world[y][x]
			if t.terrain == "water" and not water_found:
				water_found = true
				check("水域不可走", not sim.can_walk(x, y))
			if t.terrain == "mountain" and not mountain_found:
				mountain_found = true
				check("山地可走且成本 2×", sim.can_walk(x, y) and is_equal_approx(sim.walk_cost_at(x, y), 2.0))
	check("地图同时存在水域与山地", water_found and mountain_found)
	# 不可达目标（水域）返回空
	for y in range(sim.rows):
		var done: bool = false
		for x in range(sim.cols):
			if sim.world[y][x].terrain == "water":
				var bad: Dictionary = sim.find_path(s0.x, s0.y, x, y)
				check("目标在水域时不可达", bad.is_empty())
				done = true
				break
		if done:
			break


# ------------------------------------------------------------
# A5/I2 夹具：500 个个体
# ------------------------------------------------------------

func _test_fixture() -> void:
	print("[fixture]")
	var sim = Sim.new()
	var r: Dictionary = sim.configure_big_world({"seed": 20261229, "population": 500, "population_hz": 0.0, "track_person_ticks": true})
	check("500 人夹具创建成功", bool(r.get("ok", false)) and sim.persons.size() == 500, str(r))
	check("500 座房屋", sim.houses.size() == 500)
	var counts: Array = []
	for i in range(6):
		counts.append(sim.persons_in_region(i).size())
	check("6 区个体分布 84/84/83/83/83/83", counts == [84, 84, 83, 83, 83, 83], str(counts))
	check("每个个体有房且有主人", sim.houses[0].owner_id != -1 and sim.persons[0].home_id != -1)
	sim.spatial_rebuild()
	var p_first = sim.persons[0]
	var pt_first: Vector2i = sim.person_tile(p_first)
	check("大世界 person_at_tile 走空间索引", sim.person_at_tile(pt_first.x, pt_first.y) != null)
	var all_home: bool = true
	for p in sim.persons:
		if p.home_id == -1 or not sim.house_by_id.has(p.home_id):
			all_home = false
			break
	check("500 个体全部有家", all_home)
	check("区域系统已替换 core.population", not sim.has_system("core.population") and sim.has_system("region.dispatch"))
	var reg_sys: int = 0
	for s in sim.get_systems():
		if String(s["id"]).begins_with("region.") and String(s["id"]).ends_with(".population"):
			reg_sys += 1
	check("注册 6 个 region.<key>.population", reg_sys == 6)
	check("调度 order：population≥210 且 dispatch 在区域之后", int(sim.get_scheduler().get_system_info("region.r0.population")["order"]) >= 210 and int(sim.get_scheduler().get_system_info("region.dispatch")["order"]) > 215)

	# 单步：每个区域系统都 tick，每个个体都被更新一次。
	sim.simulate(Sim.SIM_STEP)
	var steps_ok: bool = true
	for i in range(6):
		if int(sim._region_step_counts[i]) != 1:
			steps_ok = false
	check("单步 6 区全部 tick", steps_ok)
	check("500 个体全部被 tick 一次", sim._region_person_ticks.size() == 500)
	var tick_ok: bool = true
	for p in sim.persons:
		if int(sim._region_person_ticks.get(int(p.id), 0)) != 1:
			tick_ok = false
			break
	check("每个个体 tick 计数=1（无遗漏/重复）", tick_ok)

	# 运行 2 秒：个体仍全部存活，需求推进。
	var hunger_before: float = float(sim.persons[0].hunger)
	_advance(sim, 2.0)
	check("2 秒后仍为 500 个体", sim.persons.size() == 500)
	check("个体需求推进", sim.persons[0].hunger > hunger_before)
	check("500 个体均继续被 tick", sim._region_person_ticks.size() == 500)
	var min_ticks: int = 1000000
	for p in sim.persons:
		min_ticks = mini(min_ticks, int(sim._region_person_ticks.get(int(p.id), 0)))
	check("每个个体 tick 数≥61", min_ticks >= 61, str(min_ticks))

	# 空间索引
	sim.spatial_rebuild()
	var near: Array = sim.spatial_query_radius(24, 15, 4)
	check("空间索引半径查询", near.size() > 0)
	check("空间索引最近个体", sim.spatial_nearest_person(24, 15, 8) != null)
	var p0 = sim.persons[0]
	var rect: Array = sim.spatial_query_rect(0, 0, 10, 10)
	check("空间索引矩形查询", rect is Array)
	var brute: Array = []
	for p in sim.persons:
		var pt: Vector2i = sim.person_tile(p)
		if absi(pt.x - 24) + absi(pt.y - 15) <= 8:
			brute.append(p)
	check("空间索引矩形与全量扫描一致", rect.size() == _count_persons_rect(sim, 0, 0, 10, 10))
	var near_brute: int = 0
	for p in sim.persons:
		var p2: Vector2i = sim.person_tile(p)
		var dx: int = p2.x - 24
		var dy: int = p2.y - 15
		if dx * dx + dy * dy <= 16:
			near_brute += 1
	check("空间索引半径查询与全量扫描一致", near.size() == near_brute)

	# 大世界存档 round-trip（Save 版本扩展见 M2）
	var w: Dictionary = sim.save_game(SAVE_BIG)
	check("大世界文件存档成功", bool(w.get("ok", false)), str(w.get("reason", "")))
	var save_text: String = FileAccess.get_file_as_string(SAVE_BIG)
	check("大世界存档为 version=2 + mode=big", save_text.find("\"version\":2") != -1 and save_text.find("\"mode\":\"big\"") != -1)
	var sim2 = Sim.new()
	var lr: Dictionary = sim2.load_game(SAVE_BIG)
	check("大世界文件读档成功", bool(lr.get("ok", false)), str(lr.get("reason", "")))
	if bool(lr.get("ok", false)):
		check("大世界读档模式/尺寸恢复", sim2.is_big_world() and sim2.cols == 144 and sim2.rows == 60)
		check("大世界读档个体/房屋/区域恢复", sim2.persons.size() == 500 and sim2.houses.size() == 500 and sim2.regions.size() == 6)
		check("大世界读档 biome/region 查表恢复", sim2.biome_map == sim.biome_map and sim2.region_of_tile == sim.region_of_tile)
		_advance(sim, 1.0)
		_advance(sim2, 1.0)
		check("大世界读档后继续模拟一致", JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true) == JSON.stringify(Save.encode_value(sim2.to_save_dict()), "", true))
	_cleanup(SAVE_BIG)

	# 5Hz + 分区错峰：6 步内每个区域各 tick 一次、每个体恰好一次；dispatch 之后刷新。
	var sim3 = Sim.new()
	sim3.configure_big_world({"seed": 20261229, "population": 500, "population_hz": 5.0, "ecology_hz": 1.0, "track_person_ticks": true})
	for i in range(6):
		sim3.simulate(Sim.SIM_STEP)
	var all_once: bool = true
	for i in range(6):
		if int(sim3._region_step_counts[i]) != 1:
			all_once = false
	check("5Hz 错峰：6 步内 6 区各 tick 一次", all_once, str(sim3._region_step_counts))
	var p_once: bool = true
	for p in sim3.persons:
		if int(sim3._region_person_ticks.get(int(p.id), 0)) != 1:
			p_once = false
			break
	check("5Hz 错峰：500 个体 6 步内各 tick 一次", sim3._region_person_ticks.size() == 500 and p_once)

	# 从大世界切回 legacy：默认行为/系统恢复
	var sim4 = Sim.new()
	sim4.configure_world_mode("legacy")
	check("显式切回 legacy 恢复 48×30/3 人", sim4.world_mode == "legacy" and sim4.cols == 48 and sim4.rows == 30 and sim4.persons.size() == 3)
	check("切回 legacy 恢复 core.population", sim4.has_system("core.population") and not sim4.has_system("region.dispatch"))
