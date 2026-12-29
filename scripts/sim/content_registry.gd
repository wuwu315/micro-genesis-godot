extends RefCounted
## 内容注册表：从 data/*.json 加载并校验当前 v1 内容定义，供 Sim 门面导出。
##
## 数据集（每个文件都带 "version": 1）：
##   - data/tech.json      {"order": [id...], "defs": {id: {name, era, icon, cost, time, prereqs, effect}}}
##   - data/eras.json      {"names": {"1": "..."}, "defs": {"1": {name, kicker, image, tagline}}}
##   - data/tools.json     {"ids": [id...], "terrain_tools": [id...]}
##   - data/terrain.json   {"defs": {id: {name, verb, walk_cost, buildable}}}
##   - data/buildings.json {"kinds": [id...], "defs": {id: {name, cost}}}
##   - data/names.json     {"names": ["..."]}
##
## 约定：
##   - 稳定 ID 不变：科技 gathering/carpentry/storage/farming/writing/machinery/law，
##     时代 1–3，地形 grass/forest/water/mountain，建筑 house/storehouse/tower/mine。
##   - 新增内容优先改数据；核心逻辑通过本模块的访问器/字典读取，不把清单散落回代码。
##   - 加载失败会记录可读错误（缺失文件、JSON 语法、字段类型、引用/循环/缺项），
##     reload_all() 返回 {ok, errors}；ensure_loaded() 幂等。
##   - 本模块不依赖 Sim（避免循环依赖）；Sim 负责把定义的兼容镜像导出为
##     Sim.TECH_DEFS / Sim.ERA_NAMES 等。

const DATA_DIR := "res://data/"
const SCHEMA_VERSION := 1
const REQUIRED_TERRAINS := ["grass", "forest", "water", "mountain"]
const REQUIRED_BUILDINGS := ["house", "storehouse", "tower", "mine"]

static var _loaded := false
static var _errors: Array[String] = []

static var TECH_ORDER: Array = []
static var TECH_DEFS: Dictionary = {}
static var ERA_NAMES: Dictionary = {}
static var ERA_DEFS: Dictionary = {}
static var TOOL_IDS: Array = []
static var TERRAIN_TOOLS: Array = []
static var TERRAIN_DEFS: Dictionary = {}
static var BUILDING_KINDS: Array = []
static var BUILDING_DEFS: Dictionary = {}
static var NAMES: Array = []


# ------------------------------------------------------------
# 加载入口
# ------------------------------------------------------------

static func ensure_loaded() -> bool:
	if not _loaded:
		reload_all()
	return _errors.is_empty()


static func is_loaded() -> bool:
	return _loaded


static func get_errors() -> Array[String]:
	return _errors.duplicate()


## 重新读取全部内容文件（函数名用 reload_all 避免与 GDScript 内置 Script.reload 冲突）。返回 {"ok": bool, "errors": Array[String]}；幂等。
static func reload_all() -> Dictionary:
	_errors.clear()
	_loaded = true
	TECH_ORDER = []
	TECH_DEFS = {}
	ERA_NAMES = {}
	ERA_DEFS = {}
	TOOL_IDS = []
	TERRAIN_TOOLS = []
	TERRAIN_DEFS = {}
	BUILDING_KINDS = []
	BUILDING_DEFS = {}
	NAMES = []

	var raw_tech: Variant = _read_json("tech.json")
	if raw_tech != null:
		var r: Dictionary = _normalize_tech(raw_tech)
		_add_prefixed("tech.json", r["errors"])
		if bool(r["ok"]):
			TECH_ORDER = r["value"]["order"]
			TECH_DEFS = r["value"]["defs"]

	var raw_eras: Variant = _read_json("eras.json")
	if raw_eras != null:
		var r2: Dictionary = _normalize_eras(raw_eras)
		_add_prefixed("eras.json", r2["errors"])
		if bool(r2["ok"]):
			ERA_NAMES = r2["value"]["names"]
			ERA_DEFS = r2["value"]["defs"]

	var raw_tools: Variant = _read_json("tools.json")
	if raw_tools != null:
		var r3: Dictionary = _normalize_tools(raw_tools)
		_add_prefixed("tools.json", r3["errors"])
		if bool(r3["ok"]):
			TOOL_IDS = r3["value"]["ids"]
			TERRAIN_TOOLS = r3["value"]["terrain_tools"]

	var raw_terrain: Variant = _read_json("terrain.json")
	if raw_terrain != null:
		var r4: Dictionary = _normalize_terrain(raw_terrain)
		_add_prefixed("terrain.json", r4["errors"])
		if bool(r4["ok"]):
			TERRAIN_DEFS = r4["value"]["defs"]

	var raw_buildings: Variant = _read_json("buildings.json")
	if raw_buildings != null:
		var r5: Dictionary = _normalize_buildings(raw_buildings)
		_add_prefixed("buildings.json", r5["errors"])
		if bool(r5["ok"]):
			BUILDING_KINDS = r5["value"]["kinds"]
			BUILDING_DEFS = r5["value"]["defs"]

	var raw_names: Variant = _read_json("names.json")
	if raw_names != null:
		var r6: Dictionary = _normalize_names(raw_names)
		_add_prefixed("names.json", r6["errors"])
		if bool(r6["ok"]):
			NAMES = r6["value"]["names"]

	_validate_cross_refs()
	return {"ok": _errors.is_empty(), "errors": _errors.duplicate()}


## 校验任意数据（不会修改当前已加载内容），供测试/工具使用。
## 返回 {"ok": bool, "errors": Array[String], "value": 规范化结果}。
static func validate_dataset(kind: String, data: Variant) -> Dictionary:
	var r: Dictionary
	match kind:
		"tech":
			r = _normalize_tech(data)
		"eras":
			r = _normalize_eras(data)
		"tools":
			r = _normalize_tools(data)
		"terrain":
			r = _normalize_terrain(data)
		"buildings":
			r = _normalize_buildings(data)
		"names":
			r = _normalize_names(data)
		_:
			return {"ok": false, "errors": ["未知的数据集类型：%s" % kind], "value": {}}
	return {"ok": bool(r["ok"]), "errors": r["errors"], "value": r.get("value", {})}


# ------------------------------------------------------------
# 访问器（核心逻辑只读这里，不复制清单）
# ------------------------------------------------------------

static func tech_def(id: String) -> Dictionary:
	return TECH_DEFS.get(id, {})


static func building_def(kind: String) -> Dictionary:
	return BUILDING_DEFS.get(kind, {})


static func building_cost(kind: String) -> int:
	var d: Dictionary = BUILDING_DEFS.get(kind, {})
	return int(d.get("cost", 0))


## 未知类型回退为「房屋」，保持 v1  `_kind_name` 的默认行为。
static func building_name(kind: String) -> String:
	var d: Dictionary = BUILDING_DEFS.get(kind, {})
	return String(d.get("name", "房屋")) if not d.is_empty() else "房屋"


static func terrain_def(terrain: String) -> Dictionary:
	return TERRAIN_DEFS.get(terrain, {})


static func terrain_name(terrain: String) -> String:
	var d: Dictionary = TERRAIN_DEFS.get(terrain, {})
	return String(d.get("name", terrain))


static func terrain_verb(terrain: String) -> String:
	var d: Dictionary = TERRAIN_DEFS.get(terrain, {})
	return String(d.get("verb", "覆盖"))


static func terrain_walk_cost(terrain: String) -> float:
	var d: Dictionary = TERRAIN_DEFS.get(terrain, {})
	return float(d.get("walk_cost", 1.0))


# ------------------------------------------------------------
# 文件读取
# ------------------------------------------------------------

static func _read_json(file_name: String) -> Variant:
	var path := DATA_DIR + file_name
	if not FileAccess.file_exists(path):
		_errors.append("data/%s: 文件不存在" % file_name)
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_errors.append("data/%s: 无法读取（%s）" % [file_name, error_string(FileAccess.get_open_error())])
		return null
	var text := file.get_as_text()
	file.close()
	if text.strip_edges() == "":
		_errors.append("data/%s: 文件为空" % file_name)
		return null
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		_errors.append("data/%s: JSON 解析失败（第 %d 行：%s）" % [file_name, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


static func _add_prefixed(file_name: String, errors: Array) -> void:
	for e in errors:
		_errors.append("data/%s: %s" % [file_name, str(e)])


static func _validate_cross_refs() -> void:
	if not ERA_NAMES.is_empty():
		for id in TECH_ORDER:
			if not TECH_DEFS.has(id):
				continue
			var era: int = int(TECH_DEFS[id]["era"])
			if era > ERA_NAMES.size():
				_errors.append("data/tech.json: 科技 %s 的 era=%d 超出 eras.json 定义的 %d 个时代" % [String(id), era, ERA_NAMES.size()])
	for tool in TERRAIN_TOOLS:
		if not TERRAIN_DEFS.has(tool):
			_errors.append("data/tools.json: terrain_tools 中的 %s 在 terrain.json 中没有定义" % String(tool))
	if not ERA_DEFS.is_empty() and ERA_NAMES.size() != ERA_DEFS.size():
		_errors.append("data/eras.json: names 与 defs 的时代数量不一致")


# ------------------------------------------------------------
# 通用校验辅助
# ------------------------------------------------------------

static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _is_int_like(v: Variant) -> bool:
	return _is_number(v) and is_equal_approx(float(v), floor(float(v)))


static func _check_version(data: Dictionary, kind: String, errors: Array[String]) -> void:
	if not data.has("version"):
		errors.append("%s 缺少 version" % kind)
		return
	var v: Variant = data["version"]
	if not _is_int_like(v) or int(v) != SCHEMA_VERSION:
		errors.append("%s.version 必须为 %d（当前支持的格式版本）" % [kind, SCHEMA_VERSION])


static func _epoch_key(v: Variant) -> int:
	if v is String and String(v).is_valid_int():
		return int(v)
	if _is_int_like(v):
		return int(v)
	return -1


# ------------------------------------------------------------
# tech.json
# ------------------------------------------------------------

static func _normalize_tech(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["tech 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "tech", errors)

	var order_out: Array = []
	var order_v: Variant = d.get("order")
	if not (order_v is Array):
		errors.append("tech.order 必须是数组")
	else:
		var seen: Dictionary = {}
		for item in order_v:
			if not (item is String) or String(item) == "":
				errors.append("tech.order 只能包含非空字符串")
				continue
			if seen.has(item):
				errors.append("tech.order 中 id 重复：%s" % String(item))
				continue
			seen[item] = true
			order_out.append(String(item))

	var defs_out: Dictionary = {}
	var defs_v: Variant = d.get("defs")
	if not (defs_v is Dictionary):
		errors.append("tech.defs 必须是对象")
	else:
		var defs_in: Dictionary = defs_v
		for id in order_out:
			if not defs_in.has(id):
				errors.append("tech.defs 缺少 order 中的科技：%s" % String(id))
		for id in defs_in.keys():
			if not order_out.has(id):
				errors.append("tech.defs 中的科技 %s 未列入 order" % String(id))

		for id in order_out:
			if not defs_in.has(id):
				continue
			var def_v: Variant = defs_in[id]
			if not (def_v is Dictionary):
				errors.append("tech.defs.%s 必须是对象" % String(id))
				continue
			var def: Dictionary = def_v
			var out: Dictionary = def.duplicate(true)
			for key in ["name", "icon", "effect"]:
				if not def.has(key) or not (def[key] is String) or String(def[key]) == "":
					errors.append("tech.defs.%s.%s 必须是非空字符串" % [String(id), key])
				else:
					out[key] = String(def[key])
			if not def.has("era") or not _is_int_like(def.get("era", null)) or int(def.get("era", 0)) < 1:
				errors.append("tech.defs.%s.era 必须是 ≥1 的整数" % String(id))
			else:
				out["era"] = int(def["era"])
			if not def.has("cost") or not _is_int_like(def.get("cost", null)) or int(def.get("cost", 0)) < 0:
				errors.append("tech.defs.%s.cost 必须是 ≥0 的整数" % String(id))
			else:
				out["cost"] = int(def["cost"])
			if not def.has("time") or not _is_number(def.get("time", null)) or float(def.get("time", 0.0)) <= 0.0:
				errors.append("tech.defs.%s.time 必须是正数" % String(id))
			else:
				out["time"] = float(def["time"])
			var prereq_v: Variant = def.get("prereqs")
			if not (prereq_v is Array):
				errors.append("tech.defs.%s.prereqs 必须是数组" % String(id))
			else:
				var pre_out: Array = []
				for pre in prereq_v:
					if not (pre is String) or not defs_in.has(pre):
						errors.append("tech.defs.%s.prereqs 引用了未知科技：%s" % [String(id), str(pre)])
						continue
					if String(pre) == String(id):
						errors.append("tech.defs.%s.prereqs 不能引用自身" % String(id))
						continue
					pre_out.append(String(pre))
				out["prereqs"] = pre_out
			defs_out[id] = out

		# 前置依赖环检测
		if not defs_in.is_empty():
			var state: Dictionary = {}
			for id in defs_in.keys():
				_visit_prereq(String(id), defs_in, state, errors)

	return {"ok": errors.is_empty(), "errors": errors, "value": {"order": order_out, "defs": defs_out}}


static func _visit_prereq(id: String, defs_in: Dictionary, state: Dictionary, errors: Array[String]) -> void:
	var st: int = int(state.get(id, 0))
	if st == 2:
		return
	if st == 1:
		errors.append("tech.defs 存在循环前置依赖（涉及 %s）" % id)
		return
	state[id] = 1
	var def_v: Variant = defs_in.get(id, {})
	if def_v is Dictionary:
		var pre_v: Variant = def_v.get("prereqs", [])
		if pre_v is Array:
			for pre in pre_v:
				if pre is String and defs_in.has(pre):
					_visit_prereq(String(pre), defs_in, state, errors)
	state[id] = 2


# ------------------------------------------------------------
# eras.json
# ------------------------------------------------------------

static func _normalize_eras(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["eras 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "eras", errors)

	var names_out: Dictionary = {}
	var names_v: Variant = d.get("names")
	if not (names_v is Dictionary):
		errors.append("eras.names 必须是对象")
	else:
		for k in names_v.keys():
			var ek: int = _epoch_key(k)
			if ek < 1:
				errors.append("eras.names 的键必须为正整数：%s" % str(k))
				continue
			if names_out.has(ek):
				errors.append("eras.names 存在重复时代编号：%d" % ek)
				continue
			var v: Variant = names_v[k]
			if not (v is String) or String(v) == "":
				errors.append("eras.names.%d 必须是非空字符串" % ek)
				continue
			names_out[ek] = String(v)

	var defs_out: Dictionary = {}
	var defs_v: Variant = d.get("defs")
	if not (defs_v is Dictionary):
		errors.append("eras.defs 必须是对象")
	else:
		for k in defs_v.keys():
			var ek2: int = _epoch_key(k)
			if ek2 < 1:
				errors.append("eras.defs 的键必须为正整数：%s" % str(k))
				continue
			var def_v: Variant = defs_v[k]
			if not (def_v is Dictionary):
				errors.append("eras.defs.%d 必须是对象" % ek2)
				continue
			var def: Dictionary = def_v
			var out: Dictionary = def.duplicate(true)
			for key in ["name", "kicker", "image", "tagline"]:
				if not def.has(key) or not (def[key] is String) or String(def[key]) == "":
					errors.append("eras.defs.%d.%s 必须是非空字符串" % [ek2, key])
				else:
					out[key] = String(def[key])
			if def.has("name") and def["name"] is String and names_out.has(ek2) and String(def["name"]) != String(names_out[ek2]):
				errors.append("eras.defs.%d.name 与 eras.names.%d 不一致" % [ek2, ek2])
			defs_out[ek2] = out

	var keys: Array = names_out.keys()
	keys.sort()
	if keys.is_empty():
		errors.append("eras.names 不能为空")
	for i in range(keys.size()):
		if int(keys[i]) != i + 1:
			errors.append("eras 时代编号必须从 1 开始连续（缺少或乱序：%s）" % str(keys))
			break
	for ek3 in names_out.keys():
		if not defs_out.has(ek3):
			errors.append("eras.defs 缺少时代 %d" % int(ek3))
	for ek4 in defs_out.keys():
		if not names_out.has(ek4):
			errors.append("eras.names 缺少时代 %d" % int(ek4))

	return {"ok": errors.is_empty(), "errors": errors, "value": {"names": names_out, "defs": defs_out}}


# ------------------------------------------------------------
# tools.json
# ------------------------------------------------------------

static func _normalize_tools(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["tools 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "tools", errors)

	var ids_out: Array = []
	var ids_v: Variant = d.get("ids")
	if not (ids_v is Array) or (ids_v is Array and ids_v.is_empty()):
		errors.append("tools.ids 必须是非空数组")
	elif ids_v is Array:
		for item in ids_v:
			if not (item is String) or String(item) == "":
				errors.append("tools.ids 只能包含非空字符串")
				continue
			if ids_out.has(item):
				errors.append("tools.ids 中 id 重复：%s" % String(item))
				continue
			ids_out.append(String(item))

	var terrain_out: Array = []
	var terrain_v: Variant = d.get("terrain_tools")
	if not (terrain_v is Array):
		errors.append("tools.terrain_tools 必须是数组")
	else:
		for item2 in terrain_v:
			if not (item2 is String) or String(item2) == "":
				errors.append("tools.terrain_tools 只能包含非空字符串")
				continue
			if not ids_out.has(item2):
				errors.append("tools.terrain_tools 中的 %s 不在 tools.ids 中" % String(item2))
				continue
			if terrain_out.has(item2):
				errors.append("tools.terrain_tools 中 id 重复：%s" % String(item2))
				continue
			terrain_out.append(String(item2))
		if terrain_out.is_empty():
			errors.append("tools.terrain_tools 不能为空")

	return {"ok": errors.is_empty(), "errors": errors, "value": {"ids": ids_out, "terrain_tools": terrain_out}}


# ------------------------------------------------------------
# terrain.json
# ------------------------------------------------------------

static func _normalize_terrain(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["terrain 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "terrain", errors)

	var defs_out: Dictionary = {}
	var defs_v: Variant = d.get("defs")
	if not (defs_v is Dictionary):
		errors.append("terrain.defs 必须是对象")
	else:
		var defs_in: Dictionary = defs_v
		for required in REQUIRED_TERRAINS:
			if not defs_in.has(required):
				errors.append("terrain.defs 缺少 v1 必需地形：%s" % required)
		for id in defs_in.keys():
			var def_v: Variant = defs_in[id]
			if not (def_v is Dictionary):
				errors.append("terrain.defs.%s 必须是对象" % String(id))
				continue
			var def: Dictionary = def_v
			var out: Dictionary = def.duplicate(true)
			for key in ["name", "verb"]:
				if not def.has(key) or not (def[key] is String) or String(def[key]) == "":
					errors.append("terrain.defs.%s.%s 必须是非空字符串" % [String(id), key])
				else:
					out[key] = String(def[key])
			if not def.has("walk_cost") or not _is_number(def.get("walk_cost", null)) or float(def.get("walk_cost", 0.0)) < 0.0:
				errors.append("terrain.defs.%s.walk_cost 必须是 ≥0 的数字" % String(id))
			else:
				out["walk_cost"] = float(def["walk_cost"])
			if not def.has("buildable") or typeof(def.get("buildable", null)) != TYPE_BOOL:
				errors.append("terrain.defs.%s.buildable 必须是布尔值" % String(id))
			else:
				out["buildable"] = bool(def["buildable"])
			defs_out[id] = out

	return {"ok": errors.is_empty(), "errors": errors, "value": {"defs": defs_out}}


# ------------------------------------------------------------
# buildings.json
# ------------------------------------------------------------

static func _normalize_buildings(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["buildings 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "buildings", errors)

	var kinds_out: Array = []
	var kinds_v: Variant = d.get("kinds")
	if not (kinds_v is Array) or (kinds_v is Array and kinds_v.is_empty()):
		errors.append("buildings.kinds 必须是非空数组")
	elif kinds_v is Array:
		for item in kinds_v:
			if not (item is String) or String(item) == "":
				errors.append("buildings.kinds 只能包含非空字符串")
				continue
			if kinds_out.has(item):
				errors.append("buildings.kinds 中 id 重复：%s" % String(item))
				continue
			kinds_out.append(String(item))

	var defs_out: Dictionary = {}
	var defs_v: Variant = d.get("defs")
	if not (defs_v is Dictionary):
		errors.append("buildings.defs 必须是对象")
	else:
		var defs_in: Dictionary = defs_v
		for required in REQUIRED_BUILDINGS:
			if not kinds_out.has(required):
				errors.append("buildings.kinds 缺少 v1 必需建筑：%s" % required)
			if not defs_in.has(required):
				errors.append("buildings.defs 缺少 v1 必需建筑：%s" % required)
		for kind in kinds_out:
			if not defs_in.has(kind):
				errors.append("buildings.defs 缺少 kinds 中的建筑：%s" % String(kind))
		for id in defs_in.keys():
			if not kinds_out.has(id):
				errors.append("buildings.defs 中的建筑 %s 未列入 kinds" % String(id))
			var def_v: Variant = defs_in[id]
			if not (def_v is Dictionary):
				errors.append("buildings.defs.%s 必须是对象" % String(id))
				continue
			var def: Dictionary = def_v
			var out: Dictionary = def.duplicate(true)
			if not def.has("name") or not (def["name"] is String) or String(def["name"]) == "":
				errors.append("buildings.defs.%s.name 必须是非空字符串" % String(id))
			else:
				out["name"] = String(def["name"])
			if not def.has("cost") or not _is_int_like(def.get("cost", null)) or int(def.get("cost", 0)) <= 0:
				errors.append("buildings.defs.%s.cost 必须是正整数" % String(id))
			else:
				out["cost"] = int(def["cost"])
			defs_out[id] = out

	return {"ok": errors.is_empty(), "errors": errors, "value": {"kinds": kinds_out, "defs": defs_out}}


# ------------------------------------------------------------
# names.json
# ------------------------------------------------------------

static func _normalize_names(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["names 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "names", errors)

	var names_out: Array = []
	var names_v: Variant = d.get("names")
	if not (names_v is Array) or (names_v is Array and names_v.is_empty()):
		errors.append("names.names 必须是非空数组")
	elif names_v is Array:
		for item in names_v:
			if not (item is String) or String(item) == "":
				errors.append("names.names 只能包含非空字符串")
				continue
			if names_out.has(item):
				errors.append("names.names 中名字重复：%s" % String(item))
				continue
			names_out.append(String(item))

	return {"ok": errors.is_empty(), "errors": errors, "value": {"names": names_out}}
