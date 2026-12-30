extends RefCounted
## 微缩神明 · 模拟核心（稳定门面）
##
## P0-Core 起，模拟规则拆分到 scripts/sim/ 下的模块；本文件保留 v1 的公共
## 字段/方法/常量与 Sim.new() 门面，main.gd 与 tests 无需感知内部结构。
## 纯数据与规则：不依赖任何 Node / 渲染 / 输入 API，可 headless 运行。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const TimeModule = preload("res://scripts/sim/time.gd")
const Events = preload("res://scripts/sim/events.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const World = preload("res://scripts/sim/world.gd")
const Paths = preload("res://scripts/sim/pathfinding.gd")
const Technology = preload("res://scripts/sim/technology.gd")
const Economy = preload("res://scripts/sim/economy.gd")
const Population = preload("res://scripts/sim/population.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const SchedulerClass = preload("res://scripts/sim/scheduler.gd")
const RngStreamsClass = preload("res://scripts/sim/rng_streams.gd")
const Save = preload("res://scripts/sim/save.gd")
const Regions = preload("res://scripts/sim/regions.gd")
const WorldGen = preload("res://scripts/sim/worldgen.gd")
const Spatial = preload("res://scripts/sim/spatial_index.gd")
const FactionModule = preload("res://scripts/sim/faction.gd")
const RaceModule = preload("res://scripts/sim/race.gd")
const Ecology = preload("res://scripts/sim/ecology.gd")
const PopSystems = preload("res://scripts/sim/population_systems.gd")

# ------------------------------------------------------------
# v1 兼容导出：规则常量（仍可通过 Sim.X / sim.X 访问）
# ------------------------------------------------------------

const COLS := Cfg.COLS
const ROWS := Cfg.ROWS
const TILE := Cfg.TILE
const VIEW_W := Cfg.VIEW_W
const VIEW_H := Cfg.VIEW_H
const DAY_LENGTH := Cfg.DAY_LENGTH
const NIGHT_LENGTH := Cfg.NIGHT_LENGTH
const CYCLE := Cfg.CYCLE
const START_TOD := Cfg.START_TOD
const NIGHT_ALPHA := Cfg.NIGHT_ALPHA
const SIM_STEP := Cfg.SIM_STEP
const START_TOD_NIGHT_EPS := Cfg.START_TOD_NIGHT_EPS
const HUNGER_RATE := Cfg.HUNGER_RATE
const HUNGER_SLEEP_RATE := Cfg.HUNGER_SLEEP_RATE
const HUNGER_OUTSIDE_SLEEP_RATE := Cfg.HUNGER_OUTSIDE_SLEEP_RATE
const ENERGY_RATE := Cfg.ENERGY_RATE
const ENERGY_SLEEP_RATE := Cfg.ENERGY_SLEEP_RATE
const ENERGY_OUTSIDE_SLEEP_RATE := Cfg.ENERGY_OUTSIDE_SLEEP_RATE
const HUNGER_SEEK := Cfg.HUNGER_SEEK
const HUNGER_FULL := Cfg.HUNGER_FULL
const HUNGER_WAKE := Cfg.HUNGER_WAKE
const BITE_RELIEF := Cfg.BITE_RELIEF
const BITE_TIME := Cfg.BITE_TIME
const BUILD_TIME := Cfg.BUILD_TIME
const WALK_SPEED := Cfg.WALK_SPEED
const STARVE_LIMIT := Cfg.STARVE_LIMIT
const SITE_SEARCH_LIMIT := Cfg.SITE_SEARCH_LIMIT
const REGROW_TIME := Cfg.REGROW_TIME
const INITIAL_WOOD := Cfg.INITIAL_WOOD
const WOOD_PER_TREE := Cfg.WOOD_PER_TREE
const CHOP_TIME := Cfg.CHOP_TIME
const WOOD_REGROW_TIME := Cfg.WOOD_REGROW_TIME
const PERSONAL_WOOD_CAP := Cfg.PERSONAL_WOOD_CAP
const BASE_WOOD_STORAGE := Cfg.BASE_WOOD_STORAGE
const STOREHOUSE_WOOD_STORAGE := Cfg.STOREHOUSE_WOOD_STORAGE
const MOUNTAIN_WALK_COST := Cfg.MOUNTAIN_WALK_COST
const ORE_PER_TILE := Cfg.ORE_PER_TILE
const ORE_STONE_TARGET := Cfg.ORE_STONE_TARGET
const ORE_IRON_TARGET := Cfg.ORE_IRON_TARGET
const ORE_CARRY_CAP := Cfg.ORE_CARRY_CAP
const ORE_MINE_TIME := Cfg.ORE_MINE_TIME
const MINE_RANGE := Cfg.MINE_RANGE
const KNOWLEDGE_PER_RESIDENT := Cfg.KNOWLEDGE_PER_RESIDENT
const KNOWLEDGE_PER_TOWER := Cfg.KNOWLEDGE_PER_TOWER
const WRITING_KNOWLEDGE_MULT := Cfg.WRITING_KNOWLEDGE_MULT
const BASE_POPULATION_CAP := Cfg.BASE_POPULATION_CAP
const LAW_POPULATION_CAP := Cfg.LAW_POPULATION_CAP
const MIGRATION_HUNGER_LIMIT := Cfg.MIGRATION_HUNGER_LIMIT
const MIGRATION_MIN_BERRIES := Cfg.MIGRATION_MIN_BERRIES
const ERA3_HUNGER_LIMIT := Cfg.ERA3_HUNGER_LIMIT
const MAX_MIGRANTS_PER_DAWN := Cfg.MAX_MIGRANTS_PER_DAWN
const LAW_MAX_MIGRANTS_PER_DAWN := Cfg.LAW_MAX_MIGRANTS_PER_DAWN
const DIRS := Cfg.DIRS
# P1 B2 日历（72s 日保持 Cfg.CYCLE；100 日/年、25 日/季）。
const DAYS_PER_YEAR := TimeModule.DAYS_PER_YEAR
const DAYS_PER_SEASON := TimeModule.DAYS_PER_SEASON

# ------------------------------------------------------------
# 内容定义：由 data/*.json 经内容注册表加载（A2）
# 兼容镜像：仍可通过 Sim.ERA_NAMES / Sim.TECH_DEFS / Sim.TOOL_IDS / Sim.NAMES 访问
# ------------------------------------------------------------
static var ERA_NAMES: Dictionary = {}
static var ERA_DEFS: Dictionary = {}
static var TECH_ORDER: Array = []
static var TECH_DEFS: Dictionary = {}
static var TOOL_IDS: Array = []
static var TERRAIN_TOOLS: Array = []
static var NAMES: Array = []
static var RACE_ORDER: Array = []
static var RACE_DEFS: Dictionary = {}
static var RACE_DEFAULT: String = "human"
static var ECOLOGY: Dictionary = {}
static var ECOLOGY_STAGE_ORDER: Array = []
static var POPULATION: Dictionary = {}
static var POP_JOBS_ORDER: Array = []
static var POP_JOB_DEFS: Dictionary = {}
static var POP_RECIPE_ORDER: Array = []
static var POP_RECIPE_DEFS: Dictionary = {}
static var POP_ITEMS: Dictionary = {}

# 建筑成本（由 data/buildings.json 提供；v1 兼容导出）
static var WOOD_COST: int = 4
static var STOREHOUSE_COST: int = 4
static var TOWER_COST: int = 4
static var MINE_COST: int = 4


static func _static_init() -> void:
	if not Content.ensure_loaded():
		for e in Content.get_errors():
			push_error("内容注册表加载失败：%s" % String(e))
	_mirror_content()


static func _mirror_content() -> void:
	WOOD_COST = Content.building_cost("house")
	STOREHOUSE_COST = Content.building_cost("storehouse")
	TOWER_COST = Content.building_cost("tower")
	MINE_COST = Content.building_cost("mine")
	ERA_NAMES = Content.ERA_NAMES
	ERA_DEFS = Content.ERA_DEFS
	TECH_ORDER = Content.TECH_ORDER
	TECH_DEFS = Content.TECH_DEFS
	TOOL_IDS = Content.TOOL_IDS
	TERRAIN_TOOLS = Content.TERRAIN_TOOLS
	NAMES = Content.NAMES
	RACE_ORDER = Content.RACE_ORDER
	RACE_DEFS = Content.RACE_DEFS
	RACE_DEFAULT = Content.default_race_id()
	ECOLOGY = Content.ECOLOGY
	ECOLOGY_STAGE_ORDER = Content.ECOLOGY_STAGE_ORDER.duplicate() if Content.ECOLOGY_STAGE_ORDER is Array else []
	POPULATION = Content.POPULATION
	POP_JOBS_ORDER = Content.POP_JOBS_ORDER.duplicate()
	POP_JOB_DEFS = Content.POP_JOB_DEFS
	POP_RECIPE_ORDER = Content.POP_RECIPE_ORDER.duplicate()
	POP_RECIPE_DEFS = Content.POP_RECIPE_DEFS
	POP_ITEMS = Content.POP_ITEMS


## 重新加载 data/*.json 并刷新 Sim 的兼容镜像。工具/测试修改数据后调用。
## 返回 {"ok": bool, "errors": Array[String]}。
static func reload_content() -> Dictionary:
	var r: Dictionary = Content.reload_all()
	_mirror_content()
	return r


# 地图布局（v1 默认地图；后续由 P0-World B1 大世界生成替换）

const WATER_BODIES := [
	{"cx": 9.2, "cy": 24.4, "rx": 9.4, "ry": 5.8},
	{"cx": 38.8, "cy": 5.4, "rx": 6.8, "ry": 4.1},
	{"cx": 36.2, "cy": 25.2, "rx": 4.0, "ry": 2.7},
	{"cx": 3.1, "cy": 11.6, "rx": 3.0, "ry": 4.1}
]

const FOREST_BLOBS := [
	{"cx": 12.0, "cy": 7.0, "rx": 8.8, "ry": 5.2},
	{"cx": 39.2, "cy": 15.2, "rx": 6.4, "ry": 4.4},
	{"cx": 22.2, "cy": 24.3, "rx": 6.8, "ry": 3.2},
	{"cx": 25.0, "cy": 3.3, "rx": 4.8, "ry": 2.1},
	{"cx": 45.0, "cy": 25.5, "rx": 3.0, "ry": 3.2}
]

const MEADOW := {"x0": 20, "y0": 9, "x1": 32, "y1": 20}
const INITIAL_HOUSE := {"hx": 25, "hy": 11}
const INITIAL_BUSHES := [[29, 12], [22, 18], [31, 15]]

# 初始山脊：中心、椭圆半径、主矿种、山口方向（"y" = 横向山口，"x" = 纵向山口）。
# 位置避开初始房屋（25,11）、门廊、初始居民与三丛浆果；每片山脊内部留 2 格宽山口。
const MOUNTAIN_RIDGES := [
	{"cx": 13.0, "cy": 16.0, "rx": 2.8, "ry": 4.4, "ore": "stone", "pass": "y"},
	{"cx": 38.0, "cy": 19.0, "rx": 2.6, "ry": 4.2, "ore": "iron", "pass": "y"},
	{"cx": 27.0, "cy": 25.0, "rx": 3.4, "ry": 2.2, "ore": "stone", "pass": "x"}
]

# ------------------------------------------------------------
# v1 兼容导出：实体数据类
# ------------------------------------------------------------
const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site
const Faction = FactionModule.Faction
const Settlement = FactionModule.Settlement
const Race = RaceModule.Race

# ------------------------------------------------------------
# 运行状态
# ------------------------------------------------------------

var world: Array = []                 # [y][x] → Tile
var cols: int = COLS                  # 当前世界列数（legacy 48；大世界 144）
var rows: int = ROWS                  # 当前世界行数（legacy 30；大世界 60）
var world_mode: String = "legacy"     # "legacy"（v1 默认）| "big"（P0-World 6 区）
var world_seed: int = 0               # 大世界生成种子（legacy 恒 0）
var world_config: Dictionary = {}     # 大世界配置（seed/population/population_hz…）
var regions: Array = []               # 6 区矩形/邻接/主题（regions.gd 构建）
var region_of_tile: PackedInt32Array = PackedInt32Array()
var biome_map: Array = []             # [y][x] → 群系 id（B3；legacy 为空）
# P1-Eco：仅在大世界显式启用时非空；见 scripts/sim/ecology.gd。
var ecology_enabled: bool = false
var ecology_state: Dictionary = {}
var population_enabled: bool = false
var population_state: Dictionary = {}
var _pop_runtime: Dictionary = {}       # P1-Pop 派生缓存（不入档）
var _region_tick_lists: Array = []    # 每步按区域分区的个体列表（派生，不入档）
var _region_step_counts: PackedInt32Array = PackedInt32Array()
var _region_person_ticks: Dictionary = {}
var _track_person_ticks: bool = false
var _spatial_person_buckets: Dictionary = {}
var _spatial_tile_persons: Dictionary = {}
var _spatial_cell_cols: int = 0
var _spatial_ready: bool = false
var _profile_paths: bool = false
var _path_calls: int = 0
var _path_usec: int = 0
var _profile_region: bool = false
var _region_time_usec: Array = []
var _region_time_calls: Array = []
var _dispatch_time_usec: int = 0
var _dispatch_calls: int = 0
var _profile_core: bool = false
var _core_usec: Dictionary = {}
var houses: Array[House] = []
var structures: Array[Structure] = []
var sites: Array[Site] = []
var persons: Array[Person] = []

var house_by_id: Dictionary = {}
var structure_by_id: Dictionary = {}
var site_by_id: Dictionary = {}
var person_by_id: Dictionary = {}

var house_map: PackedInt32Array = PackedInt32Array()
var structure_map: PackedInt32Array = PackedInt32Array()
var site_map: PackedInt32Array = PackedInt32Array()

var next_house_id: int = 1
var next_structure_id: int = 1
var next_site_id: int = 1
var next_person_id: int = 1
var name_cursor: int = 0
var total_berries: int = 0

# F1 势力/聚落容器。默认势力 id=1 / 默认聚落 id=1 承载 legacy v1 全局状态；
# 多势力/多聚落通过新 API 访问（不改变默认字段指向）。
const DEFAULT_FACTION_ID := FactionModule.DEFAULT_FACTION_ID
const DEFAULT_SETTLEMENT_ID := FactionModule.DEFAULT_SETTLEMENT_ID
const default_faction_id := DEFAULT_FACTION_ID        # 兼容小写访问（Faction 模块/测试）
const default_settlement_id := DEFAULT_SETTLEMENT_ID
var factions: Dictionary = {}          # faction_id -> Faction
var settlements: Dictionary = {}       # settlement_id -> Settlement
var next_faction_id: int = DEFAULT_FACTION_ID + 1
var next_settlement_id: int = DEFAULT_SETTLEMENT_ID + 1
var _default_faction = null            # Faction 缓存（默认势力）
var _default_settlement = null         # Settlement 缓存（默认聚落）
var _faction_members: Dictionary = {}  # 派生索引 fid -> {person_id: true}
var _settlement_members: Dictionary = {} # 派生索引 sid -> {person_id: true}
static var _empty_techs: Array[String] = []

# v1 兼容全局字段：属性转发到默认聚落/默认势力（读写语义与 v1 一致）。
# - 木/石/铁/库存 → 默认聚落 Settlement
# - 知识/时代/科技/研究 → 默认势力 Faction
var wood: int:
	get:
		return int(_default_settlement.wood) if _default_settlement != null else 0
	set(value):
		if _default_settlement != null:
			_default_settlement.wood = value

var stone: int:
	get:
		return int(_default_settlement.stone) if _default_settlement != null else 0
	set(value):
		if _default_settlement != null:
			_default_settlement.stone = value

var iron: int:
	get:
		return int(_default_settlement.iron) if _default_settlement != null else 0
	set(value):
		if _default_settlement != null:
			_default_settlement.iron = value

var knowledge: float:
	get:
		return float(_default_faction.knowledge) if _default_faction != null else 0.0
	set(value):
		if _default_faction != null:
			_default_faction.knowledge = value

var era: int:
	get:
		return int(_default_faction.era) if _default_faction != null else 1
	set(value):
		if _default_faction != null:
			_default_faction.era = value

var researched_techs: Array[String]:
	get:
		if _default_faction != null:
			return _default_faction.researched_techs
		return _empty_techs
	set(value):
		if _default_faction != null:
			_default_faction.researched_techs = value

var current_research: String:
	get:
		return String(_default_faction.current_research) if _default_faction != null else ""
	set(value):
		if _default_faction != null:
			_default_faction.current_research = value

var research_progress: float:
	get:
		return float(_default_faction.research_progress) if _default_faction != null else 0.0
	set(value):
		if _default_faction != null:
			_default_faction.research_progress = value

var day: int = 1
var tod: float = START_TOD
var sim_time: float = 0.0
var terrain_rev: int = 0          # 地形基底（草地/森林/水域）变化版本号，供绘制缓存失效

var logs: Array[Dictionary] = []       # 最新在前 {text,type,time}
var pending_toasts: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var _scheduler: SchedulerClass = null
var _rngs: RngStreamsClass = null


func _init() -> void:
	_scheduler = SchedulerClass.new()
	_register_core_systems()
	rng.randomize()
	_rngs = RngStreamsClass.new(rng)
	reset()

# ------------------------------------------------------------
# 初始化 / 重置
# ------------------------------------------------------------

func reset() -> void:
	Ecology.clear(self)
	PopSystems.clear(self)
	FactionModule.reset_for_world(self)
	houses.clear()
	structures.clear()
	sites.clear()
	persons.clear()
	house_by_id.clear()
	structure_by_id.clear()
	site_by_id.clear()
	person_by_id.clear()
	next_house_id = 1
	next_structure_id = 1
	next_site_id = 1
	next_person_id = 1
	name_cursor = 0
	day = 1
	tod = START_TOD
	sim_time = 0.0
	wood = INITIAL_WOOD
	stone = 0
	iron = 0
	knowledge = 0.0
	era = 1
	researched_techs.clear()
	current_research = ""
	research_progress = 0.0
	logs.clear()
	pending_toasts.clear()
	_scheduler.reset_accumulators()

	if world_mode == "big":
		cols = Cfg.COLS * 3
		rows = Cfg.ROWS * 2
		Regions.build_layout(self)
		WorldGen.generate(self)
		WorldGen.seed_population(self)
		_regions_initial_dispatch()
		_apply_region_phase_offsets()
		if bool(world_config.get("ecology", false)):
			var er: Dictionary = Ecology.attach(self)
			if not bool(er.get("ok", false)):
				push_error("P1-Eco 挂载失败：%s" % String(er.get("reason", "")))
		if bool(world_config.get("population_systems", false)):
			var pr: Dictionary = PopSystems.attach(self)
			if not bool(pr.get("ok", false)):
				push_error("P1-Pop 挂载失败：%s" % String(pr.get("reason", "")))
		terrain_rev += 1
		_log("大世界生成完毕：%d 位居民，%d 座房屋。" % [persons.size(), houses.size()], "nature")
		return

	cols = COLS
	rows = ROWS
	_generate_tiles()
	terrain_rev += 1

	var hx: int = INITIAL_HOUSE["hx"]
	var hy: int = INITIAL_HOUSE["hy"]
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			_strip_tile_to_grass(world[yy][xx])
	_strip_tile_to_grass(world[hy + 3][hx + 1])

	var home := _make_house_record(hx, hy, -1)
	recount_berries()
	rebuild_occupancy()

	_add_person({"name": "阿赤", "tx": 30, "ty": 17, "hunger": 72.0, "energy": 88.0, "idle_timer": 0.05})
	_add_person({"name": "小丹", "tx": 22, "ty": 16, "hunger": 58.0, "energy": 80.0, "idle_timer": 0.10})
	var tao := _add_person({"name": "陶陶", "tx": 26, "ty": 15, "hunger": 40.0, "energy": 76.0, "idle_timer": 0.15})

	home.owner_id = tao.id
	tao.home_id = home.id

	recount_berries()
	_log("新世界生成完毕：3 位居民，1 座房子。", "nature")


# ------------------------------------------------------------
# F1 势力/聚落（默认映射、多势力/多聚落、归属查询；不实现行为）
# ------------------------------------------------------------

## 刷新默认势力/聚落对象缓存（容器变更/读档后由 Faction 模块调用）。
func _refresh_default_refs() -> void:
	_default_faction = factions.get(DEFAULT_FACTION_ID, null)
	_default_settlement = settlements.get(DEFAULT_SETTLEMENT_ID, null)


func default_faction():
	return _default_faction


func default_settlement():
	return _default_settlement


func faction(faction_id: int):
	return factions.get(faction_id, null)


func settlement(settlement_id: int):
	return settlements.get(settlement_id, null)


func faction_count() -> int:
	return factions.size()


func settlement_count() -> int:
	return settlements.size()


## 创建势力；返回 {"ok", "faction", "id", "reason"}。可选字段见 faction.gd。
func create_faction(opts: Dictionary = {}) -> Dictionary:
	return FactionModule.create_faction(self, opts)


## 创建聚落；返回 {"ok", "settlement", "id", "reason"}。可选字段见 faction.gd。
func create_settlement(opts: Dictionary = {}) -> Dictionary:
	var eco_track: bool = Ecology.is_active(self)
	if eco_track:
		Ecology.external_begin(self)
	var res: Dictionary = FactionModule.create_settlement(self, opts)
	if eco_track:
		Ecology.external_end(self, "聚落初始库存/新聚落", false)
		# E-R2-1：仅在新建成功时显式建立 0.0 食物账户；只读与失败路径绝不惰性建键。
		if bool(res.get("ok", false)):
			Ecology.ensure_settlement_account(self, int(res.get("id", -1)))
	return res


## 把居民分配到聚落（同时归属该聚落的势力）；返回 {"ok", "reason"}。
func assign_person_to_settlement(p, settlement_id: int) -> Dictionary:
	if population_enabled:
		return PopSystems.assign_person_to_settlement(self, p, settlement_id)
	return FactionModule.assign_person(self, p, settlement_id)


func assign_house_to_settlement(h, settlement_id: int) -> Dictionary:
	if population_enabled:
		return PopSystems.assign_house_to_settlement(self, h, settlement_id)
	return FactionModule.assign_house(self, h, settlement_id)


func assign_structure_to_settlement(st, settlement_id: int) -> Dictionary:
	return FactionModule.assign_structure(self, st, settlement_id)


func assign_site_to_settlement(s, settlement_id: int) -> Dictionary:
	return FactionModule.assign_site(self, s, settlement_id)


## 设置居民种族（E1）；校验种族 id 并维护势力种族计数。
func set_person_race(p, race_id: String) -> Dictionary:
	if population_enabled:
		return PopSystems.set_person_race(self, p, race_id)
	return FactionModule.set_person_race(self, p, race_id)


func faction_members(faction_id: int) -> Array:
	return FactionModule.faction_members(self, faction_id)


func settlement_members(settlement_id: int) -> Array:
	return FactionModule.settlement_members(self, settlement_id)


func faction_population(faction_id: int) -> int:
	return FactionModule.faction_population(self, faction_id)


func settlement_population(settlement_id: int) -> int:
	return FactionModule.settlement_population(self, settlement_id)


func faction_race_counts(faction_id: int) -> Dictionary:
	var f = factions.get(faction_id, null)
	return f.race_counts.duplicate() if f != null else {}


func settlement_race_counts(settlement_id: int) -> Dictionary:
	return FactionModule.settlement_race_counts(self, settlement_id)


func faction_stats(faction_id: int) -> Dictionary:
	return FactionModule.faction_stats(self, faction_id)


func settlement_stats(settlement_id: int) -> Dictionary:
	return FactionModule.settlement_stats(self, settlement_id)


func faction_structure_count(faction_id: int, kind: String) -> int:
	return FactionModule.faction_structure_count(self, faction_id, kind)


func settlement_wood_capacity(settlement_id: int) -> int:
	return FactionModule.settlement_wood_capacity(self, settlement_id)


func faction_has_tech(faction_id: int, tech_id: String) -> bool:
	return FactionModule.faction_has_tech(self, faction_id, tech_id)


## 区域归属：势力宣称/放弃（同一区域只能属于一个势力）。
func set_faction_region(faction_id: int, region_id: int, owned: bool = true) -> Dictionary:
	return FactionModule.set_faction_region(self, faction_id, region_id, owned)


## 设置聚落所在区域（-1 = 无单一区域）；区域无主时会自动归属其势力。
func set_settlement_region(settlement_id: int, region_id: int) -> Dictionary:
	return FactionModule.set_settlement_region(self, settlement_id, region_id)


## 区域归属的势力 id；无主返回 0。
func region_owner(region_id: int) -> int:
	return FactionModule.region_owner(self, region_id)


## 是否包含超出 legacy 默认状态的 F1/E1 状态（存档据此刻选择写 v1/v2 或 v3）。
func has_extended_faction_state() -> bool:
	return FactionModule.has_extended_state(self)


## 从实体/聚落实体重建派生索引与种族计数（读档/归属调整后调用）。
func rebuild_affiliation_indexes() -> void:
	FactionModule.rebuild_indexes(self)


# --- 内部钩子：实体归属登记/标签 ---

func _register_person_affiliation(p) -> void:
	FactionModule.register_person(self, p)


func _unregister_person_affiliation(p) -> void:
	FactionModule.unregister_person(self, p)


## 给新建的房屋/建筑/工地打上默认（或指定）聚落/势力归属。
func _tag_entity(e, settlement_id: int = -1) -> void:
	var sid: int = settlement_id
	if sid < 0 or not settlements.has(sid):
		sid = DEFAULT_SETTLEMENT_ID
	e.settlement_id = sid
	var s = settlements.get(sid, null)
	e.faction_id = int(s.faction_id) if s != null else DEFAULT_FACTION_ID


# ------------------------------------------------------------
# E1 种族访问（只读数据；不实现行为）
# ------------------------------------------------------------

func race_def(id: String) -> Dictionary:
	return Content.race_def(id)


func race_ids() -> Array:
	return Content.race_ids()


func default_race_id() -> String:
	return Content.default_race_id()


func race_name(id: String) -> String:
	return Content.race_name(id)


func race_color(id: String) -> String:
	return Content.race_color(id)


func has_race(id: String) -> bool:
	return Content.has_race(id)


# ------------------------------------------------------------
# 世界模式 / 6 区大世界（P0-World A5/B1）
# ------------------------------------------------------------

func is_big_world() -> bool:
	return world_mode == "big"


## 显式切换世界模式：默认 legacy v1；"big" 走 6 区 144×60 大世界。
## 返回 {"ok": bool, "mode": String, ...}。legacy 默认行为不变。
func configure_world_mode(mode: String, options: Dictionary = {}) -> Dictionary:
	if mode == "legacy":
		world_mode = "legacy"
		world_config = {}
		world_seed = 0
		_track_person_ticks = false
		cols = COLS
		rows = ROWS
		regions = []
		region_of_tile = PackedInt32Array()
		biome_map = []
		_region_tick_lists = []
		_region_step_counts = PackedInt32Array()
		_region_person_ticks = {}
		_install_legacy_systems()
		reset()
		return {"ok": true, "mode": "legacy", "cols": cols, "rows": rows}
	if mode == "big":
		return configure_big_world(options)
	return {"ok": false, "reason": "未知世界模式：%s（可用 legacy / big）。" % mode}


## 创建 6 区（3×2，48×30/区，总 144×60）大世界。
## options: seed(默认 20261229)、population(默认 0，夹具需显式指定 500)、
## housing("grid" 默认)、population_hz(默认 5Hz；0=连续/30Hz)、
## ecology_hz(默认 1Hz；未启用生态时为旧浆果/木材再生频率，0=连续/30Hz；
## 启用生态时为 ecology.core 频率，会被夹到 ≥0.05Hz，见 _install_ecology_systems)、
## ecology(bool，默认 false；仅大世界；显式 true 才挂载生态并写 v4)、track_person_ticks(bool)。
## 默认保留 legacy：本方法不会被自动调用。
func configure_big_world(options: Dictionary = {}) -> Dictionary:
	var seed_value: int = int(options.get("seed", options.get("world_seed", 0)))
	if seed_value == 0:
		seed_value = 20261229
	world_mode = "big"
	world_config = options.duplicate(true)
	world_config["seed"] = seed_value
	world_config["population"] = int(options.get("population", 0))
	world_config["housing"] = String(options.get("housing", "grid"))
	world_config["population_hz"] = float(options.get("population_hz", 5.0))
	world_config["ecology_hz"] = float(options.get("ecology_hz", 1.0))
	# P1-Eco 默认关闭：保持 P0 大世界行为/档版本/旧测试；需要生态时显式传 ecology=true。
	world_config["ecology"] = bool(options.get("ecology", false))
	# P1-Pop 默认关闭；启用 Pop 需要 Eco 的 v4/食物/动物工作接口，自动把 ecology 打开。
	# 只有显式启用时才写入 Pop 配置，避免改变默认大世界/P0/Eco-only 的 world_config 签名。
	if bool(options.get("population_systems", false)):
		world_config["population_systems"] = true
		world_config["ecology"] = true
		world_config["population_systems_hz"] = float(options.get("population_systems_hz", 1.0))
		world_config["polities"] = clampi(int(options.get("polities", 1)), 1, 3)
		world_config["auto_marry"] = bool(options.get("auto_marry", true))
		if options.get("race_mix", null) is Dictionary:
			world_config["race_mix"] = (options["race_mix"] as Dictionary).duplicate(true)
		if options.has("population_cap"):
			world_config["population_cap"] = int(options["population_cap"])
	world_config["track_person_ticks"] = bool(options.get("track_person_ticks", false))
	world_seed = seed_value
	_track_person_ticks = bool(world_config["track_person_ticks"])
	cols = Cfg.COLS * 3
	rows = Cfg.ROWS * 2
	set_seed(seed_value)
	_install_big_systems()
	reset()
	return {
		"ok": true,
		"mode": "big",
		"seed": seed_value,
		"cols": cols,
		"rows": rows,
		"regions": Regions.region_count(),
		"persons": persons.size(),
		"houses": houses.size(),
	}


func _install_region_systems() -> void:
	# 清理旧注册，避免重复 id。
	if _scheduler.has_system("region.dispatch"):
		_scheduler.unregister("region.dispatch")
	for key in Content.REGION_ORDER:
		var id: String = "region.%s.population" % String(key)
		if _scheduler.has_system(id):
			_scheduler.unregister(id)
	if _scheduler.has_system("core.population"):
		_scheduler.unregister("core.population")
	_set_core_regrowth(float(world_config.get("ecology_hz", 1.0)))
	var hz: float = float(world_config.get("population_hz", 0.0))
	# dispatch 放在各区域系统之后：区域先把上一步的分区快照各自 tick 完，
	# 再由 dispatch 为下一步重建快照；这样跨区移动也不会在一步内漏 tick/重复 tick。
	_scheduler.register("region.dispatch", hz, Callable(self, "_region_dispatch_step"), 300)
	for idx in range(Content.REGION_ORDER.size()):
		var key2: String = String(Content.REGION_ORDER[idx])
		_scheduler.register(
			"region.%s.population" % key2,
			hz,
			Callable(self, "_region_step").bind(idx),
			210 + idx
		)


func _install_legacy_systems() -> void:
	if _scheduler.has_system("region.dispatch"):
		_scheduler.unregister("region.dispatch")
	if _scheduler.has_system("ecology.core"):
		_scheduler.unregister("ecology.core")
	if _scheduler.has_system("population.core"):
		_scheduler.unregister("population.core")
	for key in Content.REGION_ORDER:
		var id: String = "region.%s.population" % String(key)
		if _scheduler.has_system(id):
			_scheduler.unregister(id)
	if not _scheduler.has_system("core.population"):
		_scheduler.register("core.population", 0.0, Callable(self, "_core_step_population"), 60)
	_set_core_regrowth(0.0)


func _install_big_systems() -> void:
	_install_region_systems()
	if bool(world_config.get("ecology", false)):
		_install_ecology_systems()
	else:
		if _scheduler.has_system("ecology.core"):
			_scheduler.unregister("ecology.core")
	if bool(world_config.get("population_systems", false)):
		_install_population_systems()
	else:
		if _scheduler.has_system("population.core"):
			_scheduler.unregister("population.core")


## 浆果/木材再生属于世界“生态”频率：legacy 保持 30Hz 连续；大世界默认 1Hz，
## 以降低 144×60 全图扫描成本（不停止生态、不改变个体存在性）。
func _set_core_regrowth(hz: float) -> void:
	for id in ["core.berries", "core.wood"]:
		if _scheduler.has_system(id):
			_scheduler.unregister(id)
	if bool(world_config.get("ecology", false)):
		# 生态启用时由 ecology.core 唯一负责再生，禁止与旧 core.berries/core.wood 叠加。
		return
	_scheduler.register("core.berries", hz, Callable(self, "_core_step_berries"), 20)
	_scheduler.register("core.wood", hz, Callable(self, "_core_step_wood"), 30)


## 注册生态低 Hz 系统（order 15：晚于 core.time，早于 knowledge/research 与个体）。
## 默认 ecology_hz=1.0；若配置为 0/过小则至少 0.05Hz，避免 30Hz 全图扫描。
func _install_ecology_systems() -> void:
	if _scheduler.has_system("ecology.core"):
		_scheduler.unregister("ecology.core")
	var hz: float = float(world_config.get("ecology_hz", 1.0))
	if hz < 0.05:
		hz = 0.05
	_scheduler.register("ecology.core", hz, Callable(self, "_eco_step"), 15)


func _eco_step(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_core else 0
	Ecology.tick(self, dt)
	if _profile_core:
		_core_usec["ecology"] = Time.get_ticks_usec() - t0


## 注册 P1-Pop 生命周期/需求/岗位 1Hz 系统（order 100：晚于 Eco，早于区域个体 210+）。
func _install_population_systems() -> void:
	if _scheduler.has_system("population.core"):
		_scheduler.unregister("population.core")
	var hz: float = float(world_config.get("population_systems_hz", 1.0))
	if hz < 0.05:
		hz = 0.05
	_scheduler.register("population.core", hz, Callable(self, "_pop_step"), 100)


func _pop_step(dt: float) -> void:
	PopSystems.tick(self, dt)


func _region_dispatch_step(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_region else 0
	Regions.dispatch_population(self, dt)
	if world_mode == "big":
		Spatial.rebuild(self)
	if _profile_region:
		_dispatch_time_usec = int(_dispatch_time_usec) + (Time.get_ticks_usec() - t0)
		_dispatch_calls = int(_dispatch_calls) + 1


func _region_step(dt: float, region_idx: int) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_region else 0
	Regions.tick_region_population(self, region_idx, dt)
	if _profile_region:
		while _region_time_usec.size() <= region_idx:
			_region_time_usec.append(0)
			_region_time_calls.append(0)
		_region_time_usec[region_idx] = int(_region_time_usec[region_idx]) + (Time.get_ticks_usec() - t0)
		_region_time_calls[region_idx] = int(_region_time_calls[region_idx]) + 1


func _regions_initial_dispatch() -> void:
	Regions.dispatch_population(self, 0.0)
	Spatial.rebuild(self)


## hz>0 时把 6 个区域系统的首 tick 错开到不同 1/30 帧：
## region r_i 的首 tick 在帧 (N-i) 触发，dispatch 在帧 N（所有区域 tick 之后）刷新。
## 这样 500 人的 AI/寻路峰值被分到 6 个帧，且每个体每 period 仍恰好 tick 一次。
func _apply_region_phase_offsets() -> void:
	var hz: float = float(world_config.get("population_hz", 0.0))
	if hz <= 0.0:
		return
	var period: float = 1.0 / hz
	var count: int = Content.REGION_ORDER.size()
	if count <= 0:
		return
	var dt: float = Cfg.SIM_STEP
	var frames: int = maxi(1, int(round(period / dt)))
	_scheduler.set_accumulator("region.dispatch", 0.0)
	for idx in range(count):
		var key: String = String(Content.REGION_ORDER[idx])
		var slot: int = idx % frames
		_scheduler.set_accumulator("region.%s.population" % key, period - float(slot + 1) * dt)


func _rebuild_region_tick_lists() -> void:
	Regions.dispatch_population(self, 0.0)


## 为读档准备运行模式（不生成世界；由 Save.apply_document 在导入调度器状态前调用）。
func _prepare_mode_for_load(mode: String, config: Dictionary = {}) -> void:
	Ecology.clear(self)
	PopSystems.clear(self)
	if mode == "big":
		world_mode = "big"
		world_config = config.duplicate(true)
		world_seed = int(world_config.get("seed", world_seed))
		_track_person_ticks = bool(world_config.get("track_person_ticks", false))
		cols = Cfg.COLS * 3
		rows = Cfg.ROWS * 2
		Regions.build_layout(self)
		_install_big_systems()
	else:
		world_mode = "legacy"
		world_config = {}
		world_seed = 0
		_track_person_ticks = false
		cols = COLS
		rows = ROWS
		regions = []
		region_of_tile = PackedInt32Array()
		biome_map = []
		_install_legacy_systems()


func region_count() -> int:
	return Regions.region_count()


func get_region(idx: int) -> Dictionary:
	var r: Dictionary = Regions.region_rect(self, idx)
	if r.is_empty():
		return {}
	var out: Dictionary = r.duplicate(true)
	out["population"] = Regions.population_in_region(self, idx).size()
	out["step_count"] = int(_region_step_counts[idx]) if idx >= 0 and idx < _region_step_counts.size() else 0
	return out


func region_key(idx: int) -> String:
	var r: Dictionary = Regions.region_rect(self, idx)
	return String(r.get("key", "")) if not r.is_empty() else ""


func region_at_tile(x: int, y: int) -> int:
	return Regions.region_at_tile(self, x, y)


func region_at_point(px: float, py: float) -> int:
	return Regions.region_at_point(self, px, py)


func region_adjacency() -> Array:
	if world_mode != "big":
		return []
	return Regions.region_adjacency(self)


func region_path(from_idx: int, to_idx: int) -> Array:
	if world_mode != "big":
		return []
	return Regions.region_path(self, from_idx, to_idx)


func persons_in_region(idx: int) -> Array:
	if world_mode != "big":
		return []
	return Regions.population_in_region(self, idx)


func person_region(p: Person) -> int:
	if world_mode != "big":
		return -1
	return Regions.region_of_person(self, p)


func biome_at(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= cols or y >= rows or y >= biome_map.size() or x >= biome_map[y].size():
		return ""
	return String(biome_map[y][x])


## 大世界生成统计（B1）；legacy 返回空。
func world_generation_summary() -> Dictionary:
	if world_mode != "big":
		return {}
	var v: Dictionary = WorldGen.validate_world(self)
	return {"ok": v["ok"], "errors": v["errors"], "stats": v["stats"]}


# ------------------------------------------------------------
# 空间索引（A6，只读派生索引）
# ------------------------------------------------------------

func spatial_rebuild() -> Dictionary:
	return Spatial.rebuild(self)


func spatial_query_rect(x0: int, y0: int, x1: int, y1: int, ignore_id: int = -1) -> Array:
	return Spatial.query_rect(self, x0, y0, x1, y1, ignore_id)


func spatial_query_radius(cx: int, cy: int, radius: int, ignore_id: int = -1) -> Array:
	return Spatial.query_radius(self, cx, cy, radius, ignore_id)


func spatial_nearest_person(cx: int, cy: int, radius: int = 8, ignore_id: int = -1):
	return Spatial.nearest_person(self, cx, cy, radius, ignore_id)


func spatial_stats() -> Dictionary:
	return Spatial.stats(self)


## I2 基准：开启/读取寻路统计（只记录调用次数与耗时，不改变规则）。
func start_path_profile() -> void:
	_profile_paths = true
	_path_calls = 0
	_path_usec = 0


func stop_path_profile() -> void:
	_profile_paths = false


func get_path_profile() -> Dictionary:
	return {"calls": _path_calls, "usec": _path_usec}


func start_region_profile() -> void:
	_profile_region = true
	_region_time_usec = []
	_region_time_calls = []
	_dispatch_time_usec = 0
	_dispatch_calls = 0


func get_region_profile() -> Dictionary:
	return {
		"region_usec": _region_time_usec.duplicate(),
		"region_calls": _region_time_calls.duplicate(),
		"dispatch_usec": _dispatch_time_usec,
		"dispatch_calls": _dispatch_calls,
	}


func start_core_profile() -> void:
	_profile_core = true
	_core_usec = {}


func get_core_profile() -> Dictionary:
	return _core_usec.duplicate()


# ------------------------------------------------------------
# 小型确定性哈希（与网页版的 mulberry 风格 32 位哈希一致）
# ------------------------------------------------------------

func _imul32(a: int, b: int) -> int:
	return Hashing.imul32(a, b)


func hash01(x: int, y: int, salt: int) -> float:
	return Hashing.hash01(x, y, salt)


# ------------------------------------------------------------
# 时间
# ------------------------------------------------------------

func hour_at(t: float) -> float:
	return TimeModule.hour_at(t)


func format_clock(t: float = -1.0) -> String:
	return TimeModule.format_clock(tod, t)


func is_night() -> bool:
	return TimeModule.is_night(tod)


func get_phase(t: float = -1.0) -> String:
	return TimeModule.get_phase(tod, t)


func darkness_at(t: float) -> float:
	return TimeModule.darkness_at(t)


# ------------------------------------------------------------
# 日志 / 提示
# ------------------------------------------------------------

func _log(text: String, type: String = "info") -> void:
	Events.log(self, text, type)


func _toast(text: String, tone: String = "info") -> void:
	Events.toast(self, text, tone)


func _kind_name(kind: String) -> String:
	return Economy._kind_name(self, kind)


func _site_wood_cost(kind: String) -> int:
	return Economy._site_wood_cost(self, kind)


func get_person_state_info(p: Person) -> Dictionary:
	return Population.get_person_state_info(self, p)


## 给“查看”功能使用的工作目标摘要（会显示在观察台）。
func get_person_work_target(p: Person) -> String:
	return Population.get_person_work_target(self, p)


func compute_stats() -> Dictionary:
	var sum := 0.0
	var inside := 0
	var homeless := 0
	var builders := 0
	var blueprints := 0
	var held_wood := 0
	for p in persons:
		sum += p.hunger
		held_wood += p.held_wood
		if p.inside:
			inside += 1
		if p.home_id == -1 or not house_by_id.has(p.home_id):
			homeless += 1
		if p.site_id != -1:
			builders += 1
	for s in sites:
		if s.owner_id == -1:
			blueprints += 1
	return {
		"population": persons.size(),
		"houses": houses.size(),
		"storehouses": storehouse_count(),
		"towers": tower_count(),
		"mines": structure_count("mine"),
		"stone": stone,
		"iron": iron,
		"stone_target": ORE_STONE_TARGET,
		"iron_target": ORE_IRON_TARGET,
		"wood": total_wood(),
		"wood_stock": wood,
		"wood_cap": wood_capacity(),
		"held_wood": held_wood,
		"reserve_target": wood_reserve_target(),
		"knowledge": knowledge,
		"knowledge_rate": knowledge_rate(),
		"era": era,
		"era_name": String(ERA_NAMES[era]),
		"science": researched_techs.size(),
		"research": current_research,
		"blueprints": blueprints,
		"berry_units": total_berries,
		"avg_hunger": (sum / float(persons.size())) if persons.size() > 0 else 0.0,
		"inside": inside,
		"homeless": homeless,
		"builders": builders,
		"sites": sites.size()
	}


func count_berries_now() -> int:
	return World.count_berries_now(self)


func recount_berries() -> int:
	return World.recount_berries(self)


# ------------------------------------------------------------
# 木材库存 / 个人携带 / 仓库容量
# ------------------------------------------------------------

func wood_capacity() -> int:
	return Economy.wood_capacity(self)


func total_wood() -> int:
	return Economy.total_wood(self)


## 村庄希望保有的木材总量（库存 + 随身）。随着人口增加，储备目标会提高，
## 从而自然需要更多仓库。
func wood_reserve_target() -> int:
	return Economy.wood_reserve_target(self)


func _active_storehouse_sites() -> int:
	return Economy._active_storehouse_sites(self)


func _deposit_held_wood(p: Person) -> int:
	return Economy._deposit_held_wood(self, p)


# ------------------------------------------------------------
# 科技 / 时代 / 知识
# ------------------------------------------------------------

func has_tech(id: String) -> bool:
	return Technology.has_tech(self, id)


func tech_count_in_era(target_era: int) -> int:
	return Technology.tech_count_in_era(self, target_era)


func era_techs_done(target_era: int) -> int:
	return Technology.era_techs_done(self, target_era)


func techs_for_era(target_era: int) -> Array:
	return Technology.techs_for_era(self, target_era)


func get_tech_status(id: String) -> Dictionary:
	return Technology.get_tech_status(self, id)


func start_research(id: String) -> Dictionary:
	return Technology.start_research(self, id)


func _advance_research(dt: float) -> void:
	Technology._advance_research(self, dt)


func knowledge_rate() -> float:
	return Technology.knowledge_rate(self)


func _advance_knowledge(dt: float) -> void:
	Technology._advance_knowledge(self, dt)


func structure_count(kind: String) -> int:
	return Economy.structure_count(self, kind)


func storehouse_count() -> int:
	return Economy.storehouse_count(self)


func tower_count() -> int:
	return Economy.tower_count(self)


func _active_sites_of_kind(kind: String) -> int:
	return Economy._active_sites_of_kind(self, kind)


func homeless_count() -> int:
	return Population.homeless_count(self)


func avg_hunger() -> float:
	return Population.avg_hunger(self)


func personal_cap() -> int:
	return Economy.personal_cap(self)


func chop_time() -> float:
	return Economy.chop_time(self)


func build_time() -> float:
	return Economy.build_time(self)


func base_storage() -> int:
	return Economy.base_storage(self)


func warehouse_storage() -> int:
	return Economy.warehouse_storage(self)


func berry_regrow_time() -> float:
	return Economy.berry_regrow_time(self)


func population_cap() -> int:
	return Economy.population_cap(self)


func migration_per_dawn() -> int:
	return Economy.migration_per_dawn(self)


func migration_hunger_limit() -> float:
	return Economy.migration_hunger_limit(self)


func get_era_requirements(target_era: int) -> Array:
	return Technology.get_era_requirements(self, target_era)


func can_advance_era() -> bool:
	return Technology.can_advance_era(self)


func advance_era() -> bool:
	return Technology.advance_era(self)

# ------------------------------------------------------------
# 地图生成
# ------------------------------------------------------------

func _is_water_shape(x: int, y: int) -> bool:
	return World._is_water_shape(self, x, y)


func _is_forest_shape(x: int, y: int) -> bool:
	return World._is_forest_shape(self, x, y)


func _is_in_meadow(x: int, y: int) -> bool:
	return World._is_in_meadow(self, x, y)


## 返回该格所在的山脊索引；-1 表示不是山地。山脊中央留 2 格宽山口。
func _mountain_ridge_at(x: int, y: int) -> int:
	return World._mountain_ridge_at(self, x, y)


func _generate_tiles() -> void:
	World._generate_tiles(self)


func _strip_tile_to_grass(t: Tile) -> void:
	World._strip_tile_to_grass(self, t)

# ------------------------------------------------------------
# 网格与占用
# ------------------------------------------------------------

func _in_bounds(x: int, y: int) -> bool:
	return World._in_bounds(self, x, y)


func rebuild_occupancy() -> void:
	World.rebuild_occupancy(self)


func can_walk(x: int, y: int) -> bool:
	return World.can_walk(self, x, y)


func is_porch_or_work(x: int, y: int) -> bool:
	return World.is_porch_or_work(self, x, y)


func person_tile(p: Person) -> Vector2i:
	return Population.person_tile(self, p)


func person_at_tile(x: int, y: int, ignore_id: int = -1) -> Person:
	return Population.person_at_tile(self, x, y, ignore_id)


func is_terrain_tool(tool: String) -> bool:
	return World.is_terrain_tool(self, tool)


func get_brush_tiles(cx: int, cy: int, size: int) -> Array[Vector2i]:
	return World.get_brush_tiles(self, cx, cy, size)


func get_tile_info(x: int, y: int) -> Dictionary:
	return World.get_tile_info(self, x, y)


func is_food_tile(x: int, y: int) -> bool:
	return World.is_food_tile(self, x, y)


func is_wood_tile(x: int, y: int) -> bool:
	return World.is_wood_tile(self, x, y)

# ------------------------------------------------------------
# 居民记录
# ------------------------------------------------------------

func _make_house_record(hx: int, hy: int, owner_id: int) -> House:
	return Population._make_house_record(self, hx, hy, owner_id)


func next_name() -> String:
	return Population.next_name(self)


func _add_person(opts: Dictionary) -> Person:
	return Population._add_person(self, opts)

# ------------------------------------------------------------
# 寻路
# ------------------------------------------------------------

func _copy_path(src: Array) -> Array[Vector2i]:
	return Paths._copy_path(self, src)


func _reconstruct_path(prev: PackedInt32Array, start_idx: int, end_idx: int) -> Array[Vector2i]:
	return Paths._reconstruct_path(self, prev, start_idx, end_idx)


## mode = 0：走到指定格 (gx, gy)；mode = 1：走到最近的浆果格；mode = 2：走到最近的木材格。
## 返回 {} 表示不可达；否则返回 {"x": int, "y": int, "path": Array[Vector2i]}。
func walk_cost_at(x: int, y: int) -> float:
	return World.walk_cost_at(self, x, y)


## 公开寻路的稳定入口（A6）：指定目标 / 最近食物 / 最近木材。
## 返回 {"x","y","path"}；不可达返回 {}。大世界走区域图层级搜索，legacy 走原全图 A*。
func find_path(sx: int, sy: int, gx: int, gy: int) -> Dictionary:
	return Paths._bfs(self, sx, sy, 0, gx, gy)


func find_food_path(sx: int, sy: int) -> Dictionary:
	return Paths._bfs(self, sx, sy, 1)


func find_wood_path(sx: int, sy: int) -> Dictionary:
	return Paths._bfs(self, sx, sy, 2)


func _heap_push(nodes: Array, costs: Array, node: int, cost: int) -> void:
	Paths._heap_push(self, nodes, costs, node, cost)


func _heap_pop(nodes: Array, costs: Array) -> int:
	return Paths._heap_pop(self, nodes, costs)


## 加权最短路：草地/森林 1.0、山地 2.0（整数放大 10 倍）。
## mode 0 = 走到指定格 (gx,gy)（A*）；mode 1 = 最近的食物；mode 2 = 最近的森林。
## 返回 {"x","y","path"}；不可达返回 {}。
func _bfs(sx: int, sy: int, mode: int, gx: int = -1, gy: int = -1) -> Dictionary:
	return Paths._bfs(self, sx, sy, mode, gx, gy)


func _find_food_path_for(p: Person) -> Dictionary:
	return Paths._find_food_path_for(self, p)


func _find_wood_path_for(p: Person) -> Dictionary:
	return Paths._find_wood_path_for(self, p)


func advance_path(p: Person, dt: float) -> String:
	return Paths.advance_path(self, p, dt)

# ------------------------------------------------------------
# 居民：基础辅助
# ------------------------------------------------------------

func _get_owned_house(p: Person) -> House:
	if p.home_id == -1:
		return null
	var house: House = house_by_id.get(p.home_id)
	if house == null or (house.owner_id != p.id and not (population_enabled and population_house_allows(p, house))):
		p.home_id = -1
		return null
	return house


func reset_to_idle(p: Person, delay: float = 0.05) -> void:
	Population.reset_to_idle(self, p, delay)


func _delete_site(site: Site, opts: Dictionary = {}) -> void:
	Population._delete_site(self, site, opts)


func _start_eating(p: Person) -> void:
	Population._start_eating(self, p)


func _try_start_seek_food(p: Person) -> bool:
	return Population._try_start_seek_food(self, p)


func _update_eating(p: Person, dt: float) -> void:
	Population._update_eating(self, p, dt)


func _try_claim_empty_house(p: Person) -> bool:
	return Population._try_claim_empty_house(self, p)


func _is_site_spot_free(hx: int, hy: int) -> bool:
	return Population._is_site_spot_free(self, hx, hy)


func _start_build_state(p: Person, site: Site) -> void:
	Population._start_build_state(self, p, site)


func _try_start_new_site(p: Person, kind: String = "house") -> bool:
	return Population._try_start_new_site(self, p, kind)


## 仓库触发：当村庄木材总量达到储备目标、又超过当前存储上限，
## 且没有正在建造的仓库时，居民会主动选址建一座仓库。
func _storehouse_needed() -> bool:
	return Population._storehouse_needed(self)


func _try_start_storehouse(p: Person) -> bool:
	return Population._try_start_storehouse(self, p)


# ------------------------------------------------------------
# 矿场 / 采矿
# ------------------------------------------------------------

func ore_target_for(kind: String) -> int:
	return Economy.ore_target_for(self, kind)


func ore_stock(kind: String) -> int:
	return Economy.ore_stock(self, kind)


func ore_label(kind: String) -> String:
	return Economy.ore_label(self, kind)


func _ore_held(p: Person, kind: String) -> int:
	return Economy._ore_held(self, p, kind)


func _in_mine_range(mine: Structure, x: int, y: int) -> bool:
	return Economy._in_mine_range(self, mine, x, y)


## 某块 3×3 矿场用地（左上角 hx,hy）附近是否有可开采的矿点。
func _ore_near_spot(hx: int, hy: int, kind: String = "") -> bool:
	return Economy._ore_near_spot(self, hx, hy, kind)


## 给矿场观察台/悬停信息使用：范围内剩余的矿点数量与储量。
func mine_ore_summary(mine: Structure) -> Dictionary:
	return Economy.mine_ore_summary(self, mine)


func _find_ore_job(p: Person, mines: Array, kind: String) -> Dictionary:
	return Population._find_ore_job(self, p, mines, kind)


## 白天没有更高优先任务时，去矿场附近的矿点开采石料/铁矿。
func _try_start_mining(p: Person) -> bool:
	return Population._try_start_mining(self, p)


func _start_mine_ore(p: Person) -> void:
	Population._start_mine_ore(self, p)


func _resume_site(p: Person) -> bool:
	return Population._resume_site(self, p)


func _send_to_site(p: Person, site: Site) -> bool:
	return Population._send_to_site(self, p, site)


## 认领一张无人负责的蓝图。任何居民都可以接下；没有房的居民盖房屋蓝图会住进去，
## 已经有房的居民盖房屋蓝图则是为村庄添一座空屋，仓库/知识塔蓝图是社区工程。
## allowed_kinds 为空表示三种蓝图都可以认领。
func _try_claim_blueprint(p: Person, allowed_kinds: Array = []) -> bool:
	return Population._try_claim_blueprint(self, p, allowed_kinds)


## 到达工地：木材足够就扣除库存并开工；不够就先去森林砍树。
func _arrive_at_site(p: Person, site: Site) -> void:
	Population._arrive_at_site(self, p, site)


func _begin_gather_wood(p: Person, site: Site) -> void:
	Population._begin_gather_wood(self, p, site)


## 找下一棵可砍的树；已经站在有木材的森林格上时会直接进入砍伐。
func _seek_next_wood(p: Person, site: Site) -> void:
	Population._seek_next_wood(self, p, site)


## 一次砍伐结束后：木材够了就回工地；不够就继续找下一棵树。
func _continue_gather_wood(p: Person, site: Site) -> void:
	Population._continue_gather_wood(self, p, site)


func _start_go_home(p: Person, house: House) -> bool:
	return Population._start_go_home(self, p, house)


func _enter_home(p: Person, house: House, quiet: bool = false) -> void:
	Population._enter_home(self, p, house, quiet)


func _wake_up(p: Person) -> void:
	Population._wake_up(self, p)


func _start_wander(p: Person) -> void:
	Population._start_wander(self, p)


## 空闲时去森林收集“储备木材”：随身最多带 4 份，达到携带上限或村庄储备目标就回去。
func _try_start_reserve_gather(p: Person) -> bool:
	return Population._try_start_reserve_gather(self, p)


## 储备采集的一步：继续砍同一棵树 / 找下一棵；达到上限/目标就回去做决定。
func _reserve_gather_step(p: Person) -> void:
	Population._reserve_gather_step(self, p)


func _decide(p: Person) -> void:
	Population._decide(self, p)


func _complete_site(site: Site, p: Person) -> void:
	Population._complete_site(self, site, p)


func _update_person(p: Person, dt: float) -> void:
	Population._update_person(self, p, dt)

# ------------------------------------------------------------
# 模拟时钟
# ------------------------------------------------------------

func advance_time(dt: float) -> void:
	TimeModule.advance(self, dt)


## 自然迁入：每个黎明，如果空屋、住房与食物条件都合适，会有新居民搬进空屋。
## 初始 1 人/黎明；研究「律法」后最多 2 人/黎明且不再检查平均饥饿。
func _try_natural_migration() -> int:
	return Population._try_natural_migration(self)


func regrow_berries(dt: float) -> void:
	if Ecology.is_active(self):
		return
	World.regrow_berries(self, dt)


func regrow_wood(dt: float) -> void:
	if Ecology.is_active(self):
		return
	World.regrow_wood(self, dt)


func simulate(dt: float) -> void:
	if _profile_core:
		_core_usec = {}
	_scheduler.advance(dt)


# ------------------------------------------------------------
# 多速率调度（A3）：v1 核心系统以 hz=0 连续系统注册，保持既有 simulate 语义；
# P1/区域/观察者可通过门面注册 hz>0 的系统。
# ------------------------------------------------------------

func _register_core_systems() -> void:
	_scheduler.register("core.time", 0.0, Callable(self, "_core_step_time"), 10)
	_scheduler.register("core.berries", 0.0, Callable(self, "_core_step_berries"), 20)
	_scheduler.register("core.wood", 0.0, Callable(self, "_core_step_wood"), 30)
	_scheduler.register("core.knowledge", 0.0, Callable(self, "_core_step_knowledge"), 40)
	_scheduler.register("core.research", 0.0, Callable(self, "_core_step_research"), 50)
	_scheduler.register("core.population", 0.0, Callable(self, "_core_step_population"), 60)


func _core_step_time(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_core else 0
	sim_time += dt
	TimeModule.advance(self, dt)
	if _profile_core:
		_core_usec["time"] = Time.get_ticks_usec() - t0


func _core_step_berries(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_core else 0
	World.regrow_berries(self, dt)
	if _profile_core:
		_core_usec["berries"] = Time.get_ticks_usec() - t0


func _core_step_wood(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_core else 0
	World.regrow_wood(self, dt)
	if _profile_core:
		_core_usec["wood"] = Time.get_ticks_usec() - t0


func _core_step_knowledge(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_core else 0
	Technology._advance_knowledge(self, dt)
	if _profile_core:
		_core_usec["knowledge"] = Time.get_ticks_usec() - t0


func _core_step_research(dt: float) -> void:
	var t0: int = Time.get_ticks_usec() if _profile_core else 0
	Technology._advance_research(self, dt)
	if _profile_core:
		_core_usec["research"] = Time.get_ticks_usec() - t0


func _core_step_population(dt: float) -> void:
	var snapshot: Array = persons.duplicate()
	for p in snapshot:
		if p.alive:
			Population._update_person(self, p, dt)


## 注册一个额外系统：hz=0 连续（每次 advance 以 dt 调用）；hz>0 定频（每 1/hz 秒调用一次）。
## 返回是否注册成功（id 重复/为空、Callable 无效、hz<0 会失败）。
func register_system(id: String, hz: float, callback: Callable, order: int = 0) -> bool:
	return _scheduler.register(id, hz, callback, order)


func unregister_system(id: String) -> bool:
	return _scheduler.unregister(id)


func has_system(id: String) -> bool:
	return _scheduler.has_system(id)


func system_count() -> int:
	return _scheduler.system_count()


## 返回按执行顺序排列的系统信息副本（id/hz/order/ticks/acc）。
func get_systems() -> Array:
	return _scheduler.get_systems()


func get_scheduler() -> SchedulerClass:
	return _scheduler


func set_paused(value: bool) -> void:
	_scheduler.set_paused(value)


func is_paused() -> bool:
	return _scheduler.is_paused()


func set_speed(mult: float) -> bool:
	return _scheduler.set_speed(mult)


func get_speed() -> float:
	return _scheduler.get_speed()


## 单步：无视暂停/速度，推进恰好 dt 的模拟时间（默认一个 SIM_STEP）。
func step_once(dt: float = SIM_STEP) -> void:
	_scheduler.step_once(dt)


func jump_time() -> void:
	TimeModule.jump(self)

# ------------------------------------------------------------
# 神之手：地形、食物、房屋、居民
# ------------------------------------------------------------

func _find_nearest_open_tile(sx: int, sy: int) -> Vector2i:
	return World._find_nearest_open_tile(self, sx, sy)


func _find_nearest_free_tile(cx: int, cy: int) -> Vector2i:
	return World._find_nearest_free_tile(self, cx, cy)


func _kill_person(p: Person, reason: String) -> void:
	if population_enabled and not reason.begins_with("pop_"):
		PopSystems.kill_with_reason(self, p, reason)
		return
	Population._kill_person(self, p, reason)


func paint_terrain_tiles(tiles: Array, terrain: String) -> Dictionary:
	var eco_track: bool = Ecology.is_active(self)
	if eco_track:
		Ecology.external_begin(self)
	var res: Dictionary = World.paint_terrain_tiles(self, tiles, terrain)
	if eco_track:
		Ecology.external_end(self, "神之手：地形编辑", true)
	return res


func _terrain_label(terrain: String) -> String:
	return World._terrain_label(self, terrain)


func _terrain_verb(terrain: String) -> String:
	return World._terrain_verb(self, terrain)


## 在已有山地上单独放置矿点（石料/铁矿）。非山地格会被跳过；返回实际放置数量。
func paint_ore_tiles(tiles: Array, kind: String) -> Dictionary:
	var eco_track: bool = Ecology.is_active(self)
	if eco_track:
		Ecology.external_begin(self)
	var res: Dictionary = World.paint_ore_tiles(self, tiles, kind)
	if eco_track:
		Ecology.external_end(self, "神之手：矿点", false)
	return res


func place_food_at_tile(cx: int, cy: int) -> Dictionary:
	var eco_track: bool = Ecology.is_active(self)
	if eco_track:
		Ecology.external_begin(self)
	var res: Dictionary = World.place_food_at_tile(self, cx, cy)
	if eco_track:
		Ecology.external_end(self, "神之手：浆果", false)
	return res


func can_place_house(hx: int, hy: int, kind: String = "house") -> Dictionary:
	return World.can_place_house(self, hx, hy, kind)


## 玩家用「蓝图」之手放置的是一张待认领的房屋蓝图（Site.owner_id = -1）；
## 居民会先收集木材，交付后才会开始施工，完工时才变成真正的 House。
func place_blueprint_at_tile(cx: int, cy: int, kind: String = "house") -> Dictionary:
	# E-R2-2：蓝图落位会立即 _strip_tile_to_grass（清 3×3 立木/浆果）；必须在实际移除处
	# 把损失按 disturbance 入账并同步 Eco expected，避免下一 tick 被误记为 harvest+consumption。
	var wood_removed: float = 0.0
	var berries_removed: float = 0.0
	var hx: int = cx - 1
	var hy: int = cy - 1
	if Ecology.is_active(self):
		for yy in range(hy, hy + 3):
			for xx in range(hx, hx + 3):
				if _in_bounds(xx, yy):
					var t: Tile = world[yy][xx]
					wood_removed += float(t.wood_left)
					berries_removed += float(t.berries)
	var res: Dictionary = World.place_blueprint_at_tile(self, cx, cy, kind)
	if bool(res.get("ok", false)) and Ecology.is_active(self) and (wood_removed > 0.0 or berries_removed > 0.0):
		var region_idx: int = region_at_tile(clampi(cx, 0, cols - 1), clampi(cy, 0, rows - 1))
		if region_idx >= 0:
			ecology_note_building_clearing(region_idx, wood_removed, berries_removed)
	return res


func spawn_person_at_tile(cx: int, cy: int) -> Dictionary:
	return Population.spawn_person_at_tile(self, cx, cy)


# ------------------------------------------------------------
# 确定性 RNG 流（A4）
# ------------------------------------------------------------

## 设置基种子并重播所有命名流；同一基种子 + 同一操作序列可复现关键结果。
func set_seed(value: int) -> void:
	_rngs.set_seed(value)


func get_seed() -> int:
	return _rngs.get_seed()


## 取得/创建命名 RNG 流（"main" 即 sim.rng 本体）；系统独立随机走这里。
func rng_stream(stream_name: String) -> RandomNumberGenerator:
	return _rngs.stream(stream_name)


func set_stream_seed(stream_name: String, value: int) -> void:
	_rngs.set_stream_seed(stream_name, value)


# ------------------------------------------------------------
# P1-Eco 门面（B2/C1–C4；只读查询 + 最小工作/扰动接口；详细语义见 docs/17）
# ------------------------------------------------------------

func is_ecology_enabled() -> bool:
	return Ecology.is_active(self)


## 在大世界显式启用生态（也可 configure_big_world({"ecology": true})）。
func enable_ecology(options: Dictionary = {}) -> Dictionary:
	return Ecology.enable(self, options)


func ecology_season_info() -> Dictionary:
	return Ecology.season_info(self)


func ecology_region_state(region_idx: int = -1) -> Dictionary:
	return Ecology.region_state(self, region_idx)


func ecology_tile_state(x: int, y: int) -> Dictionary:
	return Ecology.tile_state(self, x, y)


func ecology_accounts() -> Dictionary:
	return Ecology.accounts(self)


func ecology_resource_account(resource_id: String) -> Dictionary:
	return Ecology.resource_account(self, resource_id)


func ecology_ledger_check() -> Dictionary:
	return Ecology.ledger_check(self)


func ecology_stock_summary() -> Dictionary:
	return Ecology.stock_summary(self)


func ecology_species_summary() -> Dictionary:
	return Ecology.species_summary(self)


func ecology_causes(limit: int = 20) -> Array:
	return Ecology.causes(self, limit)


func ecology_stats() -> Dictionary:
	return Ecology.stats_snapshot(self)


## 供 Pop 在建筑完工清地时调用（当前 Population._complete_site 尚未接线，见 docs/18 §10）。
func ecology_note_building_clearing(region_idx: int, wood_removed: float, berries_removed: float) -> void:
	Ecology.note_building_clearing(self, region_idx, wood_removed, berries_removed)


func ecology_carrying_capacity(region_idx: int = -1) -> float:
	return Ecology.carrying_capacity(self, region_idx)


func ecology_pressure(region_idx: int = -1) -> float:
	return Ecology.pressure(self, region_idx)


func ecology_map_data(kind: String) -> Array:
	return Ecology.map_data(self, kind)


func ecology_food_stock(settlement_id: int = -1) -> float:
	return Ecology.food_stock(self, settlement_id)


func ecology_food_available(settlement_id: int = -1) -> Dictionary:
	return Ecology.food_available(self, settlement_id)


func ecology_heating_demand(region_idx: int = -1, settlement_id: int = -1) -> float:
	return Ecology.heating_demand(self, region_idx, settlement_id)


func ecology_consume_heating(settlement_id: int = -1) -> Dictionary:
	return Ecology.consume_heating(self, settlement_id)


func ecology_work_options(settlement_id: int = -1) -> Array:
	return Ecology.work_options(self, settlement_id)


## 执行生态工作：hunt / fish / raise / slaughter。返回 {ok, heads, yield, food_stock, ...}。
func ecology_work(settlement_id: int, work_type: String, region_idx: int = -1, effort: float = 1.0) -> Dictionary:
	return Ecology.work(self, settlement_id, work_type, region_idx, effort)


func ecology_consume_food(settlement_id: int = -1, amount: float = 1.0) -> Dictionary:
	return Ecology.consume_food(self, settlement_id, amount)


## 最小扰动：fire / flood / drought / logging（区域级；severity 0.05–1）。
func ecology_disturb(kind: String, region_idx: int = 0, severity: float = 0.5, settlement_id: int = -1) -> Dictionary:
	return Ecology.disturb(self, kind, region_idx, severity, settlement_id)


## 生态维护（休耕/造林/恢复）：提升区域演替进度并降低退化。
func ecology_restore(region_idx: int = 0, effort: float = 1.0) -> Dictionary:
	return Ecology.restore(self, region_idx, effort)


# ------------------------------------------------------------
# P1-Pop 门面（D1–D3/E2；只读查询 + 最小动作/测试钩子；见 docs/20）
# ------------------------------------------------------------

func is_population_enabled() -> bool:
	return PopSystems.is_active(self)


## 在大世界显式启用 P1-Pop（若生态未启用会自动启用 Eco，保证 v4/食物/工作接口一致）。
func enable_population(options: Dictionary = {}) -> Dictionary:
	return PopSystems.enable(self, options)


func population_person(p_or_id) -> Dictionary:
	return PopSystems.person_info(self, p_or_id)


func population_person_history(person_id: int, limit: int = 20) -> Array:
	return PopSystems.person_history(self, person_id, limit)


func population_households(settlement_id: int = -1) -> Array:
	return PopSystems.household_list(self, settlement_id)


func population_household(household_id: int) -> Dictionary:
	return PopSystems.household_info(self, household_id)


func population_employment(settlement_id: int = -1) -> Dictionary:
	return PopSystems.employment(self, settlement_id)


func population_stock(settlement_id: int = -1) -> Dictionary:
	return PopSystems.stock_info(self, settlement_id)


func population_overview() -> Dictionary:
	return PopSystems.overview(self)


func population_race_summary(settlement_id: int = -1) -> Dictionary:
	return PopSystems.race_summary(self, settlement_id)


func population_causes(limit: int = 20) -> Array:
	return PopSystems.causes(self, limit)


func population_food_security(settlement_id: int = -1) -> Dictionary:
	return PopSystems.food_security(self, settlement_id)


func population_work_status(p) -> Dictionary:
	return PopSystems.work_status(self, p)


func population_job_definitions() -> Dictionary:
	return Content.POP_JOB_DEFS.duplicate(true)


func population_recipe_definitions() -> Dictionary:
	return Content.POP_RECIPE_DEFS.duplicate(true)


func population_item_definitions() -> Dictionary:
	return Content.pop_item_defs()


## 动作/测试门面（非只读）：给成人分配/调整岗位；job_id="" 表示解雇。
func population_assign_job(p, job_id: String) -> Dictionary:
	return PopSystems.assign_job(self, p, job_id)


## 同族、同聚落、成年单身者婚配；跨族/未成年/已有配偶等拒绝。
func population_marry(a, b) -> Dictionary:
	return PopSystems.marry(self, a, b)


## 显式整户搬迁（保证人/房/归属一致）；返回 {ok, household_id, reason}。
func population_migrate_household(household_id: int, settlement_id: int) -> Dictionary:
	return PopSystems.migrate_household(self, household_id, settlement_id)


func population_migrate_person(p, settlement_id: int) -> Dictionary:
	return PopSystems.migrate_person(self, p, settlement_id)


# --- Population 模块的内部钩子（legacy/P0 不调用） ---

func population_house_allows(p, house) -> bool:
	return PopSystems.house_allows(self, p, house)


func population_try_start_meal(p) -> bool:
	return PopSystems.try_start_meal(self, p)


func population_update_meal(p, dt: float) -> void:
	PopSystems.update_meal(self, p, dt)


func population_try_start_work(p) -> bool:
	return PopSystems.try_start_work(self, p)


func population_update_work(p, dt: float) -> void:
	PopSystems.update_work(self, p, dt)


func population_on_person_added(p, opts: Dictionary) -> void:
	PopSystems.on_person_added(self, p, opts)


func population_on_death_hook(p, cause: String) -> void:
	PopSystems.prepare_death(self, p, cause)


func population_on_house_built(p, house, had_home: bool) -> void:
	PopSystems.on_house_built(self, p, house, had_home)


func population_on_house_claimed(p, house) -> void:
	PopSystems.on_house_claimed(self, p, house)


func population_on_site_completed(p) -> void:
	PopSystems.on_site_completed(self, p)


func population_hunger_rate_mult(p) -> float:
	return PopSystems.hunger_rate_mult(self, p)


func population_energy_rate_mult(p) -> float:
	return PopSystems.energy_rate_mult(self, p)


func population_terrain_speed_mult(p, terrain: String) -> float:
	return PopSystems.terrain_speed_mult(self, p, terrain)


# ------------------------------------------------------------
# 存档/读档（A4）
# ------------------------------------------------------------

## 返回完整内存态存档文档（含 format/version/content_schema 与全部模拟状态）。
func to_save_dict() -> Dictionary:
	return Save.build_document(self)


## 从内存态存档文档恢复模拟状态；返回 {"ok": bool, "reason": String}。
## 默认（不传 options）行为与既有读档完全一致：不迁移、不自动启用 Eco/Pop。
## options = {"migrate": true, ...迁移选项...}：先在内存显式迁移再载入（见 migrate_save_document）；
## 成功时结果额外含 migrated/from_version/to_version。失败不改当前状态。
func load_from_save_dict(doc: Dictionary, options: Dictionary = {}) -> Dictionary:
	if options.is_empty():
		return Save.apply_document(self, doc)
	var mig: Variant = options.get("migrate", false)
	if typeof(mig) != TYPE_BOOL:
		return {"ok": false, "reason": "读档选项 migrate 必须为布尔值。"}
	if not bool(mig):
		var extra: Array = []
		for k in options.keys():
			if String(k) != "migrate":
				extra.append(k)
		if extra.is_empty():
			return Save.apply_document(self, doc)  # {"migrate": false} 等同默认读档
		return {"ok": false, "reason": "读档选项 %s 仅在 migrate=true 时生效。" % str(extra)}
	var mopts: Dictionary = options.duplicate(true)
	mopts.erase("migrate")
	var m: Dictionary = migrate_save_document(doc, mopts)
	if not bool(m.get("ok", false)):
		return {"ok": false, "reason": String(m.get("reason", ""))}
	var r: Dictionary = Save.apply_document(self, m["value"])
	if bool(r.get("ok", false)):
		r["migrated"] = bool(m.get("migrated", false))
		r["from_version"] = int(m.get("from_version", 0))
		r["to_version"] = int(m.get("to_version", 0))
	return r


## 写入版本化存档文件（UTF-8 JSON，精度安全编码）；返回 {"ok","reason",...}。
func save_game(path: String) -> Dictionary:
	return Save.write_file(Save.build_document(self), path)


## 读取版本化存档文件并恢复状态；返回 {"ok","reason"}。
## options 同 load_from_save_dict（默认不变；{"migrate": true} 时显式内存迁移，不写回文件）。
func load_game(path: String, options: Dictionary = {}) -> Dictionary:
	var r: Dictionary = Save.read_file(path)
	if not bool(r.get("ok", false)):
		return {"ok": false, "reason": String(r.get("reason", ""))}
	return load_from_save_dict(r["value"], options)


## I3：显式迁移一份内存态存档（v2/v3 大世界 → v4；v1/v3-legacy 保持原版本；v4 原样校验不改写）。
## 不读写文件、不修改 self；内部用全新 scratch Sim 走“既有读档校验 → enable_ecology()/
## enable_population() → to_save_dict()”，改写结果返回前再重载自检。
## options：population_systems(bool=false；false=v4 eco-only，true=v4 full) / ecology_hz /
##   population_systems_hz / auto_marry(默认 true) / race_mix / population_cap；未知键与 polities 拒绝。
## 返回：改写 {ok:true, migrated:true, from_version, to_version:4, value, notes}；
##       保持 {ok:true, migrated:false, from_version, to_version, value:<原档>, notes}；
##       失败 {ok:false, reason, migrated:false}（无 value）。详见 docs/25 §7。
func migrate_save_document(doc: Dictionary, options: Dictionary = {}) -> Dictionary:
	var m: Dictionary = Save.migrate_document(get_script().new(), doc, options)
	if not bool(m.get("ok", false)):
		return m
	if bool(m.get("migrated", false)):
		var verify = get_script().new()
		var vr: Dictionary = Save.apply_document(verify, m["value"])
		if not bool(vr.get("ok", false)):
			return {"ok": false, "reason": "迁移结果自检失败：%s" % String(vr.get("reason", "")), "migrated": false}
	return m
