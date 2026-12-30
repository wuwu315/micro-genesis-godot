extends RefCounted
## F1：势力/聚落状态模型（纯数据/状态；不实现势力 AI、外交、贸易、战争或科技扩散）。
##
## 职责划分：
##   - Faction（势力）：身份/名称/首都、聚落列表、领土区域归属、知识/研究/科技/时代、
##     文化原型、种族构成计数、外交/关系预留容器。
##   - Settlement（聚落）：所属势力、所在地图区域、木/石/铁库存；人口/住房/建筑/工地
##     经 Person/House/Structure/Site 的 settlement_id 派生查询（不重复存两份）。
##   - 默认势力 id=1 / 默认聚落 id=1：承载 legacy v1 的全局字段（sim.wood/stone/iron、
##     sim.knowledge/era/researched_techs/current_research/research_progress）。
##   - legacy 下所有既有居民/房屋/建筑/工地都归属默认势力/默认聚落，行为与 v1 一致。
##   - 多势力/多聚落的运行时 AI/科技 tick 行为不在 P0-Data 范围内（P1/P2 扩展）；
##     这里只提供创建、分配、查询与独立的持久化状态。
##
## 索引（Sim 持有，派生、不入档）：
##   sim._faction_members[fid]     = { person_id: true }
##   sim._settlement_members[sid]  = { person_id: true }
##   Person.settlement_id / faction_id 是 O(1) 归属；成员列表经上述字典 O(1) 取得。
##   sim._default_faction / sim._default_settlement 是默认 id 的直接引用缓存。

const Cfg = preload("res://scripts/sim/constants.gd")
const Content = preload("res://scripts/sim/content_registry.gd")

const DEFAULT_FACTION_ID := 1
const DEFAULT_SETTLEMENT_ID := 1
const DEFAULT_FACTION_NAME := "初始势力"
const DEFAULT_SETTLEMENT_NAME := "初始聚落"
const DEFAULT_RACE_ID := "human"


class Faction:
	var id: int = 0
	var name: String = ""
	var capital_id: int = -1            # 首都/主聚落 id（-1 = 未指定）
	var culture: String = "human"       # 文化原型（预留；默认人类文化，不实现文化行为）
	var settlement_ids: Array[int] = []
	var region_ids: Array[int] = []     # 势力领土：P0-World 区域索引
	var knowledge: float = 0.0
	var era: int = 1
	var researched_techs: Array[String] = []
	var current_research: String = ""
	var research_progress: float = 0.0
	var race_counts: Dictionary = {}    # race_id -> 成员数（派生维护）
	var relations: Dictionary = {}      # 预留：faction_id -> 关系状态（P2 外交，不实现）
	var tags: Dictionary = {}           # 预留扩展数据


class Settlement:
	var id: int = 0
	var name: String = ""
	var faction_id: int = DEFAULT_FACTION_ID
	var region_id: int = -1             # 所在地图区域索引；-1 = 无单一区域（legacy/跨区）
	var wood: int = 0
	var stone: int = 0
	var iron: int = 0
	var tags: Dictionary = {}           # 预留扩展数据


# ------------------------------------------------------------
# 默认势力/聚落与索引维护
# ------------------------------------------------------------

## 清空并建立默认势力/聚落（Sim.reset() 与 legacy v1/v2 读档时使用）。
static func reset_for_world(sim) -> void:
	sim.factions = {}
	sim.settlements = {}
	sim.next_faction_id = DEFAULT_FACTION_ID + 1
	sim.next_settlement_id = DEFAULT_SETTLEMENT_ID + 1
	var f := Faction.new()
	f.id = DEFAULT_FACTION_ID
	f.name = DEFAULT_FACTION_NAME
	f.capital_id = DEFAULT_SETTLEMENT_ID
	f.culture = DEFAULT_RACE_ID
	f.settlement_ids = [DEFAULT_SETTLEMENT_ID]
	sim.factions[DEFAULT_FACTION_ID] = f
	var s := Settlement.new()
	s.id = DEFAULT_SETTLEMENT_ID
	s.name = DEFAULT_SETTLEMENT_NAME
	s.faction_id = DEFAULT_FACTION_ID
	s.region_id = -1
	sim.settlements[DEFAULT_SETTLEMENT_ID] = s
	sim._faction_members = {DEFAULT_FACTION_ID: {}}
	sim._settlement_members = {DEFAULT_SETTLEMENT_ID: {}}
	sim._refresh_default_refs()


## 从 sim.persons / sim.settlements / sim.sites 重建派生索引与计数（读档后调用）。
static func rebuild_indexes(sim) -> void:
	sim._faction_members = {}
	sim._settlement_members = {}
	for fid in sim.factions.keys():
		sim._faction_members[fid] = {}
	for sid in sim.settlements.keys():
		sim._settlement_members[sid] = {}
	# 实体归属规范化：没有有效聚落 id 的实体归回默认聚落/势力。
	if sim.settlements.has(DEFAULT_SETTLEMENT_ID):
		for h in sim.houses:
			_normalize_entity(sim, h)
		for st in sim.structures:
			_normalize_entity(sim, st)
		for s in sim.sites:
			_normalize_entity(sim, s)
		for p in sim.persons:
			if not sim.settlements.has(p.settlement_id):
				p.settlement_id = DEFAULT_SETTLEMENT_ID
				p.faction_id = int(sim.settlements[DEFAULT_SETTLEMENT_ID].faction_id)
			else:
				p.faction_id = int(sim.settlements[p.settlement_id].faction_id)
			if not Content.has_race(p.race_id):
				p.race_id = DEFAULT_RACE_ID
			if p.alive:
				_add_to_indexes(sim, p)
	# 计数/聚落列表重建。
	for fid in sim.factions.keys():
		var f: Faction = sim.factions[fid]
		f.race_counts = {}
		f.settlement_ids = []
		var members: Dictionary = sim._faction_members.get(fid, {})
		for pid in members.keys():
			var p = sim.person_by_id.get(pid)
			if p != null:
				f.race_counts[p.race_id] = int(f.race_counts.get(p.race_id, 0)) + 1
		for sid in sim.settlements.keys():
			var s2: Settlement = sim.settlements[sid]
			if int(s2.faction_id) == int(fid):
				f.settlement_ids.append(int(sid))
	sim._refresh_default_refs()


static func _normalize_entity(sim, e) -> void:
	if not sim.settlements.has(e.settlement_id):
		e.settlement_id = DEFAULT_SETTLEMENT_ID
	var s = sim.settlements.get(e.settlement_id)
	if s != null:
		e.faction_id = int(s.faction_id)


static func _add_to_indexes(sim, p) -> void:
	var sid: int = int(p.settlement_id)
	if not sim._settlement_members.has(sid):
		sim._settlement_members[sid] = {}
	(sim._settlement_members[sid] as Dictionary)[p.id] = true
	var fid: int = int(p.faction_id)
	if not sim._faction_members.has(fid):
		sim._faction_members[fid] = {}
	(sim._faction_members[fid] as Dictionary)[p.id] = true


## 新居民登记（_add_person 调用）：设置归属并加入 O(1) 索引与种族计数。
static func register_person(sim, p) -> void:
	if not sim.settlements.has(p.settlement_id):
		p.settlement_id = DEFAULT_SETTLEMENT_ID
	var s = sim.settlements.get(p.settlement_id)
	p.faction_id = int(s.faction_id) if s != null else DEFAULT_FACTION_ID
	if not Content.has_race(p.race_id):
		p.race_id = DEFAULT_RACE_ID
	_add_to_indexes(sim, p)
	var f: Faction = sim.factions.get(p.faction_id)
	if f != null:
		f.race_counts[p.race_id] = int(f.race_counts.get(p.race_id, 0)) + 1


## 居民死亡/移除（_kill_person 调用）：移出索引并更新种族计数。
static func unregister_person(sim, p) -> void:
	var sm: Dictionary = sim._settlement_members.get(p.settlement_id, {})
	sm.erase(p.id)
	var fm: Dictionary = sim._faction_members.get(p.faction_id, {})
	fm.erase(p.id)
	var f: Faction = sim.factions.get(p.faction_id)
	if f != null:
		var n: int = int(f.race_counts.get(p.race_id, 0)) - 1
		if n <= 0:
			f.race_counts.erase(p.race_id)
		else:
			f.race_counts[p.race_id] = n


# ------------------------------------------------------------
# 创建势力 / 聚落
# ------------------------------------------------------------

## 创建势力。opts: name(可选)、culture(可选)、region_ids(可选)。
## 新势力没有聚落；第一个 create_settlement(faction_id) 会自动成为首都。
## region_ids 中的区域必须无主且没有聚落（不做静默抢占/重复拥有）。
## 返回 {"ok", "faction", "id", "reason"}。
static func create_faction(sim, opts: Dictionary = {}) -> Dictionary:
	var fid: int = int(sim.next_faction_id)
	var f := Faction.new()
	f.id = fid
	f.name = String(opts.get("name", "势力 %d" % fid))
	f.culture = String(opts.get("culture", DEFAULT_RACE_ID))
	f.capital_id = int(opts.get("capital_settlement_id", -1))
	if f.capital_id != -1:
		return {"ok": false, "reason": "新势力创建时不能指定已有聚落为首都；请用 create_settlement 创建聚落（会自动设为首都）。"}
	var regions_v: Variant = opts.get("region_ids", [])
	if regions_v is Array:
		for r in regions_v:
			var ridx: int = int(r)
			if not _region_valid(sim, ridx):
				return {"ok": false, "reason": "区域索引无效：%s" % str(r)}
			var check: Dictionary = _check_region_claim(sim, fid, ridx)
			if not bool(check.get("ok", false)):
				return check
			var owner_fid: int = region_owner(sim, ridx)
			if owner_fid != 0:
				return {"ok": false, "reason": "区域 %d 已归属势力 %d，新势力创建时不能直接指定该区域。" % [ridx, owner_fid]}
			if not f.region_ids.has(ridx):
				f.region_ids.append(ridx)
	sim.next_faction_id = fid + 1
	sim.factions[fid] = f
	sim._faction_members[fid] = {}
	return {"ok": true, "faction": f, "id": fid, "reason": ""}


## 创建聚落。opts: name(可选)、faction_id(默认 1)、region_id(默认 -1)、wood/stone/iron(默认 0)。
## 所有校验（势力/库存/区域占用等）在写入前完成，失败不产生任何状态副作用（F1-R2）。
## 返回 {"ok", "settlement", "id", "reason"}。
static func create_settlement(sim, opts: Dictionary = {}) -> Dictionary:
	var sid: int = int(sim.next_settlement_id)
	var fid: int = int(opts.get("faction_id", sim.default_faction_id))
	if not sim.factions.has(fid):
		return {"ok": false, "reason": "所属势力不存在：%d" % fid}
	for key in ["wood", "stone", "iron"]:
		if int(opts.get(key, 0)) < 0:
			return {"ok": false, "reason": "%s 库存不能为负数。" % key}
	var region_id: int = int(opts.get("region_id", -1))
	if region_id != -1 and not _region_valid(sim, region_id):
		return {"ok": false, "reason": "区域索引无效：%d" % region_id}
	if region_id != -1:
		var claim_check: Dictionary = _check_region_claim(sim, fid, region_id)
		if not bool(claim_check.get("ok", false)):
			return claim_check
		var region_fid: int = region_owner(sim, region_id)
		if region_fid != 0 and region_fid != fid:
			return {"ok": false, "reason": "区域 %d 已归属势力 %d，不能用于势力 %d 的聚落。" % [region_id, region_fid, fid]}
	# 全部校验通过后才执行写入；无主区域归属失败时尚未创建聚落/库存，整体无副作用。
	if region_id != -1 and region_owner(sim, region_id) == 0:
		var claim: Dictionary = set_faction_region(sim, fid, region_id, true)
		if not bool(claim.get("ok", false)):
			return claim
	var s := Settlement.new()
	s.id = sid
	s.name = String(opts.get("name", "聚落 %d" % sid))
	s.faction_id = fid
	s.region_id = region_id
	s.wood = int(opts.get("wood", 0))
	s.stone = int(opts.get("stone", 0))
	s.iron = int(opts.get("iron", 0))
	sim.next_settlement_id = sid + 1
	sim.settlements[sid] = s
	var f: Faction = sim.factions[fid]
	f.settlement_ids.append(sid)
	if f.capital_id == -1:
		f.capital_id = sid
	sim._settlement_members[sid] = {}
	return {"ok": true, "settlement": s, "id": sid, "reason": ""}


# ------------------------------------------------------------
# 归属分配
# ------------------------------------------------------------

static func assign_person(sim, p, settlement_id: int) -> Dictionary:
	if p == null or sim.person_by_id.get(p.id) != p:
		return {"ok": false, "reason": "居民不存在。"}
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "聚落不存在：%d" % settlement_id}
	if p.settlement_id == settlement_id:
		return {"ok": true, "reason": ""}
	unregister_person(sim, p)
	p.settlement_id = settlement_id
	p.faction_id = int(sim.settlements[settlement_id].faction_id)
	_add_to_indexes(sim, p)
	var f: Faction = sim.factions.get(p.faction_id)
	if f != null:
		f.race_counts[p.race_id] = int(f.race_counts.get(p.race_id, 0)) + 1
	return {"ok": true, "reason": ""}


static func assign_house(sim, h, settlement_id: int) -> Dictionary:
	if h == null or not sim.house_by_id.has(h.id):
		return {"ok": false, "reason": "房屋不存在。"}
	return _assign_entity(sim, h, settlement_id)


static func assign_structure(sim, st, settlement_id: int) -> Dictionary:
	if st == null or not sim.structure_by_id.has(st.id):
		return {"ok": false, "reason": "建筑不存在。"}
	return _assign_entity(sim, st, settlement_id)


static func assign_site(sim, s, settlement_id: int) -> Dictionary:
	if s == null or not sim.site_by_id.has(s.id):
		return {"ok": false, "reason": "工地不存在。"}
	return _assign_entity(sim, s, settlement_id)


static func _assign_entity(sim, e, settlement_id: int) -> Dictionary:
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "聚落不存在：%d" % settlement_id}
	e.settlement_id = settlement_id
	e.faction_id = int(sim.settlements[settlement_id].faction_id)
	return {"ok": true, "reason": ""}


## 设置居民种族（E1）；校验种族 id 并维护势力种族计数。
static func set_person_race(sim, p, race_id: String) -> Dictionary:
	if p == null or sim.person_by_id.get(p.id) != p:
		return {"ok": false, "reason": "居民不存在。"}
	if not Content.has_race(race_id):
		return {"ok": false, "reason": "未知种族：%s" % race_id}
	if p.race_id == race_id:
		return {"ok": true, "reason": ""}
	var f: Faction = sim.factions.get(p.faction_id)
	if f != null:
		var n: int = int(f.race_counts.get(p.race_id, 0)) - 1
		if n <= 0:
			f.race_counts.erase(p.race_id)
		else:
			f.race_counts[p.race_id] = n
		f.race_counts[race_id] = int(f.race_counts.get(race_id, 0)) + 1
	p.race_id = race_id
	return {"ok": true, "reason": ""}


# ------------------------------------------------------------
# 区域/领土归属（P0-World 区域索引）
# ------------------------------------------------------------

static func _region_valid(sim, region_id: int) -> bool:
	return region_id >= 0 and region_id < sim.regions.size()


## 返回位于该区域、且属于非 exclude_faction 势力的聚落 id；没有则 -1。
## exclude_faction = -1 表示任何势力的聚落都算冲突。
static func _settlement_in_region(sim, region_id: int, exclude_faction: int = -1) -> int:
	for sid in sim.settlements.keys():
		var s: Settlement = sim.settlements[sid]
		if int(s.region_id) == region_id and int(s.faction_id) != exclude_faction:
			return int(sid)
	return -1


## 统一区域归属校验：区域有效，且区域内没有他势力聚落。
static func _check_region_claim(sim, faction_id: int, region_id: int) -> Dictionary:
	if not _region_valid(sim, region_id):
		return {"ok": false, "reason": "区域索引无效：%d" % region_id}
	var conflict_sid: int = _settlement_in_region(sim, region_id, faction_id)
	if conflict_sid != -1:
		var cs: Settlement = sim.settlements[conflict_sid]
		return {"ok": false, "reason": "区域 %d 已有势力 %d 的聚落 %d，不能归属势力 %d。" % [region_id, int(cs.faction_id), conflict_sid, faction_id]}
	return {"ok": true, "reason": ""}


## 势力宣称/放弃某个区域。同一区域只能属于一个势力：
## - owned=true：区域有效且没有他势力聚落；有主时独占转移（不重复拥有），无主时自动归属；
## - owned=false：区域上仍有本势力聚落时拒绝放弃。
static func set_faction_region(sim, faction_id: int, region_id: int, owned: bool = true) -> Dictionary:
	if not sim.factions.has(faction_id):
		return {"ok": false, "reason": "势力不存在：%d" % faction_id}
	if not _region_valid(sim, region_id):
		return {"ok": false, "reason": "区域索引无效：%d" % region_id}
	if owned:
		var check: Dictionary = _check_region_claim(sim, faction_id, region_id)
		if not bool(check.get("ok", false)):
			return check
		for other_id in sim.factions.keys():
			var other: Faction = sim.factions[other_id]
			if int(other_id) != faction_id:
				other.region_ids.erase(region_id)
		var f: Faction = sim.factions[faction_id]
		if not f.region_ids.has(region_id):
			f.region_ids.append(region_id)
	else:
		for sid in sim.settlements.keys():
			var s: Settlement = sim.settlements[sid]
			if int(s.region_id) == region_id and int(s.faction_id) == faction_id:
				return {"ok": false, "reason": "势力 %d 在区域 %d 仍有聚落 %d，不能放弃该区域归属；请先迁移或移除聚落。" % [faction_id, region_id, int(s.id)]}
		(sim.factions[faction_id] as Faction).region_ids.erase(region_id)
	return {"ok": true, "reason": ""}


## 所在区域归属的势力 id；无主返回 0。
static func region_owner(sim, region_id: int) -> int:
	for fid in sim.factions.keys():
		var f: Faction = sim.factions[fid]
		if f.region_ids.has(region_id):
			return int(fid)
	return 0


## 设置聚落所在区域（-1 = 无单一区域/legacy）。区域若被占据，须先归属其势力。
static func set_settlement_region(sim, settlement_id: int, region_id: int) -> Dictionary:
	if not sim.settlements.has(settlement_id):
		return {"ok": false, "reason": "聚落不存在：%d" % settlement_id}
	if region_id == -1:
		(sim.settlements[settlement_id] as Settlement).region_id = -1
		return {"ok": true, "reason": ""}
	if not _region_valid(sim, region_id):
		return {"ok": false, "reason": "区域索引无效：%d" % region_id}
	var s: Settlement = sim.settlements[settlement_id]
	var check: Dictionary = _check_region_claim(sim, int(s.faction_id), region_id)
	if not bool(check.get("ok", false)):
		return check
	var owner_fid: int = region_owner(sim, region_id)
	if owner_fid != 0 and owner_fid != int(s.faction_id):
		return {"ok": false, "reason": "区域 %d 已归属势力 %d，不能分配给聚落 %d。" % [region_id, owner_fid, settlement_id]}
	if owner_fid == 0:
		var claim: Dictionary = set_faction_region(sim, int(s.faction_id), region_id, true)
		if not bool(claim.get("ok", false)):
			return claim
	s.region_id = region_id
	return {"ok": true, "reason": ""}


# ------------------------------------------------------------
# 查询
# ------------------------------------------------------------

static func faction_members(sim, faction_id: int) -> Array:
	var out: Array = []
	var members: Dictionary = sim._faction_members.get(faction_id, {})
	for pid in members.keys():
		var p = sim.person_by_id.get(pid)
		if p != null:
			out.append(p)
	return out


static func settlement_members(sim, settlement_id: int) -> Array:
	var out: Array = []
	var members: Dictionary = sim._settlement_members.get(settlement_id, {})
	for pid in members.keys():
		var p = sim.person_by_id.get(pid)
		if p != null:
			out.append(p)
	return out


static func faction_population(sim, faction_id: int) -> int:
	return (sim._faction_members.get(faction_id, {}) as Dictionary).size()


static func settlement_population(sim, settlement_id: int) -> int:
	return (sim._settlement_members.get(settlement_id, {}) as Dictionary).size()


static func settlement_race_counts(sim, settlement_id: int) -> Dictionary:
	var counts: Dictionary = {}
	for p in settlement_members(sim, settlement_id):
		counts[p.race_id] = int(counts.get(p.race_id, 0)) + 1
	return counts


static func faction_structure_count(sim, faction_id: int, kind: String) -> int:
	var n: int = 0
	for st in sim.structures:
		if st.faction_id == faction_id and st.kind == kind:
			n += 1
	return n


static func settlement_structure_count(sim, settlement_id: int, kind: String) -> int:
	var n: int = 0
	for st in sim.structures:
		if st.settlement_id == settlement_id and st.kind == kind:
			n += 1
	return n


static func settlement_site_count(sim, settlement_id: int, kind: String) -> int:
	var n: int = 0
	for s in sim.sites:
		if s.settlement_id == settlement_id and s.kind == kind:
			n += 1
	return n


static func faction_has_tech(sim, faction_id: int, tech_id: String) -> bool:
	if faction_id == sim.default_faction_id:
		return sim.researched_techs.has(tech_id)
	var f: Faction = sim.factions.get(faction_id)
	return f != null and f.researched_techs.has(tech_id)


## 聚落库存上限：基础 + 仓库数 × 单仓容量，科技取该聚落所属势力的“仓储术”。
static func settlement_wood_capacity(sim, settlement_id: int) -> int:
	var s: Settlement = sim.settlements.get(settlement_id)
	if s == null:
		return 0
	var has_storage: bool = faction_has_tech(sim, int(s.faction_id), "storage")
	var base: int = Cfg.BASE_WOOD_STORAGE + (2 if has_storage else 0)
	var per: int = Cfg.STOREHOUSE_WOOD_STORAGE + (2 if has_storage else 0)
	return base + settlement_structure_count(sim, settlement_id, "storehouse") * per


static func settlement_stats(sim, settlement_id: int) -> Dictionary:
	var s: Settlement = sim.settlements.get(settlement_id)
	if s == null:
		return {}
	var structures: Dictionary = {}
	for st in sim.structures:
		if st.settlement_id == settlement_id:
			structures[st.kind] = int(structures.get(st.kind, 0)) + 1
	var sites: Dictionary = {}
	for site in sim.sites:
		if site.settlement_id == settlement_id:
			sites[site.kind] = int(sites.get(site.kind, 0)) + 1
	var houses: int = 0
	for h in sim.houses:
		if h.settlement_id == settlement_id:
			houses += 1
	return {
		"id": s.id, "name": s.name, "faction_id": s.faction_id, "region_id": s.region_id,
		"wood": s.wood, "stone": s.stone, "iron": s.iron,
		"population": settlement_population(sim, settlement_id),
		"houses": houses, "structures": structures, "sites": sites,
		"wood_capacity": settlement_wood_capacity(sim, settlement_id),
		"race_counts": settlement_race_counts(sim, settlement_id),
	}


static func faction_stats(sim, faction_id: int) -> Dictionary:
	var f: Faction = sim.factions.get(faction_id)
	if f == null:
		return {}
	var structures: Dictionary = {}
	for st in sim.structures:
		if st.faction_id == faction_id:
			structures[st.kind] = int(structures.get(st.kind, 0)) + 1
	var settlements_out: Array = []
	for sid in f.settlement_ids:
		var ss: Dictionary = settlement_stats(sim, int(sid))
		if not ss.is_empty():
			settlements_out.append(ss)
	return {
		"id": f.id, "name": f.name, "capital_id": f.capital_id, "culture": f.culture,
		"settlement_ids": f.settlement_ids.duplicate(), "region_ids": f.region_ids.duplicate(),
		"knowledge": f.knowledge, "era": f.era,
		"researched_techs": f.researched_techs.duplicate(),
		"current_research": f.current_research, "research_progress": f.research_progress,
		"population": faction_population(sim, faction_id),
		"race_counts": f.race_counts.duplicate(),
		"structures": structures,
		"relations": f.relations.duplicate(true),
		"settlements": settlements_out,
	}


# ------------------------------------------------------------
# 存档支持
# ------------------------------------------------------------

## 是否包含超出 legacy 默认状态的 F1/E1 状态（决定存档写 v3 还是保持 v1/v2）。
static func has_extended_state(sim) -> bool:
	if sim == null:
		return false
	if sim.factions.size() != 1 or sim.settlements.size() != 1:
		return true
	if not sim.factions.has(DEFAULT_FACTION_ID) or not sim.settlements.has(DEFAULT_SETTLEMENT_ID):
		return true
	var f: Faction = sim.factions[DEFAULT_FACTION_ID]
	var s: Settlement = sim.settlements[DEFAULT_SETTLEMENT_ID]
	if f.name != DEFAULT_FACTION_NAME or f.capital_id != DEFAULT_SETTLEMENT_ID or f.culture != DEFAULT_RACE_ID:
		return true
	if not f.region_ids.is_empty() or not f.relations.is_empty() or not f.tags.is_empty():
		return true
	if f.settlement_ids.size() != 1 or int(f.settlement_ids[0]) != DEFAULT_SETTLEMENT_ID:
		return true
	if s.name != DEFAULT_SETTLEMENT_NAME or int(s.faction_id) != DEFAULT_FACTION_ID or s.region_id != -1:
		return true
	if not s.tags.is_empty():
		return true
	for p in sim.persons:
		if p.race_id != DEFAULT_RACE_ID or p.settlement_id != DEFAULT_SETTLEMENT_ID or p.faction_id != DEFAULT_FACTION_ID:
			return true
	for h in sim.houses:
		if h.settlement_id != DEFAULT_SETTLEMENT_ID or h.faction_id != DEFAULT_FACTION_ID:
			return true
	for st in sim.structures:
		if st.settlement_id != DEFAULT_SETTLEMENT_ID or st.faction_id != DEFAULT_FACTION_ID:
			return true
	for site in sim.sites:
		if site.settlement_id != DEFAULT_SETTLEMENT_ID or site.faction_id != DEFAULT_FACTION_ID:
			return true
	return false


static func export_state(sim) -> Dictionary:
	var factions_out: Array = []
	for fid in sim.factions.keys():
		var f: Faction = sim.factions[fid]
		factions_out.append({
			"id": f.id, "name": f.name, "capital_id": f.capital_id, "culture": f.culture,
			"settlement_ids": f.settlement_ids.duplicate(), "region_ids": f.region_ids.duplicate(),
			"knowledge": f.knowledge, "era": f.era,
			"researched_techs": f.researched_techs.duplicate(),
			"current_research": f.current_research, "research_progress": f.research_progress,
			"race_counts": f.race_counts.duplicate(true),
			"relations": f.relations.duplicate(true), "tags": f.tags.duplicate(true),
		})
	var settlements_out: Array = []
	for sid in sim.settlements.keys():
		var s: Settlement = sim.settlements[sid]
		settlements_out.append({
			"id": s.id, "name": s.name, "faction_id": s.faction_id, "region_id": s.region_id,
			"wood": s.wood, "stone": s.stone, "iron": s.iron, "tags": s.tags.duplicate(true),
		})
	return {"factions": factions_out, "settlements": settlements_out}
