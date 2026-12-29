# P0-Core 交接报告 v1.0

> 日期：2026-12-29 ｜ 状态：**完成并已通过 Lead/集成评审验收（2026-12-29）**  
> 任务 ID：**A0、A1、A2、A3、A4、I1** ｜ 分支：`p0/core` ｜ 基线 tag：`v1-baseline`（`e9dde08b6732c4320433c840d49a6996352b9af2`）  
> 依据：[P0-Core 任务文档](02-p0-core-brief.md) ｜ [接口契约](03-p0-core-interface-contract.md) ｜ [设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md)  
> 交付 tag：`p0-core`（已通过 Lead 验收；检查点 tag 见第 3 节）

## 1. 结论摘要

| # | 交付物 | 状态 | 证据 |
| --- | --- | --- | --- |
| 1 | Git 基线与回滚点（A0） | 完成 | `v1-baseline` + 基线提交 `e9dde08` + 分支 `p0/core` + `.gitignore`；工作树干净 |
| 2 | 模块化模拟内核（A1） | 完成 | `scripts/sim.gd` 3187→1066 行（门面/状态），领域拆到 14 个模块文件；`main.gd` 零改动；206+126 绿 |
| 3 | 数据驱动内容注册表（A2） | 完成 | `data/*.json` + `scripts/sim/content_registry.gd`（加载/校验/访问器）；科技/时代/工具/地形/建筑/名字均数据驱动且 ID 不变 |
| 4 | 多速率时钟与调度器（A3） | 完成 | `scripts/sim/scheduler.gd`（hz=0 兼容 + hz>0 定频、order 确定性、pause/speed/step、状态导出恢复）；6 个 core 系统兼容注册 |
| 5 | 存档/读档 + 确定性 RNG（A4） | 完成 | `save.gd`（version 1、精度安全 JSON、完整状态 round-trip、错误路径）；`rng_streams.gd`（main + 命名流、set_seed、seed/state 存取） |
| 6 | 测试体系升级（I1） | 完成 | 新增 `tests/test_core.gd` 131 项；v1 206/126 保持；黄金轨迹逐字节一致；性质/长跑基础 |
| 7 | 接口契约 | 完成（已通过评审） | [docs/03](03-p0-core-interface-contract.md) 已按模板填写（模块图/API/schema/tick/RNG/存档/扩展点/兼容规则）；P0-World 补充见 §13 |
| 8 | 交接报告 | 完成 | 本文件 |

**范围声明**：P0-Core **未实现**任何 P1/P2 玩法（生态、季节、动物、个体生命周期/职业、三族差异行为、势力/外交、区域/大世界/500 人压测、UI 新功能、内容新增、发布打包）；只提供接口/扩展点与验证。

**最终验证（2026-12-29）**：

- v1 模拟测试：**206 / 0 失败**（约 43.0 s，headless）。
- v1 UI 测试：**126 / 0 失败**（窗口模式；耗时受环境帧率影响，见第 7 节）。
- P0-Core 新增测试：**131 / 0 失败**（约 12–16 s，headless）。
- 黄金行为轨迹：固定种子 `424242` + 固定操作序列 3600 步（120 游戏秒）状态快照，重构前后 SHA-256 均为 `87123483FD58EF074F36B80459728F151D32BA695B90CD4EC991FF35CE378CF2`（**逐字节一致**）。

## 2. 基线（M0）

### 2.1 环境

- 项目：`D:\creative\micro-genesis-godot`；Windows / PowerShell；git 2.49.0。
- Godot：`D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe`（4.7.2-stable，未升级，未引入外部依赖）。
- 日期：2026-12-29。

### 2.2 重构前 v1 基线测试

模拟测试（headless）：

```powershell
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'
```

结果：**206 通过 / 0 失败**，尾部 `SIM_SELFTEST passed=206 failed=0`，退出码 0，耗时约 **43.5 s**。

UI 测试（窗口模式，不加 `--headless`）：

```powershell
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\creative\micro-genesis-godot' --quit-after 6000 --script 'res://tests/test_ui.gd'
```

结果：**126 通过 / 0 失败**，尾部 `UI_SELFTEST passed=126 failed=0`，退出码 0，耗时约 **19.5 s**（环境性能波动见第 7 节）。与任务书 206/126 记录一致。

### 2.3 A0 版本控制

- `git init -b main`；基线提交 `e9dde08b6732c4320433c840d49a6996352b9af2`（`[A0] import v1 playable baseline (206 sim + 126 UI tests green)`）；annotated tag `v1-baseline`；分支 `p0/core`。
- `.gitignore`：忽略 `.godot/`、`*.import`、`out/`、`*.tmp`、`*.bak`、`captures/*.png`；提交 `captures/.gdignore`、`assets/**`、根 `preview-*.png`、`docs/**`。
- `.uid`/`.import` 策略：**提交** Godot 4.4+ 的 `.uid`（脚本/资源稳定身份，新增脚本的 `.uid` 由 `--editor --quit` 生成后一并提交）；**忽略** `*.import`（导入缓存元数据；图集/PNG 由运行时直接读取，可从源码重建）。
- 基线工作树干净，无生成物/临时文件/秘密入库。

## 3. 检查点与提交

| 检查点 | 内容 | commit | 建议 tag | 验证 |
| --- | --- | --- | --- | --- |
| M0 | 基线、git、报告 | `e9dde08` / `ecb895d` | `v1-baseline` | 206/126 绿 |
| M1 | A1 第一刀：常量/实体/时间/事件/哈希 | `552e16d` | `p0-m1-modules` | 206/126 绿 + 黄金轨迹一致 |
| M2 | A1 主体：world/pathfinding/technology/economy/population + 门面 | `aac09ae` | `p0-m2-modules` | 206/126 绿 + 黄金轨迹一致 |
| M3 | A2 内容注册表 + 6 个数据文件 | `425f397` | `p0-m3-data` | 206/126 绿 + 黄金轨迹一致 |
| M4 | A3 调度器 + Sim 集成 | `d2d2a65` | `p0-m4-scheduler` | v1 绿 + test_core 调度断言 + 黄金轨迹一致 |
| M5 | A4 RNG 流 + 存档/读档 + test_core | `d2d2a65` | `p0-m5-save` | test_core 131/0；v1 绿；黄金轨迹一致 |
| M6（代码） | 性能优化（模块内直调/热循环缓存）+ `.uid` | `ff418c6` | — | 206/126/131 绿；黄金轨迹一致 |
| M6（文档） | docs/03 契约、docs/04 报告、README 索引/测试说明、清理临时物 | 本次文档提交 | `p0-m6-final` / `p0-core`（已验收） | 全套测试复跑 |

> 说明：A3 与 A4 的实现落在同一提交（`d2d2a65`），故 M4/M5 共用该提交；tag 按检查点标注在该提交上。所有 commit 标题含任务 ID。

## 4. 架构与改动

### 4.1 模块（详见 docs/03 第 2 节）

| 文件 | 行数 | 说明 |
| --- | --- | --- |
| `scripts/sim.gd` | 1066 | 稳定门面：状态字段、兼容常量/静态变量、`reset`/`simulate`、调度/RNG/存档/内容门面、全部兼容转发 |
| `scripts/sim/constants.gd` | 77 | 规则数值常量（v1 值） |
| `scripts/sim/entities.gd` | 87 | `Tile`/`Person`/`House`/`Structure`/`Site` 数据类 |
| `scripts/sim/time.gd` | 91 | 时间/昼夜纯函数与 `advance`/`jump` |
| `scripts/sim/events.gd` | 23 | `log`/`toast` |
| `scripts/sim/hash.gd` | 37 | `hash01`（逐位兼容）、`imul32`、稳定字符串哈希 |
| `scripts/sim/content_registry.gd` | 623 | JSON 内容加载/校验/归一化/访问器 |
| `scripts/sim/world.gd` | 716 | v1 地图生成、网格/占位、再生、神之手世界编辑 |
| `scripts/sim/pathfinding.gd` | 197 | 加权 A*/Dijkstra、路径推进 |
| `scripts/sim/technology.gd` | 156 | 科技/时代/知识 |
| `scripts/sim/economy.gd` | 171 | 木材/矿石/容量/建筑成本与计数 |
| `scripts/sim/population.gd` | 1455 | 居民记录与 v1 AI 状态机（原 `sim.gd` 最大块） |
| `scripts/sim/scheduler.gd` | 232 | 多速率确定性调度器 |
| `scripts/sim/rng_streams.gd` | 115 | 独立 RNG 流 |
| `scripts/sim/save.gd` | 616 | 版本化存档/读档与精度安全编码 |

数据：`data/tech.json`（69 行）、`data/eras.json`（28）、`data/tools.json`（5）、`data/terrain.json`（29）、`data/buildings.json`（22）、`data/names.json`（7）。测试：`tests/test_core.gd`（646 行）。

### 4.2 兼容策略

- `Sim` 的公共字段、方法签名、常量名、内部类别名全部保留；`main.gd` **零改动**（`git diff v1-baseline -- scripts/main.gd` 为空）。
- 旧方法保留在 `Sim` 上转发到新模块（`Population`/`World`/…）。模块内部对同模块或 DAG 下游模块直接调用以减少转发开销；存在循环风险的跨模块调用仍经 `sim` 门面。
- 内容常量从 `const` 变为由 `data/*.json` 驱动的静态变量：`Sim.TECH_DEFS/TECH_ORDER/ERA_NAMES/ERA_DEFS/TOOL_IDS/TERRAIN_TOOLS/NAMES` 与建筑成本（`WOOD_COST/STOREHOUSE_COST/TOWER_COST/MINE_COST`）；访问写法不变，值/类型/顺序与 v1 一致。
- 规则数值仍在 `constants.gd`；v1 地图布局常量仍在 `Sim`（由 B1 替换）；无新增游戏行为、无 UI 改动、无 assets/tools/scenes 改动。

## 5. 实现要点（摘要）

- **A2**：JSON + 纯 GDScript 校验；错误带文件/字段路径；`version:1`；`validate_dataset(kind,data)` 可测任意数据；加载后数值归一化（int/float）；科技前置环检测；时代键 int；建筑 cost/name、地形 name/verb/walk_cost/buildable、工具集合、名字池、科技/时代定义均由数据读取。
- **A3**：`Sim.simulate(dt)` → `scheduler.advance(dt)`；6 个 `core.*` 系统以 `hz=0` 按原顺序注册（time→berries→wood→knowledge→research→population），默认 `paused=false`/`speed=1.0`，行为逐字节不变；P1/区域可按 `hz` 注册新系统（`order` 越小越先）；`step_once` 可暂停单步；调度 `acc/ticks/paused/speed` 进存档（按系统 id）。
- **A4**：`main` 流 = `sim.rng`；其他流命名派生独立；`set_seed` 重播所有流；存档 version 1 覆盖全部模拟状态（除派生占用索引，读档重建）；浮点用 8 字节 double 的 base64（`JSON.stringify` + `String.num(17)` 已实测会丢精度，弃用）；大整数用字符串；`Vector2i` 用 `[x,y]`；错误路径返回可读 `reason` 且不污染当前状态；写盘 `.tmp` + 重命名。
- **性能**：模块拆分后，最初出现约 25% 的 900 秒基准回归；定位为热循环（浆果/木材再生）里对无类型 `sim` 的字段访问与模块间门面转发。通过①同模块/下游模块直接静态调用、②`_core_step_*` 直调模块、③再生循环缓存 `sim.world` 并在循环外取再生时间，将回归降到 **1.02–1.05×**（见第 7 节）。

## 6. 测试与验证

### 6.1 命令

```powershell
# v1 模拟回归（206）
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'

# P0-Core 新增测试（131）
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_core.gd'

# v1 UI 回归（126，窗口模式）
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\creative\micro-genesis-godot' --quit-after 6000 --script 'res://tests/test_ui.gd'
```

### 6.2 结果（2026-12-29，最终代码 `ff418c6` + 文档）

- `SIM_SELFTEST passed=206 failed=0`（最终复跑约 43.7 s；优化后另一次 43.0 s）。
- `CORE_SELFTEST passed=131 failed=0`（约 12.1–15.8 s；多次运行）。
- `UI_SELFTEST passed=126 failed=0`（最终复跑约 107.2 s，耗时见第 7 节说明）。
- 黄金轨迹：逐字节一致（SHA-256 见第 1 节）。

### 6.3 `tests/test_core.gd` 覆盖内容

- **模块**：时间函数边界/阶段/明暗；哈希确定性与 v1 固定值；实体默认值；Sim 门面初始状态/方法/常量；模拟模块无 Node/全局随机静态检查。
- **内容（A2）**：加载无错误；科技/时代/地形/工具/建筑/名字的值、类型、顺序与 v1 一致；`Sim` 镜像一致；新增科技/地形/建筑数据仅改 JSON 即被 schema 接受；缺字段/未知前置/循环前置/重复 order/版本错误/时代编号不连续/缺必需建筑/工具引用未知/字段类型错误/名字重复/顶层类型错误等错误可读；`reload_content()` 后镜像刷新。
- **调度（A3）**：连续/定频频率与 dt；order 顺序与同 order 注册顺序、注销后重排；累积器跨步余量；同调用序列完全一致；暂停不执行；暂停中 `step_once` 精确推进；取消暂停恢复；加速 dt 缩放与非法 speed 拒绝；状态导出/导入；Sim 6 个 core 系统注册、暂停/单步/加速、自定义 2Hz 系统、注销、同种子同操作 Sim 状态完全一致。
- **RNG（A4）**：`set_seed/get_seed`、main 流 seed 等于 base、命名流独立与派生种子、同名流同对象、流间互不影响、同基种子序列一致、`set_seed` 重播已存在流、v1 `sim.rng.seed` 兼容结果一致。
- **存档（A4）**：文档格式/版本/完整性；内存 round-trip 规范签名一致；`sim.rng` 对象身份保持；数值/实体/占用索引重建一致；继续 10s 结果一致；文件存档/读档/继续 8s 一致；同状态二次写盘逐字节一致；浮点精度安全往返；16 类错误路径（不存在/损坏 JSON/高版本/错误 format/内容版本/缺字段/尺寸/字段类型/未知科技/调度）均返回可读错误且不污染状态。
- **性质/长跑（I1）**：2 个种子各 144 s 不变量检查（库存非负、居民/需求/位置范围、site/home 归属悬空、tile 资源上限、再生计时、浆果计数一致）；同种子 72 s 两局状态完全一致；长跑后仍可存档/读档。

### 6.4 确定性/复现记录

- 黄金轨迹：`sim.rng.seed = 424242`；3600 × `SIM_STEP`；固定操作（造人/放食物/仓库蓝图/种 4 棵森林/研究采集术与仓储术/在 (13,16) 放铁矿/跳时/知识塔蓝图）；每 900 步快照世界+实体+库存+科技+时间+RNG 状态；重构前后哈希一致。
- 确定性测试：`sim.set_seed(20261229)` 两局 20 s → `to_save_dict` 规范签名一致；`set_seed(303)` 两局 72 s 一致；长跑种子 `101/202`。
- 存档测试用 `set_seed(555)`；金标/测试种子与结果见上。

## 7. 性能与耗时对比

### 7.1 测试套件耗时

| 运行 | 模拟测试 | UI 测试 | test_core |
| --- | --- | --- | --- |
| v1 基线（本次开工时） | 43.5 s | 19.5 s | — |
| M1 | 41.4 s | 18.0 s | — |
| M2 | 52.8 s | 19.1 s | — |
| M3 | 53.9 s | 20.1 s | — |
| M4/A4 后（优化前） | 53.8–58.1 s | 19–104 s（环境波动） | 15.8 s |
| 最终（优化后，`ff418c6`） | **43.7 s** | 107.2 s（本机慢帧环境） | 12.1–15.8 s |

**UI 耗时说明**：在 2026-12-29 后期的运行中，窗口模式 UI 测试耗时约 103–108 s。为排除代码回归，在临时 worktree 检出 `v1-baseline` 用同一命令/同一环境运行，同样为 **103.0 s**，且同为 126/0；因此是环境/窗口帧率因素（截图与输入等待依赖帧），不是 P0 改动导致的功能或性能回归。早先基线期约 19.5 s。

### 7.2 受控 900 游戏秒基准（1 个 3 人初始世界，27000 次 `simulate(SIM_STEP)`，3 轮种子 12345/12362/12379）

| 版本 | 3 轮耗时 | 比值（新/旧） |
| --- | --- | --- |
| 优化前 P0 | 20.82 / 20.90 / 20.71 s | 1.251 / 1.254 / 1.246（相对同轮 v1 基线 16.64 / 16.66 / 16.63 s） |
| 最终 P0（`ff418c6`） | 16.14 / 15.71 / 15.57 s | **1.051 / 1.026 / 1.022**（相对 v1 基线 15.36 / 15.31 / 15.24 s） |

结论：最终模块化结构在同等模拟内容下与 v1 基线相差约 **2–5%**，满足“性能不明显恶化”的门槛；500 人/多区域压测不在 P0 范围（I2）。

## 8. 范围守门与仓库状态

- `git diff --name-only v1-baseline` 对以下路径为空：`scripts/main.gd`、`project.godot`、`scenes/**`、`assets/**`、`tools/**`、`docs/00-design-outline.md`、`docs/01-task-framework.md`、`tests/test_sim.gd`、`tests/test_ui.gd`。未改根 `preview-*.png`；未新增 autoload/外部依赖。
- 变更集中于：`.gitignore`、`scripts/sim.gd`、`scripts/sim/**`（含 `.uid`）、`data/**`、`tests/test_core.gd`（+ `.uid`）、`docs/03`、`docs/04`、`docs/README.md`、根 `README.md` 测试说明。
- 临时验证物（黄金轨迹、基准脚本等）已删除，不入库；工作树最终 `git status` 干净；无残留 Godot 进程；`captures/` 截图仍在 `.gitignore` 下。
- 最终 tag：`p0-m1-modules`、`p0-m2-modules`、`p0-m3-data`、`p0-m4-scheduler`、`p0-m5-save`、`p0-core`（已通过 Lead 验收；`main` 保留基线，未合并）。

## 9. 已知风险与未决问题

1. **模块弱类型**：领域模块通过无类型 `sim` 访问门面，局部变量统一改为弱类型声明（为规避 Variant 推断限制），静态检查强度低于 v1；`tests/test_core.gd` + v1 测试 + 黄金轨迹补足行为保障。后续可引入接口类型或把 `sim` 参数改为强类型重构。
2. **调度器交错语义**：同一次 `advance` 内按系统顺序批量执行各自 tick；不同 dt 分块方式可能改变跨系统交错顺序（同一调用序列确定）。P1 设计 1–5Hz 个体交互时需注意 order 与步长选择。
3. **存档演进**：P0 仅支持 version 1 与 content_schema 1；版本迁移（I3）未实现；新增持久字段必须同步 `save.gd` 与契约并升版本。
4. **内容 schema 与实际行为解耦**：新增数据定义可被 schema 接受，但只有已实现 id 的效果会生效；新增行为仍需代码扩展（P1/P2）。
5. **UI 测试耗时环境敏感**（见第 7 节）；后续 CI 应记录环境/帧率或在固定环境运行。
6. **未做**：500 人/多区域压测（I2）、赛季/100 天年（B2）、Faction/Settlement 字段（F1）、三族数据（E1）等，均按任务边界留给后续会话。
7. **Tag/评审**：`p0-core` tag 已通过 Lead 验收（2026-12-29）；接口契约通过评审，P0-World 补充见 [docs/03 §13](03-p0-core-interface-contract.md)；P0-World 已完成并通过验收，P0-Data/P1 可启动。

## 10. 给 P0-World / P0-Data / P1 的接入说明

1. **先读**：`docs/03`（接口契约）+ 本报告 + `scripts/sim.gd` 顶部门面列表；不需要本会话的聊天记录。
2. **从哪进**：所有状态经 `Sim` 门面；模块文件在 `scripts/sim/`；数据在 `data/`；新增系统用 `sim.register_system(id, hz, cb, order)`（建议 order ≥ 100/200 区间并写契约）。
3. **区域/大地图（P0-World）**：A5 新增区域容器与调度（`region.*`），B1 替换 `World._generate_tiles`（保持 `world` 为 `[y][x]` Tile 与 `persons` 真实实体），B3 扩展 `data/terrain.json`/新数据文件，A6 扩展 `pathfinding.gd`；I2 用 `get_scheduler()/get_systems()`/基准脚本测性能。注意与 `save.gd` 的字段扩展和版本升级。
4. **势力/种族（P0-Data）**：F1/E1 新增模块与字段；v1 全局库存/科技/时代迁移为 Settlement/Faction 时保留 `Sim` 兼容转发（`main.gd`/测试不破）；新增 `data/factions`/`races` 数据集时沿用 registry 模式与校验；扩展 `save.gd`。
5. **P1 生态/个体**：新增 `ecology.gd` 等模块 + 低 Hz 系统；个体需求/决策 1–5 Hz；所有随机用命名流 `sim.rng_stream("ecology"/"population")`；资源账本/季节/动物等按 P1 任务；不要改 `core.*` 兼容路径的 v1 语义，除非 Lead 同意迁移方案。
6. **测试**：先跑第 6.1 节的 206/126/131 三套；新功能加测试到 `tests/`（不删旧断言）；存档改动补 round-trip/继续模拟测试；记录种子/命令/耗时到你的会话报告。
7. **契约变更**：任何公共 API/字段/schema/存档字段/调度顺序变化先更新 `docs/03` 并通知 Lead；不要静默改变 v1 承诺。

## 11. 验收清单（对照任务文档 6.2）

- [x] A0：git 基线、tag、分支、`.gitignore`、基线测试记录（206 模拟 / 126 UI）。
- [x] A1：模块拆分完成；`Sim` 门面/兼容 API 清单（docs/03 3.1）；现有 206+126 通过；`main.gd` 零改动。
- [x] A2：注册表/数据文件/schema/校验；当前必需定义数据化且 ID 稳定；新增内容仅改数据（schema 层验证）；错误信息可读。
- [x] A3：多速率调度/暂停/加速/单步；确定性顺序测试；当前行为保持；P1 分频入口明确。
- [x] A4：存档/读档 round-trip；继续模拟一致；独立 RNG 流/同种子复现；版本/迁移策略写入契约。
- [x] I1：新增测试全部通过；命令可复现；记录数量/耗时/种子；长跑/性质基础可用。
- [x] 接口契约：`docs/03` 完整；**已通过 Lead 评审（2026-12-29）**；P0-World 补充见 §13。
- [x] 交接报告：`docs/04` 记录每检查点、决策、风险、接入步骤。
- [x] 范围守门：`git diff` 未混入 P1/P2 玩法/UI/资产/预览改动；未改素材；未留下 Godot 进程/临时文件。
- [x] Lead 验收：已通过评审并确认 `p0-core` tag（2026-12-29）；P0-World 随后完成并通过验收；P0-Data/P1 可启动（合并 `main` 由 Lead 执行）。

## 12. 决策摘要

| 日期 | 决策 | 理由 |
| --- | --- | --- |
| 2026-12-29 | 采用 `Sim` 门面 + `scripts/sim/` 模块 + 兼容转发 | 保持 `main.gd`/测试零改动；领域边界清晰；逐块可回滚 |
| 2026-12-29 | JSON + 注册表校验（无外部依赖）；值/类型归一化 | 满足“新增内容不改代码”；ID 稳定；可读错误 |
| 2026-12-29 | 调度器 hz=0 兼容 + hz>0 定频；order+注册序号；步首快照 | 兼容 v1 30Hz 路径；P1 可注入多速率；确定性可测 |
| 2026-12-29 | 浮点用 double 字节 base64，大整数用字符串 | Godot JSON 数字非精确往返（已实测）；存档/继续模拟必须逐位一致 |
| 2026-12-29 | RNG main 复用 `sim.rng`，其他流命名派生；`set_seed` 重播全部流 | v1 随机序列不变；实验可复现；存档保存各流 seed/state |
| 2026-12-29 | 性能优化：同模块/下游直接调用 + 热循环缓存 | 把 900s 基准回归从 ~25% 降到 ~2–5% |

> 完整决策/开放问题表见 [接口契约 第 11 节](03-p0-core-interface-contract.md)。待 Lead 确认的自检项与未决问题已列于第 9、11 节；评审已通过（2026-12-29），P0-World 接口补充见 [接口契约 §13](03-p0-core-interface-contract.md)。
