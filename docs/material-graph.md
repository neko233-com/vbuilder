# 材质节点图与卡通材质（MaterialGraph）

## 同一模型的 PBR 和 NPR

在脚本里写 `material("steel", roughness=0.36, npr_style="ink")`，或通过 `material.set` 逐部件设置。Agent 的 `--shading material` 读取 PBR，`--shading cel` 按部件使用明暗分带 `cel`（默认）、平涂 `flat`、钢笔排线 `ink` 或彩色网点 `halftone`。平涂保留显式脸部光影。排线与网点固定在视口逻辑像素上，移动镜头时不会贴着 UV 移动。

静态与蒙皮 GLB 的 `extras.vbuilder_pbr.npr_style` 保存显式选择。外部引擎要实现匹配的着色器才能显示这些效果。切换预览不会更改模型或烘焙贴图。

静态和蒙皮 GLB 共用材质写入逻辑。金属度、粗糙度、透明模式、双面及发光使用 glTF 标准字段。发光强度、折射率、透射、体积、清漆、绒面、镜面反射、各向异性及虹彩使用对应的 KHR 扩展。未指定有限吸收距离时省略 `attenuationDistance`。着色分阶、脸部遮罩、头发高光和描边保留在 `materials[].extras.vbuilder_pbr` 中。

`agent bake` 发布前用锁定的 [wang-gltf](https://github.com/neko233-com/wang-gltf) 回读材质分配、附加数据及扩展。烘焙的绘制贴图可能已经包含底色和发光倍率。引擎接入时以标准字段和贴图为准，避免重复相乘。自定义风格参数需要消费端着色器解释。普通 glTF 查看器仍可使用 PBR 基础材质。

`MaterialGraph`（`vbuilder.material-graph/1`）用有向无环图描述可复用游戏材质：

- [逐像素烘焙](texture-tools.md#udim)通过 `agent texture` 的 `graph` 或桌面节点面板输出单通道 PNG。只计算所选输出及其依赖，可使用分格图片、全局 UV、绘制遮罩与动画图集。单独生成的 PNG 需要显式绑定到材质。

- 节点（21 种）：`constant_color`、`value`、`uv_coord`、`position`、贴图采样 `texture_sample`（通道、默认值、色彩空间）、遮罩 `mask`、数学 `math`（add/sub/mul/div/mod/mix/min/max/pow/abs/sqrt/floor/fract/clamp）、色带 `color_ramp`、法线贴图 `normal_map`、菲涅尔 `fresnel`、程序纹理 `checker`/`gradient`/`noise`（分形值噪声）/`brick`/`wave`（bands/rings）/`voronoi`、颜色工具 `invert_color`/`map_range`/`separate_color`（r/g/b/a）/ `combine_color` 以及 `output`；输出包含 base_color、roughness、metallic、normal、occlusion、emission、alpha、cel_bands、face_shadow_mask、hair_highlight、outline_width、emission_strength、ior、transmission、clearcoat、clearcoat_roughness、sheen、sheen_roughness、specular、anisotropy、iridescence、subsurface、normal_scale（共 23 个端口）。
- `node_catalog()`、`default_node(kind, id)`、`node_inputs_for(kind)` 与 `node_outputs_for(kind)` 公开节点元数据，供 Studio 节点编辑器与 Agent 生成有效图。输入缺失时使用节点默认值（`value`、数值/颜色参数、`math` 的 `factor/min/max`）；程序纹理优先使用已连接的 `uv` 输入，其次使用求值输入中的 `uv` 或 `position`，`position` 输出三维坐标。
- `validate(graph)` 返回带完整环路径的错误，拒绝重复节点 ID、未知节点/端口、越界连接与超限图。
- `evaluate(graph, inputs)` 在给定像素/UV/标量/贴图纹素上求值；`srgb_to_linear` 与 `linear_to_srgb` 区分颜色贴图与数据贴图；`to_material_fields` 输出渲染/导出可消费的基础 PBR 字段。
- `compile_cel(params)` 把可编辑色阶数、阴影色、描边宽度/颜色、脸部阴影遮罩、发丝高光阈值与局部覆盖校验并映射为渲染器/引擎字段。
- `describe(graph)` 返回节点、端口与公开参数摘要，便于 UI 与 Agent 查询。
- `bake_pbr(part, graph, inputs)` 将所有已连接输出解析为可重放的 `material.set` 补丁（`base_color` 写到 `color`），支持单次输入、`inputs.samples` 数组或 `inputs.uv_grid` 采样网格平均；未连接字段保持原值，`excluded` 为空数组。
- Studio「节点」工作区通过「Edit nodes」进入图编辑：添加/删除任意程序节点，点击输出端口再点击目标输入端口接线（无待接输出时点击已连接输入可断开），用调色板和步进控件编辑节点参数；「Palette preset」返回内置双色节点图，「Copy graph」复制当前 `vbuilder.material-graph/1` JSON，「Bake PBR」将当前图（包括自定义程序节点）烘焙为可撤销的 `material(...)` 阶段。校验错误在侧栏显示，预览与渲染复用同一求值器。

`tests/material_graph.test.wang` 覆盖 DAG 环检测错误链、21 种节点的目录/默认图校验、扩展数学运算、程序纹理与颜色节点求值、sRGB 转换、贴图默认值与纹素采样、卡通编译默认/覆盖/非法值；`tests/node_editor.test.wang` 覆盖 Studio 图的添加、删除、接线/断线、参数编辑与烘焙。

## 卡通材质求值与引擎参数映射

`compile_cel(params)` 的顶层参数与 `local_overrides` 行会同时映射为宿主引擎属性（`engine.properties` / 每槽 `engine_properties`）：

| `compile_cel` 字段 | 引擎属性 |
|---|---|
| `bands` (2–16) | `_Bands` |
| `shadow_color` | `_ShadowColor` |
| `shadow_strength` | `_ShadowStrength` |
| `outline_width` | `_OutlineWidth` |
| `outline_color` | `_OutlineColor` |
| `face_shadow_mask` | `_FaceShadowMask` |
| `face_shadow_threshold` | `_FaceShadowThreshold` |
| `face_shadow_softness` | `_FaceShadowSoftness` |
| `hair_highlight_threshold` | `_HairHighlightThreshold` |
| `hair_highlight_softness` | `_HairHighlightSoftness` |
| `hair_highlight_intensity` | `_HairHighlightIntensity` |
| `hair_highlight_color` | `_HairHighlightColor` |

`TextureMaterial.evaluate_cel(params, inputs)`（`vbuilder.cel-eval/1`）是确定性的离线卡通求值器，复用 `compile_cel` 的校验、缺省值和局部覆盖。`inputs` 可含 `base_color`（线性 RGB，默认 `[1,1,1]`）、`light`/`shadow_mask`/`hair`/`ndotv`（各 0–1，默认分别为 0.5/0/0/1）以及 `slot`（选择局部覆盖）。计算顺序：

1. 色阶：`band = clamp(floor(light * bands), 0, bands-1)`，`band_value = band / (bands-1)`。
2. 脸部阴影：`face_shadow = smoothstep(threshold - softness, threshold + softness, shadow_mask)`（`softness=0` 时按阈值阶跃，`shadow_mask >= threshold` 视为阴影），`face_lit = 1 - face_shadow`；`shadow_weight = shadow_strength * (1 - face_lit)`；`brightness = band_value * (1 - shadow_weight)`；`tint = lerp(white, shadow_color, shadow_weight)`；`lit = base_color * brightness * tint`。
3. 发丝高光：`hair_weight = smoothstep(hair_threshold - hair_softness, hair_threshold + hair_softness, hair)`；`color = saturate(lit + hair_color * hair_intensity * hair_weight)`。
4. 描边：若 `ndotv < outline_width`，`outline:true` 且最终 `color = outline_color`（覆盖前面的着色结果）。

输出 `ok/error/schema/slot/slot_matched/bands/band/band_value/face_shadow_mask/face_lit/shadow_weight/hair_weight/outline/base_color/color/color_srgb/outline_color/engine/engine_properties`；输入越界、未知字段、槽名非法或 `compile_cel` 参数错误返回 `ok:false` 与 `error`。`tests/texture_uv_advanced.test.wang` 覆盖色阶、阴影色、发丝高光、描边、局部槽覆盖、引擎属性以及材质图 `cel_bands/face_shadow_mask/hair_highlight/outline_width` 输出到 `to_material_fields` 的求值；桌面材质编辑器不在该模块 API 范围内。

## Groups

[清漆实例](../examples/lacquer.material.json)里，`lacquer` 引用 `finish`，面漆和边缘共享定义，但磨损值不同。打开模型、选中部件，在 **Nodes → Open graph** 打开该文件。选中实例后，**Group values** 修改当前实例的输入，**Definition** 修改共享定义，**New instance** 按组名新增实例。按住 Shift 点击多个节点，再选 **Group nodes**，跨边界连线会自动变成组端口。同一个输出的多条线共享端口。不可选中最终输出，分组后必须仍是无环图。

**Graph JSON** 可以直接修改完整文档。用 **Save graph** 保存可编辑副本，**Flatten graph** 展开所有实例。修改可撤销和重做。**Bake PBR** 写入当前部件的材质参数，**Bake PNG** 使用 UV 逐纹素计算选定通道。

- 根级 `groups` 最多包含 32 个定义。每个定义包含唯一的 `id`、`nodes`、可选的 `connections`、可选的 `inputs` 和至少一个 `outputs`。输入和输出各最多 24 个。
- 输入声明使用 `{"name":"wear","default":0.25}`，默认值可以是 −1000 到 1000 的标量或 0 到 1 的线性 RGB 三元组。内部连线使用 `"from":"inputs","from_socket":"wear"`。输出声明使用 `{"name":"rough","node":"fade","socket":"value"}`。带组图中的节点 ID 不能是 `inputs`，节点 ID、组名和端口名不能带点号或方括号。
- 实例使用 `{"id":"coat","type":"group","group":"lacquer","values":{"amount":0.375}}`。已连接的端口取连线的值，断线后优先使用实例值，最后才取定义默认值。默认值和实例值的类型必须一致。
- 图最多嵌套 8 层，共 128 个实例，展开后最多 64 个计算节点和 256 条连线。递归定义、未使用的错误定义、重名、重复接线和未知端口都会报错。展开放在像素采样之前，组由已有节点组成，不加载外部渲染器代码。

见 [Agent 操作示例](agent.md#material-graph-editing)。

## Closure

在「节点 → Open graph」打开 [velvet.material.json](../examples/velvet.material.json)，点「Surface closure」修改反射公式。用「Use in render」在模型上预览，或把图放进 `agent look` 的 `overrides[].graph`。图文件保留完整公式。输入 `null` 可恢复默认 GGX。也可用 [Agent](agent.md#material-graph-editing) 编辑并比较三个角度的数值。

图顶层的 `closure` 采用 `{"schema":"vbuilder.closure/1","nodes":[{"id":"matte","op":"base"}]}`。按顺序计算 1 至 16 个节点，每个节点用唯一的 `id` 命名，只能引用已经出现的节点。最后一个节点输出线性 RGB 的 π × BRDF，各分量限制在 0 到 1。其余节点必须参与输出。

| op | 参数 | 含义 |
|---|---|---|
| constant | value | 标量或 RGB，各分量在 −32 到 32 之间 |
| base | 无 | 乘过遮蔽、花纹和图像后的颜色 |
| roughness、metallic | 无 | 材质的粗糙度或金属度 |
| nl、nv、nh、vh | 无 | 法线 N、入射方向 L、视线 V、半角方向 H 之间的点积，限于 0 到 1 |
| one_minus、saturate | a | 用 1 减去输入，或限制在 0 到 1 |
| add、sub、mul、min、max | a、b | 逐分量计算，运算结果限于 −32 到 32 |
| pow | a、b | 底数限于 0 到 1，指数下限 0.001 |
| mix | a、b、factor | 在 a 和 b 之间插值，factor 限于 0 到 1 |

在[水晶示例](../examples/crystal.material.json)中，`closure.volume_absorption` 和 `closure.volume_emission` 分别引用吸收和发光节点。系数为 0 到 32 的线性 RGB，单位距离采用 Look 归一化后的场景单位。进入透射介质时采样颜色及入射角，每一段内保持常量。吸收系数与材质覆盖值相加，直射光阴影也计算吸收。沿折射路径累积自发光。材质需要正透射率。

[雾玻璃](../examples/mist.material.json)用 `volume_scattering` 指定 RGB 散射系数。只有这条分支可以读取 `position`（归一化场景坐标）和 `height`（三个通道均取 Z）。`agent graph` 会返回三个采样位置及其散射系数。每个折射和阴影线段等分为八格，在格中心计算消光。折射路径按面积光中心估计单次各向同性散射，未计算光源到采样点的遮挡和多次散射。

最后一个节点控制不透明表面的直接光和余弦采样的间接光。可选的 `closure.transmission` 指向一个节点 ID，输出一次穿过界面后的线性 RGB 透过率，各分量限于 0 到 1。参见[护目镜示例](../examples/visor.material.json)。材质图输出或 Look 覆盖项须提供正的 `transmission`，显式覆盖优先。渲染器按介质折射率和菲涅耳项决定反射或折射，仅在折射时乘入透过率。封闭镜片的进出界面分别计算，内部吸收另按距离处理。

折射时 `nl`、`nv` 是出射和入射方向与几何法线夹角的余弦绝对值，`nh` 和 `vh` 使用采样微表面法线。直达光阴影近似沿直线穿过界面，取 `nl = nv = vh`、`nh = 1`。Agent 探针同样使用这个约定。省略透射输出时沿用无色界面。

着色器只解释经过校验的数据，不运行用户代码。公式允许风格化的非互易响应。导出 PBR 系数和贴图时保留静态输出，单独保存原图以便再编辑。
