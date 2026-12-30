# P1-Observer 工作报告（H1/H2 大世界可读性）v0.1

> 日期：2026-12-30
> 分支：`p1/observer`（从 `p0/data` HEAD `622cf92` 建；基线含 `p0-data` tag `b90f846`）
> 代码提交：`3dec501`（`[H1/H2] big-world observer UI: entry, camera/zoom, minimap, region switch, map modes`）；本文档与 README 更新随后提交
> 状态：**H1/H2 已实现；R1 审核通过（2026-12-30，见 [docs/16](16-p1-observer-review.md)）**。H3/A7/J1 尚未开始，见 §10；`p1` 最终 tag 仍待 R3。
> 依据：[docs/11](11-p1-brief.md)、[docs/12](12-p1-observer-brief.md)、[docs/03](03-p0-core-interface-contract.md) §13/§14、[docs/06](06-p0-world-report.md)、[docs/08](08-p0-data-report.md)、[docs/09](09-p0-data-review.md)、[docs/10](10-review-session-brief.md)

## 1. 范围与结论

- **完成**
  - **H1**：大世界入口；6 区/144×60/500 人可见；镜头平移；以光标为锚点的缩放；小地图（跳转 + 视口框 + 区域边界/选中区域）；区域切换（按钮 + F1–F6）与区域标签/高亮；悬停/点击/神之手映射随缩放平移正确；视口裁剪与整图 LOD；legacy 默认保持。
  - **H2**：基础地图模式 5 个（地形/资源/群系/人口/势力）+ 图例；只读 `sim`；叠加/小地图纹理缓存；分析模式实体淡化；模式状态不入档；`register_mode()` 扩展接口留给 Eco/Pop。
- **未做**：H3（观察台/因果链/区域面板）、A7（调试工具）、J1（最小资产）；地图模式中的生态/职业/家庭等 P1 数据模式（等待 Eco/Pop 数据，见 §9/§10）。
- **不改**：`scripts/sim/**`、`data/**`、`scenes/**`、`project.godot`、`assets/**`、根 `preview-*.png`、旧测试断言均为 0 改动；`Sim.new()` 仍为 legacy 48×30。
- **结果**：旧基线 **760/0** 保持（206+131+97+137+63+126）；新增 `test_ui_big` **51/0**，合计 **811** 项通过；`bench_world` 500 人/60s 均值 1.53ms、p95 5.96ms、PASS（sim 未改）；`bench_ui` 全部场景 96–136 FPS（§7）。

## 2. 变更文件

| 文件 | 变更 |
| --- | --- |
| `scripts/main.gd` | H1/H2 UI：顶栏入口按钮；大世界镜头变换；区域/地图模式控制条；小地图/图例/区域标签；世界层裁剪子节点与覆盖层子节点；右键/中键拖动与滚轮输入；`sim.cols/rows` 化；视口裁剪；LOD；地图模式实体淡化 |
| `scripts/ui/observer_ui.gd`（新增） | 观察层状态（镜头位置、缩放、当前模式、选中区域）+ 坐标映射/钳制/区域聚焦/缩放锚点；地图模式注册与叠加纹理缓存；小地图纹理缓存；HUD 布局常量。不引用存档，不写 sim |
| `tests/test_ui_big.gd`（新增） | H1/H2 真实输入测试 51 项（窗口模式），截图 `captures/big-*.png` |
| `tests/bench_ui.gd`（新增） | UI 渲染帧时间基准（legacy、大世界整图/区域/缩放/地图模式、运行中 sim） |
| `docs/15-p1-observer-report.md`（新增） | 本报告 |
| `README.md`、`docs/README.md` | H1/H2 使用/测试/性能/状态入口（不改 P0 历史记录） |

`git diff --check` 通过；本次以命令行 `--script` 方式运行，Godot 未为新增脚本生成 `.uid`（提交中不含新增 `.uid`；若之后用编辑器打开项目自动生成，应与脚本一起提交）。

## 3. 入口与交互（H1）

- **入口**：顶栏 `大世界` 按钮（`WORLD_BTN_RECT = (912,87,104,32)`，位于时间读数与速度组之间）；键盘 `F2`；启动参数 `-- --big`（非 capture 模式）可直接进入。默认启动仍是 legacy；按钮在大世界下显示 `小世界`，点击/`F2` 切回 legacy。
- **生成参数**：`sim.configure_big_world({"seed": 20261229, "population": 500, "population_hz": 5.0, "ecology_hz": 1.0})`；切回 legacy 用 `sim.configure_world_mode("legacy")`。切换会清空选择/工具/播放状态，镜头重置。
- **镜头**：`ObserverUI` 持有 `cam_pos`（世界像素，视口左上角）与 `zoom`；缩放档位 `1/3, 0.5, 0.75, 1.0, 1.5, 2.0`（1/3 显示整张 144×60，1.0 恰好一个 48×30 区域）。`clamp_camera` 保证视口不越界；视口大于世界时居中。
  - 平移：右键或中键拖动（`InputEventMouseMotion.relative`，拖动手感=内容跟手）、方向键/WASD（每次 40 世界像素）、`Home` 回整图。
  - 缩放：滚轮上/下各一档，以光标所在世界点为锚点（缩放前后光标下世界坐标不变）；`+`/`-` 以画布中心为锚点。
  - 区域：底部 6 个区域按钮（青草原/翠林/雾泽/石丘/深林/风原）与 `F1`–`F6`：`zoom=1.0`、镜头贴齐区域矩形、选中高亮；区域标签显示 `区域名 · 当前人口`；区域边框在屏幕空间绘制（固定字号，不随缩放变小）。
  - 小地图：画布右下角 `MINIMAP_FRAME (784,652,224,100)`；纹理 144×60（地形 + 房屋/建筑/工地 1px 标记）；叠加区域边界、当前视口框、选中区域；点击跳转（保持当前缩放，并选中所在区域）。
- **输入映射**：`_update_hover` / `_select_at_point` / `_draw_brush_preview` / `_apply_*` 统一经 `screen_to_world(pos) = cam_pos + (pos - CANVAS_POS)/zoom`；`_hover_px` 为世界像素，`_tile_from_canvas_local` 用 `sim.cols/rows` 钳制。`_select_at_point` 的房屋/建筑索引改为 `tile.y * sim.cols + tile.x`。大世界下 `_hover_canvas` 排除小地图区域（悬停条改在左下/中下显示，不压小地图）。
- **绘制**：
  - 世界层绘制放到 `WorldClip`（`clip_contents=true`）的子节点 `WorldPaint` 中，父节点 `main` 画顶栏/侧栏/底栏；大世界在 1×/2× 时不会溢出地图卡片。WorldPaint 以画布左上角为原点，变换 `-cam_pos*zoom`（legacy 为 identity）。覆盖层（大世界 HUD / Toast / 悬停条 / 科技弹窗）放在 `OverlayPaint` 子节点，保持原有叠放顺序；`_panel` 兼容两个画布节点。
  - 地形基底纹理按 `sim.cols*TILE × sim.rows*TILE` 重建（尺寸切换时重建而非 update），`_terrain_dims_seen` 记录尺寸；水面/森林/山地/岸线绘制循环用 `sim.rows/cols`。夜间遮罩、萤火虫、睡 Z 字、刷子预览边界全部改用世界像素尺寸。
  - 视口裁剪：房屋/建筑/居民排序前按可见世界矩形过滤（legacy 下可见矩形=整图，行为不变）；地形叠加层只遍历可见 tile 范围。
  - **LOD**：整图视角（`zoom < 0.6`）跳过逐格水波/浆果/矿点/灌木细节，只画烘焙地形 + 建筑/居民/区域标签/小地图；区域视角恢复完整细节（资源/群系/人口叠加层在任何缩放下都能看到资源/群系/人口，因为它们是独立纹理）。
- **legacy 保护**：`_is_big()` 判定；legacy 镜头=identity、无入口/模式/区域按钮（`_button_at` 对大世界专属键在 legacy 下返回空）、地图模式固定地形。`test_ui` 126 项未改断言全部通过；`--capture` 输出与原 `preview-day/night/build.png` 仅差异在新增顶栏「大世界」按钮（同一世界状态/构图；见 §6）。

## 4. 地图模式（H2）

- 模式：`terrain`（默认，无叠加）、`resources`、`biome`、`population`、`faction`；底部按钮与 `G` 循环切换。仅大世界显示控制条/图例；legacy 不显示（保持旧画面）。
- 数据来源（只读）：
  - `resources`：`sim.world[y][x]` 的 `terrain/berries/wood_left/wood_cap/ore/ore_kind`；图例给出浆果/木材/矿点格数与水域。
  - `biome`：`sim.biome_at(x,y)`（`biome_map`）→ `Content.biome_def` 名称与颜色；图例 6 群系。
  - `population`：遍历 `sim.persons`（`alive`）按 `px/py` 落入 tile 计数；图例 1/2/3/4+ 人每格。
  - `faction`：`sim.region_owner(region_id)` + `sim.factions[fid].culture`→`sim.race_color()`（非种族文化回退调色板）；按区域染色；图例 `无主 N 区` + 各势力 `名字 N 区`。
  - 扩展：`ObserverUI.register_mode(id, label, Callable(sim,x,y)->Color, legend)`；Eco/Pop 接入生态/职业/家庭等模式时只需提供只读颜色函数与图例，不改本模块内部。
- 纹理缓存：1 px = 1 tile 的 `ImageTexture` 拉伸到世界大小；`terrain_rev` + 尺寸 + 模式作签名；`resources/population/faction` 每 500ms 最多重建一次，`biome` 仅签名变化时重建；小地图同法（800ms 刷新）。避免每帧全量重建。
- 可读性：分析模式下房屋/建筑/居民以 alpha 0.42 淡化（人口模式保留居民原色）；`dark=0` 不叠加夜景（只在非 terrain 模式）；结算建筑标签/工地标签在分析模式隐藏；地图模式切换不触发 `sim` 调用、不写存档。
- 只读/存档证据：`test_ui_big` 断言 `sim.to_save_dict()` 不含 `cam_pos`/`map_mode`/`observer`；切换模式前后存档内容不变（测试中的 `set_faction_region` 属测试自身设置 F1 状态以验证读取）。

## 5. 只读接口与接口请求

- 读取（均已有，P0 验收）：`sim.world_mode/is_big_world/cols/rows/regions/region_count/region_at_tile/region_at_point/person_region/biome_at/biome_map/terrain_rev`；`sim.world/persons/houses/structures/sites/factions/house_map/structure_map/site_map`；`sim.region_owner/set_faction_region`（仅测试设置）；`sim.compute_stats()`（未在 H1/H2 使用）。
- 新增 sim/save 字段：**无**。新增公共门面请求：**无**（H1/H2 只读现有门面）。
- 后续需要的只读数据（走 P1 契约，不在本会话自造）：
  - H3：个体生命史/死因/家庭/职业/需求、区域生态账本、因果记录——Eco/Pop 提供结构化只读数据或最小 cause 字段；现有 F1 `faction_stats/settlement_stats/region_owner` 已可用。
  - H2 深化：Eco 的生态指标（土壤/水/肥力/承载/季节）与 Pop 的职业/家庭/个体状态——通过 `register_mode()` 或集成的模式定义接入；建议提供按 tile/区域的数值 getter 便于着色与图例。
  - A7：单步/时间加速目前已有 `_process` 累加与 `_jump_time`，系统开关/状态导出/队列查看需要 sim 的只读查询（`scheduler` 系统列表、RNG 流状态等），需集成方确认门面。
  - J1：最小资产需新增 `assets/**`（三族标识/新群系/动物/必要建筑），按 Aseprite 管线；本会话未改资产。
- UI 状态不入档：镜头/缩放/地图模式/选中区域均只在 `main._observer`；`to_save_dict()` 不含；重开/切世界重置。

## 6. 测试与证据

基线（`p0/data` HEAD `622cf92`，改动前）：`test_sim 206`、`test_core 131`、`test_world 97`、`test_faction 137`、`test_data 63`、`test_ui 126`，全部 0 失败。

改动后（`3dec501`，最终代码）：

| 测试 | 结果 | 命令 |
| --- | --- | --- |
| test_sim | 206/0 | `--headless --script res://tests/test_sim.gd` |
| test_core | 131/0 | `--headless --script res://tests/test_core.gd` |
| test_world | 97/0 | `--headless --script res://tests/test_world.gd` |
| test_faction | 137/0 | `--headless --script res://tests/test_faction.gd` |
| test_data | 63/0 | `--headless --script res://tests/test_data.gd` |
| test_ui（legacy 真实输入） | 126/0 | `--script res://tests/test_ui.gd --quit-after 12000` |
| **test_ui_big（新增）** | **51/0** | `--script res://tests/test_ui_big.gd --quit-after 30000` |

`test_ui_big` 覆盖（真实鼠标/滚轮/右键拖动/键盘事件）：
1. 默认 legacy（`Sim.new()` 48×30/3 人、入口存在、legacy 下模式/区域按钮无效）；
2. 点击顶栏入口 → 6 区/144×60/500 人/500 房、镜头整图可见、6 区都在视野内；
3. 区域按钮 → r0 贴齐、1×、中心映射；悬停 tile 映射；点击居民选中；Esc；截图；
4. 滚轮放大到 1.5×且光标下世界坐标不变；滚回 1×；
5. 右键拖动平移（拖动手感）与大幅拖动钳制到 (1920,600)；`Home` 整图；
6. 小地图点击跳转（区域 4 中心）/选中所在区域/中心格校验；
7. 资源/群系/人口/势力模式切换 + 图例（群系 6 条；势力默认无主 6 区；`set_faction_region` 后 0.65s 内图例变成初始势力 1 区+无主 5 区）；地形模式回无叠加；存档不含 UI 状态；
8. 1× 区域视角下水域工具点击命中；2× 缩放+平移后点击命中；切回查看；
9. `F3` 区域 2（雾泽）镜头 (1920,0)；`G` 循环地图模式一周；截图；
10. 切回 legacy：48×30/3 人、镜头关闭、按钮无效、悬停为 legacy 坐标、点击居民仍可选中；截图；
11. 再进大世界：500 人/6 区、镜头/模式重置、区域归属重置。

截图（`captures/`，测试生成，已 gitignore）：`big-legacy-before.png`、`big-world-overview.png`、`big-world-region.png`、`big-world-mode-resources.png`、`big-world-mode-biome.png`、`big-world-mode-population.png`、`big-world-mode-faction.png`、`big-world-region2.png`、`big-legacy-after.png`。

Legacy 画面检查：`-- --capture --out=captures/capture_check` 正常生成三张 1440×900 预览；其中 `preview-day.png` 与根 `preview-day.png` 视觉一致，唯一差异是顶栏新增「大世界」入口按钮（`preview-night.png`/`preview-build.png` 正常出图，未逐像素比对；`capture_check/` 已清理，未覆盖根预览）。`test_ui.gd` 原有 126 项未修改断言全部通过。

## 7. 性能

`tests/bench_ui.gd`（窗口模式，1440×900，关闭 VSync；本机 NVIDIA GeForce RTX 4060 Laptop GPU / i7-12650H，Godot 4.7.2 `gl_compatibility`；`--frames=180`；sim 暂停=仅绘制，running=1× 运行）：

| 场景 | 模式 | mean ms | p95 ms | max ms | FPS |
| --- | --- | --- | --- | --- | --- |
| legacy 48×30 | paused | 7.91 | 8.98 | 9.65 | 126.4 |
| 大世界整图 1/3×（6 区/500 人） | paused | 10.07 | 11.18 | 12.97 | 99.3 |
| 大世界整图 1/3× | paused（重复） | 9.84 | 10.55 | 12.94 | 101.6 |
| 大世界整图 1/3× | running 1× | 10.34 | 12.03 | 17.26 | 96.7 |
| 大世界区域 1× | paused | 8.32 | 8.85 | 11.56 | 120.2 |
| 大世界区域 1.5× | paused | 7.38 | 7.91 | 10.09 | 135.6 |
| 资源模式（区域 1×） | paused | 8.64 | 9.88 | 12.68 | 115.7 |
| 人口模式（区域 1×） | paused | 8.48 | 9.21 | 11.19 | 118.0 |
| 群系模式（区域 1×） | paused | 8.44 | 9.01 | 11.14 | 118.4 |
| 大世界区域 1× | running 1× | 8.72 | 10.46 | 15.23 | 114.7 |
| legacy（切回后） | paused | 7.17 | 7.63 | 8.29 | 139.5 |

- 所有场景 ≥ 96 FPS，满足 60 FPS 目标；整图 LOD（`zoom < 0.6` 跳过逐格动态细节）把整图帧时间从约 20.6ms（48 FPS）降到约 10ms（99 FPS）。区域视角保持完整细节。
- 模拟基准未受影响：`bench_world --seconds=60 --population=500 --seed=20261229 --hz=5` 均值 1.53ms、p95 5.96ms、max 67.19ms、PASS（worldgen 447.9ms；sim 代码 0 改动）。
- 注：帧时间随机器/驱动/窗口大小变化；复现命令见 §11。bench_ui 关闭 vsync 测真实耗时；正常游戏开启 vsync 时由显示器刷新率封顶。

## 8. 范围/git 审查

- `git diff --stat`（代码提交 `3dec501`）：4 个文件，+1619/−207（`scripts/main.gd`、`scripts/ui/observer_ui.gd` 新增、`tests/test_ui_big.gd` 新增、`tests/bench_ui.gd` 新增）。
- 受保护路径：`scripts/sim/**`、`data/**`、`scenes/**`、`project.godot`、`assets/**`、根 `preview-*.png` 均无改动；旧测试 `tests/test_ui.gd`、`test_sim.gd` 等无改动。
- 旧断言未改；无 `sandbox_permissions` 请求；自己启动的 Godot 进程均已退出；临时文件/`captures/capture_check` 已清理；未覆盖根预览；未改 P0 文档 00–14。
- `git diff --check` 通过；`main.gd` 保持 LF 行尾（注意不要用 Windows `Set-Content` 直接回写造成整文件 CRLF）。
- 分支：`p1/observer` 从 `p0/data` HEAD 建；未合并 `main`/P0 tag；未建 tag（验收由审核会话/Lead 决定）。

## 9. 设计决策、风险与开放问题

- **决策**：镜头离散缩放档位（锚点保持）；整图 LOD 阈值 0.6×；世界层裁剪用子节点（Control `clip_contents` 只裁剪子节点，因此绘制经 `_draw_ci` 目标画布执行）；区域标签/图例固定屏幕字号；资源/群系/势力模式淡化建筑/居民（alpha 0.42）；小地图点击同时选中所在区域；顶栏入口按钮占 (912,87,104,32)（legacy 画面唯一改动）。
- **风险/限制**：
  - 整图 LOD 不显示浆果/矿点/灌木细节（资源模式可见）；如需整图资源细节可改为烘焙第二纹理（会增加内存/重建成本）。
  - 地图模式目前只覆盖 P0 数据；生态/职业/家庭等需 Eco/Pop 数据接入；势力模式按区域归属着色（P0 没有 per-tile 影响/边界数据）。
  - 500 人夹具下区域人口是当前 fixture（84/84/83/83/83/83）；H3 需接入更多个体/职业字段。
  - 悬停/选择在极低缩放下对 7×13 px 居民的点击依赖 tile+邻近判定，未见错误但小目标更难精确点击；后续可考虑缩放下放大点击容差。
  - UI 基准依赖本机 GPU/驱动；审核复跑可能波动。
  - 大世界入口按钮是 legacy 顶栏的可见新增（接受，因为 H1 要求玩家可见入口）；根 `preview-*.png` 未更新（按 brief 需 Lead 同意后由指定角色生成）。
- **接口请求**：见 §5（H3/A7/Eco/Pop 后续数据只读接口）；当前无阻塞。

## 10. 交接与后续

- **R1 审核**：H1/H2 已通过 R1（2026-12-30）；审核记录与证据见 [docs/16](16-p1-observer-review.md)；阶段检查点 tag `p1-observer-r1`（不是最终 `p1` tag）。
- **H3（未开始）**：可接 F1 `faction_stats/settlement_stats/region_owner`；个体生命史/需求/工作/家庭、区域生态账本、因果提示需 Eco/Pop/后续只读数据；面板可复用大世界右侧 `观察台`（当前仍显示 legacy 选中信息）与区域标签。
- **A7（未开始）**：现有 `Space`/速度/`N` 拨动、`F2` 世界切换可作基础；单步/系统开关/状态导出/队列查看需要只读查询与调试 UI，需确认是否新增 sim 只读门面。
- **J1（未开始）**：三族/新群系/动物/必要建筑最小视觉；当前 H1 使用现有房屋/仓库/知识塔/矿场/居民像素（人类红）；三族颜色已在 `data/races.json`，`ObserverUI.faction_color` 已可读。
- **Eco/Pop 集成**：地图模式扩展用 `register_mode()`；如需新的只读 getter（生态/职业/家庭/因果），请写入 P1 契约并由 P1-Integration 协调，不静默改 sim。
- **提交/分支**：`p1/observer`，代码 `3dec501`；待本报告提交后为该分支 HEAD。

## 11. 复现命令

```powershell
$env:APPDATA='D:\creative\tmp\godot_appdata'
$g='D:\liu\godot\Godot_v4.7.2-stable_win64_console.exe'
# headless 回归
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_sim.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_core.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_world.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_faction.gd'
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_data.gd'
# UI（窗口模式）
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_ui.gd' --quit-after 12000
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/test_ui_big.gd' --quit-after 30000
# 性能
& $g --headless --path 'D:\creative\micro-genesis-godot' --script 'res://tests/bench_world.gd' -- --seconds=60 --population=500 --seed=20261229 --hz=5
& $g --path 'D:\creative\micro-genesis-godot' --script 'res://tests/bench_ui.gd' --quit-after 90000 -- --frames=180 --seed=20261229
```

手动体验：启动游戏 → 顶栏 `大世界`（或 `F2`）→ 整图 6 区/500 人；右键拖动/滚轮缩放；点底部区域按钮或 `F1`–`F6` 进入区域；点小地图跳转；底部切地图模式（`G` 循环）；再点顶栏 `小世界` 返回 legacy。

## 12. 评审

- **审核会话 R1（2026-12-30）**：**通过（PASS）**。H1/H2 验收通过：811/0（760 回归 + 51 新测试）、独立探针 20/20、UI 渲染 ≥ 91.9 FPS、`bench_world` PASS（mean 1.4952ms）、范围干净、UI 只读/不入档。详见 [P1-Observer R1 审核记录](16-p1-observer-review.md)。
- **阶段 tag**：`p1-observer-r1`（最终审核/状态提交；不是最终 `p1` tag；`p1` 待 R3）。
- **遗留**：R1-N1 `.uid`、R1-N2 报告措辞、R1-N3 世界切换无确认、R1-N4 测试覆盖、R1-N5 死代码/扩展防呆（均 Minor/Non-blocking，见 docs/16 §3）。
