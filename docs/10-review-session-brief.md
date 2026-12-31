# 审核会话工作文档（Review Session Brief）v0.1

> 日期：2026-12-30 ｜ 状态：**R0 完成并通过**；**R1（Observer H1/H2）在 `p1/observer` 通过（tag `p1-observer-r1`；记录 [docs/16](16-p1-observer-review.md)）**；**R2-Eco 通过（Eco 层通过；E-R2-1 关闭；docs/17 冻结；记录 [docs/19 §7](19-p1-eco-review.md)）**；**R2-Pop 必要审核通过（2026-12-30；Pop 层 D1–D3/E2 通过；E-R2-2/E-R2-6 关闭；docs/20 冻结；记录 [docs/22](22-p1-pop-review.md)）**；**`p1-lead` 集成交付审核通过（PASS，2026-12-30；[docs/26](26-p1-lead-review.md)）**；**P1 R2 综合通过（PASS，[docs/29](29-p1-r2-final-review.md)，最终基线 `4100092`；2 年长跑 96/0、全量 1288/0、探针 30/30、全部基准通过、docs/28 四项 Minor 已关闭）**；**R3 最终验收通过（PASS，[docs/30](30-p1-r3-final-review.md)，代码基线 `4100092`）；`p1` tag 已创建；P2 可启动**。**当前审核队列：P1 阶段全部完成并已发布到 `main`（[docs/31](31-p1-release.md)；GitHub 默认分支 `main` 展示 P1）；P2 可启动，待所有者开始。**
> 角色：**Lead 授权的独立审核/验收会话**（不写实现代码、不改实现测试/数据/资产）
> 依据：[设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md) ｜ [接口契约](03-p0-core-interface-contract.md) ｜ [P0-Data 任务文档](07-p0-data-brief.md) ｜ [P0-Data 报告](08-p0-data-report.md) ｜ [P0-Data 审核意见 v1.1](09-p0-data-review.md)

## 1. 一句话职责

对已完成的实现会话交付物做**独立、可复现、带证据**的验收：确认范围、测试、接口/数据不变量、性能、文档与用户决策一致；给出**通过 / 暂缓 / 不通过**结论，记录问题与复审条件；**通过后**才允许合并接口补充、创建验收 tag、更新项目状态、通知下一阶段。

**审核会话不是第二个实现会话**：不修 bug、不改实现代码/测试/数据、不替实现者补报告；发现问题→暂缓→写清修改要求→复审。若项目所有者要求审核会话直接修，另开任务/角色，不在本工作文档范围内。

## 2. 当前项目状态（2026-12-30 10:28）

| 里程碑 | 状态 | 证据/位置 |
| --- | --- | --- |
| P0-Core | **已验收** | `p0-core` tag = `bee3c52`；契约 v0.2；报告 [04](04-p0-core-report.md)；206+131+126 回归保持 |
| P0-World | **已验收** | `p0-world` tag = `8867bdb`；接口 §13；报告 [06](06-p0-world-report.md)；`test_world` 97、500 人/6 区基准 |
| **P0-Data** | **已验收（2026-12-30，R0 通过）** | 分支 `p0/data`；代码 `7bffd06`（`p0d-f1r2-fix`）+ 报告 `7484e2f` v1.2 + 审核/验收提交；`p0-data` tag 已创建；760/0；见 [08](08-p0-data-report.md)、[09](09-p0-data-review.md) §9 |
| P1 | **集成交付审核通过（docs/26）；R2 综合通过（docs/29，最终基线 `4100092`；长跑 96/0、全量 1288/0、四项 Minor 已关闭）；R3 最终验收通过（docs/30；`p1` tag 已创建、P2 可启动）**：Observer H1/H2 过 R1；**Eco 层通过（docs/17 冻结）**；**Pop 层通过（R2-Pop；docs/20 冻结；E-R2-2/E-R2-6 关闭）**；`p1-lead` 已合并 `p1/pop`+`p1/observer` 至 `p1/integration`，完成 docs/25 契约整合、I3 迁移与合并回归/基准（[docs/24](24-p1-lead-report.md)）；**集成交付经独立复跑 1226/0、探针 43/43、全部基准通过（[docs/26](26-p1-lead-review.md)）**；**P1 R2 综合通过（docs/29；含 2 年长跑 96/0）** | R1 [docs/16](16-p1-observer-review.md)；R2-Eco [docs/19 §7](19-p1-eco-review.md)；R2-Pop [docs/22](22-p1-pop-review.md)；R-Integration [docs/26](26-p1-lead-review.md)；Observer 必要审核 [docs/28](28-p1-observer-r2-necessary-review.md)；R2 综合 [docs/29](29-p1-r2-final-review.md)；R3 最终验收 [docs/30](30-p1-r3-final-review.md)；P1 完成/P2 可启动 |
| 大世界表现 | **H1/H2 已通过 R1 并合入集成分支**：顶栏入口、144×60/6 区/500 人可见、镜头/缩放/小地图/区域切换、地形/资源/群系/人口/势力模式；默认仍 legacy；入口尚未启用 Eco+Pop | [docs/15](15-p1-observer-report.md)、[docs/16](16-p1-observer-review.md)、[docs/24](24-p1-lead-report.md)；H3/A7/J1/启用 Eco+Pop 待 `p1-observer` |
| 已知遗留风险 | 黄金轨迹未复现（P0-Core 临时脚本已删）；storehouse 选址/寻路最坏峰值 68–282ms；2 年长跑 p95/尖峰与 Eco+Pop 启用后的 UI 60 FPS 待 R2 综合/R3 复测 | 见 [06](06-p0-world-report.md) §7/§10；[docs/24](24-p1-lead-report.md)；不因 R0 重开，除非回归/新证据 |

**当前分支/工作树**：最终审核目标 `p1/observer` HEAD `4100092`（代码/修复 `7c3b0ff`；从 `p1/integration` `80e0b2a` 继续；含 `77ce3a9` 合并与 `d99a691` I3）；`p1/integration` 分支引用仍 `80e0b2a`；`p1/observer` R1 `01cbaf0`（tag `p1-observer-r1`）保持；`p1/eco`（`2fcacec`）、`p1/pop`（`3ac330c` + docs/23 提交）、`p0/data`（tag `p0-data`）、`p0-core`/`p0-world` tags 不动。最终基线工作树干净（3 个 `.uid` 已提交）；R2 收尾记录 [docs/29](29-p1-r2-final-review.md)。

## 3. 审核会话的工作须知

### 3.1 权限与边界

- **可以做**：读全部代码/测试/文档/git；运行 headless/UI 测试、`bench_world`、临时探针（临时脚本放工作区外或 `tests/` 后删除，不入库）；写审核记录/状态表/验收相关文档；**在 R0 通过后**：合并经审核的接口 addendum 到 `docs/03`、创建 `p0-data` tag、更新状态、通知 P1/P2。
- **不可以做**：改 `scripts/sim/**`、`scripts/main.gd`、`tests/**`、`data/**`、`assets/**`、`tools/**`、`scenes/**`、`project.godot`、根 `preview-*.png`；不得替实现者修 bug/补测试/改写报告（审核意见可写进审核记录/报告评审行）；不得移动/重写已有 tag；不得在 hold 状态下创建标签/合并未批准 addendum；不得推翻用户已确认的设计决策（如无跨族通婚、3 日成年、6 区、5Hz 默认等），只能记录偏差并要求修正。
- **授权范围**：本工作文档 + 当前 R0 任务包授权审核会话在**通过后**执行 `p0-data` tag / 合并 I-D01～I-D07 / 更新状态；项目所有者/Lead 保留最终否决权。若所有者/Lead 要求改变结论，记录为 owner override（日期、理由、影响），不能只改状态不留痕。
- **不修改历史**：已有 `p0-core`、`p0-world`、`p0d-*` tag 保持；新修复用新提交；`p0-data` 只在最终验收提交上创建。
- **并发**：审核期间尽量不与实现会话同时写同一分支/工作树；若实现还在提交，等其完成/由 Lead 指定冻结 commit；审核文档提交为纯 docs。

### 3.2 环境与命令（Windows / PowerShell）

- 项目：`D:\creative\micro-genesis-godot`；Godot：`D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`；不升级 Godot、不引入依赖。
- 存档相关测试/基准先重定向 `APPDATA`（DSH 沙箱 `user://` 限制）：
  ```powershell
  $env:APPDATA='D:\creative\tmp\godot_appdata'
  $g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'; $p='D:\creative\micro-genesis-godot'
  ```
- 当前完整回归命令（R0 至少重跑）：
  ```powershell
  & $g --headless --path $p --script res://tests/test_sim.gd        # 206
  & $g --headless --path $p --script res://tests/test_core.gd       # 131
  & $g --headless --path $p --script res://tests/test_world.gd      # 97
  & $g --headless --path $p --script res://tests/test_faction.gd    # 130（修复后可能增加）
  & $g --headless --path $p --script res://tests/test_data.gd       # 63
  & $g --path $p --quit-after 12000 --script res://tests/test_ui.gd # 126；窗口模式，环境慢时约 100s
  ```
- 基准：`& $g --headless --path $p --script res://tests/bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5`（500 人/6 区/5Hz；约数秒–十余秒；看 mean/p95/max、`budget PASS`、500 人存活）。
- 探针：可临时写 `tests/_review_probe.gd`（`extends SceneTree`，`const Sim = preload("res://scripts/sim.gd")`，末尾 `quit()`）运行后**删除脚本和 `.uid`**；或放 `D:\creative\tmp`（注意 `res://` 脚本路径需在项目内）。不要在 `_init` 里访问不存在的 `persons[0]`（population=0 时数组为空），否则脚本报错/挂起。
- 运行后清理 `captures/` 生成物（保留 `.gdignore`）、临时脚本/`.uid`；杀掉**自己启动的**残留 Godot 进程；不要杀用户已打开的编辑器（例如 `main.tscn` 的 Godot 窗口）。
- 不请求审批、不传 `sandbox_permissions`；不访问项目外敏感文件。

### 3.3 审核原则

1. **不采信报告自述**：报告是线索，不是证据；关键结论必须由审核会话重跑/独立探针/代码阅读验证。
2. **可复现**：记录 commit/tag、命令、环境（`APPDATA`）、种子、耗时、输出尾部；必要时保留探针输出；不写“看起来没问题”。
3. **独立探针优先**：对不变量/失败原子性/边界（如区域归属、存档交叉校验、失败不污染）写最小探针；测试通过≠覆盖完整。
4. **区分严重度**：见 §5；只有无阻塞/无重大未决问题才可通过。
5. **不扩大范围**：只按任务书/验收标准/用户决策审；不因个人偏好加需求；发现的非阻塞建议记入审核记录/后续，不阻断。
6. **不因历史风险重开**：已验收里程碑的已知限制（黄金轨迹、500 人夹具、局部选址、5Hz 等）默认接受；除非新改动导致回归/违反原验收。
7. **证据链**：每个 finding 写：位置（文件/函数/行）、复现、实际结果、期望/影响、严重度、修复要求、需补测试。
8. **通过后才记录验收**：hold 阶段不创建 tag、不合并 addendum、不把状态改成“已验收”；文档可写“待复审/暂缓”。

## 4. 必要工作文件

### 4.1 必读（按审核任务）

| 文件 | 用途 |
| --- | --- |
| [docs/00-design-outline.md](00-design-outline.md) | 已确认设计决策、P1 验收标准、边界；审核用户决策是否被遵守 |
| [docs/01-task-framework.md](01-task-framework.md) | 任务/验收/DoR/DoD、P0/P1 分组与当前状态 |
| [docs/02-p0-core-brief.md](02-p0-core-brief.md) | P0-Core 门面/兼容/存档/数据约束（所有后续里程碑的基线） |
| [docs/03-p0-core-interface-contract.md](03-p0-core-interface-contract.md) | **接口契约 v0.2 + §13**；P0-Data 的 I-D01～I-D07 待并入；审核契约变更/兼容 |
| [docs/04-p0-core-report.md](04-p0-core-report.md) | P0-Core 证据/已知风险（黄金轨迹等） |
| [docs/05-p0-world-brief.md](05-p0-world-brief.md)、[docs/06-p0-world-report.md](06-p0-world-report.md) | 大世界/区域/500 人/基准/默认 legacy；审核 P1 时的前置 |
| [docs/07-p0-data-brief.md](07-p0-data-brief.md) | P0-Data 验收标准、失败不污染/范围/工作须知 |
| [docs/08-p0-data-report.md](08-p0-data-report.md) | P0-Data 报告 v1.2（F1-R1、F1-R2 修复；760/0；基准；I-D 项；已知限制） |
| [docs/09-p0-data-review.md](09-p0-data-review.md) | **当前 R0 依据**：初审 + §7 复审记录（F1-R1 通过、F1-R2 具体修复要求/探针）；R0 记录追加在这里 |
| [docs/10-review-session-brief.md](10-review-session-brief.md) | 本文件 |
| [README.md](../README.md) | v1/当前可玩行为、测试/结构/已知边界 |
| 实现侧代码（只读） | 当前重点：`scripts/sim/faction.gd`、`scripts/sim/save.gd`、`scripts/sim.gd`、`tests/test_faction.gd`、`data/races.json`；P0-Core/P0-World 模块按需 |
| 实现侧测试/基准 | `tests/test_sim.gd`、`test_core.gd`、`test_world.gd`、`test_faction.gd`、`test_data.gd`、`test_ui.gd`、`bench_world.gd` |
| [docs/11-p1-brief.md](11-p1-brief.md)、[docs/12-p1-observer-brief.md](12-p1-observer-brief.md)、[docs/13-p1-eco-brief.md](13-p1-eco-brief.md)、[docs/14-p1-pop-brief.md](14-p1-pop-brief.md) | P1 总任务 + Observer/Eco/Pop 工作文档；审核按 §P1 验收/R1–R3；report 在首批交付后由 Lead 分配 |

### 4.2 审核记录/输出

- **当前 R0**：在 [docs/09-p0-data-review.md](09-p0-data-review.md) 追加“R0 复审结果”（或由 Lead 指定新文件）；更新 [docs/08](08-p0-data-report.md) §12 评审行、[docs/README](README.md)、根 `README.md`、[docs/01](01-task-framework.md) 状态；通过后合并 I-D01～I-D07 到 `docs/03` addendum，创建 `p0-data` tag。
- **R1（已完成）**：P1-Observer H1/H2 审核记录见 [docs/16-p1-observer-review.md](16-p1-observer-review.md)；阶段检查点 tag `p1-observer-r1`（不是最终 `p1` tag）。
- **未来里程碑**：`docs/<NN>-<target>-review.md`（编号由 Lead 分配）或追加到已有 review 文件；结构见 §8 模板。
- **tag**：仅在通过后创建；tag 指向包含最终代码+报告+审核/验收文档的提交（含接口 addendum 与状态更新）；tag 消息注明“Lead/审核会话验收，日期，commit”。
- **通知**：通过后更新 docs/README“接下来”、P1/P2 启动条件；hold 时写清阻塞项、复审范围与无需重复的工作。

## 5. 严重度与判定

| 级别 | 定义 | 处理 |
| --- | --- | --- |
| **Blocker** | 数据/不变量破坏、验收标准不满足、旧回归失败、越界改 P1/P2、契约/兼容破坏、存档损坏/失败污染、用户决策违背 | **hold**；不建 tag；修复后全量复审 |
| **Major** | 明确 API/行为错误或报告关键声明不实，但范围窄/可小修 | 原则上 hold；若项目所有者明确接受为后续项，记录条件后可有条件通过（不推荐） |
| **Minor** | 文档残留、命名、`.uid`、非关键说明不一致 | 可随修复/后续处理；记录；不单独阻塞 |
| **Non-blocking** | 已披露的已知限制、后续阶段设计取舍（如多势力 tick、家庭、UI、黄金轨迹） | 记录为已知限制/后续；不阻塞；除非回归 |

**结论类型**：`通过`（无 open Blocker/Major）、`暂缓`（需修复/补测后复审）、`不通过`（方案/范围/基础不成立，需重做/重新设计）。
**通过条件**：用户/任务书验收项逐条满足；全量回归通过；关键不变量有独立探针；范围干净；文档/状态一致；无未披露的阻塞风险。

## 6. 当前审核任务 R0（P0-Data F1-R2 复审 + 最终验收）

> R0 已于 2026-12-30 执行并通过；本节保留为启动输入/通过标准快照，结果与证据见 [docs/09 §9](09-p0-data-review.md)。

### 6.1 目标

验证 P0-Data 已修复 [docs/09 §7.3](09-p0-data-review.md) 的 **F1-R2**：`create_settlement` 在负库存等失败前已抢占无主区域、失败后状态被污染；通过后完成 P0-Data 最终验收。

### 6.2 启动输入（已提供）

- 修复提交：**`7bffd06`**（tag `p0d-f1r2-fix`，`[F1] F1-R2 validate create_settlement inputs before region claim`）；报告 **v1.2** 提交 `7484e2f`；`p0d-f1r1-fix` = `69cb1d0` 保持；`p0-data` 当时尚未创建（R0 后已创建，见 §2/§7）。
- 必读：docs/09 §7.3（F1-R2 复现/修复要求）、docs/08 §7/§9/§12（v1.2）、`scripts/sim/faction.gd` 的 `create_settlement`、`tests/test_faction.gd` 新增断言。
- 基线：当前代码 `7bffd06`/报告 `7484e2f`，报告 **760/0**（206+131+97+137+63+126）；F1-R1 已通过，不重复大范围推翻；但 R0 仍要**独立复跑全量回归**与 F1-R1/F1-R2 回归，不以报告代替。

### 6.3 R0 通过标准

1. **F1-R2 修复**：`create_settlement({"faction_id": <A>, "region_id": <free>, "wood": -1})` 返回失败后：`region_owner(region)` 仍为 0、`faction(A).region_ids` 不含该区域、无新聚落、`next_settlement_id` 不变；其它可能失败路径同样不产生部分 claim/写入；全部合法创建/迁移/放弃/读档路径不回归。
2. **测试**：新增 F1-R2 正/负断言；全量 `206+131+97+test_faction+63+126` 全绿（总数记录）；未修改/跳过旧断言；UI 126；F1-R1 20 项仍通过；`git diff --check` 通过。
3. **范围**：修复仅动 `faction.gd`/`test_faction.gd`/`docs/08`/状态文档等必要文件；`main.gd`、旧测试、`docs/00`–`docs/06`、`docs/03`、素材/场景/工具/预览未动；无 P1/P2 行为；`.uid` 策略一致；工作树干净。
4. **性能**：`bench_world` 500 人/60s/5Hz 记录；F1-R2 不在热路径；无显著恶化（参考波动范围 1.43–1.67ms mean、p95 5.67–6.82ms、max 67.5–80.5ms；预算 PASS）。
5. **文档/一致性**：`docs/08` 更新 F1-R2、测试数/总数、§12 复审结论；known limitations 保留（`assign_person` 家/房等）；`docs/09` R0 复审记录；状态表一致。
6. **I-D 项**：I-D01～I-D05、I-D07 保持通过；I-D06（区域归属）随 F1-R2 复审通过；统一并入 `docs/03` addendum。

### 6.4 R0 通过后动作（审核会话执行，项目所有者/Lead 可推翻）

- 追加 R0 审核记录（结果、证据、命令、测试总数、基准、遗留 minor/non-blocking）。
- 更新 `docs/08` §12（Lead/审核验收结论）、`docs/README`、根 `README.md`、`docs/01` 状态；把 I-D01～I-D07 合并为 `docs/03` addendum（建议 §14；保留 §13 不动）。
- 创建 **`p0-data` tag**（最终代码+报告+审核/契约/状态更新提交；不移动旧 tag）。
- 通知 P1/P2：P0-Data 已验收，E2/D2/F1 接入可用；P1 可继续 H1/H2/C1/C2；P2 可在 P1 后基于 F1 扩展；列出仍不做的行为（多势力 tick/外交/军争等）。
- 记录下一审核队列（P1 首批 review）。

### 6.5 若 R0 不通过

- 追加 finding（位置/复现/实际/期望/严重度/修复要求/需补测试）；**不建 tag、不合并 addendum**；状态保持“复审暂缓”。
- 给出最小复审范围（只审修复 delta + 全量回归 + 原 F1-R1 关键路径）；等实现会话新提交。

## 7. 后续审核队列（规划）

| 审核 | 触发 | 重点 | 状态 |
| --- | --- | --- | --- |
| **R0 P0-Data F1-R2 复审 + 最终验收** | P0-Data 已提交 F1-R2 修复（`7bffd06`/报告 v1.2） | F1-R2 原子性；760+ 回归；F1-R1；`p0-data` tag/§14 addendum | **已完成（2026-12-30 通过）**；记录见 `docs/09` §9 |
| **R1 P1-Observer H1/H2** | `p1/observer` 报告 `9ad4f71` | H1/H2、811/0、UI 渲染性能、范围/只读/legacy | **已完成（2026-12-30 通过）**；记录见 [docs/16](16-p1-observer-review.md)（已随合并进入 `p1/integration`） |
| **R2-Eco（B2/C1–C4）** | `p1/eco` 报告 `f491fbd`；E-R2-1 修复 `789f2b5`/`b7e94ae` | 914/0、账本/失败原子性、v4、bench、2 年长跑 | **Eco 层通过（2026-12-30：E-R2-1 复审通过/关闭；docs/17 冻结；E-R2-2 转 R2 综合）**；记录 [docs/19 §7](19-p1-eco-review.md) |
| **R2-Pop（D1–D3/E2）** | `p1/pop` 报告 `1c6a66b` | 1043/0、基准、探针、2 年 5Hz 长跑、E-R2-2/E-R2-6 | **通过（2026-12-30）**；记录 [docs/22](22-p1-pop-review.md) |
| **R-Integration（p1-lead 集成交付）** | `p1/integration` 报告 `30730fa`（代码 `d99a691`；合并 `77ce3a9`） | 提交图/范围、1226/0、探针 43/43、基准、I3、契约/交接 | **通过（2026-12-30）**；记录 [docs/26](26-p1-lead-review.md) |
| **R2-Observer 第二轮必要审核（不含长跑）** | `p1/observer` 代码 `aedb40b` / 报告 `399d8ad` | 入口 Eco+Pop、H2/H3/A7/J1、1287/0、基准、只读/不入档、源码范围 | **通过（PASS，2026-12-31；长跑待补）**；记录 [docs/28](28-p1-observer-r2-necessary-review.md) |
| **R2 综合收尾（Eco+Pop+Observer，含 2 年长跑）** | `p1/observer` 最终基线 `4100092`；报告 [docs/27](27-p1-observer-report-v2.md)、收尾 [docs/29](29-p1-r2-final-review.md) | 1288/0、全部基准、UI ≥60 FPS、2 年 5Hz/500 人/3 势力长跑 96/0、四项 Minor 关闭 | **通过（PASS，2026-12-31）**；后续 R3 通过见 [docs/30](30-p1-r3-final-review.md) |
| **R3 P1 最终验收** | `p1/observer` 最终代码基线 `4100092`；docs/29 R2 证据 | 15 项任务/10 项验收标准、R3 条件、p1 tag/P2 放行；复用 1288/0、2 年长跑 96/0，轻量冒烟 63/0 + 58/0 | **通过（PASS，2026-12-31）**；记录 [docs/30](30-p1-r3-final-review.md)；`p1` tag 已创建；`main` 待 Lead/所有者推进 |
| R4+ P2/P3 | 后续 | 势力/外交/科技/事件/内容；按后续任务包 | 未开始 |

**审核会话不提前给 P1/P2 定验收标准**。当前状态：P0-Data 已验收；R1（Observer H1/H2）、R2-Eco、R2-Pop、R-Integration、R2 综合（docs/29）、**R3 最终验收（docs/30）**均已完成并通过。最终代码基线 **`p1/observer` `4100092`**；R2 独立证据：1288/0、探针 30/30、全部基准通过（UI 最低 81.2 FPS）、2 年 5Hz/500 人/6 区/3 势力长跑 96/0；docs/28 四项 Minor 已关闭。**P1 阶段最终验收通过、`p1` tag 已创建、P2 可启动；P1 已 fast-forward 推进 `main`，GitHub 默认分支 `main` 展示 P1（[docs/31](31-p1-release.md)）。** `p1/integration` 分支引用保持 `80e0b2a`；P2 尚未开始，按后续任务文档新建分支/会话实施。

## 8. 审核记录模板（写入 docs/09 或新 review 文件）

```markdown
## R<n> 复审记录（YYYY-MM-DD）

### 范围与对象
- 目标/分支/commit/tag；审核依据（任务书/报告/上次 review）
- 变更文件清单；受保护路径 diff 结果；工作树/`.uid`/生成物检查

### 验证
- 命令/环境/日期；测试结果（每个 suite 数量/失败）；总测试数
- 独立探针：假设/输入/实际/期望；关键不变量/失败原子性/存档 round-trip
- 基准：命令/种子/配置/硬件；mean/p50/p95/max/内存/预算；与基线对比
- 文档/范围一致性：报告声明 vs 证据；用户决策/契约/已知限制

### 发现
| ID | 严重度 | 位置 | 问题/复现 | 期望/影响 | 修复要求/测试 |
|---|---|---|---|---|---|

### 结论
- 通过/暂缓/不通过；理由；未决项/条件
- 通过后动作：tag/合并 addendum/状态更新/通知；或 hold 后复审范围
```

## 9. 开工前检查清单（审核会话第一轮）

- [ ] 已读本文件 + 当前目标的任务书/报告/上次审核记录；确认**授权范围**（能否建 tag/合并 addendum）与目标 commit/tag。
- [ ] 确认工作树/分支/基线；实现会话已冻结目标 commit；无并发写冲突。
- [ ] 确认用户已确认决策与当前范围（哪些已知限制已接受、哪些是阻塞）。
- [ ] 先跑基线回归，再读 diff/代码/探针；不只看报告。
- [ ] 审核输出按 §8 模板写清证据、严重度、结论、后续动作；未经通过不建 tag/不合并 addendum。
- [ ] 结束后清理临时脚本/截图/自己启动的 Godot 进程；记录工作树状态。

## 10. 当前 R0 可直接使用的快速清单

> R0 已于 2026-12-30 完成并通过；执行证据见 [docs/09 §9](09-p0-data-review.md)。以下清单保留为方法记录。

- [ ] 确认 P0-Data F1-R2 新提交与报告更新（`7bffd06`、`docs/08` v1.2、`test_faction` 137 项；`p0d-f1r2-fix` tag）。
- [ ] 复跑 206+131+97+test_faction+63+126；记录总数与耗时。
- [ ] 探针：`create_settlement(free region, wood=-1)` → `ok=false` 且 region owner/ f.region_ids / settlements / next_settlement_id 不变。
- [ ] 复验 F1-R1：`create_faction` 冲突/占用拒绝；`set_faction_region(false)` 聚落保护；v3 坏档拒绝；合法 round-trip。
- [ ] 范围：`git diff` 保护路径；`main.gd` 零改动；旧测试未改；无 P1/P2；`.uid` 干净；`git diff --check`。
- [ ] 基准：500 人/60s/5Hz；PASS/无显著恶化。
- [ ] 文档：`docs/08` F1-R2/测试数/§12；`docs/09` R0；状态表；I-D 项措辞。
- [ ] 通过 → 合并 I-D §14、创建 `p0-data` tag、通知；不通过 → hold + 最小复审范围。

---

**附：当前关键文件/命令速查**

- 审核依据：`docs/09-p0-data-review.md` §7.3；`docs/08-p0-data-report.md` §7/§9/§12；`docs/07-p0-data-brief.md`
- 修复位置：`scripts/sim/faction.gd` `create_settlement()`；测试 `tests/test_faction.gd` `_test_compat_and_errors`/新增；报告 `docs/08`
- 基线：报告 760/0（206+131+97+137+63+126）；当前代码 `7bffd06`；`p0/data` HEAD `7484e2f` + 文档提交；`p0-data` tag 当时未创建（R0 后已创建）
- 交付：R0 通过 → `p0-data` tag + `docs/03` §14 + 状态/通知；不通过 → 审核记录 + hold
