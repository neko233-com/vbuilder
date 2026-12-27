# Studio 文案覆盖扫描

```powershell
$r = vbuilder-cli studio audit labels src/StudioUi.wang --json | ConvertFrom-Json
if (-not $r.ok) { throw $r.error }
$r.missing | Format-Table line,column,kind,label,key,reason
if ($r.template_count) {
    $r.template | ConvertTo-Json -Depth 8 | Set-Content build/studio-missing.json -Encoding utf8
}
```

每次只读一个 UTF-8 的 `.wang` 源文件，不运行代码、不跟随 import、不改语言包或首选项。也可分别扫描 `src/GuiApp.wang`、`src/EditorState.wang` 和其他面板源文件。仍以中文为默认语言，桌面人工验收时切到英文核对实际布局和文案。

返回 `vbuilder.labels.audit/1`。`ok` 表示扫描是否成功，覆盖门禁应检查 **`ok && complete`**。失败返回 `error`，不提供可能不完整的模板。输入上限为 4 MiB、30 万词元，单次最多报告 8192 个缺项位置、2048 个待补键。

- `total`、`registered`、`missing_count` 以源码字面量位置计数。重复的字面量分别定位；同一个局部变量被多个控件使用时只统计它的定义位置。位置 `line`、`column` 从 1 开始，按 Unicode 码点计列，指向普通字符串的开引号或原始字符串的 r。
- `missing[]` 以源码顺序列出位置、控件或赋值类型 `kind`、原文 `label`、语言包键 `key` 和原因 `reason`。按 `StudioPacks.message_id` 把点转换为下划线，与 `StudioDefaults.chinese()` 的标准键比对。未登记项为 `unregistered`。同一文件内两种原文折叠到同一键，或键含左方括号、文案长于 500 字符时需要人工处理，不自动加入模板。
- `template.strings` 用原始文案作待翻译的值，按键去重，`template_count` 是其条数。模板是增量而非可直接替换内置词表的完整语言包。先把新增标准键及中文译文登记到 `StudioDefaults.chinese()`，再合并到各语言包并用 `studio audit locale FILE.json` 检查翻译覆盖和占位符。

## 扫描边界

识别按钮、页签、菜单、标题、面板、提示、对话框、文本、`tr` 等调用的首个完整参数，`meter` 的第三个参数，以及 `status`、`notice`、`dialog`、`error` 等赋值和 `disabled` 返回的字面量。支持普通与原始字符串、局部字面量变量、条件分支中的直接赋值，以及 `tabs.Get(i)` 一类静态字符串数组引用。忽略注释、空值、纯 ASCII 数字或符号、比较表达式和动态拼接片段；拼接中独立的 `tr("…")` 仍会识别。

这是面向现有 GUI 命名习惯的词法检查，不是 Wang 编译器或控制流分析器。无法解析任意包装函数、复杂下标、跨函数数据流或运行时生成的错误信息，分支会保守合并。登记过键也不证明运行时使用了翻译，例如 `raw` 直接绘制文本。仍需在实际窗口检查语言切换、菜单与对话框、回退文本及截断。
