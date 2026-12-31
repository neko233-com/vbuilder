# 通用表情控制器（Face Controllers）

`src/FaceControllers.wang` 是一个独立的纯数据模块：它把**与角色无关的抽象表情通道**映射到**具体角色的局部骨骼姿势**和**形态目标权重**。模块不依赖 `Rig`、`Morph` 或 `Timeline` 的运行时对象，只使用 `EditJson` 的严格 JSON 读取规则；它输出的形态轨道和骨骼轨道可以直接合并进 `vbuilder.timeline/1`，形态目标与 `vbuilder.binding/1` 中的 `(part,name)` 形态键一一对应。

## 抽象通道与预设

通道只有两种定义域：`0..1` 或 `-1..1`。输入值在求值前会先钳制到通道定义域；缺失的通道使用默认值 0。

| 通道 | 预设分组 | 范围 | 默认值 | 含义 |
|---|---|---|---|---|
| `blink` | `blink` | 0..1 | 0 | 眨眼（0 睁开，1 闭合） |
| `gaze_x` | `gaze` | -1..1 | 0 | 眼球水平转动（正为角色右侧/自定义方向） |
| `gaze_y` | `gaze` | -1..1 | 0 | 眼球垂直转动（正为上/自定义方向） |
| `brow` | `brow` | -1..1 | 0 | 眉毛（正为抬起，负为压低） |
| `jaw` | `jaw` | 0..1 | 0 | 下颌张开 |
| `mouth_smile` | `mouth` | -1..1 | 0 | 嘴部微笑/下撇（正为微笑，负为下撇） |
| `mouth_wide` | `mouth` | 0..1 | 0 | 嘴角横向拉开 |
| `mouth_pucker` | `mouth` | 0..1 | 0 | 嘴唇收拢/噘嘴 |

- `presets()` 返回预设列表：`blink`、`gaze`（含 `gaze_x`/`gaze_y`）、`brow`、`jaw`、`mouth`（含三个嘴部通道）以及覆盖全部通道的 `all`。
- `preset(name)` 返回 `{schema,ok,error,name,channels}`，其中每个通道项包含 `name`、`group`、`min`、`max`、`default`。
- 预设只描述抽象通道、范围和分组，**不包含任何具体角色名、骨骼名或形态目标名**；换角色只需要替换绑定 JSON。

## 每角色绑定 JSON（`vbuilder.face-binding/1`）

绑定把某个角色/骨架的骨骼轨道和形态目标挂到抽象通道上：

```json
{
  "schema": "vbuilder.face-binding/1",
  "character": "optional-character-label",
  "channels": {
    "blink": {
      "bones": [
        {"bone": "eyelid_upper_L", "rotation": [-20, 0, 0], "translation": [0, 0, -0.5]},
        {"bone": "eyelid_lower_L", "rotation": [10, 0, 0], "sign": -1, "range": [0, 1]}
      ],
      "shapes": [
        {"part": "face", "name": "blink_L", "weight": 1.0, "range": [0, 1]}
      ]
    },
    "gaze_x": {
      "bones": [
        {"bone": "eye_L", "rotation": [0, 0, 18]},
        {"bone": "eye_R", "rotation": [0, 0, 18]}
      ],
      "shapes": [
        {"part": "face", "name": "gaze_left", "weight": 1.0, "sign": -1, "range": [-1, 0]},
        {"part": "face", "name": "gaze_right", "weight": 1.0, "range": [0, 1]}
      ]
    }
  },
  "weight_range": [0, 1],
  "rotation_range": [-180, 180],
  "translation_range": [-100, 100]
}
```

### 字段与校验规则

- 顶层只允许 `schema`、`character`、`channels`、`weight_range`、`rotation_range`、`translation_range`，未知字段一律拒绝。
- `channels` 的键必须是上表中的已知通道；不允许空绑定或空通道体。一个通道至少有一条骨骼轨道或形态轨道。
- 骨骼轨道字段：`bone`（必填非空名称）、`rotation` / `translation`（可选三轴数值数组，两者至少提供一个）、`sign`（可选，只能是 `1` 或 `-1`，默认 1）、`range`（可选 `[lo,hi]`，要求 `lo < hi` 且位于该通道定义域内）。`rotation` 是角度增量，`translation` 是局部平移增量。
- 形态轨道字段：`part`、`name`（均必填，对应形态目标身份 `(part,name)`）、`weight`（可选数值，默认 1，可为负）、`sign`（可选 ±1）、`range`（同上）。
- **同一通道内**重复的骨骼名或重复的 `(part,name)` 形态目标会被拒绝（同一根骨骼不能在同一通道里拆成两条轨道分别写旋转/平移，应合并为一条）。**跨通道**允许指向同一骨骼或同一形态目标，求值时按通道顺序求和——这是注视 x/y 共转眼球、下颌与嘴型叠加到同一形态的基础。
- `weight_range` 默认 `[0,1]`，且必须位于 `-4..4` 内，以兼容 `Morph.wang` / `Timeline.wang` 的形态权重范围；`rotation_range`、`translation_range` 可选，若提供必须是有序的数对，用于最终输出的逐分量钳制。
- `validate(binding)` 成功返回空字符串，失败返回第一个确定性错误。
- `validate_targets(binding, bones, shapes)` 在 `validate` 之外还检查可用骨骼名列表与可用形态标识列表（字符串格式为 `"part/name"`）：可用列表自身重复、或绑定引用了列表中不存在的骨骼/形态都会返回错误（`missing bone:` / `missing shape:` / `duplicate available bone:` / `duplicate available shape:`）。

## 求值与合成

`evaluate(binding, values)` 的输入 `values` 是 `{通道名: 数值}` 对象（未知通道或非数值会被拒绝，缺失通道取 0），输出：

```json
{
  "ok": true,
  "error": "",
  "channels": {"blink": 0.5, "gaze_x": 0.0, "..." : 0.0},
  "bones": [
    {"bone": "eyelid_upper_L", "rotation": [-10, 0, 0], "translation": [0, 0, -0.25]}
  ],
  "shapes": [
    {"part": "face", "name": "blink_L", "weight": 0.5}
  ]
}
```

合成规则完全确定：

1. 每个通道输入先钳制到自身定义域（例如 `blink=9` 视为 1，`gaze_x=-4` 视为 -1）。
2. 每条轨道先算激活量：`a = sign * clamp(v, range_lo, range_hi)`；没有 `range` 时 `a = sign * v`。`range` 是通道值的有效夹取范围，不是重新归一化。例如双极通道的负半轴形态目标可写成 `range:[-1,0]` 加 `sign:-1`，使通道为负时权重为正、为正时权重为 0。
3. 对骨骼：把同一根骨骼上所有通道的贡献相加：`rotation += rotation_vec * a`、`translation += translation_vec * a`。贡献按固定通道顺序（`blink, gaze_x, gaze_y, brow, jaw, mouth_smile, mouth_wide, mouth_pucker`）累加，再按轨道声明顺序累加，因此结果与输入对象键顺序无关。
4. 对形态：`weight_sum += weight * a`，随后钳制到 `weight_range`（默认 `[0,1]`）。
5. 若绑定提供了 `rotation_range` 或 `translation_range`，骨骼最终姿势逐分量钳制到对应范围。
6. 输出始终包含绑定中引用到的全部骨骼与形态（即使当前权重为 0），顺序按第一次出现的固定通道/轨道顺序排列；`channels` 始终按通道表顺序包含全部 8 个钳制后的通道值。失败时返回 `ok:false`、`error` 以及空的 `channels/bones/shapes`。

## 控制器存档与恢复（`vbuilder.face-controller/1`）

`serialize(presetName, binding, keys)` 返回 `{ok,error,document}`。成功时 `document` 为规范化后的存档：

```json
{
  "schema": "vbuilder.face-controller/1",
  "preset": "all",
  "channels": ["blink", "gaze_x", "gaze_y", "brow", "jaw", "mouth_smile", "mouth_wide", "mouth_pucker"],
  "binding": { "schema": "vbuilder.face-binding/1", "channels": {}, "weight_range": [0, 1] },
  "keys": [
    {"frame": 0, "values": {"blink": 0.0, "...": 0.0}},
    {"frame": 12, "values": {"blink": 1.0, "...": 0.0}}
  ]
}
```

- 预设名必须存在；绑定中出现的通道必须属于该预设（允许只绑定预设的一部分通道）。
- `keys` 是 1..10000 个关键帧对象，只允许 `frame`、`values` 两个字段；`frame` 必须是 `0..1000000` 内严格递增的整数；`values` 的通道必须属于该预设且为数值。
- 序列化会按预设的通道顺序补齐缺失通道默认值、钳制越界输入，并规范化绑定字段（补全默认 `sign`/`weight`/`weight_range`）。
- `restore(doc)` 校验 schema、预设、通道列表是否与预设一致、绑定和关键帧，返回 `{ok,error,preset,channels,binding,keys}`；返回的 `binding`/`keys` 已规范化，再次调用 `serialize` 会得到与存档逐字节一致的文档。

## 时间轴就绪关键帧

`timeline_keys(binding, keys)` 按与 `serialize` 相同的 `keys` 格式逐帧调用 `evaluate`，返回 `{ok,error,shapes,tracks}`：

- `shapes` 行兼容 `Morph.wang` 的形态轨道与 `Timeline.wang` 的 `shapes` 数组：
  `{"part":"face","name":"blink_L","curve":"linear","keys":[[frame,weight],...]}`。
- `tracks` 行使用控制器帧号。写入 `Timeline.wang` 的 `tracks` 数组时，将首列除以帧率换为秒。`LipSync.merge_timeline` 自动完成这一步。下方为转换前的控制器数据。
  `{"id":"fc_0","bone":"eye_L","mode":"add","curve":"linear","keys":[[frame,rx,ry,rz,tx,ty,tz],...]}`。
- `id` 为互不重复的 `fc_0`、`fc_1`……（满足时间轴 1..48 字符安全标识）；骨骼键始终为 7 列（帧 + 局部旋转 XYZ + 局部平移 XYZ），模式使用 `add`，表示在已有基础动画之上叠加控制器产生的局部姿势增量。
- 关键帧帧号严格递增；形态权重已被 `weight_range`（限制在 `-4..4`）钳制，可直接被形态权重曲线读取。关键帧之间由时间轴按 `linear` 插值；模块只在给定关键帧上求值，若需要保留通道曲线在关键帧之间的非线性关系，应增加采样帧。
- 把 `shapes` 与 `tracks` 合并进 `vbuilder.timeline/1` 文档即可被现有时间轴读取；形态目标需要已在绑定/骨架的形态库中定义，骨骼名需要存在于目标骨架中。

## 公开接口

| 函数 | 说明 |
|---|---|
| `schema()` / `controller_schema()` | 返回 `vbuilder.face-binding/1` / `vbuilder.face-controller/1` |
| `channels()` / `channel_names()` | 通道定义数组 / 通道名数组 |
| `presets()` / `preset(name)` | 预设列表 / 单个预设（含通道定义） |
| `validate(binding)` | 校验绑定结构与重复项，返回空串或错误 |
| `validate_targets(binding, bones, shapes)` | 额外校验可用骨骼与 `part/name` 形态目标 |
| `evaluate(binding, values)` | 计算通道钳制值、骨骼局部 `rotation/translation` 与形态 `weight` |
| `serialize(preset, binding, keys)` | 序列化并规范化控制器存档 |
| `restore(doc)` | 校验并恢复控制器存档 |
| `timeline_keys(binding, keys)` | 生成可合并进 `vbuilder.timeline/1` 的形态/骨骼关键帧行 |

## 示例：眨眼、注视与时间轴输出

```json
{"blink": 0.5, "gaze_x": 0.5, "gaze_y": -0.5}
```

在该绑定下会同时得到眼睑骨骼的旋转/平移、眼球骨骼上 `gaze_x` 与 `gaze_y` 叠加后的局部旋转，以及眼睑闭合形态 0.5、向右注视形态 0.5、向下注视形态 0.5；同一形态被多个通道驱动时按固定通道顺序求和后再钳制到 `weight_range`。

## 命令行用法（CLI）

`vbuilder-cli anim face-presets [--json]`

- 列出 `FaceControllers.presets()` 与 `FaceControllers.channels()`。
- `--json` 输出单行 JSON：`{"schema":"vbuilder.face-presets/1","ok":true,"code":"","errors":[],"presets":[...],"channels":[...]}`。`presets` 每项含 `name` 和 `channels`（通道名数组）；`channels` 每项含 `name`、`group`、`min`、`max`、`default`。
- 非 `--json` 输出可读文本列表。

`vbuilder-cli anim face-eval BINDING.json VALUES.json [--json]`

- 读取绑定 JSON 和通道值 JSON，调用 `evaluate(binding, values)`。绑定结构、未知通道、非数值等由模块校验；可用目标（骨骼/形态）校验仍使用 `validate_targets` API。
- `--json` 成功输出：`{"schema":"vbuilder.face-eval/1","ok":true,"code":"","errors":[],"channels":{...},"bones":[...],"shapes":[...]}`，三个结果字段与 `evaluate` 返回一致。
- 拒绝格式错误：JSON 语法错误或绑定/值非法返回 `E_INPUT`（退出码 1）；文件不存在/不可读返回 `E_READ`（退出码 1）；缺少参数或未知旗标返回 `E_USAGE`（退出码 2）。带 `--json` 时错误输出 `vbuilder.report/1` 对象，含 `ok:false`、`code`、`errors` 及 `error:{code,message,hint}`；非 `--json` 写 stderr。

```powershell
$vb = "./build/bin/vbuilder-cli"
& $vb anim face-presets --json
& $vb anim face-eval build/face-binding.json build/face-values.json --json
```

## 口型时间表与跨角色复用

`src/LipSync.wang`（见 [Lip-sync timetable import](lipsync.md)）把
`vbuilder.lipsync/1` 的 viseme/phoneme 关键帧统一映射到本模块的抽象嘴部通道
（`jaw`、`mouth_wide`、`mouth_pucker`、`mouth_smile`），因此控制器名称与角色无关。
导入后的 `keys` 可直接交给 `timeline_keys(binding, keys)`，或通过
`to_timeline(doc, binding)` / `sync(doc, body, binding, offset)` 使用不同角色的
`vbuilder.face-binding/1` 绑定（各自映射到自身的骨骼名与 `(part,name)` 形态目标）
生成相同的通道曲线和各自角色的轨道；同一份口型时间表可在多个角色间复用而无需改
控制器名称。`sync` 还会按时间对齐并合并身体时间轴标记，详见
`docs/lipsync.md`。
