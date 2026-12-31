# 桌面工具面板（DesktopPanels）

`src/DesktopPanels.wang` 把 `OperationRegistry` 中通过 `cli` 与 `menu` 通道注册的 17 个高级工具子命令暴露为桌面面板。它是纯 Wang 数据与命令解析模型：只读取注册表元数据、校验字段并生成 `vbuilder-cli` 参数数组与可复制的命令行文本，不打开窗口，也不执行外部进程。无头测试与 `StudioUi` 命令面板共用同一份模型。

## 面板模型

`DesktopPanels.catalog()` 返回 `vbuilder.desktop.panels/1` 文档，固定 `count: 17`，面板顺序与 `panel_ids()` 一致。每个面板对象包含：

- `id`、`title`、`category`（`delivery`、`assets`、`geometry`、`animation`、`views`、`viewport`、`studio`）；
- `operation`（与 `OperationRegistry` 逻辑 ID 相同，这里等于面板 `id`）、`operation_title`、`operation_category`、`operation_description`、`docs`、`example`、`examples`、`effect`、`channels`；
- `contexts`、`requires`：与注册表一致（这些工具条目声明 `contexts: ["file"]`，`requires: ""`）；
- `fields`：字段数组，每项含 `name`、`label`、`flag`（空串表示位置参数）、`kind`（`path`/`enum`/`bool`/`int`/`text`/`json`）、`required`、`default`、`choices`、`extensions`；必要时带 `min`/`max`、`modes`、`requires_field`；
- `workspace_panel`、`dock_side`：到 `WorkspaceLayout` 既有面板 ID 与停靠方向的映射。

`desktop_panels.test.wang` 会核对 17 个面板的 ID、文档路径与示例和 `OperationRegistry.catalog()` 保持一致。

### 公开模块函数

| 函数 | 结果 |
|---|---|
| `panel_ids()` | 规范顺序的 17 个面板 ID 列表 |
| `catalog()` | `vbuilder.desktop.panels/1` 全部面板元数据，确定性输出 |
| `get(id)` | 单个面板对象；未知 ID 返回 `null` |
| `is_panel(id)` | 是否为已注册工具面板 |
| `search(query, ctx)` | 通过 `OperationRegistry.search(query, ctx)` 搜索并过滤到 17 个面板，返回 `vbuilder.desktop.panels.search/1`，每行带 `available`/`unavailable_reason` |
| `availability(id, ctx)` | 返回 `vbuilder.desktop.panels.availability/1`；未知面板为 `E_NOT_FOUND` |
| `validate_fields(id, values)` | 字段校验结果 `vbuilder.desktop.panels.validate/1`（`ok`/`code`/`panel`/`operation`/`field`/`message`/`errors`） |
| `build_argv(id, values)` | 校验并生成 `vbuilder.desktop.panels.command/1`：`ok`、`argv` 数组、`command` 文本、错误信息 |
| `workspace_target(id)` / `dock_side(id)` / `dock_target_valid(id)` / `dock_map()` | `WorkspaceLayout` 面板与停靠方向映射；`dock_map()` 返回 `vbuilder.desktop.panels.docks/1` 的 `entries` |

`search("", ctx)` 返回全部 17 个面板；搜索词按空格拆分并沿用注册表对 ID、标题、说明、分类、文档路径、快捷键与 CLI 用法的匹配。查询 `tool` 也会命中全部工具条目。

### 面板状态

`DesktopPanels.create()` 返回 `State`，用于维护打开列表、活动面板、每个面板的字段值与最近一次解析结果：

- `open_panel(id)`、`close_panel(id)`、`close_active()`、`activate(id)`、`is_open(id)`、`open_ids()`、`current()`、`reset()`；
- `values_for(id)`、`value(id, name)`、`set_panel_value(id, name, value)`、`set_value(name, value)`（操作活动面板，未知字段拒绝）；
- `validate_panel(id)`、`validate_active()`、`resolve_panel(id)`、`resolve_active()`（成功后更新 `command`/`argv`，失败写入 `notice`）；
- `search(query, ctx)`、`availability(id, ctx)`、`state_json()`（`vbuilder.desktop.panels.state/1`，初始状态确定性）。

打开顺序保留插入顺序；关闭活动面板会回退到仍打开列表中的最后一个面板，列表为空时 `active` 为空串。字段值按面板隔离保存。

## 17 个工具面板

| 面板 ID | 标题 | 分类 | WorkspaceLayout 目标 | 字段（按 argv 顺序） |
|---|---|---|---|---|
| `delivery.model` | Delivery Model | delivery | inspector | `file*`、`path`（`--path`）、`format`（`--format`） |
| `assets.capabilities` | Asset Capabilities | assets | inspector | 无 |
| `assets.import` | Import Asset | assets | inspector | `file*`、`format`（`--format`）、`output`（`--mesh-out`，`.glb`） |
| `assets.reimport` | Reimport Merge | assets | inspector | `local*`、`previous*`、`incoming*`、`apply`（`--apply`） |
| `geometry.holes` | Polygon Holes | geometry | inspector | `file*`、`fix`（`--fix`） |
| `geometry.retopo` | Retopo Draft | geometry | inspector | `draft*`、`reference`（`--reference`）、`part`（`--part`，需要 `reference`）、`output`（`-o`） |
| `geometry.branch` | Branch Topology | geometry | inspector | `spec*` |
| `geometry.rebuild` | Part Rebuild | geometry | inspector | `prior*`、`candidate*`、`request*` |
| `anim.face-presets` | Face Presets | animation | timeline | 无 |
| `anim.face-eval` | Face Eval | animation | timeline | `binding*`、`values*` |
| `anim.lip-sync` | Lip Sync | animation | timeline | `timing*`、`binding*`、`body*`、`offset`（`--offset-frames`）、`output*`（`-o`） |
| `anim.autokey` | Auto Key | animation | timeline | `prev*`、`next*`、`frame*`（`--frame`，0..10000000）、`forced`（`--forced`）、`tracks`（`--tracks`） |
| `anim.remap` | Time Remap | animation | timeline | `clip*`、`curve*`、`apply`（`--apply`） |
| `views.repair` | Texture Repair | views | uv_tools | `file*`、`output`（`-o`，`.png`） |
| `viewport.quad` | Quad Viewport | viewport | viewport | `file*`、`apply`（`--apply`） |
| `viewport.cache` | Viewport Cache | viewport | viewport | `file*`、`disable_cache`（`--disable-cache`） |
| `studio.props` | Multi Props | studio | inspector | `mode*`（`probe`/`apply`，默认 `probe`）、`state*`、`selection*`（probe）、`properties*`（probe）、`units`（probe）、`request*`（apply） |

带 `*` 为必填。`workspace_panel` 只会映射到 `WorkspaceLayout.panel_ids()` 中已有的面板（`inspector`、`timeline`、`uv_tools`、`viewport`）；工具面板本身不修改 `vbuilder.layouts/1` 布局树，`dock_map()` 供宿主面板定位使用，并通过 `dock_target_valid` 校验。

## 字段校验与 argv 生成

`build_argv(id, values)` 接收字段值对象（键为字段 `name`，值通常为字符串；`bool` 与 `int` 字段也接受 JSON 布尔/整数）：

- 未知字段、未知面板分别返回 `E_USAGE`（带 `field`）与 `E_NOT_FOUND`；`values` 不是对象时返回 `E_USAGE`。
- `studio.props` 先确定 `mode`（缺省 `probe`）；不属于当前模式的非空字段会被拒绝（例如 apply 模式下传入 `selection`）。
- 路径字段必须是相对路径（仓库/工程内路径）：拒绝绝对路径、Windows 盘符、`~`、URL、`..`、控制字符、首尾空白、以 `-` 开头、过长路径以及 `token=`/`password=`/`secret=` 等敏感片段；扩展名按字段白名单校验（`.json`、`.glb`、`.vbuilder`、`.png` 或导入资产格式集合）。
- 枚举字段必须精确匹配候选值；整数字段要求 JSON 整数并落在 `min..max`；布尔字段只接受 `true`/`false`（或 JSON 布尔）；`--forced` 接受内联 JSON 数组（用 `JsonGuard` 校验）或相对 `.json` 文件路径。
- 交叉规则：`delivery.model` 的 `--path` 与 `--format` 互斥；`geometry.retopo` 的 `part` 需要同时提供 `reference`。
- 生成的 `argv` 依次为 `vbuilder-cli`、按 `.` 拆分的操作 ID（例如 `studio`、`props`）、按 `fields` 顺序排列的位置参数/选项、始终附加 `--json`。布尔字段仅在为 `true` 时出现对应开关。
- `command` 是安全引用后的可复制命令行（含空格或引号的参数用 JSON 引号包裹），只是数据文本，不经过 shell 执行。

示例：

```json
{
  "schema": "vbuilder.desktop.panels.command/1",
  "ok": true,
  "panel": "delivery.model",
  "operation": "delivery.model",
  "argv": ["vbuilder-cli", "delivery", "model", "build/model.json", "--path", "animated", "--json"],
  "command": "vbuilder-cli delivery model build/model.json --path animated --json"
}
```

## StudioUi 命令面板与 Tools 面板

在桌面编辑器中按 **Ctrl+Shift+P** 打开命令搜索后：

- `matches()` 保留最近动作与键位动作匹配，并通过 `DesktopPanels.search` / `OperationRegistry.search` 追加匹配的工具面板 ID；输入 `delivery`、`holes`、`viewport cache`、`docs/quad-view` 等都可发现。
- 列表中的工具行标记为 `Tools`，提示行显示文档路径；选中后不会触发键位动作，而是打开紧凑的 **Tools** 对话框并保持面板打开状态。
- Tools 对话框显示面板标题/ID、操作元数据、分类、effect、文档路径、示例命令、WorkspaceLayout 目标、注册表可用性与原因、字段列表与当前值，以及解析后的命令/提示。
- 按钮语义：**Back** 返回 Commands（面板保持打开）；**Resolve**（Enter）校验字段并生成命令；**Copy**（Ctrl+C）将命令放入 `tool_clip` 并显示 `Copied command: ...` 提示；**Close**（Esc）关闭活动面板与对话框，活动面板回退到剩余打开面板。Backspace 在 Tools 对话框中等价于 Back。
- 桌面 UI 目前不直接启动 `vbuilder-cli` 子进程：它只暴露解析后的命令和复制/提示语义；需要真正执行时请复制命令到终端。`StudioUi` 新增 `tool_context()`、`open_tool(id)`、`tool_panel()`、`tool_set(name, value)`、`tool_resolve()`、`tool_command()`、`tool_copy()`、`tool_back()`、`tool_close()`，状态字段为 `desk` 与 `tool_clip`。

## 统一任务/错误中心（TaskCenter，VB-099）

`DesktopPanels.task_center()` 返回 `TaskCenter`，把桌面长任务和错误入口统一为纯数据状态（schema `vbuilder.desktop.tasks/1`）：

- **数据来源**：`track_build(dir,id)` 调用 `BuildJobs.control("progress")` 读取 job 状态；`scan_recovery(project)` 调用 `ProjectRecovery.scan`；`scan_plugins(root)` 调用 `PluginTask.list_tasks`；`add_local` 登记不阻塞主窗口的本地任务/失败条目（可带 `failed_part` 与诊断 JSON）。
- **操作**：`cancel(key)` 对 build 调用 `BuildJobs.control("cancel")`、对 plugin 调用 `PluginTask.request_cancel`、对可取消本地任务直接置 canceled；`recover(key)` 对 plugin 调用 `PluginTask.recover`、对 recovery 调用 `ProjectRecovery.cleanup`（build 续跑需计划参数，返回明确提示）、本地任务置 recovered；`select(key)`、`item_json(key)`、`snapshot()`。
- **结构化诊断**：`copy_diagnostics(key)` 生成 `vbuilder.desktop.tasks.diagnostics/1`（key/kind/state/phase/failed_part/message/diagnostics）写入 `clipboard`；`failed_part_of(key)` 供宿主跳转到出错部件。
- **StudioUi 接线**：`open_tasks`/`close_tasks`/`task_snapshot`/`task_select`/`task_cancel`/`task_recover`/`task_jump`/`task_copy`/`task_sync_draft`；`task_jump` 按零件名或路径片段选中场景零件并滚动场景树，`task_sync_draft` 登记 EditorState 恢复草稿；`draw` 在 `task_open` 时绘制任务面板（进度条、状态、Cancel/Recover/Jump/Copy/Close 按钮），Esc 关闭，模态期间阻止视口点击穿透。
- **诚实边界**：TaskCenter 只读取/推进已有文件协议，不自行创建后台线程或执行构建/插件子进程；进度刷新由调用方或 GUI 轮询触发。

## 验证

```powershell
$w = & ./scripts/resolve-wang.ps1
& $w check src/main.wang
& $w check src/gui.wang
& $w test tests/desktop_panels.test.wang --native
& $w test tests/desktop_ui_advanced.test.wang --native
& $w test tests/studio.test.wang --native
pwsh -NoProfile -File ./scripts/test-editor-core.ps1 -Binary ./build/bin/vbuilder-cli.exe
```