# 问题复现包

`vbuilder studio repro` 只预览用户明确选择的内容。无参数时，`package` 仅包含
`{"schema":"vbuilder.repro/1"}`。不扫描工程目录、不加载 Studio 偏好、不收集机器信息或环境变量，也不联网或上传。

## 先预览，再决定是否分享

先把问题缩减到一个可独立运行的小场景。假设已有 `tiny.vbuilder` 和该场景的
`verify --json` 报告 `issue.json`，在 PowerShell 7 中：

```powershell
$pick = @('studio','repro','--scene','tiny.vbuilder','--include-version',
          '--params','{"command":"verify","strict":true}','--log','issue.json','--json')
$preview = & vbuilder @pick | ConvertFrom-Json
if (!$preview.ok) { throw $preview.error }
$preview.package | ConvertTo-Json -Depth 10
```

确认尺寸、结构和错误位置都可以公开之后，再单独运行：

```powershell
& vbuilder @pick --expect-source $preview.source_sha256 -o issue.repro.json
```

只输出一个新的 `.repro.json` 文件，父目录必须存在。不接受空包，不覆盖已有文件。
预览返回的 `source_sha256` 只绑定**脱敏后的内容**，不携带原文件指纹；选择或可见内容改变时须重新预览。
成功写入的内容恰为 `package`，不含命令行、源文件名和目标路径。失败也不会返回原始输入或错误文本。

## 可选内容

| 选项 | 保留内容与限制 |
|---|---|
| `--include-version` | 当前 CLI 与 vbuilder-pipe 版本，不取系统、账号或安装路径。 |
| `--scene FILE.vbuilder` | 一个本地普通文本文件，最多 8 KiB、128 行、每行 1 KiB、512 个词元、12 层括号。仅支持自包含的基础几何、变换、布尔运算、内置材质和检查等白名单子集。最多 8 个带引号的零件、32 个 let，名称依序替换为 part1、v1 等。删除注释，保留行序，规范空格；十进制数最多 7 位整数和 6 位小数。拒绝自由字符串、外部导入、网格快照或未知操作。只解析重建后的语法，不执行场景。 |
| `--params JSON` | 最多 1 KiB，必须指定 `command` 为 verify、eval 或 trace，可选布尔 `strict`。eval、trace 还接受 `view`（iso、front、back、left、right、top、bottom、quad）、1–8192 的整数 `width` 和 `height`、0–8192 的整数 `until_stage`。拒绝其他键、路径和自由命令。 |
| `--log FILE.json` | 最多 256 KiB，仅接受单个 vbuilder.verify/1 或 vbuilder.report/1 对象。只留类型、成败、白名单错误码、范围内的行列号及前 32 个警告码。未知码归为 E_OTHER 或 W_OTHER。日志消息、提示、零件名、输出清单等一律不复制。不接受终端原始日志。 |

每种选择最多一次。不接受网络共享路径、URL 或作为输入的符号链接。
不支持的场景请先移除附件或改成独立示例；诊断与场景由用户配对，工具不执行或确认故障。
脱敏不等于去除几何知识产权，**精确尺寸、形状、数值和参数仍会保留**。若这些也敏感，请省略场景或换用示意尺寸。

接收方应先阅读 JSON，在空目录将 `scene` 字段的解码文本另存为 `.vbuilder`，
按 `parameters` 手工选择命令和选项复现。例如上例使用
`vbuilder verify tiny.vbuilder --strict --json`。不要将他人提供的 JSON 当作 shell 命令执行。
原报告的行列号指向原始输入，重排空格或匿名化后列号可能不同。
