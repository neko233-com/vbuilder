# 统一场景文档（SceneDoc）

`SceneDoc`（`vbuilder.scene-doc/1`）是纯数据、可 JSON 序列化的场景求值模型，覆盖持久对象 ID、层级局部/世界矩阵、集合与显示层、链接网格实例、原点/枢轴/3D 游标、非破坏修改器栈、骨架与关键帧依赖图、增量求值缓存和对象安装/变换操作。它与现有世界空间 `sceneObjects` 元数据并存，用于逐步取代“每次从渲染三角形猜回对象/面”的路径。

模块 `src/SceneDoc.wang` 不直接打开窗口或读取文件；桌面/CLI/测试共享其数据与变换规则。文档可直接 `Json.Stringify` / `Json.Parse` 保存与重载，游标（`cursor`）、修改器（`modifiers`）、骨架（`rig`）与修改器应用撤销栈（`stack_undo`）都是普通 JSON 字段，重载后原样保留。

## 大型场景

一个场景文档最多容纳 10,000 个对象和 10,000 份网格。每份网格最多 1,600,000 个顶点、4,000,000 个三角面和 24,000,000 个 UV 分量。可选的 `pbr` 字段保存通过 `PbrMaterial.validate_text` 校验的材质 JSON 字符串。文件读写、目标格式和 GPU 的限制分别计算。

桌面对象列表只保留每个部件的名称、枢轴和三点代理。保存场景及导出时使用完整网格。重建时按部件名匹配原有 ID 和局部变换，整表校验通过后才替换当前场景。校验和层级报告按 ID 建立索引，沿父链迭代计算世界矩阵，允许子对象排在父对象前面。批量导出应在已校验的 `objects` 数组上使用 `SceneDoc.world_matrices`，结果按原行序排列。父节点缺失、循环引用或变换溢出会使整批计算失败。

## 对象、集合与变换（既有能力）

- **对象与 ID**：对象字段包括 `id`、`name`、`kind`（mesh/empty/camera/light）、`mesh_id`、`parent`、`local`（平移、XYZ 度旋转、缩放）、`visible`、`frozen`、`collection`、`export_excluded`、`material_override`、`locators`。重命名、列表重排不改变 `id`；父子循环返回完整引用链。
- **矩阵与重挂**：`world_matrix(doc,id)`/`world_of` 沿父链合成列主序 4x4 矩阵，支持旋转父级、负缩放和非等比缩放；`reparent(doc,id,parent,keep_world)` 在 `keep_world=true` 时重算局部矩阵保持世界外观，`false` 保留局部值。
- **原点与冻结**：`move_origin(doc,id,new_origin_world)` 只移动对象原点/枢轴而不动世界外观；`apply_transform(doc,id)` 将旋转与缩放烘入网格数据、清理局部旋转/缩放并保持世界外观及子级关系。
- **集合与实例**：`set_collection` / `set_collection_state` / `collection_state` 统一管理隐藏、冻结、排除导出与隔离；`create_instance` 共享 `mesh_id`，`override_material` 仅覆写实例，`make_unique` 克隆网格负载后不再联动。

## 3D 游标（VB-054 / F06）

- 文档顶层可选字段 `cursor`：`{"position":[x,y,z],"rotation":[rx,ry,rz]}`，默认均为 `[0,0,0]`；`validate` 严格检查对象形状、向量长度与有限数值，畸形游标会被拒绝。
- API：`get_cursor(doc)` / `get_cursor_3d(doc)`、`set_cursor(doc,position)`、`set_cursor_3d(doc,position,rotation)`、`move_cursor(doc,delta)`、`reset_cursor(doc)`。非法向量、非数值或越界值返回错误字符串且不改文档。
- 原点/枢轴操作：`move_origin_to_cursor(doc,id)` 复用 `move_origin` 把对象原点移到游标并保持所有世界顶点/子级不变；`set_pivot_to_cursor(doc,id)` 用对象逆世界矩阵把世界游标换算为网格局部枢轴偏移，使 `world_of(doc,id) * pivot == cursor.position`。

## 非破坏修改器栈（VB-057 / C01）

- 文档顶层 `modifiers` 是对象 ID 到阶段数组的映射。每个阶段字段：`id`、`op`、`params`、`enabled`、`viewport_enabled`、`export_enabled`、可选 `source`（布尔/外部引用对象 ID）。阶段默认全部启用且视口/导出均开启。
- 阶段操作（纯 JSON 求值，不破坏源网格）：`translate`（dx/dy/dz）、`scale`（sx/sy/sz 或 factor）、`rotate`（rx/ry/rz 度）、`array`（count/dx/dy/dz，改变拓扑并复制 UV）、`material`（name/material，仅改属性）、`boolean`/union/cut/intersect（`source` 对象 + params.op，使用内置 CSG 合并/切割/交集）。
- API：`modifier_stages(doc,id)`、`modifier_stage_count(doc,id)`、`modifier_stage(doc,id,index)`、`add_modifier_stage(doc,id,spec)`（缺省补全 id/enabled/viewport_enabled/export_enabled）、`update_modifier_stage`、`set_modifier_params`、`set_modifier_flags(doc,id,index,enabled,viewport_enabled,export_enabled)`、`set_modifier_bypass`、`move_modifier_stage(doc,id,from,to)`、`remove_modifier_stage`。每个修改调用在修改前校验，失败返回错误字符串且文档保持原样。
- 分用途求值：`evaluate_modifier_stack(doc,id,mode)` / `eval_object`，`mode` 为 `"viewport"`（跳过 !enabled 或 !viewport_enabled）、`"export"`（跳过 !enabled 或 !export_enabled）或 `"all"/""`（仅看 enabled）。返回 `ok/error/mesh/digest/applied/skipped/topology/attributes`；`skipped` 列出被旁路或按用途禁用的阶段 ID。
- 单阶段应用与差异：`apply_modifier_stage(doc,id,index)` 把指定阶段烘入对象网格、从栈中移除，并返回 `{ok,error,stage_id,stage,before_digest,after_digest,diff,remaining_stages,undo_depth}`。`diff` 同时包含 `topology`（before/after 的 vertices/triangles/edges/hash 与 delta）和 `attributes`（material/has_uv/uv_values/positions_hash/uv_hash/bounds 与 material_changed/positions_changed/uv_changed），并给出整体 `changed`。共享网格会先按现有 `clone_mesh_for_object` 规则独立化。
- 撤销：每次成功应用把对象、`meshes`、该对象修改器栈与 revision 压入文档 `stack_undo`（最多 64 条）；`undo_modifier_apply(doc)` 精确恢复之前的栈与网格/对象状态（`modifier_undo_depth(doc)` 查询深度），无记录时返回 `no modifier apply to undo`。JSON 保存/重载后栈、用途开关与撤销记录均保留。

## 骨架、材质与依赖脏图（VB-058）

- 文档顶层 `rig`：`bones:[{id,parent}]`、`keyframes:[{id,bone,frame,value}]`、`skins:[{object,bones:[...]}]`。API：`get_rig`、`rig_report`、`add_bone(doc,id,parent)`、`set_bone_parent`、`add_keyframe(doc,id,bone,frame,value)`、`set_keyframe`、`bind_skin(doc,object_id,bones)`。骨骼父链循环、未知父/骨骼/蒙皮引用、重复 ID 都会返回完整引用链错误并被 `validate` 拒绝。
- `dependency_cycle(doc)` 依次检查父子对象链（`parent cycle: a -> b -> a`）、骨骼链（`bone cycle: root -> arm -> root`）与修改器 source 引用链（`modifier cycle: cutter -> boolobj -> cutter`）；`validate` 同样拒绝这些循环。
- `dirty_report_ex(doc, changes)` 支持变化集合键：`mesh_ids/meshes`、`objects`、`materials`、`modifiers`、`booleans/boolean`、`bones`、`keyframes`、`skins`（也接受旧别名 `changed_*`）；原有 `dirty_report(doc,changed_mesh_ids,changed_objects,changed_materials)` 保持兼容。报告保留 `ok/cycle/error/affected/cache_hits/eval_order/affected_count/cache_hit_count`，并新增 `geometry_dirty`、`geometry_cache_hits`、`static_mesh_dirty`、`material_dirty`、`animation_dirty`、`skin_pose_dirty`、`skin_dirty_objects`、`boolean_mesh_dirty`、`boolean_nodes_clean`、`dirty_nodes`、`clean_nodes`、`nodes` 及计数。
- 节点 ID 约定：`object:<id>`、`material:<name>`、`modifier:<object>:<stage>`、`boolean:<object>:<stage>`、`bone:<id>`、`keyframe:<id>`、`skin:<object>`；每个节点带 `type/status/reason`。材质变化只把材质节点、使用该材质的对象标为 `material_dirty`/`affected`，绝不进入 `geometry_dirty` 或 `boolean_mesh_dirty`，布尔阶段节点留在 `boolean_nodes_clean`；单骨关键帧变化只进入 `animation_dirty`（骨骼/关键帧节点）与 `skin_pose_dirty`/`skin_dirty_objects`，静态网格仍在 `cache_hits` 且 `geometry_dirty` 为空；修改器/布尔/源对象几何变化才使布尔网格重算。循环时 `ok=false` 且 `cycle` 返回完整引用链。

## 增量求值缓存（VB-059）

- 缓存是普通 JSON 对象：`new_eval_cache()` 创建 `{schema:"vbuilder.eval-cache/1", entries:{}, hits:0, misses:0, invalidations:0, evictions:0}`。`eval_cache_key(input,params,units,tool_version)` 对输入、参数（对象键规范化排序）、单位与工具版本生成稳定 SHA-256；`cache_key(...)` 保留旧接口。
- `eval_object_cached(doc,id,mode,cache,cache_enabled,units,tool_version)` 逐阶段增量求值：每个阶段的实际网格结果以“上一阶段输入摘要 + op/params + units + tool_version”为键存入 `entries`（包含真实 `mesh`、`digest`、`op`、`params`、`units`、`tool_version`、`object_id`、`stage_id` 等）。返回 `mesh/digest/semantic_digest/applied/skipped/topology/attributes` 与 `cache` 报告（本次 `hits/misses`、累计 `total_hits/total_misses`、`entry_count`、`stages` 逐阶段 hit/miss/disabled 日志）。
- 失效：修改输入网格、参数、单位或工具版本会自然产生新键并 miss；`invalidate_eval_cache_key(cache,key)` 精确删除单条，`invalidate_eval_cache_input(cache,input)` 删除与对象 ID/输入摘要匹配的条目，`invalidate_eval_cache`/`clear_eval_cache` 清空全部并累计 `invalidations`；`eval_cache_stats(cache)`、`eval_cache_entry(cache,key)` 查看统计与真实缓存条目。
- `cache_enabled=false` 时每阶段直接求值且不读写缓存（报告 `enabled=false, hits=0, misses=0`），返回的 `mesh` 与 `digest` 与开启缓存首次/命中求值完全一致（语义等价）。

## EditorState 脚本修改器栈接入

`src/EditorState.wang` 在既有 `stage_lines/revise_stage/apply_stage` 上补齐：

- `stage_count()`、`stage_info(index)`/`stage_flags(index)`：解析 `|> op(args)`，返回 `op/args/enabled/viewport_enabled/export_enabled/line/raw`。旁路使用语法安全形式 `|> translate(dx=0) #@off <原始阶段>`，因此可旁路栈中间阶段而不破坏管道；`#@off` 与 `#@vp=0/#@exp=0` 元数据随脚本文本保存与重载。
- 参数编辑：`revise_stage_params(index,args)` 整体替换参数；`edit_stage_params(index,patch_json)` 按关键字合并；`set_stage_param_text(index,key,value_text)` 替换/追加单个关键字参数。全部经过现有事务提交与 `undo/redo` 历史。
- 用途开关：`set_stage_flags(index,viewport_enabled,export_enabled)`；`preview_parts()`/`parts_for_purpose("viewport")` 按视口开关跳过阶段，`export_parts()`/`parts_for_purpose("export")` 按导出开关跳过阶段，`export_glb()` 使用导出用途结果。
- 差异与单阶段应用：`stage_diff_report(index)` 返回目标阶段旁路 vs 启用的 before/after `topology/attributes/diff`；`apply_single_stage(index)` 将目标及之前阶段烘成 `#@vmesh1` 网格快照并从脚本栈移除，返回同一套 diff 报告、`stack_before/stack_after/undo_depth`，随后 `history(false)` 恢复之前栈与求值状态。


## 持久对象追踪、命名集合与动画引用（VB-051 补齐）

- 对象 `id` 与 `name`、`part`、列表顺序解耦；`part` 可记录脚本部件引用。API：`object_by_name`、`stable_object_id(part)`、`object_for_part`、`resolve_part_ref`、`set_part_ref`、`reorder_objects`。重命名、`reorder_objects` 与保存/重载（`save_string` / `load_string` / `clone_document`）不改变对象 ID。
- 顶层可选字段：`selection`（对象 ID 数组）、`named_sets`（集合名到对象 ID 数组的映射）、`animations`（`{id,object,channel}` 对象动画引用）。API：`get_selection` / `set_selection` / `clear_selection` / `selection_names` / `select_named_set`、`set_named_set` / `get_named_set` / `named_set_names` / `remove_named_set`、`add_animation_track` / `get_animation_tracks` / `resolve_animation_tracks` / `animation_tracks_for`。重命名对象后，选区、命名集合、动画轨道仍按稳定 ID 解析到新名字。
- `SceneEdit.object_id` / `resolve_object_id` 与 `SceneEdit.stable_object_id(part)` 使用与 revision/顺序无关的哈希，脚本重排后同名部件仍解析到同一持久 ID；`SceneEdit.record` / `report` 始终带稳定 `id`，`parent` 同时接受部件名或持久 ID（`resolve_parent_part`）。

## 场景层级与 rig 对象类型（VB-052 补齐）

- 对象 `kind` 现支持 `mesh` / `empty` / `camera` / `light` / `rig`；所有类型共享 `parent`、`local`（t/r/s）与循环父级拒绝。`validate` 严格检查未知父级、父子循环、非零缩放与有限矩阵。
- 层级查询 API：`children(doc,id)`、`descendants(doc,id)`、`roots(doc)`、`hierarchy_report(doc)`（schema `vbuilder.scene-hierarchy/1`，含每个对象的 parent/children/part/local/world_matrix）。
- `SceneDoc.apply_edit(doc,op)` 提供 GUI/MCP 通用编辑派发：`object.add`、`object.rename`、`object.parent`（支持 `keep_world`）、`object.transform`、`object.part_ref`、`selection.set`、`named_set.set/remove`、`animation.add`、`camera.update`、`section.set`、`unit.set`、`bind.capture`、`objects.reorder`。
- `EditorState` 新增 `scene_document()` / `scene_document_json()` / `scene_object_id(part)` / `edit_hierarchy(op)` / `save_hierarchy(path)` / `load_hierarchy(path)`；加载脚本时若存在同名 `<source>.scene.json` 会自动读取并保留按 `part` 匹配的对象 ID、父级、选区、命名集合与相机对象。`scene_manifest()` / `export_scene_parts()` / `export_glb_scene(path)` 将层级、材质覆写与世界矩阵带入导出（同时写 `<path>.scene.json` 清单）。

## 统一变换约定、绑定空间与场景单位（VB-053 补齐）

- 四类空间：局部（`local_matrix`）、父空间（`parent_matrix`）、世界（`world_matrix`）、绑定空间（`bind_matrix`）。点/方向转换：`local_to_parent` / `parent_to_local`、`parent_to_world` / `world_to_parent`、`local_to_world` / `world_to_local` 及对应 `*_dir_*` 与 `*_matrix` 版本。矩阵为列主序 4x4，支持旋转父级、负缩放与非等比缩放。
- `capture_bind_pose(doc)` 将当前各对象世界矩阵记录到顶层 `bind_pose`；`set_bind_matrix` / `bind_matrix`、`bind_to_world` / `world_to_bind` 及方向版本提供绑定空间换算；未记录时绑定矩阵等于当前世界矩阵。保存/重载保留绑定姿态。
- 顶层可选 `unit`（`m`/`cm`/`mm`/`um`/`in`/`ft`，默认 `m`）。API：`scene_unit`、`set_scene_unit`、`scene_unit_scale`、`scene_to_meters`、`meters_to_scene`、`convert_units`、`point_to_units`、`point_from_units`、`convert_point_units`。

## 场景相机对象与剖切面（VB-101 补齐）

- `camera` 类型对象可带 `camera` 负载：`type`（perspective/orthographic）、`near`/`far`、`focal_mm`/`sensor_mm`（别名 `focal`/`sensor`）、`height`（别名 `ortho_height`）、`crop`（归一化 `{x0,y0,x1,y1}`）、`framing`（可选 `eye`/`target`/`up` 世界坐标覆盖、`margin`、`lock_aspect`）、`output_size`（`[w,h]`，8..8192）与最多 16 个 `clip_planes`（`{normal,offset,enabled}`）。对象局部坐标约定：原点为镜头位置，局部 +Y 为视线方向，局部 +Z 为向上参考。
- API：`default_camera_spec` / `normalize_camera_spec` / `validate_camera_spec` / `camera_spec` / `set_camera` / `camera_output_size` / `camera_description`；`camera_description` 输出可直接交给 `ViewportCamera.Camera.read` 的序列化描述（含 `crop`、`output_size`、`clip_planes`）。`EditorState.scene_camera_description(id)` 复用同一路径。
- 顶层可选 `section` 为非破坏剖切面 `{enabled,normal,offset}`；API：`get_section` / `set_section_plane` / `clear_section` / `section_clips_point(doc,p)`（`dot(normal,p) < offset` 的点视为被裁掉），不修改任何网格数据。

## 回归测试

`tests/scene_doc.test.wang` 覆盖既有持久 ID、重挂保持世界、循环链、缩放、原点、实例、集合、旧脏图与缓存键；`tests/scene_eval_stack.test.wang` 覆盖 3D 游标及保存重载/畸形输入、修改器参数编辑/重排/旁路/用途开关/单阶段应用差分/撤销、材质/关键帧/布尔节点脏图与完整循环链、真实增量缓存命中/失效/关闭缓存语义等价，以及 EditorState 阶段栈调参/重排/旁路/用途求值/差分/烘焙/撤销与畸形输入；`tests/scene_hierarchy_camera.test.wang` 覆盖持久 ID 跨重命名/重排/保存重载与选区/命名集合/动画解析、rig 层级与循环拒绝、四类空间/绑定姿态/场景单位转换、场景相机到 ViewportCamera 描述与剖切面，以及脚本→EditorState→CLI→MCP→导出的一致性。