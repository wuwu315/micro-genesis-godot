# P1-Pop 工作报告（D1/D2/D3/E2）v1.0

> 日期：2026-12-30 ｜ 分支：`p1/pop`（自 `p1/eco` HEAD `2fcacec` 建；含 `p0/data` `622cf92`、`p0-data` tag `b90f846`、Eco 层已通过 R2-Eco）
> 代码提交：`acac4d6`（D1–D3/E2/多势力/存档/测试主体）+ `8f74108`（多聚落人口上限分区）+ **`78c247f`（多聚落人口分散/跨区聚落、冬季失温/睡眠/餐食可及性修复、采集者+浆果库食物储备）+ `132ac2f`（采集者每趟产量 2，第二年冬季浆果库/兽人稳定）**；本报告与 docs/20 随后提交
> 状态：**P1-Pop 必要审核（R2-Pop）通过（2026-12-30，见 [docs/22](22-p1-pop-review.md)）——Pop 层 D1–D3/E2 验收通过；E-R2-2/E-R2-6 关闭；docs/20 冻结为 P1-Pop 补充契约 v1.0-frozen**。R2 综合（与 Observer 合并/H3/入口）与 R3 最终验收未开始；`p1` 最终 tag 未创建、未合并 main/P0 分支。
> 契约：[docs/20-p1-pop-interface-addendum.md](20-p1-pop-interface-addendum.md)（Pop 侧实现基线；待 P1-Integration/Lead 会签）。依据：[docs/14](14-p1-pop-brief.md)、[docs/11](11-p1-brief.md)、[docs/00](00-design-outline.md)、[docs/03 §14](03-p0-core-interface-contract.md)、[docs/17](17-p1-eco-interface-addendum.md)。

## 1. 范围与结论

- **完成范围**：
  - **D1**：保留 v1 饥饿/精力/睡眠；新增健康、体温、庇护（在屋内/在自家门廊）、季节/气候与取暖联动、轻病/轻伤（只扣健康/降工效，不随机秒杀）、饥饿/力竭/失温/中暑/病/伤/老死/溺水死因、生命史、Eco 食物（餐食/动物食物）与浆果直食优先级、按聚落按日取暖；不随机秒杀、不破坏 v1。
  - **D2**：初始成年个体按种族年龄分布；3 游戏日成年；老年阈值/老死；同族同聚落婚配（跨族拒绝）；妊娠/出生（健康、饥饿、食物安全、住房、人口上限、同户未成年子女上限、生育间隔）；户/住房/产权并行、继承（配偶→最年长成年成员→最年长未成年子女）、丧偶、孤儿同族监护（保留继承住房、不转户）、携带物退回聚落；整户搬迁/归属一致；Pop 下关闭 v1 自然迁入。
  - **D3**：9 职业（伐木、木匠、工具匠、渔民、猎人、牧民、炊事员、学者、采集者）；岗位需求/编制/空岗/在岗/停工解释；户为生产点/伐木点到树并搬运；采集者到本势力浆果丛采集并存入聚落浆果库（冬季食物储备）；白天工作、夜间收工、寒冷先回家取暖、晚归低精力白天补觉；技能等级/成长；木→木板→工具链、动物食物→餐食链、Eco fish/hunt/raise；缺料/缺工/无树/满仓/浆果库满/生态无可用工作等 blocked 并可重试；工具库存工效加成；研究亲和。
  - **E2**：食量/精力/寿命/繁殖率/力量/敏捷/感知/地形移动亲和/技能倾向/科技亲和/栖息地/森林依赖/污染敏感/社会倾向只读指标，全部由 `races.json` 驱动；无硬编码种族清单；无跨族婚育/混血。
- **多势力/聚落**：`polities` 1–3；自动按区域分组建立 1–3 势力/聚落与领土，归属、户、岗位、库存、食物安全、取暖、工作全部按聚落独立 tick；**聚落跨区（`region_id=-1`）**，自动婚配按区域现有人口均衡选婚房，使 500 人/6 区保持每区约 83 人、两区都属于其聚落（旧实现把全部人口吸到半数区域，导致另一半区域的住房/浆果/野羊/鱼闲置、冬季局部过载）；Eco 工作按成员所在区域汇总，猎/渔/牧可用副区资源。**全局 500 上限按初始聚落人口比例分为每聚落 cap（500/3 → 167/167/166）**，生育只占本聚落名额，避免全球名额被先到聚落抢占导致短寿/低繁殖种族长期被挤出；默认单聚落/无 Pop 路径不变。
  - **Eco/F1 对接与 E-R2**：消费冻结 Eco 食物/取暖/工作/日历与清地接口；E-R2-2 清地在**蓝图落位实际移除处**与 `_complete_site` 接线；E-R2-6 死亡先退回 held 资源；矿/建造/仓库/空屋/蓝图/搬迁按 `settlement_id` 路由。
- **未做/不在范围**：F2–F5、G1–G3、E3/E4、D4、D5 完整、跨族通婚/混血、完整价格/贸易/战斗、UI/H3（Observer）、生态/动物实现、新 3×3 建筑/美术资产、完整疾病/事故、个人财富/技能继承、独立口渴、自动灾害、跨聚落物流、Pop 运行中关闭。
- **结论**：Pop 自测 **129/0**；P0 760/0（含 UI 126）+ Eco 154/0 + Pop 129/0 = **1043/0**；500 人/6 区/5Hz + Pop 1Hz + Eco 1Hz 基准 **mean 2.7082ms（1 势力）/ 2.4885ms（3 势力）≤8ms PASS**；2 游戏年长跑年末 496 人（min 492）、不变量 96/0，详见 §7.2。**待独立 R2/R3 审核；未创建 tag。**

## 2. 变更文件 / 写入边界

| 路径 | 变更 |
| --- | --- |
| `scripts/sim/population_systems.gd`（新，约 3.4k 行） | P1-Pop 主模块：启用/初始化、多势力分配/人口分散、需求/健康/体温、生命周期/家庭/妊娠/死亡/监护、岗位/工作状态机/生产链/采集者、浆果库、Eco 对接、搬迁、保存块/个体 pop 字段解析、只读门面 |
| `data/population.json`（新） | 生命周期/需求/工作参数、4 物品、9 职业、3 配方（独立 schema v1） |
| `scripts/sim/population.gd` | Person 字段初始化后 Pop 钩子；`_decide` 进食/工作/儿童/温度行为；健康/饥饿/精力倍率；`popWork`/`popEat` 状态；E-R2-2 `_complete_site` 清地；按聚落支付/矿/仓库/空屋/蓝图；夜间/死亡/迁入/房屋钩子 |
| `scripts/sim/entities.gd` | Person 新增 P1 字段（默认中性；仅 Pop 启用时使用/入档） |
| `scripts/sim/pathfinding.gd` | `advance_path` 在 Pop 启用时乘种族地形亲和（E2 移动）；legacy/P0 不变 |
| `scripts/sim.gd` | 预加载/状态/系统注册（`population.core` order 100）；`enable_population`/只读门面；F1 assign/race 包装；Pop 死亡路由；E-R2-2 蓝图清地包装；默认大世界/Eco-only 配置键不变 |
| `scripts/sim/save.gd` | v4 可选 `population` 顶层块 + `persons[].pop`；旧 v4 无块兼容；失败不污染校验；旧档移除多余 Pop RNG 流；`world_config` 归一化 |
| `scripts/sim/content_registry.gd` | `population.json` 加载/校验/访问器/镜像；`validate_dataset("population")` |
| `scripts/sim/rng_streams.gd` | 新增 `remove_stream`（仅非 main；读入旧档时清理 Pop 专用流） |
| `tests/test_population.gd`（新，129 项） | Pop 自测（见 §5） |
| `tests/bench_population.gd`（新） | 500 人/6 区/5Hz + Pop/Eco 1Hz 基准 |
| `tests/longrun_population.gd`（新） | 200 日/500 人/5Hz 长跑与不变量 |
| 新增 `.uid` ×4 | 随脚本提交 |
| `docs/20`、`docs/21`、`docs/README.md`、根 `README.md` | 契约/报告/索引/状态 |

**受保护/零改动**：`scripts/main.gd`、`scenes/**`、`assets/**`、`tools/**`、`project.godot`、`data/races.json`、`data/ecology.json`、`data/buildings.json`、`scripts/sim/ecology.gd`、`scripts/sim/faction.gd`、`scripts/sim/economy.gd`、`scripts/sim/race.gd`、`docs/00`–`docs/19`、旧测试断言。共享 hook 仅 `sim.gd`/`save.gd`/`content_registry.gd`/`rng_streams.gd`（+ `population.gd`/`entities.gd`/`pathfinding.gd` 的 Pop 接线）。`git diff --check` 通过。

## 3. 实现摘要与关键决策

### 3.1 启用/调度
- 必须大世界 + `population_systems=true`（或 `enable_population()`）；Pop 依赖 Eco 的食物/取暖/C4，启用 Pop 自动启用 Eco（v4）。默认 legacy、未传 Pop 的大世界、Eco-only 均不注册 `population.core`、不写 Pop 字段、不改存档版本/系统数（6/12/11）。
- 调度：`population.core` 1Hz、order 100（晚于 Eco 15，早于区域个体 210+）；个体移动/饥饿/精力仍 5Hz 区域 tick；工作由 `popWork` 状态在 5Hz 推进。RNG 流 `population`（新生儿性别）与 `lifecycle`（病伤判定）。
- 核心数据：`sim.population_enabled/population_state`；派生缓存 `sim._pop_runtime` 不入档；`Person` P1 字段与户/事件/墓碑/计数入 v4 `population` 块（见 docs/20 §4/§8）。

### 3.2 D1
- 5Hz 饥饿/精力速率乘 `food_need/energy_need` ×阶段系数；1Hz 健康/体温。
- 体温目标：有庇护=`36.5`（缺薪柴时减 1.0）；无庇护=`36.5+(环境温-12)×0.06`，夹 34.8..38.0；环境温=区域主题气候 base_temp+季节 delta；松弛 3/日。失温/中暑/饥饿/力竭/病/伤扣健康；无病伤饥冷热且饥饿<90 时回血 8/日；健康→0 才死，并记录主因；老死按种族寿命；不随机秒杀。`ambient_body_scale` 由 0.12 降为 0.06：0.12 时 500 人冬季野外平均体温约 35.2–35.5、健康按日下滑，叠加食物短缺导致人口雪崩；0.06 时冬季野外约 35.8–36.0℃，失温仅在更冷/无取暖时发生，100 日诊断 cold 死亡 0（仍保留失温机制与测试）。
- 轻病/轻伤：`lifecycle` RNG 每日 0.008/0.006 概率（低健康/低温时病概率×2），只扣健康（病 2/日、伤 8/日；伤一次性 8）并降工效；D5 完整版留 P2。`health_cause` + `deceased` + `causes` + `histories` 可追溯。
- 吃：饥饿≥68 且人在住址附近（`meal_search_radius_tiles=6`）时，先尝试 **Pop 餐食（−55）→ 聚落浆果库（−42）→ Eco 动物食物（`ecology_consume_food(sid,1)`，−36/份）**；不在家附近或库存无可用时回退 v1 就近浆果直食（远处工人不再长途空跑回家取餐食/浆果库）。修复了“夜间饥饿打断总是先走 v1 浆果、餐食/Eco 食物不被消费”的缺陷；新增浆果库进食测试。
- 取暖：每聚落每游戏日至多一次成功 `ecology_consume_heating(sid)`；`heating[sid]` 入档；浮点尾差 <0.001 视为满足；未满足时室内降温并记 `heating_shortfall`。初始给养 8 动物食物；未调用时木材减记由 Eco reconciliation 解释。
- 水：P1 未引入独立口渴/饮水状态；D1 任务列表与设计纲要 §5 未列，Eco 水文/季节通过温度与食物链生效（见 §10 开放问题）。**若审核要求饮水需求，建议另立契约/P2 D5 扩展。**
- 睡眠：Pop 路径下黎明不重置 `goHome`；晚归者天亮到达家门且 `energy < rest_energy_threshold(60)` 时仍进屋补觉；白天在屋内且精力低于阈值继续睡到阈值（legacy 保持原行为）。修复了“夜间 30s 回不了家→无眠→精力 0→健康下降”的链条；新增白天补觉回归测试。

### 3.3 D2
- 初始化：每人独立户（P0 一人一房夹具映射）；种族/年龄按 `world_seed` 确定性 hash；成年老人按阈值。`auto_marry=false` 可关闭自动婚配；`polities>1` 默认按势力分配 human/fairy/orc，也支持 `race_mix` 混合聚居。初始 500 人按 6 区均匀分布；**自动婚配在双方都有房时按区域现有人口均衡选择婚房所在区**（平局按原 id 规则），使新婚户分散到全部区域而不是全部吸到偶数区。
- 婚配：同聚落、同种族、异性、成年（adult/elder）、未婚、无子女、健康≥40；跨族/同户/直系/未成年/已有配偶拒绝。合并户、保留一套房（自动婚配按区域负载均衡；手动 `population_marry` 仍按有房/较小 id 户），旧房释放回空屋池；**迁入方实际搬到新家门口并清理路径/目标/状态**；丧偶无子女者可再婚，带子女者不再婚。
- 妊娠/出生：需女 adult（未老）、有配偶同族、有房、健康≥65、饥饿≤75、食物安全、人口<上限、同户未成年子女<4；`gestation_days=0.25`、`birth_interval_days=2.0`，间隔除 `reproduction_rate`；到期仍满足才出生；新生儿随母族、同户、父母双全、性别由 `population` 流决定；3 日成年（`adult_age_days=3.0`）；成年后自动补岗。
- 死亡/继承：携带物先退回本聚落（E-R2-6）；HOUSE 产权/户主：存活配偶→最年长成年成员→最年长未成年成员；非户主死亡不改房屋；未成年继承人保留住房；失双亲未成年人指定同族合格监护人（同户成年优先，否则同聚落同族成人；不转户/不搬离），无监护人则 `guardian_id=-1` 聚落监护；**监护人死亡时为被监护未成年人立即改派同族合格监护人（或 `-1`），已成年者清空 `guardian_id`**（100 日诊断曾出现原监护人去世后悬空/跨族引用，已修复并加回归测试）；记录死亡/丧偶/继承/监护。
- 搬迁：`assign_person_to_settlement` 在 Pop 下整户搬迁，先找目标聚落空房，无空房原子失败；成功更新全部成员 `settlement_id/faction_id/household_id/home_id`、旧房释放、目标房归属/产权，并把成员安置到新家门口；`assign_house_to_settlement` 迁移住户并保留房屋；`set_person_race` 仅允许单身且无子女/独户者（防跨族家庭/混血）。Pop 启用时 v1 自然迁入关闭（人口由出生/死亡驱动）。

### 3.4 D3
- 9 职业/3 配方/4 物品（见 docs/20 §3）；岗位分配：成人（含老年、不含儿童）按 min_slots+share 分配；`desired`（按总人口×share）与 `staffed` 差为 `open` 空岗，兼有 `target` 编制与 `surplus`；没有劳动能力的儿童不计入劳动力。**新增采集者（forager，share 0.28，min_slots 0）与浆果（berries）物品**：在本势力领土浆果丛采集，每批入库 `forage_yield=2` 浆果（受地块剩余与库容截断，`berries_foraged`），浆果库上限 2400/聚落；浆果库满/无浆果→blocked；原型简化为采集后直接入库（不单独搬运）。职业 share 调整为 0.34/0.10/0.05/0.07/0.04/0.05/0.03/0.04/0.28（压缩过剩工匠/渔猎份额，保证各聚落冬前能积累浆果库；兽人食量 1.3×，旧配比下浆果库始终见底）。
- 工作状态 `popWork`：白天、健康≥20、体温正常（低于 35.65 先回家 `warm`）；伐木工去最近树砍→搬运（held_wood 上限/raw_wood_cap）→回住址入 `Settlement.wood`（P1 原料仓容不受 v1 4 格上限阻挡，F1 容量函数未改）；采集者去最近浆果丛（`forage` 阶段）采收入浆果库；木匠/工具匠/炊事员/学者/渔猎牧在自家门廊作为工作点（通勤简化）；渔猎牧完成批次调用 `ecology_work(sid, type, region, effort=1)`；Eco 工作无预留，options 为 tick 缓存快照，完成时重新校验，失败无副作用→blocked 重试。`work_phase` 增加 `forage`，`eat_source` 增加 `berries`。
- 配方在批次完成时重新校验/扣料；缺料、缺工、无树、满仓、Eco 无可用工作等进入 blocked，保留 `work_blocked` 并写 `work_blocked` 事件/生命史；下一次成功清除。原料：木/石/铁从本聚落 F1 库存扣；`animal_food` 经 `ecology_consume_food`；成品入 Pop 自有 `stock[sid]`（不重复记 Eco 账本；Eco 下一 tick 将资源减少归 `sinks.consumption` 并保持守恒）。
- 工效：`attr` 权重（strength/dexterity/perception）+ 种族技能乘子 + 个人技能等级 + 健康 + 阶段（老年0.75）+ 地形亲和 + 栖息地 + 污染 + 工具库存（最多 +10%）；技能成长受 dexterity 影响；学者批次把 `research_per_batch × tech_affinity[focus] × research 技能 × 技能等级` 加到所属势力 `Faction.knowledge`（各势力独立知识；不推进其科技/时代，非 P1 G1）。
- 生产链实测：3 人世界（伐木/木匠/工具匠）60s 产出木板+工具，wood_gathered/delivered>0，技能>1；20 人世界渔猎/养殖至少一类成功；缺料/缺工/无树均有 blocked 测试；采集者 20s 内入库浆果且食物安全计入浆果库、浆果库进食扣库存测试。

### 3.5 E2（数据驱动）
- 食量/精力/寿命/繁殖率/力量/敏捷/感知/地形亲和/技能/科技亲和/栖息地/森林依赖/污染敏感/社会倾向全部来自 `Content.race_def`；无种族 id 分支写死（仅默认种族列表/分配顺序作为配置回退）。
- 实测：6s 饥饿 orc>human>fairy、精力消耗 orc>human>fairy；50 日 orc 已老年而 human/fairy 仍成年；草地木匠工效 orc>human>fairy（数据驱动，测试断言同条件）；森林地形亲和 fairy 1.2 / human 1.0 / orc 0.9（实际用于 `advance_path`）；同条件学者研究速率 fairy>human>orc；`race_summary` 暴露 aggression 等只读指标（`conflict_tendency` 仅展示，不做暴力/外交，P2）。
- 无跨族：婚配拒绝、自动混合聚居配偶同族、3 势力同族聚居、混血/跨族配偶读档校验。

### 3.6 多势力 / 聚合
- `polities=3` 实测 500 人/6 区/3 聚落/3 族（167/167/166），每势力 2 区、每聚落 8 人（24 人夹具）；300 次/日 tick 独立；岗位/库存/食物安全/取暖/工作独立；迁移整户到另一聚落并更新归属/住房；Eco 账本守恒。
- **人口分散/跨区**：初始 500 人每区约 83 人（84/84/83/83/83/83）；旧自动婚配按“id 小者留房”把所有新婚户吸进偶数区（3 势力时每聚落只剩锚点区），另一半区域的住房/浆果/野羊/鱼闲置。改为区域负载均衡选婚房后，3 势力 500 人分布仍为 6 区各 82–84 人、三族 167/167/166；聚落 `region_id=-1` 跨区，Eco 工作覆盖成员所在的两区（猎/渔/牧可用副区资源），领土 [0,3]/[1,4]/[2,5] 覆盖 6 区。**测试覆盖**：6 区每区有人、跨区聚落、领土覆盖 6 区。

### 3.7 食物储备 / 长期稳定（P1 平衡修复）
- **现象**：1Hz 100 日诊断（500 人/3 势力）在旧代码下冬后人口 500→约 209（`deaths_starvation` 183、`deaths_exhaustion` 41），主要因为冻结 Eco 的冬季浆果再生（`growth_mult=0.4`、`berry_mult=0.35`）低于 500 人消耗，而 8 职业中无人把浆果存入库、动物食物（渔猎）产量远不足以补缺；另有失温/晚归睡眠/远距取食/跨区成家等复合问题。
- **修复组合**：(1) 人口在 6 区分散、跨区聚落（§3.6）；(2) `ambient_body_scale` 0.12→0.06（§3.2）；(3) 晚归/低精力补觉（§3.2）；(4) 餐食/浆果库/Eco 动物食物仅在家附近取，远处就近吃浆果（§3.2）；(5) 成家/搬迁把成员实际安置到新家（§3.3）；(6) 监护人死亡改派（§3.3）；(7) **采集者 + 浆果库**（§3.4）：夏季把浆果采收入库，冬季短缺时就近食用，每聚落库容 2400；`forage_yield` 先为 1、后为 2。
- **迭代结果**（同种子 20261229、500 人）：
  - 1Hz 100 日诊断，`forage_yield=1`：人口 **500（min 492）**，三族 167/167/166，出生 563/死亡 563（老死 553、饿死 8、力竭 2、无冷死）；`berries_foraged` 49033、`berry_stock_consumed` 45441；冬前各聚落浆果库约 2000–2400；不变量 120/0。
  - 5Hz 200 日第一次（`forage_yield=1`）：年末 459（min 408），三族 167/167/**125**；累计饿死 196、力竭 28、冷死 7，不变量 96/0。失败点：兽人食量 1.3×、寿命 60 日、第二年老年占比升高后，兽人聚落采集产出不足以在第二个冬前填满浆果库（day 176 库仅 279，其他两聚落满库），第二年冬季兽人 166→125。
  - 5Hz 200 日最终（`forage_yield=2`，`132ac2f`）：年末 **496（min 492，max 500）**，三族 **167/167/162**；出生 1235/死亡 1239（老死 1130、饿死 82、力竭 23、病 4、冷死 0、孤儿监护 0）；不变量 **96/0**。第二个冬前（day 176）三聚落浆果库 2388/2400/2341，第二年冬季仅少量饥饿死亡，春初（day 201）人口 496。两年人口稳定在约 500，冬末仍有轻度食物压力（兽人 -4 人、`at_risk` 在春初尚未完全恢复），详见 §7.2。

## 4. 接口/数据/存档

- 完整契约见 [docs/20](20-p1-pop-interface-addendum.md)。新增只读门面：`is_population_enabled/population_person/population_person_history/population_households/population_household/population_employment/population_stock/population_overview/population_race_summary/population_causes/population_food_security/population_work_status/population_job_definitions/population_recipe_definitions/population_item_definitions`；动作：`enable_population/population_assign_job/population_marry/population_migrate_household/population_migrate_person`。未新增 `Sim.marry/give_birth/spawn_child`（满足 test_data 红线）。
- 数据：`data/population.json`（version 1；lifecycle/needs/work/items/jobs/recipes；加载期校验 + 负例）。`Settlement` 不加字段；Pop stock 与 F1/Eco 资源分离且原料扣减经各自权威入口。
- 存档：仍 v4（大世界+ecology）；可选 `population` 块与 `persons[].pop`（含 `caps` 每聚落上限）；`stock` 支持新物品 `berries`；`work_phase` 支持 `forage`；`eat_source` 支持 `berries`；`counters` 新增 `berries_foraged/berry_stock_consumed`（`stats` 新增对应统计）；旧 v4 无块可读并关闭 Pop；旧档读入 Pop 运行时会移除多余 `population`/`lifecycle` RNG 流；`world_config.population_systems=true` 与 `population` 块绑定；解析先校验全部字段/引用/户成员/配偶/亲子/库存/上限，失败不污染；内存与文件签名严格一致。I3 v1–v3→v4 迁移未做（Integration）。
- F1/E1 未改语义；`world_config` 仅在显式 Pop 时含 Pop 键，默认大世界/Eco-only 签名不变。

## 5. 测试与验证

### 5.1 全量回归（2026-12-30，Godot 4.7.2-stable，Windows i7-12650H，`APPDATA=D:\creative\tmp\godot_appdata`）

| suite | 结果 | 耗时 |
| --- | --- | --- |
| `tests/test_sim.gd`（headless） | **206/0** | 49.4s |
| `tests/test_core.gd`（headless） | **131/0** | 13.2s |
| `tests/test_world.gd`（headless） | **97/0** | 11.1s |
| `tests/test_faction.gd`（headless） | **137/0** | 10.9s |
| `tests/test_data.gd`（headless） | **63/0** | 1.2s |
| `tests/test_ui.gd`（窗口，`--quit-after 30000`） | **126/0** | 20–102.7s（两次复跑，环境波动） |
| `tests/test_ecology.gd`（headless） | **154/0** | 73.5s |
| `tests/test_population.gd`（headless，新增） | **129/0** | 47.9s |
| **合计** | **1043/0** | — |

- P0 760/0 + Eco 154/0 保持；旧测试/断言零改动；`test_ui` 126 项通过（本机环境约 103s，波动在历史范围）。
- 关键红线验证：`test_data` 的“种族不改变工作/科技/人口经济数值”“无新增 marry/give_birth/spawn_child”“race.gd 不引用行为模块”全部通过；默认/legacy/Eco-only 系统数与存档版本不变。
- 说明：UI 测试较慢（约 103s）；其余命令见 §13。`test_ecology` 复跑 154/0 表明 E-R2-2/E-R2-6 接线未破坏 Eco。

### 5.2 Pop 新测试覆盖（`tests/test_population.gd`，129 项）
- 契约/门控：数据加载/校验（正/负例）、**9 职业/3 配方/4 物品**、legacy/默认大世界/Eco-only 不启用 Pop、后置 `enable_population` 自动 Eco、v4 块。
- D1：庇护 vs 野外体温/健康、夏冬体温目标、轻病/轻伤渐进不秒杀、饥饿→0 才死、死因/墓碑/生命史/causes 可追溯、老死 80 日、餐食优先/Eco 食物消费/不误扣、取暖按日一次/缺柴 shortfall、**白天低精力补觉**。
- D2：跨族拒婚/改族限制、同族婚配、同户/住房合并、30s 内出生、儿童/随母族/父母/同户、3 日成年阈值（2.98 仍儿童→跨 3 日成年）、成年后补岗、老年 57.6 日、条件不足不妊娠、恢复后妊娠、无房不妊娠/恢复后妊娠、人口上限满员不妊娠/空缺后妊娠、丧偶/遗产/未成年继承住房/同族监护人、**原监护人去世改派同族监护人**、户/配偶/亲子引用一致。
- D3：3 人岗位/生产链/搬运/技能成长/账本守恒、缺料可解释停工、缺工空岗、无树停工、20 人 Eco 渔猎养殖、停工人岗/生命史、**采集者浆果入库/食物安全计入/浆果库进食/采集者存档**。
- E2：饥饿/精力/工效（草地/森林）/研究速率/森林移动亲和/老年阈值差异；实际生育间隔（下胎间隔=2 日÷reproduction_rate）三族对比；aggression 只读指标；混合聚居自动婚配无跨族。
- 多势力：3 势力/3 聚落、三族 8/8/8、区域 2 区/势力、独立 tick/岗位/库存/食物安全、每聚落 cap 分区（总和=500）、**自动婚配后 6 区均有人口、聚落跨区(region=-1)、领土覆盖 6 区**、无跨族/无人在 A 家在 B、整户搬迁 + 旧房释放 + 事件。
- 存档/确定性：同种子 40s 签名一致、不同种子不同、v4 + 两 RNG 流、内存/文件 round-trip 签名一致、续跑 15s 一致、坏档（未知户成员/负库存/未知岗位/缺 population 块/跨族配偶）拒绝且不污染、旧 v4 无 block 兼容、v4 缺 ecology 仍拒。
- 边界/ER2：0 人口、无食物耗尽、无房、E-R2-6 携带物退回、E-R2-2 蓝图清地 disturbance 不记 harvest 且下一 tick 守恒。

### 5.3 未直接自动化/限制
- D1 轻病/工伤的 RNG 触发概率路径未构造确定性事件测试（只测已有病伤状态与渐进扣血；RNG 流存在/入档）。
- E-R2-2 `_complete_site` 清地路径在正常草地建房时资源为 0；测试覆盖蓝图实际清地，`_complete_site` 由代码检查；建议独立审核构造带资源工地或探针复核。
- 3 配方的“并发扣料失败”极少触发（单线程先校验）；无预留，两工人可能先后失败重试，已有 blocked 解释。
- “水/口渴”无状态，见 §10。

## 6. 性能基准（`tests/bench_population.gd`，500 人/6 区/5Hz + Pop 1Hz + Eco 1Hz，60s，seed 20261229，headless）

环境：Godot 4.7.2-stable，Windows，i7-12650H（16 cores），144×60，6 区；末尾 10 步剔除（与 `bench_ecology` 同法）。`--seconds=60 --population=500 --hz=5`。

| 配置 | worldgen+attach | steps(stable/raw) | mean | p50 | p95 | max | 内存峰值 | 结论 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| polities=1 | 1049.3ms | 1790/1800 | **2.7082ms** | 1.0810ms | 3.8440ms | 59.10ms | 98.87MB | **PASS ≤8ms** |
| polities=3 | 790.0ms | 1790/1800 | **2.4885ms** | 1.0200ms | 3.6790ms | 57.27ms | 98.87MB | **PASS ≤8ms** |

- 500 人全部存活（1 势力：500；3 势力：500，human/fairy/orc 167/167/166）；homeless=0；Eco `ledger_ok=true`；三个聚落各自 `food_security.ok=true`（3 势力 per_capita 9.68/11.34/10.77）。
- 1 势力 60s：出生 0/死亡 0（夹具人口=上限 500）；婚配 250，户 250；work_batches 1039、wood_delivered 175、planks 105、tools 51、meals_made 166、meals_consumed 154、berries_foraged 1497、berry_stock_eaten 196、research_done 11.88、heating_consumed 2、shortfall 0；Eco 账本 ok。
- 3 势力 60s：婚配 249，户 251；planks 106、tools 52、meals 165/150、berries_foraged 1452、berry_stock_eaten 185、research_done 12.84、heating_consumed 3、shortfall 0；Eco 账本 ok。
- 说明：基准开启 `start_path_profile/start_core_profile`（寻路计时少量额外开销）；`core_profile_ms` 的 ecology 约 28.8ms；Pop 1Hz 主要成本计入步耗时。P0 旧基准（`bench_world`）在本分支未改 P0 默认路径，仍应由集成复跑；本次 Pop 基准使用 `bench_population`，不复用旧数字。

## 7. 长跑（`tests/longrun_population.gd`）

### 7.1 25 日 500 人（最终代码；5Hz，seed 20261229，真实 1/30 步；仅观测，不聚合）
| 配置 | 结果 | 结束人口 | 出生/死亡 | 婚姻/户 | 成年/老年转换 | 结束健康/饥饿/体温 | 耗时/均值 | 检查 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| polities=1（最终） | 500→500（min 499）；27 生 27 死（全老死） | 500 | 27/27 | 261/239 | 0/218 | 99.91/45.63/36.58 | 152.2s；mean 2.8141ms，p95 4.4230ms，max 76.77ms | 60/0 |
| polities=3（最终，见 §7.2 的 25 日检查点） | 500→498→500；48 生 48 死（全老死） | 500 | 48/48 | 279/233 | 28/222 | 99.93/47.38/36.57 | 200 日全跑：1963.1s；mean 4.5414ms，p50 1.20ms，p95 17.01ms，max 1740.5ms | 96/0（8 检查点） |

- 25 日 1 势力（最终，`forage_yield=2`）：500 人/单聚落；初期人口=上限 500 → 出生 0；约 22.4 日后开始老死并有 27 例出生；6 区分布约 83 人/区；浆果库 2399、`berries_foraged` 12786、`berry_stock_consumed` 10389；homeless=0；60/0 检查全过（含 Eco 账本、归属/户/配偶/亲子/无跨族/无人在 A 家在 B）。
- 25 日 3 势力（最终）：human/fairy/orc 保持 167/167/166；homeless=0；不变量检查通过；3 聚落食物安全均 ok（浆果库~2400/聚落）。
- 历史对照：旧自动婚配（全部人口吸到偶数区）与无采集者/浆果库版本曾在 100 日诊断出现冬后 500→约 209；最终修复后的 100 日诊断与 200 日长跑见 §3.7/§7.2。

### 7.2 2 游戏年（200 日 = 2×100 日年）500 人 / 6 区 / 5Hz / 3 势力
- 命令：`tests/longrun_population.gd -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25`。
- **最终结果（`132ac2f`，`forage_yield=2`）**：wall **1963.1s（约 32.7 分钟）**；`PERF steps=432000 mean 4.5414ms p50 1.20ms p95 17.01ms max 1740.5ms`；**checks=96，failed=0**（8 个检查点 × 12 项：Eco 账本、库存/食物非负、归属/户/配偶/亲子/无跨族/无跨族监护/无人在 A 家在 B/岗位库存食物可读/死亡计数等）。
- **年末（day 201，春季第一天）**：人口 **496（min 492，max 500）**；三族 **fairy 167 / human 167 / orc 162**；儿童/成年/老年 = 42/289/165；homeless=0；`births=1235`、`deaths=1239`（老死 1130、饿死 82、力竭 23、病 4、冷死 0、孤儿监护 0、迁移 0）；`berries_foraged=86508`、`berry_stock_consumed=83670`、`meals_consumed=495`；健康/饥饿/体温 = 86.06/63.80/36.08。期末为冬末春初，仍有 **hunger≥90 124 人、health<30 24 人**（`seekFood` 96、`eat` 62），属于冬季饥饿余波尚未恢复；未出现人口崩盘。
- **逐检查点**（checkpoint 日 / 人口 min–max / 出生-死亡 / 三族 / 婚姻-户）：

| day | 人口 (min–max) | 出生/死亡 | 三族 (fairy/human/orc) | 婚姻/户 | 累计饿死/力竭/冷死 | 备注 |
| --- | --- | --- | --- | --- | --- | --- |
| 26 | 500 (498–500) | 48/48 | 167/167/166 | 279/233 | 0/0/0 | 全老死；食物安全三聚落 ok |
| 51 | 500 (498–500) | 243/243 | 167/167/166 | 419/189 | 0/0/0 | 秋初；三聚落冬前满库 |
| 76 | 500 (497–500) | 401/401 | 167/167/166 | 543/156 | 0/0/0 | 冬初；浆果库 2394/2399/2397 |
| 101 | 500 (492–500) | 566/566 | 167/167/166 | 628/135 | 6/6/0 | 第一冬后；浆果库 953/2400/570，春初回升中 |
| 126 | 500 (492–500) | 735/735 | 167/167/166 | 717/118 | 6/6/0 | 夏；浆果库 2384/2397/2377（兽人已满库） |
| 151 | 500 (492–500) | 878/878 | 167/167/166 | 798/105 | 6/6/0 | 秋；浆果库 2395/2398/2357 |
| 176 | 500 (492–500) | 1015/1015 | 167/167/166 | 882/99 | 6/6/0 | 第二冬初；三聚落满库（2388/2400/2341） |
| 201 | **496 (492–500)** | 1235/1239 | **167/167/162** | 1003/80 | 82/23/0 | 第二冬后春初；兽人仅 -4，无冷死，不变量 96/0 |

- **第一次 200 日（`forage_yield=1`，`78c247f`）对照**：年末 459（min 408），三族 167/167/**125**；饿死 196、力竭 28、冷死 7；不变量 96/0。差异在第二年冬前（day 176）兽人浆果库仅 279（其他 2400/2399）→ 第二冬兽人 166→125。把采集每趟产量由 1 提到 2 后，第二年冬前三聚落均满库、兽人仅 -4，整体年末 459→496。两次长跑都通过全部 96 项不变量，说明差异是食物储备平衡而非结构/账本错误。
- **结论**：2 游戏年/500 人/3 势力/三族均维持约 500 人口（年末 496，min 492），同族婚育、户/继承/监护、岗位/生产链、6 区归属与 Eco 账本持续成立。仍存在**冬季饥饿压力**：两年累计饿死 82（占死亡 6.6%）、第二年末兽人 -4；春初饥饿余波尚未消退。若 R3 要求“零冬季饥饿死亡/完全平滑”，可继续提高 `berry_storage_cap`（如 3600–4800）或 `forage_yield`/forager share，或由 Eco 侧调整冬季再生；本报告不建议在未审核前继续单方面改平衡。**请审核明确“长期稳定”的可接受阈值。**
- 限制：该长跑为单进程真实时间模拟（非并行/非分阶段加速），本次与 P0/Eco/UI 回归有约前 7 分钟并行（可能影响 PERF 前段）；`p95 17.01ms`/`max 1740.5ms` 尖峰主要出现在后段饥饿潮（大量 `seekFood` 寻路）与 GC/OS 噪声；60s 基准 mean 2.49–2.71ms、p95 3.68–3.84ms。200 日耗时与硬件相关；R3 需按审核要求复跑或接受分阶段证据。长跑本身不存读档，存档/续跑/determinism 由 `test_population` 覆盖。

## 8. 存档 / 确定性 / legacy

- v4 Pop 内存/文件/续跑签名一致（测试）；坏档原子拒绝（未知户成员/负库存/未知岗位/缺 population 块/跨族配偶）；旧 v4 无 block 读入后 Pop 关闭、系统 11、签名一致；v4 缺 ecology 维持旧拒绝。
- 旧档 RNG：读入无 `population`/`lifecycle` 的旧档时会移除运行时多余流（`RngStreams.remove_stream`），避免签名多流；不影响 main/Eco 流。
- `world_config` 默认键集不变；仅 Pop 显式启用时写 `population_systems/population_systems_hz/polities/auto_marry/race_mix/population_cap`。
- legacy v1 回归（206+126）、P0 其他（131/97/137/63）、Eco 154 全部通过；`main.gd` 零改动；旧测试断言未改。

## 9. 范围 / Git 审查

- 分支 `p1/pop`：仅从 `p1/eco` HEAD 建；未合并 `main`/P0/Eco/Observer；未创建 tag；`p1/eco`、`p1/observer` 未改。代码提交 `acac4d6` + `8f74108` + `78c247f` + `132ac2f`（最终修复）；本报告与 docs/20 随文档提交。
- `git diff 2fcacec..132ac2f --name-status`：16 个文件（7 个源码修改：sim/content_registry/entities/pathfinding/population/rng_streams/save；9 个新增：data/population.json、population_systems.gd+uid、3 个新测试+3 个 uid）；约 +6050/−46；受保护路径零改动（见 §2）。`git diff --check` 通过；临时探针脚本/截图/自己启动的 Godot 已清理；未杀用户编辑器。
- 越界检查：无 UI/main、无生态实现、无 F2–F5、无 G1–G3、无 E3/E4、无 D4/D5 完整、无新美术；`races.json`/`buildings.json`/`ecology.json` 未改。

## 10. 默认值 / 调参记录（原型，可调；均在 `data/population.json`）

- 成年 3 日、老年 0.72×寿命、初始年龄 3..0.72×寿命；妊娠 0.25 日、生育间隔 2 日÷reproduction_rate；出生条件健康≥65、饥饿≤75、食物>=1/人、同户未成年子女≤4、**本聚落人口≤cap（500 按初始聚落人口比例分给 1–3 聚落，总和 500；500/3 → 167/167/166）**。
- 食量/精力阶段系数 0.6/0.85、0.7/0.85；健康 100、回血 8/日、饥饿 24/日、力竭 6/日、失温/中暑 6/日×超阈；病 2/日（1.5 日）、伤 8（1 日）；meal 55、浆果库 42、Eco 食物 36、无柴室内 −1.0℃；`ambient_body_scale=0.06`、`meal_search_radius_tiles=6`、`rest_energy_threshold=60`、`berry_storage_cap=2400`（每聚落）。
- 岗位 share 0.34/0.10/0.05/0.07/0.04/0.05/0.03/0.04/0.28（木/木匠/工具/渔/猎/牧/炊/学/采集者）；配方 2 木→1 板、2 板+1 木→1 工具、2 动物食物→1 餐；原料仓容 500 人=250；工具每件 +0.5% 工效、上限 +10%；采集者每趟入库 `forage_yield=2`。采集者 share 由 0.18 调到 0.28、并压缩木匠/工具匠/渔/猎/牧/炊/学份额，是为了让兽人聚落（食量 1.3×）也能在冬前积累浆果库；3 人/2 人小测试仍靠 min_slots 保持伐木/木匠/工具匠/渔民岗位不退化。
- 多势力：聚落 `region_id=-1`（跨区），势力领土 [0,3]/[1,4]/[2,5]；自动婚配按区域现有人口均衡选婚房；500 人初始每区 83–84 人。此规则与采集者/浆果库/温度系数均为 P1 原型平衡，请审核确认（§11 第 13/14 项）。
- E2 调参均只读 `races.json`：不修改既有数据；如要平衡寿命/繁殖/工效，改 races 数据由 Lead/P0-Data 流程批准（非 Pop 越权改）。

## 11. 风险 / 开放问题 / 接口补充请求

1. **Pop 依赖 Eco**：当前启用 Pop 自动启用 Eco；不能做“纯 D1 无 Eco”测试。理由：v4 冻结语义要求 ecology、D1 食物/取暖/D3 C4 直接复用冻结接口。若 Integration 要求解耦，需要 v5/独立存档与 C1 适配（建议不在本阶段）。
2. **v4 扩块**：`population` 为可选顶层块；Eco-only v4 未变；旧 v4 可读并关闭 Pop。请 Integration/Review 确认这是可接受的 v4 增量，而非需升 v5。
3. **原料仓容绕过 v1 4 格上限**：Pop 伐木入库暂存 `Settlement.wood` 可超过 F1 `settlement_wood_capacity`（仅 `raw_wood_cap` 软上限；F1 容量函数/默认语义未改）。500 人夹具已占满可建格、无仓库，严格容量会使生产链不可用；若 R3 要求严格 F1 容量，需增加仓/工坊建筑或扩展 F1（建议后续）。
4. **工作点**：工艺/炊事/学者/渔猎牧以户门廊为工作点（通勤简化），未新增 3×3 工坊/资产；渔猎牧资源实际由 Eco 在区域扣减。若产品/审核要求可见工坊，需 J1/UI 与最小建筑契约。
5. **无独立口渴/饮水**：P1 D1 任务/设计纲要未列；Eco 水文/季节通过温度与食物链生效。若审核认为 D1「与 Eco 食物/水对接」必须含饮水需求，需另立契约（建议 P2 或 D1 扩展）。
6. **D1 轻病/工伤**是低概率事件、无复杂病程；D5 完整疾病/事故/暴力留 P2。**继承**仅房屋产权/户主 + 聚落库存（携带物退回）；无个人财富/技能继承。**孤儿**不转户、外部监护；无收养。**再婚**仅丧偶无子女者。
7. **多势力**只做容器/区域/个体/库存独立；未做势力科技/时代 tick、AI、外交、贸易、战争、内部政治（P2）。学者只累加各势力知识；`_advance_knowledge` 默认仍只驱动默认势力（P0/P1 既有设计）。
8. **H3/Observer** 未接入：只读门面已提供（§4），但 `main.gd` 仍 legacy UI；H3 接入需要 UI 侧工作，不属 Pop。P1-Pop 分支未含 `p1/observer`，合并时需集成。
9. **I3**：v1–v3→v4 迁移仍未实现；Pop 的 v4 块由本分支处理读写，但迁移器归 Integration/审核。旧档读入 Pop 运行时可能的额外 RNG 流已处理；`Save.VERSION` 仍 3、`ECOLOGY_VERSION` 仍 4。
10. **E-R2-2**：蓝图落位与 `_complete_site` 均接线；测试覆盖蓝图（带木/浆果）与清地后账本守恒；`_complete_site` 在正常草地为 0，需审核代码/探针复核；请 Eco/Review 确认 disturbance 不双计。
11. **性能**：500/6/5Hz 基准 mean 2.7082ms（1 势力）/2.4885ms（3 势力）≤8ms PASS；p95 3.84/3.68ms，max 59.1/57.3ms。200 日长跑 mean 4.5414ms（仍 ≤8ms）、p95 17.01ms、max 1740.5ms：尖峰来自后段饥饿潮大量寻路/GC 与并行回归噪声；UI 60 FPS 未在本分支测（main 零改动，Observer 分支 H1/H2 曾 ≥91.9 FPS；集成 UI 需复测）。若 R3 要求长跑 p95≤8ms，需要优化饥饿潮寻路/采集者调度或降低长跑与测试并行。
12. **测试**：Pop 129 项通过；2 年长跑结果见 §7.2；未独立审核。建议 R2/R3 独立复跑 P0 760、Eco 154、Pop、基准、长跑与 3 项探针（清地/搬迁/坏档/旧 v4），并复核最终修复提交（人口分散/跨区、采集者+浆果库、温度/睡眠/餐食半径）。
13. **多聚落人口上限分区**：`caps` 按初始聚落人口比例分配全局 500；这是为三族/多势力长期稳定引入的 P1 决策（旧“全球单坑位”25 日 3 势力会让 orc 166→70，因人类/妖精过期妊娠先占全球名额）。若产品要求全局自由竞争/迁徙改变 cap，需在 P2 F2/F3 重新设计；请 Integration/Review 确认当前规则。**该修正提交 `8f74108` 后的基准/测试见 §5–§7；`8f74108` 仅影响 Pop 的出生名额与 `population` 块 `caps`，不改变默认路径/旧 v4/Eco-only。**
14. **采集者 + 浆果库为 P1 食物储备原型（新增内容/平衡）**：冻结 Eco 冬季再生低于 500 人消耗；不储备时 100 日诊断人口 500→约 209。新增 `berries` 物品（浆果库，上限 2400/聚落）与 `forager` 职业（share 0.28）；100 日诊断（`forage_yield=1`）稳定 500（min 492）、饿死 8+力竭 2、无冷死；第一版 200 日长跑（yield=1）年末 459、兽人 125、饿死 196；把 `forage_yield` 设为 2 后最终 200 日年末 **496**、三族 167/167/162、饿死 82、力竭 23、无冷死、不变量 96/0。**两年夏季库容均满；冬末春初仍有饥饿余波（day 201 hunger≥90 124 人）与少量冬季死亡**，请审核判断是否接受或继续调 `berry_storage_cap`/采集效率/Eco 冬季再生。采集后直接入库为原型简化（无单独搬运/仓容建筑）；若审核要求完整物流/仓容或不允许扩物品/职业，需改 Eco 冬季再生或 P2 仓/物流。**请 Integration/Review 明确接受与否。**
15. **多聚落跨区与人口分散**：聚落 `region_id=-1`（P1 多势力）；势力领土按 [0,3]/[1,4]/[2,5]；自动婚配按区域负载均衡选婚房（手动婚配保持原规则）。这改变“每个聚落锚定一个区域”的旧 P0 多势力假设（P0 无多势力 Pop），请 Integration/Observer 知悉：`settlement.region_id` 在多势力 Pop 下为 -1（跨区），区域归属看 `Faction.region_ids`/`region_owner`。

## 12. 交接（给 P1-Integration / Observer / Eco / P2）

- **Integration**：合并顺序建议 Eco（已在基座）→ Pop → Observer；`scripts/sim.gd`/`save.gd`/`content_registry.gd`/`rng_streams.gd` 为共享 hook，Pop 对 Eco 的改动仅新增 v4 `population` 块、按日取暖/进食/C4 调用、清地/死亡携带物归因；`world_config` 默认键集已保持；Eco 重新 R2 需复核 E-R2-2/E-R2-6 关闭；I3 迁移需识别 v4 `population` 可选块与旧 Eco-only v4。
- **Observer/H3**：使用 `population_person`（含 `work`/`skills`/`household`/`race_effects`/`history`）、`population_person_history`、`population_households`、`population_employment`（desired/target/staffed/open/blocked）、`population_stock`、`population_overview`、`population_race_summary`、`population_causes`、`population_food_security`；均只读、不耗 RNG、不写状态。H3 面板可展示“为什么停工”（work.blocked_reason）、死因/deceased、户/继承/监护事件；UI 需在 `main.gd`/Observer 分支接入（Pop 未改 UI）。
- **Eco/P2**：Pop 已消费 `ecology_food_stock/food_available/consume_food/work_options/work/heating_demand/consume_heating/note_building_clearing/season_info`；动物种群的长期过度捕捞/猎捕由 Eco 承载（`blocked` 重试/缺料）；P2 若要扩展动物种类、科技/时代、贸易、疾病/暴力/关系/文化，需新契约；当前 Pop 数据/入口已预留。
- **数据/平衡**：默认值均在 `data/population.json`（不改代码可调）；E2 参数只读 `races.json`；工具库存无限累积（只加 buff 不消耗）为 P1 最小实现，P2 可做耐久/消耗。新增 `berries` 物品/`forager` 职业与 `needs` 食品储备参数、`ambient_body_scale` 0.06 是 P1 冬季稳定所必需，改回旧值会重新出现冬后人口崩盘（见 §3.7）；请审核在接受/调整平衡时知悉。

## 13. 复现命令

```powershell
$env:APPDATA='D:\creative\tmp\godot_appdata'
$g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'
$root='D:\creative\micro-genesis-godot'
# Pop 自测（129）
& $g --headless --path $root --script 'res://tests/test_population.gd'
# P0/Eco 全量回归
foreach ($t in @('test_sim','test_core','test_world','test_faction','test_data','test_ecology')) { & $g --headless --path $root --script "res://tests/$t.gd" }
& $g --path $root --script 'res://tests/test_ui.gd' --quit-after 30000
# 500 人/6 区/5Hz 基准（1 或 3 势力）
& $g --headless --path $root --script 'res://tests/bench_population.gd' -- --seconds=60 --population=500 --seed=20261229 --hz=5 --polities=1
& $g --headless --path $root --script 'res://tests/bench_population.gd' -- --seconds=60 --population=500 --seed=20261229 --hz=5 --polities=3
# 2 游戏年长跑（200 日，500 人，5Hz，3 势力；本机约 33 分钟；与回归并行时可能更久）
& $g --headless --path $root --script 'res://tests/longrun_population.gd' -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25
```

## 14. 审核状态

- **R2-Pop 必要审核（2026-12-30）**：**通过（PASS）**。审核会话独立复跑：P0 **760/0** + Eco **154/0** + Pop **129/0** = **1043/0**；`bench_population` 1 势力 mean **2.8237ms** / 3 势力 mean **2.8592ms**（均 PASS）；独立探针 **28/28**（含蓝图清地与 `_complete_site` 合成工地清地、E-R2-6 死亡携带物、v4 round-trip、坏档拒绝、只读门面、多势力 caps/领土）；2 年 5Hz 3 势力长跑 **96/0**、D201 496 人（min 492、max 500）、三族 167/167/162、Eco 账本全程 ok、mean 4.0128ms。审核结论、开放项 Lead 决定与 R3 条件见 [docs/22](22-p1-pop-review.md)。
- **未做/后续**：R2 综合（`p1-lead` 合并 `p1/pop`+`p1/observer`、H2/H3/入口启用 Eco+Pop、I3、UI 60 FPS、合并回归）与 R3 最终验收未开始；本报告自测证据不替代审核；`p1` 最终 tag 仍待 R3；合入 `main`/集成分支由 Lead/P1-Integration 决定。
