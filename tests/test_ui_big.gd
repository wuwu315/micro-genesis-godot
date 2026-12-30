extends SceneTree
## P1-Observer H1/H2 真实输入测试（窗口模式）：
##   Godot_v4.7.2-stable_win64_console.exe --path <project> --script res://tests/test_ui_big.gd --quit-after 20000
## 覆盖：大世界入口（默认 legacy 保持）、6 区/144×60/500 人可见、镜头平移/缩放/区域切换/小地图、
## 悬停/点击映射随镜头正确、地图模式与图例、只读（UI 状态不进存档）、切回 legacy。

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


func _mouse_btn(pos: Vector2, button: int, pressed: bool, mask: int = 0) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = mask
	root.push_input(ev, true)
	await process_frame
	await process_frame


func click(pos: Vector2) -> void:
	await _mouse_btn(pos, MOUSE_BUTTON_LEFT, true)
	await _mouse_btn(pos, MOUSE_BUTTON_LEFT, false)


func _motion(pos: Vector2, mask: int) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = mask
	ev.relative = Vector2.ZERO
	root.push_input(ev, true)
	await process_frame
	await process_frame


func _motion_rel(pos: Vector2, rel: Vector2, mask: int) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = mask
	ev.relative = rel
	root.push_input(ev, true)
	await process_frame
	await process_frame


func right_drag(from: Vector2, to: Vector2, steps: int = 8) -> void:
	await _motion(from, 0)
	await _mouse_btn(from, MOUSE_BUTTON_RIGHT, true, MOUSE_BUTTON_MASK_RIGHT)
	var prev := from
	for i in range(1, steps + 1):
		var cur := from.lerp(to, float(i) / float(steps))
		await _motion_rel(cur, cur - prev, MOUSE_BUTTON_MASK_RIGHT)
		prev = cur
	await _mouse_btn(to, MOUSE_BUTTON_RIGHT, false)


func wheel(pos: Vector2, up: bool) -> void:
	var btn := MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	await _mouse_btn(pos, btn, true)
	await _mouse_btn(pos, btn, false)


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


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png(ProjectSettings.globalize_path("res://captures/" + name))
		print("  SHOT  ", name)


func _tile_screen(tx: int, ty: int) -> Vector2:
	return main._observer.world_to_screen(Vector2((float(tx) + 0.5) * TILE, (float(ty) + 0.5) * TILE))


func _find_empty_grass_in_region(sim, ridx: int) -> Vector2i:
	var r: Dictionary = sim.regions[ridx]
	for y in range(int(r["y0"]) + 2, int(r["y1"]) - 1):
		for x in range(int(r["x0"]) + 36, int(r["x1"]) - 2):
			var info: Dictionary = sim.get_tile_info(x, y)
			if info["terrain"] != "grass" or bool(info["bush"]) or int(info["house_id"]) != 0 or int(info["structure_id"]) != 0 or int(info["site_id"]) != 0:
				continue
			return Vector2i(x, y)
	for y in range(int(r["y0"]) + 1, int(r["y1"])):
		for x in range(int(r["x0"]) + 1, int(r["x1"])):
			var info2: Dictionary = sim.get_tile_info(x, y)
			if info2["terrain"] != "grass" or bool(info2["bush"]) or int(info2["house_id"]) != 0 or int(info2["structure_id"]) != 0 or int(info2["site_id"]) != 0:
				continue
			return Vector2i(x, y)
	return Vector2i(-1, -1)


## 大世界地图模式选择器：点 mode_menu 打开面板，再点 modepick_<id>。
func _pick_mode(id: String) -> void:
	await click((main._btn_rects["mode_menu"] as Rect2).get_center())
	await click((main._btn_rects["modepick_" + id] as Rect2).get_center())
	await process_frame


func _run() -> void:
	print("=== 微缩神明 · P1-Observer H1/H2 大世界 UI 测试 ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await process_frame
	await process_frame
	var sim = main.sim
	var obs = main._observer

	# ---------- A. 默认 legacy 保护 ----------
	var SimScript = load("res://scripts/sim.gd")
	var fresh = SimScript.new()
	check("默认仍是 legacy：Sim.new() 48×30 3 位居民", fresh.world_mode == "legacy" and fresh.cols == 48 and fresh.rows == 30 and fresh.persons.size() == 3,
		"mode=%s %dx%d pop=%d" % [fresh.world_mode, fresh.cols, fresh.rows, fresh.persons.size()])
	check("启动画面是 legacy，大世界镜头未启用", not sim.is_big_world() and not obs.active and sim.regions.is_empty())
	check("大世界入口按钮存在且可点击", main._btn_rects.has("world") and main._button_at((main._btn_rects["world"] as Rect2).get_center()) == "world")
	check("legacy 下地图模式选择器/区域按钮不生效", main._button_at((main._btn_rects["mode_menu"] as Rect2).get_center()) == ""
		and main._button_at((main._btn_rects["region_0"] as Rect2).get_center()) == "",
		"mode=%s region=%s" % [main._button_at((main._btn_rects["mode_menu"] as Rect2).get_center()), main._button_at((main._btn_rects["region_0"] as Rect2).get_center())])
	await _shot("big-legacy-before.png")

	# ---------- B. 真实点击进入大世界 ----------
	await click((main._btn_rects["world"] as Rect2).get_center())
	await process_frame
	await process_frame
	main._paused = true
	check("点击顶栏入口进入大世界", sim.is_big_world() and sim.cols == 144 and sim.rows == 60,
		"mode=%s %dx%d" % [sim.world_mode, sim.cols, sim.rows])
	check("6 区 / 500 位居民 / 500 座房屋", sim.regions.size() == 6 and sim.persons.size() == 500 and sim.houses.size() == 500,
		"regions=%d pop=%d houses=%d" % [sim.regions.size(), sim.persons.size(), sim.houses.size()])
	check("入口启用 Eco+Pop：生态/个体系统开启", sim.is_ecology_enabled() and sim.is_population_enabled(),
		"eco=%s pop=%s" % [sim.is_ecology_enabled(), sim.is_population_enabled()])
	check("入口生成 12 系统 / v4（Eco+Pop）", sim.system_count() == 12 and int(sim.to_save_dict().get("version", 0)) == 4,
		"systems=%d version=%s" % [sim.system_count(), sim.to_save_dict().get("version")])
	check("入口三族混合（human/fairy/orc 各 > 0）", int(sim.population_overview().get("by_race", {}).get("human", 0)) > 0
		and int(sim.population_overview().get("by_race", {}).get("fairy", 0)) > 0
		and int(sim.population_overview().get("by_race", {}).get("orc", 0)) > 0, str(sim.population_overview().get("by_race")))
	check("进入后 H3 观察台默认打开（人口页）", main._h3_open and main._h3_tab == "overview")
	check("大世界镜头启用，整图可见（1/3 缩放，世界 2880×1200）", obs.active and absf(obs.zoom - 1.0 / 3.0) < 0.001 and main._world_px_size() == Vector2(2880.0, 1200.0),
		"zoom=%s world=%s" % [obs.zoom, main._world_px_size()])
	var vis: Rect2 = obs.visible_world_rect(sim)
	check("整图视野覆盖全部 6 区", vis.position.x <= 0.01 and vis.position.y <= 0.01 and vis.end.x >= 2879.9 and vis.end.y >= 1199.9, str(vis))
	await _shot("big-world-overview.png")

	# ---------- C. 区域切换 + 悬停/点击映射 ----------
	await click((main._btn_rects["region_0"] as Rect2).get_center())
	await process_frame
	check("区域按钮切换到 r0（青草原）：1× 且镜头贴齐区域", obs.selected_region == 0 and absf(obs.zoom - 1.0) < 0.001 and obs.cam_pos == Vector2.ZERO,
		"sel=%d zoom=%s cam=%s" % [obs.selected_region, obs.zoom, obs.cam_pos])
	check("区域 0 中心映射到画布中心", obs.world_to_screen(Vector2(480.0, 300.0)) == CANVAS_POS + Vector2(480.0, 300.0))

	var probe_tile := Vector2i(24, 16)
	var probe_pos: Vector2 = _tile_screen(probe_tile.x, probe_tile.y)
	await _motion(probe_pos, 0)
	check("悬停映射随镜头：_hover_tile 正确", main._hover_tile == probe_tile, "hover=%s want=%s" % [main._hover_tile, probe_tile])
	check("悬停文本来自该格数据", main._hover_text() != "", main._hover_text())

	var target = null
	for p in sim.persons:
		if not p.alive or p.inside:
			continue
		if sim.person_region(p) != 0:
			continue
		var sp: Vector2 = obs.world_to_screen(Vector2(p.px, p.py))
		if sp.x < 200.0 or sp.x > 700.0 or sp.y < 260.0 or sp.y > 620.0:
			continue
		target = p
		break
	check("找到区域 0 中可见的居民", target != null)
	if target != null:
		await click(obs.world_to_screen(Vector2(target.px, target.py - 2.0)))
		await process_frame
		check("点击居民：缩放后的点击映射正确选中该个体", main._selected_type == "person" and main._selected_id == target.id,
			"sel=%s:%d want=%d" % [main._selected_type, main._selected_id, target.id])
	await _key(KEY_ESCAPE)
	check("Esc 清除选中", main._selected_type == "")

	# 大世界截图：区域视角
	await _shot("big-world-region.png")

	# ---------- D. 滚轮缩放（锚点保持） ----------
	var anchor: Vector2 = CANVAS_POS + Vector2(480.0, 300.0)
	var before_world: Vector2 = obs.screen_to_world(sim, anchor)
	await wheel(anchor, true)
	check("滚轮上滚放大一档到 1.5×", absf(obs.zoom - 1.5) < 0.001, "zoom=%s" % obs.zoom)
	check("缩放锚点保持（光标下世界坐标不变）", (obs.screen_to_world(sim, anchor) - before_world).length() < 0.01,
		"before=%s after=%s" % [before_world, obs.screen_to_world(sim, anchor)])
	await wheel(anchor, false)
	check("滚轮下滚回到 1.0×", absf(obs.zoom - 1.0) < 0.001, "zoom=%s" % obs.zoom)

	# ---------- E. 右键拖动平移 ----------
	var cam_before: Vector2 = obs.cam_pos
	await right_drag(CANVAS_POS + Vector2(480.0, 300.0), CANVAS_POS + Vector2(360.0, 220.0))
	check("右键拖动平移镜头（拖动手感：向左上拖内容跟手，镜头向右下移）", (obs.cam_pos - (cam_before + Vector2(120.0, 80.0))).length() < 0.01,
		"before=%s after=%s" % [cam_before, obs.cam_pos])
	for i in range(5):
		await right_drag(CANVAS_POS + Vector2(480.0, 300.0), CANVAS_POS + Vector2(80.0, 0.0))
	check("大幅拖动后镜头被世界边界钳制（1× 视口右下角 = 1920,600）", obs.cam_pos == Vector2(1920.0, 600.0), str(obs.cam_pos))

	# ---------- F. 小地图点击跳转 ----------
	await _key(KEY_HOME)
	check("Home 回到整图视角", absf(obs.zoom - 1.0 / 3.0) < 0.001, "zoom=%s" % obs.zoom)
	await click((main._btn_rects["region_0"] as Rect2).get_center())
	var mm_target_world := Vector2(1440.0, 900.0)  # 区域 4（深林）中心
	var mm_pos: Vector2 = obs.minimap_point(sim, mm_target_world)
	await click(mm_pos)
	await process_frame
	check("点击小地图跳转到对应世界位置", (obs.cam_pos - Vector2(960.0, 600.0)).length() < 0.5, "cam=%s" % obs.cam_pos)
	check("小地图跳转同时选中目标所在区域（深林 r4）", obs.selected_region == 4, "sel=%d" % obs.selected_region)
	await _motion(CANVAS_POS + Vector2(480.0, 300.0), 0)
	check("小地图跳转后中心格为区域 4 中心（72,45）", main._hover_tile == Vector2i(72, 45), str(main._hover_tile))

	# ---------- G. 地图模式（只读叠加 + 图例） ----------
	var sd_before: Dictionary = sim.to_save_dict()
	var js_before: String = JSON.stringify(sd_before)
	check("存档不含 UI 镜头/地图模式状态", js_before.find("cam_pos") == -1 and js_before.find("map_mode") == -1 and js_before.find("observer") == -1)

	await _pick_mode("resources")
	check("模式选择器点选「资源」切换地图模式", obs.mode == "resources" and obs.get_overlay(sim) != null)
	check("资源模式图例条目含浆果/木材/矿点", obs.legend_entries(sim).size() >= 3)
	await _shot("big-world-mode-resources.png")

	await _pick_mode("biome")
	check("模式选择器点选「群系」切换地图模式", obs.mode == "biome" and obs.get_overlay(sim) != null)
	check("群系图例 6 条（湖泊/高山/湿地/丘陵/森林/草地）", obs.legend_entries(sim).size() == 6, str(obs.legend_entries(sim).size()))
	await _shot("big-world-mode-biome.png")

	await _pick_mode("population")
	check("模式选择器点选「人口」切换地图模式", obs.mode == "population" and obs.get_overlay(sim) != null)
	check("人口模式图例存在", obs.legend_entries(sim).size() >= 3)
	await _shot("big-world-mode-population.png")

	await _pick_mode("faction")
	check("模式选择器点选「势力」切换地图模式", obs.mode == "faction" and obs.get_overlay(sim) != null)
	check("势力模式默认显示无主 6 区", obs.legend_entries(sim).size() == 1 and String(obs.legend_entries(sim)[0]["label"]).find("无主 6 区") != -1, str(obs.legend_entries(sim)))
	# 只读验证：区域归属变化后，UI 在刷新周期内反映（F1 数据，UI 不写 sim）
	var claim: Dictionary = sim.set_faction_region(1, 2, true)
	await create_timer(0.65).timeout
	check("势力模式读取 F1 区域归属（区域 2 归属初始势力）", bool(claim.get("ok", false)) and sim.region_owner(2) == 1 and obs.get_overlay(sim) != null)
	var fac_entries: Array = obs.legend_entries(sim)
	var saw_owned := false
	for e in fac_entries:
		if String(e["label"]).find("初始势力 1 区") != -1:
			saw_owned = true
	check("势力图例反映归属（初始势力 1 区 / 无主 5 区）", saw_owned and fac_entries.size() == 2, str(fac_entries))
	await _key(KEY_HOME)
	await process_frame
	await process_frame
	check("Home 后势力模式显示整图（6 区配色）", absf(obs.zoom - 1.0 / 3.0) < 0.001 and obs.mode == "faction", "zoom=%s mode=%s" % [obs.zoom, obs.mode])
	await _shot("big-world-mode-faction.png")

	await _pick_mode("terrain")
	check("点击「地形」回到普通视图（无叠加层）", obs.mode == "terrain" and obs.get_overlay(sim) == null and obs.legend_entries(sim).is_empty())

	var sd_after: Dictionary = sim.to_save_dict()
	check("地图模式切换不改变存档内容（除测试自身区域宣称外）", JSON.stringify(sd_after).find("cam_pos") == -1 and JSON.stringify(sd_after).find("map_mode") == -1)

	# ---------- H. 神之手在大世界镜头下的点击映射 ----------
	await click((main._btn_rects["region_0"] as Rect2).get_center())
	await _key(KEY_4)  # 水域工具
	var spot: Vector2i = _find_empty_grass_in_region(sim, 0)
	check("区域 0 找到可改地形的空草地", spot.x >= 0, str(spot))
	if spot.x >= 0:
		var rev_before: int = sim.terrain_rev
		await click(_tile_screen(spot.x, spot.y))
		await process_frame
		var info_after: Dictionary = sim.get_tile_info(spot.x, spot.y)
		check("1× 区域视角下点击工具作用于正确格", info_after["terrain"] == "water" and sim.terrain_rev > rev_before,
			"terrain=%s rev=%d->%d" % [info_after["terrain"], rev_before, sim.terrain_rev])
	await _key(KEY_1)  # 查看工具
	await _key(KEY_ESCAPE)

	# 缩放后点击映射：2× 下点击同一格仍命中
	await click((main._btn_rects["region_0"] as Rect2).get_center())
	await wheel(CANVAS_POS + Vector2(480.0, 300.0), true)
	await wheel(CANVAS_POS + Vector2(480.0, 300.0), true)
	await _key(KEY_4)
	var spot2: Vector2i = _find_empty_grass_in_region(sim, 0)
	if spot2.x >= 0 and obs.zoom >= 1.99:
		var sp2: Vector2 = _tile_screen(spot2.x, spot2.y)
		# 先滚轮/平移让目标进入 2× 视口
		obs.center_on_world(sim, Vector2((float(spot2.x) + 0.5) * TILE, (float(spot2.y) + 0.5) * TILE))
		sp2 = _tile_screen(spot2.x, spot2.y)
		await click(sp2)
		await process_frame
		check("2× 缩放+平移后点击工具仍作用于正确格", sim.get_tile_info(spot2.x, spot2.y)["terrain"] == "water",
			"zoom=%s tile=%s terrain=%s" % [obs.zoom, spot2, sim.get_tile_info(spot2.x, spot2.y)["terrain"]])
	await _key(KEY_1)
	check("大世界工具切换后为查看模式", main._current_tool == "inspect")

	# ---------- I. 键盘：区域切换 / 地图模式循环 / 退出 ----------
	await _key(KEY_F3)
	check("F3 切换到区域 2（雾泽）：镜头跳到 (1920, 0)", obs.selected_region == 2 and absf(obs.zoom - 1.0) < 0.001 and obs.cam_pos == Vector2(1920.0, 0.0),
		"sel=%d cam=%s" % [obs.selected_region, obs.cam_pos])
	await _key(KEY_G)
	check("G 循环切换地图模式（地形→资源）", obs.mode == "resources", obs.mode)
	var mode_total: int = obs.mode_defs().size()
	for i in range(mode_total - 1):
		await _key(KEY_G)
	check("G 循环一周（共 %d 个模式）回到地形" % mode_total, obs.mode == "terrain", obs.mode)
	await _shot("big-world-region2.png")

	# ---------- J. 切回 legacy（不破坏 v1 画面/交互） ----------
	await click((main._btn_rects["world"] as Rect2).get_center())
	await process_frame
	await process_frame
	main._paused = true
	check("再次点击入口切回 legacy 48×30", not sim.is_big_world() and sim.cols == 48 and sim.rows == 30 and sim.persons.size() == 3 and sim.regions.is_empty(),
		"mode=%s %dx%d pop=%d" % [sim.world_mode, sim.cols, sim.rows, sim.persons.size()])
	check("切回后大世界镜头关闭、地图模式/区域按钮失效", not obs.active and main._button_at((main._btn_rects["mode_menu"] as Rect2).get_center()) == "")
	await _motion(CANVAS_POS + Vector2(480.0, 300.0), 0)
	check("legacy 悬停仍是 48×30 坐标", main._hover_tile.x >= 0 and main._hover_tile.x < 48 and main._hover_tile.y >= 0 and main._hover_tile.y < 30,
		str(main._hover_tile))
	# legacy 交互：点第一个居民仍可选中
	var legacy_person = null
	for p in sim.persons:
		if p.alive and not p.inside:
			legacy_person = p
			break
	if legacy_person != null:
		var lsp: Vector2 = CANVAS_POS + Vector2(legacy_person.px, legacy_person.py - 2.0)
		await click(lsp)
		await process_frame
		check("切回 legacy 后点击居民仍可选中", main._selected_type == "person" and main._selected_id == legacy_person.id,
			"sel=%s:%d want=%d" % [main._selected_type, main._selected_id, legacy_person.id])
	await _shot("big-legacy-after.png")

	# ---------- K. 再进入一次大世界：状态不残留 ----------
	await click((main._btn_rects["world"] as Rect2).get_center())
	main._paused = true
	check("再次进入大世界：500 人/6 区且镜头重置为整图", sim.is_big_world() and sim.persons.size() == 500 and obs.active and obs.mode == "terrain" and absf(obs.zoom - 1.0 / 3.0) < 0.001 and obs.selected_region == -1,
		"zoom=%s mode=%s sel=%d" % [obs.zoom, obs.mode, obs.selected_region])
	check("重新进入后区域 2 归属恢复为无主（世界重建）", sim.region_owner(2) == 0)

	print("UI_BIG_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", fail_names)
	quit(1 if failed > 0 else 0)
