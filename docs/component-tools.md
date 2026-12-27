# Agent 网格组件选择

`agent probe` 用 `--component` 直接传入 JSON；编辑计划中的 `mesh.move`、`mesh.transform`、`mesh.relax`、`mesh.inflate` 和 `mesh.mirror` 接受同一个 `component` 对象。它与 `vertices/range/region/all` 互斥。逐点绝对赋值仍要求显式原顶点 ID。

```powershell
vbuilder-cli agent probe build/model.vproject --part sleeve --component '{"domain":"edge","ring":[2,3]}' --json
vbuilder-cli agent probe build/model.vproject --part sleeve --component '{"domain":"face","island":10,"barrier":[[1,2]]}' --json
vbuilder-cli agent probe build/model.vproject --part sleeve --component '{"domain":"face","ids":[0],"invert":true}' --json
```

**域与 ID**：`vertex`、`face` 分别使用从 0 开始的原始顶点、三角形编号；`edge` 使用共享两个顶点的实际无向边，例如 `[2,3]`。返回的 `component.ids` 是选区本身，`vertices` 是去重后的受影响顶点，含权重 `selection`。两者使用相同分页参数，各自的计数和 `next_offset` 独立。仅在当前部件的静止姿态选取；坐标相同但索引不同的薄片或断缝不自动合并。查询中的帧决定返回的变形数据，不改变选择依据。

| 选择器（仅选一个） | 定义 |
|---|---|
| `ids` | 非空且域内不重复。例如边 `[[0,1],[1,2]]`。 |
| `island` | 指定域内一个元素。顶点沿边、边沿端点、面沿共边扩展到全部连通元素。 |
| `path:[a,b]` | 顶点或边域，两端均为顶点 ID。使用真实边长最短路，返回有序顶点或有序无向边。 |
| `loop:[a,b]` / `ring:[a,b]` | 边域。前者沿规则四边形网格顶点穿行，后者跨四边形走到对边。遇到极点、未配对面、边界等在 `stops` 记录位置；闭合时 `closed:true`。环切用的 `rails` 按种子方向定向，连续有序，分页取齐再使用。 |
| `box:[[x0,y0],[x1,y1]]` / `lasso:[[x,y],...]` | 零点为模型原点的正交投影，按点、边中点、面中心判断。套索 3–1024 点，奇偶填充。默认从 +Z 看向原点，+Y 向上，穿透选择。可设 `"view":{"eye":[0,-1,0],"up":[0,0,1]}`；`"visible":true` 用本部件三角面做双面射线遮挡。 |
| `feature:{"kind":"..."}` | 见下表。 |

三角网格无原生四边面信息：默认仅尝试相邻、绕序一致、法线夹角小于 90° 且共享唯一最长边的三角形。斜四边形或不希望推断时，明确传 `diagonals:[[v0,v2],...]` 指定全部配对对角线；不能让同一个三角形参与两组配对。这是数据层操作，不是鼠标交互。

| 域 | 可用 feature.kind 与同级参数 |
|---|---|
| vertex | `isolated` 未引用顶点 |
| edge | `boundary` 单面边；`nonmanifold` 超过两面；`winding` 两相邻面同向使用；`sharp` 两面法向夹角不小于 `degrees` |
| face | `duplicate` 相同三个索引（含第一份，同向和反向都计入）；`degenerate` 面积 ≤ 1e-18；`area` 面积在 `min,max` 之间；`normal` 与 `direction:[x,y,z]` 夹角不超过 `degrees`；`backface` 与 `direction` 相反方向夹角不超过 `degrees`（默认 90°，即背向视向的半球）；`thin` 细长三角：最小高/最长边 ≤ `ratio`（默认 0.1，范围 (0,1]）；`material` 按部件材质 `name` 匹配 |

`Diagnostics.check_profile` 的 `closed/sheet/cloth-single-sided/collision-proxy` 规则与这些面特征共用同一索引定义，见 [拓扑工具](topology-tools.md#拓扑诊断配置vb-079)。

**后处理顺序**：在同一域中 `add` 并入、`subtract` 减去 ID 列表；随后若 `invert:true`（默认 false），将当前域内全部元素的选中状态取反（按域内 ID 升序重建 ids）；再 `grow` 或 `shrink` 1–128 圈（互斥）。`invert` 保留 `add/subtract/grow/shrink` 的语义，例如先 `subtract` 再 `invert` 会把被减元素重新包含。收缩剔除邻接未选元素的元素。有序环/环圈选择（`loop/ring`）只接受 `invert` 作为后处理，不追加增删或扩缩。可选 `barrier` 是不可穿过的边列表。无结果时报错，不默认为全选。

最后的 `falloff` 按到最近已选点的最短网格边路程扩散，半径使用模型单位，曲线为 `smooth`（默认）、`linear` 或 `sharp`。法线方向用 `mesh.inflate`。显式局部轴 `basis` 先归一化 Z，再将 X 正交化，旋转仍按 XYZ 度数；`pivot:"selection"` 取满权重点的均值。示例：

```json
{"op":"mesh.transform","part":"sleeve",
 "component":{"domain":"face","ids":[5,6],"falloff":{"radius":2,"curve":"smooth"}},
 "basis":{"x":[1,0,0],"z":[0,-1,0]},"pivot":"selection","rotate":[0,0,5],"delta":[0,0,0.5]}
```
