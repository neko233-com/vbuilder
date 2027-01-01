# 游戏交付检查 / Delivery

先审计**实际烘焙产物**，再把参考帧与引擎独立输出的同一帧比较。命令不依赖 GUI、Blender 或外部图像工具。两项检查分别回答“文件是否符合选定的角色交付约束”和“传入的两张图差多少”，不替代目标平台运行、着色器验收或游戏性能测试。

## 0. 先区分美术验收与引擎验收

首张工作图与独立目标的差异用 [review](art-review.md) 判断。下面的检查**不能**判定造型方向。未通过首图时不执行多帧任务。

固定检查机位：`timeline render --view blackengine` 使用作者侧绑定和姿势，`anim preview --view blackengine` 独立读回 GLB；仅适用于带法线、米制、朝前且位于视锥内的角色。glTF Y-up 相机 (0,0.9,3) 看向 (0,0.9,0)，正交高度 2.05 m；背景 RGB(39,44,56)，环境 0.62，方向光 0.38，光线方向 (0.4,-0.55,-0.8)。线性基色先转显示色，使用蒙皮后余因子法线、单面光栅化，不开阴影、描边、PBR 贴图或后处理。

纯工具回归 `pwsh -File scripts/test-editor-core.ps1` 不构建模型、不出图。已通过美术评审的回归资产才可显式执行 `scripts/test-character-workflow.ps1 -ReviewedFixture`，或使用本地相邻引擎仓库执行 `scripts/test-engine-handoff.ps1 -ReviewedFixture`。后者只把未修改的 BlackEngine 模块暂存到 build/，用其 SkinnedMeshDeform 和 Pipeline.RenderOrtho 光栅化，然后比较作者侧、GLB 回读和引擎三方。脚本开关是操作员确认而非自动审批。受控 CPU 机位的差值不代表最终运行时主机、GPU 材质或游戏镜头一致。

真实导入与独立首帧使用 [引擎夹具报告](platforms.md#引擎导入和首帧)：确认评审后执行 `pwsh -NoProfile -File scripts/engine-fixture-report.ps1 -ReviewedFixture`，可附加 `-UnityPipeline` 启动独立 Unity 测试工程的 Play Mode 路径。逐引擎区分已导入、已取得 GPU 帧及完成对照，`-RequireComplete` 会拒绝缺项。轮廓通过与材质色差分开记录。

## BlackEngine 材质交接

```powershell
$cli = './build/bin/vbuilder-cli'
$cfg = & $cli delivery surfaces demo/models/noon.glb --json
if ($LASTEXITCODE) { throw 'Surface extraction failed' }
$cfg | Set-Content -Encoding utf8 build/noon.materials.json
```

把整个 JSON 字符串交给 BlackEngine-PBR 的 `LoadConfig`。每个文件使用独立的材质库。按 `bindings` 中的网格和图元序号定位 `mat_0` 等 ID，重名不会合并。未指定材质的图元沿用引擎默认值。重新导出后批次可能变化，需要重新提取。

`materials` 里的底色和自发光从线性 RGB 转成 sRGB 8 位。粗糙度最低为 0.04，法线强度范围为 0 到 2，自发光强度范围为 0 到 16。引擎字段以千分数表示，发生限幅时 `clamped_from` 保留对应的原始浮点数。原 GLB 不变。

`textures` 指回 GLB 纹理索引，`extensions` 与 `vbuilder_pbr` 保留扩展和 NPR 控制项。默认加载器只读取支持的因子，贴图采样、透明度模式和风格化着色由目标渲染器处理。该命令只提取材质，几何、蒙皮和动作检查仍用 `delivery audit`。文件上限 512 MiB，JSON 块上限 128 MiB，材质数限 1 到 4096。

## 1. 审计角色 GLB

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli delivery audit demo/models/noon.glb --max-triangles 60000 --max-vertices 55000 --max-primitives 118 --max-materials 118 --max-joints 32 --max-influences 4 --max-degenerate-uv 0 --min-clips 1 --max-bytes 5242880 --json
if ($LASTEXITCODE) { throw 'Character delivery gate failed' }
```

以上仅是报时员这个演示资产的回归预算，不是通用的商业游戏配额。单动作或合成时间轴导出用默认 `--min-clips 1`；只交绑定姿态时显式指定 `--min-clips 0`。其他预算默认关闭，均为非负整数，等于边界通过。

| 选项 | JSON 字段 | 口径 |
| --- | --- | --- |
| `--max-triangles` | `triangles` | 默认场景内实际提交的三角总数 |
| `--max-vertices` | `vertices` | 各 primitive 的 POSITION 行数之和，不按空间坐标焊接 |
| `--max-primitives` | `primitives` | 逐实例、逐 primitive 计数；不是 GPU 实测 draw calls |
| `--max-materials` / `--max-textures` | `materials` / `textures` | 文件声明的材质和纹理槽数量，非显存大小 |
| `--max-joints` | `joints` | 每套使用中的蒙皮按关节表长度累计，不按实例重复计算 |
| `--max-influences` | `max_influences` | 每点非零权重数的最大值 |
| `--max-degenerate-uv` | `degenerate_uv` | UV0 投影面积为零的三角数；不限制时仍报告 |
| `--min-clips` | `clips` | 具名动作段数；另报 `channels` 总通道数 |
| `--max-bytes` | `bytes` | 整个 GLB 的精确字节数 |

`vbuilder.delivery.audit/1` 还返回 `meshes`、`skins`、`path`、`limits`、`ok`、`errors`。结构错误在第一个坏位置即停，不把部分统计当成有效总量；结构正确后**列出全部超预算项**。

**角色配置约束**：这是一个窄于通用 glTF 的交付门，不是任意 glTF 验证器。适用单个内嵌 BIN 的 GLB 2.0、默认场景可达的全部网格和蒙皮、TRS 节点、逐 primitive 的 TRIANGLES、PBR 材质、密集 accessor。接受带偏移的交错顶点流和索引/非索引三角形。检查包括：

- 验证 GLB 头、JSON/BIN 长度、UTF-8、JSON、bufferView、accessor 的类型、行数、步长和范围，拒绝越界、截断、循环节点、孤立网格或未绑定网格。
- 要求浮点 POSITION、单位 NORMAL、有限 TEXCOORD_0、JOINTS_0、WEIGHTS_0。索引可为无符号 8/16/32 位，关节为无符号 8/16 位。UV 和权重支持浮点或归一化无符号 8/16 位。拒绝越界索引、保留重启索引、零面积几何、越界关节、重复非零影响、非有限或越界权重、权重和偏离 1 超过 0.001。UV 面积为零可单独设置预算，允许按项目区分纯色和贴图材质。
- 验证 PBR 颜色和金属/粗糙度因子、纹理/采样器引用和内嵌图片范围。检查蒙皮关节表、逆绑定矩阵、动作名唯一性、通道目标、LINEAR TRS 与权重采样器、非负严格递增时间、有限关键帧和单位四元数。
- [形态键](morph.md)检查稠密 POSITION 和可选 NORMAL 增量、各图元目标数与权重通道宽度。`--max-morph-targets` 限单图元目标数，`--max-morph-bytes` 限所有实例解码后的增量字节总数，不含权重关键帧。
- 当前不接收外置 glTF、稀疏流、矩阵节点、额外影响组、非 LINEAR 插值。不验证贴图内容、UV 重叠、穿模、运动语义或目标引擎对所有扩展的支持。入口保护上限：文件 512 MiB、JSON 128 MiB、累计扫描 128 Mi 个分量。通过审计不代表其他导入器必然支持相同的编码组合。

## 2. 用真实画面对照

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli anim preview demo/models/noon.glb --anim noon_chime --time 0.12 --view front --size 768x1536 --render build/game/reference.png --json
# 在目标引擎加载同一 GLB，独立捕获同一帧到 build/game/engine.png 后再执行：
& $cli delivery compare build/game/reference.png build/game/engine.png --max-mae 2 --max-delta 48 --tolerance 8 --max-fraction 0.01 --heatmap build/game/diff.png --json
if ($LASTEXITCODE) { throw 'Inspect the frame diff and its bounds' }
```

开始前对齐资产版本、动作/时间、机位、正交尺度或焦距、裁剪、分辨率、灯光、曝光、色调映射、抗锯齿、背景、Alpha 和色彩空间。关闭 UI、动态分辨率和随机抖动；先比姿态轮廓，再用约定的最终着色器比色。若只有同源软件渲染图，只能说明该路径上是否回归，不可据此宣称实机一致。

支持非交错 8 位 RGB/RGBA PNG（RGB 补不透明 Alpha）、zlib 压缩、标准滤波和常用附加元数据。校验 CRC；拒绝损坏文件、尺寸不等、调色板、tRNS、APNG。每图最多 64 MiB、12,582,912 像素。不做配准、重采样、预乘转换、色彩管理或忽略透明像素的 RGB；比较的是解码后的 RGBA 字节。

- `--max-mae F`：每像素四通道绝对误差的总平均上限，0..255。另报均方根 `rmse`。
- `--max-delta N`：任何像素任意通道的最大绝对误差上限，整数 0..255。
- `--tolerance N`：单像素最大通道差**大于** N 才计入 `changed`，默认 0。只影响超差像素计数、比例和范围，不改变 MAE、最大误差、RMSE 或热图。
- `--max-fraction F`：超差像素占整帧的比例上限，0..1；0.01 即 1%。未传任何 `--max-*` 时默认比例上限为 0，即默认逐字节相等；传入任意上限后只检查显式上限，多个条件必须同时成立。
- `--heatmap PATH.png`：写出同尺寸差异图，即使超过阈值仍生成。黑色相同，红、橙到白表示最大通道差由小到大；禁止直接把输入路径作为输出。

`vbuilder.delivery.compare/1` 返回 `reference`、`actual`、`width`、`height`、`mae`、`rmse`、`max_delta`、`changed`、`fraction`、`bounds`、`limits`、`ok`、`errors` 及可选 `heatmap`。局部回归检查可用 `bounds` 定位误差外接矩形：左上角 (0,0)，`[左,上,右,下]`，均含端点，无超差像素时为空数组。

## Agent 返回约定

两条命令均支持 `--json` 单行输出。退出码 0 通过；1 输入无效、超预算、帧差异或写出失败；2 用法错误（`vbuilder.delivery.usage/1`）。失败时读 `code` 和 `errors`，不要只看产物是否存在。纯 Wang 测试入口：`wang test tests/delivery.test.wang --native`。

## Static asset budgets

`vbuilder-cli delivery budget MODEL --proxy capsule --max-draw-batches 8 --max-vertex-bytes 3000000 --json` accepts a script, active project or readable static mesh. Each part is one estimated batch; static GLB triangle-list export expands to three vertices per triangle at 24 bytes for position and normal plus 8 for UV0. The report includes per-part bounds, the largest part and totals. Optional limits: `--max-triangles`, `--max-vertices`, `--max-draw-batches`, `--max-vertex-bytes`, `--max-joint-samples` (linked animation only). Exceeding a limit gives `E_BUDGET`. No skeleton is required.

`--proxy box|sphere|capsule` adds enclosing rest-space proxy dimensions in author units; capsule length excludes the caps and is Z-aligned. This does not add render faces or write a collider asset.

`AssetBudget.estimate` and the full single-report API `AssetBudget.report(path, options)`（`vbuilder.delivery.budget.report/1`） now include texture, morph, secondary-UV and LOD cost estimates in addition to the old totals:

- `textures`, `texture_bytes`（唯一 RGBA8 图像 `width*height*4` 估算，项目来自 `materialSlots[].images`，静态 GLB 来自内嵌 `images`/`bufferViews` PNG IHDR）、`texture_encoded_bytes`、`unestimated_textures` 与 `texture_details`。
- `morph_targets`、`morph_bytes`（每导出角点每目标 POSITION+NORMAL 24 字节；GLB 从 accessor 统计）、`secondary_uv_layers`、`secondary_uv_bytes`（每角点每保存层 8 字节；GLB `TEXCOORD_1` accessor 统计）。
- `options.lod` 接受 `vbuilder.runtime.lod/1` 组或 levels 数组，调用 `RuntimeDelivery.lod_cost` 输出 `lod_cost`、`lod_levels`、`lod_triangles_total`、`lod_vertex_bytes`。
- `options.budget`（`triangles/vertices/draw_batches/vertex_bytes/texture_bytes/textures/secondary_uv_bytes/morph_bytes/morph_targets/lod_triangles_total/lod_vertex_bytes/joint_samples/bone_bytes/skin_bytes_u16_f32/total_bytes`）与 `options.part_budgets`（按部件 `triangles/export_vertices/vertex_bytes/texture_bytes/morph_bytes/morph_targets/secondary_uv_bytes/skin_bytes/total_bytes`）一次返回 `budget`、`over_budget` 与每部件 `parts[].over_budget`；超全局指标按贡献降序列出 `contributors`（部件或 LOD 层），超预算时 `ok=false, code="E_BUDGET"`。
- 现有 `delivery budget` CLI 的旧 `--max-*` flags 与字段保持兼容；新指标目前通过 `AssetBudget.report` 的单报告读取（CLI 尚未为每个新指标增加独立 flag）。估算不含容器开销、动画曲线字节、引擎优化；共享贴图的部件分摊可能取整，实际 LOD 约束与导出器设置有关。For actual skinned GLB streams continue using `delivery audit`.

## 分型审计和格式损失

```powershell
& $cli delivery losses fbx --json
& $cli delivery audit crate.glb --kind static --max-triangles 4000 --json
& $cli delivery audit room.glb --kind scene --json
& $cli delivery audit walk.timeline.json --kind animation --min-clips 1 --json
& $cli delivery audit paint.material.json --kind material --max-textures 3 --json
```

**先选交付类型，再设预算。** 不指定 `--kind` 时仍按 character 检查，默认至少一个动作。static 限无蒙皮、无动画的自含 GLB；scene 校验默认场景的节点树、变换、可达网格、三角形、可选蒙皮及动画，允许普通节点与蒙皮节点共存。两者都检查 accessor 范围、索引、有限数和零面积几何，不要求无蒙皮物体携带 JOINTS/WEIGHTS，也不要求缺省材质、法线和 UV 一定存在；若提供则检查。仅适用此处限定的 glTF 子集，不等于通用验证器。

- animation：独立 .timeline.json，使用内置人形骨架和随程序提供的动作库编译，不加载用户动作包，不要求网格，也不证明与其他骨架兼容。
- material：.material.json 形如 `{"schema":"vbuilder.material/1","name":"paint","base_color":"paint.png","roughness":0.6}`。可选 normal、orm 为同目录 PNG 文件名，metallic/roughness 为 0–1。独立审计只核对描述符与贴图槽数，不隐式打开图片；只在打包时解析显式列入的图片并核对引用。
- `losses FORMAT` 支持 glb、gltf、obj、stl、ply、fbx、dae、usda、bvh、timeline、material。features 分别说明静态几何、蒙皮、动作、形态和贴图，lost 列出不保留项，conditional 说明依赖专用导出路径的能力。**这是 VBuilder 输出路径的能力提示**，不是按扩展名推断某份资产已经具备这些内容。

## 新目录中的版本化交付包

将以下配方保存为 `crate.delivery.json`，与资产文件放在同一目录。只保留实际存在的依赖。

```json
{
  "schema":"vbuilder.delivery.recipe/1",
  "asset":"crate","version":"1.1.0","changes":["更新木纹","新增远景低模"],
  "kind":"static","target":"ue5","unit":"mm","pivot":"floor","forward_fix":90,
  "root_motion":"preserve","atlas":"paint.png",
  "budget":{"bytes":20000000,"triangles":8000,"texture_bytes":16777216},
  "files":[
    {"role":"main","path":"crate.glb"},
    {"role":"lod","path":"far.glb","level":1,"distance_m":20},
    {"role":"collision","path":"box.glb"},
    {"role":"material","path":"paint.material.json"},
    {"role":"texture","path":"paint.png"}
  ]
}
```

```powershell
$plan = & $cli delivery pack crate.delivery.json --json | ConvertFrom-Json
if (!$plan.ok) { throw ($plan.errors -join '; ') }
$plan.package.files
& $cli delivery pack crate.delivery.json --expect-source $plan.source_sha256 -o build/crate-v1 --json
& $cli delivery verify-pack build/crate-v1/package.json --json
```

- 默认只读，`--dry-run` 可显式声明。写入必须同时提供预览返回的 SHA-256 和全新目录 `-o`；父目录需已存在。重新检查预览、在同级临时目录逐件写入、重新审计、比对散列、复核输入后，以不可覆盖的目录更名发布。失败可能保留 .pending- 暂存目录，不会改写旧交付包或源文件。
- 配方绑定唯一 main。kind 为 static、character、scene、animation 或 material。额外文件可用 texture（PNG）、material、animation（.timeline.json）、events（.events.json）、lod 或 collision（静态 GLB）。LOD 从 1 连续递增，distance_m 严格递增。atlas 与材质引用必须指向清单中的 texture。事件的 clip 必须匹配包内动作；若为时间轴，还核对时长和 FPS。不会自动搜索相邻文件、下载 URI、执行嵌入脚本或把候选目录中的所有文件打包。
- 路径仅接受普通同目录文件名，不接受绝对路径、子目录、别名分隔符、符号链接或大小写同名项。最多 256 文件、总计 512 MiB，单 PNG 最大 64 MiB，JSON 资产最大 256 MiB，配方最大 1 MiB。budget 可设 bytes、triangles、vertices、joints、clips、texture_bytes 的总量上限（包括 LOD 和碰撞；texture_bytes 只计外置 PNG 解码后的 RGBA8，不含 mipmap 和内嵌贴图）。
- target 为 gltf、blackengine、unity、ue5、godot 或 blender；unit 为 m/cm/mm；pivot 为 origin/floor/center/center_xz；forward_fix 为 0/90/180/270；root_motion 为 preserve/in_place/extract。**这些是记录的导入意图，不会在打包时二次换轴、改单位、制作碰撞或提取根运动**。导出前按目标先准备产物。package.json 内嵌配方、变更记录、目标坐标约定、文件散列和统计；verify-pack 仅从包内清单重新检查。散列用于完整性核对，不是签名或实机运行证明。

## 静态资产：先生成 LOD、碰撞体或材质批次

`delivery optimize FILE.vbuilder|FILE.glb --settings JSON` 默认只计算预览。以下示例假设输入至少有 801 个三角面，且包含名为 joint 的部件；没有此部件时去掉 protect 和 keep。

```powershell
$settings = @'
{
  "lod": [{"triangles":800,"distance_m":10},{"triangles":300,"distance_m":30}],
  "protect": ["joint"],
  "collision": {"type":"decompose","max_pieces":4,"tolerance":0.1},
  "batch": {"cell_size":100,"keep":["joint"]}
}
'@
$argsForPrep = @('delivery','optimize','prop.vbuilder','--settings',$settings,'--json')
$plan = & $cli @argsForPrep | ConvertFrom-Json
if (!$plan.ok) { throw ($plan.errors -join '; ') }
$plan.lod | Format-Table level, distance_m, triangles, target_met, batches, vertex_bytes
$plan.collision.proxies | Format-Table source, relative_volume_error, tolerance_met
& $cli @argsForPrep --expect-source $plan.source_sha256 -o build/prop-static
```

只需要一种处理时，单独传如 `{"collision":{"type":"hull"}}`。写入时同时提供预览散列和全新目录；散列绑定输入文件及设置。临时目录内生成的 GLB 经静态审计后连同 `optimization.json` 一次发布。父目录必须已存在；失败可能留下 `.pending-` 临时目录，不覆盖源文件或旧目录。

- **输入与坐标**：只读用户选择的单个普通文件，不跟随项目链接。仅使用可信的独立 .vbuilder 脚本（最多 128 MiB，执行后取公开零件）。GLB 最大 512 MiB，限静态单场景、显式不透明 PBR 因子、最多一套 UV，不接受蒙皮、动画、表情、嵌入贴图、扩展或额外顶点属性。最多 65,536 个场景节点。显示网格和碰撞代理各自最多 10,000 个唯一命名的部件、400 万个三角面和 1,200 万个顶点。所有输出重算法线为面法线；节点变换烘焙到世界坐标，不还原原有可编辑层级。输入 GLB 的节点、父子索引、本地矩阵和 primitive 映射保留在 `source_scene`（glTF Y-up 米）。其他几何报告采用 Z-up 模型单位，乘 `unit_scale` 换算到米。
- **LOD**：1–6 级，每级必须给出 `triangles` 或 `screen_error_px`（可同时给出），`distance_m` 以米严格递增；有面数目标的层级三角面严格递减且首级小于源面数。按尚未处理的部件面数和剩余预算分配目标。后续硬边限制减面时，允许从上一层重新尝试仍有余量的部件。屏幕误差上限同样约束重试，`world_error_m = screen_error_px * distance_m / focal_px`，可选 `camera.focal_px`（默认 1000）。保留 26 个方向的极值点、边界、锐边、UV 接缝和材质分区；只折叠到已有端点，拒绝翻面、UV 翻转及拓扑计数变化。`protect` 可整件锁定面部、关节等重要外形；`protect_regions` 支持最多 128 个球 `{center,radius}` 或盒 `{min,max}` 区域，`kind` 可为 `joint/morph/seam/region`，`parts` 可限定部件，报告 `seam_locked_vertices`/`region_locked_vertices`。逐层输出 `lod-N.glb` 与实际面数、导出顶点数、顶点流字节、批数、各件面积变化、`displacement_bound`（各轮最长折叠距离之和，保守上界而非真实 Hausdorff/屏幕误差测量）以及嵌套 `error`（`max_displacement_model/m`、`screen_error_px`、`screen_error_px_limit`、`focal_px`、锁点计数）和 `cost`（面数/顶点/字节/批数、相对上一级和输入的变化）。约束或误差预算冲突时宁可少减面，`target_met=false` 或 `screen_error_met=false`，调用方需检查；距离供引擎设置参考，不自动切换。
- **碰撞**：始终从原始部件独立生成 `collision.glb`，不会把代理合入显示网格。每件可选 box、sphere、沿 Z 的 capsule、三维凸包 hull 或 decompose。球与胶囊同时记录解析参数，三角网格略外扩；凸包最多 4096 个不同输入点、2048 个面，拒绝共面输入。decompose 针对每件至多两万面的闭合实体，按轴向平面裁切，贪心减少包围体积，输出 1 至 `max_pieces`（1–16）个凸盒。以代理总体积相对源体积的绝对误差衡量 `tolerance`（0–1）；无改进或达到块数上限时返回实际误差和 `tolerance_met`，并非通用最优凸分解、距离保证或骨骼物理绑定。
- **合批**：以包围盒中心所在网格单元分组，`cell_size` 为模型单位；仅合并材质名、颜色、金属度、粗糙度、UV 有无完全一致的部件。按原三角形顺序追加角点 UV，不焊接子件。`keep` 内的部件保持独立节点，原场景枢轴信息从 `source_scene` 获取。每个输出的 `ranges` 记录源件序号、批名、起始三角面和长度（从零开始）。有合批或 LOD 时同时生成 `render.glb`；仅要求碰撞时不生成显示模型。

按上节配方把 render.glb、lod-N.glb 和 collision.glb 分别列为 main、lod 和 collision，即可进一步核对交付预算与变更记录。

## 运行时选择与材质映射

`delivery runtime lod FILE --distance D --coverage F [--current N]`、`delivery runtime material FILE --target unity|ue5|godot|blackengine`、`delivery runtime assemble FILE` 与 `delivery runtime losses FILE` 读取单个 JSON 文档（≤256 MiB），分别返回动态 LOD 选择（含滞回）、引擎材质槽/降级映射、运行时资产清单汇总和格式损失列表。模型与校验规则见[运行时交付](runtime-delivery.md)。

`RuntimeDelivery` 还提供纯函数 `edit_lod_group`（可调网格/距离/屏幕占比/滞回并重新校验）、`preview_lod`（序列采样动态预览）、`bone_colliders`（按骨架分骨生成 capsule/box/hull/aabb 碰撞体并保持独立于渲染网格）、`pose_bone_colliders`/`query_bone_colliders`/`collider_pairs`（刚体姿态挂接与碰撞查询），详见[运行时交付](runtime-delivery.md)。

## 贴图、蒙皮、形态与动作一体导出（VB-120 / P07）

`AgentBake`（`agent bake` 路径）现在会在同一个 `.glb`/`.gltf` 中同时写入骨骼权重（`JOINTS_0/WEIGHTS_0`）、形态目标（shape targets/weights）、动作片段与可见底色贴图：

- 对每个部件读取项目 `materialSlots` 中当前活动源、单槽且覆盖全部三角面的 `images[channel=base]` PNG，校验 PNG 解码和 `sha256` 后作为内嵌 `images/bufferViews` 写入，材质增加 `pbrMetallicRoughness.baseColorTexture`；导出后从打包二进制逐张回读并核对 PNG 字节散列，同时继续通过既有 PackedTake/GLB 姿态、权重、UV、形态和审计校验。
- 报告新增 `textures`、`texture_bytes`（PNG 编码字节）、`texture_decoded_bytes` 与 `losses`。无法无损放入单一底色贴图的情况不会被静默丢弃：非 `base` 通道（normal/emission/mask/projection 等）、多材质槽或仅部分面槽、缺 UV、缺底色图、无效 PNG、校验和/尺寸超限、paint/nodes 程序化修改以及槽颜色/金属/粗糙/透明状态分别记录形如 `texture_channel_not_exported:<part>:<channel>`、`texture_multiple_slots:<part>`、`texture_missing_base:<part>` 的损失条目。
- **诚实边界**：只支持每部件一个整面 `base` PNG 作为可见底色图；不烘焙法线/粗糙度/金属度/自发光/遮罩/投影贴图、多 UV/多材质槽分面、paint 笔触或材质节点图，也不把静态 atlas 稿和动画模型拆成两份交付。上述能力若缺失会进入 `losses`，但 GLB 仍保留蒙皮/形态/动作并可由现有播放器回读。

## 共享交付模型命令：`delivery model`

`delivery model FILE.json [--path static|projected_texture|skinned|animated] [--format glb|gltf|fbx|dae|usda|obj|stl|ply|bvh|timeline|material] [--json]` 读取单个 JSON 文件（最多 256 MiB / 268,435,456 字节），按[共享交付模型](delivery-model.md)校验并输出 JSON。`--path` 与 `--format` 互斥；`--json` 可出现在任意位置。

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli delivery model crate.json --json
& $cli delivery model hero.json --path skinned --json
& $cli delivery model hero.json --format glb --json
```

- 默认：返回 `vbuilder.delivery.model.validation/1`，含 `schema`、`ok`、`code`、`errors`、`counts`（meshes/materials/textures/skins/joints/animations/samples/morph_targets/triangles/vertices）与规范化模型 SHA-256 `digest`（64 位十六进制）。校验失败时 `ok=false`、`code="E_MODEL"`、`digest=""`。
- `--path PATH`：返回 `vbuilder.delivery.model.projection/1`（即 `project(model,path)`），含 `path`、`model_digest`、`projected_digest`、`capabilities`、`retained`、`dropped`、`losses` 与投影后的有效 `model`。
- `--format FORMAT`：返回 `vbuilder.delivery.model.losses/1`（即 `loss_report(model,format)`），含 `format`、`model_digest`、`features`、`status`、`capabilities`、`retained`、`conditional`、`lost`、`losses`、`conditional_present` 与 `scope`。
- 错误：文件缺失、不可读、目录或超过 256 MiB 返回 `E_INPUT`；JSON 语法错误返回 `E_JSON`；模型校验失败返回 `E_MODEL`；未知导出路径返回 `E_PATH`；未知格式返回 `E_FORMAT`。这些结果均为 `ok=false`，保留对应模式的 `schema`/`code`/`errors`（投影/损失模式也保留 `path`/`format` 等基础字段），退出码 1。
- 参数错误（缺少 FILE、未知选项、`--path` 与 `--format` 同时出现或重复、选项缺值、多个 FILE）：返回 `vbuilder.delivery.usage/1`、`code="E_USAGE"`，退出码 2。

| 调用 | 返回 schema |
| --- | --- |
| `delivery model FILE.json` | `vbuilder.delivery.model.validation/1` |
| `delivery model FILE.json --path PATH` | `vbuilder.delivery.model.projection/1` |
| `delivery model FILE.json --format FORMAT` | `vbuilder.delivery.model.losses/1` |
| 参数/用法错误 | `vbuilder.delivery.usage/1` |
| 文件读取/JSON 错误 | 对应当前模式的 schema（validation/projection/losses） |

纯 Wang 测试：`wang test tests/delivery_model_cli.test.wang --native`。

## Send to Unreal

`scripts/send-unreal.ps1` 接受最长 32 MiB 的单个 FBX。静态模型用 `StaticMesh`，带骨骼的角色用 `SkeletalMesh`。脚本先编译纯 AOT Wang 校验程序，再读回网格、骨骼和逐顶点权重。只做离线检查时运行以下命令。

```powershell
pwsh -NoProfile -File ./scripts/send-unreal.ps1 -Asset build/hero.fbx -Kind SkeletalMesh -ValidateOnly
```

发送前在本机打开目标项目。编辑器需开启 [Auto Reimport](https://dev.epicgames.com/documentation/en-us/unreal-engine/reimporting-assets-automatically-in-unreal-engine)，监视 Content 并允许自动创建资产。仅在可信本机启用 [Remote Control HTTP](https://dev.epicgames.com/documentation/unreal-engine/remote-control-api-http-reference-for-unreal-engine) 和 Editor Scripting Utilities。适配器只访问 127.0.0.1，默认端口 30010，可指定 `-Port`。它不会启动远程控制服务或修改引擎设置。若 Unreal 弹出导入选项，请在编辑器中完成选择。

```powershell
$send = @{Project='./Game/Game.uproject'; Name='Hero'; Kind='SkeletalMesh'}
$first = & ./scripts/send-unreal.ps1 @send -Asset build/hero.fbx | ConvertFrom-Json
& ./scripts/send-unreal.ps1 @send -Asset build/hero-revised.fbx -ExpectedSha256 $first.sha256
```

首次发送只新建 `Content/VBuilder/Hero/Hero.fbx`，要求对应目录尚不存在。更新前检查上次内容的 SHA-256 和编辑器登记的来源，再替换该 FBX。替换要求项目和暂存目录位于同一卷。更新时避免同时从其他工具写入同一文件。相同内容只检查，不触发重导。超时不会删除已送达的文件。确认编辑器导入完成后，可用输出文件当前的 SHA-256 和同一 FBX 重新检查。

结果 `vbuilder.unreal-transfer/1` 的 `operation` 为 `validate`、`import`、`reimport` 或 `inspect`。只有打开的项目路径、包名、网格类型、来源和 [FileHash](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/FAssetImportInfo/FSourceFile?lang=en-US) 相符时，才会报告 `live_verified=true`。更新还要求之前的网格包集合保持一致。若 [Get Tag Values](https://dev.epicgames.com/documentation/unreal-engine/BlueprintAPI/EditorScripting/Asset/GetTagValues?lang=en-US) 不能提供唯一的 SourceFile 记录，验证失败。此结果不覆盖动画回放、材质、保存包或 GPU 帧。当前已验证本地传输流程，真实编辑器首导和再导仍待验收。


### Convex hull decomposition direct API (stock0 scoped witness · 2027-01-01)

The existing `decompose` mode continues to generate box proxies with its existing limits. The additional pure library mode `StaticCollision.generate(src, {"type":"decompose_hulls","max_pieces":4,"tolerance":0.02}, reports)` instead searches for improving axis-plane cuts and emits verified convex **hulls**, not boxes. This initial direct API accepts 1–8 pieces and relative volume tolerance 0–1; each admitted source/clipped candidate is closed and positively wound, limited to 256 triangles, 1024 vertices and coordinates within ±10,000 author units. A deterministic cumulative search charge is limited to 64,000,000 (not a time or instruction count). The initial candidate and each accepted split use the existing bounded convex hull implementation and check clipped-child volume conservation plus all referenced clipped vertices against resulting hull support planes. The final sum of clipped volumes is checked again. Any initial admission, search-budget or final conservation refusal returns an empty result without appending a report.

Report fields include `initial_volume` (initial hull), `source_volume`, `proxy_volume` (sum of returned hull volumes), `clipped_volume`, `relative_volume_error`, `tolerance_met`, `stopped`, `search_attempts`, `search_work`, and `hull_witnesses[]` (per-piece clipped/hull volume, measured maximum outside distance and enclosure epsilon). The piece limit or lack of a verified improvement can return complete valid hulls with `tolerance_met=false`, including one hull. This is a conservative axis-cut search, not optimal convex decomposition, exact solid-volume intersection or non-overlap proof, global Hausdorff distance, or physical collider simulation. Existing source geometry is unchanged. The direct mode is now admitted only to the existing read-only optimization preview settings (see the scoped witness below), not to publication or the runtime asset manifest; no publish/export workflow is claimed.

Focused actual Wang 1.1.0 macOS arm64, `CWANG=0`: direct `tests/collision_decompose_hulls.test.wang`, strict ownership 146 functions / 7 modules / zero diagnostics; 3 new cases in each of Source, WBC and native, 9/9 total, zero unsupported, four empty stderr files and owned scratch removed. A nonconvex L-prism with analytical volume 5 genuinely split into multiple convex hulls with reduced aggregate hull volume, each positive-wound and with independent support-plane/vertex checks; measured output volumes match the reported sum, the source quantized geometry hash remains unchanged. One-hull limit and old box mode compatibility, invalid settings and invalid input atomic refusal also passed. No runtime package, full CLI, rendering, physics, Windows or other-target qualification.


### Read-only convex hull delivery preview (stock0 Source witness · 2027-01-01)

`delivery optimize MODEL --settings '{"collision":{"type":"decompose_hulls","max_pieces":4,"tolerance":0.02}}' --dry-run` selects the new collision-only preview setting. Unlike the existing `decompose` box option, it measures actual independently verified convex hull pieces. It does not generate or publish a GLB: `preview_only=true`, `collision.preview_only=true`, `collision.published=false`; `collision.path="collision.glb"` is only the conventional planned artifact name and has no file hash. Passing a publication output with a preview token is explicitly refused before loading or writing. The old box, sphere, capsule, hull, LOD, batching and ordinary publisher paths are unchanged; this new kind is not admitted to the runtime asset manifest.

Input is limited to 1 MiB actual held bytes (not just the initial stat). The new path validates/hash-decodes the same bounded byte snapshot; script text must be valid UTF-8, and later identity rechecks use the same bounded read. This is not an atomic concurrent modification snapshot guarantee. Geometry is limited to 4 parts and 512 triangles total before decomposition, plus each existing direct source/candidate limit (256 triangles, 1024 vertices, coordinates ±10,000 author units, 1–8 pieces per source part, deterministic 64m search score per part). Existing trusted script/static GLB admission is unchanged. `collision.volumes` reports source, initial hull, final hull sum and clipped sum in author-unit cubed (`*_model3`) and physical cubic metre (`*_m3`) using `unit_scale³`; volumes are sums, not a geometric union. `requested_tolerance`, `max_pieces_per_part` and `all_tolerance_met` expose the explicit preview quality gate. The per-source proxy reports preserve actual piece closure, volume and support-plane enclosure witnesses. A one-piece limit can return a valid preview with tolerance unmet.

Actual official Wang 1.1.0 macOS arm64 `CWANG=0`: the initial wider `DeliveryCli` fixture check was refused by the unrelated missing typed `Gltf` package in `BlackEngineSurface`, before any fixture ran; no dependency update was attempted. The exact same production `StaticPrep.evaluate` API (which the existing delivery dispatcher delegates to) was then selected directly. Strict ownership 2,897 functions / 111 modules / zero diagnostics; one selected Source fixture process exit 0. A tiny cm-authored L prism of 20 input triangles was split into two verified hulls (14 triangles each), model source/final volume approximately 5, initial hull approximately 7, corresponding physical volumes 5e-6 and 7e-6 m³. Both hull exterior support errors were zero, 15 search attempts and deterministic score 624,000, requested 0.02 tolerance met. Explicit one-piece tolerance failure, legacy box mode compatibility, unsupported piece count/tolerance/mixed settings, valid-token publication refusal, oversized input and invalid UTF-8 were exercised. All 3 synthetic input hashes and exact owned roster unchanged, no output, two empty stderr outputs, own scratch cleaned. Source report 1,704 bytes SHA256 `a02a2d36f3cf1eb2d4114f39c54a1430d66356cc3d0a422ea2f1c3452eab6207`. No full CLI executable/dispatcher execution, native/WBC, publisher, physical collision/rendering, Windows or other target claim.

Reproduce the selected read-only witness using your own disposable folder and only generated inputs:

```powershell
$env:CWANG = '0'
$owned = Join-Path (Get-Location) "build/hull-preview-$([Guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $owned | Out-Null
try {
    $src = Join-Path $owned 'concave.vbuilder'
    $large = Join-Path $owned 'oversize.vbuilder'
    $invalid = Join-Path $owned 'invalid.vbuilder'
    [IO.File]::WriteAllText($src, 'units("cm")' + "`n" + 'part "L" = extrude([(0,0),(3,0),(3,1),(1,1),(1,3),(0,3)],1)' + "`n", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllBytes($large, [byte[]]::new(1048577))
    [IO.File]::WriteAllBytes($invalid, [byte[]]@(255,0,1))
    wang check --ownership --json tests/collision_hull_preview_source.wang
    wang run tests/collision_hull_preview_source.wang -- $src (Join-Path $owned 'must-not-exist') $large $invalid
} finally { Remove-Item -LiteralPath $owned -Recurse -Force }
```
