# 联动四视图工作区（QuadView）

`src/QuadView.wang` 为 VB-102 提供纯 Wang 的四视图**数据、相机与解析报告契约**，并且已经接入桌面编辑器 `StudioUi` / `GuiApp`：Studio 持有真实的 `vbuilder.quad-view/1` 工作区，按解析报告在桌面画布中渲染真实 2×2 视口（每个窗格使用自己的相机/投影/矩形），支持点击切换活动窗格、最大化/恢复、书签和活动窗格 `axis_lock` 对移动 Gizmo 的过滤。`render --view quad` / `--view quad` 仍是单张离线图片，与桌面交互四视图是两条共用同一套数学契约的路径。

## 工作区文档

schema 为 `vbuilder.quad-view/1`。`quad.defaults()`（别名 `quad.workspace()`）返回初始四窗格，所有窗格共享中心与选中对象 ID，各窗格独立保存缩放和锁轴：

```json
{
  "schema": "vbuilder.quad-view/1",
  "center": [0, 0, 0],
  "selection": ["Body"],
  "panes": {
    "front":       {"zoom": 1, "axis_lock": "y"},
    "side":        {"zoom": 1, "axis_lock": "x"},
    "top":         {"zoom": 1, "axis_lock": "z"},
    "perspective": {"zoom": 1, "axis_lock": "locked"}
  },
  "maximized": "",
  "bookmarks": {}
}
```

- 四个窗格 ID 固定为 `front`、`side`、`top`、`perspective`。前三者是正交相机，最后一个是透视相机。
- `center` 是全部四个窗格共享的对齐中心，坐标采用项目默认 Z 向上、模型单位。`selection` 是共享的、无重复的对象 ID 列表，最多 10,000 项，单个 ID 最长 256 个 UTF-8 字节。新工作区初始 `selection` 为空；解析报告前必须设置非空选择，否则会被拒绝。
- 每个窗格只保存自己的 `zoom`（0.01–1000，正数）和 `axis_lock`（`x`、`y`、`z`、`locked` 之一）。默认锁轴取正交视图法线轴，透视窗格默认 `locked`。修改共享选区或中心只更新工作区根字段，不会重置各窗格的缩放与锁轴。
- `axis_lock` 是传给桌面/操作层的约束数据：x/y/z 只允许沿对应世界轴移动，`locked` 冻结移动。可用 `axis_delta(axis, delta)` / `filter_axis_delta` 获得过滤后的位移；模块本身不拦截交互输入。
- `maximized` 为空或单个窗格 ID。最大化只改变这一个字段，不修改 `panes`、共享字段或任何已存书签。`restore_maximized()`（别名 `restore_layout()`、`unmaximize()`）恢复四窗格布局。
- `bookmarks` 保存命名视图快照（中心、选区、四窗格缩放/锁轴、最大化状态），最多 64 个，名称 1–64 字节。保存与恢复都做深拷贝；之后修改工作区不会污染已存书签。恢复格式错误的书签会返回非空错误且不改变当前状态。

## 主要 API

| 调用 | 作用 |
|---|---|
| `defaults()` / `workspace()` | 新四窗格工作区。 |
| `validate(ws)` | 严格校验 schema、字段、中心、选区、四窗格、最大化和全部书签；成功返回 `""`。 |
| `set_selection(ws, ids)` / `select` | 设置共享对象 ID 列表；空列表、非法或重复 ID 被拒绝。 |
| `set_selection_in_scene(ws, doc, ids)` | 先按 SceneDoc 对象 ID 校验存在性，再设置选区。 |
| `set_center(ws,x,y,z)` / `set_center_v` / `set_center_json` / `align_center` | 设置共享对齐中心。 |
| `align_to_selection(ws, doc)` / `align_to_bounds(ws, bounds)` | 把共享中心对齐到选中 SceneDoc 对象包围盒中心或显式包围盒中心。 |
| `selection_bounds_parts(parts, ids)` / `align_to_parts(ws, parts)` | 按命名部件列表计算选中包围盒 / 把共享中心对齐到选中部件包围盒中心（桌面 Studio 使用）。 |
| `set_zoom(ws, pane, zoom)` / `pane_zoom` | 修改/读取单窗格缩放，其他窗格不变。 |
| `set_axis_lock(ws, pane, axis)` / `set_axis` / `lock_axis` / `pane_axis_lock` | 修改/读取单窗格锁轴。 |
| `maximize(ws,pane)` / `set_maximized` / `restore_maximized` / `maximized_pane` | 最大化单个窗格或恢复，非法窗格被拒绝。 |
| `save_bookmark(ws,name)` / `restore_bookmark` / `delete_bookmark` / `has_bookmark` / `bookmark_names` | 视图快照存取。 |
| `resolve_scene(ws, doc, w, h)` / `resolve` | 从 `vbuilder.scene-doc/1` 选中对象的网格世界包围盒生成确定性四窗格报告。 |
| `resolve_parts(ws, parts, w, h)` | 从命名 `List<core.Mesh>` 的选中部件包围盒生成报告。 |
| `resolve_bounds(ws, bounds, w, h)` | 从显式 `{"min":[x,y,z],"max":[x,y,z]}` 包围盒生成报告。 |
| `pane_view(ws,pane,bounds,w,h)` | 解析单个窗格的相机与世界相机（返回带 `ok` 的对象）。 |
| `bounds_from_parts(parts)` | 返回部件并集的包围盒 JSON；失败带 `error`。 |
| `axis_ok`, `axis_delta`, `pane_ids`, `is_pane`, `projection_for_pane` | 枚举与约束辅助函数。 |

解析函数既可直接返回报告 JSON，也可通过 `Resolution` 类（`resolution()`）获得 `data`、`error`、`code`。错误报告含 schema、`ok:false`、稳定错误码和说明：

- `E_WORKSPACE`：工作区结构错误。
- `E_SELECTION`：选区为空、选中对象/部件不存在或没有可用几何包围盒。
- `E_SCENE`：SceneDoc 文档无效。
- `E_BOUNDS`：包围盒格式错误或 `min` 大于 `max`。
- `E_USAGE`：报告宽高不在 8–8192。

解析只依赖输入文档、包围盒与参数，不含时间戳或随机值，相同输入得到相同 JSON 字符串。SceneDoc 选区按对象世界矩阵变换顶点后取并集；非 mesh 对象不贡献几何，若整个选区没有任何网格顶点则拒绝。`resolve_parts` 要求选区 ID 能在传入部件名中找到。

## 相机约定与可序列化 WorldCamera

坐标系为 Z 向上。四个窗格的观察方向（从中心指向相机眼睛）固定：

| 窗格 | 投影 | direction | up | 视线 forward | 屏幕 right |
|---|---|---|---|---|---|
| `front` | 正交 | `[0,-1,0]`（从 -Y 看） | `[0,0,1]` | `[0,1,0]` | `[1,0,0]` |
| `side` | 正交 | `[1,0,0]`（从 +X 看） | `[0,0,1]` | `[-1,0,0]` | `[0,1,0]` |
| `top` | 正交 | `[0,0,1]`（从 +Z 俯视） | `[0,1,0]` | `[0,0,-1]` | `[1,0,0]` |
| `perspective` | 透视 | `normalize([1,-1,0.75])` | `[0,0,1]` | 指向中心 | 由 ViewportCamera 推导 |

每格报告先给出一个可序列化的 `world_camera`（schema `vbuilder.world-camera/1`），包含 `pane`、`projection`、`center`、`direction`、`up`、`zoom`、`radius`、`distance`、`near`、`far`；正交另有 `height`，透视另有 `focal_mm`（50）与 `sensor_mm`（36）。`camera` 由它派生，使用现有 [ViewportCamera](viewport.md) 的字段格式（`type`、`eye`、`target`、`up`、`near`、`far` 及正交 `height` 或透视 `focal_mm`/`sensor_mm`），可直接交给 `ViewportCamera.Camera.read`：

- `eye = center + direction * distance`，`target = center`。
- 取景半径至少按 0.5 处理，并留 1.2 倍边距；正交 `height` 按窗格宽高比保证水平/垂直均容纳取景球，`zoom` 增大时取景范围缩小。透视通过调整眼睛距离（除以 `zoom`）缩放，不改变焦距与传感器。
- 正交相机眼睛距离不随 `zoom` 改变，只有 `height` 改变；缩放一格不影响其他三格。
- `world_camera` 与派生 `camera` 都随共享中心移动，因此修改选区/中心后四个窗格一致更新。

## 解析报告

schema 为 `vbuilder.quad-view-report/1`。成功时根对象包含 `ok:true`、`width`、`height`、共享 `center` 与 `selection`、`bounds`（`min`、`max`、`center`、`radius`、`frame_radius`）、`maximized`、`layout`（`quad` 或 `maximized`）和 `panes`。`panes` 始终含四个键，每格包含：

- `id`、`projection`、`visible`、`rect:{x,y,w,h}`；
- 共享 `center` 与 `selection` 的副本、本格 `zoom` 与 `axis_lock`；
- 本格 `world_camera` 与 `camera`。

普通 2×2 布局中 `front` 在左上、`side` 在右上、`top` 在左下、`perspective` 在右下；奇数宽高时右/下格吃掉余数像素。最大化某格时该格 `rect` 覆盖完整 `width × height` 且 `visible:true`，其余三格 `visible:false` 但仍保留各自的解析相机（按原 2×2 格尺寸），报告仍是完整四窗格结构。恢复布局后报告与最大化前逐字节一致。

## 桌面集成（Studio / GuiApp）

桌面编辑器现在真正消费本模块，不再只是模块级测试：

- **真实工作区状态**：`StudioUi.Studio` 持有 `quad_ws`（`vbuilder.quad-view/1`）、`quad_active`、`quad_enabled`。共享 `selection` 从 Studio 当前选中部件同步（有活动对象时取当前选中的单/多选；无选择时回退为全部部件名），共享 `center` 在选择或场景变化时对齐到选中部件包围盒中心；书签恢复会同步回 Studio 选择并保留书签中的中心。外部可用 `quad_sync_from_scene()`、`quad_report(w,h)` 读取解析结果。
- **真实 2×2 视口渲染**：`Viewport.Frame.paint_quad_report(...)` 按解析报告遍历可见窗格，把窗格 `rect` 映射到画布子矩形，并用该窗格的 `camera`（`eye/target/up` 与正交 `height` 或透视 `focal_mm/sensor_mm`）构造视口投影，复用现有 Viewport 光栅器/着色/选中描边/深度与 ID 平面。四个窗格不是占位图：同一帧内每个窗格都有真实几何、可拾取 ID，并有不同的相机内容、边框和窗格色标；最大化时只渲染目标窗格。拾取仍使用同一 ID 平面的 `Frame.pick`，所以点击物体在四视图中照常工作。
- **活动窗格与交互**：点击视口内某窗格坐标（`quad_activate_at` / `quad_pane_at`）切换 `quad_active` 并重绘活动边框。滚轮缩放当前活动窗格的 `zoom`（不影响其他三格）。`maximize(pane)` 将活动窗格设为该格并最大化，`restore` 恢复四格；状态变化严格遵守解析报告的 `layout/maximized/panes.*.visible`。
- **书签**：`quad_save_bookmark(name)` / `quad_restore_bookmark(name)` / `quad_delete_bookmark(name)` 直接读写工作区 `bookmarks`；恢复会还原中心、选区、四格缩放/锁轴和最大化状态，且不会污染已存快照。
- **锁轴过滤 Gizmo**：`quad_enabled` 时活动窗格的 `axis_lock` 被用于移动 Gizmo 拖拽预览与提交（`quad_filter_move(axis, amount)`，内部调用 `filter_axis_delta`）。`x/y/z` 只保留对应世界分量，`locked` 冻结移动；旋转/缩放不受影响。非四视图模式不改变原有 Gizmo 行为。
- **桌面 CLI 标志**（`GuiApp`）：
  - `--quad` 启用四视图；`--no-quad` 关闭（默认单视图，行为与旧版一致）。
  - `--pane front|side|top|perspective` 设置活动窗格（非法值退出码 2）。
  - `--quad-maximize PANE` 最大化指定窗格并启用四视图；`--quad-restore` 恢复四格布局。
  - `--quad-bookmark NAME` 在当前状态保存书签；`--quad-bookmark-restore NAME` 恢复书签（可按参数顺序在同一进程内先存后取）。恢复不存在的书签返回错误。
  - 键盘快捷方式：`Ctrl+Shift+Q` 切换四视图，`Ctrl+Shift+M` 最大化活动窗格/恢复，`Ctrl+Shift+B` 保存快速书签 `quick`，`Ctrl+Shift+R` 恢复 `quick`。
- **捕获 JSON 与 BMP 冒烟**：`GuiApp --capture out.bmp --json` 输出的捕获 JSON 增加顶层 `quad` 对象（schema `vbuilder.gui.quad-state/1`）：`enabled`、`ok`、`layout`（`single`/`quad`/`maximized`）、`active_pane`（别名 `active`）、`maximized`、`axis_lock`、`panes_visible` 数组、`panes` 映射（每格 `visible/projection/rect/zoom/axis_lock`）、共享 `center/selection/bounds`、`bookmarks` 名称与 `bookmark_count`；并在顶层提供 `quad_enabled`、`quad_layout`、`quad_active_pane`、`quad_maximized`、`quad_panes_visible` 便捷别名。四格 BMP 每个窗格都有非空真实像素且彼此不同。

示例：

```powershell
build/bin/vbuilder.exe examples/quad_plate.vbuilder --select plate --quad --capture build/quad.bmp --json
build/bin/vbuilder.exe examples/quad_plate.vbuilder --select plate --quad --quad-maximize side --capture build/quad-side.bmp --json
```

## 限制

- 本模块本身仍是无窗口数据/相机/报告契约；桌面绘制通过 `Viewport.Frame.paint_quad_report` 消费解析报告完成，模块不直接管理窗口或 GPU API。
- 相机只按共享中心、视野包围盒半径、缩放和固定视角生成；透视窗格没有独立轨道角字段。桌面端透视窗格同样使用解析出的固定方向相机，不提供四视图内的自由轨道环绕；需要轨道相机时仍由单视图 `View` 路径负责。
- 书签只保存工作区状态快照，不保存网格、材质或工程文件，也不做文件读写；桌面进程内的书签不会跨进程持久化（CLI `viewport quad --apply` 才把书签写回请求 JSON）。
- 桌面四视图只改变显示/活动窗格/锁轴过滤，不改变单视图的轨道相机状态、脚本或几何与材质数据。
- 所有错误均为确定性字符串/JSON 错误，不生成部分报告。

## CLI 用法：`viewport quad`

```powershell
vbuilder-cli viewport quad build/quad-request.json --json
vbuilder-cli viewport quad build/quad-request.json --apply --json
```

输入文件必须是 JSON 对象，schema 为 `vbuilder.viewport-quad-request/1`，字段严格校验（未知字段、未知窗格、非法值都会以 `E_INPUT` 拒绝）。文件上限 256 MiB。

| 字段 | 必填 | 说明 |
|---|---|---|
| `schema` | 是 | 固定为 `vbuilder.viewport-quad-request/1`。 |
| `bounds` / `scene` / `parts` | 三选一 | 几何包围盒来源，必须且只能提供一个。`bounds` 为 `{"min":[x,y,z],"max":[x,y,z]}`（可带只读的 `center`/`radius`/`frame_radius`）；`scene` 为完整 `vbuilder.scene-doc/1` 文档，按对象 ID 选区解析；`parts` 为 1–10,000 项 `{"name":"part","min":[x,y,z],"max":[x,y,z]}`，名称唯一，选区 ID 必须匹配部件名。 |
| `selection` | 否 | 共享选区对象/部件 ID 数组；解析报告前必须非空。 |
| `center` | 否 | 共享对齐中心 `[x,y,z]`，默认 `[0,0,0]`。 |
| `size` | 否 | `[width,height]` 整数，范围 8–8192，默认 `[640,480]`。 |
| `panes` | 否 | 可选的部分窗格覆盖对象，键只能是 `front`、`side`、`top`、`perspective`；每项可含 `zoom`（0.01–1000）和/或 `axis_lock`（`x`/`y`/`z`/`locked`）。未给出的窗格/字段保留 QuadView 默认值。 |
| `axis_locks` | 否 | 可选的部分窗格锁轴表，例如 `{"front":"x","perspective":"locked"}`；在 `panes` 之后应用。 |
| `maximize` | 否 | 单个窗格 ID 或空字符串，映射到工作区 `maximized`。 |
| `active` | 否 | 当前活动窗格 ID（必须是四个窗格之一）；缺省时若 `maximize` 非空取其值，否则为 `front`。仅作为结果元数据回传。 |
| `bookmarks` | 否 | 工作区初始书签对象，格式同 `vbuilder.quad-view/1` 的 `bookmarks`（最多 64 个）。 |
| `bookmark_ops` | 否 | 最多 64 项的书签操作数组，按顺序执行，每项严格为 `{"op":"save"|"restore"|"delete","name":"bookmark"}`。`restore` 会恢复中心、选区、四窗格与最大化状态。 |

示例：

```json
{
  "schema": "vbuilder.viewport-quad-request/1",
  "size": [640, 480],
  "bounds": {"min": [-1, -1, -1], "max": [1, 1, 1]},
  "selection": ["Body"],
  "center": [0, 0, 0],
  "panes": {"front": {"zoom": 2, "axis_lock": "x"}},
  "axis_locks": {"side": "y"},
  "maximize": "front",
  "active": "front",
  "bookmark_ops": [{"op": "save", "name": "home"}]
}
```

`--apply` 只持久化书签变更：要求 `bookmark_ops` 至少包含一次 `save` 或 `delete`，否则返回 `E_USAGE`。报告解析成功后，以原子写入把最终 `workspace.bookmarks` 更新回输入 JSON 的顶层 `bookmarks` 字段（其余字段语义不变，文件会被规范化为紧凑 JSON 并补换行）；不带 `--apply` 时不修改输入文件。

成功结果以 `vbuilder.quad-view-report/1` 为根（与 `QuadView` 解析报告字段一致：`ok:true`、`width`、`height`、`center`、`selection`、`bounds`、`maximized`、`layout`、四窗格 `panes`），并附加：

- `errors`：成功时为 `[]`；
- `workspace`：操作后的完整 `vbuilder.quad-view/1` 工作区（含最终 `bookmarks` 与 `maximized`）；
- `active`：解析后的活动窗格 ID；
- `applied`：布尔值，是否执行了 `--apply` 写盘。

相同输入与参数得到逐字节相同的 JSON（`--json` 输出紧凑单行，否则 pretty 多行）。错误结果沿用同一 schema：`ok:false`、`code`、`message`、`errors:[message]`。`E_USAGE` 退出码 2，其他错误退出码 1；错误码包括 `E_USAGE`、`E_READ`、`E_INPUT`、`E_WRITE` 以及解析阶段的 `E_SELECTION`、`E_BOUNDS`、`E_SCENE`。
