# J1 最小资产集（P1-Observer）

由 `tools/_j1_assets.py` 生成：Python(Pillow) 画出透明背景帧 PNG → Aseprite CLI 转为 `.aseprite` 源文件 → Aseprite CLI 导出横向图集 `_sheet.png` + `_sheet.json`（`--format json-array --sheet-type horizontal`）。不覆盖任何 v1 既有资产/预览；运行时由 `scripts/main.gd` 的 `_load_j1_assets()` 用 `Image.load_from_file` 直接读取 `_sheet.png`（缺文件时回退旧绘制，不崩溃）。

重新生成（需要 `C:\Program Files\Aseprite\Aseprite.exe` 与 Python+Pillow）：

```powershell
python D:\creative\micro-genesis-godot\tools\_j1_assets.py
```

每个精灵包含 `<name>.aseprite`、`<name>_sheet.png`、`<name>_sheet.json` 三个文件。

| 目录 | 名称 | 尺寸 | 用途 |
| --- | --- | --- | --- |
| `races/` | `human` / `fairy` / `orc` | 12×16 | 三族小人（红 #d64b3f / 紫 #8e5ad6 / 绿 #4b9c4b）；大世界地图上的居民与 H3 个体页头像 |
| `biomes/` | `lake` / `alpine` / `wetland` / `hills` / `forest` / `grassland` | 20×20 | 新群系装饰贴花（稀疏、半透明），烘焙进大世界地形底图；legacy 无 `biome_map` 不叠加 |
| `animals/` | `fish` | 12×8 | 鱼群最小图标（区域级鱼数量的示意位置，非个体坐标） |
| `animals/` | `sheep` | 14×12 | 羊/牲畜最小图标（区域级羊数量的示意位置，非个体坐标） |
| `jobs/` | `woodcutter` / `carpenter` / `toolmaker` / `fisher` / `hunter` / `herder` / `cook` / `scholar` / `forager` | 12×12 | 职业徽记：大世界区域视角门廊工作点的可视工坊标记（户主职业）；H3 职业/岗位面板与 H2 职业模式图例配色对应 |

说明：P1 没有新增 3×3 工坊建筑（见 docs/22 P-R2-1），工艺/炊事/学者/渔猎牧以户门廊为工作点；J1 用门廊上的职业徽记表达“可见工坊”，不改模拟（工坊只是表现层）。
