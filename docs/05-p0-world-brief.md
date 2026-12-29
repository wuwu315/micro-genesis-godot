# P0-World 任务文档（工作须知、必要文件、范围与目标）v0.1

> 日期：2026-12-29 ｜ 状态：**已执行并完成，P0-World 已通过 Lead 验收（2026-12-29）**；交付报告见 [docs/06](06-p0-world-report.md)  
> 任务 ID：**A5、A6、B1、B3、I2**  
> 前置：Lead 评审通过 [接口契约 v0.2](03-p0-core-interface-contract.md) 与 [P0-Core 报告 v1.0](04-p0-core-report.md)；`p0-core` tag 已验收。  
> 依据：[设计纲要 v0.2](00-design-outline.md) ｜ [任务框架 v0.2](01-task-framework.md) ｜ [P0-Core 任务文档](02-p0-core-brief.md)  
> 目标读者：**P0-World 实现会话**；Lead/集成、P0-Data、P1 可只读参考边界。

## 1. 一句话任务

在 P0-Core 的地基上，把“48×30 单屏 + 单聚落”升级为**一张大地图分 6 区（约 144×60）+ 500 个全图个体全部真实模拟 + 群系/资源约束 + 分层寻路 + 可复现的性能预算**；让 P1 的生态、个体、镜头/观察台可以直接接在世界层上。

**P0-World 不做 P1/P2 玩法**：不实现生态循环/土壤/季节/动物、不实现出生/成长/职业、不做三族差异行为、不做势力/外交、不做新 UI/镜头、不做新资产/内容。P0-World 只做一个**能用、能跑 500 人、能测量、能存档**的世界层。

## 2. 启动条件（必须先确认）

### 2.0 P0-Core 已交付的实际基础（2026-12-29）

> 以下来自 `p0/core` 分支与 `docs/04`；P0-World 的接口以 [docs/03 v0.2](03-p0-core-interface-contract.md) 为准，不要凭本摘要猜 API。

- **Git**：`p0-core` tag = `bee3c52`（P0-Core 最终提交）；基线 `v1-baseline`（`e9dde08`）；检查点 `p0-m1-modules`…`p0-m6-final`；`main` 仍是 v1 基线、未合并。`p0/core` 分支在 P0-Core 提交之后只增加了 P0-World 文档（05/06 等）。P0-World 从 **Lead 指定的、包含 05/06 文档的 `p0/core` HEAD（或 Lead 验收后指定的 commit）** 建 `p0/world`；不要从旧 `v1-baseline` 或缺少 05/06 的旧 tag 开工。
- **模块**：`scripts/sim.gd` 从 3187 行缩为约 1066 行门面/状态；领域拆到 `scripts/sim/`：`constants.gd`、`entities.gd`、`time.gd`、`events.gd`、`hash.gd`、`content_registry.gd`、`world.gd`、`pathfinding.gd`、`technology.gd`、`economy.gd`、`population.gd`、`scheduler.gd`、`rng_streams.gd`、`save.gd`；`main.gd` **零改动**；无 autoload/Node 依赖。
- **数据**：`data/{tech,eras,tools,terrain,buildings,names}.json`（`version:1`，`defs` 模式）；`scripts/sim/content_registry.gd` 加载/校验；`Sim.reload_content()`；`terrain.json`/`buildings.json` 允许额外字段保留（B3 可扩）。
- **调度**：`scripts/sim/scheduler.gd`；`sim.register_system(id, hz, callback, order)`、`get_scheduler()`、`get_systems()`、`set_paused/is_paused`、`set_speed/get_speed`、`step_once`；6 个 core 系统以 `hz=0` 兼容 v1；`hz>0` 定频；`order` 越小越先；同一次 `advance` 内按系统顺序批量执行各自 tick（P0-World 区域系统建议 `region.<id>.<sys>`、order ≥ 200；I2 需注意该交错语义）。
- **RNG/确定性**：`sim.set_seed(base)`、`get_seed()`、`rng_stream(name)`（如 `region.<id>`）、`set_stream_seed`；模拟层禁用全局随机（`test_core` 静态检查）；`sim.rng` 仍是 main 流且兼容 `sim.rng.seed = X`。
- **存档**：`sim.to_save_dict()/load_from_save_dict(doc)`、`save_game(path)/load_game(path)`；`format:"micro-genesis-sim-save"`、`version:1`、`content_schema:1`；精度安全 JSON；涵盖当前 world/time/resources/ids/houses/structures/sites/persons/logs/pending_toasts/rng/scheduler；派生 occupancy 不入档、读档重建。**P0-World 新增区域/世界字段要扩展 `save.gd` 并提升 `VERSION`，同步契约；I3 迁移未实现，旧档策略需 Lead 协调。**
- **测试基线（P0-Core 自检报告，2026-12-29）**：`test_sim` **206/0**（约 43s headless）、`test_ui` **126/0**（窗口；环境慢时约 100–107s）、`test_core` **131/0**（约 12–16s headless）；黄金轨迹（种子 424242 + 固定操作 3600 步）SHA-256 `87123483FD58EF074F36B80459728F151D32BA695B90CD4EC991FF35CE378CF2`，重构前后逐字节一致；900 游戏秒 3 人基准 27000 步最终约 15.57–16.14s（v1 约 15.24–15.36s，约 +2–5%）。P0-World 要把 **206 + 131** 作为每次检查点回归，UI 126 至少在 M2/M5 及任何门面/存档/默认模式改动后跑；黄金轨迹 hash 若可复现也应保持/说明。
- **P0-Core 已知约束**：领域模块为弱类型（通过无类型 `sim` 门面访问），`test_core`/v1/黄金轨迹补足行为保障；调度器同次 advance 内批量执行语义；`VERSION 1` 无迁移；内容 schema 与实际行为解耦（新数据可接受但效果需代码）；事件总线/命令层未实现（仍用 `logs`/`pending_toasts`）；调试工具仅在 P1 A7 完整做。
- **公共门面改动规则**：`scripts/sim.gd` 的公共 API/字段仅 P0-Core 可改；P0-World 需要新增门面方法/字段（区域容器、世界模式等）时，**先把变更请求写入 `docs/06` 第 9 节并交 Lead**，由 Lead 协调 P0-Core 修改或授权 P0-World 修改并单独提交；不得静默改门面。

### 2.1 硬前置

- P0-Core 已完成并验收：`git tag` 存在 `p0-core`，工作树干净，基线 206 模拟 + 126 UI + **131 Core 测试**通过；黄金轨迹/性能说明已读。
- [docs/03-p0-core-interface-contract.md](03-p0-core-interface-contract.md) 已经 Lead 评审，模块边界/扩展点/存档格式可读；[docs/04-p0-core-report.md](04-p0-core-report.md) 已读。
- 阅读 P0-Core 的模块与测试：确认区域/空间/世界生成/数据注册的扩展点；确认存档扩展方式；确认多速率调度接口。
- 从 **包含 05/06 文档的 `p0/core` HEAD（或 Lead 指定 commit）** 建分支：`p0/world`；不要直接改 `p0-core` 的 tag/基线。
- 与 P0-Data 的写入边界无重叠：P0-World 写世界/区域/空间/世界生成/群系数据；P0-Data 写 F1/E1（势力/种族）；如 P0-Data 也在跑，先由 Lead 确认文件/模块不冲突。
- 确认没有其他会话同时在写 `scripts/sim.gd`、`scripts/sim/**` 世界相关模块、`data/**`、`tests/**` 中同名文件。

### 2.2 若前置未满足

- **不要开始写实现代码**，也不要修改 `p0-core`/P0-Core 的契约来“临时补洞”。
- 可做的准备：读文档/源码、列接口缺口、设计世界生成/性能方案、写 `docs/06` 的计划章节；把缺口报告 Lead。
- 接口缺口、P0-Core 未提供的扩展点、必须改 P0-Core 模块/门面的地方：先记录到 `docs/06` 第 9 节/消息给 Lead，由 Lead 协调，不能静默改。

## 3. 交付物（完成的定义）

| # | 交付物 | 说明 |
| --- | --- | --- |
| 1 | 大地图与区域（A5/B1） | 6 区（3×2，每区 48×30，总 144×60）的确定性世界；区域容器/归属/遍历；legacy v1 模式保留 |
| 2 | 全图个体调度（A5） | 500 个个体分布在所有区域；每个个体都持续真实模拟（需求/移动/工作/时间推进），不聚合、不因离屏/非当前区消失；区域不渲染仍 tick |
| 3 | 空间与寻路（A6） | 空间索引（邻域/碰撞/交互）+ 区域邻接图 + 区内 A*/层级寻路；跨区路径；水域不可走、山地 2× 成本；确定性 |
| 4 | 世界生成（B1） | 确定性种子生成 6 区；群系/水系/山脉/森林/草地/资源分布/可居地；区域连通性、出生点、资源初始量校验；可复现种子/测试 |
| 5 | 群系/资源约束数据（B3） | 数据化的群系/地形/资源约束：资源种类/初始分布/可建/可食/可走/移动成本/建筑限制等；接入 P0-Core 内容注册表；预留 P1 生态字段 |
| 6 | 性能预算与压测（I2） | 500 全图个体 + 6 区 + 当前 v1 AI/寻路 + 全图 tick 的 headless 基准；硬件/种子/配置/均值/p95/最坏/内存/寻路统计；预算结论、瓶颈与降级顺序 |
| 7 | 存档扩展 | 区域/世界/个体位置等可存档与读档；大世界 round-trip；与 P0-Core 存档版本兼容/迁移策略写清 |
| 8 | 测试与报告 | 新增世界/区域/空间/生成/性能/存档测试；**206+131+126** 回归；`docs/06-p0-world-report.md`；接口补充/变更请求（Lead 评审后并入 `docs/03`） |

**完成标志**：Lead/集成评审通过；`p0-world` tag；P1 可以直接在 6 区/500 个体世界层上做生态、个体、观察台；v1 仍可玩；没有 P1/P2 玩法/UI/资产越界。

## 4. 工作须知（必须遵守）

### 4.1 环境与命令

- 项目：`D:\creative\micro-genesis-godot`；Windows / PowerShell；Godot：`D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`；不升级 Godot、不引入外部包/联网依赖。
- v1 模拟回归（headless，206）：
  ```powershell
  & 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'
  ```
- P0-Core 新增测试（headless，131；P0-World 每次检查点必跑）：
  ```powershell
  & 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_core.gd'
  ```
- UI 回归（窗口；P0-World 不改 UI，但必须跑）：
  ```powershell
  & 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\creative\micro-genesis-godot' --quit-after 6000 --script 'res://tests/test_ui.gd'
  ```
- 基线参考（P0-Core 报告）：`test_sim` 约 43s、`test_core` 约 12–16s、`test_ui` 环境慢时约 100–107s；黄金轨迹 hash 见 2.0。P0-World 的基准脚本/新测试命令写入 `docs/06`。
- 新测试/基准脚本按 P0-Core 的测试约定放置（建议 `tests/test_world.gd`、`tests/test_spatial.gd`、`tests/bench_world.gd` 等；以 `docs/03` 为准，并在 `docs/06` 记录命令）。
- 基准/日志输出写 `captures/`（忽略）或 `docs/06` 摘要；不要把大日志/临时文件提交；不要留 Godot 进程；不要覆盖根 `preview-*.png`。
- 不要请求审批、不要传 `sandbox_permissions`；不访问项目外敏感文件。

### 4.2 开工顺序

1. 读 [设计纲要](00-design-outline.md)（尤其第 4、6、9、10 节）、[任务框架](01-task-framework.md)（A5/A6/B1/B3/I2、P0 出口）、[P0-Core 任务文档](02-p0-core-brief.md)、**[接口契约](03-p0-core-interface-contract.md)**、**[P0-Core 报告](04-p0-core-report.md)**、`README.md`。
2. 核对 `p0-core` tag 与基线：**206 模拟 + 131 Core + 126 UI**；记录命令、日期、耗时、结果尾部到 `docs/06`；若黄金轨迹可复现，记录 hash。
3. 建 `p0/world` 分支；写 `docs/06` 的“启动检查/接口缺口/计划”章节；把缺口/需 Lead 决策项先发 Lead。
4. 按第 7 节 M0–M5 推进；每个检查点必须绿测、提交、写报告。

### 4.3 兼容与质量红线

- **v1 不回归**：**206 模拟 + 131 Core + 126 UI** 必须通过；黄金轨迹 hash 保持或说明（见 2.0）；新增大世界/区域模式不能破坏 legacy 48×30 单区行为。**默认保持 legacy v1**（除非 Lead 书面批准切换默认并同步更新测试/预览/README）；大世界通过配置/模式的测试与基准验证。v1 的 72 秒一天、当前科技/时代/矿场行为、初始地图计数保持不变。
- **全图个体模拟是硬约束**：500 个个体全部真实存在并持续被模拟；不得用统计数字/聚合人口替代远处个体；不得因区域不渲染/非当前区域而停止 tick；可用 A3 多速率调度/分区 tick，但每个个体都按规则推进。优先降生态 tick/地图细节，再调个体 tick 频率，**不降个体存在性**。
- **门面与兼容**：遵守 P0-Core 的 `Sim` 门面/扩展点；若必须改 `Sim` 门面或 P0-Core 模块，先更新接口请求并获 Lead 批准，单独提交、说明原因和回归证据；`main.gd` 原则上不改（P0-World 不做 UI）。
- **不提前做 P1/P2**：B3 只做静态群系/资源约束，不做土壤/肥力/季节/生态演替/动物；不实现新个体生命周期/职业/种族行为/势力/外交；不新增科技/建筑/时代；不调整平衡；不新增资产/UI/预览。
- **不静默改契约/测试**：不删测试、不放宽断言、不以测试专用分支绕过规则；如 v1 测试因世界模式/接口必须调整，逐条报告 Lead 并保留等价覆盖。
- **确定性**：世界生成/区域/寻路/调度/基准使用明确种子与系统 RNG；同种子同配置结果可复现；基准记录种子/配置/硬件。
- **数据与存档**：通过 P0-Core 注册表加载数据；ID 稳定；大世界存档 round-trip；版本/迁移策略写清；legacy 存档兼容（若 P0-Core 已有）。
- **提交**：小步提交，含任务 ID（`[A5]`/`[A6]`/`[B1]`/`[B3]`/`[I2]`）；每检查点 tag（如 `p0w-m1-worldgen`）；不带 `.godot/`、生成日志、临时文件。
- **范围**：不写 P0-Data 的 F1/E1；不写 P1 的 C/D/B2/E2/H/J；不写 P0-Core 的 A0–A4/I1；出现范围外工作，报告 Lead。

### 4.4 协作与升级

- **你负责**：世界/区域/空间/生成/群系数据模块、世界相关测试/基准、`docs/05`–`docs/06`、以及经 Lead 批准的 `docs/03` 接口补充。
- **P0-Core 负责**：模块化/数据注册表/时钟/存档/RNG/测试框架；不要回改他们的实现，除非 Lead 同意并单独提交。
- **P0-Data 负责**：F1/E1（势力/种族）；你只预留区域/归属/个体的扩展点，不替他们定字段。
- **P1 负责**：生态/个体/职业/三族行为/镜头/观察台/调试工具/最小资产等；你只提供世界层接口和基准。
- **必须升级 Lead**：需要改 P0-Core 门面/契约/存档格式；需要改默认世界模式；需要改 v1 测试预期；需要新增依赖/配置；性能预算无法达成或需要降级承诺；发现设计文档矛盾；范围外请求；P0-Data/P0-Core 写冲突。
- **可自行决定并记录**：区域/空间模块内部结构、世界生成算法细节、群系数据字段细节（在契约/报告中定）、基准脚本组织、提交拆分。
- **上下文管理**：P0-Core 报告/接口契约是唯一前置依据；每个检查点写报告；上下文不足先提交/写报告再交接，不凭记忆改接口。

## 5. 必要工作文件

### 5.1 必读（按顺序）

| 文件 | 为什么需要 |
| --- | --- |
| [docs/00-design-outline.md](00-design-outline.md) | 已确认的地图 6 区/144×60、500 全图个体、72 秒一天/100 天一年/25 天一季、性能降级优先级；P1 验收与边界 |
| [docs/01-task-framework.md](01-task-framework.md) | A5/A6/B1/B3/I2 的定义、依赖、P0 出口与风险；P0 会话分组 |
| [docs/02-p0-core-brief.md](02-p0-core-brief.md) | P0-Core 的交付边界/门面/兼容要求；你的前置输入 |
| [docs/03-p0-core-interface-contract.md](03-p0-core-interface-contract.md) | **核心输入（已填写 v0.2，待 Lead 评审）**：模块、Sim 门面、数据注册、tick、RNG、存档、扩展点；接口缺口以此为准 |
| [docs/04-p0-core-report.md](04-p0-core-report.md) | P0-Core 的实际实现/测试/性能/风险/接入说明（v1.0，已交付待验收） |
| [docs/05-p0-world-brief.md](05-p0-world-brief.md) | 本文件 |
| [docs/06-p0-world-report.md](06-p0-world-report.md) | **待填写**：你的交付报告/接口补充/基准结论模板 |
| [README.md](../README.md) | v1 可玩行为/命令/资产/测试/已知边界；回归基线 |
| `scripts/sim.gd` 与 `scripts/sim/*.gd`（实际为 constants/entities/time/events/hash/content_registry/world/pathfinding/technology/economy/population/scheduler/rng_streams/save） | 当前门面、模块、扩展点；你的接入基础；重点读 `world.gd`、`pathfinding.gd`、`scheduler.gd`、`save.gd`、`content_registry.gd` |
| `scripts/main.gd` | 只读：确认不改 UI 时仍兼容；P0-World 不修改（除非 Lead 批准） |
| `tests/test_sim.gd`、`tests/test_ui.gd`、`tests/test_core.gd` | 206/126/131 回归；测试风格/确定性/存档/调度/内容校验参照；别覆盖同名文件 |
| [project.godot](../project.godot)、[scenes/main.tscn](../scenes/main.tscn)、[运行游戏.bat](../运行游戏.bat) | 运行入口；P0-World 原则上不改 |
| `data/*.json`、`scripts/sim/content_registry.gd`、`tools/**`、`assets/**` | 现有数据 schema（tech/eras/tools/terrain/buildings/names）与加载/校验；`terrain.json`/`buildings.json` 允许额外字段；新群系数据接入注册表；不改素材 |

### 5.2 必须产出/修改的文件（建议）

| 路径 | 内容 |
| --- | --- |
| `scripts/sim/regions.gd`（契约建议）+ 新模块（如 `worldgen.gd`/`spatial_index.gd`，按契约命名） | 区域容器、世界生成、全图个体调度、空间索引、区域图、层级寻路；B1 替换/扩展 `world.gd` 的 `_generate_tiles`，A6 扩展 `pathfinding.gd` 或旁路新增索引；保存扩展 `save.gd` |
| `data/biomes.json`（契约建议）+ 世界生成参数数据 | 群系/资源约束/世界生成参数（B3/B1）；沿用 `version:1` + `defs` + 校验模式；`terrain.json` 可加字段 |
| `tests/test_world.gd`、`tests/test_spatial.gd`、`tests/bench_world.gd`（或契约/报告约定名） | 世界/区域/寻路/500 个体/存档/性能测试与基准；可 headless 运行；不覆盖现有测试 |
| `docs/06-p0-world-report.md` | 必须填写：范围/接口/世界生成/调度/寻路/基准/存档/回归/风险/交接 |
| `docs/03-p0-core-interface-contract.md` | 仅经 Lead 批准的接口补充/变更（以 addendum/评审后修改；不要静默改写 P0-Core 承诺；门面公共 API 仅 P0-Core 可改，见 2.0） |
| `docs/05-p0-world-brief.md`、`docs/README.md`、根 `README.md` | 只在任务/链接/命令有变化时小改；Lead 可统一更新索引 |
| `scripts/sim.gd`/`main.gd`/`project.godot`/`scenes/**` | 原则上不改；若必须，单独提交、Lead 批准、回归证据 |

### 5.3 参考但不要修改

- `assets/**`、`tools/**`、根 `preview-*.png`、`captures/**`、`docs/00`、`docs/01`、`docs/02`、P0-Core 的 `docs/03`/`04`（只读；补充通过 Lead）；P0-Data 的 F1/E1 模块/数据。
- 项目外临时目录（如 `D:\creative\tmp`）可用于对比/基准输出，不进入仓库。

## 6. 工作范围

### 6.1 In scope（P0-World 负责）

| ID | 任务 | 具体交付 | 验收要点 |
| --- | --- | --- | --- |
| A5 | 区域容器 + 全图个体调度 | 按契约新增 `scripts/sim/regions.gd` 等与 Sim 区域容器/门面（公共 API 变更走 Lead/契约）；6 区（3×2，48×30/区，总 144×60）；区域/坐标/边界/邻接；个体全图调度（`region.<id>.<sys>`、order ≥ 200）；legacy v1 模式兼容；区域/世界存档扩展 | 500 个体分布全区域并持续 tick、不聚合、不丢失；区域不渲染仍模拟；跨区/切换无越界/归属错乱；v1 **206+131+126** 通过；存档 round-trip；门面改动经 Lead |
| A6 | 空间索引 + 分层寻路 | 空间哈希/邻域查询；区域邻接图 + 区内 A*；跨区路径；水域不可走、山地 2× 成本；路径确定性/复用；扩展 `pathfinding.gd` 或旁路新模块，保持 `_bfs`/`advance_path`/v1 寻路语义 | 跨区路径正确、避开不可走、山地成本生效；500 个体/多区域寻路基准；legacy 寻路回归一致；单测/基准；新 API 写入契约 |
| B1 | 大世界生成 v2 | 确定性种子；6 区 3×2；群系/水系/山脉/森林/草地/资源/可居地；区域连通性/出生点/资源初始量校验；替换/扩展 `World._generate_tiles`；保留 `world` 为 `[y][x]` Tile、`persons` 真实实体；legacy 48×30 保留 | 同种子可复现；区域连通；资源/可居地合理；500 个体可放入；无孤岛/死局；v1 初始地图/行为不变；测试/基准记录 |
| B3 | 群系/地形/资源约束数据 | 群系定义（草地/森林/湿地/水域/山地/丘陵…最终集合）；资源种类/初始分布/可建/可食/可走/移动成本/建筑限制；`data/biomes.json` + `terrain.json` 扩展字段；沿用 Content schema/校验；P1 生态字段预留 | 数据驱动/ID 稳定/校验；地形规则可解释；legacy v1 地形行为不变；扩展 P1 不改核心结构；新增数据仅改数据+校验通过；测试 |
| I2 | 性能预算 + 500 人/多区域压测 | 预算定义；500 个体 × 6 区 × 全图 tick × 当前 v1 AI/寻路 + 世界生成的 headless 基准；用 `get_scheduler()/get_systems()/SIM_STEP` 采集；均值/p95/最坏/内存/寻路统计；瓶颈与降级顺序；可复现；参考 P0-Core 900 游戏秒基准 | 报告含硬件/种子/配置/命令；500 个体全部模拟；预算结论/是否满足；不聚合；不虚报；给 P1 的预算/降级建议 |

### 6.2 Out of scope（明确不做）

- **P0-Core**：A0–A4/I1（模块化/数据注册/时钟/存档/RNG/测试框架）——只消费，不重做。
- **P0-Data**：F1 势力/聚落状态模型、E1 三族数据定义——只预留扩展点，不实现。
- **P1**：C1–C4（资源账户/土壤/水/肥力/演替/动物）、D1–D3（需求/生命周期/工作/生产链）、B2（气候/季节/水文）、E2（种族差异生效）、H1–H3（镜头/小地图/地图模式/观察台/因果链）、A7（调试工具）、I3（版本迁移完整实现）、J1（新资产）；以及 3 天成年/无跨族通婚等 P1 行为（P1 再做）。
- **P2/P3**：F2–F5 势力 AI/外交/贸易/内部政治、G1–G3 势力科技/时代/事件、E3/E4 种族科技/文化、H4/H5 神之手代价/引导、K1/K2 平衡/试玩。
- **UI/内容/发布**：不改 UI/文案/布局/预览/资产；不做新建筑/科技/时代/种族/动物/地形行为；不做模组/多人/音效/本地化/发布 zip。
- **性能降级的越界**：不把远处个体聚合成数字、不删除个体、不让区域“停止模拟”来达标；降级只允许在“生态/地图细节/系统频率/寻路优化”范围内。

### 6.3 边界与接口预留

- 你是 P0-Core 接口的第一个重要消费者：公共门面/字段只能由 P0-Core 改（契约 §1）；**接口缺口先记录到 `docs/06` 第 9 节并报告 Lead**，不要静默改 `docs/03` 或 P0-Core 的承诺。
- 已知接入点（详见契约 §9）：A5 新增 `scripts/sim/regions.gd` + Sim 区域容器/门面 + `region.<id>.<sys>`（order ≥ 200）+ `save.gd` 扩展；A6 扩展 `pathfinding.gd` 或旁路索引、保持 `sim._bfs` 等签名；B1 替换 `World._generate_tiles`、`data/biomes.json`、`terrain.json` 额外字段；B3 沿用 registry 的 `version:1`/`defs`/校验模式；I2 用 `get_scheduler()/get_systems()/step_once`。
- 需要新增/补充的接口：大世界配置/模式（legacy vs big world）、区域访问、个体全图遍历/调度、空间查询、跨区寻路、群系/资源数据 schema、世界存档扩展（`version`/`content_schema` 提升；I3 迁移未实现）。
- 与 P0-Data 的预留：`Faction/Settlement` 归属字段、区域/聚落边界、稳定 ID；不要替他们实现行为/数据。
- 与 P1 的预留：生态 tick/土壤/水/季节/动物、个体新需求/职业、镜头/地图模式/观察台；你提供世界层接口与基准，不提前实现。

## 7. 目标与验收

### 7.1 目标分层

- **Must**：A5/A6/B1/B3/I2；6 区/144×60 大世界；500 全图个体真实模拟（不聚合）；区域不渲染仍 tick；空间/寻路正确；世界生成可复现/连通；群系资源约束数据化；性能预算与基准；大世界存档；v1 **206+131+126** 回归；`docs/06` + 契约补充请求；Lead 验收/tag `p0-world`。
- **Should**：性能达到预算（或给出可执行的降级/优化方案）；区域/生成/寻路/基准测试可复现；对 P1 的接入说明清晰；legacy/大世界双模式切换简单可测；P0-Core/P0-Data 无需返工。
- **Won't**：P1/P2 玩法/UI/内容；把 500 人变成统计汇总；修改 v1 默认行为而无 Lead 批准；范围外资产/预览/打包。

### 7.2 验收清单

- [ ] 启动：`p0-core` tag/基线核对；**206 模拟 + 131 Core + 126 UI** 通过（黄金轨迹 hash 如可复现已记录）；`p0/world` 分支；接口缺口清单已报告。
- [ ] A5：6 区容器/坐标/邻接/边界；500 个体分布全区域；全部 tick（含非渲染区）；无聚合/丢失/越界/归属错乱；legacy 模式；世界存档 round-trip。
- [ ] A6：空间索引；区域图 + 区内 A*；跨区路径正确；水域不可走/山地 2×；确定性；500 个体基准；legacy 寻路回归。
- [ ] B1：6 区 144×60 可复现；群系/水系/山脉/森林/草地/资源/可居地；连通性/出生点/初始资源校验；legacy 保留；测试/种子记录。
- [ ] B3：群系/资源约束数据化（ID/schema/校验）；当前规则可解释；P1 扩展点；legacy 地形行为不变；测试。
- [ ] I2：预算/基准/报告；500 全图个体 × 6 区 × 当前 v1 AI/寻路 + 世界生成；均值/p95/最坏/内存/寻路统计；硬件/种子/配置/命令；结论与降级建议。
- [ ] 存档：大世界/区域/个体位置/世界生成数据保存读档；round-trip；与 P0-Core 版本关系清楚。
- [ ] 回归：206+131+126 通过；黄金轨迹 hash 保持或已说明；新增测试通过；无 Godot 脚本错误刷屏；无越界文件/无 P1/P2 行为。
- [ ] 文档：`docs/06` 完成；`docs/03` 接口补充经 Lead 评审并入（或列出待并项）；`docs/05`/README 小改；Lead 验收后 `p0-world` tag。

### 7.3 性能预算与降级原则（I2 校准）

- **P0-Core 基线参考**：v1 3 人 900 游戏秒（27000 × `SIM_STEP`）约 15.24–15.36s；P0-Core 最终约 15.57–16.14s（+2–5%）；`test_sim` ~43s、`test_core` ~12–16s、`test_ui` 环境慢时 ~100–107s。P0-World 的基准从此出发，不可直接拿“3 人 900 秒”外推 500 人/6 区结论，必须实测。
- **目标**：500 个全图个体、6 区（144×60）、当前 v1 AI/移动/寻路 + 世界层；headless 模拟可复现；以开发机目标 60 FPS 为最终参考（渲染预算由 P1 H1 再测）；暂定模拟预算：**每帧/每 tick 均值 ≤ 8 ms**（I2 校准后写入报告；若实际以 10Hz AI/30Hz 移动等不同频率，分别列明）。
- **必须保**：500 个体全部真实模拟；不聚合、不丢弃、不因区域不渲染而停 tick。
- **允许的降级顺序**：①优化空间索引/寻路/数据结构 → ②降低生态/地图细节与频率（P1 实现后）→ ③降低非活跃/远区个体 tick 频率（仍逐个模拟，不聚合）→ ④按 Lead 决策调整区域数/地图规模；**不得**用统计人口/删除个体/跳过区域来“达标”。
- **报告**：I2 必须给均值/p95/最坏、内存、寻路次数/耗时、种子/配置/硬件、与 v1 基线对比、瓶颈、建议；若超预算，给可执行方案与需 Lead 决策项。

## 8. 建议执行顺序与检查点

> 粗工作量：A5 L、A6 M–L、B1 L、B3 M、I2 M–L；顺序可按实际微调。

| 检查点 | 内容 | 绿测/证据 | 产出 |
| --- | --- | --- | --- |
| **M0** | 读文档/契约/报告；核对 `p0-core` 基线（206+131+126、黄金轨迹）；建 `p0/world`；列接口缺口/计划；冻结大世界配置（6 区/144×60/legacy 模式） | 206+131+126 通过；缺口清单 | `docs/06` 启动章节；`p0-world` 计划；Lead 确认 |
| **M1** | B1+B3：群系/资源数据 schema、世界生成 6 区、连通/出生/资源校验；legacy v1 保留 | 世界生成确定性/校验测试；v1 回归 | `docs/06` M1；`p0w-m1-worldgen` tag；数据/生成代码 |
| **M2** | A5：区域容器 + 全图个体调度（500 个体分布 6 区、全部 tick、非渲染区仍 tick）；大世界存档扩展 | 500 个体分布/调度/存档测试；206+131 回归；UI 126（门面/存档改动后） | `docs/06` M2；`p0w-m2-regions` tag |
| **M3** | A6：空间索引 + 区域图/层级寻路；跨区路径、水域/山地成本、确定性；500 个体寻路基准 | 寻路正确性/确定性/跨区测试；基准 | `docs/06` M3；`p0w-m3-spatial` tag |
| **M4** | I2：500 个体/6 区/全图 tick/当前 v1 AI+寻路+世界生成基准；预算/瓶颈/降级；必要时优化 | 基准报告可复现；预算结论；v1+新测试全绿 | `docs/06` M4 基准章节；`p0w-m4-perf` tag |
| **M5** | 收尾：全套回归；`docs/06` 完整；接口补充请求；范围/git diff 审查；交 Lead；`p0-world` tag（待验收） | 206+131+126+新测试通过；黄金轨迹保持/说明；`git status` 干净；Lead 评审 | `docs/06` 最终；`p0-world` tag；交接说明 |

**检查点纪律**：未绿测不进下一阶段；legacy v1 始终可跑；性能不达标不隐藏，先报告 Lead；接口缺口先记录/协调，不静默改契约。

## 9. 风险与升级

| 风险 | 应对 |
| --- | --- |
| 500 全图个体 + 世界生成/寻路超预算 | I2 尽早压测；A3 分频；空间索引/区域图/寻路缓存；按预算降级顺序（不聚合个体）；M4 前给 Lead 早期信号 |
| 大世界模式破坏 v1 测试/默认体验 | 默认保留 legacy v1；大世界配置/模式单独验证；切换默认需 Lead 批准并同步测试/预览/README |
| A5/A6 与 P0-Core 门面/存档接口冲突 | 先读契约/缺口清单；需改 P0-Core 的请求集中给 Lead；不静默改；单独提交/回归 |
| 区域边界/跨区寻路/个体归属出错 | 边界/跨区/越界/存档 round-trip 测试；确定性路径；多 seed 压测 |
| 世界生成不可居/不可连通/资源不足 | 校验器（连通/出生/资源/可居地）；多 seed/基准；报告种子与统计 |
| 群系数据范围膨胀或提前做生态 | B3 只做静态约束/扩展字段；C1–C4/B2 留给 P1；数据 schema 评审 |
| P0-Data 并行写冲突 | 文件/模块边界；Lead 协调；P0-World 不写 F1/E1；共享文件避免并行改 |
| 存档扩展漏字段/版本混乱 | 字段清单/round-trip/版本；与 P0-Core 报告对齐；写入契约补充 |
| 上下文/会话过长 | 每个检查点提交+报告；必要时交接；不凭聊天记录 |

**必须升级 Lead**：改 P0-Core 契约/门面/存档格式；改默认世界模式/v1 测试；性能预算无法达成或需调整 6 区/144×60/500 承诺；发现设计矛盾；范围外请求；新增依赖/配置。  
**可自行决定并记录**：区域/空间/生成内部结构、群系数据字段细节、基准脚本组织、世界生成算法、提交拆分。

## 10. 交接给 P1 / P0-Data / Lead

P0-World 结束时，`docs/06` + （经评审并入的）`docs/03` 补充必须让下一位知道：

1. 如何用配置/模式创建大世界（6 区/144×60），legacy v1 如何保留；
2. 区域/世界/个体/坐标/归属怎么访问；如何遍历全图个体；区域不渲染时如何 tick；
3. 空间索引/区域图/层级寻路 API、成本规则、确定性；如何加新群系/资源数据；
4. 大世界存档怎么扩展、版本/迁移；P0-Core 存档兼容性；
5. 500 个体基准的方法、硬件/种子/配置、结果/预算、降级顺序、已知瓶颈；
6. P1 应接在哪里：生态（C1–C4/B2）、个体（D1–D3）、镜头/观察台（H1–H3）、势力/种族（P0-Data）；
7. 测试命令、当前测试数量/耗时、已知风险与未解决问题。

**P1 启动建议**：P0-Core + P0-World + P0-Data 验收通过、接口契约合并后；P1 的 H1/H2（镜头/地图模式）应最先或并行，因为大世界需要可见/可读；I2 预算在 P1 加生态/个体行为后需复测。

## 11. 开工前检查清单（给 P0-World 第一轮）

- [ ] `p0-core` tag/工作树/基线全部核对并记录（206+131+126、黄金轨迹）；Lead 确认可以开工。
- [ ] 已读 `docs/00/01/02/03/04/05`、`docs/06`（报告模板）与 README；理解 500 全图个体/不聚合/6 区/144×60/性能降级原则。
- [ ] 已建 `p0/world` 分支；与 P0-Data/其他会话写入范围确认无冲突。
- [ ] 已列接口缺口/需 Lead 决策项（尤其大世界模式、存档扩展、群系 schema、P0-Core 扩展点）。
- [ ] 已确认默认保留 legacy v1（除非 Lead 另行批准）。
- [ ] 未开始 P1/P2/Out-of-scope 工作；未改 UI/资产/预览。
- [ ] 已向 Lead 发开工确认（基线、计划、M1 目标、缺口/阻塞）。
