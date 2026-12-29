extends RefCounted
## P0-World A5：区域容器（6 区，3×2）与全图个体分区。
##
## 区域是空间/调度单位，不复制个体：persons 仍是 Sim 上的真实实体，
## 区域只提供矩形/邻接/归属与每步调度分区。legacy v1 不使用本模块。

const Content = preload("res://scripts/sim/content_registry.gd")
const Cfg = preload("res://scripts/sim/constants.gd")


static func grid_cols() -> int:
	return int(Content.REGION_GRID.get("cols", 3))


static func grid_rows() -> int:
	return int(Content.REGION_GRID.get("rows", 2))


static func region_count() -> int:
	return Content.REGION_ORDER.size()


static func region_keys() -> Array:
	return Content.REGION_ORDER.duplicate()


## 依据世界尺寸与 regions.json 建立 6 个区域矩形、tile→region 查表与邻接表。
static func build_layout(sim) -> void:
	var gc: int = grid_cols()
	var gr: int = grid_rows()
	var rw: int = int(sim.cols / gc)
	var rh: int = int(sim.rows / gr)
	sim.regions = []
	var order: Array = Content.REGION_ORDER
	for idx in range(order.size()):
		var key: String = String(order[idx])
		var def: Dictionary = Content.region_def(key)
		var gx: int = int(def.get("gx", idx % gc))
		var gy: int = int(def.get("gy", idx / gc))
		var x0: int = gx * rw
		var y0: int = gy * rh
		var w: int = rw
		var h: int = rh
		if gx == gc - 1:
			w = int(sim.cols) - x0
		if gy == gr - 1:
			h = int(sim.rows) - y0
		sim.regions.append({
			"id": idx,
			"key": key,
			"name": String(def.get("name", key)),
			"gx": gx,
			"gy": gy,
			"x0": x0,
			"y0": y0,
			"x1": x0 + w - 1,
			"y1": y0 + h - 1,
			"w": w,
			"h": h,
			"theme": String(def.get("theme", "")),
			"adjacent": [],
		})
	# 邻接：网格坐标曼哈顿距离为 1。
	for i in range(sim.regions.size()):
		var a: Dictionary = sim.regions[i]
		for j in range(sim.regions.size()):
			if i == j:
				continue
			var b: Dictionary = sim.regions[j]
			var dx: int = absi(int(a["gx"]) - int(b["gx"]))
			var dy: int = absi(int(a["gy"]) - int(b["gy"]))
			if dx + dy == 1:
				(a["adjacent"] as Array).append(j)
	sim.region_of_tile = PackedInt32Array()
	sim.region_of_tile.resize(int(sim.cols) * int(sim.rows))
	sim.region_of_tile.fill(-1)
	for i in range(sim.regions.size()):
		var r: Dictionary = sim.regions[i]
		for y in range(int(r["y0"]), int(r["y1"]) + 1):
			for x in range(int(r["x0"]), int(r["x1"]) + 1):
				sim.region_of_tile[y * int(sim.cols) + x] = i
	sim._region_tick_lists = []
	for i in range(sim.regions.size()):
		sim._region_tick_lists.append([])
	sim._region_step_counts = PackedInt32Array()
	sim._region_step_counts.resize(sim.regions.size())
	sim._region_step_counts.fill(0)


static func region_at_tile(sim, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= int(sim.cols) or y >= int(sim.rows):
		return -1
	if sim.region_of_tile.size() != int(sim.cols) * int(sim.rows):
		return -1
	return sim.region_of_tile[y * int(sim.cols) + x]


static func region_at_point(sim, px: float, py: float) -> int:
	return region_at_tile(sim, int(floor(px / float(Cfg.TILE))), int(floor(py / float(Cfg.TILE))))


static func region_of_person(sim, p) -> int:
	var pt: Vector2i = sim.person_tile(p)
	return region_at_tile(sim, pt.x, pt.y)


static func region_rect(sim, idx: int) -> Dictionary:
	if idx < 0 or idx >= sim.regions.size():
		return {}
	return sim.regions[idx]


static func region_center_tile(sim, idx: int) -> Vector2i:
	if idx < 0 or idx >= sim.regions.size():
		return Vector2i(-1, -1)
	var r: Dictionary = sim.regions[idx]
	return Vector2i(int(r["x0"]) + int(r["w"]) / 2, int(r["y0"]) + int(r["h"]) / 2)


static func region_adjacency(sim) -> Array:
	var out: Array = []
	for r in sim.regions:
		out.append((r["adjacent"] as Array).duplicate())
	return out


## 区域图最短路（相邻区域边权为 1）；返回区域索引数组，含起点/终点；不可达返回 []。
static func region_path(sim, from_idx: int, to_idx: int) -> Array:
	if from_idx < 0 or to_idx < 0 or from_idx >= sim.regions.size() or to_idx >= sim.regions.size():
		return []
	if from_idx == to_idx:
		return [from_idx]
	var prev: Array = []
	prev.resize(sim.regions.size())
	prev.fill(-1)
	var queue: Array = [from_idx]
	prev[from_idx] = from_idx
	var head: int = 0
	while head < queue.size():
		var cur: int = int(queue[head])
		head += 1
		if cur == to_idx:
			break
		for nb in sim.regions[cur]["adjacent"]:
			if prev[int(nb)] == -1:
				prev[int(nb)] = cur
				queue.append(int(nb))
	if prev[to_idx] == -1:
		return []
	var path: Array = []
	var at: int = to_idx
	while at != from_idx:
		path.append(at)
		at = int(prev[at])
	path.append(from_idx)
	path.reverse()
	return path


## 每步个体调度前置：按个体当前所在格做区域分区快照。
## 之后各 region.<key>.population 系统只处理本区列表；列表中的个体即使本步
## 跨区也仍被更新一次，下一步快照重新归属，保证不遗漏、不重复。
static func dispatch_population(sim, _dt: float) -> void:
	var lists: Array = []
	for i in range(sim.regions.size()):
		lists.append([])
	for p in sim.persons:
		if not p.alive:
			continue
		var ridx: int = region_of_person(sim, p)
		if ridx >= 0:
			(lists[ridx] as Array).append(p)
	sim._region_tick_lists = lists


static func tick_region_population(sim, idx: int, dt: float) -> void:
	if idx < 0 or idx >= sim.regions.size():
		return
	if idx >= sim._region_tick_lists.size():
		return
	var list: Array = sim._region_tick_lists[idx]
	for p in list:
		if p.alive:
			sim._update_person(p, dt)
			if sim._track_person_ticks:
				sim._region_person_ticks[int(p.id)] = int(sim._region_person_ticks.get(int(p.id), 0)) + 1
	if idx < sim._region_step_counts.size():
		sim._region_step_counts[idx] = int(sim._region_step_counts[idx]) + 1


static func population_in_region(sim, idx: int) -> Array:
	var out: Array = []
	for p in sim.persons:
		if p.alive and region_of_person(sim, p) == idx:
			out.append(p)
	return out


## 统计：区域内个体/存活数、区域矩形与邻接。
static func summary(sim) -> Array:
	var out: Array = []
	for i in range(sim.regions.size()):
		var r: Dictionary = sim.regions[i]
		out.append({
			"id": i,
			"key": r["key"],
			"name": r["name"],
			"rect": [int(r["x0"]), int(r["y0"]), int(r["w"]), int(r["h"])],
			"adjacent": (r["adjacent"] as Array).duplicate(),
			"population": population_in_region(sim, i).size(),
			"step_count": int(sim._region_step_counts[i]) if i < sim._region_step_counts.size() else 0,
		})
	return out
