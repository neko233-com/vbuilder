# 骨骼动画 FBX 交换（FBX 7.4 ASCII 子集）

`anim bake model.vbuilder --anim idle,walk -o out.fbx` 与 `timeline bake <take> [--add-take other.json] --model scene -o out.fbx`
现在可写出带骨骼层级、绑定姿势、蒙皮簇与线性烘焙动作曲线的 FBX 7.4 ASCII 文件。
`FbxSkel` 不依赖外部编译器或 DCC。同一骨架可带 1 至 32 个不同名动作。`--add-take` 可以重复，追加时间轴使用主文件的模型和绑定，多动作不接受 `--events`。每个动作对应独立的栈、层、时间范围、帧率和循环标记。导出的首个动作是默认动作。导入的 `animations` 按栈顺序列出所有动作，`animation` 只返回 `Takes.Current` 指定的动作。曲线总数上限为 12288，关键帧按通道合计至多 200 万个，文件上限为 128 MiB。

导出按实际生成的 UTF-8 字节数计量，计入文件头、模型、曲线和连接记录。每个文件最多写出 8,192 个非空网格、2,097,152 个顶点和 4,194,304 个三角形。单个网格最多有 1,048,576 个顶点和 2,097,152 个三角形。文件大小和几何数量分别检查。CLI 在写盘前回读校验，回读最多接受 4,194,304 行。

分数帧率使用 `TimeMode=14` 和 `CustomFrameRate`。动作栈保留整数近似 `vbuilder_fps`，另写入 `vbuilder_fps_num` 和 `vbuilder_fps_den`。回读时只提供其中一个分量、超出时间轴范围或与近似值矛盾都会报错。旧文件缺少两个分量时按整数帧率回读。验证与导入结果在 `animation` 中给出 `fps_num`、`fps_den`，具体资产的损失报告在 `counts` 中给出同名字段。

`FbxSkel.wang` 公开：

- `export_error(rig, meshes, skins, take)`：检查骨数/网格数/顶点与三角形总量/权重/曲线与关键帧上限、裁剪与名称长度，返回空串或原因。
- `export_ascii_units(rig, meshes, skins, take, meters_per_unit)`：两个 CLI 烘焙入口都传入场景的米/单位，FBX 全局 `UnitScaleFactor` 和 `OriginalUnitScaleFactor` 均写厘米/单位（mm→0.1，cm→1，m→100），不再额外缩放网格、绑定姿势和动画。兼容入口 `export_ascii(rig, meshes, skins, take)` 仍默认米。
- 文件包含 `Documents` 场景根与活动动作、`References`、`Definitions`；按实际写出的骨骼、网格、蒙皮簇和动作曲线统计对象，避免目标导入器只生成空根节点。网格模型与骨骼同名时保留骨骼路径和几何原名，模型节点加 `mesh_` 前缀，必要时追加数字消歧。
- 输出 FBX 7.4.0 文本：骨骼带 Skeleton 属性，按 `LimbNode → Cluster → Skin → Geometry` 连线，保留 UV、材质因子、骨架父子、绑定姿势和蒙皮权重（规范化为 ≤4 影响）。内部 Z-up 转 FBX Y-up `(x, z, -y)`；Lcl Translation 为父骨局部静止偏移加动作增量，再做同一轴映射。作者 XYZ 欧拉曲线映射为 FBX XZY 的 `(rx, rz, -ry)`。Takes 时间与 KeyTime 均使用每秒 46,186,158,000 tick，读回报告以秒计，兼容原先直接写秒的子集。fps/loop 另有自定义 AnimationStack 属性及 Takes 元数据。参考 [Blender 的 FBX 簇矩阵写法](https://github.com/blender/blender/blob/v4.5.0/scripts/addons_core/io_scene_fbx/export_fbx_bin.py#L1721-L1731) 与 [坐标及帧率表](https://github.com/blender/blender/blob/v4.5.0/scripts/addons_core/io_scene_fbx/fbx_utils.py#L93-L142)。
- `validate_as_text(text)` / `parse_subset(text)` / `import_subset(text)`：有界读回导出子集，返回版本、计数（模型/骨骼/网格/材质/簇/曲线/关键帧/UV/动作）、关节层级、权重范围与错误列表；可用于回读校验与导入摘要。
- `assets import hero.fbx --skeletal --json` 和 `import_bytes(data)` 支持 ASCII 7.4 和二进制 7.4/7.5。二进制输入允许原始或 zlib 数组，解码文本上限为 128 MiB。要求下述单动作、绑定姿态和曲线布局，不能与静态 `--mesh-out` 同用。内部会重映射对象编号，时间戳保留原值。
- `import_scene(text)`：把合法的 FBX 7.4 ASCII 子集解码为 `vbuilder.fbx.import/1` JSON：关节顺序/父级/局部与绑定平移、每个网格的顶点/三角面/角点 UV/材质因子/逐关节蒙皮簇（索引+权重），以及动作的 take/fps/loop/duration 与逐曲线轨道（关节、Lcl Rotation/Lcl Translation、轴、秒时间与值）。该结果是可继续转换为 vbuilder 数据的结构化导入，不接受任意二进制 FBX 或第三方变体。
- `loss_report(rig, meshes, take)`：返回 `vbuilder.fbx.loss/1` 实例损失报告，包含 `ok: true`、`fields`（每项状态为 `retained`/`lost`/`unsupported`）、`details`、`retained`/`lost`/`unsupported`、`commands` 与 `counts`/`notes`；保留原有兼容字段 `preserved`/`dropped`/`also_dropped`。
- `capability_report()`：不依赖具体 rig，返回同样结构（`vbuilder.fbx.loss/1`）的骨骼 FBX 能力/损失报告，供 CLI 与 MCP 复用。

能力/损失字段（`fields`）：

| 字段 | 状态 | 说明 |
|---|---|---|
| `hierarchy` | `retained` | LimbNode 父子骨骼层级 |
| `bind_pose` | `retained` | Pose/BindPose 与局部静止变换 |
| `skin_weights` | `retained` | 蒙皮簇权重，按顶点归一化为 ≤4 影响 |
| `animation_clips` | `retained` | 各动作的线性烘焙曲线 |
| `textures` | `lost` | 不写出贴图引用、图像文件或 UV 纹理节点 |
| `morph` | `lost` | 不写形态键/变形目标 |
| `cameras` | `lost` | 不写相机节点与镜头参数 |
| `lights` | `lost` | 不写灯光节点/类型/强度 |
| `constraints` | `lost` | 不写约束、IK 链或控制器 rig |
| `multiple_animation_clips` | `retained` | `export_set` 共享骨架和蒙皮，按连接关系区分不同动作的曲线 |
| `morph_tracks` / `material_graphs` / `authoring_layers` | `unsupported` | 面部形态动画、程序化材质图和非线性作者层不支持 |

另含 `mesh`、`uv`、`material_factors`、`fps_loop`（retained）与 `material_nodes`、`exact_interpolation_easing`、`time_markers`、`authoring_strips`、`original_splits`、`vertex_locks`、`shape_keys`、`ik_controllers`（lost）等细项。

CLI 与 MCP 暴露：

- `vbuilder-cli delivery losses fbx [--json]`：返回原有 `vbuilder.delivery.losses/1` 字段（`features`、`conditional`、`scope`，其中 `static: mesh`、`skin/animation: requires_skeletal_fbx_export`、`morph/texture: lost`）并增加详细骨骼 FBX 报告：顶层 `fields`、`details`、`retained`、`lost`、`unsupported`、`commands`、`notes`，以及完整嵌套报告 `skeletal_fbx`（`schema: vbuilder.fbx.loss/1`，`ok: true`）。其他格式的 `delivery losses FORMAT` 行为不变。
- MCP 只读工具 `fbx_losses`（无参数）返回同一个 `vbuilder.fbx.loss/1` 能力/损失报告 JSON。

限制与诚实边界：

- 只交换本子集：静态几何 + 骨架 + 皮肤 + 多个独立烘焙动作片段；不是完整 DCC 工程，不保留复杂材质节点、约束、相机/灯光、形态键或非线性动画层。`import_scene` 只解析同一 ASCII 子集。
- 动画曲线为线性烘焙采样；导入端是否支持该 ASCII 子集需在目标软件/引擎实测，自解析往返不等于 DCC 兼容性验证。
- `convert` / `export` 的 `.fbx` 仍是静态网格子集；带骨骼与动作的 FBX 必须通过 `anim bake` 或 `timeline bake` 写出。
- 测试：`tests/fbx_skel.test.wang` 覆盖段结构、确定性、读回计数/层级/曲线、权重归一化边界、名称转义往返、损失报告和畸形文本拒绝；`tests/fbx_loss_report.test.wang` 覆盖能力/实例报告字段、`delivery losses fbx` 与 MCP `fbx_losses`。
