# 吸附与三维标尺（SnapRuler，VB-096）

`src/SnapRuler.wang` 是纯 Wang 的无窗口几何数据层：拖拽时吸附到顶点、边中点/最近点、面表面投影，按目标面法线对齐旋转，支持网格/步长/3D 游标吸附与多选共享枢轴；同时提供从表面捕捉点测量长度、夹角、间隙和厚度的三维标尺。所有距离使用工程模型单位；`meters` 通过 `Core.unit_scale(unit)` 换算，和 CLI `agent measure` / `geometry clearance` / `geometry thickness` 的读数口径一致。

本模块不打开窗口、不修改 StudioUi，也不替代桌面交互渲染；桌面端/Agent 直接消费下面的 JSON 报告与面板状态。重复调用相同输入得到逐字节相同的 JSON；所有请求字段严格校验，畸形请求返回带 `schema`、`ok:false`、`code`、`error` 的错误报告，不返回部分成功结果。

## 吸附查询 `snap(parts, request)`

返回 `Snap { data:json, error:string }`，报告 schema `vbuilder.snap-report/1`。`parts` 为 `List<Core.Mesh>`，部件名需唯一。

| 请求字段 | 说明 |
|---|---|
| `point` | 必填，拖拽光标/手柄当前 XYZ `[x,y,z]`。 |
| `modes` | 必填，1–7 个互不重复模式：`vertex`、`edge_midpoint`、`edge`、`face`、`grid`、`increment`、`cursor`。 |
| `threshold` | 可选，默认 `0.1`，必须正的模型单位距离；只限制表面/游标候选是否命中。 |
| `grid` | `modes` 含 `grid` 时必填且为正；把每个坐标吸附到网格步长的最近倍数。 |
| `increment` / `start` | `modes` 含 `increment` 时同时必填；把相对 `start` 的位移按 `increment` 取最近倍数。 |
| `cursor` | `modes` 含 `cursor` 时必填，3D 游标 XYZ；在 `threshold` 内吸附到游标。 |
| `normal` | 可选，源法线（非零），用于面法线对齐旋转。 |
| `align_normal` | 可选布尔，默认 `true`；为 `false` 时即使有 `normal` 也不旋转（仅平移）。 |
| `targets` | 可选，非空的目标部件名数组；省略时在全部传入部件中查找。 |

候选选择确定且可复现：

- 表面/游标候选只在距离 `<= threshold` 时参与；按距离升序，距离相同时优先级固定为 `vertex` < `edge_midpoint` < `edge` < `face` < `cursor`，同优先级再按部件下标和元素下标（顶点/边/面编号）升序。
- `edge_midpoint` 返回边中点；`edge` 返回边上最近点及参数 `t`。边来自 `ComponentGraph` 的唯一拓扑边。
- `face` 使用三角形最近点投影（内部/边/顶点都支持），返回 `face`、重心坐标 `bary` 和面法线 `normal`；退化三角形跳过。
- `grid`/`increment` 只有在没有任何表面/游标候选命中时作为回退；两者同时启用时取更近者，距离相同取 `grid`。
- 没有命中时报告 `snapped:false`、`point=input`、`delta:[0,0,0]`、`distance:0`、`target:{}`，`rotation` 为单位旋转。

成功报告字段：`schema`、`ok:true`、`input`、`snapped`、`point`、`delta`、`distance`、`modes`、`threshold`、`target`、`rotation`。`target` 含 `kind`、`point`、`distance`，以及按类型出现的 `part`、`vertex`、`edge`/`edge_vertices`/`t`、`face`/`normal`/`bary`。

`rotation` 始终存在：`aligned`（是否对齐面法线）、`axis`（单位轴）、`angle_deg`、`euler_deg`（与 `Core.vRotEuler` 同顺序 XYZ 度）、`quaternion_wxyz`。仅在目标为面且提供非零 `normal`、`align_normal:true` 时 `aligned:true`；`rotate_axis(p, axis, angle_deg)` 暴露同一 Rodrigues 旋转供调用方使用。

## 拖拽吸附与多选枢轴

- `selection_pivot(parts, names, mode) -> Pivot`：`names` 为非空唯一部件名数组；`mode` 为 `center`（选中部件并集包围盒中心）、`mean`（全部选中顶点平均）、`active`（第一个选中部件包围盒中心）。报告 schema `vbuilder.snap-pivot/1`，含 `point`、`min`、`max`、`parts`、`part_count`。
- `drag(parts, request) -> Drag`：纯计算，不修改网格。请求字段严格为 `selection`（非空唯一部件名）、`from`（拖拽起点/共享枢轴）、`to`（原始拖拽终点）、以及 `snap` 查询的 `modes`/`threshold`/`grid`/`increment`/`cursor`/`normal`/`align_normal`/`targets`。省略 `targets` 时自动排除 `selection` 中的部件；显式 `targets` 可包含任意部件。对 `to` 执行吸附（增量吸附以 `from` 为起点）；未命中时按原始 `to` 平移，不会把物体拉回原点。`point` 为最终枢轴位置；报告 schema `vbuilder.snap-drag/1`，含 `applied:false`、`from`、`input`、`snapped`、`point`、`delta = point - from`、`distance`、`target`、`rotation`，以及每个选中部件的 `centers: [{part,before,after}]`（包围盒中心按同一刚体变换计算）。
- `apply_drag(parts, request) -> Drag`：先完整校验，再对每个选中部件的所有顶点执行 `p' = R * (p - from) + point`（`R` 为面法线对齐旋转，未对齐时为单位矩阵），并返回 `applied:true` 报告。错误请求不修改任何顶点。不维护撤销栈，调用方需自行事务/快照（SceneEdit 的 `scene.snap` 走 AgentEdit 事务）。
- `surface_point(mesh, face, bary) -> SurfacePoint` 与 `capture_point(parts, capture) -> Capture`：供其他模块复用三角形重心点与捕捉描述解析。

## 三维标尺 `ruler(parts, unit, request)`

返回 `Ruler { data:json, error:string }`，报告 schema `vbuilder.ruler-report/1`。`unit` 为文档单位标签（非空、无首尾空白、最长 16 字符）；`meters = distance * Core.unit_scale(unit)`。捕捉点描述支持：

- 直接坐标 `[x,y,z]`；
- `{"part":"p","vertex":i}`；
- `{"part":"p","edge":[a,b]}`（中点）或额外带 `"t":0..1`；
- `{"part":"p","face":f}`（三角形重心）；
- `{"part":"p","anchor":"min|max|center"}`；
- `{"part":"p","surface":{"face":f,"bary":[w0,w1,w2]}}`（非负且和为 1，容差 1e-9）。

标尺模式：

1. **长度/夹角**：`{"captures":[p0,p1]}` 或 3 个捕捉点；可选 `mode:"length"|"angle"` 强制点数校验。报告 `kind`（`length` 或 `angle`）、`from`、`to`、`delta`、`distance`、`unit`、`unit_scale`、`meters`；三点时另有 `third` 与 `angle_deg`（与 `SceneEdit.measure` 同一公式，重合点报错）。
2. **间隙 `mode:"clearance"`**：`part`、`against`（不同部件）、可选 `threshold`（默认 0，非负）与 `limit`（1..8000000，默认 8000000）。调用 `MeshClearance.Scan.run`；报告 `min_distance`、`meters`、`surface_distance`、`contacts`、`inside_vertices`、`violations`、`samples`、`threshold`、`nearest`、`examples`。带符号的穿透距离与 CLI `geometry clearance` 的 `min_distance` 相同。
3. **厚度 `mode:"thickness"`**：`part`、可选 `minimum`（默认 0，非负）。调用 `MeshClearance.Scan.thickness`，要求闭合向外实体；报告 `min_distance`、`meters`、`violations`、`samples`、`minimum`、`nearest`、`examples`。数值与 CLI `geometry thickness` 的 `min_distance` / 违规面数一致。

## SceneEdit 集成

- `SceneEdit.measure` / `Point.resolve` 新增 `surface` 捕捉描述：`{"part":"p","surface":{"face":f,"bary":[...]}}`；原有 `anchor/locator/vertex/edge/face` 和 2/3 点输出字段、错误语义与单位保持不变。
- `SceneEdit.snap` 操作在原有 `from`/`to` 字段外新增可选 `snap` 对象，字段严格为 `modes threshold grid increment cursor targets normal align_normal`。选中部件（或集合）的共享枢轴从 `from` 拖到 `to`，按 SnapRuler 结果平移并可选按目标面法线旋转；现有冻结、父子层级、定位器、枢轴与 `has_pose` 保护照常生效，`receipt.snap` 记录吸附报告。不传 `snap` 时行为与旧版完全相同。
- `SceneEdit.snap_preview(document, request) -> json`：对文档部件执行 SnapRuler 拖拽计算并返回报告，不写文档。
- `SceneEdit.ruler_json(document, request) -> json` 与 `SceneEdit.ruler(document, request, out) -> string`：用文档实际 `unit` 调用标尺；`captures` 中的 `{"part":"p","locator":"name"}` 会先解析为场景对象定位器坐标。厚度/间隙与 CLI 使用同一 `MeshClearance` 引擎和单位换算。

## UI 面板/状态数据

`default_settings()` 返回 schema `vbuilder.snap-settings/1`（默认模式 `vertex/edge_midpoint/edge/face`、`threshold:0.1`、`grid:1`、`increment:0.1`、`cursor:[0,0,0]`、`align_normal:true`）。`validate_settings(settings)` 严格拒绝未知字段/非法模式/非正步长。`panel(settings, last_snap, ruler_report)` 返回 schema `vbuilder.snap-panel/1`：`ok`、`error`、`settings`、`controls`（7 个控件的 `id/label/group`）、`enabled`、`last_snap`、`ruler`；非法设置返回 `ok:false`、`code:"E_SETTINGS"`。StudioUi/Agent 尚未接线，可直接读取这些 JSON。

## 验证与边界

- 测试：`tests/snap_ruler_uv_workspace.test.wang`（12 项，含表面吸附、面法线旋转、多选枢轴拖拽/应用、畸形拒绝、标尺/单位、面板、SceneEdit 集成和 UV 工作区）。
- 边界：本模块不提供鼠标事件循环、窗口绘制、撤销栈或 CLI 子命令接线；厚度仅支持闭合向外实体的射线扫描，不支持从任意两个捕捉点推断“厚度”；面法线旋转只针对 `face` 目标；吸附/标尺报告只读，修改几何必须经 `apply_drag` 或 `SceneEdit`。
