extends SceneTree
## 真实输入测试：通过 root.push_input 发送鼠标 / 键盘事件，驱动完整 Godot 场景。
## 运行（窗口模式）：
##   Godot_v4.7.2-stable_win64_console.exe --path <project> --script res://tests/test_ui.gd

var main = null
var passed := 0
var failed := 0
var fail_names: Array[String] = []

const CANVAS_POS := Vector2(57.0, 157.0)
const TILE := 20.0


func _initialize() -> void:
	_run.call_deferred()


func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		passed += 1
		print("  PASS  ", name)
	else:
		failed += 1
		fail_names.append(name)
		print("  FAIL  ", name, (" | " + extra) if extra != "" else "")


func _mouse(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev, true)
	await process_frame
	await process_frame


func click(pos: Vector2) -> void:
	await _mouse(pos, true)
	await _mouse(pos, false)


func _motion(pos: Vector2, mask: int) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = mask
	root.push_input(ev, true)
	await process_frame
	await process_frame


func drag(from: Vector2, to: Vector2, steps: int = 8) -> void:
	await _motion(from, 0)
	await _mouse(from, true)
	for i in range(1, steps + 1):
		await _motion(from.lerp(to, float(i) / float(steps)), MOUSE_BUTTON_MASK_LEFT)
	await _mouse(to, false)


func _key(keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	root.push_input(ev, true)
	await process_frame
	await process_frame
	var ev2 := InputEventKey.new()
	ev2.keycode = keycode
	ev2.physical_keycode = keycode
	ev2.pressed = false
	root.push_input(ev2, true)
	await process_frame


func _btn(key: String) -> Vector2:
	return (main._btn_rects[key] as Rect2).get_center()


func _canvas_pos(tile: Vector2i) -> Vector2:
	return CANVAS_POS + Vector2((float(tile.x) + 0.5) * TILE, (float(tile.y) + 0.5) * TILE)


func _tile_center_of_person(p) -> Vector2:
	return CANVAS_POS + Vector2(float(int(floor(p.px / TILE)) + 0.5) * TILE, float(int(floor(p.py / TILE)) + 0.5) * TILE)


## 等待悬停文本出现期望片段，避免在慢帧/事件排队时偶发读到旧状态。
func _wait_hover(parts: Array) -> String:
	for i in range(60):
		var t: String = main._hover_text()
		var ok := true
		for part in parts:
			if t.find(String(part)) == -1:
				ok = false
				break
		if ok:
			return t
		await process_frame
	return main._hover_text()


## 重发鼠标移动并等待悬停文本命中期望片段；用于避免窗口焦点/慢帧导致的事件丢失。
func _hover_at(pos: Vector2, parts: Array) -> String:
	var t := ""
	for i in range(24):
		await _motion(pos, 0)
		t = main._hover_text()
		var ok := true
		for part in parts:
			if t.find(String(part)) == -1:
				ok = false
				break
		if ok:
			return t
		await create_timer(0.02).timeout
	return t


func _find_valid_house_spot() -> Dictionary:
	var sim = main.sim
	var best: Dictionary = {}
	var best_score := 99999
	for hy in range(0, 27):
		for hx in range(0, 46):
			var c: Dictionary = sim.can_place_house(hx, hy)
			if bool(c.get("ok", false)):
				var score := absi(hx - 26) + absi(hy - 14)
				if score < best_score:
					best_score = score
					best = {"hx": hx, "hy": hy, "cx": hx + 1, "cy": hy + 1}
	return best


func _find_mine_spot() -> Dictionary:
	var sim = main.sim
	var best: Dictionary = {}
	var best_score := 99999
	for hy in range(0, 27):
		for hx in range(0, 46):
			if not bool(sim.can_place_house(hx, hy, "mine").get("ok", false)):
				continue
			var score := absi(hx - 26) + absi(hy - 14)
			if score < best_score:
				best_score = score
				best = {"hx": hx, "hy": hy, "cx": hx + 1, "cy": hy + 1}
	return best


func _find_free_grass(avoid_reserved: bool = false) -> Vector2i:
	var sim = main.sim
	for y in range(2, 28):
		for x in range(2, 46):
			var info: Dictionary = sim.get_tile_info(x, y)
			if info["terrain"] != "grass" or bool(info["bush"]) or int(info["house_id"]) != 0 or int(info["structure_id"]) != 0 or int(info["site_id"]) != 0:
				continue
			if sim.person_at_tile(x, y) != null:
				continue
			if avoid_reserved and sim.is_porch_or_work(x, y):
				continue
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _find_water_tile() -> Vector2i:
	var sim = main.sim
	for y in range(0, 30):
		for x in range(0, 48):
			if sim.get_tile_info(x, y)["terrain"] == "water":
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _find_isolation_tile() -> Vector2i:
	var sim = main.sim
	for y in range(2, 28):
		for x in range(2, 46):
			var info: Dictionary = sim.get_tile_info(x, y)
			if info["terrain"] != "grass" or int(info["house_id"]) != 0 or int(info["structure_id"]) != 0 or int(info["site_id"]) != 0:
				continue
			var clear := true
			for p in sim.persons:
				var tx := int(floor(p.px / TILE))
				var ty := int(floor(p.py / TILE))
				if absi(tx - x) <= 2 and absi(ty - y) <= 2:
					clear = false
					break
			if clear:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _find_clear_strip() -> Vector2i:
	var sim = main.sim
	for y in range(4, 26):
		for x in range(6, 42):
			var good := true
			for yy in range(y - 2, y + 3):
				for xx in range(x - 4, x + 7):
					var info: Dictionary = sim.get_tile_info(xx, yy)
					if info.is_empty() or info["terrain"] == "water" or info["terrain"] == "mountain" or int(info["house_id"]) != 0 or int(info["structure_id"]) != 0 or int(info["site_id"]) != 0:
						good = false
						break
				if not good:
					break
			if good:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png(ProjectSettings.globalize_path("res://captures/" + name))
		print("  SHOT  ", name)


func _run() -> void:
	print("=== 微缩神明 · Godot UI 测试 ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await process_frame
	await process_frame

	var sim = main.sim
	check("场景加载，初始 3 位居民 / 1 座房子", sim != null and sim.persons.size() == 3 and sim.houses.size() == 1)
	check("初始浆果总数一致", sim.total_berries == sim.count_berries_now())
	check("蓝图工具标签为“蓝图”且统计中包含木材", main.TOOL_LABELS[4] == "蓝图" and sim.compute_stats().has("wood"))
	check("房屋图集（house.aseprite 导出）已载入 7 帧", main._house_frames.size() == 7 and main._house_final_native != null,
		"frames=%d native=%s" % [main._house_frames.size(), main._house_final_native != null])
	check("仓库图集（storehouse.aseprite 导出）已载入 6 帧", main._storehouse_frames.size() == 6 and main._storehouse_final_native != null,
		"frames=%d native=%s" % [main._storehouse_frames.size(), main._storehouse_final_native != null])
	check("知识塔图集（magic_tower.aseprite 导出）已载入 7 帧", main._tower_frames.size() == 7 and main._tower_final_native != null,
		"frames=%d native=%s" % [main._tower_frames.size(), main._tower_final_native != null])
	check("科技图标与时代图像已加载", main._tech_icons.size() == 7 and main._era_images.size() == 3,
		"tech=%d era=%d" % [main._tech_icons.size(), main._era_images.size()])
	check("矿场图集（miningfactory.aseprite 导出）已载入", main._mine_frames.size() == 1 and main._mine_final_native != null,
		"frames=%d native=%s" % [main._mine_frames.size(), main._mine_final_native != null])
	check("第 8 个神之手「山地」已加入工具与快捷键", main.TOOL_LABELS.size() == 8 and sim.TOOL_IDS.size() == 8 and sim.TOOL_IDS[7] == "mountain" and main._btn_rects.has("tool_7"))
	var mtn_count := 0
	var ore_count := 0
	for y in range(sim.ROWS):
		for x in range(sim.COLS):
			var mt = sim.world[y][x]
			if mt.terrain == "mountain":
				mtn_count += 1
				if mt.ore > 0:
					ore_count += 1
	check("初始地图有山地与矿点", mtn_count == 57 and ore_count == 33, "mountain=%d ore=%d" % [mtn_count, ore_count])
	var reqs3_initial: Array = sim.get_era_requirements(3)
	var has_ore_req := false
	for req in reqs3_initial:
		if String(req["text"]).find("石料") != -1 and String(req["text"]).find("铁矿") != -1:
			has_ore_req = true
	check("城邦时代条件包含石料与铁矿", has_ore_req, str(reqs3_initial))
	check("初始为黎明时代、知识从 0 开始累积、知识塔 0", sim.era == 1 and sim.knowledge >= 0.0 and sim.knowledge < 1.0 and sim.tower_count() == 0,
		"era=%d knowledge=%s towers=%d" % [sim.era, sim.knowledge, sim.tower_count()])
	await _shot("ui-initial.png")

	# ---- 1. 暂停按钮 ----
	await click(_btn("speed_0"))
	check("点击暂停按钮后暂停", main._paused == true)
	var t0: float = sim.sim_time
	await create_timer(0.25).timeout
	check("暂停期间模拟时间不再前进", is_equal_approx(sim.sim_time, t0), "t0=%s now=%s" % [t0, sim.sim_time])

	# 悬停森林：显示浆果与木材两种资源
	var forest_tile := Vector2i(-1, -1)
	for y in range(0, 30):
		for x in range(0, 48):
			var fi: Dictionary = sim.get_tile_info(x, y)
			if fi["terrain"] == "forest" and int(fi["wood_left"]) > 0:
				forest_tile = Vector2i(x, y)
				break
		if forest_tile.x >= 0:
			break
	var forest_hover: String = await _hover_at(_canvas_pos(forest_tile), ["森林", "木材"])
	check("悬停森林会同时显示木材数量", forest_hover.find("森林") != -1 and forest_hover.find("木材") != -1, forest_hover)

	# ---- 2. 查看工具：选中居民 / 房屋 / 空地与取消 ----
	var target = null
	for p in sim.persons:
		if p.alive and not p.inside:
			target = p
			break
	await click(CANVAS_POS + Vector2(target.px, target.py - 2.0))
	check("点击居民可以选中", main._selected_type == "person" and main._selected_id == target.id,
		"selected=%s:%s target=%s" % [main._selected_type, main._selected_id, target.id])
	await _shot("ui-selected-person.png")

	var house = sim.houses[0]
	await click(_canvas_pos(Vector2i(house.hx + 1, house.hy + 1)))
	check("点击房屋可以选中房屋", main._selected_type == "house" and main._selected_id == house.id,
		"selected=%s:%s" % [main._selected_type, main._selected_id])

	var iso := _find_isolation_tile()
	await click(_canvas_pos(iso))
	check("点击空白地面取消选中", main._selected_type == "")

	# ---- 3. 神之手：蓝图 ----
	await click(_btn("tool_4"))
	check("蓝图工具按钮生效", main._current_tool == "house")
	check("非地形工具禁用笔刷", main._brush_enabled() == false)
	await click(_btn("bp_storehouse"))
	check("蓝图类型可切换为仓库", main._blueprint_kind == "storehouse", main._blueprint_kind)
	await click(_btn("bp_tower"))
	check("蓝图类型可切换为知识塔", main._blueprint_kind == "tower", main._blueprint_kind)
	await click(_btn("bp_mine"))
	check("蓝图类型可切换为矿场", main._blueprint_kind == "mine", main._blueprint_kind)
	await click(_btn("bp_house"))
	check("蓝图类型可切回房屋", main._blueprint_kind == "house", main._blueprint_kind)
	await _shot("ui-blueprint-types.png")

	var before_houses: int = sim.houses.size()
	var before_sites: int = sim.sites.size()
	var spot := _find_valid_house_spot()
	await click(_canvas_pos(Vector2i(spot["cx"], spot["cy"])))
	check("在合法位置放下蓝图而不是直接生成房屋", sim.houses.size() == before_houses and sim.sites.size() == before_sites + 1,
		"houses=%d sites=%d" % [sim.houses.size(), sim.sites.size()])
	var newest_site = null
	for s in sim.sites:
		if s.owner_id == -1:
			newest_site = s
	check("蓝图位置正确、待认领且需要 4 份木材",
		newest_site != null and newest_site.hx == spot["hx"] and newest_site.hy == spot["hy"]
		and newest_site.is_blueprint and newest_site.wood_required == 4 and not newest_site.wood_paid,
		str(newest_site))
	check("放置蓝图的提示说明需要收集木材", main._toast_tone == "good" and main._toast_text.find("蓝图") != -1 and main._toast_text.find("木材") != -1, main._toast_text)
	var bp_hover: String = await _hover_at(_canvas_pos(Vector2i(spot["cx"], spot["cy"])), ["蓝图", "待认领", "需木材 4"])
	check("悬停蓝图显示待认领与木材需求", bp_hover.find("蓝图") != -1 and bp_hover.find("待认领") != -1 and bp_hover.find("需木材 4") != -1, bp_hover)
	await click(_btn("tool_0"))
	var bp_hover2: String = await _hover_at(_canvas_pos(Vector2i(spot["cx"], spot["cy"])), ["蓝图", "待认领"])
	check("切回查看工具悬停蓝图仍可看到待认领信息", bp_hover2.find("蓝图") != -1 and bp_hover2.find("待认领") != -1, bp_hover2)
	await _shot("ui-blueprint.png")

	var water := _find_water_tile()
	var houses_now: int = sim.houses.size()
	var sites_now: int = sim.sites.size()
	await click(_btn("tool_4"))
	await click(_canvas_pos(water))
	check("在水面放蓝图会被拒绝", sim.houses.size() == houses_now and sim.sites.size() == sites_now and main._toast_tone == "warn", main._toast_text)

	# ---- 4. 神之手：食物 ----
	await click(_btn("tool_5"))
	await click(_canvas_pos(water))
	var winfo: Dictionary = sim.get_tile_info(water.x, water.y)
	check("水域里放浆果丛会被拒绝", winfo["terrain"] == "water" and main._toast_tone == "warn", main._toast_text)

	var grass := _find_free_grass(true)
	await click(_canvas_pos(grass))
	var ginfo: Dictionary = sim.get_tile_info(grass.x, grass.y)
	check("草地上放下浆果丛（3 颗浆果）", bool(ginfo["bush"]) and int(ginfo["berries"]) == 3 and int(ginfo["berry_cap"]) == 3, str(ginfo))

	# ---- 5. 神之手：居民 ----
	await click(_btn("tool_6"))
	var spawn_tile := _find_free_grass(false)
	var pop_before: int = sim.persons.size()
	await click(_canvas_pos(spawn_tile))
	check("创造一位新居民", sim.persons.size() == pop_before + 1, "before=%d after=%d" % [pop_before, sim.persons.size()])
	var spawned = sim.persons[sim.persons.size() - 1]
	check("新居民自动被选中", main._selected_type == "person" and main._selected_id == spawned.id)
	check("新居民出现在点击格", int(floor(spawned.px / TILE)) == spawn_tile.x and int(floor(spawned.py / TILE)) == spawn_tile.y,
		"spawn=%s tile=%s" % [Vector2i(int(floor(spawned.px / TILE)), int(floor(spawned.py / TILE))), spawn_tile])

	# ---- 6. 地形拖拽：森林 5×5 ----
	await click(_btn("tool_2"))
	await click(_btn("brush_5"))
	check("森林工具 + 5×5 笔刷", main._current_tool == "forest" and main._brush_size == 5)
	var strip := _find_clear_strip()
	check("找到用于拖拽的空地", strip.x >= 0)
	await drag(_canvas_pos(strip), _canvas_pos(strip + Vector2i(4, 0)), 10)
	var all_forest := true
	for yy in range(strip.y - 2, strip.y + 3):
		for xx in range(strip.x - 2, strip.x + 3):
			if sim.get_tile_info(xx, yy)["terrain"] != "forest":
				all_forest = false
	check("拖拽起点画出 5×5 森林", all_forest)
	var trail_forest := true
	for yy in range(strip.y - 2, strip.y + 3):
		for xx in range(strip.x + 2, strip.x + 7):
			if sim.get_tile_info(xx, yy)["terrain"] != "forest":
				trail_forest = false
	check("拖拽沿途持续生成森林", trail_forest)
	check("地形改变后浆果计数仍一致", sim.total_berries == sim.count_berries_now(), "%d vs %d" % [sim.total_berries, sim.count_berries_now()])

	# 草地 1×1 还原一格
	await click(_btn("tool_1"))
	await click(_btn("brush_1"))
	await click(_canvas_pos(strip))
	check("草地笔刷可以把森林还原为草地", sim.get_tile_info(strip.x, strip.y)["terrain"] == "grass")

	# ---- 7. 水域：淹死站着的居民 ----
	await click(_btn("tool_6"))
	var drown_tile := _find_free_grass(false)
	await click(_canvas_pos(drown_tile))
	var victim = sim.persons[sim.persons.size() - 1]
	var pop_pre_drown: int = sim.persons.size()
	await click(_btn("tool_3"))
	await click(_btn("brush_1"))
	await click(_tile_center_of_person(victim))
	check("水域笔刷淹死站在上面的居民", sim.persons.size() == pop_pre_drown - 1 and not sim.person_by_id.has(victim.id),
		"victim=%s pop=%d" % [victim.name, sim.persons.size()])
	check("被淹死的居民从选中状态移除", main._selected_type == "", main._selected_type)
	check("淹死提示为红色警告", main._toast_tone == "warn", main._toast_text)

	# ---- 8. 重开按钮（两次确认） ----
	await click(_btn("reset"))
	check("重开第一次点击进入确认状态", Time.get_ticks_msec() < main._reset_armed_until)
	await click(_btn("reset"))
	check("重开第二次点击重置世界",
		sim.day == 1 and sim.persons.size() == 3 and sim.houses.size() >= 1 and main._current_tool == "inspect"
		and main._selected_type == "" and not main._paused,
		"day=%d pop=%d houses=%d tool=%s paused=%s" % [sim.day, sim.persons.size(), sim.houses.size(), main._current_tool, main._paused])
	check("重置回到 09:00 附近", sim.tod >= 9.0 and sim.tod < 11.0, str(sim.tod))

	# ---- 9. 倍速 / 暂停 / 继续 ----
	await click(_btn("speed_4"))
	check("4× 按钮生效", main._speed == 4 and not main._paused)
	var s0: float = sim.sim_time
	await create_timer(0.5).timeout
	var delta4: float = sim.sim_time - s0
	check("4× 下模拟时间约为真实时间 4 倍", delta4 > 1.2 and delta4 < 2.9, str(delta4))
	await click(_btn("speed_0"))
	check("暂停按钮暂停 4× 模拟", main._paused)
	var p0: float = sim.sim_time
	await create_timer(0.25).timeout
	check("暂停后模拟时间冻结", is_equal_approx(sim.sim_time, p0))
	await click(_btn("speed_0"))
	await create_timer(0.2).timeout
	check("再次点击继续，恢复之前的 4×", not main._paused and main._speed == 4 and sim.sim_time > p0)
	await click(_btn("speed_1"))
	check("切回 1×", main._speed == 1 and not main._paused)

	# ---- 10. 拨动昼夜 + 夜间回家睡觉 + 拆毁睡着的房屋 ----
	await click(_btn("speed_0"))
	check("测试夜间前处于暂停", main._paused)
	await click(_btn("skip"))
	check("拨到夜晚：时间跳到 20:00 且仍保持暂停", sim.is_night() and sim.day == 1 and sim.format_clock() == "20:00" and main._paused,
		"night=%s day=%d clock=%s paused=%s" % [sim.is_night(), sim.day, sim.format_clock(), main._paused])
	await click(_btn("skip"))
	check("拨到清晨：进入第 2 天 06:10 且唤醒所有人",
		not sim.is_night() and sim.day == 2 and sim.format_clock() == "06:10",
		"night=%s day=%d clock=%s" % [sim.is_night(), sim.day, sim.format_clock()])
	var all_awake := true
	for p in sim.persons:
		if p.inside:
			all_awake = false
	check("拨到清晨后没有人在屋内", all_awake)

	# 从白天直接拨到夜晚，让所有人回家
	await click(_btn("skip"))
	check("再次拨到夜晚", sim.is_night())
	await click(_btn("speed_4"))
	var waited := 0
	while waited < 70:
		var all_inside: bool = sim.persons.size() > 0
		for p in sim.persons:
			if not p.inside:
				all_inside = false
				break
		if all_inside and sim.is_night():
			break
		await create_timer(0.1).timeout
		waited += 1
	await click(_btn("speed_0"))
	check("4× 夜晚时居民都会回屋睡觉", sim.is_night() and waited < 70, "waited=%d clock=%s" % [waited, sim.format_clock()])
	var all_inside_now: bool = sim.persons.size() > 0
	for p in sim.persons:
		if not p.inside:
			all_inside_now = false
	check("三人都已在自己的屋内", all_inside_now and sim.houses.size() >= 3, "pop=%d houses=%d" % [sim.persons.size(), sim.houses.size()])
	var sleeping_house = null
	for h in sim.houses:
		var o = sim.person_by_id.get(h.owner_id) if h.owner_id != -1 else null
		if o != null and o.inside:
			sleeping_house = h
			break
	if sleeping_house != null:
		await click(_canvas_pos(Vector2i(sleeping_house.hx + 1, sleeping_house.hy + 1)))
		check("可选中正在睡眠的房屋", main._selected_type == "house" and main._selected_id == sleeping_house.id,
			"selected=%s:%s house=%s" % [main._selected_type, main._selected_id, sleeping_house.id])
		await _shot("ui-night-sleeping.png")
		var owner_id: int = sleeping_house.owner_id
		var houses_before: int = sim.houses.size()
		await click(_btn("tool_3"))
		await click(_canvas_pos(Vector2i(sleeping_house.hx + 1, sleeping_house.hy + 1)))
		check("夜间洪水可摧毁房屋", sim.houses.size() == houses_before - 1 and not sim.house_by_id.has(sleeping_house.id),
			"before=%d after=%d" % [houses_before, sim.houses.size()])
		var ejected = sim.person_by_id.get(owner_id)
		check("睡在屋内的屋主被安全转移到空地，没有死亡", ejected != null and not ejected.inside and ejected.home_id == -1,
			"alive=%s inside=%s home=%s" % [ejected != null, ejected.inside if ejected != null else "?", ejected.home_id if ejected != null else "?"])
		await _shot("ui-night-flooded.png")

	# ---- 11. 键盘快捷键 ----
	await _key(KEY_1)
	check("数字键 1 选择查看", main._current_tool == "inspect")
	await _key(KEY_4)
	check("数字键 4 选择水域", main._current_tool == "water")
	await _key(KEY_2)
	check("数字键 2 选择草地", main._current_tool == "grass")
	await _key(KEY_3)
	check("数字键 3 选择森林", main._current_tool == "forest")
	await _key(KEY_5)
	check("数字键 5 选择蓝图", main._current_tool == "house")
	await _key(KEY_6)
	check("数字键 6 选择食物", main._current_tool == "food")
	await _key(KEY_7)
	check("数字键 7 选择居民", main._current_tool == "person")
	await _key(KEY_8)
	check("数字键 8 选择山地", main._current_tool == "mountain")
	await _key(KEY_1)
	# 确保当前不是暂停
	if main._paused:
		await _key(KEY_SPACE)
	var was_paused: bool = main._paused
	await _key(KEY_SPACE)
	check("空格切换暂停", main._paused != was_paused, "before=%s after=%s" % [was_paused, main._paused])
	await _key(KEY_SPACE)
	check("空格再次切换回原状态", main._paused == was_paused)
	if not main._paused:
		await _key(KEY_SPACE)
	var day_before_n: int = sim.day
	await _key(KEY_N)
	check("N 键拨动昼夜", (sim.is_night() and sim.day == day_before_n) or (not sim.is_night() and sim.day == day_before_n + 1),
		"day=%d clock=%s" % [sim.day, sim.format_clock()])
	await _key(KEY_ESCAPE)
	check("Esc 取消选中", main._selected_type == "")
	check("快捷键切换后保持暂停状态", main._paused)

	# ---- 12. 仓库、持有物资与工作目标（真实输入 + 渲染）----
	await click(_btn("reset"))
	await click(_btn("reset"))
	await click(_btn("speed_4"))
	var wh_guard := 0
	while sim.storehouse_count() == 0 and wh_guard < 200:
		await create_timer(0.1).timeout
		wh_guard += 1
	check("4× 推进后居民会自动建起一座仓库", sim.storehouse_count() >= 1 and sim.wood_capacity() >= 12,
		"storehouses=%d cap=%d waited=%d" % [sim.storehouse_count(), sim.wood_capacity(), wh_guard])

	var holder = null
	var holder_guard := 0
	while holder_guard < 30 and not sim.is_night():
		for p in sim.persons:
			if p.alive and not p.inside and p.held_wood > 0:
				holder = p
				break
		if holder != null:
			break
		await create_timer(0.1).timeout
		holder_guard += 1
	await click(_btn("speed_0"))
	check("暂停后仍能看到一位居民随身携带着木材", holder != null and holder.held_wood > 0 and holder.held_wood <= 4,
		"holder=%s held=%s" % [holder.name if holder != null else "null", holder.held_wood if holder != null else "?"])

	if sim.storehouse_count() > 0:
		var wh = null
		for st in sim.structures:
			if st.kind == "storehouse":
				wh = st
				break
		await click(_canvas_pos(Vector2i(wh.hx + 1, wh.hy + 1)))
		check("点击仓库可以选中它", main._selected_type == "structure" and main._selected_id == wh.id,
			"selected=%s:%s" % [main._selected_type, main._selected_id])
		var wh_hover: String = await _hover_at(_canvas_pos(Vector2i(wh.hx + 1, wh.hy + 1)), ["仓库", "存储 +8"])
		check("悬停仓库显示存储上限与木材总量", wh_hover.find("仓库") != -1 and wh_hover.find("存储 +8") != -1, wh_hover)
		check("仓库建成后木材存储上限为 12", sim.wood_capacity() == 12, str(sim.wood_capacity()))
		await _shot("ui-storehouse.png")

	if holder != null:
		await click(CANVAS_POS + Vector2(holder.px, holder.py - 2.0))
		check("可选中携带木材的居民", main._selected_type == "person" and main._selected_id == holder.id,
			"selected=%s:%s target=%s" % [main._selected_type, main._selected_id, holder.id])
		var tgt: String = sim.get_person_work_target(holder)
		check("查看功能能拿到该居民的工作目标", tgt != "", tgt)
		await _shot("ui-person-inventory.png")

	# ---- 13. 科技树弹窗、研究流程、知识塔/仓库蓝图 ----
	sim.knowledge = 26.0
	await click(_btn("tech"))
	check("点击顶栏“时代/科技”入口打开科技树", main._tech_open == true)
	check("科技树初始状态：采集术可研究，木工术等待前置",
		bool(sim.get_tech_status("gathering")["can_start"]) and sim.get_tech_status("carpentry")["state"] == "locked",
		"gather=%s carpentry=%s" % [sim.get_tech_status("gathering")["state"], sim.get_tech_status("carpentry")["state"]])
	check("黎明时代条件清单包含人口、仓库、知识塔等", sim.get_era_requirements(2).size() >= 6, str(sim.get_era_requirements(2).size()))
	await _shot("ui-tech-tree.png")

	await click(main._tech_card_rect(1, 0).get_center())
	check("点击科技卡片开始研究并扣除知识",
		sim.current_research == "gathering" and sim.knowledge < 20.0 and String(sim.get_tech_status("gathering")["state"]) == "researching",
		"research=%s knowledge=%s" % [sim.current_research, sim.knowledge])
	check("研究进行中不能同时开始另一项", sim.get_tech_status("carpentry")["state"] in ["locked", "busy"],
		str(sim.get_tech_status("carpentry")["state"]))
	main._advance_sim_for_capture(16.0)
	check("研究完成后科技生效：采集术使随身 +1、砍树 -25%",
		sim.has_tech("gathering") and sim.personal_cap() == 5 and is_equal_approx(sim.chop_time(), 0.9) and sim.current_research == "",
		"has=%s cap=%d chop=%s" % [sim.has_tech("gathering"), sim.personal_cap(), sim.chop_time()])
	check("研究完成后知识继续自动累积", sim.knowledge > 16.0, str(sim.knowledge))
	await _shot("ui-tech-researched.png")
	await _key(KEY_ESCAPE)
	check("Esc 关闭科技树", main._tech_open == false)
	await _key(KEY_T)
	check("T 键打开科技树", main._tech_open == true)
	await _key(KEY_T)
	check("T 键再次按下关闭科技树", main._tech_open == false)

	# 通过蓝图工具放置知识塔与第二座仓库；三座建筑蓝图都在同一蓝图工具里。
	await _key(KEY_5)
	check("数字键 5 选中蓝图工具", main._current_tool == "house")
	await click(_btn("bp_tower"))
	check("蓝图类型选中知识塔", main._blueprint_kind == "tower")
	var tower_spot := _find_valid_house_spot()
	await click(_canvas_pos(Vector2i(tower_spot["cx"], tower_spot["cy"])))
	var tower_site = null
	for s in sim.sites:
		if s.owner_id == -1 and s.kind == "tower":
			tower_site = s
	check("可以在蓝图里放下知识塔蓝图", tower_site != null and tower_site.is_blueprint and tower_site.wood_required == 4,
		str(tower_site))
	var tower_bp_hover: String = await _hover_at(_canvas_pos(Vector2i(tower_spot["cx"], tower_spot["cy"])), ["知识塔蓝图", "待认领"])
	check("悬停知识塔蓝图显示类型与木材需求", tower_bp_hover.find("知识塔蓝图") != -1 and tower_bp_hover.find("待认领") != -1, tower_bp_hover)
	await _shot("ui-blueprint-tower.png")

	await click(_btn("bp_storehouse"))
	check("蓝图类型选中仓库", main._blueprint_kind == "storehouse")
	var wh_spot := _find_valid_house_spot()
	await click(_canvas_pos(Vector2i(wh_spot["cx"], wh_spot["cy"])))
	var wh_site = null
	for s in sim.sites:
		if s.owner_id == -1 and s.kind == "storehouse":
			wh_site = s
	check("可以在蓝图里放下仓库蓝图", wh_site != null and wh_site.is_blueprint, str(wh_site))

	var tower_guard := 0
	while (sim.tower_count() == 0 or sim.storehouse_count() < 2) and tower_guard < 80:
		main._advance_sim_for_capture(1.0)
		tower_guard += 1
	check("居民会认领并建成知识塔与第二座仓库", sim.tower_count() == 1 and sim.storehouse_count() >= 2,
		"towers=%d storehouses=%d waited=%ds" % [sim.tower_count(), sim.storehouse_count(), tower_guard])
	var tower = null
	for st in sim.structures:
		if st.kind == "tower":
			tower = st
			break
	check("知识塔会提高知识产出", tower != null and sim.knowledge_rate() > 0.15,
		"rate=%s" % sim.knowledge_rate())
	if tower != null:
		await _key(KEY_1)
		check("切回查看工具准备选中知识塔", main._current_tool == "inspect")
		# 知识塔占 3×3；如果某格上正好站着居民，点击会优先选中居民，所以挑一个离居民最远的角落。
		var click_tile := Vector2i(tower.hx, tower.hy)
		var best_dist := -1
		for ty2 in [tower.hy, tower.hy + 1, tower.hy + 2]:
			for tx2 in [tower.hx, tower.hx + 1, tower.hx + 2]:
				var tc := CANVAS_POS + Vector2((float(tx2) + 0.5) * TILE, (float(ty2) + 0.5) * TILE)
				var dist := 99999.0
				for p2 in sim.persons:
					if p2.alive and not p2.inside:
						dist = minf(dist, absf(tc.x - (CANVAS_POS.x + p2.px)) + absf(tc.y - (CANVAS_POS.y + p2.py)))
				if dist > best_dist:
					best_dist = dist
					click_tile = Vector2i(tx2, ty2)
		await click(_canvas_pos(click_tile))
		check("点击知识塔可以选中它", main._selected_type == "structure" and main._selected_id == tower.id,
			"selected=%s:%s" % [main._selected_type, main._selected_id])
		var tower_hover: String = await _hover_at(_canvas_pos(click_tile), ["知识塔", "知识"])
		check("悬停知识塔显示知识产出", tower_hover.find("知识塔") != -1 and tower_hover.find("知识") != -1, tower_hover)
		await _shot("ui-tower.png")

	# 为“进入聚落时代”按钮准备条件：研究完黎明科技，补足 5 位有房居民，第 2 天。
	if not sim.has_tech("carpentry"):
		sim.knowledge = 100.0
		for tid in ["carpentry", "storage"]:
			sim.start_research(tid)
			main._advance_sim_for_capture(30.0)
	sim.knowledge = 120.0
	for k in range(2):
		var spot3 := _find_valid_house_spot()
		if not spot3.is_empty():
			var hs = sim._make_house_record(int(spot3["hx"]), int(spot3["hy"]), -1)
			sim.rebuild_occupancy()
			var ft := _find_free_grass(true)
			if ft.x >= 0:
				var rr: Dictionary = sim.spawn_person_at_tile(ft.x, ft.y)
				if bool(rr.get("ok", false)):
					var np = rr["person"]
					np.home_id = hs.id
					hs.owner_id = np.id
	sim.day = maxi(sim.day, 2)
	sim.rebuild_occupancy()
	check("聚落时代条件满足后可以推进", sim.can_advance_era() and sim.era == 1,
		"pop=%d wh=%d tw=%d day=%d reqs=%s" % [sim.persons.size(), sim.storehouse_count(), sim.tower_count(), sim.day, str(sim.get_era_requirements(2))])
	await click(_btn("tech"))
	check("科技树里“进入聚落时代”按钮可用", main._tech_open and main._tech_hit_test(main._tech_advance_rect(2).get_center()) == "advance",
		str(main._tech_hit_test(main._tech_advance_rect(2).get_center())))
	await _shot("ui-tech-era-ready.png")
	await click(main._tech_advance_rect(2).get_center())
	check("点击“进入聚落时代”后进入聚落时代", sim.era == 2 and sim.can_advance_era() == false,
		"era=%d" % sim.era)
	await _shot("ui-tech-era2.png")
	await _key(KEY_ESCAPE)
	check("关闭科技树后回到聚落时代", not main._tech_open and sim.era == 2)

	# ---- 14. 第 8 神之手「山地」、单独放矿、矿场 ----
	var reqs3_ui: Array = sim.get_era_requirements(3)
	var ore_req_ui := false
	for req in reqs3_ui:
		if String(req["text"]).find("石料") != -1 and String(req["text"]).find("铁矿") != -1:
			ore_req_ui = true
	check("科技树城邦条件显示石料/铁矿需求", ore_req_ui, str(reqs3_ui))

	await click(_btn("tool_7"))
	check("第 8 神之手按钮选中「山地」", main._current_tool == "mountain" and main._mountain_mode == "mountain",
		"tool=%s mode=%s" % [main._current_tool, main._mountain_mode])
	check("山地工具行提供山地/石料/铁矿类型与笔刷按钮",
		main._button_at(_btn("mtn_stone")) == "mtn_stone" and main._button_at(_btn("mbrush_3")) == "mbrush_3"
		and main._button_at(_btn("bp_mine")) != "bp_mine", "mtn=%s brush=%s bp=%s" % [main._button_at(_btn("mtn_stone")), main._button_at(_btn("mbrush_3")), main._button_at(_btn("bp_mine"))])
	await click(_btn("mbrush_1"))
	var mtile := _find_free_grass(true)
	check("找到绘制山地的空白草地", mtile.x >= 0, str(mtile))
	await click(_canvas_pos(mtile))
	var m_info: Dictionary = sim.get_tile_info(mtile.x, mtile.y)
	check("山地之手画出山地，且不会自动带矿", m_info["terrain"] == "mountain" and String(m_info["ore_kind"]) == "" and int(m_info["ore"]) == 0,
		str(m_info))
	await click(_btn("mtn_stone"))
	check("山地工具行可切换到石料", main._mountain_mode == "stone")
	await click(_canvas_pos(mtile))
	var m_info2: Dictionary = sim.get_tile_info(mtile.x, mtile.y)
	check("在已有山地上单独放置石料矿点", String(m_info2["ore_kind"]) == "stone" and int(m_info2["ore"]) == 5 and int(m_info2["ore_cap"]) == 5,
		str(m_info2))
	var mountain_hover: String = await _hover_at(_canvas_pos(mtile), ["山地", "石料", "通行 2×"])
	check("悬停山地显示矿种、储量与通行成本", mountain_hover.find("山地") != -1 and mountain_hover.find("石料") != -1 and mountain_hover.find("通行 2×") != -1, mountain_hover)

	# 在草地上直接放矿会被拒绝；必须先画山地，再单独放矿。
	var gtile := _find_free_grass(true)
	await click(_btn("mtn_iron"))
	check("山地工具行可切换到铁矿", main._mountain_mode == "iron")
	await click(_canvas_pos(gtile))
	var g_info: Dictionary = sim.get_tile_info(gtile.x, gtile.y)
	check("不能直接在草地上放置矿点", g_info["terrain"] == "grass" and String(g_info["ore_kind"]) == "" and main._toast_tone == "warn",
		main._toast_text)
	await click(_btn("mtn_mountain"))
	await click(_canvas_pos(gtile))
	await click(_btn("mtn_iron"))
	await click(_canvas_pos(gtile))
	var g_info2: Dictionary = sim.get_tile_info(gtile.x, gtile.y)
	check("先画山地再单独放铁矿：地形与矿点同时存在", g_info2["terrain"] == "mountain" and String(g_info2["ore_kind"]) == "iron" and int(g_info2["ore"]) == 5,
		str(g_info2))
	await _shot("ui-mountain.png")

	# 蓝图工具里新增第 4 种蓝图：矿场；需建在矿脉 6 格内。
	await click(_btn("tool_4"))
	await click(_btn("bp_mine"))
	check("蓝图类型可选中矿场", main._blueprint_kind == "mine")
	var mine_spot := _find_mine_spot()
	check("找到可建矿场的位置（矿脉 6 格内）", not mine_spot.is_empty(), str(mine_spot))
	await click(_canvas_pos(Vector2i(int(mine_spot["cx"]), int(mine_spot["cy"]))))
	var mine_site = null
	for s in sim.sites:
		if s.kind == "mine" and s.owner_id == -1:
			mine_site = s
	check("放下矿场蓝图（待认领、需 4 木材）", mine_site != null and mine_site.is_blueprint and mine_site.wood_required == 4, str(mine_site))
	var mine_bp_hover: String = await _hover_at(_canvas_pos(Vector2i(int(mine_spot["cx"]), int(mine_spot["cy"]))), ["矿场蓝图", "待认领"])
	check("悬停矿场蓝图显示类型与木材需求", mine_bp_hover.find("矿场蓝图") != -1 and mine_bp_hover.find("待认领") != -1, mine_bp_hover)

	var mine_guard := 0
	while (sim.structure_count("mine") == 0 or (sim.stone == 0 and sim.iron == 0)) and mine_guard < 120:
		main._advance_sim_for_capture(1.0)
		mine_guard += 1
	check("居民会建成矿场并开始采矿", sim.structure_count("mine") >= 1 and (sim.stone > 0 or sim.iron > 0),
		"mines=%d stone=%d iron=%d waited=%ds" % [sim.structure_count("mine"), sim.stone, sim.iron, mine_guard])
	var mine = null
	for st in sim.structures:
		if st.kind == "mine":
			mine = st
			break
	if mine != null:
		await _key(KEY_1)
		var mclick := Vector2i(mine.hx, mine.hy)
		var mbest := -1.0
		for ty2 in [mine.hy, mine.hy + 1, mine.hy + 2]:
			for tx2 in [mine.hx, mine.hx + 1, mine.hx + 2]:
				var mc := CANVAS_POS + Vector2((float(tx2) + 0.5) * TILE, (float(ty2) + 0.5) * TILE)
				var md := 99999.0
				for p3 in sim.persons:
					if p3.alive and not p3.inside:
						md = minf(md, absf(mc.x - (CANVAS_POS.x + p3.px)) + absf(mc.y - (CANVAS_POS.y + p3.py)))
				if md > mbest:
					mbest = md
					mclick = Vector2i(tx2, ty2)
		await click(_canvas_pos(mclick))
		check("点击矿场可以选中它", main._selected_type == "structure" and main._selected_id == mine.id,
			"selected=%s:%s" % [main._selected_type, main._selected_id])
		var mine_hover: String = await _hover_at(_canvas_pos(mclick), ["矿场", "石料", "铁矿"])
		check("悬停矿场显示石料/铁矿库存", mine_hover.find("矿场") != -1 and mine_hover.find("石料") != -1 and mine_hover.find("铁矿") != -1, mine_hover)
		await _shot("ui-mine.png")

	print("UI_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", fail_names)
	quit(1 if failed > 0 else 0)
