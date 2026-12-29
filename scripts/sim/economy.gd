extends RefCounted
## 经济模块：木材/矿石库存、仓库容量、建造与采集速度修正、建筑类型名/成本。
##
## 由 Sim 门面调用；v1 为单聚落共享库存，Faction/Settlement 级库存迁移见接口契约。
## 科技效果通过 sim.has_tech() 门面判断。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site


static func _kind_name(sim, kind: String) -> String:
	match kind:
		"storehouse":
			return "仓库"
		"tower":
			return "知识塔"
		"mine":
			return "矿场"
		_:
			return "房屋"


static func _site_wood_cost(sim, kind: String) -> int:
	match kind:
		"storehouse":
			return Cfg.STOREHOUSE_COST
		"tower":
			return Cfg.TOWER_COST
		"mine":
			return Cfg.MINE_COST
		_:
			return Cfg.WOOD_COST


static func wood_capacity(sim) -> int:
	return sim.base_storage() + sim.storehouse_count() * sim.warehouse_storage()


static func total_wood(sim) -> int:
	var sum = sim.wood
	for p in sim.persons:
		sum += p.held_wood
	return sum


static func wood_reserve_target(sim) -> int:
	return maxi(8, sim.persons.size() * 2)


static func _active_storehouse_sites(sim) -> int:
	return sim._active_sites_of_kind("storehouse")


static func _deposit_held_wood(sim, p: Person) -> int:
	var room = sim.wood_capacity() - sim.wood
	if room <= 0 or p.held_wood <= 0:
		return 0
	var moved = mini(p.held_wood, room)
	p.held_wood -= moved
	sim.wood += moved
	return moved


static func structure_count(sim, kind: String) -> int:
	var n = 0
	for st in sim.structures:
		if st.kind == kind:
			n += 1
	return n


static func storehouse_count(sim) -> int:
	return sim.structure_count("storehouse")


static func tower_count(sim) -> int:
	return sim.structure_count("tower")


static func _active_sites_of_kind(sim, kind: String) -> int:
	var n = 0
	for s in sim.sites:
		if s.kind == kind:
			n += 1
	return n


static func personal_cap(sim) -> int:
	return Cfg.PERSONAL_WOOD_CAP + (1 if sim.has_tech("gathering") else 0)


static func chop_time(sim) -> float:
	return Cfg.CHOP_TIME * (0.75 if sim.has_tech("gathering") else 1.0)


static func build_time(sim) -> float:
	var t = Cfg.BUILD_TIME
	if sim.has_tech("carpentry"):
		t *= 0.8
	if sim.has_tech("machinery"):
		t *= 0.8
	return t


static func base_storage(sim) -> int:
	return Cfg.BASE_WOOD_STORAGE + (2 if sim.has_tech("storage") else 0)


static func warehouse_storage(sim) -> int:
	return Cfg.STOREHOUSE_WOOD_STORAGE + (2 if sim.has_tech("storage") else 0)


static func berry_regrow_time(sim) -> float:
	return Cfg.REGROW_TIME * (2.0 / 3.0 if sim.has_tech("farming") else 1.0)


static func population_cap(sim) -> int:
	return Cfg.LAW_POPULATION_CAP if sim.has_tech("law") else Cfg.BASE_POPULATION_CAP


static func migration_per_dawn(sim) -> int:
	return Cfg.LAW_MAX_MIGRANTS_PER_DAWN if sim.has_tech("law") else Cfg.MAX_MIGRANTS_PER_DAWN


static func migration_hunger_limit(sim) -> float:
	return 999.0 if sim.has_tech("law") else Cfg.MIGRATION_HUNGER_LIMIT


static func ore_target_for(sim, kind: String) -> int:
	return Cfg.ORE_IRON_TARGET if kind == "iron" else Cfg.ORE_STONE_TARGET


static func ore_stock(sim, kind: String) -> int:
	return sim.iron if kind == "iron" else sim.stone


static func ore_label(sim, kind: String) -> String:
	return "铁矿" if kind == "iron" else "石料"


static func _ore_held(sim, p: Person, kind: String) -> int:
	return p.held_iron if kind == "iron" else p.held_stone


static func _in_mine_range(sim, mine: Structure, x: int, y: int) -> bool:
	var cx = mine.hx + 1
	var cy = mine.hy + 1
	return absi(x - cx) <= Cfg.MINE_RANGE and absi(y - cy) <= Cfg.MINE_RANGE


static func _ore_near_spot(sim, hx: int, hy: int, kind: String = "") -> bool:
	var cx = hx + 1
	var cy = hy + 1
	for ty in range(maxi(0, cy - Cfg.MINE_RANGE), mini(Cfg.ROWS - 1, cy + Cfg.MINE_RANGE) + 1):
		for tx in range(maxi(0, cx - Cfg.MINE_RANGE), mini(Cfg.COLS - 1, cx + Cfg.MINE_RANGE) + 1):
			var t: Tile = sim.world[ty][tx]
			if t.terrain == "mountain" and t.ore > 0 and (kind == "" or t.ore_kind == kind):
				return true
	return false


static func mine_ore_summary(sim, mine: Structure) -> Dictionary:
	var out = {"stone_tiles": 0, "iron_tiles": 0, "stone": 0, "iron": 0}
	if mine == null:
		return out
	for ty in range(maxi(0, mine.hy + 1 - Cfg.MINE_RANGE), mini(Cfg.ROWS - 1, mine.hy + 1 + Cfg.MINE_RANGE) + 1):
		for tx in range(maxi(0, mine.hx + 1 - Cfg.MINE_RANGE), mini(Cfg.COLS - 1, mine.hx + 1 + Cfg.MINE_RANGE) + 1):
			if not sim._in_mine_range(mine, tx, ty):
				continue
			var t: Tile = sim.world[ty][tx]
			if t.terrain != "mountain" or t.ore <= 0:
				continue
			if t.ore_kind == "iron":
				out["iron_tiles"] = int(out["iron_tiles"]) + 1
				out["iron"] = int(out["iron"]) + t.ore
			elif t.ore_kind == "stone":
				out["stone_tiles"] = int(out["stone_tiles"]) + 1
				out["stone"] = int(out["stone"]) + t.ore
	return out
