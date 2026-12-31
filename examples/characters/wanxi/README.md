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

打开输出目录的 patrol、storm 或 workshop 对应的 .vproject。工程时间线默认是呼吸待机。多动作 GLB 由本配方从同一几何和绑定烘焙。换装按整套模型切换。每个 GLB 含 idle、walk、run、sprint、reverse、crouch、jump、land、turn_left、turn_right 和十二个 face_ 动作。移动循环以原地步态为主，实际位移由宿主控制。表情动作直接切换，避免在收纳位置间做缓慢交叉淡化。当前样件未合并材质批次，尚需在目标场景评估性能。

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

在上面的构建命令之后执行以下命令。可通过 `-EngineRoot` 指向其他 BlackEngine 检出目录。已验证的引擎提交为 `771a46de5ae3d55c925fabb81dc858673bd46d73`。脚本在 build 下创建隔离目录，输出每套装束的 JSON、帧图、工具版本和源文件摘要。

```powershell
& ./scripts/test-wanxi.ps1 -Character $out -EngineRoot ../BlackEngine
```

[运行示例](../../../integration/WanxiRuntime.wang) 使用 BlackEngine 的 SkeletalAnimator、SkinPose 和 Water。示例在 60 Hz 下按有符号速度、转向、接地和蹲伏输入选择动作，步态之间用 6 个时钟步混合。跑步时额外取样表情，把十二个面部关节的局部变换叠到稳定步态，检查脚的位置不受影响。表情的触发、台词和建议时长可查 expressions.json。此处的状态选择由示例实现。尚未覆盖完整 ALS 的八向移动、地形锁足、翻越或联网预测。

日巡与夜潮的 `left_stkg` 和 `right_stkg` 接收水滴。引擎记录碰撞，示例把接触投到 2.8 cm 内的衣料顶点，分三级改变明度和粗糙度。湿痕跟随蒙皮移动，240 步后消退。修造装作为无该材质的对照。GLB 自身包含原始材质，动态湿痕和表情叠加由宿主执行。此测试没有运行 AnimGirl 的专用着色器，也没有验证织物透射和各向异性纤维光泽。

测试使用 BlackEngine CPU 骨骼求值与顶点取样，交给 vbuilder 计算着色器绘制，遇到软件光栅回退会失败。它只覆盖两个组件的交接。完整游戏场景、桌面窗口与目标设备帧率仍需另测。

给 `test-wanxi.ps1` 加 `-Preview`，使用与 OpenSpine 共用的 wang-av 输出并逐帧解码检查两段静音 WebM。wanxi.webm 在 9 秒内展示三套衣装和 12 个表情。paired.webm 在 3 秒内从行走切换到跑步。左右两台正交相机按 0°、90° 同步取样，均为 20 fps。paired.json 每行数据对应数组中的一帧，tick60 是 60 Hz 引擎时钟，world_xyz_m 按关节名记录世界坐标，单位米，Y 轴向上。数据取自现有骨架，可作为单目重建的对照，未调用外部姿态估计服务。
