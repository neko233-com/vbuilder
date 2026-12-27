# 运行时交付：动态 LOD、材质映射与资产清单

`RuntimeDelivery` 提供交付端的运行时选择/映射数据：

- **动态 LOD**（`vbuilder.runtime.lod/1`）：`select_lod(group, camera_distance, screen_fraction, current)` 按距离/屏幕占比阈值选层，支持每层滞回避免边界抖动，输出 `level`、`base_level`、`switched`、`hysteresis_applied` 与原因；`validate_lod_group` 与 `lod_cost` 校验并汇总面数/顶点/字节估算。
- **运行时材质**（`vbuilder.runtime.material/1`）：`compile_material(material, target)` 面向 unity/ue5/godot/blackengine 映射 PBR 贴图槽与参数、卡通色阶/描边/脸部阴影/发丝高光、透明模式（opaque/cutout/blend）、双面与色彩空间；缺失贴图或目标不支持项返回降级与损失列表。
- **资产清单**（`vbuilder.runtime.asset/1`）：`assemble(asset)` 汇总 LOD 组、碰撞代理引用、材质、动作片段（fps/根运动标记）、预算与目标引擎，并校验交叉引用。
- **格式损失**：`format_losses(source)` 按静态/蒙皮/动作/表情/贴图列出保留与丢失项，不因扩展名存在而夸大支持。

`tests/runtime_delivery.test.wang` 覆盖选层与滞回、校验错误、各引擎材质映射、缺失贴图降级、透明/双面与清单组装。


## 可编辑 LOD 组与预览（VB-184 / P02）

`RuntimeDelivery` 在只读校验/选层之外提供无 I/O 的编辑与采样预览：

- `edit_lod_group(group, edits)`（`vbuilder.runtime.lod.edit/1`）：`edits` 为 1..256 条 `{level, id?, mesh?, triangles?, distance?, screen_coverage?, hysteresis?}`；每条必须指明 `level` 和至少一个待改字段。返回修改后的候选 `group`、`changes`（逐字段 before/after）与完整 `validation`。候选不合法时 `ok=false, code="E_LOD_GROUP"`，原始输入不被修改；编辑请求本身非法时 `E_LOD_EDIT`。可调网格、切换距离、屏幕占比与面数预算，结构仍须满足 `vbuilder.runtime.lod/1` 严格递减/递增链规则。
- `preview_lod(group, samples, initial)`（`vbuilder.runtime.lod.preview/1`）：按顺序对 1..256 个 `{distance, screen_coverage}` 采样调用 `select_lod`，携带上一层状态体现滞回；输出 `frames`、`switches`、`final_level/final_id/final_mesh` 与各层出现次数 `histogram`。非法组返回 `E_LOD_GROUP`，非法采样/初始层返回 `E_LOD_INPUT`。

## 分骨碰撞体、挂接与姿态查询（VB-185）

`bone_colliders(rig, options)`（`vbuilder.runtime.collision.bones/1`）从骨架 JSON（`bones:[{name,parent?,head:[x,y,z],tail:[x,y,z]}]`，1..256 骨，检测重复、未知父骨和父子环）按骨生成独立碰撞体：

- `options.type`：`capsule`（默认，头尾骨段+半径圆帽）、`box`（局部 Z 沿骨方向的定向盒）、`hull`（该定向盒 8 顶点/6 平面的凸包）或 `aabb`（骨段加半径的静止空间轴对齐盒）。
- `options.radius`（可选全局正值）否则 `max(0.001, bone_length * radius_ratio)`（`radius_ratio` 默认 `0.15`），再加 `padding`（默认 0）。`bones` 可筛选骨名，`render_meshes` 用来确保生成网格名不撞渲染网格（冲突时追加 `_c`）。
- 每个碰撞体记录 `id`、`type`、独立 `mesh`（默认 `collision_bone_<bone>`）、`bone`、`separate_from_render:true`、`rest_space:"model"`、解析形状 `shape`、挂接信息 `attachment`（父骨、rest extents、`local_center`/`local_basis`）与 `rest_bounds`。不会改写或混入任何渲染 LOD 网格；可直接作为清单 `collision_proxies` 条目（`assemble` 接受 `shape/attachment/rest_bounds/rest_space/separate_from_render` 字段及 `aabb` 类型，并继续拒绝碰撞网格与渲染网格同名）。
- `pose_bone_colliders(source, matrices)`（`vbuilder.runtime.collision.posed/1`）：`matrices` 为骨名到刚体列主序 4x4（与 rig/glTF 相同布局，rest model → posed model）的映射；缺少骨矩阵或非刚体矩阵（含缩放/剪切）返回 `E_COLLISION`。胶囊/盒/凸包随骨旋转平移；AABB 取变换后 8 角的轴对齐包络；输出每种形状的 posed 几何与 `min/max`。
- `query_bone_colliders(posed, point)`（`vbuilder.runtime.collision.query/1`）：对 box/aabb/capsule/hull 做解析包含测试，返回所有命中（含 `signed_distance`、`penetration`）。
- `collider_pairs(posed)`（`vbuilder.runtime.collision.pairs/1`）：姿态后 AABB 宽阶段重叠对。**边界**：这是确定性的重叠/查询辅助，不是物理引擎，不产生接触流形或摩擦/连续碰撞检测；hull 仅为骨盒凸包，不是任意源网格的凸包简化。

## 测试

`tests/delivery_runtime_advanced.test.wang` 覆盖屏幕误差 LOD 与区域保护、LOD 组编辑/预览、分骨碰撞生成/姿态查询/清单隔离，以及 AssetBudget/贴图蒙皮形态动画一体化回读；`tests/runtime_delivery.test.wang` 保持原选层、滞回、材质与清单测试。
