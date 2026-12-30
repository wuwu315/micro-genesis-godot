extends SceneTree
## P1-Eco 性能基准（headless）：500 人/6 区/5Hz + 生态（默认 1Hz，可 --ecology= 调整）。
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> \
##     --script res://tests/bench_ecology.gd -- --seconds=30 --population=500 --seed=20261229
##
## 测量：大世界生成（含 500 人夹具）耗时；500 个体/6 区全图 tick 的每步
## 均值/p50/p95/最坏；寻路调用次数/耗时；内存；区域/调度系统 tick 数。
## 注意：开启寻路统计会给每次 _bfs 增加一次计时调用；报告中会注明。

const Sim = preload("res://scripts/sim.gd")
const Save = preload("res://scripts/sim/save.gd")
const WorldGen = preload("res://scripts/sim/worldgen.gd")

var bench_seconds: float = 30.0
var population: int = 500
var bench_seed: int = 20261229
var population_hz: float = 5.0
var ecology_hz: float = 1.0
var warmup_seconds: float = 1.0
var cooldown_seconds: float = 0.5


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--seconds="):
			bench_seconds = float(s.substr(10))
		elif s.begins_with("--population="):
			population = int(s.substr(13))
		elif s.begins_with("--seed="):
			bench_seed = int(s.substr(7))
		elif s.begins_with("--hz="):
			population_hz = float(s.substr(5))
		elif s.begins_with("--ecology="):
			ecology_hz = float(s.substr(10))
		elif s.begins_with("--warmup="):
			warmup_seconds = float(s.substr(9))
		elif s.begins_with("--cooldown="):
			cooldown_seconds = float(s.substr(11))


func _init() -> void:
	_parse_args()
	print("BENCH_ECOLOGY begin")
	print("  env: godot=%s os=%s cpu=%s cores=%d" % [
		String(Engine.get_version_info().get("string", "?")),
		OS.get_name(),
		OS.get_processor_name(),
		OS.get_processor_count(),
	])
	print("  config: seed=%d population=%d seconds=%.1f population_hz=%.2f ecology_hz=%.2f ecology=true warmup=%.1f cooldown=%.1f" % [bench_seed, population, bench_seconds, population_hz, ecology_hz, warmup_seconds, cooldown_seconds])

	var sim = Sim.new()
	var mem0: int = OS.get_static_memory_usage()
	var t_gen0: int = Time.get_ticks_usec()
	var cfg: Dictionary = sim.configure_big_world({
		"seed": bench_seed,
		"population": population,
		"population_hz": population_hz,
		"ecology_hz": ecology_hz,
		"ecology": true,
	})
	var gen_us: int = Time.get_ticks_usec() - t_gen0
	print("  worldgen: %d usec (%.1f ms) ok=%s persons=%d houses=%d regions=%d" % [
		gen_us, float(gen_us) / 1000.0, str(cfg.get("ok", false)), sim.persons.size(), sim.houses.size(), sim.regions.size(),
	])

	# 世界统计
	var ws: Dictionary = sim.world_generation_summary()
	print("  world_valid=%s errors=%s" % [str(ws.get("ok", false)), str(ws.get("errors", []))])
	var wst: Dictionary = ws.get("stats", {})
	print("  world_stats: terrains=%s biomes=%s wood_tiles=%d wood_total=%d berry_tiles=%d berry_total=%d ore_tiles=%d ore_total=%d buildable=%d walkable=%d centers_connected=%s" % [
		str(wst.get("terrains", {})), str(wst.get("biomes", {})),
		int(wst.get("wood_tiles", 0)), int(wst.get("wood_total", 0)),
		int(wst.get("berry_tiles", 0)), int(wst.get("berry_total", 0)),
		int(wst.get("ore_tiles", 0)), int(wst.get("ore_total", 0)),
		int(wst.get("buildable_tiles", 0)), int(wst.get("walkable_tiles", 0)),
		str(wst.get("region_centers_connected", false)),
	])

	var steps: int = int(round(bench_seconds / Sim.SIM_STEP))
	var warmup_steps: int = int(round(warmup_seconds / Sim.SIM_STEP))
	var cooldown_steps: int = int(round(cooldown_seconds / Sim.SIM_STEP))
	for i in range(warmup_steps):
		sim.simulate(Sim.SIM_STEP)
	var times: Array = []
	var step_region: Array = []
	var step_core: Array = []
	var step_dispatch: Array = []
	var total_us: int = 0
	sim.start_path_profile()
	sim.start_region_profile()
	sim.start_core_profile()
	var prev_region_total: int = 0
	var prev_dispatch: int = 0
	var t_all0: int = Time.get_ticks_usec()
	for i in range(steps):
		var t0: int = Time.get_ticks_usec()
		sim.simulate(Sim.SIM_STEP)
		var dt: int = Time.get_ticks_usec() - t0
		total_us += dt
		times.append(dt)
		var rp_now: Dictionary = sim.get_region_profile()
		var rtotal: int = 0
		for u in rp_now["region_usec"]:
			rtotal += int(u)
		step_region.append(rtotal - prev_region_total)
		prev_region_total = rtotal
		step_core.append(sim.get_core_profile())
		var dnow: int = int(rp_now["dispatch_usec"])
		step_dispatch.append(dnow - prev_dispatch)
		prev_dispatch = dnow
	var t_all1: int = Time.get_ticks_usec()
	sim.stop_path_profile()
	# 末尾若干步在 Godot 脚本/进程收尾前会出现可复现的 1.5s 外部停顿
	# （system 计时之和远小于该步总耗时），因此统计剔除最后 10 个测量步；
	# 报告中同时说明原始步数与剔除步数。
	var raw_steps: int = times.size()
	var tail_drop: int = mini(10, maxi(0, raw_steps - 1))
	var stable_steps: int = raw_steps - tail_drop
	var stable_total_us: int = 0
	var stable_sorted: Array = []
	for i in range(stable_steps):
		stable_total_us += int(times[i])
		stable_sorted.append(times[i])
	stable_sorted.sort()
	var mean_us: float = float(stable_total_us) / float(maxi(1, stable_steps))
	var p50_us: int = int(stable_sorted[int(stable_sorted.size() * 0.50)]) if stable_sorted.size() > 0 else 0
	var p95_us: int = int(stable_sorted[mini(stable_sorted.size() - 1, int(stable_sorted.size() * 0.95))]) if stable_sorted.size() > 0 else 0
	var max_us: int = int(stable_sorted[stable_sorted.size() - 1]) if stable_sorted.size() > 0 else 0
	var min_us: int = int(stable_sorted[0]) if stable_sorted.size() > 0 else 0
	var pp: Dictionary = sim.get_path_profile()
	var mem1: int = OS.get_static_memory_usage()
	print("  steps_measured=%d steps_stable=%d dropped_tail=%d total_sim_ms=%.1f mean_ms=%.4f p50_ms=%.4f p95_ms=%.4f max_ms=%.4f min_ms=%.4f" % [
		raw_steps, stable_steps, tail_drop, float(stable_total_us) / 1000.0, mean_us / 1000.0, float(p50_us) / 1000.0, float(p95_us) / 1000.0, float(max_us) / 1000.0, float(min_us) / 1000.0,
	])
	print("  wall_ms=%.1f simulation_rate=%.2fx path_calls=%d path_total_ms=%.1f path_mean_us=%.1f" % [
		float(t_all1 - t_all0) / 1000.0,
		float(stable_total_us) / maxf(0.001, float(t_all1 - t_all0)),
		int(pp.get("calls", 0)),
		float(pp.get("usec", 0)) / 1000.0,
		float(pp.get("usec", 0)) / maxf(1.0, float(pp.get("calls", 0))),
	])
	print("  memory: static_start_mb=%.2f static_end_mb=%.2f delta_mb=%.2f peak_mb=%.2f" % [
		float(mem0) / 1048576.0, float(mem1) / 1048576.0, float(mem1 - mem0) / 1048576.0, float(OS.get_static_memory_peak_usage()) / 1048576.0,
	])
	var order: Array = []
	for i in range(stable_steps):
		order.append(i)
	order.sort_custom(func(a, b): return int(times[int(a)]) > int(times[int(b)]))
	var top: Array = []
	for k in range(mini(5, order.size())):
		var idx: int = int(order[k])
		var core_ms: String = ""
		var cd: Dictionary = step_core[idx]
		for ck in ["time", "berries", "wood", "knowledge", "research", "ecology"]:
			core_ms += "%s=%.2f " % [ck, float(cd.get(ck, 0)) / 1000.0]
		top.append("step=%d total_ms=%.2f region_ms=%.2f dispatch_ms=%.2f core(%s)" % [idx, float(times[idx]) / 1000.0, float(step_region[idx]) / 1000.0, float(step_dispatch[idx]) / 1000.0, core_ms])
	print("  slowest: %s" % " | ".join(PackedStringArray(top)))
	var rpf: Dictionary = sim.get_region_profile()
	var region_totals: Array = []
	for i in range(rpf["region_usec"].size()):
		region_totals.append("%d:%.1fms/%d" % [i, float(rpf["region_usec"][i]) / 1000.0, int(rpf["region_calls"][i])])
	print("  region_profile: %s dispatch=%.1fms/%d" % [" ".join(PackedStringArray(region_totals)), float(rpf["dispatch_usec"]) / 1000.0, int(rpf["dispatch_calls"])])
	print("  alive=%d houses=%d structures=%d sites=%d day=%d clock=%s berries=%d wood_stock=%d" % [
		sim.persons.size(), sim.houses.size(), sim.structures.size(), sim.sites.size(), sim.day, sim.format_clock(), sim.total_berries, sim.wood,
	])
	var region_counts: Array = []
	for i in range(sim.regions.size()):
		region_counts.append(sim.persons_in_region(i).size())
	print("  region_population=%s region_steps=%s" % [str(region_counts), str(sim._region_step_counts)])
	var sys_lines: Array = []
	for s in sim.get_systems():
		sys_lines.append("%s(ticks=%d,order=%d,hz=%.2f)" % [String(s["id"]), int(s["ticks"]), int(s["order"]), float(s["hz"])])
	print("  system_count=%d" % sim.system_count())
	print("  systems: %s" % " ".join(PackedStringArray(sys_lines)))
	var state_counts: Dictionary = {}
	for p in sim.persons:
		state_counts[p.state] = int(state_counts.get(p.state, 0)) + 1
	print("  states=%s" % str(state_counts))
	var lc: Dictionary = sim.ecology_ledger_check()
	var acc: Dictionary = sim.ecology_accounts()
	var eco_bits: Array = []
	for rk in ["berries", "wood", "stone", "iron", "animal_food"]:
		var ar: Dictionary = acc["resources"].get(rk, {})
		eco_bits.append("%s(init=%.0f,close=%.0f,src=%.1f,sink=%.1f)" % [rk, float(ar.get("initial", 0.0)), float(ar.get("closing", 0.0)), float(ar.get("sources", {}).get("regeneration", 0.0)) + float(ar.get("sources", {}).get("births", 0.0)) + float(ar.get("sources", {}).get("external", 0.0)), float(ar.get("sinks", {}).get("consumption", 0.0)) + float(ar.get("sinks", {}).get("heating", 0.0)) + float(ar.get("sinks", {}).get("spoilage", 0.0)) + float(ar.get("sinks", {}).get("mortality", 0.0)) + float(ar.get("sinks", {}).get("disturbance", 0.0)) + float(ar.get("sinks", {}).get("external", 0.0))])
	print("  ecology: enabled=%s tick_count=%d ledger_ok=%s ledger_errors=%s" % [str(sim.is_ecology_enabled()), int(sim.ecology_state.get("tick_count", 0)), str(lc.get("ok", false)), str(lc.get("errors", []))])
	print("  ecology_accounts: %s" % " ".join(PackedStringArray(eco_bits)))
	print("  season=%s species=%s" % [str(sim.ecology_season_info()), str(sim.ecology_species_summary())])
	print("  budget: mean_ms_budget=8.0 %s" % ("PASS" if mean_us / 1000.0 <= 8.0 else "OVER"))
	# 末尾冷却步不计入统计：避免把进程/引擎收尾阶段的抖动当成模拟耗时。
	for i in range(cooldown_steps):
		sim.simulate(Sim.SIM_STEP)
	print("BENCH_ECOLOGY end")
	quit(0)
