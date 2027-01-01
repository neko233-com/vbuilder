# vbuilder

[Agent 原生 PDF 阅读](docs/cli.md#pdf-references)使用 [wang-pdf](https://github.com/neko233-com/wang-pdf)。支持按页检索、字符坐标和本地 PNG 渲染。

用[模型制作手册生成器](scripts/model-book/README.md)为自定义场景生成多视图、装配分件、尺寸表、GLB 和 Agent 索引。

[万汐](examples/characters/wanxi/README.md) 提供可编辑角色、三套换装、十二种表情和 BlackEngine 动作验证。角色素材按[署名、非商用许可](examples/characters/wanxi/LICENSE.md)单独提供。

用 `panel_profile` 和 `ring_profile` 建立带倒角、沉槽与通孔的[分层外壳和金属环](docs/cli.md)，两者都生成 UV。

运行 `vbuilder-cli delivery surfaces MODEL.glb --json`，从交付文件提取 [BlackEngine-PBR 材质与图元绑定](docs/delivery.md#blackengine-材质交接)。

同一套绑定可同时保留 PBR 和[逐部件风格化材质](docs/material-graph.md)。例如 `material("steel", npr_style="ink")` 保留金属参数，在 Cel 视口显示排线。还可选赛璐璐 `cel`、平涂 `flat` 和网点 `halftone`。

用 Wang 编写的**游戏模型与骨骼动画编辑器**。运行 `vbuilder` 进入原生桌面，使用 `vbuilder-cli` 处理批量任务、MCP 和 LSP。两者默认纯 AOT，支持 Windows x64（DX12）和 macOS arm64（Metal）。[Agent 计划](docs/agent.md)校验编辑版本和导出的 GLB 数据。

用[头发导引线](docs/cli.md#hair-guides)控制发片与细丝的走向、宽度和扭转，按分组重新生成角色脚本中的指定发束。
从模型直接生成[万汐发型图册](examples/characters/wanxi/README.md#对照-pdf-的局部视图)，按部件 ID 查找发束可见的页码和机位。
运行 `vbuilder-cli mcp --code-mode` 启用 [Code Mode](docs/agent.md#code-mode)。Agent 可在一次请求中批量检查模型或预演动作合成，只取回需要的字段。修改 `.vbuilder` 源文件时先预演，再用返回的令牌提交。
大型场景可给 `vb.scene_state` 传入 `compact:true`，按部件名筛选并分页读取。
[Code Mode](docs/agent.md#code-mode) 可按引导线生成可编辑发束，跨工程转移动作，逐帧检查骨骼姿态并预演导出。
[梳理马尾](examples/code/wanxi-groom.vbcode)时用 `vb.hair_edit` 按发束或分组调整弧线、宽度和颜色，发根保持固定。
用 `vb.hair_open` 和 `vb.hair_save` [将改过的模型和引导线一起另存](docs/agent.md#save-an-editable-hair-copy)，重开后可接着梳理。
[发型取景表](examples/characters/wanxi/hair-views.txt) 可从同一场景输出八向全身和十个局部视角，保留细发丝的像素覆盖信息。
用 [Code Mode 解算人体动作](docs/agent.md#solve-body-motion-from-a-local-recording)，把三维关节数据转成可编辑时间轴。macOS 14 及以上还可从本地视频识别单人姿态。

参考[风格化游戏角色的制作顺序](docs/production.md#风格化游戏角色的制作顺序)安排建模、绑定和引擎验收。[口型示例](docs/lipsync.md)演示如何把音素时间表合到行走动作中，并将下唇形态键导入 Blender。

## Noon · 子午庭院的报时员

<a href="demo/README.md#noon"><img src="demo/screenshots/noon.jpg" width="420" alt="机械兔报时员佩戴象牙白与青绿色护甲、朱红围巾和胸前的黄铜时钟"></a>

在 Motion 中打开[报时员工程](examples/characters/noon.vproject)，播放 `noon_chime`。机械兔转身招手，双耳回弹，胸前的分针走过一圈。[角色建模技能](skills/skill-character-3d/SKILL.md)检查了 118 个源部件，[Agent 计划](examples/characters/noon.plan.json)将它们绑定到 18 根骨骼，并在整个片段中检查双脚支撑。

[动画 GLB](demo/models/noon.glb) · [模型源文件](examples/characters/noon.vbuilder) · [Metal 渲染参数](examples/characters/noon.look.json) · [复现和验证](demo/README.md#noon)

[让报时员走上东侧楼梯](examples/noon.patrol.timeline.json)。这段 12 秒的镜头直接[引用庭院布局、角色工程与浑天仪](docs/game-assets.md#levels-in-a-shot)。在「动画 → 引用」逐步查看它上楼、挥手和转弯时的落脚位置。

运行 `vbuilder-cli gui examples/characters/noon.vproject --viewport-pbr examples/characters/noon.viewport.json` 打开[材质预览](docs/studio.md#gpu-视口)。在「视图」中分别切换反射和间接光，检查珐琅与黄铜的明暗。

在[庭院巡逻](examples/noon.patrol.timeline.json)里打开「探针间接光」和「体积雾」，或直接载入[庭院光照配置](examples/levels/meridian.viewport.json)，观察拱廊里的反光和雾气。

桌面与 Agent 视口的 `viewport_gpu.residency` 可查看 GPU 输入缓冲复用次数和实际上传字节数。

`agent viewport` 的宽和高均可设为 64 至 4096 像素。[GPU 光栅器](docs/gpu-audit.md) 按可见三角面和分块列表的实际占用分配空间。

用 `vbuilder-cli agent viewport examples/noon.patrol.timeline.json --actor keeper --frame 120 --yaw 90 --dry-run --json` [测量楼梯对 Noon 的遮挡](docs/agent.md#material-viewport)，无需打开窗口。

把 `--yaw 90` 换成 [`--shot-camera`](docs/scene-timeline.md#shot-viewport)，可检查桌面时间轴实际使用的跟随相机。

用 `--range 0,288 --step 6` 替换 `--frame 120`，即可[查找角色被挡得最多的一帧](docs/agent.md#visibility-over-time)。

用 `vbuilder-cli timeline scene export examples/noon.patrol.timeline.json -o build/patrol.cast.json --json` 一起导出[巡逻角色、庭院和相机动画](docs/scene-timeline.md#camera-glb)。在引擎中按清单里的切镜区间选择相机。

[Agent 导出](docs/agent.md#inspect-a-shot)可复用预览返回的 `revision_sha256`。角色、庭院或镜头有变更时，先重新检查场景。

跟着[巡逻镜头示例](demo/README.md#patrol-handoff)从 GPU 预览走到导出。拷贝到引擎项目后，可独立[验收交付目录](docs/scene-timeline.md#receiving-a-cast)，核对文件、装备分段和相机切点。

## 星图 · 领航员的随身星盘

<a href="demo/README.md#star-atlas"><img src="demo/screenshots/astrolabe.jpg" alt="黄铜镂空表盖、海绿色表盘和红色指针，使用 vbuilder 在 Metal 上渲染" width="560"></a>

在「动画」工作区打开[可编辑工程](examples/characters/astrolabe.vproject)，表盖在第一秒展开，指针随后回摆两秒，停在正北。[角色建模技能](skills/skill-character-3d/SKILL.md)检查了 41 个源部件，[Agent 计划](examples/characters/astrolabe.plan.json)负责绑定表壳、表盖和指针并写入关键帧。

[动画 GLB](demo/models/astrolabe.glb) · [参数化模型](examples/characters/astrolabe.vbuilder) · [GPU 布光](examples/characters/astrolabe.look.json) · [复现与校验](demo/README.md#star-atlas)

[30 帧镜头](examples/characters/astrolabe.shot.timeline.json)引用同一份 24 帧[工程动作](docs/scene-timeline.md#project-takes)，加速开盖、指北，再倒放合盖。原动画仍可单独编辑。

## 子午庭院 · 双层可通行关卡

<a href="demo/README.md#meridian-court"><img src="demo/screenshots/meridian.jpg" width="736" alt="双侧楼梯环抱石砌拱廊，浑天仪立在上层镶花露台中央"></a>

打开**通行检查**，用**受阻拱门**定位四处被楼梯挡住的开口。沿任意一侧楼梯登上露台，走到[浑天仪](examples/levels/armillary.vbuilder)前。在地编中加载[布局](examples/levels/meridian.json)，按[拼装步骤](docs/game-assets.md#fixtures)将它放在上层中央。[Metal 渲染配方](examples/levels/meridian.look.json)让建筑占画面高度的 91%。同一场景可导出碰撞盒、门洞和连通的通行图。

| 制作环节 | 操作入口 |
| --- | --- |
| 材质编辑 | [节点组](docs/material-graph.md#groups)可复用于多件装备和建筑构件，按实例设置颜色、磨损并烘焙贴图。 |
| 网格变形 | 用「曲线 → [几何场](docs/agent.md#geometry-fields)」驱动[褶皱](examples/pleats.field.json)，选取模拟时刻并烘焙成保留 UV 的网格。 |
| 挤出檐口 | [筛选朝上的三角面](examples/cornice.field.json)，按高度参数[挤出连通选区](docs/agent.md#face-extrusion)。 |
| 制作成对装备 | 将[肩甲和铆钉](examples/characters/pauldrons.vbuilder)接入[几何图](examples/characters/pauldrons.field.json)，[挤出、散布并镜像 24 颗铆钉](docs/agent.md#geometry-graphs)。 |
| 单独交付配件 | 使用 [`--part rivets`](docs/agent.md#static-part-selection) 导出铆钉，母件保留在工程内。 |
| 绘制月相表盘 | 用[新月和星点笔触](examples/characters/noon.dial.plan.json)装饰报时员的胸表，给静态配件和绑定角色[烘焙相同贴图](docs/agent.md#painted-delivery)。 |
| 直接绘制 | 在[雕刻 → 纹理绘制](docs/studio.md#曲线雕刻权重节点与渲染)选材质槽并拖绘。按笔撤销，另存工程或交给 Agent 重放。 |
| 检查动态贴图 | 打开上一步保存的工程，切换「视图 → 槽贴图」或使用[表盘预设](examples/characters/noon.dial.viewport.json)，在 GPU 上检查运动时的笔触。 |
| 导出换装镜头 | 开启「槽贴图」后[导出整段镜头](docs/scene-timeline.md#cast-export)，核对换手前后的装备贴图校验值。 |
| 绘制徽章 | 用[四条带压力的笔画](examples/characters/star-badge.grease.json)制作[闭合浮雕](docs/agent.md#ink-relief)，正反面 UV 分开。 |
| 制作铭牌 | 在「曲线 → 铭牌」用[TrueType、CFF 1 或 CFF2 字体生成立体文字，可选 HarfBuzz 排版](docs/agent.md#outline-lettering)，将内孔、重音部件和 UV 一起导出。 |
| 手绘动画 | 在「渲染 → 手绘」打开画稿，用[运动残影](docs/film.md#animated-ink)描摹上一帧，再将选中的帧添加为浮雕。 |
| 发光水晶 | 用 `agent graph` 检查[随高度变化的雾](examples/mist.material.json)和[体积吸收和发光节点](examples/crystal.material.json)。 |
| 护目镜 | `agent graph examples/visor.material.json --json` 可检查[玻璃材质](examples/visor.material.json)在三个角度的反射和单界面透过率。 |
| 布料预览 | 用「节点 → 反射公式」编辑[丝绒](examples/velvet.material.json)，在三个角度[检查反射颜色](docs/material-graph.md#closure)。 |
| 建模与贴图 | 用[多环放样](docs/agent.md#profile-loft)制作袖口和收边，按 [UV 锁定组](docs/uv-tools.md#uv-锁定组)排版并[按 UDIM 分格烘焙](docs/texture-tools.md#udim)。 |
| 多角色场景 | [嵌套引用子场景](docs/scene-timeline.md#scene-references)，逐实例覆盖动作和挂点，在同一时间轴导出多角色与道具。 |
| 镜头核验 | 用 `agent scene` 或 MCP [逐帧核对关节、换装和相机](docs/agent.md#inspect-a-shot)，对比约束前后的世界姿态。 |
| 物品抛落 | 通过[星盘掉珠](docs/scene-timeline.md#rigid-props)学习从骨骼挂点释放道具，用[关卡碰撞盒或运动三角网格](docs/scene-timeline.md#level-colliders)检测高速凸网格装备沿途的碰撞并烘焙成可编辑关键帧。 |
| 庭院机关 | 打开报时员的[双日门场景](examples/noon.gate.timeline.json)，用[限扭电机](docs/scene-timeline.md#joint-motors)控制两扇门的开合并烘焙关键帧。 |
| 模块化布景 | 复用[已校验关卡](docs/game-assets.md#levels-in-a-shot)，让[角色和装备沿通行路线](docs/scene-timeline.md#actor-routes)绕开墙体、上下楼梯。 |
| 脚部落地 | 按鞋底长度和踏面尺寸[交替固定双脚](docs/scene-timeline.md#foot-contacts)，在「动画 → 引用」逐步检查落脚帧。 |
| 角色绑定 | [校正关节轴](docs/cli.md#joint-mapping)，用[模块化模板](docs/agent.md#modular-control-rigs)生成控制器，用[全身 IK](docs/agent.md#whole-body-ik)固定脚部、让双手抓取。 |
| 蒙皮与表情 | 绘制[分层权重和蒙版](docs/agent.md#weight-layers)，使用[双四元数混合蒙皮](docs/agent.md#dual-quaternion-skinning)、[细节平滑](docs/agent.md#delta-mush)和[表情中间形态](docs/morph.md#in-between-shapes)。可查看 [GPU 一致性检查](docs/gpu-audit.md)。 |
| 毛发造型 | [绘制头皮密度并调整修改器顺序](docs/agent.md#scalp-grooming)，导出继承头皮权重的发束网格。 |
| 服装与装备 | [更换衣料网格](docs/equip-events.md#garment-meshes)，设置[装备挂点事件](docs/equip-events.md)并[联合烘焙多层衣料](docs/agent.md#mesh-cloth)，导出前[检查帧间碰撞](docs/cloth-tri-ccd.md#packed-animation-checks)。次级运动支持[控制网格碰撞](docs/cloth-tri-ccd.md#animated-cloth)和[蒙皮表面连续碰撞](docs/cloth-tri-ccd.md#skinned-garment-pass)。 |
| 动画源曲线 | [保留导入的 Action 与 NLA 片段](docs/blend.md#editable-action-stacks)，调整手柄、重排轨道、检查子帧后另存动作。 |
| 多角色动画 | [同时播放和点选角色](docs/scene-timeline.md#editing-one-actor)，[编辑约束图](docs/scene-constraints.md#desktop-graph-editor)、[连接属性](docs/scene-constraints.md#scalar-connections)并[烘焙关键帧](docs/scene-constraints.md#bake-an-editable-take)。 |
| 特效制作 | [模拟烟雾与燃烧](docs/agent.md#smoke-and-fire)，选帧插入闭合网格或导出三维体积贴图。 |
| 场景合成 | [调整静态 USDA 子层顺序或静音](docs/exchange-import.md#static-usda-layers)，另存分层会话或可编辑网格。 |
| 道具摆放 | [复用道具网格](docs/scene-timeline.md#shared-prop-assets)，制作[动态阵列](docs/scene-timeline.md#animated-prop-arrays)，也可让角色交接手持物件。 |
| 实例联动 | [十二颗时标珠](examples/characters/star-orbit.timeline.json)共用一个网格，通过[场景属性](docs/scene-timeline.md#field-driven-props)控制波浪起伏。 |
| FBX 导入 | `assets import hero.fbx --skeletal --json` 读取 ASCII 7.4 或二进制 7.4/7.5 的[多动作骨骼子集](docs/fbx-skel.md)。`anim bake hero.vbuilder --anim idle,walk -o hero.fbx` 可共用一套骨架导出多个动作。省略 `--skeletal` 可读取静态几何和损失报告。 |
| 动画交付 | [导出角色组](docs/scene-timeline.md#cast-export)生成 GLB 和共享时间轴。BVH 和[骨骼 FBX](docs/fbx-skel.md) 同样支持[有理帧率](docs/timeline.md)。 |
| 关卡地编 | 可用 `feet(6)+inches(8)` [混合输入英尺与英寸](docs/spec.md#2-files-units-and-coordinates)。用 `vbuilder --workspace level` 打开[带 175 cm 角色的房间](docs/game-assets.md#level-layout)，放置[嵌套建筑模块](docs/game-assets.md#nested-modules)和[成套厨房](docs/game-assets.md#fitted-interiors)，检查[门、楼梯和出生点之间的最短路线](docs/game-assets.md#walk-paths)。 |
| 搭建拱廊 | [子午庭](examples/levels/meridian.json)用[模块化拱门和栏杆](docs/game-assets.md#arcade-construction)连接双楼梯和露台。 |
| 建筑细节 | 开启「罗盘拼花」或「地毯与扶手」，为楼板和楼梯添加细节。 |
| 摆放道具 | 把[黄铜浑仪](examples/levels/armillary.vbuilder)放在一格内，[导出位置与碰撞盒](docs/game-assets.md#fixtures)。 |
| 关卡交付 | 用 `addon builtin level` 获取场景源码、碰撞盒和出生点。桌面、CLI 和 MCP 会识别已保存的批次，随 GLB/glTF [交付关卡数据](docs/game-assets.md#level-delivery)。 |

**[GPU 视口](docs/studio.md#gpu-viewport)**：角色动画预览、建筑与地编单视口（含线框和卡通着色）默认优先用 GPU 计算三角形覆盖、深度、插值和拾取。角色播放、姿态与 IK 预览支持 GPU 四权重蒙皮。可在「视图 → GPU 视口」查看实际后端。

**[视频片段剪辑](docs/film.md#non-destructive-strip-editing)**：对已有等帧率静音 AVC 素材做关键帧裁剪、拆分、重排、重复及撤销，Agent 可逐帧查来源。拼接不重新编码。

**[分层笔画动画](docs/film.md#animated-ink)**：支持独立二维画纸或叠加在三维镜头上，笔压、逐笔显现、轮廓关键帧和图层混合均可采样。[示例](examples/ink.film.json)。

使用 `vbuilder-cli compare maya --json` 和 `vbuilder-cli compare plugins --json` 查看[制作流程缺口与测试路径](docs/blender-replacement.md)。[Blender 清单](docs/blender-comparison.md)沿用原有 38 个领域。`vbuilder-cli compare blender --json` 按能力域统计内置、部分支持及缺失的数量和占比；不代表两款软件的全部命令完成度。

**[等宽内插](examples/panel_inset.vbuilder)**：面模式选中共面三角形，用步长控制边框宽度、一键生成凹槽或凸台。

**[UV 切缝和对齐缝合](docs/uv-tools.md)**：UV 工作区可点选或手绘选边（Ctrl 擦除、Esc 取消），切换基准面后切开或缝合。Agent 也可以固定一个岛，对齐另一个岛。

**[表面散布](examples/scatter.vbuilder)**：在「曲线 → 散布」按坡度、间距和随机种子铺设道具。脚本可按高度和逐点密度筛选，Agent 可读取每个副本的位置、朝向和缩放。

**[沿曲线弯曲网格](examples/curve_deform.vbuilder)**：选中部件，进入「曲线 → 沿线变形」，拖动控制点预览。可切换轴向、扭转、收尖，确认后写入修改器栈。

**[动画贴图](docs/texture-tools.md#flipbook)**：CPU / GPU 按时间采样内嵌图集，UV 绘制结果可烘焙为 PNG 图集和播放参数。

[分层浮雕](docs/agent.md#ink-relief) 可把徽章的不同图层变成独立部件，分别调整位置和材质。

[关卡构件](docs/game-assets.md#fixtures) 可选择网格碰撞，让寻路和刚体模拟使用门洞的真实轮廓。

[`film mux VIDEO.mp4 --audio INPUT.aac`](docs/film.md#attach-encoded-aac) 复用 wang-av 封装全 IDR 的 High 4.1 视频和 48 kHz AAC-LC 音轨，逐包回读校验。将 `VBUILDER_FFMPEG_DIR` 指向可信的 FFmpeg 7 共享库目录后，`film composite` 和使用 WAV、FLAC 的 `film mux` 支持 `--audio-codec aac`。

可用 [`film mux`](docs/film.md#attach-a-pcm-soundtrack) 按帧对齐 WAV、FLAC 和视频，用 `film audio` 提取 PCM 音轨。游戏音效支持通过 wang-audio 读取 IMA 和 Microsoft ADPCM WAV。

用 [`film composite edit.sequence.json --device gpu --json`](docs/film.md#composite-overlays) 通过 Metal 或 D3D11 计算检查叠加、淡入淡出和擦除转场，再按预览版本输出 MP4、WebM、AVI 或 MOV。可在 Studio 中混合 WAV、FLAC、M4A 或 MP4 音轨，带立体声时输出 MP4。

用 [`film decode FILE --frame N --json`](docs/film.md#decode-a-frame) 检查便携编码器输出的 AVC、系统支持的 MP4、wang-av VP8 WebM、可选的 FFmpeg 7 VP9 WebM、GIF 或未压缩 AVI 中的动画帧。

用 [Send to Unreal](docs/delivery.md#send-to-unreal) 发送静态或骨骼 FBX。加 `-ValidateOnly` 可先离线检查。真实编辑器导入和再导入仍待验收。

用[椭球法线引导](docs/face-attributes.md#椭球引导)柔化脸颊过渡。静止姿态预览和静态 GLB 共用角点法线。在[脸部转光示例](docs/studio.md#脸部转光)中用 Shift 加滚轮控制角色的脸部阴影，编辑角度表可单独调整鼻梁和脸颊。[把左右来光阈值烘成一张贴图](docs/texture-tools.md#脸部转光贴图)供游戏材质采样。

在渲染面板调整「焦散光子数」或在[渲染配置](docs/agent.md#look-and-brush)中设置 `photons`，可模拟玻璃聚光。

在渲染面板用「加载合成」导入[自定义节点](examples/twilight.look.json)或[指定 OCIO 色彩空间转换](docs/agent.md#ocio-profiles)，也可加载 [3D 调色表](docs/agent.md#look-and-brush)，或为 `agent look` 添加 `--lut examples/visor-grade.cube`，让角色和关卡共用同一套调色设置。

躯干和四肢可用[分叉环线](docs/agent.md#solid-remesh)整圈加密。直肢和中空护具可用[肢体环线](docs/agent.md#solid-remesh)沿关节加密，并自动展开 UV。绑定前可在雕刻面板调整[四边面布线](docs/agent.md#solid-remesh)，也可以在 Agent 计划中标出肘部和膝盖，比较关节区域调整前后的异常顶点数。

用[多级雕刻](docs/studio.md#多级雕刻)在低细分层修改轮廓，在高细分层保留笔刷细节。也可从独立高模回投细节，各级位移随脚本保存。

**[动态拓扑雕刻](docs/agent.md#adaptive-sculpt)**：在雕刻面板打开「动态拓扑」，或在脚本使用 `refine(2,passes=2)`。Agent 的 `mesh.dyntopo` 会插值接缝两侧的 UV、蒙皮权重和形态键。可启用「折叠短边」或镜像下「成对折叠」，也可以生成独立体素、四边面副本（`model.remesh`）。

**[曲线、雕刻、权重、节点、渲染](docs/studio.md)**：`vbuilder examples/curve_studio.vbuilder --workspace render`。内置编织线缆、沿曲线阵列、NURBS 曲面、21 节点程序化材质图编辑器和蒙皮笔刷，不需要安装第三方插件。[Agent 也可以直接出图](docs/agent.md#look-and-brush)。「渲染」可选自动、CPU 或 GPU。两种后端均支持[透视镜头与景深](examples/lens.look.json)。GPU 可完成路径追踪、引导降噪、辉光和色调映射，支持预算内的 4K UHD；用 `vbuilder-cli agent devices --json` 查看可用显卡。上方星盘用 Apple M4 的 Metal 计算渲染。Windows 的 D3D11 计算路径仍需用该场景做真机验证。在「节点 → 写入 PBR」或通过 [`material.bake_pbr`](docs/agent.md#bake-graph-factors) 可把已连接的 Principled/PBR 节点输出（单采样、多样本或 UV 网格平均）写入材质，并导出到 GLB 与 KHR 扩展。

**[跨网格转移与数值验收](docs/surface.md)**：`agent map` 先核对三角面与重心坐标，再转移权重、形态偏移和 UV。可按帧检查受保护表面、边长与面积变化、顶点间隙，无需出图。

**[已有 GLB / glTF 变成可编辑工程](docs/skin-import.md)**：`vbuilder-cli agent import asset.glb --dry-run --json`。支持单套蒙皮、骨骼动作与形态键，按帧比较后另存；不把推断的骨尾、重算法线或采样轨道当作无损还原。

**[姿态修正与形态键](docs/morph.md)**：`shape.correct` 从指定帧的目标坐标反解局部修正，不改基础网格。可拆分、镜像、转移形态，叠加骨骼驱动与关键帧，烘焙前后按原始编号验证。

**[Agent 制作规范和自动验收](docs/production.md)**：`production prepare examples/beacon/beacon.production.json -o build/proof` 完成绑定、动作、镜头与粒子审计并停在首帧，独立评审后再 `production deliver`、`production verify`。

**[镜头粒子](docs/film.md#particle-fx)**：支持确定性爆发、连续发射、骨骼挂点与深度遮挡。用 `film particles` 采样，审计峰值和像素预算，首帧评审后导出独立 JSONL 或合成 MP4。

**[多镜头与 MP4](docs/film.md)**：`vbuilder-cli film check|sample|audit` 可按工程版本检查镜头、挂点、骨骼和原始顶点的屏幕位置。用 `film frame` 确认首帧，再用 `film render` 分段输出静音 H.264 MP4。支持精确分数帧率、断点续跑和按镜头复用，不依赖 Blender 或外部编码器。

**[Agent 精确修复](docs/agent.md)**：`vbuilder-cli agent inspect` 获取工程版本，按原始顶点、UV 角点、骨骼与帧号定位，先预演再另存。支持四权重蒙皮、姿态反解、目标拟合和 GLB 逐帧回读。MCP 只开放查看、检查和预演。

**当前优先完善游戏角色制作、建筑和地编工具。** 下面保留的旧版角色是回归样本，不是已通过的美术目标。后续先用一张工作图和独立参考做[首帧评审](docs/art-review.md)，方向错误立即停下，不继续批量出图。

- [导出含可编辑骨架和表情动画的 Blender 工程](docs/blend.md) 可用 `convert MODEL --scene --blend-template EMPTY.blend [--blend-binding RIG.json [--blend-timeline TAKE.json]] [--blend-shapes TARGETS.json] -o NEW.blend`，需要可信的 Blender 5.1 至 5.3 空场景模板。
- **[打开 Blender 工程](docs/blend.md)**：桌面打开或运行 `vbuilder scene.blend`；Agent 用 `vbuilder-cli inspect scene.blend --json`。未压缩、gzip、Zstandard `.blend` / `.blend1` 原件只读。显式字典先用 `project import FILE.blend --zstd-dict PATH --dry-run --json`，写入时锁定双摘要。桌面选择 **Import all / Import one**，或用 `vbuilder-cli project import scene.blend -o Props.vproject --json` 提取可编辑静态工程，支持场景/集合/对象筛选、材质分组与局部修改。不依赖 Blender 或 `bpy`；跨对象 Mirror/Array 和绝对形态键时间提供快照回执，纯骨架用 `vbuilder-cli inspect IK.blend --rig --full --json`。可检查 IK、Spline IK 与 B-Bone 的实际变形回执，按槽取分层动作或读取 NLA 全栈混合结果。静态工程不会自动播放动画。另见[真实引擎导入与 GPU 首帧检查](docs/platforms.md)。
- **[工程主流程](docs/project-flow.md)**：`project compose` 只建清单，不生成示例模型。`project status FILE.vproject --json` 汇总参考、场景、评审、时间轴和交付状态，显式加 `--check` 才验证模型。桌面、CLI、只读 MCP 共用同一份工程。
- **[参考图 → 可编辑底模](docs/views.md)**：`vbuilder-cli views inspect front.png --json`。支持单图、三联图和独立三视图。用 `sheet` 看带来源标记的轮廓，`build` 生成带 UV 的 `profile_loft` 部件，`compare` 实测脸部标点和身体轮廓，可用 `--focus face` 放大指定窗口，`texture` 投影可见颜色到新静态 GLB。不是照片级补全，也不自动绑骨。
- 桌面 Reference 支持原图、拖动分界线、透明叠加与对齐；`review measure|check` 量化标志点偏差，数值合格不等于美术通过。
- [局部改模](docs/region.md)：`region probe|apply` 预检并重放 `sculpt_region`，可限制连通岛、镜像、鼓缩、平滑，检查选区外是否有变化。
- [时间轴](docs/timeline.md)：非线性混合、骨骼遮罩、事件、可撤销的局部关键帧、[双骨 IK](docs/ik.md)、GLB/glTF/BVH 烘焙；[交付检查](docs/delivery.md) 支持 GLB 预算及像素差。
- 纯工具验证：`pwsh -NoProfile -File scripts/test-editor-core.ps1`，不求值模型、不出图。

新角色按[夜希建模手册与多视图](skills/skill-character-3d/SKILL.md)校准体型、头发和分层衣装。模型经独立首帧评审后再进入展示区。

新角色可将 [skill-character-3d](skills/skill-character-3d/SKILL.md) 整目录复制到项目的 `.agents/skills/`。[无头迭代](skills/skill-character-3d/scripts/loop.ps1)默认只输出数据摘要；需要时人用编辑器看同一工程，Agent 用 CLI 验证并提交修改。

[赛璐璐预览](docs/cli.md#cel-preview-without-changing-an-export)：给 `eval --render` 加 `--shading cel`，或在视口点 **Cel**。切回 **Studio** 即可对照。预览风格不写入导出的模型。

原生桌面采用悬浮工具栏、实时背景采样和可调玻璃浓度。**编辑网格 → 修改** 支持成环、等距和拉直，与 [Agent 计划](docs/agent.md#loop-tools) 共用实现。点 **Agent** 可复制本地上下文或只读请求；`vbuilder-cli gui --capture build/layout.bmp --json --ui-map` 同时返回该帧控件位置。

左下角切换 UV 岛编辑（展开、点选、变换、[UDIM 多格打包](docs/uv-tools.md#udim)、撤销）和骨架工作区（骨骼检查、姿势、双骨 IK 蒙皮预览）。这些是原生内置工具，不代表已兼容全部 DCC 功能或插件。
权重工作区的「修复权重」（Agent `skin.hammer`）可从周围正常顶点向内重建成片坏点。
动画 → 曲线：先选关节和轴，拖动关键帧或金色切线手柄。「欧拉修复」处理同步的三轴旋转翻转。「写回动作」后按 Ctrl+S 保存。[曲线操作](docs/curve-edit.md)

[时间轴曲线轨](docs/timeline.md)把各轴独立的关键帧、阶梯保持和贝塞尔手柄保存在同一个动作文件中。预览、导出共用同一套采样。
切分循环片段时保留原播放相位和淡入淡出曲线，倒放也能连续衔接。

无参数启动默认打开可编辑的相机场景。

| 曲线控制点 | 网格雕刻 | 材质节点 |
|---|---|---|
| ![曲线控制点](demo/screenshots/curves.jpg) | ![雕刻笔刷](demo/screenshots/sculpt.jpg) | ![材质接线](demo/screenshots/nodes.jpg) |

**macOS 安装** 打开 `build/dist/VBuilder-<版本>-macos-arm64.dmg`，将 `VBuilder.app` 拖到“应用程序”。[构建和验证安装包](docs/platforms.md#macos-安装包)时默认使用全局 `wang`。运行时无需编译器。

源码构建需要[全局 Wang v1.1.0 或更高版本](docs/platforms.md)，支持 `const` 和 PascalCase 注解。用 `wang refactor migrate-syntax File.wang` 可预览旧 Wang 源码的迁移结果。场景脚本 `.vbuilder` 仍用 `let`。优先使用 `CWANG=0`，包括该模式支持的 FFI。当前完整应用使用的动态 `Ptr.Call*` 在 Wang 1.1.0 下需要 `CWANG=1`。两种模式均默认关闭插件。详见[原生后端选择](docs/platforms.md#原生后端选择)。

```powershell
# PowerShell 7；可用 WANG_EXE 指向已验证的 Wang Release 编译器
$env:CWANG = 1
pwsh -NoProfile -File ./scripts/build.ps1
./build/bin/vbuilder
./build/bin/vbuilder --preset wolf --anim howl --time 0.33 --bones
./build/bin/vbuilder-cli init build/props/props.vproject
./build/bin/vbuilder build/props/props.vproject
./build/bin/vbuilder-cli run examples/studio_camera.wang -o build/camera.glb --json
```

[动画工程示例](examples/characters/noon.vproject)

- **首次启动**：默认简体中文，Tab 可切换 English，按 1–7 选键位后回车。内置 vbuilder、Blender、Maya、3ds Max、Cinema 4D、Unity、Unreal 常用操作子集，随时可在设置（Ctrl+,）切换。
- **布局**：可搜索、复制、添加物体。拖动 X/Y/Z 手柄预览变换，Ctrl 吸附、Shift 微调，Esc 取消，松开仅生成一次可撤销的编辑。
- **动画**：载入角色后可筛选 **128 段程序化动作**，点击播放、时间轴拖动、逐帧查看。可烘焙当前 GLB、glTF + BIN、纯动作 BVH，或烘焙完整 GLB 后回读验证。
- **游戏导出**：支持 BlackEngine、Unity、UE5、Godot、glTF 预设和资产清单。静态网格另支持 ASCII FBX、DAE、USDA、OBJ、STL、PLY。
- **数据扩展**：用 JSON 扩展界面语言、键位与人形动作，支持安装、热加载、删除。[中文操作手册](docs/studio.md) · [示例包](examples/studio/) · [视口手柄](demo/screenshots/handles.jpg)
- **Script**：编辑 `.vbuilder` 场景数据。**自动保存默认开启**，停止编辑 1.2 秒后保存。
  语法错误或磁盘冲突时写入 `build/recovery/` 草稿。工程为 `.vproject` JSON，打开工程不会执行代码。
  生成器和扩展使用 `.wang`，仅运行可信来源。
- 仅构建无头工具加 `-CliOnly`。日常编辑、导出不需要安装其他 DCC 或脚本运行时。详见[操作手册](docs/cli.md#7-desktop-editor)。

## 效果预览（内置光栅器直出，无 GPU）

模型脚本在 `examples/`，预生成 GLB 与更多截图在 [`demo/`](demo/README.md)：

![地编沙盘斜视图](demo/screenshots/level-iso.jpg)

旧造型仅用作[兼容测试样本](demo/README.md)，不替代正式演示。

## 动作合成

在动画工作区的「动作合成」中接续动作、分部位叠加、镜像或倒放，保存编排或转成可编辑时间轴。CLI 的 `anim compose` 和 MCP 的 `motion_compose` 共用[同一套编排](docs/ANIMATION.md#compose-a-performance)。[万汐工程](examples/characters/wanxi/README.md)提供 43 个角色动作、九层巡检示例和 BlackEngine 运动场景。
[跨工程动作转移](docs/ANIMATION.md#transfer-a-project-action)支持核对骨骼映射、保留某一时刻的姿势，并按目标腿长补偿触地动作。

## 骨骼与动画（v0.3.0）

[角色绑定](docs/agent.md)可用 `retarget_height` 保留模型单位下的动作参考身高，保存重开或增减骨骼不再按骨架半径改变动作库位移。

任意场景都能在 CLI 内直接变成**带蒙皮、带动画的 glTF 角色**：骨架由一个数字（`--height`）生成，
内置动画库开箱可用，动作可在人形骨架与兽人骨架之间重定向，导出的是真正的
`JOINTS_0` / `WEIGHTS_0` / `inverseBindMatrices` + 每条 clip 一组动画采样器。
完整规范见 **[docs/ANIMATION.md](docs/ANIMATION.md)**。

```powershell
& .\build\bin\vbuilder-cli anim names                                   # 128 条内置 clip
& .\build\bin\vbuilder-cli anim dynamics --settings examples/characters/summer-breeze.json -o build/summer.vproject # 长发、披风、飘絮同场，可继续改键
& .\build\bin\vbuilder-cli anim creature list --json                      # 动物与可用动作
& .\build\bin\vbuilder --preset dragon --anim fly                         # 桌面也可点顶栏爪印预览，Enter 创建
& .\build\bin\vbuilder --preset scorpion --anim sting                   # 八足支撑、尾刺与双钳
& .\build\bin\vbuilder --preset manta --anim swim                        # 蝠鲼翼鳍逐段波动
& .\build\bin\vbuilder --preset eagle --anim seize                       # 猛禽抓取，逐根飞羽可改
& .\build\bin\vbuilder --preset wolf --anim howl                         # 四足动物：长嚎、潜行、奔跑、跳跃等
& .\build\bin\vbuilder-cli anim creature dragon --motion fly -o build/fly.vproject # 可编辑西方龙
& .\build\bin\vbuilder-cli anim creature cobra -o build/cobra.glb         # 眼镜蛇蒙皮 + 全部动作
& .\build\bin\vbuilder-cli anim library import examples/motions/motions.json # 一库一组，跨组可同名
& .\build\bin\vbuilder-cli anim library import --git https://github.com/neko233-com/vbuilder.git --path examples/motions/motions.json --group demo --dry-run
& .\build\bin\vbuilder-cli anim library import --http https://raw.githubusercontent.com/neko233-com/vbuilder/main/examples/motions/motions.json --group demo
& .\build\bin\vbuilder-cli anim library search "转身 head" --json        # 动作条用 atlas/look_back
& .\build\bin\vbuilder-cli anim library import examples/motions/stage.json
& .\build\bin\vbuilder-cli anim library import examples/motions/capture/wave.bvh --group mocap # mocap/wave，保留原骨名
& .\build\bin\vbuilder-cli anim library import examples/motions/capture --group studio # 整目录（含子目录）作为一个可搜索的组
& .\build\bin\vbuilder-cli anim library import examples/motions/gestures.gltf --group gestures # 一份 GLB 或 glTF 的多段骨骼动作归入同一组
& .\build\bin\vbuilder-cli anim library map stage --target humanoid --dry-run --json # 查未配对的骨骼
& .\build\bin\vbuilder-cli anim library map stage --target humanoid --map examples/motions/stage-to-human.json --group player
& .\build\bin\vbuilder-cli anim spec                                    # 命名规范 + 每条 clip 意图
& .\build\bin\vbuilder-cli anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o hero.glb --scene
& .\build\bin\vbuilder-cli anim pose examples/hero_champion.vbuilder --anim attack --time 0.44 --render attack.png
& .\build\bin\vbuilder-cli anim retarget --anim walk,attack --from humanoid --to animal_humanoid --json
```

**命名规范（默认模板，禁止缩写）**：全小写 ASCII、完整单词、下划线分隔——`attack_heavy`、
`turn_left`、`idle_combat`、`onhit`、`dodge_roll`；不允许 `atk_h`、`L_upArm`、数字后缀。
骨骼命名同理：`left_upper_arm`、`right_lower_leg`。

| 分类 | Clip | 必需 |
|---|---|---|
| stance | `idle`、`idle_combat`、`crouch`、`block`、`stun`、`talk` | `idle` |
| locomotion | `walk`、`run`、`jump`、`land`、`turn_left`、`turn_right`、`dodge_roll` | `walk`、`run` |
| combat | `attack`、`attack_heavy`、`cast`、`onhit`、`death` | `attack`、`onhit`、`death` |
| expression | `victory`、`taunt` | |

| 能力 | 细节 |
|---|---|
| 骨架 | `humanoid`（21 骨）与 `animal_humanoid`（27 骨：`tail_01..03`、`left_ear`、`right_ear`、`jaw`） |
| 绑定 | 按零件名关键词自动路由到骨骼 + 骨链限制 + 左右限制 + 武器/护甲刚性绑定 |
| 动画工具 | `mirror`、`time_scale`、`blend`、`retarget`、`sample`、`pose_worlds` / `skin_part` |
| 重定向 | `walk` 在兽人骨架上 8→12 轨、`attack` 6→10、`death` 9→13；多出的骨骼按阻尼次级运动派生 |
| 旧版示例文件 | 英雄 = 42 mesh / 1 skin / 20 animation / 14,204 三角形 / 1.79 MB |

说明：英雄是基础几何拼装的 blockout 级角色（14k 三角形，PBR 配色），不是手绘 30k 面角色资产；
可生产化的是**管线**（骨架、权重、clip、重定向、蒙皮、导出），美术本身预期由导入网格替换，而同一套 clip 继续可用。

## 接入自有角色（v0.4.0）

动画库不绑定 vbuilder 自己建的网格。任何带蒙皮的 glTF/GLB（Mixamo、Blender、其他 DCC 导出）都能导入、
把 128 条内置 clip 重定向到它的骨架上、做一致性校验，并在不开建模软件的情况下渲帧检查。
完整规范见 **[docs/IMPORT.md](docs/IMPORT.md)**。

```powershell
& .\build\bin\vbuilder-cli anim check hero.glb --require-core --json                    # 骨骼/权重/四元数/必需 clip
& .\build\bin\vbuilder-cli anim inject hero.glb -o hero-rigged.glb --anim all --json    # 128 条 clip 打到它骨架上
& .\build\bin\vbuilder-cli anim preview hero-rigged.glb --anim walk --time 0.3 --render walk.png
```

| 步骤 | 实际行为 |
|---|---|
| `check` | 逐条校验 channel 目标与 sampler accessor 越界、权重和（1 ± 0.02）、四元数模长（1 ± 0.01）；`--require-core` 时报告 `idle`/`walk`/`run`/`attack`/`onhit`/`death` 缺哪条（缺则退出码 3） |
| `inject` | 外来骨名映射到规范骨名（`mixamorig:LeftArm`、`forearm.L`、`thigh.R` 等），按角色身高缩放位移做重定向，每条 clip 追加一组动画；原网格、材质、蒙皮 buffer 一律不动 |
| `preview` | 在单个时间点求值节点图 → `world(joint) × inverseBindMatrix` → 4 影响 CPU LBS → 零 GPU 光栅器；属于结构与视觉门禁，不是参考级渲染器 |

| 导入后的角色（绑定姿态） | 注入 clip（`walk` 0.30 s） |
|---|---|
| ![英雄绑定姿态](demo/screenshots/hero-bind-pose.jpg) | ![导入后行走](demo/screenshots/hero-imported-walk.jpg) |

`demo/models/mixamo-named-hero.glb` 把全部骨名改成 Mixamo 写法，矩阵断言 21/21 骨映射、注入 128 条 clip、
`badQuaternions: 0`。

导入限制：不支持通用约束栈、完整曲线编辑器、贴图烘焙、形态键、动画 FBX 或外置 buffer 的 glTF 输入。导入层级里的静态旋转在推导枢轴时被忽略；左右判定只看骨名。

## 定位对比

| 维度 | vbuilder | Bob（[`Bndrwe/bob`](https://github.com/Bndrwe/bob)，参考） | Blender（参考） |
|---|---|---|---|
| 脚本语言 | 原创 `vbuilder-pipe`，显式 `|>` 与 `check` 断言 | Bob / Sculta 管道脚本语言 | In-process API |
| 运行时与二进制 | 纯 Wang **纯 AOT** 单二进制（Win exe 约 1.08 MB），无插件宿主依赖 | `v1.1.1` 也是单原生二进制（约 1.16 MB），官方 Release **只有 Linux x86_64** | 完整 Blender + 内置 Python |
| 发布/验证平台 | **Windows x86_64 + macOS arm64** | `v1.1.1` 仅发 `bob-linux-x86_64` | 跨平台 DCC |
| 调试方式 | 逐级 `trace`、确定性 `mesh_hash`、`--until-stage` 二分定位、导出前 `check` 门禁 | JSON eval/trace 报告 | 大纲、修改器、Python 控制台 |
| 内置校验 | `verify` + 严格导出前拓扑门禁（边界/非流形边、有限坐标、正体积） | 拓扑诊断 | 几何检查插件 |
| 工程化 | `project init/check/build` + SHA-256 外置模型拉取器 | `bench/` 基准脚本 | `.blend` 工程 |
| 编辑器工具 | 内置 `fmt`、`symbols`、`lsp` + VS Code `.vsix` | 脚本文件 + CLI | 原生完整 DCC |
| 导出格式 | GLB/glTF（PBR、蒙皮与动画）、BVH 动作、静态 FBX/DAE/USDA/OBJ/STL/PLY；PNG 预览 | GLB、OBJ、STL；PNG 路径追踪渲染 | 丰富网格/动画/UV/贴图格式 |
| 角色管线 | 128 条内置 clip、**外来骨架**重定向（`anim inject`）、蒙皮+动画 GLB 导出、任意导入 GLB 的 CPU LBS 预览、`anim check` 一致性门禁 | 无——只做静态 CSG | 完整骨骼/IK/约束栈、NLA、形态键 |
| 预览渲染 | 零 GPU CPU Z 缓冲 Gouraud + 高光；另有 `agent look` [CPU / GPU 路径追踪](docs/agent.md#look-and-brush) | CPU 路径追踪（BVH + ACES，`--spp`） | Cycles / EEVEE |
| 代理接口 | MCP stdio（`spec`、`eval`、`render`、`inspect`、`verify`、`trace`） | CLI / JSON | Python 自动化 |

vbuilder-pipe **不兼容** Bob-Pipe 或 Sculta-Pipe，仅借鉴工作流。`bench/tasks/bob/` 保留了未改动的 Bob MIT 基准脚本（见 `bench/LICENSE.bob`）。单竖线 `|` 会被拒绝并提示使用 `|>`。

## 工程化与外置测试模型

仓库 `git clone` 不拉大体积测试模型：精选模型放在 `demo/`，其余 5 个测试模型（二次元 GLB、地编 GLB、19 万面压力模型、水密地编 OBJ、故意开放的负例 OBJ）放在外置仓 `neko233-com/vbuilder-open-library` 的 GitHub Release `models-v1`，按需拉取到 `.cache/assets/` 并逐文件校验 SHA-256：

```powershell
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json
./build/bin/vbuilder-cli project init my-prop --name MyProp --json
./build/bin/vbuilder-cli project check my-prop --include-external --external-dir .cache/assets --json
./build/bin/vbuilder-cli project build my-prop --out my-prop/dist --json
```

## 性能对比 Bob

完整可复现脚本、逐任务实测数据与短板说明见 **[docs/benchmarks.md](docs/benchmarks.md)**，一键复现：`pwsh scripts/bench.ps1`。

核心实测结论（完整 17 项数据、方法与短板见 [docs/benchmarks.md](docs/benchmarks.md)）：

| 指标 | vbuilder（纯 AOT） | Bob `v1.1.1` | 说明 |
|---|---|---|---|
| 二进制体积 | **1.08 MB**（Win exe）/ **1.28 MB**（macOS） | **1.16 MB** | 两边都是单原生二进制，均不依赖 Python |
| 冷启动 | macOS M4 中位 **1.81 ms**；同机 VM 中位 **8.94 ms** | 同机 VM 中位 **8.49 ms** | 同机基本打平 |
| CSG `eval` 速度（14 项严格通过几何均值，同机 VM） | 218.28 ms | 17.95 ms | **Bob 快约 12.2 倍**，且三角面数少 3–8 倍 |
| 通过项体积误差 | 14 项全部 **0.00%** | 基准 | vbuilder 额外强制非水密不可导出 |
| 预览渲染（640×480，非同类画质） | **约 200–370 ms** 零 GPU 光栅 | **约 1150–1370 ms** `--spp 16` 路径追踪 | 正交预览反馈快，但不等同路径追踪画质 |
| 严格水密基准通过（v0.2.6） | **16 / 17**（`lens_cap` 已在 v0.2.4 修复） | 17 / 17 导出 | 仅剩 `pipe_tee` 未严格通过（近切向圆管相交，需精确谓词） |

**v0.2.6**：布尔运算先按**包围盒**裁剪——多边形的 AABB 与其他实体 AABB 不相交时，它既不可能在其内部、也不可能被其表面切开，直接保留、不进 BSP。17 项基准几何平均 **49.4 → 45.0 ms**（`pipe_tee` **2025 → 1072 ms**，1.89x），严格水密仍 **16/17**；所有闭合夹具体积与 v0.2.5 完全一致（0.000%），三角形更少（`bracket` 2060 → 1430、`flange` 9334 → 4764）。光线奇偶分类实验把 `pipe_tee` 压到 658 ms 但严格率掉到 4/17，已记录为死路——剩下 2.5 倍差距需要换内核，不是调裁剪。

一句话：**CSG 建模吞吐目前 Bob 领先约一个数量级**，vbuilder 胜在纯 Wang 纯 AOT 单文件跨 Windows/macOS 分发、
约 1.81 ms 级 Apple Silicon 冷启动、极快的正交预览、导出前强制水密门禁，以及 LSP / VS Code / MCP / `project` 工程化链路。

## 架构

```
.vbuilder 脚本
    |  词法 / 语法分析 / 求值  (Script.wang)
    v
AST  --管道阶段-->  core.Mesh  (Core.wang)
    |                    |
    |  Primitives.wang   |  Ops.wang / Csg.wang
    |  (解析几何体)      |  (变换、CSG 布尔)
    v                    v
Diagnostics.wang  (拓扑：边界/非流形边、边界环、连通分量、
                   欧拉示性数与亏格、mesh_hash、警告)
    |
    +--> Formats.wang   GLB（Z-up→Y-up、unit_scale、PBR）、OBJ / STL / PLY
    +--> Render.wang    零 GPU 正交 Z 缓冲 PNG 预览
    +--> Engine.wang    写文件前的严格拓扑门禁、报告/错误 JSON
    +--> Mcp.wang       stdio NDJSON JSON-RPC 2.0 服务
    +--> GuiApp.wang    纯 Wang 原生 3D 编辑器 GUI（wang-gui Metal/DX12，纯 AOT，CLI 不依赖）
```

## 快速开始

前置条件为 PowerShell 7 和支持 `const` 的全局 Wang 编译器。可用 `-WangExe` 或 `WANG_EXE` 指定，详见[平台说明](docs/platforms.md)。

```powershell
# 默认同时构建桌面和无头工具
pwsh -NoProfile -File ./scripts/build.ps1

# 裸 spec 即无头冒烟测试：快速退出 0，绝不弹窗
./build/bin/vbuilder-cli spec
```

创建 `bracket.vbuilder`：

```vbuilder
# vbuilder-pipe 支架（单位：毫米）
units("mm")

let plate_w = 60
let plate_d = 40
let hole_r = 4

part "base" = box(width=plate_w, depth=plate_d, height=8)
    |> translate(dy=-20)
    |> cut(cylinder(radius=hole_r, height=20, segments=24) |> translate(dx=-18, dz=-1),
           cylinder(radius=hole_r, height=20, segments=24) |> translate(dx=18, dz=-1))
    |> material("steel")

check watertight
check min_volume=1000
check max_tris=5000
```

运行闭环：

```powershell
# 1. 校验不变量（内置检查 + 脚本内每条 check）
./build/bin/vbuilder-cli verify bracket.vbuilder --json

# 2. 求值并写出模型 + PNG 预览
./build/bin/vbuilder-cli eval bracket.vbuilder --out build/bracket.glb --render build/bracket.png --view iso

# 3. 用逐级 trace 二分定位出错部件
./build/bin/vbuilder-cli trace bracket.vbuilder --dump-dir build/trace

# 4. 用源码解释器跑同一 CLI（免本地编译）
wang run src/main.wang -- verify bracket.vbuilder --json
```

## 示例

完整可运行脚本见 [`examples/`](examples/)：

| 文件 | 展示内容 |
|---|---|
| `bracket.vbuilder` | 底板 + `cut` 安装孔，金属材质，体积/三角形数检查 |
| `flange.vbuilder` | `pipe` 管壁 + 四个螺栓孔，铝材质 |
| `hex_nut.vbuilder` | 六棱柱被圆柱通孔，钢材质 |
| `mug.vbuilder` | 带底厚的空心杯，陶瓷着色预设 |
| `gear_mount.vbuilder` | 基座凸台、轴和安装孔，用 `join` 装配 |
| `extruded_profile.vbuilder` | 凹多边形 2D 轮廓沿 Z 拉伸，包围盒检查 |
| `sphere_cone_stack.vbuilder` | 多部件 `--scene` 装配，逐部件检查 |
| `mirrored_pair.vbuilder` | 用 `mirror` 生成对称件，径向孔阵 |
| `variants.vbuilder` | `let` 驱动的参数化板，供 `--set` 批量出变体 |
| `quad_plate.vbuilder` | 简单参数化板，用于渲染 / trace 演示 |
| `gear_spur.vbuilder` | 基础梯形齿齿轮（轮廓齿轮，非渐开线精密齿轮；使用前需验证） |

## 文档

- [docs/language-design.md](docs/language-design.md) — 设计动机、文法、单位、哈希规范、非目标
- [docs/spec.md](docs/spec.md) — 完整 vbuilder-pipe 参考图元、算子、材质、检查、错误、JSON 规范
- [docs/cli.md](docs/cli.md) — 每个子命令、标志、退出码、JSON 报告规范、示例
- [docs/agent-guide.md](docs/agent-guide.md) — 代理闭环、警告、MCP 客户端配置、BlackEngine 工作流
- [docs/architecture.md](docs/architecture.md) — 模块划分、CSG 注意事项、确定性、性能说明
- [docs/testing.md](docs/testing.md) — 构建/测试命令、无头优先纪律、干净检出契约
- [docs/mcp.md](docs/mcp.md) — MCP 协议、工具表、返回结构、客户端配置
- [skills/vbuilder/SKILL.md](skills/vbuilder/SKILL.md) — 精简代理技能与文法速查
- [skills/vbuilder/scenes.md](skills/vbuilder/scenes.md) — 实用零件配方及验证命令

## BlackEngine 集成

BlackEngine（`https://github.com/neko233-com/BlackEngine`）通过 `ensure-vbuilder.ps1`
拉取本仓库。引擎直接编译 `src/main.wang` 时保留包名 `vbuilder` 以兼容旧的
`spec` 冒烟流程；本仓库构建脚本会将此入口命名为 `vbuilder-cli`。
[独立对接测试](docs/game-assets.md#native-blackengine-handoff-check)用原生引擎模块
检查 GLB 结构并比对角色蒙皮顶点，不改动引擎仓库。

## 诚实的限制与未验证项

- 渲染器是带着色的**软件光栅化器**：正交 Z-up 视图、Gouraud 顶点法线着色 + Blinn-Phong
  式高光、渐变背景。另有独立 CPU / GPU 路径追踪器（`agent look`）。封闭实体可通过[玻璃渲染配置](examples/glass.look.json)实现折射和按厚度吸收；脚本中的 `glass` 仍只是偏色预设。
- Motion 支持分层片段、局部姿势与双骨 IK，并提供桌面 Graph/Dope Sheet 画布（关键帧拖拽、框选、插值与 Bezier 手柄）；任意约束栈仍不在范围内。
  三角形、材质、碰撞、LOD 与帧耗预算仍需在目标游戏中验收。
- BSP CSG 通过对每个网格做平面分割完成。精确共面接触可能产生碎三角形；做布尔并集时
  用微小 epsilon 让体素略微重叠，独立壳体用 `join`。见 `docs/architecture.md`。
- 报告中的度量（`volume`、`area`、`bbox_min`、`bbox_max`）以**脚本单位**计
  （`volume` 单位 `unit³`，`area` 单位 `unit²`），不是导出后的米。
- 各平台覆盖范围和实测性能记录在 `docs/testing.md` 和 `docs/architecture.md`；未测量
  的内容标注为未验证。

## 第三方声明

概念启发来源（Bob、Sculta、CSG 概念）以及 `wang-gui` 依赖的许可说明，见
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 扩展代理与游戏资产工具链（本分支）

- **插件（借鉴 OpenIDEA）**：默认原生 `.wang` 源码热加载/热卸载，可选纯 Wang WASM v1 沙箱；能力风险 + 授权账本（`.vbuilder/grants.json`），支持 git/HTTP 安装与溯源（`vbuilder-cli plugin install <url>` / `update` / `uninstall` / `sources`）。见 [docs/plugins.md](docs/plugins.md)。
- **代理精确修改 + 人机共存**：`vbuilder-cli scene_state` / `patch` / `session` CLI 与 MCP 工具按 `let` / `part` / `stage` / `check` 精确定位，用 `base_rev` CAS 与 NDJSON 日志防覆盖；GUI 自动保存会比对磁盘内容。
- **游戏坐标系与动画样例**：`vbuilder-cli spec coords`、`vbuilder-cli export --target blackengine|unity|ue5`、`vbuilder-cli asset human|tilekit|weapon|prop`、[信号刀与录音终端的三档可编辑模型](docs/game-assets.md#equipment)、`vbuilder-cli compare blender`。示例包括[报时员](examples/characters/noon.vproject) 和 `examples/levels/european_house.vbuilder`（76 水密部件、200 cm 网格）。见 [docs/game-assets.md](docs/game-assets.md) 与 [docs/blender-comparison.md](docs/blender-comparison.md)。

## v0.6.0 — Blender 级建模算子 + 插件包（生产可用）

- **Blender 风格算子**（`src/BlenderOps.wang`，严格水密门禁）：
  `curve_tube`、`nurbs_patch`、`curve_array`、`profile_loft`、`rounded_box`（用 `profile="round"` 生成球面圆角）、`revolve`/`lathe`、`sweep`/`tube`、`bevel`、`inset`、`subdivide`、
  `smooth`（Taubin）、`decimate`（水密 LOD）、`weld`、`flip`、`recalc`、`hollow`/`solidify`、`uv`。
- **[发束与衣褶](docs/spec.md#paths-array-and-studio-appearance)**。用 `curve_tube` 的 `aspect` 压扁截面，用 `roll` 和 `twist` 设置起始方向和沿程扭转角，再用 `widths` 调整各段粗细。封口和 UV 随截面一起变化。
- **[袖口、衣领和护具](docs/spec.md#hollow-profiles)**。在 `profile_loft` 中设置正数 `wall`，保留外轮廓并生成内壁与两端的环形收口。中间贯通，内外壁及两端各有独立的 UV 区域。
- **[内置工具](docs/agent.md#built-in-kits-and-auto-lod)**：倒角外壳、自动 LOD、带挂点角色、武器和修改器预设。用“插入预设”或 `model.kit` 将装备对齐挂点，保留可编辑参数。通过 `addon builtin`、MCP `addon_builtin` 或桌面 .wang 面板直接使用，无需加载插件。
- **Blender 风格插件包**（`vbuilder-cli addon list|info|run|enable|disable|catalog`，MCP `addon_*`）：
  `examples/addons/` 内置 4 个原生 `.wang` 热加载插件 —— `quick_hardsurface`、
  `blender_lod_chain`、`blender_character_sockets`、`blender_modifier_stack` —— 带分类、属性面板、
  快捷键、`.vbuilder` 模板，并对生成脚本做严格水密校验。
- **桌面工作区**：Layout、Motion、Script、Focus；选中命名部件可定位脚本声明。
- 文档：[docs/addons.md](docs/addons.md)、[docs/blender-comparison.md](docs/blender-comparison.md)、
  [docs/cli.md](docs/cli.md)、[docs/spec.md](docs/spec.md)。

## 网格编辑与工程管理

静态副本用 `project import model.glb --static -o build/model.vproject`，也可在桌面打开 OBJ/GLB，选择“导入全部 → 网格编辑”。保留蒙皮和动作请走[绑定导入](docs/skin-import.md)。[Agent 编辑](docs/agent.md)涵盖组件选择、保护区、拓扑、[多 UV](docs/uv-tools.md)、[纹理](docs/texture-tools.md)和[动作编辑](docs/timeline.md)。

`project build 工程.vproject --dry-run --json` 可先查看输出冲突。[工程工作流](docs/project-flow.md)说明活动资产、交付清单和历史；[命令行](docs/cli.md)包括静态预算、局部查询与偏好迁移。全部待办集中在[统一计划](PLAN.md)，开发目标不代表已通过验收。

### 编辑与交付入口

见[命令工作流](docs/cli.md#planning-history-and-direct-editing)。用 `project import --static` 把 OBJ、GLB 或显式指定 BIN 的 glTF 转成静态可编辑副本；[资源索引](docs/assets.md)能反查引用。[Agent](docs/agent.md) 提供场景、测量、[骨架编辑](docs/rig-edit.md)、[姿势烘焙](docs/pose-constraints.md)与静态导出。[桌面](docs/studio.md)可搜索命令、单独改键、编辑修改器堆栈。[视图融合](docs/view-tools.md)、[离屏视口](docs/viewport.md)、几何诊断及[交付包](docs/delivery.md)不代替真实引擎验收。另见[扩展预检](docs/extensions.md)与[脱敏复现包](docs/repro.md)。

构建可加 `--job ID`，用 `project progress OUT_DIR ID` 查询；[取消与续作](docs/project-flow.md)以单个源文件为边界。另见[代理绑定](docs/surface-bind.md)、[面属性](docs/face-attributes.md)和[几何诊断](docs/geometry.md)。
