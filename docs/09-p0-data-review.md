# P0-Data Lead 审核意见 v1.2（含 2026-12-30 复审与 R0 验收）

> 日期：2026-12-29 初审；2026-12-30 复审；**2026-12-30 R0 复审/最终验收通过** ｜ 审核对象：`p0/data`（初审 `6be8c39` / `p0d-m5-handoff`；复审 `69cb1d0` + 报告 `8c75b8f` v1.1；R0 `7bffd06` + 报告 `7484e2f` v1.2）
> 审核人：Lead（R0 由审核会话执行） ｜ **结论：通过（PASS）——F1-R1/F1-R2 修复与 P0-Data 最终验收通过；I-D01～I-D07 全部并入 `docs/03` §14；`p0-data` tag 指向最终验收提交。** R0 证据见 §9；§7、§8 的“暂缓/待审”为历史记录。
> 依据：[P0-Data 任务文档](07-p0-data-brief.md) ｜ [接口契约](03-p0-core-interface-contract.md) ｜ [P0-Core 报告](04-p0-core-report.md) ｜ [P0-World 报告](06-p0-world-report.md) ｜ [审核会话工作文档](10-review-session-brief.md)

## 1. 审核结论摘要

| 项 | 结论 |
| --- | --- |
| 范围/边界 | **通过**：仅 F1/E1 相关文件；`main.gd`、旧测试、`docs/00`–`docs/06`、`project.godot`、`scenes`、`assets`、`tools`、预览图均未改；无 P1/P2 行为 |
| 测试回归 | **通过**：Lead 复跑 `test_sim` 206/0、`test_core` 131/0、`test_world` 97/0、`test_faction` 110/0、`test_data` 63/0、`test_ui` 126/0 = **733/0** |
| 性能 | **通过**：Lead 复跑 500 人/6 区/60s/5Hz：均值 **1.63ms**、p95 **5.89ms**、max **80.5ms**、`budget mean_ms_budget=8.0 PASS`、500 人存活；与报告及 P0-World 的波动范围一致 |
| F1 模型/默认映射/多势力 | **基本通过，但区域归属不变量有阻塞缺陷**（见 §2） |
| E1 三族数据 | **通过**：human/fairy/orc 数据、校验、默认 human、多种族成员/势力；未接入行为；原型数值标注待平衡 |
| 存档 v3/兼容 | **策略通过，但读档校验缺区域归属交叉校验**（见 §2） |
| 范围守门/文档 | **通过**（`.uid` 小项见 §3） |
| **最终（初审）** | **暂缓验收**：修 F1-R1（区域归属不变量）并补测试后复审；通过后再建 `p0-data` tag、合并 I-D01～I-D07 到 `docs/03` |
| **复审（2026-12-30）** | **F1-R1 通过；仍暂缓验收**：残留 F1-R2（`create_settlement` 失败原子性，见 §7）；修复并补测试后通过 |
| **R0（2026-12-30）** | **通过（PASS）**：F1-R2 修复通过；全量 760/0；独立探针 29/29；基准 PASS；I-D01～I-D07 并入 `docs/03` §14；创建 `p0-data` tag（证据见 §9） |

## 2. 阻塞发现：F1-R1 区域归属不变量未在所有入口/读档强制

**问题**：docs/08 §3 声称“同一区域只能属于一个势力”；I-D06 承诺 `region_owner`/`Faction.region_ids`/`Settlement.region_id` 的区域归属。但当前只有 `set_faction_region` 的部分路径与 `create_settlement` 做了校验，**以下入口可破坏不变量**：

### F1-R1-a `create_faction({"region_ids": [...]})` 绕过区域独占/占用校验

- 位置：`scripts/sim/faction.gd` `create_faction()`（`regions_v` 循环仅校验索引有效并 append 到 `f.region_ids`，未检查 `region_owner`/他势力聚落）。
- 复现（Lead 临时探针，`configure_big_world(population=0)`）：
  - `A = create_faction({region_ids:[0]})`、`B = create_faction({region_ids:[0]})` → 均 `ok=true`，`region_owner(0)=2`，**A.region_ids=[0] 且 B.region_ids=[0]**（两个势力同时拥有区域 0）。
  - `C` 在区域 2 建聚落后，`D = create_faction({region_ids:[2]})` → 均 `ok=true`，**C/D 同时拥有区域 2**，且该区域上还有 C 的聚落。
- 影响：`region_owner()` 返回哪一个势力取决于字典遍历顺序；`Faction.region_ids` 歧义；P2 势力 AI/外交/领土无法在此之上可靠构建。

### F1-R1-b `set_faction_region(fid, rid, owned=false)` 可在区域仍有该势力聚落时“放弃”归属

- 位置：`scripts/sim/faction.gd` `set_faction_region()` 的 `owned=false` 分支只 `erase`，不检查该区域上是否有该势力聚落。
- 复现：`C` 聚落位于区域 2 且区域 2 属于 C；`set_faction_region(C, 2, false)` 返回 `ok=true`；结果 `C.region_ids=[]`，但 `C` 的聚落 `region_id` 仍为 2；`region_owner(2)` 变为 0（或另一个重复声称该区域的势力）。
- 影响：聚落所在区域不再属于其势力；与“聚落 → 势力 → 区域”一致性冲突；后续 `create_settlement`/`set_settlement_region` 的冲突判断会被污染。

### F1-R1-c v3 读档未校验跨势力区域归属/聚落-区域一致性

- 位置：`scripts/sim/save.gd` `_parse_factions_and_settlements()`：校验了区域索引范围、同一势力内 `region_ids` 去重、`settlement_ids`/`capital_id` 引用、聚落→势力引用等；**未校验**多个势力是否重复声明同一区域、每个 `Settlement.region_id` 是否归属于其 `faction_id`、区域上是否存在他势力聚落。
- 复现：上面 a 的重复区域状态 `to_save_dict()` → `version=3`；另一 `Sim` `load_from_save_dict()` → **`ok=true`**，`region_owner(0)=2`，A/B 仍同时拥有区域 0。
- 影响：损坏/手工改写的 v3 存档可加载并保留不一致状态；与 F1 的“状态模型”承诺不符，P2 直接以此为真。

### 修复要求（F1-R1）

1. **统一区域归属校验**：建议在 `faction.gd` 内提供一个共享的 `_region_claim_conflict(sim, fid, rid)`/`_set_region_owner` 辅助；以下入口全部走它：
   - `create_faction({"region_ids": ...})`：要么**拒绝**已属他势力/存在他势力聚落的区域（推荐，新建时不做抢占转移；或明确为“同 set_faction_region 规则”但不得静默重复拥有）；无主且无他势力聚落的区域可自动归属；
   - `set_faction_region(..., owned=false)`：若该区域仍有本势力聚落，**拒绝放弃**（错误原因提示先迁移/移除聚落），或明确把聚落 `region_id` 置 `-1`/迁移并保持状态一致；不要留下“聚落区域无主/属他势力”；
   - `set_settlement_region`/`create_settlement` 继续做占用检查，并检查 `set_faction_region` 返回值，避免忽略失败后仍写 `region_id`。
2. **读档校验**：v3 `_parse_factions_and_settlements` 增加交叉校验（至少）：
   - 同一区域最多被一个势力 `region_ids` 声明；违反→可读错误并拒绝；
   - 每个 `Settlement.region_id != -1` 时，区域所有者必须等于该聚落的 `faction_id`，且区域上不得有他势力聚落；违反→拒绝；
   - `set_faction_region` 的一致性语义与读档校验保持一致（不要出现 API 允许但读档拒绝的自产状态）。
3. **补测试**（新测试加入 `tests/test_faction.gd`，并把 `test_faction` 数量/总测试数更新到报告）：
   - `create_faction` 指定已被他势力拥有/有他势力聚落的区域 → 拒绝；无主区域 → 自动归属且 `region_owner` 唯一；
   - `set_faction_region(..., false)` 在区域仍有本势力聚落时 → 拒绝，状态不变；无聚落时可放弃；
   - v3 存档：重复区域声明、聚落区域属他势力/无主、区域上有他势力聚落 → 拒绝且不污染当前状态；
   - 合法多势力区域/聚落/读档路径保持通过。
4. **文档**：更新 `docs/08` §3/§9 I-D06 的措辞与测试/数量；修复后再交 Lead 复审。
5. **复审**：复跑 206+131+97+110+63+126（及新增后总数）+ 500 人基准；确认 `git diff` 范围；Lead 通过后再创建 `p0-data` tag、把 I-D01～I-D07 并入 `docs/03`。

## 3. 非阻塞意见（建议一并处理/记录，不单独阻塞）

1. **`assign_person_to_settlement` 不迁移 `home_id`/房屋**：居民可被分配到新聚落，但 `home_id` 与房屋 `settlement_id` 仍留在原聚落；`homeless_count`/`settlement_stats` 会出现“人在 A、家在 B”。F1 作为数据模型可接受，但请在 `docs/08` §3 已知限制中明确，并由 P1 D2 定义家庭/搬迁规则；或补一个 `assign_home`/搬迁辅助。
2. **`.uid`**：报告 §8 称“无 `.uid` 新文件”，但实际运行测试后工作树出现 `scripts/sim/faction.gd.uid`、`scripts/sim/race.gd.uid`、`tests/test_data.gd.uid`、`tests/test_faction.gd.uid` 4 个未跟踪文件。P0-Core/P0-World 均跟踪 `.uid`；请随修复提交或以明确策略忽略，并更新报告。
3. **`Faction.culture` 默认值用 `"human"`（种族 id）**：作为 P2 文化原型占位可以，但请勿让后续把“文化”与“种族”混为一体；P2 E4 再定文化 id。
4. **运行时 tick 只驱动默认势力/聚落；`sim.compute_stats()` 仍是世界视角；自然迁入/石铁入库仍按默认语义**：报告已如实列为已知限制，P1/P2 需按计划收敛；本次不阻塞。
5. **黄金轨迹**：P0-Core 的黄金轨迹仍未复现；与 P0-Data 无关，维持既有风险记录；不因本次审核改变。
6. **I-D05 默认统计过滤**：实现与测试通过；`main.gd` 零改动、206/126/97 回归通过；同意该方向。

## 4. I-D01～I-D07 审核意见

| 项 | 意见 |
| --- | --- |
| I-D01 新 `factions`/`settlements` 容器与门面 API、全局属性转发 | **原则通过**（测试/兼容通过；随 F1-R1 修复后随整体验收合并） |
| I-D02 实体 `race_id/settlement_id/faction_id` 字段 | **原则通过** |
| I-D03 存档版本策略（v1/v2/v3、接受 1/2/3） | **原则通过**；但须补 F1-R1-c 的交叉校验 |
| I-D04 `data/races.json` 与 Content/Sim race 访问器 | **通过**（数据/校验/无行为；原型数值待 P1 E2 调整） |
| I-D05 默认统计按默认聚落/势力过滤 | **原则通过**（legacy 回归/性能通过；多势力 tick 留给 P1/P2） |
| I-D06 区域归属 API/领土 | **待修**：F1-R1-a/b/c 修复并通过复审后通过 |
| I-D07 默认名称常量、culture/relations/tags 预留 | **通过**（纯预留，无行为） |

> 以上 I 项在 `p0-data` 验收通过后统一并入 `docs/03` addendum；当前 `docs/03` 未改，符合 P0-Data 任务书“先记录 docs/08 §9、经 Lead 批准后合并”的要求。

## 5. 审核方法与证据

- **范围**：`git diff --name-status 2f75de2..HEAD`：16 个文件；受保护路径（`scripts/main.gd`、`tests/test_sim/core/world/ui`、`project.godot`、`scenes/`、`assets/`、`tools/`、`docs/00`–`docs/06`）diff 为空；`git diff --check` 通过。
- **测试**（Lead 复跑，2026-12-29，`APPDATA=D:\creative\tmp\godot_appdata`）：`SIM 206/0`、`CORE 131/0`、`WORLD 97/0`、`FACTION 110/0`、`DATA 63/0`、`UI 126/0`（`--quit-after 12000`）；合计 **733/0**。
- **基准**（Lead 复跑，同一环境）：`bench_world --seconds=60 --population=500 --seed=20261229 --hz=5` → mean **1.6337ms**、p50 **0.8060ms**、p95 **5.8900ms**、max **80.5120ms**、500 人存活、`budget PASS`；与报告 1.53/1.43ms 及 P0-World 1.43–1.48ms 的波动一致，不显著恶化。
- **定向探针**（Lead，工作区外/临时，已清理）：
  - `CREATE_CONFLICT`: A/B 同时拥有区域 0（`owner0=2`，A=[0], B=[0]）；
  - `CREATE_OVER_SETTLEMENT`: D 在 C 聚落所在区域 2 上同时拥有区域（C/D 均 [2]）；
  - `ABANDON`: C 放弃区域 2 后 `C.region_ids=[]`，但 C 聚落 `region_id=2`；
  - v3 round-trip：重复区域拥有关系 `to_save_dict()` → `load_from_save_dict()` 返回 `ok=true`。
- **代码阅读**：`faction.gd`、`race.gd`、`sim.gd` 属性转发、`economy/technology/population` 默认过滤、`save.gd` v3、`content_registry.gd` races、`data/races.json`、`test_faction.gd`/`test_data.gd` 重点路径。

## 6. 复审清单（P0-Data 修复后）

- [ ] F1-R1-a/b/c 修复；共享校验辅助；`create_faction`/`set_faction_region`/`set_settlement_region`/save 读档均不变量一致。
- [ ] 新增区域归属正/负测试（至少覆盖 §2 修复要求 3）；总数更新并报告。
- [ ] 复跑 206+131+97+110+63+126 + 新测试全绿；500 人 60s 5Hz 基准不显著恶化；`git diff --check`/范围守门。
- [ ] `.uid` 策略处理（跟踪或忽略）；`docs/08` 更新（§3 措辞、I-D06、测试数、`.uid`、已知限制补 `assign_person` 家/房）。
- [ ] Lead 复审通过后：创建 `p0-data` tag；I-D01～I-D07 并入 `docs/03`；通知 P1/P2。
- **本次结论**：**暂缓验收**；不创建 `p0-data` tag；P1 可继续做不依赖 F1/E1 的区域（H1/H2/C1/C2），E2/D2/F1 接入等修复复审通过。

## 7. 复审记录（2026-12-30）

### 7.1 审核范围与验证

- 复审对象：`p0/data` `69cb1d0`（`p0d-f1r1-fix`）+ 报告 v1.1 提交 `8c75b8f`；对照本文件初审意见与 [docs/08 §3/§9/§12](08-p0-data-report.md)。
- 修复提交范围：`ba3ce6c..HEAD`（`69cb1d0` + `8c75b8f`）仅改 `scripts/sim/faction.gd`、`scripts/sim/save.gd`、`tests/test_faction.gd`、4 个 `.uid`、`docs/08`、`docs/README.md`、根 `README.md`；`scripts/main.gd`、旧测试、`docs/00`–`docs/06`、`docs/03`、素材/场景/工具/预览均未改；`git diff --check` 通过；工作树干净。
- 测试（Lead 复跑，2026-12-30，`APPDATA=D:\creative\tmp\godot_appdata`）：`test_sim` 206/0、`test_core` 131/0、`test_world` 97/0、`test_faction` **130/0**、`test_data` 63/0、`test_ui` 126/0 = **753/0**。新增 20 项断言在 `tests/test_faction.gd` `_test_region_ownership_invariants`。
- `.uid`：`faction.gd`、`race.gd`、`test_faction.gd`、`test_data.gd` 的 `.uid` 已随 `69cb1d0` 跟踪，工作树无未跟踪 `.uid`；符合 P0-Core/P0-World 策略。

### 7.2 F1-R1 修复核验：**通过**

- `create_faction({"region_ids": ...})`：
  - 无主且无聚落区域 → 归属新势力；
  - 已属他势力/区域上存在聚落/含无效区域/混合冲突 → 整体失败，不创建势力、不推进 `next_faction_id`、不部分写入；
  - 代码：`faction.gd` 共享 `_settlement_in_region()`/`_check_region_claim()` + `create_faction` 额外 `region_owner` 检查。
- `set_faction_region(..., owned=false)`：区域仍有本势力聚落时拒绝；迁移聚落后可放弃；与 `set_settlement_region`/`create_settlement` 语义一致。
- v3 读档：`save.gd` 新增交叉校验——同区域多势力声明、同势力 `region_ids` 重复、聚落区域无主/属他势力、区域存在他势力聚落 → 拒绝且不污染当前状态；合法状态 round-trip 通过，v1/v2 兼容保持。
- Lead 探针复核：重复区域 v3 存档 `load_from_save_dict` 现返回 `ok=false`，原因含“多个势力声明了同一区域”/“聚落区域归属不一致”；F1-R1-a/b 探针均被拒绝且状态不变。

### 7.3 残留问题 F1-R2（阻塞验收，范围窄）：`create_settlement` 失败后仍抢占无主区域

- 位置：`scripts/sim/faction.gd` `create_settlement()`：在 `for key in ["wood","stone","iron"]` 的负库存校验**之前**，对无主 `region_id` 调用了 `set_faction_region(sim, fid, region_id, true)`。
- 复现（Lead 探针，`configure_big_world(population=0)`；势力 A id=2；区域 3 原无主）：
  ```
  create_settlement({"faction_id": 2, "region_id": 3, "wood": -1})
  → ok=false, reason="wood 库存不能为负数。"
  → 但 region_owner(3)=2，faction(2).region_ids=[3]；聚落未创建。
  ```
- 影响：**API 返回失败却留下区域归属副作用**；违反“失败不污染”的 API 一致性。它没有破坏“同一区域只属一个势力/聚落区域有主”不变量（区域可属于尚无聚落的势力），因此严重度低于 F1-R1，但仍不应带入 `p0-data` 验收；现有负库存测试只用默认 `region_id=-1`，未覆盖。
- 修复要求：
  1. 把 `wood/stone/iron` 等所有可能失败的校验移到区域归属/创建动作**之前**；或任何 claim/写入后失败时回滚；确保失败后 `region_owner`、`faction.region_ids`、`next_settlement_id`、`settlements` 均不变化。
  2. `tests/test_faction.gd` 增加负例：无主区域 + 负库存（或其它失败项）→ 返回失败且区域无主/势力区域列表不变/无新聚落。
  3. 更新 `docs/08` §7/§9/§12 的测试数与“失败不污染”表述；复跑 206+131+97+130+63+126（及新增后总数）；报告更新；提交后交复审。
  4. 复审通过后：创建 `p0-data` tag；I-D01～I-D07 并入 `docs/03` addendum；通知 P1/P2。

### 7.4 其他复审意见

- `assign_person_to_settlement` 不迁移 `home_id`/房屋、`Faction.culture="human"` 占位、多势力运行时 tick 未实现、`compute_stats` 世界视角等，P0-Data 已在报告 §3/§10/§11 披露；作为 P1/P2 已知限制接受，不阻塞。
- 黄金轨迹仍未复现（P0-Core 遗留风险），与 P0-Data 无关。
- I-D01～I-D05、I-D07：初审原则通过，复审无新问题，**保留通过意见**；I-D06 的 F1-R1 部分修复通过，待 F1-R2 这小修后与其余 I 项统一并入 `docs/03`。
- 未发现新的范围/契约/兼容问题；`main.gd` 零改动、旧测试未改、753/0 与基准结论可信。

### 7.5 复审结论

**F1-R1 修复通过；整体仍暂缓验收，仅剩 F1-R2。** 不创建 `p0-data` tag；P1 可继续做不依赖 F1/E1 的 H1/H2/C1/C2；E2/D2/F1 接入待 F1-R2 修复并复审通过。修复量很小（调整 `create_settlement` 校验顺序 + 1–2 项断言 + 报告同步），建议尽快小修后关闭。

## 8. R0 待审输入更新（2026-12-30，历史）

- P0-Data 已提交 F1-R2 修复：`7bffd06`（tag `p0d-f1r2-fix`，`create_settlement` 所有校验先于区域归属/写入）+ 报告 v1.2 `7484e2f`；报告称 760/0（`test_faction` 137）待独立复跑。
- 本文件 §7 的“暂缓/仅剩 F1-R2”是 2026-12-30 复审时的历史结论；R0 审核结果已由审核会话按 [审核会话工作文档](10-review-session-brief.md) 执行并追加为 §9。
- （历史）R0 前 `p0-data` tag 未创建；R0 结果、验收动作与证据见 §9。

## 9. R0 复审记录（2026-12-30）：P0-Data F1-R2 复审 + 最终验收

### 9.1 范围与对象

- 对象：分支 `p0/data`；实现 `7bffd06`（tag `p0d-f1r2-fix`，F1-R2 修复）+ 报告 v1.2 提交 `7484e2f`；审核会话复核时工作树 HEAD 为 `19a99ac`（仅审核文档提交）；`p0-data` 尚未创建。
- 依据：[审核会话工作文档](10-review-session-brief.md) §6 R0、本文件 §7.3、[docs/08](08-p0-data-report.md) v1.2、[docs/07](07-p0-data-brief.md)。
- 范围：`git diff 2f75de2..7484e2f --name-status` 共 23 个文件；受保护路径 `scripts/main.gd`、`tests/test_sim.gd`、`tests/test_core.gd`、`tests/test_world.gd`、`tests/test_ui.gd`、`project.godot`、`scenes/`、`assets/`、`tools/`、根 `preview-*.png`、`docs/00`、`docs/02`–`docs/07` diff 为空；`docs/01` 仅任务状态行（状态维护，已核对 diff 为纯状态行）。F1-R2 修复 delta（`02096d4..7bffd06`）仅改 `scripts/sim/faction.gd`、`tests/test_faction.gd`（+56/−8）；报告更新 `7484e2f` 仅改 `docs/08`、`docs/README.md`、根 `README.md`。
- `.uid`：4 个新 `.uid` 随 `69cb1d0` 跟踪（与 P0-Core/P0-World 策略一致）；工作树无未跟踪 `.uid`/生成物；`git diff --check` 的实现范围通过；审核文档自身的 Markdown 行尾空格已在本轮清理（见 §9.3）。
- 并发：实现会话已冻结 `7bffd06`/`7484e2f`；审核期间无并发写入；R0 审核输出的提交为纯 docs/状态更新。

### 9.2 验证

- 环境：2026-12-30，Windows，Godot 4.7.2-stable（`D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`），`APPDATA=D:\creative\tmp\godot_appdata`，CPU i7-12650H；与报告环境一致。
- 全量回归（审核会话独立复跑，未采信报告自述）：

  | suite | 结果 | 耗时 |
  | --- | --- | --- |
  | `tests/test_sim.gd` | **206/0** | 47.1s |
  | `tests/test_core.gd` | **131/0** | 12.0s |
  | `tests/test_world.gd` | **97/0** | 9.9s |
  | `tests/test_faction.gd` | **137/0** | 9.8s |
  | `tests/test_data.gd` | **63/0** | 0.9s |
  | `tests/test_ui.gd`（窗口，`--quit-after 12000`） | **126/0** | 19.4s |
  | **合计** | **760/0** | — |

  - 与报告 760/0（206+131+97+137+63+126）一致；F1-R2 新增 `_test_create_settlement_atomicity` 7 项均在 `test_faction` 中运行通过；F1-R1 的 20 项仍通过；旧测试文件零改动、无跳过。
- 独立探针（审核会话临时 `tests/_review_probe.gd`，**29/29 通过**；跑完已删除脚本及 `.uid`；`configure_big_world({"seed": 20261229, "population": 0})`）：
  - **F1-R2 失败原子性**：`create_settlement(faction_id=2, region_id=3, wood=-1)`、`stone=-1`、`iron=-1`、多库存同负、未知势力、越界区域（正/负库存）、已属本势力区域+负库存、他势力区域+负库存、他势力区域创建 → 全部 `ok=false`，且 `Save.encode_value(to_save_dict())` 规范签名、`next_settlement_id`、`settlement_count`、`region_owner`、`faction.region_ids` 前后完全一致；失败后合法创建仍成功并正确归属/推进 id。
  - **写入顺序**：代码阅读确认势力/库存/区域有效性/占用/归属校验均在 `set_faction_region` 与聚落写入之前（`scripts/sim/faction.gd` `create_settlement()` L218–L256）；唯一写入前的 claim 调用前 `_check_region_claim` 已通过，claim 失败时无聚落/库存/id 写入。
  - **`set_settlement_region`**：迁入他势力区域失败且签名不变。
  - **F1-R1 关键路径回归**：`create_faction` 重复区域拒绝且 `next_faction_id` 不变；有本势力聚落时 `set_faction_region(false)` 拒绝（状态不变）；聚落迁入无主区域自动归属；无本地聚落后可放弃；v3 坏档（多势力重复声明、聚落区域属他势力、聚落区域无主）拒绝且当前状态签名不变；合法 round-trip 通过。
  - **全局不变量**：同一区域至多一个 owner；每个 `region_id != -1` 的聚落其区域 owner == 聚落 `faction_id`。
- 基准（审核会话独立复跑，`bench_world --seconds=60 --population=500 --seed=20261229 --hz=5`）：worldgen 426.2ms；`steps_stable=1790`；**mean 1.5699ms、p50 0.6970ms、p95 5.9470ms、max 78.2490ms**；`budget: mean_ms_budget=8.0 PASS`；`alive=500`；`path_calls=5928`（与基线一致）；静态内存增量 14.55MB。落在参考波动区间（mean 1.43–1.67ms、p95 5.67–6.82ms、max 67.5–80.5ms）内，无显著恶化；F1-R2 仅改创建入口校验，不在 tick 热路径。
- 文档/一致性：报告 760/0 与实测一致；注：`docs/09`/`docs/10` 审核文档存在行尾空格（仅文档卫生）；报告已披露的已知限制（`assign_person_to_settlement` 不迁移 `home_id`/房屋、多势力 tick 未实现、`compute_stats` 世界视角、`Faction.culture` 占位）保留且与代码一致；未发现关键声明不实。

### 9.3 发现

| ID | 严重度 | 位置 | 问题/复现 | 期望/影响 | 修复要求/测试 |
| --- | --- | --- | --- | --- | --- |
| R0-N1 | Minor | `docs/09`、`docs/10` | 审核文档头部行尾双空格，`git diff --check` 报 trailing whitespace | 仅文档卫生，不影响实现/测试/契约 | 已随本次验收提交清理；最终 `git diff --check` 通过 |
| R0-N2 | Non-blocking | `docs/08` §5/§9/§11/§12 | 状态文本仍写“待 Lead 复审”“I-D06 待 R0” | 状态滞后 | 已随本次验收更新为通过/已并入 `docs/03` §14 |
| R0-N3 | Non-blocking | 全局 | 已知限制：非默认势力不运行 tick；`assign_person_to_settlement` 不迁移住房；`compute_stats`/自然迁入/石铁入库仍为世界/默认语义；`Faction.culture` 用 `human` 占位 | 已披露、属 P1/P2 范围 | 留给 P1/P2；不阻塞 R0 |

**无 Blocker / Major open 项。**

### 9.4 结论

**通过（PASS）——P0-Data F1-R2 复审与最终验收通过。** 对照 [审核会话工作文档](10-review-session-brief.md) §6.3：

1. **F1-R2 修复**：通过（代码顺序 + 独立探针 + 7 项新断言）；失败后 `region_owner`、`faction.region_ids`、`next_settlement_id`、`settlements` 均不变；合法创建/迁移/放弃/读档路径不回归。
2. **测试**：760/0（206+131+97+137+63+126）全绿；旧断言未改/未跳过；UI 126；F1-R1 20 项通过；`git diff --check` 在验收提交前通过（文档行尾空格已清理）。
3. **范围**：仅 F1/E1 必要文件与状态文档；`main.gd` 零改动；旧测试、`docs/00`、`docs/02`–`docs/07`、`docs/03`、素材/场景/工具/预览未动；无 P1/P2 行为；`.uid` 策略一致；工作树干净。
4. **性能**：500 人/60s/5Hz 基准 PASS（mean 1.5699ms / p95 5.9470ms / max 78.2490ms），无显著恶化。
5. **文档/一致性**：`docs/08` 已同步 F1-R2、测试数/总数、§12 验收结论；已知限制保留；状态表一致。
6. **I-D 项**：I-D01～I-D05、I-D07 通过意见保留；I-D06 随 F1-R2 复审通过；**I-D01～I-D07 统一并入 `docs/03` §14 addendum**。

**通过后动作（已执行/随本验收提交）**：追加本 §9；更新 `docs/08` §12、`docs/README`、根 `README`、`docs/01`、`docs/10` 状态；`docs/03` 新增 §14；创建 `p0-data` tag（指向最终验收提交：代码 `7bffd06` + 报告 `7484e2f` + 本次审核/契约/状态更新；不移动旧 tag）。**通知**：P0-Data 已验收，E2/D2/F1 接入放行；P1 可继续 H1/H2/C1/C2 并实施 E2/D2；P2 在 P1 后基于 F1 扩展；仍不做多势力 tick/外交/军争/种族行为/UI 展示（按范围）。**下一审核队列**：R1（P1 首批 H1/H2/C1/C2 等，待 P1 任务包与首个交付后审核；不提前发明 P1 验收标准）。
