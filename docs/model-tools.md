# 从引导线、剖面和衣片生成独立部件

[Agent 编辑计划](agent.md) 中的 `model.*` 操作均以 `name` 指定新部件，追加在已有部件之后，不修改来源。必须在显式绑定之前执行。输出是能继续编辑的网格快照，不是隐蔽的仿真状态。曲线编辑、发束组和服装结构是显式持久化的 JSON 数据（`vbuilder.curve/1`、`vbuilder.guide-group/1`、`vbuilder.garment/1`），可保存、重载并再次生成网格；开口发片、衣片等要显式允许开面。

## 持久曲线编辑（E01）

`vbuilder.curve/1` 文档保存 `kind`（`bezier` 默认或 `polyline`）、`closed`、`samples`（1–256，默认 8）和 2–4096 个控制点。每个控制点含 `position:[x,y,z]` 以及相对锚点的 `in`/`out` 切线向量（默认零）。`ModelTools.Curve`（`model.curve()`）提供持久读写和编辑：

- `load(json)` / `record()`：严格校验字段与类型，JSON 往返保持规范序列化（可写入文件后重新加载）。
- `add_point(index, xyz)` / `delete_point(index)`：按索引增删控制点；开放曲线至少保留 2 点，闭合曲线至少 3 点。
- `set_tangent(index, side, xyz, absolute)`：`side` 为 `in`、`out` 或 `both`；`absolute` 把 `xyz` 当绝对手柄位置，否则当相对切线向量；`both` 生成对称的入/出切线。`polyline` 不支持切线编辑。
- `set_closed(value)`：切换闭合；闭合采样自动从末点回到首点，不重复存储首点。
- `split(index)`：在内部锚点拆成两条开放曲线；开放曲线要求两侧各至少 2 点，闭合曲线沿两个方向拆成共享端点与拆分点的开放曲线。
- `join_with(other, tolerance)`：连接两条同类型开放曲线；首末端距离不超过 `tolerance` 时合并共享锚点，否则直接连接。闭合曲线不能直接 join。
- `sample(steps)` / `sample_record(steps)`：输出采样点、折线弧长和闭合标记。
- `trim(start, end)`：按归一化弧长 `[0,1]` 裁剪曲线（要求 `0 <= start < end <= 1`），在采样段上精确插值端点，输出开放 `polyline` 曲线；开放与闭合曲线均可用，闭合曲线裁剪后不再保留闭合标记，完整区间 `[0,1]` 为无操作。

同一组操作也通过纯 JSON 函数 `model.curve_op(op)` 暴露（操作名 `curve.add_point`、`curve.delete_point`、`curve.drag_tangent`、`curve.set_closed`、`curve.trim`、`curve.split`、`curve.join`、`curve.sample`、`curve.validate`），输入带 `curve` 文档，成功回执含 `ok:true` 与 `curve`（`split` 返回两条 `curves`，`sample` 返回 `sample`），失败返回 `ok:false` 与 `error`，不会静默修正越界索引或非法切线。

`model.curve`、`model.hair`、`model.card`（以及 `model.sweep`）除 `path`/`bezier` 外也接受 `curve` 对象；三者互斥。曲线自带的 `samples`/`closed` 生效，操作上的 `samples` 可覆盖采样密度。编辑后的曲线 JSON 可直接保存、重载并生成管、发束或双层发片。

## 发束引导组（VB-157）

`vbuilder.guide-group/1`（`model.guide_group()`）持久保存一组发束引导线及分组/碰撞元数据：

- 组级：`name`、`kind`（`hair` 默认、`card`、`curve`）、`width>0`、`sides`（卡片为 2，管至少 3）、`up` 非零宽向、`group` 标签，以及独立 `collision:{radius,group,proxy}` 元数据（半径非负，标签可空；`proxy` 只是持久引用，不嵌入网格）。
- 每条发束：唯一 `id`、持久 `guide` 曲线、`root`（默认曲线起点，生成时把引导线起点锚定到该位置）、非零 `direction`、横向偏移 `parting`、正长度元数据 `length`、末端相对宽度 `taper>0`、总扭转角度 `twist` 和 `revision`。

`load(json)` 严格校验重复 id、非法曲线/元数据、零方向、负半径等并保持规范 `record()` 往返。`build()` 只从持久引导线和元数据生成网格，返回 `StrandBuild`：`mesh`、每条发束的顶点/三角形区间、建网时的 `revisions` 以及含 `group`/`collision`/`strand_meta`/`local_updates` 的 `detail`。

局部编辑不需要重建整组：`edit_strand(index,op)` 接受 `curve_op`（单曲线操作，`split` 等产生两条曲线会被拒绝）和/或 `root`/`direction`/`parting`/`length`/`taper`/`twist` 改写，只增加目标发束的 `revision`；随后 `build.refresh(group,index)` 只重建目标发束并按顶点/三角形区间拼接回原网格，其他发束的顶点坐标与索引保持不动（即使增删控制点改变目标发束顶点数，也只移动后续索引并保留其余几何）。`model.hair`/`model.card`/`model.curve` 仍可从单条 `curve` 直接生成网格快照。

## 曲线、扫掠和头发

```json
[
  {"op":"model.curve","name":"wire","width":0.3,"sides":8,"up":[0,1,0],
   "bezier":[[0,0,0],[0,0,2],[1,0,3],[1,0,5]],"samples":12},
  {"op":"model.card","name":"bangs","width":1,"tip":0.15,"up":[1,0,0],
   "path":[[0,0,5],[0,-1,3],[1,-1,1]],"samples":3,"twist":15}
]
```

- `path` 是折线点；`bezier` 是三次曲线的起点及每段两个绝对手柄和终点（3n+1 个 XYZ），两者只能选一个。每段 `samples` 为 1–256，折线默认 1，曲线默认 8。回执报告采样数和折线弧长。
- `model.curve` 生成圆管；`width` 为直径，`up` 投影到第一截面作为宽向，不能平行于初始切线。可选 `sides`（3–128）、总扭转 `twist`（度）、`closed:true`。闭合时首尾未重合则直连，闭环扭转接缝需要人工检查。
- `model.hair` 发束、`model.card` 双列发片同样接受引导线、宽度、宽向和扭转。可选 `tip` 正末端宽度，`count:1..128`，多束时用 `spread` 指定最外两束中心间距。发束可设 sides。横向 U、根至梢 V 按弧长递增；多束复用相同 UV，不自动附透明纹理。
- `model.sweep` 使用引导线与闭合截面 `profile:[[x,y],...]`；`model.revolve` 使用 `profile:[[半径,z],...]` 和 `segments:3..128` 围绕 Z 轴旋转。沿用现有扫掠和旋转体内核。
- `model.text` 使用内置矢量笔画字体生成挤出三维文字网格：`text` 为 1–256 个 ASCII 字符（大小写字母、数字与常用标点，空格仅推进光标），`size>0`（默认 1）、`depth>0`（默认 `size*0.15`）、笔画粗细 `stroke>0`（默认 `size*0.08`）、字距 `spacing:0..8`（默认 0.5）、对齐 `align` 为 `left`/`center`/`right`、原点 `origin:[x,y,z]`，`font` 默认为 `builtin`（`stroke` 为同义名）。每个笔画挤出为封闭梁体并写入按整段文字包围盒归一化的角点 UV；回执 `detail` 含 `glyphs`、`font`、`width`、`height` 与 `depth`。不支持的字符、空文本或非法参数会被拒绝，不追加部件。也可用[外部字形](agent.md#outline-lettering)，将 `font` 改为含 `file`、`sha256` 的对象。此时 `size` 为一 em，字距默认为零，支持 TrueType、CFF 1、CFF2 默认实例和 TTC 字体集索引，可用 `font.layout` 指定 HarfBuzz 排版，不接受 `stroke`。
- `model.loft` 复用 `profile_loft`：`sections:[[z,x左,x右,y前,y后],...]` 从低到高，`segments` 为 8–256 中的 4 的倍数，可选 `pins:[[x,z,目标y,半径],...]`。

## 服装层次与穿插标记（VB-158）

`vbuilder.garment/1`（`cloth.garment()`，位于 `Garment.wang`）把服装结构独立于网格存储，`load(json, parts)` 针对当前部件列表严格校验，`record()` 规范往返：

- `layers`：1–256 项 `{part, layer:"inner"|"outer", thickness>=0}`，部件存在且不重复。
- `seams`：独立缝合边 `{id, part, other, edges, other_edges}`；`id` 唯一，`edges` 是 `part` 上成对的实际网格边，`other` 非空时必须指向另一部件并提供配对的实际网格边 `other_edges`。
- `collision_proxies`：独立碰撞代理引用 `{part, proxy, offset>=0}`；`proxy` 必须是另一已存部件（与 `part` 分开存储，不写入可见层或网格）。

`mark_intersections(garment, doc, frame, limit)` 对 `doc.posed(frame)` 的服装层做穿插标记：逐层调用 `SelfCollision.scan` 检查自穿插（忽略共享顶点的相邻面），再对所有层对调用 `SelfCollision.tri_tri` 检查层间穿插，受 `limit` 三角形对预算限制。报告 `vbuilder.garment-intersections/1` 含 `frame`、`hits`、`passed`、`pairs_tested`、`marked`（按部件/层列出被标记三角面索引）和 `collisions`（`kind` 为 `self` 或 `layer`，含双方部件、层、面索引与命中点）。它只报告/标记穿插，不自动消除穿插或移动布料。

## 衣片

- `model.pattern`：`source`、三角 `faces`、有符号 `offset`。沿原网格的面积加权顶点法线偏移，复制原材料和角点 UV。法线距离不能保证最小净空；可选 `min_vertex_clearance` 对候选顶点与原网格全部三角面的无符号距离做前置验收。
- `model.sew`：`source`、`other` 两片材质与 UV 层状态须匹配。`first` 按首片边界绕序列点，`second` 逆第二片边界绕序列点，两者为不重复的开放边界路径。按归一化弧长依次连三角条带，允许点数不同。可选 `tension` 在 [0,1) 内让首片靠近次片；`pleats`、`depth` 沿首片边界正弦打褶。不合并重合边，请保持缝宽。可选配对阈值 `max_length_ratio` 与 `max_gap` 在缝合前做只读预检；不提供则保持原行为。
- `model.drape`：`source`、固定顶点 `pins`（空数组表示无固定点）、`gravity:[x,y,z]`（模型单位/秒²）、步长 `dt`（秒，至多 0.1）、`steps:1..600`、每步边长约束 `iterations:1..16`、阻尼 `damping:0..1` 和刚度 `stiffness` 在 (0,1] 内。可选另一部件 `body` 和非负 `gap`，按最近定向三角面投影；`self_gap` 仅约束非邻接顶点，适合小衣片，有点对预算。可选 `self_collide`（厚度，0..1000）在每个迭代内对非相邻顶点—三角面做最近点分离，避免薄片折叠穿插，受顶点×面×步数×迭代工作预算限制；它不等同于连续三角形—三角形碰撞或物理精度保证。固定点不参与碰撞。结果为末步静态副本。
- `model.fluid`：在封闭矩形水池内做确定性的浅水高度场流体求解并生成水密水面—侧壁—底面网格快照。必填 `name` 与 `size:[width,depth,height]`；`grid:8..64`（默认 24）、`fill:0..1`（初始充水高度比例，默认 0.55）、`dam:0..1`（初始左侧水柱占 X 比例，默认 0.5）、`steps:1..600`（默认 60）、`dt:0.0001..0.25`（默认 0.016）、`gravity:0..100`（默认 9.81 标量向下重力）、`damping:0..1`、`viscosity:0..1`、`skin>0`（最小网格厚度，防止干单元退化）。求解器使用交错面速度、CFL 自动子步和反射壁，网格顶点/三角数与质量误差回执位于 `detail`（`solver:"staggered_shallow_water"`、`substeps`、`mass_start/mass_end/mass_error`、`volume`、`max_depth`、`kinetic_energy` 等）；输出仅依赖参数，可重复生成相同网格，不读取或写入外部 Mantaflow/第三方缓存。

- `model.ink`：把 `vbuilder.grease/1` 文档或 FilmInk 图层数组（`ink`）在指定帧采样为三维双面带状网格并作为新部件追加。可选 `frames`（默认取文档 frames 或 1）、`frame`（默认 0）、`height`（1..4096，用于把画布向下的 Y 映射为向上，默认文档/360）、`origin`、`right`、`up` 和 `scale`（正数，画布像素到模型单位，默认 0.01）。每条可见笔画的压力控制局部半宽，颜色按笔画宽度/透明度加权写入平均材质颜色；回执 `detail` 含 `schema:"vbuilder.grease.mesh/1"`、strokes、ribbon_points、vertices、triangles 与 `double_sided:true`。输出是开口双面带状几何，不生成闭合体积或 UV。
- [闭合浮雕](agent.md#ink-relief)使用 `mode:"relief"`，同平面笔画在交叉处合并。GPU 优先采样，CPU 生成正反面、共用轮廓和 UV。

已有骨链的发辫或裙摆可用 [anim.spring](pose-constraints.md#发辫与裙摆次级运动) 烘焙次级运动。生成网格不会自动添加绑定或骨链。

### Read-only seam alignment preview (direct geometry API)

Before sewing two authored garment panels, `SeamAlignment.preview(firstMesh,secondMesh,firstIds,secondIds,maxRatio,maxGap)` compares the two explicitly ordered boundary chains using the same direction convention as `model.sew`: the first follows its boundary, the second runs against its boundary. It requires unique original vertex IDs, valid directed boundary edges, finite indexed nondegenerate mesh geometry, at most 65,536 vertices and 131,072 triangles per mesh, and 2–4,096 vertices in each chain. Coordinates are bounded to ±1,000,000 scene units.

The preview matches normalized original arclength, not nearest points or an automatic alignment. It reports both lengths, first/second length ratio, symmetric ratio (the larger of the two directional ratios), maximum Euclidean gap at merged normalized arclength knots (earliest matching maximum), the normalized knot parameter, and RMS gap integrated exactly for the piecewise-linear difference, subject to floating-point precision. The maximum occurs at a union knot because the norm is convex on each linear interval. Explicit acceptance is symmetric ratio ≤maxRatio and peak gap ≤maxGap, with finite maxRatio in 1–1,000,000 and maxGap in 0–4,000,000 scene units. Malformed inputs return invalid; a valid measured preview can be refused by either threshold without losing its measurements. No geometry is moved, sewn, aligned or repaired. This is not a physical fit or cloth simulation check, and the existing default `model.sew` behavior is unchanged.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 289 functions/11 modules, zero diagnostics, three synthetic cases each in Source, WBC and native (9/9). Unequal sampling gave identical lengths and constant gap 1; a triangular relative path gave peak gap 1 at normalized t=0.5, RMS √(1/3), and symmetric length ratio √2. Threshold, direction, interior-edge, repeated/invalid ID and nonfinite controls refused. Initial strict checking refused two borrowed exact-knot returns; detached scalar copies resolved ownership without changing geometry or math. No actual sewing, CLI, publisher, renderer, GUI, document integration or user assets were tested.

### Optional seam alignment guard in garment sewing

Pass both numeric `max_length_ratio` (1–1,000,000) and `max_gap` (0–4,000,000 scene units) to the existing `model.sew` operation, or omit both. The opt-in guard checks source mesh and chain limits before dense selection, then measures original boundary chains through `SeamAlignment.preview` before candidate geometry is created, including before tension or pleats. It can refuse a valid measured gap or ratio without creating geometry. Direct `Garment.make(document,op)` detail includes `seam_alignment` with schema `vbuilder.seam-alignment/1`, `valid`, `accepted`, and `reason`; valid measured previews also include both lengths, both ratio measures, max/RMS gap, peak knot parameter and knot count. Early input/extent refusals need not contain the preview. Acceptance is not a guarantee that subsequent sewing succeeds or physically fits. No guard means no additional receipt field or change to the old candidate path.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: direct in-memory `Garment.make` fixture strict ownership 2242 functions/91 modules, zero diagnostics, three Source tests (3/3). Unequal sampling at length 2 on both sides, peak/RMS gap 1 and three knots, produced exactly the same candidate vertices, indices and UV values as the default operation: 7 vertices, 6 triangles, 18 UV corners, 3 seam faces and zero inconsistent edges. Gap threshold 0.9 refused with measured detail and no candidate; missing, invalid, reversed and oversized controls refused and original parts remained unchanged. No full CLI/ModelTools wrapper, WBC/native, publication, file output, physical simulation or user assets were exercised.

### Sampled garment intersection QA (direct document API)

`Garment.mark_intersections_frames(garment,document,frames,totalPairLimit)` accepts 1–32 explicit, strictly increasing, unique integer timeline frame IDs on an already validated in-memory rig/document. It reuses the existing single-frame intersection kernel and does not change that API or its full marked-face receipts. The new `vbuilder.garment-intersection-samples/1` compact report contains sampled frame, hits, marked-face count and tested pairs per frame, total hits and tested pairs, conservative pair bound, numeric clone slots, first collision frame (-1 if none), and earliest frame with maximum hit count (including zero for all-clean samples). It does not retain full collision lists. Invalid geometry, frame order or budget returns failure with empty sample rows rather than partial success.

Admission precedes posing: at most 256 parts and garment layers, at most 2,000 total selected triangles and an inclusive requested total unordered-pair bound ≤2,000,000 across all sampled frames. The maximum total clone budget is 4,000,000 numeric mesh-list slots (XYZ, indices, UV corners for all document parts across samples), not a process memory or entire pose-evaluation work bound. Source and selected posed mesh geometry are checked for finite coordinates within ±1,000,000 scene units and valid index extent. Existing validated document/rig semantics apply. This reports discrete sampled triangle intersections only, not continuous collision, thickness/clearance, physical fit, garment repair or simulation.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 2249 functions/91 modules, zero diagnostics, three direct Source tests (3/3) on an original two-triangle in-memory skinned document with a real timeline. Four sampled frames [0,6,11,12] produced two hits and four tested pairs; first collision and earliest worst frame both 11. Every compact row matched the existing single-frame result. Clean frames selected the earliest zero-hit worst frame and no first collision; one-less total pair budget, duplicate/out-of-range frame and malformed index refused with no sample rows. Original parts/skin remained unchanged. Initial strict check refused a moved selected-parts list on the repeated frame loop before tests; only indexed scalar iteration changed. No full CLI, native/WBC, file output, renderer, GUI, publisher or user assets were exercised.

### Optional pattern vertex clearance guard

`model.pattern` optionally accepts `min_vertex_clearance` in 0–4,000,000 scene units. The default operation remains unchanged without this key. Direct `Garment.make(document,op)` checks source geometry, index and populated UV cardinality, coordinate/offset bounds and exact distinct extracted vertex count × all source triangles ≤2,000,000 before generating a candidate. The guard measures the unsigned closest point-to-triangle Euclidean distance from every generated vertex to every original source face (including unselected faces), using the existing `Bvh.Projection.face` kernel. It refuses invalid/degenerate triangles rather than ignoring them. The `vertex_clearance` detail (`vbuilder.pattern-vertex-clearance/1`) includes requested minimum, measured minimum distance, earliest candidate vertex/source face at the minimum, tested pair count and acceptance. Inclusive distance ≥ requested threshold accepts; a measured refusal preserves the detail but returns no candidate. Early invalid inputs need not contain a measurement. This is vertex sampling of an unsigned surface distance, **not** triangle-wide clearance, signed/inside classification, physical fit or continuous collision.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 2247 functions/91 modules, zero diagnostics; three direct in-memory Source tests (3/3). A single flat panel at offset 0.25 accepted exact 0.25 clearance and matched default vertices/indices/UV; an unselected parallel source triangle at height 0.5 gave only 0.125 clearance to a candidate offset 0.375, so request 0.25 refused and request 0.125 accepted. Invalid threshold/index, degenerate source triangle, and logical 2,000,070 pair budget refused without a candidate. Original source remained unchanged. No full CLI, native/WBC, file output, renderer, GUI, publisher or user assets were exercised.

### Bound pattern extraction (direct typed data API)

`Garment.extract_bound_pattern(sourceMesh,rig,targetName,faces,offset)` creates detached mesh and skin data from an already bound source on the same skeleton without touching the document or rig. It is separate from the ordinary unbound `model.pattern` Agent operation and does not modify that default behavior. An opt-in trace in the actual existing extraction loop records output face → source face in ascending source-face order and output vertex → source vertex in first-encounter order. The typed result includes `mesh`, `skin`, `source_vertices`, `source_faces`, `morph_transferred:false`, and `error`. The source mesh uses at most 65,536 vertices and 131,072 triangles, valid finite XYZ/UV geometry and unique explicit faces. It requires a distinct target name, one exact dense source skin and no existing target skin; the existing `SkinRebind.rebind` identity maps validate the whole source skin on the unchanged skeleton. Each selected row preserves exact ordered positive joint weights, DQ and lock, and copies inactive Delta Mush settings; zero-weight padding is canonicalized to joint zero. Active/invalid Delta Mush, malformed weight data, source geometry or selection refuse with no mesh/skin/maps. The output has the existing pattern geometry/material/corner UV plus the explicit subset skin; this is not automatic fitting, topology correspondence or a rig publication path. No morph, animation or document state is transferred.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 2256 functions/92 modules, zero diagnostics and three direct in-memory Source tests (3/3). A tetrahedron requested faces [3,2] and returned actual face map [2,3] and vertex map [0,3,2,1], matching default candidate geometry/indices/UV exactly. A one-face extraction removed the unused source vertex with map [1,2,3]. Ordered weights/DQ/locks and inactive Mush settings were checked, detached output mutations did not change the original, and invalid selection/active Mush/bad weights/malformed index refused atomically. Initial strict admission rejected writes through a borrowed trace parameter before tests; the private trace is locally owned and returned in the corrected implementation. No full CLI, native/WBC, GUI, renderer, file output, publisher, user assets, actual pose or morph correctness was exercised.

### Explicit independent morph subset on bound panel extraction

The separate direct `BoundPatternMorph.extract(sourceMesh,rig,targetName,faces,offset,names)` API takes exactly zero offset and 1–64 explicit, unique source target names. The old bound panel API remains mesh/skin-only with `morph_transferred:false`. The new result wraps that unchanged detached `panel` and a separate detached `shapes` library, with an outer `morph_transferred:true` only for the requested independent target subset on success. It preserves caller target order, names, default weights and ranges, and surviving sparse row order and offsets; vertex IDs are translated through the actual existing extraction source map. Explicit targets with no surviving delta remain zero-response targets. It bounds the source vertices (65,536), shape roster (512), selected count and total sparse input rows (2,000,000), and validates selected topology status, finite ranges and bounded finite offsets, raw sparse index cardinality/identity and source ID bounds. Masks, outgoing drivers/inbetween channels, incoming shape-driver references/inbetween ownership, unknown/ambiguous names, target-part shape conflicts and nonzero offset refuse atomically. It does not reinterpret an offset rest, transfer animation or driven/masked shape graphs, modify the rig/document, infer anatomical correspondence, or publish anything.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 2261 functions/93 modules, zero diagnostics, three direct in-memory Source tests (3/3). Original tetrahedron face extraction maps [1,2,3]; two selected independent shapes in caller order retain exact ranges/defaults and their sparse row mapping. Direct `Morph.mix` on both original and extracted rest meshes at the test weights produced identical mapped vertex coordinates. A selected target whose only delta was on an excluded vertex stayed an explicit zero-response target; detached offset edits left the source unchanged. Nonzero offset, duplicate name, mask, outgoing bone driver/inbetween and incoming shape driver/inbetween ownership, invalid range and malformed sparse rows refused with empty geometry/skin/shapes. No full CLI, native/WBC, publisher, animation track, actual posed skin, GUI, file output, renderer or user assets were exercised.
