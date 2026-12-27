# 露弥 · 星图 / Lune · Star Atlas

**当前状态：暂停角色制作。旧模型未通过造型方向评审。** 下文是历史复现信息，不是当前制作指令。得到恢复建模的要求后，先做[单张评审](art-review.md)。不要因为导出、绑定或渲染器一致就认定造型通过。

**固定演示角色：成年领航员露弥。** 无参数桌面、角色预设、[示例工程](../examples/game.vproject)、动作库和引擎交接测试均以同一角色为基线。继续迭代拓扑、布料、表情或渲染时保留身份与比例，除非用户明确要求换角。旧角色脚本只留作兼容性测试。Q 版只在用户主动选择时打开。

![从烘焙 GLB 读回的露弥，待机脸部、正面和行走背面](../demo/screenshots/lune.png)

[游戏模型](../demo/models/lune.glb) · [可编辑分层](../examples/characters/lune.vbuilder) · [Wang 生成器](../examples/characters/lune.wang) · [造型 Skill](../skills/anime-character/SKILL.md)

## 主参考与设计取舍

唯一主参考为《鸣潮》**珂莱塔的初始造型**。公开资料仅用于造型和镜头研究，不包含游戏模型、贴图、原动作或拆包数据。

| 来源 | 观察或查阅范围 | 应用到露弥的决定 |
|---|---|---|
| 鸣潮官方 [角色 PV《悔罪的暮宴》](https://www.bilibili.com/video/BV1Qs6aY7E38/) 与[战斗演示](https://www.youtube.com/watch?v=-zDZ8JGrhXQ) | 角色语境与动作复查入口；不是可导入资产 | 不用战斗特效掩盖基础网格，把待机和移动分开验收。 |
| [实机待机、侧面和动作截图](https://news.17173.com/content/12312024/165401909.shtml) | 前摆短、后侧衣片较长、长发和靴筒形成纵向分区；抬臂后依然能分辨脸和前臂 | 露弥用窄腰、亮肩、前短后长的燕尾和深色鞋靴。手臂、后发、两侧外套各用自己的轨道。 |
| [服装要素与设计解读](https://wuwa.huijiwiki.com/wiki/%E7%8F%82%E8%8E%B1%E5%A1%94%2F%E6%9D%82%E8%B0%88) | 玩家资料，非官方尺寸表。关注配件如何传递职业 | 不搬用原角色标识、武器和服装。露弥以偏戴星图帽、黄铜罗盘、海绿色晶体、酒红领结和星轨衣摆作为身份标记。 |

以下数字是**露弥自己的设计值**，不是对竞品模型的测量。足底 0 mm，髋关节 869 mm，肩关节 1305 mm，下巴 1434 mm，颅顶约 1661 mm；不计帽饰约 7.3 头身。身体面向 -Y，Z 向上，导出为 glTF 右手 Y-up 米制。Q 版另设骨骼位置和比例，不会成为下次启动的默认值。

## 修改入口

- [Lune.wang](../src/Lune.wang) 选择比例与生成分层；[Atelier.wang](../src/Atelier.wang) 封闭放样、截面、曲线笔触和 UV 图块。镜像眼部必须保持三角形朝外，不能只看双面预览。
- [面部](../src/LuneFace.wang)、[头发和帽饰](../src/LuneHair.wang)、[服装](../src/LuneCostume.wang)、[四肢](../src/LuneLimbs.wang) 都是三维几何。编辑器内可直接选层、移动、换色或改脚本。修改分层清单后同步示例，保持入口一致。
- [绑定](../src/Rig.wang)：保留原名字和毫米单位；标准人形发现命名层 lune_head_porcelain 时使用角色自身的 21 个关节及两节发链和左右衣尾，不按 --height 套用通用身高。不要在一个场景混合两套体型。衣摆跟随是[程序化旋转曲线](../src/Anim.wang)，不等于碰撞布料。
- [游戏流](../src/SkinStreams.wang)：先逐层计算权重，再按相同 PBR 参数合批。只合并同一原顶点且 UV 和法线兼容的角点，保留硬边与接缝。官方 GLB 为 74 个编辑层、32 个材质批次、56,420 个三角形、51,946 个导出顶点、1 套蒙皮、25 个关节、128 个内置动作。约 4.53 MiB。额外安装的动作包会改变 all 输出。
- [预览着色](../src/Cel.wang) 用 cel_ 材质名做柔和分段明暗，GLB 保存可移植的 PBR 分色、法线和 UV0。非内置引擎默认光照不保证和预览一致。没有手绘贴图集、表情形态键、逐指骨、物理布料或多级 LOD；水密是按层边拓扑检测，不排除层间穿插。

## 复现

在仓库根目录使用 PowerShell 7 和已验证的 Wang 安装，Windows x64 或 macOS arm64。桌面打开后在未选中网格时用 Object 下的 Full body / Portrait / Back 和 Preview idle；点空白区域取消选择。布局的 Export GLB 是静态导出，动作模型用 Motion → Bake all GLB 或以下命令。

```powershell
pwsh -NoProfile -File scripts/build.ps1
$cli = './build/bin/vbuilder-cli'
New-Item -ItemType Directory -Force build/game | Out-Null
& $cli project check examples/game.vproject --json
& $cli verify examples/characters/lune.vbuilder --scene --json
& $cli anim bake examples/characters/lune.vbuilder --anim all -o build/game/lune.glb --json
& $cli anim check build/game/lune.glb --require-core --json
& $cli anim preview build/game/lune.glb --anim walk --time 0.12 --view front --size 768x1536 --render build/game/walk.png --json
& $env:WANG_EXE build-bin scripts/lune-sheet.wang --backend native --no-plugins -o build/sheet
& ./build/sheet/vbuilder
# Only for an art-reviewed fixture, requires a local BlackEngine checkout
pwsh -NoProfile -File scripts/test-engine-handoff.ps1 -ReviewedFixture
```

预览图由 [lune-sheet.wang](../scripts/lune-sheet.wang) 读取实际 GLB 的 idle 0.60 秒和 walk 0.02 秒输出，背景和圆环属于展示板，不烘焙进网格。引擎测试使用真实 BlackEngine GltfInspect 和 CPU SkinnedMeshDeform，遍历每段的 25%、50%、75% 采样和每个索引角点；在 Windows x64 测得共 64,995,840 次，最大位置误差约 0.23 微米。它不是整部游戏的运行测试，也不验证 GPU 帧预算、碰撞或每一帧的衣物遮挡。
