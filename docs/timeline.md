# 角色动画时间轴

[露弥的航程](../examples/characters/lune.timeline.json) 把待机、行走、施法、收势排成 4 秒动作。第 60 帧，左上臂抬至 −128°，腿仍在走；采样越过这一帧时，游戏可以触发 `cast` 事件。动画数据是 JSON，不运行项目脚本、插件或外部 DCC。

## 工作流

- 一个 `.vproject` 可以用相对路径指定 `"timeline":"shots/main.timeline.json"`。所有时间轴命令都可以直接传工程，默认读取第一场景的绑定，`--model` 可以显式覆盖。单独传时间轴时，检查、采样与改键可使用通用人形；交付前必须传真实模型。
- **直接做动作**：在「动画」中点「新建空白动作」（默认 2 秒、30 fps），或预览一段动作，点「编辑此动作」。切到目标关节，拖动时间轴定位，用局部旋转和位移的 ± 调整姿势。每次调整会在当前帧插入或更新一组 XYZ 键；「上一键/下一键」跳转，「删除键」删除当前键。动作库素材不变。循环动作的首尾联动，不能单独删除接缝。副本读取已经适配本角色的动作，在原始折点两侧保留帧采样，时长取最近整帧，不会再次缩放根位移。形态键请用原时间轴编辑。
- **摆姿势**：在动作时间轴上方点「姿势」，从列表或视口选骨骼，拖动旋转环或选轴并用 ±10° 调整。预览可同时改变多个关节；「姿势打关键帧」一次提交全部改动，「重置姿势」只放弃临时调整。在可编辑动作中直接更新原轨道，条带序列仍使用叠加层。用「完成」返回变换，帧与关节不变。手脚控制见 [IK](ik.md)。「运动残影」叠加前后 4 帧的骨架参考，蓝色为之前，金色为之后。
- **烘焙为可编辑副本**：在动作信息卡点击「箭头落入菱形」图标，把当前单角色的片段、遮罩、过渡、叠加层和 IK 解算结果变成局部 XYZ 键。副本保留时长、精确帧率、循环、标记、元数据和原形态轨，不重复应用 IK。先按六个通道的线性插值误差减键，再重新编译，逐骨骼逐帧检查旋转和位移差均不超过 0.000001，失败不替换原动作。内存副本可撤销回原片段，即使打开自动保存也不覆盖原文件。含多对象、相机或活动对象配置的场景不做此转换。
- **保存和继续**：新动作先留在内存。首次按 Ctrl+S 可直接回车接受建议路径，也可填新路径（自动补 `.timeline.json`）。关闭窗口前要保存；有文件路径后才会自动保存。切回动作库再点「时间轴」时恢复当前关节和帧。编辑副本使用标准 `replace` 轨道（`vb_keys_` 前缀），不必手写 JSON。
- 桌面 **Motion → Timeline** 打开工程时间轴或选 JSON；**New take** 把库里的单条动作存为保留动作条的序列，**Clips → + Clip** 追加当前动作。也可启动 `vbuilder scene.vproject --timeline shots/main.timeline.json --time 1.5`。下方显示时间尺、重叠动作条、遮罩、淡入淡出、事件及当前关节的编辑键；超出三行的动作条共享最后一行，可以用右侧箭头逐条选。拖动定位，点事件或关键点跳转，步进、局部插键和拆分使用原始帧率（含 30000/1001 等分数帧率）。
- **Motion strip** 改起始帧、长度、速度、倒放或移除。**Pose layer** 用关节箭头、XYZ、角度步长和影响半径编辑。每个新键有独立加法层及两侧零值保护键；Key 插点，Erase 删除当前局部层；已有键保留原半径。Undo/Redo 保留 32 次，默认自动保存。外部合法改动热加载，解析失败保留上次有效版本。有本地未保存改动时不重载，写入前会比较磁盘原文，有冲突请 Save copy。IK 在姿态层之后求解，可能覆盖关节调整。
- **Engine** 切到固定 BlackEngine 检查机位，不显示网格、操控器或骨架。它只用于验证交接，不代替[首帧美术评审](art-review.md)。
- **TakeEdit 非破坏动作条 API**：`Take.strip_edit(op, p0, p1, skeleton, store, automatic)` 支持 `split`（绝对整帧切分，左右两段保持播放相位）、`slice`（从选中动作条移除 [from,to) 区间并保留左右片段）、`crop`（拖拽裁剪到保留区间）、`crossfade`（按帧设置 `fadeIn`/`fadeOut` 渐变）、`mute`/`solo`/`lock`（`p0>0` 开、`p0<0` 关、`0` 切换）。分裂/切片/裁剪克隆原动作条并保留 `muted`/`solo`/`locked`、`mask`、`weight`、`speed`、`reverse` 等字段；锁定动作条拒绝除静音/独奏/解锁外的编辑，解锁后可继续编辑。切分可跨多次循环回绕，支持在加权淡入、淡出和倒放中切分。`edit` 也可用当前帧调用 `split` 以及切换 `mute`/`solo`/`lock`。`Take.panel_json()` 返回 `vbuilder.take-panel/1`（动作条起止帧、长度、渐变帧数、标志、遮罩及 `controls` 可编辑/可切分/可裁剪/可交叉淡化状态），供 Studio 面板数据消费；保存后重新打开同一 `.timeline.json` 会恢复这些编辑状态。当前 Studio 的 `take_panel` 按钮尚未全部接到新增 API（本次未修改 `StudioUi.wang`）。

### Agent 局部改键

```powershell
$cli = './build/bin/vbuilder-cli'
$src = 'shots/main.timeline.json'
$baseline = & $cli timeline sample $src --frame 60 --bone head --json | ConvertFrom-Json
$edit = @('timeline','key',$src,'--frame','60','--bone','head','--axis','z','--degrees','-5',
          '--radius-frames','6','--expect-source',$baseline.source_sha256)
& $cli @edit --dry-run --json
# 检查 before、after 和范围后才提交到新文件
& $cli @edit -o build/changed.timeline.json --json
```

`--axis x|y|z` 的非零角度增量为 ±180° 以内，`--erase` 代替轴和角度，删除同帧同关节的编辑层。半径默认 8 帧，1..3600。CLI 逐一比较编译后的本地关节键，若其他关节或窗口外出现可测变化（例如 IK 连带改变），报 `E_SPILL` 不写入。父骨旋转引发子骨的世界位置变化是正常的。输出含 `changed_keys`、`unchanged_keys`、`after_sha256`；哈希保护的是时间轴源文，不是所有绑定文件。输出路径必须是新的 `.timeline.json`。

### 单帧与动画输出

默认 `timeline render <文件或工程> --frame 0 --size 640x960 --view studio -o first.png` 只写一张图，帧号默认 0；独立时间轴还需传 `--model`。首图未通过时停止。**仅在确认方向后**，`--sequence -o DIR` 可写 PNG 序列，或 `--sequence -o NAME.gif` 写无声循环预览；支持 `--start N --end N --step N`，首尾均包含，默认 [0, frames-1]。PNG 每边 16..2048；GIF 每边最多 1024、总计 3200 万像素、600 帧、50 fps，使用双倍分辨率采样、统一 256 色调色板和 LZW，按百分之一秒量化。GIF 为评审件，不用于像素验收。不会覆盖已有帧。可选 `--view blackengine` 用固定米制机位而非艺术预览。

## 从检验到交付

在项目根目录用 PowerShell 7 运行。Agent 应传 `--model`，否则检查和采样使用 1800 mm 的通用骨架，看不到角色专用关节。

```powershell
$cli = './build/bin/vbuilder-cli'
$take = 'examples/characters/lune.timeline.json'
$hero = 'examples/characters/lune.vbuilder'
& $cli timeline check $take --model $hero --json
& $cli timeline sample $take --model $hero --frame 60 --bone left_upper_arm --since 1.9 --json
& $cli timeline bake $take --model $hero -o build/game/voyage.glb --events build/game/voyage.events.json --json
& $cli anim check build/game/voyage.glb --json
& $cli anim preview build/game/voyage.glb --anim custom_voyage --time 2 --view front --size 768x1536 --render build/game/voyage.png --json
```

- `check` 校验并编译全部帧。时间轴命令都接受 `--rig humanoid|animal_humanoid`；默认 `humanoid` 在发现露弥分层时选择专用骨架，其他角色按场景最高 Z 坐标拟合。`--model` 接受 `.vbuilder` 或 `.vb`，处理整场景。
- `sample` 用 `--frame` 指定从 0 开始的整数帧，或用 `--time` 指定秒（支持子帧），默认 0，不可超出时长。省略 `--bone` 列出全部骨骼。`pose` 每行含 `bone`、局部 XYZ 欧拉角 `rotation`（度）、相对绑定的局部位移 `translation`、世界关节位置 `world`。位移和位置使用报告 `unit` 的作者单位，Z 朝上。
- `sample --since <上一采样秒数>` 另返回 `crossed`，按播放顺序列出位于 **(上次, 当前]** 的事件。同一时刻重复采样不会重复触发。当前值更小时，非循环视为反向定位而不触发，循环按回绕一次处理，先尾后头，含 0 秒。多次回绕需由调用方拆分。
- `bake` 要求 `--model`、`-o`（或 `--out`），逐层检查水密性后导出一条已绑定动作。`.glb` 输出后检查蒙皮、关节数及四元数；`.gltf` 同时写出同目录的二进制文件；`.bvh` 只含骨骼运动，按原帧率以厘米记录，循环时不重复结束帧。`--events` 可另写事件文件，拒绝覆盖其他类型的 JSON。文件分别写入，不是跨文件事务。
- 成功报告 `vbuilder.timeline-report/1` 中 `frames` 为帧间隔数，`strips`、`tracks` 分别为源动作条和局部编辑轨数量，不是导出关节数。`written` 列出所有导出路径。失败返回非零退出码，`--json` 下错误位置在 `error.message`。

## 数据格式 `vbuilder.timeline/1`

```json
{
  "schema": "vbuilder.timeline/1",
  "name": "look",
  "fps": 30,
  "duration": 2,
  "loop": false,
  "strips": [
    {"clip":"walk","start":0,"duration":2,"repeat":true},
    {"clip":"cast","start":0.5,"duration":1,"fadeIn":0.2,"fadeOut":0.2,"mask":["left_upper_arm","right_upper_arm"]}
  ],
  "tracks": [
    {"id":"glance","bone":"head","mode":"add","curve":"smooth","keys":[[0.5,0,0,0],[1,0,0,12],[1.5,0,0,0]]}
  ],
  "markers": [{"name":"look_target","time":1}]
}
```

`schema`、`name`、`fps`、`duration` 必填。`name` 为 1–48 个小写 ASCII 字母、数字或下划线，导出自动加 `custom_`。`fps` 可为 1–120 的整数或 `[num,den]` 有理帧率（`den` 1–1001、`num` ≤ 120000 且 `1 ≤ num/den ≤ 120`；例如 NTSC `[24000,1001]`），`duration` 以秒计，必须对应 1–3600 个完整帧间隔（按有理数精确判断，小数 JSON 容差 0.0001 帧）。整数 `fps` 行为保持不变；有理帧率下 `Sequence.fps` 仍提供四舍五入的旧整数供旧调用方使用，精确值由 `timeline.rate_of(seq)` 与 `seq.clip.fps_num/fps_den` 给出。`loop` 默认 false；true 时以第 0 帧闭合最后一帧，作者仍需检查跨边界动作是否自然。`strips`、`markers` 各不超过 128 项，`tracks` 不超过 1024 项，至少有一个动作条、骨骼轨或形态轨。文档上限 256 MiB，骨骼总采样数不超过 1,048,576，未知字段、未知动作、无效骨骼或错序关键帧会报错。

除源素材的 `offset`、`limit` 外，时间轴中的时间均以秒表示且必须落在整帧上（容许小数表示误差 0.0001 帧）。例如第 7 帧 / 24 fps 可写作 `0.29166667`。同一骨架的动作条先各重定向一次，再按数组顺序从绑定姿势逐层混合，最后应用编辑轨。

#### 统一时间基准与跨帧率转换

- `timeline.Rate { num, den }`、`parse_rate_value(v)`、`rate_of(seq)`、`frame_at(seconds, rate)`、`seconds_at(frame, rate)` 是有理帧率换算的唯一入口；标记时间、动作条起止/淡化、局部轨时间、循环末帧（`loop=true` 时最后一帧闭回第 0 帧）和烘焙采样均按精确有理数计算，不再经过取整后的整数 fps。
- `timeline.markers_json(seq)` / `events(seq)` 的 `frame` 使用精确有理帧；`events` 额外给出 `fps_num`/`fps_den`/`fps_value`，旧 `fps` 字段保留整数近似。
- `timeline.convert_fps(src, num, den)` 返回 `Converted { ok, error, text, frames, num, den, adjusted }`：保持总时长（不能整除目标帧时按最近整帧并置 `adjusted=true`，同时更新 `duration`），按目标帧重采样局部轨/形态轨，映射标记帧、动作条起止/淡化、对象窗口/变换键/灯光强度键和 IK 键，并重写 `fps`；输出文档仍需通过 `timeline.compile` 校验。
- CLI：`vbuilder-cli anim fps-convert INPUT.timeline.json --fps N|N/D -o NEW.timeline.json [--json]` 写出新文件并读回逐字节校验（已存在拒绝覆盖）。
- 桌面和 Agent 的双骨 IK 按有理帧率逐帧求解。以 `[24000,1001]` 为例，第 6 帧的目标在 0.25025 秒，改写该帧仅更新原键。
- `timeline check/sample/key/bake/render` 的报告保留整数近似 `fps`，并附带 `fps_num` 与 `fps_den`。帧采样、编辑预览、事件、PNG 序列和 BVH 采样数使用有理帧率。GIF 根据累计时长取整到百分之一秒，最小间隔为 0.02 秒。骨骼 FBX 将分数帧率写入 `CustomFrameRate` 和动作栈。GLB 动作通道仍按秒写入。

在桌面[片段编排](studio.md#片段编排)中，拖动和属性面板共用同一份时间轴。裁剪与切分继承原相位和权重窗口，切口帧仅由右片段贡献。拉伸等比调整速度与淡入淡出，手柄相对裁剪边界取整。替换素材时保留开始、时长、权重、遮罩和渐变，以新素材的完整时长重新定速。交叉过渡由后片段逐步混入前片段，不对两条同时衰减。锁定、撤销、重做、磁盘冲突检查在提交时统一处理。

### 动作条 `strips`

| 字段 | 含义 |
|---|---|
| `clip`、`start`、`duration` | 必填。`anim library search` 查准确的动作键，含内置、`custom_*` 与 `组名/动作ID`。动作条覆盖开始到结束帧，含端点。 |
| `offset`、`limit` | 源裁剪入点和出点，默认为 0 和源时长。 |
| `speed`、`reverse`、`repeat` | 速度倍率 (0,16]，默认 1；反放从裁剪出点开始；重复默认跟随源动作的循环设置。非重复时播放长度 × 速度不能超过裁剪区间。 |
| `phase`、`fadeWindow`、`openEnd` | 切分时自动填写。循环源相位为源秒数（0 到 `limit-offset` 之间，不含上限，默认 0）。`fadeWindow:[已过秒数,原总时长]` 为整数帧对应的秒数，让截取的过渡仍从原曲线上同一点继续。主动重设淡入淡出后用当前片段自身的长度。`openEnd:true` 表示不含结束帧，避免切点被两段重复加权。 |
| `weight`、`fadeIn`、`fadeOut` | 混合权重 [0,1]，默认 1。入出淡化默认 0，使用平滑 S 曲线，二者总和不得超过动作条长度。 |
| `mask` | 可选的非空骨骼名称数组。未指定则作用于所有骨骼，源动作缺失的通道使用绑定姿势。仅掩码中的局部变换被混合，子骨骼仍继承父级世界变换。 |

交叠时后层覆盖前层。要从 A 过渡到 B，让 A 持续到 B 的淡入结束即可，不必同时让 A 淡出到绑定姿势。要把手势叠加到行走上，让行走保持全程，用上身掩码、淡入和淡出包住手势。

### 只修改一处 `tracks`

每项必填 `bone` 和 `keys`，可选唯一 `id` 供 Agent 锁定某次调整。关键帧按时间严格递增，每行格式相同：

- `[秒,rx,ry,rz]` 只写局部角度，不改位移。
- `[秒,rx,ry,rz,tx,ty,tz]` 另写局部位移，可给 `hips` 增加根运动。位移用模型单位，不是导出后的米。
- `mode` 默认 `replace` 直接覆盖；`add` 在之前的结果上叠加。`curve` 默认 `linear`，也可用 `smooth` 做缓入缓出。轨道只作用于首末键之间（含端点）；一个键只影响一帧。叠加轨首尾写零可避免突变。
- 关节轨道的 `curve:"graph"` 允许每个轴独立设键。仍用 `[秒,rx,ry,rz]` 或 `[秒,rx,ry,rz,tx,ty,tz]`。普通数值是线性键；`null` 表示此轴**不打键**，按该轴自己的邻键插值，超出该轴范围时保持边界值；对象键用 `value` 和可选的 `interp:step|linear|bezier`、`handle:auto|free|vector|aligned|broken`、`in_tangent`、`out_tangent`。切线是每秒的斜率或 `[秒差,值差]`，与[曲线编辑](curve-edit.md)共享采样器。每行和每轴都要至少一个有效键。时间按帧严格递增，换帧率时若所有键仍在整数帧则保留手柄，否则按新帧率逐帧重采样为线性键。导出的动作按帧采样，不要求引擎认识手柄。

例如把 X 轴从 0° 缓动到 90°，Y 轴在半秒处单独打键，Z 轴保持到下一键：

```json
{"bone":"head","curve":"graph","keys":[
  [0,{"value":0,"interp":"bezier","out_tangent":0},0,{"value":0,"interp":"step"}],
  [0.5,null,12,null],
  [1,{"value":90,"in_tangent":0},0,10]
]}
```

例如要修第 60 帧视线，先分别 `sample --bone head` 采样 54、60、66 帧并保存基线。新增 `mode:add` 的头部轨道，键为 `[[1.8,0,0,0],[2,0,0,5],[2.2,0,0,0]]`。重采样验证 54 和 66 帧未变，60 帧只增加 5° 局部 Z 转角。导出后再用 `anim preview` 复查 GLB，不要只看 JSON。

### 已有动作的导入

用 `anim library import examples/motions/motions.json --group blue` 安装示例。组内 ID、显示名都不能重复；原有 `idle` 和另一个组的 `red/idle` 都不会被 `blue/idle` 覆盖。重定向时 `map` 把来源关节指向目标骨架，平移按身高调整。时间轴引用缺失时会报错。要脱离原库，编辑稀疏键副本或将合成动作烘焙成独立关键帧，再用 `anim library add FILE --group mine --id run` 入库。见[格式](spec.md#motion-groups)。

[导入现有 GLB/glTF](skin-import.md) 可选择动作名或下标、帧率与原生单位，按联合矩阵重新采样本地轨道；支持只导入动作、只导入骨架或只导入网格，重名动作会按版本保留为不同的时间轴名称。`timeline bake --allow-open` 可烘焙刻意保留开边的干净薄片，不放宽退化面或非流形门禁。

#### 导入 BVH 动作

```powershell
& $cli anim import-bvh assets/hero_walk.bvh -o shots/hero_walk.timeline.json --fps 30 --scale 10 --json
```

`anim import-bvh FILE.bvh -o NEW.timeline.json [--fps N --scale F --name NAME --json]` 读取完整 BVH 层级（`HIERARCHY`、`ROOT`/`JOINT`、`End Site`、`OFFSET`、`CHANNELS`、`MOTION` 的 `Frames` 与 `Frame Time` 以及逐帧数值），写出新的可编辑 `vbuilder.timeline/1` 文档。不会覆盖已有文件：目标已存在返回 `E_EXISTS`，写入后读回校验字节。畸形层级、未知/重复通道、缺失 `OFFSET`/`CHANNELS`、帧数或通道值数量不符、`nan`/非数值、非正 `Frame Time` 都会拒绝并返回 `E_INPUT`。

- 关节名通过 `canonical_bone` 映射到规范骨骼（如 `mixamorig:Hips` → `hips`、`LeftArm` → `left_upper_arm`）；`End Site` 不生成轨道。报告 `mapping` 列出每个关节的 `joint`/`name`/`bone`/`mapped`/`reason`，`unmapped` 列出未映射或重复映射的关节名。没有任何规范骨骼可映射时拒绝生成空时间轴。
- 坐标沿用导出端约定：BVH 为 Y 朝上厘米制，写回作者空间时位移 `(x,y,z)` 对应 `(x,-z,y)`，旋转通道 `Xrotation/Yrotation/Zrotation` 对应作者 `rx/rz/-ry`。`--scale F` 把 BVH 位置值乘到作者单位（默认 `1`；厘米到米用 `0.01`，到毫米用 `10`）。位置通道减去关节 `OFFSET` 后成为相对静止姿势的位移；根关节与有位移的子关节输出 7 列关键帧，其余输出 4 列。
- 默认从 `Frame Time` 推导 1..120 的整数 fps 并逐帧保留全部 `Frames` 个采样（时间轴键数等于 BVH 帧数，`duration=(Frames-1)/fps`）；无法对应整数 fps 时要求显式 `--fps N`。`--fps N` 与源帧率不同时按相同总时长线性重采样，不截断动作。`--name NAME` 指定时间轴名称（自动规范为小写安全标识，默认取文件名）。
- `--json` 报告 schema 为 `vbuilder.bvh-import/1`，含 `source`、`output`、`name`、`fps`、`frames`、`duration`、`source_frames`、`source_frame_time`、`source_fps`、`resampled`、`scale`、`joints`、`end_sites`、`mapped`、`tracks`、`channels`、`mapping`、`unmapped`、`bytes`。生成结果通过时间轴编译器验证后才写出。

### 多对象轨道、相机绑定与道具交接（VB-162 / O03 / VB-180）

同一 `vbuilder.timeline/1` 文档可用可选 `objects` 数组同时驱动多个角色、道具、相机和灯光；顶层 `strips/tracks/shapes/ik` 仍表示名为 `main` 的隐式角色，旧文档完全兼容。`timeline.compile_multi(src, rigs, store)`（以及 `compile_multi_one(src, skeleton)`、`load_multi(path, rigs, store)`）返回 `MultiTake`，每个对象有独立编译的 `Sequence`/变换轨，互不共享求值状态：

```json
{
  "schema":"vbuilder.timeline/1","name":"stage","fps":[24000,1001],"duration":2.002,
  "active":"hero_a","camera":"cam_a",
  "objects":[
    {"id":"hero_a","kind":"actor","rig":0,"strips":[{"clip":"walk","start":0,"duration":2.002,"repeat":true}]},
    {"id":"hero_b","kind":"actor","rig":1,"strips":[{"clip":"idle","start":0,"duration":2.002}]},
    {"id":"crate","kind":"prop","transform":{"keys":[[0,0,0,0],[2,0,0,-200]]},
      "attach":[
        {"actor":"hero_a","bone":"right_hand","start":0,"end":0.95,"offset":[0,0,0]},
        {"actor":"hero_b","bone":"left_hand","start":1.0,"end":2.002,"offset":[12,0,0]}
      ]},
    {"id":"key","kind":"light","transform":{"keys":[[0,0,0,300],[2,0,0,700]]},
      "light":{"type":"spot","color":[255,200,100],"intensity":1,"intensity_keys":[[0,1],[2,3]],"cone":30,"shadows":false}},
    {"id":"cam_a","kind":"camera","start":0,"end":0.95,
      "transform":{"keys":[[0,-100,0,100],[2.002,-100,0,300]]},
      "camera":{"fov":35,"follow":{"actor":"hero_a","bone":"head","offset":[0,0,150],"target_offset":[0,0,0],"aim":true}}},
    {"id":"cam_b","kind":"camera","start":1.0,"end":2.002,"transform":{"position":[1000,200,300],"rotation":[0,0,30]},"camera":{"fov":50}}
  ],
  "markers":[{"name":"handoff","time":1.0}]
}
```

- 对象字段严格校验：`actor` 支持 `rig`（`rigs` 下标，默认 0）及 `strips/tracks/shapes/ik`；`prop` 支持 `transform` 和 `attach`；`camera` 支持 `transform` 与 `camera`；`light` 支持 `transform` 与 `light`。所有对象可设 `start`/`end`（整帧秒数，含端点），重复 id、越界 `rig`、未知骨骼、未知字段和重叠相机窗口拒绝。
- **活动对象切换**：`take.select(id) -> bool` 只改 `active_index`；`active_id()`/`active_kind()` 读取当前对象。`take.pose_worlds(id, frame)` 对角色独立采样；`take.transform_at(id, frame)` 返回道具/灯光/相机或角色的局部变换；`take.light_at(id, frame)` 返回带强度曲线、颜色、锥角和阴影开关的 `LightState`。切换活动对象不会修改任何其他对象的姿态或变换。
- **相机绑定与切镜**：`camera` 的 `transform` 是关键帧位移/欧拉角（`keys` 行 `[time,x,y,z]` 或 `[time,x,y,z,rx,ry,rz]`，`curve` 支持 `linear/smooth/step`）。`follow` 把相机绑定到角色对象及骨骼：`position = bone_world * (follow.offset + transform.position)`，`aim:true` 时目标为 `bone_world * follow.target_offset` 并给出前向；`aim:false` 时用关键帧旋转方向。多个相机对象按各自 `start..end` 窗口自动切镜（帧 N 起切到新相机），`take.camera_at(frame)` 返回 `CameraState { id, frame, time, position, rotation, target, forward, fov, near, far, roll, follow_actor, follow_bone, aimed }`；`take.select_camera(id)` 可手工钉住/用 `""` 解除。
- **逐帧预览 API**：`take.preview(frame)` / `take.preview_text(frame)` 返回 `vbuilder.timeline-preview/1`，含活动对象、所有对象（角色逐骨骼世界头位置或变换/灯光状态）、当前相机、该帧事件名列表；`take.markers_text()`/`take.events_text()` 输出有理帧事件（与 `timeline.events` 同结构）。
- **道具挂点交接**：`attach` 段按顺序不重叠，`offset` 为角色骨骼局部坐标偏移；`take.transform_at(prop, frame)` 在段内按 `bone_world * (offset + transform.position)` 放置道具。`take.handoff_report(prop, switchFrame, tolerance)` 返回 `vbuilder.prop-handoff/1`：比较 `switchFrame-1` 与 `switchFrame` 的位置跳变、给出 `from_actor`/`to_actor`/`switched`/`continuous`/`jump`；两角色骨骼在交接帧对齐（或 offset 显式补偿）时 `jump≤tolerance`，否则报告未连续，供测试/工具阻断。
- 旧 `TimelineCli` 的 `timeline check/sample` 只编译顶层单角色轨道，不识别仅含 `objects` 的多对象文档；多对象检查/采样/预览请用 `compile_multi`/`MultiTake` API。与 Film 的分工：Film 的 `shot.camera` 仍按镜头内帧号逐路采样关键帧（推拉/摇移/切镜），Timeline 的相机对象负责项目 Take 的角色跟随与预览；二者共享有理帧率与首帧确认流程（`film.frame` 首帧收据 + `FilmFrame.preview_ok`）。[原生测试](../tests/timeline_multiobject_retarget.test.wang) 验证多角色/道具/相机/灯光独立采样、切镜同帧事件、双角色道具交接以及带关键帧相机的短 Film 首帧确认门槛。

### 形态、驱动与局部修正

绑定文件中的[形态键](morph.md)按部件名和目标名引用。时间轴可带
`"shapes":[{"part":"bar","name":"flex","keys":[[0,0],[12,1],[24,0]]}]`；
这里的时间是**帧号**。无骨骼轨时也可单独播放形态轨。`timeline check`
报告 `shape_targets` 和 `shape_tracks`，`timeline sample` 的 `shapes` 返回骨骼
驱动增益和最终权重。可用 `agent apply` 的 `shape.key`、`shape.erase`
和 `shape.correct` 编辑，GLB 输出采样权重，BVH 仅保存骨骼运动。

### 事件与引擎边界

`markers` 中每项为 `name` 和 `time`，按时间非递减排列，可同帧多个。`--events` 输出 `vbuilder.events/1`，含 `clip`、`fps`、`duration`、`loop`、`markers`（额外写入 `frame`）。这些是供游戏读取的独立元数据，不会自动执行事件，也不要求引擎保留 glTF 扩展。

[编译器](../src/Timeline.wang) 为每个关节每帧生成一个关键点。[原生测试](../tests/timeline.test.wang) 读回 24 fps 第 7 帧单帧脉冲的 GLB 并核对顶点位移。姿势编辑采用欧拉角，glTF 写出四元数；子帧插值可能有差异。可选[双骨 IK](ik.md) 支持脚锁和手部触达；不包含任意约束栈、碰撞解算、布料或任意 DCC 曲线导入。材质、光照和 GPU 输出仍需在目标引擎中验收。

## Track editing through agent apply

Use integer frames and an existing timeline. `tracks` is a nonempty array of unique authored track IDs, not a bone mask. These edits preserve unselected tracks. To edit the output of live strips and IK as keys, first create a separate flattened revision.

- `anim.retime`: `start,end` inclusive; optional `offset` (frames), positive `scale`, `copy:true`. The output frame is start + offset + round((input − start) × scale). Out-of-range keys, empty source selections and collisions fail the entire plan. Markers do not move with a selection.
- `anim.interpolation`: `curve` = `step`, `linear`, `smooth` or `cubic`. Cubic uses automatic frame-aware Hermite slopes and can overshoot. Step holds until the next keyed sample. These are authoring curves; the compiled clip is sampled on the integer grid.
- `anim.unwrap` selects the nearest Euler representative on each axis. Omit it to keep deliberate long turns in the source. `anim.reduce` uses a nonnegative `tolerance` per component (degrees and author units) on linear tracks. Endpoints, markers and optional `protect:[frame,...]` are retained. This is not a bound on world-space joint error.
- For keyed XYZ flips, use `{"op":"anim.unwrap","tracks":["wrist"],"joint_xyz":true}`. This compares equivalent XYZ branches jointly, retaining original timestamps (including fractional frame rates), translations and keyed orientations. Interpolated motion can change. The default is still per-axis.
- `anim.mirror`: `axis` and explicit `pairs:[["left_hand","right_hand"]]`. Reflect local translations and rotations and exchange the chosen bone names. Leave the root track unselected to preserve travel.
- `anim.root_motion`: takes a parentless translated root track and `mode:"in_place"` (hold initial XY, keep Z), `"horizontal"` (hold initial Z, keep XY) or `"full"` (keep all translation). `MotionEdit.root_motion_report(doc,{track?})` returns verifiable curves `turn` (unwrapped root Z yaw from the first frame, degrees), `speed` (horizontal XY units/second per frame), `cumulative` (horizontal path distance), `displacement` (offset from start), plus `total_turn`, `max_speed`, `total_distance` and `net_displacement`. `root_motion_extract(doc,{track?,mode})` returns `{timeline,motion,report}` where `motion` (`vbuilder.root-motion/1`) stores baseline and original key TRS and `timeline` holds the converted track; `root_motion_reinject(doc,motion,{track?})` merges those keys back at the union of key frames and returns `{timeline,report,applied_keys}`. Keep the parent revision for the original path when only using the edit op.
- `anim.seam`: detects and repairs loop-seam pose and velocity discontinuities. Pose offsets close on the endpoints (`nearest` Euler wrap for rotations), then a zero-endpoint cubic correction reduces the mismatch between the first and last keyed segment velocities. Optional `contacts:[frame,...]` (or alias `preserve`) pins contact frames: missing contact frames are inserted with their original sampled pose and protected keys are not modified; pinning both endpoints with different poses is rejected. `velocity:false` closes only the pose. Track keys are rebuilt without changing unselected tracks; `MotionEdit.seam_report(doc,{tracks?,contacts?})` returns per-track `pose_gap`, `velocity_gap` and `has_discontinuity`. This is key-track repair rather than a full physics or foot-lock solver.
- `anim.window` takes `name,start,end`, not tracks. It inserts ordered `:start` and `:end` markers; these use ordinary marker export. `anim.strip_state` takes a zero-based `index` and booleans `muted`, `solo`, `locked`. A non-muted solo excludes non-solo strips. Explicitly unlock a strip before replacing or removing it.
- `agent context FILE --bone NAME --range 0,24` reports the sampled trajectory and speed. See [pose constraints](pose-constraints.md) for baking local constraints and IK into a new revision.

## Authored loop audit

```powershell
vbuilder-cli timeline loop-audit hero.vproject --parts '["body","coat"]' --position-m 0.001 --velocity-mps 0.01 --json
```

This read-only QA command measures a selected final skinned surface (1..32 explicit unique parts, default/max 100,000 selected vertices, at most 200,000 selected triangles). A normal looping compiled take aliases its last frame to the first frame; a simple playback comparison would therefore conceal an authored closing-key mismatch. The audit instead compiles a detached in-memory copy of the same authored `vbuilder.timeline/1` with `loop=false` and the same rig. It neither changes the project nor changes normal playback. It samples exact authored phases `0,1/N,(N-1)/N,1`, where N is the frame-interval count, at the exact rational FPS, and reports the worst selected vertex for endpoint distance in metres and the norm of the outgoing-minus-incoming one-frame finite-difference velocity in m/s. Both explicit inclusive thresholds are required. `ok` means measurement succeeded; `passed` means both thresholds were met, and a quality failure remains a successful structured measurement. The additional detached compile is limited to 131,072 joint samples. Currently only bound loops with at least two intervals, self-contained skeleton keys, and no external strips, IK, multi-object/camera graph, morph targets or discrete equipment/costume events are admitted. Deliberate root travel remains a world-space seam gap. These are sampled finite differences, not a continuous derivative, physics/collision, automatic loop repair, renderer or GPU qualification. No user data is written.

### Focused macOS arm64 witness (2027-01-01)

```powershell
pwsh -NoProfile -File ./scripts/test-loop-audit.ps1 -Binary ./build/bin/vbuilder-cli -StockSourceWang (./scripts/resolve-wang.ps1)
```

Actual official Wang 1.1.0, unchanged locked dependencies: strict ownership 11,159 functions / 557 modules, zero diagnostics, one CWANG=1 hosted native build (plugins off, 26,732,888 bytes, SHA-256 `2a6f79fc2c67719d92f75d53bc3f2fbbad739b6b610142c3c465b540155e2e17`). Twelve targeted hosted CLI checks passed. In a tiny rigid skinned box fixture, ordinary playback at the end equalled the start but the detached authored evaluation found a 0.01 m position gap with matched finite differences, and a separate position-closed loop had a 0.02 m/s finite-difference velocity jump. A stationary loop passed both thresholds. Actual selected surface was eight vertices / 32 samples; limit, missing/duplicate part and non-loop refusals, read-only snapshots and registry effect passed. The independent CWANG=0 source query reproduced the authored gap and read-only fixture (2/2); the fixture itself used hosted native creation. No full stock-native application, Windows, broader animated graph, rendering, derivative, GPU or release claim. No old suites were replayed; the owned fixture was removed.
