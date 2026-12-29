# P0-Core 交接报告 v0.1

> 日期：2026-12-29 ｜ 状态：进行中（每个检查点更新）  
> 任务 ID：**A0、A1、A2、A3、A4、I1**  
> 依据：[P0-Core 任务文档](02-p0-core-brief.md) ｜ [接口契约](03-p0-core-interface-contract.md) ｜ [设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md)

## 1. 基线与 A0（M0）

### 1.1 环境

- 项目目录：`D:\creative\micro-genesis-godot`
- Godot：`D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`（4.7.2-stable，不升级）
- OS：Windows / PowerShell；git 2.49.0
- 日期：2026-12-29

### 1.2 v1 基线测试（2026-12-29）

模拟测试（headless）：

```powershell
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'
```

结果：**206 项通过 / 0 失败**，输出尾部 `SIM_SELFTEST passed=206 failed=0`，退出码 0，耗时约 **43.5 s**。

UI 测试（窗口模式，不加 `--headless`）：

```powershell
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\creative\micro-genesis-godot' --quit-after 6000 --script 'res://tests/test_ui.gd'
```

结果：**126 项通过 / 0 失败**，输出尾部 `UI_SELFTEST passed=126 failed=0`，退出码 0，耗时约 **19.5 s**。

> 说明：UI 测试会在被 `.gitignore` 忽略的 `captures/` 下生成截图；根目录 `preview-*.png` 未被本次测试修改。

### 1.3 A0 版本控制

- `git init -b main`；基线提交 `e9dde08b6732c4320433c840d49a6996352b9af2`（`[A0] import v1 playable baseline (206 sim + 126 UI tests green)`）。
- 基线 tag：`v1-baseline`（annotated）；改造分支：`p0/core`（从基线创建）。
- `.gitignore`：忽略 `.godot/`、`*.import`、`out/`、`*.tmp`、`*.bak`、`captures/*.png`；保留并提交 `captures/.gdignore`、`assets/**`、根目录 `preview-*.png`、`docs/**`。
- `.uid` / `.import` 策略：**提交** Godot 4.4+ 生成的脚本/资源 `.uid`（稳定身份、避免重新生成导致引用漂移）；**忽略** `*.import`（导入缓存元数据，本项目的图集/PNG 由运行时直接读取，可从源码重新生成）。`icon.svg.import`、`assets/**/*.import`、`preview-*.png.import` 不在仓库内。
- 提交工作树检查：`git status --short` 干净；无生成物、临时文件、个人配置、秘密入库。

### 1.4 基线阶段结论

- 与任务文档记录的 206 / 126 一致，无需停下报告 Lead 的基线不符。
- 下一步：按 M1（无行为变化的模块提取）开始 A1。

## 2. M1：无行为变化的模块提取（A1 第一刀）

新增 `scripts/sim/`：

| 文件 | 职责 |
| --- | --- |
| `constants.gd` | 规则数值常量（世界尺寸/节奏/居民/木材/矿石/知识/迁入）；`Sim` 以 `const X := Cfg.X` 全部兼容导出 |
| `entities.gd` | `Tile` / `Person` / `House` / `Structure` / `Site` 数据类；`Sim.Tile` 等为兼容别名 |
| `time.gd` | 时间/昼夜纯函数（`hour_at` / `format_clock` / `is_night` / `get_phase` / `darkness_at`）与时钟推进 `advance` / `jump` |
| `events.gd` | `logs` / `pending_toasts` 的写入（保持 v1 数据结构与 30 条上限） |
| `hash.gd` | 确定性 32 位哈希（`hash01` 逐位保持 v1）与稳定字符串哈希（供 RNG 流派生种子） |

`sim.gd` 保留 `Sim` 门面：字段、常量、方法签名不变，被提取方法改为转发；`main.gd` 未改动。

验证（2026-12-29）：

- v1 模拟测试 **206 / 0 失败**（约 41.4 s）；UI 测试 **126 / 0 失败**（约 18.0 s）。
- 额外行为黄金轨迹：固定种子 `424242` + 固定操作序列模拟 3600 步（120 游戏秒），逐步快照世界/实体/库存/科技/时间/RNG 状态；重构前后输出 **逐字节一致**（SHA-256 `87123483FD58EF074F36B80459728F151D32BA695B90CD4EC991FF35CE378CF2`）。该轨迹脚本为临时验证物，不进入交付。

下一步：M2（World/Pathfinding/Population/Technology/Economy 模块与门面）。

## 3. M2：A1 主体——领域模块与门面

`sim.gd` 从 3187 行降到约 906 行（保留状态字段、`reset`/`simulate` 编排、`compute_stats` 与全部兼容转发）；新增模块：

| 模块 | 行数 | 职责 | 主要依赖 |
| --- | --- | --- | --- |
| `scripts/sim/world.gd` | ~717 | v1 默认地图生成、网格/占位查询、资源再生、地形/矿点绘制、蓝图放置合法性、寻路成本 | `Cfg`、`Entities`、`Hashing`；经 `sim.*` 门面调用其他领域 |
| `scripts/sim/pathfinding.gd` | ~195 | 加权 A*/Dijkstra、最近食物/木材搜索、路径推进 | `Cfg`、`Entities`；`sim.*` |
| `scripts/sim/technology.gd` | ~155 | 科技状态/研究、知识产出、时代条件与推进 | `Cfg`、`sim.TECH_DEFS`/`sim.ERA_NAMES`（A2 后来自注册表） |
| `scripts/sim/economy.gd` | ~185 | 木材/矿石库存与容量、仓库/建筑计数、建造/采集/迁入修正、建筑名称/成本 | `Cfg`、`sim.has_tech()` |
| `scripts/sim/population.gd` | ~1448 | 居民记录/命名、完整 AI 状态机（采集/建造/采矿/进食/睡眠/闲逛）、迁入、死亡、造人、蓝图认领 | `Cfg`、`Entities`、`Hashing`；`sim.*` |

依赖方向：`sim.gd`（门面/状态）→ 领域模块；模块之间不互相 `preload`，统一经传入的 `sim` 门面互调，因此无循环 preload、无 Node/渲染/UI 依赖、无全局随机。模块内部保留与 v1 相同的函数名与逻辑，公开 API/字段/默认值不变；`main.gd` 零改动。

验证（2026-12-29）：

- v1 模拟测试 **206 / 0 失败**（约 52.8 s）；UI 测试 **126 / 0 失败**（约 19.1 s）。
- 黄金轨迹仍在固定种子与操作序列下 **逐字节一致**（860+ 行状态快照；SHA-256 同基线）。
- 说明：模拟测试耗时较基线 43.5 s 有波动（模块化增加一层静态转发调用）；待 M6 统一做性能对比记录。

## 4. 已知实现说明（M1/M2）

- 领域模块内的静态函数通过无类型 `sim` 参数访问门面；GDScript 无法从 `sim.*`（Variant）推断 `:=` 局部类型，因此模块内局部变量改为显式弱类型声明（行为与值类型不变；`_add_person` 的 `Person` 保留显式类型以满足 `Array[Vector2i]` 赋值）。未来如需恢复强推断，可在 `sim` 参数上引入接口类型。
- 模块方法仍保留在 `Sim` 上转发，因此外部消费者与测试无需改动；`Sim.Tile` 等类名为 `entities.gd` 内部类的兼容别名。

下一步：M3（A2 内容注册表 + 当前定义数据化）。

## 5. M3：A2 数据驱动内容注册表

新增 `data/`（JSON，均带 `"version": 1`）：

| 文件 | 内容 | 稳定 ID |
| --- | --- | --- |
| `data/tech.json` | 科技顺序与 7 项定义（name/era/icon/cost/time/prereqs/effect） | `gathering`、`carpentry`、`storage`、`farming`、`writing`、`machinery`、`law` |
| `data/eras.json` | 3 个时代名称与展示定义（kicker/image/tagline） | 时代 1/2/3 |
| `data/tools.json` | 工具顺序 `ids` 与地形工具 `terrain_tools` | `inspect`/`grass`/`forest`/`water`/`house`/`food`/`person`/`mountain` |
| `data/terrain.json` | 地形 name/verb/walk_cost/buildable | `grass`/`forest`/`water`/`mountain` |
| `data/buildings.json` | 建筑 kinds 与 name/cost | `house`/`storehouse`/`tower`/`mine` |
| `data/names.json` | 居民名字池 | — |

新增 `scripts/sim/content_registry.gd`：

- 静态加载入口 `ensure_loaded()` / `reload()`，返回 `{ok, errors}`；错误带文件与字段路径（如 `data/tech.json: tech.defs.gathering.time 必须是正数`）。
- 校验：缺文件/空文件/JSON 语法错误、`version`、字段类型与必填项、id 重复、tech 前置引用未知/自引用/循环、order 与 defs 一致性、era 编号连续且 names/defs 对应、地形/工具/建筑必需 v1 id 存在、建筑 kinds/defs 一致、名字重复等。
- 规范化：JSON 数字转回 v1 期望类型（科技 era/cost 为 int、time 为 float；时代键为 int 等），保证 `Sim.TECH_DEFS` / `Sim.ERA_NAMES` 与 v1 常量结构/类型一致。
- `validate_dataset(kind, data)` 供测试/工具校验任意数据，不污染已加载内容。
- 访问器：`building_name/cost/def`、`terrain_name/verb/walk_cost/def`、`tech_def`。
- 新增内容（在 schema 内）只需改 JSON：科技/时代/地形/工具/建筑/名字均可扩；行为仍由既有规则解释，新增**行为**需要代码扩展（P1 再设计）。

`Sim` 兼容导出改为加载注册表：`static var TECH_DEFS/TECH_ORDER/ERA_NAMES/ERA_DEFS/TOOL_IDS/TERRAIN_TOOLS/NAMES` 以及 `WOOD_COST/STOREHOUSE_COST/TOWER_COST/MINE_COST`（由 `buildings.json` 计算）；`_static_init()` 负责加载并镜像。`technology.gd`、`economy.gd`、`population.gd`、`world.gd`、`pathfinding.gd` 改为读注册表：

- 建筑名称/木材成本 ← `buildings.json`；蓝图合法类型 ← `BUILDING_KINDS`；
- 地形显示名/动词/移动成本 ← `terrain.json`（寻路步长由 `walk_cost × 10` 得出，值仍为山地 20 / 其他 10）；
- 地形工具集合 ← `tools.json`；居民名字池 ← `names.json`；科技/时代 ← `tech.json`/`eras.json`。

未迁移/保留：地图布局（`WATER_BODIES/FOREST_BLOBS/MEADOW/INITIAL_HOUSE/INITIAL_BUSHES/MOUNTAIN_RIDGES`）仍是 `Sim` 中的 v1 默认地图常量，由 P0-World B1 替换；规则数值（饥饿/速度/容量/目标等）留在 `constants.gd`；科技效果、建筑行为等规则仍由代码实现（P0 不新增行为）。

验证（2026-12-29）：v1 模拟测试 **206 / 0**（约 53.9 s）、UI 测试 **126 / 0**（约 20.1 s）；黄金轨迹逐字节一致。新增内容/校验测试在 I1 检查点加入 `tests/test_core.gd`。

下一步：M4（A3 多速率时钟与调度器）。

## 6. M4：A3 多速率时钟与调度器

新增 `scripts/sim/scheduler.gd`：

- 系统条目 `{id, hz, order, callback, acc, ticks, seq}`。
- `hz == 0` 为连续系统（每次 `advance`/`step_once` 直接 `callback(dt)`，v1 兼容路径）；`hz > 0` 为定频系统，累积 `dt`，每满 `1/hz` 调用 `callback(1/hz)`。
- 确定性顺序：一次调用内按 `(order 升序, 注册序号升序)` 执行；每个系统先把本步应触发的 tick 连续执行完；同 order 先注册先执行；注销后重新注册排到同 order 末尾；回调内注册/注销从下一次调用生效（开始时快照系统列表）。
- 暂停/加速/单步：`paused` 时 `advance` 不产生 tick；`speed` 只缩放 `advance` 的实时 dt（effective = dt × speed）；`step_once(base_dt)` 无视暂停与 speed 精确推进 base_dt（默认 `SIM_STEP`）；非法 speed（≤0/NaN/Inf）被拒绝。
- 累积器：`acc + 1e-9 >= period` 触发、`acc -= period`、近 0 负值归零；单次调用每系统最多 `MAX_TICKS_PER_CALL=4096` 个 tick，剩余留到后续调用。
- 存档接口：`export_state()` / `import_state()` 导出/恢复 `paused`、`speed` 与各系统 `acc`/`ticks`（按 id 匹配；未注册的系统项忽略）。回调是运行时代码，不入档。

`Sim` 集成：

- `_init` 创建调度器并注册 6 个 v1 兼容核心系统（全部 `hz=0`，顺序即原 `simulate` 顺序）：`core.time`(10) → `core.berries`(20) → `core.wood`(30) → `core.knowledge`(40) → `core.research`(50) → `core.population`(60)。
- `simulate(dt)` 改为 `_scheduler.advance(dt)`；默认 `paused=false`、`speed=1.0`，行为与 v1 逐字节一致。
- 新增门面：`register_system/unregister_system/has_system/system_count/get_systems/get_scheduler/set_paused/is_paused/set_speed/get_speed/step_once`；`reset()` 清零累积器但保留注册。
- P1 接入示例（文档见 `docs/03` 第 5 节）：个体需求 `register_system("population.needs", 2.0, cb, 100)`；生产/搬运 `1.0 Hz`；生态按分钟/小时换算成很小的 hz 或由 P1 用更粗的游戏时间步长注册；季节/年仍由 `core.time` 的日历驱动（P1 再定义 100 天年/25 天季）。

验证（2026-12-29）：`tests/test_core.gd` 调度器部分全部通过（顺序/频率/累积器/暂停/单步/加速/状态导出恢复/Sim 集成/同种子确定性）；v1 模拟 **206/0**、UI **126/0**；黄金轨迹一致。

## 7. M5：A4 存档/读档 + 确定性 RNG

新增 `scripts/sim/rng_streams.gd`：

- `main` 流复用 `sim.rng` 本体（v1 兼容，闲逛/迁入/造人仍走它）；其他系统通过 `sim.rng_stream("name")` 获取独立 `RandomNumberGenerator`。
- 种子：`sim.set_seed(base)` 设置基种子并重播所有已存在流（main = base；其他 = `(base + stable_hash(name)) & 0x7FFFFFFF`）；`sim.get_seed()` 读取基种子。直接写 `sim.rng.seed = X`（v1 写法）只影响 main 流。
- 存档：`to_dict()` 保存 `base_seed` 与每个流的 `seed/state`（字符串）；`from_dict()` 校验后恢复，未出现在存档中的现有流按基种子重新派生；保留 `sim.rng` 对象身份。

新增 `scripts/sim/save.gd`（版本化、精度安全）：

- 文档：`{format:"micro-genesis-sim-save", version:1, content_schema:1, world, time, resources, ids, houses, structures, sites, persons, logs, pending_toasts, rng, scheduler}`。
- 状态覆盖：全部地形字段、所有实体（含 `Site` 的蓝图/备料标志、`Person` 的全部字段与路径）、库存/知识/科技/时代、时间、id 计数器、名字游标、日志、Toast、RNG（各流 seed/state）、调度器状态（paused/speed/acc/ticks）。派生索引 `house_map/structure_map/site_map` 读档后由 `rebuild_occupancy()` 重建。
- 文件格式：UTF-8 JSON；浮点以 8 字节 IEEE754 double 的 base64（`{"$float": "..."}`）编码，超大整数用十进制字符串（`{"$int": "..."}`），`Vector2i` 用 `{"$vec2i": [x,y]}`；读档还原精确的 int/float/Vector2i，避免 Godot JSON 数字精度损失（`String.num(17).to_float()` 对部分 double 不可逆，已实测并弃用）。
- 入口：`sim.to_save_dict()` / `sim.load_from_save_dict(doc)`（内存态）与 `sim.save_game(path)` / `sim.load_game(path)`（文件，临时文件+重命名替换）；返回 `{ok, reason, ...}`。
- 错误处理：文件不存在/为空、JSON 损坏、format 不匹配、version 高于当前、version 低于当前（P0 不做迁移，提示由 I3 负责）、content_schema 不一致、缺字段、尺寸不匹配、字段类型/未知 ID/重复 id 等均返回可读原因；读档先完整校验再替换状态，失败不污染当前模拟。
- 版本/迁移策略：当前仅 version=1；高版本拒绝；旧版本迁移在 I3 实现；内容 ID 稳定性由 A2 schema 保障。
- 确定性：`tests/test_core.gd` 验证同状态二次存档文件逐字节一致、内存/文件 round-trip 状态签名一致、读档后继续模拟与未读档继续一致。

`Sim` 新增门面：`set_seed/get_seed/rng_stream/set_stream_seed`、`to_save_dict/load_from_save_dict/save_game/load_game`。

验证（2026-12-29）：`tests/test_core.gd` **131 项通过 / 0 失败**（约 15.8 s，headless）；v1 模拟 **206/0**、UI **126/0**；黄金轨迹一致。

下一步：M6（I1 收尾、接口契约、范围审查、性能对比与最终报告）。
