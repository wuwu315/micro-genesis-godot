extends RefCounted
## 世界模块：v1 默认地图生成、网格查询/占位、资源再生与神之手世界编辑。
##
## 由 Sim 门面调用；不依赖 Node/渲染/输入，不使用全局随机。
## 地图布局常量（WATER_BODIES / FOREST_BLOBS / ...）在 P0 仍由 Sim 持有，
## 后续 P0-World B1 大世界生成替换本模块的 v1 默认地图。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Economy = preload("res://scripts/sim/economy.gd")
const Technology = preload("res://scripts/sim/technology.gd")
const Events = preload("res://scripts/sim/events.gd")

const Tile = Entities.Tile
const Person = Entities.Person
const House = Entities.House
const Structure = Entities.Structure
const Site = Entities.Site


static func count_berries_now(sim) -> int:
	var sum = 0
	var world: Array = sim.world
	for y in range(sim.rows):
		for x in range(sim.cols):
			sum += world[y][x].berries
	return sum


static func recount_berries(sim) -> int:
	sim.total_berries = count_berries_now(sim)
	return sim.total_berries


static func _is_water_shape(sim, x: int, y: int) -> bool:
	var cx = float(x) + 0.5
	var cy = float(y) + 0.5
	var dmin = INF
	for b in sim.WATER_BODIES:
		var dx: float = (cx - float(b["cx"])) / float(b["rx"])
		var dy: float = (cy - float(b["cy"])) / float(b["ry"])
		var d: float = dx * dx + dy * dy
		if d < dmin:
			dmin = d
	var n1 = Hashing.hash01(x, y, 3)
	var n2 = Hashing.hash01(x, y, 4)
	return dmin < 0.84 or (dmin < 1.04 and n1 < 0.46) or (dmin < 1.24 and n2 < 0.10)


static func _is_forest_shape(sim, x: int, y: int) -> bool:
	var cx = float(x) + 0.5
	var cy = float(y) + 0.5
	for b in sim.FOREST_BLOBS:
		var dx: float = (cx - float(b["cx"])) / float(b["rx"])
		var dy: float = (cy - float(b["cy"])) / float(b["ry"])
		var d: float = dx * dx + dy * dy
		if d < 0.88 + (Hashing.hash01(x, y, 12) - 0.5) * 0.28:
			return true
		if d < 1.14 and Hashing.hash01(x, y, 13) < 0.20:
			return true
	return false


static func _is_in_meadow(sim, x: int, y: int) -> bool:
	return x >= int(sim.MEADOW["x0"]) and x <= int(sim.MEADOW["x1"]) and y >= int(sim.MEADOW["y0"]) and y <= int(sim.MEADOW["y1"])


static func _mountain_ridge_at(sim, x: int, y: int) -> int:
	var cx = float(x) + 0.5
	var cy = float(y) + 0.5
	for i in range(sim.MOUNTAIN_RIDGES.size()):
		var r: Dictionary = sim.MOUNTAIN_RIDGES[i]
		var dx: float = (cx - float(r["cx"])) / float(r["rx"])
		var dy: float = (cy - float(r["cy"])) / float(r["ry"])
		if dx * dx + dy * dy > 1.0:
			continue
		var pcy = int(round(float(r["cy"])))
		var pcx = int(round(float(r["cx"])))
		if String(r["pass"]) == "y" and (y == pcy or y == pcy - 1):
			continue
		if String(r["pass"]) == "x" and (x == pcx or x == pcx - 1):
			continue
		return i
	return -1


static func _generate_tiles(sim) -> void:
	sim.world = []
	for y in range(sim.rows):
		var row: Array = []
		for x in range(sim.cols):
			var tile = Tile.new()
			var water = _is_water_shape(sim, x, y)
			var ridge = -1 if water else _mountain_ridge_at(sim, x, y)
			if water:
				tile.terrain = "water"
			elif ridge >= 0:
				tile.terrain = "mountain"
				var rd: Dictionary = sim.MOUNTAIN_RIDGES[ridge]
				if Hashing.hash01(x, y, 41) < 0.62:
					tile.ore_kind = String(rd["ore"])
					tile.ore_cap = 4 + int(floor(Hashing.hash01(x, y, 42) * 3.0))
					tile.ore = tile.ore_cap
			elif not _is_in_meadow(sim, x, y) and _is_forest_shape(sim, x, y):
				tile.terrain = "forest"
			row.append(tile)
		sim.world.append(row)

	for y in range(sim.rows):
		for x in range(sim.cols):
			var t: Tile = sim.world[y][x]
			if t.terrain != "forest":
				continue
			t.wood_cap = Cfg.WOOD_PER_TREE
			t.wood_left = Cfg.WOOD_PER_TREE
			t.wood_regrow = 0.0
			if Hashing.hash01(x, y, 21) < 0.34:
				var cap = 2 if Hashing.hash01(x, y, 22) < 0.45 else 3
				t.berry_cap = cap
				t.berries = cap

	for b in sim.INITIAL_BUSHES:
		var bx: int = b[0]
		var by: int = b[1]
		var t2: Tile = sim.world[by][bx]
		t2.terrain = "grass"
		t2.bush = true
		t2.berry_cap = 3
		t2.berries = 3
		t2.regrow = 0.0


static func _strip_tile_to_grass(sim, t: Tile) -> void:
	if t.berries > 0:
		sim.total_berries -= t.berries
	t.terrain = "grass"
	t.berries = 0
	t.berry_cap = 0
	t.bush = false
	t.regrow = 0.0
	t.wood_left = 0
	t.wood_cap = 0
	t.wood_regrow = 0.0
	t.ore_kind = ""
	t.ore = 0
	t.ore_cap = 0


static func _in_bounds(sim, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < sim.cols and y < sim.rows


static func rebuild_occupancy(sim) -> void:
	sim.house_map = PackedInt32Array()
	sim.house_map.resize(sim.cols * sim.rows)
	sim.house_map.fill(0)
	sim.structure_map = PackedInt32Array()
	sim.structure_map.resize(sim.cols * sim.rows)
	sim.structure_map.fill(0)
	sim.site_map = PackedInt32Array()
	sim.site_map.resize(sim.cols * sim.rows)
	sim.site_map.fill(0)
	for h in sim.houses:
		for yy in range(h.hy, h.hy + 3):
			for xx in range(h.hx, h.hx + 3):
				if _in_bounds(sim, xx, yy):
					sim.house_map[yy * sim.cols + xx] = h.id
	for st in sim.structures:
		for yy in range(st.hy, st.hy + 3):
			for xx in range(st.hx, st.hx + 3):
				if _in_bounds(sim, xx, yy):
					sim.structure_map[yy * sim.cols + xx] = st.id
	for s in sim.sites:
		for yy in range(s.hy, s.hy + 3):
			for xx in range(s.hx, s.hx + 3):
				if _in_bounds(sim, xx, yy):
					sim.site_map[yy * sim.cols + xx] = s.id


static func can_walk(sim, x: int, y: int) -> bool:
	if not _in_bounds(sim, x, y):
		return false
	if sim.world[y][x].terrain == "water":
		return false
	var idx = y * sim.cols + x
	if sim.house_map[idx] != 0:
		return false
	if sim.structure_map[idx] != 0:
		return false
	if sim.site_map[idx] != 0:
		return false
	return true


static func is_porch_or_work(sim, x: int, y: int) -> bool:
	for h in sim.houses:
		if x == h.hx + 1 and y == h.hy + 3:
			return true
	for s in sim.sites:
		if x == s.hx + 1 and y == s.hy + 3:
			return true
	return false


static func is_terrain_tool(sim, tool: String) -> bool:
	return Content.TERRAIN_TOOLS.has(tool)


static func get_brush_tiles(sim, cx: int, cy: int, size: int) -> Array[Vector2i]:
	var off = int(size / 2)
	var out: Array[Vector2i] = []
	for dy in range(-off, off + 1):
		for dx in range(-off, off + 1):
			var x = cx + dx
			var y = cy + dy
			if _in_bounds(sim, x, y):
				out.append(Vector2i(x, y))
	return out


static func get_tile_info(sim, x: int, y: int) -> Dictionary:
	if not _in_bounds(sim, x, y):
		return {}
	var t: Tile = sim.world[y][x]
	return {
		"terrain": t.terrain,
		"berries": t.berries,
		"berry_cap": t.berry_cap,
		"bush": t.bush,
		"wood_left": t.wood_left,
		"wood_cap": t.wood_cap,
		"house_id": sim.house_map[y * sim.cols + x],
		"structure_id": sim.structure_map[y * sim.cols + x],
		"site_id": sim.site_map[y * sim.cols + x],
		"ore_kind": t.ore_kind,
		"ore": t.ore,
		"ore_cap": t.ore_cap
	}


static func is_food_tile(sim, x: int, y: int) -> bool:
	var world: Array = sim.world
	return _in_bounds(sim, x, y) and world[y][x].berries > 0


static func is_wood_tile(sim, x: int, y: int) -> bool:
	var world: Array = sim.world
	var t: Tile = world[y][x] if _in_bounds(sim, x, y) else null
	return t != null and t.terrain == "forest" and t.wood_left > 0


static func walk_cost_at(sim, x: int, y: int) -> float:
	if not _in_bounds(sim, x, y):
		return 999.0
	var world: Array = sim.world
	if sim.world_mode == "big" and y < sim.biome_map.size() and x < sim.biome_map[y].size():
		return Content.biome_walk_cost(String(sim.biome_map[y][x]))
	return Content.terrain_walk_cost(String(world[y][x].terrain))


static func regrow_berries(sim, dt: float) -> void:
	var world: Array = sim.world
	var regrow_at: float = Economy.berry_regrow_time(sim)
	for y in range(sim.rows):
		for x in range(sim.cols):
			var t: Tile = world[y][x]
			if t.berry_cap <= t.berries:
				if t.regrow != 0.0:
					t.regrow = 0.0
				continue
			t.regrow += dt
			if t.regrow >= regrow_at:
				var gain = mini(t.berry_cap - t.berries, int(floor(t.regrow / regrow_at)))
				t.regrow -= float(gain) * regrow_at
				t.berries += gain
				sim.total_berries += gain


static func regrow_wood(sim, dt: float) -> void:
	var world: Array = sim.world
	for y in range(sim.rows):
		for x in range(sim.cols):
			var t: Tile = world[y][x]
			if t.terrain != "forest" or t.wood_cap <= 0:
				t.wood_regrow = 0.0
				continue
			if t.wood_left >= t.wood_cap:
				t.wood_regrow = 0.0
				continue
			t.wood_regrow += dt
			if t.wood_regrow >= Cfg.WOOD_REGROW_TIME:
				var gain = mini(t.wood_cap - t.wood_left, int(floor(t.wood_regrow / Cfg.WOOD_REGROW_TIME)))
				t.wood_regrow -= float(gain) * Cfg.WOOD_REGROW_TIME
				t.wood_left += gain


static func _find_nearest_open_tile(sim, sx: int, sy: int) -> Vector2i:
	sx = clampi(sx, 0, sim.cols - 1)
	sy = clampi(sy, 0, sim.rows - 1)
	var total = sim.cols * sim.rows
	var visited = PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var queue = PackedInt32Array()
	queue.resize(total)
	var head = 0
	var tail = 0
	var start_idx = sy * sim.cols + sx
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1
	while head < tail:
		var cur = queue[head]
		head += 1
		var cx = cur % sim.cols
		var cy = int(cur / sim.cols)
		if can_walk(sim, cx, cy):
			return Vector2i(cx, cy)
		for d in Cfg.DIRS:
			var nx: int = cx + int(d[0])
			var ny: int = cy + int(d[1])
			if not _in_bounds(sim, nx, ny):
				continue
			var ni = ny * sim.cols + nx
			if visited[ni] == 1:
				continue
			visited[ni] = 1
			queue[tail] = ni
			tail += 1
	return Vector2i(-1, -1)


static func _find_nearest_free_tile(sim, cx: int, cy: int) -> Vector2i:
	var total = sim.cols * sim.rows
	var visited = PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var queue = PackedInt32Array()
	queue.resize(total)
	var head = 0
	var tail = 0
	var start_idx = cy * sim.cols + cx
	visited[start_idx] = 1
	queue[tail] = start_idx
	tail += 1
	while head < tail:
		var cur = queue[head]
		head += 1
		var x = cur % sim.cols
		var y = int(cur / sim.cols)
		if can_walk(sim, x, y) and sim.person_at_tile(x, y) == null:
			return Vector2i(x, y)
		for d in Cfg.DIRS:
			var nx: int = x + int(d[0])
			var ny: int = y + int(d[1])
			if not _in_bounds(sim, nx, ny):
				continue
			if not can_walk(sim, nx, ny):
				continue
			var ni = ny * sim.cols + nx
			if visited[ni] == 1:
				continue
			visited[ni] = 1
			queue[tail] = ni
			tail += 1
	return Vector2i(-1, -1)


static func paint_terrain_tiles(sim, tiles: Array, terrain: String) -> Dictionary:
	var result = {"changed": 0, "houses": 0, "storehouses": 0, "towers": 0, "mines": 0, "sites": 0, "drowned": 0, "ejects": 0}
	var changed: Array[Vector2i] = []
	var seen: Dictionary = {}

	for pos in tiles:
		var px: int = pos.x
		var py: int = pos.y
		if not _in_bounds(sim, px, py):
			continue
		var key = py * sim.cols + px
		if seen.has(key):
			continue
		seen[key] = true
		var t: Tile = sim.world[py][px]
		if t.terrain == terrain and not (terrain == "grass" and t.bush):
			continue
		changed.append(Vector2i(px, py))
	if changed.is_empty():
		return result

	result["changed"] = changed.size()
	var changed_keys: Dictionary = {}
	for pos in changed:
		changed_keys[pos.y * sim.cols + pos.x] = true

	var awake_before: Dictionary = {}
	for p in sim.persons:
		if not p.inside:
			awake_before[p.id] = p

	# 地块被改变或门廊被淹的房屋会被毁掉。
	var houses_to_destroy: Array[House] = []
	for h in sim.houses:
		var hit = false
		for yy in range(h.hy, h.hy + 3):
			for xx in range(h.hx, h.hx + 3):
				if changed_keys.has(yy * sim.cols + xx):
					hit = true
					break
			if hit:
				break
		if not hit and terrain == "water" and changed_keys.has((h.hy + 3) * sim.cols + (h.hx + 1)):
			hit = true
		if hit:
			houses_to_destroy.append(h)

	# 工地被改变或被淹没时取消。
	var sites_to_destroy: Array[Site] = []
	for s in sim.sites:
		var hit2 = false
		for yy in range(s.hy, s.hy + 3):
			for xx in range(s.hx, s.hx + 3):
				if changed_keys.has(yy * sim.cols + xx):
					hit2 = true
					break
			if hit2:
				break
		if not hit2 and terrain == "water" and changed_keys.has((s.hy + 3) * sim.cols + (s.hx + 1)):
			hit2 = true
		if hit2:
			sites_to_destroy.append(s)

	# 仓库 / 知识塔被改变时会倒塌。
	var structures_to_destroy: Array[Structure] = []
	for st in sim.structures:
		var hit3 = false
		for yy in range(st.hy, st.hy + 3):
			for xx in range(st.hx, st.hx + 3):
				if changed_keys.has(yy * sim.cols + xx):
					hit3 = true
					break
			if hit3:
				break
		if hit3:
			structures_to_destroy.append(st)

	var ejected: Array[Dictionary] = []

	# 先移除受影响的房屋
	for h in houses_to_destroy:
		sim.houses.erase(h)
		sim.house_by_id.erase(h.id)
		var owner: Person = sim.person_by_id.get(h.owner_id) if h.owner_id != -1 else null
		if owner != null:
			if owner.home_id == h.id:
				owner.home_id = -1
			if owner.inside:
				owner.inside = false
				owner.state = "idle"
				owner.path.clear()
				owner.food_target = Vector2i(-1, -1)
				owner.target_house_id = -1
				owner.think_timer = 0.0
				owner.idle_timer = 0.08
				ejected.append({"p": owner, "x": h.hx + 1, "y": h.hy + 3})
			elif owner.target_house_id == h.id:
				if owner.state == "goHome" or owner.state == "claimHouse":
					sim.reset_to_idle(owner, 0.05)
				else:
					owner.target_house_id = -1

	# 再移除受影响的工地
	for s in sites_to_destroy:
		sim.sites.erase(s)
		sim.site_by_id.erase(s.id)
		var owner2: Person = sim.person_by_id.get(s.owner_id)
		if owner2 != null and owner2.site_id == s.id:
			owner2.site_id = -1
			if owner2.state in ["goBuild", "build", "seekWood", "chopWood", "waitWood"]:
				sim.reset_to_idle(owner2, 0.05)

	for st in structures_to_destroy:
		sim.structures.erase(st)
		sim.structure_by_id.erase(st.id)

	var storehouses_destroyed = 0
	var towers_destroyed = 0
	var mines_destroyed = 0
	for st in structures_to_destroy:
		if st.kind == "tower":
			towers_destroyed += 1
		elif st.kind == "mine":
			mines_destroyed += 1
		else:
			storehouses_destroyed += 1

	var lost_stock_wood = 0
	if not structures_to_destroy.is_empty():
		var cap_after = Economy.wood_capacity(sim)
		if sim.wood > cap_after:
			lost_stock_wood = sim.wood - cap_after
			sim.wood = cap_after

	if not houses_to_destroy.is_empty() or not sites_to_destroy.is_empty() or not structures_to_destroy.is_empty():
		rebuild_occupancy(sim)

	# 写入新地形
	for pos in changed:
		var t2: Tile = sim.world[pos.y][pos.x]
		if t2.berries > 0:
			sim.total_berries = maxi(0, sim.total_berries - t2.berries)
		t2.terrain = terrain
		t2.berries = 0
		t2.berry_cap = 0
		t2.bush = false
		t2.regrow = 0.0
		t2.wood_left = 0
		t2.wood_cap = 0
		t2.wood_regrow = 0.0
		t2.ore_kind = ""
		t2.ore = 0
		t2.ore_cap = 0
		if terrain == "forest" and Hashing.hash01(pos.x, pos.y, 31) < 0.5:
			t2.berry_cap = 3
			t2.berries = 3
			sim.total_berries += 3
		if terrain == "forest":
			t2.wood_cap = Cfg.WOOD_PER_TREE
			t2.wood_left = Cfg.WOOD_PER_TREE
			t2.wood_regrow = 0.0
	rebuild_occupancy(sim)

	# 改变前站在地上、如今被水淹没的居民会被冲走。
	if terrain == "water":
		var victims: Array[Person] = []
		for p in sim.persons:
			if not p.alive or not awake_before.has(p.id):
				continue
			var pt = sim.person_tile(p)
			if changed_keys.has(pt.y * sim.cols + pt.x):
				victims.append(p)
		for p in victims:
			sim._kill_person(p, "drown")
			result["drowned"] = int(result["drowned"]) + 1

	sim.terrain_rev += 1

	# 原本在屋内睡觉、房屋被毁的屋主被移到最近的空地。
	for e in ejected:
		var p2: Person = e["p"]
		if not p2.alive:
			continue
		var spot = _find_nearest_open_tile(sim, int(e["x"]), int(e["y"]))
		if spot.x >= 0:
			p2.px = float(spot.x) * Cfg.TILE + Cfg.TILE * 0.5
			p2.py = float(spot.y) * Cfg.TILE + Cfg.TILE * 0.5
		else:
			p2.px = float(clampi(int(e["x"]), 0, sim.cols - 1)) * Cfg.TILE + Cfg.TILE * 0.5
			p2.py = float(clampi(int(e["y"]), 0, sim.rows - 1)) * Cfg.TILE + Cfg.TILE * 0.5
		p2.inside = false
		p2.state = "idle"
		p2.path.clear()
		p2.food_target = Vector2i(-1, -1)
		p2.target_house_id = -1
		p2.idle_timer = 0.08
		result["ejects"] = int(result["ejects"]) + 1

	result["houses"] = houses_to_destroy.size()
	result["storehouses"] = storehouses_destroyed
	result["towers"] = towers_destroyed
	result["mines"] = mines_destroyed
	result["sites"] = sites_to_destroy.size()

	if houses_to_destroy.size() > 0:
		var label = _terrain_label(sim, terrain)
		var verb = _terrain_verb(sim, terrain)
		var amount = (" %d 座房屋" % houses_to_destroy.size()) if houses_to_destroy.size() > 1 else "一座房屋"
		Events.log(sim, label + verb + "了" + amount + "，屋主失去了家。", "god")
	if sites_to_destroy.size() > 0:
		var amount2 = (" %d 处工地" % sites_to_destroy.size()) if sites_to_destroy.size() > 1 else "一处工地"
		Events.log(sim, _terrain_label(sim, terrain) + "毁掉了" + amount2 + "，建造者需要重新安排。", "god")
	if storehouses_destroyed > 0:
		var label3 = _terrain_label(sim, terrain)
		var verb3 = _terrain_verb(sim, terrain)
		var amount3 = (" %d 座仓库" % storehouses_destroyed) if storehouses_destroyed > 1 else "一座仓库"
		var cap_now = Economy.wood_capacity(sim)
		Events.log(sim, label3 + verb3 + "了" + amount3 + "，木材存储上限降至 %d。" % cap_now, "god")
		if lost_stock_wood > 0:
			Events.log(sim, "仓库倒塌，%d 份库存木材散失了。" % lost_stock_wood, "danger")
	if towers_destroyed > 0:
		var label4 = _terrain_label(sim, terrain)
		var verb4 = _terrain_verb(sim, terrain)
		var amount4 = (" %d 座知识塔" % towers_destroyed) if towers_destroyed > 1 else "一座知识塔"
		Events.log(sim, label4 + verb4 + "了" + amount4 + "，知识产出降至 %.2f/秒。" % Technology.knowledge_rate(sim), "god")
	if mines_destroyed > 0:
		var label5 = _terrain_label(sim, terrain)
		var verb5 = _terrain_verb(sim, terrain)
		var amount5 = (" %d 座矿场" % mines_destroyed) if mines_destroyed > 1 else "一座矿场"
		Events.log(sim, label5 + verb5 + "了" + amount5 + "，居民需要另找矿场工作。", "god")

	return result


static func _terrain_label(sim, terrain: String) -> String:
	return Content.terrain_name(terrain)


static func _terrain_verb(sim, terrain: String) -> String:
	return Content.terrain_verb(terrain)


static func paint_ore_tiles(sim, tiles: Array, kind: String) -> Dictionary:
	if kind != "stone" and kind != "iron":
		return {"ok": false, "placed": 0, "reason": "未知的矿种。"}
	var placed = 0
	var seen: Dictionary = {}
	for pos in tiles:
		var px: int = pos.x
		var py: int = pos.y
		if not _in_bounds(sim, px, py):
			continue
		var key = py * sim.cols + px
		if seen.has(key):
			continue
		seen[key] = true
		var t: Tile = sim.world[py][px]
		if t.terrain != "mountain":
			continue
		t.ore_kind = kind
		t.ore_cap = Cfg.ORE_PER_TILE
		t.ore = Cfg.ORE_PER_TILE
		placed += 1
	if placed == 0:
		return {"ok": false, "placed": 0, "reason": "只能在已有山地上放置矿点，先用「山地」之手画出山地。"}
	Events.log(sim, "神在 %d 处山地上放置了%s矿点。" % [placed, Economy.ore_label(sim, kind)], "god")
	return {"ok": true, "placed": placed, "reason": ""}


static func place_food_at_tile(sim, cx: int, cy: int) -> Dictionary:
	if not _in_bounds(sim, cx, cy):
		return {"ok": false, "changed": false, "reason": "这里超出了世界边界。"}
	var idx = cy * sim.cols + cx
	if sim.house_map[idx] != 0 or sim.structure_map[idx] != 0 or sim.site_map[idx] != 0:
		return {"ok": false, "changed": false, "reason": "房屋、仓库、知识塔、矿场和工地里不能放浆果丛。"}
	var t: Tile = sim.world[cy][cx]
	if t.terrain == "water":
		return {"ok": false, "changed": false, "reason": "水域里长不出浆果，换块草地或森林吧。"}
	if t.terrain == "mountain":
		return {"ok": false, "changed": false, "reason": "山地上长不出浆果丛，换块草地或森林吧。"}
	if t.berry_cap >= 3 and t.berries >= 3:
		return {"ok": true, "changed": false, "reason": ""}
	var old = t.berries
	t.berry_cap = 3
	t.berries = 3
	t.regrow = 0.0
	sim.total_berries += 3 - old
	t.bush = (t.terrain == "grass")
	return {"ok": true, "changed": true, "reason": ""}


static func can_place_house(sim, hx: int, hy: int, kind: String = "house") -> Dictionary:
	if hx < 0 or hy < 0 or hx + 2 >= sim.cols or hy + 3 >= sim.rows:
		return {"ok": false, "reason": "这里放不下 3×3 的蓝图，门前还需要留出一格空地。"}
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			if is_porch_or_work(sim, xx, yy):
				return {"ok": false, "reason": "不能挡住别人家的门廊或工地。"}
			var idx = yy * sim.cols + xx
			if sim.house_map[idx] != 0 or sim.structure_map[idx] != 0 or sim.site_map[idx] != 0:
				return {"ok": false, "reason": "这里已经有房屋、仓库、知识塔、矿场或工地了。"}
			if sim.world[yy][xx].terrain == "water":
				return {"ok": false, "reason": "水面上放不了蓝图，先在岸边选块空地吧。"}
			if sim.world[yy][xx].terrain == "mountain":
				return {"ok": false, "reason": "山地上放不了蓝图，先用「草地」之手把它平整成草地吧。"}
			if sim.person_at_tile(xx, yy) != null:
				return {"ok": false, "reason": "有居民正站在这里，等他们走开再放吧。"}
	var px = hx + 1
	var py = hy + 3
	if is_porch_or_work(sim, px, py):
		return {"ok": false, "reason": "门前需要留出一格空地。"}
	if not can_walk(sim, px, py):
		return {"ok": false, "reason": "门前需要留出一格不被水淹的空地。"}
	if kind == "mine" and not Economy._ore_near_spot(sim, hx, hy):
		return {"ok": false, "reason": "矿场需要建在矿脉附近：6 格内至少有一处石料或铁矿矿点。"}
	return {"ok": true, "reason": ""}


static func place_blueprint_at_tile(sim, cx: int, cy: int, kind: String = "house") -> Dictionary:
	if not Content.BUILDING_KINDS.has(kind):
		return {"ok": false, "reason": "未知的蓝图类型。"}
	var hx = cx - 1
	var hy = cy - 1
	var check = can_place_house(sim, hx, hy, kind)
	if not bool(check["ok"]):
		return {"ok": false, "reason": check["reason"]}
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			_strip_tile_to_grass(sim, sim.world[yy][xx])
	var site = Site.new()
	site.id = sim.next_site_id
	sim.next_site_id += 1
	site.hx = hx
	site.hy = hy
	site.owner_id = -1
	site.progress = 0.0
	site.kind = kind
	site.is_blueprint = true
	site.wood_required = Economy._site_wood_cost(sim, kind)
	site.wood_paid = false
	site.wood_announced = false
	site.no_wood_logged = false
	sim._tag_entity(site)
	sim.sites.append(site)
	sim.site_by_id[site.id] = site
	rebuild_occupancy(sim)
	sim.terrain_rev += 1
	Events.log(sim, "神放置了一张%s蓝图。" % Economy._kind_name(sim, kind), "god")
	return {"ok": true, "site": site, "reason": ""}
