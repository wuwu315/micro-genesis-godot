# P0-World 交接报告与接口补充 v1.1

> 日期：2026-12-29 ｜ 状态：**已完成并通过 Lead 评审/验收（2026-12-29；§9 I-01～I-10 已批准）**  
> 依据：[P0-World 任务文档](05-p0-world-brief.md) ｜ [P0-Core 接口契约 v0.2](03-p0-core-interface-contract.md) ｜ [P0-Core 报告 v1.0](04-p0-core-report.md)

> 填写要求：每个检查点更新；数字必须可复现；结论必须带证据/命令/种子/硬件。  
> 接口变更不要静默改 `docs/03`；把“补充/变更请求”写在第 9 节，经 Lead 评审后合并进 `docs/03` 或作为 addendum。

## 1. 概要

- **分支/tag/提交范围**：`p0/world`，起始 `p0/core` HEAD `7904115`（评审行提交 `61a3389`）；实现提交 `afc38b8`（含 A5/A6/B1/B3/I2 代码、数据、测试、基准）；随后补充 `data/biomes.json` 湖泊范围与 `tests/bench_world.gd` 统计输出。检查点 tag（实现集中在同一提交，为诚实起见四个 tag 指向同一 commit）：`p0w-m1-worldgen`、`p0w-m2-regions`、`p0w-m3-spatial`、`p0w-m4-perf`；收尾 tag `p0w-m5-handoff` / `p0-world` 见 §12。
- **完成日期**：2026-12-29
- **完成状态**：**完成并通过 Lead 验收（2026-12-29）**。核心交付可运行、测试通过；§9 I-01～I-10 已由 Lead 批准，接口补充已作为 [docs/03 §13](03-p0-core-interface-contract.md) addendum 合并。
- **一句话结果**：在保留 legacy 48×30 默认世界的前提下，新增显式 6 区 144×60 大世界、500 个真实个体分区持续模拟、群系/资源数据驱动生成、空间索引与区域图层级寻路、version=2 存档扩展，以及可复现的 500 人性能基准；v1 206/131/126 回归全部通过。
- **与 P0-Core 契约符合度/缺口**：模块/调度器/RNG/存档/内容注册表接入方式符合契约；为实例化 144×60 尺寸，`world/pathfinding/population/economy/save` 中硬编码 `Cfg.COLS/ROWS` 改为 `sim.cols/sim.rows`，`scripts/sim.gd` 新增字段/方法，`save.gd` 支持 version 1/2。以上均为大世界新增能力且 legacy 默认路径保持，已由 Lead 批准并入 `docs/03` §13（§9）。

## 2. 启动检查与前置核对

- **M0 启动记录（2026-12-29）**
- Lead 评审记录：`docs/03` §12 已写入“已通过评审，可进行下一步任务。”；工作分支 `p0/world` 由此建立（`61a3389` 记录评审行）。M0 时 `docs/04` 与 `docs/03` 头部状态文字仍为“待评审”，未由 P0-World 静默改写；收尾时 Lead 已验收 P0-World 并同步更新 `docs/03`/`docs/04` 状态与 addendum。
- `p0-core` tag = `bee3c52`；`p0/core` HEAD = `7904115`（含 05/06 文档）；起始 commit 包含 05/06。分支：`p0/world`（从 `p0/core` 建）。
- M0 基线测试：`test_sim` **206/0**（44.7s）、`test_core` **131/0**（12.0s）、`test_ui` **126/0**（20.6s）。黄金轨迹 hash 未复跑（见 §7）。
- 环境注意：DSH 文件沙箱下 Godot 默认 `user://`（`%APPDATA%`）不可写，文件存档测试会因 `Can't open file` 失败；通过将 `APPDATA` 指向工作区 `D:\creative\tmp\godot_appdata` 运行，另用 `--log-file` 将日志写入 `captures/`。这是环境限制，不是代码回归；测试命令需带该环境设置。
- P0-Core 契约/报告阅读结论：门面 `Sim`/模块拆分/调度器/RNG/存档/注册表可接入；世界尺寸硬编码 `Cfg.COLS=48`/`Cfg.ROWS=30`，需实例尺寸重构；legacy 存档 `version=1` 有 `test_core` 断言，大世界用新版本并保持 legacy 兼容；`scripts/sim.gd` 公共字段/方法为门面，新增项需 Lead 批准（§9）。
- 写入范围确认：新增 `scripts/sim/regions.gd`、`worldgen.gd`、`spatial_index.gd`、`data/biomes.json`、`data/regions.json`、`tests/test_world.gd`、`tests/bench_world.gd`；最小必要修改 `scripts/sim.gd`（新增字段/方法）、`world.gd`/`pathfinding.gd`/`population.gd`/`economy.gd`/`save.gd`/`content_registry.gd`。不改 P0-Data 的 F1/E1、不改 UI/资产/预览、不实现 P1/P2 行为。
- 默认世界模式：**legacy v1 保持默认**（48×30，`Sim.new()` 不改变行为）；大世界通过 `configure_world_mode("big", options)` / `configure_big_world(options)` 显式创建。

## 3. 逐任务交付（A5 / A6 / B1 / B3 / I2）

### A5 区域容器 + 全图个体调度

- **模块/文件/API**：新增 `scripts/sim/regions.gd`（区域容器/邻接/分区/遍历）；`scripts/sim.gd` 新增 `world_mode`、`cols`、`rows`、`regions`、`region_of_tile`、`biome_map`、`configure_world_mode`、`configure_big_world`、`is_big_world`、`region_count`、`get_region`、`region_key`、`region_at_tile`、`region_at_point`、`region_adjacency`、`region_path`、`persons_in_region`、`person_region`、`biome_at`、`world_generation_summary`。`data/regions.json` 提供 6 区元数据。
- **区域数量/大小/总地图**：6 区，3×2；每区 48×30，总 144×60；网格与 ID（`r0`…`r5`）来自 `data/regions.json`。
- **区域/坐标/边界/邻接/归属模型**：每区 `{id,key,name,gx,gy,x0,y0,x1,y1,w,h,theme,adjacent}`；`region_of_tile[y*cols+x]` 精确归属；邻接由网格曼哈顿距离 1 推导（不是手写清单）。`region_path` 在区域图上做 BFS，返回含起终点的区域序列。
- **全图个体调度**：大世界模式用 `region.r0.population`…`region.r5.population`（order 210–215）替换 `core.population`；`region.dispatch`（order 300）在区域 tick 之后重建下一步分区快照。`Regions.tick_region_population` 对该区列表逐个调用 `Population._update_person`，不聚合、不删除、不按渲染状态过滤；每步/每周期每个个体恰好被更新一次（跨区后下一周期重新归属）。默认 `population_hz=5`（每 0.2s 一次，6 个区域首 tick 错开到 6 个 30Hz 帧），`population_hz=0` 时回到每 30Hz 步连续的 v1 语义；6 个区域系统始终注册并 tick（无渲染区也 tick）。
- **与 P0-Core 调度器/存档/RNG 的接入**：`register_system` 同一调度器；系统 id `region.<key>.population`/`region.dispatch`；hz=0/5 可配置。`save.gd` v2 保存 mode/world_seed/world_config/biomes 与调度器 acc/ticks；读档按模式重注册系统再导入状态。世界生成与资源放置只用 `Hashing.hash01` + `world_seed`；个体 AI 走命名 RNG 流（`set_seed` 重播）。
- **legacy v1 兼容**：`Sim.new()` 仍 48×30、3 人 1 房、`core.population`、原调度顺序；v1 寻路仍全图 A*。显式 `configure_world_mode("legacy")` 可切回并恢复 `core.population`。
- **测试/证据**：`tests/test_world.gd` 覆盖 6 区矩形/归属/邻接/区域路径、500 人分布、单步每区 tick、每个体 tick 计数、跨区路径、5Hz 错峰 6 步内每区各 1 次且每个个体恰好 1 次、大世界存档 round-trip；最终 **97/0**。
- **已知限制/未解**：
  - 500 人验收/基准夹具采用“一人一房”（504 个可用房位的网格，500 人分布 84/84/83/83/83/83），不是 P1 家庭/聚落人口比例；仅为覆盖 v1 AI 且避免 500 个无房个体全图自建房扫描（§9 I-07）。
  - 大世界下 `_try_start_new_site` 只在个体当前区域内选址（§9 I-09），legacy 仍全图；这是为 500 人 AI 峰值做的行为范围收敛，**已获 Lead 批准（I-09）**。
  - `population_hz=5` 是大世界默认；若要求严格 30Hz 个体更新，可配置 `population_hz=0`，基准见 I2。
  - 大世界 `person_at_tile` 走由 dispatch 刷新的空间索引（每周期刷新）；legacy 仍逐个遍历。`hz>0` 时读档会按当前站位重建分区快照，跨读档的相位一致性未做逐字节断言（`hz=0` 已断言）。
  - 不实现生育/家庭/职业/势力归属；区域归属只记录到个体当前所在区域查询，不新增持久化归属字段（P0-Data 预留）。

### A6 空间索引 + 分层寻路

- **空间索引结构/API**：新增 `scripts/sim/spatial_index.gd`：8×8 格空间哈希（`_spatial_person_buckets`）+ 精确 tile→person 表（`_spatial_tile_persons`）；门面 `spatial_rebuild`、`spatial_query_rect`、`spatial_query_radius`、`spatial_nearest_person`、`spatial_stats`。大世界 `person_at_tile` 走精确 tile 表（O(1) 平均）；索引是派生状态、不入档，复位/读档/每周期 dispatch 重建。占用/碰撞仍由 `house_map/structure_map/site_map` O(1) 查询。
- **区域图/区内 A*/层级寻路/成本**：`regions.region_path` + `pathfinding._bfs_hierarchical`：mode 0（指定目标）同区只在本区做加权 A*；跨区先用区域图求区域序列，只允许在序列区域内搜索；失败再退回全图 A* 保证可达。mode 1/2（最近食物/木材）先搜本区，找不到再退回全图。大世界优先级仍为 A*（可采纳曼哈顿启发）；成本来自 `data/biomes.json` 的 `walk_cost`（草地/森林 1.0、湿地/丘陵 1.5、山地 2.0、水域不可走）；legacy 仍用 terrain 成本与原全图 A*。
- **跨区路径/边界/确定性/路径复用**：路径逐格相邻、全部 `can_walk`、目标格精确匹配；同输入重复调用路径一致；区域边界与越界由区域容器/`_in_bounds` 保护。路径缓存未做（P1 可加）。
- **500 个体寻路基准/统计**：60s 基准（5Hz 个体 / 1Hz 再生）`path_calls=5928`、总耗时 `933.2ms`（均 `157.4µs`/次）；30Hz 个体 `path_calls=5609`、`946.2ms`（均 `168.7µs`/次）。
- **legacy 寻路回归**：`test_sim` 206 与 `test_core` 131 通过；legacy 分支代码路径保持原全图 A*/BFS 与 `advance_path` 语义。
- **测试/证据/限制**：`tests/test_world.gd` 覆盖跨区路径有效/进入目标区/确定性、区域内路径、最近食物/木材、水域不可走、山地 2×、目标在水域不可达、空间索引与全量扫描一致；97/0。限制：区域图约束搜索失败时仍会退回全图，最坏情况无上界保证；未做路径复用/缓存的基准对比。

### B1 大世界生成 v2

- **生成配置/参数/种子**：`WorldGen.generate` 使用 `Hashing.hash01` 的 3/2/1 层 value noise（elevation/moisture），叠加每个区域的 `elevation_bias`/`moisture_bias`；种子来自 `configure_big_world({"seed": ...})`，同时 `set_seed` 重置 RNG 流。默认 seed `20261229`；同 seed + 同数据逐格一致。
- **群系/水系/山脉/森林/草地/资源/可居地布局**：按 `data/regions.json` 主题与 `data/biomes.json` 的 elevation/moisture 范围评分选群系（theme 有 0.15 偏置），再由 biome.terrain 映射到既有地形；确定性地刻 2 格宽横/纵陆路，保证 6 区连通；再按 biome.resources 放置木材/浆果/矿点。种子 `20261229`、无人口夹具的自然世界统计（144×60=8640 格）：地形 `grass 5809 / forest 2041 / water 456 / mountain 334`；群系 `grassland 3632 / hills 1760 / forest 2041 / wetland 417 / lake 456 / alpine 334`；木材 `2041 格 / 8164`；浆果 `1327 格 / 3292`；矿点 `214 格 / 1064`；可居地 `7850`；可走 `8184`；6 区中心连通=true。
- **连通性/出生点/初始资源校验**：`WorldGen.validate_world` 校验尺寸、6 区矩形、biome/terrain ID、资源存在、可居地 >0、6 区中心在陆地且互相可达；返回统计。500 人夹具会先按区域配置铺 3×3 房屋+门廊、再放门廊行灌木和每区东侧 2 格宽森林带，保证每个区域有食物/木材来源；夹具下 6 区中心连通仍为 true（`bench_world` 输出）。
- **多 seed 结果/统计/可复现命令**：`tests/test_world.gd` 对 seed `1, 7, 42, 20261229, 999983` 全部 `validate_world ok`；同种子逐字节一致、不同种子不同。自然世界统计命令见 §7。
- **legacy 48×30 保留**：`Sim.new()` 仍调用原 `World._generate_tiles`；legacy 初始地图/居民/房舍断言通过；未改 UI/预览。
- **测试/证据/限制**：`test_world` 97/0；含水域/山地/森林/草地/资源/可居地/6 区连通与确定性。限制：生成是数据阈值+主题偏置，不是气候模拟；水系主要是湖泊，不是河流网络；P1 B2 可在此基础上加气候/季节/水文。

### B3 群系/地形/资源约束数据

- **数据文件/目录/ID/schema 校验**：新增 `data/biomes.json`（`version:1` + `order` + `defs`；6 个 ID：`lake/alpine/wetland/hills/forest/grassland`）与 `data/regions.json`（`version:1` + `grid` + `order` + `defs`；6 个 ID `r0`…`r5`）。`content_registry.gd` 新增 `_normalize_biomes`/`_normalize_regions`、`validate_dataset("biomes"|"regions")` 与交叉引用校验；非法范围/缺字段/主题引用未知群系/网格重复会被拒绝（test_world 有负例）。
- **群系集合与资源/约束**：每个群系含 `terrain`、`walk_cost`、`buildable`、`elev_min/max`、`moist_min/max`、`resources.wood`（chance/cap）、`resources.berries`（chance/cap_min/cap_max）、`resources.ores[]`（kind/chance/cap_min/cap_max）；另含 `ecology` 预留字典（soil/fertility/water_retention/succession/regrowth/note）。当前值：lake(water,不可走,不可建)、alpine(mountain,2×,不可建,石/铁矿)、wetland(grass,1.5×,可建,高浆果)、hills(grass,1.5×,可建,浆果)、forest(forest,1×,可建,木+浆果)、grassland(grass,1×,可建,浆果)。实际可食资源由 berries 表示；建筑限制仍沿用现有 `can_place_house`（水/山不可建）与 v1 自建房需 grass；biome.buildable 作为世界层静态约束/后续规则输入，未被 P0 改成新行为。
- **接入 A2 注册表方式/新增内容步骤**：`Content.reload_all` 依次加载 biomes（在 terrain 之后）与 regions；`Sim.TERRAIN_TOOLS` 等兼容镜像不变；`Content.BIOME_DEFS/REGION_DEFS` 及访问器 `biome_def/biome_terrain/biome_walk_cost/biome_buildable/region_def` 供世界/寻路读取。新增群系/区域：改 JSON → `Content.validate_dataset` 或加载 → 跑 test_core/test_world；无需改生成循环（阈值/权重均在数据）。
- **P1 生态扩展字段/预留**：`ecology` 字典与 `resources` 的流量字段位置保留；P0 不执行土壤/肥力/季节/演替/动物；P1 C1–C4/B2 可直接扩展 schema 或新数据集。
- **legacy 行为保持**：legacy 地形/资源/寻路成本与生成路径不变；`test_sim`/`test_core` 通过。
- **测试/证据/限制**：test_world 有数据加载/字段/非法数据/多 seed 覆盖；`test_core` 131 通过。限制：biome.buildable 与 v1 AI 自建房“必须 grass”尚未完全统一（属于 P1 规则统一）；新群系不会自动产生新 terrain 行为。

### I2 性能预算 + 500 人/多区域压测

- **硬件/OS/Godot 版本/分支 commit**：Intel Core i7-12650H，16 逻辑核；Windows；Godot 4.7.2-stable official build；`p0/world` 实现提交 `afc38b8`（加湖泊范围/基准输出补丁后同源）。
- **命令行/基准脚本/种子/配置**：`tests/bench_world.gd`，`--headless --path ... --script res://tests/bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5`（默认 5Hz；对照 30Hz 用 `--hz=0`；两者 `ecology_hz=1`）。配置：6 区 144×60；500 个体、500 房；默认 `population_hz=5`、`ecology_hz=1`；warmup=1s、cooldown=0.5s；统计剔除末尾 10 个测量步（见下）。
- **基准结果**（60s 游戏时间=1800 步；统计 1790 稳定步；单位 ms/步）：

| 配置 | 均值 | p50 | p95 | 最坏（稳定步） | 寻路统计 | 内存 |
| --- | --- | --- | --- | --- | --- | --- |
| 5Hz 个体 / 1Hz 再生（默认） | **1.4335** | 0.6360 | 5.4350 | 68.4760 | 5928 次 / 933.2ms / 均 157.4µs | 静态增量 14.06MB，峰值 53.28MB |
| 30Hz 个体 / 1Hz 再生 | **4.1995** | 3.9080 | 7.5310 | 160.9870 | 5609 次 / 946.2ms / 均 168.7µs | 静态增量 14.06MB，峰值 53.28MB |
| 5Hz / 1Hz，900s 长跑 | **2.5432** | 0.8080 | 6.0810 | 281.6110 | 55738 次 / 43915.3ms / 均 787.9µs | 静态增量 31.61MB，峰值 61.01MB |

- 其他结果：世界生成（含 500 房/500 人夹具）约 429.1–447.9ms；60s 与 900s 结束均 500 人全部存活、500 房；6 区人数 `[84,84,83,83,83,83]`；900s 结束 13 座建筑、1 个在建工地；5Hz 下 6 区各 300/4505 次 population tick（+初始/相位），30Hz 下各 1800 次；默认 5Hz 下 60s 游戏时间约 2.58s 墙钟，900s 约 68.8s 墙钟，30Hz 60s 约 7.55s（均快于实时）。长跑中 region 3（石丘）累计 33.9s/4500 ticks 明显高于其它区域（约 3.5–7.7s），与 13 座仓库的反复选址/寻路相关，是当前最值得 P1 优化的热点。
- **预算定义与是否达标**：采用任务文档暂定预算“每 30Hz 步/每帧均值 ≤ 8ms”。三种运行**均值与 p95 均达标**（900s 5Hz：均值 2.54ms、p95 6.08ms）。最坏单步 68–282ms 超单步预算，峰值来自 **storehouse 选址**（`_try_start_new_site`：候选 3×3 扫描 + 最多 80 次 BFS）及长跑后的区域寻路。若要求“每步最坏也 ≤8ms”，目前**不达标**，需 P1/后续处理（见下）。
- **与 v1 基线/目标的对比**：P0-Core 参考为 3 人 900 游戏秒 27000 步约 15.6–16.1s；本基准为 500 人/6 区/144×60，不直接可比；本报告给出实测绝对数。legacy 3 人路径未被改变。
- **瓶颈定位、优化尝试、降级顺序/建议**：
  1) 已实现优化：大世界默认 `population_hz=5`、`ecology_hz=1`（浆果/木材再生从 30Hz 降为 1Hz 全图扫描）；区域系统错峰到 6 个 30Hz 帧；空间哈希 + tile 表加速 `person_at_tile`；大世界社区工程只在当前区域选址；区域图层级 A*；寻路/调度可选 profiling。
  2) 仍存瓶颈：storehouse 现场选址偶发 68–282ms；900s 长跑寻路累计 43.9s（占模拟 68.6s 的 64%），平均每次路径 788µs（比 60s 短跑的 157µs 高，随建筑/人口路径占用增多）；GDScript 500 人逐个体 AI 是主成本。建议 P1 用 Faction/Settlement 模型替换 500 人共享单村经济（避免 500 人反复触发同一村庄的仓库建设），并为选址候选列表做缓存/时间片、为高频路径做缓存；进一步可把人口系统降到 2–5Hz（已经是默认 5Hz）或按区域进一步分片，仍保持每个体逐个模拟。
  3) 降级顺序遵守任务文档：绝不聚合/删除/跳过个体；只降生态再生频率、区域 tick 频率、优化数据结构/寻路；P1 生态阶段再复测。
- **结论/需 Lead 决策项**：世界层在 500 个体/6 区下均值预算达标（默认 5Hz：均值 1.43ms、p95 5.44ms）。需 Lead 决策：是否接受“大世界默认 5Hz、legacy 仍 30Hz”；是否批准 §9 的 I-01~I-09（尤其一人一房夹具、局部选址、门面/存档版本扩展）；是否要求 P0 阶段进一步降低最坏峰值（否则转 P1 处理）。
- **复现步骤**：见 §7“基准复现命令”；日志在 `captures/p0w-m0/`（被忽略）；同种子/同配置可复现。统计剔除末尾 10 步，是因为 Godot 脚本/进程收尾前观测到可复现的约 1.5s 外部停顿（当步各 system 计时之和远小于总耗时，且不随游戏时间事件变化）；最终报告的稳定最坏值仍来自真实 storehouse 选址。

## 4. 世界层接口与数据 schema（补充）

- **大世界配置/模式 API**：
  ```gdscript
  var sim = Sim.new()                         # legacy 48×30 默认
  var r = sim.configure_big_world({
      "seed": 20261229,
      "population": 500,                      # 0 = 只生成自然世界
      "population_hz": 5.0,                   # 0 = 30Hz 连续
      "ecology_hz": 1.0,                      # 浆果/木材再生
      "housing": "grid",
      "track_person_ticks": false,
  })
  sim.configure_world_mode("legacy")          # 显式切回 v1
  ```
  `r` 返回 `{ok, mode, seed, cols, rows, regions, persons, houses}`。`is_big_world()`、`world_mode`、`cols/rows`、`world_seed`、`world_config` 可读。
- **区域/坐标/遍历/调度 API**：`regions`、`region_of_tile`、`get_region(i)`、`region_count()`、`region_key(i)`、`region_at_tile(x,y)`、`region_at_point(px,py)`、`region_adjacency()`、`region_path(from,to)`、`persons_in_region(i)`、`person_region(p)`、`biome_at(x,y)`、`world_generation_summary()`、`persons`（全量真实实体数组）。区域系统 id `region.<key>.population`，order 210+i；`region.dispatch` order 300。
- **空间查询/寻路 API**：`spatial_rebuild()`、`spatial_query_rect(x0,y0,x1,y1,ignore_id=-1)`、`spatial_query_radius(cx,cy,r,ignore_id=-1)`、`spatial_nearest_person(cx,cy,r=8,ignore_id=-1)`、`spatial_stats()`；`find_path(sx,sy,gx,gy)`、`find_food_path(sx,sy)`、`find_wood_path(sx,sy)`；保留 `_bfs`、`advance_path`、`walk_cost_at`、`_in_bounds`。
- **群系/资源数据 schema 与示例**：
  ```json
  {"version":1,"order":["forest"],"defs":{"forest":{
    "name":"森林","terrain":"forest","walk_cost":1.0,"buildable":true,
    "elev_min":0.20,"elev_max":0.72,"moist_min":0.45,"moist_max":0.88,
    "resources":{"wood":{"chance":1.0,"cap":4},
      "berries":{"chance":0.34,"cap_min":2,"cap_max":3},
      "ores":[]},
    "ecology":{"soil":0.85,"fertility":0.75,"water_retention":0.65,"succession":"forest","regrowth":1.0}
  }}}
  ```
  `regions.json`：`{"version":1,"grid":{"cols":3,"rows":2},"order":[r0..r5],"defs":{"r0":{"name","gx","gy","theme","elevation_bias","moisture_bias"}}}`。
- **与 P0-Core 数据注册表/门面/调度/存档/事件/RNG 的对接**：新数据经 `Content.reload_all`/`validate_dataset`；世界生成只用 hash，不触碰全局随机；大世界系统注册在同一 scheduler；`save.gd` version 2 扩展；事件仍用 `sim.logs`/`pending_toasts`，无新事件总线；`set_seed` 重播等。
- **与 P0-Data（F1/E1）的扩展点**：区域 ID/矩形/主题、`biome_map`、`region_of_tile` 稳定；未写 `Faction/Settlement` 字段。P0-Data 可把聚落/势力边界/归属挂在区域 ID 上；多人/家庭住房替换一人一房夹具。E1 可新增 races 数据集，沿用 `version:1`+`defs`+校验模式。
- **与 P1（C/D/B2/H）的接入点**：P1 可注册低 hz 生态系统（`ecology.gd`），读取 `biome_map`/`biome.ecology` 字段；个体需求/职业可扩展 `population.gd` 或新系统，使用 `region.<key>.population` 分区；B2 气候/季节可在 `worldgen`/`biome`/`regions` 上扩展并保持区域容器；H1/H2/H3 可只读 `regions`/`biome_map`/`world_generation_summary()`/`spatial_*`。注意默认 5Hz 个体 tick 是 P0-World 性能配置，P1 调整频率需复测。

## 5. 全图个体模拟证据

- **500 个体如何创建/分布（各区域人数/种子）**：`WorldGen.seed_population` 在 6 区按 round-robin 分配 500 座房 + 500 个个体，分布 `[84,84,83,83,83,83]`（seed 20261229）；每个体出生在自家门廊、`home_id` 有效、房主一致。其余区域（自然世界）人口 0 时也可生成。
- **每个个体被模拟的证据**：`test_world` 单步断言 500 个体均被 tick 一次；`population_hz=5` 断言 6 步内每区各 tick 一次、每个个体恰好一次；需求值推进（2s 后 hunger 增大）；500 人 60s 基准结束仍 500 人存活、区域 tick 计数正常；所有 6 个区域系统均在 `get_systems()` 中可见并累计 ticks。区域系统不检查渲染状态，非当前/不可见区域照常 tick。
- **不聚合/不删除个体的代码/测试证据**：`persons` 始终为 `Array[Person]` 真实实体；`Regions.dispatch_population` 逐个体分区；`tick_region_population` 逐个调用 `_update_person`；没有用统计人口替代远处个体的分支；测试断言 500 个 id 的 tick 计数和存活数。fixture 的 500 房仅为避免 v1 单村自建房的极端扫描，不改个体存在/更新方式。
- **失败/边界测试**：越界区域归属=-1；跨区路径逐格校验；区域路径起终点；目标水域不可达；山地成本 2×；500 个体存档/读档/继续模拟一致；空间索引与全量扫描一致；5Hz 错峰计数；切回 legacy。无路/拥堵的专项只覆盖不可达目标与路径有效性，未做 500 人同格拥堵压力测试（v1 的占位/门廊逻辑保持）。
- **已知限制**：无真实势力/聚落归属（P0-Data）；无职业/家庭/生命周期（P1）；一人一房夹具不反映长期人口结构；跨区移动后到下一 dispatch 周期的归属刷新；`_try_start_new_site` 大世界局部化（§9 I-09）需要批准。

## 6. 存档与确定性

- **大世界/区域/个体位置/世界生成数据存档扩展**：legacy 仍 `version=1`（字段与原 P0-Core 完全兼容）；大世界 `version=2`，在原有字段外增加 top-level `mode:"big"`、`world_seed`、`world_config`、`biomes`；`world.cols/rows` 为 144/60；区域矩形/邻接由 `regions.json` 在加载时重建（不比 duplicating 入档）；个体/房屋/地点/动物（未来）等沿用原 persons 记录；调度器状态含 `region.*` 系统 acc/ticks。
- **版本/迁移策略；与 P0-Core 存档兼容**：`Save.VERSION=2`、`LEGACY_VERSION=1`；`apply_document` 接受 1/2，拒绝更高版本与未知版本；version 1 仍按 48×30 legacy 读取（`test_core` 131 含版本/字段/失败路径测试）；大世界 version 2 不使用 I3 迁移。**I-04 已获 Lead 批准并并入 [docs/03 §13](03-p0-core-interface-contract.md)**。
- **round-trip 测试；读档后继续模拟一致性**：`test_world` 大世界文件存档/读档，校验 mode/尺寸/500 人/500 房/6 区/biome_map/region_of_tile，继续 1 秒后 `Save.encode_value(sim.to_save_dict())` 一致；legacy 的 round-trip/继续模拟/逐字节写盘由 `test_core` 验证。
- **确定性种子/复现命令**：世界生成同 seed 逐格一致（`_world_signature`）；500 人 AI 用 `set_seed(seed)` 重置命名流；基准记录 seed/配置/硬件/命令；`--hz=5` 与 `--hz=0` 都记录。
- **已知限制**：未实现 I3 旧档迁移（如未来版本字段变化）；大世界存档只接受 144×60/mode=big；`world_config` 只归一化已知键类型；`population_hz>0` 时区域快照是派生状态，读档按当前站位重建，未断言跨读档相位完全一致；未做压缩/大世界存档大小统计（当前 500 人约 MB 级，待 P1 观察）。

## 7. 测试与回归

- **命令与结果**（2026-12-29 最终跑；Windows/PowerShell；`APPDATA` 指向工作区以保证 `user://` 可写）：
  ```powershell
  $env:APPDATA='D:\creative\tmp\godot_appdata'
  $g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'; $p='D:\creative\micro-genesis-godot'
  & $g --headless --path $p --script res://tests/test_sim.gd    # 206/0, 约 44s
  & $g --headless --path $p --script res://tests/test_core.gd   # 131/0, 约 12s
  & $g --path $p --quit-after 6000 --script res://tests/test_ui.gd  # 126/0, 约 19s
  & $g --headless --path $p --script res://tests/test_world.gd  # 97/0, 约 10s
  ```
  结果：`SIM_SELFTEST passed=206 failed=0`、`CORE_SELFTEST passed=131 failed=0`、`UI_SELFTEST passed=126 failed=0`、`WORLD_SELFTEST passed=97 failed=0`。
- **黄金轨迹 hash**：未复现。P0-Core 报告说明该验证脚本是临时物、已删除不入库；本会话未修改 legacy 默认生成/寻路/人口路径，且 206+131 通过。建议 Lead 接受该说明，或由 P0-Core 重新生成同脚本复核 hash `87123483FD58EF074F36B80459728F151D32BA695B90CD4EC991FF35CE378CF2`。
- **新增测试清单/数量/耗时**：`tests/test_world.gd` 97 项（B3 数据、B1 生成/确定性/多 seed、A5 区域/500 个体/5Hz 错峰/切回 legacy、A6 路径/空间索引、大世界存档 round-trip），约 10s。`tests/bench_world.gd` 不是 pass/fail 测试，输出性能统计。
- **基准复现命令**：
  ```powershell
  # 默认 5Hz 个体 / 1Hz 再生
  & $g --headless --path $p --script res://tests/bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5
  # 30Hz 个体对照
  & $g --headless --path $p --script res://tests/bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=0
  # 900s 长跑（默认 5Hz）
  & $g --headless --path $p --script res://tests/bench_world.gd -- --seconds=900 --population=500 --seed=20261229 --hz=5
  # 自然世界统计（无人口夹具）
  & $g --headless --path $p --script res://tests/bench_world.gd -- --seconds=1 --population=0 --seed=20261229
  ```
  基准默认 warmup=1s、cooldown=0.5s、统计剔除末尾 10 步；可在命令中加 `--warmup=0 --cooldown=0` 观察原始末尾行为。
- **失败/跳过/修改的测试及原因**：现有 `test_sim.gd`/`test_ui.gd`/`test_core.gd` **未修改、未删减、未跳过**；只新增 `test_world.gd` 与 `bench_world.gd`。未调整任何 v1 断言。
- **Godot 错误/警告**：最终测试仅见环境性 `ERROR: Failed to read the root certificate store`（Windows 证书读取，与模拟无关）；无 SCRIPT ERROR；`captures/p0w-m0/` 中保留原始输出（忽略）。
- **遗留风险**：黄金轨迹未复现（建议 P0-Core 复核）；大世界局部选址/AI 范围变更已获 Lead 批准但需 P1 关注；storehouse 选址/长跑寻路最坏 282ms（5Hz 900s）或 161ms（30Hz 60s）需 P1 优化；500 人一人一房夹具不是长期人口模型；高 hz 读档相位一致性未测试。

## 8. 范围与 Git 审查

- **`git diff p0-core..p0-world --stat` 摘要**（含文档；最终以 Lead 检查时为准）：
  - 修改：`scripts/sim.gd`（门面字段/方法）、`scripts/sim/content_registry.gd`（biomes/regions）、`scripts/sim/world.gd`（实例尺寸/生物群系成本）、`pathfinding.gd`（层级搜索/统计）、`population.gd`（实例尺寸/索引 tile/局部选址）、`economy.gd`（实例尺寸）、`save.gd`（v1/v2），`tests/bench_world.gd`/`tests/test_world.gd` 新增，`data/biomes.json`、`data/regions.json`、`scripts/sim/regions.gd`、`worldgen.gd`、`spatial_index.gd` 新增，`docs/06`、`.gitignore` 更新。
  - 未改：`scripts/main.gd`、`scenes/**`、`project.godot`、`assets/**`、`tools/**`、根 `preview-*.png`、`tests/test_sim.gd`、`tests/test_ui.gd`、`tests/test_core.gd`、`docs/00`–`docs/05`（除 docs/03 的 Lead 评审行在 `61a3389` 提交；docs/06 本报告）。
- **范围守门**：未新增 P1/P2 行为（无生态循环/季节/动物/出生职业/种族行为/势力外交/新 UI/资产）；未改默认世界模式（仍 legacy）；新增了 P0-World 范围的静态群系数据、调度、存档、空间/寻路、基准与测试。**例外**：`scripts/sim.gd`/P0-Core 领域模块的必要新增与本地化 AI 范围变更已列入 §9 I-01～I-10，**均获 Lead 批准（2026-12-29）并并入 [docs/03 §13](03-p0-core-interface-contract.md)**。
- **遗留临时文件/日志/进程检查**：无残留 Godot 进程；日志/基准输出在 `captures/p0w-m0/`（`.gitignore` 新增 `captures/p0w-*/`，不入库）；工作树干净（提交后确认）。
- **未纳入提交的生成物/原因**：`captures/p0w-m0/` 日志（被忽略）；无其它生成物。

## 9. 接口补充/变更请求（已批准 2026-12-29）

| 项 | 变更/补充内容 | 原因 | 影响 P0-Data/P1 | 评审结论 |
| --- | --- | --- | --- | --- |
| I-01 | `Sim` 门面新增实例尺寸 `cols`/`rows`（legacy 48/30，大世界 144/60）、`world_mode`、`world_seed`、`world_config`、`regions`、`region_of_tile`、`biome_map`；`Sim.COLS/ROWS` 常量保持 48/30 | 现有模块硬编码 `Cfg.COLS/ROWS`，144×60 必须实例化尺寸 | P1 可直接扩展；v1 默认不变 | **已批准（2026-12-29）** |
| I-02 | 新增 `configure_world_mode(mode, options)`、`configure_big_world(options)`、`is_big_world()`；未新增 `reset_world()`（`reset()` 按模式重建） | 显式创建大世界且不改变 legacy 默认；读档/测试切换模式 | P0-Data/P1 可按模式接入 | **已批准（2026-12-29）** |
| I-03 | 区域/空间门面：`get_region`、`region_count`、`region_key`、`region_at_tile`、`region_at_point`、`region_adjacency`、`region_path`、`persons_in_region`、`person_region`、`biome_at`、`world_generation_summary`、`spatial_*` | A5 区域/全图遍历/空间查询稳定入口 | P1 镜头/观察台、P0-Data 区域归属可直接读 | **已批准（2026-12-29）** |
| I-04 | 大世界存档 `version=2`（legacy 仍 1；接受 1/2）；新增 `mode/world_seed/world_config/biomes`、world cols/rows；不实现 I3 迁移；`Save.VERSION=2` | 保持 `test_core` 的 v1 版本断言与 legacy 兼容，同时大世界 round-trip | I3 再迁移；P0-Data 新状态按同模式扩展 | **已批准（2026-12-29）** |
| I-05 | 大世界用 `region.<key>.population`（order 210+i）+ `region.dispatch`（order 300）替换 `core.population`；默认 `population_hz=5`、`ecology_hz=1`（浆果/木材再生降频）；hz>0 区域错峰 6 帧；legacy 仍 30Hz `core.population` | A5 全图个体调度与 500 人性能；legacy 默认不变 | P1 个体系统需感知区域分区与默认频率 | **已批准（2026-12-29）** |
| I-06 | 新增 `data/biomes.json`/`data/regions.json` 接入注册表（`BIOME_DEFS/REGION_DEFS`、biome 访问器）；仅静态约束/P1 预留，不实现生态行为 | B3 数据驱动、可解释、可扩展 | P1 C1–C4/B2 直接使用 | **已批准（2026-12-29）** |
| I-07 | 500 个体验收/基准夹具：每个体配一座房（6 区 84/84/83/83/83/83），房网格避开资源区，门廊行灌木 + 每区东侧森林带；仅大世界夹具，legacy 3 人 1 房不变 | 500 无房个体按 v1 AI 每决策全图选址，成本不代表世界层；夹具不聚合/不跳过个体 | P1 用家庭/聚落模型替换 | **已批准（2026-12-29）** |
| I-08 | 空间索引 `spatial_index.gd`（`spatial_query_rect/radius/nearest_person/spatial_rebuild`）；扩展 `pathfinding._bfs` 为大世界区域图约束 A*，保留 `_bfs`/`advance_path` 签名；legacy 原路径 | A6 需求 | P1 直接复用 | **已批准（2026-12-29）** |
| I-09 | 大世界 AI 范围收敛：`population._try_start_new_site` 只在个体当前区域内选址；大世界 `person_at_tile` 使用 dispatch 刷新的空间索引；legacy 均保持原行为 | 500 人 30Hz/5Hz 下避免全图 144×60 扫描与 O(n) 个体查重峰值（storehouse 最坏从 ~1.5s 降到 68–282ms） | P1 可保留或替换为聚落/势力选址；Lead 已接受此行为差异 | **已批准（2026-12-29）** |
| I-10 | 历史/兼容：大世界默认 5Hz，legacy 默认 30Hz；如未来要求大世界默认 30Hz，需复测最坏峰值 | 性能与“当前 v1 AI”解释权在 Lead | P1 频率策略 | **已批准（2026-12-29）** |

> 以上 I-01～I-10 已获 Lead 批准（2026-12-29），并合并为 [docs/03 §13 P0-World 接口补充 addendum](03-p0-core-interface-contract.md)。

## 10. 风险、开放问题与决策

| 日期 | 类型（风险/问题/决策） | 内容 | 影响/下一步 | 负责人/期限 |
| --- | --- | --- | --- | --- |
| 2026-12-29 | 风险 | 500 人夹具一人一房、且大世界局部选址/空间索引改变 AI 范围；不是最终人口模型 | P1 家庭/聚落模型替换；Lead 审批 I-07/I-09 | Lead / P0-World |
| 2026-12-29 | 风险 | storehouse 选址/长跑寻路最坏 68–282ms（60s/900s 5Hz）或 161ms（30Hz 60s），仍超 8ms 单步预算 | P1 缓存候选/路径、时间片；Faction 存储模型；复测 | P1 |
| 2026-12-29 | 风险 | 黄金轨迹临时脚本已删除，未能复现 hash | 由 P0-Core 重跑或 Lead 接受 206+131 回归说明 | Lead / P0-Core |
| 2026-12-29 | 风险 | 大世界存档 version=2 + I3 迁移未做；高 hz 读档相位一致性未断言 | P1 I3 实现迁移；补测试 | P1 |
| 2026-12-29 | 决策（已批准） | legacy 保持默认；大世界显式配置；默认个体 5Hz、再生 1Hz；legacy 30Hz | 已写入 docs/03 §13；docs/README 状态已同步 | Lead / P0-World |
| 2026-12-29 | 决策（已验收） | Lead 批准 I-01～I-10 并验收 P0-World；一人一房夹具、局部选址、version 2 均通过 | P0-World 完成；P0-Data（F1/E1）与 P1 可启动 | Lead |
| 2026-12-29 | 问题 | `docs/03`/`docs/04` 头部状态 M0 时仍“待评审” | 收尾时 Lead 验收并已同步更新 | Lead |
| 2026-12-29 | 环境 | DSH 沙箱下 Godot `user://` 需 `APPDATA` 重定向 | 测试命令/CI 需带环境设置 | Lead/集成 |

## 11. 交接给 P1 / P0-Data / Lead

- **P1 接入步骤（生态 C1–C4/B2、个体 D1–D3、镜头/观察台 H1–H3）**：
  1) 大世界入口：`Sim.new().configure_big_world({...})`；默认 `population_hz=5`、`ecology_hz=1`；不要改 legacy 默认。
  2) 生态（C1–C4/B2）：在 `regions`/`biome_map`/`biomes.ecology` 上扩展；可注册低 hz 系统（`register_system("ecology.<x>", hz, order≥100)`）；C1 资源账户建议用 biome 资源字段与 `Tile` 现有 berries/wood/ore 状态；B2 季节先在 `time.gd`/`worldgen` 扩展，保持 `TIME` 接口。
  3) 个体（D1–D3）：扩展 `population.gd` 或新系统；500 人分区调度可用 `region.<key>.population`，或替换为 P1 自己的个体系统；若改默认频率需复测 I2。
  4) H1–H3：读 `regions`、`biome_map`、`region_of_tile`、`persons_in_region`、`spatial_*`、`world_generation_summary()`；大世界 UI 尚未接入，`main.gd` 仍按 Sim.COLS 常量 48×30 绘制 legacy（P1 H1 再接）。
  5) 存档：新状态请按 version 2/更高版本扩展 `save.gd`，I3 实现迁移；不要破坏 legacy version 1。
- **P0-Data 接入/边界**：使用稳定区域 ID/矩形/主题；未写 Factions/Settlements/Races 字段；F1/E1 的数据集/字段请另开契约补充；大世界夹具可在 P0-Data 完成后替换。
- **基准/预算在 P1 复测建议**：P1 加生态/个体行为后重跑 `bench_world`（5Hz/30Hz、种子/配置/硬件记录）；当前预算口径均值 ≤8ms；`population_hz=5` 是默认，30Hz 最坏峰值仍高，P1 需观察。
- **测试命令/数据/已知限制**：见 §7；黄金轨迹未复现；`captures/p0w-m0/` 有原始日志；大世界测试需带 `APPDATA` 设置。
- **下一步建议**：**Lead 已批准 §9 I-01～I-10 并合并 docs/03 §13；P0-World 已验收，P0-Data 与 P1 可启动。** P1 先接 H1/H2 的可读性（大世界需要可见）与生态 C1/C2 的小原型，同时复测预算；P0-Data 启动 F1/E1 前不需要等大世界 UI。

## 12. 评审与验收

- **P0-World 填写完成日期**：2026-12-29
- **Lead/集成评审日期与结论**：**2026-12-29 Lead 已批准 §9 I-01～I-10 并验收 P0-World；“批准并验收”。**
- **`p0-world` tag 确认**：`p0-world` 与 `p0w-m5-handoff` 已指向验收提交（含 docs/03 §13 与本报告 v1.1）；Lead 已确认验收。
- **对 P1/P0-Data 的启动通知**：**Lead 已验收 P0-World，可启动 P0-Data（F1/E1）与 P1**；接口以 `docs/03` §13 为准。
