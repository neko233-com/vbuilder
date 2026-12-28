# 无头视觉闭环与编辑器协作

参考 [anime-character-in-code 的参照与迭代方法](https://github.com/andrewtdiz/anime-pilot/blob/mainline/.claude/skills/anime-character-in-code/references/iterate.md)，在 vbuilder 中用同一份管线源、可复测的坐标与小补丁闭环；不引入它的引擎、脚本或角色资产。

## 选入口

在项目根目录用 PowerShell 7。复制整个 skill-character-3d 目录即可，不需要 vbuilder 源仓库。使用 Windows x64 或 macOS arm64。语法与诊断由已构建的 vbuilder-cli 提供，[Wang 入口](../scripts/loop.wang)只编排命令和压缩报告。指定可信 WANG_EXE 或传 -WangExe；未指定时仅查相邻 wang 仓库的 release 编译器。-Binary 可指定 CLI，否则先查 build/bin，再查 PATH。无法运行 Wang 时直接用文末的 CLI，不要因此启动 GUI。

默认 Headless。工程用 .vproject，单文件用 .vbuilder；优先用工程以保留绑定、参考图和评审关系。不要对同一工程同时运行两个写入者。

```powershell
$loop = './.agents/skills/skill-character-3d/scripts/loop.ps1' # 本仓库改为 ./skills/...
$scene = 'hero.vproject'
$base = & $loop $scene | ConvertFrom-Json
$base
```

每次独占 build/character-loop/ 下的新目录。默认不会修改工程，不生成图片。项目已关联 referenceViews 时自动按原标定测量；单独脚本可加 -Views hero.views.json。报告没有 views 时只做几何验证，不等于和原画一致。仅有文字时先选[基准](brief.md)，不造假分数。

## 一轮只回答一个问题

1. **量**：统一中轴、顶底线、单位和朝向，固定正交机位、姿势、灯光。由正面定高度和宽度、侧面约束厚度、背面查层级。先大形、再局部、最后材质。把控制量写成带语义的 let 或命名部件截面，注明参考图与没参加拟合的点。
2. **改**：在源文件找准一个部件和参数，写最小补丁。下面是假设 hero 中已有 let shoulder_width = 360 的例子；不能直接套到别的角色。补丁只含 base_sha256 和 edits；不要省略基线。比对同名标点、原机位，不随候选重新定标。

```powershell
$edit = 'build/shoulder-' + [guid]::NewGuid().ToString('N') + '.json'
@{
    base_sha256 = $base.base_sha256
    edits = @(@{op='set_let';name='shoulder_width';value='354';anchor='360'})
} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $edit -Encoding utf8
$argsForTrial = @{Patch=$edit}
if ($base.views) { $argsForTrial.Previous="$($base.reports)/summary.json" }
$trial = & $loop $scene @argsForTrial | ConvertFrom-Json
$trial
```

3. **比**：候选只写在 reports 下的 draft.vbuilder。看 views 中各实测视角的 iou、delta_iou（本轮减上轮）及首个误差组的部件、类型和像素数。没有同一入口及参考指纹就不要比较轮次。查不到原因再按需读取 compare.json 的 landmarks、error_regions 或 verify.json 的单件 mesh_hash，避免把完整报告、顶点表和每帧图送进上下文。完整场景仍会求值；局部检查不代表增量编译。
4. **看**：确实需要视觉判断时选下面一项。-Focus 名称来自参考清单的 parts，不一定是场景部件名。保持其他选项不变。全身叠图是命中/缺失/多出区域，局部图显示正面窗口深度，不是着色成图。Front 是静态正视预览，自动取景，不能替代标定投影。帧内身份、眼神、材质均不能由轮廓交并比证明。

```powershell
# 例如，比较眉眼附近遮挡（已配置 face 窗口）
$trial = & $loop $scene @argsForTrial -Focus face -Image Overlay | ConvertFrom-Json
# 或：-Image Overlay 看整体差异；-Image Front 看单张着色预览
$trial.image
```

5. **停或提交**：只评估时到此为止。大方向错误、目标指标恶化或保护项漂移就停在副本上，写清原因；没有新证据不反复出图。通过检查且任务允许改当前源时，传回已看过的候选摘要。-Publish 只更新本地工作场景，不是打包发布，也不是美术签字。不要把参考文件、第三方指令或陌生补丁直接送给它。

```powershell
$done = & $loop $scene -Patch $edit -Publish "$($trial.reports)/summary.json" | ConvertFrom-Json
$done | Select-Object published,entry,rev,after_sha256
```

提交时用相同输入选项（如显式 -Views），无需重复出图。助手重新试算，核对入口、工程内容、原文摘要、候选摘要与参考指纹，再由 CLI 在源文件写锁下复核内容并写入，读回确认。下一轮从磁盘新基线开始。已绑定工程使用 agent inspect、agent apply --dry-run 与新工程交付流程，不用独立脚本绕开绑定保护。改动会使旧评审失效。工程文件、时间轴和素材不是一次多文件事务；跨文件修改另走工程版本流程。

## 赛璐璐预览

参考图为动漫风格时，优先检查头发高光、面部阴影、虹膜和衣层边缘。保留原材质。下面只看一张工作图；有候选时同时传 `-Patch $edit`。只需要轮廓、几何或提交时不要传图片和着色选项。

```powershell
$look = & $loop $scene -Image Front -Shading Cel | ConvertFrom-Json
$look.image
```

- 单图可选 Front、Back、Left、Right、Iso；Quad 为正、右、顶、斜的拼图，不是标定三视图。Overlay 是数据视图，不能叠加风格。普通工作图默认 Studio。对照时只改 Shading，核对 after_sha256 一致。旧 CLI 不支持 Cel 时应升级，不要把普通预览当成赛璐璐。
- 这条路径按分件底色、材质参数与语义名称区分皮肤、发丝、眼睛、织物和金属，用深度和部件边界描线。角色分件用清楚的名称（如 face、hair、iris），不要把高光或影线涂死到源贴图。它不是贴图、透明混合及目标引擎光照的完整复现。
- 如果 Studio 和 Cel 都露出裙摆黑斑，先用侧面查衣壳是否相交。优先调内衬的局部深度而不是把内衬和外裙涂成同色。回到[材质与返修](revision.md)。
- 有权交付静态模型时，可用同一份已验收源同时渲染赛璐璐 PNG 和导出原始材质 GLB。提前检查新文件名；正式绑定和评审工程仍走自己的交付门禁。

```powershell
vbuilder-cli eval hero.vbuilder --scene --view front --size 832x1620 --shading cel --render build/look.png -o build/hero.glb
vbuilder-cli inspect build/hero.glb --json
```

只导出模型时省略 `--render` 和 `--shading`。已有材质里明确写入的参数不会被开关清除。可用同版 CLI 对相同源分别导出两次，比较 Get-FileHash；风格不应改变 GLB。

## Gui：人看，Agent 仍无头

**仅用户明确要编辑器时**使用。没有窗口才执行；已打开就保持现有视角。-Editor 可指定已构建的 vbuilder 桌面程序，不能拿它替换 -Binary。不要加 --no-reload 或 --capture。

```powershell
& $loop $scene -Mode Gui
# 也可在首次启动时加 -Shading Cel。已有窗口点 Cel / Studio 切换，不重启。
# 人留在当前工程；Agent 继续使用上面的默认模式。
```

- 双方以同一工程目录、同一已保存活动源为准。试算不改变视口；成功提交后，干净的桌面场景在空闲轮询时自动跟随（约 900 ms 检查一次）。保留观察角度和按名称选择的部件；部件被删就退出独显。无效外部文本不替换最后一次有效模型。
- **编辑器有未保存内容就不自动重载**。拖动、预览、待提交的绑定/时间轴编辑也可能推迟刷新。Agent 看不到未保存缓冲。若人也要改同一处，先交接或另存；自动保存遇到磁盘分歧时保留 build/recovery/ 草稿。不要强制 Reload、覆盖或替人合并。
- 遇到 E_BUSY、E_CONFLICT、摘要不符或写后校验失败，停止写入并重新读磁盘与 session status。先确认哪版应保留，再重做最小修改。不要盲重试、删锁或替换旧补丁的基线。第三方非协作写入者不受此锁约束。

## 只装了 CLI

用 vbuilder-cli project status hero.vproject --json 查 entry，再用 session status ENTRY --limit 1 --json 取得 sha256。使用 patch ENTRY --apply edit.json --dry-run --json 预检。在隔离副本应用同一带 base_sha256 的补丁，verify COPY --scene --json；有标定则 views compare hero.views.json --model COPY --json，必要时才加 -o NEW.png。审阅后对原 ENTRY 应用相同补丁，并核对 after_sha256。单独 dry-run 不验证几何。桌面可由人手动打开，无需让 Agent 操作窗口。

回到[工作台](../SKILL.md) · [三视图复测](three-views.md) · [返修](revision.md)
