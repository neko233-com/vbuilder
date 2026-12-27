# glTF 场景分析、统一导入前报告与可复原来源

`GltfScene`（`vbuilder.gltf.scene/1`）分析 glTF 2.x/GLB 的节点图与资源依赖，不把 URI 当作文件权限；`BlendProject` 在静态可编辑导入中把结果写入工程清单。

## 分析与统一导入前报告（VB-063）

`GltfScene` 公开接口：

| 接口 | 说明 |
|---|---|
| `analyze(model, paths)` / `analyze_text(text, paths)` / `analyze_bytes(data, paths)` | 节点图、矩阵、材质槽、贴图、依赖与损失分析。`paths` 为显式 `--images` 本地路径 JSON 数组；`analyze_bytes` 接受 GLB 或 JSON 字节并校验 GLB 头/长度/JSON 块。 |
| `preimport(model, paths, options)` / `preimport_text(text, paths, options)` / `preimport_bytes(data, paths, options)` | 返回统一报告 `vbuilder.import.report/1`；`import_report` 为 `preimport` 别名。 |
| `option_catalog()` / `selected(options)` | 可选处理方式清单与规范化后的选择。 |
| `identity()` / `mul` / `trs` / `apply_point` / `invert_affine` | 列主序 4×4 矩阵工具。 |

- 解析 `nodes` 的 `matrix` 或 TRS（四元数 x,y,z,w，校验单位长度与仿射末行）；列主序相乘得到世界矩阵；多父、越界、混合 TRS/matrix、非单位四元数、场景越界和循环返回带节点链的 `node cycle: ...` 等错误。
- 输出每个节点的 `index/node/name/parent/children/depth/mesh/mesh_name/local`、`local_matrix`、`world_matrix` 及 `translation/rotation/scale/matrix`；`scenes`、`scene`、`roots`、`materials`（名称数组）、`material_records`（PBR 因子、`texture_bindings` 的 role/texture/image/uri/filename/resolved/sha256/mime）、`texture_records`、`all_images`、`meshes[].primitives`（material、material_name、attributes、morph_targets）与 `losses`（动画、蒙皮、相机、形变目标、额外属性、非三角图元、贴图数量）。
- `instance_groups` 按网格汇总引用节点并标记 `shared:true`；`instances` 为节点实例数。
- `unresolved_images` / `images` / `image_files` / `image_hashes` 保留原有逐图状态；`dependencies` 列外置 BIN/图片依赖，`missing_dependencies` 只列未解析且非嵌入的依赖（包含精确文件名）。
- 外置 `images[].uri` 只有通过显式 `--images JSON` 列出同基名本地 PNG/JPEG 时才读取；校验大小（≤64 MiB）、PNG/JPEG 签名与 SHA-256。拒绝绝对路径、父目录、查询/片段和驱动器名；`data:` 或 `bufferView` 图片列为嵌入未提取，嵌入图片不会冒充侧车。

统一报告 `vbuilder.import.report/1` 字段：

- `schema/ok/ready/format/error`：结构合法为 `ok`；按所选选项可继续导入为 `ready`（仅缺少被 `--drop-textures` 忽略的外部贴图时仍可为 true）。
- `orientation`：`source_up:"Y"`、`target_up:"Z"`、`handedness:"right"`、`conversion`、`axis_map:"(x, -z, y)"`、`rotation_degrees:[90,0,0]`；OBJ/Blend 为 Z-up 源。
- `unit`：`source/target/unit_scale/scale_to_meters/scale_source`；glTF 默认米，读取 `asset.extras.unit_scale`。
- `objects` / `object_count`：网格节点（或回退网格）的名称、节点、父子、局部/世界矩阵、primitives、材质槽与 `shared` 标记。
- `skeleton`（present/skins/joints/retained）、`animation`（present/count/names/channels/retained）、`textures`（present/images/textures/external/embedded/resolved/unresolved/records/material_bindings）。
- `missing_dependencies`：`kind/uri/filename/resolved/embedded/reason`，被选项忽略的条目带 `ignored_by_option:true`。
- `will_lose` 与 `will_lose_keys`：动画、蒙皮、形变、相机、额外属性、材质贴图绑定、嵌入图片、节点变换烘焙、共享实例扁平化、扩展、非三角图元等，逐项带 `selected_option`；不再静默丢数据。
- `options.selected` 与 `options.available`：可选方式包括 `--static`（默认世界空间快照）、`--rigid`、`--mesh-only`、`--drop-animation`、`--drop-skeleton`、`--drop-textures`、`--drop-cameras`、`--keep-hierarchy`。

`BlendProject.preflight(path, options)` 构造同一套静态 dry-run 报告（`options` 可含 `buffers`/`images` 路径数组及上述布尔选项）。`project import --static --dry-run --json` 的报告额外在顶层镜像 `preimport`（以及 `import_report`）的 `orientation/unit/objects/skeleton/animation/textures/missing_dependencies/will_lose/options`，保留既有 `vbuilder.project.import/1` 字段。`agent import`/其他调用方可在写盘前读取同一报告并选择处理方式。

## 外置 glTF + BIN + 相对贴图（VB-065 / P08）

```powershell
vbuilder-cli project import models/hero.gltf --static --buffers '["models/hero.bin"]' --images '["art/hero.png"]' --dry-run --json
vbuilder-cli project import models/hero.gltf --static --buffers '["models/hero.bin"]' --images '["art/hero.png"]' --expect-source SOURCE_SHA256 -o build/Hero.vproject --json
# 允许无外置贴图的仅网格导入：
vbuilder-cli project import models/hero.gltf --static --buffers '["models/hero.bin"]' --drop-textures --dry-run --json
```

- `--buffers` 以外置 `.bin` 的原始顺序提供显式本地路径，基名必须与 URI 尾名一致；`data:` 内嵌 buffer 可与相对 `.bin` 混用。缺失 BIN 侧车以 `E_READ` 拒绝并在消息中保留精确文件名/URI。
- 存在外置相对贴图但未提供 `--images` 时默认拒绝，错误含精确贴图文件名；显式提供 `--drop-textures`（别名 `--drop-images`、`--allow-missing-images`）才允许继续。`--images` 与 `--drop-textures` 互斥。提供 `--images` 时数量/基名不符、缺文件、签名不符或重复基名都会失败，且不写清单。
- 提供 `--images` 时，`source_sha256` 绑定 JSON、显式 BIN 与图片散列（`Crypto.Sha256("vbuilder.gltf-images/1:"+...)`）；发布前再次校验源文件、BIN 与图片散列。
- 解析后的图片复制到新工程的 `<name>.textures/<leaf>`；清单 `meshImport.textures[]` 记录 `uri/file/filename/sha256/bytes/mime/image_index/material_slots/material_names`。源绝对/显式路径不进入清单：`gltf_scene.image_files` 被清空，`images/all_images/unresolved_images` 去除 `path` 字段。
- 清单 `meshImport.source_scene` 保存节点父子、局部/世界矩阵、`material_slots`、`material_names`、`meshes[].part_instances`、`instance_nodes`、`shared`、`primitives[]`（node/mesh/primitive/material/material_name/part/snapshot）、`textures` 与未解析提示；`meshImport.parts[]` 与 `gltf_scene.material_records` 保存部件—节点—图元—材质槽对应。`.vbuilder` 脚本使用内嵌 `mesh_snapshot`，清单和贴图均为工程相对路径，整目录（含空格/中文路径）移动后可直接重开，原始输入与图片散列保持不变。

## GLB 场景结构保留与再导出（VB-066）

- 静态导入不只有合并三角面：`source_scene.nodes` 保留完整节点图（含无网格父节点）、局部矩阵与 TRS；`source_scene.meshes` 保留按网格归组的 `part_instances`、`instance_nodes`、`parts`、`shared` 与 `material_names`；多图元共享网格成为带唯一部件名的独立可编辑世界空间快照，并通过 `mapping[].node/mesh/primitive/material_slot/material_name/source_index` 与 `instance` 建立双向对应。
- 可编辑几何仍是世界空间第一 UV 层的 `mesh_snapshot`（材质保留名称与 PBR 因子）；节点层级、实例与材质槽是可在清单与 `meshImport.gltf_scene` 中检查/迁移的来源记录，而非实时求值图层。
- 再导出 `BlendProject.reexport_scene(manifest_path, output_path)` 从工程清单与当前脚本部件重建新的 `.glb`/`.gltf`（仅接受不存在的新路径）：保留原节点层级/局部变换、材质槽与多图元/多材质映射；相同局部几何与材质槽序列的共享实例合并回同一 glTF 网格引用，若某实例被单独编辑成不同局部几何则拆分为独立网格以保持几何正确。返回 `vbuilder.gltf.reexport/1`：`ok/output/nodes/meshes/materials/parts/shared_meshes`。输出可由 `Formats.parse_glb` 重新读取并恢复同样结构。

## 验证

```powershell
& ./build/wang-toolchain/release/wang.exe check src/GltfScene.wang
& ./build/wang-toolchain/release/wang.exe check src/BlendProject.wang
& ./build/wang-toolchain/release/wang.exe test tests/gltf_scene_import.test.wang --native
& ./build/wang-toolchain/release/wang.exe test tests/gltf_scene.test.wang --native
& ./build/wang-toolchain/release/wang.exe test tests/editable_import.test.wang --native
& ./build/wang-toolchain/release/wang.exe test tests/intake.test.wang --native
```

`tests/gltf_scene_import.test.wang` 覆盖：外置 `.gltf`+相对 BIN+内嵌 data buffer+相对贴图端到端导入、缺失侧车精确文件名、复制/校验贴图、中文空格目录移动重开、结点/材质/贴图对应与原始散列不变；多图元多材质共享 GLB 实例、局部矩阵、清单元数据与再导出；GLB/glTF/OBJ/malformed 统一导入前报告与 `--rigid`/`--mesh-only`/`--drop-textures` 选择。
