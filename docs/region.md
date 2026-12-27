# 局部改模：只拉长露弥帽上的白羽

白羽和几束头发共用 `lune_head_hairSilk` 分层，不能直接平移整层。用 [选区配方](../examples/characters/lune.region.json) 找到羽尖，限制到它的索引连通岛，给羽根留下平滑过渡。原 [角色脚本](../examples/characters/lune.vbuilder) 不会被改写。当前样例在 820 个顶点中移动 57 个，最大位移约 41.23 mm，其余 763 个顶点与另外 73 层保持不变。

## Agent 工作流

在仓库根目录用 PowerShell 7 执行。发布前检查两个哈希及选区上限；使用每次运行独占的新输出路径。

```powershell
$cli = './build/bin/vbuilder-cli'
$src = 'examples/characters/lune.vbuilder'
$brush = @('--recipe','examples/characters/lune.region.json','--max-vertices','64')
$hit = & $cli region probe $src @brush --vertices --json | ConvertFrom-Json
if (!$hit.ok) { throw $hit.error }

$guard = @('--expect',$hit.mesh_hash,'--expect-source',$hit.source_sha256)
$plan = & $cli region apply $src @brush @guard --dry-run --json | ConvertFrom-Json
if (!$plan.ok) { throw $plan.error }
$plan | Select-Object part,moved_vertices,max_displacement,unchanged_parts,stage

$out = 'build/variants/lune-feather-' + [guid]::NewGuid().ToString('N') + '.vbuilder'
$done = & $cli region apply $src @brush @guard -o $out --json | ConvertFrom-Json
if (!$done.ok) { throw $done.error }
if ($plan.after_sha256 -ne $done.after_sha256) { throw 'Recipe or result changed since dry run' }
& $cli verify $out --scene --json
& $cli anim bake $out --anim idle -o "$out.glb" --json
```

也可直接传参数，不和 `--recipe` 混用。三元向量用带引号的逗号串，数值遵循 JSON 写法（如 `0.2`）。

```powershell
& $cli region apply $src --part lune_head_hairSilk --center '-174,-39,1699' --radius 88 --core 0.2 --connected --delta '-26,0,32' --dry-run --json
```

## 选择与变形

JSON 配方（`schema: "vbuilder.region/1"`）需要 `part`、`center`、`radius`，其他键均可选。向量是三个数的数组，`connected` 是布尔值。直接命令行使用同名 `--选项`，`--connected` 为开关。写入脚本的是普通 `vbuilder-pipe` 阶段，不依赖配方文件：

```text
part "lune_head_hairSilk" = atelier("lune_head_hairSilk")
    |> sculpt_region(center=(-174,-39,1699), radius=88, delta=(-26,0,32), core=0.2, connected=true)
```

- 在**当前阶段的静态网格**中使用作者单位和坐标系（本例为 Z 向上、毫米），不是烘焙后的米制空间或某一帧的姿态。一次只定位一个名称唯一、公开的 `part`。可将上次输出作为下次输入，叠加多个笔触。
- `center` 是球心和变换枢轴。严格选择距离小于 `radius` 的顶点；`core` 是满权半径占比，默认 0，范围 [0,1]，之后按三次平滑曲线衰减至 0。设为 1 是硬边。
- `connected=true` 只在距球心最近顶点所在的三角形索引连通岛内生效；等距时取最小顶点编号。不焊接同位置的独立顶点，不是测地距离选区。默认关闭。
- 先相对球心 `scale`（默认 1,1,1，三轴均须为正），再 `rotate`（默认 0,0,0，按世界轴 XYZ 的角度），接着 `delta` 平移（默认 0,0,0），再加下述两项可选的表面位移。最终按选区权重在原位置和目标位置间插值。`apply` 要求实际移动至少一个顶点。
- `mirror` 默认 `"none"`，可选 `"x"`、`"y"`、`"z"`。相对通过原点的对应轴法平面对称复制笔触，**不复制几何**。镜像中心独立选择最近连通岛；重叠区采用较近中心而非叠加，镜面上的等距点不产生法向偏移。选区仍不跨分层。

## 局部鼓起、收缩与平滑

给露弥的丝绒帽顶增加厚实感，同时柔化棱角。下面的干跑在当前分层仅移动 81/290 个顶点，最大位移约 3.83 mm。

```powershell
& $cli region apply $src --part lune_head_velvet --center '0,10,1690' --radius 82 --inflate 4 --smooth 0.1 --max-vertices 90 --dry-run --json
```

等价的 JSON 配方可传给 `--recipe`：

```json
{"schema":"vbuilder.region/1","part":"lune_head_velvet","center":[0,10,1690],"radius":82,"inflate":4,"smooth":0.1}
```

- `inflate`（默认 0）：沿当前顶点相邻三角形的面积加权单位法线移动，数值是有符号的作者单位。面朝外时正数鼓起、负数收缩；若顶点法线无法确定则拒绝。
- `smooth`（默认 0，范围 [0,1]）：一次均匀拉普拉斯平滑。取一环内每个不同索引邻居一次，加入 `smooth × (邻居均值 − 原位置)`。选区外的固定邻居参与计算但不会被移动。不是保体积平滑，强度过大会收缩网格。
- 两项位移都从**同一份阶段输入**计算，不读取其他顶点本次的修改，不跨独立索引岛，不因镜像选区重合而重复加权。可分别单用或组合，例如 `|> sculpt_region(center=(0,10,1690), radius=82, inflate=4, smooth=0.1)`。要用改后法线再鼓起，追加一个新阶段。
- 使用任一表面位移时，如果受影响的面塌缩，或最终面法线相对输入转过至少 90°，拒绝整笔操作。大角度刚体旋转应拆成单独阶段。

## 回执与保护范围

`--json` 每次输出一个 `vbuilder.region.report/1` 对象。失败为非零退出、`ok:false`、`code` 和 `error`。常用字段：

| 操作 | 数据 |
| --- | --- |
| `probe`、`apply` | `source_sha256` 是整份输入脚本的指纹；`mesh_hash` 是目标层已有的量化几何指纹。另有 `unit`、`total_vertices`、`nearest_vertex`、`nearest_position`、`nearest_distance`、`selected_vertices`、`selected_min`、`selected_max`，镜像另给 `mirror_vertex`。空选区报错，仍提供最近点供修正。 |
| 加 `--vertices` | `vertices` 按原顶点编号升序列出 `[零基编号,权重,x,y,z]`，`apply` 每行再附加预期新坐标 `x,y,z`。超过 `--max-vertices` 时拒绝操作且不输出大表。 |
| `apply` | `stage`、`after_sha256`、`after_mesh_hash`、`moved_vertices`、`max_displacement`、`unchanged_vertices`（目标层内）、`unchanged_parts`（其他公开层）、`topology_unchanged`、`uv_unchanged`、`dry_run` 和 `output`。 |

`--expect` 比对目标层几何，不能检测所有微小修改、UV 或材质差异；同时传入 `--expect-source` 可检测脚本文本变化。二者过期返回 `E_CONFLICT`；选择数超过 `--max-vertices` 返回 `E_LIMIT`。直接修改源码的协作场景仍使用项目的 patch/session 流程。

`apply` 必须二选一：`--dry-run` 重放但不写盘，或 `-o NEW.vbuilder` 写新文件。写入前重新检查输入、拒绝已存在的目标，随后原子写出；多进程不得争用同一输出名。重放会保留原注释、换行和阶段，执行脚本中的检查；独立的后置 `check` 可以限制改模后结果。校验逐一比较全部公开层的材料、索引与每角 UV，逐坐标检查选区外顶点，并拒绝焊接后拓扑统计、退化计数或闭合网格整体体积方向发生变化。**这不排除局部自交、服装穿插或动作后的变形问题**；仍须在游戏目标姿态下检查。
