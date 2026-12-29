extends RefCounted
## 微缩神明 · 模拟核心
##
## 纯数据与规则：像素世界、居民 AI、神之手工具、昼夜与饥饿。
## 不依赖任何 Node 或渲染 API，方便 headless 测试与在编辑器中复用。

# ------------------------------------------------------------
# 世界与节奏
# ------------------------------------------------------------

const COLS := 48
const ROWS := 30
const TILE := 20
const VIEW_W := COLS * TILE      # 960
const VIEW_H := ROWS * TILE      # 600

const DAY_LENGTH := 42.0         # 06:00 → 20:00
const NIGHT_LENGTH := 30.0       # 20:00 → 06:00
const CYCLE := DAY_LENGTH + NIGHT_LENGTH
const START_TOD := 9.0           # 09:00
const NIGHT_ALPHA := 0.4
const SIM_STEP := 1.0 / 30.0
const START_TOD_NIGHT_EPS := 0.02

# 居民数值
const HUNGER_RATE := 1.0
const HUNGER_SLEEP_RATE := 0.16
const HUNGER_OUTSIDE_SLEEP_RATE := 0.25
const ENERGY_RATE := 0.82
const ENERGY_SLEEP_RATE := 2.8
const ENERGY_OUTSIDE_SLEEP_RATE := 0.9
const HUNGER_SEEK := 68.0
const HUNGER_FULL := 40.0
const HUNGER_WAKE := 82.0
const BITE_RELIEF := 42.0
const BITE_TIME := 0.9
const BUILD_TIME := 8.0
const WALK_SPEED := 42.0         # 像素/秒
const STARVE_LIMIT := 12.0
const SITE_SEARCH_LIMIT := 80
const REGROW_TIME := 24.0

# 木材与蓝图
const WOOD_COST := 4             # 每座房屋需要的木材
const INITIAL_WOOD := 4          # 初始村庄木材库存
const WOOD_PER_TREE := 4         # 每格森林可砍伐的木材
const CHOP_TIME := 1.2           # 砍下一根木头所需时间（秒）
const WOOD_REGROW_TIME := 22.0   # 树木重新长出一份木材所需时间（秒）

# 仓库与个人携带
const PERSONAL_WOOD_CAP := 4     # 每人最多随身携带的木材
const BASE_WOOD_STORAGE := 4     # 没有仓库时的村庄共享库存上限
const STOREHOUSE_WOOD_STORAGE := 8   # 每座仓库增加的共享库存上限
const STOREHOUSE_COST := 4       # 建造仓库需要的木材
const TOWER_COST := 4            # 建造知识塔需要的木材
const MINE_COST := 4             # 建造矿场需要的木材

# 山地、矿点与采矿
const MOUNTAIN_WALK_COST := 2.0  # 山地移动成本（草地/森林为 1.0）
const ORE_PER_TILE := 5          # 神放置矿点时的初始储量
const ORE_STONE_TARGET := 8      # 石料储备目标 / 城邦条件
const ORE_IRON_TARGET := 4       # 铁矿储备目标 / 城邦条件
const ORE_CARRY_CAP := 4         # 矿工随身同种矿石上限
const ORE_MINE_TIME := 1.5       # 采一份矿所需秒数
const MINE_RANGE := 6            # 矿场可开采范围（以矿场中心计的切比雪夫距离）

# 知识 / 科技 / 时代
const KNOWLEDGE_PER_RESIDENT := 0.05   # 每位居民每秒自动产出的知识
const KNOWLEDGE_PER_TOWER := 0.06      # 每座知识塔每秒额外产出的知识
const WRITING_KNOWLEDGE_MULT := 1.25   # 文字：知识产出倍率
const BASE_POPULATION_CAP := 12        # 自然迁入的人口上限
const LAW_POPULATION_CAP := 16         # 律法：人口上限
const MIGRATION_HUNGER_LIMIT := 75.0   # 自然迁入要求的平均饥饿上限
const MIGRATION_MIN_BERRIES := 30      # 自然迁入需要村庄还有最低限度的浆果
const ERA3_HUNGER_LIMIT := 60.0        # 进入城邦时代的平均饥饿上限
const MAX_MIGRANTS_PER_DAWN := 1       # 每个黎明自然迁入人数
const LAW_MAX_MIGRANTS_PER_DAWN := 2   # 律法：每个黎明自然迁入人数
const ERA_NAMES := {1: "黎明时代", 2: "聚落时代", 3: "城邦时代"}
const ERA_DEFS := {
	1: {"name": "黎明时代", "kicker": "ERA I · DAWN", "image": "dawn", "tagline": "从篝火与第一间屋子开始。"},
	2: {"name": "聚落时代", "kicker": "ERA II · TRIBE", "image": "tribe", "tagline": "仓廪、农田与书卷让聚落扎根。"},
	3: {"name": "城邦时代", "kicker": "ERA III · CITY", "image": "city", "tagline": "齿轮与律法把聚落变成城邦。"}
}
const TECH_ORDER := ["gathering", "carpentry", "storage", "farming", "writing", "machinery", "law"]
const TECH_DEFS := {
	"gathering": {"name": "采集术", "era": 1, "icon": "axe", "cost": 10, "time": 15.0, "prereqs": [], "effect": "砍树时间 -25%，每人随身木材上限 4 → 5。"},
	"carpentry": {"name": "木工术", "era": 1, "icon": "hammer", "cost": 12, "time": 20.0, "prereqs": ["gathering"], "effect": "所有建筑建造时间 -20%。"},
	"storage": {"name": "仓储术", "era": 1, "icon": "box", "cost": 12, "time": 20.0, "prereqs": ["gathering"], "effect": "基础库存上限 4 → 6，每座仓库 +8 → +10。"},
	"farming": {"name": "农业", "era": 2, "icon": "wheat", "cost": 18, "time": 25.0, "prereqs": ["gathering"], "effect": "浆果再生时间 24 → 16 秒。"},
	"writing": {"name": "文字", "era": 2, "icon": "book", "cost": 20, "time": 25.0, "prereqs": ["storage"], "effect": "知识产出 +25%。"},
	"machinery": {"name": "机械", "era": 3, "icon": "gear", "cost": 28, "time": 30.0, "prereqs": ["carpentry", "writing"], "effect": "所有建筑建造时间再 -20%（与木工术叠乘）。"},
	"law": {"name": "律法", "era": 3, "icon": "scale", "cost": 32, "time": 35.0, "prereqs": ["farming", "writing"], "effect": "自然迁入每天最多 2 人，且不再检查平均饥饿；人口上限 12 → 16。"}
}

# 工具与地图数据
const TOOL_IDS := ["inspect", "grass", "forest", "water", "house", "food", "person", "mountain"]
const TERRAIN_TOOLS := ["grass", "forest", "water", "mountain"]
const DIRS := [[0, -1], [1, 0], [0, 1], [-1, 0]]

const NAMES := [
	"阿赤", "小丹", "陶陶", "阿橙", "青禾", "小满", "石头", "阿岚", "木木",
	"南南", "星野", "豆豆", "麦子", "云朵", "阿岩", "小北", "禾禾", "阿满"
]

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
# 数据类
# ------------------------------------------------------------

class Tile:
	var terrain: String = "grass"
	var berries: int = 0
	var berry_cap: int = 0
	var bush: bool = false
	var regrow: float = 0.0
	var wood_left: int = 0
	var wood_cap: int = 0
	var wood_regrow: float = 0.0
	var ore_kind: String = ""        # "" / "stone" / "iron"
	var ore: int = 0
	var ore_cap: int = 0

class Person:
	var id: int = 0
	var name: String = ""
	var alive: bool = true
	var px: float = 0.0
	var py: float = 0.0
	var hunger: float = 50.0
	var energy: float = 82.0
	var state: String = "idle"
	var path: Array[Vector2i] = []
	var food_target: Vector2i = Vector2i(-1, -1)
	var wood_target: Vector2i = Vector2i(-1, -1)
	var held_wood: int = 0              # 随身携带的木材，不超过 PERSONAL_WOOD_CAP
	var held_stone: int = 0             # 随身携带的石料
	var held_iron: int = 0              # 随身携带的铁矿
	var ore_kind: String = ""           # 正在开采的矿种
	var ore_target: Vector2i = Vector2i(-1, -1)
	var mine_id: int = -1               # 正在为之工作的矿场
	var home_id: int = -1
	var site_id: int = -1
	var target_house_id: int = -1
	var inside: bool = false
	var idle_timer: float = 0.0
	var think_timer: float = 0.0
	var bite_timer: float = 0.0
	var chop_timer: float = 0.0
	var mine_timer: float = 0.0
	var food_cooldown: float = 0.0
	var last_food_log: float = -999.0
	var last_reserve_log: float = -999.0
	var last_ore_log: float = -999.0
	var walk_phase: float = 0.0
	var starve_timer: float = 0.0
	var warned85: bool = false
	var warned100: bool = false

class House:
	var id: int = 0
	var hx: int = 0
	var hy: int = 0
	var owner_id: int = -1

class Structure:
	var id: int = 0
	var hx: int = 0
	var hy: int = 0
	var kind: String = "storehouse"    # "storehouse" / "tower" / "mine"

class Site:
	var id: int = 0
	var hx: int = 0
	var hy: int = 0
	var owner_id: int = -1
	var progress: float = 0.0
	var kind: String = "house"          # "house" / "storehouse" / "tower" / "mine"
	var is_blueprint: bool = false      # 神放置的蓝图；未认领时 owner_id = -1
	var wood_required: int = WOOD_COST
	var wood_paid: bool = false         # 木材是否已交付；交付后才开始施工进度
	var wood_announced: bool = false    # 是否已记录“去收集木材”的日志
	var no_wood_logged: bool = false    # 是否已记录“附近没有木材”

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


func _init() -> void:
	rng.randomize()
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
	a &= 0xFFFFFFFF
	b &= 0xFFFFFFFF
	var a_low := a & 0xFFFF
	var a_high := (a >> 16) & 0xFFFF
	var b_low := b & 0xFFFF
	var b_high := (b >> 16) & 0xFFFF
	var low := a_low * b_low
	var high := ((a_high * b_low + a_low * b_high) << 16) & 0xFFFFFFFF
	return (low + high) & 0xFFFFFFFF


func hash01(x: int, y: int, salt: int) -> float:
	var h: int = (_imul32(x + 17, 0x27d4eb2d) ^
		_imul32(y + 31, 0x165667b1) ^
		_imul32(salt + 7, 0x9e3779b1) ^
		0x51ed270b) & 0xFFFFFFFF
	h = _imul32(h ^ (h >> 15), 0x2c1b3c6d) & 0xFFFFFFFF
	h = _imul32(h ^ (h >> 12), 0x297a2d39) & 0xFFFFFFFF
	h = (h ^ (h >> 15)) & 0xFFFFFFFF
	return float(h) / 4294967296.0

# ------------------------------------------------------------
# 时间
# ------------------------------------------------------------

func hour_at(t: float) -> float:
	if t < DAY_LENGTH:
		return 6.0 + (t / DAY_LENGTH) * 14.0
	return 20.0 + ((t - DAY_LENGTH) / NIGHT_LENGTH) * 10.0


func format_clock(t: float = -1.0) -> String:
	if t < 0.0:
		t = tod
	var h := fmod(hour_at(t), 24.0)
	if h < 0.0:
		h += 24.0
	var minutes := int(floor(h * 60.0 + 1e-6))
	var hh := int(minutes / 60) % 24
	var mm := minutes % 60
	return "%02d:%02d" % [hh, mm]


func is_night() -> bool:
	return tod >= DAY_LENGTH


func get_phase(t: float = -1.0) -> String:
	if t < 0.0:
		t = tod
	if t >= DAY_LENGTH:
		return "夜晚"
	var h := 6.0 + (t / DAY_LENGTH) * 14.0
	if h < 7.0:
		return "清晨"
	if h >= 18.0:
		return "黄昏"
	return "白昼"


func darkness_at(t: float) -> float:
	var dusk_start := DAY_LENGTH - 4.5
	var dawn_start := CYCLE - 3.0
	if t < dusk_start:
		return 0.0
	if t < DAY_LENGTH:
		var k := (t - dusk_start) / (DAY_LENGTH - dusk_start)
		return NIGHT_ALPHA * k * k * (3.0 - 2.0 * k)
	if t < dawn_start:
		return NIGHT_ALPHA
	var k2 := (CYCLE - t) / (CYCLE - dawn_start)
	return NIGHT_ALPHA * k2 * k2 * (3.0 - 2.0 * k2)

# ------------------------------------------------------------
# 日志 / 提示
# ------------------------------------------------------------

func _log(text: String, type: String = "info") -> void:
	logs.push_front({"text": text, "type": type, "time": format_clock()})
	if logs.size() > 30:
		logs.resize(30)


func _kind_name(kind: String) -> String:
	match kind:
		"storehouse":
			return "仓库"
		"tower":
			return "知识塔"
		"mine":
			return "矿场"
		_:
			return "房屋"


func _site_wood_cost(kind: String) -> int:
	match kind:
		"storehouse":
			return STOREHOUSE_COST
		"tower":
			return TOWER_COST
		"mine":
			return MINE_COST
		_:
			return WOOD_COST


func get_person_state_info(p: Person) -> Dictionary:
	var has_home: bool = p.home_id != -1 and house_by_id.has(p.home_id)
	var site: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
	var site_kind: String = site.kind if site != null else ""
	match p.state:
		"idle":
			if p.hunger >= HUNGER_SEEK:
				return {"label": "饿着发呆", "tone": "warn", "note": "附近找不到能吃的浆果，先歇一会儿。"}
			return {"label": "发呆", "tone": "calm", "note": "暂时闲下来，想想下一步该做什么。"}
		"hungry":
			return {"label": "找不到食物", "tone": "danger", "note": "附近没有能吃的浆果。再等等看，或者用「食物」之手帮帮他们。"}
		"wander":
			return {"label": "闲逛", "tone": "calm", "note": "没有急事，在家附近随意走走。" if has_home else "还没有房子，先在附近转一转。"}
		"seekFood":
			return {"label": "寻找食物", "tone": "food", "note": "饿了，正循着浆果的气味赶路。"}
		"eat":
			return {"label": "进食中", "tone": "good", "note": "正在采摘浆果充饥，饥饿值会慢慢降下来。"}
		"goBuild":
			if site_kind == "storehouse":
				return {"label": "前往仓库工地", "tone": "build", "note": "正走向一片 3×3 的仓库工地；木材不够时会先去收集。"}
			if site_kind == "tower":
				return {"label": "前往知识塔工地", "tone": "build", "note": "正走向一片 3×3 的知识塔工地；木材不够时会先去收集。"}
			if site_kind == "mine":
				return {"label": "前往矿场工地", "tone": "build", "note": "正走向一片 3×3 的矿场工地；木材不够时会先去收集。"}
			return {"label": "前往工地", "tone": "build", "note": "正走向自己负责的 3×3 工地；木材不够时会先去收集。"}
		"build":
			if site_kind == "storehouse":
				return {"label": "建造仓库", "tone": "build", "note": "木材已经备齐，正在把木料搭成储备仓库。饿得厉害时会先去吃东西。"}
			if site_kind == "tower":
				return {"label": "建造知识塔", "tone": "build", "note": "木材已经备齐，正在把石座与塔身搭成知识塔。饿得厉害时会先去吃东西。"}
			if site_kind == "mine":
				return {"label": "建造矿场", "tone": "build", "note": "木材已经备齐，正在搭建矿场的木架与矿口。饿得厉害时会先去吃东西。"}
			return {"label": "建造房屋", "tone": "build", "note": "木材已经备齐，一锤一钉地按着蓝图施工。饿得厉害时会先去吃东西。"}
		"seekWood":
			if site_kind != "" and site_kind != "house":
				return {"label": "收集木材", "tone": "build", "note": "%s工地还缺木材，正走去森林找一棵可以砍的树。" % _kind_name(site_kind)}
			return {"label": "收集木材", "tone": "build", "note": "工地还缺木材，正走去森林找一棵可以砍的树。"}
		"chopWood":
			return {"label": "砍伐木材", "tone": "build", "note": "正在砍树；每砍下一根都先装进随身木材（上限 %d 份），再用于工地。" % personal_cap()}
		"waitWood":
			return {"label": "缺少木材", "tone": "danger", "note": "附近没有可以砍伐的树木。种一片森林，或者等树重新长出木材。"}
		"seekReserveWood":
			return {"label": "收集储备木材", "tone": "build", "note": "暂时没有工地要忙，正为村庄收集储备木材。"}
		"chopReserveWood":
			return {"label": "砍伐储备木材", "tone": "build", "note": "正在砍储备木材；随身最多带 %d 份，装不下时就会考虑建仓库。" % personal_cap()}
		"waitReserveWood":
			return {"label": "缺少储备木材", "tone": "warn", "note": "附近没有可砍的树，储备木材先停一停。等树恢复或种一片森林。"}
		"seekOre":
			var ore_name := ore_label(p.ore_kind)
			return {"label": "前往矿点", "tone": "build", "note": "矿场附近有%s矿点，正赶去开采；山地会拖慢脚步。" % ore_name}
		"mineOre":
			var ore_name2 := ore_label(p.ore_kind)
			return {"label": "开采" + ore_name2, "tone": "build", "note": "正在开采%s；随身最多带 %d 份，回村后会存入矿石库存。" % [ore_name2, ORE_CARRY_CAP]}
		"goHome":
			return {"label": "回家", "tone": "sleep", "note": "天黑了，正往自己的房子走，准备进屋睡觉。"}
		"claimHouse":
			return {"label": "去看新家", "tone": "sleep", "note": "发现了一座空屋，正赶过去住下。"}
		"inside":
			return {"label": "睡觉中", "tone": "sleep", "note": "夜里回到自己的房子，精力正在恢复，饥饿上升得很慢。"}
		"sleepOutside":
			return {"label": "露宿野外", "tone": "warn", "note": "还没有房子，只能在野外将就一夜。天亮后再想办法。"}
		_:
			return {"label": "发呆", "tone": "calm", "note": "安静地待着。"}


## 给“查看”功能使用的工作目标摘要（会显示在观察台）。
func get_person_work_target(p: Person) -> String:
	var site: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
	var kind: String = _kind_name(site.kind) if site != null else "房屋"
	match p.state:
		"idle":
			return "无固定目标（等待安排）"
		"wander":
			return "在附近闲逛"
		"hungry":
			return "寻找食物（附近暂时没有）"
		"seekFood":
			if p.food_target.x >= 0:
				return "浆果丛 (%d,%d)" % [p.food_target.x, p.food_target.y]
			return "寻找浆果"
		"eat":
			if p.food_target.x >= 0:
				return "进食浆果丛 (%d,%d)" % [p.food_target.x, p.food_target.y]
			return "进食浆果"
		"goBuild":
			if site != null:
				return "前往%s工地 #%d" % [kind, site.id]
			return "前往工地"
		"build":
			if site != null:
				return "施工：%s工地 #%d（%d%%）" % [kind, site.id, int(clampf(site.progress, 0.0, 1.0) * 100.0)]
			return "施工"
		"seekWood", "chopWood":
			if site != null:
				if p.state == "chopWood" and p.wood_target.x >= 0:
					return "为%s工地 #%d 备料（伐木点 %d,%d）" % [kind, site.id, p.wood_target.x, p.wood_target.y]
				return "为%s工地 #%d 备料" % [kind, site.id]
			return "收集木材"
		"waitWood":
			if site != null:
				return "为%s工地 #%d 备料（缺木材）" % [kind, site.id]
			return "缺少木材"
		"seekReserveWood", "chopReserveWood":
			if p.wood_target.x >= 0:
				return "储备木材 · 伐木点 (%d,%d)" % [p.wood_target.x, p.wood_target.y]
			return "储备木材"
		"waitReserveWood":
			return "储备木材（等树恢复）"
		"seekOre":
			if p.ore_target.x >= 0:
				return "前往%s矿点 (%d,%d)" % [ore_label(p.ore_kind), p.ore_target.x, p.ore_target.y]
			return "前往矿点"
		"mineOre":
			if p.ore_target.x >= 0:
				return "开采%s (%d,%d)" % [ore_label(p.ore_kind), p.ore_target.x, p.ore_target.y]
			return "开采矿石"
		"goHome":
			var hid := p.target_house_id if p.target_house_id != -1 else p.home_id
			if hid != -1:
				return "回家（房屋 #%d）" % hid
			return "回家"
		"claimHouse":
			if p.target_house_id != -1:
				return "认领空屋 #%d" % p.target_house_id
			return "认领空屋"
		"inside":
			if p.home_id != -1:
				return "在房屋 #%d 睡觉" % p.home_id
			return "在屋内睡觉"
		"sleepOutside":
			return "无家可归 · 露宿野外"
		_:
			return "无固定目标"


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
	var sum := 0
	for y in range(ROWS):
		for x in range(COLS):
			sum += world[y][x].berries
	return sum


func recount_berries() -> int:
	total_berries = count_berries_now()
	return total_berries


# ------------------------------------------------------------
# 木材库存 / 个人携带 / 仓库容量
# ------------------------------------------------------------

func wood_capacity() -> int:
	return base_storage() + storehouse_count() * warehouse_storage()


func total_wood() -> int:
	var sum := wood
	for p in persons:
		sum += p.held_wood
	return sum


## 村庄希望保有的木材总量（库存 + 随身）。随着人口增加，储备目标会提高，
## 从而自然需要更多仓库。
func wood_reserve_target() -> int:
	return maxi(8, persons.size() * 2)


func _active_storehouse_sites() -> int:
	return _active_sites_of_kind("storehouse")


func _deposit_held_wood(p: Person) -> int:
	var room := wood_capacity() - wood
	if room <= 0 or p.held_wood <= 0:
		return 0
	var moved := mini(p.held_wood, room)
	p.held_wood -= moved
	wood += moved
	return moved


# ------------------------------------------------------------
# 科技 / 时代 / 知识
# ------------------------------------------------------------

func has_tech(id: String) -> bool:
	return researched_techs.has(id)


func tech_count_in_era(target_era: int) -> int:
	var n := 0
	for id in TECH_ORDER:
		if int(TECH_DEFS[id]["era"]) == target_era:
			n += 1
	return n


func era_techs_done(target_era: int) -> int:
	var n := 0
	for id in TECH_ORDER:
		if int(TECH_DEFS[id]["era"]) == target_era and researched_techs.has(id):
			n += 1
	return n


func techs_for_era(target_era: int) -> Array:
	var out: Array = []
	for id in TECH_ORDER:
		if int(TECH_DEFS[id]["era"]) == target_era:
			out.append(id)
	return out


func get_tech_status(id: String) -> Dictionary:
	if not TECH_DEFS.has(id):
		return {"state": "unknown", "label": "", "can_start": false, "reason": "未知科技。", "progress": 0.0}
	var def: Dictionary = TECH_DEFS[id]
	if researched_techs.has(id):
		return {"state": "researched", "label": "已研究", "can_start": false, "reason": "", "progress": 1.0}
	if current_research == id:
		var total := maxf(1.0, float(def["time"]))
		var pr := clampf(research_progress / total, 0.0, 1.0)
		return {"state": "researching", "label": "研究中 %d%%" % int(round(pr * 100.0)), "can_start": false, "reason": "", "progress": pr}
	if int(def["era"]) > era:
		return {"state": "locked_era", "label": "未解锁", "can_start": false, "reason": "需要先进入%s。" % String(ERA_NAMES[int(def["era"])]), "progress": 0.0}
	for pre in def["prereqs"]:
		if not researched_techs.has(pre):
			return {"state": "locked", "label": "前置未完成", "can_start": false, "reason": "需要先研究「%s」。" % String(TECH_DEFS[pre]["name"]), "progress": 0.0}
	if current_research != "":
		return {"state": "busy", "label": "研究进行中", "can_start": false, "reason": "同一时间只能研究一项科技。", "progress": 0.0}
	if knowledge + 0.0001 < float(def["cost"]):
		return {"state": "no_knowledge", "label": "知识不足", "can_start": false, "reason": "还需要 %d 知识。" % int(ceil(float(def["cost"]) - knowledge)), "progress": 0.0}
	return {"state": "available", "label": "研究", "can_start": true, "reason": "", "progress": 0.0}


func start_research(id: String) -> Dictionary:
	var st := get_tech_status(id)
	if not bool(st["can_start"]):
		var why := String(st["reason"])
		return {"ok": false, "reason": why if why != "" else "现在不能研究这项科技。"}
	var def: Dictionary = TECH_DEFS[id]
	knowledge = maxf(0.0, knowledge - float(def["cost"]))
	current_research = id
	research_progress = 0.0
	_log("开始研究「%s」。" % String(def["name"]), "build")
	return {"ok": true, "reason": ""}


func _advance_research(dt: float) -> void:
	if current_research == "":
		return
	var id := current_research
	var def: Dictionary = TECH_DEFS[id]
	research_progress += dt
	if research_progress + 0.0001 >= float(def["time"]):
		researched_techs.append(id)
		current_research = ""
		research_progress = 0.0
		_log("研究完成：「%s」。" % String(def["name"]), "build")
		pending_toasts.append({"text": "研究完成：" + String(def["name"]) + "！", "tone": "good"})


func knowledge_rate() -> float:
	var r := KNOWLEDGE_PER_RESIDENT * float(persons.size()) + KNOWLEDGE_PER_TOWER * float(tower_count())
	if has_tech("writing"):
		r *= WRITING_KNOWLEDGE_MULT
	return r


func _advance_knowledge(dt: float) -> void:
	knowledge += knowledge_rate() * dt


func structure_count(kind: String) -> int:
	var n := 0
	for st in structures:
		if st.kind == kind:
			n += 1
	return n


func storehouse_count() -> int:
	return structure_count("storehouse")


func tower_count() -> int:
	return structure_count("tower")


func _active_sites_of_kind(kind: String) -> int:
	var n := 0
	for s in sites:
		if s.kind == kind:
			n += 1
	return n


func homeless_count() -> int:
	var n := 0
	for p in persons:
		if p.home_id == -1 or not house_by_id.has(p.home_id):
			n += 1
	return n


func avg_hunger() -> float:
	if persons.is_empty():
		return 0.0
	var sum := 0.0
	for p in persons:
		sum += p.hunger
	return sum / float(persons.size())


func personal_cap() -> int:
	return PERSONAL_WOOD_CAP + (1 if has_tech("gathering") else 0)


func chop_time() -> float:
	return CHOP_TIME * (0.75 if has_tech("gathering") else 1.0)


func build_time() -> float:
	var t := BUILD_TIME
	if has_tech("carpentry"):
		t *= 0.8
	if has_tech("machinery"):
		t *= 0.8
	return t


func base_storage() -> int:
	return BASE_WOOD_STORAGE + (2 if has_tech("storage") else 0)


func warehouse_storage() -> int:
	return STOREHOUSE_WOOD_STORAGE + (2 if has_tech("storage") else 0)


func berry_regrow_time() -> float:
	return REGROW_TIME * (2.0 / 3.0 if has_tech("farming") else 1.0)


func population_cap() -> int:
	return LAW_POPULATION_CAP if has_tech("law") else BASE_POPULATION_CAP


func migration_per_dawn() -> int:
	return LAW_MAX_MIGRANTS_PER_DAWN if has_tech("law") else MAX_MIGRANTS_PER_DAWN


func migration_hunger_limit() -> float:
	return 999.0 if has_tech("law") else MIGRATION_HUNGER_LIMIT


func get_era_requirements(target_era: int) -> Array:
	var reqs: Array = []
	if target_era <= 1:
		return reqs
	if target_era == 2:
		var done1 := era_techs_done(1)
		var total1 := tech_count_in_era(1)
		reqs.append({"text": "完成黎明时代全部科技（%d/%d）" % [done1, total1], "ok": done1 >= total1})
		reqs.append({"text": "人口达到 5（%d/5）" % persons.size(), "ok": persons.size() >= 5})
		var hc := homeless_count()
		reqs.append({"text": "所有居民都有房屋（无家可归 %d 人）" % hc, "ok": hc == 0})
		var wh := storehouse_count()
		reqs.append({"text": "至少 1 座仓库（%d/1）" % wh, "ok": wh >= 1})
		var tw := tower_count()
		reqs.append({"text": "至少 1 座知识塔（%d/1）" % tw, "ok": tw >= 1})
		reqs.append({"text": "第 2 天或之后（第 %d 天）" % day, "ok": day >= 2})
	elif target_era == 3:
		var done2 := era_techs_done(2)
		var total2 := tech_count_in_era(2)
		reqs.append({"text": "完成聚落时代全部科技（%d/%d）" % [done2, total2], "ok": done2 >= total2})
		reqs.append({"text": "人口达到 8（%d/8）" % persons.size(), "ok": persons.size() >= 8})
		var hc2 := homeless_count()
		reqs.append({"text": "所有居民都有房屋（无家可归 %d 人）" % hc2, "ok": hc2 == 0})
		var wh2 := storehouse_count()
		var tw2 := tower_count()
		reqs.append({"text": "至少 2 座仓库、2 座知识塔（仓库 %d/2 · 知识塔 %d/2）" % [wh2, tw2], "ok": wh2 >= 2 and tw2 >= 2})
		reqs.append({"text": "石料 ≥ %d、铁矿 ≥ %d（石料 %d/%d · 铁矿 %d/%d）" % [ORE_STONE_TARGET, ORE_IRON_TARGET, stone, ORE_STONE_TARGET, iron, ORE_IRON_TARGET],
			"ok": stone >= ORE_STONE_TARGET and iron >= ORE_IRON_TARGET})
		var avg := avg_hunger()
		reqs.append({"text": "平均饥饿不超过 %d（当前 %d）" % [int(ERA3_HUNGER_LIMIT), int(round(avg))], "ok": avg <= ERA3_HUNGER_LIMIT + 0.0001})
		reqs.append({"text": "第 4 天或之后（第 %d 天）" % day, "ok": day >= 4})
	return reqs


func can_advance_era() -> bool:
	if era >= 3:
		return false
	for req in get_era_requirements(era + 1):
		if not bool(req["ok"]):
			return false
	return true


func advance_era() -> bool:
	if not can_advance_era():
		return false
	era += 1
	_log("进入了%s！" % String(ERA_NAMES[era]), "nature")
	pending_toasts.append({"text": "时代推进：" + String(ERA_NAMES[era]) + "！", "tone": "good"})
	return true

# ------------------------------------------------------------
# 地图生成
# ------------------------------------------------------------

func _is_water_shape(x: int, y: int) -> bool:
	var cx := float(x) + 0.5
	var cy := float(y) + 0.5
	var dmin := INF
	for b in WATER_BODIES:
		var dx: float = (cx - float(b["cx"])) / float(b["rx"])
		var dy: float = (cy - float(b["cy"])) / float(b["ry"])
		var d: float = dx * dx + dy * dy
		if d < dmin:
			dmin = d
	var n1 := hash01(x, y, 3)
	var n2 := hash01(x, y, 4)
	return dmin < 0.84 or (dmin < 1.04 and n1 < 0.46) or (dmin < 1.24 and n2 < 0.10)


func _is_forest_shape(x: int, y: int) -> bool:
	var cx := float(x) + 0.5
	var cy := float(y) + 0.5
	for b in FOREST_BLOBS:
		var dx: float = (cx - float(b["cx"])) / float(b["rx"])
		var dy: float = (cy - float(b["cy"])) / float(b["ry"])
		var d: float = dx * dx + dy * dy
		if d < 0.88 + (hash01(x, y, 12) - 0.5) * 0.28:
			return true
		if d < 1.14 and hash01(x, y, 13) < 0.20:
			return true
	return false


func _is_in_meadow(x: int, y: int) -> bool:
	return x >= int(MEADOW["x0"]) and x <= int(MEADOW["x1"]) and y >= int(MEADOW["y0"]) and y <= int(MEADOW["y1"])


## 返回该格所在的山脊索引；-1 表示不是山地。山脊中央留 2 格宽山口。
func _mountain_ridge_at(x: int, y: int) -> int:
	var cx := float(x) + 0.5
	var cy := float(y) + 0.5
	for i in range(MOUNTAIN_RIDGES.size()):
		var r: Dictionary = MOUNTAIN_RIDGES[i]
		var dx: float = (cx - float(r["cx"])) / float(r["rx"])
		var dy: float = (cy - float(r["cy"])) / float(r["ry"])
		if dx * dx + dy * dy > 1.0:
			continue
		var pcy := int(round(float(r["cy"])))
		var pcx := int(round(float(r["cx"])))
		if String(r["pass"]) == "y" and (y == pcy or y == pcy - 1):
			continue
		if String(r["pass"]) == "x" and (x == pcx or x == pcx - 1):
			continue
		return i
	return -1


func _generate_tiles() -> void:
	world = []
	for y in range(ROWS):
		var row: Array = []
		for x in range(COLS):
			var tile := Tile.new()
			var water := _is_water_shape(x, y)
			var ridge := -1 if water else _mountain_ridge_at(x, y)
			if water:
				tile.terrain = "water"
			elif ridge >= 0:
				tile.terrain = "mountain"
				var rd: Dictionary = MOUNTAIN_RIDGES[ridge]
				if hash01(x, y, 41) < 0.62:
					tile.ore_kind = String(rd["ore"])
					tile.ore_cap = 4 + int(floor(hash01(x, y, 42) * 3.0))
					tile.ore = tile.ore_cap
			elif not _is_in_meadow(x, y) and _is_forest_shape(x, y):
				tile.terrain = "forest"
			row.append(tile)
		world.append(row)

	for y in range(ROWS):
		for x in range(COLS):
			var t: Tile = world[y][x]
			if t.terrain != "forest":
				continue
			t.wood_cap = WOOD_PER_TREE
			t.wood_left = WOOD_PER_TREE
			t.wood_regrow = 0.0
			if hash01(x, y, 21) < 0.34:
				var cap := 2 if hash01(x, y, 22) < 0.45 else 3
				t.berry_cap = cap
				t.berries = cap

	for b in INITIAL_BUSHES:
		var bx: int = b[0]
		var by: int = b[1]
		var t2: Tile = world[by][bx]
		t2.terrain = "grass"
		t2.bush = true
		t2.berry_cap = 3
		t2.berries = 3
		t2.regrow = 0.0


func _strip_tile_to_grass(t: Tile) -> void:
	if t.berries > 0:
		total_berries -= t.berries
	t.terrain = "grass"
	t.berries = 0
	t.berry_cap = 0
	t.bush = false
	t.regrow = 0.0
	t.wood_left = 0
	t.wood_cap = 0
	t.wood_regrow = 0.0
	t.ore_kind = ""
	t.ore = 0
	t.ore_cap = 0

# ------------------------------------------------------------
# 网格与占用
# ------------------------------------------------------------

func _in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < COLS and y < ROWS


func rebuild_occupancy() -> void:
	house_map = PackedInt32Array()
	house_map.resize(COLS * ROWS)
	house_map.fill(0)
	structure_map = PackedInt32Array()
	structure_map.resize(COLS * ROWS)
	structure_map.fill(0)
	site_map = PackedInt32Array()
	site_map.resize(COLS * ROWS)
	site_map.fill(0)
	for h in houses:
		for yy in range(h.hy, h.hy + 3):
			for xx in range(h.hx, h.hx + 3):
				if _in_bounds(xx, yy):
					house_map[yy * COLS + xx] = h.id
	for st in structures:
		for yy in range(st.hy, st.hy + 3):
			for xx in range(st.hx, st.hx + 3):
				if _in_bounds(xx, yy):
					structure_map[yy * COLS + xx] = st.id
	for s in sites:
		for yy in range(s.hy, s.hy + 3):
			for xx in range(s.hx, s.hx + 3):
				if _in_bounds(xx, yy):
					site_map[yy * COLS + xx] = s.id


func can_walk(x: int, y: int) -> bool:
	if not _in_bounds(x, y):
		return false
	if world[y][x].terrain == "water":
		return false
	var idx := y * COLS + x
	if house_map[idx] != 0:
		return false
	if structure_map[idx] != 0:
		return false
	if site_map[idx] != 0:
		return false
	return true


func is_porch_or_work(x: int, y: int) -> bool:
	for h in houses:
		if x == h.hx + 1 and y == h.hy + 3:
			return true
	for s in sites:
		if x == s.hx + 1 and y == s.hy + 3:
			return true
	return false


func person_tile(p: Person) -> Vector2i:
	return Vector2i(
		clampi(int(floor(p.px / TILE)), 0, COLS - 1),
		clampi(int(floor(p.py / TILE)), 0, ROWS - 1)
	)


func person_at_tile(x: int, y: int, ignore_id: int = -1) -> Person:
	for p in persons:
		if p.alive and p.id != ignore_id and person_tile(p).x == x and person_tile(p).y == y:
			return p
	return null


func is_terrain_tool(tool: String) -> bool:
	return tool == "grass" or tool == "forest" or tool == "water" or tool == "mountain"


func get_brush_tiles(cx: int, cy: int, size: int) -> Array[Vector2i]:
	var off := int(size / 2)
	var out: Array[Vector2i] = []
	for dy in range(-off, off + 1):
		for dx in range(-off, off + 1):
			var x := cx + dx
			var y := cy + dy
			if _in_bounds(x, y):
				out.append(Vector2i(x, y))
	return out


func get_tile_info(x: int, y: int) -> Dictionary:
	if not _in_bounds(x, y):
		return {}
	var t: Tile = world[y][x]
	return {
		"terrain": t.terrain,
		"berries": t.berries,
		"berry_cap": t.berry_cap,
		"bush": t.bush,
		"wood_left": t.wood_left,
		"wood_cap": t.wood_cap,
		"house_id": house_map[y * COLS + x],
		"structure_id": structure_map[y * COLS + x],
		"site_id": site_map[y * COLS + x],
		"ore_kind": t.ore_kind,
		"ore": t.ore,
		"ore_cap": t.ore_cap
	}


func is_food_tile(x: int, y: int) -> bool:
	return _in_bounds(x, y) and world[y][x].berries > 0


func is_wood_tile(x: int, y: int) -> bool:
	return _in_bounds(x, y) and world[y][x].terrain == "forest" and world[y][x].wood_left > 0

# ------------------------------------------------------------
# 居民记录
# ------------------------------------------------------------

func _make_house_record(hx: int, hy: int, owner_id: int) -> House:
	var house := House.new()
	house.id = next_house_id
	next_house_id += 1
	house.hx = hx
	house.hy = hy
	house.owner_id = owner_id
	houses.append(house)
	house_by_id[house.id] = house
	return house


func next_name() -> String:
	for i in range(NAMES.size()):
		var candidate: String = NAMES[(name_cursor + i) % NAMES.size()]
		var used := false
		for p in persons:
			if p.name == candidate:
				used = true
				break
		if not used:
			name_cursor = (name_cursor + i + 1) % NAMES.size()
			return candidate
	return "居民%d" % next_person_id


func _add_person(opts: Dictionary) -> Person:
	var p := Person.new()
	p.id = next_person_id
	next_person_id += 1
	p.name = opts["name"] if opts.has("name") else next_name()
	p.alive = true
	var tx: int = int(opts["tx"])
	var ty: int = int(opts["ty"])
	p.px = float(tx) * TILE + TILE * 0.5
	p.py = float(ty) * TILE + TILE * 0.5
	p.hunger = float(opts.get("hunger", 50.0))
	p.energy = float(opts.get("energy", 82.0))
	p.state = "idle"
	p.path = []
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.held_wood = 0
	p.held_stone = 0
	p.held_iron = 0
	p.ore_kind = ""
	p.ore_target = Vector2i(-1, -1)
	p.mine_id = -1
	p.home_id = int(opts.get("home_id", -1))
	p.site_id = -1
	p.target_house_id = -1
	p.inside = false
	p.idle_timer = float(opts.get("idle_timer", 0.05 + float(p.id % 4) * 0.06))
	p.think_timer = 0.0
	p.bite_timer = 0.0
	p.chop_timer = 0.0
	p.mine_timer = 0.0
	p.food_cooldown = 0.0
	p.last_food_log = -999.0
	p.last_reserve_log = -999.0
	p.last_ore_log = -999.0
	p.walk_phase = 0.0
	p.starve_timer = 0.0
	p.warned85 = false
	p.warned100 = false
	persons.append(p)
	person_by_id[p.id] = p
	return p

# ------------------------------------------------------------
# 寻路
# ------------------------------------------------------------

func _copy_path(src: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(src)
	return out


func _reconstruct_path(prev: PackedInt32Array, start_idx: int, end_idx: int) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var cur := end_idx
	var guard := 0
	while cur != start_idx and cur >= 0 and guard < 5000:
		path.append(Vector2i(cur % COLS, int(cur / COLS)))
		cur = prev[cur]
		guard += 1
	path.reverse()
	return path


## mode = 0：走到指定格 (gx, gy)；mode = 1：走到最近的浆果格；mode = 2：走到最近的木材格。
## 返回 {} 表示不可达；否则返回 {"x": int, "y": int, "path": Array[Vector2i]}。
func walk_cost_at(x: int, y: int) -> float:
	if not _in_bounds(x, y):
		return 999.0
	return MOUNTAIN_WALK_COST if world[y][x].terrain == "mountain" else 1.0


func _heap_push(nodes: Array, costs: Array, node: int, cost: int) -> void:
	nodes.append(node)
	costs.append(cost)
	var i := nodes.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if int(costs[parent]) <= cost:
			break
		nodes[i] = nodes[parent]
		costs[i] = costs[parent]
		i = parent
	nodes[i] = node
	costs[i] = cost


func _heap_pop(nodes: Array, costs: Array) -> int:
	var n := nodes.size()
	var top: int = int(nodes[0])
	var last_node: int = int(nodes[n - 1])
	var last_cost: int = int(costs[n - 1])
	nodes.pop_back()
	costs.pop_back()
	if n > 1:
		var i := 0
		var size := nodes.size()
		while true:
			var left := i * 2 + 1
			if left >= size:
				break
			var right := left + 1
			var child := left
			if right < size and int(costs[right]) < int(costs[left]):
				child = right
			if int(costs[child]) >= last_cost:
				break
			nodes[i] = nodes[child]
			costs[i] = costs[child]
			i = child
		nodes[i] = last_node
		costs[i] = last_cost
	return top


## 加权最短路：草地/森林 1.0、山地 2.0（整数放大 10 倍）。
## mode 0 = 走到指定格 (gx,gy)（A*）；mode 1 = 最近的食物；mode 2 = 最近的森林。
## 返回 {"x","y","path"}；不可达返回 {}。
func _bfs(sx: int, sy: int, mode: int, gx: int = -1, gy: int = -1) -> Dictionary:
	if not _in_bounds(sx, sy):
		return {}
	if mode == 0:
		if sx == gx and sy == gy:
			return {"x": gx, "y": gy, "path": []}
	elif mode == 1:
		if is_food_tile(sx, sy):
			return {"x": sx, "y": sy, "path": []}
	else:
		if is_wood_tile(sx, sy):
			return {"x": sx, "y": sy, "path": []}

	var total := COLS * ROWS
	var start_idx := sy * COLS + sx
	var dist := PackedInt32Array()
	dist.resize(total)
	dist.fill(0x3fffffff)
	var prev := PackedInt32Array()
	prev.resize(total)
	prev.fill(-1)
	var closed := PackedByteArray()
	closed.resize(total)
	closed.fill(0)
	var heap_nodes: Array = []
	var heap_costs: Array = []
	dist[start_idx] = 0
	var start_pri := 0
	if mode == 0:
		start_pri = (absi(sx - gx) + absi(sy - gy)) * 10
	_heap_push(heap_nodes, heap_costs, start_idx, start_pri)

	while not heap_nodes.is_empty():
		var cur: int = _heap_pop(heap_nodes, heap_costs)
		if closed[cur] != 0:
			continue
		closed[cur] = 1
		var cx := cur % COLS
		var cy := int(cur / COLS)
		var g := dist[cur]
		if mode == 0:
			if cx == gx and cy == gy:
				return {"x": cx, "y": cy, "path": _reconstruct_path(prev, start_idx, cur)}
		elif mode == 1:
			if is_food_tile(cx, cy):
				return {"x": cx, "y": cy, "path": _reconstruct_path(prev, start_idx, cur)}
		else:
			if is_wood_tile(cx, cy):
				return {"x": cx, "y": cy, "path": _reconstruct_path(prev, start_idx, cur)}
		for d in DIRS:
			var nx: int = cx + int(d[0])
			var ny: int = cy + int(d[1])
			if not _in_bounds(nx, ny):
				continue
			var ni := ny * COLS + nx
			if closed[ni] != 0:
				continue
			if not can_walk(nx, ny):
				continue
			var step := 20 if world[ny][nx].terrain == "mountain" else 10
			var ng := g + step
			if ng >= dist[ni]:
				continue
			dist[ni] = ng
			prev[ni] = cur
			var pri := ng
			if mode == 0:
				pri += (absi(nx - gx) + absi(ny - gy)) * 10
			_heap_push(heap_nodes, heap_costs, ni, pri)
	return {}


func _find_food_path_for(p: Person) -> Dictionary:
	var start := person_tile(p)
	return _bfs(start.x, start.y, 1)


func _find_wood_path_for(p: Person) -> Dictionary:
	var start := person_tile(p)
	return _bfs(start.x, start.y, 2)


func advance_path(p: Person, dt: float) -> String:
	var budget := WALK_SPEED * dt
	var moved := 0.0

	while p.path.size() > 0:
		var nxt: Vector2i = p.path[0]
		if not can_walk(nxt.x, nxt.y):
			p.path.clear()
			return "blocked"
		var tx := float(nxt.x) * TILE + TILE * 0.5
		var ty := float(nxt.y) * TILE + TILE * 0.5
		var dx := tx - p.px
		var dy := ty - p.py
		var dist := sqrt(dx * dx + dy * dy)
		# 山地：走 1 像素消耗 2 倍移动预算，实际速度约减半。
		var step_cost := walk_cost_at(nxt.x, nxt.y)
		var eff := dist * step_cost
		if eff <= budget:
			p.px = tx
			p.py = ty
			budget -= eff
			moved += dist
			p.path.pop_front()
		else:
			var k := budget / maxf(0.001, eff)
			p.px += dx * k
			p.py += dy * k
			moved += dist * k
			budget = 0.0
			break

	if moved > 0.0:
		p.walk_phase += moved
	if p.path.size() > 0:
		return "moving"
	return "arrived"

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
	p.state = "idle"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.ore_target = Vector2i(-1, -1)
	p.ore_kind = ""
	p.mine_id = -1
	p.target_house_id = -1
	p.chop_timer = 0.0
	p.mine_timer = 0.0
	p.idle_timer = delay


func _delete_site(site: Site, opts: Dictionary = {}) -> void:
	sites.erase(site)
	site_by_id.erase(site.id)
	var owner: Person = person_by_id.get(site.owner_id)
	if owner != null and owner.site_id == site.id:
		owner.site_id = -1
		if bool(opts.get("reset_owner", true)) and owner.state in ["goBuild", "build", "seekWood", "chopWood", "waitWood"]:
			reset_to_idle(owner, 0.05)
	rebuild_occupancy()


func _start_eating(p: Person) -> void:
	if p.food_target.x < 0:
		reset_to_idle(p, 0.03)
		return
	p.px = float(p.food_target.x) * TILE + TILE * 0.5
	p.py = float(p.food_target.y) * TILE + TILE * 0.5
	p.state = "eat"
	p.path.clear()
	p.target_house_id = -1
	p.bite_timer = BITE_TIME
	p.walk_phase = 0.0


func _try_start_seek_food(p: Person) -> bool:
	var res := _find_food_path_for(p)
	if res.is_empty():
		return false

	p.target_house_id = -1
	p.food_target = Vector2i(int(res["x"]), int(res["y"]))
	var new_path := _copy_path(res["path"])
	if new_path.is_empty():
		_start_eating(p)
		return true

	p.path = new_path
	p.state = "seekFood"
	if sim_time - p.last_food_log > 6.0:
		p.last_food_log = sim_time
		_log(p.name + " 饿了，出发去找浆果。", "food")
	return true


func _update_eating(p: Person, dt: float) -> void:
	p.bite_timer -= dt
	if p.bite_timer > 0.0:
		return

	var target := p.food_target
	if target.x < 0:
		reset_to_idle(p, 0.03)
		return

	var tile: Tile = world[target.y][target.x]
	if tile.berries > 0:
		tile.berries -= 1
		total_berries = maxi(0, total_berries - 1)
		p.hunger = maxf(0.0, p.hunger - BITE_RELIEF)
		_log(p.name + " 吃到了浆果，饥饿缓解了。", "food")
		if p.hunger > HUNGER_FULL and tile.berries > 0:
			p.bite_timer = BITE_TIME
			return

	p.food_target = Vector2i(-1, -1)
	reset_to_idle(p, 0.02)
	_decide(p)


func _try_claim_empty_house(p: Person) -> bool:
	if p.home_id != -1 and house_by_id.has(p.home_id):
		return false
	var start := person_tile(p)
	var empties: Array[House] = []
	for h in houses:
		if h.owner_id == -1:
			empties.append(h)
	if empties.is_empty():
		return false

	empties.sort_custom(func(a: House, b: House) -> bool:
		var da: int = absi(a.hx + 1 - start.x) + absi(a.hy + 3 - start.y)
		var db: int = absi(b.hx + 1 - start.x) + absi(b.hy + 3 - start.y)
		if da != db:
			return da < db
		return a.id < b.id
	)

	for house in empties:
		if house.owner_id != -1:
			continue
		var px := house.hx + 1
		var py := house.hy + 3
		if not can_walk(px, py):
			continue
		var res := _bfs(start.x, start.y, 0, px, py)
		if res.is_empty():
			continue
		if p.site_id != -1:
			var old_site: Site = site_by_id.get(p.site_id)
			if old_site != null:
				_delete_site(old_site, {"reset_owner": false})
			p.site_id = -1
		p.state = "claimHouse"
		p.target_house_id = house.id
		p.path = _copy_path(res["path"])
		p.food_target = Vector2i(-1, -1)
		return true
	return false


func _is_site_spot_free(hx: int, hy: int) -> bool:
	if hx < 0 or hy < 0 or hx + 2 >= COLS or hy + 3 >= ROWS:
		return false
	var wx := hx + 1
	var wy := hy + 3
	if not can_walk(wx, wy):
		return false
	if is_porch_or_work(wx, wy):
		return false
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			var idx := yy * COLS + xx
			if house_map[idx] != 0 or structure_map[idx] != 0 or site_map[idx] != 0:
				return false
			var t: Tile = world[yy][xx]
			if t.terrain != "grass" or t.bush:
				return false
			if is_porch_or_work(xx, yy):
				return false
			if person_at_tile(xx, yy) != null:
				return false
	return true


func _start_build_state(p: Person, site: Site) -> void:
	p.state = "build"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0


func _try_start_new_site(p: Person, kind: String = "house") -> bool:
	if p.site_id != -1:
		return false
	var start := person_tile(p)
	var candidates: Array[Dictionary] = []

	for hy in range(0, ROWS - 3):
		for hx in range(0, COLS - 2):
			if not _is_site_spot_free(hx, hy):
				continue
			var wx := hx + 1
			var wy := hy + 3
			var dist := absi(wx - start.x) + absi(wy - start.y)
			candidates.append({
				"hx": hx, "hy": hy, "wx": wx, "wy": wy,
				"dist": dist, "tie": hash01(hx, hy, 77)
			})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["dist"]) != int(b["dist"]):
			return int(a["dist"]) < int(b["dist"])
		if float(a["tie"]) != float(b["tie"]):
			return float(a["tie"]) < float(b["tie"])
		if int(a["hy"]) != int(b["hy"]):
			return int(a["hy"]) < int(b["hy"])
		return int(a["hx"]) < int(b["hx"])
	)

	var limit := mini(candidates.size(), SITE_SEARCH_LIMIT)
	for i in range(limit):
		var c: Dictionary = candidates[i]
		var wx: int = int(c["wx"])
		var wy: int = int(c["wy"])
		var test := _bfs(start.x, start.y, 0, wx, wy)
		if test.is_empty():
			continue

		var site := Site.new()
		site.id = next_site_id
		next_site_id += 1
		site.hx = int(c["hx"])
		site.hy = int(c["hy"])
		site.owner_id = p.id
		site.progress = 0.0
		site.kind = kind
		site.is_blueprint = false
		site.wood_required = _site_wood_cost(kind)
		site.wood_paid = false
		site.wood_announced = false
		site.no_wood_logged = false
		sites.append(site)
		site_by_id[site.id] = site
		rebuild_occupancy()

		# 预占地块后重新寻路，保证路线不会穿过未来的房屋。
		var res := _bfs(start.x, start.y, 0, wx, wy)
		if res.is_empty():
			sites.erase(site)
			site_by_id.erase(site.id)
			rebuild_occupancy()
			continue

		p.site_id = site.id
		p.target_house_id = -1
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.chop_timer = 0.0
		p.state = "goBuild"
		p.path = _copy_path(res["path"])
		return true
	return false


## 仓库触发：当村庄木材总量达到储备目标、又超过当前存储上限，
## 且没有正在建造的仓库时，居民会主动选址建一座仓库。
func _storehouse_needed() -> bool:
	if _active_storehouse_sites() > 0:
		return false
	return total_wood() >= wood_reserve_target() and total_wood() > wood_capacity()


func _try_start_storehouse(p: Person) -> bool:
	if p.site_id != -1 or not _storehouse_needed():
		return false
	if not _try_start_new_site(p, "storehouse"):
		return false
	_log(p.name + " 的木材放不下了，决定建造一座仓库。", "build")
	return true


# ------------------------------------------------------------
# 矿场 / 采矿
# ------------------------------------------------------------

func ore_target_for(kind: String) -> int:
	return ORE_IRON_TARGET if kind == "iron" else ORE_STONE_TARGET


func ore_stock(kind: String) -> int:
	return iron if kind == "iron" else stone


func ore_label(kind: String) -> String:
	return "铁矿" if kind == "iron" else "石料"


func _ore_held(p: Person, kind: String) -> int:
	return p.held_iron if kind == "iron" else p.held_stone


func _in_mine_range(mine: Structure, x: int, y: int) -> bool:
	var cx := mine.hx + 1
	var cy := mine.hy + 1
	return absi(x - cx) <= MINE_RANGE and absi(y - cy) <= MINE_RANGE


## 某块 3×3 矿场用地（左上角 hx,hy）附近是否有可开采的矿点。
func _ore_near_spot(hx: int, hy: int, kind: String = "") -> bool:
	var cx := hx + 1
	var cy := hy + 1
	for ty in range(maxi(0, cy - MINE_RANGE), mini(ROWS - 1, cy + MINE_RANGE) + 1):
		for tx in range(maxi(0, cx - MINE_RANGE), mini(COLS - 1, cx + MINE_RANGE) + 1):
			var t: Tile = world[ty][tx]
			if t.terrain == "mountain" and t.ore > 0 and (kind == "" or t.ore_kind == kind):
				return true
	return false


## 给矿场观察台/悬停信息使用：范围内剩余的矿点数量与储量。
func mine_ore_summary(mine: Structure) -> Dictionary:
	var out := {"stone_tiles": 0, "iron_tiles": 0, "stone": 0, "iron": 0}
	if mine == null:
		return out
	for ty in range(maxi(0, mine.hy + 1 - MINE_RANGE), mini(ROWS - 1, mine.hy + 1 + MINE_RANGE) + 1):
		for tx in range(maxi(0, mine.hx + 1 - MINE_RANGE), mini(COLS - 1, mine.hx + 1 + MINE_RANGE) + 1):
			if not _in_mine_range(mine, tx, ty):
				continue
			var t: Tile = world[ty][tx]
			if t.terrain != "mountain" or t.ore <= 0:
				continue
			if t.ore_kind == "iron":
				out["iron_tiles"] = int(out["iron_tiles"]) + 1
				out["iron"] = int(out["iron"]) + t.ore
			elif t.ore_kind == "stone":
				out["stone_tiles"] = int(out["stone_tiles"]) + 1
				out["stone"] = int(out["stone"]) + t.ore
	return out


func _find_ore_job(p: Person, mines: Array, kind: String) -> Dictionary:
	var start := person_tile(p)
	var candidates: Array[Dictionary] = []
	var seen: Dictionary = {}
	for mine in mines:
		for ty in range(maxi(0, mine.hy + 1 - MINE_RANGE), mini(ROWS - 1, mine.hy + 1 + MINE_RANGE) + 1):
			for tx in range(maxi(0, mine.hx + 1 - MINE_RANGE), mini(COLS - 1, mine.hx + 1 + MINE_RANGE) + 1):
				if not _in_mine_range(mine, tx, ty):
					continue
				var key := ty * COLS + tx
				if seen.has(key):
					continue
				var t: Tile = world[ty][tx]
				if t.terrain != "mountain" or t.ore <= 0 or t.ore_kind != kind:
					continue
				seen[key] = true
				candidates.append({
					"x": tx, "y": ty, "mine_id": mine.id,
					"dist": absi(tx - start.x) + absi(ty - start.y)
				})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["dist"]) != int(b["dist"]):
			return int(a["dist"]) < int(b["dist"])
		if int(a["y"]) != int(b["y"]):
			return int(a["y"]) < int(b["y"])
		return int(a["x"]) < int(b["x"])
	)
	var limit := mini(candidates.size(), 32)
	for i in range(limit):
		var c: Dictionary = candidates[i]
		var tx2: int = int(c["x"])
		var ty2: int = int(c["y"])
		var t2: Tile = world[ty2][tx2]
		if t2.terrain != "mountain" or t2.ore <= 0 or t2.ore_kind != kind:
			continue
		var res := _bfs(start.x, start.y, 0, tx2, ty2)
		if res.is_empty():
			continue
		return {"x": tx2, "y": ty2, "mine_id": int(c["mine_id"]), "path": res["path"]}
	return {}


## 白天没有更高优先任务时，去矿场附近的矿点开采石料/铁矿。
func _try_start_mining(p: Person) -> bool:
	if p.site_id != -1:
		return false
	var mines: Array = []
	for st in structures:
		if st.kind == "mine":
			mines.append(st)
	if mines.is_empty():
		return false
	var want: Array[String] = []
	if stone + p.held_stone < ORE_STONE_TARGET:
		want.append("stone")
	if iron + p.held_iron < ORE_IRON_TARGET:
		want.append("iron")
	if want.is_empty():
		return false
	for kind in want:
		var job := _find_ore_job(p, mines, kind)
		if job.is_empty():
			continue
		p.ore_kind = kind
		p.ore_target = Vector2i(int(job["x"]), int(job["y"]))
		p.mine_id = int(job["mine_id"])
		p.state = "seekOre"
		p.path = _copy_path(job["path"])
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.chop_timer = 0.0
		p.mine_timer = 0.0
		p.think_timer = 0.0
		if sim_time - p.last_ore_log > 8.0:
			p.last_ore_log = sim_time
			_log(p.name + " 去矿场开采" + ore_label(kind) + "。", "build")
		return true
	return false


func _start_mine_ore(p: Person) -> void:
	p.state = "mineOre"
	p.path.clear()
	p.mine_timer = ORE_MINE_TIME
	p.think_timer = 0.0


func _resume_site(p: Person) -> bool:
	if p.site_id == -1:
		return false
	var site: Site = site_by_id.get(p.site_id)
	if site == null or site.owner_id != p.id:
		p.site_id = -1
		return false
	var start := person_tile(p)
	var wx := site.hx + 1
	var wy := site.hy + 3
	if not can_walk(wx, wy):
		_delete_site(site)
		return false
	var res := _bfs(start.x, start.y, 0, wx, wy)
	if res.is_empty():
		_delete_site(site)
		return false
	p.state = "goBuild"
	p.path = _copy_path(res["path"])
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0
	return true


func _send_to_site(p: Person, site: Site) -> bool:
	if site == null or site.owner_id != p.id:
		return false
	var start := person_tile(p)
	var wx := site.hx + 1
	var wy := site.hy + 3
	if not can_walk(wx, wy):
		return false
	var res := _bfs(start.x, start.y, 0, wx, wy)
	if res.is_empty():
		return false
	p.state = "goBuild"
	p.path = _copy_path(res["path"])
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0
	return true


## 认领一张无人负责的蓝图。任何居民都可以接下；没有房的居民盖房屋蓝图会住进去，
## 已经有房的居民盖房屋蓝图则是为村庄添一座空屋，仓库/知识塔蓝图是社区工程。
## allowed_kinds 为空表示三种蓝图都可以认领。
func _try_claim_blueprint(p: Person, allowed_kinds: Array = []) -> bool:
	if p.site_id != -1:
		return false
	var start := person_tile(p)
	var open_sites: Array[Site] = []
	for s in sites:
		if s.owner_id == -1 and (allowed_kinds.is_empty() or allowed_kinds.has(s.kind)):
			open_sites.append(s)
	if open_sites.is_empty():
		return false
	open_sites.sort_custom(func(a: Site, b: Site) -> bool:
		var da: int = absi(a.hx + 1 - start.x) + absi(a.hy + 3 - start.y)
		var db: int = absi(b.hx + 1 - start.x) + absi(b.hy + 3 - start.y)
		if da != db:
			return da < db
		return a.id < b.id
	)
	for site in open_sites:
		if site.owner_id != -1:
			continue
		var wx := site.hx + 1
		var wy := site.hy + 3
		if not can_walk(wx, wy):
			continue
		var res := _bfs(start.x, start.y, 0, wx, wy)
		if res.is_empty():
			continue
		site.owner_id = p.id
		p.site_id = site.id
		p.state = "goBuild"
		p.path = _copy_path(res["path"])
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.chop_timer = 0.0
		_log(p.name + " 接下了%s蓝图。" % _kind_name(site.kind), "build")
		return true
	return false


## 到达工地：木材足够就扣除库存并开工；不够就先去森林砍树。
func _arrive_at_site(p: Person, site: Site) -> void:
	if site == null or site.owner_id != p.id or p.site_id != site.id:
		p.site_id = -1
		reset_to_idle(p, 0.03)
		return
	var t := person_tile(p)
	if t.x != site.hx + 1 or t.y != site.hy + 3:
		reset_to_idle(p, 0.03)
		return
	if site.wood_paid:
		_start_build_state(p, site)
		return
	if p.held_wood + wood >= site.wood_required:
		var need := site.wood_required
		var from_held := mini(p.held_wood, need)
		p.held_wood -= from_held
		need -= from_held
		wood -= need
		site.wood_paid = true
		site.progress = 0.0
		var build_label := _kind_name(site.kind)
		_log("木材备齐，" + p.name + " 开始施工（" + build_label + "）。", "build")
		_start_build_state(p, site)
	else:
		_begin_gather_wood(p, site)


func _begin_gather_wood(p: Person, site: Site) -> void:
	if site == null or site.owner_id != p.id or p.site_id != site.id:
		reset_to_idle(p, 0.03)
		return
	if p.held_wood + wood >= site.wood_required:
		if not _send_to_site(p, site):
			_delete_site(site)
		return
	if not site.wood_announced:
		site.wood_announced = true
		_log(p.name + " 去森林收集木材。", "build")
	_seek_next_wood(p, site)


## 找下一棵可砍的树；已经站在有木材的森林格上时会直接进入砍伐。
func _seek_next_wood(p: Person, site: Site) -> void:
	var res := _find_wood_path_for(p)
	if res.is_empty():
		p.state = "waitWood"
		p.path.clear()
		p.wood_target = Vector2i(-1, -1)
		p.idle_timer = 1.5
		if not site.no_wood_logged:
			site.no_wood_logged = true
			_log("附近没有可砍伐的树木，" + p.name + " 只能先等着。", "danger")
		return
	var tx := int(res["x"])
	var ty := int(res["y"])
	p.wood_target = Vector2i(tx, ty)
	var new_path := _copy_path(res["path"])
	if new_path.is_empty():
		p.state = "chopWood"
		p.path.clear()
		p.chop_timer = chop_time()
	else:
		p.state = "seekWood"
		p.path = new_path


## 一次砍伐结束后：木材够了就回工地；不够就继续找下一棵树。
func _continue_gather_wood(p: Person, site: Site) -> void:
	if site == null or site.owner_id != p.id or p.site_id != site.id:
		reset_to_idle(p, 0.03)
		return
	if p.held_wood + wood >= site.wood_required:
		if not _send_to_site(p, site):
			_delete_site(site)
		return
	_seek_next_wood(p, site)


func _start_go_home(p: Person, house: House) -> bool:
	if house == null or house.owner_id != p.id:
		return false
	var start := person_tile(p)
	var px := house.hx + 1
	var py := house.hy + 3
	if not can_walk(px, py):
		return false
	var res := _bfs(start.x, start.y, 0, px, py)
	if res.is_empty():
		return false
	p.state = "goHome"
	p.target_house_id = house.id
	p.path = _copy_path(res["path"])
	p.food_target = Vector2i(-1, -1)
	return true


func _enter_home(p: Person, house: House, quiet: bool = false) -> void:
	if house == null or house.owner_id != p.id:
		reset_to_idle(p, 0.05)
		return
	var px := clampi(house.hx + 1, 0, COLS - 1)
	var py := clampi(house.hy + 3, 0, ROWS - 1)
	p.px = float(px) * TILE + TILE * 0.5
	p.py = float(py) * TILE + TILE * 0.5
	p.inside = true
	p.state = "inside"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.think_timer = 0.45
	p.idle_timer = 0.0
	p.walk_phase = 0.0
	if not quiet:
		_log(p.name + " 回屋睡觉了。", "sleep")


func _wake_up(p: Person) -> void:
	if not p.inside:
		return
	p.inside = false
	p.state = "idle"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.idle_timer = 0.02
	p.think_timer = 0.0
	p.bite_timer = 0.0
	_log(p.name + " 睡醒了，走出家门。", "sleep")


func _start_wander(p: Person) -> void:
	var start := person_tile(p)
	var home := _get_owned_house(p)
	var center := Vector2i(home.hx + 1, home.hy + 3) if home != null else start

	for attempt in range(8):
		var radius := 2 + int(floor(rng.randf() * 6.0))
		var angle := rng.randf() * TAU
		var tx := clampi(int(round(float(center.x) + cos(angle) * float(radius))), 0, COLS - 1)
		var ty := clampi(int(round(float(center.y) + sin(angle) * float(radius) * 0.8)), 0, ROWS - 1)
		if tx == start.x and ty == start.y:
			continue
		if not can_walk(tx, ty):
			continue
		if world[ty][tx].terrain == "mountain":
			continue
		var res := _bfs(start.x, start.y, 0, tx, ty)
		if res.is_empty():
			continue
		var new_path := _copy_path(res["path"])
		p.state = "wander" if not new_path.is_empty() else "idle"
		p.path = new_path
		p.food_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.idle_timer = 1.0 + rng.randf() * 2.0
		return

	p.state = "idle"
	p.path.clear()
	p.idle_timer = 0.7 + rng.randf() * 0.8


## 空闲时去森林收集“储备木材”：随身最多带 4 份，达到携带上限或村庄储备目标就回去。
func _try_start_reserve_gather(p: Person) -> bool:
	if p.site_id != -1:
		return false
	if p.held_wood >= personal_cap() or total_wood() >= wood_reserve_target():
		return false
	var res := _find_wood_path_for(p)
	if res.is_empty():
		return false
	if sim_time - p.last_reserve_log > 10.0:
		p.last_reserve_log = sim_time
		_log(p.name + " 去森林收集储备木材。", "build")
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	_reserve_gather_step(p)
	return p.state == "seekReserveWood" or p.state == "chopReserveWood" or p.state == "waitReserveWood"


## 储备采集的一步：继续砍同一棵树 / 找下一棵；达到上限/目标就回去做决定。
func _reserve_gather_step(p: Person) -> void:
	if p.held_wood >= personal_cap() or total_wood() >= wood_reserve_target():
		reset_to_idle(p, 0.03)
		_decide(p)
		return
	var res := _find_wood_path_for(p)
	if res.is_empty():
		p.state = "waitReserveWood"
		p.path.clear()
		p.wood_target = Vector2i(-1, -1)
		p.idle_timer = 1.5
		return
	p.wood_target = Vector2i(int(res["x"]), int(res["y"]))
	var new_path := _copy_path(res["path"])
	if new_path.is_empty():
		p.state = "chopReserveWood"
		p.path.clear()
		p.chop_timer = chop_time()
	else:
		p.state = "seekReserveWood"
		p.path = new_path


func _decide(p: Person) -> void:
	if not p.alive or p.inside:
		return
	p.idle_timer = 0.0
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	if p.held_wood > 0:
		_deposit_held_wood(p)
	if p.held_stone > 0:
		stone += p.held_stone
		p.held_stone = 0
	if p.held_iron > 0:
		iron += p.held_iron
		p.held_iron = 0
	var night := is_night()

	# 1. 饥饿优先
	if p.hunger >= HUNGER_SEEK:
		if _try_start_seek_food(p):
			return

	var home := _get_owned_house(p)

	# 2. 夜晚：有房回家；没有家就继续工地/认领空屋和蓝图/自己盖房
	if night:
		if home != null:
			# 未完成的工地/蓝图留在原地，天亮后再继续。
			if _start_go_home(p, home):
				return
			p.state = "sleepOutside"
			p.idle_timer = 1.2
			return
		if p.site_id != -1:
			if _resume_site(p):
				return
		if _try_claim_empty_house(p):
			return
		if _try_claim_blueprint(p, ["house"]):
			return
		if _try_start_new_site(p):
			return
		if _try_claim_blueprint(p, ["storehouse", "tower", "mine"]):
			return
		p.state = "sleepOutside"
		p.path.clear()
		p.idle_timer = 1.2
		return

	# 3. 白天：手上有工地就先回去干完
	if p.site_id != -1:
		if _resume_site(p):
			return

	if home == null:
		# 无家可归：空屋 → 房屋蓝图 → 自己选址盖房 → 社区蓝图
		if p.site_id == -1:
			if _try_claim_empty_house(p):
				return
			if _try_claim_blueprint(p, ["house"]):
				return
			if _try_start_new_site(p):
				return
			if _try_claim_blueprint(p, ["storehouse", "tower", "mine"]):
				return
	else:
		# 有房的居民白天可以接下任意蓝图：为村庄添置空屋、仓库或知识塔。
		if p.site_id == -1:
			if _try_claim_blueprint(p):
				return

	# 4. 白天没有其他工作时：木材多得放不下 → 建仓库；否则去砍储备木材。
	if p.site_id == -1:
		if _try_start_storehouse(p):
			return
		if _try_start_mining(p):
			return
		if _try_start_reserve_gather(p):
			return
		if p.hunger >= HUNGER_SEEK:
			p.state = "hungry"
			p.path.clear()
			p.idle_timer = 1.2
		else:
			_start_wander(p)


func _complete_site(site: Site, p: Person) -> void:
	var had_home: bool = _get_owned_house(p) != null
	sites.erase(site)
	site_by_id.erase(site.id)
	p.site_id = -1

	for yy in range(site.hy, site.hy + 3):
		for xx in range(site.hx, site.hx + 3):
			var t: Tile = world[yy][xx]
			if t.berries > 0:
				total_berries -= t.berries
			t.terrain = "grass"
			t.berries = 0
			t.berry_cap = 0
			t.bush = false
			t.regrow = 0.0
			t.wood_left = 0
			t.wood_cap = 0
			t.wood_regrow = 0.0

	if site.kind == "storehouse" or site.kind == "tower" or site.kind == "mine":
		var structure := Structure.new()
		structure.id = next_structure_id
		next_structure_id += 1
		structure.hx = site.hx
		structure.hy = site.hy
		structure.kind = site.kind
		structures.append(structure)
		structure_by_id[structure.id] = structure
		p.state = "idle"
		p.path.clear()
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.chop_timer = 0.0
		p.idle_timer = 0.02
		rebuild_occupancy()
		if site.kind == "storehouse":
			var new_cap := wood_capacity()
			_log(p.name + " 建好了一座仓库，木材存储上限提升至 %d。" % new_cap, "build")
			pending_toasts.append({"text": "仓库建成！木材存储上限提升至 %d。" % new_cap, "tone": "good"})
		elif site.kind == "tower":
			var rate := knowledge_rate()
			_log(p.name + " 建好了一座知识塔，知识产出提升至 %.2f/秒。" % rate, "build")
			pending_toasts.append({"text": "知识塔建成！知识产出提升至 %.2f/秒。" % rate, "tone": "good"})
		else:
			_log(p.name + " 建好了一座矿场，居民可以去开采石料与铁矿了。", "build")
			pending_toasts.append({"text": "矿场建成！居民会去开采石料与铁矿。", "tone": "good"})
		_decide(p)
		return

	var house := House.new()
	house.id = next_house_id
	next_house_id += 1
	house.hx = site.hx
	house.hy = site.hy
	# 无家可归的建造者会住进自己的新家；已经有房的建造者只是为村庄添一座空屋。
	house.owner_id = -1 if had_home else p.id
	houses.append(house)
	house_by_id[house.id] = house

	if not had_home:
		p.home_id = house.id
	p.state = "idle"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0
	p.idle_timer = 0.02
	rebuild_occupancy()
	if had_home:
		_log(p.name + " 建好了一座新房，等待新居民入住。", "build")
	else:
		_log(p.name + " 建好了新家！", "build")
	_decide(p)


func _update_person(p: Person, dt: float) -> void:
	if not p.alive:
		return
	var night_now := is_night()

	# --- 室内睡眠 -------------------------------------------------
	if p.inside:
		if not night_now:
			_wake_up(p)
			return
		p.energy = minf(100.0, p.energy + ENERGY_SLEEP_RATE * dt)
		p.hunger = minf(100.0, p.hunger + HUNGER_SLEEP_RATE * dt)
		p.think_timer -= dt
		if p.think_timer <= 0.0:
			p.think_timer = 0.7
			if p.hunger >= HUNGER_WAKE and total_berries > 0:
				var res := _find_food_path_for(p)
				if not res.is_empty():
					p.inside = false
					p.food_target = Vector2i(int(res["x"]), int(res["y"]))
					p.target_house_id = -1
					var new_path := _copy_path(res["path"])
					if new_path.is_empty():
						_start_eating(p)
					else:
						p.state = "seekFood"
						p.path = new_path
					_log(p.name + " 饿醒了，摸黑起来找吃的。", "food")
					return
				p.think_timer = 1.4
		return

	# --- 清醒时的饥饿与精力 --------------------------------------
	var sleeping_outside := p.state == "sleepOutside"
	var hunger_rate := HUNGER_OUTSIDE_SLEEP_RATE if sleeping_outside else HUNGER_RATE
	p.hunger = minf(100.0, p.hunger + hunger_rate * dt)

	if sleeping_outside:
		p.energy = minf(100.0, p.energy + ENERGY_OUTSIDE_SLEEP_RATE * dt)
		p.starve_timer = 0.0
	else:
		p.energy = maxf(0.0, p.energy - ENERGY_RATE * dt)
		if p.hunger >= 100.0:
			p.starve_timer += dt
			if not p.warned100:
				p.warned100 = true
				p.warned85 = true
				_log(p.name + " 饿得眼前发黑，快撑不住了！", "danger")
			if p.starve_timer >= STARVE_LIMIT:
				_kill_person(p, "starve")
				return
		else:
			p.starve_timer = 0.0
			if p.hunger < 82.0:
				p.warned85 = false
			if p.hunger < 72.0:
				p.warned100 = false
			if p.hunger >= 85.0 and not p.warned85:
				p.warned85 = true
				_log(p.name + " 饿得发慌，得赶紧找吃的。", "danger")

	# --- 黄昏 / 黎明造成的状态修正 --------------------------------
	if night_now:
		if p.state in ["seekReserveWood", "chopReserveWood", "waitReserveWood", "seekOre", "mineOre"]:
			# 储备采集与采矿只在白天进行；晚上收工（随身物资保留到第二天）。
			reset_to_idle(p, 0.01)
		elif p.state in ["wander", "goBuild", "build", "seekWood", "chopWood", "waitWood"]:
			var home := _get_owned_house(p)
			if home != null:
				# 有房的居民晚上收工回家；未完成的工地/蓝图保留，第二天继续。
				reset_to_idle(p, 0.01)
	if not night_now:
		if p.state == "goHome":
			reset_to_idle(p, 0.02)
		elif p.state == "sleepOutside":
			reset_to_idle(p, 0.02)

	# --- 饥饿打断闲逛 / 建造 / 回家 -------------------------------
	p.food_cooldown = maxf(0.0, p.food_cooldown - dt)
	if p.hunger >= HUNGER_SEEK and total_berries > 0 and p.food_cooldown <= 0.0 and p.state != "seekFood" and p.state != "eat" and p.state != "hungry" and p.state != "sleepOutside":
		p.food_cooldown = 0.55
		if _try_start_seek_food(p):
			return

	# --- 状态机 ---------------------------------------------------
	match p.state:
		"idle", "hungry":
			p.idle_timer -= dt
			if p.idle_timer <= 0.0:
				_decide(p)

		"sleepOutside":
			p.idle_timer -= dt
			if p.idle_timer <= 0.0:
				_decide(p)

		"wander":
			var r := advance_path(p, dt)
			if r == "blocked":
				reset_to_idle(p, 0.04)
			elif r == "arrived":
				p.state = "idle"
				p.idle_timer = 1.0 + rng.randf() * 2.0

		"seekFood":
			if p.food_target.x < 0:
				reset_to_idle(p, 0.03)
			else:
				var ft: Tile = world[p.food_target.y][p.food_target.x]
				if ft == null or ft.berries <= 0:
					reset_to_idle(p, 0.03)
				else:
					var r2 := advance_path(p, dt)
					if r2 == "blocked":
						reset_to_idle(p, 0.04)
					elif r2 == "arrived":
						if ft.berries > 0:
							_start_eating(p)
						else:
							reset_to_idle(p, 0.03)

		"eat":
			_update_eating(p, dt)

		"goBuild":
			var site: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site == null or site.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(p, 0.03)
			else:
				var r3 := advance_path(p, dt)
				if r3 == "blocked":
					reset_to_idle(p, 0.04)
				elif r3 == "arrived":
					var t := person_tile(p)
					if t.x == site.hx + 1 and t.y == site.hy + 3:
						_arrive_at_site(p, site)
					else:
						reset_to_idle(p, 0.03)

		"seekWood":
			var site_w: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site_w == null or site_w.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(p, 0.03)
			else:
				var rw := advance_path(p, dt)
				if rw == "blocked":
					reset_to_idle(p, 0.04)
				elif rw == "arrived":
					_begin_gather_wood(p, site_w)

		"chopWood":
			var site_c: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site_c == null or site_c.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(p, 0.03)
			else:
				p.chop_timer -= dt
				if p.chop_timer <= 0.0:
					var pt := person_tile(p)
					var tree: Tile = world[pt.y][pt.x]
					if tree.terrain == "forest" and tree.wood_left > 0:
						tree.wood_left -= 1
						p.held_wood = mini(personal_cap(), p.held_wood + 1)
						_continue_gather_wood(p, site_c)
					else:
						# 目标树被神之手移走，或被别的人砍完了：重新找一棵。
						_begin_gather_wood(p, site_c)

		"waitWood":
			var site_wait: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site_wait == null or site_wait.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(p, 0.03)
			else:
				p.idle_timer -= dt
				if p.idle_timer <= 0.0:
					_begin_gather_wood(p, site_wait)

		"seekReserveWood":
			var rr := advance_path(p, dt)
			if rr == "blocked":
				reset_to_idle(p, 0.04)
			elif rr == "arrived":
				_reserve_gather_step(p)

		"chopReserveWood":
			p.chop_timer -= dt
			if p.chop_timer <= 0.0:
				var rpt := person_tile(p)
				var rtree: Tile = world[rpt.y][rpt.x]
				if rtree.terrain == "forest" and rtree.wood_left > 0:
					rtree.wood_left -= 1
					p.held_wood = mini(personal_cap(), p.held_wood + 1)
				_reserve_gather_step(p)

		"waitReserveWood":
			p.idle_timer -= dt
			if p.idle_timer <= 0.0:
				_reserve_gather_step(p)

		"seekOre":
			var ore_mine: Structure = structure_by_id.get(p.mine_id) if p.mine_id != -1 else null
			var ore_ok := false
			if ore_mine != null and ore_mine.kind == "mine" and _in_bounds(p.ore_target.x, p.ore_target.y):
				var ot: Tile = world[p.ore_target.y][p.ore_target.x]
				ore_ok = ot.terrain == "mountain" and ot.ore > 0 and ot.ore_kind == p.ore_kind
			if not ore_ok:
				reset_to_idle(p, 0.05)
			elif ore_stock(p.ore_kind) + _ore_held(p, p.ore_kind) >= ore_target_for(p.ore_kind):
				reset_to_idle(p, 0.03)
			else:
				var ro := advance_path(p, dt)
				if ro == "blocked":
					reset_to_idle(p, 0.04)
				elif ro == "arrived":
					var pot := person_tile(p)
					if pot.x == p.ore_target.x and pot.y == p.ore_target.y:
						_start_mine_ore(p)
					else:
						reset_to_idle(p, 0.04)

		"mineOre":
			var mine_work: Structure = structure_by_id.get(p.mine_id) if p.mine_id != -1 else null
			var ore_good := false
			if mine_work != null and mine_work.kind == "mine" and _in_bounds(p.ore_target.x, p.ore_target.y):
				var ot2: Tile = world[p.ore_target.y][p.ore_target.x]
				ore_good = ot2.terrain == "mountain" and ot2.ore > 0 and ot2.ore_kind == p.ore_kind
			if not ore_good:
				reset_to_idle(p, 0.04)
			elif ore_stock(p.ore_kind) + _ore_held(p, p.ore_kind) >= ore_target_for(p.ore_kind):
				reset_to_idle(p, 0.02)
			else:
				p.mine_timer -= dt
				if p.mine_timer <= 0.0:
					var target_t: Tile = world[p.ore_target.y][p.ore_target.x]
					var target_kind := p.ore_kind
					var cap := ORE_CARRY_CAP
					var target_n := ore_target_for(target_kind)
					if target_t.ore > 0 and ore_stock(target_kind) + _ore_held(p, target_kind) < target_n:
						target_t.ore -= 1
						if target_kind == "iron":
							p.held_iron = mini(cap, p.held_iron + 1)
						else:
							p.held_stone = mini(cap, p.held_stone + 1)
					var carried := _ore_held(p, target_kind)
					if target_t.ore <= 0 or carried >= cap or ore_stock(target_kind) + carried >= target_n:
						reset_to_idle(p, 0.04)
					else:
						p.mine_timer = ORE_MINE_TIME

		"build":
			var site2: Site = site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site2 == null or site2.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(p, 0.03)
			else:
				var t2 := person_tile(p)
				if t2.x != site2.hx + 1 or t2.y != site2.hy + 3:
					reset_to_idle(p, 0.03)
				else:
					site2.progress = minf(1.0, site2.progress + dt / build_time())
					if site2.progress >= 1.0:
						_complete_site(site2, p)

		"goHome":
			var house: House = house_by_id.get(p.target_house_id) if p.target_house_id != -1 else null
			if house == null or house.owner_id != p.id:
				p.target_house_id = -1
				reset_to_idle(p, 0.03)
			else:
				var r4 := advance_path(p, dt)
				if r4 == "blocked":
					reset_to_idle(p, 0.04)
				elif r4 == "arrived":
					if not is_night():
						reset_to_idle(p, 0.03)
					else:
						var t3 := person_tile(p)
						if t3.x == house.hx + 1 and t3.y == house.hy + 3:
							_enter_home(p, house)
						else:
							reset_to_idle(p, 0.03)

		"claimHouse":
			var house2: House = house_by_id.get(p.target_house_id) if p.target_house_id != -1 else null
			if house2 == null or (house2.owner_id != -1 and house2.owner_id != p.id):
				p.target_house_id = -1
				reset_to_idle(p, 0.03)
			else:
				var r5 := advance_path(p, dt)
				if r5 == "blocked":
					reset_to_idle(p, 0.04)
				elif r5 == "arrived":
					if house2.owner_id == -1:
						house2.owner_id = p.id
						p.home_id = house2.id
						p.target_house_id = -1
						p.path.clear()
						p.idle_timer = 0.02
						if is_night():
							p.state = "idle"
							_enter_home(p, house2, true)
							_log(p.name + " 搬进空屋，终于有地方睡觉了。", "sleep")
						else:
							p.state = "idle"
							_log(p.name + " 搬进了一座空屋。", "build")
					elif house2.owner_id == p.id:
						if is_night():
							_enter_home(p, house2)
						else:
							reset_to_idle(p, 0.03)
					else:
						p.target_house_id = -1
						reset_to_idle(p, 0.03)

		_:
			reset_to_idle(p, 0.05)

# ------------------------------------------------------------
# 模拟时钟
# ------------------------------------------------------------

func advance_time(dt: float) -> void:
	var prev := tod
	var next := tod + dt
	if prev < DAY_LENGTH and next >= DAY_LENGTH:
		_log("夜幕降临，居民们陆续回家。", "sleep")
	if next >= CYCLE:
		next -= CYCLE
		day += 1
		_log("第 %d 天，天亮了。" % day, "nature")
		_try_natural_migration()
	tod = next


## 自然迁入：每个黎明，如果空屋、住房与食物条件都合适，会有新居民搬进空屋。
## 初始 1 人/黎明；研究「律法」后最多 2 人/黎明且不再检查平均饥饿。
func _try_natural_migration() -> int:
	var moved := 0
	var limit := migration_per_dawn()
	for i in range(limit):
		if persons.is_empty():
			break
		if persons.size() >= population_cap():
			break
		if homeless_count() > 0:
			break
		if total_berries < MIGRATION_MIN_BERRIES:
			break
		if avg_hunger() > migration_hunger_limit() + 0.0001:
			break
		var empty: House = null
		for h in houses:
			if h.owner_id == -1:
				empty = h
				break
		if empty == null:
			break
		var spot := _find_nearest_open_tile(empty.hx + 1, empty.hy + 3)
		if spot.x < 0:
			break
		var newcomer := _add_person({
			"tx": spot.x,
			"ty": spot.y,
			"home_id": empty.id,
			"hunger": rng.randf_range(40.0, 56.0),
			"energy": 84.0,
			"idle_timer": 0.15
		})
		empty.owner_id = newcomer.id
		_log("新的居民 %s 迁入了聚落，住进了空屋。" % newcomer.name, "nature")
		pending_toasts.append({"text": "新居民 %s 迁入了聚落。" % newcomer.name, "tone": "info"})
		moved += 1
	return moved


func regrow_berries(dt: float) -> void:
	for y in range(ROWS):
		for x in range(COLS):
			var t: Tile = world[y][x]
			if t.berry_cap <= t.berries:
				if t.regrow != 0.0:
					t.regrow = 0.0
				continue
			t.regrow += dt
			if t.regrow >= berry_regrow_time():
				var regrow_at := berry_regrow_time()
				var gain := mini(t.berry_cap - t.berries, int(floor(t.regrow / regrow_at)))
				t.regrow -= float(gain) * regrow_at
				t.berries += gain
				total_berries += gain


func regrow_wood(dt: float) -> void:
	for y in range(ROWS):
		for x in range(COLS):
			var t: Tile = world[y][x]
			if t.terrain != "forest" or t.wood_cap <= 0:
				t.wood_regrow = 0.0
				continue
			if t.wood_left >= t.wood_cap:
				t.wood_regrow = 0.0
				continue
			t.wood_regrow += dt
			if t.wood_regrow >= WOOD_REGROW_TIME:
				var gain := mini(t.wood_cap - t.wood_left, int(floor(t.wood_regrow / WOOD_REGROW_TIME)))
				t.wood_regrow -= float(gain) * WOOD_REGROW_TIME
				t.wood_left += gain


func simulate(dt: float) -> void:
	sim_time += dt
	advance_time(dt)
	regrow_berries(dt)
	regrow_wood(dt)
	_advance_knowledge(dt)
	_advance_research(dt)
	var snapshot: Array = persons.duplicate()
	for p in snapshot:
		if p.alive:
			_update_person(p, dt)


func jump_time() -> void:
	if is_night():
		day += 1
		tod = 0.5
		_log("第 %d 天，天亮了。" % day, "nature")
		var snapshot: Array = persons.duplicate()
		for p in snapshot:
			if p.alive and p.inside:
				_wake_up(p)
		_try_natural_migration()
	else:
		tod = DAY_LENGTH + START_TOD_NIGHT_EPS
		_log("夜幕降临，居民们陆续回家。", "sleep")

# ------------------------------------------------------------
# 神之手：地形、食物、房屋、居民
# ------------------------------------------------------------

func _find_nearest_open_tile(sx: int, sy: int) -> Vector2i:
	sx = clampi(sx, 0, COLS - 1)
	sy = clampi(sy, 0, ROWS - 1)
	var total := COLS * ROWS
	var visited := PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var queue := PackedInt32Array()
	queue.resize(total)
	var head := 0
	var tail := 0
	var start_idx := sy * COLS + sx
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1
	while head < tail:
		var cur := queue[head]
		head += 1
		var cx := cur % COLS
		var cy := int(cur / COLS)
		if can_walk(cx, cy):
			return Vector2i(cx, cy)
		for d in DIRS:
			var nx: int = cx + int(d[0])
			var ny: int = cy + int(d[1])
			if not _in_bounds(nx, ny):
				continue
			var ni := ny * COLS + nx
			if visited[ni] == 1:
				continue
			visited[ni] = 1
			queue[tail] = ni
			tail += 1
	return Vector2i(-1, -1)


func _find_nearest_free_tile(cx: int, cy: int) -> Vector2i:
	var total := COLS * ROWS
	var visited := PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var queue := PackedInt32Array()
	queue.resize(total)
	var head := 0
	var tail := 0
	var start_idx := cy * COLS + cx
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1
	while head < tail:
		var cur := queue[head]
		head += 1
		var x := cur % COLS
		var y := int(cur / COLS)
		if can_walk(x, y) and person_at_tile(x, y) == null:
			return Vector2i(x, y)
		for d in DIRS:
			var nx: int = x + int(d[0])
			var ny: int = y + int(d[1])
			if not _in_bounds(nx, ny):
				continue
			if not can_walk(nx, ny):
				continue
			var ni := ny * COLS + nx
			if visited[ni] == 1:
				continue
			visited[ni] = 1
			queue[tail] = ni
			tail += 1
	return Vector2i(-1, -1)


func _kill_person(p: Person, reason: String) -> void:
	if not p.alive:
		return
	p.alive = false
	if p.inside:
		p.inside = false

	if p.site_id != -1:
		var site: Site = site_by_id.get(p.site_id)
		p.site_id = -1
		if site != null:
			_delete_site(site, {"reset_owner": false})
	if p.home_id != -1:
		var house: House = house_by_id.get(p.home_id)
		if house != null and house.owner_id == p.id:
			house.owner_id = -1
		p.home_id = -1

	person_by_id.erase(p.id)
	persons.erase(p)

	if reason == "starve":
		_log(p.name + " 没能等到食物，永远倒下了。", "danger")
	else:
		_log(p.name + " 被水冲走了。", "danger")

	var none_left := persons.is_empty()
	rebuild_occupancy()
	if none_left:
		pending_toasts.append({"text": "世界安静了——用「居民」之手重新创造生命吧。", "tone": "warn"})


func paint_terrain_tiles(tiles: Array, terrain: String) -> Dictionary:
	var result := {"changed": 0, "houses": 0, "storehouses": 0, "towers": 0, "mines": 0, "sites": 0, "drowned": 0, "ejects": 0}
	var changed: Array[Vector2i] = []
	var seen: Dictionary = {}

	for pos in tiles:
		var px: int = pos.x
		var py: int = pos.y
		if not _in_bounds(px, py):
			continue
		var key := py * COLS + px
		if seen.has(key):
			continue
		seen[key] = true
		var t: Tile = world[py][px]
		if t.terrain == terrain and not (terrain == "grass" and t.bush):
			continue
		changed.append(Vector2i(px, py))
	if changed.is_empty():
		return result

	result["changed"] = changed.size()
	var changed_keys: Dictionary = {}
	for pos in changed:
		changed_keys[pos.y * COLS + pos.x] = true

	var awake_before: Dictionary = {}
	for p in persons:
		if not p.inside:
			awake_before[p.id] = p

	# 地块被改变或门廊被淹的房屋会被毁掉。
	var houses_to_destroy: Array[House] = []
	for h in houses:
		var hit := false
		for yy in range(h.hy, h.hy + 3):
			for xx in range(h.hx, h.hx + 3):
				if changed_keys.has(yy * COLS + xx):
					hit = true
					break
			if hit:
				break
		if not hit and terrain == "water" and changed_keys.has((h.hy + 3) * COLS + (h.hx + 1)):
			hit = true
		if hit:
			houses_to_destroy.append(h)

	# 工地被改变或被淹没时取消。
	var sites_to_destroy: Array[Site] = []
	for s in sites:
		var hit2 := false
		for yy in range(s.hy, s.hy + 3):
			for xx in range(s.hx, s.hx + 3):
				if changed_keys.has(yy * COLS + xx):
					hit2 = true
					break
			if hit2:
				break
		if not hit2 and terrain == "water" and changed_keys.has((s.hy + 3) * COLS + (s.hx + 1)):
			hit2 = true
		if hit2:
			sites_to_destroy.append(s)

	# 仓库 / 知识塔被改变时会倒塌。
	var structures_to_destroy: Array[Structure] = []
	for st in structures:
		var hit3 := false
		for yy in range(st.hy, st.hy + 3):
			for xx in range(st.hx, st.hx + 3):
				if changed_keys.has(yy * COLS + xx):
					hit3 = true
					break
			if hit3:
				break
		if hit3:
			structures_to_destroy.append(st)

	var ejected: Array[Dictionary] = []

	# 先移除受影响的房屋
	for h in houses_to_destroy:
		houses.erase(h)
		house_by_id.erase(h.id)
		var owner: Person = person_by_id.get(h.owner_id) if h.owner_id != -1 else null
		if owner != null:
			if owner.home_id == h.id:
				owner.home_id = -1
			if owner.inside:
				owner.inside = false
				owner.state = "idle"
				owner.path.clear()
				owner.food_target = Vector2i(-1, -1)
				owner.target_house_id = -1
				owner.think_timer = 0.0
				owner.idle_timer = 0.08
				ejected.append({"p": owner, "x": h.hx + 1, "y": h.hy + 3})
			elif owner.target_house_id == h.id:
				if owner.state == "goHome" or owner.state == "claimHouse":
					reset_to_idle(owner, 0.05)
				else:
					owner.target_house_id = -1

	# 再移除受影响的工地
	for s in sites_to_destroy:
		sites.erase(s)
		site_by_id.erase(s.id)
		var owner2: Person = person_by_id.get(s.owner_id)
		if owner2 != null and owner2.site_id == s.id:
			owner2.site_id = -1
			if owner2.state in ["goBuild", "build", "seekWood", "chopWood", "waitWood"]:
				reset_to_idle(owner2, 0.05)

	for st in structures_to_destroy:
		structures.erase(st)
		structure_by_id.erase(st.id)

	var storehouses_destroyed := 0
	var towers_destroyed := 0
	var mines_destroyed := 0
	for st in structures_to_destroy:
		if st.kind == "tower":
			towers_destroyed += 1
		elif st.kind == "mine":
			mines_destroyed += 1
		else:
			storehouses_destroyed += 1

	var lost_stock_wood := 0
	if not structures_to_destroy.is_empty():
		var cap_after := wood_capacity()
		if wood > cap_after:
			lost_stock_wood = wood - cap_after
			wood = cap_after

	if not houses_to_destroy.is_empty() or not sites_to_destroy.is_empty() or not structures_to_destroy.is_empty():
		rebuild_occupancy()

	# 写入新地形
	for pos in changed:
		var t2: Tile = world[pos.y][pos.x]
		if t2.berries > 0:
			total_berries = maxi(0, total_berries - t2.berries)
		t2.terrain = terrain
		t2.berries = 0
		t2.berry_cap = 0
		t2.bush = false
		t2.regrow = 0.0
		t2.wood_left = 0
		t2.wood_cap = 0
		t2.wood_regrow = 0.0
		t2.ore_kind = ""
		t2.ore = 0
		t2.ore_cap = 0
		if terrain == "forest" and hash01(pos.x, pos.y, 31) < 0.5:
			t2.berry_cap = 3
			t2.berries = 3
			total_berries += 3
		if terrain == "forest":
			t2.wood_cap = WOOD_PER_TREE
			t2.wood_left = WOOD_PER_TREE
			t2.wood_regrow = 0.0
	rebuild_occupancy()

	# 改变前站在地上、如今被水淹没的居民会被冲走。
	if terrain == "water":
		var victims: Array[Person] = []
		for p in persons:
			if not p.alive or not awake_before.has(p.id):
				continue
			var pt := person_tile(p)
			if changed_keys.has(pt.y * COLS + pt.x):
				victims.append(p)
		for p in victims:
			_kill_person(p, "drown")
			result["drowned"] = int(result["drowned"]) + 1

	terrain_rev += 1

	# 原本在屋内睡觉、房屋被毁的屋主被移到最近的空地。
	for e in ejected:
		var p2: Person = e["p"]
		if not p2.alive:
			continue
		var spot := _find_nearest_open_tile(int(e["x"]), int(e["y"]))
		if spot.x >= 0:
			p2.px = float(spot.x) * TILE + TILE * 0.5
			p2.py = float(spot.y) * TILE + TILE * 0.5
		else:
			p2.px = float(clampi(int(e["x"]), 0, COLS - 1)) * TILE + TILE * 0.5
			p2.py = float(clampi(int(e["y"]), 0, ROWS - 1)) * TILE + TILE * 0.5
		p2.inside = false
		p2.state = "idle"
		p2.path.clear()
		p2.food_target = Vector2i(-1, -1)
		p2.target_house_id = -1
		p2.idle_timer = 0.08
		result["ejects"] = int(result["ejects"]) + 1

	result["houses"] = houses_to_destroy.size()
	result["storehouses"] = storehouses_destroyed
	result["towers"] = towers_destroyed
	result["mines"] = mines_destroyed
	result["sites"] = sites_to_destroy.size()

	if houses_to_destroy.size() > 0:
		var label := _terrain_label(terrain)
		var verb := _terrain_verb(terrain)
		var amount := (" %d 座房屋" % houses_to_destroy.size()) if houses_to_destroy.size() > 1 else "一座房屋"
		_log(label + verb + "了" + amount + "，屋主失去了家。", "god")
	if sites_to_destroy.size() > 0:
		var amount2 := (" %d 处工地" % sites_to_destroy.size()) if sites_to_destroy.size() > 1 else "一处工地"
		_log(_terrain_label(terrain) + "毁掉了" + amount2 + "，建造者需要重新安排。", "god")
	if storehouses_destroyed > 0:
		var label3 := _terrain_label(terrain)
		var verb3 := _terrain_verb(terrain)
		var amount3 := (" %d 座仓库" % storehouses_destroyed) if storehouses_destroyed > 1 else "一座仓库"
		var cap_now := wood_capacity()
		_log(label3 + verb3 + "了" + amount3 + "，木材存储上限降至 %d。" % cap_now, "god")
		if lost_stock_wood > 0:
			_log("仓库倒塌，%d 份库存木材散失了。" % lost_stock_wood, "danger")
	if towers_destroyed > 0:
		var label4 := _terrain_label(terrain)
		var verb4 := _terrain_verb(terrain)
		var amount4 := (" %d 座知识塔" % towers_destroyed) if towers_destroyed > 1 else "一座知识塔"
		_log(label4 + verb4 + "了" + amount4 + "，知识产出降至 %.2f/秒。" % knowledge_rate(), "god")
	if mines_destroyed > 0:
		var label5 := _terrain_label(terrain)
		var verb5 := _terrain_verb(terrain)
		var amount5 := (" %d 座矿场" % mines_destroyed) if mines_destroyed > 1 else "一座矿场"
		_log(label5 + verb5 + "了" + amount5 + "，居民需要另找矿场工作。", "god")

	return result


func _terrain_label(terrain: String) -> String:
	if terrain == "water":
		return "水域"
	if terrain == "forest":
		return "森林"
	if terrain == "mountain":
		return "山地"
	return "草地"


func _terrain_verb(terrain: String) -> String:
	if terrain == "water":
		return "冲毁"
	if terrain == "forest":
		return "掩埋"
	if terrain == "mountain":
		return "覆盖"
	return "覆盖"


## 在已有山地上单独放置矿点（石料/铁矿）。非山地格会被跳过；返回实际放置数量。
func paint_ore_tiles(tiles: Array, kind: String) -> Dictionary:
	if kind != "stone" and kind != "iron":
		return {"ok": false, "placed": 0, "reason": "未知的矿种。"}
	var placed := 0
	var seen: Dictionary = {}
	for pos in tiles:
		var px: int = pos.x
		var py: int = pos.y
		if not _in_bounds(px, py):
			continue
		var key := py * COLS + px
		if seen.has(key):
			continue
		seen[key] = true
		var t: Tile = world[py][px]
		if t.terrain != "mountain":
			continue
		t.ore_kind = kind
		t.ore_cap = ORE_PER_TILE
		t.ore = ORE_PER_TILE
		placed += 1
	if placed == 0:
		return {"ok": false, "placed": 0, "reason": "只能在已有山地上放置矿点，先用「山地」之手画出山地。"}
	_log("神在 %d 处山地上放置了%s矿点。" % [placed, ore_label(kind)], "god")
	return {"ok": true, "placed": placed, "reason": ""}


func place_food_at_tile(cx: int, cy: int) -> Dictionary:
	if not _in_bounds(cx, cy):
		return {"ok": false, "changed": false, "reason": "这里超出了世界边界。"}
	var idx := cy * COLS + cx
	if house_map[idx] != 0 or structure_map[idx] != 0 or site_map[idx] != 0:
		return {"ok": false, "changed": false, "reason": "房屋、仓库、知识塔、矿场和工地里不能放浆果丛。"}
	var t: Tile = world[cy][cx]
	if t.terrain == "water":
		return {"ok": false, "changed": false, "reason": "水域里长不出浆果，换块草地或森林吧。"}
	if t.terrain == "mountain":
		return {"ok": false, "changed": false, "reason": "山地上长不出浆果丛，换块草地或森林吧。"}
	if t.berry_cap >= 3 and t.berries >= 3:
		return {"ok": true, "changed": false, "reason": ""}
	var old := t.berries
	t.berry_cap = 3
	t.berries = 3
	t.regrow = 0.0
	total_berries += 3 - old
	t.bush = (t.terrain == "grass")
	return {"ok": true, "changed": true, "reason": ""}


func can_place_house(hx: int, hy: int, kind: String = "house") -> Dictionary:
	if hx < 0 or hy < 0 or hx + 2 >= COLS or hy + 3 >= ROWS:
		return {"ok": false, "reason": "这里放不下 3×3 的蓝图，门前还需要留出一格空地。"}
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			if is_porch_or_work(xx, yy):
				return {"ok": false, "reason": "不能挡住别人家的门廊或工地。"}
			var idx := yy * COLS + xx
			if house_map[idx] != 0 or structure_map[idx] != 0 or site_map[idx] != 0:
				return {"ok": false, "reason": "这里已经有房屋、仓库、知识塔、矿场或工地了。"}
			if world[yy][xx].terrain == "water":
				return {"ok": false, "reason": "水面上放不了蓝图，先在岸边选块空地吧。"}
			if world[yy][xx].terrain == "mountain":
				return {"ok": false, "reason": "山地上放不了蓝图，先用「草地」之手把它平整成草地吧。"}
			if person_at_tile(xx, yy) != null:
				return {"ok": false, "reason": "有居民正站在这里，等他们走开再放吧。"}
	var px := hx + 1
	var py := hy + 3
	if is_porch_or_work(px, py):
		return {"ok": false, "reason": "门前需要留出一格空地。"}
	if not can_walk(px, py):
		return {"ok": false, "reason": "门前需要留出一格不被水淹的空地。"}
	if kind == "mine" and not _ore_near_spot(hx, hy):
		return {"ok": false, "reason": "矿场需要建在矿脉附近：6 格内至少有一处石料或铁矿矿点。"}
	return {"ok": true, "reason": ""}


## 玩家用「蓝图」之手放置的是一张待认领的房屋蓝图（Site.owner_id = -1）；
## 居民会先收集木材，交付后才会开始施工，完工时才变成真正的 House。
func place_blueprint_at_tile(cx: int, cy: int, kind: String = "house") -> Dictionary:
	if not ["house", "storehouse", "tower", "mine"].has(kind):
		return {"ok": false, "reason": "未知的蓝图类型。"}
	var hx := cx - 1
	var hy := cy - 1
	var check := can_place_house(hx, hy, kind)
	if not bool(check["ok"]):
		return {"ok": false, "reason": check["reason"]}
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			_strip_tile_to_grass(world[yy][xx])
	var site := Site.new()
	site.id = next_site_id
	next_site_id += 1
	site.hx = hx
	site.hy = hy
	site.owner_id = -1
	site.progress = 0.0
	site.kind = kind
	site.is_blueprint = true
	site.wood_required = _site_wood_cost(kind)
	site.wood_paid = false
	site.wood_announced = false
	site.no_wood_logged = false
	sites.append(site)
	site_by_id[site.id] = site
	rebuild_occupancy()
	terrain_rev += 1
	_log("神放置了一张%s蓝图。" % _kind_name(kind), "god")
	return {"ok": true, "site": site, "reason": ""}


func spawn_person_at_tile(cx: int, cy: int) -> Dictionary:
	if not _in_bounds(cx, cy):
		return {"ok": false, "reason": "这里超出了世界边界。"}
	if world[cy][cx].terrain == "water":
		return {"ok": false, "reason": "居民没法站在水里，换一块陆地吧。"}
	var idx := cy * COLS + cx
	if house_map[idx] != 0 or structure_map[idx] != 0 or site_map[idx] != 0:
		return {"ok": false, "reason": "这里被房屋、仓库、知识塔、矿场或工地占着，换一块空地吧。"}
	var spot := _find_nearest_free_tile(cx, cy)
	if spot.x < 0:
		return {"ok": false, "reason": "附近没有可以站的地方了。"}
	var p := _add_person({
		"tx": spot.x,
		"ty": spot.y,
		"hunger": 48.0 + rng.randf() * 14.0,
		"energy": 72.0 + rng.randf() * 18.0,
		"idle_timer": 0.25 + rng.randf() * 0.35
	})
	_log("神创造了一位新居民：" + p.name + "。", "god")
	return {"ok": true, "person": p, "tile": spot, "reason": ""}
