# 局部重算与锁定边界（VB-137）

`src/PartRebuild.wang` 是纯 Wang 的独立事务模块：给定**旧快照**（prior）、**新求值候选快照**（candidate）、**要刷新的部件名集合**以及**锁定/已批准的邻域规则**，只采纳被授权的部件与邻域数据，其余部件、材质、UV、定位器、共享面、链接、元数据与文档外壳保持与旧快照逐字节等价（按 `Json.Stringify` 的规范化 JSON 字节比较）。模块不读写文件、不修改输入，也不执行发布；调用方拿到成功回执与新快照后自行决定是否落盘。

## 输入快照

旧快照与候选快照都必须是 JSON 对象，`schema` 固定为 `vbuilder.part-rebuild-snapshot/1`，并包含以下集合/对象（空集合也必须给出）：

```json
{
  "schema": "vbuilder.part-rebuild-snapshot/1",
  "script": {"entry": "model.vbuilder", "source": "part body = box()"},
  "parts": [
    {"id": "body", "geometry": {"size": [2, 2, 2]}, "materials": ["body_mat"]},
    {"id": "arm", "parent": "body", "geometry": {"size": [1, 1, 3]}, "materials": ["arm_mat"]}
  ],
  "materials": [
    {"id": "body_mat", "roughness": 0.4},
    {"id": "arm_mat", "roughness": 0.5}
  ],
  "uvs": [
    {"id": "body_uv", "part": "body", "layer": 0, "scale": 1}
  ],
  "locators": [
    {"id": "arm_anchor", "part": "arm", "target": "body", "at": [0, 0, 0]}
  ],
  "sharedSurfaces": [
    {"id": "seam_body_arm", "parts": ["body", "arm"], "boundary": "seam-v1"}
  ],
  "links": {"binding": "rig.binding.json"},
  "metadata": {"author": "artist", "revision": 1}
}
```

约束：

- 每个 `id` 必须是去空白、无控制字符的非空字符串，同一集合内唯一；`parts` 最多 1024 项，其余集合最多 4096 项。
- `parts` 条目必须有非空 `geometry`（任意非 null JSON，作为不透明几何数据比较）；`parent` 可选，非空时必须指向已有部件，不得自引用或形成环；`materials` 可选，为去重材质 id 数组，必须引用已有材质。部件上的其它字段（如 `metadata`、`script` 片段）同样按不透明数据整体保留或更新。
- `materials` 条目必须有唯一 `id`，其余字段不透明。
- `uvs` 条目必须有唯一 `id` 与 `part`（已有部件 id）；`locators` 条目必须有唯一 `id` 与 `part`，可选 `target` 必须是已有部件 id（空字符串表示无目标）；`sharedSurfaces` 条目必须有唯一 `id` 与至少两个互不重复的已有部件 id 的 `parts` 数组。
- `links` 与 `metadata` 必须是 JSON 对象。
- 旧快照与候选快照必须拥有完全相同的部件、材质、UV、定位器和共享面 id 集合。候选新增或删除集合条目不属局部重算范围，返回 `E_STRUCTURE` 或 `E_MISSING_PART`。
- 顶层其它字段（包括可选的 `script`、版本信息等）属于文档外壳，始终从旧快照原样保留；候选对这些字段的修改会被忽略。

## 请求与规则

主入口有三种等价形式：

| 函数 | 说明 |
|---|---|
| `validate(snapshot:json, role:string) -> string` | 校验单份快照；通过返回空字符串，否则返回带 `prior:` / `candidate:` 前缀的错误文本。 |
| `rebuild(prior:json, candidate:json, request:json) -> json` | 事务主入口。`request` 为请求对象。 |
| `transaction(prior:json, candidate:json, request:json) -> json` | `rebuild` 的别名。 |
| `apply(prior:json, candidate:json, selected:json, rules:json) -> json` | 便捷入口：`selected` 为部件名数组，`rules` 为只含 `locked` / `approved` 的对象。 |

请求对象字段：

```json
{
  "schema": "vbuilder.part-rebuild-request/1",
  "selected": ["body"],
  "locked": [
    {"part": "arm", "domains": ["sharedSurface"]}
  ],
  "approved": [
    {"part": "arm", "domains": ["sharedSurface"]}
  ]
}
```

- `schema` 可省略；提供时必须等于 `vbuilder.part-rebuild-request/1`。未知字段一律拒绝。
- `selected` 必填，为去重后的部件名数组；空数组合法，表示空操作并原样返回旧快照。部件名必须在旧快照与候选快照中同时存在。
- `locked` 与 `approved` 可选，默认空数组。每条规则可以是部件名字符串（等价于锁定/批准该部件的全部邻域域），也可以是对象 `{"part": "...", "domains": [...]}`；`domains` 省略或包含 `"all"` 时展开为全部域。
- 允许的邻域域：`parent`、`child`、`locator`、`material`、`sharedSurface`，以及用于部件归属 UV 的扩展域 `uv`。
- 同一部件的多条规则会合并域并规范化排序；`selected`、`locked`、`approved` 的顺序不影响语义、回执或摘要。

## 邻域域识别

对选中的部件集合（可同时选择多个部件），按旧快照与候选快照的并集识别非选中邻居：

| 域 | 识别规则 |
|---|---|
| `parent` | 所选部件 `parent` 字段指向的部件（旧/候选任一）。 |
| `child` | `parent` 指向所选部件的部件（旧/候选任一）。 |
| `locator` | 条目提及所选部件的定位器（`part` 或 `target`）；其它被提及的非选中部件成为邻域邻居。 |
| `material` | 与所选部件引用同一材质 id 的其它部件（旧/候选任一）。 |
| `sharedSurface` | 与所选部件同处一个 `sharedSurfaces` 条目的其它部件（旧/候选任一）。 |
| `uv` | UV 条目归属发生所选 ↔ 非选中迁移，或邻域邻居的 UV 条目被候选修改。 |

候选修改按域判定：

- **选中部件自身记录**可整体刷新，但 `parent` 变化会要求旧/新父部件按 `parent` 域批准；`materials` 引用列表变化会要求共享这些材质的 `material` 邻域批准。
- **非选中部件记录**在候选中的修改，若该部件属于所选部件邻域，则需对其全部关联邻域域批准；批准后采纳候选部件记录，否则阻断。不属于任何邻域的候选修改会被忽略并保留旧值。
- **材质定义**修改若影响所选部件引用的材质：仅被选中部件引用的材质自动采纳；同时被非选中部件引用时，要求每个非选中使用者在 `material` 域批准。未被选中部件引用的材质修改忽略。
- **UV 条目**：归属所选部件的更新自动采纳；归属迁移或非选中邻居的 UV 修改要求在 `uv` 域批准；其它非相关修改忽略。
- **定位器**：提及所选部件的变更要求所有相关非选中部件在 `locator` 域批准；非选中邻居自有定位器变更同样需要该邻居 `locator` 批准；仅属于选中部件且不涉及非选中目标的定位器更新自动采纳。
- **共享面**：包含所选部件的条目发生载荷或成员变化时，要求条目中所有非选中成员在 `sharedSurface` 域批准；仅含所选部件的共享面自动采纳。
- **`links`、`metadata`、`script` 及未知顶层字段**永不从候选采纳，始终与旧快照逐字节等价。

## 锁定、批准与阻断报告

锁定规则标记关键边界，批准规则显式授权邻域联动。任何受影响的非选中邻居域若未被 `approved` 覆盖，事务立即返回阻断报告，不产生新快照、不修改输入：

```json
{
  "schema": "vbuilder.part-rebuild/1",
  "ok": false,
  "code": "E_NEEDS_APPROVAL",
  "message": "needs approval: arm(sharedSurface);locked",
  "status": "blocked",
  "applied": false,
  "inputs": {"prior_sha256": "…", "candidate_sha256": "…", "selected": ["body"], "locked": [], "approved": []},
  "blocked": [
    {
      "part": "arm",
      "domains": ["sharedSurface"],
      "locked": true,
      "locked_domains": ["sharedSurface"],
      "reason": "locked_boundary",
      "changes": [{"domain": "sharedSurface", "id": "seam_body_arm"}]
    }
  ],
  "needs_approval": [{"part": "arm", "domains": ["sharedSurface"]}]
}
```

- `reason` 为 `locked_boundary`（至少一个未批准域被锁定）或 `needs_approval`。
- `needs_approval` 可直接作为 `approved` 规则放回请求以解除阻断。批准必须匹配部件与域；只按部件名批准表示批准该部件全部域。
- 锁定的意义除了在阻断报告中标记 `locked_boundary`，还包括成功后对每条锁定规则做**边界保持检查**：对旧快照与结果快照逐域计算规范化签名（父子关系、定位器条目、共享材质引用与定义、共享面条目、UV 条目），未变化记为 `preserved`，经批准变化记为 `approved_change`；未经批准的锁定边界变化会由最终门禁拒绝。

## 成功回执与新快照

成功结果：

```json
{
  "schema": "vbuilder.part-rebuild/1",
  "ok": true,
  "code": "",
  "message": "",
  "status": "applied",
  "applied": true,
  "digest": "<sha256>",
  "inputs": {
    "prior_sha256": "…",
    "candidate_sha256": "…",
    "selected": ["body"],
    "locked": [{"part": "arm", "domains": ["sharedSurface"]}],
    "approved": []
  },
  "snapshot": {"…新的完整快照…": true},
  "document": {"…与 snapshot 相同…": true},
  "receipt": {
    "status": "applied",
    "changed_parts": ["body"],
    "preserved_parts": ["arm", "head"],
    "updated": [
      {"domain": "part", "id": "body"},
      {"domain": "uv", "id": "body_uv"}
    ],
    "locked_boundary_check": {
      "ok": true,
      "all_preserved": true,
      "boundaries": [
        {"part": "arm", "domains": ["sharedSurface"], "changed_domains": [], "status": "preserved", "locked": true}
      ],
      "violated_parts": [],
      "violated_domains": []
    },
    "preservation": {
      "parts": true,
      "materials": true,
      "uvs": true,
      "locators": true,
      "shared_surfaces": true,
      "links": true,
      "metadata": true,
      "shell": true
    },
    "approvals_used": [],
    "snapshot_sha256": "…",
    "counts": {"selected": 1, "changed_parts": 1, "updated": 2, "locked_boundaries": 1, "approved": 0}
  }
}
```

- `status` 为 `applied` 或 `noop`。没有任何授权变化（包括空选择、所选部件与旧快照一致）时为 `noop`，`snapshot` 与旧快照逐字节相同，`changed_parts` 与 `updated` 为空。
- `changed_parts` 按字典序列出结果相对旧快照发生变化的部件（包含部件记录变化及归属/共享资源变化涉及的部件）；`preserved_parts` 列出其余部件。
- `updated` 按 `domain`/`id` 排序记录实际替换的部件、材质、UV、定位器与共享面条目。
- `locked_boundary_check.all_preserved` 为 `false` 表示存在经批准的锁定边界更新，但 `ok` 仍为 `true`；未经批准的锁定边界变化不会出现在成功结果中。
- `preservation` 对未授权数据逐项校验与旧快照逐字节等价；任何一项失败返回 `E_INTEGRITY`。
- `digest` 对 `schema`、`inputs`、`snapshot` 与规范化 `receipt` 的 JSON 做 SHA-256，不含时间戳或随机数；相同输入、相同规范化请求得到完全相同的回执与摘要。

## 错误代码

| 代码 | 含义 |
|---|---|
| `E_INVALID` | 请求、规则或快照格式不合法（非对象、缺集合、类型错误、重复 id、未知引用、父级环、未知规则字段/域等）。 |
| `E_MISSING_PART` | 所选部件、规则引用的部件不存在，或候选快照缺少旧快照中的部件/集合引用。 |
| `E_STRUCTURE` | 候选快照新增了旧快照不存在的部件或集合条目；局部重算不支持结构性增删。 |
| `E_NEEDS_APPROVAL` | 候选变化影响未批准的非选中邻居域（`status:"blocked"`，附 `blocked` 与 `needs_approval`）。 |
| `E_INTEGRITY` | 合并后对未授权数据的逐字节保持校验失败（防御性检查）。 |

## 测试与验证

`tests/part_rebuild.test.wang` 覆盖：

- 刷新单个部件时，其余部件、材质、UV、定位器、共享面、链接、元数据与脚本外壳逐字节保持，输入不被修改。
- 锁定边界邻域在未批准时返回精确阻断报告；错误域批准无效；正确批准后生成新快照并在回执中记录 `approved_change`。
- 非选中邻居部件变化、父子关系、定位器、共享材质与邻接 UV 的域识别及批准路径。
- 所选部件缺失、快照悬空引用、候选缺部件等引用错误。
- 空选择、所选部件无变化及无关候选修改返回 `noop`。
- 回执与摘要在重复调用、规则与选择顺序变化时保持确定性。
- 各类畸形快照、畸形请求/规则及候选新增结构的拒绝。

## CLI 用法（`geometry rebuild`）

```powershell
vbuilder-cli geometry rebuild build/prior.json build/candidate.json build/request.json --json
```

三个参数必须是 `.json` 文件；命令解析 JSON 后直接返回
`PartRebuild.transaction(prior, candidate, request)` 的 JSON（`schema` 为
`vbuilder.part-rebuild/1`，包含成功回执、快照或阻断/错误报告）。参数数量或
扩展名错误返回几何外壳的 `E_USAGE`；JSON 无法读取或语法不合法返回
`E_INPUT`；快照/请求语义错误仍由事务返回 `E_INVALID`、`E_MISSING_PART`、
`E_STRUCTURE`、`E_NEEDS_APPROVAL` 或 `E_INTEGRITY`。命令不写任何文件。

运行：

```powershell
& ./build/wang-toolchain/release/wang.exe check src/PartRebuild.wang
& ./build/wang-toolchain/release/wang.exe test tests/part_rebuild.test.wang --native
```
