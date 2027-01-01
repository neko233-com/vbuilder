# 项目主流程：一个 .vproject，桌面和 Agent 共用

优先把参考、场景、评审、动画和交付串起来。**不要求使用任何一种建模方法**。已有项目、裸脚本、纯手工场景都可独立使用。先理解工程结构，再决定是否修改资产。

## 从 Blender 导入可编辑静态工程

先 `vbuilder-cli project import scene.blend --dry-run --json`，确认范围和损失，再 `vbuilder-cli project import scene.blend -o build/Props.vproject --expect-source SHA256 --json`。原件只读。将同名 `.vbuilder` 和 `.vproject` 一起移动，后续编辑无需原始文件。见 [筛选、保存与验收](blend.md)。

## 建立链接，不生成示例角色

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli project compose game/actor.vproject --entry scenes/actor.vbuilder --views art/actor.views.json --timeline takes/idle.timeline.json --dry-run --json
```

只需要 `--entry`，其他字段可省。去掉 `--dry-run` 只写一份**新的**清单，不创建场景、不复制素材、不安装插件、不覆盖已有项目。可先列出尚未制作的资产。若已有项目，直接用下方 status，不必 compose。需要带示例的工程才用 `project init`。

```json
{
  "schema": "vbuilder.project/1",
  "name": "actor",
  "sceneSources": ["scenes/actor.vbuilder"],
  "referenceViews": "art/actor.views.json",
  "timeline": "takes/idle.timeline.json",
  "outDir": "dist"
}
```

链接相对清单目录；禁止绝对路径和上级路径。PNG 路径相对各自的 .views.json。可选 `--review first.review.json` 绑定原有 `artReview` 审批机制。**只关联参考图不会新增强制验收或阻断导出**；刻意配置 artReview 才执行已有的签字约束。参考轮廓及数值不等于签字。

## 状态查询优先于执行

```powershell
$p = 'game/actor.vproject'
$s = & $cli project status $p --json | ConvertFrom-Json
$s.next
$s.actions | Select-Object id,writes,argv
```

- `project status` 不求值模型，不渲染、不写文件。读取工程、源文件摘要、标定和评审输入；未编译的时间轴仅标 `linked`。清单可读时 `ok:true` 不表示一切就绪。检查 `sources`、`entry`、`referenceViews`、`artReview`、`timeline` 和 `export`。
- `project status --check` 才运行既有 `project check`，包含源文件求值和已绑定时间轴的编译；不渲染、不烘焙。`checked:true` 表示执行过，`check.ok` 表示结果。失败时非零退出，原因在 `check.results`。不会把上次运行缓存为本次成功。
- 检查回执的输入一致性：源文件几何检查之外，绑定/时间轴检查重读模型时也需要匹配当前计划的源摘要；绑定和时间轴自身分别核对 `link_sha256`，再用同一份已读取文本解析/编译，保持既有 Plan.digest 的 UTF-8 文本约定及时间轴限制。贴图实际读取由原始文件句柄限定至 64 MiB，直接对同一份二进制缓冲做流式 SHA-256 核对，才调用原有 RGB/RGBA PNG 解码。缺摘要、读失败或内容变化拒绝，不会把另一次读取的内容标为计划检查成功。不承诺多文件原子快照、外部动作库完整来源证明，未改变发布流程。
- 实测正式 Wang 1.1.0 Apple ARM64 CWANG=0、项目既有 WANG_HOME=build/wang-home：strict 6689 functions/343 modules/0，所选 Source 3/3。真实 Project.run_project status --check --textures --no-render 的原始微型模型、绑定、时间轴及 PNG 共四项检查通过，sourceReadiness 四项 checked，无输出目录；LF/CRLF/BOM 逻辑文本与既有 Plan.digest 一致，变化摘要拒绝，两个真实可解码原始 PNG 的旧摘要拒绝而当前摘要通过。七个锁定依赖前后完全干净、锁/清单不变，临时文件已清理，未下载、未完整 CLI/native/WBC、GUI 或发布。
- `export.state` 分别为 missing_source、missing_dependency、unchecked、review_pending、check_failed 或 checked。checked 只说明静态构建前检查通过，不代表已交付、绑定完善或外观合格。查询时提供的构建参数会带入建议的构建命令；不要预览图时显式给 `--no-render`。
- `blockers` 是阻塞原因，`advice` 是可选建议，`actions` 是可执行步骤。缺可选参考只提示 repair_optional_views。`readiness` 分别给出所选资产的 geometry、staticDelivery 以及活动入口的 appearance、binding、animation、animatedDelivery。ready_to_bake 表示时间轴检查通过，非已烘焙或已在引擎验证。
- 新增 `sourceReadiness`（`vbuilder.project.source-readiness/1`），不改变旧汇总 `readiness`。每个源按清单顺序保留 source/alias/role/selected，分别报告 geometry、binding、animation、textures。只对当前计划及清单摘要匹配的检查回执按精确源、别名、角色、类型、路径归属结果；未选中或未检查项是 unchecked，未配置项是 not_configured，失败项是 failed。贴图另给配置、检查通过与失败数量。回执状态为 not_requested、matched、mismatch 或 invalid_results；重复、归属错误、非布尔结果等使整份投影不再使用已通过结果。投影上限 4096 源/16384 预期或实际结果，超限返回 limit。matched 只表示当前计划回执匹配，不代表结果完整、读盘快照、独立认证、发布或引擎验收。
- 实测 Apple ARM64 正式 Wang 1.1.0 CWANG=0：纯回执投影 strict 97 functions/5 modules、Source 3/3；现有项目内锁定缓存 WANG_HOME=build/wang-home（7 个精确包提交前后干净、清单/锁无变化），真正的 `Project.run_project("status", [path,"--only","b","--check","--no-render","--json"], true)` strict 6682 functions/342 modules、Source 1/1。受控双别名同源文件中 a 未选中/unchecked，b 已检查/checked，实际 check.results 只有一行，无输出目录。先前默认缓存缺 Pdf/Gltf 时编译预检拒绝；未下载、安装或修改缓存。未测试完整 CLI 二进制、native/WBC、GUI 或发布。
- `next` 是建议而非自动执行。典型人工步骤：restore_sources、repair_timeline_link、inspect_check_results、choose_export。机器步骤使用 `actions[].argv` 数组（不含可执行文件），附有 `writes`。只执行明确选中的操作，不执行整张清单，不用字符串拼 shell。比较动作带参考指纹和当前源文件摘要。若有并行编辑，收到 E_CONFLICT 后重新查询，不静默放弃校验。

## 根据项目阶段选一个动作

| 目标 | 入口 | 行为 |
|---|---|---|
| 参考准备 | `views inspect P.vproject` | 读取 referenceViews，检查标定、部件和来源，不要求已有网格 |
| 新场景 | `views build P.vproject --dry-run` | 可选底模路线。只有明确要求才写到新的 .vbuilder 路径；不覆盖工程入口 |
| 已有场景 | `views compare P.vproject` | 使用活动入口（未指定时为第一场景或首个模型），无需先重建。可选 --focus 部件名 |
| 局部修改 | `region probe SCENE --recipe BRUSH.json` | SCENE 取 status.entry。预检选区后单独决定是否改动 |
| 首张审核 | `review measure P.vproject` | 仅已绑定评审时使用；检查独立目标，不由 Agent 自动签字 |
| 时间轴 | `timeline check P.vproject` / `timeline sample P.vproject --frame 0` | 先检查、采样，之后才决定是否渲染 |
| 静态交付 | `project build P.vproject --no-render` | 会写入 outDir，非动画烘焙；显式调用 |
| 投影贴图试算 | `views texture P.vproject --dry-run` | 估算可见覆盖，独立于普通 project build |
| 动画交付 | `timeline bake P.vproject -o New.glb` | 已有可用绑定、时间轴和已确认方向时显式执行；另用 delivery audit 检查实际蒙皮文件 |

桌面 `vbuilder P.vproject` 仍先打开场景。Reference 预填该工程的 .views.json，确认后才显示裁切、方向校正过的正面前景。也可独立打开 PNG；不把图片写进场景。时间轴面板继承已绑定的路径。首次对照只看一张，不合适立即停下。

## MCP 只读入口

三个新工具均接受 `{"project":"game/actor.vproject"}`：

- `project_status`：同默认 status，不求值场景；与桌面 `EditorState` 共用 `ProjectFile` 解析的同一活动入口（`activeScene`、`defaultAsset` 或首个场景/源），重排声明不改变活动入口。
- `views_inspect`：检查参考和拟合计划。
- `views_compare`：评估已有脚本并返回投影结果，可另给 `"focus":"face"`。

只接收列出的字段；不接收命令行、输出路径或写操作。没有隐式云端提交、网页下载或外部生成器调用。参考图仍按[来源与标定约定](views.md)明确分为观测、生成和推断。

## 多资产、换入口与断链修复

```powershell
$edit = @('project','link','game/actor.vproject','--add-scene','scenes/other.vbuilder','--entry','scenes/other.vbuilder','--timeline','takes/run.timeline.json','--preset','unity')
$draft = & $cli @edit --dry-run --json | ConvertFrom-Json
$draft.changes
& $cli @edit --expect-source $draft.source_sha256 -o game/other.vproject --json
& $cli project locate game/other.vproject --json
& $cli project link game/other.vproject --replace-source scenes/other.vbuilder renamed/other.vbuilder --dry-run --json
```

- 可选 `activeScene` 必须精确引用已声明的模型或场景。旧清单顶层绑定只属于 `defaultAsset`，默认第一场景或首模型；link 保存这两项使重排不换目标。每个 `assetLinks` 元素以 `source` 指向唯一声明，可独立设置 referenceViews、binding、timeline、artReview、exportPreset、textureFiles。exportPreset 只是偏好，不会隐式改变静态输出坐标或格式。
- link 可同时传 `--add-source`、`--add-scene`、`--entry`、`--views`、`--binding`、`--timeline`、`--review`、`--preset`。新链接属于选中的入口。输出必须是同目录的新 .vproject，源清单 SHA-256 与预览一致，不复制资产或覆盖原件。改链接后重新 check。使用 `--replace-source OLD NEW` 同步修改声明和关联。
- link / migrate 会记录 `linkIndex`。locate 在工程内按文件名和记录的内容散列寻找断链候选，限制 5 万个路径、512 MiB 候选文件，跳过隐藏目录和符号链接，不自动重定向。当前索引针对场景与直接链接的 JSON，不搜索内嵌 PNG 路径。使用 `project migrate OLD --dry-run` 预览后同样用 `--expect-source SHA -o NEW.vproject` 迁移 .project/0 的 entry 或 .project/1 清单；其他版本只读报 E_SCHEMA，不解释或覆盖。

## 统一计划与安全交付

```powershell
$batch = @('game/other.vproject','--out','build/prop','--only','scenes/other.vbuilder','--no-render','--gltf','--events')
& $cli project status @batch --check --json
& $cli project check @batch --json
$preview = & $cli project build @batch --dry-run --json | ConvertFrom-Json
$preview.plan.outputs | Select-Object source,type,path,action
& $cli project build @batch --json
```

- status、check、build 共用 `vbuilder.project.plan/1`。plan.sha256 绑定清单、输入角色、源码、关联检查文件、导出参数与目的地；不包含已有输出的状态。同源重复（含跨角色）报 E_SOURCE_CONFLICT；不同源同名输出报 E_OUTPUT_CONFLICT，大小写、斜线、重复分隔和单点目录不用于消歧。只做词法比较，不保证识别所有硬链接别名。
- 输入计划额外记录每个源脚本的 `geometry_sha256` 与 `material_sha256`：只统计管道阶段 `|> material(...)` / `|> color(...)` 的材料参数与其余几何文本，独立调用形式保守地同时计入几何。GLB、PNG、glTF 使用几何+材料键；BIN、events 使用几何+绑定/时间轴链接键；纹理复制使用纹理内容键与源路径。仅改材质颜色/粗糙度等材料阶段时，受影响源只重建 glb/png/gltf（以及成对 BIN），其 events、纹理复制与未变化源保持 `skip`，增量产物哈希与全新目录构建一致。
- 默认 GLB + PNG；`--size WxH` 每边 16–4096、最多 12 MiPixels，`--view` 支持 iso、quad、front、back、left、right、top、bottom。`--gltf` 追加外置 glTF 和对应 URI 的 BIN；`--events` 追加已绑定时间轴的 .events.json，不会把静态 GLB 变成动画。`--textures` 原样复制各资产显式声明的工程相对 `textureFiles` PNG 数组，不推断或改写材质。所有文件共用同一重名检查。`--only REL` 仅处理该声明，推荐另选独立输出目录，避免将原交付清单切换为单件。
- 计划的整份源码摘要、几何摘要与材质摘要来自同一份已读取的逻辑文本；在同一次计划内，同一精确声明相对路径仅读取一次并复用三个摘要，别名与角色仍各自生成原有产物键。不同路径不按大小写或路径归一化猜测等同，无全工程原子快照承诺；缺失源码仍保留旧空摘要行为。
- 定向实测：Apple ARM64 正式 Wang 1.1.0 CWANG=0，strict 411 functions/14 modules/0 diagnostics，直接 Plan.make Source 2/2。两个同路径显式别名在三次原始源码版本中分别命中既有 GLB/glTF/BIN 键公式，材质修改只改变 GLB/glTF 键（BIN 键不变），随后几何修改改变 BIN 键；重复计划摘要一致，缺失源码全摘要及组件抽取旧行为一致。七个项目缓存锁定提交前后干净，锁/清单不变，未生成输出目录，临时数据清理。未执行正式构建、缓存产物复用或完整 CLI/native/WBC/发布验收。
- build --dry-run 执行源、绑定、动作与评审预检，列出 create、replace、skip；不渲染、不创建目录或锁。正式构建的 built 是成功交付的源数，exported 是实际重新生成产物的源数，artifacts 是唯一文件清单（source、type、bytes、sha256）。命中缓存要求输入键与版本文件、兼容副本的内容哈希一致；未命中按产物重建，glTF 与 BIN 成对更新。缓存读取也复用有界 held 原始清单与精确散列；旧清单中的路径不参与读路径推导。构建规划在任何产物散列前校验派生版本目录与候选叶文件（缺失为普通未命中，已知符号链接/非普通条目拒绝），命中还需版本与兼容副本的 held 长度和散列一致。重复内容键保持既有索引行为，不是路径授权；提交时再次校验清单，并核对待发布副本原始字节。仍执行输入检查，缓存不是安全信任边界。
- **消费正式版本**：读 outDir/vbuilder.build.json（`vbuilder.project.delivery/1`）一次，按 artifacts[].published 读取已回读的版本文件，或相对清单目录拼 `.vbuilder/<version>/<leaf>`。当前清单在所有文件完成后一次发布。路径 `path` 是旧工具用的平铺兼容副本，只保证单文件写入原子性；中途失败可能暂时新旧混合，不能用平铺目录枚举来判断批次成功。保留旧版本和未提交的暂存文件，不自动删除用户数据。发布锁只协调遵守同一协议的写入端，不承诺硬件断电耐久性。
- **交付清单核对**：清单写入 `success_count`（唯一可读产物数），多输出（如 GLB + glTF + BIN、多部件）也按唯一文件计数。`project delivery-audit PATH [--json]`（别名 `project verify-delivery`，`PATH` 可为 .vproject、输出目录或 vbuilder.build.json）逐条校验 published 与兼容副本存在、为普通文件、字节数与 sha256 一致且路径不重复，报告 `ok`、`declared`、`unique_declared`、`readable`、`unique_readable`、`success_count`、`match` 与 `mismatches`；不一致返回 `E_DELIVERY_AUDIT`。审计按清单父目录与严格的 `version` / `leaf` 推导发布路径（`.vbuilder/<version>/<leaf>`）和兼容路径（`<leaf>`），旧路径仅用于校对归属，绝不作为读取指令。清单原始 UTF-8 字节上限 32 MiB；完整形状、重复与路径归属、总预算在产物内容读取前预检。拒绝已知符号链接的发布目录或非普通文件；使用 held reader 核对精确长度和 SHA-256。可选 `--expect-sha256 HASH` 固定原始清单，`--byte-limit N` 为两份产物的总读取字节预算（省略时维持原大型工程行为，整数溢出仍拒绝）；报告 `manifest_sha256`、`manifest_preflight`、`artifact_checks_started`。移动旧交付清单不会自动重新解释绝对/相对路径，请重新构建。父目录应由调用方控制；不是并发快照或全祖先无链接保证。`project build` 成功报告同样带 `success_count`、`artifact_count` 与 `delivery_audit`，清单与磁盘不一致不会冒充成功。

## 工作区快照、恢复与三方合并

```powershell
$p = 'game/actor.vproject'
$s = & $cli project snapshot $p --dry-run --json | ConvertFrom-Json
$s.files | Select-Object path,kind,bytes,sha256
& $cli project snapshot $p --expect-source $s.source_sha256 --json
& $cli project history $p --limit 20 --json
$undo = & $cli project undo $p --dry-run --json | ConvertFrom-Json
& $cli project undo $p --expect-source $undo.source_sha256 --json
$r = & $cli project restore $p --dry-run --json | ConvertFrom-Json
& $cli project restore $p --expect-source $r.source_sha256 -o game/restored/actor.vproject --json

$join = @('project','merge',$p,'--local','local/actor.vproject','--remote','other/actor.vproject')
$preview = & $cli @join --dry-run --json | ConvertFrom-Json
$preview.changes
$preview.conflicts
if ($preview.ok) { & $cli @join --expect-source $preview.source_sha256 -o game/merged/actor.vproject --json }
```

- snapshot 记录整份清单、各源码（含内联材料/几何）、绑定、时间轴、评审、参考 JSON 和明确引用的 PNG。未声明的外部插件、安装的动作包以及工程外依赖不打包。缺少可选参考清单时记录缺失，已声明的 PNG 则必须存在。校验源码、蒙皮、时间轴与图片后才允许提交；开放曲面需带 `--allow-open`。不签署艺术评审。仅收规范的相对路径；单文件 256 MiB，总计 1 GiB，最多 4096 文件。绑定与时间轴同样按 256 MiB 检查，文件过大时报告实际字节数与上限。文本按 UTF-8 字节数计量，包含多字节部件名、换行与空白。资源重导入的三个输入、动画快照和轨道 JSON 也按每份 256 MiB 检查。
- snapshot 报告附加 `dependency_scopes`（`vbuilder.project.dependency-scopes/1`）与 `invalidated_scopes`：对比当前游标版本与工作区，按依赖逐项列出 `path/kind/change/category/scopes/detail`。分类区分 `material`、`rig`（区分骨骼 `rig` 与权重 `weights/skin`）、`reference`、`review`、`export-setting`、`geometry`、`animation`，并给出精确失效范围（如材料只失效 material/render/static_export，不失效 geometry/rig/reference/review/export_settings；参考只失效 reference/comparison；评审只失效 review/approval/delivery_gate；导出设置只失效 export_settings/packaging/delivery）。
- `workspace_sha256` 是工作文件集合摘要；`source_sha256` 是本次操作的令牌，额外绑定历史游标与必要的其他输入。提交前任何输入变化都要重新预览。历史数据在清单旁的 `.vbuilder/history`，对象按 SHA-256 去重，连续重复字节有收益才压缩；每次提交只写新对象、一个独立版本索引、分段日志条目与游标，每 4 个版本写一个检查点。分段日志 `log/segment-NNNNNN.json` 保存增量 upsert/remove、文件顺序与清单摘要，段链由 previous SHA-256 串联；`checkpoints/checkpoint-REVISION.json` 保存完整文件清单。`ProjectHistory.replay(root, target)` 独立校验段链与检查点，从最近有效检查点加后续日志重放到目标版本并核对文件摘要与 `workspace_sha256`；损坏或缺失日志返回 `E_HISTORY`，不会静默恢复旧数据。不会自动删除旧版本。
- history 显示当前磁盘版、已提交版本、待处理写入标记和当前工作目录 build/recovery 中的候选草稿；草稿不推断所属工程。使用 `--revision HASH` 从指定版本继续读，默认最多 32 条，`--limit` 取 1–256。不要把孤立的 pending 标记当成已提交版本，先核对游标；不会自动清理残留。
- **undo / redo 只移动历史游标**，绝不覆写打开中的项目。最多保留 256 步重做；从中间版本另做快照会清空重做队列。每次 snapshot 是一个原子步骤：一次骨架/binding 编辑加权重重映射、姿势时间轴与参考视图变化共同提交为一个 revision；undo 直接回到前一 revision（重做栈记录当前版本），restore 到新目录后恢复上一版的 pose、binding/weights 与 reference；redo 回到该单一步骤。restore 默认使用游标，也可以指定 `--revision HASH`；`--only REL` 只替换指定依赖，其余保留当前磁盘版本。以 `--only actors/scene.vbuilder --draft build/recovery/draft-123.vbuilder` 恢复一份明确选择的草稿。制作好整套文件后用新目录名发布，目标目录必须尚不存在且其父目录已存在，不能原地覆盖。
- merge 比较三份具有相同相对文件布局的工程。脚本按行定位到具名 part / let，并把命名参数（width、depth、radius、dx 等）、let/check 赋值和简单阶段参数拆成属性；JSON 时间轴按 track（bone/id）与关键帧时间匹配 `keys` 行，再逐列（time、rx、ry、rz、tx、ty、tz）比较，清单按稳定对象键比较。未重排时，不同行、同一 part 的不同属性、同一 track 的不同关键帧或同一关键帧的不同列可组合；同一属性或同一关键帧列冲突、结构变化或同一个二进制文件不会擅自选边。每条 changes/conflicts 记录包含 `path`、`field`、`kind`（property/keyframe/part/binary 等）、`part`、`property`、`keyframe`（必要时含 `frame`）、`base`、`local`、`remote` 与 `resolution`（local/remote/both/merged 或 unresolved）；冲突时合并预览保留 base 值、`ok:false`/`E_CONFLICT` 并阻止发布。每类最多展示 512 条详情。合并后仍须通过整套检查。历史游标和新目录发布使用本地协议锁与重读，不代替跨窗口压力或真实断电测试。

## 整批开发结束后运行的分层验收

- `pwsh -NoProfile -File scripts/test-tier.ps1 -Tier Quick`：已构建 CLI 的 spec、非角色几何、编辑器核与 LSP；不开窗口、不渲染人物。Geometry 运行全部 Wang 原生用例、工程和无窗口 CLI 矩阵；Native 使用已有桌面程序打开机械件并检查 BMP；Engine 需单独授权 `-ReviewedFixture`。每次只跑所选层，结果和日志在 build/tiers。
- `pwsh -NoProfile -File scripts/bench-workflow.ps1` 编译纯 AOT 夹具，在 build/workflow-bench 中保存报告。四档为小件、32 部件替身、256 部件场景、2700 帧时间轴。加载阶段衡量脚本求值及时间轴编译；交互阶段衡量部件平移及网格诊断或全骨架逐帧采样，不是 UI 输入到屏幕的端到端延迟。每档默认预热两轮再统计 15 轮，按阶段记录每操作墙钟、CPU 的中位数/P95 及轮询观察到的最大常驻内存（不是精确内存高水位）。
- 选择同平台、同夹具的报告作为 `-Baseline PATH`，用 `-MaxRegressionPct 20` 设相对阈值。报告将超过阈值及最小采样噪声的项目列入 over_budget 并非零退出。不会自动建立、更新或跨平台套用基线。

## 可取消构建

```powershell
vbuilder-cli project build P.vproject --job stage1 --out build/delivery
# 另一终端查询；如需取消：
vbuilder-cli project progress build/delivery stage1 --json
vbuilder-cli project cancel build/delivery stage1 --json
# 仅当 phase 已变为 canceled，使用同一批输入、参数和目标目录：
vbuilder-cli project build P.vproject --job stage2 --continue-from stage1 --out build/delivery
```

任务 ID 为 1–48 个小写字母、数字、下划线或短横。预检之后才在目标目录的 `.vbuilder/jobs/` 建立新记录；不传 `--job` 没有进度文件。按输出对象/产物逐步写入检查点：`completed/total` 仍是已完成源数，`artifacts` 是已验证产物前缀（可停在某个源的中间对象），glTF 与其 BIN 作为一对原子记录。staging 阶段在每件产物前后协作检查取消与超时：取消当前尚未验证的暂存目标并清理已写出的暂存文件，保留此前已验证步骤的不可变版本与检查点；进入 publishing 后不再中断。取消或超时不会替换交付清单或兼容路径，释放写入锁；`phase` 为 `canceled`（取消）或 `timed_out`（超时/测试注入）。用新作业 ID 加 `--continue-from` 续作时，`continued` 是复用的已验证产物数，只从同一计划摘要、身份/散列/格式回读均一致的前缀继续，跳过已完成对象与源，仅补齐缺失产物并保持重试幂等；gltf 与 BIN 不允许从半个配对续作。不接受 failed、done 或崩溃留下的 staging 冒充可续作作业。状态写入失败时以交付清单为准。

## 恢复扫描、跨窗口同步与 glTF 场景分析

- `project recover P [--apply]` 扫描历史事务标记、发布标记、构建作业与临时残留；默认只读。`--apply` 只在确认事务已提交后清理意图标记，不删除暂存目录、作业记录或用户文件。详见[恢复与跨窗口同步](recovery.md)。
- `project sync ...` 用 `.vbuilder/leases/` 记录各窗口基线与写入声明，外部改动或另一窗口占用时返回 `E_CONFLICT`/`E_BUSY`，必须显式 `rebase` 或合并后再写。
- **发布时占用保护**：`project sync guard P --window W --token T --target NEW.vproject --json` 在不创建文件的前提下复核声明基线并探测目标锁；`project sync publish P --window W --token T --target NEW.vproject --from BODY --json`（API `ProjectLease.publish_new`）在声明的目标路径独占锁内重读声明、基线和目标存在性，再用不覆盖写入创建新文件。两个顺序竞争写入者只有第一个成功，后到者得到 `E_EXISTS`；另一进程/线程持锁时得到 `E_BUSY`，声明过期或工程基线改动得到 `E_CONFLICT`，过期预览不会覆盖赢家。`project build` 发布清单时同样重查活动写入声明（`E_BUSY`），构建锁被占用返回 `E_BUSY`，预检后输入、清单或目标变化返回 `E_CONFLICT`。
- 空清单（`sources:[]`、`sceneSources:[]`）现在可打开并进入空工程工作区：不放置示例角色，`status` 给出 `no_sources` 阻塞与 `add_or_link_source` 建议，`next=add_source`；`project link --add-scene REL` 可补入首个源。
- 静态 glTF/GLB 导入报告加入 `gltf_scene`：保留节点父子、局部/世界矩阵、材质槽与共享网格实例分组作为来源记录；显式 `--images` 时校验并复制外置 PNG/JPEG 到工程相对目录。见 [glTF 场景分析](gltf-scene.md)。

## 升级与兼容样例

- 旧工程：`project migrate OLD --dry-run` 预览 `.project/0`/`vbuilder.project/0` 到 `vbuilder.project/1` 的入口/场景声明与未知字段保留；确认后用 `--expect-source SHA -o NEW.vproject` 写入同目录新文件，原文件不动。`--expect-source` 不匹配返回 `E_CONFLICT` 且不创建目标。未知高版本（如 `vbuilder.project/99`）只读返回 `E_SCHEMA`/`read_only:true`，不解释不覆盖。
- 旧动作包：仍读取 `vbuilder.motion/1` 的 4 列关键帧；缺少 `version`/`fallback` 等新可选字段不阻止安装或静态预览（默认版本 1.0.0），原文件不改写。
- 旧扩展配置：`vbuilder.preferences/0` 可通过 `StudioPacks.preferences_migration` 只读预览迁移为 `vbuilder.preferences/1`，读取时在内存迁移并在下次保存写回；`vbuilder.workspace/0` 可用 `StudioAudit.preview_restore` 或 `studio restore FILE --dry-run` 预览，不写偏好；未知高版本返回 `E_SCHEMA`/`read_only`，原文件保持字节不变。
- 取消/超时/回滚：插件任务取消、超时或发布失败不发布暂存文件，发布失败恢复已覆盖目标（`rolled_back:true`）；旧工程/配置预览、`studio restore --dry-run` 与过期预览提交都不修改原文件。

## 同源显式别名（sourceAliases）

默认行为不变：同一源文件（按大小写、斜线、重复分隔符和单点目录规范化后相同）在 `sources` / `sceneSources` 中重复声明，或跨角色重复声明，仍直接拒绝并返回 `E_SOURCE_CONFLICT`。若确实要把同一脚本声明给多个角色或输出，可在 `vbuilder.project/1` 顶层加入 `sourceAliases` 数组，显式给出每一份声明的别名。

```json
{
  "schema": "vbuilder.project/1",
  "name": "prop",
  "sources": ["models/prop.vbuilder", "models/prop.vbuilder"],
  "sceneSources": ["models/prop.vbuilder"],
  "sourceAliases": [
    { "source": "models/prop.vbuilder", "role": "sources", "alias": "prop_plate" },
    { "source": "models/prop.vbuilder", "role": "sources", "alias": "prop_alt" },
    { "source": "models/prop.vbuilder", "role": "sceneSources", "alias": "prop_scene" }
  ],
  "outDir": "dist"
}
```

- 每条形如 `{"source": REL, "role": "sources"|"sceneSources", "alias": ALIAS}`，只允许这三个字段且都为字符串。`source` 必须是已声明的工程相对 `.vbuilder`/`.vb` 文件；`role` 必须确实声明了该源。同一 `(source, role)` 的多条别名按 `sourceAliases` 数组顺序依次绑定到该角色数组中的声明顺序；不同角色分别绑定。
- 别名格式为 1–64 个字符 `[A-Za-z_][A-Za-z0-9_-]*`，不含路径分隔符、点号、空格或保留设备名（`con`、`nul` 等），并且全局大小写不敏感唯一。
- 重复声明必须全部带别名；单次声明可以省略别名（沿用旧词干命名），也可以显式给一个别名（改用该别名命名）。`sourceAliases` 不能多给、少给或指向未声明源。
- 产出文件名以显式别名作为基名：上例得到 `prop_plate.glb`/`prop_plate.png`、`prop_alt.glb`/`prop_alt.png`、`prop_scene.glb`/`prop_scene.png`；`--gltf` 追加同名 `.gltf` 与 `.bin`，`--events` 追加同名 `.events.json`。未声明别名的源保持原词干命名（如 `prop.glb`）。
- 校验错误：`sourceAliases` 非数组、行非对象、缺字段/未知字段/非字符串、未知角色、`source` 含 `..`/绝对路径/盘符或不是 `.vbuilder`/`.vb`、引用未声明源、别名格式非法，都返回 `E_MANIFEST`；别名大小写碰撞、同源别名数量不符、同源重复声明缺少别名（默认拒绝）返回 `E_SOURCE_CONFLICT`。别名与其他源输出或纹理目标重名仍由统一计划返回 `E_OUTPUT_CONFLICT`；任何冲突都在 status/check/build/dry-run 写入前发现，不会静默覆盖。
- 同一文件声明多次时，`assetLinks`、`activeScene`、`defaultAsset` 仍按源路径引用；`status.activeAlias` 报告活动入口绑定的别名（若声明了别名），`sources[]` 与 `plan.inputs[]` 同时带 `source`/`path`、`role`、`alias`，`plan.outputs[]` 与交付 `artifacts[]` 带 `source`、`role`、`alias`、`leaf`。`status`、`check`、`build --dry-run` 与正式 `build` 共用同一 `vbuilder.project.plan/1`，`plan.sha256` 稳定包含别名身份；`--only REL` 可按源路径或显式别名选择单个声明。只读查询与检查不会改写清单或源脚本，构建只写输出目录。

### 2027-01-01 · 项目交付路径与字节定向验收（macOS arm64）

```powershell
pwsh -NoProfile -File scripts/test-project-delivery-custody.ps1 -Binary build/bin/vbuilder-cli
```

官方 Wang 1.1.0，锁定依赖不变；最终所有权检查 11,170 函数 / 557 模块、0 诊断；一次 hosted CWANG=1 native CLI 构建，plugins off（26,754,024 bytes，SHA-256 `f26eb6f998c0b51e3c3f6e45a5b1cd892c929b3d9ebc599ebf562c0062c0d493`）。真实 `project build --no-render --gltf` 产生 ` lead.glb`、` lead.gltf`、`~20lead.gltf.bin` 三种产物（保留旧的前导空格与 BIN 编码命名）；内部交付审计及独立两份字节/散列核对成功。纠正夹具对 BIN 命名的错误预期后，用原二进制完成 17/17 项断言：固定原始清单散列与精确 6,764 字节预算、预算/散列/伪造同散列外部路径/非法版本/重复项预检拒绝（未启动产物检查），外部自有哨兵不变，同长度篡改、缺失版本产物、符号链接版本目录以及只读快照。八条 stderr 是预期拒绝诊断。成功 JSON 发出后，PowerShell 包装器仍保留最后一个预期失败命令的退出码；测试末尾显式成功退出修正这一包装问题；独立无产品执行的 PowerShell 小夹具证实正常收尾 exit 0、异常收尾 exit 1，未重跑已通过的产品检查。初次 strict 仅因错误回执助手返回借用对象被拒，改为调用者返回自有对象后通过；没有另一次 native 构建。未验 Windows、CWANG=0 整套原生应用、GPU、全量套件或发布，不承诺并发文件系统快照。

### 2027-01-01 · 构建缓存预检定向验收（macOS arm64）

```powershell
pwsh -NoProfile -File scripts/test-project-cache-custody.ps1 -Binary build/bin/vbuilder-cli
```

官方 Wang 1.1.0、锁定依赖不变；所有权检查 11,176 函数 / 558 模块、0 诊断；一次 hosted CWANG=1 native CLI 构建、plugins off（26,773,000 bytes，SHA-256 `cbddacf53528e3be6f53338290af32c6f3087dc980c68a9034c3f0f26abedee9`）。9/9 项真实定向检查通过，包装器 exit 0，stderr 两条为预期的 `E_OUTPUT_CONFLICT`。先真实构建 GLB/glTF/BIN 三件产物，再预演三件精确缓存命中且计划 SHA 不变；同长度篡改与缺失 GLB 缓存均为普通未命中，另两件 glTF/BIN 仍跳过；链接缓存叶在预演时拒绝，链接版本目录在真实 build 规划阶段拒绝，未进入发布，原清单与版本目录列表不变。恢复夹具的故意改动后所有文件散列与原快照一致，临时夹具清理完成。未重放旧验收、未测试 Windows、完整 stock-native 应用、GPU、渲染、崩溃持久性或敌对并发文件系统快照。
