# 统一操作注册表与能力对照

`studio ops` 与 MCP `operations` 使用同一份 `vbuilder.operations/1` 数据：CLI 命令、Agent 请求动作、桌面键位/菜单动作与 MCP 工具按逻辑 ID 合并。每个条目公开：

- `id`、`title`、`description`、`category`、`effect`（`read`/`write`/`view`/`mixed`）；
- `channels`、`contexts`、`requires`、`shortcut`、`keymap_presets`、`cli_args`、`mcp_tool`/`mcp_policy`；
- `params`（字段 → 约束规则）、`required`、`exclusive` 与至少一条具体 `examples`；
- Agent 动作沿用 `AgentRegistry` 的完整约束；CLI 命令、键位动作和 16 个桌面工具子命令现在也发布同一套规则，CLI 命令、键位动作与工具条目均发布非空参数表（无业务参数的命令也带公共 `json` flag）；MCP-only 条目保留空对象模式，任何未声明字段都会被拒绝。

```powershell
vbuilder-cli studio ops --json
vbuilder-cli studio ops play --context '{"motion":true}' --json
vbuilder-cli studio ops --id move --json
vbuilder-cli studio ops --id agent.measure --json
vbuilder-cli studio ops --parity --json
```

- 搜索按空格拆分，匹配 ID、标题、说明、分类、文档路径、快捷键与 CLI 用法；带上下文时返回 `available` 与不可用原因（如 `Requires motion`）。
- `--parity` 列出缺失的 CLI/键位/Agent/MCP 条目；正常应为空数组。CLI 命令与 MCP 工具同名时合并频道；Agent 读操作由 `agent.*` 暴露。
- 自定义命令是数据而非 shell 文本：最多 32 条，ID 小写字母开头，引用已注册 operation，参数最多 16 个字符串，拒绝绝对路径、`..`、URL 与 token/password/secret 等敏感片段。`studio workspace` / `studio restore` 通过便携工作区传输。

## 参数规则、单位与范围（VB-031 / VB-032）

每个 `params.<name>` 是机器可读规则对象：

| 字段 | 含义 |
|---|---|
| `type` | JSON 类型：`string`、`integer`、`number`、`boolean`、`array`、`object`。 |
| `minimum` / `maximum` | 数值或整数的闭区间上下限；越界在求值前拒绝。 |
| `enum` | 允许的字符串枚举值（例如 `x y z`、`m cm mm`、`document file layout motion full`）。 |
| `items`、`minItems`、`maxItems` | 数组元素规则与长度范围。 |
| `format` | 轻量语义格式，当前使用 `path` 标记路径类字符串。 |
| `unit` | 单位/量纲标签；值本身按该单位解释。 |
| `example` | 该字段的最小具体示例；条目级 `examples` 给出可直接运行的命令或请求片段。 |

单位约定：

| `unit` | 含义 | 典型字段 |
|---|---|---|
| `model_unit` | 场景/工程作者长度单位（由 `units()` 决定，默认米；不是固定毫米） | 移动/旋转偏移、最小间隙、厚度、原点 |
| `mm` / `m` | 固定毫米 / 米（与 model_unit 区分） | `rig height`、`anim height`（100..10000 mm）、`tolerance_m`（0..1 m） |
| `deg` | 角度（度） | `rotate amount`（±360000） |
| `seconds` | 秒 | `anim time`（0..600） |
| `frames` / `fps` | 帧序号/步长或帧率（`fps` 1..120） | `frame`、`step`、`fps` |
| `factor` | 无单位比例/缩放因子 | `scale`（0.001..1000 或导出比例 1e-6..1e6） |
| `px` / `cells` / `vertices` / `triangles` / `bytes` / `samples` / `targets` / `batches` / `count` / `clips` / `steps` / `index` / `revision` | 像素、网格单元或各类计数/索引 | `views atlas_size`（64..16384 px）、`limit`（1..512）、`max_vertices` 等 |

`validate(request)`（模块 API，MCP/CLI 同源）现在对所有已发布 schema 的条目做通用字段校验，而不只限于 `agent.*`：

- 接受 `request.params` 对象，或把 `id`/`action` 之外的顶层字段当作参数；`params` 不是对象时报 `E_USAGE` 且 `field="params"`。
- 先检查 `required`，缺失时返回 `field`、`message="missing <field>"`、`expected` 规则与 `actual_type="missing"`。
- 拒绝未在 `params` 声明的未知字段（`message="unknown field: <field>"`）。
- 按规则检查类型、数值闭区间、枚举、数组元素和长度；失败时返回 `code="E_USAGE"`、出错 `field`、`expected` 规则与 `actual_type`。
- 按 `exclusive` 拒绝同时提供多个互斥字段（布尔值只有在为 `true` 时才算使用），返回 `exclusive` 数组；例如 `eval` 的 `file` 与 `script`、`fmt` 的 `check` 与 `write`。
- `agent.*` 仍先于打开模型调用 `AgentRegistry.preflight`，并继续拒绝携带 `out` 的校验请求（`E_READ_ONLY`）；未知 ID 返回 `E_USAGE`。

```json
{"id":"anim","params":{"subcommand":"bake","fps":30,"height":1800}}
{"id":"anim.autokey","params":{"prev":"build/prev.json","next":"build/next.json","frame":12}}
{"id":"move","params":{"axis":"x","amount":10}}
```

```json
// 失败示例：缺少 subcommand / fps 越界
{"ok":false,"code":"E_USAGE","field":"subcommand","message":"missing subcommand"}
{"ok":false,"code":"E_USAGE","field":"fps","message":"invalid fps","expected":{"type":"integer","minimum":1,"maximum":120,"unit":"fps"}}
```

## 快捷键按上下文查重与差量（VB-098）

`StudioPacks` 与 `OperationRegistry` 使用同名上下文模型：

| 上下文 ID | file | selection | motion | 说明 |
|---|---|---|---|---|
| `document` | false | false | false | 仅无前置条件的按键 |
| `file` | true | false | false | 文件/全局操作（打开、保存、命令面板等） |
| `layout` | true | true | false | 建模布局：含选区工具 |
| `motion` | true | false | true | 动画上下文：含播放/帧/骨骼动作 |
| `full` | true | true | true | 选区与动画同时可用（冲突上限检查） |

- `StudioAudit.keymap(pack)` 保留原有 `conflicts` 字段，并为每条冲突补充 `contexts`（双方同时激活的上下文），顶层新增 `contexts` 数组逐个上下文列出冲突与计数。
- `StudioAudit.keymap_editor(prefs)` 返回 `vbuilder.keymap.editor/1`：`rows`（每个动作的基准键、当前键、是否覆盖、`requires`、适用上下文）、当前`conflicts`、逐上下文`contexts`、`context_defs` 以及活动预设的 `delta`。
- `StudioAudit.context_conflicts(prefs, context)` 返回 `vbuilder.keymap.context/1`，含该上下文的激活动作与冲突；未知上下文返回 `E_USAGE`。
- `StudioAudit.keymap_delta(prefs)` 返回 `vbuilder.keymap.delta/1`：活动预设的基准/当前差异、仅含有效覆盖项的 `overrides`、`changed` 列表（不含本机路径），可随便携工作区一起导出；切换预设后个人覆盖仍按预设分别保存和恢复。
- `Preferences.rebind_in(id, key, context)` 先只在该上下文内查重并给出 `Shortcut in use in <context>: <other>`；若其他上下文仍有冲突，返回 `Shortcut in use in <contexts>: <other>`（例如 `layout` 内空闲但 `full` 冲突），不写入偏好；通过后才写单项覆盖并保存。`Preferences.rebind(id,key)` 保持原有全局拒绝语义。
- 示例：`{"move":"Space"}` 覆盖只与 `play` 在 `full` 同时可用时冲突，在 `document/file/layout/motion` 中均无冲突；`studio audit keymap FILE` 的 `contexts` 可直接显示这种差异。

## 能力文档事实核对（VB-050）

```powershell
pwsh -NoProfile -File ./scripts/check-capability-docs.ps1 -Cli ./build/bin/vbuilder-cli.exe
```

脚本以隔离的 `VBUILDER_HOME` 运行，核对：`help` 与 `spec cli` 的顶层命令覆盖；`studio ops --parity` 与 CLI/键位/Agent/MCP 条目数量及参数元数据；`spec cli` 的导入/导出格式表；`compare blender --json` 与 `docs/blender-comparison.md` 的域/状态一致；`DesktopPanels` 16 个工具面板与注册表、文档文件一致；IK / UV / CurveEdit / 骨骼 FBX / glTF+外部 BIN / Morph / 姿势约束对应的源码、测试与文档证据存在，并扫描能力文档中过时的“缺少 IK / 约束 / 曲线编辑 / UV 展开 / FBX”措辞。失败时输出具体检查项并以非零退出。

已知诚实边界：桌面热键分发仍主要由 `StudioPacks`/`StudioDefaults` 的 `bindings`/`action` 驱动，注册表提供统一元数据、查询、校验与冲突编辑数据，但尚未替换 `StudioUi` 的全部内部菜单/热键分支；`spec cli` 的 `animation_exports` 列表尚未列出骨骼 FBX（CLI `anim bake -o out.fbx` 已可写出并由脚本实测）；`help` 顶层文本尚未列出独立的 `asset`/`compare`/`rig` 条目（`spec cli` 已声明并可通过 CLI 调用），脚本将这类差异作为非阻塞 warning 报告。
