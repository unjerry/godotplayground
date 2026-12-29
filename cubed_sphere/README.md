# 可挖建的方锥与球面

打开 [preview.tscn](preview.tscn)，按 **F6**。默认看到沿 +Z 伸出的一片方锥，按 **Tab** 切换到完整星球。这两个实例各自保留挖建结果。F5 仍运行农场。

**试试错层搭建。** 按 0 从裸核开始，左键搭一格。把鼠标在这块地的顶面慢慢移动。金框标出命中面，青框标出跨层后将放置的地块。顶面仍在同一个金框里时，青框可能跳到另一格。顶部显示两层的分辨率和坐标。

| 操作 | 效果 |
| --- | --- |
| 左键 / 右键 | 在命中面外搭一块 / 挖掉当前块。可以从侧墙搭建，也可以从洞顶向内补块 |
| 拖动 / 滚轮 / F | 旋转 / 缩放 / 按当前外径重新取景 |
| 1 到 4 | 草地、土层、岩石、铜矿 |
| PgDn / PgUp | 隐藏最外一层 / 逐层显示。隐藏的地块不参与拾取，搭建不能越过显示上限 |
| 按住 C | 临时查看不可破坏的星核，松开恢复，查看期间禁止挖建 |
| 0 / R | 清空当前外壳 / 恢复初始地形。两者都会丢弃当前实例的挖建改动 |

## 复用与调参

把 [sector.tscn](sector.tscn) 或 [planet.tscn](planet.tscn) 拖到任意 3D 场景。两者共用一套实现，只有整球允许跨面连接。相机、灯光和输入仅在试玩台中。整个 `cubed_sphere/` 目录可以独立使用。

选中根节点，在 Inspector 调节参数。星心位于局部原点，星核在 Core 下，运行时各层网格在 Layers 下。编辑器里也会生成几何。保存时只写节点和参数。

| 参数 | 作用 |
| --- | --- |
| Full Sphere | 单片或整球 |
| Core Radius | 不可破坏的球形星核半径，默认 20 |
| Cell Size | 径向厚度和目标地块边长，默认 1.8 |
| Initial Layers | 初始填充层数，默认 5，后续可在外侧继续搭建 |
| Visible Layers | -1 全部显示，0 仅显示星核，正整数从内向外显示指定层数 |
| Terrain Material | 点开 Shader Parameters 调整颜色和网格线宽 |

前四项变动会重置数据。想单独查看一层的表面，只需调 Visible Layers。使用自定义材质时应保留背面剔除，避免重叠的内外表面同时可见。

## 坐标与接缝

[grid.gd](grid.gd) 使用 `Vector4i(face, i, j, k)`。面序为 +Z、+X、−Z、−X、+Y、−Y。i、j 和层号 k 从 0 开始，星核表面记作 −1。试玩界面将第 0 层显示为 L1。

每个分区占 2π/3 球面度。在第 k 层内边界，按目标面积选择最接近的整数分辨率。

```text
r(k) = core_radius + k × cell_size
N(k) = max(1, round(√(2π/3) × r(k) / cell_size))
```

默认五层每面依次为 16²、18²、19²、20²、22² 格。每面采用等角映射。尺寸是平均目标，靠近棱角仍有形变。不同层的 i、j 不能直接沿用。径向搭建把命中点反投影回同一面的参数坐标，再按目标层分辨率定位。

[layer.gd](layer.gd) 只剔除同层相邻格之间的侧墙。两层交界处保留双方的径向面，使用两套格线的并集分割三角形，接缝顶点重合。分割只影响渲染和拾取，地块仍是原来的一个格。单次挖建只重建所在层的当前分区，必要时更新跨棱邻区。

## 宿主脚本

以下示例假定宿主 Node3D 下有名为 Sector 的实例。把普通场景挂在星球根节点下时，用 `grid.surface_transform(cell)` 作为它的局部变换。原点位于地块上表面的理论球面中心，局部 Y 轴朝外，三个轴为单位长度。大型建筑的地基贴合和占地检查由宿主处理。

```gdscript
const Fabric = preload("res://cubed_sphere/sector.gd")
@onready var sector: Fabric = $Sector

func build_at(camera: Camera3D, mouse: Vector2) -> void:
    var hit := sector.pick(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
    if sector.place(hit, Fabric.Block.STONE):
        var anchor := sector.grid.surface_transform(hit.adjacent)
        print("新地块的世界坐标 ", sector.to_global(anchor.origin))
```

- `pick` 未命中返回空字典，命中返回 cell、side、adjacent 和世界坐标 point。单片边界外没有相邻格。
- `block_at(cell)` 查询材料，`dig(cell)` 返回挖出的材料，失败返回 AIR。
- `set_block(cell, kind)` 供脚本直接修改指定格，允许悬空，不允许改星核。单次修改成功会发出 `block_changed(cell, before, after)`。
- `reset()` 重新生成初始地形。试玩改动只保存在内存中。

当前保留层间表面，深层大球的三角形数量会随总格数增加。组件只提供网格拾取，未包含角色碰撞、重力、存档或工厂系统。

在工程根目录运行以下测试。

```sh
godot --headless --path . --script res://tests/cubed_sphere_smoke.gd
```
