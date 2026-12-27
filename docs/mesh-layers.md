# 持久拓扑会话、网格属性层与属性传播

本文档说明 VB-071/072/073/074、H06 与 D09 在以下模块中的实现与边界：

- `src/TopologyIndex.wang`：持久可编辑拓扑会话 `Session`
- `src/PolyMesh.wang`：多边形面环校验与逐角点三角化索引
- `src/MeshLayers.wang`：完整来源重映射、失效选择保护、多属性层、顶点色绘制、传播与表面映射转移
- `src/SurfaceMap.wang`：颜色/材质属性的表面匹配与诊断
- `src/FaceAttributes.wang`：角点法线层的校验/导出辅助

这些是纯 Wang 数据接口，可在脚本、MCP 服务或后续 CLI/GUI 操作中调用；它们不改变渲染器，也不会自动修改源文件。所有测试与临时文件位于 `build/`。

## 1. 持久可编辑拓扑会话（VB-071）

`TopologyIndex.session(mesh)` 从三角网格建立一次邻接并保存：

- 顶点、边、三角面、角点（`fstart`、`corners`、`face_of`）
- 每条无向边的两个反向半边（`edge_forward` / `edge_reverse`）与额外半边计数（`edge_extra`）
- 角点分裂节点：按 `(顶点, u, v)` 精确分组；同一顶点在不同 UV 岛/接缝处保持不同 `split_corner` 节点

常用接口：

```wang
let s = ix.session(m);
let ok = s.validate(true);       // 闭合：每条边恰有两个反向半边且无额外半边
let open = s.validate(false);    // 允许边界，仍拒绝非流形/重复边
s.face_vertex(f, k);
s.corner_edge(c);
s.split_corner(c);
s.seam_edge(e);                  // 两侧角点节点不同的边
let text = s.serialize();
let t = ix.reopen_session(text); // 校验计数、面环、半边方向、节点唯一性与摘要
```

- `reopen_session` 对损坏 JSON、错误计数、重复节点、错误半边方向、摘要不符都返回错误，不静默修补。
- `Session.apply(after, vertex_map, face_map, corner_map)` 用显式重映射推进会话：检查旧角点映射到的新顶点/面存在且一致，保留幸存分裂节点身份，新角点分配新节点，`generation` 加一，再验证新邻接。
- `PolyMesh.validate_loops` 校验 n-gon 面环偏移、顶点范围、重复顶点；`PolyMesh.is_closed` 校验每条有向边恰有一个反向配对；`PolyMesh.triangulate_face` 返回按耳切产生的局部角点编号，便于把逐角点属性映射到三角化结果。

## 2. 完整来源重映射与失效选择（VB-072）

`MeshLayers.remap_edit(before, after, op, receipt)` 为一次拓扑编辑返回完整旧→新映射 `Remap`：

- `vertex_map` / `face_map` / `corner_map`：每个旧元素一个整数，`-1` 表示被删除/吸收
- `edge_key` / `edge_targets(a, b)` / `edge_pair_count(a, b)`：每条旧边映射到 0、1 或多条新边（分裂边产生两条）
- `origin_id` / `origin_a` / `origin_b` / `origin_t`：新顶点的来源（旧顶点克隆 `a == b`，或旧边插值 `a, b, t`）
- `dropped_vertices()` / `dropped_faces()` / `dropped_edges()` 与 `to_json()`

支持操作：`mesh.split_edge`、`mesh.weld`、`mesh.delete_vertices`、`mesh.delete_faces`、`mesh.delete_edges`、`mesh.dissolve`、`mesh.extrude_faces`、`mesh.inset_faces`、`mesh.rip`、`mesh.bridge`、`mesh.fill_loop`、`mesh.symmetry`、`mesh.solidify`、`mesh.subdivide`、`mesh.slide` 等；未识别操作直接返回错误，不做猜测性身份匹配。

- 焊接/删除使用编辑回执的 `removed_vertices`、`moved_vertices`、`target`；焊接的多个旧顶点都映射到幸存目标顶点，属性传播才能合并冲突。
- 删除/焊接/简化会校验重映射后的旧三角面序列确实等于新网格对应面；不一致立即失败。
- 派生新顶点优先取操作语义来源（分裂边参数、旧面角点克隆、镜像反射匹配、旧边共线插值），最后才回退到最近旧顶点。
- `MeshLayers.remap_separate(before, op, kept_after, moved_after)` 分别返回 kept 与 moved 两套独立映射，并校验顶点顺序、面顺序与新部件一致。

选择绑定拓扑摘要：

```wang
let s = ml.select(m, "vertex", [0, 1, 2]);
ml.check_selection(m, s);                 // 拓扑改变后返回 stale 错误
let mapped = ml.remap_selection(s, r, after);
// mapped.stale == true 表示有元素被删除；mapped.dropped 列出旧 ID
```

- 域支持 `vertex`、`face`、`corner`；`select_json` 读取 JSON 数组。
- 没有显式重映射时，旧选择在新拓扑上一律判为 stale，不能静默索引到别的顶点。
- `remap_selection` 校验 `Remap.target_sha256` 必须等于目标网格摘要；任何被丢弃的旧 ID 会写入 `dropped` 并令 `stale = true`，`check_selection` 继续拒绝使用。
- `MeshLayers.stale_component_sets(doc)` 可列出项目 `componentSets` 中已失效或缺失部件的绑定，不修改文档。

## 3. 多属性层（VB-073）

`MeshLayers.Layers` 是一张网格的完整属性层快照，绑定 `topology_sha256`（顶点数 + 三角索引顺序，与 `ComponentSets.signature` 相同）：

| 层 | 存储 | 说明 |
|---|---|---|
| 多套 UV | `uv_names`、`uv_u[s]`、`uv_v[s]` | 每套长度为角点数（`3 * tcount`） |
| 顶点色 | `has_color`、`colors` | 每顶点 RGBA 四个 float，值域 `[0,1]` |
| 自定义角点法线 | `has_normals`、`normal_corner/x/y/z` | 稀疏、按角点升序排序、非零向量 |
| 面材质槽 | `material_names`、`face_material` | 每三角面一个材质索引 |
| 折痕权重 | `crease_a`、`crease_b`、`crease_w` | 无向边，权重 `(0,1]` |
| 蒙皮权重 | `skin_bones`、`skin_index`、`skin_weight` | 每顶点最多 4 个影响，按权重降序/骨骼升序，归一化 |

接口：

```wang
let l = ml.create(m);                  // 空白层，绑定当前拓扑
let c = ml.capture(m);                 // 捕获网格主 UV 与材质名
l.add_uv(m, "albedo", u, v);           // 长度必须等于 tris.Len()
l.init_color(m, 0.2, 0.3, 0.4, 1.0);
l.set_face_material(m, 0, "metal");
l.set_crease(m, 4, 5, 0.75);           // 0 删除该边折痕
l.init_skin(m, ["root", "joint"]);
l.set_skin(m, 0, [0, 1], [0.25, 0.75]);
l.set_corner_normal(m, 0, 0, 0, 1);    // 自动单位化并保持角点排序
let why = l.validate(m);               // 顶层长度、范围、排序、归一化、拓扑摘要
```

序列化与文档保存：

```wang
let text = l.stringify();              // 可读 JSON 数组 + 精确二进制 hex 载荷
let back = ml.from_text(text);         // 有 payload_hex 时按二进制精确恢复浮点
ml.validate_doc(doc);
ml.save_row(doc, part_index, "hero", l, false); // replace=false 时拒绝重复名
let loaded = ml.load_layer(doc, part_index, "hero");
ml.list_layers(doc, part_name);
```

- 项目清单（`.vproject`）的 `meshLayers` 数组保存 `source/part/name` 与完整层数据；重开后 `validate_doc`/`load_layer` 校验拓扑摘要与全部层约束。
- 保存用 `payload_hex` 二进制载荷保证 double 往返精确；可读数组仍保留用于检查/诊断，但损坏的数组或载荷任一都会使解码失败。
- 拓扑变化后旧层摘要不匹配，验证直接拒绝，不会把旧 UV/权重套到新索引上。
- `FaceAttributes.check_corner_normals` / `compute_corner_normals` / `row_corner_normals` 为已有 `face.normals` 行提供校验和展开流，可与自定义角点法线层互转。

## 4. 顶点色绘制与擦除（H06）

`Layers.paint(mesh, op)` 只修改该层，按顶点号升序确定性执行：

```json
{"vertices":[0,1],"color":[1,0.5,0.25,1],"strength":0.75,
 "mode":"mix","mask":{"vertices":[0,1],"values":[1,0.5],"invert":false}}
```

- 目标选择三选一：`vertices`、`range:[start,end_exclusive]`、`all:true`。
- `color` 为 `[r,g,b]` 或 `[r,g,b,a]`（省略 alpha 时默认 1）；`strength` 在 `[0,1]`；`mask` 可为每顶点数组或 `{vertices, values, invert}` 稀疏对象（未列出顶点掩码为 0，`invert` 翻转为 1）。
- `mode`：`mix`（默认）、`add`、`overwrite`、`erase`；`erase:true` 等价于 `erase` 模式且不接受 `color`，目标是 `[0,0,0,0]`。
- 结果四通道都夹取到 `[0,1]`，发生夹取的顶点数记入报告 `clamped`；报告还包含 `ok/error/painted/changed/erased/skipped/created/mode/strength/selected`。
- 若层尚未含顶点色，首次合法绘制会自动建立全零 RGBA 层（`created:true`）。非法参数在修改前拒绝，层保持不变。

## 5. 属性传播与冲突策略（VB-074）

`MeshLayers.propagate(old, before, after, remap)` 默认策略为 `average`；`propagate_policy(...,"keep_first"|"reject")` 可切换冲突策略。返回 `Propagation{layers, report, error}`，失败时不会返回部分传播的层。

| 层 | 幸存元素 | 新元素/冲突规则 |
|---|---|---|
| UV 多套 | 按角点映射复制 | 新角点按顶点来源插值：边参数 `(a,b,t)` 线性插值、克隆复制代表角点；无来源记 `dropped` |
| 顶点色 | 映射后的顶点复制 | 焊接等多对一合并时比较，冲突按策略平均/保留先到/拒绝；新顶点按来源插值或复制 |
| 蒙皮权重 | 映射后的顶点复制 | 合并/插值后重新取权重前 4 并归一化；冲突按策略处理 |
| 角点法线 | 按角点映射复制 | 新角点保持自动法线（不伪造自定义法线）；被删除角点的法线计入 `dropped` |
| 面材质 | 按面映射复制 | 同面多来源不同材质记冲突；新面继承与其顶点/来源重叠最多的旧面材质，无匹配回退 0 并计数 |
| 折痕 | 按边映射复制 | 分裂边两段继承原权重；镜像克隆边复制源边权重；同边不同权重记冲突并按策略处理 |

报告字段：

- 总计：`ok`、`op`、`policy`、`propagated`、`interpolated`、`dropped`、`conflicts`
- 明细：`conflict_details`、`dropped_details`（各最多 64 条）
- 分层计数：`uv_sets`、`color`、`skin`、`normals`、`materials`、`creases`
- 映射删除数：`remap_dropped_vertices/faces/edges`

`reject` 策略下任何冲突都返回非空 `error` 且 `layers` 为空白新层；不会静默选择一边或清空整层。传播结果在返回前会重新跑 `Layers.validate(after)`。

## 6. 顶点色/材质表面转移（D09）

`SurfaceMap` 扩展：

- `Search.prepare` 接受 `surface.attribute = "color" | "material"`
- `Search.bind_color(values, channels)` / `bind_material(slots)`，`color_at` / `matched_material` / `describe`
- `surface.build_color` / `surface.build_material` 返回 `Matches`，额外保存匹配插值颜色 `samples`（按 `sample_channels`）与 `match_materials`
- 颜色按三角重心插值比较共享边上的兼容性；材质在跨面不同槽位时判为歧义，不会任取一侧

`MeshLayers.transfer_color` / `transfer_material`：

```wang
let t = ml.transfer_color(src, src_layers, dst, dst_layers,
    Json.Parse(r#"{"all":true,"strength":1,"surface":{"tolerance":0.05}}"#));
let m = ml.transfer_material(src, src_layers, dst, dst_layers,
    Json.Parse(r#"{"all":true,"surface":{"tolerance":0.05}}"#));
```

- 顶点色选择与 `surface` 规则复用现有投影语义（`vertices/all/range/region/component`、`tolerance/faces/component/min_dot/side/gap/edge_epsilon/expect_sha256`、可选镜像 `axis/origin` 与 `strength`）。
- 材质转移按目标面重心与法线匹配源面，再写入材质名称；目标面选择为 `faces/range/all` 之一。
- 报告包含 `attribute/selected/matched/missing/ambiguous/max_distance/rms_distance/failures/created/ok`；失败条目通过 `SurfaceMap.Search.describe` 给出源面、重心、距离、竞争面和法线点积等诊断。
- 任何 `missing`、`ambiguous` 或无匹配都会拒绝整批转移并返回非空 `error`，目标层保持原样，不做部分写入。

## 7. 测试与已知边界

测试：`tests/mesh_layers_topology.test.wang`（原生 6 项）覆盖会话保存/重开/推进、各重映射与失效选择、全层保存/文档重开/畸形输入、顶点色绘制/掩码/夹取/转移诊断、传播冲突/裁剪/镜像/简化。

```powershell
& ./build/wang-toolchain/release/wang.exe test tests/mesh_layers_topology.test.wang --native
```

边界与未实现项（诚实声明）：

- 这些模块提供数据接口；未在本次分配文件中接入 `AgentEdit` 计划分发、CLI 子命令或 GUI 绘制笔刷。当前测试直接调用模块 API。
- `remap_edit` 只对列出的拓扑操作给出完整映射；未知操作拒绝而非按位置猜测。
- 镜像/细分等新角点的自定义法线不会自动合成；新角点使用自动法线并在报告中体现。
- 表面材质转移按目标面重心采样一个点，不逐角点采样，也不保证大面跨越多个源材质区域时自动细分。
- 传播冲突明细最多保留 64 条，计数仍覆盖全部冲突。
- 未做任意高亏格网格的全局自交或性能基准；顶点色层为每顶点 RGBA，不是逐角点/逐UV岛颜色。
