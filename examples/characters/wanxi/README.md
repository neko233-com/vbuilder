# 万汐 · Wanxi

[七向设定](art/views.png) · [故事与表演](story.md) · [角色索引](character.json) · [服装](art/wardrobe.png) · [十二种表情](expressions.json) · [非商用许可](LICENSE.md)

19 岁的澜港巡检员。原型包含一套共用骨架、三种装束和原创表情。概念图由 AI 辅助制作，插画和实时模型分开评审。角色素材仅供非商用，分享和改编请标明来源、许可和改动。

## 从哪里改

| 文件或标记 | 可编辑内容 | 同步检查 |
| --- | --- | --- |
| [wanxi.vbuilder](wanxi.vbuilder) 的 HEAD 和 HAIR | 五官壳、独立发束和两节马尾 | 角色面向 −Y，左侧在 +X。保留左额两枚青夹。 |
| [hair.guides.json](hair.guides.json) | 发根到发梢的引导线、截面、扭转角和色板 | 保留源里的发饰和绑定标记。 |
| `# FACE`、`fx_表情_侧别_部件` | 眉眼、口形和图形化表情 | [十二格参考](art/reactions.png) 按行读取。未启用的面部组在颅内收纳。 |
| `# @outfit patrol` 以下 | 日巡装、袖口、黑靴、腰包和电台 | 修改时注意相对骨架的偏移。 |
| [storm.vbuilder](storm.vbuilder)、[workshop.vbuilder](workshop.vbuilder) | 仅衣装与身体替换段 | 头和表情取自日巡源。三个完整工程在构建后生成。 |
| [motion.wang](motion.wang) | 骨名、骨点、步幅、时序、表情切换 | 三套装束需维持相同的关节顺序。 |
| [PonyMotion.wang](PonyMotion.wang) | 两节马尾的惯性与阻尼 | 由头部和身体运动驱动，烘焙进动作曲线。跳跃与落地共用边界姿态。 |
| [Knee.wang](Knee.wang) | 小腿后侧随深屈膝过渡的权重 | 烘焙与拉扯实验共用同一函数。 |
| [bake.wang](bake.wang) | 组合、逐件检查、权重和多动作导出 | 几何修改后重建。旧绑定的几何摘要会失效。 |

每个 `part "ID" = ...` 独立命名。材质在下一行。保留分组注释和每行一个声明的约定。长度单位 cm。角色配方读取 `# @bind A` 作为刚性归属。写成 `# @bind A B 39 49` 时，Z 不高于 39 的顶点归 B，不低于 49 的归 A，区间用平滑权重。腿和袜筒在膝后将区间两端各放宽至多 10 cm，减少冲刺时膝后折叠。此约定由本目录的构建工具读取，普通建模脚本仍将它视为注释。先改一组，检查轮廓和动画，再考虑相邻组。

## 调整发束

面部按颈骨顶点 144 cm 缩放至原尺寸的 7/8，再向下移 3 mm。发帽和发夹横向缩放系数为 0.84，双瞳中心间距约为 6.62 cm。引导线与发根锚点已经使用调整后的角色坐标。手工调整五官时注意表情收纳偏移在缩放之后。颈部从 140.8 到 146.65 cm 逐渐过渡到头骨权重。后脑发帽下缘埋入颈顶以遮住接缝。

按组名和部件 ID 定位 89 片弧形发片和 52 根细丝。引导线每行依次给出中心点的 X、Y、Z 和半宽，发片可以增加第五个数控制截面滚转角。先改轮廓和发梢走向，再调宽度。

| 分组 | 位置 | 绑定 |
| --- | --- | --- |
| `fringe`、`sides` | 刘海和两侧鬓发 | 随头骨，露出眉眼、耳廓与青夹 |
| `cap`、`nape` | 头顶分缝、后脑和颈后 | 随头骨，发根汇入发帽或相邻发束 |
| `fall`、`flyaways` | 高马尾、散开的长发和细丝 | `pony_root` 到 `pony_end`，在 135.825 至 151.575 cm 之间平滑过渡 |

用 [GenerateHair](../../../docs/cli.md#hair-guides) 传入引导线、新输出路径和现有 `wanxi.vbuilder` 模板。确认差异只涉及预期发束后更新模板。也可在 [Code Mode](../../../docs/agent.md#code-mode) 中直接定位生成的曲面。

```
const groom=vb.hair_generate({guides:input.guides,template:input.template});
const page=vb.scene_state({script:groom.source,compact:true,part:"hair_fringe_inner",stages:true});
return {sha256:groom.sha256,count:groom.count,lock:page.parts[0]};
```

运行 `wang test tests/wanxi_hair.test.wang --native` 检查模板是否逐字节重建、实体是否闭合、逐角 UV 是否完整、静止时发根能否沿接触的网格连到头部。检查动画时另看马尾根部、发带和领口。

[梳理马尾示例](../../code/wanxi-groom.vbcode) 用 `vb.hair_edit` 调整发尾、厚薄、滚转和发色。`radius` 按发束弧长的比例衰减，0 号发根保持固定。输入 `guides` 是解析后的 JSON，`template` 是完整脚本文本。结果会列出改过的发束，供下一轮核对。

`wang test tests/wanxi_pony.test.wang --native` 检查两节马尾的循环、跳落衔接、转向和停止后的衰减。走跑等动作保留手工曲线。待机、蹲姿、跳落和转身在烘焙时解算。更换衣领或雨帽后还需在运动中复查间隙。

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

从[桌面](../../../docs/studio.md)或 [Code Mode](../../../docs/agent.md#save-an-editable-hair-copy) 另存发型后，把副本的脚本路径作为上面构建命令的第三个参数。例如 `& "$out-tools/$exe" $src $out build/comb-01/wanxi.vbuilder`。指定新的 `$out`。工具从副本旁读取 `hair.guides.json`，用原配方把这组发束应用到日巡、夜潮和修造，并为三套装束分别重新生成绑定与动作。若脚本其他部分也变动，或引导线无法重建该副本，会在创建输出目录前停止。

打开输出目录中对应的 `.vproject`，时间线默认是呼吸待机。分件、四权重和 UV 以 `.vbuilder` 和绑定文件为准。整套换装通过切换项目或模型完成。GLB 按材质和部件用途合并播放网格，将配方的 sRGB 颜色写为线性材质因子。`{id}.parts.json` 用源部件名查播放网格 `mesh`，从零起的 `first_triangle` 开始连续取 `triangles` 个三角形。不要从合批后的网格名猜测原始分件。

三套 GLB 各有 43 个剪辑。walk、run、sprint 各有前后左右与四个斜向，后退走沿用 reverse。另有 idle、crouch、jump、land、turn_left、turn_right、listen 和十二个 face_ 表情。listen 单独保存侧头倾听的站姿，首帧的头、颈侧倾角合计 8.8°，1.3 秒处为 9.46°。编辑时保留回正的绑定姿势。马尾烘焙按相对胸口的头颈侧倾和后仰补偿靠肩侧的摆幅。移动循环由宿主提供根位移。表情直接切换，避免让收纳位置的几何穿过脸部。

## 动画编排

每套装束包含一个项目、一个绑定和一个同名的 `.actions.json`。在动画工作区打开已构建的 `patrol.vproject`，进入「动作合成」，读取 [patrol.performance.json](patrol.performance.json)。前六层用于走、跑、跳、落地、蹲下和听取，另三层用于眨眼、惊讶和得意。只改眉眼时保持 `mask` 为 `face`。调整动作时先看淡入区间和脚底接触，再检查马尾与衣领。

```powershell
$cli = './build/bin/vbuilder-cli'
& ./build/bin/vbuilder "$out/patrol.vproject" --performance "$out/patrol.performance.json" --time 2.5
& $cli anim compose "$out/patrol.vproject" --list --json
& $cli anim compose "$out/patrol.vproject" "$out/patrol.performance.json" -o "$out/harbour.timeline.json" --json
& $cli timeline bake "$out/harbour.timeline.json" --model "$out/patrol.vproject" -o "$out/harbour.glb" --json
```

运行 `& ./scripts/test-wanxi.ps1 -Character $out -Compose` 单独验证这份示例。它用本机已有的 CLI 生成时间轴和 GLB，再用 BlackEngine 逐帧回读骨骼、刚性蒙皮点及三个表情切换。测试将第 0 至 144 帧的骨骼位置与源时间轴推算的世界坐标对照。它针对随附的九层示例，修改镜头节奏或骨架后请同步调整 [TakeCheck.wang](../../../integration/TakeCheck.wang)。该检查默认以 `CWANG=0` 编译独立读取器。

[编排字段](../../../docs/spec.md#project-actions-and-layered-performances)使用整数帧指定区间，源动作裁剪和标记时间用秒。生成的时间轴可独立编辑。修改骨骼名称、父子关系或静置关节位置后，请重新运行 `bake.wang`，保留同批生成的绑定和动作库。

## 对照 PDF 的局部视图

使用 `pwsh -NoProfile -File ./scripts/wanxi-hair-book.ps1 -Output build/Wanxi-Guide` 生成《万汐的银白马尾》。请选择尚不存在的输出目录。工具用本机 GPU 渲染分件与装配视角，核对引导线能否重建当前角色，再调用 Edge 或 Chrome 输出 13 页的 `Model-Book.pdf`。X13、X16、X20、X27、X35、X100、X127 对应《夜希》增补页编号。H02、H03 合为八向全身参考。

要在相同机位比较修改前后效果，给脚本传入 `-Scene build/comb-01/wanxi.vbuilder -Output build/Wanxi-Comb-01`。图册和索引会跟随该副本的模型与引导线，默认使用原始日巡装。

每行 `index.jsonl` 对应一页。要找某束头发，按 `parts` 过滤，再把该页的 `views` 与 `plates/views.json` 的机位 ID 对应。只计画面里实际可见的部件。下面查找马尾主束 G 出现的页码。

```powershell
Get-Content build/Wanxi-Guide/index.jsonl | ConvertFrom-Json |
    Where-Object { $_.parts -contains 'hair_tail_g' } |
    Select-Object page,id,title,views
```

[取景表](detail-views.txt)每行指定一次正交投影。保留和排除列接受逗号分隔的部件名，末尾的星号匹配前缀。角度用度，中心和视场高度用 cm。[插页表](plates.txt)按原页编号关联四个机位。例如 `X51a` 至 `X51d` 对应 `X51` 的四幅睫毛图。用以下命令在上方构建脚本的 try 块内复拍。

[发型取景表](hair-views.txt) 提供八向全身与十个局部机位。在下方命令中换用 `"$src/hair-views.txt"`，输出到新目录即可复拍。取景表第十三列可选，表示每像素每边的采样数。默认 1，2、3、4 分别使用 4、9、16 个样本。宽和高乘采样数后各不超过 4096。分件色块使用单采样，避免混色破坏部件识别。着色与可见性由 GPU 计算，Wang 在写出 PNG 时按线性光合并颜色。多采样的 `views.json` 记录 `sample_grid`，`visible_pixels` 按部件覆盖的子样本数折算，允许小数。

```powershell
& $w build-bin scripts/DetailViews.wang --backend native --no-plugins -o "$out-views"
if ($LASTEXITCODE) { throw 'View tool build failed' }
& "$out-views/$exe" "$src/wanxi.vbuilder" "$src/detail-views.txt" "$out/plates"
if ($LASTEXITCODE) { throw 'View capture failed' }
```

`plates/views.json` 记录源文件摘要、相机、GPU 后端、入选部件和可见像素。遮挡可能导致部件计数为零。分色图只用于确认可见区域，颜色会循环使用。

## 运动、换装与布料

三套装束保持相同的 37 关节顺序。日巡和夜潮把 `# @bind hips left_hem right_hem front` 用于前裙褶、衬里、斜带和腰包。权重由顶点高度与前后位置决定，中心线混合两侧。96 cm 及以上跟随髋部，日巡斜带已整体移到这条线以上。前摆下缘的参考高度为日巡 84 cm、夜潮 76 cm。日巡靴从 8 到 16 cm 在脚和小腿之间平滑过渡。屈髋时左右裙摆独立抬升。修造装的裤腿直接跟随腿骨。新增衣装时，从最接近的替换段开始，保留头部边界与骨名，更新 character.json 和 bake.wang 的衣装列表，给下方测试添加对应样本。

在上面的构建命令之后执行以下命令。可通过 `-EngineRoot` 指向其他 BlackEngine 检出目录。脚本会暂存依赖到 build，输出每套装束的 JSON、帧图、工具版本和源码摘要。引擎需提供 Locomotion 的 SampleFlight、LegIK、StockingMaterial、KnitPull 和 GL.ReadBundle。本轮导入、动作、织物和接触检查使用 `51971ecb7817caa9c94c0b2d773535ca14a2ec15`。每次运行的提交号和文件摘要见 run.json。

```powershell
& ./scripts/test-wanxi.ps1 -Character $out -EngineRoot ../BlackEngine
```

[运行示例](../../../integration/WanxiRuntime.wang) 在 60 Hz 时钟上运行 BlackEngine 的 Locomotion、SkeletalAnimator、LegIK 和 SkinPose。按位移同步步相，横向步幅系数为 0.75。逐段检验 24 个方向剪辑的原始支撑脚漂移，再测抬高 1.5 cm、踝部倾角 6° 的合成地面输入。两种结果分开记。31 个身体剪辑两两切换，每次检查交接帧和后续六个混合时刻。表情覆盖只替换十二个面部关节的局部变换。此项检查不包含连续口型、手指骨、翻越、联网预测或真实关卡地形采样。

连续换向用两种输入分别测试。Step 接收实测速度，Drive 按加减速限制接近目标速度。双脚锁定时按腿长计算需要的骨盆高度，离地后平滑释放。起跳有可靠的地面高度、垂直速度和重力输入时，可用 SampleFlight 估算接地时间。未知地面继续用 Sample。回执保留同一段合成轨迹在两种采样下的最大单步垂直补偿，带 `_without_prediction` 后缀的是未预测对照。

[接触检查](../../../integration/WanxiContact.wang) 按播放网格的三角面范围恢复分件。日巡与夜潮每个身体剪辑取 24 个时刻，检查双腿之间、左右袜筒与双腿之间、手和腿与裙片及内衬之间、手与腰包之间的严格三角面相交。夜潮另查雨衣后摆与包边。每套 744 个姿势，报告写入 `{id}-contact.csv`。该检查不排除两采样时刻之间的穿插、共面重叠或整体包含，也不代表动态布料仿真。

## BlackEngine 完整客户端

macOS arm64 上，在仓库根运行以下命令。需要可用的 `vbuilder-cli`、BlackEngine 源码、macOS SDK 和 Cargo。第一次运行会按正式 Wang 版本取得匹配的 Wang Embed SDK，构建和校验 `libwang_embed.dylib`。可用 `-GameCache` 指定已有的构建缓存。WBC 游戏逻辑采用 `CWANG=0`，Apple 原生客户端和动态加载器采用 `CWANG=1`。

```powershell
& ./scripts/test-wanxi-client.ps1 -Character $out -Preview
& ./scripts/test-wanxi-client.ps1 -Character $out -Scene patrol -Play
```

第一条命令通过 [Code Mode](../../../integration/client/WanxiPreflight.vbcode) 核对工程、袜筒拓扑和动作库。在 `build/` 中的 MacMetalPlayer 源码副本接入角色回调，保留 BlackEngine 的窗口、WBC 帧接口、工作线程、场景深度和 Metal 提交流程。引擎检出目录保持原样。

日巡和夜潮各执行两轮 270 步回放。第一轮用自动按键和指针轨迹，通过画面拾取袜筒并在跑动、腾空、落地、下蹲和倒跑期间拉扯。检查回弹、姿态和每步的三角面。`-Preview` 另存窗口录像。第二轮关闭逐面取证和录制，对比输入、姿态和织物轨迹，测量窗口提交间隔。结果在输出目录的 `frames/run.json` 与各装束的 `*.client.json`。

马尾检查使用角色目录中的 `hair.guides.json` 和各装束的 `*.parts.json`，把八束主马尾映射到实际提交给 Metal 的索引与顶点缓冲。每步把发梢位移转换到头部坐标系，扣除头部整体运动。各动作跳过开头六帧混合，再逐束比较位置。另查发根是否仍在发圈内、相邻帧位移和三角边长变化。两轮的输入、发梢、发根和袜筒轨迹必须吻合。发束跟随烘焙的关节曲线。几何检查覆盖主束采样点与对应三角面。

客户端将蒙皮、法线变换和银白发束的逐顶点 Cel 着色合并到一次 Metal 调度。光照取自当前相机矩阵、主光、环境光和间接光。取证时单独旋转视角与主光，核对发束颜色响应后恢复原姿态。每帧的法线误差、高光与拾取结果可在 `*.client.json` 和 `*.client.light.json` 查看。高光检查采用正交相机和刚性骨骼，尚未验证逐发丝自阴影。

第二条命令打开手动模式。W 和 S 持续向前和向后移动，R 停止，空格跳跃，Q 切换蹲姿，鼠标左键抓住袜筒，松开回弹，Esc 退出。把 `patrol` 改成 `storm` 可试穿中筒袜。手动模式单独运行。

## 港口训练场

```powershell
& ./scripts/test-wanxi.ps1 -Character $out -Scene patrol -Preview -WindowFrames 6
& ./scripts/test-wanxi.ps1 -Character $out -Scene storm -Preview -WindowFrames 5
& ./scripts/test-wanxi.ps1 -Character $out -Scene patrol -Play
```

[场景入口](../../../integration/WanxiScene.wang)加载 BlackEngine 的 SceneStack、World 和实体组件。地面射线来自 Physics3d，限位条用 StaticSweep 约束水平移动。地面是平面，限位条是一段不可跨越的训练边界。控制器按 60 Hz 读取碰撞后的实际速度和接地状态，驱动 ALS、SkeletalAnimator 与足部 IK。腾空时按离地高度和纵向速度对齐跳跃剪辑。每个显示帧将引擎骨骼矩阵送入 GPU 蒙皮，按部件抽查顶点，并将形变后的局部坐标写回角色实体。vbuilder 负责材质显示和 GPU 光栅化。图中的接触影是脚底投影标记。

`-Scene` 每轮 270 步。日巡与夜潮在相同动作下分别测试左右两侧，保持一处抓点跨越跳跃和落地。只有实际移动超过 1 mm 的抓持才计入相应动作。每一步检查固定端、回复、塌面、自交、同侧和对侧穿腿、两筒相交。结果覆盖离散采样时刻的严格交叉与包含，未覆盖帧间连续碰撞和完全共面重叠。查看输出目录中的 `<outfit>.scene.json`、`<outfit>.ticks.json` 和 `run.json`。后者记录引擎版本、装束和源文件摘要。`-Preview` 用 wang-av 生成 20 fps 的 90 帧 WebM 并逐帧解码。逻辑频率和预览帧率都不能用来推断实际窗口性能。

`-WindowFrames N` 另起一次原生窗口验证，沿渲染得到的可见三角形反算抓点。至少两帧可确认抓取后产生形变，第三帧起释放。`-Play` 单独打开循环演示，拖动运动中的织物，空格暂停或恢复角色运动，Esc 退出。暂停期间仍可测试拉扯与回弹。交互运行不计入自动验收。

## 对照原图复拍脸型

[头像机位](portrait-views.txt) 先拍 `listen` 第 0 秒的半身、脸部和全身。固定第 0 秒的姿势和画幅，将正交相机分别转到左右 30°、60°、90°。`face_right*` 对准角色右侧的马尾，`face_left*` 对准青色发夹。相机回到正面后拍第 1.3 秒的脸部，检查中段头颈变化。再拍回正、转面、去发下颌和十二种表情。核对眼距前要先回正。正侧面要看鼻尖到下巴的连续弧线、耳朵与颞部的接点、下颌和领口之间的空隙。

四张眼部近景的垂直画幅均为 7 cm。先在 `eyes` 中看回正微笑时的上睑弧线、瞳心和虹膜下缘。对照 `eyes_bare` 和 `eyes_fringe`，两张图都固定在 `listen` 第 0 秒，前者只显示脸、鼻子和微笑表情，后者保留整套造型。再看 `eyes_mid`，检查第 1.3 秒发尖相对眼角和高光的位置。

在导出目录用同名的 `.vbuilder`、`.binding.json`、`.actions.json` 复拍。相机行在原来的 12 列后可以追加采样格数，也可以追加 `|格数|动作名|秒`。静态行使用绑定前的原始模型。动作行的 `views.json` 会记录剪辑名与时刻，文件头记录源、绑定与动作库的 SHA-256。采样格数取 1 至 4，遮罩模式只用 1。

```powershell
$old = $env:CWANG
try {
    $env:CWANG = & ./scripts/wang-mode.ps1 -Profile Application
    & $w check scripts/DetailViews.wang && & $w build-bin scripts/DetailViews.wang --backend native --no-plugins -o "$out-camera"
    if ($LASTEXITCODE) { throw 'Camera build failed' }
    & "$out-camera/$exe" "$out/patrol.vbuilder" "$src/portrait-views.txt" "$out/portraits"
    if ($LASTEXITCODE) { throw 'Portrait capture failed' }
} finally { $env:CWANG = $old }
```

## 头颈和袜筒的调整

脸部截面在下巴、鼻根和眼窝附近加密。静置时下巴最低点在 142.31 cm，微笑瞳高 150.50 cm，领口前沿约 140.85 cm。开眼轮廓在局部 Z 151.4 cm 处沿高度拉伸 1.213 倍，再抬高 0.2682 cm。微笑和眨眼共用 `eye_*` 开眼轮廓，左右眼分别布置高光。改眼形后复拍 45°、60°、65° 和正侧面，检查上睑是否贴合眼白、远眼是否越过脸颊轮廓。

微笑闭口线与下唇高光分别用 `fx_smile_lip`、`fx_smile_lip_light` 调整。张口形用 `mouth_*` 在头部原位编辑，收纳偏移保留在各表情的 `part` 上。调整脸颊截面后，用正面和左右转面检查 `*_flush*` 与嘴角是否贴合。

颈部用 37 圈截面从肩部延伸到下颌，140.8 至 146.65 cm 在颈骨与头骨间过渡。三套衣装共用立领截面，领口向前倾 6.5°，滚边和立领从胸骨过渡到颈骨。两侧耳垫沿耳杯轴线放样，单侧向外打开 58°，耳机跟随胸骨。检查 `listen` 时要同时看下巴、领口后沿和耳机。

烘焙后运行 [HeadCheck.wang](HeadCheck.wang) 复查日巡装。沿用上文的 `$w`、`$src`、`$out` 和 `$exe`，原生 GPU 视口按应用配置编译。

```powershell
$old = $env:CWANG
try {
    $env:CWANG = & ./scripts/wang-mode.ps1 -Profile Application
    & $w check "$src/HeadCheck.wang" && & $w build-bin "$src/HeadCheck.wang" --backend native --no-plugins -o "$out-head"
    if ($LASTEXITCODE) { throw 'Head check build failed' }
    & "$out-head/$exe" $out
    if ($LASTEXITCODE) { throw 'Check the patrol head and collar' }
} finally { $env:CWANG = $old }
```

- 头顶检查在 18 个方位测量去掉呆毛与马尾后的发片外轮廓，检查相邻采样列的高度跳变。
- 耳部检查采样耳根、耳轮、内耳与后脑发帽的网格顶点，确认各层贴合，排查发帽穿入耳廓。它无法排除仅由三角形边界造成的交叉。
- 每个表情取剪辑中点，在绑定姿势上应用动作，单独检查当前口形、下唇高光、颊线和鼻部。每个受检部件都要有顶点进入脸壳，也要有顶点留在外面。这个检查能发现整件悬空或埋入的问题，局部贴合与画面遮挡仍要看转面图。
- 颈部检查回读绑定和动作库。每个身体动作取 49 个姿势，以立领末圈的 56 个顶点确定内沿，测量颈部截线到内沿的最小间隙和下巴到领口平面的最小高度。数值以 cm 计，覆盖采样姿势。
- 眼缘检查在 19 个水平视角中分别绘制脸壳与微笑眉眼。每厘米 100 像素，按可见部件编号测量近侧眼上睑的缝隙和远侧眼越过脸部轮廓的像素。验收允许少于 1% 的采样列存在单像素间隙。远侧眼白和虹膜必须留在轮廓内。检查时隐藏头发，避免刘海遮住问题，软件光栅回退会失败。
- 正面检查把每只眼的可见宽度从内眼角到外眼角分为六等份，`opening_mm` 为五条分界线上的开口高度。取可见瞳仁包围框中心，`pupil_from_nose_pct` 表示它距内眼角占眼宽的比例，`pupil_from_lid_pct` 表示它距上睑占该处开口高度的比例。`pupil_inward_pct` 以可见虹膜宽度为单位，记录瞳心相对虹膜中心向鼻侧偏移的百分比。比较两眼和历次修改时保持机位一致。这些投影值不能推算三维注视点。
- 在 `listen` 首帧和动作中点，分别隐藏和显示头发，按像素比较两次渲染中的瞳仁和主高光。四个部件都必须可见，刘海遮挡像素数 `hair_overlap_px` 必须为零。修改发束或头部姿势后，重新烘焙再检查。

日巡的长筒袜上缘在 39.8 cm，夜潮的中筒袜上缘在 33.3 cm。高度以静置鞋底为基准。两套都露出膝盖和大腿。原画保留初始服装，当前网格以 [角色索引](character.json) 为准。每只袜筒使用 0.09 cm 厚的中空放样，靴口以下固定。支撑面 `left_leg_skin` 和 `right_leg_skin` 分别保留，方便独立检查。

在构建后打开交互窗口。把 `patrol` 改为 `storm` 可切换到中筒袜。在袜筒上按住左键，横向拖动拉开织物，上下拖动让织物沿小腿滑动。松开回弹，Esc 退出。加上 `-WindowFrames 8` 会模拟抓取、拖动和释放，显示八帧后退出。

```powershell
& ./scripts/test-wanxi.ps1 -Character $out -Knit patrol
```

[抓取窗口](../../../integration/WanxiKnit.wang) 使用正视静置姿势，按角色绑定空间选取朝向镜头的局部区域。[贴合计算](../../../integration/KnitFit.wang) 根据真实截面插值，采样 BlackEngine 的 24 × 13 弹簧网格，沿新的高度重新贴合和蒙皮。求解和顶点材质在 CPU 上运行，光栅化走 GPU。该实验限于贴合的筒状织物，未模拟任意衣物的自碰撞。无窗口测试分别拖动左右两侧，记录峰值、影响顶点、复位步数，并核对复位前后的整帧。

日巡与夜潮的 `left_stkg` 和 `right_stkg` 接收 Water 水滴。示例把接触投到半径 2.8 cm 内的衣料顶点，湿痕随蒙皮移动，240 步后干燥。StockingMaterial 根据变形前后面积比、蒙皮后的经线方向、视角和含水量计算织物透射与各向异性光泽。修造装作为无该材质的对照。普通 GLB 只携带基础 PBR 材质，动态响应和表情叠加由宿主执行。

测试在 CPU 计算骨骼、蒙皮和织物顶点颜色，交给 vbuilder GPU 计算着色器绘制。软件光栅回退会失败。此测试验证引擎组件联动，完整游戏场景、桌面窗口和目标设备帧率仍需另测。

给 `test-wanxi.ps1` 加 `-Preview`，使用与 OpenSpine 共用的 wang-av 输出并逐帧解码检查两段静音 WebM。wanxi.webm 在 9 秒内展示三套衣装和 12 个表情。paired.webm 在 3 秒内从行走切换到跑步。左右两台正交相机按 0°、90° 同步取样，均为 20 fps。paired.json 数组的每个元素对应一帧，tick60 是 60 Hz 引擎时钟，world_xyz_m 按关节名记录世界坐标，单位米，Y 轴向上。数据取自现有骨架，可作为单目重建的对照，未调用外部姿态估计服务。
