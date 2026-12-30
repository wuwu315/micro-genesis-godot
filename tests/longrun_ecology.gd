extends SceneTree
## P1-Eco 2 游戏年长跑（headless，500 人/6 区/5Hz + 生态低 Hz）。
## 用法：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> \
##     --script res://tests/longrun_ecology.gd -- --population=500 --days=200 --seed=20261229 --hz=5 --ecology=0.25
##
## 说明：72s/日；200 日 = 2 游戏年（14400 游戏秒，结束时 day=201，第 3 年第 1 天春季）。
## 为便于长跑，以 0.2s（5Hz）推进；生态默认 0.25Hz（每 4 游戏秒一 tick，低 Hz、降低长跑成本）。
## 每 25 日（季节边界）输出一次状态，检查账本守恒、非负、NaN/Inf、500 人存活与死锁迹象；
## 退出码 0 = 全部检查通过。

const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")

var population: int = 500
var run_days: int = 200
var run_seed: int = 20261229
var pop_hz: float = 5.0
var eco_hz: float = 0.25
var report_days: int = 25
var hold_storehouse_site: bool = false

var _failed: int = 0
var _checks: int = 0


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if s.begins_with("--population="):
			population = int(s.substr(13))
		elif s.begins_with("--days="):
			run_days = int(s.substr(7))
		elif s.begins_with("--seed="):
			run_seed = int(s.substr(7))
		elif s.begins_with("--hz="):
			pop_hz = float(s.substr(5))
		elif s.begins_with("--ecology="):
			eco_hz = float(s.substr(10))
		elif s.begins_with("--report="):
			report_days = maxi(1, int(s.substr(9)))
		elif s.begins_with("--hold-storehouse="):
			hold_storehouse_site = int(s.substr(18)) != 0


func _check(name: String, cond: bool, extra: String = "") -> void:
	_checks += 1
	if not cond:
		_failed += 1
		print("  FAIL  ", name, (" | " + extra) if extra != "" else "")


func _stage_counts(sim) -> Dictionary:
	var out: Dictionary = {}
	for v in sim.ecology_state["tiles"]["stage"]:
		var sn: String = String(Content.ECOLOGY_STAGE_ORDER[int(v)])
		out[sn] = int(out.get(sn, 0)) + 1
	return out


func _report(sim, label: String, started_ms: int) -> void:
	var ec: Dictionary = sim.ecology_state
	var lc: Dictionary = sim.ecology_ledger_check()
	var alive: int = 0
	for p in sim.persons:
		if p.alive:
			alive += 1
	var regs: Array = []
	var any_bad: bool = false
	for r in range(sim.regions.size()):
		var rs: Dictionary = sim.ecology_region_state(r)
		regs.append("r%d(pop=%d,cap=%.0f,press=%.2f,deg=%.3f,fert=%.2f,fish=%.0f,sheep=%.0f/%.0f,temp=%.1f)" % [r, int(rs["population"]), float(rs["carrying_capacity"]), float(rs["pressure"]), float(rs["degradation"]), float(rs["fertility"]), float(rs["fish"]), float(rs["sheep_wild"]), float(rs["sheep_domestic"]), float(rs["temperature_c"])])
		if float(rs["degradation"]) < 0.0 or float(rs["degradation"]) > 1.0 or is_nan(float(rs["degradation"])) or is_nan(float(rs["carrying_capacity"])):
			any_bad = true
	var acc: Dictionary = sim.ecology_accounts()
	var acc_bits: Array = []
	var nonneg: bool = true
	for k in ["berries", "wood", "stone", "iron", "animal_food"]:
		var a: Dictionary = acc["resources"].get(k, {})
		var init: float = float(a.get("initial", 0.0))
		var closing: float = float(a.get("closing", 0.0))
		var src: float = float(a.get("sources", {}).get("regeneration", 0.0)) + float(a.get("sources", {}).get("births", 0.0)) + float(a.get("sources", {}).get("external", 0.0))
		var sink: float = float(a.get("sinks", {}).get("consumption", 0.0)) + float(a.get("sinks", {}).get("heating", 0.0)) + float(a.get("sinks", {}).get("spoilage", 0.0)) + float(a.get("sinks", {}).get("mortality", 0.0)) + float(a.get("sinks", {}).get("disturbance", 0.0)) + float(a.get("sinks", {}).get("external", 0.0))
		acc_bits.append("%s(%.0f→%.0f,+%.0f/-%.0f)" % [k, init, closing, src, sink])
		if closing < -0.001 or is_nan(closing) or is_inf(closing) or float(a.get("sources", {}).get("regeneration", 0.0)) < 0.0 or float(a.get("flows", {}).get("harvest", 0.0)) < 0.0:
			nonneg = false
	print("LONGRUN %s day=%d year=%d season=%s alive=%d/%d houses=%d structures=%d sites=%d systems=%d ticks=%d elapsed_s=%.1f" % [label, sim.day, sim.ecology_season_info()["year"], String(sim.ecology_season_info()["season_id"]), alive, sim.persons.size(), sim.houses.size(), sim.structures.size(), sim.sites.size(), sim.system_count(), int(ec.get("tick_count", 0)), float(Time.get_ticks_msec() - started_ms) / 1000.0])
	print("  regions: %s" % " ".join(PackedStringArray(regs)))
	print("  stages: %s" % str(_stage_counts(sim)))
	print("  accounts: %s | ledger_ok=%s errors=%s residual_ok=%s" % [" ".join(PackedStringArray(acc_bits)), str(lc.get("ok", false)), str(lc.get("errors", [])), str(bool(acc.get("check_ok", false)))])
	print("  stats: %s" % str(ec["stats"]))
	_check("账本守恒@%s" % label, bool(lc.get("ok", false)) and bool(acc.get("check_ok", false)), str(lc.get("errors", [])))
	_check("资源非负/有限@%s" % label, nonneg)
	_check("区域数值合法@%s" % label, not any_bad)
	_check("人口未全灭@%s" % label, alive > 0)
	var dead_in_persons: int = 0
	for p in sim.persons:
		if not p.alive:
			dead_in_persons += 1
	_check("存活数与 persons 一致且无已死者残留@%s" % label, alive == sim.persons.size() and dead_in_persons == 0, "alive=%d persons=%d dead=%d" % [alive, sim.persons.size(), dead_in_persons])


func _advance_to_day(sim, target_day: int) -> void:
	var chunk: float = 0.2
	var guard: int = 0
	while sim.day < target_day and guard < 10000000:
		sim.simulate(chunk)
		guard += 1
	# 日界后让生态 tick 再跑一次（默认 0.25Hz=4s），使季节/温度/统计反映新一天。
	var settle: int = int(ceil(maxf(4.0, 1.0 / maxf(0.05, eco_hz)) / chunk))
	for i in range(settle):
		sim.simulate(chunk)


func _init() -> void:
	_parse_args()
	print("LONGRUN_ECOLOGY begin")
	print("  env: godot=%s os=%s cpu=%s cores=%d" % [String(Engine.get_version_info().get("string", "?")), OS.get_name(), OS.get_processor_name(), OS.get_processor_count()])
	print("  config: seed=%d population=%d days=%d population_hz=%.2f ecology_hz=%.2f chunk=0.2s report_every=%d" % [run_seed, population, run_days, pop_hz, eco_hz, report_days])
	var sim = Sim.new()
	var cfg: Dictionary = sim.configure_big_world({"seed": run_seed, "population": population, "population_hz": pop_hz, "ecology_hz": eco_hz, "ecology": true})
	# 可选长跑夹具：在不可行走水域放一个无主、非蓝图 storehouse site，仅用于阻止 P0 v1 Pop 的
	# 无限仓库建造热点（total_wood==held+stock 永远 > 容量 → 无空位后每 tick 全员全区域选址扫描）。
	# 不参与 Eco 账本、不改生态/个体规则；报告中必须标注是否启用。
	if hold_storehouse_site:
		var water_pos: Vector2i = Vector2i(-1, -1)
		for yy in range(sim.rows):
			for xx in range(sim.cols):
				if String(sim.world[yy][xx].terrain) == "water":
					water_pos = Vector2i(xx, yy)
					break
			if water_pos.x >= 0:
				break
		if water_pos.x >= 0:
			var dummy = Sim.Site.new()
			dummy.id = 900000
			dummy.hx = water_pos.x
			dummy.hy = water_pos.y
			dummy.kind = "storehouse"
			dummy.owner_id = -1
			dummy.is_blueprint = false
			dummy.settlement_id = 1
			dummy.faction_id = 1
			dummy.wood_required = 4
			sim.sites.append(dummy)
			print("  fixture: hold_storehouse_site=true (dummy storehouse site on water at %s; blocks P0 storehouse re-selection)" % str(water_pos))
	print("  configure: ok=%s persons=%d houses=%d regions=%d ticks=%d" % [str(cfg.get("ok", false)), sim.persons.size(), sim.houses.size(), sim.regions.size(), sim.system_count()])
	_check("初始配置成功", bool(cfg.get("ok", false)))
	var started_ms: int = Time.get_ticks_msec()
	_report(sim, "init", started_ms)
	var target_day: int = 1
	while target_day < run_days + 1:
		target_day += report_days
		target_day = mini(target_day, run_days + 1)
		_advance_to_day(sim, target_day)
		_report(sim, "d%d" % target_day, started_ms)
	# 结束时 day 应为 run_days+1（从 day 1 起经历 run_days 个日出）
	_check("完成目标天数（day=%d）" % (run_days + 1), sim.day >= run_days + 1, "day=%d" % sim.day)
	print("LONGRUN_ECOLOGY end checks=%d failed=%d elapsed_s=%.1f" % [_checks, _failed, float(Time.get_ticks_msec() - started_ms) / 1000.0])
	quit(1 if _failed > 0 else 0)
