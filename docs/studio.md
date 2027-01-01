# 工作区、动作与扩展

## 多级雕刻

选中未绑定模型的显式部件，在雕刻面板底部按「提高细分」。笔刷位移按当前级别保存。用「降低细分」回到基础网格改轮廓，再升回原级别即可恢复细节。当前显示级别用于导出。层间使用模型坐标位移，旋转大角度时应复核细节。细分层保存在源文件末级独立的 `multires` 行。不要在该行之后改变顶点顺序再继续原层雕刻。使用多级雕刻时关闭动态拓扑。

要把高模细节转到当前级别，在「细节来源」选择同场景内的独立高模。设置「距离 %」（按目标包围盒对角线计算）和「回投强度 %」，再按「回投细节」。回投查找法线方向相近的最近表面，无法唯一匹配时整次取消。局部顶点回投可用 Agent 指定选区。支持撤销、重做与[Agent 重放](agent.md#multiresolution-sculpting)。

## 脸部转光

用 `vbuilder examples/characters/lune.vbuilder --face-light examples/characters/lune.face-light.json` 打开卡通视图。在单视口内按住 Shift 滚轮，每格转光 5°。改[角度表](../examples/characters/lune.face-light.json)中的数值可以逐行控制额头、鼻梁和脸颊的阴影。数值越大，进入阴影越晚。当前配置随启动载入，可另行[烘焙成游戏贴图](texture-tools.md#脸部转光贴图)。角色转头时推荐使用独立脸部 UV，按[坐标和范围约定](agent.md#face-light)绘制。

## 长发、布料与飘絮

自有网格可粘贴含 `guides` 的[飘带配方](../examples/characters/ribbon.json)。先打开[对应场景](../examples/characters/ribbon.vbuilder)，按 Ctrl+V 粘贴配方。用左右按钮选择部件。视口中的蓝色折线显示静止姿态的引导线，橙色点是当前选区。单击控制点会暂停播放，拖动时保持相机深度，按住 Shift 可微调。拖动中按 Esc 只取消本次移动。松开鼠标后从原场景重算，保留锁定权重。拖动空白处仍可旋转视角。也可以在「引导点」选择序号，再调整 X、Y、Z 滑杆。单击坐标值可恢复粘贴时的位置。Ctrl+Z 和 Ctrl+Y 可撤销和重做引导点编辑，Ctrl+C 复制更新后的配方。使用了 [Agent 蒙皮层](agent.md#weight-layers)的部件应先在副本上合并图层再重绑。

点顶栏爪印左侧的**风**图标。用新角色试装，或给当前可编辑工程增加一层。原件不删除；若已有同名部件或关节，请换款式或从添加效果前的工程开始。新角色的长发会替换原本的后发，不另叠一层。已打开时间轴时可保留身体动作和标记，选其它动作则重新生成一份动作。

- 点图标换发型、衣物、飘落物，斜杠圆圈关闭一层。拖滑条，松开时重算；按住 Shift 微调，点数值恢复默认。骰子换分布。点风向圆盘转 90°，也能拖方向、风速和阵风。下方两开关是身体、自碰撞，旁边是控制网最大拉伸率和控制点残余穿入，**不等于**衣片表面完全没有穿插。
- 拖视口旋转，滚轮缩放，F 重新取景，B 看骨架。← → 换动作、↑ ↓ 逐帧、空格播放。底部拖动吸附帧，Shift 拖动看帧间姿态。高窗口下可点右侧实时曲线定位对应关节。上方蓝线是计算进度；计算期间可继续调参或按 Esc 取消，按 Enter 则在当前结果算完后应用，再改参数会撤销这次应用请求。CPU 耗时指计算效果，不是绘制每帧的用时。
- Ctrl+C 复制配方，Ctrl+V 粘贴[配方 JSON](../examples/characters/summer-breeze.json)。也能将它交给 [CLI](cli.md#secondary-motion) 调用；配方不执行网络操作。
- Esc 取消；Enter 或点「生成动画」把预览变成可改的关节键。Ctrl+S 另存完整的角色工程。工程来自磁盘时请与原工程同目录另存。接收后不依赖模拟器，改了身体动作不会自动重算次级曲线。

## 动物工作台

四足动物可选灰狼、赤狐、猎犬、猫、虎、马、鹿、兔、熊。比如点「赤狐 → 飞扑」，拖到落地帧，点右侧「左前爪」查看脚掌曲线。步行、小跑、奔跑对应不同的支撑次序。动作是原地循环或单次表演，沿路线移动请另外设置根位移。

点顶栏的爪印。左侧就是可旋转的蒙皮预览，右侧选动物、调尺寸、点动作，底部拖时间。点骨架图标看关节。← → 换动物、↑ ↓ 换动作、空格播放、B 显示骨架、F 重新取景，Esc 取消。取消不会替换场景，也不改变原动作播放位置。

按 Enter 或点「创建角色」才进入动画工作区。点「时间轴」编辑创建时选中的动作；想换动作，先试听，再点「编辑此动作」。选轨道名定位关节，点迷你曲线直接跳到相应时间，滚轮查看其它关节。红绿蓝是该轨道变化最明显的 X、Y、Z 通道，Δ 表示位移；每行独立缩放，数值看右侧。取景按多个姿势的范围一次确定，播放时不追着肢体缩放。

新角色在内存里，Ctrl+S 保存工程、模型、绑定和时间轴。不要只传脚本给同事。角色动作也能从分组库添加或放入新组。终端可直接打开：

```powershell
./build/bin/vbuilder --preset dragon --anim fly
./build/bin/vbuilder --preset scorpion --anim sting
./build/bin/vbuilder --preset manta --anim swim
./build/bin/vbuilder --preset parrot --anim glide
./build/bin/vbuilder --preset deer --anim watch
./build/bin/vbuilder --preset cobra --anim strike --bones --time 0.36
```

## 紧凑桌面

默认以紧凑密度显示。1280 × 840 窗口中，顶部两栏共 65 px，场景树行高约 19 px。悬停显示名称和快捷键。要放大文字、图标和命中区可用 `vbuilder --ui-scale 1.25`。视口保持设备分辨率独立渲染，图标按最终尺寸重画，字体由系统按目标像素大小栅格化；并非缩放整张窗口截图。截图的 `ui_map` 返回物理像素坐标。

- 场景树每行：点名称选物体，点 UV 小格直接打开其 UV 工作区（蓝色表示已有 UV），点色点选中名称、颜色、金属度和粗糙度都相同的材质部件。Shift 点名称连续多选仍可用。
- 点列头三角形切换全列面数 / 顶点数。未选择对象时，属性栏按可用高度列出场景顶点数、三角面数、带 UV 件数和面数最多的部件；条长相对最大件，百分比为全场占比。点击直接定位。


## 道具刚体

在动画工作区打开已关联工程的场景，进入「约束 → 刚体」。用「下一道具」选择对象，给地面设为静态，给移动平台设为动画驱动。给挂在手上的道具设为动态，拖动时间滑块到松手帧，点击「在此帧释放」。预览后可以逐帧检查轨迹，查看 GPU 调度、CPU 复查和接触点数。用「保存刚体」保留可编辑计划，用「烘焙刚体」另存场景。参见[星盘掉珠示例](scene-timeline.md#rigid-props)。

## 关卡地编

打开关卡侧栏后按 Ctrl+Shift+V 粘贴[嵌套商铺示例](../examples/levels/arcade.json)一类的 JSON。省略尺寸时使用面板当前值。格宽、层高或占位冲突会拒绝整次摆放。每次粘贴普通配方都会新增一批部件，可整批撤销。

选中嵌套模块的墙板、门框或窗框，在关卡面板点击「切换模块墙板、门洞或窗洞」。每次按墙板、门洞、窗洞的顺序切换，只改所选实例的覆盖项。共享柱子和地板无法切换。编辑器重建并校验整批部件，选区跟随原来的墙面，Ctrl+Z 可撤销。

要单独重载一个实例，选中它的任意部件，点「拆分并复制」或按 Ctrl+Shift+I。这个操作按顶层实例拆分批次并复制单独的配方。修改副本里的模块定义后按 Ctrl+Shift+V，只有选中的实例使用新定义。拆分和替换各占一次撤销。共用柱子或地板时按「首次生成归属」划入不同批次，共享件只保留一份，每个批次各自带摘要并可独立重载；若选中实例没有任何独有几何，则保持原批次复制。

替换副本只适用于复制它的场景。另存为、换场景或关闭未保存的文档后请重新复制。

要替换已经放置的模块，选中这批部件中的任意一个，按 Ctrl+Shift+C。修改复制内容中的 `layout`，保留外层 `replace_batch_sha256`，再按 Ctrl+Shift+V。比如将示例里 `west/front` 的门改成墙。面板会整批重算并保留其它部件，Ctrl+Z 可以一次撤销。旧副本、手改过的生成行、缺失的批次注释或格位冲突都会阻止替换。改动模块定义时，还要更新或移除原配方中的 `modules_sha256`。

用 `vbuilder --workspace level` 进入，或在建模工作区右侧的「游戏 → 关卡地编」进入当前场景。无输入文件时默认生成 3×3 开顶房间及 175 cm 角色。「新建关卡」改用 3×3 空地板，并遵循文档切换保护。

- 选构件、楼层与方向。地板、敞顶房间和带顶建筑可调格数，从指定格向 +X、+Y 延伸。点「按坐标摆放」；或开启「点击摆放」，看蓝色范围后单击视口。橙边代表墙面、入口或角色与楼梯的前进方向，Ctrl 拖动仍可旋转。贴近平视时改用坐标输入。
- 每次成功放置可一次撤销。格宽和层高在首次放置后随源文件锁定；编辑已有场景时自动换算场景单位。使用可编辑脚本、场景模式、单视口，退出独显。不要在带绑定、时间轴或受保护工程层的文档中直接盖印。
- 点「导出」返回游戏导出选项，默认使用关卡配置和原点枢轴。角色是带挂点的静态比例参考，独立动画角色请用角色工作流。需要碰撞盒、出生点和门洞数据时，通过 [CLI 或 MCP](game-assets.md#level-layout) 生成布局。

<a id="gpu-viewport"></a>
## GPU 视口

在单视口播放场景时，「视图 → 镜头相机」按[时间轴相机](scene-timeline.md#shot-viewport)的机位、视场角、滚转和裁剪范围构图。关掉它即可恢复自由观察。大三角形使用共享的 4×4 瓦片组，小三角形保留细瓦片，两级合计仍限制每像素最多检查 4096 个面。

桌面单视口默认优先用 D3D11 Compute（Windows x64）或 Metal Compute（macOS arm64），在「视图 → GPU 视口」查看最近绘制的路径或关闭，启动时可传 `--no-viewport-gpu`。窗口呈现仍由 wang-gui 负责。投影、顶点明暗、背景、阴影与选中描边由 CPU 处理；GPU 逐像素选出最近三角形并输出颜色、深度与部件 ID。适用于静态建筑、关卡、变换预览、权重和已变形的角色。

动画播放、时间轴拖动、姿态和 IK 预览也优先用 GPU 计算四权重线性蒙皮。CPU 求骨骼矩阵与形态键，GPU 变形后回读顶点，再进入视口绘制。超过 100 万顶点或 4096 个关节、关闭 GPU 或遇到设备错误时改用 CPU。捕获数据的 `viewport_gpu.skinning` 和 `skin_reason` 与光栅后端独立。此路径不改变导出、离线采样或引擎对照。

线框模式在 GPU 上按每个可见像素到三条边的屏幕距离着色，保留实体模式的深度和拾取。四视图合成和引擎对照预览使用原路径。按画面和网格密度选 4、8、16 像素瓦片，跳过包围框内没有像素中心的微面。单帧超出 2048 像素边长、30 万三角形、1048576 个面与瓦片引用或单瓦片 4096 个面时使用 CPU。设备失败则本窗口停止重试。离线路径追踪有独立设备设置。

**实时 PBR（Material 模式，EEVEE 风格视口）**：视口的 Material 按钮使用 `RealtimePbr.wang` 的解析式实时 PBR，而不是路径追踪：读取扩展 Principled PBR 字段（emission、occlusion、alpha cutout、transmission/体积着色、clearcoat、sheen、specular color、anisotropy、iridescence、subsurface），合成 key/fill/rim 三点灯、演播室环境探针与软阴影，再经共享 `ColorPipeline` 做曝光/ACES 或 AgX/Reinhard/linear 视图变换、look 和 sRGB/linear 输出。插值颜色由 CPU 计算，仍由 GPU 光栅器完成像素覆盖；`StudioUi.viewport_pbr(json)` 可调 `key/fill/rim/env/exposure/rotation/view_transform/look/display/shadows`，`viewport_pbr_json()` 回读规范配置。cutout 按阈值剔面。

Material 视口按像素深度从前向后合成混合透明表面。GPU 对材质和已保存的绘制透明度做深度剥离，透过发片或窗户可见后方几何与视口背景。拾取保留最近的可见表面。开启屏幕光照时，GPU 在混合前逐层计算反射、漫反射、探针和雾。邻近像素提供第一遍合成的颜色和最近深度。最多剥离 64 层，每像素最多访问 65536 个面引用，剩余透射率不高于 0.0001 时提前停止。超出预算会报告原因并走 CPU。CPU 按扫描线合成材质透明度，不采样绘制贴图。两条路径都在线性显示空间混合，软阴影仍为轮廓近似。

在「视图」中分别开启反射和间接光，或启动时传 `--viewport-pbr examples/characters/noon.viewport.json`。可调 `reflections`（0 到 1）和 `bounce`（0 到 2），默认都为 0。在 GPU 光栅后，第二遍计算读取同帧的可见面、颜色与深度，沿反射方向搜索交点，并按距离、遮挡和法线估算邻近表面的漫反射。这两项只使用屏幕可见信息。捕获 JSON 的 `viewport_gpu.screen_lighting` 单独标记计算后端，`reflected_pixels` 和 `bounce_pixels` 记录有效像素。CPU 回退保留解析光照，跳过这些 GPU 效果。

用[庭院预设](../examples/levels/meridian.viewport.json)或单独开启「探针间接光」和「体积雾」。`probes`（0 到 3）调整间接光强度，`fog`（0 到 5）指定穿过场景最长边的光学厚度，两者默认关闭。CPU 根据姿态更新三角形层次包围盒。GPU 对 12³ 个探针各发出 48 条射线，采集屏幕外表面的漫反射、自发光和天空可见度。体积雾在场景包围盒内沿视线积分 12 次，只作用于有几何覆盖的像素。每个表面采样点只使用朝向法线半球的邻近探针。GPU 沿采样点到探针的有限线段检查三角形遮挡，按材质透明度和透射系数衰减穿过玻璃的贡献。单条线段达到 192 次节点或三角形访问时舍弃该邻居。该限制可能使密集场景变暗。体积雾仍使用粗网格，遮挡检查不读取逐像素绘制蒙版。回读 `probe_rays`、`indirect_pixels`、`fog_pixels` 查看实际计算量。

打开带[笔触的工程](agent.md#painted-delivery)，在「视图」启用「槽贴图」，默认每个有材质槽的部件用 256 × 256 像素。通过配置的 `paint_size` 指定 32 到 1024，设为 0 关闭。CPU 按绑定姿态烘焙，GPU 对动画后的每个像素做透视校正和双线性过滤，读取基色、ORM、切线法线和发光。遮罩透明区域允许选取后方物体。当前支持单视口工程和关联镜头角色，CPU 与四视图预览不显示槽贴图。

`vbuilder` 是原生编辑器，`vbuilder-cli` 是独立无窗口入口。两者共享 Wang 的键位解析、动作采样和文件写出实现。普通编辑和导出不需要 Blender、Python 或外部转换器。

## 启动场景

无参数启动打开相机。打开自己的 `.vproject` 可继续编辑已有角色。旧角色预设保留用于工程兼容性检查。

### 另存角色工程

打开可编辑角色，在顶部点「人物文件夹」，回车即可用建议的新文件名。工程保存当前脚本、实际蒙皮（含锁定权重）、骨架与稳定关节 ID，以及已编辑或打开的时间轴。动作库中仅预览的素材不会变成新动作；先点「编辑此动作」再保存。姿势或 IK 尚未打键时先打键或重置。

保存会重建并核对动作，再创建同名的 `.vbuilder`、`.binding.json`、可选 `.timeline.json`，最后写 `.vproject`。目录内文件同名或源版本过期时停止，不会覆盖。已有工程需另存到原目录以保留相对引用。成功后自动打开新版本，保留视角和当前帧，可直接交给 `vbuilder-cli agent inspect` 或 `timeline bake`。权重绘制后也可按 Ctrl+S 保存整套角色，不必单独导出再手工关联。

## 参考与动作编排

**Reference** 打开独立 PNG，支持 Wipe、Ghost、Only、Off、Shift 拖动和 Shift 滚轮。先做[单帧评审](art-review.md)，未通过不继续。进入「动画」点「编辑此动作」或「新建空白动作」，拖到目标帧，调关节旋转或位移，按 Ctrl+S 保存，点「导出当前」生成单动作文件。需要拼接素材时用「新建序列」。片段叠加、自动关键帧、撤销重做、热加载、引擎检查机位见[时间轴](timeline.md)；手脚目标见[双骨 IK](ik.md)。

### 视口下方的五行关键帧

打开没有片段的可编辑动作，标尺下直接显示最多五行，不用离开 3D 视口。点关节名或右边的 XYZ 表选关节；点旋转图标切到位移。滚动各自的关节列表，滚动标尺可缩放时间，点适配图标恢复全长。

点空白处定位，拖动菱形整帧移动，Shift 点选多个关节的键一起拖。松手后一次提交，跟随抓住的键。Esc 或右键取消拖动。与完整关键帧表共用碰撞检查、循环首尾保护、撤销和保存。含动作片段的时间轴仍显示片段和事件。

### 片段编排

在有时间轴的「动画」工作区点叠放条形图标。模型不被对话框遮住，仍能旋转视角、播放和逐帧检查。工具悬停显示名称和当前面板的快捷键。

- **拼动作**：右上书架 → 点动作 → 点带加号的片段追加。另两个图标用于从当前帧叠加和替换选中片段的素材。蓝色为选中片段，紫色为有骨骼遮罩的片段。每条独立一行，后面的片段在前面的基础上混合。眼睛切换启用，圆心单独播放，锁保护片段。
- **剪时间**：点标尺定位，空格播放，左右键步进，上下键切换片段。拖条移动，拖左右端裁剪，按住 Shift 拖右端变速拉伸，拖上沿圆点调整淡入淡出。拖动时按 Esc 取消，松手一次记一条历史。S 在播放头切开，Ctrl+D 复制，Delete 移除。滚轮滚动列表，指向标尺或按 Shift 滚动可缩放，Home 适配全长。
- **混合**：设「过渡帧数」，选后一个片段点交叉图标，自动对齐前一条同遮罩动作的尾部。点人体图的手臂或腿选骨骼分支，Shift 加减分支。非人形骨架可用关节箭头与分支按钮。曲线画的是片段自身权重，此后仍可能叠加局部键和 IK。
- **交付**：Ctrl+S 保存时间轴，或将合成结果[烘焙为可编辑副本](timeline.md)。原素材不被改写。现有时间轴若打开了自动保存，片段本身仍按时间轴的保存规则写回。

## 曲线、雕刻、权重、节点与渲染

### 梳理命名发束

打开 [万汐脚本](../examples/characters/wanxi/wanxi.vbuilder) 或含 `# @hair_locks` 标记的独立脚本。同一目录需要有能重建发束的 `hair.guides.json`。选中发束后进入「曲线 → 梳理发束」。也可以在视口里单击发束，用 Ctrl+F 按 ID 查找，或通过侧栏前三行依次切换组、发束和控制点。密集的刘海可用「单独显示发束」放大查看。

- 橙点标记固定发根。拖动其余点沿相机平面梳理，松开记作一笔，拖动时按 Esc 或右键取消。用 XYZ 微调模型坐标，步长按毫米换算。影响半径按发束弧长的百分比衰减，设为 0 时只改选中的控制点。
- 半宽每次乘或除以 1.08，滚转每次增减 5°。细丝仅支持在发梢以 100% 半径扭转。平滑保留两端，色板作用于整束。动作与 [Code Mode](agent.md#hair-guides) 共用同一套校验。
- Ctrl+Z 撤销，Ctrl+Y 重做。Ctrl+S 或「另存发型副本」把脚本和引导线一起写入一个全新的目录。原脚本仍然打开，草稿不会自动写回。打开副本可以继续梳理。另存只包含模型源文件和引导线，绑定和动画需按[角色构建流程](../examples/characters/wanxi/README.md#本地构建)重建。

Apple Silicon 的大型单视口预览复用 Metal 上的几何。连续拖动时只更新当前发束的位置和材质，按显示分辨率绘制，最长边最多 2048 像素。松开后恢复 Cel 逐角平滑法线。画面尺寸允许时，每个显示像素取四个样本，Metal 在显示时过滤颜色。点选和深度继续使用原始采样结果。跳过几何版本、拓扑变化或超出原取景范围时会重传或回到常规绘制。

### 纹理、几何场与权重

**在模型上画颜色**。在已保存的工程中选一个有 UV0 的部件，进入「雕刻 → 纹理绘制」。没有材质槽时，第一次绘制会给全部面创建 `brush` 槽。有多个槽时，在开始绘制前用「下个材质槽」选定一个。选择半径、强度和线性 RGB 百分比，在静止模型上拖动。Ctrl 擦除，Shift 旋转，Esc 或右键取消本笔。每笔松开时更新贴图并产生一次撤销记录。

笔触中心取自当前部件的可见深度，半径按该处的透视比例换算为模型单位。笔触跨 UV 缝，球形范围可能覆盖同一槽内薄片的背面。每个槽合计最多 256 个采样点。「另存绘制工程」写入同目录的新工程，「保存笔触计划」写入可用 `agent apply` 重放的文件。原工程变化时仍可保存计划，需核对版本后重放。打开新工程后用[槽贴图和引擎导出](agent.md#painted-delivery)核对结果。

在「曲线 → 几何场」选中未绑定网格，打开 [pleats.field.json](../examples/pleats.field.json)。用左右按钮选择节点，可修改、添加、删除或设为位移输出。驱动参数可输入 `{"height":[0,0,0.25]}`。时间设为 500 毫秒时，示例从初值计算 30 步。侧栏显示实际计算后端、步数与输出节点。复制操作可交给 [Agent](agent.md#geometry-fields)，保存几何场会把参数覆盖值写为新文件中的默认值。节点历史独立于场景撤销，点「烘焙几何场」后才会向场景添加副本。

在权重面板打开 **权重图层**。绘制、擦除、平滑和修复各产生一个可调图层，锁定和解锁仍作用于顶点。用左右按钮选层，调整不透明度、上下移动或移除图层。设为 0 可暂时关闭一层。撤销和重做同时恢复图层与权重。点 **合并图层** 保留当前权重并退出分层编辑。用 **另存角色工程** 保存可编辑图层，单独导出的绑定仅含合成权重。详见 [Agent 蒙皮层](agent.md#weight-layers)。

在节点编辑器选已连接的输出通道、UDIM 格号和分辨率（64–2048），点 **Bake PNG** 另存图片。目标必须已有 UV 且场景已保存。烘焙取当前节点图和磁盘上的场景，保存对话框打开期间如果场景发生变化，请重新发起。详见[通道和取样规则](texture-tools.md#udim)。

从视口底部切换，或用 `--workspace curves|sculpt|weights|nodes|render` 直接打开。侧栏较矮时可滚动。与原有建模、UV、骨架共用同一工程，不加载第三方插件文件。

权重工作区的「修复权重」（Hammer）用于成片尖刺：刷过所有坏点，留一圈正常邻点。工具从边界向内重建，不采样选区内的旧值；最后才按笔刷强度和衰减混合。锁定目标或刷满整个连通块会拒绝整笔，成功可撤销、重做并另存绑定。

在可编辑动作右侧，点 **X、Y、Z 下方数值**，直接输入角度或场景单位的位移（如 `-3.125`），回车写入当前帧，Esc 放弃。输入是局部轨道的绝对值，不会重复叠加 IK 解算；按加减号仍以步长增减。如果编辑期间动作、帧或关节发生变化，会阻止写入。绿色菱形提示自动插帧。可从 `--ui-map` 的 `channel` 目标定位 `x/y/z/tx/ty/tz`。

动画 → 编辑此动作 → **关键帧表**：每行是一条关节轨道，一个菱形是这一帧的整组键，空心方块是循环首尾。点左侧名称切换关节，点帧标尺定位。滚轮滚动关节，Shift+滚轮缩放时间。点击空白处定位后按 I 插键。底部图标条按选择、时间、插删、复制粘贴、曲线分组；悬停「?」查看操作方法。

- 拖动菱形挪帧，拖空白处框选，Shift+单击加选或减选，Ctrl+A 全选。Shift+左右键整组挪一帧。缩短或拉长时间以最早的选中键为中心，显式切线斜率同步调整。
- Ctrl+C 复制，点标尺，再 Ctrl+V 粘贴。Ctrl+Shift+V 左右镜像粘贴，按对称关节名配对，反转 X 位移及 Y/Z 旋转与对应切线。已有键、越界、破坏循环首尾或缺少对应轨道不会覆盖原动作。按 Delete 删除。整次修改只占一个时间轴撤销步骤。
- 点「编辑曲线」细调当前行。选择「保存」或 Ctrl+S 保存整个动作；新动作需指定文件名，外部改动不会被静默覆盖。

动画 → 编辑此动作 → **曲线**：默认只显示当前关节的旋转。用左右箭头切关节，带位移的轨道可以切换到「位移」。红、绿、蓝分别对应 X、Y、Z；点单轴可以分开重叠的键。点击上方帧标尺定位，按方向键左右逐帧移动；滚轮缩放，「适配」恢复全景。

拖键时自动对齐整数帧。空白处框选，Shift 加选，上下键微调数值，Shift+左右键前后挪一帧。选「阶梯」让动作停住再跳变，「线性」匀速过渡，「贝塞尔」用金色手柄调整速度。选中同一旋转组的键后，「欧拉修复」处理整组三轴曲线（需同步键时间；导入曲线用相同的 `rotation_group` 和各自的 `component: x/y/z`）。

「写回动作」和关闭面板都会将修改过的轨道应用到内存时间轴（包括插值、手柄、增删键和轴间不同的时间）。未改轨道与动作标记不变。循环副本首尾联动，不能移走接缝。图表内 Ctrl+Z 撤销一步图表编辑，关闭后时间轴撤销一次完整写回。Ctrl+S 写回并保存文件。若原动作已被其他操作更改，将拒绝覆盖；连续点两次「重载动作」可放弃图表改动。

- **曲线**：预览编织线缆、贝塞尔锥管、链环阵列或 NURBS 曲面。直接拖动控制点或改 XYZ、所选点权重、股数、扭转等；「加入场景」才会新增可撤销的脚本部件。「复制表达式」可放到脚本继续编辑。
- **散布**：「曲线 → 散布」选择源物体和另一个表面物体，调整数量、随机种子、间距、法线 Z 下限、尺寸、偏移和跟随法线。原点作为落点；间距不是碰撞检测。预览显示散布结果和表面。「添加散布」保留原部件，嵌入输入快照并新建可撤销的脚本部件；输入各限 5 万面、10 万点。更多参数见 [scatter](spec.md#surface-scatter)。
- **沿线变形**：先选有足够分段的脚本部件，再到「曲线 → 沿线变形」。点轴向按钮切换正负 XYZ，拖动控制点，调整权重、粗细、末端比例及扭转，在原网格上预览；「弯曲选中物体」会追加可撤销的 `curve_deform` 修改器。横截面以模型原点处的所选轴为中心。
- **项目贴图**：在已有材质槽的工程中选中物体，切到渲染，点「基色贴图」循环选取该部件的内嵌图片，调「贴图帧」后点「路径追踪渲染」（Trace frame）。按原图的 FPS 采样，可将当前秒数与槽名保存到 Look。桌面一次选择一个部件的基色图；按面绘制的效果可通过 [Agent 烘焙](texture-tools.md#flipbook)合入贴图。
- **.wang → 内置工具**：选择倒角外壳、多级球体、两类挂点角色、花瓶、握柄或空心盒，调参数后「从预设新建」。对已有可编辑静态封闭部件用「为选中物体生成 LOD」，保留原件并一次追加两个减面副本（目标 50%、20%），可整组撤销。生成后独显，避免重叠显示；运行时按级别切换，不应同时绘制。外部代码在独立的「扩展插件」页。
- **重建副本**：在雕刻侧栏选「体素副本」「四边面副本」或「场引导副本」（Field copy），体素分辨率 16–96，四边面/场引导松弛 0–8。场引导副本从多实体有符号距离场在每个对偶单元求解 QEF，利用穿越边法线保留锐边，输出可编辑四边面对并记入面配对层；原件保留，新副本独显、一次撤销，不转移 UV、蒙皮或动画。Agent 对应操作 `model.remesh` 支持 `quad`、`voxel`、`field`。
- **动态拓扑**：雕刻面板中可选，默认关闭。目标边长 4–96 像素（默认 16），按当前视图换算为模型单位。松开时对笔刷影响范围及对称区域最多做两轮长边细分，再执行笔刷，整笔一次撤销。未打开「镜像 X」时可另开「折叠短边」，打开镜像后则可独立启用「成对折叠」：细分后、笔刷变形前尝试将长度小于目标 35% 的局部短边收缩到已有端点。只处理有影响的内部顶点，避开边界、UV 缝、锁定点和翻面风险。

- **雕刻**：左键拖绘，松开提交一笔；Esc 或右键取消，Shift 拖动旋转，Ctrl 反转隆起/凹陷。默认按物体 ID 和深度过滤遮挡点；穿透模式可影响背面。单个部件最多 25 万点。抓取只移动起点笔圈内的顶点。可开启 X 轴对称；找不到唯一匹配点会拒绝整笔。关联绑定或动画的工程使用 [Agent 计划](agent.md#look-and-brush) 同步更新。
- **权重**：优先读工程绑定，否则按人形试绑。可按顶点总影响选择主要关节。切换部件、关节，绘制、擦除、平滑或锁定；蓝至红显示插值权重，灰紫表示锁定。每个部件独立撤销、重做。修改供本次会话动作预览使用，**请在换场景、修改几何或关闭前导出新绑定 JSON**，不会覆盖源绑定。
- **节点**：预设模式可设置双色、混合量、粗糙度、金属度、自发光、条纹或棋盘，点击表面节点的混合/A/B 改接底色。点「Edit nodes」进入完整节点编辑器：可添加 21 种内置节点（程序纹理 checker/gradient/noise/brick/wave/voronoi、颜色 value/invert/map-range/separate/combine、数学运算、ramp、法线、菲涅尔、纹理坐标/位置、纹理采样、遮罩等），删除非输出节点，点击输出端口后点击目标输入端口接线（点击已连接输入可断开），并在侧栏编辑参数与颜色；「Palette preset」恢复内置双色图。「Copy graph」复制当前 `vbuilder.material-graph/1` JSON。球体是路径追踪预览。打开「渲染时启用」将该部件纳入渲染配置，不会改写网格或 GLB 材质。要保存到模型，在可编辑脚本中选中部件，点「写入 PBR」；它会追加一条可撤销的 `material(...)`，将当前图接线对应的底色、金属度、粗糙度、自发光等 PBR 字段写入后续 GLB；条纹、棋盘与玻璃仍是渲染覆盖，不走标量烘焙。点「玻璃」开启 100% 透射，或调「透射率 %」混合原不透明材质；「折射率 ×100」的 150 代表 1.5。「B 色吸收」按厚度着色。用法线向外的封闭网格，建议 4–6 次反弹；嵌套介质最多 8 层。在美图通道且反弹至少两次时，可在渲染面板底部调节「焦散光子数」。从 4096 开始，0 关闭。详见[采样预算](agent.md#look-and-brush)。
- **渲染**：首次进入追踪一帧。「自动」优先尝试硬件计算，初始化不可用时回退 CPU。选「GPU」强制硬件，并可点「切换显卡」在自动选择和可用编号之间循环。Windows 用 DXGI 编号；macOS arm64 的 Metal 后端仅暴露系统默认设备 0（待真机验证）。更换设备会取消在途任务，点「路径追踪渲染」重算；页眉显示实际设备，底栏的窗口显示驱动不是渲染设备。配置 JSON 保留选择；跨机器复用时移除 `adapter`。在面板下方切到「透视」，可调垂直视角、光圈半径（场景包围盒对角线的千分比）、焦面偏移（百分比）。「对焦所选」使用当前部件的轴向中心；「对焦中心」清除目标。光圈为 0 时使用针孔模型。渲染面板提供 4:3、720p、1080p 和 4K；后三项切换到 16:9。3840×2160 需要 GPU，每像素最多 8 次采样，实际可用值还受场景复杂度限制。GPU 模式下，HDR、引导缓冲、降噪、辉光和色调映射留在显卡上。默认开启按深度、法线与底色引导的降噪，可关闭以检查原始采样。调整相机、采样、反弹、通道或合成参数后点「路径追踪渲染」，再存新 PNG 或配置 JSON。CLI 使用相同的 [渲染契约](agent.md#look-and-brush)。交互渲染按批次推进，可点「取消渲染」或按 Esc，未完成的像素不能保存。同一设备与种子下，命令行和交互分批使用相同的采样顺序。

## 悬浮工具与 Agent 协作

**看图标操作，悬停读名称。** 顶部从左到右是建模、动画、脚本和专注；右侧星光为 Agent 协作，放大镜查找命令，滑杆打开设置。左侧工具条负责选择、移动、旋转、缩放、添加和网格编辑。在图标上停留约 0.27 秒显示当前语言的名称，有可用快捷键时同步显示键位（例如 Blender 移动为 G，Maya 为 W）。底部问号提供视角操作提示。拖动时隐藏提示，弹窗打开后只提示弹窗控件；对象、关节、数值、风险和确认仍用文字。控件 ID 不随显示语言和图标变化。

视口下方居中的工具栏依次切换建模、UV、骨架、四视图、曲线、雕刻、权重、节点和渲染。深色模式使用中性灰黑分层、蓝色主操作和半透明悬浮层。设置中的「玻璃浓度」可点击或拖动：0 为最透明、100 关闭背景采样；应用后保存到 `preferences.json` 的 `glass_tint`，旧配置默认 38。已配置时 Esc 放弃预览。此效果只用于桌面，不进入模型导出或离线渲染。

选中可编辑零件 → 左栏「网格编辑」→ 点左栏的「点」切换到「边」 → Shift 追加一条连续边链或边环，关闭衰减，在修改页使用成环、等距或拉直。成环要闭合，拉直要开放，不支持分叉路径；失败查看底部原因，成功可撤销和重做。三角化平面建议精确选边，避免选点时自动包含对角线。

顶部 Agent 按钮打开本地交接面板，不连接网络。点「复制上下文」或 Ctrl+C 复制当前状态。「复制请求」为可检查的已保存文件生成含文件路径的只读 inspect 请求，其余情况生成 spec。也可用 `--agent-panel` 打开，截图加 `--json --ui-map` 可得到[控件坐标与状态](agent.md#desktop-context)。

「复制 Code Mode」生成可粘贴给 `code_execute` 的参数。场景已保存时，程序核对文件摘要，再返回选中部件的行号和操作数。预览已保存的动作编排时，参数还包含当前帧、动作库摘要和编排内容。分享前请检查本机路径和编排数据。仍有未保存编辑时只复制工作区和选区信息，编辑器会等本地修改处理完再自动重载外部保存的场景。

显式验证编辑器时，在 PowerShell 7 执行 `./scripts/test-studio-window.ps1 -Scene layout,hover,dock,edit,rig,uv,library,action,graph,dope,strips,mask,sources,baked,save,project,project-open`。测试入口按控件标识查找中心并走桌面命中与快捷键处理，随后把同一编辑器状态交给正式原生窗口绘制和截图。`hover`、`dock`、`mask` 固定悬停坐标，其余截图不受真实鼠标位置影响。截图和设备回执在 `build/test-out/studio-window/`，不操作用户工程。不注入操作系统鼠标事件，也不把有截图等同于人工视觉检查。可选 `-Language en`。

### UV 和骨架工作区

进入 UV 工作区时保留选中部件，未选择则定位到第一个部件。没有 UV 时，点击画布中央「智能展开 UV」，看到蓝色 UV 岛后即可选择、移动或打包。只读模型不会提供写入入口。中文界面为露弥的部件、人形关节及内置动作显示易读名称；对象搜索可用「腮红」或原始 ID。名称只用于显示和检索，不写回部件、关键帧、控件目标或输出文件。

- **UV 选边模式**：打开右上角「选边模式」，在 UV 图上点击双侧边多选，再点取消；红色高亮同一几何边的两侧。打开「手绘选边」后沿边拖动可连续追加，按住 Ctrl 起笔为擦除，Esc 或右键取消当前笔。重复经过同一边不反选，拖出图外暂停，松手只确认选区（最多 4096 条），不改模型。首条边所点侧为基准面，可用「切换侧面」反转。「切开 UV」按当前步长沿 U 移动基准面一侧，需要选完整切口。「对齐缝合」固定基准岛，移动、旋转并等比缩放另一个岛。「平均缝合」只平均缝上的角点。每次操作可单独撤销，改动后清空选边。
- **UV**：点左右箭头换部件。点「智能 UV」生成或重新展开，点图中的三角面选岛（叠放时重复点击轮选），也可用岛序号旁的箭头切换。蓝色为当前岛，开启接缝时以金色高亮边界。可调 UV 步长、平移、绕包围盒中心旋转和缩放、整层打包。在图中按住选中岛拖动可实时预览平移，松手后以一次 `uv.transform` 提交；Esc 或右键取消并恢复原位。侧栏「Relax」以选中岛两端 UV 角点为固定点迭代松弛，「Density」按 1024 目标图集和当前 `px/m`（128/256/512/1024 循环切换）调整密度，均写入单步可撤销修订。导入只读模型仅供查看；带绑定、受保护数据或关联层的修改请走 Agent。单部件显示上限 25 万三角面。
- **骨架**：角色和已关联绑定优先使用工作区绑定，其余模型需点击「绑定预览」。可在骨骼列表滚动和点选关节、切换局部与世界坐标、旋转或重置姿势，创建四肢 IK，拖动目标或极向手柄，切换权重观察蒙皮变化。IK 使用匹配关节命名的两段链，拖动松开后求解。没有打开时间线时为本地临时预览。已打开时间线时可显式把姿势或 IK 写入当前时间线，再按正常流程保存。预览不等于重写绑定文件。

## 第一次使用

首次正常启动会出现操作习惯选择器。默认简体中文，Tab 或语言两侧的箭头切换至 English。用 1–7 选择键位，Enter 确认。之后点击 Settings（设置）或按 Ctrl+, 重新选择；已配置时 Esc 放弃未应用的选择。安装或删除文件是独立操作，不受取消设置影响。桌面启动参数只影响此次会话，除非在设置中确认。

```powershell
./build/bin/vbuilder --lang en --preferences
./build/bin/vbuilder --lang en --keymap blender --preset camera --tool move --select 'Focus ring'
./build/bin/vbuilder --lang en --keymap maya --anim sprint_left --time 0.13 --bones
```

| 预设 ID | 名称 | 移动 / 旋转 / 缩放 | 适配 | 常用操作 |
|---|---|---|---|---|
| vbuilder | vbuilder | W / E / R | F | G 网格，Z 着色 |
| blender | Blender | G / R / S | 小键盘 . | 中键绕转，Shift+中键平移，Shift+D 复制，F3 搜索 |
| maya | Maya | W / E / R | F | 4–7 切换着色，Space 专注，Ctrl+Space 播放 |
| max | 3ds Max | W / E / R | Z | T 顶视，F 前视，F4 着色 |
| cinema | Cinema 4D | E / R / T | S | 9 选择，I 隔离 |
| unity | Unity | W / E / R | F | Ctrl+P 播放，Shift+1–4 着色 |
| unreal | Unreal | W / E / R | F | G 着色，F11 专注，Ctrl+P 播放 |

这些是常用操作的兼容子集，不是其他软件的完整输入模拟。预设以外的指令以 `studio resolve` 返回的 bindings 为准。移动、旋转、缩放可拖动选中物体的 X/Y/Z 彩色手柄，Ctrl 吸附，Shift 微调，松开提交为一条可撤销的场景编辑；Esc 或右键取消拖动。键盘也可选 X/Y/Z，再用左右箭头调整；缩放工具初始为等比缩放。摄像机操作不修改工程。对导入网格只读；源场景需要能定位到对应的命名 part。

## 动作与导出

### 分组动作库

骨骼配对时，可在预览下方沿 X、Y、Z 轴每次校正 90°，也可复位。精确角度可粘贴三项配对，例如 `["mixamorig:Hips","hips",[90,0,0]]`。轴向校正随配对一起撤销、重做和保存。先确认预览，再另存为新组。

**一份 GLB，多段动作**：Ctrl+I 打开 [三段动作示例](../examples/motions/gestures.gltf)。选择片段试播，确认入库后点「编辑副本」改键。采样率留空跟随文件，缺省为 30 帧/秒。本地分离式 glTF 需自行填写 BIN 路径（多个用 JSON 数组）。Git 和 HTTP 仅支持自包含文件。这里只导入骨骼动画；需要形态键时请用工程导入。

**整库导入**：Ctrl+I 输入[本地目录](../examples/motions/capture)，或选 Git 并填仓库地址，无需逐个选动作。Git 优先读取根目录的 `motions.json`，没有时递归读取 BVH；只想导入某个子目录，在「Git 路径」填 `clips/`（末尾有斜线）。导入过程中显示当前文件和序号，允许取消。确认前用 Ctrl+F 按名称、标签或骨骼筛选、方向键切换试播；搜索只改变预览，不改变入库范围。确认按钮显示**整组**数量，旁边的复制图标可复制来源校验值。任一文件有错都不会安装半个组。

没有清单也可以导入 [挥手 BVH](../examples/motions/capture/wave.bvh)：Ctrl+I 填文件路径、HTTP(S) 直链或 Git 仓库和 `.bvh` 相对路径，确认后选择编辑副本。保留原关节名和非人形轨道；身高及位置基准按骨架估算，建议先核对预览再用。

在动画页按 **Ctrl+F**，或点右上角书架（编辑中的动作点层叠图标）。左侧选组，中栏用空格组合检索词，例如 `回望 head` 或 `转身 once`。点标签可直接筛选，点时长或轨道数可升序、降序、还原。星号或 Ctrl+D 收藏到本机，按完整动作键区分同名动作。上下键换行，滚轮翻页。右侧小骨架用当前角色预览，支持暂停、拖进度和换视角，不改变工程的播放位置。

- **导入**：库内 Ctrl+I，选择本地、Git 或 HTTP，填清单路径或仓库地址。Git 默认取 HEAD 的 `motions.json`，也可以指定分支、提交和子路径。Git / HTTP 在后台分步获取，显示当前步骤及耗时。Esc 或“取消”立即返回并丢弃迟到结果；已启动的子进程结束后才清理临时目录，期间可继续编辑，不能并发发起第二次传输。预览会取回并核验数据，不写入动作组；确认直接用预览时的字节，绝不重新拉取。已有同名组时预填新组名，不覆盖。使用公开 HTTPS 直链，不要粘贴凭据。详见 [Git 与 HTTP](cli.md#motion-import)。
- **使用**：回车在主视口播放；用编辑图标制作关键帧副本；已有时间轴可追加片段。灰色断链表示没有匹配的关节，可用骨架图标只看有匹配的动作；有匹配不等于所有关节都已映射。
- **配对**：选已导入的动作，点链条 **Ctrl+M** 处理整组，点分支 **Ctrl+Shift+M** 只处理本条。左边点源骨骼，中间按中文或原名搜索目标，或直接点右边预览的骨头。蓝点表示当前动作有这条轨道；点左下进度行切换试播。橙色待处理，锁定的目标须先解除原配对。左、右漏斗分别只看未配对和空闲骨骼。
- **另存新组**：未使用的轨道要逐个点禁止符号跳过，每个动作至少保留一条。Ctrl+Z / Ctrl+Y 撤销或重做，Ctrl+Shift+C 复制[映射 JSON](cli.md#joint-mapping)，Ctrl+Shift+V 粘贴整份替换。Ctrl+Enter 写入独立新组，Esc 放弃。示例：导入 [stage.json](../examples/motions/stage.json)，把 `Look_CTRL` 配到「头部」，其余五项可自动配对。按名称和身高重定向，不自动纠正不同骨架的局部坐标轴。
- **创建**：左下新建空白动作。编辑后点书架加号，填组名、组内编号、显示名和可选标签，保存当前骨骼动作。组不存在会创建；已有组只追加不覆盖。此操作不代替保存当前工程。选自定义组后点导出，写到一个新的 JSON，可提交到自己的 Git 仓库。

**分组动作。** 用 `anim library import examples/motions/motions.json` 安装到同一用户目录，搜 `atlas/look_back`。用 `anim library add 角色.vproject --group mine --id turn --name 转身` 把角色工程的骨骼动作单独入库，用 `anim library export mine -o motions.json` 分享该组。每组单独校验，重名时换组或改名，不静默覆盖已有动作。

- 在「动画」加载角色，或绑定当前站立的 Z-up 人形。点击动作直接播放，点分类筛选，滚轮翻页。点「搜索」输入中文名称（如「行走」）或原始 ID（如 `walk`），回车确认，「清除」返回全部动作。Space 暂停，左右箭头步进，B 显示骨架，拖动时间轴定位，关节切换器显示角度和轨道键。播放快捷键依预设而变。
- 内置 128 段程序化动作：20 核心、32 移动（8 套步态 × 4 方向）、32 战斗（16 对左右镜像）、24 社交和 20 交互。不是 128 段独立动捕；自动绑定采用命名和比例启发式，内置动作库本身不包含 IK 或足底锁定；曲线编辑由桌面 Graph Editor 与 CurveEdit 单独提供。
- 点击 Bake clip 左边的格式按钮循环 GLB、glTF、BVH，烘焙当前片段。Bake all GLB 烘焙全部并回读检查关节、权重、四元数和动作数。GLB/glTF 包含网格、蒙皮和动画，BVH 只含单段骨架动作（Y-up、厘米、接近 30 fps，循环不重复最后一帧）。CLI 的 `--height` 以毫米计，默认 1800，绑定前换算为场景单位。
- Layout → Game 选择引擎、类型、枢轴和格式，导出文件与资产清单。GLB、glTF 是首选交换格式。glTF 的 JSON 和 .bin 必须一起交付；非 URI 安全字节和波浪号编码为 `~HH`，使用返回值 written 获取实际文件名。
- 静态 FBX 7.4 ASCII、DAE 1.4.1 和 USDA 是几何交换子集（Y-up、米，网格、基础色、已有 UV），不包含纹理打包、完整 PBR 或 DCC 工程数据。带骨骼、蒙皮和单段动作的 FBX 7.4 ASCII 由 `anim bake ... --anim CLIP -o out.fbx` 写出，见[骨骼 FBX](fbx-skel.md)。OBJ、STL、PLY 在游戏导出中使用目标原生坐标，普通 eval/convert 保留 Z-up。侧车 .rig.json 只可用于 GLB/glTF。不假设所有引擎接受同一种 FBX 方言，接入前请在目标版本实测。
- 默认自动保存开。工程、程序和场景分别是 .vproject、.wang、.vbuilder；不要运行不可信的可执行扩展。

## JSON 扩展

默认目录：Windows 为 `%LOCALAPPDATA%/vbuilder`，macOS 为 `$HOME/.vbuilder`，也可指定 `VBUILDER_HOME`。每个扩展是独立 UTF-8 JSON 文件。内置资源不可删除。ID 为 1–48 个 ASCII 字母、数字、下划线或短横线；文件名为 `ID.json`。设置中的 Install JSON 接受文件路径，依据 schema 识别类型并以文件名作为 ID；切换扩展后点两次删除按钮确认移除。也可以直接编辑对应目录中的文件。

| 目录 | schema | 数据 |
|---|---|---|
| locales | vbuilder.locale/1 | name、strings。键为英文界面消息 ID，点号改下划线，未提供的消息回退英文。程序日志、用户对象名和动作 ID 不翻译。 |
| keymaps | vbuilder.keymap/1 | name、base（内置 ID）、bindings。键为动作 ID；值例如 G、Shift+D、Ctrl+Shift+S、Num1、F3。空值解绑。覆盖项占用已有组合时解除旧绑定，同一文件内重复组合无效。 |
| motions | vbuilder.motion/1 | name、duration（秒）、loop、tracks。键为标准人形骨名，值为按时间严格递增的 2–1024 行 [u,rx,ry,rz] 或 [u,rx,ry,rz,tx,ty,tz]。u 必须从 0 至 1；局部欧拉角单位为度，平移以 1800 mm 参考骨架为基准。运行时 ID 为 custom_ID。 |

编辑器每约 0.9 秒扫描一次。外部写入无效修订时保留上次有效版本并提示，修好后生效；从磁盘删除立即在下次扫描卸载。使用中的语言、键位缺失时分别回退 English 与 vbuilder；移除当前动作后暂停并回到首段。启动参数 `--no-reload` 关闭文件监听，截图模式不监听。热加载仅针对数据包，不会执行其中的指令或代码。

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli studio list --lang en --json
& $cli studio resolve --lang en --keymap blender --key G --label Layout --json
& $cli studio template locale --lang en | Set-Content -Encoding utf8 build/my-en.json
& $cli studio template keymap --keymap maya --lang en | Set-Content -Encoding utf8 build/my-map.json
& $cli studio template motion --lang en | Set-Content -Encoding utf8 build/nod.json
& $cli studio install locale en-studio examples/studio/en-studio.json
& $cli studio install keymap artist examples/studio/artist.json
& $cli studio install motion greet examples/studio/greet.json
& $cli studio use --lang en-studio --keymap artist
& $cli studio check --json
& $cli anim pose examples/characters/human_180.vbuilder --anim custom_greet --time 0.56 --render build/greet.png --json
& $cli studio remove motion greet
```

`list`、`resolve` 和 `check` 不写配置；`use` 才将选择写入 preferences.json。安装不会覆盖同名扩展，修改请编辑已安装的 JSON。`check` 在有失效扩展时返回非零。验证建议隔离 VBUILDER_HOME，直接运行 `pwsh -NoProfile -File scripts/test-studio-cli.ps1`。

## Static edit mode and portable settings

Open an OBJ or GLB, choose **Import all** or **Import one**, then name a new `.vproject`. The source is not the save target. The static route imports supported triangles and first-layer UVs, not animation, hierarchy or external textures. Use [skin import](skin-import.md) for a rigged asset. A project with a declared but missing entry opens empty; add an object or supply the missing source. Saving the first object will not replace an entry created meanwhile.

In Layout select the part, then **Edit mesh**. Cycle vertex → edge → face. Click or drag a box/lasso; Shift adds, Ctrl subtracts. Visible mode samples the displayed depth, X-ray ignores it. Area selection uses projected component centers. **Soft** uses the current step as surface distance. The selected core is orange and soft neighbors are blue/teal. Move, Rotate or Scale with axis handles or the transform panel. Face mode also offers Extrude (normal distance = step), Inset and Delete. On a planar selection **Even rim** uses the step as perpendicular width. **Recess** and **Raise panel** use the same width and signed step depth with four profile segments. **Object** exits. Each accepted change is a script revision with undo/redo. Use [Agent edits](agent.md) for protected or rigged data and for named sets.

`studio audit locale FILE` returns missing message keys, unknown keys, placeholder mismatches and English fallback. Missing translations alone do not invalidate a partial pack. `studio audit keymap FILE` lists inherited shortcuts displaced by overrides and collisions within a pack. Neither command installs a file. Redirect `studio workspace` to a JSON file to share the language, keymap and resolved chords without local paths. `studio restore FILE` saves those preferences only if matching packs and bindings are already available. This also carries validated layouts and custom command definitions, and does not install extensions.

## Command search and modifier stack

**Ctrl+Shift+P** opens Commands. Search action IDs, current chords or documentation paths, navigate with arrows and press Enter. Empty searches put six recently chosen actions first. Unavailable commands show why. Rebind captures the next supported chord; Esc cancels. Conflicting assignments are refused, not stolen. Restore key removes the override for this preset. Personal changes persist per keymap in preferences; `studio workspace` includes only the effective active profile and its filtered `overrides`.

**桌面工具面板（DesktopPanels）**：命令搜索除了键位动作，还会通过 `DesktopPanels` 与 `OperationRegistry.search` 追加 17 个工具面板（`delivery.model`、`assets.capabilities/import/reimport`、`geometry.holes/retopo/branch/rebuild`、`anim.face-presets/face-eval/lip-sync/autokey/remap`、`views.repair`、`viewport.quad/cache`、`studio.props`）。输入工具名、分类或文档路径即可筛选；选中后打开紧凑的 **Tools** 面板，展示操作元数据、文档、示例、可用性、字段与解析后的 `vbuilder-cli` 命令。面板支持 Resolve（Enter）、Copy（Ctrl+C，写入复制字段并给出提示）、Back（Backspace，返回命令搜索）与 Close（Esc，关闭活动面板）；Back/Close 都会维护打开列表与活动面板回退。桌面 UI 不直接执行 CLI，只暴露解析后的命令和复制/提示语义。字段校验、安全路径规则、WorkspaceLayout 映射和全部 API 见[桌面工具面板](desktop-panels.md)。

**Layout → Modify → Stack** operates on standalone pipeline continuation lines. Use arrows to choose a stage, move it up/down, toggle or remove it. Disabled lines use a `#@off ` comment and are inert to the pipe interpreter. Inline expressions, checks and guarded mesh patches are not reordered. Select X/Y/Z for a linear array or radial for a ring, adjust count and spacing/radius in model units, then Array. Use Transform → Step to change the increment.

For a Boolean, select the target, click union/cut/intersect, then click a different object in the viewport or outliner. Esc cancels. The cutter is snapshotted; its source remains independent and visible. Each accepted operation forms one undo step. Use Agent plans for linked rigs, protected selections or authoring layers. Stack toggles affect both viewport and export.

Use [studio audit labels](studio-labels.md) on an explicitly chosen Wang source file to obtain a localized-text template with source locations. No new language pack is installed.

## 可停靠布局与便携配置

`DesktopPanels` 通过 `workspace_panel`/`dock_side` 与 `dock_map()` 将每个工具面板映射到 `WorkspaceLayout` 已有面板 ID（`inspector`、`timeline`、`uv_tools`、`viewport`），不改写布局树；映射和校验见[桌面工具面板](desktop-panels.md)。

`studio layout` 与 `WorkspaceLayout` 用同一份 `vbuilder.layouts/1` 分割树描述面板停靠、合并为标签、隐藏与复位。内置 `modeling`、`uv`、`rig`、`animation` 四套布局，每个面板最多出现一次，分割比例限制在 0.05..0.95、嵌套不超过 32 层。

**桌面接入（VB-091）**：`StudioUi` 持有 `layouts` 文档（默认 `WorkspaceLayout.defaults()`）与 `workspace_preset`，并实际消费布局树：
- `apply_workspace("modeling"|"uv"|"rig"|"animation")` 调用 `WorkspaceLayout.select_layout`；`animation` 切到 Motion 工作区，其余切到 Layout。UV 工作区在侧栏和主区域绘制 UV 面板/网格并使用 `uv_tools`/`material_editor` 可见性；Rig 工作区绘制 `rig_panel`/`outliner`/`inspector` 入口和骨架关节数；Layout 只有可见的 `outliner`/`inspector` 才绘制，隐藏后对应区域让位；Motion 只有可见的 `timeline` 才绘制时间轴。
- `panel_dock(panel,target,side,ratio)`、`panel_merge(panel,target)`、`panel_hide(panel,visible)`、`layout_reset(which)` 分别调用 `WorkspaceLayout.dock/merge_tabs/hide/reset`，失败时写入 `outliner_notice`/`notice` 且不破坏当前布局；`layout_snapshot()` 返回当前预设、校验结果、可见面板列表和活动布局树。
- `motion_open("graph"|"dope_sheet"|"take"|"onion")` 会按活动布局面板可见性门控：未在当前布局停靠或已隐藏的 Graph/Dope Sheet 面板不能打开（可先切换 `animation` 预设或调用 `panel_dock`）；`hide timeline` 禁止打开 Take 面板。打开 Graph 后绘制可交互曲线画布（见下节）。
- `GuiApp` 新增 `--workspace modeling|uv|rig|animation` 与 `--ui-scale N` 参数，窗口默认尺寸来自 tokens.layout，清屏颜色来自 tokens.colors.canvas，截图 JSON 追加 `workspace_preset` 与 `ui_scale` 字段；原有 `--tab`、`--capture`、Layout/Motion 报告字段保持兼容。
- 诚实边界：桌面窗口采用简化侧栏/主页映射消费布局树（并非逐分割线可拖拽的任意停靠窗格）；内置布局文档与 CLI `studio layout` 共享同一校验规则，完整分割渲染仍保留给后续窗口布局器。

```powershell
vbuilder-cli studio layout show-defaults --json
vbuilder-cli studio layout dock --panel graph --target viewport --side right --ratio 0.3 --json
vbuilder-cli studio layout merge --panel console --target timeline --json
vbuilder-cli studio layout hide --panel console --json
vbuilder-cli studio layout select --layout uv --json
vbuilder-cli studio layout reset --layout uv --json
```

`studio workspace` 现在同时包含有效语言/键位与 `layouts`，以及非空的 `customCommands`。`customCommands` 规则见[统一操作注册表](operations.md)：只引用已注册操作、只带相对且不含认证信息的受限参数。`studio restore` 先验证布局与自定义命令，再一次性写偏好；任何一项无效（包括重复面板、循环或未知面板）都返回非零且不改写现有 `preferences.json`。偏好文件不存在对应字段时保持空布局/空命令，不推断本机路径。

## 多选属性 CLI（`studio props`）

`src/StudioCli.wang` 通过 `MultiProps.wang` 暴露只读的多选属性探测与全有或全无事务入口，不打开窗口、不读写 `VBUILDER_HOME`，也不会改写输入的 `STATE.json`：

```powershell
vbuilder-cli studio props probe STATE.json SELECTION.json PROPERTIES.json [UNITS.json] [--json]
vbuilder-cli studio props apply STATE.json REQUEST.json [--json]
```

- `probe`：`STATE.json` 为 `vbuilder.multi-props/1` 状态；`SELECTION.json` 是行 ID 数组；`PROPERTIES.json` 是属性名数组或 `null`（按选区合法属性集合）；可选 `UNITS.json` 为 `{"length":"mm|cm|m","angle":"deg|rad"}`，省略时使用 `m` / `deg`。
- `apply`：`REQUEST.json` 必须是对象，只允许 `selection`（行 ID 数组）、`ops`（事务操作数组）和可选 `units`（与探测相同的单位对象；校验并规范化后原样回显在结果顶层 `units`，不改变各操作自带的 `unit` 与规范状态/回执单位）。请求文件格式错误、未知字段或 `ops`/选区校验失败时整笔回滚，`report.state` 为输入状态副本且回执为空。
- `--json` 可放在子命令后任意位置，只影响输出格式（单行紧凑 JSON；省略时为缩进 JSON）。未知选项、重复 `--json`、缺少/多余位置参数返回 `E_USAGE` 并非零退出（2）。
- 每个输入文件限制 4 MiB；不存在、目录、不可读或超限返回 `E_INPUT`（退出码 1），非 JSON / 空文件 / 语法错误返回 `E_JSON`（退出码 1）。`MultiProps` 校验、探测或事务拒绝返回 `E_PROPS`（退出码 1）。
- 结果 JSON 固定包含 `schema`（`vbuilder.studio.props/1`）、`ok`、`code`、`errors`（字符串数组）、`error`（首条错误或空串）、`operation`（`probe` / `apply`）与确定的 `report`。`report` 直接是 `MultiProps.probe` 或 `MultiProps.apply` 的结果（成功时 `ok:true`，`probe` 含 `mixed` / `mixed_count` / `properties` / `units`，`apply` 含规范化 `state` 与 `receipt`）；顶层还带 `units`。CLI 层失败时 `report` 也返回确定性的失败形状。对同一输入重复调用得到逐字节相同的 JSON。

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli studio props probe build/state.json build/selection.json build/properties.json build/units.json --json
& $cli studio props apply build/state.json build/request.json
```

测试见 `tests/studio_props_cli.test.wang`；字段和事务规则见 [多选属性编辑](multi-props.md)。

## 快捷键冲突编辑器与按上下文查重（VB-098）

`StudioPacks` 与 `OperationRegistry` 共享 `document` / `file` / `layout` / `motion` / `full` 五个上下文（按 `file`、`selection`、`motion` 标志判断动作是否激活）。`studio audit keymap FILE` 现在除原有 `conflicts` 外还返回：

- 每条冲突的 `contexts`：冲突双方同时可用的上下文；
- 顶层 `contexts`：逐个上下文的冲突明细与计数。

编辑数据与解析 API（模块 `StudioAudit` / `StudioPacks`）：

- `keymap_editor(prefs)` → `vbuilder.keymap.editor/1`：可编辑动作行（`base_key`、`current`、`overridden`、`requires`、`contexts`）、当前冲突、逐上下文冲突、`context_defs` 与活动预设的 `delta`；
- `context_conflicts(prefs, context)` → `vbuilder.keymap.context/1`：指定上下文的激活动作与冲突；未知上下文返回 `E_USAGE`；
- `keymap_delta(prefs)` → `vbuilder.keymap.delta/1`：只导出当前预设的基准/当前覆盖差量，不带本机路径；
- `Preferences.rebind_in(id, key, context)`：先在该上下文内查重（冲突返回 `Shortcut in use in <context>: <other>`），若其他上下文仍冲突则报出具体上下文（如 `Shortcut in use in full: play`），成功才保存单项覆盖；`Preferences.rebind(id, key)` 保持原全局拒绝语义，`choose` 切换预设后个人覆盖仍按预设恢复。

例如覆盖 `{"move":"Space"}` 与预设 `play` 只在 `full` 上下文冲突，在 `document/file/layout/motion` 中不冲突；`StudioAudit.keymap` 与 `keymap_editor` 的 `contexts` 会直接标出该差异。桌面命令搜索框当前的 Rebind/Restore key 仍使用原全局拒绝逻辑；冲突编辑器数据与按上下文 API 已可由 CLI/MCP/测试读取，但尚未替换 `StudioUi` 中全部旧对话框按钮（诚实残留）。

## 设计规范与英文标签适配（DesignTokens，VB-092）

新建 `src/DesignTokens.wang`（schema `vbuilder.design.tokens/1`）集中管理深色规范数据：

- `colors`：画布/面板/表面/边框/分隔/强调色（`accent`、`accent_strong`、`accent_hover`、`accent_teal`）、活动/选中/禁用/焦点环/语义色（success/warning/danger）与文字层级；
- `typography`：caption/label/body/title/heading/mono 六档字号、行高、字重、字体族与 tracking；
- `spacing`：4px 基准间距、面板/对话框/按钮内边距、圆角与分隔线；
- `states`：active/inactive/focus/disabled/selected/tab_active/tab_inactive/invalid 背景/前景/边框状态；
- `blur`：遮罩底色、`overlay_alpha`、`scrim_alpha`、`blur_radius_px`、`shadow_blur_px` 等背景模糊参数（数据契约）；
- `layout`：窗口最小/默认尺寸、命令行/按钮/标签/输入高度、命令面板列宽、`hint_max_lines` 与工具面板尺寸；
- `scales`：`compact 0.875`、`normal 1.0`、`large 1.25`、`xlarge 1.5`、`huge 2.0`。

数据函数：`tokens()`、`colors()`、`typography()`、`spacing()`、`states()`、`blur()`、`layout()`、`scales()`、`at_scale(scale)`。度量与验收函数：`text_width(text, size_px)`（确定性保守字符宽度模型）、`fit_report(text, role, width, max_lines, scale)`（按词换行、不截断、无单词溢出时 `ok=true`）、`pack_controls(labels, container_width, scale)`（自动增宽并换行，返回重叠/截断计数）、`audit_labels(labels, scale)`（在命令提示列按字体缩放检查全部英文标签）、`contrast_report()`（WCAG 对比度检查：正文/强调 ≥4.5，禁用/焦点环 ≥3.0）。

测试从 `StudioDefaults.chinese()` 提取全部 288 个英文消息键，在 0.875/1.0/1.25/1.5/2.0 多档缩放下验证全部标签无截断、无单词溢出；按钮/标签组按多档缩放打包验证零重叠；长句换行不超过 `hint_max_lines=4` 且行高预算一致；所有重点前景/背景对比度通过。

**接入状态（本批已接线）**：`StudioUi` 创建时加载 `DesignTokens.at_scale(1.0)`，通过 `color_token()` 将 header/footer/panel/panel_alt/surface/accent/selection/warning/danger 等令牌实际用于标题栏、工具栏、侧栏、标签页、按钮、场景树和新增面板的绘制；`ui_scale_set(scale)`（`GuiApp --ui-scale N`，范围 0.5..4.0）重建缩放的排版/间距/布局视图，原生窗口用未缩放的逻辑布局加统一像素网格，避免侧栏二次放大。`design_snapshot()` 暴露实际应用的 scale、颜色、侧栏/页脚尺寸与 label 字号。原生端 `StudioInk` 缓存系统字形，`GlassRaster` 在悬浮层下采样、模糊并混合背景；`glass_tint=100` 改用不透明底色。模糊半径和阴影仍由合成器实现控制。

## 过时能力说明更正（VB-050）

本节补充修正上文旧段落中已过时的能力描述：

- **IK 与约束**：上文“未包含 IK/足底锁定”只适用于 128 段内置程序化动作库本身。时间轴与 Agent 编辑已支持双骨 IK、`anim.chain_ik`、姿势约束、单平面 `anim.ground` 与弹簧次级运动（见 [双骨 IK](ik.md)、[姿势与约束](pose-constraints.md)）；没有的是完整桌面 IK 操纵器控件（本批只补齐曲线/动作条/洋葱皮面板状态与简化绘制）。
- **曲线编辑**：`CurveEdit` 已提供有理帧率、step/linear/cubic Bezier/Hermite 采样、自动手柄、关键帧增删/移动/减键、dope-sheet 摘要、轨迹采样与 onion frames 数据内核（见 [curve-edit](curve-edit.md)）；桌面 Graph Editor 已实现可缩放曲线画布、关键帧点击/拖拽、框选、插值切换与 Bezier 切线手柄拖拽（见下节），并与 Dope Sheet / Take / Onion 共用面板状态。
- **Grease Pencil**：Render 工作区侧栏的 `Grease` 按钮打开模态画布（`panel_view="ink"`）；实时指针绘制/擦除、数位笔压感（macOS Core Graphics / Windows Pointer，鼠标和不提供压感的设备使用手动压力档位）、帧前进后退、清空当前帧、64 步撤销重做和 Copy JSON 均操作 `vbuilder.grease/1` 文档。`ink_pointer(x,y,pressure,down,erase)` 也接受外部压感 API 数据；`ink_document()`/`ink_film_json()` 导出给 Film 或 `model.ink` 三维双面带状部件。
- 打开或另存为新的 `.grease.json`。打开后可以撤销恢复上一张画布。新增空白帧不会延长旧笔画。开启运动残影可描摹上一帧。橡皮擦和清空只作用于当前图层的可见笔画，其他帧保持原有插值。用「复制浮雕操作」交给 Agent，或用「添加浮雕」将当前帧写成单独网格。
- **序列编辑器（VSE）**：Render 工作区侧栏的 `VSE` 按钮在 `sequence_load(json)` 后打开 `panel_view="sequence"` 模态条带编辑器：绘制帧标尺、顺序条带轨、静音轨和可点击定位的播放头；点击条带选择，拖动左右边缘做 `in/out` 裁剪（整次拖动合并为一条撤销记录），按钮完成 Split、Mute、Repeat、Copy、Delete、Move<、Move>，底部 Undo/Redo/Copy 导出解析后的 `vbuilder.sequence/1`。公开 API 为 `sequence_open/close/load/state/record/edit/select/set_playhead`；不进行解码、转场合成或音频处理，输出仍通过 `film splice` 无损流拷贝。
- **UV**：脚本 `uv(padding)` 与 Agent `uv.set/transform/unwrap/seam/stitch/straighten/relax/density/pack/layer_*` 工具已支持岛、接缝、密度、打包与光照层（见 [uv-tools](uv-tools.md)）；桌面二维工作区可选岛、实时拖动平移/变换、展开、打包、松弛、密度及手绘选边后切缝或缝合。
- **FBX / glTF 交换**：`anim bake -o out.fbx` 已写出骨骼 FBX 7.4 ASCII 子集（见 [fbx-skel](fbx-skel.md)）；静态 FBX/DAE/USDA/OBJ/STL/PLY 网格可通过 `assets import` 导入，可编辑 GLB/glTF（含显式外置 BIN/图片侧车）通过 `project import`/`agent import` 导入（见 [skin-import](skin-import.md)、[gltf-scene](gltf-scene.md)）；仍不提供骨骼 FBX 导入或通用 USD 场景管线。
- **形态键**：可编辑工程支持校正形态键（见 [morph](morph.md)），但内置动作库与 `anim inject` 不生成/混合形态键或混合树。

## 动画工作区的动作合成

在 Motion 工作区打开已绑定的角色，点击「动作合成」。同一份 [动作编排](spec.md#project-actions-and-layered-performances) 可由桌面、`anim compose` 和 Code Mode 的 `vb.motion_compose` 使用。桌面预览和「转为可编辑动作」都从编排采样。前者复用临时播放槽，后者生成新的时间轴草稿。保存草稿不会保存编排，想保留层和混合参数时还需「保存编排」。

1. 在「动作」中搜索、点选并试听素材，用「接续动作」拼接，或选中已有层后用「叠加动作」加入表情或局部动作。「替换动作」保留目标起止帧、过渡、速度和骨骼遮罩，清除原素材的入出点及定格，按新素材确定循环。若遮罩没有可用轨道，替换不会生效。
2. 要使用其他角色的动作，点击「关联工程」，输入含绑定和 `.actions.json` 的本地 `.vproject` 路径。默认严格匹配。切换为「仅匹配」后，新关联允许跳过无法映射的关节，列表下方显示跳过的动作数和关节数。点击左上角的库名在本地与各关联工程间切换。外部动作直接在当前骨架上试听，即使本地有同名动作也能区分。要解除关联，请先替换或移除引用该库的层。
3. 两个角色都有可对应的大腿、小腿和脚部关节时，可以在关联前开启「稳足」。它为新关联设置按腿长缩放和落脚修正。开关不改动已有的动作层。
4. 在「时序」中设置目标层的起始帧、长度、过渡与速度。在「裁切」中调整源动作的入点和出点，按住 Shift 每次调整十个编排帧。「滑移素材」等量移动两个源端点，保留目标切口。「变速适配时长」将裁好的素材完整播放一次，关闭重复。需要超过 16 倍速时，先延长目标层或缩短源区间。
5. 在预览合成的时间尺上定位姿势，选中目标层，点击「裁切」里的「定格姿态」。定格使用该层当前的源时间，计入倒放、重复和变速。可逐帧微调姿态时间、权重、遮罩与层长度。点击「恢复动作」继续使用之前的裁切和播放设置。

桌面关联会将源工程的绝对路径、工程版本及动作库摘要写入 `sources`，动作层以 `source` 和 `clip` 引用。交互微调复用上一次映射的曲线。源文件改变后，点击「预览合成」「转为可编辑动作」或「保存编排」会报告冲突。跨机器共享前请检查本地路径，在接收方更新工程位置并核对版本。时间轴草稿已包含采样后的曲线，可单独交付。

保存后，在「预览合成」中定位到需要检查的一帧，通过 Agent 协作面板「复制 Code Mode」。执行请求可以读取当前轨道骨骼的局部旋转、平移与世界位置。选中蒙皮部件时，`motion.part_pose` 同时给出该部件权重总和最高的骨骼姿态。单条素材试听不会被识别为合成预览。对已保存的脚本选区，请求同时返回部件行号与阶段数量。选中的声明在 32,768 个字符内时，`selection.pipeline` 列出各阶段表达式。更长的声明可按需用 `vb.scene_state` 的 `compact:true,stages:true,part` 查询。

## 桌面交互面板状态（VB-093/095/099/163/164/166/168/090）

本批在 `StudioUi` / `StudioGizmo` / `StudioComponents` / `DesktopPanels` 中补齐可由 API 驱动、可被 GUI 绘制消费的状态机，全部通过 `tests/desktop_ui_advanced.test.wang` 与既有 `studio.test.wang` 验收：

- **场景树批量管理（VB-093）**：`StudioUi` 用 `SceneDoc` 维护与 `st.parts` 同步的对象文档（对象 ID `p<i>` 稳定映射零件索引，默认 collection `Scene`），多选 API 为 `outliner_select/toggle/range/clear/select_collection`，支持滚轮 `outliner_scroll` 和 `outliner_ensure_selected_visible` 保持按对象 ID 的选区不丢失；`outliner_set_parent`、`outliner_set_collection` 在提交前用 `SceneEdit.edit(scene.object)` 校验父子、循环与冻结，失败回滚快照；`outliner_batch_rename` 用 `SceneDoc.rename` 批量改场景树显示名，`outliner_set_frozen`/`outliner_set_collection_frozen` 同步对象/集合锁状态并绘制锁定标记。诚实边界：场景树改名和父级是桌面出稿别名/关系层，不回写 `.vbuilder` 脚本的 `part` 标识符；批量变换提交走脚本续写而不是直接改写输入脚本的拓扑。
- **精确变换（VB-095）**：`StudioGizmo.Manipulator` 增加 `axis_space(world|local|view)`、`plane(none|xy|xz|yz)`、`pivot_mode(median|individual|cursor)`、`snap_target(grid|increment|vertex|edge|face|cursor)`、3D 光标、数值输入（`numeric_enter/numeric_commit`）和多目标列表；`StudioUi` 提供同名 setter 与 `gizmo_state()`，local 轴支持 `set_local_rotation`，view 轴由相机 yaw/pitch 基向量计算，平面约束投影各轴向量并阻止法向轴，individual 枢轴逐件绕自身中心、median/cursor 共用中点/3D 光标；场景树多选（含 `outliner_select_collection` 选中整集合）驱动 `Manipulator.targets`，一次提交在 `EditorState` 中合并为单条撤销记录。吸附切换在拖动中生效：vertex/edge/face 从场景几何收集锚点投影，cursor 吸附 3D 光标，grid/increment 保持步长吸附。单物体默认世界轴变换继续走原 `EditorState.transform` 路径，拖动预览/提交一致性由测试覆盖。
- **统一任务/错误面板（VB-099）**：`DesktopPanels.TaskCenter`（`DesktopPanels.task_center()`）统一登记本地任务、BuildJobs 作业、ProjectRecovery 残留与 PluginTask 任务：`track_build` 只读 `BuildJobs.control("progress")`，`scan_recovery` 调用 `ProjectRecovery.scan`，`scan_plugins` 调用 `PluginTask.list_tasks`；`cancel` 分别写入 BuildJobs 取消协议或 `PluginTask.request_cancel`；`recover` 调用 `PluginTask.recover` 或 `ProjectRecovery.cleanup`（构建续跑明确提示改用 project plan）。`StudioUi` 通过 `open_tasks/close_tasks/task_snapshot/task_select/task_cancel/task_recover/task_jump/task_copy` 暴露非阻塞状态，`task_jump` 按失败部件名/路径片段定位并跳转到当前场景零件，`task_copy` 生成 `vbuilder.desktop.tasks.diagnostics/1` 结构化 JSON 到剪贴板字段；`task_sync_draft` 将 EditorState 恢复草稿登记为可恢复条目。诚实边界：TaskCenter 不自行启动后台线程/子进程，进度来自文件协议轮询；BuildJobs 续跑仍需计划参数所以面板只给出提示。
- **Dope Sheet / Graph Editor / Take / Onion（VB-163/164/166/168）**：`StudioUi` 新增 `panel_view` 与曲线/洋葱状态：
  - `motion_curve_load(json)` 接受合法曲线；`motion_curve_from_take()` 从当前 timeline track 或活动 clip 生成曲线数据；`motion_dope_sheet()` 消费 `CurveEdit.dope_sheet_summary` 与 `CurveEdit.graph_panel(panel=dope_sheet)`；`motion_graph_panel()` 返回 `vbuilder.graph-panel/1`；`motion_toggle_group` 折叠组，`motion_box_select` 框选写入 view selection，`motion_select_key` 选择键，`motion_move_selected` / `motion_set_interp_selected` / 通用 `motion_edit_ops` 调用 `CurveEdit.edit_curve`，`motion_curve_undo/redo` 维护 64 步曲线撤销栈。Graph 面板把同一数据画成坐标画布：按可见通道采样绘制曲线、关键帧与选中 Bezier 手柄，支持点击/拖拽关键帧（Shift 吸附帧）、框选、Step/Linear/Bezier 切换、Auto/Free/Aligned/Vector/Broken 手柄与入/出切线拖拽、添加/删除键、Fit、滚轮以光标为中心缩放；拖拽结束合并为一条撤销记录，新选择会清除旧框选范围。
  - Take 面板直接消费 `TakeEdit.Take.panel_json()`（`motion_take_panel`）；`motion_take_select` 切换动作条，`motion_take_edit(op,p0,p1)` 调用 `TakeEdit.strip_edit` 支持 mute/solo/lock/split/slice/crop/crossfade 等，`motion_take_undo/redo` 复用 `Take.edit`。
  - 洋葱皮 `motion_onion_set(enabled,before,after)` 同时生成 CurveEdit `onion_frames` 与绑定骨架选中关节的世界空间前后帧位置（`vbuilder.onion-panel/1`）；`onion_on` 为真且 Motion 就绪时 `StudioUi.draw` 在视口叠加半透明色标记（before=accent_soft，after=warning），不动默认捕获与旧测试。
  - 面板打开受当前工作区布局约束，Esc 或「关闭」返回，Ctrl+Z/Ctrl+Y 撤销和重做。带关节轨的动画使用可编辑关键帧表；独立曲线数据仍提供摘要。Take/Onion 面板仍是列表，不代表独立 NLA 编辑器、驱动器或任意第三方约束插件。
- **Agent/桌面区域选择语义适配（VB-090）**：`StudioComponents` 新增统一适配 API：`normalize_region`（`vbuilder.selection.region/1` 校验）、`local_selection`（复用 AgentSelect/LocalEdit 球面欧氏 falloff，与 RegionCli 一致）、`geodesic_selection`（复用 ComponentSelect 表面测地 falloff，`Mode.refresh` 的软选区走同一实现）、`equivalence_report`（逐顶点比较权重，报告 `equivalent`、`max_weight_delta`、双方语义名与显式映射说明）以及 `unified_selection(policy=local|geodesic|require_equivalent)`。测试在同一盒体角点上验证 core=0/半径 2.5 时两种语义等价、core=0.4 时明确不等价且 `require_equivalent` 拒绝，并验证 RegionCli probe/apply --dry-run 的选中顶点数与局部重放（移动/未变顶点数、未写源文件）与适配器一致。`LocalEdit.wang`/`RegionCli.wang` 未修改。

验证命令：

```powershell
$w = & ./scripts/resolve-wang.ps1
& $w check src/StudioUi.wang
& $w check src/GuiApp.wang   # 需要 WANG_HOME=build/wang-home 或先构建 GUI 依赖缓存
& $w test tests/desktop_ui_advanced.test.wang --native
& $w test tests/studio.test.wang --native
& $w test tests/desktop_panels.test.wang --native
```

自动核对脚本：`pwsh -NoProfile -File ./scripts/check-capability-docs.ps1 -Cli ./build/bin/vbuilder-cli.exe`。它检查 `help`/`spec cli`/`studio ops`/`compare blender`/`DesktopPanels` 与文档/测试证据的一致性，并扫描能力文档中过时措辞；详见 [统一操作注册表](operations.md#能力文档事实核对vb-050)。

## 桌面骨架/姿势/IK 与动作混合面板（VB-141 / K01 / K03 / VB-178 / VB-179）

Rig 工作区与动作预览新增以下无窗口、可测试的状态入口（实现位于 `RigEditor`、`StudioGizmo`、`StudioUi`，文档细节见 [骨架编辑](rig-edit.md)、[双骨 IK](ik.md)、[动作混合](motion-blend.md)）：

- **骨架编辑模式**：`rig_edit_begin` 进入编辑，`rig_edit_handles` 返回投影后的骨骼手柄，`rig_edit_pick` 在视口按线段拾取；`rig_edit_create/extrude/extrude_next/insert/split/rename/reparent/mirror/mirror_pairs` 以稳定骨骼 ID 编辑骨链，`rig_edit_snapshot` 返回 `vbuilder.rig-edit/1`；`draw` 叠加骨骼/选中/镜像对高亮。镜像骨链按 `Binding.frame` 铰链反射与手性翻转规则计算目标 roll。
- **姿势模式（K01）**：`pose_begin` 进入姿势；`pose_handles` 返回投影骨骼手柄和 `vbuilder.studio.bone-rotation-gizmo/1` 局部/世界轴旋转 gizmo 状态；`pose_pick` 拾取骨骼，`pose_set_space("local"|"world")` / `pose_set_axis("x"|"y"|"z")` 选择旋转轴空间，`pose_rotate`、`pose_drag_screen`、`pose_gizmo_begin/drag/commit` 编辑姿势，`pose_clear_bone` / `pose_clear` 清除姿势；`pose_commit` 通过 `PoseConstraints` 的 `anim.pose` 将当前姿势层写入已打开的时间轴。姿势模式下指针可直接拾取并拖动骨骼或操作 on-bone 旋转 gizmo。
- **IK 手柄（K03）**：`ik_begin`、`ik_create/ik_create_default/ik_delete/ik_select/ik_move/ik_move_to/ik_pick/ik_drag_screen/ik_set_weight` 管理手/脚目标与肘/膝极向手柄；`ik_rows` 生成时间轴 `ik` 行，`ik_apply_timeline` 重编译写入，`ik_match_ik()` 经 `PoseConstraints.anim.match_ik` 从 FK 匹配目标/极向，`ik_match_fk`/`ik_bake_fk` 烘焙为 FK 轨道。
- **MotionBlend 面板（VB-178/VB-179）**：`motion_blend_load/load_file` 装载文档；`motion_blend_set_*` 调整状态/参数/触发/混合空间/时间/帧；`motion_blend_panel` 返回状态机单步、混合采样、事件拖动把手、交互同步与 `adaptation` 导出数据；`motion_blend_step/sample/export` 推进/采样/导出；`motion_event_select/edit/set_range/preview` 拖改事件区间；`motion_interaction_sync/edit/snap/contact_offset` 调整交互帧偏移、空间偏移、接触偏移并应用建议。`anim blend-preview/state-step/blend-export/event-track/interaction-sync` 提供对应 CLI 子命令。

边界：这些入口在无窗口逻辑中验证状态转换、投影坐标、求解结果与数据结构；桌面窗口仍通过现有绘制列表显示叠加层，不包含任意屏幕深度反投影画骨、时间轴像素级事件拖拽控件或编辑器外自动发布。
