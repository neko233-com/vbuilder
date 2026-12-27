# 骨骼动画 FBX 交换（FBX 7.4 ASCII 子集）

`anim bake model.vbuilder --anim <clip> -o out.fbx` 与 `timeline bake <take> [--model scene] -o out.fbx`
现在可写出带骨骼层级、绑定姿势、蒙皮簇与一段线性烘焙动作曲线的 FBX 7.4 ASCII 文件；
`FbxSkel` 不依赖外部编译器或 DCC。每个 FBX 只包含一个编译后的动作片段。

`FbxSkel.wang` 公开：

- `export_error(rig, meshes, skins, take)`：检查骨数/网格数/顶点与三角形总量/权重/曲线与关键帧上限、裁剪与名称长度，返回空串或原因。
- `export_ascii(rig, meshes, skins, take)`：确定性写出 FBX 7.4.0 文本，内部 Z-up 转 FBX Y-up `(x, z, -y)`；包含 `Objects`（LimbNode、Geometry、Model、Deformer/Cluster、Pose/BindPose、Material、AnimationStack/Layer/CurveNode/Curve）、`Connections`、`Takes`，保留 UV、材质因子、骨架父子、蒙皮权重（规范化为 ≤4 影响）与逐帧 Lcl Translation/Rotation 曲线。fps/loop 作为自定义 AnimationStack 属性及 Takes 元数据写出。
- `validate_as_text(text)` / `parse_subset(text)` / `import_subset(text)`：有界读回导出子集，返回版本、计数（模型/骨骼/网格/材质/簇/曲线/关键帧/UV/动作）、关节层级、权重范围与错误列表；可用于回读校验与导入摘要。
- `loss_report(rig, meshes, take)`：返回 `vbuilder.fbx.loss/1` 实例损失报告，包含 `ok: true`、`fields`（每项状态为 `retained`/`lost`/`unsupported`）、`details`、`retained`/`lost`/`unsupported`、`commands` 与 `counts`/`notes`；保留原有兼容字段 `preserved`/`dropped`/`also_dropped`。
- `capability_report()`：不依赖具体 rig，返回同样结构（`vbuilder.fbx.loss/1`）的骨骼 FBX 能力/损失报告，供 CLI 与 MCP 复用。

能力/损失字段（`fields`）：

| 字段 | 状态 | 说明 |
|---|---|---|
| `hierarchy` | `retained` | LimbNode 父子骨骼层级 |
| `bind_pose` | `retained` | Pose/BindPose 与局部静止变换 |
| `skin_weights` | `retained` | 蒙皮簇权重，按顶点归一化为 ≤4 影响 |
| `animation_clips` | `retained` | 单个编译 take 的线性烘焙曲线（每个 FBX 一个 clip） |
| `textures` | `lost` | 不写出贴图引用、图像文件或 UV 纹理节点 |
| `morph` | `lost` | 不写形态键/变形目标 |
| `cameras` | `lost` | 不写相机节点与镜头参数 |
| `lights` | `lost` | 不写灯光节点/类型/强度 |
| `constraints` | `lost` | 不写约束、IK 链或控制器 rig |
| `multiple_animation_clips` | `unsupported` | 一个 FBX 只承载一个动作；多动作请分别导出 |
| `morph_tracks` / `material_graphs` / `authoring_layers` | `unsupported` | 面部形态动画、程序化材质图和非线性作者层不支持 |

另含 `mesh`、`uv`、`material_factors`、`fps_loop`（retained）与 `material_nodes`、`exact_interpolation_easing`、`time_markers`、`authoring_strips`、`original_splits`、`vertex_locks`、`shape_keys`、`ik_controllers`（lost）等细项。

CLI 与 MCP 暴露：

- `vbuilder-cli delivery losses fbx [--json]`：返回原有 `vbuilder.delivery.losses/1` 字段（`features`、`conditional`、`scope`，其中 `static: mesh`、`skin/animation: requires_skeletal_fbx_export`、`morph/texture: lost`）并增加详细骨骼 FBX 报告：顶层 `fields`、`details`、`retained`、`lost`、`unsupported`、`commands`、`notes`，以及完整嵌套报告 `skeletal_fbx`（`schema: vbuilder.fbx.loss/1`，`ok: true`）。其他格式的 `delivery losses FORMAT` 行为不变。
- MCP 只读工具 `fbx_losses`（无参数）返回同一个 `vbuilder.fbx.loss/1` 能力/损失报告 JSON。

限制与诚实边界：

- 只交换本子集：静态几何 + 骨架 + 皮肤 + 单个烘焙动作片段；不是完整 DCC 工程，不保留复杂材质节点、约束、相机/灯光、形态键或非线性动画层。
- 动画曲线为线性烘焙采样；导入端是否支持该 ASCII 子集需在目标软件/引擎实测，自解析往返不等于 DCC 兼容性验证。
- `convert` / `export` 的 `.fbx` 仍是静态网格子集；带骨骼与动作的 FBX 必须通过 `anim bake` 或 `timeline bake` 写出。
- 测试：`tests/fbx_skel.test.wang` 覆盖段结构、确定性、读回计数/层级/曲线、权重归一化边界、名称转义往返、损失报告和畸形文本拒绝；`tests/fbx_loss_report.test.wang` 覆盖能力/实例报告字段、`delivery losses fbx` 与 MCP `fbx_losses`。
