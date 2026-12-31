# 模型制作手册

在仓库根目录用 PowerShell 7 运行。需要当前版本的 vbuilder-cli、Wang、可用 GPU 和 Edge 或 Chrome。通过 -Browser 指定其他 Chromium 可执行文件。单模型与清单入口共用同一个排版器。

```powershell
./scripts/model-book.ps1 -Scene examples/bracket.vbuilder -Name 支架 -Type mechanical -Views 7 -Output build/bracket-book
./scripts/model-book.ps1 -Collection examples/model-book.json -Output build/game-book
```

清单示例见 [model-book.json](../../examples/model-book.json)。scene 为相对仓库根目录的 .vbuilder，look 选 cel 或 material。name 最长 20 字，brief 最长 120 字。类别在 [types.txt](types.txt)，小写新类别保留原名称并用 general 的检查方法。-Views 选 5、7 或 9。额外的两张装配图使用倾斜镜头，分件图将部件中心相对整体中心的向量放大到 1.64 倍。此操作保持各件大小，不模拟实际拆卸顺序。单件改画线框。

打开 Model-Book.pdf 或 index.html。M1 等目录保存源脚本副本、静态 GLB、几何与回读报告。index.jsonl 每条记录有页码、用途和校验依据。部件记录带原始尺寸、拓扑与材质。文件路径按手册输出目录解析，source 和 orbit 里的运行路径按仓库根目录解析。生成器不从图片猜出尺寸。对外分享前先确认各自的资产许可。

```powershell
$w = & ./scripts/resolve-wang.ps1
& $w run skills/skill-character-3d/scripts/cards.wang -- build/game-book/index.jsonl M1-3
```

Wang 1.1.0 下独立制图程序的 GPU 调用依赖 Ptr.CallI32，使用应用配置 1，排版默认 0。脚本尊重显式设置，失败不会改用其他配置。独立检查与源模型导出只覆盖静态几何，蒙皮和动态场景需要各自的运行记录。
