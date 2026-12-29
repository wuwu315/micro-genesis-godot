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
