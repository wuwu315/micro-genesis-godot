extends RefCounted
## 确定性 RNG 流派发器（P0-Core A4）。
##
## 设计：
##   - "main" 流直接复用 Sim.rng（同对象），保持 v1 的 `sim.rng` 兼容与测试写法；
##     v1 的闲逛目标/迁入/造人随机仍走 main 流，行为不变。
##   - 其他系统通过 sim.rng_stream("population"/"ecology"/...) 获取自己的独立
##     RandomNumberGenerator；流之间互不消耗，便于确定性复现和 P1 分频。
##   - 种子：Sim.set_seed(base) 设置基种子并重播所有已存在流的种子：
##       main 流seed = base；其他流 = (base + stable_hash(stream_name)) & 0x7FFFFFFF。
##     直接写 sim.rng.seed = X（v1 兼容写法）只改 main 流；如需全系统复现请用 set_seed。
##   - 保存：to_dict() 记录 base_seed 与每个流的 seed/state（字符串，避免 JSON 精度丢失）；
##     from_dict() 恢复 seed/state，未在存档中的现有流按基种子重新派生。
##
## 约定：模拟层禁止使用全局随机（randi()/randf() 等），统一从本模块取流。

const Hashing = preload("res://scripts/sim/hash.gd")
const MAIN := "main"

var _streams: Dictionary = {}
var _base_seed: int = 0


func _init(main_rng: RandomNumberGenerator = null) -> void:
	if main_rng == null:
		main_rng = RandomNumberGenerator.new()
		main_rng.randomize()
	_streams[MAIN] = main_rng
	_base_seed = int(main_rng.seed)


func _derive_seed(stream_name: String) -> int:
	if stream_name == MAIN:
		return _base_seed
	return (_base_seed + Hashing.hash_string(stream_name)) & 0x7FFFFFFF


func get_seed() -> int:
	return _base_seed


func set_seed(base: int) -> void:
	_base_seed = base
	for n in _streams.keys():
		var r: RandomNumberGenerator = _streams[n]
		r.seed = _derive_seed(String(n))


func set_stream_seed(stream_name: String, value: int) -> void:
	stream(stream_name).seed = value


## 取得/创建命名流。main 流返回 Sim.rng 本体。
func stream(stream_name: String) -> RandomNumberGenerator:
	if not _streams.has(stream_name):
		var r := RandomNumberGenerator.new()
		r.seed = _derive_seed(stream_name)
		_streams[stream_name] = r
	return _streams[stream_name]


func has_stream(stream_name: String) -> bool:
	return _streams.has(stream_name)


## 移除一个非 main 命名流（读入未启用 P1-Pop 的旧档时清掉 Pop 专用流，保持存档签名一致）。
func remove_stream(stream_name: String) -> void:
	if stream_name == MAIN:
		return
	_streams.erase(stream_name)


func stream_names() -> Array:
	var names: Array = _streams.keys()
	names.sort()
	return names


## 导出状态：{"base_seed": "..", "streams": {name: {"seed": "..", "state": ".."}}}。
func to_dict() -> Dictionary:
	var streams_out: Dictionary = {}
	for n in stream_names():
		var r: RandomNumberGenerator = _streams[n]
		streams_out[String(n)] = {"seed": str(r.seed), "state": str(r.state)}
	return {"base_seed": str(_base_seed), "streams": streams_out}


## 从存档恢复。返回是否成功；校验失败不会修改当前状态。
func from_dict(data: Dictionary) -> bool:
	if not data.has("base_seed") or not data.has("streams"):
		return false
	if not (data["streams"] is Dictionary):
		return false
	var parsed_base: int = _parse_int(data["base_seed"])
	var parsed_streams: Dictionary = {}
	var streams_v: Dictionary = data["streams"]
	for n in streams_v.keys():
		var s: Variant = streams_v[n]
		if not (s is Dictionary) or not s.has("seed") or not s.has("state"):
			return false
		if typeof(n) != TYPE_STRING:
			return false
		parsed_streams[String(n)] = {"seed": _parse_int(s["seed"]), "state": _parse_int(s["state"])}
	# 校验全部通过后再应用
	_base_seed = parsed_base
	for n2 in _streams.keys():
		if not parsed_streams.has(n2):
			var r: RandomNumberGenerator = _streams[n2]
			r.seed = _derive_seed(String(n2))
	for n3 in parsed_streams.keys():
		var r3: RandomNumberGenerator = stream(String(n3))
		r3.seed = int(parsed_streams[n3]["seed"])
		r3.state = int(parsed_streams[n3]["state"])
	return true


static func _parse_int(v: Variant) -> int:
	if v is String:
		return String(v).to_int()
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return int(v)
	return 0
