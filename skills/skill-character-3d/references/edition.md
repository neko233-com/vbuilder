# 阅读与维护

题材与分件查阅方式参考 [CheshireMew/character-3d](https://github.com/CheshireMew/character-3d)。页码对应[夜希示例手册](https://github.com/CheshireMew/character-3d/blob/main/examples/nyxie/nyxie-ai-modeling-guide.pdf)的神态与衣饰增订版，按 [129 页索引](https://github.com/CheshireMew/character-3d/blob/main/examples/nyxie/nyxie-ai-modeling-guide.index.json)核对。上游将示例手册与角色美术排除在 MPL 之外。本包是面向 vbuilder 的主题提炼和操作建议，不是逐字转录、角色授权或上游实现。不要把原图、个案参数或私有项目记录打进公共 Skill。

## 离线浏览

从项目根用 PowerShell 7 执行，Wang 需使用已验证的编译器。只读笔记或建模不需要构建 HTML。将整个技能放到 .agents/skills 后相应替换第一行路径。

```powershell
$s = 'skills/skill-character-3d'
$w = $env:WANG_EXE
if (!$w) { throw '请指定已验证的 WANG_EXE' }
New-Item -ItemType Directory -Force build/character-guide | Out-Null
$pdf = 'build/character-guide/reference.pdf'
if ((Test-Path -LiteralPath $pdf) -and (Get-FileHash -LiteralPath $pdf).Hash -ne 'a6a6413fe6e32dae85e2abcc2d560603d5052ee4238107c8e8aecb3a77787619') { throw '手册版本不匹配' }
& $w run "$s/scripts/guide.wang" -- $s build/character-guide/index.html
if ($LASTEXITCODE) { throw '生成失败' }
```

打开 build/character-guide/index.html。需要对照原图时，将自己有权使用的同版 PDF 作为 reference.pdf 放到输出旁，**再生成**。先用 Get-FileHash 核对 SHA-256 为 a6a6413fe6e32dae85e2abcc2d560603d5052ee4238107c8e8aecb3a77787619；不符就不要套用本版页号。点击页号让浏览器内置阅读器定位；不支持内嵌 PDF 时单独打开按页码查。无 PDF 时只显示笔记与页号。生成过程不联网。

## 本地另拆 Markdown（可选）

仅针对自己有转换权限的 PDF，使用 Poppler 的 pdftotext 和 [拆页器](../scripts/pages.wang)，不要求是上述版本。分页保留布局文本、上页/下页和目录，不转录图片，不做 OCR。复杂图表应对照原页；扫描页会标为待看图。输出到新目录，不要随技能分发。

```powershell
$d = 'build/guide-' + [guid]::NewGuid().ToString('N')
New-Item -ItemType Directory $d | Out-Null
pdftotext -layout -enc UTF-8 -eol unix my-guide.pdf "$d/pages.txt"
if ($LASTEXITCODE) { throw 'PDF 文本提取失败' }
& $w run "$s/scripts/pages.wang" -- "$d/pages.txt" "$d/pages"
if ($LASTEXITCODE) { throw '拆页失败' }
```

## 维护关系

在[入口](../SKILL.md)表格中每个主题只列一次。主题首行为一级标题，小节用「## 起页-末页 · 任务」或单页，不重不漏；正文按段落写，末行「关联：」链接相邻主题和入口。[生成器](../scripts/guide.wang)按入口顺序读取，复用相同关联并检查页码。新增独立于手册的配方放在表外，不杜撰页码。替换版本时重新核对主题与页码、摘要和总页数。
