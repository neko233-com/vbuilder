# 姿势、约束和 IK 的可编辑烘焙

这些操作属于 [Agent 编辑计划](agent.md) 的 `ops`，作用于已存在的时间轴。除 IK 匹配外，传入新的 `id`、整数帧闭区间 `start` 和 `end`、可选 `weight`（大于 0，不超过 1）。循环末帧是第零帧的别名，不能作为独立编辑帧。多骨骼输出在 ID 后追加 `_0`、`_1` 等，含后缀最长 48 个字符。

每次操作读取当前编译后的姿势并写入普通线性 replace 轨道，保留原有轨道、事件和形态。区间外不覆盖原动作。烘焙操作本身不是运行时约束栈；改变上游动作后需要移除旧层再烘焙，不能期待自动跟随。位置采用模型单位，角度为局部 XYZ 欧拉度。非满权重在线性位置与近邻欧拉角之间混合，不保证末端精确抵达。需要运行时求值时使用下文的约束求值图 API。

## 匹配与长链

- `anim.match_ik`：给出直接父子链 `root,mid,end` 和 `frame`，把该帧的中间关节位置作为极向点、末端关节原点作为目标，追加一帧 [双骨 IK](ik.md)。不需要 `id`；使用 `anim.ik` 继续修改。
- `anim.match_fk`：给出 `root,id`，取这条 IK 生效范围内三根骨骼的最终局部姿势，写成三条 FK 轨道并移除该 IK。其他活跃 IK 分支不变。为避免双重求解，其余烘焙工具要求先转完所有活跃 IK。
- `anim.chain_ik`：`chain` 是 3–32 个直接父子关节，从固定起点到目标关节。传入世界 `target` 或独立目标骨 `source`、世界 `pole`（用于打破直链奇异姿势）、正位置误差 `tolerance`，可选 `iterations:1..128`。FABRIK 保持每帧的原始段长，保留末关节世界朝向。目标超出可达范围、零长度或未收敛时报错，不偷偷拉长骨骼。可选 `limits` 数组与 `chain` 等长，每项可含 `{"min":[x,y,z],"max":[x,y,z]}` 局部欧拉角限制，或 `{"direction":[x,y,z],"max_angle":度}` 对该关节子段世界方向的圆锥限制（末关节没有子段，只接受角度限制）；求解前向传播时投影这些限制，受限后无法到达也报错而不假报成功。
- `chain_ik_report(doc, op)` 与 `anim.chain_ik` 使用同一求解器但不修改时间轴，成功时返回数值 `residual` / `max_residual`、逐帧 `residuals:[{frame,residual}]`、`frames`、`iterations` 与 `joints`；不可达/受限失败返回 `ok:false`、错误与已记录的残差。
- `anim.ground`：沿用链、极向、误差和可选 `limits` 参数；用 `point`、`normal` 定义地面，`sole` 指定末骨本地向上轴。末关节原点到地面距离不超过 `contact`、速度不超过 `speed`（单位/秒）时锁定在本接触段首个投影点，并把 sole 旋转到地面法线。没有接触帧则拒绝。可选 `profile:[{"from":...,"to":...,"height":...}]` 与 `profile_axis:"x|y|z"`（默认 `y`）按沿轴坐标选择台阶/斜坡段，`height` 沿法线抬高基准面；高度变化会结束旧锁定并开启新接触段。`hip_compensation:true` 时在接触目标超出链长时沿目标方向平移祖先骨（默认链根父骨，可用 `hip_bone` 指定），保留可达余量并额外写入 `<id>_hip` 层。默认不可达帧报错；`allow_unreachable:true` 只烘焙可达接触帧，其余帧保持原轨道。
- `ground_report(doc, op)` 不修改时间轴，返回 `frames:[{frame,contact,slip,penetration,residual,unreachable,hip_offset?}]`、`slip_max`（沿地面切向的锁点滑移）、`penetration_max`（低于地面的穿入量）、`residual_max`、`contact_frames`、`contact_intervals:[{start_frame,end_frame,height}]`、`profile`、`steps:[{at,from_height,to_height,rise}]`、`step_count`、`unreachable_frames` 以及 `hip_compensation:{enabled,bone,applied_frames,applied_count,max_offset}`。它仍只处理单链与分段平面，不检测网格地形、不协调双脚。

```json
{"op":"anim.chain_ik","id":"reach","start":3,"end":7,
 "chain":["hips","spine","chest","neck","head"],
 "target":[110,0,700],"pole":[220,0,600],"iterations":96,"tolerance":0.0001,
 "limits":[{}, {"direction":[0,0,1],"max_angle":30}, {}, {"min":[-25,-25,-25],"max":[25,25,25]}, {}]}
```

## 运行时约束求值图

`PoseConstraints.evaluate_graph(rig, pose, graph)` 在给定局部姿势 JSON（`{bone:{rx,ry,rz,tx,ty,tz}}`）上按控制器顺序求值，`evaluate_doc_graph(doc, graph, frame)` 先从时间轴采样再求值。`graph_validate(rig, graph)` 返回首个控制器问题或空字符串。

```json
{"schema":"vbuilder.constraint-graph/1","nodes":[
  {"id":"cap","type":"limit","bone":"right_hand","order":10,"min":[-30,-30,-30],"max":[30,30,30]},
  {"id":"copy","type":"copy","bone":"left_hand","source":"right_hand","space":"local","channels":["rz"],"order":20,"weight":0.5},
  {"id":"look","type":"aim","bone":"head","order":30,"target":[0,1000,740],"forward":[1,0,0],"local_up":[0,0,1],"up":[0,0,1]},
  {"id":"link","type":"space","bone":"left_lower_arm","source":"right_lower_arm","order":40},
  {"id":"attach","type":"parent","bone":"left_foot","source":"right_foot","order":50},
  {"id":"follow","type":"follow","bone":"neck","source":"right_upper_arm","channels":["rz"],"order":60}
]}
```

- 通用字段：`id`（唯一安全名）、`type`、`bone`、`order`（-1000..1000，默认 0，升序；同序按声明顺序）、`weight`（0..1，默认 1）、`enabled`（默认 true）。
- `limit`：`min/max` 局部欧拉限制及可选 `min_translation/max_translation` 位移限制；`copy`：`source`、`space:local/world`、可选 `channels`（默认六个通道）；`aim`：`source` 或 `target` 加 `forward/up/local_up`；`space`：保留相对基准姿势的世界偏移跟随 `source`；`parent`：按绑定静止姿势偏移挂到 `source`；`follow`：跟随 `source` 局部旋转（`channels` 可加位移通道）。
- `evaluate_graph` 返回 `pose`、按求值顺序的 `controllers`（含 `status`、`conflict`、`reason`）及 `conflicts:[{controller,bone,order,reason}]`。同序写同一骨骼同一通道组的控制器会互相冲突并逐一定位到控制器；未知骨/非法字段标为 `error`；跨源/目标依赖成环的控制器标为 `conflict` 并跳过。世界空间模式仍拒绝以自身或后代为目标。
- 烘焙操作 `anim.limit/copy_transform/aim/space` 保持原有行为和字段；同序列的烘焙结果与权重 1 的等价单节点图一致（测试覆盖）。

## 约束与姿势复用

| 操作 | 参数与行为 |
|---|---|
| `anim.limit` | `bone`、`min`、`max` 限制局部三轴角度；非满权重是软限制。 |
| `anim.copy_transform` | `bone`、`source`、`space:local/world`。可选 `channels:["rx","ty"]` 等目标局部通道。世界模式先转入目标父级，再去掉绑定偏移。只支持刚性旋转和位移，没有缩放轨。 |
| `anim.aim` | `bone`，世界 `target` 或目标骨 `source`，本地 `forward`、`local_up` 以及世界 `up`。前向对准目标，本地上向贴近投影后的世界上向。共线或重合目标拒绝。 |
| `anim.space` | `bone` 随 `source` 移动，保留 start 帧的世界相对变换。不改变绑定层级；区间结束后原轨道重新生效。世界约束不允许以自身或后代作为目标。 |
| `anim.pose` | `bones` 可以是可复用记录 `[{"bone":"hand","rotation":[20,0,0],"translation":[0,0,0]}]`（省略 translation 为零）；指定 `from` 帧后改用骨名或 `{"bone":"left_hand","source":"right_hand"}`。可选 `mirror:"x"` 等沿局部轴反射姿势。 |
| `anim.clear_pose` | `bones` 为骨名数组，将选中帧的局部旋转和位移回到绑定值。 |

命名姿势快照的保存、左右镜像套用、局部骨骼范围与 JSON 重开见 [姿势库](pose-library.md)（`src/PoseLibrary.wang`）。以上仍是数值编辑与普通时间轨，不包含桌面控制器或可导出控制骨分层。

## 发辫与裙摆次级运动

`anim.spring` 在已有动作上给 2–32 个连续关节的 `chain` 添加惯性。指定 `start,end,id`、每帧 `substeps:1..16`、`gravity`（模型单位/秒²）、每子步阻尼 `damping` 和回弹混合量 `stiffness`（均 0–1）。可选 `colliders:[{"bone":"chest","center":[0,0,0],"radius":50}]`；省略 bone 时 center 为世界坐标。球体不能依赖被驱动链。首帧作为初始姿势，随后按固定步长跟随根部，球体只约束关节原点，不检测骨段、网格或连续碰撞。保留末关节原世界朝向，结果烘焙到普通轨道。
