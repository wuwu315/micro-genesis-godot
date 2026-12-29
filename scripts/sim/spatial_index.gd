extends RefCounted
## P0-World A6：空间哈希（个体邻域/最近查询）。
##
## 这是只读的派生索引：不拥有个体、不改变 AI 规则；rebuild 后可按矩形/半径
## 查询真实 persons。碰撞/占位仍由 house_map/structure_map/site_map 提供
## O(1) 查询。legacy v1 不依赖本模块；大世界测试/基准与 P1 交互可直接使用。

const Cfg = preload("res://scripts/sim/constants.gd")
const CELL := 8


static func cell_cols(sim) -> int:
	return int(ceil(float(sim.cols) / float(CELL)))


static func _cell_key(cx: int, cy: int, cc: int) -> int:
	return cy * cc + cx


static func _cell_of(sim, x: int, y: int) -> Vector2i:
	return Vector2i(int(x / CELL), int(y / CELL))


## 重建个体空间桶。O(persons)；不修改个体状态。返回统计。
static func rebuild(sim) -> Dictionary:
	var cc: int = cell_cols(sim)
	var buckets: Dictionary = {}
	var tiles: Dictionary = {}
	for p in sim.persons:
		if not p.alive:
			continue
		var pt: Vector2i = sim.person_tile(p)
		var c: Vector2i = _cell_of(sim, pt.x, pt.y)
		var key: int = _cell_key(c.x, c.y, cc)
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(int(p.id))
		var tk: int = pt.y * int(sim.cols) + pt.x
		if not tiles.has(tk):
			tiles[tk] = []
		(tiles[tk] as Array).append(int(p.id))
	sim._spatial_person_buckets = buckets
	sim._spatial_tile_persons = tiles
	sim._spatial_cell_cols = cc
	sim._spatial_ready = true
	return {"buckets": buckets.size(), "persons": sim.persons.size()}


static func _ensure(sim) -> void:
	if not sim._spatial_ready:
		rebuild(sim)


static func query_rect(sim, x0: int, y0: int, x1: int, y1: int, ignore_id: int = -1) -> Array:
	_ensure(sim)
	var out: Array = []
	if x1 < x0 or y1 < y0:
		return out
	var cc: int = int(sim._spatial_cell_cols)
	var c0: Vector2i = _cell_of(sim, x0, y0)
	var c1: Vector2i = _cell_of(sim, x1, y1)
	var seen: Dictionary = {}
	for cy in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var arr: Variant = sim._spatial_person_buckets.get(_cell_key(cx, cy, cc), null)
			if arr == null:
				continue
			for pid in arr:
				if seen.has(pid) or int(pid) == ignore_id:
					continue
				seen[pid] = true
				var p = sim.person_by_id.get(int(pid))
				if p == null or not p.alive:
					continue
				var pt: Vector2i = sim.person_tile(p)
				if pt.x >= x0 and pt.x <= x1 and pt.y >= y0 and pt.y <= y1:
					out.append(p)
	return out


static func query_radius(sim, cx: int, cy: int, radius: int, ignore_id: int = -1) -> Array:
	_ensure(sim)
	var out: Array = []
	var r2: int = radius * radius
	var seen: Dictionary = {}
	var cc: int = int(sim._spatial_cell_cols)
	var c0: Vector2i = _cell_of(sim, cx - radius, cy - radius)
	var c1: Vector2i = _cell_of(sim, cx + radius, cy + radius)
	for bcy in range(c0.y, c1.y + 1):
		for bcx in range(c0.x, c1.x + 1):
			var arr: Variant = sim._spatial_person_buckets.get(_cell_key(bcx, bcy, cc), null)
			if arr == null:
				continue
			for pid in arr:
				if seen.has(pid) or int(pid) == ignore_id:
					continue
				seen[pid] = true
				var p = sim.person_by_id.get(int(pid))
				if p == null or not p.alive:
					continue
				var pt: Vector2i = sim.person_tile(p)
				var dx: int = pt.x - cx
				var dy: int = pt.y - cy
				if dx * dx + dy * dy <= r2:
					out.append(p)
	return out


## 最近个体（按切比雪夫距离优先、再按 id）；radius 为最大格距。
static func nearest_person(sim, cx: int, cy: int, radius: int = 8, ignore_id: int = -1):
	_ensure(sim)
	var best = null
	var best_d: int = 0x3fffffff
	var cc: int = int(sim._spatial_cell_cols)
	var c0: Vector2i = _cell_of(sim, cx - radius, cy - radius)
	var c1: Vector2i = _cell_of(sim, cx + radius, cy + radius)
	var seen: Dictionary = {}
	for bcy in range(c0.y, c1.y + 1):
		for bcx in range(c0.x, c1.x + 1):
			var arr: Variant = sim._spatial_person_buckets.get(_cell_key(bcx, bcy, cc), null)
			if arr == null:
				continue
			for pid in arr:
				if seen.has(pid) or int(pid) == ignore_id:
					continue
				seen[pid] = true
				var p = sim.person_by_id.get(int(pid))
				if p == null or not p.alive:
					continue
				var pt: Vector2i = sim.person_tile(p)
				var d: int = maxi(absi(pt.x - cx), absi(pt.y - cy))
				if d > radius:
					continue
				if d < best_d or (d == best_d and (best == null or int(p.id) < int(best.id))):
					best_d = d
					best = p
	return best


static func stats(sim) -> Dictionary:
	return {
		"ready": bool(sim._spatial_ready),
		"cell_size": CELL,
		"cell_cols": int(sim._spatial_cell_cols),
		"buckets": sim._spatial_person_buckets.size(),
		"persons": sim.persons.size(),
	}


## 精确到格的个体查询（大世界 person_at_tile 使用；索引由 dispatch 每周期刷新）。
static func person_at_tile(sim, x: int, y: int, ignore_id: int = -1):
	_ensure(sim)
	if x < 0 or y < 0 or x >= int(sim.cols) or y >= int(sim.rows):
		return null
	var tk: int = y * int(sim.cols) + x
	var arr: Variant = sim._spatial_tile_persons.get(tk, null)
	if arr == null:
		return null
	for pid in arr:
		if int(pid) == ignore_id:
			continue
		var p = sim.person_by_id.get(int(pid))
		if p != null and p.alive:
			return p
	return null
