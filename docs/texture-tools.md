# 面材质、纹理和高低模烘焙

`agent apply` 把材质槽、已解码验证的 PNG 原始字节和笔触存入工程 `materialSlots`。每个槽按活动 `source`、`part`、`name` 定位，并绑定 `topology_sha256`。三维索引改变后要更新面列表或删除失效槽。用 `agent texture` 输出 UV 空间的 PNG，或用 [`--paint-size`](agent.md#painted-delivery) 把多槽和笔触烘进静态或动画 GLB。需要逐面材质拆分导出时使用下述 `TextureTools.export_slots_glb` 或在交付流程中读取同一份槽数据。

## 材质计划

```json
[
  {"op":"material.slot","part":"shell","name":"ceramic","faces":[0,1],"color":[1,0.9,0.8],"roughness":0.6,"bands":4,"shine":0.2},
  {"op":"material.slot","part":"shell","name":"trim","faces":[2,3],"copy":"ceramic","color":[0.4,0.3,0.2]},
  {"op":"material.paint","part":"shell","name":"trim","strokes":[
    {"kind":"color","center":[0,1,0],"radius":0.5,"strength":0.8,"color":[0.2,0.6,1]},
    {"kind":"mask","center":[0,1,0],"radius":0.25}
  ]}
]
```

- 新建槽必须提供非空面列表；在同一版本内同面不可分属两槽。未指定的面沿用原部件材质。已有槽按字段更新；`copy` 只用于新建，生成独立副本，不会随原槽再次变化。`material.remove` 需要 `part,name`。每个槽以原材质为缺省（同时读取扩展 PBR 的 `emission`/`emission_strength`、`alpha`、`alpha_mode`/`alpha_cutoff` 与 `double_sided`），可指定线性 `color`、`emission`、`metallic`、`roughness`、`alpha`、`mode:opaque|mask|blend`、`cutoff`、`two_sided`、`invert_back`。透明度为基色 Alpha、独立 Alpha 红通道与 alpha 常量的乘积，opaque 忽略，mask 按 cutoff 二值化。
- `material.image` 可以同时携带下方的 `flipbook`。重新导入不带此字段时恢复为单张图片。
- `material.image` 还需 `channel,file,sha256`，文件是工程或脚本目录下的相对 PNG 路径；用 `(Get-FileHash .\paint.png -Algorithm SHA256).Hash` 获取原件摘要。仅接受非交错 RGB8/RGBA8，文件 ≤8 MiB、解码 ≤4 Mi 像素。通道为 `base/normal/roughness/metallic/occlusion/emission/alpha/mask/projection`。可设置 `space:srgb|linear`（默认仅基色、自发光、投影为 sRGB）、`filter:nearest|bilinear`、`wrap:clamp|repeat`。再次提交仅更新指定通道的指定格；损坏、尺寸改变或摘要不符均拒绝，不读取旧版本外部路径。需主动提交，不是文件监视器；记录会保存来源相对的 `file` 字段，供下述显式刷新 API 使用。
- 通道采样语义：`base` 与 `emission` 按 sRGB 贴图线性化后参与线性运算，输出 PNG 再编码为 sRGB；`normal/roughness/metallic/occlusion` 默认按线性数据读取并原样输出线性数值。`normal` 不乘常量，缺图时返回切线空间默认值 `[0.5,0.5,1]`（字节 `128,128,255`）；`roughness/metallic` 为对应常量与贴图 RGB 逐分量相乘，缺图时为常量；`occlusion` 缺图时为 1；`emission` 显式给出 `emission` 常量时与贴图相乘，未显式给出但存在自发光贴图时按乘数 1 采样，缺图时为 `emission` 常量（默认 0）。`alpha` 模式 `opaque/mask/blend`、基色 Alpha、独立 alpha 红通道与 `alpha` 常量继续按原组合；`two_sided`、`invert_back` 保留在槽上。`space` 只线性化 RGB 三通道，Alpha 不变；`filter:nearest|bilinear`、`wrap:clamp|repeat` 作用于所有通道。
- 自动刷新接口（纯 Wang 模块 API，供 CLI/宿主接入，不新增文件监视器）：`TextureTools.refresh(d, request)` 返回 `Refresh{error,data}`。`{"all":true}` 扫描活动 `source` 下所有带已存 `file` 的图片逐个刷新（旧记录无 `file` 的跳过）；`{"updates":[{"part":"sheet","name":"paint","channel":"base","file":"paint.png","sha256":"..."}]}` 显式刷新指定槽/通道，`slot` 可作 `name` 别名，`file` 缺省用记录内保存的路径，`sha256` 可选作固定摘要校验。报告 `data` 为 `schema:"vbuilder.texture-refresh/1"`、`ok`、`updated/unchanged/kept/skipped` 计数、`warnings` 文本数组及 `rows`（每行 `part/name/channel/file/status/message/old_sha256/new_sha256`，`status` 为 `updated/unchanged/kept`）。只有摘要变化、尺寸一致且 PNG 可正常解码时才替换对应槽的该通道字节、摘要、宽高与 `file`，保留原有 `space/filter/wrap/channel`，其他槽/通道和几何不动；文件缺失、损坏、尺寸改变、超过 4 Mi 像素或可选摘要不符时原记录（最后可用字节）保持逐字节不变，行状态为 `kept` 并在 `warnings` 给出原因。请求结构错误、未知部件/槽/通道直接返回 `error` 且不改动工程；刷新只改内存文档的 `materialSlots`，由调用方按现有发布流程写回。
- `material.slot.nodes` 为基色处理链（≤32 层），每步 `op:mix|multiply|add`，传 `color` 或已连接的 `image`，可叠加 `factor` 及 `mask` 贴图红通道。例如 `[{"op":"multiply","color":[1,0.8,0.5],"mask":"mask","factor":0.8}]`。更新节点前先导入图片。这是线性运算链而非任意节点图。
- `material.paint` 的 `strokes` 逐条累积（总计 ≤256）；`clear:true` 清空后再追加。每笔按模型单位提供 `center,radius`，可设 `strength` 0–1，三维球形范围跨 UV 缝、受槽分配限制。类型 `color` 设置颜色；`erase` 恢复未绘制基色；`mask/unmask` 加减纹理遮罩；`clone` 传 `source_uv` 采集基色贴图单点；`project` 传正交方向 `x,y` 和正方形边长 `size`，取 `projection` 通道在笔触区域投影，透明处不覆盖。遮罩是采样纹理而非顶点色属性；手工局部投影不推断遮挡，薄片两面要分配不同槽。

## UDIM

材质视口与[涂装交付](agent.md#painted-delivery)按部件共用覆盖 1001–1100 范围内已用格子的矩形。跨格的三角形按原始 UV 逐像素选图。分辨率作用于整张图集。保留原 UV0 和光照 UV1，额外的涂装坐标由 glTF 各贴图的 `texCoord` 指定。

同一材质槽可给同一通道绑定多张图片。在 `material.image`、`material.flipbook` 和 `TextureTools.refresh` 的更新行中传入相同的整数 `tile`。例如，`"tile":1002` 对应第二列第一行。格号为 `1001 + floor(u) + 10 × floor(v)`，范围 1001–1100。投影源 `projection` 只接受无格号图片。每个部件的解码图片总计最多 128 MiB。

有格号的图片按格内 UV 采样，过滤与重复寻址限制在该图片内。缺格时使用无格号的图片及全局 UV，再缺图就按槽默认值处理。笔触按模型空间计算，一笔可跨格，克隆源使用全局 UV。为每个目标格分别运行一次烘焙。显式选择格号时，目标网格 UV 必须位于 [0,10]²，跨界三角形按目标格裁剪，空格会报错。结果的 `tile` 表示已选格号。

### 逐像素节点烘焙

在 PowerShell 7 中运行下例。修改[棋盘配方](../examples/beacon/checker.json)里的节点或输出格号后，请换用新的文件名。

```powershell
$texture = Get-Content -Raw examples/beacon/checker.json
./build/bin/vbuilder-cli agent texture examples/beacon/beacon.vbuilder --part foot --texture $texture -o build/foot-1001.png --json
```

`graph` 接受 `vbuilder.material-graph/1`。选定通道必须已接线。`base` 读取 `base_color`，`mask` 读取 `face_shadow_mask`，其余可用 `emission`、`roughness`、`metallic`、`occlusion`、`alpha` 和 `normal`。底色和自发光转成 sRGB，可连接透明度。法线归一化后映射到 [0,1]，标量按线性灰度输出。结果包含 `graph:true`。

每个覆盖点使用全局 UV、模型坐标、插值法线及可选的 `eye` 方向。将 `texture_sample.texture` 设为槽内通道名，连接 UV 后按该坐标取样。名为 `mask` 的遮罩节点读取该点的绘制遮罩。可配合 `time` 或 `sheet` 逐帧输出。

## 输出

```powershell
vbuilder-cli agent texture build/Next.vproject --part shell --texture '{"channel":"base","size":512}' -o build/paint.png --json
vbuilder-cli agent texture build/Next.vproject --part low --texture '{"channel":"bake_normal","high":"high","cage":"cage","reach":2,"size":512}' -o build/normals.png --json
vbuilder-cli agent texture build/Next.vproject --part shell --texture '{"channel":"pack","rgba":[{"channel":"occlusion"},{"channel":"roughness"},{"channel":"metallic"},{"channel":"alpha"}]}' --json
```

仅本机 CLI，省略输出只报告；带输出时目标必须是新的 `.png`。分辨率 `size` 8–2048，默认 256；不传 `tile` 时 UV 需在 [0,1]，重叠时先覆盖的面保留，`overlap` 统计重复的内部采样。检查 `covered`、`rays`、`misses`、`back_hits`、`miss_faces`、`back_faces`（面号各最多 128 个）和 PNG 的 `sha256`。每次限制 6400 万包围框采样、1200 万射线和 1.2 亿候选三角形，超限请降低分辨率。

| channel | 语义 |
|---|---|
| 贴图通道名称 | 提取当前 UV 下的材质数据。基色、发光输出 sRGB，其余输出线性值。贴图乘以基色、粗糙度、金属度等对应常量，法线通道是已有贴图。 |
| pack | 指定 `rgba` 四项，每项 `channel`、可选 `index:0..2` 和 `invert:true`；按现有采样方式重采到指定尺寸。 |
| preview | UV 空间卡通着色，可指定 `eye:[x,y,z]`。支持槽的 `bands:2..16`、`shadow` 暗部亮度、`shine` 高光、`outline` 掠射阈值及局部阴影 mask。不是合成后的三维视口。 |
| id / id_high | 低模或命中高模的材质编号为 `R + 256*G`，从 1 起对应 `slots` 返回顺序；未命中为洋红。 |
| bake_normal / hits | 沿低模平滑法线偏移后反向投射，或从索引相同的 cage 逐点射向低模。前者输出切线空间法线，后者绿色命中、洋红漏射、橙色背向。仅检测指定 high，不会命中无关部件。 |
| ao / thickness | 按目标自身几何作 12 射线半球遮蔽或向内查找厚度，按 reach 归一化。厚度未命中时透明。 |
| position / curvature | 部件包围盒归一化位置；或平滑法线与面法线之差的长度，作为曲率近似。 |

高低模模式 `bake_normal/hits/id_high` 均需同工程 `high` 和正数 `reach`；AO 与厚度也需 `reach`。默认 `bias=reach×0.0001`，可显式设置为大于 1e-9 且不超过 reach 的模型距离。高低模可提供 `cage` 替代 bias。报告的背向命中是一项穿透风险提示。`id_high` 的编号取命中高模面的材质槽，输出 `slots` 按默认槽（索引 0）加材质槽顺序列出。`curvature` 为平滑角法线与面法线之差长度（线性标量），平面为 0；`ao` 的 12 条半球射线只对目标自身几何计数，输出 `rays = 12 × covered`。

### 相邻件串色报告

对投射射线的通道（`bake_normal`、`hits`、`id_high`、`ao`、`thickness`），烘焙还会为除目标、`high` 与 `cage` 之外的其他工程部件建立独立 BVH，只做检测和报告，不改变主烘焙像素、`misses`/`back_hits` 或主 `rays` 计数：

- 高低模射线在命中预期高模之前先撞到其他部件（或预期漏射但射线范围内撞到其他部件）计为相邻件串色。`ao` 的 12 条半球射线和 `thickness` 的向内射线在 `reach` 内撞到其他部件也各计一次。
- 报告字段：`bleed_hits`（命中样本数）、`bleed_texels`（出现串色的不同纹素数）、`bleed_parts`（部件名数组，按工程顺序）、`bleed`（每项 `{part,hits,faces}`，`faces` 为对应部件面号最多 128 个）、`bleed_truncated`（检测用独立射线预算 1200 万耗尽时为 true）以及 `warnings`（每个串色部件一条文本，截断时追加提示）。没有其他部件时上述计数为 0、数组为空。
- 这是射线命中级别的串色风险提示：不包含射线未经过的 UV 相邻/共享图集重叠，也不修改 AO/法线像素；非射线通道不执行该检测。

### 逐面材质槽静态 GLB 导出

`TextureTools.export_slots_glb(d, path, unit_scale)` 是纯 Wang 模块 API：校验槽结构后，把每个部件的活动材质槽拆成独立子网格/节点（存在多个槽时节点名为 `part.槽名`，材质名为槽名），写入槽的 PBR 标量（线性 `color`、`metallic`、`roughness`、显式 `emission`、`alpha`、`mode` 映射的 `alpha_mode/alpha_cutoff` 与 `two_sided`），保留原 UV，并在 `asset.extras` 标记 `material_slots:true`、`per_face_slots:true`。`path` 必须是尚不存在的 `.glb`，`unit_scale` 为正；原文档不被修改。该导出只覆盖静态几何与标量 PBR：不嵌入 `material.image` 贴图字节、法线/粗糙/遮蔽贴图、`invert_back`、蒙皮、形态或动画；这些仍由 `agent texture` 与现有交付/动画资产路径处理。

## Flipbook

给已有槽的任意内嵌图片通道增加逐帧采样（按正常 Agent 计划提交）：

```json
{"op":"material.flipbook","part":"shell","name":"paint","channel":"base","flipbook":{"columns":4,"rows":2,"frames":8,"fps":12,"mode":"pingpong","gutter":1}}
```

- 也可以在首次 `material.image` 时传相同的 `flipbook` 对象。只移除动画设置用 `material.flipbook` 和 `"flipbook":false`，保留图片。PNG 不变，原有拓扑、摘要和通道校验不变。
- 从左上角逐行编号，`columns/rows/frames` 均为 1..256，网格整除 PNG 尺寸，总格数不得小于帧数。整数 `fps` 1..240；`mode` 默认 `loop`，可用 `hold` 停在末帧或 `pingpong` 不重复端点地往返。每格四边可有 0..16 像素 `gutter`，不含在采样区。双线性采样与重复寻址不会跨格。
- `agent texture` 和 `agent look` 的 `time` 为 0..86400 秒，默认 0，按各图片的帧率独立选帧。Look 例：`{"schema":"vbuilder.look/1","device":"gpu","time":0.25,"overrides":[{"part":"shell","image_slot":"paint"}]}`。只读取该槽内嵌的基色贴图，乘到整个部件上，不读取外部路径；无需改动源网格或导出 GLB。
- 交付：`agent texture FILE --part shell --texture '{"channel":"base","size":256,"time":0,"sheet":{"columns":4,"frames":8,"fps":12,"mode":"loop","gutter":1}}' -o build/sheet.png --json`。从 time 起逐帧烘焙，保持面分配和 UV 绘制。适用于图片通道、pack 和 preview；输出按行填充，边缘像素向外复制，末行空格不播放。每帧边长为 size，实际单元边长为 size + 2 × gutter；返回整图 width、height、sha256 和可复用的 flipbook 对象。覆盖、重叠及采样预算按整张图累计。整图每边 ≤4096、≤4 Mi 像素、编码后 ≤8 MiB。请将返回的播放参数与 PNG 一同交付，PNG 自身不是视频。

## 脸部转光贴图

把[转光配置](agent.md#face-light)烘到角色现有 UV 上。以下命令在仓库根目录运行，输出路径需要是新文件。

```powershell
$face = Get-Content examples/characters/lune.face-light.json -Raw | ConvertFrom-Json
$texture = @{ channel="face_light"; size=512; profile=$face } | ConvertTo-Json -Depth 6 -Compress
./build/bin/vbuilder-cli agent texture examples/characters/lune.vbuilder --part $face.part --texture $texture -o build/lune-face.png --json
```

- 使用单张 0..1 UV，尺寸 8..2048。部件名必须和配置一致。遇到退化 UV 三角形或检测到内部像素重叠时拒绝写入。覆盖检查按目标分辨率采样，不能排除小于一个纹素的重叠。
- `front` 从当前模型的 X、Z 投影读取阈值，`uv` 使用 UV 本身。两者都按逐角 UV 生成 PNG，沿用其他纹理的行序。建议在绑定前的正脸姿态烘焙，保留这套 UV。
- 按线性数据导入 RGBA8，关闭 sRGB。R、G 分别存正、负方向的角度阈值除以 180，B 是当前配置角度下的受光比例，A 是覆盖标记。未覆盖像素全零。没有自动扩边，启用缩小过滤前应检查接缝。
- 在游戏材质中计算相对头部的水平来光角度。正向取 R，负向取 G，无需翻转整张 UV。阈值乘 180 再减去角度绝对值，得到 `d`。柔和宽度为 `s` 度时取 `smoothstep(-s,s,d)`，宽度为零时仅 `d>0` 亮。正面 0° 全亮，背面 ±180° 全暗。8 位阈值量化误差最多约 0.36°。材质接线与目标引擎验收单独进行。
