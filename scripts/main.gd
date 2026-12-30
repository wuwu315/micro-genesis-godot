extends Control


## 大世界裁剪容器：clip_contents 只作用于子节点，因此世界画在子节点里。
class WorldClip extends Control:
	pass


class WorldPaint extends Control:
	var main = null

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if main != null:
			main._draw_world_layer(self)


class OverlayPaint extends Control:
	var main = null

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if main != null:
			main._draw_overlay_layer(self)
## 微缩神明 · Godot 复刻版：界面、输入与渲染
##
## 使用 1440×900 的固定设计坐标（配合 project.godot 的 canvas_items + keep
## 拉伸模式），所有面板、按钮、地图和提示都由本脚本即时绘制。

const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const ObserverUI = preload("res://scripts/ui/observer_ui.gd")
const ObserverH2 = preload("res://scripts/ui/observer_h2.gd")
const ObserverPanels = preload("res://scripts/ui/observer_panels.gd")

# ------------------------------------------------------------
# 布局（对应网页版的最终 1440×900 设计稿）
# ------------------------------------------------------------

const DESIGN_W := 1440.0
const DESIGN_H := 900.0

const CARD_TOPBAR := Rect2(46, 73, 1348, 61)
const CARD_MAP := Rect2(46, 146, 982, 652)
const CANVAS_POS := Vector2(57, 157)
const CANVAS_SIZE := Vector2(960, 600)
const CANVAS_RECT := Rect2(57, 157, 960, 600)
const CARD_TOOLS := Rect2(1044, 146, 350, 270)
const CARD_INSPECTOR := Rect2(1044, 429, 350, 194)
const CARD_LOG := Rect2(1044, 635, 350, 146)
const FOOTER_RECT := Rect2(46, 810, 1348, 19)

const SIDE_X := 1059.0
const SIDE_RIGHT := 1380.0
const SIDE_W := 321.0

const TOOL_GRID_X := 1058.7
const TOOL_GRID_Y := 187.6
const TOOL_W := 74.92
const TOOL_H := 60.53
const TOOL_GAP := 6.98

const BRUSH_XS := [1087.7, 1125.5, 1163.3]
const BRUSH_Y := 380.3
const BRUSH_W := 33.8
const BRUSH_H := 21.9

const SPEED_GROUP := Rect2(1020.0, 88.9, 158.0, 29.7)
const SPEED_BTN_Y := 89.9
const SPEED_BTN_H := 27.7
const SPEED_BTN_XS := [1021.0, 1063.0, 1101.0, 1139.0]
const SPEED_BTN_WS := [42.0, 38.0, 38.0, 38.0]
const SKIP_RECT := Rect2(1186.0, 86.8, 92.0, 34.0)
const RESET_RECT := Rect2(1286.0, 86.8, 92.0, 34.0)
const WORLD_BTN_RECT := Rect2(912.0, 87.0, 104.0, 32.0)
const MODE_PICK_RECT := Rect2(58.0, 506.0, 304.0, 250.0)
const MODE_PICK_X := 66.0
const MODE_PICK_Y := 534.0
const MODE_PICK_W := 142.0
const MODE_PICK_H := 24.0
const MODE_PICK_GAP_X := 4.0
const MODE_PICK_GAP_Y := 2.0

const TOOL_LABELS := ["查看", "草地", "森林", "水域", "蓝图", "食物", "居民", "山地"]
const TOOL_HINTS := [
	"点击居民、房屋、仓库、知识塔或矿场，查看持有物资、工作目标与当前状态。",
	"铺回浅绿色草地。拖动可连续绘制，也会覆盖森林或水域。",
	"长出深绿色森林，林间会结出浆果，也是居民砍伐木材的来源。",
	"拖出蓝色湖泊或河流；冲毁沿途房屋、工地，淹死居民。",
	"在陆地上放下 3×3 蓝图；可在下方切换房屋、仓库、知识塔或矿场，居民会先收集木材再施工。",
	"在草地或森林放一丛浆果。饥饿的居民会自己过来采摘。",
	"创造一位新的红色居民。他会自己找食物、盖房子、回家睡觉。",
	"绘制山地（可通行、2 倍移动成本、不可建造）；切换到石料/铁矿可在已有山地上单独放置矿点。"
]
const TOOL_SPEC_KEYS := ["inspect", "grass", "forest", "water", "house", "food", "person", "mountain"]

# 房屋图集：assets/house/house_sheet.png 由 house.aseprite 导出（7 帧 × 32×32，横向排列）。
# 运行时直接读取 PNG，不依赖 Godot 导入缓存；裁掉所有帧共有的透明边后按整数 2 倍放大。
const HOUSE_SHEET_PATH := "res://assets/house/house_sheet.png"
const HOUSE_SRC_FRAME := 32
const HOUSE_CROP := Rect2i(5, 3, 23, 27)
const HOUSE_DRAW_SIZE := Vector2(46.0, 54.0)
const HOUSE_DRAW_OFFSET := Vector2(7.0, 3.0)
const HOUSE_BLUEPRINT_FRAME := 0
const HOUSE_FINAL_FRAME := 5

# 仓库图集：assets/storehouse/storehouse_sheet.png 由 storehouse.aseprite 导出（6 帧 × 32×32）。
const STOREHOUSE_SHEET_PATH := "res://assets/storehouse/storehouse_sheet.png"
const STOREHOUSE_SRC_FRAME := 32
const STOREHOUSE_CROP := Rect2i(4, 3, 24, 27)
const STOREHOUSE_DRAW_SIZE := Vector2(48.0, 54.0)
const STOREHOUSE_DRAW_OFFSET := Vector2(6.0, 3.0)
const STOREHOUSE_FINAL_FRAME := 5

# 知识塔图集：assets/tower/magic_tower_sheet.png 由 magic_tower.aseprite 导出（7 帧 × 32×32）。
const TOWER_SHEET_PATH := "res://assets/tower/magic_tower_sheet.png"
const TOWER_SRC_FRAME := 32
const TOWER_CROP := Rect2i(10, 2, 13, 27)
const TOWER_DRAW_SIZE := Vector2(26.0, 54.0)
const TOWER_DRAW_OFFSET := Vector2(17.0, 3.0)
const TOWER_FINAL_FRAME := 6

# 矿场图集：assets/mine/miningfactory_sheet.png 由 miningfactory.aseprite 导出（单帧 32×32）。
const MINE_SHEET_PATH := "res://assets/mine/miningfactory_sheet.png"
const MINE_SRC_FRAME := 32
const MINE_CROP := Rect2i(1, 11, 31, 21)
const MINE_DRAW_SIZE := Vector2(62.0, 42.0)
const MINE_DRAW_OFFSET := Vector2(-1.0, 18.0)
const MINE_FINAL_FRAME := 0

# 科技与时代图像
const TECH_ICON_PATHS := {
	"axe": "res://assets/tech/axe.png",
	"hammer": "res://assets/tech/hammer.png",
	"box": "res://assets/tech/box.png",
	"wheat": "res://assets/tech/wheat.png",
	"book": "res://assets/tech/book.png",
	"gear": "res://assets/tech/gear.png",
	"scale": "res://assets/tech/scale.png"
}
const ERA_IMAGE_PATHS := {
	1: "res://assets/era/dawn.png",
	2: "res://assets/era/tribe.png",
	3: "res://assets/era/city.png"
}

# 蓝图类型
const BP_KINDS := ["house", "storehouse", "tower", "mine"]
const BP_LABELS := ["房屋", "仓库", "知识塔", "矿场"]
const BP_BTN_XS := [1108.0, 1160.0, 1212.0, 1274.0]
const BP_BTN_WS := [48.0, 48.0, 58.0, 48.0]
const BP_BTN_Y := 380.3
const BP_BTN_H := 21.9

# 第 8 神之手「山地」行的类型与笔刷按钮（与笔刷共用一行）
const MTN_BTN_XS := [1085.0, 1133.0, 1181.0]
const MTN_BTN_W := 44.0
const MTN_BTN_Y := 380.3
const MTN_BTN_H := 21.9
const MBRUSH_XS := [1258.0, 1290.0, 1322.0]
const MBRUSH_W := 28.0
const MBRUSH_Y := 380.3
const MBRUSH_H := 21.9
const MOUNTAIN_MODES := ["mountain", "stone", "iron"]
const MOUNTAIN_MODE_LABELS := ["山地", "石料", "铁矿"]

# 顶栏“时代/科技”入口与科技树弹窗
const TECH_BUTTON_RECT := Rect2(298.0, 82.0, 208.0, 44.0)
const TECH_MODAL_RECT := Rect2(150.0, 90.0, 1140.0, 706.0)
const TECH_MODAL_CLOSE := Rect2(1242.0, 102.0, 28.0, 28.0)
const TECH_COL_XS := [174.0, 542.0, 910.0]
const TECH_COL_W := 348.0
const TECH_CARD_TOP := 428.0
const TECH_CARD_H := 104.0
const TECH_CARD_GAP := 8.0

# ------------------------------------------------------------
# 颜色
# ------------------------------------------------------------

const C_BG := Color("#07101c")
const C_PANEL := Color("#0f1d31")
const C_PANEL_DEEP := Color("#0a1628")
const C_LINE := Color("#243a56")
const C_LINE_SOFT := Color("#1c3049")
const C_LINE_BRIGHT := Color("#3d5c82")
const C_TEXT := Color("#f2ead7")
const C_TEXT_SOFT := Color("#c6d4e5")
const C_MUTED := Color("#93a9c4")
const C_HINT := Color("#a7bad2")
const C_DIM := Color("#607b9b")
const C_DIM2 := Color("#8098b5")
const C_GOLD := Color("#ffd166")
const C_GOLD_DEEP := Color("#d99a2b")
const C_GOLD_PALE := Color("#ffe4a5")
const C_GREEN := Color("#9fd468")
const C_GREEN_BRIGHT := Color("#8bd863")
const C_RED := Color("#ff463a")
const C_DANGER := Color("#ff6b6b")
const C_ORANGE := Color("#ffb454")
const C_SKY := Color("#7cc0ff")
const C_BLUE := Color("#8fb8ff")
const C_PURPLE := Color("#c2a5ff")

# 世界调色板
const P_GRASS := Color("#a1d56a")
const P_GRASS_ALT := Color("#a8da70")
const P_GRASS_DARK := Color("#8dc55b")
const P_GRASS_BLADE := Color("#7ab84d")
const P_GRASS_HI := Color("#c4ef8d")
const P_WATER := Color("#3b8fe6")
const P_WATER_DARK := Color("#3485d8")
const P_WATER_DEEP := Color("#2c76c6")
const P_WATER_LIGHT := Color("#7dc2ff")
const P_BANK := Color("#c9eb9a")
const P_FOREST := Color("#1e6237")
const P_FOREST_ALT := Color("#1f673a")
const P_FOREST_DARK := Color("#174e2d")
const P_FOREST_MID := Color("#267443")
const P_FOREST_LIGHT := Color("#3a9357")
const P_FOREST_DEEP := Color("#123f25")
const P_TRUNK := Color("#5b3a24")
const P_BERRY := Color("#ffb13b")
const P_BERRY_HI := Color("#ffe08a")
const P_BERRY_DARK := Color("#a95f17")
const P_GLASS_GLOW := Color("#ffd166")
const P_MOUNTAIN := Color("#7f8798")
const P_MOUNTAIN_ALT := Color("#767e8f")
const P_MOUNTAIN_DARK := Color("#4d566a")
const P_MOUNTAIN_DEEP := Color("#343c4f")
const P_MOUNTAIN_LIGHT := Color("#aab3c5")
const P_SNOW := Color("#e8edf5")
const P_ORE_STONE := Color("#e6edf5")
const P_ORE_STONE_DARK := Color("#7d8ea8")
const P_ORE_IRON := Color("#ff9b54")
const P_ORE_IRON_DARK := Color("#8c3f22")
const P_ORE_IRON_HI := Color("#ffe0a8")
const P_RED := Color("#ff463a")
const P_RED_DARK := Color("#2a0a07")
const P_NIGHT := Color(7.0 / 255.0, 17.0 / 255.0, 48.0 / 255.0, 1.0)
const P_NIGHT_WARM := Color(255.0 / 255.0, 124.0 / 255.0, 70.0 / 255.0, 1.0)

# ------------------------------------------------------------
# 运行状态
# ------------------------------------------------------------

var sim = null

var font_ui: SystemFont
var font_bold: SystemFont
var font_mono: SystemFont
var font_mono_bold: SystemFont

var _bg_linear: GradientTexture2D
var _bg_glow_blue: GradientTexture2D
var _bg_glow_warm: GradientTexture2D
var _styles: Dictionary = {}
var _house_frames: Array[ImageTexture] = []
var _house_final_native: ImageTexture = null
var _storehouse_frames: Array[ImageTexture] = []
var _storehouse_final_native: ImageTexture = null
var _tower_frames: Array[ImageTexture] = []
var _tower_final_native: ImageTexture = null
var _mine_frames: Array[ImageTexture] = []
var _mine_final_native: ImageTexture = null
var _tech_icons: Dictionary = {}
var _era_images: Dictionary = {}
var _icon_specs: Dictionary = {}
var _legend_specs: Dictionary = {}
var _terrain_texture: ImageTexture = null
var _terrain_rev_seen: int = -1

# 玩法与播放
var _current_tool: String = "inspect"
var _brush_size: int = 1
var _speed: int = 1
var _last_speed: int = 1
var _paused: bool = false
var _sim_accumulator: float = 0.0
var _anim_time: float = 0.0

# 选择与交互
var _selected_type: String = ""
var _selected_id: int = -1
var _hover_button: String = ""
var _hover_canvas: bool = false
var _hover_tile: Vector2i = Vector2i(-1, -1)
var _hover_px: Vector2 = Vector2.ZERO
var _painting: bool = false
var _drag_tool: String = ""
var _last_paint_key: String = ""
var _btn_rects: Dictionary = {}
var _reset_armed_until: int = 0
var _last_cursor_shape: int = -1
var _blueprint_kind: String = "house"
var _mountain_mode: String = "mountain"

# 科技树弹窗
var _tech_open: bool = false
var _tech_hover: String = ""

# Toast
var _toast_text: String = ""
var _toast_tone: String = "info"
var _toast_start_ms: int = 0
var _toast_end_ms: int = 0
var _last_toast_text: String = ""
var _last_toast_ms: int = 0

# 自动模式 / 调试
var _args: PackedStringArray = PackedStringArray()
var _capture_mode: bool = false
var _my_seed: int = 0

# P1-Observer H1/H2：大世界镜头 / 小地图 / 地图模式（UI 状态，不入存档）
var _observer = null
var _h2 = null
var _panels = null
var _big_seed: int = 20261229
var _terrain_dims_seen: Vector2i = Vector2i(-1, -1)
var _world_clip: Control = null
var _world_paint: Control = null
var _overlay_paint: Control = null
var _draw_ci: CanvasItem = null

# P1-Observer 第二轮：H3 / A7 / H2 深化 / J1（全部为 UI 状态，不入存档）
var _h3_open: bool = false
var _h3_tab: String = "overview"
var _a7_open: bool = false
var _mode_menu_open: bool = false
var _j1_race_tex: Dictionary = {}
var _j1_biome_img: Dictionary = {}
var _j1_fish_tex: ImageTexture = null
var _j1_sheep_tex: ImageTexture = null
var _j1_job_tex: Dictionary = {}
var _j1_animal_cache: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_args = OS.get_cmdline_user_args()

	_setup_fonts()
	_setup_background()
	_load_house_sprites()
	_load_storehouse_sprites()
	_load_tower_sprites()
	_load_mine_sprites()
	_load_tech_art()
	_build_icon_specs()
	_observer = ObserverUI.new()
	_h2 = ObserverH2.new()
	_panels = ObserverPanels.new()
	_h2.setup(_observer)
	_load_j1_assets()
	_build_btn_rects()
	_setup_world_views()

	sim = Sim.new()
	_capture_mode = "--capture" in _args

	# 固定窗口标题（避免不同系统下过长）
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("微缩神明 · Pixel Genesis (Godot)")

	reset_game(true)

	if "--big" in _args and not _capture_mode:
		_toggle_world_mode()

	if _capture_mode:
		_paused = true
		_toast_text = ""
		_toast_end_ms = 0
		call_deferred("_run_capture_mode")
	else:
		_fit_window()

	set_process(true)


# ------------------------------------------------------------
# 字体 / 背景 / 样式
# ------------------------------------------------------------

func _sf(names: Array, weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


func _setup_fonts() -> void:
	var ui_names := ["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans SC", "PingFang SC", "SimHei", "Arial Unicode MS"]
	var mono_names := ["Cascadia Mono", "Consolas", "Courier New", "Microsoft YaHei UI", "SimHei"]
	font_ui = _sf(ui_names, 500)
	font_bold = _sf(ui_names, 700)
	font_mono = _sf(mono_names, 500)
	font_mono_bold = _sf(mono_names, 700)


func _gradient_texture(colors: Array, offsets: Array, radial: bool, from: Vector2, to: Vector2, w: int, h: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = w
	tex.height = h
	tex.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	tex.fill_from = from
	tex.fill_to = to
	return tex


func _setup_background() -> void:
	_bg_linear = _gradient_texture(
		[Color("#07111f"), Color("#08121f"), Color("#060d17")],
		[0.0, 0.55, 1.0],
		false, Vector2(0.5, 0.0), Vector2(0.5, 1.0), 8, 256
	)
	_bg_glow_blue = _gradient_texture(
		[Color(0.247, 0.455, 0.737, 0.24), Color(0.247, 0.455, 0.737, 0.0)],
		[0.0, 1.0],
		true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), 512, 512
	)
	_bg_glow_warm = _gradient_texture(
		[Color(1.0, 0.722, 0.337, 0.09), Color(1.0, 0.722, 0.337, 0.0)],
		[0.0, 1.0],
		true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), 512, 512
	)


func _load_sheet_frames(path: String, src_frame: int, crop: Rect2i, draw_size: Vector2, final_frame: int, label: String) -> Dictionary:
	# 直接读取 Aseprite 导出的横向图集，不依赖 Godot 的导入缓存。
	var frames: Array[ImageTexture] = []
	var native_final: ImageTexture = null
	var result := {"frames": frames, "native_final": native_final}
	var abs_path := ProjectSettings.globalize_path(path)
	var sheet := Image.load_from_file(abs_path)
	if sheet == null:
		push_error("无法读取%s图集：%s" % [label, abs_path])
		return result
	if sheet.get_height() != src_frame or sheet.get_width() % src_frame != 0:
		push_error("%s图集尺寸不符合 %d×%d 横向帧：%s" % [label, src_frame, src_frame, str(sheet.get_size())])
		return result
	var frame_count := sheet.get_width() / src_frame
	var final_idx := clampi(final_frame, 0, frame_count - 1)
	for i in range(frame_count):
		var src := sheet.get_region(Rect2i(i * src_frame, 0, src_frame, src_frame))
		if i == final_idx:
			native_final = ImageTexture.create_from_image(src)
		var cropped := src.get_region(crop)
		cropped.resize(int(draw_size.x), int(draw_size.y), Image.INTERPOLATE_NEAREST)
		frames.append(ImageTexture.create_from_image(cropped))
	result["frames"] = frames
	result["native_final"] = native_final
	return result


func _load_house_sprites() -> void:
	var loaded := _load_sheet_frames(HOUSE_SHEET_PATH, HOUSE_SRC_FRAME, HOUSE_CROP, HOUSE_DRAW_SIZE, HOUSE_FINAL_FRAME, "房屋")
	_house_frames.assign(loaded["frames"])
	_house_final_native = loaded["native_final"]


func _load_storehouse_sprites() -> void:
	var loaded := _load_sheet_frames(STOREHOUSE_SHEET_PATH, STOREHOUSE_SRC_FRAME, STOREHOUSE_CROP, STOREHOUSE_DRAW_SIZE, STOREHOUSE_FINAL_FRAME, "仓库")
	_storehouse_frames.assign(loaded["frames"])
	_storehouse_final_native = loaded["native_final"]


func _load_tower_sprites() -> void:
	var loaded := _load_sheet_frames(TOWER_SHEET_PATH, TOWER_SRC_FRAME, TOWER_CROP, TOWER_DRAW_SIZE, TOWER_FINAL_FRAME, "知识塔")
	_tower_frames.assign(loaded["frames"])
	_tower_final_native = loaded["native_final"]


func _load_mine_sprites() -> void:
	var loaded := _load_sheet_frames(MINE_SHEET_PATH, MINE_SRC_FRAME, MINE_CROP, MINE_DRAW_SIZE, MINE_FINAL_FRAME, "矿场")
	_mine_frames.assign(loaded["frames"])
	_mine_final_native = loaded["native_final"]


func _load_ui_texture(path: String) -> ImageTexture:
	var abs_path := ProjectSettings.globalize_path(path)
	var img := Image.load_from_file(abs_path)
	if img == null:
		push_error("无法读取图像：" + abs_path)
		return null
	return ImageTexture.create_from_image(img)


func _load_tech_art() -> void:
	for key in TECH_ICON_PATHS:
		var tex := _load_ui_texture(String(TECH_ICON_PATHS[key]))
		if tex != null:
			_tech_icons[key] = tex
	for era in ERA_IMAGE_PATHS:
		var tex2 := _load_ui_texture(String(ERA_IMAGE_PATHS[era]))
		if tex2 != null:
			_era_images[int(era)] = tex2


## J1 最小资产（assets/j1/**，Aseprite 导出）：缺省不崩溃，回退到原有绘制。
func _load_optional_image(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	return img


func _load_optional_texture(path: String) -> ImageTexture:
	var img := _load_optional_image(path)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)


func _load_j1_assets() -> void:
	# 三族小人（12×16）
	for rid in ["human", "fairy", "orc"]:
		var tex := _load_optional_texture("res://assets/j1/races/%s_sheet.png" % rid)
		if tex != null:
			_j1_race_tex[rid] = tex
	# 新群系装饰贴花（20×20，烘焙进地形底图；legacy 的 biome_map 为空，不受影响）
	for bid in ["lake", "alpine", "wetland", "hills", "forest", "grassland"]:
		var img := _load_optional_image("res://assets/j1/biomes/%s_sheet.png" % bid)
		if img != null and img.get_width() >= 20 and img.get_height() >= 20:
			_j1_biome_img[bid] = img
	# 动物（12×8 / 14×12）
	_j1_fish_tex = _load_optional_texture("res://assets/j1/animals/fish_sheet.png")
	_j1_sheep_tex = _load_optional_texture("res://assets/j1/animals/sheep_sheet.png")
	# 职业徽记（12×12；门廊工作点/户主职业的可视化）
	for jid in ["woodcutter", "carpenter", "toolmaker", "fisher", "hunter", "herder", "cook", "scholar", "forager"]:
		var jtex := _load_optional_texture("res://assets/j1/jobs/%s_sheet.png" % jid)
		if jtex != null:
			_j1_job_tex[jid] = jtex


func _mode_pick_rect(idx: int) -> Rect2:
	var col := idx % 2
	var row := int(idx / 2)
	return Rect2(
		MODE_PICK_X + float(col) * (MODE_PICK_W + MODE_PICK_GAP_X),
		MODE_PICK_Y + float(row) * (MODE_PICK_H + MODE_PICK_GAP_Y),
		MODE_PICK_W, MODE_PICK_H
	)


func _style(bg: Color, border: Color, radius: int = 4, border_width: int = 1) -> StyleBoxFlat:
	var key := "%s|%s|%d|%d" % [bg.to_html(true), border.to_html(true), radius, border_width]
	if _styles.has(key):
		return _styles[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	_styles[key] = sb
	return sb


func _panel(rect: Rect2, radius: int = 8) -> void:
	var ci: CanvasItem = _draw_ci if _draw_ci != null else self
	ci.draw_style_box(_style(C_PANEL, C_LINE, radius, 1), rect)


func _fit_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var s := minf(1.0, minf((float(usable.size.x) - 64.0) / DESIGN_W, (float(usable.size.y) - 112.0) / DESIGN_H))
	var w := 1440
	var h := 900
	if s < 0.995:
		w = int(round(DESIGN_W * s))
		h = int(round(DESIGN_H * s))
	DisplayServer.window_set_size(Vector2i(w, h))
	var win_size := DisplayServer.window_get_size()
	var target := usable.position + Vector2i((usable.size.x - win_size.x) / 2, (usable.size.y - win_size.y) / 2)
	DisplayServer.window_set_position(target)


func _build_btn_rects() -> void:
	_btn_rects.clear()
	for i in range(8):
		var col := i % 4
		var row := int(i / 4)
		_btn_rects["tool_%d" % i] = Rect2(
			TOOL_GRID_X + float(col) * (TOOL_W + TOOL_GAP),
			TOOL_GRID_Y + float(row) * (TOOL_H + TOOL_GAP),
			TOOL_W, TOOL_H
		)
	var brush_sizes := [1, 3, 5]
	for i in range(3):
		_btn_rects["brush_%d" % brush_sizes[i]] = Rect2(BRUSH_XS[i], BRUSH_Y, BRUSH_W, BRUSH_H)
	for i in range(BP_KINDS.size()):
		_btn_rects["bp_%s" % BP_KINDS[i]] = Rect2(BP_BTN_XS[i], BP_BTN_Y, BP_BTN_WS[i], BP_BTN_H)
	for i in range(MOUNTAIN_MODES.size()):
		_btn_rects["mtn_%s" % MOUNTAIN_MODES[i]] = Rect2(MTN_BTN_XS[i], MTN_BTN_Y, MTN_BTN_W, MTN_BTN_H)
	var mbrush_sizes := [1, 3, 5]
	for i in range(3):
		_btn_rects["mbrush_%d" % mbrush_sizes[i]] = Rect2(MBRUSH_XS[i], MBRUSH_Y, MBRUSH_W, MBRUSH_H)
	var speed_ids := [0, 1, 2, 4]
	for i in range(4):
		_btn_rects["speed_%d" % speed_ids[i]] = Rect2(SPEED_BTN_XS[i], SPEED_BTN_Y, SPEED_BTN_WS[i], SPEED_BTN_H)
	_btn_rects["skip"] = SKIP_RECT
	_btn_rects["reset"] = RESET_RECT
	_btn_rects["tech"] = TECH_BUTTON_RECT
	_btn_rects["world"] = WORLD_BTN_RECT
	# 大世界底部控制条：地图模式选择器（◀ 名称 ▾ ▶）/ 观察台 / 调试 / 区域切换。
	_btn_rects["mode_prev"] = Rect2(58.0, 764.0, 24.0, 24.0)
	_btn_rects["mode_menu"] = Rect2(84.0, 764.0, 140.0, 24.0)
	_btn_rects["mode_next"] = Rect2(226.0, 764.0, 24.0, 24.0)
	_btn_rects["h3_toggle"] = Rect2(368.0, 764.0, 76.0, 24.0)
	_btn_rects["a7_toggle"] = Rect2(450.0, 764.0, 68.0, 24.0)
	var mode_defs: Array = _observer.mode_defs()
	for i in range(mode_defs.size()):
		var mid := String(mode_defs[i]["id"])
		_btn_rects["modepick_" + mid] = _mode_pick_rect(i)
	for i in range(_observer.region_button_count()):
		_btn_rects["region_%d" % i] = Rect2(
			ObserverUI.REGION_BTN_X + float(i) * (ObserverUI.REGION_BTN_W + ObserverUI.REGION_BTN_GAP),
			ObserverUI.FOOTER_Y, ObserverUI.REGION_BTN_W, ObserverUI.REGION_BTN_H
		)
	# H3 面板页签/关闭 + A7 调试按钮（布局由 observer_panels.gd 持有）
	_btn_rects.merge(_panels.button_rects())


func _brush_enabled() -> bool:
	return sim != null and sim.is_terrain_tool(_current_tool)


func _button_is_enabled(key: String) -> bool:
	if key.begins_with("brush_"):
		return _brush_enabled()
	if key.begins_with("bp_"):
		return _current_tool == "house"
	if key.begins_with("mtn_"):
		return _current_tool == "mountain"
	if key.begins_with("mbrush_"):
		return _current_tool == "mountain"
	return true


func _button_at(pos: Vector2) -> String:
	for key in _btn_rects:
		if _a7_open:
			if not key.begins_with("a7_"):
				continue
		elif key.begins_with("a7_"):
			continue
		if _mode_menu_open:
			if not (key.begins_with("modepick_") or key == "mode_menu" or key == "mode_prev" or key == "mode_next"):
				continue
		elif key.begins_with("modepick_"):
			continue
		if (key.begins_with("mode_") or key.begins_with("region_")) and not _is_big():
			continue
		# H3 打开时右侧抽屉覆盖了神之手/观察台/日志卡片：隐藏的旧按钮不再响应点击。
		if _is_big() and _h3_open and (key.begins_with("tool_") or key.begins_with("brush_") or key.begins_with("bp_") or key.begins_with("mtn_") or key.begins_with("mbrush_")):
			continue
		if key == "h3_toggle" or key == "a7_toggle":
			if not _is_big():
				continue
		elif (key.begins_with("h3_") or key.begins_with("h3tab_")) and (not _is_big() or not _h3_open):
			continue
		if key.begins_with("brush_") and (not _brush_enabled() or _current_tool == "mountain"):
			continue
		if key.begins_with("bp_") and _current_tool != "house":
			continue
		if (key.begins_with("mtn_") or key.begins_with("mbrush_")) and _current_tool != "mountain":
			continue
		if (_btn_rects[key] as Rect2).has_point(pos):
			return key
	return ""

# ------------------------------------------------------------
# 游戏状态 / 播放控制
# ------------------------------------------------------------

func _is_big() -> bool:
	return sim != null and sim.is_big_world()


func _world_px_size() -> Vector2:
	return Vector2(float(sim.cols) * float(Sim.TILE), float(sim.rows) * float(Sim.TILE))


## H1 大世界入口：在 legacy 48×30 与 6 区 144×60（500 人）之间切换。
## UI 观察状态只保存在 main/_observer，不写入 sim / save。
func _toggle_world_mode() -> void:
	if sim == null:
		return
	if sim.is_big_world():
		sim.configure_world_mode("legacy")
		_observer.end_big()
		_show_toast("已切回小世界（legacy 48×30）：默认 6 系统 / v1，无 Eco/Pop。", "info")
	else:
		var res: Dictionary = sim.configure_big_world({
			"seed": _big_seed,
			"population": 500,
			"population_hz": 5.0,
			"ecology": true,
			"ecology_hz": 1.0,
			"population_systems": true,
			"population_systems_hz": 1.0,
			"polities": 1,
			"auto_marry": true,
			"race_mix": {"human": 1.0, "fairy": 1.0, "orc": 1.0},
		})
		if not bool(res.get("ok", false)):
			_show_toast("大世界生成失败：%s" % String(res.get("reason", "未知原因")), "warn")
		else:
			_observer.begin_big(sim)
			_show_toast("大世界已启用 Eco+Pop：6 区 · 144×60 · %d 位居民（三族/家庭/职业）。H 观察台 · F9 调试 · 右键拖动平移 · 滚轮缩放。" % int(res.get("persons", 0)), "info")
	_after_world_switch()
	queue_redraw()


func _after_world_switch() -> void:
	_current_tool = "inspect"
	_brush_size = 1
	_speed = 1
	_last_speed = 1
	_paused = false
	_sim_accumulator = 0.0
	_selected_type = ""
	_selected_id = -1
	_painting = false
	_drag_tool = ""
	_last_paint_key = ""
	_hover_button = ""
	_hover_canvas = false
	_reset_armed_until = 0
	_tech_open = false
	_tech_hover = ""
	_last_cursor_shape = -1
	_mode_menu_open = false
	_a7_open = false
	_h3_open = _is_big()
	_h3_tab = "overview"
	_j1_animal_cache = {}
	if _h2 != null:
		_h2.reset()
	if _panels != null:
		_panels.reset()


func reset_game(initial: bool) -> void:
	sim.reset()
	_current_tool = "inspect"
	_brush_size = 1
	_speed = 1
	_last_speed = 1
	_paused = false
	_sim_accumulator = 0.0
	_selected_type = ""
	_selected_id = -1
	_painting = false
	_drag_tool = ""
	_last_paint_key = ""
	_hover_button = ""
	_hover_canvas = false
	_reset_armed_until = 0
	_blueprint_kind = "house"
	_mountain_mode = "mountain"
	_tech_open = false
	_tech_hover = ""
	_last_toast_text = ""
	_last_toast_ms = 0
	if _observer != null:
		if sim.is_big_world():
			_observer.begin_big(sim)
		else:
			_observer.end_big()
	_mode_menu_open = false
	_a7_open = false
	_h3_open = _is_big()
	_h3_tab = "overview"
	_j1_animal_cache = {}
	if _h2 != null:
		_h2.reset()
	if _panels != null:
		_panels.reset()
	var msg := "新世界已生成。点「查看」认识一下居民吧。" if initial else "世界已重新生成。"
	if sim.is_big_world():
		msg = "大世界已重新生成：6 区 · 144×60 · %d 位居民（Eco+Pop 保持启用）。" % sim.persons.size()
	_show_toast(msg, "info")
	_last_cursor_shape = -1
	queue_redraw()


func _toggle_pause() -> void:
	if _paused:
		_paused = false
		_speed = _last_speed if _last_speed > 0 else 1
	else:
		_last_speed = _speed if _speed > 0 else 1
		_paused = true
	_sim_accumulator = 0.0


func _set_playback(n: int) -> void:
	if n != 1 and n != 2 and n != 4:
		return
	_paused = false
	_speed = n
	_last_speed = n
	_sim_accumulator = 0.0


func _jump_time() -> void:
	sim.jump_time()
	_sim_accumulator = 0.0
	_validate_selection()


func _handle_reset_click() -> void:
	var now := Time.get_ticks_msec()
	if now < _reset_armed_until:
		_reset_armed_until = 0
		reset_game(false)
	else:
		_reset_armed_until = now + 2800


func _select_tool(tool: String) -> void:
	if Sim.TOOL_IDS.find(tool) == -1:
		return
	_current_tool = tool
	_painting = false
	_drag_tool = ""
	_last_paint_key = ""


func _select_brush(n: int) -> void:
	if n == 1 or n == 3 or n == 5:
		_brush_size = n
		_last_paint_key = ""


func _handle_button(key: String) -> void:
	if key.begins_with("tool_"):
		var idx := int(key.substr(5))
		if idx >= 0 and idx < Sim.TOOL_IDS.size():
			_select_tool(Sim.TOOL_IDS[idx])
	elif key.begins_with("brush_"):
		if _button_is_enabled(key):
			_select_brush(int(key.substr(6)))
	elif key.begins_with("bp_"):
		var kind := key.substr(3)
		if BP_KINDS.has(kind):
			_blueprint_kind = kind
			_current_tool = "house"
			_hover_button = ""
	elif key.begins_with("mtn_"):
		var mmode := key.substr(4)
		if MOUNTAIN_MODES.has(mmode):
			_mountain_mode = mmode
			_current_tool = "mountain"
			_hover_button = ""
	elif key.begins_with("mbrush_"):
		if _button_is_enabled(key):
			_select_brush(int(key.substr(7)))
	elif key == "tech":
		_toggle_tech_modal()
	elif key.begins_with("speed_"):
		var n := int(key.substr(6))
		if n == 0:
			_toggle_pause()
		else:
			_set_playback(n)
	elif key == "skip":
		_jump_time()
	elif key == "reset":
		_handle_reset_click()
	elif key == "world":
		_toggle_world_mode()
	elif key == "mode_prev" or key == "mode_next":
		if _is_big():
			_observer.cycle_mode(sim, -1 if key == "mode_prev" else 1)
			_h2.update_legend(sim, _observer)
	elif key == "mode_menu":
		_mode_menu_open = not _mode_menu_open
	elif key.begins_with("modepick_"):
		if _is_big():
			_observer.set_mode(sim, key.substr(9))
			_mode_menu_open = false
			_h2.update_legend(sim, _observer)
	elif key == "h3_toggle":
		if _is_big():
			_h3_open = not _h3_open
			if _panels != null:
				_panels.invalidate_h3()
	elif key == "h3_close":
		_h3_open = false
	elif key.begins_with("h3tab_"):
		_h3_tab = key.substr(6)
		if _panels != null:
			_panels.invalidate_h3()
	elif key == "a7_toggle":
		_toggle_a7()
	elif key == "a7_close":
		_a7_open = false
	elif key == "a7_pause":
		_toggle_pause()
	elif key.begins_with("a7_speed_"):
		_set_debug_speed(int(key.substr(9)))
	elif key.begins_with("a7_step_"):
		var st := key.substr(8)
		_debug_step(1 if st == "s" else (30 if st == "1" else 300))
	elif key == "a7_export":
		_a7_export()
	elif key.begins_with("region_"):
		if _is_big():
			_observer.center_on_region(sim, int(key.substr(7)))
			if _panels != null:
				_panels.invalidate_h3()
	queue_redraw()


func _toggle_tech_modal() -> void:
	_tech_open = not _tech_open
	if _tech_open:
		_a7_open = false
		_mode_menu_open = false
	_tech_hover = ""
	_hover_button = ""
	_hover_canvas = false
	_painting = false
	_drag_tool = ""
	_set_cursor(Input.CURSOR_ARROW)


func _toggle_a7() -> void:
	_a7_open = not _a7_open
	if _a7_open:
		_tech_open = false
		_mode_menu_open = false
		_panels.reset_charts()
	_hover_button = ""
	_hover_canvas = false
	_painting = false
	_drag_tool = ""
	_set_cursor(Input.CURSOR_ARROW)


func _set_debug_speed(n: int) -> void:
	_paused = false
	_speed = maxi(1, n)
	_last_speed = _speed
	_sim_accumulator = 0.0


func _debug_step(steps: int) -> void:
	# 单步前先暂停，保证每次点击推进恰好的模拟步数（A7 调试）。
	_paused = true
	if _speed <= 0:
		_speed = 1
	_last_speed = _speed
	_sim_accumulator = 0.0
	for i in range(steps):
		sim.step_once(Sim.SIM_STEP)
	_validate_selection()


func _a7_export() -> void:
	var res: Dictionary = _panels.export_state(sim)
	if bool(res.get("ok", false)):
		_show_toast("已导出只读状态：%s（%d 字节 · 存档版本 v%d）" % [String(res.get("path", "")), int(res.get("bytes", 0)), int(res.get("version", 0))], "good")
	else:
		_show_toast("导出失败：%s" % String(res.get("reason", "")), "warn")


func _close_tech_modal() -> void:
	if _tech_open:
		_tech_open = false
		_tech_hover = ""
		_hover_canvas = false
		_set_cursor(Input.CURSOR_ARROW)


func _validate_selection() -> void:
	if _selected_type == "person":
		if not sim.person_by_id.has(_selected_id):
			_selected_type = ""
			_selected_id = -1
	elif _selected_type == "house":
		if not sim.house_by_id.has(_selected_id):
			_selected_type = ""
			_selected_id = -1
	elif _selected_type == "structure":
		if not sim.structure_by_id.has(_selected_id):
			_selected_type = ""
			_selected_id = -1


func _clear_selection() -> void:
	_selected_type = ""
	_selected_id = -1


func _select_person(p) -> void:
	if p == null:
		return
	_selected_type = "person"
	_selected_id = p.id
	if _is_big() and _panels != null:
		_h3_open = true
		_h3_tab = "person"
		_panels.invalidate_h3()


func _select_house(house) -> void:
	if house == null:
		return
	_selected_type = "house"
	_selected_id = house.id


func _select_structure(st) -> void:
	if st == null:
		return
	_selected_type = "structure"
	_selected_id = st.id


func _kind_label(kind: String) -> String:
	match kind:
		"storehouse":
			return "仓库"
		"tower":
			return "知识塔"
		"mine":
			return "矿场"
		_:
			return "房屋"


func _show_toast(text: String, tone: String = "info") -> void:
	var now := Time.get_ticks_msec()
	if text == _last_toast_text and now - _last_toast_ms < 850:
		return
	_last_toast_text = text
	_last_toast_ms = now
	_toast_text = text
	_toast_tone = tone
	_toast_start_ms = now
	_toast_end_ms = now + 2200


func _consume_sim_events() -> void:
	while not sim.pending_toasts.is_empty():
		var ev: Dictionary = sim.pending_toasts.pop_front()
		_show_toast(String(ev.get("text", "")), String(ev.get("tone", "info")))


func _process(delta: float) -> void:
	_anim_time += delta

	if not _paused and _speed > 0 and not _capture_mode:
		_sim_accumulator += minf(delta, 0.1) * float(_speed)
		var steps := 0
		while _sim_accumulator >= Sim.SIM_STEP and steps < 16:
			sim.simulate(Sim.SIM_STEP)
			_sim_accumulator -= Sim.SIM_STEP
			steps += 1
		if steps >= 16:
			_sim_accumulator = 0.0
	elif _paused or _speed <= 0:
		_sim_accumulator = 0.0

	_consume_sim_events()
	_validate_selection()
	if _h2 != null and _is_big():
		_h2.tick(sim, _observer)
	if _panels != null:
		_panels.tick(self)
	queue_redraw()


# ------------------------------------------------------------
# 输入
# ------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if _capture_mode:
		return
	var ui_modal: bool = _a7_open or _mode_menu_open
	if event is InputEventMouseMotion and ui_modal:
		_update_hover(event.position)
		queue_redraw()
		accept_event()
		return
	if event is InputEventMouseButton and ui_modal:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_pointer_press(event.position)
			else:
				_on_pointer_release(event.position)
		accept_event()
		return
	if event is InputEventMouseMotion:
		if _is_big() and not _tech_open and (event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)) != 0:
			# 拖动手感：向右拖，地图内容跟着向右走（镜头向左移）。
			_observer.pan_screen(sim, event.relative)
			_update_hover(event.position)
			_painting = false
			queue_redraw()
			accept_event()
			return
		_on_pointer_motion(event.position, event.button_mask)
		accept_event()
	elif event is InputEventMouseButton:
		if _is_big() and not _tech_open and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if event.pressed:
				_observer.zoom_at(sim, 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, event.position)
				_update_hover(event.position)
				queue_redraw()
			accept_event()
			return
		if _is_big() and not _tech_open and (event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE):
			_update_hover(event.position)
			_painting = false
			queue_redraw()
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_pointer_press(event.position)
			else:
				_on_pointer_release(event.position)
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _a7_open:
			var handled_a7 := true
			match event.keycode:
				KEY_F9, KEY_ESCAPE:
					_a7_open = false
				KEY_F11:
					_toggle_fullscreen()
				KEY_SPACE:
					_toggle_pause()
				_:
					handled_a7 = false
			if handled_a7:
				queue_redraw()
				get_viewport().set_input_as_handled()
			return
		if _tech_open:
			var handled_tech := true
			match event.keycode:
				KEY_T, KEY_ESCAPE:
					_close_tech_modal()
				KEY_F11:
					_toggle_fullscreen()
				_:
					handled_tech = false
			if handled_tech:
				queue_redraw()
				get_viewport().set_input_as_handled()
			return
		var handled := true
		match event.keycode:
			KEY_SPACE:
				_toggle_pause()
			KEY_1:
				_select_tool(Sim.TOOL_IDS[0])
			KEY_2:
				_select_tool(Sim.TOOL_IDS[1])
			KEY_3:
				_select_tool(Sim.TOOL_IDS[2])
			KEY_4:
				_select_tool(Sim.TOOL_IDS[3])
			KEY_5:
				_select_tool(Sim.TOOL_IDS[4])
			KEY_6:
				_select_tool(Sim.TOOL_IDS[5])
			KEY_7:
				_select_tool(Sim.TOOL_IDS[6])
			KEY_8:
				_select_tool(Sim.TOOL_IDS[7])
			KEY_N:
				_jump_time()
			KEY_T:
				_toggle_tech_modal()
			KEY_ESCAPE:
				if _mode_menu_open:
					_mode_menu_open = false
				else:
					_clear_selection()
			KEY_H:
				if _is_big():
					_h3_open = not _h3_open
					if _panels != null:
						_panels.invalidate_h3()
			KEY_F9:
				_toggle_a7()
			KEY_F2:
				_toggle_world_mode()
			KEY_F11:
				_toggle_fullscreen()
			_:
				if _is_big() and event.keycode >= KEY_F1 and event.keycode <= KEY_F6:
					_observer.center_on_region(sim, int(event.keycode - KEY_F1))
				elif _is_big() and event.keycode == KEY_G:
					_observer.cycle_mode(sim, 1)
					_h2.update_legend(sim, _observer)
				elif _is_big() and event.keycode == KEY_HOME:
					_observer.fit_world(sim)
				elif _is_big() and event.keycode == KEY_EQUAL:
					_observer.zoom_at(sim, 1, CANVAS_RECT.get_center())
				elif _is_big() and event.keycode == KEY_MINUS:
					_observer.zoom_at(sim, -1, CANVAS_RECT.get_center())
				elif _is_big() and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_D, KEY_W, KEY_S]:
					var pan := Vector2.ZERO
					if event.keycode == KEY_LEFT or event.keycode == KEY_A:
						pan.x -= 40.0
					elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
						pan.x += 40.0
					elif event.keycode == KEY_UP or event.keycode == KEY_W:
						pan.y -= 40.0
					elif event.keycode == KEY_DOWN or event.keycode == KEY_S:
						pan.y += 40.0
					_observer.pan_world(sim, pan)
				else:
					handled = false
		if handled:
			queue_redraw()
			get_viewport().set_input_as_handled()


func _toggle_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_fit_window()
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _set_cursor(shape: int) -> void:
	if shape == _last_cursor_shape:
		return
	_last_cursor_shape = shape
	Input.set_default_cursor_shape(shape)


func _canvas_local(pos: Vector2) -> Vector2:
	return pos - CANVAS_POS


func _screen_to_world(pos: Vector2) -> Vector2:
	if _observer != null and _observer.active:
		return _observer.screen_to_world(sim, pos)
	return pos - CANVAS_POS


func _tile_from_canvas_local(local: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(local.x / float(Sim.TILE))), 0, sim.cols - 1),
		clampi(int(floor(local.y / float(Sim.TILE))), 0, sim.rows - 1)
	)


func _update_hover(pos: Vector2) -> void:
	_hover_button = _button_at(pos)
	if _a7_open or _tech_open or _mode_menu_open:
		_hover_canvas = false
		_set_cursor(Input.CURSOR_POINTING_HAND if _hover_button != "" else Input.CURSOR_ARROW)
		return
	var over_minimap: bool = _is_big() and ObserverUI.MINIMAP_FRAME.has_point(pos)
	var inside_canvas := CANVAS_RECT.has_point(pos) and not over_minimap
	_hover_canvas = inside_canvas
	if inside_canvas:
		_hover_px = _screen_to_world(pos)
		_hover_tile = _tile_from_canvas_local(_hover_px)

	var shape := Input.CURSOR_ARROW
	if _hover_button != "" and _button_is_enabled(_hover_button):
		shape = Input.CURSOR_POINTING_HAND
	elif over_minimap:
		shape = Input.CURSOR_POINTING_HAND
	elif _hover_canvas:
		shape = Input.CURSOR_POINTING_HAND if _current_tool == "inspect" else Input.CURSOR_CROSS
	_set_cursor(shape)


func _on_pointer_motion(pos: Vector2, button_mask: int) -> void:
	if _a7_open or _mode_menu_open:
		_update_hover(pos)
		queue_redraw()
		return
	if _tech_open:
		_tech_hover = _tech_hit_test(pos)
		_hover_button = ""
		_hover_canvas = false
		_painting = false
		_set_cursor(Input.CURSOR_POINTING_HAND if _tech_hover != "" else Input.CURSOR_ARROW)
		queue_redraw()
		return
	_update_hover(pos)
	if _painting:
		if (button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_painting = false
			_last_paint_key = ""
		elif _hover_canvas:
			if _drag_tool == "food":
				_apply_food_at(_hover_tile, false)
			elif sim.is_terrain_tool(_drag_tool):
				_apply_terrain_at(_hover_tile)
		else:
			_last_paint_key = ""
	queue_redraw()


func _on_pointer_press(pos: Vector2) -> void:
	if _a7_open:
		_update_hover(pos)
		if _hover_button != "":
			_handle_button(_hover_button)
		elif not ObserverPanels.A7_RECT.has_point(pos):
			_a7_open = false
		queue_redraw()
		return
	if _mode_menu_open:
		_update_hover(pos)
		if _hover_button != "":
			_handle_button(_hover_button)
		else:
			_mode_menu_open = false
		queue_redraw()
		return
	if _tech_open:
		_handle_tech_click(pos)
		return
	_update_hover(pos)

	if _hover_button != "":
		_painting = false
		_handle_button(_hover_button)
		return

	if _is_big() and ObserverUI.MINIMAP_INNER.has_point(pos):
		_observer.center_on_world(sim, _observer.minimap_screen_to_world(sim, pos))
		queue_redraw()
		return

	if not _hover_canvas:
		return

	if _current_tool == "inspect":
		_select_at_point(_hover_px)
	elif _current_tool == "house":
		_apply_house_at(_hover_tile)
	elif _current_tool == "person":
		_apply_person_at(_hover_tile)
	elif _current_tool == "food":
		_painting = true
		_drag_tool = "food"
		_last_paint_key = ""
		_apply_food_at(_hover_tile, true)
	elif sim.is_terrain_tool(_current_tool):
		_painting = true
		_drag_tool = _current_tool
		_last_paint_key = ""
		_apply_terrain_at(_hover_tile)
	queue_redraw()


func _on_pointer_release(pos: Vector2) -> void:
	if _a7_open or _mode_menu_open:
		_update_hover(pos)
		return
	if _tech_open:
		return
	_update_hover(pos)
	if _painting:
		_painting = false
		_last_paint_key = ""
	queue_redraw()


# ------------------------------------------------------------
# 科技树弹窗
# ------------------------------------------------------------

func _tech_advance_rect(era: int) -> Rect2:
	return Rect2(TECH_COL_XS[era - 1], 388.0, TECH_COL_W, 26.0)


func _tech_card_rect(era: int, idx: int) -> Rect2:
	return Rect2(TECH_COL_XS[era - 1], TECH_CARD_TOP + float(idx) * (TECH_CARD_H + TECH_CARD_GAP), TECH_COL_W, TECH_CARD_H)


func _tech_hit_test(pos: Vector2) -> String:
	if not _tech_open:
		return ""
	if TECH_MODAL_CLOSE.has_point(pos):
		return "close"
	if not TECH_MODAL_RECT.has_point(pos):
		return ""
	for era in range(1, 4):
		if era == sim.era + 1 and sim.era < 3 and _tech_advance_rect(era).has_point(pos):
			return "advance" if sim.can_advance_era() else ""
		var ids: Array = sim.techs_for_era(era)
		for idx in range(ids.size()):
			var id: String = ids[idx]
			if _tech_card_rect(era, idx).has_point(pos):
				if bool(sim.get_tech_status(id)["can_start"]):
					return "tech:" + id
				return ""
	return ""


func _handle_tech_click(pos: Vector2) -> void:
	if TECH_MODAL_CLOSE.has_point(pos) or not TECH_MODAL_RECT.has_point(pos):
		_close_tech_modal()
		queue_redraw()
		return
	var hit := _tech_hit_test(pos)
	_tech_hover = hit
	if hit == "advance":
		if sim.advance_era():
			_tech_hover = ""
		queue_redraw()
		return
	if hit.begins_with("tech:"):
		var id := hit.substr(5)
		var res: Dictionary = sim.start_research(id)
		if not bool(res.get("ok", false)):
			_show_toast(String(res.get("reason", "现在不能研究。")), "warn")
		_tech_hover = _tech_hit_test(pos)
		queue_redraw()


func _tech_pill_colors(state: String) -> Array:
	match state:
		"researched":
			return [Color("#162b25"), Color("#3e6a52"), Color("#b8efcf")]
		"researching":
			return [Color("#241d3a"), Color("#6b59b0"), Color("#e1d6ff")]
		"available":
			return [Color("#2f2a1c"), Color("#75602e"), Color("#ffe09a")]
		"no_knowledge":
			return [Color("#2d281c"), Color("#4a4030"), Color("#cbb88f")]
		"busy":
			return [Color("#13243a"), Color("#344a68"), Color("#9db2cb")]
		_:
			return [Color("#112033"), Color("#2b405d"), Color("#7e95b0")]


func _draw_tech_pill(text: String, right_x: float, top_y: float, bg: Color, border: Color, fg: Color, size: int = 9) -> void:
	var w := _tw(text, font_ui, size) + 14.0
	_draw_ci.draw_style_box(_style(bg, border, 2, 1), Rect2(right_x - w, top_y, w, 20.0))
	_draw_ci.draw_string(font_ui, Vector2(right_x - w + 7.0, top_y + 14.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fg)


func _draw_tech_modal() -> void:
	_draw_ci.draw_rect(Rect2(0.0, 0.0, DESIGN_W, DESIGN_H), Color(3.0 / 255.0, 7.0 / 255.0, 14.0 / 255.0, 0.80))
	_panel(TECH_MODAL_RECT, 10)
	# 顶部光带
	_draw_ci.draw_rect(Rect2(180.0, 92.0, 1080.0, 2.0), Color(0.62, 0.53, 0.94, 0.22))
	_draw_ci.draw_string(font_bold, Vector2(180.0, 129.0), "时代与科技", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, C_TEXT)
	_draw_ci.draw_string(font_ui, Vector2(180.0, 151.0), "科技树 · 知识由居民与知识塔自动产出；没有选择研究时也会持续累积。", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#9fb2ca"))

	# 知识 / 当前研究
	var book_tex: ImageTexture = _tech_icons.get("book")
	if book_tex != null:
		_draw_ci.draw_texture_rect(book_tex, Rect2(854.0, 103.0, 38.0, 38.0), false)
	_draw_ci.draw_string(font_ui, Vector2(900.0, 119.0), "知识", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#9b8fc6"))
	_draw_ci.draw_string(font_mono_bold, Vector2(900.0, 143.0), str(int(floor(sim.knowledge))), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#e8ddff"))
	if sim.current_research != "":
		var rdef: Dictionary = Sim.TECH_DEFS[sim.current_research]
		var rtime := maxf(1.0, float(rdef["time"]))
		var rp := clampf(sim.research_progress / rtime, 0.0, 1.0)
		_draw_ci.draw_string(font_ui, Vector2(1002.0, 119.0), "当前研究", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#9b8fc6"))
		_draw_ci.draw_string(font_bold, Vector2(1002.0, 139.0), "%s  %d%%" % [String(rdef["name"]), int(round(rp * 100.0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#e8ddff"))
		_draw_ci.draw_rect(Rect2(1002.0, 148.0, 190.0, 4.0), Color("#26304f"))
		_draw_ci.draw_rect(Rect2(1002.0, 148.0, 190.0 * rp, 4.0), Color("#bca6ff"))
	else:
		_draw_ci.draw_string(font_ui, Vector2(1002.0, 130.0), "未选择研究", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#c7d3e3"))
		_draw_ci.draw_string(font_ui, Vector2(1002.0, 147.0), "知识会自动累积，等待投入科技。", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7f94ad"))

	# 关闭按钮
	var close_hover := _tech_hover == "close"
	_draw_ci.draw_style_box(_style(Color("#2a2030") if close_hover else Color("#101d31"), Color("#b07a6a") if close_hover else Color("#344b68"), 5, 1), TECH_MODAL_CLOSE)
	_draw_ci.draw_string(font_bold, Vector2(TECH_MODAL_CLOSE.position.x, TECH_MODAL_CLOSE.position.y + 20.0), "×", HORIZONTAL_ALIGNMENT_CENTER, TECH_MODAL_CLOSE.size.x, 18, Color("#f0d9d0") if close_hover else Color("#a9bbd3"))
	_draw_ci.draw_dashed_line(Vector2(176.0, 164.0), Vector2(1264.0, 164.0), C_LINE_SOFT, 1.0, 4.0, true)

	for era in range(1, 4):
		_draw_tech_era_column(era)

	# 底部提示
	_draw_ci.draw_string(font_ui, Vector2(180.0, 780.0), "点击“研究”卡片开始研究；同一时间只能研究一项。未选择研究时，知识仍会由居民自动产出。", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))
	_draw_ci.draw_string(font_mono, Vector2(1264.0 - _tw("T / Esc 关闭", font_mono, 10), 780.0), "T / Esc 关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))


func _draw_tech_era_column(era: int) -> void:
	var col_x: float = TECH_COL_XS[era - 1]
	var def: Dictionary = Sim.ERA_DEFS[era]
	var is_current: bool = era == sim.era
	var is_past: bool = era < sim.era
	# 列背景
	_draw_ci.draw_style_box(_style(Color(8.0 / 255.0, 17.0 / 255.0, 30.0 / 255.0, 0.62) if not is_current else Color(14.0 / 255.0, 24.0 / 255.0, 42.0 / 255.0, 0.78),
		Color("#5d4f9d") if is_current else Color("#22364f"), 6, 1), Rect2(col_x - 10.0, 178.0, TECH_COL_W + 20.0, 586.0))

	var era_tex: ImageTexture = _era_images.get(era)
	if era_tex != null:
		_draw_ci.draw_texture_rect(era_tex, Rect2(col_x + 2.0, 190.0, 58.0, 58.0), false)
	_draw_ci.draw_string(font_bold, Vector2(col_x + 70.0, 215.0), String(def["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, C_TEXT)
	_draw_ci.draw_string(font_mono, Vector2(col_x + 70.0, 232.0), String(def["kicker"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#9b8fc6"))

	var pill_text := "未解锁"
	if is_current:
		pill_text = "当前时代"
	elif is_past:
		pill_text = "已达成"
	var pill_cols: Array = [Color("#1e1838"), Color("#5d4f9d"), Color("#e1d6ff")] if is_current else ([Color("#162b25"), Color("#3e6a52"), Color("#b8efcf")] if is_past else [Color("#112033"), Color("#2b405d"), Color("#7e95b0")])
	_draw_tech_pill(pill_text, col_x + TECH_COL_W, 194.0, pill_cols[0], pill_cols[1], pill_cols[2], 9)

	_draw_ci.draw_dashed_line(Vector2(col_x, 256.0), Vector2(col_x + TECH_COL_W, 256.0), C_LINE_SOFT, 1.0, 3.0, true)

	if era > sim.era:
		_draw_ci.draw_string(font_ui, Vector2(col_x, 274.0), "进入条件", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fa7c3"))
		var reqs: Array = sim.get_era_requirements(era)
		for i in range(reqs.size()):
			var req: Dictionary = reqs[i]
			var ry := 290.0 + float(i) * 15.0
			var ok := bool(req["ok"])
			_draw_ci.draw_circle(Vector2(col_x + 5.0, ry - 3.5), 3.2, C_GREEN_BRIGHT if ok else Color("#ff9f8f"))
			_draw_ci.draw_string(font_ui, Vector2(col_x + 16.0, ry), String(req["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e6dfd3") if ok else Color("#c0b1aa"))
		# 时代推进 / 锁定按钮
		var btn := _tech_advance_rect(era)
		if era == sim.era + 1:
			var can_go: bool = sim.can_advance_era()
			var hover_go := _tech_hover == "advance" and can_go
			var go_bg := Color("#4a3b1c") if can_go else Color("#101c2d")
			var go_border := Color("#e7b64f") if can_go else Color("#2b405d")
			if hover_go:
				go_bg = Color("#5a4720")
				go_border = Color("#ffe4a5")
			_draw_ci.draw_style_box(_style(go_bg, go_border, 4, 1), btn)
			var go_label := ("进入%s" % String(def["name"])) if can_go else "条件未满足"
			_draw_ci.draw_string(font_bold, Vector2(btn.position.x, btn.position.y + 17.5), go_label, HORIZONTAL_ALIGNMENT_CENTER, btn.size.x, 12, C_GOLD_PALE if can_go else Color("#7187a3"))
		else:
			_draw_ci.draw_style_box(_style(Color("#0c1727"), Color("#243953"), 4, 1), btn)
			_draw_ci.draw_string(font_ui, Vector2(btn.position.x, btn.position.y + 17.0), "需先进入%s" % String(Sim.ERA_NAMES[era - 1]), HORIZONTAL_ALIGNMENT_CENTER, btn.size.x, 10, Color("#667e9b"))
	else:
		_draw_ci.draw_string(font_ui, Vector2(col_x, 274.0), "时代状态", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fa7c3"))
		var status_line := "起始时代 · 已开启" if era == 1 and is_current else ("当前时代 · 已开启" if is_current else "已达成并走过")
		_draw_ci.draw_circle(Vector2(col_x + 5.0, 290.5), 3.2, C_GREEN_BRIGHT)
		_draw_ci.draw_string(font_ui, Vector2(col_x + 16.0, 294.0), status_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e6dfd3"))
		var tag_lines := _wrap_text(String(def["tagline"]), font_ui, 10, TECH_COL_W - 16.0)
		for i in range(mini(tag_lines.size(), 2)):
			_draw_ci.draw_string(font_ui, Vector2(col_x + 16.0, 311.0 + float(i) * 15.0), tag_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#94a9c3"))

	var ids: Array = sim.techs_for_era(era)
	for idx in range(ids.size()):
		_draw_tech_card(era, idx, String(ids[idx]))


func _draw_tech_card(era: int, idx: int, id: String) -> void:
	var def: Dictionary = Sim.TECH_DEFS[id]
	var rect := _tech_card_rect(era, idx)
	var status: Dictionary = sim.get_tech_status(id)
	var state := String(status["state"])
	var can_start := bool(status["can_start"])
	var hovered := _tech_hover == "tech:" + id and can_start
	var bg := Color("#0b1728")
	var border := Color("#223650")
	if state == "researched":
		bg = Color("#0c1d1c")
		border = Color("#2f5748")
	elif state == "researching":
		bg = Color("#15152a")
		border = Color("#5d4f9d")
	elif can_start:
		bg = Color("#14233a") if hovered else Color("#101d31")
		border = Color("#e7b64f") if hovered else Color("#3c5272")
	elif state == "locked_era" or state == "locked":
		bg = Color("#091421")
		border = Color("#1d3048")
	_draw_ci.draw_style_box(_style(bg, border, 6, 1), rect)

	# 图标
	var icon_tex: ImageTexture = _tech_icons.get(String(def["icon"]))
	_draw_ci.draw_style_box(_style(Color("#091422"), Color("#223650"), 4, 1), Rect2(rect.position.x + 10.0, rect.position.y + 12.0, 48.0, 48.0))
	if icon_tex != null:
		_draw_ci.draw_texture_rect(icon_tex, Rect2(rect.position.x + 12.0, rect.position.y + 14.0, 44.0, 44.0), false)

	var title_color := C_TEXT
	if state == "researched":
		title_color = Color("#d9e9df")
	elif state == "locked_era" or state == "locked" or state == "no_knowledge" or state == "busy":
		title_color = Color("#9fb0c6")
	_draw_ci.draw_string(font_bold, Vector2(rect.position.x + 68.0, rect.position.y + 30.0), String(def["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, title_color)

	# 状态胶囊
	var pill_cols: Array = _tech_pill_colors(state)
	_draw_tech_pill(String(status["label"]), rect.position.x + rect.size.x - 10.0, rect.position.y + 12.0, pill_cols[0], pill_cols[1], pill_cols[2], 9)

	# 消耗与前置
	_draw_ci.draw_string(font_mono, Vector2(rect.position.x + 68.0, rect.position.y + 47.0), "知识 %d · %d 秒" % [int(def["cost"]), int(def["time"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffd98f") if state != "locked_era" and state != "locked" else Color("#8b7d68"))
	var pre_parts: Array[String] = []
	for pre in def["prereqs"]:
		pre_parts.append(String(Sim.TECH_DEFS[pre]["name"]))
	var pre_text := "前置：无" if pre_parts.is_empty() else "前置：" + "、".join(pre_parts)
	_draw_ci.draw_string(font_ui, Vector2(rect.position.x + 68.0, rect.position.y + 61.0), pre_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7f94ad"))

	# 效果（最多两行）
	var eff_lines := _wrap_text(String(def["effect"]), font_ui, 10, rect.size.x - 24.0)
	for i in range(mini(eff_lines.size(), 2)):
		_draw_ci.draw_string(font_ui, Vector2(rect.position.x + 12.0, rect.position.y + 79.0 + float(i) * 14.0), eff_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#b9c7d9") if state != "locked_era" else Color("#7e8fa6"))

	if state == "researching":
		var pr := clampf(float(status["progress"]), 0.0, 1.0)
		_draw_ci.draw_rect(Rect2(rect.position.x + 12.0, rect.position.y + 98.0, rect.size.x - 24.0, 3.0), Color("#26304f"))
		_draw_ci.draw_rect(Rect2(rect.position.x + 12.0, rect.position.y + 98.0, (rect.size.x - 24.0) * pr, 3.0), Color("#bca6ff"))


func _select_at_point(local: Vector2) -> void:
	var tile := _tile_from_canvas_local(local)
	var best = null
	var best_score := INF
	for p in sim.persons:
		if not p.alive or p.inside:
			continue
		var pt := Vector2i(int(floor(p.px / Sim.TILE)), int(floor(p.py / Sim.TILE)))
		var tile_hit := pt.x == tile.x and pt.y == tile.y
		var near: bool = absf(local.x - p.px) <= 10.0 and local.y >= p.py - 16.0 and local.y <= p.py + 10.0
		if not tile_hit and not near:
			continue
		var score := (0.0 if tile_hit else 1000.0) + absf(local.x - p.px) + absf(local.y - p.py)
		if score < best_score:
			best_score = score
			best = p
	if best != null:
		_select_person(best)
		return
	var hid: int = sim.house_map[tile.y * sim.cols + tile.x]
	if hid != 0:
		_select_house(sim.house_by_id.get(hid))
		return
	var stid: int = sim.structure_map[tile.y * sim.cols + tile.x]
	if stid != 0:
		_select_structure(sim.structure_by_id.get(stid))
		return
	_clear_selection()


func _apply_terrain_at(tile: Vector2i) -> void:
	if not sim.is_terrain_tool(_current_tool):
		return
	var key := "%s:%s:%d:%d:%d" % [_current_tool, _mountain_mode, tile.x, tile.y, _brush_size]
	if key == _last_paint_key:
		return
	_last_paint_key = key
	var tiles: Array[Vector2i] = sim.get_brush_tiles(tile.x, tile.y, _brush_size)
	if _current_tool == "mountain" and _mountain_mode != "mountain":
		# 矿石单独放置：只在已有山地上铺设，不会顺手造山。
		var ore_res: Dictionary = sim.paint_ore_tiles(tiles, _mountain_mode)
		if not bool(ore_res.get("ok", false)):
			_show_toast(String(ore_res.get("reason", "这里放不了矿点。")), "warn")
		else:
			_show_toast("在 %d 处山地上放置了%s矿点。" % [int(ore_res.get("placed", 0)), _ore_kind_label(_mountain_mode)], "good")
		return
	var res: Dictionary = sim.paint_terrain_tiles(tiles, _current_tool)
	var drowned: int = int(res.get("drowned", 0))
	var houses: int = int(res.get("houses", 0))
	var storehouses: int = int(res.get("storehouses", 0))
	var towers: int = int(res.get("towers", 0))
	var mines: int = int(res.get("mines", 0))
	var sites: int = int(res.get("sites", 0))
	if drowned > 0:
		_show_toast("洪水冲走了 %d 位居民！" % drowned, "warn")
	elif houses > 0:
		_show_toast("地形改变，%d 座房屋被毁。" % houses, "warn")
	elif storehouses > 0 or towers > 0 or mines > 0:
		var lost_parts: Array[String] = []
		if storehouses > 0:
			lost_parts.append("%d 座仓库" % storehouses)
		if towers > 0:
			lost_parts.append("%d 座知识塔" % towers)
		if mines > 0:
			lost_parts.append("%d 座矿场" % mines)
		_show_toast("地形改变，%s被毁。" % "、".join(lost_parts), "warn")
	elif sites > 0:
		_show_toast("地形改变，一处工地或蓝图被取消了。", "warn")
	_validate_selection()


func _ore_kind_label(kind: String) -> String:
	return "铁矿" if kind == "iron" else "石料"


func _apply_food_at(tile: Vector2i, announce: bool) -> void:
	var key := "food:%d:%d" % [tile.x, tile.y]
	if key == _last_paint_key:
		return
	_last_paint_key = key
	var res: Dictionary = sim.place_food_at_tile(tile.x, tile.y)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("reason", "这里不能放浆果。")), "warn")
		return
	if bool(res.get("changed", false)) and announce:
		_show_toast("放下一丛浆果，饥饿的居民会来采摘。", "good")


func _apply_house_at(tile: Vector2i) -> void:
	var kind := _blueprint_kind
	var res: Dictionary = sim.place_blueprint_at_tile(tile.x, tile.y, kind)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("reason", "这里放不下蓝图。")), "warn")
		return
	_show_toast("一张 3×3 的%s蓝图已放下，居民会先收集木材。" % _kind_label(kind), "good")


func _apply_person_at(tile: Vector2i) -> void:
	var res: Dictionary = sim.spawn_person_at_tile(tile.x, tile.y)
	if not bool(res.get("ok", false)):
		_show_toast(String(res.get("reason", "这里不能创造居民。")), "warn")
		return
	var p = res.get("person")
	_select_person(p)
	_show_toast("新居民「%s」加入了世界。" % p.name, "good")


# ------------------------------------------------------------
# 像素图标 / 文本辅助
# ------------------------------------------------------------

const SUN_CELLS := [
	[5, 5, 6, 6], [7, 0, 2, 3], [7, 13, 2, 3], [0, 7, 3, 2], [13, 7, 3, 2],
	[2, 2, 2, 2], [12, 2, 2, 2], [2, 12, 2, 2], [12, 12, 2, 2]
]
const MOON_CELLS := [
	[4, 1, 6, 2], [2, 3, 4, 2], [0, 5, 4, 2], [0, 7, 4, 2], [0, 9, 4, 2],
	[2, 11, 4, 2], [4, 13, 6, 2]
]
const CROWN_CELLS := [
	[2, 4, 2, 6, Color("#ffd166")], [7, 2, 2, 8, Color("#ffd166")], [12, 4, 2, 6, Color("#ffd166")],
	[4, 7, 3, 3, Color("#ffd166")], [10, 7, 3, 3, Color("#ffd166")], [2, 9, 12, 4, Color("#ffd166")],
	[4, 9, 2, 2, Color("#ff6b5e")], [7, 10, 2, 2, Color("#8fd7ff")], [10, 9, 2, 2, Color("#ff6b5e")],
	[1, 12, 14, 2, Color("#d99a2b")], [2, 14, 12, 1, Color("#a8701e")]
]


func _build_icon_specs() -> void:
	var white := Color("#f2ead7")
	_icon_specs = {
		"inspect": [
			[1, 7, 2, 2, white], [3, 5, 2, 2, white], [5, 4, 6, 2, white],
			[11, 5, 2, 2, white], [13, 7, 2, 2, white], [11, 9, 2, 2, white],
			[5, 10, 6, 2, white], [3, 9, 2, 2, white],
			[7, 6, 3, 4, Color("#7cd6ff")], [7, 7, 1, 1, Color("#ffffff")]
		],
		"grass": [
			[2, 12, 12, 2, Color("#9fd468")], [2, 14, 12, 1, Color("#7ab84d")],
			[3, 9, 2, 3, Color("#7fbf4d")], [6, 6, 2, 6, Color("#b7e57a")],
			[9, 4, 2, 8, Color("#8ccc57")], [12, 8, 2, 4, Color("#7fbf4d")]
		],
		"forest": [
			[7, 11, 2, 4, Color("#6b4428")], [6, 2, 4, 2, Color("#3a9357")],
			[4, 4, 8, 2, Color("#277743")], [2, 6, 12, 2, Color("#277743")],
			[4, 8, 8, 3, Color("#1e6237")], [6, 5, 2, 2, Color("#58b56d")],
			[10, 7, 2, 2, Color("#1a5b39")]
		],
		"water": [
			[7, 1, 2, 2, Color("#3b8fe6")], [5, 3, 6, 2, Color("#3b8fe6")],
			[4, 5, 8, 2, Color("#3b8fe6")], [3, 7, 10, 4, Color("#3b8fe6")],
			[4, 11, 8, 3, Color("#3b8fe6")], [5, 10, 3, 2, Color("#8fd0ff")],
			[6, 12, 6, 2, Color("#2c74c4")]
		],
		"house": [
			[6, 1, 4, 2, Color("#d0835b")], [4, 3, 8, 2, Color("#b86845")],
			[2, 5, 12, 2, Color("#b86845")], [2, 7, 12, 7, Color("#e8c581")],
			[2, 7, 1, 7, Color("#f4d79b")], [13, 7, 1, 7, Color("#c79a5f")],
			[4, 9, 2, 2, Color("#5b8fd6")], [10, 9, 2, 2, Color("#5b8fd6")],
			[7, 9, 2, 5, Color("#5a3624")], [2, 14, 12, 1, Color("#4b2c1f")]
		],
		"food": [
			[8, 2, 4, 2, Color("#58b56d")], [10, 4, 2, 2, Color("#58b56d")],
			[5, 5, 6, 2, Color("#2f7f49")], [3, 7, 10, 4, Color("#2f7f49")],
			[5, 11, 6, 2, Color("#25673c")], [5, 7, 2, 2, Color("#58ad67")],
			[8, 6, 3, 3, Color("#ffb13b")], [8, 6, 1, 1, Color("#ffe08a")],
			[11, 10, 3, 3, Color("#ffb13b")], [11, 10, 1, 1, Color("#ffe08a")],
			[4, 10, 2, 2, Color("#ffb13b")]
		],
		"person": [
			[4, 1, 8, 14, Color("#2a0a07")],
			[5, 2, 6, 5, Color("#ff463a")],
			[5, 8, 6, 5, Color("#ff463a")]
		],
		"mountain": [
			[6, 3, 3, 2, Color("#e8edf5")], [4, 5, 7, 2, Color("#aab3c5")],
			[2, 7, 12, 4, Color("#7f8798")], [3, 11, 14, 4, Color("#4d566a")],
			[11, 5, 2, 3, Color("#e8edf5")], [10, 8, 4, 3, Color("#7f8798")],
			[12, 11, 4, 4, Color("#4d566a")],
			[6, 10, 3, 2, Color("#ff9b54")], [6, 10, 2, 1, Color("#ffe0a8")]
		]
	}
	_legend_specs = {
		"grass": [[0, 0, 8, 8, Color("#9fd468")], [1, 5, 2, 2, Color("#7ab84d")], [5, 2, 2, 3, Color("#c4ef8d")]],
		"forest": [[0, 0, 8, 8, Color("#1e6237")], [2, 2, 4, 2, Color("#277743")], [1, 4, 6, 2, Color("#277743")], [3, 5, 2, 3, Color("#174e2d")], [5, 3, 1, 1, Color("#ffb13b")]],
		"water": [[0, 0, 8, 8, Color("#3b8fe6")], [1, 2, 3, 1, Color("#7dc2ff")], [4, 5, 3, 1, Color("#7dc2ff")]],
		"house": [[0, 0, 8, 8, Color("#3f2a1e")], [1, 1, 6, 3, Color("#b86845")], [1, 1, 6, 1, Color("#d0835b")], [1, 4, 6, 3, Color("#e8c581")], [3, 5, 2, 2, Color("#5a3624")]],
		"person": [[2, 0, 4, 7, Color("#2a0a07")], [3, 1, 2, 2, Color("#ff3b30")], [3, 4, 2, 2, Color("#ff3b30")]],
		"berry": [[0, 0, 8, 8, Color("#9fd468")], [2, 3, 4, 3, Color("#2f7f49")], [1, 4, 6, 2, Color("#2f7f49")], [2, 3, 1, 1, Color("#58ad67")], [5, 3, 2, 2, Color("#ffb13b")]],
		"mountain": [[0, 0, 8, 8, Color("#7f8798")], [1, 3, 6, 3, Color("#4d566a")], [2, 1, 2, 3, Color("#e8edf5")], [5, 2, 2, 2, Color("#aab3c5")], [4, 5, 2, 2, Color("#ff9b54")]]
	}


func _tw(text: String, font: Font, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _wrap_text(text: String, font: Font, size: int, max_width: float) -> Array[String]:
	var lines: Array[String] = []
	var cur := ""
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		if ch == "\n":
			lines.append(cur)
			cur = ""
			continue
		var test := cur + ch
		if cur != "" and _tw(test, font, size) > max_width:
			# 避免行首出现收尾标点：把上一行最后一个字一起带到下一行。
			if cur.length() >= 2 and "，。、；：！？）》】”’".find(ch) != -1:
				var tail := cur.substr(cur.length() - 1, 1)
				lines.append(cur.substr(0, cur.length() - 1))
				cur = tail + ch
			else:
				lines.append(cur)
				cur = ch
		else:
			cur = test
	if cur != "" or lines.is_empty():
		lines.append(cur)
	return lines


func _wrap_hint(text: String) -> Array[String]:
	# 工具提示优先保持一行；必须换成两行时，尽量让两行长度均衡，
	# 避免第二行只剩“民。”或“住。”这种孤字。
	var max_width := SIDE_W - 11.0
	var base := _wrap_text(text, font_ui, 11, max_width)
	if base.size() <= 1:
		return base
	var best := base
	var best_max := 99999.0
	var w := max_width
	while w >= max_width * 0.52:
		var cand := _wrap_text(text, font_ui, 11, w)
		if cand.size() == 2:
			var widest := 0.0
			for line in cand:
				widest = maxf(widest, _tw(line, font_ui, 11))
			if widest < best_max:
				best_max = widest
				best = cand
		w -= 4.0
	return best


func _draw_specs(specs: Array, origin: Vector2, size_px: float, grid: float = 16.0) -> void:
	var s := size_px / grid
	for item in specs:
		draw_rect(Rect2(origin.x + float(item[0]) * s, origin.y + float(item[1]) * s,
			float(item[2]) * s, float(item[3]) * s), item[4])


func _draw_cells(cells: Array, origin: Vector2, size_px: float, color: Color, grid: float = 16.0) -> void:
	var s := size_px / grid
	for item in cells:
		draw_rect(Rect2(origin.x + float(item[0]) * s, origin.y + float(item[1]) * s,
			float(item[2]) * s, float(item[3]) * s), color)


func _draw_tool_icon(key: String, origin: Vector2, size_px: float = 20.0) -> void:
	_draw_specs(_icon_specs[key], origin, size_px, 16.0)


func _draw_legend_icon(key: String, origin: Vector2, size_px: float = 13.0) -> void:
	_draw_specs(_legend_specs[key], origin, size_px, 8.0)
	draw_rect(Rect2(origin - Vector2(1, 1), Vector2(size_px + 2, size_px + 2)), Color(4.0 / 255.0, 10.0 / 255.0, 19.0 / 255.0, 0.78), false, 1.0)


func _draw_sun(origin: Vector2, size_px: float, color: Color) -> void:
	_draw_cells(SUN_CELLS, origin, size_px, color, 16.0)


func _draw_moon(origin: Vector2, size_px: float, color: Color) -> void:
	_draw_cells(MOON_CELLS, origin, size_px, color, 16.0)


func _draw_crown(origin: Vector2, size_px: float) -> void:
	_draw_specs(CROWN_CELLS, origin, size_px, 16.0)


func _draw_reset_icon(origin: Vector2, size_px: float, color: Color) -> void:
	var c := origin + Vector2(size_px * 0.5, size_px * 0.5)
	var r := size_px * 0.36
	draw_arc(c, r, deg_to_rad(-150.0), deg_to_rad(70.0), 22, color, 2.0, true)
	# 小箭头
	var tip := c + Vector2(cos(deg_to_rad(70.0)), sin(deg_to_rad(70.0))) * r
	draw_line(tip, tip + Vector2(-4.6, -1.0), color, 2.0, true)
	draw_line(tip, tip + Vector2(-0.6, -4.8), color, 2.0, true)


func _draw_person_avatar(box: Rect2) -> void:
	# 与地图上的居民完全一致：两枚竖直红色像素 + 深色描边 + 1px 缝隙
	var cx := box.position.x + box.size.x * 0.5
	var cy := box.position.y + box.size.y * 0.5
	draw_rect(Rect2(cx - 7.0, cy - 12.5, 14.0, 25.0), P_RED_DARK)
	draw_rect(Rect2(cx - 5.0, cy - 10.5, 10.0, 10.0), P_RED)
	draw_rect(Rect2(cx - 5.0, cy + 0.5, 10.0, 10.0), P_RED)


func _tone_styles(tone: String) -> Array:
	match tone:
		"food":
			return [Color("#2d251b"), Color("#6f5434"), Color("#ffce8e")]
		"build":
			return [Color("#2f2a1c"), Color("#75602e"), Color("#ffe09a")]
		"sleep":
			return [Color("#172642"), Color("#3d5686"), Color("#c1d8ff")]
		"good":
			return [Color("#162b25"), Color("#3e6a52"), Color("#b8efcf")]
		"warn":
			return [Color("#2d281c"), Color("#746035"), Color("#ffd993")]
		"danger":
			return [Color("#331d20"), Color("#7b3c3c"), Color("#ffb3ad")]
		"calm":
			return [Color("#122136"), Color("#354d6a"), Color("#b8cbe2")]
		_:
			return [Color("#13243a"), Color("#3d5674"), Color("#c2d4e8")]


func _log_type_color(type: String) -> Color:
	match type:
		"nature":
			return Color("#8bd863")
		"food":
			return Color("#ffb454")
		"build":
			return Color("#ffd166")
		"sleep":
			return Color("#88b8ff")
		"danger":
			return Color("#ff6b6b")
		"god":
			return Color("#c2a5ff")
		_:
			return Color("#8fa8c7")


func _bar_fill_color(tone: String) -> Color:
	match tone:
		"good":
			return Color("#7ed267")
		"warn":
			return Color("#ffd166")
		"bad":
			return Color("#ff9f43")
		"danger":
			return Color("#ff6b6b")
		"cool":
			return Color("#7cc0ff")
		_:
			return Color("#7cc0ff")


func _hunger_tone(h: float) -> String:
	if h < 40.0:
		return "good"
	if h < 68.0:
		return "warn"
	if h < 90.0:
		return "bad"
	return "danger"


func _energy_tone(e: float) -> String:
	if e >= 55.0:
		return "cool"
	if e >= 25.0:
		return "warn"
	return "danger"

# ------------------------------------------------------------
# UI 绘制
# ------------------------------------------------------------

## 世界层放到被裁剪的子节点（WorldClip）里绘制：大世界在 1×/2× 时不会溢出地图卡片。
func _setup_world_views() -> void:
	_world_clip = WorldClip.new()
	_world_clip.name = "WorldClip"
	_world_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_clip.position = CANVAS_RECT.position
	_world_clip.size = CANVAS_RECT.size
	_world_clip.clip_contents = true
	add_child(_world_clip)
	_world_paint = WorldPaint.new()
	_world_paint.name = "WorldPaint"
	_world_paint.main = self
	_world_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_paint.position = Vector2.ZERO
	_world_paint.size = CANVAS_RECT.size
	_world_clip.add_child(_world_paint)
	_overlay_paint = OverlayPaint.new()
	_overlay_paint.name = "OverlayPaint"
	_overlay_paint.main = self
	_overlay_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_paint.position = Vector2.ZERO
	_overlay_paint.size = Vector2(DESIGN_W, DESIGN_H)
	add_child(_overlay_paint)


func _draw() -> void:
	_draw_background()
	_draw_topbar()
	_draw_map_card()
	_draw_side_cards()
	_draw_footer()
	if _is_big():
		# 大世界缩放到整图时视口可能高于世界：画布底色只在有留白时露出。
		draw_rect(CANVAS_RECT, Color("#06101b"))


## 世界层绘制（由 WorldPaint 子节点调用；坐标以画布左上角为原点）。
func _draw_world_layer(ci: CanvasItem) -> void:
	if sim == null:
		return
	_draw_ci = ci
	_draw_world(_anim_time)
	_draw_ci = null


## 覆盖层绘制（由 OverlayPaint 子节点调用，屏幕坐标）：大世界 HUD / Toast / 悬停条 / 科技弹窗。
func _draw_overlay_layer(ci: CanvasItem) -> void:
	if sim == null:
		return
	_draw_ci = ci
	if _is_big():
		_draw_big_hud()
		if _mode_menu_open:
			_draw_mode_picker()
	_draw_toast()
	_draw_hover_chip()
	if _a7_open:
		_panels.draw_a7(ci, self)
	if _tech_open:
		_draw_tech_modal()
	_draw_ci = null


func _draw_background() -> void:
	draw_texture_rect(_bg_linear, Rect2(0, 0, DESIGN_W, DESIGN_H), false)
	draw_texture_rect(_bg_glow_blue, Rect2(-330, -360, 1120, 1120), false)
	draw_texture_rect(_bg_glow_warm, Rect2(820, 430, 1000, 1000), false)

	var grid_color := Color(0.59, 0.75, 0.94, 0.028)
	for i in range(0, 41):
		var x := float(i * 36)
		draw_line(Vector2(x, 0), Vector2(x, DESIGN_H), grid_color, 1.0)
	for i in range(0, 26):
		var y := float(i * 36)
		draw_line(Vector2(0, y), Vector2(DESIGN_W, y), grid_color, 1.0)


func _draw_topbar() -> void:
	_panel(CARD_TOPBAR)

	# 品牌
	draw_style_box(_style(Color("#12253e"), Color("#3b587c"), 4, 1), Rect2(63, 83, 42, 42))
	draw_rect(Rect2(64, 84, 40, 1), Color(1, 1, 1, 0.05))
	_draw_crown(Vector2(69, 89), 30.0)
	draw_string(font_bold, Vector2(116, 103), "微缩神明", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0, 0, 0, 0.32))
	draw_string(font_bold, Vector2(116, 101), "微缩神明", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, C_TEXT)
	draw_string(font_mono, Vector2(116, 121.5), "PIXEL GENESIS · 上帝模拟样品", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#718dac"))

	# 时代 / 科技入口：显示当前时代、知识与当前研究进度；点击或按 T 打开科技树。
	var era_def: Dictionary = Sim.ERA_DEFS.get(sim.era, Sim.ERA_DEFS[1])
	var tech_hover := _hover_button == "tech"
	draw_style_box(_style(Color("#16283f") if tech_hover else Color("#0c1829"),
		Color("#8a76e0") if tech_hover else Color("#344769"), 6, 1), TECH_BUTTON_RECT)
	var era_img: ImageTexture = _era_images.get(sim.era)
	if era_img != null:
		draw_texture_rect(era_img, Rect2(305.0, 86.0, 34.0, 34.0), false)
	else:
		draw_circle(Vector2(322.0, 103.0), 14.0, C_GOLD)
	draw_string(font_bold, Vector2(346.0, 99.0), String(era_def["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_TEXT)
	var k_text := "知识 %d" % int(floor(sim.knowledge))
	if sim.current_research != "":
		var rdef: Dictionary = Sim.TECH_DEFS[sim.current_research]
		var rpct := int(round(clampf(sim.research_progress / maxf(1.0, float(rdef["time"])), 0.0, 1.0) * 100.0))
		k_text += " · 研究 %s %d%%" % [String(rdef["name"]), rpct]
		var rbar := Rect2(346.0, 119.0, 148.0, 3.0)
		draw_rect(rbar, Color("#26304f"))
		draw_rect(Rect2(rbar.position.x, rbar.position.y, rbar.size.x * clampf(sim.research_progress / maxf(1.0, float(rdef["time"])), 0.0, 1.0), rbar.size.y), Color("#bca6ff"))
	else:
		k_text += " · 科技 T"
	draw_string(font_ui, Vector2(346.0, 115.0), k_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#c9b8ff"))

	# 时间读数
	var night: bool = sim.is_night()
	var day_text := "第 %d 天" % sim.day
	var clock_text: String = sim.format_clock()
	var phase: String = sim.get_phase()
	var day_w := _tw(day_text, font_bold, 13)
	var clock_w := _tw(clock_text, font_mono_bold, 19)
	var sep_w := _tw("·", font_ui, 12)
	var pill_w := _tw(phase, font_ui, 11) + 16.0
	var total := 18.0 + 7.0 + day_w + 7.0 + sep_w + 7.0 + clock_w + 10.0 + pill_w
	var cursor_x := 720.0 - total * 0.5

	if night:
		_draw_moon(Vector2(cursor_x, 87.5), 18.0, Color("#b9d4ff"))
	else:
		_draw_sun(Vector2(cursor_x, 87.5), 18.0, C_GOLD)
	cursor_x += 25.0
	draw_string(font_bold, Vector2(cursor_x, 101.0), day_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_TEXT)
	cursor_x += day_w + 7.0
	draw_string(font_ui, Vector2(cursor_x, 100.5), "·", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#506c8d"))
	cursor_x += sep_w + 7.0
	var clock_color := Color("#c9ddff") if night else C_GOLD_PALE
	draw_string(font_mono_bold, Vector2(cursor_x, 101.0), clock_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, clock_color)
	cursor_x += clock_w + 10.0
	var pill_bg := Color(0.345, 0.51, 0.86, 0.18) if night else Color(1.0, 0.82, 0.4, 0.10)
	var pill_border := Color(0.56, 0.72, 1.0, 0.35) if night else Color(1.0, 0.82, 0.4, 0.34)
	var pill_text := Color("#c9ddff") if night else C_GOLD_PALE
	draw_style_box(_style(pill_bg, pill_border, 2, 1), Rect2(cursor_x, 86.5, pill_w, 21.0))
	draw_string(font_ui, Vector2(cursor_x + 8.0, 101.0), phase, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, pill_text)

	# 昼夜进度条
	draw_style_box(_style(Color("#0a1524"), Color("#2c4260"), 1, 1), Rect2(530, 114, 380, 7))
	var inner_x := 531.0
	var inner_w := 378.0
	var day_w2 := inner_w * (Sim.DAY_LENGTH / Sim.CYCLE)
	draw_rect(Rect2(inner_x, 115.0, day_w2, 5.0), Color("#62a2ea"))
	draw_rect(Rect2(inner_x, 115.0, day_w2, 2.0), Color(0.72, 0.86, 1.0, 0.35))
	draw_rect(Rect2(inner_x + day_w2, 115.0, inner_w - day_w2, 5.0), Color("#263861"))
	var marker_x := 530.0 + 380.0 * clampf(sim.tod / Sim.CYCLE, 0.0, 1.0)
	draw_rect(Rect2(marker_x - 2.0, 110.0, 4.0, 15.0), Color(7.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0, 0.9))
	draw_rect(Rect2(marker_x - 1.0, 110.0, 2.0, 15.0), C_GOLD)

	# 速度按钮组
	draw_style_box(_style(Color("#0a1524"), Color("#2b405d"), 4, 1), SPEED_GROUP)
	var speed_ids := [0, 1, 2, 4]
	var speed_labels := ["继续" if _paused else "暂停", "1×", "2×", "4×"]
	for i in range(4):
		var key := "speed_%d" % speed_ids[i]
		var rect: Rect2 = _btn_rects[key]
		var active: bool = (_paused and i == 0) or (not _paused and speed_ids[i] == _speed)
		var hovered: bool = _hover_button == key
		if active:
			draw_style_box(_style(Color("#342c1c"), Color("#463a22"), 3, 1), rect)
			draw_rect(Rect2(rect.position.x + 3.0, rect.position.y + rect.size.y - 3.0, rect.size.x - 6.0, 2.0), C_GOLD)
		elif hovered:
			draw_style_box(_style(Color("#172840"), Color("#2b405d"), 3, 1), rect)
		var label_color := C_GOLD if active else (C_TEXT if hovered else Color("#a9bbd3"))
		var f: Font = font_bold if active else font_ui
		draw_string(f, Vector2(rect.position.x, rect.position.y + 18.3), speed_labels[i],
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, label_color)
		if i > 0:
			draw_line(Vector2(rect.position.x, rect.position.y + 4.0),
				Vector2(rect.position.x, rect.position.y + rect.size.y - 4.0), Color("#223550"), 1.0)

	# 拨动昼夜按钮
	var skip_text := "拨到清晨" if night else "拨到夜晚"
	var skip_hover := _hover_button == "skip"
	_draw_pill_button(SKIP_RECT, "sun" if night else "moon", skip_text,
		Color("#172a43") if skip_hover else Color("#111f33"),
		Color("#57789f") if skip_hover else Color("#2b405d"),
		Color("#ffffff") if skip_hover else Color("#c7d5e7"),
		C_GOLD if night else Color("#b9d4ff"))

	# 重开按钮
	var armed := Time.get_ticks_msec() < _reset_armed_until
	var reset_hover := _hover_button == "reset"
	var reset_label := "确认重开" if armed else "重开"
	if armed:
		_draw_pill_button(RESET_RECT, "reset", reset_label, Color("#3a1d1d"), Color("#ff7d6c"), Color("#ffd1c8"), Color("#ffb0a3"))
	elif reset_hover:
		_draw_pill_button(RESET_RECT, "reset", reset_label, Color("#251a20"), Color("#5d4a4a"), Color("#ffc2b8"), Color("#d6a9a2"))
	else:
		_draw_pill_button(RESET_RECT, "reset", reset_label, Color("#0d192b"), Color("#2b405d"), Color("#9cb0ca"), Color("#a9bbd3"))

	# 世界模式入口：legacy（默认 48×30）↔ 大世界（6 区 144×60 / 500 人）。
	var world_hover := _hover_button == "world"
	var world_label := "小世界" if _is_big() else "大世界"
	var world_bg := Color("#1b2c22") if _is_big() else Color("#12233a")
	var world_border := Color("#5d9a6a") if _is_big() else Color("#3b587c")
	var world_fg := Color("#b7e6bf") if _is_big() else Color("#cfe3fb")
	if world_hover:
		world_bg = Color("#243a2e") if _is_big() else Color("#1a2f4b")
		world_border = Color("#8ec99b") if _is_big() else Color("#6b8fbe")
	draw_style_box(_style(world_bg, world_border, 4, 1), WORLD_BTN_RECT)
	var wtw := _tw(world_label, font_bold, 12)
	var icon_w := 17.0
	var start_wx := WORLD_BTN_RECT.position.x + (WORLD_BTN_RECT.size.x - (icon_w + 6.0 + wtw)) * 0.5
	var icon_y := WORLD_BTN_RECT.position.y + 9.0
	if _is_big():
		draw_rect(Rect2(start_wx, icon_y, 5.0, 5.0), Color("#7fd08c"))
		draw_rect(Rect2(start_wx + 7.0, icon_y, 5.0, 5.0), Color("#7fd08c"))
		draw_rect(Rect2(start_wx, icon_y + 7.0, 5.0, 5.0), Color("#7fd08c"))
		draw_rect(Rect2(start_wx + 7.0, icon_y + 7.0, 5.0, 5.0), Color("#7fd08c"))
	else:
		draw_rect(Rect2(start_wx, icon_y, 12.0, 12.0), Color(0.49, 0.70, 0.93, 0.22))
		draw_rect(Rect2(start_wx, icon_y, 12.0, 12.0), Color(0.49, 0.70, 0.93, 0.85), false, 1.0)
		draw_rect(Rect2(start_wx + 3.0, icon_y + 3.0, 6.0, 2.0), Color(0.49, 0.70, 0.93, 0.85))
		draw_rect(Rect2(start_wx + 3.0, icon_y + 7.0, 6.0, 2.0), Color(0.49, 0.70, 0.93, 0.85))
	draw_string(font_bold, Vector2(start_wx + icon_w + 6.0, WORLD_BTN_RECT.position.y + 21.2), world_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, world_fg)


func _draw_pill_button(rect: Rect2, icon_kind: String, label: String, bg: Color, border: Color, fg: Color, icon_color: Color) -> void:
	draw_style_box(_style(bg, border, 4, 1), rect)
	var label_w := _tw(label, font_bold, 12)
	var total := 15.0 + 6.0 + label_w
	var start_x := rect.position.x + (rect.size.x - total) * 0.5
	var icon_origin := Vector2(start_x, rect.position.y + (rect.size.y - 15.0) * 0.5)
	if icon_kind == "moon":
		_draw_moon(icon_origin, 15.0, icon_color)
	elif icon_kind == "sun":
		_draw_sun(icon_origin, 15.0, icon_color)
	elif icon_kind == "reset":
		_draw_reset_icon(icon_origin, 15.0, icon_color)
	draw_string(font_bold, Vector2(start_x + 21.0, rect.position.y + 21.4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, fg)


func _draw_map_card() -> void:
	_panel(CARD_MAP)
	# 地图的 2px 深色外框
	draw_style_box(_style(Color("#06101b"), Color(0.24, 0.32, 0.43, 0.55), 3, 1), Rect2(55, 155, 964, 604))
	draw_rect(Rect2(53.5, 153.5, 967, 607), Color(1, 1, 1, 0.035), false, 1.0)
	_draw_map_footer()


func _draw_map_footer() -> void:
	if _is_big():
		_draw_big_footer()
		return
	# 图例
	var legend_keys := ["grass", "forest", "mountain", "water", "house", "person", "berry"]
	var legend_labels := ["草地", "森林", "山地", "水域", "房屋", "居民", "浆果丛"]
	var cursor_x := 58.7
	for i in range(legend_keys.size()):
		_draw_legend_icon(legend_keys[i], Vector2(cursor_x, 768.2), 13.0)
		draw_string(font_ui, Vector2(cursor_x + 18.0, 779.6), legend_labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#afc1d8"))
		cursor_x += 13.0 + 5.0 + _tw(legend_labels[i], font_ui, 11) + 12.0

	# 统计
	var stats: Dictionary = sim.compute_stats()
	var total_wood := int(stats["wood"])
	var wood_cap := int(stats["wood_cap"])
	var stat_items := [
		["居民", str(int(stats["population"])), C_GOLD_PALE],
		["房屋", str(int(stats["houses"])), C_GOLD_PALE],
		["仓库", str(int(stats["storehouses"])), C_GOLD_PALE],
		["知识塔", str(int(stats["towers"])), C_GOLD_PALE],
		["木材", "%d/%d" % [total_wood, wood_cap], C_DANGER if total_wood > wood_cap else C_GOLD_PALE],
		["石料", "%d/%d" % [int(stats["stone"]), int(stats["stone_target"])], C_GOLD_PALE],
		["铁矿", "%d/%d" % [int(stats["iron"]), int(stats["iron_target"])], C_GOLD_PALE],
		["浆果", str(sim.total_berries), C_GOLD_PALE],
		["平均饥饿", str(int(round(float(stats["avg_hunger"])))) if int(stats["population"]) > 0 else "—", C_GOLD_PALE]
	]
	var total_w := 0.0
	for item in stat_items:
		total_w += _tw(item[0], font_ui, 11) + 5.0 + _tw(item[1], font_mono_bold, 13) + 14.0
	total_w -= 14.0
	var sx := 1016.0 - total_w
	for item in stat_items:
		var lw := _tw(item[0], font_ui, 11)
		var vw := _tw(item[1], font_mono_bold, 13)
		draw_string(font_ui, Vector2(sx, 780.6), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8fa6c2"))
		draw_string(font_mono_bold, Vector2(sx + lw + 5.0, 780.6), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, item[2])
		sx += lw + 5.0 + vw + 14.0


func _draw_side_cards() -> void:
	if _is_big() and _h3_open:
		_panels.draw_h3(self, self)
	else:
		_draw_tools_card()
		_draw_inspector_card()
		_draw_log_card()


func _draw_small_btn(rect: Rect2, key: String, label: String, active: bool = false, accent: Color = C_GOLD) -> void:
	var hovered: bool = _hover_button == key
	var bg: Color = Color("#342c1c") if active else (Color("#172840") if hovered else Color("#0c1a2c"))
	var border: Color = accent.darkened(0.25) if active else (Color("#4d6c94") if hovered else Color("#2b405d"))
	draw_style_box(_style(bg, border, 4, 1), rect)
	if active:
		draw_rect(Rect2(rect.position.x + 4.0, rect.position.y + rect.size.y - 3.0, rect.size.x - 8.0, 2.0), accent)
	draw_string(font_bold if active else font_ui, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 4.0),
		label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10,
		accent if active else (C_TEXT if hovered else Color("#a9bbd3")))


## 大世界底部控制条：地图模式选择器 / 观察台 / 调试 / 区域切换按钮 / 操作提示。
func _draw_big_footer() -> void:
	_draw_small_btn(_btn_rects["mode_prev"], "mode_prev", "◀", false, C_SKY)
	_draw_small_btn(_btn_rects["mode_menu"], "mode_menu", _observer.mode_label(_observer.mode) + " ▾", false, C_GOLD)
	_draw_small_btn(_btn_rects["mode_next"], "mode_next", "▶", false, C_SKY)
	draw_string(font_ui, Vector2(258.0, 780.5), _observer.FOOTER_HINT, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7f97b4"))
	_draw_small_btn(_btn_rects["h3_toggle"], "h3_toggle", "观察台 H", _h3_open, C_GOLD)
	_draw_small_btn(_btn_rects["a7_toggle"], "a7_toggle", "调试 F9", _a7_open, C_PURPLE)

	for i in range(sim.regions.size()):
		var key2 := "region_%d" % i
		if not _btn_rects.has(key2):
			continue
		var rect2: Rect2 = _btn_rects[key2]
		var r: Dictionary = sim.regions[i]
		var active2: bool = _observer.selected_region == i
		var hovered2: bool = _hover_button == key2
		var bg2 := Color("#2f2a1c") if active2 else (Color("#172840") if hovered2 else Color("#0c1a2c"))
		var border2 := Color("#c99a3e") if active2 else (Color("#4d6c94") if hovered2 else Color("#2b405d"))
		draw_style_box(_style(bg2, border2, 4, 1), rect2)
		draw_string(font_bold if active2 else font_ui, Vector2(rect2.position.x, rect2.position.y + 16.5),
			String(r.get("name", r.get("key", ""))), HORIZONTAL_ALIGNMENT_CENTER, rect2.size.x, 11,
			C_GOLD_PALE if active2 else (C_TEXT if hovered2 else Color("#a9bbd3")))


## 地图模式选择面板（覆盖层绘制；点击 mode_menu 打开）。
func _draw_mode_picker() -> void:
	var mode_defs: Array = _observer.mode_defs()
	_draw_ci.draw_style_box(_style(Color(8.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0, 0.96), Color("#4d6c94"), 6, 1), MODE_PICK_RECT)
	_draw_ci.draw_string(font_bold, Vector2(MODE_PICK_RECT.position.x + 10.0, MODE_PICK_RECT.position.y + 19.0), "地图模式（只读叠加）", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_GOLD)
	for i in range(mode_defs.size()):
		var id := String(mode_defs[i]["id"])
		var key := "modepick_" + id
		if not _btn_rects.has(key):
			continue
		var rect: Rect2 = _btn_rects[key]
		var active: bool = _observer.mode == id
		var hovered: bool = _hover_button == key
		var bg := Color("#342c1c") if active else (Color("#172840") if hovered else Color("#0c1a2c"))
		var border := Color("#c99a3e") if active else (Color("#4d6c94") if hovered else Color("#2b405d"))
		_draw_ci.draw_style_box(_style(bg, border, 4, 1), rect)
		_draw_ci.draw_string(font_bold if active else font_ui, Vector2(rect.position.x + 7.0, rect.position.y + 16.5),
			String(mode_defs[i]["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
			C_GOLD_PALE if active else (C_TEXT if hovered else Color("#a9bbd3")))
	_draw_ci.draw_string(font_ui, Vector2(MODE_PICK_RECT.position.x + 10.0, MODE_PICK_RECT.position.y + 244.0),
		"点击选择；再次点当前模式或 Esc 收起", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#7f97b4"))


## 大世界 HUD（屏幕空间）：区域标签/高亮、小地图、地图模式图例。
func _draw_big_hud() -> void:
	# 区域人口（一次遍历，避免每个区域重复扫全体）
	var pops: Array = []
	pops.resize(sim.regions.size())
	pops.fill(0)
	for p in sim.persons:
		if not p.alive:
			continue
		var ridx: int = sim.person_region(p)
		if ridx >= 0 and ridx < pops.size():
			pops[ridx] = int(pops[ridx]) + 1

	# 区域边框/标签：固定字号，不随缩放变小
	for i in range(sim.regions.size()):
		var r: Dictionary = sim.regions[i]
		var tl: Vector2 = _observer.world_to_screen(Vector2(float(r["x0"]) * Sim.TILE, float(r["y0"]) * Sim.TILE))
		var br: Vector2 = _observer.world_to_screen(Vector2(float(int(r["x1"]) + 1) * Sim.TILE, float(int(r["y1"]) + 1) * Sim.TILE))
		var rect := Rect2(tl, br - tl)
		var clipped := rect.intersection(CANVAS_RECT)
		if clipped.size.x < 6.0 or clipped.size.y < 6.0:
			continue
		var sel: bool = _observer.selected_region == i
		if sel:
			_draw_ci.draw_rect(clipped.grow(-1.0), C_GOLD, false, 2.0)
		else:
			_draw_ci.draw_rect(clipped.grow(-1.0), Color(1, 1, 1, 0.10), false, 1.0)
		var label := "%s · %d人" % [String(r.get("name", r.get("key", ""))), int(pops[i])]
		var lw := _tw(label, font_ui, 10) + 12.0
		var lx := clampf(rect.position.x + 5.0, CANVAS_RECT.position.x + 5.0, CANVAS_RECT.end.x - lw - 5.0)
		var ly := clampf(rect.position.y + 5.0, CANVAS_RECT.position.y + 5.0, CANVAS_RECT.end.y - 21.0)
		_draw_ci.draw_style_box(_style(Color(7.0 / 255.0, 14.0 / 255.0, 26.0 / 255.0, 0.78),
			C_GOLD if sel else Color(1, 1, 1, 0.18), 3, 1), Rect2(lx, ly, lw, 19.0))
		_draw_ci.draw_string(font_ui, Vector2(lx + 6.0, ly + 13.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
			C_GOLD_PALE if sel else Color("#d7e4f3"))

	# 小地图
	_draw_ci.draw_style_box(_style(Color(6.0 / 255.0, 12.0 / 255.0, 22.0 / 255.0, 0.92), Color("#3d5c82"), 4, 1), _observer.MINIMAP_FRAME)
	var mm = _observer.get_minimap(sim)
	if mm != null:
		_draw_ci.draw_texture_rect(mm, _observer.MINIMAP_INNER, false)
	for i in range(sim.regions.size()):
		var r2: Dictionary = sim.regions[i]
		var a: Vector2 = _observer.minimap_point(sim, Vector2(float(r2["x0"]) * Sim.TILE, float(r2["y0"]) * Sim.TILE))
		var b: Vector2 = _observer.minimap_point(sim, Vector2(float(int(r2["x1"]) + 1) * Sim.TILE, float(int(r2["y1"]) + 1) * Sim.TILE))
		_draw_ci.draw_rect(Rect2(a, b - a), Color(1, 1, 1, 0.18), false, 1.0)
	var wr: Rect2 = _observer.visible_world_rect(sim)
	var vp0: Vector2 = _observer.minimap_point(sim, wr.position)
	var vp1: Vector2 = _observer.minimap_point(sim, wr.end)
	var vrect := Rect2(vp0, vp1 - vp0).intersection(_observer.MINIMAP_INNER)
	_draw_ci.draw_rect(vrect, Color("#ffe4a5"), false, 1.5)
	if _observer.selected_region >= 0 and _observer.selected_region < sim.regions.size():
		var rs: Dictionary = sim.regions[_observer.selected_region]
		var sa: Vector2 = _observer.minimap_point(sim, Vector2(float(rs["x0"]) * Sim.TILE, float(rs["y0"]) * Sim.TILE))
		var sb: Vector2 = _observer.minimap_point(sim, Vector2(float(int(rs["x1"]) + 1) * Sim.TILE, float(int(rs["y1"]) + 1) * Sim.TILE))
		_draw_ci.draw_rect(Rect2(sa, sb - sa).grow(-1.0), C_GOLD, false, 1.5)

	# 地图模式图例
	var entries: Array = _observer.legend_entries(sim)
	if not entries.is_empty():
		var x0: float = _observer.LEGEND_ORIGIN.x
		var total := 0.0
		for e in entries:
			total += 12.0 + 4.0 + _tw(String(e["label"]), font_ui, 10) + 12.0
		total = maxf(20.0, total - 12.0)
		var panel := Rect2(x0 - 6.0, _observer.LEGEND_ORIGIN.y - 5.0, total + 12.0, _observer.LEGEND_H)
		_draw_ci.draw_style_box(_style(Color(6.0 / 255.0, 14.0 / 255.0, 26.0 / 255.0, 0.82),
			Color(98.0 / 255.0, 128.0 / 255.0, 164.0 / 255.0, 0.42), 3, 1), panel)
		var cx := x0
		for e in entries:
			_draw_ci.draw_rect(Rect2(cx, _observer.LEGEND_ORIGIN.y + 3.0, 10.0, 10.0), e["color"])
			_draw_ci.draw_string(font_ui, Vector2(cx + 14.0, _observer.LEGEND_ORIGIN.y + 12.0), String(e["label"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#d7e4f3"))
			cx += 12.0 + 4.0 + _tw(String(e["label"]), font_ui, 10) + 12.0


func _draw_card_head(title: String, kicker: String, card_y: float) -> void:
	var base_y := card_y + 27.0
	draw_rect(Rect2(SIDE_X, base_y - 11.0, 4.0, 10.0), C_GOLD)
	draw_string(font_bold, Vector2(SIDE_X + 11.0, base_y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_TEXT)
	if kicker != "":
		draw_string(font_mono, Vector2(SIDE_RIGHT - _tw(kicker, font_mono, 9), base_y), kicker, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#5c7798"))


func _draw_tools_card() -> void:
	_panel(CARD_TOOLS)
	_draw_card_head("神之手", "GOD POWERS", CARD_TOOLS.position.y)

	for i in range(8):
		var key := "tool_%d" % i
		var rect: Rect2 = _btn_rects[key]
		var active: bool = Sim.TOOL_IDS[i] == _current_tool
		var hovered: bool = _hover_button == key
		var bg := Color("#14263d")
		var border := Color("#2b405d")
		var fg := Color("#b3c4da")
		if active:
			bg = Color("#2f2c23")
			border = Color("#e7b64f")
			fg = Color("#ffe4a5")
		elif hovered:
			bg = Color("#1b314d")
			border = Color("#506f94")
			fg = C_TEXT
		draw_style_box(_style(bg, border, 4, 1), rect)

		var icon_box := Rect2(rect.position.x + (rect.size.x - 28.0) * 0.5, rect.position.y + 7.5, 28.0, 28.0)
		draw_style_box(_style(Color(8.0 / 255.0, 17.0 / 255.0, 30.0 / 255.0, 0.92) if active else Color(6.0 / 255.0, 14.0 / 255.0, 26.0 / 255.0, 0.65),
			Color(1.0, 0.82, 0.4, 0.46) if active else Color("#223650"), 3, 1), icon_box)
		_draw_tool_icon(TOOL_SPEC_KEYS[i], icon_box.position + Vector2(4.0, 4.0), 20.0)

		draw_string(font_bold, Vector2(rect.position.x, rect.position.y + 51.3), TOOL_LABELS[i],
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, fg)
		var key_text := str(i + 1)
		var key_color := Color("#d2a94f") if active else Color("#587494")
		draw_string(font_mono, Vector2(rect.position.x + rect.size.x - 8.0 - _tw(key_text, font_mono, 9), rect.position.y + 14.5), key_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, key_color)

	# 当前工具提示
	var hint_idx: int = Sim.TOOL_IDS.find(_current_tool)
	if hint_idx < 0:
		hint_idx = 0
	var hint_lines := _wrap_hint(TOOL_HINTS[hint_idx])
	draw_rect(Rect2(SIDE_X, 328.0, 4.0, 10.0), Color("#d9a648"))
	for i in range(mini(hint_lines.size(), 2)):
		draw_string(font_ui, Vector2(SIDE_X + 11.0, 339.0 + float(i) * 17.0), hint_lines[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_HINT)

	# 笔刷
	draw_dashed_line(Vector2(SIDE_X, 370.6), Vector2(SIDE_RIGHT, 370.6), C_LINE_SOFT, 1.0, 3.0, true)
	if _current_tool == "house":
		# 蓝图工具：把笔刷行换成房屋/仓库/知识塔蓝图类型切换。
		draw_string(font_ui, Vector2(SIDE_X, 396.0), "蓝图类型", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8098b5"))
		for i in range(BP_KINDS.size()):
			var bkey := "bp_%s" % BP_KINDS[i]
			var brect: Rect2 = _btn_rects[bkey]
			var bactive: bool = _blueprint_kind == BP_KINDS[i]
			var bhover: bool = _hover_button == bkey
			var bbg := Color("#0c1829")
			var bborder := Color("#2b405d")
			var bfg := Color("#98aec9")
			if bactive:
				bbg = Color("#2c2a21")
				bborder = Color("#d9aa48")
				bfg = Color("#ffe2a0")
			elif bhover:
				bbg = Color("#16283f")
				bborder = Color("#54739a")
				bfg = Color("#e4eefb")
			draw_style_box(_style(bbg, bborder, 3, 1), brect)
			draw_string(font_bold if bactive else font_ui, Vector2(brect.position.x, brect.position.y + 15.2), BP_LABELS[i],
				HORIZONTAL_ALIGNMENT_CENTER, brect.size.x, 10, bfg)
		var bnote := "选择类型"
		draw_string(font_ui, Vector2(SIDE_RIGHT - _tw(bnote, font_ui, 10), 396.0), bnote, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#5f7998"))
	elif _current_tool == "mountain":
		# 第 8 神之手：同一行放“类型”（山地/石料/铁矿）与笔刷。
		draw_string(font_ui, Vector2(SIDE_X, 396.0), "类型", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8098b5"))
		for i in range(MOUNTAIN_MODES.size()):
			var mkey := "mtn_%s" % MOUNTAIN_MODES[i]
			var mrect: Rect2 = _btn_rects[mkey]
			var mactive: bool = _mountain_mode == MOUNTAIN_MODES[i]
			var mhover: bool = _hover_button == mkey
			var mbg := Color("#0c1829")
			var mborder := Color("#2b405d")
			var mfg := Color("#98aec9")
			if mactive:
				mbg = Color("#2c2a21")
				mborder = Color("#d9aa48")
				mfg = Color("#ffe2a0")
			elif mhover:
				mbg = Color("#16283f")
				mborder = Color("#54739a")
				mfg = Color("#e4eefb")
			draw_style_box(_style(mbg, mborder, 3, 1), mrect)
			draw_string(font_bold if mactive else font_ui, Vector2(mrect.position.x, mrect.position.y + 15.2), MOUNTAIN_MODE_LABELS[i],
				HORIZONTAL_ALIGNMENT_CENTER, mrect.size.x, 10, mfg)
		draw_string(font_ui, Vector2(1230.0, 396.0), "笔刷", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8098b5"))
		var mbrush_sizes := [1, 3, 5]
		for i in range(3):
			var bkey2 := "mbrush_%d" % mbrush_sizes[i]
			var brect2: Rect2 = _btn_rects[bkey2]
			var bactive2: bool = _brush_size == mbrush_sizes[i]
			var bhover2: bool = _hover_button == bkey2
			var bbg2 := Color("#0c1829")
			var bborder2 := Color("#2b405d")
			var bfg2 := Color("#98aec9")
			if bactive2:
				bbg2 = Color("#2c2a21")
				bborder2 = Color("#d9aa48")
				bfg2 = Color("#ffe2a0")
			elif bhover2:
				bborder2 = Color("#54739a")
				bfg2 = Color("#e4eefb")
			draw_style_box(_style(bbg2, bborder2, 3, 1), brect2)
			draw_string(font_mono, Vector2(brect2.position.x, brect2.position.y + 15.0), "%d×%d" % [mbrush_sizes[i], mbrush_sizes[i]],
				HORIZONTAL_ALIGNMENT_CENTER, brect2.size.x, 9, bfg2)
	else:
		draw_string(font_ui, Vector2(SIDE_X, 396.0), "笔刷", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8098b5"))
		var enabled := _brush_enabled()
		var sizes := [1, 3, 5]
		for i in range(3):
			var key := "brush_%d" % sizes[i]
			var rect: Rect2 = _btn_rects[key]
			var active: bool = _brush_size == sizes[i]
			var hovered: bool = _hover_button == key and enabled
			var bg := Color("#0c1829")
			var border := Color("#2b405d")
			var fg := Color("#98aec9")
			if active:
				bg = Color("#2c2a21")
				border = Color("#d9aa48")
				fg = Color("#ffe2a0")
			elif hovered:
				border = Color("#54739a")
				fg = Color("#e4eefb")
			if not enabled:
				bg.a = 0.34
				border.a = 0.34
				fg.a = 0.34
			draw_style_box(_style(bg, border, 3, 1), rect)
			draw_string(font_mono, Vector2(rect.position.x, rect.position.y + 15.2), "%d×%d" % [sizes[i], sizes[i]],
				HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, fg)
		var note := "作用于地形笔刷" if enabled else "仅地形工具可用"
		draw_string(font_ui, Vector2(SIDE_RIGHT - _tw(note, font_ui, 10), 396.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#5f7998"))


func _draw_dashed_rect(rect: Rect2, color: Color, width: float = 1.0) -> void:
	draw_dashed_line(rect.position, Vector2(rect.position.x + rect.size.x, rect.position.y), color, width, 3.0, true)
	draw_dashed_line(Vector2(rect.position.x + rect.size.x, rect.position.y), rect.position + rect.size, color, width, 3.0, true)
	draw_dashed_line(Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y), Vector2(rect.position.x, rect.position.y + rect.size.y), color, width, 3.0, true)
	draw_dashed_line(Vector2(rect.position.x, rect.position.y + rect.size.y), rect.position, color, width, 3.0, true)


func _draw_avatar_box(rect: Rect2) -> void:
	draw_style_box(_style(Color("#0a1524"), Color("#2b405c"), 3, 1), rect)


func _draw_state_pill(label: String, tone: String, right_x: float, top_y: float) -> void:
	var colors := _tone_styles(tone)
	var font: Font = font_ui
	var w := _tw(label, font, 11) + 16.0
	var x := right_x - w
	draw_style_box(_style(colors[0], colors[1], 2, 1), Rect2(x, top_y, w, 21.0))
	draw_string(font, Vector2(x + 8.0, top_y + 15.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, colors[2])


func _draw_meter(y: float, label: String, value: float, tone: String) -> void:
	draw_string(font_ui, Vector2(SIDE_X, y + 9.2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8fa7c3"))
	var track := Rect2(1097.0, y, 250.0, 9.0)
	draw_style_box(_style(Color("#081321"), Color("#263d59"), 1, 1), track)
	var pct := clampf(value / 100.0, 0.0, 1.0)
	var fill_w := maxf(0.0, (track.size.x - 2.0) * pct)
	if fill_w > 0.0:
		draw_rect(Rect2(track.position.x + 1.0, track.position.y + 1.0, fill_w, track.size.y - 2.0), _bar_fill_color(tone))
		var nx := track.position.x + 9.0
		while nx < track.position.x + 1.0 + fill_w:
			draw_rect(Rect2(nx, track.position.y + 1.0, 1.0, track.size.y - 2.0), Color(6.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0, 0.28))
			nx += 8.0
	var vs := str(int(round(value)))
	draw_string(font_mono, Vector2(SIDE_RIGHT - _tw(vs, font_mono, 11), y + 9.4), vs, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e9dec9"))


func _draw_inspector_card() -> void:
	_panel(CARD_INSPECTOR)
	_draw_card_head("观察台", "OBSERVER", CARD_INSPECTOR.position.y)

	if _selected_type == "person":
		var p = sim.person_by_id.get(_selected_id)
		if p != null:
			_draw_inspector_person(p)
			return
	elif _selected_type == "house":
		var h = sim.house_by_id.get(_selected_id)
		if h != null:
			_draw_inspector_house(h)
			return
	elif _selected_type == "structure":
		var st = sim.structure_by_id.get(_selected_id)
		if st != null:
			_draw_inspector_structure(st)
			return
	# 空状态
	var box := Rect2(SIDE_X, 470.1, SIDE_W, 84.2)
	draw_style_box(_style(Color(8.0 / 255.0, 17.0 / 255.0, 30.0 / 255.0, 0.35), Color(0, 0, 0, 0), 4, 0), box)
	_draw_dashed_rect(box, Color("#2c415d"), 1.0)
	_draw_tool_icon("inspect", Vector2(1071.3, 484.7), 22.0)
	draw_string(font_bold, Vector2(1103.3, 497.0), "还没有选中任何东西。", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#d6e2f1"))
	var body_lines := _wrap_text("点击居民、房屋、仓库或知识塔，\n查看持有物资、工作目标与当前状态。", font_ui, 11, 263.3)
	for i in range(body_lines.size()):
		draw_string(font_ui, Vector2(1103.3, 514.5 + float(i) * 17.0), body_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#91a7c2"))


func _draw_inspector_person(p) -> void:
	_draw_avatar_box(Rect2(1059.0, 470.0, 38.0, 42.0))
	_draw_person_avatar(Rect2(1059.0, 470.0, 38.0, 42.0))
	draw_string(font_bold, Vector2(1107.0, 485.5), p.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f5eddc"))

	var has_home: bool = p.home_id != -1 and sim.house_by_id.has(p.home_id)
	var chip_text := "有房" if has_home else "无家可归"
	var chip_w := _tw(chip_text, font_ui, 10) + 12.0
	var chip_bg := Color("#142337") if has_home else Color("#2c211e")
	var chip_border := Color("#324b68") if has_home else Color("#5c4640")
	var chip_fg := Color("#a9c1db") if has_home else Color("#ffbd9f")
	draw_style_box(_style(chip_bg, chip_border, 2, 1), Rect2(1107.0, 492.0, chip_w, 17.0))
	draw_string(font_ui, Vector2(1113.0, 504.5), chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, chip_fg)
	draw_string(font_ui, Vector2(1107.0 + chip_w + 6.0, 504.5), "编号 #%d" % p.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))

	var info: Dictionary = sim.get_person_state_info(p)
	_draw_state_pill(String(info["label"]), String(info["tone"]), SIDE_RIGHT, 471.0)

	_draw_meter(518.0, "饥饿", p.hunger, _hunger_tone(p.hunger))
	_draw_meter(535.0, "精力", p.energy, _energy_tone(p.energy))

	draw_dashed_line(Vector2(SIDE_X, 552.0), Vector2(SIDE_RIGHT, 552.0), C_LINE_SOFT, 1.0, 3.0, true)

	# 持有物资：随身木材上限会随「采集术」提高，用对应数量的小方格直观展示。
	draw_string(font_ui, Vector2(SIDE_X, 567.0), "持有物资", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fa7c3"))
	var cap_held: int = sim.personal_cap()
	var held := clampi(p.held_wood, 0, cap_held)
	for i in range(cap_held):
		var pip := Rect2(1107.0 + float(i) * 14.0, 557.5, 10.0, 9.0)
		draw_style_box(_style(Color("#33261a"), Color("#5c4833"), 2, 1), pip)
		if i < held:
			draw_rect(Rect2(pip.position.x + 1.5, pip.position.y + 1.5, pip.size.x - 3.0, pip.size.y - 3.0), Color("#d99a48"))
			draw_rect(Rect2(pip.position.x + 1.5, pip.position.y + 1.5, pip.size.x - 3.0, 2.0), Color("#ffcf8a"))
	var held_text := "木材 %d/%d" % [held, cap_held]
	if p.held_stone > 0:
		held_text += " · 石料 %d" % p.held_stone
	if p.held_iron > 0:
		held_text += " · 铁矿 %d" % p.held_iron
	draw_string(font_ui, Vector2(1107.0 + float(cap_held) * 14.0 + 4.0, 567.0), held_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#f1e2c6"))

	# 工作目标
	var target_text: String = sim.get_person_work_target(p)
	draw_string(font_ui, Vector2(SIDE_X, 585.0), "工作目标", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8fa7c3"))
	var target_lines := _wrap_text(target_text, font_ui, 11, SIDE_RIGHT - 1107.0)
	var target_used := mini(target_lines.size(), 2)
	for i in range(target_used):
		draw_string(font_ui, Vector2(1107.0, 585.0 + float(i) * 16.0), target_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ecd9b8"))

	# 状态说明：根据工作目标占用了几行动态下移，最多显示到观察台底部。
	var note_y := 585.0 + float(target_used) * 16.0
	var note_lines := _wrap_text(String(info["note"]), font_ui, 11, SIDE_W)
	var max_note := maxi(0, int(floor((618.0 - note_y) / 16.0)) + 1)
	for i in range(mini(note_lines.size(), max_note)):
		draw_string(font_ui, Vector2(SIDE_X, note_y + float(i) * 16.0), note_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#aec1d9"))


func _draw_inspector_house(house) -> void:
	_draw_avatar_box(Rect2(1059.0, 470.0, 38.0, 42.0))
	if _house_final_native != null:
		draw_texture_rect(_house_final_native, Rect2(1061.0, 473.0, 32.0, 32.0), false)
	else:
		_draw_tool_icon("house", Vector2(1064.0, 477.0), 28.0)
	draw_string(font_bold, Vector2(1107.0, 485.5), "3×3 房屋", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f5eddc"))
	draw_string(font_ui, Vector2(1107.0, 504.5), "编号 #%d · 边长 3 格" % house.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))

	var owner = sim.person_by_id.get(house.owner_id) if house.owner_id != -1 else null
	var label := "空屋"
	var tone := "calm"
	var note := "一座 3×3 的空屋，正在等待无家可归的居民入住。"
	if owner != null:
		if owner.inside:
			label = "有人居住 · 睡觉中"
			tone = "sleep"
			note = owner.name + " 的家。此刻正在屋里睡觉。"
		else:
			label = "有人居住"
			tone = "good"
			note = owner.name + " 的家。屋主正在外面忙碌。"
	_draw_state_pill(label, tone, SIDE_RIGHT, 471.0)

	draw_dashed_line(Vector2(SIDE_X, 523.0), Vector2(SIDE_RIGHT, 523.0), C_LINE_SOFT, 1.0, 3.0, true)
	var note_lines := _wrap_text(note, font_ui, 11, SIDE_W)
	for i in range(mini(note_lines.size(), 3)):
		draw_string(font_ui, Vector2(SIDE_X, 539.5 + float(i) * 17.0), note_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#aec1d9"))


func _draw_inspector_structure(st) -> void:
	_draw_avatar_box(Rect2(1059.0, 470.0, 38.0, 42.0))
	if st.kind == "mine":
		if _mine_final_native != null:
			draw_texture_rect(_mine_final_native, Rect2(1061.0, 473.0, 32.0, 32.0), false)
		else:
			_draw_tool_icon("house", Vector2(1064.0, 477.0), 28.0)
		draw_string(font_bold, Vector2(1107.0, 485.5), "3×3 矿场", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f5eddc"))
		draw_string(font_ui, Vector2(1107.0, 504.5), "编号 #%d · 边长 3 格" % st.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))
		_draw_state_pill("采矿场", "build", SIDE_RIGHT, 471.0)
		draw_dashed_line(Vector2(SIDE_X, 523.0), Vector2(SIDE_RIGHT, 523.0), C_LINE_SOFT, 1.0, 3.0, true)
		var ms: Dictionary = sim.mine_ore_summary(st)
		var note_m := "矿场需要建在矿脉 6 格内；居民会来开采。\n附近矿点：石料 %d 格（%d 份） · 铁矿 %d 格（%d 份）。\n当前库存：石料 %d/%d · 铁矿 %d/%d。" % [
			int(ms["stone_tiles"]), int(ms["stone"]), int(ms["iron_tiles"]), int(ms["iron"]),
			sim.stone, Sim.ORE_STONE_TARGET, sim.iron, Sim.ORE_IRON_TARGET
		]
		var note_lines_m := _wrap_text(note_m, font_ui, 11, SIDE_W)
		for i in range(mini(note_lines_m.size(), 4)):
			draw_string(font_ui, Vector2(SIDE_X, 539.5 + float(i) * 17.0), note_lines_m[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#aec1d9"))
		return
	if st.kind == "tower":
		if _tower_final_native != null:
			draw_texture_rect(_tower_final_native, Rect2(1061.0, 473.0, 32.0, 32.0), false)
		else:
			_draw_tool_icon("house", Vector2(1064.0, 477.0), 28.0)
		draw_string(font_bold, Vector2(1107.0, 485.5), "3×3 知识塔", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f5eddc"))
		draw_string(font_ui, Vector2(1107.0, 504.5), "编号 #%d · 边长 3 格" % st.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))
		_draw_state_pill("知识塔", "build", SIDE_RIGHT, 471.0)
		draw_dashed_line(Vector2(SIDE_X, 523.0), Vector2(SIDE_RIGHT, 523.0), C_LINE_SOFT, 1.0, 3.0, true)
		var k_rate: float = sim.knowledge_rate()
		var note_t := "居民把见闻与经验记录在这里。\n当前知识 %.1f，知识产出 %.2f/秒（居民 + 知识塔）。\n每座知识塔额外提供 +%.2f 知识/秒。" % [sim.knowledge, k_rate, Sim.KNOWLEDGE_PER_TOWER * (Sim.WRITING_KNOWLEDGE_MULT if sim.has_tech("writing") else 1.0)]
		var note_lines_t := _wrap_text(note_t, font_ui, 11, SIDE_W)
		for i in range(mini(note_lines_t.size(), 4)):
			draw_string(font_ui, Vector2(SIDE_X, 539.5 + float(i) * 17.0), note_lines_t[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#aec1d9"))
		return

	if _storehouse_final_native != null:
		draw_texture_rect(_storehouse_final_native, Rect2(1061.0, 473.0, 32.0, 32.0), false)
	else:
		_draw_tool_icon("house", Vector2(1064.0, 477.0), 28.0)
	draw_string(font_bold, Vector2(1107.0, 485.5), "3×3 仓库", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f5eddc"))
	draw_string(font_ui, Vector2(1107.0, 504.5), "编号 #%d · 边长 3 格" % st.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8098b5"))
	_draw_state_pill("木材仓库", "build", SIDE_RIGHT, 471.0)

	draw_dashed_line(Vector2(SIDE_X, 523.0), Vector2(SIDE_RIGHT, 523.0), C_LINE_SOFT, 1.0, 3.0, true)
	var total: int = sim.total_wood()
	var cap: int = sim.wood_capacity()
	var stock: int = sim.wood
	var held: int = total - stock
	var note := "居民多余的木材存放在这里。\n当前木材总量 %d/%d（共享库存 %d，随身 %d）。\n每座仓库提供 +%d 存储上限。" % [total, cap, stock, held, sim.warehouse_storage()]
	var note_lines := _wrap_text(note, font_ui, 11, SIDE_W)
	for i in range(mini(note_lines.size(), 4)):
		draw_string(font_ui, Vector2(SIDE_X, 539.5 + float(i) * 17.0), note_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#aec1d9"))


func _draw_log_card() -> void:
	_panel(CARD_LOG)
	_draw_card_head("世界日志", "", CARD_LOG.position.y)
	# 实时胶囊
	var live_text := "实时"
	var live_w := _tw(live_text, font_mono, 10)
	var live_start := SIDE_RIGHT - (6.0 + 5.0 + live_w)
	draw_circle(Vector2(live_start + 3.0, 657.0), 3.0, Color("#7ddb83"))
	draw_string(font_mono, Vector2(live_start + 11.0, 661.5), live_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#82c98c"))

	var cursor_y := 676.0
	var shown := 0
	for entry in sim.logs:
		if shown >= 4:
			break
		var lines := _wrap_text(String(entry["text"]), font_ui, 11, 269.0)
		var row_h := maxf(22.0, float(lines.size()) * 16.0 + 5.0)
		if cursor_y + row_h > 780.0 and shown > 0:
			break
		draw_string(font_mono, Vector2(SIDE_X, cursor_y + 11.0), String(entry["time"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#607b9b"))
		draw_rect(Rect2(1099.0, cursor_y + 5.5, 6.0, 6.0), _log_type_color(String(entry["type"])))
		for k in range(lines.size()):
			draw_string(font_ui, Vector2(1111.0, cursor_y + 11.0 + float(k) * 16.0), lines[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#b4c5db"))
		cursor_y += row_h
		shown += 1


func _draw_footer() -> void:
	# 每项由按键帽和文字段组成
	var items := [
		[["key", "1"], ["txt", "–"], ["key", "8"], ["txt", " 选择神之手"]],
		[["key", "T"], ["txt", " 科技与时代"]],
		[["key", "空格"], ["txt", " 暂停 / 继续"]],
		[["key", "N"], ["txt", " 拨动昼夜"]],
		[["txt", "按住鼠标拖动可连续绘制"]]
	]
	if _is_big():
		items.append([["key", "H"], ["txt", " 观察台"]])
		items.append([["key", "F9"], ["txt", " 调试"]])
		items.append([["key", "G"], ["txt", " 切换地图模式"]])
	var item_gap := 18.0
	var seg_gap := 2.0
	var total_w := 0.0
	for item in items:
		var iw := 0.0
		for j in range(item.size()):
			var seg = item[j]
			if seg[0] == "key":
				iw += _tw(seg[1], font_mono, 10) + 10.0
			else:
				iw += _tw(seg[1], font_ui, 11)
			if j < item.size() - 1:
				iw += seg_gap
		total_w += iw
	total_w += item_gap * float(items.size() - 1)
	var x := 720.0 - total_w * 0.5
	var base_y := 823.2
	for item in items:
		for j in range(item.size()):
			var seg2 = item[j]
			if seg2[0] == "key":
				var kw := _tw(seg2[1], font_mono, 10) + 10.0
				var key_rect := Rect2(x, 811.5, kw, 17.0)
				draw_style_box(_style(Color("#0e1c2f"), Color("#2d4562"), 2, 1), key_rect)
				draw_string(font_mono, Vector2(x + 5.0, 823.2), seg2[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#b9cce3"))
				x += kw
			else:
				draw_string(font_ui, Vector2(x, base_y), seg2[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#5e7898"))
				x += _tw(seg2[1], font_ui, 11)
			if j < item.size() - 1:
				x += seg_gap
		x += item_gap


func _draw_toast() -> void:
	var now := Time.get_ticks_msec()
	if _toast_text == "" or now >= _toast_end_ms:
		return
	var font: Font = font_ui
	var text_w := _tw(_toast_text, font, 12)
	var box_w := minf(text_w + 30.0, 936.0)
	var box := Rect2(537.0 - box_w * 0.5, 169.0, box_w, 32.0)
	_draw_ci.draw_style_box(_style(Color(7.0 / 255.0, 15.0 / 255.0, 27.0 / 255.0, 0.94), Color("#3d5678"), 2, 1), box)
	var accent := C_GOLD
	var text_color := Color("#f4ead8")
	if _toast_tone == "warn":
		accent = C_DANGER
		text_color = Color("#ffd9d3")
	elif _toast_tone == "good":
		accent = C_GREEN_BRIGHT
	elif _toast_tone == "info":
		accent = C_SKY
	_draw_ci.draw_rect(Rect2(box.position.x + 1.0, box.position.y + 2.0, 3.0, box.size.y - 4.0), accent)
	_draw_ci.draw_string(font, Vector2(box.position.x + 12.0, box.position.y + 21.0), _toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, text_color)


func _hover_text() -> String:
	if not _hover_canvas:
		return ""
	if not sim._in_bounds(_hover_tile.x, _hover_tile.y):
		return ""
	var info: Dictionary = sim.get_tile_info(_hover_tile.x, _hover_tile.y)
	if info.is_empty():
		return ""
	var hid: int = int(info["house_id"])
	var sid: int = int(info["site_id"])
	var stid: int = int(info["structure_id"])
	var terrain: String = info["terrain"]
	var berries: int = int(info["berries"])
	var cap: int = int(info["berry_cap"])
	var wood_left: int = int(info["wood_left"])
	var wood_cap: int = int(info["wood_cap"])
	if hid != 0:
		var h = sim.house_by_id.get(hid)
		return "房屋 #%d%s" % [hid, " · 有人居住" if h != null and h.owner_id != -1 else " · 空屋"]
	if sid != 0:
		var s = sim.site_by_id.get(sid)
		if s == null:
			return "工地 #%d" % sid
		if s.owner_id == -1:
			return "%s蓝图 #%d · 待认领 · 需木材 %d" % [_kind_label(s.kind), sid, s.wood_required]
		var site_label := "%s工地" % _kind_label(s.kind)
		if not s.wood_paid:
			return "%s #%d · 备料中（需 %d 木材）" % [site_label, sid, s.wood_required]
		return "%s #%d · 施工中 %d%%" % [site_label, sid, int(clampf(s.progress, 0.0, 1.0) * 100.0)]
	if stid != 0:
		var st = sim.structure_by_id.get(stid)
		if st == null:
			return "建筑 #%d" % stid
		if st.kind == "tower":
			return "知识塔 #%d · 知识 %.2f/秒" % [stid, sim.knowledge_rate()]
		if st.kind == "mine":
			return "矿场 #%d · 石料 %d/%d · 铁矿 %d/%d" % [stid, sim.stone, Sim.ORE_STONE_TARGET, sim.iron, Sim.ORE_IRON_TARGET]
		return "仓库 #%d · 存储 +%d · 木材总量 %d/%d" % [stid, sim.warehouse_storage(), sim.total_wood(), sim.wood_capacity()]
	if terrain == "water":
		return "水域 · 无法通行"
	if terrain == "mountain":
		var ore_kind: String = String(info["ore_kind"])
		var ore: int = int(info["ore"])
		var ore_cap: int = int(info["ore_cap"])
		if ore > 0 and ore_kind != "":
			return "山地 · %s %d/%d · 通行 2×" % [_ore_kind_label(ore_kind), ore, ore_cap]
		return "山地 · 通行 2×"
	if terrain == "forest":
		if cap > 0:
			return "森林 · 浆果 %d/%d · 木材 %d/%d" % [berries, cap, wood_left, wood_cap]
		return "森林 · 木材 %d/%d" % [wood_left, wood_cap]
	if bool(info["bush"]):
		return "浆果丛 · 浆果 %d/%d" % [berries, cap]
	return "草地"


func _draw_hover_chip() -> void:
	var text := _hover_text()
	if text == "":
		return
	var tw := _tw(text, font_mono, 10)
	var box_w := tw + 14.0
	var right_x := 780.0 if _is_big() else 1007.0
	var box := Rect2(right_x - box_w, 747.0 - 22.0, box_w, 22.0)
	_draw_ci.draw_style_box(_style(Color(6.0 / 255.0, 14.0 / 255.0, 26.0 / 255.0, 0.84), Color(98.0 / 255.0, 128.0 / 255.0, 164.0 / 255.0, 0.46), 2, 1), box)
	_draw_ci.draw_string(font_mono, Vector2(box.position.x + 7.0, box.position.y + 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#d7e4f3"))

# ------------------------------------------------------------
# 世界绘制（960×600 本地坐标）
# ------------------------------------------------------------

func _visible_world_rect() -> Rect2:
	if _observer != null and _observer.active:
		return _observer.visible_world_rect(sim)
	return Rect2(Vector2.ZERO, _world_px_size())


func _visible_tile_range() -> Rect2i:
	if _observer != null and _observer.active:
		return _observer.visible_tile_range(sim)
	return Rect2i(0, 0, sim.cols, sim.rows)


func _block_visible(x: float, y: float, w: float, h: float, view: Rect2) -> bool:
	return x + w >= view.position.x and y + h >= view.position.y and x <= view.end.x and y <= view.end.y


func _draw_world(now: float) -> void:
	if _observer != null and _observer.active:
		# 世界层画在裁剪子节点内（原点即画布左上角 = CANVAS_POS）。
		_draw_ci.draw_set_transform(-_observer.cam_pos * _observer.zoom, 0.0, Vector2(_observer.zoom, _observer.zoom))
	else:
		_draw_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	_draw_terrain(now)
	if _observer != null and _observer.active and _observer.mode == "terrain" and _observer.zoom >= 0.75:
		_draw_j1_animals()
	if _observer != null and _observer.active:
		var ov = _observer.get_overlay(sim)
		if ov != null:
			_draw_ci.draw_texture_rect(ov, Rect2(Vector2.ZERO, _world_px_size()), false)
	_draw_sites()

	var view: Rect2 = _visible_world_rect()
	# 分析型地图模式：建筑/居民淡化，让叠加层更易读（人口模式保留居民原色）。
	var houses_alpha := 1.0
	var people_alpha := 1.0
	if _observer != null and _observer.active and _observer.mode != "terrain":
		houses_alpha = 0.42
		if _observer.mode != "population" and _observer.mode != "race" and _observer.mode != "household":
			people_alpha = 0.42
	var sorted_houses: Array = []
	for h in sim.houses:
		if _block_visible(float(h.hx * Sim.TILE), float(h.hy * Sim.TILE), 70.0, 70.0, view):
			sorted_houses.append(h)
	sorted_houses.sort_custom(func(a, b) -> bool:
		if a.hy != b.hy:
			return a.hy < b.hy
		if a.hx != b.hx:
			return a.hx < b.hx
		return a.id < b.id
	)
	for h in sorted_houses:
		_draw_house(h, houses_alpha)
	if _observer != null and _observer.active and _observer.mode == "terrain" and _observer.zoom >= 0.75 and not _j1_job_tex.is_empty():
		for h in sorted_houses:
			_draw_house_job_badge(h)

	var sorted_structures: Array = []
	for st in sim.structures:
		if _block_visible(float(st.hx * Sim.TILE), float(st.hy * Sim.TILE), 70.0, 70.0, view):
			sorted_structures.append(st)
	sorted_structures.sort_custom(func(a, b) -> bool:
		if a.hy != b.hy:
			return a.hy < b.hy
		if a.hx != b.hx:
			return a.hx < b.hx
		return a.id < b.id
	)
	for st in sorted_structures:
		_draw_structure(st, houses_alpha)

	var sorted_persons: Array = []
	for p in sim.persons:
		if p.inside:
			continue
		if p.px >= view.position.x - 20.0 and p.px <= view.end.x + 20.0 and p.py >= view.position.y - 30.0 and p.py <= view.end.y + 20.0:
			sorted_persons.append(p)
	sorted_persons.sort_custom(func(a, b) -> bool:
		if a.py != b.py:
			return a.py < b.py
		return a.id < b.id
	)
	for p in sorted_persons:
		_draw_person(p, people_alpha)

	var dark: float = sim.darkness_at(sim.tod)
	if _observer != null and _observer.active and _observer.mode != "terrain":
		# 分析型地图模式下不压暗世界，保证叠加层可读。
		dark = 0.0
	_draw_night_overlay(dark, sim.tod)
	var glow := clampf((dark - 0.06) / (Sim.NIGHT_ALPHA - 0.06), 0.0, 1.0)
	if glow > 0.015:
		for h in sorted_houses:
			if h.owner_id != -1:
				_draw_house_windows(h, glow)
		# 知识塔顶端的紫色火焰在夜里透出微光。
		for st in sorted_structures:
			if st.kind == "tower":
				var tx := float(st.hx * Sim.TILE)
				var ty := float(st.hy * Sim.TILE)
				_draw_ci.draw_circle(Vector2(tx + 30.0, ty + 17.0), 12.0, Color(0.76, 0.62, 1.0, 0.10 * glow))
				_draw_ci.draw_circle(Vector2(tx + 30.0, ty + 15.0), 7.0, Color(0.86, 0.75, 1.0, 0.16 * glow))
			elif st.kind == "mine":
				var mtx := float(st.hx * Sim.TILE)
				var mty := float(st.hy * Sim.TILE)
				_draw_ci.draw_circle(Vector2(mtx + 30.0, mty + 43.0), 11.0, Color(1.0, 0.62, 0.34, 0.10 * glow))
		_draw_fireflies(now, glow)
		for h in sorted_houses:
			var owner = sim.person_by_id.get(h.owner_id) if h.owner_id != -1 else null
			if owner != null and owner.inside:
				_draw_sleep_zs(h, now, glow)

	if houses_alpha >= 0.999:
		_draw_structure_tags()
	_draw_selection(now)
	if houses_alpha >= 0.999:
		_draw_site_bars()
	_draw_brush_preview(now)

	_draw_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_terrain(now: float) -> void:
	if _terrain_texture == null or _terrain_rev_seen != sim.terrain_rev or _terrain_dims_seen != Vector2i(sim.cols, sim.rows):
		_rebuild_terrain_texture()
	_draw_ci.draw_texture_rect(_terrain_texture, Rect2(Vector2.ZERO, _world_px_size()), false)
	# LOD：整图（1/3×）视角下跳过逐格水波/浆果/矿点细节，保证 60 FPS；区域视角恢复正常细节。
	if _observer != null and _observer.active and _observer.zoom < 0.6:
		return
	_draw_terrain_overlays(now)


func _fill_img(img: Image, x: float, y: float, w: float, h: float, color: Color) -> void:
	# 仅在地形基底重建时使用；坐标均为整数像素。
	img.fill_rect(Rect2i(int(x), int(y), int(w), int(h)), color)


func _rebuild_terrain_texture() -> void:
	var img := Image.create_empty(int(sim.cols) * Sim.TILE, int(sim.rows) * Sim.TILE, false, Image.FORMAT_RGBA8)
	img.fill(P_GRASS)
	_paint_terrain_base_image(img)
	if _terrain_texture == null or _terrain_dims_seen != Vector2i(sim.cols, sim.rows):
		# 世界尺寸变化（legacy 48×30 ↔ 大世界 144×60）时重建纹理，不能 update 不同尺寸。
		_terrain_texture = ImageTexture.create_from_image(img)
	else:
		_terrain_texture.update(img)
	_terrain_rev_seen = sim.terrain_rev
	_terrain_dims_seen = Vector2i(sim.cols, sim.rows)


## 草地、水域底色、森林、岸线等“基底地形”被烘焙进一张 960×600 的纹理。
## 只有地形类型真正改变（神之手改地形 / 放房子）时才重建，逐帧绘制的是
## 水波、浆果和灌木等轻量动态部分。
func _paint_terrain_base_image(img: Image) -> void:
	for y in range(sim.rows):
		for x in range(sim.cols):
			var t = sim.world[y][x]
			var ix := x * Sim.TILE
			var iy := y * Sim.TILE
			var h: float = sim.hash01(x, y, 1)

			if t.terrain == "water":
				_fill_img(img, ix, iy, 20.0, 20.0, P_WATER_DARK if sim.hash01(x, y, 8) < 0.24 else P_WATER)
				if h < 0.28:
					_fill_img(img, ix + 2.0 + floorf(sim.hash01(x, y, 2) * 9.0), iy + 4.0 + floorf(sim.hash01(x, y, 3) * 9.0), 8.0, 3.0, P_WATER_DARK)
				if h > 0.8:
					_fill_img(img, ix + 3.0, iy + 12.0, 5.0, 3.0, P_WATER_DEEP)
			elif t.terrain == "forest":
				_paint_forest_base(img, ix, iy, x, y)
			elif t.terrain == "mountain":
				_paint_mountain_base(img, ix, iy, x, y)
			else:
				_fill_img(img, ix, iy, 20.0, 20.0, P_GRASS_ALT if h >= 0.5 else P_GRASS)
				var h2: float = sim.hash01(x, y, 6)
				if h2 < 0.42:
					_fill_img(img, ix + 2.0 + floorf(sim.hash01(x, y, 7) * 13.0), iy + 8.0 + floorf(sim.hash01(x, y, 8) * 9.0), 5.0, 3.0, P_GRASS_DARK)
				if h > 0.3:
					var bx := ix + 3.0 + floorf(sim.hash01(x, y, 9) * 11.0)
					var by := iy + 4.0 + floorf(sim.hash01(x, y, 10) * 9.0)
					_fill_img(img, bx, by, 2.0, 4.0, P_GRASS_BLADE)
					_fill_img(img, bx + 3.0, by + 1.0, 2.0, 3.0, P_GRASS_BLADE)
				if h2 > 0.75:
					_fill_img(img, ix + 3.0 + floorf(sim.hash01(x, y, 11) * 12.0), iy + 3.0 + floorf(sim.hash01(x, y, 12) * 12.0), 2.0, 2.0, P_GRASS_HI)
			# J1：新群系装饰贴花（仅大世界有 biome_map；legacy 为空，画面不变）。
			if not _j1_biome_img.is_empty():
				var bid: String = sim.biome_at(x, y)
				if bid != "" and _j1_biome_img.has(bid):
					img.blend_rect(_j1_biome_img[bid], Rect2i(0, 0, 20, 20), Vector2i(ix, iy))

	# 浅绿色岸线
	for y in range(sim.rows):
		for x in range(sim.cols):
			if sim.world[y][x].terrain == "water":
				continue
			if sim.world[y][x].terrain == "mountain":
				continue
			var ix := x * Sim.TILE
			var iy := y * Sim.TILE
			if y > 0 and sim.world[y - 1][x].terrain == "water":
				_fill_img(img, ix, iy, 20.0, 2.0, P_BANK)
			if y < sim.rows - 1 and sim.world[y + 1][x].terrain == "water":
				_fill_img(img, ix, iy + 18.0, 20.0, 2.0, P_BANK)
			if x > 0 and sim.world[y][x - 1].terrain == "water":
				_fill_img(img, ix, iy, 2.0, 20.0, P_BANK)
			if x < sim.cols - 1 and sim.world[y][x + 1].terrain == "water":
				_fill_img(img, ix + 18.0, iy, 2.0, 20.0, P_BANK)


func _paint_mountain_base(img: Image, ix: int, iy: int, x: int, y: int) -> void:
	var style := 0 if sim.hash01(x, y, 61) < 0.5 else 1
	_fill_img(img, ix, iy, 20.0, 20.0, P_MOUNTAIN if style == 0 else P_MOUNTAIN_ALT)
	# 地面阴影
	_fill_img(img, ix, iy + 15.0, 20.0, 5.0, P_MOUNTAIN_DARK)
	_fill_img(img, ix + 2.0, iy + 17.0, 16.0, 2.0, P_MOUNTAIN_DEEP)
	# 主峰
	_fill_img(img, ix + 7.0, iy + 2.0, 6.0, 2.0, P_SNOW if style == 0 else P_MOUNTAIN_LIGHT)
	_fill_img(img, ix + 6.0, iy + 4.0, 8.0, 2.0, P_MOUNTAIN_LIGHT)
	_fill_img(img, ix + 5.0, iy + 6.0, 10.0, 2.0, P_MOUNTAIN_LIGHT)
	_fill_img(img, ix + 4.0, iy + 8.0, 12.0, 3.0, P_MOUNTAIN)
	_fill_img(img, ix + 3.0, iy + 11.0, 14.0, 4.0, P_MOUNTAIN_DARK)
	_fill_img(img, ix + 2.0, iy + 15.0, 16.0, 2.0, P_MOUNTAIN_DEEP)
	# 主峰受光面与裂缝
	_fill_img(img, ix + 8.0, iy + 4.0, 2.0, 3.0, P_MOUNTAIN_LIGHT)
	_fill_img(img, ix + 6.0, iy + 7.0, 3.0, 3.0, P_MOUNTAIN_LIGHT)
	_fill_img(img, ix + 12.0, iy + 7.0, 2.0, 5.0, P_MOUNTAIN_DEEP)
	_fill_img(img, ix + 10.0, iy + 10.0, 2.0, 4.0, Color("#3c4559"))
	# 次峰
	if style == 0:
		_fill_img(img, ix + 14.0, iy + 8.0, 4.0, 2.0, P_MOUNTAIN_LIGHT)
		_fill_img(img, ix + 13.0, iy + 10.0, 6.0, 4.0, P_MOUNTAIN)
		_fill_img(img, ix + 15.0, iy + 14.0, 5.0, 3.0, P_MOUNTAIN_DARK)
		_fill_img(img, ix + 16.0, iy + 9.0, 2.0, 2.0, P_SNOW)
	else:
		_fill_img(img, ix + 2.0, iy + 9.0, 4.0, 2.0, P_MOUNTAIN_LIGHT)
		_fill_img(img, ix + 1.0, iy + 11.0, 6.0, 4.0, P_MOUNTAIN)
		_fill_img(img, ix + 2.0, iy + 15.0, 5.0, 2.0, P_MOUNTAIN_DARK)
		_fill_img(img, ix + 3.0, iy + 10.0, 2.0, 2.0, P_SNOW)
	# 山脚碎石
	_fill_img(img, ix + 3.0 + floorf(sim.hash01(x, y, 62) * 4.0), iy + 18.0, 3.0, 2.0, P_MOUNTAIN_LIGHT)
	_fill_img(img, ix + 13.0 + floorf(sim.hash01(x, y, 63) * 4.0), iy + 18.0, 2.0, 2.0, P_MOUNTAIN_DARK)


func _paint_forest_base(img: Image, ix: int, iy: int, x: int, y: int) -> void:
	var style := 0 if sim.hash01(x, y, 55) < 0.5 else 1
	_fill_img(img, ix, iy, 20.0, 20.0, P_FOREST if style == 0 else P_FOREST_ALT)
	_fill_img(img, ix + 2.0 + floorf(sim.hash01(x, y, 56) * 14.0), iy + 15.0 + floorf(sim.hash01(x, y, 57) * 3.0), 4.0, 3.0, P_FOREST_DARK)
	# 树干
	_fill_img(img, ix + 9.0, iy + 12.0, 2.0, 7.0, P_TRUNK)
	_fill_img(img, ix + 8.0, iy + 18.0, 4.0, 1.0, Color("#4a2e1d"))

	if style == 0:
		# 圆润阔叶树
		_fill_img(img, ix + 5.0, iy + 1.0, 10.0, 2.0, P_FOREST_DARK)
		_fill_img(img, ix + 3.0, iy + 3.0, 14.0, 2.0, P_FOREST_DARK)
		_fill_img(img, ix + 2.0, iy + 5.0, 16.0, 3.0, P_FOREST_DARK)
		_fill_img(img, ix + 1.0, iy + 8.0, 18.0, 4.0, P_FOREST_DARK)
		_fill_img(img, ix + 3.0, iy + 12.0, 14.0, 2.0, P_FOREST_DARK)

		_fill_img(img, ix + 6.0, iy + 2.0, 8.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 4.0, iy + 4.0, 12.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 3.0, iy + 6.0, 14.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 2.0, iy + 9.0, 16.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 3.0, iy + 12.0, 14.0, 1.0, P_FOREST_MID)

		_fill_img(img, ix + 6.0, iy + 3.0, 4.0, 2.0, P_FOREST_LIGHT)
		_fill_img(img, ix + 5.0, iy + 5.0, 3.0, 2.0, P_FOREST_LIGHT)
		if sim.hash01(x, y, 58) > 0.45:
			_fill_img(img, ix + 12.0, iy + 4.0, 2.0, 2.0, P_FOREST_LIGHT)

		_fill_img(img, ix + 12.0, iy + 7.0, 4.0, 2.0, P_FOREST_DEEP)
		_fill_img(img, ix + 5.0, iy + 10.0, 4.0, 1.0, P_FOREST_DEEP)
	else:
		# 层叠松树
		_fill_img(img, ix + 7.0, iy + 1.0, 6.0, 2.0, P_FOREST_DARK)
		_fill_img(img, ix + 5.0, iy + 3.0, 10.0, 2.0, P_FOREST_DARK)
		_fill_img(img, ix + 3.0, iy + 5.0, 14.0, 2.0, P_FOREST_DARK)
		_fill_img(img, ix + 2.0, iy + 7.0, 16.0, 3.0, P_FOREST_DARK)
		_fill_img(img, ix + 1.0, iy + 10.0, 18.0, 3.0, P_FOREST_DARK)
		_fill_img(img, ix + 3.0, iy + 13.0, 14.0, 1.0, P_FOREST_DARK)

		_fill_img(img, ix + 8.0, iy + 2.0, 4.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 6.0, iy + 4.0, 8.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 5.0, iy + 6.0, 10.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 4.0, iy + 8.0, 12.0, 2.0, P_FOREST_MID)
		_fill_img(img, ix + 3.0, iy + 10.0, 14.0, 2.0, P_FOREST_MID)

		_fill_img(img, ix + 8.0, iy + 3.0, 2.0, 2.0, P_FOREST_LIGHT)
		_fill_img(img, ix + 6.0, iy + 5.0, 3.0, 2.0, P_FOREST_LIGHT)
		_fill_img(img, ix + 5.0, iy + 8.0, 3.0, 2.0, P_FOREST_LIGHT)
		if sim.hash01(x, y, 59) > 0.5:
			_fill_img(img, ix + 13.0, iy + 7.0, 2.0, 2.0, P_FOREST_LIGHT)

		_fill_img(img, ix + 12.0, iy + 9.0, 4.0, 2.0, P_FOREST_DEEP)
		_fill_img(img, ix + 5.0, iy + 11.0, 4.0, 1.0, P_FOREST_DEEP)


func _draw_terrain_overlays(now: float) -> void:
	var vr: Rect2i = _visible_tile_range()
	for y in range(vr.position.y, vr.end.y):
		for x in range(vr.position.x, vr.end.x):
			var t = sim.world[y][x]
			if t.terrain == "water":
				var h: float = sim.hash01(x, y, 1)
				var phase := now * 1.7 + h * 6.283 + float(x) * 0.33 + float(y) * 0.57
				var wave := sin(phase)
				if wave > 0.05:
					var px := float(x * Sim.TILE)
					var py := float(y * Sim.TILE)
					var a := 0.3 + 0.42 * wave
					var wx := px + 2.0 + floorf(sim.hash01(x, y, 4) * 8.0)
					var wy := py + 4.0 + floorf(sim.hash01(x, y, 5) * 9.0)
					_draw_ci.draw_rect(Rect2(wx, wy, 6.0, 2.0), Color(P_WATER_LIGHT, a))
					if wave > 0.62:
						var wx2 := px + 3.0 + floorf(sim.hash01(x, y, 6) * 7.0)
						var wy2 := py + 12.0 + floorf(sim.hash01(x, y, 7) * 4.0)
						_draw_ci.draw_rect(Rect2(wx2, wy2, 4.0, 2.0), Color(P_WATER_LIGHT, a))
			elif t.terrain == "forest":
				if t.berries > 0:
					var style := 0 if sim.hash01(x, y, 55) < 0.5 else 1
					var berry_pos: Array = []
					if style == 0:
						berry_pos = [[6, 5], [12, 5], [10, 8], [4, 9], [14, 8]]
					else:
						berry_pos = [[6, 6], [11, 5], [8, 8], [12, 9], [4, 10]]
					var px2 := float(x * Sim.TILE)
					var py2 := float(y * Sim.TILE)
					for i in range(mini(t.berries, berry_pos.size())):
						_draw_berry(px2 + float(berry_pos[i][0]), py2 + float(berry_pos[i][1]))
			elif t.terrain == "mountain":
				if t.ore > 0 and t.ore_kind != "":
					_draw_ore_dots(float(x * Sim.TILE), float(y * Sim.TILE), t.ore_kind, clampi(t.ore, 1, 4))
			else:
				if t.bush:
					_draw_bush(float(x * Sim.TILE), float(y * Sim.TILE), t, x, y)


func _draw_berry(bx: float, by: float) -> void:
	_draw_ci.draw_rect(Rect2(bx, by, 4.0, 4.0), P_BERRY_DARK)
	_draw_ci.draw_rect(Rect2(bx, by, 3.0, 3.0), P_BERRY)
	_draw_ci.draw_rect(Rect2(bx, by, 1.0, 1.0), P_BERRY_HI)


## 矿点：叠在山地上的小色点（石料=银白，铁矿=锈橙）。数量随剩余储量减少。
func _draw_ore_dots(px: float, py: float, kind: String, count: int, alpha: float = 1.0) -> void:
	var spots := [[7, 8], [13, 10], [5, 12], [11, 4]]
	var n := mini(clampi(count, 1, spots.size()), spots.size())
	for i in range(n):
		var x: float = px + float(spots[i][0])
		var y: float = py + float(spots[i][1])
		if kind == "iron":
			_draw_ci.draw_rect(Rect2(x - 1.0, y - 1.0, 5.0, 5.0), Color(P_ORE_IRON_DARK, alpha))
			_draw_ci.draw_rect(Rect2(x, y, 3.0, 3.0), Color(P_ORE_IRON, alpha))
			_draw_ci.draw_rect(Rect2(x, y, 2.0, 1.0), Color(P_ORE_IRON_HI, alpha))
		else:
			_draw_ci.draw_rect(Rect2(x - 1.0, y - 1.0, 5.0, 5.0), Color(P_ORE_STONE_DARK, alpha))
			_draw_ci.draw_rect(Rect2(x, y, 3.0, 3.0), Color(P_ORE_STONE, alpha))
			_draw_ci.draw_rect(Rect2(x, y, 2.0, 1.0), Color("#ffffff", alpha))


func _draw_bush(px: float, py: float, t, _x: int, _y: int) -> void:
	_draw_ci.draw_rect(Rect2(px + 4.0, py + 11.0, 12.0, 3.0), Color("#225f37"))
	_draw_ci.draw_rect(Rect2(px + 4.0, py + 7.0, 12.0, 5.0), Color("#2c7a46"))
	_draw_ci.draw_rect(Rect2(px + 6.0, py + 5.0, 8.0, 2.0), Color("#2c7a46"))
	_draw_ci.draw_rect(Rect2(px + 6.0, py + 12.0, 8.0, 2.0), Color("#2c7a46"))
	_draw_ci.draw_rect(Rect2(px + 6.0, py + 6.0, 8.0, 2.0), Color("#3b9158"))
	_draw_ci.draw_rect(Rect2(px + 6.0, py + 7.0, 3.0, 2.0), Color("#5aad69"))
	_draw_ci.draw_rect(Rect2(px + 11.0, py + 9.0, 2.0, 2.0), Color("#5aad69"))
	var berry_pos := [[7, 8], [10, 6], [11, 10], [5, 10], [13, 8]]
	for i in range(mini(t.berries, berry_pos.size())):
		_draw_berry(px + float(berry_pos[i][0]), py + float(berry_pos[i][1]))


func _dash_rect_custom(rect: Rect2, color: Color, width: float, dash: float) -> void:
	_draw_ci.draw_dashed_line(rect.position, Vector2(rect.position.x + rect.size.x, rect.position.y), color, width, dash, true)
	_draw_ci.draw_dashed_line(Vector2(rect.position.x + rect.size.x, rect.position.y), rect.position + rect.size, color, width, dash, true)
	_draw_ci.draw_dashed_line(Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y), Vector2(rect.position.x, rect.position.y + rect.size.y), color, width, dash, true)
	_draw_ci.draw_dashed_line(Vector2(rect.position.x, rect.position.y + rect.size.y), rect.position, color, width, dash, true)


## 在 3×3 地块内绘制 house.aseprite 的某一帧（裁边后 46×54，居中偏下）。
func _draw_house_frame(index: int, x: float, y: float, modulate: Color = Color.WHITE, alpha: float = 1.0) -> bool:
	if _house_frames.is_empty():
		return false
	var idx := clampi(index, 0, _house_frames.size() - 1)
	var color := Color(modulate.r, modulate.g, modulate.b, modulate.a * alpha)
	_draw_ci.draw_texture_rect(
		_house_frames[idx],
		Rect2(x + HOUSE_DRAW_OFFSET.x, y + HOUSE_DRAW_OFFSET.y, HOUSE_DRAW_SIZE.x, HOUSE_DRAW_SIZE.y),
		false, color
	)
	return true


## 在 3×3 地块内绘制 storehouse.aseprite 的某一帧（裁边后 48×54，居中偏下）。
func _draw_storehouse_frame(index: int, x: float, y: float, modulate: Color = Color.WHITE, alpha: float = 1.0) -> bool:
	if _storehouse_frames.is_empty():
		return false
	var idx := clampi(index, 0, _storehouse_frames.size() - 1)
	var color := Color(modulate.r, modulate.g, modulate.b, modulate.a * alpha)
	_draw_ci.draw_texture_rect(
		_storehouse_frames[idx],
		Rect2(x + STOREHOUSE_DRAW_OFFSET.x, y + STOREHOUSE_DRAW_OFFSET.y, STOREHOUSE_DRAW_SIZE.x, STOREHOUSE_DRAW_SIZE.y),
		false, color
	)
	return true


## 在 3×3 地块内绘制 magic_tower.aseprite 的某一帧（裁边后 26×54，居中）。
func _draw_tower_frame(index: int, x: float, y: float, modulate: Color = Color.WHITE, alpha: float = 1.0) -> bool:
	if _tower_frames.is_empty():
		return false
	var idx := clampi(index, 0, _tower_frames.size() - 1)
	var color := Color(modulate.r, modulate.g, modulate.b, modulate.a * alpha)
	_draw_ci.draw_texture_rect(
		_tower_frames[idx],
		Rect2(x + TOWER_DRAW_OFFSET.x, y + TOWER_DRAW_OFFSET.y, TOWER_DRAW_SIZE.x, TOWER_DRAW_SIZE.y),
		false, color
	)
	return true


## 在 3×3 地块内绘制 miningfactory.aseprite（单帧 32×32，裁边后 62×42，靠下对齐）。
func _draw_mine_frame(index: int, x: float, y: float, modulate: Color = Color.WHITE, alpha: float = 1.0) -> bool:
	if _mine_frames.is_empty():
		return false
	var idx := clampi(index, 0, _mine_frames.size() - 1)
	var color := Color(modulate.r, modulate.g, modulate.b, modulate.a * alpha)
	_draw_ci.draw_texture_rect(
		_mine_frames[idx],
		Rect2(x + MINE_DRAW_OFFSET.x, y + MINE_DRAW_OFFSET.y, MINE_DRAW_SIZE.x, MINE_DRAW_SIZE.y),
		false, color
	)
	return true


func _draw_site_kind_frame(kind: String, index: int, x: float, y: float, modulate: Color = Color.WHITE, alpha: float = 1.0) -> bool:
	match kind:
		"storehouse":
			return _draw_storehouse_frame(index, x, y, modulate, alpha)
		"tower":
			return _draw_tower_frame(index, x, y, modulate, alpha)
		"mine":
			return _draw_mine_frame(index, x, y, modulate, alpha)
		_:
			return _draw_house_frame(index, x, y, modulate, alpha)


func _site_final_frame(kind: String) -> int:
	match kind:
		"storehouse":
			return STOREHOUSE_FINAL_FRAME
		"tower":
			return TOWER_FINAL_FRAME
		"mine":
			return MINE_FINAL_FRAME
		_:
			return HOUSE_FINAL_FRAME


func _draw_sites() -> void:
	for s in sim.sites:
		var x := float(s.hx * Sim.TILE)
		var y := float(s.hy * Sim.TILE)
		var final_frame: int = _site_final_frame(s.kind)
		if s.wood_paid:
			# 木材已交付：按进度播放 0..前成品帧，进度满后替换为成品帧。
			var stage := mini(int(floor(clampf(s.progress, 0.0, 1.0) * float(final_frame) + 0.000001)), final_frame - 1)
			_draw_site_kind_frame(s.kind, stage, x, y)
		elif s.owner_id == -1:
			# 待认领蓝图：蓝色半透明底 + 蓝色虚线框 + 蓝色调第 0 帧。
			_draw_ci.draw_rect(Rect2(x + 2.0, y + 2.0, 56.0, 56.0), Color(0.42, 0.67, 1.0, 0.12))
			_dash_rect_custom(Rect2(x + 2.0, y + 2.0, 56.0, 56.0), Color("#78b9ff"), 1.6, 5.0)
			_draw_site_kind_frame(s.kind, 0, x, y, Color(0.58, 0.80, 1.0, 0.96), 0.96)
		else:
			# 已认领、正在收集木材：原色第 0 帧 + 暖棕色虚线框。
			_draw_ci.draw_rect(Rect2(x + 2.0, y + 2.0, 56.0, 56.0), Color(0.84, 0.62, 0.32, 0.08))
			_dash_rect_custom(Rect2(x + 2.0, y + 2.0, 56.0, 56.0), Color("#bd8851"), 1.6, 5.0)
			_draw_site_kind_frame(s.kind, 0, x, y)


func _draw_house(h, alpha: float = 1.0) -> void:
	var x := float(h.hx * Sim.TILE)
	var y := float(h.hy * Sim.TILE)
	if not _draw_house_frame(HOUSE_FINAL_FRAME, x, y, Color.WHITE, alpha):
		# 图集缺省时的极简占位，保证游戏不崩溃。
		_draw_ci.draw_rect(Rect2(x + 8.0, y + 10.0, 44.0, 44.0), Color("#e8c581", alpha))
		_draw_ci.draw_rect(Rect2(x + 8.0, y + 10.0, 44.0, 18.0), Color("#b86845", alpha))
		_draw_ci.draw_rect(Rect2(x + 22.0, y + 38.0, 16.0, 16.0), Color("#5a3624", alpha))


func _draw_structure(st, alpha: float = 1.0) -> void:
	var x := float(st.hx * Sim.TILE)
	var y := float(st.hy * Sim.TILE)
	if st.kind == "tower":
		if not _draw_tower_frame(TOWER_FINAL_FRAME, x, y, Color.WHITE, alpha):
			_draw_ci.draw_rect(Rect2(x + 24.0, y + 12.0, 12.0, 42.0), Color("#8f93b8", alpha))
			_draw_ci.draw_rect(Rect2(x + 26.0, y + 4.0, 8.0, 12.0), Color("#c2a5ff", alpha))
			_draw_ci.draw_rect(Rect2(x + 18.0, y + 48.0, 24.0, 8.0), Color("#747a9c", alpha))
		return
	if st.kind == "mine":
		if not _draw_mine_frame(MINE_FINAL_FRAME, x, y, Color.WHITE, alpha):
			_draw_ci.draw_rect(Rect2(x + 4.0, y + 24.0, 52.0, 32.0), Color("#8a93a8", alpha))
			_draw_ci.draw_rect(Rect2(x + 16.0, y + 34.0, 28.0, 22.0), Color("#2a1d18", alpha))
			_draw_ci.draw_rect(Rect2(x + 20.0, y + 38.0, 20.0, 18.0), Color("#120c0b", alpha))
			_draw_ci.draw_rect(Rect2(x + 22.0, y + 30.0, 4.0, 26.0), Color("#7a4e34", alpha))
			_draw_ci.draw_rect(Rect2(x + 34.0, y + 30.0, 4.0, 26.0), Color("#7a4e34", alpha))
			_draw_ci.draw_rect(Rect2(x + 18.0, y + 29.0, 24.0, 4.0), Color("#93603e", alpha))
		return
	if not _draw_storehouse_frame(STOREHOUSE_FINAL_FRAME, x, y, Color.WHITE, alpha):
		# 图集缺省时的极简占位。
		_draw_ci.draw_rect(Rect2(x + 8.0, y + 12.0, 44.0, 42.0), Color("#b8774f", alpha))
		_draw_ci.draw_rect(Rect2(x + 8.0, y + 12.0, 44.0, 18.0), Color("#b04d46", alpha))
		_draw_ci.draw_rect(Rect2(x + 22.0, y + 38.0, 16.0, 16.0), Color("#3f1514", alpha))


## 社区建筑标签：仓库、知识塔完成后在左上角显示类型，和普通住宅区分开。
func _draw_structure_tags() -> void:
	for st in sim.structures:
		var x := float(st.hx * Sim.TILE)
		var y := float(st.hy * Sim.TILE)
		if st.kind == "tower":
			_draw_site_chip(x + 3.0, y + 3.0, "知识塔", Color("#1e1838"), Color("#7a63c8"), Color("#e4d9ff"))
		elif st.kind == "mine":
			_draw_site_chip(x + 3.0, y + 3.0, "矿场", Color("#2a2218"), Color("#b58a4a"), Color("#ffe0b0"))
		else:
			_draw_site_chip(x + 3.0, y + 3.0, "仓库", Color("#2a2018"), Color("#a87844"), Color("#ffe0b0"))


func _draw_house_windows(h, alpha: float) -> void:
	var x := float(h.hx * Sim.TILE)
	var y := float(h.hy * Sim.TILE)
	# 窗口周围投在红屋顶/墙面的暖光。
	_draw_ci.draw_rect(Rect2(x + 21.0, y + 32.0, 24.0, 20.0), Color(1.0, 0.73, 0.36, 0.10 * alpha))
	_draw_ci.draw_rect(Rect2(x + 5.0, y + 34.0, 11.0, 15.0), Color(1.0, 0.73, 0.36, 0.07 * alpha))
	# 主屋山墙下的窗（对应 house.aseprite 第 5 帧的暗色开口，原图 x=15..20, y=20..24）。
	_draw_ci.draw_rect(Rect2(x + 29.0, y + 39.0, 8.0, 6.0), Color(P_GLASS_GLOW, alpha))
	_draw_ci.draw_rect(Rect2(x + 29.0, y + 39.0, 8.0, 2.0), Color(1.0, 0.92, 0.68, minf(1.0, alpha * 1.1)))
	_draw_ci.draw_rect(Rect2(x + 33.0, y + 39.0, 1.0, 6.0), Color("#9b6a2e"))
	_draw_ci.draw_rect(Rect2(x + 29.0, y + 42.0, 8.0, 1.0), Color("#9b6a2e"))
	# 左侧偏屋的小窗（对应原图暗色开口，原图 x=6..8, y=18..24）。
	_draw_ci.draw_rect(Rect2(x + 9.0, y + 38.0, 4.0, 8.0), Color(P_GLASS_GLOW, alpha * 0.9))
	_draw_ci.draw_rect(Rect2(x + 9.0, y + 38.0, 4.0, 2.0), Color(1.0, 0.92, 0.68, minf(1.0, alpha * 1.05)))
	_draw_ci.draw_rect(Rect2(x + 9.0, y + 42.0, 4.0, 1.0), Color("#9b6a2e"))

## J1：门廊工作点徽记（户主职业）——只在大世界区域视角的普通地形模式显示。
func _draw_house_job_badge(h) -> void:
	if h.owner_id == -1:
		return
	var owner = sim.person_by_id.get(h.owner_id)
	if owner == null or not owner.alive:
		return
	var jid := String(owner.profession)
	if jid == "" or not _j1_job_tex.has(jid) or _j1_job_tex[jid] == null:
		return
	var bx := float(h.hx * Sim.TILE) + 42.0
	var by := float(h.hy * Sim.TILE) + 4.0
	_draw_ci.draw_rect(Rect2(bx - 1.0, by - 1.0, 14.0, 14.0), Color(7.0 / 255.0, 14.0 / 255.0, 26.0 / 255.0, 0.72))
	_draw_ci.draw_texture_rect(_j1_job_tex[jid], Rect2(bx, by, 12.0, 12.0), false)


func _ensure_j1_animal_spots() -> void:
	var now: int = Time.get_ticks_msec()
	if int(_j1_animal_cache.get("rev", -1)) == sim.terrain_rev and now - int(_j1_animal_cache.get("t", 0)) < 1500:
		return
	var fish_spots: Array = []
	var sheep_spots: Array = []
	if sim.is_ecology_enabled():
		var water: Array = []
		var land: Array = []
		for ri in range(sim.regions.size()):
			var st: Dictionary = sim.ecology_region_state(ri)
			var fish_n: float = float(st.get("fish", 0.0))
			var sheep_n: float = float(st.get("sheep_total", 0.0))
			var want_f: int = clampi(int(round(fish_n / 12.0)), 0, 8) if fish_n > 1.0 else 0
			var want_s: int = clampi(int(round(sheep_n / 8.0)), 0, 6) if sheep_n > 0.5 else 0
			if want_f <= 0 and want_s <= 0:
				continue
			var r: Dictionary = sim.regions[ri]
			water.clear()
			land.clear()
			for y in range(int(r["y0"]), int(r["y1"]) + 1):
				for x in range(int(r["x0"]), int(r["x1"]) + 1):
					var t = sim.world[y][x]
					if t.terrain == "water":
						water.append(Vector2i(x, y))
					elif t.terrain == "grass" and not t.bush and sim.house_map[y * sim.cols + x] == 0 and sim.structure_map[y * sim.cols + x] == 0 and sim.site_map[y * sim.cols + x] == 0:
						land.append(Vector2i(x, y))
			for k in range(want_f):
				if water.is_empty():
					break
				var wi: int = int(floor(sim.hash01(ri * 37 + k, k * 11 + 3, 501) * float(water.size()))) % water.size()
				fish_spots.append(Vector2(float(water[wi].x * Sim.TILE) + 4.0, float(water[wi].y * Sim.TILE) + 6.0))
			for k2 in range(want_s):
				if land.is_empty():
					break
				var li: int = int(floor(sim.hash01(ri * 53 + k2, k2 * 7 + 5, 502) * float(land.size()))) % land.size()
				sheep_spots.append(Vector2(float(land[li].x * Sim.TILE) + 3.0, float(land[li].y * Sim.TILE) + 5.0))
	_j1_animal_cache = {"rev": sim.terrain_rev, "t": now, "fish": fish_spots, "sheep": sheep_spots}


## J1：鱼/羊的最小视觉提示（数据是区域级，位置仅作示意图标，不代表个体坐标）。
func _draw_j1_animals() -> void:
	if not sim.is_ecology_enabled() or (_j1_fish_tex == null and _j1_sheep_tex == null):
		return
	_ensure_j1_animal_spots()
	var view: Rect2 = _visible_world_rect()
	if _j1_fish_tex != null:
		for sp in _j1_animal_cache.get("fish", []):
			var p: Vector2 = sp
			if _block_visible(p.x, p.y, 12.0, 8.0, view):
				_draw_ci.draw_texture_rect(_j1_fish_tex, Rect2(p.x, p.y, 12.0, 8.0), false)
	if _j1_sheep_tex != null:
		for sp2 in _j1_animal_cache.get("sheep", []):
			var p2: Vector2 = sp2
			if _block_visible(p2.x, p2.y, 14.0, 12.0, view):
				_draw_ci.draw_texture_rect(_j1_sheep_tex, Rect2(p2.x, p2.y, 14.0, 12.0), false)


func _draw_person(p, alpha: float = 1.0) -> void:
	var cx := roundf(p.px)
	var cy := roundf(p.py)
	var bob := -1.0 if (p.path.size() > 0 and int(floor(p.walk_phase / 7.0)) % 2 == 1) else 0.0
	var x := cx - 3.0
	var y := cy + 4.0 + bob - 13.0

	if _observer != null and _observer.active:
		var rid := String(p.race_id)
		if _j1_race_tex.has(rid) and _j1_race_tex[rid] != null:
			_draw_ci.draw_rect(Rect2(cx - 4.0, cy + 5.0, 8.0, 2.0), Color(5.0 / 255.0, 13.0 / 255.0, 24.0 / 255.0, 0.24 * alpha))
			_draw_ci.draw_texture_rect(_j1_race_tex[rid], Rect2(cx - 6.0, cy - 11.0 + bob, 12.0, 16.0), false, Color(1, 1, 1, alpha))
			return

	# 地面阴影
	_draw_ci.draw_rect(Rect2(cx - 4.0, cy + 5.0, 8.0, 2.0), Color(5.0 / 255.0, 13.0 / 255.0, 24.0 / 255.0, 0.24 * alpha))
	# 深色像素描边
	_draw_ci.draw_rect(Rect2(x, y, 7.0, 13.0), Color(P_RED_DARK, alpha))
	# 恰好两枚竖直红色像素，中间留 1px 深色缝隙
	_draw_ci.draw_rect(Rect2(x + 1.0, y + 1.0, 5.0, 5.0), Color(P_RED, alpha))
	_draw_ci.draw_rect(Rect2(x + 1.0, y + 7.0, 5.0, 5.0), Color(P_RED, alpha))


func _draw_night_overlay(dark: float, t: float) -> void:
	if dark <= 0.001:
		return
	var ws: Vector2 = _world_px_size()
	_draw_ci.draw_rect(Rect2(0.0, 0.0, ws.x, ws.y), Color(P_NIGHT, dark))

	var warm := 0.0
	if t < Sim.DAY_LENGTH:
		var start := Sim.DAY_LENGTH - 4.5
		if t > start:
			warm = (t - start) / 4.5
	else:
		var start2 := Sim.CYCLE - 3.0
		if t > start2:
			warm = (Sim.CYCLE - t) / 3.0
	if warm > 0.0:
		_draw_ci.draw_rect(Rect2(0.0, 0.0, ws.x, ws.y), Color(P_NIGHT_WARM, warm * 0.055))


func _draw_fireflies(now: float, glow: float) -> void:
	var ws: Vector2 = _world_px_size()
	var count := 34
	if _observer != null and _observer.active:
		count = 34 * 6
	var view: Rect2 = _visible_world_rect()
	for i in range(count):
		var fx: float = sim.hash01(i * 3 + 1, i * 7 + 2, 71)
		var fy: float = sim.hash01(i * 11 + 5, i * 5 + 3, 72)
		var x := int(floorf(fx * ws.x))
		var y := int(floorf(fy * ws.y))
		var tx := int(x / Sim.TILE)
		var ty := int(y / Sim.TILE)
		if tx < 0 or ty < 0 or tx >= sim.cols or ty >= sim.rows:
			continue
		if float(x) < view.position.x - 4.0 or float(x) > view.end.x + 4.0 or float(y) < view.position.y - 4.0 or float(y) > view.end.y + 4.0:
			continue
		if sim.world[ty][tx].terrain == "water":
			continue
		var idx: int = ty * sim.cols + tx
		if sim.house_map[idx] != 0 or sim.structure_map[idx] != 0 or sim.site_map[idx] != 0:
			continue
		var tw := sin(now * 1.6 + float(i) * 2.17) * 0.5 + 0.5
		if tw < 0.25:
			continue
		var glide := roundf(sin(now * 0.7 + float(i)) * 3.0)
		var px := clampf(float(x) + glide, 0.0, ws.x - 2.0)
		var base_col := Color("#fff0a8") if i % 5 == 0 else Color("#d8f29a")
		var alpha := (0.2 + 0.6 * tw) * glow
		_draw_ci.draw_rect(Rect2(px, float(y), 2.0, 2.0), Color(base_col, alpha))
		if tw > 0.76:
			_draw_ci.draw_rect(Rect2(clampf(px - 2.0, 0.0, ws.x - 1.0), clampf(float(y) - 1.0, 0.0, ws.y - 1.0), 1.0, 1.0), Color(base_col, alpha * 0.55))
			_draw_ci.draw_rect(Rect2(clampf(px + 3.0, 0.0, ws.x - 1.0), clampf(float(y) + 2.0, 0.0, ws.y - 1.0), 1.0, 1.0), Color(base_col, alpha * 0.55))


func _draw_pixel_z(x: float, y: float, s: float, color: Color, alpha: float) -> void:
	var c := Color(color, alpha)
	_draw_ci.draw_rect(Rect2(x, y, 5.0 * s, s), c)
	_draw_ci.draw_rect(Rect2(x + 3.0 * s, y + s, s, s), c)
	_draw_ci.draw_rect(Rect2(x + 2.0 * s, y + 2.0 * s, s, s), c)
	_draw_ci.draw_rect(Rect2(x + s, y + 3.0 * s, s, s), c)
	_draw_ci.draw_rect(Rect2(x, y + 4.0 * s, 5.0 * s, s), c)


func _draw_sleep_zs(h, now: float, glow: float) -> void:
	var x := float(h.hx * Sim.TILE)
	var y := float(h.hy * Sim.TILE)
	var a := minf(1.0, glow) * 0.9
	var bob1 := roundf(sin(now * 1.8 + float(h.id) * 0.7) * 2.0)
	var bob2 := roundf(sin(now * 1.8 + float(h.id) * 0.7 + 1.4) * 2.0)
	var ws: Vector2 = _world_px_size()
	var bx1 := minf(x + 44.0, ws.x - 12.0)
	var by1 := maxf(4.0, y - 9.0) + bob1
	var bx2 := minf(x + 51.0, ws.x - 7.0)
	var by2 := maxf(2.0, y - 20.0) + bob2
	_draw_pixel_z(bx1, by1, 2.0, Color("#dbe9ff"), a)
	_draw_pixel_z(bx2, by2, 1.0, Color("#b9d0f5"), a * 0.72)


func _bracket_rects(x: float, y: float, w: float, h: float, thick: float, len: float, color: Color) -> void:
	_draw_ci.draw_rect(Rect2(x, y, len, thick), color)
	_draw_ci.draw_rect(Rect2(x, y, thick, len), color)
	_draw_ci.draw_rect(Rect2(x + w - len, y, len, thick), color)
	_draw_ci.draw_rect(Rect2(x + w - thick, y, thick, len), color)
	_draw_ci.draw_rect(Rect2(x, y + h - thick, len, thick), color)
	_draw_ci.draw_rect(Rect2(x, y + h - len, thick, len), color)
	_draw_ci.draw_rect(Rect2(x + w - len, y + h - thick, len, thick), color)
	_draw_ci.draw_rect(Rect2(x + w - thick, y + h - len, thick, len), color)


func _draw_brackets(x: float, y: float, w: float, h: float, color: Color, thick: float, len: float, alpha: float) -> void:
	_bracket_rects(x - 1.0, y - 1.0, w + 2.0, h + 2.0, thick + 2.0, len + 2.0, Color(7.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0, alpha * 0.55))
	_bracket_rects(x, y, w, h, thick, len, Color(color, alpha))


func _draw_selection(now: float) -> void:
	if _selected_type == "":
		return
	var pulse := 0.76 + 0.24 * (0.5 + 0.5 * sin(now * 4.2))

	if _selected_type == "person":
		var p = sim.person_by_id.get(_selected_id)
		if p == null:
			return
		if p.inside:
			var home = sim.house_by_id.get(p.home_id) if p.home_id != -1 else null
			if home != null and home.owner_id == p.id:
				_draw_brackets(float(home.hx * Sim.TILE) + 3.0, float(home.hy * Sim.TILE) + 3.0, 54.0, 54.0, C_GOLD, 2.0, 6.0, pulse)
			return
		var cx := roundf(p.px)
		var cy := roundf(p.py)
		_draw_brackets(cx - 7.0, cy - 12.0, 15.0, 19.0, C_GOLD, 2.0, 4.0, pulse)

		var bw := 22.0
		var bh := 4.0
		var bx := cx - 11.0
		var by := maxf(2.0, cy - 23.0)
		_draw_ci.draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(4.0 / 255.0, 10.0 / 255.0, 18.0 / 255.0, 0.86))
		_draw_ci.draw_rect(Rect2(bx, by, bw, bh), Color("#33261a"))
		_draw_ci.draw_rect(Rect2(bx, by, roundf(bw * clampf(p.hunger / 100.0, 0.0, 1.0)), bh), _bar_fill_color(_hunger_tone(p.hunger)))
		return

	if _selected_type == "house":
		var house = sim.house_by_id.get(_selected_id)
		if house != null:
			_draw_brackets(float(house.hx * Sim.TILE) + 3.0, float(house.hy * Sim.TILE) + 3.0, 54.0, 54.0, C_GOLD, 2.0, 6.0, pulse)

	if _selected_type == "structure":
		var st = sim.structure_by_id.get(_selected_id)
		if st != null:
			_draw_brackets(float(st.hx * Sim.TILE) + 3.0, float(st.hy * Sim.TILE) + 3.0, 54.0, 54.0, C_GOLD, 2.0, 6.0, pulse)


func _draw_site_progress(x: float, y: float, ratio: float, fill_color: Color) -> void:
	var bw := 44.0
	var bh := 5.0
	var bx := x + 8.0
	var by := (y - 8.0) if y >= 10.0 else (y + 62.0)
	by = clampf(by, 3.0, 592.0)
	_draw_ci.draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(4.0 / 255.0, 10.0 / 255.0, 18.0 / 255.0, 0.82))
	_draw_ci.draw_rect(Rect2(bx, by, bw, bh), Color("#33261a"))
	_draw_ci.draw_rect(Rect2(bx, by, roundf(bw * clampf(ratio, 0.0, 1.0)), bh), fill_color)
	_draw_ci.draw_rect(Rect2(bx, by, roundf(bw * clampf(ratio, 0.0, 1.0)), 1.0), Color(1, 1, 1, 0.28))


func _draw_site_chip(x: float, y: float, text: String, bg: Color, border: Color, fg: Color) -> void:
	var w := _tw(text, font_ui, 9) + 8.0
	_draw_ci.draw_style_box(_style(bg, border, 2, 1), Rect2(x, y, w, 15.0))
	_draw_ci.draw_string(font_ui, Vector2(x + 4.0, y + 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fg)


func _draw_site_bars() -> void:
	for s in sim.sites:
		var x := float(s.hx * Sim.TILE)
		var y := float(s.hy * Sim.TILE)
		if s.owner_id == -1:
			# 待认领蓝图：没有进度条，只显示一个蓝色标签。
			var bp_text := "蓝图" if s.kind == "house" else ("%s蓝图" % _kind_label(s.kind))
			_draw_site_chip(x + 3.0, y + 3.0, bp_text, Color("#10263f"), Color("#4d7fb6"), Color("#a9d5ff"))
			continue
		if not s.wood_paid:
			# 收集木材阶段：木材是村庄共享库存（顶部统计栏的“木材”），
			# 工地只显示“备料中”；库存够了就会扣款并开始施工进度条。
			var chip_text := "备料中" if s.kind == "house" else ("%s备料中" % _kind_label(s.kind))
			_draw_site_chip(x + 3.0, y + 3.0, chip_text, Color("#2a2018"), Color("#8a6238"), Color("#ffd9a3"))
			continue
		# 施工阶段：金色进度条，房子图像随进度逐帧变化。
		_draw_site_progress(x, y, clampf(s.progress, 0.0, 1.0), C_GOLD)


func _outline_rect(x: float, y: float, w: float, h: float, thick: float, color: Color) -> void:
	_draw_ci.draw_rect(Rect2(x, y, w, thick), color)
	_draw_ci.draw_rect(Rect2(x, y + h - thick, w, thick), color)
	_draw_ci.draw_rect(Rect2(x, y, thick, h), color)
	_draw_ci.draw_rect(Rect2(x + w - thick, y, thick, h), color)


func _preview_frame(x: float, y: float, w: float, h: float, color: Color, alpha: float) -> void:
	_outline_rect(x - 2.0, y - 2.0, w + 4.0, h + 4.0, 4.0, Color(7.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0, minf(1.0, alpha) * 0.8))
	_outline_rect(x, y, w, h, 2.0, Color(color, alpha))


func _preview_x(cx: float, cy: float, size: float, color: Color) -> void:
	var half := int(floor(size * 0.5))
	for i in range(-half, half, 2):
		_draw_ci.draw_rect(Rect2(cx + float(i) - 1.0, cy + float(i) - 1.0, 4.0, 4.0), Color(7.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0))
		_draw_ci.draw_rect(Rect2(cx - float(i) - 3.0, cy + float(i) - 1.0, 4.0, 4.0), Color(7.0 / 255.0, 16.0 / 255.0, 28.0 / 255.0))
	for i in range(-half, half, 2):
		_draw_ci.draw_rect(Rect2(cx + float(i), cy + float(i), 2.0, 2.0), color)
		_draw_ci.draw_rect(Rect2(cx - float(i) - 2.0, cy + float(i), 2.0, 2.0), color)


func _draw_brush_preview(now: float) -> void:
	if not _hover_canvas:
		return
	var cx := _hover_tile.x
	var cy := _hover_tile.y
	if cx < 0 or cy < 0 or cx >= sim.cols or cy >= sim.rows:
		return
	if _current_tool == "inspect":
		return

	var pulse := 0.78 + 0.22 * sin(now * 5.0)

	if _current_tool == "mountain" and _mountain_mode != "mountain":
		# 矿点预览：只在山地上显示可放置的矿点颜色；非山地格标红。
		var mtiles: Array[Vector2i] = sim.get_brush_tiles(cx, cy, _brush_size)
		var mx0: int = sim.cols
		var my0: int = sim.rows
		var mx1 := -1
		var my1 := -1
		for tile in mtiles:
			var mi: Dictionary = sim.get_tile_info(tile.x, tile.y)
			var is_mtn: bool = mi["terrain"] == "mountain"
			var px := float(tile.x * Sim.TILE)
			var py := float(tile.y * Sim.TILE)
			_draw_ci.draw_rect(Rect2(px, py, 20.0, 20.0), Color(1.0, 0.82, 0.4, 0.20) if is_mtn else Color(1.0, 0.392, 0.353, 0.16))
			if is_mtn:
				_draw_ore_dots(px, py, "iron" if _mountain_mode == "iron" else "stone", 3, 0.95)
			if tile.x < mx0:
				mx0 = tile.x
			if tile.y < my0:
				my0 = tile.y
			if tile.x > mx1:
				mx1 = tile.x
			if tile.y > my1:
				my1 = tile.y
		if mx1 >= mx0:
			_preview_frame(float(mx0 * Sim.TILE), float(my0 * Sim.TILE),
				float(mx1 - mx0 + 1) * Sim.TILE, float(my1 - my0 + 1) * Sim.TILE,
				Color("#ffd166") if _mountain_mode == "stone" else Color("#ffb26b"), pulse)
		return

	if sim.is_terrain_tool(_current_tool):
		var tiles: Array[Vector2i] = sim.get_brush_tiles(cx, cy, _brush_size)
		var x0: int = sim.cols
		var y0: int = sim.rows
		var x1 := -1
		var y1 := -1
		var fill := Color(196.0 / 255.0, 239.0 / 255.0, 141.0 / 255.0, 0.28)
		var stroke := Color("#efffd2")
		if _current_tool == "water":
			fill = Color(125.0 / 255.0, 194.0 / 255.0, 255.0 / 255.0, 0.26)
			stroke = Color("#c7e8ff")
		elif _current_tool == "forest":
			fill = Color(76.0 / 255.0, 180.0 / 255.0, 105.0 / 255.0, 0.28)
			stroke = Color("#a7e6b7")
		elif _current_tool == "mountain":
			fill = Color(0.56, 0.60, 0.68, 0.32)
			stroke = Color("#d3dbea")
		for tile in tiles:
			_draw_ci.draw_rect(Rect2(float(tile.x * Sim.TILE), float(tile.y * Sim.TILE), 20.0, 20.0), fill)
			if tile.x < x0:
				x0 = tile.x
			if tile.y < y0:
				y0 = tile.y
			if tile.x > x1:
				x1 = tile.x
			if tile.y > y1:
				y1 = tile.y
		if x1 >= x0:
			_preview_frame(float(x0 * Sim.TILE), float(y0 * Sim.TILE),
				float(x1 - x0 + 1) * Sim.TILE, float(y1 - y0 + 1) * Sim.TILE, stroke, pulse)
		return

	if _current_tool == "house":
		var kb := _blueprint_kind
		var hx := cx - 1
		var hy := cy - 1
		var check: Dictionary = sim.can_place_house(hx, hy, kb)
		var ok := bool(check.get("ok", false))
		var color := Color("#ffd166") if ok else Color("#ff8a7e")
		var fill := Color(1.0, 0.82, 0.4, 0.18) if ok else Color(1.0, 0.392, 0.353, 0.14)
		var rx := maxf(0.0, float(hx * Sim.TILE))
		var ry := maxf(0.0, float(hy * Sim.TILE))
		var wpx: Vector2 = _world_px_size()
		var rx2 := minf(wpx.x, float((hx + 3) * Sim.TILE))
		var ry2 := minf(wpx.y, float((hy + 3) * Sim.TILE))
		if rx2 > rx and ry2 > ry:
			_draw_ci.draw_rect(Rect2(rx, ry, rx2 - rx, ry2 - ry), fill)
			if absf((rx2 - rx) - 60.0) < 0.01 and absf((ry2 - ry) - 60.0) < 0.01:
				# 预览也是一张蓝图：用第 0 帧做半透明幽灵，合法=金色调，非法=红色调。
				if ok:
					_draw_site_kind_frame(kb, 0, rx, ry, Color(1.0, 0.86, 0.55, 0.92), 0.92)
				else:
					_draw_site_kind_frame(kb, 0, rx, ry, Color(1.0, 0.45, 0.40, 0.86), 0.86)
			_preview_frame(rx, ry, rx2 - rx, ry2 - ry, color, pulse)
		var wx := hx + 1
		var wy := hy + 3
		if sim._in_bounds(wx, wy):
			_preview_frame(float(wx * Sim.TILE) + 3.0, float(wy * Sim.TILE) + 3.0, 14.0, 14.0, color, pulse * 0.7)
		if not ok:
			_preview_x(float(cx * Sim.TILE) + 10.0, float(cy * Sim.TILE) + 10.0, 11.0, Color("#ffd0c9"))
		return

	if _current_tool == "food":
		var info: Dictionary = sim.get_tile_info(cx, cy)
		var bad: bool = info["terrain"] == "water" or info["terrain"] == "mountain" or int(info["house_id"]) != 0 or int(info["structure_id"]) != 0 or int(info["site_id"]) != 0
		var color2 := Color("#ff8a7e") if bad else Color("#ffd166")
		_draw_ci.draw_rect(Rect2(float(cx * Sim.TILE), float(cy * Sim.TILE), 20.0, 20.0),
			Color(1.0, 0.392, 0.353, 0.14) if bad else Color(1.0, 0.694, 0.231, 0.2))
		_preview_frame(float(cx * Sim.TILE) + 3.0, float(cy * Sim.TILE) + 3.0, 14.0, 14.0, color2, pulse)
		if bad:
			_preview_x(float(cx * Sim.TILE) + 10.0, float(cy * Sim.TILE) + 10.0, 9.0, Color("#ffd0c9"))
		return

	if _current_tool == "person":
		var info2: Dictionary = sim.get_tile_info(cx, cy)
		var bad2: bool = info2["terrain"] == "water" or int(info2["house_id"]) != 0 or int(info2["structure_id"]) != 0 or int(info2["site_id"]) != 0
		var color3 := Color("#ff8a7e") if bad2 else Color("#ffd166")
		_draw_ci.draw_rect(Rect2(float(cx * Sim.TILE), float(cy * Sim.TILE), 20.0, 20.0),
			Color(1.0, 0.392, 0.353, 0.14) if bad2 else Color(1.0, 0.82, 0.4, 0.16))
		_preview_frame(float(cx * Sim.TILE) + 3.0, float(cy * Sim.TILE) + 3.0, 14.0, 14.0, color3, pulse)
		if bad2:
			_preview_x(float(cx * Sim.TILE) + 10.0, float(cy * Sim.TILE) + 10.0, 9.0, Color("#ffd0c9"))
		else:
			var gx := float(cx * Sim.TILE) + 7.0
			var gy := float(cy * Sim.TILE) + 1.0
			_draw_ci.draw_rect(Rect2(gx, gy, 7.0, 13.0), Color(P_RED_DARK, 0.8))
			_draw_ci.draw_rect(Rect2(gx + 1.0, gy + 1.0, 5.0, 5.0), Color(P_RED, 0.8))
			_draw_ci.draw_rect(Rect2(gx + 1.0, gy + 7.0, 5.0, 5.0), Color(P_RED, 0.8))

# ------------------------------------------------------------
# 开发辅助：自动生成 README 预览图（--capture）
# ------------------------------------------------------------

func _advance_sim_for_capture(seconds: float) -> void:
	var steps := int(round(seconds / Sim.SIM_STEP))
	for i in range(steps):
		sim.simulate(Sim.SIM_STEP)


func _reset_capture_state() -> void:
	_current_tool = "inspect"
	_brush_size = 1
	_paused = true
	_speed = 1
	_last_speed = 1
	_sim_accumulator = 0.0
	_selected_type = ""
	_selected_id = -1
	_hover_canvas = false
	_painting = false
	_drag_tool = ""
	_reset_armed_until = 0
	_blueprint_kind = "house"
	_mountain_mode = "mountain"
	_tech_open = false
	_tech_hover = ""
	_toast_text = ""
	_toast_end_ms = 0


func _capture_prepare_day() -> void:
	sim.reset()
	_reset_capture_state()
	_advance_sim_for_capture(22.5)
	var guard := 0
	while (sim.houses.size() < 3 or not sim.sites.is_empty()) and guard < 40:
		_advance_sim_for_capture(0.5)
		guard += 1

	var pick = null
	for p in sim.persons:
		if p.alive and not p.inside and p.state == "wander" and p.home_id != -1:
			pick = p
			break
	if pick == null:
		for p in sim.persons:
			if p.alive and not p.inside and p.state == "wander":
				pick = p
				break
	if pick == null:
		for p in sim.persons:
			if p.alive and not p.inside:
				pick = p
				break
	_select_person(pick)
	sim.pending_toasts.clear()
	_toast_text = ""
	_toast_end_ms = 0
	queue_redraw()


func _capture_prepare_night() -> void:
	sim.reset()
	_reset_capture_state()
	var guard := 0
	while guard < 140:
		_advance_sim_for_capture(1.0)
		guard += 1
		if not sim.is_night() or sim.houses.size() < 3 or sim.persons.is_empty():
			continue
		var all_inside := true
		for p in sim.persons:
			if not p.inside:
				all_inside = false
				break
		if all_inside:
			break
	if not sim.houses.is_empty():
		var home = null
		for h in sim.houses:
			if h.id == 1:
				home = h
				break
		if home == null:
			home = sim.houses[0]
		_select_house(home)
	sim.pending_toasts.clear()
	_toast_text = ""
	_toast_end_ms = 0
	queue_redraw()


func _capture_find_spot(cx: int, cy: int) -> Vector2i:
	for r in range(0, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var tx := cx + dx
				var ty := cy + dy
				if bool(sim.can_place_house(tx - 1, ty - 1).get("ok", false)):
					return Vector2i(tx, ty)
	return Vector2i(-1, -1)


## 第三张预览：同一画面里展示“待认领蓝图 / 收集木材 / 施工中”三种状态。
func _capture_prepare_build() -> void:
	for attempt in range(8):
		sim.reset()
		_reset_capture_state()
		sim.rng.seed = 8100 + attempt * 37
		var guard := 0
		while (sim.houses.size() < 3 or not sim.sites.is_empty()) and guard < 120:
			_advance_sim_for_capture(0.5)
			guard += 1
		if sim.houses.size() < 3:
			continue
		var placed := 0
		var candidates := [
			Vector2i(18, 8), Vector2i(20, 19), Vector2i(34, 19), Vector2i(35, 9),
			Vector2i(15, 15), Vector2i(37, 15), Vector2i(24, 5), Vector2i(14, 22)
		]
		for c in candidates:
			if placed >= 4:
				break
			var spot := _capture_find_spot(c.x, c.y)
			if spot.x < 0:
				continue
			var r: Dictionary = sim.place_blueprint_at_tile(spot.x, spot.y)
			if bool(r.get("ok", false)):
				placed += 1
		if placed < 4:
			continue

		var found := false
		for step in range(200):
			_advance_sim_for_capture(0.25)
			var unowned := 0
			var gathering := 0
			var building := 0
			var max_prog := 0.0
			var saw_wood_action := false
			for p in sim.persons:
				if p.alive and not p.inside and p.state in ["seekWood", "chopWood", "seekReserveWood", "chopReserveWood"]:
					saw_wood_action = true
			for s in sim.sites:
				if s.owner_id == -1:
					unowned += 1
				elif s.wood_paid:
					building += 1
					max_prog = maxf(max_prog, s.progress)
				else:
					gathering += 1
			if unowned >= 1 and gathering >= 1 and building >= 1 and max_prog >= 0.22 and saw_wood_action:
				found = true
				break
			if unowned == 0 and building >= 1:
				break
		if not found:
			continue

		# 优先选中一位正在砍木材的居民，让观察台展示持有物资与工作目标。
		var pick = null
		for p in sim.persons:
			if p.alive and not p.inside and p.state in ["chopWood", "chopReserveWood"]:
				pick = p
				break
		if pick == null:
			for p in sim.persons:
				if p.alive and not p.inside and p.state in ["seekWood", "seekReserveWood"]:
					pick = p
					break
		if pick == null:
			for s in sim.sites:
				if s.owner_id != -1 and not s.wood_paid:
					pick = sim.person_by_id.get(s.owner_id)
					break
		if pick == null:
			for p in sim.persons:
				if p.alive and not p.inside:
					pick = p
					break
		_current_tool = "inspect"
		if pick != null:
			_select_person(pick)
		sim.pending_toasts.clear()
		_toast_text = ""
		_toast_end_ms = 0
		queue_redraw()
		return


func _save_viewport_png(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		push_error("capture: viewport image is null")
		return
	var err := img.save_png(path)
	if err != OK:
		push_error("capture: failed to save %s (error %d)" % [path, err])
	else:
		print("CAPTURED ", path, " ", img.get_width(), "x", img.get_height())


func _run_capture_mode() -> void:
	var out_dir := "res://"
	for a in _args:
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(1440, 900))
		DisplayServer.window_set_position(Vector2i(80, 40))
	var base_dir := ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(base_dir)

	await get_tree().process_frame
	await get_tree().process_frame

	_capture_prepare_day()
	await get_tree().process_frame
	await get_tree().process_frame
	await _save_viewport_png(base_dir.path_join("preview-day.png"))

	_capture_prepare_night()
	await get_tree().process_frame
	await get_tree().process_frame
	await _save_viewport_png(base_dir.path_join("preview-night.png"))

	_capture_prepare_build()
	await get_tree().process_frame
	await get_tree().process_frame
	await _save_viewport_png(base_dir.path_join("preview-build.png"))

	get_tree().quit()
