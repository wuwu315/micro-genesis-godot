# P1-Observer 第二轮必要审核记录（R2 必要范围，不含 2 年长跑）v1.0

> 日期：2026-12-31 ｜ 审核对象：`p1/observer` **HEAD `399d8ad`**（代码提交 **`aedb40b`**；从 `p1/integration` 审核提交 `80e0b2a` 继续） ｜ 报告：[docs/27](27-p1-observer-report-v2.md)
> **结论：通过（PASS）——P1-Observer 第二轮的功能、回归、性能与只读（观察/导出）必要审核通过；附四项 Minor（不阻塞功能验收）。**
> **边界：本记录是按用户选择的“方案 2 必要审核”执行。没有运行 2 年长跑；因此完整 R2 综合（docs/25 §10.4 的必选长跑项）尚未关闭，R3 最终验收未开始；`p1` tag 未创建、未合并 `main`。**
> **后续（2026-12-31）：四项 Minor 已在 `7c3b0ff`/`4100092` 关闭；最终基线长跑与 R2 综合收尾通过见 [docs/29](29-p1-r2-final-review.md)。本记录保留 `399d8ad` 时点。**
> 审核人：Lead（由独立审核会话执行） ｜ 依据：[docs/12](12-p1-observer-brief.md)、[docs/24 §12](24-p1-lead-report.md)、[docs/25 §10.4](25-p1-interface-contract.md)、[docs/10](10-review-session-brief.md)

## 1. 结论与可推进范围

- **功能/交付通过**：入口启用 Eco+Pop；H2 10 个新地图模式（共 15 个）；H3 观察台四页；A7 调试工具；J1 最小资产，均经独立回归、源码审查和独立探针确认。默认 legacy 仍为 48×30/3 人/6 系统/v1。
- **可推进（与方案 2 的约定一致）**：可关闭 P1-Observer 第二轮实现任务；可人工试用/演示、修复下列 Minor；可将同一提交纳入 `p1/integration` 候选基线（标注“长跑待补”）；可准备 R3 最终验收材料与 P2 任务书草案（不实施 P2）。
- **仍不能推进**：不得宣称完整 R2 综合已关闭；不得给 R3 最终通过、创建 `p1` tag、合并/推进 `main` 或启动 P2 实现。完整 R2 仍必须在最终基线补做 2 年长跑，并按 docs/11 §3.3 做 R3 全项验收。
- 上述“通过”只覆盖本轮 Observer 功能与必要审核范围，不替代 docs/25 §10.4 的完整 R2，也不替代 R3。

## 2. 提交、范围与保护路径

- `p1/observer`：`80e0b2a` → `aedb40b`（代码）→ `399d8ad`（docs/27 与索引）。审核范围 `80e0b2a..399d8ad`：**72 个文件，+3215/−67**；报告自测状态“提交 R2 综合/R3”。
- 源码/测试/工具改动：`scripts/main.gd`（+433/−34）、`scripts/ui/observer_ui.gd`（+19/−3）、新增 `scripts/ui/observer_h2.gd`（434）、`scripts/ui/observer_panels.gd`（970）、`tests/test_ui_big.gd`（+31/−17）、`tests/bench_ui.gd`（+12）、新增 `tests/test_ui_observer2.gd`（320）、新增 `tools/_j1_assets.py`（328）。
- 资产：仅新增 `assets/j1/**`（20 精灵 × `.aseprite`/`_sheet.png`/`_sheet.json` + README，共 61 个受版本控制文件）；文件名/尺寸：三族 12×16、六群系 20×20、鱼 12×8、羊 14×12、九职业 12×12，与报告一致。既有 v1 资产、根 `preview-*.png` 未改。
- **保护路径零改动**：`scripts/sim/**`、`scripts/sim.gd`、`data/**`、`scenes/**`、`project.godot`、`docs/17`、`docs/20`、`docs/23`–`docs/26`，以及旧测试 `test_sim/test_core/test_world/test_faction/test_data/test_ecology/test_population/test_legacy_migration/test_ui`。仅 `test_ui_big` 随入口/模式选择器适配、`bench_ui` 增加新场景。
- 报告称入口配置相对 docs/24 §12 参考只多 `race_mix: {human,fairy,orc}=1`；该键是 `configure_big_world` 既有配置，未改 sim/契约；实测入口为单聚落三族混合（约 167/167/166）。**接受**这一默认，以便种族模式/J1 在默认入口可见。
- **报告范围声明与实际一致**：报告“`scripts/sim/**`/`data/**`/旧资产/旧测试零改动”成立。提交图与历史保留：`p1/observer` 包含 `80e0b2a`（p1-lead 审核）及此前的合并/I3 历史，未 rebase。

## 3. 独立回归（2026-12-31）

环境：Godot 4.7.2-stable（official），`APPDATA=D:\creative\tmp\godot_appdata`，项目 `D:\creative\micro-genesis-godot`；headless（UI 为窗口模式）；`--quit-after` 仅作保护。全部为审核会话在 `399d8ad` 的独立运行，不引用实现会话自测结果。

| 套件 | 独立结果 | 耗时 | 说明 |
| --- | --- | ---: | --- |
| `test_sim.gd` | **206/0** | 46.7s | legacy/SIM 回归 |
| `test_core.gd` | **131/0** | 12.9s | |
| `test_world.gd` | **97/0** | 10.7s | |
| `test_faction.gd` | **137/0** | 10.8s | |
| `test_data.gd` | **63/0** | 1.2s | |
| `test_ecology.gd` | **154/0** | 71.4s | Eco 层回归 |
| `test_population.gd` | **129/0** | 49.6s | Pop 层回归 |
| `test_legacy_migration.gd` | **132/0** | 85.3s | I3 回归 |
| `test_ui_observer2.gd` | **57/0** | 15.1s | 新；入口/H2/H3/A7/J1/只读/不入档 |
| `test_ui_big.gd` | **55/0** | 8.9s | 更新；入口 Eco+Pop、选择器适配 |
| `test_ui.gd` | **126/0** | 18.6s | legacy 真实输入，未改断言 |
| **合计** | **1287/0** | — | 206+131+97+137+63+154+129+132+57+55+126 |

- 有效日志无 `FAIL`、无 `SCRIPT ERROR`；`test_ui_big` 的旧断言修改经查看仅为 UI 选择器/入口变化（`mode_<id>` → `mode_menu`+`modepick_<id>`、G 循环 15 模式、新增 4 项入口断言），未弱化只读/不入档/性能断言。
- 回归中的既有 UI 截图/新截图（gitignore）人工查看：入口三族世界、H2 生态阶段/种族、H3 个体/区域/人口/因果、A7 与 J1 区域视角的画面、布局与数据均在预期范围；未发现遮挡/空白导致的阻塞。

## 4. 独立基准（最终代码 `aedb40b` / HEAD `399d8ad`）

| 基准 | 独立结果（500 人/6 区） | 判定 |
| --- | --- | --- |
| `bench_world.gd`（P0 默认路径） | 1800 步（1790 stable）；**mean 1.5373ms、p50 0.718ms、p95 5.676ms、max 71.931ms**；12 系统 | **PASS** |
| `bench_population.gd` 1 势力（5Hz + Eco/Pop 1Hz，60 模拟秒） | 1800 步；**mean 2.4656ms、p50 1.025ms、p95 3.543ms、max 50.008ms**；alive 500、households 250、12 系统、Eco tick 61、账本 ok、食物安全 ok | **PASS ≤8ms** |
| `bench_population.gd` 3 势力 | 1800 步；**mean 2.4581ms、p50 0.995ms、p95 3.559ms、max 50.663ms**；alive 500、households 251、三族 167/167/166、3 聚落食物安全 ok、账本 ok | **PASS ≤8ms** |
| `bench_ecology.gd`（5Hz + Eco 1Hz） | 1800 步；**mean 2.3956ms、p50 0.706ms、p95 7.501ms、max 98.044ms**；alive 500、11 系统、Eco tick 61、账本 ok | **PASS** |
| `bench_ui.gd`（窗口，1440×900，180 帧/场景，VSync 关；入口已启用 Eco+Pop，H3 默认打开） | 14 个场景全部 ≥60 FPS，**最低 99.7 FPS**（整图 1/3× running 1×，mean 10.03ms、p95 11.74ms、max 58.75ms）；最高 217.1 FPS；legacy 122.8；区域 running 147.9；生态阶段/种族/职业模式 170.8–174.2 | **PASS（≥60 FPS）** |

- 独立值与本机报告值（`bench_world` 1.5392ms、Pop 1 势力 2.6048ms、3 势力 2.4988ms）同量级；差异属运行环境波动。所有预算均为 PASS。
- **2 年长跑未运行**（按用户方案 2 明确排除），因此未独立验证 R2 的长跑项；不得用本记录的长跑结论替代最终 R2/R3。

## 5. 独立探针与只读/交互验证（30/30）

审核会话临时脚本 `tests/_review_probe_observer.gd`（不入库，运行后已删除）在窗口模式执行；`REVIEW_PROBE_OBSERVER passed=30 failed=0`，耗时 5.3 秒。覆盖：

1. **门控**：`Sim.new()` 为 legacy 48×30/6 系统/v1/无 Eco+Pop；启动 UI 大世界未启用、H3/A7/模式菜单关闭、15 模式已注册。
2. **入口**：走与顶栏/F2/`--big` 共用的 `_toggle_world_mode()`：6 区/500 人/1 聚落/三族混合，Eco+Pop 开启、12 系统/v4、`race_mix` 三族等权；进入后 H3 默认打开在“人口/overview”；切回 legacy 后 6 系统/v1、Eco+Pop 关闭、H3/A7/模式菜单关闭。
3. **H2**：全部 10 个新模式可 `set_mode`、构建 overlay（非空）和生成图例；`eco_stage` 为 144×60=8640 数组、7 条图例；种族图例三族合计 500；职业 9 条；户 3 档；切换/缓存/图例更新前后 `to_save_dict()` 字节签名不变。审查未见 `h2` 修改 sim 状态。
4. **H3**：选中居民自动打开个体页；`person/region/overview/causes` 四页 `tick` 刷新成功；人口 = 500，区域生态字段存在，因果/事件可读；页签切换/刷新后签名不变；H3 打开时隐藏的旧卡片/工具按钮 `_button_at` 返回空。
5. **A7**：F9/`_toggle_a7` 打开；模态拦截 H3/模式/顶栏按钮；0.5s 后曲线已采样；单步 1/30s 精确推进 `SIM_STEP`，单步 1s 约 +1.0s 并保持暂停；8× 设置运行速度、暂停按钮可重新暂停；12 系统含 Eco/Pop，`get_seed()`/`get_speed()`读取正常；导出 v4 JSON 产生 1 个新文件，源 sim 签名不变，导出内容含 `ecology`/`population` 且不含 UI 状态键；导出后关闭 A7。
6. **J1**：三族/六群系/鱼/羊/九职业纹理全部加载；缺失纹理的 `_load_optional_texture` 返回 `null` 不崩溃；切回 legacy 后存档不含 UI 状态。
7. **A7 观测与时间控制边界**：H2/H3 的读取、A7 的曲线/导出不改变 sim 签名；A7 的暂停/倍速/单步按设计推进或暂停 sim（`_debug_step` 调用既有 `sim.step_once`），不调用 Eco/Pop 的数据动作门面、不写游戏存档文件。报告第 22 行把“H2/H3/A7 只读……不写 sim”合并表述为全只读，措辞不精确（见 §7）。

## 6. 源码审查结论

- **入口** `scripts/main.gd`：`_toggle_world_mode()` 显式启用 Eco+Pop，配置 `race_mix`，失败时提示且不假定已进入大世界；`_after_world_switch`/`reset_game` 重置 H3/A7/模式菜单、H2/Panels 缓存，保留 H3 默认打开策略；切回 legacy 清理模式/缓存。现有输入模态（A7/模式菜单/H3）对底层按钮做了过滤；未见绕过大世界模式控制或把 UI 状态写入 sim 的路径。
- **H2** `scripts/ui/observer_h2.gd`：颜色回调只用本模块缓存；Eco 数组 1s TTL、人员派生 1s TTL（`terrain_rev` + 时间）；`register_mode` 更新图例后失效 overlay 缓存；无写入 sim 或 save。生态地图数据、种族/职业/户计数全部来自只读数据/字段。
- **H3/A7** `scripts/ui/observer_panels.gd`：H3 只读 `population_*`/`ecology_*` 与公开只读字段；刷新只在 H3 打开时按 500ms/变化触发；A7 系统/事件/导出为只读，导出仅写 `user://observer_debug/` 快照，不写游戏存档；A7 的 `step_once` 是调试时间控制的预期写入（见 §7），其余无 sim 状态改写。
- **J1**：`assets/j1/**` 只新增，既有 asset 不改；`main.gd` 的读取有缺失回退；`tools/_j1_assets.py` 仅写 `assets/j1/**` 与临时构建目录（脚本注释/源码），不改既有资产；实际未运行生成器（不必要）。
- **测试保护**：新旧测试均被独立执行；未发现跳过/弱化只读、标准验收或性能断言。报告 1287 项与实际独立 1287 项一致。

## 7. 发现（无 Blocker/Major；Minor 不阻塞本次功能通过）

| ID | 严重度 | 发现与证据 | 影响/建议 |
| --- | --- | --- | --- |
| **R2-OBS-1** | Minor（文档/提交卫生） | `git diff --check 80e0b2a HEAD` 实际退出码 2：20 个 `assets/j1/**/*_sheet.json` 共 800 条 `trailing whitespace`（每个 JSON 是 CRLF；如 `human_sheet.json` 有 20 个 CR/LF）。docs/27 §10 第 180 行写“`git diff --check` 通过”，该说法只对工作树成立，对审核提交范围不成立。JSON 是 Aseprite 导出元数据，运行时只读 PNG；不影响 H2/H3/A7/J1 功能。 | 在完整 R2/R3 前修正报告措辞并把 20 个 JSON 规范为 LF（或明确 `.gitattributes` 对生成 JSON 的 whitespace/CR 规则）；否则 docs/25 §10.4 的 `git diff --check` 清单项仍为未通过。 |
| **R2-OBS-2** | Minor（A7 显示） | A7 导出提示的“字节数”用 `text.length()`（字符数）计算（`observer_panels.gd:960/969`），不是 UTF-8 字节数。独立探针：`reported=2,958,304`，实际 UTF-8 文件 `2,984,294` 字节。导出 JSON 文件本身可生成、可读取、v4 且不改 sim；仅提示数字偏小。 | 改为 `text.to_utf8_buffer().size()` 或文件长度；非阻塞，但 A7 验收时显示值应准确。 |
| **R2-OBS-3** | Minor（工作树卫生） | 审核时 `p1/observer` 工作树有 3 个未跟踪 `.uid`：`scripts/ui/observer_h2.gd.uid`、`scripts/ui/observer_panels.gd.uid`、`tests/test_ui_observer2.gd.uid`（09:01 生成，来自编辑器/导入，不在 `399d8ad` 中）。报告第 181 行已说明可后续提交。 | 完整 R2/合并前由 p1-observer 提交这些 `.uid`（与 R1 的 N1 处理一致）或清除；否则工作树不干净、合并后可能再次出现缺 UID 警告。 |
| **R2-OBS-4** | Minor（文档措辞） | docs/27 §1 第 22 行概括“H2/H3/A7 只读 … 不写 sim/save”；但 A7 的时间控制（暂停/倍速/单步）按设计推进 sim，`main.gd` `_debug_step()` 调用 `sim.step_once()`，独立探针确认单步会改变 sim_time/存档签名。H2/H3 的观察读取与 A7 的曲线/导出确实不改 sim、不写游戏存档。 | 报告改为“H2/H3 观察只读；A7 观察/导出只读，时间控制按设计推进 sim；均不调用 Eco/Pop 数据动作门面、不写游戏存档”。不是功能缺陷，避免把调试单步误读为违反只读保证。 |

## 8. 未做与后续门

- **未跑 2 年长跑**：按用户本轮选择（方案 2）明确排除；本轮没有启动 `longrun_population.gd`。因此 docs/25 §10.4 的 R2 必选长跑项未验，**完整 R2 综合不关闭**。报告自测 1287/0 的 benchmark/回归数字已独立复现，但长跑仍待补。
- **R3 未开始**：R3 需 docs/11 §3.3 全项、最终 2 年长跑、UI/性能、R3 条件（docs/22 §4/§6）；本记录不创建 `p1` tag、不合并 `main`。
- 若用户后续选择“在方案 2 基础上补长跑”，需在最终审核基线（建议先修 R2-OBS-1/3）独立运行 200 日/500 人/6 区/5Hz/3 势力长跑，并确认年末人口/三族/死因/账本与不变量；通过后 R2 可闭环并进入 R3。

## 9. 工件与洁净度

- 审核临时探针 `tests/_review_probe_observer.gd`（及可能的 `.uid`）已删除；未修改任何实现代码、测试、数据或资产。审核仅新增本记录并同步状态文档。
- 测试/基准日志保存在工作区外 `D:\creative\tmp\p1-observer-r2-review`，未入库。
- 审阅了现有 `captures/p1-*.png`、`big-*.png`（gitignored）的 8 张关键截图；UI 测试/基准运行生成/覆盖的 captures 仍按 `.gitignore` 不入库。
- 当前遗留未跟踪 `.uid` 见 R2-OBS-3；其余状态见回复与提交记录。
