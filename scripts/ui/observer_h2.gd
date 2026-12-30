extends RefCounted
## P1-Observer H2 深化：生态（演替阶段/水分/土壤/肥力/承载/鱼/羊）与
## 种族 / 职业 / 家庭（户）地图模式。
##
## 通过 ObserverUI.register_mode() 注册；颜色回调只读本模块的低频缓存
## （整图数组 1s TTL、人员派生 1s TTL），不在逐格循环里调用重型只读门面、
## 不直接读取 sim.ecology_state / sim.population_state 内部结构。
## 只读：不写 sim/save；UI 状态不入档。

const Content = preload("res://scripts/sim/content_registry.gd")

const TILE := 20.0
const DATA_TTL_MS := 1000
const PEOPLE_TTL_MS := 1000
const LEGEND_TTL_MS := 1000

const DARK := Color(0.05, 0.08, 0.13, 0.55)
const STAGE_NAMES := {
	"bare": "裸地", "grassland": "草地", "shrubland": "灌丛", "forest": "森林",
	"wetland": "湿地", "water": "水域", "alpine": "高山",
}
const STAGE_COLORS := {
	"bare": Color("#8a8172"), "grassland": Color("#86c95c"), "shrubland": Color("#a9b45f"),
	"forest": Color("#2f8a52"), "wetland": Color("#4f9a84"), "water": Color("#3b8fe6"),
	"alpine": Color("#9aa3b5"),
}
const RACE_NAMES := {"human": "人类", "fairy": "妖精", "orc": "兽人"}
const RACE_FALLBACK_COLORS := {"human": Color("#d64b3f"), "fairy": Color("#8e5ad6"), "orc": Color("#4b9c4b")}
const JOB_COLORS := {
	"woodcutter": Color("#c98a4b"), "carpenter": Color("#e0b25a"), "toolmaker": Color("#9aa7b8"),
	"fisher": Color("#4fa3d9"), "hunter": Color("#b4623f"), "herder": Color("#c7d39a"),
	"cook": Color("#ffb347"), "scholar": Color("#b99cff"), "forager": Color("#8fd16a"),
	"": Color("#56606f"),
}
const JOB_SHORT := {
	"woodcutter": "伐木", "carpenter": "木匠", "toolmaker": "工具", "fisher": "渔夫",
	"hunter": "猎人", "herder": "牧人", "cook": "厨师", "scholar": "学者", "forager": "采集",
	"": "待业",
}
const RAMP_MOISTURE := [Color("#d9b36c"), Color("#9fd0c9"), Color("#3b8fe6"), Color("#1f4f8a")]
const RAMP_SOIL := [Color("#3b2f24"), Color("#7c5b3f"), Color("#c9a66b")]
const RAMP_FERTILITY := [Color("#3a2f22"), Color("#7fae4f"), Color("#e8d36a")]
const RAMP_CARRY := [Color("#14324f"), Color("#2b7aa8"), Color("#4fc3a1"), Color("#ffd166")]
const RAMP_FISH := [Color("#14324f"), Color("#3b8fe6"), Color("#7fe3ff")]
const RAMP_SHEEP := [Color("#26331f"), Color("#6f9c4b"), Color("#ffd166")]
const RAMP_HOUSEHOLD := [Color(0.05, 0.08, 0.13, 0.55), Color("#3a6f8a"), Color("#ffd166"), Color("#ff7a4d")]

const MODE_META: Array = [
	{"id": "eco_stage", "label": "生态·阶段", "kind": "stage"},
	{"id": "eco_moisture", "label": "生态·水分", "kind": "moisture"},
	{"id": "eco_soil", "label": "生态·土壤", "kind": "soil"},
	{"id": "eco_fertility", "label": "生态·肥力", "kind": "fertility"},
	{"id": "eco_carrying", "label": "生态·承载", "kind": "carrying"},
	{"id": "eco_fish", "label": "生态·鱼群", "kind": "fish"},
	{"id": "eco_sheep", "label": "生态·羊群", "kind": "sheep"},
	{"id": "race", "label": "种族", "kind": "race"},
	{"id": "job", "label": "职业", "kind": "job"},
	{"id": "household", "label": "家庭·户", "kind": "household"},
]

var _eco: Dictionary = {}
var _people: Dictionary = {}
var _legend_ms: int = 0


func mode_ids() -> Array:
	var out: Array = []
	for m in MODE_META:
		out.append(String(m["id"]))
	return out


func mode_label(id: String) -> String:
	for m in MODE_META:
		if String(m["id"]) == id:
			return String(m["label"])
	return id


func setup(obs) -> void:
	for m in MODE_META:
		var id := String(m["id"])
		obs.register_mode(id, String(m["label"]), Callable(self, "color_tile").bind(id), [])


## 世界重建/切换时清空缓存（下一次读取重新拉取）。
func reset() -> void:
	_eco.clear()
	_people.clear()
	_legend_ms = 0


# ------------------------------------------------------------
# 颜色回调（ObserverUI 逐格调用；只读缓存）
# ------------------------------------------------------------

func color_tile(sim, x: int, y: int, mode_id: String) -> Color:
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	var idx: int = y * cols + x
	if x < 0 or y < 0 or x >= cols or y >= rows:
		return Color(0, 0, 0, 0)
	match mode_id:
		"eco_stage":
			var a: Array = _eco_get(sim, "stage")["data"]
			if idx < a.size():
				var sid := _stage_id(int(a[idx]))
				var c: Color = STAGE_COLORS.get(sid, Color("#7a8899"))
				c.a = 0.88
				return c
			return Color(0.04, 0.07, 0.12, 0.6)
		"eco_moisture":
			return _ramp_col(_eco_get(sim, "moisture"), idx, RAMP_MOISTURE, 1.0)
		"eco_soil":
			return _ramp_col(_eco_get(sim, "soil"), idx, RAMP_SOIL, 1.0)
		"eco_fertility":
			return _ramp_col(_eco_get(sim, "fertility"), idx, RAMP_FERTILITY, 1.0)
		"eco_carrying":
			var ec: Dictionary = _eco_get(sim, "carrying")
			return _ramp_col(ec, idx, RAMP_CARRY, maxf(0.0001, float(ec["max"])))
		"eco_fish":
			if sim.world[y][x].terrain != "water":
				return Color(0.04, 0.07, 0.11, 0.58)
			var ef: Dictionary = _eco_get(sim, "fish")
			return _ramp_col(ef, idx, RAMP_FISH, maxf(0.0001, float(ef["max"])))
		"eco_sheep":
			if sim.world[y][x].terrain == "water":
				return Color(0.04, 0.07, 0.11, 0.58)
			var es: Dictionary = _eco_get(sim, "sheep")
			return _ramp_col(es, idx, RAMP_SHEEP, maxf(0.0001, float(es["max"])))
		"race", "job", "household":
			_ensure_people(sim, mode_id)
			var pc: Array = _people[mode_id]["colors"]
			if idx < pc.size():
				return pc[idx]
			return DARK
	return DARK


func _stage_id(st: int) -> String:
	var order: Array = Content.ECOLOGY_STAGE_ORDER
	if st >= 0 and st < order.size():
		return String(order[st])
	return ""


func _ramp_col(entry: Dictionary, idx: int, ramp: Array, denom: float) -> Color:
	var arr: Array = entry["data"]
	if idx >= arr.size() or arr.is_empty():
		return Color(0.04, 0.07, 0.12, 0.6)
	var t: float = clampf(float(arr[idx]) / maxf(0.000001, denom), 0.0, 1.0)
	var c: Color = _ramp(t, ramp)
	c.a = 0.9
	return c


func _ramp(t: float, stops: Array) -> Color:
	var n: int = stops.size()
	if n <= 0:
		return Color("#7a8899")
	if n == 1:
		return stops[0]
	var v: float = clampf(t, 0.0, 1.0) * float(n - 1)
	var i: int = mini(int(floor(v)), n - 2)
	return (stops[i] as Color).lerp(stops[i + 1], v - float(i))


# ------------------------------------------------------------
# 数据缓存（低频）
# ------------------------------------------------------------

func _eco_get(sim, kind: String) -> Dictionary:
	var now: int = Time.get_ticks_msec()
	var rev: int = int(sim.terrain_rev)
	var e = _eco.get(kind, null)
	if e == null or int(e["rev"]) != rev or now - int(e["t"]) >= DATA_TTL_MS:
		var arr: Array = sim.ecology_map_data(kind)
		var mx := 0.0
		if kind == "carrying" or kind == "fish" or kind == "sheep":
			for v in arr:
				if float(v) > mx:
					mx = float(v)
		e = {"data": arr, "max": mx, "t": now, "rev": rev}
		_eco[kind] = e
	return e


func _ensure_people(sim, kind: String) -> void:
	var now: int = Time.get_ticks_msec()
	var rev: int = int(sim.terrain_rev)
	var e = _people.get(kind, null)
	if e != null and int(e["rev"]) == rev and now - int(e["t"]) < PEOPLE_TTL_MS:
		return
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	var n: int = cols * rows
	match kind:
		"race":
			_build_race(sim, n, cols, rows, now, rev)
		"job":
			_build_job(sim, n, cols, rows, now, rev)
		_:
			_build_household(sim, n, cols, rows, now, rev)


func _tile_idx(p, cols: int, rows: int) -> int:
	var tx: int = clampi(int(floor(p.px / TILE)), 0, cols - 1)
	var ty: int = clampi(int(floor(p.py / TILE)), 0, rows - 1)
	return ty * cols + tx


func _build_race(sim, n: int, cols: int, rows: int, now: int, rev: int) -> void:
	var order: Array = []
	var colors: Array = []
	for rid in Content.RACE_ORDER:
		order.append(String(rid))
		colors.append(Color(String(sim.race_color(String(rid)))))
	var k: int = maxi(1, order.size())
	var sums := PackedFloat32Array()
	sums.resize(n * k)
	sums.fill(0.0)
	var counts := {}
	for rid2 in order:
		counts[rid2] = 0
	for p in sim.persons:
		if not p.alive:
			continue
		var ri: int = order.find(String(p.race_id))
		if ri < 0:
			continue
		var idx: int = _tile_idx(p, cols, rows)
		sums[idx * k + ri] = sums[idx * k + ri] + 1.0
		counts[String(p.race_id)] = int(counts.get(String(p.race_id), 0)) + 1
	var out: Array = []
	out.resize(n)
	for i in range(n):
		var col := Color(0, 0, 0, 0)
		var tot := 0.0
		for c in range(k):
			var w: float = sums[i * k + c]
			if w > 0.0:
				var rc: Color = colors[c]
				col.r += rc.r * w
				col.g += rc.g * w
				col.b += rc.b * w
				tot += w
		if tot <= 0.0:
			out[i] = DARK
		else:
			col.r /= tot
			col.g /= tot
			col.b /= tot
			col.a = 0.92
			out[i] = col
	_people["race"] = {"colors": out, "counts": counts, "order": order, "colors_by_id": colors, "t": now, "rev": rev}


func _build_job(sim, n: int, cols: int, rows: int, now: int, rev: int) -> void:
	var order: Array = []
	for jid in Content.pop_job_order():
		order.append(String(jid))
	order.append("")
	var k: int = order.size()
	var colors: Array = []
	for jid2 in order:
		colors.append(JOB_COLORS.get(String(jid2), Color("#7a8899")))
	var sums := PackedFloat32Array()
	sums.resize(n * k)
	sums.fill(0.0)
	var counts := {}
	for jid3 in order:
		counts[String(jid3)] = 0
	for p in sim.persons:
		if not p.alive:
			continue
		var jid4: String = String(p.profession)
		var ji: int = order.find(jid4)
		if ji < 0:
			ji = k - 1
		var idx: int = _tile_idx(p, cols, rows)
		sums[idx * k + ji] = sums[idx * k + ji] + 1.0
		counts[jid4] = int(counts.get(jid4, 0)) + 1
	var out: Array = []
	out.resize(n)
	for i in range(n):
		var col := Color(0, 0, 0, 0)
		var tot := 0.0
		for c in range(k):
			var w: float = sums[i * k + c]
			if w > 0.0:
				var jc: Color = colors[c]
				col.r += jc.r * w
				col.g += jc.g * w
				col.b += jc.b * w
				tot += w
		if tot <= 0.0:
			out[i] = DARK
		else:
			col.r /= tot
			col.g /= tot
			col.b /= tot
			col.a = 0.92
			out[i] = col
	_people["job"] = {"colors": out, "counts": counts, "order": order, "colors_by_id": colors, "t": now, "rev": rev}


func _build_household(sim, n: int, cols: int, rows: int, now: int, rev: int) -> void:
	var sets := {}
	for p in sim.persons:
		if not p.alive:
			continue
		var hid: int = int(p.household_id)
		if hid <= 0:
			continue
		var idx: int = _tile_idx(p, cols, rows)
		if not sets.has(idx):
			sets[idx] = {}
		sets[idx][hid] = true
	var out: Array = []
	out.resize(n)
	for i in range(n):
		var cnt: int = (sets[i] as Dictionary).size() if sets.has(i) else 0
		out[i] = RAMP_HOUSEHOLD[clampi(cnt, 0, 3)]
	_people["household"] = {"colors": out, "t": now, "rev": rev}


# ------------------------------------------------------------
# 图例（1s 更新；随数据计数变化）
# ------------------------------------------------------------

func tick(sim, obs) -> void:
	if sim == null or obs == null or not sim.is_big_world():
		return
	var now: int = Time.get_ticks_msec()
	if now - _legend_ms < LEGEND_TTL_MS:
		return
	_legend_ms = now
	update_legend(sim, obs)


func update_legend(sim, obs) -> void:
	if sim == null or obs == null:
		return
	var id: String = String(obs.mode)
	var meta: Dictionary = _meta_for(id)
	if meta.is_empty():
		return
	var legend: Array = _legend_for(sim, id)
	obs.register_mode(id, String(meta["label"]), Callable(self, "color_tile").bind(id), legend)


func _meta_for(id: String) -> Dictionary:
	for m in MODE_META:
		if String(m["id"]) == id:
			return m
	return {}


func _legend_for(sim, id: String) -> Array:
	match id:
		"eco_stage":
			var arr: Array = _eco_get(sim, "stage")["data"]
			var counts := {}
			for v in arr:
				var sid := _stage_id(int(v))
				counts[sid] = int(counts.get(sid, 0)) + 1
			var out: Array = []
			for st in Content.ECOLOGY_STAGE_ORDER:
				var s := String(st)
				out.append({"label": "%s %d" % [STAGE_NAMES.get(s, s), int(counts.get(s, 0))], "color": STAGE_COLORS.get(s, Color("#7a8899"))})
			return out
		"eco_moisture":
			return [
				{"label": "干 0.0", "color": RAMP_MOISTURE[0]},
				{"label": "适中", "color": RAMP_MOISTURE[2]},
				{"label": "湿 1.0", "color": RAMP_MOISTURE[3]},
			]
		"eco_soil":
			return [
				{"label": "贫瘠 0.0", "color": RAMP_SOIL[0]},
				{"label": "中等", "color": RAMP_SOIL[1]},
				{"label": "肥沃 1.0", "color": RAMP_SOIL[2]},
			]
		"eco_fertility":
			return [
				{"label": "低 0.0", "color": RAMP_FERTILITY[0]},
				{"label": "中等", "color": RAMP_FERTILITY[1]},
				{"label": "高 1.0", "color": RAMP_FERTILITY[2]},
			]
		"eco_carrying":
			var ec: Dictionary = _eco_get(sim, "carrying")
			return [
				{"label": "承载低", "color": RAMP_CARRY[0]},
				{"label": "中", "color": RAMP_CARRY[2]},
				{"label": "高（峰值 %.1f）" % float(ec["max"]), "color": RAMP_CARRY[3]},
			]
		"eco_fish":
			return [
				{"label": "鱼少", "color": RAMP_FISH[0]},
				{"label": "鱼多", "color": RAMP_FISH[2]},
				{"label": "区域级（按格复制）", "color": Color(0, 0, 0, 0)},
			]
		"eco_sheep":
			return [
				{"label": "羊少", "color": RAMP_SHEEP[0]},
				{"label": "羊多", "color": RAMP_SHEEP[2]},
				{"label": "区域级（野+家）", "color": Color(0, 0, 0, 0)},
			]
		"race":
			_ensure_people(sim, "race")
			var e: Dictionary = _people["race"]
			var out2: Array = []
			var order: Array = e["order"]
			var cols: Array = e["colors_by_id"]
			for i in range(order.size()):
				var rid := String(order[i])
				out2.append({"label": "%s %d" % [RACE_NAMES.get(rid, rid), int(e["counts"].get(rid, 0))], "color": cols[i]})
			out2.append({"label": "无人格", "color": DARK})
			return out2
		"job":
			_ensure_people(sim, "job")
			var ej: Dictionary = _people["job"]
			var out3: Array = []
			for jid in Content.pop_job_order():
				var j := String(jid)
				out3.append({"label": JOB_SHORT.get(j, j), "color": JOB_COLORS.get(j, Color("#7a8899"))})
			return out3
		"household":
			return [
				{"label": "1 户/格", "color": RAMP_HOUSEHOLD[1]},
				{"label": "2 户/格", "color": RAMP_HOUSEHOLD[2]},
				{"label": "3+ 户/格", "color": RAMP_HOUSEHOLD[3]},
			]
	return []
