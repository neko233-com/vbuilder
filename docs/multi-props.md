# 多选属性编辑（MultiProps / VB-094）

`src/MultiProps.wang` 是一个独立的纯 Wang 多选属性事务模型，全部输入输出均为 JSON，不读写文件、不依赖时钟、GUI、渲染器或 Python。它面向“同时选中多个物体/部件的属性面板”：

- 按选区报告属性值，对不一致的值显式标记 `mixed`，缺失属性按默认值解析。
- 用绝对赋值或相对增量修改选中的行；长度支持 `mm` / `cm` / `m`，角度支持 `deg` / `rad`，并支持以指定单位显示结果。
- 重置属性到默认值；从一个选区复制属性到另一个选区；一次事务里的多步操作按顺序作用在同一工作副本上，任何一步校验失败都整体回滚。
- 输出确定性的 `changed` / `unchanged` 回执；未知属性、错误类型、越界/溢出、重复 ID、混合来源复制等都会拒绝且不改变原状态。
- 状态、探测报告和事务报告都可安全经过 `Json.Stringify` → `Json.Parse` 往返。

## 公开 API

```wang
import "src/MultiProps.wang" as mp;
```

| 函数 | 说明 |
|---|---|
| `schema()` | 返回状态文档 schema 字符串 `vbuilder.multi-props/1`。 |
| `empty()` | 返回空状态文档 `{"schema":"vbuilder.multi-props/1","rows":[]}`。 |
| `validate(state)` | 校验状态文档；合法返回 `""`，否则返回带行号定位的错误字符串。 |
| `probe(state, selection, properties, units)` | 报告选中行的属性值、混合状态与显示单位。 |
| `apply(state, selection, ops)` | 在单个全有或全无事务中执行属性编辑并返回新状态与回执。 |

以上函数都不修改传入的 JSON（Wang 的 JSON 值按只读输入处理）；成功时 `apply` 在报告中返回规范化后的新状态，失败时返回与输入一致的原状态副本。

## 状态文档 `vbuilder.multi-props/1`

```json
{
  "schema": "vbuilder.multi-props/1",
  "rows": [
    {"id": "cube", "kind": "object", "properties": {"location": [0,0,0], "material": "steel"}},
    {"id": "sleeve", "kind": "part", "properties": {"location": [1,0,0], "length": 2.0, "segments": 24}}
  ]
}
```

- 顶层只允许 `schema` 与 `rows`；`rows` 最多 4096 行。
- 每行只允许 `id`、`kind`、`properties`。`id` 是全状态唯一的标签：非空、不超过 256 字节、无控制字符、无首尾空白（`EditJson.label`）；重复 ID 拒绝。
- `kind` 只能是 `object`（物体）或 `part`（部件）。
- `properties` 必须是对象，可以稀疏（只写部分属性）；未知属性、未知种类、类型错误或越界值都会被 `validate` 拒绝。
- 规范化输出（`apply` 成功后的 `state`）：行按 `id` 的 UTF-8 字节序排序；每行按属性目录顺序补齐全部允许属性（缺失属性写入默认值）；浮点值规范化为 JSON 浮点数，`segments` 保持 JSON 整数。

### 属性目录

公共属性（`object` 与 `part` 都可用）：

| 属性 | 类型 | 维度/单位 | 取值与边界 | 默认值 |
|---|---|---|---|---|
| `location` | `length_vec3`（3 元向量） | 长度，规范单位 `m` | 各分量 `[-1e9, 1e9]` 米 | `[0,0,0]` |
| `rotation` | `angle_vec3`（3 元向量） | 角度，规范单位 `deg` | 各分量 `[-1e9, 1e9]` 度 | `[0,0,0]` |
| `scale` | `vec3`（3 元数值向量） | 无 | 各分量 `[-1e9, 1e9]` | `[1,1,1]` |
| `color` | `color`（3 元向量） | 无 | 各分量 `[0,1]` | `[0.8,0.8,0.8]` |
| `material` | `string` | 无 | 非空标签，不超过 256 字节，无控制字符/首尾空白 | `"default"` |
| `roughness` | `number` | 无 | `[0,1]` | `0.5` |
| `visible` | `bool` | 无 | `true` / `false` | `true` |

仅 `object`：

| 属性 | 类型 | 维度/单位 | 取值与边界 | 默认值 |
|---|---|---|---|---|
| `smooth_angle` | `angle`（标量） | 角度，规范单位 `deg` | `[0,180]` 度 | `30` |
| `cast_shadow` | `bool` | 无 | `true` / `false` | `true` |

仅 `part`：

| 属性 | 类型 | 维度/单位 | 取值与边界 | 默认值 |
|---|---|---|---|---|
| `length` | `length`（标量） | 长度，规范单位 `m` | `(0, 1e9]` 米 | `1.0` |
| `thickness` | `length`（标量） | 长度，规范单位 `m` | `[0, 1e9]` 米 | `0.0` |
| `segments` | `int` | 无 | 整数 `[3,256]` | `16` |

状态中数值属性接受 JSON 整数或浮点数（`segments` 必须是整数），但都须为有限数并满足上表范围；向量必须是恰好 3 个数值。超出范围（含 `>1e9` 等溢出）会被拒绝。

## 选区与属性探测 `probe`

```wang
let report = mp.probe(state, selection, properties, units);
```

- `selection`：非空、无重复的行 ID 数组；所有 ID 必须存在。内部按字节序排序后输出，顺序不影响结果。
- `properties`：非空、无重复的属性名数组，或 `null`。`null` 表示对选区中所有行都合法的属性集合：同种类时是该种类全集，混合 `object` + `part` 时只包含公共属性。显式属性必须对选区内每一行的种类都合法，否则报 `unknown property for <kind>`。输出属性按目录顺序排列（`location`、`rotation`、`scale`、`color`、`material`、`roughness`、`visible`、`smooth_angle`、`cast_shadow`、`length`、`thickness`、`segments`）。
- `units`：对象，可含可选键：
  - `length`：`"mm"`、`"cm"`、`"m"`，默认 `"m"`；
  - `angle`：`"deg"` / `"degrees"` 或 `"rad"` / `"radians"`，默认 `"deg"`；输出统一记作 `"deg"` 或 `"rad"`。
  - 其他键或非法单位会报错。显示换算只改变报告里的值，不改变规范状态。

成功报告：

```json
{
  "ok": true,
  "error": "",
  "selection": ["cube", "sphere"],
  "units": {"length": "cm", "angle": "rad"},
  "mixed": true,
  "mixed_count": 1,
  "properties": [
    {
      "property": "location",
      "type": "length_vec3",
      "dimension": "length",
      "unit": "cm",
      "mixed": true,
      "value": null,
      "items": [
        {"id": "cube", "value": [0.0, 0.0, 0.0]},
        {"id": "sphere", "value": [200.0, 0.0, 0.0]}
      ]
    }
  ]
}
```

- 每个属性条目含 `property`、`type`、`dimension`（`"length"` / `"angle"` / `"none"`）、`unit`（无维度属性为空串 `""`）、`mixed`、`value` 与 `items`。
- `items` 按行 ID 字节序排列，给出每行换算到显示单位后的值；缺失属性等价于默认值。
- 混合判断在规范化后的规范值上做精确比较：所有选中行相等时 `mixed:false` 且 `value` 为统一值；任一不同时 `mixed:true`、`value` 为 `null`，每行实际值仍在 `items` 中。
- 顶层 `mixed` 表示是否有任一属性混合，`mixed_count` 为混合属性数量。
- 失败时返回 `ok:false`、可读 `error`，`selection` 与 `properties` 为空数组、`mixed:false`、`mixed_count:0`、`units` 为默认 `{"length":"m","angle":"deg"}`。

## 属性事务 `apply`

```wang
let result = mp.apply(state, selection, ops);
if (Json.AsBool(Json.Get(result, "ok"))) {
    let nextState = Json.Get(result, "state");
    let receipt = Json.Get(result, "receipt");
}
```

`selection` 是顶层选区（非空、无重复、全部存在）；`ops` 是至少 1 条、最多 4096 条操作对象的数组。每条操作只允许下表中列出的字段，未知字段、缺失字段、错误类型、未知操作名都会拒绝。

事务语义：

1. 完整校验状态文档与顶层选区后，在规范化工作副本上按 `ops` 顺序执行。
2. 任一操作内任一目标行/属性校验失败，立即放弃整个工作副本：返回 `ok:false`、`error:"ops[i]: <原因>"`、原状态的完整副本（与输入等价，绝不含部分修改），以及空的回执（`changed`/`unchanged` 为空，计数均为 0）。
3. 成功时返回 `ok:true`、`error:""`、规范化后的新 `state` 与 `receipt`。

### `set`：绝对赋值 / 相对增量

```json
{"op": "set", "property": "location", "mode": "relative", "value": [0, 0, 100], "unit": "mm"}
```

允许字段：`op`（必填，字符串 `"set"`）、`property`、`mode`、`value`、可选 `unit`。

- `property`：必须是选区中每一行都允许的已登记属性。
- `mode`：`"absolute"` 用换算后的结果替换当前规范值；`"relative"` 在当前规范值上按分量（向量）或数值（标量）相加。`bool` / `string` 属性只支持绝对赋值；`segments` 支持整数绝对/相对加减，结果仍须为 `[3,256]` 的整数。
- `value`：形态必须匹配属性类型；`color` / `location` / `rotation` / `scale` 必须是 3 元数值数组，标量属性是数值，`material` 是合法标签，`visible` / `cast_shadow` 是布尔，`segments` 是整数。原始输入数值的绝对值不得超过 `1e9`，否则按越界拒绝。
- `unit`：仅对带维度属性有效；其他属性携带 `unit` 会报 `unit is not valid for property`。
  - 长度属性：`"mm"` / `"cm"` / `"m"`，默认 `"m"`；进入规范值的换算为 `m = value × {mm: 0.001, cm: 0.01, m: 1}`。显示报告换算反过来：`mm = m × 1000`、`cm = m × 100`。
  - 角度属性（`rotation`、`smooth_angle`）：`"deg"`（兼容 `"degree"` / `"degrees"`）或 `"rad"`（兼容 `"radian"` / `"radians"`），默认 `"deg"`；进入规范值的换算为 `deg = value × {deg: 1, rad: 180/π}`；显示为弧度时 `rad = deg × π/180`。
  - 向量属性对整个向量使用同一单位并逐分量换算；相对模式的增量也先逐分量换算到规范单位，再加到当前规范值上。
- 计算后的最终规范值必须满足属性边界：`color` / `roughness` 在 `[0,1]`，`smooth_angle` 在 `[0,180]`，`length > 0`，`thickness >= 0`，数值向量/角度分量与长度不超过 `±1e9`（`length` / `thickness <= 1e9`），`segments` 在 `[3,256]`。绝对赋值越界、相对增量导致越界或单位换算后溢出都会报 `out of range` 并回滚整笔事务。
- 例如：对选区绝对设置 `length: 250, unit: "mm"` 得到规范值 `0.25` 米；再对 `location` 相对加 `[0,0,10], unit: "cm"` 会在每个目标行当前 `location` 上加上 `[0,0,0.1]` 米。

### `reset`：重置属性

```json
{"op": "reset", "properties": ["color", "material", "roughness"]}
```

允许字段：`op`（`"reset"`）、`properties`（非空、无重复、最多 12 个属性名的数组）。每个属性必须对选区所有行合法；否则整笔事务失败并回滚。成功时把每个选中行的每个属性写为规范默认值（见属性目录表）；本来就是默认值的行/属性仍进入回执的 `unchanged`。

### `copy`：在选区之间复制属性

```json
{"op": "copy", "from": ["sphere"], "to": ["cube", "collar"], "properties": ["color", "material", "roughness"]}
```

允许字段：`op`（`"copy"`）、`from`、可选 `to`、`properties`。

- `from`：非空、无重复、全部存在的源行 ID 数组；`to`：目标行 ID 数组，规则相同；省略 `to` 时默认使用顶层 `selection`。
- `properties`：非空、无重复、最多 12 个属性名；每个属性必须对全部源行和全部目标行合法（例如把部件专属的 `length` 复制给 `object` 会因 `unknown property for object` 被拒绝）。
- 对每个复制属性，`from` 中所有源行的当前规范值必须一致（精确相等）；若来源在某个属性上是混合值（例如不同位置），报 `source property is mixed: <property>` 并回滚，不存在“取第一行/活动行”的隐式歧义。
- 复制的是规范值（米/度），不需要也不能指定 `unit`；源行缺失的属性按默认值解析后复制，目标行写为显式规范值。目标行已有相同值时该 `(id, property)` 记入 `unchanged`。源与目标重叠合法，复制相同值时为 `unchanged`。
- 校验（字段、ID、属性合法性、来源一致性）在写入前完成；源值在写入前快照，避免重叠选区互相干扰。

## 确定性回执

```json
{
  "changed": [
    {"id": "cube", "property": "location", "before": [0.0, 0.0, 0.0], "after": [0.0, 0.0, 0.1]}
  ],
  "unchanged": [
    {"id": "collar", "property": "roughness", "before": 0.5, "after": 0.5}
  ],
  "changed_count": 1,
  "unchanged_count": 1
}
```

- 回执按被触及的 `(id, property)` 汇总：同一行同一属性在一笔事务里被多步操作多次修改时只产生一条记录，`before` 是第一次修改前的规范值，`after` 是最后一次修改后的规范值；净变化相同（例如先加后减回到原值）算 `unchanged`。
- 只要某一步触及该 `(id, property)`（即使写入相同值、重置到已是默认值的属性、复制到已有相同值的目标），就会出现在回执中，不会静默省略。
- 条目先按 `id` 的 UTF-8 字节序、再按 `property` 的 UTF-8 字节序排序，`changed` 与 `unchanged` 各自保持该顺序；排序与状态行顺序、选区书写顺序无关，操作本身仍按 `ops` 数组顺序依次执行。
- `before` / `after` 始终是规范单位的值（长度米、角度度），不是显示单位值。
- `changed_count` 与 `unchanged_count` 为对应数组长度；失败事务的两个数组都为空且计数为 0。

## 错误与边界

模块的错误字符串为英文定位信息，前缀包含 `rows[i]` / `properties[i]` / `selection[i]` / `from[i]` / `to[i]` / `ops[i]` 等位置。主要拒绝情形：

- 状态：非对象、错误 schema、未知字段、`rows` 非数组或超 4096 行、行缺少字段、非法/重复 ID、未知 `kind`、未知属性、属性不适用于该种类（如 `object` 上的 `length`）、类型错误、非法标签、非整数 `segments`、越界/溢出。
- 选区：非数组、空选区、非字符串 ID、重复 ID、未知行 ID、超 4096 个 ID。
- 探测：`properties` 非数组/非 `null`、空数组、重复属性、未知属性、种类不适用、`units` 非对象/未知键/非法单位。
- 事务：`ops` 非数组/空数组/超 4096 条、操作非对象、缺失或未知 `op`、未知字段、缺失字段、未知属性或种类不适用、非法模式、错误值类型/长度、非法/不适用于属性的单位、越界/溢出、`segments` 越界、`copy` 来源混合、`reset` / `copy` 属性列表非法等。任何一条失败都会让整笔事务回滚，原状态与输入都不被修改。

## JSON 往返

- `empty()` 与任意合法状态文档经 `Json.Stringify` / `Json.Parse` 往返后仍可通过 `validate`；规范化状态（`apply` 成功后的 `state`）往返前后文本完全一致。
- 对同一状态（原状态或其 JSON 往返副本）调用 `probe` 得到逐字节相同的报告；报告本身往返后文本不变。
- 对已经是目标值的属性再次提交相同的绝对赋值会得到全部 `unchanged` 的回执，并返回逐字节相同的规范状态。
- 失败报告中的 `state` 与输入状态往返后文本一致，回执仍为空。

## 测试

`tests/multi_props.test.wang` 覆盖：

- 混合值显示：`mixed:true` / `value:null`、每行 `items`、统一值 `mixed:false`、缺失属性默认值、`properties:null` 的公共/全属性集合、显示单位换算、选区/属性/单位错误。
- 绝对与相对编辑：向量逐分量、标量、布尔/字符串、整数 `segments`，净回执合并（多次操作先改后还原），`changed` / `unchanged` 计数与行序无关的确定性回执。
- 单位换算：`mm` / `cm` / `m` 长度（绝对与相对）、弧度与度数的绝对/相对角度和`smooth_angle`、显示为毫米与弧度、非法单位拒绝。
- 重置与复制：重置默认值（含本来就默认的 `unchanged`）、单源到多目标复制、省略 `to` 使用顶层选区、多源一致复制、来源混合拒绝、跨种类属性拒绝、多种操作共用一次事务与回执。
- 单条无效项回滚：颜色越界、复制目标种类不支持、相对增量溢出、未知属性、重置种类不适用、`segments` 越界、未知选区 ID、混合来源复制，均验证状态、原输入与空回执不变，修正后可正常提交。
- 未知属性/类型/溢出：状态校验与事务操作的各种拒绝场景。
- JSON 往返：状态、探测报告、回执与失败报告往返一致，重复提交相同值得到纯 `unchanged` 回执与相同状态文本。

```powershell
# 从仓库根目录运行；check 应输出 ownership: ok (single-owner model)
./build/wang-toolchain/release/wang.exe check src/MultiProps.wang
./build/wang-toolchain/release/wang.exe check tests/multi_props.test.wang
./build/wang-toolchain/release/wang.exe test tests/multi_props.test.wang --native
```

## 非目标

本模块只提供纯 JSON 的多选属性数据模型、单位换算与事务回执；不包含 GUI 控件、文件持久化、撤销栈会话或对现有工程/场景模块的接入。接入调用方负责把界面输入转换为这里的选区、属性名与 `ops`，并把返回的规范状态写回自己的文档。

## CLI 使用（`studio props`）

`src/StudioCli.wang` 把本模块接入现有 `studio` 命令，纯读取 JSON 文件并输出确定结果，不写入状态文件，也不依赖 GUI / 时钟 / 渲染器：

```powershell
# 探测：STATE.json、选区数组、属性数组（或 null）、可选单位对象
./build/bin/vbuilder-cli studio props probe STATE.json SELECTION.json PROPERTIES.json [UNITS.json] [--json]

# 事务：REQUEST.json 为 {"selection":[...],"ops":[...],"units":{...}}，units 可省略
./build/bin/vbuilder-cli studio props apply STATE.json REQUEST.json [--json]
```

- 输入文件均为 UTF-8 JSON，单个文件最多 4 MiB；缺失/目录/超限报 `E_INPUT`，格式错误报 `E_JSON`，参数或未知选项报 `E_USAGE`，`MultiProps` 校验/探测/事务拒绝报 `E_PROPS`，均返回 `ok:false` 且非零退出。
- 输出包装字段：`schema:"vbuilder.studio.props/1"`、`ok`、`code`、`errors`、`error`、`operation`、`units`、`report`。`report` 是 `probe` 或 `apply` 的原始结果；`apply` 失败时仍包含原状态副本与空回执，重试相同输入输出相同。
- `request.json` 只接受 `selection`、`ops`、`units`；未知字段、缺失字段、错误类型或非法 `units` 会以 `E_PROPS` 拒绝并保持状态不变。`--json` 输出紧凑 JSON，省略时缩进输出。
- CLI 使用的轻量辅助导出：`units_error(units)`、`normalize_units(units)`、`probe_failure(error)`、`apply_failure(state, error)`，仅包装已有校验/失败形状，不改变主 API 语义。
- 测试：`tests/studio_props_cli.test.wang`（成功探测与混合值、单位换算、事务成功/回滚、参数和文件拒绝）。
