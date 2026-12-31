extends SceneTree
## P1-Observer 第二轮真视口输入测试：入口 Eco+Pop、H2 生态/种族/职业/家庭模式、
## H3 观察台/因果链/区域面板、A7 调试工具、J1 最小资产、只读/不入档。
##   Godot_v4.7.2-stable_win64_console.exe --path <project> --script res://tests/test_ui_observer2.gd --quit-after 60000

const Sim = preload("res://scripts/sim.gd")

var main = null
var passed := 0
var failed := 0
var fail_names: Array[String] = []

const CANVAS_POS := Vector2(57.0, 157.0)
const TILE := 20.0
const DEEP_MODES := ["eco_stage", "eco_moisture", "eco_soil", "eco_fertility", "eco_carrying", "eco_fish", "eco_sheep", "race", "job", "household"]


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


func _motion(pos: Vector2, mask: int = 0) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_mask = mask
	ev.relative = Vector2.ZERO
	root.push_input(ev, true)
	await process_frame
	await process_frame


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


func _btn(key: String) -> Vector2:
	return (main._btn_rects[key] as Rect2).get_center()


func _pick_mode(id: String) -> void:
	await click(_btn("mode_menu"))
	await click(_btn("modepick_" + id))
	await process_frame


func _run() -> void:
	print("=== 微缩神明 · P1-Observer 第二轮（H2 深化 / H3 / A7 / J1 / 入口 Eco+Pop） ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in range(4):
		await process_frame
	var sim = main.sim
	var obs = main._observer
	var SimScript = load("res://scripts/sim.gd")
	var fresh = SimScript.new()
	check("默认 legacy：Sim.new() 6 系统 / v1 / 无 Eco/Pop", fresh.world_mode == "legacy" and fresh.system_count() == 6
		and not fresh.is_ecology_enabled() and not fresh.is_population_enabled() and int(fresh.to_save_dict().get("version", 0)) == 1,
		"mode=%s sys=%d eco=%s pop=%s ver=%s" % [fresh.world_mode, fresh.system_count(), fresh.is_ecology_enabled(), fresh.is_population_enabled(), fresh.to_save_dict().get("version")])

	# ---------- 入口启用 Eco+Pop ----------
	await click(_btn("world"))
	await process_frame
	main._paused = true
	check("点击入口：大世界 + Eco + Pop + 12 系统 / v4", sim.is_big_world() and sim.is_ecology_enabled() and sim.is_population_enabled()
		and sim.system_count() == 12 and int(sim.to_save_dict().get("version", 0)) == 4,
		"big=%s eco=%s pop=%s sys=%d ver=%s" % [sim.is_big_world(), sim.is_ecology_enabled(), sim.is_population_enabled(), sim.system_count(), sim.to_save_dict().get("version")])
	check("入口世界：500 人 / 6 区 / 三族混合", sim.persons.size() == 500 and sim.regions.size() == 6
		and int(sim.population_overview().get("by_race", {}).get("human", 0)) > 0
		and int(sim.population_overview().get("by_race", {}).get("fairy", 0)) > 0
		and int(sim.population_overview().get("by_race", {}).get("orc", 0)) > 0, str(sim.population_overview().get("by_race")))
	check("大世界默认打开 H3 观察台（人口页）", main._h3_open and main._h3_tab == "overview")
	check("H2 深化模式已注册（共 15 个模式）", obs.mode_defs().size() == 15 and obs.has_mode("eco_stage") and obs.has_mode("race") and obs.has_mode("job") and obs.has_mode("household"),
		"modes=%d" % obs.mode_defs().size())
	check("J1 资产加载：3 族 / 6 群系贴花 / 鱼 / 羊 / 9 职业", main._j1_race_tex.size() == 3 and main._j1_biome_img.size() == 6
		and main._j1_fish_tex != null and main._j1_sheep_tex != null and main._j1_job_tex.size() == 9,
		"race=%d biome=%d fish=%s sheep=%s jobs=%d" % [main._j1_race_tex.size(), main._j1_biome_img.size(), main._j1_fish_tex != null, main._j1_sheep_tex != null, main._j1_job_tex.size()])
	check("J1 缺省资产回退不崩溃（缺失路径返回 null）", main._load_optional_texture("res://assets/j1/__missing__.png") == null)
	await _shot("p1-entry-eco-pop.png")

	# ---------- 只读：UI 读取不改变存档签名 ----------
	var sig0: String = JSON.stringify(sim.to_save_dict())
	# H3 四个页签轮换（只读门面）
	for tid in ["person", "region", "overview", "causes"]:
		await click(_btn("h3tab_" + tid))
		await create_timer(0.55).timeout
		check("H3 页签 %s 刷新（只读数据）" % tid, String(main._panels.data.get("tab", "")) == tid and not main._panels.data.is_empty())
	var sig1: String = JSON.stringify(sim.to_save_dict())
	check("H3 只读：四个页签刷新后存档签名逐字节不变", sig0 == sig1, "sig0=%d sig1=%d" % [sig0.length(), sig1.length()])
	# H2 深层模式轮换（只读门面 + 缓存）
	for mid in DEEP_MODES:
		await _pick_mode(mid)
		check("H2 模式 %s：叠加纹理 + 图例" % mid, obs.mode == mid and obs.get_overlay(sim) != null and obs.legend_entries(sim).size() > 0,
			"mode=%s legend=%d" % [obs.mode, obs.legend_entries(sim).size()])
	var sig2: String = JSON.stringify(sim.to_save_dict())
	check("H2 只读：模式切换/叠加构建后存档签名逐字节不变", sig1 == sig2, "sig1=%d sig2=%d" % [sig1.length(), sig2.length()])
	var js: String = sig2
	check("UI 状态（镜头/模式/H3/A7）不写入存档", js.find("cam_pos") == -1 and js.find("map_mode") == -1 and js.find("h3_tab") == -1 and js.find("observer") == -1 and js.find("a7_open") == -1)
	await _pick_mode("terrain")

	# ---------- H2 数据约束 ----------
	await _pick_mode("eco_stage")
	var stage_arr: Array = main._h2._eco_get(sim, "stage")["data"]
	check("生态阶段：8640 格且值映射 Sim.ECOLOGY_STAGE_ORDER", stage_arr.size() == sim.cols * sim.rows and int(stage_arr[0]) >= 0 and int(stage_arr[0]) < Sim.ECOLOGY_STAGE_ORDER.size(), str(stage_arr.slice(0, 4)))
	var leg_stage: Array = obs.legend_entries(sim)
	check("生态阶段图例 7 条（按 stage_order 顺序）", leg_stage.size() == 7 and String(leg_stage[0]["label"]).find("裸地") == 0, str(leg_stage))
	var ov_tex = obs.get_overlay(sim)
	check("叠加纹理 1px=1tile（144×60）且二次读取命中缓存", ov_tex != null and ov_tex.get_width() == 144 and ov_tex.get_height() == 60 and obs.get_overlay(sim) == ov_tex)
	await _shot("p1-h2-eco-stage.png")
	await _pick_mode("race")
	var race_leg: Array = obs.legend_entries(sim)
	var race_sum := 0
	for e in race_leg:
		if String(e["label"]).find("人类") == 0 or String(e["label"]).find("妖精") == 0 or String(e["label"]).find("兽人") == 0:
			race_sum += int(String(e["label"]).split(" ")[1])
	check("种族模式图例：三族人数合计 500", race_leg.size() == 4 and race_sum == 500, str(race_leg))
	await _shot("p1-h2-race.png")
	await _pick_mode("job")
	var job_leg: Array = obs.legend_entries(sim)
	check("职业模式图例 9 条", job_leg.size() == 9, str(job_leg.size()))
	await _shot("p1-h2-job.png")
	await _pick_mode("household")
	check("家庭（户）模式图例 3 条", obs.legend_entries(sim).size() == 3)
	await _shot("p1-h2-household.png")
	await _pick_mode("eco_fish")
	check("鱼群模式：水域着色 + 图例 3 条", obs.mode == "eco_fish" and obs.legend_entries(sim).size() == 3)
	await _pick_mode("terrain")

	# ---------- H3 观察台（真实选中/页签） ----------
	await click(_btn("region_0"))
	await process_frame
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
	check("找到区域 0 可见居民", target != null)
	if target != null:
		await click(obs.world_to_screen(Vector2(target.px, target.py - 2.0)))
		await create_timer(0.6).timeout
		check("点击居民：H3 自动打开并切到个体页", main._h3_open and main._h3_tab == "person")
		var prof: Dictionary = main._panels.data.get("profile", {})
		check("个体档案来自只读门面（姓名/种族/工作/家庭/生命史）", int(prof.get("id", -1)) == target.id and String(prof.get("race_name", "")) != ""
			and prof.has("work") and prof.has("household") and prof.has("history"), str(prof.keys()))
		check("个体页缓存与 population_person 一致", int(main._panels.data.get("profile", {}).get("id", -1)) == int(sim.population_person(target.id).get("id", -2)))
		await _shot("p1-h3-person.png")
		await click(_btn("h3tab_region"))
		await create_timer(0.6).timeout
		var reg: Dictionary = main._panels.data.get("eco_region", {})
		check("区域页读取生态区域状态（土壤/水分/承载力/鱼/羊）", String(main._panels.data.get("tab", "")) == "region" and reg.has("soil") and reg.has("moisture") and reg.has("carrying_capacity") and reg.has("fish") and reg.has("sheep_total"), str(reg.keys()))
		check("区域页资源账本/季节/库存缓存存在", main._panels.data.has("ledger") and main._panels.data.has("accounts") and main._panels.data.has("season") and main._panels.data.has("stocks"))
		await _shot("p1-h3-region.png")
		await click(_btn("h3tab_overview"))
		await create_timer(0.6).timeout
		var ovp: Dictionary = main._panels.data.get("overview", {})
		check("人口页：总人口 500 / 三族汇总 / 岗位/食物安全", int(ovp.get("population", 0)) == 500 and main._panels.data.get("races", {}).size() == 3
			and ovp.get("by_settlement", {}).has("1"), str(ovp.keys()))
		await _shot("p1-h3-overview.png")
		await click(_btn("h3tab_causes"))
		await create_timer(0.6).timeout
		var evs: Array = main._panels._merged_events()
		check("因果页：只读提示 + 事件流非空（Eco+Pop）", main._panels.data.get("tab", "") == "causes" and evs.size() > 0 and main._panels._cause_notes(main).size() > 0,
			"events=%d" % evs.size())
		await _shot("p1-h3-causes.png")
		# H3 收起/展开
		await click(_btn("h3_close"))
		check("H3 关闭按钮收起观察台", not main._h3_open)
		await _key(KEY_H)
		check("H 键重新打开观察台", main._h3_open)
		await click(_btn("h3_toggle"))
		check("底栏观察台按钮可收起", not main._h3_open)
		await click(_btn("h3_toggle"))
		check("底栏观察台按钮可展开", main._h3_open)

	# 只读：H3 交互后签名仍不变
	var sig3: String = JSON.stringify(sim.to_save_dict())
	check("H3 交互（选中/切页/收起展开）后存档签名不变", sig2 == sig3, "sig2=%d sig3=%d" % [sig2.length(), sig3.length()])

	# ---------- A7 调试 ----------
	await _key(KEY_F9)
	check("F9 打开 A7 调试工具", main._a7_open)
	main._paused = true
	main._panels._chart["pop"].clear()
	main._panels._chart["berries"].clear()
	for i in range(40):
		await process_frame
	await create_timer(1.2).timeout
	check("A7 曲线采样（≥2 个点）", main._panels._chart["pop"].size() >= 2 and main._panels._chart["berries"].size() >= 2, str(main._panels._chart["pop"].size()))
	await _shot("p1-a7-debug.png")
	var t_before: float = sim.sim_time
	await click(_btn("a7_step_1"))
	check("A7 单步 1s：暂停状态推进约 1 秒", sim.sim_time > t_before + 0.85 and absf(sim.sim_time - t_before - 1.0) < 0.05 and main._paused,
		"dt=%.3f paused=%s" % [sim.sim_time - t_before, main._paused])
	var t_after: float = sim.sim_time
	await click(_btn("a7_speed_8"))
	check("A7 8× 加速：继续运行且速度 8×", not main._paused and main._speed == 8, "paused=%s speed=%s" % [main._paused, main._speed])
	await create_timer(0.35).timeout
	await click(_btn("a7_pause"))
	check("A7 暂停按钮生效", main._paused, "paused=%s speed=%s" % [main._paused, main._speed])
	check("A7 加速后模拟时间推进", sim.sim_time > t_after + 0.5, "dt=%.3f" % (sim.sim_time - t_after))
	check("A7 调度系统列表 12 个（含 ecology.core / population.core）", sim.get_systems().size() == 12
		and sim.has_system("ecology.core") and sim.has_system("population.core"))
	var files_before := _list_export_files()
	await click(_btn("a7_export"))
	await process_frame
	var last: Dictionary = main._panels.last_export
	check("A7 状态导出：只读快照 JSON 写入 user:// 且版本 v4", bool(last.get("ok", false)) and int(last.get("version", 0)) == 4 and FileAccess.file_exists(String(last.get("path", ""))), str(last))
	var exp_text := ""
	if bool(last.get("ok", false)):
		exp_text = FileAccess.get_file_as_string(String(last.get("path", "")))
	var exp_file_bytes: int = -1
	if bool(last.get("ok", false)):
		exp_file_bytes = FileAccess.get_file_as_bytes(String(last.get("path", ""))).size()
	check("A7 导出字节数 = 文件 UTF-8 实际字节数（不是 String.length() 字符数）",
		bool(last.get("ok", false)) and exp_file_bytes == int(last.get("bytes", -1)) and exp_file_bytes == exp_text.to_utf8_buffer().size()
		and exp_file_bytes >= exp_text.length(), "reported=%s file=%d chars=%d" % [str(last.get("bytes", -1)), exp_file_bytes, exp_text.length()])
	check("导出快照含 ecology/population 且不含 UI 状态", exp_text.find("\"ecology\"") != -1 and exp_text.find("\"population\"") != -1
		and exp_text.find("cam_pos") == -1 and exp_text.find("h3_tab") == -1 and exp_text.find("a7_open") == -1)
	var files_after := _list_export_files()
	check("导出产生 1 个新文件", files_after.size() == files_before.size() + 1, "%d→%d" % [files_before.size(), files_after.size()])
	_cleanup_export_files(files_after)
	await _key(KEY_F9)
	check("F9 关闭 A7", not main._a7_open)

	# ---------- J1 资产/绘制开关 ----------
	# 大世界区域视角、普通地形模式：动物/工坊徽记/种族小人绘制路径启用
	await click(_btn("region_0"))
	await process_frame
	await _motion(CANVAS_POS + Vector2(480.0, 300.0))
	for i in range(4):
		await process_frame
	await _shot("p1-j1-region.png")
	check("J1 大世界区域视角（1×）截图完成", obs.zoom >= 0.99)
	# 切回 legacy：J1 资产不改变 legacy 画面/默认
	await click(_btn("world"))
	await process_frame
	await process_frame
	main._paused = true
	check("切回 legacy：6 系统 / v1 / 无 Eco/Pop / H3 关闭", not sim.is_big_world() and sim.system_count() == 6 and int(sim.to_save_dict().get("version", 0)) == 1
		and not sim.is_ecology_enabled() and not sim.is_population_enabled() and not main._h3_open,
		"sys=%d ver=%s h3=%s" % [sim.system_count(), sim.to_save_dict().get("version"), main._h3_open])
	await _shot("p1-legacy-after.png")

	print("UI_OBSERVER2_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", fail_names)
	quit(1 if failed > 0 else 0)


func _export_dir_abs() -> String:
	return ProjectSettings.globalize_path("user://observer_debug")


func _list_export_files() -> Array:
	var out: Array = []
	var dir := DirAccess.open(_export_dir_abs())
	if dir == null:
		return out
	dir.list_dir_begin()
	var n := dir.get_next()
	while n != "":
		if not dir.current_is_dir() and n.begins_with("state-") and n.ends_with(".json"):
			out.append(n)
		n = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


func _cleanup_export_files(names: Array) -> void:
	for n in names:
		DirAccess.remove_absolute(_export_dir_abs().path_join(String(n)))
