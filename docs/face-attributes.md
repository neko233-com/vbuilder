# 四边面、对角线与角点法线

项目保留实际三角索引；四边面是两个相邻三角面的有序组合，而非复制几何。
操作使用 `agent` 编辑计划中的 `part`，编号从 0 开始。例子中的盒子为默认三角顺序，
`[4,6]` 是顶面的共用边。以下是编辑计划里的操作数组：

```json
[
  {"op":"face.pair","part":"box","diagonals":[[4,6]],"locked":true},
  {"op":"face.auto_pair","part":"box","target":6,"axis":"x","angle":10},
  {"op":"face.normals","part":"box","weight":"area_angle","angle":45,"hard_edges":[[4,5]],"split_uv":false},
  {"op":"face.override","part":"box","corners":[[6,0,0,1]]}
]
```

## 四边面

- `face.pair` 追加一批 `diagonals:[[u,v],...]`，`locked` 默认 false。要求共用边恰有
  两个反向半边、四边形凸且未翻折、对角线不跨 UV 缝，每个三角形最多属于一对。
- `face.auto_pair` 保留锁定项，重建未锁定配对。`angle` 为两三角法线夹角上限（度，默认 30），
  `guides` 是必须保留在轮廓上的网格边对数组，不能用作对角线。`target` 是四边面总数上限，
  默认三角数的一半向下取整；新配对可指定 `locked:true`。优先平整、接近直角的面，
  同分以角点编号破平局；查无可配对项时拒绝。
- 可指定对称平面 `axis:"x"|"y"|"z"`、`origin`（默认 0）、`tolerance`（默认 0.000001，
  模型单位）。只有互为唯一最近邻的镜像顶点可参与，对称面两侧按四边形整体选择，
  允许已有三角化方向不同。镜像对不能拆开凑数；已有锁定项也必须成对或自身对称。
  这是**基于现有三角网格的配对草稿**，不增加顶点、不做任意密度的场引导重网格，
  不保证达到目标；剩余三角面按原样保留。
- `face.diagonal` 的 `edge:[u,v]` 必须是已有配对的对角线。`locked:false` 解锁，
  再用独立操作 `flip:true` 切换真实三角索引，可同时 `locked:true` 锁定新边；
  `unpair:true` 仅解除配对，不改变索引。翻转保持角点 UV、顶点及绑定索引；
  已有另一条对角线、额外保存的 UV 层、跨平滑组、相关角点覆盖或失效硬边会阻止操作。
- `face.clear` 可指定 `layer:"quads"|"normals"|"all"`（默认 all）。清除四边面前必须解锁，
  清除法线同时删除手动覆盖。清除配对不撤销之前的实际翻转。

## 拆分法线

`face.normals` 替换整套计算参数，保留手动覆盖。必填 `weight`：`flat` 每三角面独立，
`uniform` 等权，`area` 面积，`angle` 角点内角，`area_angle` 面积乘内角。
后三种使用当前模型空间几何重新计算权重，归一化前向量抵消时退回面法线。

非 flat 模式只通过共享、唯一且方向相反的半边连接角点，不焊接空间重合的不同索引。
`angle`（默认 180 度）、`hard_edges:[[u,v],...]`、`split_uv:true` 都可以切断平滑连接。
`groups` 可提供每三角面一个非负整数组号，相同正数组相连，0 独立。
每个顶点按剩下的连通扇区计算；封闭扇区只断开一条边时仍可能经另一侧连通，
需要锐角链或显式组边界。默认跨 UV 接缝平滑，但不会跨断开的几何。

`face.override` **整批替换** `corners:[[角点ID,nx,ny,nz],...]`。
角点 ID = 三角编号 × 3 + 面内槽号；方向为模型 Z-up 空间非零向量，输出自动单位化。
一个角点的覆盖不扩散到共享顶点，传 `[]` 清除覆盖。未设计算参数时以 flat 为底。
覆盖是固定模型空间方向，不随之后的形变旋转。

## 椭球引导

要减弱鼻翼、脸颊或发束上的碎阴影，在 `face.normals` 中增加一个椭球。例如，露弥的头部使用毫米坐标。

```json
{"op":"face.normals","part":"lune_head_porcelain","weight":"area_angle","ellipsoid":{"center":[0,0,1547],"radii":[108,105,113],"strength":0.75}}
```

`center` 和 `radii` 按模型的 X、Y、Z 轴填写，每个半径取 0.000001 至 10⁹。将顶点相对中心的位移逐轴除以半径平方，归一化后按 `strength` 混入原法线，最后重新归一化。0 保留原方向，1 完全跟随椭球。位于中心或两方向完全抵消时保留原法线。手动覆盖最后应用。

桌面和 Agent 视口读取已保存的项目层。单角色线性蒙皮播放时，先混合表情法线差量，再用混合骨骼矩阵的余子式矩阵变换方向。角点流在 CPU 上准备，GPU 仍可负责位置蒙皮和着色。使用 `--shading cel` 查看过渡。对同一部件启用 `--face-light` 时，角度表接管明暗。

切换挂点的装备、双四元数或 Delta Mush 部件在播放时使用当前几何法线。变换预览、临时姿态和多角色镜头也沿用几何法线。

## 检查与导出

- `agent probe INPUT --part box --attributes '{"offset":0,"limit":64}'` 返回
  `quad_count`、`unpaired_triangles`、`quads`（有序顶点环、三角编号、对角线和锁）、
  `diagonals`、`corner_count`、`corners`（含法线和覆盖标记）、`normals` 和 `override_count`。
  两个列表分别从同一 offset 取最多 limit 条，limit 范围 1..1024；未设置法线时显示面法线。
- `agent export-static INPUT -o NEW.glb` 读取角点流，未设层的部件仍走平面法线。
- `agent bake INPUT -o NEW.glb` 将已绑定部件的角点法线写入蒙皮网格，按每个表情目标重新计算方向差量。
  带法线层和表情的网格按角点拆分导出顶点，避免在静止姿态合并后丢失表情差异。手动覆盖在表情混合之前保持固定，随骨骼一起变换。
  回读核对基础方向和目标差量。未设置法线层的部件保留原折角规则。独立脚本导出不读取项目层。
- `manifest.faceAttributes` 以 `source`、`part` 和 `topology_sha256` 绑定。
  指纹覆盖顶点数量和三角索引顺序，不包含位置。改拓扑前先清除相关层；
  失效索引不会自动套到其他顶点上。移动顶点后配对仍须满足凸性等几何条件。
