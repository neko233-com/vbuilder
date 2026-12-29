# 材质节点图与卡通材质（MaterialGraph）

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
