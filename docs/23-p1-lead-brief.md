# P1-Lead 集成/合并工作文档（P1-Integration）v0.1

> **执行状态（2026-12-30）**：本任务书已由 `p1-lead` 执行完成 M0–M4——集成分支 `p1/integration`，合并提交 `77ce3a9`（父 `3ac330c` `p1/pop` + `01cbaf0` `p1/observer`）；契约整合 [docs/25](25-p1-interface-contract.md)；I3 迁移 API/策略与测试、合并回归/基准/长跑与交接见 [docs/24](24-p1-lead-report.md)。**集成交付于 2026-12-30 通过审核（PASS；[docs/26](26-p1-lead-review.md)）**。`p1` tag 未创建、未合并 `main`。本文件保留为任务书原文（原“可开始”状态见下表，均已完成）。
>
> 日期：2026-12-30 ｜ 状态：**可开始（2026-12-30）**：Eco 层已通过、Pop 层已通过、Observer H1/H2 已通过 R1；等待把三条 P1 工作流合成一个可交付的集成分支
> 角色：**p1-lead（P1-Integration 集成会话）**——负责合并、共享 hook、接口契约整合、I3 迁移骨架、合并回归/基准与交接；**不是第二个实现会话，不重写 Eco/Pop/Observer 已验收行为，不做 R3 最终验收**
> 依据：[P1 总任务](11-p1-brief.md) ｜ [P0 契约](03-p0-core-interface-contract.md) ｜ [Eco 接口 docs/17](17-p1-eco-interface-addendum.md) ｜ [Eco 审核 docs/19](19-p1-eco-review.md) ｜ [Pop 接口 docs/20](20-p1-pop-interface-addendum.md) ｜ [Pop 审核 docs/22](22-p1-pop-review.md) ｜ [Pop 报告 docs/21](21-p1-pop-report.md) ｜ [审核会话文档 docs/10](10-review-session-brief.md)

## 1. 一句话目标

把已验收/已通过必要审核的三条 P1 工作流——**Eco（B2/C1–C4）、Pop（D1–D3/E2）、Observer（H1/H2）**——合入一个干净的 P1 集成分支，统一共享 hook、接口契约与存档/I3 口径，跑通合并后全量回归与基准，整理交接给 `p1-observer` 完成大世界入口启用 Eco+Pop、H2 深化、H3/A7/J1；随后由审核会话执行 R2 综合与 R3 最终验收。

## 2. 启动条件与基线（2026-12-30）

| 项 | 状态/证据 |
| --- | --- |
| P0-Core / P0-World / P0-Data | 已验收；tags `p0-core`/`p0-world`/`p0-data` 保持不动 |
| P1-Eco（`p1/eco`） | Eco 层通过（R0 E-R2-1 复审通过）；HEAD `2fcacec`；docs/17 冻结 v1.0-frozen；docs/19 §7 复审通过；**已包含在 `p1/pop` 基座中** |
| P1-Pop（`p1/pop`，当前集成底座） | R2-Pop 通过；HEAD **`40585e9`**（审核/状态提交）；代码 `acac4d6` + `8f74108` + `78c247f` + `132ac2f`；报告/契约 `1c6a66b`；docs/20 冻结 v1.0-frozen；docs/22 通过；E-R2-2/E-R2-6 关闭 |
| P1-Observer（`p1/observer`，待合并） | R1（H1/H2）通过；HEAD **`01cbaf0`**；tag **`p1-observer-r1`**；实现 `3dec501`；报告 `9ad4f71`；docs/15、docs/16 仅在该分支；含 `scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` |
| 已通过测试基线 | P0 **760/0**（sim 206 + core 131 + world 97 + faction 137 + data 63 + legacy UI 126）、Eco **154/0**、Pop **129/0**；Observer R1 在自身分支 **811/0**（760 + test_ui_big 51）；合并后目标为 **760 + 154 + 129 + 51 = 1094** 项（以实际运行总数为准并记录） |
| 分支/标签纪律 | 不合并 `main`；不移动/重写任何既有 tag；**不创建最终 `p1` tag**（R3 审核通过后才由审核会话/Lead 创建）；D1/Observer/Eco/Pop 的已验收提交保留在历史中 |
| 审计/契约基线 | docs/17、docs/20 已冻结；E-R2-1/E-R2-2/E-R2-3/E-R2-6 已关闭；docs/22 的开放项/Lead 决定生效（P-R2-1～P-R2-8） |

### 2.1 三条分支的关系

```
p0/data (tag p0-data)
  └─ p1/eco (2fcacec, docs/17/19 冻结)
       └─ p1/pop (40585e9, 含 Eco；docs/20/22；docs/17/19)

p0/data
  └─ p1/observer (01cbaf0, tag p1-observer-r1；含 main.gd/H1-H2/docs/15/16，不含 Eco/Pop)
```

- `p1/pop` **已含 `p1/eco`**；只需把 `p1/observer` 合入集成底座（或按 Lead 指定顺序），**不需要**再次合并 `p1/eco`。
- `p1/observer` 与 `p1/pop` 共同祖先为 `p0/data`/`622cf92` 一线；Observer 的 `main.gd`/UI 与本分支的 `sim/save/content_registry` 改动不重叠，主要冲突预计在 **docs/README、docs/01、docs/10、README.md** 的并行状态文本与编号段。

## 3. 权限/写入范围

### 3.1 p1-lead 拥有（可写）

- 集成/合并分支（建议名 **`p1/integration`**，从 `p1/pop` `40585e9` 建；或由 Lead 指定名称/顺序）；
- 合并冲突解决：`scripts/sim.gd`、`scripts/sim/save.gd`、`scripts/sim/content_registry.gd`、`scripts/sim/rng_streams.gd`、`scripts/sim/population.gd`、`scripts/sim/entities.gd`、`scripts/sim/pathfinding.gd`、`scripts/sim/ecology.gd`、`scripts/sim/population_systems.gd` 等在合并时需要的冲突/衔接代码（**不改变已冻结语义**）；
- 合并时带入但**不重写**的 Observer 文件：`scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd`；
- I3 迁移的具体实现与测试（`save.gd` + 相关集成测试；见 §4.3）；
- 集成相关文档：`docs/23`（本文件）、`docs/24-p1-lead-report.md`（集成报告）、`docs/25-p1-interface-contract.md`（P1 契约整合，如采用）、合并后的 `docs/README.md`、根 `README.md`、`docs/01-task-framework.md`、`docs/10-review-session-brief.md` 的状态/索引同步（不得改写 docs/17/19/20/22 的已冻结条款/审核结论）；
- 集成验证脚本/临时探针（放工作区外或用后删除，不入库）。

### 3.2 不做/交回

- **不新写 Eco/Pop/Observer 玩法**；不重新平衡 Pop/Eco；不修改“无跨族通婚/混血、3 日成年、6 区、5Hz、72s 日/100 日年/25 日季”等已确认决策；
- **不实现 H2 生态/种族/职业模式、H3 观台/因果链、A7、J1，也不改 `main.gd` 的 H1/H2/H3 UI 行为**——交回 `p1-observer`（入口启用 Eco+Pop 属于 Observer 下一任务，见 §5）；
- 不修改已验收的旧测试断言/不跳过测试来“变绿”；不移动旧 tag；不直接合 `main`；不创建 `p1` tag；
- 不替审核会话写 R2/R3 最终结论；不擅自改变 docs/17/20 的冻结 API/数据/存档语义（确需变更→先写变更请求经 Lead 批准，再改契约并复审）。

### 3.3 并发/分支纪律

- 审核已结束，Eco/Pop/Observer 分支冻结；如仍需修复，先在集成分支复现→交回对应 owner/记录→由 Lead 决定，不在集成分支静默改行为；
- 集成分支上的每个检查点提交；合并提交保留两侧历史（`--no-ff` 可读），不 squash 掉已验收提交；
- 工作树/临时文件/Godot 进程清理要求同 [docs/10 §3.2](10-review-session-brief.md)（`APPDATA=D:\creative\tmp\godot_appdata`）。

## 4. 工作步骤与检查点

### M0 基线/开工（建议 20–30 分钟）

- [ ] 读 docs/10、11、17、19、20、22、23、P1 各 brief/report、docs/15/16（在 `p1/observer`）；确认当前 `p1/pop`/`p1/observer`/`p1/eco` 最新 commit 与 tag 不改动；
- [ ] 记录 `git status` 干净、`git diff --check`；
- [ ] 建集成分支（建议 `p1/integration` from `40585e9`）；在分支写/确认本文件与状态；
- [ ] 跑基线：P0 760、Eco 154、Pop 129（合并前应全绿）；记录本机耗时/环境。

### M1 合入 Observer（H1/H2）（建议 30–60 分钟）

- [ ] `git merge --no-ff p1/observer`（或 Lead 指定 equivalent）；解决冲突，**保留** Observer 的 `main.gd`/`observer_ui.gd`/`test_ui_big.gd`/`bench_ui.gd` 与 docs/15/16，同时保留本分支 Eco/Pop 的 docs/17–22 与新代码；
- [ ] 重点冲突文件：`docs/README.md`、`docs/01-task-framework.md`、`docs/10-review-session-brief.md`、`README.md`（合并两边状态与阅读顺序，不能丢任一侧验收记录）；`scripts/sim.gd`/`save.gd`/`content_registry.gd` 等共享 hook 如冲突，按“Eco/Pop 已冻结语义 + Observer 只读 UI”保留，合并后复核；
- [ ] 合并后确认：`Sim.new()` legacy 48×30/3 人/6 系统；默认大世界无 Pop/Eco 时 12 系统/v2；Eco-only 11 系统/v4 无 population；Pop 12 系统/v4；Observer H1/H2 入口仍在、`大世界`按钮可用；
- [ ] 跑合并回归：P0 760/0（含 legacy UI 126）、Eco 154/0、Pop 129/0、**`test_ui_big` 51/0**；若新增/改动测试，记录原因与数量；预期合计 **1094/0**（以实际为准）；
- [ ] 跑 `bench_population`（1/3 势力，60s/500 人/5Hz）与 `bench_ui`（Observer H1/H2 画面）+ `bench_world`（P0 默认路径）并记录 mean/p95/max/PASS；
- [ ] 确认 Observer UI `test_ui_big` 仍 51/0、`bench_ui` 仍满足 60 FPS（合并后未启用 Eco+Pop 的入口至少保持 R1 水平；启用 Eco+Pop 的最终 UI 性能由 Observer/R2/R3 处理）。

### M2 契约整合 + I3 迁移（建议 1–2 小时）

- **接口契约整合**：把 docs/17（Eco 冻结）+ docs/20（Pop 冻结）+ docs/16（Observer R1）+ docs/03 §14（P0-Data）整理为 `docs/25-p1-interface-contract.md`（P1 总契约/交接索引）或由 Lead 指定的 addendum；**不改写已冻结条款**，只做整合/引用/README 索引；至少覆盖：Eco 数据/日历/账本/API/v4，Pop 数据/家庭/职业/配方/E2/v4 可选 population 块/只读门面，Observer 只读接口与 `register_mode`，共享 hook 清单与版本策略。
- **I3 迁移（P1-Integration 职责）**：
  - 目标：在**不破坏 P0 旧测试/旧档**的前提下，给出 v1–v3→v4 的迁移策略/骨架与测试（v1 legacy 保持 v1；默认不自动启用 Eco/Pop；如采用显式 `migrate`/API 或读档选项，先在各契约/报告写清并经 Lead 确认）；
  - v4 兼容：Eco-only v4 无 `population` 仍可读、旧 v4 缺 `ecology` 仍拒绝、带 Pop 的 v4 需 `population` 块、坏档拒绝且不污染当前状态；Pop/Eco-only 旧档读入 Pop 运行时的 RNG 流清理与签名一致保持；
  - `Save.VERSION=3`/`ECOLOGY_VERSION=4` 命名与文案的特殊处理（E-R2-5）需在 P1 契约中定稿；不得让旧测试“高于 v3 被拒绝”等断言因 unsupported 理由丢失而退化；
  - 产出 I3 测试（至少：v1 legacy、v2 big、v3 big+F1、v4 Eco-only、v4 Pop 的读入/拒绝/兼容；解释策略变更与示例）。
- **docs/20 开放项确认**：按 docs/22 §4 的 Lead 决定（Pop 依赖 Eco、v4 可选 population 块、raw_wood_cap 绕过 F1 容量、门廊工作点/无新 3×3 工坊、无口渴、多势力跨区聚落/人口 cap、采集者/浆果库/ambient_body_scale 平衡原型等）写入集成报告/契约；若集成中发现必须更改，先走契约变更/Lead 批准。

### M3 合并验证/性能（建议 1–2 小时，长跑另计）

- [ ] 合并后全量回归：P0 **760/0**、Eco **154/0**、Pop **129/0**、Observer `test_ui_big` **51/0**；合计以实际记录（目标 **1094/0**）；legacy UI 126 保持；无旧断言修改/跳过；`git diff --check` 通过；
- [ ] 500 人/6 区/5Hz + Eco 1Hz + Pop 1Hz：`bench_population`（1/3 势力）PASS（mean ≤8ms）；`bench_world` P0 默认路径不回归；
- [ ] UI：合并后 `bench_ui` 记录（未启用 Eco+Pop 的入口）；**启用 Eco+Pop 后**的 UI 帧率与 H2/H3 性能作为 `p1-observer` 下一任务 + R2 综合/R3 复测项；
- [ ] 2 年 5Hz/500 人/Pop+Eco 长跑（`longrun_population.gd -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25`，约 30–40 分钟）**建议在 p1-lead 合并后跑一次**并记录；若时间不允许，至少保留可复现命令/R2 综合必须复跑；R3 必须复跑全项；
- [ ] 1 小时/短程探针：合并后 v4 Pop round-trip、E-R2-2/E-R2-6 探针、Observer `大世界`入口 + UI core 仍正常（可复用既有测试/临时探针，临时文件运行后删除）。

### M4 交接（建议 30 分钟）

- [ ] 写 `docs/24-p1-lead-report.md`：分支/基线、合并提交（含 `--no-ff` 父提交）、冲突解决摘要、契约整合、I3 决策/测试、回归/基准/长跑证据、遗留项、给 `p1-observer` 的下一步指令；
- [ ] 更新 `docs/README.md`、根 `README.md`、`docs/01`、`docs/10` 状态（合并完成/待 Observer H2/H3/入口/待 R2 综合），保留 docs/17/19/20/22 审核记录原文（可加状态注记，不改结论）；
- [ ] 交回 `p1-observer` 的明确输入（见 §5）；不创建 `p1` tag、不合并 `main`（待 R3 审核通过）；
- [ ] 清理临时探针/截图/Godot 进程；评审工作树干净；记录 HEAD/commit。

## 5. 交回 `p1-observer` 的下一步任务（不在 p1-lead 实现）

合并后 `p1-observer` 应以集成分支为基线完成（按 docs/12 H2/H3/A7/J1 与 R2 综合要求）：

1. **大世界入口启用 Eco+Pop**：修改 `scripts/main.gd` 的大世界入口（顶栏按钮/F2/`-- --big` 路径）使新进入的大世界显式传入 `ecology: true` + `population_systems: true`（并选择 `polities`/`race_mix`/`auto_marry`/`population_systems_hz` 等合理默认，默认 legacy 仍保持）；更新进入提示/帮助文字；不得改变 legacy 默认。
2. **H2 深化**：用 `ecology_map_data(kind)`、`population_*` 只读门面注册生态（阶段/水分/肥力/承载/鱼/羊等）与种族/职业等地图模式（`ObserverUI.register_mode()`），图例/缓存/性能。
3. **H3 只读壳/面板**：个体生命史/需求/健康/工作/家庭、区域生态账本/资源、人口/职业/家庭、因果提示；使用 `population_person/history/households/employment/stock/overview/race_summary/food_security/causes/work_status` 与 `ecology_region_state/accounts/ledger_check/species_summary/causes` 等只读 API；不写 sim/save。
4. **A7/J1 剩余**：调试工具/最小资产（工坊/职业/种族视觉等；与 docs/22 P-R2-1 协调可见工坊/门廊工作点表现）；不破坏既有性能/旧测试；
5. 提交 H2/H3/A7/J1 报告与 `test_ui_big`/`bench_ui` 新证据；**R2 综合**由审核会话按 docs/10 执行（合并后全量回归、500 人基准、UI 60 FPS、5Hz 2 年长跑复测、H3/入口验收）；`p1` 最终 tag 只在 **R3**。

### 5.1 给 `p1-observer` 的关键接口速查

- 配置：`sim.configure_big_world({"seed":20261229,"population":500,"population_hz":5.0,"ecology":true,"ecology_hz":1.0,"population_systems":true,"population_systems_hz":1.0,"polities":1,"auto_marry":true})`；`population_systems=true` 会自动启用 Eco（v4）；默认大世界/legacy 不启用 Pop/Eco。
- Pop 只读：`is_population_enabled()`、`population_person(p_or_id)`、`population_person_history(pid,limit)`、`population_households(sid)`、`population_employment(sid)`、`population_stock(sid)`、`population_overview()`、`population_race_summary(sid)`、`population_causes(limit)`、`population_food_security(sid)`、`population_work_status(p)`、`population_job/recipe/item_definitions()`；不返回/不写内部可变引用。
- Eco 只读：`ecology_season_info()`、`ecology_region_state(idx)`、`ecology_tile_state(x,y)`、`ecology_map_data(kind)`、`ecology_accounts()`、`ecology_ledger_check()`、`ecology_species_summary()`、`ecology_stock_summary()`、`ecology_causes()`、`ecology_stats()`、`ecology_carrying_capacity()`、`ecology_pressure()`。
- 地图模式：`ObserverUI.register_mode(id,label,tile_color,legend)`；注意 `fish/sheep` 是区域级按格复制数据、`stage` 用 `Sim.ECOLOGY_STAGE_ORDER` 映射；整图数据低频缓存，不要每帧全图拉取。
- Pop 多势力：聚落跨区 `Settlement.region_id=-1`；区域归属按 `Faction.region_ids`/`region_owner`；人口上限按 `population_state.caps` 按聚落分配；UI 不要按单一 `region_id` 归属聚落。
- 限制：2 年长跑仍有冬季饥饿余波；`raw_wood_cap` 可超 F1 容量；无新 3×3 工坊/资产；I3 迁移按 p1-lead 产出；UI 60 FPS 与全 5Hz 2 年长跑在 R2/R3 复测。

## 6. 完成标准（p1-lead 的 DoD）

- [ ] `p1/integration`（或 Lead 指定名称）包含 `p1/pop` 与 `p1/observer` 的全部已验收提交/history；无未解决冲突；工作树干净；`git diff --check` 通过；
- [ ] 合并后回归：P0 **760/0** + Eco **154/0** + Pop **129/0** + Observer `test_ui_big` **51/0** 全绿（合计至少 **1094/0**，实际记录；不修改旧断言/不跳过）；
- [ ] `bench_population` 1/3 势力 PASS；`bench_world` 不回归；`bench_ui`/`test_ui_big` 仍通过（H1/H2 未回归）；
- [ ] 契约整合文件（docs/25 或 Lead 指定）与 I3 迁移策略/测试完成；旧 v1/v2/v3/v4 兼容/拒绝测试覆盖；`docs/17`/`docs/20` 冻结语义未被静默改写；
- [ ] `docs/24-p1-lead-report.md` 说明分支/合并提交/冲突/I3/测试/基准（含是否跑 2 年长跑）/风险/交接；
- [ ] 未创建 `p1` tag、未合并 `main`；已明确列出 `p1-observer` 下一步与 R2 综合/R3 条件。

## 7. 主要风险/决策点

| 风险/决策 | 说明 | 处理 |
| --- | --- | --- |
| 文档并行冲突 | `p1/observer` 与 `p1/pop` 都改了 docs/README/01/10 等，且有 docs/15/16 与 docs/17–22 分裂 | M1 合并时逐文件合并/保留两侧验收记录；集成报告列冲突解决清单 |
| 共享 hook 兼容 | `sim.gd`/`save.gd`/`content_registry.gd`/`rng_streams.gd` 由 Eco/Pop 递增（v4 可选 population 块），Observer 只改 `main.gd`/新 UI 文件 | 合并后跑 P0 760/Eco 154/Pop 129/UI big 51 + 版本/旧档测试；不改冻结语义 |
| I3 迁移 | v1–v3→v4 迁移尚未实现；`Save.VERSION=3`/`ECOLOGY_VERSION=4` 特殊语义 | p1-lead 按 §4.2 出策略/测试，契约写清，经 Lead 确认；不静默自动启用 Eco/Pop |
| 入口未启用 Eco+Pop | H1/H2 分支入口默认只生成 P0 大世界；合并本身不能自动启用 P1 玩法 | 交回 `p1-observer` 改 `main.gd` 入口配置/H2/H3；p1-lead **不改 UI 行为** |
| 性能 | 2 年长跑 p95 11.73ms/max 592ms（R2-Pop 复跑）；UI 60 FPS 在 Eco+Pop 启用下未测 | 合并基准记录；R2 综合/R3 由 Observer+审核复测；不降个体、不聚合 |
| 已披露限制 | 冬季饥饿余波、raw_wood_cap、门廊工作点/无 3×3 工坊、跨区聚落/caps、无口渴、H3/A7/J1、I3 等 | 按 docs/22 §4 决定带入集成，R3 复审；不重开已接受项除非回归 |

## 8. 报告/交接（建议 docs/24-p1-lead-report.md）

至少包含：分支/基线/合并 commit（含 merge parents）、源 tag 不变证明、冲突文件与解决摘要、共享 hook 差异核对、接口契约整合结果（docs/25 或 addendum）、I3 策略/测试/未决、回归/基准/长跑命令+结果（含环境/seed/耗时）、范围/git 审查（受保护路径）、已知限制/风险、给 `p1-observer` 的入口/H2/H3/A7/J1 交接、给审核会话的 R2 综合清单、未创建 tag/未合并 main 声明。

## 9. 启动前检查清单

- [ ] 确认 `p1/pop` HEAD `40585e9`、`p1/observer` HEAD `01cbaf0`、tag `p1-observer-r1` 存在且不动；`p1/eco` `2fcacec` 已在 `p1/pop` 历史中；
- [ ] 确认 docs/17/20 冻结、docs/19/22 通过记录、docs/22 §4 Lead 决定已读；
- [ ] 确认无并发写入（Eco/Pop/Observer 已冻结；如有人继续写，冻结其 commit）；
- [ ] 建集成分支、跑基线、写 M0 记录；
- [ ] 按 M1→M2→M3→M4 执行；完成后写 docs/24 报告并通知 `p1-observer` 与审核会话。

**附：当前三条成果的交接入口**

- Eco：`docs/17`（冻结 v1.0-frozen）、`docs/18`、`docs/19 §7`；`p1/eco`/`p1/pop`。
- Pop：`docs/20`（冻结 v1.0-frozen）、`docs/21`、`docs/22`；`p1/pop`。
- Observer：`docs/12`、`docs/15`、`docs/16`（在 `p1/observer`，R1 通过）；`p1/observer`。
- 审核会话：`docs/10`、`docs/19`、`docs/22`、本文件；R2 综合/R3 由审核会话按 docs/10 执行，`p1` tag 由 R3 通过后创建。
