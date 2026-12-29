# P0-Data 任务文档（工作须知、必要文件、范围与目标）v0.1

> 日期：2026-12-29 ｜ 状态：**可开工（P0-Core/P0-World 已验收；待 Lead 确认派发）**  
> 任务 ID：**F1、E1**  
> 前置：P0-Core（tag `p0-core` = `bee3c52`）与 P0-World（tag `p0-world` = `8867bdb`）已验收；接口契约 v0.2 + §13 已冻结。  
> 依据：[设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md) ｜ [接口契约](03-p0-core-interface-contract.md) ｜ [P0-Core 报告](04-p0-core-report.md) ｜ [P0-World 报告](06-p0-world-report.md)  
> 目标读者：**P0-Data 实现会话**；Lead/集成、P1、P2 可只读参考边界。

## 1. 一句话任务

在**不改变 legacy v1 行为**的前提下，建立**势力/聚落状态模型（F1）**与**三种族数据定义（E1）**：把当前“全局单聚落、无种族”的状态扩展为可容纳 20 个以下势力、多个聚落、多种族/文化成员的数据模型，并保持现有 `Sim` 门面、v1 行为、500 人大世界夹具与存档兼容；**不实现**势力 AI、外交、贸易、战争、种族行为、家庭/生育或 UI。

**P0-Data 的定位**：为 P1（种族差异生效 E2、家庭/聚落/职业）和 P2（势力循环 F2–F5、势力级科技 G1/G2、文化 E4）提供**数据与状态底座**，不是玩法实现。

## 2. 启动条件与当前基础

### 2.1 硬前置

- P0-Core/P0-World 已通过 Lead 验收：`p0-core`、`p0-world` tag 存在；接口契约 v0.2 + §13 已冻结。
- 当前基线（P0-World 结束）：**`test_sim` 206 + `test_core` 131 + `test_ui` 126 + `test_world` 97 = 560 项通过**；`test_world` 包含大世界 6 区/500 人夹具/存档；`bench_world` 可复现。
- 从 **Lead 指定的、包含 07/08 文档的 `p0/world` HEAD** 建分支 `p0/data`（P0-World 验收 tag `p0-world` = `8867bdb`；其后有 `.uid` 清理与文档提交；不要从 `v1-baseline` 或缺少 07/08 的旧 tag 开工）。
- 确认没有其他会话同时写 `scripts/sim.gd`、`scripts/sim/faction*.gd`、`data/races.json`、`save.gd` 等；P0-Data 与 P1 若并行，由 Lead 限定写入范围（P0-Data 不写 P1 的生态/个体/UI 模块；P1 不写 faction/races 数据）。

### 2.2 当前实际基础（2026-12-29）

- **世界层**：`world_mode`（legacy / big）；legacy 48×30 默认；`configure_big_world` 6 区 144×60、500 人夹具（一人一房）；`regions.gd`、`worldgen.gd`、`spatial_index.gd`、`data/regions.json`、`data/biomes.json`。
- **全局单聚落状态（F1 要改的对象）**：`sim.wood/stone/iron/knowledge/era/researched_techs/current_research/research_progress`、`total_berries`、房屋/建筑/工地/人口等同属“一个默认村庄”；`main.gd`/测试直接读写这些字段。
- **无 Faction/Settlement/Race 字段**：P0-Core 契约 §9 预留 `scripts/sim/faction.gd`、`factions`/`settlements`、`data/races.json`；P0-World 报告 §4 预留区域 ID/矩形/主题；二者均未实现。
- **存档**：legacy `version=1`、大世界 `version=2`；接受 1/2；I3 迁移未实现。P0-Data 新增状态需扩展 `save.gd` 并设计 version 3（或按 Lead 批准的版本策略），同时保持 v1/v2 可读（legacy 兼容）；不要破坏 `test_core` 的版本/字段断言。
- **调度/RNG/数据**：`register_system`/`get_systems`、`rng_stream`、`Content` 注册表、`biome/region` 数据、`Sim` 门面规则同 P0-Core/World 契约；门面公共 API 只能经 Lead 协调后改。
- **已确认的设计输入**：种族=人类（红）/妖精（紫）/兽人（绿），生理/技能/科技差异；现阶段**不允许跨种族通婚/混血**，子女 3 游戏日成年（P1 行为）；势力先 1–3 个起步逐步到 20 以下；P0-Data 只做数据/状态，不实现这些行为。
- **测试环境注意**：DSH 沙箱下 Godot `user://` 可能不可写，涉及文件存档的测试用 `APPDATA=D:\creative\tmp\godot_appdata`；UI 测试需窗口模式；基准见 `docs/06` §7。

## 3. 交付物（完成的定义）

| # | 交付物 | 说明 |
| --- | --- | --- |
| 1 | **F1 势力/聚落状态模型** | `scripts/sim/faction.gd` 等；`Faction`/`Settlement` 数据；默认 faction/settlement 承载 legacy 村庄；每势力/聚落的资源、库存、科技/研究/时代状态、人口/住房/建筑/区域归属；多势力/多聚落 API；20 个以下可实例化/测试 |
| 2 | **全局状态兼容层** | v1 的 `sim.wood/stone/iron/knowledge/era/researched_techs/current_research/research_progress` 等继续可用并映射到默认聚落/势力；`main.gd` 零/最小改动；206+131+126+97 通过 |
| 3 | **E1 三种族数据定义** | `data/races.json`：`human`（红）/`fairy`（紫）/`orc`（绿）；生理、技能倾向、科技亲和、生态/社会倾向等原型字段；接入 Content 校验；默认人类；支持多种族成员/势力；不实现行为 |
| 4 | **归属/成员字段** | `Person`/`Settlement`/`Faction` 的 `race_id`、`settlement_id`、`faction_id`（最终命名/字段在契约中定）；默认 legacy 值与现有测试兼容；支持多族共居/势力；不实现跨族通婚/家庭 |
| 5 | **存档** | 新增 F1/E1 状态可存档/读档；大世界+多势力/多聚落 round-trip；legacy v1/v2 兼容读取；版本策略（预期 v3）；I3 迁移不做；测试 |
| 6 | **测试与性能** | 新增 `test_faction.gd` / `test_data.gd`（或合并，命名在报告定）；206+131+126+97 回归；500 人大世界夹具 + F1 基准（不显著恶化）；UI 至少 M2/M5 跑 |
| 7 | **接口补充/报告** | 填写 [docs/08-p0-data-report.md](08-p0-data-report.md)：F1/E1 实现、字段/API/schema、全局兼容、存档、测试/性能、接口补充请求（I 项）、风险、交接；经 Lead 评审后并入 `docs/03` |

**完成标志**：Lead 验收；`p0-data` tag；legacy v1 可玩且行为不变；P1 E2/D2 可以读取种族/成员/聚落数据；P2 F2–F5/G1/G2 可以基于 F1 扩展；无 P1/P2 玩法/UI/资产越界。

## 4. 工作须知（必须遵守）

### 4.1 环境与命令

- 项目：`D:\creative\micro-genesis-godot`；Windows / PowerShell；Godot：`D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`；不升级 Godot、不引入外部包/联网依赖。
- 涉及文件存档的测试先设 `$env:APPDATA='D:\creative\tmp\godot_appdata'`（P0-World 报告已确认 DSH 沙箱环境限制）。
- 必跑回归（headless）：
  ```powershell
  $g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'; $p='D:\creative\micro-genesis-godot'
  $env:APPDATA='D:\creative\tmp\godot_appdata'
  & $g --headless --path $p --script res://tests/test_sim.gd      # 206
  & $g --headless --path $p --script res://tests/test_core.gd     # 131
  & $g --headless --path $p --script res://tests/test_world.gd    # 97
  ```
- UI 回归（窗口；P0-Data 不改 UI，但门面/全局状态/存档改动后必须跑）：
  ```powershell
  & $g --path $p --quit-after 6000 --script res://tests/test_ui.gd   # 126；环境慢时约 100s
  ```
- 500 人大世界基准（确认 F1 不显著拖慢；P0-Data 只需记录/对比，不改 I2 预算；命令/环境同 docs/06 §7）：
  ```powershell
  & $g --headless --path $p --script res://tests/bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5
  ```
- 新测试/基准命名：建议 `tests/test_faction.gd`（F1/全局兼容/存档/多势力）与 `tests/test_data.gd`（E1/种族/内容校验）；最终命名写入 `docs/08`，不要覆盖现有测试。
- 不要请求审批/不要传 `sandbox_permissions`；不访问项目外敏感文件；不留 Godot 进程；测试截图/日志放 `captures/`（忽略）并清理；不覆盖根 `preview-*.png`。

### 4.2 开工顺序

1. 读 [设计纲要](00-design-outline.md)（尤其种族/势力/外交/个体/技术架构）、[任务框架](01-task-framework.md)（F1/E1、P1/P2 依赖）、[接口契约](03-p0-core-interface-contract.md)、[P0-Core 报告](04-p0-core-report.md)、[P0-World 报告](06-p0-world-report.md)、[本任务文档](07-p0-data-brief.md)、[报告模板](08-p0-data-report.md)、`README.md`。
2. 核对 tag/基线：`p0-core`/`p0-world`；**560 项测试**通过；用 `APPDATA`；记录命令/日期/耗时/结果尾部到 `docs/08`。
3. 建 `p0/data` 分支；写 `docs/08` 的“启动检查/接口缺口/设计决策”章节；列出需 Lead 批准的 F1/E1 接口/字段/存档版本/默认映射；先发 Lead 确认再大改。
4. 按第 7 节 M0–M5 推进；每个检查点绿测、提交、写报告。

### 4.3 兼容与质量红线

- **legacy v1 不回归**：**206 + 131 + 97 + 126** 必须通过；`main.gd` 零/最小改动；v1 默认世界、行为、测试断言不变；`Sim` 现有公共字段/方法/常量继续可用。
- **默认映射明确**：legacy 下 `sim.wood/stone/iron/knowledge/era/researched_techs/current_research/research_progress` 等必须映射到**默认聚落/势力**，读写语义与 v1 一致；多势力状态通过新 API 访问，不能悄悄改变默认字段指向。
- **`Faction`/`Settlement` 职责**：建议 Faction 持有势力身份、领土/区域归属、科技/研究/时代/知识、成员/文化/种族构成、外交/关系预留；Settlement 持有聚落库存（木/石/铁等）、建筑/工地/住房/人口归属、区域/位置；最终以文档/契约评审为准。必须支持：每势力独立科技/时代状态、每聚落独立库存、个人归属、区域归属、多族共居；**不实现** AI/外交/贸易/战争/科技扩散/时代行为。
- **E1 只做数据与成员**：三族数据字段/默认值/校验；`Person.race_id` 默认 `human`；允许多种族成员/势力；**不实现**生理/技能/科技树效果（P1 E2、P2 E3/G1）、**不实现**跨族通婚/混血/家庭（P1 D2）、不实现种族行为/AI；数据值可给 P1 调参的默认原型，写入报告/契约。
- **不提前做 P1/P2**：不实现生态/季节/动物、个体生命周期/职业/生产链、种族差异行为、家庭/婚姻、势力 AI、外交/贸易/战争/吞并、势力级科技扩散、时代行为、事件/编年史、UI/镜头/观察台、新资产/内容、大世界默认切换、500 人夹具替换。
- **不静默改 P0-Core/P0-World**：领域模块/门面公共 API/数据 schema/存档格式变更须先记录 `docs/08` 第 9 节并交 Lead 批准；`Sim` 公共字段/方法仅 P0-Core 可改，经 Lead 协调 P0-Core 修改或授权 P0-Data 修改并单独提交。不要改旧测试/旧断言；需要调整时逐条报告 Lead。
- **存档**：保持 v1/v2 可读（legacy/大世界），新增 F1/E1 状态写新版本（预期 v3）；I3 迁移不做；版本/字段/默认映射必须写入契约与报告；不能破坏 `test_core` 的版本断言与 `test_world` 的 round-trip。
- **性能**：F1 查询/归属映射用 O(1)/字典索引，避免每 tick 全量扫描 500 人/多势力；跑 500 人基准并对比 P0-World（均值/p95/最坏；不显著恶化；如果超出需报告/优化）。不得用聚合/删个体达标。
- **确定性与数据**：新数据走 `Content` 校验（`data/races.json` 等）；ID 稳定；世界生成/人口/派系创建用明确 seed；不引入全局随机；不改变现有 RNG 流语义。
- **提交/范围**：小步提交，含任务 ID（`[F1]`/`[E1]`）；每检查点 tag（如 `p0d-m1-model`）；不带 `.godot/`、生成日志、临时文件；不改 `assets/**`、`tools/**`、`scenes/**`、`project.godot`、根 `preview-*.png`、`docs/00`–`docs/06`（只读；补充走 Lead）。

### 4.4 协作与升级

- **你负责**：`scripts/sim/faction.gd`（及必要的 settlement/race 模块）、`Sim` 相关字段/门面（经 Lead 批准）、`data/races.json`（及必要的 faction/默认数据）、`save.gd` 扩展、`tests/test_faction.gd`/`tests/test_data.gd`、`docs/07`–`docs/08`、经评审的 `docs/03` addendum。
- **P0-Core/P0-World**：模块/契约/回归基线；不要回改其行为（大世界/500 夹具/寻路/区域），除非 Lead 同意并单独提交。
- **P1**：E2 种族差异生效、D2 生命周期/家庭、H1–H3、生态 C1–C4/B2；P1 读取 F1/E1 数据并在自己的模块实现行为；P0-Data 不实现这些。
- **P2**：F2/F3/F4/F5、G1–G3、E3/E4；P2 基于 F1 字段扩展，P0-Data 只留数据/接口。
- **必须升级 Lead**：Faction/Settlement 职责/字段/API 影响 P1/P2；默认映射/`Sim` 公共字段语义变更；存档版本/兼容策略；E1 字段/默认值影响 P1 E2；需要改 P0-Core/P0-World 模块/门面；需要改旧测试；发现设计矛盾；范围外请求。
- **可自行决定并记录**：模块内部结构、字段命名（在契约/报告中定）、E1 默认数值、测试组织、提交拆分、数据文件细节。
- **上下文管理**：以 docs/03 + 04 + 06 + 07 + 08 为依据；不要依赖聊天记录；检查点写报告/提交；上下文不足先交接。

## 5. 必要工作文件

### 5.1 必读（按顺序）

| 文件 | 为什么需要 |
| --- | --- |
| [docs/00-design-outline.md](00-design-outline.md) | 已确认的种族/势力/外交/个体/全图模拟边界、1–3 势力起步、无跨族通婚、3 日成年、P1/P2 范围 |
| [docs/01-task-framework.md](01-task-framework.md) | F1/E1 任务、与 P1/P2 依赖、P0 出口/会话分组；P0-Data 边界 |
| [docs/02-p0-core-brief.md](02-p0-core-brief.md) | P0-Core 的模块化/门面/兼容约束；已通过验收 |
| [docs/03-p0-core-interface-contract.md](03-p0-core-interface-contract.md) | **核心输入（v0.2 + §13）**：模块、Sim 门面、数据注册、tick、RNG、存档 v1/v2、P0-World 区域/空间/世界模式接口、F1/E1 扩展点 |
| [docs/04-p0-core-report.md](04-p0-core-report.md) | P0-Core 实现/测试/性能/风险/接入说明 |
| [docs/05-p0-world-brief.md](05-p0-world-brief.md) | P0-World 范围与约束（大世界/500 人/不聚合/默认 legacy） |
| [docs/06-p0-world-report.md](06-p0-world-report.md) | **核心输入**：区域/群系/世界模式/500 夹具/存档 v2/空间/性能/对 P0-Data 的扩展点与已知限制 |
| [docs/07-p0-data-brief.md](07-p0-data-brief.md) | 本文件 |
| [docs/08-p0-data-report.md](08-p0-data-report.md) | **待填写**：你的交付报告/接口补充/测试/交接模板 |
| [README.md](../README.md) | v1 可玩行为/命令/结构/已知边界；回归基线 |
| `scripts/sim.gd`、`scripts/sim/*.gd` | 门面与模块；重点读 `save.gd`、`content_registry.gd`、`economy.gd`、`technology.gd`、`population.gd`、`entities.gd`、`world.gd`、`regions.gd`、`worldgen.gd`、`scheduler.gd`、`rng_streams.gd` |
| `data/*.json`（tech/eras/tools/terrain/buildings/names/biomes/regions） | 现有 schema/ID/校验；E1 添加 `races.json`；F1 如需 factions/settlements 数据沿用模式 |
| `tests/test_sim.gd`、`test_core.gd`、`test_world.gd`、`test_ui.gd`、`bench_world.gd` | 560 项回归基线/基准；不覆盖同名文件 |
| `scripts/main.gd`、`project.godot`、`scenes/main.tscn`、`运行游戏.bat` | 只读：`main.gd` 依赖全局字段/常量，确认兼容；原则上不改 |
| `tools/**`、`assets/**`、根 `preview-*.png` | 只读；不改素材/导出/预览 |

### 5.2 必须产出/修改的文件（建议）

| 路径 | 内容 |
| --- | --- |
| `scripts/sim/faction.gd`（及必要的 settlement/race 模块） | `Faction`/`Settlement`/`Race` 数据/容器、默认势力/聚落、归属/成员、区域/领土、每势力科技/时代状态、每聚落资源/库存/建筑/人口、API；不实现行为 |
| `scripts/sim.gd`（经 Lead 批准的最小改动） | 门面字段/方法：`factions`/`settlements`、默认 faction/settlement、查询/归属 API、兼容转发；公共 API 变更走契约 |
| `data/races.json`（新增）；必要时 `data/factions.json`/`data/settlements.json` | E1 三族定义：ID/名称/颜色/生理/技能/科技亲和/生态与社会倾向/默认值；版本化 + 校验；F1 默认数据（若选择数据驱动） |
| `scripts/sim/content_registry.gd`（经 Lead 协调） | 加载/校验 races（及可选 factions/settlements），交叉引用、访问器、错误报告 |
| `scripts/sim/save.gd` | F1/E1 状态存档/读档；版本预期 v3；兼容 v1/v2；round-trip/继续模拟；I3 迁移不做 |
| `tests/test_faction.gd`、`tests/test_data.gd`（或合并命名，报告定） | F1：默认映射/多势力/多聚落/区域归属/成员/科技与库存独立/存档/500 夹具；E1：三族数据/校验/默认人类/多族成员/无行为；回归/性能 |
| `docs/08-p0-data-report.md` | 必须填写：交付/字段/API/schema/默认映射/存档/测试/基准/接口补充 I 项/风险/交接 |
| `docs/03-p0-core-interface-contract.md` | 仅经 Lead 批准后追加 P0-Data addendum（不要静默改写旧承诺） |
| `docs/07-p0-data-brief.md`、`docs/README.md`、根 `README.md` | 只在任务/链接/状态有变化时小改；Lead 可统一更新索引 |

### 5.3 参考但不要修改

- `assets/**`、`tools/**`、`scenes/**`、`project.godot`、根 `preview-*.png`、`captures/**`、`docs/00`–`docs/06`（除经 Lead 的 docs/03 addendum）；P0-Core/P0-World 的测试与实现；P1/P2 模块（尚未开始/其他会话）。
- 项目外临时目录（如 `D:\creative\tmp`）可用于日志/基准，不进入仓库。

## 6. 工作范围

### 6.1 In scope（P0-Data 负责）

| ID | 任务 | 具体交付 | 验收要点 |
| --- | --- | --- | --- |
| F1 | 聚落/势力状态模型 | `Faction`/`Settlement` 数据与容器；默认 legacy 村庄映射；每势力/聚落独立库存/科技/研究/时代/人口/住房/建筑/区域归属；多势力/多聚落创建/查询 API；`Person`/`House`/`Structure`/`Site` 归属；20 个以下可实例化/测试；1–3 起步配置；全局字段兼容转发；存档/读档 | legacy 560 项通过、`main.gd` 零/最小改动；默认字段语义不变；多势力/多聚落状态互不串；区域/成员归属可查；大世界 500 夹具可映射；保存/读档；无 AI/外交/科技扩散行为 |
| E1 | 三种族数据定义 | `data/races.json`：`human`（红）/`fairy`（紫）/`orc`（绿）；生理（寿命/繁殖/食量/精力/地形亲和等原型）、技能倾向、科技亲和/原型、生态/社会倾向、默认值；schema/校验/访问器；`Person.race_id`（默认 human）；势力/聚落多族构成；文档化默认值/待平衡项 | 数据驱动/ID 稳定/校验错误可读；默认人类；多种族成员/势力可表达；无生理/技能/科技效果、无婚姻/家庭/行为；P1 E2 可直接读取；测试 |
| 兼容/存档/性能 | 兼容层、存档 v3、测试、基准 | 全局字段→默认聚落/势力转发；v1/v2 读取；F1/E1 写入 round-trip；多势力/500 人基准；回归/报告 | 560 项 + 新增测试全绿；UI 126；500 人基准不显著恶化；文档/契约；Lead 验收 |

### 6.2 Out of scope（明确不做）

- **P0-Core/P0-World**：模块化/数据注册/时钟/RNG/存档 v1-v2/区域/世界生成/空间/寻路/500 夹具——只消费，不重做、不改默认。
- **P1**：C1–C4（资源/土壤/水/动物）、D1–D3（需求/生命周期/家庭/工作/生产链）、B2（气候/季节/水文）、E2（种族差异生效）、H1–H3（镜头/观察台）、A7/I3/J1；**不实现**跨族通婚/混血、3 日成年、家庭/生育、职业、生态行为。
- **P2/P3**：F2–F5（势力 AI/生命周期/外交/贸易/战争/吞并/内部政治）、G1–G3（势力级科技/扩散/时代/事件）、E3/E4（种族科技树/文化）、H4/H5、K1/K2。
- **UI/内容/发布**：不改 UI/文案/预览/资产/工具/打包；不新增建筑/科技/时代/种族行为/地形；不替换 500 人“一人一房”夹具（P1 D2/F1 家庭聚落模型）；不切默认世界为 big。
- **存档迁移**：不实现 I3 旧档迁移；只做 v1/v2 兼容读取 + v3 写入/拒绝策略（按 Lead 批准版本）。

### 6.3 边界与接口预留

- 你是 P0 世界层接口与 P0-Core 门面的下游消费者：**F1/E1 的字段/API/schema/存档变更先写 `docs/08` 第 9 节并交 Lead**；`Sim` 公共 API 只能经 Lead 协调后改（P0-Core 修改或授权 P0-Data 修改并单独提交）。
- 与 P1 的预留：`race_id`/`faction_id`/`settlement_id`/区域归属/种族原型数据/每聚落库存；P1 E2/D2/D3/H 读取；P0-Data 不实现行为。
- 与 P2 的预留：势力关系/外交/内部政治/科技扩散/时代字段容器/接口；F2–F5/G1–G2 在此扩展；P0-Data 不实现行为。
- 与 P0-World 的预留：区域 ID/矩形/主题稳定；聚落/势力区域归属可挂；500 夹具默认映射到默认势力/聚落；不改 `worldgen`/`regions` 行为。

## 7. 目标与验收

### 7.1 目标分层

- **Must**：F1 + E1 + 全局兼容 + 存档 v3（兼容 v1/v2）+ 新测试 + 500 人基准/回归 + `docs/08` + 接口补充 + Lead 验收/tag `p0-data`。
- **Should**：多势力/多聚落 1/3/20 测试；区域归属；多种族成员/势力；1–3 起步配置；E1 默认值可调；P1/P2 接入说明清晰；`main.gd` 零改动。
- **Won't**：任何 P1/P2 行为、UI/资产/内容、默认世界切换、家庭/婚姻/职业/势力 AI/外交/科技扩散。

### 7.2 验收清单

- [ ] 启动：`p0-core`/`p0-world` tag 核对；**206+131+126+97**（560）通过；`p0/data` 分支；接口缺口/设计决策已报告。
- [ ] F1：默认 legacy 势力/聚落映射；`sim.wood/stone/iron/knowledge/era/...` 语义不变；多势力/多聚落（至少 1、3、20）状态独立；区域/成员/居民归属；每势力科技/时代状态、每聚落库存/建筑/人口；`main.gd` 零/最小改动；500 夹具映射。
- [ ] E1：`data/races.json` 三族（human/fairy/orc）数据；校验/访问器；默认 human；多种族成员/势力可表达；无行为；P1 可读取；文档化默认值/待平衡项。
- [ ] 兼容/存档：legacy v1/v2 读取；F1/E1 新状态 round-trip；大世界+多势力/多聚落读档继续一致；版本策略/拒绝路径；`test_core`/`test_world` 不破。
- [ ] 测试/性能：560 项 + 新增全绿；UI 126；500 人 60s 5Hz 基准对比（均值/p95/最坏/内存）；无聚合/不删个体；无 SCRIPT ERROR 刷屏。
- [ ] 文档/范围：`docs/08` 完整；接口补充经 Lead 评审并入 `docs/03`（或列待并）；`git diff` 无 P1/P2/UI/资产越界；工作树干净；Lead 验收后 `p0-data` tag。

### 7.3 性能与确定性

- F1 归属/库存/成员查询应为 O(1)/字典/数组索引；避免每 tick 全量扫描 500 人/多势力；控制新增内存。
- 跑 500 人/6 区/60s/5Hz 基准，对比 P0-World（均值 1.43ms、p95 5.44ms、最坏 68.48ms；长跑 2.54/6.08/281.61）；**不显著恶化**；若恶化，先优化/说明，不改变 I2 预算/不聚合。
- 确定性：势力/聚落创建、默认映射、E1 数据加载、存档无隐藏随机；同种子/同配置结果可复现；记录到报告。

## 8. 建议执行顺序与检查点

> 粗工作量：F1 L、E1 M、兼容/存档/测试 M–L；顺序可微调，但 **模型/兼容 → 存档/多势力 → 种族数据 → 集成/基准** 较稳。

| 检查点 | 内容 | 绿测/证据 | 产出 |
| --- | --- | --- | --- |
| **M0** | 读文档/契约/报告；核对 560 基线；建 `p0/data`；列 F1/E1 设计决策/接口缺口（职责/字段/默认映射/存档 v3/race 默认值） | 560 项通过；缺口清单 | `docs/08` 启动/决策章节；Lead 确认 |
| **M1** | F1 第一刀：`Faction`/`Settlement` 数据、默认映射、门面兼容、查询/归属 API；先不加多势力行为 | 206+131+97 通过；新增模型/兼容测试 | `docs/08` M1；`p0d-m1-model` tag |
| **M2** | F1 多势力/多聚落状态（1/3/20）、区域/成员/科技/时代/库存独立、全局转发；存档 v3 + v1/v2 兼容；UI 回归 | 560+新测试；UI 126；存档 round-trip | `docs/08` M2；`p0d-m2-factions` tag |
| **M3** | E1：`data/races.json`（human/fairy/orc）、schema/校验/访问器、`Person.race_id`、多族成员/势力；不实现行为 | 内容校验/缺省/默认/多族测试；数据文档 | `docs/08` M3；`p0d-m3-races` tag |
| **M4** | 集成：500 人大世界夹具 + F1/E1 默认映射/多势力夹具；60s 5Hz 基准；全量回归（206+131+126+97+新）；性能/内存对比 | 基准报告；全绿；无越界 | `docs/08` M4；`p0d-m4-integration` tag |
| **M5** | 收尾：`docs/08` 完整；接口补充请求（I 项）；范围/git diff 审查；交 Lead；`p0-data` tag（待验收） | 全绿；工作树干净；Lead 评审 | `docs/08` 最终；`p0-data` tag；交接说明 |

**检查点纪律**：未绿测不进下一阶段；legacy 默认始终可跑；门面/存档/旧测试任何变更先报告 Lead；不静默改 P0-Core/P0-World 承诺。

## 9. 风险与升级

| 风险 | 应对 |
| --- | --- |
| 全局状态迁移破坏 v1 AI/测试/`main.gd` | 默认映射 + 兼容转发；先模型后行为；每次跑 206+131+97+UI；`main.gd` 零改动；不静默改旧断言 |
| 多势力/多聚落归属/职责混乱 | M0 先定 Faction/Settlement 职责/字段/API；与 P1/P2 边界写入契约/报告；用 1/3/20 实例测试 |
| 存档 v3/旧档兼容/版本断言 | 保留 v1/v2 读取；`test_core`/`test_world` 不动；round-trip/继续模拟；I3 迁移留给 P1 |
| E1 数据范围膨胀/提前做行为 | 只做数据/成员/默认值；E2/E3 行为明确 out；默认值标注“待平衡/原型”；不写跨族婚姻/家庭 |
| 500 人性能被 F1 拖慢 | O(1) 索引/默认映射快路径；60s 基准对比；超预算先优化/报告，不聚合 |
| 与 P1 并行写冲突 | 文件/模块边界；Lead 协调；P0-Data 不写 P1 生态/个体/UI；P1 不改 faction/races 数据 |
| 接口/门面变更造成返工 | 先写 `docs/08` §9 的 I 项；Lead 评审；`Sim` 公共 API 经 P0-Core/授权修改；旧承诺不静默改 |
| 黄金轨迹未复现 | 按当前 560 项 + 新测试/基准；如需严格复现，另开 P0-Core 重跑任务（不在 P0-Data 范围） |
| 上下文/会话过长 | 每检查点提交+报告；必要时交接；不依赖聊天记录 |

**必须升级 Lead**：Faction/Settlement 职责/字段/API 影响 P1/P2；默认映射/`Sim` 公共字段语义；存档 v3/版本兼容策略；E1 字段/默认值影响 P1 E2；需要改 P0-Core/P0-World/旧测试；范围外请求；发现设计矛盾。  
**可自行决定并记录**：内部结构/字段命名、E1 原型数值、测试组织、数据字段细节、提交拆分。

## 10. 交接给 P1 / P2 / Lead

P0-Data 结束时，`docs/08` + 经评审并入的 `docs/03` addendum 必须让下一位知道：

1. 如何创建/查询势力/聚落/默认映射；每势力/聚落的资源、库存、科技/研究/时代、人口/建筑/区域归属；
2. 如何读取种族/成员/区域归属；E1 三族原型字段/默认值/待平衡项并供 E2/D2 使用；
3. 全局字段（wood/stone/iron/knowledge/era/researched_techs/...）与默认聚落/势力的映射；legacy vs 多势力；
4. 存档 v3/v1/v2 兼容、round-trip、I3 迁移未做；
5. 500 人/6 区基准结果与 F1 开销；测试命令/基线（560+新增）；
6. P1/P2 应在哪扩展：E2 种族差异、D2 家庭/聚落、F2–F5 势力 AI/外交、G1/G2 势力科技/时代、E3/E4 文化/科技树；
7. 已知风险/未决问题/需要 Lead 决策项。

**P1 启动建议**：P0-Data 验收后，P1 可先做 H1/H2（大世界可读）与 C1/C2 生态小原型，同时 E2/D2 消费 E1/F1 数据；P2 的 F2–F5/G1/G2 在 P1 验收后基于 F1 扩展；P0-Data 与 P1 并行时由 Lead 限定写入范围。

## 11. 开工前检查清单（给 P0-Data 第一轮）

- [ ] `p0-core`/`p0-world` tag 与工作树核对；**206+131+126+97** 通过（`APPDATA` 重定向）；记录到 `docs/08`。
- [ ] 已读 `docs/00`–`07`、`docs/08`（模板）、`README.md`、P0-Core/World 报告与契约 §13。
- [ ] 已建 `p0/data` 分支；与 P1/其他会话写入范围确认无冲突。
- [ ] 已列 F1/E1 设计决策/接口缺口：Faction/Settlement 职责、默认映射、多势力/多聚落、区域归属、科技/时代状态、存档 v3、E1 字段/默认值、种族成员、`Sim` 公共 API 变更、需 Lead 批准项。
- [ ] 已向 Lead 发开工确认（基线、计划、M1 目标、缺口/阻塞）。
- [ ] 未开始 P1/P2/Out-of-scope；未改 UI/资产/预览/旧测试/默认世界。
