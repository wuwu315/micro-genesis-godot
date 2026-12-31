# P1-Observer 第二轮工作报告（入口 Eco+Pop / H2 深化 / H3 观察台 / A7 调试 / J1 最小资产）v1.0

> 日期：2026-12-31 ｜ 分支：`p1/observer`（从 `p1/integration` 收尾提交 `80e0b2a` 快进，未 rebase、未丢弃合并历史；含 `77ce3a9` 合并与 `d99a691` I3）
> 代码提交：`aedb40b`（`[H2/H3/A7/J1] enable Eco+Pop big-world entry; deep map modes; H3 observer panels; A7 debug tools; J1 minimal assets`）；修复提交 `7c3b0ff`（`[fix] R2-OBS-1/2/3: J1 JSON LF normalization; A7 export UTF-8 bytes; commit generated .uid`）；文档提交：本文件 + README/docs 索引更新
> 状态：**实现/自测完成；P1-Observer 第二轮必要审核通过（PASS，docs/28）；最终基线 `4100092` 的 R2 综合通过（PASS，[docs/29](29-p1-r2-final-review.md)）；R3 最终验收通过（PASS，[docs/30](30-p1-r3-final-review.md)，代码基线 `4100092`）；`p1` tag 已创建、P2 可启动；P1 已推进 `main` 并更新 GitHub 默认展示（[docs/31](31-p1-release.md)）；P2 可启动、尚未开始。**（原报告保留交付/证据；最终验收见 docs/30；发布见 docs/31。）
> 依据：[docs/12](12-p1-observer-brief.md)、[docs/24 §12](24-p1-lead-report.md)、[docs/25](25-p1-interface-contract.md)（§2.7/§3.9/§5/§7）、[docs/17](17-p1-eco-interface-addendum.md)、[docs/20](20-p1-pop-interface-addendum.md)、[docs/21](21-p1-pop-report.md)、[docs/22](22-p1-pop-review.md)

## 1. 范围与结论

按 [docs/24 §12](24-p1-lead-report.md) 的交接清单完成：

| 任务 | 交付 | 状态 |
| --- | --- | --- |
| 入口启用 Eco+Pop | `_toggle_world_mode()`（顶栏 `大世界` / `F2` / `-- --big`）显式传 `ecology:true` + `population_systems:true`；默认 legacy 保持；切回 legacy 清理 Eco/Pop；进入/提示文字更新 | 完成 |
| H2 深化 | 新增 生态·阶段/水分/土壤/肥力/承载/鱼群/羊群、种族、职业、家庭·户 10 个模式（共 15 个）；选择器 UI；图例；只读缓存 | 完成 |
| H3 观察台 | 右侧抽屉 4 页：个体生命史/需求/健康/工作/家庭；区域生态/资源账本/聚落库存；人口/职业/种族/食物安全；因果提示 + Eco/Pop 事件流 | 完成 |
| A7 调试 | `F9` 弹窗：暂停/1×/2×/4×/8×、单步 1/30s·1s·10s、12 系统状态、seed/sim_time、4 曲线、事件、只读状态导出 JSON | 完成 |
| J1 最小资产 | 三族 12×16 小人、6 群系 20×20 贴花、鱼/羊图标、9 职业 12×12 徽记（Aseprite 管线）；门廊工作点徽记 + 地图种族着色 + 群系贴花 | 完成 |
| 测试/证据/报告 | `test_ui_big` 更新（55/0）、新增 `test_ui_observer2`（修复后 58/0）、`bench_ui` 更新、截图、本报告 | 完成 |

- **不改**：`scripts/sim/**`、`data/**`、`scenes/**`、`project.godot`、`assets/` 既有文件、根 `preview-*.png`、旧测试（`test_ui.gd` 等）零改动。默认 `Sim.new()` 仍是 legacy 48×30 / 3 人 / 6 系统 / v1 / 无 Eco/Pop。
- **只读/推进边界**：**H2/H3 的观察读取只读** `sim` 冻结只读门面（`ecology_map_data/ecology_region_state/ecology_accounts/...`、`population_person/person_history/households/employment/stock/work_status/causes/overview/race_summary/food_security/...`）；**A7 的系统状态/曲线采样/事件/状态导出只读**；**A7 的时间控制（暂停/倍速/单步）按设计推进或暂停模拟**——`_debug_step()` 调用既有 `sim.step_once(Sim.SIM_STEP)`（单步 1s/10s 为多次 `step_once`），运行中由主循环继续 `sim.simulate`，8× 只是提高主循环倍速；这些不是数据字段写入、不调用 Eco/Pop 数据动作门面、不写游戏存档文件。H2/H3 与 A7 的读路径均不写 `sim/save`；UI 状态（镜头/模式/H3 页签/A7 曲线/导出路径）只在 `main`/`ObserverUI`/`ObserverH2`/`ObserverPanels`，不入 `to_save_dict()`。在暂停且不触发时间推进时，H2 模式切换与 H3 四页刷新前后 `to_save_dict()` 签名逐字节不变（`test_ui_observer2` 断言）。
- **无新增 sim/save 门面/字段**；未新增/修改任何 P1 契约条款；I3 未改。
- **测试**：全量 **1288/0**（见 §8；R2-OBS-2 修复新增 1 项导出字节数断言，`test_ui_observer2` 57→58）。**bench_ui** 在 Eco+Pop 入口 + H3 默认打开下最低 106.6 FPS（§9）。

## 2. 变更文件

| 文件 | 变更 |
| --- | --- |
| `scripts/main.gd` | 入口 Eco+Pop 配置/提示；H2 模式选择器与 `mode_prev/mode_menu/mode_next`、`h3_toggle`、`a7_toggle` 底栏按钮；`_mode_picker` 覆盖层；H3 抽屉替换/切回侧栏；A7 弹窗与按钮/快捷键（`H`/`F9`/`Esc`/`Space`）；`_toggle_a7/_set_debug_speed/_debug_step/_a7_export`；H3/A7 模态输入锁定；`_h2.tick`/`_panels.tick` 低频刷新；J1 资产加载/三族小人/群系贴花/鱼羊图标/职业徽记 |
| `scripts/ui/observer_ui.gd` | 加 `mode_label()`/`mode_index()`；`register_mode()` 更新图例时失效叠加签名（图例计数可刷新）；删 `get_overlay()` 中 `mode=="terrain"` 死代码（R1-N5 清理）。相机/缩放/小地图逻辑未改 |
| `scripts/ui/observer_h2.gd`（新） | H2 深化 10 个模式：`register_mode` 注册、逐格颜色回调（只读本模块缓存）、生态数组 1s TTL、人员派生 1s TTL、图例（动态计数） |
| `scripts/ui/observer_panels.gd`（新） | H3 四页 + A7：布局常量/按钮矩形、H3 只读数据刷新（当前页 500ms）、A7 状态采样（500ms）/曲线/系统/事件、状态导出 |
| `tests/test_ui_big.gd` | 适配新入口（Eco+Pop/12 系统/v4/三族）与模式选择器；51 → **55** 项；截图更新 |
| `tests/test_ui_observer2.gd`（新） | 入口 Eco+Pop、H2 深化、H3、A7、J1、只读/不入档真视口输入测试 **58** 项（修复后；R2-OBS-2 新增导出字节数断言）；截图 `captures/p1-*.png` |
| `tests/bench_ui.gd` | 入口为 Eco+Pop 后的场景 + 新生态/种族/职业模式；输出见 §9 |
| `assets/j1/**`（新，60 文件） | races×3、biomes×6、animals×2、jobs×9；每个含 `.aseprite`/`_sheet.png`/`_sheet.json` + `assets/j1/README.md` |
| `tools/_j1_assets.py`（新） | J1 资产生成脚本（Pillow 帧 → Aseprite CLI → `_sheet.png/json`），可重复运行/确定性 |
| `README.md`、`docs/README.md` | 更新 P1-Observer 使用/测试/性能/状态入口 |
| `docs/27-p1-observer-report-v2.md`（本文件） | 第二轮报告 |

## 3. 入口启用 Eco+Pop

`_toggle_world_mode()` 大世界分支现在调用：

```gdscript
sim.configure_big_world({
	"seed": _big_seed,               # 20261229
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
```

- 结果：6 区 / 144×60 / 500 人 / 500 房 / **12 系统**（`core.time`、`ecology.core`、`core.knowledge`、`core.research`、`population.core`、`region.r0..r5.population`、`region.dispatch`）/ **v4**（含 `ecology`、`population`、`persons[].pop`）；三族混合约 167/167/166；初始约 251 户（auto_marry 合并同户）。
- **`race_mix` 说明**：docs/24 §12 的参考配置未列 `race_mix`，但不传时单聚落（polities=1）走 P0 夹具默认全 human，无法观察三族差异（E2/J1/H2 种族模式）。本实现显式传三族等权 `race_mix`，不改变任何 sim 逻辑/契约（`race_mix` 是 `configure_big_world` 既有键），使默认入口即可看到三族。
- 入口：顶栏 `大世界`、`F2`、`-- --big` 共用 `_toggle_world_mode()`。成功后提示：“大世界已启用 Eco+Pop：6 区 · 144×60 · 500 位居民（三族/家庭/职业）。H 观察台 · F9 调试 · 右键拖动平移 · 滚轮缩放。”
- 切回 legacy：`sim.configure_world_mode("legacy")` → 6 系统 / v1 / 无 Eco/Pop；`_observer.end_big()`；H3 关闭；`_h2.reset()`/`_panels.reset()`；H2 模式重置地形；提示“已切回小世界（legacy 48×30）：默认 6 系统 / v1，无 Eco/Pop。”。
- `reset_game()`（重开）保留当前模式：大世界重开仍为 Eco+Pop（`sim.reset()` 按 `world_config` 重建）；UI 状态（H3 页签/A7/选择器）重置。
- 默认 `Sim.new()` 与 `test_sim/test_core/test_world/test_faction/test_data/test_ui` 不受影响（全绿）；`test_ui_big` 中旧的“12 系统/v2”等隐含假设已按新入口更新（不弱化只读/不入档/性能断言）。

## 4. H2 深化：生态 / 种族 / 职业 / 家庭模式

注册（`scripts/ui/observer_h2.gd` 的 `setup()`，通过 `ObserverUI.register_mode(id, label, tile_color, legend)`）共 10 个新模式，`mode_defs()` 总数 15：

| 模式 id | 标签 | 数据来源（只读） | 说明 |
| --- | --- | --- | --- |
| `eco_stage` | 生态·阶段 | `sim.ecology_map_data("stage")` | int→`Content.ECOLOGY_STAGE_ORDER`/`Sim.ECOLOGY_STAGE_ORDER`（bare/grassland/shrubland/forest/wetland/water/alpine）映射颜色；图例 7 条含计数 |
| `eco_moisture` | 生态·水分 | `ecology_map_data("moisture")` | 0..1 梯度（干→湿） |
| `eco_soil` | 生态·土壤 | `... "soil"` | 0..1 梯度 |
| `eco_fertility` | 生态·肥力 | `... "fertility"` | 0..1 梯度 |
| `eco_carrying` | 生态·承载 | `... "carrying"` | 按当前最大值归一化（图例峰值） |
| `eco_fish` | 生态·鱼群 | `... "fish"` | **区域级**数值按格复制（同区同值）；仅水域着色，图例注明“区域级（按格复制）” |
| `eco_sheep` | 生态·羊群 | `... "sheep"` | 区域级 wild+domestic；陆地着色，图例注明“区域级（野+家）” |
| `race` | 种族 | `sim.persons` 按格计数（alive） | 三族色（`sim.race_color`：红/紫/绿）加权混合；图例三族人数 + 无人格 |
| `job` | 职业 | `sim.persons` 的 `profession` 按格计数 | `Content.pop_job_order()` 9 职业配色 + 待业灰；职业模式居民淡化 |
| `household` | 家庭·户 | `sim.persons` 的 `household_id` 按格去重计数 | 1 户/2 户/3+ 户 梯度 |

- **缓存/节流**：生态整图数组 1s TTL（`DATA_TTL_MS`）；种族/职业/户派生 1s TTL（`PEOPLE_TTL_MS`，一次遍历 500 人）；图例计数在切换模式/1s tick 时通过 `register_mode` 更新（`ObserverUI.register_mode` 更新时失效叠加签名，下一次 `get_overlay` 重建）。叠加纹理仍由 `ObserverUI` 按 500ms 节流；逐格回调只读本模块缓存（生成好的颜色数组/数组索引），不逐格调用重型只读 API、不直接读 `ecology_state/population_state`。
- **选择器 UI**：底栏由 R1 的“每模式一个按钮”改为 `◀ 当前模式 ▾ ▶`（`mode_prev/mode_menu/mode_next`，点名称打开 15 项 2 列面板 `modepick_<id>`；`G` 循环全部 15 个模式；`Esc`/再点名称收起）。`test_ui_big` 中的模式点击改为“点名称 → 点条目”。
- 生态未启用（legacy）时不显示选择器/不进入这些模式（`_button_at` 仅大世界启用；`begin_big` 重置 terrain）；颜色回调对空数据返回深色不崩溃。
- 截图：`captures/p1-h2-eco-stage.png`、`p1-h2-race.png`、`p1-h2-job.png`、`p1-h2-household.png` 等（测试生成，`captures/` gitignore）。

## 5. H3 观察台 / 因果链 / 区域面板

- **布局**：大世界默认 `_h3_open=true`，右侧 350×635 抽屉替换旧“神之手/观察台/日志”三卡；底栏 `观察台 H` 或 `H` 开关（关闭时回到旧三卡，神之手可用；`h3_close` 也可收起）。H3 打开时右侧被遮挡的旧卡按钮不响应点击（`_button_at` 过滤）；头图 4 个页签 `个体/区域/人口/因果`。
- **个体页**（`population_person(id)` + `population_person_history`）：头像（J1 种族小人）、姓名/种族 chip/编号、性别/日龄/阶段、职业/聚落、生命/饥饿/精力条、体温/庇护/病伤、健康原因；工作（岗位/阶段/效率/工作点格/工具加成/停工原因/前三技能）；家庭（配偶/户/房、父母/子女、户主/成员/成立日、同族监护人）；生命史（最新→最旧，最多显示到面板底部）。点击地图居民自动打开并切到个体页。
- **区域页**（当前区域 = `_observer.selected_region`，未选时取视口中心所在区域；底部区域按钮/F1–F6/小地图可切换）：区域名/主题/季节/年份/日/温度/雨；土壤/水分/肥力/退化/植被/水位指数条；人口/承载/压力；鱼/羊数量与容量；累计采集；全局资源账本（`ecology_ledger_check` + `ecology_accounts` 5 资源：存量/残差/守恒标记）；本区聚落（按**成员所在区域**从 `sim.persons` 统计，不用 `Settlement.region_id`，兼容 `region_id=-1` 跨区聚落）库存（食物/木/石/铁）。
- **人口页**（`population_overview` + `population_race_summary(-1)`）：人口/上限/户/无房、儿童/成年/老年、出生/死亡/婚姻、平均健康/饥饿/体温；三族行（人数/健康/饥饿/平均工效，E2 数据差异）；食物安全（人均/阈值/ok + 组件：动物食物/地浆果/浆果库/餐食，按聚落）；9 岗位在岗/目标/空缺（聚合各聚落）+ 停工人数与最常见原因；聚落列表（人口/上限/户/食物/木/浆果）。
- **因果页**：只读推断提示（由数据计算，不造模拟）：食物不足时给出 `人均 ← 动物食物/地浆果/浆果库/餐食` 拆解；区域退化 ≥0.4、承载压力 ≥0.85、水位指数 <0.3、冬季/夏季、生产受阻（停工 N 人 ← 最常见原因）。Eco + Pop 事件流合并（`ecology_causes(16)` + `population_causes(16)`，按日/时间新→旧；对同原因 `work_blocked` 最多保留 2 条避免刷屏）。
- **刷新**：`ObserverPanels.tick(ui)` 在 `_process` 中，仅当 H3 打开时刷新当前页，间隔 500ms（选中对象/页签/区域变化立即刷新）；只读调用，不改 sim/save。
- 截图：`p1-h3-person.png`、`p1-h3-region.png`、`p1-h3-overview.png`、`p1-h3-causes.png`。

## 6. A7 调试工具

- **打开**：`F9`（legacy / 大世界均可）或大世界底栏 `调试 F9`；`F9`/`Esc` 关闭；打开时 `Space` 仍切换暂停；其余快捷键不穿透；鼠标只响应 A7 按钮/关闭/点面板外关闭。
- **时间控制（按设计推进模拟，非只读）**：`暂停/继续`、`1×/2×/4×/8×`（8× 复用主循环 `_sim_accumulator`）、`单步 1/30s`（`sim.step_once(Sim.SIM_STEP)`×1）、`单步 1s`（×30，先暂停）、`单步 10s`（×300）；显示状态/`speed`/`t`/`day`/`clock`。单步会改变 `sim_time` 与 `to_save_dict()` 签名（正常模拟推进，不是 UI 写入字段）；`step_once` 为已有公开门面，不调用 Eco/Pop 数据动作门面。
- **系统状态**：`sim.get_systems()`（已有公开门面）显示 12 系统 `id/hz/order/ticks`；`seed`/`sim_time`；Eco/Pop 标记。
- **曲线**：每 0.5s 采样（仅 A7 打开时，只读）：人口、平均饥饿、浆果总量（`sim.total_berries`）、生态食物总库存（`ecology_stock_summary` 各聚落 food 之和）；120 点环形缓冲，画布折线 + 当前值/min/max；数据仅在 UI 内存。
- **事件**：`population_causes` + `ecology_causes` 最近 14 条（去重 `work_blocked`；只读）。
- **状态导出（只读快照）**：按钮 `导出状态 JSON` → `sim.to_save_dict()`（只读副本）序列化写入 `user://observer_debug/state-<时间戳>.json`；显示绝对路径/UTF-8 字节数（`text.to_utf8_buffer().size()`，`test_ui_observer2` 断言等于文件实际字节数）/存档版本；**不写游戏存档、不调用时间推进/不改 sim、导出内容不含 UI 状态**（测试断言）。
- **未做/说明**：未提供“系统开关/频率修改”（`register_system/unregister_system` 会改调度器结构、非只读；docs/24 §12 只要求系统状态/只读查询，未列新门面；如需开关/队列详情请走 docs/25 §1.3 追加冻结只读门面）；无内置控制台；事件/队列以系统 tick/acc + H3 停工列表 + 最近因果呈现。
- 截图：`p1-a7-debug.png`。

## 7. J1 最小资产

- **资产清单**（`assets/j1/`，每个 `<name>.aseprite` + `<name>_sheet.png` + `<name>_sheet.json`，共 20 精灵 60 文件；`assets/j1/README.md`）：
  - `races/` human/fairy/orc（12×16）：三族色 + 轮廓差异（人类红、妖精紫带翅、兽人绿宽壮）。
  - `biomes/` lake/alpine/wetland/hills/forest/grassland（20×20）：稀疏透明贴花（水波、雪/岩石、芦苇、石块/草簇、蘑菇、花）。
  - `animals/` fish（12×8）、sheep（14×12）。
  - `jobs/` woodcutter/carpenter/toolmaker/fisher/hunter/herder/cook/scholar/forager（12×12 徽记）。
- **管线**：`tools/_j1_assets.py`（Pillow 确定性画帧 → `Aseprite.exe -b` 生成 `.aseprite` → `Aseprite.exe -b ... --sheet ... --data ... --format json-array --sheet-type horizontal`）；可重复运行（确定性种子 `zlib.crc32`）；运行时 `main._load_j1_assets()` 用 `FileAccess.file_exists` + `Image.load_from_file` 直接读 `_sheet.png`（与 v1 既有资产读取方式一致），缺文件时返回 null 回退旧绘制不崩溃。
- **表现接入（不写模拟）**：
  - 大世界地图上的居民改用种族小人（12×16，带行走 bob/阴影）；legacy 仍用原红色像素人（`_observer.active` 判定）。
  - 6 群系贴花在地形底图重建时 `Image.blend_rect` 烘焙（仅 `sim.biome_map` 非空的 tile；legacy `biome_map` 为空 → 原样）；H2 资源/生物模式仍走叠加纹理。
  - 鱼/羊最小图标：仅大世界区域视角（zoom≥0.75）普通地形模式、Eco 启用时绘制；每个区域按 `ecology_region_state` 的鱼/羊数决定图标数量（有上限），位置为按 `terrain_rev` 缓存、由 `hash01` 选出的水域/陆地格（**示意位置，非个体坐标**，数据仍是区域级）。
  - 9 职业徽记：大世界区域视角（zoom≥0.75）普通地形模式下，按户主的 `profession` 画在门廊右上（深色小底 + 12×12 图标），作为 P-R2-1 的“可见工坊/门廊工作点”最小表达（不新增 3×3 建筑、不改模拟）；H3 个体头像/职业配色与之呼应。
- 未改任何既有 v1 资产/根 `preview-*.png`；J1 资产只新增在 `assets/j1/`。

## 8. 测试与证据

基线（`p1/integration` `80e0b2a`，改动前）：`test_sim 206`、`test_core 131`、`test_world 97`、`test_faction 137`、`test_data 63`、`test_ecology 154`、`test_population 129`、`test_legacy_migration 132`、`test_ui 126`、`test_ui_big 51`，全部 0 失败（合计 1226）。

本轮改动后（最终代码）：

| 测试 | 结果 | 说明 |
| --- | --- | --- |
| test_sim / test_core / test_world / test_faction / test_data | 206 / 131 / 97 / 137 / 63（全 0 失败） | 未改 sim；回归保持 |
| test_ecology / test_population / test_legacy_migration | 154 / 129 / 132（全 0 失败） | Eco/Pop/I3 回归保持 |
| test_ui（legacy 真实输入） | 126/0 | 旧断言未改 |
| test_ui_big（真实输入；更新） | **55/0** | 适配入口 Eco+Pop + 模式选择器；新增 Eco+Pop/12 系统/v4/三族/H3 默认打开断言 |
| **test_ui_observer2（新）** | **58/0** | 入口、H2 深化 10 模式、H3 4 页、A7、J1、只读/不入档（含 R2-OBS-2 导出字节数断言） |
| **合计** | **1288/0** | 206+131+97+137+63+154+129+132+126+55+58 |

`test_ui_observer2` 覆盖（全部真实鼠标/键盘事件；脚本截图到 `captures/p1-*.png`）：
1. `Sim.new()` legacy 6 系统/v1/无 EcoPop；点击入口 → big+Eco+Pop+12 系统/v4、500 人/6 区/三族混合、H3 默认打开、15 模式已注册、J1 资产加载（3/6/2/9）与缺失回退；`p1-entry-eco-pop.png`。
2. 只读：H3 四页刷新、10 个 H2 模式切换/叠加构建后 `to_save_dict()` 签名逐字节不变；UI 键（cam_pos/map_mode/h3_tab/a7_open/observer）不在存档。
3. H2 数据约束：`stage` 8640 格且值在 `ECOLOGY_STAGE_ORDER` 范围、图例 7 条；叠加纹理 144×60 且二次读取同对象（缓存命中）；种族图例三族合计 500；职业图例 9 条；户图例 3 条；鱼群图例 3 条。
4. H3：点区域 0 按钮→找可见居民→点击（H3 自动个体页）→档案字段与 `population_person` 一致→切区域/人口/因果页并校验缓存字段（生态区域状态/账本/季节/库存/500 人口/三族/岗位/事件流/提示）；`H`/底栏/关闭按钮开关；H3 交互后签名不变。
5. A7：`F9` 打开；1.2s 采样后曲线 ≥2 点；单步 1s 推进约 1s 且保持暂停；8× 运行后暂停；12 系统含 `ecology.core`/`population.core`；导出 JSON（v4、含 ecology/population、不含 UI 状态、产生 1 个新文件；测试清理导出文件）；`F9` 关闭。
6. J1：大世界区域视角截图（种族小人/群系贴花/职业徽记/鱼羊）；切回 legacy → 6 系统/v1/无 EcoPop/H3 关闭，`p1-legacy-after.png`。

截图（`captures/`，已 gitignore；运行测试生成）：`big-legacy-before.png`、`big-world-overview.png`、`big-world-region.png`、`big-world-mode-resources.png`、`big-world-mode-biome.png`、`big-world-mode-population.png`、`big-world-mode-faction.png`、`big-world-region2.png`、`big-legacy-after.png`（`test_ui_big`）；`p1-entry-eco-pop.png`、`p1-h2-eco-stage.png`、`p1-h2-race.png`、`p1-h2-job.png`、`p1-h2-household.png`、`p1-h3-person.png`、`p1-h3-region.png`、`p1-h3-overview.png`、`p1-h3-causes.png`、`p1-a7-debug.png`、`p1-j1-region.png`、`p1-legacy-after.png`（`test_ui_observer2`）。

## 9. 性能

`tests/bench_ui.gd`（窗口模式，1440×900，关闭 VSync；RTX 4060 Laptop GPU / i7-12650H，Godot 4.7.2 `gl_compatibility`；`--frames=180`；入口已启用 Eco+Pop、H3 默认打开人口页；paused=仅绘制，running=1× 主循环真实推进 sim）：

| 场景 | 模式 | mean ms | p95 ms | max ms | FPS |
| --- | --- | --- | --- | --- | --- |
| legacy 48×30 | paused | 7.76 | 8.68 | 9.43 | 128.9 |
| 大世界整图 1/3×（Eco+Pop，H3 打开） | paused | 8.84 | 9.18 | 28.74 | 113.1 |
| 大世界整图 1/3× | paused（重复） | 8.85 | 9.77 | 31.89 | 113.0 |
| 大世界整图 1/3× | **running 1×** | 9.38 | 11.16 | 58.07 | **106.6** |
| 大世界区域 1× | paused | 5.77 | 6.14 | 25.29 | 173.3 |
| 大世界区域 1.5× | paused | 4.52 | 4.73 | 28.53 | 221.2 |
| 资源模式（区域 1×） | paused | 5.96 | 6.19 | 25.87 | 167.7 |
| 人口模式（区域 1×） | paused | 5.98 | 6.85 | 25.87 | 167.1 |
| 群系模式（区域 1×） | paused | 5.86 | 6.72 | 26.98 | 170.7 |
| 生态·阶段模式（区域 1×） | paused | 5.76 | 5.95 | 26.96 | 173.7 |
| 种族模式（区域 1×） | paused | 5.70 | 5.89 | 25.81 | 175.4 |
| 职业模式（区域 1×） | paused | 6.08 | 7.17 | 25.06 | 164.5 |
| 大世界区域 1× | **running 1×** | 6.24 | 7.24 | 48.90 | **160.2** |
| legacy（切回后） | paused | 7.01 | 7.57 | 9.14 | 142.7 |

- 所有场景 mean ≥ 106 FPS（最低为整图运行中 106.6 FPS；区域运行中 160.2 FPS），满足 60 FPS 目标；p95 最高 11.16 ms。
- max 25–58 ms 尖峰来自 Eco 1Hz 全图 tick（30–45 ms）+ Pop 1Hz tick + H3 500ms 刷新 + GC；不影响 mean/p95。GPU/驱动/窗口大小会影响绝对值；复现命令见 §12。
- 模拟基准本轮未改 sim，复跑确认（本机、与上述测试同环境）：`bench_world` 500 人/60s/5Hz mean 1.5392ms、p95 5.880ms、max 67.95ms、PASS；`bench_population` 1 势力 mean 2.6048ms、p95 3.880ms、max 65.14ms、PASS，3 势力 mean 2.4988ms、p95 3.399ms、max 55.64ms、PASS（与 docs/24 §8 记录的量级一致）。**R2/R3 仍建议在最终 HEAD 上复跑 `bench_world`/`bench_population`/`bench_ecology` 与 2 年长跑**。

## 10. 范围 / git 审查

- `scripts/sim/**`、`data/**`、`scenes/**`、`project.godot`、既有 `assets` 文件、根 `preview-*.png`、`tests/test_ui.gd`、`test_sim.gd`、`test_core.gd`、`test_world.gd`、`test_faction.gd`、`test_data.gd`、`test_ecology.gd`、`test_population.gd`、`test_legacy_migration.gd` 零改动；`docs/17`、`docs/20` 冻结条款未改。
- 仅改/新增：`scripts/main.gd`、`scripts/ui/observer_ui.gd`、`scripts/ui/observer_h2.gd`、`scripts/ui/observer_panels.gd`、`tests/test_ui_big.gd`、`tests/test_ui_observer2.gd`、`tests/bench_ui.gd`、`assets/j1/**`、`tools/_j1_assets.py`、`README.md`、`docs/README.md`、`docs/27-p1-observer-report-v2.md`。
- **提交范围 `git diff --check 80e0b2a..7c3b0ff` 通过**（0 条告警；修复提交 `7c3b0ff` 之后复核；此前 R2-OBS-1 指出原 `aedb40b` 中 20 个 Aseprite 导出 `assets/j1/**/*_sheet.json` 因 Windows Aseprite 输出 CRLF 产生 800 条 trailing whitespace，原报告第 180 行“`git diff --check` 通过”只对工作树成立，对提交范围不成立——已更正）。修复：20 个 JSON 在 `7c3b0ff` 中规范为 LF；`tools/_j1_assets.py` 在 Aseprite 导出后自动将 `_sheet.json` 归一为 LF；重跑生成器确认仅 20 个 JSON 变化（`_sheet.png`/`.aseprite` 二进制不变）。
- 行尾：main.gd/新增脚本/文档保持 LF，J1 JSON 为 LF；未提交 `.godot`/captures；临时探针（`tests/_obs_probe.gd`、`tests/_smoke_ui.gd`）与临时构建目录已删除；未创建/移动 tag；未合并 `main`。
- 生成 `.uid`：R2-OBS-3 的 3 个文件（`scripts/ui/observer_h2.gd.uid`、`scripts/ui/observer_panels.gd.uid`、`tests/test_ui_observer2.gd.uid`）已在 `7c3b0ff` 提交；工作树干净。
- 未调用任何 sim 数据动作门面（`enable_*`/`ecology_work`/`consume_*`/`disturb`/`restore`/`population_assign_job`/`marry`/`migrate_*`）；A7 时间控制按设计调用既有 `sim.step_once()` 推进模拟（见 §1/§6），属正常时间推进而非直接字段写入；`set_faction_region` 仅 `test_ui_big` 为验证势力图例做测试设置（既有测试行为，保持）。

## 11. 设计决策、风险与开放问题

- **决策**：模式选择器 UI 取代 R1 的逐模式按钮（15 个模式无法单行排布）；图例随数据 1s 刷新（`register_mode` 更新图例失效缓存）；H3 默认打开（大世界进入即见人口概览）；H3 打开时隐藏的旧卡按钮不响应；H3/A7 为模态/抽屉；A7 8× 复用主循环（不调 sim 内部）；导出到 `user://observer_debug/`；J1 群系贴花烘焙进地形底图、鱼羊为示意位置图标、职业徽记为门廊“可见工坊”。
- **入口 race_mix**：见 §3；这是对 docs/24 §12 参考配置的唯一有意偏离（不传则全 human），已记录；若 Lead/R3 要求严格按参考（polities=1 全 human），改一行配置即可，但 H2 种族/J1 三族在默认入口将不可见。
- **风险/限制**：
  1. UI 帧时间 mean 远低于 16.6ms，但 1Hz Eco/Pop tick 与 H3 刷新出现 25–58ms 单帧尖峰（p95 仍 <12ms）；R3 若要求 p95/尖峰更严格，可再降低 H3/小地图刷新或把 Eco tick 分片（属 sim/集成范围，需契约）。
  2. H3 区域页的“资源账本”是全局账本（`ecology_accounts` 无区域维度），区域维度只列 `ecology_region_state` 的累计采集/鱼羊/承载；若需区域级账本需 Eco 只读门面扩展（走契约）。
  3. H3 食物安全使用默认聚落（多聚落下可扩展为按聚落切换；`population_food_security(sid)` 已支持）。
  4. 生命史显示最多到面板底部（不滚动）；长文本截断/换行；H3 个体页显示最近 20 条（`population_person` 内置）。
  5. 鱼/羊地图图标与群系贴花是表现层近似：鱼羊图标数量按区域数量缩放、位置确定性挑选；不表示个体真实坐标；群系贴花仅视觉区分。
  6. A7 未提供系统开关/频率修改（无冻结只读/受控门面，会改调度器结构）；如需请走 docs/25 §1.3。
  7. 未实现 I3 的 UI 迁移入口（docs/24 §12 #5 为“若提供则…”，非必须）；默认读档/迁移语义未改；`main` 无读档 UI。
  8. 性能数据依赖本机 GPU/驱动；R2 综合/R3 需在最终 HEAD 复跑。
- **接口请求**：本会话无阻塞性请求；后续可选：Eco 增加区域级账本/统计只读门面（H3 区域页细化）、sim 提供受控调度查询/开关（A7 系统开关）、Pop 提供聚落级 food_security 批量（H3 多聚落）——均需 P1-Integration/Lead 走契约。

## 12. 复现命令

```powershell
$env:APPDATA='D:\creative\tmp\godot_appdata'
$g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'
# headless 回归（P0 760 + Eco 154 + Pop 129 + I3 132）
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_core.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_world.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_faction.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_data.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_ecology.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_population.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_legacy_migration.gd'
# UI（窗口模式）
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_ui.gd' --quit-after 12000
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_ui_big.gd' --quit-after 40000
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_ui_observer2.gd' --quit-after 60000
# UI 性能（Eco+Pop 入口 + H3）
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/bench_ui.gd' --quit-after 120000 -- --frames=180 --seed=20261229
# J1 资产再生成（可选）
python D:\creative\micro-genesis-godot\tools\_j1_assets.py
```

手动体验：启动 → 顶栏 `大世界`（/`F2`）→ 整图 6 区/500 人/三族/251 户，右侧 H3 默认人口页；点底部 `◀ 模式 ▾ ▶` 切生态/种族/职业/家庭模式；点居民→H3 个体页；点 `区域/人口/因果` 页签；`F9` 打开调试（单步/8×/导出）；底栏 `观察台 H` 收起后可用神之手/日志；`小世界` 切回 legacy。

## 13. 声明

- 未创建 `p1` tag；未合并 `main`；未移动/重写任何既有 tag；未改 `docs/17`/`docs/20` 冻结条款与 `docs/23`–`docs/26` 原文。
- 本报告为 P1-Observer 第二轮实现交付与自测证据，不是 R2 综合/R3 最终验收结论；R2 综合由审核会话按 docs/10/docs/25 §10.4 执行。

## 14. 审核状态（2026-12-31）

- **必要审核通过（PASS，方案 2，不含 2 年长跑）**：记录见 [docs/28](28-p1-observer-r2-necessary-review.md)。审核会话独立复跑 **1287/0**（含 `test_ui_observer2 57/0`、`test_ui_big 55/0`）；独立 UI 探针 **30/30**；`bench_world`/`bench_population` 1/3 势力/`bench_ecology`/`bench_ui`（最低 99.7 FPS）全部通过；入口 Eco+Pop、H2 10 新模、H3 四页、A7、J1 与只读/不入档均经独立复核。
- **完整 R2 综合未关闭**：docs/25 §10.4 的 2 年长跑项本轮按用户选择未运行；因此 R3 未开始、`p1` tag 未创建、`main` 未合并。
- **四项 Minor（docs/28 §7；已在修复提交 `7c3b0ff` + 本报告修订中全部处理）**：R2-OBS-1 J1 导出 JSON 的 CRLF/范围 `git diff --check`；R2-OBS-2 A7 导出提示字节数为字符数（实测 2,958,304 vs 实际 UTF-8 2,984,294）；R2-OBS-3 3 个未提交生成 `.uid`；R2-OBS-4 “A7 全只读”措辞不精确（单步按设计调用 `step_once`）。修复细节与复核证据见 §15；docs/28 保留修复前审核基线（`399d8ad`，1287/0，57+55 项）。

## 15. 审核 Minor 修复记录（2026-12-31，Lead 审核结果）

修复提交 **`7c3b0ff`**（基于 `f3f19e4`；不改 sim/save/数据/旧测试；仅本报告 + README/索引随文档提交更新）。对应 docs/28 §7：

| ID | 修复内容 | 复核证据 |
| --- | --- | --- |
| **R2-OBS-1**（CRLF/范围 `git diff --check`） | 20 个 `assets/j1/**/*_sheet.json` 规范为 LF；`tools/_j1_assets.py` 在 Aseprite 导出后自动将 `_sheet.json` 换行为 LF（重跑生成器后仅 20 个 JSON 内容变更，`.aseprite`/`_sheet.png` 二进制不变） | `git diff --check 80e0b2a..7c3b0ff` 退出码 0、0 条输出；本报告 §10 已更正为“提交范围检查通过”并记录原问题 |
| **R2-OBS-2**（A7 字节数） | `ObserverPanels.export_state()` 的 `bytes` 改为 `text.to_utf8_buffer().size()`（UTF-8 字节数，非 `String.length()` 字符数） | `test_ui_observer2` 新增断言：“A7 导出字节数 = 文件 UTF-8 实际字节数（不是 String.length() 字符数）”，实测通过；`test_ui_observer2` **58/0**（57+1），全量 **1288/0** |
| **R2-OBS-3**（未提交 `.uid`） | 提交 `scripts/ui/observer_h2.gd.uid`、`scripts/ui/observer_panels.gd.uid`、`tests/test_ui_observer2.gd.uid`（与 R1 的 N1 处理一致） | 修复提交 `7c3b0ff` 含 3 个新增 `.uid`；提交后 `git status` 干净 |
| **R2-OBS-4**（A7 只读措辞） | 本报告 §1/§6/§10 改为：“H2/H3 观察读取只读；A7 的系统状态/曲线/事件/状态导出只读；A7 的时间控制（暂停/倍速/单步）按设计推进或暂停 sim（`_debug_step` 调既有 `sim.step_once`，运行中由主循环 `sim.simulate`）；均不调用 Eco/Pop 数据动作门面、不写游戏存档。”README 的 A7 说明同步 | 文本核对（§1/§6/§10/README）；H2/H3 观察与 A7 导出/采样在暂停时 `to_save_dict()` 签名不变的断言保持通过 |

修复后回归：`test_ui_observer2` **58/0**；其余套件未受代码改动影响（仅 `observer_panels.gd` 的导出字节数一行 + 测试断言 + J1 JSON LF + `.uid`；文档/索引更新）。修复后的总测试数 **1288/0**（206+131+97+137+63+154+129+132+126+55+58）。**不创建 `p1` tag、不合并 `main`；完整 R2 的 2 年长跑与 R3 仍需按 docs/28 §8 执行。**

## 16. R2 综合收尾（2026-12-31）

- 最终基线 **`4100092`**：四项 Minor 全部关闭；`git diff --check 80e0b2a..4100092` 通过；工作树干净（3 个 `.uid` 已随 `7c3b0ff` 提交）。
- 审核会话在最终基线独立复跑：**1288/0**（含 `test_ui_observer2 58/0`）；`bench_world` 1.8086ms、`bench_population` 1/3 势力 mean 2.9581/2.9324ms、`bench_ecology` 2.8096ms，全部 PASS；`bench_ui` 最低 **81.2 FPS**；**2 年长跑 96/0**（D201 人口 496、min 492、max 500，三族 167/167/162，Eco 账本全程 ok，mean 3.6584ms、p95 11.308ms、max 676.799ms）。
- **R2 综合通过（PASS）**：记录见 [docs/29](29-p1-r2-final-review.md)。**R3 最终验收未开始**；仍需按 docs/11 §3.3/docs/10 做最终验收后创建 `p1` tag、由 Lead/所有者推进 `main` 并放行 P2。`p1/integration` 分支引用仍为 `80e0b2a`（`4100092` 包含它），尚未合并该引用。
