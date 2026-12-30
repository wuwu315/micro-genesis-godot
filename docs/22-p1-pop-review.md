# P1-Pop 审核记录（R2-Pop，D1–D3/E2）v1.0

> 日期：2026-12-30 ｜ 审核对象：`p1/pop`（实现 `acac4d6` + `8f74108` + `78c247f` + `132ac2f`；报告/契约 `1c6a66b`） ｜ **结论：通过（PASS）——P1-Pop 必要审核通过，Pop 层 D1–D3/E2 验收通过**
> 审核人：Lead（由审核会话执行） ｜ 依据：[P1 总任务](11-p1-brief.md)、[P1-Pop 工作文档](14-p1-pop-brief.md)、[Pop 接口 docs/20](20-p1-pop-interface-addendum.md)、[Pop 报告 docs/21](21-p1-pop-report.md)、[Eco 审核 docs/19](19-p1-eco-review.md)、[审核会话文档](10-review-session-brief.md)

## 1. 范围与对象

- 分支 `p1/pop`（自 `p1/eco` HEAD `2fcacec` 建，含 `p0/data`、Eco 层已通过 R2-Eco、`p1-observer-r1` 在独立分支 `p1/observer`）。
- 提交：`acac4d6`（D1–D3/E2/多势力/存档/测试主体）、`8f74108`（多聚落人口上限分区）、`78c247f`（人口分散/跨区聚落/冬季失温睡眠餐食修复/采集者+浆果库）、`132ac2f`（采集者每趟产量 2、第二年冬季稳定）、`1c6a66b`（docs/20、docs/21 与状态）。
- `git diff 2fcacec..1c6a66b --name-status`：21 个文件（`data/population.json` 新、`scripts/sim/population_systems.gd` 新 3456 行、`scripts/sim/population.gd`/`entities.gd`/`pathfinding.gd`/`rng_streams.gd`/`sim.gd`/`save.gd`/`content_registry.gd` 的 Pop 接线、3 个新测试 + `.uid`、4 个 `.uid`、docs/20/21、docs/14 状态行、README/docs/README 状态）；代码提交 `132ac2f` 16 文件约 +6050/−46。
- 受保护路径零改动：`scripts/main.gd`、`scenes/**`、`assets/**`、`tools/**`、`project.godot`、`data/races.json`、`data/ecology.json`、`data/buildings.json`、`scripts/sim/ecology.gd`、`faction.gd`、`economy.gd`、`race.gd`、`docs/00`–`docs/13`、`docs/15`–`docs/19`、旧测试断言。`docs/14` 仅第 1 行状态更新（已核对 diff）。`git diff --check` 通过；审核时工作树干净（审核会话临时探针/截图已清理）。
- 本审核为 **P1-Pop 必要（R2-Pop）审核**，不是 P1 最终验收（`p1` tag 仍待 R3）；Observer H1–H3/A7/J1 与 `p1/observer` 的合并在 R2 综合处理。

## 2. 验证

### 2.1 全量回归 / 自测（审核会话独立复跑，2026-12-30，`APPDATA=D:\creative\tmp\godot_appdata`，Godot 4.7.2-stable，i7-12650H）

| suite | 结果 | 耗时 |
| --- | --- | --- |
| `tests/test_sim.gd`（headless） | **206/0** | 55.7s |
| `tests/test_core.gd`（headless） | **131/0** | 19.6s |
| `tests/test_world.gd`（headless） | **97/0** | 15.7s |
| `tests/test_faction.gd`（headless） | **137/0** | 15.4s |
| `tests/test_data.gd`（headless） | **63/0** | 1.4s |
| `tests/test_ui.gd`（窗口，`--quit-after 30000`） | **126/0** | 28.1s |
| `tests/test_ecology.gd`（headless） | **154/0** | 169.1s |
| `tests/test_population.gd`（headless，新增） | **129/0** | 114.4s |
| **合计** | **1043/0** | — |

- P0 760/0 + Eco 154/0 保持；与报告 1043/0 一致；旧测试断言未改；`git diff --check` 通过。

### 2.2 基准 `tests/bench_population.gd`（复跑）

配置：`--seconds=60 --population=500 --seed=20261229 --hz=5`；Godot headless。

- **polities=1**：worldgen+attach 1082.0ms；`steps_stable=1790`；**mean 2.8237ms、p50 1.1250ms、p95 3.9310ms、max 57.7870ms**；`budget PASS`；`alive=500`、`households=250`、`homeless=0`；`system_count=12`；`ecology ledger_ok=true`；`food_security ok=true`。
- **polities=3**：worldgen+attach 801.6ms；**mean 2.8592ms、p50 1.1250ms、p95 4.0610ms、max 58.8300ms**；`budget PASS`；`alive=500`（human/fairy/orc 167/167/166，三聚落）；账本 ok；三聚落 food_security ok（per_capita 9.68/11.34/10.77）。
- 与报告 2.7082/2.4885ms 的差异在环境波动内；两者均 **≤8ms PASS**；500 人无删减/聚合。

### 2.3 2 游戏年长跑（独立复跑，5Hz，500 人，3 势力）

命令：`tests/longrun_population.gd -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25`。

- **`LONGRUN_POPULATION end checks=96 failed=0 elapsed_s=1734.8`**（本机 28.9 分钟）；`PERF steps=432000 mean_ms=4.0128 p50=1.2280 p95=11.7320 max=592.0680`（报告记录为 mean 4.5414/p95 17.01/max 1740.5ms，差异来自当时并行负载；两者 mean 均 ≤8ms）。
- 检查点 D26/D51/D76/D101/D126/D151/D176/D201 全部 `eco_ok=true`、食物非负、无人在 A 家在 B、无跨族配偶/监护、户/配偶/亲子引用一致；D201 **人口 496（min 492、max 500）**，三族 **fairy 167 / human 167 / orc 162**，儿童/成年/老年 42/289/165，`homeless=0`；`births=1235/deaths=1239`（老死 1130、饿死 82、力竭 23、病 4、冷死 0、孤儿监护 0）；`berries_foraged=86508`、`berry_stock_consumed=83670`、`meals_consumed=495`；D201 末期仍有 hunger≥90 124 人、health<30 24 人（冬季饥饿余波）。**与报告 §7.2 的最终结果一致。**

### 2.4 独立探针（2 个临时脚本，运行后已删除）

- **探针 A（23/23 通过）**：
  - 门控：legacy 默认 6 系统/v1/无 pop；默认大世界 12 系统/v2/无 pop；Eco-only 11 系统/v4/无 population 块；默认大世界上 `enable_population()` 自动启用 Eco 并登记 `population.core`；Pop 大世界 12 系统/v4 含 `population` 块。
  - 只读：依次调用 `population_person/history/households/employment/stock/overview/race_summary/causes/food_security/work_status/job/recipe/item_definitions` 后 `to_save_dict()` 签名（含 RNG）逐字节不变。
  - 确定性：同种子同操作 6s 签名一致；不同种子不同；v4 Pop 存档 round-trip 签名逐字节一致，续跑 4s 一致且 Eco 账本 ok；篡改户成员（未知 pid）的 v4 被拒绝且目标状态不变。
  - **E-R2-6**：死亡前给居民 `held_wood=3/held_stone=2/held_iron=1`，`_kill_person` 后对应聚落木/石/铁库存恰增加 3/2/1、个体移除、Eco 账本 ok。
  - **E-R2-2（蓝图路径）**：森林/浆果区 `place_blueprint_at_tile` 成功后 disturbance 增量等于清除的立木/浆果、harvest 不变；下一 ecology tick 账本 ok。
  - 不变量：12s 后 `population_overview` 人口与存活个体一致；户成员存在且同聚落同房；配偶互指同族、健康/饥饿在范围、无人在 A 家在 B；Eco 账本 ok。
  - 多势力（60 人/3 势力）：3 势力/3 聚落、`caps` 总和 500、势力领土唯一覆盖 6 区、聚落 `region_id=-1` 跨区、6 区均有人口。
- **探针 B（5/5 通过，覆盖报告 §5.3 未自动化的 `_complete_site` 路径）**：构造带立木/浆果的合成居民自建工地，调用 `Population._complete_site` 后成功建成房屋；Eco disturbance 增量等于清除资源、harvest 不变；下一 ecology tick 账本 ok。→ **E-R2-2 两条路径（蓝图落位 + `_complete_site`）均独立验证，不双计。**

### 2.5 代码/文档核对

- `Sim.place_blueprint_at_tile` 在成功清地后调 `ecology_note_building_clearing`；`Population._complete_site` 在清地后按实际清除量调同一接口（`ecology.gd` 内部 `is_active` 守卫）；死亡先退回 held 资源（`population_systems.gd` L1657–1666）。
- `Save` 仍 v4，`population` 为可选块；缺块按 Pop 关闭处理；读档校验先于状态提交；旧 v4/旧档 RNG 流清理；`world_config` 默认键集不变；`main.gd` 零改动。
- `docs/20` 接口与 `docs/21` 报告一致；报告 §11 开放项按 §4 处置。

## 3. 发现

| ID | 严重度 | 位置 | 问题/说明 | 处置 |
| --- | --- | --- | --- | --- |
| P-R2-1 | Non-blocking（范围/设计） | `population_systems.gd`、`docs/20` §3/§10 | 未新增 3×3 工坊/可见生产建筑；工艺/炊事/学者/渔猎牧以自家门廊为工作点（工作地点/通勤简化）；J1 最小资产/建筑与 H3 展示归 Observer。 | 作为 **P1 最小实现接受**；J1/Observer 或 P2 补可见工坊/资产；R3 如要求可见建筑再扩展（不阻塞 R2-Pop）。 |
| P-R2-2 | Non-blocking（已知限制） | `population_systems.gd` `_raw_wood_cap`；`docs/20` §3/§10 | Pop 伐木入库不受 v1 `settlement_wood_capacity` 4 格上限阻挡，使用 `raw_wood_cap=250`（500 人）软上限；F1 容量函数未改。 | 作为 P1 原型接受（500 人夹具已占满可建格）；R3 若要求严格 F1 容量需 J1/新仓建筑或 P2 调整。 |
| P-R2-3 | Non-blocking（平衡原型） | `data/population.json`；`docs/21` §3.7/§7.2 | 采集者（share 0.28，`forage_yield=2`）+ 浆果库（2400/聚落）、`ambient_body_scale=0.06` 等为冬季稳定引入的原型平衡；2 年长跑年末 496（min 492），累计饿死 82、力竭 23、冷死 0；D201 仍有 124 人 hunger≥90、24 人 health<30。 | **接受为 P1 原型平衡**；冬季饥饿余波为已知限制，R3 可按需调参（浆果库容/采集效率/Eco 冬季再生），不阻断 R2-Pop。 |
| P-R2-4 | Non-blocking（设计规则） | `population_systems.gd` 多势力/`_init_caps`；`docs/20` §2/§10 | 多势力下聚落跨区（`Settlement.region_id=-1`）、领土 `[0,3]/[1,4]/[2,5]`、人口上限按聚落分区（500/3 → 167/167/166，总和 500）；改变 P0 单区聚落假设。 | 接受为 P1 规则；Observer H2/H3 与 Integration 需按 `region_id=-1` 处理区域归属；P2 F2/F3 若改规则须走契约变更。 |
| P-R2-5 | Non-blocking | `docs/20` §4/§10 | 无独立口渴/饮水状态；D1 任务/设计纲要未列，Eco 水文/季节经温度与食物链生效。 | 接受；如需饮水需求另立契约/P2 D5。 |
| P-R2-6 | Non-blocking（R3 条件） | 长跑 PERF；`docs/21` §11.11 | 2 年长跑 mean 4.01ms ≤8ms，但 p95 11.73ms、max 592ms（报告并行跑时 17.01/1740ms）；60s 基准 PASS。UI 60 FPS 与 H3 展示未在本分支测。 | R3 需在合并 Observer 后复测 UI 60 FPS/长跑预算并优化饥饿潮寻路/GC 尖峰；不阻塞 R2-Pop。 |
| P-R2-7 | Non-blocking（后续） | — | H3/Observer/A7/J1、I3 v1–v3→v4 迁移、UI 入口启用 Eco+Pop 不在 Pop 写范围。 | 转入 P1-Integration / `p1-observer` / R2 综合（见 §5）。 |
| P-R2-8 | Minor（测试覆盖说明） | `tests/test_population.gd` §5.3 | 轻病/工伤 RNG 触发概率路径未构造确定性事件测试；`_complete_site` 清地未在仓库自动化测试中（本次审核用独立探针 B 5/5 补齐验证）。 | 建议在 R2/R3 补稳定事件测试；本次已独立探针覆盖，不阻塞。 |

**无 Blocker / Major open 项。** 报告披露的 E-R2-2（清地归因）与 E-R2-6（死亡携带物）已由 Pop 接线并经测试 + 独立探针关闭。

## 4. 对 docs/20 / 报告 §11 开放项的 Lead 决定

1. Pop 依赖 Eco（启用 Pop 自动启用 Eco，v4）：**接受**。
2. v4 可选顶层 `population` 块（不升 v5，旧 v4/Eco-only 兼容）：**接受**；Integration 按此合并。
3. Pop 原料仓容 `raw_wood_cap` 暂不严格受 F1 容量约束：**接受为 P1 已知限制**（见 P-R2-2）。
4. 工艺/炊事/学者/渔猎牧以户门廊为工作点、无新 3×3 工坊：**接受为 P1 最小实现**；J1/Observer 负责最小资产/可见工坊，R3 视需要扩展（见 P-R2-1）。
5. 无独立口渴/饮水：**接受**（D1 未列）。
6. 轻病/工伤为低概率渐进事件、D5 完整疾病/事故留 P2；继承仅房屋产权/户主+聚落库存、孤儿不转户、再婚仅丧偶无子女：**接受为 P1 最小 D2/D1**。
7. 多势力仅容器/区域/个体/库存独立，无 F2–F5/G1–G3：**接受**。
8. H3/Observer 未接入、I3 未迁移：**转入 R2 综合/Integration**（不属 Pop 缺陷）。
9. **E-R2-2 / E-R2-6：关闭**（Blueprint + `_complete_site` 两条清地路径与死亡退回均验证，不双计，账本守恒）。
10. 性能：60s 基准（1/3 势力）**通过**；2 年 5Hz 长跑 mean 通过且 96/0 不变量通过；p95/尖峰与 UI 60 FPS 列为 **R3 复测/优化条件**。
11. 人口上限按聚落分区（caps 总和=全局 500）、跨区聚落/领土、区域负载均衡婚配：**接受为 P1 规则**（见 P-R2-4）；P2 重新设计需契约变更。
12. 采集者 + 浆果库 + `forage_yield=2` + `ambient_body_scale=0.06` 等平衡原型：**接受为 P1 食物储备原型**（见 P-R2-3）；两年冬季压力作为已知限制记录，R3 可调参。
13. **docs/20 冻结为 P1-Pop 补充契约 v1.0-frozen（2026-12-30）**；待 `p1-lead`/Integration 将 docs/17 + docs/20 并入 P1 总契约/合并分支；最终 `p1` tag 待 R3。

## 5. 结论

**通过（PASS）——P1-Pop 必要审核（R2-Pop）通过，Pop 层 D1–D3/E2 验收通过。**

- 回归/自测 **1043/0**（P0 760 + Eco 154 + Pop 129）；`bench_population` 1/3 势力均 **PASS**（mean 2.82/2.86ms）；独立探针 **28/28**；2 年 5Hz 3 势力长跑 **96/0**，年末 496 人（min 492）；E-R2-2/E-R2-6 关闭。
- 不创建 `p1` tag、不合并分支（最终 `p1` tag 待 R3；与 `p1/observer` 的合并由 `p1-lead`/Integration 执行）。
- **下一步**：新建 `p1-lead` 集成会话/角色（**工作文档见 [docs/23](23-p1-lead-brief.md)**），自 `p1/pop`（已含 Eco）建集成分支并合入 `p1/observer`（R1 通过、tag `p1-observer-r1`），处理 docs/README 等冲突与 I3 v1–v3→v4 迁移；随后交回 `p1-observer` 完成 H1/H2 入口启用 Eco+Pop（`ecology:true`、`population_systems:true`）、H2 生态/种族/职业模式、H3 观察台/因果链/区域面板与 A7/J1；再执行 **R2 综合**（合并后全量回归、500 人基准、UI 60 FPS、5Hz 2 年长跑复测）→ **R3 最终验收**（docs/11 §3.3 全项、`p1` tag、P2 放行）。

## 6. 后续审核队列（更新）

| 审核 | 触发 | 重点 | 状态 |
| --- | --- | --- | --- |
| R0 P0-Data F1-R2 | `7bffd06` | F1-R2/760 | 已完成（通过，docs/09 §9） |
| R1 P1-Observer H1/H2 | `p1/observer` `9ad4f71` | H1/H2、811/0、UI 性能 | 已完成（通过；docs/16，在 `p1/observer` 分支） |
| R2-Eco（B2/C1–C4） | `p1/eco` 报告 `f491fbd` + E-R2-1 修复 `789f2b5` | 账本/失败原子性/v4/2 年长跑 | Eco 层通过（docs/19 §7）；docs/17 已冻结 |
| **R2-Pop（D1–D3/E2，本次）** | `p1/pop` 报告 `1c6a66b` | 1043/0、基准、探针、2 年 5Hz 长跑、E-R2-2/E-R2-6 | **通过（2026-12-30）**；本文件 |
| R2 综合（合并 Observer+Eco+Pop） | `p1-lead` 集成 + Observer H2/H3/入口完成 | H3 只读/入口启用 Eco+Pop、I3、合并回归、UI 60 FPS、5Hz 2 年长跑 | 待 `p1-lead`/`p1-observer` |
| R3 P1 最终验收 | P1 全部交付 | docs/11 §3.3 全项、`p1` tag、P2 放行 | 未开始 |
