extends RefCounted
## 科技/时代/知识模块：研究状态、知识产出、时代条件与推进。
##
## 由 Sim 门面调用；科技/时代定义由 data/ 内容注册表加载（ID 保持不变）。
## P0 仍为单聚落全局科技/时代；Faction/Settlement 级归属迁移见接口契约。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Events = preload("res://scripts/sim/events.gd")
const FactionModule = preload("res://scripts/sim/faction.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site


## faction_id < 0 表示默认势力（legacy 下即唯一势力）。
static func has_tech(sim, id: String, faction_id: int = -1) -> bool:
	var fid: int = faction_id if faction_id >= 0 else int(sim.default_faction_id)
	if fid == int(sim.default_faction_id):
		return sim.researched_techs.has(id)
	return FactionModule.faction_has_tech(sim, fid, id)


static func tech_count_in_era(sim, target_era: int) -> int:
	var n = 0
	for id in Content.TECH_ORDER:
		if int(Content.TECH_DEFS[id]["era"]) == target_era:
			n += 1
	return n


static func era_techs_done(sim, target_era: int) -> int:
	var n = 0
	for id in Content.TECH_ORDER:
		if int(Content.TECH_DEFS[id]["era"]) == target_era and sim.researched_techs.has(id):
			n += 1
	return n


static func techs_for_era(sim, target_era: int) -> Array:
	var out: Array = []
	for id in Content.TECH_ORDER:
		if int(Content.TECH_DEFS[id]["era"]) == target_era:
			out.append(id)
	return out


static func get_tech_status(sim, id: String) -> Dictionary:
	if not Content.TECH_DEFS.has(id):
		return {"state": "unknown", "label": "", "can_start": false, "reason": "未知科技。", "progress": 0.0}
	var def: Dictionary = Content.TECH_DEFS[id]
	if sim.researched_techs.has(id):
		return {"state": "researched", "label": "已研究", "can_start": false, "reason": "", "progress": 1.0}
	if sim.current_research == id:
		var total = maxf(1.0, float(def["time"]))
		var pr = clampf(sim.research_progress / total, 0.0, 1.0)
		return {"state": "researching", "label": "研究中 %d%%" % int(round(pr * 100.0)), "can_start": false, "reason": "", "progress": pr}
	if int(def["era"]) > sim.era:
		return {"state": "locked_era", "label": "未解锁", "can_start": false, "reason": "需要先进入%s。" % String(Content.ERA_NAMES[int(def["era"])]), "progress": 0.0}
	for pre in def["prereqs"]:
		if not sim.researched_techs.has(pre):
			return {"state": "locked", "label": "前置未完成", "can_start": false, "reason": "需要先研究「%s」。" % String(Content.TECH_DEFS[pre]["name"]), "progress": 0.0}
	if sim.current_research != "":
		return {"state": "busy", "label": "研究进行中", "can_start": false, "reason": "同一时间只能研究一项科技。", "progress": 0.0}
	if sim.knowledge + 0.0001 < float(def["cost"]):
		return {"state": "no_knowledge", "label": "知识不足", "can_start": false, "reason": "还需要 %d 知识。" % int(ceil(float(def["cost"]) - sim.knowledge)), "progress": 0.0}
	return {"state": "available", "label": "研究", "can_start": true, "reason": "", "progress": 0.0}


static func start_research(sim, id: String) -> Dictionary:
	var st = get_tech_status(sim, id)
	if not bool(st["can_start"]):
		var why = String(st["reason"])
		return {"ok": false, "reason": why if why != "" else "现在不能研究这项科技。"}
	var def: Dictionary = Content.TECH_DEFS[id]
	sim.knowledge = maxf(0.0, sim.knowledge - float(def["cost"]))
	sim.current_research = id
	sim.research_progress = 0.0
	Events.log(sim, "开始研究「%s」。" % String(def["name"]), "build")
	return {"ok": true, "reason": ""}


static func _advance_research(sim, dt: float) -> void:
	if sim.current_research == "":
		return
	var id = sim.current_research
	var def: Dictionary = Content.TECH_DEFS[id]
	sim.research_progress += dt
	if sim.research_progress + 0.0001 >= float(def["time"]):
		sim.researched_techs.append(id)
		sim.current_research = ""
		sim.research_progress = 0.0
		Events.log(sim, "研究完成：「%s」。" % String(def["name"]), "build")
		sim.pending_toasts.append({"text": "研究完成：" + String(def["name"]) + "！", "tone": "good"})


static func knowledge_rate(sim, faction_id: int = -1) -> float:
	var fid: int = faction_id if faction_id >= 0 else int(sim.default_faction_id)
	var population: int = FactionModule.faction_population(sim, fid)
	var towers: int = FactionModule.faction_structure_count(sim, fid, "tower")
	var r = Cfg.KNOWLEDGE_PER_RESIDENT * float(population) + Cfg.KNOWLEDGE_PER_TOWER * float(towers)
	if has_tech(sim, "writing", fid):
		r *= Cfg.WRITING_KNOWLEDGE_MULT
	return r


static func _advance_knowledge(sim, dt: float) -> void:
	sim.knowledge += knowledge_rate(sim) * dt


static func get_era_requirements(sim, target_era: int) -> Array:
	var reqs: Array = []
	if target_era <= 1:
		return reqs
	if target_era == 2:
		var done1 = era_techs_done(sim, 1)
		var total1 = tech_count_in_era(sim, 1)
		reqs.append({"text": "完成黎明时代全部科技（%d/%d）" % [done1, total1], "ok": done1 >= total1})
		var pop1: int = sim.faction_population(sim.default_faction_id)
		reqs.append({"text": "人口达到 5（%d/5）" % pop1, "ok": pop1 >= 5})
		var hc = sim.homeless_count()
		reqs.append({"text": "所有居民都有房屋（无家可归 %d 人）" % hc, "ok": hc == 0})
		var wh = sim.storehouse_count()
		reqs.append({"text": "至少 1 座仓库（%d/1）" % wh, "ok": wh >= 1})
		var tw = sim.tower_count()
		reqs.append({"text": "至少 1 座知识塔（%d/1）" % tw, "ok": tw >= 1})
		reqs.append({"text": "第 2 天或之后（第 %d 天）" % sim.day, "ok": sim.day >= 2})
	elif target_era == 3:
		var done2 = era_techs_done(sim, 2)
		var total2 = tech_count_in_era(sim, 2)
		reqs.append({"text": "完成聚落时代全部科技（%d/%d）" % [done2, total2], "ok": done2 >= total2})
		var pop2: int = sim.faction_population(sim.default_faction_id)
		reqs.append({"text": "人口达到 8（%d/8）" % pop2, "ok": pop2 >= 8})
		var hc2 = sim.homeless_count()
		reqs.append({"text": "所有居民都有房屋（无家可归 %d 人）" % hc2, "ok": hc2 == 0})
		var wh2 = sim.storehouse_count()
		var tw2 = sim.tower_count()
		reqs.append({"text": "至少 2 座仓库、2 座知识塔（仓库 %d/2 · 知识塔 %d/2）" % [wh2, tw2], "ok": wh2 >= 2 and tw2 >= 2})
		reqs.append({"text": "石料 ≥ %d、铁矿 ≥ %d（石料 %d/%d · 铁矿 %d/%d）" % [Cfg.ORE_STONE_TARGET, Cfg.ORE_IRON_TARGET, sim.stone, Cfg.ORE_STONE_TARGET, sim.iron, Cfg.ORE_IRON_TARGET],
			"ok": sim.stone >= Cfg.ORE_STONE_TARGET and sim.iron >= Cfg.ORE_IRON_TARGET})
		var avg = sim.avg_hunger()
		reqs.append({"text": "平均饥饿不超过 %d（当前 %d）" % [int(Cfg.ERA3_HUNGER_LIMIT), int(round(avg))], "ok": avg <= Cfg.ERA3_HUNGER_LIMIT + 0.0001})
		reqs.append({"text": "第 4 天或之后（第 %d 天）" % sim.day, "ok": sim.day >= 4})
	return reqs


static func can_advance_era(sim) -> bool:
	if sim.era >= 3:
		return false
	for req in get_era_requirements(sim, sim.era + 1):
		if not bool(req["ok"]):
			return false
	return true


static func advance_era(sim) -> bool:
	if not can_advance_era(sim):
		return false
	sim.era += 1
	Events.log(sim, "进入了%s！" % String(Content.ERA_NAMES[sim.era]), "nature")
	sim.pending_toasts.append({"text": "时代推进：" + String(Content.ERA_NAMES[sim.era]) + "！", "tone": "good"})
	return true
