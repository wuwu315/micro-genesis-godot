# P1-Lead 集成交付审核记录（p1/integration / I3 / 契约交接）v1.0

> 日期：2026-12-30 ｜ 审核对象：`p1/integration` **HEAD `30730fa`**（代码基线 **`d99a691`**；合并提交 **`77ce3a9`**；交付报告 [docs/24](24-p1-lead-report.md)、索引 [docs/25](25-p1-interface-contract.md)）
> **结论：通过（PASS）——P1-Lead 集成交付（M0–M4）审核通过，可作为交回 `p1-observer` 的基线。**
> 审核人：Lead（由独立审核会话执行） ｜ 依据：[docs/23 集成工作文档](23-p1-lead-brief.md)、[docs/10 审核会话文档](10-review-session-brief.md)、[docs/11 P1 总任务](11-p1-brief.md)、[docs/17 Eco 冻结契约](17-p1-eco-interface-addendum.md)、[docs/20 Pop 冻结契约](20-p1-pop-interface-addendum.md)、[docs/22 R2-Pop](22-p1-pop-review.md)
> 边界：本审核只验收 **P1-Lead 的合并/共享 hook/契约整合/I3/交接**；**不是 R2 综合，也不是 R3 最终验收**。`p1-observer` 的入口启用 Eco+Pop、H2 深化、H3/A7/J1 仍未完成。按用户要求**本轮不跑 2 年长跑**；`p1` tag 未创建，`main` 未合并。

## 1. 审核结论

1. **合并可接受**：`p1/integration` 同时包含 `p1/pop`（含 Eco）与 `p1/observer` 的 R1 成果；合并提交 `77ce3a9` 的父提交为 `3ac330c` 与 `01cbaf0`，两侧历史完整保留。合并只自动带入 Observer 的 `scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` 与 docs/15/16；`scripts/sim/**`、`scripts/sim.gd`、`save.gd` 在合并提交相对 `p1/pop` **零改动**。
2. **I3 通过**：接受 `d99a691` 的显式迁移策略与实现——默认读档不迁移、不自动启用 Eco/Pop；v1 legacy 与 v3 legacy 保持原版本；v2/v3 大世界经显式 API/读档选项迁移到 v4（默认 eco-only，`population_systems:true` 为 full）；v4 永不被 migrate 改写；迁移是“迁移时刻的期初建立”而非历史重建。E-R2-5 常量/文案、F-1 RNG 流清理、F-2 `world_config` 类型校验均通过独立探针。
3. **契约/交接可接受**：[docs/25](25-p1-interface-contract.md) 作为**非冻结**的整合/索引/交接文档使用；Eco/Pop 的唯一规范仍是已冻结的 docs/17、docs/20，P0 仍是 docs/03。docs/25 的 §9 Lead 决定、§10.3 历史表述 errata 与本审核记录不冲突。I3 策略在本审核中确认为集成基线的一部分；R2/R3 仍需在最终 `p1-observer` HEAD 上复核。
4. **无 Blocker / Major**；三项 **Minor 文档勘误**（不影响代码、测试、契约语义或交接），见 §6。结论为通过。
5. **沿用上一阶段已关闭项**：E-R2-2（蓝图落位与 `_complete_site` 清地归因）、E-R2-6（死亡携带物退回）在 `p1/pop` 已由 docs/22 关闭；本次合并/I3 未改 `scripts/sim/population.gd`、`population_systems.gd`、`ecology.gd`，`test_population` 129/0 全绿。

## 2. 提交图、范围与保护路径

### 2.1 提交图（审核时）

| 提交/引用 | 内容/指向 |
| --- | --- |
| `30730fa`（HEAD） | docs 收尾：docs/24、docs/25、docs/23 注记与状态同步；代码不变 |
| `d99a691` | **I3 代码基线**：`sim.gd`、`save.gd` 加性改动 + `tests/test_legacy_migration.gd`（+.uid）+ README I3 小节 |
| `a85d168` | 补 Observer 3 个 `.uid`（R1-N1） |
| `77ce3a9` | 合并提交；父 `3ac330c`（`p1/pop`，含 Eco）+ `01cbaf0`（`p1/observer`，tag `p1-observer-r1`） |
| `3ac330c` | `p1/pop`（= `40585e9` R2-Pop 验收 + docs/23 索引）；底座为 `p1/eco` `2fcacec` |
| `main` | **`e9dde08`**；main tip 未移动、未 fast-forward 到集成；但它是集成 HEAD 的祖先（全部工作分支自其派生）。详见 R-INT-3 |
| tags | 既有 `p0-core`/`p0-world`/`p0-data`/`p1-observer-r1` 等指向未变；**无 `p1` tag** |

### 2.2 差异面

- `git diff --name-status 3ac330c..HEAD`（22 项）：代码/测试仅 `scripts/main.gd`（来自 Observer）、`scripts/ui/observer_ui.gd`（新）、`scripts/sim.gd`、`scripts/sim/save.gd`（I3）、`tests/test_ui_big.gd`/`tests/bench_ui.gd`/`tests/test_legacy_migration.gd`（新）及 4 个 `.uid`；其余为 docs。
- **Observer 不作静默改写**：`scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` 相对 `01cbaf0` 差异为空。
- **Pop/Eco 不作静默改写**：`scripts/sim/**`（含 `ecology.gd`、`population_systems.gd`、`population.gd`、`entities.gd`）在 `3ac330c..d99a691^`（I3 前）差异为空；I3 只涉及 `sim.gd`/`save.gd`，未改 `data/**`、`assets/**`、`scenes/**`、`project.godot`、`tools/**`。
- **旧测试不改/不跳过**：`git diff --name-status 3ac330c..HEAD -- tests` 仅 `A`（新增）`bench_ui.gd`、`test_ui_big.gd`、`test_legacy_migration.gd` 及 `.uid`；既有 8 个 UI/模拟/Eco/Pop 测试零修改。
- **冻结文档原文未动**：docs/17–22 相对 `3ac330c` 零 diff；docs/15/16 随 Observer 带入。docs/23–25 为集成文档。
- `git diff --check 3ac330c HEAD` 通过；初始工作树干净。既有 tag / `main` 未移动。
- **入口现状按交接预期，不是缺陷**：`scripts/main.gd` `_toggle_world_mode()` 仍传 `{seed, population:500, population_hz:5.0, ecology_hz:1.0}`，未传 `ecology`/`population_systems`；即当前大世界按钮/F2/`-- --big` 仍为 P0 大世界 12 系统/v2。交回 `p1-observer` 显式启用（详见 docs/24 §12）。

## 3. 独立回归（审核会话复跑，2026-12-30）

环境：Godot 4.7.2-stable（official）；`APPDATA=D:\creative\tmp\godot_appdata`；项目 `D:\creative\micro-genesis-godot`；seed 20261229。headless 套件除 UI 外；UI 套件为窗口模式。全新有效运行均在最终代码 `d99a691` 的工作树上完成（HEAD 仅多 docs）。

| 套件 | 结果 | 耗时 | 说明 |
| --- | --- | --- | --- |
| `test_sim.gd` | **206/0** | 48.8s | headless |
| `test_core.gd` | **131/0** | 13.2s | headless |
| `test_world.gd` | **97/0** | 11.0s | headless |
| `test_faction.gd` | **137/0** | 10.9s | headless |
| `test_data.gd` | **63/0** | 1.2s | headless |
| `test_ecology.gd` | **154/0** | 70.8s | headless |
| `test_population.gd` | **129/0** | 48.5s | headless；含 E-R2-6 与蓝图 E-R2-2 |
| `test_legacy_migration.gd` | **132/0** | 88.0s | headless；I3 新增套件 |
| `test_ui.gd` | **126/0** | 20.8s | 窗口；旧 UI 真实输入全通过 |
| `test_ui_big.gd` | **51/0** | 9.2s | 窗口；H1/H2 大世界入口/镜头/小地图/模式/只读 |
| **合计** | **1226/0** | — | P0 760（含 UI 126）+ Eco 154 + Pop 129 + I3 132 + UI big 51 |

- 有效运行无 `FAIL`、无 `SCRIPT ERROR`；`test_ui` 的首次尝试曾被 `--quit-after` 保护提前截断，未计为证据；以更长的保护重跑后完整打印 `UI_SELFTEST passed=126 failed=0`。没有修改任何测试或断言。
- 审核会话临时探针/截图已删除；测试没有改动实现文件。

## 4. 独立基准（最终代码 `d99a691`，500 人/6 区）

| 基准 | 复跑结果 | 判定 |
| --- | --- | --- |
| `bench_population` 1 势力（5Hz + Eco 1Hz + Pop 1Hz，60 模拟秒） | worldgen+attach 1044.8ms；**mean 2.7415ms、p50 1.077ms、p95 3.844ms、max 56.985ms**；alive=500、households=250、12 系统、`ledger_ok=true`、food_security ok | **PASS ≤8ms** |
| `bench_population` 3 势力（同上） | worldgen+attach 763.5ms；**mean 2.6723ms、p50 1.054ms、p95 3.684ms、max 63.771ms**；alive=500、households=251、human/fairy/orc=167/167/166、3 聚落 food ok、12 系统、账本 ok | **PASS ≤8ms** |
| `bench_ecology`（5Hz + Eco 1Hz，60 模拟秒） | worldgen 525.3ms；**mean 2.5925ms、p50 0.763ms、p95 8.506ms、max 103.802ms**；alive=500、11 系统、Eco tick 61、账本 ok | **PASS** |
| `bench_world`（P0 默认大世界路径） | worldgen 458.7ms；**mean 1.6108ms、p50 0.773ms、p95 6.162ms、max 69.786ms**；P0 路径不回归 | **PASS** |
| `bench_ui`（窗口；1440×900；180 帧/场景；VSync 关） | 11 个场景均 ≥60 FPS：legacy 111.6；big paused 89.9（repeat 88.4、running 79.2）；region paused 106.0、1.5× 120.8；资源 108.9、人口 109.0、群系 110.2；region running 105.9；legacy_after 130.7 | **PASS（最低 79.2 FPS）**；默认入口为 P0 大世界，**未启用 Eco+Pop** |

- 与 docs/24 §8 的 Lead 结果同量级，均满足预算（微小差异为环境波动）。
- **Eco+Pop 启用后的 UI 60 FPS 仍属 `p1-observer` 下一任务与 R2/R3 验收**，本次不能据此签字。

## 5. 独立探针（I3 / 合并门控 / 失败原子性，43/43）

审核会话自写临时脚本 `tests/_review_probe_integration.gd`（不入库，运行后已删除）；headless，seed 20261229，**`REVIEW_PROBE_INTEGRATION passed=43 failed=0`**（26.3s）。覆盖：

1. **门控/常量**：`Sim.new()` legacy=6 系统/v1/无 Eco+Pop；默认大世界=12 系统/v2/无 Eco+Pop；Eco-only=11 系统/v4/无 `population`；Pop full=12 系统/v4/含 `population` 与个体 `pop` 字段；`Save.VERSION=3`、`ECOLOGY_VERSION=4`、`BIG_VERSION=2`、`LEGACY_VERSION=1` 不变。
2. **默认读档不迁移/不自动启用**：v2→Pop 运行时=关闭 Eco+Pop/12 系统/v2/签名==源档；v4 Eco-only→Pop 运行时=关闭 Pop/11 系统/签名==源档；v4 Pop=保持 12 系统/签名==源档；v1→Pop 运行时=legacy/6 系统/签名==源档。
3. **v2→v4**：默认调用为 eco-only（无 population/pop 字段），`population_systems:true` 为 full；成功 `migrated/from_version/to_version/notes` 正确；**调用方 Sim 签名始终不变**；结果载入签名稳定；两次迁移逐字节一致；迁移结果独立续跑 4 秒逐字节一致且 Eco 账本 ok。
4. **v3 大世界 + F1→v4 full**：保留 2 势力/2 聚落、既有种族/归属、人数、`next_*` id；既有 F1 势力/聚落记录与库存**逐字节不变**；Pop caps 按 2 聚落分区、合计=population_cap；载入 12 系统/签名稳定。
5. **保持与升级路径**：v1→v1、v3 legacy→v3、v4 Eco-only（即使传 `population_systems:true`）→v4 不升 Pop、v4 Pop→v4 不降级，均 `migrated:false` 且值逐字节不变；v4 Eco-only 的文档化升级 `load → enable_population → save` 成功。
6. **坏档/坏选项**：v2+游离 `population`、v4 `world_config.population_systems` 类型错、v5、v4 缺 `ecology`、v4 Pop 未知户成员均 clean reject、**无 `value`**、目标 Sim 签名不变；未知选项、`polities`、非正 `ecology_hz`、非正 `population_cap`、无 Pop 却给 Pop 专属选项、非 bool 选项均拒绝且不改调用方。
7. **读档选项/文件**：`migrate:false`+迁移选项、`migrate:true`+`polities` 均拒绝且目标不变；`migrate:true` v2→eco-only/full 正确；`migrate:true` v1 仍 legacy；`load_game(path, {"migrate":true,"population_systems":true})` 成功且**源文件字节保持不变**（不写回）。

### 5.1 I3 已知限制的处置

- **F-3**（`scheduler.paused` 等畸形类型仍宽松容错、数值垃圾字符串走 `_parse_int`）为既有容错语义，I3 未扩大范围；R2/R3 记录为后续加固候选，**不阻塞集成**。
- **F-4**（迁移=期初建立，非历史重建）已写入 docs/25 §7.2/§10.3；`p1-observer` 若提供迁移 UI，必须显示 `notes`；不阻塞集成。
- **F-5**（v4 `population` 块/`population_systems` 宽松归一、Eco-only 中游离 `persons[].pop` 忽略）保持既有行为；不阻塞集成。
- **v4 Eco-only → full** 不在 migrate 内，按已记录的 `load → enable_population → save` 路线；已由探针确认。**v1/v3 legacy 保持**与 docs/17 §9.2 的建议一致；docs/25 §10.3 已解释 docs/11 的“v1→v4”概括表述，本审核接受该口径。

## 6. 发现（无 Blocker/Major；Minor 不阻塞）

| ID | 严重度 | 状态 | 发现 | 影响/建议 |
| --- | --- | --- | --- | --- |
| **R-INT-1** | Minor（文档） | 记录，不阻塞 | docs/24 §2.2（第 55 行）写 `test_legacy_migration.gd +575`、`save.gd +202/−24`、`sim.gd +52/−3`；docs/25 §7.4（第 370/415 行）也写 `+202/−24`、`+52/−3`。实际 `git show --numstat d99a691`：`save.gd +206/−20`、`sim.gd +51/−4`、`test_legacy_migration.gd +662`（文件 662 行，其中 575 个非空行）、`.uid +1`、`README.md +9`。 | 纯文档计数偏差，代码/测试/契约语义均不受影响；建议后续把这几个位置改为 `git numstat` 值，或引用本记录。**本审核以 git numstat 为准**。 |
| **R-INT-2** | Minor（文档覆盖表述） | 记录，不阻塞 | docs/24 §6.6 写“`test_population` 覆盖 `place_blueprint_at_tile` 路径 + `_complete_site` 路径（E-R2-2）”。实际 `test_population` 的 E-R2-2 断言集中在蓝图落位；`_complete_site` 路径由 **R2-Pop 独立探针 B**覆盖（见 docs/22 §2.4），不是该测试的显式断言。 | 无功能缺口：`population.gd` 的清地钩子在合并/I3 前后逐字节未变，R2-Pop 已用独立探针确认；测试总数 129/0 仍真实。建议将报告表述改为“test_population 覆盖蓝图；R2-Pop 探针覆盖 `_complete_site`”。 |
| **R-INT-3** | Minor（文档/Git 说明） | 记录，不阻塞 | docs/24 §2.1（第 44 行）写 `git merge-base --is-ancestor main HEAD` 为非 0（“main 不是集成 HEAD 的祖先”）。实际审核时该命令退出码为 **0**：`main`/`e9dde08` 是集成 HEAD 的祖先（`git merge-base main HEAD`=`e9dde08`；`main..HEAD` 当时 50 个提交，全部 P1 工作分支自 main 派生）。 | “main 未合并/未推进”的**交付边界仍成立**：main tip 仍 `e9dde08`，没有把集成 fast-forward 或合入 main；但“非祖先”的 Git 断言写反。建议改为“main tip 保持 `e9dde08`，集成未合入/推进 main；main 是集成的祖先”。不影响代码、测试、tag 或交接。 |

**非发现/交接项**：入口仍为 P0 大世界（docs/24 §4.2/§12 已明确交代）；H2 生态/种族/职业模式、H3 只读观察台、A7/J1 未实现；以上均为已分配、已记录且未声称完成的后续范围，不构成本次交付缺陷。

**审核侧文档联动**：docs/README 更新时修正了其对 docs/24 的交叉引用（交接清单在 §12，非 §6）；不改变 Lead 报告正文或验收结论。

## 7. 用户约束与未复跑项

- 用户明确要求本轮**不跑 2 个游戏年的长跑**。本审核**没有启动** `longrun_population.gd` 或任何 200 日测试。
- 仅核对了 Lead 的既有输出工件 `D:\creative\tmp\p1-lead\out\longrun-pop.out.txt`（工作区外）：`LONGRUN_POPULATION end checks=96 failed=0 elapsed_s=2032.2`、D201 人口 496（min 492/max 500）、三族 167/167/162、`PERF mean 4.7011ms / p95 16.4610ms / max 906.7170ms`，与 docs/24 §9 一致。**这是工件核对，不是本审核的独立长跑验收**。
- 集成侧验证结论不依赖“重跑长跑”：合并前后 `scripts/sim/**`（Eco/Pop）零改动，I3 不进入长跑热路径；但 **R2 综合/R3 仍必须在启用 Eco+Pop 的最终 `p1-observer` HEAD 上执行一次独立 5Hz/500 人/3 势力 2 年长跑**，并复测 UI 60 FPS、冬季饥饿余波与长跑尾延迟。该条件未被本审核免除。
- 本审核未跑 `longrun_ecology.gd` 或任何长跑；此前 R2-Pop/R2-Eco 的长跑记录仍为各自阶段的证据，不替代最终验收。

## 8. 通过后条件与下一队列

1. **`p1-observer` 从此分支继续**（以本审核提交后的 HEAD 或至少 `30730fa` 为基线；不要 rebase/丢弃合并历史）：
   - 大世界入口（顶栏/F2/`-- --big`）改为显式 `ecology:true` + `population_systems:true`（保持 legacy 默认）；12 系统/v4；切回 legacy 清 Eco/Pop；
   - H2 深化（Eco/种族/职业等只读模式）；H3 只读观察台/因果/区域面板；A7/J1；
   - 如提供旧档迁移 UI，使用 I3 API 并展示 `notes`；默认读档不自动迁移；
   - 更新 `test_ui_big`/`bench_ui` 的启用后断言与证据（不弱化只读/不入档/性能断言）。
2. **R2 综合**：在最终 `p1-observer` HEAD 上复核合并后全量回归（当前基线 1226/0，之后按增量）、500 人基准、**启用 Eco+Pop 的 UI 60 FPS**、5Hz 2 年长跑、H3/入口验收；docs/17/20 冻结语义不得被静默改写。
3. **R3 最终验收**：docs/11 §3.3/docs/10 §7 全项、docs/22 §4/§6 条件、独立长跑与 UI 证据通过后，才由审核会话/Lead 创建 `p1` tag、放行 P2。**本记录不创建 tag，不合并 `main`。**

## 9. 审核工件与洁净度

- 审核会话临时探针：`tests/_review_probe_integration.gd`（及运行产生的 `.uid`）已删除；没有写入/保留测试或实现修改。
- 窗口测试/基准生成的 `captures/ui-*.png`、`captures/big-*.png` 已清理（保留 `.gdignore`）；未删除任何用户编辑器或源资产。
- 审核结束时仓库仅有本记录及状态文档的待提交改动；`git diff --check` 通过。测试/基准输出保存在工作区外 `D:\creative\tmp\p1-lead-review`（未入库）。
- 本记录写入后，`p1/integration` 的修复基线应以包含本记录的新 HEAD 为准；最终哈希与推送状态见交付回复/提交记录。
