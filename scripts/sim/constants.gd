extends RefCounted
## 模拟数值常量（v1 兼容基线）。
##
## 这里只放"规则数值"：世界尺寸、节奏、居民/木材/矿石/知识/迁入等参数。
## 内容定义（科技/时代/地形/工具/建筑/名字）在 data/ 下的 JSON，由
## content_registry.gd 加载；世界观/地图布局由 world.gd 持有（后续由 B1 替换）。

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

# 工具/移动方向
const DIRS := [[0, -1], [1, 0], [0, 1], [-1, 0]]
