# Agent 3D 生产与验收｜从资产简报到引擎回读

**先写清镜头里要看见什么，再谈面数。** 这里把大型游戏团队常用的分工、版本锁定、预算和证据检查落到 vbuilder。没有统一的“3A 面数”或自动美术认证。下列数值只约束 [Beacon 技术样例](../examples/beacon/beacon.production.json)，它不是经美术总监批准的成品。

## 1. 一次可复跑的制作

Windows x64 用下列命令；macOS arm64 去掉可执行文件的 `.exe`。所有试产目录必须是新目录。日常回归只需 `pwsh -NoProfile -File scripts/test-production.ps1`，它检查正反例，在首帧停下，不签字、不发布。

```powershell
pwsh -NoProfile -File scripts/build.ps1 -CliOnly -SkipTests
$cli='./build/bin/vbuilder-cli.exe'
$job='examples/beacon/beacon.production.json'
$dir='build/shot-001'
& $cli agent inspect examples/beacon/beacon.vbuilder --json
& $cli agent apply examples/beacon/beacon.vbuilder --plan examples/beacon/beacon.plan.json --dry-run --json
if ($LASTEXITCODE) { throw '检查基线、编辑范围和姿态断言' }
$p=& $cli production prepare $job -o $dir --json | ConvertFrom-Json
if (!$p.ok) { throw $p.message }
& $cli project check "$dir/asset.vproject" --json
& $cli film particles "$dir/cut.film.json" --frame 8 --json
$p | Select-Object state,preview,preview_sha256,receipt,sha256
```

`prepare` 将计划在原始模型上试跑，锁定计划摘要后写入新的绑定、时间轴和工程。它检查封闭性、UV、材质名、动画、源三角预算，再把片单绑定到实际工程修订，逐帧检查视锥和粒子预算。成功时只出一张 `first.png` 和回执，最后写 `proof.json`。**停在 awaiting_review**。失败目录可能有中间文件；没有完整回执不得交接。修复源、计划或镜头后换新目录。不要把新哈希机械填回旧审批。

- 配方 `vbuilder.production/1` 的 source、plan、film 只接受同目录下的 `NAME.vbuilder`、`NAME.plan.json`、`NAME.film.json`，NAME 为 1–48 个 ASCII 字母、数字、连字符或下划线。单资产，可多机位；模板只引用该源一次，不允许放宽开口检查。首版只覆盖可绑定动画资产，不把任意项目降格为无审核脚本。
- [计划](../examples/beacon/beacon.plan.json) 需 `base_sha256`（来自 `agent inspect` 的 revision，**不是**原文件哈希）、非空 limits 和 checks。[镜头](../examples/beacon/beacon.film.json) 可用局部粒子和骨骼挂点。动画 ≤3600 间隔，片单 ≤3600 帧、单帧 ≤2,073,600 输出像素；超出则拆镜。配方/计划/片单 JSON 各 ≤16 MiB。
- 所有预算都必填，非负整数，等于上限通过。样例：源和实际 GLB ≤8000 三角；GLB ≤24000 顶点、16 primitives、12 材质、0 纹理、2 MiB、4 关节、1 非零影响/点、0 退化 UV、≥1 clip。仅纹理、退化 UV、粒子及其像素上限可为零。详细口径见 [delivery](delivery.md)。逐帧粒子 ≤144，内部采样矩形 ≤200000 像素，几何顶点出屏容忍为 0。粒子完全出屏另报，烟尘可有意淡出画外。

## 2. 独立评审、交付与复验

评审人须看**独立的目标稿**与上述同版本首帧，核对轮廓、结构、材质响应、镜头和特效可读性。角色另走 [首图流程](art-review.md)；现有角色暂停状态不因技术样例通过而解除。由评审人保存以下格式的外部记录，Agent 不生成、不代签。示意中的占位值不是批准：

```json
{"schema":"vbuilder.production-review/1","decision":"pending",
 "reviewer":"评审人","reference":"独立目标稿版本或评审单号","notes":"差异与结论",
 "proof_sha256":"prepare 返回的 sha256","preview_sha256":"prepare 返回的 preview_sha256"}
```

仅决策为 `approved` 且两个哈希匹配时继续。评审人、参考、评语各为 1–256 字节非空单行文字。这是操作记录，不是身份认证或数字签名；从可信评审渠道取文件，保留原件。不要用自渲染图当目标。实际批准后：

```powershell
$pkg='build/handoff-001'
$ship=& $cli production deliver $dir --review build/reviewer.json -o $pkg --json | ConvertFrom-Json
if (!$ship.ok) { throw $ship.message }
& $cli production verify $pkg --expect-sha256 $ship.sha256 --json
if ($LASTEXITCODE) { throw '隔离失败包，按 revision 重做' }
```

交付前再次验证工程、片单、首帧与预算。逐帧烘焙并独立解码核对蒙皮 GLB（位置容差 0.0001 m，拒绝已报告的贴图损失），输出 `asset.glb`、[粒子交换流](film.md#particle-fx) `effects.particles.jsonl`、无声 H.264 `proof.mp4`。回读文件后最后写 `package.json`；**只分发这四个文件**。另存可信的包 SHA-256。verify 检查包摘要、三个文件摘要、GLB 和视频索引；不是视频解码或引擎运行。粒子是 Film 世界空间数据，GLB 是单资产局部动画；还原镜头须保留制作端片单、Actor 变换和相机，不能把缓存再次挂到骨骼上。

## 3. 各工种的输入、动作与退回条件

| 关卡 / 责任人 | 可交付证据 | 不通过时 |
|---|---|---|
| 简报 / 主美、策划、TA | 资产 ID、用途、独立参考与授权、实尺、玩家距离、最大屏占、目标平台与最低设备、帧率、同屏峰值、风格禁区。参考缺失写明待资料。 | 先锁玩法空间和目标镜头，不能凭面数补需求 |
| 灰模 / 模型 | 轴心、朝向、单位、吸附网格和碰撞代理；正侧背轮廓与目标叠加。分清可见缝、可动件和应焊接面。[引擎静态网格导入注意事项](https://dev.epicgames.com/documentation/en-us/unreal-engine/fbx-static-mesh-pipeline-in-unreal-engine) | 修轴心和比例再做细节；来源为 Blender 时先看 [导入损失](blend.md) |
| 高低模 / 拓扑 | 先结构大面，再倒角、支撑线与小倒角；变形区按极限姿势排环。按部件查开口、反向、非流形、自交和间隙。[几何工具](geometry.md) | watertight 不等于无穿插；薄片走独立开放资产通道 |
| 展 UV、烘焙 / 材质 | 锁定三角化与切线基准；记录目标纹素密度、UV 重叠白名单、最低 mip 下的 padding、硬边接缝、笼偏移与背投污染；用棋盘和斜光查接缝。基础色和自发光贴图 RGB 按 sRGB，数据贴图按线性，glTF 粗糙度 G、金属度 B。[Khronos 规范](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) · [编码夹具](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/Models/TextureEncodingTest/README.md) | 自动 UV 不是美术展 UV；样例只用 PBR 因子，不代表已验证贴图制作 |
| 绑定与动画 / 动画师 | 固定 root、关节局部轴、插槽方向、权重锁、表情驱动和动作命名。首尾、转折、接触区逐帧量脚滑/穿模/漂移；复查循环、根运动、事件帧和重定向。[Agent 修正](agent.md) | 退回责任层，不能以扩大容差、取消保护或重采样掩盖错误 |
| 特效 / VFX | 按预兆、主冲击、余韵拆发射器；记录种子、窗口、速度、半径、色相、世界/挂点空间、最坏叠加、包围盒与低配替代。高档保留二次火花，低档先减装饰流，不能删玩法提示。查逆光、遮挡、溶解双层、镜头切换与尾帧。[Niagara 分档](https://dev.epicgames.com/documentation/unreal-engine/scalability-and-best-practices-for-niagara) · [效果预算](https://dev.epicgames.com/documentation/en-us/unreal-engine/performance-budgeting-using-effect-types-in-niagara-for-unreal-engine) | 先缩屏幕覆盖、减少重叠，再调数量；CPU 矩形统计不等于透明过绘或 GPU 毫秒 |
| 运行时 / TA、引擎 | glTF 右手、Y-up、米；验证 Z-up → (x,z,-y)、面绕序、法线贴图方向。做 LOD 屏占切换扫距、轮廓偏差、碰撞和插槽回读。用相同曝光/镜头/时间对比作者侧、导出回读与目标设备独立捕获的帧。[实机性能采样](https://docs.unity3d.com/ru/2021.1/Manual/profiler-profiling-applications.html) | 导入成功不算通过；保留引擎版本、硬件、驱动、质量档、采集工具、原始数据和偏差热图 |
| 放行 / QA、制作人 | 版本、审单、独立摘要、降级清单、各目标平台实测、复现命令和回退资产版本齐备。冷启动与预热分开，固定路线重复采样，记录帧耗时 P50/P95/P99、CPU/GPU、显存、提交批次和流送峰值。60 fps 总帧时约 16.67 ms，不是单资产配额。 | 缺证据保持未验证；`runtime_verified:false` 不由本工具改写为通过 |

**分工边界**：模型、材质、绑定、特效可在锁定尺寸和命名后并行，各自只写自己的源；集成者按依赖顺序更新引用和断言。网格拓扑变更必须重验 UV、权重、表情和碰撞；骨架变更须重验动作、挂点和粒子；镜头/光色/效果变化也要重做首帧评审。
