# P0-Data Lead 审核意见 v1.0

> 日期：2026-12-29 ｜ 审核对象：`p0/data` 分支（`6be8c39` / tag `p0d-m5-handoff`），[docs/08 报告](08-p0-data-report.md) v1.0  
> 审核人：Lead ｜ **结论：暂缓验收（Conditional hold）**；不创建 `p0-data` tag；I-D01～I-D05、I-D07 原则通过，**I-D06 待 F1 区域归属不变量修复后复审**。  
> 依据：[P0-Data 任务文档](07-p0-data-brief.md) ｜ [接口契约](03-p0-core-interface-contract.md) ｜ [P0-Core 报告](04-p0-core-report.md) ｜ [P0-World 报告](06-p0-world-report.md)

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
| **最终** | **暂缓验收**：修 F1-R1（区域归属不变量）并补测试后复审；通过后再建 `p0-data` tag、合并 I-D01～I-D07 到 `docs/03` |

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
