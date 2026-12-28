# 动画曲线、关键帧表与旋转连续性（CurveEdit）

`CurveEdit` 为时间轴/曲线编辑器提供可验证的纯数据内核：

- 有理帧率与换算：`rational_fps`、`frame_to_time`、`time_to_frame`、`convert_frame_rate`、`snap_to_frame` 使用整数分子/分母，避免不同帧率逐段漂移。
- 通道采样：`sample_channel` 支持 `step`、`linear` 与三次 Hermite/Bezier；切线可设 `free`/`aligned`/`vector`/`auto`/`broken`，`auto_handle_slopes` 生成自动手柄。循环外推支持 repeat/mirror/offset 及显式周期。
- 批量编辑：`edit_curve(curve, ops)` 支持关键帧增删、移动、时间范围缩放、复制/粘贴、切换插值/手柄、断开手柄、时间吸附与带误差上限的减键；保护帧、标记、事件、接触点与保护关键键保留并报告最大偏差和最大姿势偏差；另可重采样与按时间缩放。所有操作返回 `curve`、`undo` 原始快照、`selection`、`collapsed_groups`、`max_deviation`、`max_pose_error`。
- 多通道统一编辑：`box_select` 矩形框选跨通道关键键；`edit_curve` 内的 `box_select` 操作建立选择后，省略 `channel`（或 `"*"`）的 `move`/`scale`/`copy`/`paste`/`set_interp`/`remove`/`snap`/`jitter` 作用于整组选择，支持成组平移、缩放、时间吸附、复制粘贴和多通道撤销。
- 分组折叠：`collapse_groups(curve, collapsed)` 返回 `vbuilder.curve-groups/1`（组折叠状态、可见/隐藏通道、隐藏键数）；`edit_curve` 支持 `group_collapse` / `group_expand` 操作并在结果的 `collapsed_groups` 中报告当前折叠组。
- 关键帧清理：`jitter` 操作按相邻键线性期望抑制抖动（`strength`、`threshold`、`iterations`），跳过 `protected/locked/contact/event` 键及保护时间；`reduce` 和 `resample` 同样保护标记、`events`、`contacts`、`protected/protect` 列表与关键键标记；`resample` 保留受保护原始键行并补齐事件时刻采样。任一操作可带 `max_pose_error` 上限，超过则拒绝。
- 最大姿势误差：`curve_pose_deviation(a, b, frames)` 按组（`group` + `component x/y/z`）计算欧氏误差、未分组通道按绝对值，输出 `vbuilder.curve-pose-deviation/1`（`max_pose_error`、`max_pose_deviation`、通道/组明细与发生帧）。`edit_curve` 始终返回相对输入曲线的 `max_pose_deviation`/`max_pose_error`。
- 旋转连续性：`unwrap_euler` 对每轴选择最近代表，`shortest_quat` / `slerp_quat` 走四元数最短弧，显式多圈旋转可保留。
- 三轴联合修复：`[{"op":"euler_filter","channels":["arm.rx","arm.ry","arm.rz"]}]` 按 X、Y、Z 顺序传入三个不同的角度通道 ID，整组键时间必须相同。以首键为基准，后续键比较两组等价 XYZ 表示与前键的角度差绝对值之和，选变化较小者；Y 为 ±90° 时沿用前键 Z。反射分支同时翻转 Y 显式切线的斜率或 dv。若须改写保护键或锁定通道则拒绝。关键帧姿态不变，插值路径可能改变；不用于保留刻意的大幅旋转。`max_pose_error` 在曲线域按通道数值衡量，不是旋转矩阵误差。
- 辅助视图与世界轨迹：`dope_sheet_summary` 汇总各通道关键帧范围；`trajectory_samples` 输出指定帧的通道值及分组空间轨迹，附带 `velocities`、`speeds` 与每个源关键帧的 `key_positions`；`onion_frames` 生成前后帧叠影数据（值、位置、速度）。
- 曲线编辑器面板契约：`graph_panel(curve, view)` 返回 `vbuilder.graph-panel/1`，可被 Studio/CLI 共用，包含 `groups`、`channels`、每组 `keys`（时间/帧/值/插值/手柄/切线/自动斜率/保护/接触/事件/选中状态）、`handles`（入出切线点与斜率）、`selection`、`box`、`collapsed_groups`，以及可选 `sample_frames` 采样曲线。`view` 支持 `collapsed_groups`/`collapsed`、`box`（矩形框选）、`selection`、`channels`、`group`、`panel` 与 `sample_frames`。
- 纯曲线模式的世界轨迹：带 `group/component` 的曲线会聚合为空间轨迹；时间轴骨骼/挂点的真实世界空间轨迹由 `anim curve-trajectory` 的时间轴模式提供（`--bone`/`--socket NAME@BONE[:dx,dy,dz]`，含速度、源关键帧位置及 onion 前后帧位置）。

## CLI（`anim`）

`AnimCli` 将 `CurveEdit` 暴露为 JSON 输入/输出子命令（成功报告含 `schema`、`ok:true`、`code:""`、`errors:[]`；失败 `E_INPUT`/`E_READ` 退出 1，用法错误 `E_USAGE` 退出 2）：

| 命令 | 输入 | 输出 |
|---|---|---|
| `anim curve-sample CURVE.json [--frame N | --frames JSON] [--times JSON] [--channel ID] [--json]` | 曲线文档 | 指定帧/秒的通道采样与轨迹（`vbuilder.curve-sample/1`） |
| `anim curve-edit CURVE.json OPS.json [--out FILE] [--json]` | 曲线 + 操作数组（可为 `{ops:[...]}`） | 编辑结果、`undo` 快照、选择/折叠状态（`vbuilder.curve-edit/1`） |
| `anim curve-reduce CURVE.json --tolerance F [--channel ID] [--protect JSON] [--max-pose-error F] [--out FILE] [--json]` | 曲线 | 减键结果（`vbuilder.curve-reduce/1`） |
| `anim curve-resample CURVE.json --fps N|--step S --start T --end T [--interp ...] [--channel ID] [--protect JSON] [--max-pose-error F] [--json]` | 曲线 | 重采样结果（`vbuilder.curve-resample/1`） |
| `anim curve-clean CURVE.json [--jitter F] [--tolerance F] [--fps N|--step S] [--start T --end T] [--protect JSON] [--max-pose-error F] [--out FILE] [--json]` | 曲线 | 滤抖/减键/重采样组合清理（`vbuilder.curve-clean/1`） |
| `anim dope-sheet CURVE.json [--view JSON] [--json]` | 曲线 + 面板视图状态 | 汇总 + 图形面板模型（`vbuilder.dope-sheet/1`） |
| `anim curve-trajectory INPUT.json [--frames JSON] [--bone A,B] [--socket NAME@BONE[:dx,dy,dz]] [--onion-before N --onion-after N --current F] [--rig humanoid|animal_humanoid --height MM] [--channel ID] [--json]` | 曲线或 `vbuilder.timeline/1` | 曲线轨迹或世界空间骨骼/挂点轨迹 + onion 数据（`vbuilder.curve-trajectory/1`） |

时间轴模式的 `curve-trajectory` 使用 `--rig`/`--height` 构造骨架（默认 humanoid/1800mm），编译时间轴后对选中的骨骼或 `socket` 局部偏移采样世界位置：`items[]` 含 `positions`、`velocities`、`speeds`、`key_positions`（轨道关键帧、内置片段的源关键帧映射与条带边界），`onion` 含当前帧前后整数帧的选中项世界位置。未传 `--current` 时用首个采样帧。时间轴模式的挂点偏移位于骨骼局部空间（关节头部为原点）。自定义动作包片段仅输出条带边界关键帧位置（源片段关键帧映射仅内置库）。

## 边界与未完成项

- 曲线/关键帧表/图形编辑器内核、JSON 面板契约、CLI 与 `StudioUi` 面板均已接线：Graph Editor 在可缩放画布上绘制采样曲线、关键帧和选中 Bezier 手柄，支持点击/拖拽关键帧、框选、插值切换、手柄切线拖拽、添加/删除、滚轮缩放与 64 步撤销/重做；Dope Sheet、Take/NLA 和 Onion 面板消费同一数据契约。画布为键鼠二维编辑，不等同于 Blender 的完整约束/驱动器编辑器。
- 世界轨迹只针对选中项输出，不默认导出图片序列或渲染帧；Onion 数据供视口叠影消费，不自行绘制半透明层。
- 姿势偏差按通道组值向量计算，不等同于做完 IK/蒙皮后的世界顶点误差。

`tests/curve_edit.test.wang` 覆盖 step/linear/bezier 数值、端点、循环、自动手柄、批处理、保护减键、重采样、正负 180 度解缠与非法输入；`tests/curve_timeline_ui.test.wang` 覆盖框选/分组折叠/多通道统一撤销、面板契约、滤抖/pose 误差、CLI 全链路、TakeEdit 切片交叉淡化与三方时间轴验收。
