extends RefCounted
## 时间/昼夜模块：纯函数 + 时钟推进。
##
## v1 兼容语义：
## - 一个游戏日 = CYCLE（72 秒），DAY_LENGTH 42 秒白天、NIGHT_LENGTH 30 秒夜晚；
## - Sim.simulate(dt) 每步调用 advance(sim, dt)，让 tod 跨过 DAY_LENGTH/CYCLE；
## - 跨过黄昏写日志，跨过 CYCLE 进入新一天并触发自然迁入（由 Population 负责）。
##
## P1 后续可在本模块之上接入"100 天一年 / 25 天一季"等日历配置，
## 但 P0 不实现季节行为。当前时间尺度由 constants.gd 的数值决定。

const Cfg = preload("res://scripts/sim/constants.gd")

## P1 B2 日历常量：年/季/日均为派生值，不改变 v1 的 72 秒日与 day/tod 语义。
const DAYS_PER_YEAR := 100
const DAYS_PER_SEASON := 25
const SEASON_ORDER := ["spring", "summer", "autumn", "winter"]
const SEASON_NAMES := {"spring": "春", "summer": "夏", "autumn": "秋", "winter": "冬"}


## 第几天（从 1 起）所在年份（从 1 起）。无上限。
static func year_of(day: int) -> int:
	if day <= 0:
		return 1
	return int((day - 1) / DAYS_PER_YEAR) + 1


## 年内第几天：1..DAYS_PER_YEAR。
static func day_of_year(day: int) -> int:
	if day <= 0:
		return 1
	return ((day - 1) % DAYS_PER_YEAR) + 1


## 季节索引：0 春 / 1 夏 / 2 秋 / 3 冬。
static func season_index(day: int) -> int:
	return int((day_of_year(day) - 1) / DAYS_PER_SEASON) % SEASON_ORDER.size()


static func season_id(day: int) -> String:
	return String(SEASON_ORDER[season_index(day)])


static func season_name(day: int) -> String:
	return String(SEASON_NAMES.get(season_id(day), season_id(day)))


## 季节内第几天：1..DAYS_PER_SEASON。
static func day_of_season(day: int) -> int:
	return ((day - 1) % DAYS_PER_SEASON) + 1


## 季节内进度 0..1（含当天 tod 的日内进度；72 秒日固定，legacy 同样适用）。
static func season_progress(day: int, tod: float) -> float:
	var in_day: float = clampf(tod / Cfg.CYCLE, 0.0, 1.0)
	return clampf((float(day_of_season(day) - 1) + in_day) / float(DAYS_PER_SEASON), 0.0, 1.0)


static func hour_at(t: float) -> float:
	if t < Cfg.DAY_LENGTH:
		return 6.0 + (t / Cfg.DAY_LENGTH) * 14.0
	return 20.0 + ((t - Cfg.DAY_LENGTH) / Cfg.NIGHT_LENGTH) * 10.0


static func format_clock(tod: float, t: float = -1.0) -> String:
	if t < 0.0:
		t = tod
	var h := fmod(hour_at(t), 24.0)
	if h < 0.0:
		h += 24.0
	var minutes := int(floor(h * 60.0 + 1e-6))
	var hh := int(minutes / 60) % 24
	var mm := minutes % 60
	return "%02d:%02d" % [hh, mm]


static func is_night(tod: float) -> bool:
	return tod >= Cfg.DAY_LENGTH


static func get_phase(tod: float, t: float = -1.0) -> String:
	if t < 0.0:
		t = tod
	if t >= Cfg.DAY_LENGTH:
		return "夜晚"
	var h := 6.0 + (t / Cfg.DAY_LENGTH) * 14.0
	if h < 7.0:
		return "清晨"
	if h >= 18.0:
		return "黄昏"
	return "白昼"


static func darkness_at(t: float) -> float:
	var dusk_start := Cfg.DAY_LENGTH - 4.5
	var dawn_start := Cfg.CYCLE - 3.0
	if t < dusk_start:
		return 0.0
	if t < Cfg.DAY_LENGTH:
		var k := (t - dusk_start) / (Cfg.DAY_LENGTH - dusk_start)
		return Cfg.NIGHT_ALPHA * k * k * (3.0 - 2.0 * k)
	if t < dawn_start:
		return Cfg.NIGHT_ALPHA
	var k2 := (Cfg.CYCLE - t) / (Cfg.CYCLE - dawn_start)
	return Cfg.NIGHT_ALPHA * k2 * k2 * (3.0 - 2.0 * k2)


## 推进 v1 的 tod/day；跨黄昏写日志，跨黎明进入新一天并触发自然迁入。
static func advance(sim, dt: float) -> void:
	var prev: float = sim.tod
	var next: float = sim.tod + dt
	if prev < Cfg.DAY_LENGTH and next >= Cfg.DAY_LENGTH:
		sim._log("夜幕降临，居民们陆续回家。", "sleep")
	if next >= Cfg.CYCLE:
		next -= Cfg.CYCLE
		sim.day += 1
		sim._log("第 %d 天，天亮了。" % sim.day, "nature")
		sim._try_natural_migration()
	sim.tod = next


## 神之手"拨到夜晚/清晨"：保持 v1 语义。
static func jump(sim) -> void:
	if sim.is_night():
		sim.day += 1
		sim.tod = 0.5
		sim._log("第 %d 天，天亮了。" % sim.day, "nature")
		var snapshot: Array = sim.persons.duplicate()
		for p in snapshot:
			if p.alive and p.inside:
				sim._wake_up(p)
		sim._try_natural_migration()
	else:
		sim.tod = Cfg.DAY_LENGTH + Cfg.START_TOD_NIGHT_EPS
		sim._log("夜幕降临，居民们陆续回家。", "sleep")
