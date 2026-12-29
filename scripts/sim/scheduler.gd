extends RefCounted
## 多速率确定性调度器（P0-Core A3）。
##
## 目标：让系统/区域按各自频率注册并确定性执行；同时保持 v1 的
## `Sim.simulate(dt)` 语义不变——v1 核心系统全部以 hz=0（每次调用都执行、
## 直接把 dt 传给回调）注册，顺序与重构前逐行一致。
##
## 核心概念：
##   - 系统条目：{id, hz, order, callback, acc, ticks, seq}
##     - hz == 0：连续系统，每次 advance/step_once 调用 callback(dt)。
##       v1 兼容路径；P1 可在迁移期继续使用。
##     - hz > 0：定频系统，累积 scaled dt；每满 1/hz 秒调用一次
##       callback(1.0/hz)。适合个体需求（1–5 Hz）、生产/搬运（约 1 Hz）、
##       生态（分钟/小时按 hz 很小，或由 P1 自行按游戏时间换算）。
##   - 确定性顺序：一次 advance/step_once 内，系统按 (order 升序, 注册序号升序)
##     依次执行；每个系统在本步内把自己应触发的 tick 连续执行完，再轮到下一个。
##     同 order 时先注册者先执行；unregister 后重新注册会获得新序号、排在同 order 的后面。
##     注册/注销发生在回调执行期间时，新注册/注销从下一次 advance 起生效；
##     本次 advance 的待执行列表在开始时做快照。
##   - 暂停/加速：paused 时 advance 不产生任何 tick；speed 只缩放 advance 的
##     实时 dt（effective = real_dt * speed）。step_once(base_dt) 无视暂停与
##     speed，推进恰好 base_dt 的模拟时间（用于暂停时单步/调试）。
##   - 累积器边界：触发条件为 acc + EPS >= period，触发后 acc -= period，
##     接近 0 的负值归零（EPS=1e-9）；单次 advance 每系统最多执行
##     MAX_TICKS_PER_CALL 个 tick，剩余累积器留到后续调用（防止 hz 极大/卡顿
##     时死循环）。相同调用序列（同 dt 序列、同注册/操作顺序）逐 tick 结果一致。
##   - 存档：Sim 保存 paused/speed 与每个系统的 acc/ticks；回调函数本身是运行时代码，
##     读档后需由启动代码重新注册系统（id 对齐后恢复累积器）。
##
## 约定：P0 不预置任何 P1 行为；本调度器只是接口与确定性底座。

const Cfg = preload("res://scripts/sim/constants.gd")
const EPS := 1e-9
const MAX_TICKS_PER_CALL := 4096

var _systems: Array[Dictionary] = []
var _by_id: Dictionary = {}
var _seq: int = 0
var _paused: bool = false
var _speed: float = 1.0


## 注册一个系统。hz=0 表示连续（每次调用都执行）；hz>0 表示定频。
## order 越小越先执行；重复 id、空 id、空 Callable、负 hz 会被拒绝。
func register(id: String, hz: float, callback: Callable, order: int = 0) -> bool:
	if id == "" or _by_id.has(id):
		return false
	if not callback.is_valid():
		return false
	if is_nan(hz) or hz < 0.0:
		return false
	_seq += 1
	var entry: Dictionary = {
		"id": id,
		"hz": hz,
		"order": order,
		"callback": callback,
		"acc": 0.0,
		"ticks": 0,
		"seq": _seq,
	}
	_systems.append(entry)
	_by_id[id] = entry
	_sort_systems()
	return true


func unregister(id: String) -> bool:
	if not _by_id.has(id):
		return false
	_by_id.erase(id)
	for i in range(_systems.size() - 1, -1, -1):
		if String(_systems[i]["id"]) == id:
			_systems.remove_at(i)
	return true


func has_system(id: String) -> bool:
	return _by_id.has(id)


func system_count() -> int:
	return _systems.size()


func clear() -> void:
	_systems.clear()
	_by_id.clear()
	_seq = 0


## 返回系统列表（按执行顺序；副本，用于检查/调试）。
func get_systems() -> Array:
	var out: Array = []
	for s in _systems:
		out.append({
			"id": s["id"],
			"hz": s["hz"],
			"order": s["order"],
			"ticks": s["ticks"],
			"acc": s["acc"],
		})
	return out


func get_system_info(id: String) -> Dictionary:
	for s in get_systems():
		if String(s["id"]) == id:
			return s
	return {}


func get_accumulator(id: String) -> float:
	if not _by_id.has(id):
		return 0.0
	return float(_by_id[id]["acc"])


func set_accumulator(id: String, acc: float) -> bool:
	if not _by_id.has(id):
		return false
	_by_id[id]["acc"] = maxf(0.0, acc)
	return true


## 清零所有系统累积器与 tick 计数（不改变注册、暂停、速度）。
func reset_accumulators() -> void:
	for s in _systems:
		s["acc"] = 0.0
		s["ticks"] = 0


func set_paused(value: bool) -> void:
	_paused = value


func is_paused() -> bool:
	return _paused


func set_speed(mult: float) -> bool:
	if is_nan(mult) or is_inf(mult) or mult <= 0.0:
		return false
	_speed = mult
	return true


func get_speed() -> float:
	return _speed


## 导出调度状态供存档：paused/speed 与每个已注册系统（id/acc/ticks）。
## 回调本身是运行时代码，不进入存档。
func export_state() -> Dictionary:
	var systems_out: Array = []
	for s in _systems:
		systems_out.append({"id": s["id"], "acc": s["acc"], "ticks": s["ticks"]})
	return {"paused": _paused, "speed": _speed, "systems": systems_out}


## 恢复调度状态：匹配 id 的系统恢复 acc/ticks；存档里没有的现有系统清零；
## 存档里多出但当前未注册的系统被忽略（需由启动代码重新注册）。不修改注册表。
func import_state(state: Dictionary) -> void:
	if state.has("paused"):
		_paused = bool(state["paused"])
	if state.has("speed"):
		var sp: Variant = state["speed"]
		if (typeof(sp) == TYPE_INT or typeof(sp) == TYPE_FLOAT) and float(sp) > 0.0 and not is_nan(float(sp)) and not is_inf(float(sp)):
			_speed = float(sp)
	var saved: Dictionary = {}
	var systems_v: Variant = state.get("systems", [])
	if systems_v is Array:
		for e in systems_v:
			if e is Dictionary and e.has("id"):
				saved[String(e["id"])] = e
	for s in _systems:
		var id: String = String(s["id"])
		if saved.has(id):
			var e2: Dictionary = saved[id]
			s["acc"] = maxf(0.0, float(e2.get("acc", 0.0)))
			s["ticks"] = int(e2.get("ticks", 0))
		else:
			s["acc"] = 0.0
			s["ticks"] = 0


## 按实时 dt 推进调度：暂停时不执行；否则 effective_dt = real_dt * speed。
func advance(real_dt: float) -> void:
	if _paused:
		return
	if is_nan(real_dt) or is_inf(real_dt) or real_dt < 0.0:
		return
	_run(real_dt * _speed)


## 单步：无视暂停与 speed，精确推进 base_dt 的模拟时间。
func step_once(base_dt: float = Cfg.SIM_STEP) -> void:
	if is_nan(base_dt) or is_inf(base_dt) or base_dt < 0.0:
		return
	_run(base_dt)


func _sort_systems() -> void:
	_systems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["order"]) != int(b["order"]):
			return int(a["order"]) < int(b["order"])
		return int(a["seq"]) < int(b["seq"])
	)


func _run(sim_dt: float) -> void:
	# 先快照本次待执行的系统（回调内注册/注销从下一次调用生效）。
	var snapshot: Array = _systems.duplicate()
	for s in snapshot:
		var hz: float = float(s["hz"])
		if hz <= 0.0:
			var cb: Callable = s["callback"]
			s["ticks"] = int(s["ticks"]) + 1
			cb.call(sim_dt)
			continue
		var period: float = 1.0 / hz
		var acc: float = float(s["acc"]) + sim_dt
		var fired: int = 0
		while acc + EPS >= period and fired < MAX_TICKS_PER_CALL:
			acc -= period
			if acc < 0.0 and acc > -EPS:
				acc = 0.0
			s["ticks"] = int(s["ticks"]) + 1
			fired += 1
			var cb2: Callable = s["callback"]
			cb2.call(period)
		s["acc"] = acc
