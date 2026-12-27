# 共享交付模型（vbuilder.delivery.model/1）

`src/DeliveryModel.wang` 提供一个**纯 Wang、无文件/进程/GPU I/O** 的共享资产交付模型：把静态网格、材质与贴图图集引用、蒙皮/关节/权重、形态目标（morph targets）、动作片段/采样以及引擎导出配方元数据统一到一个带版本号的 JSON 结构中。静态、投射贴图、蒙皮和动画等导出路径共享同一份快照，不再各自维护会丢字段的私有清单。

- 实现在 `src/DeliveryModel.wang`，只依赖 `Core`、`EditJson`、`SceneDoc`。
- 模型 schema：`vbuilder.delivery.model/1`。
- 测试：`tests/delivery_model.test.wang`（9 个 `@Test`）。
- 所有函数只处理传入的 JSON / `core.Mesh` 元数据或文本，不读写磁盘；保存/加载以 JSON 文本形式交给调用方。

## 1. 快速示例

最小静态模型（可选字段由规范化补默认值）：

```json
{
  "schema":"vbuilder.delivery.model/1",
  "name":"crate",
  "version":"1.0.0",
  "meshes":[{
    "id":"body",
    "material":"clay",
    "positions":[0,0,0, 1,0,0, 0,1,0],
    "indices":[0,1,2]
  }],
  "materials":[{"id":"clay","base_color":[0.8,0.2,0.1]}]
}
```

完整模型可同时包含 `uvs`、`normals`、`morph_targets`、`textures`（含图集区域）、`skins`（关节+逐顶点权重）、`animations`（片段+采样轨道+形态权重）和 `export` 配方。

## 2. 结构

### 2.1 根对象

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `schema` | string | 是 | 固定为 `vbuilder.delivery.model/1` |
| `name` | string | 是 | 非空标签（`label`：无首尾空白、≤256 字节、无控制字符） |
| `version` | string | 是 | 资产版本标签，例如 `1.2.0` |
| `unit` | string | 否 | `m`/`cm`/`mm`，默认 `m` |
| `meshes` | array | 是 | 1..256 个网格；内联几何或引用网格 |
| `materials` | array | 否 | 最多 256 个材质，默认空数组 |
| `textures` | array | 否 | 最多 1024 个贴图/图集记录，默认空数组 |
| `skins` | array | 否 | 最多 64 套蒙皮，默认空数组 |
| `animations` | array | 否 | 最多 64 个动作片段，默认空数组 |
| `export` | object | 否 | 引擎导出配方元数据，缺省值见 2.7 |

未知字段一律报错（`unknown field: ...`）。有效标识符（id）都必须非空且唯一。

### 2.2 网格 `meshes[]

**内联几何**字段：

| 字段 | 说明 |
| --- | --- |
| `id` | 唯一网格 id |
| `material` | 必须引用已声明材质 id |
| `positions` | 扁平 `[x,y,z,...]`，3..100000 个顶点，有限数 |
| `indices` | 扁平 `[i0,i1,i2,...]`，1..100000 个三角面，长度 3 的倍数，整数且在顶点范围内 |
| `normals` | 可选，逐顶点 3*N 个有限数，每顶点必须为单位长度（误差 0.001） |
| `uvs` | 可选，**角点域**（按三角形角点展开，长度 = `2 * indices.Len()`，与 `Core.Mesh` 的角点 UV 对齐） |
| `skin` | 可选，引用 `skins[].id`；该蒙皮必须声明对应网格的权重组 |
| `morph_targets` | 可选，最多 32 个形态目标（见下） |

形态目标：`{ "id": "...", "positions": [dx,dy,dz,...], "normals": [可选] }`；`positions` 长度必须为 `3*N`，`normals` 若提供长度同样为 `3*N`，id 在网格内唯一。

**引用网格**（用于 LOD/资产清单等延迟几何）：必须且只能包含 `id`、`material`、`source`（非空来源标签）和 `triangles`（1..100000000 的整数）；不能再携带 `positions`/`indices`/`normals`/`uvs`/`skin`/`morph_targets`。引用网格不能绑定蒙皮权重。引用网格不检查外部文件内容，只记录来源和面数。

### 2.3 材质 `materials[]

| 字段 | 默认 | 约束 |
| --- | --- | --- |
| `id` | 必填 | 唯一 |
| `name` | 等于 `id` | 非空标签 |
| `base_color` | `[0.72,0.74,0.78]` | 3 个 `[0,1]` 数字（sRGB 外观即可，不在此转换空间） |
| `metallic` | `0.15` | `[0,1]` |
| `roughness` | `0.5` | `[0,1]` |
| `alpha_mode` | `opaque` | `opaque`/`cutout`/`blend` |
| `alpha_cutoff` | `0.5` | `[0,1]` |
| `double_sided` | `false` | bool |
| `textures` | `{}` | 通道到贴图 id 的映射；允许通道：`base normal roughness metallic occlusion emission alpha mask projection`；每个值必须引用已声明贴图 id |

### 2.4 贴图/图集 `textures[]

| 字段 | 默认 | 约束 |
| --- | --- | --- |
| `id` | 必填 | 唯一 |
| `file` | 必填 | 同目录 PNG 文件名：非空标签、以 `.png` 结尾（大小写不敏感）、不接受路径分隔符、`..`、Windows 非法字符、首尾点 |
| `width` / `height` | `0` | `0..16384` 整数；0 表示未声明尺寸 |
| `color_space` | `srgb` | `srgb`/`linear` |
| `atlas` | `false` | bool |
| `regions` | `[]` | 最多 256 个 `{id,x,y,w,h}`：id 唯一，`x/y` 为 `0..16384` 整数，`w/h` 为 `1..16384` 整数；若 width/height > 0，区域不能越界 |

`material.textures.projection` 引用图集贴图，配合 `export.path = "projected_texture"` 表达投射贴图路径；图集区域用 `regions` 描述，不在此解析 PNG 字节。

### 2.5 蒙皮 `skins[]

`{ "id": "...", "joints": [...], "weights": [...] }`

- `joints`：1..128 个关节，字段 `id`（唯一）、`parent`（空字符串或已声明关节 id）、可选 `inverse_bind`（16 个有限数）。父子关系必须无环；关节顺序有意义（权重索引引用它）。
- `weights`：最多 64 个绑定项 `{ "mesh": "...", "joints": [[j0,j1,j2,j3],...], "weights": [[w0,w1,w2,w3],...] }`：
  - `mesh` 必须是已声明的内联网格（引用网格不能带权重），同一蒙皮内每个网格只能绑定一次，且该网格的 `skin` 必须等于此蒙皮 id。
  - `joints` 与 `weights` 的行数都必须等于网格顶点数；每行严格 4 项。
  - 关节索引为 `0..joints.Len()-1`；权重为 `[0,1]` 且每行和为 1（容差 0.001）；同一顶点不允许重复的正权重关节影响。
  - 每个声明了 `mesh.skin` 的网格都必须有对应权重组，且每条权重组必须指向声明了该蒙皮的网格。

### 2.6 动作 `animations[]

| 字段 | 默认 | 约束 |
| --- | --- | --- |
| `id` | 必填 | 唯一 |
| `skin` | 无 | 可选蒙皮 id；只要采样含 `tracks` 就必须提供有效蒙皮 |
| `fps` | `30` | `1..240` 整数 |
| `duration` | 必填 | 正数，≤86400 |
| `loop` | `false` | bool |
| `root_motion` | `false` | bool |
| `samples` | `[]` | 0..4096 个采样；0 个采样允许仅保存片段元数据（例如从运行时资产清单转换） |

每个采样：`{ "time": F, "tracks": [...], "morph_weights": [...] }`

- `time`：`[0,duration]` 有限数；采样时间必须严格递增。
- `tracks`：最多 128 条，每条 `{ "joint": "关节 id", "translation"?: [3], "rotation"?: [x,y,z,w], "scale"?: [3] }`：
  - 同一采样内关节不能重复；`joint` 必须存在于动画引用的蒙皮关节表；
  - 至少提供 `translation`/`rotation`/`scale` 之一；
  - `rotation` 四元数长度必须接近 1（误差 0.001）；`scale` 三个分量都不能为 0（`|s| ≥ 1e-12`）。
- `morph_weights`：最多 128 条 `{ "mesh", "target", "weight" }`；网格与形态目标必须存在，`weight` 在 `[0,1]`，同一采样内 `(mesh,target)` 不能重复。

### 2.7 导出配方元数据 `export`

| 字段 | 默认 | 取值 |
| --- | --- | --- |
| `format` | `glb` | `glb gltf fbx dae usda obj stl ply bvh timeline material` |
| `target` | `gltf` | `unity ue5 godot blackengine gltf blender` |
| `path` | `static` | `static projected_texture skinned animated` |
| `unit` | 根 `unit` | `m cm mm` |
| `scale` | `1.0` | 正数，≤1000000 |
| `pivot` | `origin` | `origin floor center center_xz` |
| `forward_fix` | `0` | `0 90 180 270` |
| `root_motion` | `preserve` | `preserve in_place extract` |
| `winding_flip` | `false` | bool |
| `up_axis` | `y` | `y z` |
| `handedness` | `rh` | `rh lh` |
| `texture_mode` | `embedded` | `embedded external atlas_projection` |
| `fps` | `30` | `1..240` 整数 |

导出配方只记录意图/元数据，不在本模块内执行坐标变换或写出文件。

## 3. 校验与错误

`validate(model) -> json` 返回 `vbuilder.delivery.model.validation/1`：

```json
{
  "schema":"vbuilder.delivery.model.validation/1",
  "ok":true,
  "code":"",
  "errors":[],
  "counts":{
    "meshes":1,"materials":1,"textures":2,"skins":1,"joints":3,
    "animations":1,"samples":2,"morph_targets":2,"triangles":4,"vertices":4
  },
  "digest":"<64位十六进制 SHA-256>"
}
```

- `ok=false` 时 `code` 为 `E_MODEL`，`digest` 为空字符串；`errors` 最多保留 32 条。
- 错误带精确路径与原因，例如：
  - `model: expected an object`、`model.schema: expected vbuilder.delivery.model/1`、`model: unknown field: extra`
  - `meshes[0].indices[2]: index 9 out of range [0,2]`、`meshes[0].uvs: expected 6 numbers, got 2`
  - `meshes[0].material: unknown material: ghost`
  - `textures[0].file: expected a sibling PNG filename`、`textures[0].regions[0]: region exceeds texture width`
  - `skins[0].joints[0].parent: parent cycle at root`
  - `skins[0].weights[0].weights[0]: weight sum must be 1`、`skins[0].weights[0].joints[1][2]: index 9 out of range`
  - `animations[0].samples[1].time: sample times must be strictly increasing`
  - `animations[0].samples[0].tracks[1].rotation: rotation quaternion must be unit length`
  - `animations[0].samples[0].morph_weights[0].target: unknown morph target: ghost`
  - `export.path: expected static, projected_texture, skinned or animated`

`counts.triangles` 对引用网格累加其声明 `triangles`，`counts.vertices` 只统计内联顶点。

## 4. 规范化与基准摘要

- `canonicalize(model) -> json`：校验通过时返回补齐默认值、固定字段顺序、排序无序集合后的规范模型；校验失败返回 JSON `null`。
- `digest(model) -> string`：返回规范模型 `Json.Stringify` 的 `Crypto.Sha256` 十六进制串（64 字符）；模型无效时返回空字符串。
- `to_json(model) -> string`：返回规范 JSON 文本（无尾换行）；无效返回空字符串。
- `save_text(model) -> string`：同 `to_json` 但带一个尾换行；无效返回空字符串。
- `load_text(text) -> json`：解析并校验保存文本，返回 `vbuilder.delivery.model.load/1`：`{ok, code, errors, digest, model}`。文本不是 JSON 对象/语法不合法时 `code="E_JSON"`；模型校验失败时 `code="E_MODEL"` 并带校验错误；成功时 `model` 为规范模型且 `digest` 与源模型一致。

规范化规则：

- 默认值全部显式化（`textures`/`skins`/`animations` 缺失归一为空数组，`export` 缺失归一为默认配方，材质/贴图/动作默认字段显式写入）。
- 所有浮点数组按 `float64` 归一，索引/整数按 `int64` 归一；因此 JSON 中 `1` 与 `1.0`、对象键顺序不同都不会改变摘要。
- 按 id 排序的无序集合：`meshes`、`materials`、`textures`、`skins`、`animations`、`meshes[].morph_targets`、`skins[].weights`、`textures[].regions`；采样内 `tracks` 按 `joint` 排序，`morph_weights` 按 `(mesh,target)` 排序。材质 `textures` 键按固定通道顺序输出。
- **保持原序（有语义）**：网格顶点/索引/法线/UV 角点数组、`skins[].joints`（权重索引引用关节序号）、`animations[].samples`（时间递增）、`weights` 的逐顶点行。
- 摘要只依赖规范内容；对象键顺序、无语义集合顺序变化保持同一摘要，任意权重、时间、几何、贴图等语义值变化摘要都会变化。

## 5. 构建器与转换器

| 函数 | 输入 | 行为 |
| --- | --- | --- |
| `schema_name()` | 无 | 返回 `vbuilder.delivery.model/1` |
| `mesh_from_core(m, id, material)` | `core.Mesh` | 生成内联网格：位置、三角形、`Core.Mesh` 角点 UV（仅当长度匹配 3*面数）、材质 id；不自动算法线 |
| `material_from_core(m)` | `core.Mesh` | 用 `mat_name`/颜色/`metallic`/`roughness` 生成 opaque 材质 |
| `from_core_meshes(name, parts, path)` | `List<core.Mesh>` | 组装完整静态模型；同名材质保留首次定义，重名网格加后缀保证唯一；`path` 非法/空回退 `static` |
| `from_scene_doc(doc)` | `vbuilder.scene-doc/1` | 校验场景文档，跳过不可见/排除导出的对象，按对象世界矩阵烘焙几何，`material_override` 优先，顶点域 UV 展开为角点域；若没有可见网格对象则回退导入文档中的全部网格；导出配方 `path=static, up_axis=z`；非法文档返回 `null` |
| `from_runtime_asset(manifest)` | `vbuilder.runtime.asset/1` 或 `assembled/1` | 映射材质 PBR 字段与存在贴图（跳过 `present:false`，按文件名去重，id=文件名），动作元数据转为 `samples:[]` 片段，LOD 层网格名转为引用网格（`source=网格名`、`triangles=面数`），记录目标引擎；非对象/错误 schema 返回 `null` |

转换器返回的结构仍需调用 `validate`（例如运行时清单缺少 `lod_groups` 网格引用时会得到校验错误）；转换器不会伪造未提供的几何或动作关键帧。

## 6. 导出路径统一投影

`project(model, path) -> json` 从**同一份完整快照**生成指定导出路径的投影视图（`vbuilder.delivery.model.projection/1`）：

```json
{
  "schema":"vbuilder.delivery.model.projection/1",
  "ok":true,
  "code":"",
  "errors":[],
  "path":"skinned",
  "model_digest":"源快照摘要",
  "projected_digest":"投影模型摘要",
  "capabilities":{"static":{"present":true,"retained":true},"...":{}},
  "retained":["static","texture","skinned","morph"],
  "dropped":["animated"],
  "losses":["animated"],
  "model":{ "...": "路径投影后的有效 vbuilder.delivery.model/1 模型" }
}
```

| 路径 `path` | 具备的能力（若源模型存在） | 投影时丢弃并列入 `losses` 的能力 | 说明 |
| --- | --- | --- | --- |
| `static` | `static` | `texture`、`skinned`、`animated`、`morph` | 保留几何、UV、材质因子；剥离贴图引用/贴图数组、蒙皮、形态目标、动作 |
| `projected_texture` | `static`、`texture` | `skinned`、`animated`、`morph` | 保留 UV、图集/贴图记录与材质贴图通道（含 `projection`） |
| `skinned` | `static`、`texture`、`skinned`、`morph` | `animated` | 保留蒙皮/关节/权重、形态目标、贴图与材质 |
| `animated` | `static`、`texture`、`skinned`、`animated`、`morph` | 无 | 保留快照全部能力；源 `export.path` 已是 `animated` 时投影摘要与源摘要相同 |

规则：

- 所有投影共享输入的 `model_digest`；`model.export.path` 被设为所选路径，其余导出配方元数据保留。
- `retained` 只列出「源模型确实存在且路径支持」的能力；`dropped`/`losses` 只列出「源模型存在但路径不消费」的能力；源模型不存在的能力不会误报为损失。
- 路径支持的属性不会静默丢失：投影会保留该路径能力内的所有字段并再次通过 `validate`；被放弃的能力在 `capabilities`、`dropped` 与 `losses` 中显式说明。
- 无效模型返回 `E_MODEL`（带校验错误）；未知路径返回 `E_PATH`。`projected_digest` 是投影模型规范化后的摘要。

## 7. 目标格式损失报告

`loss_report(model, format) -> json` 返回 `vbuilder.delivery.model.losses/1`，把五个能力 **static / texture / skinned / animated / morph** 与目标导出格式对齐。能力状态分三档：

- `retained`：格式路径直接保留该能力（`detail` 为 `mesh` 或 `geometry_only`）。
- `conditional`：只有使用对应专用导出路径/附加条件时才保留，`detail` 给出条件标签。
- `lost`：格式路径不保留该能力。

`detail` 与现有 `delivery losses FORMAT` 的标签语义一致：

| 格式 | static | texture | skinned | animated | morph |
| --- | --- | --- | --- | --- | --- |
| `glb` | retained: `mesh` | conditional: `explicit_atlas_export_only` | conditional: `requires_animated_or_bound_export` | conditional: `requires_animated_or_bound_export` | conditional: `requires_animated_or_bound_export` |
| `gltf` | retained: `mesh` | lost | conditional: `requires_animated_or_bound_export` | conditional: `requires_animated_or_bound_export` | conditional: `requires_animated_or_bound_export` |
| `fbx` | retained: `mesh` | lost | conditional: `requires_skeletal_fbx_export` | conditional: `requires_skeletal_fbx_export` | lost |
| `dae`/`usda`/`obj`/`stl`/`ply` | retained: `geometry_only` | lost | lost | lost | lost |
| `bvh` | lost | lost | lost | conditional: `skeletal_channels_only` | lost |
| `timeline` | lost | lost | lost | conditional: `authored_channels_require_matching_rig` | conditional: `authored_channels_require_matching_rig` |
| `material` | lost | conditional: `requires_declared_png_files` | lost | lost | lost |

返回字段：

- `format`、`model_digest`、`scope`（说明这是 VBuilder 写出能力矩阵，不代表目标引擎兼容性）。
- `features`：能力 -> `detail` 标签；`status`：能力 -> `retained/conditional/lost`。
- `capabilities`：能力 -> `{present, status, detail, kept}`；`present` 表示该能力是否实际存在于输入模型。
- `retained`、`conditional`、`lost`：格式层的三组能力列表（不依赖输入内容）。
- `losses`：输入模型**实际会丢失**的能力（`present && status=="lost"`）；`conditional_present`：输入模型存在且需要条件导出的能力。
- 无效模型返回 `E_MODEL`；未知格式返回 `E_FORMAT`（错误信息列出全部支持格式）。

## 8. 保存/加载与测试

JSON 往返：

```wang
let text = dm.save_text(model);
let loaded = dm.load_text(text);
// loaded.ok == true, loaded.digest == dm.digest(model),
// loaded.model 通过 validate 且 to_json(loaded.model) == dm.to_json(model)
```

测试覆盖（`tests/delivery_model.test.wang`）：

1. 最小静态模型校验、规范化、静态投影与基本损失报告。
2. 完整「蒙皮 + 动画 + 贴图/图集 + 形态目标」模型校验与计数。
3. 同一完整快照的 static / projected_texture / skinned / animated 四路径投影：共享源摘要、逐路径保留能力与损失、投影模型仍通过校验，动画路径不丢任何能力。
4. 摘要确定性/顺序无关：键顺序、材质/贴图/网格/动作/形态目标/图集区域/轨道/形态权重顺序变化摘要不变，语义值变化摘要变化。
5. 校验精确路径错误：schema/未知字段/重复 id/越界索引/UV 长度/材质与贴图引用/图集越界/权重和/关节越界/关节环/引用网格约束/动画时间与四元数/形态目标/导出配方。
6. 各格式损失矩阵与文档一致，含 `E_FORMAT`/`E_MODEL`。
7. 转换器：`Core.Mesh` -> 模型、`vbuilder.scene-doc/1` -> 模型（世界变换与 UV 展开）、`vbuilder.runtime.asset/1` -> 模型（材质/贴图/引用网格/动作元数据）。
8. JSON 保存/加载往返（摘要与规范文本一致）与错误输入（`E_JSON`/`E_MODEL`）。

验证命令（仓库根目录）：

```powershell
.\build\wang-toolchain\release\wang.exe check src\DeliveryModel.wang
.\build\wang-toolchain\release\wang.exe check tests\delivery_model.test.wang
.\build\wang-toolchain\release\wang.exe test tests\delivery_model.test.wang --native
```

`wang check` 必须输出 `ownership: ok (single-owner model)`；本模块不修改调用方传入的 JSON 或 `Core.Mesh`。
