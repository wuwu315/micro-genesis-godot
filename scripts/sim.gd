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

# ------------------------------------------------------------
# 运行状态
# ------------------------------------------------------------

var world: Array = []                 # [y][x] → Tile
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
var wood: int = INITIAL_WOOD          # 村庄木材库存；砍树增加，开工时扣除
var stone: int = 0                    # 石料库存（矿场开采）
var iron: int = 0                     # 铁矿库存（矿场开采）
var knowledge: float = 0.0            # 知识：居民与知识塔自动产出，用于研究科技
var era: int = 1                      # 当前时代：1 黎明 / 2 聚落 / 3 城邦
var researched_techs: Array[String] = []
var current_research: String = ""     # 当前研究的科技 id；为空时知识照常累积
var research_progress: float = 0.0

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
	if house == null or house.owner_id != p.id:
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
	World.regrow_berries(self, dt)


func regrow_wood(dt: float) -> void:
	World.regrow_wood(self, dt)


func simulate(dt: float) -> void:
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
	sim_time += dt
	TimeModule.advance(self, dt)


func _core_step_berries(dt: float) -> void:
	World.regrow_berries(self, dt)


func _core_step_wood(dt: float) -> void:
	World.regrow_wood(self, dt)


func _core_step_knowledge(dt: float) -> void:
	Technology._advance_knowledge(self, dt)


func _core_step_research(dt: float) -> void:
	Technology._advance_research(self, dt)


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
	Population._kill_person(self, p, reason)


func paint_terrain_tiles(tiles: Array, terrain: String) -> Dictionary:
	return World.paint_terrain_tiles(self, tiles, terrain)


func _terrain_label(terrain: String) -> String:
	return World._terrain_label(self, terrain)


func _terrain_verb(terrain: String) -> String:
	return World._terrain_verb(self, terrain)


## 在已有山地上单独放置矿点（石料/铁矿）。非山地格会被跳过；返回实际放置数量。
func paint_ore_tiles(tiles: Array, kind: String) -> Dictionary:
	return World.paint_ore_tiles(self, tiles, kind)


func place_food_at_tile(cx: int, cy: int) -> Dictionary:
	return World.place_food_at_tile(self, cx, cy)


func can_place_house(hx: int, hy: int, kind: String = "house") -> Dictionary:
	return World.can_place_house(self, hx, hy, kind)


## 玩家用「蓝图」之手放置的是一张待认领的房屋蓝图（Site.owner_id = -1）；
## 居民会先收集木材，交付后才会开始施工，完工时才变成真正的 House。
func place_blueprint_at_tile(cx: int, cy: int, kind: String = "house") -> Dictionary:
	return World.place_blueprint_at_tile(self, cx, cy, kind)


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
# 存档/读档（A4）
# ------------------------------------------------------------

## 返回完整内存态存档文档（含 format/version/content_schema 与全部模拟状态）。
func to_save_dict() -> Dictionary:
	return Save.build_document(self)


## 从内存态存档文档恢复模拟状态；返回 {"ok": bool, "reason": String}。
func load_from_save_dict(doc: Dictionary) -> Dictionary:
	return Save.apply_document(self, doc)


## 写入版本化存档文件（UTF-8 JSON，精度安全编码）；返回 {"ok","reason",...}。
func save_game(path: String) -> Dictionary:
	return Save.write_file(Save.build_document(self), path)


## 读取版本化存档文件并恢复状态；返回 {"ok","reason"}。
func load_game(path: String) -> Dictionary:
	var r: Dictionary = Save.read_file(path)
	if not bool(r.get("ok", false)):
		return {"ok": false, "reason": String(r.get("reason", ""))}
	return Save.apply_document(self, r["value"])
