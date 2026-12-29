# P0-Core 接口契约（模板，待 P0-Core 填写）v0.1

> 日期：2026-12-29 ｜ 状态：**模板**，P0-Core 填写并经 Lead 评审后冻结  
> 依据：[P0-Core 任务文档](02-p0-core-brief.md) ｜ [设计纲要](00-design-outline.md) ｜ [任务框架](01-task-framework.md)

> 填写要求：每个小节写清楚“**对外承诺什么、其他会话怎么用、哪些还没做**”。  
> P0-Core 不需要在 P0 实现区域/势力/种族/生态；但必须说明扩展点。评审通过前，P0-World/P0-Data 不按此接入。

## 1. 范围与所有权

- P0-Core 负责的模块/文件：
- P0-World（A5/A6/B1/B3/I2）负责：
- P0-Data（F1/E1）负责：
- P1 模块/后续阶段负责：
- 共享文件/写入边界（哪些文件只能由谁改）：
- Git 分支/tag/合并规则：

## 2. 模块地图

> 填：目录/文件、职责、依赖方向、禁止依赖（Node/渲染/UI/全局随机等）。

| 模块 | 文件/目录 | 职责 | 依赖 | 不负责 |
| --- | --- | --- | --- | --- |
| Sim 门面 | `scripts/sim.gd` | | | |
| Time/Scheduler | | | | |
| World/Region | | | | |
| Population | | | | |
| Economy | | | | |
| Technology/Era | | | | |
| Events/Logs | | | | |
| Save/RNG | | | | |
| Content Registry | | | | |

## 3. Sim 门面与兼容 API

### 3.1 现有消费者依赖（必须保持或提供兼容层）

- `Sim.new()`、`sim.simulate(dt)`、`sim.reset()`、`sim.jump_time()`；
- 测试/`main.gd` 使用的主要公共成员（以实际 grep 结果为准）：
  - 世界：`world`、`COLS`、`ROWS`、`TILE`、`SIM_STEP`、`terrain_rev`、`get_tile_info`、`get_brush_tiles`、`is_terrain_tool`、`paint_terrain_tiles`、`paint_ore_tiles`；
  - 实体：`persons`、`houses`、`sites`、`structures`、`person_by_id`、`house_by_id`、`site_by_id`、`structure_by_id`、`house_map`、`structure_map`、`site_map`、`person_at_tile`、`rebuild_occupancy`；
  - 状态/规则：`total_berries`、`wood`、`stone`、`iron`、`knowledge`、`era`、`researched_techs`、`current_research`、`research_progress`、`day`、`tod`、`sim_time`、`logs`、`pending_toasts`、`rng`、`compute_stats`、`get_person_state_info`、`get_person_work_target`、`knowledge_rate`、`has_tech`、`get_era_requirements`、`can_advance_era`、`advance_era`、`start_research`；
  - 时间：`DAY_LENGTH`、`NIGHT_LENGTH`、`CYCLE`、`format_clock`、`is_night`、`get_phase`、`darkness_at`；
  - 其他：`TOOL_IDS`、`TECH_DEFS`、`ERA_DEFS`、`ERA_NAMES`、`can_place_house`、`place_blueprint_at_tile`、`place_food_at_tile`、`spawn_person_at_tile`、`mine_ore_summary` 等。

### 3.2 目标契约

- 保留的 API/字段（逐项列）：
- 新增 API/字段：
- 弃用/迁移的 API（兼容层/期限）：
- `main.gd` 需要的改动（如无写“无”）：
- 模块导入示例（GDScript）：

## 4. 内容注册表与数据 schema

- 数据格式（JSON/.tres/…）与目录：
- 加载/校验/错误报告方式：
- ID 命名与稳定性规则（当前科技/时代/工具 ID 不变）：
- 已迁移的当前定义：
- 新增内容的接入步骤（不改核心逻辑）：
- 已预留但未实现的定义（群系/种族/职业/配方/事件等）：
- 示例（一小段数据 + 加载代码）：

## 5. 时间与 tick 契约

- 时钟单位、基础 tick、v1 兼容路径（30Hz/现有 `simulate(dt)` 语义）：
- 频率注册方式（系统/区域/entity）与执行顺序：
- 暂停/加速/单步/跳时语义：
- 与 P1（个体 1–5Hz、生态分钟/小时、100 天一年/25 天一季）的接口：
- 确定性要求（tick 顺序、累积器、边界情况）：
- 与 P0-World（A5 区域/全图个体调度、I2 压测）的接口：
- 已知限制/未实现：

## 6. 随机与确定性

- RNG 流划分（系统/区域/实体）、种子来源、seed 设置/读取；
- 哪些代码禁用全局随机；
- 如何复现实验（种子/操作序列/记录）；
- 与现有 `sim.rng` 的兼容。

## 7. 存档/读档

- 存档入口/API（保存到哪、如何读、错误返回）：
- 格式与版本号；当前包含的状态清单（地形/实体/库存/科技/时间/RNG/日志/待处理事件/设置…）；
- 读档后继续模拟一致性保证与测试；
- 版本不兼容/损坏存档的处理；
- 未来扩展点（区域/势力/种族/生态/个体）与迁移策略；
- 安全/性能注意（文件大小、原子写入等，如适用）。

## 8. 事件、日志与命令

- 事件/日志/Toast 的产生与消费方式（保持 v1 `logs`/`pending_toasts` 兼容）；
- 供 P1/P2 使用的事件总线/命令队列（如已实现；未实现则写扩展点）；
- 神之手 → 模拟的入口（保持现有方法，或新增命令层）；
- 事件顺序/确定性。

## 9. 扩展点（P0-Core 只留接口，不实现）

| 未来模块 | 接入点/约定 | 由谁实现 | 备注 |
| --- | --- | --- | --- |
| 区域/Chunk/全图个体调度 | | P0-World A5 | |
| 空间索引/分层寻路 | | P0-World A6 | |
| 大世界生成/群系/资源数据 | | P0-World B1/B3 | |
| 势力/聚落状态与归属 | | P0-Data F1 | |
| 三族定义/差异 | | P0-Data E1 / P1 E2 | |
| 生态（资源账户/土壤/水/季节/动物） | | P1 C1–C4/B2 | |
| 个体（需求/生命周期/工作/生产链） | | P1 D1–D3 | |
| 观察台/地图模式/镜头 | | P1 H1–H3 | |
| 日志/编年史/事件 | | P2 G3 | |

## 10. 兼容与验证门槛

- v1 测试基线：206 模拟 / 126 UI（记录日期/命令/耗时/空失败）；
- 模块/数据/调度/存档/确定性新增测试：
- `main.gd` 改动（无/最小及原因）：
- 性能/耗时对比：
- 已知回归风险：

## 11. 决策记录与开放问题

| 日期 | 决策/问题 | 结论/理由 | 影响 |
| --- | --- | --- | --- |
| | | | |

## 12. 评审

- P0-Core 填写完成日期：
- Lead/集成评审日期与结论：
- 对 P0-World/P0-Data/P1 的接入通知：
