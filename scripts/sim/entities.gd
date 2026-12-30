extends RefCounted
## 模拟实体数据类（纯数据，不含行为）。
##
## 这些类由 Sim 持有并公开（Sim.Tile / Sim.Person / ... 为兼容别名）。
## 模块只通过 sim.world / sim.persons 等字段读写它们。

const Cfg = preload("res://scripts/sim/constants.gd")
const Content = preload("res://scripts/sim/content_registry.gd")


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
	var race_id: String = "human"         # E1：种族 id（默认人类）；数据定义见 data/races.json
	var settlement_id: int = 1            # F1：所属聚落 id（默认聚落 1）
	var faction_id: int = 1               # F1：所属势力 id（默认势力 1）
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
	# --- P1-Pop（仅 population_enabled 时初始化/入档；默认值保持 legacy 中性） ---
	var sex: String = "female"             # "female" / "male"（P1 家庭配对用；与种族无关）
	var age_days: float = 3.0              # 游戏内年龄（天）；成年=3 日（测试值，可调）
	var life_stage: String = "adult"       # child / adult / elder
	var health: float = 100.0              # 0..100（P1 D1）
	var body_temp: float = 36.5            # 体温 °C，受季节/气候/庇护/取暖影响
	var illness_days: float = 0.0          # 轻病剩余天数
	var injury_days: float = 0.0           # 轻伤剩余天数
	var health_cause: String = ""          # 最近主要健康损伤原因（用于死因）
	var profession: String = ""            # D3 岗位（job id）
	var skills: Dictionary = {}            # skill_id -> 等级（1.0 起，随工作成长）
	var household_id: int = 0              # 户 id（0=无）
	var spouse_id: int = -1
	var parent_ids: Array[int] = []
	var child_ids: Array[int] = []
	var guardian_id: int = -1
	var next_birth_at: float = 0.0         # 下次可妊娠的 sim_time（秒）；0=未排期
	var pregnant_until: float = -1.0       # 妊娠到期 sim_time（秒）；-1=未孕
	var work_phase: String = ""            # ""/commute/work/cut/haul/warm/blocked
	var work_target: Vector2i = Vector2i(-1, -1)
	var work_timer: float = 0.0
	var work_blocked: String = ""          # 最近一次停工原因（可解释）
	var eat_source: String = ""            # ""/meal/eco（popEat 正在取食的来源）


class House:
	var id: int = 0
	var hx: int = 0
	var hy: int = 0
	var owner_id: int = -1
	var settlement_id: int = 1
	var faction_id: int = 1


class Structure:
	var id: int = 0
	var hx: int = 0
	var hy: int = 0
	var kind: String = "storehouse"    # "storehouse" / "tower" / "mine"
	var settlement_id: int = 1
	var faction_id: int = 1


class Site:
	var id: int = 0
	var hx: int = 0
	var hy: int = 0
	var owner_id: int = -1
	var settlement_id: int = 1
	var faction_id: int = 1
	var progress: float = 0.0
	var kind: String = "house"          # "house" / "storehouse" / "tower" / "mine"
	var is_blueprint: bool = false      # 神放置的蓝图；未认领时 owner_id = -1
	var wood_required: int = Content.building_cost("house")
	var wood_paid: bool = false         # 木材是否已交付；交付后才开始施工进度
	var wood_announced: bool = false    # 是否已记录“去收集木材”的日志
	var no_wood_logged: bool = false    # 是否已记录“附近没有木材”
