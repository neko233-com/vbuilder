# 万汐 · Wanxi

[七向设定](art/views.png) · [故事与表演](story.md) · [角色索引](character.json) · [服装](art/wardrobe.png) · [十二种表情](expressions.json) · [非商用许可](LICENSE.md)

19 岁的澜港巡检员。原型包含一套共用骨架、三种装束和原创表情。概念图由 AI 辅助制作，插画和实时模型分开评审。角色素材仅供非商用，分享和改编请标明来源、许可和改动。

## 从哪里改

| 文件或标记 | 可编辑内容 | 同步检查 |
| --- | --- | --- |
| [wanxi.vbuilder](wanxi.vbuilder) 的 HEAD 和 HAIR | 五官壳、独立发束和两节马尾 | 角色面向 −Y，左侧在 +X。保留左额两枚青夹。 |
| `# FACE`、`fx_表情_侧别_部件` | 眉眼、口形和图形化表情 | [十二格参考](art/reactions.png) 按行读取。未启用的面部组在颅内收纳。 |
| `# @outfit patrol` 以下 | 日巡装、袖口、黑靴、腰包和电台 | 修改时注意相对骨架的偏移。 |
| [storm.vbuilder](storm.vbuilder)、[workshop.vbuilder](workshop.vbuilder) | 仅衣装与身体替换段 | 头和表情取自日巡源。三个完整工程在构建后生成。 |
| [motion.wang](motion.wang) | 骨名、骨点、步幅、时序、表情切换 | 三套装束需维持相同的关节顺序。 |
| [bake.wang](bake.wang) | 组合、逐件检查、权重和多动作导出 | 几何修改后重建。旧绑定的几何摘要会失效。 |

每个 `part "ID" = ...` 独立命名。材质在下一行。保留分组注释和每行一个声明的约定。长度单位 cm。角色配方读取 `# @bind A` 作为刚性归属。写成 `# @bind A B 39 49` 时，Z 不高于 39 的顶点归 B，不低于 49 的归 A，区间用平滑权重。此约定由本目录的构建工具读取，普通建模脚本仍将它视为注释。先改一组，检查轮廓和动画，再考虑相邻组。

## 本地构建

从仓库根用 PowerShell 7 执行。输出目录须为新的 build 子目录。Wang 1.1.0 下原生 GLB 原子写入调用 Ptr.CallI32，应用编译配置为 1。工具不在失败后更换模式。

```powershell
$w = & ./scripts/resolve-wang.ps1
$src = 'examples/characters/wanxi'
$out = 'build/wanxi-' + [guid]::NewGuid().ToString('N')
$old = $env:CWANG
try {
    $env:CWANG = & ./scripts/wang-mode.ps1 -Profile Application
    & $w check "$src/bake.wang" && & $w build-bin "$src/bake.wang" --backend native --no-plugins -o "$out-tools"
    if ($LASTEXITCODE) { throw 'Wanxi build failed' }
    $exe = if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
    & "$out-tools/$exe" $src $out
    if ($LASTEXITCODE) { throw 'Wanxi export failed' }
    $out
} finally { $env:CWANG = $old }
```

打开输出目录中对应的 `.vproject`，时间线默认是呼吸待机。分件、四权重和 UV 以 `.vbuilder` 和绑定文件为准。整套换装通过切换项目或模型完成。GLB 按材质和部件用途合并播放网格，将配方的 sRGB 颜色写为线性材质因子。`{id}.parts.json` 用源部件名查播放网格 `mesh`，从零起的 `first_triangle` 开始连续取 `triangles` 个三角形。不要从合批后的网格名猜测原始分件。

三套 GLB 各有 43 个剪辑。walk、run、sprint 各有前后左右与四个斜向，后退走沿用 reverse。另有 idle、crouch、jump、land、turn_left、turn_right、listen 和十二个 face_ 表情。listen 单独保存侧头倾听的站姿，不修改绑定姿势。移动循环由宿主提供根位移。表情直接切换，避免让收纳位置的几何穿过脸部。

## 对照 PDF 的局部视图

[取景表](detail-views.txt)每行指定一次正交投影。保留和排除列接受逗号分隔的部件名，末尾的星号匹配前缀。角度用度，中心和视场高度用 cm。[插页表](plates.txt)按原页编号关联四个机位。例如 `X51a` 至 `X51d` 对应 `X51` 的四幅睫毛图。用以下命令在上方构建脚本的 try 块内复拍。

```powershell
& $w build-bin scripts/DetailViews.wang --backend native --no-plugins -o "$out-views"
if ($LASTEXITCODE) { throw 'View tool build failed' }
& "$out-views/$exe" "$src/wanxi.vbuilder" "$src/detail-views.txt" "$out/plates"
if ($LASTEXITCODE) { throw 'View capture failed' }
```

`plates/views.json` 记录源文件摘要、相机、GPU 后端、入选部件和可见像素。遮挡可能导致部件计数为零。分色图只用于确认可见区域，颜色会循环使用。

## 运动、换装与布料

三套装束保持相同的 37 关节顺序。日巡和夜潮把 `# @bind hips left_hem right_hem front` 用于前裙褶、衬里、斜带和腰包。权重由顶点高度与前后位置决定，中心线混合两侧。96 cm 及以上跟随髋部，日巡斜带已整体移到这条线以上。前摆下缘的参考高度为日巡 84 cm、夜潮 76 cm。日巡靴从 8 到 16 cm 在脚和小腿之间平滑过渡。屈髋时左右裙摆独立抬升。修造装的裤腿直接跟随腿骨。新增衣装时，从最接近的替换段开始，保留头部边界与骨名，更新 character.json 和 bake.wang 的衣装列表，给下方测试添加对应样本。

在上面的构建命令之后执行以下命令。可通过 `-EngineRoot` 指向其他 BlackEngine 检出目录。脚本会暂存依赖到 build，输出每套装束的 JSON、帧图、工具版本和源码摘要。引擎需提供 Locomotion 的 SampleFlight、LegIK 和 StockingMaterial。本次联调用的提交为 `1cc3812f554e7eabd13b7df65deb46c998b37133`。实际提交记录在 run.json。

```powershell
& ./scripts/test-wanxi.ps1 -Character $out -EngineRoot ../BlackEngine
```

[运行示例](../../../integration/WanxiRuntime.wang) 在 60 Hz 时钟上运行 BlackEngine 的 Locomotion、SkeletalAnimator、LegIK 和 SkinPose。按位移同步步相，横向步幅系数为 0.75。逐段检验 24 个方向剪辑的原始支撑脚漂移，再测抬高 1.5 cm、踝部倾角 6° 的合成地面输入。两种结果分开记。31 个身体剪辑两两切换，每次检查交接帧和后续六个混合时刻。表情覆盖只替换十二个面部关节的局部变换。此项检查不包含连续口型、手指骨、翻越、联网预测或真实关卡地形采样。

连续换向用两种输入分别测试。Step 接收实测速度，Drive 按加减速限制接近目标速度。双脚锁定时按腿长计算需要的骨盆高度，离地后平滑释放。起跳有可靠的地面高度、垂直速度和重力输入时，可用 SampleFlight 估算接地时间。未知地面继续用 Sample。回执保留同一段合成轨迹在两种采样下的最大单步垂直补偿，带 `_without_prediction` 后缀的是未预测对照。

[接触检查](../../../integration/WanxiContact.wang) 按播放网格的三角面范围恢复分件。日巡与夜潮每个身体剪辑取 24 个时刻，检查双腿之间、手和腿与裙片及内衬之间、手与腰包之间的严格三角面相交。夜潮另查雨衣后摆与包边。每套 744 个姿势，报告写入 `{id}-contact.csv`。该检查不排除两采样时刻之间的穿插、共面重叠或整体包含，也不代表动态布料仿真。

日巡与夜潮的 `left_stkg` 和 `right_stkg` 接收 Water 水滴。示例把接触投到半径 2.8 cm 内的衣料顶点，湿痕随蒙皮移动，240 步后干燥。StockingMaterial 根据变形前后面积比、蒙皮后的经线方向、视角和含水量计算织物透射与各向异性光泽。修造装作为无该材质的对照。普通 GLB 只携带基础 PBR 材质，动态响应和表情叠加由宿主执行。

测试在 CPU 计算骨骼、蒙皮和织物顶点颜色，交给 vbuilder GPU 计算着色器绘制。软件光栅回退会失败。此测试验证引擎组件联动，完整游戏场景、桌面窗口和目标设备帧率仍需另测。

给 `test-wanxi.ps1` 加 `-Preview`，使用与 OpenSpine 共用的 wang-av 输出并逐帧解码检查两段静音 WebM。wanxi.webm 在 9 秒内展示三套衣装和 12 个表情。paired.webm 在 3 秒内从行走切换到跑步。左右两台正交相机按 0°、90° 同步取样，均为 20 fps。paired.json 数组的每个元素对应一帧，tick60 是 60 Hz 引擎时钟，world_xyz_m 按关节名记录世界坐标，单位米，Y 轴向上。数据取自现有骨架，可作为单目重建的对照，未调用外部姿态估计服务。
