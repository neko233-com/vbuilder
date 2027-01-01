# 骨架预检、稳定 ID 和结构编辑

按 [Agent 工作流](agent.md) 对活动工程执行。以下操作只改新版本；稳定身份属于原生工程，不写进 GLB 的节点序号。桌面骨架编辑模式（`RigEditor` + `StudioUi`/`StudioGizmo`）提供稳定 ID 的创建、挤出、插入、拆分、改名、改父级、镜像骨链与视口拾取叠加，详见下文“桌面骨架编辑模式”。

## 先查看建议，再写权重

`agent probe` 请求中的 `rig` 是独立查询，不与 `part` 混用。可传自定义 `bones` 或 `kind:"humanoid"` / `"animal_humanoid"`；已绑定工程可以用空对象读取当前骨架。返回 `ground_z`（几何最低点）、按已有标准名取得的髋、肩和脚部 `landmarks`、全部 `bones` 以及各件中心、最近骨段和刚性候选。缺失的解剖标记不猜测；建议只作参考，不是人物识别或自动批准绑定。

```json
{"rig":{"kind":"humanoid",
        "overrides":[{"bone":"left_shoulder","tail":[-180,0,1350]}],
        "exclude":["right_hand"],
        "rigid_parts":[{"part":"helmet","bone":"head"}]}}
```

在新绑定的 `rig.create` 中复用上述参数，并设置 `method:"nearest"`。调整只作用于列出的 head/tail，不自动移动子级。exclude 排除整棵非根子树的自动权重，不从骨架删除；rigid_parts 逐件明确绑定到未排除的骨。两者仅适用于 nearest，骨段逆四次距离归一化后最多保留 slots 个影响（1–4）。原始 capture 不接受地标调整。

## 身份与映射

- `agent inspect` 的 `rig.joints` 显示每个关节的 `id,name,role,aliases` 及可选镜像 `pair`。旧绑定尚未建立目录时显示本版本候选 ID；第一次骨架编辑将其固化为工程 `rigJoints`，按入口隔离。移动工程时保留清单。手工改写绑定导致目录失效时拒绝继续操作。
- 用 `bone_id` 替代已有骨操作的 `bone` 可跨改名寻址。其他父级、来源和时间轴字段仍写当前名称。插入、拆分、重排不复用旧索引作为身份。新生成的 ID 在相同输入和操作顺序下可重放。
- `bone.profile` 可整体替换 `aliases`（空数组清除）或设置 `role:"deform"/"control"`。别名必须唯一，不能占用任何现有骨名。它用于匹配建议，不会偷偷改写动画来源。
- 已绑定工程可查询 `{"rig":{"matches":[{"name":"hand.L","parent":"left_lower_arm","children":0,"direction":[0,0,-1],"side":"left","min_dot":0.9}]}}`。名称及手工别名优先；可选目标父名（空字符串表示根）、子级数、世界方向与余弦下限、侧别进一步过滤。识别 left_/right_、.L/.R、_L/_R 等明确命名；不推断未标侧别的模型坐标约定。返回 named / candidate / ambiguous / unresolved 和全部候选。只给出建议，人工确认后用 bone.profile 保存别名。

## 修改骨链

下列为 `ops` 例子，各操作按前一步结果寻址。

```json
[
  {"op":"bone.split","bone":"arm","name":"forearm","factor":0.55},
  {"op":"bone.insert","bone":"hand","name":"wrist","head":[10,0,0],"tail":[11,0,0]},
  {"op":"bone.rename","bone":"wrist","name":"left_wrist"}
]
```

- split 保留原头端和全部原权重，新增远端骨，原直接子级改挂新骨。insert 在已有非根骨与原父级之间插一根骨，坐标为模型空间。新关节不猜权重，可后续用 skin 操作分配。遇到动作库片段先 flatten；破坏双骨 IK 直接父子链的操作会在时间轴重编译时拒绝。
- `bone.mirror_chain` 传 `bone`（非根子树）、`parent`（树外新父级）、`axis`、可选 `origin` 与覆盖每个源关节的 `pairs:[["left_arm","right_arm"],["left_hand","right_hand"]]`。复制静置骨链、角色、双向 ID 配对，不冒充镜像动画或蒙皮。存在重复配对时拒绝。
- `bone.reparent` 默认保持模型空间静置坐标及已有局部动画；指定 `preserve_world:true,id:"handoff"` 给新父级下的骨追加逐帧补偿层，以保留各采样帧的世界姿势。需要已有时间轴，不能与活跃 IK、动作库片段或该骨的局部形态驱动器同时使用。不是采样帧之间的连续运动证明。
- rename 同步时间轨、IK、形态驱动、权重和镜像配对；外部镜头文件和其他未关联资源不属于当前事务，需单独更新。删除要求先移走子级，有影响的骨还需 fallback；锁定权重与悬空引用不会被静默清除。

## 控制骨与交付副本

`bone.add` 可选 `role:"control"`，或用 bone.profile 标记已有独立骨。控制骨不能为根、不能是变形链的祖先、不能持有蒙皮权重。先给控制骨打键，再把局部旋转和位移烘焙给一根或多根变形骨：

```json
[
  {"op":"rig.drive","bone":"ctl","id":"lift","start":0,"end":24,
   "targets":[{"bone":"lid","channels":["rx"]},{"bone":"latch","weight":0.4}]},
  {"op":"rig.strip_controls","baked":true}
]
```

驱动使用 [局部复制约束](pose-constraints.md)，不创建常驻运行时依赖。最后一步只在显式确认后删除所有控制链和对应控制轨，保留变形骨及已有烘焙层。需先烘焙动作条与 IK，仍被形态驱动引用的控制骨拒绝剔除。用新副本导出，原工程保留控制器；不自动剔除控制骨，也不替用户证明所有需要的通道均已烘焙。
## 绑定姿势矩阵、滚转与镜像规则

导入或手工构造的绑定姿势可用 `Binding.RestPose` 保存，而不必把骨架压平成纯平移。API 位于 `src/Binding.wang`：

- `binding.rest_capture(rig)`：按当前骨段方向、roll=0 捕获，写出骨骼对齐的局部轴、完整逆绑定矩阵和顶点误差。
- `binding.rest_from_locals(rig, locals)` / `binding.rest_from_json(rig, data)`：从每骨 16 元素列主序局部矩阵构造；支持带旋转、预旋转与对角非均匀缩放的导入骨。`inverse_bind` 用带主元的 4x4 求逆重算，不使用转置或纯平移近似；奇异矩阵直接报错。
- 同一姿势对象上的操作：`alignment(tolerance)` 返回 `max_skin_error`（世界矩阵 × 逆绑定与单位阵之差）、`max_origin_error`、`max_local_error` 和 `ok`；`vertex_error(parts)` 用 LBS 在绑定姿态验证蒙皮顶点回到原位置；`recalc()` 重算所有世界矩阵与逆绑定；`translate(index, delta, move_subtree)` 保持旋转与缩放并更新局部平移/子骨世界位置/逆绑定；`set_roll(index, degrees)` 围绕局部 Y 轴校正朝向；`set_tail(index, tail)` 更新显示终点（不改变已有预旋转矩阵，除非随后 `set_roll`/重算）；`reset(snapshot)` 恢复捕获时的骨骼端点、旋转、缩放、滚转与逆绑定；`to_json()` 导出 `vbuilder.rest-pose/1`（含 `local`、`inverse_bind`、`roll`、`head`、`tail`）。
- `pose.rig_copy()` 返回带更新骨骼与蒙皮的独立骨架副本。`AgentRig.rest_save(doc, pose)` / `AgentRig.rest_load(doc)` 将姿势存入工程 `rigJoints` 组的 `rest` 字段，随部署副本保留。

J02 的显示与校正规则：

- `pose.axes(index)` / `RigGuide.axis_report(pose)` 给出每骨的 `roll`、局部 `x/y/z` 轴与 `hinge`（局部 X 轴）。轴取自绑定世界矩阵列，因此导入的旋转/预旋转可见；缩放列会归一化。
- `pose.mirror_rolls(pairs, axis, origin)` / `RigGuide.fix_mirrored_rolls(pose, pairs, axis, origin)`：把源骨铰链轴按镜像面反射并翻转一次手性，再解出目标骨 roll。`pairs` 为 `[source,target]` 名称对；同侧骨、重复目标、同一骨或未知骨拒绝。肘/膝弯曲轴用局部 X 轴统一表达。

限制：上述 RestPose 模块 API 未新增独立 CLI 子命令（桌面骨链编辑的 roll/镜像规则见下文）；`set_tail` 只改显示终点，要让骨段方向驱动新朝向请重新捕获或调用 `set_roll`/重建局部矩阵。

## 权重绘制、热图与清理

`src/SkinWeights.wang` 与 `src/AgentSkin.wang` 提供可测试的权重会话和检查：

- `weights.group(rig, ["bone", ...])` 构造受限骨组，未知、重复或越界名称报错；`weights.nearest_in(rig, point, slots, group)` 只在组内选影响。
- `weights.heatmap(rig, skin, bone)` 输出 `vbuilder.weight-heatmap/1`：`values` 按顶点顺序给出 0..1 影响、`max`、`covered`、`vertices`。
- `weights.inspect(rig, parts, max_influences, tolerance)` 逐顶点定位 `zero`、`out_of_range`、`too_many`、`un_normalized`、`unbound`，返回总数、分类计数和行明细（`rows` 字段 `part/vertex/issues/sum/slots`）。
- `weights.cleanup(rig, parts, opts)` 支持 `max_influences`（1..4）、`min_weight`（0..0.5）、`fallback`、`skip_locked`（默认 true，跳过锁定顶点并计数）、`group`。清理合并重复影响、剔除越界/非正/过小/组外权重、保留前 N 个并归一化，缺失或全零顶点用 fallback 或受限最近骨修补。报告 `vbuilder.weight-cleanup/1` 含 `before`/`after` 摘要、`cleaned_vertices`、`unbound_repaired`、`weights_removed` 以及 `deformation`（`rest_error_before`、`rest_error_after`、`pose_delta_max`、`pose_delta_rms`，用确定性合成探针姿势对比清理前后蒙皮误差）。
- `AgentSkin.edit` 的 `skin.cleanup` 对单个 `part` 执行同样的清理并返回 `receipt.cleanup`；`skin.paint/skin.auto/skin.smooth` 接受可选 `group` 数组，绘制目标与 fallback 必须属于组内。
- `AgentSkin.painter(rig, mesh, skin)` 返回 `WeightPainter` 交互会话：`paint(ids, amounts, bone, value, fallback, group)`、`smooth`、`lock`、`normalize`、`cleanup`、`undo`、`redo`、`heatmap`。每个成功笔划压入历史，`undo/redo` 以笔划为单位回退/重做；错误笔划不改权重；锁定顶点拒绝笔刷和非锁定编辑。

限制：没有接入视口热图着色或笔刷输入设备；这是模块/会话 API 与数据输出。清理只处理 4 槽原生 `rig.Weight`，不把多影响权重流当成原生行。

## 衣物双层权重转移

`AgentSkin.edit` 新增 `skin.garment_transfer` 操作：

```json
{"op":"skin.garment_transfer","part":"coat","all":true,
 "source":"body","layer":"outer",
 "layers":[{"part":"shirt","layer":"inner"},{"part":"coat","layer":"outer"}],
 "max_distance":8.0,"min_distance":0.0,"min_normal_dot":0.9,
 "inner_thickness":1.5,"side":"positive",
 "map":[["body_bone","target_bone"]]}
```

- `layers` 唯一登记每个部件属于 `inner` 或 `outer`，目标 `layer` 必须匹配登记；从 `outer` 层源转移到 `inner` 目标会被拒绝（反向层次污染）。
- 匹配使用 BVH 最近三角面对应，必须满足 `min_distance..max_distance`、`min_normal_dot`、`side`；`inner_thickness` 对 `inner` 限制位于厚度带内，对 `outer` 要求位于带外（避免外层吸到内层区域）。法线与正面约束防相邻肢体串扰。
- 线段从目标顶点到匹配身体点若穿过同层其他部件，或对 `inner` 目标穿过 `outer` 层部件，会以 `contaminated` 拒绝；`blocked`/`matched`/`max_distance`/`min_normal_dot` 写入 `receipt.garment`。`map` 沿用 source→target 骨映射；选区强度用于混合已有权重。

限制：不支持自动识别层归属或软体模拟；层归属需显式 `layers`。阻止检查是线段-三角相交。

## 装备挂点锚点（Socket Anchors）

新模块 `src/SocketAnchors.wang` 定义 `vbuilder.socket-anchors/1`：

```json
{"schema":"vbuilder.socket-anchors/1","anchors":[
  {"name":"weapon_r","bone":"right_hand",
   "position":[0,5,0],"orientation":[0,0,90],"offset":[1,0,0],
   "local":[16 numbers]}]}
```

- `local = T(position + offset) * R(orientation XYZ 度)` 派生并随每行保存；也可只提供刚体 `local` 导入，模块反解 position/orientation/offset。`canonical/validate` 检查重复名、未知骨、非刚体矩阵、字段不一致与上限 1024。
- `SocketAnchors.save(doc, data)` / `load(doc)` 持久化到工程 `rigJoints` 组 `sockets` 字段；改名骨时 `RigJoints.update` 同步锚点 `bone`。`anchors(rig,data)` 提供 `add/set/remove/move/rotate/nudge/to_json` 编辑 API；`editor(rig,data,selected)` 输出 `vbuilder.socket-editor/1` 手柄数据（`kind:"socket"`、`visible`、`drag_space:"bone_local"`、按骨分组），供编辑器拖拽保存。
- `evaluate(rig, data, worlds, scale)` 用骨骼世界矩阵乘局部矩阵，计算换动作与统一角色比例后的世界矩阵/位置；`scale` 同时缩放骨骼世界平移与局部平移，旋转朝向不变。`rest_worlds(rig)` 给出静置评估输入；`alignment_error` 验证重建一致。世界矩阵输入直接兼容 `anim.pose_worlds` 与 `Document.worlds`。

限制：未写入 GLB 节点/导出附件；无原生视口拖拽器。持久化依赖已绑定工程；骨架改名自动同步，删骨后加载会明确报告未知骨。

## 控制骨手柄与导出副本

- `RigLayers.handles(doc, catalog)` 返回 `vbuilder.rig-handles/1`：`layers` 含控制层/变形骨层计数，`handles` 每骨给出 `role/layer/visible/handle_visible/shape/color/size/head/tail/axes/parent`，控制骨默认圆形高亮，变形骨菱形。
- `RigLayers.export_ready(doc, include_controls)` / `strip_rig(rig, catalog)` 生成剔除控制骨的骨架副本并重映射蒙皮；控制骨持权重时报错而非静默重定向。
- `AgentRig.export_copy(doc, include_controls)` 默认剔除全部控制骨：重映射权重、删除控制骨时间轨、拒绝仍有活动作条/IK 或引用控制骨的形态驱动，并保留形态目标；`include_controls:true` 原样复制。报告含 `removed_controls/removed_names/bones`。原有显式 `rig.strip_controls`（需 `baked:true`）行为保持不变。

限制：未修改 `GlbRig.wang` 写出器本身；导出调用方需使用 `export_copy`/`export_ready` 结果，或继续使用 `rig.strip_controls`。未实现原生控制手柄绘制层。
## 桌面骨架编辑模式（VB-141 / J01 / J04）

新增纯状态模块 `src/RigEditor.wang`，不依赖渲染器或文件写入，由 `StudioUi` 与 `StudioGizmo` 消费：

- `rigedit.session_from(rig)` 返回 `RigEditor.Session`。骨骼以 `bone_<sha256>` 稳定 ID 标识；`create_bone/draw_bone`、`extrude`、`insert_bone`、`split_bone`、`rename_bone`、`reparent_bone`、`set_roll` 修改后 ID 不随名称或顺序变化。插入/拆分沿用 `AgentRig` 的父子关系语义（split 原骨保留头端和权重，新远端骨接管原直接子级）；改父级会做拓扑重排并同步重映射蒙皮权重索引，拒绝根骨改父级、自父级与环。`snapshot()` 返回 `vbuilder.rig-edit/1`（每骨 `id/name/parent/head/tail/roll/axes/pair` 及镜像对、最近报告）。
- 骨局部轴/滚转沿用 `Binding.frame`（Y 沿头尾，X 为铰链，Z 右手系，roll 绕 Y）。`rigedit.mirror_roll_degrees(r, source, source_roll, target, axis)` 与 `Session.mirror_chain` / `mirror_chain_pairs` / `apply_mirror_rolls` 实现 J04 规则：把源骨铰链轴按镜像面反射并翻转一次手性，再解出目标骨 roll；同时写入双向 ID `pair`。自动命名支持 `left_/right_`、`.L/.R`、`_L/_R` 互换；显式 pairs 必须覆盖整棵子树、拒绝同侧配对、重复目标或已配对源链。镜像只复制静置骨链、ID 配对与轴规则，不镜像动画/权重。
- `AgentRig.edit` 同步扩展 `bone.extrude`（从指定骨尾端沿 `direction`/`length` 或显式 `head/tail` 挤出子骨，`bone_id` 稳定寻址仍有效）与 `bone.set_roll`；`bone.mirror_chain` 在 receipt 写入 `roll_rules`，`RigJoints` 关节清单新增可选 `roll` 字段并随改名/拆分/挤出保留，目标骨 roll 由同一镜像规则写入。
- `StudioUi` 命令：`rig_edit_begin/leave/mode/snapshot/handles/pick/select/create/extrude/extrude_next/insert/split/rename/reparent/mirror/mirror_pairs/mirror_report`。`rig_edit_handles` 经 `Viewport.project_overlay` 给出屏幕头尾坐标；`rig_edit_pick` 用 `StudioGizmo.pick_bone_screen` 做线段拾取；`draw` 在视口叠加当前骨链/选中骨/镜像对。编辑模式下指针点击视口即执行骨骼拾取。Rig 工作区侧栏显示当前模式、骨数/镜像对或 IK/姿势摘要。

限制：桌面编辑模式的“画骨/挤出”通过带模型坐标的命令 API 与视口拾取/叠加完成，不提供任意屏幕深度的自由手绘反投影；不提供删除骨（使用 AgentRig 的 `bone.remove`）；StudioUi 编辑会话不自动写回工程或 GLB 导出器（需经 AgentRig/绑定流程发布）。

## Explicit cross-skeleton skin rebinding (direct data API)

`SkinRebind.rebind(sourceRig, targetRig, sourcePart, targetPart, targetToSource, sourceToTarget)` returns a detached dense `Rig.Skin` candidate. The source part names exactly one existing binding. The target part is only a caller-owned data label. Supply a complete target-to-source vertex permutation and one source-to-target joint ID per source joint; destination joint IDs must be injective, and `-1` is allowed only for joints unused by every positive weight. The operation makes no anatomical or geometric correspondence guesses. The limits are 4,096 bones in each rig, 4,096 source bindings, 256,000 weight rows and 128-character part labels.

Each row must have contiguous, unique positive influence slots in range, finite weights in 0–1 summing to one within 1e-8, and finite DQ blend in 0–1. Exact positive slot order and weight values are retained without pruning or renormalizing; zero-weight padding IDs are canonicalized to target bone zero. Per-vertex DQ and lock values follow the vertex permutation. Inactive valid Delta Mush settings are copied; active or malformed Delta Mush is refused because its geometry-dependent evaluation cannot be carried over from this data-only API. The result reports vertex/used-joint/locked-vertex counts or an error with an empty candidate. Neither rig, mesh nor binding is updated. This does not verify source/target topology or pose equivalence, object transforms, inverse bind matrices, or document-level morph/layer transfer. Those remain caller responsibilities. Existing same-rig transfer and animation retargeting are unchanged.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 240 functions/10 modules, zero diagnostics; three tests each in Source, WBC and native (9/9). Independent synthetic rigs used differently named and ordered joints with a three-vertex permutation, exact 0.75/0.25 influence order, DQ and locks. Wrong/duplicate/omitted-used maps, active Delta Mush, duplicate/nonfinite/non-normalized weights and nonfinite DQ refused without a candidate. This is direct data-level evidence only; no full CLI, publisher, renderer, user assets or pose-equivalence claim.
