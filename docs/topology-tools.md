# 按索引编辑三角网格

这些操作用于 [Agent 编辑计划](agent.md) 的 `ops`，每项还需 `part`。顶点、三角面和角点都从 0 开始；边是两个实际顶点 ID，不按空间位置自动焊接。每一步使用前一步的新编号。测量以模型单位为准。建议先试算，检查 `steps[].detail` 和最终拓扑；故意留口才用 `--allow-open`。这是数据编辑接口，不是鼠标工具，输出仍是三角网格。

例如在没有对角 UV 缝的标准 `box` 上加两圈线，沿支撑边滑动下环，再抬起顶面：

```json
[
  {"op":"mesh.loop_cut","part":"bar","rails":[[0,4],[1,5],[2,6],[3,7]],"closed":true,"cuts":2},
  {"op":"mesh.slide","part":"bar","rails":[[8,9],[10,11],[12,13],[14,15]],"factor":0.25},
  {"op":"mesh.extrude_faces","part":"bar","faces":[2,3],"distance":0.25}
]
```

## 改线和塑形

| 操作 | 参数与边界 |
|---|---|
| `mesh.extrude_faces` | `faces` 和 `distance`（面积加权区域法线距离）或 `delta:[x,y,z]`。保留顶面编号和原角点 UV，只在边界生成侧壁。可选 `individual:true` 逐三角形处理，邻接共面向同一方向可能产生重叠，需自行分开试算。不支持孤立点挤出。 |
| `mesh.inset_faces` | `faces` 加互斥的 [`thickness`](spec.md#even-panel-insets)（垂直于边的等宽内插，可加 `depth` 和 `segments:1..32`）、`factor`（(0,1) 内，向选中顶点算术中心收缩）或 `distance`（正数，沿各点到区域中心方向移动固定距离，超过 0.99 倍半径时夹紧）。可选 `individual:true` 每个三角形独立向内收缩；共享边的相邻面会产生重叠侧壁，需自行分开试算。回执记录所用模式和对应参数。 |
| `mesh.loop_cut` | `rails` 是沿带排序的平行边，各边均从同一侧指向另一侧，首边不重复。可选 `closed:true`、`cuts:1..128`。每对相邻边必须构成两个绕序一致的三角形，不能跨对角 UV 缝、极点、凹四边形或产生 T 接缝。每条轨道从起点向终点依次追加 cuts 个等距点。 |
| `mesh.slide` | `rails:[[移动点,目标点],...]` 必须为已有边。`factor`（0 到 1 之间）与 `distance`（非零，沿 `a→b` 方向的有符号定距，绝对值必须小于每条轨道边长）二选一。所有点按原位置同时移动，UV、权重随点保留；回执含 `slide_mode` 和对应数值。 |
| `mesh.bevel_edge` | 一条 `edge`、正 `width`，可选 `segments:1..64`、`profile:0..1`（非零至少两段，向原棱线拉近）。宽度不能跨越相邻三角形的对角，不做全局自交检测。 |
| `mesh.knife` | `path:[4,[5,6,0.4],7]`，命中点为原顶点 ID 或 `[原边起点,终点,比例]`。先整体校验 2–4096 个点、端点、因子 (0,1)、原边存在与不重复同边命中，再修改网格；失败不留下半改网格。结果须为连续边链；不执行屏幕射线拾取。可选 `through:true` 对与命中边空间重合的断开层同时切分（回执 `through`、`cut_vertices`、`layers`），默认只切显式命中的边。 |
| `mesh.bisect` | `point`、`normal` 为 XYZ；`keep` 为 `positive`、`negative` 或 `both`。双侧保留时共用剖面顶点；单侧可用 `cap:true` 对简单闭环耳切封口。不支持孔中孔，单环最多 2048 点。执行前可用 `AgentTopology.bisect_preflight(mesh, op)` 查询：返回 `ok/error`、保留侧为正向后的 `positive_vertices/negative_vertices/on_plane_vertices`、`removed_vertices/kept_vertices`、`removed_vertex_ids`、唯一 `crossing_edges`、`split_faces/removed_faces/affected_faces`、`affected_face_ids/affected_vertex_ids`（各前 128）、`face_range/vertex_range` 与受影响顶点包围盒 `min/max`。 |
| `mesh.rotate_edge` / `mesh.connect` | 指定 `edge` 旋转对角线，或指定 `vertices:[a,b]` 在唯一相邻三角对内建立另一条对角线。拒绝重边、凹面或对角 UV 缝。 |
| `mesh.dissolve` | `vertex` 或 `edge` 二选一，可选夹角上限 `angle`（度，默认 1，范围 0–90）。顶点模式消除封闭、无 UV 缝的扇心并重剖；边模式要求两相邻面法向夹角不超过 `angle`，通过凸四边形另一条对角线重剖消掉原边，拒绝边界/非流形边、UV 缝和凹面。边模式回执含 `dissolved_edge`、`new_edge`、`angle`；不是任意 n 边面合并。 |

## 开口和拼接

- `mesh.delete_faces` 接受 `faces`；`mesh.delete_edges` 的 `edges` 删除所有关联三角形，保留点；`mesh.delete_vertices` 的 `vertices` 删除点和关联面。
- `mesh.weld` 指定 `vertices`（至少两个），`target` 默认 `"last"`，也可以是其中一个 ID 或 `"center"`。中心合并将位置和形态取平均，权重归一化保留前四；其他模式保留目标属性。合并后去掉重复顶点的三角面，不自动清理重面。压缩只让尾部幸存点填空，回执 `moved_vertices` 列出 [原 ID,新 ID]；不能移除或重排锁权重点。
- `mesh.fill_loop` 的 `loop` 与已有边界绕序相反。默认同向平面扇形；偶数顶点可设 `grid_width` 为矩形第一边的分段数，按首边、右边、反向末边、反向左边排列，内部点按左右对应点插值。
- `mesh.bridge` 的 `loop` 与已有边界绕序相反，`other` 沿另一边界原绕序，两环必须至少三点且无重复顶点。点数相等时直接桥接；点数不同时必须显式给 `resample`：`"arc"` 按边界弧长分配新增点，`"index"` 按边索引均匀分配，把较短环在边界边上插点扩展到较长环的点数，避免生成交叉面；`<=4096` 点/环内可用。可选 `start:0..k-1` 旋转起点、有符号 `twist` 相对旋转另一环、`segments:1..128` 设置纵向分段。回执固定给出 `start/twist/segments/resample/resampled/source_counts/target_count`。
- `mesh.rip` 的 `faces` 从邻面边界断开，沿 `delta` 移动，不封侧壁。
- `mesh.separate` 以新 `name` 将 `faces`、顶点 `island` 所在连通域或 `material:"名称"` 拆到新部件。材质选择先按部件基础 `mat_name`，再用清单 `materialSlots` 的逐面记录覆盖；槽位拓扑摘要过期即报错。两侧至少留一面。共享点分别复制，保留原材料、角点 UV、皮肤、形态及其时间轨；材质槽的 `faces` 会分别重映射到保持/拆出部件的局部面号并刷新 `topology_sha256`，拆出部件采用
  所选材质名与颜色/金属/粗糙度。回执除 `new_part/faces/vertices` 外，含精确计数 `source_face_count/source_vertex_count`、`source_faces/source_vertices` 与 `face_map`、`vertex_map`（`kept`/`moved` 的 [源元素,新元素] 对，列表各截断到前 128 条，计数完整）。

原有角点 UV 跟随面或按原边各自插值；新填面、倒角和侧壁在有 UV 的网格上生成各自的局部 UV，**不保证与旧岛或其他新岛互不重叠**。新点依据来源复制或插值蒙皮与形态。局部几何门禁不证明无全局自交，也不代替对实际模型和变形帧的检查。

## 修改器与笔刷

以下命令在一次事务里生成新的几何；可重放原计划，未增加桌面实时控制器或常驻修改器栈。

| 操作 | 参数 |
|---|---|
| `mesh.symmetry` | 半网格沿对称面镜像。对称面可用旧参数 `axis:x/y/z` 与可选标量 `origin`，或任意 `point:[x,y,z]` + `normal:[x,y,z]`（两者互斥）。可选 `tolerance`（非负，默认 1e-7）吸附近平面点并夹到平面上；跨平面顶点默认夹到平面并作为共享接缝点（`clamp:false` 时保留旧限制并拒绝跨平面输入），完全位于对称面上的面会被移除，全部点/面都在平面上仍报错；上限 50 万点/100 万面。共用接缝点，镜像面保留来源角点 UV，形态位移反射；回执含 `joined_vertices/on_plane_vertices/clamped_vertices/removed_plane_faces/mirrored_faces`。绑定部件须明确 `copy_weights:true`，不自动交换左右骨名。仍是一次性数据操作，不是实时对称编辑。 |
| `mesh.solidify` | 对定向开面沿面积权重法线加厚，`thickness>0`，`offset` 从 -1（仅内侧）到 1（仅外侧），默认居中。翻转内壳绕序、闭合边缘；不修复窄处自交。 |
| `mesh.subdivide` | 三角 Loop 风格细分，`levels:1..5`，`boundary:fixed/smooth`，可选锐边 `creases:[[0,1],[1,2]]` 传至各层。角点 UV、权重与形态按边中点插值；不是 Catmull-Clark 四边面笼。 |

下表都需指定 `vertices`、`all:true`、`range`、`region` 或 `component` 之一。除最后两项外，可用 `mask:{"vertices":[0,1],"values":[1,0.4],"feather":2,"invert":false}` 冻结；省略 values 表示完全冻结，feather 按邻接扩散 0–32 次，不会弱化已冻结点。

| 操作 | 参数 |
|---|---|
| `mesh.deform` | `axis`、`pivot`、沿轴相对区间 `span:[start,end]`。扭转 `mode:twist`、弯曲 `bend` 的 `amount` 是角度，锥化 `taper`、拉伸 `stretch` 是相对增量（0.5 表示增加 50%）。区间外延续端点姿态。 |
| `mesh.lattice` | `min`、`max` 为笼子 XYZ 界限，`size:[nx,ny,nz]` 各 2–32，`deltas` 按 X 最快、Z 最慢列出控制点 XYZ 位移。笼内三线性插值，笼外不动。 |
| `mesh.curve` | 同 deform 的 axis、pivot、span，另给世界坐标折线 `path` 和初始上向量 `up`；按弧长重新布置截面，折点不自动圆滑。 |
| `mesh.displace` | `heights` 每个选点一个高度，乘 `scale` 沿原始面积法线移动。 |
| `mesh.pinch` | `stroke` 为 XYZ 折线，`radius` 控制平滑衰减，`strength:0..1` 沿切面拉近，`depth` 正值压入、负值凸起。 |
| `mesh.flatten` | `point`、`normal`、`side:positive/negative/both`、`strength:0..1`。只处理指定半空间。 |
| `mesh.relax_surface` | `strength`、`iterations:1..32`，每轮邻接松弛后按 [surface](surface.md) 条件贴回原表面；需要 `surface.tolerance`，不接受固定映射摘要。成功回执记录 `iterations`、`strength`、`selected`；贴回失败会指明首个失败顶点，原网格不写回计划。 |
| `mesh.project` | 指向另一部件 `source`，沿世界方向 `direction` 发射长度 `limit` 的射线，取第一个交点，沿反向保留可选间距 `offset`。漏射则拒绝此次操作。 |
| `mesh.conform` | `source` 和 `deformed` 是同顶点、同索引顺序的低模代理，`surface` 设定对应条件。按三角重心坐标移动锚点，并随局部切线框架旋转细节偏移，一次烘焙，不是跨帧绑定。 |

## 拓扑诊断配置（VB-079）

`Diagnostics` 在通用 `diagnose` 之外提供四套显式规则，供游戏资产按用途验收。规则只检查几何质量，不等于艺术验收或碰撞求解：

| 配置名 | 规则 |
|---|---|
| `closed` | 封闭实体：有限坐标、有面、无退化三角形、无开放边、无非流形边、绕序一致、无重复面且包围体积非零。 |
| `sheet` | 开片：在 `open_surface` 基础上要求存在边界，仍禁止非流形边、绕序不一致和退化面；允许同时含多个开片。 |
| `cloth-single-sided` | 单面布料：同 `sheet` 检查，另要求每个连通壳都有开放边界（不混入封闭实体），且无同向或反向重合的重复面。 |
| `collision-proxy` | 碰撞代理：封闭、有限、无退化/非流形/绕序错误/重复面，并且有向体积为正（朝外）；可含多个封闭部件，不限制面数预算。 |

`Diagnostics.check_profile(mesh, name)` 返回 `ok`、`reasons` 以及边界/非流形/退化/重复面/反向重复面/细长三角/封闭壳数量等明确计数；`Diagnostics.audit_faces(mesh, ratio)` 可单独取得重复面和细长三角统计（细长三角阈值：`|cross(u,v)| <= ratio * 最长边^2`，即最小高/最长边不超过 ratio）。未知配置名返回 `ok:false`。问题面可直接交给 [组件选择](component-tools.md) 的 `feature` 定位，无需手工翻索引。

## 持久拓扑会话、属性层与传播

以下能力补充既有索引拓扑编辑，详见 [网格层与属性](mesh-layers.md)：

- **持久拓扑会话**（`src/TopologyIndex.wang`）：`ix.session(mesh)` 一次建立顶点/边/面/角点邻接并保留 UV 接缝分裂角点；`validate(true)` 校验闭合流形，`validate(false)` 允许边界但拒绝非流形；`serialize()` 可写入文本，`reopen_session(text)` 校验后重新打开；`Session.apply(after, vertex_map, face_map, corner_map)` 用显式重映射推进会话并校验旧角点身份。
- **完整来源映射**（`src/MeshLayers.wang`）：`remap_edit(before, after, op, receipt)` 返回旧顶点/面/角点到新元素、旧边到新边列表以及新顶点来源，支持 split/weld/delete/extrude/inset/rip/bridge/fill/dissolve/symmetry 等；`remap_separate` 返回 kept/moved 两套映射。`select`、`check_selection`、`remap_selection` 把选择绑定拓扑摘要：未重映射时一律判 stale，元素被删除时丢弃并标记 stale，不会静默误指其他顶点。
- **多属性层**（`MeshLayers.Layers`）：同一网格保存多套 UV、每顶点 RGBA 顶点色、自定义角点法线、面材质槽、折痕权重和最多四影响蒙皮权重；`validate(m)` 检查范围、排序、归一化与拓扑摘要；`to_json/from_text` 及项目清单的 `meshLayers` 行支持保存重开不丢浮点（带二进制精确载荷），畸形数据或过期拓扑直接拒绝。
- **顶点色绘制/擦除（H06）**：`Layers.paint(mesh, op)` 支持 `vertices/range/all`、`mix/add/overwrite/erase`、strength、全数组或稀疏可反转 mask；按顶点号升序确定性混合，通道夹取到 0–1 并报告 `painted/clamped/erased/skipped/created`，非法输入不修改层。
- **传播与冲突（VB-074）**：`propagate(old, before, after, remap)` / `propagate_policy(..., "average"|"keep_first"|"reject")` 处理 UV、顶点色、蒙皮、角点法线、面材质和折痕；报告 `propagated/interpolated/dropped/conflicts` 及明细，失败不返回半成品层。
- **表面属性转移（D09）**：`SurfaceMap` 的 `Search` 新增 `color/material` 属性匹配；`MeshLayers.transfer_color` / `transfer_material` 复用已有 `surface` 约束并返回 `missing/ambiguous/max_distance/failures`；任何缺失或歧义整批拒绝，不部分写入。

这些是模块级数据接口，尚未接入 `AgentEdit` 操作分发、CLI 子命令或 GUI 笔刷；测试见 `tests/mesh_layers_topology.test.wang`。

## 细分曲面控制与笼/显示分离（VB-078，追加）

`src/Subdiv.wang` 的 Catmull-Clark 现在支持可选的 `Controls`（不传控制时默认行为保持光滑细分）：

- `controls()` 创建控制集；`ctrl.add_crease(a,b,weight)` 设置边折痕权重、`ctrl.add_corner(v,weight)` 设置角点锐度、`ctrl.set_boundary("smooth"|"fixed")` 设置边界插值规则。权重夹取到 0–1：1 为完全锐利/固定，0 为光滑，中间值按光滑与锐利规则插值。`smooth` 边界使用标准 Catmull-Clark 边界规则（边界边中点为中点，边界顶点为 `(6v+n1+n2)/8`）；`fixed` 固定边界顶点不动。
- `subdivide_controls(mesh, ctrl, levels)`、`subdivide_poly_controls(poly, ctrl, levels)`、`cc_once_controls(poly, ctrl)` 使用控制集细分；`subdivide` / `subdivide_poly` / `cc_once` 保持原签名并以默认光滑控制运行。折痕边与角点权重在多层细分中沿子边/原顶点继续传递。
- 角点 UV 按面角域插值：每个面独立求边中点 UV 与面心 UV，再写入四个子角；共享边两侧的 UV 缝不会在细分时被平均粘合，分裂角点保持分裂。有 UV 的输入路径（`subdivide` / `subdivide_controls` 检测到 `mesh.has_uv`）不对共面三角形做 UV 合并，避免丢失 UV 缝；无 UV 网格仍走原 `poly.from_tri` 共面合并路径。
- `cage_subdiv(mesh)` 返回 `CageSubdiv`：`cage_vertices()/cage_triangles()/cage_mesh()` 保留可编辑低模笼，`set_display_level(n)`（0–3）与 `display()` 按当前显示级别重新计算显示网格，不修改笼；`replace_cage(mesh)` 更新笼。
- `AgentTopology` 的 `mesh.subdivide` 兼容原有参数并新增：`crease_weight`（0–1，默认 1，作用于 `creases` 列表）、`corner_sharpness`（`[[顶点ID,权重0..1],...]`）、`display_levels`（1–5，仅记录显示目标级别）；回执新增 `display_levels`、`cage_levels`、`cage_vertices`、`cage_faces`、`output_vertices`、`crease_edges`、`sharp_corners`，传了 `boundary` 时记录 `boundary`。原有 `levels`、`boundary`、`creases` 行为与 UV 角点插值不变。
- 测试见 `tests/subdiv_kernel_exchange.test.wang`（立方体全折痕/半权重、角点锐度、平面 fixed/smooth 边界、2x1 UV 缝平面、笼与显示级别、AgentTopology 回执与错误输入）及既有 `tests/subdiv.test.wang`、`tests/topology_tools.test.wang`。限制：Catmull-Clark 路径支持 1–3 级；`Subdiv.wang` 仅保留单套角点 UV（不处理多 UV 层）；`AgentTopology` 仍是三角 Loop 风格的一次性网格细分，`display_levels` 是回执元数据，真正的非破坏显示由 `CageSubdiv` 数据 API 提供，尚未接入 GUI 修改器栈。
