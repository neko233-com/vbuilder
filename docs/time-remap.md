# 局部非线性时间重映射（TimeRemap，M10）

`TimeRemap` 是独立的纯 Wang 数据模块（`src/TimeRemap.wang`），在片段/动作条（clip/take）的速度参数之外，提供按帧绘制的局部时间曲线：把“输出帧”映射到“源时间”，再重采样关键帧通道与标记。它不读写文件、不依赖全局状态，所有函数都接收并返回 JSON，且不会修改输入。典型用途是只放慢攻击接触段（contact），同时保持前后区间严格为恒等映射与精确端点。

## 时间曲线文档（`vbuilder.time-remap/1`）

```json
{
  "schema": "vbuilder.time-remap/1",
  "fps": 30,
  "frames": 120,
  "duration": 4.0,
  "points": [
    {"frame": 0,   "source": 0.0, "interp": "linear"},
    {"frame": 30,  "source": 1.0, "interp": "linear"},
    {"frame": 60,  "source": 1.5, "interp": "linear"},
    {"frame": 90,  "source": 3.0, "interp": "linear"},
    {"frame": 120, "source": 4.0, "interp": "linear"}
  ]
}
```

- `schema`：固定为 `vbuilder.time-remap/1`，必填。
- `fps`：整数（`30`）、有理数组（`[30000,1001]`）或对象（`{"num":30000,"den":1001}`），必须为正。
- `frames` / `duration`：至少提供一个。`frames` 是整数输出帧跨度（1..100000）；`duration` 秒数必须精确覆盖整数帧。两者同时出现时必须一致；`duration = frames * den / num`。
- `points`：2..10000 个控制点，字段仅允许 `frame`、`source`、`interp`：
  - `frame`：输出帧整数，必须在 `0..frames` 内且严格递增（**输出帧唯一**）；重复或倒退会被拒绝。
  - `source`：源时间（秒），必须在 `0..duration` 内且**单调非递减**（允许相等形成冻结/平台）；倒退会被拒绝。
  - `interp`：控制“从本点到下一点”的插值，默认 `linear`，可选：
    - `linear`：线性插值；
    - `smooth`：smoothstep `w*w*(3-2w)`，起点和终点切线为零；
    - `step`：保持本点源时间，直到下一个控制帧才跳到下一点源时间。
- 端点必须精确：首点必须是 `frame:0, source:0`，末点必须是 `frame:frames, source:duration`。解析时对浮点误差使用小容差并把端点钳到精确值，从而保证采样与重映射端点精确。
- 上面的例子在 0..30 帧为恒等映射（1x），30..60 帧为 0.5x 慢动作接触段，60..90 帧以 1.5x 追回，90..120 帧恢复恒等映射；端点仍精确落在 4 秒。

## API

导入：`import "TimeRemap.wang" as Tr;`

### 校验与帧率

| 函数 | 说明 |
|---|---|
| `validate_curve(doc) -> string` | 合法返回 `""`，否则返回第一条确定性错误（`validate` 为同义别名）。 |
| `fps_info(v) -> json` | 解析整数/有理 `fps`，返回 `{ok,error,num,den,fps}`；非法类型、非正数、非整数小数（如 `29.97`，应写成 `[30000,1001]`）返回 `ok:false`。 |
| `curve_fps(doc) -> json` | 读取曲线文档的 `fps` 并交给 `fps_info`。 |
| `frame_to_time(frame, fps_num, fps_den) -> float64` | 帧转秒：`frame * den / num`。 |
| `time_to_frame(t, fps_num, fps_den) -> float64` | 秒转帧：`t * num / den`。 |
| `identity_curve(fps, frames) -> json` | 生成 `0..frames` 全区间恒等曲线文档。 |

### 采样与反查

| 函数 | 说明 |
|---|---|
| `sample_source_time(curve, frame) -> float64` | 采样输出帧对应的源时间（秒）；区间外钳到 0/duration，控制帧返回精确源时间（`sample` 别名）。 |
| `sample_source_frame(curve, frame) -> float64` | 同上但返回源帧号。 |
| `sample_all(curve) -> json` | 输出全部 `0..frames` 的确定性采样表：`{ok,error,fps,fps_num,fps_den,frames,duration,max_error,samples:[{frame,source,source_frame}]}`。 |
| `output_frame_for_source(curve, source_time) -> int32` | 反查源时间首次到达的输出整数帧；越界或曲线非法返回 `-1`。0 映射到 0，duration 映射到末帧。平台/step 段取最早到达帧，因此一个源时间只对应一个输出帧。 |

### 重映射时间轴 JSON

`apply_timeline(doc, curve) -> json` 作用于 `vbuilder.timeline/1` 文档（片段/take）：

- 校验时间轴 schema、`fps`（整数或有理，必须与曲线帧率相等）、`duration`（必须与曲线一致）与 `tracks`/`markers` 形状。
- 对每个 `tracks[i]` 的 `keys`（行格式 `[time秒, v1, v2, ...]`，等宽、时间严格递增且在片段时长内）按**每个输出帧**重采样：输出帧 `f` 的键时间为 `f/fps`，值为原通道在 `sample_source_time(curve,f)` 处的插值。原 track 对象上的 `id`、`bone`、`mode`、`curve` 等字段保留；通道插值支持 `linear`（默认）、`smooth`、`step`、`cubic`（与时间轴 Hermite 语义一致）。曲线为恒等时，各帧值与原通道一致，端点值精确不变。
- 每个 `markers[i]`（字段仅 `name`/`time`，源时间在 0..duration）只重映射一次：用 `output_frame_for_source` 得到输出帧，再写回 `time = frame/fps`。平台或 step 段不会复制标记；多个标记仍一一保留为多个输出标记。
- 其他字段（`strips`、`ik`、`shapes`、`name`、`loop` 等）原样保留；本模块不重写作者条 `strips`，请对烘焙/采样后的 `tracks` 使用它。
- 返回报告：

```json
{
  "ok": true,
  "error": "",
  "timeline": { "...": "重映射后的时间轴" },
  "max_error": 0.0,
  "frames": 120,
  "duration": 4.0,
  "tracks": 1,
  "markers": [
    {"index": 1, "name": "contact", "source_time": 1.4, "source_frame": 14.0, "frame": 18, "time": 1.8}
  ],
  "marker_frames": [5, 18, 30, 40],
  "marker_max_error": 0.0
}
```

- `max_error`：控制点/端点采样源时间与声明源时间的最大绝对误差（秒），验证精确映射与精确端点。
- `markers`：每个输入标记的详细重映射记录（数量与输入标记一致）；`marker_frames`：只含输出帧号的数组。
- `marker_max_error`：标记落到整数输出帧后 `|sample_source_time(frame) - source_time|` 的最大残差（秒）。

### 重映射关键帧通道数组

`apply_channels(channels, curve) -> json` 接收 1..4096 个键控通道组成的 JSON 数组：

- 每个元素可以是与时间轴 `tracks[i]` 相同形状的对象（`{"id":..., "curve":"linear|smooth|step|cubic", "keys":[[time秒, v1, ...], ...]}`），也支持直接给出键数组 `[[time秒, v1, ...], ...]`；对象其他字段保留。
- 每个输出帧重采样并生成等宽行，首列写输出时间 `f/fps`；几何与端点保持规则同上。
- 返回 `{ok,error,channels,channel_count,frames,duration,max_error}`。

## 限制与确定性

- 所有输入边界有上限：控制点 10000、输出帧 100000、通道 4096、每通道键 200000、标记 100000。
- 输出 JSON 字段插入顺序固定、重采样帧网格固定、错误取首个确定性错误；相同输入重复调用得到完全相同的 JSON 字符串，输入文档不被修改。
- 本模块仅做纯数据重映射，不改变骨架、网格、片段条或文件；标记重映射到整数输出帧，非整帧标记可能产生 `marker_max_error` 残差。

## 测试

`tests/time_remap.test.wang` 覆盖：

- 恒等曲线在整个恒等区间逐帧精确、端点精确，时间轴标记/轨道不变；
- 局部慢动作段（前/段内/后及恒等区间）达到预期源时间，时间轴轨道值与标记帧正确；
- 平台/step 段上标记只重映射一次，不重复生成；
- `smooth` 与 `step`/线性插值差异及 step 精确跳变；
- 整数/有理 fps 辅助与有理帧率时间轴重映射；
- 键控通道数组重采样、元数据保留与原始键数组形式；
- 畸形、越界、重复输出帧、非单调源时间、非法插值、未知字段及畸形时间轴/通道拒绝；
- 输出确定性、重复调用字符串一致、输入不被修改。

## 命令行用法（CLI）

`vbuilder-cli anim remap CLIP.json CURVE.json [--apply] [--json]`

- `CLIP.json`：`vbuilder.timeline/1` 时间轴文档（`fps` 与 `duration` 必须与曲线一致）；`CURVE.json`：`vbuilder.time-remap/1` 时间曲线。
- 先用 `validate_curve(curve)` 校验曲线：格式错误、重复/倒退输出帧、非单调源时间（`source` 递减）、非法插值或端点不符均返回 `E_INPUT`。随后用 `apply_timeline(clip, curve)` 校验时间轴兼容性（schema、帧率、时长、轨道/标记）。
- 默认（不带 `--apply`）只做校验与曲线采样报告，`--json` 输出 `vbuilder.remap/1`：`{schema,ok:true,code:"",errors:[],mode:"sample",applied:false,valid:true,fps,fps_num,fps_den,frames,duration,max_error,samples,track_count,marker_count}`；`samples` 来自 `sample_all(curve)`（每项含 `frame/source/source_frame`）。
- `--apply` 输出同一 schema，`mode:"apply"`、`applied:true`，并带 `apply_timeline` 的完整结果字段：`timeline`（重映射后的 `vbuilder.timeline/1` 文档）、`max_error`、`frames`、`duration`、`tracks`（轨道数）、`markers`（逐标记重映射记录）、`marker_frames`、`marker_max_error`。结果直接写到 stdout，不写文件。
- 文件不存在/不可读返回 `E_READ`（退出码 1）；畸形 JSON、畸形/非单调曲线、不兼容时间轴返回 `E_INPUT`（退出码 1）；缺参数/未知旗标返回 `E_USAGE`（退出码 2）。带 `--json` 时错误输出 `vbuilder.report/1` 对象（`ok:false`、`code`、`errors`、`error:{code,message,hint}`）；非 `--json` 写 stderr。

```powershell
$vb = "./build/bin/vbuilder-cli"
& $vb anim remap build/clip.timeline.json build/curve.json --json
& $vb anim remap build/clip.timeline.json build/curve.json --apply --json
```
