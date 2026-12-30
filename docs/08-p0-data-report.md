# P0-Data 交接报告与接口补充 v1.2

> 日期：2026-12-30 ｜ 状态：**已通过审核会话 R0 复审与最终验收（2026-12-30）；`p0-data` tag 已创建（指向最终验收提交）；I-D01～I-D07 已并入 `docs/03` §14**；审核记录见 [docs/09 §9](09-p0-data-review.md)
> 依据：[P0-Data 任务文档](07-p0-data-brief.md) ｜ [接口契约 v0.2+§13](03-p0-core-interface-contract.md) ｜ [P0-Core 报告](04-p0-core-report.md) ｜ [P0-World 报告](06-p0-world-report.md)

> 数字/命令/种子/硬件均可复现；接口变更先写 §9，经 Lead 批准后并入 `docs/03`。
> 未静默修改 P0-Core/P0-World 承诺；未写 P1/P2 行为。

## 1. 概要

- 分支/提交范围：`p0/data`，起始 `p0/world` commit `2f75de2`（含 07/08 文档）；实现提交 `2c68a7b`（`[F1][E1] add faction/settlement state model, races data, global compat and save v3`）+ 归属一致性加固 `c59146d`（`[F1] reject cross-faction capital/region ownership on create/claim`）+ **F1-R1 修复 `69cb1d0`**（`[F1] F1-R1 enforce region-ownership invariants and v3 load cross-checks`）+ **F1-R2 修复 `7bffd06`**（`[F1] F1-R2 validate create_settlement inputs before region claim`），本报告与索引更新随后提交。
- 检查点 tag：`p0d-m1-model`、`p0d-m2-factions`、`p0d-m3-races`、`p0d-m4-integration` 指向 `c59146d`；`p0d-m5-handoff` 指向 v1.0 报告提交 `6be8c39`；F1-R1 修复提交 `69cb1d0`（tag `p0d-f1r1-fix`）；F1-R2 修复提交 `7bffd06`（tag `p0d-f1r2-fix`）。最终 `p0-data` tag 已于 2026-12-30 R0 通过后创建。
- 完成日期/状态：2026-12-29 实现与测试完成；2026-12-29 Lead 初审**暂缓验收**（F1-R1）；2026-12-30 Lead 复审 **F1-R1 通过、F1-R2 待修**；2026-12-30 完成 F1-R2 修复并补测；**2026-12-30 审核会话 R0 复审/最终验收通过**（760/0、独立探针、基准 PASS；见 [docs/09 §9](09-p0-data-review.md)）。
- 一句话结果：在 legacy v1 行为不变的前提下，新增 Faction/Settlement/Territory 数据模型、全局字段到默认聚落/势力的属性转发、三种族 `data/races.json` 与 `Person.race_id`、存档 v3（兼容 v1/v2），560 项旧回归全部保持，新增测试 137+63=200 项全绿（合计 **760/0**），500 人基准无显著恶化；F1-R1 补齐区域归属不变量（创建/放弃/迁移/读档），F1-R2 补齐 `create_settlement` 失败原子性（所有校验先于区域归属/写入）。
- 与契约/P0-World 边界的符合度、缺口：满足 F1/E1 边界；**多势力/多聚落的运行时 AI/科技 tick 行为按任务书未实现**（只做数据/状态/API）；R0 验收：I-D01～I-D07 **全部通过**并已并入 `docs/03` §14。

## 2. 启动检查与前置核对

- `p0-core`/`p0-world` tag、工作树、起始 commit：
  - `p0-core` → `bee3c52`，`p0-world` → `8867bdb`；`p0/world` HEAD `2f75de2` 含 07/08 文档；工作树干净；从 `2f75de2` 新建分支 `p0/data`。
- 基线测试（**206 模拟 + 131 Core + 126 UI + 97 World**）结果/日期/环境：
  - 2026-12-29，`APPDATA=D:\creative\tmp\godot_appdata`，Godot 4.7.2-stable，Windows 12th Gen Intel Core i7-12650H：
    - `test_sim.gd` headless：206/0。
    - `test_core.gd` headless：131/0。
    - `test_world.gd` headless：97/0。
    - `test_ui.gd` 窗口：126/0（本环境 `--quit-after 6000` 会提前退出，需 `--quit-after 12000`；断言不受影响）。
  - 合计 560/0 通过（实现后回归同样 560/0 通过，见 §7）。
- F1/E1 设计决策：
  - F1：`scripts/sim/faction.gd` 提供 `Faction`（身份/首都/领土区域/科技/研究/时代/知识/文化/种族构成/关系预留）与 `Settlement`（所属势力/区域/木石铁库存）；建筑/住房/工地/人口经实体 `settlement_id` 派生；默认势力 id=1 / 默认聚落 id=1 承载 legacy 全局字段；全局字段改为属性转发（`sim.wood/stone/iron` → 默认聚落；`sim.knowledge/era/researched_techs/current_research/research_progress` → 默认势力）。
  - 存档：默认单势力+全员人类继续写 v1（legacy）/v2（big），保持 `test_core`/`test_world` 版本断言；存在扩展状态才写 **v3**；读档接受 1/2/3；I3 迁移不做。
  - E1：`data/races.json`（human/fairy/orc），`Person.race_id` 默认 `human`；只做数据/成员/校验，不实现行为。
- 写入范围：本会话新增 `scripts/sim/faction.gd`、`scripts/sim/race.gd`、`data/races.json`、`tests/test_faction.gd`、`tests/test_data.gd`；最小必要修改 `scripts/sim.gd`、`entities.gd`、`save.gd`、`content_registry.gd`、`economy.gd`、`technology.gd`、`population.gd`、`world.gd`、`docs/08`、`docs/README.md`、根 `README.md`（状态小改）。未触碰 P1/P2 模块、UI、资产、场景、工具、预览图、`project.godot` 与 `docs/00`–`docs/06`。

## 3. F1 势力/聚落状态模型

- **模块/文件/类**：`scripts/sim/faction.gd`（纯数据/状态/查询，无行为）。
  - `Faction`：`id`、`name`、`capital_id`、`culture`、`settlement_ids: Array[int]`、`region_ids: Array[int]`（领土区域索引）、`knowledge`、`era`、`researched_techs: Array[String]`、`current_research`、`research_progress`、`race_counts: Dictionary`（派生维护）、`relations: Dictionary`（P2 外交预留）、`tags: Dictionary`。
  - `Settlement`：`id`、`name`、`faction_id`、`region_id`（-1 = legacy/跨区）、`wood`、`stone`、`iron`、`tags`。
  - 实体归属字段（`scripts/sim/entities.gd`）：`Person.race_id/settlement_id/faction_id`；`House`/`Structure`/`Site` 新增 `settlement_id/faction_id`；默认 `human`/`1`/`1`（单测里 `Sim.Person.new()` 保持旧默认值）。
  - 默认常量：`DEFAULT_FACTION_ID=1`、`DEFAULT_SETTLEMENT_ID=1`、`DEFAULT_FACTION_NAME="初始势力"`、`DEFAULT_SETTLEMENT_NAME="初始聚落"`、`DEFAULT_RACE_ID="human"`。
- **默认映射与全局兼容**：
  - `sim.wood/stone/iron` 是属性：读/写转默认聚落 `wood/stone/iron`；`sim.knowledge/era/researched_techs/current_research/research_progress` 是属性：转默认势力同名字段。Godot 4.7.2 实测类内、类外读写都会触发 getter/setter（见 §10），`main.gd` 与旧测试的写法不变。
  - legacy 生成/迁入/造人/蓝图/建成/死亡的全部实体经 `_tag_entity()`、`_register_person_affiliation()` 自动归属默认势力/聚落；`reset()` 先建立默认势力/聚落再生成世界。
  - O(1) 索引（派生、不入档）：`Person.settlement_id/faction_id` 字段直查；`sim._faction_members[fid]`、`sim._settlement_members[sid]` 为 `{person_id: true}` 字典，成员列表/人口计数按字典 O(1) 取得；`sim._default_faction/_default_settlement` 为默认对象缓存。
- **每势力/聚落状态**：
  - 每势力：知识/研究/当前科技/已研究科技/时代（`faction_stats` 可查）；领土区域（`region_ids`）与关系预留。
  - 每聚落：木/石/铁库存、人口（成员索引）、住房数、建筑数（storehouse/tower/mine 按 `settlement_id` 统计）、工地数、仓库容量（`settlement_wood_capacity`，科技取该聚落所属势力的 `storage`）。
  - 区域归属：`set_faction_region(fid, region_idx, owned)` / `set_settlement_region(sid, region_idx)` / `region_owner(region_idx)`；**同一区域同一时刻只能属于一个势力**：所有入口统一经 `_settlement_in_region()` / `_check_region_claim()` 校验——`create_faction({"region_ids"})` 只接受无主且区域内没有聚落的区域（冲突则整体拒绝、不部分创建/不推进 id）；`set_faction_region(fid, rid, true)` 可无主归属或从无聚落的他势力处独占转移，但拒绝区域上有他势力聚落；`set_faction_region(fid, rid, false)` 在本势力仍有聚落位于该区域时拒绝放弃；`set_settlement_region`/`create_settlement` 校验区域有效/占用/归属并检查 `set_faction_region` 返回值；无主区域被聚落占用时自动归属其势力；legacy（无区域）拒绝区域索引。
- **多势力/多聚落（1/3/20）证据**（`tests/test_faction.gd`）：
  - 默认 1 势力/1 聚落 → 全部居民/房屋归属默认、全局字段转发（22 项断言）。
  - 2 势力/2 聚落 → 库存/知识/时代/科技/研究/成员/房屋/仓库/工地独立；移动成员后索引与种族计数同步；默认聚落容量只看自身仓库；第二势力“仓储术”只提升第二聚落容量（约 30 项断言）。
  - 20 个势力/20 个聚落（id 1..20）→ 库存与科技/知识/时代互不串，默认状态不被污染，O(1) 查询正常（6 项断言）。
  - 大世界 6 区 → 区域独占/抢占转移/聚落区域/越界拒绝（约 12 项断言）。
- **F1-R1 区域归属不变量修复（2026-12-30，提交 `69cb1d0`）**：
  - `faction.gd` 新增共享辅助 `_settlement_in_region(sim, region_id, exclude_faction=-1)` 与 `_check_region_claim(sim, faction_id, region_id)`；`create_faction`、`create_settlement`、`set_faction_region`、`set_settlement_region` 全部走同一校验。
  - `create_faction({"region_ids": [...]})`：拒绝已属他势力或区域上存在聚落的区域；本次创建整体失败（不推进 `next_faction_id`、不留部分 `region_ids`）；无主且无聚落的区域自动归属。
  - `set_faction_region(fid, rid, false)`：区域仍有本势力聚落时拒绝并提示先迁移/移除聚落，状态不变；无本势力聚落时可放弃（`region_owner` 变 0）。
  - v3 读档（`save.gd _parse_factions_and_settlements`）：拒绝同一区域被多个势力声明、同一势力 `region_ids` 重复、`Settlement.region_id != -1` 时区域无主或归属他势力（等价于区域存在他势力聚落）；返回可读 `reason`，失败不污染当前状态；合法状态 round-trip 保持通过。
  - 测试：`tests/test_faction.gd` 新增 `[F1-R1 region ownership invariants]` **20 项断言**（create_faction 无主归属/冲突/混合整体失败/无效索引、create_settlement 自动归属、放弃保护、聚落迁移/抢占拒绝、v3 一致读档与 5 类损坏读档拒绝且不污染）。
- **F1-R2 `create_settlement` 失败原子性修复（2026-12-30，提交 `7bffd06`）**：
  - 原问题：`create_settlement()` 在负库存校验之前已对无主 `region_id` 调用 `set_faction_region`，导致返回 `ok=false` 时区域归属已被抢占。
  - 修复：把 `wood/stone/iron` 库存校验（以及势力/区域有效性/占用/归属校验）全部移到任何区域归属或聚落写入之前；全部校验通过后才执行无主区域归属（并检查 `set_faction_region` 返回值）与聚落对象/`next_settlement_id` 写入。失败时 `region_owner`、`faction.region_ids`、`next_settlement_id`、`settlements` 均不变。
  - 测试：`tests/test_faction.gd` 新增 `[F1-R2 create_settlement failure atomicity]` **7 项断言**（基线；区域 3/4/5 分别负 wood/stone/iron 失败且区域无主、势力区域列表/next_id/聚落数不变；校验通过后成功归属无主区域并创建；失败后 v3 存档/读档仍一致）。
- **大世界 500 人夹具映射**：`configure_big_world({seed:20261229, population:500})` 后 500 居民/500 房屋全部归属默认势力/聚落，默认势力 `race_counts.human=500`，6 个区域均无主；创建第二势力/聚落并迁移 10 名居民、设置 orc/fairy 后，成员/种族/库存/区域统计独立且 v3 存档 round-trip 一致。
- **全局兼容证据**：`main.gd` **零改动**（`git diff p0-world..p0/data -- scripts/main.gd` 为空）；`test_sim` 206、`test_core` 131、`test_world` 97、`test_ui` 126 全部保持通过；`test_core` 的 v1 存档版本/字段断言与 `test_world` 的大世界 v2 断言未改。
- **已知限制/未解**：
  - 运行时 tick 行为（AI、建造、库存操作、知识/研究/时代推进、自然迁入、知识产出）仍只驱动默认势力/聚落；非默认势力的状态由 API 维护，不自动运行（P1/P2 扩展）。
  - `sim.compute_stats()` 仍是全图视角（总人口/房屋等）；`_try_natural_migration()`、`_try_start_new_site()` 等旧 AI 未按聚落隔离；`sim.stone/iron` 的存入逻辑（`_decide`）仍写默认聚落。
  - `assign_person_to_settlement` 只改居民 `settlement_id/faction_id` 与成员索引/种族计数，**不迁移 `home_id`/房屋/工地归属**：会出现“人在 A 聚落、家在 B 聚落”，`settlement_stats`/`homeless_count` 按各自归属统计（`faction_members` 按人、房屋按房屋归属）。P1 D2 需定义家庭/搬迁规则，或由调用方配合 `assign_house_to_settlement` 等辅助迁移；F1 不自动做搬迁。
  - `Faction.culture` 默认值暂用 `"human"`（E1 种族 id）作占位；文化 id 与种族 id 不应混为一体，P2 E4 再定义文化数据/ID。
  - 无删除/合并势力/聚落 API；分配/迁族不写事件日志（避免新行为）；无逐格领土地块（区域级归属）。
  - 更名/改首都等通过直接写字段完成，无专门 API 与校验。

## 4. E1 三种族数据定义

- **数据文件**：`data/races.json`（`version:1`、`order:["human","fairy","orc"]`、`default:"human"`、`defs`）。
  - `human`（人类，红 `#d64b3f`）/ `fairy`（妖精，紫 `#8e5ad6`）/ `orc`（兽人，绿 `#4b9c4b`）。
  - 每个种族字段：`name`、`color`、`color_name`、`description`、`note`；`physiology`（`lifespan_days`、`reproduction_rate`、`food_need`、`energy_need`、`strength`、`dexterity`、`perception`、`terrain_affinity{terrain_id:倍率}`）；`skills`（gathering/building/mining/farming/crafting/research/trade/combat）；`tech_affinity`（覆盖 tech.json 全部 7 项）；`ecology`（`habitat[biome_id]`、`forest_dependency`、`pollution_sensitivity`）；`society`（`trade_bias`、`diplomacy_bias`、`aggression`、`cohesion`、`expansion`）。
  - 原型默认值（均标注“原型/待平衡”）：

    | 种族 | 寿命(日) | 繁殖 | 食量 | 精力 | 力量 | 代表技能倾向 | 代表科技亲和 | 生态 |
    | --- | --- | --- | --- | --- | --- | --- | --- | --- |
    | human | 80 | 1.0 | 1.0 | 1.0 | 1.0 | farming/building/trade 1.1 | farming 1.2、law 1.15 | grassland/forest/wetland，森林依赖 0.3 |
    | fairy | 130 | 0.6 | 0.8 | 0.9 | 0.75 | gathering 1.3、research/crafting 1.2 | writing 1.3、gathering 1.25 | forest/wetland，森林依赖 0.85、污染敏感 1.3 |
    | orc | 60 | 1.4 | 1.3 | 1.15 | 1.3 | mining/combat 1.3、building 1.2 | machinery 1.3、carpentry 1.15 | hills/alpine/grassland，森林依赖 0.2 |
- **schema/校验/访问器**：`Content.RACE_ORDER/RACE_DEFS/RACE_DEFAULT`；`validate_dataset("races", data)`；`race_def/race_ids/has_race/default_race_id/race_name/race_color`；加载失败错误带 `data/races.json:` 前缀与字段路径（如 `races.defs.human.physiology.lifespan_days`）。校验项：`version`、`order` 非空/不重复/含 human/fairy/orc、`default` 在 order 中、`defs` 与 order 一致、`#RRGGBB` 颜色、生理数值/技能/科技亲和/生态/社会字段的必填与类型、terrain/tech/biome 交叉引用。`Sim.RACE_ORDER/RACE_DEFS/RACE_DEFAULT` 镜像随 `Sim.reload_content()` 刷新；`sim.race_def()/race_ids()/default_race_id()/race_name()/race_color()/has_race()` 访问。
- **成员表达**：`Person.race_id` 默认 `human`；`sim.set_person_race(p, race_id)` 校验并维护势力/聚落种族计数；`Person.settlement_id/faction_id` 表达归属；势力 `race_counts` 与 `sim.settlement_race_counts(sid)` 支持多族共居/多族势力；`_add_person({"race_id": ..., "settlement_id": ...})` 可指定。无跨族通婚/混血/家庭/生育实现，也无相关 API。
- **默认值/待平衡项（给 P1 E2）**：上表所有数值均为原型，P1 E2 可在不改变字段名/ID 的前提下调数值；`terrain_affinity` 当前只覆盖 grass/forest/mountain（可扩 water），`habitat` 是群系 id；P0 不读取这些数值进入任何公式。
- **测试/证据**：`tests/test_data.gd` 63/0（内容/字段/原型方向/访问器/深拷贝/新增种族 schema/成员/多族/无行为/16 个校验负例/存档）；`test_faction.gd` 中 500 夹具多族与 v3 存档也覆盖种族。
- **已知限制**：没有种族默认名字池/语言/文化数据（P2 E4）；没有种族科技树差异（P2 E3/G1）；没有按种族限制行为（P1 E2）；颜色仅数据展示用，未接 UI。

## 5. 数据/API/schema 与扩展点

- **F1/E1 门面 API（`scripts/sim.gd`，均为新增，不删改旧 API）**：
  - 容器/默认：`factions`、`settlements`、`next_faction_id`、`next_settlement_id`、`DEFAULT_FACTION_ID`、`DEFAULT_SETTLEMENT_ID`、`default_faction_id`、`default_settlement_id`、`default_faction()`、`default_settlement()`。
  - 创建/分配：`create_faction(opts)`、`create_settlement(opts)`、`assign_person_to_settlement(p, sid)`、`assign_house_to_settlement(h, sid)`、`assign_structure_to_settlement(st, sid)`、`assign_site_to_settlement(s, sid)`、`set_person_race(p, race_id)`。
  - 查询：`faction(id)`、`settlement(id)`、`faction_count()`、`settlement_count()`、`faction_members(fid)`、`settlement_members(sid)`、`faction_population(fid)`、`settlement_population(sid)`、`faction_race_counts(fid)`、`settlement_race_counts(sid)`、`faction_stats(fid)`、`settlement_stats(sid)`、`faction_structure_count(fid, kind)`、`settlement_wood_capacity(sid)`、`faction_has_tech(fid, tech_id)`、`has_extended_faction_state()`、`rebuild_affiliation_indexes()`。
  - 区域：`set_faction_region(fid, region_idx, owned=true)`、`set_settlement_region(sid, region_idx)`、`region_owner(region_idx)`。
  - 种族：`race_def(id)`、`race_ids()`、`default_race_id()`、`race_name(id)`、`race_color(id)`、`has_race(id)`。
  - 示例：
    ```gdscript
    var sim = Sim.new()
    var rf = sim.create_faction({"name": "河谷势力"})
    var rs = sim.create_settlement({"faction_id": rf["id"], "region_id": 0, "wood": 10})
    sim.set_faction_region(rf["id"], 0)
    sim.set_settlement_region(rs["id"], 0)
    sim.assign_person_to_settlement(sim.persons[0], rs["id"])
    sim.set_person_race(sim.persons[0], "fairy")
    var ss = sim.settlement_stats(rs["id"])    # 人口/房屋/建筑/工地/库存/容量/种族
    var fs = sim.faction_stats(rf["id"])       # 科技/时代/领土/聚落/种族构成
    ```
- **与 P0-Core/World 的对接**：数据走 `Content` 注册表与 `Content.validate_dataset`；无新增调度系统/RNG 流（不确定性来源未增加）；存档经 `save.gd` 扩展；区域沿用 `sim.regions` 索引与 `regions.json` ID；默认/500 夹具沿用 `world_mode` 与 `worldgen`。
- **P1 接入点**：E2 读取 `sim.race_def(...)` / `Content.RACE_DEFS` 与 `Person.race_id`，在 `population/economy/technology` 中按 `p.race_id`（或势力 `faction_id`）取倍率；D2 家庭/聚落用 `Person.settlement_id`、`assign_person_to_settlement`、`settlement_members/ settlement_stats`；H1–H3 用 `faction_stats/settlement_stats/region_owner/faction_members` 展示势力/聚落；生态可读 `_settlement_members` 计数与区域归属。**注意**：P1 若要让非默认势力运行，需要自己扩展 tick（当前只跑默认）。
- **P2 接入点**：F2–F5 基于 `Faction.region_ids/settlement_ids/relations`、`create_faction/create_settlement/assign_*`、`region_owner` 扩展 AI/外交/贸易/战争/吞并；G1/G2 基于 `Faction.knowledge/era/researched_techs/current_research/research_progress` 与 `Technology.has_tech(sim, id, faction_id)` / `knowledge_rate(sim, faction_id)` / `faction_has_tech(fid, id)` 扩为每势力 tick；E3/E4 基于 `Faction.culture/race_counts`、`races.json` 的 `tech_affinity/ecology/society` 扩展种族科技树/文化；外部系统/事件可挂 `relations/tags`。
- **与 `docs/03` 的关系**：§9 的 I-D01～I-D07 已记录；R0 通过后**已并入 `docs/03` §14 addendum**（2026-12-30）。

## 6. 存档、版本与确定性

- **版本策略**：
  - `FORMAT` 不变；`Save.VERSION=3`、`Save.BIG_VERSION=2`、`LEGACY_VERSION=1`。
  - `build_document`：`FactionModule.has_extended_state(sim)` 为 false 时，legacy 写 v1、big 写 v2（不含 F1/E1 字段，保持旧断言）；为 true 时写 **v3**（legacy 或 big 均 v3；big 仍带 `mode/world_seed/world_config/biomes`）。
  - 扩展状态定义：势力/聚落数量非 1、默认势力/聚落身份字段被改、区域领土/关系/tags 非空、居民种族非 human 或归属非默认、房屋/建筑/工地归属非默认。
  - v3 新增：`factions`（完整 Faction 字段）、`settlements`（完整 Settlement 字段）、`ids.next_faction_id/next_settlement_id`、`persons[*]` 的 `race_id/settlement_id/faction_id`、`houses/structures/sites[*]` 的 `settlement_id/faction_id`；`resources` 仍写默认势力/聚落权威值。
  - `content_schema` 仍为 1；`data/races.json` 独立 `version:1`。I3 迁移未实现。
- **读档兼容/校验**：
  - 接受 1/2/3；>3 拒绝（“高于”）；<1 拒绝；v1/v2 读取后补默认势力/聚落/人类并重建种族计数；v3 校验势力/聚落 id 唯一、默认 id 1 存在、region 索引在 big 为 0..5/legacy 为空、阵营/聚落/实体归属一致、`race_id` 在 `Content` 中、科技/时代合法、next_id 大于最大 id；**F1-R1 新增区域交叉校验**：同一区域至多被一个势力声明、同一势力 `region_ids` 不重复、`Settlement.region_id != -1` 时区域归属必须等于该聚落 `faction_id`（不能无主/属他势力，即区域上不能存在他势力聚落）；失败返回可读 `reason` 且不污染当前状态。
  - 读档后 `rebuild_affiliation_indexes()` 重建成员索引、势力 `race_counts/settlement_ids`、归属规范化。
- **round-trip/继续模拟**：
  - legacy+v3：内存/文件 round-trip 签名一致、读档后继续 5s 一致、同状态二次写盘逐字节一致、同种子同操作可复现。
  - big(500 人)+6 区+多势力/聚落/种族/区域归属：内存/文件 round-trip 签名一致、读档后继续 0.5s 一致。
  - v1/v2 兼容读取后默认映射正确，并可继续创建势力/聚落。
  - 测试种子 20261229；`set_seed` 后所有状态经 `to_save_dict()` 规范签名比对。
- **已知限制**：v3 中 `resources` 与默认 faction/settlement 字段重复（读档以 `resources` 覆盖默认值，正常写盘两者一致）；未保存已选 UI/工具/日志以外的 UI 状态（沿用 P0 约定）。

## 7. 测试、回归与性能

- **命令**（`APPDATA=D:\creative\tmp\godot_appdata`；`$g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'`，`$p='D:\creative\micro-genesis-godot'`）：
  ```powershell
  & $g --headless --path $p --script res://tests/test_sim.gd
  & $g --headless --path $p --script res://tests/test_core.gd
  & $g --headless --path $p --script res://tests/test_world.gd
  & $g --headless --path $p --script res://tests/test_faction.gd
  & $g --headless --path $p --script res://tests/test_data.gd
  & $g --path $p --quit-after 12000 --script res://tests/test_ui.gd   # 窗口模式
  ```
  本环境结果（2026-12-30，F1-R2 修复后）：`SIM_SELFTEST 206/0`、`CORE_SELFTEST 131/0`、`WORLD_SELFTEST 97/0`、`FACTION_SELFTEST 137/0`、`DATA_SELFTEST 63/0`、`UI_SELFTEST 126/0`；合计 **760/0**。headless 各约数秒至十余秒，UI 约 100s（环境相关；未改旧测试断言/未跳过测试）。
- **新增测试清单**：
  - `tests/test_faction.gd`（137 = 110 + F1-R1 20 + F1-R2 7）：默认映射与全局转发、多势力/多聚落独立、20 势力、500 夹具映射、区域领土（独占/抢占/聚落区域/越界）、**F1-R1 区域归属不变量（create_faction region_ids、放弃保护、v3 读档交叉校验与拒绝不污染）**、**F1-R2 `create_settlement` 失败原子性（负 wood/stone/iron 不抢占无主区域、next_id/聚落数/势力区域不变、成功后归属与聚落创建、读档一致）**、legacy/big v3 round-trip 与确定性、v1/v2 兼容、8+ 拒绝路径、失败不污染。
  - `tests/test_data.gd`（63）：races 内容/字段/原型方向、访问器/镜像/深拷贝、新增种族 schema、默认 human、多族成员/势力、无行为断言、16 个校验负例、种族存档 round-trip、v1 默认 human。
- **500 人 60s 5Hz 基准对比**（`--seconds=60 --population=500 --seed=20261229 --hz=5`，同一环境；统计剔除末尾 10 步，`steps_stable=1790`）：

  | 运行 | mean ms | p50 ms | p95 ms | max ms | 静态内存增量 MB | worldgen ms |
  | --- | --- | --- | --- | --- | --- | --- |
  | P0-World 基线（worktree `p0-world` `8867bdb`，同会话） | 1.4835 | 0.6720 | 5.9330 | 67.706 | +14.06 | 451.4 |
  | P0-Data 第 1 次 | 1.5365 | 0.7030 | 6.0630 | 70.171 | +14.55 | 441.4 |
  | P0-Data 第 2 次 | 1.5273 | 0.7120 | 5.6650 | 67.517 | +14.55 | 442.7 |
  | Lead 初审复跑（2026-12-29） | 1.6337 | 0.8060 | 5.8900 | 80.512 | — | — |
  | F1-R1 修复后 / P0-Data 复跑（2026-12-30） | 1.6722 | 0.7750 | 6.8190 | 72.757 | +14.55 | 484.0 |
  | F1-R2 修复后 / P0-Data 复跑（2026-12-30） | 1.4767 | 0.6760 | 5.6350 | 68.086 | +14.55 | 431.9 |

  - F1-R1/F1-R2 只改区域归属/创建聚落的入口校验与读档交叉校验，不在每 tick 热路径；同一台机器不同时段均值在 1.43–1.67ms 间波动（F1-R2 修复后 1.48ms，与基线一致；Lead 初审复跑 1.63ms、F1-R1 修复后 1.67ms），p95 5.67–6.82ms、max 67.5–80.5ms 同样随环境波动，**无显著恶化**；`budget: mean_ms_budget=8.0 PASS`；500 人全部存活，区域分布 84/84/83/83/83/83，寻路调用 5928 次（与基线相同）。参考 P0-World 报告（1.43/5.44/68.48ms）同样落在波动内。
- **测试修改/跳过**：未修改任何既有测试文件/断言，未跳过；新增 2 个测试文件。
- **Godot 错误/警告**：所有运行 stderr 均有环境性的 `Failed to read the root certificate store`（基线同样存在），无 SCRIPT ERROR/Parse Error；无新增警告。
- **遗留风险**：基准环境波动使均值 ±~4%；多势力行为未实现（P1/P2）；`compute_stats`/自然迁入/石铁入库仍按世界/默认聚落语义，多聚落场景需 P1/P2 继续收敛。

## 8. 范围与 Git 审查

- **实现提交 `2c68a7b`**（`git diff 2f75de2..2c68a7b --stat`，相对开工基线 `p0/world` HEAD `2f75de2`）：13 个文件、+2569/−52（`data/races.json`、`scripts/sim/faction.gd`、`scripts/sim/race.gd`、`scripts/sim.gd`、`scripts/sim/content_registry.gd`、`economy.gd`、`entities.gd`、`population.gd`、`save.gd`、`technology.gd`、`world.gd`、`tests/test_faction.gd`、`tests/test_data.gd`）；本报告提交另改 `docs/08`、`docs/README.md`、根 `README.md`（状态）。`git diff p0-world..p0/data` 还会包含开工前已有的 07/08 文档与 `.uid` 跟踪提交（`2f75de2`、`3b3b7b5`），不是本次改动。
- **加固提交 `c59146d`**：`create_faction` 拒绝跨势力指定已有聚落为首都；`create_settlement` 拒绝把聚落建在已归属他势力的区域（无主区域自动归属）；`set_faction_region` 拒绝直接抢占已有他势力聚落的区域；`test_faction` 复跑 110/0。
- **F1-R1 修复提交 `69cb1d0`**（`git diff 6be8c39..69cb1d0 --stat`）：7 个文件、+176/−10（`scripts/sim/faction.gd` 共享区域归属校验/放弃保护/创建入口、`scripts/sim/save.gd` v3 区域交叉校验、`tests/test_faction.gd` +20 断言、4 个 `.uid`）；`test_faction` 130/0。
- **F1-R2 修复提交 `7bffd06`**（`git diff 02096d4..7bffd06 --stat`）：2 个文件、+56/−8（`scripts/sim/faction.gd` 调整 `create_settlement` 校验顺序，所有校验先于区域归属/写入；`tests/test_faction.gd` +7 断言）；`test_faction` 137/0。
- **范围守门**：`scripts/main.gd` 零改动；未改 `tests/test_sim.gd`/`test_core.gd`/`test_world.gd`/`test_ui.gd`；未改 `scenes/**`、`assets/**`、`tools/**`、`project.godot`、根 `preview-*.png`、`docs/00`–`docs/06`、`docs/03`；未实现 P1/P2 行为/UI/资产；默认世界仍 legacy；未提交 `.godot/`、日志、临时文件；未留 Godot 进程。
- **`.uid` 策略**：运行 Godot 后新增的 `scripts/sim/faction.gd.uid`、`scripts/sim/race.gd.uid`、`tests/test_faction.gd.uid`、`tests/test_data.gd.uid` 已随 `69cb1d0` 跟踪提交（与 P0-Core/P0-World 跟踪 `.uid` 的策略一致）；修复后工作树无未跟踪 `.uid` 或其它生成物；临时调试脚本/输出在 `D:\creative\tmp`，不入库。

## 9. 接口补充/变更请求（Lead 复审意见已回写，待 F1-R2 复审后统一合并）

| 项 | 变更/补充内容 | 原因 | 影响 P1/P2 | 评审结论 |
| --- | --- | --- | --- | --- |
| I-D01 | `Sim` 新增 `factions`/`settlements` 容器与 F1 门面 API（`default_faction/default_settlement/faction/settlement/create_*/assign_*/set_*/region_owner/*_members/*_stats/*_population` 等）；`wood/stone/iron` 属性转发默认聚落，`knowledge/era/researched_techs/current_research/research_progress` 属性转发默认势力（常量 `default_faction_id/default_settlement_id` 可经实例访问） | F1 默认映射与多势力/多聚落访问 | P1/P2 读取；旧代码用法不变 | **通过**（R0 验收 2026-12-30；已并入 `docs/03` §14） |
| I-D02 | `Person` 新增 `race_id/settlement_id/faction_id`；`House`/`Structure`/`Site` 新增 `settlement_id/faction_id`（默认 human / 1 / 1） | 归属/成员字段 | P1 E2/D2、P2 F2–F5 直接读取 | **通过**（R0 验收 2026-12-30；已并入 `docs/03` §14） |
| I-D03 | 存档版本策略：默认单势力/默认人类 → legacy v1 / big v2（保持旧断言）；存在扩展状态 → v3；读档接受 1/2/3，拒绝更高版本；`Save.VERSION=3`，新增 `factions`/`settlements`/实体归属字段/`next_faction_id`/`next_settlement_id` | 兼容旧档与 test_core/test_world 版本断言 | I3 迁移仍不做；P1 扩展字段时沿用 | **通过**（R0 验收 2026-12-30；含 F1-R1-c 区域交叉校验；已并入 `docs/03` §14） |
| I-D04 | `data/races.json`（`version/order/default/defs`）与 `Content.RACE_ORDER/RACE_DEFS/RACE_DEFAULT`、`validate_dataset("races", ...)`、`race_def/race_ids/race_name/race_color/has_race/default_race_id`；`Sim.RACE_DEFS/RACE_ORDER/RACE_DEFAULT` 镜像与 `Sim.race_def()` 等 | E1 数据驱动/校验 | P1 E2 读取原型数据；P2 E3/G1 扩展 | **通过**（R0 验收 2026-12-30；已并入 `docs/03` §14） |
| I-D05 | 默认统计按默认聚落/势力过滤（`Economy.structure_count/storehouse_count/tower_count/wood_capacity/wood_reserve_target/total_wood/_active_sites_of_kind`、`Technology.knowledge_rate/has_tech`、`Population.homeless_count/avg_hunger` 增加可选 id 参数，默认取默认聚落/势力；`_add_person`/`_kill_person`/`_make_house_record`/站点与建筑创建增加归属登记/标签）；运行时 tick 行为仍只驱动默认势力/聚落 | 全局字段语义严格指向默认聚落/势力，多势力状态经新 API 访问；不实现多势力行为 | P1/P2 需为其他势力实现 tick/AI/科技推进 | **通过**（R0 验收 2026-12-30；已并入 `docs/03` §14） |
| I-D06 | 势力领土/区域归属：`set_faction_region(fid, region_idx, owned=true)`、`set_settlement_region(sid, region_idx)`、`region_owner(region_idx)`、`Faction.region_ids`、`Settlement.region_id`；统一共享校验 `_settlement_in_region()`/`_check_region_claim()`；`create_faction` 拒绝已属他势力/有聚落区域，`set_faction_region(false)` 保护本势力聚落，v3 读档交叉校验区域独占与聚落-区域一致；`create_settlement` 所有校验先于区域归属/写入（失败无副作用，F1-R2） | 与 P0-World 区域 ID 挂接；F1-R1 区域归属不变量；F1-R2 失败原子性 | P2 F2–F5 可基于区域归属扩展（同一区域同一时刻至多一个势力） | **通过**（F1-R1/F1-R2 修复后 R0 验收 2026-12-30；已并入 `docs/03` §14） |
| I-D07 | 默认势力/聚落名称常量（"初始势力"/"初始聚落"）与 `Faction.culture/relations/tags`、`Settlement.tags` 预留容器（不实现外交/文化行为） | 身份/文化/关系预留 | P2 扩展 | **通过**（R0 验收 2026-12-30；culture 暂用 human 占位，P2 E4 再定文化 id；已并入 `docs/03` §14） |

> 已于 2026-12-30 R0 验收通过后并入 `docs/03` §14 addendum。

## 10. 风险、开放问题与决策

| 日期 | 类型（风险/问题/决策） | 内容 | 影响/下一步 | 负责人/期限 |
| --- | --- | --- | --- | --- |
| 2026-12-29 | 决策 | 默认 legacy/big 存档仍写 v1/v2（不写 F1/E1 字段）；扩展状态写 v3 | 保持 test_core/test_world 版本断言；多势力 round-trip 用 v3 | P0-Data |
| 2026-12-29 | 决策 | 运行时 AI/科技 tick 继续只操作默认聚落/势力；多势力只提供数据/API，不实现行为 | 避免 P1/P2 行为越界；P1/P2 在此扩展 | P0-Data / Lead |
| 2026-12-29 | 决策 | `Person.race_id` 默认 human；`races.json` 原型数值标注“原型/待平衡” | P1 E2 调参 | P0-Data |
| 2026-12-29 | 决策 | 默认聚落 `region_id=-1` 表示 legacy/跨区；势力领土用区域索引列表，区域同一时刻只属一个势力 | 与 P0-World 6 区稳定 ID 对齐；P2 扩展 | P0-Data |
| 2026-12-29 | 风险 | 全局字段改为属性转发后，sim.gd 内部读写与模块读写均走属性（Godot 4.7 已验证类内也会触发 setter） | 已用临时脚本验证；回归全跑 | P0-Data |
| 2026-12-29 | 风险 | 多势力/多聚落统计已按默认过滤，但自然迁入/石铁入库/`compute_stats` 仍为世界或默认语义 | P1/P2 按需在默认/多势力场景收敛；不阻塞 F1 数据底座 | P1/P2 |
| 2026-12-30 | 决策（F1-R1） | 区域归属不变量单点化：统一 `_settlement_in_region()`/`_check_region_claim()` 校验；`create_faction` 不做抢占转移（冲突整体失败）；`set_faction_region(false)` 有本势力聚落则拒绝；v3 读档交叉校验区域独占/聚落-区域一致 | 所有入口与读档同一语义，避免“API 允许但读档拒绝”；P2 可直接信任 `region_owner()` 唯一性 | P0-Data |
| 2026-12-30 | 决策 | `.uid` 随新脚本跟踪提交（4 个文件）；不在 `.gitignore` 忽略 | 与 P0-Core/P0-World 策略一致；工作树干净 | P0-Data |
| 2026-12-30 | 说明 | `assign_person_to_settlement` 不迁移房屋/`home_id`；`Faction.culture` 暂用 human 占位 | 已补入 §3 已知限制/§11 交接；P1 D2 定义搬迁规则、P2 E4 定义文化 id | P1/P2 |
| 2026-12-30 | 决策（F1-R2） | `create_settlement` 所有校验（势力/库存/区域有效/占用/归属）先于任何区域归属或聚落写入；全部通过后才 `set_faction_region` 并创建聚落；失败后 `region_owner`/`faction.region_ids`/`next_settlement_id`/`settlements` 不变 | 失败不污染状态；与 F1-R1 共享同一校验语义 | P0-Data |
| 2026-12-30 | 验收 | 审核会话 R0 复审/最终验收：F1-R2 通过；760/0、独立探针 29/29、基准 PASS；I-D01～I-D07 并入 `docs/03` §14；创建 `p0-data` tag | P0-Data 已验收；P1/P2 可按 §11 接入；审核记录见 [docs/09 §9](09-p0-data-review.md) | Lead / 审核会话 |

## 11. 交接给 P1 / P2 / Lead

- **P1 接入**：
  - E2：`sim.race_def("human"/"fairy"/"orc")`、`Content.RACE_DEFS`、`Person.race_id`；力量/敏捷/感知/技能/科技亲和/生态/社会倾向为原型数值；`terrain_affinity` 地形键为 `grass/forest/mountain`，`habitat` 为群系 id。P0 **未把这些数值接入任何行为**，E2 需在 `population`（需求/速度）、`economy`（效率）、`technology`（研究/科技可选）中按 `p.race_id` 或 `faction_id` 消费。
  - D2：归属字段 `Person.settlement_id/faction_id`；`sim.settlement_members(sid)`、`settlement_stats(sid)`、`assign_person_to_settlement`；住房/建筑/工地经 `settlement_id` 归属聚落；**注意 `assign_person_to_settlement` 不迁移 `home_id`/房屋/工地归属**（人会变为“在 A 聚落、家在 B 聚落”），搬迁/家庭规则由 P1 D2 定义，或配合 `assign_house_to_settlement` 等显式迁移；家庭/生育/3 日成年/跨族禁婚仍由 P1 实现。
  - H1–H3/生态：`faction_stats/settlement_stats/region_owner/faction_members` 可作观察台数据源；默认/500 夹具仍 1 势力 1 聚落、全 human。
  - 注意：非默认势力的 tick 目前不运行；若要展示多势力活跃状态，P1/P2 需扩展 `core.knowledge/research/population` 或注册新系统。
- **P2 接入**：
  - F2–F5：`Faction` 的 `region_ids/settlement_ids/relations/tags`、`Settlement.region_id`、`create_faction/create_settlement/assign_*`、`region_owner`；区域归属不变量（独占、聚落有主、放弃保护、读档校验）已由 F1-R1 固定，P2 可直接信任 `region_owner()` 唯一性；外交/贸易/战争/吞并逻辑与事件由 P2 补。
  - G1/G2/E3/E4：`Faction.knowledge/era/researched_techs/current_research/research_progress` 为每势力独立字段；`Technology.has_tech(sim, id, faction_id)`、`knowledge_rate(sim, faction_id)`、`faction_has_tech(fid, id)` 已可按势力读；势力级研究推进/科技扩散/时代行为、种族科技树/文化由 P2 基于 `races.json` 的 `tech_affinity/society/culture` 扩展；`Faction.culture` 当前默认 `"human"` 是占位，P2 E4 需定义独立文化 id 数据，不要把文化与种族合并。
  - 存档：新增字段沿用 v3 校验/版本策略；`docs/03` 并入 addendum 后以契约为准。
- **基线/命令**：上述 6 个测试命令（§7）；`bench_world` 60s 500 人 5Hz 命令；`APPDATA` 重定向；结果见 §7。
- **已知限制/未决**：见 §3/§6/§7/§10；接口 I 项已随 R0 验收通过并并入 `docs/03` §14；多势力行为、删除/合并 API、逐格领土、种族行为、UI 展示均未做（按范围）。
- **下一步建议**：P0-Data 已于 2026-12-30 通过 R0 验收（`p0-data` tag；I-D01～I-D07 见 `docs/03` §14）；P1 可先用 `Person.race_id` + `race_def` 做 E2 原型，并基于 `settlement_members/settlement_stats` 做 D2（注意搬迁规则），同时并行 H1/H2/C1/C2；P2 在 P1 验收后基于 F1 字段做势力 AI/科技 tick。若 P1/P2 发现接口缺口，按 `docs/03` 变更流程补充。

## 12. 评审与验收

- **P0-Data 填写完成日期**：2026-12-29（v1.0）；2026-12-30（v1.1，F1-R1 修复；v1.2，F1-R2 修复）
- **Lead/集成评审日期与结论**：2026-12-29 初审：**暂缓验收**（F1-R1 区域归属不变量；I-D01～I-D05/I-D07 原则通过、I-D06 待修）；2026-12-30 复审：**F1-R1 通过；暂缓验收，残留 F1-R2**；2026-12-30 **审核会话 R0 复审/最终验收通过**（F1-R2 修复 `7bffd06`；全量回归 **760/0**；独立探针 29/29；基准 mean 1.5699ms / p95 5.9470ms / max 78.2490ms / 500 人存活 / `budget PASS`；范围干净；I-D01～I-D07 并入 `docs/03` §14）；详见 [Lead 审核意见 §9](09-p0-data-review.md)。
- **`p0-data` tag 确认**：**已创建**（2026-12-30，指向最终验收提交：代码 `7bffd06` + 报告 `7484e2f` + 审核/契约/状态更新；不移动旧 tag）
- **对 P1/P2 的启动通知**：**已放行**。P1 可做 H1/H2/C1/C2 及 E2/D2/F1 接入（`Person.race_id`/`race_def`、`settlement_members`/`settlement_stats`、`faction_stats`/`region_owner`）；P2 在 P1 后基于 F1 字段扩展；仍不做多势力 tick/外交/军争/种族行为/UI 展示（按范围）
