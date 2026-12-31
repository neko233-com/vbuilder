# Blender 工程的模型与角色交换

## 写出新工程

```powershell
$tpl = '/Applications/Blender.app/Contents/Resources/5.3/scripts/startup/bl_app_templates_system/Sculpting/startup.blend'
./build/bin/vbuilder-cli convert examples/characters/human_180.vbuilder --scene --blend-template $tpl -o build/actor.blend --json
```

指定可信的本地 Blender 5.1 至 5.3 启动模板。模板中只能有一个场景，主集合不能直接挂对象，子集合可以有相机、灯光等。模板不能包含网格、文本块或链接库，解压后至多 16 MiB。工具会复制模板里的其他内容，请自行确认模板可以随工程交付。只允许一个新的 `.blend` 目标，不能同时指定 `--format`，不覆盖已有文件或写入 `.blend1`。

导出器按模板的 SDNA 写入独立的对象、网格和材质，保留物理尺度、三角形、索引边、逐角 UV、底色、金属度和粗糙度。编辑结果已烘焙到顶点。重名对象自动加后缀。支持 1 至 4096 个网格，单网格上限为 100 万顶点、50 万面，预估输出上限为 64 MiB。输出前在内存中回读坐标、拓扑与 UV。生成的是未压缩工程。默认写入静态模型。外部贴图与材质节点不随模型写入。

### 骨架与蒙皮

```powershell
./build/bin/vbuilder-cli convert examples/characters/noon.vbuilder --scene --blend-template $tpl --blend-binding examples/characters/noon.binding.json -o build/noon.blend --json
```

源文件须为模型脚本。提供匹配源单位、部件和几何摘要的线性蒙皮绑定。导出器创建 Rig 对象，写入静止骨架、姿势通道、顶点组，以及各部件上的骨架修改器。进入 Blender 姿势模式即可调整骨骼。输出前逐根复核骨骼父子关系和头尾位置，逐顶点核对组名、关节编号和权重。模板中不能已有骨架或名为 Rig 的对象。父骨须在子骨前，骨名最多 63 个 UTF-8 字节。双四元数、Delta Mush、权重锁定状态和约束不参与本次交换。其中前两种会拒绝导出。绑定自带形态时请省略 `--blend-shapes`。

### 骨骼与表情动画

```powershell
./build/bin/vbuilder-cli convert examples/characters/noon.vbuilder --scene --blend-template $tpl --blend-binding examples/characters/noon.binding.json --blend-timeline examples/characters/noon.timeline.json -o build/noon-animated.blend --json
```

时间线须对应同一份绑定。模板中不能已有动作。以源帧率从第 1 帧起采样至结束帧，写入 Rig 的 Motion 动作。每根活动骨骼生成 4 条四元数与 3 条位移 F 曲线，使用线性插值。时间线内的动画层合并为单层，不保留源编辑器中的标记、约束、循环设置或分层结构。时间线中的 `shapes` 也逐帧采样。每个参与表情动画的网格有独立的 `ShapeMotion_序号` 动作，绑定到该网格的形态键数据块。同名形态按部件名区分，没打关键帧的形态保留默认权重。形态来源可以是绑定文件或独立的 `--blend-shapes` 数组。动画形态名称不能含双引号或反斜杠。帧率上限 120，时间线帧间隔数 1 至 3600，轨道数 1 至 256，含结束帧最多 65,536 个骨骼采样点。包含双引号或反斜杠的骨名不能用作动画轨道。

以下示例在露弥施法时加入下唇动作。骨骼关键帧用秒，形态关键帧用从零开始的帧号。PowerShell 7 在仓库根目录运行，`$tpl` 沿用上面的可信模板路径。

```powershell
$cli = './build/bin/vbuilder-cli'
$hero = 'examples/characters/lune.vbuilder'
$rev = & $cli agent inspect $hero --json | ConvertFrom-Json
@{schema='vbuilder.agent-edit/1';base_sha256=$rev.revision_sha256;ops=@(@{op='rig.create';kind='humanoid';method='capture'})} |
    ConvertTo-Json -Depth 6 | Set-Content build/lune.plan.json
& $cli agent apply $hero --plan build/lune.plan.json -o build/lune.vproject --json
$take = Get-Content examples/characters/lune.timeline.json -Raw | ConvertFrom-Json -AsHashtable
$take.shapes = @(@{part='lune_head_rouge';name='LowerLip';curve='smooth';keys=@(@(0,0.35),@(50,0.15),@(57,1),@(62,0.25),@(65,0.78),@(69,0.15),@(100,0.35))})
$take | ConvertTo-Json -Depth 12 | Set-Content build/lune-lips.timeline.json
& $cli convert $hero --scene --blend-template $tpl --blend-binding build/lune.binding.json --blend-shapes examples/characters/lune.shapes.json --blend-timeline build/lune-lips.timeline.json -o build/lune-animated.blend --json
```

### 可编辑的脸部与装备形态键

```powershell
./build/bin/vbuilder-cli convert examples/characters/lune.vbuilder --scene --blend-template $tpl --blend-shapes examples/characters/lune.shapes.json -o build/lune.blend --json
```

在 Blender 中选择 `lune_head_rouge`，调整形态键 `LowerLip`。输入是[稀疏形态目标](morph.md)数组，上限 8 MiB、1 至 512 个目标。每个目标用唯一部件名 `part`、形态名 `name` 和 `deltas` 指定变化。每条增量按顶点编号、X、Y、Z 排列，采用源模型单位。可指定 `mask`、`default` 和 `weight_range`。写出时把遮罩权重乘入位移，保留默认值与滑块范围，按部件生成共用 Basis 的相对形态键。模板中不能已有形态键。形态名最多 63 个 UTF-8 字节，保留 Basis。驱动器与中间形态需要先转为独立目标。导出前回读带默认权重的网格，检查坐标、索引与 UV。

## 打开与导入

桌面用 **Open** 输入 `.blend` 或 `.blend1` 路径，或直接把文件作为启动参数。不需要安装 Blender、Python、`bpy` 或转换插件。原工程只读，能检查、导出，或**另存为可编辑的 VBuilder 静态工程**。支持 scoped 修改器/形态键/骨架蒙皮求值与动作候选导出，但不等于完整迁移 Blender 工作区、约束/IK 绑定或动画播放。

```powershell
# 桌面：打开并在视口查看
vbuilder "D:/Assets/scene.blend"

# Agent：先查内容，再决定是否导出
vbuilder-cli inspect "D:/Assets/scene.blend" --full --json
vbuilder-cli convert "D:/Assets/scene.blend" -o build/scene.glb --json
vbuilder-cli inspect build/scene.glb --json
```

- 原件不作为脚本及自动保存目标，不能用 Save / Save As 写回。桌面可以 Export GLB；命令行用新的输出路径。除上面的显式模板导出外，`convert` 拒绝 `.blend`、`.blend1` 输出。
- 默认转换会检查封闭性。确认是服饰、单面平面等有意开放的表面后，才给 `convert` 加 `--no-strict`。不应把关闭检查当作修复拓扑。
- 命令行可输出 GLB、glTF + BIN、静态 FBX、DAE、USDA、OBJ、STL、PLY 或 PNG。不同输出格式不保证保留同样的材质和 UV。不要把静态 FBX 当成带动作的 FBX。
- MCP 使用同一 `inspect` 工具。检查 `blend.imported`、`skipped_meshes`、`non_mesh_objects`、`modifier_stacks`、`modifier_count`、`with_uv`、`with_material`、`compression`、`degraded` 和 `warnings`。成功时仍有 `W_BLEND_STATIC`，有降级元数据时另有 `W_BLEND_DEGRADED`，表示只导入了静态子集。[报告字段](spec.md#read-only-blender-projects)

## 导入可编辑的原生工程

桌面打开后，左侧 **Import all** 导入全部静态部件，**Import one** 只导入选中的部件。也可以用 **Save As** 快捷键导入全部。填写**新的** `.vproject` 路径后，编辑器切换到本地副本。原工程若在预览期间发生变化，导入会报 `E_CONFLICT`；先 **Reload**，确认新内容再试。

```powershell
# Agent：先预检，查看真实的场景、集合、对象及拓扑问题；本步不写文件。
$src = 'D:/Assets/scene.blend'
$plan = vbuilder-cli project import $src --dry-run --json | ConvertFrom-Json
$plan.blend.scene_names
$plan.blend.collection_names
$plan.blend.hierarchy
$plan.blend.instance_groups
$plan.blend.modifiers
$plan.mapping
$plan.open_surfaces
$plan.repair_required

# 名称来自上一步，非必填。可以重复 --object，多个过滤条件取交集。
vbuilder-cli project import $src --scene Scene --collection Collection --object Cube --expect-source $plan.source_sha256 -o build/Props.vproject --json
vbuilder-cli project status build/Props.vproject --check --json
vbuilder-cli project build build/Props.vproject --no-render --json
vbuilder build/Props.vproject
```

- **两份文件一起移动**：`Props.vproject` 是清单，`Props.vbuilder` 是含几何数据的脚本。两者都要是新路径。先回放验证，再分别原子写入场景和清单，清单最后提交。不是跨文件事务；若第二步失败，报告 `written` 里的场景会保留。原 `.blend` 不是运行依赖。
- **可编辑范围**：部件变换、材质、常规管线算子、局部笔刷、撤销/重做、保存、重新打开、构建。用 `mapping[].part` 定位脚本中的具名部件，追加 `|>` 操作；也可用 [region probe/apply](region.md) 按顶点选择预算修改。不要编辑 `#@vmesh1` 后的二进制十六进制记录。换模型请导入为另一个工程，不自动覆盖修改。
- **对象与材质**：若同一对象的面使用多个材质槽，分成 `对象名__mat_槽号` 部件。指定原对象名可全取，指定分组名可只取一个槽。每个部件保留自己的角点 UV。脚本难以安全表达的对象名转换成稳定代号，原名称和部件名见清单 `blenderImport.parts`。
- **选择范围**：场景从主集合开始，集合包含嵌套子集合，同一个对象不会重复加入。过滤按文件中的名称精确匹配，并非视图层可见性。只读打开和直接 `convert` 默认遍历所有本地对象；按范围创建副本使用 `project import`。导入先建立对象目录再读取选中网格，因此未选对象的坏几何不阻断局部提取。文件头、块目录、SDNA 或共享依赖损坏仍可能阻断读取。
- **单位**：选择场景时读取该场景的长度比例，否则采用首个场景；顶点统一换算为米。对象的变换已烘焙到网格；父子层级、共享网格实例映射和对象元数据保留在报告、预检报告、`source_scene` 与清单中，但不重建可编辑的父子层级。
- **非封闭曲面**：服装薄片等确实需要保留开口时，给 `project check`、`project status --check` 或 `project build` 显式加 `--allow-open`。只放宽有边界曲面的封闭和体积要求，不放行非流形边、退化面或绕序冲突。报告的 `repair_required` 需先修复。多材质拆分也可能产生开口。

## 压缩支持

| 输入 | 行为 |
|---|---|
| 未压缩 | 直接解析小端块目录和 SDNA。`source_sha256` 覆盖磁盘原字节。 |
| gzip（`1f 8b`） | 纯 Wang 有界解压（RFC 1952 头/CRC32/ISIZE + RFC 1951 stored/fixed/dynamic DEFLATE），解码上限 256 MiB；解析解压后的字节，`source_sha256` 仍是**原始压缩文件**的 SHA-256。支持 FEXTRA/FNAME/FCOMMENT/FHCRC 与尾部校验；损坏、截断、保留标志或校验失败返回 `E_BLEND_GZIP`。 |
| Zstandard（`28 b5 2f fd`） | 纯 Wang 有界标准帧解码（RFC 8878）：raw（0）/RLE（1）/压缩块（2），支持 raw/RLE/Huffman 压缩字面量（含 FSE 压缩权重与 treeless）、FSE 序列表（predefined/RLE/FSE/Repeat）与序列执行（偏移、重复偏移、窗口历史）、单段/窗口头、内容大小校验、可选 XXH64 内容校验和验证、跳过 skippable 帧、最多 1024 个串联帧；输出上限 256 MiB 并带运算工作预算。支持**原始内容字典和格式字典**：用 `BlendFile.read_with_dictionary(path, dict)` 传入字典字节（上限 64 MiB），帧内匹配可回溯到字典尾部；帧头字典 ID 非零时会校验：无字典或与原始字典（隐式 ID 0）不匹配返回 `E_BLEND_ZSTD_DICTIONARY`，与格式字典头 ID 不匹配同样返回 `E_BLEND_ZSTD_DICTIONARY`；`BlendFile.read(path)` 等价于空字典。格式字典按帧初始化 Huffman、三张 FSE 表、重复偏移和历史前缀，坏熵表或非法重复偏移返回 `E_BLEND_ZSTD_DICTIONARY_FORMAT`。超出 256 MiB/窗口或工作预算返回 `E_BLEND_ZSTD_LIMIT`，校验和缺失/不匹配返回 `E_BLEND_ZSTD_CHECKSUM`；损坏或截断的压缩块负载返回 `E_BLEND_ZSTD_COMPRESSED`，其他畸形帧返回 `E_BLEND_ZSTD_MALFORMED`。`source_sha256` 仍是原始压缩文件字节。 |
| 其他/错误 | Git LFS 指针、无效 `BLENDER` 头、截断块目录和损坏 SDNA 明确报错，不用占位模型冒充。 |

## 读了什么与迁移边界

| 数据 | 当前行为 |
|---|---|
| 文件 | 支持未压缩、gzip 与上述有界 Zstandard 标准帧（含压缩块、字面量与序列解码），小端、可识别的块头和 SDNA。用文件内的结构描述计算偏移，指针仅作为查表键，不按固定版本硬编码结构地址；空占位 SDNA 结构（Blender 5.x 退休结构）会被跳过。 |
| 场景与层级 | 遍历文件中的本地网格对象，每个对象成为一个或多个有名字的部件。包含可能被隐藏或属于其他场景的对象，不按当前视图层筛选。取首个场景的长度缩放。报告与清单保留本地对象层级节点（对象名、类型、父/子索引、深度、局部平移/旋转/缩放、世界矩阵、部件映射）；循环或损坏父级在导入网格时仍报错。可编辑部件是世界空间网格，不重建实时层级。 |
| 共享网格/实例 | 多个对象引用同一 Mesh 数据库时按各自变换展开为部件，同时输出 `instance_groups`（网格块、对象、部件、数量、是否共享）与 `instances` 映射；重复引用计数见 `duplicate_instance_references` 和 `shared_mesh_groups`。 |
| 变换 | 优先用可用的已存世界矩阵，否则合成平移、旋转、缩放与普通对象父级变换。镜像时翻转绕序。忽略约束、增量动画、骨骼父级求值。内部 Z 向上，输出沿用已有格式的坐标换算。 |
| 几何 | 读取旧式 MVert / MLoop / MPoly、4.x 的 CustomData 已知层（position、.corner_vert、UV、material_index）以及 Blender 5.x 的 `Mesh.attribute_storage`（嵌入式 AttributeStorage → Attribute 数组 → AttributeArray/AttributeSingle → raw_data）和面偏移布局；支持 position、.corner_vert、首层 UV 与 material_index，并**读取全部 AttributeStorage 属性的元数据**（name/domain/data_type/storage_type/count，含内置与自定义）写入 `custom_attributes`，对支持的数值/字节/向量/颜色/四元数数组有界解码前 32 个数值（每行带 `sample`、`decoded_elements`、`truncated`、`supported`、`status`、`note`；count 上限 10,000,000 元素），首个 ColorByte/ColorFloat 颜色属性另见 `color_layers`；String、未知类型与 AttributeSingle 选择属性不再一律丢弃，能解码的（如 Bool single）会解码，未知类型显式跳过并记录 note。按角点三角化。取首层可读 UV，V 转为 1−V；按面材质索引拆分，读取可解析的材质名称、视口颜色、金属度、粗糙度（被解析的 Principled BSDF 节点默认值可覆盖这些因子）。 |
| 修改器 | 解析 `Object.modifiers` 链的 `ModifierData` 名称、类型码/结构名、顺序、`mode` 启用位和参数；结构名优先于版本相关枚举码（兼容旧合成夹具代码与 Blender 4.x/5.x 枚举）。启用的 Mirror（含静态镜像对象和多轴合并）、Array（固定次数、常量/相对/静态对象偏移的组合）、Bevel（`Modeling.bevel_mesh`，`width`/`value` 与 `segments`/`res` 1..16）、Subsurf/Subdivision（`Subdiv.subdivide` Catmull-Clark `levels` 0..4，识别 `SubsurfModifierData` 及 Subdivision 别名）、Solidify（`BlenderOps.hollow`，`thickness` 或 Blender RNA 映射的 `offset` 字段，仅 extrude mode 0）、Smooth（`BlenderOps.smooth`，`iterations`/`repeat` 1..32 与 `factor`/`fac` 0..1）、Decimate（`BlenderOps.decimate`，`ratio` 或 0..100 归一化的 `percent`，0.05..1.0 且仅 collapse mode 0）及 Armature（见骨架/权重）在抽取时按顺序实际作用于本地基础网格（形态键混合之后），再烘焙对象世界变换；报告/清单写入 `evaluated=true`、`metadata_only=false`、每步 `evaluated_vertices`、`evaluated_triangles` 与可选 `receipt`，`modifiers_evaluated` 计数递增。仅当对象所有启用修改器都属于受支持可求值子集时整栈求值；禁用修改器、启用不支持类型（如 Displace/GeometryNodes）、无效引用、非固定次数 Array、旧布局 Array 非单位 `scale`、数量/级别/段数/厚度等超限、Solidify 非流形模式、Subsurf Simple 类型或非单位选项时保留基础网格并写明确降级原因。其余修改器标记 `supported=false`/`unsupported`；整栈求值失败时不会伪造部分几何。 |
| 材质与贴图 | 读取 Material 的视口颜色与标量 PBR 因子；DNA 白名单包含 `bNodeTree`/`bNode`/`bNodeSocket`/`bNodeLink`/`bNodeSocketValueFloat|Int|Boolean|Vector|RGBA`，解析 `Material.nodetree`（字段名容忍，节点/链接上限 4096、每节点 socket 上限 256）并报告 `node_graph`：节点名/idname/位置、输入输出 socket（identifier/name、默认值、linked 状态）、links（from/to 节点与 socket）、image_textures（ShaderNodeTexImage 的 Image 引用，读取 IM 名称/路径/打包标志）。提取 Principled BSDF 的 Base Color/Metallic/Roughness/Alpha socket 默认值及 linked 标记，把可解析的默认值折叠进 `factors`（`source=principled_bsdf`；`alpha` 保留在材质报告/清单中，Core.Mesh 没有 alpha 字段）并用于导入部件材质；只有节点布局不可读/不支持时才把 `material_nodes` 写入 `degraded`（可读但超过上限只标 `truncated`）。MTex 链（ListBase/指针数组/内嵌数组）仍解析到 Tex、Image 引用，报告材质链接、图片名称/路径/文件名以及 `external`、`embedded`、`missing` 标志。外部图片字节**不读取、不复制、不嵌入**；无节点的标量材质仍进入可编辑部件。 |
| 骨架 | 报告骨架对象与 `bArmature` 数据块；DNA 暴露时解析 Bone 的 `name`、`parent`、`arm_head`/`arm_tail`/`arm_roll`（旧布局回退 `head`/`tail`/`roll`）、`segments`、深度，输出 `bone_details` 与清单 `blenderImport.rig`；缺少布局的旧数据仍保留名称并降级。启用且整栈受支持的 Armature 修改器会求值：有 `bPose`/`bPoseChannel` 时沿骨骼父级链用静止基和 PoseChannel 的平移、Euler/四元数/轴角及缩放计算姿态，再施加 IK 与分段骨变形（考虑对象/骨架世界变换）；rest/identity pose（包括无通道、无权重）直接标记 `evaluated=true` 并附 `receipt`（mode=rest/pose、pose_channels、non_identity_channels、bone_count、weighted_vertices、mapped_bones、deformed_vertices、max_displacement、reason）；支持下文根骨 LOCAL Limit Location、标准 IK、Spline IK 和分段 B-Bone；非 identity pose 缺少完整权重、骨骼 rest 无效、不支持的活动约束/IK、未知 rotmode 或缺失通道字段时明确失败并降级，不用近似冒充。骨架/权重报告仍保留于清单 `rig`/`skin`/`armature_receipts`。 |
| 权重 | 从 `Mesh.vertex_group_names` 或旧 `Object.defbase` 解析组名；从顶点 CustomData 的 `CD_MDEFORMVERT` 层或旧 `Mesh.dvert` 读取 `MDeformVert`/`MDeformWeight`（`dw` 指针与 `def_nr`/`weight`），输出每顶点权重行、组到已抽取骨骼的映射校验、`unmapped_groups` 与 `invalid_weights`，并写入清单 `blenderImport.skin`；仅有 `totweight` 计数而指针不足时保持降级。Armature 修改器求值时读取完整权重并执行线性混合蒙皮（仅计入映射到可变形骨的组并按权重和归一化；未映射/无权重顶点保持不变；单个权重只容忍 1e-6 的浮点越界并钳回 0..1），receipt 同时写入对应修改器行和顶层 `armature_receipts`；未挂 Armature 修改器的网格仍只保留权重元数据。 |
| 形态键 | 解析 `Key`/`KeyBlock` 名称及 DNA 暴露的 `totelem`/`totelems` 与坐标指针（`data`/`co`），以 Basis 为基准计算稀疏顶点增量，输出 `key_block_details`、`targets` 与 `deltas`（同时读取 `pos`、`relative`、`curval`/`value`），并在清单生成 `blenderImport.morphs`/`morph_definitions`。当前权重非零且坐标数与网格顶点匹配时，按 `basis + Σ weight*(target-basis)`（相对键和缺少 Key.type 的旧布局优先非零 value，否则 curval；绝对键见下文的时间采样）把当前混合在修改器之前烘焙进本地基础顶点坐标，并写 `shape_key_receipts`、`applied`、`applied_targets`、`applied_delta_count`、`applied_max_delta`；相对键零权重或坐标布局不足时保持基础坐标不变并明确降级/说明，morph 定义元数据始终保留。 |
| 动作 | 通过补充 DNA 读取旧式 `bAction.curves` 链表、`FCurve`（`rna_path`、`array_index`、`totvert`、ListBase/指针 `modifiers`）与 `BezTriple`（`vec[1]` 关键帧 + `vec[0]/vec[2]` 左右手柄），并解析 Blender 4.4+/5.x 分层 Action（`bAction.layer_array/slot_array/strip_keyframe_data_array` → `ActionLayer`/`ActionSlot`/`ActionStrip`/`ActionStripKeyframeData`/`ActionChannelBag`/`FCurve` 数组，兼容 ListBase 字段）以及对象 `AnimData`/`NlaTrack`/`NlaStrip` 元数据。F-Curve 支持 constant/linear/Bezier：Bezier 用三次 Bezier 手柄（无效/缺失手柄回退自动手柄）求解并在整帧采样；`rotation_euler`、4 分量 `rotation_quaternion`（归一化后转 XYZ Euler 角度）与 `location` 在骨骼存在于已抽取骨架时转换为带 fps、帧范围、秒制关键帧的 `vbuilder.timeline/1` 候选（Bezier/混合插值/四元数按整帧线性采样，`conversion_notes` 记录 `bezier_sampled`/`quaternion_to_euler`/`sampled_whole_frames`）。`scale` 无法放入 Timeline 7 列骨架 key，改为输出结构化伴随文档 `vbuilder.blend.scale_tracks/1`（`scale_document`/`scale_tracks`，仅 scale 可转换时状态为 `scale-only`，记录 `scale_document`）。分层 Action 逐槽转换；NLA 除单条时间映射外，另输出下述栈混合。驱动、未知骨骼和不支持的曲线特性保留原因。不自动在静态场景播放。 |
| 降级报告 | 每个未求值/部分求值的修改器、图片/未解析节点材质、骨架、权重、形态键、动作以及元数据化的层级/实例进入 `degraded[]`，每项包含 `kind`、`name`、`status`（`metadata-only`/`partial`/`unsupported`）与 `reason`；NLA 降级另看 `animation_nla[].animation_data.unsupported_features` 和 `nla_tracks[].strips[].reason`。已求值的修改器/形态混合不再列为对应降级（已应用的形态键仍以 metadata-only 保留 morph 定义说明）。能力表 `capabilities` 按实际迁移程度报告：`modifiers`=`scoped-modifier-stack-evaluated`（否则 `metadata-only`）、`materials`=`viewport-and-principled-node-factors`（否则 `viewport-color-and-scalar-factors`）、`armatures`=`rest-and-pose-skinning-evaluated`/`structured-bones-not-evaluated`/`metadata-only`、`weights`=`linear-blend-skinning-evaluated`/`structured-weights-not-skinned`/`metadata-only`、`shape_keys`=`current-mix-applied-targets-retained`/`targets-and-deltas-not-blended`/`metadata-only`、`actions`=`curves-bezier-quaternion-scale-layered-timeline-candidates`/`metadata-only`、`attributes`=`attribute-storage-metadata-and-bounded-samples`（或有 legacy 已知层时的 `legacy-customdata-known-layers`）。报告/清单还带 `custom_attributes`、`color_layers`、`shape_key_receipts`、`armature_receipts`、`animation_nla`/`nla`、`material_nodes_parsed`、`action_details.layers/slots` 等字段。 |
| 只统计或忽略 | 相机、灯光、链接库只报告数量/名称；不执行脚本、驱动器，不访问外部库，不跟随外部链接或外部贴图文件。集合层级不还原为可编辑集合。 |
| 限制 | 解压后最多 256 MiB；Zstandard 字典最多 64 MiB，支持原始内容和格式字典，须显式传入字节；展开后最多 10,000 个部件、400 万个顶点、1,200 万个角点、每面 1,024 个角点；文件读入内存。原生工程导入另限所选网格快照合计 128 MiB（编码前）。修改器求值边界：Array count≤512、Mirror/Array 支持下述跨对象静态快照、Subsurf levels 0..4（仅 Catmull-Clark）、Bevel width>0 且 segments 1..16、Solidify thickness>0 且 mode 0、Smooth iterations 1..32/factor 0..1、Decimate ratio 0.05..1.0 且 mode 0、每步几何上限 400 万顶点/三角。材质节点图最多 4096 节点/链接与每节点 256 socket；AttributeStorage 属性数上限 4096、单属性解码最多 10,000,000 元素、样本最多 32 个数值。动作：候选结束帧为 1..3600 的整数，可从 0 开始；整数 fps 1..120、每动作最多 4096 曲线，每动作合计至多 1,000,000 键；Action/NLA 混合有独立的采样预算；蒙皮是保存姿态的快照，不逐帧模拟整套依赖图。遇到坏块、越界索引、循环父级或不识别的必要布局会报错，不用占位模型冒充。 |

**常见失败**：gzip 与标准 Zstandard 文件（含压缩块、可选校验和与 skippable 帧）可直接打开；需要字典时通过 `project import --zstd-dict PATH` 或 Wang API `BlendFile.read_with_dictionary` 显式提供，CLI 不会根据 ID 查找外部文件。没有字典或超过解码上限时，在源端另存取消 **Compress** 的副本。Git LFS 指针需取得真实工程；只有相机、曲线、骨架、外链或没有面的工程无法提取网格；Blender 5.x 的 AttributeStorage 网格属性已读取全部属性元数据并对支持类型有界采样（position/.corner_vert/首层 UV/material_index 仍直接用于网格导入）。不要为了解析文件运行包内代码。其余迁移计划见 [P11](../PLAN.md#tool-p)。

### 显式 Zstandard 字典（仅 project import）

```powershell
$cli='./build/bin/vbuilder-cli.exe'
$source='D:/Assets/scene.blend'
$dict='D:/Assets/scene.zdict'
$p=& $cli project import $source --zstd-dict $dict --dry-run --json | ConvertFrom-Json
if (!$p.ok) { throw $p.message }
# 检查映射与降级，接受后用同一个字典并锁定两份输入。
& $cli project import $source --zstd-dict $dict --expect-source $p.source_sha256 --expect-dict $p.dict_sha256 -o build/Scene.vproject --json
```

只接受本地显式常规文件 1 字节至 64 MiB，不根据工程内容、ID 或网络自动获取。字典可为原始历史或格式字典。预检在顶层及 `preimport` / `import_report` 返回 `dict_sha256`，落盘前复核源与字典，工程 `blenderImport` 保留字典摘要，不保存字典路径和内容。非 Zstandard 输入、给错选项或缺少写入所需的双摘要返回 `E_USAGE`，字典读取失败为 `E_READ`，摘要冲突为 `E_CONFLICT`，压缩解码错误见 `E_BLEND` 下的 `blend_error.code`。字典本身可能含有原始数据，请勿提交。

## 验证与格式依据

### 跨对象快照和绝对形态时间

- Mirror 读取 `mirror_ob` / `mirror_object`（可含带父级的 Empty）。原生 flag 位 3–5 选轴、位 7 禁合并，tolerance 内同源顶点对取中点。Array 固定计数 1..512，步进为 `T(常量 + 相对偏移 × 尺寸) · inverse(源世界) · 目标世界`。按保存的世界矩阵或父链 TRS 读取，复制保留角 UV、逐面材质槽和镜像绕序。记录 `modifiers[].evaluation_mode` 为 `mirror-object` / `array-object-offset`，receipt 含 `target_block`、列主序 `target_to_owner`、`snapshot`，对象阵列另含 `step_matrix`。无效、自引用、奇异目标，反向行列式的 Array、合并/封盖、Mirror bisect、UV 变换，或混合材质遇无法追溯面来源的拓扑重建，均回退，不执行 Blender 依赖图和动态目标约束。参考 [DNA](https://github.com/blender/blender/blob/main/source/blender/makesdna/DNA_modifier_types.h)、[Mirror](https://github.com/blender/blender/blob/main/source/blender/blenkernel/intern/mesh_mirror.cc)、[Array](https://github.com/blender/blender/blob/main/source/blender/modifiers/intern/MOD_array.cc)。
- 绝对形态键 `Key.type=0` 使用保存的 `Key.ctime`（兼容 eval_time 字段），或读取 Key.adt 活动动作，在唯一场景的 `(cfra+subframe)×framelen` 采样 eval_time 曲线。支持恒定、线性、Bezier，传统曲线、匹配槽的分层 Action 和 NLA 时间混合。采样值除以 100，按严格递增的 KeyBlock.pos 钳制、插值，支持线性、Cardinal、B-Spline、Catmull-Rom 与端点混合；Basis 也是有效快照。驱动、非法混合、槽错配、曲线修改器、时钟歧义或非法位置会明确降级，不改用 curval 猜测。`shape_key_details.eval_time` 记录 evaluated/source/value/position，曲线另含 action/frame/keys 和可选 slot_handle，失败写 reason。仅烘焙成功时写入 `shape_key_receipts`，仅匹配到目标时生成对应的 `morph_definitions`。仅烘焙当前状态，不等于迁移实时驱动。参考 [Key DNA](https://github.com/blender/blender/blob/main/source/blender/makesdna/DNA_key_types.h)、[求值实现](https://github.com/blender/blender/blob/main/source/blender/blenkernel/intern/key.cc)。

### 骨架约束和分段蒙皮

仅骨架工程用 `vbuilder-cli inspect IK.blend --rig --full --json` 或 MCP `inspect` 的 `rig:true, full:true`，无需网格、修改器或权重。结果 `vbuilder.blend.rig/1` 中 `armatures[]` 分别给出 `evaluated` 和 `receipt` 或失败原因；`--full` 增加 `joints[]`，含骨架空间首尾、三根基轴及父索引。最多 256 个骨架、65,536 个已求值关节。至少一个骨架能求值时可检查报告，但只要有失败或 IK 未收敛，`complete` 就是 false；没有可求值骨架时返回 `E_INSPECT`。这项检查不声称有蒙皮或可导出网格。

- 先沿 `bonebase` 和每个 `childbase` 解析骨树（最多 4096 骨、256 层），在骨架空间生成静止基与父子姿态。子骨按 `inherit_scale_mode` 区分 6 种继承方式，兼容旧版禁止缩放标志，处理铰链、连接和非局部平移。根骨 LOCAL Limit Location 按约束顺序逐轴裁剪局部平移并混合 enforce。回执 `local_location_limits`、`inactive_constraints`、`ik_settings_channels` 区分已应用、停用或零影响、仅有 IK 自由度设置的通道。
- 活动 IK 从姿态而不是静止姿势开始解算。支持外部对象、本骨架链外目标骨与外部骨架保存的目标姿态；考虑链长、尾端开关、极向目标与角度、位置/取向权重、影响、关节锁与角限位、刚度及拉伸。`task` 区分 `copy-pose`、`distance`（球内、球外或球面）和 `grab`（保存的无目标位置）。支持按骨或目标坐标系排除指定位置和角轴分量。静态解算器使用受限 FABRIK 和双骨解析初值，不推演 iTaSC 动力学或临时交互目标。不可达时保留有界结果，查看 `ik_constraints[].converged`、`endpoint`、`residual`（骨架单位）与 `angular_residual`（弧度）。每骨架至多 128 个活动 IK，链长上限 255，单次解算预算为 65,536 骨次。
- 分叉骨架的满影响位置任务优先解各自支链，够不到才启用共同父链，并对受影响支链补解一次。`chain_length` 为请求链长，`solved_links` 为最后一次实际参与的骨数。所有 IK 回执用最终姿态复核，不把中途到位算作收敛。重叠约束仍受顺序影响，不保证与 Blender 的多目标联合数值解相同。
- Spline IK 对静态 Curve 第一条折线、Bezier 或有结向量的 NURBS 采样，支持闭合、弧长分配、绑定、固定长度、缩放/体积、半径与根策略。控制点至多 16,384，细分至多 65,536。带活动修改器、目标约束、形态键或退化路径不作猜测。
- B-Bone 2–32 段。在 IK 后按静止与姿态曲线的 N+1 个截面计算相对变换，考虑曲率、roll、ease、scale、连接和自定义手柄。按 straight/curved 映射插值相邻变换，再按顶点组权重混合。静止分段也经过验证，只有相对变换均为恒等才走 rest 快捷路径。
- 查看 `blend.armature_receipts[].receipt` 中的 `ik_count`、`ik_constraints[]`（`type=IK|SPLINE_IK`、`bone`、`influence` 等）及 `bbone_count`、`bbone_segments[]`（骨名、段数、截面数、映射与手柄）。缺失目标、无效链、坏权重或奇异截面让修改器栈整体回退。仅计算保存姿态，不迁移实时求解器，不执行动态模拟、驱动、双四元数蒙皮。格式依据：[骨架 DNA](https://github.com/blender/blender/blob/v4.5.0/source/blender/makesdna/DNA_armature_types.h)、[约束 DNA](https://github.com/blender/blender/blob/v4.5.0/source/blender/makesdna/DNA_constraint_types.h)、[静止基与截面](https://github.com/blender/blender/blob/v4.5.0/source/blender/blenkernel/intern/armature.cc)、[Spline IK](https://github.com/blender/blender/blob/main/source/blender/blenkernel/intern/armature_update.cc)。

### 分层 Action 与 NLA 混合
- `action_details[].timeline` 分槽计算。保留简单动作的原始稀疏键；动态层和偏移条在原始曲线上按整帧求值，`time_map=sampled-action-layers`。多槽返回 `status=per-slot` 和独立的 `slot_timelines[]`，绝不把不同角色的同名骨相加。首个有效层提供初值，后续层按影响和 Replace、Offset、Add、Subtract、Multiply 模式混合。Offset 是加权插值候选。
- 全栈看 `animation_nla[].animation_data.stack_timeline`，不是单条的 `converted`。跨轨按顺序混合，处理活动动作、槽、静音/独奏、裁切、重复、缩放、反播、边界延伸、混入混出、影响与时间控制曲线以及简单相邻片段过渡。支持 Replace/Add/Subtract/Multiply/Combine；Combine 对四元数使用旋转乘积，对缩放使用指数权重。旧单条平移和孤立重映射候选仍独立保留。
- `time_map=sampled-nla-stack` 的 `document` 保存旋转和位移，`scale_document` 单独保存缩放；`sampled_keys` 计输出行。清单 `blenderImport.timelines[]` 的 `source` 为 `action`、`action-slot` 或 `nla-stack`，可按 `slot_handle` 或 `object`/`object_block` 选取。混合整帧范围 0..3600，每栈至多 256 骨，NLA 源键与控制键各限 65,536；动态 Action 与 NLA 各有 65,536 行输出预算。驱动、修改器、Tweak、无效重叠、混用同一骨的 Euler 与四元数等不输出部分栈文档，查看 `reason`。不是亚帧无损还原。参考 [Action](https://github.com/blender/blender/blob/main/source/blender/animrig/intern/evaluation.cc) 与 [NLA](https://github.com/blender/blender/blob/main/source/blender/blenkernel/intern/anim_sys.cc)。

### 验证夹具

- `wang test tests/blend.test.wang --native` 用 Wang 在 `build/test-out/` 生成最小文件。覆盖两种块头、旧式和属性网格、共享网格、父级、负缩放、UV、只读、严格检查与损坏输入；不把二进制工程提交到 Git。
- `wang test tests/blend_migration.test.wang --native` 用合成大块头（版本 503，5.x 风格）生成含层级、共享实例、Mirror/Array/Bevel 修改器（fixture 中 mode/segments 未启用使整栈保留基础网格并降级）、外部/打包/缺失图片链接、未解析节点材质、骨架/骨骼、顶点组与权重、形态键和 Action 的工程；覆盖 gzip stored 与 fixed-Huffman 压缩、原始文件哈希保留、畸形 gzip 校验拒绝、Zstandard raw/RLE 块与错误码，以及项目预检/清单中 `source_scene` 元数据迁移。
- `wang test tests/blend_zstd.test.wang --native` 用自包含合成夹具与内嵌十六进制压缩帧覆盖 Zstandard raw/RLE/压缩块、多块与多帧、窗口描述符、raw/RLE/Huffman 字面量、predefined/RLE/FSE 序列表与重复偏移/跨块窗口历史、skippable 帧、XXH64 校验和、上限/畸形/截断拒绝，以及**原始内容字典帧解码**（`read_with_dictionary` 历史匹配、源哈希保留）、缺失/ID 不匹配/短字典回退失败、格式字典 ID 校验、zstd 1.5.7 训练字典的三表 Repeat、treeless Huffman 复用、三项非默认重复偏移、逐帧复位、字典窗口与截断/错误字典，以及 gzip/未压缩回归和原始文件哈希保留。
- `wang test tests/blend_rich_migration.test.wang --native` 用合成富迁移工程验证：启用的 Mirror（合并）+ Array 栈实际把 4 顶点/2 三角扩为 18 顶点/12 三角并写入每步求值计数；被启用 Displace 阻塞的对象保留基础网格并降级；禁用修改器保留基础几何；Bone 的 parent/head/tail/roll 层级、MDeformVert/MDeformWeight 每顶点权重与未映射组、KeyBlock Basis/Smile 的顶点增量及当前 curval=0.25 混合应用到顶点坐标与 shape 回执、Walk 动作的 FCurve 通道/关键帧与 `vbuilder.timeline/1` 转换，以及 Extra 动作对 F-Curve 修饰器、不完整通道与非骨骼路径的未支持特征报告；同时核对预检报告与可编辑清单里的 `rig`/`skin`/`morph_definitions`/`shape_key_receipts`/`timelines` 与 `capabilities`。该测试本身不依赖真实 Blender 工程。
- `wang test tests/blend_modifiers.test.wang --native` 用闭合立方体网格验证新修改器实际几何求值：Bevel（48 顶点/92 三角）、Subsurf levels=2（98/192）、Solidify（16/24）、Smooth（顶点坐标移动）、Bevel→Decimate 链每步计数 48/92 → 8/12（`percent` 50 归一化为 0.5）；Mirror+Displace 因 unsupported 类型整栈跳过、Solidify non-manifold mode 与 Subsurf Simple 类型显式降级并保留基础网格，同时检查 `modifiers_evaluated` 计数与 degraded 行。
- `wang test tests/blend_nodes_attrs.test.wang --native` 用合成 5.x AttributeStorage + 节点材质工程验证：bNodeTree/bNode/bNodeSocket/bNodeLink 解析（2 节点/1 链接/Image Texture 节点引用），Principled BSDF Base Color/Metallic/Roughness/Alpha 默认值折叠进部件与 factors，节点/socket/link 细节，无 material_nodes 降级；9 个属性的 name/domain/data_type/storage_type/count 元数据（7 个有界解码、2 个 String/未知类型显式跳过记录 note）、ColorByte/ColorFloat 样本与首个颜色层、AttributeSingle Bool，以及预检/清单 `custom_attributes`/`color_layers`/节点细节。
- `wang test tests/blend_skin_shape.test.wang --native` 用单骨/双骨骨架与 PoseChannel 验证：启用 Armature 修改器对 4 顶点网格做线性混合蒙皮（2 顶点 +0.5 Z，receipt mode=pose、max_displacement=0.5、deformed_vertices=2），rest/无权重网格以 receipt mode=rest 求值（deformed_vertices=0、weights_available=false），缺失目标的 IK 显式失败并降级；KeyBlock Basis/Smile(relative, curval=0.25)/Grin(absolute, curval=0.5) 把位移 0.5/0.4 混合为顶点 0.125/0.2 Z，并核对清单 `rig`/`skin`/`morphs`/`armature_receipts`/`shape_key_receipts`/`morph_definitions`。
- `blend_ik`、`blend_spline_ik`、`blend_bbone`、`blend_inheritance` 原生用例检查骨链、关节限制、端点/曲线、截面及缩放继承；`blend_skin_shape` 还覆盖组合变形、分叉和冲突目标、现代权重、形态时间混合和工程持久化。动作夹具覆盖多层、跨轨、动态控制、槽隔离、过渡与错误回退。
- Windows x64 下对 Blender 的 [IK.blend](https://projects.blender.org/blender/blender/src/branch/main/tests/files/animation/IK.blend)（文件版本 278，SHA-256 `619c4f1b4ee3c4a45bb5a226dc581bd18158d4efe782d1d885d572a0a116a3c2`）运行 `inspect --rig --full --json`：4 个骨架、7 个位置目标均收敛。按最终 `joints[].tail` 到对应 `goal` 的欧氏距离独立核对，最大误差小于 0.000004 骨架单位。验证的是到达目标，不是每个关节与 Blender 的姿态完全一致。
- `wang test tests/blend_actions_nla.test.wang --native` 用合成 Action/NLA 工程验证：Bezier 手柄曲线按 0..12 整帧采样（13 键，帧 6 为 42.9718°）、quaternion W/X/Y/Z 转 XYZ Euler 整帧采样（帧 6=45°、帧 12=90°）并携带 location/scale 伴随文档、ScaleOnly 输出 `scale-only` + `vbuilder.blend.scale_tracks/1`；分层 Action（layer_array/slot_array/strip_keyframe_data_array/channelbag_array/fcurve_array）静态 strip 曲线转换与 metadata；AnimData/NlaTrack/NlaStrip 静态片段按 start−actstart 平移（键时间 0.25/0.75s），原多条夹具中时长不自洽的 repeat=2 片段报告 `non_static_nla_strip` 不转换；单条 scale=2、repeat=2 则采样 49 行，另覆盖裁切与 1.5 次重复、半帧 Bezier 求值；以及预检/清单 NLA/layers/scale 文档。
- 真实工程抽测：[Blender 2.93 启动文件](https://github.com/blender/blender/blob/v2.93.0/release/datafiles/startup.blend)、[Blender 3.6 启动文件](https://github.com/blender/blender/blob/v3.6.0/release/datafiles/startup.blend) 和 [Khronos glTF-Blender-IO 测试工程](https://github.com/KhronosGroup/glTF-Blender-IO/tree/main/tests/scenes) 中的 `gn_nested_instances`、`33_unused_image`、`33_udim_merged`、`35_broadcast_slots`、`36_viewport_material_export`。实际文件头分别为 293、306、400、401、402、404、405。检查打开 → 导出 GLB → 再检查的部件数和三角数及原件哈希。不是几何节点求值或外观一致性测试。真实 Blender 5.4 `40_visibility.blend` 实测保持 5 部件/2,404 三角，节点材质（2 节点/1 链接）解析为 Principled BSDF 因子（Base Color 0.8/0.8/0.8、Metallic 0、Roughness 0.5、Alpha 1），57 个 AttributeStorage 属性全部读取并解码样本，Armature 修改器以 rest identity receipt 求值（deformed_vertices=0），无崩溃。
- Windows x64 另测以上 7 份工程的 `project import --dry-run`、场景与集合筛选、来源哈希、转为原生工程和重新检查。全部导入，6 份可构建（有意开口的平面显式用 `--allow-open`）。`35_broadcast_slots` 中的 Suzanne 报 42 条边界边和 1 条非流形边，放宽开口检查仍然拦截。只选 Cone、Cube、Cylinder 可正常构建；再用 region 修改 Cube 一个顶点，导出 198 个三角形，另两个部件的网格哈希不变。多材质槽、选择隔离、坏索引、篡改记录、撤销、自动保存及原工程缺失后重开另有合成回归测试。
- `wang test tests/project_blend_digest.test.wang --native` 验证 `component_digests` 对含 256 KiB `#@vmesh1` 注释的导入脚本保留一致的 geometry/material 摘要并快速完成，同时保持 `|> material(...)` 管线分区。
- `wang test tests/blend_attribute_storage.test.wang --native` 用自包含合成版本 504 长块头工程覆盖 Blender 5.x `AttributeStorage` 布局：4 顶点/1 四边面经 position、.corner_vert、UVMap AttributeArray 导入为 4 顶点/2 三角并保留 UV，该夹具中无数据指针的 AttributeSingle 选择属性被跳过（有数据指针的受支持单值属性可通过 `custom_attributes` 解码）；截断 position 数组会被明确拒绝（2 tests）。
- 5.x 风格长块头使用合成文件（版本 500/503/504）验证块目录、SDNA、压缩、AttributeStorage 网格与全部属性元数据/有界样本；真实 Blender 5.4 工程 `40_visibility.blend`（zstd，v504）也已实测导入 5 个部件/2,404 三角（Cube/Icosphere/Quadsphere/Suzanne/Torus）并解析节点材质/Principled 因子/57 个属性/骨架 rest receipt，但仓库不提交该二进制样本，不宣称所有 5.x 工程或全部属性类型均兼容。
- 材质分组参考 Blender 的旧面字段与整型面属性间的转换。[Blender mesh_legacy_convert.cc](https://github.com/blender/blender/blob/v4.5.0/source/blender/blenkernel/intern/mesh_legacy_convert.cc)
- 结构读取依据：[Blender DNA](https://developer.blender.org/docs/features/core/dna/)、[文件写入和头部布局](https://github.com/blender/blender/blob/main/source/blender/blenloader/intern/writefile.cc)、[块头定义](https://github.com/blender/blender/blob/main/source/blender/blenloader_core/BLO_core_bhead.hh)。

## Zstandard 压缩块解码补充（2026-12）

- 解码器在 `src/BlendFile.wang` 内纯 Wang 实现：标准 Zstandard 帧头（单段/窗口描述符、1/2/4/8 字节内容大小、字典 ID 检查、内容校验和标志）、raw/RLE/压缩块（2）、raw/RLE/Huffman 字面量（单流与四流、直接权重与 FSE 压缩权重、treeless 复用）、FSE 序列表（predefined/RLE/FSE 压缩/Repeat）、序列执行（偏移、默认重复偏移 `1/4/8` 与更新规则、跨块帧内窗口历史及显式字典内容前缀）、skippable 帧跳过，以及可选的内容 XXH64 低 32 位校验。工作预算与 256 MiB 输出上限同时约束解码，损坏输入在越界前返回结构化错误。字典通过 `BlendFile.read_with_dictionary(path, dictBytes)` 传入（`BlendFile.read(path)` 等价空字典），字典上限 64 MiB；帧内匹配可回溯到字典尾部，缺失/长度不足会返回 `E_BLEND_ZSTD_COMPRESSED`（历史不足）。
- 字典 ID 与错误码：帧头 `Dictionary_ID` 非零时必须有匹配字典，否则 `E_BLEND_ZSTD_DICTIONARY`（缺字典/原始字典隐式 ID 0 与帧 ID 不匹配/格式字典头 ID 不匹配）；格式字典（魔数 `37 a4 30 ec` + 4 字节非零小端 ID）按 [RFC 8878 §5](https://www.rfc-editor.org/rfc/rfc8878.html#section-5) 解析 Huffman、偏移/匹配长度/字面量长度 FSE 表、三个小端重复偏移及内容。解析一次，每个数据帧用原表和偏移重新初始化；省略 ID 的帧也可使用显式传入的字典。截断格式头或零字典 ID 返回 `E_BLEND_ZSTD_DICTIONARY`，损坏的熵表或重复偏移不在 `1..内容长度` 返回 `E_BLEND_ZSTD_DICTIONARY_FORMAT`。按 [Zstandard 格式说明](https://github.com/facebook/zstd/blob/dev/doc/zstd_compression_format.md#dictionary-format)，帧输出少于窗口大小时允许反向匹配到整个字典内容（不含熵表），即使偏移超过窗口大小；窗口填满后只能引用窗口内历史。兼容的既有错误码：`E_BLEND_ZSTD_COMPRESSED` 表示压缩块负载损坏/截断或解码边界失败，`E_BLEND_ZSTD_CHECKSUM` 表示内容校验和缺失或不匹配，`E_BLEND_ZSTD_LIMIT` 表示超过 256 MiB 输出/窗口或工作预算，`E_BLEND_ZSTD_MALFORMED` 表示其他帧/块/头畸形。
- 格式字典互操作（Windows x64）：使用 zstd 1.5.7 对本地 `40_visibility.blend` 已解压数据分块训练 8 KiB 字典并以等级 1、3、7、12、19 重新压缩；纯 Wang AOT 的 `read_with_dictionary` 五次均读出版本 504，解压结果与 676,414 字节原始数据逐字节一致。另用 zstd 1.5.7 独立解压测试构造的非默认偏移与 treeless 夹具，247 字节与预期相同。这是本地互操作验证，不表示原始文件自带字典；仓库测试只使用自包含合成数据。
- 真实夹具验证（Windows x64，`build/blend-probe/`，不作为提交测试依赖）：`40_visibility.blend`（106,933 字节，3 个标准 zstd 帧 + 尾部 skippable 帧，解码后 676,414 字节，版本 504）经 `BlendFile.read` 成功打开，`compression=zstd`、`source_hash` 保持原压缩文件 SHA-256；解码结果与 zstd 1.5.7 参考实现逐字节一致。`BlendFile.read` 对 5.x 空占位 SDNA 结构作跳过处理后，块目录与 SDNA 均可读；`BlendMesh` 读取 `Mesh.attribute_storage`（AttributeStorage/Attribute/AttributeArray/AttributeSingle）后 `Engine.run_inspect` 与 `project import --dry-run` 成功，导入 5 个部件/2,404 三角（Cube 12、Icosphere 80、Quadsphere 192、Suzanne 968、Torus 1152），各部件保留 UV；节点材质解析为 2 节点/1 链接 Principled BSDF 因子，57 个属性元数据全部读取并有界采样，Suzanne 的 Armature 修改器以 rest identity receipt 求值（deformed_vertices=0）。生成原生工程后 `project check`/`project build` 扫描大型 `#@vmesh1` 注释脚本已改为字节索引（约 50ms）；全量 5 部件因 Suzanne 含 42 条边界边和 1 条非流形边被严格检查拦截，选择 Cube/Icosphere/Quadsphere/Torus（1,436 三角）导入后 `project check ok=true` 且 `project build --no-render` 成功生成 GLB。
- 仍然存在的限制：Zstandard 单次调用只接受一份显式字典（≤64 MiB），不会按帧 ID 搜索文件或切换字典；压缩块负载任一内部校验失败都归入 `E_BLEND_ZSTD_COMPRESSED`；最多 1024 个数据帧；Huffman 树最大深度 11 位（按 RFC 8878）；窗口/帧内容大小/输出总上限 256 MiB。Blender 5.x AttributeStorage 读取 position/.corner_vert/首层 UV/material_index 用于网格导入，并在 `custom_attributes` 报告全部属性元数据、解码支持类型的前 32 个数值样本（String/未知类型与超限部分显式跳过/截断），首个颜色属性写入 `color_layers`；legacy CustomData 仍只读取已知网格层。骨架/动作/修改器的 5.x 字段回退与补丁覆盖了常见布局（Bone arm_head/arm_tail、KeyBlock totelem、ActionLayer/ActionSlot/ActionStrip/ActionStripKeyframeData/ActionChannelBag 数组、Modifier 字段别名与 Subdivision 别名），但不保证所有 5.x 工程或全部扩展结构均可导入。`33_udim_merged.blend` 与 `gn_nested_instances.blend`（未压缩 v402/v400）的 `BlendFile.read`、`Engine.run_inspect` 与 `project import --dry-run` 均成功。

### Editable Action stacks

桌面进入 **Motion → NLA → 打开源动作**，读取 `.stack.json` 或新导入的 `.vproject`。多候选工程用“切换候选”轮换。轨道、片段、层、曲线和关键帧均可单独选择。图表显示原始曲线，视口临时播放当前角色可编译的姿态轨道。关闭面板会恢复原动作、播放位置和骨骼选择。源曲线有独立撤销与重做，按 Ctrl+S 另存栈。烘焙动作或导出缩放不会清除源曲线的未保存状态。

对新导入且可完整转换的动作，在 `blenderImport.timelines[i].source_stack` 中保留 `vbuilder.motion-stack/1`。可独立打开[示例](../examples/characters/turn.stack.json)。多候选工程先列出可编辑项，再用原始零基索引选取。

```powershell
vbuilder-cli timeline stack hero.vproject --json
vbuilder-cli timeline stack hero.vproject --candidate 2 --frame 6.5 -o source.stack.json --json
vbuilder-cli timeline stack source.stack.json --edits edits.json -o changed.stack.json --json
vbuilder-cli timeline stack changed.stack.json -o take.timeline.json --json
```

`--edits` 读取 JSON 数组。原子应用后验证片段顺序、过渡邻接、时间映射、曲线和全帧输出。失败不写文件。报告的 `sample` 直接使用原始曲线和 NLA 映射，Euler 角为弧度，四元数顺序为 WXYZ。导出时间轴使用整帧和角度。另存 `.scale.json` 获取缩放伴随文档。

```json
[
  {"action":"strip","track":0,"clip":0,"reverse":true,"influence":0.75},
  {"action":"key","track":0,"clip":0,"layer":0,"curve":0,"index":1,"key":[6,0.9,2,4,0.9,8,0.9]}
]
```

- `range` 设置 start、end、fps 或 name。每条轨道是按时间排列的片段数组。`move`、`duplicate` 指定 track 与目标序号 to，`remove` 只指定 track。
- `strip` 可修改静音 mute、reverse、mapped、use_time、cyclic、use_influence、start、end、first、last、scale、repeat、influence、blend_in、blend_out、time、mode、extend。自动映射要求总时长等于源区间长度乘缩放与重复次数。直接 Action 先设 mapped 再反播。已有 influence 控制曲线优先。
- `layer` 可改选中层的 start、end、offset、influence、mode。`key` 替换键，`insert` 在指定序号前插入，`erase` 删除键。选 layer 和 curve，或改用 control 选片段影响和时间曲线。七列依次为帧、值、插值编号（0 常量、1 线性、2 贝塞尔）、左柄 X/Y、右柄 X/Y。
- 原始 flags 沿用导入器的有效位，536870912 表示直接 Action。按启用槽和轨道保存，未求值的驱动、已被导入器排除的轨道和不支持的曲线无法恢复。每栈源键与控制键各限 65,536，最多 256 骨，区间为 0–3600 整帧，帧率为 1–120 整数。输出须为新文件。

Agent 操作 `anim.stack` 使用 `candidate` 或内嵌 `graph`，可带同样的 `edits` 数组。它会替换当前工程副本的姿态时间轴，回执提供编辑后的源图。含缩放的候选需分开处理，防止无声丢弃通道。
