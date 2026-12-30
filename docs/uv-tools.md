# 角点 UV、岛和光照层

## UDIM

桌面 UV 编辑器顶部的 UDIM 数量决定下一次「打包 UV 岛」可用的连续格数（从 1001 起，1–10），不改变现有坐标。较窄的画布需加宽到 540 像素。每次打包可整体撤销，桌面上下文 `pack_tiles` 为该数量。

Agent 可按顺序指定 1–100 个不重复的目标格（1001–1100，每行十格，1011 在 1001 上方）。例如 `{"op":"uv.pack","part":"sleeve","tiles":[1012,1003],"padding":0.01,"lock":[0]}`。按岛完整放置，共用缩放；指定目标密度时放不下即拒绝，不自动降低密度。锁岛保留原位，镜像配对同格。格数是上限，不强制占满。

`agent probe --uv '{"tiles":[1012,1003],"margin":0.005}'` 按单格检查 outside 和 margin，每面返回 `tile`（跨格或越出支持网格为 0）。省略 tiles 仍按 [0,1] 检查，光照层仍限定单格。此功能保存 UV 坐标，不会自动生成或绑定分格图片。

使用 `agent probe --uv` 查询，使用 `agent apply` 里的 `uv.*` 修改，所有操作均保持三维顶点、三角形和蒙皮不变。默认操作当前材质 UV；没有 UV 的部件可先执行 `uv.unwrap`。[桌面 UV 工作区](studio.md) 复用这些操作中的展开、整岛变换、打包、松弛、密度与实时整岛拖动预览；选边手绘、切缝与锚定缝合也可在桌面使用，直边整形、命名/光照层等批量操作仍可使用 CLI / Agent 数据接口。

```powershell
vbuilder-cli agent probe build/Props.vproject --part sleeve --uv '{"resolution":2048,"limit":64}' --json
vbuilder-cli agent probe build/Props.vproject --part sleeve --uv '{"layer":"bake","issue":"margin","margin":0.004}' --json
```

- 返回 `layers`（已命名的快照）、`islands`（数量）、`summed_uv_area`（三角形绝对面积累计，有重叠会重复计算）、`selected`、`faces`。每行给三角形 `face`、`island`、`corners`、每角 `uv`、`seams`（含边界）、`issues`、`stretch` 和 `pixels_per_metre`。拉伸是三角形平面到 UV 雅可比的最大/最小奇异值之比，1 表示等比，0 表示无法计算；密度按面积比、正方形贴图边长与工程单位估计。
- 可按 `island`、`issue` 过滤。问题类型：`outside` 超出 [0,1]，`flipped` 有向面积为负，`flat` 三维或 UV 退化，`overlap` 三角形内部重叠，`margin` 与其他岛或外框的间距不足。过滤得到的 `face` 可直接用于三维面选择；单纯边界相接不算重叠。候选对上限 2400 万，超过就报错，不将未检查面视为合格。
- `resolution` 默认 1024，范围 1–65536。UV 距离均为归一化坐标，例如 2048 图上 4 像素为 0.001953125。分页在 `--uv` 对象内使用 `offset` 与 `limit`（1–512，默认 32）；有下页时返回 `next_offset`。
- 角点编号是 `3*face + 0/1/2`。岛按面序从 0 编号：仅当共边恰有两个面，且边两端角点的 UV 分别完全一致时连通。改线、切缝、改变局部角点后需重新查询。两个岛仅在一个顶点接触不会合并。

## UV 锁定组

```json
{"op":"uv.pack","part":"sleeve","lock_groups":[[0,3,4],[1,2]],"keep_overlap":true,"lock":[3],"tiles":[1012,1003],"angles":[0,90]}
```

`lock_groups` 每组至少两个岛，编号来自当前 `agent probe --uv`，同一编号只能显式指定一次。
`keep_overlap` 默认关闭。启用后按三角形内部重叠合并岛，仅接触边或角不会合并。
重叠关系可以跨组合并。组内所有角点使用同一次平移、旋转和等比缩放。
锁定任意成员会固定整组。打包器按整组的外接矩形留空，组内间距保持原比例。
可动组内的目标密度换算比例必须一致。已分组的岛不能同时参与 `mirror` 配对。

桌面 UV 工作区选中岛后，用「锁定组」选择 1–64 号组，用「加入组」加入或退出。
「固定岛」设置位置锁，「保留重叠」启用自动分组。点击「打包 UV 岛」应用。
分组随当前部件的岛划分保留，切换部件、重新打开场景或改变岛划分会重置。
输出的项目保留角点坐标。跨会话复用分组时请保存操作计划。

## 修改计划

下表每行均需另带 `op`、`part`。多行顺序生效，先用 `--dry-run` 查看结果，再输出新工程。

| 操作 | 参数与规则 |
|---|---|
| `uv.set` | `corners` 和一一对应的 `values:[[u,v],...]`，不改变共享顶点的其他角点。 |
| `uv.transform` | 选择器五选一：`corners`、`faces`、`islands`、`edges`、[三维 component](component-tools.md)。前三项是对应 ID 数组；`edges` 是一侧 UV 边的起始角点列表，终点为本三角形下一个角点；三维边选择则覆盖共享边的所有侧。组件选择不带 falloff。围绕 `pivot` 依次进行 `scale`、`rotate`（度）、`offset`；除旋转外均为二维数组。 |
| `uv.unwrap` | 不传 `seams` 沿用 Smart UV。传 `seams:[[a,b],...]` 以明确的三维边链切开，每岛沿三角邻接生成树依边长铺展，再打包。可传空数组展开已开口曲面。闭合或强弯曲面需手动增加接缝；回路共点取首次赋值，出现折返会拒绝，不保证消除所有重叠。可传 `padding`、`rotate` 同打包。 |
| `uv.seam` | `edges:[[a,b],...]` 指定完整切口（桌面「选边模式」→「手绘选边」拖动可构造相同的边列表，Ctrl 擦除，Esc 取消，点「切开 UV」提交），`face` 指明移动侧，`offset:[du,dv]` 非零。切口须使选定岛与另一侧分离。切口直接体现在 UV 中，不另外保留布尔标记。 |
| `uv.stitch` | 对 `edges:[[a,b],...]` 重建连接。默认平均等价角点。指定 `anchor_face` 时固定该面所在的 UV 岛，对另一整岛做旋转、平移和等比缩放，再精确吸附对应角点。限两个不同岛之间的双侧接缝；退化、相反 UV 朝向和不能等比重合的边链会被拒绝。不自动检查全岛重叠。 |
| `uv.straighten` | 同一岛上的 `rails:[[角点A,角点B],...]` 从左到右为各列的下、上端，按 `box:[u,v,width,height]` 等距排布，自动带动同 UV 的连通角点。不能重复同一 UV 点。 |
| `uv.relax` | `islands` 为岛 ID 列表，每岛通过 `pins` 指定至少两个不同的固定角点组，`iterations` 1–128。在当前面积密度下迭代减少边长误差。固定只在本步生效。 |
| `uv.density` | `islands`、`pixels_per_metre`、`resolution`，以角点平均值为中心分别等比缩放。单位比例 `unit_scale` 默认为工程中每单位对应的米数。缩放后请检查越界与重叠。 |
| `uv.pack` | `padding` 0–0.25，默认 0.01；`margin` 0–0.25（UV 间距，与 `padding` 取较大值作为与边框及其他岛的最小间距）。`angles` 是允许旋转角列表（1–4 个且不重复，取值仅 `0/90/180/270`，按升序整理），不能与 `rotate` 同时给出；省略时 `rotate:false` 为 `[0]`，`rotate:true` 为 `[0,90]`。每个可动岛从允许角中选择包围盒高度最小的角度，高度相同取较小角；只写 `[90]` 会强制旋转 90°；锁定岛不旋转。`lock` 是保持原位（逐角 UV 不变）的岛编号列表，仍作为其他岛的障碍；已锁定岛之间的重叠保留。最多 4096 岛。按高度分排、普通模式移动岛共用缩放比例，不是最优装箱算法。 |
| `uv.pack` 密度目标 | 另可给 `resolution`（1–65536）、`pixels_per_metre`（正数）与 `unit_scale`（正数，缺省 1.0）；目标密度要求同时提供 `resolution`。每个可动岛先按当前表面积/UV 面积独立换算到目标纹素密度，再按固定比例装入单位方形并计入 `margin`/`padding` 与锁定障碍；装不下时返回错误且不输出半成品。锁定岛保持原密度和原位置。`layout.packing()` 返回对象公开 `target_density`、`resolution`、`pixels_per_metre`、`unit_scale`、`margin`、`scale`、`angles`、`mirror_pairs` 及 `utilization`（已占包围盒面积/单位图集面积，含锁定岛，显式保留的重叠可能使其大于 1）。 |
| `uv.pack` 有意镜像重叠 | `mirror:[[a,b],...]` 声明有意镜像重叠的岛对：ID 必须互异且每个岛只用一次，两岛包围盒宽高必须一致，两者必须同时锁定或同时可动（一锁一动会拒绝），目标密度模式下两者的换算比例也必须一致。装箱时镜像对共用同一位置、角度和缩放，保持完全重叠及相反绕向；其他岛绕开其包围盒。`uv` 查询的 `overlap` 仍会如实报告这些面（镜像标记只属于本次打包参数，不写入网格）。 |

## 多套 UV 与静态 GLB

```json
[
  {"op":"uv.layer_save","part":"sleeve","name":"paint"},
  {"op":"uv.pack","part":"sleeve","padding":0.01,"rotate":true},
  {"op":"uv.layer_save","part":"sleeve","name":"bake","lightmap":true,"margin":0.004},
  {"op":"uv.layer_load","part":"sleeve","name":"paint"}
]
```

1. `uv.layer_save` 将当前角点快照存到工程 `uvLayers`，覆盖同名层必须显式 `replace:true`。每部件仅允许一个 `lightmap:true`，其 UV 不能退化、越界、重叠或低于指定间距。`uv.layer_load` 将一份副本载入当前材质层，不删除原快照；继续修改后需再次保存才会更新该快照。`uv.layer_remove` 按 `name` 删除。
2. 每行绑定 `source`、`part`、`name`、`topology_sha256`，并以 `uv_f64le` 保存按原三角角点排列的双精度 UV 十六进制，另有 `lightmap`、`margin`。变换不改变索引可继续使用；改变顶点数、角点顺序的拓扑操作需在同一计划中移除或替换失效层。快照不能随单独一份脚本迁移。
3. `vbuilder-cli agent export-uv build/Next.vproject -o build/Next.glb --json` 同时导出当前材质 UV（`TEXCOORD_0`）和标记为光照图的层（`TEXCOORD_1`），逐角回读核对 float32 后发布新文件。需至少一份光照层；光照层的间距约束仅在同一部件中检查，不约束不同部件共用图集。此命令导出静态几何，不导出蒙皮、动画或贴图文件，不改变普通 `project build` 与 `agent bake` 的默认输出。

## 二维 UV 工作区（UvWorkspace，VB-111）

`src/UvWorkspace.wang` 提供二维 UV 编辑器的无窗口状态/事务/面板数据层：在现有 `Core.Mesh.uvu/uvv` 角点数组与 `UvAnalysis.atlas` 岛定义上工作，不引入第二份 UV 存储，也不修改任何三维顶点/三角形/材质。它与 `UvTools` 的 `uv.transform` 使用相同的变换顺序（先缩放、再旋转、最后偏移，旋转为度且逆时针），覆盖联选、逐岛移动/旋转/缩放、撤销重做、取消预览、JSON 保存重开和严格校验。桌面 StudioUi/Agent 尚未接线，可直接消费 JSON 状态与命令调度器。

### 状态与校验

`create(mesh, part) -> Workspace` 克隆网格并记录只读几何摘要（`geometry_sha256`），所以工作区内的所有 UV 操作都不可能改动三维几何；`validate()`（或 `validate(w)`）会校验：非空部件名、UV 层存在且长度等于 `3*tcount`、坐标有限、几何摘要未变、选择模式与索引规范、岛 ID 有效、视图/网格/枢轴范围、撤销/重做与待提交快照结构。`create` 对无 UV / 空部件返回带非空 `error` 的对象，后续操作会继续拒绝。

选择集合按升序去重保存在 `corners`（UV 角点 `3*face+slot`）、`edges`（UV 有向边起点角点 `c -> uv.next(c)`）、`islands`（`UvAnalysis` 岛编号）。三种域互斥，选择方法会替换当前选择并设置 `mode`；空选择合法但不是变换目标。

### 公开 API

| 调用 | 说明 |
|---|---|
| `create(mesh, part)` / `load_text(text)` / `load_file(path)` | 创建或从 JSON 重开工作区（错误在返回对象的 `error`）。 |
| `validate()`（`validate(w)`） | 返回空串或确定性错误。 |
| `select_corners(ids)` / `select_faces(ids)` / `select_3d_face(face)` | 选择 UV 角点 / 三维面（展开为 3 个角点 + 联选三维面）/ 单面；接受 JSON 数组并拒绝越界、重复、非数组。 |
| `select_3d_corner(face, vertex)` | 三维面角点（按面内顶点匹配槽位）→ 对应 UV 角点。 |
| `select_uv_edges(ids)` | 选择 UV 有向边起点列表；变换目标为每条边两个端点角点。 |
| `select_islands(ids)` | 选择 UV 岛；变换目标为岛内全部面角点。 |
| `clear_selection()` / `set_mode(mode)` | 清空选择 / 切换 `corner|edge|island|face` 模式。 |
| `linked_selection() -> json` | 联选同步报告：`mode`、`uv_corners`、`uv_edges`（`[[start,next],...]`）、`islands`、`faces`（三维面升序）、`vertices`（三维顶点升序）、`target_corners`（所有实际受变换影响的 UV 角点升序）。 |
| `move_selection(du,dv)` / `rotate_selection(angle)` / `scale_selection(su,sv)` | 对当前选择做数值变换；默认枢轴为选择包围盒中心，或 `set_pivot(true,u,v)` 指定的显式枢轴。 |
| `rotate_selection_about(angle,pu,pv)` / `scale_selection_about(su,sv,pu,pv)` | 显式 UV 枢轴版本。 |
| `move_island(id,du,dv)` / `rotate_island(id,angle)` / `scale_island(id,su,sv)` | 逐岛变换，不改变当前选择；旋转/缩放绕岛包围盒中心。 |
| `set_uv(corners, values)` | 按角点顺序写 UV（`values` 为一一对应的 `[[u,v],...]`，不排序不并联其他角点），与现有 `uv.set` 语义一致。 |
| `transform_json(op) -> string` | JSON 变换：`{"op":"move","du":..,"dv":..}`、`{"op":"rotate","angle":..,"pivot":[u,v]}`、`{"op":"scale","scale":number|[su,sv],"pivot":[u,v]}`；未知字段/非法值拒绝且不改 UV。 |
| `set_view(zoom,pan_u,pan_v)` / `set_grid(size,visible)` / `set_pivot(has,u,v)` | UI 视图/UV 网格/显式枢轴状态（zoom 0.01–1000，网格非负）。 |
| `begin_preview()` / `commit_preview()` / `cancel_preview()` | 预览事务：预览期间可连续变换但只暂存一份前态；提交记为一个撤销步；取消恢复 UV 与选择，几何始终不变。预览期间禁止改变选择/保存/应用。 |
| `undo() -> bool` / `redo() -> bool` / `can_undo()` / `can_redo()` | 快照撤销/重做（最多 64 步），快照包含 UV 数组、角点/边/岛选择、模式、活动岛与枢轴；新编辑清空重做。 |
| `panel() -> json`（`panel(w)`） | schema `vbuilder.uv-workspace-panel/1` 的 UI 状态：`ok/error`、`part`、`mode`、`selection`（同 `linked_selection`）、`islands`（每岛 `id/faces/bounds/center/selected`）、`active_island`、`view:{zoom,pan}`、`grid:{size,visible}`、`pivot:{has,u,v}`、`undo_count/redo_count/can_undo/can_redo/pending`；无效工作区返回 `ok:false`、`code:"E_WORKSPACE"`。 |
| `serialize() -> json` / `save_text() -> string` / `save_file(path) -> string` | 输出 schema `vbuilder.uv-workspace/1`（`part`、`mode`、`geometry_sha256`、完整网格顶点/三角形/UV 数组、选择、枢轴、视图、网格、`history:{undo,redo}`）。`save_text` 对无效或预览中状态返回空串；`save_file` 原子写入并回读核对，拒绝预览中保存。 |
| `apply_uv(src) -> Applied { mesh, error }` | 校验 `src` 几何摘要/拓扑与工作区一致后，返回仅把 `uvu/uvv` 替换为工作区 UV 的网格副本；不改写传入网格，几何不同则返回错误。 |
| `command(op) -> string` | UI/Agent 命令调度器，返回空串或错误。支持 `select_corners`、`select_faces`、`select_3d_face`、`select_3d_corner`、`select_uv_edges`（别名 `select_edges`）、`select_islands`、`clear_selection`、`move`、`rotate`、`scale`、`set_uv`、`island_move`、`island_rotate`、`island_scale`、`set_view`、`set_grid`、`set_pivot`、`begin_preview`、`commit_preview`、`cancel_preview`、`undo`、`redo`。 |

### JSON 保存与重开语义

保存的 `mesh` 数组包含工作区几何与 UV，使文件可独立重开；加载 (`load_text` / `load_file`) 严格校验 schema、未知字段、网格/UV 数组长度、顶点/三角形索引、`geometry_sha256`、选择排序与范围、岛数、视图/网格/枢轴以及历史快照（含每份快照的 UV 长度/坐标范围、选择、模式、活动岛、枢轴），任何不一致都返回带非空 `error` 且不可操作的对象。浮点坐标经 JSON 十进制文本重开后按双精度解析，允许极小的十进制舍入差（比较请用容差）；历史栈（最多 64）随文件保存，重开后仍可撤销/重做。工作区不保存材质名称/颜色等无关字段；应用 UV 到工程网格时使用 `apply_uv` 返回副本或调用方复制 `uvu/uvv`。

命令示例：

```json
{"op":"select_islands","ids":[1]}
{"op":"rotate","angle":90,"pivot":[0.25,0.25]}
{"op":"scale","scale":[1.5,0.5],"pivot":[0.25,0.25]}
{"op":"begin_preview"}
{"op":"move","du":0.1,"dv":-0.05}
{"op":"cancel_preview"}
{"op":"undo"}
```

### 限制

- 纯无窗口状态层；不绘制 UV 网格/图像、不替代 StudioUi 的二维窗口，也不读取或写入图片贴图。
- 一次工作区绑定一个部件的一份当前 UV 层；多套命名 UV 层请使用 `UvLayers` + `uv.layer_save/load`，多部件请分别创建。
- 不提供切缝、展开、松弛、打包等网格算法（继续使用 `UvTools` / `UvLayout` 的 `uv.seam/stitch/unwrap/relax/pack` 等）；本模块专注联选、岛/角点/边编辑、事务与重开。
- 选择是角点域：移动单个 UV 角点不会自动带动共享同一顶点但不在选择中的其他角点；选择三维面会选中其 3 个角点，选择岛会带动整岛角点。预览期间禁止修改选择；撤销/重做在预览中返回 `false`，需先 `commit_preview` 或 `cancel_preview`。
- 保存 JSON 含完整网格与历史栈，大网格/长历史会增大文件；`validate()` 与几何摘要为 O(顶点+三角形)，大网格上频繁调用需由宿主缓存或按需调用。测试见 `tests/snap_ruler_uv_workspace.test.wang`（12 项）及既有 `tests/uv_tools.test.wang`。
