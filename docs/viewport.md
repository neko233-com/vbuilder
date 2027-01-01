# 固定机位离屏诊断

`viewport inspect` 和 `viewport render` 使用同一套纯 Wang CPU 绘制路径，不打开窗口，不调用外部引擎。inspect 在内存中生成 PNG 摘要和拾取报告；render 仅写一个新 PNG，发布前核对工程及机位未变，执行已配置的美术审核门禁。

```powershell
$r = vbuilder-cli viewport inspect build/scene.vproject --view build/view.json --json | ConvertFrom-Json
vbuilder-cli viewport render build/scene.vproject --view build/view.json --expect-source $r.revision_sha256 -o build/first.png --json
```

也可以传 `.vbuilder`。下例适合原点附近、边长约 2 个模型单位的资产，默认坐标为 Z 向上：

```json
{
  "schema":"vbuilder.viewport/1","size":[640,480],"mode":"pbr","frame":0,
  "camera":{"type":"perspective","eye":[3,-5,2],"target":[0,0,0],"up":[0,0,1],
            "near":0.01,"far":100,"focal_mm":50,"sensor_mm":36},
  "background":[0.03,0.04,0.06],"display":"srgb","exposure":0,
  "white_balance":[1,1,1],"ambient":0.18,
  "lights":[{"direction":[0.4,-0.6,0.8],"color":[1,0.96,0.9],"power":1.2},
            {"position":[-2,0,3],"color":[0.65,0.8,1],"power":0.8,"range":6}],
  "pick":[[320,240],[100,80]],"through":false
}
```

- `size` 每边 8–2048。相机、裁面、点光源位置及范围为模型单位。透视以**水平**传感器尺寸和焦距（毫米）确定水平视场，默认 36、50。正交改用 `"type":"orthographic","height":3` 并去掉光学参数，height 是取景框垂直跨度。near / far 分别默认 0.001、1000000。up 不能平行视线。报告中的 `view.camera` 可序列化复用；不会因动作自动重构图。
- 可指定 `parts:["partA","partB"]`、`clip_box:[[xmin,ymin,zmin],[xmax,ymax,zmax]]` 隔离区域；剖切仅约束观察射线，不补盖、不修改几何。frame 为原时间轴帧号。
- 顶部左侧为像素 [0,0]，采样像素中心。最多 256 个 `pick`。默认只列第一处可见命中，`through:true` 按深度列出几何命中，包括被透明度或背面剔除的表面。`pick[].hits` 含原部件、原三角形 ID、姿态空间位置、法线、重心权、视轴深度、alpha、诊断值和可用的材质 UV。可将部件及面 ID 交给 [Agent 组件选择](component-tools.md)。重合面只取一处；单像素最多 24 层，达到上限查看 `limited_pixels`。
- 报告 schema 为 `vbuilder.viewport-report/1`；`revision_sha256` 固定资产，`view_sha256` 记录描述文件，`png_sha256` 针对 PNG 字节。每帧最多 100 万三角形、1200 万条射线、1.2 亿候选三角形；超限请降低分辨率或缩小部件范围。

## 模式与门限

| mode | 输出 |
|---|---|
| clay | 素模，忽略贴图与透明度。 |
| base / normal_map / metallic / roughness | 基色、切线贴图扰动后的世界法线、金属度、粗糙度。查看数据时建议 display:linear、exposure:0，白平衡全 1。 |
| pbr / cel | 使用[材质槽与图像](texture-tools.md)；前者用简化直接光和高光，后者使用材质自带的卡通光照。支持透明裁切、双面及前向透明合成，缺失通道退回常量，检查 `parts[].warnings`。缺 UV 的部件不采纹理，退回常量着色。不是外部引擎的参考实现。 |
| normals / backface | 未叠加贴图的世界空间平滑法线；面朝向（蓝为正面，红为背面）。`back_faces` 给出当前视角首个可见背面的部件与 ID。 |
| hard_edges / seams | 显示锐边/边界，或 UV 接缝。夹角阈值 `crease_degrees` 默认 45°。 |
| density / stretch | `resolution` 默认 1024，密度为像素/米，`density_min`、`density_max` 指定允许区间。拉伸为三角形二维映射的条件数，`stretch_limit` 默认 2。 |
| uv_issues | 退化洋红、越界黄、内部重叠红、翻转蓝、正常绿。仅检测同一部件内重叠。 |
| influences / budget | 每面三个顶点中的最大有效骨骼影响数与 `max_influences`（默认 4）比较；每部件三角数与 `max_faces`（默认 100000）比较。 |
| triangle_density | 每面三角密度，单位为三角形/平方米（按工程单位换算）；`triangle_density_max`（0–1e9，默认 1e9）为上限，退化面显示洋红。 |

`texture`、`normal`、`metal_rough` 是 `base` / `normal_map` / 金属粗糙度数据视图的实时预览别名，同样接受 `pbr` 与 `cel`。

调试模式直接编码颜色，不受曝光影响。`parts[].marked` 是整件标记数，`faces` 最多列出前 256 项；`visible_pixels`、`back_pixels` 只统计视口。每个像素的 `metric` 依所选模式分别表示密度、拉伸比、影响数或三角数/预算。没有 UV 时相关调试模式显示洋红。

报告还提供共享调试数据：

- `parts[].mode`、`over_budget`、`budget_ratio`、`max_faces` 与顶层 `over_budget` 列表（所有三角数超过预算的部件，不依赖当前模式）。
- `marks`：逐部件当前模式的标记统计 `{part,mode,marked,faces}`，可用于无窗口/桌面断言。
- `abnormal_faces`：最多 256 条可直接选中异常面的记录 `{part,face,mode,marked,metric,edges,points,normal,centroid}`；`ViewportScene.Scene.select_face(part,face)` 可按部件与面 ID 查询同一结构。`ViewportScene.debug_panel()` 给出全部模式与字段契约。

着色模式以线性 RGB 计算，材质图像按自身 space 解码；颜色先乘 `white_balance` 与 `2^exposure`，再按 `linear`、`srgb` 或 `reinhard`（分通道压缩后再转 sRGB）显示。白平衡各通道 (0,8]，曝光 −16 至 +16。默认一盏方向光，设 `lights:[]` 仅保留环境项。最多 8 盏灯，方向为表面指向光源的方向。该离屏描述是固定机位 CPU 预览；桌面实时路径通过共享的 `ViewportScene` 数据/适配器保持同一套参数与降级提示。

### 环境光与环境贴图

`view` 可选 `environment` 对象，用显式 PNG 等距柱状投影（equirectangular）支持 IBL 式环境光；原有方向光与点光源保持不变并与之叠加：

```json
"environment": {
  "path": "build/studio_env.png",
  "rotation": 30,
  "intensity": 1.0,
  "exposure": 0,
  "background": true,
  "background_intensity": 0.8
}
```

- `path` 必填，必须是当前工作目录或绝对路径可读的 `.png` 文件；通过纯 Wang `png.decode_rgba8` 解码，文件上限 16 MiB，解码像素上限 4 MiPixels，且宽 1–8192、高 1–4096。缺失文件、空文件、非 PNG 或损坏 PNG 会带明确 `environment` 错误拒绝，不写入输出。

- `rotation` 与 `azimuth` 二选一（不能同时出现），单位度，可为负数；默认 0，报告归一化到 [0,360)。正值使贴图绕 +Z 逆时针旋转。经纬映射：贴图第 0 行为 +Z 天顶，最后一行为 −Z 天底，u=0.5 为 +X，u=0.75 为 +Y；水平方向首尾相接，两极夹紧。贴图按 sRGB 解码为线性 RGB，先箱式降采样到最多 32×16，再生成至 1×1 的逐级模糊 mip。
- `intensity` 为 0–8（默认 1），`exposure` 为 −16 至 +16（默认 0），两者合成环境辐射倍率 `intensity * 2^exposure`。环境项调制 clay、pbr 与 cel 的 ambient、法线方向的漫反射以及反射方向的高光；粗糙度选择环境 mip 并衰减高光，金属度决定漫反射与 F0 颜色，因此金属/粗糙度变化可见。`base` / `normal_map` / `metallic` / `roughness` 数据视图不使用环境项。
- `background` 为布尔值（默认 false）；为 true 时，未命中几何的射线按视线方向采样环境贴图作为背景，`background_intensity`（0–8，默认 1）缩放该背景；false 时继续使用顶层 `background` 线性 RGB。顶层 `background`、`exposure`、`white_balance` 与 `display` 仍作用于最终像素。
- 解析后的报告 `view.environment` 会写入规范化配置及元数据：源图 `width`、`height`，归一化 `rotation`，`intensity`、`exposure`、`background`、`background_intensity`，以及降采样尺寸 `sample_width`、`sample_height`。这些元数据字段只读，不用于回填配置。
- 限制：现有 `png` 模块只解码非隔行 8 位 RGBA8、stored DEFLATE 块的 PNG（`png.encode_rgba8` 输出格式）；不支持 HDR/EXR、RGB8、压缩 PNG 或立方体贴图。环境贴图仅用于固定机位 CPU 预览的近似 IBL，不是物理精确的辐照度预积分。

### 色彩锁定、实时材质预览与共享面板

`view` 可选 `locks` 对象，键为 `exposure`、`white_balance`、`background`（布尔值），用于锁定对应调色控件；报告 `color_management` 按 `vbuilder.viewport-color/1` 输出当前值、`spaces`（数据线性、工作线性、显示变换）与控件列表。`ViewportScene.color_apply(state,changes)` 在应用调整时跳过已锁定字段并返回 `applied`/`skipped`。

`ViewportScene.preview_evaluate(part,face,mode,u,v,n,eye,p)`（`vbuilder.viewport-material-preview-eval/1`）统一评估 `clay`/`texture`/`normal`/`metal_rough`/`cel` 实时材质预览；缺少 UV 或对应贴图通道时返回 `degraded:true`、`degradation` 与 `channels_missing`，并回退到常量或几何法线。`ViewportScene.preview_controls()` 给 GUI/CLI 共用的模式表；`Viewport.Raster.paint_scene_reuse` 是消费 `ViewportScene` 提取数据的软件渲染适配器。

`ViewportCli.studio_panels()` 返回 `vbuilder.viewport-studio-panels/1`，集中暴露环境工作台（`environment`：路径、旋转、强度、曝光、背景与背景强度、滑块范围、4 个预设）、灯光（`lights`）、颜色（`color`）、材质预览（`preview`）、调试（`debug`）、代理状态（`proxy`）与剖面（`section`）的面板数据；桌面 UI 无需重复参数范围。环境报告的 `environment_panel` 字段给出当前值及 `controls`/`presets`。

相机 `eye` 与 `target` 除坐标数组外支持 [Agent 测量点](agent.md#scene-editing-and-measurements)，包括 `{"part":"base","locator":"socket"}`。使用静置坐标而非骨骼逐帧跟踪。工程中设为 `hidden:true` 的物体不参与离屏绘制；`pickable:false` 保留遮挡和着色但不返回拾取记录。通过 `through:true` 可拾取其后的可拾取物体。详见下节的对象与集合显示层规则。

### 对象与集合显示层规则

活动来源的 `sceneObjects` 行支持 `hidden`（或等价的 `visible`）、`frozen`、`export_excluded`、`pickable` 与 `collection`。集合状态可放在 `sceneCollections` 数组（每行含 `source`、`name` 与标志）或对象映射中，也可用 SceneDoc 风格的 `collections` 对象映射；标志为 `visible`、`frozen`、`export_excluded`、`isolated`，缺省分别为 true、false、false、false。集合标志向下继承到成员对象，聚合状态可由 `SceneEdit.collection_state` 查询。

- `hidden`、隐藏集合以及隔离时不在隔离集合内的对象不参与离屏渲染、像素统计和拾取；它们仍保留在文档与导出数据中，除非设置了 `export_excluded`。
- `export_excluded`（对象或集合）只从导出选择中排除，不改变离屏渲染与拾取；`SceneEdit.export_parts` 返回过滤后的网格副本，原文档 `parts` 与几何保持不变。
- `frozen`（对象或集合）保留渲染与着色，但从拾取中排除，并阻止 `scene.transform` / `align` / `distribute` / `snap`、`scene.locator` 和 `scene.object` 修改；仅未被集合冻结的物体可单独用 `frozen:false` 解冻。父级冻结同样阻止继承运动，且校验先于网格修改。
- 任一集合设置 `isolated:true` 时，视口和拾取只显示被隔离的集合；无集合或其它集合的对象视为 `isolated_out`。隔离不影响导出选择。
- 单条 `scene.object` 也可设置 `export_excluded`，并新增 `scene.collection`（`collection` 加 `hidden`/`visible`、`frozen`、`export_excluded`、`isolated`）修改集合状态。

数据层 API 位于 `src/SceneEdit.wang`：`validate(d)`、`record(d,part)`（含继承后的有效标志、`rendered`、`pickable`、`exportable`、`isolated_out`）、`report(d)`（schema `vbuilder.scene-visibility/1`，含 `objects`、`collections`、`render`、`pick`、`export` 列表）、`collection_state(d,collection)`、`set_collection_state(d,collection,state)`、`render_names` / `pick_names` / `export_names`、`export_parts`、`visible` / `can_pick` / `exportable`。`ViewportScene` 与 `ViewportCli` 在加载时调用同一校验；未知字段、错误布尔/字符串类型、重复对象或集合、冲突的 `visible`/`hidden`、非法定位器及非法集合定义都会返回 `E_SCENE` 或编辑错误，不会静默忽略。

### 灯光类型与逐灯阴影

`lights` 每项可用 `type` 指定 `directional`、`point`、`spot` 或 `area`（省略时按原有 position/direction 推断方向光或点光源）：

- `directional`：`direction`（表面指向光源）、`color`、`power`。
- `point`：`position`、`range`（>0）、`color`、`power`。
- `spot`：`position`、`direction`（光源指向场景）、`range`、`inner_angle`/`outer_angle`（度，默认 0/45，outer 0–180，inner≤outer）、`color`、`power`。
- `area`：`position`、`direction`（面光源朝向）、`width`/`height`（>0）、`color`、`power`；按有限面积衰减与发光面夹角近似。
- 每盏灯均可选 `shadow:true`（默认 false）：对场景 BVH 发射硬阴影射线，被遮挡时跳过该灯直接光；报告 `lights[]` 给出规范化后的类型、范围、角度、尺寸与 `shadow`。`ViewportScene.light_panel()` 暴露类型/控件契约。

### 任意剖面

除 `clip_box` 外，`view` 支持任意半空间剖面 `clip_plane:{"normal":[x,y,z],"point":[x,y,z],"flip":false}`。法向量自动归一化，默认保留 `dot(normal,p-point)>=0` 一侧，`flip:true` 反向；可与 `clip_box` 叠加。剖面仅裁剪观察射线，不修改几何、法线、UV 或导出数据。报告 `clipping`（`vbuilder.viewport-clipping/1`）列出 `clip_box` 与 `clip_plane` 的启用状态、归一化法线、点、翻转与保留侧；`ViewportScene.section_panel()` 提供面板契约。

### 共享场景批、拾取通道、剖视与帧分解

- `ViewportScene` 的 `Batch` 由部件提取生成，字段包括 `index/part/source/name/start/vertices/triangles/pickable/mode/geometry_sha256/instance_key/instance_group/instance_index/instance_count/bounds_*`；`Scene.adapter()` 与 `EngineFrame.extract_adapter()`/`EngineFrame.Live.adapter()` 输出同一 `vbuilder.viewport-scene-adapter/1` 数据，供无窗口与桌面实时路径共用。相同几何与材质自动归入实例组，`instancing` 报告列出组、重复三角数与节省绘制数；报告 `frustum` 给出各部件包围球在当前相机视锥内的可见/剔除结果，`Scene.cull(camera)` 可单独查询。
- `Viewport.Frame` 的离屏拾取缓冲新增 `bone` 与 `gizmo` 两个 int32 通道：`pick_bone/pick_gizmo/pick_report`、`Frame.paint_markers` 配合 `bone_markers`/`point_markers` 写入通道；`vp.pointer` 与 `pick_pointer/pick_bone_pointer/pick_gizmo_pointer` 将高 DPI 设备坐标和任意渲染缩放映射到帧像素，坐标偏移不会命中错位。重绘会清空全部通道。
- `Viewport.Raster` 记录最近一次绘制的快速/静止状态与剔除计数：`proxy_state()` 输出 `vbuilder.viewport-proxy/1`（`mode`、`badge`、`resolution_scale`、`dragging/playing`、`culling {culled,total,visible}`），`proxy_panel()` 给出 fast/full 显示数据；`set_interaction` 可标记拖动/播放状态。
- Apple Silicon 上，单视口静态大场景的 Cel 模式在松手后用 Metal 恢复全分辨率，按 45° 锐边逐角生成平滑法线。相同几何版本只计算一次。单个顶点的邻接角超过 2,048 时保留全部面，切回常规渲染。用[视口基准](cli.md#desktop-handoff)分别测首次上传、连续旋转、松手、重新拖动和原生窗口显示间隔。
- `DeliveryFrames.decompose(reference,actual,tolerance)`（`decompose_with` 可调 `edge_threshold`/`transform_residual`/`transform_fit`/`global_fraction`）返回 `vbuilder.frame-decomposition/1`，将差异分解为 `geometry`、`material`、`display_transform`、`sampling` 四项贡献（像素数、占比、误差占比、MAE/RMSE、最大差），并给出 `dominant` 与全局增益拟合 `transform {applied,gain,fit_fraction,residual_limit}`；分类为确定性启发式，报告 `notes` 说明规则。`EngineFrame.decompose`/`decompose_frame`/`decompose_files` 与 `encode(img)` 复用同一报告格式。

## 联动四视图与上传缓存 CLI

`viewport` 在不改变 `inspect` / `render` 行为的前提下新增两个 JSON 驱动的无窗口子命令：

```powershell
# 从包围盒/SceneDoc/部件描述构建四窗格联动报告；--apply 可持久化书签操作
vbuilder-cli viewport quad build/quad-request.json [--apply] [--json]

# 对比前后 viewport-snapshot 并输出上传/复用/变换更新计划；--disable-cache 强制全量上传
vbuilder-cli viewport cache build/cache-request.json [--disable-cache] [--json]
```

`viewport quad` 输入 schema 为 `vbuilder.viewport-quad-request/1`，输出以 `vbuilder.quad-view-report/1` 为根并附带最终 `workspace`、`active` 与 `applied` 字段，完整字段表见 [quad-view.md](quad-view.md#cli-用法viewport-quad)。`viewport cache` 输入 schema 为 `vbuilder.viewport-cache-request/1`，输出 `vbuilder.viewport-upload-plan/1` 报告，详见 [viewport-cache.md](viewport-cache.md#cli-usage-viewport-cache)。两者都严格校验参数、文件和 schema，失败返回带 `schema`/`ok:false`/`code`/`errors` 的 JSON；`E_USAGE` 退出码 2，其余错误退出码 1。`--json` 输出紧凑单行 JSON，否则输出格式化 JSON。


## 场景相机对象与 ViewportCamera 描述（VB-101）

场景文档（`SceneDoc`）中的 `camera` 对象可通过 `camera_description(doc,id)` 或 `EditorState.scene_camera_description(id)` 转换为可序列化、可直接交给 `ViewportCamera.Camera.read` 的相机描述：包含 `type`、`eye`/`target`/`up`、`near`/`far`、透视的 `focal_mm`/`sensor_mm` 或正交的 `height`，以及归一化取景框 `crop`（`[x0,y0,x1,y1]`）、输出尺寸 `output_size`（`[w,h]`）和可选 `clip_planes`（`{normal,offset,enabled}`）。`Camera.read` 严格校验这些字段，`Camera.describe` 保留非默认 `crop`、`output_size` 与 `clip_planes`；`camera.offset` 在非默认 `crop` 下按取景框映射射线偏移，默认 `[0,0,1,1]` 时与原行为逐值一致。

场景对象局部约定：镜头原点为 eye，局部 +Y 为视线方向，局部 +Z 为向上参考；旋转/缩放父级、负缩放或非等比缩放的 world_matrix 会正确作用于相机位置与方向。`framing` 可显式覆盖世界坐标 `eye`/`target`/`up`，并保留 `margin`、`lock_aspect` 元数据。非破坏剖切面 `section`（`enabled/normal/offset`）与相机 `clip_planes` 只约束观察/裁剪，不改写网格数据；`section_clips_point(doc,p)` 以 `dot(normal,p) < offset` 判断裁掉一侧。
