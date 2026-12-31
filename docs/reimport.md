# 可重导入与差异合并

`src/ReimportMerge.wang` 是纯 Wang 的独立合并模块，用于上游模型更新后的可重导入流程。它比较本地创作快照（local）、上一版上游快照（previous）与新版上游快照（incoming），给出确定性的合并计划与回执；保留仍然存在的本地覆写，合入上游更新与新增项，并把消失或冲突的部件、材质槽、骨骼列为待映射项，而不是静默删除或覆盖本地数据。

模块不改写输入 JSON，也不直接写文件；调用方先审阅回执与 `pending`，再决定如何映射或发布合并后的文档。

## 输入文档

三份输入都必须是 JSON 对象，且包含 `parts`、`materialSlots`、`bones` 三个数组（没有内容时也要给空数组）。本地文档还必须包含 `overrides` 数组。未知的顶层字段与条目字段允许存在并在合并结果中按规则保留。

```json
{
  "parts": [
    {"id": "body", "color": "gold", "geometry": "v1"}
  ],
  "materialSlots": [
    {"id": "skin", "roughness": 0.2}
  ],
  "bones": [
    {"id": "root", "head": [0, 0, 0]}
  ],
  "overrides": [
    {"kind": "part", "id": "body", "fields": {"color": "gold"}}
  ]
}
```

**基本约束**：

- 每个集合条目必须是对象，带非空、唯一的字符串 `id`；同一集合内不得重名。
- 条目和覆写 `fields` 的字段名不能为空，不能是 `id`，不能包含 `.`、`[`、`]` 或控制字符。
- `overrides` 记录的目标由 `kind` 与 `id` 定位：`kind` 只能是 `part`、`materialSlot` 或 `bone`。目标必须存在于本地文档的对应集合中，同一 `(kind, id)` 只能出现一次。
- `fields` 必须是对象，内容为本地要保留的字段值；不能通过它修改 `id`。
- previous/incoming 若带 `overrides` 字段会被结构校验但不参与合并；合并结果保留本地 `overrides` 原样（包括记录上的未知字段）。
- 除显式 `overrides` 外，本地条目相对 previous 的字段差异同样视为本地改动；显式覆写字段优先。

## 合并规则

按 `part`、`materialSlot`、`bone` 三类集合分别处理，集合内按 `id` 对齐：

| 情形 | 合并结果 | 回执 |
|---|---|---|
| 上游未变，本地有改动或覆写 | 保留本地字段值 | `preserved_overrides` |
| 上游已变（或字段增删），本地未改 | 采用 incoming 字段 | `updated_upstream` |
| 上游新增，且本地没有同 id 冲突 | 收入 incoming 条目 | `added_upstream` |
| 两侧都改，但改的是不同字段 | incoming 为底，叠加本地字段 | 同时记入 `preserved_overrides` 与 `updated_upstream` |
| 两侧都改同一字段且值不同 | 合并文档保留本地值（其他非冲突上游字段仍更新），列入待映射 | `pending`，`reason:"conflict"` |
| previous 有、incoming 没有（消失） | 不丢弃：保留本地版本（无本地版本则保留 previous），列入待映射 | `pending`，`reason:"disappeared"` |
| 仅本地存在（previous/incoming 都没有） | 保留本地条目，可叠加本地覆写 | `local_only` |
| 两侧同时新增同一 id 且内容不同 | 按冲突处理，本地值优先并列入待映射 | `pending`，`reason:"conflict"` |

待映射项每条包含：

```json
{
  "action": "map",
  "kind": "part",
  "id": "arm",
  "reason": "disappeared",
  "fields": ["color"],
  "previous_sha256": "…",
  "local_sha256": "…",
  "incoming_sha256": ""
}
```

`fields` 对冲突是冲突字段列表，对消失项是本地改动/覆写字段列表。缺失一侧的 `sha256` 为空字符串。只要存在待映射项，计划中的 `ready` 为 `false`；调用方不应把 `pending` 当作已自动解决。

## API

```wang
import "ReimportMerge.wang" as Rm;
```

| 函数 | 作用 |
|---|---|
| `validate(doc:json, role:string) -> string` | 校验单份输入快照；通过返回空字符串，否则返回带 `role` 前缀的错误文本。 |
| `plan(local:json, previous:json, incoming:json) -> json` | 校验三份输入并生成确定性合并计划、回执与合并文档。输入不合法时返回 `code:"E_INVALID"` 的错误对象。 |
| `apply(plan_result:json) -> json` | 校验计划的 `schema`、`ok` 与 `digest`，返回合并文档的深拷贝；未知字段原样保留，不修改计划或输入。计划被篡改或格式错误时返回 `code:"E_INVALID_PLAN"` 的错误对象。 |
| `merge(local:json, previous:json, incoming:json) -> json` | `plan` 后立即 `apply` 的便捷入口；成功返回合并文档，校验失败返回计划错误对象。 |

## 计划与回执结构

成功时 `plan` 返回：

```json
{
  "schema": "vbuilder.reimport-merge/1",
  "ok": true,
  "code": "",
  "message": "",
  "digest": "<64 位十六进制 sha256>",
  "ready": false,
  "inputs": {
    "local_sha256": "…",
    "previous_sha256": "…",
    "incoming_sha256": "…"
  },
  "document": {"…合并后的完整 JSON 文档…": true},
  "receipt": {
    "preserved_overrides": [
      {"kind": "part", "id": "body", "fields": ["color"]}
    ],
    "updated_upstream": [
      {"kind": "part", "id": "body", "fields": ["geometry"]}
    ],
    "added_upstream": [
      {"kind": "part", "id": "head", "fields": []}
    ],
    "local_only": [],
    "pending": [
      {"action": "map", "kind": "bone", "id": "hand", "reason": "disappeared", "fields": ["head"]}
    ],
    "counts": {
      "preserved_overrides": 1,
      "updated_upstream": 1,
      "added_upstream": 1,
      "local_only": 0,
      "pending": 1,
      "conflicts": 0,
      "disappeared": 1,
      "pending_parts": 0,
      "pending_material_slots": 0,
      "pending_bones": 1
    }
  }
}
```

**确定性摘要**：`digest` 对固定的 `schema`、`inputs`、`document`、`receipt` 做规范化 JSON 序列化后计算 SHA-256。规范化 JSON 按键名排序，因此相同的语义输入（即使对象键顺序或空白不同）得到相同摘要；`apply` 会重算摘要以拒绝被改动的计划。

**未知字段保留**：

- 输出文档以本地文档的深拷贝为底，保留顶层未知字段、条目未知字段、覆写记录未知字段与 `overrides` 原值。
- incoming 条目中未被本地覆写的字段（包括未知字段）合并进来；incoming 独有的顶层未知字段也会补入输出文档。
- previous 独有的顶层字段不会凭空加入；已消失条目保留本地/旧版本时，其未知字段一并保留。

## 错误对象

输入或计划不合法时不抛出异常，而是返回结构化错误：

```json
{
  "schema": "vbuilder.reimport-merge/1",
  "ok": false,
  "code": "E_INVALID",
  "message": "incoming: duplicate parts id: body"
}
```

- `E_INVALID`：输入文档结构、id、字段名、`overrides` 或目标引用不合法。
- `E_INVALID_PLAN`：`apply` 收到的不是成功计划、缺少必要字段、摘要不匹配或合并文档校验失败。

调用示例：

```wang
import "EditJson.wang" as J;
const plan=Rm.plan(local,previous,incoming);
if (J.flag(plan,"ok") && J.flag(plan,"ready")) {
    const merged=Rm.apply(plan);
    // 写回或继续处理 merged
}
```

若 `ready:false`，先读取 `receipt.pending` 为消失或冲突的部件、材质槽、骨骼建立映射；合并文档中这些项仍在，不会被静默丢弃或覆盖。

## CLI 用法

```powershell
vbuilder-cli assets reimport LOCAL.json PREVIOUS.json INCOMING.json [--apply] [--json]
```

- 默认输出 `ReimportMerge.plan` 的合并计划（含 `ok/ready/digest/inputs/document/receipt/pending/errors`，`applied:false`），不写文件。
- 加 `--apply` 时先由 `ReimportMerge.apply` 校验计划摘要，再输出合并后的 `document` 与 `receipt`、`pending`（`applied:true`）；存在待映射项时仍保留数据并返回成功，但 `pending` 非空。
- 缺少/不可读/语法错误的 JSON 文件返回 `E_INPUT`，输入文档结构或覆写不合法返回 `E_INVALID`，未知选项或参数个数错误返回 `E_USAGE`；失败结果带 `schema/ok/code/message/errors` 并以非零码退出。
