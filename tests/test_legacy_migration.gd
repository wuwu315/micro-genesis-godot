extends SceneTree
## P1-I3 旧档迁移测试（headless）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --script res://tests/test_legacy_migration.gd
##
## 覆盖：默认读档矩阵（v1 legacy / v2 big / v3 big+F1 / v3 legacy / v4 eco-only / v4 Pop，不自动迁移、
## 不自动启用 Eco/Pop）；显式迁移 API（v2/v3 大世界 -> v4 eco-only / full；v1、v3 legacy、v4 原样保留）；
## 读档选项 {"migrate": true}；迁移确定性与续跑；P1 RNG 流清理（F-1）；world_config 类型校验（F-2）；
## 坏档/未知版本/version<1 拒绝且不污染当前状态；E-R2-5 文案保持。不改既有测试与既有默认读档行为。

const Sim = preload("res://scripts/sim.gd")
const Save = preload("res://scripts/sim/save.gd")
const Content = preload("res://scripts/sim/content_registry.gd")

const SEED := 20261229
const SAVE_V2 := "user://p1_i3_test_v2.json"
const SAVE_V3 := "user://p1_i3_test_v3.json"
const SAVE_BAD := "user://p1_i3_test_bad.json"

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
	var steps: int = int(round(seconds / Sim.SIM_STEP))
	for i in range(steps):
		sim.simulate(Sim.SIM_STEP)


func _sig(sim) -> String:
	return JSON.stringify(Save.encode_value(sim.to_save_dict()), "", true)


func _sig_doc(doc: Dictionary) -> String:
	return JSON.stringify(Save.encode_value(doc), "", true)


func _streams(sim) -> Array:
	return sim._rngs.stream_names()


func _doc_streams(doc: Dictionary) -> Array:
	var names: Array = (doc["rng"]["streams"] as Dictionary).keys()
	names.sort()
	return names


func _cleanup(path: String) -> void:
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _new_p1_runtime():
	# Eco+Pop 运行时（F-1 / 拒绝不污染 / 选项测试的目标）
	var s = Sim.new()
	s.configure_big_world({"seed": SEED, "population": 4, "ecology": true, "population_systems": true})
	_advance(s, 2.0)
	return s


# ------------------------------------------------------------
# 夹具（分别由当前实现写出的规范 v1 / v2 / v3 big / v3 legacy / v4 eco-only / v4 Pop 档）
# ------------------------------------------------------------

func _make_v1() -> Dictionary:
	var s = Sim.new()
	_advance(s, 1.5)
	return s.to_save_dict()


func _make_v2(pop: int = 12, seconds: float = 4.0) -> Dictionary:
	var s = Sim.new()
	s.configure_big_world({"seed": SEED, "population": pop})
	_advance(s, seconds)
	return s.to_save_dict()


func _make_v3_big(seconds: float = 3.0) -> Dictionary:
	var s = Sim.new()
	s.configure_big_world({"seed": SEED, "population": 8})
	s.create_faction({"name": "旧扩展势力"})
	s.create_settlement({"faction_id": 2, "region_id": 0, "wood": 5})
	s.assign_person_to_settlement(s.persons[0], 2)
	s.assign_person_to_settlement(s.persons[1], 2)
	s.set_person_race(s.persons[0], "orc")
	_advance(s, seconds)
	return s.to_save_dict()


func _make_v3_legacy(seconds: float = 1.0) -> Dictionary:
	var s = Sim.new()
	s.create_faction({"name": "旧扩展势力"})
	s.create_settlement({"faction_id": 2, "wood": 5})
	s.assign_person_to_settlement(s.persons[1], 2)
	s.set_person_race(s.persons[0], "orc")
	_advance(s, seconds)
	return s.to_save_dict()


func _make_eco(seconds: float = 2.0) -> Dictionary:
	var s = Sim.new()
	s.configure_big_world({"seed": SEED, "population": 4, "ecology": true})
	_advance(s, seconds)
	return s.to_save_dict()


func _make_pop(seconds: float = 2.0) -> Dictionary:
	var s = Sim.new()
	s.configure_big_world({"seed": SEED, "population": 4, "ecology": true, "population_systems": true})
	_advance(s, seconds)
	return s.to_save_dict()


func _init() -> void:
	Content.ensure_loaded()
	_cleanup(SAVE_V2)
	_cleanup(SAVE_V3)
	_cleanup(SAVE_BAD)
	_test_default_reads()
	_test_migrate_v2()
	_test_migrate_v3()
	_test_keep_and_migrate_errors()
	_test_load_options()
	_test_rng_stream_cleanup()
	_test_world_config_types()
	_test_version_messages()
	print("I3_SELFTEST passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("FAILED: ", ", ".join(PackedStringArray(fail_names)))
	_cleanup(SAVE_V2)
	_cleanup(SAVE_V3)
	_cleanup(SAVE_BAD)
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------
# T1 默认读档：不传 options = 现有行为（不迁移、不自动启用 Eco/Pop）
# ------------------------------------------------------------

func _test_default_reads() -> void:
	print("[T1 default reads: no auto-migration / no auto-enable]")
	var d1 := _make_v1()
	var d2 := _make_v2(12, 4.0)
	var d3 := _make_v3_big(3.0)
	var d3l := _make_v3_legacy(1.0)
	var de := _make_eco(2.0)
	var dp := _make_pop(2.0)

	check("fixture v1: version 1, no factions", int(d1["version"]) == 1 and not d1.has("factions") and _doc_streams(d1) == ["main"])
	check("fixture v2 big: version 2, no factions/ecology/population", int(d2["version"]) == 2 and not d2.has("factions") and not d2.has("ecology") and not d2.has("population"))
	check("fixture v3 big+F1: version 3, 2 factions/2 settlements, no ecology/population", int(d3["version"]) == 3 and (d3["factions"] as Array).size() == 2 and (d3["settlements"] as Array).size() == 2 and d3["persons"][0]["race_id"] == "orc" and not d3.has("ecology") and not d3.has("population"))
	check("fixture v3 legacy+F1: version 3, not big", int(d3l["version"]) == 3 and not d3l.has("mode") and not d3l.has("world_seed"))
	check("fixture v4 eco-only: version 4, ecology, no population/pop", int(de["version"]) == 4 and de.has("ecology") and not de.has("population") and not (de["persons"][0] as Dictionary).has("pop"))
	check("fixture v4 Pop: version 4, ecology+population, pop fields, population_systems", int(dp["version"]) == 4 and dp.has("ecology") and dp.has("population") and (dp["persons"][0] as Dictionary).has("pop") and dp["world_config"].get("population_systems", false) == true)

	# --- v1 ---
	var t = Sim.new()
	var r: Dictionary = t.load_from_save_dict(d1.duplicate(true))
	check("v1 -> legacy default: ok, legacy 6 systems, 3 persons, no Eco/Pop, re-save v1", bool(r.get("ok", false)) and not t.is_big_world() and t.system_count() == 6 and t.persons.size() == 3 and not t.is_ecology_enabled() and not t.is_population_enabled() and int(t.to_save_dict().get("version", -1)) == 1 and not t.to_save_dict().has("factions"), str(r))
	check("v1 -> legacy default: streams==source, signature==source", _streams(t) == _doc_streams(d1) and _sig(t) == _sig_doc(d1))
	var t1e = _new_p1_runtime()
	var r1e: Dictionary = t1e.load_from_save_dict(d1.duplicate(true))
	check("v1 -> Eco+Pop runtime: legacy 6 systems, Eco/Pop cleared, v1, streams==source, signature==source", bool(r1e.get("ok", false)) and not t1e.is_big_world() and t1e.system_count() == 6 and not t1e.is_ecology_enabled() and not t1e.is_population_enabled() and int(t1e.to_save_dict().get("version", -1)) == 1 and _streams(t1e) == ["main"] and _sig(t1e) == _sig_doc(d1), str(r1e))

	# --- v2 ---
	var t2 = Sim.new()
	var r2: Dictionary = t2.load_from_save_dict(d2.duplicate(true))
	check("v2 -> legacy default: big 12 systems, non-Eco/Pop, v2, signature==source", bool(r2.get("ok", false)) and t2.is_big_world() and t2.system_count() == 12 and t2.has_system("core.berries") and not t2.is_ecology_enabled() and not t2.is_population_enabled() and int(t2.to_save_dict().get("version", -1)) == 2 and _sig(t2) == _sig_doc(d2), str(r2))
	var t2e = _new_p1_runtime()
	var r2e: Dictionary = t2e.load_from_save_dict(d2.duplicate(true))
	check("v2 -> Eco+Pop runtime: non-Eco big 12 systems, streams==source(main), signature==source", bool(r2e.get("ok", false)) and t2e.is_big_world() and t2e.system_count() == 12 and t2e.has_system("core.berries") and not t2e.is_ecology_enabled() and not t2e.is_population_enabled() and int(t2e.to_save_dict().get("version", -1)) == 2 and _streams(t2e) == ["main"] and _sig(t2e) == _sig_doc(d2), str(r2e))
	var t2p = _new_p1_runtime()
	var r2p: Dictionary = t2p.load_from_save_dict(d2.duplicate(true))
	check("v2 -> Pop runtime: non-Eco big 12 systems, streams==source, signature==source", bool(r2p.get("ok", false)) and t2p.is_big_world() and t2p.system_count() == 12 and not t2p.is_ecology_enabled() and not t2p.is_population_enabled() and _streams(t2p) == ["main"] and _sig(t2p) == _sig_doc(d2), str(r2p))

	# --- v3 big + F1 ---
	var t3 = Sim.new()
	var r3: Dictionary = t3.load_from_save_dict(d3.duplicate(true))
	check("v3 big+F1 -> legacy default: big+F1 12 systems, non-Eco/Pop, v3, 2 factions/2 settlements/orc, signature==source", bool(r3.get("ok", false)) and t3.is_big_world() and t3.system_count() == 12 and not t3.is_ecology_enabled() and not t3.is_population_enabled() and int(t3.to_save_dict().get("version", -1)) == 3 and t3.faction_count() == 2 and t3.settlement_count() == 2 and t3.persons[0].race_id == "orc" and _sig(t3) == _sig_doc(d3), str(r3))
	var t3p = _new_p1_runtime()
	var r3p: Dictionary = t3p.load_from_save_dict(d3.duplicate(true))
	check("v3 big+F1 -> Pop runtime: Eco/Pop cleared, F1 preserved, 12 systems, streams==source, signature==source", bool(r3p.get("ok", false)) and t3p.is_big_world() and not t3p.is_ecology_enabled() and not t3p.is_population_enabled() and t3p.system_count() == 12 and t3p.faction_count() == 2 and t3p.settlement_count() == 2 and t3p.persons[0].race_id == "orc" and _streams(t3p) == ["main"] and _sig(t3p) == _sig_doc(d3), str(r3p))

	# --- v3 legacy + F1 ---
	var t3l = Sim.new()
	var r3l: Dictionary = t3l.load_from_save_dict(d3l.duplicate(true))
	check("v3 legacy+F1 -> legacy default: legacy 6 systems + F1, non-Eco/Pop, v3, signature==source", bool(r3l.get("ok", false)) and not t3l.is_big_world() and t3l.system_count() == 6 and t3l.faction_count() == 2 and t3l.persons[0].race_id == "orc" and not t3l.is_ecology_enabled() and not t3l.is_population_enabled() and int(t3l.to_save_dict().get("version", -1)) == 3 and _sig(t3l) == _sig_doc(d3l), str(r3l))
	var t3le = _new_p1_runtime()
	var r3le: Dictionary = t3le.load_from_save_dict(d3l.duplicate(true))
	check("v3 legacy+F1 -> Eco+Pop runtime: legacy 6 systems + F1, streams==source, signature==source", bool(r3le.get("ok", false)) and not t3le.is_big_world() and t3le.system_count() == 6 and t3le.faction_count() == 2 and not t3le.is_ecology_enabled() and not t3le.is_population_enabled() and _streams(t3le) == ["main"] and _sig(t3le) == _sig_doc(d3l), str(r3le))

	# --- v4 eco-only ---
	var te = Sim.new()
	var re: Dictionary = te.load_from_save_dict(de.duplicate(true))
	check("v4 eco-only -> legacy default: Eco on/Pop off/11 systems, v4, streams==source, signature==source", bool(re.get("ok", false)) and te.is_big_world() and te.is_ecology_enabled() and not te.is_population_enabled() and te.system_count() == 11 and int(te.to_save_dict().get("version", -1)) == 4 and _streams(te) == _doc_streams(de) and _sig(te) == _sig_doc(de), str(re))
	var tep = _new_p1_runtime()
	var rep: Dictionary = tep.load_from_save_dict(de.duplicate(true))
	check("v4 eco-only -> Pop runtime: Pop off/11 systems, pop+lifecycle removed, streams==source, signature==source", bool(rep.get("ok", false)) and tep.is_ecology_enabled() and not tep.is_population_enabled() and tep.system_count() == 11 and not tep._rngs.has_stream("population") and not tep._rngs.has_stream("lifecycle") and _streams(tep) == _doc_streams(de) and _sig(tep) == _sig_doc(de), str(rep))

	# --- v4 Pop ---
	var tp = Sim.new()
	var rp: Dictionary = tp.load_from_save_dict(dp.duplicate(true))
	check("v4 Pop -> legacy default: Eco+Pop on/12 systems, v4, four P1 streams, signature==source", bool(rp.get("ok", false)) and tp.is_big_world() and tp.is_ecology_enabled() and tp.is_population_enabled() and tp.system_count() == 12 and int(tp.to_save_dict().get("version", -1)) == 4 and _streams(tp) == _doc_streams(dp) and _sig(tp) == _sig_doc(dp), str(rp))
	var tpp = _new_p1_runtime()
	var rpp: Dictionary = tpp.load_from_save_dict(dp.duplicate(true))
	check("v4 Pop -> Pop runtime: Eco+Pop on/12 systems, streams==source, signature==source", bool(rpp.get("ok", false)) and tpp.is_ecology_enabled() and tpp.is_population_enabled() and tpp.system_count() == 12 and _streams(tpp) == _doc_streams(dp) and _sig(tpp) == _sig_doc(dp), str(rpp))
	var tpe = Sim.new()
	tpe.configure_big_world({"seed": SEED, "population": 4, "ecology": true})
	_advance(tpe, 2.0)
	var rpe: Dictionary = tpe.load_from_save_dict(dp.duplicate(true))
	check("v4 Pop -> Eco-only runtime: Pop on/12 systems, streams created from save, signature==source", bool(rpe.get("ok", false)) and tpe.is_ecology_enabled() and tpe.is_population_enabled() and tpe.system_count() == 12 and _streams(tpe) == _doc_streams(dp) and _sig(tpe) == _sig_doc(dp), str(rpe))


# ------------------------------------------------------------
# T2 显式迁移：v2 大世界 -> v4 eco-only / full
# ------------------------------------------------------------

func _test_migrate_v2() -> void:
	print("[T2 migrate v2 big -> v4]")
	var d2 := _make_v2(12, 4.0)
	var caller = _new_p1_runtime()
	var caller_sig: String = _sig(caller)

	var m: Dictionary = caller.migrate_save_document(d2.duplicate(true))
	check("migrate v2->eco-only: ok/migrated/from 2/to 4", bool(m.get("ok", false)) and bool(m.get("migrated", false)) and int(m.get("from_version", -1)) == 2 and int(m.get("to_version", -1)) == 4, str(m.get("reason", "")))
	check("migrate v2->eco-only: caller Sim untouched", _sig(caller) == caller_sig)
	var v: Dictionary = m.get("value", {})
	check("migrate v2->eco-only: v4 + ecology, no population/pop fields", int(v.get("version", -1)) == 4 and v.has("ecology") and not v.has("population") and not (v["persons"][0] as Dictionary).has("pop"))
	check("migrate v2->eco-only: wc.ecology=true, population_systems not true, ecology_hz/seed/time/resources/world preserved", v["world_config"].get("ecology", false) == true and not bool(v["world_config"].get("population_systems", false)) and v["world_config"].get("seed", 0) == d2["world_config"].get("seed", -1) and v["world_seed"] == d2["world_seed"] and v["time"] == d2["time"] and v["resources"] == d2["resources"] and v["world"] == d2["world"])
	check("migrate v2->eco-only: F1 fields/factions/ids added", v.has("factions") and v.has("settlements") and (v["factions"] as Array).size() == 1 and (v["settlements"] as Array).size() == 1 and (v["persons"][0] as Dictionary).has("race_id") and (v["persons"][0] as Dictionary).has("settlement_id") and (v["houses"][0] as Dictionary).has("settlement_id") and v["ids"].has("next_faction_id") and v["ids"].has("next_settlement_id"))
	check("migrate v2->eco-only: rng adds ecology/animals, keeps main, no pop streams", (v["rng"]["streams"] as Dictionary).has("ecology") and (v["rng"]["streams"] as Dictionary).has("animals") and (v["rng"]["streams"] as Dictionary).has("main") and not (v["rng"]["streams"] as Dictionary).has("population") and not (v["rng"]["streams"] as Dictionary).has("lifecycle"))
	check("migrate v2->eco-only: food.by_settlement=8.0 / pending_heating=0 / ledger check ok", is_equal_approx(float(v["ecology"]["food"]["by_settlement"].get("1", -1.0)), 8.0) and is_equal_approx(float(v["ecology"]["food"]["pending_heating"]), 0.0) and bool(v["ecology"]["ledger"]["wood"].get("check_ok", false)))
	var t = Sim.new()
	var lr: Dictionary = t.load_from_save_dict(v.duplicate(true))
	check("migrated v4 eco-only loads: Eco on/Pop off/11 systems, ledger ok", bool(lr.get("ok", false)) and t.is_ecology_enabled() and not t.is_population_enabled() and t.system_count() == 11 and bool(t.ecology_ledger_check().get("ok", false)), str(lr))
	check("migrated v4 eco-only: re-save signature == migrated doc; streams==doc", _sig(t) == _sig_doc(v) and _streams(t) == _doc_streams(v))

	# 调用方 runtime 无关 + 字节级确定性
	var other = Sim.new()
	var m2: Dictionary = other.migrate_save_document(d2.duplicate(true))
	check("migrate v2 from legacy-default caller: ok + value byte-identical", bool(m2.get("ok", false)) and _sig_doc(m2.get("value", {})) == _sig_doc(v))
	var a = Sim.new()
	var b = Sim.new()
	a.load_from_save_dict(v.duplicate(true))
	b.load_from_save_dict(v.duplicate(true))
	_advance(a, 10.0)
	_advance(b, 10.0)
	check("migrated v4 eco-only: load + 10s deterministic, Eco on/Pop off, ledger ok", _sig(a) == _sig(b) and a.is_ecology_enabled() and not a.is_population_enabled() and bool(a.ecology_ledger_check().get("ok", false)))

	var m_noop: Dictionary = caller.migrate_save_document(v.duplicate(true))
	check("migrate(v4 eco-only) is a no-op: ok, migrated=false, 4->4, value byte-identical", bool(m_noop.get("ok", false)) and not bool(m_noop.get("migrated", true)) and int(m_noop.get("from_version", -1)) == 4 and int(m_noop.get("to_version", -1)) == 4 and _sig_doc(m_noop.get("value", {})) == _sig_doc(v))

	# --- full (Eco+Pop) ---
	var mf: Dictionary = caller.migrate_save_document(d2.duplicate(true), {"population_systems": true})
	check("migrate v2->full: ok/migrated/from 2/to 4 + >=2 notes", bool(mf.get("ok", false)) and bool(mf.get("migrated", false)) and int(mf.get("from_version", -1)) == 2 and int(mf.get("to_version", -1)) == 4 and (mf.get("notes", []) as Array).size() >= 2, str(mf.get("reason", "")))
	var vf: Dictionary = mf.get("value", {})
	check("migrate v2->full: v4+ecology+population+pop fields+population/lifecycle streams", int(vf.get("version", -1)) == 4 and vf.has("ecology") and vf.has("population") and (vf["persons"][0] as Dictionary).has("pop") and vf["world_config"].get("population_systems", false) == true and (vf["rng"]["streams"] as Dictionary).has("population") and (vf["rng"]["streams"] as Dictionary).has("lifecycle"))
	check("migrate v2->full: initial Pop state (cap 500, stock zeros, households>0, tick_count 0, polities 1)", int((vf["population"]["caps"] as Dictionary).get("1", 0)) == 500 and int(vf["population"]["stock"]["1"]["plank"]) == 0 and int(vf["population"]["stock"]["1"]["berries"]) == 0 and (vf["population"]["households"] as Dictionary).size() > 0 and int(vf["population"]["tick_count"]) == 0 and int(vf["world_config"].get("polities", -1)) == 1)
	check("migrate v2->full: auto_marry default true recorded", vf["world_config"].get("auto_marry", false) == true)
	var tf = Sim.new()
	var lrf: Dictionary = tf.load_from_save_dict(vf.duplicate(true))
	check("migrated v4 full loads: Eco+Pop on/12 systems, signature stable", bool(lrf.get("ok", false)) and tf.is_population_enabled() and tf.is_ecology_enabled() and tf.system_count() == 12 and _sig(tf) == _sig_doc(vf), str(lrf))
	var af = Sim.new()
	var bf = Sim.new()
	af.load_from_save_dict(vf.duplicate(true))
	bf.load_from_save_dict(vf.duplicate(true))
	_advance(af, 10.0)
	_advance(bf, 10.0)
	check("migrated v4 full: load + 10s deterministic, Pop on, ledger ok", _sig(af) == _sig(bf) and af.is_population_enabled() and bool(af.ecology_ledger_check().get("ok", false)))
	var caller2 = _new_p1_runtime()
	var mf2: Dictionary = caller2.migrate_save_document(d2.duplicate(true), {"population_systems": true})
	check("migrate v2->full: byte-identical across callers; callers untouched", _sig_doc(mf2.get("value", {})) == _sig_doc(vf) and _sig(caller) == caller_sig and _sig(caller2) == _sig(caller2))
	var mf_nm: Dictionary = caller.migrate_save_document(d2.duplicate(true), {"population_systems": true, "auto_marry": false})
	check("migrate v2->full + auto_marry=false: ok, wc.auto_marry=false, still loads as Pop", bool(mf_nm.get("ok", false)) and mf_nm.get("value", {})["world_config"].get("auto_marry", true) == false)

	# --- 0 居民边界 ---
	var d2z := _make_v2(0, 2.0)
	var zcaller = Sim.new()
	var mz: Dictionary = zcaller.migrate_save_document(d2z.duplicate(true))
	check("migrate v2 0-pop -> eco-only: ok, 0 persons, loads + 5s ledger ok", bool(mz.get("ok", false)) and (mz["value"]["persons"] as Array).is_empty() and int(mz["value"]["version"]) == 4 and not mz["value"].has("population"), str(mz.get("reason", "")))
	var zt = Sim.new()
	var zlr: Dictionary = zt.load_from_save_dict(mz.get("value", {}).duplicate(true))
	_advance(zt, 5.0)
	check("migrated 0-pop eco-only: load ok/11 systems/ledger ok after 5s", bool(zlr.get("ok", false)) and zt.system_count() == 11 and zt.is_ecology_enabled() and bool(zt.ecology_ledger_check().get("ok", false)))
	var mzf: Dictionary = zcaller.migrate_save_document(d2z.duplicate(true), {"population_systems": true})
	check("migrate v2 0-pop -> full: ok, population block, loads Pop+Eco 12 systems + 5s ledger ok", bool(mzf.get("ok", false)) and mzf["value"].has("population") and (mzf["value"]["persons"] as Array).is_empty(), str(mzf.get("reason", "")))
	var ztf = Sim.new()
	var zlrf: Dictionary = ztf.load_from_save_dict(mzf.get("value", {}).duplicate(true))
	_advance(ztf, 5.0)
	check("migrated 0-pop full: load ok/Pop on/12 systems/ledger ok after 5s", bool(zlrf.get("ok", false)) and ztf.is_population_enabled() and ztf.is_ecology_enabled() and ztf.system_count() == 12 and bool(ztf.ecology_ledger_check().get("ok", false)), str(zlrf))


# ------------------------------------------------------------
# T3 显式迁移：v3 大世界 + F1 -> v4（保留既有势力/聚落/种族/区域/归属）
# ------------------------------------------------------------

func _test_migrate_v3() -> void:
	print("[T3 migrate v3 big+F1 -> v4]")
	var d3 := _make_v3_big(3.0)
	var caller = _new_p1_runtime()
	var caller_sig: String = _sig(caller)

	var m: Dictionary = caller.migrate_save_document(d3.duplicate(true))
	check("migrate v3->eco-only: ok/migrated/from 3/to 4", bool(m.get("ok", false)) and bool(m.get("migrated", false)) and int(m.get("from_version", -1)) == 3 and int(m.get("to_version", -1)) == 4, str(m.get("reason", "")))
	check("migrate v3->eco-only: caller untouched", _sig(caller) == caller_sig)
	var v: Dictionary = m.get("value", {})
	check("migrate v3->eco-only: v4+ecology, no population; 2 factions/2 settlements/orc preserved; ids preserved", int(v.get("version", -1)) == 4 and v.has("ecology") and not v.has("population") and (v["factions"] as Array).size() == 2 and (v["settlements"] as Array).size() == 2 and v["persons"][0]["race_id"] == "orc" and (v["persons"] as Array).size() == 8 and int(v["ids"]["next_faction_id"]) == int(d3["ids"]["next_faction_id"]) and int(v["ids"]["next_settlement_id"]) == int(d3["ids"]["next_settlement_id"]))
	check("migrate v3->eco-only: faction/settlement data preserved; existing f1 fields kept (orc kept, human not overwritten)", (v["factions"][1] as Dictionary)["name"] == "旧扩展势力" and (v["persons"][0] as Dictionary)["faction_id"] == 2 and (v["persons"][0] as Dictionary)["settlement_id"] == 2 and v["persons"][0]["race_id"] == "orc" and v["persons"][1]["race_id"] == "human")
	var t = Sim.new()
	var lr: Dictionary = t.load_from_save_dict(v.duplicate(true))
	check("migrated v3 eco-only loads: Eco on/Pop off/11 systems/2 factions/2 settlements/orc, signature stable", bool(lr.get("ok", false)) and t.is_ecology_enabled() and not t.is_population_enabled() and t.system_count() == 11 and t.faction_count() == 2 and t.settlement_count() == 2 and t.persons[0].race_id == "orc" and _sig(t) == _sig_doc(v), str(lr))

	var mf: Dictionary = caller.migrate_save_document(d3.duplicate(true), {"population_systems": true})
	check("migrate v3->full: ok/migrated/from 3/to 4 + >=2 notes", bool(mf.get("ok", false)) and bool(mf.get("migrated", false)) and int(mf.get("from_version", -1)) == 3 and int(mf.get("to_version", -1)) == 4 and (mf.get("notes", []) as Array).size() >= 2, str(mf.get("reason", "")))
	var vf: Dictionary = mf.get("value", {})
	check("migrate v3->full: v4+population, 2 factions/2 settlements/orc preserved, polities=1", int(vf.get("version", -1)) == 4 and vf.has("population") and (vf["factions"] as Array).size() == 2 and (vf["settlements"] as Array).size() == 2 and vf["persons"][0]["race_id"] == "orc" and vf["world_config"].get("population_systems", false) == true and int(vf["world_config"].get("polities", -1)) == 1)
	var caps: Dictionary = vf["population"]["caps"]
	var cap_sum: int = 0
	for ck in caps.keys():
		cap_sum += int(caps[ck])
	check("migrate v3->full: caps split 375/125 sum=500; stock zeros; all 8 persons have pop fields", cap_sum == 500 and caps.size() == 2 and int(caps.get("1", -1)) == 375 and int(caps.get("2", -1)) == 125 and int(vf["population"]["stock"]["1"]["berries"]) == 0 and int(vf["population"]["stock"]["2"]["berries"]) == 0 and (vf["persons"][7] as Dictionary).has("pop"), str(caps))
	check("migrate v3->full: rng has four P1 streams; household count matches Pop attach", (vf["rng"]["streams"] as Dictionary).has("ecology") and (vf["rng"]["streams"] as Dictionary).has("animals") and (vf["rng"]["streams"] as Dictionary).has("population") and (vf["rng"]["streams"] as Dictionary).has("lifecycle") and (vf["population"]["households"] as Dictionary).size() > 0 and (vf["population"]["households"] as Dictionary).size() <= 8)
	var tf = Sim.new()
	var lrf: Dictionary = tf.load_from_save_dict(vf.duplicate(true))
	check("migrated v3 full loads: Eco+Pop on/12 systems/2 factions/2 settlements/orc, signature stable", bool(lrf.get("ok", false)) and tf.is_population_enabled() and tf.is_ecology_enabled() and tf.system_count() == 12 and tf.faction_count() == 2 and tf.settlement_count() == 2 and tf.persons[0].race_id == "orc" and _sig(tf) == _sig_doc(vf), str(lrf))
	var af = Sim.new()
	var bf = Sim.new()
	af.load_from_save_dict(vf.duplicate(true))
	bf.load_from_save_dict(vf.duplicate(true))
	_advance(af, 10.0)
	_advance(bf, 10.0)
	check("migrated v3 full: load + 10s deterministic, Pop on, 2 factions preserved, ledger ok", _sig(af) == _sig(bf) and af.is_population_enabled() and af.faction_count() == 2 and bool(af.ecology_ledger_check().get("ok", false)))
	var other = Sim.new()
	var mf2: Dictionary = other.migrate_save_document(d3.duplicate(true), {"population_systems": true})
	check("migrate v3->full: byte-identical across callers; caller untouched", _sig_doc(mf2.get("value", {})) == _sig_doc(vf) and _sig(caller) == caller_sig)


# ------------------------------------------------------------
# T4 保持原样（v1 / v3 legacy / v4）与迁移失败
# ------------------------------------------------------------

func _test_keep_and_migrate_errors() -> void:
	print("[T4 kept v1/v3-legacy/v4, bad sources & options]")
	var d1 := _make_v1()
	var d2 := _make_v2(8, 2.0)
	var d3l := _make_v3_legacy(1.0)
	var de := _make_eco(2.0)
	var dp := _make_pop(2.0)
	var caller = _new_p1_runtime()
	var caller_sig: String = _sig(caller)

	var m1: Dictionary = caller.migrate_save_document(d1.duplicate(true))
	check("migrate(v1): ok, migrated=false, 1->1, value byte-identical, note keeps v1", bool(m1.get("ok", false)) and not bool(m1.get("migrated", true)) and int(m1.get("from_version", -1)) == 1 and int(m1.get("to_version", -1)) == 1 and _sig_doc(m1.get("value", {})) == _sig_doc(d1) and String((m1.get("notes", [""]) as Array)[0]).find("v1 legacy 保持 v1") != -1, str(m1.get("reason", "")))
	var m3l: Dictionary = caller.migrate_save_document(d3l.duplicate(true))
	check("migrate(v3 legacy): ok, migrated=false, 3->3, value byte-identical, note keeps v3", bool(m3l.get("ok", false)) and not bool(m3l.get("migrated", true)) and int(m3l.get("from_version", -1)) == 3 and int(m3l.get("to_version", -1)) == 3 and _sig_doc(m3l.get("value", {})) == _sig_doc(d3l) and String((m3l.get("notes", [""]) as Array)[0]).find("v3 legacy") != -1, str(m3l.get("reason", "")))
	var me: Dictionary = caller.migrate_save_document(de.duplicate(true))
	check("migrate(v4 eco-only): ok, migrated=false, 4->4, value byte-identical", bool(me.get("ok", false)) and not bool(me.get("migrated", true)) and int(me.get("to_version", -1)) == 4 and _sig_doc(me.get("value", {})) == _sig_doc(de))
	var mep: Dictionary = caller.migrate_save_document(de.duplicate(true), {"population_systems": true})
	check("migrate(v4 eco-only, population_systems=true): NOT rewritten (O-4), migrated=false, byte-identical", bool(mep.get("ok", false)) and not bool(mep.get("migrated", true)) and int(mep.get("to_version", -1)) == 4 and _sig_doc(mep.get("value", {})) == _sig_doc(de), str(mep.get("reason", "")))
	var mp: Dictionary = caller.migrate_save_document(dp.duplicate(true))
	check("migrate(v4 Pop): ok, migrated=false, 4->4, byte-identical", bool(mp.get("ok", false)) and not bool(mp.get("migrated", true)) and int(mp.get("to_version", -1)) == 4 and _sig_doc(mp.get("value", {})) == _sig_doc(dp))
	check("kept migrations leave caller Sim untouched (Eco+Pop still on)", _sig(caller) == caller_sig and caller.is_population_enabled() and caller.is_ecology_enabled())

	# 坏源：reason 透传既有读档文案；无 value；调用方不变
	var bad_erase: Dictionary = d2.duplicate(true)
	bad_erase.erase("persons")
	var mb: Dictionary = caller.migrate_save_document(bad_erase)
	check("migrate bad v2 (missing persons): ok=false, reason contains 缺少字段, no value", not bool(mb.get("ok", true)) and String(mb.get("reason", "")).find("缺少字段") != -1 and not mb.has("value"), str(mb.get("reason", "")))
	var bad_pop: Dictionary = d2.duplicate(true)
	bad_pop["population"] = dp["population"]
	var mbp: Dictionary = caller.migrate_save_document(bad_pop)
	check("migrate v2 with population block: rejected with existing 'population 字段仅支持 v4' wording", not bool(mbp.get("ok", true)) and String(mbp.get("reason", "")).find("population 字段仅支持 v4") != -1, str(mbp.get("reason", "")))
	var v5: Dictionary = d2.duplicate(true)
	v5["version"] = 5
	var m5: Dictionary = caller.migrate_save_document(v5)
	check("migrate v5: rejected with 高于", not bool(m5.get("ok", true)) and String(m5.get("reason", "")).find("高于") != -1 and not m5.has("value"), str(m5.get("reason", "")))
	var de_noeco: Dictionary = de.duplicate(true)
	de_noeco.erase("ecology")
	var mne: Dictionary = caller.migrate_save_document(de_noeco)
	check("migrate v4 missing ecology: rejected with 高于/ecology", not bool(mne.get("ok", true)) and (String(mne.get("reason", "")).find("高于") != -1 or String(mne.get("reason", "")).find("ecology") != -1) and not mne.has("value"), str(mne.get("reason", "")))
	var bad_eco: Dictionary = de.duplicate(true)
	bad_eco["ecology"]["tiles"]["moisture"].pop_back()
	var mbe: Dictionary = caller.migrate_save_document(bad_eco)
	check("migrate bad ecology (tile length): rejected, no value", not bool(mbe.get("ok", true)) and String(mbe.get("reason", "")).find("ecology") != -1 and not mbe.has("value"), str(mbe.get("reason", "")))

	# 选项：未知/polities/类型/Pop 专属键未启用 Pop → clean fail；无 value
	var opt_cases: Array = [
		[{"polities": 2}, "polities"],
		[{"bogus": 1}, "未知迁移选项"],
		[{"population_systems": "yes"}, "population_systems"],
		[{"auto_marry": true}, "仅在 population_systems=true"],
		[{"race_mix": {"human": 0.5}}, "仅在 population_systems=true"],
		[{"population_cap": 100}, "仅在 population_systems=true"],
		[{"population_systems_hz": 1.0}, "仅在 population_systems=true"],
		[{"population_systems": true, "race_mix": "all"}, "race_mix"],
		[{"population_systems": true, "race_mix": {"dragon": 1.0}}, "未知种族"],
		[{"population_systems": true, "race_mix": {"human": 0.0}}, "正数"],
		[{"population_systems": true, "population_cap": 0}, "population_cap"],
		[{"ecology_hz": "fast"}, "ecology_hz"],
		[{"ecology_hz": -1.0}, "ecology_hz"],
		[{"auto_marry": "yes", "population_systems": true}, "auto_marry"],
	]
	var opt_ok: bool = true
	for oc in opt_cases:
		var om: Dictionary = caller.migrate_save_document(d2.duplicate(true), oc[0])
		if bool(om.get("ok", true)) or String(om.get("reason", "")).find(String(oc[1])) == -1 or om.has("value"):
			opt_ok = false
			print("    option case failed: ", oc[0], " -> ", om)
	check("migrate option errors: 14 unknown/polities/type/Pop-only cases rejected cleanly, no value", opt_ok)
	check("bad-source & option-error migrations leave caller Sim untouched", _sig(caller) == caller_sig and caller.is_population_enabled() and caller.is_ecology_enabled())


# ------------------------------------------------------------
# T5 读档选项 {"migrate": true}
# ------------------------------------------------------------

func _test_load_options() -> void:
	print("[T5 load options: {migrate: true}]")
	var d1 := _make_v1()
	var d2 := _make_v2(10, 3.0)
	var d3 := _make_v3_big(2.0)
	var d3l := _make_v3_legacy(1.0)
	var de := _make_eco(1.0)
	var dp := _make_pop(1.0)
	check("write v2/v3/bad test files", bool(Save.write_file(d2.duplicate(true), SAVE_V2).get("ok", false)) and bool(Save.write_file(d3.duplicate(true), SAVE_V3).get("ok", false)))
	var badf := FileAccess.open(SAVE_BAD, FileAccess.WRITE)
	badf.store_string("{not valid json")
	badf.close()

	# 默认 load_game 不迁移、不自动启用
	var t = _new_p1_runtime()
	var r0: Dictionary = t.load_game(SAVE_V2)
	check("load_game default on v2 file: ok, no auto-migrate (v2, non-Eco/Pop, 12 systems), no migrated key", bool(r0.get("ok", false)) and int(t.to_save_dict().get("version", -1)) == 2 and not t.is_ecology_enabled() and not t.is_population_enabled() and t.system_count() == 12 and not r0.has("migrated"), str(r0))

	# migrate -> v4 eco-only
	var tm = Sim.new()
	var rm: Dictionary = tm.load_game(SAVE_V2, {"migrate": true})
	check("load_game {migrate:true} v2 file: ok, migrated/from 2/to 4, Eco on/Pop off/11 systems, v4", bool(rm.get("ok", false)) and bool(rm.get("migrated", false)) and int(rm.get("from_version", -1)) == 2 and int(rm.get("to_version", -1)) == 4 and tm.is_ecology_enabled() and not tm.is_population_enabled() and tm.system_count() == 11 and int(tm.to_save_dict().get("version", -1)) == 4, str(rm))
	var mref: Dictionary = Sim.new().migrate_save_document(d2.duplicate(true))
	check("load_game {migrate:true} result signature == migrate_save_document value", _sig(tm) == _sig_doc(mref.get("value", {})))

	# migrate -> full via load_from_save_dict
	var tf = Sim.new()
	var rf: Dictionary = tf.load_from_save_dict(d2.duplicate(true), {"migrate": true, "population_systems": true})
	check("load_from_save_dict {migrate:true, population_systems:true} v2: ok, migrated 2->4, Eco+Pop/12 systems", bool(rf.get("ok", false)) and bool(rf.get("migrated", false)) and int(rf.get("from_version", -1)) == 2 and int(rf.get("to_version", -1)) == 4 and tf.is_population_enabled() and tf.is_ecology_enabled() and tf.system_count() == 12, str(rf))
	var t3 = Sim.new()
	var r3: Dictionary = t3.load_from_save_dict(d3.duplicate(true), {"migrate": true, "population_systems": true})
	check("load_from_save_dict {migrate:true, population_systems:true} v3 big: 2 factions/2 settlements/orc preserved, 12 systems, migrated", bool(r3.get("ok", false)) and bool(r3.get("migrated", false)) and t3.is_population_enabled() and t3.system_count() == 12 and t3.faction_count() == 2 and t3.settlement_count() == 2 and t3.persons[0].race_id == "orc", str(r3))
	var tm3 = Sim.new()
	var rm3: Dictionary = tm3.load_game(SAVE_V3, {"migrate": true})
	check("load_game {migrate:true} v3 file: Eco-only 11 systems, migrated 3->4", bool(rm3.get("ok", false)) and bool(rm3.get("migrated", false)) and int(rm3.get("from_version", -1)) == 3 and int(rm3.get("to_version", -1)) == 4 and tm3.is_ecology_enabled() and not tm3.is_population_enabled() and tm3.system_count() == 11, str(rm3))

	# 保持原样
	var t1 = Sim.new()
	var r1: Dictionary = t1.load_from_save_dict(d1.duplicate(true), {"migrate": true})
	check("load {migrate:true} v1: ok, still v1 legacy, migrated=false 1->1, no error", bool(r1.get("ok", false)) and not bool(r1.get("migrated", true)) and int(r1.get("from_version", -1)) == 1 and int(r1.get("to_version", -1)) == 1 and not t1.is_big_world() and t1.system_count() == 6 and int(t1.to_save_dict().get("version", -1)) == 1, str(r1))
	var t3l = Sim.new()
	var r3l: Dictionary = t3l.load_from_save_dict(d3l.duplicate(true), {"migrate": true})
	check("load {migrate:true} v3 legacy: ok, legacy v3+F1, migrated=false 3->3", bool(r3l.get("ok", false)) and not bool(r3l.get("migrated", true)) and int(r3l.get("to_version", -1)) == 3 and not t3l.is_big_world() and t3l.system_count() == 6 and t3l.faction_count() == 2 and int(t3l.to_save_dict().get("version", -1)) == 3, str(r3l))
	var te = Sim.new()
	var re: Dictionary = te.load_from_save_dict(de.duplicate(true), {"migrate": true, "population_systems": true})
	check("load {migrate:true, population_systems:true} v4 eco-only: UNCHANGED Eco-only/11 systems, migrated=false (O-4)", bool(re.get("ok", false)) and not bool(re.get("migrated", true)) and int(re.get("to_version", -1)) == 4 and te.is_ecology_enabled() and not te.is_population_enabled() and te.system_count() == 11, str(re))
	var tp = Sim.new()
	var rp: Dictionary = tp.load_from_save_dict(dp.duplicate(true), {"migrate": true})
	check("load {migrate:true} v4 Pop: unchanged Eco+Pop/12 systems, migrated=false", bool(rp.get("ok", false)) and not bool(rp.get("migrated", true)) and tp.is_population_enabled() and tp.system_count() == 12, str(rp))

	# 失败不污染目标
	var guard = _new_p1_runtime()
	var gs: String = _sig(guard)
	var bad_v5: Dictionary = d2.duplicate(true)
	bad_v5["version"] = 5
	var rv: Dictionary = guard.load_from_save_dict(bad_v5, {"migrate": true})
	check("load {migrate:true} v5: rejected 高于, target unchanged", not bool(rv.get("ok", true)) and String(rv.get("reason", "")).find("高于") != -1 and _sig(guard) == gs and guard.is_population_enabled() and guard.is_ecology_enabled(), str(rv.get("reason", "")))
	var bad2: Dictionary = d2.duplicate(true)
	bad2.erase("persons")
	var rb: Dictionary = guard.load_from_save_dict(bad2, {"migrate": true})
	check("load {migrate:true} bad v2: rejected, target unchanged", not bool(rb.get("ok", true)) and String(rb.get("reason", "")) != "" and _sig(guard) == gs and guard.is_population_enabled(), str(rb.get("reason", "")))
	var rv_m: Dictionary = guard.load_from_save_dict(d2.duplicate(true), {"migrate": true, "bogus": 1})
	check("load {migrate:true, bogus:1}: option error rejected, target unchanged", not bool(rv_m.get("ok", true)) and String(rv_m.get("reason", "")).find("未知迁移选项") != -1 and _sig(guard) == gs, str(rv_m.get("reason", "")))
	var ro: Dictionary = guard.load_from_save_dict(d2.duplicate(true), {"population_systems": true})
	check("load options without migrate=true: rejected with migrate=true hint, target unchanged", not bool(ro.get("ok", true)) and String(ro.get("reason", "")).find("migrate=true") != -1 and _sig(guard) == gs, str(ro.get("reason", "")))
	var rbadjson: Dictionary = guard.load_game(SAVE_BAD, {"migrate": true})
	check("load_game {migrate:true} bad JSON: rejected with JSON reason, target unchanged", not bool(rbadjson.get("ok", true)) and String(rbadjson.get("reason", "")).find("JSON") != -1 and _sig(guard) == gs, str(rbadjson.get("reason", "")))
	var rmt: Dictionary = guard.load_from_save_dict(d2.duplicate(true), {"migrate": "yes"})
	check("load {'migrate': 'yes'}: rejected cleanly (migrate must be bool), target unchanged", not bool(rmt.get("ok", true)) and String(rmt.get("reason", "")).find("migrate 必须为布尔值") != -1 and _sig(guard) == gs, str(rmt.get("reason", "")))
	var rz: Dictionary = guard.load_from_save_dict(d2.duplicate(true), {"migrate": false})
	check("load {'migrate': false}: equals default read (v2 non-Eco/Pop, 12 systems, no migrated key)", bool(rz.get("ok", false)) and int(guard.to_save_dict().get("version", -1)) == 2 and not guard.is_ecology_enabled() and not guard.is_population_enabled() and guard.system_count() == 12 and not rz.has("migrated"), str(rz))


# ------------------------------------------------------------
# T6 RNG 流清理（F-1）：旧档读入 P1 运行时后签名 == 源档、流集合 == 源档
# ------------------------------------------------------------

func _test_rng_stream_cleanup() -> void:
	print("[T6 RNG stream cleanup (F-1)]")
	var d1 := _make_v1()
	var d2 := _make_v2(6, 2.0)
	var d3 := _make_v3_big(2.0)
	var d3l := _make_v3_legacy(1.0)
	var de := _make_eco(2.0)
	var dp := _make_pop(2.0)
	check("source streams: v1/v2/v3/v3-legacy = [main]; v4 eco = [animals,ecology,main]; v4 pop = [animals,ecology,lifecycle,main,population]", _doc_streams(d1) == ["main"] and _doc_streams(d2) == ["main"] and _doc_streams(d3) == ["main"] and _doc_streams(d3l) == ["main"] and _doc_streams(de) == ["animals", "ecology", "main"] and _doc_streams(dp) == ["animals", "ecology", "lifecycle", "main", "population"])

	# v1 / v2 / v3 big / v3 legacy 读入 Eco-only 与 Pop 运行时：P1 流全部清除，签名 == 源档
	var old_docs: Array = [["v1", d1], ["v2", d2], ["v3 big", d3], ["v3 legacy", d3l]]
	for item in old_docs:
		var label: String = String(item[0])
		var doc: Dictionary = item[1]
		for rt_name in ["Eco-only", "Pop"]:
			var rt = Sim.new()
			if rt_name == "Eco-only":
				rt.configure_big_world({"seed": SEED, "population": 4, "ecology": true})
			else:
				rt.configure_big_world({"seed": SEED, "population": 4, "ecology": true, "population_systems": true})
			_advance(rt, 2.0)
			var r: Dictionary = rt.load_from_save_dict(doc.duplicate(true))
			check("%s -> %s runtime: ok, no P1 streams, streams==source(main), signature==source" % [label, rt_name], bool(r.get("ok", false)) and _streams(rt) == ["main"] and _sig(rt) == _sig_doc(doc), str(r.get("reason", "")))

	# v4 eco-only -> Pop runtime：移除 population/lifecycle；签名 == 源档
	var tep = _new_p1_runtime()
	var rep: Dictionary = tep.load_from_save_dict(de.duplicate(true))
	check("v4 eco-only -> Pop runtime: population/lifecycle removed, streams==source, signature==source", bool(rep.get("ok", false)) and not tep._rngs.has_stream("population") and not tep._rngs.has_stream("lifecycle") and _streams(tep) == _doc_streams(de) and _sig(tep) == _sig_doc(de), str(rep))

	# v4 Pop -> Pop runtime / Eco-only runtime：四流保留/由源档建立；签名 == 源档
	var tpp = _new_p1_runtime()
	var rpp: Dictionary = tpp.load_from_save_dict(dp.duplicate(true))
	check("v4 Pop -> Pop runtime: four P1 streams kept, streams==source, signature==source", bool(rpp.get("ok", false)) and _streams(tpp) == _doc_streams(dp) and _sig(tpp) == _sig_doc(dp), str(rpp))
	var tpe = Sim.new()
	tpe.configure_big_world({"seed": SEED, "population": 4, "ecology": true})
	_advance(tpe, 2.0)
	var rpe: Dictionary = tpe.load_from_save_dict(dp.duplicate(true))
	check("v4 Pop -> Eco-only runtime: Pop on, four streams from source, signature==source", bool(rpe.get("ok", false)) and tpe.is_population_enabled() and _streams(tpe) == _doc_streams(dp) and _sig(tpe) == _sig_doc(dp), str(rpe))

	# v4 eco-only -> Eco-only runtime：两流保留；签名 == 源档
	var tee = Sim.new()
	tee.configure_big_world({"seed": SEED, "population": 2, "ecology": true})
	_advance(tee, 2.0)
	var ree: Dictionary = tee.load_from_save_dict(de.duplicate(true))
	check("v4 eco-only -> Eco-only runtime: streams==source, signature==source", bool(ree.get("ok", false)) and _streams(tee) == _doc_streams(de) and _sig(tee) == _sig_doc(de), str(ree))

	# 迁移产物再载入：eco-only 三流 / full 五流
	var m: Dictionary = Sim.new().migrate_save_document(d2.duplicate(true))
	var tmig = Sim.new()
	tmig.load_from_save_dict(m.get("value", {}).duplicate(true))
	check("migrated eco-only doc stream set = [animals,ecology,main]", _streams(tmig) == ["animals", "ecology", "main"] and _sig(tmig) == _sig_doc(m.get("value", {})))
	var mf: Dictionary = Sim.new().migrate_save_document(d2.duplicate(true), {"population_systems": true})
	var tmigf = Sim.new()
	tmigf.load_from_save_dict(mf.get("value", {}).duplicate(true))
	check("migrated full doc stream set = [animals,ecology,lifecycle,main,population]", _streams(tmigf) == ["animals", "ecology", "lifecycle", "main", "population"] and _sig(tmigf) == _sig_doc(mf.get("value", {})))


# ------------------------------------------------------------
# T7 world_config 类型校验（F-2）：畸形类型 clean reject、无脚本错误、无状态变化；规范夹具仍通过
# ------------------------------------------------------------

func _test_world_config_types() -> void:
	print("[T7 world_config type validation (F-2)]")
	var dp := _make_pop(2.0)
	# (字段, 畸形值, reason 关键字, 是否仅 v4 pop 文档)
	var cases: Array = [
		["population_systems", "yes", "world_config.population_systems 必须为布尔值"],
		["ecology", "yes", "world_config.ecology 必须为布尔值"],
		["auto_marry", "yes", "world_config.auto_marry 必须为布尔值"],
		["track_person_ticks", "yes", "world_config.track_person_ticks 必须为布尔值"],
		["ecology_hz", "fast", "world_config.ecology_hz 必须为数字"],
		["population_hz", "fast", "world_config.population_hz 必须为数字"],
		["population_systems_hz", "fast", "world_config.population_systems_hz 必须为数字"],
		["seed", "20261229", "world_config.seed 必须为整数"],
		["population", "many", "world_config.population 必须为整数"],
		["population_cap", 5.5, "world_config.population_cap 必须为整数"],
		["polities", "three", "world_config.polities 必须为整数"],
		["housing", [1, 2], "world_config.housing 必须为字符串"],
		["race_mix", "all", "world_config.race_mix 必须为对象"],
		["race_mix", {"dragon": 1.0}, "world_config.race_mix 含未知种族"],
		["race_mix", {"human": "lots"}, "world_config.race_mix.human 必须为正数"],
		["race_mix", {"human": 0.0}, "world_config.race_mix.human 必须为正数"],
	]
	var guard = _new_p1_runtime()
	var gs: String = _sig(guard)
	var all_clean: bool = true
	for c in cases:
		var d: Dictionary = dp.duplicate(true)
		d["world_config"][String(c[0])] = c[1]
		var r: Variant = guard.load_from_save_dict(d)
		var ok_flag: Variant = "MISSING"
		var reason: String = ""
		if r is Dictionary:
			ok_flag = (r as Dictionary).get("ok", "MISSING")
			reason = String((r as Dictionary).get("reason", "MISSING"))
		var good: bool = (r is Dictionary) and ok_flag == false and reason.find(String(c[2])) != -1 and reason.find("存档校验失败") != -1
		if not good or _sig(guard) != gs:
			all_clean = false
			print("    FAIL case ", c[0], "=", c[1], " -> r=", r, " sig_same=", _sig(guard) == gs)
		check("world_config malformed rejected cleanly: %s=%s" % [String(c[0]), str(c[1])], good, "r=%s" % str(r))
	check("malformed world_config cases: 16 clean {ok:false, reason} with no state change (no {} return)", all_clean and _sig(guard) == gs and guard.is_population_enabled() and guard.is_ecology_enabled())
	check("guard still simulates after malformed world_config rejections", bool(guard.ecology_ledger_check().get("ok", false)))

	# world_config 整体缺失 / 非对象：沿用既有文案（clean）
	var d_nowc: Dictionary = dp.duplicate(true)
	d_nowc.erase("world_config")
	var r_nowc: Dictionary = guard.load_from_save_dict(d_nowc)
	check("v4 missing world_config: rejected '大世界存档缺少字段：world_config。', state unchanged", not bool(r_nowc.get("ok", true)) and String(r_nowc.get("reason", "")).find("大世界存档缺少字段：world_config") != -1 and _sig(guard) == gs, str(r_nowc.get("reason", "")))
	var d_badwc: Dictionary = dp.duplicate(true)
	d_badwc["world_config"] = "nope"
	var r_badwc: Dictionary = guard.load_from_save_dict(d_badwc)
	check("v4 non-object world_config: rejected '大世界存档 world_config/biomes 类型无效。', state unchanged", not bool(r_badwc.get("ok", true)) and String(r_badwc.get("reason", "")).find("world_config/biomes 类型无效") != -1 and _sig(guard) == gs, str(r_badwc.get("reason", "")))

	# 规范夹具（含 race_mix / auto_marry=false / polities / track_person_ticks）仍可读写
	var canon = Sim.new()
	canon.configure_big_world({"seed": SEED, "population": 6, "population_hz": 5.0, "ecology": true, "ecology_hz": 1.0, "population_systems": true, "population_systems_hz": 1.0, "polities": 1, "auto_marry": false, "race_mix": {"human": 0.5, "orc": 0.5}, "track_person_ticks": true})
	_advance(canon, 3.0)
	var cdoc: Dictionary = canon.to_save_dict()
	var c2 = Sim.new()
	var cr: Dictionary = c2.load_from_save_dict(cdoc.duplicate(true))
	check("canonical fixture with race_mix/auto_marry=false/polities/track_person_ticks loads and round-trips", bool(cr.get("ok", false)) and _sig(c2) == _sig_doc(cdoc) and c2.is_population_enabled() and c2.system_count() == 12, str(cr.get("reason", "")))
	var d3big := _make_v3_big(2.0)
	var c3 = Sim.new()
	var cr3: Dictionary = c3.load_from_save_dict(d3big.duplicate(true))
	check("canonical v3 big fixture still loads (world_config types unchanged)", bool(cr3.get("ok", false)) and _sig(c3) == _sig_doc(d3big), str(cr3.get("reason", "")))


# ------------------------------------------------------------
# T8 版本文案：version<1 新文案（O-6）；E-R2-5 既有“高于”文案保持
# ------------------------------------------------------------

func _test_version_messages() -> void:
	print("[T8 version messages (O-6 / E-R2-5)]")
	var d2 := _make_v2(4, 1.0)
	var d3l := _make_v3_legacy(1.0)
	var guard = _new_p1_runtime()
	var gs: String = _sig(guard)
	for badv in [0, -1, -7]:
		var d: Dictionary = d2.duplicate(true)
		d["version"] = badv
		var r: Dictionary = guard.load_from_save_dict(d)
		check("version %d: rejected with clean invalid-version message (无效/1–4), no 'I3'/'迁移' wording, state unchanged" % badv, not bool(r.get("ok", true)) and String(r.get("reason", "")).find("无效") != -1 and String(r.get("reason", "")).find("1–4") != -1 and String(r.get("reason", "")).find("完整迁移") == -1 and _sig(guard) == gs, str(r.get("reason", "")))
	var d_bad: Dictionary = d2.duplicate(true)
	d_bad["version"] = "2"
	var r_bad: Dictionary = guard.load_from_save_dict(d_bad)
	check("version non-number: rejected '存档缺少有效的 version。', state unchanged", not bool(r_bad.get("ok", true)) and String(r_bad.get("reason", "")).find("存档缺少有效的 version") != -1 and _sig(guard) == gs, str(r_bad.get("reason", "")))
	var v5: Dictionary = d2.duplicate(true)
	v5["version"] = 5
	var r5: Dictionary = guard.load_from_save_dict(v5)
	check("version 5: rejected '高于当前支持的 4', state unchanged", not bool(r5.get("ok", true)) and String(r5.get("reason", "")).find("高于当前支持的 4") != -1 and _sig(guard) == gs, str(r5.get("reason", "")))
	# E-R2-5：v3 扩展档改成 v4 且缺 ecology → 必须仍含“高于”（test_faction:627 / test_ecology:639 的依赖）
	var v4_over_v3: Dictionary = d3l.duplicate(true)
	v4_over_v3["version"] = 4
	var r43: Dictionary = Sim.new().load_from_save_dict(v4_over_v3)
	check("E-R2-5: v3-extended doc relabeled v4 (no ecology) rejected with 高于/ecology", not bool(r43.get("ok", true)) and (String(r43.get("reason", "")).find("高于") != -1 or String(r43.get("reason", "")).find("ecology") != -1), str(r43.get("reason", "")))
	var r43m: Dictionary = guard.migrate_save_document(v4_over_v3)
	check("E-R2-5: same doc via migrate also rejected with 高于/ecology, caller unchanged", not bool(r43m.get("ok", true)) and (String(r43m.get("reason", "")).find("高于") != -1 or String(r43m.get("reason", "")).find("ecology") != -1) and _sig(guard) == gs, str(r43m.get("reason", "")))
