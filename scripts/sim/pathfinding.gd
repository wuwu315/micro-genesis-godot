extends RefCounted
## 寻路模块：加权 A*/Dijkstra（草地/森林 1.0、山地 2.0）与路径推进。
##
## 由 Sim 门面调用；地图查询通过 sim.* 门面，不直接访问 Node/渲染。
## 后续 A6（空间索引/分层寻路）可在本模块之上扩展，不改变当前 API 语义。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const World = preload("res://scripts/sim/world.gd")
const Regions = preload("res://scripts/sim/regions.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site


static func _copy_path(sim, src: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(src)
	return out


static func _reconstruct_path(sim, prev: PackedInt32Array, start_idx: int, end_idx: int) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var cur = end_idx
	var guard = 0
	while cur != start_idx and cur >= 0 and guard < 5000:
		path.append(Vector2i(cur % sim.cols, int(cur / sim.cols)))
		cur = prev[cur]
		guard += 1
	path.reverse()
	return path


static func _heap_push(sim, nodes: Array, costs: Array, node: int, cost: int) -> void:
	nodes.append(node)
	costs.append(cost)
	var i = nodes.size() - 1
	while i > 0:
		var parent = (i - 1) / 2
		if int(costs[parent]) <= cost:
			break
		nodes[i] = nodes[parent]
		costs[i] = costs[parent]
		i = parent
	nodes[i] = node
	costs[i] = cost


static func _heap_pop(sim, nodes: Array, costs: Array) -> int:
	var n = nodes.size()
	var top: int = int(nodes[0])
	var last_node: int = int(nodes[n - 1])
	var last_cost: int = int(costs[n - 1])
	nodes.pop_back()
	costs.pop_back()
	if n > 1:
		var i = 0
		var size = nodes.size()
		while true:
			var left = i * 2 + 1
			if left >= size:
				break
			var right = left + 1
			var child = left
			if right < size and int(costs[right]) < int(costs[left]):
				child = right
			if int(costs[child]) >= last_cost:
				break
			nodes[i] = nodes[child]
			costs[i] = costs[child]
			i = child
		nodes[i] = last_node
		costs[i] = last_cost
	return top


## 寻路入口：可选的路径统计（I2 基准用；不影响模拟结果/存档）。
static func _bfs(sim, sx: int, sy: int, mode: int, gx: int = -1, gy: int = -1) -> Dictionary:
	if not sim._profile_paths:
		return _bfs_impl(sim, sx, sy, mode, gx, gy)
	var t0: int = Time.get_ticks_usec()
	var r: Dictionary = _bfs_impl(sim, sx, sy, mode, gx, gy)
	sim._path_calls = int(sim._path_calls) + 1
	sim._path_usec = int(sim._path_usec) + (Time.get_ticks_usec() - t0)
	return r


static func _bfs_impl(sim, sx: int, sy: int, mode: int, gx: int = -1, gy: int = -1) -> Dictionary:
	if not World._in_bounds(sim, sx, sy):
		return {}
	if mode == 0:
		if sx == gx and sy == gy:
			return {"x": gx, "y": gy, "path": []}
	elif mode == 1:
		if World.is_food_tile(sim, sx, sy):
			return {"x": sx, "y": sy, "path": []}
	else:
		if World.is_wood_tile(sim, sx, sy):
			return {"x": sx, "y": sy, "path": []}

	# 大世界：先走分区层级路径（同区搜索 → 区域图约束搜索），失败再退回全图 A*。
	# legacy v1 直接走原全图搜索，行为/结果保持不变。
	if sim.world_mode == "big" and sim.regions.size() > 0:
		var hr: Dictionary = _bfs_hierarchical(sim, sx, sy, mode, gx, gy)
		if not hr.is_empty():
			return hr
	return _search(sim, sx, sy, mode, gx, gy, {})


## 区域图约束的层级搜索：
##   - mode 0（指定目标）：同区只搜本区；跨区先由区域邻接图求区域序列，
##     只在这些区域内做加权 A*；失败由调用方退回全图 A* 保证可达性。
##   - mode 1/2（最近食物/木材）：先搜本区；找不到再退回全图搜索。
static func _bfs_hierarchical(sim, sx: int, sy: int, mode: int, gx: int, gy: int) -> Dictionary:
	var sr: int = Regions.region_at_tile(sim, sx, sy)
	if sr < 0:
		return {}
	if mode == 0:
		var tr: int = Regions.region_at_tile(sim, gx, gy)
		if tr < 0:
			return {}
		var allowed: Dictionary = {}
		if sr == tr:
			allowed[sr] = true
		else:
			var rp: Array = Regions.region_path(sim, sr, tr)
			if rp.is_empty():
				return {}
			for ridx in rp:
				allowed[int(ridx)] = true
		return _search(sim, sx, sy, mode, gx, gy, allowed)
	var local_allowed: Dictionary = {sr: true}
	return _search(sim, sx, sy, mode, gx, gy, local_allowed)


## 加权 A* 核心。allowed 为空表示全图；否则只扩展到 allowed 内的区域。
static func _search(sim, sx: int, sy: int, mode: int, gx: int, gy: int, allowed: Dictionary) -> Dictionary:
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	var total: int = cols * rows
	var start_idx: int = sy * cols + sx
	var dist = PackedInt32Array()
	dist.resize(total)
	dist.fill(0x3fffffff)
	var prev = PackedInt32Array()
	prev.resize(total)
	prev.fill(-1)
	var closed = PackedByteArray()
	closed.resize(total)
	closed.fill(0)
	var heap_nodes: Array = []
	var heap_costs: Array = []
	dist[start_idx] = 0
	var start_pri = 0
	if mode == 0:
		start_pri = (absi(sx - gx) + absi(sy - gy)) * 10
	_heap_push(sim, heap_nodes, heap_costs, start_idx, start_pri)

	while not heap_nodes.is_empty():
		var cur: int = _heap_pop(sim, heap_nodes, heap_costs)
		if closed[cur] != 0:
			continue
		closed[cur] = 1
		var cx = cur % cols
		var cy = int(cur / cols)
		var g = dist[cur]
		if mode == 0:
			if cx == gx and cy == gy:
				return {"x": cx, "y": cy, "path": _reconstruct_path(sim, prev, start_idx, cur)}
		elif mode == 1:
			if World.is_food_tile(sim, cx, cy):
				return {"x": cx, "y": cy, "path": _reconstruct_path(sim, prev, start_idx, cur)}
		else:
			if World.is_wood_tile(sim, cx, cy):
				return {"x": cx, "y": cy, "path": _reconstruct_path(sim, prev, start_idx, cur)}
		for d in Cfg.DIRS:
			var nx: int = cx + int(d[0])
			var ny: int = cy + int(d[1])
			if not World._in_bounds(sim, nx, ny):
				continue
			var ni = ny * cols + nx
			if closed[ni] != 0:
				continue
			if not allowed.is_empty():
				if ni >= sim.region_of_tile.size():
					continue
				if not allowed.has(sim.region_of_tile[ni]):
					continue
			if not World.can_walk(sim, nx, ny):
				continue
			var step: int
			if sim.world_mode == "big":
				step = int(round(World.walk_cost_at(sim, nx, ny) * 10.0))
			else:
				step = int(round(Content.terrain_walk_cost(String(sim.world[ny][nx].terrain)) * 10.0))
			var ng = g + step
			if ng >= dist[ni]:
				continue
			dist[ni] = ng
			prev[ni] = cur
			var pri = ng
			if mode == 0:
				pri += (absi(nx - gx) + absi(ny - gy)) * 10
			_heap_push(sim, heap_nodes, heap_costs, ni, pri)
	return {}


static func _find_food_path_for(sim, p: Person) -> Dictionary:
	var start = sim.person_tile(p)
	return _bfs(sim, start.x, start.y, 1)


static func _find_wood_path_for(sim, p: Person) -> Dictionary:
	var start = sim.person_tile(p)
	return _bfs(sim, start.x, start.y, 2)


static func advance_path(sim, p: Person, dt: float) -> String:
	var budget = Cfg.WALK_SPEED * dt
	# E2：P1-Pop 启用时按种族地形亲和缩放移动预算（legacy/P0 路径不变）。
	if sim.population_enabled:
		var here = sim.person_tile(p)
		if sim._in_bounds(here.x, here.y):
			budget *= sim.population_terrain_speed_mult(p, String(sim.world[here.y][here.x].terrain))
	var moved = 0.0

	while p.path.size() > 0:
		var nxt: Vector2i = p.path[0]
		if not World.can_walk(sim, nxt.x, nxt.y):
			p.path.clear()
			return "blocked"
		var tx = float(nxt.x) * Cfg.TILE + Cfg.TILE * 0.5
		var ty = float(nxt.y) * Cfg.TILE + Cfg.TILE * 0.5
		var dx = tx - p.px
		var dy = ty - p.py
		var dist = sqrt(dx * dx + dy * dy)
		# 山地：走 1 像素消耗 2 倍移动预算，实际速度约减半。
		var step_cost = World.walk_cost_at(sim, nxt.x, nxt.y)
		var eff = dist * step_cost
		if eff <= budget:
			p.px = tx
			p.py = ty
			budget -= eff
			moved += dist
			p.path.pop_front()
		else:
			var k = budget / maxf(0.001, eff)
			p.px += dx * k
			p.py += dy * k
			moved += dist * k
			budget = 0.0
			break

	if moved > 0.0:
		p.walk_phase += moved
	if p.path.size() > 0:
		return "moving"
	return "arrived"
