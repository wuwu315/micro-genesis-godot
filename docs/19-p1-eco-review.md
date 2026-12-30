# P1-Eco 审核记录（R2-Eco，B2/C1–C4）v1.0

> 日期：2026-12-30（初审 + E-R2-1 复审） ｜ 审核对象：`p1/eco`（实现 `1014765` + 报告 `f491fbd`；E-R2-1 修复 `789f2b5` + 文档 `b7e94ae`） ｜ **结论：Eco 层验收通过（E-R2-1 已关闭；R2-Eco 复审通过）；E-R2-2 跨工作流 Major 转入 R2 综合；`p1` 最终 tag 仍待 R3**
>
> **后续（2026-12-30，`p1/pop`）：** E-R2-2（清地归因）与 E-R2-6（死亡携带物）已由 P1-Pop 接线关闭（蓝图落位 + `_complete_site`、`held_*` 退回均经复核）；本文件 §7.4 的 open 状态为历史记录，详见 [docs/22-p1-pop-review.md](22-p1-pop-review.md) §2.4/§4。
> 审核人：Lead（由审核会话执行） ｜ 依据：[P1 总任务](11-p1-brief.md)、[P1-Eco 工作文档](13-p1-eco-brief.md)、[接口补充 docs/17](17-p1-eco-interface-addendum.md)、[P1-Eco 报告 docs/18](18-p1-eco-report.md)、[审核会话文档](10-review-session-brief.md)

## 1. 范围与对象

- 分支 `p1/eco`（自 `p0/data` `622cf92` 建，基线含 `p0-data` tag `b90f846`）；实现提交 `1014765`（`[Eco] P1-Eco: ecology accounts, climate/hydrology, succession, fauna, v4 saves and tests`）；文档提交 `f491fbd`（docs/17、docs/18）；审核时 HEAD `f491fbd`。
- 本次范围：**B2（季节/气候/水文）、C1（资源账户/守恒）、C2（土壤/水/肥力/承载）、C3（演替/扰动/恢复）、C4（鱼/羊/捕捞/捕猎/养殖/屠宰/食物）** 的 Eco 层交付；R2-Eco 阶段审核，**不是 P1 最终验收**（`p1` tag 仍待 R3）。
- `git diff 622cf92..f491fbd --name-status`：11 个文件——`data/ecology.json`、`scripts/sim/ecology.gd`（新增 2853 行）、`scripts/sim.gd`、`scripts/sim/save.gd`、`scripts/sim/time.gd`、`scripts/sim/content_registry.gd`、`tests/test_ecology.gd`、`tests/bench_ecology.gd`、`tests/longrun_ecology.gd`、`docs/17`、`docs/18`；代码提交 `1014765` 9 文件 +4674/−16。
- 受保护路径零改动：`scripts/main.gd`、`tests/test_sim.gd`/`test_core.gd`/`test_world.gd`/`test_faction.gd`/`test_data.gd`/`test_ui.gd`、`scenes/**`、`assets/**`、`tools/**`、`project.godot`、`docs/00`–`docs/16`、`scripts/sim/population.gd`、`economy.gd`、`faction.gd`、`world.gd`、`worldgen.gd`。共享 hook 仅 `sim.gd`/`save.gd`/`time.gd`/`content_registry.gd`（属 docs/13 §3.2 允许的共享部分，需 Lead/Integration 评审）。`git diff --check` 通过。
- 工作树：审核开始时已有 4 个未跟踪 `.uid`（`scripts/sim/ecology.gd.uid`、`tests/bench_ecology.gd.uid`、`tests/longrun_ecology.gd.uid`、`tests/test_ecology.gd.uid`），与报告 §8“`git status` 仅上述交付文件”不一致（见 E-R2-3）；审核会话未修改实现文件。

## 2. 验证

### 2.1 回归/自测（审核会话独立复跑，2026-12-30，`APPDATA=D:\creative\tmp\godot_appdata`，Godot 4.7.2-stable，i7-12650H）

| suite | 结果 | 耗时 |
| --- | --- | --- |
| `tests/test_sim.gd`（headless） | **206/0** | 44.8s |
| `tests/test_core.gd`（headless） | **131/0** | 12.3s |
| `tests/test_world.gd`（headless） | **97/0** | 10.5s |
| `tests/test_faction.gd`（headless） | **137/0** | 13.1s |
| `tests/test_data.gd`（headless） | **63/0** | 1.1s |
| `tests/test_ui.gd`（窗口，`--quit-after 30000`） | **126/0** | 20.4s |
| `tests/test_ecology.gd`（headless） | **143/0** | 165.9s |
| **合计** | **903/0** | — |

- P0 基线 760/0 保持（含 UI 126；`main.gd` 零改动）；`test_ecology` 143 项全绿、与报告一致；`git diff --check` 通过。

### 2.2 基准 `tests/bench_ecology.gd`（复跑）

命令：`-- --seconds=60 --population=500 --seed=20261229 --hz=5 --ecology=1`。

- worldgen 528.4ms；`steps_measured=1800`；**mean 2.3696ms、p50 0.6780ms、p95 7.2580ms、max 99.32ms**；`budget: mean_ms_budget=8.0 PASS`；`alive=500`、`houses=500`；`system_count=11`；`ecology.core` 61 ticks；`ledger_ok=true`。
- 账本：berries 4210→4114（+409/−505）、wood 3236→3979（+743/0）、stone 149、iron 28、animal_food 904→956（+54.3/−2.3）。
- 慢步：step 962 region 99.30ms（ecology 0）；step 1589 ecology 38.23ms；step 959 region 19.86 + ecology 29.14ms；step 629 ecology 28.97ms。1Hz 生态 tick 约 29–38ms 单次尖峰（与报告 29.3–29.9ms 基本一致，波动来自环境）。

### 2.3 2 游戏年长跑（复跑）

命令：`tests/longrun_ecology.gd -- --population=500 --days=200 --seed=20261229 --hz=1 --ecology=0.25 --hold-storehouse=1`。

- **`LONGRUN_ECOLOGY end checks=47 failed=0 elapsed_s=704.5`**（本机 705.7s）；9 个报告点（D1/26/51/76/101/126/151/176/201）`ledger_ok=true`、`residual_ok=true`、`unclassified_adjustments=0`、资源非负。
- 存活：D1–D76 **500/500**（存活/当前 persons）；D101 起 **483**（初始 500 中 17 例减员，集中在 D76→D101，未记录死因；persons 列表为 483/483）；D201 483 人、500 房、`structures=0/sites=1`、ticks=3598。
- D201 生态：stages `grassland 4594 / shrubland 1374 / forest 2361 / water 126 / wetland 127 / alpine 58`；berries 4210→2160、wood 3236→10544（+7332）、stone 149、iron 28、animal_food 904→1548（+2629/−1984）；`season_changes=8`、`succession_events=3342`、`forest_decline=0`、`fish_caught=0`、`domestic_raised=0`（Pop/D3 未接线）。
- **限制（报告已披露，审核确认）**：该长跑使用 **1Hz 个体 + 0.25Hz 生态 + `hold-storehouse=1` 夹具**（阻断 P0 仓库重选热点），不是 5Hz 证据；死亡/食物链未与 Pop 联动；`483/500` 存活，**不能宣称“500 人全部存活 2 年”**。全 5Hz 2 年长跑仍需 Pop/Integration 修复仓库选址热点后复跑（R3）。

### 2.4 独立探针（2 个临时脚本，运行后已删除）

**通过项（22/22）**：

- 生态大世界：144×60/6 区/11 系统；`ecology.core` 存在、`core.berries`/`core.wood` 不存在；期初 5 资源账本 ok。
- 神之手放浆果：`external` 源入账 > 0；`_external_before` 无残留；下一 tick 后账本 ok、不重复计入消耗。
- 生态启用下失败创建聚落（负库存）无副作用、无 `_external_before` 残留。
- C4 边界：超大 effort 捕捞受现存量限制、食物增加/鱼不为负、账本 ok。
- 20s 运行（10 人场景）：账本 ok、`unclassified_adjustments=0`、5 资源库存非负。
- v4 存档：`version=4 + ecology`；内存 round-trip 签名逐字节一致；续跑 2s 一致且账本 ok；破坏 ledger 的 v4 被拒绝且目标状态不变。
- legacy `Sim.new()`：6 系统、未启用生态、3 人不受影响。

**失败项（2/23，均属 E-R2-1）**：

- `configure_big_world(population=10, ecology=true)` → `create_faction` + `create_settlement` 新建第二聚落（attach 时不存在的聚落，**无 food 账户**）→ 分配成员 →：
  - `ecology_work(sid2, "hunt", p_region, 0.5)` → `ok=false`（heads=0），但 `ecology_state.food.by_settlement[sid2]` 被新增 `0.0`，`to_save_dict()` 规范签名改变；
  - `ecology_food_stock(sid2)`（只读）→ 返回 0.0，但同样新增 `0.0` 账户、签名改变；
  - `ecology_food_available(sid2)`（只读）→ 同样新增账户、签名改变；
  - `ecology_consume_food(sid2, 1.0)`（库存 0，失败）→ `ok=false`，但同样新增 `0.0` 账户、签名改变；
  - 对照：默认聚落（已有账户）上的失败 `hunt` 不改变签名。
- 根因：`scripts/sim/ecology.gd` `_ensure_food_account()`（L2273–L2278）在 `food_stock()`（L422）、`work()`（L584，校验人头数之前）、`consume_food()`（L655，检查库存之前）被调用；`food_available()` 经 `food_stock()` 间接调用。

### 2.5 代码核对（P0 集成事实）

- `git grep ecology_note_building_clearing|ecology_consume_food|ecology_work|ecology_consume_heating` 在 `scripts/`（排除 `sim/ecology.gd`、`sim.gd`）**无调用点**；`Population._complete_site`（`population.gd` L1002，清资源 L1014–L1019）未调用 `ecology_note_building_clearing`。
- `_reconcile_tick()` 对地块池减少一律记 `flows.harvest` + 总池减少记 `sinks.consumption`（wood 先按 `pending_heating` 拆），因此建筑完工清地路径在真实 P0 流程下会把清地立木/浆果归为“采集 + 消费”，抬高 `harvest_pressure` 与过采/退化归因（E-R2-2，报告 §10 HIGH 已披露）。
- 生态启用/读档的系统替换：`_install_big_systems`/`_install_ecology_systems`/`_set_core_regrowth` 正确保证不再叠加旧再生；legacy/默认大世界行为与 `Save.VERSION=3` 保持（由 P0 回归验证）。

## 3. 发现

| ID | 严重度 | 位置 | 问题/复现 | 期望/影响 | 修复要求/测试 |
| --- | --- | --- | --- | --- | --- |
| **E-R2-1** | **Major** | `scripts/sim/ecology.gd` `_ensure_food_account` L2273；调用点 `food_stock` L422、`work` L584、`consume_food` L655（以及经 `food_stock` 的 `food_available`） | 对“生态启用后新建、尚无 food 账户”的聚落：只读 `ecology_food_stock`/`ecology_food_available` 或**失败**的 `ecology_work`/`ecology_consume_food` 都会写入 `food.by_settlement[sid]=0.0`，改变 v4 存档签名。与 docs/17 §6.3“work 失败不产生任何状态变化”、§7.1“只读 API”、docs/18 §4.2“失败无副作用”矛盾（docs/17 §7.1 对 `food_stock` 的“惰性建 0.0 项”只能算已知行为注明，不能消除 API 契约冲突） | 破坏只读保证与失败原子性；Observer H3 只读调用或 Pop 失败重试会改变可存档状态/确定性签名；新聚落是 P1 常规路径，触发面不是理论边界 | 1) 从只读路径与失败路径移除 `_ensure_food_account`；2) 账户只在**成功写入**时创建（或在 `create_settlement` 的 Eco wrapper 中为新聚落显式建 0.0 账户并同步 `expected`/不破坏账本）；3) `work`/`consume_food` 先完成全部校验再写状态；4) 新增测试：新聚落只读 `food_stock/food_available` 签名不变；失败 `work`/`consume_food` 签名不变且无新键；成功 `work` 建账户且账本守恒；5) 复跑 `test_ecology`（143+）与针对性探针 |
| **E-R2-2** | **Major（跨工作流，Eco 分支无法单独修）** | `scripts/sim/population.gd` `_complete_site` L1002–L1019；Eco `_reconcile_tick` | 建筑完工清 3×3 立木/浆果未调用 `ecology_note_building_clearing`（全仓无调用点），Eco 对账把清地损失记为 `flows.harvest` + `sinks.consumption`，抬高区域 `harvest_pressure`/过采退化并误导 H3 因果；独立复核报告已复现（wood 36/berries 10 → harvest+36/+10、consumption+36/+10、disturbance 0） | C1 来源/去向可解释性与 C2 退化归因失真（守恒仍成立）；不修则“过采退化”无法区分真实采集与清地 | Pop/Integration 在 `_complete_site` 统计被清立木/浆果并调用 `sim.ecology_note_building_clearing(region_idx, wood_removed, berries_removed)`；补回归测试（清地后记 `disturbance`、不增 `harvest_pressure`）；在 R2 合并/Pop 交付证据中复审 |
| E-R2-3 | Minor | `scripts/sim/ecology.gd.uid`、`tests/bench_ecology.gd.uid`、`tests/longrun_ecology.gd.uid`、`tests/test_ecology.gd.uid`；docs/18 §8 | 4 个新脚本的 `.uid` 未被跟踪（审核开始时即存在，工作树非干净）；报告称工作树仅交付文件 | 编辑器打开项目出现未跟踪 `.uid`，与 P0 跟踪 `.uid` 策略不一致；不影响运行/测试 | 随下次提交补 `.uid`（或由 Lead 定忽略策略）；非阻塞 |
| E-R2-4 | Non-blocking（跨工作流） | `tests/longrun_ecology.gd`、`docs/18` §6.5/§10 | 2 年长跑为 1Hz 个体 + 0.25Hz 生态 + `hold-storehouse=1` 夹具；D76→D101 有 17 例减员（483/500）；C4 的 Pop 自动捕猎/捕捞/养殖/食物消费与 Pop 进食/取暖均未接线（`fish_caught=0`、`domestic_raised=0`），无食物链闭合证据；500 人/5Hz 全 2 年长跑未通过（P0 仓库选址热点） | Eco 长期账本稳定性可证；但不是 5Hz 性能证据，也不是 P1 个体/食物链验收证据 | Pop/Integration 修仓库选址热点后复跑全 5Hz 2 年长跑；D1/D3 接入 `ecology_work_*`/`ecology_consume_food`/`ecology_consume_heating`；死因需 Pop 记录；R3 复审 |
| E-R2-5 | Non-blocking（契约/流程） | `scripts/sim/save.gd`、docs/17 §9 | `Save.VERSION` 仍为 3，另设 `ECOLOGY_VERSION=4`；缺 ecology 的 v4 用“高于当前非生态支持的 3…”文案兼容 P0 测试；v1–v3→v4 迁移（I3）未实现，生态默认关闭、需显式 `ecology=true` | 版本常量语义特殊；旧档不会自动生态化；P1 入口/演示若忘记开关会看到 P0 行为 | Lead/Integration 确认 `Save.VERSION`/`ECOLOGY_VERSION` 与文案；I3 负责迁移与默认策略；保留 P0 旧断言或经 Lead 批准调整；不阻塞 Eco 实现本身 |
| E-R2-6 | Non-blocking（已披露） | `population.gd` `_kill_person` / `_complete_site`；docs/17 O13/O14 | 携带物随死亡被记 `consumption`（守恒成立、归因不精确）；建筑清地归因见 E-R2-2；`_kill_person` 未清点 `held_*` | 账本可解释性偏差 | Pop/Integration 死亡时退回/按损耗记账；或在契约中明确接受“损耗”归因；R2/R3 跟踪 |
| E-R2-7 | Non-blocking（设计解释） | docs/17 §3.4 / O8 | 河流用“区域径流/出入流簿记 + 邻水格湿润”表达，无河道地形/流向网格 | 满足 B2 P1 范围内“水文/河流/流域影响邻区”的数据层表达；地图可见河流不在 Eco 写范围 | Lead 接受该解释用于 P1；若产品要求可见河流，另立 worldgen/terrain 任务；不阻塞 |
| E-R2-8 | Minor（文档一致性） | docs/18 §4.2/§6.3 与 docs/17 §7.1/§6.3 | 报告“失败无副作用/只读”与已测量的惰性建账户行为不一致；§8“工作树干净”与未跟踪 `.uid` 不一致 | 文档可信度 | 随 E-R2-1 修复同步修改契约/报告措辞；补测试 |

**未发现账本守恒破坏、资源负值、非确定 round-trip、legacy/旧档回归或范围越界（受保护路径零改动）。**

## 4. 接口补充 docs/17 评审意见（Lead/审核会话）

- **总体**：数据 schema、日历/气候/水文、账本、演替、C4 工作接口、只读 API、v4 字段设计的**方向原则通过**；共享 hook 范围（`sim.gd`/`save.gd`/`time.gd`/`content_registry.gd`）符合 docs/13 §3.2，**但 docs/17 暂不冻结**，待 E-R2-1 修复并复审后随复审记录冻结。
- **O1/O2/O4/O5/O6/O8/O9/O10/O12**：命名（docs/17/18/19）接受；共享 hook 原则通过；F1 不加 `Settlement.food`、由 Eco 维护食物账户（O4）接受；Observer 只读接口接受（E-R2-1 修复后才是真只读）；河流代理表达（O8）接受用于 P1；不做完整天气/食物网（O9）接受；`animals` 流预留/`ecology_hz≥0.05` 说明接受（O10）；冻结推迟（O12）。
- **O3/O13/O14**：Pop/D1/D3 接线、建筑清地归因、死亡携带物归因**未完成，不视为已解决**；E-R2-2 列为 Major（跨工作流），需在 Pop/Integration 合并或 R2 综合验收前处理，或在 Owner 明确 override 下作为后续项记录（本审核不自动接受）。
- **O7**：I3 迁移（v1–v3→v4）由 P1-Integration 负责，当前未实现；默认“不自动启用生态”接受为 P1 阶段的显式 opt-in 策略，P1 入口/UI 必须能显式启用生态（Observer/Integration 接入），否则玩家看不到生态。

## 5. 结论（历史：R2-Eco 初审；E-R2-1 已于 §7 复审关闭）

**暂缓验收（HOLD）——Eco 层 B2/C1–C4 的实现/测试/基准主体达标，但存在 open Major E-R2-1（Eco 代码，必须修复）与 E-R2-2（跨 Pop/Integration，需在 R2/R3 前解决或经 Owner override）。**

- 按 [docs/10 §5](10-review-session-brief.md)：不创建 `p1` tag、不合并 docs/17 到 `docs/03`、不合并分支；Eco 状态为“实现完成，审核暂缓”。
- **最小复审范围（E-R2-1 修复后）**：只审修复 delta + 新增测试（新聚落只读/失败/成功路径、v4 签名不变、账本守恒）+ 复跑 `test_ecology`、P0 回归（760/0）与上述两类探针；不需要重跑未受影响的 2 年长跑/基准（除非修复改动涉及账本/API 性能路径）。E-R2-2/O13/O14、5Hz 2 年长跑、C4-Pop 联动、I3 迁移作为 R2 综合/R3 条件跟踪。
- **给实现会话的最小修改方向**：`ecology_food_stock/food_available` 不写状态（账户不存在返回 0，不改 `by_settlement`）；`work`/`consume_food` 先完成全部校验/计算再创建或修改账户（或由 `create_settlement` 包装层显式建 0.0 账户）；同步修正 docs/17 §6.3/§7.1、docs/18 §4.2 的“只读/失败无副作用”表述并补测试。

## 6. 后续审核队列（更新）

| 审核 | 触发 | 重点 | 状态 |
| --- | --- | --- | --- |
| **R1 P1-Observer H1/H2** | `p1/observer` 报告 `9ad4f71` | H1/H2、811/0、UI 性能、范围/只读 | **已完成（2026-12-30 通过）**；记录在 `p1/observer` 分支 docs/16（待合并） |
| **R2-Eco（本次）** | `p1/eco` 报告 `f491fbd`；E-R2-1 修复 `789f2b5`/`b7e94ae` | B2/C1–C4、903/0、基准、2 年长跑、账本/失败原子性 | **Eco 层通过（2026-12-30：E-R2-1 复审通过/关闭；E-R2-2 转 R2 综合）**；本文件 §7 |
| R2 综合（Eco + Pop D1 + H3 壳等） | Pop D1 首批交付 + E-R2-2 接线 + 分支合并 | 资源账本/需求健康/H3 只读；建筑清地/死亡归因；500 人基准；合并回归 | **Eco 侧已就绪；待 Pop/Integration** |
| R3 P1 最终验收 | P1 全部交付 | docs/11 §3.3 全项、全 5Hz 2 年长跑、`p1` tag | 未开始 |

## 7. E-R2-1 最小复审记录（2026-12-30）

### 7.1 对象与范围

- 修复提交 **`789f2b5`**（`[Eco] E-R2-1: make food-account access read-safe and failure-atomic; add tests and uids`）：`scripts/sim.gd`（+3）、`scripts/sim/ecology.gd`（+13/−4 左右）、`tests/test_ecology.gd`（+68，新增 11 项断言）、4 个 `.uid` 随提交跟踪；文档提交 **`b7e94ae`**（`docs/17`、`docs/18` 措辞同步）。
- `git diff 91600f9..b7e94ae --name-status`：9 个文件（上述）；受保护路径零改动（`scripts/main.gd`、`population.gd`、`economy.gd`、`faction.gd`、`world.gd`、`worldgen.gd`、`save.gd`、`time.gd`、`content_registry.gd`、旧测试、docs/00–14 等均未动）；`git diff --check` 通过；审核时工作树干净。
- 审核方式：按任务要求只审 delta + 新增 11 项测试 + `test_ecology` 154/0 + P0 760/0 + 针对性探针；未重跑 2 年长跑/完整基准。

### 7.2 代码核对

- `food_stock()` 移除 `_ensure_food_account`，账户不存在时只返回 0.0，不写 `food.by_settlement`；`food_available()` 经 `food_stock()` 同样只读。
- `work()` 移除入口处的 `_ensure_food_account`；在校验、`_resolve_work_region`、`heads` 计算与全部失败分支之后，仅成功路径调用 `ensure_settlement_account(sim, settlement_id)` 再入账；失败路径（无资源/effort<1/非法等）不再写任何状态。
- `consume_food()` 移除 `_ensure_food_account`；库存不存在/为 0、amount≤0 等失败路径不建键、不改状态；成功路径才扣减。
- `ensure_settlement_account()` 改为仅 `is_active` 且 `sim.settlements.has(sid)` 时建/保留 0.0 键；只被 `Sim.create_settlement`（成功新建包装层）与 `work` 成功路径调用。
- `Sim.create_settlement` 在生态启用且新建成功时（`external_end` 之后）显式建 0.0 账户；失败新建不建账户。
- 文档已与实现一致：docs/17 §6.3/§7.1、O15；docs/18 §4 新增“食物账户原子性（E-R2-1 修复）”，§6.3 更新为 154 项，§12 记录修复；文档中“惰性建 0.0 项”表述已改为只读返回 0 且保持缺键。

### 7.3 验证（审核会话独立复跑）

- **P0 回归 760/0**：`test_sim` 206/0（44.4s）、`test_core` 131/0（12.3s）、`test_world` 97/0（10.2s）、`test_faction` 137/0（10.3s）、`test_data` 63/0（1.0s）、`test_ui` 126/0（18.5s，窗口模式）。
- **`test_ecology` 154/0**（66.4s，headless）；新增 `[food account atomicity E-R2-1]` 11 项全部通过：新建聚落显式 0.0 账户、已有 0 账户只读不改签名、无账户只读返回 0 且保持缺键、失败 work/consume 不建键不改签名、成功 work 建账户入账、成功账户上失败 consume 不改状态、成功 consume 扣减、成功 raise 建 0.0 账户不增食物、账本守恒。
- **独立探针 15/15 通过**（临时 `tests/_review_probe_er21.gd`，运行后已删除脚本与 `.uid`）：
  - `Sim.create_settlement` 成功 → 显式 0.0 账户、账本 ok；
  - 已有 0.0 账户上 `ecology_food_stock`/`ecology_food_available`/`ecology_stock_summary`/`ecology_work_options` 只读不改签名；
  - 绕过 wrapper 直接 `FactionModule.create_settlement`（无账户）→ 只读返回 0、不建键、签名不变；
  - 失败 `ecology_work(hunt, effort=0.5)`、失败 `ecology_consume_food(amount=1)`、非法 `amount=0` → 无账户/签名不变；
  - 成功 `ecology_work` → 建账户、入账、账本 ok；`amount=0` 失败保住状态，成功 `consume_food` 扣减且账本 ok；
  - 成功 `raise` → 建 0.0 账户、不增食物、账本 ok；失败 `raise(effort=0)` 不改状态；
  - v4 存档 round-trip 签名逐字节一致。
- 未重跑 2 年长跑与 `bench_ecology`（按任务范围；修复不涉及 tick/账本写入热路径，仅 food 账户创建路径）。此前 R2-Eco 的 903/0、bench mean 2.3696ms/PASS、长跑 47 checks/0 fail（483 人/200 日）结论继续有效。

### 7.4 发现

| ID | 状态 | 说明 |
| --- | --- | --- |
| **E-R2-1** | **已关闭（复审通过）** | 只读/失败路径不再创建/修改 food 账户；仅成功路径创建（`create_settlement` wrapper 成功新建显式 0.0；`work` 成功）；`food_stock/food_available/consume_food` 失败与只读语义与 docs/17/18 一致；11 项新测试 + 独立探针 15/15 + 154/0 覆盖。 |
| **E-R2-2** | **仍 open（跨工作流 Major）** | `Population._complete_site` 清地未调用 `ecology_note_building_clearing`；清地损失仍被记为 harvest+consumption，抬高过采压力/退化归因。Eco 分支无法单独修；转入 **R2 综合**（Pop/Integration 接线 + 回归测试）跟踪，未解决前 R2 综合/R3 不通过。 |
| E-R2-3 | **已关闭** | 4 个新 `.uid` 已随 `789f2b5` 跟踪；工作树干净。 |
| E-R2-4/5/6/7/8 | 维持原状（Non-blocking/Minor） | 5Hz 2 年长跑/Pop 联动、版本/I3、死亡携带物归因、河流解释、文档历史记录；转入 R2 综合/R3 条件跟踪。无新增发现。 |

### 7.5 结论

- **E-R2-1 最小复审通过**：修复 delta 正确、范围干净、P0 **760/0**、`test_ecology` **154/0**、独立探针 **15/15**；原 R2-Eco 初审的 E-R2-1（Major）关闭。
- **Eco 层（B2/C1–C4）验收通过**；`docs/17` 自本记录起**冻结为 P1-Eco 补充契约（v1.0-frozen，2026-12-30）**，供 Pop/Observer/Integration 按此实现；后续接口变更须走契约变更。
- **不创建 `p1` tag、不合并分支**（最终 P1 tag 仅 R3；E-R2-2 跨工作流 Major 仍 open，且与 Pop D1/H3 的 R2 综合尚未发生）。
- **进入 R2 综合的前置/队列**：Eco 侧已就绪；待 **P1-Pop D1 交付**（当前无 `p1/pop` 分支/交付）、**E-R2-2 建筑清地归因接线**（Pop/Integration）、**`p1/observer`（R1 通过，含 tag `p1-observer-r1`）与 `p1/eco` 合入集成/合并**、H3 只读壳与 500 人合并基准；随后按 docs/10 执行 R2 综合审核。
