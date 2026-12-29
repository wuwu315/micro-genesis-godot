extends RefCounted
## 经济模块：木材/矿石库存、仓库容量、建造与采集速度修正、建筑类型名/成本。
##
## 由 Sim 门面调用；v1 为单聚落共享库存，Faction/Settlement 级库存迁移见接口契约。
## 科技效果通过 sim.has_tech() 门面判断。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Technology = preload("res://scripts/sim/technology.gd")
const FactionModule = preload("res://scripts/sim/faction.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site


static func _kind_name(sim, kind: String) -> String:
	return Content.building_name(kind)


static func _site_wood_cost(sim, kind: String) -> int:
	return Content.building_cost(kind)


## settlement_id < 0 表示默认聚落（legacy 下即唯一聚落）。
static func _sid(sim, settlement_id: int) -> int:
	return settlement_id if settlement_id >= 0 else int(sim.default_settlement_id)


static func wood_capacity(sim, settlement_id: int = -1) -> int:
	return FactionModule.settlement_wood_capacity(sim, _sid(sim, settlement_id))


static func total_wood(sim, settlement_id: int = -1) -> int:
	var sid: int = _sid(sim, settlement_id)
	var s = sim.settlements.get(sid, null)
	var sum: int = int(s.wood) if s != null else sim.wood
	for p in sim.persons:
		if p.settlement_id == sid:
			sum += p.held_wood
	return sum


static func wood_reserve_target(sim, settlement_id: int = -1) -> int:
	return maxi(8, sim.settlement_population(_sid(sim, settlement_id)) * 2)


static func _active_storehouse_sites(sim, settlement_id: int = -1) -> int:
	return _active_sites_of_kind(sim, "storehouse", settlement_id)


static func _deposit_held_wood(sim, p: Person) -> int:
	var sid: int = int(p.settlement_id)
	var s = sim.settlements.get(sid, null)
	if s == null:
		sid = int(sim.default_settlement_id)
		s = sim.settlements.get(sid, null)
	if s == null:
		return 0
	var room = wood_capacity(sim, sid) - int(s.wood)
	if room <= 0 or p.held_wood <= 0:
		return 0
	var moved = mini(p.held_wood, room)
	p.held_wood -= moved
	s.wood = int(s.wood) + moved
	return moved


static func structure_count(sim, kind: String, settlement_id: int = -1) -> int:
	var sid: int = _sid(sim, settlement_id)
	var n = 0
	for st in sim.structures:
		if st.kind == kind and st.settlement_id == sid:
			n += 1
	return n


static func storehouse_count(sim, settlement_id: int = -1) -> int:
	return structure_count(sim, "storehouse", settlement_id)


static func tower_count(sim, settlement_id: int = -1) -> int:
	return structure_count(sim, "tower", settlement_id)


static func _active_sites_of_kind(sim, kind: String, settlement_id: int = -1) -> int:
	var sid: int = _sid(sim, settlement_id)
	var n = 0
	for s in sim.sites:
		if s.kind == kind and s.settlement_id == sid:
			n += 1
	return n


static func personal_cap(sim) -> int:
	return Cfg.PERSONAL_WOOD_CAP + (1 if Technology.has_tech(sim, "gathering") else 0)


static func chop_time(sim) -> float:
	return Cfg.CHOP_TIME * (0.75 if Technology.has_tech(sim, "gathering") else 1.0)


static func build_time(sim) -> float:
	var t = Cfg.BUILD_TIME
	if Technology.has_tech(sim, "carpentry"):
		t *= 0.8
	if Technology.has_tech(sim, "machinery"):
		t *= 0.8
	return t


static func base_storage(sim) -> int:
	return Cfg.BASE_WOOD_STORAGE + (2 if Technology.has_tech(sim, "storage") else 0)


static func warehouse_storage(sim) -> int:
	return Cfg.STOREHOUSE_WOOD_STORAGE + (2 if Technology.has_tech(sim, "storage") else 0)


static func berry_regrow_time(sim) -> float:
	return Cfg.REGROW_TIME * (2.0 / 3.0 if Technology.has_tech(sim, "farming") else 1.0)


static func population_cap(sim) -> int:
	return Cfg.LAW_POPULATION_CAP if Technology.has_tech(sim, "law") else Cfg.BASE_POPULATION_CAP


static func migration_per_dawn(sim) -> int:
	return Cfg.LAW_MAX_MIGRANTS_PER_DAWN if Technology.has_tech(sim, "law") else Cfg.MAX_MIGRANTS_PER_DAWN


static func migration_hunger_limit(sim) -> float:
	return 999.0 if Technology.has_tech(sim, "law") else Cfg.MIGRATION_HUNGER_LIMIT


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
	for ty in range(maxi(0, cy - Cfg.MINE_RANGE), mini(sim.rows - 1, cy + Cfg.MINE_RANGE) + 1):
		for tx in range(maxi(0, cx - Cfg.MINE_RANGE), mini(sim.cols - 1, cx + Cfg.MINE_RANGE) + 1):
			var t: Tile = sim.world[ty][tx]
			if t.terrain == "mountain" and t.ore > 0 and (kind == "" or t.ore_kind == kind):
				return true
	return false


static func mine_ore_summary(sim, mine: Structure) -> Dictionary:
	var out = {"stone_tiles": 0, "iron_tiles": 0, "stone": 0, "iron": 0}
	if mine == null:
		return out
	for ty in range(maxi(0, mine.hy + 1 - Cfg.MINE_RANGE), mini(sim.rows - 1, mine.hy + 1 + Cfg.MINE_RANGE) + 1):
		for tx in range(maxi(0, mine.hx + 1 - Cfg.MINE_RANGE), mini(sim.cols - 1, mine.hx + 1 + Cfg.MINE_RANGE) + 1):
			if not _in_mine_range(sim, mine, tx, ty):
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
