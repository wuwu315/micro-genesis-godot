extends SceneTree
## P1-Observer H1/H2 UI 渲染基准（窗口模式；真实绘制 500 人 / 6 区 / 144×60）：
##   Godot_v4.7.2-stable_win64_console.exe --path <project> --script res://tests/bench_ui.gd --quit-after 60000 -- --frames=240 --seed=20261229
## 输出：UI_BENCH <场景> mode=<paused|running> frames=... mean_ms=... p95_ms=... max_ms=... fps=...
## 渲染帧时间（非模拟基准；模拟基准见 tests/bench_world.gd）。关闭 vsync 以测真实耗时。

var main = null
var frames_target := 180
var seed_value := 20261229


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frames="):
			frames_target = maxi(30, int(a.substr(9)))
		elif a.begins_with("--seed="):
			seed_value = int(a.substr(7))
	_run.call_deferred()


func _warmup(n: int = 6) -> void:
	for i in range(n):
		await process_frame


func _measure(label: String, mode_text: String) -> Dictionary:
	var samples: Array[float] = []
	var last: int = Time.get_ticks_usec()
	for i in range(frames_target):
		await process_frame
		var now: int = Time.get_ticks_usec()
		samples.append(float(now - last) / 1000.0)
		last = now
	samples.sort()
	var total := 0.0
	for s in samples:
		total += s
	var mean: float = total / float(samples.size())
	var p95: float = samples[int(floor(float(samples.size() - 1) * 0.95))]
	var mx: float = samples[samples.size() - 1]
	print("UI_BENCH %s mode=%s frames=%d mean_ms=%.2f p95_ms=%.2f max_ms=%.2f fps=%.1f" % [label, mode_text, samples.size(), mean, p95, mx, 1000.0 / maxf(0.001, mean)])
	return {"mean": mean, "p95": p95, "max": mx}


func _run() -> void:
	print("=== 微缩神明 · P1-Observer UI 渲染基准 ===")
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _warmup()
	var sim = main.sim
	print("UI_BENCH env renderer=%s viewport=%s world=%dx%d persons=%d" % [
		RenderingServer.get_video_adapter_name(), str(root.size), sim.cols, sim.rows, sim.persons.size()])
	await _measure("legacy", "paused")
	main._toggle_world_mode()
	await _warmup()
	print("UI_BENCH big_world regions=%d persons=%d houses=%d world=%dx%d" % [sim.regions.size(), sim.persons.size(), sim.houses.size(), sim.cols, sim.rows])
	# 暂停（仅绘制）
	main._paused = true
	await _warmup()
	await _measure("big_overview_1over3", "paused")
	await _measure("big_overview_1over3", "paused_repeat")
	main._paused = false
	await _warmup()
	await _measure("big_overview_1over3", "running_1x")
	# 区域视角 1×（显示一个区域）
	main._observer.center_on_region(sim, 0)
	main._paused = true
	await _warmup()
	await _measure("big_region_1x", "paused")
	# 放大 1.5×
	main._observer.zoom_at(sim, 1, main.CANVAS_RECT.get_center())
	await _warmup()
	await _measure("big_region_1x5", "paused")
	# 地图模式（叠加层）
	main._observer.center_on_region(sim, 0)
	main._observer.set_mode(sim, "resources")
	await _warmup()
	await _measure("big_mode_resources", "paused")
	main._observer.set_mode(sim, "population")
	await _warmup()
	await _measure("big_mode_population", "paused")
	main._observer.set_mode(sim, "biome")
	await _warmup()
	await _measure("big_mode_biome", "paused")
	main._observer.set_mode(sim, "eco_stage")
	main._h2.update_legend(sim, main._observer)
	await _warmup()
	await _measure("big_mode_eco_stage", "paused")
	main._observer.set_mode(sim, "race")
	main._h2.update_legend(sim, main._observer)
	await _warmup()
	await _measure("big_mode_race", "paused")
	main._observer.set_mode(sim, "job")
	main._h2.update_legend(sim, main._observer)
	await _warmup()
	await _measure("big_mode_job", "paused")
	main._observer.set_mode(sim, "terrain")
	# 运行中区域视角
	main._paused = false
	await _warmup()
	await _measure("big_region_1x", "running_1x")
	# 切回 legacy
	main._toggle_world_mode()
	main._paused = true
	await _warmup()
	await _measure("legacy_after", "paused")
	print("UI_BENCH_DONE")
	quit(0)
