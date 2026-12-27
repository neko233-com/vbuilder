# 参考准备、相机配准和轮廓体融合

现有 [视图工作流](views.md) 保留不变。以下为纯本地 CLI，均接受 `--json`。输入图不覆盖，配准不会自动重绘或修改模型。所有图像路径在 JSON 所在目录中相对解析，不能使用绝对路径或 `..`。

## 分图与遮罩

```powershell
vbuilder-cli views panels sheet.png --json
$draft = vbuilder-cli views mask cleanup.json --dry-run --json | ConvertFrom-Json
vbuilder-cli views mask cleanup.json --expect $draft.fingerprint -o build/front.png --json
```

`panels` 先按空白行、再按行内空白列切分，适用于多行、非等宽设定页。左上角透明则用 alpha，否则按左上角底色的通道差异（至少 24）判断。返回带一像素余量的 `crops`（最多 256 个），顺序为从上到下、从左到右。文本、孤立附件也可能被识别；人工选择并将代表正侧背的裁区复制到原 `.views.json` 的 `crop`，不要假设检测结果就是视角顺序。

### 可交互切分模型（views split）

`views split PLAN.json --dry-run --json` 或 `views split PLAN.json --expect HASH -o NEW.views.json` 把切分提案与编辑结果固化为清单。输入为 `vbuilder.split/1`：`source` 为相对 PNG，`proposals`（1–64 个）含 `id/crop/order/flip/slot`，可选 `calibration` 含 `crop/ground_line/center_axis`，`edits`（最多 256 步）按顺序执行：

- `{"op":"order","id":"b","order":2}` 或 `{"op":"reorder","order":["c","a","b"]}` 调整顺序（最终顺序不得重复）；
- `{"op":"flip","id":"a"}` 翻转；`{"op":"crop","id":"a","crop":[x,y,w,h]}` 改裁区；
- `{"op":"drag","field":"ground_line","delta":2}` / `{"op":"set","field":"center_axis","value":16}` 拖动或设置标定线，越界会记录到 `errors` 且不修改状态；
- `{"op":"undo"}` 撤销上一步有效修改。

输出包含按顺序排列的 `proposals`、`calibration`、`undo_depth`、`errors` 和 `vbuilder.views/1` 形态的 `manifest`（含 `panels` 与 `calibration`；前三个顺序默认映射到 front/side/back，也可显式 `slot`）。只有标定十字落在对应面板裁区内时才写入该面板 `frame`。`-o` 写出的就是 `manifest`。

```json
{"schema":"vbuilder.mask/1","file":"source.png","mask":"matte.png","threshold":128,
 "strokes":[{"op":"erase","center":[13,60],"radius":8,"hardness":0.7},
            {"op":"add","center":[29,37],"radius":5}]}
```

不传 `mask` 时用源 alpha，否则用等尺寸 RGB/RGBA 遮罩的 RGB 均值。可选 `invert:true` 反相，再按可选 `threshold`（1–255）二值化。最多 2048 笔，像素中心为半整数，硬度 0–1，默认 1。将新 alpha 写入另一个 RGBA PNG，保留 RGB。指纹同时覆盖图像和配方。

## 配准、证据与留出点

`vbuilder-cli views register registration.json --json` 仅读取。以下 `assets`、`pairs`、`camera` 至少选择一项。

```json
{"schema":"vbuilder.registration/1","tolerance_px":2,
 "assets":[{"id":"front","file":"front.png","sha256":"替换为原文件 SHA256",
   "source":"observed","purpose":"fit","rights":"self","version":"1","height_mm":120,
   "yaw":0,"opacity":0.4,"confidence":1,"view":{"mask":"alpha"}}],
 "pairs":[{"name":"a","role":"fit","from":[0,0],"to":[3,4]},
          {"name":"b","role":"fit","from":[1,0],"to":[3,6]},
          {"name":"c","role":"holdout","from":[2,0],"to":[8,8]}],
 "camera":{"size":[100,100],
   "horizontal":[[0,50,100,50],[100,0,150,50]],
   "vertical":[[0,50,100,50],[-50,50,0,100]]}}
```

- `assets` 记录 1–32 张图。用途、权利说明与版本由用户提供，工具只核对原件哈希，不判断版权。世界参考面的像素锚点是 `frame` 的横轴及基线，对应原点；`u_mm_per_pixel` 和 `v_mm_per_pixel` 是沿图像右、下方向移动 1 像素的三维向量。yaw=0 为正面，90 为侧面，180 为背面。可传原有 `crop/frame/flip/mask/threshold`。每张参考面可写 `slot`（`front/side/back/detail/extra`，缺省由 yaw 推导）、`direction`（`left/right`，缺省 `right`）、`scale_lock`（布尔，缺省 true，表示共享身高尺度锁定）、`opacity` 与顶层 `flip`；方向与图像翻转合并到 `u_mm_per_pixel` 的水平符号，原图仍记录自身 `flipped`。生成候选标记为 `source:"generated"`，并以 `parent` 指向更早的图，不得自指。派生图和摘要重复图权重为零，已登记为生成的文件不能再作为观测图回灌。此项不检测重新编码或裁剪带来的近似重复。
- `pairs` 的像素坐标用于两张相同或近似机位参考的二维相似变换，不拟合独立横纵比例。最少两个不同的 `fit` 点；`holdout` 与 `guess` 不参与求解。三组分别报告数量、覆盖率、`rmse_px`、冲突数以及 `bias_x_px`/`bias_y_px`；`points` 定位每个标点。`analysis` 另给出透视可疑（径向残差对齐 `perspective`）、偏航差 `yaw_degrees/yaw_mismatch`、平移错位 `misalignment_px/misaligned` 与姿势不一致 `pose_mismatch`，只作诊断，不自动拉伸轮廓。
- `camera` 使用两组正交世界方向，每组 2–16 条像素线段 `[x0,y0,x1,y1]`，以最小二乘求消失点，假定主点居中、像素方形，计算焦距、水平视场、相机系方向、估计偏航/俯仰与逐方向残差 `residuals`。`max_residual_px`（缺省 2）限制残差；共线/平行、病态、主点不兼容正交方向或残差超限的透视会被拒绝，不硬套正交参数。不能确定绝对相机距离或轴的正负语义。

```powershell
# 把登记好的参考资产持久化为一个 views 文档（含 planes 来源、方向、透明度、尺度锁定和像素比例）
$doc = vbuilder-cli views planes registration.json --dry-run --json | ConvertFrom-Json
vbuilder-cli views planes registration.json --expect $doc.fingerprint -o build/reference.views.json --json
```

`views planes` 要求 `front` 槽位，`front/side/back` 共享同一 `height_mm`（尺度锁定）；`detail/extra` 只保存在 `planes` 数组中。写出的 `vbuilder.views/1` 文档可直接作为其它 views 命令的参考清单。

## 建模：融合多角度遮罩

```powershell
$draft = vbuilder-cli views fuse target.views.json --grid 48 --dry-run --json | ConvertFrom-Json
vbuilder-cli views fuse target.views.json --grid 48 --expect $draft.fingerprint -o build/hull.vbuilder --json
```

需要 `vbuilder.views/1` 的正、侧面；可选背面。与按截面放样不同，此命令用共用世界格点取所有剪影交集，保留投影中可观察到的开口和分叉；同一实体的分叉可重新连接为共享索引的表面。格点按最长边划分 `--grid`（16–96，默认 48）。用一致四面体分解提取边界，拒绝非封闭、退化、体积方向错误或超过 20 万三角形的结果。回放新脚本后才发布，单位 mm，部件名 `hull`。输出为 `mesh_snapshot`，未自动生成 UV、骨架或多边形流向；后续可用 Agent 局部修改或展开。实际分离的多块会作为同一部件的独立连通分量保留。

额外机位与带尺度的前表面深度可用独立配方替代参数中的 `target.views.json`：

```json
{"schema":"vbuilder.fusion/1","views":"target.views.json","options":{
  "angles":[{"yaw":45,"view":{"file":"diagonal.png","mask":"alpha"}}],
  "depth":{"file":"depth.png","near_mm":-30,"far_mm":30}
}}
```

`angles` 最多 8 张，与主模型同高，按 `X cos(yaw) + Y sin(yaw)` 投影到附加图横轴。深度图必须与正面裁区尺寸一致，以红通道 0–255 线性映射 `near_mm..far_mm`，再乘可选 `scale`（默认 1，必须为正）；`direction` 为 `front`（默认，保留表面之后的体素）或 `back`（保留表面前方的体素）；`on_conflict` 为 `fallback`（默认）或 `error`。透明像素是无效像素；报告 `depth_input.valid_pixels/invalid_pixels/conflicts/fallback`，全部无效或与侧面轮廓范围冲突超过 25% 时自动退回纯轮廓方案（或 `error` 直接拒绝）。可选 `normals` 为与正面裁区同尺寸的校准法线图（RGB 编码世界法线，类似 `scale`），同样报告 `normals_input` 有效/无效像素；透明或零向量像素无效，若多数有效像素与深度梯度方向相反也会退回轮廓方案。格点按真实观测与生成/推断约束分别统计为 `observed_voxels/inferred_voxels`、`regions.observed_fraction`。所有输入都影响试算指纹；生成图即使参与几何约束也不代表观察证据。不能恢复所有遮挡凹陷、亚格点细节、衣物分层或人体形变布线，不替代人工造型或画面验收。

`views inspect/build/compare` 的 `identity_candidates` 在正面或侧面出现多段重叠时返回 `ambiguous`、`front_runs/side_runs`、选中 `side_order` 以及 `forward`/`reverse` 两个候选配对；`sampling.ambiguous_overlaps` 汇总歧义数。显式 `side_order` 为 `forward` 或 `reverse` 且段数匹配时歧义消除，否则保留共享包络与多候选提示，不擅自判定左右肢体身份。

## 单图到多视图候选接口（views candidates）

`views candidates PLAN.json --json` 读取 `vbuilder.candidates/1`，保存 `base` 原图哈希、可选 `camera` 约束、默认 `params` 生成参数、`generator` 能力声明和 `candidates` 派生列表（最多 8 个）。每个候选记录 `view`、`parent`（必须是原图或更早候选，不得自指/成环）、`derived_from` 链、`params`、可选图像文件与哈希、`inferred_mask`（矩形数组或 `"all"`）及 `inferred_pixels/inference_fraction`。无图像或声明无生成能力时返回 `source:"inferred"`、`fallback:"silhouette_draft"`，绝不冒充真实背面或观测图。`decision` 为 `{"candidate","action":"replace"|"reject","fingerprint"}`：指纹等于当前输入指纹才执行 replace/reject 并给出 `views_patch`；过期返回 `decision_state:"expired"`、`applied:false` 及建议，不自动改写文件。

## 跨视图标注工作区（views annotate）

`views annotate PLAN.json --json` 使用 `vbuilder.annotations/1`。内置模板 `head_body`、`bony_pivots`、`local_detail` 提供头身、骨性支点与局部结构分组；`assets` 中每张图有唯一 `id` 与 `landmarks`（`id/group/pixel/side/role`，`side` 为 left/right/center，`role` 为 fit/holdout/guess）。`ops` 支持 `hide/show`（`group` 或 `groups`）、`hide_all/show_all`、`swap_lr`（交换 `_L/_R` 像素与左右侧标签）、`move` 与 `undo`。输出 `workspace`（可再作为输入 `state` 续编，JSON 往返不丢信息）、`undo_depth`、`errors` 以及 `stats`：按 fit/holdout/guess 分别统计数量、覆盖率、相对首图同名列点的 `bias_x_px/bias_y_px`，并给出模板覆盖率与可见分组数。`views register` 的 fit/holdout/guess 统计同样包含 `bias_x_px/bias_y_px/coverage`，验证集不参与求解。

## 语义部件模板（views parts）与停手门（views guard）

`views parts PLAN.json --json`（`vbuilder.parts/1`，可选 `category/id/query` 过滤）返回 head、torso、limbs、garments、accessories 五个类别共十种模板及可调参数范围；`selection` 中每项按 `id` 与 `params` 覆盖默认值并做类型/范围校验，返回解析后的 `selected`。模板只提供可选参数库，`manual_models_untouched:true`，不要求替换手工模型。

`views guard PLAN.json --json`（`vbuilder.stop/1`，字段 `target/target_exists/direction/decision/fingerprint/expired/differences/requested`）检查缺目标、方向错误/未验证与决定过期（决定指纹与当前 `fingerprint` 不一致）。命中时 `action:"stop"` 并给出 `blocked_reasons`、`differences` 和建议；无论是否命中都保持 `mode:"suggestions_only"`、`auto_actions:[]`、`executed_actions:[]`、`allow_generation/retopo/bake/model_edit:false`，不自动出第二张图、改模、重拓扑或烘焙整套动作。第一帧评审 `review measure/check` 的 `mismatch/stale/needs_review` 报告也带 `stop:true`、`auto_actions:[]` 与修复建议，只有明确批准才放行。

## 轮廓误差定位与结构验收

`views compare` 的 `error_regions` 按视图把漏出/额外像素映射到公开部件、连通组件（由三角面顶点并查集求得）与面号，并生成最多 16 组 `vbuilder.region/1` 试算配方（`part/center/radius`）及 `trial_recipes`；只提供只读建议，不执行自动整改。

`views accept PLAN.json --json`（`vbuilder.acceptance/1`）分别检查 fit/holdout 视图 IoU、深度 RMSE/最大误差、网格封闭与组件数、关节弯曲最大角度误差，阈值可在 `limits` 覆盖。即使正面 IoU ≥ 0.98，深度超限仍会以 `high_front_iou_wrong_depth` 拒绝；缺少留出视图、开放网格、多组件或弯曲超限也分别失败。

## 同名区域对照

`views register` 的资产可带 `"landmarks":[{"group":"collar","pixel":[120,84],"region":"coat","side":"left","role":"fit"}]`。像素为原 PNG 上的整数前景点，每图最多 256 个不同组。根对象的 `"identity":{"height_mm":2,"color_delta":32}` 指定高度差和 RGB 最大单通道差阈值。左右指物体自身，不随镜头翻转。首个具有非零证据权重的 fit 点为组基准；holdout、guess 和派生图不可当基准。报告 `identity_counts` 与 `identity_conflicts` 给出两张图、坐标、区域、左右侧、垂直偏差及颜色差。不做图像识别，不自动裁决哪个标注正确，也不把颜色差等同于材质错误。
