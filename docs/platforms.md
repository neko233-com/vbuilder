# vbuilder 构建平台

支持 Windows x86_64 和 macOS arm64，不构建、发布或验证 Linux 目标。

| 产物 | 源入口 | 默认模式 |
|---|---|---|
| `build/bin/vbuilder[.exe]` | `src/gui.wang` | 纯 AOT 桌面；Windows 使用 GUI 子系统，DX12 / Metal 负责原生呈现 |
| `build/bin/vbuilder-cli[.exe]` | `src/main.wang` | 纯 AOT 无头工具；无需初始化窗口或 GUI 依赖 |

## macOS 安装包

默认桌面构建生成 `build/dist/VBuilder-<版本>-macos-arm64.dmg` 和同名 `.sha256`。打开镜像，把 `VBuilder.app` 拖入“应用程序”，然后推出磁盘。内置 CLI 位于 `/Applications/VBuilder.app/Contents/MacOS/vbuilder-cli`。运行应用无需安装 Wang。

`scripts/package-macos.ps1` 可单独封装已构建的纯 AOT 程序。脚本检查架构与版本，打包应用图标和第三方声明，校验压缩镜像，再只读挂载、复制到隔离目录、检查签名并运行编辑器版本查询与 CLI 规范查询。验证成功后才替换同版本文件。当前使用本地临时签名，未进行 Developer ID 签名或 Apple 公证。

日常只编译时用 `-SkipPackage`。`-SkipTests` 保留打包和安装检查。仅 CLI、混合插件模式、字节码和 Windows 构建跳过 DMG。发布链在 macOS 上也会验证 DMG，并把文件名和校验值记入清单。

## PowerShell 7

```powershell
# 可用 -WangExe 或 WANG_EXE 指定已经验证的 Release 编译器
pwsh -NoProfile -File ./scripts/build.ps1
# 仅构建 CLI，跳过 GUI 依赖解析；-SkipTests 仍执行 spec 冒烟
pwsh -NoProfile -File ./scripts/build.ps1 -CliOnly -SkipTests
# 在 macOS 上用 Wang 的 PE 链接器构建 Win64 CLI
pwsh -NoProfile -File ./scripts/build.ps1 -CliOnly -Target windows -SkipTests
```

默认使用 PATH 中全局安装的 `wang`。可用 `Get-Command wang -CommandType Application` 查看位置。显式指定时按 `-WangExe`、进程 `WANG_EXE`、Windows 用户级 `WANG_EXE` 的顺序解析，路径无效直接报错。构建、测试和发布共用 `scripts/resolve-wang.ps1`。

macOS 使用 `~/.local/share/wang/versions/<版本>` 管理编译器和同版 `libwang_host.dylib`，由 `~/.local/bin/wang` 链接到 `~/.local/share/wang/current/wang`。可用 `wang update --list` 查看活动版本。本机的标签版安装还包含 `current/docs/language-reference.md` 和 `current/docs/style-guide.md`。格式化、语言服务和所有权检查分别运行 `wang format`、`wang lsp` 和 `wang check`。
源码使用 `const` 声明和 PascalCase 注解。请安装 [Wang v1.1.0 macOS arm64](https://github.com/neko233-com/wang-mig/releases/tag/v1.1.0-macos-arm64) 或更高的正式标签版本。用 `wang --version` 核对编译器版本，用 `wang refactor migrate-syntax File.wang` 预览旧源码迁移。脚本语言 `.vbuilder` 仍用 `let`。

Wang `v1.0.10` 支持由 3 到 8 个 `int32`、`uint32`、`float32`、`int64` 或 `uint64` 字段组成的宽局部值结构。按声明顺序自然对齐后，总大小须为 20 至 32 字节，对齐为 4 或 8 字节。只在同步普通函数内部构造、读取和整值复制或替换，各副本独立。跨函数传参、返回、嵌套、泛型、全局变量、集合、异步与 FFI 均不支持这种布局。

CLI 和桌面共用 OpenSpine 采用的 [wang-av](https://github.com/neko233-com/wang-av/tree/v0.15.0) 框架，锁定 `v0.15.0` 和传递依赖。首次手动运行检查或原生测试前，设置 `$env:CWANG=0`、`$env:WANG_HOME="$PWD/build/wang-home"`，执行 `pwsh -NoProfile -File scripts/resolve-packages.ps1`。构建脚本会自动恢复依赖，只有冷缓存需要联网。PCM16 检查、编码和波形用标准库 `Wav`。音轨解码和重采样用 [wang-audio v0.27.0](https://github.com/neko233-com/wang-audio/tree/v0.27.0)，内存 MP4 顶层盒及 AVC 参数集解析用 `Av`。可编辑浮点音轨、片段时间表、I_PCM/P_Skip 图像和 ipcm 交付约束留在 Film 层。

桌面依赖 `wang-gui` 的 `v0.7.0` 标签。`wang.lock` 保留该标签解析出的提交供完整性检查。在 macOS arm64 上使用分平台正式版 Wang `v1.1.0-macos-arm64`（`bebbe160bc9efd292821e17ca1ce5c0285b776d4`）和同一提交的文档。Windows x64 尚待对应正式包。新版要求模块键和别名使用 PascalCase。首次直接检查 GUI 前运行 `pwsh -NoProfile -File scripts/stage-imports.ps1`。构建脚本会自动执行这一步，从锁定提交读取源码，只在 `build/gui-source/` 中迁移导入。BlackEngine 适配器保留原始和编译输入两份 SHA-256。

视频、glTF、角色清单和 Blender 字典共用 Wang 文件句柄，单次读取和 SHA-256 更新不超过 1 MiB。短片拼接在内存中检查帧表和 NAL 数据，锁定输出目录后独占写入新文件，最大 8 MiB。更大的流式写入仍需平台后端。

### 原生后端选择

优先用 `CWANG=0`，包括该模式支持的 FFI。`CWANG` 只说明编译链接模式。应单独核对 FFI 接口和 ABI 支持、外部工具链依赖、插件宿主需求。仅当生产最合适的接口在当前正式版和目标平台确需 1 时显式选用，升级后重新验证。当前完整应用的窗口、GPU 和媒体服务使用动态 `Ptr.Call*`，因此构建脚本默认选择 1。显式设置的 0 或 1 对应用优先，失败后不自动换模式。脚本结束时恢复调用方的 `CWANG`，包括报错退出时。两者均默认编译纯 AOT 并关闭插件。

Wang 1.1.0 的 `Ptr.Call*` 需要 1，`Sys.Gui*` 离屏表面需要 0。离屏测试和 BlackEngine 轮廓比对单独构建。独立测试结果只代表各自后端。验收报告保留实际编译模式，并分别核实运行时计算、窗口呈现、引擎导入与帧回读。已有历史记录保留原版本和模式。

运行 `pwsh -NoProfile -File scripts/check-wang-syntax.ps1` 可只读检查仓库内的 Wang 源码。脚本逐文件比对全局编译器的迁移预览，能识别 `@Test` 和 `@Editor.Button` 各段的大小写，也会检查 `const` 绑定。注释和字符串内容保持原样。该检查不覆盖类型、所有权或原生执行。

安装 Wang 后，常规编辑和导出不需要外部 DCC；从源码首次构建 GUI 需要取得锁定包。

`-WithGui` 仅用于兼容旧调用；默认已构建 GUI。`-Plugins` 仅对本机 CLI 开启混合 AOT。
构建脚本将两个入口分别暂存，避免同包同名产物覆盖。在未设置 `WANG_HOME` 时默认使用
`build/wang-home`。空缓存由 `scripts/resolve-packages.ps1` 在 `build/` 下的临时目录精确安装。脚本先用 `--install --commit --reachable` 确认锁定的分支提交可达，再安装正式标签。核对依赖图后，按 Wang 写出的选择器标识填入项目缓存。已有仓库只补取缺少的锁定对象。最后由 `wang get .` 离线核对，项目的 `wang.lock` 保持不变。

跨目标输出在 `build/<target>/bin/`，跳过不能在宿主执行的检查。必须在目标平台重新执行
[测试流程](testing.md)，跨编译成功不等于在目标平台做过 GUI 或游戏运行验收。


### Windows 开发验证

共享材质读取使用 `wang-gltf`。依赖锁保留审核过的完整提交；冷缓存安装在临时工程中先按分支恢复精确提交，再使用同一份锁解析标签和直接分支依赖。正式工程的锁不得随分支更新漂移。

手动运行 [Windows x64 工作流](../.github/workflows/windows-native.yml) 会从同一提交交叉编译纯 AOT CLI 和桌面程序，校验散列后在 Windows x64 上执行。验证项包括桌面版本入口、LSP 子进程、6 个 Shader Model 5 内核编译、露弥动画导出和角色转头时的着色变化。中间文件保存一天，不产生安装包。

托管实例只有 Microsoft Basic Render Driver 时，严格 GPU 请求必须失败。此时角色测试显式选 CPU，内核编译通过也不能证明硬件执行。带硬件的 Windows 主机应执行 `pwsh -NoProfile -File scripts/test-character-shading.ps1 -Binary ./build/bin/vbuilder-cli.exe -Device gpu`，另行核对 D3D12 窗口、D3D11 计算和引擎回读。

## 发布候选与跨平台夹具（VB-045/046/189/190/200）

新增纯 PowerShell 7 脚本（无 Python，临时产物全部位于 `build/`）：

- `scripts/compare-platform-samples.ps1`：在 CLI 二进制上运行固定 19 个样例（geometry / examples / characters / game project / project build），记录 SHA-256、精确字段、浮点数值与容差、相对仓库的归一化路径，并可与 `-BaselinePath` 基线做差异比较。默认报告 `build/release-fixtures/platform-samples-<platform>-<arch>.json`。缺少 macOS arm64 基线或非 Windows 主机时在报告中写入 `unverified_environment`，不会伪造跨平台通过；`-SelfTest` 为 7 项纯 PS 自检。
  ```powershell
  pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -Binary ./build/bin/vbuilder-cli.exe
  # 另一个目标平台生成基线后对比：
  pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -BaselinePath ./build/release-fixtures/platform-samples-macos-arm64.json
  ```
  参数：`-Binary`、`-ReportPath`、`-BaselinePath`、`-ToleranceAbs`、`-ToleranceRel`、`-WorkDir`、`-KeepWork`、`-SelfTest`。
- `scripts/test-release-chain.ps1`：复制已构建的纯 AOT CLI+GUI 到自包含 `release/` 目录并写 `release-manifest.json`，检查体积（≥1 MiB），在隔离工作目录、清空环境（无 `WANG_EXE`/`WANG_HOME`、最小 PATH）中运行 `spec`、`verify`、`eval`+PNG 渲染、`export` GLB+manifest、GUI `--capture` BMP。可用 `-Target` + `-WangExe` 触发 CLI-only 跨构建检查（不联网，编译器缺失记录为 untested）；跨目标二进制不在目标 OS 执行。默认报告 `build/release-chain/release-chain.json`；`-SelfTest` 为 5 项纯 PS 自检。
- `scripts/engine-fixture-report.ps1`：见下方「引擎导入和首帧」。不加 `-ReviewedFixture` 只探测，不启动引擎、不执行夹具命令。自检 `-SelfTest` 使用合成输入，不代表引擎实测。
- `scripts/release-candidate.ps1`：每套件使用全新空 `VBUILDER_HOME` 与工作目录，报告写入 `build/release-candidate/<run>/report.json`，含分项状态及引擎明细。所有模式都不自动批准角色评审。
  - `-Mode Full`：所有权、构建、Quick/Native/Geometry、工作室与桌面、能力文档、卫生、短 soak、引擎、平台样本和发布链。可附加 `-Rebuild`。未传 `-ReviewedFixture`、缺少引擎或只有部分证据时，引擎套件为 `untested`，**完整验收不通过**。
  - `-Mode Limited`：不跑 Geometry，soak 两轮；`ok` 只表示没有已执行的检查失败，`full_suite_run_complete=false`。缺项仍计入 `untested`。
  - `-Mode SelfTest`：只查运行器/报告逻辑。

### 引擎导入和首帧

```powershell
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1
# 仅在操作者确认回归资产通过美术评审后：
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1 -ReviewedFixture -OnlyEngine blackengine -BlackEngineImportOnly
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1 -ReviewedFixture -OnlyEngine blackengine -RequireComplete
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1 -ReviewedFixture -UnityPipeline
pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Full -ReviewedFixture -UnityPipeline
```

可在下方导入诊断命令中追加 `-BlackEngineMasks`。VBuilder 将 BlackEngine 的 CPU 蒙皮结果从正面、侧面和斜向投影，使用 Wang 的 [WGDL v2](https://github.com/neko233-com/wang-gui/blob/5b7ef5e224f224d157bd3d6e689634d22bb07b38/drawlist/TextureProviderV2.md) 离屏接口在 GPU 绘制三角形轮廓。按平台请求 Metal 或 D3D12，后端不可用时失败。每个角度对行走角色回读 17 次、对护腕回读 7 次 512×512 RGBA，逐帧与编辑器独立投影计算交并比，最低要求 0.995。每个角度还须有至少四种不同的轮廓。静态关卡 Meridian Court 另有三个角度，分批绘制并保留前一批的覆盖。BlackEngine 导入 1,277 个场景实体和 23,748 个三角形，逐面角核对世界坐标，并检查 GLB 携带的碰撞盒、门洞、楼梯与步行图。`court.physics` 使用 BlackEngine `Physics3d` 的 1,007 个静态刚体检查节点、路径中点、36 级踏步与门洞内外的支撑面。适配器按角色高度筛选碰撞盒，使用引擎 `StaticSweep` 检查双向净空及门框接触，并在验证后的交付图上遍历 27 个节点。该测试没有运行引擎导航控制器。结果位于 `offscreen_masks`。该诊断仅验证离屏三角形覆盖，不验证深度、材质、计算着色器、桌面窗口或引擎运行帧。

导入诊断的 `court_frames` 使用 BlackEngine 的 `Pipeline.RenderOrtho` 在 CPU 绘制角色和庭院。适配器逐帧平移跟踪相机，让 17 个行走姿态依次经过三处门洞和两根立柱。每帧分别绘制两层，再按两种顺序共用深度缓冲，逐像素比较最近面的颜色与深度。位置偏移由用例指定，不能用于衡量步幅或根运动。这里的 CPU 数据和下方 GPU 离屏覆盖均不满足 Vulkan 运行帧门禁。

护腕用例由 `integration/GearReference.wang` 从绑定数据和原始动作独立计算参考位置，同时导出带两个关节、双四元数修正和单帧扣件形变的 GLB。适配器用 BlackEngine 的 glTF 访问器解码 6 个形变目标和两块 UV 之间的 8 个共享顶点，按权重在绑定空间应用位置增量，再交给 BlackEngine 蒙皮。7 个非等间隔采样共检查 2,016 个三角形角点，误差须小于 0.000001 米。报告中的 `guard` 和 `offscreen_masks.guard` 不代表引擎自行播放形变轨或读取贴图。

`-BlackEngineImportOnly` 仅用于内置 BlackEngine 适配器。它校验新烘焙的 GLB、骨架、比例、根运动和 CPU 蒙皮数据，写入 `import.json` 后退出。内置适配器单独编译 `integration/WalkReference.wang`，从 `human_180.vbuilder` 和原始动作生成参考位置。BlackEngine 从 GLB 读取 17 个采样时刻，对照 84,660 个三角形角点位置，其中 31,212 个来自挂点。`max_position_error_m` 和 `max_socket_error_m` 均须小于 0.00001 米。此检查不覆盖采样点之间的插值。成功时 `import_verified=true`，`runtime_verified=false`，引擎整体验收仍为 `untested`。此模式不输出帧，也不能通过 `-RequireComplete`。

`-OnlyEngine` 可选 `all`（默认）、`blackengine`、`unity`、`unreal`。脚本在 `build/engine/<run>/<engine>/` 从 `examples/characters/human_180.vbuilder` 重新烘焙 `walk`，不接受旧资产或旧帧。可用 `-Binary`、`-WangExe`、`-BlackEngineRoot`、`-UnityRoot`、`-UnrealRoot` 指定本机工具或引擎。单适配器超时 `-TimeoutSec` 默认 360 秒。

- **BlackEngine** 从相邻仓库只读暂存 wang-gltf、Skin 和 Pipeline。纯 AOT 消费 GLB，检查关节、材质、根键路径、事件字段、CPU 蒙皮和正交参考。macOS 将引擎求值后的顶点写入 BE2 布局，使用播放器的 `MetalPages`、深度附件和锁定的 wang-gui Metal 场景，等待命令完成后读取 BGRA 像素。Windows 使用 Vulkan `GpuScene.SceneFrame` 和深度补偿绘制流，得到黑底平面基色。两条路径都用独立参考检查首帧。macOS 还复用同一离屏目标，逐帧比较 17 个走路姿势和 7 个护臂变形姿势的引擎 CPU 与 Metal 轮廓，检查闭环、帧摘要和提交顶点数。
- **Unity**：隔离工程用 Editor ModelImporter 导入 FBX，支持旧版 Library/Artifacts + binary2text 和新版 DataStore；后者仅有日志与 ImportResultID 不能排除空模型，须通过 Pipeline 读取实际资产。默认只导入；`-UnityPipeline` 允许在临时工程用官方 `com.unity.pipeline` 1.2.0 包及本地 Unity CLI（实测 1.1.0），进入 [Play Mode](https://docs.unity3d.com/cn/2023.2/Manual/GameView.html)，检查姿态、渲染后端、相机回执。需要有效许可，可能通过 UPM 下载依赖。Unity 7 还从 Editor 内置空白 URP 模板暂存 GraphicsSettings、QualitySettings 和对应渲染资产。旧版 binary2text 路径仅做解析器自检；Play Mode 不代表独立 Player 已构建。
- **Unreal**：空白内容工程执行 [ImportAssets](https://dev.epicgames.com/documentation/unreal-engine/API/Editor/UnrealEd/UImportAssetsCommandlet)；检查日志和新包内 SkeletalMesh、Skeleton、AnimSequence 注册记录，只读可用指标。NullRHI 不产生游戏帧。只有同时传入 `-UnrealLevel <VBFirst.umap>` 与由操作者独立审核的 `-UnrealLevelSha256 <64位十六进制>` 才启用 `-game` 关卡拍摄。两参数也适用于 `release-candidate.ps1`。只复制该文件到隔离工程，不打开原项目，不把关卡内脚本当作指令；禁止传入来源不明或未经审核的地图，摘要核对不证明内容安全。

UE 夹具要求：手工预审的无脚本单文件 `/Game/VBFirst`（≤16 MiB、非分区、不含蓝图、流送或外部资产）。只引用首次导入后核对过确切名称的 `/Game/VBuilder/` 内唯一 SkeletalMesh 和 AnimSequence，使用原生 SkeletalMeshActor、AnimationSingleNode，关闭 Playing，SavedPosition=0。唯一自动激活的正交 CameraActor 坐标 (-300,0,90) cm，旋转零、OrthoWidth 136.6667 cm；纯背景、演员朝向匹配固定机位。启动后核查组件、实际 ViewTarget、RHI 和 HighResShot 首帧；证据不足不得宣称运行时通过。

默认报告 `build/release-fixtures/engine-fixtures.json`（可指定 `build/` 下 `-ReportPath`）；启动日志在 `build/release-fixtures/engine-logs/`。分别检查 `import_verified`、`runtime_verified`、`frame_compared`、`missing_metrics`、`status`。失败或超时非零退出；仅有未测时默认 `ok=true, complete=false`，`-RequireComplete` 则非零退出。这里的 `complete` 仅针对所选目标。导入后 GPU 失败可保留导入证据，整体仍失败。

首帧只采样 `walk` 0 秒，640×960、[固定机位](delivery.md)。适配器退出后才由 CLI 从同一场景的 GLB 产生参考帧、像素差及热图。`frame_comparison.within_profile` 表示 MAE ≤1 且 RGB(A) 最大通道差超过 8 的像素 ≤1%；CPU 参考须满足。GPU 以独立 Wang 轮廓 IoU ≥0.95 检查几何（分别按左上角 RGB 容差 4 取背景，拒绝空图及 ≥99% 前景），颜色差值独立保留。通过不代表画风、材质、动态事件派发或游戏主机全部一致。

**接入本地可信适配器**：可用 `-<Engine>FixtureCommand` 或 `VBUILDER_<ENGINE>_FIXTURE_CMD` 替代内置实现。它是从仓库根运行的 pwsh 7 命令，须仅来自已审查的本机配置，不要内嵌口令。适配器读 `VBUILDER_ENGINE_ROOT/EXE/VERSION` 及 `VBUILDER_FIXTURE_WORK/ASSET/CLI`（斜线表示同前缀的不同环境变量）。点入 `scripts/engine-fixture-adapter.ps1`，用实测数据调用 `Write-EngineEvidence -EngineLog <日志> -Imported -Metrics <字典> -Reason <说明>`；真实 GPU 路径还需 `-Runtime -Backend vulkan|metal|d3d12|d3d11 -Frame <PNG>`，CPU 图仅用 `-CpuFrame`。文件路径均相对本次 WORK。指标键为 `height_m`（含挂点，1.75–2.05 m）、`bones`（与烘焙相同）、`materials`（正数）、`root_motion`、`events`（记录具体测量或实际缺失，不编造事件）。不支持的字段填 null，不能宣称全通过。

退出码 0 本身不算通过。父进程核验 `vbuilder.engine-evidence/1` 的随机 nonce、版本、资产 SHA-256、日志和 PNG 摘要。不接受旧回执、路径越界、关联文件变动或 GPU 图与 CPU 图字节相同。适配器本身属于可信代码，这些校验不能鉴别恶意程序伪造的声明。

### 新引擎夹具实测范围

- 开发诊断可运行 `pwsh -NoProfile -File scripts/engine-fixture-report.ps1 -SourceCli -ReviewedFixture -OnlyEngine blackengine -BlackEngineImportOnly`。该模式用当前 Wang 的 `run src/main.wang` 生成资产，导入程序独立执行纯 AOT 编译。完整帧程序仍使用同一份导入逻辑。开发报告使用 `vbuilder.engine-fixtures.development/1`，`complete` 固定为 false，不能与 `-RequireComplete` 或 `-Binary` 同用。
- macOS arm64、Apple M4、Wang 1.1.0、`CWANG=1`，BlackEngine `MetalPages` 在庭院中复用 1,277 个实体。17 个机位各用两种顺序绘制角色与建筑，角色可见掩码完全一致。相对引擎 CPU 参考，总交并比为 99,893 / 100,282，柱后最小单帧交并比为 568 / 707。389 个像素的差异都在一像素边界内。测试要求总交并比至少 0.995，边界外差异为零，且 CPU 判为遮挡的位置至少 98% 读回建筑标记。这里检查深度和遮挡，材质效果另行验收。
- macOS arm64、Apple M4、Wang 1.1.0、`CWANG=1`，BlackEngine `MetalPages` 离屏 24 次回读通过。走路序列最小 IoU 为 0.999972，16 个不同画面，首尾摘要一致。护臂 7 个姿势各不相同，最小 IoU 为 0.999989。以下是首帧数据。引擎提交 4,980 个顶点，覆盖 181,437 个像素，和引擎 CPU 轮廓的 IoU 为 0.999978。相对独立 CLI 参考，640×960 画面中 8 个像素超出容差 8，平均绝对误差 0.119485。引擎使用 CPU 蒙皮，Metal 绘制。此处只选择了 BlackEngine。
- macOS arm64、Wang 1.1.0、`CWANG=0`、源码 `cf7fc58`。BlackEngine 开发验证重新导入角色、护臂与庭院，执行 98 条地面射线、20 条平台射线和 202 次扫掠。17 帧 CPU 遮挡复核通过，共 40,127 个遮挡像素。独立 Metal 表面回读 75 张轮廓。未验证 Vulkan 运行帧和桌面窗口。
- macOS arm64、Wang 1.0.11、`CWANG=0`、BlackEngine `v0.4.12-22-g07ac032d`。源码 CLI 生成的 walk GLB 由原生导入程序读回 21 骨、23 材质、1,660 三角形，高 1.9638 m。CPU 蒙皮移动 4,872 / 4,980 个顶点，根路径 0.04 m，净位移 0。首帧程序通过所有权检查，原生编译仍受图形模块中 `Ptr.Resolve` 限制。Unity 2022.3.51f1 无有效许可，未检测到 Unreal。
- macOS arm64、BlackEngine `v0.4.12-22-g07ac032d`、Wang 1.0.10、`CWANG=0`。仅导入模式通过所有权检查，`walk` 实际读回 21 骨、23 材质、1,660 三角形，高 1.9638 m。CPU 蒙皮后 4,980 个顶点中有 4,872 个发生位移，根路径 0.04 m、净位移 0。未检查首帧或 GPU。Unity 2022.3.51f1 无可用许可证，未取得导入凭据。未检测到 Unreal。

- Windows x64、BlackEngine `v0.3.0-273-gcf805c3`、RTX 5070 Ti：`walk` 实际加载 21 骨、23 材质、1,660 三角形，含挂点高 1.9638 m。根键总路径 0.04 m、净位移 0，未发现事件字段。Vulkan 离屏首帧与 CLI GLB 回读的轮廓 IoU 0.999978，GPU 平涂与参考色差 MAE 29.38（`within_profile=false`）；灯光 CPU 对照 MAE 0.000255。顶部挂点在固定画幅边缘有裁切。
- BlackEngine 适配驱动的实际 AOT 执行与静态所有权检查分别报告。这次未修改的引擎源码有 113 条、Wang 标准库 4 条所有权诊断，新增驱动无诊断；见 `evidence.metrics.ownership_ok=false`、`check.log`。不据此宣称整个引擎通过了所有权检查。
- Unity `7000.0.0a21` + 官方 Pipeline 1.2.0 和 Editor 自带 URP 17.7.0：在隔离工程的 D3D12 Play Mode 加载同一动作的 FBX，读回 21 骨、23 个蒙皮渲染器和 4 个材质，Mesh.bounds 合并高 1.9638 m。walk 长 1.1 秒，髋部 Y 键 0.89–0.9 m，AnimationClip 事件数 0。首帧轮廓 IoU 0.960290、色差 MAE 10.1555（`within_profile=false`）。未验证独立 Player。
- 上述 Windows 主机未检测到 Unreal Editor，仅通过夹具解析自检，未验证真实导入及游戏帧。

### 2026-12-29 macOS arm64 全量原生回归与已知限制

- Wang `1.0.10` 全局正式版、锁定 wang-gui `0.7.0`；纯 AOT CLI/GUI 构建与 Windows x64 交叉编译通过。全量原生测试循环 225 个 `*.test.wang` 中 224 个通过，新增/修改功能对应测试全部通过；真实 Metal 计算后端 `Apple M4` 与 CPU 蒙皮最大位置误差 4.4e-6 m（`vbuilder gpu audit --json`）。
- **既有失败（非本轮功能）**：`tests/assets_import_cli.test.wang` 的 5 个用例各自单独通过，但同时在一个 macOS arm64 原生 AOT 进程中执行时偶发 `SIGSEGV`（在 `HEAD` 原始文件上复现），属 Wang 1.0.10 AOT 代码布局/运行时问题；`ExchangeImport` 与 `ResourceIndex` 本轮未改动。另有 `tests/project_alias.test.wang` 与 `tests/project_jobs_history.test.wang` 曾因 README 图片刷新而读取已删除的 `demo/screenshots/game.png`；已改用仓库内提交的 `demo/screenshots/subdiv-box-l2.png` 夹具并恢复 4/4 与 8/8 通过。`assets_import_cli` 的崩溃与 Wang 无 GC 环境下内部类/嵌套对象图的原生 AOT 指针生命周期有关，单用例、不同函数布局下可稳定通过或稳定复现，无法通过本地测试拆分可靠规避；修复需上游 Wang AOT 编译器/运行时处理（不在本仓库范围）。
- `release-candidate.ps1 -Mode Full`（macOS arm64，`CWANG=0`）：先前提交报告 `build/release-candidate/20261229-172621-1dcf06/report.json` 为 12/13 套件通过、0 失败、1 未测（`tier_geometry` 228 步通过、`platform_report` 19/19 样例通过）。最终提交 `18c7ba3` 的报告 `build/release-candidate/20261229-215237-b7a780/report.json` 为 11/13 通过、1 失败（`tier_geometry` 在既有偶发 `assets_import_cli.test.wang` AOT SIGSEGV 上中止）、1 未测；这说明该既有问题具有偶发性，不能宣称全量门禁稳定通过。macOS DMG 产物 `build/dist/VBuilder-0.6.0-macos-arm64.dmg`（SHA-256 `7217024c1a4cd5e48d7d351636c3a706927ce39f91d06cfc1717e9cd0c942a26`，`CWANG=0` 构建）已打包并验签。
- Windows x64 仅完成纯 AOT 交叉编译（`build/windows/bin/vbuilder.exe`、`vbuilder-cli.exe`），本宿主为 macOS arm64，未执行 Windows 实机、DX12 真机窗口或引擎运行时验收；BlackEngine/Unity/Unreal 三引擎夹具未运行。不将交叉编译或单平台通过算作双平台验收，不正式发布 Release。

### 2026-12-27 Windows x64 历史记录（引擎适配前）

- `compare-platform-samples.ps1`：19/19 样例通过；报告 `build/release-fixtures/platform-samples-windows-x64.json`，未提供 macOS arm64 基线，`unverified_environment` 明确包含 `macos-arm64`；`-SelfTest` 7/7。
- `test-release-chain.ps1`：自包含发布链 17/17 检查通过（`build/release-chain/work-windows-final/release/`，含 CLI+GUI 复制、体积、隔离 `spec`/`verify`/`eval` PNG/`export` GLB/`gui` BMP D3D12 截图与 manifest）；`-SelfTest` 5/5。
- `engine-fixture-report.ps1`：检测到 BlackEngine 根 `../BlackEngine`（git `v0.3.0-273-gcf805c3`，无夹具命令）与 Unity `7000.0.0a21_b2c0d9d3a6f3`（`C:/Program Files/Unity/Hub/Editor/7000.0.0a21/Editor/Unity.exe`）；Unreal 未检测到。三者均为 `untested`、`runtime_verified=false`；未伪造真实引擎通过。`-SelfTest` 6/6。
- `release-candidate.ps1 -Mode Limited`：`ok=true`、`full_suite_run_complete=false`；12 个已执行套件全部通过，`tier_geometry` 因 Limited 跳过为 untested；`passed` 含 `platform:windows-x64`，`untested` 含 `platform:macos-arm64` 与 `engine:blackengine/unity/unreal:runtime:untested`，`non_target` 为 `platform:linux-x64`、`platform:linux-arm64`。
- 未验证/非目标：macOS arm64 实机运行与 GUI/Metal 验收、Linux（不构建、不发布、不验证）；当时跳过游戏引擎（VB-189/190）；新门禁见上。跨构建成功不等于目标平台验收通过。
- Batch 8（2026-12-27，Blender 对标验证范围）：`release-candidate.ps1 -Mode Full` 使用当时脚本执行 12/12 套件通过（`passed=13` 含 Windows 平台项、`failed=0`、`untested=1` 仅 `platform:macos-arm64`、`non_target=2` Linux；Unity/Unreal/BlackEngine 三项 `status=skipped`，不阻塞验收），报告 `build/release-candidate/windows-x64-batch8-final/report.json`。真实 Blender 5.4 工程 `.blend` 导入/原生工程检查构建、Blender 能力表与测试证据见 [testing.md](testing.md) 与 [blend.md](blend.md)。
- Batch 9（2026-12-27）：`release-candidate.ps1 -Mode Full`（引擎跳过）Windows x64 12/12 suites 通过（13 passed / 0 failed / 1 untested [macos-arm64] / 2 non-target；engines 3 skipped），报告 `build/release-candidate/windows-x64-batch9-final/report.json`；桌面 QuadView/ViewportCache 接线与 P11 深度 Blender 迁移验证见 [testing.md](testing.md)、[blend.md](blend.md)。

### 2027-01-01 · 微型 vbuilder → BlackEngine 蒙皮导入边界

这次只验证实际资产生产与指定 `--skinned` 读取器，不启动渲染器，不运行旧的人物/多帧夹具。vbuilder 生产版本 [85db49b](https://github.com/neko233-com/vbuilder/commit/85db49b9738ea7624affae8410bf7340d35b8f07)，官方 Wang 1.1.0 macOS arm64，当前整套 native CLI 为 hosted CWANG=1、plugins off（二进制 26,754,024 bytes，SHA-256 `f26eb6f998c0b51e3c3f6e45a5b1cd892c929b3d9ebc599ebf562c0062c0d493`）。只用自有微型合成夹具：`units("mm")`、`box(6,6,6) |> uv() |> material("steel")`、一个刚性骨骼、24 FPS 两帧间隔动作；再通过 revision-pinned `shape.set` 与 `shape.key` 生成相同网格的形态版本。两个文件都由真实 `agent bake` 生成并通过 vbuilder 通用 `delivery audit`（1 mesh/skin/joint/clip，12 三角面、24 展开顶点、0 退化 UV、0 贴图）；最初无 UV 的合成箱子被通用角色审计正确拒绝，补 UV 后才进入交接。

| 合成 GLB | 原始字节 | SHA-256 | vbuilder 通用角色审计 | BlackEngine 指定蒙皮 profile |
| --- | ---: | --- | --- | --- |
| 基础蒙皮，无形态 | 4,524 | `089d8a783f1d09b0738d1ae5d91bf9d2a2a21635a4ff50641e63f86aacc6f5ce` | 通过 | source/native 均通过 |
| 保留形态目标 | 5,940 | `3659c818a5c616ba8e678b6682d661bdef84de30e231e9c4c8d3691fd7525772` | 通过（1 目标、576 morph bytes） | source/native 均 exit 1，`unsupported morph mesh 0` |

独立读取 GLB JSON/BIN 证明第二个文件保留真实、非零的紧密 FLOAT VEC3 POSITION 形态目标：accessor count 24，与基础位置数量相同，24 个非零差分标量。没有为了通过目标 profile 而删除形态数据。

BlackEngine 使用 [ca539e7e](https://github.com/neko233-com/BlackEngine/commit/ca539e7ef2caf3908dfbf6baec716f5422736d65) 的专用 CLI 工程 `src/tools/gltf-inspect/Main.wang` 与现有共享读取器（不是复制整个引擎根工程）。官方 Wang 1.0.11 macOS arm64 stock CWANG=0，SHA-256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`；ownership check 17 modules / 411 functions / 81 structs，exit 0。原生 arm64 Mach-O 646,640 bytes，SHA-256 `ef5e2359203dab05ab6e0610d71e2047cbefe6f585bdf44f258318b528e8d10c`，plugins off。对两份完全相同的独立复制字节运行：

```powershell
# 在 BlackEngine 根目录，输入仅为调用方提供的自有普通文件
wang run src/tools/gltf-inspect/Main.wang -- FILE.glb --skinned
blackengine-gltf-inspect FILE.glb --skinned
```

基础 positive 的 source/native JSON 原始字节完全相同，`blackengine.gltf-inspect/1`、`skinned:true`、1 个采样 clip `custom_gear_clip`、fingerprint `4524-2823071839`。形态变体两种运行均为明确拒绝、stdout 空，未生成 .meta；输入原始散列未改变，两边自有临时夹具已清理。普通通用 audit/inspect 不等同于显式 `--skinned` 目标验收；当前编辑和交付应保留形态，针对该读取器单独报告能力缺口，不静默剥离形态。此结果不代表渲染、GPU、真实机器的平台覆盖、Windows、旧 PowerShell 多帧脚本或整个 vbuilder stock-native 应用通过，也不是引擎真实 DrawCall 测量。


### Direct skinned multi-clip + morph exporter fixture (stock0 Source witness · 2027-01-01)

The existing `GlbRig.build` and `GltfFile.pack` were exercised directly on one original synthetic box and one rigidly weighted root joint. The checked-in fixture `tests/skinned_morph_multiclip_handoff.test.wang` generates two named skeletal clips and one uniform +X 0.25 metre POSITION target using the normal exporter (no JSON edits). Mesh default weight is 0.5. The exporter also emits a dense NORMAL target; the direct test and an independent raw float accessor read verified all 90 NORMAL components numerically zero and all 30 POSITION target triples equal to (0.25,0,0). The GLB contains 30 packed vertices, 12 triangles, one mesh/skin/joint, identity inverse bind and rigid weight 1.0, JSON 4760 bytes and BIN 2856 bytes.

| Clip | Exported clock (seconds) | Genuine weights channel | Independent first-vertex CPU coordinate (glTF metres) |
|---|---|---|---|
| `custom_shift_x` | 0, 0.5, 1 | 0, 0, 1; authored weight motion continues after the final authored skeletal key | at 0.75 s, weight 0.5: (1.125, -1, 1) |
| `custom_turn_z` | 0, 2 | 0.5, 0.5; no authored shape track, exporter emits a constant default channel | at 2 s, weight 0.5: (1, 1, 0.875) within 1e-6 |

The exporter uses a shared union clock for both skeletal and weight channels; this does not test a file with a weight sampler ending later than its skeletal samplers. The independent check reads actual binary32 translation/quaternion/weight rows and the base vertex (-1,-1,1); it does not use or claim BlackEngine renderer or skinning-provider results. The genuine GLB raw extent was 7,644 bytes and SHA256 `7fad02ebaceff4f9123bd380feed4a26b4778d4a24ea8ed6352a2efa284045ab`. The fixture's main emits an exact bounded hex carrier of the existing packed GLB, not a hand-assembled replacement. No GLB binary is committed. The independent consumer is a separate gate.

Actual macOS arm64, official Wang 1.1.0 `CWANG=0`: `wang check --ownership --json tests/skinned_morph_multiclip_handoff.test.wang` strict 1,022 functions / 39 modules / zero diagnostics; `wang test tests/skinned_morph_multiclip_handoff.test.wang --strict -j 1` one selected Source test passed; `wang run tests/skinned_morph_multiclip_handoff.test.wang` exit 0 with exact 15,289-byte hex stdout (SHA256 `dd0a4f87e311ef3b122e5a770e102c705bd58c67d83e0c1059aab8702dde4cb8`). All three stderr outputs empty. Owned compiler/log scratch removed; the small synthetic GLB was retained only for an independent consumer handoff. No full CLI, no AgentBake multi-clip support claim, no publisher, no native/WBC exporter, engine runtime, GPU or other target qualification.
