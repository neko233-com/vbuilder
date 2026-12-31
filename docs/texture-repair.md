# 手工多视图投影修复（H08）

[TextureRepair.wang](../src/TextureRepair.wang) 是一个独立的纯 Wang 数据/API 模块，用于对已有 UV 图集做手工多视图投影修复。它只操作内存中的 RGBA8 像素、覆盖遮罩和锁定遮罩，返回修复后的像素、覆盖遮罩、PNG 字节与确定性 JSON 报告，不写文件、不修改网格或工程。

- **当前范围**：模块 API（[单元测试](../tests/texture_repair.test.wang)）以及 CLI 入口 `views repair FILE.json [--json] [-o NEW.png]`（[views 文档](views.md)、[CLI 测试](../tests/views_repair_cli.test.wang)）。JSON 请求由 `ViewsCli` 解析并调用本模块，本模块自身仍只处理内存数据。尚未接入 `agent texture`、MCP、GUI 或工程文件格式。
- **已验证**：`tests/texture_repair.test.wang` 与 `tests/views_repair_cli.test.wang` 在原生 AOT 下通过；`wang check` 对模块、`ViewsCli` 与测试均输出 `ownership: ok (single-owner model)`。未运行完整仓库回归、CLI 矩阵或 GUI 验证。

## 数据约定

与 [TextureTools](texture-tools.md)、[ViewAtlas](../src/ViewAtlas.wang) 和 [DeliveryFrames](../src/DeliveryFrames.wang) 保持一致：

- 图集为正方形 `size × size`、行主序 RGBA8，`pixels` 长度 `size*size*4`，左上角为原点；像素中心为 `(x+0.5, y+0.5)`，UV 在 `[0,1]` 内按 `u = x/size, v = y/size` 映射；`size` 限制为 8–2048。
- `covered` 与 `locked` 各为 `size*size` 字节，非零视为真（`set_image` 会归一化为 0/1）。
- 视图是正交投影 RGBA8 图像，单边 1–4096 且不超过 4 MiPixels；采样像素中心同样为整数 + 0.5，`alpha < alpha_cutoff` 或落出图像范围记为采样失败（默认 `alpha_cutoff = 128`，可设为 1–255）。
- 三角形光栅化按 UV 三角形质心覆盖图集 Texel，重叠处先出现的面获胜并计入 `overlap_samples`（与 TextureTools 一致）；单次修复包围框采样预算 6400 万，超出报错。
- PNG 输出直接调用 `png.encode_rgba8`，`sha256` 复用 DeliveryFrames 的 `signature`。

## 视图与手工来源选择

提供四个工厂：`front_view`、`side_view`、`back_view`、`extra_view`，以及把“来源名/类别”与像素组合的 `View`。

| 类别 | 名称要求 | 投影基向量 right / up |
|---|---|---|
| `front` | 必须命名为 `front` | `(1,0,0)` / `(0,0,1)`，与 ViewAtlas 的正面（世界 X 横向、Z 纵向）一致 |
| `side` | 必须命名为 `side` | `(0,1,0)` / `(0,0,1)`，与 ViewAtlas 的侧面一致 |
| `back` | 必须命名为 `back` | `(-1,0,0)` / `(0,0,1)`，与 ViewSource 背面水平翻转一致 |
| `extra` | 任意唯一名称（如 `extra`、`extra:left`） | 调用方显式给出的正交 right / up |

采样公式（正交、无透视）：

```
fx = width/2  + dot(world - center, right) * scale
fy = height/2 - dot(world - center, up)    * scale
ix = floor(fx), iy = floor(fy)
```

`right` / `up` 在 `add_view` 时自动归一化并拒绝平行或零向量。投影不使用面法线自动选视图，不做深度、遮挡、透视或可见性判断；手工指定即视为作者决定。模块也不区分 observed/generated 证据权重；这一点比 ViewSource/ViewAtlas 的视图清单更简单，调用方需自行保证来源合理性。

来源选择优先级（确定性）：

1. **像素矩形规则** `assign_rect(x,y,w,h,source)`：`[x,y,w,h]` 是图集左上角原点的像素矩形，必须完全落在图集内；只影响该矩形内已有面归属的 Texel。同类规则后加入者覆盖先加入者，且矩形规则整体优先于按面规则（与调用顺序无关）。
2. **按面规则** `assign_face(face, source)` 或 `assign_faces(faces, source)`：面号按 0 起；可先登记，`repair` 时再对照网格校验越界。同类后加入者覆盖先加入者。
3. **默认来源** `set_default(source)`：`source` 为空表示未选中的面不投影、保留原有像素。
4. 面没有任何规则且无默认来源时，该面所有权下的 Texel 不做投影，保持原样。

投影只写“某面拥有且被规则选中”的 Texel：采样成功且未锁定则写入视图 RGBA 并把该 Texel 置为覆盖；采样失败保留原像素/原覆盖状态，不擦除已有内容，只增加 `projection_misses`。若 Texel 被锁定，只有在其覆盖状态或像素确实会改变时才计入 `skipped_locked_projection`。原有覆盖像素可被未锁定投影覆盖，这是手工覆盖行为的本意。

## 锁定遮罩

可通过 `set_image(pixels, covered, locked)` 一次提供遮罩，或用 `set_locked(mask)` 替换、`lock_mask(mask)` 按位或追加、`lock_rect(x,y,w,h)` 追加矩形。锁定语义统一为：

- 锁定的已覆盖 Texel：投影、边界修补都不会改写；任何阶段若确实会改变其像素则计入 `skipped_locked` 对应分项。
- 锁定的未覆盖 Texel：邻域填充和兜底填色都不会覆盖它，修复后仍为未覆盖（`covered=0`，原有像素字节不变）。
- 每个阶段的跳过计数按“该阶段中被跳过的锁定 Texel 个数”去重，而不是按操作次数；例如邻域填充多轮或后续兜底都指向同一锁定 Texel 时，`skipped_locked_fill` 只加一次。若计算结果本来就和当前像素相同，不算跳过。

## UV 岛与接缝边界修补

UV 岛判定沿用 [UvTools/UvAnalysis](uv-tools.md) 的规则：仅当一条几何边恰有两个相邻面，且两面在该边两端的角点 UV 完全相等（浮点 `==`）时连通；否则视为不同岛或边界。岛按面序从 0 编号。

边界 Texel 定义：已覆盖、且属于某个面；它的上下左右四个邻接位置中只要有越出图集、未覆盖、无面归属或属于不同岛，即为岛边界 Texel。斜对角不参与边界判定。

接缝修补（`set_options(..., seam=true, ...)`，默认开启）只作用于**已覆盖的岛边界 Texel**，一次同步遍历（所有目标先收集再统一写回）：

1. 优先取同一岛内“非边界”的已覆盖 8 邻域像素，按通道分别求算术平均并四舍五入；
2. 如果该 Texel 周围没有同岛非边界邻居（例如很窄的岛），退而取同一岛内全部已覆盖 8 邻域像素的平均；
3. 没有同岛邻居则跳过；目标与当前像素完全相同也跳过；命中锁定则计入 `skipped_locked_seam` 并保持原字节。

模块故意如实说明：这只是边界一圈的确定性平滑/内缩修补，用于减轻投影在岛边的毛刺，**不是**跨 UV 接缝配对求解，也不是图像修补（inpainting）。它不会把不同岛上几何重合的接缝边对齐颜色，也不负责向岛外扩张（岛外留白由下面的未覆盖填充处理）；它可能抹平有意画在岛边 1 像素宽的高频细节。修补后覆盖数和面归属不变。

## 未覆盖填充

填充阶段只写“当前未覆盖且未锁定”的 Texel，绝不修改已覆盖 Texel；因此不会碰坏锁定或已有内容。

1. **邻域填充**：若 `fill_radius > 0`，最多进行 `fill_radius` 轮同步 8 邻域膨胀。每轮对每个未覆盖 Texel，取上一轮状态中已覆盖的 8 邻域像素按通道平均并四舍五入；没有已覆盖邻居则本轮不动；有结果则本轮结束后统一写入并置为覆盖。若某轮没有任何目标则提前停止。半径受 `size` 限制。
2. **兜底颜色**：若 `use_fallback=true`，在邻域填充后把所有仍未覆盖且未锁定的 Texel 写为 `set_fallback(r,g,b,a)` 指定的 RGBA（调用 `set_fallback` 会同时把 `use_fallback` 置为 true，随后可用 `set_options` 显式关闭）。`set_options(seam, fill_radius, use_fallback)` 在未设置兜底色却启用兜底时报错。

默认选项：`seam=true`、`fill_radius=1`、`use_fallback=false`、`alpha_cutoff=128`。若关闭接缝、令 `fill_radius=0` 且不启用兜底，未覆盖 Texel 保持未覆盖。

## 调用示例

```wang
import "Core.wang" as C;
import "TextureRepair.wang" as Tr;

const job = Tr.job(256);
job.add_view(Tr.front_view(128, 128, front_rgba, C.v3(0.5, 0.5, 0.0), 128.0));
job.add_view(Tr.side_view(128, 128, side_rgba, C.v3(0.5, 0.5, 0.0), 128.0));
job.add_view(Tr.back_view(128, 128, back_rgba, C.v3(0.5, 0.5, 0.0), 128.0));
job.add_view(Tr.extra_view("extra:left", 128, 128, left_rgba,
    C.v3(0.5, 0.5, 0.5), C.v3(0.0, 1.0, 0.0), C.v3(0.0, 0.0, 1.0), 128.0));
job.set_default("front");
job.assign_face(3, "side");                 // 单面覆盖
job.assign_rect(0, 0, 64, 64, "extra:left"); // 像素矩形区域覆盖（优先级更高）
job.lock_rect(16, 16, 32, 32);               // 手绘区域禁止改动
job.set_image(atlas_rgba, covered_mask, locked_mask);
job.set_fallback(24, 24, 24, 255);
job.set_options(true, 1, true);
const out = job.repair(mesh);                  // mesh: C.Mesh，含 UV 角点
if (!out.ok()) { /* out.error 是拒绝原因 */ }
const pixels = out.pixels;                     // 修复后 RGBA8
const mask = out.covered;                      // 修复后覆盖遮罩
const pngBytes = out.png_data();               // RGBA8 PNG
const report = out.data;                       // 确定性 JSON
```

`job.repair(mesh)` 不修改 `job` 内部输入缓冲，可对同一 `job`/网格重复调用并得到相同像素、报告与 PNG 字节。

## 确定性报告字段

`out.data`（`schema: "vbuilder.texture-repair/1"`）字段定义如下：

| 字段 | 含义 |
|---|---|
| `size`, `part`, `views`, `islands`, `overlap_samples` | 图集边长、网格名、按注册顺序的视图名数组、UV 岛数、光栅化重叠采样数 |
| `locked_texels`, `boundary_texels` | 锁定位总数；投影后按当前覆盖计算的岛边界 Texel 数 |
| `covered_before`, `covered_after` | 修复前/后的已覆盖 Texel 数 |
| `filled` | 未覆盖填充阶段写入的 Texel 数，等于 `fill_neighbor + fill_fallback` |
| `fill_neighbor`, `fill_fallback` | 其中由邻域膨胀与兜底颜色分别写入的数量 |
| `projected` | 投影阶段成功写入的未锁定 Texel 数（包括颜色与原来相同的写入） |
| `projected_changed` | 投影写入的“原本已覆盖且像素发生变化”的 Texel 数 |
| `projected_filled` | 投影使“原本未覆盖”的 Texel 变为覆盖的数量 |
| `projection_misses` | 被规则选中但视图越界或 alpha 低于阈值的采样数 |
| `repaired` | 修复前已覆盖、修复后 RGBA 与原像素不同的唯一 Texel 数（投影与接缝修补的最终净变化，不是操作次数） |
| `seam_repaired` | 接缝阶段实际改写的边界 Texel 数（单次同步遍历；锁定、无邻居或结果相同的跳过） |
| `skipped_locked` | 三个阶段跳过总数，等于 `skipped_locked_projection + skipped_locked_seam + skipped_locked_fill` |
| `skipped_locked_projection`, `skipped_locked_seam`, `skipped_locked_fill` | 各阶段因锁定而未执行的“本来会改变像素/覆盖”的去重 Texel 数 |
| `uncovered_remaining` | 修复后仍未覆盖的 Texel 数，等于 `size*size - covered_after` |
| `sha256` | `out.png_data()` 的 SHA-256 十六进制摘要 |

恒等关系：`covered_after = covered_before + projected_filled + filled`，`uncovered_remaining = size*size - covered_after`。注意 `repaired` 按最终状态计数：若投影先改写了某个已覆盖 Texel、接缝修补又把它改回原值，则 `projected_changed` 与 `seam_repaired` 可能大于 `repaired`。

## 输入拒绝

以下情况 `repair` 返回 `error != ""` 且 `ok() == false`、`pixels` 为空、`data` 为空对象；各配置方法也返回非空错误字符串：

- 图集边长不在 8–2048；`pixels` / `covered` / `locked` 长度不匹配。
- 视图类别不是 `front|side|back|extra`；`front/side/back` 名称与类别不一致；空名、非法控制字符、重名；尺寸越界、超过 4 MiPixels、像素长度不符；`scale <= 0`；center 越界；right/up 为零或非正交。
- 未知来源名（默认、按面、矩形均检查）；空面列表、负面号；`repair` 时面号超过网格面数；矩形越出图集或宽高非正。
- 未设置兜底色却启用兜底；`fill_radius` 不在 `0..size`；`alpha_cutoff` 不在 1–255；兜底通道不在 0–255；锁定遮罩长度不符或锁定矩形越界。
- 网格无 UV、无三角形、UV 角点数不等于 3×面数、顶点索引越界、UV 越出 `[0,1]`、UV 三角形退化（行列式绝对值小于 1e-12）。
- 光栅化包围框预算超过 6400 万采样。

## 限制与未覆盖内容（如实说明）

- **产品入口有限**：只有 `views repair FILE.json [-o NEW.png]` 这一 CLI 入口；没有 MCP 工具、Agent 操作、工程存储或图形界面。CLI 仅在显式给出 `-o` 时原子发布新 PNG，模块 API 调用方仍需自行处理 `out.png_data()`。
- **仅正交投影、无遮挡求解**：不读取深度、法线、相机内外参或透视矩阵；不做自动法线选面；不处理背面剔除、透明边缘羽化或抗锯齿；复制视图 RGBA 原值，不做 sRGB/线性转换。
- **单网格、单 RGBA 通道组**：只处理一个 `C.Mesh` 的当前 UV 层和一组 RGBA 像素，不处理多部件图集、多 UV 层、法线/粗糙度等分通道，也不生成或修改 GLB 材质。
- **接缝修补能力有限**：只做已覆盖岛边界 Texel 的一圈确定性平均，不保证跨岛几何接缝颜色连续，不推断被遮挡区域，不是内容感知填充；会平滑边界的 1 像素细节（包括有意绘制的高频纹理）。
- **填充能力有限**：邻域填充是同步 8 邻域均值膨胀，非最近邻/距离场/图像修补；兜底颜色会覆盖所有剩余未锁定空白，包括岛外背景与岛内孔洞；不会跨锁定区域传播。
- **重叠处理简单**：UV 重叠时只有先光栅化到的面拥有 Texel，其它面的投影不会混合或融合，仅统计 `overlap_samples`。
- **测试覆盖边界**：单元测试全部为小型合成图集与内存 PNG，不验证真实美术资产的观感、内存上限或大型网格性能；未执行完整仓库回归与跨平台实机验证。

## CLI 用法：`views repair`

```powershell
& $cli views repair request.json --json
& $cli views repair request.json -o build/repaired.png --json
```

- 输入 JSON 的 `schema` 为 `vbuilder.views-repair/1`，声明 `size`、`atlas`（输入图集 PNG）、`views`（视图 PNG 与正交标定）、`default_source` / `rules`（按面或像素矩形选择来源）、`locked`（遮罩 PNG 与/或矩形）、`fallback` 和 `options`。网格来源为 `model`（`FILE.vbuilder` 脚本，可用 `part` 选部件）或内联 `mesh`（`vertices` / `triangles` / `uv`）二选一。
- 所有文件路径相对请求 JSON 所在目录，必须是相对路径且不含 `..`；请求文件上限 1 MiB，PNG 上限 64 MiB，图集尺寸 8–2048。可选 `covered` 遮罩 PNG 缺省时按图集 alpha ≥ `options.alpha_cutoff` 推导；遮罩 PNG 以 `alpha ≥ 128` 且 `max(R,G,B) ≥ 128` 为有效像素。
- 成功报告 `schema` 为 `vbuilder.views-report/1`、`operation: "repair"`、`ok: true`、`code: ""`、`errors: []`，保留本模块报告的所有计数字段并在 `counts` 中集中列出，`sha256` 为修复后 PNG 的摘要；给出 `-o NEW.png` 时写入新文件并在 `output` 返回路径（目标已存在返回 `E_EXISTS`，不覆盖）。未给 `-o` 时只计算并返回报告，不写文件。
- 失败时返回 `ok: false`、`code`（`E_USAGE` / `E_EXISTS` / `E_INPUT` / `E_REFERENCE` / `E_SCRIPT` / `E_REPAIR` / `E_WRITE`）、`error`、`errors`（单元素数组）、空 `counts` 与空 `sha256`，由 `views` 入口以非零状态退出。完整字段与示例见 [views 文档](views.md#可选手工多视图投影修复views-repair)。
