extends SceneTree
## P1-Pop 性能基准（headless）：500 人/6 区/5Hz + Pop 1Hz + Eco 1Hz（可调 --polities/--hz）。
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> \
##     --script res://tests/bench_population.gd -- --seconds=60 --population=500 --seed=20261229
##
## 记录：mean/p50/p95/max、系统 ticks、人口/出生/死亡/婚姻/户/岗位/生产/Eco 账本/内存；
## 预算 mean <= 8ms（与 docs/11 一致）；末尾 10 步剔除（Godot 收尾抖动，与 bench_ecology 同法）。

const Sim = preload("res://scripts/sim.gd")

var bench_seconds: float = 60.0
var population: int = 500
var bench_seed: int = 20261229
var population_hz: float = 5.0
var polities: int = 1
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
		elif s.begins_with("--polities="):
			polities = int(s.substr(11))
		elif s.begins_with("--warmup="):
			warmup_seconds = float(s.substr(9))
		elif s.begins_with("--cooldown="):
			cooldown_seconds = float(s.substr(11))


func _init() -> void:
	_parse_args()
	print("BENCH_POPULATION begin")
	print("  env: godot=%s os=%s cpu=%s cores=%d" % [
		String(Engine.get_version_info().get("string", "?")), OS.get_name(),
		OS.get_processor_name(), OS.get_processor_count(),
	])
	print("  config: seed=%d population=%d seconds=%.1f population_hz=%.2f polities=%d ecology=true population_systems=true warmup=%.1f cooldown=%.1f" % [bench_seed, population, bench_seconds, population_hz, polities, warmup_seconds, cooldown_seconds])
	var sim = Sim.new()
	var mem0: int = OS.get_static_memory_usage()
	var t_gen0: int = Time.get_ticks_usec()
	var cfg: Dictionary = sim.configure_big_world({
		"seed": bench_seed, "population": population, "population_hz": population_hz,
		"ecology": true, "population_systems": true, "polities": polities,
		"population_systems_hz": 1.0, "ecology_hz": 1.0,
	})
	var gen_us: int = Time.get_ticks_usec() - t_gen0
	print("  worldgen+attach: %d usec (%.1f ms) ok=%s persons=%d houses=%d regions=%d systems=%d" % [gen_us, float(gen_us) / 1000.0, str(cfg.get("ok", false)), sim.persons.size(), sim.houses.size(), sim.regions.size(), sim.system_count()])
	var steps: int = int(round(bench_seconds / Sim.SIM_STEP))
	var warmup_steps: int = int(round(warmup_seconds / Sim.SIM_STEP))
	var cooldown_steps: int = int(round(cooldown_seconds / Sim.SIM_STEP))
	for i in range(warmup_steps):
		sim.simulate(Sim.SIM_STEP)
	var times: Array = []
	sim.start_path_profile()
	sim.start_core_profile()
	var prev_eco_us: int = 0
	var eco_ticks: int = 0
	var t_all0: int = Time.get_ticks_usec()
	for i in range(steps):
		var t0: int = Time.get_ticks_usec()
		sim.simulate(Sim.SIM_STEP)
		times.append(Time.get_ticks_usec() - t0)
		var cp: Dictionary = sim.get_core_profile()
		var eco_now: int = int(cp.get("ecology", 0))
		var pop_now: int = int(cp.get("population", 0))
		if eco_now > prev_eco_us:
			eco_ticks += 1
		prev_eco_us = eco_now
	var t_all1: int = Time.get_ticks_usec()
	sim.stop_path_profile()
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
	print("  steps_measured=%d steps_stable=%d dropped_tail=%d total_sim_ms=%.1f mean_ms=%.4f p50_ms=%.4f p95_ms=%.4f max_ms=%.4f" % [raw_steps, stable_steps, tail_drop, float(stable_total_us) / 1000.0, mean_us / 1000.0, float(p50_us) / 1000.0, float(p95_us) / 1000.0, float(max_us) / 1000.0])
	print("  wall_ms=%.1f simulation_rate=%.2fx path_calls=%d path_total_ms=%.1f" % [float(t_all1 - t_all0) / 1000.0, float(stable_total_us) / maxf(0.001, float(t_all1 - t_all0)), int(sim.get_path_profile().get("calls", 0)), float(sim.get_path_profile().get("usec", 0)) / 1000.0])
	var mem1: int = OS.get_static_memory_usage()
	print("  memory: static_start_mb=%.2f static_end_mb=%.2f delta_mb=%.2f peak_mb=%.2f" % [float(mem0) / 1048576.0, float(mem1) / 1048576.0, float(mem1 - mem0) / 1048576.0, float(OS.get_static_memory_peak_usage()) / 1048576.0])
	var cp2: Dictionary = sim.get_core_profile()
	print("  core_profile_ms: %s" % str(cp2))
	var ov: Dictionary = sim.population_overview()
	print("  population: alive=%d capacity=%d households=%d homeless=%d births=%d deaths=%d marriages=%d adults=%d elders=%d children=%d avg_health=%.2f avg_hunger=%.2f avg_temp=%.2f" % [
		int(ov.get("population", 0)), int(ov.get("capacity", 0)), int(ov.get("households", 0)), int(ov.get("homeless", 0)),
		int(ov.get("births", 0)), int(ov.get("deaths", 0)), int(ov.get("marriages", 0)),
		int(ov.get("by_stage", {}).get("adult", 0)), int(ov.get("by_stage", {}).get("elder", 0)), int(ov.get("by_stage", {}).get("child", 0)),
		float(ov.get("avg_health", 0.0)), float(ov.get("avg_hunger", 0.0)), float(ov.get("avg_body_temp", 0.0)),
	])
	print("  life: adult_transitions=%d elder_transitions=%d orphan_guardianships=%d migrations=%d deceased=%d" % [int(ov.get("adult_transitions", 0)), int(ov.get("elder_transitions", 0)), int(ov.get("orphan_guardianships", 0)), int(ov.get("migrations", 0)), int(ov.get("deceased_count", 0))])
	print("  settlement: by_race=%s by_settlement=%s" % [str(ov.get("by_race", {})), str(ov.get("by_settlement", {}).keys())])
	print("  stats: %s" % str(ov.get("stats", {})))
	print("  counters: %s" % str(ov.get("counters", {})))
	var blocked_counts: Dictionary = {}
	var phase_counts: Dictionary = {}
	for p in sim.persons:
		phase_counts[p.work_phase] = int(phase_counts.get(p.work_phase, 0)) + 1
		if p.work_blocked != "":
			blocked_counts[p.work_blocked] = int(blocked_counts.get(p.work_blocked, 0)) + 1
	print("  work_phases=%s blocked=%s" % [str(phase_counts), str(blocked_counts)])
	var items: Dictionary = sim.population_stock(1).get("items", {})
	print("  stock_default: items=%s raw=%s raw_cap=%d eco_food=%.2f" % [str(items), str(sim.population_stock(1).get("raw", {})), int(sim.population_stock(1).get("raw_wood_cap", 0)), float(sim.population_stock(1).get("animal_food", 0.0))])
	var lc: Dictionary = sim.ecology_ledger_check()
	print("  ecology: tick_count=%d ledger_ok=%s ledger_errors=%s season=%s" % [int(sim.ecology_state.get("tick_count", 0)), str(lc.get("ok", false)), str(lc.get("errors", [])), str(sim.ecology_season_info().get("season_id", "?"))])
	var food_ok: bool = true
	for sid in sim.settlements.keys():
		var fs: Dictionary = sim.population_food_security(int(sid))
		print("  food_security[%d]: supply=%.1f per_capita=%.2f ok=%s" % [int(sid), float(fs.get("supply", 0.0)), float(fs.get("per_capita", 0.0)), str(fs.get("ok", false))])
		if not bool(fs.get("ok", false)):
			food_ok = false
	var sys_lines: Array = []
	for s in sim.get_systems():
		sys_lines.append("%s(hz=%.2f,order=%d,ticks=%d)" % [String(s["id"]), float(s["hz"]), int(s["order"]), int(s["ticks"])])
	print("  system_count=%d systems=%s" % [sim.system_count(), " ".join(PackedStringArray(sys_lines))])
	print("  budget: mean_ms_budget=8.0 %s (mean=%.4f)" % ["PASS" if mean_us / 1000.0 <= 8.0 else "OVER", mean_us / 1000.0])
	for i in range(cooldown_steps):
		sim.simulate(Sim.SIM_STEP)
	print("BENCH_POPULATION end")
	quit(0)
