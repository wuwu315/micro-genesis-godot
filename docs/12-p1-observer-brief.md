# P1-Observer 工作文档（H1/H2/H3/A7/J1）v0.1

> 日期：2026-12-30 ｜ 状态：**H1/H2 已通过 R1（2026-12-30，见 [docs/16](16-p1-observer-review.md)）并已合入集成分支 `p1/integration`（合并提交 `77ce3a9`）；集成交付审核通过（PASS，docs/26）；**P1-Observer 第二轮必要审核通过（docs/28）；最终基线 `4100092` 的 R2 综合通过（PASS，[docs/29](29-p1-r2-final-review.md)：四项 Minor 关闭、全量 1288/0、2 年长跑 96/0）**；**R3 最终验收通过（[docs/30](30-p1-r3-final-review.md)）；`p1` tag 已创建、P2 可启动**。**P1 已发布到 `main`（[docs/31](31-p1-release.md)；GitHub 默认分支展示 P1）；P2 可启动、尚未开始。**集成交接见 [docs/24](24-p1-lead-report.md)、只读接口与 `register_mode` 速查见 [docs/25](25-p1-interface-contract.md)
> 任务 ID：**H1、H2、H3、A7、J1**（P1-Observer 工作流）  
> 总任务：[P1 总任务文档](11-p1-brief.md) ｜ 依据：[设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md) ｜ [P0-World 报告](06-p0-world-report.md) ｜ [P0-Data 报告](08-p0-data-report.md) ｜ [审核会话文档](10-review-session-brief.md)

## 1. 一句话目标

让 6 区/144×60 的大世界与 500 个真实个体**可见、可读、可操作**：镜头/缩放/小地图/区域切换（H1）、地图模式（H2）、观察台/因果链/区域面板（H3）、调试工具（A7）、P1 最小资产（J1）；**不写模拟行为**，不把 UI 状态写进 `sim`/存档。

## 2. 启动条件与边界

- **H1/H2/H3/A7/J1 现在可开始**：从 `p0/data` HEAD（基线 `p0-data` = `b90f846`；含 P0-Core/World/Data）建 `p1/observer`；`main.gd` 目前按 `Sim.COLS/ROWS`（48×30）绘制 legacy；大世界通过 `sim.configure_big_world({...})` 生成（6 区/144×60/500 人）；`sim.cols/rows`、`world_mode`、`regions`、`biome_map`、`world_generation_summary()` 已由 P0-World 提供；F1/E1 已由 P0-Data 验收（`p0-data` tag），H3 可直接读取 `faction_stats/settlement_stats/region_owner` 等。
- **H3 数据后续**：F1/E1 已可用；H3 的生态/个体/职业/家庭数据随 Eco/Pop 交付接入（接口先约定）；H3 先做只读壳/既有数据，不等待。
- **不做**：P1 的生态/个体/职业/种族行为（Eco/Pop）；P2 势力 AI/外交/战争/科技/事件/编年史/文化；不新增玩法规则；不改 `sim` 模拟数据（只读/调用）；不把 UI 选择/镜头/地图模式写入存档。
- **默认 legacy 保护**：v1 48×30 画面/交互/预览/126 UI 测试保持；大世界为新增模式/入口，不破坏 legacy 默认。

## 3. 必要工作文件

### 3.1 必读

| 文件 | 用途 |
| --- | --- |
| [docs/00-design-outline.md](00-design-outline.md) | 玩家中立上帝/观察者、H1–H3 可读性、P1 验收；不做 P2 |
| [docs/01-task-framework.md](01-task-framework.md) | H1/H2/H3/A7/J1 的定义/依赖/P1 出口 |
| [docs/03-p0-core-interface-contract.md](03-p0-core-interface-contract.md) | 调度/存档/RNG/事件/门面；F1/E1 §13；H3 不写 sim；P1 新约定走接口 |
| [docs/06-p0-world-report.md](06-p0-world-report.md) | 区域/群系/世界模式/500 夹具/空间/基准；`configure_big_world` API；大世界无 UI 的现状 |
| [docs/08-p0-data-report.md](08-p0-data-report.md)、[docs/09-p0-data-review.md](09-p0-data-review.md) | F1/E1 字段/API/已知限制；H3 读 F1 的前置（已验收） |
| [docs/10-review-session-brief.md](10-review-session-brief.md) | 审核/证据/验收流程（R1–R3） |
| [docs/11-p1-brief.md](11-p1-brief.md)、[docs/12-p1-observer-brief.md](12-p1-observer-brief.md) | P1 总纲/本文件 |
| `scripts/main.gd`、`scripts/sim/*.gd` | 现有 UI/世界绘制与读取接口；`main.gd` 是 P1-Observer 主要写入区；sim 只读 |
| `tests/test_ui.gd`、`tests/test_world.gd`、`bench_world.gd` | 126 UI 回归/大世界夹具/基准；UI 测试窗口模式 `--quit-after 12000` |
| `README.md`、`assets/**`、`tools/**` | v1 视觉/资产/预览基线；J1 最小资产沿用 Aseprite 管线；不改既有预览除非 Lead 同意 |

### 3.2 产出/写范围

- **P1-Observer 拥有**：`scripts/main.gd`、新 UI/绘制模块（如 `scripts/ui/**` 或 `scripts/observer/**`）、`tests/test_ui*.gd`/新 UI 测试、J1 最小资产（`assets/**` 新增/最小改动）、A7 调试 UI/工具（新文件）、H1/H2/H3 相关文档。
- **不改**：`scripts/sim/faction.gd`/`races.json`/生态/个体模块（Eco/Pop 的写范围）；`save.gd` 存档模式（UI 状态不入档）；P0 旧测试断言；`docs/00`–`docs/10`（review/状态由审核/Lead 维护）。
- **接口需求**：H1/H2 需要 `sim.configure_big_world`、`cols/rows`、`regions`、`biome_map`、`world_generation_summary`、`spatial_*`（已有）；H3 需要 F1 `faction_stats/settlement_stats/region_owner` + Eco/Pop 只读数据（后到）；如需新门面/字段，写入报告/契约请求，经 Lead/P1-Integration 协调，不静默改 sim。

## 4. 工作须知

### 4.1 环境/命令

- 项目 `D:\creative\micro-genesis-godot`；Godot `D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`；`APPDATA=D:\creative\tmp\godot_appdata`（存档测试/基准）；不引入外部包/联网；不升级 Godot。
- 回归：`test_sim` 206、`test_core` 131、`test_world` 97、P0-Data 验收后的 Faction/Data、`test_ui` 126（窗口模式 `--quit-after 12000`）；P1 新 UI 测试；`bench_world` 500 人（比较前后）；可加 UI 渲染 FPS/帧时间测量。
- 截图/预览：测试截图到 `captures/`（忽略）；根 `preview-*.png` 如需更新，Lead 同意后由指定角色生成；大世界新预览可选（P1 H1 后）。
- 不请求审批/不传 `sandbox_permissions`；不杀用户已开的 Godot 编辑器；清理自己启动的进程/临时文件/生成物；不得覆盖 v1 预览/资产。

### 4.2 实施要点/约束

- **入口**：H1 必须提供玩家可见/可进入大世界的方式（如主菜单/新游戏选项/启动开关/UI 模式按钮），默认仍 legacy；大世界创建 `sim.configure_big_world({...})`（seed/population 500/6 区），并说明如何切回 legacy；测试/截图覆盖两种模式；不改变 `Sim.new()` 默认。
- **H1 镜头/缩放/小地图/区域切换**：144×60 世界（2880×1200 px@20）在 960×600 画布中平移/缩放；小地图；区域高亮/切换；选中/悬停/点击映射随缩放平移正确；居民/建筑/矿点/资源/山地等绘制在大世界下正确；性能（500 人/6 区/分层绘制）；不破坏 legacy 镜头。
- **H2 地图模式**：地形/资源/生态/人口/职业等叠加层（P1 可先用 P0 数据：biome/terrain/资源/人口；Eco/Pop 数据到位后接入）；图例/切换/可读性；不改变模拟；性能（避免每帧全量重建）；地图模式状态不入档。
- **H3 观察台/因果链/区域面板**：个体生命史/需求/工作/家庭；区域生态/资源账本；人口/职业/家庭；因果提示（如“食物不足←浆果下降←森林退化/季节/采集压力”）；数据来自只读 API/日志/最小因果记录；**不做 G3 完整编年史/事件系统**；可先做只读壳并接 F1，Eco/Pop 数据到位后接入；若需 Pop/Eco 提供最小 cause/事件字段，走接口契约，不自造模拟。
- **A7 调试/开发工具**：时间加速/单步、系统开关/频率、状态导出、事件/队列查看、生态/人口图表；面向开发/审核，不替代正式 H3；不写入存档；不破坏正常 UI/测试；可先做基本 HUD/快捷键/控制台工具。
- **J1 最小资产**：三族可辨标识（当前红/紫/绿数据色；P1 最小头像/图标/材质/着色）、新群系/动物/必要建筑的 P1 最小视觉；沿用 Aseprite 导出；优先可读性，不做大美术/动画集；缺省不崩溃；不改已有 v1 资产外观。
- **不写模拟**：H1–H3 只读 `sim`；发现数据/门面缺口→报告/接口请求；不把 H3 需要的逻辑塞进 `main.gd`。
- **兼容**：v1 48×30 UI/菜单/预览/测试保持；大世界新增入口/模式默认不替换 legacy；`Sim.COLS/ROWS` 常量仍 48/30，使用 `sim.cols/rows` 实例尺寸；不可用常量硬编码大世界。
- **契约**：P1 接口契约（docs/15 建议）中 Observer 的只读 API/因果/保存约定由 P1-Integration 协调；F1/E1 已验收可用。

### 4.3 协作/升级

- **H1/H2 先行**；H3 可接 F1（P0-Data 已验收），Eco/Pop 数据后到；A7/J1 按 H1 进度；Eco/Pop 并行时，需要它们的只读数据/因果字段先约定接口。
- **必须升级 Lead/P1-Integration**：需要新增/改 `sim` 公共门面或 save 字段；需要改 F1/E1/Eco/Pop 数据；大世界入口/默认模式变化；UI/资产范围扩大；性能预算超；接口冲突。
- **可自行决定**：UI 布局/交互细节（在现有视觉语言内）、镜头/缩放实现、地图模式绘制、H3 只读面板组织、J1 最小资产清单、测试组织。
- **上下文**：以 docs/11+12+接口契约为准；每检查点写报告/提交；不依赖聊天记录。

## 5. 范围与交付

| ID | 交付 | 验收要点 |
| --- | --- | --- |
| H1 | 大世界入口 + 镜头/缩放/小地图/区域切换 | 6 区/144×60/500 人可见；平移/缩放/选择/悬停正确；小地图；区域切换；legacy 保持；性能；UI 测试/截图 |
| H2 | 地图模式（地形/资源/生态/人口/职业等） | 模式切换/图例；数据只读；可在 500 人/6 区下使用；扩展接口给 Eco/Pop；不写 sim；性能 |
| H3 | 观察台/因果链/区域面板 | 个体生命史/需求/工作/家庭；区域生态/资源账本；人口/职业；基础因果提示；接 F1/P1 数据（Eco/Pop 后到）；只读；无 G3 |
| A7 | 调试/开发工具 | 时间/单步/系统开关/状态导出/事件查看/图表；不破坏正常流程；不写入存档；可供审核/调试 |
| J1 | 最小资产集 | 三族/新群系/动物/必要建筑的最小可辨视觉；缺省不崩；沿用 Aseprite 管线；不覆盖 v1 资产 |

**非范围**：P1 生态/个体/职业/种族行为（Eco/Pop）；P2 势力/外交/战争/科技/事件/编年史/文化；新科技/时代；完整美术重做/音效/本地化/打包；不做 P1 模拟规则。

## 6. 目标/验收与测试

- **R1（Observer 首个可读大世界）**：H1 可进入 6 区世界、看到 500 人/6 区/资源/群系；镜头/缩放/小地图/区域切换可用；legacy UI 126 与 P0 回归通过；UI 截图/测试；60 FPS 目标。
- **R2/R3**：H2 地图模式、H3 观察台/因果链、A7、J1；500 人/6 区/生态/个体数据读取；性能；P1 最终验收。
- **测试**：UI 真实输入测试（legacy 126 + 大世界 H1/H2/H3 新测试）；视图/坐标映射/缩放/点击/悬停；地图模式渲染；H3 数据只读；R1/R2/R3 性能；`bench_world` 对比；旧测试不改断言；无 SCRIPT ERROR；`git diff --check`。
- **性能**：H1/H2 在 500 人/6 区下尽量 60 FPS；模拟基准不因 UI 变慢（UI 不改 sim）；若超预算，先优化绘制（缓存/分层/视野裁剪），不降个体模拟存在性。
- **不写入存档**：镜头/缩放/地图模式/选中/面板状态不属于 `to_save_dict`；不要改 `save.gd` 为 UI 状态；I3 由 Integration。

## 7. 检查点

| 检查点 | 内容 | 证据 |
| --- | --- | --- |
| M0 | 读文档/基线；建 `p1/observer`（从 `p0/data`）；列接口/入口/资产/测试计划；H1 原型 | 206+131+97+137+63+126 绿；计划/缺口 |
| M1 | H1：大世界入口 + 镜头/缩放/小地图/区域切换；legacy 回归 | UI 测试/截图；legacy 126；性能 |
| M2 | H2 基础地图模式（P0 数据）；H3 只读壳接 F1；A7 基本工具 | 新 UI 测试/截图；性能；全量回归 |
| M3 | J1 最小资产；H2 接 Eco/Pop 数据；H3 接 P1 数据/因果；R1/R2 审核 | 截图；只读/性能；审核 |
| M4 | 收尾/全量回归/性能/报告/交接；R3 | 报告；旧测试+新测试；审核 |

## 8. 报告/交接（模板要点）

报告路径由 Lead 分配（建议 `docs/15-p1-observer-report.md`）；至少：范围/commit/分支；H1/H2/H3/A7/J1 实现；入口/模式/交互；只读 API/新接口请求；测试/截图/性能（500 人/6 区/60 FPS）；legacy 回归；J1 资产清单；范围/git 审查；风险/开放问题；给 H3/Eco/Pop/P1-Integration 的交接；审核结论。

**开工前检查**：读 docs/03/06/08/09/10/11/12；确认 `p0-data` 基线/`p0/data` HEAD；确认接口缺口（H3 接 F1、Eco/Pop 后到数据）；建分支；列 H1 入口/镜头/缩放方案与测试计划；先跑基线。
