# 桌面工作区快捷操作（vbuilder.workspace-shortcuts/1）

统一、确定性的桌面工作区快捷操作目录，覆盖全部 10 个工作区：`modeling`、`level`、`uv`、`rig`、`animation`、`curves`、`sculpt`、`weights`、`nodes`、`render`。目录由 `src/OperationRegistry.wang` 定义，`src/DesktopPanels.wang` 提供纯数据查询，`src/StudioUi.wang` 负责执行并接入既有快捷键分发。

## 目录结构

- `schema`：`vbuilder.workspace-shortcuts/1`
- 每条动作字段：`workspace`、`chord`、`action`、`label_key`、`title`（默认英文）、`command`
- `command` 必须是 OperationRegistry 中已登记的操作，且带有 `menu` + `shortcut` 通道；目录中的工作区绑定同时写入该操作的 `workspace_shortcuts` 字段，便于命令搜索与发现。
- `label_key` 为稳定消息 ID（例如 `ws.modeling.fit` → 语言包键 `ws_modeling_fit`，按 `StudioPacks.message_id` 把 `.` 替换为 `_`）。未提供语言包条目时显示默认英文 `title`。

## 工作区动作与键位

所有键位采用 `Ctrl+Shift+<key>` 规范字符串，与 `StudioDefaults.chord(code, ctrl, shift)` 输出一致，不与任何内置键位预设（`vbuilder`、`blender`、`maya`、`max`、`cinema`、`unity`、`unreal`）或 GUI 预留键位（`Ctrl+Shift+I/C/V/Q/M/B/R`、`Ctrl+F`、`Ctrl+A/C/V`、`Ctrl+Enter`、`Esc`）冲突，也不在目录内部重复。

| 工作区 | 快捷键 | 动作 ID | label_key | 默认英文标题 | command |
|---|---|---|---|---|---|
| modeling | Ctrl+Shift+1 | modeling.fit | ws.modeling.fit | Fit viewport | fit |
| modeling | Ctrl+Shift+D | modeling.duplicate | ws.modeling.duplicate | Duplicate selection | duplicate |
| modeling | Ctrl+Shift+G | modeling.grid | ws.modeling.grid | Toggle grid | grid |
| level | Ctrl+Shift+2 | level.fit | ws.level.fit | Frame level | fit |
| level | Ctrl+Shift+L | level.isolate | ws.level.isolate | Isolate selection | isolate |
| level | Ctrl+Shift+N | level.save | ws.level.save | Save level | save |
| uv | Ctrl+Shift+3 | uv.material | ws.uv.material | Material preview | material |
| uv | Ctrl+Shift+U | uv.shade | ws.uv.shade | Cycle shading | shade |
| uv | Ctrl+Shift+E | uv.export | ws.uv.export | Export UV asset | export |
| rig | Ctrl+Shift+4 | rig.focus | ws.rig.focus | Toggle focus | focus |
| rig | Ctrl+Shift+O | rig.top | ws.rig.top | Top view | top |
| rig | Ctrl+Shift+T | rig.bones | ws.rig.bones | Toggle bones | bones |
| animation | Ctrl+Shift+5 | animation.play | ws.animation.play | Play / pause | play |
| animation | Ctrl+Shift+J | animation.undo | ws.animation.undo | Undo key | undo |
| animation | Ctrl+Shift+H | animation.search | ws.animation.search | Search motions | search |
| curves | Ctrl+Shift+6 | curves.front | ws.curves.front | Front view | front |
| curves | Ctrl+Shift+Num1 | curves.right | ws.curves.right | Right view | right |
| curves | Ctrl+Shift+F | curves.fit | ws.curves.fit | Frame curves | fit |
| sculpt | Ctrl+Shift+7 | sculpt.studio | ws.sculpt.studio | Studio shading | studio |
| sculpt | Ctrl+Shift+Num2 | sculpt.projection | ws.sculpt.projection | Toggle projection | projection |
| sculpt | Ctrl+Shift+W | sculpt.select | ws.sculpt.select | Select tool | select |
| weights | Ctrl+Shift+8 | weights.wire | ws.weights.wire | Wire shading | wire |
| weights | Ctrl+Shift+Num3 | weights.solid | ws.weights.solid | Solid shading | solid |
| weights | Ctrl+Shift+X | weights.undo | ws.weights.undo | Undo weight stroke | undo |
| nodes | Ctrl+Shift+9 | nodes.commands | ws.nodes.commands | Command palette | commands |
| nodes | Ctrl+Shift+Num4 | nodes.search | ws.nodes.search | Search commands | search |
| nodes | Ctrl+Shift+K | nodes.save | ws.nodes.save | Save node graph | save |
| render | Ctrl+Shift+0 | render.evaluate | ws.render.evaluate | Evaluate script | evaluate |
| render | Ctrl+Shift+Num5 | render.settings | ws.render.settings | Preferences | settings |
| render | Ctrl+Shift+Num6 | render.export | ws.render.export | Export render | export |

## 查询、分发与冲突拒绝

- `DesktopPanels.shortcuts(workspace)` / `DesktopPanels.workspace_shortcuts(workspace)`：返回该工作区的动作数组与完整目录字段；未知工作区返回 `ok:false`、`code:"E_UNKNOWN_WORKSPACE"`。
- `DesktopPanels.resolve_shortcut(workspace, chord)`：解析为 `action`、`label_key`、`title`、`command`；未知工作区返回 `E_UNKNOWN_WORKSPACE`，未知键位返回 `E_UNKNOWN_CHORD`，目录存在冲突时返回 `E_CHORD_COLLISION`。
- `OperationRegistry.workspace_shortcuts(keymap)` 与 `validate_workspace_shortcuts(rows, keymap)`：检查目录内重复键位、与所有预设/GUI 预留键位的冲突，以及 10 个工作区是否齐全，冲突记录在 `collisions`。
- `OperationRegistry.register_workspace_shortcut(existing, addition)` / `StudioUi.register_shortcut(addition)`：纯数据注册，发现重复或预留键位时拒绝并返回 `E_DUPLICATE_CHORD` / `E_CHORD_COLLISION`；未知命令返回 `E_UNKNOWN_COMMAND`。
- `StudioUi.shortcuts(workspace)` 与 `StudioUi.dispatch_shortcut(workspace, chord)`：后者进入指定工作区后执行已登记命令，返回结构化结果（`ok`、`dispatched`、`workspace`、`chord`、`action`、`command`、`label_key`、`title`、`status`）。
- `StudioUi.shortcut(code, ctrl, shift, input)`：原有预设键位（`prefs.action(chord) != ""`）及 `Ctrl+Shift+I/V` 等硬编码处理优先执行；仅当 chord 未被预设占用时才按当前活动工作区解析此目录，避免覆盖既有快捷键。

## 验证范围与诚实说明

`tests/workspace_shortcuts.test.wang` 以原生模式（`wang test ... --native`）验证：10 个工作区均有动作、命令在 OperationRegistry 中以 `menu` + `shortcut` 通道登记、键位在全部预设与活动 keymap 中唯一、`StudioUi.dispatch_shortcut` 在多个工作区执行代表性动作、`StudioUi.shortcut` 接线不遮蔽既有键位，以及未知工作区/未知键位/重复与预留键位冲突的拒绝。

**尚未自动化**：不同 DPI 缩放、真实窗口/显卡上下文、物理键盘布局与非英文输入法下的按键映射，以及菜单/工具栏的可视化排布未做真机自动验收；本目录与测试仅覆盖无窗口的确定性数据、状态与分发逻辑。
