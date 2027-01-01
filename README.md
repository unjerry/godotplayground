# godot47playground · 风车谷

**星球农场「芽屿」** 已接入 384 层星球。打开 [planet_farm/play.tscn](planet_farm/play.tscn) 按 **F6**，落地后按 **B** 买种。参见[首单、移栽、杂交和存档测试](planet_farm/README.md)。按 **F5** 仍运行下面的平面农场。

在 Godot 4.7 工程中按 **F5** 启动 `farm/farm.tscn`。新农场的运行依赖都放在 `farm/` 下，直接检出就能玩，不需要解压 `assets/`。旧的货架、药水和图书馆场景保留在原处，原先缺失的图书馆场景仍要单独补齐。

## 第一笔订单

1. 左键点击金色麦田、红番茄或其他成熟作物。收成进料仓后自动加工、售出。首单交付任意 3 件产品，奖励 25 枚金币。
2. 按 1 到 4 选免费种子，在空地上按住左键拖动播种。松开后再拖一遍浇水。每次拖动保持起手时的操作。浇一次水可以长到成熟。
3. 按 5 在空地安装喷灌器，覆盖周围 3×3 格。按 6 安装收割机，负责 5×5 格内的收割和补种。两者范围重合的田可以持续生产。右键回收设备，全额返还。
4. 按 B 或点击工坊查看料仓、升级速度和售价，或花 135 枚金币开垦南面的 16 格土地。32 格起步，扩至 48 格。料仓容量 64，满仓时保留田里的熟果。
5. 第一条加工线已经铺好。每件产品经过传送带和加工机后自动销售。当前版本可以放置田间设备，调整传送带布局请打开 `farm/line.tscn`。加工节拍由游戏逻辑控制。

| 种子 | 浇水后成熟时间 | 成品 | 初始售价 |
| --- | --- | --- | --- |
| 1 土豆 | 14 秒 | 薯片 | 5 |
| 2 西红柿 | 24 秒 | 番茄酱 | 10 |
| 3 小麦 | 19 秒 | 面粉 | 7 |
| 4 水稻 | 32 秒 | 精米 | 15 |

## 操作和存档

- WASD 移动，Tab 在俯瞰和第一人称之间切换。俯瞰时滚轮缩放，Q/E 旋转，空格复位。行走时鼠标转向，瞄准地块操作，滚轮换工具，空格跳跃。
- Esc 或 F1 打开操作指南并暂停。B 打开或关闭工坊，订单会随生产自动结算。
- Ctrl+S 手动存档。有变动时每 5 秒自动保存，暂停、失焦、正常退出前也会保存。存档位于 `user://windmill_farm_v1.json`，上一次有效存档保存在同目录的 `.bak` 文件中。在 Godot 的项目菜单里可以打开用户数据文件夹。

## 模型、网格和测试

- `farm/crops.gd` 和 `farm/geometry.gd` 生成低多边形作物与设备。`farm/valley.gd` 负责地貌和建筑。农田与风车在运行时生成，编辑器中可单独编辑 `farm/line.tscn` 的工业 GridMap。
- `farm/works.tres` 是版本库中独立的 MeshLibrary，含六种工业部件和碰撞。来源为项目的 `factormeshlib.tscn` 和 [Kenney Factory Kit 3.0](https://kenney.nl/assets/factory-kit)（CC0）。调色板已烘焙进顶点色。加工线使用局部 1 米网格，节点统一缩放 1.25 倍。
- 在项目根目录执行 `godot --path . --script res://farm/tools/bake_crops.gd` 导出带预览的可复用 `farm/harvest.tres`。GridMap 建议 X/Z 格宽 1.52，关闭 Y 轴居中。作物可以穿过，两件设备带碰撞。仅在需要手绘地图时生成。
- 若要重新烘焙工业库，先将 `assets/kenney_factory-kit_3.0.zip` 解压到同名目录，在编辑器里完成资源导入，然后执行 `godot --headless --path . --script res://farm/tools/bake_works.gd`。此操作会重建 `farm/works.tres`。手工编辑的场景、库和脚本请保存在受 Git 跟踪的目录中。
- 在项目根目录执行 `godot --headless --path . --script res://tests/farm_smoke.gd` 检查生长、出货、覆盖、存档、镜头和点击。测试使用独立临时存档。

## Legacy bottle sorting playground

Run `gameplay.tscn` with F6 after restoring its external dependencies.

- WASD: walk; Space: jump; mouse: look
- E: pick up one loose bottle or a bottle from the targeted shelf slot
- Mouse wheel or keys 1-8: select one of up to 8 carried bottles
- Left click: store the selected bottle in a shelf slot; otherwise throw a RigidBody3D bottle
- Esc: release mouse; left click to recapture; F10: quit

The bottom-left list shows the carried bottles. A green transparent bottle marks
a valid shelf slot; red means the targeted shelf column is full.

Four standalone shelf scenes use `GridMap`; loose bottles use `RigidBody3D`.
Each bottle type is the same MeshLibrary ID in both representations.
Each shelf now has a `ShelfStorage` root script with editable `min_cell`
and `max_cell` Vector3i properties in the Inspector. The bounds include both
endpoints. The initial values match the existing authored bottle coordinates.
To expand or shrink any shelf, select that shelf's root node and edit the
X/Y/Z values. The numbers are local GridMap cell indices, not meter offsets.

Shelf aiming now uses virtual HORIZONTAL shelf-board planes, one per
permitted Y layer. Along the camera ray we choose the NEAREST board-plane
intersection whose X/Z lies within the shelf's exported cell bounds. Only
then do we convert the same intersection into X/Z cell indices. Unlike
per-bottle vertical targeting, the camera cannot aim through an upper shelf
board and select a lower shelf cell beneath it.

`cell_center_y = false` means each board-plane Y is the exact bottom
position of its bottles; no half-cell centering is added. Selection only
occurs when the ray intersects a board within the allowed X/Z area. When
looking horizontally, or toward shelf furniture outside those areas, no
slot is selected. No separate plank collider is needed for virtual board
targeting, though physical collisions remain a separate future task.

If the physics ray hits shelf furniture but no selectable slot, LMB does
not accidentally throw the carried bottle.

The highlight is now a flat outline on the selected bottle's base plane.
The highlighted grid cell is the exact cell used by both E and LMB.
Occupied: E picks up that item; empty: LMB stores the carried item. No
automatic search through other rows or Y levels is performed.

`node_3d.tscn` and the existing original shelf scenes remain as editing/test
sandboxes. Models in `assets/` are stored as ZIP files; extract them locally
as in the original project if imported GLB files are missing.

Only the four shelves contain GridMaps. No ground GridMap is used. Loose
bottles and thrown bottles are always RigidBody3D instances. Hidden duplicate
shelves were removed from the showcase to avoid invisible collision blockers.
