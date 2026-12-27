# 通用自动打键（Auto-Key）

`src/AutoKey.wang` 是独立的纯 Wang 自动打键引擎：比较同一帧的前后状态快照，只把发生变化的通道写成关键帧记录，并把记录确定性地合并进时间轴风格的轨道集。它不依赖 GUI、Python 或外部 DCC，也不修改原有关节/形态键时间轴实现；任何对象、控制器和自定义属性都可用 JSON 行表示。

主要入口：

- `record(prev, next, frame, forced)`：比较上一状态与新状态，返回变化通道和强制通道的关键帧记录。
- `merge(tracks, keys)`：把关键帧记录合并到 `vbuilder.autokey.tracks/1` 轨道集，同帧同通道替换而不重复。
- `session()`：可撤销会话，保存上一快照、轨道集、清空与撤销快照。
- `empty_tracks()`、`validate_snapshot(snapshot)`：轨道集空文档与快照校验。

## 状态快照

快照是一个 JSON 数组，每行代表一个可动画对象。行的字段严格限定为 `id`、`kind`、`properties`，未知字段、重复的对象/种类行、未知种类和未知属性都会被拒绝。

```json
[
  {"id":"hips","kind":"bone","properties":{"rx":0,"ry":0,"rz":0,"tx":0,"ty":0,"tz":0}},
  {"id":"smile","kind":"shape","properties":{"weight":0.5}},
  {"id":"cube","kind":"object","properties":{"location":[1,2,3],"rotation":[0,0,0],"scale":[1,1,1]}},
  {"id":"skin","kind":"material","properties":{"metallic":0,"roughness":0.5,"color":[0.8,0.6,0.5]}},
  {"id":"ctrl.blink","kind":"controller","properties":{"amount":0,"look":[0,0,0]}},
  {"id":"face","kind":"custom","properties":{"brow":0.25,"tint":[1,0,0]}}
]
```

- `id`：非空标签，最多 256 字节，不能有首尾空白或控制字符；同一快照内 `(kind, id)` 唯一。
- `kind`：下列六种之一。
- `properties`：属性名到值的对象；值为有限数值或数值向量，绝对值不超过 `1e9`。

| `kind` | 允许的属性 | 值形态 |
|---|---|---|
| `bone` | `rx`、`ry`、`rz`（局部欧拉角，度）、`tx`、`ty`、`tz`（局部位移） | 标量 |
| `shape` | `weight`（形态键权重） | 标量 |
| `object` | `tx`、`ty`、`tz`、`rx`、`ry`、`rz`、`sx`、`sy`、`sz` | 标量 |
| `object` | `location`、`rotation`、`scale` | 3 元向量 |
| `material` | `metallic`、`roughness`、`opacity`、`emissive_strength` | 标量 |
| `material` | `color`、`emissive` | 3 元向量 |
| `controller` | 合法标识符（`[A-Za-z_][A-Za-z0-9_.]*`，不超过 64 字节，不以点结尾） | 标量或 1 至 4 元向量 |
| `custom` | 同上 | 标量或 1 至 4 元向量 |

同一通道在前后快照中必须保持相同值形态（标量与向量、向量长度都不能变），否则比较会报 `value shape changed between snapshots`；合并时已有轨道与新键形态不一致会报 `value shape mismatch`。

## 比较与打键 `record`

```wang
import "src/AutoKey.wang" as ak;

let report = ak.record(previous, next, 12, Json.Parse(r#"[]"#));
```

`frame` 是 `0..10000000` 的整数。函数先完整校验两个快照和强制列表，再按通道比较：

- 数值用精确相等比较：标量按数值比较，向量逐分量比较。
- 只有变化通道或强制通道才生成记录；新快照新增的通道视为变化；新快照中删除的通道不生成键。
- 未变化的普通通道不生成键；整帧没有变化且没有强制通道时 `no_change` 为 `true`、`keys` 为空。
- 记录按确定性顺序输出：种类顺序 `bone`、`shape`、`object`、`material`、`controller`、`custom`，再按 `id`、`property` 的 UTF-8 字节序排列，与快照行顺序无关。

`forced` 是强制键选择器数组（也可传 `null` 表示无强制）：

```json
[{"id":"hips","kind":"bone","property":"rx"}]
```

选择器必须只含 `id`、`kind`、`property`，并指向新快照中实际存在的已知通道；未知通道、缺失字段、未知字段、非法标识符都会拒绝。被强制的通道即使数值未变也会输出记录并带 `"forced":true`；变化且被强制的通道只输出一条记录。`forced` 计数包含所有强制键，`changed` 只统计数值实际变化的键。

返回报告：

```json
{
  "ok": true,
  "error": "",
  "frame": 12,
  "keys": [
    {"id":"hips","kind":"bone","property":"rx","frame":12,"value":15,"forced":false},
    {"id":"cube","kind":"object","property":"location","frame":12,"value":[1,2,4],"forced":false}
  ],
  "changed": 2,
  "forced": 0,
  "no_change": false
}
```

失败时返回 `ok:false` 和可读的 `error`，`keys` 为空，`no_change:false`。错误信息包含快照位置或 `forced[i]` 选择器位置以及具体原因（如 `unknown kind`、`unknown property for bone`、`malformed property name`、`unknown forced channel`）。

## 轨道集 `vbuilder.autokey.tracks/1`

```json
{
  "schema": "vbuilder.autokey.tracks/1",
  "tracks": [
    {
      "id": "hips",
      "kind": "bone",
      "property": "rx",
      "keys": [
        {"frame": 4, "value": 0, "forced": false},
        {"frame": 12, "value": 15, "forced": true}
      ]
    }
  ]
}
```

每轨对应一个通道 `(kind, id, property)`，`keys` 按 `frame` 严格递增，每条键含 `frame`、`value`、`forced`。轨道按种类顺序、`id`、`property` 字节序确定性排序。校验会拒绝未知 schema、未知字段、未知种类/属性、非法 id、空键数组、重复轨道、非递增帧、错误值类型和同轨内不一致的值形态。

## 合并 `merge(tracks, keys)`

`keys` 可直接传 `record(...)` 的报告对象（读取其 `keys` 数组），也可传关键帧记录数组。合并规则：

- 同一通道同一帧已存在键时，替换其值，保留原 `forced` 或新 `forced`（逻辑或），不产生重复帧。
- 新帧按键帧号升序插入；缺少的通道自动建立新轨道。
- 轨道集和每条记录的字段、值形态、属性合法性都会校验；未知 schema/属性、重复轨道、非递增已有键、格式错误的新键都会被拒绝。
- 空 `keys` 数组合并是合法的空操作，同时输出规范化排序后的轨道集。

返回报告含 `ok`、`error`、`tracks`（合并后的完整轨道集）、`inserted`、`replaced`、`total`（合并后总键数）、`track_count`。失败时 `ok:false`、`error` 说明原因，`tracks` 为空轨道集。

```wang
let merged = ak.merge(ak.empty_tracks(), report);
let tracks = Json.Get(merged, "tracks");
```

## 可撤销会话 `session()`

`Session` 保存当前轨道集 `tracks`、上一快照 `prev`、是否已定基准 `primed`、错误 `error` 以及最多 64 步撤销栈。

| 方法 | 行为 |
|---|---|
| `prime(snapshot)` | 校验并设置基准快照，不生成键，返回错误字符串（成功为 `""`）。 |
| `record(next, frame, forced)` | 与 `prev` 比较并生成/合并键，成功后更新 `prev` 并压入撤销快照；无变化帧不压入撤销栈。返回 `record` 报告并附加 `tracks`、`inserted`、`replaced`。 |
| `clear()` | 压入撤销快照后清空轨道集，保留 `prev` 基准；无可清空内容时不压栈。返回 `cleared_tracks`、`cleared_keys`、`tracks`、`undo_depth`。 |
| `undo()` | 弹出上一快照，恢复当时的 `tracks`、`prev` 和 `primed`；空栈返回 `ok:false`、`error:"nothing to undo"`。 |
| `can_undo()` / `undo_depth()` | 查询撤销栈状态。 |
| `reset()` | 清空轨道集、`prev`、撤销栈与错误状态。 |

示例：

```wang
let s = ak.session();
Assert(s.prime(base) == "");
Assert(Json.AsBool(Json.Get(s.record(next, 10, Json.Parse(r#"[]"#)), "ok")));
let c = s.clear();          // 清空轨道，保留基准快照
let u = s.undo();           // 恢复 clear 前的轨道集与上一快照
```

## 测试

`tests/auto_key.test.wang` 覆盖：仅变化通道打键与行序无关、静止帧不产生键、强制键、标量/向量属性、同帧替换与确定性合并、会话清空/撤销恢复快照，以及未知或格式错误的通道/轨道/强制选择器拒绝。

```powershell
& ./build/wang-toolchain/release/wang.exe check src/AutoKey.wang
& ./build/wang-toolchain/release/wang.exe test tests/auto_key.test.wang --native
```

## 命令行用法（CLI）

`vbuilder-cli anim autokey PREV.json NEXT.json --frame N [--forced JSON] [--tracks FILE] [--json]`

- `PREV.json` / `NEXT.json`：两个状态快照 JSON 数组（格式见上文与 `validate_snapshot`）。
- `--frame N`：必填，整数帧号 `0..10000000`；非整数为 `E_USAGE`，越界为 `E_INPUT`。
- `--forced JSON`：可选强制键选择器数组，可直接传内联 JSON（如 `'[{"id":"hips","kind":"bone","property":"ry"}]'`），也可传已有 JSON 文件路径；省略时为 `[]`。也支持 `--forced=...`。
- `--tracks FILE`：可选，读取已有 `vbuilder.autokey.tracks/1` 轨道集作为合并基准（只读，不覆盖该文件）。省略时以 `empty_tracks()` 为基准合并，因此输出仍带完整 `tracks`。也支持 `--tracks=...`。
- 流程：`record(prev, next, frame, forced)` → `merge(baseTracks, report)`；任何快照、强制选择器、帧或轨道文件非法均返回 `E_INPUT`（退出码 1）；文件不可读返回 `E_READ`；缺少位置参数/`--frame`/未知旗标返回 `E_USAGE`（退出码 2）。
- `--json` 成功输出 `vbuilder.autokey/1`：`{schema,ok:true,code:"",errors:[],frame,keys,changed,forced,no_change,tracks,inserted,replaced,total,track_count,merged}`。`keys` 为 `record` 生成的关键帧记录；`tracks` 为合并后的完整轨道集文档；`merged` 表示是否传入了 `--tracks`。
- 带 `--json` 的错误输出 `vbuilder.report/1` 对象（`ok:false`、`code`、`errors`、`error:{code,message,hint}`）；非 `--json` 写 stderr，退出码同上。

```powershell
$vb = "./build/bin/vbuilder-cli"
& $vb anim autokey build/prev.json build/next.json --frame 12 --json
& $vb anim autokey build/prev.json build/next.json --frame 12 --forced '[{"id":"hips","kind":"bone","property":"ry"}]' --tracks build/tracks.json --json
```
