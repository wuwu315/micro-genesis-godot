# P1-Eco 接口 / 数据 / 存档补充契约（docs/17）v1.0-frozen（已冻结 2026-12-30）

> 日期：2026-12-30 ｜ 分支：`p1/eco`（自 `p0/data` `622cf92` 建；基线含 `p0-data` `b90f846`）
> 状态：**已冻结（P1-Eco 补充契约 v1.0-frozen，2026-12-30）**：R2-Eco E-R2-1 最小复审通过（[docs/19 §7](19-p1-eco-review.md)），B2/C1–C4 的接口/数据/存档补充自本日起冻结。E-R2-2（建筑清地归因）为跨工作流 open Major，转入 R2 综合（Pop/Integration），不改变本契约 API。`p1` 最终 tag 仍待 R3。
> 命名：`p1/observer` 已使用 `docs/15-p1-observer-report.md`、`docs/16-p1-observer-review.md`；Eco 使用本文件（docs/17）与 docs/18（Eco 报告/证据，文件名与是否含评审记录待 Lead/Integration 确认）。本分支没有 docs/15/16，也不存在已冻结的 P1 接口契约。
> 读者：P1-Integration / Lead / Pop / Observer。依据见 §10；测试/基准/长跑证据、命令与数值见 docs/18，R2-Eco 审核/复审状态见 docs/19。

## 1. 状态、范围与分支

- 生态只在**大世界 6 区/144×60** 生效，且必须显式启用：`configure_big_world({"ecology": true})` 或 `sim.enable_ecology()`（也可 `enable_ecology({"ecology_hz": ...})`）。默认大世界 `ecology=false`，保持 P0 行为、写 v2、无 `ecology` 字段。
- legacy 48×30 不启用生态：`reset()`、`_prepare_mode_for_load()`、`_install_legacy_systems()` 会清理 `ecology.core` 并恢复 `core.berries/core.wood`；72s 日与 P0 旧基线不由本分支改变（回归证据见 docs/18）。
- `Save.VERSION` 仍为 3；仅当生态 active 时写 v4（`ECOLOGY_VERSION=4`），见 §9。
- 本分支**没有 P1-Integration 会话**；`time.gd`、`content_registry.gd`、`sim.gd`、`save.gd` 的共享 hook 已随实现落盘，但未经 Integration 冻结；合并前须由 Lead/Integration 评审。本文件只提议，不代替契约冻结。

### 1.1 写范围

| 路径 | 归属 |
| --- | --- |
| `scripts/sim/ecology.gd`（新）、`data/ecology.json`（新） | Eco |
| `tests/test_ecology.gd`、`tests/bench_ecology.gd`、`tests/longrun_ecology.gd` | Eco |
| 本文件 `docs/17-p1-eco-interface-addendum.md`、`docs/18-*` | Eco |
| `scripts/sim/time.gd`、`content_registry.gd`、`sim.gd`、`save.gd` | 共享：Eco 仅做最小新增，待 Lead/Integration 冻结 |
| `scripts/main.gd`/UI、`docs/00`–`docs/16`、`population.gd`、`economy.gd`、`faction.gd`、`world.gd`、`worldgen.gd` | 不修改 |

### 1.2 共享 hook 清单（需评审）

| 文件 | 新增 | 理由 |
| --- | --- | --- |
| `time.gd` | `DAYS_PER_YEAR=100`、`DAYS_PER_SEASON=25`、`SEASON_ORDER/NAMES`；纯函数 `year_of/day_of_year/season_index/season_id/season_name/day_of_season/season_progress(day,tod)` | B2 日历唯一来源；不碰 `advance()/tod`，legacy 72s 日不动；`ecology_season_info` 与 Observer 共用 |
| `content_registry.gd` | `ECOLOGY`/`ECOLOGY_STAGE_ORDER` 静态变量；`reload_all()` 读取并校验 `ecology.json`；`_normalize_ecology` + fish/sheep 规范化；`validate_dataset("ecology", data)`；访问器 `ecology_data/ecology_season/ecology_climate/ecology_stage_order/ecology_species`；`SCHEMA_VERSION` 仍为 1 | 数据驱动、加载期校验、只读访问；不改其他数据集 |
| `sim.gd` | `ecology_enabled/ecology_state` 字段；`Sim.ECOLOGY/ECOLOGY_STAGE_ORDER` 镜像与 `DAYS_PER_YEAR/DAYS_PER_SEASON` 导出；reset/configure 挂载；`ecology.core` 注册与卸载；`core.berries/core.wood` 替换；`regrow_*` 守卫；4 个外部入口包装；P1-Eco 门面（§7） | 单一 opt-in 开关、避免双重再生、外部输入入账、只读门面 |
| `save.gd` | `Ecology` 预加载；`ECOLOGY_VERSION=4`；active 时构建 v4；v4 读档校验/恢复；旧版读档经 `_prepare_mode_for_load` 清生态；`world_config` 归一化 `ecology` 布尔（`ecology_hz` 已有） | v4 持久化与旧档隔离、失败不污染（§9） |

未改 F1/E1 字段语义、`population.gd`、`economy.gd`、`faction.gd`、`world.gd`、`worldgen.gd`、`main.gd`/UI；未新增 `Settlement.food`。

## 2. 数据 schema（`data/ecology.json`）

`version` 必须为 1，独立于 `Content.SCHEMA_VERSION`（仍为 1）和存档版本。顶层：

| 键 | 内容 |
| --- | --- |
| `calendar` | `days_per_year=100`、`days_per_season=25`、`season_order`（固定 `spring/summer/autumn/winter`） |
| `seasons` | 必须恰含四季；每季 `name`、`temperature_delta`、`rain_mult`、`evap_mult`、`growth_mult`、`berry_mult`、`wood_mult`、`fish_mult`、`sheep_mult`、`heating`、`spoilage_mult` |
| `climates` | 以群系/区域 theme 为键（`grassland/forest/wetland/hills/lake/alpine` 等；必须覆盖注册表全部群系与区域 theme）；`base_temp`、`rain_mm`、`evap_mm`、`water_capacity`、`soil`、`fertility`、`retention` |
| `hydrology` | `base_drain_per_day`、`neighbor_receive`、`moisture_relax_per_day`、`rain_index_scale`、`water_index_weight`、`rain_weight`、`water_prox_weight`、`retention_weight`、`moisture_floor`、`moisture_ceiling`、`initial_water_fraction`、`rain_variation`、`riparian_reach` |
| `soil` | `degradation_gain_per_day`、`degradation_recovery_per_day`、`degradation_cap`、`fertility_relax_per_day`、`fertility_recovery_per_day`、`soil_relax_per_day`、`base_fertility_mult`、`soil_degradation_loss`、`grazing_pressure_threshold` |
| `succession` | `stage_order`、`vegetation_targets`、`bare_to_grass_days`、`grass_to_shrub_days`、`shrub_to_forest_days`、`bare_to_grass/grass_to_shrub/shrub_to_forest` 条件对象 |
| `species` | `fish`、`sheep`（见 §2.1） |
| `food` | `initial_per_settlement`、`spoilage_per_day`、`heating_wood_per_person_per_day` |
| `carrying` | `per_tile_scale`、`soil_weight`、`fertility_weight`、`moisture_weight`、`vegetation_weight`、`degradation_loss` |

**阶段 id 与顺序（固定）**：`bare(0)`、`grassland(1)`、`shrubland(2)`、`forest(3)`、`wetland(4)`、`water(5)`、`alpine(6)`；数组顺序即索引。`wetland/water/alpine` 不在草地→灌→林演替链上。初始阶段映射：`water`/`lake`→water；`alpine`/`mountain`→alpine；`wetland`→wetland；`forest`→forest；`bush`→shrubland；其余→grassland。`ecology_tile_state().stage` 是 int，`stage_name` 是 id。

**物种 id 固定**：`fish`（`kind="fish"`）、`sheep`（`kind="livestock"`）。当前仅这两种被消费；校验器要求二者存在，额外 `species` 键会被忽略（§2.3）。

### 2.1 关键可调参数（原型值，待平衡；均来自 data）

| 对象 | 参数（当前值） |
| --- | --- |
| 鱼 | `yield_food 1.0`；`capacity_water 6.5`、`capacity_wetland 2.0`；`initial_fraction 0.45`；`growth_per_day 0.16`；`mortality_per_day 0.003`；`winter_mortality 0.010`；`drought_mortality 0.060`、`drought_threshold 0.22`；`min_harvest_stock 1.0` |
| 羊 | `yield_food 5.0`；`habitat_weights`（bare 0.0 / grassland 0.085 / shrubland 0.070 / forest 0.030 / wetland 0.020 / water 0.0 / alpine 0.0）；`initial_wild_fraction 0.24`；`initial_domestic_per_region 3.0`；`wild_growth_per_day 0.075`、`domestic_growth_per_day 0.055`；`wild_mortality_per_day 0.003`、`domestic_mortality_per_day 0.0018`；`winter_mortality 0.012`；`grazing_degradation_scale 0.010`；`wild_capacity_share 0.45`、`domestic_capacity_share 0.35`、`domestic_max_share 0.62`；`min_harvest_stock 1.0` |
| 食物 | `initial_per_settlement 8.0`；`spoilage_per_day 0.0025`；`heating_wood_per_person_per_day 0.020` |
| 承载 | `per_tile_scale 0.22`；四个权重 0.30/0.30/0.20/0.20；`degradation_loss 0.50` |
| 演替/土壤/水文 | 见 §3、§5 与 data 当前值；森林退化阈值 `0.72`、18 日为代码常量（不在 data） |

`domestic_max_share` 是**家畜存栏硬上限比例**：`raise` 的可用量 = `sheep_capacity × domestic_max_share − sheep_domestic`，`slaughter` 也按此上限；它不同于 `domestic_capacity_share`（家畜繁殖 logistic 目标 0.35），不能互相替代。调它只影响养殖/屠宰/工作选项与初始家畜上限，不改野生上限。

### 2.2 加载、访问器与校验

- 加载：`Content.ensure_loaded()` / `reload_all()` 读取 `data/ecology.json`；校验失败时 `ECOLOGY` 保持空，错误以 `ecology.json` 前缀进入 `Content.get_errors()`；P0 仍可运行，`enable_ecology()` 返回失败原因。`Sim.reload_content()` 同步镜像。
- 静态变量：`Content.ECOLOGY`、`Content.ECOLOGY_STAGE_ORDER`；`Sim.ECOLOGY`、`Sim.ECOLOGY_STAGE_ORDER`（镜像）。访问器：`Content.ecology_data()`、`ecology_season(id)`、`ecology_climate(biome_id)`、`ecology_stage_order()`（返回副本）、`ecology_species(id)`（未知 id 返回 `{}`）。
- 校验入口：`Content.validate_dataset("ecology", data)` → `{ok, errors, value}`；不修改当前已加载内容，供测试/工具使用。
- 规则摘要：`version==1`；calendar 必须恰为 100/25/固定四季顺序；seasons 恰含四季且字段齐全；climates 覆盖注册表全部群系与区域 theme（额外键允许）；比例/条件 0..1，速率非负；`moisture_floor ≤ moisture_ceiling`；`riparian_reach ≥ 1` 的整数；`stage_order` 固定 7 项、`vegetation_targets`/`habitat_weights` 覆盖全部阶段；fish/sheep 的 `kind` 正确且 `yield_food>0`；carrying 权重和 >0。

### 2.3 稳定 ID 与内容扩展

- 存档可见 ID：季节 `spring/summer/autumn/winter`；阶段 7 项；物种 `fish/sheep`；资源 `berries/wood/stone/iron/animal_food`；来源/去向/流量键（§4）；区域以 `region_order` 顺序落档。重命名/删除会破坏 v4 兼容，须走契约变更。
- 纯数据扩展：调参数、季节倍率、已有 id 的气候、演替阈值、栖息权重、物种参数——改 `data/ecology.json` 即可，不改代码，但受校验约束。
- **非纯数据扩展（当前限制，建议列入 P2 或单独契约）**：新增物种、新增演替阶段、新增资源/来源/去向/流量键、新增区域 theme。需同时改 `content_registry.gd`、`ecology.gd`、存档校验；额外 `species` 键被忽略。不要把“新增物种”当成本契约已支持的纯数据能力。

## 3. 日历、气候与水文（B2）

### 3.1 日历

- **72s = 1 游戏日**（`Cfg.CYCLE = DAY_LENGTH 42 + NIGHT_LENGTH 30`，`time.gd` 未改 `advance()`）；`TimeModule.DAYS_PER_YEAR=100`、`DAYS_PER_SEASON=25`；`Sim.DAYS_PER_YEAR/DAYS_PER_SEASON` 导出。第 1 天为春。
- `year = floor((day−1)/100)+1`；`day_of_year = (day−1)%100+1`；`season_index = floor((day_of_year−1)/25)`（0 春、1 夏、2 秋、3 冬）；`day_of_season = (day−1)%25+1`；`season_progress = (day_of_season−1 + clamp(tod/CYCLE,0,1))/25`。
- `TimeModule` 纯函数：`year_of(day)`、`day_of_year(day)`、`season_index(day)`、`season_id(day)`、`season_name(day)`、`day_of_season(day)`、`season_progress(day, tod)`。
- `sim.ecology_season_info()` → `{enabled, day, year, day_of_year, season_id, season_name, season_index, season_day, season_progress, days_per_year, days_per_season, cycle_seconds}`。生态未启用也返回日历（`enabled=false`），可供 Observer 时钟/季节条使用。

### 3.2 区域气候

- 每区取 `regions[r].theme` → `Content.ecology_climate(theme)`。`temperature_c = base_temp + season.temperature_delta`；`rain_mm = climate.rain_mm × season.rain_mult × rain_factor`；`evap_mm = climate.evap_mm × season.evap_mult × (0.80 + 0.20×clamp((temp+5)/35,0,1))`。
- `rain_factor`：每区每游戏日从 RNG 流 `"ecology"` 抽一次：`1 − rain_variation + rand×2×rain_variation`，夹在 0.4..1.6；`rain_variation` 夹在 0..0.45；`weather_day` 记最后抽取日。
- 区域字段（`ecology_region_state`）：`temperature_c`、`rain_mm`、`evap_mm`、`inflow_mm`、`outflow_mm`、`river_mm`、`water_stock`、`water_capacity`、`water_index`，以及区域均值 `soil/moisture/fertility/degradation/vegetation` 等（§5.2）。

### 3.3 区域水文

- 初始蓄水 = `water_capacity × initial_water_fraction(0.60)`。`water_capacity` 由主题 `climate.water_capacity` 按该区水域/湿地占比放大：`clamp(base × (1 + 0.30×water_frac + 0.20×wetland_frac), 10, 500)`（`_refresh_static_fields`）。
- 每日：`base_drain = water_stock × base_drain_per_day(0.06)`；`neighbor_receive(0.30)` 按邻区数均分给相邻区域形成 `inflow`；`net = rain − evap − base_drain + inflow`；`stock' = clamp(stock + net×dt_days, 0, capacity)`；超过容量部分计 `overflow` 并加入 `outflow`。
- `inflow_mm`=邻区流入；`outflow_mm`=`base_drain + overflow/dt_days`；`river_mm`=`inflow + base_drain + overflow`（区域径流/河网强度代理）；`water_index = stock/capacity`（0..1）。`*_mm` 为每游戏日的速率/强度。区域蓄水是**抽象区域水库**（与 rain/evap 同量纲），不是逐格水量；格尺度水分由 §3.4 推导。

### 3.4 土壤水分（格尺度）与河流表达

- 目标 `m* = water_index×0.30 + clamp(rain_mm/3.5,0,1.5)×0.30 + water_prox×0.35 + retention×0.15`；`temp<0` 时 ×0.82；夹在 `[0.08, 0.98]`。每 tick 以 `1 − exp(−moisture_relax_per_day×dt_days)` 向 `m*` 松弛；水域恒 1.0。
- `water_prox`：以 `terrain=="water"` 为源做 BFS，`riparian_reach=5` 步内 `1 − d/(reach+1)`，水域 1.0。`base_soil/base_fertility/retention/regrowth` 由 `biomes.json` 的 `ecology.{soil,fertility,water_retention,regrowth}` 覆盖；缺省用 `ecology.json` 的 climate 值（`regrowth` 缺省 1.0）。
- **河流/径流的解释（建议 reviewer 明确确认）**：P0 地形只有 `grass/forest/water/mountain`，世界生成没有河流地物；Eco 不新增河道/河流地形或流向网格。河流对生态的影响用“区域径流/出入流簿记（`river_mm`/`inflow_mm`/`outflow_mm`）+ 邻水格湿润（`water_prox`/riparian moisture）”表达；`disturb("flood")` 也只改状态/资源，不生成河流。若产品要求地图上可见河流，那是 P0/P1 worldgen/terrain 的另一项改动，超出 Eco 写范围。此为文档化解释，列 §10 待确认项。

## 4. 资源账本与守恒（C1）

### 4.1 资源与池（任一资源任一时刻只属于一个池）

| 资源 | 池 |
| --- | --- |
| `berries` | `Tile.berries`（浆果地块池；Pop 可直接采集/食用；无 held 池） |
| `wood` | `Tile.wood_left` + `Person.held_wood` + 所有 `Settlement.wood` |
| `stone` | `Tile.ore`（`ore_kind=="stone"`）+ `Person.held_stone` + 所有 `Settlement.stone` |
| `iron` | `Tile.ore`（`ore_kind=="iron"`）+ `Person.held_iron` + 所有 `Settlement.iron` |
| `animal_food` | 鱼（`×1.0`）+ 羊（野生+家畜，`×5.0`）的食物当量 + 各聚落食物账户 `food.by_settlement[sid]`；按食物当量计，是“活体+已收成”的统一池 |

- `RESOURCE_IDS=["berries","wood","stone","iron","animal_food"]`；`STOCK_RESOURCES=["berries","wood","stone","iron"]`（`_measure` 直接盘点地块/矿/携带/聚落字段）。`Sim.wood/stone/iron` 是转发到默认聚落的属性；F1 `Settlement` 没有 food 字段（§6.5）。
- **动物食物当量**：鱼 1 食物/尾、绵羊 5 食物/头（由 `yield_food` 决定）；种群与食物账户同属一个守恒池。捕猎/捕捞/屠宰是池间转移（flows）；自然繁殖与 `raise` 是 `births` 源；自然/旱寒/过密死亡是 `mortality` 汇；食用/腐败是 `consumption`/`spoilage` 汇。

### 4.2 守恒式与账本字段

`closing = initial + regeneration + births + external − consumption − heating − spoilage − mortality − disturbance − external`

- **sources**：`regeneration`（浆果/木材再生）、`births`（鱼/羊自然繁殖与 `raise` 增栏的食物当量）、`external`（神之手/外部净增）。
- **sinks**：`consumption`（未入账的总池减少；berries 直食、木材建造/未挂取暖、animal_food 食用等）、`heating`（木材）、`spoilage`（animal_food 腐败）、`mortality`（鱼/羊死亡，含过密/旱/寒）、`disturbance`（火/洪/旱损失、砍伐未入库、森林退化立木损失）、`external`（神之手/外部净减）。
- **flows（仅备忘，不进守恒式、不改 closing）**：`harvest`（地块浆果/木材减少；含 `logging` 入库部分）、`extracted`（石/铁地块减少）、`fishing`、`hunting`、`livestock`（动物→聚落食物的内部转移，按食物当量）；`raise` 不记 `fishing/hunting/livestock`。同一动作可能同时有 flow 与 sink（例：浆果被直接吃掉 → 区域 `harvest` 流量 + 总池 `consumption` 汇）。
- 校验：`residual = closing − (initial + Σsources − Σsinks)`；`check_ok = |residual| ≤ 0.0005`（`_update_ledger_checks`）；读档 `parse_state` 用 ≤0.001。账本字段：`initial, sources{}, sinks{}, flows{}, closing, residual, check_ok`。`ecology_accounts()` → `{enabled, resources{res: 账本+current_stock}, check_ok, errors, stocks{..., components}}`；`ecology_ledger_check()` → `{ok, errors, residuals{}}`。

### 4.3 tick 对账、外部输入与不重复计数

- 每次 `Ecology.tick` 开头 `_reconcile_tick`：比较 `expected.total` 与 `_measure()` 实际总池。`expected > actual`（未入账减少）：wood 先按 `food.pending_heating` 记 `sinks.heating`，余下记 `sinks.consumption`；其他资源记 `sinks.consumption`。`expected < actual`（未入账增加）：记 `sources.external`。随后 `expected := actual`。区域层：`max(0, expected.region − actual.region)` 记 `harvest`（berries/wood）或 `extracted`（stone/iron）流量，并累计 `harvest_*_total`；区域 `expected` 同步。**因此“地块被采走”记 flow；“总池真正减少”才记 sink；tile→held/settlement 的搬运不记 source/sink。**
- tick 自身或接口产生的变化（再生、出生、死亡、腐败、`disturb`、`work`、`external_end`）当场记 source/sink；其中再生/扰动/外部改动若涉及 `STOCK_RESOURCES`，会同时同步 `expected`（`animal_food` 不在 `expected`，靠逐笔记账），避免下一 tick 误判。`_finalize_tick` 把 `expected := actual` 并调用 `_align_ledger_closing`：若 `closing` 与实际 live 仍差 >0.0001，按差额记 `external` 并递增 `stats.unclassified_adjustments`（**安全网；正常应为 0，非 0 需排查**）。
- **已包装的外部入口**（`Sim` 门面）：`place_food_at_tile`（浆果净增，按实际差值记 external 源）、`paint_terrain_tiles`（清资源/可能截断默认聚落木库存；`refresh_terrain=true` 重建静态派生并按当前 terrain/群系同步该格演替阶段：水域→water、山地→alpine、森林→forest、湿地→wetland，避免“水面按森林计/新水域按草地计”）、`paint_ore_tiles`（石/铁净增）、`create_settlement`（初始木/石/铁记 external 源；**不**自动给新聚落食物账户充值）。模式：`Ecology.external_begin(self)` → 原操作 → `Ecology.external_end(self, cause, refresh_terrain)`。未来新增会直接增删池资源的钩子（法术、贸易、赠送、迁入等）应复用；`_external_before` 只有单槽，**不要嵌套**，并保证失败路径也成对结束。`external_begin/end` 只比较池总量；`refresh_terrain=true` 仅在地形改变时用。
- **未包装的直接池变化**（`STOCK_RESOURCES`）：下一次 reconcile 处理——增加记 `sources.external`；减少记 `sinks.consumption`（wood 优先 heating）。此路径的 external 归类不递增 `unclassified_adjustments`。`animal_food` 不参与该 reconcile 比较；若被未入账地直接改动，仅由 finalize 的 `_align_ledger_closing`（比较 live 的 `animal_food` 与 closing）兜底记 `external` 并递增 `unclassified_adjustments`。因此动物/食物账户必须经 `work`/`consume_food`/`disturb` 等接口修改。
- **不重复计数**：`berries` 地块池与 `animal_food` 食物账户分开，`ecology_food_available` 明确注明“浆果为地块直食”；`stock_summary` 的 `food` 来自 Eco 账户，不要再加 `Tile.berries`；`Sim.wood/stone/iron` 与默认聚落 `Settlement` 是同一份数据，不能相加两次；`accounts.stocks` 已汇总全部池与全部聚落，`current_stock` 只是同值展示。
- **木材与 F1 经济/建造的衔接**：砍伐使 tile→`held_wood`（reconcile 记 `flow harvest`，总池不变）；`Economy._deposit_held_wood` 把 `held_wood` 存入聚落（受 `settlement_wood_capacity` 限制；池间搬运，无账本项）；P0 建造（`_arrive_at_site`；P1 的 Farm 等新建筑若复用同一支付路径也计入）从 `p.held_wood + sim.wood`（默认聚落）支付，总池减少 → 下一 tick `sinks.consumption`；`Sim.wood` 就是默认聚落 `Settlement.wood` 的转发。`paint_terrain_tiles` 摧毁仓库导致容量下降时，多余 `sim.wood` 被截断并由 external 记账。非默认聚落库存增减也被 `_measure` 计入，但 P0 建造仍从默认聚落支付——多聚落建造/支付属 Pop D3 范围，Eco 只保证“不重不漏”。
- `ecology_stock_summary()` → `{settlements:{sid:{settlement_id,name,faction_id,region_id,wood,stone,iron,food}}, held:{wood,stone,iron}}`；按 sid 升序遍历**全部** `sim.settlements`；无食物账户的聚落 `food=0.0`；`held` 不含浆果/动物食物。

## 5. C2/C3 模型（土壤/水/肥力/承载/演替/扰动/恢复）

### 5.1 地块字段

- 存档字段（`ecology_state["tiles"]`，按 `y*cols+x` 行主序）：`stage`（int 0..6）、`transition`（0..1，演替/退化累计进度）、`moisture`、`soil`、`fertility`、`degradation`、`vegetation`（均 0..1）。
- 派生、**不入档**：`carrying`（格承载）、`static.{water_prox,retention,base_soil,base_fertility,regrowth}`、区域汇总（`carrying_capacity/fish_capacity/sheep_capacity/压力/均值` 等）；读档后重建。
- `ecology_tile_state(x,y)` → `{x,y,region_id,biome,stage,stage_name,moisture,soil,fertility,degradation,vegetation,transition,carrying,water_prox,retention}`；未启用/越界 → `{}`。
- 初始：`stage` 按 §2 映射；`soil=base_soil×hash(0.88..1.12)`、`fertility=base_fertility×hash(0.88..1.12)`、`degradation=0`、`transition=0`；非水域 `moisture=m*`、`vegetation=target(stage)×hash(0.84..1.16)`；水域 soil/fertility/vegetation=0。hash 由 `world_seed/x/y/region` 确定性生成，无全局随机。
- 占用格同步：建筑完工清地（`Pop._complete_site` 把森林/灌丛/湿地改为草地并清资源）后，下一 tick 把被房屋/建筑/工地占用的旧 forest/shrubland/wetland 阶段纠正为 grassland（演替暂停），避免承载/羊栖息地/地图模式仍按旧植被计。Pop 清地资源当前没有 Eco 钩子（见 docs/18 §10 HIGH）；已提供 `ecology_note_building_clearing(region_idx, wood_removed, berries_removed)`，Pop 接入后可将清地损失记 `disturbance` 而非 `harvest+consumption`，避免抬高 `harvest_pressure` 与过采退化归因。

### 5.2 区域汇总与承载

- 区域均值 `soil/moisture/fertility/degradation/vegetation` 只对**非 water、非 alpine** 的 `land_tiles` 求平均；`water_tiles`、`wetland_tiles` 单列。`population`=当前在该区的存活个体数；`pressure = population / max(1, carrying_capacity)`；`human_pressure` 同 pressure。
- 格承载：`carrying = (0.30×soil + 0.30×fertility + 0.20×moisture + 0.20×vegetation) × per_tile_scale(0.22) × max(0, 1 − 0.50×degradation)`（水域/高山为 0；权重读 `carrying` 配置）；区域 `carrying_capacity = Σ carrying`。
- 相关压力：`harvest_pressure = max(浆果日采集量 / max(1, Σberry_cap×0.35), 木材日采集量 / max(1, Σwood_cap×0.12))`；`grazing_pressure = (sheep_wild+sheep_domestic) / max(1, sheep_capacity)`；`sheep_capacity = Σ(habitat_weights[stage]×vegetation)`；`fish_capacity = (water_tiles×6.5 + wetland_tiles×2.0) × (0.70 + 0.30×water_index)`。`ecology_region_state` 暴露 `carrying_capacity, pressure, harvest_pressure, human_pressure, grazing_pressure, sheep_capacity, fish_capacity, land_tiles, water_tiles, wetland_tiles` 等。

### 5.3 过采、退化与恢复

- 每 tick 按区域：`gain = degradation_gain_per_day×[max(0,harvest_pressure−1) + max(0,human_pressure−1)] + grazing_degradation_scale×max(0,grazing_pressure−grazing_pressure_threshold)`；当 `harvest_pressure<0.85 且 human_pressure<1 且 grazing_pressure<threshold` 时 `recovery=degradation_recovery_per_day`；`Δ=(gain−recovery)×dt_days`，逐格乘 `local_factor = 0.75 + 0.5×max(0,1−moisture)` 后 `clamp(0,1)`（高山不施加；水域恒 0）。
- 退化后果：降低 `vegetation` 目标（×`1−0.25×deg`）、`fertility` 目标（×`1−0.55×deg`）、`soil` 目标（×`1−0.35×deg`）、再生 `site_factor`（×`1−0.55×deg`）、承载（×`1−0.50×deg`），并影响演替条件；人类压力（人口/承载）也进入退化。
- 恢复：退化可下降；`vegetation` 向阶段目标（含水分/肥力/退化修正）以 0.15/日松弛；`fertility` 向 `base_fertility×base_fertility_mult×(1−0.55×deg)×(0.70+0.30×soil)×(0.80+0.20×min(m/0.6,1))` 恢复（0.04/日）或回落（0.06/日）；`soil` 向 `base_soil×(1−0.35×deg)×(0.75+0.25×vegetation)` 以 0.03/日松弛。
- **`restore()`（休耕/造林/恢复）**：跳过有房屋/结构/工地的格；`bare/grassland/shrubland` 的 `transition += effort×0.18`（clamp 1）、`degradation −= 0.01×effort`、`bare` 立即置 `grassland`；`forest` 只降退化；`effort` 限 0.05..10；**不凭空生成资源**，草/灌阶段跳转仍需下一 tick 满足条件（否则进度回落）。
- 退化上限：代码按 `soil.degradation_cap(0.85)` 截断（tick、火灾/洪水/砍伐的退化增量均受此上限约束）。

### 5.4 演替（自然）

| 转移 | 条件（同时满足；格上有房屋/建筑/工地时暂停） | 进度 | 完成效果 |
| --- | --- | --- | --- |
| bare→grassland | moisture≥0.22、fertility≥0.12、degradation≤0.65 | 8 日 | stage=grassland、terrain=grass |
| grassland→shrubland | moisture≥0.34、fertility≥0.32、degradation≤0.40、vegetation≥0.40 | 14 日 | stage=shrubland、bush=true、berry_cap≥1 |
| shrubland→forest | moisture≥0.42、fertility≥0.45、degradation≤0.25、vegetation≥0.58 | 28 日 | stage=forest、terrain=forest、wood_cap≥4（`WOOD_PER_TREE`）、bush=false |
| forest→shrubland（退化） | degradation≥0.72（且无建筑/工地） | 18 日 | stage=shrubland、terrain=grass、清空 wood_left/wood_cap/wood_regrow、bush=true、berry_cap≥1；若有立木损失，记 `sinks.disturbance`、`stats.forest_decline`、cause `forest_decline` |

- 进度每 tick 加 `dt_days/对应天数`；bare/grass/shrub 条件不满足时以一半速度回落，forest 退化回落为全速；达到 1 后按表跳转。`bare_to_grass` 的 `min_vegetation` 可省略（默认 0）。`wetland/water/alpine` 不参与草地→灌→林链。
- 再生：浆果 `berry_cap>0 且 berries<berry_cap` 时 `regrow += dt×site_factor×growth_mult×berry_mult`，`regrow ≥ sim.berry_regrow_time()`（默认 24 秒）时按 `floor(regrow/阈值)` 增加并记 `sources.regeneration`；木材同理（`wood_cap`、`WOOD_REGROW_TIME=22s`、`wood_mult`，且 `stage==forest` 或 `terrain==forest`）。`site_factor = clamp(m/0.45,0,1.2)×clamp(fert/0.50,0,1.2)×(1−0.55×deg)×regrowth`。

### 5.5 最小扰动（C3）

仅通过 `sim.ecology_disturb(kind, region_idx=0, severity=0.5, settlement_id=-1)`（或 `Ecology.disturb`）**显式**触发；P1 不做自动灾害事件系统/天气事件。`kind ∈ fire/flood/drought/logging`；`severity` 夹 0.05..1；逐格 `Hashing.hash01(x,y,salt)` 确定性掷值（salt 含 `world_seed/tick_count/region`），同种子同 tick 可复现。效果（`s=severity`；损失均入账）：

- `fire`：跳过 water/alpine；命中概率 `0.30+0.55s`；清空该格 berries/wood_left 及其 cap/regrow、bush=false，森林 terrain→grass、stage→bare、transition=0；fertility×(1−0.25s)、soil×(1−0.15s)、vegetation×(1−0.65s)、degradation+0.22s。损失记 `sinks.disturbance`。
- `flood`：跳过 water；命中概率 `0.25+0.55s`；moisture+0.30s、fertility×(1−0.18s)、soil×(1−0.12s)、vegetation×(1−0.30s)、degradation+0.10s；浆果减 `ceil(30%×s)`；森林且 s≥0.5 时清空 berries/wood 并 stage→grassland、terrain=grass；灌丛且 s≥0.7 时 stage→grassland。损失记 `sinks.disturbance`。
- `drought`：跳过 water；moisture×(1−0.55s)、vegetation×(1−0.22s)、transition×(1−0.35s)；浆果减 `ceil(25%×s)`；无木材损失。损失记 `sinks.disturbance`。
- `logging`：对本区森林中 `wood_left>0` 的格，砍伐总量 `ceil(本区森林 wood_left 总和×s)`，按扫描顺序扣减；`wood` 先记 `flows.harvest`，可入库到 `settlement.wood` 的部分（受木容量限制）入聚落，未入库部分记 `sinks.disturbance`；被砍格 `degradation+0.045s`、`vegetation×(1−0.08s)`、`transition=0`。`settlement_id<0` 用默认聚落；聚落不存在时全部按 disturbance 损失。
- `fire/flood/drought` 只在格尺度改状态与资源，不蔓延、不改地形（除上述 forest→grass）；`flood` 不生成水域或河流。
- **不永久废档**：water/alpine 固定、wetland 不在自然演替链上；bare/grass/shrub/forest 可经演替/恢复回到草地/灌/林；退化 0..1 且可下降；森林退化只退到灌丛（次生演替），立木损失入账；被火/洪清零的 `berry_cap/wood_cap` 会在后续演替中恢复（灌丛补 berry_cap≥1、森林补 wood_cap≥4）。`restore()` 提供额外恢复途径。

## 6. C4 模型与接口（鱼/羊/食物/工作）

### 6.1 鱼（fish）

- 每区一种群 `ec.species.fish.regions[r]`（同步 `regions[r].fish`）；容量见 §5.2；初始 `capacity×initial_fraction(0.45)`。
- 每 tick（`dt_days`）：`births = pop×growth_per_day×season.fish_mult×max(0,1−pop/cap)×dt_days`；`deaths`=`pop×mortality_per_day×dt_days` + 冬季 `winter_mortality` + `water_index<drought_threshold` 时 `drought_mortality×(1−wi/th)×pop×dt_days` + `wi≤0.05` 时额外 25%/日 + 超容量部分按 `min(1,0.25×dt_days)` 死亡；结果非负。`births×yield_food`（当前 1.0）记 `sources.births`，`deaths×yield_food` 记 `sinks.mortality`。
- 迁徙：`wi<0.30` 时 `move=pop×0.15×(1−wi/0.30)`；`pop>cap` 时取 `max(move,pop−cap)`；总迁徙 ≤ `pop×0.12`，迁往邻区中 `water_index` 最高者；只做区际总量转移，不计账本，`stats.migrated_fish` 累计。

### 6.2 羊（sheep，野生+家畜）

- 每区 `sheep.wild[r]`、`sheep.domestic[r]`（同步 `regions[r].sheep_wild/sheep_domestic/sheep_total`）。初始 `wild=sheep_capacity×initial_wild_fraction(0.24)`；`domestic=min(initial_domestic_per_region(3.0), sheep_capacity×domestic_max_share(0.62))`。
- 繁殖：`wild_births = wild×wild_growth_per_day×season.sheep_mult×max(0,1−wild/(cap×wild_capacity_share))×dt_days`；家畜用 `domestic_growth_per_day` 与 `domestic_capacity_share` 同理。死亡：基础 `wild/domestic_mortality_per_day` + 冬季 `winter_mortality`；若总头数超 `sheep_capacity`，超出部分按 `min(1,0.22×dt_days)` 额外死亡，按野/家比例分摊；容量≤0.01 时全灭。繁殖/死亡按 `yield_food`（当前 5.0 食物/头）记 `births` 源/`mortality` 汇。`grazing_pressure` 与 `grazing_degradation_scale` 进入 §5.3 退化。
- 迁徙：仅野生；`grazing_pressure>0.95` 时 `move=wild×0.08×min(1,graz−0.95)`，≤`wild×0.10`，迁往邻区中 `(wild+domestic)/cap` 最低者；不计账本，`stats.migrated_sheep` 累计。家畜不自动迁徙。

### 6.3 工作/食物接口（Eco 不驱动个体）

- `ecology_work_options(settlement_id=-1)` → 数组，每项 `{work_type, region_id, available, feasible, yield_per_unit, reason}`；`work_type ∈ hunt/fish/raise/slaughter`。`available`：hunt=野生羊数、fish=鱼数、raise=`max(0, sheep_capacity×domestic_max_share−sheep_domestic)`、slaughter=家畜数；`feasible`：hunt/fish/slaughter 的 available ≥ 对应 `min_harvest_stock(1.0)`，raise 的 available ≥ 1.0；否则 `reason` 为中文原因。默认聚落 id 为 `sim.default_settlement_id`（1）。
- `ecology_work(settlement_id, work_type, region_idx=-1, effort=1.0)`：`effort` 是**目标头/尾数，不是秒数**；`heads = min(floor(effort), floor(available))`（raise 用家畜上限余量）。成功 → `{ok:true, reason:"", work_type, region_id, heads, yield, food_stock}`，`yield = heads×yield_food`（食物当量）。失败 → `{ok:false, reason, work_type, ...}` 且**不产生任何状态变化**（含不创建 food 账户；先校验/先算 heads，再写状态）。`hunt`：野生羊−heads、聚落食物 + `heads×yield_food`（当前 5）、`flows.hunting`；`fish`：鱼−heads、食物 + `heads×yield_food`（当前 1）、`flows.fishing`；`slaughter`：家畜−heads、食物 + `heads×yield_food`、`flows.livestock`；`raise`：家畜+heads、`sources.births + heads×yield_food`，**不增加聚落食物**，返回的 `yield` 只是新增家畜的食物当量（`food_stock` 不变）。成功记 cause `work_<type>` 与 `stats` 计数；**成功路径才确保该聚落 food 账户存在（raise 建 0.0；hunt/fish/slaughter 建并入账）**。
- **区域解析**：`region_idx>=0` 须为合法索引且该区存在该聚落成员，否则失败。`region_idx<0` 且 `settlement.region_id>=0` → 仅当该区有该聚落成员时固定用该区（不保证有资源，调用方应先看 options）；`settlement.region_id==-1`（多区聚落）→ 在“该工作可用量≥1 且有成员的区域”中选**成员最多**者，否则回退到成员最多区域；无成员则失败。绑定单区但该区无成员的聚落 `work_options=[]` 且 `work` 失败；绑定单区的聚落可能因该区无鱼/羊而让 `work` 失败，属预期。
- 食物账户生命周期（E-R2-1 修复后）：**只读 API 不写状态**；账户不存在时 `ecology_food_stock(sid=-1)` 返回 `0.0`、`ecology_food_available(sid=-1)` 返回 `food_stock=0.0`，且**不会创建 `food.by_settlement[sid]` 键**。`ecology_food_stock(sid=-1)` → 该聚落动物食物库存（float；`-1` 用默认聚落）；`ecology_food_available(sid=-1)` → `{settlement_id, food_stock, berries_on_tiles, note}`（`berries_on_tiles` 为全图 `total_berries`，仅提示；浆果仍由 Pop 从地块直食）。`ecology_consume_food(sid=-1, amount=1.0)` → `{ok, consumed, remaining, reason?}`：`consumed=min(stock, amount)`，`amount` 必须>0；库存不足时尽量消耗并 `ok:true`（stock=0 时 `ok:false`）；失败（负/零 amount、无库存）**不创建/不修改账户**；成功才扣减并记 `sinks.consumption` 与 cause `food_consumed`。
- 账户创建规则：`attach` 时已存在的聚落账户初始 `initial_per_settlement=8.0`；**经 `Sim.create_settlement` 成功新建的聚落由 Eco wrapper 显式建 `0.0` 账户**（不改账本/食物总量）；绕过 wrapper 直接 `FactionModule.create_settlement` 或旧 v4 档中缺失账户的聚落，只读返回 0 且保持缺键，直到**第一次成功写入**（成功 `ecology_work`（含 raise 建 0.0）或新建路径）才创建。每 tick 按 `spoilage_per_day×season.spoilage_mult×dt_days` 对已有库存腐败，记 `sinks.spoilage`（不创建新账户）。
- 取暖（可选，Pop/D3 用）：`ecology_heating_demand(region_idx=-1, settlement_id=-1)` 返回**每游戏日**需求 = 人数×`heating_wood_per_person_per_day(0.020)`×`season.heating`（人数按区域或聚落实际成员统计）；`ecology_consume_heating(sid=-1)` 从聚落木库存扣 `ceil(demand)` 整数木材，记 `food.pending_heating` 与 `stats.heating_wood_total`，下一次 reconcile 把对应木材减少拆成 `sinks.heating`（不足则余下记 consumption）。**Eco 不节流调用频率**：同一游戏日重复调用会重复扣木材，建议 Pop 每游戏日至多调用一次（待确认）；不调用则全部木材减少归 consumption。
- 边界：fish 稀少/区域耗尽/无动物时 options 为空或 `feasible=false`，`work` 失败且不改库存/不建账户；`effort` 很大时受现存量/上限约束，结果非负（测试覆盖）。

### 6.4 D3/Pop 集成建议（待 Pop 确认）

- Eco 不决定谁工作、何时工作、工作多久、是否进食、吃什么、何时取暖；不移动个体，不持有任务/职业/预留。建议 Pop/D3：D3 用 `ecology_work_options(sid)` 找可做工作 → 绑定工人/行程/工时 → 完成时调用 `ecology_work(sid, type, region, effort=计划头数)`；`options` 是快照，`work` 会重新校验，失败无副作用，Pop 应重新规划。`work` 不接收 person_id，一个工人一次调用由 Pop 自行对应；无预留机制，先到先得（单线程顺序调用）。
- D1/D3 给居民进食动物食物时调用 `ecology_consume_food(sid, 期望份数)`，按返回的 `consumed` 折抵饥饿；浆果仍按 P0 的地块直食逻辑（不进入 Eco 食物账户）。取暖由 Pop 按季节调用 `ecology_consume_heating`（频率待确认）。若 Pop 需要按人/按工作点的库存或预留，需在 D3 层实现或另行扩展契约；当前 Eco 不提供 per-person 食物/工作预留。

### 6.5 F1 与 Observer

- `Settlement` 只有 `wood/stone/iron`，**没有 food 字段**；本分支不改 F1 语义。聚落食物是 Eco 的 `food.by_settlement[sid]`，通过 `ecology_food_stock`/`ecology_food_available`/`ecology_stock_summary` 读取；若 Pop/Observer 需要 `Settlement.food`，属 F1 字段语义变更，须 Lead 决策（Eco 不建议改；§10）。
- Observer 只读 Eco 门面（§7）；不要直接依赖 `sim.ecology_state` 内部结构（含 `stats`、`expected`、区域派生字段）。H2 用 `ecology_map_data`；H3 用 `ecology_region_state`/`ecology_accounts`/`ecology_ledger_check`/`ecology_causes` 等。

## 7. 只读 API 清单与 H2/H3 用法

> 以下为 `scripts/sim.gd` 的精确门面名；返回结构按实现。未启用时只读 API 安全返回空/0/`check_ok=true`。Observer 不应调用写接口；Pop/D3 与调试/测试才调用 §7.2。

### 7.1 只读

| Sim 门面 | 返回 |
| --- | --- |
| `is_ecology_enabled()` | bool |
| `ecology_season_info()` | 日历/季节字典，含 `enabled`；未启用也返回日历 |
| `ecology_region_state(region_idx=-1)` | 区域字典（§3.2/§5.2）；`-1`→区域 0；非法/未启用→`{}` |
| `ecology_tile_state(x, y)` | 格字典（§5.1）；越界/未启用→`{}` |
| `ecology_accounts()` | `{enabled, resources, check_ok, errors, stocks}`（§4.2）；未启用 `{enabled:false, resources:{}, check_ok:true, errors:[]}` |
| `ecology_resource_account(resource_id)` | 单资源账本（含 `current_stock`）；未启用/未知→`{}` |
| `ecology_ledger_check()` | `{ok, errors, residuals{berries,wood,stone,iron,animal_food}}`；未启用 `ok:true`、残差 0 |
| `ecology_stock_summary()` | §4.3；未启用→`{}` |
| `ecology_species_summary()` | `fish:{name,kind,total,capacity,regions:[{region_id,population,capacity}]}`；`sheep:{name,kind,total_wild,total_domestic,capacity,regions:[{region_id,wild,domestic,capacity}]}`；未启用→`{}` |
| `ecology_causes(limit=20)` | 最近 cause 数组（新→旧，最多 60；`limit` 至少 1）；未启用→`[]` |
| `ecology_stats()` | 累计统计快照（捕捞/捕猎/屠宰/养殖、迁徙、扰动、外部事件、未分类调整、季节切换等）；未启用→`{}` |
| `ecology_carrying_capacity(region_idx=-1)` | float；`-1` 为 6 区总和；未启用→0.0 |
| `ecology_pressure(region_idx=-1)` | float；`-1` 为总人口/总承载；未启用→0.0 |
| `ecology_map_data(kind)` | 行主序数组，长度 `cols×rows`；`kind ∈ moisture/soil/fertility/degradation/vegetation/carrying/stage/fish/sheep`；非法 kind 或未启用→`[]` |
| `ecology_food_stock(settlement_id=-1)` | float；**只读**，账户不存在返回 0.0 且不创建键；未启用→0.0 |
| `ecology_food_available(settlement_id=-1)` | §6.3；**只读**，不创建账户；未启用→`{}` |
| `ecology_heating_demand(region_idx=-1, settlement_id=-1)` | 每日需求 float；未启用→0.0 |
| `ecology_work_options(settlement_id=-1)` | §6.3；未启用/聚落不存在→`[]` |

### 7.2 动作门面（非只读；Observer 不调用）

| Sim 门面 | 返回 |
| --- | --- |
| `enable_ecology(options={})` | `{ok, already?, reason, tick_hz?}`；仅大世界；`options.ecology_hz`/`tick_hz` 可设频率 |
| `ecology_work(settlement_id, work_type, region_idx=-1, effort=1.0)` | §6.3 |
| `ecology_consume_food(settlement_id=-1, amount=1.0)` | §6.3 |
| `ecology_consume_heating(settlement_id=-1)` | `{ok, consumed, demand, remaining, reason}` |
| `ecology_disturb(kind, region_idx=0, severity=0.5, settlement_id=-1)` | `{ok, kind, region_id, severity, berries_lost, wood_lost, wood_deposited}` 或 `{ok:false, reason}` |
| `ecology_restore(region_idx=0, effort=1.0)` | `{ok, region_id, touched, advanced, effort}` 或 `{ok:false, reason}` |
| `ecology_note_building_clearing(region_idx, wood_removed, berries_removed)` | `void`；供 Pop 在建筑完工清地时调用，把清地立木/浆果按 `disturbance` 入账并同步 `expected`（当前 Pop 尚未接线，见 docs/18 §10） |

- 另：`Sim.ecology_enabled` / `Sim.ecology_state` 是字段级状态；第三方请只走门面（是否冻结为私有由 Lead/Integration 定）。`Sim.ECOLOGY` / `Sim.ECOLOGY_STAGE_ORDER` 为只读镜像。
- `ecology_map_data` 细节：`moisture/soil/fertility/degradation/vegetation` 为 float 0..1；`carrying` 为 float；`stage` 为 int 0..6（用 `Content.ECOLOGY_STAGE_ORDER` 或 `Sim.ECOLOGY_STAGE_ORDER` 取 id）；`fish`/`sheep` 是**区域级**数值按格复制（同区同值；`sheep`=野生+家畜），不是逐格密度；行主序（y 外层、x 内层），长度不匹配返回 `[]`。
- H2 建议：按需拉取并在生态 tick/低频缓存，不要在 60 FPS 每帧调用整图数组；`stage` 用阶段色，`fish/sheep` 做区域着色或区域数值叠加；`carrying` 与 `pressure` 解释见 §5.2。
- H3 建议：区域面板读 `ecology_region_state` + `ecology_carrying_capacity`/`ecology_pressure`；资源账本读 `ecology_accounts`/`ecology_resource_account`/`ecology_ledger_check`；动物读 `ecology_species_summary`；聚落库存/食物读 `ecology_stock_summary`；因果读 `ecology_causes(limit)`；累计指标读 `ecology_stats()`。cause 结构：`{kind, text, day, year, day_of_year, season_id, region_id, tick, data?}`；`kind` 例：`attach, external, heating, restore, work_hunt/work_fish/work_raise/work_slaughter, disturb_fire/flood/drought/logging, succession, forest_decline, season, food_consumed`。
- `stats`（如 `unclassified_adjustments`、`external_events`、`fish_caught`、`sheep_hunted`、`migrated_*`）随 v4 入档；`ecology_stats()` 返回副本，不暴露内部可变引用。`stats` 与 `causes` 的数字在 v4 文件读回后为 float（统一数值归一化），消费方按数字处理，勿依赖 int 类型。
- 未启用安全返回：`ecology_region_state/tile_state/stock_summary/species_summary/food_available`→`{}`；`ecology_map_data`/`ecology_work_options`/`ecology_causes`→`[]`；`ecology_accounts`→`{enabled:false, resources:{}, check_ok:true, errors:[]}`；`ecology_ledger_check`→`ok:true`、残差 0；`carrying/pressure/food_stock/heating_demand`→0.0；`is_ecology_enabled()`→false。`ecology_region_state(-1)` 返回**区域 0**，不是全局汇总。`ecology_stock_summary` 只含当前 `sim.settlements` 的全部聚落（无默认回退）。

## 8. Tick、调度与性能

- 启用后由 `ecology.core` 唯一驱动：`sim._install_ecology_systems()` 注册 `ecology.core`，`hz = world_config["ecology_hz"]`；实现上 `<0.05` 一律夹为 `0.05`（**0 不是连续/30Hz**，尽管 `configure_big_world` 的注释如此写；以代码为准，建议修注释/确认）；默认 `1.0Hz`；order **15**（晚于 `core.time` order 10，早于 `core.knowledge` 40、`core.research` 50、区域人口 210+、`region.dispatch` 300）。`_eco_step(dt)` → `Ecology.tick(sim, dt)`，`dt` 为秒，`dt_days=dt/72`。
- 生态启用时 `_set_core_regrowth` 注销 `core.berries`/`core.wood` 且不再注册；`Sim.regrow_berries/regrow_wood` 在生态 active 时直接 no-op。**不存在旧再生 + Eco 再生双算**；legacy 与未启用的大世界仍走原 `core.berries/core.wood`。
- 系统数：legacy 6；默认大世界 12（含 `core.berries/core.wood`）；生态大世界 11（`core.berries/core.wood` 被 `ecology.core` 取代）。`system_count()`/`has_system()` 可用于状态断言。
- tick 顺序（`Ecology.tick`）：`_reconcile_tick`（上一步到本步的 Pop/外部池变化归类）→ 天气/水文 → 人口/压力 → 地块（水分/退化/演替/土壤肥力/植被/承载/再生）→ 区域汇总（承载/物种容量/压力）→ 物种（鱼/羊繁殖/死亡/迁徙）→ 食物腐败 → `_finalize_tick`（expected 对齐、closing 安全网、账本校验）→ 季节切换 cause/日志。因此生态 tick 看到的是**上一次生态 tick 以来**的采集/食用/建造变化。
- RNG/确定性：天气用命名流 `"ecology"`（每区每日一次 `randf`）；`"animals"` 已在 `attach` 预创建并随档保存，当前物种为确定性公式、**未使用** `"animals"`（为后续物种随机预留）；地块初始化/火灾/洪水掷值用 `Hashing.hash01(x,y,seed)`，不用全局 RNG。同种子、同配置、同操作序列（含相同 `ecology_hz` 与 tick 调度）→ 同结果；改 `ecology_hz` 会改变 `dt_days` 与对账时点，结果不同属预期。`test_ecology.gd` 覆盖同种子一致、不同种子不同、v4 读档后续跑一致。
- 性能/预算：每 tick 为全图 O(8640) 多次扫描（measure/reconcile、tile 更新、区域汇总、再生；map 请求另计），tick 内无逐格随机抽取（火/洪的逐格掷值只在显式 `disturb` 时）；调度不在 30Hz 热路径；默认 1Hz。基准/长跑命令见 `tests/bench_ecology.gd`（500 人/6 区/5Hz + 生态 1Hz，可调 `--seconds/--population/--seed/--hz/--ecology`）与 `tests/longrun_ecology.gd`（200 日=2 游戏年，可调 `--days/--population/--seed/--hz/--ecology`）；具体数值（mean/p50/p95/max、内存、长跑结果、是否满足 mean≤8ms 暂定预算）见 docs/18，本文不写数字。降级顺序遵守 docs/11/docs/13：先降生态 tick/地图细节，不聚合/不删个体。

## 9. 存档 v4（Eco 部分；I3 由 Integration 决定）

### 9.1 版本与接受条件

- `Save.VERSION` 保持 3；`Save.ECOLOGY_VERSION=4`；`LEGACY_VERSION=1`、`BIG_VERSION=2`。`build_document`：生态 active → v4；否则按原规则 v1/v2/v3（v3=F1 扩展状态；v4 同时写 F1 归属字段与 `factions/settlements`）。
- **v4 读档条件**：`format` 正确；`version==4`；`mode=="big"`；含 `factions/settlements`（数组且含默认 id）；`content_schema == Content.SCHEMA_VERSION(1)`；TOP_KEYS 与大世界键（`mode/world_seed/world_config/biomes`）齐全；`ecology` 必须是对象且通过 `Ecology.parse_state`；`world_config` 归一化后 `ecology=true` 再由 `apply_state` 挂载。校验失败返回 `{ok:false, reason}`；`Ecology.parse_state` 先于 world/time/factions 解析，坏档不进入状态替换；坏档不污染由测试断言（见下）。
- 版本拒绝：`version>4` → “存档版本 N 高于当前支持的 4，无法读取。”（v5 被拒且含“高于”）。v4 缺 `ecology` → “存档版本 4 高于当前非生态支持的 3，且缺少 ecology 字段，无法读取。”（**保留“高于”文案以兼容 P0 测试**；如要改文案由 Integration 统一）；v4 非 big → “v4 生态存档必须为 big 模式。”；缺 factions/settlements 等按原 v3 规则拒绝。
- **v4 载荷**（`Ecology.export_state`）：`enabled:true`、`tick_count`、`region_order`、`tiles{moisture,soil,fertility,degradation,vegetation,transition,stage}`、`regions[6]{key,water_stock,water_capacity,weather_day,rain_factor,harvest_berries_total,harvest_wood_total}`、`species{fish.regions[], sheep.wild[], sheep.domestic[]}`、`food{by_settlement{"sid":float}, pending_heating}`、`expected{total{4}, region{4×6}}`、`ledger{5 资源}`、`causes[]`、`stats{}`。`static.*`、`carrying`、区域汇总/压力/鱼羊容量等派生字段**不入档**（`water_capacity` 入档），读档后重建（`apply_state` → `_refresh_static_fields`、`_update_hydrology`、`_recompute_region_aggregates` 等）。
- **`expected` 与 `pending_heating` 入档**：支持**在生态 tick 之间存档**。读档后下一 tick 的 `_reconcile_tick` 仍以存档时的 `expected` 为基线，正确归类“存档后、下一 tick 前”Pop/外部造成的池变化，不会误记为采集/丢失；`test_ecology.gd` 覆盖任意时刻内存 round-trip 与文件 round-trip 后继续模拟一致。
- 精度/类型：文件沿用 P0 的 `$float/$int/$vec2i` 包装；`causes`/`stats` 的数字入库统一为 float（`_json_num_normalize`），消费方按数字而非严格 int 处理；`tick_count` 为 int。`region_order` 读档时以注册表顺序重写（不取存档值）；`regions[].key` 校验固定顺序。
- `parse_state` 校验摘要：`enabled==true`；`regions` 恰 6 且 key 顺序正确；6 个 float 地块数组与 `stage` 长度 = `Cfg.COLS*3 * Cfg.ROWS*2 = 8640`，值 0..1（transition 允许至 1.5）；`stage` 为合法索引；鱼/羊数组长度 6 且非负；`food.by_settlement` 非负；`expected` 非负且区域数组长度 6；`ledger` 5 资源字段齐全、来源/去向/流量键齐全、守恒（≤0.001）；`stats` 仅保留数字/字符串，`causes` 保留对象并截断至 60；失败汇总为“ecology 字段校验失败：…”。
- **失败不污染**：`test_ecology.gd` 对“v4 缺 ecology / v5 / 地块长度 / 非法 stage / 账本不守恒 / 负食物库存”断言拒绝且当前 sim 签名不变；`load_from_save_dict` 失败不改状态。
- **RNG 校验顺序**：读档先校验/恢复 RNG（`_rngs.from_dict`），成功后才 `_prepare_mode_for_load` 切换模式/清生态/注册系统；损坏 RNG 的 v4 不会在失败前把当前 sim 切到半生态状态（测试覆盖）。
- **读档不重抽天气**：`apply_state` 以 `roll_weather=false` 重建水文/气候派生，保留存档的 `weather_day/rain_factor` 与 RNG 状态；下一次生态 tick 才按新一天抽取天气。因此 tick 间（含已跨日但生态 tick 未到）读档的即时签名与续跑结果均与未读档一致（测试覆盖 0.2Hz/63.5s 日界存档）。
- **旧档游离标记**：非 v4 旧档的 `world_config.ecology=true` 在读档时被强制置为 `false`（保留键，避免改变 P0 大世界存档签名）并走非生态系统；不会出现“已注册 ecology.core 但无 ecology 状态”的半启用（测试覆盖 v3 带 ecology 标记的边界）。

### 9.2 旧档（v1/v2/v3）与 I3 请求

- 当前行为：把 v1/v2/v3 读入一个**已启用生态**的 Sim 时，`_prepare_mode_for_load` 会 `Ecology.clear(self)`；v1 → legacy 6 系统、写回 v1；v2 → big 12 系统（含 `core.berries/core.wood`）、写回 v2；v3 → big + F1 扩展、写回 v3；均**关闭生态、不写 `ecology`**、继续可模拟。`test_ecology.gd` 显式覆盖 v1 legacy、v2 big、v3 big+F1 扩展旧档读入并继续模拟。
- Eco 对 I3 的请求（实现待 Integration 决定，不在本分支）：
  1. **v1–v3→v4 迁移策略**：建议 v1 保持 legacy（v1）不迁移；v2/v3 大世界若需升 v4，需在读完旧世界后显式初始化生态（`Ecology.attach(sim)` 可基于当前世界/库存建立期初账本、物种、土壤等，或由 I3 设计快照转换）并继续写 v4。`attach()` 会新开账本（期初=当时实际库存）并给现有聚落 8 食物，这不是“历史迁移”，应让用户可见/I3 确认。
  2. **自动启用策略**：默认大世界读旧档是否自动启用生态？**当前：否**（保持 P0 行为/v2/v3）。若改为自动启用，需定义触发条件（读档即启用？首次进入时提示？仅 v3？）、存档版本升级时点、对旧测试的兼容，以及 `enable_ecology()`/`world_config` 的一致性；Eco 建议默认不自动启用，由 H1/入口显式选择，避免静默改 P0 行为。
  3. v4 迁移的 `content_schema` 仍为 1，不随存档版本递增；内容 ID 稳定性按 P0 约定。
- I3 owner 为 P1-Integration；Eco 提供 `Ecology.attach/export_state/parse_state/apply_state` 与测试素材，配合后续实现与评审。

## 10. 待 Integration / Pop / Observer 确认与交接

| 编号 | 事项 | 现状/建议 | 确认方 |
| --- | --- | --- | --- |
| O1 | 文档命名 | Observer 已用 docs/15、16；Eco 用 docs/17（本文件）/docs/18（报告与证据）；请确认 docs/18 文件名与是否含评审记录 | Lead |
| O2 | 共享 hook | `time.gd/content_registry.gd/sim.gd/save.gd` 最小新增已落盘；本分支无 Integration 会话；请评审并冻结（尤其 save v4 与 Sim 门面） | Lead/Integration |
| O3 | Pop D1/D3 | `ecology_consume_food`、`ecology_work_options/ecology_work`；浆果仍 P0 直食；取暖调用频率（建议每游戏日至多一次）与是否使用 | Pop/Lead |
| O4 | F1 food 字段 | 不实现；Eco 按聚落维护食物账户；如必须加 `Settlement.food` 属 F1 语义变更，建议不做或另行契约 | Lead/Pop |
| O5 | H2 地图模式 | `ecology_map_data` 的模式/含义；缓存与刷新频率；`fish/sheep` 是区域级；`stage` 用 stage_order 映射 | Observer |
| O6 | H3 读取/因果 | 只读 API + `ecology_causes` + `ecology_stats()`（已新增，暴露累计捕捞/捕猎/迁徙/扰动/外部事件/未分类调整等）；如 Observer 需要更多字段或按日曲线，再评审扩展 | Observer/Lead |
| O7 | I3 迁移/自动启用 | 迁移 v1–v3→v4 与自动启用策略；见 §9.2 | Integration/Lead |
| O8 | 河流解释 | 区域径流 + 邻水湿润，不新增河道地形；请明确接受或要求后续 worldgen 改动 | Lead/Observer |
| O9 | 范围 | 不做完整天气/灾害事件系统（`disturb` 仅显式 API，不自动火/洪/旱）、不做完整食物网/掠食者、不做深度畜牧/疾病；fish/sheep 是 C4 最小内容；额外物种/阶段非纯数据扩展 | Lead |
| O10 | 已知差异/清理 | `animals` 流预留未用（当前物种为确定性公式）；`configure_big_world` 注释已说明生态启用时 `ecology_hz` 夹到 ≥0.05Hz（0 不是 30Hz 连续） | Eco/Lead |
| O13 | 建筑清地归因（HIGH） | `Population._complete_site` 清 3×3 立木/浆果，当前被 Eco 对账记为 `harvest` 流量 + `consumption` 汇，抬高采集压力/过采归因；Eco 已提供 `ecology_note_building_clearing` 与占用格阶段同步，但 Pop 尚未调用。需 Pop/Integration 在清地时统计并调用（或由 Lead 决定接受当前归因） | Pop/Integration/Lead |
| O14 | 携带物随死亡（MEDIUM） | `Population._kill_person` 未清点人物 `held_wood/held_stone/held_iron`；死亡后总池减少被 Eco 对账记为 `consumption`（守恒成立、归因不精确；stone/iron 无消费路径时也记 consumption）。需 Pop 在死亡时退回聚落/记账，或接受为损耗 | Pop/Integration |
| O15 | E-R2-1 修复复审 | **复审通过（2026-12-30）**：只读/失败路径不再写 food 账户；`Sim.create_settlement` 成功新建时显式建 0.0 账户；无账户只读返回 0 且保持缺键；`work` 仅成功后建/改账户，`consume_food` 失败不建键；`test_ecology` 154/0、P0 760/0、独立探针 15/15（记录 docs/19 §7） | Lead/审核 |
| O11 | 证据 | 测试/基准/长跑数值与命令、R2/R3 证据全部放 docs/18；本文不写性能/通过数，不宣称验收/tag | Eco |
| O12 | 本文件冻结 | **已于 2026-12-30 R2-Eco E-R2-1 复审通过后冻结为 P1-Eco 补充契约 v1.0-frozen**（记录 [docs/19 §7](19-p1-eco-review.md)）；Pop/Observer/Integration 按此实现，后续接口变更走契约变更/新 addendum | Lead/Integration |

**参考索引**：公开静态 API/`tick`/`_reconcile_tick`/`export_state`/`parse_state`/`apply_state` 见 `scripts/sim/ecology.gd`；P1-Eco 门面见 `scripts/sim.gd`；日历见 `scripts/sim/time.gd`；`_normalize_ecology` 与访问器见 `scripts/sim/content_registry.gd`；v4 见 `scripts/sim/save.gd`；数据见 `data/ecology.json`；测试/基准/长跑见 `tests/test_ecology.gd`、`tests/bench_ecology.gd`、`tests/longrun_ecology.gd`。本文只描述当前分支实现与提议；未冻结项以 §10 与 docs/18 为准。
