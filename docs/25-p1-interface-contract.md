# P1 接口契约整合（P1 Total Interface Contract / Handoff Index）v1.0（docs/25）

> 日期：2026-12-30 ｜ 状态：**集成交付审核通过（PASS，2026-12-30，[docs/26](26-p1-lead-review.md)）；P1-Observer 第二轮必要审核通过（docs/28）；最终基线 `4100092` 的 R2 综合通过（PASS，2026-12-31，[docs/29](29-p1-r2-final-review.md)：2 年长跑 96/0、全量 1288/0、四项 Minor 关闭）；R3 最终验收通过（[docs/30](30-p1-r3-final-review.md)；`p1` tag 已创建、P2 可启动）；非冻结契约**（`p1/integration` 代码基线 **`d99a691`**；其后 docs 收尾提交仅改文档/索引，不改代码）——P1 集成交付的整合/索引/交接文档，由 P1-Integration（`p1-lead`）维护。**Eco/Pop 的冻结规范仍是 [docs/17](17-p1-eco-interface-addendum.md) v1.0-frozen 与 [docs/20](20-p1-pop-interface-addendum.md) v1.0-frozen，P0 规范仍是 [docs/03](03-p0-core-interface-contract.md)**；本文件不改写、不替代它们，也不是最终验收：不创建 `p1` tag、不合并 `main`（待 R2 综合/R3）。
> 性质：**整合/索引/交接文档**——不重写、不改写任何已冻结条款；Eco/Pop/P0 的规范文本以原件为准，本文件只做交叉引用、一致性说明、版本/I3 状态与交接索引。冲突时以源文档冻结原文为准；本文件 §10.3 记录已知历史表述偏差，不改原文。
> 依据：[P1 总任务](11-p1-brief.md) ｜ [P0-Core 契约](03-p0-core-interface-contract.md)（含 §13 P0-World、§14 P0-Data）｜ [Eco 接口 docs/17](17-p1-eco-interface-addendum.md)（v1.0-frozen）｜ [Pop 接口 docs/20](20-p1-pop-interface-addendum.md)（v1.0-frozen）｜ [Observer 报告 docs/15](15-p1-observer-report.md) / [R1 审核 docs/16](16-p1-observer-review.md)（`p1/observer`，R1 通过）｜ [docs/22 §4 Lead 决定](22-p1-pop-review.md) ｜ [docs/23 集成工作文档](23-p1-lead-brief.md) ｜ docs/18/19/21 证据。
> 代码基线：`p1/integration` 代码提交 = **`d99a691`**（I3 提交；docs 收尾提交后 HEAD 前进，代码不变）← `a85d168`（Observer 缺失 `.uid` 补齐）← `77ce3a9`（合并提交：`3ac330c`（`p1/pop`，含 Eco+Pop）+ `01cbaf0`（`p1/observer`，tag `p1-observer-r1`））← `3ac330c`。`77ce3a9` 相对 `3ac330c` 的 `scripts/sim/**` 零改动（仅 main.gd/observer_ui.gd/tests/docs 进入）；`a85d168` 仅补 observer `.uid`；`d99a691` 仅加性修改 `scripts/sim/save.gd`、`scripts/sim.gd`，新增 `tests/test_legacy_migration.gd(+.uid)` 与 README I3 小节；docs/15/16 已在集成树。本文符号/行为已按 `d99a691` 工作树复核（`scripts/sim.gd`、`scripts/sim/save.gd`、`scripts/sim/ecology.gd`、`scripts/sim/population_systems.gd`、`scripts/sim/time.gd`、`scripts/sim/content_registry.gd`、`scripts/sim/rng_streams.gd`、`scripts/ui/observer_ui.gd`、`scripts/main.gd`）。I3 已由 Lead 批准并实现（§7）。
> 读者：p1-lead、p1-observer（入口启用 Eco+Pop / H2 深化 / H3 / A7 / J1）、审核会话（R2 综合、R3）、P2 设计者。

## 1. 文档状态、权威与变更流程

### 1.1 规范来源与状态

| 文档 | 层/范围 | 状态 | 在本契约中的角色 |
| --- | --- | --- | --- |
| [docs/17](17-p1-eco-interface-addendum.md) | Eco：B2 / C1–C4 / 生态数据 / v4 Eco 块 | **v1.0-frozen**（R2-Eco、E-R2-1 复审通过；E-R2-2/E-R2-6 后由 Pop 关闭） | Eco 层唯一规范；本文件只索引 |
| [docs/20](20-p1-pop-interface-addendum.md) | Pop：D1–D3 / E2 / 人口数据 / v4 可选 `population` 块 | **v1.0-frozen**（R2-Pop 通过；docs/22 §4 决定生效） | Pop 层唯一规范；对 docs/17 的增量，不改 Eco 冻结语义 |
| [docs/03](03-p0-core-interface-contract.md) §1–§14 | P0-Core / P0-World（§13）/ P0-Data（§14） | 已批准/验收 | P0 行为、legacy、旧测试、F1/E1 的规范；P1 只扩展、不改写 |
| [docs/15](15-p1-observer-report.md) / [docs/16](16-p1-observer-review.md) | Observer：H1/H2（R1） | R1 通过（tag `p1-observer-r1`） | Observer 只读、`register_mode`、H2 约束与交接依据；H3/A7/J1 未开始 |
| [docs/11](11-p1-brief.md) | P1 范围/验收/里程碑 | 有效 | P1 验收项与 I3 任务归属；其“v1→v4”概括表述按 §7 约束理解 |
| [docs/22 §4](22-p1-pop-review.md) | Pop 开放项 Lead 决定 | 生效 | 关闭/接受项（P-R2-1～P-R2-8 与 1–13 条决定，见 §9） |
| [docs/23](23-p1-lead-brief.md) | p1-lead 集成/合并/I3/交接 | 已执行；集成交付通过（docs/26） | 集成步骤、已知风险、给 Observer/审核的输入 |
| docs/18、19、21、22 §2–§3 | 报告/审核/数值证据 | 证据 | 只引用，不重写；已知限制见 §10.2 |

### 1.2 优先级（按层）与解释规则

1. **P0/legacy**：docs/03 优先；同一文件后 addendum 覆盖前文（§14.3 的 `Save.VERSION=3` 覆盖 §13.4 的 `Save.VERSION=2`；docs/17/20 再把读档版本接受面扩展到 v4）。P1 不改变 v1/v2/v3 的写回语义与 legacy 默认。
2. **Eco 层**：docs/17 优先；**Pop 层**：docs/20 优先；docs/20 是对 docs/17 的增量，不修改 Eco/F1/E1 冻结语义。两者对同一事项的开放项，以 docs/22 §4 的 Lead 决定为准。
3. **已关闭/已接受项**：以 docs/22 §4 + 已合并代码事实为准（尤其 E-R2-2、E-R2-6 已关闭；docs/17 中“Pop 尚未接线”的历史表述按 §10.3 勘误理解）。
4. **本文件（docs/25）**：只做整合、引用、差异说明与交接索引，**不新增冻结语义**；与源文档冲突时回退源文档原文。`I3` 一节为 Lead 定稿并已实现/提交的集成交付内容（§7、`d99a691`），仍属索引/交接性质；Eco/Pop 冻结规范原件优先。
5. 未覆盖的新需求 → 走 §1.3 变更请求；不得把 P2 范围（F2–F5、G1–G3、E3/E4、D4/D5 完整版等）带入 P1。

### 1.3 变更请求流程

- 任何对公共 `Sim` 门面/字段、`save.gd` 格式/版本、`data/*.json` schema、F1/E1 字段语义、`Sim` 调度顺序/频率、文本中“冻结”API 的新增或变更：先写**变更请求**（原因、影响面、兼容/迁移、测试计划）→ **Lead 批准** → 以新 addendum 或修订对应契约并复审 → 实现/合并。
- **不改写** docs/17、docs/20 的冻结条款；不静默改已验收断言/不跳过测试；不在集成分支静默改已验收行为。需要补充说明时，在本文件“勘误/状态注记”或新 addendum 记录。
- 文档编号：`docs/24-p1-lead-report.md` 为集成报告；本文件为 `docs/25-p1-interface-contract.md`（P1 总契约/交接索引）。docs/15/16 归 Observer，docs/17–19 归 Eco，docs/20–22 归 Pop，互不重排。

## 2. Eco 层（规范：[docs/17](17-p1-eco-interface-addendum.md)；本节为索引）

### 2.1 启用、门控与调度

- 生态**仅**在大世界 6 区/144×60 生效且必须显式启用：`configure_big_world({"ecology": true, ...})` 或 `sim.enable_ecology(options={})`（`options.ecology_hz` / `options.tick_hz`）；默认大世界 `ecology=false`（保持 P0 大世界行为、写 v2、无 `ecology`）。legacy 48×30 永不启用生态：`reset()`、`_prepare_mode_for_load()`、`_install_legacy_systems()` 清 `ecology.core` 并恢复 `core.berries/core.wood`；72s 日与 P0 旧基线不变。
- 启用后：`ecology.core` 是唯一生态/再生驱动，**order 15**、`hz=max(0.05, ecology_hz)`、默认 1.0；`core.berries`/`core.wood` 被注销且不再注册，`Sim.regrow_berries/regrow_wood` 在生态 active 时 no-op（**无双重再生**）。系统数：legacy **6**；默认大世界 **12**；Eco-only **11**；Pop 启用 **12**（见 §6.2）。
- 状态字段：`sim.ecology_enabled`、`sim.ecology_state`；`Sim.ECOLOGY`、`Sim.ECOLOGY_STAGE_ORDER` 为 Content 镜像；`Sim.DAYS_PER_YEAR=100`、`Sim.DAYS_PER_SEASON=25`。第三方/UI 只走门面，不直接依赖 `ecology_state` 内部结构（含 `stats`、`expected`、区域派生字段）。

### 2.2 数据：`data/ecology.json`

`version` 必须为 1（独立于 `Content.SCHEMA_VERSION=1` 与存档版本）。顶层键：

| 键 | 内容摘要 |
| --- | --- |
| `calendar` | `days_per_year=100`、`days_per_season=25`、`season_order` 固定 `spring/summer/autumn/winter` |
| `seasons` | 恰含四季；每季 `name/temperature_delta/rain_mult/evap_mult/growth_mult/berry_mult/wood_mult/fish_mult/sheep_mult/heating/spoilage_mult` |
| `climates` | 以群系/区域 theme 为键（须覆盖注册表全部群系与区域 theme）；`base_temp/rain_mm/evap_mm/water_capacity/soil/fertility/retention` |
| `hydrology` / `soil` / `succession` | 水文（`base_drain_per_day`、`neighbor_receive`、`moisture_relax_per_day`、`rain_index_scale`、`water_index_weight`、`rain_weight`、`water_prox_weight`、`retention_weight`、`moisture_floor/ceiling`、`initial_water_fraction`、`rain_variation`、`riparian_reach`）；土壤（`degradation_gain_per_day`、`degradation_recovery_per_day`、`degradation_cap`、`fertility_relax_per_day`、`fertility_recovery_per_day`、`soil_relax_per_day`、`base_fertility_mult`、`soil_degradation_loss`、`grazing_pressure_threshold`）；演替（`stage_order`、`vegetation_targets`、`bare_to_grass_days`、`grass_to_shrub_days`、`shrub_to_forest_days` 及转移条件对象） |
| `species` | `fish`、`sheep`（当前仅这两种被消费；额外 `species` 键被忽略） |
| `food` | `initial_per_settlement=8.0`、`spoilage_per_day=0.0025`、`heating_wood_per_person_per_day=0.020` |
| `carrying` | `per_tile_scale=0.22`、四权重 0.30/0.30/0.20/0.20、`degradation_loss=0.50` |

- **阶段 id/顺序固定**：`bare(0)`、`grassland(1)`、`shrubland(2)`、`forest(3)`、`wetland(4)`、`water(5)`、`alpine(6)`；数组顺序即索引。`wetland/water/alpine` 不在草地→灌→林演替链上。初始映射：`water/lake→water`、`alpine/mountain→alpine`、`wetland→wetland`、`forest→forest`、`bush→shrubland`、其余→grassland。`ecology_tile_state().stage` 为 int，`stage_name` 为 id。**存档可见稳定 ID**：季节、7 阶段、物种 `fish/sheep`、资源 `berries/wood/stone/iron/animal_food`、来源/去向/流量键、区域按 `region_order` 落档；重命名/删除破坏 v4 兼容，须走契约变更。
- **纯数据扩展**（改 `data/ecology.json` 即可）：调参、季节倍率、已有 id 气候、演替阈值、栖息权重、物种参数。**非纯数据**（需同时改 `content_registry.gd`/`ecology.gd`/存档校验，当前不支持）：新增物种、新增演替阶段、新增资源/来源/去向/流量键、新增区域 theme。
- 加载/校验：`Content.ensure_loaded()`/`reload_all()` 读 `data/ecology.json`；失败时 `Content.ECOLOGY` 保持空、错误以 `ecology.json` 前缀进 `Content.get_errors()`，P0 仍可运行。`Content.validate_dataset("ecology", data)` → `{ok, errors, value}`（不改已加载内容）。访问器：`Content.ecology_data()`、`ecology_season(id)`、`ecology_climate(biome_id)`、`ecology_stage_order()`（副本）、`ecology_species(id)`（未知→`{}`）；`Sim` 提供 `ECOLOGY/ECOLOGY_STAGE_ORDER` 镜像。
- 关键原型值（鱼/羊/食物/承载/退化阈值等）见 docs/17 §2.1；`domestic_max_share` 是家畜存栏**硬上限比例**（`raise`/`slaughter` 按它），不同于 `domestic_capacity_share`（繁殖目标），不可互换。

### 2.3 日历、气候与水文（B2）

- **72s = 1 游戏日**（`Cfg.CYCLE = DAY_LENGTH 42 + NIGHT_LENGTH 30`，`TimeModule.advance()` 未改）；`DAYS_PER_YEAR=100`、`DAYS_PER_SEASON=25`；第 1 天为春。`year=floor((day−1)/100)+1`；`day_of_year=(day−1)%100+1`；`season_index=floor((day_of_year−1)/25)`；`day_of_season=(day−1)%25+1`；`season_progress=(day_of_season−1+clamp(tod/CYCLE,0,1))/25`。`TimeModule` 纯函数：`year_of(day)`、`day_of_year(day)`、`season_index(day)`、`season_id(day)`、`season_name(day)`、`day_of_season(day)`、`season_progress(day, tod)`。`sim.ecology_season_info()` → `{enabled, day, year, day_of_year, season_id, season_name, season_index, season_day, season_progress, days_per_year, days_per_season, cycle_seconds}`；生态未启用也返回日历（`enabled=false`），可供 Observer 时钟/季节条使用。
- **区域气候/水文**：每区取 `theme` → `Content.ecology_climate(theme)`；`temperature_c = base_temp + season.temperature_delta`；`rain_mm = climate.rain_mm × rain_mult × rain_factor`；`evap_mm = climate.evap_mm × evap_mult × (0.80+0.20×clamp((temp+5)/35,0,1))`。`rain_factor` 每区每游戏日从 RNG 流 `"ecology"` 抽一次（`1−rain_variation+rand×2×rain_variation`，夹 0.4..1.6；`rain_variation` 夹 0..0.45），`weather_day` 记最后抽取日；区域字段 `temperature_c/rain_mm/evap_mm/inflow_mm/outflow_mm/river_mm/water_stock/water_capacity/water_index` 及区域均值。初始蓄水 `water_capacity×initial_water_fraction(0.60)`；`water_capacity` 由主题 `climate.water_capacity` 按水域/湿地占比放大 `clamp(base×(1+0.30×water_frac+0.20×wetland_frac),10,500)`；每日 `base_drain=stock×0.06`；`inflow` 按邻区数均分 `neighbor_receive(0.30)`；`net=rain−evap−base_drain+inflow`；`stock'=clamp(stock+net×dt_days,0,capacity)`；溢出计 `overflow` 入 `outflow`；`water_index=stock/capacity`，`*_mm` 为每游戏日速率/强度。
- **格尺度水分/河流**：`m* = water_index×0.30 + clamp(rain_mm/3.5,0,1.5)×0.30 + water_prox×0.35 + retention×0.15`（`temp<0` 时 ×0.82；夹 `[0.08,0.98]`），向 `m*` 松弛；水域恒 1.0。`water_prox` 以 `terrain=="water"` 为源 BFS，`riparian_reach=5` 步内 `1−d/(reach+1)`；地块 `ecology.{soil,fertility,water_retention,regrowth}` 可覆盖 climate 缺省。**河流解释（O8，已接受用于 P1，docs/19 §4）**：P0 无河流地物；Eco 不新增河道/流向网格；河流影响用“区域径流/出入流簿记（`river_mm/inflow_mm/outflow_mm`）+ 邻水格湿润（`water_prox`/riparian moisture）”表达；`disturb("flood")` 不生成河流；地图可见河流属 worldgen/terrain 的另项改动，超出 Eco 写范围。

### 2.4 资源账本与守恒（C1）

**资源 → 池（任一资源任一时刻只属于一个池）**：

| 资源 | 池 |
| --- | --- |
| `berries` | `Tile.berries`（地块池；Pop 可直采/直食；无 held 池） |
| `wood` | `Tile.wood_left` + `Person.held_wood` + 全部 `Settlement.wood` |
| `stone` | `Tile.ore`（`ore_kind=="stone"`）+ `Person.held_stone` + 全部 `Settlement.stone` |
| `iron` | `Tile.ore`（`ore_kind=="iron"`）+ `Person.held_iron` + 全部 `Settlement.iron` |
| `animal_food` | 鱼（×1.0）+ 羊（野生+家畜，×5.0）食物当量 + 各聚落 `food.by_settlement[sid]`；是“活体+已收成”的统一池 |

- 常量：`Ecology.RESOURCE_IDS=["berries","wood","stone","iron","animal_food"]`、`STOCK_RESOURCES=["berries","wood","stone","iron"]`；`SOURCE_KEYS=[regeneration,births,external]`、`SINK_KEYS=[consumption,heating,spoilage,mortality,disturbance,external]`、`FLOW_KEYS=[harvest,extracted,fishing,hunting,livestock]`。`Sim.wood/stone/iron` 是转发到默认聚落的属性；**`Settlement` 没有 `food` 字段**（F1 语义未改，docs/19 O4 接受）。
- **守恒式与账本**：`closing = initial + regeneration + births + external − consumption − heating − spoilage − mortality − disturbance − external`；`flows` 仅备忘、不进守恒式、不改 `closing`；`residual = closing − (initial + Σsources − Σsinks)`，tick 校验 `|residual|≤0.0005`，读档 `parse_state` 用 `≤0.001`。账本字段：`initial, sources{}, sinks{}, flows{}, closing, residual, check_ok`。`ecology_accounts()` → `{enabled, resources{res: 账本+current_stock}, check_ok, errors, stocks{..., components}}`；`ecology_ledger_check()` → `{ok, errors, residuals{berries,wood,stone,iron,animal_food}}`；`ecology_resource_account(resource_id)` 单资源账本（含 `current_stock`）。
- **tick 对账**：`_reconcile_tick` 比较 `expected` 与 `_measure()`：未入账减少按 `wood` 先 `pending_heating→sinks.heating` 余 `consumption`，其他 `consumption`；未入账增加记 `sources.external`；区域层减少记 `harvest`（berries/wood）或 `extracted`（stone/iron）流量并累计 `harvest_*_total`。**tile→held/settlement 的搬运不记 source/sink；地块被采走记 flow；总池真正减少才记 sink**。`_finalize_tick` 对齐 `expected`；`_align_ledger_closing` 差值 >0.0001 记 `external` 并递增 `stats.unclassified_adjustments`（安全网，正常应为 0）。
- **外部入口包装**：`place_food_at_tile`（浆果净增）、`paint_terrain_tiles`（清资源/截断默认聚落木库存；`refresh_terrain=true` 同步演替阶段）、`paint_ore_tiles`、`create_settlement`（初始木/石/铁记 external；**不**自动给新聚落食物账户充值；成功新建时显式建 0.0 账户）。机制：`Ecology.external_begin(self)` → 原操作 → `Ecology.external_end(self, cause, refresh_terrain)`；`_external_before` 单槽，**不要嵌套**，失败路径也须成对结束。未来新增直接增删池资源的钩子须复用。
- **不重复计数/木材链**：`berries` 地块池与 `animal_food` 账户分开；`ecology_stock_summary()` 的 `food` 只来自 Eco 账户，不得再加 `Tile.berries`；`Sim.wood/stone/iron` 与默认聚落库存是同一份数据；`accounts.stocks` 已汇总全部池与聚落，`current_stock` 仅展示。砍伐 tile→`held_wood`（reconcile 记 flow `harvest`，总池不变）→ 存入聚落（池间搬运，无账本项；`Economy` 受 `settlement_wood_capacity` 限制）→ 建造支付（总池减少，下一 tick `sinks.consumption`）。Pop 的 `raw_wood_cap` 入聚落不受 F1 4 格容量阻挡（**P-R2-2 已知限制**，F1 容量函数未改）；P0 建造仍从默认聚落支付，多聚落建造/支付属 Pop D3。清地损失由 `ecology_note_building_clearing` 记 `disturbance`（E-R2-2 已关闭，见 §2.6/§10.3）；死亡携带物由 Pop 退回聚落（E-R2-6 已关闭，§3.3）。

### 2.5 C2/C3 模型（土壤/水/肥力/承载/演替/扰动/恢复）

- **地块/承载**：存档字段（`ecology_state["tiles"]`，`y*cols+x` 行主序）`stage`(int 0..6)、`transition`(0..1，演替/退化进度，读档允许至 1.5)、`moisture`、`soil`、`fertility`、`degradation`、`vegetation`（均 0..1）；**派生不入档**：`carrying`、`static.{water_prox,retention,base_soil,base_fertility,regrowth}`、区域汇总/压力/容量，读档后重建；`ecology_tile_state(x,y)` → `{x,y,region_id,biome,stage,stage_name,moisture,soil,fertility,degradation,vegetation,transition,carrying,water_prox,retention}`，未启用/越界→`{}`。`carrying=(0.30×soil+0.30×fertility+0.20×moisture+0.20×vegetation)×per_tile_scale(0.22)×max(0,1−0.50×degradation)`（水域/高山 0）；区域 `carrying_capacity=Σ carrying`；区域均值只对非 water/alpine 的 `land_tiles`；`pressure=population/max(1,capacity)`，`human_pressure` 同；`harvest_pressure=max(浆果日采集/max(1,Σberry_cap×0.35), 木材日采集/max(1,Σwood_cap×0.12))`；`grazing_pressure=(wild+domestic)/max(1,sheep_capacity)`。
- **退化/恢复/再生**：`gain=degradation_gain_per_day×[max(0,harvest_pressure−1)+max(0,human_pressure−1)] + grazing_degradation_scale×max(0,grazing_pressure−threshold)`；低于阈值时按 `degradation_recovery_per_day` 恢复；退化影响植被/肥力/土壤目标、再生 `site_factor`、承载（×`1−0.50×deg`）与演替条件；`degradation` 被 `degradation_cap(0.85)` 截断。`restore(region_idx, effort)`：跳过有房屋/结构/工地格；grassy 阶段提升 `transition`、降退化、bare 立即→grassland；forest 只降退化；**不凭空生成资源**。再生：浆果 `berry_cap>0 且 berries<berry_cap` 时按 `site_factor×growth_mult×berry_mult` 累积（阈值 `sim.berry_regrow_time()` 默认 24s）；木材同理（`WOOD_REGROW_TIME=22s`，`wood_mult`，需 forest 阶段/地形）；`site_factor=clamp(m/0.45,0,1.2)×clamp(fert/0.50,0,1.2)×(1−0.55×deg)×regrowth`；入账 `sources.regeneration`。
- **自然演替**（有房屋/建筑/工地时暂停）：

| 转移 | 条件 | 进度 | 完成效果 |
| --- | --- | --- | --- |
| bare→grassland | moisture≥0.22、fertility≥0.12、degradation≤0.65 | 8 日 | stage=grassland、terrain=grass |
| grassland→shrubland | moisture≥0.34、fertility≥0.32、degradation≤0.40、vegetation≥0.40 | 14 日 | stage=shrubland、bush=true、berry_cap≥1 |
| shrubland→forest | moisture≥0.42、fertility≥0.45、degradation≤0.25、vegetation≥0.58 | 28 日 | stage=forest、terrain=forest、wood_cap≥4、bush=false |
| forest→shrubland（退化） | degradation≥0.72（且无建筑/工地） | 18 日 | stage=shrubland、terrain=grass、清空 wood_left/cap/regrow、bush=true、berry_cap≥1；立木损失记 `sinks.disturbance`、`stats.forest_decline`、cause `forest_decline` |

- **显式扰动（C3）**：仅 `sim.ecology_disturb(kind, region_idx=0, severity=0.5, settlement_id=-1)` 或 `Ecology.disturb`；`kind ∈ fire/flood/drought/logging`，`severity` 夹 0.05..1，逐格 `Hashing.hash01(x,y,salt)` 确定性掷值（salt 含 `world_seed/tick_count/region`）。`fire` 烧植被/立木/浆果并退化；`flood` 增湿、降肥力/土壤/植被、损浆果；`drought` 降湿/植被/进度；`logging` 按扫描顺序砍本区森林（`flows.harvest`，可入库部分入聚落，未入库记 `sinks.disturbance`，被砍格加退化）。P1 **不做自动灾害/天气事件系统**；不永久废档（演替/恢复可回草地/灌/林；被清零的 cap 后续演替恢复）。

### 2.6 C4 模型与工作/食物接口

- **鱼 / 羊**：鱼每区一种群，容量 `(water_tiles×6.5+wetland_tiles×2.0)×(0.70+0.30×water_index)`、初始 `capacity×0.45`，繁殖/自然/冬季/干旱/超容死亡（docs/17 §6.1），`births×yield_food(1.0)`/`deaths×yield_food` 入账，`water_index<0.30` 或超容时向邻区（最高 `water_index`）迁移（总迁徙 ≤`pop×0.12`，不计账本）。羊：`wild=capacity×0.24`、`domestic=min(3.0, capacity×0.62)`，`wild/domestic_growth_per_day`、`wild/domestic_mortality_per_day`、冬季 `winter_mortality`、超容死亡，按 `yield_food(5.0)` 记 births/mortality，放牧压力进退化；仅野生在 `grazing_pressure>0.95` 时迁往邻区（最低 `(wild+domestic)/cap`），家畜不自动迁徙。
- **工作选项/区域解析**：`ecology_work_options(settlement_id=-1)` → 数组，每项 `{work_type, region_id, available, feasible, yield_per_unit, reason}`；`work_type ∈ hunt/fish/raise/slaughter`；`available`：hunt=野羊数、fish=鱼数、raise=`max(0, capacity×domestic_max_share−sheep_domestic)`、slaughter=家畜数；`feasible` 要求 available ≥ 对应 `min_harvest_stock(1.0)`（raise ≥1.0）；默认为 `sim.default_settlement_id`（1）。区域解析：`region_idx>=0` 须合法且该区有该聚落成员；`<0` 且 `settlement.region_id>=0` 时仅当该区有成员才固定用该区；`settlement.region_id==-1`（多区聚落）时在“可用量≥1且有成员”的区域中选成员最多者，否则回退成员最多区域；无成员/无资源→失败或空选项；`options` 是快照，`work` 会重新校验，Pop 应重新规划。
- **工作执行**：`ecology_work(settlement_id, work_type, region_idx=-1, effort=1.0)`；`effort` 是**目标头/尾数**不是秒数；`heads=min(floor(effort), floor(available))`。成功 `{ok:true, reason:"", work_type, region_id, heads, yield, food_stock}`；失败 `{ok:false, reason, ...}` 且**无任何状态变化**（不创建 food 账户）。`hunt`/`fish`/`slaughter` 把 `heads×yield_food` 入聚落食物并记 `flows.hunting/fishing/livestock`；`raise` 增家畜、记 `sources.births`、**不增加聚落食物**（`food_stock` 不变，`yield` 仅新增家畜当量）。成功记 cause `work_<type>` 与 stats；仅成功路径确保 food 账户存在（raise 建 0.0；hunt/fish/slaughter 建并入账）。
- **食物账户生命周期（E-R2-1 修复后）/取暖**：只读 API 不写状态；账户不存在时 `ecology_food_stock(sid)` 返回 `0.0`、`ecology_food_available(sid)` 返回 `food_stock=0.0` 且**不创建 `food.by_settlement[sid]` 键**。`ecology_consume_food(sid, amount)` → `{ok, consumed, remaining, reason?}`：`consumed=min(stock, amount)`，`amount>0`；库存不足时尽量消耗且 `ok:true`（stock=0 时 `ok:false`）；失败（负/零 amount、无库存）不创建/不修改账户；成功才扣减并记 `sinks.consumption`、cause `food_consumed`。`attach` 时已存在聚落账户初始 `8.0`；`Sim.create_settlement` 成功新建显式建 `0.0`；绕过 wrapper/旧 v4 缺账户的聚落只读返回 0 且保持缺键，直到第一次成功写入才创建；每 tick 按 `spoilage_per_day×season.spoilage_mult` 对已有库存腐败（不创建新账户）。**取暖**：`ecology_heating_demand(region_idx=-1, settlement_id=-1)` → 每游戏日需求 `人数×0.020×season.heating`；`ecology_consume_heating(sid=-1)` 从聚落木库存扣 `ceil(demand)` 整数木材，记 `food.pending_heating` 与 `stats.heating_wood_total`，下一次 reconcile 拆为 `sinks.heating`（不足余下记 consumption）；**Eco 不节流**：Pop 每游戏日每聚落至多成功一次（docs/20 §4/§6）。
- **清地归因（E-R2-2 → 已关闭）**：`Sim.place_blueprint_at_tile` 在蓝图落位实际清 3×3 立木/浆果前后统计并调 `ecology_note_building_clearing(region, wood, berries)`（`sim.gd`）；`Population._complete_site` 对居民自建工地同样调用（`population.gd`），若蓝图已清则为 0、不双计；仅 Eco active 生效。**死亡携带（E-R2-6 → 已关闭）**：`Population._kill_person` 先把 `held_wood/held_stone/held_iron` 退回本聚落再移除个体（`population_systems.gd`）。

### 2.7 只读 API（`scripts/sim.gd` 精确门面；Observer/H3 用）

| Sim 门面 | 返回摘要 / 未启用安全返回 |
| --- | --- |
| `is_ecology_enabled()` | bool；未启用 false |
| `ecology_season_info()` | 日历/季节字典（含 `enabled`）；**未启用也返回日历** |
| `ecology_region_state(region_idx=-1)` | 区域字典（docs/17 §3.2/§5.2）；`-1`→**区域 0**；非法/未启用→`{}` |
| `ecology_tile_state(x, y)` | 格字典（docs/17 §5.1）；越界/未启用→`{}` |
| `ecology_accounts()` | `{enabled, resources, check_ok, errors, stocks}`；未启用 `{enabled:false, resources:{}, check_ok:true, errors:[]}` |
| `ecology_resource_account(resource_id)` | 单资源账本（含 `current_stock`）；未启用/未知→`{}` |
| `ecology_ledger_check()` | `{ok, errors, residuals{berries,wood,stone,iron,animal_food}}`；未启用 `ok:true`、残差 0 |
| `ecology_stock_summary()` | `{settlements:{sid:{settlement_id,name,faction_id,region_id,wood,stone,iron,food}}, held:{wood,stone,iron}}`；未启用→`{}` |
| `ecology_species_summary()` | `fish:{name,kind,total,capacity,regions[]}`、`sheep:{name,kind,total_wild,total_domestic,capacity,regions[]}`；未启用→`{}` |
| `ecology_causes(limit=20)` | 最近 cause（新→旧；存档最多 60；`limit` 至少 1）；未启用→`[]` |
| `ecology_stats()` | 累计统计快照（拷贝）；未启用→`{}` |
| `ecology_carrying_capacity(region_idx=-1)` | float；`-1` 为 6 区总和；未启用→0.0 |
| `ecology_pressure(region_idx=-1)` | float；`-1` 为总人口/总承载；未启用→0.0 |
| `ecology_map_data(kind)` | 行主序数组，长度 `cols×rows`；`kind ∈ moisture/soil/fertility/degradation/vegetation/carrying/stage/fish/sheep`；非法 kind/未启用→`[]` |
| `ecology_food_stock(settlement_id=-1)` | float；**只读**，账户不存在返回 0.0 且不建键；未启用→0.0 |
| `ecology_food_available(settlement_id=-1)` | `{settlement_id, food_stock, berries_on_tiles, note}`；**只读**，不建账户；未启用→`{}` |
| `ecology_heating_demand(region_idx=-1, settlement_id=-1)` | 每游戏日需求 float；未启用→0.0 |
| `ecology_work_options(settlement_id=-1)` | 工作选项数组（§2.6）；未启用/聚落不存在→`[]` |

**动作门面（非只读；Observer 不调用）**：`enable_ecology(options={})` → `{ok, already?, reason, tick_hz?}`（仅大世界）；`ecology_work(settlement_id, work_type, region_idx=-1, effort=1.0)`；`ecology_consume_food(settlement_id=-1, amount=1.0)`；`ecology_consume_heating(settlement_id=-1)` → `{ok, consumed, demand, remaining, reason}`；`ecology_disturb(kind, region_idx=0, severity=0.5, settlement_id=-1)`；`ecology_restore(region_idx=0, effort=1.0)`；`ecology_note_building_clearing(region_idx, wood_removed, berries_removed)`（void，供 Pop 清地；E-R2-2 已接线）。

- `ecology_map_data` 细节：`moisture/soil/fertility/degradation/vegetation` 为 float 0..1；`carrying` float；`stage` int 0..6（用 `Content.ECOLOGY_STAGE_ORDER` 或 `Sim.ECOLOGY_STAGE_ORDER` 取 id）；**`fish`/`sheep` 是区域级数值按格复制**（同区同值；`sheep`=野生+家畜），不是逐格密度；行主序（y 外层、x 内层），长度不匹配→`[]`。
- cause 结构：`{kind, text, day, year, day_of_year, season_id, region_id, tick, data?}`；`kind` 例：`attach, external, heating, restore, work_hunt/work_fish/work_raise/work_slaughter, disturb_fire/flood/drought/logging, succession, forest_decline, season, food_consumed`。`stats` 字段（`unclassified_adjustments`、`external_events`、`fish_caught`、`sheep_hunted`、`migrated_*` 等）随 v4 入档；读回后数字为 float，消费方按数字处理，勿依赖 int 类型。

### 2.8 RNG、确定性与性能

- RNG 流：`"ecology"`（天气：每区每日一次 `randf`）；`"animals"` 在 `Ecology.attach` 预创建并随档保存，**当前物种为确定性公式，未使用**（为后续随机扩展预留）。`main` 流 = `sim.rng`；地块初始化/火洪掷值用 `Hashing.hash01(x,y,seed)`。同种子/同配置/同操作序列（含相同 `ecology_hz` 与调度）→ 同结果；改 `ecology_hz` 改变 `dt_days` 与对账时点，结果不同属预期。
- `ecology_hz` 实测夹到 ≥0.05（0 **不是** 30Hz 连续；`configure_big_world` 注释已同步）；`Ecology.tick` 顺序：reconcile → 天气/水文 → 人口/压力 → 地块 → 区域汇总 → 物种 → 食物腐败 → finalize → 季节 cause；生态 tick 看到的是“上一次生态 tick 以来”的采集/食用/建造变化。性能/降级：默认 1Hz、每 tick 全图 O(8640) 扫描；降级先降生态 tick/地图细节，**不聚合/不删个体**；基准/长跑见 `tests/bench_ecology.gd`、`tests/longrun_ecology.gd`、docs/18。

### 2.9 v4 的 Eco 块（`ecology`）语义（细则见 docs/17 §9）

- 写/载荷：仅当生态 active → `version=4`（`ECOLOGY_VERSION=4`），同时写 F1 归属字段与 `factions/settlements`；否则按 P0 规则写 v1/v2/v3；**v4 必须带合法 `ecology`**。载荷（`Ecology.export_state`）：`enabled:true`、`tick_count`、`region_order`、`tiles{moisture,soil,fertility,degradation,vegetation,transition,stage}`、`regions[6]{key,water_stock,water_capacity,weather_day,rain_factor,harvest_berries_total,harvest_wood_total}`、`species{fish.regions[], sheep.wild[], sheep.domestic[]}`、`food{by_settlement, pending_heating}`、`expected{total{4}, region{4×6}}`、`ledger{5 资源}`、`causes[]`、`stats{}`；`static.*`、`carrying`、区域汇总/压力/鱼羊容量等派生字段**不入档**（`water_capacity` 入档），读档后重建。
- **`expected` 与 `pending_heating` 入档**：支持在生态 tick 之间存档；读档后下一 tick 的 reconcile 仍以存档 `expected` 为基线，不误记采集/丢失。`region_order` 读档时按注册表顺序重写（不取存档值）。`causes/stats` 数字读回为 float；`tick_count` 为 int。
- 读档条件/拒绝文案：`format` 正确、`version==4`、`mode=="big"`、含 `factions/settlements`（数组且含默认 id）、`content_schema==Content.SCHEMA_VERSION(1)`、TOP_KEYS+BIG_KEYS 齐全、`ecology` 为对象且通过 `Ecology.parse_state`、`world_config` 归一化后 `ecology=true` 再挂载；校验失败 `{ok:false, reason}`；`Ecology.parse_state` 先于 world/time/factions 解析，坏档不替换状态。拒绝文案（保留 P0 旧断言）：`version>4` → “存档版本 N 高于当前支持的 4，无法读取。”；v4 缺 `ecology` → “存档版本 4 高于当前非生态支持的 3，且缺少 ecology 字段，无法读取。”（含“高于”以兼容 `test_core`/`test_faction` 旧断言）；v4 非 big → “v4 生态存档必须为 big 模式。”/“存档 mode 必须为 big。”；缺 `factions/settlements` 等按 v3 规则拒绝。
- 不污染/不重抽/旧档：`Ecology` 校验先于状态替换；RNG `_rngs.from_dict` 校验先于模式切换/清生态，损坏 RNG 的 v4 不会半切换；`apply_state` 以 `roll_weather=false` 重建派生，保留 `weather_day/rain_factor` 与 RNG，下一次生态 tick 才抽新一天天气；非 v4 旧档的游离 `world_config.ecology=true` 被强制置 false（保留键），不会半启用。旧档当前行为：v1/v2/v3 读入已启用生态的 Sim 时 `_prepare_mode_for_load` 会 `Ecology.clear`；v1→legacy/6 系统/写回 v1；v2→big/12 系统/写回 v2；v3→big+F1/写回 v3；均关闭生态、不写 `ecology`、继续可模拟（迁移见 §7）。

## 3. Pop 层（规范：[docs/20](20-p1-pop-interface-addendum.md)；本节为索引）

### 3.1 启用、开关与调度

- 配置：`sim.configure_big_world({"seed":..., "population":500, "ecology":true, "population_systems":true, "population_systems_hz":1.0, "polities":1, "race_mix":{...}, "auto_marry":true})`。**`population_systems=true` 自动把 `ecology` 置 true（v4；Pop 依赖 Eco 的食物/取暖/清地接口）**；只有显式启用 Pop 才写入 `population_systems/polities/auto_marry/population_systems_hz/race_mix/population_cap` 等键（默认大世界/Eco-only 的 `world_config` 键集不变）。后置启用：`sim.enable_population(options={})` → `{ok, already?, reason, systems?}`；仅大世界；若生态未启用先 `enable_ecology({})`；随后初始化个体 P1 字段/家庭/岗位并登记 `population.core`；失败回滚 Pop 状态/配置并注销系统。`enable_ecology()` 后置启用 Pop 同样支持。**不支持运行中关闭**；新局/读档按配置决定；`reset()`/切回 legacy 清空 `population_state`、注销 `population.core`、恢复 Person 默认。
- 调度：`population.core`，order **100**（晚于 time 10 / ecology 15 / knowledge 40 / research 50；早于区域个体 210+），`hz=population_systems_hz`（默认 1.0，夹 ≥0.05）。个体移动/饥饿/精力仍由原 5Hz 区域 tick 驱动；Pop 1Hz tick 做需求健康、生命周期、岗位/生育/死亡与每日取暖；工作状态机由 5Hz `_update_person` 的 `popWork` 分支推进。无 Pop 时系统表/顺序完全不变。
- 状态/默认：`sim.population_enabled`、`sim.population_state`、`sim._pop_runtime`（派生缓存，不入档）；`sim.is_population_enabled()`。RNG：新增命名流 `"population"`（新生儿性别等）与 `"lifecycle"`（病伤判定等），随 `_rngs` 存档；初始化年龄/工效用 `world_seed` 的确定性 hash。入口/默认：`Sim.new()` 与未传 `population_systems:true` 的大世界不注册 Pop、不写 Pop 字段、不改版本/行为；legacy 6 系统；默认大世界 12 系统/v2；Eco-only 11 系统/v4 无 `population`；Pop 12 系统/v4。

### 3.2 数据：`data/population.json`

`version:1`（`Content.SCHEMA_VERSION` 仍 1）。顶层：`lifecycle`、`needs`、`work`、`items`、`jobs{order,defs}`、`recipes{order,defs}`；数值为原型/待平衡，改 data 调参。加载/校验失败不污染已加载内容，错误以 `population.json` 前缀进入 `Content.get_errors()`。访问器：`Content.POPULATION`、`population_data()`、`pop_job_def(id)`、`pop_job_order()`、`pop_recipe_def(id)`、`pop_recipe_order()`、`pop_item_def(id)`、`pop_item_defs()`；`Sim` 镜像 `POPULATION/POP_JOBS_ORDER/POP_JOB_DEFS/POP_RECIPE_ORDER/POP_RECIPE_DEFS/POP_ITEMS`；`Content.validate_dataset("population", data)`。
- **稳定 ID**：物品 `plank`（木板）、`tool`（工具）、`meal`（餐食，food，`relief=55`）、`berries`（浆果，food，`relief=42`；采集者入库的**聚落浆果库**，与地块直食分开）；职业 9 个（顺序固定）：`woodcutter`、`carpenter`、`toolmaker`、`fisher`、`hunter`、`herder`、`cook`、`scholar`、`forager`；配方 3 个：`saw_planks`、`make_tool`、`cook_meal`。
- `lifecycle` 要点：`adult_age_days=3.0`、`elder_ratio=0.72`、`gestation_days=0.25`、`birth_interval_days=2.0`、`min_birth_health=65`、`min_marriage_health=40`、`max_birth_hunger=75`、`food_per_person_min=1.0`、`max_children_per_household=4`、`population_cap=500`（全局；多聚落按初始人口比例分为每聚落 cap）、`orphan_guardian_min_health=40`、阶段系数 `child_food_mult=0.6`/`elder_food_mult=0.85` 等。`needs` 要点：`health_max=100`、`starvation_hp_per_day=24`、`exhaustion_hp_per_day=6`、`cold_threshold=35.8`、`cold_hp_per_day=6`、`heat_threshold=37.6`、`heating` 相关 `body_temp_normal=36.5`、`ambient_temp_ref=12`、**`ambient_body_scale=0.06`**（由 0.12 下调的平衡原型，P-R2-3）、`body_temp_min=34.8`/`max=38`、`illness_chance_per_day=0.008`/`illness_days=1.5`/`illness_hp_per_day=2`、`injury_chance_per_day=0.006`/`injury_hp=8`/`injury_days=1`、`meal_relief=55`/`eco_food_relief=36`/`berry_stock_relief=42`、`berry_storage_cap=2400`（每聚落浆果库上限）、`meal_search_radius_tiles=6`、`rest_energy_threshold=60`、`unheated_shelter_temp_penalty=1.0`。
- `work` 要点：`raw_wood_cap_per_person=0.5`、`raw_wood_cap_min=12`、`carry_wood=2`、`chop_seconds=2.4`、`work_retry_seconds=2`、`skill_max=5`、`skill_gain_per_batch=0.02`、`health_min=20`、`elder_speed_mult=0.75`、`tool_bonus_per_tool=0.005`、`tool_bonus_max=0.1`、**`forage_yield=2`**（采集者每趟入库浆果数）。
- 职业 `defs` 含 `name/action/skill/workplace/work_seconds/share/min_slots/physical/requires_ecology/attr{strength,dexterity,perception}/skill_affinity/research_per_batch/recipe?/eco_work?/description`；`action ∈ woodcut/forage/recipe/eco/research`；`share` 当前 0.34/0.10/0.05/0.07/0.04/0.05/0.03/0.04/0.28（和 1.0）；`min_slots` 前 8 个为 1、`forager` 为 0。
- 配方：`saw_planks`：wood 2 → plank 1，2.4s，crafting；`make_tool`：plank 2 + wood 1 → tool 1，3.2s，crafting；`cook_meal`：animal_food 2 → meal 1，2.4s，crafting。inputs 可引用 F1 `wood/stone/iron`、Eco `animal_food` 或 Pop stock 物品；outputs 仅 Pop 物品。原料在批次**完成时**再次校验并扣除，缺料进 `work_blocked`（可解释停工），不预留、不产生负库存。木/石/铁从工作者**本聚落**库存扣；`animal_food` 经 `sim.ecology_consume_food(sid, 2)`，返回 `consumed` 后才产出 meal；消耗在 Eco 下一 tick 由对账计入 `sinks.consumption`。

### 3.3 个体、家庭、户与继承（D1/D2）

- **Person 新增字段**（仅 Pop 启用时写 `persons[].pop`；默认/legacy 不写，旧档缺省补默认）：`sex("female"/"male")`、`age_days`、`life_stage("child"/"adult"/"elder")`、`health`、`body_temp`、`illness_days`、`injury_days`、`health_cause`、`profession`（job id）、`skills{skill: level}`、`household_id`、`spouse_id`、`parent_ids[]`、`child_ids[]`、`guardian_id`、`next_birth_at`（sim_time 秒）、`pregnant_until`（sim_time 秒；-1 无）、`work_phase(""/commute/work/cut/forage/haul/warm/blocked)`、`work_target(Vector2i)`、`work_timer`、`work_blocked`、`eat_source(""/"meal"/"berries"/"eco")`。`sheltered`/`workplace`/`efficiency` 为派生只读；Person 仍只由 `Population._add_person` 创建、死亡仍从 `persons` 移除。
- **户与家庭/婚育**：`population_state.households`，`id→{id, settlement_id, house_id, head_id, member_ids[], founded_day}`；初始每人一户（与现有房对应）；婚配合并为同户；户内共享 `home_id`；`house.owner_id` 为户主/产权人；空屋=无户占用。`spouse_id/parent_ids/child_ids`；子女随户、`race_id` 继承母亲且父母同族（**同族婚育硬约束，无跨族通婚/混血**）；3 游戏日成年；老年阈值=`lifespan_days×elder_ratio`；老死=`age_days≥lifespan_days`。可婚配：同聚落、同种族、异性、成年、未婚、**无子女**、健康≥`min_marriage_health` 的单身者（`population_marry`/自动婚配）；跨族/近亲/未成年/已有配偶拒绝；**丧偶且无子女者可再婚**，有子女（含已成年）不再婚；无恋爱/士气/文化/关系网（D4 P2）。
- **出生**：婚配女性满足健康/饥饿/食物安全/住房/本聚落人口上限/同户未成年子女上限/生育间隔后进入妊娠；到期且条件仍成立时出生；子女数、父母、户、聚落、种族、性别（`population` 流）落档。**孤儿监护（非收养/不转户）**：仅同族、同聚落、有房、健康≥阈值的成人；优先同户成年成员，其次同聚落同族成人；无合适监护人时保留原户并记 `guardian_id=-1` 的聚落监护状态。
- **继承/丧偶/孤儿**：死亡先结算携带物（`held_*` 退回本聚落库存，E-R2-6）→ 房屋产权/户主优先存活配偶，其次最年长成年成员，再次最年长未成年子女（后者触发监护）；无继承人则房屋回空屋池；非户主/非产权人死亡不改产权 → 配偶 `spouse_id=-1` + 丧偶事件 → 未成年子女失去双亲**不转户/不搬离继承住房**，指定同族合格监护人（同户成年优先，否则同聚落同族成人，无则 `-1` 聚落监护）→ 记死亡原因/生命史/墓碑（`deceased`）后从 `persons` 移除 → 监护人死亡时立即改派同族合格监护人并写事件/生命史/cause，不留悬空或跨族 `guardian_id`；被监护者成年清空 `guardian_id`。工具/木板/餐食/浆果为聚落库存，不随个人继承；技能不继承。
- **归属一致性**：`sim.assign_person_to_settlement(p, sid)` 在 Pop 启用时为**整户搬迁**语义（目标聚落找空屋；无空房则整户原子失败、不释放旧房/不改归属；成功则释放原房→更新全部成员 `home_id/settlement_id/faction_id`），不允许“人在 A、家在 B”；`sim.assign_house_to_settlement(h, sid)` 有住户时迁移该户并保留房屋；`sim.assign_structure_to_settlement/assign_site...` 仍 F1 语义；`set_person_race` 在 Pop 启用时仅允许无配偶/无子女/户内无跨族成员的单身者，婚配后改族拒绝。直接调用 `FactionModule.*` 绕过不保证（契约要求走 Sim 门面）。`population_migrate_household(hid, sid)` 为显式辅助；`population_migrate_person(p, sid)` 存在但整户语义优先；Pop 启用时关闭 v1 `_try_natural_migration`（V1 迁入仍在 Pop 关闭路径）。
- **需求/健康/死亡**：保留 v1 `hunger`（高=饿）与 `energy`；Pop 只在 5Hz 速率乘种族 `food_need/energy_need` 与阶段系数；`population.core` 1Hz 更新体温趋近（有房/屋内/自家门廊=庇护；失温/中暑/饥饿/力竭/病/伤扣健康；恢复条件；不随机秒杀）；死亡：老死、健康≤0 的 `starvation/exhaustion/cold/heat/illness/injury/drowning`；死因/生命史入 `population_state`（有界）。轻病/工伤为低概率渐进事件，只扣健康/降工效，不直接致死（D5 完整版 P2）。**取暖**：每聚落每游戏日至多一次成功 `ecology_consume_heating(sid)`，`heating[sid]={last_day,shortfall,demand,consumed}` 入档防读档重扣；缺薪柴时室内保温目标降 `unheated_shelter_temp_penalty`。**睡眠/晚归**：Pop 启用时黎明不再无条件重置 `goHome`；夜间长途回家者天亮到达且 `energy<rest_energy_threshold` 时到家后仍进屋补觉；白天在屋内且精力低也补觉到阈值；legacy 保持原行为。**搬迁/成家安置**：迁入方/整户搬迁/入住空屋时把成员放到新家门口并清旧状态（路径/食物目标/工作目标/室内）。**无独立口渴/饮水状态**（P-R2-5 接受；D1 未列）。

### 3.4 职业、配方、浆果库与采集（D3）

- **岗位分配**：在岗成人（含老年，不含儿童）在生态可用岗位间按 `min_slots` + `share` 分配（先满足 min，再按 share 分余量）。`population_employment` 以 `desired`（按聚落总人口×share，至少 min_slots）与 `staffed` 的差 `open` 表示“缺工/空岗”；`target` 为按成人数分配到的编制；有儿童/成人不足时会出现真实空岗，不把儿童算作劳动力。
- **工作点**：P1 最小实现**不新增 3×3 建筑**；工艺/炊事/学者/渔猎牧以**户门廊**为生产点（工作点=自家门廊，通勤简化为至住址）；伐木工以最近可砍树为工作点并搬运回聚落；渔猎牧的区位资源由 Eco 在实际区域扣减，Pop 不重复建池。`raw_wood_cap = max(raw_wood_cap_min, ceil(人口×raw_wood_cap_per_person))`（500 人→250）是 Pop 原料仓容软上限，通过暂存 `Settlement.wood` 参与 Eco 池；**不修改 F1 `settlement_wood_capacity`**（P-R2-2）。工具库存提供最多 +10% 工效（`tool_bonus`），不消耗工具。
- **采集者/浆果库**：`action=forage`，在势力领土（默认势力用本聚落成员所在区域）内 BFS 找最近有浆果地块→通勤→`forage` 计时（`work_seconds`）→该地块 `berries−forage_yield`、`total_berries−同量`、本聚落 `stock.berries+同量`、`berries_foraged` 计数、技能成长；浆果库达 `berry_storage_cap=2400` 或范围内无浆果→`blocked`（“浆果库已满”/“本势力区域没有可采集的浆果”），重试。`forage_yield=2` 为 P1 平衡原型（P-R2-3）；采集后直接入库（不单独搬运）为原型简化。`berries` 物品与地块直食浆果分开记账；`stock[sid]` 为 Pop 自有物品池；木/石/铁仍在 F1，动物食物仍在 Eco 账户，不重复记账。
- **进食顺序/食物安全**：饥饿≥`HUNGER_SEEK` 且人在住址 `meal_search_radius_tiles`（6 格）内时，来源顺序 **meal（Pop stock，−55）→ berries（聚落浆果库，−42）→ Eco 动物食物（`ecology_consume_food(sid,1.0)`，−36×consumed）**；有 meal/浆果库但不在家附近（远处伐木/采集/通勤）时不长途空跑回家，先按 v1 就近吃地块浆果；库存不足/不在附近时回退 v1 浆果直食（不改 Eco 浆果池、不重复记账）。`population_try_start_meal` 由 `_decide`/睡眠饿醒钩子调用。`food_supply = Eco 食物账户 + 聚落成员所在区域的浆果总量 + 本聚落 meal + 本聚落浆果库 berries`（近似、不双计；`components` 提供 `berries_on_tiles/berries_stocked/animal_food/meals`）；`per_capita≥food_per_person_min` 才允许妊娠/出生条件。
- **工作状态机/C4 对接**：`_decide` 在 hunger/夜间/工地逻辑后、v1 储备采集前调用 Pop：`population_try_start_work(p)`（儿童不工作；体温过低先回家取暖 `warm`）；`popWork` 的 5Hz 推进由 Pop 完成；夜间/饥饿中断/死亡清理与 v1 一致。缺料/缺工/无树/满仓/生态未启用/无可用鱼羊等进入 `blocked`，保留原因并定期重试；`population_employment` 展示目标/在岗/空缺/停工。仅白天（v1 昼夜）工作；通勤使用既有 BFS/移动；工效受种族属性/技能/地形亲和/栖息地/污染/健康/阶段/工具影响（§3.5）。C4：`ecology_work_options(sid)` 快照按 `work_type`/可行区域选；完成一个工作批次调 `ecology_work(sid, work_type, region, effort=1.0)`；`raise` 增畜不增食；`fish/hunt` 入 Eco 账户；失败无副作用→blocked 重试；无预留，Pop 绑定工人；不直接改鱼/羊数组或食物账户。

### 3.5 E2 种族效果（数据驱动，仅 Pop 启用路径）

只读 `race_def` 的 `physiology/skills/tech_affinity/ecology/society`；不修改 `data/races.json`，不写死种族 id；同条件对比见 `tests/test_population.gd`/`population_race_summary()`。

| 数据字段 | P1 生效位置 | 可观察 |
| --- | --- | --- |
| `physiology.food_need` | 清醒/睡眠饥饿速率倍率 ×阶段系数（child 0.6/elder 0.85） | 同时间 hunger 增量 |
| `physiology.energy_need` | 清醒精力消耗倍率（睡眠恢复不变） | energy 下降速度 |
| `physiology.lifespan_days` | 老年阈值、老死年龄 | 生命阶段/寿命事件 |
| `physiology.reproduction_rate` | 生育间隔 ÷reproduction_rate、自动妊娠机会 | 出生数/间隔 |
| `physiology.strength/dexterity/perception` | 岗位 `attr` 权重→工效；dexterity→技能成长；perception→渔猎/采集工效 | 批量耗时/技能等级 |
| `physiology.terrain_affinity` | 移动预算倍率（`advance_path`）；工作地地形亲和 | 移动/工效 |
| `skills.<job.skill>` | 岗位相关种族技能倍率（权重 `skill_affinity`）；个人 `skills` 等级成长 | 工效/技能增长 |
| `tech_affinity` + `skills.research` | 学者岗位每次研究产出 | `population_race_summary.research_rate`/势力知识 |
| `ecology.habitat` / `forest_dependency` | 当前区域 `theme` 是否栖息地、森林依赖→工效 ± | 工效/岗位产出 |
| `ecology.pollution_sensitivity` | 当前区域 Eco `degradation`→工效惩罚（Eco 启用） | 退化区工效 |
| `society.aggression/trade_bias/...` | P1 **只读指标**（`population_race_summary`/profile）；不做暴力/外交/贸易（P2） | 倾向数值；`conflict_tendency` 仅展示 |

- 移动：`advance_path` 预算乘 `terrain_affinity[当前地形]`（缺失键 1.0），仅 Pop 启用时生效。
- 研究：学者工作批次把 `research_per_batch × tech_affinity[current_research 或 gathering] × (0.7+0.3×research 技能倍率) × 技能/属性因子` 加到其所属势力 `Faction.knowledge`（不改变 P0 `Technology.knowledge_rate` 默认/科技逻辑；多势力只增自己势力知识；科技树/政策非 P1）。

### 3.6 与 Eco/F1 的对接（汇总）

| 事项 | Pop 行为 | Eco/F1 侧 | 契约依据 |
| --- | --- | --- | --- |
| 食物 | meal→berries 库→Eco 动物食物→v1 地块直食回退 | `ecology_consume_food`；只读不建账户 | docs/20 §6；docs/17 §6.3 |
| C4 工作 | `ecology_work_options` 快照 + 完成时 `ecology_work(sid, type, region, 1.0)`；失败 blocked | 无预留、先到先得、失败无副作用 | docs/17 §6.3/§6.4 |
| 取暖 | 每聚落每游戏日至多一次 `ecology_consume_heating`；`heating[sid]` 入档 | `pending_heating`→`sinks.heating` | docs/17 §6.3；docs/20 §4 |
| 清地 | 蓝图落位 + `_complete_site` 两处调 `ecology_note_building_clearing` | 记 `disturbance`，不双计 | E-R2-2 关闭（docs/22 §4 #9） |
| 死亡携带 | `_kill_person` 退回 held 到本聚落 | 不记损耗 | E-R2-6 关闭（docs/22 §4 #9） |
| F1 库存 | 木/石/铁按 `p.settlement_id` 路由；建造/采矿/仓库容量按 p/site 归属；默认聚落与 `sim.wood` 等价 | F1 字段/容量函数未改；`Settlement` 无 food | docs/20 §6；docs/22 §4 |
| 区域归属 | 多势力调 F1 `set_faction_region` 声明领土；聚落 `region_id=-1` | 区域/聚落交叉校验复用 F1；`rebuild_affiliation_indexes` | docs/20 §2/§6；P-R2-4 |
| 归因 | 加工消耗 F1/Eco 原料 → 下一 Eco tick 记 `sinks.consumption`；成品进 Pop stock | 不写 Eco ledger、不重复计 | docs/20 §6；docs/17 §4.3 |

### 3.7 多势力、跨区聚落与人口上限

- `polities` 1–3（默认 1；`configure_big_world`/`enable_population` 校验）。>1 时按 `region_idx % polities` 把 6 区/人/房/工地/建筑归属给对应势力+聚落（`g>0` 新建势力与聚落，初始木 8/石 2），并声明势力领土：`Faction.region_ids`，500/3 → `[0,3]/[1,4]/[2,5]`；不做势力 AI/外交/贸易/战争/内部政治（F2–F5/G1–G3）；多势力仅容器/区域/个体/库存独立（docs/22 §4 #7）。
- **聚落跨区**：`Settlement.region_id=-1`，不锚定单区；系统遍历全部聚落/个体，岗位、库存、住房、食物、取暖按 `settlement_id` 路由。初始 500 人按 6 区均匀出生（每区约 83 人，初始每区单一性别）；自动婚配按区域现有人口均衡选择婚房所在区，使新婚户分散到势力全部区域；Eco 工作选项覆盖成员所在区域（含副区）；采集者限定在本势力领土内采集。
- **人口上限按聚落分区**：全局上限 `population_cap`（默认 500）按初始聚落人口比例分配（`population_state.caps`；总和=全局上限；500/3 → 167/167/166）；生育只占本聚落名额；迁移不强制受目标 cap 限制，但超额聚落暂不能生育。旧“全球单一名额”会让过期妊娠先占名额、挤出短寿/低繁殖种族，故采用分区（P-R2-4/P2 重设计须走契约变更）。

### 3.8 v4 的可选 `population` 块（细则见 docs/20 §8）

- `Save.VERSION` 仍 3；Pop 启用**必须**生态启用，因此仍写 **v4**（不新增 v5、不改 v1–v3 选择）。`world_config["population_systems"]=true` 标记启用；v4 新增**可选**顶层 `population`；旧 v4 无此块仍可读且不启用 Pop。
- `population` 块字段：`enabled`、`tick_count`、`next_household_id`、`caps{sid:int}`、`households{}`、`stock{sid:{item:int}}`、`heating{sid:{last_day,shortfall,demand,consumed}}`、`counters{births,deaths,marriages,...}`、`stats{}`、`causes[]`（≤120）、`histories{pid:[...]}`（每人≤20）、`deceased{pid:{...}}`。Person 的 §3.3 字段在 `persons[].pop`。派生数据（Eco work options、临时站点缓存、派生索引）不入档，读档重建。`stats`/事件 `data`/`deceased` 数字导出统一为 float（消费方按数字处理，不依赖 int）。
- 读档判定（`save.gd`）：`pop_save = doc.has("population") or world_config.population_systems==true`；`pop_save` 且缺 `population` → 拒绝（“world_config.population_systems=true 但存档缺少 population 字段。”）；非 v4 携带 `population` → 拒绝（“population 字段仅支持 v4 大世界生态存档（当前 version=N）。”）；**块存在但 `world_config` 未标记**时仍按 Pop 启用处理（块优先，读回后 `population_systems=true`）；旧 v4 Eco-only 无块 → Pop 关闭、11 系统；带 `population` 的 v4 必有 `ecology`（v4 规则）。
- 校验与原子性：`parse_state` 在提交前校验 `population` 块与 `persons[].pop` 类型/引用/范围（户 id 唯一、成员存在且互斥、house/head 存在、stock 非负、计数非负、未知 job/item 拒绝、配偶互指、parent/child 对称、年龄/健康范围等）；`validate_links` 校验户成员/配偶/监护引用；任何失败不改当前 sim。提交顺序：Eco/RNG 校验 → 模式/系统 → 实体/F1/资源 → 重建归属/区域/空间 → `Ecology.apply_state` → `PopulationSystems.apply_state`（失败前已拒绝）。
- **旧档 RNG 流清理**：v1–v4（Eco-only）档不含 `population`/`lifecycle` 流；读入已创建 Pop 流的运行时，若存档 `rng.streams` 不含这两流，则在 Pop 关闭路径 `sim._rngs.remove_stream("population"/"lifecycle")`，保持读档签名与源档一致（`rng_streams.gd` 的 `remove_stream` 即 Pop 唯一新增）。v4 Eco-only 读入 Pop 运行时 → Pop 关闭/11 系统/签名一致（`test_population.gd` 覆盖）。
- 缺 `population`/缺 pop 字段的 v4 旧档保持 Pop 关闭；v4 Pop round-trip 签名逐字节一致、续跑一致、账本 ok（docs/22 §2.4）。卫生：`population_state` 由 `PopulationSystems.export_state()` 深拷贝；`causes/histories` 有界；`population_person` 返回副本；UI 状态不入档。

### 3.9 只读门面（`scripts/sim.gd` 精确门面；Observer/H3/P2 用；不改状态、不耗 RNG）

| Sim 门面 | 返回摘要 / 未启用安全返回 |
| --- | --- |
| `is_population_enabled()` | bool |
| `population_person(p_or_id)` | 个体档案：id/name/alive/race/settlement/faction/sex/age_days/life_stage/health/hunger/energy/body_temp/sheltered/profession/work{...}/skills/spouse/parents/children/household/home/death_cause；死亡者从 `deceased` 返回；未启用/未知→`{}` |
| `population_person_history(person_id, limit=20)` | 有界生命事件 `[{kind,text,day,sim_time,data?}]`（limit 夹 1..100）；未启用→`[]` |
| `population_households(settlement_id=-1)` / `population_household(household_id)` | 户列表/单户（成员、房、聚落、户主） |
| `population_employment(settlement_id=-1)` | 分岗位目标/在岗/空缺/停工名单/原因/技能/工效、按聚落 |
| `population_stock(settlement_id=-1)` | 本聚落 Pop stock（meal/plank/tool + 库存上限/原料仓容） |
| `population_overview()` | 总人口/存活/出生/死亡/婚姻/户/无房/各聚落与种族计数/每聚落容量与人口/平均健康/饥饿/体温/食物安全/岗位/库存/死亡原因 |
| `population_race_summary(settlement_id=-1)` | 每族人数/平均健康/饥饿/体温/寿命/研究速率/工效指标/栖息地适配/aggression 倾向等（仅展示，不做冲突） |
| `population_causes(limit=20)` | 最近结构化事件（新→旧，最多 120；`{kind,text,day,sim_time,person_id?,settlement_id?,race_id?,data?}`）；未启用→`[]` |
| `population_food_security(settlement_id=-1)` | `{supply, per_capita, threshold, ok, components}`；未启用→`{}` |
| `population_work_status(p)` | 当前岗位/阶段/目标/计时/停工原因/工效/工作地点（派生） |
| `population_job_definitions()` / `population_recipe_definitions()` / `population_item_definitions()` | 数据定义只读副本（docs/23 §5.1 的 `population_job/recipe/item_definitions()` 是这三者的合写，**非**单个函数名） |

**动作/测试门面（非只读；Observer 不应调用）**：`enable_population(options={})`、`population_assign_job(p, job_id)`、`population_marry(a, b)`、`population_migrate_household(household_id, settlement_id)`、`population_migrate_person(p, settlement_id)`。**不新增** `Sim.marry/give_birth/spawn_child`（`test_data` 红线）。**内部钩子**（`Population` 模块用，legacy/P0 不调用，Observer 不调用）：`population_house_allows`、`population_try_start_meal`、`population_update_meal`、`population_try_start_work`、`population_update_work`、`population_on_person_added`、`population_on_death_hook`、`population_on_house_built`、`population_on_house_claimed`、`population_on_site_completed`、`population_hunger_rate_mult`、`population_energy_rate_mult`、`population_terrain_speed_mult`。

## 4. P0-Data 中与 P1 相关的项（[docs/03 §14](03-p0-core-interface-contract.md)；F1/E1）

| 项 | 内容（docs/03 §14） | P1 使用/扩展 |
| --- | --- | --- |
| **F1** 势力/聚落 | `Faction`/`Settlement` 容器；`sim.factions/settlements`、`next_faction_id/next_settlement_id`；默认 id 1；`sim.wood/stone/iron` 转发默认聚落；`Settlement` 只有 `wood/stone/iron` | Pop 多势力/聚落（§3.7）、F1 库存路由（§3.6）；Eco 初始库存 external 入账；**未加 `Settlement.food`** |
| **E1** 三族 | `data/races.json`（human/fairy/orc）；`Content.RACE_ORDER/RACE_DEFS/RACE_DEFAULT`、`race_def/race_ids/race_name/race_color/has_race/default_race_id`；`Sim.race_def()` 等 | E2 读 `physiology/skills/tech_affinity/ecology/society`；P0 不接行为；无跨族婚育 |
| I-D01 | 容器与门面 API：`create_faction/create_settlement/assign_*`；`faction/settlement/faction_count/settlement_count/faction_members/settlement_members/faction_population/settlement_population/faction_race_counts/settlement_race_counts/faction_stats/settlement_stats/faction_structure_count/settlement_wood_capacity/faction_has_tech/has_extended_faction_state/rebuild_affiliation_indexes` | Pop 用容器/区域/库存；Observer 用 `region_owner/factions/faction_stats/settlement_stats` |
| I-D02 | 实体归属字段：`Person.race_id/settlement_id/faction_id`（默认 human/1）；`House/Structure/Site.settlement_id/faction_id` | v3/v4 的归属字段；Pop 整户搬迁/死亡/继承同步；Eco 读默认聚落 |
| I-D03 | 版本：`Save.VERSION=3`、`BIG_VERSION=2`、`LEGACY_VERSION=1`；存在 F1 扩展状态写 v3；读档接受 1/2/3、拒绝高于 3（P0-Data 时）；v3 新增 `factions/settlements`、`ids.next_*`、实体归属；区域交叉校验；I3 迁移 P0 时未实现 | **P1 扩展**：Eco/Pop active 写 v4、接受 1–4；`Save.VERSION` 仍 3；I3 显式迁移见 §7；见 §6.3（docs/03 §14.3 的接受面由 docs/17/20 扩展，旧语义不变） |
| I-D04 | 种族数据与访问器；`Person.race_id`、`set_person_race`、势力/聚落 `race_counts`；P0 数值不接行为 | E2 行为在 Pop 启用路径生效；`set_person_race` Pop 下受限（§3.3） |
| I-D05 | 默认统计过滤：`Economy.structure_count/storehouse_count/tower_count/wood_capacity/wood_reserve_target/total_wood/_active_sites_of_kind`、`Technology.knowledge_rate/has_tech`、`Population.homeless_count/avg_hunger` 增加可选 id 参数；全局字段严格指向默认聚落/势力 | Pop 按 `settlement_id` 路由；Observer 只读现有统计 |
| I-D06 | 区域归属：`set_faction_region/set_settlement_region/region_owner/Faction.region_ids/Settlement.region_id`（-1=legacy/跨区）；不变量：同一区域至多一势力、`Settlement.region_id!=-1` 时区域归属=聚落 `faction_id`、区域上不得有他势力聚落；创建失败无副作用 | Pop 多势力领土 `[0,3]/[1,4]/[2,5]`、聚落 `region_id=-1`；Observer 势力模式按 `region_owner`；**UI 不要按单一 `region_id` 归属聚落**（P-R2-4） |
| I-D07 | 预留容器：默认名称“初始势力/初始聚落”；`Faction.culture`（默认 human）、`relations`、`tags`、`Settlement.tags`；不做外交/文化行为 | Observer 势力模式用 `Faction.culture`→`race_color`（非种族文化回退调色板）；P1 不填行为 |

## 5. Observer 层（H1/H2；[docs/15](15-p1-observer-report.md)/[docs/16](16-p1-observer-review.md)，R1 通过）

### 5.1 现状与范围

- R1 交付：`scripts/main.gd`、`scripts/ui/observer_ui.gd`（新）、`tests/test_ui_big.gd`（新 51 项）、`tests/bench_ui.gd`（新）；H1（入口/镜头/缩放/小地图/区域切换）+ H2 基础模式（地形/资源/群系/人口/势力）+ 图例/缓存；**H3、A7、J1 未开始**。
- **sim/save 零改动**：`scripts/sim/**`、`data/**` 无 diff；未新增 sim/save 字段；无新公共门面请求。默认仍是 legacy 48×30/3 人/6 系统；`Sim.new()` 不变；顶栏“大世界”按钮/F2/`-- --big` 进入大世界。
- **当前入口只生成 P0 大世界**：`_toggle_world_mode()` 调 `sim.configure_big_world({seed, population:500, population_hz:5.0, ecology_hz:1.0})`——**未传 `ecology`/`population_systems`**，即 12 系统/v2、无 Eco/Pop（不是 P1 可玩生态/个体切片）；切回 legacy 用 `configure_world_mode("legacy")`。切换会重建世界、清空选择/工具/播放状态并重置镜头，当前无二次确认（R1-N3 作为已知行为接受）。
- 只读保证：UI 观察状态（`cam_pos/zoom/mode/selected_region` 等）只在 `main._observer`，`to_save_dict()` 不含 `cam_pos/map_mode/observer`；切换模式前后 sim 存档签名不变（`test_ui_big` 断言）；分析模式下房屋/建筑/居民淡化（alpha 0.42）；UI 不调用 sim 写接口、不写 save。R1 发现（非阻塞）：R1-N1 新脚本无 `.uid`（合并/编辑后应随脚本补）；R1-N2 报告预览措辞；R1-N3 世界切换无确认；R1-N4 自动化未覆盖 `-- --big`/F2/`+`/`-`/方向键/WASD/中键拖动；R1-N5 `get_overlay()` 中 `mode=="terrain"` 的 `dynamic=true` 为死代码，且 `register_mode` 允许与内置模式同名（内置 `match` 分支优先）；R1-N6 H3/A7/J1 未开始。

### 5.2 R1 读取的只读接口（均已有）

- 世界：`sim.world_mode/is_big_world()/cols/rows/regions/region_count/region_at_tile/region_at_point/person_region/biome_at/biome_map/terrain_rev/world/persons/houses/structures/sites/factions/house_map/structure_map/site_map`；`sim.region_owner(fid)`（`set_faction_region` 仅测试设置）；（`sim.compute_stats()` 存在但未在 H1/H2 使用）。入口/切换：`sim.configure_big_world`、`sim.configure_world_mode("legacy"/"big")` 属入口行为，不是每帧读取；UI 不写其他模拟状态。
- H3/H2 深化需要的只读数据（见 §10.1）：Eco/Pop 门面（§2.7/§3.9）+ `ecology_map_data` + `register_mode`；A7 的系统列表/RNG 状态目前**没有**专门冻结门面（`system_count()/has_system()` 可用于断言；`rng_stream(name)` 可取流，`sim.get_seed()`；其余新增走变更请求，不自造）。

### 5.3 `ObserverUI.register_mode(id, label, tile_color, legend = [])`

- 文件/语义：`scripts/ui/observer_ui.gd`；`tile_color: Callable(sim, x, y) -> Color`，逐格调用构建 1px=1 tile 的 `ImageTexture`（O(`cols×rows`)）；`legend: Array`（`[{label, color}, ...]`）。`id==""` 或 `id=="terrain"` 直接忽略；同 id 已存在则更新 `label/tile_color/legend`；否则追加到 `extra_modes`；`mode_defs()` 返回内置 + 扩展；`set_mode(sim,id)`/`cycle_mode(sim,dir)` 可切换；内置 `MODE_DEFS` 为 `terrain/resources/biome/population/faction`；**扩展模式若与内置同名，内置分支优先**（R1-N5），故新模式的 id 应避免与内置重复；`get_overlay(sim)` 对 extra mode 做 **500ms 节流**（`DYNAMIC_REBUILD_MS`：距上次构建 <500ms 返回缓存；`extra_modes` 的 `dynamic=true`），缓存签名 `mode|cols|rows|terrain_rev`；`legend_entries(sim)` 返回当前模式下 build 时缓存的图例；`get_minimap` 每 800ms 刷新。`register_mode` 只被 `main.gd` 的 UI 状态持有，不写 sim/save。
- H2 深化建议：注册生态（阶段/水分/肥力/承载/污染等）与种族/职业/家庭模式；颜色函数里按坐标读缓存好的整图数组（`ecology_map_data`/`population_*`），不要在每帧/每格调用高成本 API 或整图拉取；图例随数据更新（动态重建 500ms 内）。

### 5.4 地图模式与 `ecology_map_data` 约束（stage/fish/sheep 等）

- `ecology_map_data(kind)`：`kind ∈ moisture/soil/fertility/degradation/vegetation/carrying/stage/fish/sheep`；行主序（`y*cols+x`），长度 `cols*rows`；未启用/非法 kind→`[]`。
- **`stage`**：int 0..6；必须用 `Sim.ECOLOGY_STAGE_ORDER`/`Content.ECOLOGY_STAGE_ORDER` 映射为 id（`bare/grassland/shrubland/forest/wetland/water/alpine`）；不要写死颜色顺序以外的新阶段；`wetland/water/alpine` 不在演替链。
- **`fish`/`sheep`**：**区域级**数值按格复制（同区同值；`sheep`=野生+家畜），不是逐格密度；适合区域着色/数值叠加，不要当每格资源量；对应 H3 数值用 `ecology_species_summary()`。
- `moisture/soil/fertility/degradation/vegetation` 0..1；`carrying` float；区域级 `pressure`/`carrying_capacity` 用 `ecology_region_state`/`ecology_pressure`/`ecology_carrying_capacity`。缓存/性能：整图数据低频拉取（生态 tick/低频，如 0.5–1s 或事件驱动），不要每帧全图数组；`register_mode` 的 overlay 有 500ms 节流，颜色函数应廉价；降级优先降地图细节，不降个体。

### 5.5 只读保证与禁止（Observer）

- UI **不写 sim/save**：不调用 `enable_*`/`ecology_work`/`consume_*`/`disturb`/`restore`/`population_*` 动作/`configure_*`（入口切换除外）/`set_faction_region`（测试设置除外）；不改 `sim.world/persons/...`；不把镜头/模式/选中/面板/图例状态写入 `to_save_dict` 或 `save.gd`。
- 只走公开只读门面/字段；不直接依赖 `sim.ecology_state`/`sim.population_state` 内部结构（含 `stats`、`expected`、`_pop_runtime`）；不读未冻结的派生缓存。
- 区域归属：多势力下聚落 `region_id=-1`，按 `Faction.region_ids`/`region_owner` 与 `population_*` 返回的成员/聚落信息归属，不假设“一个聚落=一个区域”。
- 只读调用必须无副作用：例如 `ecology_food_stock/available` 不建 food 账户；`population_person` 返回副本；所有读后 `to_save_dict()` 签名应不变（H3/入口测试应覆盖）。

## 6. 共享 hook、配置与版本策略

### 6.1 共享文件改动清单（按 owner/来源）

| 文件 | Eco（docs/17） | Pop（docs/20） | Observer（docs/15/16） | 冻结/备注 |
| --- | --- | --- | --- | --- |
| `scripts/sim/time.gd` | **唯一改**：`DAYS_PER_YEAR=100`、`DAYS_PER_SEASON=25`、`SEASON_ORDER/NAMES`；纯函数 `year_of/day_of_year/season_index/season_id/season_name/day_of_season/season_progress` | 无 | 无 | 不改 `advance()/tod`；legacy 72s 日不变；日历唯一来源 |
| `scripts/sim/content_registry.gd` | `ECOLOGY/ECOLOGY_STAGE_ORDER` 静态变量；`reload_all` 读/校验 `ecology.json`；`_normalize_ecology`+fish/sheep 规范化；`validate_dataset("ecology",...)`；访问器 `ecology_data/ecology_season/ecology_climate/ecology_stage_order/ecology_species` | `POPULATION/POP_JOBS_ORDER/POP_JOB_DEFS/POP_RECIPE_ORDER/POP_RECIPE_DEFS/POP_ITEMS`；`reload_all` 读/校验 `population.json`；`_normalize_population`；`validate_dataset("population",...)`；访问器 `population_data/pop_job_def/pop_job_order/pop_recipe_def/pop_recipe_order/pop_item_def/pop_item_defs` | 无 | `SCHEMA_VERSION` 仍 1；不改其他数据集；加载失败不污染已加载内容 |
| `scripts/sim/sim.gd` | 字段 `ecology_enabled/ecology_state`；镜像 `ECOLOGY/ECOLOGY_STAGE_ORDER`；导出 `DAYS_PER_YEAR/DAYS_PER_SEASON`；`configure_big_world`（`ecology/ecology_hz`）；`reset`/`_prepare_mode_for_load`（`Ecology.clear/attach`）；`_install_big_systems/_install_ecology_systems/_set_core_regrowth`；`_eco_step`；外部入口包装 `place_food_at_tile/paint_terrain_tiles/paint_ore_tiles/create_settlement`（`external_begin/end`、`ensure_settlement_account`）；`place_blueprint_at_tile` 清地钩子；`regrow_*` 守卫；`enable_ecology` + §2.7 全部门面 | 字段 `population_enabled/population_state/_pop_runtime`；镜像 `POPULATION/POP_JOBS_ORDER/POP_JOB_DEFS/POP_RECIPE_ORDER/POP_RECIPE_DEFS/POP_ITEMS`；`configure_big_world`（`population_systems` 等键）；`reset`/`_prepare_mode_for_load`（`PopSystems.clear/attach`）；`_install_big_systems/_install_population_systems/_pop_step`；`assign_person_to_settlement/assign_house_to_settlement/set_person_race` 的 Pop 路由；`enable_population` + §3.9 全部门面/内部钩子 | **零改动**（R1 diff 为空） | 共享 hook；Eco/Pop 仅最小新增；不改 F1/E1 冻结语义 |
| `scripts/sim/save.gd` | 预加载 `Ecology`；`ECOLOGY_VERSION=4`；`build_document`（eco active→v4 + `ecology`）；`apply_document`（v4 校验/恢复、旧档清生态、`_normalize_world_config` 的 `ecology`）；v4 文案 | 预加载 `PopSystems`；`build_document`（pop active→v4 + `population` + `persons[].pop`）；`apply_document`（`pop_save` 判定/校验/应用/清理；`population` 缺块或非 v4 拒绝；RNG 流清理）；`_normalize_world_config` 的 `population_systems/population_systems_hz/polities/auto_marry/population_cap` | **零改动** | 见 §6.3；`Save.VERSION` 仍 3 |
| `scripts/sim/rng_streams.gd` | 无 | **仅** `remove_stream(stream_name)`（非 main 流；读旧档清理 Pop 专用流） | 无 | 其他函数 `stream/has_stream/stream_names/to_dict/from_dict/set_seed...` 为 P0 既有 |
| `scripts/sim/ecology.gd`（新，Eco） | 全部 B2/C1–C4、`attach/enable/clear/export_state/parse_state/apply_state`、只读与动作接口、`ensure_settlement_account`、`note_building_clearing` | 消费其冻结接口（food/work/heating/clearing） | 只读门面 | Eco 写范围；Pop 不改其内部 |
| `scripts/sim/population_systems.gd`（新，Pop）及 `population.gd`/`entities.gd`/`pathfinding.gd` 接线 | 无 | `population_systems.gd`：D1–D3/E2、`attach/enable/clear/tick/export_state/parse_state/apply_state`、`export_person/parse_person_into/validate_links`、只读门面、`_complete_site` 清地/死亡携带退回；`population.gd`：`_decide` 钩子、`_complete_site` 调 `ecology_note_building_clearing`；`entities.gd`：Person 字段；`pathfinding.gd`：`advance_path` 地形亲和 | 只读门面 | Pop 写范围；不写 Eco 内部；不改 v1 断言/行为；Pop 关闭时原行为 |
| `scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` | 不修改 | 不修改 | **唯一改**（H1/H2；`sim/save` 零改动） | `main.gd` 入口当前未启用 Eco+Pop（§5.1）；合并不重写 UI |
| `data/ecology.json`（新）/`data/population.json`（新） | Eco 数据 | Pop 数据 | 不修改 | 各自 `version:1`；不改 `races.json`/`biomes.json` 语义 |

### 6.2 `sim.configure_big_world(options)` 配置与默认值

| 键 | 默认 | 写入条件/作用 |
| --- | --- | --- |
| `seed`（别名 `world_seed`） | 缺省/0 → **20261229** | 总是写入 `world_config["seed"]` |
| `population` | **0**（500 人夹具须显式传 500） | 总是写入；大世界初始夹具人口 |
| `housing` | `"grid"` | 总是写入 |
| `population_hz` | `5.0` | 总是写入；区域个体 tick（0=连续/30Hz） |
| `ecology_hz` | `1.0` | 总是写入；未启用生态时是旧浆果/木材再生频率；启用生态时为 `ecology.core` 频率（运行时夹 ≥0.05） |
| `ecology` | **false** | 总是写入；仅大世界；true 才挂载生态并写 v4 |
| `population_systems` | 缺省（false） | **仅 true 时**写入并强制 `ecology=true`；自动写入 `population_systems_hz`（默认 1.0）、`polities`（默认 1，夹 1..3）、`auto_marry`（默认 true）；`race_mix`（字典时）、`population_cap`（存在时）按需写入 |
| Pop 专属键：`population_systems_hz` / `polities` / `auto_marry` / `race_mix` / `population_cap` | 1.0（夹 ≥0.05）/ 1（1..3）/ true / 未设 / data 的 `lifecycle.population_cap`（500） | 仅 `population_systems=true` 时写入：Pop 1Hz tick 频率、多势力/聚落数量、自动婚配、已知种族→正数权重（`enable_population` 校验）、全局人口上限（多聚落按分区） |
| `track_person_ticks` | false | 调试统计；总是写入 |

- 后置启用：`enable_ecology({"ecology_hz":...})` 或 `{"tick_hz":...}`；`enable_population({"polities":...,"race_mix":...,"population_systems_hz":...,"auto_marry":...,"population_cap":...})`（Pop 依赖 Eco，未启用则先 `enable_ecology({})`）。
- **默认 legacy**：`Sim.new()` 不调用 `configure_big_world`；只有显式入口/测试才进大世界；`configure_world_mode("legacy")` 清空 `world_config` 并恢复 6 系统。默认大世界（H1 入口当前路径）= 12 系统/v2，无 Eco/Pop。

**系统/顺序/频率**：`core.time`(10)、`ecology.core`(15，Eco 启用；取代 berries/wood)、`core.berries`(20)、`core.wood`(30)、`core.knowledge`(40)、`core.research`(50)、`core.population`(60，仅 legacy；大世界注销)、`population.core`(100，Pop 启用)、`region.r0…r5.population`(210–215，大世界 5Hz)、`region.dispatch`(300)。系统数：legacy 6；默认大世界 12（5 core + 6 region + dispatch）；Eco-only 11；Pop 12。

### 6.3 版本策略（E-R2-5 定稿口径）

- **常量**：`Save.VERSION=3`（非生态/非 Pop 写档的 P0-Data 版本常量，**不改**）；`Save.ECOLOGY_VERSION=4`（v4 大世界+生态格式标识）；`Save.BIG_VERSION=2`、`Save.LEGACY_VERSION=1`。**面向用户/错误文案称 v4**；`Save.VERSION` 保持 3。
- **写档矩阵**（`Save.build_document`）：

| 状态 | 版本 | 额外顶层字段 |
| --- | --- | --- |
| legacy 默认（无 F1 扩展、无 Eco/Pop） | v1 | — |
| 大世界默认（无 F1 扩展、无 Eco/Pop） | v2 | `mode/world_seed/world_config/biomes` |
| 存在 F1 扩展状态、未启用 Eco/Pop（legacy 或大世界） | v3 | `factions/settlements`、`ids.next_faction_id/next_settlement_id`、实体 `race_id/settlement_id/faction_id` |
| 大世界 + Eco active、Pop 关闭（Eco-only） | **v4** | v3 字段 + `ecology`；**无 `population`**；`world_config.ecology=true` |
| 大世界 + Pop active（必含 Eco） | **v4** | v3 字段 + `ecology` + `population`；`persons[].pop`；`world_config.population_systems=true` |

- **读档接受面（当前实现 `d99a691`：`3ac330c` 的 P1 读档语义 + I3 的 F-1/F-2 加固；I3 显式迁移不改默认读档的迁移/启用语义）**：

| 存档 | 当前行为 | 写回 |
| --- | --- | --- |
| v1 | 接受（legacy）；关 Eco/Pop；6 系统；**不自动迁移/不自动启用** | v1 |
| v2 | 接受（big）；关 Eco/Pop；12 系统；**不自动迁移/不自动启用** | v2 |
| v3 | 接受（big 或 legacy+F1 扩展）；关 Eco/Pop；12 系统；保留 F1 扩展；游离 `ecology` 标记强制 false | v3 |
| v4 Eco-only（无 `population`） | 接受；Eco on、Pop off、11 系统；`world_config.population_systems=false` | v4（无 population） |
| v4 + `population`（或 flag=true 且有块） | 接受；Eco on、Pop on、12 系统；`population` 与 `persons[].pop` 校验后恢复 | v4（含 population） |
| v4 缺 `ecology` | **拒绝**：“存档版本 4 高于当前非生态支持的 3，且缺少 ecology 字段，无法读取。”（保留“高于”） | — |
| v4 `world_config.population_systems=true` 但缺 `population` | **拒绝**：“world_config.population_systems=true 但存档缺少 population 字段。” | — |
| 非 v4 带 `population` | **拒绝**：“population 字段仅支持 v4 大世界生态存档（当前 version=N）。” | — |
| v5+ / v<1 / 非整数 version | **拒绝**：v5+ “存档版本 N 高于当前支持的 4，无法读取。”；v<1 “存档版本 N 无效（当前支持版本 1–4）。”（I3 O-6 文案清理）；非整数 “存档缺少有效的 version。” | — |
| 坏 `ecology`/`population`/RNG/字段/引用/账本不守恒等 | **拒绝**，校验先于状态提交，不污染当前 sim；RNG 失败不切模式/不清生态 | — |

- **I3 加固（F-1/F-2，不改变迁移/启用语义）**：**F-1** 任何成功读档移除存档 `rng.streams` 中不存在的 P1 流（`ecology/animals/population/lifecycle`），故 **v1–v3 读入 Eco/Pop 运行时后流集合与重存签名 == 源档**（v4 Eco-only→Pop 的既有清理保持）；**F-2** 大世界 `world_config` 畸形字段类型 clean reject：`{ok:false, reason:"存档校验失败：world_config.<field> …"}`（无 SCRIPT ERROR/`{}`/状态改变；合法夹具与既有文案不变）。详见 §7.3。
- **E-R2-5 兼容要点**：`test_core.gd`（version=99 → “高于”）、`test_faction.gd`（v3 改 version=4 无 ecology → “高于”）等旧断言继续通过；不改 `Save.VERSION`；**`Save.VERSION` 不是“最高支持版本”，`ECOLOGY_VERSION=4` 才是当前 P1 的读/写上限与 v4 生态格式标识**；`docs/03 §14.3` 的“接受 1/2/3、拒绝高于 3”按 P1 扩展理解为“接受 1–4、拒绝高于 4”，v1/v2/v3 读写语义不变。**I3 迁移不得改变默认读档行为**（默认绝不自动启用 Eco/Pop）。`content_schema` 始终为 1（不随存档版本递增）；内容 ID 稳定性按 P0 约定。
- 失败不污染证据：v4 缺 ecology/v5/地块长度/非法 stage/账本不守恒/负食物库存/损坏 RNG 均拒绝且当前 sim 签名不变（`test_ecology.gd`）；篡改户成员未知 pid 的 v4 Pop 被拒绝且目标状态不变（`test_population.gd`）；Pop 校验先于提交（docs/20 §8）；I3 新增 F-2 畸形 `world_config` 拒绝与 `version<1` 负例（`test_legacy_migration.gd`）。

## 7. I3 存档迁移（Lead 批准 2026-12-30；已实现，实现提交见 §7.4）

> **状态：Lead 已批准（O-1…O-8；O-6 清理 version<1 文案；F-1/F-2 纳入；F-3 不修），i3 已实现并提交**：集成提交 **`d99a691`**（HEAD，基线 `77ce3a9`；其前有 Observer `.uid` 提交 `a85d168`）。实现文件：`scripts/sim/save.gd`（+202/−24：加性迁移核心 + F-1 流清理 + F-2 world_config 类型校验 + version<1 文案）、`scripts/sim.gd`（+52/−3：薄门面 `migrate_save_document` 与 `load_from_save_dict`/`load_game` 可选 options）、`tests/test_legacy_migration.gd`（新 662 行）(+`.uid` `uid://dck0qjotvhfcl`)、README“P1-I3 旧档迁移/兼容”测试小节（+9）。**不改既有测试与既有默认读档路径**（`options` 为空时同一调用）；不改 `docs/17`/`docs/20` 冻结条款；不改 `scripts/main.gd`/UI/data/ecology/pop/rng/content/scheduler。详细设计与实现证据另见 [docs/24-p1-lead-report.md](24-p1-lead-report.md) 与 i3 设计稿（`i3-design.md`，临时工作稿）。

### 7.1 公开 API 与选项（全部加性/向后兼容）

- **`sim.migrate_save_document(doc: Dictionary, options: Dictionary = {}) -> Dictionary`**（`Sim` 的**实例方法**；`sim.gd`）：显式迁移一份**内存态**存档；不读写文件、**不修改 `self`**（内部全新 scratch `Sim`：按既有 `apply_document` 完整校验/载入 → 显式 `enable_ecology()`（+可选 `enable_population()`）→ `to_save_dict()`；改写结果返回前重载自检）。核心：`Save.migrate_document(scratch, doc, options)`（`save.gd` 的 **static** 函数；`sim.gd` 仅薄门面，避免 preload 环）。
- **返回**：改写 `{ok:true, reason:"", migrated:true, from_version:2|3, to_version:4, value:<v4 doc>, notes:[...]}`；保持原样 `{ok:true, reason:"", migrated:false, from_version:1|3|4, to_version:1|3|4, value:<原 doc 逐字节不变>, notes:[...]}`；失败 `{ok:false, reason:"...", migrated:false}`（**无 `value`**，不改调用方 `Sim`）。坏源 reason **原样透传**既有读档文案（“高于”等）；迁移特有失败仅：选项错误、`迁移失败：启用生态失败：…`、`迁移失败：启用 Pop 失败：…`、`迁移结果不是 v4 大世界存档。`、门面 `迁移结果自检失败：…`。
- **读档**：`Sim.load_from_save_dict(doc, options={})` / `Sim.load_game(path, options={})` 新增可选第二参数。**默认 `{}` 与既有行为完全一致**（不迁移、不自动启用 Eco/Pop；成功仅 `{ok:true, reason:""}`，失败仅 `{ok:false, reason}`）。`{"migrate": true, ...}` 先内存迁移再载入（**不写回文件**；持久化由调用方 `save_game`/`Save.write_file`）；成功结果额外含 `migrated/from_version/to_version`；失败不改当前状态。`{"migrate": false}` 等同默认；`options` 非空且 `migrate` 非 true（且含其他键）→ `读档选项 … 仅在 migrate=true 时生效。`；`migrate` 非 bool → `读档选项 migrate 必须为布尔值。`。不提供 `migrate_save_file`。
- **迁移选项**（`migrate_save_document` 与 `load_*` 的 `migrate:true` 共用；未知键、`polities`、类型错、未启用 Pop 却给 Pop 专属键 → clean fail，不静默忽略）：

| 键 | 类型 | 默认 | 作用 |
| --- | --- | --- | --- |
| `migrate` | bool | — | **仅** `load_from_save_dict`/`load_game`：必须 true 才迁移；false=默认读档 |
| `population_systems` | bool | `false` | 仅 v2/v3 大世界→v4：false=**v4 eco-only**；true=**v4 full（Eco+Pop）**；**对 v4 输入无效** |
| `ecology_hz` | number>0 | **源 `world_config.ecology_hz`（缺键时 1.0）**；见 §7.4 核对 | 透传 `enable_ecology({"ecology_hz": …})`；未提供时不覆盖源值；<0.05 按既有逻辑夹到 0.05 |
| `population_systems_hz` | number>0 | 1.0 | 仅 `population_systems=true`；透传 `enable_population` |
| `auto_marry` | bool | `true`（= `enable_population({})` 默认） | 仅 Pop；透传 |
| `race_mix` | Dictionary（非空、已知种族→正数） | 无（保留既有种族） | 仅 Pop；透传 |
| `population_cap` | int≥1 | 数据默认 500 | 仅 Pop；透传 |
| `polities` | — | **拒绝** | “迁移不支持 polities 选项：迁移保留既有势力/聚落，不新建多势力；如需多势力请新开大世界。”（内部固定 `polities=1`，不调用 `_setup_polities`） |

### 7.2 逐版本语义与迁移期初语义

| 输入 | 处理 | migrated | from→to | value |
| --- | --- | --- | --- | --- |
| v1 legacy | 校验；**保持 v1**（v4 仅支持大世界）；`{"migrate":true}` 仍读为 legacy v1（6 系统、Eco/Pop 关） | false | 1→1 | 原档逐字节不变 |
| v2 大世界 | 校验→`enable_ecology()`→（`population_systems:true`）`enable_population()`→`to_save_dict()` | true | 2→4 | 新 v4（默认 eco-only / full） |
| v3 大世界（+F1） | 同上；保留既有 `factions/settlements`/种族/区域/归属/next_id | true | 3→4 | 新 v4 |
| v3 legacy（48×30 + F1） | 校验；`scratch.is_big_world()==false`→保持 v3；`{"migrate":true}` 仍读为 legacy v3+F1 | false | 3→3 | 原档逐字节不变 |
| v4 eco-only / v4 Pop | 只校验；**不改写**（`population_systems:true` 也不给 eco-only 加 Pop、不降级 Pop） | false | 4→4 | 原档逐字节不变 |
| 非法/未来版本/坏档/坏选项 | 拒绝（`ok:false`，无 value；调用方不变） | false | — | 无 |

- **v4 eco-only 升 Pop 路径（O-4）**：`load_from_save_dict(doc)` → `enable_population({...})` → `save_game`/`Save.write_file`；migrate 对 v4 **不**做此升级。**默认读档不迁移、不自动启用**：v1→v1；v2/v3 大世界→仍非生态（写回 v2/v3）；v4 eco-only→Pop 关；v4 Pop→按档启用。
- **迁移 = 迁移时刻的期初建立（非历史重建；须用户可见）**：v2/v3 大世界→v4 保留 `world/time/resources/ids`/实体/日志/主流 RNG 与既有字段；补 v4 必带 F1（v2 为默认 1 势力/1 聚落/全员 human，v3 为既有；实体归属、`ids.next_faction_id/next_settlement_id`）；`world_config.ecology=true`；无 `population`/`persons[].pop`。新增 `ecology`：`tick_count:0`、6 区/8640 格初始状态、鱼/羊**新生**种群、`food.by_settlement` **每个既有聚落 8.0**、`pending_heating:0.0`、`ledger.*.initial`=**迁移时刻实测库存**（地块+手持+聚落；`animal_food.initial` 含新建 8.0/聚落）、`expected/causes(attach)/stats`；`rng.streams` 新增 `ecology`/`animals`；`logs` 追加“生态循环启动：春回大地，万物开始生长。”。
- **full（`population_systems:true`）** 另建 `population` 块：`tick_count:0`、`next_household_id`、`caps`（单聚落=全局上限；多聚落按既有成员数比例分、总和=全局上限；探针 v3 8 人/2 聚落→`{"1":375,"2":125}`）、`households`（同屋并户；`auto_marry` 默认 true 可配对并户）、`stock`（每聚落各物品 0）、`heating`（`last_day:-1`/0）、`counters/stats/causes/histories/deceased`；`persons[].pop`（性别 id 奇偶、`age_days` 由 `hash(id,71,world_seed*131+11)` 确定性初值、`health=100`、`body_temp=36.5`、`skills` 种族模板 1.0、`profession=""` 等）；`world_config.population_systems=true`/`population_systems_hz`/`polities=1`/`auto_marry`/可选 `race_mix`/`population_cap`；`rng` 再增 `population`/`lifecycle`。**既有 F1 势力/聚落/种族/库存不变**（不新建势力/聚落；`race_mix` 未传不改种族）。**不是历史连续性**：旧档升级=从当前时刻重新开账并初始化种群/户/岗位（docs/17 §9.2；入口/UI 应提示）。

### 7.3 E-R2-5 定稿、F-1/F-2 加固与已知限制

- **E-R2-5（常量不改名/值）**：`Save.VERSION=3`（**不含 Eco/Pop 的当前写版本**；legacy→1/默认 big→2/F1 扩展→3；也是 v4 缺 ecology 文案中的“3”）、`Save.ECOLOGY_VERSION=4`（**P1 当前版本/读上限**；Eco-only 或 Eco+Pop 都写 4；接受 1–4）、`Save.BIG_VERSION=2`、`Save.LEGACY_VERSION=1`。**`VERSION` 不是最大支持版本；新代码不得用它做版本上限**；P1 不改名。文案保持：`version>4`→“存档版本 N 高于当前支持的 4，无法读取。”；v4 缺 ecology→“存档版本 4 高于当前非生态支持的 3，且缺少 ecology 字段，无法读取。”。**O-6 唯一文案清理**：`version<1`→“存档版本 N 无效（当前支持版本 1–4）。”（原“完整迁移见 I3”已过期；无旧断言依赖）。其他既有错误文案未改；`content_schema` 仍 1。
- **F-1（RNG 流清理，已纳入）**：任何成功读档都移除存档 `rng.streams` 中不存在的 P1 命名流 `ecology/animals/population/lifecycle`（原仅 `pop_save==false` 时移除 `population/lifecycle`）；非 P1 流不动。结果：v1/v2/v3（含 v3 legacy）读入 Eco-only 或 Pop 运行时→流集合=`[main]`、重存签名==源档；v4 eco-only→Pop 运行时→移除 `population/lifecycle`、流=`[animals,ecology,main]`、签名==源档；v4 Pop 往返、eco-only→eco、legacy default 均签名==源档。迁移产物流：eco-only=`[animals,ecology,main]`；full=`[animals,ecology,lifecycle,main,population]`。
- **F-2（world_config 类型校验，已纳入）**：大世界读档在 ecology/pop 判定与归一前校验 `world_config` 的已存在字段：bool=`ecology/population_systems/auto_marry/track_person_ticks`；有限 number=`ecology_hz/population_hz/population_systems_hz`；int-like=`seed/population/population_cap/polities`；String=`housing`；Dictionary=`race_mix`（已知种族→正数）。失败 `{ok:false, reason:"存档校验失败：world_config.<field> …"}`（如 `world_config.population_systems 必须为布尔值`、`world_config.ecology_hz 必须为数字`）；**无 SCRIPT ERROR、无 `{}` 返回、不改当前状态**；未知键仍忽略；既有 `world_config` 缺失/非对象/`world_seed` 文案保持；规范夹具/既有测试全部不变。`population_systems` 预判改为类型安全取值。
- **已知限制（本版不改）**：**F-3** `scheduler`/`rng` 仍宽松——`scheduler.paused` 非 bool 触发 `scheduler.gd` 脚本错误但读档仍 `ok:true` 并提交；`scheduler.systems` 非数组/`acc` 字符串被容忍；`rng.base_seed`/流 `seed`/`state` 垃圾字符串经 `_parse_int→0` 被接受（仅缺 `state` 的结构错拒绝）。**F-5** v4 宽松语义不变：`population` 块存在即 Pop 启用（`world_config.population_systems` 缺失/false 时归一并接受）；v4 eco-only 游离 `persons[].pop` 被接受且忽略（重存丢弃）；v2/v3 游离 `ecology` 块/`world_config.ecology=true` 被忽略/强制 false。**F-4** 迁移非历史重建（§7.2）。迁移性能：仅显式迁移时做两次完整读档级工作（scratch 载入+结果自检重载），不进 500 人 5Hz 基准/长跑；默认读档无额外开销（F-1/F-2 增加 O(流数)/O(world_config 键数) 校验）。
- **测试与回归**：新增 `tests/test_legacy_migration.gd`（+`.uid`，`uid://dck0qjotvhfcl`）：**132/0**（约 90–126s，`--headless --script`；Lead 终跑确认）。分段：T1 默认读档矩阵（v1/v2/v3 big+v3 legacy/v4 eco-only/v4 Pop→legacy/Eco/Pop runtime；流集合与签名==源档）；T2 v2→v4 eco-only/full（字段/期初语义/确定性/0 人边界）；T3 v3 big+F1→v4 eco-only/full（F1 保留、caps 375/125、两次迁移字节一致、续跑）；T4 v1/v3-legacy/v4 保持与坏源/坏选项（14 个选项负例）；T5 读档选项 `{migrate:true}`（v2/v3→v4、v1/v3-legacy/v4 保持、v4 eco-only+population_systems 不改写、坏档/坏选项不污染、migrate 非 bool、`{migrate:false}`）；T6 F-1 全矩阵；T7 F-2 16+2 负例+规范夹具；T8 version<1 与 E-R2-5。既有 7 个测试文件**未改**；既有回归 test_sim 206/0、test_core 131/0、test_world 97/0、test_faction 137/0、test_data 63/0、test_ui 126/0、test_ecology 154/0、test_population 129/0、test_ui_big 51/0 = **1094/0**，加 I3 得 **1226/0**（Lead 确认）；0 SCRIPT ERROR；`git diff --check` 通过；不触碰 main/UI/data；未创建 tag、未合并 main。

### 7.4 实现与证据（提交 `d99a691`）

- **实现提交**：**`d99a691`**（HEAD；`scripts/sim/save.gd` +202/−24、`scripts/sim.gd` +52/−3、`tests/test_legacy_migration.gd` 新 662 行 + `.uid`、README“P1-I3 旧档迁移/兼容”小节 +9）；基线 `77ce3a9`；其前有 `a85d168`（Observer `.uid`，3 文件）。工作树仅预期文件（observer 合并遗留的 `.uid` 已由 `a85d168` 补齐）。
- **复核要点**（已按 HEAD `d99a691` 工作树核对）：`Save.VERSION=3`/`ECOLOGY_VERSION=4` 未改；`sim.gd` 存在实例方法 `migrate_save_document`（L2179）与 `load_from_save_dict`（L2130，含 `migrate` 非 bool 拒绝）/`load_game`（L2164）可选 options；`save.gd` 存在 `static func migrate_document`（L759）、`_validate_migrate_options`（L817）、`_validate_world_config_types`（L1170，errors 初始化后、ecology/pop 判定前调用）；`apply_document` 末尾（L726–733）对 `ecology/animals/population/lifecycle` 四流清理；`version<1` 文案为“存档版本 N 无效（当前支持版本 1–4）。”（L233）。
- **`ecology_hz` 实际默认（源码核对，非仅文档）**：`migrate_document` 仅在 `opt.has("ecology_hz")` 时把该值加入 `eco_opts`（`save.gd` L780–783）；未传时调用 `enable_ecology({})`，而 `Ecology.enable` 只在 options 提供 `ecology_hz`/`tick_hz` 时覆盖 `world_config["ecology_hz"]`，因此**产物保留源 `world_config.ecology_hz`**（v2/v3 大世界由 `configure_big_world` 写出，通常为 1.0；若源显式设 2.5 则产物 2.5）；仅当源缺该键时回落到 `enable_ecology`/调度默认 1.0。**传入 `ecology_hz` 时以传入值为准**（<0.05 由既有逻辑夹到 0.05）。i3 设计稿 §2.2 表格表述与此一致（“默认源 `world_config.ecology_hz`（无则 1.0）”）；如需“未传一律 1.0”须改代码，不在 `d99a691` 行为内。
- **遗留/交接**：入口/UI 应提示旧档升级为“从当前时刻重新开账/初始化种群”（p1-observer，可选）；F-3 已知限制；F-1/F-2 为 I3 加固行为变更（测试守护）；无其他 open。R2 综合/R3 复跑 I3 测试与全量 1226/0。

## 8. 跨层不变量与禁止事项

### 8.1 不变量

1. **门控**：legacy 永远 6 系统/v1；默认大世界 12 系统/v2、无 Eco/Pop；Eco 仅大世界显式启用；Pop 仅大世界且依赖 Eco（启用 Pop 自动 Eco）；`population_systems=true` ⇒ `ecology=true`；v4 必带 ecology；v4+Pop 必带 population。
2. **单一事实源/不重复记账**：资源池按 §2.4；berries 地块 vs 聚落浆果库 vs animal_food 账户分开；`Sim.wood/stone/iron` 与默认聚落同一数据；`stock_summary.food` 只来自 Eco 账户；Pop 物品池 `stock[sid]` 自有；木/石/铁/动物食物不双计。
3. **账本守恒**：tick residual ≤0.0005、读档 ≤0.001；`check_ok`；`unclassified_adjustments` 正常为 0；坏账拒绝。
4. **只读无副作用**：只读门面（尤其 food/account、population_person/overview/…）不改状态、不耗 RNG、不建键、返回副本；读后签名不变。
5. **失败原子性**：`enable_*` 失败回滚；`ecology_work/consume_food` 失败无状态变化；存档校验失败不污染；`work` 仅成功建/改账户；建筑清地不双计；死亡携带必退回。
6. **确定性**：同种子/配置/操作序列 → 同结果；模拟层禁用全局随机（`rng_streams.gd` 约定）；新增随机须用命名流；`ecology_hz` 改变结果属预期。
7. **版本**：见 §6.3；`Save.VERSION=3` 不改；`ECOLOGY_VERSION=4`；`content_schema=1`；默认读档不自动启用/不自动迁移。
8. **归属一致**：人在 A 家在 B 禁止；多势力区域交叉校验；聚落 `region_id=-1` 跨区；`population_state.caps` 总和=全局上限。
9. **观察层/范围**：UI 状态只在 `main._observer`；sim/save 零改动；H3 只读；无 G3 完整编年史。范围约束：无跨族通婚/混血、3 日成年、6 区、5Hz、72s 日/100 日年/25 日季、P1 神之手免费、500 人全个体全真实模拟不聚合不删除；降级先降生态 tick/地图细节。

### 8.2 禁止事项

- **Observer/UI**：不调用动作门面（`enable_*`/`ecology_work`/`ecology_consume_*`/`ecology_disturb`/`ecology_restore`/`population_assign_job`/`population_marry`/`population_migrate_*` 等）；不写 `sim`/`save`；不把 UI 状态入档；不依赖 `sim.ecology_state`/`sim.population_state` 内部结构；不按单一 `region_id` 归属聚落；不每帧整图拉 `ecology_map_data`；不新增 sim 只读字段而不走契约（A7 的额外查询如需新增，走变更请求）。**Eco/Pop/实现方**：不直接改他人模块内部；不绕开 Eco 账户/账本直接改池（如直接改鱼/羊数组/food 账户/木材库存）；不新增全局随机；不把 `Settlement.food` 加进 F1；不静默改 `Settlement.wood` F1 容量函数（`raw_wood_cap` 为 P1 已知限制）；不改 v1 旧断言/不跳过测试；不做 P2 范围（F2–F5/G1–G3/E3-E4/D4-D5/完整食物网/跨族婚育）；不自动灾害/天气事件；不自动启用 Eco/Pop 或自动迁移旧档。
- **流程**：不改写 docs/17/20 冻结条款；不在集成分支静默改已验收行为；不移动/重写 tag；不合并 `main`；不在 R3 前创建 `p1` tag；不替审核写 R2/R3 结论；不同时多 owner 写同一文件；变更先走 §1.3。

## 9. Lead 决定记录（[docs/22 §4](22-p1-pop-review.md)）

### 9.1 P-R2-1～P-R2-8（发现处置）

| ID | 决定/处置 |
| --- | --- |
| P-R2-1 | 未新增 3×3 工坊/可见生产建筑；工艺/炊事/学者/渔猎牧以自家门廊为工作点（通勤简化）——**作为 P1 最小实现接受**；J1/Observer 或 P2 补可见工坊/资产；R3 如要求可见建筑再扩展（不阻塞 R2-Pop） |
| P-R2-2 | Pop 伐木入库不受 v1 `settlement_wood_capacity` 4 格上限阻挡，用 `raw_wood_cap=250`（500 人）软上限；F1 容量函数未改——**作为 P1 原型接受**；R3 若要求严格 F1 容量需 J1/新仓建筑或 P2 调整 |
| P-R2-3 | 采集者（share 0.28、`forage_yield=2`）+ 浆果库（2400/聚落）、`ambient_body_scale=0.06` 等为冬季稳定引入的原型平衡；2 年长跑年末 496（min 492），累计饿死 82、力竭 23、冷死 0；D201 仍有 124 人 hunger≥90、24 人 health<30——**接受为 P1 原型平衡**；冬季饥饿余波为已知限制，R3 可调参（浆果库容/采集效率/Eco 冬季再生），不阻断 R2-Pop |
| P-R2-4 | 多势力下聚落跨区（`Settlement.region_id=-1`）、领土 `[0,3]/[1,4]/[2,5]`、人口上限按聚落分区（500/3→167/167/166，总和 500）；改变 P0 单区聚落假设——**接受为 P1 规则**；Observer H2/H3 与 Integration 按 `region_id=-1` 处理区域归属；P2 F2/F3 若改规则须走契约变更 |
| P-R2-5 | 无独立口渴/饮水状态；D1 任务/设计纲要未列，Eco 水文/季节经温度与食物链生效——**接受**；如需饮水需求另立契约/P2 D5 |
| P-R2-6 | 2 年长跑 mean 4.01ms ≤8ms，但 p95 11.73ms、max 592ms（报告并行跑时 17.01/1740ms）；60s 基准 PASS；UI 60 FPS 与 H3 展示未在本分支测——**R3 需在合并 Observer 后复测 UI 60 FPS/长跑预算并优化饥饿潮寻路/GC 尖峰**；不阻塞 R2-Pop |
| P-R2-7 | H3/Observer/A7/J1、I3 v1–v3→v4 迁移、UI 入口启用 Eco+Pop 不在 Pop 写范围——转入 P1-Integration/`p1-observer`/R2 综合（见 §5/§10）；Pop 侧无缺陷 |
| P-R2-8 | 轻病/工伤 RNG 触发路径未构造确定性事件测试；`_complete_site` 清地未在仓库自动化测试中（审核用独立探针 B 5/5 补齐）——建议 R2/R3 补稳定事件测试；已由独立探针覆盖，不阻塞 |

### 9.2 docs/22 §4 的 13 条决定（对 docs/20/报告 §11 开放项）

1. Pop 依赖 Eco（启用 Pop 自动启用 Eco，v4）：**接受**。
2. v4 可选顶层 `population` 块（不升 v5，旧 v4/Eco-only 兼容）：**接受**；Integration 按此合并。
3. Pop 原料仓容 `raw_wood_cap` 暂不严格受 F1 容量约束：**接受为 P1 已知限制**（P-R2-2）。
4. 工艺/炊事/学者/渔猎牧以户门廊为工作点、无新 3×3 工坊：**接受为 P1 最小实现**；J1/Observer 负责最小资产/可见工坊，R3 视需要扩展（P-R2-1）。
5. 无独立口渴/饮水：**接受**（D1 未列）。
6. 轻病/工伤为低概率渐进事件、D5 完整疾病/事故留 P2；继承仅房屋产权/户主+聚落库存、孤儿不转户、再婚仅丧偶无子女：**接受为 P1 最小 D2/D1**。
7. 多势力仅容器/区域/个体/库存独立，无 F2–F5/G1–G3：**接受**。
8. H3/Observer 未接入、I3 未迁移：**转入 R2 综合/Integration**（不属 Pop 缺陷）。
9. **E-R2-2 / E-R2-6：关闭**（Blueprint + `_complete_site` 两条清地路径与死亡退回均验证，不双计，账本守恒）。
10. 性能：60s 基准（1/3 势力）**通过**；2 年 5Hz 长跑 mean 通过且 96/0 不变量通过；p95/尖峰与 UI 60 FPS 列为 **R3 复测/优化条件**。
11. 人口上限按聚落分区（caps 总和=全局 500）、跨区聚落/领土、区域负载均衡婚配：**接受为 P1 规则**（P-R2-4）；P2 重新设计需契约变更。
12. 采集者+浆果库+`forage_yield=2`+`ambient_body_scale=0.06` 等平衡原型：**接受为 P1 食物储备原型**（P-R2-3）；两年冬季压力作为已知限制记录，R3 可调参。
13. **docs/20 冻结为 P1-Pop 补充契约 v1.0-frozen（2026-12-30）**；待 `p1-lead`/Integration 将 docs/17 + docs/20 并入 P1 总契约/合并分支；最终 `p1` tag 待 R3。

## 10. 交接索引、已知限制与勘误

### 10.1 交回 `p1-observer` 的下一步（H2 深化/H3/A7/J1/入口）

1. **入口启用 Eco+Pop**（`scripts/main.gd` 的 `_toggle_world_mode()` 大世界分支、F2、`-- --big` 路径）：新进入的大世界显式传 `ecology: true` + `population_systems: true`，并按 §6.2 选 `polities`/`race_mix`/`auto_marry`/`population_systems_hz` 等合理默认；参考配置：`sim.configure_big_world({"seed":20261229,"population":500,"population_hz":5.0,"ecology":true,"ecology_hz":1.0,"population_systems":true,"population_systems_hz":1.0,"polities":1,"auto_marry":true})`；更新进入提示/帮助文字；**默认 legacy 仍保持**；不得改变 legacy 默认。入口启用后大世界 = 12 系统/v4（Eco+Pop）；H1 的 `test_ui_big` 相关断言/截图如依赖 P0 大世界（12 系统/v2、无 Eco/Pop），需按新入口调整并记录（不弱化只读/性能断言）。
2. **H2 深化**：用 `ecology_map_data(kind)`、`population_*` 只读门面与 `ObserverUI.register_mode(id,label,tile_color,legend)` 注册生态（阶段/水分/肥力/承载/鱼/羊等）与种族/职业/家庭等模式；遵循 §5.3/§5.4 约束（`stage` 用 stage order；`fish/sheep` 区域级；缓存；避免与内置 mode id 冲突；图例；overlay 500ms 节流）。
3. **H3 只读壳/面板**：个体生命史/需求/健康/工作/家庭 → `population_person/person_history/households/household/employment/stock/work_status`；区域生态/资源账本 → `ecology_region_state/accounts/resource_account/ledger_check/stock_summary/species_summary/causes/stats`；人口/职业/家庭 → `population_overview/race_summary/employment/households/food_security/causes`；因果提示 → `ecology_causes(limit)`/`population_causes(limit)`；区域面板用 `ecology_region_state/ecology_carrying_capacity/ecology_pressure`。**不写 sim/save**；不直接读内部状态；聚落跨区按 `Faction.region_ids`/成员归属展示。
4. **A7**：时间加速/单步/系统状态：现有 `set_paused/set_speed/step_once/simulate`、`system_count/has_system/register_system/unregister_system`、`rng_stream(name)/get_seed()` 可作基础；**系统列表/所有 RNG 流状态导出/队列查看无专门冻结门面**——如需新增只读查询，走 §1.3 变更请求，由 Lead/Integration 协调，不在 UI 自造 sim 字段；调试工具不写入存档、不破坏正常 UI/测试。
5. **J1 最小资产/测试证据**：三族/新群系/动物/必要建筑最小视觉；与 P-R2-1 协调可见工坊/门廊工作点的表现；沿用 Aseprite 管线；不覆盖 v1 既有资产；缺省不崩。`test_ui_big`/`bench_ui` 新证据（入口启用 Eco+Pop 后的 60 FPS、H2/H3 只读/不入档/性能）；更新 docs/15 或新报告；**不创建 `p1` tag、不合并 `main`**。

### 10.2 已知限制/风险（R2/R3 跟踪）

| 项 | 现状 | 处置/条件 |
| --- | --- | --- |
| 入口未启用 Eco+Pop；H3/A7/J1 未做 | H1/H2 入口生成 P0 大世界（12 系统/v2）；合并本身不启用 P1 玩法；H3 观察台/因果链/区域面板、A7 调试、J1 资产未开始 | p1-observer 下一步（§10.1 #1）；R2 综合验收入口/H3；R2/R3 |
| 2 年长跑/UI 性能；冬季饥饿余波 | Pop 分支：mean 4.01ms ≤8ms，p95 11.73ms/max 592ms；UI 60 FPS 在 Eco+Pop 启用下未测；D201 124 人 hunger≥90、24 人 health<30（96/0 不变量通过） | R3 在合并 Observer 后复测 UI 60 FPS/长跑预算并优化饥饿潮寻路/GC 尖峰（P-R2-6）；冬季余波为 P1 原型已知限制、R3 可调参（P-R2-3） |
| 可见工坊/资产；raw_wood_cap | 无新 3×3 工坊/可见生产建筑，门廊为工作点；500 人原料软上限 250，不受 F1 4 格容量约束，F1 容量函数未改 | P-R2-1/P-R2-2：J1/Observer 补最小资产、R3 视需要扩展；P1 已知限制，R3 严格容量需新仓/J1/P2 |
| 多势力规则 | 聚落跨区 `region_id=-1`；caps 按聚落分区；无 F2–F5/G1–G3 | P-R2-4：P1 规则；P2 改规则走契约变更；Observer/Integration 按 `region_id=-1` 处理 |
| 无口渴；轻病/工伤为原型；D4/D5 完整版；河流解释 | P-R2-5/P-R2-8；D4/D5 P2；河流用区域径流+邻水湿润、不新增河流地形（O8 接受，docs/19 §4） | 已接受；R2/R3 可补稳定事件测试（P-R2-8） |
| I3 | **已实现并提交 `d99a691`**（Lead 批准）：显式迁移 API/读档选项；F-1 RNG 流清理、F-2 world_config 类型校验已纳入；`test_legacy_migration` **132/0**，合并总数 **1226/0**（Lead 确认） | 已知限制 F-3（scheduler/rng 类型宽松）、F-4（迁移为期初转换非历史重建）、F-5（v4 既有宽松语义）；R2 综合/R3 复跑 I3 测试与 1226/0 |

### 10.3 本次整合发现的历史表述偏差/歧义（不改原文，按此解释）

1. **docs/17 的 O13/O14 与“Pop 尚未接线”表述已过时**：docs/17 §5.1/§7.2（`ecology_note_building_clearing` 行）/§10 O13/O14 仍写“当前 Pop 尚未接线/尚未调用/未清点”；`sim.gd` 与 `ecology.gd` 同处注释也保留旧句。事实：Pop 已接线——`Sim.place_blueprint_at_tile` 与 `Population._complete_site` 两处调用 `ecology_note_building_clearing`，`_kill_person` 退回 held；docs/22 §2.4/§4 #9 已关闭 E-R2-2/E-R2-6。**处置**：契约以 docs/20 §6 + docs/22 §4 #9 + 代码为准；docs/17 原文不改，本文件作状态注记。
2. **docs/03 版本接受面的分段**：§13.4（P0-World）写 `Save.VERSION=2`/接受 1/2；§14.3（P0-Data）写 `Save.VERSION=3`/接受 1/2/3、拒绝高于 3；docs/17/20 再扩展为接受 1–4、拒绝高于 4、`ECOLOGY_VERSION=4`（§7 只承诺 version=1 与“未来扩展同步提升 VERSION”的扩展点）。**处置**：按“同一文件后 addendum 覆盖前文 + P1 追加”理解；§6.3 为 P1 口径；`Save.VERSION` 仍 3。旧断言“高于”保持。
3. **I3 表述差异（已由 Lead 定稿）**：docs/11 §5 第 7 条写“I3 迁移 v1→v4”（§3.3 #9 写“I3 迁移旧档”）；docs/17 §9.2 写“v1 保持 legacy（v1）不迁移；v2/v3 大世界若需升 v4 需显式启用生态”；docs/20 §8 写“v1–v3→v4 迁移由 Integration 负责，本分支只保证可读性”。**Lead 定稿与 `d99a691` 实现**：v1 legacy 保持 v1、v3 legacy（48×30+F1）保持 v3；v2/v3 大世界经显式 `sim.migrate_save_document`/读档 `{"migrate":true}` 迁 v4（默认 eco-only；`population_systems:true` 为 full）；v4 永不被迁移选项改写；默认读档不迁移、不自动启用。**处置**：以 §7 与 `i3-design.md` 为准；docs/11 的“v1→v4”按“版本面迁移，v1 保持 legacy（v3 legacy 同）”理解；docs/11/17/20 原文不改。
4. **docs/23 §5.1 门面名简写**：`population_job/recipe/item_definitions()` 是 `population_job_definitions()`、`population_recipe_definitions()`、`population_item_definitions()` 三个函数的合写；精确名以 §3.9 与源码为准。
5. **`ecology_hz=0`**：docs/17 O10 已注明 `configure_big_world` 原注释“0=连续/30Hz”不适用于生态启用路径（会被夹到 ≥0.05Hz）；当前 `sim.gd` 注释已同步为“启用生态时夹到 ≥0.05Hz”。以代码为准；不要用 0 表达“连续生态”。另 `ecology_work_options`/`ecology_heating_demand` 是只读查询（归入只读表），`ecology_work`/`ecology_consume_*`/`disturb/restore` 才是动作。
6. **旧档读入的 RNG 流残留（I3 已修，F-1）**：原实现仅清 `population`/`lifecycle`，v1–v3 读入 Eco/Pop 运行时残留 `ecology`/`animals`；`d99a691` 的 F-1 已泛化为任何读档移除存档 `rng.streams` 中不存在的 `ecology/animals/population/lifecycle` 流——v1/v2/v3（含 v3 legacy）读入 Eco/Pop 运行时流集合=`[main]`、重存签名==源档；v4 Eco-only→Pop 的既有清理保持；测试 T6 覆盖（§7.3）。i3 设计稿 §5.2 的 F-1/F-2 记录为“提案时发现”，已由 Lead 批准并实现。

### 10.4 R2 综合 / R3 核对清单（索引）

- **进展（2026-12-31，R3 最终验收通过）**：最终代码基线 **`4100092`**（修复 `7c3b0ff`）已通过 R2 综合（docs/29：1288/0、探针 30/30、全部基准通过、2 年长跑 96/0）及 **R3 最终验收（[docs/30](30-p1-r3-final-review.md)：15 项任务/10 项验收标准通过）**。docs/28 四项 Minor 已关闭；**`p1` tag 已创建、P2 可启动**。**P1 已 fast-forward 推进 `main` 并更新 GitHub 默认展示（[docs/31](31-p1-release.md)）；`p1/integration` 分支引用仍 `80e0b2a`；P2 尚未开始。**
- **R2 综合**（审核会话按 [docs/10 §7](10-review-session-brief.md) 执行；前置：p1-observer H2/H3/入口完成；docs/22 §6、docs/23 §4）：合并后全量回归（P0 **760/0**、Eco **154/0**、Pop **129/0**、I3 **132/0**、Observer `test_ui_big` **55/0** + `test_ui_observer2` **58/0**；当前回归基线 **1288/0**，独立确认；旧断言不弱化/不跳过；`git diff --check 80e0b2a..4100092` 通过）；`bench_population` 1/3 势力 PASS（mean ≤8ms）、`bench_world` 不回归、`bench_ui`/`test_ui_big` 不回归；500 人/6 区/5Hz + Eco 1Hz + Pop 1Hz + 入口启用 Eco+Pop 的 UI 60 FPS；5Hz 2 年长跑复测（`longrun_population.gd -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25`，约 30–40 分钟）；H3 只读/不入档；I3 迁移/加固/兼容/拒绝测试（`d99a691`）；docs/17/20 冻结语义未被静默改写；入口启用 Eco+Pop 验收。
- **R3 最终验收 / 本文件 / 集成报告**：R3（P1 全项；docs/11 §3.3、docs/10 §7、docs/22 §6）：设计纲要 §10 全部验收；UI 60 FPS + 5Hz 2 年长跑复测；P-R2-3/P-R2-6 等 R3 条件；`p1` tag 仅在 R3 通过后由审核会话/Lead 创建；P2 放行。`docs/25`（本文件，v1.0 集成交付）与 `docs/24-p1-lead-report.md` 由 Lead 随 docs 提交入库；不替审核写结论、不建 tag。**仍待处理**：入口启用 Eco+Pop 后 H1 既有 `test_ui_big` 断言/截图（若依赖 12 系统/v2 或 P0 资源）由 p1-observer 记录调整；docs/15/16 与 docs/17–22 已在合并树（`77ce3a9` 及后续），由 Lead 在 docs 提交中保留。I3 无待核对项（已定稿/实现于 `d99a691`）。

**附：源码/测试索引（符号级，行号以合并后工作树为准）**

- Eco/Pop/Save/I3：`scripts/sim/ecology.gd`（`attach/enable/clear/tick/map_data/accounts/ledger_check/stock_summary/species_summary/causes/stats_snapshot/work_options/work/consume_food/consume_heating/heating_demand/disturb/restore/note_building_clearing/export_state/parse_state/apply_state` 等）、`scripts/sim/population_systems.gd`（`enable/attach/clear/tick/export_state/parse_state/apply_state/export_person/parse_person_into/validate_links` 及 §3.9 门面）、`scripts/sim/population.gd`（`_decide`/`_complete_site`/`_kill_person` 等接线）、`scripts/sim/entities.gd`、`scripts/sim/pathfinding.gd`、`scripts/sim/sim.gd`（§2.7/§3.9 门面；`load_from_save_dict`/`load_game`/`migrate_save_document`）、`scripts/sim/time.gd`、`scripts/sim/content_registry.gd`（`_normalize_ecology`/`_normalize_population`/访问器）、`scripts/sim/save.gd`（`ECOLOGY_VERSION`/v4 分支；`migrate_document`/`_validate_migrate_options`/`_validate_world_config_types`/F-1 流清理）、`scripts/sim/rng_streams.gd`（`remove_stream`）、`data/ecology.json`、`data/population.json`；测试 `tests/test_ecology.gd`、`tests/test_population.gd`、`tests/test_legacy_migration.gd`、`tests/bench_ecology.gd`、`tests/bench_population.gd`、`tests/longrun_ecology.gd`、`tests/longrun_population.gd`。
- Observer/P0/证据：`scripts/ui/observer_ui.gd`（`register_mode/get_overlay/legend_entries/get_minimap/mode_defs/set_mode/cycle_mode/begin_big/end_big` 等）、`scripts/main.gd`（`_toggle_world_mode`、`_observer`）、`tests/test_ui_big.gd`、`tests/bench_ui.gd`；`scripts/sim/faction.gd`、`scripts/sim/race.gd`、`data/races.json`；docs/03 §14、docs/08/09；证据 docs/18（Eco）、docs/21（Pop）、docs/22（R2-Pop）、docs/19（R2-Eco）、docs/16（R1）、docs/23（集成），以及 docs/15/16（`p1/observer`，合并后进入集成树）。
