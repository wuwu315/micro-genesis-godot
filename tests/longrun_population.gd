extends SceneTree
## P1-Pop 2 游戏年长跑（默认 200 日 = 2×100 日年；500 人/6 区/默认 5Hz + Pop 1Hz + Eco 1Hz）。
##   Godot_v4.7.2... --headless --path <project> --script res://tests/longrun_population.gd -- \
##     --days=200 --population=500 --seed=20261229 --hz=5 --polities=1
## 每 25 日检查：出生/死亡/婚姻/家庭/3 日成年/老年/岗位/库存/Eco 账本/归属不变量；
## 长跑耗时可分阶段/夜间；本脚本按真实 1/30 步推进（不聚合、不跳 tick）。

const Sim = preload("res://scripts/sim.gd")
const House = preload("res://scripts/sim/entities.gd").House

var total_days: int = 200
var population: int = 500
var run_seed: int = 20261229
var hz: float = 5.0
var polities: int = 1
var report_every: int = 25

var checks: int = 0
var failures: int = 0
var fail_lines: Array[String] = []


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--days="):
			total_days = int(s.substr(7))
		elif s.begins_with("--population="):
			population = int(s.substr(13))
		elif s.begins_with("--seed="):
			run_seed = int(s.substr(7))
		elif s.begins_with("--hz="):
			hz = float(s.substr(5))
		elif s.begins_with("--polities="):
			polities = int(s.substr(11))
		elif s.begins_with("--report="):
			report_every = maxi(1, int(s.substr(9)))


func check(name: String, cond: bool, extra: String = "") -> void:
	checks += 1
	if not cond:
		failures += 1
		var line: String = "%s%s" % [name, (" | " + extra) if extra != "" else ""]
		fail_lines.append(line)
		print("  FAIL  ", line)


func _init() -> void:
	_parse_args()
	print("LONGRUN_POPULATION begin days=%d population=%d seed=%d hz=%.2f polities=%d report=%d" % [total_days, population, run_seed, hz, polities, report_every])
	var sim = Sim.new()
	var t_gen: int = Time.get_ticks_usec()
	var cfg: Dictionary = sim.configure_big_world({
		"seed": run_seed, "population": population, "population_hz": hz,
		"ecology": true, "population_systems": true, "polities": polities,
		"population_systems_hz": 1.0, "ecology_hz": 1.0,
	})
	print("  attach: ok=%s persons=%d houses=%d systems=%d elapsed_ms=%.1f" % [str(cfg.get("ok", false)), sim.persons.size(), sim.houses.size(), sim.system_count(), float(Time.get_ticks_usec() - t_gen) / 1000.0])
	var start_tod: float = sim.tod
	var total_steps: int = int(round(float(total_days) * 72.0 / Sim.SIM_STEP))
	var next_report_day: int = 1 + report_every
	var next_report_sim: float = float(report_every) * 72.0
	var min_pop: int = sim.persons.size()
	var max_pop: int = sim.persons.size()
	var sum_us: int = 0
	var max_us: int = 0
	var slow_step: int = -1
	var times: Array = []
	var t_all0: int = Time.get_ticks_usec()
	for step in range(total_steps):
		var t0: int = Time.get_ticks_usec()
		sim.simulate(Sim.SIM_STEP)
		var dt: int = Time.get_ticks_usec() - t0
		sum_us += dt
		if dt > max_us:
			max_us = dt
			slow_step = step
		times.append(dt)
		if sim.persons.size() < min_pop:
			min_pop = sim.persons.size()
		if sim.persons.size() > max_pop:
			max_pop = sim.persons.size()
		if step + 1 >= int(round(next_report_sim / Sim.SIM_STEP)) or step == total_steps - 1:
			var ov: Dictionary = sim.population_overview()
			var lc: Dictionary = sim.ecology_ledger_check()
			var fs: Dictionary = sim.population_food_security(1)
			var items: Dictionary = sim.population_stock(1).get("items", {})
			var stage_counts: Array = [0, 0, 0, 0, 0, 0, 0]
			if sim.ecology_state.has("tiles"):
				for sv in sim.ecology_state["tiles"]["stage"]:
					stage_counts[int(sv)] = int(stage_counts[int(sv)]) + 1
			print("  CHECK day=%d sim=%.1fs season=%s pop=%d (min=%d max=%d) births=%d deaths=%d marriages=%d hh=%d homeless=%d stages(child/adult/elder)=%d/%d/%d race=%s" % [
				sim.day, sim.sim_time, String(sim.ecology_season_info().get("season_id", "?")), sim.persons.size(), min_pop, max_pop,
				int(ov.get("births", 0)), int(ov.get("deaths", 0)), int(ov.get("marriages", 0)), int(ov.get("households", 0)), int(ov.get("homeless", 0)),
				int(ov.get("by_stage", {}).get("child", 0)), int(ov.get("by_stage", {}).get("adult", 0)), int(ov.get("by_stage", {}).get("elder", 0)),
				str(ov.get("by_race", {})),
			])
			print("    health/hunger/temp=%.2f/%.2f/%.2f food=%.1f/%.2f(ok=%s) items=%s counters=%s stats_keys=%s" % [
				float(ov.get("avg_health", 0.0)), float(ov.get("avg_hunger", 0.0)), float(ov.get("avg_body_temp", 0.0)),
				float(fs.get("supply", 0.0)), float(fs.get("per_capita", 0.0)), str(fs.get("ok", false)), str(items), str(ov.get("counters", {})), str(ov.get("stats", {}).get("work_batches", 0)),
			])
			print("    life_transitions=%s advisors=%s | eco_ok=%s eco_tick=%d berries_left=%d stages(bare/grass/shrub/forest/wetland/water/alpine)=%s" % [
				str({"adult": int(ov.get("adult_transitions", 0)), "elder": int(ov.get("elder_transitions", 0)), "orphan": int(ov.get("orphan_guardianships", 0))}),
				str({"deceased": int(ov.get("deceased_count", 0))}),
				str(lc.get("ok", false)), int(sim.ecology_state.get("tick_count", 0)), int(sim.total_berries), str(stage_counts),
			])
			var sid_lines: Array = []
			for sid in sim.settlements.keys():
				var sid_i: int = int(sid)
				var s_fs: Dictionary = sim.population_food_security(sid_i)
				var s_st: Dictionary = sim.population_stock(sid_i)
				var s_heat: Dictionary = sim.population_state["heating"].get(str(sid_i), {})
				var comp: Dictionary = s_fs.get("components", {})
				sid_lines.append("sid%d pop=%d/%.0f food=%.0f/%.2f(ok=%s)[tile=%d stock=%d meat=%.1f meals=%d] wood=%d woodcap=%d short=%.1f" % [
					sid_i, sim.settlement_population(sid_i), float(sim.population_overview().get("by_settlement", {}).get(str(sid_i), {}).get("capacity", 0.0)),
					float(s_fs.get("supply", 0.0)), float(s_fs.get("per_capita", 0.0)), str(s_fs.get("ok", false)),
					int(comp.get("berries_on_tiles", 0)), int(comp.get("berries_stocked", 0)), float(comp.get("animal_food", 0.0)), int(comp.get("meals", 0)),
					int(s_st.get("raw", {}).get("wood", 0)), int(s_st.get("raw_wood_cap", 0)), float(s_heat.get("shortfall", 0.0)),
				])
			print("    settlements: %s" % " | ".join(PackedStringArray(sid_lines)))
			var starv: int = 0
			var lowhp: int = 0
			var inside_n: int = 0
			var states: Dictionary = {}
			for p in sim.persons:
				if p.hunger >= 90.0:
					starv += 1
				if p.health < 30.0:
					lowhp += 1
				if p.inside:
					inside_n += 1
				states[p.state] = int(states.get(p.state, 0)) + 1
			print("    at_risk: hunger>=90 %d, health<30 %d, inside %d, states=%s" % [starv, lowhp, inside_n, str(states)])
			var erg: Array = []
			for ri in range(sim.regions.size()):
				var rv: Dictionary = sim.ecology_state["regions"][ri]
				erg.append("r%d[fish=%.0f sheep_w=%.1f sheep_d=%.1f cap=%.1f]" % [ri, float(rv.get("fish", 0.0)), float(rv.get("sheep_wild", 0.0)), float(rv.get("sheep_domestic", 0.0)), float(rv.get("sheep_capacity", 0.0))])
			var sids_desc: Array = []
			for sid in sim.settlements.keys():
				var sn = sim.settlements[sid]
				sids_desc.append("sid%d region=%d pops_in_region=%s" % [int(sid), int(sn.region_id), str(sim._pop_runtime.get("regions_by_sid", {}).get(int(sid), {}).keys())])
			print("    eco_regions: %s" % " | ".join(PackedStringArray(erg)))
			print("    settlement_regions: %s" % " | ".join(PackedStringArray(sids_desc)))
			if starv > 0 or lowhp > 0:
				var shown: int = 0
				for p in sim.persons:
					if p.hunger < 90.0 and p.health >= 30.0:
						continue
					var tile: Vector2i = sim.person_tile(p)
					var fberr: int = -1
					if p.food_target.x >= 0 and p.food_target.y >= 0:
						fberr = int(sim.world[p.food_target.y][p.food_target.x].berries)
					print("      risk id=%d %s/%s %s sid=%d stage=%s job=%s state=%s phase=%s hunger=%.1f hp=%.1f energy=%.1f temp=%.2f home=%d tile=(%d,%d) target=(%d,%d) target_berries=%d path=%d blocked=%s" % [
						int(p.id), p.name, p.race_id, p.sex, int(p.settlement_id), p.life_stage, p.profession, p.state, p.work_phase,
						p.hunger, p.health, p.energy, p.body_temp, p.home_id, tile.x, tile.y, p.food_target.x, p.food_target.y, fberr, p.path.size(), p.work_blocked,
					])
					shown += 1
					if shown >= 8:
						break
			_check_invariants(sim, ov, lc)
			next_report_sim += float(report_every) * 72.0
	var t_all1: int = Time.get_ticks_usec()
	times.sort()
	var mean_us: float = float(sum_us) / float(maxi(1, total_steps))
	var p50_us: int = int(times[int(times.size() * 0.50)]) if times.size() > 0 else 0
	var p95_us: int = int(times[mini(times.size() - 1, int(times.size() * 0.95))]) if times.size() > 0 else 0
	print("  PERF steps=%d sim_s=%.1f wall_s=%.1f mean_ms=%.4f p50_ms=%.4f p95_ms=%.4f max_ms=%.4f slow_step=%d" % [
		total_steps, sim.sim_time, float(t_all1 - t_all0) / 1000000.0, mean_us / 1000.0, float(p50_us) / 1000.0, float(p95_us) / 1000.0, float(max_us) / 1000.0, slow_step,
	])
	var fin: Dictionary = sim.population_overview()
	print("  FINAL day=%d pop=%d min=%d max=%d births=%d deaths=%d households=%d deceased=%d counters=%s" % [sim.day, sim.persons.size(), min_pop, max_pop, int(fin.get("births", 0)), int(fin.get("deaths", 0)), int(fin.get("households", 0)), int(fin.get("deceased_count", 0)), str(fin.get("counters", {}))])
	print("LONGRUN_POPULATION end checks=%d failed=%d elapsed_s=%.1f" % [checks, failures, float(t_all1 - t_all0) / 1000000.0])
	if failures > 0:
		print("FAILED: ", " | ".join(PackedStringArray(fail_lines.slice(0, 20))))
	quit(1 if failures > 0 else 0)


func _check_invariants(sim, ov: Dictionary, lc: Dictionary) -> void:
	check("存活数与 persons 列表一致", int(ov.get("population", -1)) == sim.persons.size() and sim.person_by_id.size() == sim.persons.size())
	check("全部存活且无重复/越界 id", _all_alive_unique(sim))
	check("不超人口上限", sim.persons.size() <= int(ov.get("capacity", 0)))
	check("Eco 账本守恒", bool(lc.get("ok", false)), str(lc.get("errors", [])))
	check("归属/住房/家庭引用一致", _affiliation_ok(sim))
	check("库存/食物非负", _stocks_ok(sim))
	var deaths: int = int(sim.population_state["counters"].get("deaths", 0))
	check("死亡计数=墓碑数", deaths == int(sim.population_state["deceased"].size()))
	check("出生计数≥当前儿童数", int(sim.population_state["counters"].get("births", 0)) >= int(ov.get("by_stage", {}).get("child", 0)))
	check("无跨族配偶/混血（同族婚育）", _no_cross_race(sim))
	check("无跨族收养（guardian 与 child 同族）", _guardians_ok(sim))
	check("无人在 A、家在 B", _home_settlement_ok(sim))
	check("岗位/库存/食物安全可读", sim.population_employment(1).get("jobs", {}).size() == 9 and sim.population_food_security(1).has("ok") and sim.population_stock(1).has("items"))


func _all_alive_unique(sim) -> bool:
	var seen: Dictionary = {}
	for p in sim.persons:
		if not p.alive or seen.has(int(p.id)):
			return false
		seen[int(p.id)] = true
		if p.id < 0 or p.px < 0.0 or p.py < 0.0 or p.px > float(sim.cols * Sim.TILE) or p.py > float(sim.rows * Sim.TILE):
			return false
	return true


func _affiliation_ok(sim) -> bool:
	for p in sim.persons:
		if not sim.settlements.has(int(p.settlement_id)) or not sim.factions.has(int(p.faction_id)):
			return false
		if int(sim.settlements[int(p.settlement_id)].faction_id) != int(p.faction_id):
			return false
		var hh: Dictionary = sim.population_household(int(p.household_id))
		if hh.is_empty() or not (hh.get("member_ids", []) as Array).has(int(p.id)) or int(hh.get("settlement_id", -1)) != int(p.settlement_id):
			return false
		if p.home_id != -1:
			var h: House = sim.house_by_id.get(p.home_id)
			if h == null or h.owner_id == -1 or int(h.settlement_id) != int(p.settlement_id) or int(h.faction_id) != int(p.faction_id) or int(hh.get("house_id", -1)) != int(p.home_id):
				return false
		if p.spouse_id != -1:
			var sp = sim.person_by_id.get(int(p.spouse_id))
			if sp == null or sp.spouse_id != p.id:
				return false
	return true


func _stocks_ok(sim) -> bool:
	for sid in sim.settlements.keys():
		var s = sim.settlements[sid]
		if int(s.wood) < 0 or int(s.stone) < 0 or int(s.iron) < 0:
			return false
		for k in sim.population_stock(int(sid)).get("items", {}).values():
			if int(k) < 0:
				return false
		if sim.population_food_security(int(sid)).get("supply", -1.0) < -0.001:
			return false
	return true


func _no_cross_race(sim) -> bool:
	for p in sim.persons:
		if p.spouse_id != -1:
			var sp = sim.person_by_id.get(int(p.spouse_id))
			if sp == null or sp.race_id != p.race_id:
				return false
		for cid in p.child_ids:
			var ch = sim.person_by_id.get(int(cid))
			if ch != null and ch.race_id != p.race_id:
				return false
	return true


func _guardians_ok(sim) -> bool:
	for p in sim.persons:
		if p.guardian_id != -1:
			var g = sim.person_by_id.get(int(p.guardian_id))
			if g == null or g.race_id != p.race_id:
				return false
	return true


func _home_settlement_ok(sim) -> bool:
	for p in sim.persons:
		if p.home_id == -1:
			continue
		var h = sim.house_by_id.get(p.home_id)
		if h == null or int(h.owner_id) == -1 or int(h.settlement_id) != int(p.settlement_id):
			return false
	return true
