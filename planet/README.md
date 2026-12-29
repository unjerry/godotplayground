# 可挖建的星球

在 Godot 4.7 工程中双击 `res://planet/preview.tscn`，按 **F6** 试玩。F5 仍然启动原来的农场。

- 鼠标指向一格，浅黄色边框标出命中的面。左键在它外侧贴一块，右键挖掉当前块。瞄准侧壁或洞顶也能搭建。
- 拖动旋转，滚轮缩放。数字 1、2、3、4 分别选草地、土层、岩石、铜矿。
- 按住 C 临时隐藏外壳，松开恢复。此时只能查看。
- 按 0 清空外壳，直接在星核上搭第一块。按 R 恢复预览的初始地形。这两个操作都会丢弃当前的挖建改动。

**试试打隧道。** 按 0，在星核中间的一格上向外叠三块，转动镜头看到侧壁，右键挖掉中间一块。最外面那块仍然存在。再点它朝向星核的底面，就能补回中间那块。

## 在编辑器中复用

把 `res://planet/planet.tscn` 拖进任意 3D 场景。镜头、灯光、鼠标操作和界面都在 `preview.tscn`，复用星球时由宿主场景提供。单独编辑星球时可用滚轮拉远视角，点 Shell 旁的小眼睛查看星核。

```text
Planet                 根节点，选中后在 Inspector 改参数
├── Core               不可挖掘的菱形十二面体
└── Shell
    ├── XpYp           法向 (+1, +1, 0) 对应的整个分区
    ├── XpYn
    └── …              共 12 个可分别查看的 MeshInstance3D
```

| Inspector 属性 | 效果 |
| --- | --- |
| Subdivisions | 每面 N × N 格。默认 N = 8，一层共 768 格 |
| Core Inradius | 星心到星核面的垂直距离 |
| Voxel Volume | 每格局部体积，默认 0.65 m³ |
| Initial Layers | 初始层数。0 表示裸核，后续可向外继续叠加 |
| Terraces | 启用梯田起伏。组件默认关闭，试玩场景开启 |
| Terrain Material | 点开 Shader Parameters 调整材质颜色和网格线宽 |

前五项修改后会重新生成地形。材质可单独调色。移动、缩放、旋转请操作 Planet 根节点，保留分区名称和局部变换。几何由 `@tool` 生成，保存场景只保留节点和参数。试玩中的修改仅在内存中存在。

## 用脚本操作

下面的示例可放在宿主 Node3D 上，假设其下已经挂了一个名为 Planet 的实例。

```gdscript
const Fabric = preload("res://planet/planet.gd")
@onready var planet: Fabric = $Planet

func _ready() -> void:
    planet.initial_layers = 0
    var core := Vector4i(0, 3, 3, -1) # 面号、i、j、径向层，从 0 开始，-1 是星核
    planet.place(core, Fabric.Lattice.OUT, Fabric.Block.STONE)
    var first := planet.grid.neighbor(core, Fabric.Lattice.OUT)
    print(planet.block_at(first))
    print(planet.dig(first)) # 返回取下的材料，挖不到则返回 AIR
```

- `planet.pick(origin, direction)` 接收世界空间射线，未命中返回空字典。命中时返回 `cell`、`side`、`adjacent` 和世界坐标 `point`。相机示例见 [preview.gd](preview.gd)。
- `planet.place(cell, side, kind)` 只填邻接空位。`planet.set_block(cell, kind)` 可直接编辑指定位置，包括悬空格。两者都拒绝修改星核。单次有效修改会发出 `block_changed(cell, before, after)`。
- `planet.grid.neighbor(cell, side)` 自动跨棱。侧面 0、1、2、3 依次朝向 −j、+i、+j、−i，另有 OUT 和 INWARD。`planet.grid.quad(cell, side)` 返回局部坐标的四角。

## 几何与验证

[lattice.gd](lattice.gd) 用共享的整数边连接 12 个面。外壳是星核的等比放大，保留棱角。内切半径为 r 的菱形十二面体体积为 4√2 r³。令每层体积增加 12 N² V，就得到

```text
r(k) = (r(0)^3 + 3 N² V k / √2)^(1/3)
```

同一面均匀细分，各格底面积相同且到星心的垂距相同，所以每格体积都是 V。越往外越薄。外壳每个分区仅绘制邻接空气的面，星核始终是 24 个三角形。一次编辑只重建本区及必要的跨棱邻区。

当前组件使用三角网格拾取，未附带角色物理碰撞、重力、掉落物、背包或存档。大规模批量改地形时需要另做批处理。

在工程根目录运行以下命令测试几何、挖建和预览交互。

```sh
godot --headless --path . --script res://tests/planet_smoke.gd
```
