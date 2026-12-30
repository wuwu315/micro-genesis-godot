extends RefCounted
## P1-Observer H1/H2：大世界镜头、小地图与地图模式（只读 Sim，状态不入存档）。
##
## 本模块只保存观察层的 UI 状态（镜头位置、缩放、当前地图模式、选中区域）与
## 由 Sim 只读数据派生的纹理缓存；不写 sim / save / to_save_dict。
##
## 地图模式扩展点：register_mode(id, label, tile_color, legend)。Eco/Pop 后续可
## 在集成时追加只读模式（例如生态/职业），无需修改本模块内部结构。
## 每个 tile 的颜色由 callable(sim, x, y) -> Color 提供；图例由 legend 提供
## （[{label, color}, ...]）。

const Cfg = preload("res://scripts/sim/constants.gd")
const Content = preload("res://scripts/sim/content_registry.gd")

const CANVAS_POS := Vector2(57.0, 157.0)
const CANVAS_SIZE := Vector2(960.0, 600.0)
const TILE := 20.0

## 缩放档位：1/3 显示整张 144×60 世界；1.0 恰好显示一个 48×30 区域。
const ZOOM_LEVELS: Array = [1.0 / 3.0, 0.5, 0.75, 1.0, 1.5, 2.0]

const MODE_DEFS: Array = [
	{"id": "terrain", "label": "地形"},
	{"id": "resources", "label": "资源"},
	{"id": "biome", "label": "群系"},
	{"id": "population", "label": "人口"},
	{"id": "faction", "label": "势力"},
]

# 大世界底部控制条（代替 legacy 图例/统计条），坐标与 main.gd 设计坐标一致。
const FOOTER_Y := 764.0
const MODE_BTN_X := 58.0
const MODE_BTN_W := 56.0
const MODE_BTN_H := 24.0
const MODE_BTN_GAP := 5.0
const REGION_BTN_X := 564.0
const REGION_BTN_W := 72.0
const REGION_BTN_H := 24.0
const REGION_BTN_GAP := 4.0
const FOOTER_HINT := "右键拖动·滚轮缩放"

# 小地图（画布内右下角）
const MINIMAP_FRAME := Rect2(784.0, 652.0, 224.0, 100.0)
const MINIMAP_INNER := Rect2(788.0, 656.0, 216.0, 90.0)

# 地图模式图例（画布内左下角）
const LEGEND_ORIGIN := Vector2(64.0, 726.0)
const LEGEND_H := 26.0

const NEUTRAL_COLOR := Color("#6f7d90")
const COLOR_BERRIES := Color("#ffb13b")
const COLOR_WOOD := Color("#6fcf4f")
const COLOR_STONE := Color("#e6edf5")
const COLOR_IRON := Color("#ff7a3c")
const COLOR_WATER := Color("#3b8fe6")
const POP_COLORS := [
	Color(0.04, 0.08, 0.14, 0.55),
	Color("#2b7aa8"),
	Color("#4fc3a1"),
	Color("#ffd166"),
	Color("#ff7a4d"),
]
const BIOME_COLORS := {
	"lake": Color("#3b8fe6"),
	"alpine": Color("#9aa3b5"),
	"wetland": Color("#4f9a84"),
	"hills": Color("#b7a45f"),
	"forest": Color("#2f8a52"),
	"grassland": Color("#86c95c"),
}

const DYNAMIC_REBUILD_MS := 500

var active: bool = false          # 大世界镜头是否启用（legacy 时为 false）
var cam_pos: Vector2 = Vector2.ZERO   # 视口左上角的世界像素坐标
var zoom: float = 1.0
var mode: String = "terrain"
var selected_region: int = -1
var extra_modes: Array = []

var _overlay_tex: ImageTexture = null
var _overlay_mode: String = ""
var _overlay_sig: String = ""
var _overlay_built_ms: int = 0
var _overlay_legend: Array = []
var _minimap_tex: ImageTexture = null
var _minimap_sig: String = ""
var _minimap_built_ms: int = 0


# ------------------------------------------------------------
# 模式目录 / 扩展
# ------------------------------------------------------------

func mode_defs() -> Array:
	var out: Array = MODE_DEFS.duplicate(true)
	out.append_array(extra_modes)
	return out


func has_mode(id: String) -> bool:
	for m in mode_defs():
		if String(m.get("id", "")) == id:
			return true
	return false


func mode_label(id: String) -> String:
	for m in mode_defs():
		if String(m.get("id", "")) == id:
			return String(m.get("label", id))
	return id


func mode_index(id: String) -> int:
	var ids: Array = []
	for m in mode_defs():
		ids.append(String(m.get("id", "")))
	return ids.find(id)


## 追加/更新一个只读地图模式。tile_color: Callable(sim, x, y) -> Color。
## 供 Eco/Pop 后续接入生态/职业等叠加层；本 P1-Observer 阶段不注册额外模式。
func register_mode(id: String, label: String, tile_color: Callable, legend: Array = []) -> void:
	if id == "" or id == "terrain":
		return
	for m in extra_modes:
		if String(m["id"]) == id:
			m["label"] = label
			m["tile_color"] = tile_color
			m["legend"] = legend.duplicate(true)
			m["legend_rev"] = int(m.get("legend_rev", 0)) + 1
			# 图例/数据更新后允许下一次 get_overlay 立即重建（不必等 500ms 节流）。
			_overlay_built_ms = 0
			_overlay_sig = ""
			return
	extra_modes.append({"id": id, "label": label, "tile_color": tile_color, "legend": legend.duplicate(true), "legend_rev": 1})


func region_button_count() -> int:
	return Content.REGION_ORDER.size()


# ------------------------------------------------------------
# 生命周期
# ------------------------------------------------------------

func begin_big(sim) -> void:
	active = true
	mode = "terrain"
	selected_region = -1
	_clear_caches()
	zoom = float(ZOOM_LEVELS[0])
	_center_world(sim)


func end_big() -> void:
	active = false
	cam_pos = Vector2.ZERO
	zoom = 1.0
	mode = "terrain"
	selected_region = -1
	_clear_caches()


func _clear_caches() -> void:
	_overlay_tex = null
	_overlay_mode = ""
	_overlay_sig = ""
	_overlay_built_ms = 0
	_overlay_legend = []
	_minimap_tex = null
	_minimap_sig = ""
	_minimap_built_ms = 0


# ------------------------------------------------------------
# 镜头 / 坐标映射
# ------------------------------------------------------------

func world_size(sim) -> Vector2:
	return Vector2(float(sim.cols) * TILE, float(sim.rows) * TILE)


func view_size() -> Vector2:
	return CANVAS_SIZE / zoom


func screen_to_world(sim, screen_pos: Vector2) -> Vector2:
	if not active:
		return screen_pos - CANVAS_POS
	return cam_pos + (screen_pos - CANVAS_POS) / zoom


func world_to_screen(world_pos: Vector2) -> Vector2:
	if not active:
		return world_pos + CANVAS_POS
	return CANVAS_POS + (world_pos - cam_pos) * zoom


func visible_world_rect(sim) -> Rect2:
	if not active:
		return Rect2(Vector2.ZERO, world_size(sim))
	return Rect2(cam_pos, CANVAS_SIZE / zoom)


## 当前可见的 tile 范围（闭区间矩形）；legacy 返回整图。
func visible_tile_range(sim) -> Rect2i:
	var r: Rect2 = visible_world_rect(sim)
	var x0: int = clampi(int(floor(r.position.x / TILE)), 0, int(sim.cols) - 1)
	var y0: int = clampi(int(floor(r.position.y / TILE)), 0, int(sim.rows) - 1)
	var x1: int = clampi(int(ceil(r.end.x / TILE)) - 1, 0, int(sim.cols) - 1)
	var y1: int = clampi(int(ceil(r.end.y / TILE)) - 1, 0, int(sim.rows) - 1)
	return Rect2i(x0, y0, maxi(1, x1 - x0 + 1), maxi(1, y1 - y0 + 1))


func clamp_camera(sim) -> void:
	var ws: Vector2 = world_size(sim)
	var view: Vector2 = view_size()
	if view.x >= ws.x:
		cam_pos.x = (ws.x - view.x) * 0.5
	else:
		cam_pos.x = clampf(cam_pos.x, 0.0, ws.x - view.x)
	if view.y >= ws.y:
		cam_pos.y = (ws.y - view.y) * 0.5
	else:
		cam_pos.y = clampf(cam_pos.y, 0.0, ws.y - view.y)


func _center_world(sim) -> void:
	var ws: Vector2 = world_size(sim)
	var view: Vector2 = view_size()
	cam_pos = (ws - view) * 0.5
	clamp_camera(sim)


func fit_world(sim) -> void:
	zoom = float(ZOOM_LEVELS[0])
	selected_region = -1
	_center_world(sim)


func center_on_region(sim, idx: int) -> bool:
	if idx < 0 or idx >= sim.regions.size():
		return false
	var r: Dictionary = sim.regions[idx]
	zoom = 1.0
	cam_pos = Vector2(float(r["x0"]) * TILE, float(r["y0"]) * TILE)
	selected_region = idx
	clamp_camera(sim)
	return true


func center_on_world(sim, world_pos: Vector2) -> void:
	cam_pos = world_pos - view_size() * 0.5
	clamp_camera(sim)
	if sim.regions.size() > 0:
		var ridx: int = sim.region_at_point(world_pos.x, world_pos.y)
		if ridx >= 0:
			selected_region = ridx


func pan_screen(sim, delta_screen: Vector2) -> void:
	cam_pos -= delta_screen / zoom
	clamp_camera(sim)


func pan_world(sim, delta_world: Vector2) -> void:
	cam_pos += delta_world
	clamp_camera(sim)


func zoom_level_index() -> int:
	var best := 0
	var best_d := INF
	for i in range(ZOOM_LEVELS.size()):
		var d: float = absf(float(ZOOM_LEVELS[i]) - zoom)
		if d < best_d:
			best_d = d
			best = i
	return best


## 以屏幕位置为锚点缩放一档；返回是否发生变化。
func zoom_at(sim, dir: int, screen_pos: Vector2) -> bool:
	var idx := zoom_level_index()
	var ni: int = clampi(idx + dir, 0, ZOOM_LEVELS.size() - 1)
	if ni == idx and absf(float(ZOOM_LEVELS[ni]) - zoom) < 0.0001:
		return false
	var before: Vector2 = screen_to_world(sim, screen_pos)
	zoom = float(ZOOM_LEVELS[ni])
	cam_pos = before - (screen_pos - CANVAS_POS) / zoom
	clamp_camera(sim)
	return true


# ------------------------------------------------------------
# 小地图坐标
# ------------------------------------------------------------

func minimap_point(sim, world_pos: Vector2) -> Vector2:
	var ws: Vector2 = world_size(sim)
	return MINIMAP_INNER.position + Vector2(world_pos.x / ws.x, world_pos.y / ws.y) * MINIMAP_INNER.size


func minimap_screen_to_world(sim, screen_pos: Vector2) -> Vector2:
	var rel: Vector2 = (screen_pos - MINIMAP_INNER.position) / MINIMAP_INNER.size
	rel.x = clampf(rel.x, 0.0, 1.0)
	rel.y = clampf(rel.y, 0.0, 1.0)
	return rel * world_size(sim)


# ------------------------------------------------------------
# 地图模式
# ------------------------------------------------------------

func set_mode(sim, id: String) -> bool:
	if not has_mode(id) or id == mode:
		return false
	mode = id
	_overlay_tex = null
	_overlay_mode = ""
	_overlay_sig = ""
	_overlay_legend = []
	return true


func cycle_mode(sim, dir: int = 1) -> String:
	var ids: Array = []
	for m in mode_defs():
		ids.append(String(m["id"]))
	var idx: int = ids.find(mode)
	if idx < 0:
		idx = 0
	var n: int = (idx + dir + ids.size()) % ids.size()
	set_mode(sim, String(ids[n]))
	return mode


func faction_color(sim, fid: int) -> Color:
	if fid <= 0:
		return NEUTRAL_COLOR
	var f = sim.factions.get(fid, null)
	if f == null:
		return NEUTRAL_COLOR
	var culture: String = String(f.culture)
	if sim.has_race(culture):
		return Color(String(sim.race_color(culture)))
	# 非种族文化的势力：用稳定调色板，保证可辨识。
	var palette := [NEUTRAL_COLOR, Color("#d64b3f"), Color("#8e5ad6"), Color("#4b9c4b"), Color("#d99a2b")]
	return palette[fid % palette.size()]


func base_overlay_signature(sim) -> String:
	return "%s|%d|%d|%d" % [mode, int(sim.cols), int(sim.rows), int(sim.terrain_rev)]


## 地图模式叠加纹理（1 像素 = 1 格，绘制时拉伸到世界大小）。
## 地形模式返回 null；其余模式按需重建并缓存。
func get_overlay(sim):
	if not active or mode == "terrain":
		return null
	var now: int = Time.get_ticks_msec()
	var dynamic: bool = mode == "resources" or mode == "population" or mode == "faction"
	for m in extra_modes:
		if String(m["id"]) == mode:
			dynamic = true
	var sig: String = base_overlay_signature(sim)
	var fresh: bool = _overlay_tex != null and _overlay_mode == mode and _overlay_sig == sig
	if fresh and (not dynamic or now - _overlay_built_ms < DYNAMIC_REBUILD_MS):
		return _overlay_tex
	_build_overlay(sim, now, sig)
	return _overlay_tex


func _build_overlay(sim, now: int, sig: String) -> void:
	var img := Image.create_empty(int(sim.cols), int(sim.rows), false, Image.FORMAT_RGBA8)
	_overlay_legend = []
	match mode:
		"biome":
			for y in range(int(sim.rows)):
				for x in range(int(sim.cols)):
					var bid: String = sim.biome_at(x, y)
					var c: Color = BIOME_COLORS.get(bid, Color("#7a8899"))
					c.a = 0.88
					img.set_pixel(x, y, c)
			for bid in Content.BIOME_ORDER:
				var bdef: Dictionary = Content.biome_def(String(bid))
				_overlay_legend.append({"label": String(bdef.get("name", bid)), "color": BIOME_COLORS.get(String(bid), Color("#7a8899"))})
		"resources":
			var n_berry := 0
			var n_wood := 0
			var n_ore := 0
			for y in range(int(sim.rows)):
				for x in range(int(sim.cols)):
					var t = sim.world[y][x]
					var c := Color(0.03, 0.06, 0.11, 0.62)
					if t.terrain == "water":
						c = Color(COLOR_WATER.r, COLOR_WATER.g, COLOR_WATER.b, 0.92)
					elif t.terrain == "mountain":
						if t.ore > 0:
							c = COLOR_IRON if t.ore_kind == "iron" else COLOR_STONE
							n_ore += 1
					else:
						if t.berries > 0:
							c = COLOR_BERRIES
							n_berry += 1
						elif t.wood_left > 0:
							c = COLOR_WOOD
							n_wood += 1
						elif t.wood_cap > 0:
							c = Color(0.09, 0.24, 0.14, 0.85)
					img.set_pixel(x, y, c)
			_overlay_legend = [
				{"label": "浆果 %d 格" % n_berry, "color": COLOR_BERRIES},
				{"label": "木材 %d 格" % n_wood, "color": COLOR_WOOD},
				{"label": "矿点 %d 格" % n_ore, "color": COLOR_STONE},
				{"label": "水域", "color": COLOR_WATER},
			]
		"population":
			var counts := PackedInt32Array()
			counts.resize(int(sim.cols) * int(sim.rows))
			counts.fill(0)
			var max_n := 0
			for p in sim.persons:
				if not p.alive:
					continue
				var tx: int = clampi(int(floor(p.px / TILE)), 0, int(sim.cols) - 1)
				var ty: int = clampi(int(floor(p.py / TILE)), 0, int(sim.rows) - 1)
				var idx: int = ty * int(sim.cols) + tx
				counts[idx] = counts[idx] + 1
				if counts[idx] > max_n:
					max_n = counts[idx]
			for y in range(int(sim.rows)):
				for x in range(int(sim.cols)):
					var n: int = counts[y * int(sim.cols) + x]
					img.set_pixel(x, y, POP_COLORS[clampi(n, 0, 4)])
			_overlay_legend = [
				{"label": "1 人/格", "color": POP_COLORS[1]},
				{"label": "2 人/格", "color": POP_COLORS[2]},
				{"label": "3 人/格", "color": POP_COLORS[3]},
				{"label": "4+ 人/格", "color": POP_COLORS[4]},
			]
		"faction":
			var owners := {}
			for i in range(sim.regions.size()):
				var fid: int = int(sim.region_owner(i))
				owners[fid] = int(owners.get(fid, 0)) + 1
				var r: Dictionary = sim.regions[i]
				var fc: Color = faction_color(sim, fid)
				var fill := Color(fc.r, fc.g, fc.b, 0.34)
				for y in range(int(r["y0"]), int(r["y1"]) + 1):
					for x in range(int(r["x0"]), int(r["x1"]) + 1):
						img.set_pixel(x, y, fill)
			if owners.has(0):
				_overlay_legend.append({"label": "无主 %d 区" % int(owners[0]), "color": NEUTRAL_COLOR})
			for fid in sim.factions.keys():
				if owners.has(fid):
					var f = sim.factions[fid]
					_overlay_legend.append({"label": "%s %d 区" % [String(f.name), int(owners[fid])], "color": faction_color(sim, int(fid))})
		_:
			var cb: Callable = Callable()
			for m in extra_modes:
				if String(m["id"]) == mode:
					cb = m.get("tile_color", Callable())
					_overlay_legend = (m.get("legend", []) as Array).duplicate(true)
					break
			if cb.is_valid():
				for y in range(int(sim.rows)):
					for x in range(int(sim.cols)):
						img.set_pixel(x, y, cb.call(sim, x, y))
	if _overlay_tex == null:
		_overlay_tex = ImageTexture.create_from_image(img)
	else:
		_overlay_tex.update(img)
	_overlay_mode = mode
	_overlay_sig = sig
	_overlay_built_ms = now


## 当前模式的图例条目（用 build 时缓存的计数；没有叠加层则为空）。
func legend_entries(sim) -> Array:
	if not active or mode == "terrain":
		return []
	get_overlay(sim)
	return _overlay_legend


# ------------------------------------------------------------
# 小地图纹理
# ------------------------------------------------------------

func get_minimap(sim):
	var sig: String = "%d|%d|%d|%d|%d" % [int(sim.cols), int(sim.rows), int(sim.terrain_rev), sim.houses.size(), sim.structures.size() + sim.sites.size()]
	var now: int = Time.get_ticks_msec()
	if _minimap_tex != null and _minimap_sig == sig and now - _minimap_built_ms < 800:
		return _minimap_tex
	var img := Image.create_empty(int(sim.cols), int(sim.rows), false, Image.FORMAT_RGBA8)
	for y in range(int(sim.rows)):
		for x in range(int(sim.cols)):
			var terrain: String = sim.world[y][x].terrain
			var c := Color("#6fae4b")
			if terrain == "forest":
				c = Color("#1e6237")
			elif terrain == "water":
				c = Color("#3b8fe6")
			elif terrain == "mountain":
				c = Color("#7f8798")
			img.set_pixel(x, y, c)
	for h in sim.houses:
		var hx: int = clampi(int(h.hx) + 1, 0, int(sim.cols) - 1)
		var hy: int = clampi(int(h.hy) + 1, 0, int(sim.rows) - 1)
		img.set_pixel(hx, hy, Color("#f0d48a"))
	for st in sim.structures:
		var sc: Color = Color("#d99a48")
		if st.kind == "tower":
			sc = Color("#b99cff")
		elif st.kind == "mine":
			sc = Color("#ffb26b")
		img.set_pixel(clampi(int(st.hx) + 1, 0, int(sim.cols) - 1), clampi(int(st.hy) + 1, 0, int(sim.rows) - 1), sc)
	for s in sim.sites:
		img.set_pixel(clampi(int(s.hx) + 1, 0, int(sim.cols) - 1), clampi(int(s.hy) + 1, 0, int(sim.rows) - 1), Color("#8fc1ff"))
	if _minimap_tex == null:
		_minimap_tex = ImageTexture.create_from_image(img)
	else:
		_minimap_tex.update(img)
	_minimap_sig = sig
	_minimap_built_ms = now
	return _minimap_tex
