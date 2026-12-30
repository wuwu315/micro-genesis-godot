extends RefCounted
## 人口/个体模块：居民记录、AI 状态机、建造/采集/采矿/睡眠、迁入/死亡与神之手造人。
##
## 由 Sim 门面调用；状态机字段与 v1 行为保持一致。P0 不新增生命周期/职业/种族行为。
## 后续 D1–D3（需求/生命周期/工作）与 E1/E2（种族差异）在本模块或新模块上扩展。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const World = preload("res://scripts/sim/world.gd")
const Paths = preload("res://scripts/sim/pathfinding.gd")
const Economy = preload("res://scripts/sim/economy.gd")
const Technology = preload("res://scripts/sim/technology.gd")
const TimeModule = preload("res://scripts/sim/time.gd")
const Events = preload("res://scripts/sim/events.gd")
const Spatial = preload("res://scripts/sim/spatial_index.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site


## P1-Pop：房屋是否可供该居民使用（legacy 仍严格 owner_id == p.id；Pop 允许同户成员）。
static func _can_use_house(sim, p: Person, house: House) -> bool:
	if house == null:
		return false
	if house.owner_id == p.id:
		return true
	if sim.population_enabled and sim.population_house_allows(p, house):
		return true
	return false


static func _ore_stock_for(sim, p: Person, kind: String) -> int:
	if sim.population_enabled:
		var s = sim.settlements.get(p.settlement_id, null)
		if s != null:
			return int(s.iron) if kind == "iron" else int(s.stone)
	return int(sim.iron) if kind == "iron" else int(sim.stone)


static func _deposit_held_ore(sim, p: Person) -> void:
	if p.held_stone <= 0 and p.held_iron <= 0:
		return
	if sim.population_enabled:
		var s = sim.settlements.get(p.settlement_id, null)
		if s != null:
			s.stone = int(s.stone) + p.held_stone
			s.iron = int(s.iron) + p.held_iron
		else:
			sim.stone += p.held_stone
			sim.iron += p.held_iron
	else:
		sim.stone += p.held_stone
		sim.iron += p.held_iron
	p.held_stone = 0
	p.held_iron = 0


static func _site_wood_stock(sim, p: Person) -> int:
	if sim.population_enabled:
		var s = sim.settlements.get(p.settlement_id, null)
		if s != null:
			return int(s.wood)
	return int(sim.wood)


static func _deduct_site_wood(sim, p: Person, amount: int) -> void:
	if amount <= 0:
		return
	if sim.population_enabled:
		var s = sim.settlements.get(p.settlement_id, null)
		if s != null:
			s.wood = maxi(0, int(s.wood) - amount)
			return
	sim.wood = maxi(0, int(sim.wood) - amount)


static func get_person_state_info(sim, p: Person) -> Dictionary:
	var has_home: bool = p.home_id != -1 and sim.house_by_id.has(p.home_id)
	var site: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
	var site_kind: String = site.kind if site != null else ""
	match p.state:
		"idle":
			if p.hunger >= Cfg.HUNGER_SEEK:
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
				return {"label": "收集木材", "tone": "build", "note": "%s工地还缺木材，正走去森林找一棵可以砍的树。" % Economy._kind_name(sim, site_kind)}
			return {"label": "收集木材", "tone": "build", "note": "工地还缺木材，正走去森林找一棵可以砍的树。"}
		"chopWood":
			return {"label": "砍伐木材", "tone": "build", "note": "正在砍树；每砍下一根都先装进随身木材（上限 %d 份），再用于工地。" % Economy.personal_cap(sim)}
		"waitWood":
			return {"label": "缺少木材", "tone": "danger", "note": "附近没有可以砍伐的树木。种一片森林，或者等树重新长出木材。"}
		"seekReserveWood":
			return {"label": "收集储备木材", "tone": "build", "note": "暂时没有工地要忙，正为村庄收集储备木材。"}
		"chopReserveWood":
			return {"label": "砍伐储备木材", "tone": "build", "note": "正在砍储备木材；随身最多带 %d 份，装不下时就会考虑建仓库。" % Economy.personal_cap(sim)}
		"waitReserveWood":
			return {"label": "缺少储备木材", "tone": "warn", "note": "附近没有可砍的树，储备木材先停一停。等树恢复或种一片森林。"}
		"seekOre":
			var ore_name = Economy.ore_label(sim, p.ore_kind)
			return {"label": "前往矿点", "tone": "build", "note": "矿场附近有%s矿点，正赶去开采；山地会拖慢脚步。" % ore_name}
		"mineOre":
			var ore_name2 = Economy.ore_label(sim, p.ore_kind)
			return {"label": "开采" + ore_name2, "tone": "build", "note": "正在开采%s；随身最多带 %d 份，回村后会存入矿石库存。" % [ore_name2, Cfg.ORE_CARRY_CAP]}
		"goHome":
			return {"label": "回家", "tone": "sleep", "note": "天黑了，正往自己的房子走，准备进屋睡觉。"}
		"claimHouse":
			return {"label": "去看新家", "tone": "sleep", "note": "发现了一座空屋，正赶过去住下。"}
		"inside":
			return {"label": "睡觉中", "tone": "sleep", "note": "夜里回到自己的房子，精力正在恢复，饥饿上升得很慢。"}
		"sleepOutside":
			return {"label": "露宿野外", "tone": "warn", "note": "还没有房子，只能在野外将就一夜。天亮后再想办法。"}
		"popWork":
			var jd: Dictionary = Content.pop_job_def(p.profession)
			var jn: String = String(jd.get("name", "居民"))
			if p.work_phase == "blocked":
				return {"label": "停工待料", "tone": "warn", "note": "%s：%s" % [jn, p.work_blocked if p.work_blocked != "" else "暂时无法开工。"]}
			if p.work_phase == "warm":
				return {"label": "回家取暖", "tone": "sleep", "note": "体温偏低，先回家缓一缓。"}
			return {"label": "工作中（%s）" % jn, "tone": "build", "note": "按岗位日程工作；原料/工作地点由 P1 职业系统管理。"}
		"popEat":
			return {"label": "回家吃饭", "tone": "food", "note": "取用餐食或聚落动物食物充饥。"}
		_:
			return {"label": "发呆", "tone": "calm", "note": "安静地待着。"}


static func get_person_work_target(sim, p: Person) -> String:
	var site: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
	var kind: String = Economy._kind_name(sim, site.kind) if site != null else "房屋"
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
				return "前往%s矿点 (%d,%d)" % [Economy.ore_label(sim, p.ore_kind), p.ore_target.x, p.ore_target.y]
			return "前往矿点"
		"mineOre":
			if p.ore_target.x >= 0:
				return "开采%s (%d,%d)" % [Economy.ore_label(sim, p.ore_kind), p.ore_target.x, p.ore_target.y]
			return "开采矿石"
		"goHome":
			var hid = p.target_house_id if p.target_house_id != -1 else p.home_id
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
		"popWork":
			var jd2: Dictionary = Content.pop_job_def(p.profession)
			var jn2: String = String(jd2.get("name", "工作"))
			if p.work_phase == "blocked":
				return "%s（停工：%s）" % [jn2, p.work_blocked if p.work_blocked != "" else "待料"]
			return "%s（%s）" % [jn2, p.work_phase if p.work_phase != "" else "工作"]
		"popEat":
			return "在家进食（%s）" % ("餐食" if p.eat_source == "meal" else "聚落动物食物")
		_:
			return "无固定目标"


static func homeless_count(sim, settlement_id: int = -1) -> int:
	var sid: int = settlement_id if settlement_id >= 0 else int(sim.default_settlement_id)
	var n = 0
	for p in sim.persons:
		if p.settlement_id != sid:
			continue
		if p.home_id == -1 or not sim.house_by_id.has(p.home_id):
			n += 1
	return n


static func avg_hunger(sim, settlement_id: int = -1) -> float:
	var sid: int = settlement_id if settlement_id >= 0 else int(sim.default_settlement_id)
	if sim._settlement_members.get(sid, null) == null:
		return 0.0
	var sum = 0.0
	var n: int = 0
	for p in sim.persons:
		if p.settlement_id == sid:
			sum += p.hunger
			n += 1
	return sum / float(n) if n > 0 else 0.0


static func person_tile(sim, p: Person) -> Vector2i:
	return Vector2i(
		clampi(int(floor(p.px / Cfg.TILE)), 0, sim.cols - 1),
		clampi(int(floor(p.py / Cfg.TILE)), 0, sim.rows - 1)
	)


static func person_at_tile(sim, x: int, y: int, ignore_id: int = -1) -> Person:
	if sim.world_mode == "big":
		return Spatial.person_at_tile(sim, x, y, ignore_id)
	for p in sim.persons:
		if p.alive and p.id != ignore_id and person_tile(sim, p).x == x and person_tile(sim, p).y == y:
			return p
	return null


static func _make_house_record(sim, hx: int, hy: int, owner_id: int) -> House:
	var house = House.new()
	house.id = sim.next_house_id
	sim.next_house_id += 1
	house.hx = hx
	house.hy = hy
	house.owner_id = owner_id
	sim._tag_entity(house)
	sim.houses.append(house)
	sim.house_by_id[house.id] = house
	return house


static func next_name(sim) -> String:
	for i in range(Content.NAMES.size()):
		var candidate: String = Content.NAMES[(sim.name_cursor + i) % Content.NAMES.size()]
		var used = false
		for p in sim.persons:
			if p.name == candidate:
				used = true
				break
		if not used:
			sim.name_cursor = (sim.name_cursor + i + 1) % Content.NAMES.size()
			return candidate
	return "居民%d" % sim.next_person_id


static func _add_person(sim, opts: Dictionary) -> Person:
	var p: Person = Person.new()
	p.id = sim.next_person_id
	sim.next_person_id += 1
	p.name = opts["name"] if opts.has("name") else next_name(sim)
	p.alive = true
	p.race_id = String(opts.get("race_id", "human"))
	var sid: int = int(opts.get("settlement_id", -1))
	if sid >= 0 and sim.settlements.has(sid):
		p.settlement_id = sid
		p.faction_id = int(sim.settlements[sid].faction_id)
	else:
		p.settlement_id = int(sim.default_settlement_id)
		p.faction_id = int(sim.default_faction_id)
	var tx: int = int(opts["tx"])
	var ty: int = int(opts["ty"])
	p.px = float(tx) * Cfg.TILE + Cfg.TILE * 0.5
	p.py = float(ty) * Cfg.TILE + Cfg.TILE * 0.5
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
	sim.persons.append(p)
	sim.person_by_id[p.id] = p
	sim._register_person_affiliation(p)
	if sim.population_enabled:
		sim.population_on_person_added(p, opts)
	return p


static func reset_to_idle(sim, p: Person, delay: float = 0.05) -> void:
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


static func _delete_site(sim, site: Site, opts: Dictionary = {}) -> void:
	sim.sites.erase(site)
	sim.site_by_id.erase(site.id)
	var owner: Person = sim.person_by_id.get(site.owner_id)
	if owner != null and owner.site_id == site.id:
		owner.site_id = -1
		if bool(opts.get("reset_owner", true)) and owner.state in ["goBuild", "build", "seekWood", "chopWood", "waitWood"]:
			reset_to_idle(sim, owner, 0.05)
	World.rebuild_occupancy(sim)


static func _start_eating(sim, p: Person) -> void:
	if p.food_target.x < 0:
		reset_to_idle(sim, p, 0.03)
		return
	p.px = float(p.food_target.x) * Cfg.TILE + Cfg.TILE * 0.5
	p.py = float(p.food_target.y) * Cfg.TILE + Cfg.TILE * 0.5
	p.state = "eat"
	p.path.clear()
	p.target_house_id = -1
	p.bite_timer = Cfg.BITE_TIME
	p.walk_phase = 0.0


static func _try_start_seek_food(sim, p: Person) -> bool:
	var res = Paths._find_food_path_for(sim, p)
	if res.is_empty():
		return false

	p.target_house_id = -1
	p.food_target = Vector2i(int(res["x"]), int(res["y"]))
	var new_path = Paths._copy_path(sim, res["path"])
	if new_path.is_empty():
		_start_eating(sim, p)
		return true

	p.path = new_path
	p.state = "seekFood"
	if sim.sim_time - p.last_food_log > 6.0:
		p.last_food_log = sim.sim_time
		Events.log(sim, p.name + " 饿了，出发去找浆果。", "food")
	return true


static func _update_eating(sim, p: Person, dt: float) -> void:
	p.bite_timer -= dt
	if p.bite_timer > 0.0:
		return

	var target = p.food_target
	if target.x < 0:
		reset_to_idle(sim, p, 0.03)
		return

	var tile: Tile = sim.world[target.y][target.x]
	if tile.berries > 0:
		tile.berries -= 1
		sim.total_berries = maxi(0, sim.total_berries - 1)
		p.hunger = maxf(0.0, p.hunger - Cfg.BITE_RELIEF)
		Events.log(sim, p.name + " 吃到了浆果，饥饿缓解了。", "food")
		if p.hunger > Cfg.HUNGER_FULL and tile.berries > 0:
			p.bite_timer = Cfg.BITE_TIME
			return

	p.food_target = Vector2i(-1, -1)
	reset_to_idle(sim, p, 0.02)
	_decide(sim, p)


static func _try_claim_empty_house(sim, p: Person) -> bool:
	if p.home_id != -1 and sim.house_by_id.has(p.home_id):
		return false
	var start = person_tile(sim, p)
	var empties: Array[House] = []
	for h in sim.houses:
		if h.owner_id == -1:
			if sim.population_enabled and int(h.settlement_id) != int(p.settlement_id):
				continue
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
		var px = house.hx + 1
		var py = house.hy + 3
		if not World.can_walk(sim, px, py):
			continue
		var res = Paths._bfs(sim, start.x, start.y, 0, px, py)
		if res.is_empty():
			continue
		if p.site_id != -1:
			var old_site: Site = sim.site_by_id.get(p.site_id)
			if old_site != null:
				_delete_site(sim, old_site, {"reset_owner": false})
			p.site_id = -1
		p.state = "claimHouse"
		p.target_house_id = house.id
		p.path = Paths._copy_path(sim, res["path"])
		p.food_target = Vector2i(-1, -1)
		return true
	return false


static func _is_site_spot_free(sim, hx: int, hy: int) -> bool:
	if hx < 0 or hy < 0 or hx + 2 >= sim.cols or hy + 3 >= sim.rows:
		return false
	var wx = hx + 1
	var wy = hy + 3
	if not World.can_walk(sim, wx, wy):
		return false
	if sim.is_porch_or_work(wx, wy):
		return false
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			var idx = yy * sim.cols + xx
			if sim.house_map[idx] != 0 or sim.structure_map[idx] != 0 or sim.site_map[idx] != 0:
				return false
			var t: Tile = sim.world[yy][xx]
			if t.terrain != "grass" or t.bush:
				return false
			if sim.is_porch_or_work(xx, yy):
				return false
			if person_at_tile(sim, xx, yy) != null:
				return false
	return true


static func _start_build_state(sim, p: Person, site: Site) -> void:
	p.state = "build"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0


static func _try_start_new_site(sim, p: Person, kind: String = "house") -> bool:
	if p.site_id != -1:
		return false
	var start = person_tile(sim, p)
	var candidates: Array[Dictionary] = []

	# 大世界：社区工程只在个体当前区域内选址（避免 500 人时每次全图 144×60
	# 扫描 + 80 次 BFS 的峰值）；legacy v1 仍全图选址，行为不变。
	var hy_min: int = 0
	var hy_max: int = sim.rows - 4
	var hx_min: int = 0
	var hx_max: int = sim.cols - 3
	if sim.world_mode == "big":
		var ridx: int = sim.person_region(p)
		if ridx >= 0:
			if sim.population_enabled:
				var owner_fid: int = sim.region_owner(ridx)
				if owner_fid != 0 and owner_fid != int(p.faction_id):
					return false
			var rect: Dictionary = sim.get_region(ridx)
			if not rect.is_empty():
				hx_min = int(rect["x0"])
				hx_max = int(rect["x1"]) - 2
				hy_min = int(rect["y0"])
				hy_max = int(rect["y1"]) - 3
	for hy in range(hy_min, hy_max + 1):
		for hx in range(hx_min, hx_max + 1):
			if not _is_site_spot_free(sim, hx, hy):
				continue
			var wx = hx + 1
			var wy = hy + 3
			var dist = absi(wx - start.x) + absi(wy - start.y)
			candidates.append({
				"hx": hx, "hy": hy, "wx": wx, "wy": wy,
				"dist": dist, "tie": Hashing.hash01(hx, hy, 77)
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

	var limit = mini(candidates.size(), Cfg.SITE_SEARCH_LIMIT)
	for i in range(limit):
		var c: Dictionary = candidates[i]
		var wx: int = int(c["wx"])
		var wy: int = int(c["wy"])
		var test = Paths._bfs(sim, start.x, start.y, 0, wx, wy)
		if test.is_empty():
			continue

		var site = Site.new()
		site.id = sim.next_site_id
		sim.next_site_id += 1
		site.hx = int(c["hx"])
		site.hy = int(c["hy"])
		site.owner_id = p.id
		site.progress = 0.0
		site.kind = kind
		site.is_blueprint = false
		site.wood_required = Economy._site_wood_cost(sim, kind)
		site.wood_paid = false
		site.wood_announced = false
		site.no_wood_logged = false
		sim._tag_entity(site, p.settlement_id)
		sim.sites.append(site)
		sim.site_by_id[site.id] = site
		World.rebuild_occupancy(sim)

		# 预占地块后重新寻路，保证路线不会穿过未来的房屋。
		var res = Paths._bfs(sim, start.x, start.y, 0, wx, wy)
		if res.is_empty():
			sim.sites.erase(site)
			sim.site_by_id.erase(site.id)
			World.rebuild_occupancy(sim)
			continue

		p.site_id = site.id
		p.target_house_id = -1
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.chop_timer = 0.0
		p.state = "goBuild"
		p.path = Paths._copy_path(sim, res["path"])
		return true
	return false


static func _storehouse_needed(sim, settlement_id: int = -1) -> bool:
	var sid: int = settlement_id if (sim.population_enabled and settlement_id >= 0) else -1
	if Economy._active_storehouse_sites(sim, sid) > 0:
		return false
	return Economy.total_wood(sim, sid) >= Economy.wood_reserve_target(sim, sid) and Economy.total_wood(sim, sid) > Economy.wood_capacity(sim, sid)


static func _try_start_storehouse(sim, p: Person) -> bool:
	if p.site_id != -1 or not _storehouse_needed(sim, int(p.settlement_id) if sim.population_enabled else -1):
		return false
	if not _try_start_new_site(sim, p, "storehouse"):
		return false
	Events.log(sim, p.name + " 的木材放不下了，决定建造一座仓库。", "build")
	return true


static func _find_ore_job(sim, p: Person, mines: Array, kind: String) -> Dictionary:
	var start = person_tile(sim, p)
	var candidates: Array[Dictionary] = []
	var seen: Dictionary = {}
	for mine in mines:
		for ty in range(maxi(0, mine.hy + 1 - Cfg.MINE_RANGE), mini(sim.rows - 1, mine.hy + 1 + Cfg.MINE_RANGE) + 1):
			for tx in range(maxi(0, mine.hx + 1 - Cfg.MINE_RANGE), mini(sim.cols - 1, mine.hx + 1 + Cfg.MINE_RANGE) + 1):
				if not Economy._in_mine_range(sim, mine, tx, ty):
					continue
				var key = ty * sim.cols + tx
				if seen.has(key):
					continue
				var t: Tile = sim.world[ty][tx]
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
	var limit = mini(candidates.size(), 32)
	for i in range(limit):
		var c: Dictionary = candidates[i]
		var tx2: int = int(c["x"])
		var ty2: int = int(c["y"])
		var t2: Tile = sim.world[ty2][tx2]
		if t2.terrain != "mountain" or t2.ore <= 0 or t2.ore_kind != kind:
			continue
		var res = Paths._bfs(sim, start.x, start.y, 0, tx2, ty2)
		if res.is_empty():
			continue
		return {"x": tx2, "y": ty2, "mine_id": int(c["mine_id"]), "path": res["path"]}
	return {}


static func _try_start_mining(sim, p: Person) -> bool:
	if p.site_id != -1:
		return false
	var mines: Array = []
	for st in sim.structures:
		if st.kind == "mine":
			if sim.population_enabled and int(st.settlement_id) != int(p.settlement_id):
				continue
			mines.append(st)
	if mines.is_empty():
		return false
	var want: Array[String] = []
	if _ore_stock_for(sim, p, "stone") + p.held_stone < Cfg.ORE_STONE_TARGET:
		want.append("stone")
	if _ore_stock_for(sim, p, "iron") + p.held_iron < Cfg.ORE_IRON_TARGET:
		want.append("iron")
	if want.is_empty():
		return false
	for kind in want:
		var job = _find_ore_job(sim, p, mines, kind)
		if job.is_empty():
			continue
		p.ore_kind = kind
		p.ore_target = Vector2i(int(job["x"]), int(job["y"]))
		p.mine_id = int(job["mine_id"])
		p.state = "seekOre"
		p.path = Paths._copy_path(sim, job["path"])
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.chop_timer = 0.0
		p.mine_timer = 0.0
		p.think_timer = 0.0
		if sim.sim_time - p.last_ore_log > 8.0:
			p.last_ore_log = sim.sim_time
			Events.log(sim, p.name + " 去矿场开采" + Economy.ore_label(sim, kind) + "。", "build")
		return true
	return false


static func _start_mine_ore(sim, p: Person) -> void:
	p.state = "mineOre"
	p.path.clear()
	p.mine_timer = Cfg.ORE_MINE_TIME
	p.think_timer = 0.0


static func _resume_site(sim, p: Person) -> bool:
	if p.site_id == -1:
		return false
	var site: Site = sim.site_by_id.get(p.site_id)
	if site == null or site.owner_id != p.id:
		p.site_id = -1
		return false
	var start = person_tile(sim, p)
	var wx = site.hx + 1
	var wy = site.hy + 3
	if not World.can_walk(sim, wx, wy):
		_delete_site(sim, site)
		return false
	var res = Paths._bfs(sim, start.x, start.y, 0, wx, wy)
	if res.is_empty():
		_delete_site(sim, site)
		return false
	p.state = "goBuild"
	p.path = Paths._copy_path(sim, res["path"])
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0
	return true


static func _send_to_site(sim, p: Person, site: Site) -> bool:
	if site == null or site.owner_id != p.id:
		return false
	var start = person_tile(sim, p)
	var wx = site.hx + 1
	var wy = site.hy + 3
	if not World.can_walk(sim, wx, wy):
		return false
	var res = Paths._bfs(sim, start.x, start.y, 0, wx, wy)
	if res.is_empty():
		return false
	p.state = "goBuild"
	p.path = Paths._copy_path(sim, res["path"])
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0
	return true


static func _try_claim_blueprint(sim, p: Person, allowed_kinds: Array = []) -> bool:
	if p.site_id != -1:
		return false
	var start = person_tile(sim, p)
	var open_sites: Array[Site] = []
	for s in sim.sites:
		if s.owner_id == -1 and (allowed_kinds.is_empty() or allowed_kinds.has(s.kind)):
			if sim.population_enabled and int(s.settlement_id) != int(p.settlement_id):
				continue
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
		var wx = site.hx + 1
		var wy = site.hy + 3
		if not World.can_walk(sim, wx, wy):
			continue
		var res = Paths._bfs(sim, start.x, start.y, 0, wx, wy)
		if res.is_empty():
			continue
		site.owner_id = p.id
		p.site_id = site.id
		p.state = "goBuild"
		p.path = Paths._copy_path(sim, res["path"])
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.chop_timer = 0.0
		Events.log(sim, p.name + " 接下了%s蓝图。" % Economy._kind_name(sim, site.kind), "build")
		return true
	return false


static func _arrive_at_site(sim, p: Person, site: Site) -> void:
	if site == null or site.owner_id != p.id or p.site_id != site.id:
		p.site_id = -1
		reset_to_idle(sim, p, 0.03)
		return
	var t = person_tile(sim, p)
	if t.x != site.hx + 1 or t.y != site.hy + 3:
		reset_to_idle(sim, p, 0.03)
		return
	if site.wood_paid:
		_start_build_state(sim, p, site)
		return
	if p.held_wood + _site_wood_stock(sim, p) >= site.wood_required:
		var need = site.wood_required
		var from_held = mini(p.held_wood, need)
		p.held_wood -= from_held
		need -= from_held
		_deduct_site_wood(sim, p, need)
		site.wood_paid = true
		site.progress = 0.0
		var build_label = Economy._kind_name(sim, site.kind)
		Events.log(sim, "木材备齐，" + p.name + " 开始施工（" + build_label + "）。", "build")
		_start_build_state(sim, p, site)
	else:
		_begin_gather_wood(sim, p, site)


static func _begin_gather_wood(sim, p: Person, site: Site) -> void:
	if site == null or site.owner_id != p.id or p.site_id != site.id:
		reset_to_idle(sim, p, 0.03)
		return
	if p.held_wood + _site_wood_stock(sim, p) >= site.wood_required:
		if not _send_to_site(sim, p, site):
			_delete_site(sim, site)
		return
	if not site.wood_announced:
		site.wood_announced = true
		Events.log(sim, p.name + " 去森林收集木材。", "build")
	_seek_next_wood(sim, p, site)


static func _seek_next_wood(sim, p: Person, site: Site) -> void:
	var res = Paths._find_wood_path_for(sim, p)
	if res.is_empty():
		p.state = "waitWood"
		p.path.clear()
		p.wood_target = Vector2i(-1, -1)
		p.idle_timer = 1.5
		if not site.no_wood_logged:
			site.no_wood_logged = true
			Events.log(sim, "附近没有可砍伐的树木，" + p.name + " 只能先等着。", "danger")
		return
	var tx = int(res["x"])
	var ty = int(res["y"])
	p.wood_target = Vector2i(tx, ty)
	var new_path = Paths._copy_path(sim, res["path"])
	if new_path.is_empty():
		p.state = "chopWood"
		p.path.clear()
		p.chop_timer = Economy.chop_time(sim)
	else:
		p.state = "seekWood"
		p.path = new_path


static func _continue_gather_wood(sim, p: Person, site: Site) -> void:
	if site == null or site.owner_id != p.id or p.site_id != site.id:
		reset_to_idle(sim, p, 0.03)
		return
	if p.held_wood + _site_wood_stock(sim, p) >= site.wood_required:
		if not _send_to_site(sim, p, site):
			_delete_site(sim, site)
		return
	_seek_next_wood(sim, p, site)


static func _start_go_home(sim, p: Person, house: House) -> bool:
	if house == null or not _can_use_house(sim, p, house):
		return false
	var start = person_tile(sim, p)
	var px = house.hx + 1
	var py = house.hy + 3
	if not World.can_walk(sim, px, py):
		return false
	var res = Paths._bfs(sim, start.x, start.y, 0, px, py)
	if res.is_empty():
		return false
	p.state = "goHome"
	p.target_house_id = house.id
	p.path = Paths._copy_path(sim, res["path"])
	p.food_target = Vector2i(-1, -1)
	return true


static func _enter_home(sim, p: Person, house: House, quiet: bool = false) -> void:
	if house == null or not _can_use_house(sim, p, house):
		reset_to_idle(sim, p, 0.05)
		return
	var px = clampi(house.hx + 1, 0, sim.cols - 1)
	var py = clampi(house.hy + 3, 0, sim.rows - 1)
	p.px = float(px) * Cfg.TILE + Cfg.TILE * 0.5
	p.py = float(py) * Cfg.TILE + Cfg.TILE * 0.5
	p.inside = true
	p.state = "inside"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.think_timer = 0.45
	p.idle_timer = 0.0
	p.walk_phase = 0.0
	if not quiet:
		Events.log(sim, p.name + " 回屋睡觉了。", "sleep")


static func _wake_up(sim, p: Person) -> void:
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
	Events.log(sim, p.name + " 睡醒了，走出家门。", "sleep")


static func _start_wander(sim, p: Person) -> void:
	var start = person_tile(sim, p)
	var home = sim._get_owned_house(p)
	var center = Vector2i(home.hx + 1, home.hy + 3) if home != null else start

	for attempt in range(8):
		var radius = 2 + int(floor(sim.rng.randf() * 6.0))
		var angle = sim.rng.randf() * TAU
		var tx = clampi(int(round(float(center.x) + cos(angle) * float(radius))), 0, sim.cols - 1)
		var ty = clampi(int(round(float(center.y) + sin(angle) * float(radius) * 0.8)), 0, sim.rows - 1)
		if tx == start.x and ty == start.y:
			continue
		if not World.can_walk(sim, tx, ty):
			continue
		if sim.world[ty][tx].terrain == "mountain":
			continue
		var res = Paths._bfs(sim, start.x, start.y, 0, tx, ty)
		if res.is_empty():
			continue
		var new_path = Paths._copy_path(sim, res["path"])
		p.state = "wander" if not new_path.is_empty() else "idle"
		p.path = new_path
		p.food_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.idle_timer = 1.0 + sim.rng.randf() * 2.0
		return

	p.state = "idle"
	p.path.clear()
	p.idle_timer = 0.7 + sim.rng.randf() * 0.8


static func _try_start_reserve_gather(sim, p: Person) -> bool:
	if p.site_id != -1:
		return false
	if p.held_wood >= Economy.personal_cap(sim) or Economy.total_wood(sim) >= Economy.wood_reserve_target(sim):
		return false
	var res = Paths._find_wood_path_for(sim, p)
	if res.is_empty():
		return false
	if sim.sim_time - p.last_reserve_log > 10.0:
		p.last_reserve_log = sim.sim_time
		Events.log(sim, p.name + " 去森林收集储备木材。", "build")
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	_reserve_gather_step(sim, p)
	return p.state == "seekReserveWood" or p.state == "chopReserveWood" or p.state == "waitReserveWood"


static func _reserve_gather_step(sim, p: Person) -> void:
	if p.held_wood >= Economy.personal_cap(sim) or Economy.total_wood(sim) >= Economy.wood_reserve_target(sim):
		reset_to_idle(sim, p, 0.03)
		_decide(sim, p)
		return
	var res = Paths._find_wood_path_for(sim, p)
	if res.is_empty():
		p.state = "waitReserveWood"
		p.path.clear()
		p.wood_target = Vector2i(-1, -1)
		p.idle_timer = 1.5
		return
	p.wood_target = Vector2i(int(res["x"]), int(res["y"]))
	var new_path = Paths._copy_path(sim, res["path"])
	if new_path.is_empty():
		p.state = "chopReserveWood"
		p.path.clear()
		p.chop_timer = Economy.chop_time(sim)
	else:
		p.state = "seekReserveWood"
		p.path = new_path


static func _decide(sim, p: Person) -> void:
	if not p.alive or p.inside:
		return
	p.idle_timer = 0.0
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.target_house_id = -1
	if p.held_wood > 0:
		sim._deposit_held_wood(p)
	if p.held_stone > 0 or p.held_iron > 0:
		_deposit_held_ore(sim, p)
	var night = TimeModule.is_night(sim.tod)

	# P1-Pop：有餐食/聚落动物食物时优先回家进食；否则回退 v1 浆果直食。
	if sim.population_enabled and p.hunger >= Cfg.HUNGER_SEEK:
		if sim.population_try_start_meal(p):
			return

	# 1. 饥饿优先
	if p.hunger >= Cfg.HUNGER_SEEK:
		if _try_start_seek_food(sim, p):
			return

	var home = sim._get_owned_house(p)

	# 2. 夜晚：有房回家；没有家就继续工地/认领空屋和蓝图/自己盖房
	if night:
		if home != null:
			# 未完成的工地/蓝图留在原地，天亮后再继续。
			if _start_go_home(sim, p, home):
				return
			p.state = "sleepOutside"
			p.idle_timer = 1.2
			return
		if p.site_id != -1:
			if _resume_site(sim, p):
				return
		if _try_claim_empty_house(sim, p):
			return
		if _try_claim_blueprint(sim, p, ["house"]):
			return
		if _try_start_new_site(sim, p):
			return
		if _try_claim_blueprint(sim, p, ["storehouse", "tower", "mine"]):
			return
		p.state = "sleepOutside"
		p.path.clear()
		p.idle_timer = 1.2
		return

	# 3. 白天：手上有工地就先回去干完
	if p.site_id != -1:
		if _resume_site(sim, p):
			return

	if home == null:
		# 无家可归：空屋 → 房屋蓝图 → 自己选址盖房 → 社区蓝图
		if p.site_id == -1:
			if _try_claim_empty_house(sim, p):
				return
			if _try_claim_blueprint(sim, p, ["house"]):
				return
			if _try_start_new_site(sim, p):
				return
			if _try_claim_blueprint(sim, p, ["storehouse", "tower", "mine"]):
				return
	else:
		# 有房的居民白天可以接下任意蓝图：为村庄添置空屋、仓库或知识塔。
		if p.site_id == -1:
			if _try_claim_blueprint(sim, p):
				return

	# P1-Pop：儿童不参加工作；成人/老人按岗位与需求开工（含寒冷时先回家取暖）。
	if sim.population_enabled:
		if p.life_stage == "child":
			_start_wander(sim, p)
			return
		if sim.population_try_start_work(p):
			return

	# 4. 白天没有其他工作时：木材多得放不下 → 建仓库；否则去砍储备木材。
	if p.site_id == -1:
		if _try_start_storehouse(sim, p):
			return
		if _try_start_mining(sim, p):
			return
		if _try_start_reserve_gather(sim, p):
			return
		if p.hunger >= Cfg.HUNGER_SEEK:
			p.state = "hungry"
			p.path.clear()
			p.idle_timer = 1.2
		else:
			_start_wander(sim, p)


static func _complete_site(sim, site: Site, p: Person) -> void:
	var had_home: bool = sim._get_owned_house(p) != null
	sim.sites.erase(site)
	sim.site_by_id.erase(site.id)
	p.site_id = -1

	var cleared_wood: float = 0.0
	var cleared_berries: float = 0.0
	for yy in range(site.hy, site.hy + 3):
		for xx in range(site.hx, site.hx + 3):
			var t: Tile = sim.world[yy][xx]
			if t.berries > 0:
				sim.total_berries -= t.berries
				cleared_berries += float(t.berries)
			if t.wood_left > 0:
				cleared_wood += float(t.wood_left)
			t.terrain = "grass"
			t.berries = 0
			t.berry_cap = 0
			t.bush = false
			t.regrow = 0.0
			t.wood_left = 0
			t.wood_cap = 0
			t.wood_regrow = 0.0
	# E-R2-2：居民自建工地完工清地的损失按 disturbance 归因（蓝图落位已清的格此时为 0，不双计）。
	if sim.world_mode == "big" and (cleared_wood > 0.0 or cleared_berries > 0.0):
		var ridx: int = sim.region_at_tile(site.hx + 1, site.hy + 1)
		if ridx >= 0:
			sim.ecology_note_building_clearing(ridx, cleared_wood, cleared_berries)

	if site.kind == "storehouse" or site.kind == "tower" or site.kind == "mine":
		var structure = Structure.new()
		structure.id = sim.next_structure_id
		sim.next_structure_id += 1
		structure.hx = site.hx
		structure.hy = site.hy
		structure.kind = site.kind
		sim._tag_entity(structure, site.settlement_id)
		sim.structures.append(structure)
		sim.structure_by_id[structure.id] = structure
		p.state = "idle"
		p.path.clear()
		p.food_target = Vector2i(-1, -1)
		p.wood_target = Vector2i(-1, -1)
		p.target_house_id = -1
		p.chop_timer = 0.0
		p.idle_timer = 0.02
		World.rebuild_occupancy(sim)
		if site.kind == "storehouse":
			var new_cap = Economy.wood_capacity(sim, int(site.settlement_id) if sim.population_enabled else -1)
			Events.log(sim, p.name + " 建好了一座仓库，木材存储上限提升至 %d。" % new_cap, "build")
			sim.pending_toasts.append({"text": "仓库建成！木材存储上限提升至 %d。" % new_cap, "tone": "good"})
		elif site.kind == "tower":
			var rate = Technology.knowledge_rate(sim)
			Events.log(sim, p.name + " 建好了一座知识塔，知识产出提升至 %.2f/秒。" % rate, "build")
			sim.pending_toasts.append({"text": "知识塔建成！知识产出提升至 %.2f/秒。" % rate, "tone": "good"})
		else:
			Events.log(sim, p.name + " 建好了一座矿场，居民可以去开采石料与铁矿了。", "build")
			sim.pending_toasts.append({"text": "矿场建成！居民会去开采石料与铁矿。", "tone": "good"})
		_decide(sim, p)
		return

	var house = House.new()
	house.id = sim.next_house_id
	sim.next_house_id += 1
	house.hx = site.hx
	house.hy = site.hy
	# 无家可归的建造者会住进自己的新家；已经有房的建造者只是为村庄添一座空屋。
	house.owner_id = -1 if had_home else p.id
	sim._tag_entity(house, site.settlement_id)
	sim.houses.append(house)
	sim.house_by_id[house.id] = house

	if not had_home:
		p.home_id = house.id
	if sim.population_enabled:
		sim.population_on_house_built(p, house, had_home)
	p.state = "idle"
	p.path.clear()
	p.food_target = Vector2i(-1, -1)
	p.wood_target = Vector2i(-1, -1)
	p.target_house_id = -1
	p.chop_timer = 0.0
	p.idle_timer = 0.02
	World.rebuild_occupancy(sim)
	if had_home:
		Events.log(sim, p.name + " 建好了一座新房，等待新居民入住。", "build")
	else:
		Events.log(sim, p.name + " 建好了新家！", "build")
	_decide(sim, p)


static func _update_person(sim, p: Person, dt: float) -> void:
	if not p.alive:
		return
	var night_now = TimeModule.is_night(sim.tod)

	# --- 室内睡眠 -------------------------------------------------
	if p.inside:
		if not night_now:
			# P1-Pop：夜里长途回家者可能天亮才到；若精力仍低，允许白天补觉到阈值再醒。
			var pop_rest_th: float = float(Content.POPULATION.get("needs", {}).get("rest_energy_threshold", 60.0))
			if not (sim.population_enabled and p.energy < pop_rest_th):
				_wake_up(sim, p)
				return
		p.energy = minf(100.0, p.energy + Cfg.ENERGY_SLEEP_RATE * dt)
		var sleep_hunger_mult: float = sim.population_hunger_rate_mult(p) if sim.population_enabled else 1.0
		p.hunger = minf(100.0, p.hunger + Cfg.HUNGER_SLEEP_RATE * dt * sleep_hunger_mult)
		p.think_timer -= dt
		if p.think_timer <= 0.0:
			p.think_timer = 0.7
			if sim.population_enabled and p.hunger >= Cfg.HUNGER_WAKE and sim.population_try_start_meal(p):
				return
			if p.hunger >= Cfg.HUNGER_WAKE and sim.total_berries > 0:
				var res = Paths._find_food_path_for(sim, p)
				if not res.is_empty():
					p.inside = false
					p.food_target = Vector2i(int(res["x"]), int(res["y"]))
					p.target_house_id = -1
					var new_path = Paths._copy_path(sim, res["path"])
					if new_path.is_empty():
						_start_eating(sim, p)
					else:
						p.state = "seekFood"
						p.path = new_path
					Events.log(sim, p.name + " 饿醒了，摸黑起来找吃的。", "food")
					return
				p.think_timer = 1.4
		return

	# --- 清醒时的饥饿与精力 --------------------------------------
	var sleeping_outside = p.state == "sleepOutside"
	var hunger_rate = Cfg.HUNGER_OUTSIDE_SLEEP_RATE if sleeping_outside else Cfg.HUNGER_RATE
	if sim.population_enabled:
		hunger_rate *= sim.population_hunger_rate_mult(p)
	p.hunger = minf(100.0, p.hunger + hunger_rate * dt)

	if sleeping_outside:
		p.energy = minf(100.0, p.energy + Cfg.ENERGY_OUTSIDE_SLEEP_RATE * dt)
		p.starve_timer = 0.0
	else:
		var energy_cost: float = Cfg.ENERGY_RATE
		if sim.population_enabled:
			energy_cost *= sim.population_energy_rate_mult(p)
		p.energy = maxf(0.0, p.energy - energy_cost * dt)
		if p.hunger >= 100.0:
			p.starve_timer += dt
			if not p.warned100:
				p.warned100 = true
				p.warned85 = true
				Events.log(sim, p.name + " 饿得眼前发黑，快撑不住了！", "danger")
			if p.starve_timer >= Cfg.STARVE_LIMIT and not sim.population_enabled:
				_kill_person(sim, p, "starve")
				return
		else:
			p.starve_timer = 0.0
			if p.hunger < 82.0:
				p.warned85 = false
			if p.hunger < 72.0:
				p.warned100 = false
			if p.hunger >= 85.0 and not p.warned85:
				p.warned85 = true
				Events.log(sim, p.name + " 饿得发慌，得赶紧找吃的。", "danger")

	# --- 黄昏 / 黎明造成的状态修正 --------------------------------
	if night_now:
		if p.state in ["seekReserveWood", "chopReserveWood", "waitReserveWood", "seekOre", "mineOre"]:
			# 储备采集与采矿只在白天进行；晚上收工（随身物资保留到第二天）。
			reset_to_idle(sim, p, 0.01)
		elif p.state in ["wander", "goBuild", "build", "seekWood", "chopWood", "waitWood", "popWork"]:
			var home = sim._get_owned_house(p)
			if home != null:
				# 有房的居民晚上收工回家；未完成的工地/蓝图保留，第二天继续。
				reset_to_idle(sim, p, 0.01)
	if not night_now:
		if p.state == "goHome" and not sim.population_enabled:
			reset_to_idle(sim, p, 0.02)
		elif p.state == "sleepOutside":
			reset_to_idle(sim, p, 0.02)

	# --- 饥饿打断闲逛 / 建造 / 回家 -------------------------------
	p.food_cooldown = maxf(0.0, p.food_cooldown - dt)
	if p.hunger >= Cfg.HUNGER_SEEK and p.food_cooldown <= 0.0 and p.state != "seekFood" and p.state != "eat" and p.state != "hungry" and p.state != "sleepOutside" and p.state != "popEat":
		# P1-Pop：有餐食/聚落动物食物时先去取用；不足再回退 v1 浆果直食。
		if sim.population_enabled and sim.population_try_start_meal(p):
			return
		if sim.total_berries > 0:
			p.food_cooldown = 0.55
			if _try_start_seek_food(sim, p):
				return

	# --- 状态机 ---------------------------------------------------
	match p.state:
		"idle", "hungry":
			p.idle_timer -= dt
			if p.idle_timer <= 0.0:
				_decide(sim, p)

		"sleepOutside":
			p.idle_timer -= dt
			if p.idle_timer <= 0.0:
				_decide(sim, p)

		"wander":
			var r = Paths.advance_path(sim, p, dt)
			if r == "blocked":
				reset_to_idle(sim, p, 0.04)
			elif r == "arrived":
				p.state = "idle"
				p.idle_timer = 1.0 + sim.rng.randf() * 2.0

		"seekFood":
			if p.food_target.x < 0:
				reset_to_idle(sim, p, 0.03)
			else:
				var ft: Tile = sim.world[p.food_target.y][p.food_target.x]
				if ft == null or ft.berries <= 0:
					reset_to_idle(sim, p, 0.03)
				else:
					var r2 = Paths.advance_path(sim, p, dt)
					if r2 == "blocked":
						reset_to_idle(sim, p, 0.04)
					elif r2 == "arrived":
						if ft.berries > 0:
							_start_eating(sim, p)
						else:
							reset_to_idle(sim, p, 0.03)

		"eat":
			_update_eating(sim, p, dt)

		"goBuild":
			var site: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site == null or site.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				var r3 = Paths.advance_path(sim, p, dt)
				if r3 == "blocked":
					reset_to_idle(sim, p, 0.04)
				elif r3 == "arrived":
					var t = person_tile(sim, p)
					if t.x == site.hx + 1 and t.y == site.hy + 3:
						_arrive_at_site(sim, p, site)
					else:
						reset_to_idle(sim, p, 0.03)

		"seekWood":
			var site_w: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site_w == null or site_w.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				var rw = Paths.advance_path(sim, p, dt)
				if rw == "blocked":
					reset_to_idle(sim, p, 0.04)
				elif rw == "arrived":
					_begin_gather_wood(sim, p, site_w)

		"chopWood":
			var site_c: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site_c == null or site_c.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				p.chop_timer -= dt
				if p.chop_timer <= 0.0:
					var pt = person_tile(sim, p)
					var tree: Tile = sim.world[pt.y][pt.x]
					if tree.terrain == "forest" and tree.wood_left > 0:
						tree.wood_left -= 1
						p.held_wood = mini(Economy.personal_cap(sim), p.held_wood + 1)
						_continue_gather_wood(sim, p, site_c)
					else:
						# 目标树被神之手移走，或被别的人砍完了：重新找一棵。
						_begin_gather_wood(sim, p, site_c)

		"waitWood":
			var site_wait: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site_wait == null or site_wait.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				p.idle_timer -= dt
				if p.idle_timer <= 0.0:
					_begin_gather_wood(sim, p, site_wait)

		"seekReserveWood":
			var rr = Paths.advance_path(sim, p, dt)
			if rr == "blocked":
				reset_to_idle(sim, p, 0.04)
			elif rr == "arrived":
				_reserve_gather_step(sim, p)

		"chopReserveWood":
			p.chop_timer -= dt
			if p.chop_timer <= 0.0:
				var rpt = person_tile(sim, p)
				var rtree: Tile = sim.world[rpt.y][rpt.x]
				if rtree.terrain == "forest" and rtree.wood_left > 0:
					rtree.wood_left -= 1
					p.held_wood = mini(Economy.personal_cap(sim), p.held_wood + 1)
				_reserve_gather_step(sim, p)

		"waitReserveWood":
			p.idle_timer -= dt
			if p.idle_timer <= 0.0:
				_reserve_gather_step(sim, p)

		"seekOre":
			var ore_mine: Structure = sim.structure_by_id.get(p.mine_id) if p.mine_id != -1 else null
			var ore_ok = false
			if ore_mine != null and ore_mine.kind == "mine" and World._in_bounds(sim, p.ore_target.x, p.ore_target.y):
				var ot: Tile = sim.world[p.ore_target.y][p.ore_target.x]
				ore_ok = ot.terrain == "mountain" and ot.ore > 0 and ot.ore_kind == p.ore_kind
			if not ore_ok:
				reset_to_idle(sim, p, 0.05)
			elif _ore_stock_for(sim, p, p.ore_kind) + Economy._ore_held(sim, p, p.ore_kind) >= Economy.ore_target_for(sim, p.ore_kind):
				reset_to_idle(sim, p, 0.03)
			else:
				var ro = Paths.advance_path(sim, p, dt)
				if ro == "blocked":
					reset_to_idle(sim, p, 0.04)
				elif ro == "arrived":
					var pot = person_tile(sim, p)
					if pot.x == p.ore_target.x and pot.y == p.ore_target.y:
						_start_mine_ore(sim, p)
					else:
						reset_to_idle(sim, p, 0.04)

		"mineOre":
			var mine_work: Structure = sim.structure_by_id.get(p.mine_id) if p.mine_id != -1 else null
			var ore_good = false
			if mine_work != null and mine_work.kind == "mine" and World._in_bounds(sim, p.ore_target.x, p.ore_target.y):
				var ot2: Tile = sim.world[p.ore_target.y][p.ore_target.x]
				ore_good = ot2.terrain == "mountain" and ot2.ore > 0 and ot2.ore_kind == p.ore_kind
			if not ore_good:
				reset_to_idle(sim, p, 0.04)
			elif _ore_stock_for(sim, p, p.ore_kind) + Economy._ore_held(sim, p, p.ore_kind) >= Economy.ore_target_for(sim, p.ore_kind):
				reset_to_idle(sim, p, 0.02)
			else:
				p.mine_timer -= dt
				if p.mine_timer <= 0.0:
					var target_t: Tile = sim.world[p.ore_target.y][p.ore_target.x]
					var target_kind = p.ore_kind
					var cap = Cfg.ORE_CARRY_CAP
					var target_n = Economy.ore_target_for(sim, target_kind)
					if target_t.ore > 0 and _ore_stock_for(sim, p, target_kind) + Economy._ore_held(sim, p, target_kind) < target_n:
						target_t.ore -= 1
						if target_kind == "iron":
							p.held_iron = mini(cap, p.held_iron + 1)
						else:
							p.held_stone = mini(cap, p.held_stone + 1)
					var carried = Economy._ore_held(sim, p, target_kind)
					if target_t.ore <= 0 or carried >= cap or _ore_stock_for(sim, p, target_kind) + carried >= target_n:
						reset_to_idle(sim, p, 0.04)
					else:
						p.mine_timer = Cfg.ORE_MINE_TIME

		"build":
			var site2: Site = sim.site_by_id.get(p.site_id) if p.site_id != -1 else null
			if site2 == null or site2.owner_id != p.id:
				p.site_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				var t2 = person_tile(sim, p)
				if t2.x != site2.hx + 1 or t2.y != site2.hy + 3:
					reset_to_idle(sim, p, 0.03)
				else:
					site2.progress = minf(1.0, site2.progress + dt / Economy.build_time(sim))
					if site2.progress >= 1.0:
						_complete_site(sim, site2, p)

		"goHome":
			var house: House = sim.house_by_id.get(p.target_house_id) if p.target_house_id != -1 else null
			if house == null or not _can_use_house(sim, p, house):
				p.target_house_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				var r4 = Paths.advance_path(sim, p, dt)
				if r4 == "blocked":
					reset_to_idle(sim, p, 0.04)
				elif r4 == "arrived":
					var t3 = person_tile(sim, p)
					if t3.x == house.hx + 1 and t3.y == house.hy + 3:
						var pop_rest_th2: float = float(Content.POPULATION.get("needs", {}).get("rest_energy_threshold", 60.0))
						if TimeModule.is_night(sim.tod) or (sim.population_enabled and p.energy < pop_rest_th2):
							_enter_home(sim, p, house)
						else:
							reset_to_idle(sim, p, 0.03)
					else:
						reset_to_idle(sim, p, 0.03)

		"claimHouse":
			var house2: House = sim.house_by_id.get(p.target_house_id) if p.target_house_id != -1 else null
			if house2 == null or (house2.owner_id != -1 and not _can_use_house(sim, p, house2)):
				p.target_house_id = -1
				reset_to_idle(sim, p, 0.03)
			else:
				var r5 = Paths.advance_path(sim, p, dt)
				if r5 == "blocked":
					reset_to_idle(sim, p, 0.04)
				elif r5 == "arrived":
					if house2.owner_id == -1:
						house2.owner_id = p.id
						p.home_id = house2.id
						if sim.population_enabled:
							sim.population_on_house_claimed(p, house2)
						p.target_house_id = -1
						p.path.clear()
						p.idle_timer = 0.02
						if TimeModule.is_night(sim.tod):
							p.state = "idle"
							_enter_home(sim, p, house2, true)
							Events.log(sim, p.name + " 搬进空屋，终于有地方睡觉了。", "sleep")
						else:
							p.state = "idle"
							Events.log(sim, p.name + " 搬进了一座空屋。", "build")
					elif house2.owner_id == p.id:
						if TimeModule.is_night(sim.tod):
							_enter_home(sim, p, house2)
						else:
							reset_to_idle(sim, p, 0.03)
					else:
						p.target_house_id = -1
						reset_to_idle(sim, p, 0.03)

		"popWork":
			sim.population_update_work(p, dt)

		"popEat":
			sim.population_update_meal(p, dt)

		_:
			reset_to_idle(sim, p, 0.05)


static func _try_natural_migration(sim) -> int:
	# P1-Pop：人口由出生/死亡驱动；v1 自然迁入只保留在 Pop 关闭路径。
	if sim.population_enabled:
		return 0
	var moved = 0
	var limit = sim.migration_per_dawn()
	for i in range(limit):
		if sim.persons.is_empty():
			break
		if sim.persons.size() >= sim.population_cap():
			break
		if homeless_count(sim) > 0:
			break
		if sim.total_berries < Cfg.MIGRATION_MIN_BERRIES:
			break
		if avg_hunger(sim) > sim.migration_hunger_limit() + 0.0001:
			break
		var empty: House = null
		for h in sim.houses:
			if h.owner_id == -1:
				empty = h
				break
		if empty == null:
			break
		var spot = World._find_nearest_open_tile(sim, empty.hx + 1, empty.hy + 3)
		if spot.x < 0:
			break
		var newcomer = _add_person(sim, {
			"tx": spot.x,
			"ty": spot.y,
			"home_id": empty.id,
			"hunger": sim.rng.randf_range(40.0, 56.0),
			"energy": 84.0,
			"idle_timer": 0.15
		})
		empty.owner_id = newcomer.id
		Events.log(sim, "新的居民 %s 迁入了聚落，住进了空屋。" % newcomer.name, "nature")
		sim.pending_toasts.append({"text": "新居民 %s 迁入了聚落。" % newcomer.name, "tone": "info"})
		moved += 1
	return moved


static func _kill_person(sim, p: Person, reason: String) -> void:
	if not p.alive:
		return
	var pop_cause: String = ""
	if sim.population_enabled and reason.begins_with("pop_"):
		pop_cause = reason.trim_prefix("pop_")
		sim.population_on_death_hook(p, pop_cause)
	p.alive = false
	if p.inside:
		p.inside = false

	if p.site_id != -1:
		var site: Site = sim.site_by_id.get(p.site_id)
		p.site_id = -1
		if site != null:
			_delete_site(sim, site, {"reset_owner": false})
	if p.home_id != -1:
		var house: House = sim.house_by_id.get(p.home_id)
		if house != null and house.owner_id == p.id:
			house.owner_id = -1
		p.home_id = -1

	sim._unregister_person_affiliation(p)
	sim.person_by_id.erase(p.id)
	sim.persons.erase(p)

	if pop_cause != "":
		var death_texts: Dictionary = {
			"starvation": "没能等到食物，永远倒下了。",
			"exhaustion": "耗尽了最后一点力气，倒下了。",
			"cold": "没能熬过寒冷，倒下了。",
			"heat": "中暑倒下，再也没能起来。",
			"illness": "久病不愈，永远闭上了眼睛。",
			"injury": "伤重不治，离开了大家。",
			"old_age": "寿终正寝。",
			"frailty": "油尽灯枯，安静地离开了。",
			"drowning": "被水冲走了。",
		}
		Events.log(sim, p.name + " " + String(death_texts.get(pop_cause, "离开了大家。")), "danger")
	elif reason == "starve":
		Events.log(sim, p.name + " 没能等到食物，永远倒下了。", "danger")
	else:
		Events.log(sim, p.name + " 被水冲走了。", "danger")

	var none_left = sim.persons.is_empty()
	World.rebuild_occupancy(sim)
	if none_left:
		sim.pending_toasts.append({"text": "世界安静了——用「居民」之手重新创造生命吧。", "tone": "warn"})


static func spawn_person_at_tile(sim, cx: int, cy: int) -> Dictionary:
	if not World._in_bounds(sim, cx, cy):
		return {"ok": false, "reason": "这里超出了世界边界。"}
	if sim.world[cy][cx].terrain == "water":
		return {"ok": false, "reason": "居民没法站在水里，换一块陆地吧。"}
	var idx = cy * sim.cols + cx
	if sim.house_map[idx] != 0 or sim.structure_map[idx] != 0 or sim.site_map[idx] != 0:
		return {"ok": false, "reason": "这里被房屋、仓库、知识塔、矿场或工地占着，换一块空地吧。"}
	var spot = World._find_nearest_free_tile(sim, cx, cy)
	if spot.x < 0:
		return {"ok": false, "reason": "附近没有可以站的地方了。"}
	var p = _add_person(sim, {
		"tx": spot.x,
		"ty": spot.y,
		"hunger": 48.0 + sim.rng.randf() * 14.0,
		"energy": 72.0 + sim.rng.randf() * 18.0,
		"idle_timer": 0.25 + sim.rng.randf() * 0.35
	})
	Events.log(sim, "神创造了一位新居民：" + p.name + "。", "god")
	return {"ok": true, "person": p, "tile": spot, "reason": ""}
