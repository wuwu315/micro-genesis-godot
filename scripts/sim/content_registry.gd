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
##   - data/biomes.json    {"order": [id...], "defs": {id: {name, terrain, walk_cost, buildable, elev_min/max, moist_min/max, resources, ecology?}}}
##   - data/regions.json   {"grid": {cols, rows}, "order": [id...], "defs": {id: {name, gx, gy, theme, elevation_bias, moisture_bias}}}
##   - data/races.json     {"order": [id...], "default": "human", "defs": {id: {name, color, color_name, description, physiology, skills, tech_affinity, ecology, society}}}
##   - data/ecology.json   {"calendar", "seasons", "climates", "hydrology", "soil", "succession", "species", "food", "carrying"}（P1-Eco）
##   - data/population.json {"lifecycle", "needs", "work", "items", "jobs", "recipes"}（P1-Pop）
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
const REQUIRED_RACES := ["human", "fairy", "orc"]
const REQUIRED_SEASONS := ["spring", "summer", "autumn", "winter"]
const REQUIRED_STAGES := ["bare", "grassland", "shrubland", "forest", "wetland", "water", "alpine"]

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
static var BIOME_ORDER: Array = []
static var BIOME_DEFS: Dictionary = {}
static var REGION_ORDER: Array = []
static var REGION_DEFS: Dictionary = {}
static var REGION_GRID: Dictionary = {}
static var RACE_ORDER: Array = []
static var RACE_DEFS: Dictionary = {}
static var RACE_DEFAULT: String = ""
static var ECOLOGY: Dictionary = {}
static var ECOLOGY_STAGE_ORDER: Array = []
static var POPULATION: Dictionary = {}
static var POP_JOBS_ORDER: Array = []
static var POP_JOB_DEFS: Dictionary = {}
static var POP_RECIPE_ORDER: Array = []
static var POP_RECIPE_DEFS: Dictionary = {}
static var POP_ITEMS: Dictionary = {}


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
	BIOME_ORDER = []
	BIOME_DEFS = {}
	REGION_ORDER = []
	REGION_DEFS = {}
	REGION_GRID = {}
	RACE_ORDER = []
	RACE_DEFS = {}
	RACE_DEFAULT = ""
	ECOLOGY = {}
	ECOLOGY_STAGE_ORDER = []
	POPULATION = {}
	POP_JOBS_ORDER = []
	POP_JOB_DEFS = {}
	POP_RECIPE_ORDER = []
	POP_RECIPE_DEFS = {}
	POP_ITEMS = {}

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

	var raw_biomes: Variant = _read_json("biomes.json")
	if raw_biomes != null:
		var r7: Dictionary = _normalize_biomes(raw_biomes)
		_add_prefixed("biomes.json", r7["errors"])
		if bool(r7["ok"]):
			BIOME_ORDER = r7["value"]["order"]
			BIOME_DEFS = r7["value"]["defs"]

	var raw_regions: Variant = _read_json("regions.json")
	if raw_regions != null:
		var r8: Dictionary = _normalize_regions(raw_regions)
		_add_prefixed("regions.json", r8["errors"])
		if bool(r8["ok"]):
			REGION_ORDER = r8["value"]["order"]
			REGION_DEFS = r8["value"]["defs"]
			REGION_GRID = r8["value"]["grid"]

	var raw_races: Variant = _read_json("races.json")
	if raw_races != null:
		var r9: Dictionary = _normalize_races(raw_races)
		_add_prefixed("races.json", r9["errors"])
		if bool(r9["ok"]):
			RACE_ORDER = r9["value"]["order"]
			RACE_DEFS = r9["value"]["defs"]
			RACE_DEFAULT = r9["value"]["default"]

	var raw_ecology: Variant = _read_json("ecology.json")
	if raw_ecology != null:
		var r10: Dictionary = _normalize_ecology(raw_ecology)
		_add_prefixed("ecology.json", r10["errors"])
		if bool(r10["ok"]):
			ECOLOGY = r10["value"]
			ECOLOGY_STAGE_ORDER = r10["value"]["succession"]["stage_order"]

	var raw_population: Variant = _read_json("population.json")
	if raw_population != null:
		var r11: Dictionary = _normalize_population(raw_population)
		_add_prefixed("population.json", r11["errors"])
		if bool(r11["ok"]):
			POPULATION = r11["value"]
			POP_JOBS_ORDER = r11["value"]["jobs"]["order"]
			POP_JOB_DEFS = r11["value"]["jobs"]["defs"]
			POP_RECIPE_ORDER = r11["value"]["recipes"]["order"]
			POP_RECIPE_DEFS = r11["value"]["recipes"]["defs"]
			POP_ITEMS = r11["value"]["items"]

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
		"biomes":
			r = _normalize_biomes(data)
		"regions":
			r = _normalize_regions(data)
		"races":
			r = _normalize_races(data)
		"ecology":
			r = _normalize_ecology(data)
		"population":
			r = _normalize_population(data)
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


static func biome_def(id: String) -> Dictionary:
	return BIOME_DEFS.get(id, {})


static func biome_terrain(id: String) -> String:
	return String(BIOME_DEFS.get(id, {}).get("terrain", "grass"))


static func biome_walk_cost(id: String) -> float:
	return float(BIOME_DEFS.get(id, {}).get("walk_cost", 1.0))


static func biome_buildable(id: String) -> bool:
	return bool(BIOME_DEFS.get(id, {}).get("buildable", false))


static func region_def(id: String) -> Dictionary:
	return REGION_DEFS.get(id, {})


static func race_def(id: String) -> Dictionary:
	return RACE_DEFS.get(id, {})


static func race_ids() -> Array:
	return RACE_ORDER.duplicate()


static func has_race(id: String) -> bool:
	return RACE_DEFS.has(id)


static func default_race_id() -> String:
	return RACE_DEFAULT if RACE_DEFAULT != "" else "human"


static func race_name(id: String) -> String:
	var d: Dictionary = RACE_DEFS.get(id, {})
	return String(d.get("name", id)) if not d.is_empty() else id


static func race_color(id: String) -> String:
	var d: Dictionary = RACE_DEFS.get(id, {})
	return String(d.get("color", "#ffffff")) if not d.is_empty() else "#ffffff"


# ------------------------------------------------------------
# ecology.json 访问器（只读；未知 id 返回空字典）
# ------------------------------------------------------------

static func ecology_data() -> Dictionary:
	return ECOLOGY


static func ecology_season(id: String) -> Dictionary:
	return ECOLOGY.get("seasons", {}).get(id, {})


static func ecology_climate(biome_id: String) -> Dictionary:
	return ECOLOGY.get("climates", {}).get(biome_id, {})


static func ecology_stage_order() -> Array:
	return ECOLOGY_STAGE_ORDER.duplicate()


static func ecology_species(id: String) -> Dictionary:
	return ECOLOGY.get("species", {}).get(id, {})


# ------------------------------------------------------------
# population.json 访问器（只读；未知 id 返回空字典/副本）
# ------------------------------------------------------------

static func population_data() -> Dictionary:
	return POPULATION


static func pop_job_def(id: String) -> Dictionary:
	return POP_JOB_DEFS.get(id, {})


static func pop_job_order() -> Array:
	return POP_JOBS_ORDER.duplicate()


static func pop_recipe_def(id: String) -> Dictionary:
	return POP_RECIPE_DEFS.get(id, {})


static func pop_recipe_order() -> Array:
	return POP_RECIPE_ORDER.duplicate()


static func pop_item_def(id: String) -> Dictionary:
	return POP_ITEMS.get(id, {})


static func pop_item_defs() -> Dictionary:
	return POP_ITEMS.duplicate(true)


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
	for biome_id in BIOME_DEFS.keys():
		var terrain: String = String(BIOME_DEFS[biome_id].get("terrain", ""))
		if not TERRAIN_DEFS.has(terrain):
			_errors.append("data/biomes.json: 群系 %s 引用了 terrain.json 中不存在的地形 %s" % [String(biome_id), terrain])
	for region_id in REGION_DEFS.keys():
		var theme: String = String(REGION_DEFS[region_id].get("theme", ""))
		if not BIOME_DEFS.has(theme):
			_errors.append("data/regions.json: 区域 %s 引用了 biomes.json 中不存在的群系 %s" % [String(region_id), theme])
		for other_id in REGION_DEFS.keys():
			if other_id == region_id:
				continue
			if int(REGION_DEFS[other_id].get("gx", -1)) == int(REGION_DEFS[region_id].get("gx", -2)) and int(REGION_DEFS[other_id].get("gy", -1)) == int(REGION_DEFS[region_id].get("gy", -2)):
				_errors.append("data/regions.json: 区域 %s 与 %s 占用了同一网格坐标" % [String(region_id), String(other_id)])
	if not RACE_DEFS.is_empty():
		if RACE_DEFAULT == "" or not RACE_DEFS.has(RACE_DEFAULT):
			_errors.append("data/races.json: default 种族 %s 未在 races.json 中定义" % RACE_DEFAULT)
		for race_id in RACE_DEFS.keys():
			var eco: Dictionary = RACE_DEFS[race_id].get("ecology", {})
			for habitat in eco.get("habitat", []):
				if not BIOME_DEFS.has(String(habitat)):
					_errors.append("data/races.json: 种族 %s 的生态栖息地引用了 biomes.json 中不存在的群系 %s" % [String(race_id), String(habitat)])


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


# ------------------------------------------------------------
# biomes.json（P0-World B3：静态群系/资源约束）
# ------------------------------------------------------------

static func _normalize_biomes(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["biomes 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "biomes", errors)

	var order_out: Array = []
	var order_v: Variant = d.get("order")
	if not (order_v is Array) or (order_v is Array and order_v.is_empty()):
		errors.append("biomes.order 必须是非空数组")
	elif order_v is Array:
		for item in order_v:
			if not (item is String) or String(item) == "":
				errors.append("biomes.order 只能包含非空字符串")
				continue
			if order_out.has(item):
				errors.append("biomes.order 中 id 重复：%s" % String(item))
				continue
			order_out.append(String(item))

	var defs_in_v: Variant = d.get("defs")
	var defs_in: Dictionary = {}
	if not (defs_in_v is Dictionary):
		errors.append("biomes.defs 必须是对象")
	else:
		defs_in = defs_in_v
		for id in order_out:
			if not defs_in.has(id):
				errors.append("biomes.defs 缺少 order 中的群系：%s" % String(id))
		for id in defs_in.keys():
			if not order_out.has(id):
				errors.append("biomes.defs 中的群系 %s 未列入 order" % String(id))

	var defs_out: Dictionary = {}
	for id in order_out:
		if not defs_in.has(id):
			continue
		var def_v: Variant = defs_in[id]
		if not (def_v is Dictionary):
			errors.append("biomes.defs.%s 必须是对象" % String(id))
			continue
		var def: Dictionary = def_v
		var out: Dictionary = def.duplicate(true)
		if not def.has("name") or not (def["name"] is String) or String(def["name"]) == "":
			errors.append("biomes.defs.%s.name 必须是非空字符串" % String(id))
		else:
			out["name"] = String(def["name"])
		if not def.has("terrain") or not (def["terrain"] is String) or String(def["terrain"]) == "":
			errors.append("biomes.defs.%s.terrain 必须是非空字符串" % String(id))
		else:
			out["terrain"] = String(def["terrain"])
			if not TERRAIN_DEFS.has(String(def["terrain"])):
				errors.append("biomes.defs.%s.terrain 引用了未定义地形：%s" % [String(id), String(def["terrain"])])
		if not def.has("walk_cost") or not _is_number(def.get("walk_cost", null)) or float(def.get("walk_cost", -1.0)) < 0.0:
			errors.append("biomes.defs.%s.walk_cost 必须是 ≥0 的数字" % String(id))
		else:
			out["walk_cost"] = float(def["walk_cost"])
		if not def.has("buildable") or typeof(def.get("buildable", null)) != TYPE_BOOL:
			errors.append("biomes.defs.%s.buildable 必须是布尔值" % String(id))
		else:
			out["buildable"] = bool(def["buildable"])
		for range_name in ["elev", "moist"]:
			var lo_key: String = range_name + "_min"
			var hi_key: String = range_name + "_max"
			if not def.has(lo_key) or not _is_number(def.get(lo_key, null)) or float(def[lo_key]) < 0.0 or float(def[lo_key]) > 1.0:
				errors.append("biomes.defs.%s.%s 必须是 0..1 的数字" % [String(id), lo_key])
			if not def.has(hi_key) or not _is_number(def.get(hi_key, null)) or float(def[hi_key]) < 0.0 or float(def[hi_key]) > 1.0:
				errors.append("biomes.defs.%s.%s 必须是 0..1 的数字" % [String(id), hi_key])
			if _is_number(def.get(lo_key, null)) and _is_number(def.get(hi_key, null)) and float(def[lo_key]) > float(def[hi_key]):
				errors.append("biomes.defs.%s.%s 不能大于 %s" % [String(id), lo_key, hi_key])

		var res_v: Variant = def.get("resources")
		if not (res_v is Dictionary):
			errors.append("biomes.defs.%s.resources 必须是对象" % String(id))
		else:
			var res: Dictionary = res_v
			for key in ["wood", "berries"]:
				if not res.has(key) or not (res[key] is Dictionary):
					errors.append("biomes.defs.%s.resources.%s 必须是对象" % [String(id), key])
					continue
				var rd: Dictionary = res[key]
				if not rd.has("chance") or not _is_number(rd.get("chance", null)) or float(rd.get("chance", -1.0)) < 0.0 or float(rd.get("chance", 2.0)) > 1.0:
					errors.append("biomes.defs.%s.resources.%s.chance 必须是 0..1 的数字" % [String(id), key])
				if key == "wood":
					if not rd.has("cap") or not _is_int_like(rd.get("cap", null)) or int(rd.get("cap", -1)) < 0:
						errors.append("biomes.defs.%s.resources.wood.cap 必须是 ≥0 的整数" % String(id))
				else:
					var cmin: Variant = rd.get("cap_min", null)
					var cmax: Variant = rd.get("cap_max", null)
					if not _is_int_like(cmin) or int(cmin) < 0 or not _is_int_like(cmax) or int(cmax) < 0:
						errors.append("biomes.defs.%s.resources.berries.cap_min/cap_max 必须是 ≥0 的整数" % String(id))
					elif int(cmin) > int(cmax):
						errors.append("biomes.defs.%s.resources.berries.cap_min 不能大于 cap_max" % String(id))
			var ores_v: Variant = res.get("ores", null)
			if not (ores_v is Array):
				errors.append("biomes.defs.%s.resources.ores 必须是数组" % String(id))
			else:
				for oi in range(ores_v.size()):
					var ov: Variant = ores_v[oi]
					if not (ov is Dictionary):
						errors.append("biomes.defs.%s.resources.ores[%d] 必须是对象" % [String(id), oi])
						continue
					var od: Dictionary = ov
					if not od.has("kind") or not ["stone", "iron"].has(String(od.get("kind", ""))):
						errors.append("biomes.defs.%s.resources.ores[%d].kind 必须是 stone/iron" % [String(id), oi])
					if not od.has("chance") or not _is_number(od.get("chance", null)) or float(od.get("chance", -1.0)) < 0.0 or float(od.get("chance", 2.0)) > 1.0:
						errors.append("biomes.defs.%s.resources.ores[%d].chance 必须是 0..1 的数字" % [String(id), oi])
					var omin: Variant = od.get("cap_min", null)
					var omax: Variant = od.get("cap_max", null)
					if not _is_int_like(omin) or int(omin) < 1 or not _is_int_like(omax) or int(omax) < 1:
						errors.append("biomes.defs.%s.resources.ores[%d].cap_min/cap_max 必须是正整数" % [String(id), oi])
					elif int(omin) > int(omax):
						errors.append("biomes.defs.%s.resources.ores[%d].cap_min 不能大于 cap_max" % [String(id), oi])
		if def.has("ecology") and not (def["ecology"] is Dictionary):
			errors.append("biomes.defs.%s.ecology 必须是对象（P1 预留字段）" % String(id))
		defs_out[id] = out

	return {"ok": errors.is_empty(), "errors": errors, "value": {"order": order_out, "defs": defs_out}}


# ------------------------------------------------------------
# regions.json（P0-World B1/A5：6 区元数据）
# ------------------------------------------------------------

static func _normalize_regions(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["regions 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "regions", errors)

	var grid_out: Dictionary = {"cols": 0, "rows": 0}
	var grid_v: Variant = d.get("grid")
	if not (grid_v is Dictionary):
		errors.append("regions.grid 必须是对象")
	else:
		var g: Dictionary = grid_v
		if not g.has("cols") or not _is_int_like(g.get("cols", null)) or int(g["cols"]) != 3:
			errors.append("regions.grid.cols 必须为 3（P0 固定 3×2）")
		else:
			grid_out["cols"] = int(g["cols"])
		if not g.has("rows") or not _is_int_like(g.get("rows", null)) or int(g["rows"]) != 2:
			errors.append("regions.grid.rows 必须为 2（P0 固定 3×2）")
		else:
			grid_out["rows"] = int(g["rows"])

	var order_out: Array = []
	var order_v: Variant = d.get("order")
	if not (order_v is Array) or (order_v is Array and order_v.is_empty()):
		errors.append("regions.order 必须是非空数组")
	elif order_v is Array:
		for item in order_v:
			if not (item is String) or String(item) == "":
				errors.append("regions.order 只能包含非空字符串")
				continue
			if order_out.has(item):
				errors.append("regions.order 中 id 重复：%s" % String(item))
				continue
			order_out.append(String(item))
	if order_out.size() != 6 and not order_out.is_empty():
		errors.append("regions.order 必须包含 6 个区域（P0 固定 3×2）")

	var defs_in_v: Variant = d.get("defs")
	var defs_in: Dictionary = {}
	if not (defs_in_v is Dictionary):
		errors.append("regions.defs 必须是对象")
	else:
		defs_in = defs_in_v
		for id in order_out:
			if not defs_in.has(id):
				errors.append("regions.defs 缺少 order 中的区域：%s" % String(id))
		for id in defs_in.keys():
			if not order_out.has(id):
				errors.append("regions.defs 中的区域 %s 未列入 order" % String(id))

	var defs_out: Dictionary = {}
	var used_cells: Dictionary = {}
	for id in order_out:
		if not defs_in.has(id):
			continue
		var def_v: Variant = defs_in[id]
		if not (def_v is Dictionary):
			errors.append("regions.defs.%s 必须是对象" % String(id))
			continue
		var def: Dictionary = def_v
		var out: Dictionary = def.duplicate(true)
		if not def.has("name") or not (def["name"] is String) or String(def["name"]) == "":
			errors.append("regions.defs.%s.name 必须是非空字符串" % String(id))
		else:
			out["name"] = String(def["name"])
		if not def.has("gx") or not _is_int_like(def.get("gx", null)) or int(def["gx"]) < 0 or int(def["gx"]) >= 3:
			errors.append("regions.defs.%s.gx 必须是 0..2 的整数" % String(id))
		else:
			out["gx"] = int(def["gx"])
		if not def.has("gy") or not _is_int_like(def.get("gy", null)) or int(def["gy"]) < 0 or int(def["gy"]) >= 2:
			errors.append("regions.defs.%s.gy 必须是 0..1 的整数" % String(id))
		else:
			out["gy"] = int(def["gy"])
		if not def.has("theme") or not (def["theme"] is String) or String(def["theme"]) == "":
			errors.append("regions.defs.%s.theme 必须是非空字符串" % String(id))
		else:
			out["theme"] = String(def["theme"])
			if not BIOME_DEFS.has(String(def["theme"])):
				errors.append("regions.defs.%s.theme 引用了未定义群系：%s" % [String(id), String(def["theme"])])
		for bias_key in ["elevation_bias", "moisture_bias"]:
			if not def.has(bias_key) or not _is_number(def.get(bias_key, null)) or float(def.get(bias_key, 99.0)) < -1.0 or float(def.get(bias_key, -99.0)) > 1.0:
				errors.append("regions.defs.%s.%s 必须是 -1..1 的数字" % [String(id), bias_key])
		if def.has("gx") and def.has("gy") and _is_int_like(def["gx"]) and _is_int_like(def["gy"]):
			var cell_key: String = "%d,%d" % [int(def["gx"]), int(def["gy"])]
			if used_cells.has(cell_key):
				errors.append("regions.defs 中区域 %s 与 %s 网格坐标重复：%s" % [String(used_cells[cell_key]), String(id), cell_key])
			else:
				used_cells[cell_key] = id
		defs_out[id] = out
	if defs_out.size() != 6 and not defs_out.is_empty():
		errors.append("regions.defs 必须恰好包含 6 个区域")

	return {"ok": errors.is_empty(), "errors": errors, "value": {"grid": grid_out, "order": order_out, "defs": defs_out}}


# ------------------------------------------------------------
# races.json（E1：三种族原型数据；只做数据/成员，不实现行为）
# ------------------------------------------------------------

static func _normalize_races(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["races 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "races", errors)

	var order_out: Array = []
	var order_v: Variant = d.get("order")
	if not (order_v is Array) or (order_v is Array and order_v.is_empty()):
		errors.append("races.order 必须是非空数组")
	elif order_v is Array:
		for item in order_v:
			if not (item is String) or String(item) == "":
				errors.append("races.order 只能包含非空字符串")
				continue
			if order_out.has(item):
				errors.append("races.order 中 id 重复：%s" % String(item))
				continue
			order_out.append(String(item))

	for required in REQUIRED_RACES:
		if not order_out.has(required):
			errors.append("races.order 缺少必需的种族：%s" % required)

	var default_out: String = ""
	var default_v: Variant = d.get("default", null)
	if not (default_v is String) or String(default_v) == "":
		errors.append("races.default 必须是非空字符串（默认种族 id）")
	elif not order_out.has(String(default_v)):
		errors.append("races.default 引用了未定义的种族：%s" % String(default_v))
	else:
		default_out = String(default_v)

	var defs_in_v: Variant = d.get("defs")
	var defs_in: Dictionary = {}
	if not (defs_in_v is Dictionary):
		errors.append("races.defs 必须是对象")
	else:
		defs_in = defs_in_v
		for id in order_out:
			if not defs_in.has(id):
				errors.append("races.defs 缺少 order 中的种族：%s" % String(id))
		for id in defs_in.keys():
			if not order_out.has(id):
				errors.append("races.defs 中的种族 %s 未列入 order" % String(id))

	var defs_out: Dictionary = {}
	for id in order_out:
		if not defs_in.has(id):
			continue
		var def_v: Variant = defs_in[id]
		if not (def_v is Dictionary):
			errors.append("races.defs.%s 必须是对象" % String(id))
			continue
		var def: Dictionary = def_v
		var out: Dictionary = def.duplicate(true)
		var pf: String = "races.defs.%s" % String(id)
		for key in ["name", "color_name", "description"]:
			if not def.has(key) or not (def[key] is String) or String(def[key]) == "":
				errors.append("%s.%s 必须是非空字符串" % [pf, key])
			else:
				out[key] = String(def[key])
		if not def.has("color") or not (def["color"] is String) or String(def["color"]).length() != 7 or not String(def["color"]).begins_with("#"):
			errors.append("%s.color 必须是 #RRGGBB 形式的颜色字符串" % pf)
		else:
			out["color"] = String(def["color"])

		# 生理原型
		var phys_v: Variant = def.get("physiology")
		if not (phys_v is Dictionary):
			errors.append("%s.physiology 必须是对象" % pf)
		else:
			var pb: String = "races.defs.%s.physiology" % String(id)
			var pd: Dictionary = phys_v
			var phys_out: Dictionary = {}
			phys_out["lifespan_days"] = _race_num(pd, "lifespan_days", pb, errors, 0.0, true)
			phys_out["reproduction_rate"] = _race_num(pd, "reproduction_rate", pb, errors, 0.0, false)
			phys_out["food_need"] = _race_num(pd, "food_need", pb, errors, 0.0, true)
			phys_out["energy_need"] = _race_num(pd, "energy_need", pb, errors, 0.0, true)
			phys_out["strength"] = _race_num(pd, "strength", pb, errors, 0.0, true)
			phys_out["dexterity"] = _race_num(pd, "dexterity", pb, errors, 0.0, true)
			phys_out["perception"] = _race_num(pd, "perception", pb, errors, 0.0, true)
			var ta_v: Variant = pd.get("terrain_affinity", null)
			if not (ta_v is Dictionary):
				errors.append("%s.terrain_affinity 必须是对象" % pb)
			else:
				var ta_out: Dictionary = {}
				for terrain_id in (ta_v as Dictionary).keys():
					var tv: Variant = ta_v[terrain_id]
					if not TERRAIN_DEFS.has(terrain_id):
						errors.append("%s.terrain_affinity 引用了未定义地形：%s" % [pb, str(terrain_id)])
						continue
					if not _is_number(tv) or float(tv) < 0.0:
						errors.append("%s.terrain_affinity.%s 必须是 ≥0 的数字" % [pb, str(terrain_id)])
						continue
					ta_out[String(terrain_id)] = float(tv)
				phys_out["terrain_affinity"] = ta_out
			out["physiology"] = phys_out

		# 技能倾向
		var skills_v: Variant = def.get("skills")
		if not (skills_v is Dictionary):
			errors.append("%s.skills 必须是对象" % pf)
		else:
			var sb: String = "races.defs.%s.skills" % String(id)
			var sd: Dictionary = skills_v
			var skills_out: Dictionary = {}
			for skill_key in ["gathering", "building", "mining", "farming", "crafting", "research", "trade", "combat"]:
				skills_out[skill_key] = _race_num(sd, skill_key, sb, errors, 0.0, false)
			out["skills"] = skills_out

		# 科技亲和（覆盖科技树全部 id）
		var tech_v: Variant = def.get("tech_affinity")
		if not (tech_v is Dictionary):
			errors.append("%s.tech_affinity 必须是对象" % pf)
		else:
			var tb: String = "races.defs.%s.tech_affinity" % String(id)
			var td: Dictionary = tech_v
			var tech_out: Dictionary = {}
			for tech_id in TECH_ORDER:
				tech_out[String(tech_id)] = _race_num(td, String(tech_id), tb, errors, 0.0, false)
			for tech_key in td.keys():
				if not TECH_DEFS.has(tech_key):
					errors.append("%s 引用了未定义科技：%s" % [tb, str(tech_key)])
			out["tech_affinity"] = tech_out

		# 生态倾向
		var eco_v: Variant = def.get("ecology")
		if not (eco_v is Dictionary):
			errors.append("%s.ecology 必须是对象" % pf)
		else:
			var eb: String = "races.defs.%s.ecology" % String(id)
			var ed: Dictionary = eco_v
			var eco_out: Dictionary = {}
			var habitat_v: Variant = ed.get("habitat", null)
			if not (habitat_v is Array) or (habitat_v is Array and (habitat_v as Array).is_empty()):
				errors.append("%s.habitat 必须是非空数组" % eb)
			else:
				var habitats: Array = []
				for b in habitat_v:
					if not BIOME_DEFS.has(b):
						errors.append("%s.habitat 引用了未定义群系：%s" % [eb, str(b)])
						continue
					if not habitats.has(String(b)):
						habitats.append(String(b))
				eco_out["habitat"] = habitats
			eco_out["forest_dependency"] = _race_num(ed, "forest_dependency", eb, errors, 0.0, false)
			eco_out["pollution_sensitivity"] = _race_num(ed, "pollution_sensitivity", eb, errors, 0.0, false)
			out["ecology"] = eco_out

		# 社会倾向
		var soc_v: Variant = def.get("society")
		if not (soc_v is Dictionary):
			errors.append("%s.society 必须是对象" % pf)
		else:
			var ob: String = "races.defs.%s.society" % String(id)
			var od: Dictionary = soc_v
			var soc_out: Dictionary = {}
			for soc_key in ["trade_bias", "diplomacy_bias", "aggression", "cohesion", "expansion"]:
				soc_out[soc_key] = _race_num(od, soc_key, ob, errors, 0.0, false)
			out["society"] = soc_out

		defs_out[id] = out

	return {"ok": errors.is_empty(), "errors": errors, "value": {"order": order_out, "default": default_out, "defs": defs_out}}


static func _race_num(d: Dictionary, key: String, field: String, errors: Array[String], min_value: float, exclusive: bool) -> float:
	if not d.has(key) or not _is_number(d.get(key)):
		errors.append("%s.%s 必须是数字" % [field, key])
		return 0.0
	var v: float = float(d[key])
	if exclusive and v <= min_value:
		errors.append("%s.%s 必须大于 %s" % [field, key, str(min_value)])
	elif not exclusive and v < min_value:
		errors.append("%s.%s 不能小于 %s" % [field, key, str(min_value)])
	return v


# ------------------------------------------------------------
# ecology.json（P1-Eco：日历/季节/气候/水文/土壤/演替/物种/食物/承载）
# ------------------------------------------------------------

static func _normalize_ecology(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["ecology 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "ecology", errors)

	# 年历：100 天/年、每季 25 天、固定四季顺序
	var calendar_out: Dictionary = {"days_per_year": 100, "days_per_season": 25, "season_order": REQUIRED_SEASONS.duplicate()}
	var calendar_v: Variant = _eco_obj(d, "calendar", "ecology", errors)
	if calendar_v != null:
		var cal: Dictionary = calendar_v
		var days_per_year: int = -1
		var days_per_season: int = -1
		if not cal.has("days_per_year") or not _is_int_like(cal.get("days_per_year", null)) or int(cal.get("days_per_year", 0)) != 100:
			errors.append("ecology.calendar.days_per_year 必须为整数 100")
		else:
			days_per_year = int(cal["days_per_year"])
			calendar_out["days_per_year"] = days_per_year
		if not cal.has("days_per_season") or not _is_int_like(cal.get("days_per_season", null)) or int(cal.get("days_per_season", 0)) != 25:
			errors.append("ecology.calendar.days_per_season 必须为整数 25")
		else:
			days_per_season = int(cal["days_per_season"])
			calendar_out["days_per_season"] = days_per_season
		var season_order_v: Variant = cal.get("season_order", null)
		var season_order_ok: bool = season_order_v is Array and season_order_v == REQUIRED_SEASONS
		if not season_order_ok:
			errors.append("ecology.calendar.season_order 必须为 [spring, summer, autumn, winter]（顺序一致）")
		if days_per_year > 0 and days_per_season > 0 and season_order_ok and days_per_season * 4 != days_per_year:
			errors.append("ecology.calendar 每季天数×4 必须等于每年天数（25×4=100）")

	# 四季：恰好 spring/summer/autumn/winter；温差 -30..30，倍率 0..5
	var seasons_out: Dictionary = {}
	var seasons_v: Variant = _eco_obj(d, "seasons", "ecology", errors)
	if seasons_v != null:
		var seasons: Dictionary = seasons_v
		for required_sid in REQUIRED_SEASONS:
			if not seasons.has(required_sid):
				errors.append("ecology.seasons 缺少季节：%s" % String(required_sid))
		for raw_sid in seasons.keys():
			var sid: String = String(raw_sid)
			if not REQUIRED_SEASONS.has(sid):
				errors.append("ecology.seasons 含未知季节：%s" % sid)
				continue
			var season_v: Variant = seasons[raw_sid]
			if not (season_v is Dictionary):
				errors.append("ecology.seasons.%s 必须是对象" % sid)
				continue
			var season: Dictionary = season_v
			var sp: String = "ecology.seasons.%s" % sid
			var season_out: Dictionary = {}
			season_out["name"] = _eco_str(season, "name", sp, errors)
			season_out["temperature_delta"] = _eco_num(season, "temperature_delta", sp, errors, -30.0, 30.0)
			for key in ["rain_mult", "evap_mult", "growth_mult", "berry_mult", "wood_mult", "fish_mult", "sheep_mult", "heating", "spoilage_mult"]:
				season_out[key] = _eco_num(season, key, sp, errors, 0.0, 5.0)
			seasons_out[sid] = season_out

	# 气候：覆盖全部群系与区域主题（额外键允许）；温度 -30..40，降水/蒸发 0..20，蓄水 1..500，土壤类比例 0..1
	var climates_out: Dictionary = {}
	var climates_v: Variant = _eco_obj(d, "climates", "ecology", errors)
	if climates_v != null:
		var climates: Dictionary = climates_v
		var required_climates: Array = []
		for biome_id in BIOME_ORDER:
			if not required_climates.has(biome_id):
				required_climates.append(biome_id)
		for region_id in REGION_DEFS.keys():
			var theme: String = String(REGION_DEFS[region_id].get("theme", ""))
			if theme != "" and not required_climates.has(theme):
				required_climates.append(theme)
		for required_cid in required_climates:
			if not climates.has(required_cid):
				errors.append("ecology.climates 缺少群系/区域主题：%s" % String(required_cid))
		for raw_cid in climates.keys():
			var cid: String = String(raw_cid)
			var climate_v: Variant = climates[raw_cid]
			if not (climate_v is Dictionary):
				errors.append("ecology.climates.%s 必须是对象" % cid)
				continue
			var climate: Dictionary = climate_v
			var cp: String = "ecology.climates.%s" % cid
			var climate_out: Dictionary = {}
			climate_out["base_temp"] = _eco_num(climate, "base_temp", cp, errors, -30.0, 40.0)
			climate_out["rain_mm"] = _eco_num(climate, "rain_mm", cp, errors, 0.0, 20.0)
			climate_out["evap_mm"] = _eco_num(climate, "evap_mm", cp, errors, 0.0, 20.0)
			climate_out["water_capacity"] = _eco_num(climate, "water_capacity", cp, errors, 1.0, 500.0)
			for key in ["soil", "fertility", "retention"]:
				climate_out[key] = _eco_num(climate, key, cp, errors, 0.0, 1.0)
			climates_out[cid] = climate_out

	# 水文：排水/邻接/松弛/权重/比例 0..1，雨量缩放 >0，下限≤上限，河岸范围 ≥1
	var hydrology_out: Dictionary = {}
	var hydrology_v: Variant = _eco_obj(d, "hydrology", "ecology", errors)
	if hydrology_v != null:
		var h: Dictionary = hydrology_v
		var hp: String = "ecology.hydrology"
		for key in ["base_drain_per_day", "neighbor_receive", "moisture_relax_per_day", "water_index_weight", "rain_weight", "water_prox_weight", "retention_weight"]:
			hydrology_out[key] = _eco_num(h, key, hp, errors, 0.0, 1.0)
		hydrology_out["rain_index_scale"] = _eco_pos(h, "rain_index_scale", hp, errors)
		for key in ["moisture_floor", "moisture_ceiling", "initial_water_fraction", "rain_variation"]:
			hydrology_out[key] = _eco_num(h, key, hp, errors, 0.0, 1.0)
		# riparian_reach 供水域 BFS 当作整数步数，归一化为 int（≥1）。
		var riparian_v: Variant = h.get("riparian_reach", null)
		if not _is_int_like(riparian_v) or int(riparian_v) < 1:
			errors.append("ecology.hydrology.riparian_reach 必须为 ≥1 的整数")
		else:
			hydrology_out["riparian_reach"] = int(riparian_v)
		if _is_number(h.get("moisture_floor", null)) and _is_number(h.get("moisture_ceiling", null)) and float(h["moisture_floor"]) > float(h["moisture_ceiling"]):
			errors.append("ecology.hydrology.moisture_floor 不能大于 moisture_ceiling")

	# 土壤：速率非负，退化上限/土壤损失 0..1，基础肥力倍率 0..2，放牧压力阈值为正
	var soil_out: Dictionary = {}
	var soil_v: Variant = _eco_obj(d, "soil", "ecology", errors)
	if soil_v != null:
		var sb: Dictionary = soil_v
		var sop: String = "ecology.soil"
		for key in ["degradation_gain_per_day", "degradation_recovery_per_day", "fertility_relax_per_day", "fertility_recovery_per_day", "soil_relax_per_day"]:
			soil_out[key] = _eco_num(sb, key, sop, errors, 0.0)
		soil_out["degradation_cap"] = _eco_num(sb, "degradation_cap", sop, errors, 0.0, 1.0)
		soil_out["base_fertility_mult"] = _eco_num(sb, "base_fertility_mult", sop, errors, 0.0, 2.0)
		soil_out["soil_degradation_loss"] = _eco_num(sb, "soil_degradation_loss", sop, errors, 0.0, 1.0)
		soil_out["grazing_pressure_threshold"] = _eco_pos(sb, "grazing_pressure_threshold", sop, errors)

	# 演替：阶段顺序固定，植被目标覆盖全部阶段，转换条件 0..1（bare_to_grass 的 min_vegetation 可省略，默认 0）
	var succession_out: Dictionary = {}
	var succession_v: Variant = _eco_obj(d, "succession", "ecology", errors)
	if succession_v != null:
		var suc: Dictionary = succession_v
		var sucp: String = "ecology.succession"
		var stage_order_v: Variant = suc.get("stage_order", null)
		if not (stage_order_v is Array) or stage_order_v != REQUIRED_STAGES:
			errors.append("ecology.succession.stage_order 必须为 [bare, grassland, shrubland, forest, wetland, water, alpine]（顺序一致）")
		succession_out["stage_order"] = REQUIRED_STAGES.duplicate()
		succession_out["vegetation_targets"] = _eco_stage_map(suc, "vegetation_targets", sucp, errors, 1.0)
		for key in ["grass_to_shrub_days", "shrub_to_forest_days", "bare_to_grass_days"]:
			succession_out[key] = _eco_pos(suc, key, sucp, errors)
		succession_out["grass_to_shrub"] = _eco_condition(suc, "grass_to_shrub", sucp, errors, true)
		succession_out["shrub_to_forest"] = _eco_condition(suc, "shrub_to_forest", sucp, errors, true)
		succession_out["bare_to_grass"] = _eco_condition(suc, "bare_to_grass", sucp, errors, false)

	# 物种：至少 fish 与 sheep（额外物种忽略）；字段见各自规范化函数
	var species_out: Dictionary = {}
	var species_v: Variant = _eco_obj(d, "species", "ecology", errors)
	if species_v != null:
		var species: Dictionary = species_v
		for required_species in ["fish", "sheep"]:
			if not species.has(required_species):
				errors.append("ecology.species 缺少物种：%s" % required_species)
		if species.has("fish"):
			var fish_v: Variant = species["fish"]
			if not (fish_v is Dictionary):
				errors.append("ecology.species.fish 必须是对象")
			else:
				species_out["fish"] = _normalize_ecology_fish(fish_v, errors)
		if species.has("sheep"):
			var sheep_v: Variant = species["sheep"]
			if not (sheep_v is Dictionary):
				errors.append("ecology.species.sheep 必须是对象")
			else:
				species_out["sheep"] = _normalize_ecology_sheep(sheep_v, errors)

	# 食物：初始库存非负、腐败率 0..1、取暖木材非负
	var food_out: Dictionary = {}
	var food_v: Variant = _eco_obj(d, "food", "ecology", errors)
	if food_v != null:
		var f: Dictionary = food_v
		var fp: String = "ecology.food"
		food_out["initial_per_settlement"] = _eco_num(f, "initial_per_settlement", fp, errors, 0.0)
		food_out["spoilage_per_day"] = _eco_num(f, "spoilage_per_day", fp, errors, 0.0, 1.0)
		food_out["heating_wood_per_person_per_day"] = _eco_num(f, "heating_wood_per_person_per_day", fp, errors, 0.0)

	# 承载：倍率/权重非负且权重和为正，退化损失 0..1
	var carrying_out: Dictionary = {}
	var carrying_v: Variant = _eco_obj(d, "carrying", "ecology", errors)
	if carrying_v != null:
		var c: Dictionary = carrying_v
		var cap: String = "ecology.carrying"
		carrying_out["per_tile_scale"] = _eco_num(c, "per_tile_scale", cap, errors, 0.0)
		var weight_sum: float = 0.0
		for key in ["soil_weight", "fertility_weight", "moisture_weight", "vegetation_weight"]:
			var w: float = _eco_num(c, key, cap, errors, 0.0)
			carrying_out[key] = w
			weight_sum += w
		if weight_sum <= 0.0:
			errors.append("ecology.carrying 四项权重之和必须大于 0")
		carrying_out["degradation_loss"] = _eco_num(c, "degradation_loss", cap, errors, 0.0, 1.0)

	var normalized: Dictionary = {
		"version": SCHEMA_VERSION,
		"calendar": calendar_out,
		"seasons": seasons_out,
		"climates": climates_out,
		"hydrology": hydrology_out,
		"soil": soil_out,
		"succession": succession_out,
		"species": species_out,
		"food": food_out,
		"carrying": carrying_out,
	}
	return {"ok": errors.is_empty(), "errors": errors, "value": normalized}


## 鱼：kind 必须为 fish，产量 >0；容量/增长率/死亡率/最小捕捞量非负，初始比例与干旱阈值 0..1。
static func _normalize_ecology_fish(src: Dictionary, errors: Array[String]) -> Dictionary:
	var sp: String = "ecology.species.fish"
	var out: Dictionary = {}
	out["name"] = _eco_str(src, "name", sp, errors)
	var kind: String = _eco_str(src, "kind", sp, errors)
	if kind != "" and kind != "fish":
		errors.append("%s.kind 必须为 fish" % sp)
	out["kind"] = "fish"
	out["yield_food"] = _eco_pos(src, "yield_food", sp, errors)
	for key in ["capacity_water", "capacity_wetland", "growth_per_day", "mortality_per_day", "winter_mortality", "drought_mortality", "min_harvest_stock"]:
		out[key] = _eco_num(src, key, sp, errors, 0.0)
	out["initial_fraction"] = _eco_num(src, "initial_fraction", sp, errors, 0.0, 1.0)
	out["drought_threshold"] = _eco_num(src, "drought_threshold", sp, errors, 0.0, 1.0)
	return out


## 羊：kind 必须为 livestock，产量 >0；栖息权重覆盖全部演替阶段（0..2），比例 0..1，其余非负。
static func _normalize_ecology_sheep(src: Dictionary, errors: Array[String]) -> Dictionary:
	var sp: String = "ecology.species.sheep"
	var out: Dictionary = {}
	out["name"] = _eco_str(src, "name", sp, errors)
	var kind: String = _eco_str(src, "kind", sp, errors)
	if kind != "" and kind != "livestock":
		errors.append("%s.kind 必须为 livestock" % sp)
	out["kind"] = "livestock"
	out["yield_food"] = _eco_pos(src, "yield_food", sp, errors)
	out["habitat_weights"] = _eco_stage_map(src, "habitat_weights", sp, errors, 2.0)
	out["initial_wild_fraction"] = _eco_num(src, "initial_wild_fraction", sp, errors, 0.0, 1.0)
	out["initial_domestic_per_region"] = _eco_num(src, "initial_domestic_per_region", sp, errors, 0.0)
	for key in ["wild_growth_per_day", "domestic_growth_per_day", "wild_mortality_per_day", "domestic_mortality_per_day", "winter_mortality", "grazing_degradation_scale", "min_harvest_stock"]:
		out[key] = _eco_num(src, key, sp, errors, 0.0)
	for key in ["wild_capacity_share", "domestic_capacity_share", "domestic_max_share"]:
		out[key] = _eco_num(src, key, sp, errors, 0.0, 1.0)
	return out


## ecology 专用校验辅助：读取必填对象字段；失败时记录错误并返回 null（调用方用 != null 守卫）。
static func _eco_obj(d: Dictionary, key: String, path: String, errors: Array[String]) -> Variant:
	var v: Variant = d.get(key, null)
	if not (v is Dictionary):
		errors.append("%s.%s 必须是对象" % [path, key])
		return null
	return v


## ecology 专用校验辅助：读取必填非空字符串字段；失败时记录错误并返回空串。
static func _eco_str(d: Dictionary, key: String, path: String, errors: Array[String]) -> String:
	if not d.has(key) or not (d[key] is String) or String(d[key]) == "":
		errors.append("%s.%s 必须是非空字符串" % [path, key])
		return ""
	return String(d[key])


## ecology 专用校验辅助：读取必填数字并在 [lo, hi] 闭区间内校验；失败时记录错误并返回 0.0。
## lo/hi 取哨兵值（±1e30）表示该侧不限，错误信息只显示实际存在的边界。
static func _eco_num(d: Dictionary, key: String, path: String, errors: Array[String], lo: float = -1.0e30, hi: float = 1.0e30) -> float:
	if not d.has(key) or not _is_number(d.get(key, null)):
		errors.append("%s.%s 必须是数字" % [path, key])
		return 0.0
	var v: float = float(d[key])
	if v < lo or v > hi:
		var bound_text: String = ""
		if lo <= -1.0e29:
			bound_text = "≤%s" % str(hi)
		elif hi >= 1.0e29:
			bound_text = "≥%s" % str(lo)
		else:
			bound_text = "%s..%s" % [str(lo), str(hi)]
		errors.append("%s.%s 必须是 %s 的数字（当前 %s）" % [path, key, bound_text, str(v)])
	return v


## ecology 专用校验辅助：读取必填正数（>0）；失败时记录错误并返回 0.0。
static func _eco_pos(d: Dictionary, key: String, path: String, errors: Array[String]) -> float:
	if not d.has(key) or not _is_number(d.get(key, null)):
		errors.append("%s.%s 必须是数字" % [path, key])
		return 0.0
	var v: float = float(d[key])
	if v <= 0.0:
		errors.append("%s.%s 必须是正数" % [path, key])
	return v


## ecology 专用校验辅助：校验“以演替阶段为键”的数值映射（植被目标/栖息地权重）。
## 必须覆盖全部阶段，值在 0..max_value；额外键同样校验并保留。
static func _eco_stage_map(d: Dictionary, key: String, path: String, errors: Array[String], max_value: float) -> Dictionary:
	var out: Dictionary = {}
	var v: Variant = d.get(key, null)
	if not (v is Dictionary):
		errors.append("%s.%s 必须是对象" % [path, key])
		return out
	var m: Dictionary = v
	for stage in REQUIRED_STAGES:
		if not m.has(stage):
			errors.append("%s.%s 缺少阶段 %s 的数值" % [path, key, String(stage)])
	for raw_key in m.keys():
		var mk: String = String(raw_key)
		var mv: Variant = m[raw_key]
		if not _is_number(mv):
			errors.append("%s.%s.%s 必须是数字" % [path, key, mk])
		elif float(mv) < 0.0 or float(mv) > max_value:
			errors.append("%s.%s.%s 必须是 0..%s 之间的数字（当前 %s）" % [path, key, mk, str(max_value), str(float(mv))])
		else:
			out[mk] = float(mv)
	return out


## ecology 专用校验辅助：校验演替转换条件。min_moisture/min_fertility/max_degradation 必填且 0..1；
## min_vegetation 对 grass_to_shrub、shrub_to_forest 必填，bare_to_grass 可省略（默认 0，无植被门槛）。
static func _eco_condition(d: Dictionary, key: String, path: String, errors: Array[String], require_min_vegetation: bool) -> Dictionary:
	var out: Dictionary = {}
	var v: Variant = d.get(key, null)
	if not (v is Dictionary):
		errors.append("%s.%s 必须是对象" % [path, key])
		return out
	var m: Dictionary = v
	var cp: String = "%s.%s" % [path, key]
	for field in ["min_moisture", "min_fertility", "max_degradation"]:
		out[field] = _eco_num(m, field, cp, errors, 0.0, 1.0)
	if require_min_vegetation or m.has("min_vegetation"):
		out["min_vegetation"] = _eco_num(m, "min_vegetation", cp, errors, 0.0, 1.0)
	else:
		out["min_vegetation"] = 0.0
	return out


# ------------------------------------------------------------
# population.json（P1-Pop）：生命周期/需求/工作/物品/职业/配方
# ------------------------------------------------------------

static func _pop_int(d: Dictionary, key: String, path: String, errors: Array[String], lo: int, hi: int) -> int:
	if not d.has(key) or not _is_int_like(d.get(key, null)):
		errors.append("%s.%s 必须是整数" % [path, key])
		return 0
	var v: int = int(d[key])
	if v < lo or v > hi:
		errors.append("%s.%s 必须是 %d..%d 的整数（当前 %d）" % [path, key, lo, hi, v])
	return v


static func _pop_bool(d: Dictionary, key: String, path: String, errors: Array[String], default_value: bool = false) -> bool:
	if not d.has(key):
		return default_value
	if typeof(d[key]) != TYPE_BOOL:
		errors.append("%s.%s 必须是布尔值" % [path, key])
		return default_value
	return bool(d[key])


static func _pop_num_map(d: Dictionary, key: String, path: String, errors: Array[String], lo: float, hi: float) -> Dictionary:
	var out: Dictionary = {}
	var v: Variant = d.get(key, null)
	if not (v is Dictionary):
		errors.append("%s.%s 必须是对象" % [path, key])
		return out
	for k in (v as Dictionary).keys():
		var mk: String = String(k)
		var mv: Variant = (v as Dictionary)[k]
		if not _is_number(mv) or float(mv) < lo or float(mv) > hi:
			errors.append("%s.%s.%s 必须是 %s..%s 的数字" % [path, key, mk, str(lo), str(hi)])
		else:
			out[mk] = float(mv)
	return out


static func _normalize_population(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (data is Dictionary):
		return {"ok": false, "errors": ["population 顶层必须是对象"], "value": {}}
	var d: Dictionary = data
	_check_version(d, "population", errors)
	var out: Dictionary = {"version": 1}

	# --- lifecycle ---
	var life_v: Variant = d.get("lifecycle", null)
	var life_out: Dictionary = {}
	if not (life_v is Dictionary):
		errors.append("population.lifecycle 必须是对象")
	else:
		var l: Dictionary = life_v
		life_out["adult_age_days"] = _eco_pos(l, "adult_age_days", "lifecycle", errors)
		life_out["elder_ratio"] = _eco_num(l, "elder_ratio", "lifecycle", errors, 0.05, 1.0)
		life_out["initial_age_max_ratio"] = _eco_num(l, "initial_age_max_ratio", "lifecycle", errors, 0.0, 1.0)
		life_out["gestation_days"] = _eco_pos(l, "gestation_days", "lifecycle", errors)
		life_out["birth_interval_days"] = _eco_pos(l, "birth_interval_days", "lifecycle", errors)
		life_out["min_birth_health"] = _eco_num(l, "min_birth_health", "lifecycle", errors, 0.0, 100.0)
		life_out["min_marriage_health"] = _eco_num(l, "min_marriage_health", "lifecycle", errors, 0.0, 100.0)
		life_out["max_birth_hunger"] = _eco_num(l, "max_birth_hunger", "lifecycle", errors, 0.0, 100.0)
		life_out["food_per_person_min"] = _eco_num(l, "food_per_person_min", "lifecycle", errors, 0.0, 1.0e6)
		life_out["max_children_per_household"] = _pop_int(l, "max_children_per_household", "lifecycle", errors, 0, 20)
		life_out["population_cap"] = _pop_int(l, "population_cap", "lifecycle", errors, 1, 100000)
		life_out["orphan_guardian_min_health"] = _eco_num(l, "orphan_guardian_min_health", "lifecycle", errors, 0.0, 100.0)
		for mk in ["child_food_mult", "elder_food_mult", "child_energy_mult", "elder_energy_mult"]:
			life_out[mk] = _eco_num(l, mk, "lifecycle", errors, 0.01, 10.0)
	out["lifecycle"] = life_out

	# --- needs ---
	var need_v: Variant = d.get("needs", null)
	var need_out: Dictionary = {}
	if not (need_v is Dictionary):
		errors.append("population.needs 必须是对象")
	else:
		var n: Dictionary = need_v
		for spec in [
			["health_max", 1.0, 1000.0], ["health_regen_per_day", 0.0, 1000.0],
			["starvation_hp_per_day", 0.0, 1000.0], ["exhaustion_hp_per_day", 0.0, 1000.0],
			["cold_threshold", 0.0, 100.0], ["cold_hp_per_day", 0.0, 1000.0],
			["heat_threshold", 0.0, 100.0], ["heat_hp_per_day", 0.0, 1000.0],
			["body_temp_normal", 20.0, 45.0], ["ambient_temp_ref", -50.0, 50.0],
			["ambient_body_scale", 0.0, 1.0], ["body_temp_min", 20.0, 45.0], ["body_temp_max", 20.0, 45.0],
			["body_temp_relax_per_day", 0.01, 100.0],
			["illness_chance_per_day", 0.0, 1.0], ["illness_days", 0.0, 100.0], ["illness_hp_per_day", 0.0, 100.0],
			["injury_chance_per_day", 0.0, 1.0], ["injury_hp", 0.0, 100.0], ["injury_days", 0.0, 100.0],
			["warmup_temp_threshold", 20.0, 45.0], ["meal_relief", 0.0, 100.0], ["eco_food_relief", 0.0, 100.0],
			["meal_search_radius_tiles", 0.0, 200.0],
			["berry_stock_relief", 0.0, 100.0], ["berry_storage_cap", 0.0, 100000.0],
			["rest_energy_threshold", 0.0, 100.0],
			["unheated_shelter_temp_penalty", 0.0, 10.0],
		]:
			need_out[String(spec[0])] = _eco_num(n, String(spec[0]), "needs", errors, float(spec[1]), float(spec[2]))
		if not errors.is_empty():
			pass
		elif float(need_out["body_temp_min"]) > float(need_out["body_temp_normal"]) or float(need_out["body_temp_max"]) < float(need_out["body_temp_normal"]) or float(need_out["body_temp_min"]) >= float(need_out["body_temp_max"]):
			errors.append("needs.body_temp_min/normal/max 范围无效")
	out["needs"] = need_out

	# --- work ---
	var work_v: Variant = d.get("work", null)
	var work_out: Dictionary = {}
	if not (work_v is Dictionary):
		errors.append("population.work 必须是对象")
	else:
		var w: Dictionary = work_v
		for spec in [
			["raw_wood_cap_per_person", 0.0, 100.0], ["raw_wood_cap_min", 0.0, 100000.0],
			["carry_wood", 1.0, 100.0], ["chop_seconds", 0.01, 1000.0], ["work_retry_seconds", 0.01, 1000.0],
			["skill_max", 1.0, 100.0], ["skill_gain_per_batch", 0.0, 10.0], ["health_min", 0.0, 100.0],
			["elder_speed_mult", 0.01, 1.0], ["tool_bonus_per_tool", 0.0, 1.0], ["tool_bonus_max", 0.0, 1.0],
			["forage_yield", 1.0, 100.0],
		]:
			work_out[String(spec[0])] = _eco_num(w, String(spec[0]), "work", errors, float(spec[1]), float(spec[2]))
	out["work"] = work_out

	# --- items ---
	var items_v: Variant = d.get("items", null)
	var items_out: Dictionary = {}
	if not (items_v is Dictionary) or (items_v as Dictionary).is_empty():
		errors.append("population.items 必须是非空对象")
	else:
		for k in (items_v as Dictionary).keys():
			var iid: String = String(k)
			var iv: Variant = (items_v as Dictionary)[k]
			if iid == "" or not (iv is Dictionary):
				errors.append("items.%s 必须是非空 id 的对象" % iid)
				continue
			var item: Dictionary = iv
			var name: String = ""
			if not item.has("name") or not (item["name"] is String) or String(item["name"]) == "":
				errors.append("items.%s.name 必须是非空字符串" % iid)
			else:
				name = String(item["name"])
			var kind: String = String(item.get("kind", ""))
			if not ["material", "tool", "food"].has(kind):
				errors.append("items.%s.kind 必须是 material/tool/food" % iid)
			var out_item: Dictionary = {"name": name, "kind": kind}
			if kind == "food":
				out_item["relief"] = _eco_num(item, "relief", "items.%s" % iid, errors, 0.01, 1000.0)
			items_out[iid] = out_item
	out["items"] = items_out

	# --- recipes ---
	var rec_v: Variant = d.get("recipes", null)
	var rec_order: Array = []
	var rec_defs: Dictionary = {}
	if not (rec_v is Dictionary):
		errors.append("population.recipes 必须是对象")
	else:
		var r: Dictionary = rec_v
		var ro: Variant = r.get("order", null)
		var rd: Variant = r.get("defs", null)
		if not (ro is Array) or (ro as Array).is_empty():
			errors.append("recipes.order 必须是非空数组")
		if not (rd is Dictionary):
			errors.append("recipes.defs 必须是对象")
		if ro is Array and rd is Dictionary:
			for item in ro:
				if not (item is String) or String(item) == "":
					errors.append("recipes.order 只能包含非空字符串")
					continue
				if rec_order.has(item):
					errors.append("recipes.order 中 id 重复：%s" % String(item))
					continue
				rec_order.append(String(item))
			for k2 in (rd as Dictionary).keys():
				var rid: String = String(k2)
				var rv: Variant = (rd as Dictionary)[k2]
				if not rec_order.has(rid):
					errors.append("recipes.defs 中的 %s 未列入 order" % rid)
				if not (rv is Dictionary):
					errors.append("recipes.defs.%s 必须是对象" % rid)
					continue
				var rdef: Dictionary = rv
				var rp: String = "recipes.%s" % rid
				var name2: String = ""
				if not rdef.has("name") or not (rdef["name"] is String) or String(rdef["name"]) == "":
					errors.append("%s.name 必须是非空字符串" % rp)
				else:
					name2 = String(rdef["name"])
				var skill2: String = String(rdef.get("skill", ""))
				if skill2 == "":
					errors.append("%s.skill 必须是非空字符串" % rp)
				var ins: Dictionary = {}
				var outs: Dictionary = {}
				for side in [["inputs", ins, true], ["outputs", outs, false]]:
					var sv: Variant = rdef.get(String(side[0]), null)
					var dst: Dictionary = side[1]
					if not (sv is Dictionary) or (sv as Dictionary).is_empty():
						errors.append("%s.%s 必须是非空对象" % [rp, String(side[0])])
						continue
					for ik in (sv as Dictionary).keys():
						var key3: String = String(ik)
						var q: Variant = (sv as Dictionary)[ik]
						if not _is_int_like(q) or int(q) <= 0:
							errors.append("%s.%s.%s 必须是正整数" % [rp, String(side[0]), key3])
							continue
						if not bool(side[2]) and not items_out.has(key3):
							errors.append("%s.outputs.%s 必须是 items 中定义的物品" % [rp, key3])
						dst[key3] = int(q)
				var recipe_out: Dictionary = {
					"name": name2, "description": String(rdef.get("description", "")),
					"inputs": ins, "outputs": outs,
					"work_seconds": _eco_pos(rdef, "work_seconds", rp, errors),
					"skill": skill2,
				}
				rec_defs[rid] = recipe_out
	# 输入引用：F1 资源、Eco 资源或 Pop 物品
	for rid2 in rec_defs.keys():
		var rdef2: Dictionary = rec_defs[rid2]
		for ik2 in (rdef2["inputs"] as Dictionary).keys():
			var key4: String = String(ik2)
			if not ["wood", "stone", "iron", "animal_food"].has(key4) and not items_out.has(key4):
				errors.append("recipes.%s.inputs.%s 不是已知资源或物品" % [String(rid2), key4])
	out["recipes"] = {"order": rec_order, "defs": rec_defs}

	# --- jobs ---
	var jobs_v: Variant = d.get("jobs", null)
	var job_order: Array = []
	var job_defs: Dictionary = {}
	if not (jobs_v is Dictionary):
		errors.append("population.jobs 必须是对象")
	else:
		var j: Dictionary = jobs_v
		var jo: Variant = j.get("order", null)
		var jd: Variant = j.get("defs", null)
		if not (jo is Array) or (jo as Array).is_empty():
			errors.append("jobs.order 必须是非空数组")
		if not (jd is Dictionary):
			errors.append("jobs.defs 必须是对象")
		if jo is Array and jd is Dictionary:
			for item2 in jo:
				if not (item2 is String) or String(item2) == "":
					errors.append("jobs.order 只能包含非空字符串")
					continue
				if job_order.has(item2):
					errors.append("jobs.order 中 id 重复：%s" % String(item2))
					continue
				job_order.append(String(item2))
			var share_sum: float = 0.0
			for k3 in (jd as Dictionary).keys():
				var jid: String = String(k3)
				var jv: Variant = (jd as Dictionary)[k3]
				if not job_order.has(jid):
					errors.append("jobs.defs 中的 %s 未列入 order" % jid)
				if not (jv is Dictionary):
					errors.append("jobs.defs.%s 必须是对象" % jid)
					continue
				var jdef: Dictionary = jv
				var jp: String = "jobs.%s" % jid
				var name3: String = ""
				if not jdef.has("name") or not (jdef["name"] is String) or String(jdef["name"]) == "":
					errors.append("%s.name 必须是非空字符串" % jp)
				else:
					name3 = String(jdef["name"])
				var action: String = String(jdef.get("action", ""))
				if not ["woodcut", "forage", "recipe", "eco", "research"].has(action):
					errors.append("%s.action 必须是 woodcut/forage/recipe/eco/research" % jp)
				var skill3: String = String(jdef.get("skill", ""))
				if skill3 == "":
					errors.append("%s.skill 必须是非空字符串" % jp)
				var workplace: String = String(jdef.get("workplace", ""))
				if not ["home", "resource"].has(workplace):
					errors.append("%s.workplace 必须是 home/resource" % jp)
				var share: float = _eco_num(jdef, "share", jp, errors, 0.0, 1.0)
				share_sum += share
				var recipe_id: String = String(jdef.get("recipe", ""))
				if action == "recipe":
					if recipe_id == "" or not rec_defs.has(recipe_id):
						errors.append("%s.recipe 引用了未知配方：%s" % [jp, recipe_id])
				elif recipe_id != "" and not rec_defs.has(recipe_id):
					errors.append("%s.recipe 引用了未知配方：%s" % [jp, recipe_id])
				var eco_work: String = String(jdef.get("eco_work", ""))
				if action == "eco":
					if not ["fish", "hunt", "raise", "slaughter"].has(eco_work):
						errors.append("%s.eco_work 必须是 fish/hunt/raise/slaughter" % jp)
				elif eco_work != "" and not ["fish", "hunt", "raise", "slaughter"].has(eco_work):
					errors.append("%s.eco_work 必须是 fish/hunt/raise/slaughter" % jp)
				var research_per_batch: float = 0.0
				if jdef.has("research_per_batch"):
					research_per_batch = _eco_num(jdef, "research_per_batch", jp, errors, 0.0, 100.0)
				if action == "research" and research_per_batch <= 0.0:
					errors.append("%s.research_per_batch 在 research 岗位必须大于 0" % jp)
				var job_out: Dictionary = {
					"name": name3, "description": String(jdef.get("description", "")),
					"action": action, "skill": skill3, "workplace": workplace,
					"work_seconds": _eco_pos(jdef, "work_seconds", jp, errors),
					"share": share, "min_slots": _pop_int(jdef, "min_slots", jp, errors, 0, 1000),
					"physical": _pop_bool(jdef, "physical", jp, errors, false),
					"requires_ecology": _pop_bool(jdef, "requires_ecology", jp, errors, false),
					"attr": _pop_num_map(jdef, "attr", jp, errors, 0.0, 1.0),
					"skill_affinity": _eco_num(jdef, "skill_affinity", jp, errors, 0.0, 1.0),
					"research_per_batch": research_per_batch,
					"recipe": recipe_id, "eco_work": eco_work,
				}
				for ak in ["strength", "dexterity", "perception"]:
					if not (job_out["attr"] as Dictionary).has(ak):
						errors.append("%s.attr.%s 必须存在" % [jp, ak])
				job_defs[jid] = job_out
			if share_sum <= 0.0:
				errors.append("jobs 的 share 总和必须大于 0")
	out["jobs"] = {"order": job_order, "defs": job_defs}

	if not errors.is_empty():
		return {"ok": false, "errors": errors, "value": {}}
	return {"ok": true, "errors": [], "value": out}
