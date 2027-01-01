# 参考图 → 三视图轮廓 → 可编辑底模

这是可选的 Wang 原生工具，**不会修改已有模型，也不要求项目迁移**。从一张图能测的是相机下可见的形状。看不见的后脑、左右厚度、衣服下的人体结构、发束交叠和光照下的真实颜色均不唯一。这里的“单图生三视图”指**对齐的轮廓草图**，不是生成三张同一人物的精细立绘。无需网络、模型权重或 Blender。

已有 [.vproject 工程](project-flow.md) 时，先运行 `project status P.vproject --json`。配置 `referenceViews` 后，所有 views 子命令都可直接传 `P.vproject`；compare 和 texture 自动选择工程入口，此时不再传 --model。

## 先选入口

三视图对照、投射贴图和返修允许读取含内嵌网格的角色源文件。整份文件最多 256 MiB，扣除行首的 `#@vmesh1` 和 `#@vpatch1` 数据记录后，脚本最多 128 MiB。完整文件参与版本核对，投影仍限制在一百万个三角形以内。

- **已有人物**：直接走 `views compare`，不用 `build`，不把老模型替换成轮廓底模。
- **只有一张正面**：透明背景或平底、正交、全身、姿态清楚。侧面厚度为估计，背面只有反向轮廓。未去背景的网页截图、有字的设定页、透视大头照、三分之四视角不能直接当正视图。先裁切、标定或提供独立前景遮罩。使用有权处理的素材。
- **三张独立 PNG**：正面、面朝画面左侧的侧面、背面。背面列默认翻转到世界 X。若朝向不同在清单对应视图写 `"flip":true`。保持同姿势，不要靠独立拉伸宽度掩盖误差。
- **一张横排三联图**：`--triptych` 按原 PNG 宽度等分为正 / 侧 / 背。非等宽用清单里相同的文件名、不同 `crop`。只有原始实测参考才直接用三联开关。补出的视图用清单标 `generated`。

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli views inspect front.png --height-mm 1680 --json
& $cli views inspect reference.png --triptych --json
& $cli views inspect front.png --side side.png --back back.png --json
& $cli views compare subject.views.json --model scene.vproject --json
```

输入为非交错 8 位 RGB/RGBA PNG，单图 ≤64 MiB、≤12 Mi 像素、最长边 ≤16384 px。清单文件 ≤256 KiB，图片路径相对清单目录，不允许绝对路径及 `..`。单图的 `--height-mm` 默认 1700；头像或局部特写改为对应可见区域的真实高度。不存在自动焦距恢复或透视校正。

## 从图到一份可重放的场景

以下每行是**独立决策**，不要整段无人值守地跑完。先用 `inspect` 看取景、来源和分件；已有对照可不出图。如需出图，一次只看一张，方向不对就停。

```powershell
$inputFile = 'subject.views.json'
$plan = & $cli views inspect $inputFile --sections --json | ConvertFrom-Json
if (-not $plan.ok) { throw $plan.error }
$h = $plan.fingerprint
& $cli views sheet $inputFile --expect $h -o build/outline.png --json
# 确认方向、身高、留白与轮廓分段。不将 outline.png 重新作为实测三联图输入。
& $cli views build $inputFile --expect $h --dry-run --json
# 确认要建立底模后：
& $cli views build $inputFile --expect $h -o build/draft.vbuilder --json
& $cli verify build/draft.vbuilder --scene --json
```

`sheet` 只生成一张 1536×512 技术图。正、侧、背各 512×512；青色是所给的观测遮罩，紫色是生成/推断视图。面板文字和 JSON 都标明来源。缺视图时从同一组轮廓截面推算，不用候选网格伪造观测。**build 从原始参考和相同标定重算截面**，不从缩小后的彩色技术图反算，避免精度损失。清单内容或任一 PNG 改变都会改变 `fingerprint`。直接输入 PNG 时保持命令参数和路径写法相同。

## 清单与局部控制

以下只是坐标示例：假定各图宽 1024，高 2048，头顶 y=144，脚底 y=1904；没有配套人物资产，不是验收记录。

```json
{
  "schema": "vbuilder.views/1",
  "height_mm": 1760, "rows": 192, "segments": 64,
  "front": {"file":"front.png", "frame":[512,144,1904]},
  "side":  {"file":"side.png", "frame":[500,144,1904]},
  "back":  {"file":"rear-draft.png", "source":"generated"},
  "parts": [
    {"name":"face", "front":[362,144,300,240], "side":[350,144,300,240], "rows":160, "segments":128, "depth_ratio":0.92},
    {"name":"body", "front":[0,384,1024,1520], "rows":192, "depth_ratio":0.62}
  ],
  "landmarks": [
    {"name":"nose_tip", "part":"face", "front":[512,302], "side":[393,302], "radius_mm":18, "fit":true},
    {"name":"eye_corner_L", "part":"face", "front":[548,273], "side":[421,272], "radius_mm":9},
    {"name":"chin", "part":"face", "front":[512,375], "side":[407,375]},
    {"name":"sternum", "part":"body", "front":[512,525], "radius_mm":40}
  ]
}
```

- `front` 必需，`side`、`back` 缺省时为 `inferred`。提供的文件默认 `observed`；外部工具生成的写 `source: generated`，可辅助形状和颜色，但不参与观测 IoU。工具不代替操作者判断素材来源。
- 坐标在**原 PNG** 内，原点左上，向右、向下为正，像素中心为 `i+0.5`。`crop=[左,上,宽,高]` 是整数矩形，右、下不含。`frame=[中轴X,顶部Y,基准面Y]` 缺省用前景包围盒，至少高 8 px。像素比例 = `height_mm / (基准面Y - 顶部Y)`；顶点 Z = `(基准面Y - y) × 比例`；前/侧分别求 X/Y，背面反向求 X。身体中心偏移或发饰不对称时手动给中轴。衣服和头发不是人脸边界；同一件的前侧背窗尽量只包含目标。
- `mask` 为 `auto|alpha|flat|white`。`auto` 发现透明度低于 128 的像素则用 alpha，否则取裁区左上角作背景，用最大 RGB 通道差抠轮廓。`white` 适合白前景黑底的遮罩。可设 `threshold` 1..255，flat 默认 24，其他 128。纯遮罩不含原始颜色；做贴图请用保留 RGB 的透明 PNG。
- `parts` 缺省整幅为 `form`，或列 1..32 个独立部件。名称 1..64 位 ASCII 字母、数字、下划线，不能以下划线开头。各部件的 `front/side/back` 是原图坐标裁区，不改变全局标定。未列出的区域不建模。头、躯干、四肢、发束可单独划窗，分配不同采样密度；窗重叠可能产生独立相交壳体。
- 全局 `rows` 8..512，默认 128；部件可覆盖为 2..512，不超过前窗像素高度。`segments` 默认 48，8..128 且为 4 的倍数；部件可单独指定 8..256 的 4 的倍数，脸部可加密而不影响身体。每行前景按连通区间处理；分叉与汇合处拆为独立闭壳，按从下到上、世界从左到右编号，如 `body_2`。分叉数量改变时检查部件名。每行最多 32 段，总计最多 128 个壳和 196608 个环顶点。
- 正背同序且相交的区间用 `back_weight` 0..1 混合边界（观测背面默认 0.5，生成背面默认 0）。背面不是额外的厚度信息。没有侧面时每段厚度为自身宽度 × `depth_ratio`（默认 0.72，0.05..4）。`center_y_mm` 平移深度中心。侧面遮挡时默认 `side_order:"shared"` 共享侧面外包络，限制细肢体厚度；多段数量相同时可显式指定 `forward` 按世界 X/Y 递增配对或 `reverse` 反向配对。否则回退共享。这不是解剖辨识。
- `landmarks` 最多 64 个同名位置的前/侧像素对。唯一 `name` 与 `front` 必需，`part` 可限制到一个已声明部件及编号子壳。缺侧面时可直接给 `y_mm`，其来源是人工假设。两者都没有则仅查询表面。默认只测，不改；`fit:true` 才将目标深度加入正面局部变形，`radius_mm` 默认为可见高度 2%。侧面纵向差单独保留，不自动扭曲身体。端盖、后侧和 X/Z 轮廓不受深度针影响。过小半径可能不覆盖顶点；增加局部 rows/segments，再量残差。**留一组未参与拟合的标点**。
- 底模是独立的 `profile_loft` 截面、三角面、端盖和 UV。逐件检查正体积、闭合、退化及 UV 数量。不是连续人体拓扑、面部表情环线、头发卡片、衣物内层或自动蒙皮。局部截面直接编辑 [语法](spec.md)，也可用 [region](region.md)。

## Agent 复查和局部调整

```powershell
$read = & $cli views compare $inputFile --expect $h --model build/draft.vbuilder --json | ConvertFrom-Json
if (-not $read.ok) { throw $read.error }
$read.projection.front
$read.landmarks
# 仅在需要视觉复核时增加 -o build/first-diff.png，别在错误方向批量拍摄。
$p = $read.landmarks | Where-Object name -eq 'nose_tip'
if ($p.hit) {
    $p.probe | ConvertTo-Json -Depth 6 | Set-Content build/selection.json
    & $cli region probe build/draft.vbuilder --recipe build/selection.json --expect-source $read.source_sha256 --json
}
```

- `views compare` 不执行截面拟合、不调整候选模型相机、不强制换模型。按场景单位投影实际三角面，整合所有公开部件。视图网格大小见 `grid_mm`，不是原图像素尺寸。只给观测视图统计交并比、缺失/多余采样像素及最差水平行位置。超出画幅时 `clipped:true` 且只报告 `in_frame_iou`。前窗分数是在窗口内测整个可见轮廓，不能判断发型内部线条、眼睛形状和身份。差异图青色为重叠、黄色缺失、红色多余，非实测面板为紫色候选。`error_regions` 只读列出额外/漏出区域的部件、组件、面号和试算选区配方，不执行整改。
- `landmarks` 通过正面射线求候选网格最前表面。先看 `hit`、`front_on_mask`、`side_on_mask`、`fit_requested`。观测侧面才有 `side_reprojection_px`，计算横向深度差与 `view_z_gap_mm` 的合成像素距离。`target_minus_surface_mm` 是目标减表面；负值表示目标更靠前。不是自动改模指令。
- `probe` 坐标是**场景单位**。明确决定改动后才在另一份配方添加 delta 等变形，带 `--expect-source`、`--expect`（部件散列）、顶点上限先试算，再写新文件并复测。视图命令的 `--expect` 则是参考指纹，`--expect-model` 是脚本 SHA256。比较失败不能用换姿态、缩放候选或把生成视图标实测来规避。
- `ok:true` 只代表计算成功，`art_approved` 恒为 false。首张实际工作图仍按[独立首帧评审](art-review.md)判断。没有参考或方向不对先停。

### 脸部放大检查

`views compare subject.views.json --model build/draft.vbuilder --focus face --json` 需要带 `front` 窗的同名部件。重新把场景网格投影到该窗口独立的 512 网格，优先看 `focus.grid_mm` 和 `focus.window_silhouette.in_frame_iou`，不放大全身缩略图，不剔除遮挡五官的其他部件。细网格不代表原图增加了信息。

要看图时只加一次 `-o build/face.png`。**替代**整张对比图，输出 512×512 单张正面深度浮雕，明暗由真实网格的深度梯度计算，不把参考照片当模型效果。粉圈为拟合控制，青圈为未参与拟合的检查点；黄为漏出，红为多出。它用来找结构问题，不是最终着色或美术通过证据。

## 可选：投影贴图到新的静态 GLB

```powershell
& $cli views texture $inputFile --model build/draft.vbuilder --expect $h --expect-model $read.source_sha256 --atlas-size 1024 --dry-run --json
# 确认有权使用输入图且覆盖范围合适后，替换 --dry-run 为 -o build/painted.glb
```

输入 1..128 个 UV 完整、坐标处于 0..1 的公开部件。每个部件独立分配方形图块，沿已有 UV 在三角面上插值，按朝向和投影深度缓冲采样可见前景。只打包新编码的图集，不嵌原文件、路径或元数据。没有可用来源的区域填中性灰，不把正脸翻到后脑。分辨率 512、1024（默认）、2048。查看 `atlas.uncovered_texels`、`generated_texels`、`overlap_samples`、`observed_fraction`；比例按图集覆盖的表面纹素，不是三维面积或相似度。遮挡测试使用 512 网格和有限容差，细发、缝隙与 UV 重叠需人工修补。

输出是共享嵌入 PNG 基色纹理、Y-up、米制的**静态草稿 GLB**，不是去光照后的 PBR 材质、绑定或动画交付。普通 `eval` 不偷偷投影，静态导出也不会把投影回写到脚本。通过带有 `artReview` 的项目正式输出仍遵守已有评审。现有 `delivery audit` 针对带蒙皮角色，不适用于静态草稿。

## 参考资产、切分、标注与验收扩展

完整的 `views` 参考工具链见 [view-tools.md](view-tools.md)：`panels/mask` 非破坏性分图与遮罩；`split` 可编辑分图顺序/翻转/裁区与标定线（地面线/中轴）并带撤销和校验；`register/planes` 管理正/侧/背/局部/附加参考面（来源、用途、权利说明、版本、可靠度、尺度锁定、透明度、方向/翻转），以成对标点估计相似变换并报告 fit/holdout/guess 数量、偏差、覆盖率、透视/偏航/错位/姿势诊断，或以消失线最小二乘估计相机焦距与残差并拒绝不兼容透视；`candidates` 保存原图、相机约束、生成参数、派生关系与推断区域遮罩，无生成能力时退回轮廓草案，replace/reject 决定带指纹过期保护；`fuse` 用真实视图与生成/推断视图分别统计约束区域，支持带尺度/方向/无效像素校验的深度与法线输入及冲突退回轮廓；`annotate` 提供头身/骨性支点/局部结构模板、批量显隐、左右交换、撤销和 JSON 往返；`parts` 提供可调语义部件模板库；`guard` 与首帧评审在缺目标、方向错误或决定过期时默认只给差异和建议，不自动出图、改模或烘焙；`accept` 分别验证留出视图、深度、连通性与关节弯曲，能检出正面 IoU 很高但深度错误的结果。肢体/裙摆多段重叠时 `identity_candidates` 返回多候选与歧义标记，不擅自判定身份。

## 协议与验证

`vbuilder.views-report/1` 使用 `ok`，失败时非零退出并带 `code,error`。常见处理：`E_REFERENCE` 检查文件、PNG、字段和标定；`E_FIT` 检查部件与标点；`E_CONFLICT` 重新读取指纹；`E_EXISTS` 另选输出名；`E_MESH` 查看截面半径和层间距；`E_ATLAS` 检查 UV 和可见性。所有输出只指定一个新路径。建议在各自工作目录发布，不让两个进程同时写一个路径。

`wang test tests/views.test.wang --native` 只用合成色块和带缺口的几何标定件，覆盖单图、横排三联、分离输入、背面朝向、局部针、留出点、变形复测、裁切和 GLB 内嵌图集。不是角色美术验收。

## GitHub 参考，仅作工程建议

- [SiTH](https://github.com/SiTH-Diffusion/SiTH) 把人体拟合、推测背面、重建网格分开。这里借鉴**来源分离**，没有引入扩散模型或 SMPL-X。
- [Wonder3D](https://github.com/xxlong0/Wonder3D) 联合生成多视角法线和颜色，再做重建。可借鉴跨视图一致性检查；当前接口接收 PNG，不声称已经实现神经法线融合。
- [PSHuman](https://github.com/pengHTYX/PSHuman) 的跨尺度多视图思路启发脸部和身体分别安排采样密度。[Deep3DFaceRecon](https://github.com/sicxu/Deep3DFaceRecon_pytorch) 展示了人脸标点及重投影核查。这里使用显式像素对，不自动识别五官。

这些链接不是运行时依赖、许可授予或模型整改清单。

## 可选：手工多视图投影修复（views repair）

`views repair` 把手动投影修复模块 [TextureRepair](texture-repair.md) 接入 CLI：读取一份 JSON 修复请求，按显式视图/面/矩形来源规则把视图颜色投影到已有 UV 图集，执行锁定保护、接缝平滑和未覆盖填充，并可原子写出新的修复图集 PNG。

```powershell
& $cli views repair request.json --json
& $cli views repair request.json -o build/repaired.png --json
```

- 语法：`views repair FILE.json [--json]`；可选 `-o NEW.png`。`FILE.json` 必须是 `.json`；`--json` 只控制输出紧凑 JSON，与其它 views 子命令一致。输出必须是 `.png` 且不能已存在（`E_EXISTS`），成功后通过原子新建写入，不覆盖旧文件；未给 `-o` 时不写任何文件。
- 请求 JSON 上限 1 MiB，未知字段、缺失字段、错误类型、越界值或非法路径都会被拒绝（`E_INPUT`）；请求内所有文件路径相对该 JSON 所在目录，必须是相对路径且不含 `..` 或盘符。
- 示例请求：

```json
{
  "schema": "vbuilder.views-repair/1",
  "size": 256,
  "atlas": "atlas.png",
  "covered": "covered.png",
  "locked": {"mask": "locked.png", "rects": [[16, 16, 32, 32]]},
  "model": "scene.vbuilder",
  "part": "body",
  "views": [
    {"name": "front", "kind": "front", "file": "front.png", "center": [0.5, 0.5, 0.0], "scale": 128.0},
    {"name": "side", "kind": "side", "file": "side.png", "center": [0.5, 0.5, 0.0], "scale": 128.0},
    {"name": "top", "kind": "extra", "file": "top.png", "center": [0.5, 0.5, 0.5], "right": [1, 0, 0], "up": [0, 1, 0], "scale": 128.0}
  ],
  "default_source": "front",
  "rules": [
    {"kind": "faces", "faces": [0, 2], "source": "side"},
    {"kind": "rect", "rect": [0, 0, 128, 256], "source": "top"}
  ],
  "fallback": [24, 24, 24, 255],
  "options": {"seam": true, "fill_radius": 1, "use_fallback": true, "alpha_cutoff": 128}
}
```

字段定义（`schema` 必须为 `vbuilder.views-repair/1`）：

| 字段 | 说明 |
|---|---|
| `size` | 必需，图集边长整数 8–2048；图集与遮罩 PNG 必须正好 `size × size`。 |
| `atlas` | 必需，输入图集 PNG 相对路径（8 位非交错 RGB/RGBA，经 `DeliveryFrames` 解码，单文件 ≤64 MiB）。 |
| `covered` | 可选，覆盖遮罩 PNG 相对路径；遮罩有效像素为 `alpha ≥ 128` 且 `max(R,G,B) ≥ 128`。缺省时按图集 `alpha ≥ options.alpha_cutoff` 推导覆盖（不透明图集默认全覆盖）。 |
| `locked` | 可选对象，只允许 `mask`（锁定遮罩 PNG 相对路径，判定规则同覆盖遮罩）与 `rects`（`[x,y,w,h]` 整数像素矩形数组，半开区间且必须完全落在图集内）。矩形与遮罩取并集；锁定像素在任何阶段都不会被改写。 |
| `model` / `part` | `model` 为相对 `.vbuilder`/`.vb` 脚本路径，按严格模式求值；场景必须含公开命名部件，多部件时必须用 `part` 选名，单部件可省略。`part` 不能脱离 `model` 使用。 |
| `mesh` | 与 `model` 互斥的内联网格：`{"name":"可选","vertices":[[x,y,z],...],"triangles":[[a,b,c],...],"uv":[[u,v],...]}`。顶点/三角形各 1–100000 个，三角索引从 0 起且在顶点范围内，`uv` 按三角形顺序每面 3 个角点（共 `3 × 三角形数` 个）。`model` 与 `mesh` 必须且只能提供一个。 |
| `views` | 必需，1–64 个视图对象：`name`、`kind`（`front`/`side`/`back`/`extra`）、`file`（相对 PNG 路径）、`center`（`[x,y,z]`）、`scale`（正数）。`front/side/back` 名称必须等于类别且固定使用默认正交轴，不接受 `right`/`up`；`extra` 必须额外提供非零且正交的 `right`/`up` 向量。 |
| `default_source` | 可选，默认来源视图名；空字符串或省略表示未命中规则的面不投影。 |
| `rules` | 可选数组。`{"kind":"faces","faces":[面号...],"source":"视图名"}` 按面号覆盖来源（面号对应网格三角面，越界在修复阶段以 `E_REPAIR` 拒绝）；`{"kind":"rect","rect":[x,y,w,h],"source":"视图名"}` 按图集像素矩形覆盖来源。优先级为像素矩形 > 按面规则 > 默认来源，后加入同类别规则覆盖先加入者。 |
| `fallback` | 可选，`[r,g,b,a]` 整数 0–255；提供时默认启用兜底填色（除非 `options.use_fallback` 显式为 `false`）。 |
| `options` | 可选对象，只允许 `seam`（布尔，默认 `true`）、`fill_radius`（整数 0–`size`，默认 1）、`use_fallback`（布尔，默认在提供 `fallback` 时为 `true`，否则 `false`；启用但未提供 `fallback` 会被拒绝）、`alpha_cutoff`（整数 1–255，默认 128）。 |

- 投影、接缝修补、邻域膨胀、兜底和锁定语义与 [TextureRepair 文档](texture-repair.md) 完全一致；CLI 不引入额外图像重采样、sRGB 转换或自动法线选面。
- 成功报告 `schema: "vbuilder.views-report/1"`、`operation: "repair"`、`ok: true`、`code: ""`、`errors: []`、`fingerprint`（请求 JSON 的 SHA-256 文本摘要）。`counts` 或顶层包含 `islands`、`boundary_texels`、`locked_texels`、`covered_before`、`covered_after`、`repaired`、`projected`、`projected_changed`、`projected_filled`、`projection_misses`、`seam_repaired`、`filled`、`fill_neighbor`、`fill_fallback`、`skipped_locked` 及分项、`uncovered_remaining`、`overlap_samples` 等计数；`sha256` 是修复后 PNG 字节的摘要。写出文件时报告含 `output` 字段。
- 失败报告 `ok: false`，含 `code`、`error` 与单元素 `errors` 数组，`counts` 为空对象、`sha256` 为空字符串，入口以非零状态退出。错误码：`E_USAGE`（参数/选项/扩展名）、`E_EXISTS`（输出已存在）、`E_INPUT`（请求 JSON/schema/字段校验）、`E_REFERENCE`（缺失或无效的 PNG/模型文件）、`E_SCRIPT`（模型脚本求值失败）、`E_REPAIR`（网格 UV/面号/预算等修复拒绝）、`E_WRITE`（输出发布失败）。
- 定向验证：`wang test tests/views_repair_cli.test.wang --native`，使用 `build/test-out` 下的合成 8×8 PNG/JSON，不依赖外部资产。
