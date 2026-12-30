# 文档索引

> 这里保存 **v2 大世界规划**的设计与任务文档；**当前可玩的 v1** 说明见 [项目 README](../README.md)。  
> 文档状态：v0.22（2026-12-31：**P1-Observer 第二轮已交付**：入口启用 Eco+Pop、H2 生态/种族/职业/家庭模式、H3 观察台/因果链/区域面板、A7 调试工具、J1 最小资产；自测 **1287/0**（P0 760 + Eco 154 + Pop 129 + I3 132 + UI big 55 + UI observer2 57），报告 [docs/27](27-p1-observer-report-v2.md)，待 R2 综合/R3。**2026-12-30：P0-Core、P0-World、**P0-Data 均已通过验收**（`p0-data` tag = `b90f846`）；**P1-Eco R2-Eco 通过（docs/17 冻结）**；**P1-Pop R2-Pop 通过（docs/22；docs/20 冻结；E-R2-2/E-R2-6 关闭）**；**P1-Observer H1/H2 通过 R1**（`p1-observer-r1`；docs/15/16）；**P1-Lead 集成交付审核通过（PASS，docs/26）**：`p1/integration`（合并 `77ce3a9`、I3 `d99a691`）——独立复跑 **1226/0**、独立探针 **43/43**、`bench_population` 1/3 势力、`bench_ecology`、`bench_world`、`bench_ui`（最低 79.2 FPS）全部通过；**按用户要求本轮未复跑 2 年长跑**；I3 默认不迁移/不自动启 Eco+Pop、v4 不改写、坏档不污染经独立复核）；待 `p1-observer` 完成入口启用 Eco+Pop/H2 深化/H3/A7/J1，随后 R2 综合/R3；`p1` tag 未创建）。

## 阅读顺序

1. [设计纲要](00-design-outline.md) —— 玩家/世界/种族/势力/外交/生态/个体循环的共识、技术架构、P1 验收标准、决策记录与仍待确认问题。
2. [开发任务框架与当前任务清单](01-task-framework.md) —— 45 项开发任务：处理的问题、重要度、急迫度、依赖、阶段、DoR/DoD、风险与执行顺序。
3. [P0-Core 任务文档](02-p0-core-brief.md) —— 第一个实现会话的工作须知、必要文件、范围、目标、验收、检查点与交接。
4. [P0-Core 接口契约 v0.2（已通过评审；含 P0-World §13、P0-Data §14 补充）](03-p0-core-interface-contract.md) —— 供 P0-World/P0-Data/P1 接入。
5. [P0-World 任务文档](05-p0-world-brief.md) —— 第二个实现会话：大地图/6 区、500 全图个体调度、空间索引/分层寻路、群系/资源数据、性能预算；已执行。
6. [P0-World 交接报告 v1.1（已验收）](06-p0-world-report.md) —— 世界/区域/寻路/生成/基准/存档/接口补充/交接。
7. [P0-Data 任务文档](07-p0-data-brief.md) —— 第三个实现会话：F1 势力/聚落状态模型、E1 三族数据定义；工作须知、必要文件、范围/目标、验收与检查点。
8. [P0-Data 交接报告 v1.2（已通过验收）](08-p0-data-report.md) —— 势力/聚落/种族数据、全局兼容、存档 v3、F1-R1 区域归属不变量与 F1-R2 创建聚落失败原子性修复、性能、接口补充（I-D01～I-D07）与 P1/P2 交接。
9. [P0-Data Lead 审核意见 v1.2（含 R0 验收）](09-p0-data-review.md) —— 初审暂缓（F1-R1）；复审 F1-R1 通过、F1-R2 待修；**§9 为 R0 复审/最终验收记录：通过（760/0、独立探针 29/29、基准 PASS）**；I-D01～I-D07 已并入 `docs/03` §14。
10. [审核会话工作文档](10-review-session-brief.md) —— 独立审核/验收会话：权限/工作须知、必要文件、严重度/判定、**R0/R1/R2-Eco/R2-Pop 已完成**（记录见 `docs/09` §9、`docs/16`、`docs/19` §7、`docs/22`）、后续审核队列（R2 综合、R3）、记录模板与开工清单。
11. [P1 总任务文档](11-p1-brief.md) —— 生态+个体循环垂直切片：15 项任务、工作流/分支、共享接口契约、里程碑、P1 验收/性能/风险/交接。
12. [P1-Observer 工作文档](12-p1-observer-brief.md) —— H1/H2/H3/A7/J1：大世界可读性、地图模式、观察台/因果链、调试工具、最小资产。
13. [P1-Eco 工作文档](13-p1-eco-brief.md) —— B2/C1–C4：资源账户、土壤/水/肥力/承载、季节/气候/水文、演替/扰动、最小动物/鱼/牲畜。
14. [P1-Pop 工作文档](14-p1-pop-brief.md) —— D1–D3/E2：需求/健康/体温/庇护、生命周期/家庭/3 日成年/无跨族、职业/生产链/搬运、三族差异。
15. [P1-Observer 工作报告（H1/H2）](15-p1-observer-report.md) —— 大世界入口、镜头/缩放/小地图/区域切换、基础地图模式、只读约束、测试/截图/性能与 H3/A7/J1 交接。
16. [P1-Observer H1/H2 审核记录（R1）](16-p1-observer-review.md) —— R1 通过：811/0、独立探针 20/20、UI 渲染 ≥91.9 FPS、bench PASS、范围/只读/legacy 证据与遗留 minor。
17. [P1-Eco 接口 / 数据 / 存档补充契约（v1.0-frozen）](17-p1-eco-interface-addendum.md) —— 生态数据 schema、日历/气候/水文、资源账本、演替、C4、只读 API、v4 存档；**2026-12-30 E-R2-1 复审后冻结**。
18. [P1-Eco 工作报告（B2/C1–C4）](18-p1-eco-report.md) —— 实现/测试/基准/2 年长跑/存档 v4、已知限制与交接；自测 914/0（P0 760 + Eco 154）。
19. [P1-Eco 审核记录（R2-Eco）](19-p1-eco-review.md) —— 初审暂缓；**§7 E-R2-1 最小复审通过（Eco 层验收通过，E-R2-1/E-R2-3 关闭；E-R2-2 跨工作流 Major 转 R2 综合）**。
20. [P1-Pop 接口 / 数据 / 存档补充契约（v1.0-frozen）](20-p1-pop-interface-addendum.md) —— D1–D3/E2：需求/健康/体温/庇护、生命周期/家庭/户/继承、9 职业（含采集者）/浆果库/配方/生产链、三族差异、多势力（跨区聚落/人口分散）、Eco 对接、v4 可选 `population` 块与只读门面；**2026-12-30 R2-Pop 后冻结**。
21. [P1-Pop 工作报告（D1/D2/D3/E2）](21-p1-pop-report.md) —— 实现/测试 129 项、500 人基准、25 日与 200 日 5Hz 长跑、存档/确定性、E-R2-2/E-R2-6 接线、范围/风险/交接；**R2-Pop 通过（Pop 层通过）**。
22. [P1-Pop 审核记录（R2-Pop）](22-p1-pop-review.md) —— **通过（PASS）**：1043/0、探针 28/28、bench 1/3 势力 PASS、2 年 5Hz 3 势力长跑 96/0（年末 496）、E-R2-2/E-R2-6 关闭；开放项 Lead 决定与 R3 条件。
23. [P1-Lead 集成/合并工作文档（P1-Integration）](23-p1-lead-brief.md) —— `p1/integration` 合并 `p1/pop`（含 Eco）与 `p1/observer`、契约整合（docs/25）、I3 迁移、合并回归/基准与交接给 `p1-observer`；不创建 `p1` tag。
24. [P1-Lead 集成报告（P1-Integration）](24-p1-lead-report.md) —— 分支/合并提交 `77ce3a9`（父 `3ac330c`+`01cbaf0`）/冲突解决、共享 hook 核对、docs/25 契约整合、I3 迁移 API/测试（`test_legacy_migration` 132/0）、合并回归 1094/0→最终 1226/0、基准与 2 年长跑证据、遗留限制、交回 `p1-observer` 与 R2 综合清单；不创建 `p1` tag。
25. [P1 接口契约整合总览（P1 Total Interface Contract / Handoff Index）](25-p1-interface-contract.md) —— docs/17（Eco 冻结）+ docs/20（Pop 冻结）+ docs/16（Observer R1）+ docs/03 §14 的整合/索引（不改冻结条款）；E-R2-5 定稿、I3 定稿、共享 hook/版本策略、docs/22 §4 决定、历史表述 errata、H2/H3 只读速查与交接索引；集成交付 v1.0（非冻结契约）。
26. [P1-Lead 集成交付审核记录（p1/integration / I3 / 契约交接）](26-p1-lead-review.md) —— **通过（PASS）**：提交图/保护路径、独立复跑 1226/0、探针 43/43、Pop/P0/Eco 基准与 UI 基准（最低 79.2 FPS）、I3 策略与失败原子性；三项 Minor 文档勘误（不阻塞）；**按用户要求未复跑 2 年长跑**；下一步交回 `p1-observer`。
27. [P1-Observer 工作报告 v2（入口 Eco+Pop / H2 深化 / H3 观察台 / A7 调试 / J1 最小资产）](27-p1-observer-report-v2.md) —— 实现/接口/只读保证/测试 1287/0/截图/性能（Eco+Pop 入口下 UI 60 FPS）/范围审查/交接；**待 R2 综合与 R3 最终验收**。

## 一页速览

- **愿景**：一张大地图分区域；500 个全图个体全部真实模拟；三个种族（人类红/妖精紫/兽人绿）；20 个以下势力；生态、个体、势力、文明四层循环互相反馈。
- **玩家**：中立上帝 / 观察者，不直接控制势力。
- **外交**：从“特殊资源急需 + 距离 + 战力差”出发，叠加历史/文化/边界，动态、可解释；方向是贸易/同盟/战争/吞并，细节在 P2。
- **第一优先**：生态循环 + 个体循环。
- **当前阶段**：P0 地基 13 项（现在）→ P1 垂直切片 15 项（下一步，含最小动物/鱼/牲畜）→ P2/P3 17 项（后续）。
- **现在最该做的**：`p1-lead` 集成交付**审核通过（PASS，[docs/26](26-p1-lead-review.md)）**，`p1/integration`（合并 `77ce3a9` + I3 `d99a691`；独立复跑 1226/0、探针 43/43、全部基准通过；本轮未复跑 2 年长跑）已就绪；**P1-Observer 第二轮已完成**（入口启用 Eco+Pop、H2 生态/种族/职业/家庭模式、H3 观察台/因果链/区域面板、A7 调试工具、J1 最小资产；报告 [docs/27](27-p1-observer-report-v2.md)，自测 1287/0，待 R2 综合）；下一步 **R2 综合**（合并后全量回归、500 人基准、启用 Eco+Pop 的 UI 60 FPS、5Hz 2 年长跑复测）→ **R3 最终验收**（`p1` tag、P2 放行）。交接见 [docs/24 §12](24-p1-lead-report.md)、[docs/25](25-p1-interface-contract.md)。
- **P0-Core 现状（2026-12-29）**：已通过 Lead 评审/验收（分支 `p0/core`、tag `p0-core`；`main.gd` 零改动；v1 206+126 保持；`test_core` 131 通过；黄金轨迹逐字节一致）；接口契约 v0.2 已冻结，P0-World 补充见 §13。
- **P0-World 边界**：默认保留 legacy 48×30 v1；新增 6 区/144×60 大世界模式；500 个个体全部真实模拟（不聚合、非渲染区仍 tick）；优先降生态 tick/地图细节，不降个体存在性；不实现 P1/P2 玩法/UI/资产。
- **P0-World 现状（2026-12-29）**：**已通过 Lead 验收**；`p0/world`，tag `p0-world`/`p0w-m1…m5`；`test_world` **97/0**，`test_sim` **206/0**、`test_core` **131/0**、`test_ui` **126/0**；500 人/6 区/144×60 基准：默认 5Hz 个体 60s 均值 **1.43ms**、p95 **5.44ms**，900s 长跑均值 **2.54ms**、p95 **6.08ms** 且 500 人全部存活；30Hz 个体 60s 均值 **4.20ms**、p95 **7.53ms**（最坏 storehouse 选址/长跑寻路峰值 68–282ms，P1 复测时优化）。§9 接口补充已并入 docs/03 §13（默认 5Hz、一人一房夹具、大世界局部选址均已批准）。
- **P0-Data 现状（2026-12-30）**：**已通过审核会话 R0 验收**；分支 `p0/data`，tag `p0-data`（最终验收提交）；`test_faction` **137/0**、`test_data` **63/0**，全量 **760/0**（206+131+97+137+63+126）；F1-R1 区域归属不变量 + F1-R2 `create_settlement` 失败原子性已修；500 人/60s/5Hz 基准 1.57ms、p95 5.95ms、PASS；I-D01～I-D07 已并入 `docs/03` §14；接口记录见 `docs/08` §9。
- **P0-Data 边界**：F1 势力/聚落状态模型（默认 legacy 映射、多势力/多聚落、每势力科技/时代、每聚落库存/建筑/人口/区域归属、全局兼容、存档 v3）；E1 三族数据（human/fairy/orc：生理/技能/科技原型）；**不做**势力 AI/外交/贸易/战争、种族行为、家庭/婚姻/职业、生态/UI；沿用 legacy 默认与 500 夹具。
- **P1-Observer 现状（2026-12-30）**：H1/H2 已通过 R1（`p1/observer`，阶段 tag `p1-observer-r1`；代码 `3dec501`、报告 `9ad4f71`、审核 `01cbaf0`）；`test_ui_big` **51/0**，合计 **811/0**；`bench_ui` 全部场景 91.9–136 FPS；`bench_world` PASS（1.4952ms）；**H3/A7/J1 尚未开始**，Eco/Pop 数据模式与入口启用 Eco+Pop 交回 `p1-observer`；已合入 `p1/integration`。
- **P1-Eco 现状（2026-12-30）**：实现/自测完成（`p1/eco`，实现 `1014765` + E-R2-1 修复 `789f2b5`，报告 `b7e94ae`）；P0 760/0 + Eco 154/0 = **914/0**；bench_ecology mean 2.37ms PASS；2 年长跑（1Hz + 0.25Hz + 夹具）47 checks/0 fail、483 人；**R2-Eco E-R2-1 复审通过（Eco 层通过，docs/17 已冻结）**；E-R2-2 建筑清地归因转 R2 综合（Pop/Integration）；`p1` tag 未创建（待 R3）。
- **P1-Pop 现状（2026-12-30）**：实现/自测完成（`p1/pop`，自 `p1/eco` `2fcacec` 建，代码 `acac4d6` + `8f74108` + `78c247f` + `132ac2f`；契约 docs/20、报告 docs/21）；**R2-Pop 必要审核通过（docs/22）：Pop 层 D1–D3/E2 验收通过，docs/20 冻结 v1.0-frozen；P0 760 + Eco 154 + Pop 129 = 1043/0；独立探针 28/28；bench 1 势力 2.8237ms / 3 势力 2.8592ms PASS；2 年 5Hz 3 势力长跑 96/0、年末 496（min 492）、三族 167/167/162、账本全程 ok；E-R2-2/E-R2-6 关闭**；冬末饥饿余波、长跑 p95/尖峰、无新 3×3 工坊等作为已知限制/R3 条件（见 docs/22 §3/§4）；`p1` tag 未创建。
- **大世界表现现状（2026-12-30）**：P1-Observer H1/H2 已通过 R1：顶栏 `大世界` 入口（`F2`/`-- --big`）、144×60/6 区/500 人可见、镜头平移/缩放、小地图、区域切换、基础地图模式（地形/资源/群系/人口/势力）；默认仍 legacy。H1/H2 入口当前只生成 P0 大世界，**尚未启用 Eco+Pop**；H2 生态/种族/职业模式、H3/A7/J1 待 `p1-observer` 后续交付。Eco/Pop 只在显式配置（`ecology`/`population_systems`）下运行，独立于 UI。

## 已确认决策（2026-12-28）

- 地图起点：**6 区**（3×2，约 144×60）；性能冲突时优先降生态 tick/地图细节，保 500 全图个体。
- 时间：**72 秒一天；100 天一年；每季 25 天**（春/夏/秋/冬）。
- 婚育：**现阶段不允许跨种族通婚/混血**；子女 **3 游戏日**成年（测试值）。
- P1 动物：**包含最小动物/鱼/牲畜**；完整食物网后置。
- 神之手：**P1 免费**；未来可设计为某势力的守护者，以发展点数作为代价（P3 以后讨论）。
- 势力数量：**先 1–3 个，逐步增加**到 20 个以下；完整势力 AI/外交在 P2。
- 三族方向认可（人类红/妖精紫/兽人绿；生理/技能/科技差异）；具体数值待平衡。

## 当前状态

| 文档 | 版本 | 状态 | 说明 |
| --- | --- | --- | --- |
| [设计纲要](00-design-outline.md) | v0.2 | 讨论稿 | 已并入 2026-12-28 第二轮决策（地图/时间/婚育/动物/神之手/势力节奏） |
| [任务框架](01-task-framework.md) | v0.2 | 讨论稿 | 45 项任务（P0 13 / P1 15 / P2 17）、重要度/急迫度、决策记录 |
| [P0-Core 任务文档](02-p0-core-brief.md) | v0.1 | 已派发并执行 | 工作须知、必要文件、范围/目标、验收与检查点 |
| [P0-Core 接口契约](03-p0-core-interface-contract.md) | v0.2 + §13 + §14 | 已通过评审，P0-World/P0-Data 补充均已并入 | 模块图/API/schema/时钟/RNG/存档/扩展点/兼容规则 |
| [P0-Core 交接报告](04-p0-core-report.md) | v1.0 | 已通过验收 | 基线/检查点/决策/测试耗时/性能/风险/接入说明 |
| P0-Core 实现 | — | 完成（已验收） | 分支 `p0/core`；v1 206+126 保持；新增 test_core 131 通过；`main.gd` 零改动 |
| [P0-World 任务文档](05-p0-world-brief.md) | v0.1 | 已执行 | 工作须知/文件/范围/目标/验收/检查点；实际交付见报告 |
| [P0-World 交接报告](06-p0-world-report.md) | v1.1 | 已通过 Lead 验收 | 含世界/区域/寻路/生成/基准/存档/接口补充/交接 |
| P0-World 实现 | — | 完成（已验收） | 分支 `p0/world`、tag `p0-world`；`test_world` 97 通过；bench 5Hz/30Hz 与 900s 长跑达标；§9 已批准并入 §13 |
| [P0-Data 任务文档](07-p0-data-brief.md) | v0.1 | 已执行 | 工作须知/文件/范围/目标/验收/检查点；实际交付见报告 |
| [P0-Data 交接报告](08-p0-data-report.md) | v1.2 | **已通过验收**（2026-12-30） | F1-R1/F1-R2 修复；760/0；基准 PASS；I-D01～I-D07 已并入 `docs/03` §14 |
| [P0-Data Lead 审核意见](09-p0-data-review.md) | v1.2 + §9 | **R0 通过** | §9 为 R0 复审/最终验收记录（F1-R2 通过；760/0；探针 29/29；基准 PASS）；§7/§8 为历史 |
| [审核会话工作文档](10-review-session-brief.md) | v0.1 | **R0/R1/R2-Eco/R2-Pop/R-Integration 完成；R2 综合待 Observer 入口/H3** | R0 记录见 `docs/09` §9；R1 见 `docs/16`；R2-Eco 见 `docs/19` §7；R2-Pop 见 `docs/22`；R-Integration 见 `docs/26` |
| [P1 总任务文档](11-p1-brief.md) | v0.1 | **进行中／集成交付已通过；待 Observer 收尾与 R2/R3** | 15 项任务/三条工作流/接口契约/里程碑/验收/风险；Observer H1/H2、Eco 层、Pop 层、P1-Lead 集成交付已过审 |
| [P1-Observer 工作文档](12-p1-observer-brief.md) | v0.1 | **H1/H2 已通过 R1；H3/A7/J1 待交付** | H1/H2 已合入 `p1/integration`；H3（可接 F1/Eco/Pop 只读门面）/A7/J1 交回 `p1-observer` |
| [P1-Eco 工作文档](13-p1-eco-brief.md) | v0.1 | 已执行；Eco 层通过 | B2/C1–C4；资源账户/土壤/水/肥力/季节/动物 |
| [P1-Pop 工作文档](14-p1-pop-brief.md) | v0.1 | 已执行；R2-Pop 通过 | D1–D3/E2；需求/生命周期/家庭/职业/生产/种族差异 |
| [P1-Observer 工作报告（H1/H2）](15-p1-observer-report.md) | v0.1 | **H1/H2 已通过 R1**（2026-12-30） | 入口/镜头/缩放/小地图/区域切换/地图模式；760+126+51 回归；bench_ui；H3/A7/J1 未开始 |
| [P1-Observer H1/H2 审核记录](16-p1-observer-review.md) | v1.0 | **R1 通过** | 811/0、探针 20/20、UI ≥91.9 FPS、bench PASS；遗留 minor/non-blocking；阶段 tag `p1-observer-r1` |
| [P1-Eco 接口/数据/存档补充契约](17-p1-eco-interface-addendum.md) | v1.0-frozen | **已冻结（2026-12-30）** | 数据/API/账本/日历/v4；E-R2-1 复审后冻结 |
| [P1-Eco 工作报告](18-p1-eco-report.md) | v1.0 | **已提交；Eco 层通过** | P0 760 + Eco 154 = 914/0；E-R2-2 转 R2 综合 |
| [P1-Eco 审核记录](19-p1-eco-review.md) | v1.0 | **Eco 层通过；§7 E-R2-1 复审通过** | E-R2-1/E-R2-3 关闭；E-R2-2 跨工作流 Major 转 R2 综合 |
| [P1-Pop 接口/数据/存档补充契约](20-p1-pop-interface-addendum.md) | v1.0-frozen | **已冻结（2026-12-30）** | 数据/API/家庭/职业/配方/E2/多势力/v4 可选 population 块 |
| [P1-Pop 工作报告](21-p1-pop-report.md) | v1.0 | **已提交；R2-Pop 通过** | P0 760 + Eco 154 + Pop 129 = 1043/0；500 人基准 PASS；2 年长跑 96/0/496 人 |
| [P1-Pop 审核记录](22-p1-pop-review.md) | v1.0 | **R2-Pop 通过（PASS）** | 1043/0、探针 28/28、2 年 5Hz 长跑 96/0、E-R2-2/E-R2-6 关闭；开放项决定与 R3 条件 |
| [P1-Lead 集成/合并工作文档](23-p1-lead-brief.md) | v0.1 | **已执行；集成交付审核通过（docs/26）** | `p1/integration` 合并 `p1/pop`（含 Eco）+ `p1/observer`、契约整合、I3 迁移、合并回归/基准、交回 `p1-observer`；不建 `p1` tag |
| [P1-Lead 集成报告](24-p1-lead-report.md) | v1.0 | **已提交；集成交付审核通过（docs/26）** | 分支/合并提交/冲突、契约整合、I3、合并回归/基准、遗留与交接；不创建 `p1` tag |
| [P1 接口契约整合总览](25-p1-interface-contract.md) | v1.0 | **已提交；非冻结契约；审核通过（docs/26）** | docs/17+20+16+03 §14 的整合/索引（不改冻结条款）；共享 hook/版本策略/I3 策略/交接索引 |
| [P1-Lead 集成交付审核记录](26-p1-lead-review.md) | v1.0 | **通过（PASS）** | 1226/0、探针 43/43、全部基准通过；I3/合并/契约核对；三项 Minor 文档勘误；本轮未复跑 2 年长跑 |
| P0-Data 实现 | — | **完成（已验收）** | 分支 `p0/data`，tag `p0-data`；实现 `2c68a7b`、加固 `c59146d`、F1-R1 `69cb1d0`、F1-R2 `7bffd06`、报告 `7484e2f` + 审核/验收提交 |
| 当前 v1 实现 | — | 可玩 | 见 [README](../README.md)；206 模拟 + 131 Core + 126 UI + 97 World + 137 Faction + 63 Data = 760 项通过 |

## 接下来

1. **P0-Core、P0-World、P0-Data 均已通过验收**；接口契约含 §13、§14，已冻结；`p0-data` tag = `b90f846`。
2. **`p1-lead` 集成交付审核通过（PASS，[docs/26](26-p1-lead-review.md)），下一步交回 `p1-observer`**（基线 `p1/integration`；交接见 [docs/24 §12](24-p1-lead-report.md)、[docs/25](25-p1-interface-contract.md)）：在 `main.gd` 大世界入口（顶栏/F2/`-- --big`）显式启用 Eco+Pop（保持 legacy 默认）；用 `ecology_map_data`/`population_*` 只读门面 + `ObserverUI.register_mode()` 做 H2 生态/种族/职业模式；H3 只读观察台/因果链/区域面板；A7/J1；更新 `test_ui_big`/`bench_ui` 证据。**R2 综合**（合并后全量回归、500 人基准、启用 Eco+Pop 的 UI 60 FPS、5Hz 2 年长跑复测）与 **R3 最终验收**（`p1` tag、P2 放行）由审核会话执行。
3. 里程碑：P1-M1 H1/H2 大世界可读 → P1-M2 C1/C2+D1+H3 壳 → P1-M3 D2/D3/E2+C3/C4/B2+H2/H3/A7/J1 → P1-M4 集成/2 年长跑/500 人/UI/最终验收；P1 最终通过后再启 P2。
4. 每次阶段结束更新本文档的“当前状态”，新增决策写入设计纲要或在 `docs/` 下新增决策记录。

## 文档维护约定

- 任务 ID（A0–K2）在讨论、共享任务板、提交信息里保持一致；新增任务先改任务框架。
- 设计变更先改设计纲要的“已确认/待确认”，再同步任务清单；重要决定记录日期与理由。
- 本篇的“重要度”衡量价值/后果，“急迫度”衡量启动时机/阻塞与返工风险；不要混用。
- 不把 v2 规划误写成 v1 已实现；v1 的可玩边界以项目 README 与测试为准。
