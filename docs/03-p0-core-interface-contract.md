# P0-Core 接口契约 v0.2（已通过 Lead 评审；P0-World 补充见 §13）

> 日期：2026-12-29 ｜ 状态：**P0-Core 已通过 Lead 评审（2026-12-29）；P0-World 已于同日验收，接口补充作为 §13 addendum**  
> 依据：[P0-Core 任务文档](02-p0-core-brief.md) ｜ [设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md)  
> 实现与验证细节见 [P0-Core 交接报告](04-p0-core-report.md)。

---

## 1. 范围与所有权

- **P0-Core 负责/已改动**：`scripts/sim.gd`（稳定门面）、`scripts/sim/**`（领域模块与基础设施）、`data/*.json`（内容定义）、`tests/test_core.gd`（新增测试）、`docs/02`–`docs/04`（任务/契约/报告）、`docs/README.md`、根 `README.md`（仅测试命令与状态说明）、`.gitignore`。未新增 autoload，未改 `project.godot`/`scenes/**`/`assets/**`/`tools/**`/根 `preview-*.png`。
- **P0-World（A5/A6/B1/B3/I2）负责**：区域容器与全图个体调度、空间索引/分层寻路、大世界生成、群系/资源数据、500 人/多区域压测。P0-Core **只留接口与扩展点**，未实现这些文件/系统。
- **P0-Data（F1/E1）负责**：势力/聚落状态模型、三种族数据定义。P0-Core 未实现 `Faction/Settlement/Race` 行为或字段，仅约定接入方式。
- **P1（C1–C4/B2/D1–D3/E2/H1–H3/A7/I3/J1）与 P2/P3 负责**：生态、季节/动物、个体生命周期/职业/生产链、种族差异生效、观察台/地图模式、存档迁移等；P0 不实现其行为。
- **共享文件边界**：`scripts/sim.gd` 的公共 API/字段仅 P0-Core 可改；其他会话如需新增门面方法/字段，先提契约变更并由 Lead 协调。`data/*.json` 的 schema 变更需同步本契约；新增独立数据文件（如 `data/regions.json`）按第 4 节方式接入。`tests/test_sim.gd`（206）与 `tests/test_ui.gd`（126）是 v1 回归基线，P0-Core 未修改；后续会话如要调整预期需 Lead 同意并记录。
- **Git**：`main` 保留 v1 可玩基线；`p0/core` 分支包含 P0-Core 提交；基线 tag `v1-baseline`（`e9dde08b6732c4320433c840d49a6996352b9af2`）；检查点 tag：`p0-m1-modules`、`p0-m2-modules`、`p0-m3-data`、`p0-m4-scheduler`、`p0-m5-save`、`p0-m6-final`；最终 `p0-core` tag 已通过 Lead 评审。P0-World 在 `p0/world`（`p0-world` tag）上新增大世界接口，见 §13。不要用 `git reset --hard` 丢弃他人改动。

---

## 2. 模块地图

> 全部是纯 GDScript `RefCounted`/静态函数；**不依赖 Node/渲染/输入/全局单例**；模拟层禁止原生全局随机（`randi()`/`randf()` 等），统一走 RNG 流（第 6 节）。依赖方向为 DAG（无循环 preload）。

| 模块 | 文件/目录 | 职责 | 依赖 | 不负责 |
| --- | --- | --- | --- | --- |
| Sim 门面 | `scripts/sim.gd` | 持有全部运行状态；`Sim.new()` / `reset()` / `simulate(dt)`；兼容字段/常量/方法；调度/RNG/存档门面 | 所有领域模块、`content_registry`、`scheduler`、`rng_streams`、`save` | 具体领域规则（转发给模块） |
| 规则常量 | `scripts/sim/constants.gd` | 世界尺寸、节奏、居民/木材/矿石/知识/迁入等数值（v1 值） | — | 内容定义/地图布局 |
| 实体 | `scripts/sim/entities.gd` | `Tile`/`Person`/`House`/`Structure`/`Site` 纯数据类（`Sim.Tile` 等为兼容别名） | `constants`、`content_registry`（Site 默认成本） | 行为 |
| 时间 | `scripts/sim/time.gd` | `hour_at`/`format_clock`/`is_night`/`get_phase`/`darkness_at`；`advance(sim, dt)`/`jump(sim)` | `constants`；经 `sim.*` 触发日志/迁入 | 季节/100 天年行为（P1 B2 后续） |
| 事件/日志 | `scripts/sim/events.gd` | `Events.log(sim, text, type)`、`Events.toast(sim, text, tone)`；维持 `logs`/`pending_toasts` 结构 | — | 事件总线/编年史（P2 G3） |
| 哈希 | `scripts/sim/hash.gd` | `hash01(x,y,salt)`（与 v1 逐位一致）、`imul32`、稳定字符串哈希 | — | 运行时随机 |
| 内容注册表 | `scripts/sim/content_registry.gd` | 加载/校验 `data/*.json`；`TECH_*`/`ERA_*`/`TOOL_IDS`/`TERRAIN_*`/`BUILDING_*`/`NAMES`；访问器与 `validate_dataset` | `data/**` | 行为（规则仍在各领域模块） |
| 世界 | `scripts/sim/world.gd` | v1 默认地图生成、网格/占位、`can_walk`/`get_tile_info`/`get_brush_tiles`、浆果/木材再生、地形/矿点/食物/蓝图编辑、`can_place_house` | `constants`、`entities`、`hash`、`content_registry`、`economy`、`technology`、`events`；经 `sim.*` 调用人口/寻路 | 区域/Chunk、大世界生成、群系行为（P0-World B1/B3） |
| 寻路 | `scripts/sim/pathfinding.gd` | 加权 A*/Dijkstra、最近食物/木材、`advance_path` | `constants`、`entities`、`content_registry`、`world`；`sim.person_tile`（人口） | 空间索引/分层路网（P0-World A6） |
| 科技/时代 | `scripts/sim/technology.gd` | 科技状态/研究、知识产出、时代条件/推进 | `constants`、`events`、`content_registry`；经 `sim.*` 读取建筑/人口/库存 | Faction 级科技/科技扩散（P2 G1） |
| 经济 | `scripts/sim/economy.gd` | 木材/矿石库存与容量、仓库/建筑计数、采集/建造/迁入修正、建筑名称/成本 | `constants`、`content_registry`、`technology`（has_tech） | 生产链/贸易/市场（P1/P2） |
| 人口 | `scripts/sim/population.gd` | 居民记录/命名、完整 v1 AI 状态机（采集/建造/采矿/进食/睡眠/闲逛）、迁入、死亡、造人、蓝图认领、矿点作业 | `constants`、`entities`、`hash`、`content_registry`、`world`、`pathfinding`、`economy`、`technology`、`time`、`events` | 生命周期/职业/种族差异行为（P1 D1–D3/E2） |
| 调度器 | `scripts/sim/scheduler.gd` | 多速率确定性调度、pause/speed/step、状态导出/恢复 | `constants` | 日历/季节语义、区域/个体数据 |
| RNG 流 | `scripts/sim/rng_streams.gd` | `main`（= `sim.rng`）与命名流、种子派生、状态存取 | `hash` | 实验记录工具（测试用种子写报告） |
| 存档 | `scripts/sim/save.gd` | 版本化文档构建/校验/应用、精度安全 JSON 编解码、原子写盘 | `constants`、`entities`、`content_registry`；经 `sim._rngs`/`sim._scheduler` 访问状态 | 存档版本迁移实现（I3）、云存档 |
| 地图布局常量 | `scripts/sim.gd` 中 `WATER_BODIES`/`FOREST_BLOBS`/`MEADOW`/`INITIAL_HOUSE`/`INITIAL_BUSHES`/`MOUNTAIN_RIDGES` | v1 默认 48×30 地图布局（仍通过 `Sim.*` 兼容导出） | — | 大世界生成（P0-World B1） |
| 内容数据 | `data/*.json` | `tech.json`/`eras.json`/`tools.json`/`terrain.json`/`buildings.json`/`names.json` | schema v1 | 行为逻辑 |

**依赖说明**：模块之间能直接 `preload` 的方向是：`population → world/pathfinding/economy/technology/time/events`、`world → economy/technology/events`、`pathfinding → world`、`economy → technology`、`technology → events`；其余跨模块调用经传入的 `sim` 门面，避免循环 preload。`sim.gd` 可 `preload` 所有模块；模块**不得** `preload sim.gd`（否则循环）。

---

## 3. Sim 门面与兼容 API

### 3.1 现有消费者依赖（全部保持）

- 生命周期/时钟：`Sim.new()`、`sim.simulate(dt)`、`sim.reset()`、`sim.jump_time()`；`sim.advance_time(dt)`、`sim.regrow_berries(dt)`、`sim.regrow_wood(dt)` 仍可用（转发模块）。
- 世界/常量：`world`、`COLS`、`ROWS`、`TILE`、`VIEW_W`、`VIEW_H`、`SIM_STEP`、`terrain_rev`、`get_tile_info`、`get_brush_tiles`、`is_terrain_tool`、`paint_terrain_tiles`、`paint_ore_tiles`、`place_food_at_tile`、`can_walk`、`walk_cost_at`、`is_porch_or_work`、`_in_bounds`、`hash01`、`count_berries_now`、`recount_berries`。
- 实体：`persons`、`houses`、`sites`、`structures`、`person_by_id`、`house_by_id`、`site_by_id`、`structure_by_id`、`house_map`、`structure_map`、`site_map`、`person_at_tile`、`person_tile`、`rebuild_occupancy`、`Tile`/`Person`/`House`/`Structure`/`Site`（现为 `entities.gd` 内部类的兼容别名）。
- 状态/规则：`total_berries`、`wood`、`stone`、`iron`、`knowledge`、`era`、`researched_techs`、`current_research`、`research_progress`、`day`、`tod`、`sim_time`、`logs`、`pending_toasts`、`rng`、`compute_stats`、`get_person_state_info`、`get_person_work_target`、`knowledge_rate`、`has_tech`、`get_era_requirements`、`can_advance_era`、`advance_era`、`start_research`、`get_tech_status`、`tech_count_in_era`、`era_techs_done`、`techs_for_era`、`wood_capacity`、`total_wood`、`wood_reserve_target`、`personal_cap`、`chop_time`、`build_time`、`base_storage`、`warehouse_storage`、`berry_regrow_time`、`population_cap`、`migration_per_dawn`、`migration_hunger_limit`、`homeless_count`、`avg_hunger`、`structure_count`、`storehouse_count`、`tower_count`、`ore_target_for`、`ore_stock`、`ore_label`、`mine_ore_summary`。
- 时间：`DAY_LENGTH`、`NIGHT_LENGTH`、`CYCLE`、`START_TOD`、`NIGHT_ALPHA`、`format_clock`、`is_night`、`get_phase`、`darkness_at`、`hour_at`。
- 其他：`TOOL_IDS`、`TECH_DEFS`、`TECH_ORDER`、`ERA_DEFS`、`ERA_NAMES`、`can_place_house`、`place_blueprint_at_tile`、`spawn_person_at_tile`、`NAMES`、`TERRAIN_TOOLS`（以及 v1 的 `MOUNTAIN_WALK_COST`、`WOOD_COST`、`STOREHOUSE_COST`、`TOWER_COST`、`MINE_COST` 等常量）；上述常量全部仍可 `Sim.X`/`sim.X` 访问。
- 测试/`main.gd` 直接写入的状态字段（如 `sim.wood = 10`、`sim.knowledge = 80.0`、`sim.day`）保持普通字段语义；`sim.rng.seed = ...` 仍有效。

### 3.2 目标契约（已实现）

- **保留**：上节全部 API/字段/常量；`main.gd` **零改动**（已核对 `git diff v1-baseline -- scripts/main.gd` 为空）。
- **内容镜像**：`TECH_DEFS`/`TECH_ORDER`/`ERA_DEFS`/`ERA_NAMES`/`TOOL_IDS`/`TERRAIN_TOOLS`/`NAMES`/`WOOD_COST`/`STOREHOUSE_COST`/`TOWER_COST`/`MINE_COST` 现为 `Sim` **静态变量**（由 `data/*.json` 加载），用法与 v1 相同；值/顺序与 v1 基线一致（`test_core.gd` 断言）。
- **新增调度门面**：`register_system(id, hz, callback, order=0)`、`unregister_system(id)`、`has_system(id)`、`system_count()`、`get_systems()`（按执行顺序返回 `{id,hz,order,ticks,acc}` 副本）、`get_scheduler()`、`set_paused(bool)`、`is_paused()`、`set_speed(mult)`、`get_speed()`、`step_once(dt=SIM_STEP)`。
- **新增 RNG 门面**：`set_seed(base)`、`get_seed()`、`rng_stream(name)`、`set_stream_seed(name, value)`。
- **新增存档门面**：`to_save_dict()`、`load_from_save_dict(doc)`、`save_game(path)`、`load_game(path)`；均返回 `{ok: bool, reason: String, ...}`（`save_game` 另含 `path`/`bytes`）。
- **新增内容门面**：静态 `Sim.reload_content()`（重载 `data/*.json` 并刷新镜像，返回 `{ok, errors}`）；`Content` 模块的访问器见第 4 节。
- **弃用/迁移**：无破坏性改名；原 `Sim.TECH_DEFS` 等从常量变为数据驱动的静态变量（同一访问写法）；原 `_log`/`_toast` 仍可用（写 `logs`/`pending_toasts`）。后续若废弃方法，须先在本契约记录并由 Lead 同意。
- **`main.gd` 需要的改动**：无。
- **模块导入示例**：

```gdscript
const Sim = preload("res://scripts/sim.gd")
const Content = preload("res://scripts/sim/content_registry.gd")
const Scheduler = preload("res://scripts/sim/scheduler.gd")

var sim = Sim.new()
sim.set_seed(20261229)                 # 确定性基种子
sim.register_system("p1.needs", 2.0, func(dt): pass)  # 定频 2 Hz
sim.simulate(Sim.SIM_STEP)             # v1 兼容路径（30Hz 调用约定）
```

---

## 4. 内容注册表与数据 schema

- **格式/目录**：`res://data/*.json`（UTF-8 JSON），每个数据集带 `"version": 1`。当前文件：`tech.json`、`eras.json`、`tools.json`、`terrain.json`、`buildings.json`、`names.json`。
- **加载/校验/错误报告**：`Content.ensure_loaded()`（幂等）、`Content.reload_all()` / `Sim.reload_content()`；返回 `{ok, errors}`；加载失败在 `Content.get_errors()` 保留可读错误（缺文件/空文件/JSON 行号与消息/`version`/字段类型/必填项/重复 id/未知科技前置/前置循环/时代编号不连续/工具与地形引用/建筑 kinds 与 defs 一致性/名字重复等）。`Content.validate_dataset(kind, data)` 返回 `{ok, errors, value}` 且**不修改**已加载内容。
- **ID 稳定性**：科技 `gathering/carpentry/storage/farming/writing/machinery/law`、时代 1–3、地形 `grass/forest/water/mountain`、工具 `inspect/grass/forest/water/house/food/person/mountain`、建筑 `house/storehouse/tower/mine` 不变；`eras.json` 的 names/defs 键为十进制字符串，加载后转为 `int`；`tech.json` 的 cost/era 加载为 int、time 为 float。
- **已迁移的当前定义**：7 科技（name/era/icon/cost/time/prereqs/effect）、3 时代（name/kicker/image/tagline + names）、8 工具与地形工具子集、4 地形（name/verb/walk_cost/buildable）、4 建筑（name/cost）、18 个居民名字。
- **新增内容接入步骤**：改对应 JSON → `Sim.reload_content()`（工具/测试可 `Content.validate_dataset` 先校验）→ 运行测试。**不改核心逻辑**；但新内容的**行为**（新科技效果、新地形规则、新建筑行为）仍需代码扩展（P1/P2 任务），P0 不自动解释未知效果字段——`tech.effect` 是展示文案，效果仍按科技 id 写在 `economy/technology/population` 中（v1 既有 id）。新增建筑 kind/地形 id 会被 schema 接受，但行为路径需后续实现。
- **已预留但未实现**：群系/种族/职业/配方/事件/季节/区域等数据集；建议新增独立文件并沿用 `version` + `defs` + 校验模式，由 P0-Data/P1 按任务拥有；`terrain.json`/`buildings.json` 已允许额外字段（会被保留），供 B3/E1 扩展。
- **示例**（科技 + 加载）：

```json
{"version":1,"order":["gathering","carpentry"],"defs":{
  "gathering":{"name":"采集术","era":1,"icon":"axe","cost":10,"time":15.0,"prereqs":[],"effect":"砍树时间 -25%……"}
}}
```

```gdscript
var r := Sim.reload_content()                # {"ok": bool, "errors": [...]}
var d := Content.tech_def("gathering")       # {"name","era","icon","cost","time","prereqs","effect"}
var ok := Content.validate_dataset("tech", some_data)["ok"]
```

---

## 5. 时间与 tick 契约

- **单位/基础 tick**：模拟时间单位=秒；v1 调用约定 `SIM_STEP = 1/30`（30 次/秒）；游戏内 1 天 = `CYCLE = 72s`（42s 白天 + 30s 夜晚），`START_TOD=9.0`；`day`/`tod`/`sim_time` 语义不变。**P0 不实现** 100 天一年/25 天一季/3 天成年等 P1 参数。
- **v1 兼容路径**：`sim.simulate(dt)` → `_scheduler.advance(dt)`；6 个核心系统以 `hz=0` 连续系统注册，顺序：`core.time`(order 10，先 `sim_time += dt` 再 `advance_time`) → `core.berries`(20) → `core.wood`(30) → `core.knowledge`(40) → `core.research`(50) → `core.population`(60，先复制 `persons` 快照再逐个更新)。默认 `paused=false`、`speed=1.0`，故旧调用语义/顺序逐字节保持（黄金轨迹验证）。
- **频率注册**：`sim.register_system(id, hz, callback, order=0)`；`hz==0` 连续（每次 `advance`/`step_once` 以当前 dt 调用一次）；`hz>0` 定频（累积 dt，每满 `1/hz` 调用 `callback(1/hz)`）。`callback` 形如 `func(dt: float)`。`id` 全局唯一；`order` 越小越先执行。
- **确定性执行顺序**：一次 `advance/step_once` 开始时对系统表做快照；按 `(order 升序, 注册序号升序)` 依次执行；每个系统先把本步应触发的所有 tick 连续执行完，再轮到下一系统；同 order 先注册先执行；注销后重新注册排到同 order 末尾；回调整改注册从下一次调用生效。`reset()` 清零 `acc/ticks` 但保留系统注册。
- **暂停/加速/单步/跳时**：`set_paused(true)` 后 `simulate(dt)`/`advance` 不推进任何系统（`sim_time` 不变）；`set_speed(mult>0)` 仅缩放 `advance` 的实时 dt（effective=dt×mult）；`step_once(base_dt=SIM_STEP)` 无视暂停/速度，精确推进 base_dt 的模拟时间（暂停时单步调试）；`jump_time()` 语义保持 v1（直接改 `tod/day`，触发日志/唤醒/迁入），不重置调度累积器。
- **累积器边界**：`acc + 1e-9 >= period` 触发；`acc -= period`，近 0 负值归零；单次调用每系统最多 `MAX_TICKS_PER_CALL=4096` 个 tick，剩余累积器留待后续调用。相同调用序列（相同 dt 列表、相同注册/操作顺序）逐 tick 可复现；不同分块方式可能改变同一时间窗内跨系统的交错顺序（但同一调用序列下完全确定）。
- **与 P1 的接口**：个体需求/决策用 `register_system("population.needs", 2.0, cb, 100)`（1–5 Hz）；生产/搬运用 `1.0 Hz`（order 110 左右）；生态用更低 hz（如 1/60 Hz 或按游戏分钟换算）或由 P1 以粗 dt 注册；季节/年由 P1 在 `time.gd`/日历扩展中实现（当前 `day/tod` 接口保留）。P1 若替换 v1 核心人口系统：`unregister_system("core.population")` 后按新频率注册；注意保持任务三/存档兼容并在报告中说明。
- **与 P0-World 的接口**：A5 区域/全图个体调度可作为新系统注册，建议 id 前缀 `region.<region_id>.<system>`、order ≥ 200；区域容器/字段由 P0-World 新增（不改 `persons` 真实实体承诺）；A6 可在 `pathfinding.gd` 之上/旁新增索引；I2 压测用 `get_systems()`/`SIM_STEP` 采集 tick 耗时。存档按系统 id 保存 `acc/ticks`（回调由运行时代码重新注册）。
- **已知限制/未实现**：无全局固定大 tick 的"按时间排序跨系统交错"；无 worker 线程；无区域/实体级注册助手；无季节/年历；回调不能序列化；`step_once` 不影响暂停/速度状态；`simulate(0)` 会执行连续系统（hz>0 不前进）；负 dt/NaN 被调度器忽略。

---

## 6. 随机与确定性

- **流划分**：`main` 流 = `sim.rng` 本体（v1 兼容，闲逛目标/迁入/造人继续用它）；其他流按需求命名（建议 `population`、`ecology`、`region.<id>` 等），通过 `sim.rng_stream(name)` 取得独立 `RandomNumberGenerator`。各流对象互不共享。
- **种子来源/读写**：默认 `Sim._init()` 调用 `rng.randomize()`（v1 默认随机）；确定性实验/测试用 `sim.set_seed(base)` 设置基种子并重播所有已存在流：`main.seed = base`，其他流 `seed = (base + stable_hash(name)) & 0x7FFFFFFF`；`sim.get_seed()` 读取基种子。`sim.set_stream_seed(name, value)` 单独重播某流。v1 写法 `sim.rng.seed = X` 仍只影响 main 流（与 v1 行为一致）。
- **禁用全局随机**：模拟层禁止 `randi()`/`randf()`/`randf_range()`/`randi_range()`/`randomize()`（`rng_streams.gd` 与 `Sim._init` 的默认 `rng.randomize()` 除外）；`tests/test_core.gd` 有静态检查。世界生成噪声用 `hash.gd` 的确定性 `hash01`（非运行时随机）。
- **复现实验**：记录 `get_seed()`（或 `sim.rng.seed`）、操作序列（含 `simulate(dt)` 的 dt 序列、神之手操作、`set_paused/set_speed/step_once`）与 P0 版本；或直接保存/读档（第 7 节）继续。`tests/test_core.gd` 的同种子/同操作确定性断言与 `docs/04` 记录命令/耗时/种子。
- **与现有 `sim.rng` 兼容**：`sim.rng` 仍是同一 `RandomNumberGenerator` 对象（读档也保持对象身份）；现有测试的 `sim.rng.seed = ...` 写法保持有效；v1 的随机调用点未改。

---

## 7. 存档/读档

- **入口**：`sim.to_save_dict()` / `sim.load_from_save_dict(doc)`（内存态）；`sim.save_game(path)` / `sim.load_game(path)`（文件，`user://` 或绝对/相对路径；写临时文件后重命名替换）；返回 `{ok, reason, ...}`。
- **格式/版本**：文档 `{format:"micro-genesis-sim-save", version:1, content_schema:1, ...}`；文件为 UTF-8 JSON，另加精度安全包装：`{"$float": "<8 字节 IEEE754 double 的 base64>"}`、超 2^53 整数 `{"$int":"<十进制>"}`、`{"$vec2i":[x,y]}`；读档还原精确类型。**不要**改回直接 JSON 数字存浮点（Godot JSON 会丢精度，已实测）。
- **包含状态**：`world`（cols/rows + 全部 tile 字段：terrain/berries/berry_cap/bush/regrow/wood_left/wood_cap/wood_regrow/ore_kind/ore/ore_cap）、`time`（day/tod/sim_time/terrain_rev）、`resources`（wood/stone/iron/knowledge/era/researched_techs/current_research/research_progress/total_berries）、`ids`（next_house_id/next_structure_id/next_site_id/next_person_id/name_cursor）、`houses`、`structures`、`sites`（含 owner/progress/kind/is_blueprint/wood_required/wood_paid/wood_announced/no_wood_logged）、`persons`（全部字段含 path/food_target/wood_target/held_*/ore_*/mine_id/home_id/site_id/target_house_id/inside/各类 timer/last_*_log/warned*）、`logs`、`pending_toasts`、`rng`（base_seed+各流 seed/state）、`scheduler`（paused/speed/各系统 acc/ticks）。派生 `house_map/structure_map/site_map` 不入档，读档后 `rebuild_occupancy()` 重建。
- **读档后继续一致性**：`tests/test_core.gd` 断言内存/文件 round-trip 后 `to_save_dict()` 规范签名一致；读档对象与未读档对象继续模拟相同步数后签名一致；同状态二次写盘逐字节一致。
- **错误处理**：缺文件/空文件/JSON 损坏/format 不符/version 过高/version 过低（P0 不做迁移）/content_schema 不一致/缺字段/地图尺寸不匹配/字段类型错误/未知地形/未知科技/未知建筑/重复 id 等返回可读 `reason`；应用前完整校验，失败不改变当前 sim。`Content` 数据版本由 `content_schema` 锁定。
- **未来扩展点/迁移**：P0-Data/P1 新增持久状态（区域、势力、种族、生态、职业等）时：(1) 在 `Save.build_document`/`apply_document` 增加字段；(2) 同步提升 `VERSION`（并对旧档写迁移分支，I3 负责完整迁移）；(3) 涉及内容 ID 变化时同步 `content_schema`/内容迁移；(4) 新系统若需恢复累积器/ticks，自行用 `sim._scheduler` 状态或扩展调度导出（保持按 id 匹配）。**不要**把运行时回调/临时 UI 状态写入存档；`main.gd` 的 UI 选择/工具等不保存。
- **安全/性能**：写盘先 `.tmp` 再替换，避免半写档；不读任意路径以外的输入；存档为人工可读 JSON 但较大（约 0.25–0.5 MB/局）；无并发/压缩。

---

## 8. 事件、日志与命令

- **日志/Toast**：`sim.logs`（最新在前 `{text,type,time}`，最多 30 条）与 `sim.pending_toasts`（`{text,tone}` 队列）结构不变；写入口 `Events.log(sim,text,type="info")` / `Events.toast(sim,text,tone="info")`；`Sim._log`/`Sim._toast` 保留为兼容转发。表现层继续读取并清空 `pending_toasts`。
- **事件总线/命令队列**：P0 **未实现**；扩展点：新系统可继续用 `logs`/`toasts` 产生可读记录，若需结构化事件/命令（P2 G3、P1 观察台因果链、神之手命令层），建议新增独立 `sim.events`（结构化队列）与命令 API，不破坏 `logs`/`pending_toasts`；顺序遵循调度系统的执行顺序与调用序列，保持确定性。
- **神之手 → 模拟入口**：保持现有 `paint_terrain_tiles`、`paint_ore_tiles`、`place_food_at_tile`、`place_blueprint_at_tile`、`spawn_person_at_tile`、`jump_time` 等直接方法（v1 行为）；P0 不新增命令层。未来 GUI/其他会话可在此基础上加包装，但应记录到事件/日志。
- **事件顺序/确定性**：所有 `Events.log/toast` 在调用线程按既定顺序追加；不依赖全局随机（日志文本含时间来自 `format_clock()`，确定性）。

---

## 9. 扩展点（P0-Core 只留接口，不实现）

| 未来模块 | 接入点/约定 | 由谁实现 | 备注 |
| --- | --- | --- | --- |
| 区域/Chunk/全图个体调度 | 新增 `scripts/sim/regions.gd`；Sim 新增区域容器字段/门面；调度 `register_system("region.<id>.<sys>", hz, cb, order≥200)` | P0-World A5 | 区域是空间/调度单位；个体仍真实存在；须扩展存档/接口契约 |
| 空间索引/分层寻路 | 在 `scripts/sim/pathfinding.gd` 旁新增索引模块或扩展 `Paths`；保持 `sim._bfs` 等现有签名 | P0-World A6 | 不改变 `advance_path` 语义；新 API 写入契约 |
| 大世界生成/群系/资源数据 | 替换 `World._generate_tiles` 实现；新增 `data/biomes.json` 等 + registry 校验；地图布局常量交由 B1 替换 | P0-World B1/B3 | `terrain.json` 可加额外字段；`buildable`/`walk_cost` 已数据驱动 |
| 势力/聚落状态与归属 | 新增 `scripts/sim/faction.gd`；Sim 预留 `factions`/`settlements` 容器与门面；v1 全局 `wood/knowledge/era` 迁移为 settlement 字段时保留兼容转发 | P0-Data F1 | P0 不替其定字段；`Faction/Settlement` 需含归属/库存/科技/领土 |
| 三族定义/差异 | 新增 `data/races.json`（schema 同模式）；行为在 P1 E2 进入 `population/economy/technology` 或系统 | P0-Data E1 / P1 E2 | P0 不跨族通婚/混血；成年 3 游戏日等数值留 P1 |
| 生态（资源账户/土壤/水/季节/动物） | 新模块 `scripts/sim/ecology.gd`；低 hz 注册；资源账户/守恒由 C1/C2 实现；季节在 `time.gd` 日历扩展 | P1 C1–C4/B2 | 不要提前实现动物/季节行为；`data/terrain.json` 可扩字段 |
| 个体（需求/生命周期/工作/生产链） | 扩展 `population.gd` 或新增系统；P1 D1–D3；保留 v1 状态字符串作为兼容表现 | P1 D1–D3 | 新系统用命名 RNG 流；工作/日程/关系独立扩展 |
| 观察台/地图模式/镜头 | 只读 `sim` 状态/日志；`main.gd` 表现层扩展；新面板数据门面写契约 | P1 H1–H3 | 不把 UI 状态写进 sim；不改存档 UI 状态 |
| 日志/编年史/事件 | P2 G3 新增结构化事件/编年史模块与存档字段 | P2 G3 | 兼容现有 logs/toasts |
| 存档迁移 | `save.gd` 的 `VERSION` 分支迁移器 | P1 I3 | P0 仅拒绝旧版本并给可读原因 |
| 调试/性能 | `get_scheduler()/get_systems()/SIM_STEP/step_once` + 测试工具 | P1 A7 / P0-World I2 | 不破坏 v1 30Hz 调用路径 |

---

## 10. 兼容与验证门槛

- **v1 测试基线**：`tests/test_sim.gd` **206/206**；`tests/test_ui.gd` **126/126**（2026-12-29；UI 窗口测试耗时受环境帧率影响，约 19–108 s，同一环境下 v1 基线 worktree 也约 103 s，非本轮代码回归）。
- **新增测试**：`tests/test_core.gd` **131/131**（约 12–16 s，headless），覆盖：模块基础/无全局随机、内容加载与 20+ 校验用例、新增数据无需改代码、调度器频率/顺序/累积/暂停/单步/加速/导出恢复/Sim 集成/确定性、独立 RNG 流与 seed 重播、内存与文件存档 round-trip/继续模拟/同状态逐字节/合并错误路径、性质与 144 s 长跑不变量。
- **命令**：

```powershell
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_core.gd'
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\creative\micro-genesis-godot' --quit-after 6000 --script 'res://tests/test_ui.gd'
```

- **`main.gd` 改动**：无（零改动）。
- **性能**：受控基准（27000 步 × 3 次，1 个 3 人初始世界，900 游戏秒）：P0 终态 ~15.6–16.1 s vs v1 基线 ~15.2–15.4 s，比值 **1.02–1.05×**（优化前曾为 ~1.25×，通过模块内直调与再生循环缓存消除）。测试套件耗时有机器波动；详见 `docs/04`。
- **已知回归风险**：模块内局部变量为弱类型（为了规避 Variant 推断），静态检查变弱；数据文件若被手改坏会启动报错（已给可读错误）；调度器不同步长分块会改变跨系统交错顺序；UI 测试耗时环境相关；未做 500 人压测（I2）。

---

## 11. 决策记录与开放问题

| 日期 | 决策/问题 | 结论/理由 | 影响 |
| --- | --- | --- | --- |
| 2026-12-29 | 模块拆分方式 | `scripts/sim/` 下按领域拆模块；模块以 `sim` 门面互调/无环 preload；`sim.gd` 保留兼容转发 | 所有外部消费者无需改动；新增领域可并行 |
| 2026-12-29 | 数据格式 | JSON + 纯 GDScript 注册表/校验（无外部依赖）；数值类型加载时归一化 | 新增内容改数据；schema v1 |
| 2026-12-29 | 调度器语义 | hz=0 连续兼容 v1；hz>0 定频；order+注册序号排序；每步快照；speed 仅缩放 advance；step_once 无视暂停 | 确定性可测；P1 可接入分频 |
| 2026-12-29 | 存档浮点精度 | 不用 JSON 原生数字；double 以 8 字节 base64 编码、大整数以字符串编码 | 精确 round-trip；文件稍大；P1 需沿用编解码 |
| 2026-12-29 | RNG | main 流=sim.rng 兼容；其他流命名派生；set_seed 重播全部流；保存各流 seed/state | v1 随机行为不变；P1 各系统独立流 |
| 2026-12-29 | 开放问题（留给 Lead/P1） | (1) 模块 `sim` 参数改为强类型接口的时机；(2) `Sim.TECH_DEFS` 等静态镜像是否保留到 P1；(3) 存档版本迁移策略在 I3 的具体实现；(4) 既有全局 `wood/knowledge/era` 迁移到 Faction/Settlement 的兼容层方案；(5) UI 测试耗时的环境差异统计方法 | 不阻塞 P0 验收 |

---

## 12. 评审

- **P0-Core 填写完成日期**：2026-12-29
- **Lead/集成评审日期与结论**：已通过评审，可进行下一步任务。
- **对 P0-World/P0-Data/P1 的接入通知**：P0-Core 已放行；P0-World 已于 2026-12-29 通过 Lead 验收，接口补充见 §13；P0-Data（F1/E1）与 P1 可按 §13 接入。

---

## 13. P0-World 接口补充 addendum（已批准 2026-12-29）

> 本节为 P0-World（A5/A6/B1/B3/I2）在验收后并入的接口补充；不改变 §1–§12 已承诺的 legacy 行为。完整交付与证据见 [docs/06](06-p0-world-report.md)。

### 13.1 模式与实例尺寸

- `Sim.new()` 仍为 legacy 48×30（默认，兼容 v1）；大世界显式创建：
  ```gdscript
  var sim = Sim.new()
  sim.configure_big_world({"seed": 20261229, "population": 500, "population_hz": 5.0, "ecology_hz": 1.0, "housing": "grid"})
  # 或 configure_world_mode("big", options) / configure_world_mode("legacy")
  ```
- 新增可读实例字段：`cols`、`rows`、`world_mode`（`legacy`/`big`）、`world_seed`、`world_config`、`regions`、`region_of_tile`、`biome_map`、`is_big_world()`。`Sim.COLS/ROWS` 常量保持 48/30。
- 大世界固定 6 区、3×2、48×30/区、总 144×60；区域元数据来自 `data/regions.json`，群系约束来自 `data/biomes.json`（经 `Content.BIOME_DEFS/REGION_DEFS` 加载、校验）。

### 13.2 区域/空间/寻路 API

- 区域：`get_region(i)`、`region_count()`、`region_key(i)`、`region_at_tile(x,y)`、`region_at_point(px,py)`、`region_adjacency()`、`region_path(from,to)`、`persons_in_region(i)`、`person_region(p)`、`biome_at(x,y)`、`world_generation_summary()`。
- 空间索引：`spatial_rebuild()`、`spatial_query_rect(...)`、`spatial_query_radius(...)`、`spatial_nearest_person(...)`、`spatial_stats()`；大世界 `person_at_tile` 使用派生索引，legacy 保持原逐个扫描。
- 路径：`find_path/find_food_path/find_wood_path`；大世界使用区域图约束 A*（同区/区域序列，失败回退全图），成本由 biome `walk_cost` 决定（水域不可走、山地 2×、湿地/丘陵 1.5×）；legacy 保持原全图 A* 与 `advance_path` 语义。

### 13.3 多速率与 500 人调度

- 大世界默认：`population_hz=5`（`region.r0…r5.population`，order 210–215）+ `region.dispatch`（order 300，在区域 tick 后刷新下一步分区）；`ecology_hz=1`（`core.berries`/`core.wood` 降频，不停止生态）；hz>0 时 6 个区域首 tick 错开到 6 个 30Hz 帧。`population_hz=0` 回到每步连续；legacy 仍 30Hz `core.population`。
- 500 个体验收/基准夹具：6 区 84/84/83/83/83/83 人、每个体配一座房（仅夹具，非 P1 家庭模型）；个体仍真实存储在 `persons`，逐个更新、不聚合、不按渲染状态跳过。
- 大世界 AI 范围收敛（已批准）：`_try_start_new_site` 只在个体当前区域选址；`person_at_tile` 使用 dispatch 刷新的空间索引。legacy 保持原行为。

### 13.4 存档

- legacy 存档仍 `version=1`、48×30，字段与原契约兼容；大世界 `version=2`，额外含 top-level `mode:"big"`、`world_seed`、`world_config`、`biomes`，`world.cols/rows=144/60`；区域矩形/邻接由 `regions.json` 重建。
- `Save.VERSION=2`、`LEGACY_VERSION=1`；`apply_document` 接受 1/2，拒绝未知/过高版本；I3 迁移未实现。大世界存档 round-trip、读档后继续模拟一致已由 `tests/test_world.gd` 验证；`hz>0` 读档区域快照按当前站位重建，跨读档相位一致性未做逐字节断言。

### 13.5 测试与基准入口

- 新增 `tests/test_world.gd`（B1/B3/A5/A6/存档）、`tests/bench_world.gd`（I2）；v1 回归 `test_sim 206`、`test_core 131`、`test_ui 126` 保持通过。
- 500 人基准（Godot 4.7.2、seed 20261229、60s/900s、6 区、144×60）：5Hz 默认 60s 均值 1.43ms、p95 5.44ms；900s 均值 2.54ms、p95 6.08ms（500 全部存活）；30Hz 60s 均值 4.20ms、p95 7.53ms；最坏 storehouse 选址/长跑寻路 68–282ms，需 P1 优化。详见 docs/06 §3 I2。
- 测试环境注意：DSH 沙箱下需将 `APPDATA` 指向工作区可写目录，文件存档测试才能访问 `user://`。

---

## 14. P0-Data 接口补充 addendum（已批准 2026-12-30，随 R0 验收）

> 本节为 P0-Data（F1 势力/聚落状态模型 + E1 三族数据）验收通过后并入的接口补充；不改变 §1–§13 已承诺的 legacy 行为。完整交付与证据见 [docs/08](08-p0-data-report.md)，审核记录见 [docs/09 §9](09-p0-data-review.md)。

### 14.1 I-D01 势力/聚落容器与门面 API

- `Sim` 新增 `factions`、`settlements`（`Dictionary`，id → `Faction`/`Settlement`）、`next_faction_id`、`next_settlement_id`；常量 `DEFAULT_FACTION_ID=1`、`DEFAULT_SETTLEMENT_ID=1`，访问器 `default_faction_id`、`default_settlement_id`、`default_faction()`、`default_settlement()`。
- 创建/分配：`create_faction(opts)`、`create_settlement(opts)`、`assign_person_to_settlement(p, sid)`、`assign_house_to_settlement(h, sid)`、`assign_structure_to_settlement(st, sid)`、`assign_site_to_settlement(s, sid)`、`set_person_race(p, race_id)`。
- 查询：`faction(id)`、`settlement(id)`、`faction_count()`、`settlement_count()`、`faction_members(fid)`、`settlement_members(sid)`、`faction_population(fid)`、`settlement_population(sid)`、`faction_race_counts(fid)`、`settlement_race_counts(sid)`、`faction_stats(fid)`、`settlement_stats(sid)`、`faction_structure_count(fid, kind)`、`settlement_wood_capacity(sid)`、`faction_has_tech(fid, tech_id)`、`has_extended_faction_state()`、`rebuild_affiliation_indexes()`。
- 全局兼容：`sim.wood/stone/iron` 属性转发默认聚落；`sim.knowledge/era/researched_techs/current_research/research_progress` 属性转发默认势力；legacy 调用写法不变。
- 默认势力/聚落承载 legacy 状态；**运行时 AI/科技 tick 仍只驱动默认势力/聚落**，多势力行为留给 P1/P2。

### 14.2 I-D02 实体归属字段

- `Person` 新增 `race_id`（默认 `"human"`）、`settlement_id`、`faction_id`（默认 1）；`House`/`Structure`/`Site` 新增 `settlement_id`/`faction_id`（默认 1）。新实体、重置与读档经归属登记/`rebuild_affiliation_indexes()` 规范化。

### 14.3 I-D03 存档版本策略

- `Save.VERSION=3`、`BIG_VERSION=2`、`LEGACY_VERSION=1`；无扩展状态时 legacy 仍写 v1、big 写 v2（保持 `test_core`/`test_world` 版本断言）；存在扩展状态（多势力/聚落、领土、非默认归属/种族等）写 **v3**；读档接受 1/2/3，拒绝高于 3。
- v3 新增 `factions`/`settlements`（完整字段）、`ids.next_faction_id`/`ids.next_settlement_id`、实体 `race_id`/`settlement_id`/`faction_id`；`resources` 仍写默认势力/聚落权威值。
- 读档校验：势力/聚落 id 唯一与引用、默认 id 存在、区域索引、实体归属一致、race/tech/era 合法，以及 **区域交叉校验**——同一区域至多被一个势力声明、同一势力 `region_ids` 不重复、`Settlement.region_id != -1` 时区域归属必须等于聚落 `faction_id`；失败返回可读 `reason` 且不污染当前状态。I3 迁移仍未实现。

### 14.4 I-D04 种族数据与访问器

- `data/races.json`（`version/order/default/defs`；human/fairy/orc）；`Content.RACE_ORDER/RACE_DEFS/RACE_DEFAULT`、`validate_dataset("races", ...)`、`race_def/race_ids/race_name/race_color/has_race/default_race_id`；`Sim` 镜像与 `Sim.race_def()` 等访问器。
- `Person.race_id`、`set_person_race(p, race_id)`、势力/聚落 `race_counts`/`settlement_race_counts`；数值均为原型/待平衡，P0 **不将数值接入行为**；无跨族通婚/混血/家庭/生育 API（留给 P1 E2/D2、P2 E3/G1/E4）。

### 14.5 I-D05 默认统计过滤

- `Economy.structure_count/storehouse_count/tower_count/wood_capacity/wood_reserve_target/total_wood/_active_sites_of_kind`、`Technology.knowledge_rate/has_tech`、`Population.homeless_count/avg_hunger` 增加可选 id 参数，默认取默认聚落/势力；`_add_person`/`_kill_person`/`_make_house_record`/站点与建筑创建登记归属/标签。
- 全局字段语义严格指向默认聚落/势力；其他势力状态经新 API 访问，运行时 tick 不自动驱动（P1/P2 扩展）。

### 14.6 I-D06 区域归属与领土

- API：`set_faction_region(fid, region_idx, owned=true)`、`set_settlement_region(sid, region_idx)`、`region_owner(region_idx)`、`Faction.region_ids`、`Settlement.region_id`（-1 = legacy/跨区）。
- 不变量：同一区域同一时刻至多属于一个势力；聚落 `region_id != -1` 时区域归属必须等于聚落 `faction_id`；区域上不得存在他势力聚落。统一校验 `_settlement_in_region()`/`_check_region_claim()`。
- `create_faction({"region_ids": ...})` 拒绝已属他势力/有聚落区域且整体失败（不推进 id/不部分写入）；`set_faction_region(false)` 在本势力仍有聚落时拒绝；`create_settlement` 所有校验先于区域归属/写入（失败无副作用，F1-R2）；纯无主且无聚落区域可自动归属；v3 读档执行上述交叉校验。
- 已知限制：按区域索引（非逐格）；`assign_person_to_settlement` 不迁移 `home_id`/房屋（P1 D2 定义搬迁规则）。

### 14.7 I-D07 预留容器

- 默认名称常量（"初始势力"/"初始聚落"）；`Faction.culture`（默认 `"human"` 占位）、`Faction.relations`、`Faction.tags`、`Settlement.tags` 预留；不实现外交/文化行为；P2 E4 定义独立文化 id。

### 14.8 兼容与验证门槛

- `scripts/main.gd` 零改动；`test_sim 206`、`test_core 131`、`test_world 97`、`test_ui 126` 保持通过；新增 `test_faction 137`、`test_data 63`，合计 **760/0**（R0 复跑）。
- 500 人/6 区/60s/5Hz 基准 PASS（R0 复跑 mean 1.5699ms、p95 5.9470ms、max 78.2490ms；500 人存活）。
- 不在 P0-Data 范围：多势力 tick/AI、外交/贸易/战争、种族行为、家庭/搬迁、逐格领土、UI 展示；由 P1/P2 基于本节接口扩展。
