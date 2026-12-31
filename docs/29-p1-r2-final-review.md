# P1 R2 综合收尾审核记录（最终基线 `4100092`，含 2 年 5Hz 长跑）v1.0

> 日期：2026-12-31 ｜ 审核对象：`p1/observer` **HEAD `4100092`**（修复提交 `7c3b0ff`；文档提交 `4100092`；从 `p1/integration` 审核提交 `80e0b2a` 继续） ｜ 前次审核：[docs/28](28-p1-observer-r2-necessary-review.md)（`399d8ad/f3f19e4`，1287/0，不含长跑）
> **结论：通过（PASS）——P1 R2 综合（Eco+Pop+Observer，最终基线 `4100092`）通过，含 R2 条件项的 2 年 5Hz/500 人/6 区/3 势力长跑 `96/0`；docs/28 的四项 Minor 已关闭。**
> **边界（R2 时点）：当时 R3 尚未开始、`p1` tag 未创建；后续 R3 已通过（[docs/30](30-p1-r3-final-review.md)）、`p1` tag 已创建。`main` 仍未合并/推进，`p1/integration` 分支引用仍为 `80e0b2a`（`4100092` 已包含该提交及其历史），合并引用由 Lead/所有者决定。**
> **后续（2026-12-31）：R3 最终验收已通过（PASS，[docs/30](30-p1-r3-final-review.md)）；`p1` tag 已创建、P2 可启动。本记录保留 R2 时点证据。**
> 审核人：Lead（由独立审核会话执行） ｜ 依据：[docs/10](10-review-session-brief.md)、[docs/11 §3.3](11-p1-brief.md)、[docs/22](22-p1-pop-review.md)、[docs/25 §10.4](25-p1-interface-contract.md)、[docs/27](27-p1-observer-report-v2.md)

## 1. 审核结论与范围

- **R2 综合通过**：按 [docs/25 §10.4](25-p1-interface-contract.md) 的 R2 核对清单，全量回归、性能基准、2 年长跑、H3 只读/不入档、I3 迁移/兼容、冻结契约未改、入口启用 Eco+Pop 均已完成独立复核。
- **最终基线**：`p1/observer` HEAD `4100092`（`7c3b0ff` 修复 + 文档提交）。`git diff --check 80e0b2a..4100092` 退出码 0、无输出；`git status` 在审核开始时干净。
- **接受范围**：Eco、Pop、Observer 第二轮（入口 Eco+Pop、H2 15 模式、H3 四页、A7、J1）在最终基线上的集成结果。C1–C4/B2、D1–D3/E2、H1–H3/A7/J1、I3 在 P1 阶段均已有验收/审核证据。
- **不做 R3**：本记录不创建 `p1` tag、不给 P2 放行；R3 最终验收及创建 tag/推进 main 由后续步骤执行。

## 2. docs/28 四项 Minor 的关闭核对

| ID | 修复/核对 | 结果 |
| --- | --- | --- |
| R2-OBS-1 | `7c3b0ff` 将 20 个 J1 `*_sheet.json` 规范为 LF；`tools/_j1_assets.py` 在 Aseprite 导出后自动将 JSON 换行为 LF；`git diff --check 80e0b2a..4100092` 通过；报告 §10/§15 已更正范围措辞 | **关闭**；20 个 JSON 仅换行变更，PNG/`.aseprite` 未变（二进制未改） |
| R2-OBS-2 | `observer_panels.gd` 导出 `bytes` 改为 `text.to_utf8_buffer().size()`；`test_ui_observer2` 新增“报告字节数==实际 UTF-8 文件字节数”断言 | **关闭**；最终基线 `test_ui_observer2` 独立 **58/0**，自测称 58/0 |
| R2-OBS-3 | 3 个生成 `.uid` 已随 `7c3b0ff` 提交；工作树干净 | **关闭**；审核起始 `git status` 无未跟踪/未提交项 |
| R2-OBS-4 | docs/27 §1/§6/§10、README 改为“H2/H3 观察只读；A7 观察/导出只读，时间控制按设计推进/暂停 sim；不调用 Eco/Pop 数据动作门面、不写游戏存档” | **关闭**；措辞与独立探针结果一致 |

`f3f19e4..4100092` 仅涉及上述修复、`observer_panels.gd` 导出字节数一行、测试新增断言、工具 LF 处理、20 个 J1 JSON、3 个 `.uid` 与文档；**`scripts/sim/**`、`scripts/sim.gd`、`data/**`、`scenes/**`、`project.godot`、旧测试、`docs/17`/`docs/20` 未改**。

## 3. 最终基线全量回归（2026-12-31）

环境：Godot 4.7.2-stable（official）；`APPDATA=D:\creative\tmp\godot_appdata`；`--headless`（UI 为窗口）；`--quit-after` 仅作保护。以下为审核会话在 **`4100092`** 的独立复跑，不是实现会话自测引用。

| 套件 | 结果 | 耗时 | 说明 |
| --- | --- | ---: | --- |
| `test_sim.gd` | **206/0** | 49.9s | |
| `test_core.gd` | **131/0** | 14.1s | |
| `test_world.gd` | **97/0** | 11.6s | |
| `test_faction.gd` | **137/0** | 11.8s | |
| `test_data.gd` | **63/0** | 1.4s | |
| `test_ecology.gd` | **154/0** | 78.6s | |
| `test_population.gd` | **129/0** | 54.4s | |
| `test_legacy_migration.gd` | **132/0** | 96.6s | |
| `test_ui_observer2.gd` | **58/0** | 16.0s | R2-OBS-2 新断言；另一次单独的修复前/后定向复跑为 58/0（18.2s） |
| `test_ui_big.gd` | **55/0** | 10.1s | 新入口/选择器适配 |
| `test_ui.gd` | **126/0** | 19.8s | legacy 真实输入 |
| **合计** | **1288/0** | — | 206+131+97+137+63+154+129+132+58+55+126 |

- 无 `FAIL`、无 `SCRIPT ERROR`；与 docs/28 的 1287/0 基线相比仅新增 R2-OBS-2 的 1 项断言，旧断言未弱化/未跳过。
- `git diff --check 80e0b2a..4100092` 通过；`test_ui` 的截图生成/覆盖属于 gitignored captures，不影响提交范围。

## 4. 最终基线基准

| 基准（500 人/6 区） | 独立结果 | 判定 |
| --- | --- | --- |
| `bench_world.gd`（P0 默认路径） | 1800 步；**mean 1.8086ms、p50 0.876ms、p95 7.018ms、max 78.424ms**；12 系统 | **PASS** |
| `bench_population.gd` 1 势力（5Hz + Eco/Pop 1Hz） | 1800 步；**mean 2.9581ms、p50 1.230ms、p95 4.345ms、max 67.104ms**；alive 500、households 250、12 系统、Eco tick 61、账本 ok、食物安全 ok | **PASS ≤8ms** |
| `bench_population.gd` 3 势力 | 1800 步；**mean 2.9324ms、p50 1.155ms、p95 4.223ms、max 64.638ms**；alive 500、households 251、三族 167/167/166、3 聚落食物安全 ok、账本 ok | **PASS ≤8ms** |
| `bench_ecology.gd` | 1800 步；**mean 2.8096ms、p50 0.895ms、p95 8.584ms、max 108.337ms**；alive 500、11 系统、Eco tick 61、账本 ok | **PASS** |
| `bench_ui.gd`（1440×900，180 帧/场景，VSync 关；入口 Eco+Pop，H3 默认打开） | 14 场景全部 ≥60 FPS，**最低 81.2 FPS**（整图 1/3× running 1×：mean 12.32ms、p95 14.58ms、max 65.10ms）；最高 167.3 FPS；legacy 105.6；区域 running 115.6；生态阶段/种族/职业 127.5–132.4 | **PASS（≥60 FPS）** |

- 本机不同轮次数值有波动（例如 UI 基准前一轮最低 99.7 FPS、本次 81.2 FPS；`bench_ui` 仍全部满足 60 FPS，模拟 mean 均 ≤8ms）。本记录采用 **最终基线 `4100092`** 的这组结果。
- 基准数值较前轮略高但全部满足门槛；未发现功能性回退。性能尖峰（max）与 1Hz Eco/Pop tick/H3 刷新相关，继续列为 R3 观察/优化项（见 §6）。

## 5. 2 年长跑（最终基线 `4100092`，独立复跑）

命令：

```powershell
$env:APPDATA='D:\creative\tmp\godot_appdata'
& 'D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/longrun_population.gd' -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25
```

- 运行位置：审核会话在本地 `p1/observer` **`4100092`** 的干净工作树；全程不并行运行其他重测试/基准。
- **结果：`LONGRUN_POPULATION end checks=96 failed=0`**；内部 `elapsed_s=1581.6`（26 分 21.6 秒；任务外壳 elapsed 1583.8s，含启动/收尾）。
- **PERF**：`steps=432000`、`sim_s=14400.0`、`wall_s=1581.6`、**mean 3.6584ms、p50 1.2180ms、p95 11.3080ms、max 676.7990ms**、`slow_step=412299`。mean ≤8ms；p95 < 16.67ms（60 FPS 帧预算）。
- **年末 D201**：人口 **496**（min **492**、max **500**）、births **1235**、deaths **1239**、marriages **1003**、households **80**、homeless **0**；阶段 child/adult/elder = **42/289/165**；三族 **human 167 / fairy 167 / orc 162**。
- **死因**：老死 1130、饿死 82、力竭 23、病 4、冷死 0、孤儿监护 0；死亡合计 1239。与 R2-Pop/docs/24 记录逐项一致。
- **检查点**：D26/51/76/101/126/151/176/201 人口 500/500/500/500/500/500/500/**496**；min 498/498/497/492/492/492/492/492。
- **Eco/Pop 状态**：`eco_ok=true`、`eco_tick=14400`、`berries_left=427`；三聚落食物 per_capita = **9.32 / 12.46 / 1.42**，`ok=true`；6 区归属与三族人口分布成立，80 户、0 无家可归，户/配偶/亲子/监护引用一致性等 **96 项不变量全部通过**。
- **已知的 2 年尾部现象（非本轮新回归）**：D201 `at_risk: hunger>=90 124、health<30 24`；三聚落 `short=0.0/0.0/0.0`，但冬季饥饿余波尚在；与 R2-Pop 已接受的原型限制/R3 条件一致（docs/22 §3/§4、docs/27 §11）。未发现新的死锁、账本不守恒、跨区归属错乱或数值越界。
- 长跑没有加载玩家 UI，因此 `p1/observer` 第二轮对 UI 的改动不进入长跑热路径；`bench_ui` 的最终基线结果（§4）单独覆盖启用 Eco+Pop 的 UI 60 FPS。

## 6. 仍然开放、带入 R3 的已知项

- 长跑尾部冬季饥饿余波（D201 hunger>=90 124、health<30 24）与人口年末 -4（兽人 -4）：P1 原型已接受；R3 若要求零饥饿/更平滑，可调整 `berry_storage_cap`/`forage_yield`/采集者份额或 Eco 冬季再生，需走变更/复审。
- 长跑 `max` 尖峰（本轮 676.8ms）及 UI `max` 25–65ms：来自 Eco 1Hz 全图 tick、Pop 1Hz tick、H3 刷新/GC/寻路最坏步；mean/p95 达标。R3 记录/评估，必要时优化。
- 已接受的 P1 限制：无新 3×3 工坊（J1 门廊工作点徽记/门廊工作点）、Pop 伐木 `raw_wood_cap` 可超 F1 容量、无独立口渴、多势力聚落跨区（`region_id=-1`）与按聚落 cap、H3 区域资源账本为全局（非区域账本）、H3 食物安全默认聚落、A7 不提供调度系统开关/频率修改（只读状态/时间控制/导出）。依据 docs/22 §3/§4、docs/27 §11。
- 以上均不构成本轮 R2 的 Blocker；R3 才能做最终放行决定。

## 7. R2 清单逐项确认

| docs/25 §10.4 R2 项 | 结果/证据 |
| --- | --- |
| 合并后全量回归、旧断言不弱化、`git diff --check` | **1288/0**（§3）；`git diff --check` 通过；旧测试未被弱化 |
| Pop/Eco/P0 基准 | 最终基线全部 PASS（§4）；UI 基准最低 81.2 FPS |
| 500 人/6 区/5Hz + Eco 1Hz + Pop 1Hz + 入口启用 Eco+Pop 的 UI 60 FPS | `bench_ui` 最终基线全部 ≥81.2 FPS |
| 5Hz 2 年长跑复测 | **96/0**，D201 496（§5） |
| H3 只读/不入档 | `test_ui_observer2 58/0`（含只读签名/导出断言）+ 独立探针（docs/28 §5，30/30） |
| I3 迁移/加固/兼容/拒绝测试 | `test_legacy_migration` **132/0** |
| docs/17、docs/20 冻结语义未改、入口 Eco+Pop | `git diff` 保护路径为空；`test_ui_observer2`/`bench_ui` 入口验证 |

**R2 综合：通过（PASS）。** 本轮不再有待关闭的 R2-OBS Blocker/Major/Minor。

## 8. 下一步（R3 最终验收）

1. 按 [docs/11 §3.3](11-p1-brief.md) 与 [docs/10](10-review-session-brief.md) 做 R3 全项核对：设计纲要 §10 全部验收、性能/500 人/UI、2 年长跑证据、R3 条件（冬季饥饿余波/性能尖峰/`raw_wood_cap`/可见工坊/UI 迁移提示等）。R3 可复用本记录与 docs/28 的独立证据，避免无意义地重复长跑；如最终基线不再改变代码，本记录即最终 R2 证据。
2. R3 需独立确认后，才由审核会话/Lead 创建 **`p1` tag**、把 P1 合入/推进 `main`（按所有者决定）、更新 GitHub 默认展示，并放行 P2。当前 `p1/integration` 分支引用仍在 `80e0b2a`；`4100092` 包含它，可由 Lead/所有者按 R3 结论合并。
3. 本记录不创建 tag、不合并 main、不启动 P2。

## 9. 审核工件与洁净度

- 审核开始时工作树干净（修复提交已提交 3 个 `.uid`）；审核只新增/更新文档，不改实现代码、测试、数据或资产。
- 长跑与最终回归/基准日志保存在工作区外 `D:\creative\tmp\p1-observer-r2-review`（未入库）；长跑日志 `longrun_population_4100092.log`。
- 未再运行额外长跑；上一轮 2 年长跑（docs/28 时点）未跑，本轮只跑一次最终基线长跑。
- 最终审核记录与状态同步提交后，`p1/observer` 的最终证据基线为包含本记录的 HEAD；实际代码基线仍为 `4100092`（本记录仅文档）。
