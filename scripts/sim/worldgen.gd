extends RefCounted
## P0-World B1/B3：确定性大世界生成（6 区、144×60）与 500 人夹具。
##
## 规则：
##   - 所有噪声/资源放置只用 Hashing.hash01 + world_seed，不使用运行时随机；
##     同 seed + 同 regions/biomes 数据 → 逐格相同。
##   - 群系静态约束来自 data/biomes.json；6 区元数据来自 data/regions.json。
##   - 只生成世界层（地形/资源/区域/可居地）与 P0 验收用个体夹具；
##     不做 P1 生态/季节/动物/职业/势力行为。

const Cfg = preload("res://scripts/sim/constants.gd")
const Entities = preload("res://scripts/sim/entities.gd")
const Hashing = preload("res://scripts/sim/hash.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const World = preload("res://scripts/sim/world.gd")
const Regions = preload("res://scripts/sim/regions.gd")

const Tile = Entities.Tile
const RegionHouseCols := 12
const RegionHouseRows := 7
const RegionHousePerRegion := RegionHouseCols * RegionHouseRows


# ------------------------------------------------------------
# 生成入口
# ------------------------------------------------------------

static func generate(sim) -> Dictionary:
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	if cols != Cfg.COLS * 3 or rows != Cfg.ROWS * 2:
		return {"ok": false, "reason": "大世界尺寸必须为 144×60（当前 %d×%d）。" % [cols, rows]}
	sim.world = []
	sim.biome_map = []
	for y in range(rows):
		var row: Array = []
		var brow: Array = []
		for x in range(cols):
			var t = Tile.new()
			var biome: String = _pick_biome(sim, x, y)
			t.terrain = Content.biome_terrain(biome)
			row.append(t)
			brow.append(biome)
		sim.world.append(row)
		sim.biome_map.append(brow)
	_carve_roads(sim)
	_apply_resources(sim)
	World.rebuild_occupancy(sim)
	sim.total_berries = World.recount_berries(sim)
	sim.terrain_rev += 1
	return {"ok": true, "reason": ""}


static func _seed_salt(sim, salt: int) -> int:
	return int(salt) + int(sim.world_seed) * 131


static func _value_noise(sim, x: int, y: int, salt: int, cell: int) -> float:
	var fx: float = float(x) / float(cell)
	var fy: float = float(y) / float(cell)
	var ix: int = int(floor(fx))
	var iy: int = int(floor(fy))
	var tx: float = fx - float(ix)
	var ty: float = fy - float(iy)
	var sx: float = tx * tx * (3.0 - 2.0 * tx)
	var sy: float = ty * ty * (3.0 - 2.0 * ty)
	var s: int = _seed_salt(sim, salt)
	var n00: float = Hashing.hash01(ix, iy, s)
	var n10: float = Hashing.hash01(ix + 1, iy, s)
	var n01: float = Hashing.hash01(ix, iy + 1, s)
	var n11: float = Hashing.hash01(ix + 1, iy + 1, s)
	var a: float = lerpf(n00, n10, sx)
	var b: float = lerpf(n01, n11, sx)
	return lerpf(a, b, sy)


static func _fbm(sim, x: int, y: int, salt: int, cells: Array) -> float:
	var total: float = 0.0
	var norm: float = 0.0
	for i in range(cells.size()):
		var w: float = float(cells[i][1])
		total += _value_noise(sim, x, y, salt + i * 101, int(cells[i][0])) * w
		norm += w
	return total / maxf(0.0001, norm)


static func elevation_at(sim, x: int, y: int, region_def: Dictionary) -> float:
	var base: float = _fbm(sim, x, y, 1000, [[26, 0.55], [13, 0.30], [6, 0.15]])
	return clampf(base + float(region_def.get("elevation_bias", 0.0)), 0.0, 1.0)


static func moisture_at(sim, x: int, y: int, region_def: Dictionary) -> float:
	var base: float = _fbm(sim, x, y, 2000, [[32, 0.50], [16, 0.30], [8, 0.20]])
	return clampf(base + float(region_def.get("moisture_bias", 0.0)), 0.0, 1.0)


static func _pick_biome(sim, x: int, y: int) -> String:
	var region_idx: int = Regions.region_at_tile(sim, x, y)
	var region_def: Dictionary = {}
	if region_idx >= 0:
		region_def = Content.region_def(String(sim.regions[region_idx]["key"]))
	var elev: float = elevation_at(sim, x, y, region_def)
	var moist: float = moisture_at(sim, x, y, region_def)
	var theme: String = String(region_def.get("theme", ""))
	var order: Array = Content.BIOME_ORDER
	var best: String = "grassland"
	var best_score: float = -1.0
	for i in range(order.size()):
		var id: String = String(order[i])
		var def: Dictionary = Content.biome_def(id)
		var fit: float = 0.0
		if elev >= float(def.get("elev_min", 0.0)) and elev <= float(def.get("elev_max", 1.0)) and moist >= float(def.get("moist_min", 0.0)) and moist <= float(def.get("moist_max", 1.0)):
			fit = 1.0
		var score: float = fit
		if id == theme:
			score += 0.15
		score += float(order.size() - i) * 0.001
		if score > best_score:
			best_score = score
			best = id
	return best


# ------------------------------------------------------------
# 修路 / 资源 / 群系改写
# ------------------------------------------------------------

static func _clear_tile(t: Tile) -> void:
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


static func _set_grass(sim, x: int, y: int, biome: String = "grassland") -> void:
	var t: Tile = sim.world[y][x]
	_clear_tile(t)
	t.terrain = Content.biome_terrain(biome)
	if t.terrain != "grass":
		t.terrain = "grass"
	sim.biome_map[y][x] = biome


static func _set_forest(sim, x: int, y: int) -> void:
	var t: Tile = sim.world[y][x]
	_clear_tile(t)
	t.terrain = "forest"
	t.wood_cap = Cfg.WOOD_PER_TREE
	t.wood_left = Cfg.WOOD_PER_TREE
	sim.biome_map[y][x] = "forest"


static func _carve_roads(sim) -> void:
	# 2 格宽的确定性陆路：横向连接每排 3 区，纵向连接两排区域。
	# 这是连通性校验的兜底，不依赖噪声；不改变 6 区矩形归属。
	var gc: int = Regions.grid_cols()
	var gr: int = Regions.grid_rows()
	var rw: int = int(sim.cols / gc)
	var rh: int = int(sim.rows / gr)
	for gy in range(gr):
		for gx in range(gc):
			var ymid: int = gy * rh + int(rh / 2)
			for y in range(ymid - 1, ymid + 1):
				if y < 0 or y >= int(sim.rows):
					continue
				for x in range(int(sim.cols)):
					_set_grass(sim, x, y, "grassland")
			var xmid: int = gx * rw + int(rw / 2)
			for x in range(xmid - 1, xmid + 1):
				if x < 0 or x >= int(sim.cols):
					continue
				for y2 in range(int(sim.rows)):
					_set_grass(sim, x, y2, "grassland")


static func _apply_resources(sim) -> void:
	for y in range(int(sim.rows)):
		for x in range(int(sim.cols)):
			_apply_tile_resources(sim, x, y)


static func _apply_tile_resources(sim, x: int, y: int) -> void:
	var t: Tile = sim.world[y][x]
	var biome: String = String(sim.biome_map[y][x])
	var def: Dictionary = Content.biome_def(biome)
	_clear_tile(t)
	if def.is_empty():
		return
	var res: Dictionary = def.get("resources", {})
	var wood: Dictionary = res.get("wood", {})
	if t.terrain == "forest" and wood.get("chance", 0.0) > 0.0:
		if Hashing.hash01(x, y, _seed_salt(sim, 3001)) < float(wood.get("chance", 0.0)):
			var cap: int = int(wood.get("cap", Cfg.WOOD_PER_TREE))
			t.wood_cap = cap
			t.wood_left = cap
	var berries: Dictionary = res.get("berries", {})
	if berries.get("chance", 0.0) > 0.0 and t.terrain != "water" and t.terrain != "mountain":
		if Hashing.hash01(x, y, _seed_salt(sim, 3101)) < float(berries.get("chance", 0.0)):
			var cmin: int = int(berries.get("cap_min", 2))
			var cmax: int = int(berries.get("cap_max", 3))
			var cap_b: int = cmin + int(floor(Hashing.hash01(x, y, _seed_salt(sim, 3102)) * float(cmax - cmin + 1)))
			cap_b = clampi(cap_b, cmin, cmax)
			t.berry_cap = cap_b
			t.berries = cap_b
			t.bush = (t.terrain == "grass")
	var ores: Variant = res.get("ores", [])
	if t.terrain == "mountain" and ores is Array:
		for oi in range((ores as Array).size()):
			var od: Dictionary = ores[oi]
			if Hashing.hash01(x, y, _seed_salt(sim, 4000 + oi * 7)) < float(od.get("chance", 0.0)):
				var omin: int = int(od.get("cap_min", 4))
				var omax: int = int(od.get("cap_max", 6))
				var ocap: int = omin + int(floor(Hashing.hash01(x, y, _seed_salt(sim, 4100 + oi * 7)) * float(omax - omin + 1)))
				ocap = clampi(ocap, omin, omax)
				t.ore_kind = String(od.get("kind", "stone"))
				t.ore_cap = ocap
				t.ore = ocap
				break


# ------------------------------------------------------------
# 校验/统计
# ------------------------------------------------------------

static func _walkable_tile(sim, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < int(sim.cols) and y < int(sim.rows) and sim.world[y][x].terrain != "water"


## B1 验收校验：尺寸/6 区/6 区中心连通/资源/可居地/群系覆盖。
## 返回 {"ok", "errors", "stats"}；不修改世界。
static func validate_world(sim) -> Dictionary:
	var errors: Array[String] = []
	var stats: Dictionary = {
		"cols": int(sim.cols),
		"rows": int(sim.rows),
		"regions": sim.regions.size(),
		"biomes": {},
		"terrains": {},
		"wood_tiles": 0,
		"wood_total": 0,
		"berry_tiles": 0,
		"berry_total": 0,
		"ore_tiles": 0,
		"ore_total": 0,
		"walkable_tiles": 0,
		"buildable_tiles": 0,
		"region_centers": [],
		"region_centers_connected": false,
	}
	if sim.world.size() != int(sim.rows):
		errors.append("world 行数不匹配")
	if int(sim.cols) != Cfg.COLS * 3 or int(sim.rows) != Cfg.ROWS * 2:
		errors.append("世界尺寸不是 144×60")
	if sim.regions.size() != 6:
		errors.append("区域数量不是 6")
	if sim.biome_map.size() != int(sim.rows):
		errors.append("biome_map 行数不匹配")
	for r in sim.regions:
		if int(r["w"]) <= 0 or int(r["h"]) <= 0:
			errors.append("区域矩形为空")
	for y in range(int(sim.rows)):
		if y >= sim.world.size():
			break
		if sim.world[y].size() != int(sim.cols):
			errors.append("world 第 %d 行列数不匹配" % y)
			continue
		if y >= sim.biome_map.size() or sim.biome_map[y].size() != int(sim.cols):
			errors.append("biome_map 第 %d 行列数不匹配" % y)
			continue
		for x in range(int(sim.cols)):
			var t: Tile = sim.world[y][x]
			var terrain: String = t.terrain
			if not Content.TERRAIN_DEFS.has(terrain):
				errors.append("未知地形 %s @(%d,%d)" % [terrain, x, y])
				continue
			stats["terrains"][terrain] = int(stats["terrains"].get(terrain, 0)) + 1
			var biome: String = String(sim.biome_map[y][x])
			if not Content.BIOME_DEFS.has(biome):
				errors.append("未知群系 %s @(%d,%d)" % [biome, x, y])
			else:
				stats["biomes"][biome] = int(stats["biomes"].get(biome, 0)) + 1
				if Content.biome_buildable(biome) and terrain != "water" and terrain != "mountain":
					stats["buildable_tiles"] = int(stats["buildable_tiles"]) + 1
			if terrain != "water":
				stats["walkable_tiles"] = int(stats["walkable_tiles"]) + 1
			if terrain == "forest" and t.wood_left > 0:
				stats["wood_tiles"] = int(stats["wood_tiles"]) + 1
				stats["wood_total"] = int(stats["wood_total"]) + t.wood_left
			if t.berries > 0:
				stats["berry_tiles"] = int(stats["berry_tiles"]) + 1
				stats["berry_total"] = int(stats["berry_total"]) + t.berries
			if terrain == "mountain" and t.ore > 0:
				stats["ore_tiles"] = int(stats["ore_tiles"]) + 1
				stats["ore_total"] = int(stats["ore_total"]) + t.ore

	# 6 区中心连通性（水域不可走；山地可走，成本 2×）。
	var centers: Array = []
	for i in range(sim.regions.size()):
		var c: Vector2i = Regions.region_center_tile(sim, i)
		centers.append(c)
		stats["region_centers"].append([c.x, c.y])
		if not _walkable_tile(sim, c.x, c.y):
			errors.append("区域 %d 中心不可走：(%d,%d)" % [i, c.x, c.y])
	if centers.size() > 0 and _walkable_tile(sim, centers[0].x, centers[0].y):
		var reachable: Dictionary = _flood_walkable(sim, centers[0])
		var all_ok: bool = true
		for c2 in centers:
			if not reachable.has(c2.y * int(sim.cols) + c2.x):
				all_ok = false
				errors.append("区域中心不可达：(%d,%d)" % [c2.x, c2.y])
		stats["region_centers_connected"] = all_ok

	var required_biomes: Array = Content.BIOME_ORDER
	for bid in required_biomes:
		if int(stats["biomes"].get(bid, 0)) == 0 and bid != "lake" and bid != "alpine":
			errors.append("缺少群系 %s" % String(bid))
	if int(stats["wood_tiles"]) <= 0:
		errors.append("没有可砍伐森林")
	if int(stats["berry_tiles"]) <= 0:
		errors.append("没有浆果")
	if int(stats["buildable_tiles"]) <= 0:
		errors.append("没有可居地")

	stats["ok"] = errors.is_empty()
	return {"ok": errors.is_empty(), "errors": errors, "stats": stats}


static func _flood_walkable(sim, start: Vector2i) -> Dictionary:
	var cols: int = int(sim.cols)
	var rows: int = int(sim.rows)
	var seen: Dictionary = {}
	if not _walkable_tile(sim, start.x, start.y):
		return seen
	var queue: Array = [start]
	seen[start.y * cols + start.x] = true
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d in Cfg.DIRS:
			var nx: int = cur.x + int(d[0])
			var ny: int = cur.y + int(d[1])
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var key: int = ny * cols + nx
			if seen.has(key) or not _walkable_tile(sim, nx, ny):
				continue
			seen[key] = true
			queue.append(Vector2i(nx, ny))
	return seen


# ------------------------------------------------------------
# 500 人验收/基准夹具（P0-World 专用；不改变 v1 AI）
# ------------------------------------------------------------

static func seed_population(sim) -> Dictionary:
	var count: int = int(sim.world_config.get("population", 0))
	if count <= 0:
		return {"ok": true, "persons": 0, "houses": 0}
	var max_houses: int = Regions.region_count() * RegionHousePerRegion
	if count > max_houses:
		return {"ok": false, "reason": "人口夹具最多 %d 人（6 区 × 每区 %d 房）。" % [max_houses, RegionHousePerRegion]}
	var housing: String = String(sim.world_config.get("housing", "grid"))
	if housing != "grid":
		return _seed_people_without_houses(sim, count)
	return _seed_houses_and_people(sim, count)


static func _house_slots_for_region(sim, region_idx: int) -> Array:
	var r: Dictionary = sim.regions[region_idx]
	var slots: Array = []
	for row_i in range(RegionHouseRows):
		for col_i in range(RegionHouseCols):
			var hx: int = int(r["x0"]) + col_i * 3
			var hy: int = int(r["y0"]) + row_i * 4
			slots.append(Vector2i(hx, hy))
	return slots


static func _strip_house_tiles(sim, hx: int, hy: int) -> void:
	for yy in range(hy, hy + 3):
		for xx in range(hx, hx + 3):
			World._strip_tile_to_grass(sim, sim.world[yy][xx])
			sim.biome_map[yy][xx] = "grassland"
	var px: int = hx + 1
	var py: int = hy + 3
	World._strip_tile_to_grass(sim, sim.world[py][px])
	sim.biome_map[py][px] = "grassland"


static func _seed_houses_and_people(sim, count: int) -> Dictionary:
	var slots_by_region: Array = []
	for i in range(Regions.region_count()):
		slots_by_region.append(_house_slots_for_region(sim, i))
	var used_by_region: Array = []
	for i in range(Regions.region_count()):
		used_by_region.append(0)

	# 先按区域配额（round-robin，使 500 人分布为 84/84/83/83/83/83）建好房屋。
	var houses: Array = []
	var house_region: Array = []
	for n in range(count):
		var ridx: int = n % Regions.region_count()
		var slot_idx: int = int(used_by_region[ridx])
		var slot: Vector2i = slots_by_region[ridx][slot_idx]
		used_by_region[ridx] = slot_idx + 1
		_strip_house_tiles(sim, slot.x, slot.y)
		var h = sim._make_house_record(slot.x, slot.y, -1)
		houses.append(h)
		house_region.append(ridx)
	World.rebuild_occupancy(sim)

	# 再为每个个体分配住房与门前出生格。
	for n in range(count):
		var h = houses[n]
		var ridx: int = int(house_region[n])
		var px: int = int(h.hx) + 1
		var py: int = int(h.hy) + 3
		var hv: float = Hashing.hash01(n, 11, _seed_salt(sim, 5001))
		var ev: float = Hashing.hash01(n, 12, _seed_salt(sim, 5002))
		var iv: float = Hashing.hash01(n, 13, _seed_salt(sim, 5003))
		var p = sim._add_person({
			"tx": px,
			"ty": py,
			"home_id": int(h.id),
			"hunger": 38.0 + hv * 16.0,
			"energy": 78.0 + ev * 16.0,
			"idle_timer": 0.04 + iv * 0.30,
		})
		h.owner_id = int(p.id)

	# 聚落内的可食灌木：门廊行空位（不占房/门廊），保证每个区域有食物。
	for ridx in range(Regions.region_count()):
		var r: Dictionary = sim.regions[ridx]
		for row_i in range(RegionHouseRows):
			var y: int = int(r["y0"]) + row_i * 4 + 3
			for col_i in range(RegionHouseCols):
				for dx in [0, 2]:
					var x: int = int(r["x0"]) + col_i * 3 + dx
					if x < int(sim.cols) and y < int(sim.rows):
						var t: Tile = sim.world[y][x]
						_set_grass(sim, x, y, "grassland")
						t.bush = true
						t.berry_cap = 3
						t.berries = 3
						t.regrow = 0.0

	# 每区东侧保留一条 2 格宽森林带，保证每个区域有木材来源。
	for ridx in range(Regions.region_count()):
		var r2: Dictionary = sim.regions[ridx]
		for x2 in [int(r2["x0"]) + 46, int(r2["x0"]) + 47]:
			if x2 >= int(sim.cols):
				continue
			for y2 in range(int(r2["y0"]), int(r2["y1"]) + 1):
				_set_forest(sim, x2, y2)
				if Hashing.hash01(x2, y2, _seed_salt(sim, 5101)) < 0.34:
					var ft: Tile = sim.world[y2][x2]
					ft.berry_cap = 3
					ft.berries = 3
					ft.bush = false

	sim.total_berries = World.recount_berries(sim)
	sim.terrain_rev += 1
	sim._region_person_ticks = {}
	return {"ok": true, "persons": sim.persons.size(), "houses": sim.houses.size()}


static func _seed_people_without_houses(sim, count: int) -> Dictionary:
	# 仅用于诊断/边界测试：没有住房的个体会按 v1 AI 自行选址建房，成本很高。
	var n: int = 0
	while n < count:
		var ridx: int = n % Regions.region_count()
		var c: Vector2i = Regions.region_center_tile(sim, ridx)
		var spot: Vector2i = World._find_nearest_free_tile(sim, c.x, c.y)
		if spot.x < 0:
			break
		var hv: float = Hashing.hash01(n, 21, _seed_salt(sim, 5201))
		var p = sim._add_person({
			"tx": spot.x,
			"ty": spot.y,
			"hunger": 38.0 + hv * 16.0,
			"energy": 80.0,
			"idle_timer": 0.04 + hv * 0.20,
		})
		if p != null:
			n += 1
		else:
			break
	sim.total_berries = World.recount_berries(sim)
	sim._region_person_ticks = {}
	return {"ok": true, "persons": sim.persons.size(), "houses": 0}
