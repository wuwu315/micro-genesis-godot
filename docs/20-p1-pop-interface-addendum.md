# P1-Pop 接口 / 数据 / 存档补充契约（docs/20）v1.0-frozen（已冻结 2026-12-30）

> 日期：2026-12-30 ｜ 分支：`p1/pop`（自已验收 `p1/eco` HEAD `2fcacec` 建；含 `p0-data` 基线，Eco 层已通过 R2-Eco）
> 状态：**已冻结（P1-Pop 补充契约 v1.0-frozen，2026-12-30）：R2-Pop 必要审核通过（[docs/22](22-p1-pop-review.md)）；待 P1-Integration（`p1-lead`）并入 P1 总契约/合并分支；不是最终 P1 验收（`p1` tag 待 R3）**。本文件是 [docs/17](17-p1-eco-interface-addendum.md) 与 [docs/03](03-p0-core-interface-contract.md) 的**增量补充**，不修改 Eco/F1/E1 已冻结语义。
> 读者：P1-Integration / Lead / Observer（H3）/ P2。依据：[docs/14](14-p1-pop-brief.md)、[docs/11](11-p1-brief.md)、[docs/00](00-design-outline.md)、[docs/03 §14](03-p0-core-interface-contract.md)、[docs/17](17-p1-eco-interface-addendum.md)。

## 1. 范围、分支与写入边界

- **任务**：D1 需求/健康/体温/庇护、D2 生命周期/家庭/户/继承、D3 职业/岗位/技能/生产链/搬运、E2 三族差异生效。非范围：F2–F5、G1–G3、E3/E4、D4/D5 完整、跨族通婚/混血、完整价格/贸易/战斗、UI/生态/美术实现。
- **起始基线**：`p1/pop` 从已验收 `p1/eco` HEAD `2fcacec`（含 `p0/data` `622cf92`、`p0-data` tag `b90f846`）建立。原因：D3/D1 必须消费已冻结 Eco 接口；不重复实现 C1/C4，不改写 Eco 实现。`p1/observer` 未并入本分支（UI/H3 不在 Pop 写入范围）。
- **Pop 写范围**：`data/population.json`（新）；`scripts/sim/population_systems.gd`（新）；`scripts/sim/population.gd`、`entities.gd`、`pathfinding.gd` 的最小行为接线；共享 hook：`sim.gd`、`save.gd`、`content_registry.gd`、`rng_streams.gd`（仅 `remove_stream`）；`tests/test_population.gd`、`tests/bench_population.gd`、`tests/longrun_population.gd`、`docs/20`、`docs/21`、根/文档索引状态与 `docs/14` 状态行。**不改**：`scripts/main.gd`/UI、`scenes/**`、`assets/**`、`data/races.json`、`data/buildings.json`、`data/ecology.json`、`scripts/sim/ecology.gd`、`scripts/sim/faction.gd`、`scripts/sim/economy.gd`、`scripts/sim/race.gd`、旧测试断言、`docs/00`–`docs/13`、`docs/15`–`docs/19`。
- **legacy/P0 默认**：`Sim.new()` 与未传 `population_systems: true` 的大世界路径不注册 Pop 系统、不写 Pop 字段、不改存档版本/行为。Eco 关闭时调用 `enable_population()` 会先自动启用 Eco（见 §2），保证 v4 语义与食物/取暖接口一致。

## 2. 启用、开关与调度

- **配置**：`sim.configure_big_world({"seed":..., "population":500, "ecology":true, "population_systems":true, "population_systems_hz":1.0, "polities":1, "race_mix":{...}, "auto_marry":true})`；`population_systems=true` 时自动将 `ecology` 置 true（v4；Pop 依赖 Eco 食物/取暖/清地接口）。只有显式启用 Pop 时才写入 `population_systems/polities/auto_marry` 等配置键；默认大世界/Eco-only 的 `world_config` 键集不变。
- **后置启用**：`sim.enable_population(options={}) -> {ok, already?, reason}`。仅大世界；若生态未启用先 `enable_ecology()`；随后初始化个体 P1 字段/家庭/岗位并登记 `population.core`。`enable_ecology()` 后置启用 Pop 同样支持（由 `configure_world_mode` 后再调用）。
- **关闭**：`population_enabled=false` 仅出现在未启用路径；`reset()`/切回 legacy 清空 `population_state`、注销 `population.core`、恢复 Person 默认。`enable_population` 不支持在运行中关闭；新局/读档按配置决定。
- **状态字段**：`sim.population_enabled: bool`、`sim.population_state: Dictionary`；只读查询走 §7 门面。`sim.is_population_enabled()`。
- **调度**：`population.core` 定频 `population_systems_hz`（默认 1.0，夹 ≥0.05），order **100**（晚于 time 10 / ecology 15 / knowledge 40 / research 50；早于区域个体 210+）。无 Pop 时系统表/顺序完全不变（Eco 大世界 11、默认大世界 12、legacy 6）。个体移动/饥饿/精力仍由原 5Hz 区域 tick 驱动；Pop 1Hz tick 做需求健康、生命周期、岗位/生育/死亡与每日取暖；工作状态机由 5Hz `_update_person` 的 `popWork` 分支推进。
- **确定性**：新增命名 RNG 流 `population`（新生儿性别等）与 `lifecycle`（病伤判定等），随 `_rngs` 存档；初始化年龄/工效用 `world_seed` 的确定性 hash；同种子/同操作序列可复现；读档续跑一致。
- **多势力/聚落**：`polities` 1–3（默认 1）。>1 时按 `region_idx % polities` 把 6 区/人/房/工地/建筑归属给对应势力+聚落（g>0 新建势力与聚落，初始木 8/石 2），并声明**势力领土**（`Faction.region_ids`：500/3 → [0,3]/[1,4]/[2,5]）；聚落为**跨区**（`Settlement.region_id=-1`），不锚定单区。系统遍历全部聚落/个体，岗位、库存、住房、食物、取暖均按 `settlement_id` 路由。**人口/住房分散**：初始 500 人按 6 区均匀出生（每区约 83 人，但每区初始为单一性别）；自动婚配在双方都有房时按区域现有人口均衡选择婚房所在区（平局按原 id 规则），使新婚户分散到势力全部区域，避免人口被吸进半数区域、其余区域住房/浆果/野羊/鱼闲置。Eco 工作选项覆盖聚落成员所在区域（含副区），因此猎/渔/牧可实际使用野生羊/鱼/家畜资源；采集者限定在本势力领土内采集。**人口上限按聚落分区**：全局上限（默认 500）按初始聚落人口比例分配（总和=全局上限；500/3 势力 → 167/167/166），生育只占本聚落名额，避免全球单一名额被先到聚落抢占导致短寿/低繁殖种族被挤出；迁移不强制受目标 cap 限制，但超额聚落暂不能生育。不做势力 AI/外交/贸易/战争。

## 3. 数据 schema（`data/population.json`）

- 独立 `version:1`，`Content.SCHEMA_VERSION` 仍为 1；加载/校验失败不污染已加载内容，错误以 `population.json` 前缀进入 `Content.get_errors()`。`Content.POPULATION` + 访问器 `population_data/pop_job_def/pop_job_order/pop_recipe_def/pop_recipe_order/pop_item_def/pop_item_defs`；`Sim` 镜像 `POPULATION/POP_JOBS_ORDER/POP_JOB_DEFS/POP_RECIPE_ORDER/POP_RECIPE_DEFS/POP_ITEMS`。`Content.validate_dataset("population", data)`。
- 顶层：`lifecycle`、`needs`、`work`、`items`、`jobs{order,defs}`、`recipes{order,defs}`。**数值均为原型/待平衡**，改 data 即可调参（不改代码）；稳定 ID 以下列为准。
- **`lifecycle`**：`adult_age_days=3.0`、`elder_ratio=0.72`、`initial_age_max_ratio=0.72`、`gestation_days=0.25`、`birth_interval_days=2.0`、`min_birth_health=65.0`、`min_marriage_health=40.0`、`max_birth_hunger=75.0`、`food_per_person_min=1.0`、`max_children_per_household=4`（当前按同户未成年子女计）、`population_cap=500`（全局；多聚落按初始人口比例分为每聚落 cap，见 §2）、`orphan_guardian_min_health=40.0`、`child_food_mult=0.6`、`elder_food_mult=0.85`、`child_energy_mult=0.7`、`elder_energy_mult=0.85`。
- **`needs`**：`health_max=100`、`health_regen_per_day=8`、`starvation_hp_per_day=24`、`exhaustion_hp_per_day=6`、`cold_threshold=35.8`、`cold_hp_per_day=6`、`heat_threshold=37.6`、`heat_hp_per_day=6`、`body_temp_normal=36.5`、`ambient_temp_ref=12`、`ambient_body_scale=0.06`、`body_temp_min=34.8`、`body_temp_max=38`、`body_temp_relax_per_day=3`、`illness_chance_per_day=0.008`、`illness_days=1.5`、`illness_hp_per_day=2`、`injury_chance_per_day=0.006`、`injury_hp=8`、`injury_days=1`、`warmup_temp_threshold=35.65`、`meal_relief=55`、`eco_food_relief=36`、`berry_stock_relief=42`、`berry_storage_cap=2400`（每聚落浆果库上限）、`meal_search_radius_tiles=6`（仅家附近才回家取餐食/浆果库/动物食物，远处先就近吃浆果）、`rest_energy_threshold=60`（Pop 下白天补觉/晚归补觉阈值）、`unheated_shelter_temp_penalty=1.0`。**平衡说明**：`ambient_body_scale` 由 0.12 降到 0.06——500 人/1Hz 100 日诊断显示 0.12 时冬季野外大面积失温叠加食物短缺导致人口崩到约 200；0.06 时冬季野外约 35.8–36.0℃、仅轻失温风险，寒冷仍可经高山/无取暖/连败触发，但不再造成系统性寒冷死亡（100 日诊断 cold 死亡 0）。
- **`work`**：`raw_wood_cap_per_person=0.5`、`raw_wood_cap_min=12`、`carry_wood=2`、`chop_seconds=2.4`、`work_retry_seconds=2`、`skill_max=5`、`skill_gain_per_batch=0.02`、`health_min=20`、`elder_speed_mult=0.75`、`tool_bonus_per_tool=0.005`、`tool_bonus_max=0.1`、`forage_yield=2`（采集者每趟采收入库的浆果数；受地块剩余与库容截断）。
- **`items`**（稳定 ID）：`plank`（木板，material）、`tool`（工具，tool）、`meal`（餐食，food，`relief=55`）、`berries`（浆果，food，`relief=42`；采集者入库的**聚落浆果库**，与地块上即采即食的浆果分开记账）。**物品池 `population_state.stock[sid]`（Pop 自有）**；`Settlement` 不加字段，木/石/铁仍在 F1，动物食物仍在 Eco 账户，地块浆果仍由 v1 直食扣减，不重复记账。
- **`jobs`**（9 个，顺序固定）：`woodcutter`（伐木工，action=`woodcut`，skill=gathering，workplace=resource，physical=true）、`carpenter`（木匠，recipe=`saw_planks`，skill=crafting，workplace=home）、`toolmaker`（工具匠，recipe=`make_tool`，skill=crafting，workplace=home）、`fisher`（渔民，action=`eco`，eco_work=fish，requires_ecology=true）、`hunter`（猎人，action=`eco`，eco_work=hunt，requires_ecology=true）、`herder`（牧民，action=`eco`，eco_work=raise，requires_ecology=true）、`cook`（炊事员，recipe=`cook_meal`，requires_ecology=true）、`scholar`（学者，action=`research`，research_per_batch=0.12）、`forager`（采集者，action=`forage`，skill=gathering，workplace=resource，share=0.28，min_slots=0）。defs 含 `name/action/skill/workplace/work_seconds/share/min_slots/physical/requires_ecology/attr{strength,dexterity,perception}/skill_affinity/research_per_batch/recipe?/eco_work?/description`。`action` 允许 `woodcut/forage/recipe/eco/research`。`share` 为岗位需求比例（当前 0.34/0.10/0.05/0.07/0.04/0.05/0.03/0.04/0.28，总和 1.0）；min_slots 前 8 个为 1、forager 为 0（避免小人口夹具抢占首批岗位；3 人测试仍为伐木/木匠/工具匠）。**岗位分配**按在岗成人（含老年，不含儿童）在生态可用岗位间按 `min_slots` + `share` 分配（先满足 min，再按 share 分配余量）。**“缺工/空岗”**在 `population_employment` 中另以 `desired`（按聚落总人口×share，至少 min_slots）与 `staffed` 的差 `open` 表示；`target` 为按成人数分配到的编制。因此有儿童/成人不足时会出现真实空岗，而不会把儿童算作劳动力。
- **`recipes`**：`saw_planks`：wood 2 → plank 1，2.4s，crafting；`make_tool`：plank 2 + wood 1 → tool 1，3.2s，crafting；`cook_meal`：animal_food 2 → meal 1，2.4s，crafting。inputs 可引用 F1 资源 `wood/stone/iron`、Eco `animal_food` 或 Pop stock 物品；outputs 仅 Pop 物品。原料在批次**完成时**再次校验并扣除；缺料进入 `work_blocked`（可解释停工），不预留、不产生负库存。木/石/铁从工作者的 **本聚落** 库存扣除；`animal_food` 经 `sim.ecology_consume_food(sid,2)`，Eco 返回 `consumed` 后才产出 meal。木/石/铁/动物食物消耗在 Eco 下一 tick 由对账计入 `sinks.consumption`（Pop 不绕开 C1 账户）。
- **工坊/工作点**：P1 最小实现不新增 3×3 建筑（500 夹具已占满可建格；可见工坊/资产留待 J1/UI 集成）；工艺/炊事/学者/渔猎牧以**户为生产点**（工作点=自家门廊，通勤简化为至住址；渔猎牧的区位资源由 Eco 在水域/林地/草地实际扣减，Pop 不重复建资源池）；伐木工以**最近可砍树**为工作点并搬运回聚落。`raw_wood_cap = max(raw_wood_cap_min, ceil(人口×raw_wood_cap_per_person))` 是 Pop 的原料仓容（仅为 P1 生产链设的软上限，通过暂存 `Settlement.wood` 参与 Eco 池；不修改 F1 `settlement_wood_capacity` 函数）；木材入库不受 v1 4 格容量阻挡，避免 500 人夹具无仓库导致生产链不可用；F1 容量函数/旧值保持不变。工具库存提供最多 +10% 工效（`tool_bonus`，上限见 data），不消耗工具。
- **E2 数据来源**：只读 `data/races.json`（不修改、不写死种族 id）；映射见 §5。

## 4. 个体/家庭/工作数据结构

Person 新增字段（仅 Pop 启用时写入存档 `persons[].pop`；默认/legacy 不写，旧档缺省补默认）：
`sex("female"/"male")`、`age_days`、`life_stage("child"/"adult"/"elder")`、`health`、`body_temp`、`illness_days`、`injury_days`、`health_cause`、`profession`（job id）、`skills{skill: level}`、`household_id`、`spouse_id`、`parent_ids[]`、`child_ids[]`、`guardian_id`、`next_birth_at`（sim_time 秒）、`pregnant_until`（sim_time 秒；-1 无）、`work_phase(""/commute/work/cut/forage/haul/warm/blocked)`、`work_target(Vector2i)`、`work_timer`、`work_blocked`、`eat_source(""/"meal"/"berries"/"eco")`。`sheltered`/`workplace`/`efficiency` 为派生只读。Person 仍只由 `Population._add_person` 创建；死亡仍从 `persons` 移除。

- **户 `households`**（`population_state.households`，id→对象）：`{id, settlement_id, house_id, head_id, member_ids[], founded_day}`。初始每人一户（与现有房对应）；婚配合并为同户；户内成员共享 `home_id`；`house.owner_id` 为户主/产权人。空屋=无户占用。
- **家庭**：`spouse_id`、`parent_ids`、`child_ids`；子女随户、`race_id` 继承母亲且父母同族（同族婚育硬约束）；子女 3 游戏日成年；老年阈值=`lifespan_days×elder_ratio`；老死=`age_days≥lifespan_days`。同聚落、同种族、异性、成年、未婚、**无子女**、健康≥`min_marriage_health` 的单身者可婚配（`population_marry` / 自动婚配）；跨族/近亲/未成年/已有配偶拒绝。**丧偶且无子女者可再婚**（进入自动婚配候选）；有子女（含已成年子女）者不再婚。无恋爱/士气/文化/关系网（D4 留 P2）。
- **出生**：婚配女性满足健康/饥饿/食物安全/住房/**本聚落人口上限**/同户未成年子女上限/生育间隔后进入妊娠（`gestation_days`）；到期且条件仍成立时出生；子女数、父母、户、聚落、种族、性别（`population` 流）落档。**孤儿监护（非收养/不转户）**：仅同族、同聚落、有房、健康≥阈值的成人；优先同户成年成员，其次同聚落同族成人；无合适监护人时保留原户并记录 `guardian_id=-1` 的聚落监护状态。**不做跨族收养/通婚/混血**。
- **继承/丧偶/孤儿**：(1) 死亡先结算携带物（`held_wood/stone/iron` 退回本聚落库存，避免 Eco 误记损耗）；(2) 房屋产权/户主优先存活配偶，其次最年长成年成员，再次最年长未成年子女（后者触发监护）；无继承人则房屋回到空屋池；非户主/非产权人死亡不改变房屋产权；(3) 配偶 `spouse_id=-1`，记丧偶事件；(4) 未成年子女失去双亲后**不转户/不搬离继承住房**，指定同族合格监护人（同户成年成员优先，否则同聚落同族成人；无则 `guardian_id=-1` 聚落监护）；(5) 记死亡原因/生命史/墓碑（`deceased`），之后从 `persons` 移除；(6) **监护人死亡时**：由死者监护的未成年人立即改派同族合格监护人（同户成年优先，否则同聚落同族成人；无则 `-1` 聚落监护）并写 `guardian` 事件/生命史/cause，不留悬空或跨族 `guardian_id`；被监护者已成年则清空 `guardian_id`（成年转换同样清空）。工具/木板/餐食/浆果为聚落库存，不随个人继承；技能不继承。
- **搬迁/归属一致性**：`sim.assign_person_to_settlement(p,sid)` 在 Pop 启用时改为**整户搬迁**语义（先在目标聚落找空屋；无空房则整户搬迁原子失败、不释放旧房/不改归属；找到则释放原房→更新全部成员 `home_id/settlement_id/faction_id`），不允许“人在 A、家在 B”；`sim.assign_house_to_settlement(h,sid)` 在有住户时迁移该户并保留房屋，保证一致；`sim.assign_structure_to_settlement/assign_site...` 仍 F1 语义。`set_person_race` 在 Pop 启用时仅允许无配偶/无子女/户内无跨族成员的单身者；婚配后改族拒绝。直接调用 `FactionModule.*` 绕过不保证（契约要求走 Sim 门面）。`population_migrate_household(hid,sid)` 为显式辅助。
- **自然迁入**：Pop 启用时关闭 v1 `_try_natural_migration`（500 夹具/聚落边界清晰；人口由出生/死亡驱动）；P2 可另做迁移。V1 迁入仍存在于 Pop 关闭路径。
- **工作状态机**：`_decide` 在 hunger/夜间/工地逻辑后、v1 储备采集前调用 Pop：`population_try_start_work(p)`（儿童不工作；体温过低先回家取暖 `warm`）；`popWork` 的 5Hz 推进由 Pop 完成；夜间/饥饿中断/死亡清理与 v1 一致。**采集者**：`action=forage`，在势力领土（默认势力用本聚落成员所在区域）内 BFS 找最近有浆果地块→通勤→`forage` 计时（work_seconds）→该地块 `berries-forage_yield`、`total_berries-同量`、本聚落 `stock.berries+同量`、`berries_foraged` 计数/统计、技能成长；浆果库达 `berry_storage_cap` 或范围内无浆果→`blocked`（“浆果库已满”/“本势力区域没有可采集的浆果”），重试。`forage_yield=2` 是为三族/两年稳定：兽人食量 1.3×、寿命 60 日（老年占比高），第一版每趟只采 1 浆果时第二年冬季兽人浆果库仍会耗尽（167→125）；提高每趟产量让各聚落能在冬前填满库容。原型简化：采集后直接记入聚落浆果库（不单独搬运；木材已有完整搬运链）。缺料/缺工/无树/满仓/生态未启用/无可用鱼羊等进入 `blocked`，保留原因并定期重试；`population_employment` 展示岗位目标/在岗/空缺/停工。
- **工时/通勤/班次**：仅白天（v1 昼夜）工作；家门/资源点通勤使用既有 BFS/移动；无复杂轮班；工效受种族属性/技能/地形亲和/栖息地/污染/健康/阶段/工具影响（§5）。
- **需求/健康/死亡**：保留 v1 hunger（高=饿）与 energy；Pop 只在 5Hz 速率上乘种族 `food_need/energy_need` 与阶段系数；`population.core` 1Hz 更新：体温趋近（有房/在屋内/在自家门廊=庇护；失温/中暑/饥饿/力竭/病/伤扣健康；恢复条件；不随机秒杀）；死亡：老死、健康≤0 的 starvation/exhaustion/cold/heat/illness/injury/drowning；死因/生命史入 `population_state`（有界）。轻病/工伤为原型概率低事件，只扣健康/降工效，不直接致死；D5 完整版留 P2。取暖：每聚落每游戏日**至多一次成功** `ecology_consume_heating(sid)`；`heating[sid]={last_day,shortfall,demand,consumed}` 入档，防止读档重扣；浮点尾差（<0.001）按满足处理；缺薪柴时室内保温目标下降 `unheated_shelter_temp_penalty`。**睡眠/晚归**：Pop 启用路径下黎明不再无条件重置 `goHome`；夜间长途回家者若天亮才到、且 `energy < rest_energy_threshold`，到达家门后仍进屋补觉；白天在屋内且精力低于阈值也继续补觉到阈值（legacy 路径保持原行为）。**搬迁/成家安置**：自动/手动婚配的迁入方、整户搬迁、入住空屋时把成员实际放到新家门口并清理旧状态（路径/食物目标/工作目标/室内），避免“人在旧区、家在新家”导致夜间回不了家、长期通勤耗尽精力。**体温平衡**见 needs 说明。无独立“口渴/饮水”状态（P1 设计纲要 §5/任务 D1 未列；Eco 水文/季节经温度与食物链生效；如需 D1 扩展由契约另议）。

## 5. E2 种族效果（数据驱动，仅 Pop 启用路径）

只读 `race_def` 的 `physiology/skills/tech_affinity/ecology/society`；不修改 `races.json`，不写死种族 id。同条件对比见 `tests/test_population.gd` / `population_race_summary()`。

| 数据字段 | P1 生效位置 | 可观察 |
| --- | --- | --- |
| `physiology.food_need` | 清醒/睡眠饥饿速率倍率 ×阶段系数（child 0.6/elder 0.85） | 同时间 hunger 增量 |
| `physiology.energy_need` | 清醒精力消耗倍率（睡眠恢复不变） | energy 下降速度 |
| `physiology.lifespan_days` | 老年阈值、老死年龄 | 生命阶段/寿命事件 |
| `physiology.reproduction_rate` | 生育间隔 ÷reproduction_rate、自动妊娠机会 | 出生数/间隔 |
| `physiology.strength/dexterity/perception` | 岗位 `attr` 权重 → 工效；dexterity → 技能成长；perception → 渔猎/采集工效 | 批量耗时/技能等级 |
| `physiology.terrain_affinity` | 移动预算倍率（`advance_path`）；工作地地形亲和 | 移动/工效 |
| `skills.<job.skill>` | 岗位相关种族技能倍率（权重 `skill_affinity`）；个人 `skills` 等级成长 | 工效/技能增长 |
| `tech_affinity` + `skills.research` | 学者岗位每次研究产出 | `population_race_summary.research_rate`/势力知识 |
| `ecology.habitat` / `forest_dependency` | 当前区域 `theme` 是否栖息地、森林依赖 → 工效 ± | 工效/岗位产出 |
| `ecology.pollution_sensitivity` | 当前区域 Eco `degradation` → 工效惩罚（Eco 启用） | 退化区工效 |
| `society.aggression/trade_bias/...` | P1 **只读指标**（`population_race_summary`/profile）；不做暴力/外交/贸易（P2） | 倾向数值；`conflict_tendency` 仅展示 |

- 移动：`advance_path` 的预算乘 `terrain_affinity[当前地形]`（缺失键 1.0，山地/森林/草地由数据给出），仅 Pop 启用时生效。
- 研究：学者工作批次把 `research_per_batch × tech_affinity[current_research 或 gathering] × (0.7+0.3×research 技能倍率) × 技能/属性因子` 加到其所属势力 `Faction.knowledge`（不改变 P0 `Technology.knowledge_rate` 的默认/科技逻辑；多势力只增自己势力知识，政策/科技树仍非 P1）。

## 6. 与 Eco/F1/C1/C4 的对接（冻结接口消费）

- **食物**：饥饿≥`HUNGER_SEEK` 且人在住址 `meal_search_radius_tiles`（6 格）内时，Pop 优先回家/就近进食，来源顺序 **meal（Pop stock，−55 饥饿）→ berries（聚落浆果库，−42）→ Eco 动物食物（`ecology_consume_food(sid,1.0)`，−36×consumed）**；有 meal/浆果库但不在家附近（远处伐木/采集/通勤）时不长途空跑回家，先按 v1 就近吃地块浆果；库存不足/不在附近时回退 v1 浆果直食（不改变 Eco 浆果池/不重复记账）。`population_try_start_meal` 由 `_decide`、睡眠饿醒钩子调用。**浆果库**由采集者补充、全聚落成员共享，是冬季（Eco berry_mult/growth 降低）的主要缓冲；3 势力 100 日诊断显示无浆果库时冬季饿死 183 例，加入采集者+浆果库后降至 8 例。
- **食物安全/出生**：`food_supply = Eco 食物账户 + 聚落成员所在区域的浆果总量 + 本聚落 meal + 本聚落浆果库 berries`（近似；不双计：地块浆果与库存浆果分开；H3 可解释；components 提供 berries_on_tiles/berries_stocked/animal_food/meals）；`per_capita ≥ food_per_person_min` 才允许妊娠/出生条件。
- **C4 工作**：`ecology_work_options(sid)` 快照按 `work_type`/可行区域选；完成一个工作批次调用 `ecology_work(sid, work_type, region, effort=1.0)`（`raise` 增畜不增食；`fish/hunt` 入 Eco 账户；失败无副作用→blocked 重试）。无预留，Pop 按工人绑定；不直接改鱼/羊数组或食物账户。
- **取暖**：`ecology_heating_demand(-1,sid)` → 每聚落每游戏日至多一次成功 `ecology_consume_heating(sid)`；记录 consumed/demand/shortfall；不足时室内保温目标下降；不调用时木材减记由 Eco consumption 解释（Pop 启用时按日调用）。`population_state.heating[sid]={last_day,shortfall,demand,consumed}` 入档。
- **清地 E-R2-2**：`Sim.place_blueprint_at_tile` 在蓝图落位**实际清除** 3×3 立木/浆果前后统计并调 `ecology_note_building_clearing(region, wood, berries)`；`Population._complete_site` 对居民自建工地清地同样调用（若蓝图已清则为 0，不双计）。仅 Eco active 生效；否则无副作用。
- **死亡携带 E-R2-6**：Pop 死亡先退回 held 资源到本聚落（见 §4），不依赖“损耗”归因。非 Pop/旧路径仍保持既有 Eco 归因说明。
- **F1 库存**：木/石/铁读写 `p.settlement_id` 对应 `Settlement`；建造支付/采矿入库/仓库容量在 Pop 启用路径按 p/site 的 settlement 路由；默认聚落与 `sim.wood/stone/iron` 等价。`Sim.wood` 等公共默认转发语义不变。
- **区域归属**：多势力配置由 Pop 调 F1 `set_faction_region` 声明各势力 2 区领土（[0,3]/[1,4]/[2,5]）；**聚落 `region_id=-1`（跨区）**，不锚定单区；Eco 工作选项按“聚落成员所在区域”汇总（成员分布在势力两区）。区域/聚落交叉校验复用 F1 读档校验；新建/读档后 `rebuild_affiliation_indexes`。默认单势力（`polities=1`）不声明区域领土，聚落 `region_id=-1` 与 P0 一致。
- **生态归因**：Pop 加工从 F1/Eco 资源扣原料，Eco 下一 tick 归类到 `sinks.consumption`（C1 守恒）；成品在 Pop stock；不写入 Eco `ledger`、不重复计。清地/取暖/动物食物/死亡退回各有专门 hook。

## 7. 只读门面（Observer/H3/P2 用；不改状态、不耗 RNG）

| Sim 门面 | 返回摘要 |
| --- | --- |
| `is_population_enabled()` | bool |
| `population_person(p_or_id)` | 个体档案：id/name/alive/race/settlement/faction/sex/age_days/life_stage/health/hunger/energy/body_temp/sheltered/profession/work{...}/skills/spouse/parents/children/household/home/death_cause；死亡者从 `deceased` 返回 |
| `population_person_history(pid, limit=20)` | 有界生命事件 `[{kind,text,day,sim_time,data?}]`（出生/成年/婚配/生育/病伤/职业/死亡/搬迁等） |
| `population_households(sid=-1)` / `population_household(hid)` | 户列表/单户（成员、房、聚落、户主） |
| `population_employment(sid=-1)` | 分岗位目标/在岗/空缺/停工名单/原因/技能/工效、按聚落 |
| `population_stock(sid=-1)` | 本聚落 Pop stock（meal/plank/tool + 库存上限/原料仓容） |
| `population_overview()` | 总人口/存活/出生/死亡/婚姻/户/无房/各聚落与种族计数/每聚落容量与人口/平均健康/饥饿/体温/食物安全/岗位/库存/死亡原因 |
| `population_race_summary(sid=-1)` | 每族人数/平均健康/饥饿/体温/寿命/研究速率/工效指标/栖息地适配/aggression 倾向等（仅展示，不做冲突） |
| `population_causes(limit=20)` | 最近结构化事件（新→旧，最多 120）：`{kind,text,day,sim_time,person_id?,settlement_id?,race_id?,data?}` |
| `population_food_security(sid=-1)` | `{supply,per_capita,threshold,ok,components}` |
| `population_work_status(p)` | 当前岗位/阶段/目标/计时/停工原因/工效/工作地点（派生） |
| `population_job_definitions()` / `population_recipe_definitions()` / `population_item_definitions()` | 数据定义的只读副本 |

动作/测试门面（非只读；Observer 不应调用）：`enable_population(options)`、`population_assign_job(p, job_id)`、`population_marry(a,b)`、`population_migrate_household(hid,sid)`、`population_migrate_person(p,sid)`、`population_assign_job` 等。**不新增** `Sim.marry/give_birth/spawn_child`（`test_data` 红线）。

## 8. 存档（v4 增量；Eco 语义保持）

- `Save.VERSION` 仍 3；`ECOLOGY_VERSION=4` = 大世界 + `ecology`；Pop 启用**必须**生态启用，因此仍写 v4（不新增 v5、不改 v1–v3 选择）。v4 新增**可选**顶层 `population`；旧 v4 无此块仍可读且不启用 Pop。`world_config["population_systems"]=true` 标记启用；`population` 块缺失但标记为 true 的档拒绝（可读原因）。
- `population` 块：`enabled`、`tick_count`、`next_household_id`、`caps{sid:int}`（每聚落人口上限，总和=全局上限）、`households{}`、`stock{sid:{item:int}}`、`heating{sid:{last_day,shortfall,demand,consumed}}`、`counters{births,deaths,marriages,...}`、`stats{}`、`causes[]`（≤120）、`histories{pid:[...]}`（每人≤20）、`deceased{pid:{...}}`。Person 的 §4 字段在 `persons[].pop`。**派生数据**（Eco work options、临时站点缓存、派生索引）不入档；读档重建（家庭/户/归属/岗位/工作状态从字段恢复）。为使文件 round-trip 规范签名一致，`stats`/事件 `data`/`deceased` 中的数字在导出时统一为 float（消费方按数字处理，不依赖 int）；`causes/stats/histories/deceased` 有界。
- 失败不污染：`parse_state` 在提交前校验 `population` 块与 `persons[].pop` 类型/引用/范围（户 id 唯一、成员存在且互斥、house/head 存在、stock 非负、计数非负、未知 job/item 拒绝、配偶互指、parent/child 对称、年龄/健康范围等）；任何失败不改当前 sim。读档提交顺序：Eco/RNG 校验 → 模式/系统 → 实体/F1/资源 → 重建归属/区域/空间 → `Ecology.apply_state` → `PopulationSystems.apply_state`。缺 `population` / 缺 pop 字段的 v4 旧档保持 Pop 关闭。
- **I3**：v1–v3→v4 迁移仍由 P1-Integration/I3 负责；本分支只保证 v1–v4 既有可读性（不实现迁移）与 v4 Pop round-trip。Pop-only 场景不写档（必须 Eco 开启）。
- **旧档 RNG 流**：v1–v4(Eco-only) 档不含 `population`/`lifecycle` 流；读入到已创建 Pop 流的运行时会移除这两个多余流，保持读档签名与源档一致。Pop 档保存两流；`_rngs` 仍保存 `base_seed` 与其他既有流。
- 卫生：`population_state` 由 `PopulationSystems.export_state()` 深拷贝；`population_causes/histories` 有界；`population_person` 返回副本；UI 状态不入档。

## 9. 性能/验收与测试计划

- **性能目标**：500 全图个体/6 区/5Hz + Pop 1Hz + Eco 1Hz，`bench_world` 或新 `bench_population` mean ≤8ms（p95/尖峰报告；不删个体、不聚合）；记录硬件/种子/耗时。优先优化岗位决策/寻路复用/数据索引；如不可达按 docs/11 升级 Lead 并记录；不降个体 tick 除非 Lead 批准。
- **测试**：`tests/test_population.gd`（129 项）覆盖 D1（需求/健康/体温/庇护/死因/不随机秒杀/季节/取暖/食物/**白天低精力补觉**）、D2（出生/成长/3 日成年/老年/老死/同族/无跨族负测/家庭/户/搬迁/继承/丧偶/孤儿/**监护人死亡改派**/人口随食物住房健康变化/上限）、D3（岗位/技能/工效/配方链/缺料缺工/搬运/多聚落库存/Eco work/选项过期重试/**采集者浆果入库/浆果库进食**）、E2（三族同条件对比：食量/精力/寿命/生育/工效/移动/技能成长/研究/栖息地）、1–3 势力归属/库存独立/**6 区人口不空置/跨区聚落与领土**、确定性/读档/坏档/v1–v4 兼容、边界（无房/无食/无岗位/无树/无生态/无鱼羊）、清地/死亡归因、legacy 门控。
- **回归**：P0 760/0（含 UI 126）+ Eco 154/0 + Pop 新增；`git diff --check`；`bench_world` 不显著恶化；500 人 60s 基准；2 游戏年长跑（优先全 5Hz 500 人；若环境耗时，报告分阶段/降频并明确不作为 R3 通过证据）。
- **M0–M4 证据**：见 [docs/21](21-p1-pop-report.md)。

## 10. 接口补充请求/待集成确认

1. `docs/17` Eco 冻结契约与本补充在 v4 的兼容：Pop 启用要求 `ecology=true`，旧 v4 无 `population` 仍读；如 Integration 认为 v4 不可扩展，需改用 v5/迁移，本分支未擅自升版。
2. E-R2-2 清地在 `Sim.place_blueprint_at_tile` 与 `_complete_site` 两处接线；请 Eco/Review 复核 disturbance 不双计。
3. `Settlement.wood` 在 Pop 启用路径可超过 F1 `settlement_wood_capacity`（P1 原料仓容）；F1 容量函数未改。若 Integration 要求严格容量，需在 P2 增加仓/工坊建筑或扩展 F1 语义。
4. 多势力仅容器+个体/库存/岗位独立 tick；势力科技/时代/外交/贸易/战争行为未做（P2 F2/F3/G1）。学者只累加各势力 `Faction.knowledge`，不推进其科技/时代。
5. H3 观察台/UI 未在本分支实现；§7 只读门面供 Observer 接入；如需新增命名/字段由契约变更。
6. 无独立口渴状态；无妊娠并发症/难产；无个人财富/技能继承；无跨聚落物流；无自动灾害（P2）。再婚仅限“丧偶且无子女者”进入自动婚配；有子女者不再婚。
7. 全 5Hz 200 日长跑与 UI 60 FPS 需 R3 综合复测；本报告给出本机证据与限制。
8. 多聚落人口上限分区（`population.caps`；500/3 → 167/167/166 按初始聚落人口比例，总和=全局上限）是为三族/多势力长期稳定做的 P1 规则：旧“全球单一名额”会让过期妊娠先占名额，导致短寿/低繁殖种族被挤出。若 P2 F2/F3 要做自由迁徙/竞争改变名额，请重新设计并走契约变更。
9. **浆果库/采集者为 P1 食物储备原型**：Eco 冻结的冬季浆果再生（`berry_mult`/`growth_mult` 下调）低于 500 人消耗；不新增采集者与聚落浆果库时，100 日诊断显示冬后人口从 500 崩到约 209（饿死 183+ 力竭 41）。新增 `berries` 物品（浆果库上限 2400/聚落）与 `forager` 职业（share 0.28），并设 `forage_yield=2`（每趟入库 2 浆果）以覆盖兽人 1.3× 食量与高老年占比的第二年冬季。100 日诊断（yield=1）稳定在 500（min 492），饿死 8、力竭 2、无冷死；最终 `forage_yield=2` 的 200 日结果见 docs/21 §7.2。采集者采集后直接入库（不单独搬运）为原型简化。**请 Integration/Review 确认**：新增物品/职业/采集-储藏闭环、以及将 `ambient_body_scale` 由 0.12 调为 0.06 的平衡改动是否接受；若要求严格不改数据契约，需回到 Eco 侧调整冬季再生或在 P2 做仓/物流实体。
