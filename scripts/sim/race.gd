extends RefCounted
## E1：种族数据模型（纯数据/查询；不实现任何种族行为）。
##
## 数据来自 data/races.json（经 Content 注册表加载/校验）。三族稳定 ID：
## human（人类，红）/ fairy（妖精，紫）/ orc（兽人，绿）。
## 字段是给 P1 E2（生理/技能差异生效）与 P2（种族科技/文化）调参的原型默认值，
## 标注“原型/待平衡”；P0-Data 只提供读取，不把这些数值接入 AI/生产/科技效果。

const Content = preload("res://scripts/sim/content_registry.gd")


class Race:
	var id: String = ""
	var name: String = ""
	var color: String = "#ffffff"
	var color_name: String = ""
	var description: String = ""
	var physiology: Dictionary = {}
	var skills: Dictionary = {}
	var tech_affinity: Dictionary = {}
	var ecology: Dictionary = {}
	var society: Dictionary = {}


## 把 Content 中的原始定义转成 Race 数据对象（深拷贝，避免外部修改注册表）。
static func from_def(id: String) -> Race:
	var d: Dictionary = Content.race_def(id)
	if d.is_empty():
		return null
	var r := Race.new()
	r.id = id
	r.name = String(d.get("name", id))
	r.color = String(d.get("color", "#ffffff"))
	r.color_name = String(d.get("color_name", ""))
	r.description = String(d.get("description", ""))
	r.physiology = (d.get("physiology", {}) as Dictionary).duplicate(true)
	r.skills = (d.get("skills", {}) as Dictionary).duplicate(true)
	r.tech_affinity = (d.get("tech_affinity", {}) as Dictionary).duplicate(true)
	r.ecology = (d.get("ecology", {}) as Dictionary).duplicate(true)
	r.society = (d.get("society", {}) as Dictionary).duplicate(true)
	return r


static func ids() -> Array:
	return Content.race_ids()


static func default_id() -> String:
	return Content.default_race_id()


static func has_race(id: String) -> bool:
	return Content.has_race(id)


static func name_of(id: String) -> String:
	return Content.race_name(id)


static func color_of(id: String) -> String:
	return Content.race_color(id)
