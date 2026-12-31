extends RefCounted
## P1-Observer H3 观察台/因果链/区域面板 + A7 调试工具（只读 sim，状态不入档）。
##
## H3（右侧抽屉，大世界内切换）：个体 / 区域 / 人口 / 因果 四个子页，全部读取
## sim 的冻结只读门面（population_* / ecology_*），不写 sim/save、不调用动作门面。
## A7（F9 弹窗）：时间控制（暂停/加速/单步）、调度系统状态、曲线采样、事件、状态导出。
## 所有缓存/曲线缓冲/页签状态都只存在本模块（UI 状态）。导出仅写 user://observer_debug JSON 快照。

const Content = preload("res://scripts/sim/content_registry.gd")

# ---------------- 颜色（与 main 视觉语言一致） ----------------
const C_TEXT := Color("#f2ead7")
const C_TEXT_SOFT := Color("#c6d4e5")
const C_MUTED := Color("#93a9c4")
const C_DIM := Color("#607b9b")
const C_GOLD := Color("#ffd166")
const C_GOLD_PALE := Color("#ffe4a5")
const C_GREEN := Color("#8bd863")
const C_RED := Color("#ff6b6b")
const C_ORANGE := Color("#ffb454")
const C_SKY := Color("#7cc0ff")
const C_PURPLE := Color("#c2a5ff")
const C_PANEL := Color("#0f1d31")
const C_PANEL_DEEP := Color("#0a1628")
const C_LINE := Color("#243a56")
const C_LINE_SOFT := Color("#1c3049")
const C_BAR_BG := Color("#16263c")

# ---------------- H3 布局 ----------------
const H3_RECT := Rect2(1044.0, 146.0, 350.0, 635.0)
const H3_CX := 1059.0
const H3_RIGHT := 1380.0
const H3_TAB_Y := 186.0
const H3_TAB_W := 76.0
const H3_TAB_H := 24.0
const H3_TAB_GAP := 5.0
const H3_TABS := [
	{"id": "person", "label": "个体"},
	{"id": "region", "label": "区域"},
	{"id": "overview", "label": "人口"},
	{"id": "causes", "label": "因果"},
]
const H3_CLOSE := Rect2(1364.0, 153.0, 22.0, 22.0)
const H3_CONTENT_X := 1059.0
const H3_CONTENT_W := 321.0
const H3_BOTTOM := 768.0

# ---------------- A7 布局 ----------------
const A7_RECT := Rect2(230.0, 92.0, 980.0, 716.0)
const A7_CLOSE := Rect2(1172.0, 100.0, 26.0, 26.0)
const A7_PAUSE := Rect2(254.0, 170.0, 74.0, 26.0)
const A7_SPEEDS := [
	{"n": 1, "rect": Rect2(334.0, 170.0, 44.0, 26.0)},
	{"n": 2, "rect": Rect2(384.0, 170.0, 44.0, 26.0)},
	{"n": 4, "rect": Rect2(434.0, 170.0, 44.0, 26.0)},
	{"n": 8, "rect": Rect2(484.0, 170.0, 44.0, 26.0)},
]
const A7_STEPS := [
	{"key": "a7_step_s", "label": "单步 1/30s", "steps": 1, "rect": Rect2(254.0, 202.0, 92.0, 26.0)},
	{"key": "a7_step_1", "label": "单步 1s", "steps": 30, "rect": Rect2(352.0, 202.0, 80.0, 26.0)},
	{"key": "a7_step_10", "label": "单步 10s", "steps": 300, "rect": Rect2(438.0, 202.0, 88.0, 26.0)},
]
const A7_EXPORT := Rect2(254.0, 470.0, 150.0, 30.0)
const A7_CHART_RECTS := [
	{"key": "pop", "label": "人口", "rect": Rect2(716.0, 172.0, 224.0, 120.0), "color": Color("#ffd166")},
	{"key": "hunger", "label": "平均饥饿", "rect": Rect2(952.0, 172.0, 224.0, 120.0), "color": Color("#ff9b5e")},
	{"key": "berries", "label": "浆果总量", "rect": Rect2(716.0, 300.0, 224.0, 120.0), "color": Color("#8bd863")},
	{"key": "food", "label": "生态食物", "rect": Rect2(952.0, 300.0, 224.0, 120.0), "color": Color("#7cc0ff")},
]

const PHASE_NAMES := {
	"": "待命", "commute": "通勤", "work": "工作", "cut": "砍伐", "forage": "采集",
	"haul": "搬运", "warm": "取暖", "blocked": "停工", "meal": "进食",
}
const STAGE_NAMES := {"child": "幼年", "adult": "成年", "elder": "老年"}
const SKILL_NAMES := {
	"gathering": "采集", "building": "建造", "mining": "采矿", "farming": "农耕",
	"crafting": "工艺", "research": "研究", "trade": "交易", "combat": "战斗",
}
const RES_NAMES := [["berries", "浆果"], ["wood", "木材"], ["stone", "石料"], ["iron", "铁矿"], ["animal_food", "动物食物"]]

var data: Dictionary = {}
var last_export: Dictionary = {}
var _chart: Dictionary = {"pop": [], "hunger": [], "berries": [], "food": []}
var _h3_key: String = ""
var _h3_ms: int = 0
var _a7_ms: int = 0


# ------------------------------------------------------------
# 布局 / 按钮矩形
# ------------------------------------------------------------

func button_rects() -> Dictionary:
	var out: Dictionary = {}
	out["h3_close"] = H3_CLOSE
	for i in range(H3_TABS.size()):
		out["h3tab_" + String(H3_TABS[i]["id"])] = Rect2(H3_CX + float(i) * (H3_TAB_W + H3_TAB_GAP), H3_TAB_Y, H3_TAB_W, H3_TAB_H)
	out["a7_close"] = A7_CLOSE
	out["a7_pause"] = A7_PAUSE
	for s in A7_SPEEDS:
		out["a7_speed_%d" % int(s["n"])] = s["rect"]
	for st in A7_STEPS:
		out[String(st["key"])] = st["rect"]
	out["a7_export"] = A7_EXPORT
	return out


func reset() -> void:
	data = {}
	_h3_key = ""
	_h3_ms = 0
	_a7_ms = 0
	_chart = {"pop": [], "hunger": [], "berries": [], "food": []}


func invalidate_h3() -> void:
	_h3_key = ""
	_h3_ms = 0


func reset_charts() -> void:
	_chart = {"pop": [], "hunger": [], "berries": [], "food": []}
	_a7_ms = 0


# ------------------------------------------------------------
# 周期刷新（由 main._process 调用；只读）
# ------------------------------------------------------------

func tick(ui) -> void:
	var sim = ui.sim
	if sim == null:
		return
	var now: int = Time.get_ticks_msec()
	if ui._h3_open and sim.is_big_world():
		var key: String = "%s|%s|%d|%d" % [String(ui._h3_tab), String(ui._selected_type), int(ui._selected_id), _region_idx(ui)]
		if key != _h3_key or now - _h3_ms >= 500:
			_h3_key = key
			_h3_ms = now
			_refresh_h3(ui, sim)
	if ui._a7_open and now - _a7_ms >= 500:
		_a7_ms = now
		_sample_a7(sim)


func _region_idx(ui) -> int:
	var sim = ui.sim
	if ui._observer.selected_region >= 0 and ui._observer.selected_region < sim.regions.size():
		return int(ui._observer.selected_region)
	var r: Rect2 = ui._observer.visible_world_rect(sim)
	var c: Vector2 = r.get_center()
	var ri: int = sim.region_at_point(c.x, c.y)
	return ri if ri >= 0 else 0


func _refresh_h3(ui, sim) -> void:
	var tab: String = String(ui._h3_tab)
	data = {"tab": tab, "pop": sim.is_population_enabled(), "eco": sim.is_ecology_enabled()}
	match tab:
		"person":
			var prof: Dictionary = {}
			if String(ui._selected_type) == "person":
				prof = sim.population_person(int(ui._selected_id))
			data["profile"] = prof
			data["selected_type"] = String(ui._selected_type)
		"region":
			var ri: int = _region_idx(ui)
			data["region_idx"] = ri
			data["region_meta"] = sim.regions[ri] if ri >= 0 and ri < sim.regions.size() else {}
			data["eco_region"] = sim.ecology_region_state(ri) if sim.is_ecology_enabled() else {}
			data["season"] = sim.ecology_season_info()
			data["ledger"] = sim.ecology_ledger_check() if sim.is_ecology_enabled() else {"ok": true, "residuals": {}}
			data["accounts"] = sim.ecology_accounts() if sim.is_ecology_enabled() else {}
			data["stocks"] = sim.ecology_stock_summary() if sim.is_ecology_enabled() else {}
			var counts := {}
			for p in sim.persons:
				if not p.alive:
					continue
				if sim.person_region(p) == ri:
					counts[int(p.settlement_id)] = int(counts.get(int(p.settlement_id), 0)) + 1
			data["settle_counts"] = counts
		"overview":
			data["overview"] = sim.population_overview()
			data["races"] = sim.population_race_summary(-1)
		_:
			data["eco_causes"] = sim.ecology_causes(16) if sim.is_ecology_enabled() else []
			data["pop_causes"] = sim.population_causes(16) if sim.is_population_enabled() else []
			var ri2: int = _region_idx(ui)
			data["region_idx"] = ri2
			data["eco_region"] = sim.ecology_region_state(ri2) if sim.is_ecology_enabled() else {}
			data["season"] = sim.ecology_season_info()
			data["food"] = sim.population_food_security(int(sim.default_settlement_id)) if sim.is_population_enabled() else {}
			data["employment"] = sim.population_employment(-1) if sim.is_population_enabled() else {}


func _sample_a7(sim) -> void:
	var alive := 0
	var sum_health := 0.0
	var sum_hunger := 0.0
	for p in sim.persons:
		if not p.alive:
			continue
		alive += 1
		sum_health += float(p.health)
		sum_hunger += float(p.hunger)
	var food := 0.0
	if sim.is_ecology_enabled():
		var ss: Dictionary = sim.ecology_stock_summary()
		var st: Dictionary = ss.get("settlements", {})
		for sid in st.keys():
			food += float((st[sid] as Dictionary).get("food", 0.0))
	_append_chart("pop", float(alive))
	_append_chart("hunger", sum_hunger / float(maxi(1, alive)))
	_append_chart("berries", float(sim.total_berries))
	_append_chart("food", food)


func _append_chart(key: String, v: float) -> void:
	var arr: Array = _chart[key]
	arr.append(v)
	while arr.size() > 120:
		arr.pop_front()
	_chart[key] = arr


# ------------------------------------------------------------
# 绘图基础
# ------------------------------------------------------------

func _f(ui, kind: String = "ui") -> Font:
	match kind:
		"bold":
			return ui.font_bold
		"mono":
			return ui.font_mono
		"monobold":
			return ui.font_mono_bold
	return ui.font_ui


func _txt(ci: CanvasItem, ui, text: String, x: float, y: float, size: int = 10, color: Color = C_TEXT_SOFT, kind: String = "ui", align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	ci.draw_string(_f(ui, kind), Vector2(x, y), text, align, width, size, color)


func _tw(ui, text: String, size: int, kind: String = "ui") -> float:
	return float(ui._tw(text, _f(ui, kind), size))


func _fit(ui, text: String, size: int, max_w: float, kind: String = "ui") -> String:
	var f: Font = _f(ui, kind)
	if float(ui._tw(text, f, size)) <= max_w:
		return text
	var t: String = text
	while t.length() > 1 and float(ui._tw(t + "…", f, size)) > max_w:
		t = t.substr(0, t.length() - 1)
	return t + "…"


func _wrap(ui, text: String, size: int, max_w: float, kind: String = "ui") -> Array:
	var f: Font = _f(ui, kind)
	return ui._wrap_text(text, f, size, max_w)


func _panel_box(ci: CanvasItem, ui, rect: Rect2, bg: Color = C_PANEL, border: Color = C_LINE, radius: int = 8) -> void:
	ci.draw_style_box(ui._style(bg, border, radius, 1), rect)


func _bar(ci: CanvasItem, ui, x: float, y: float, w: float, label: String, value: float, maxv: float, color: Color, value_text: String = "") -> void:
	_txt(ci, ui, label, x, y, 9, C_MUTED)
	var bx: float = x + 36.0
	var bw: float = w - 36.0 - 56.0
	ci.draw_rect(Rect2(bx, y - 8.0, bw, 7.0), C_BAR_BG)
	var frac: float = clampf(value / maxf(0.0001, maxv), 0.0, 1.0)
	if frac > 0.0:
		ci.draw_rect(Rect2(bx, y - 8.0, bw * frac, 7.0), color)
	if value_text == "":
		value_text = "%.0f" % value
	_txt(ci, ui, value_text, bx + bw + 6.0, y, 9, C_TEXT, "mono")


func _section(ci: CanvasItem, ui, text: String, y: float) -> void:
	ci.draw_rect(Rect2(H3_CONTENT_X, y - 8.0, 3.0, 9.0), C_GOLD)
	_txt(ci, ui, text, H3_CONTENT_X + 8.0, y, 11, C_GOLD, "bold")


func _dash(ci: CanvasItem, ui, x0: float, x1: float, y: float, color: Color = C_LINE_SOFT) -> void:
	ci.draw_dashed_line(Vector2(x0, y), Vector2(x1, y), color, 1.0, 3.0, true)


func _race_color(sim, rid: String) -> Color:
	if sim.has_race(rid):
		return Color(String(sim.race_color(rid)))
	return Color("#7a8899")


# ------------------------------------------------------------
# H3 主绘制
# ------------------------------------------------------------

func draw_h3(ci: CanvasItem, ui) -> void:
	var sim = ui.sim
	_panel_box(ci, ui, H3_RECT, C_PANEL, C_LINE, 8)
	# 标题
	ci.draw_rect(Rect2(H3_CX, 160.0, 4.0, 12.0), C_GOLD)
	_txt(ci, ui, "观察台", H3_CX + 10.0, 172.0, 14, C_TEXT, "bold")
	_txt(ci, ui, "OBSERVER · H3", H3_RIGHT - 36.0 - _tw(ui, "OBSERVER · H3", 9, "mono"), 172.0, 9, Color("#5c7798"), "mono")
	var close_hover: bool = ui._hover_button == "h3_close"
	ci.draw_style_box(ui._style(Color("#2a2030") if close_hover else Color("#101d31"), Color("#b07a6a") if close_hover else Color("#344b68"), 4, 1), H3_CLOSE)
	_txt(ci, ui, "×", H3_CLOSE.position.x, H3_CLOSE.position.y + 16.0, 15, Color("#f0d9d0") if close_hover else Color("#a9bbd3"), "bold", HORIZONTAL_ALIGNMENT_CENTER, H3_CLOSE.size.x)
	# 页签
	for i in range(H3_TABS.size()):
		var id := String(H3_TABS[i]["id"])
		var key := "h3tab_" + id
		var rect := Rect2(H3_CX + float(i) * (H3_TAB_W + H3_TAB_GAP), H3_TAB_Y, H3_TAB_W, H3_TAB_H)
		var active: bool = String(ui._h3_tab) == id
		var hovered: bool = ui._hover_button == key
		var bg: Color = Color("#342c1c") if active else (Color("#172840") if hovered else Color("#0c1a2c"))
		var border: Color = Color("#c99a3e") if active else (Color("#4d6c94") if hovered else Color("#2b405d"))
		ci.draw_style_box(ui._style(bg, border, 4, 1), rect)
		if active:
			ci.draw_rect(Rect2(rect.position.x + 4.0, rect.position.y + rect.size.y - 3.0, rect.size.x - 8.0, 2.0), C_GOLD)
		_txt(ci, ui, String(H3_TABS[i]["label"]), rect.position.x, rect.position.y + 16.5, 11, C_GOLD_PALE if active else (C_TEXT if hovered else Color("#a9bbd3")), "bold" if active else "ui", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)
	_dash(ci, ui, H3_CX, H3_RIGHT, 217.0)
	# 内容
	match String(ui._h3_tab):
		"person":
			_draw_person_tab(ci, ui, sim)
		"region":
			_draw_region_tab(ci, ui, sim)
		"overview":
			_draw_overview_tab(ci, ui, sim)
		_:
			_draw_causes_tab(ci, ui, sim)
	# 底部只读说明
	_txt(ci, ui, "只读门面 · 不写 sim / 不写入存档", H3_CX, 776.0, 9, Color("#4f6b8c"), "mono")


# ---------------- 个体 ----------------

func _name_of(sim, pid: int) -> String:
	if pid < 0:
		return "—"
	var p = sim.person_by_id.get(pid)
	if p != null and p.alive:
		return String(p.name)
	return "#%d" % pid


func _draw_person_tab(ci: CanvasItem, ui, sim) -> void:
	var prof: Dictionary = data.get("profile", {})
	var x: float = H3_CONTENT_X
	var y: float = 238.0
	if prof.is_empty():
		_txt(ci, ui, "未选中居民", x, y + 4.0, 13, C_TEXT, "bold")
		if bool(data.get("pop", false)):
			_txt(ci, ui, "在地图上点击一位居民（查看工具），查看：", x, y + 26.0, 10, C_MUTED)
		else:
			_txt(ci, ui, "个体系统未启用（需启用 Eco+Pop 的大世界）。", x, y + 26.0, 10, C_MUTED)
		var tips := ["种族 / 性别 / 年龄 / 阶段", "生命、饥饿、精力、体温、庇护", "岗位/工作阶段/目标/效率/停工原因", "配偶、父母、子女、户、房", "生命史（最近 20 条事件）"]
		for i in range(tips.size()):
			_txt(ci, ui, "· " + tips[i], x, y + 50.0 + float(i) * 18.0, 10, C_TEXT_SOFT)
		if String(data.get("selected_type", "")) == "house":
			_txt(ci, ui, "当前选中的是房屋：房屋的户主可点击查看。", x, y + 50.0 + float(tips.size()) * 18.0 + 6.0, 9, C_DIM)
		return
	var rid := String(prof.get("race_id", ""))
	var rcol: Color = _race_color(sim, rid)
	# 头像
	if ui._j1_race_tex.has(rid) and ui._j1_race_tex[rid] != null:
		ci.draw_style_box(ui._style(Color("#091422"), Color("#223650"), 4, 1), Rect2(x, y - 16.0, 34.0, 40.0))
		ci.draw_texture_rect(ui._j1_race_tex[rid], Rect2(x + 7.0, y - 10.0, 20.0, 28.0), false)
	else:
		ci.draw_rect(Rect2(x + 4.0, y - 14.0, 22.0, 34.0), Color(rcol, 0.85))
	# 名字
	_txt(ci, ui, String(prof.get("name", "")), x + 42.0, y - 2.0, 14, C_TEXT, "bold")
	var chip: String = String(prof.get("race_name", rid))
	var cw: float = _tw(ui, chip, 9) + 12.0
	ci.draw_style_box(ui._style(Color(rcol, 0.2), Color(rcol, 0.85), 2, 1), Rect2(x + 42.0, y + 4.0, cw, 17.0))
	_txt(ci, ui, chip, x + 48.0, y + 16.0, 9, Color("#f2f5fb"))
	_txt(ci, ui, "#%d" % int(prof.get("id", 0)), x + 46.0 + cw, y + 16.0, 9, C_DIM, "mono")
	if not bool(prof.get("alive", true)):
		_txt(ci, ui, "已故 · D%d · %s" % [int(prof.get("death_day", 0)), String(prof.get("death_cause", ""))], H3_RIGHT - 130.0, y + 16.0, 9, C_RED)
	y += 48.0
	# 性别 / 年龄 / 阶段
	var sex_txt := "女" if String(prof.get("sex", "")) == "female" else "男"
	var stage_txt := String(STAGE_NAMES.get(String(prof.get("life_stage", "")), prof.get("life_stage", "")))
	_txt(ci, ui, "%s · %.1f 日龄 · %s" % [sex_txt, float(prof.get("age_days", 0.0)), stage_txt], x, y, 10, C_TEXT_SOFT)
	_txt(ci, ui, "#%d" % int(prof.get("id", 0)), H3_RIGHT - _tw(ui, "#%d" % int(prof.get("id", 0)), 9, "mono"), y, 9, C_DIM, "mono")
	y += 16.0
	# 职业 / 聚落
	var s = sim.settlements.get(int(prof.get("settlement_id", -1)), null)
	var sname: String = String(s.name) if s != null else "聚落 #%d" % int(prof.get("settlement_id", -1))
	var job_name: String = String(prof.get("job_name", "待业"))
	_txt(ci, ui, "%s · %s" % [job_name, sname], x, y, 10, C_TEXT_SOFT)
	y += 20.0
	# 需求
	_bar(ci, ui, x, y, H3_CONTENT_W, "生命", float(prof.get("health", 0.0)), 100.0, C_RED if float(prof.get("health", 0.0)) < 35.0 else C_GREEN, "%.0f" % float(prof.get("health", 0.0)))
	y += 17.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "饥饿", float(prof.get("hunger", 0.0)), 100.0, C_ORANGE if float(prof.get("hunger", 0.0)) >= 75.0 else C_GOLD, "%.0f" % float(prof.get("hunger", 0.0)))
	y += 17.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "精力", float(prof.get("energy", 0.0)), 100.0, C_SKY, "%.0f" % float(prof.get("energy", 0.0)))
	y += 17.0
	var temp_txt := "体温 %.1f℃ · %s" % [float(prof.get("body_temp", 0.0)), "有庇护" if bool(prof.get("sheltered", false)) else "无庇护"]
	if float(prof.get("illness_days", 0.0)) > 0.0:
		temp_txt += " · 病 %.1f 日" % float(prof.get("illness_days", 0.0))
	if float(prof.get("injury_days", 0.0)) > 0.0:
		temp_txt += " · 伤 %.1f 日" % float(prof.get("injury_days", 0.0))
	_txt(ci, ui, temp_txt, x, y + 2.0, 10, C_TEXT_SOFT)
	y += 18.0
	var hc: String = String(prof.get("health_cause", ""))
	if hc != "":
		_txt(ci, ui, "健康原因：" + _fit(ui, hc, 9, H3_CONTENT_W), x, y, 9, C_RED)
		y += 14.0
	# 工作
	y += 4.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	_section(ci, ui, "工作", y)
	y += 16.0
	var w: Dictionary = prof.get("work", {})
	var phase_key := String(w.get("phase", ""))
	var phase_txt := String(PHASE_NAMES.get(phase_key, phase_key))
	var wline := "%s · %s · 效率 %.2f" % [String(w.get("job_name", job_name)), phase_txt, float(w.get("efficiency", 0.0))]
	_txt(ci, ui, _fit(ui, wline, 10, H3_CONTENT_W), x, y, 10, C_TEXT_SOFT)
	y += 15.0
	var wt: Array = w.get("workplace_tile", [])
	if not wt.is_empty():
		_txt(ci, ui, "工作点格 (%d,%d) · 工具加成 +%d%%" % [int(wt[0]), int(wt[1]), int(round(float(w.get("tool_bonus", 0.0)) * 100.0))], x, y, 9, C_MUTED)
		y += 14.0
	var blocked: String = String(w.get("blocked_reason", ""))
	if blocked != "":
		_txt(ci, ui, "停工：" + _fit(ui, blocked, 9, H3_CONTENT_W - 10.0), x, y, 9, C_RED)
		y += 14.0
	# 技能（取前 3）
	var skills: Dictionary = prof.get("skills", {})
	var sarr: Array = []
	for k in skills.keys():
		sarr.append([String(k), float(skills[k])])
	sarr.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	if not sarr.is_empty():
		var parts: Array = []
		for i in range(mini(3, sarr.size())):
			parts.append("%s %.2f" % [String(SKILL_NAMES.get(sarr[i][0], sarr[i][0])), float(sarr[i][1])])
		_txt(ci, ui, "技能 " + " · ".join(parts), x, y, 9, C_MUTED)
		y += 16.0
	# 家庭
	y += 4.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	_section(ci, ui, "家庭", y)
	y += 16.0
	var spouse_name: String = String(prof.get("spouse_name", ""))
	if spouse_name == "":
		spouse_name = "—"
	_txt(ci, ui, "配偶 %s · 户 #%d · 房 #%d" % [spouse_name, int(prof.get("household_id", 0)), int(prof.get("home_id", -1))], x, y, 9, C_TEXT_SOFT)
	y += 14.0
	var parents: Array = prof.get("parent_ids", [])
	var children: Array = prof.get("child_ids", [])
	var guard: int = int(prof.get("guardian_id", -1))
	var plist: Array = []
	for pid in parents:
		plist.append(_name_of(sim, int(pid)))
	var clist: Array = []
	for pid2 in children:
		clist.append(_name_of(sim, int(pid2)))
	_txt(ci, ui, _fit(ui, "父母 %s · 子女 %s" % ["、".join(plist) if not plist.is_empty() else "—", "、".join(clist) if not clist.is_empty() else "—"], 9, H3_CONTENT_W), x, y, 9, C_TEXT_SOFT)
	y += 14.0
	var hh: Dictionary = prof.get("household", {})
	if not hh.is_empty():
		var head_id: int = int(hh.get("head_id", -1))
		var mem: Array = hh.get("member_ids", [])
		_txt(ci, ui, _fit(ui, "户主 %s · 成员 %d 人 · 成立于第 %d 日" % [_name_of(sim, head_id), mem.size(), int(hh.get("founded_day", 0))], 9, H3_CONTENT_W), x, y, 9, C_TEXT_SOFT)
		y += 14.0
	if guard != -1:
		_txt(ci, ui, "同族监护人 " + _name_of(sim, guard), x, y, 9, C_TEXT_SOFT)
		y += 14.0
	# 生命史
	y += 4.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	_section(ci, ui, "生命史（新→旧）", y)
	y += 15.0
	var hist: Array = prof.get("history", [])
	if hist.is_empty():
		_txt(ci, ui, "暂无记录。", x, y, 9, C_DIM)
		return
	for i in range(hist.size() - 1, -1, -1):
		var ev: Dictionary = hist[i]
		var txt: String = "D%d  %s" % [int(ev.get("day", 1)), String(ev.get("text", ""))]
		var lines: Array = _wrap(ui, txt, 9, H3_CONTENT_W)
		for ln in lines:
			if y > H3_BOTTOM:
				return
			_txt(ci, ui, String(ln), x, y, 9, C_TEXT_SOFT)
			y += 14.0
		if y > H3_BOTTOM:
			return


# ---------------- 区域 ----------------

func _draw_region_tab(ci: CanvasItem, ui, sim) -> void:
	var er: Dictionary = data.get("eco_region", {})
	var rm: Dictionary = data.get("region_meta", {})
	var ri: int = int(data.get("region_idx", 0))
	var x: float = H3_CONTENT_X
	var y: float = 240.0
	_txt(ci, ui, "%s  r%d" % [String(rm.get("name", "区域")), ri], x, y, 13, C_TEXT, "bold")
	_txt(ci, ui, String(rm.get("theme", "")), H3_RIGHT - _tw(ui, String(rm.get("theme", "")), 9, "mono"), y, 9, C_DIM, "mono")
	y += 18.0
	var season: Dictionary = data.get("season", {})
	if not season.is_empty():
		_txt(ci, ui, "第 %d 年 · %s · 第 %d/%d 日 · %.1f℃ · 雨 %.2fmm" % [int(season.get("year", 1)), String(season.get("season_name", "")), int(season.get("day_of_year", 1)), int(season.get("days_per_year", 100)), float(er.get("temperature_c", 0.0)), float(er.get("rain_mm", 0.0))], x, y, 9, C_TEXT_SOFT)
		y += 16.0
	if er.is_empty():
		_txt(ci, ui, "生态未启用（需 Eco 大世界）。", x, y + 10.0, 10, C_MUTED)
		return
	_bar(ci, ui, x, y, H3_CONTENT_W, "土壤", float(er.get("soil", 0.0)), 1.0, Color("#c9a66b"), "%.2f" % float(er.get("soil", 0.0)))
	y += 16.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "水分", float(er.get("moisture", 0.0)), 1.0, Color("#5fb8e6"), "%.2f" % float(er.get("moisture", 0.0)))
	y += 16.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "肥力", float(er.get("fertility", 0.0)), 1.0, Color("#8fd16a"), "%.2f" % float(er.get("fertility", 0.0)))
	y += 16.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "退化", float(er.get("degradation", 0.0)), 1.0, C_RED if float(er.get("degradation", 0.0)) >= 0.5 else C_ORANGE, "%.2f" % float(er.get("degradation", 0.0)))
	y += 16.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "植被", float(er.get("vegetation", 0.0)), 1.0, Color("#3fae6a"), "%.2f" % float(er.get("vegetation", 0.0)))
	y += 16.0
	_bar(ci, ui, x, y, H3_CONTENT_W, "水位", float(er.get("water_index", 0.0)), 1.0, C_SKY, "%.2f" % float(er.get("water_index", 0.0)))
	y += 18.0
	_txt(ci, ui, "人口 %d / 承载 %.1f · 压力 %.2f" % [int(er.get("population", 0)), float(er.get("carrying_capacity", 0.0)), float(er.get("pressure", 0.0))], x, y, 10, C_TEXT if float(er.get("pressure", 0.0)) < 0.9 else C_ORANGE)
	y += 15.0
	_txt(ci, ui, _fit(ui, "鱼 %.1f/%.1f · 羊 %.1f（野%.1f/家%.1f）/%.1f" % [float(er.get("fish", 0.0)), float(er.get("fish_capacity", 0.0)), float(er.get("sheep_total", 0.0)), float(er.get("sheep_wild", 0.0)), float(er.get("sheep_domestic", 0.0)), float(er.get("sheep_capacity", 0.0))], 9, H3_CONTENT_W), x, y, 9, C_TEXT_SOFT)
	y += 15.0
	_txt(ci, ui, "累计采集 浆果 %.0f · 木材 %.0f" % [float(er.get("harvest_berries_total", 0.0)), float(er.get("harvest_wood_total", 0.0))], x, y, 9, C_MUTED)
	y += 8.0
	# 资源账本
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 17.0
	_section(ci, ui, "资源账本（全局）", y)
	var led: Dictionary = data.get("ledger", {})
	var led_ok: bool = bool(led.get("ok", true))
	_txt(ci, ui, "守恒 ✓" if led_ok else "不守恒 ✗", H3_RIGHT - 52.0, y, 9, C_GREEN if led_ok else C_RED, "mono")
	y += 15.0
	var accs: Dictionary = data.get("accounts", {}).get("resources", {})
	for item in RES_NAMES:
		var acc: Dictionary = accs.get(String(item[0]), {})
		if acc.is_empty():
			continue
		var ok_mark := "✓" if bool(acc.get("check_ok", false)) else "✗"
		var line := "%s 存量 %8.1f 残差 %+.4f %s" % [String(item[1]), float(acc.get("current_stock", 0.0)), float(acc.get("residual", 0.0)), ok_mark]
		_txt(ci, ui, line, x, y, 9, C_TEXT_SOFT if bool(acc.get("check_ok", false)) else C_RED, "mono")
		y += 14.0
	y += 4.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 17.0
	_section(ci, ui, "本区聚落（按成员归属）", y)
	y += 15.0
	var stocks: Dictionary = data.get("stocks", {}).get("settlements", {})
	var cnts: Dictionary = data.get("settle_counts", {})
	var shown := 0
	for sid in stocks.keys():
		var c: int = int(cnts.get(int(sid), 0))
		if c <= 0:
			continue
		if shown >= 4:
			break
		var st: Dictionary = stocks[sid]
		var line2 := _fit(ui, "%s · %d人 · 食%.0f 木%d 石%d 铁%d" % [String(st.get("name", "聚落")), c, float(st.get("food", 0.0)), int(st.get("wood", 0)), int(st.get("stone", 0)), int(st.get("iron", 0))], 9, H3_CONTENT_W)
		_txt(ci, ui, line2, x, y, 9, C_TEXT_SOFT)
		y += 14.0
		shown += 1
	if shown == 0:
		_txt(ci, ui, "本区没有聚落成员。", x, y, 9, C_DIM)


# ---------------- 人口 ----------------

func _draw_overview_tab(ci: CanvasItem, ui, sim) -> void:
	var x: float = H3_CONTENT_X
	var y: float = 240.0
	if not bool(data.get("pop", false)):
		_txt(ci, ui, "个体系统未启用。", x, y + 6.0, 11, C_MUTED)
		return
	var ov: Dictionary = data.get("overview", {})
	if ov.is_empty():
		_txt(ci, ui, "暂无人口数据。", x, y + 6.0, 11, C_MUTED)
		return
	var stage: Dictionary = ov.get("by_stage", {})
	_txt(ci, ui, "人口 %d / 上限 %d · 户 %d · 无房 %d" % [int(ov.get("population", 0)), int(ov.get("capacity", 0)), int(ov.get("households", 0)), int(ov.get("homeless", 0))], x, y, 11, C_TEXT, "bold")
	y += 17.0
	_txt(ci, ui, "儿童 %d · 成年 %d · 老年 %d" % [int(stage.get("child", 0)), int(stage.get("adult", 0)), int(stage.get("elder", 0))], x, y, 9, C_TEXT_SOFT)
	_txt(ci, ui, "出生 %d · 死亡 %d · 婚姻 %d" % [int(ov.get("births", 0)), int(ov.get("deaths", 0)), int(ov.get("marriages", 0))], x, y, 9, C_MUTED, "ui", HORIZONTAL_ALIGNMENT_RIGHT, H3_CONTENT_W)
	y += 15.0
	_txt(ci, ui, "平均健康 %.1f · 饥饿 %.1f · 体温 %.2f℃" % [float(ov.get("avg_health", 0.0)), float(ov.get("avg_hunger", 0.0)), float(ov.get("avg_body_temp", 0.0))], x, y, 9, C_TEXT_SOFT)
	y += 18.0
	# 种族
	_section(ci, ui, "种族（E2 数据驱动差异）", y)
	y += 15.0
	var races: Dictionary = data.get("races", {})
	for rid in Content.RACE_ORDER:
		var r: Dictionary = races.get(String(rid), {})
		if r.is_empty():
			continue
		var rcol: Color = _race_color(sim, String(rid))
		ci.draw_rect(Rect2(x, y - 7.0, 6.0, 6.0), rcol)
		var line := "%s %d · 健康 %.0f 饥饿 %.0f 工效 %.2f" % [String(r.get("name", rid)), int(r.get("count", 0)), float(r.get("avg_health", 0.0)), float(r.get("avg_hunger", 0.0)), float(r.get("avg_work_speed", 0.0))]
		_txt(ci, ui, _fit(ui, line, 9, H3_CONTENT_W - 10.0), x + 10.0, y, 9, C_TEXT_SOFT)
		y += 14.0
	y += 4.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	# 食物安全
	_section(ci, ui, "食物安全", y)
	y += 15.0
	var by_sid: Dictionary = ov.get("by_settlement", {})
	var sid_keys: Array = by_sid.keys()
	sid_keys.sort()
	var job_agg: Dictionary = {}
	var blocked_total := 0
	var blocked_reason := ""
	for k in sid_keys:
		var bs: Dictionary = by_sid[k]
		var fs: Dictionary = bs.get("food_security", {})
		if not fs.is_empty():
			var okf: bool = bool(fs.get("ok", true))
			_txt(ci, ui, "人均 %.2f / 阈值 %.1f %s" % [float(fs.get("per_capita", 0.0)), float(fs.get("threshold", 1.0)), "✓" if okf else "✗"], x, y, 9, C_GREEN if okf else C_RED, "mono")
			y += 14.0
			var comp: Dictionary = fs.get("components", {})
			var ctxt := "食物 %.0f · 地浆果 %.0f · 浆果库 %.0f · 餐食 %.0f" % [float(comp.get("animal_food", 0.0)), float(comp.get("berries_on_tiles", 0.0)), float(comp.get("berries_stocked", 0.0)), float(comp.get("meals", 0.0))]
			_txt(ci, ui, _fit(ui, ctxt, 8, H3_CONTENT_W), x, y, 8, C_MUTED)
			y += 15.0
		var emp: Dictionary = bs.get("employment", {})
		var jobs: Dictionary = emp.get("jobs", {})
		for jid in jobs.keys():
			var j: Dictionary = jobs[jid]
			if not job_agg.has(jid):
				job_agg[jid] = {"name": String(j.get("name", jid)), "staffed": 0, "target": 0, "open": 0}
			job_agg[jid]["staffed"] = int(job_agg[jid]["staffed"]) + int(j.get("staffed", 0))
			job_agg[jid]["target"] = int(job_agg[jid]["target"]) + int(j.get("target", 0))
			job_agg[jid]["open"] = int(job_agg[jid]["open"]) + int(j.get("open", 0))
		var bl: Array = emp.get("blocked", [])
		blocked_total += bl.size()
		for b in bl:
			if blocked_reason == "":
				blocked_reason = String(b.get("reason", ""))
	y += 2.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	_section(ci, ui, "岗位（在岗/目标 · 空缺）", y)
	y += 14.0
	for jid2 in Content.pop_job_order():
		var ja: Dictionary = job_agg.get(String(jid2), {"name": String(Content.pop_job_def(String(jid2)).get("name", jid2)), "staffed": 0, "target": 0, "open": 0})
		var open_n: int = int(ja.get("open", 0))
		var jline := "%s  %d/%d  缺 %d" % [String(ja.get("name", jid2)), int(ja.get("staffed", 0)), int(ja.get("target", 0)), open_n]
		_txt(ci, ui, jline, x, y, 9, C_ORANGE if open_n > 0 else C_TEXT_SOFT, "mono")
		y += 13.0
	if blocked_total > 0:
		_txt(ci, ui, "停工 %d 人：" % blocked_total + _fit(ui, blocked_reason, 9, H3_CONTENT_W - 56.0), x, y, 9, C_RED)
		y += 14.0
	else:
		_txt(ci, ui, "无停工。", x, y, 9, C_GREEN)
		y += 14.0
	y += 2.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	_section(ci, ui, "聚落", y)
	y += 15.0
	for k2 in sid_keys:
		if y > H3_BOTTOM - 10.0:
			break
		var bs2: Dictionary = by_sid[k2]
		var st: Dictionary = bs2.get("stock", {})
		var items: Dictionary = st.get("items", {})
		var sett = sim.settlements.get(int(k2), null)
		var sname: String = String(sett.name) if sett != null else ("聚落 " + String(k2))
		var line2 := "%s 人口%d/%d 户%d 食%.0f 木%d 浆果%d" % [sname, int(bs2.get("population", 0)), int(bs2.get("capacity", 0)), int(bs2.get("households", 0)), float(st.get("animal_food", 0.0)), int(st.get("raw", {}).get("wood", 0)), int(items.get("berries", 0))]
		_txt(ci, ui, _fit(ui, line2, 9, H3_CONTENT_W), x, y, 9, C_TEXT_SOFT)
		y += 14.0


# ---------------- 因果 ----------------

func _event_color(kind: String) -> Color:
	if kind == "death" or kind == "starvation" or kind == "cold" or kind == "illness" or kind == "injury":
		return Color("#ff8a7e")
	if kind == "birth" or kind == "marriage" or kind == "adulthood" or kind == "guardianship" or kind == "migration":
		return Color("#8fe08f")
	if kind == "job" or kind == "job_assigned":
		return Color("#9fd3ff")
	if kind == "job_blocked" or kind == "work_blocked" or kind == "blocked":
		return C_ORANGE
	if kind.begins_with("work_") or kind == "heating" or kind == "food_consumed":
		return Color("#9fd3ff")
	if kind.begins_with("disturb") or kind == "forest_decline" or kind == "succession" or kind == "building_clearing":
		return C_GOLD_PALE
	return C_TEXT_SOFT


func _merged_events() -> Array:
	var out: Array = []
	for e in data.get("pop_causes", []):
		var day: int = int(e.get("day", 1))
		var t: float = float(e.get("sim_time", 0.0)) - float(day - 1) * 72.0
		out.append({"key": float(day) * 100000.0 + t, "day": day, "text": String(e.get("text", "")), "kind": String(e.get("kind", "")), "src": "P"})
	for e2 in data.get("eco_causes", []):
		var day2: int = int(e2.get("day", 1))
		var t2: float = float(e2.get("tick", 0)) - float(day2 - 1) * 72.0
		out.append({"key": float(day2) * 100000.0 + t2, "day": day2, "text": String(e2.get("text", "")), "kind": String(e2.get("kind", "")), "src": "E"})
	out.sort_custom(func(a, b): return float(a["key"]) > float(b["key"]))
	return _dedupe_blocked(out)


## job_blocked 事件可能大量重复（同一停工原因）：每种原因最多保留 2 条，避免淹没事件流。
func _dedupe_blocked(events: Array) -> Array:
	var out: Array = []
	var seen := {}
	for e in events:
		if String(e.get("kind", "")) == "job_blocked" or String(e.get("kind", "")) == "work_blocked":
			var reason := String(e.get("text", ""))
			var cut := reason.find("：")
			if cut >= 0:
				reason = reason.substr(cut + 1)
			var n: int = int(seen.get(reason, 0))
			if n >= 2:
				continue
			seen[reason] = n + 1
		out.append(e)
	return out


func _cause_notes(ui) -> Array:
	var notes: Array = []
	var food: Dictionary = data.get("food", {})
	if not food.is_empty():
		var comp: Dictionary = food.get("components", {})
		if bool(food.get("ok", true)):
			notes.append("食物充足：人均 %.1f（阈值 %.1f）" % [float(food.get("per_capita", 0.0)), float(food.get("threshold", 1.0))])
		else:
			notes.append("食物不足：人均 %.2f < %.1f ← 动物食物 %.0f · 地浆果 %.0f · 浆果库 %.0f · 餐食 %.0f" % [float(food.get("per_capita", 0.0)), float(food.get("threshold", 1.0)), float(comp.get("animal_food", 0.0)), float(comp.get("berries_on_tiles", 0.0)), float(comp.get("berries_stocked", 0.0)), float(comp.get("meals", 0.0))])
	var er: Dictionary = data.get("eco_region", {})
	if not er.is_empty():
		if float(er.get("degradation", 0.0)) >= 0.4:
			notes.append("区域退化 %.2f ← 采集/放牧/扰动压力累积（植被 %.2f）" % [float(er.get("degradation", 0.0)), float(er.get("vegetation", 0.0))])
		if float(er.get("pressure", 0.0)) >= 0.85:
			notes.append("承载偏高：人口 %d / 承载 %.0f（压力 %.2f）← 食物与空间接近上限" % [int(er.get("population", 0)), float(er.get("carrying_capacity", 0.0)), float(er.get("pressure", 0.0))])
		if float(er.get("water_index", 1.0)) < 0.3:
			notes.append("偏干：水位指数 %.2f ← 降水/径流不足，鱼与植被生长受限" % float(er.get("water_index", 0.0)))
	var season: Dictionary = data.get("season", {})
	if String(season.get("season_id", "")) == "winter":
		notes.append("冬季：生长减缓、取暖耗柴 ↑（聚落木库存见区域/人口页）")
	elif String(season.get("season_id", "")) == "summer":
		notes.append("夏季：温度 %.1f℃，蒸发与退化压力偏高" % float(er.get("temperature_c", 0.0)))
	var emp: Dictionary = data.get("employment", {})
	var js: Dictionary = emp.get("settlements", {})
	var blocked_n := 0
	var reason := ""
	for sid in js.keys():
		for b in (js[sid] as Dictionary).get("blocked", []):
			blocked_n += 1
			if reason == "":
				reason = String(b.get("reason", ""))
	if blocked_n > 0:
		notes.append("生产受阻：%d 人停工 ← 最常见：%s" % [blocked_n, reason])
	if notes.is_empty():
		notes.append("暂无显著异常：食物、承载与退化均在正常范围。")
	return notes


func _draw_causes_tab(ci: CanvasItem, ui, sim) -> void:
	var x: float = H3_CONTENT_X
	var y: float = 240.0
	_section(ci, ui, "因果提示（只读推断）", y)
	y += 15.0
	var notes: Array = _cause_notes(ui)
	for n in notes:
		var lines: Array = _wrap(ui, String(n), 9, H3_CONTENT_W - 12.0)
		ci.draw_rect(Rect2(x, y - 7.0, 4.0, 4.0), C_GOLD)
		for ln in lines:
			_txt(ci, ui, String(ln), x + 10.0, y, 9, C_TEXT_SOFT)
			y += 13.0
		y += 3.0
	y += 2.0
	_dash(ci, ui, H3_CX, H3_RIGHT, y)
	y += 16.0
	_section(ci, ui, "最近事件（Eco + Pop，新→旧）", y)
	y += 13.0
	var events: Array = _merged_events()
	if events.is_empty():
		_txt(ci, ui, "暂无事件。", x, y + 4.0, 9, C_DIM)
		return
	for e in events:
		if y > H3_BOTTOM:
			break
		var ec := _event_color(String(e.get("kind", "")))
		var tstr := "D%d" % int(e.get("day", 1))
		_txt(ci, ui, tstr, x, y, 8, C_DIM, "mono")
		ci.draw_rect(Rect2(x + 26.0, y - 7.0, 4.0, 4.0), ec)
		var tl: Array = _wrap(ui, String(e.get("text", "")), 9, H3_CONTENT_W - 38.0)
		var used := 0
		for ln2 in tl:
			if used >= 2 or y > H3_BOTTOM:
				break
			_txt(ci, ui, String(ln2), x + 36.0, y, 9, ec)
			y += 13.0
			used += 1
		if tl.size() > used:
			_txt(ci, ui, "…", x + 36.0, y - 2.0, 9, C_DIM)
		y += 2.0


# ------------------------------------------------------------
# A7 调试工具
# ------------------------------------------------------------

func draw_a7(ci: CanvasItem, ui) -> void:
	var sim = ui.sim
	if sim == null:
		return
	ci.draw_rect(Rect2(0.0, 0.0, 1440.0, 900.0), Color(3.0 / 255.0, 7.0 / 255.0, 14.0 / 255.0, 0.80))
	_panel_box(ci, ui, A7_RECT, C_PANEL, C_LINE, 10)
	ci.draw_rect(Rect2(A7_RECT.position.x + 24.0, 94.0, 400.0, 2.0), Color(0.62, 0.53, 0.94, 0.22))
	_txt(ci, ui, "调试工具 · A7", 254.0, 126.0, 19, C_TEXT, "bold")
	_txt(ci, ui, "时间 / 单步 / 系统状态 / 曲线 / 事件 / 只读状态导出 · 不写入存档", 424.0, 126.0, 9, Color("#8098b5"))
	var close_hover: bool = ui._hover_button == "a7_close"
	ci.draw_style_box(ui._style(Color("#2a2030") if close_hover else Color("#101d31"), Color("#b07a6a") if close_hover else Color("#344b68"), 5, 1), A7_CLOSE)
	_txt(ci, ui, "×", A7_CLOSE.position.x, A7_CLOSE.position.y + 19.0, 18, Color("#f0d9d0") if close_hover else Color("#a9bbd3"), "bold", HORIZONTAL_ALIGNMENT_CENTER, A7_CLOSE.size.x)
	# --- 时间控制 ---
	_txt(ci, ui, "时间控制", 254.0, 162.0, 11, C_GOLD, "bold")
	_btn(ci, ui, "a7_pause", A7_PAUSE, "继续" if ui._paused else "暂停", ui._paused, C_SKY)
	for s in A7_SPEEDS:
		var n: int = int(s["n"])
		var active: bool = (not ui._paused) and int(ui._speed) == n
		_btn(ci, ui, "a7_speed_%d" % n, s["rect"], "%d×" % n, active, C_GOLD)
	for st in A7_STEPS:
		_btn(ci, ui, String(st["key"]), st["rect"], String(st["label"]), false, C_SKY)
	var state_txt := "%s · %.1f× · t=%.1fs · 第 %d 天 %s" % ["暂停" if ui._paused else "运行中", float(ui._speed), float(sim.sim_time), int(sim.day), String(sim.format_clock())]
	_txt(ci, ui, state_txt, 254.0, 248.0, 9, C_TEXT_SOFT, "mono")
	# --- 系统状态 ---
	var sys: Array = sim.get_systems()
	_txt(ci, ui, "调度系统 (%d) · %s · Eco %s · Pop %s" % [sys.size(), String(sim.world_mode), "✓" if sim.is_ecology_enabled() else "—", "✓" if sim.is_population_enabled() else "—"], 254.0, 282.0, 11, C_GOLD, "bold")
	var rows: int = 6
	for i in range(sys.size()):
		var s2: Dictionary = sys[i]
		var col_i: int = i / rows
		var row_i: int = i % rows
		var sx: float = 254.0 + float(col_i) * 220.0
		var sy: float = 300.0 + float(row_i) * 17.0
		var hz: float = float(s2.get("hz", 0.0))
		var hz_txt := "0" if hz <= 0.0 else ("%.0f" % hz if absf(hz - roundf(hz)) < 0.01 else "%.2f" % hz)
		var tline := "%s %sHz o%d t%d" % [String(s2.get("id", "")), hz_txt, int(s2.get("order", 0)), int(s2.get("ticks", 0))]
		var col: Color = C_SKY if String(s2.get("id", "")).begins_with("ecology") or String(s2.get("id", "")).begins_with("population") else C_TEXT_SOFT
		_txt(ci, ui, _fit(ui, tline, 9, 210.0, "mono"), sx, sy, 9, col, "mono")
	_txt(ci, ui, "seed %d · sim_time %.1f · 时间倍率 %.1f" % [int(sim.get_seed()), float(sim.sim_time), float(sim.get_speed())], 254.0, 418.0, 9, C_MUTED, "mono")
	# --- 导出 ---
	_dash(ci, ui, 254.0, 694.0, 438.0)
	_txt(ci, ui, "状态导出（只读快照 JSON；不写入存档文件、不改 sim）", 254.0, 458.0, 10, C_GOLD, "bold")
	_btn(ci, ui, "a7_export", A7_EXPORT, "导出状态 JSON", false, C_GREEN)
	if not last_export.is_empty():
		_txt(ci, ui, _fit(ui, String(last_export.get("path", "")), 9, 430.0, "mono"), 254.0, 518.0, 9, C_TEXT_SOFT, "mono")
		_txt(ci, ui, "已写入 %d 字节 · 存档版本 v%d（由 to_save_dict 生成）" % [int(last_export.get("bytes", 0)), int(last_export.get("version", 0))], 254.0, 534.0, 9, C_MUTED)
	# --- 曲线 ---
	_txt(ci, ui, "曲线（每 0.5s 采样；UI 内存缓存，不入档）", 716.0, 162.0, 11, C_GOLD, "bold")
	for ch in A7_CHART_RECTS:
		_draw_chart(ci, ui, ch)
	# --- 事件 ---
	_dash(ci, ui, 716.0, 1186.0, 440.0)
	_txt(ci, ui, "最近事件（Eco + Pop）", 716.0, 460.0, 11, C_GOLD, "bold")
	var evs: Array = _merged_events_a7(sim)
	var ey: float = 478.0
	if evs.is_empty():
		_txt(ci, ui, "暂无事件。", 716.0, ey, 9, C_DIM)
	for e in evs:
		if ey > 790.0:
			break
		var col2 := _event_color(String(e.get("kind", "")))
		_txt(ci, ui, "D%d" % int(e.get("day", 1)), 716.0, ey, 8, C_DIM, "mono")
		ci.draw_rect(Rect2(742.0, ey - 7.0, 4.0, 4.0), col2)
		var tl: Array = _wrap(ui, String(e.get("text", "")), 9, 430.0)
		var used := 0
		for ln in tl:
			if used >= 2 or ey > 790.0:
				break
			_txt(ci, ui, String(ln), 752.0, ey, 9, col2)
			ey += 13.0
			used += 1
		ey += 2.0


func _btn(ci: CanvasItem, ui, key: String, rect: Rect2, label: String, active: bool, accent: Color) -> void:
	var hovered: bool = ui._hover_button == key
	var bg: Color = Color("#342c1c") if active else (Color("#172840") if hovered else Color("#0c1a2c"))
	var border: Color = accent.darkened(0.25) if active else (Color("#4d6c94") if hovered else Color("#2b405d"))
	ci.draw_style_box(ui._style(bg, border, 4, 1), rect)
	_txt(ci, ui, label, rect.position.x, rect.position.y + rect.size.y * 0.5 + 4.0, 10, accent if active else (C_TEXT if hovered else Color("#a9bbd3")), "bold" if active else "ui", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)


func _merged_events_a7(sim) -> Array:
	var out: Array = []
	if sim.is_population_enabled():
		for e in sim.population_causes(10):
			var day: int = int(e.get("day", 1))
			out.append({"key": float(day) * 100000.0 + float(e.get("sim_time", 0.0)), "day": day, "text": String(e.get("text", "")), "kind": String(e.get("kind", ""))})
	if sim.is_ecology_enabled():
		for e2 in sim.ecology_causes(10):
			var day2: int = int(e2.get("day", 1))
			out.append({"key": float(day2) * 100000.0 + float(e2.get("tick", 0)), "day": day2, "text": String(e2.get("text", "")), "kind": String(e2.get("kind", ""))})
	out.sort_custom(func(a, b): return float(a["key"]) > float(b["key"]))
	out = _dedupe_blocked(out)
	if out.size() > 14:
		out.resize(14)
	return out


func _draw_chart(ci: CanvasItem, ui, ch: Dictionary) -> void:
	var rect: Rect2 = ch["rect"]
	var key: String = String(ch["key"])
	var color: Color = ch["color"]
	_panel_box(ci, ui, rect, Color("#0a1628"), Color("#1c3049"), 5)
	var vals: Array = _chart.get(key, [])
	var label: String = String(ch["label"])
	_txt(ci, ui, label, rect.position.x + 10.0, rect.position.y + 16.0, 10, C_TEXT_SOFT, "bold")
	if vals.is_empty():
		_txt(ci, ui, "采样中…", rect.position.x + rect.size.x - 56.0, rect.position.y + 16.0, 9, C_DIM, "mono")
		return
	var cur: float = float(vals[vals.size() - 1])
	_txt(ci, ui, "%.1f" % cur, rect.position.x + rect.size.x - 62.0, rect.position.y + 16.0, 11, color, "monobold", HORIZONTAL_ALIGNMENT_RIGHT, 52.0)
	var plot := Rect2(rect.position.x + 10.0, rect.position.y + 24.0, rect.size.x - 20.0, rect.size.y - 34.0)
	ci.draw_rect(plot, Color(6.0 / 255.0, 14.0 / 255.0, 26.0 / 255.0, 0.6))
	for gi in range(1, 3):
		var gy: float = plot.position.y + plot.size.y * float(gi) / 3.0
		ci.draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color(1, 1, 1, 0.05), 1.0)
	if vals.size() < 2:
		return
	var mn: float = float(vals[0])
	var mx: float = float(vals[0])
	for v in vals:
		mn = minf(mn, float(v))
		mx = maxf(mx, float(v))
	var span: float = maxf(0.001, mx - mn)
	var pts := PackedVector2Array()
	var n: int = vals.size()
	for i in range(n):
		var px: float = plot.position.x + plot.size.x * float(i) / float(maxi(1, n - 1))
		var py: float = plot.end.y - (float(vals[i]) - mn) / span * plot.size.y
		pts.append(Vector2(px, py))
	ci.draw_polyline(pts, color, 1.6, true)
	_txt(ci, ui, "min %.1f · max %.1f" % [mn, mx], plot.position.x + 4.0, plot.end.y - 4.0, 8, Color("#5f7c9c"), "mono")


# ------------------------------------------------------------
# 只读状态导出（A7）——写 user:// 调试文件，不写游戏存档
# ------------------------------------------------------------

func export_state(sim) -> Dictionary:
	if sim == null:
		return {"ok": false, "reason": "无 sim"}
	var dir := "user://observer_debug"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var stamp: String = Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-").replace(" ", "_")
	var path := dir.path_join("state-%s-%d.json" % [stamp, Time.get_ticks_msec() % 100000])
	var doc: Dictionary = sim.to_save_dict()
	var text: String = JSON.stringify(doc)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "reason": "无法写入 %s" % path}
	f.store_string(text)
	f.close()
	var abs_path: String = ProjectSettings.globalize_path(path)
	# 文件按 UTF-8 写入：字节数必须用 UTF-8 编码长度，不能用 String.length()（字符数）。
	last_export = {"ok": true, "path": abs_path, "bytes": text.to_utf8_buffer().size(), "version": int(doc.get("version", 0)), "mode": String(doc.get("mode", "legacy"))}
	return last_export
