# P1-Eco 工作报告（B2 / C1–C4）v1.0

> 日期：2026-12-30 ｜ 分支：`p1/eco`（自 `p0/data` `622cf92` 建；基线含 `p0-data` tag `b90f846`）
> 状态：**Eco 实现与自测完成；R2-Eco 审核：Eco 层通过（2026-12-30 E-R2-1 复审通过/关闭）**；docs/17 已冻结；跨工作流 Major E-R2-2（建筑清地归因）转入 R2 综合（Pop/Integration）；详见 [docs/19 §7](19-p1-eco-review.md)。`p1` 最终 tag 仍未创建（待 R3）。
> 接口/数据/存档补充提案：[docs/17-p1-eco-interface-addendum.md](17-p1-eco-interface-addendum.md)（待 Lead/Integration 评审冻结）
> 任务：B2、C1、C2、C3、C4（P1-Eco 工作流）；依据：[docs/13](13-p1-eco-brief.md)、[docs/11](11-p1-brief.md)、[docs/00](00-design-outline.md)、[docs/03](03-p0-core-interface-contract.md) §13–§14。

## 1. 概要

- 在大世界（6 区 / 144×60）上实现并接入 **P1-Eco**：季节/气候/水文（B2）、资源账户与守恒（C1）、土壤/水/肥力/承载力（C2）、演替/扰动/恢复（C3）、最小鱼/羊/牲畜与捕猎/捕捞/养殖/屠宰/食物（C4）。
- **显式 opt-in**：`configure_big_world({"ecology": true, ...})` 或 `sim.enable_ecology()`；默认 legacy 48×30 与默认大世界（12 系统、v2 存档）保持 P0 行为，避免回归旧断言。
- 新文件：`scripts/sim/ecology.gd`（约 2,850 行）、`data/ecology.json`、`tests/test_ecology.gd`（154 项）、`tests/bench_ecology.gd`、`tests/longrun_ecology.gd`、`docs/17`、`docs/18`。
- 共享最小 hook：`scripts/sim.gd`、`save.gd`、`time.gd`、`content_registry.gd`；未改 UI/`main.gd`、F1/E1 语义、`population/economy/world/worldgen`、旧测试与素材。
- **边界说明**：本分支没有 P1-Integration/Pop/Observer 会话或已冻结 P1 接口契约；Eco 侧 C4 工作/食物接口与 Observer 只读 API 已交付并经 API 测试，Pop D1/D3 与 Observer H2/H3 的实际调用接线待集成；docs/17 为单方补充提案，需 Lead/Integration 评审。

## 2. 启动核对与基线

- 起点：`p0/data`（`git switch -c p1/eco p0/data`，HEAD `622cf92`；含 `p0-data` `b90f846` 与 P1 文档 11–14）。
- 必读：docs/00 §4/§10、docs/01 §5.2、docs/03（§5–§9、§13、§14）、docs/06、docs/08、docs/09、docs/10、docs/11、docs/13；E1 `data/races.json` 未改；F1 `Settlement` 只读对齐。
- P0 基线（本分支改动前，seed 20261229，`APPDATA=D:\creative\tmp\godot_appdata`）：
  - `test_core 131/0`、`test_world 97/0`、`test_faction 137/0`、`test_data 63/0`、`test_sim 206/0`、`test_ui 126/0` → **760/0**。
  - `bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5`：mean **1.6155ms**、p50 0.7340ms、p95 **6.4520ms**、max 70.4680ms；500 人存活、budget PASS。
  - 基线日志保存在工作区外：`D:\creative\tmp\p1-eco\baseline_*.log`。
- `/tmp` 类临时探针（`tests/_eco_probe.gd`、`tests/_eco_review_probe.gd`）已清理，不入库。

## 3. 逐项交付

| ID | 交付 | 实现要点 | 证据 |
| --- | --- | --- | --- |
| **B2** | 区域气候/季节/水文 | 72s 日不变；100 日/年、25 日/季、第 1 天春；四季温度/降水/蒸发/生长/繁殖/腐败/取暖；区域主题气候差异；区域水库（降水、蒸发、基流、邻区入流、溢流、`river_mm` 径流代理）+ 格尺度土壤含水量（邻水 BFS 湿润带、保留率、季节性松弛、冬季/低温修正）；`ecology_heating_demand` / `ecology_consume_heating` 冬季取暖；`ecology_disturb("drought"/"flood")` 最小旱/涝扰动。**河流表达**为区域径流簿记 + 邻水湿润带，不新增河道地形（见 §10）。 | `test_ecology` [calendar/seasonal/heating]；`bench_ecology`；`longrun_ecology` 四季 |
| **C1** | 资源账户与循环 | 五资源：`berries`、`wood`、`stone`、`iron`、`animal_food`；池：地块 `Tile.berries/wood_left/ore` + `Person.held_*` + 全部 `Settlement.wood/stone/iron` + 按聚落 `food.by_settlement`；`initial/sources/sinks/flows/closing/residual/check_ok`；tick 前对账 Pop 采集/食用/建造/未挂钩变化；神之手与聚落初始库存经 `Sim` 门面包装记 `external`；Eco 唯一负责再生（注销 `core.berries/core.wood`）；`stock_summary` 含全部聚落。 | `test_ecology` [accounts/external/work]、[save/determinism]；`bench_ecology` 账本；`longrun` 阶段账本 |
| **C2** | 土壤/水/肥力/承载 | 逐格 `soil/moisture/fertility/degradation/vegetation/stage/transition`；区域均值、`carrying_capacity`、`pressure`、`harvest_pressure`、`grazing_pressure`、`human_pressure`；过采（浆果/木材采集压力）、过牧（羊/草场承载）、人类压力进入退化；退化降低植被/肥力/土壤/再生/承载；休耕（无压力）自动恢复；`ecology_restore` 休耕/造林/恢复（不凭空增库存）。 | `test_ecology` [initial state]、[disturbance/succession]；长跑 |
| **C3** | 演替/扰动/恢复 | 自然演替 bare→grassland→shrubland→forest（8/14/28 日，按水分/肥力/退化/植被条件与占用暂停）；森林严重退化（deg≥0.72 累计）→灌丛，立木损失记 `disturbance`；显式 `fire/flood/drought/logging`（确定性 hash、区域级、强度 0.05..1），损失/清理均入账；草地/灌/林可恢复、不永久废档；`ecology_causes` 记录演替/扰动/超采/季节/森林退化，`Events.log` 关键日志。 | `test_ecology` [disturbance/succession]（火/旱/涝/砍伐/休耕/造林/森林退化）；长跑阶段 |
| **C4** | 最小动物/鱼/牲畜 | 两种：`fish`（河鱼，湖泊/湿地）与 `sheep`（绵羊，野生 + 家畜）；栖息地/水/季节/承载/过密/旱/寒/过牧；鱼与羊迁徙（区际，不增总量）；`hunt` / `fish` / `raise` / `slaughter` / `ecology_consume_food`；鱼 1、羊 5 食物当量；`animal_food` 活体+聚落食物统一守恒；`raise` 受 `domestic_max_share` 草场硬上限；`work_options` 按区域列出可行项；不做食物网/掠食者/疾病。 | `test_ecology` [accounts/external/work]、[initial state]、[edges]；长跑鱼/羊/食物账户 |

## 4. 数据 / API / 共享改动（详见 docs/17）

### 4.1 新数据 `data/ecology.json`（schema version 1）

- 顶层：`calendar`、`seasons`、`climates`、`hydrology`、`soil`、`succession`、`species`（`fish`/`sheep`）、`food`、`carrying`。
- 固定 ID：阶段 `bare(0)/grassland(1)/shrubland(2)/forest(3)/wetland(4)/water(5)/alpine(6)`；季节 `spring/summer/autumn/winter`；物种 `fish/sheep`；资源 `berries/wood/stone/iron/animal_food`。
- `Content`：新增 `ECOLOGY/ECOLOGY_STAGE_ORDER`、加载/规范化/校验 `_normalize_ecology`、`validate_dataset("ecology", ...)`、`ecology_data/season/climate/stage_order/species` 访问器；`SCHEMA_VERSION` 仍为 1，不改其他数据集。
- `Sim` 镜像：`Sim.ECOLOGY/ECOLOGY_STAGE_ORDER`；`Sim.DAYS_PER_YEAR/DAYS_PER_SEASON`。

### 4.2 Sim 门面（只读与动作；docs/17 §7 有完整返回结构）

- **启用/日历**：`is_ecology_enabled()`、`enable_ecology(options)`、`ecology_season_info()`。
- **逐格/区域**：`ecology_tile_state(x,y)`、`ecology_region_state(idx=-1)`、`ecology_map_data(kind)`（`moisture/soil/fertility/degradation/vegetation/carrying/stage/fish/sheep`，行主序 8640；`fish/sheep` 为区域级按格复制，不是逐格密度）。
- **账本/库存**：`ecology_accounts()`、`ecology_resource_account(id)`、`ecology_ledger_check()`、`ecology_stock_summary()`、`ecology_species_summary()`。
- **解释/统计**：`ecology_causes(limit)`、`ecology_stats()`、`ecology_carrying_capacity(idx=-1)`、`ecology_pressure(idx=-1)`。
- **C4/食物**：`ecology_food_stock(sid)`、`ecology_food_available(sid)`、`ecology_work_options(sid)`、`ecology_work(sid, type, region=-1, effort=1.0)`、`ecology_consume_food(sid, amount)`。
- **食物账户原子性（E-R2-1 修复）**：`ecology_food_stock`/`ecology_food_available`/`ecology_stock_summary`/`ecology_work_options` 严格只读，账户不存在时返回 0/空且不创建 `food.by_settlement[sid]`；`ecology_work` 先完成全部校验/heads 计算，仅成功后才建/改账户（`raise` 成功建 0.0；hunt/fish/slaughter 建并入账）；`ecology_consume_food` 失败/零库存不建键；`Sim.create_settlement` 成功新建聚落时显式建 0.0 账户（不改账本/食物总量）。直接走 `FactionModule.create_settlement` 或旧 v4 缺账户的聚落保持缺键直到第一次成功写入。
- **B2/C3 动作**：`ecology_heating_demand(region=-1, settlement=-1)`、`ecology_consume_heating(sid)`、`ecology_disturb(kind, region=0, severity=0.5, settlement=-1)`、`ecology_restore(region=0, effort=1.0)`。
- 规则：**Eco 不驱动个体**；`work` 不接收 person_id，也不做预留；Pop/D3 负责谁在何时何地工作/进食/取暖；`work_options` 是快照，`work` 重新校验且失败无副作用。`raise` 不增加聚落食物，只增家畜（`births` 源）；`hunt/fish/slaughter` 才把食物转入聚落账户。
- 未启用时只读 API 安全返回空/0（`ecology_accounts` 返回 `enabled=false/check_ok=true`）；动作 API 返回 `ok=false`。Observer 只读；Pop/D3 调用动作门面。

### 4.3 共享文件改动清单（需 Lead/Integration 评审）

| 文件 | 改动 |
| --- | --- |
| `scripts/sim.gd` | `Ecology` 预加载；`ecology_enabled/ecology_state` 字段；`ECOLOGY` 镜像与日历常量；`reset/_prepare_mode_for_load` 挂载/清理；`_install_big_systems` 注册/卸载 `ecology.core`，`_set_core_regrowth` 在生态模式下不注册旧再生；`regrow_*` 守卫；`create_settlement` 与 `paint_terrain_tiles/paint_ore_tiles/place_food_at_tile` 外部入账包装；P1-Eco 门面。 |
| `scripts/sim/save.gd` | 预加载 `Ecology`；`ECOLOGY_VERSION=4`（`VERSION` 仍 3）；active 时写 v4（同时写 F1 归属/factions/settlements 与 big 字段）；读档接受 v4 需 `ecology` 且 big；旧 v1/v2/v3 读入清生态；`expected` 入档；错误不污染。 |
| `scripts/sim/time.gd` | 仅新增日历常量/纯函数（`year_of/day_of_year/season_index/season_id/season_name/day_of_season/season_progress`）；未改 `advance()/jump()`/72s 日。 |
| `scripts/sim/content_registry.gd` | 仅新增 `ecology.json` 加载、校验、访问器与 `ECOLOGY` 静态表；未改其他数据集/`SCHEMA_VERSION`。 |

未改：`scripts/main.gd`、`scenes/**`、`assets/**`、`scripts/sim/faction.gd`、`race.gd`、`population.gd`、`economy.gd`、`world.gd`、`worldgen.gd`、旧测试断言、`docs/00`–`docs/16`。无新增依赖/Godot 升级。

## 5. 资源账本与 F1 / Tile 对齐

- **单一权威池**：任一单位资源只属于一个池；`Sim.wood/stone/iron` 是默认聚落属性的转发，不额外入账。
  - `berries` = `Tile.berries`（Pop 地块直食；不设 held/库存池）。
  - `wood` = `Tile.wood_left` + 存活 `Person.held_wood` + 全部 `Settlement.wood`。
  - `stone/iron` = `Tile.ore`（按 `ore_kind`）+ `held_stone/held_iron` + 全部 `Settlement.stone/iron`。
  - `animal_food` = 鱼数×1 + （野生+家畜羊数）×5 + 各聚落 `food.by_settlement`。
- **守恒式**：`closing = initial + regeneration + births + external_in − consumption − heating − spoilage − mortality − disturbance − external_out`；`residual = closing − 右侧`，`|residual| ≤ 0.0005` 为 `check_ok`（读档 ≤0.001）。
- **tick 对账**：`expected`（含 `total` 与 `region` 数组）为上 tick 期末快照；本 tick 开始比较实际总池/区域地块池：减少归 `consumption`（wood 先按 `pending_heating` 拆 `heating`）、增加归 `external`；区域地块减少记 `flows.harvest/extracted` 并累计 `harvest_*_total`，地块增加归 `external`。随后 `expected := actual`。因此 tile→held→settlement 的搬运不算源/汇；总池真正减少才记 sink。
- **外部/神之手**：`place_food_at_tile`（浆果）、`paint_terrain_tiles`（清资源/地形改变）、`paint_ore_tiles`（石/铁）、`create_settlement`（初始木/石/铁）在 `Sim` 门面包装前后差值，直接记 `external` 并同步 `expected`；`refresh_terrain=true` 重建邻水/保留率/基础土肥/水容量。`create_settlement` 不自动给新聚落食物充值（初始 8 仅给 attach 时已存在聚落）。
- **未挂钩变化**：直接改 `Settlement`/`sim.wood` 等池，下一 tick 归 `external`（增加）或 `consumption`（减少），不递增 `unclassified_adjustments`；`_finalize_tick` 的 `_align_ledger_closing` 是安全网，仅当 closing 与实际 live 差异 >0.0001 才记 external 并递增 `unclassified_adjustments`（正常为 0）。
- **F1 库存**：不改 `Settlement` 字段；`stock_summary` 按 sid 升序列出**所有聚落**的木/石/铁/Eco 食物；多聚落初始库存、木池/石铁池、建造/采集/存入路径均覆盖；P1 多聚落支付路由属 D3/Integration 范围，Eco 只保证不重不漏。**F1 无 food 字段**：聚落食物由 Eco 账户管理，见 §9 接口请求。
- **不双计**：`berries` 地块池与 `animal_food` 食物账户分离；`ecology_food_available` 注明 `berries_on_tiles` 仅提示；`stock_summary.food` 只来自 Eco 账户；`accounts.stocks` 已汇总全池。
- **再生唯一**：生态启用后 `core.berries/core.wood` 不注册；`sim.regrow_berries/regrow_wood` 为 no-op；浆果按 `sim.berry_regrow_time()`（含农业科技）、木材按 `WOOD_REGROW_TIME`，受水分/肥力/退化/季节/群系倍率约束。默认大世界（未启用生态）仍走 P0 旧再生。

## 6. 测试 / 基准 / 长跑

### 6.1 命令与环境

```powershell
$env:APPDATA='D:\creative\tmp\godot_appdata'
$g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'; $p='D:\creative\micro-genesis-godot'
# P0 回归（headless ×5 + 窗口 UI）
& $g --headless --path $p --script res://tests/test_core.gd
& $g --headless --path $p --script res://tests/test_world.gd
& $g --headless --path $p --script res://tests/test_faction.gd
& $g --headless --path $p --script res://tests/test_data.gd
& $g --headless --path $p --script res://tests/test_sim.gd
& $g --path $p --quit-after 12000 --script res://tests/test_ui.gd
# Eco 自测 / 基准 / 2 游戏年长跑
& $g --headless --path $p --script res://tests/test_ecology.gd
& $g --headless --path $p --script res://tests/bench_ecology.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5 --ecology=1
& $g --headless --path $p --script res://tests/longrun_ecology.gd -- --population=500 --days=200 --seed=20261229 --hz=1 --ecology=0.25 --hold-storehouse=1
```

### 6.2 P0 回归（最终改动后）

- `test_core` **131/0**（13.8s）、`test_world` **97/0**（约 11–13s）、`test_faction` **137/0**（约 10–12s）、`test_data` **63/0**（1.1s）、`test_sim` **206/0**（45.7s）、`test_ui` **126/0**（19.8s，窗口模式；早期并行负载下曾 105s）→ **760/0**。
- 日志：`D:\creative\tmp\p1-eco\final2_test_*.log`（core/data/sim）、`final3_test_*.log`（world/faction/ui）。全部旧断言保持；legacy 6 系统、默认大世界 12 系统/v2、v3 F1 扩展等均未回归。首次最终复跑曾暴露 `world_config.ecology` 键在旧档读回被删导致签名不一致；已改为置 false 保留键，world/faction 复跑 97/137 全绿。

### 6.3 Eco 自测 `tests/test_ecology.gd`

- 结果：**`ECO_SELFTEST passed=154 failed=0`**；耗时约 68s（headless；seed 20261229；随并行负载波动）。较 R2-Eco 时新增 11 项 E-R2-1 食物账户原子性测试（`[food account atomicity E-R2-1]`），全套复跑通过。
- 覆盖：原 143 项（内容加载/校验负例；日历/季节与 legacy 72s 日；Eco 开关、系统替换、legacy/默认大世界隔离、reset/切模式；初始状态与只读/map_data；期初账本；神之手放浆果/改矿、第二聚落初始库存、外部单列；2 天后采集/消费/再生存量/账本；鱼/羊 work、`raise` 上限、`consume_food`、直接库存变化兜底；取暖冬/夏；季节对比；火/旱/涝/砍伐/休耕/造林/森林退化；同种子确定性、v4 内存/文件 round-trip 与续跑、坏档拒绝且不污染、v1/v2/v3 旧档读入关闭生态；未启用/非法参数边界）＋ E-R2-1 新增：新建聚落显式 0.0 账户、已有 0 账户只读不改签名、无账户只读返回 0 且保持缺键、失败 work（0 头）不建键/不改签名、失败 consume（无库存）不建键/不改签名、成功 work 建账户并入账、成功账户上失败 consume 不改状态、成功 consume 扣减、成功 `raise` 建 0.0 账户且不增加食物、账本守恒。
- 注：自测使用过内部夹具（如直接设置某格退化/演替进度验证森林退化分支，设置 `day` 做季节对比/取暖），属于单元测试夹具，不替代真实长跑；森林退化的自然时间尺度由长跑与后续平衡验证。

### 6.4 500 人/6 区性能基准 `tests/bench_ecology.gd`

- 配置：`seed=20261229, population=500, seconds=60, population_hz=5.0, ecology_hz=1.0, ecology=true`；Godot 4.7.2；12th Gen Intel i7-12650H/16 核。
- 结果（最终复跑）：**mean 2.3694ms**、p50 0.6880ms、p95 7.5730ms、max 98.4290ms；`budget: mean_ms_budget=8.0 PASS`；**500 人存活**，500 房；`ecology.core` 61 ticks；`system_count=11`；账本 **ok=true**（berries 4210→4114，wood 3236→3979，stone 149，iron 28，animal_food 904→956；源头/汇见输出）。慢步剖析显示 `ecology.core` 单次约 **29.3–29.9ms**（step 959/629/689）；最坏步 step 962 的 98.43ms 为 region 路径/选址（region_ms=98.40，ecology=0），step 959 为 region 20.77ms + ecology 29.31ms。
- 对比基线 `bench_world`：mean 1.6155ms → **2.3694ms**（+约 0.75ms；生态约 29ms/tick × 1Hz 分摊）；p95 6.4520→7.5730ms；max 70.47→98.43ms。mean 仍低于 8ms 暂定预算。连续 1Hz 全图 tick 有 ~29ms 单次尖峰，UI 60 FPS 集成时需观察（可降 0.5/0.25Hz 或缓存/分片）；长跑使用 0.25Hz 降低开销（见 §6.5/§10）。
- 日志：`D:\creative\tmp\p1-eco\bench_eco_final.log`（早期一次 2.5604ms 的结果记录在 `bench_eco_60b.log`，波动来自环境/并行负载）。

### 6.5 2 游戏年长跑 `tests/longrun_ecology.gd`

- 配置：**`population=500, days=200, seed=20261229, population_hz=1.0, ecology_hz=0.25, hold-storehouse=1`**（降级长跑：个体 1Hz 逐个 tick、生态 0.25Hz；**不是 5Hz 性能证据**），分块 0.2s，每 25 日报告；`day 1` 起经历 200 个日出，结束 `day=201`（第 3 年第 1 天春；即 2 个完整游戏年 = 14400 游戏秒）。
- 为什么不用 5Hz：先启动过 5Hz/0.25Hz 的 500 人 2 年长跑，D26 耗时 861.5s；定位为 P0 v1 Pop 在仓库选址无空位后的重复全区域扫描热点（见 §10 HIGH），非 ecology tick。`--hold-storehouse=1` 在不可行走水域放一个无主、非蓝图 `storehouse` 桩 site：它只让 `_active_storehouse_sites()>0`，阻止无限仓库选址；不参与 Eco 账本、不改生态/个体规则、仍逐个体模拟。该夹具使 500 人长跑回到 P0 夹具般的 `structures=0/sites=1`（不建仓库），1Hz 下前 10 日约 24s、500 人全部存活；2 年长跑在此夹具下完成。全 5Hz 2 年长跑仍需 Pop/Integration 修仓库选址热点后复跑；5Hz 60s 性能由 `bench_ecology` 覆盖。
- 结果：`LONGRUN_ECOLOGY end checks=47 failed=0 elapsed_s=719.9`（约 12 分钟）；9 个报告点（D1/26/51/76/101/126/151/176/201）账本全部 `ledger_ok=true`、`residual` 量级约 1e-12、资源非负；D1–D76 **500/500** 存活，D101 起 **483/500**（17 例减员集中在 D76→D101；v1 Pop + 1Hz 长跑未单独记录死因，属 D1/Pop 证据缺口），D201 **483/500** 存活、500 房、`structures=0/sites=1`（夹具）、`ticks=3598`。
- 生态终态（D201）：stages `grassland 4594 / shrubland 1374 / forest 2361 / water 126 / wetland 127 / alpine 58`（森林由 808 增至 2361；累计演替事件 3342；草地→灌→林与恢复可观测）；6 区 degradation 均 0.000（D6 曾在 r0/r3/r5 见 0.02–0.034，后回落，恢复可逆）；carrying 145–174、pressure 0.48–0.53；fish r2=689、r5=51；羊约 15–16 野生/11–12 家畜每区；berries 4210→2160（累计源 +130,719 / 汇 -132,769，含季节波动与春季回升）、wood 3236→10544（再生 +7332）、stone 149 / iron 28 不变、animal_food 904→1548（出生 +2629、死亡+腐败 -1984）；`unclassified_adjustments=0`、`season_changes=8`。
- 解读/限制：本长跑为 1Hz 个体 + 0.25Hz 生态 + storehouse 夹具；C4 的 Pop/D3 自动工作/食物消费未接（`fish_caught=0`、动物食物只随自然出生/死亡/腐败变化、无 Pop 消费）；483/500 存活说明存在减员，**不宣称“500 全部存活 2 年”**；全 5Hz 2 年与真实 Pop 食物链/Eco-Pop 联动待 Pop/Integration + R3。
- 日志：`D:\creative\tmp\p1-eco\longrun_eco_500_2y_final.log`；命令见 §6.1（含 `--hz=1 --hold-storehouse=1`）。
- 说明：C4 的 Pop/D3 自动捕猎/养殖/捕捞尚不存在；长跑中鱼/羊按自然繁殖/死亡/迁徙与季节变化，Eco 食物账户仅初始食物+腐败（无 Pop 消费）。因此食物账户长跑只证明守恒/非负，不证明人口食物链闭合；该闭合属 D3/Pop 集成证据（R3）。

## 7. 存档 / I3 / legacy

- **版本**：`Save.VERSION=3` 保持；`ECOLOGY_VERSION=4`。生态 active → v4；否则 v1/v2/v3 原规则。v4 同时写 `factions/settlements`、归属字段与 big 字段，并带 `ecology`。
- **v4 内容**：`enabled/tick_count/region_order/tiles{7 数组}`、`regions[6]`（water_stock/water_capacity/weather_day/rain_factor/采集累计）、`species{fish,sheep wild/domestic}`、`food{by_settlement,pending_heating}`、`expected{total,region}`、`ledger`、`causes`、`stats`。派生邻水/保留率/承载/区域汇总不入档，读档重建。
- **tick 间存档**：`expected` 与 `pending_heating` 入档，读档后下一 tick 仍能正确归类存档后发生的 Pop 采集/消耗/外部变化；`test_ecology` 在生态 tick 之间保存/读档（内存与文件）并续跑，签名一致、账本守恒。
- **类型稳定**：文件沿用 `Save.encode_value` 的 `$float/$int/$vec2i` 精度包装；`causes/stats` 数字入库统一为 float，避免 JSON 读回 int→float 造成文件 round-trip 签名漂移；`tick_count` 保持 int；`food.by_settlement` 键在读档时规范为 int，导出为字符串键。
- **校验/失败不污染**：`parse_state` 在状态替换前校验 enabled、6 区/顺序、7 个地块数组长度 8640/值域、stage 合法、物种数组非负、食物非负、expected 长度/非负、ledger 五资源键齐全且守恒；坏档（缺 ecology/v5/长度错/stage 越界/账本不守恒/负食物）全部拒绝且当前 sim 签名不变（测试覆盖）。
- **读档不重抽天气**：`apply_state` 重建水文/气候派生时 `roll_weather=false`，保留存档 `weather_day/rain_factor` 与 RNG 状态，下一 tick 才抽新一天天气；已用 0.2Hz、63.5s（已跨入 day2、生态 tick 尚未到）的日界存档验证即时签名一致、续跑 8s 一致。
- **RNG 校验前置**：`Save.apply_document` 先 `_rngs.from_dict` 校验/恢复 RNG，成功后才切换模式/清生态/注册系统；损坏 RNG 的 v4 被拒且不改变当前 sim（模式/生态/系统/tick/签名测试覆盖）。
- **旧档游离标记**：非 v4 旧档 `world_config.ecology=true` 在读档时被强制置为 `false`（保留键，避免改变 P0 大世界 `world_config` 签名）并走非生态系统，不会半启用（v3 带该标记的边界测试覆盖）。
- **旧档**：v1/v2/v3 读入已启用生态的 Sim 时关闭生态、恢复对应系统与版本（v1 legacy 6 系统、v2/v3 big 12 系统、v3 保留 F1 扩展）；`test_ecology` 显式覆盖 v1/v2/v3。**不自动启用/迁移**生态；I3 负责 v1–v3→v4 策略（建议见 docs/17 §9.2），Eco 提供 `attach/export_state/parse_state/apply_state` 与测试素材。
- legacy 隔离：`Sim.new()` 与生态大世界切回 legacy 后 6 系统、v1、无 ecology；`test_ui`/`test_sim` 全绿。
- **兼容处理**：v4 缺 `ecology` 的拒绝文案包含“高于”，以兼容 P0 `test_faction` 的“高于 v3 的版本被拒绝”旧断言；真正的 v5 也被拒。`Save.VERSION` 未升到 4，避免旧测试把 v4 一律当非法版本；代价是版本常量语义略特殊，需 docs/17 契约确认与 I3 统一。

## 8. 范围 / Git 审查

- 分支 `p1/eco`，基线 `p0/data` `622cf92`；未合并 `main`/P0 tag；未创建 tag；未改 `docs/00`–`docs/16`、`main.gd`、场景/素材、F1/E1/Pop/Economy/World/WorldGen。
- 新增：`data/ecology.json`、`scripts/sim/ecology.gd`、`tests/test_ecology.gd`、`tests/bench_ecology.gd`、`tests/longrun_ecology.gd`、`docs/17`、`docs/18`。
- 修改：`scripts/sim.gd`（+约 180 行）、`scripts/sim/save.gd`（+约 46 行）、`scripts/sim/time.gd`（+44 行）、`scripts/sim/content_registry.gd`（+374 行）；均为生态所需最小新增，共享 hook 待 Integration 评审。
- 临时探针已清理；4 个新脚本的 `.uid`（`scripts/sim/ecology.gd.uid`、`tests/bench_ecology.gd.uid`、`tests/longrun_ecology.gd.uid`、`tests/test_ecology.gd.uid`）随 E-R2-1 修复合入跟踪（E-R2-3）；`git diff --check` 通过；工作树提交后干净。
- 提交记录：实现/测试/数据提交 `1014765`（`[Eco] P1-Eco: ecology accounts, climate/hydrology, succession, fauna, v4 saves and tests`，父提交 `622cf92`）；R2-Eco 审核记录 `91600f9`；**E-R2-1 修复提交 `789f2b5`**（`[Eco] E-R2-1: make food-account access read-safe and failure-atomic; add tests and uids`，含 4 个 `.uid`）；docs/17–18 报告/契约随文档提交入库。

## 9. 接口补充请求 / 交接

1. **P1-Integration/Lead**：评审并冻结 docs/17 的共享 hook 与 v4 规则；决定 `Save.VERSION`/`ECOLOGY_VERSION` 命名、旧档自动启用策略、I3 v1–v3→v4 迁移；合并顺序与 `docs/17–18` 命名（Observer 已占 15/16）；P1 入口/大世界 UI 需显式 `ecology=true` 才有生态。保留 P0 默认行为是当前设计，若最终要求“默认大世界即生态”需单独评审并调整旧断言。
2. **Pop/D1**：`ecology_food_stock/available`、`ecology_consume_food(sid, amount)` 接入动物食物；浆果继续 P0 地块直食（不进入 Eco 食物账户，避免双计）；`ecology_heating_demand(region, sid)` / `ecology_consume_heating(sid)` 建议每游戏日至多一次（频率待确认）；Eco 不自动扣除取暖/食物。
3. **Pop/D3**：`ecology_work_options(sid)` 选工作 → `ecology_work(sid, type, region, effort)`；`raise` 受 `domestic_max_share` 硬上限、`slaughter/hunt/fish` 受现存量限制；`work` 失败无副作用、无预留；`ecology_restore(region, effort)` 可作为生态维护任务（休耕/造林）；Eco 不持有工作/职业/预留，`work` 不接收 person_id。
4. **Observer H2**：`ecology_map_data(kind)` 行主序 8640；`stage` int 0..6 用 `Sim.ECOLOGY_STAGE_ORDER`/`Content.ECOLOGY_STAGE_ORDER` 映射；`fish/sheep` 是区域级按格复制（区域着色/叠加更合适）；建议低频缓存，不 60FPS 每帧拉整图。
5. **Observer H3**：`ecology_region_state`、`ecology_accounts`/`ecology_resource_account`/`ecology_ledger_check`、`ecology_species_summary`、`ecology_stock_summary`、`ecology_causes`、`ecology_stats`；只读；不要依赖 `sim.ecology_state` 内部结构（含 expected/transient）。H3 如需更多 stats 曲线再扩展。
6. **F1**：不改 `Settlement`；聚落食物在 Eco `food.by_settlement`；如必须加 `Settlement.food` 属 F1 字段语义变更，需 Lead 决策。多聚落支付/搬运路由需 D3；Eco `stock_summary` 已覆盖全部聚落。
7. **I3**：见 §7 / docs/17 §9.2；推荐 v1 legacy 保持 v1，v2/v3 升 v4 时显式 attach（新开账本、期初=当前库存、现有聚落 8 食物）并让用户可见；自动启用策略默认否。
8. **P2**：完整食物网/掠食者、完整天气灾害事件、疾病/深度畜牧、更多物种/阶段/资源属后续；当前仅 2 物种与显式 `disturb` 最小扰动；`animals` RNG 流预留未用。
9. **Pop/Integration 待接线（独立复核新增）**：`Population._complete_site` 清地时调用 `sim.ecology_note_building_clearing(region_idx, wood_removed, berries_removed)`（统计被清立木/浆果），否则清地会继续按 harvest+consumption 归因并抬高过采压力；`Population._kill_person` 处理 held 资源（退回聚落或按损耗记账），避免死亡被记 consumption；修复 500 人/5Hz 下仓库选址失败退避/缓存（见 §10 HIGH），再跑全 5Hz 2 年长跑。

## 10. 风险 / 开放问题 / 已知限制

- **HIGH（需 Pop/Integration 处理，Eco 无法单独修）— 建筑完工清地被记成“采集 + 消费”**：`Population._complete_site` 清 3×3 立木/浆果，当前 Eco 对账把这部分记为 `harvest` 流量与 `consumption` 汇，并据 `harvest` 抬高 `harvest_pressure`/过采退化归因；H3 会显示为“被采集并消耗”。Eco 已补两件事：(a) 下一 tick 把被房屋/建筑/工地占用的旧 forest/shrubland/wetland 阶段纠正为 grassland（避免承载/羊栖息地/地图仍按旧植被计）；(b) 提供 `ecology_note_building_clearing(region_idx, wood_removed, berries_removed)`，供 Pop 清地时按 `disturbance` 入账并同步 `expected`。**`population.gd` 不在 Eco 写范围，尚未接线**；需 Pop/Integration 在清地时统计并调用，或由 Lead 决定接受当前归因。独立复核复现：森林建 1 房清 wood 36/berries 10 → harvest +36/+10、consumption +36/+10、disturbance 0。
- **MEDIUM（需 Pop/Integration）— 携带物随人死亡被记成 consumption**：`Population._kill_person` 未清点 `held_wood/held_stone/held_iron` 即移除人物；Eco 只能在下一次对账把总池减少记为 `consumption`（守恒成立，但 stone/iron 无消费路径也记 consumption；wood 还可能先被 `pending_heating` 吸收而串账）。建议 Pop 死亡时退回聚落/按损耗记账，或接受为“损耗”并接受归因不精确；独立复核复现 held_wood=3/held_stone=2 死亡 → consumption +3/+2。
- **HIGH（性能，P0 v1 Pop 热点，非 Eco 引入但会被生态触发）— 500 人/5Hz 长跑在“仓库选址无空位”后极慢**：5Hz 500 人/6 区长跑 D26 耗时 861.5s（`longrun` 日志），而前 11 日仅 33s；复核定位 day16 起区域人口 tick 从约 2.2s/日升至 28.8s/日，`path_ms` 仅 1.1→1.4s/日，`structures=25、sites=0`；`_storehouse_needed` 因 `total_wood`（含 500 人携带木）长期 > 容量而反复触发，`_try_start_new_site` 在无 3×3 空位时被大量空闲居民每 tick 反复全区域扫描（`population.gd:530/540/1460` 附近）。这是 P0 v1 Pop/D3 决策/选址成本，不是 ecology tick（Eco 1Hz tick 约 29ms，见 §6.4）；R3 的全 5Hz 2 年长跑需 Pop/Integration 修该热点（或设仓库选址失败退避/缓存）后再跑。本报告 2 年长跑因此采用文档允许的降级/夹具：**`--hold-storehouse=1` 阻断仓库重选 + 个体 1Hz、生态 0.25Hz**（仍 500 个真实个体逐个 tick，不聚合），仅作生态/账本长期稳定性证据，**不作为 5Hz 性能证据**；5Hz 性能证据为 60s `bench_ecology`（mean 2.37ms PASS）。
- **无 P1-Integration/Pop 会话**：共享 hook 未经冻结；C4 仅 Eco 侧 API/自测，Pop D3 工作/进食/取暖与 Observer H2/H3 实际调用未接线；长跑无 Pop 自动捕猎/养殖/捕捞/动物食物消费，不等于 R3 食物链闭合证据。
- **河流表达**：无河道地形，只用区域径流 + 邻水湿润带；需 reviewer 确认可接受（docs/17 O8）。
- **性能**：mean 2.37ms PASS；但 1Hz 生态 tick 约 29ms/次尖峰；若 P1 界面要求 60 FPS 且生态 tick 与渲染同帧，可能掉帧；可选 0.5/0.25Hz、缓存/进一步分片；长跑用 0.25Hz，基准 1Hz。
- **存档体积/耗时**：v4 含 7 个 8640 浮点数组 + 账本等，明显大于 P0 档；文件 round-trip 测试 80 人档约 3.2MB 文本/JSON 签名（含 P0 世界/人物）；长跑/500 人未测存档耗时/体积上限；I3 可考虑压缩/列式或只存差分（当前按契约用 JSON+精度包装）。
- **数值平衡**：鱼/羊增长率、承载、退化/恢复、演替天数均为原型；长跑观察需结合日志审查；`degradation_cap=0.85` 已生效；`base_fertility_mult=0.90`、`wild 0.45/domestic 0.35/max 0.62` 等为防自然过牧而调的原型值，待真实 Pop 集成后复测。
- **无自动灾害/完整事件**：`fire/flood/drought/logging` 仅显式 API；无天气随机灾害；季节切换写日志/cause，不是 G3 编年史。
- **工作/食物模型**：`work` 无预留/优先级/工时/技能；`raise` 直接增栏、食物账户初值 8 仅 attach 时已有聚落；无 per-person 食物；F1 无 food；这些需 D1/D3 设计落地。
- **生态模式默认关闭**：P1 入口/演示若忘记 `ecology=true` 会看到 P0 大世界；需 Integration/Observer 明确接入。
- **版本文案特殊处理**：v4 缺 ecology 的“高于”文案兼容旧测试；I3 统一时需保留旧测试或经 Lead 批准调整。
- **测试局限**：部分季节/退化/演替测试用内部夹具与手动 day；未做全量 500 人 2 年多随机种子；UI 模式仅在 P0 legacy 回归，未做生态大世界 60 FPS 帧率测试（Observer H1/H2 负责）。

## 11. 自检结论 / 待审核项

- Eco 自检：P0 **760/0**；`test_ecology` **154/0**（E-R2-1 修复后）；`bench_ecology` mean **2.37ms** PASS、500 人存活、账本守恒；2 年长跑见 §6.5；`git diff --check` 通过（提交前复核）。
- **未做/待审核**：独立审核（R2/R3）、与 Pop/Observer/Integration 合并、P1 `p1` tag、设计纲要 §10 全项证据；本报告只交 Eco 实现与自测证据，不替代审核结论。
- 建议审核重点：账本边界/分类（尤其外部与直接池变化）、v4 版本/旧档/I3 策略、共享 hook 范围、河流解释、C4/Pop 契约、500 人长跑生态/人口结果、1Hz 性能尖峰。

## 12. 评审

- **审核会话 R2-Eco（2026-12-30）**：**暂缓验收（HOLD）**。独立复跑：P0 **760/0** + `test_ecology` **143/0** = **903/0**；`bench_ecology` mean **2.3696ms** / p95 7.2580ms / max 99.32ms / PASS / 500 人存活 / 账本 ok；2 年长跑（1Hz + 0.25Hz + hold-storehouse 夹具）`checks=47 failed=0`、elapsed 704.5s、D76 后 483 人（初始 500 中 17 例减员）、账本全程 ok。
- **阻塞（Major）E-R2-1**：生态启用后新建、尚无 food 账户的聚落，只读 `ecology_food_stock`/`ecology_food_available` 及失败 `ecology_work`/`ecology_consume_food` 会写入 `food.by_settlement[sid]=0.0`，改变 v4 签名；违反 docs/17 §6.3/§7.1 与 docs/18 §4.2 的“只读/失败无副作用”承诺。需移除只读/失败路径的 `_ensure_food_account`、仅在成功写入时建账户（或由 `create_settlement` wrapper 显式建账户），补新聚落测试后复审。
- **跨工作流 Major E-R2-2**：`Population._complete_site` 清地未接线 `ecology_note_building_clearing`，清地损失被记为 harvest+consumption（抬高过采压力/退化归因）；由 Pop/Integration 修复后再合并/复审。O13/O14、5Hz 2 年长跑、C4-Pop 联动、I3 迁移列为 R2 综合/R3 条件。
- **接口 docs/17（初审）**：方向原则通过，当时暂不冻结，待 E-R2-1 修复复审后冻结；随后已按复审结果冻结（见下条）。未创建标签、未合并分支。
- **E-R2-1 复审（2026-12-30）**：**通过**。审核会话独立复跑 P0 **760/0**、`test_ecology` **154/0**（66.4s）、独立探针 **15/15**（只读/失败路径零副作用、成功路径建账户、v4 round-trip 一致）；E-R2-1 关闭、E-R2-3（`.uid`）关闭；**docs/17 冻结为 P1-Eco 补充契约 v1.0-frozen**；E-R2-2 转入 R2 综合（跨工作流 Major，未解决前 R2 综合/R3 不通过）。记录见 [docs/19 §7](19-p1-eco-review.md)。
- **E-R2-1 修复记录（2026-12-30，待复审）**：提交 `789f2b5`。移除 `food_stock`/`work` 入口/`consume_food` 的 `_ensure_food_account` 调用；`work` 在全部校验/heads 计算后仅成功路径调用 `ensure_settlement_account`；`consume_food` 失败路径不建键；`Sim.create_settlement` 成功新建时显式建 0.0 账户；无账户只读返回 0 且不改 `by_settlement`。新增 11 项测试覆盖新建/无账户/只读/失败 work/失败 consume/成功 work/成功 consume/成功 raise 与签名、账本不变量；`test_ecology` **154/0**（68s）。修复后复跑：P0 **760/0**（`r2fix_test_*.log`）、`bench_ecology` mean **2.3638ms**/p95 7.3550ms/max 95.334ms/PASS、500 人存活、账本 ok（`bench_eco_r2fix.log`）；完整 2 年长跑未重跑（修复未涉及长跑/账本写入路径，审核最小复审范围未要求）。`E-R2-2`（建筑清地归因）、`E-R2-4`（5Hz 2 年/Pop 联动）、`E-R2-5`（I3/版本策略）仍待 Pop/Integration/Lead；docs/19 由审核会话更新复审结论，本报告不自行改状态为通过。
