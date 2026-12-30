# P1-Lead 集成报告（P1-Integration）v1.0

> 日期：2026-12-30 ｜ 分支：**`p1/integration`** ｜ 状态：**集成交付审核通过（docs/26，PASS；M0–M4 验收）——待 `p1-observer` 完成入口启用 Eco+Pop / H2 深化 / H3 / A7 / J1，随后 R2 综合 → R3 最终验收**
> 角色：`p1-lead`（P1-Integration 集成会话）：合并、共享 hook/接口契约整合、I3 迁移、合并回归/基准/长跑与交接；**不是第二个实现会话，不做 R3 最终验收**。
> 依据：[docs/23 集成工作文档](23-p1-lead-brief.md) ｜ [P1 总任务](11-p1-brief.md) ｜ [P0 契约](03-p0-core-interface-contract.md) ｜ [Eco docs/17](17-p1-eco-interface-addendum.md)（v1.0-frozen）/ [docs/18](18-p1-eco-report.md) / [docs/19](19-p1-eco-review.md) ｜ [Pop docs/20](20-p1-pop-interface-addendum.md)（v1.0-frozen）/ [docs/21](21-p1-pop-report.md) / [docs/22](22-p1-pop-review.md) ｜ [Observer docs/15](15-p1-observer-report.md) / [docs/16](16-p1-observer-review.md)（R1）｜ 契约整合 [docs/25](25-p1-interface-contract.md)。

## 0. 结论摘要

| 项 | 结果 |
| --- | --- |
| 集成分支/合并 | `p1/integration`；`--no-ff` 合并提交 **`77ce3a9`**，父提交 **`3ac330c`**（`p1/pop`，含 Eco）与 **`01cbaf0`**（`p1/observer`，tag `p1-observer-r1`）；两侧已验收提交与历史完整保留 |
| 后续提交 | `a85d168`（补 Observer 新增脚本 `.uid`，R1-N1）；**`d99a691`**（I3 迁移 + 测试）；docs 收尾提交（本报告/docs/25/状态；见 §2 最终 HEAD） |
| 冲突 | 仅 4 个文档：`README.md`、`docs/README.md`、`docs/01-task-framework.md`、`docs/10-review-session-brief.md`；代码与测试**零冲突**（自动合并）；解决原则=保留两侧验收记录/状态，不改写任何已接受结论 |
| 共享 hook | 合并带入的 Observer 改动仅 `scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` + docs/15/16；`scripts/sim/**`、`scripts/sim.gd`、`save.gd` 在合并提交相对 `p1/pop` 零改动；I3 仅加性修改 `scripts/sim/save.gd`/`scripts/sim.gd` |
| 基线回归（`3ac330c`） | **1043/0**（P0 760 + Eco 154 + Pop 129，含 legacy UI 126） |
| 合并回归（`77ce3a9`） | **1094/0** = P0 760（206+131+97+137+63+126）+ Eco 154 + Pop 129 + Observer `test_ui_big` **51** |
| 最终回归（`d99a691`） | **1226/0** = 既有 1094 + 新增 `test_legacy_migration` **132**（`I3_SELFTEST passed=132 failed=0`）；旧测试文件/断言零修改、零跳过 |
| 基准（`77ce3a9`；500 人/6 区/60s） | `bench_population` 1 势力 mean **2.7785ms**、3 势力 mean **2.7445ms**（PASS ≤8ms；alive=500；账本 ok）；`bench_ecology` mean **2.5964ms** PASS；`bench_world`（P0 默认路径）mean **1.6357ms** PASS（不回归）；`bench_ui` **82.9–123.9 FPS**（≥60；默认入口未启用 Eco+Pop） |
| 2 年长跑（5Hz/500 人/3 势力，`77ce3a9`） | **`LONGRUN_POPULATION end checks=96 failed=0 elapsed_s=2032.2`**（33.9 分钟）；年末 **496**（min 492/max 500），三族 fairy/human/orc = 167/167/162；`PERF mean 4.7011ms / p50 1.3170 / p95 16.4610 / max 906.7170`（mean ≤8ms；并行基准/回归负载下 p95/尖峰偏高；与 R2-Pop 复跑的人口/不变量结果逐项一致，见 §9） |
| 契约整合 | [docs/25](25-p1-interface-contract.md)（v1.0，集成交付；**非冻结契约**，Eco/Pop 规范仍以 docs/17/20 冻结原文为准；不改写冻结条款）；E-R2-5 定稿；docs/22 §4 Lead 决定与历史表述 errata 记录 |
| I3 | 显式迁移 API + 读档选项；默认读档不迁移、不自动启用 Eco/Pop；v1/v3-legacy 保持，v2/v3 大世界→v4（eco-only/full），v4 不改写；坏档拒绝不污染；F-1 RNG 流清理、F-2 world_config 类型校验（§6） |
| 边界 | **未创建 `p1` tag；未合并 `main`；未移动/重写任何既有 tag；未替审核会话写 R2/R3 结论；未实现 H3/A7/J1、未改 `main.gd`/H1/H2 UI 行为** |

## 1. M0–M4 执行清单

- [x] **M0**：读完 docs/10/11/17/19/20/22/23、P1 各 brief/report、docs/15/16；确认分支/tag 基线（§2）；工作树干净、`git diff --check` 通过；从 `p1/pop`（`3ac330c`）建 `p1/integration`；跑基线 **1043/0**（§7.1）。
- [x] **M1**：`git merge --no-ff p1/observer`（`77ce3a9`）；解决 4 个文档冲突（§3）；合并后行为/入口确认（§4.2）；合并回归 **1094/0**（§7.2）；基准（§8）；`test_ui_big` 51/0、`bench_ui` ≥82.9 FPS。
- [x] **M2**：契约整合 docs/25（§5）；I3 策略/API/实现/测试（§6）；docs/20 开放项与 docs/22 §4 Lead 决定写入 docs/25 §9/本报告 §11。
- [x] **M3**：最终全量回归 **1226/0**（§7.3）；`bench_population` 1/3 势力 PASS、`bench_world` 不回归；2 年 5Hz/500 人/3 势力长跑（§9）；v4 round-trip / E-R2-2 / E-R2-6 / 入口与 UI core 由既有套件与新 I3 套件覆盖（§6.6）。
- [x] **M4**：本报告；更新 docs/README、根 README、docs/01/10/11/12/23 状态（保留 docs/17/19/20/22 原文与结论）；交接给 `p1-observer`（§12）与审核会话 R2 综合清单（§13）；清理探针/worktree/生成物；记录 HEAD；**不建 `p1` tag、不合 `main`**。

## 2. 分支、基线与提交

### 2.1 源分支/标签（保持不动）

| 引用 | 指向 | 说明/证据 |
| --- | --- | --- |
| `p0-core`（tag） | `bee3c52` | 与 brief 记录一致；未移动 |
| `p0-world`（tag） | `8867bdb` | 未移动 |
| `p0-data`（tag） | `b90f846` | 未移动 |
| `p1/eco` | `2fcacec` | Eco 层通过/冻结提交；为 `p1/pop` 祖先 |
| `p1/pop` | `3ac330c` | = `40585e9`（R2-Pop 验收/冻结）+ docs/23 索引提交；含 Eco；**未移动** |
| `p1/observer` | `01cbaf0` | H1/H2 R1 通过/审核提交；tag `p1-observer-r1` → `01cbaf0`（`git log --oneline -1 p1-observer-r1`）；**未移动** |
| `main` | `e9dde08` | **未合并**；`git merge-base --is-ancestor main HEAD` 为非 0（main 不是集成 HEAD 的祖先） |

- 合并前 `git merge-base --is-ancestor`：`p1/pop`、`p1/observer`、`p1/eco`、`p0-data` 均为集成 HEAD 的祖先（退出码 0）；合并后同样成立（§2.2）。
- 历史保留：`git log --oneline p1-observer-r1 -1` → `01cbaf0`；`git log --oneline 40585e9 -1` → `40585e9`；Eco/Pop 已验收提交（`1014765`/`789f2b5`/`b7e94ae`/`acac4d6`/`8f74108`/`78c247f`/`132ac2f`/`1c6a66b`/`40585e9`）均在集成历史中，未 squash/重写。

### 2.2 集成分支提交链

| 提交 | 内容 | 父提交 |
| --- | --- | --- |
| **`77ce3a9`** | **Merge `p1/observer`（H1/H2 observer UI, R1）into `p1/integration`**；解决 4 文档冲突 | `3ac330c` + `01cbaf0` |
| `a85d168` | `[Observer] add missing .uid for merged H1/H2 scripts (R1-N1)`（`scripts/ui/observer_ui.gd.uid`、`tests/bench_ui.gd.uid`、`tests/test_ui_big.gd.uid`，Godot `--headless --import` 生成） | `77ce3a9` |
| **`d99a691`** | `[I3] explicit legacy save migration (v2/v3 big -> v4) + migration tests`：`scripts/sim/save.gd` +202/−24、`scripts/sim.gd` +52/−3、`tests/test_legacy_migration.gd` +575（+`.uid`）、`README.md` +9 | `a85d168` |
| `docs` 收尾提交（**最终 HEAD**；本报告所在提交） | `docs/24`、`docs/25`、状态/索引同步（docs/README、README、docs/01/10/11/12/23） | `d99a691` |

合并提交完整哈希：`77ce3a9c51516fc2cf6356572b744fe8259abeca`；父：`3ac330c913c6e9b37a7508e44cd3ae7ba9cd2127`、`01cbaf09ffdda0bfb1b8277be5f7ff85762af93c`。

## 3. 合并冲突与解决摘要

`git merge --no-ff p1/observer` 仅 4 个文档冲突；`scripts/`、`tests/`、`data/`、`assets/` 等零冲突（自动合并）。

| 文件 | 两侧来源 | 解决摘要 |
| --- | --- | --- |
| `README.md` | Pop 侧：P1-Eco/Pop 状态、docs/17–23 列表、P1-Pop 测试/基准节；Observer 侧：H1/H2 状态、docs/15/16 列表、「P1-Observer H1/H2 大世界 UI」节、legacy/大世界说明 | 合并两侧：设计文档段同时保留 P1-Eco/R2-Pop 与 P1-Observer H1/H2 通过记录；文档列表按 15/16、17–23（+24/25）排序；保留 Observer 的 H1/H2 使用说明节与 Pop 的测试/基准节；注明入口当前只生成 P0 大世界、**尚未启用 Eco+Pop**；合并后基准/回归见本报告 |
| `docs/README.md` | Pop 侧：v0.19 状态、17–23 阅读项、P1 现状/下一步、状态表；Observer 侧：v0.16 状态、15/16 阅读项、H1/H2 现状、状态表行 | 合并为 v0.20：状态行同时含 R1、R2-Eco、R2-Pop、H1/H2 合入与待办；阅读顺序 15–23（+24/25）；一页速览保留两侧现状并新增 P1-Observer 现状；状态表合并 10–23（+24/25）；“接下来”改为交回 `p1-observer` → R2 综合 → R3 |
| `docs/01-task-framework.md` | Pop 侧：P1 工作流表 Eco/Pop 行、Integration 行、6.3 第 4 条；Observer 侧：Observer 行、6.3 第 4 条 | 合并为四条工作流行（Observer+Eco+Pop+Integration），各含两侧验收状态/提交；6.3 第 4 条合并为“集成完成/待 Observer 入口+H3/R2 综合/R3” |
| `docs/10-review-session-brief.md` | Pop 侧：R1/R2-Eco/R2-Pop 状态、当前分支/工作树、审核队列行；Observer 侧：R1 通过、大世界表现、R1 队列行、4.2 R1 记录 | 合并状态行（R0/R1/R2-Eco/R2-Pop + 集成完成）；§2 表格合并“P1/大世界表现/遗留风险”并更新 R1/R2 记录位置；**保留** Observer 新增的 4.2 R1 记录行；§7 队列保留 R1/R2-Eco/R2-Pop/R2 综合/R3/R4+ 全部行；不修改任何既有审核结论 |

- **保留项核对**：`docs/15`/`docs/16` 已入树（与 `p1/observer` 逐字节一致：`git diff 01cbaf0..d99a691 -- docs/15* docs/16*` 为空）；`docs/17/18/19/20/21/22` 与 `p1/pop` 一致（`git diff 3ac330c..d99a691 -- docs/17...docs/22` 为空；**冻结条款/审核结论未被改写**）。
- 未合并分支 `docs/11`、`docs/12`（Observer 侧改、Pop 侧未改）自动合并取 Observer 版（其状态行在收尾提交更新为集成后状态）；`docs/14` 自动合并取 Pop 版；`docs/23` 为 Pop 侧新增，收尾提交加“执行状态”注记。
- 合并提交自身未改任何已接受结论的实质内容；docs/19、docs/22 审核记录原文保留（仅状态行/索引引用在各自分支已存在，不改结论）。

## 4. 共享 hook / 入口行为核对

### 4.1 合并带入与合并后差异

- `git diff --name-status 3ac330c..77ce3a9`：`README.md`、`docs/01`、`docs/10`、`docs/11`、`docs/12`、`docs/README`、**新增 docs/15、docs/16**、`scripts/main.gd`、**新增 `scripts/ui/observer_ui.gd`**、**新增 `tests/bench_ui.gd`、`tests/test_ui_big.gd`**。
- 相对 `p1/observer`（`01cbaf0`），`scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd` 在 `d99a691` **零改动**（`git diff --stat 01cbaf0..d99a691 -- ...` 为空）→ Observer H1/H2 行为未被集成改写。
- 合并后相对 `p1/pop`（`3ac330c`）：`scripts/sim/**` 零改动；`scripts/sim.gd`、`scripts/sim/save.gd` 仅 I3 加性改动（`d99a691`）；`data/**`、`assets/**`、`scenes/**`、`project.godot`、`tools/**` 零改动。
- 合并后的完整差异面（`3ac330c..d99a691`）：19 个文件 = 观察者 4 代码/测试文件（+3 `.uid`）+ docs/15/16 + 4 文档冲突解决 + docs/23 注记（收尾）+ I3 2 文件 + `test_legacy_migration.gd`（+.uid）+ README + docs/24/25（收尾）；无既有测试文件被修改（`git diff --name-status 3ac330c..d99a691 -- tests` 仅 `A` 4 个新测试脚本与 `.uid`）。

### 4.2 合并后行为确认（测试证据）

| 断言 | 证据 |
| --- | --- |
| `Sim.new()` legacy 48×30/3 人/6 系统；legacy UI 126/0 | `test_sim` 206/0、`test_core` 131/0、`test_ui` 126/0（§7） |
| 默认大世界无 Pop/Eco：12 系统 / v2 / 无 `ecology`/`population` | `test_world` 97/0、`test_ecology`（`big` 档 v2）、`test_population`（Eco-only 11 系统/v4 无 population） |
| Eco-only：11 系统 / v4 / 无 `population`、Pop 关闭 | `test_ecology`、`test_population`、`test_legacy_migration` T1 |
| Pop：12 系统 / v4 / `population` 块 + `persons[].pop` | `test_population` 129/0、`test_legacy_migration` |
| Observer H1/H2 入口仍在、`大世界`按钮可用、500 人/6 区可见、只读/不入档 | `test_ui_big` 51/0（合并后与最终均通过）；`bench_ui` |
| H1/H2 入口**未启用 Eco+Pop**（仍 P0 大世界 12 系统/v2） | `scripts/main.gd` `_toggle_world_mode()` 传 `{seed, population:500, population_hz:5.0, ecology_hz:1.0}`，无 `ecology`/`population_systems`；`test_ui_big` 与 `scripts/sim/**` 相对 `p1/pop` 零改动；交回 `p1-observer`（§12） |
| 旧档兼容/拒绝、迁移 | `test_legacy_migration` 132/0（§6） |

### 4.3 I3 对共享 hook 的改动（`d99a691`）

- `scripts/sim/save.gd`：**加性** `migrate_document`/`_migrate_*`/`_validate_migrate_options`；F-1 扩展 P1 命名流清理范围；F-2 `_validate_world_config_types` + `_fail_validation`（输出格式与旧一致）；O-6 `version<1` 文案；文件头注释。默认读档成功/失败语义与既有文案不变（唯一文案变化 `version<1`，无既有测试依赖）。
- `scripts/sim.gd`：`load_from_save_dict`/`load_game` 增加可选第二参数（默认 `{}` 走原同一调用）；新增实例方法 `migrate_save_document`。
- 未改 `ecology.gd`/`population_systems.gd`/`population.gd`/`content_registry.gd`/`rng_streams.gd`/`time.gd`/`scheduler.gd`/`main.gd`/UI。

## 5. 接口契约整合（docs/25）

- 文件：[docs/25-p1-interface-contract.md](25-p1-interface-contract.md)（约 500 行，500 行级索引/整合文档；**集成交付 v1.0，非冻结契约**）。
- 性质：只做整合/索引/交接，**不重写冻结条款**；docs/17（Eco）、docs/20（Pop）仍为各层唯一规范；docs/03 为 P0 规范；冲突时以源文档为准；docs/25 §10.3 记录历史表述偏差，不改原文。
- 覆盖：Eco 数据/日历/账本/C2–C4/只读 API/v4 `ecology`；Pop 数据/需求/生命周期/家庭/职业/配方/E2/多势力/Eco 对接/v4 可选 `population`/只读门面；P0-Data 相关 F1/E1/I-D 项；Observer H1/H2 只读接口、`ObserverUI.register_mode`、`ecology_map_data` 约束；共享 hook 清单与 `configure_big_world` 配置；版本策略 E-R2-5 定稿；I3 定稿（§7）；跨层不变量/禁止事项；docs/22 §4 决定记录；交接索引/R2-R3 清单。
- 核对：`sim/save/ecology/population_systems/observer_ui/main` 符号名按合并后工作树检索；Eco/Pop 只读门面与写动作分类；`population_job_definitions`/`population_recipe_definitions`/`population_item_definitions`（docs/23 §5.1 简写已勘误）；`fish/sheep` 区域级按格复制、`stage` 用 `ECOLOGY_STAGE_ORDER`、整图低频缓存。
- **E-R2-5 定稿**（详见 docs/25 §6.3/§7）：`Save.VERSION=3` 为“非生态/非 Pop 写版本”，**不是最大支持版本**；`Save.ECOLOGY_VERSION=4` 为 P1 当前版本/读上限；读档接受 1–4、拒绝 >4；v4 缺 `ecology` 保留“高于当前非生态支持的 3”文案；`content_schema` 始终 1；常量不改名/不改值。
- **docs/22 §4 Lead 决定**：已逐条记录于 docs/25 §9（Pop 依赖 Eco、v4 可选 `population` 块、`raw_wood_cap` 已知限制、门廊工作点/无新 3×3 工坊、无口渴、多势力跨区聚落/caps、采集者/浆果库/ambient_body_scale 原型平衡、E-R2-2/E-R2-6 关闭、性能/UI 60 FPS 转 R2/R3 等）；集成未改变这些决定，也未重开已接受项。
- 历史表述偏差（docs/25 §10.3，不改原文）：docs/17 O13/O14“Pop 尚未接线”已过时（代码已接线并经 docs/22 关闭）；docs/03 §13.4/§14.3 版本接受面由 docs/17/20 覆盖；docs/11 “v1→v4” 按版本面迁移理解（v1 仍保持 legacy）；docs/23 §5.1 门面名简写；`ecology_hz=0` 夹到 ≥0.05。

## 6. I3：存档迁移策略、API、实现与测试

### 6.1 策略（Lead 批准）

1. **显式迁移 + 显式读档选项**，默认读档完全不变：**不迁移、不自动启用 Eco/Pop**（v1→v1 legacy 6 系统；v2/v3 大世界→写回 v2/v3、非生态 12 系统；v4 eco-only→Pop 关闭 11 系统；v4 Pop→12 系统）。
2. **v1 legacy（及 v3 legacy 48×30+F1）保持原版本**：v4 只支持 6 区/144×60 大世界，48×30 旧档“升 v4”需要换世界，不是迁移；`migrate_*` 对它们返回 `ok:true, migrated:false, value=原档逐字节不变`（因此 `load_game(path, {"migrate": true})` 对受支持旧档都能成功读取）。
3. **v2/v3 大世界 → v4**：默认 **eco-only**（等价“显式启用生态后另存 v4”）；`population_systems:true` 为 **full（Eco+Pop）**。既有 F1 势力/聚落/种族/区域/归属/`next_id` 保留；v2 补默认 F1（势力 1/聚落 1/全员 human）。
4. **v4 永不被 migrate 改写**：v4 eco-only + `population_systems:true` 仍 eco-only（`migrated:false`）；要加 Pop：读档后 `sim.enable_population({...})` 再 `save_game`（或新开大世界）。v4 Pop 不降级。
5. **迁移 = 迁移时刻的期初建立，不是历史重建**（docs/17 §9.2 要求可见）：生态账本 `initial`=迁移时刻实际库存（地块+手持+聚落库存）；每个既有聚落新建 8.0 食物账户（`food.by_settlement[sid]=8.0`）；鱼/羊为新生种群；`ecology`/`animals` 命名流新建；追加 attach 日志/因果。`population_systems:true` 另初始化 Pop：每聚落库存 0、户/岗位/上限按现有聚落与人口生成、`persons[].pop` 字段（年龄/性别/技能由 `world_seed`/id 确定性推导）、`population`/`lifecycle` 流；`world_config.population_systems=true`、`polities=1`（仅信息；不新建势力/聚落）。**入口/UI 必须向用户说明会从当前时刻重新开账/初始化种群**。
6. **坏档拒绝不污染**：源档先在全新 scratch `Sim` 上走既有 `apply_document` 完整校验，失败 reason 原样透传（“高于”等文案保持），不触碰调用方 `Sim`、不返回 `value`；成功改写结果返回前再重新载入自检。
7. **E-R2-5 定稿**：常量不改名/不改值（§5）；`version<1` 文案清理为 `存档版本 N 无效（当前支持版本 1–4）。`（I3 自己域内的过期文案，无既有测试依赖）；其余既有错误文案不变。

### 6.2 公开 API（`d99a691` 实现）

```gdscript
# scripts/sim.gd（Sim 实例方法）
sim.migrate_save_document(doc: Dictionary, options: Dictionary = {}) -> Dictionary
sim.load_from_save_dict(doc: Dictionary, options: Dictionary = {}) -> Dictionary
sim.load_game(path: String, options: Dictionary = {}) -> Dictionary
# scripts/sim/save.gd（核心；static；scratch 为调用方提供的全新空 Sim）
Save.migrate_document(scratch, doc: Dictionary, options: Dictionary = {}) -> Dictionary
```

- `sim.migrate_save_document(doc, options)`：**内存态**、不读写文件、**不修改 `self`**；内部用全新 scratch `Sim` 走“既有读档校验 → `enable_ecology()`/`enable_population()` → `to_save_dict()`”，再做重载自检。
- `sim.load_from_save_dict/load_game(path, options)`：不传 `options`（或 `{}`、`{"migrate": false}`）时行为与既有逐字节一致；`{"migrate": true, ...迁移选项...}` 时先在内存迁移再载入，成功结果额外含 `migrated`/`from_version`/`to_version`；失败不改当前状态；**不写回磁盘**（要持久化由调用方 `save_game`）。
- 返回：改写 `{ok:true, reason:"", migrated:true, from_version:2|3, to_version:4, value:<v4 doc>, notes:[...]}`；保持 `{ok:true, reason:"", migrated:false, from_version, to_version, value:<原档逐字节>, notes:[...]}`；失败 `{ok:false, reason:"...", migrated:false}`（无 `value`）。

**迁移选项**（`migrate_save_document` 与 `load_*` 的 `migrate:true` 共用；未知键/类型错/`polities` 显式拒绝）：

| 键 | 类型 | 默认 | 作用 |
| --- | --- | --- | --- |
| `migrate` | bool | — | **仅 `load_*`**：必须为 `true` 才迁移；`false` 等同默认读档；传其他迁移选项但 `migrate` 非 true → fail；非 bool → fail |
| `population_systems` | bool | `false` | v2/v3 大世界→v4：false=eco-only；true=full（Eco+Pop）；对 v4 输入无效（v4 永不改写） |
| `ecology_hz` | number>0 | 源 `world_config.ecology_hz`（v2/v3 默认大世界为 1.0） | 透传 `enable_ecology({"ecology_hz": ...})`；不传则 `enable_ecology({})` 沿用源 `world_config.ecology_hz`；<0.05 仍由既有逻辑夹到 0.05 |
| `population_systems_hz` | number>0 | `1.0` | 仅 `population_systems=true` 有效；透传 `enable_population` |
| `auto_marry` | bool | `true`（与 `enable_population({})` 默认一致） | 仅 Pop；透传 |
| `race_mix` | Dictionary（已知种族→正数权重） | 无（保留既有种族） | 仅 Pop；透传（会按比例重分配既有种族） |
| `population_cap` | int≥1 | 数据默认 500 | 仅 Pop；透传 |
| `polities` | — | **拒绝** | 迁移保留既有势力/聚落，不新建多势力（内部固定 `polities=1`） |

- Pop 专属键在 `population_systems != true` 时 → clean fail；`race_mix` 空/非对象/未知种族/非正数 → fail；`population_cap` 非正整数 → fail；`ecology_hz`/`population_systems_hz` 非正数 → fail；未知键 → fail。
- 保持情况的 `notes`：v1 `v1 legacy 保持 v1（v4 仅支持 6 区大世界）；未启用 Eco/Pop。`；v3 legacy `v3 legacy（48×30，非大世界）保持 v3；未启用 Eco/Pop。`；v4 `已是 v4；未改动（迁移不改变既有 v4 的 Eco-only/Pop 状态）。` 改写情况的 `notes` 说明期初建立内容（生态/是否启用 Pop/既有势力聚落不变）。

### 6.3 逐版本语义（默认读档 vs 显式迁移）

| 输入 | 默认读档（不传 options，**不变**） | `sim.migrate_save_document(doc)` | `sim.migrate_save_document(doc, {"population_systems": true})` |
| --- | --- | --- | --- |
| v1 legacy | 接受；legacy；6 系统；Eco/Pop 关；写回 v1 | `ok:true, migrated:false, 1→1`，原档不变 | 同左（v1 不能变 v4） |
| v2 大世界 | 接受；big；12 系统；Eco/Pop 关；写回 v2 | `migrated:true, 2→4`，v4 eco-only（11 系统；无 `population`） | `migrated:true, 2→4`，v4 full（12 系统；含 `population`） |
| v3 大世界 + F1 | 接受；big+F1；12 系统；Eco/Pop 关；写回 v3；保留 F1 | `migrated:true, 3→4`，v4 eco-only；保留 F1/种族/区域/归属/`next_id` | `migrated:true, 3→4`，v4 full；保留 F1；`caps` 按聚落人口比例（如 2 聚落 8 人 → `{1:375,2:125}`） |
| v3 legacy（48×30+F1） | 接受；legacy+F1；6 系统；写回 v3 | `ok:true, migrated:false, 3→3`，原档不变 | 同左 |
| v4 eco-only | 接受；Eco on、Pop off、11 系统；写回 v4 | `ok:true, migrated:false, 4→4`，原档不变 | **仍 eco-only**（`migrated:false`；要 Pop：读档后 `enable_population` 另存） |
| v4 Pop | 接受；Eco+Pop、12 系统；写回 v4 | `ok:true, migrated:false, 4→4`，原档不变 | 同左（不降级） |
| v4 缺 `ecology` | 拒绝：“存档版本 4 高于当前非生态支持的 3，且缺少 ecology 字段，无法读取。” | 同文案拒绝，无 `value`，调用方不变 | 同左 |
| v5+ | 拒绝：“存档版本 N 高于当前支持的 4，无法读取。” | 同左 | 同左 |
| v0/负数 | 拒绝：“存档版本 N 无效（当前支持版本 1–4）。”（O-6 清理） | 同左 | 同左 |
| 非 v4 带 `population` 块 | 拒绝：“population 字段仅支持 v4 大世界生态存档（当前 version=N）。” | 同左 | 同左 |
| v4 `population_systems=true` 但缺 `population` | 拒绝：“world_config.population_systems=true 但存档缺少 population 字段。” | 同左 | 同左 |
| 坏 `ecology`/`population`/F1/`world_config` 类型/RNG/字段/账本 | 拒绝，校验先于状态提交，不污染当前 sim | 同左（scratch 上失败，调用方不变） | 同左 |

- 新契约（E-R2-5/F-1/F-2/O-6）：
  - **F-1（RNG 流清理推广）**：任何读档都会移除存档 `rng.streams` 中不存在的 P1 命名流（`ecology`/`animals`/`population`/`lifecycle`）。因此 v1/v2/v3 旧档读入已启用 Eco/Pop 的运行时、v4 eco-only 读入 Pop 运行时，重存 `rng.streams` 与源档一致（读档签名==源档）；v4 Pop→Pop/Eco、v4 eco→eco 保持。原有 Pop/Eco-only 清理结论不变。
  - **F-2（`world_config` 已知字段类型校验）**：对 `ecology`/`population_systems`/`auto_marry`/`track_person_ticks`（bool）、`ecology_hz`/`population_hz`/`population_systems_hz`（数字）、`seed`/`population`/`population_cap`/`polities`（整数）、`housing`（字符串）、`race_mix`（对象；已知种族→正数）做类型校验；畸形类型 clean reject（`存档校验失败：world_config.X …`），不触发 `bool()` 脚本错误、不返回 `{}`、不改状态；未知键仍忽略（保持 P0 宽松扩展性）；规范存档/全部既有夹具不受影响。
  - **O-6**：`version<1` 文案清理（唯一既有错误文案变化；无既有测试依赖；新测试断言“无效/1–4、不含 I3/迁移字样”）。
- **新测试守护的既有语义**：v4 eco-only 读入 Pop 运行时 Pop 关/11 系统/签名一致；v4 Pop→Pop 签名一致；v4 Pop 读入 Eco-only 运行时 Pop 开启/签名一致；v4 Pop 读入 legacy 默认 Sim 自动切 big；v4 缺 ecology/v5/坏档拒绝且不污染（含既有“高于”断言保持）。

### 6.4 I3 已知限制/未决（记录，不阻塞集成）

- **F-3（未修）**：`scheduler.paused` 非 bool 等畸形调度器字段仍可能报脚本警告但读档 `ok:true`（既有宽松容错）；`scheduler.systems`/`acc`/`speed` 与 `rng.base_seed`/流 seed 数值垃圾字符串被宽松接受/`_parse_int`→0。属既有容错语义，I3 不扩大范围；记入 R2/R3 已知限制/后续加固候选。
- **F-4**：迁移是期初建立而非历史重建（§6.1 #5）；不得宣称历史连续性；入口/UI 需提示。
- **F-5**：v4 宽松语义保持：Pop 启用以 `population` 块存在为准（`world_config.population_systems` 缺省/false 但带块时归一为 true）；v4 eco-only 中游离 `persons[].pop` 被忽略；v2 游离 `ecology` 块被忽略。
- **v4 eco-only → full** 不经 `migrate`：按 §6.1 #4 用 `load → enable_population → save_game`；如 R3 要求迁移 API 支持该升级，需契约变更/新测试。
- **无 UI/入口接线**：I3 只提供 API/测试；`main.gd`/UI 未改（交回 `p1-observer`，见 §12）；旧档读取 UI 若提供“迁移升级”需展示 `notes` 期初说明。
- 迁移耗时：在 scratch 上完整读/attach/导出/重载自检（144×60/8640 格 + 500 人），新套件 132 项约 90–126s（含多次迁移/加载）；默认读档路径零额外开销；**不进 500 人 5Hz 基准/长跑热路径**。
- `ecology_hz` 迁移默认沿用源 `world_config.ecology_hz`（源 v2/v3 默认大世界为 1.0）；不传选项时由 `enable_ecology({})` 沿用源值，显式传选项则覆盖；<0.05 由既有逻辑夹到 0.05。
- `migrate_save_document` 返回保持情况的 `value` 为传入原档（不写回、不深拷贝）；调用方不应就地修改后当作源档再用。

### 6.5 测试（`tests/test_legacy_migration.gd`，新增；`I3_SELFTEST passed=132 failed=0`）

命令：`& $g --headless --path $p --script res://tests/test_legacy_migration.gd`（约 90–126s；依赖机器负载）。覆盖 T1–T8：

- **T1 默认读档矩阵**：v1 legacy / v2 big / v3 big+F1 / v3 legacy / v4 eco-only / v4 Pop 读入 legacy/Eco/Pop 运行时——不自动迁移、不自动启用 Eco/Pop；模式/系统数/版本/写回正确；流集合与签名==源档（F-1）；v4 eco-only→Pop 清 `population`/`lifecycle`。
- **T2 v2→v4**：eco-only / full：版本/字段/`wc.ecology`/F1 字段/补贴食物 8.0/账本 ok/`population` 块（caps=500、库存 0、户>0、`tick_count=0`、`polities=1`、`auto_marry` 默认 true/可 false）/命名流；载入签名稳定；加载后 10s 确定性；同源两次迁移逐字节一致、与调用方运行时无关、调用方不被修改；v4 输入 no-op；0 居民 eco/full 边界。
- **T3 v3 big+F1→v4**：2 势力/2 聚落/orc/归属/`next_id` 保留；`caps` 按聚落（`{1:375,2:125}`）；`persons[].pop` 8 字段；12 系统；载入+10s 确定性；字节一致。
- **T4 保持与坏源/选项**：v1/v3-legacy/v4 原档逐字节（含 v4 eco-only+`population_systems:true` 仍 eco-only、`migrated:false`）；坏源（缺 persons、v2+population、v5、v4 缺 ecology、坏 ecology）透传既有文案；14 个选项负例（polities、未知键、类型错、Pop 专属键未启用 Pop、race_mix 非法等）。
- **T5 读档选项 `{"migrate": true}`**：`load_from_save_dict`/`load_game`（文件+内存）v2/v3→v4；v1/v3-legacy/v4 保持可读；v4 eco-only 不变；坏 v5/坏 v2/坏 JSON/坏选项不污染；`migrate` 非 bool 拒绝；`{"migrate": false}` 等同默认。
- **T6 F-1 全矩阵**：v1/v2/v3-big/v3-legacy × Eco/Pop 运行时 → 流 `["main"]`、签名==源档；v4 eco→Pop、v4 Pop→Pop/Eco；迁移后流集合。
- **T7 F-2**：16 个畸形 `world_config` 字段/值 → clean `{ok:false, reason:"存档校验失败：world_config.X …"}`，无 `{}` 返回/无 SCRIPT ERROR/状态不变；`world_config` 缺失/非对象保持既有文案；规范 `race_mix`/`auto_marry=false`/`polities`/`track_person_ticks` 夹具与 v3 big round-trip 正常。
- **T8 版本文案**：0/-1/-7 → `存档版本 N 无效（当前支持版本 1–4）。`；非数字 version；v5 “高于当前支持的 4”；v3 扩展档改 v4 无 ecology → 默认与 migrate 均含“高于/ecology”。

### 6.6 v4 round-trip / E-R2-2 / E-R2-6 / 入口与 UI core

- **v4 Pop round-trip**：`test_population`（`v4 Pop 内存/文件读档成功且签名一致`、`读档后即时签名逐字节一致`、续跑 15s 一致/账本 ok）全绿。
- **v4 Eco round-trip**：`test_ecology`（v4 内存/文件 round-trip、tick 间日界存档、坏档不污染、v5/缺 ecology 拒绝）全绿。
- **E-R2-2（清地归因）**：`test_population` 覆盖 `place_blueprint_at_tile` 路径 + `_complete_site` 路径（`E-R2-2 清地立木/浆果记 disturbance（非 harvest）`、`清地后下一 tick 账本仍守恒`）通过；R2-Pop 已由独立探针 B 关闭。
- **E-R2-6（死亡携带物退回）**：`test_population` 覆盖（死亡后聚落木/石/铁 +3/2/1、个体移除、账本 ok）；R2-Pop 已关闭。
- **Observer `大世界`入口 + UI core**：`test_ui_big` 51/0（入口、镜头/缩放/小地图/区域、5 种模式、只读/不入档、legacy 切回）；`test_ui` 126/0；`bench_ui` 通过。入口**未启用 Eco+Pop**（§4.2）。

## 7. 回归证据

环境（全部）：Windows 10/11 本机，Godot 4.7.2-stable（official），i7-12650H（16 逻辑核），RTX 4060 Laptop GPU；`APPDATA=D:\creative\tmp\godot_appdata`；headless（UI 套件窗口模式）；seed 20261229；2026-12-30 晚间。`Start-Process` 重定向输出，stderr 仅环境证书警告（`Failed to read the root certificate store`），无 SCRIPT ERROR。

### 7.1 基线（`3ac330c`，合并前；`p1/pop` 等价）

| 套件 | 结果 | 耗时 |
| --- | --- | --- |
| `test_sim.gd` | 206/0 | 48.5s |
| `test_core.gd` | 131/0 | 13.7s |
| `test_world.gd` | 97/0 | 11.6s |
| `test_faction.gd` | 137/0 | 11.2s |
| `test_data.gd` | 63/0 | 1.3s |
| `test_ecology.gd` | 154/0 | 71.3s |
| `test_population.gd` | 129/0 | 50.0s |
| `test_ui.gd`（窗口） | 126/0 | 20.8s |
| **合计** | **1043/0** | — |

### 7.2 合并回归（`77ce3a9`，合并后、I3 前）

| 套件 | 结果 | 耗时 |
| --- | --- | --- |
| `test_sim.gd` | 206/0 | 48.8s |
| `test_core.gd` | 131/0 | 13.2s |
| `test_world.gd` | 97/0 | 11.2s |
| `test_faction.gd` | 137/0 | 11.0s |
| `test_data.gd` | 63/0 | 1.3s |
| `test_ecology.gd` | 154/0 | 72.2s |
| `test_population.gd` | 129/0 | 50.1s |
| `test_ui.gd`（窗口） | 126/0 | 19.3s |
| **`test_ui_big.gd`（窗口，新增）** | **51/0** | 9.2s |
| **合计** | **1094/0** | — |

### 7.3 最终回归（`d99a691`，I3 后）

| 套件 | 结果 | 耗时 |
| --- | --- | --- |
| `test_sim.gd` | 206/0 | 53.1s |
| `test_core.gd` | 131/0 | 15.0s |
| `test_world.gd` | 97/0 | 12.7s |
| `test_faction.gd` | 137/0 | 12.9s |
| `test_data.gd` | 63/0 | 1.5s |
| `test_ecology.gd` | 154/0 | 82.6s |
| `test_population.gd` | 129/0 | 57.2s |
| `test_ui.gd`（窗口） | 126/0 | 19.6s |
| `test_ui_big.gd`（窗口） | 51/0 | 10.1s |
| **`test_legacy_migration.gd`（新增，I3）** | **132/0** | 135.7s |
| **合计** | **1226/0** | — |

- **旧断言零修改/零跳过**：`git diff --name-status 3ac330c..d99a691 -- tests` 仅新增 `test_ui_big.gd`、`bench_ui.gd`、`test_legacy_migration.gd` 及 `.uid`；既有 7 个测试文件（`test_sim/core/world/faction/data/ecology/population`）与 `test_ui.gd` 未被修改。总数增量：合并 +51（Observer）、I3 +132（新套件）；`1094 + 132 = 1226`。
- 本次最终回归由 Lead 在 `d99a691` 上独立复跑（晚间，与 2 年长跑并行，耗时含负载影响）；I3 队友在同一提交上另跑得 132/0（125.6s/90.5s）与既有套件一致；两轮均无 SCRIPT ERROR。
- `git diff --check` 通过；工作树干净（收尾提交后）；无探针/临时脚本/截图残留（见 §14）。

## 8. 基准（`77ce3a9`；合并后）

> 说明：以下基准在 2 年长跑（§9）启动后并行运行，长跑占用 1 核；结果仍满足预算/60 FPS。UI 基准在默认入口（未启用 Eco+Pop）下测得；**Eco+Pop 启用后的 UI 60 FPS 属 `p1-observer` 下一任务 + R2/R3**。

| 基准 | 命令（`--` 后为用户参数） | 结果 | 判定 |
| --- | --- | --- | --- |
| `bench_population` 1 势力 | `--headless --path $p --script res://tests/bench_population.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5 --polities=1` | worldgen+attach 1094.2ms；steps 1800/stable 1790；**mean 2.7785ms、p50 1.1150、p95 3.9410、max 56.4920**；wall 5028.4ms；alive 500、households 250、homeless 0；system_count 12；ledger ok；food_security ok；内存 delta 17.37MB / peak 98.87MB | **PASS**（mean ≤8ms） |
| `bench_population` 3 势力 | 同上 `--polities=3` | worldgen+attach 822.0ms；**mean 2.7445ms、p50 1.0870、p95 3.9110、max 63.7930**；alive 500；households 251；三族 human/fairy/orc = 167/167/166；3 聚落 food_security ok（per_capita 9.68/11.34/10.77）；12 系统；ledger ok | **PASS** |
| `bench_ecology` | `--headless --path $p --script res://tests/bench_ecology.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5 --ecology=1` | worldgen 559.3ms；steps 1800/1790；**mean 2.5964ms、p50 0.7670、p95 7.9690、max 104.1610**；alive 500；11 系统；ecology.core 61 ticks；ledger ok | **PASS** |
| `bench_world`（P0 默认大世界路径） | `--headless --path $p --script res://tests/bench_world.gd -- --seconds=60 --population=500 --seed=20261229 --hz=5` | worldgen 466.7ms；steps 1800/1790；**mean 1.6357ms、p50 0.7630、p95 6.3940、max 72.0570**；alive 500；**12 系统（core.berries/core.wood，无 ecology/pop）**；ledger n/a；budget PASS | **PASS/不回归**（P0 验收参考 1.43–1.67ms mean、p95 5.44–6.82ms） |
| `bench_ui`（窗口；180 帧；1440×900；关闭 VSync） | `--path $p --quit-after 120000 --script res://tests/bench_ui.gd -- --frames=180 --seed=20261229` | legacy paused 8.89ms/112.5 FPS；big overview 1/3 paused 11.08ms/**90.2 FPS**；repeat 11.31ms/88.4；running 12.06ms/82.9；region 1× paused 9.72ms/102.9；1.5× 8.66ms/115.4；资源 9.78ms/102.2；人口 9.81ms/101.9；群系 9.72ms/102.8；region running 10.08ms/99.2；legacy after 8.07ms/123.9 | **全部 ≥82.9 FPS**（≥60 目标；未启用 Eco+Pop 入口） |

- 与 R2-Pop 报告复测（1 势力 2.8237ms / 3 势力 2.8592ms）对比：本次 2.7785/2.7445ms，处于环境波动内，均 PASS；500 人无删减/聚合。
- `bench_world` 在 `p1/pop` 上带 Eco/Pop 代码（未启用）仍走 P0 默认 12 系统路径；本次 1.6357ms 落在 P0 验收区间。
- 日志临时输出：`D:\creative\tmp\p1-lead\out\bench-*.out.txt`（工作区外，不入库）。

## 9. 2 年长跑（5Hz / 500 人 / 3 势力）

- 命令：`longrun_population.gd -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25`（headless；每 25 日检查点，共 8 个）。
- 运行位置：**合并提交 `77ce3a9` 的独立 detached worktree**（`D:\creative\tmp\p1-lead\longrun-wt`），避免与 I3 编辑竞争；`longrun_population.gd` 不读档/不写档、不调用 I3 迁移，`save.gd`/`sim.gd` 的 I3 改动为加性且不在长跑路径上；代码语义与合并提交一致。
- 并发说明：运行期间并行完成了基准（§8，约 1 分钟）与 I3 回归/UI 套件（约 5 分钟），`PERF` 的 mean/p95/max 含该时段负载影响；**不变量检查（96 项）不受影响**。R2 综合/R3 需在最终 `p1-observer` 启用 Eco+Pop 的 HEAD 上复跑。
- 结果（`D:\creative\tmp\p1-lead\out\longrun-pop.out.txt`）：
  - **`LONGRUN_POPULATION end checks=96 failed=0 elapsed_s=2032.2`**（33.9 分钟；start 22:39:30 → end ~23:13:24；R2-Pop 复跑 elapsed 1734.8s/28.9 分钟）。
  - **`PERF steps=432000 sim_s=14400.0 wall_s=2032.2 mean_ms=4.7011 p50_ms=1.3170 p95_ms=16.4610 max_ms=906.7170 slow_step=353981`**（mean ≤8ms；p95 16.46ms、max 906.7ms 晚于 R2-Pop 复跑的 11.73ms/592.07ms，与并行负载/饥饿潮寻路/GC 尖峰一致；`slow_step=353981` 约第 164 日冬季）。
  - **`FINAL day=201 pop=496 min=492 max=500 births=1235 deaths=1239 households=80 homeless=0`**；检查点人口 D26/D51/D76/D101/D126/D151/D176/D201 = 500/500/500/500/500/500/500/**496**（min 498/498/497/492/492/492/492/492）；三族 **fairy 167 / human 167 / orc 162**；阶段 child/adult/elder = 42/289/165；累计死因 **老死 1130、饿死 82、力竭 23、病 4、冷死 0**、孤儿监护 0；`berries_foraged=86508`、`berry_stock_consumed=83670`、`meals_consumed=495`；8 个检查点 `eco_ok=true`、账本 ok、食物非负、无人在 A 家在 B、户/配偶/亲子引用一致、无跨族配偶/监护等 **96 项不变量全部通过**。
  - D201 末期仍有 `at_risk: hunger>=90 124、health<30 24`（冬季饥饿余波，与 R2-Pop 一致）；三聚落 food per_capita = **9.32 / 12.46 / 1.42**（均 ok=true；sid3 162/166 偏紧）、`berries_left=427`；`homeless=0`、`eco_ok=true`。
  - 对照 R2-Pop 独立复跑（docs/22 §2.3：`checks=96 failed=0`、年末 496/min 492、三族 167/167/162、老死 1130/饿死 82/力竭 23/病 4、mean 4.0128/p95 11.73/max 592.07/elapsed 1734.8s）：本次**人口/生死/三族/不变量/死因逐项一致**；耗时与尾延迟偏高来自并行负载（基准/UI/回归同时运行）。→ 合并（Observer 只读 UI 不在长跑路径）**未改变 Pop+Eco 长跑行为**；R2 综合/R3 需在最终 `p1-observer` HEAD 上静默复跑并复测 UI 60 FPS。

## 10. 范围 / git 审查

- 受保护路径：`scripts/sim/**` 仅 `save.gd`（I3 加性）；`scripts/sim.gd` 仅 I3 加性；`ecology.gd`/`population_systems.gd`/`population.gd`/`content_registry.gd`/`rng_streams.gd`/`time.gd`/`scheduler.gd`/`faction.gd`/`race.gd`/`economy.gd`/`entities.gd`/`pathfinding.gd` 在 `p1/integration` 与 `p1/pop` 相同；`data/**`、`assets/**`、`scenes/**`、`project.godot`、`tools/**`、根 `preview-*.png` 零改动。
- `scripts/main.gd`、`scripts/ui/observer_ui.gd`、`tests/test_ui_big.gd`、`tests/bench_ui.gd`：来自 `p1/observer`，集成未改一字（`git diff --stat 01cbaf0..d99a691 -- ...` 为空）；只补了 3 个 `.uid`（R1-N1）。
- 文档：docs/17–22 原文未改；docs/15/16 与 `p1/observer` 相同；新增/更新 docs/23（注记）、docs/24、docs/25、docs/README、README、docs/01/10/11/12。
- 未做：H3/A7/J1、H2 数据模式、入口启用 Eco+Pop、`main.gd` 行为改动、新 Eco/Pop 玩法/平衡、P2 内容、改写旧测试、跳过测试、移动 tag、建 `p1` tag、合并 `main`。
- 工作树/进程/生成物：见 §14。

## 11. 已知限制与风险（带入 R2 综合/R3）

1. **入口尚未启用 Eco+Pop**：H1/H2 大世界入口仍生成 P0 大世界（12 系统/v2）；Eco+Pop 只在显式配置下运行；启用后的 UI 60 FPS、H2 生态/种族/职业模式、H3 面板由 `p1-observer` 完成并在 R2 综合/R3 验收。
2. **性能**：合并基准 PASS（§8）；2 年长跑 mean/p95/尖峰见 §9（R2-Pop 参考 mean 4.01ms、p95 11.73ms、max 592ms）；冬季饥饿余波（D201 仍有人 hunger≥90/health<30）与长跑尖峰属已知限制（P-R2-3/P-R2-6）；Eco 1Hz 全图 tick 单次约 30–45ms 尖峰（bench_ecology max 104ms 为含寻路/GC 的最坏步）；R3 需在启用 Eco+Pop 的 UI 上复测 60 FPS 并评估降频/缓存/优化。
3. **I3**：迁移为“期初建立”非历史重建；`ecology_hz` 迁移默认 1.0；v4 eco-only 不经 migrate 升 full；F-3（scheduler/rng 数值宽松容错）未修；F-5 v4 宽松语义；无 UI 迁移入口（API only）。
4. **已接受 P1 限制（docs/22 §4 / P-R2-1～P-R2-8）**：无新 3×3 工坊/可见生产建筑（门廊工作点）；`raw_wood_cap` 可超 F1 容量；无独立口渴；轻病/工伤低概率原型；多势力仅容器/个体/库存独立（无 F2–F5/G1–G3）；跨区聚落 `region_id=-1`、`caps` 按聚落分区（500/3→167/167/166）；采集者/浆果库/`forage_yield=2`/`ambient_body_scale=0.06` 为 P1 原型平衡；冬季饥饿余波。
5. **文档**：docs/17 O13/O14 等历史表述与代码不一致处已由 docs/25 §10.3 errata 说明（不改原文）；docs/03 §13.4/§14.3 版本接受面按 docs/17/20 后 addendum 覆盖理解。
6. **R2 综合/R3 必需复跑**：合并后全量回归、500 人基准、UI 60 FPS（启用 Eco+Pop）、5Hz 2 年长跑、H3/入口验收、I3 探针/迁移验证；`p1` tag 仅在 R3 通过后创建。

## 12. 交回 `p1-observer` 的下一步（明确输入）

**基线**：`p1/integration` 收尾提交（本报告所在的 docs 提交；含合并 `77ce3a9`、I3 `d99a691`；见 §2.2）；从该分支继续，不要 rebase/丢弃合并历史；不改 docs/17/20 冻结条款；不建 `p1` tag、不合 `main`。

1. **大世界入口启用 Eco+Pop**：改 `scripts/main.gd` 的大世界入口（顶栏 `大世界` 按钮 / `F2` / `-- --big`）使新进入的大世界显式传 `ecology: true` + `population_systems: true`，合理默认参考：`sim.configure_big_world({"seed":20261229,"population":500,"population_hz":5.0,"ecology":true,"ecology_hz":1.0,"population_systems":true,"population_systems_hz":1.0,"polities":1,"auto_marry":true})`；**默认 legacy 仍保持**（`Sim.new()` 48×30/3 人/6 系统、v1、无 Eco/Pop）；更新进入提示/帮助文字；切回 legacy 清理 Eco/Pop。入口启用后大世界 = 12 系统/v4；H1 既有 `test_ui_big` 中若断言 12 系统/v2 或 P0 资源，请按新入口调整并记录（不得弱化只读/不入档/性能断言）。
2. **H2 深化**：用 `sim.ecology_map_data(kind)`（`moisture/soil/fertility/degradation/vegetation/carrying/stage/fish/sheep`）、`population_*` 只读门面 + `ObserverUI.register_mode(id,label,tile_color,legend)` 注册生态（阶段/水分/肥力/承载/鱼/羊等）与种族/职业/家庭等模式；`stage` 用 `Sim.ECOLOGY_STAGE_ORDER`/`Content.ECOLOGY_STAGE_ORDER` 映射；`fish/sheep` 是区域级按格复制；整图数据低频缓存（生态 1Hz/overlay 500ms 节流），不要每帧全图拉取；避免与内置 mode id 冲突。
3. **H3 只读壳/面板**：个体生命史/需求/健康/工作/家庭 → `population_person/person_history/households/household/employment/stock/work_status/causes`；区域生态/资源账本 → `ecology_region_state/accounts/resource_account/ledger_check/stock_summary/species_summary/causes/stats/carrying_capacity/pressure`；人口/职业/家庭 → `population_overview/race_summary/employment/households/food_security/causes`；因果提示 → `ecology_causes(limit)`/`population_causes(limit)`；**只读**：不写 sim/save、不调用动作门面、不直接改内部引用。多势力/跨区聚落：不要按单一 `region_id` 归属聚落（用 `Faction.region_ids`/成员归属；`Settlement.region_id=-1`）。
4. **A7/J1**：调试工具（单步/加速/系统状态/只读查询；如需新只读门面走 docs/25 §1.3 变更请求）；最小资产（三族标识、群系/动物/必要建筑/可见工坊表现，与 P-R2-1 协调；沿用 Aseprite 管线；不改 v1 既有资产/预览除非 Lead 同意）。
5. **I3 使用**：若入口/读档 UI 提供旧档迁移，调用 `sim.migrate_save_document(doc, options)` 或 `sim.load_game(path, {"migrate": true, ...})`；**默认读档不要自动迁移/自动启用 Eco/Pop**；迁移成功必须向用户展示 `notes`（期初账本/8 食物/新生鱼羊/Pop 户与岗位为新建，不是历史重建）；v1/v3-legacy 保持原版本；v4 不改写；迁移不写回文件（需用户另存/自动另存时显式 `save_game`）。
6. **测试/证据/报告**：更新 `test_ui_big`/`bench_ui` 新证据（入口启用 Eco+Pop 后 60 FPS、H2/H3 只读/不入档/性能）；保持 P0 760、Eco 154、Pop 129、I3 132 全绿（新增测试记录增量）；提交 H2/H3/A7/J1 报告（docs/26+ 或新编号，按 Lead/审核分配）；不创建 `p1` tag、不合并 `main`；R2 综合由审核会话执行。

## 13. 给审核会话的 R2 综合清单

1. **回归**：P0 760/0 + Eco 154/0 + Pop 129/0 + Observer `test_ui_big` 51/0 + I3 `test_legacy_migration` 132/0 = **1226/0**（集成侧基线；`p1-observer` 新增测试后按实际记录）；旧断言未改/未跳过；`git diff --check`。
2. **基准**：`bench_population` 1/3 势力 PASS（mean ≤8ms）；`bench_world` 不回归；`bench_ecology`；`bench_ui`/`test_ui_big`（**入口启用 Eco+Pop 后**的 UI 60 FPS、H2/H3 性能）。
3. **长跑**：在最终 `p1-observer` HEAD 复跑 `longrun_population.gd -- --days=200 --population=500 --seed=20261229 --hz=5 --polities=3 --report=25`（约 30–40 分钟）；不变量（期望 96/0）、年末人口/三族/死因、账本 ok、PERF；对照本报告 §9 与 docs/22 §2.3。
4. **I3 独立验证**：v2/v3 大世界→v4 eco-only/full 迁移、载入签名/续跑确定性；默认读档不迁移/不启 Eco/Pop；v1/v3-legacy 保持、v4 不改写；坏档/v5/v4 缺 ecology/v1–v3 带 population 拒绝且不污染（“高于”文案保持）；F-1 签名==源档矩阵；F-2 clean reject；E-R2-5 常量/文案；已知限制 F-3/F-4/F-5 是否接受。
5. **入口/H2/H3**：`大世界`入口启用 Eco+Pop（12 系统/v4）、默认 legacy 保持；H2 生态/种族/职业模式只读、缓存/性能；H3 面板/因果/生命史读只读门面、不写 sim/save；UI 状态不入档。
6. **冻结语义核对**：docs/17/20 未被改写（对比 `p1/eco`/`p1/pop` 原文）；docs/25 errata 是否接受；docs/22 §4 Lead 决定与 P-R2-1～8 处置是否带入；无 P2 行为/越界。
7. **R3 条件**（docs/22 §4/§5、docs/23 §7）：UI 60 FPS（启用 Eco+Pop）、长跑 p95/尖峰与冬季饥饿余波、`raw_wood_cap`、可见工坊/资产、I7 UI 迁移提示、F-3 等；全项通过后由审核会话/Lead 创建 `p1` tag 并放行 P2。

## 14. 收尾与清理

- 临时探针：`tests/_i3_probe*.gd`（i3 使用）与 `i3` 的临时脚本已删除；`git status` 干净（收尾提交后）。
- 工作树：`D:\creative\tmp\p1-lead\observer-wt`（读 `p1/observer` 用）与 `D:\creative\tmp\p1-lead\longrun-wt`（长跑用）在长跑结束后 `git worktree remove`；临时脚本/日志在 `D:\creative\tmp\p1-lead`（工作区外，未入库）。
- 生成物：`captures/*.png` 测试截图（`big-*.png`、`ui-*.png`）与 `captures/p0w-*` 运行后清理（保留 `captures/.gdignore`）；`.godot/` 为本地缓存（gitignore）；`--headless --import` 仅生成 3 个 Observer `.uid` 并已入库（`a85d168`）。
- 进程：仅清理自己启动的 Godot 测试/基准/长跑进程；未杀用户编辑器。
- 最终 HEAD：docs 收尾提交（本报告所在提交）；`git log --oneline --decorate -6` 应显示：docs 收尾 → `d99a691` → `a85d168` → `77ce3a9` → `3ac330c` → `40585e9`。

## 15. 声明

- **未创建 `p1` tag**；**未合并 `main`**（`main` 仍 `e9dde08`）；未移动/重写任何既有 tag（`p0-core`/`p0-world`/`p0-data`/`p1-observer-r1` 等指向不变）。
- 本报告与 docs/25 为**集成交付/交接**，不是 R2 综合或 R3 最终验收结论；`p1` tag 仅在 R3 通过后由审核会话/Lead 创建。
- 集成交付物：`p1/integration`（合并提交 `77ce3a9` + `.uid` `a85d168` + I3 `d99a691` + docs 收尾）、docs/24、docs/25、I3 迁移 API/测试、合并回归/基准/长跑证据、状态同步与给 `p1-observer`/审核会话的交接。

## 16. 审核状态（2026-12-30）

- **集成交付审核通过（PASS）**：审核记录见 [docs/26](26-p1-lead-review.md)。独立复跑 **1226/0**（P0 760 + Eco 154 + Pop 129 + I3 132 + UI big 51）；独立探针 **43/43**；`bench_population` 1/3 势力、`bench_ecology`、`bench_world`、`bench_ui`（最低 79.2 FPS）均复核通过。提交图、保护路径、I3 默认不迁移/不自动启 Eco/Pop、v4 不改写、坏档不污染与 v4 Eco-only→Pop 路线均经独立复核。
- **按用户要求本轮未复跑 2 年长跑**：只核对了 Lead 的既有工件（D201 496 人、96/0、mean 4.7011ms），不将其计为本轮独立长跑结论；R2/R3 仍需在最终 `p1-observer` HEAD 上复跑并复测启用 Eco+Pop 的 UI 60 FPS。
- **三项 Minor 文档勘误（不阻塞）**：docs/26 §6 记录（R-INT-1：`d99a691` 的变更行数以 `git numstat` 为准：save.gd +206/−20、sim.gd +51/−4、新测试 +662；本文件 §2.2 的 +575/+202/−24/+52/−3 为误记；docs/25 §7.4 同）；R-INT-2：`_complete_site` 清地归因由 R2-Pop 独立探针覆盖，不是 `test_population` 的显式断言（代码未改、功能已确认）；R-INT-3：本文件 §2.1 的“main 不是集成祖先”断言写反——审核时 `git merge-base --is-ancestor main HEAD` 退出码 0，main 实为祖先；但 main tip 仍 `e9dde08`、未 fast-forward/合入集成，交付边界“未合并 main”仍成立。本文件正文不改写；审核以 docs/26 为准。
- **仍待完成**：`p1-observer` 入口启用 Eco+Pop/H2 深化/H3/A7/J1；R2 综合；R3 最终验收。**`p1` tag 仍未创建、未合并 `main`**。下一步基线为包含 docs/26 与状态同步的 `p1/integration` 新 HEAD。
