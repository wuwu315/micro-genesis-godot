# P1-Observer H1/H2 审核记录（R1）v1.0

> 日期：2026-12-30 ｜ 审核对象：`p1/observer`（代码 `3dec501` + 报告 `9ad4f71`） ｜ **结论：通过（R1）**
> 审核人：Lead（由审核会话执行） ｜ 依据：[P1 总任务](11-p1-brief.md)、[P1-Observer 工作文档](12-p1-observer-brief.md)、[P1-Observer 报告](15-p1-observer-report.md)、[审核会话工作文档](10-review-session-brief.md)

## 1. 范围与对象

- 分支：`p1/observer`（基线 `622cf92`，含 `p0-data` 验收 + P1 文档）；代码提交 `3dec501`（`[H1/H2] big-world observer UI`）；报告/README 提交 `9ad4f71`；审核时 HEAD `9ad4f71`，工作树干净。
- 本次审核范围：**H1（大世界入口 + 镜头/缩放/小地图/区域切换）与 H2 基础地图模式（地形/资源/群系/人口/势力）**；H3、A7、J1 尚未开始，不在 R1 范围（报告 §1/§10 已如实声明）。
- 变更文件（`git diff 622cf92..9ad4f71 --name-status`）：`README.md`、`docs/README.md`、`docs/15-p1-observer-report.md`（新增）、`scripts/main.gd`、`scripts/ui/observer_ui.gd`（新增）、`tests/test_ui_big.gd`（新增）、`tests/bench_ui.gd`（新增）。代码提交 `3dec501`：4 个文件、+1619/−207。
- 受保护路径 diff 为空：`scripts/sim/**`、`data/**`、`scenes/**`、`project.godot`、`assets/**`、`tools/**`、`docs/00`–`docs/14`、旧测试 `tests/test_ui.gd`/`test_sim.gd`/`test_core.gd`/`test_world.gd`/`test_faction.gd`/`test_data.gd`。未发现 P1 生态/个体行为或 P2 势力行为。
- `git diff --check` 通过；无未跟踪 `.uid`/生成物；新增脚本未跟踪 `.uid`（见 R1-N1）。

## 2. 验证

### 2.1 全量回归（审核会话独立复跑）

环境：2026-12-30，Windows，Godot 4.7.2-stable，`APPDATA=D:\creative\tmp\godot_appdata`，NVIDIA RTX 4060 Laptop / i7-12650H。

| suite | 结果 | 耗时 |
| --- | --- | --- |
| `tests/test_sim.gd`（headless） | **206/0** | 44.8s |
| `tests/test_core.gd`（headless） | **131/0** | 12.0s |
| `tests/test_world.gd`（headless） | **97/0** | 9.9s |
| `tests/test_faction.gd`（headless） | **137/0** | 9.9s |
| `tests/test_data.gd`（headless） | **63/0** | 0.8s |
| `tests/test_ui.gd`（窗口，`--quit-after 30000`） | **126/0** | 18.3s |
| `tests/test_ui_big.gd`（窗口，`--quit-after 30000`） | **51/0** | 8.6s |
| **合计** | **811/0** | — |

- 与报告 760/0 保持 + 新增 51 项一致；旧测试文件零改动、断言未跳过；`test_ui_big` 真实鼠标/滚轮/右键拖动/键盘事件运行通过，无 SCRIPT ERROR。

### 2.2 独立探针（20/20 通过）

审核会话临时 `tests/_review_probe_obs.gd`（运行后已删除脚本及 `.uid`）：

- **ObserverUI 观察层**：`begin_big` → active、整图 1/3 缩放、terrain、未选区域；世界 2880×1200 且整图视野覆盖全图；五种内置模式均可切换并产出叠加层/图例；小地图纹理 144×60、坐标往返误差 < 4 世界像素；连续 `center_on_region`/`zoom_at`/`pan_screen`/`pan_world`/`center_on_world`/`fit_world`/模式切换/`cycle_mode`/`get_overlay`/`get_minimap`/`legend_entries` 后，`to_save_dict()` 与操作前**逐字节一致**（只读/不入档）。
- **H2 扩展点**：`register_mode("eco_test", ...)` 后 `mode_defs` 增加、`set_mode` 可切换、叠加层经 callable 构建 144×60 纹理与图例，且仍不改变 sim 状态；`register_mode` 扩展路径可用。
- **主场景**：默认 legacy 48×30/3 人、Observer 未启用、入口按钮存在、legacy 下模式/区域按钮无效；切换大世界后 144×60/6 区/500 人、镜头整图；随后区域切换/缩放/平移/模式切换并渲染 2 帧后 sim 存档状态逐字节不变；500 人仍存活；在大世界中 `reset_game(false)` 重新生成 6 区/500 人并重置镜头/模式；切回 legacy 恢复 48×30/3 人、Observer 关闭、模式/区域按钮失效；legacy 地形纹理正常创建。

### 2.3 性能

- **UI 渲染基准**（`bench_ui.gd --frames=180 --seed=20261229`，1440×900，关闭 VSync，RTX 4060 Laptop，审核会话复跑）：

  | 场景 | mean ms | p95 ms | max ms | FPS |
  | --- | --- | --- | --- | --- |
  | legacy（paused） | 8.35 | 9.93 | 16.45 | 119.8 |
  | 大世界整图 1/3×（paused） | 10.53 | 11.65 | 17.02 | 95.0 |
  | 大世界整图 1/3×（paused，重复） | 10.26 | 11.41 | 18.34 | 97.5 |
  | 大世界整图 1/3×（running 1×） | 10.88 | 12.83 | 18.12 | 91.9 |
  | 大世界区域 1×（paused） | 8.99 | 9.66 | 11.38 | 111.2 |
  | 大世界区域 1.5×（paused） | 8.00 | 8.53 | 10.47 | 125.1 |
  | 资源模式（区域 1×，paused） | 9.20 | 9.97 | 12.79 | 108.7 |
  | 人口模式（区域 1×，paused） | 9.08 | 9.66 | 12.00 | 110.2 |
  | 群系模式（区域 1×，paused） | 9.08 | 9.68 | 11.70 | 110.1 |
  | 大世界区域 1×（running 1×） | 9.50 | 11.43 | 16.16 | 105.3 |
  | legacy（切回后，paused） | 7.59 | 8.04 | 11.83 | 131.7 |

  所有场景 **≥ 91.9 FPS**，满足 60 FPS 目标；与报告 96–136 FPS 的差异在机器/时段波动内。整图 LOD 生效（整图约 10ms；区域视角完整细节）。
- **模拟基准**（`bench_world.gd --seconds=60 --population=500 --seed=20261229 --hz=5`）：worldgen 476.0ms；`steps_stable=1790`；**mean 1.4952ms、p50 0.6840ms、p95 5.5170ms、max 68.5850ms**；`budget: mean_ms_budget=8.0 PASS`；`alive=500`；`path_calls=5928`；内存增量 14.55MB。sim 代码零改动，与 P0-Data 验收基线一致，无回归。

### 2.4 画面与 legacy 保持

- `test_ui_big` 生成 9 张截图（`captures/big-*.png`，gitignore）；审核会话目视检查 overview / region / resources / faction / legacy-before：6 区/144×60 可见、区域标签与人口 84/84/83/83/83/83、小地图与视口框、5 种模式按钮与图例、大世界顶栏入口按钮；legacy 画面与交互保持（仅新增「大世界」入口按钮）。
- **legacy 视觉回归交叉验证**：审核会话在临时 worktree 于基线 `622cf92` 运行 `-- --capture --out=...`，与当前 `3dec501` 的 capture 对比：差异除顶部「大世界」按钮外，仅剩既有的 `--capture` 不确定性（水面动画帧、`_capture_prepare_day` 选中居民在两次运行间可不同——该现象在基线与当前上均复现，属既有 capture 行为，不是本次回归）；`preview-night`/`preview-build` 未发现结构性差异；根 `preview-*.png` 未改（按 brief 须 Lead 同意后另行更新）。
- 代码阅读：世界层绘制经 `WorldClip`/`WorldPaint` 子节点裁剪，变换 `-cam_pos*zoom`；地形基底按 `sim.cols/rows` 重建；房屋/建筑/居民按可见世界矩形过滤；`zoom<0.6` 启用 LOD（跳过逐格动态细节，模式叠加层仍绘制）；叠加层缓存按 `terrain_rev`/尺寸/模式签名，动态模式每 500ms、小地图每 800ms 最多重建一次；输入映射统一经 `screen_to_world`/`_tile_from_canvas_local`（`sim.cols/rows` 钳制）。
- 只读/存档：`scripts/sim/**`、`scripts/sim/save.gd` 零改动；UI 状态仅在 `main._observer`（镜头/缩放/模式/选中区域），`to_save_dict()` 不含这些字段；界面通过 `sim.configure_big_world/configure_world_mode` 切换世界（属于入口行为），不写其他模拟状态。

## 3. 发现

| ID | 严重度 | 位置 | 问题/复现 | 期望/影响 | 修复要求/测试 |
| --- | --- | --- | --- | --- | --- |
| R1-N1 | Minor | `scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` | 新增 3 个脚本无 `.uid`，而仓库既有脚本（含 `scripts/main.gd`）均跟踪 `.uid`；`--script` 运行不生成 | 编辑器打开项目后会出现未跟踪 `.uid`；不影响运行/测试 | 建议在下次提交随脚本补 `.uid`（或明确忽略策略）；非阻塞 |
| R1-N2 | Minor | `docs/15` §6/§8 | 报告称 `preview-day.png` 与根预览“唯一差异是入口按钮”；实测根预览较旧且 `--capture` 的选中居民/水面动画本身在两次运行间会变（基线与当前均如此），因此该表述过强 | 文档精确性；不影响功能/验收 | 建议改为“除入口按钮外，仅存在既有 capture 的动画/选中波动；根预览按 brief 未更新” |
| R1-N3 | Non-blocking（UX/文档） | `scripts/main.gd` `_toggle_world_mode()`；`docs/15` §3 | 点击「大世界/小世界」/F2 会通过 `configure_big_world`/`configure_world_mode` **重新生成世界**，当前世界的模拟进度被替换且无二次确认；报告只写“清空选择/工具/播放状态、镜头重置” | 玩家可能误触丢失进度 | 建议后续 UI 打磨加确认/提示，并在报告/README 明确“切换会重建世界”；本阶段作为已知行为接受 |
| R1-N4 | Non-blocking | `tests/test_ui_big.gd` | 自动化未覆盖 `-- --big` 启动参数、`F2`、`+`/`-`、方向键/WASD 平移与中键拖动（报告中已列，属代码路径/手动） | 无证据显示缺陷；覆盖不完整 | 建议 R2 补最小用例；不阻塞 R1 |
| R1-N5 | Non-blocking | `scripts/ui/observer_ui.gd` `get_overlay()` | `if mode == "terrain": dynamic = true` 位于 `mode == "terrain"` 提前 return 之后，为死代码；`register_mode` 允许注册与内置模式同名的 id（内置 match 分支优先） | 纯代码卫生/扩展防呆 | 后续清理/校验；不影响当前行为 |
| R1-N6 | Non-blocking | 范围 | H3（观察台/因果链/区域面板）、A7、J1 未开始；H2 的生态/职业/家庭模式待 Eco/Pop 数据；`register_mode()` 扩展点已由独立探针验证 | R1 只验收 H1/H2 首个可读大世界 | H3/A7/J1 与 Eco/Pop 数据在 R2/R3 继续；不阻塞 R1 |

**无 Blocker / Major open 项。**

## 4. 结论

**通过（R1）——P1-Observer 的 H1/H2 首个可读大世界交付验收通过。** 对照 [docs/12 §6](12-p1-observer-brief.md) 的 R1 目标与 [docs/11 §7](11-p1-brief.md) P1-M1：

1. **H1**：可进入 6 区/144×60/500 人大世界；镜头平移/缩放（光标锚点）/小地图/区域切换/区域标签可用；悬停与点击映射随缩放平移正确；legacy 默认 48×30 与 126 UI 回归保持。
2. **H2**：地形/资源/群系/人口/势力五种模式 + 图例可用；只读 sim、UI 状态不入档（独立探针逐字节验证）；`register_mode()` 扩展点可用。
3. **回归**：760/0 保持 + `test_ui_big` 51/0 = **811/0**；`bench_world` PASS（mean 1.4952ms）；UI 渲染 ≥ 91.9 FPS（60 FPS 目标满足）。
4. **范围/文档**：受保护路径零改动；`git diff --check` 通过；工作树干净；报告/README 状态已记录待 R1并需随本次更新为通过。

**通过后动作**：本记录入库；更新 `docs/15` 评审行、`docs/README`、根 `README`、`docs/01`、`docs/10`、`docs/11`、`docs/12` 状态；创建阶段检查点 tag **`p1-observer-r1`**（指向最终审核/状态提交；**不是最终 `p1` tag**；`p1` 仅在 R3 P1 最终验收后创建）。H1/H2 可用；P1-Eco/Pop 继续并行；Observer 继续 H3/A7/J1；R2 待 Eco/Pop 首批交付后审核。**合入集成分支/main 由 Lead/P1-Integration 按 docs/11 §6 安排，本次审核不合并分支。**

## 5. 后续审核队列

| 审核 | 触发 | 重点 | 状态 |
| --- | --- | --- | --- |
| **R1 P1-Observer H1/H2** | `p1/observer` 报告 `9ad4f71` | H1/H2、811/0、UI 性能、范围/只读 | **已完成（2026-12-30 通过）**；本文件 |
| R2 P1 生态/个体首批（Eco C1/C2 + Pop D1 + Observer H3 壳等） | Eco/Pop 首批交付 + 报告 | 资源账本/需求健康、H3 只读、回归/性能 | 待交付 |
| R3 P1 最终验收 | P1 全部交付 | docs/11 §3.3 全项、2 年长跑、`p1` tag | 未开始 |
