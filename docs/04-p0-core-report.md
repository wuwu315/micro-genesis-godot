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
