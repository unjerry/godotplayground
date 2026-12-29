# 分段等比的体素星球

在 Godot 里打开 [first_person.tscn](first_person.tscn)，按 **F6**。角色会从地表上方 3 米处落下。低头对准脚下的草地，按右键挖掉一块，落到土层后按空格跳起，接近最高点时按左键补回脚下的地块。按 **G** 可以从外面观察同一颗星球，挖建结果保留。F5 仍运行农场。

| 第一人称操作 | 效果 |
| --- | --- |
| 鼠标、WASD、Shift、空格 | 转动视角、移动、按住跑、跳跃 |
| 左键 / 右键 | 向命中面外搭一块 / 挖掉当前块。无法挖坏星核或把块放进角色身体 |
| 1 到 4 | 草地、土层、岩石、铜矿 |
| R | 回到初始方向上空重新降落，保留挖建结果 |
| Esc / 单击 | 释放 / 重新捕获鼠标。重新捕获的那次点击不会挖建 |

## 在 Inspector 调星球

在第一人称场景中选 **Sector → Planet**。修改生成参数会重新生成地形，**Initial Size** 显示初始外半径、总层数和每片方锥最外层的网格尺寸。拖动滑块时会等你停下再重建。保持星球节点缩放为 1，直接调半径和地块尺寸。

| 参数 | 默认值 | 影响 |
| --- | --- | --- |
| Core Radius | 10 m | 不可破坏的星核半径 |
| Band Width | 5 m | 一个同质区间的径向宽度 |
| Layers Per Band | 3 | 每个完整区间等比划分的层数。调大后径向厚度变小 |
| Cell Size | 1.8 m | 每个区间起点的目标切向边长。调小后格子变密 |
| Initial Bands | 8 | 初始填满的整个区间数。搭建仍可越过初始外半径 |
| Extra Layers | 0 | 再填最外区间的前几层，上限为每区间层数减一 |
| Full Sphere | 第一人称开启 | 单片方锥或六片整球。第一人称自动使用整球 |
| Collision Enabled | 组件默认关闭 | 运行时按地形三角形生成碰撞。进入第一人称自动开启 |

默认外半径为 **10 + 8 × 5 = 50 m**，共 24 层，最外层每面 36 × 36 格。只把 Initial Bands 从 8 调到 10，半径就变成 60 m。想在同一颗 50 m 的球上试更薄的层，可以保持 Extra Layers 为 0，把 Layers Per Band 从 3 调到 4，这时有 32 层。整球的生成时间和内存开销随总格数增加，建议先在单片方锥试密度。

在 **Sector → View** 中，Visible Layers 为 −1 时显示全部，0 仅显示星核，正整数从内向外显示指定层数。它只影响显示和拾取，第一人称进入时恢复全部。展开 Terrain Material 的 Shader Parameters 可调草地、土层、岩石、铜矿、星核颜色和网格线宽。

## 在 Inspector 调角色

选中同一场景里的 **Walker**。第一人称相机在角色的 Eyes 节点下。

| 分组 | 可调内容 |
| --- | --- |
| Spawn | Spawn Direction 为星球局部方向，自动对齐格心。设为 (0, −1, 0) 可从南半球开始。Drop Height 为降落高度，Spawn Yaw 和 Look Down 调节初始朝向和俯角 |
| Body | Body Height、Body Radius 和 Eye Height 默认分别为 1.8、0.34 和 1.62 m。胶囊直径和视点高度受身高约束 |
| Movement | Gravity 为恒定向心加速度，默认 9.8 m/s²。Walk Speed、Sprint Speed 为 5 和 9 m/s。Jump Height 为 2.4 m，起跳速度按 √(2gh) 计算。地面和空中的加速度可分别调节 |
| View | Mouse Sensitivity、Field Of View、Pitch Limit、Reach 分别调节鼠标灵敏度、垂直视场角、俯仰上限和挖建距离 |

[walker.gd](walker.gd) 使用 CharacterBody3D 和胶囊体。每个物理帧根据角色与星心的位置更新上方向，沿切平面移动，重力指向球心。角色朝向随局部切平面旋转，跨过球底和面边界仍能继续前进。只有初次进入、手动重新降落和整颗星球重新生成时重设落点。行走、跳跃和落地由 move_and_slide 与实际地形碰撞求解。

## 俯瞰和查看错层

打开 [preview.tscn](preview.tscn) 按 **F6**，默认看到沿 +Z 伸出的一片方锥。**Tab** 切换方锥和整球，两个实例各自保留挖建结果。**G** 进入整球第一人称。根节点的 Start On Surface 和 Orbit 分组可调启动模式、初始角度、缩放和操作灵敏度。

| 俯瞰操作 | 效果 |
| --- | --- |
| 拖动 / 滚轮 / F | 旋转 / 缩放 / 按当前外径重新取景 |
| 左键 / 右键 / 1 到 4 | 搭建 / 挖掘 / 选材料。可以从侧墙搭建，也可以从洞顶向内补块 |
| PgDn / PgUp | 隐藏最外一层 / 逐层显示。搭建不能越过显示上限 |
| 按住 C | 临时放大查看星核，松开恢复，查看期间禁止挖建 |
| 0 / R | 清空当前外壳 / 恢复初始地形。两者都会丢弃当前实例的挖建改动 |

想看错层，先按 0，再从裸核往外连续搭 3 层。默认第 1 至 3 层每片都是 8 × 8 格，第 4 层换成 12 × 12。把鼠标在第 3 层同一块顶面上移动，金框标出命中面，青框标出下一块将占的位置。

## 坐标与接缝

[grid.gd](grid.gd) 使用 `Vector4i(face, i, j, k)`。面序为 +Z、+X、−Z、−X、+Y、−Y。i、j 和层号 k 从 0 开始，星核表面记作 −1。试玩界面将第 0 层显示为 L1。

每片方锥占 2π/3 球面度。区间起点为 a，宽度为 W，区间内分 M 层，第 j 个边界的半径和每面的分辨率为

```text
a = core_radius + floor(k / M) × W
r_j = a × ((a + W) / a)^(j / M)     (j = 0, …, M)
N = max(1, round(√(2π/3) × a / cell_size))
```

同一区间里相邻层的半径之比恒定，径向厚度和切向边长一起按比例增大，格子沿用相同的 i、j。切向边长是平均目标，靠近棱角仍有形变。区间接缝处按命中点反投影回同一面的参数坐标，再按新分辨率定位。

[layer.gd](layer.gd) 只剔除同层相邻格之间的侧墙。两层交界处保留双方的径向面，使用两套格线的并集分割三角形，接缝顶点重合。使用自定义材质时应保留背面剔除。单次挖建只重建所在层的当前分区及必要的跨棱邻区，并同步替换对应的静态碰撞。

## 单独复用

把整个 `cubed_sphere/` 复制到另一工程的 res:// 下。将 [sector.tscn](sector.tscn) 或 [planet.tscn](planet.tscn) 拖到任意 3D 场景。星心位于局部原点，星核在 Core 下，各层网格在 Layers 下。编辑器中也能看到几何，保存时只写节点和参数。第一人称试玩场景自带相机、灯光和输入，无需改动工程的 Input Map。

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

- `pick` 支持第三个可选参数 reach 限制距离。未命中返回空字典，命中返回 cell、side、adjacent 和世界坐标 point。单片边界外没有相邻格。
- `block_at(cell)` 查询材料，`dig(cell)` 返回挖出的材料，失败返回 AIR。
- `set_block(cell, kind)` 供脚本直接修改指定格，允许悬空，不允许改星核。单次修改成功会发出 `block_changed(cell, before, after)`。
- `reset()` 重新生成初始地形。试玩改动只保存在内存中。

可在工程根目录运行几何和角色测试。

```sh
godot --headless --path . --script res://tests/cubed_sphere_smoke.gd
godot --headless --path . --fixed-fps 60 --script res://tests/cubed_walk_smoke.gd
```
