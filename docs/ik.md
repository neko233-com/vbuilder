# 双骨 IK：固定脚踝，伸手触达

[露弥示例](../examples/characters/lune.ik.timeline.json) 在 2 秒内转移重心、屈膝、伸出右手并复位。第 30 帧，髋部相对绑定姿势移动 `[32,-18,-48]` mm，双脚踝仍在 `[-114,5,113]` 和 `[114,5,113]` mm，右腕到达 `[260,-320,1180]` mm。`touch` 事件在此帧触发。整个过程编译进普通骨骼动画，不要求游戏引擎安装约束插件。

## 命令行复现

使用 PowerShell 7，在仓库根目录执行。必须用目标角色做最终采样；没有 `--model` 时，检查和采样只使用通用人形，臂长、腿长和实际可达区间不同。

```powershell
$cli = './build/bin/vbuilder-cli'
$take = 'examples/characters/lune.ik.timeline.json'
$model = 'examples/characters/lune.vbuilder'
& $cli timeline check $take --model $model --json
& $cli timeline sample $take --model $model --frame 30 --since 0.9 --bone right_hand --json
& $cli timeline sample $take --model $model --frame 30 --bone left_foot --json
& $cli timeline bake $take --model $model -o build/game/anchor.glb --events build/game/anchor.events.json --json
& $cli anim preview build/game/anchor.glb --anim custom_anchor --time 1 --view front --size 768x1536 --render build/game/anchor.png --json
```

## 添加约束

在已有[时间轴](timeline.md)的根对象添加可选 `ik` 数组。下例只操纵右臂；原有 `strips`、`tracks`、`markers` 继续保留。例中的 `keys` 为约束关键点，不要与骨骼欧拉角轨道混用。

```json
{
  "ik": [
    {
      "root": "right_upper_arm",
      "mid": "right_lower_arm",
      "end": "right_hand",
      "pole": [485,-30,850],
      "keys": [
        [0.2,320,-270,1060,0],
        [0.8,280,-300,1140,1],
        [1.2,240,-340,1220,1],
        [1.8,290,-270,1140,0]
      ]
    }
  ]
}
```

- `root → mid → end` 必须连续两级父子关节。目标对准 `end` 骨骼的起点（腕或踝），不是指尖、脚底，也不是网格表面的某点。每份文档最多 16 条约束，根节点必须属于互不包含的不同分支，不能重复求解同一条链。
- `pole` 是控制肘或膝朝向的**位置**。`keys` 每行是 `[秒,x,y,z,权重]`。两者均用角色模型的世界坐标，Z 向上，单位同 `sample` 返回的 `unit`。露弥为毫米，面朝 −Y；不要直接填入 glTF 的 Y 向上米制坐标。
- 时间必须落在时间轴整帧上且严格递增。只在首末键之间（含端点）生效，单键只改一帧。目标位置和权重分别线性插值，权重范围为 0–1。0 保留原姿势，1 触达可达目标；中间值按两段骨骼需要转过的角度混合，不承诺末端匀速直线移动。
- 姿势先由动作条及手工关键帧生成，再求解 IK。旋转上臂及前臂后，手腕局部旋转会补偿，保留原动画的**世界朝向**。示例的 `palm` 轨控制朝向。固定足底还需要原动画中脚掌世界朝向稳定，示例因此不在脚部叠加步行动作。
- 超出可达范围的目标会沿根到目标方向限制在 `|L1−L2|` 到 `L1+L2` 之间，不拉长骨骼。目标恰好落在根部、极向点共线时采用确定性备用方向。零长度骨段、错误链、越界时间或权重会中止编译。Agent 应对比 `pose[0].world` 与目标值，不要将编译成功视为已经触达。

## 局部编辑与验收

若只想调高触点，在 `right_hand` 对应的约束中等量增加 0.8 和 1.2 秒两个键的 Z 值，保留两侧零权重护帧。然后检查第 30 帧的手腕与脚踝，并复核第 6、54 帧没有变化。编辑器的关节关键帧和撤销会保留 `ik` 数据，若要移动满权重的触点，应直接调整约束目标。

[测试](../tests/timeline_ik.test.wang) 覆盖示例全部 61 个采样时刻、双脚及脚趾位置、移动目标、极向反转、近远不可达目标、编辑器撤销和露弥双脚 6 个蒙皮分层的 GLB 回读（5 个时刻、所有导出顶点）。该[求解器](../src/TwoBone.wang)不做关节生理限位、实时地形探测、碰撞或全身平衡；低帧率时还需在目标游戏中检查关键帧之间的插值。

## 桌面目标与极向手柄（K03）

在「动画」选一个可编辑动作，定位到目标帧，点顶部 **IK**，选左臂、右臂、左腿或右腿。拖金色目标点决定手脚位置，绿色极向点决定肘膝弯向。调权重，点「写入 IK」记录当前打开的控制点。换帧后重复操作即可插值。对同一帧再写入只更新这一帧的目标与权重，不会覆盖其他帧；极向作用于整条链。循环末帧对应首帧。时间轴支持整数与有理帧率，写入和求解共用同一帧时间。

「关闭控制点」只关掉当前手柄，不删除已经写入的键。「删除此帧 IK」删除所选链的当前键；删掉最后一键后移除该链。未写入的手柄改动可用「还原全部」放弃，未写入前禁止换帧、保存或导出。点「完成」回到同一帧。

`StudioUi` 与 `RigEditor.IkSession` 提供桌面双骨 IK 手柄状态，不改变既有时间轴文件格式：

- 入口：`ik_begin/ik_end` 进入 IK 模式；`ik_create(limb, weight)` / `ik_create_default` 创建角色肢体链，支持 `left_arm/right_arm/left_leg/right_leg` 及别名 `left_hand/left_foot/left_elbow/left_knee/right_*`，自动映射到 `upper_arm→lower_arm→hand` 或 `upper_leg→lower_leg→foot`。每链生成两个把手：`ik_<limb>_target`（手/脚目标）与 `ik_<limb>_pole`（肘/膝极向），字段含 `role`（hand/elbow/foot/knee）、`root/mid/end`、位置、权重与屏幕坐标。
- 交互：`ik_handles`（`vbuilder.rig-ik-handles/1`，含投影屏幕坐标）、`ik_pick(mx,my)`（`StudioGizmo.pick_points_screen` 拾取）、`ik_select`、`ik_move(handle_id,dx,dy,dz)`、`ik_move_to`、`ik_drag_screen(dx,dy)`（近似相机平面的屏幕拖动）、`ik_set_weight(limb,0..1)`、`ik_delete(limb|handle_id)`。IK 模式下指针点击/拖动视口手柄可选中并移动目标或极向点。
- 烘焙与匹配：`ik_rows()` 生成与时间轴 `ik` 字段相同格式的约束行（当前帧，含 `root/mid/end/pole/keys:[time,x,y,z,weight]`）；`ik_apply_timeline()` 合并写入当前已打开时间轴并重编译（由 `Timeline`/`TwoBone` 求解）；`ik_match_ik()` 经 `PoseConstraints` 的 `anim.match_ik` 从当前 FK 姿势建立约束；`ik_match_fk(id)` / `ik_bake_fk(id)` 经 `anim.match_fk` 烘焙为 FK 轨道并移除活跃 IK 行。
- 验收测试通过 `StudioUi`（手柄创建/移动/删除/权重/拾取）、`StudioGizmo.pick_points_screen`、`Timeline.compile`、`TwoBone.solve` 与 `PoseConstraints`（`anim.match_ik`/`anim.match_fk`）核对：生成的行可编译、目标可达时末端到达目标位置、FK 烘焙写入轨道。

限制：桌面手柄每次烘焙/应用到当前帧生成单键约束；多帧目标关键帧仍需直接编辑时间轴 `ik.keys`。指针拖动按相机右/上方向的平面位移近似，不是屏幕射线与模型表面拾取；未实现膝肘生理限位、实时碰撞或双人交互。
