extends SceneTree
## 纯模拟测试（可 headless 运行）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_sim.gd

const Sim = preload("res://scripts/sim.gd")

var passed := 0
var failed := 0
var fail_names: Array[String] = []

const VALID_STATES := ["idle", "wander", "seekFood", "eat", "goBuild", "build", "seekWood", "chopWood", "waitWood", "seekReserveWood", "chopReserveWood", "waitReserveWood", "seekOre", "mineOre", "goHome", "claimHouse", "inside", "sleepOutside", "hungry"]


func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("  PASS  ", name)
	else:
		failed += 1
		fail_names.append(name)
		print("  FAIL  ", name, (" | " + extra) if extra != "" else "")


func advance(sim, seconds: float) -> void:
	var steps := int(round(seconds / Sim.SIM_STEP))
	for i in range(steps):
		sim.simulate(Sim.SIM_STEP)


func _find_house_spot(sim) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 999999
	for hy in range(0, Sim.ROWS - 3):
		for hx in range(0, Sim.COLS - 2):
			var c: Dictionary = sim.can_place_house(hx, hy)
			if bool(c.get("ok", false)):
				var score := absi(hx - 26) + absi(hy - 14)
				if score < best_score:
					best_score = score
					best = {"hx": hx, "hy": hy, "cx": hx + 1, "cy": hy + 1}
	return best


func _find_free_grass(sim, avoid_reserved: bool = false) -> Vector2i:
	for y in range(2, Sim.ROWS - 2):
		for x in range(2, Sim.COLS - 2):
			var info: Dictionary = sim.get_tile_info(x, y)
			if info["terrain"] != "grass" or bool(info["bush"]) or int(info["house_id"]) != 0 or int(info["structure_id"]) != 0 or int(info["site_id"]) != 0:
				continue
			if sim.person_at_tile(x, y) != null:
				continue
			if avoid_reserved and sim.is_porch_or_work(x, y):
				continue
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _find_water(sim) -> Vector2i:
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			if sim.get_tile_info(x, y)["terrain"] == "water":
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _find_new_house_since(sim, old_ids: Array) -> Variant:
	for h in sim.houses:
		if old_ids.find(h.id) == -1:
			return h
	return null


func _house_ids(sim) -> Array:
	var ids: Array = []
	for h in sim.houses:
		ids.append(h.id)
	return ids


func _sum_tree_wood(sim) -> int:
	var total := 0
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			total += sim.world[y][x].wood_left
	return total


func _sum_ore(sim, kind: String) -> int:
	var total := 0
	for y in range(sim.ROWS):
		for x in range(sim.COLS):
			var t = sim.world[y][x]
			if t.terrain == "mountain" and t.ore_kind == kind:
				total += t.ore
	return total


func _empty_house_count(sim) -> int:
	var n := 0
	for h in sim.houses:
		if h.owner_id == -1:
			n += 1
	return n


func _spot_has_ore(sim, hx: int, hy: int, kind: String) -> bool:
	for ty in range(maxi(0, hy + 1 - Sim.MINE_RANGE), mini(sim.ROWS - 1, hy + 1 + Sim.MINE_RANGE) + 1):
		for tx in range(maxi(0, hx + 1 - Sim.MINE_RANGE), mini(sim.COLS - 1, hx + 1 + Sim.MINE_RANGE) + 1):
			var t = sim.world[ty][tx]
			if t.terrain == "mountain" and t.ore > 0 and t.ore_kind == kind:
				return true
	return false


func _find_mine_spot(sim, kind: String = "") -> Dictionary:
	var best: Dictionary = {}
	var best_score := 999999
	for hy in range(0, Sim.ROWS - 3):
		for hx in range(0, Sim.COLS - 2):
			if not bool(sim.can_place_house(hx, hy, "mine").get("ok", false)):
				continue
			if kind != "" and not _spot_has_ore(sim, hx, hy, kind):
				continue
			var score := absi(hx - 26) + absi(hy - 14)
			if score < best_score:
				best_score = score
				best = {"hx": hx, "hy": hy, "cx": hx + 1, "cy": hy + 1}
	return best


func _observe_progress(sim, flags: Dictionary) -> void:
	for entry in sim.logs:
		var t := String(entry["text"])
		if t.find("接下了知识塔蓝图") != -1:
			flags["tower_claim"] = true
		if t.find("接下了仓库蓝图") != -1:
			flags["wh_claim"] = true
		if t.find("建好了一座知识塔") != -1:
			flags["tower_built_log"] = true
		if t.find("接下了矿场蓝图") != -1:
			flags["mine_claim"] = true
		if t.find("建好了一座矿场") != -1:
			flags["mine_built_log"] = true
		if t.find("去矿场开采") != -1:
			flags["mine_trip_log"] = true
		if t.find("进入了聚落时代") != -1:
			flags["era2_log"] = true
		if t.find("进入了城邦时代") != -1:
			flags["era3_log"] = true
		if t.find("迁入了聚落") != -1:
			flags["migration_log"] = true
	for ev in sim.pending_toasts:
		var tt := String(ev.get("text", ""))
		if tt.find("知识塔建成") != -1:
			flags["tower_toast"] = true
		if tt.find("时代推进：聚落时代") != -1:
			flags["era2_toast"] = true
		if tt.find("时代推进：城邦时代") != -1:
			flags["era3_toast"] = true
		if tt.find("矿场建成") != -1:
			flags["mine_toast"] = true
	for p in sim.persons:
		if p.state in ["seekOre", "mineOre"]:
			var mtgt: String = sim.get_person_work_target(p)
			var mlabel: String = String(sim.get_person_state_info(p)["label"])
			flags["mining_state"] = true
			if mtgt.find("矿点") != -1 or mtgt.find("开采石料") != -1 or mtgt.find("开采铁矿") != -1:
				flags["mine_work_target"] = true
			if mlabel in ["前往矿点", "开采石料", "开采铁矿"]:
				flags["mine_work_label"] = true
		if p.site_id == -1:
			continue
		var site = sim.site_by_id.get(p.site_id)
		if site == null:
			continue
		var target: String = sim.get_person_work_target(p)
		var label: String = String(sim.get_person_state_info(p)["label"])
		if site.kind == "tower" and p.state in ["goBuild", "build"]:
			if target.find("知识塔工地") != -1:
				flags["tower_target"] = true
			if label in ["前往知识塔工地", "建造知识塔"]:
				flags["tower_label"] = true
		if site.kind == "storehouse" and p.state in ["goBuild", "build"]:
			if target.find("仓库工地") != -1:
				flags["wh_target"] = true
			if label in ["前往仓库工地", "建造仓库"]:
				flags["wh_label"] = true
		if site.kind == "mine" and p.state in ["goBuild", "build"]:
			if target.find("矿场工地") != -1:
				flags["mine_site_target"] = true
			if label in ["前往矿场工地", "建造矿场"]:
				flags["mine_site_label"] = true


func _advance_observe(sim, seconds: float, flags: Dictionary) -> void:
	for i in range(int(round(seconds / Sim.SIM_STEP))):
		sim.simulate(Sim.SIM_STEP)
		_observe_progress(sim, flags)


func _research(sim, id: String, flags: Dictionary) -> Dictionary:
	var r: Dictionary = sim.start_research(id)
	if bool(r.get("ok", false)):
		var guard := 0
		while sim.current_research != "" and guard < 1000:
			sim.simulate(0.1)
			_observe_progress(sim, flags)
			guard += 1
		r["done"] = sim.has_tech(id)
	return r


func _init() -> void:
	print("=== 微缩神明 · Godot 模拟核心测试 ===")
	test_initial()
	test_day_cycle()
	test_wood_blueprint()
	test_wood_regrowth()
	test_storehouse_and_inventory()
	test_storehouse_destruction()
	test_blueprint_kinds_and_tower()
	test_natural_migration()
	test_tech_and_era_progression()
	test_mountains_and_weighted_paths()
	test_mine_and_mining()
	test_tools()
	test_night_house_flood()
	test_starvation()
	test_claim_and_resume()
	test_homeless_blueprint_owner()
	test_long_run()
	print("SIM_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", fail_names)
	quit(1 if failed > 0 else 0)


func test_initial() -> void:
	print("[initial]")
	var sim = Sim.new()
	var counts := {"water": 0, "forest": 0, "grass": 0, "mountain": 0, "bush": 0}
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			var info: Dictionary = sim.get_tile_info(x, y)
			counts[info["terrain"]] += 1
			if bool(info["bush"]):
				counts["bush"] += 1
	check("初始地形：318 水 / 301 森林 / 764 草地 / 57 山地（三片山脊）",
		counts["water"] == 318 and counts["forest"] == 301 and counts["grass"] == 764 and counts["mountain"] == 57, str(counts))
	check("初始 3 丛浆果灌木", counts["bush"] == 3, str(counts))
	check("初始浆果总数 261（山地占用了部分森林）", sim.total_berries == 261 and sim.count_berries_now() == 261, "%d / %d" % [sim.total_berries, sim.count_berries_now()])
	check("初始 3 位居民 / 1 座房子", sim.persons.size() == 3 and sim.houses.size() == 1)
	check("陶陶拥有初始房屋并住在门廊边", sim.persons[2].name == "陶陶" and sim.persons[2].home_id == 1 and sim.houses[0].owner_id == 3)
	check("初始时刻 09:00 白昼", sim.format_clock() == "09:00" and sim.get_phase() == "白昼" and not sim.is_night())
	check("初始日期为第 1 天", sim.day == 1)
	check("初始木材库存为 %d" % Sim.INITIAL_WOOD, sim.wood == Sim.INITIAL_WOOD and int(sim.compute_stats()["wood"]) == Sim.INITIAL_WOOD)
	var forest_with_wood := 0
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			var t = sim.world[y][x]
			if t.terrain == "forest":
				if t.wood_cap == Sim.WOOD_PER_TREE and t.wood_left == Sim.WOOD_PER_TREE:
					forest_with_wood += 1
	check("301 格初始森林各带 %d 份可砍伐木材" % Sim.WOOD_PER_TREE, forest_with_wood == 301 and _sum_tree_wood(sim) == 301 * Sim.WOOD_PER_TREE, "tiles=%d total=%d" % [forest_with_wood, _sum_tree_wood(sim)])
	var stone_tiles := 0
	var iron_tiles := 0
	var barren_mtn := 0
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			var t3 = sim.world[y][x]
			if t3.terrain != "mountain":
				continue
			if t3.ore_kind == "stone" and t3.ore > 0:
				stone_tiles += 1
			elif t3.ore_kind == "iron" and t3.ore > 0:
				iron_tiles += 1
			elif t3.ore <= 0:
				barren_mtn += 1
	check("初始矿点：23 格石料（115 份）、10 格铁矿（51 份）、24 格荒山",
		stone_tiles == 23 and iron_tiles == 10 and barren_mtn == 24,
		"stone=%d iron=%d barren=%d" % [stone_tiles, iron_tiles, barren_mtn])
	var stone_amt := 0
	var iron_amt := 0
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			var t4 = sim.world[y][x]
			if t4.ore_kind == "stone":
				stone_amt += t4.ore
			elif t4.ore_kind == "iron":
				iron_amt += t4.ore
	check("初始矿石总量：石料 115、铁矿 51", stone_amt == 115 and iron_amt == 51, "stone=%d iron=%d" % [stone_amt, iron_amt])
	check("初始房屋与门廊、山口不是山地；三片山脊各留出 2 格宽山口",
		sim.get_tile_info(25, 11)["terrain"] == "grass" and sim.get_tile_info(26, 14)["terrain"] == "grass"
		and sim.get_tile_info(13, 16)["terrain"] == "grass" and sim.get_tile_info(14, 16)["terrain"] == "grass"
		and sim.get_tile_info(38, 19)["terrain"] == "grass"
		and sim.get_tile_info(27, 25)["terrain"] != "mountain")
	check("初始没有蓝图或工地", sim.sites.is_empty() and int(sim.compute_stats()["blueprints"]) == 0 and int(sim.compute_stats()["sites"]) == 0)
	check("初始没有社区建筑、科技与知识，处于黎明时代",
		sim.structures.is_empty() and sim.era == 1 and is_zero_approx(sim.knowledge) and sim.researched_techs.is_empty()
		and int(sim.compute_stats()["towers"]) == 0 and int(sim.compute_stats()["era"]) == 1,
		"structures=%d era=%d k=%s" % [sim.structures.size(), sim.era, sim.knowledge])


func test_day_cycle() -> void:
	print("[day / night cycle]")
	var sim = Sim.new()
	sim.rng.seed = 1001
	advance(sim, 20.0)
	check("白天 20 秒内三人都建好了房子", sim.houses.size() == 3 and sim.sites.is_empty(), "houses=%d sites=%d" % [sim.houses.size(), sim.sites.size()])
	check("三人都还活着", sim.persons.size() == 3)
	var all_home := true
	for p in sim.persons:
		if p.home_id == -1:
			all_home = false
	check("三人都拥有自己的房屋", all_home)
	check("没有选择研究时，知识仍由居民自动产出（20 秒约 3 点）",
		is_equal_approx(sim.knowledge, 3.0) and sim.current_research == "" and sim.get_tech_status("gathering")["state"] == "no_knowledge",
		"k=%s" % sim.knowledge)
	check("浆果总量保持追踪一致", sim.total_berries == sim.count_berries_now(), "%d vs %d" % [sim.total_berries, sim.count_berries_now()])
	var saw_gather_log := false
	var saw_start_log := false
	for entry in sim.logs:
		var txt := String(entry["text"])
		if txt.find("去森林收集木材") != -1:
			saw_gather_log = true
		if txt.find("木材备齐") != -1 and txt.find("开始施工") != -1:
			saw_start_log = true
	check("建屋流程包含“收集木材 → 木材备齐 → 开始施工”", saw_gather_log and saw_start_log)
	var saw_reserve_log := false
	var saw_overflow_log := false
	var saw_warehouse_log := false
	for entry in sim.logs:
		var txt2 := String(entry["text"])
		if txt2.find("去森林收集储备木材") != -1:
			saw_reserve_log = true
		if txt2.find("木材放不下了") != -1:
			saw_overflow_log = true
		if txt2.find("建好了一座仓库") != -1:
			saw_warehouse_log = true
	check("住宅建成后居民采集储备木材，多余木材触发仓库", saw_reserve_log and saw_overflow_log and saw_warehouse_log,
		"reserve=%s overflow=%s warehouse=%s" % [saw_reserve_log, saw_overflow_log, saw_warehouse_log])
	check("仓库建成后存储上限提升到 12（基础 4 + 仓库 8）", sim.storehouse_count() == 1 and sim.wood_capacity() == 12,
		"storehouses=%d cap=%d" % [sim.storehouse_count(), sim.wood_capacity()])
	var harvested := 301 * Sim.WOOD_PER_TREE - _sum_tree_wood(sim)
	var expected_wood := Sim.INITIAL_WOOD + harvested - 2 * Sim.WOOD_COST - Sim.STOREHOUSE_COST
	check("木材守恒：初始 4 + 砍伐 = 两座房屋 8 + 仓库 4 + 库存与随身", sim.total_wood() == expected_wood and sim.wood >= 0,
		"total=%d expected=%d stock=%d harvested=%d" % [sim.total_wood(), expected_wood, sim.wood, harvested])

	sim.jump_time()
	check("拨到夜晚：20:00，第 1 天", sim.is_night() and sim.format_clock() == "20:00" and sim.day == 1, sim.format_clock())
	advance(sim, 15.0)
	var all_in := true
	for p in sim.persons:
		if not p.inside:
			all_in = false
	check("入夜后 15 秒内所有人回屋睡觉", sim.is_night() and all_in, "clock=%s" % sim.format_clock())
	check("夜间屋内居民精力恢复、饥饿缓慢上升", sim.persons[0].energy > 80.0 and sim.persons[0].hunger < 100.0)

	advance(sim, 20.0)
	var all_awake := true
	for p in sim.persons:
		if p.inside:
			all_awake = false
	check("天亮后进入第 2 天并自动醒来", sim.day == 2 and not sim.is_night() and all_awake, "day=%d clock=%s" % [sim.day, sim.format_clock()])


func test_wood_blueprint() -> void:
	print("[wood resource / blueprint]")
	var sim = Sim.new()
	sim.rng.seed = 2121
	advance(sim, 20.0)
	check("蓝图测试前三位居民都已安家", sim.houses.size() == 3 and sim.sites.is_empty(), "houses=%d sites=%d" % [sim.houses.size(), sim.sites.size()])
	var old_ids := _house_ids(sim)
	var houses_before: int = sim.houses.size()
	var spot := _find_house_spot(sim)
	var pr: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]))
	check("玩家放下的是蓝图而不是成品房", bool(pr["ok"]) and sim.houses.size() == houses_before and sim.sites.size() == 1 and int(sim.compute_stats()["blueprints"]) == 1)
	var site = pr.get("site")
	if site == null:
		check("蓝图对象存在", false)
		return
	check("蓝图初始：待认领、需要 4 木材、进度为 0",
		site.is_blueprint and site.owner_id == -1 and site.wood_required == Sim.WOOD_COST and not site.wood_paid and is_zero_approx(site.progress),
		"owner=%s req=%s paid=%s progress=%s" % [site.owner_id, site.wood_required, site.wood_paid, site.progress])

	var builder = null
	for i in range(120):
		advance(sim, 0.25)
		if site.owner_id != -1:
			builder = sim.person_by_id.get(site.owner_id)
			break
	check("有房的居民也会认领房屋蓝图", builder != null and builder.home_id != -1 and builder.site_id == site.id,
		"builder=%s home=%s" % [builder.name if builder != null else "null", builder.home_id if builder != null else "?"])

	var saw_wood_gain := false
	var saw_progress := false
	var progress_during_gather := 0.0
	var paid_seen := false
	var stock_before_pay := -1
	var stock_after_pay := -1
	var wood_never_negative := true
	var saw_chopping := false
	var max_held_seen := 0
	var prev_wood: int = sim.wood
	var finished := false
	for i in range(1200):
		advance(sim, 0.1)
		if sim.wood < 0:
			wood_never_negative = false
		for q in sim.persons:
			if q.state in ["seekWood", "chopWood", "seekReserveWood", "chopReserveWood"]:
				saw_chopping = true
			max_held_seen = maxi(max_held_seen, q.held_wood)
			if q.held_wood > sim.personal_cap():
				wood_never_negative = false
		if not sim.site_by_id.has(site.id):
			finished = true
			break
		if not site.wood_paid:
			if sim.wood > prev_wood:
				saw_wood_gain = true
			progress_during_gather = maxf(progress_during_gather, site.progress)
		else:
			if not paid_seen:
				paid_seen = true
				stock_before_pay = prev_wood
				stock_after_pay = sim.wood
			if site.progress > 0.05:
				saw_progress = true
		prev_wood = sim.wood

	check("备料期间有人在砍树并随身携带木材（每人不超过 4 份）", saw_chopping and max_held_seen > 0 and max_held_seen <= sim.personal_cap(),
		"chopping=%s max_held=%d" % [saw_chopping, max_held_seen])
	check("木材未备齐前工地进度一直为 0", progress_during_gather <= 0.0001, str(progress_during_gather))
	check("木材备齐时扣除 4 份库存，之后才开始施工", paid_seen and stock_before_pay >= Sim.WOOD_COST and stock_after_pay == stock_before_pay - Sim.WOOD_COST,
		"before=%d after=%d paid=%s" % [stock_before_pay, stock_after_pay, paid_seen])
	check("施工期间进度条持续递增", saw_progress)
	check("蓝图最终变成真正的房屋", finished and sim.houses.size() == houses_before + 1, "finished=%s houses=%d" % [finished, sim.houses.size()])
	check("木材库存始终非负", wood_never_negative)

	var new_house = _find_new_house_since(sim, old_ids)
	check("有房居民建好的蓝图成为空屋，等待新居民入住", new_house != null and new_house.owner_id == -1 and new_house.hx == int(spot["hx"]) and new_house.hy == int(spot["hy"]),
		"new_house=%s" % str(new_house))
	check("有房建造者仍保留自己原来的家", builder != null and builder.home_id != -1 and new_house != null and builder.home_id != new_house.id,
		"builder.home=%s new=%s" % [builder.home_id if builder != null else "?", new_house.id if new_house != null else "?"])

	var saw_claim_log := false
	var saw_gather_log := false
	var saw_start_log := false
	var saw_empty_log := false
	for entry in sim.logs:
		var txt := String(entry["text"])
		if txt.find("接下了房屋蓝图") != -1:
			saw_claim_log = true
		if txt.find("去森林收集木材") != -1:
			saw_gather_log = true
		if txt.find("木材备齐") != -1 and txt.find("开始施工") != -1:
			saw_start_log = true
		if txt.find("建好了一座新房，等待新居民入住") != -1:
			saw_empty_log = true
	check("日志完整记录认领蓝图、收集木材、开工与空屋完工", saw_claim_log and saw_gather_log and saw_start_log and saw_empty_log,
		"claim=%s gather=%s start=%s empty=%s" % [saw_claim_log, saw_gather_log, saw_start_log, saw_empty_log])


func test_wood_regrowth() -> void:
	print("[wood regrowth / forest tool]")
	var sim = Sim.new()
	var grass := _find_free_grass(sim, true)
	sim.paint_terrain_tiles([grass], "forest")
	var info: Dictionary = sim.get_tile_info(grass.x, grass.y)
	check("森林之手种出的森林自带 4 份可砍伐木材",
		info["terrain"] == "forest" and int(info["wood_cap"]) == Sim.WOOD_PER_TREE and int(info["wood_left"]) == Sim.WOOD_PER_TREE, str(info))
	check("种出森林后浆果总数仍一致", sim.total_berries == sim.count_berries_now())
	sim.paint_terrain_tiles([grass], "grass")
	info = sim.get_tile_info(grass.x, grass.y)
	check("草地之手会把树桩和木材一起清掉", info["terrain"] == "grass" and int(info["wood_left"]) == 0 and int(info["wood_cap"]) == 0, str(info))

	var target := Vector2i(-1, -1)
	for y in range(Sim.ROWS):
		for x in range(Sim.COLS):
			if sim.world[y][x].terrain == "forest":
				target = Vector2i(x, y)
				break
		if target.x >= 0:
			break
	check("找到用于测试再生的森林格", target.x >= 0)
	if target.x < 0:
		return
	var t = sim.world[target.y][target.x]
	t.wood_left = 0
	t.wood_regrow = 0.0
	sim.regrow_wood(Sim.WOOD_REGROW_TIME - 0.5)
	check("不到再生时间，森林不会恢复木材", t.wood_left == 0, "left=%d" % t.wood_left)
	sim.regrow_wood(1.0)
	check("约 22 秒后森林重新长出一份木材", t.wood_left == 1, "left=%d" % t.wood_left)
	sim.regrow_wood(Sim.WOOD_REGROW_TIME * 10.0)
	check("森林可砍伐木材不会超过上限", t.wood_left == Sim.WOOD_PER_TREE, "left=%d cap=%d" % [t.wood_left, t.wood_cap])


func test_storehouse_and_inventory() -> void:
	print("[personal inventory / storehouse / work targets]")
	var sim = Sim.new()
	sim.rng.seed = 9090
	check("初始：木材 4/4、仓库 0、个人随身 0", sim.total_wood() == 4 and sim.wood_capacity() == 4 and sim.storehouse_count() == 0 and sim.wood_reserve_target() == 8,
		"total=%d cap=%d target=%d" % [sim.total_wood(), sim.wood_capacity(), sim.wood_reserve_target()])
	var saw_reserve_state := false
	var saw_chop_reserve := false
	var saw_held_positive := false
	var max_held := 0
	var saw_house_site_go := false
	var saw_house_site_build := false
	var saw_storehouse_go := false
	var saw_storehouse_build := false
	var saw_storehouse_target := false
	var saw_storehouse_label := false
	var saw_reserve_target := false
	var saw_home_target := false
	var held_cap_ok := true
	for i in range(400):
		advance(sim, 0.1)
		for p in sim.persons:
			if p.held_wood < 0 or p.held_wood > sim.personal_cap():
				held_cap_ok = false
			max_held = maxi(max_held, p.held_wood)
			if p.held_wood > 0:
				saw_held_positive = true
			var tgt: String = sim.get_person_work_target(p)
			var info: Dictionary = sim.get_person_state_info(p)
			if p.state == "chopReserveWood":
				saw_chop_reserve = true
				saw_reserve_state = true
				if tgt.find("储备木材") != -1:
					saw_reserve_target = true
			elif p.state == "seekReserveWood":
				saw_reserve_state = true
				if tgt.find("储备木材") != -1:
					saw_reserve_target = true
			var site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site != null and site.kind == "house":
				if p.state == "goBuild":
					saw_house_site_go = true
					if tgt.find("房屋工地") == -1:
						saw_house_site_go = false
				elif p.state == "build":
					saw_house_site_build = true
					if tgt.find("房屋工地") == -1:
						saw_house_site_build = false
			if site != null and site.kind == "storehouse":
				if p.state == "goBuild":
					saw_storehouse_go = true
					if tgt.find("仓库工地") != -1:
						saw_storehouse_target = true
					if String(info["label"]) == "前往仓库工地":
						saw_storehouse_label = true
				elif p.state == "build":
					saw_storehouse_build = true
					if tgt.find("仓库工地") != -1 and tgt.find("%") != -1:
						saw_storehouse_target = true
					if String(info["label"]) == "建造仓库":
						saw_storehouse_label = true
			if p.state == "inside" and tgt.find("房屋 #") != -1:
				saw_home_target = true
	check("每人随身木材始终在 0–4 份之间，且确实有人携带过木材", held_cap_ok and saw_held_positive and max_held >= 1 and max_held <= 4,
		"max_held=%d cap_ok=%s" % [max_held, held_cap_ok])
	check("住宅施工阶段的工作目标指向房屋工地", saw_house_site_go and saw_house_site_build)
	check("居民会进入储备采集状态，工作目标显示储备木材", saw_reserve_state and saw_chop_reserve and saw_reserve_target)
	check("仓库施工时目标与状态标签都指向仓库工地", saw_storehouse_build and saw_storehouse_target and saw_storehouse_label,
		"go=%s build=%s target=%s label=%s" % [saw_storehouse_go, saw_storehouse_build, saw_storehouse_target, saw_storehouse_label])
	check("夜晚在屋内时工作目标指向具体房屋", saw_home_target)
	check("仓库建成后存储上限为 12，木材总量不超过上限", sim.storehouse_count() == 1 and sim.wood_capacity() == 12 and sim.total_wood() <= sim.wood_capacity() and sim.total_wood() >= sim.wood_reserve_target(),
		"storehouses=%d cap=%d total=%d" % [sim.storehouse_count(), sim.wood_capacity(), sim.total_wood()])
	var saw_overflow_log := false
	var saw_built_log := false
	for entry in sim.logs:
		var txt := String(entry["text"])
		if txt.find("木材放不下了") != -1:
			saw_overflow_log = true
		if txt.find("建好了一座仓库") != -1:
			saw_built_log = true
	check("日志记录多出来的木材触发仓库并落成", saw_overflow_log and saw_built_log)
	var saw_toast := false
	for ev in sim.pending_toasts:
		if String(ev.get("text", "")).find("仓库建成") != -1:
			saw_toast = true
	check("仓库落成会生成 Toast 提示", saw_toast)


func test_storehouse_destruction() -> void:
	print("[storehouse destruction / rebuild]")
	var sim = Sim.new()
	sim.rng.seed = 9191
	var guard := 0
	while sim.storehouse_count() == 0 and guard < 800:
		advance(sim, 0.1)
		guard += 1
	check("先自动建成一座仓库", sim.storehouse_count() == 1 and sim.wood_capacity() == 12,
		"storehouses=%d cap=%d" % [sim.storehouse_count(), sim.wood_capacity()])
	if sim.storehouse_count() == 0:
		return
	# 人为把库存堆到 10，方便验证仓库倒塌后库存被压回新的上限。
	sim.wood = 10
	for p in sim.persons:
		p.held_wood = 0
	var st = null
	for candidate in sim.structures:
		if candidate.kind == "storehouse":
			st = candidate
			break
	check("找到要测试的仓库", st != null)
	if st == null:
		return
	var wr: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(st.hx + 1, st.hy + 1, 1), "water")
	check("水域会冲毁仓库", int(wr["storehouses"]) == 1 and sim.storehouse_count() == 0 and not sim.structure_by_id.has(st.id), str(wr))
	check("仓库被毁后存储上限降回 4，超出的库存木材散失", sim.wood_capacity() == 4 and sim.wood == 4,
		"cap=%d stock=%d" % [sim.wood_capacity(), sim.wood])
	var saw_destroy_log := false
	var saw_lost_log := false
	for entry in sim.logs:
		var txt := String(entry["text"])
		if txt.find("仓库") != -1 and txt.find("存储上限降至 4") != -1:
			saw_destroy_log = true
		if txt.find("库存木材散失") != -1:
			saw_lost_log = true
	check("仓库倒塌与木材散失都写入日志", saw_destroy_log and saw_lost_log)
	# 之后多余木材会再次触发重建。
	var guard2 := 0
	while sim.storehouse_count() == 0 and guard2 < 1600:
		advance(sim, 0.1)
		guard2 += 1
	check("重新积累多余木材后会再建一座仓库", sim.storehouse_count() == 1 and sim.wood_capacity() == 12,
		"storehouses=%d cap=%d steps=%d" % [sim.storehouse_count(), sim.wood_capacity(), guard2])


func test_blueprint_kinds_and_tower() -> void:
	print("[blueprint kinds / knowledge tower]")
	var sim = Sim.new()
	sim.rng.seed = 3030
	advance(sim, 20.0)
	check("起点：3 房、1 仓库、无工地", sim.houses.size() == 3 and sim.storehouse_count() == 1 and sim.sites.is_empty(),
		"houses=%d wh=%d sites=%d" % [sim.houses.size(), sim.storehouse_count(), sim.sites.size()])
	var labels := {"tower": "知识塔", "storehouse": "仓库", "house": "房屋"}
	var sites_by_kind := {}
	for kind in ["tower", "storehouse", "house"]:
		var spot := _find_house_spot(sim)
		var pr: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]), kind)
		check("蓝图工具可以放下%s蓝图" % labels[kind],
			bool(pr.get("ok", false)) and pr["site"].kind == kind and pr["site"].owner_id == -1 and pr["site"].wood_required == 4 and pr["site"].is_blueprint,
			str(pr))
		if bool(pr.get("ok", false)):
			sites_by_kind[kind] = pr["site"]
	check("三种建筑蓝图可以同时存在", sites_by_kind.size() == 3 and sim.sites.size() == 3 and int(sim.compute_stats()["blueprints"]) == 3,
		"kinds=%d sites=%d" % [sites_by_kind.size(), sim.sites.size()])
	var flags := {}
	var guard := 0
	while not sim.sites.is_empty() and guard < 1500:
		_advance_observe(sim, 0.1, flags)
		guard += 1
	_observe_progress(sim, flags)
	check("居民会接下知识塔蓝图和仓库蓝图", flags.get("tower_claim", false) and flags.get("wh_claim", false), str(flags))
	check("知识塔工地的工作目标与状态标签正确", flags.get("tower_target", false) and flags.get("tower_label", false), str(flags))
	check("仓库工地的工作目标与状态标签正确", flags.get("wh_target", false) and flags.get("wh_label", false), str(flags))
	check("三张蓝图全部建成：+1 房、+1 仓库、+1 知识塔",
		sim.houses.size() == 4 and sim.storehouse_count() == 2 and sim.tower_count() == 1 and sim.sites.is_empty(),
		"houses=%d wh=%d tower=%d sites=%d" % [sim.houses.size(), sim.storehouse_count(), sim.tower_count(), sim.sites.size()])
	check("知识塔落成写入日志与 Toast", flags.get("tower_built_log", false) and flags.get("tower_toast", false), str(flags))
	var expected_rate := 0.05 * float(sim.persons.size()) + 0.06 * float(sim.tower_count())
	check("知识塔提高知识产出", is_equal_approx(sim.knowledge_rate(), expected_rate) and sim.knowledge_rate() > 0.15,
		"rate=%s expected=%s" % [sim.knowledge_rate(), expected_rate])
	var tower = null
	for st in sim.structures:
		if st.kind == "tower":
			tower = st
	check("知识塔写入结构表", tower != null and sim.tower_count() == 1)
	if tower != null:
		var ti: Dictionary = sim.get_tile_info(tower.hx + 1, tower.hy + 1)
		check("tile_info 返回 structure_id 指向知识塔", int(ti["structure_id"]) == tower.id, str(ti))
		var rate_before: float = sim.knowledge_rate()
		var wr: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(tower.hx + 1, tower.hy + 1, 1), "water")
		check("水域会冲毁知识塔", int(wr["towers"]) == 1 and sim.tower_count() == 0 and not sim.structure_by_id.has(tower.id), str(wr))
		check("知识塔被毁后知识产出下降", sim.knowledge_rate() < rate_before, "%s -> %s" % [rate_before, sim.knowledge_rate()])


func test_natural_migration() -> void:
	print("[natural migration]")
	var sim = Sim.new()
	sim.rng.seed = 4040
	advance(sim, 20.0)
	check("3 人住满 3 座房，没有空屋", sim.persons.size() == 3 and _empty_house_count(sim) == 0,
		"pop=%d empty=%d" % [sim.persons.size(), _empty_house_count(sim)])
	# 先过一个黎明：没有空屋，所以不会有人迁入。
	var flags0 := {}
	advance(sim, 55.0)
	_observe_progress(sim, flags0)
	check("没有空屋时，即使过了黎明也不会自然迁入",
		sim.day >= 2 and sim.persons.size() == 3 and not flags0.get("migration_log", false),
		"day=%d pop=%d" % [sim.day, sim.persons.size()])
	for k in range(2):
		var spot := _find_house_spot(sim)
		var pr: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]), "house")
		check("放下第 %d 座空屋蓝图" % (k + 1), bool(pr.get("ok", false)))
	var guard := 0
	while (sim.houses.size() < 5 or not sim.sites.is_empty()) and guard < 1000:
		sim.simulate(0.1)
		guard += 1
	check("两座空屋建好后，人口仍为 3，空屋 2 座",
		sim.houses.size() == 5 and sim.persons.size() == 3 and _empty_house_count(sim) == 2,
		"houses=%d pop=%d empty=%d" % [sim.houses.size(), sim.persons.size(), _empty_house_count(sim)])
	var flags := {}
	var last_pop: int = sim.persons.size()
	guard = 0
	while sim.persons.size() == last_pop and guard < 1000:
		_advance_observe(sim, 0.1, flags)
		guard += 1
	check("下一个黎明，空屋会吸引一位新居民迁入", sim.persons.size() == 4 and flags.get("migration_log", false),
		"pop=%d flags=%s" % [sim.persons.size(), str(flags)])
	if sim.persons.size() == 4:
		var newcomer = sim.persons[sim.persons.size() - 1]
		check("迁入者直接住进空屋", newcomer.home_id != -1 and sim.house_by_id.has(newcomer.home_id) and sim.house_by_id[newcomer.home_id].owner_id == newcomer.id,
			"home=%s" % newcomer.home_id)
	check("迁入后无家可归者为 0，还剩 1 座空屋", sim.homeless_count() == 0 and _empty_house_count(sim) == 1,
		"homeless=%d empty=%d" % [sim.homeless_count(), _empty_house_count(sim)])


func test_tech_and_era_progression() -> void:
	print("[tech / era progression]")
	var sim = Sim.new()
	sim.rng.seed = 7777
	advance(sim, 20.0)
	var flags := {}
	_observe_progress(sim, flags)
	check("起点：黎明时代、知识自动累积到约 3、没有科技",
		sim.era == 1 and sim.knowledge > 2.5 and sim.knowledge < 3.5 and sim.researched_techs.is_empty(),
		"era=%d k=%s techs=%d" % [sim.era, sim.knowledge, sim.researched_techs.size()])
	check("未选择研究时居民也自动产出知识；知识不足时不能开始研究",
		sim.current_research == "" and sim.knowledge_rate() > 0.0 and sim.get_tech_status("gathering")["state"] == "no_knowledge"
		and not bool(sim.start_research("gathering")["ok"]),
		"status=%s" % str(sim.get_tech_status("gathering")))
	check("未进入聚落时代时，聚落科技处于未解锁状态", sim.get_tech_status("farming")["state"] == "locked_era")
	check("时代条件未满足时无法推进", not sim.can_advance_era() and not sim.advance_era() and sim.era == 1)
	var labels := {"tower": "知识塔", "storehouse": "仓库", "house": "房屋"}
	for kind in ["house", "house", "tower"]:
		var spot := _find_house_spot(sim)
		var pr: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]), kind)
		check("为聚落时代放下%s蓝图" % labels[kind], bool(pr.get("ok", false)))
	sim.knowledge = 80.0
	var res: Dictionary = sim.start_research("gathering")
	check("开始研究采集术：扣除 10 知识并进入研究中",
		bool(res.get("ok", false)) and sim.current_research == "gathering" and is_equal_approx(sim.knowledge, 70.0),
		str(res))
	check("研究进行中不能同时开始另一项", not bool(sim.start_research("carpentry")["ok"]), str(sim.start_research("carpentry")))
	var guard := 0
	while sim.current_research != "" and guard < 300:
		_advance_observe(sim, 0.1, flags)
		guard += 1
	check("采集术完成：随身 +1、砍树时间 -25%",
		sim.has_tech("gathering") and sim.personal_cap() == 5 and is_equal_approx(sim.chop_time(), 0.9),
		"cap=%d chop=%s" % [sim.personal_cap(), sim.chop_time()])
	check("研究完成后知识继续自动累积", sim.knowledge > 70.0, str(sim.knowledge))

	# 木工术（同时验证“另一项已满足前置的科技显示研究进行中”）
	sim.knowledge = 80.0
	check("开始研究木工术", bool(sim.start_research("carpentry")["ok"]) and sim.current_research == "carpentry")
	check("木工术研究期间，已满足前置的仓储术处于“研究进行中”",
		sim.get_tech_status("storage")["state"] == "busy" and not bool(sim.start_research("storage")["ok"]),
		str(sim.get_tech_status("storage")))
	guard = 0
	while sim.current_research != "" and guard < 300:
		_advance_observe(sim, 0.1, flags)
		guard += 1
	check("木工术完成：建造时间 8 → 6.4 秒", sim.has_tech("carpentry") and is_equal_approx(sim.build_time(), 6.4), str(sim.build_time()))
	check("仓储术完成：基础库存 4 → 6、每座仓库 +8 → +10",
		bool(_research(sim, "storage", flags).get("done", false)) and sim.base_storage() == 6 and sim.warehouse_storage() == 10,
		"base=%d wh=%d" % [sim.base_storage(), sim.warehouse_storage()])

	# 为城邦时代准备矿场：石料矿场一座、铁矿矿场一座（都需要建在矿脉 6 格内）。
	var stone_spot := _find_mine_spot(sim, "stone")
	var iron_spot := _find_mine_spot(sim, "iron")
	var mine_ok := false
	if not stone_spot.is_empty() and not iron_spot.is_empty():
		var mp1: Dictionary = sim.place_blueprint_at_tile(int(stone_spot["cx"]), int(stone_spot["cy"]), "mine")
		var mp2: Dictionary = sim.place_blueprint_at_tile(int(iron_spot["cx"]), int(iron_spot["cy"]), "mine")
		mine_ok = bool(mp1.get("ok", false)) and bool(mp2.get("ok", false))
	check("在石料矿脉和铁矿矿脉附近各放下一座矿场蓝图", mine_ok, "stone=%s iron=%s" % [str(stone_spot), str(iron_spot)])
	var mine_sites := 0
	for s in sim.sites:
		if s.kind == "mine" and s.owner_id == -1:
			mine_sites += 1
	check("矿场蓝图进入待认领队列", mine_sites >= 2, "mine_sites=%d" % mine_sites)

	# 为城邦时代准备：3 座房屋、第二座知识塔、第二座仓库（都会在等聚落时代条件时建好）。
	for kind in ["house", "house", "house", "tower", "storehouse"]:
		var spot2 := _find_house_spot(sim)
		var pr2: Dictionary = sim.place_blueprint_at_tile(int(spot2["cx"]), int(spot2["cy"]), kind)
		check("为城邦时代放下%s蓝图" % labels[kind], bool(pr2.get("ok", false)))

	# 等待聚落时代条件（全部为真实模拟，知识已注入以跳过漫长积累）。
	guard = 0
	while not sim.can_advance_era() and guard < 3000:
		_advance_observe(sim, 0.1, flags)
		guard += 1
	_observe_progress(sim, flags)
	var reqs2: Array = sim.get_era_requirements(2)
	var ok2 := true
	for req in reqs2:
		if not bool(req["ok"]):
			ok2 = false
	check("聚落时代条件全部满足：3 项科技、5 人、有房、仓库、知识塔、第 2 天后",
		sim.era == 1 and sim.can_advance_era() and ok2 and sim.persons.size() >= 5 and sim.storehouse_count() >= 1 and sim.tower_count() >= 1 and sim.homeless_count() == 0,
		"pop=%d wh=%d tw=%d day=%d" % [sim.persons.size(), sim.storehouse_count(), sim.tower_count(), sim.day])
	check("自然迁入让聚落人口增长，且有人迁入的日志", flags.get("migration_log", false) and sim.persons.size() >= 5, str(flags))
	check("知识塔/仓库蓝图被居民接下并施工，目标与状态标签正确",
		flags.get("tower_claim", false) and flags.get("tower_target", false) and flags.get("tower_label", false)
		and flags.get("wh_claim", false) and flags.get("wh_target", false) and flags.get("wh_label", false),
		str(flags))
	check("进入聚落时代", sim.advance_era() and sim.era == 2 and String(Sim.ERA_NAMES[sim.era]) == "聚落时代", "era=%d" % sim.era)
	_observe_progress(sim, flags)
	check("时代推进写入日志与 Toast", flags.get("era2_log", false) and flags.get("era2_toast", false), str(flags))

	sim.knowledge = 120.0
	check("农业：浆果再生时间 24 → 16 秒",
		bool(_research(sim, "farming", flags).get("done", false)) and is_equal_approx(sim.berry_regrow_time(), 16.0), str(sim.berry_regrow_time()))
	check("文字：研究完成", bool(_research(sim, "writing", flags).get("done", false)))
	var rate_expected := (0.05 * float(sim.persons.size()) + 0.06 * float(sim.tower_count())) * 1.25
	check("文字使知识产出 +25%（居民 + 知识塔）", is_equal_approx(sim.knowledge_rate(), rate_expected),
		"rate=%s expected=%s" % [sim.knowledge_rate(), rate_expected])

	# 等待城邦时代条件：8 人、2 仓库、2 知识塔、平均饥饿 ≤ 60、第 4 天后。
	guard = 0
	while not sim.can_advance_era() and guard < 4000:
		_advance_observe(sim, 0.1, flags)
		guard += 1
	_observe_progress(sim, flags)
	var reqs3: Array = sim.get_era_requirements(3)
	var ok3 := true
	for req in reqs3:
		if not bool(req["ok"]):
			ok3 = false
	check("城邦时代条件全部满足：聚落科技、8 人、有房、2 仓库、2 知识塔、石料/铁矿、平均饥饿、第 4 天后",
		sim.era == 2 and sim.can_advance_era() and ok3 and reqs3.size() == 7 and sim.persons.size() >= 8 and sim.storehouse_count() >= 2 and sim.tower_count() >= 2 and sim.homeless_count() == 0
		and sim.stone >= 8 and sim.iron >= 4 and sim.structure_count("mine") >= 2,
		"pop=%d wh=%d tw=%d mines=%d stone=%d iron=%d empty=%d avg=%s day=%d" % [sim.persons.size(), sim.storehouse_count(), sim.tower_count(), sim.structure_count("mine"), sim.stone, sim.iron, _empty_house_count(sim), sim.avg_hunger(), sim.day])
	var ore_req_ok := false
	for req in reqs3:
		if String(req["text"]).find("石料") != -1 and String(req["text"]).find("铁矿") != -1 and bool(req["ok"]):
			ore_req_ok = true
	check("城邦条件清单包含“石料 ≥ 8、铁矿 ≥ 4”", ore_req_ok, str(reqs3))
	check("矿场蓝图被居民接下并建成，矿工目标/标签/日志正确",
		flags.get("mine_claim", false) and flags.get("mine_built_log", false) and flags.get("mine_toast", false)
		and flags.get("mine_site_target", false) and flags.get("mine_site_label", false)
		and flags.get("mining_state", false) and flags.get("mine_work_target", false) and flags.get("mine_work_label", false)
		and flags.get("mine_trip_log", false),
		str(flags))
	check("空屋被自然迁入者填满", sim.persons.size() >= 8 and _empty_house_count(sim) == 0 and sim.homeless_count() == 0,
		"pop=%d empty=%d" % [sim.persons.size(), _empty_house_count(sim)])
	check("进入城邦时代", sim.advance_era() and sim.era == 3 and String(Sim.ERA_NAMES[sim.era]) == "城邦时代", "era=%d" % sim.era)
	_observe_progress(sim, flags)
	check("城邦时代推进写入日志与 Toast", flags.get("era3_log", false) and flags.get("era3_toast", false), str(flags))
	check("城邦时代是最高时代，不能再推进", not sim.can_advance_era() and not sim.advance_era() and sim.era == 3)

	sim.knowledge = 120.0
	check("机械：建造时间再 -20%（8 → 6.4 → 5.12 秒）",
		bool(_research(sim, "machinery", flags).get("done", false)) and is_equal_approx(sim.build_time(), 5.12), str(sim.build_time()))
	check("律法：人口上限 16、每黎明最多迁入 2 人、不检查平均饥饿",
		bool(_research(sim, "law", flags).get("done", false)) and sim.population_cap() == 16 and sim.migration_per_dawn() == 2 and sim.migration_hunger_limit() >= 999.0,
		"cap=%d per_dawn=%d limit=%s" % [sim.population_cap(), sim.migration_per_dawn(), sim.migration_hunger_limit()])
	check("七项科技全部研究完成", sim.researched_techs.size() == 7, str(sim.researched_techs))


func test_mountains_and_weighted_paths() -> void:
	print("[mountains / ore placement / weighted paths]")
	var sim = Sim.new()
	sim.rng.seed = 5151
	var mtile := Vector2i(-1, -1)
	var gtile := Vector2i(-1, -1)
	for y in range(sim.ROWS):
		for x in range(sim.COLS):
			var t = sim.world[y][x]
			if t.terrain == "mountain" and mtile.x < 0:
				mtile = Vector2i(x, y)
			elif t.terrain == "grass" and gtile.x < 0 and sim.get_tile_info(x, y)["structure_id"] == 0:
				gtile = Vector2i(x, y)
	check("山地移动成本为 2.0，草地为 1.0", is_equal_approx(sim.walk_cost_at(mtile.x, mtile.y), 2.0) and is_equal_approx(sim.walk_cost_at(gtile.x, gtile.y), 1.0),
		"mountain=%s grass=%s" % [sim.walk_cost_at(mtile.x, mtile.y), sim.walk_cost_at(gtile.x, gtile.y)])

	# 划出一块测试区：先清成草地，再在 y=5 的 x=8..11 放一条 4 格山脊，上下两行保持草地。
	for x in range(4, 14):
		for y in range(3, 8):
			sim.paint_terrain_tiles([Vector2i(x, y)], "grass")
	for x in range(8, 12):
		sim.paint_terrain_tiles([Vector2i(x, 5)], "mountain")
	check("山地不可放蓝图、不可放浆果丛",
		not bool(sim.can_place_house(7, 4).get("ok", true)) and String(sim.can_place_house(7, 4).get("reason", "")).find("山地") != -1
		and not bool(sim.place_food_at_tile(9, 5).get("ok", true)),
		str(sim.can_place_house(7, 4)))

	var detour: Dictionary = sim._bfs(5, 5, 0, 12, 5)
	var dpath: Array = detour.get("path", [])
	var crosses_mountain := false
	for step in dpath:
		if int(step.x) >= 8 and int(step.x) <= 11 and int(step.y) == 5:
			crosses_mountain = true
	check("加权寻路宁可绕 2 格也不穿过 4 格山脊（直线 7 步 → 绕行 9 步）", not dpath.is_empty() and not crosses_mountain and dpath.size() == 9,
		"path=%s" % str(dpath))

	# 实际行走时间：山地上 3 步 vs 草地上 3 步，应约为 2 倍。
	var pa = sim._add_person({"name": "测山", "tx": 8, "ty": 5})
	var pb = sim._add_person({"name": "测路", "tx": 8, "ty": 4})
	var path_m: Array[Vector2i] = [Vector2i(9, 5), Vector2i(10, 5), Vector2i(11, 5)]
	var path_g: Array[Vector2i] = [Vector2i(9, 4), Vector2i(10, 4), Vector2i(11, 4)]
	pa.path = path_m
	pb.path = path_g
	var tm := 0.0
	var tg := 0.0
	while not pa.path.is_empty() and tm < 10.0:
		sim.advance_path(pa, 0.01)
		tm += 0.01
	while not pb.path.is_empty() and tg < 10.0:
		sim.advance_path(pb, 0.01)
		tg += 0.01
	var ratio := tm / maxf(0.001, tg)
	check("山地上实际行走耗时约为草地的 2 倍", ratio > 1.75 and ratio < 2.25, "mountain=%s grass=%s ratio=%s" % [tm, tg, ratio])

	# 矿石单独放置：先画山地不会自动带矿；只能在已有山地上放矿点。
	sim.paint_terrain_tiles([Vector2i(4, 3)], "mountain")
	var mt1: Dictionary = sim.get_tile_info(4, 3)
	check("用山地之手画出的山地默认没有矿", mt1["terrain"] == "mountain" and String(mt1["ore_kind"]) == "" and int(mt1["ore"]) == 0, str(mt1))
	var ore_bad: Dictionary = sim.paint_ore_tiles([Vector2i(5, 3)], "stone")
	check("在草地上放矿点会被拒绝", not bool(ore_bad.get("ok", true)) and int(ore_bad.get("placed", -1)) == 0, str(ore_bad))
	var ore_ok: Dictionary = sim.paint_ore_tiles([Vector2i(4, 3)], "stone")
	var mt2: Dictionary = sim.get_tile_info(4, 3)
	check("在已有山地上单独放置石料矿", bool(ore_ok.get("ok", false)) and int(ore_ok.get("placed", 0)) == 1
		and String(mt2["ore_kind"]) == "stone" and int(mt2["ore"]) == Sim.ORE_PER_TILE and int(mt2["ore_cap"]) == Sim.ORE_PER_TILE, str(mt2))
	sim.paint_ore_tiles([Vector2i(4, 3)], "iron")
	check("矿点可改为铁矿", String(sim.get_tile_info(4, 3)["ore_kind"]) == "iron")
	sim.paint_terrain_tiles([Vector2i(4, 3)], "grass")
	check("用草地覆盖山地会清除矿点", sim.get_tile_info(4, 3)["terrain"] == "grass" and String(sim.get_tile_info(4, 3)["ore_kind"]) == "" and int(sim.get_tile_info(4, 3)["ore"]) == 0)


func test_mine_and_mining() -> void:
	print("[mine blueprint / mining]")
	var sim = Sim.new()
	sim.rng.seed = 4242
	advance(sim, 20.0)
	check("起点：石料 0、铁矿 0、没有矿场", sim.stone == 0 and sim.iron == 0 and sim.structure_count("mine") == 0,
		"stone=%d iron=%d mines=%d" % [sim.stone, sim.iron, sim.structure_count("mine")])
	var far_spot: Dictionary = {}
	for hy in range(0, Sim.ROWS - 3):
		for hx in range(0, Sim.COLS - 2):
			if bool(sim.can_place_house(hx, hy).get("ok", false)) and not bool(sim.can_place_house(hx, hy, "mine").get("ok", false)):
				far_spot = {"hx": hx, "hy": hy}
				break
		if not far_spot.is_empty():
			break
	check("远离矿脉的位置不能放矿场（必须 6 格内有矿点）", not far_spot.is_empty()
		and String(sim.can_place_house(int(far_spot["hx"]), int(far_spot["hy"]), "mine").get("reason", "")).find("矿脉") != -1,
		str(far_spot))
	var stone_spot := _find_mine_spot(sim, "stone")
	check("能找到靠近石料矿脉的矿场位置", not stone_spot.is_empty(), "stone=%s" % str(stone_spot))
	var stone_ore0 := _sum_ore(sim, "stone")
	var iron_ore0 := _sum_ore(sim, "iron")
	var placed_count := 0
	var place_note := ""
	if not stone_spot.is_empty():
		var r1: Dictionary = sim.place_blueprint_at_tile(int(stone_spot["cx"]), int(stone_spot["cy"]), "mine")
		place_note += " stone=" + str(r1.get("ok", false)) + ":" + String(r1.get("reason", ""))
		if bool(r1.get("ok", false)):
			placed_count += 1
	var iron_spot := _find_mine_spot(sim, "iron")
	check("放下石料矿场后仍能找到靠近铁矿矿脉的矿场位置", not iron_spot.is_empty(), "iron=%s" % str(iron_spot))
	if not iron_spot.is_empty():
		var r2: Dictionary = sim.place_blueprint_at_tile(int(iron_spot["cx"]), int(iron_spot["cy"]), "mine")
		place_note += " iron=" + str(r2.get("ok", false)) + ":" + String(r2.get("reason", ""))
		if bool(r2.get("ok", false)):
			placed_count += 1
	check("石料矿场与铁矿矿场的蓝图都能放下", placed_count == 2, place_note)
	var flags := {}
	var guard := 0
	while (sim.structure_count("mine") < 2 or sim.stone < Sim.ORE_STONE_TARGET or sim.iron < Sim.ORE_IRON_TARGET) and guard < 2000:
		_advance_observe(sim, 0.2, flags)
		guard += 1
	_observe_progress(sim, flags)
	check("居民会接下矿场蓝图并建成两座矿场", flags.get("mine_claim", false) and flags.get("mine_built_log", false) and flags.get("mine_toast", false)
		and flags.get("mine_site_target", false) and flags.get("mine_site_label", false) and sim.structure_count("mine") >= 2,
		"mines=%d flags=%s" % [sim.structure_count("mine"), str(flags)])
	check("居民会去矿场附近开采石料与铁矿，目标/标签正确", flags.get("mining_state", false) and flags.get("mine_work_target", false)
		and flags.get("mine_work_label", false) and flags.get("mine_trip_log", false), str(flags))
	check("矿场建成后石料 ≥ 8、铁矿 ≥ 4", sim.stone >= Sim.ORE_STONE_TARGET and sim.iron >= Sim.ORE_IRON_TARGET,
		"stone=%d iron=%d" % [sim.stone, sim.iron])
	check("矿石来自矿点消耗", _sum_ore(sim, "stone") < stone_ore0 and _sum_ore(sim, "iron") < iron_ore0,
		"stone=%d→%d iron=%d→%d" % [stone_ore0, _sum_ore(sim, "stone"), iron_ore0, _sum_ore(sim, "iron")])
	var ore_req_ok := false
	for req in sim.get_era_requirements(3):
		if String(req["text"]).find("石料") != -1 and String(req["text"]).find("铁矿") != -1:
			ore_req_ok = bool(req["ok"])
	check("城邦时代条件里的石料/铁矿项达成", ore_req_ok)
	var mine = null
	for st in sim.structures:
		if st.kind == "mine":
			mine = st
			break
	check("矿场写入结构表", mine != null)
	if mine != null:
		var summary: Dictionary = sim.mine_ore_summary(mine)
		check("矿场观察数据包含附近矿点", int(summary["stone_tiles"]) + int(summary["iron_tiles"]) > 0, str(summary))
		var wr: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(mine.hx + 1, mine.hy + 1, 1), "water")
		check("水域会冲毁矿场", int(wr["mines"]) == 1 and sim.structure_count("mine") == 1 and not sim.structure_by_id.has(mine.id), str(wr))
		check("矿场被毁后不会继续提供采矿工作", sim.structure_count("mine") == 1)


func test_tools() -> void:
	print("[god tools]")
	var sim = Sim.new()
	sim.rng.seed = 2002

	# 草地清除浆果丛
	var before: int = sim.total_berries
	var res: Dictionary = sim.paint_terrain_tiles([Vector2i(29, 12)], "grass")
	var t: Dictionary = sim.get_tile_info(29, 12)
	check("草地工具清除浆果丛", int(res["changed"]) == 1 and not bool(t["bush"]) and int(t["berries"]) == 0)
	check("清除浆果丛后浆果计数 -3 且总数一致", sim.total_berries == before - 3 and sim.total_berries == sim.count_berries_now(), "%d vs %d" % [sim.total_berries, sim.count_berries_now()])

	# 蓝图
	var spot := _find_house_spot(sim)
	var houses_before: int = sim.houses.size()
	var sites_before: int = sim.sites.size()
	var ar: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]))
	check("在合法位置放下 3×3 房屋蓝图", bool(ar["ok"]) and sim.houses.size() == houses_before and sim.sites.size() == sites_before + 1)
	var ns = ar.get("site")
	var blueprint_id := -1
	if ns != null:
		blueprint_id = ns.id
		check("蓝图占据 3×3 地块、待认领且需要木材",
			ns.hx == int(spot["hx"]) and ns.hy == int(spot["hy"]) and ns.owner_id == -1 and ns.is_blueprint
			and ns.wood_required == Sim.WOOD_COST and not ns.wood_paid)
		check("蓝图格被工地占用、暂时不能放食物或居民",
			int(sim.get_tile_info(int(spot["hx"]) + 1, int(spot["hy"]) + 1)["site_id"]) == ns.id)
	var water := _find_water(sim)
	var houses_now: int = sim.houses.size()
	var sites_now: int = sim.sites.size()
	var badr: Dictionary = sim.place_blueprint_at_tile(water.x, water.y)
	check("水面上放蓝图被拒绝并给出原因", not bool(badr["ok"]) and String(badr["reason"]) != "" and sim.houses.size() == houses_now and sim.sites.size() == sites_now, str(badr))

	# 食物
	var far: Dictionary = sim.place_food_at_tile(water.x, water.y)
	check("水域里放浆果丛被拒绝", not bool(far["ok"]) and String(far["reason"]) != "", str(far))
	var grass := _find_free_grass(sim, true)
	var far2: Dictionary = sim.place_food_at_tile(grass.x, grass.y)
	var gi: Dictionary = sim.get_tile_info(grass.x, grass.y)
	check("草地或森林里可放 3 颗浆果丛", bool(far2["ok"]) and bool(far2["changed"]) and bool(gi["bush"]) and int(gi["berries"]) == 3, str(gi))
	check("放食物后浆果总数一致", sim.total_berries == sim.count_berries_now())

	# 居民
	var spawn_tile := _find_free_grass(sim)
	var pop_before: int = sim.persons.size()
	var sr: Dictionary = sim.spawn_person_at_tile(spawn_tile.x, spawn_tile.y)
	check("创造一位新居民", bool(sr["ok"]) and sim.persons.size() == pop_before + 1)
	var new_p = sr.get("person")
	check("新居民位于点击的空地", new_p != null and int(floor(new_p.px / Sim.TILE)) == spawn_tile.x and int(floor(new_p.py / Sim.TILE)) == spawn_tile.y)
	# 水域淹死
	var target_tile := Vector2i(int(floor(new_p.px / Sim.TILE)), int(floor(new_p.py / Sim.TILE)))
	var pop_mid: int = sim.persons.size()
	var wr: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(target_tile.x, target_tile.y, 1), "water")
	check("水域笔刷淹死站在上面的居民", int(wr["drowned"]) == 1 and sim.persons.size() == pop_mid - 1 and not sim.person_by_id.has(new_p.id), str(wr))
	check("水淹后目标格变为水域", sim.get_tile_info(target_tile.x, target_tile.y)["terrain"] == "water")
	check("水淹后浆果总数一致", sim.total_berries == sim.count_berries_now())
	check("淹死有危险日志", sim.logs[0]["text"].find("被水冲走") != -1, str(sim.logs[0]))
	# 蓝图被地形工具覆盖时取消
	if blueprint_id != -1:
		var site_before_flood: int = sim.sites.size()
		var fr: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(int(spot["cx"]), int(spot["cy"]), 1), "water")
		check("水域会取消蓝图", int(fr["sites"]) == 1 and sim.sites.size() == site_before_flood - 1 and not sim.site_by_id.has(blueprint_id), str(fr))
		check("蓝图被取消后浆果总数仍一致", sim.total_berries == sim.count_berries_now())


func test_night_house_flood() -> void:
	print("[night flood / ejection]")
	var sim = Sim.new()
	sim.rng.seed = 3003
	advance(sim, 20.0)
	sim.jump_time()
	advance(sim, 15.0)
	var target_house = null
	var owner = null
	for h in sim.houses:
		var o = sim.person_by_id.get(h.owner_id) if h.owner_id != -1 else null
		if o != null and o.inside:
			target_house = h
			owner = o
			break
	check("夜晚有屋主正在屋内睡觉", target_house != null and owner != null)
	check("屋主数量与屋内状态一致", sim.houses.size() == 3 and sim.persons.size() == 3)
	var before_houses: int = sim.houses.size()
	var wr: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(target_house.hx + 1, target_house.hy + 1, 1), "water")
	var alive_owner = sim.person_by_id.get(owner.id)
	check("洪水摧毁睡着屋主的房屋", int(wr["houses"]) == 1 and sim.houses.size() == before_houses - 1 and not sim.house_by_id.has(target_house.id), str(wr))
	check("屋内屋主被移出到空地且存活", alive_owner != null and not alive_owner.inside and alive_owner.home_id == -1 and alive_owner.alive, str(wr))
	check("安全移出不会计入淹死", int(wr["drowned"]) == 0 and int(wr["ejects"]) == 1, str(wr))
	var inside_water: bool = int(floor(alive_owner.px / Sim.TILE)) == target_house.hx + 1 and int(floor(alive_owner.py / Sim.TILE)) == target_house.hy + 1
	check("被移出的屋主落在安全位置（不在被淹的屋内）", not inside_water and sim.can_walk(int(floor(alive_owner.px / Sim.TILE)), int(floor(alive_owner.py / Sim.TILE))))
	check("浆果追踪仍一致", sim.total_berries == sim.count_berries_now())


func test_starvation() -> void:
	print("[starvation / empty world]")
	var sim = Sim.new()
	sim.rng.seed = 4004
	advance(sim, 20.0)
	check("清空食物前三人都已安家", sim.houses.size() == 3)
	var res: Dictionary = sim.paint_terrain_tiles(sim.get_brush_tiles(24, 15, 99), "grass")
	check("清空全图食物后浆果为 0", sim.total_berries == 0 and sim.count_berries_now() == 0 and int(res["changed"]) > 0, str(res))
	check("清空食物不会毁掉草地上的房屋", sim.houses.size() == 3 and int(res["houses"]) == 0 and sim.persons.size() == 3, str(res))
	check("清空地形后森林木材也一并消失", _sum_tree_wood(sim) == 0, "tree_wood=%d" % _sum_tree_wood(sim))
	var max_deaths := 0
	for i in range(30):
		advance(sim, 10.0)
		max_deaths = maxi(max_deaths, 3 - sim.persons.size())
		if sim.persons.is_empty():
			break
	check("无食物时三位居民会陆续饿死", sim.persons.is_empty() and max_deaths == 3, "pop=%d" % sim.persons.size())
	var all_empty := true
	for h in sim.houses:
		if h.owner_id != -1:
			all_empty = false
	check("居民死亡后房屋变为空屋", all_empty and sim.houses.size() == 3)
	check("死亡时产生最后一人提示", not sim.pending_toasts.is_empty(), str(sim.pending_toasts))
	var death_logs := 0
	for entry in sim.logs:
		if String(entry["text"]).find("没能等到食物") != -1:
			death_logs += 1
	check("三位居民的死亡都有日志", death_logs >= 3, "death_logs=%d" % death_logs)
	advance(sim, 40.0)
	check("无人后的世界仍可继续昼夜循环", sim.day >= 3 and sim.persons.is_empty() and sim.total_berries == 0, "day=%d clock=%s" % [sim.day, sim.format_clock()])


func test_claim_and_resume() -> void:
	print("[empty house claim / community blueprint]")
	# --- 有房居民建蓝图 → 空屋 → 无家可归者认领 ---
	var sim = Sim.new()
	sim.rng.seed = 5005
	advance(sim, 20.0)
	check("测试开始时三人都有房", sim.persons.size() == 3 and sim.houses.size() == 3, "pop=%d houses=%d" % [sim.persons.size(), sim.houses.size()])
	var old_ids := _house_ids(sim)
	var spot := _find_house_spot(sim)
	var pr: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]))
	check("放置用于社区建造的蓝图", bool(pr["ok"]))
	var guard := 0
	while sim.houses.size() <= old_ids.size() and guard < 1200:
		advance(sim, 0.1)
		guard += 1
	var community_house = _find_new_house_since(sim, old_ids)
	check("有房居民完成蓝图后得到一座空屋", community_house != null and community_house.owner_id == -1 and sim.houses.size() == 4,
		"houses=%d empty=%s" % [sim.houses.size(), str(community_house)])
	if community_house == null:
		return
	var victim = sim.persons[1]
	var vh = sim.house_by_id.get(victim.home_id)
	check("小丹原本有自己的房屋", victim.name == "小丹" and vh != null and victim.home_id != -1)
	if vh == null:
		return
	sim.paint_terrain_tiles(sim.get_brush_tiles(vh.hx + 1, vh.hy + 1, 1), "water")
	check("房屋被毁后小丹无家可归", victim.home_id == -1 and victim.alive)
	var claimed := false
	for i in range(600):
		advance(sim, 0.1)
		if victim.home_id == community_house.id and community_house.owner_id == victim.id:
			claimed = true
			break
	check("无家可归的小丹会认领空屋", claimed,
		"victim.home=%s empty=%s owner=%s" % [victim.home_id, community_house.id, community_house.owner_id])

	# --- 建造中途饥饿 → 吃饭 → 回来继续建造 ---
	var sim2 = Sim.new()
	sim2.rng.seed = 6006
	var spawn_tile := _find_free_grass(sim2)
	var sr: Dictionary = sim2.spawn_person_at_tile(spawn_tile.x, spawn_tile.y)
	check("创造用于中断测试的居民", bool(sr["ok"]))
	var p = sr.get("person")
	p.hunger = 50.0
	p.energy = 90.0
	p.idle_timer = 0.2
	var pid: int = p.id
	var forced := false
	var saw_build := false
	var saw_build_pause := false
	var pause_progress := -1.0
	var saw_build_resume := false
	var finished := false
	for i in range(1200):
		advance(sim2, 0.1)
		var q = sim2.person_by_id.get(pid)
		if q == null:
			break
		var s2 = sim2.site_by_id.get(q.site_id) if q.site_id != -1 else null
		if not forced and s2 != null and q.state == "build" and s2.progress > 0.05:
			forced = true
			saw_build = true
			q.hunger = 67.4
		if forced and not saw_build_pause and s2 != null and (q.state == "seekFood" or q.state == "eat"):
			saw_build_pause = true
			pause_progress = s2.progress
		if saw_build_pause and not saw_build_resume and s2 != null and q.state == "build" and s2.progress > pause_progress + 0.02:
			saw_build_resume = true
		if saw_build_resume and q.home_id != -1:
			finished = true
			break
	check("测试居民进入了施工状态", saw_build)
	check("施工中途饥饿会暂停工地去吃饭", saw_build_pause, "progress=%s" % pause_progress)
	check("吃完后回到工地继续未完成的进度", saw_build_resume)
	check("新居民最终盖好了自己的房子", finished,
		"state=%s home=%s" % [sim2.person_by_id.get(pid).state if sim2.person_by_id.has(pid) else "missing", sim2.person_by_id.get(pid).home_id if sim2.person_by_id.has(pid) else "?"])


func test_homeless_blueprint_owner() -> void:
	print("[homeless builder owns blueprint]")
	var sim = Sim.new()
	sim.rng.seed = 8080
	advance(sim, 20.0)
	check("测试开始时三人都有房", sim.persons.size() == 3 and sim.houses.size() == 3)
	var victim = sim.persons[0]
	var vh = sim.house_by_id.get(victim.home_id)
	if vh == null:
		check("找到阿赤的房屋", false)
		return
	sim.paint_terrain_tiles(sim.get_brush_tiles(vh.hx + 1, vh.hy + 1, 1), "water")
	check("阿赤失去房屋，变成无家可归", victim.home_id == -1 and victim.alive)
	# 让阿赤立刻做决定，另外两位先闲一会儿，确保是阿赤认领蓝图。
	for q in sim.persons:
		q.state = "idle"
		q.path.clear()
		q.food_target = Vector2i(-1, -1)
		q.idle_timer = 20.0
	victim.idle_timer = 0.05
	victim.hunger = 50.0
	var old_ids := _house_ids(sim)
	var spot := _find_house_spot(sim)
	var pr: Dictionary = sim.place_blueprint_at_tile(int(spot["cx"]), int(spot["cy"]))
	check("为无家可归的阿赤放置蓝图", bool(pr["ok"]))
	var site = pr.get("site")
	if site == null:
		check("蓝图对象存在", false)
		return
	var claimed := false
	for i in range(80):
		advance(sim, 0.1)
		if site.owner_id == victim.id:
			claimed = true
			break
	check("无家可归的阿赤会优先认领蓝图", claimed and site.owner_id == victim.id, "owner=%s victim=%s" % [site.owner_id, victim.id])
	var guard := 0
	while sim.houses.size() <= old_ids.size() and guard < 1200:
		advance(sim, 0.1)
		guard += 1
	var new_house = _find_new_house_since(sim, old_ids)
	check("蓝图完工后成为阿赤自己的家", new_house != null and new_house.owner_id == victim.id and victim.home_id == (new_house.id if new_house != null else -1),
		"house=%s owner=%s home=%s" % [new_house.id if new_house != null else "-", new_house.owner_id if new_house != null else "-", victim.home_id])
	var saw_home_log := false
	for entry in sim.logs:
		if String(entry["text"]).find("阿赤 建好了新家") != -1:
			saw_home_log = true
	check("完工日志显示阿赤建好了自己的新家", saw_home_log)


func test_long_run() -> void:
	print("[15 minute stability]")
	var sim = Sim.new()
	sim.rng.seed = 7007
	var problems: Array[String] = []
	var deaths := 0
	var prev_pop := 3
	var max_houses := 0
	var max_sites := 0
	var night_checks := 0
	var all_inside_nights := 0
	var settled_checks := 0
	var settled_inside := 0

	for c in range(30):
		advance(sim, 30.0)
		var label := "t=%d" % ((c + 1) * 30)
		if sim.total_berries != sim.count_berries_now():
			problems.append(label + " berry mismatch")
		if sim.wood < 0:
			problems.append(label + " negative wood stock")
		for fy in range(Sim.ROWS):
			for fx in range(Sim.COLS):
				var ft = sim.world[fy][fx]
				if ft.wood_left < 0 or ft.wood_left > ft.wood_cap:
					problems.append(label + " tree wood out of range")
				if ft.terrain == "forest" and ft.wood_cap != Sim.WOOD_PER_TREE:
					problems.append(label + " forest without wood capacity")
				if ft.terrain != "forest" and ft.wood_cap != 0:
					problems.append(label + " non-forest with wood capacity")
		if sim.persons.size() < prev_pop:
			deaths += prev_pop - sim.persons.size()
		prev_pop = sim.persons.size()
		if sim.persons.size() > 3:
			problems.append(label + " unexpected new person")
		for p in sim.persons:
			if VALID_STATES.find(p.state) == -1:
				problems.append(label + " invalid state " + p.state)
			if p.held_wood < 0 or p.held_wood > sim.personal_cap():
				problems.append(label + " held wood out of range")
			if not is_finite(p.hunger) or p.hunger < 0.0 or p.hunger > 100.001:
				problems.append(label + " hunger out of range")
			if not is_finite(p.energy) or p.energy < 0.0 or p.energy > 100.001:
				problems.append(label + " energy out of range")
			if p.inside and p.home_id == -1:
				problems.append(label + " inside without home")
			if p.inside and not sim.is_night():
				problems.append(label + " asleep in daytime")
			if p.state == "inside" and not p.inside:
				problems.append(label + " inside state mismatch")
		var occupied: Dictionary = {}
		for h in sim.houses:
			if h.owner_id != -1:
				var ow = sim.person_by_id.get(h.owner_id)
				if ow == null:
					problems.append(label + " house of missing person")
				elif ow.home_id != h.id:
					problems.append(label + " home_id mismatch")
			for yy in range(h.hy, h.hy + 3):
				for xx in range(h.hx, h.hx + 3):
					if xx < 0 or yy < 0 or xx >= Sim.COLS or yy >= Sim.ROWS:
						problems.append(label + " house out of bounds")
					var k := yy * Sim.COLS + xx
					if occupied.has(k):
						problems.append(label + " house overlap")
					occupied[k] = true
		for st in sim.structures:
			for yy in range(st.hy, st.hy + 3):
				for xx in range(st.hx, st.hx + 3):
					if xx < 0 or yy < 0 or xx >= Sim.COLS or yy >= Sim.ROWS:
						problems.append(label + " storehouse out of bounds")
					var k3 := yy * Sim.COLS + xx
					if occupied.has(k3):
						problems.append(label + " storehouse overlap")
					occupied[k3] = true
		for s in sim.sites:
			var ow2 = sim.person_by_id.get(s.owner_id)
			if ow2 == null:
				problems.append(label + " site without owner")
			elif ow2.site_id != s.id:
				problems.append(label + " site id mismatch")
			for yy in range(s.hy, s.hy + 3):
				for xx in range(s.hx, s.hx + 3):
					var k2 := yy * Sim.COLS + xx
					if occupied.has(k2):
						problems.append(label + " site overlap")
					occupied[k2] = true
		max_houses = maxi(max_houses, sim.houses.size())
		max_sites = maxi(max_sites, sim.sites.size())
		if sim.is_night():
			night_checks += 1
			var all_inside: bool = sim.persons.size() > 0
			for p in sim.persons:
				if not p.inside:
					all_inside = false
			if all_inside:
				all_inside_nights += 1
			if sim.tod >= Sim.DAY_LENGTH + 6.0:
				settled_checks += 1
				if all_inside:
					settled_inside += 1

	check("15 分钟（900 模拟秒）内没有死亡", deaths == 0, "deaths=%d pop=%d" % [deaths, sim.persons.size()])
	check("15 分钟后仍为 3 位居民", sim.persons.size() == 3 and sim.houses.size() == 3, "pop=%d houses=%d" % [sim.persons.size(), sim.houses.size()])
	check("15 分钟内未出现非法状态、数值越界、重叠或归属错乱", problems.is_empty(), str(problems.slice(0, 6)))
	check("15 分钟后浆果追踪一致", sim.total_berries == sim.count_berries_now(), "%d vs %d" % [sim.total_berries, sim.count_berries_now()])
	check("入夜至少 6 秒后的所有检查点，全员都已在屋内", settled_checks > 0 and settled_inside == settled_checks, "%d / %d (night checks %d / %d)" % [settled_inside, settled_checks, all_inside_nights, night_checks])
	check("15 分钟里房屋数稳定为 3", max_houses == 3, "max_houses=%d" % max_houses)
	check("15 分钟后 1 座仓库提供 12 存储上限，木材总量没有超出上限",
		sim.storehouse_count() == 1 and sim.wood_capacity() == 12 and sim.total_wood() <= sim.wood_capacity(),
		"storehouses=%d cap=%d total=%d" % [sim.storehouse_count(), sim.wood_capacity(), sim.total_wood()])
	check("15 分钟里知识自动累积，且没有开始研究或推进时代",
		sim.knowledge > 100.0 and sim.researched_techs.is_empty() and sim.era == 1 and sim.current_research == "",
		"k=%s era=%d techs=%d" % [sim.knowledge, sim.era, sim.researched_techs.size()])
	print("  INFO  nights=%d all_inside=%d settled=%d/%d max_sites=%d day=%d clock=%s berries=%d wood=%d/%d storehouses=%d" % [night_checks, all_inside_nights, settled_inside, settled_checks, max_sites, sim.day, sim.format_clock(), sim.total_berries, sim.total_wood(), sim.wood_capacity(), sim.storehouse_count()])
