# 变形回归姿势集（Pose Regression）

`src/PoseRegression.wang` 提供内置的屈肘、屈膝、抬肩、扭腕、蹲伏 5 个姿势，对绑定后的工程输出按姿势与身体部位命名的数值报告；不渲染图片、不修改文档。入口为模块 API（未改 `main.wang`/CLI 分发）。

## 内置姿势与解析

- `regression.pose_names()` 返回 `["elbow","knee","shoulder","wrist","crouch"]`；`regression.definitions()` 返回每个姿势的 `name/description/tracks`，每条轨道含 `bone` 与 XYZ 欧拉角度（度）及可选平移（`hips` 的 `tz` 按骨架高度比例缩放）。
- 轨道骨骼先按 `RigJoints` 的已存别名解析（`c.resolve`），再回退到当前骨名；缺失的骨列在 `unresolved_bones`，`resolved_tracks` 为实际轨道数。`strict_bones:true` 时未解析骨记为完整性失败；任何姿势解析轨道为 0 都会失败。
- 绑定工程的权重若通过 `SkinWeights.inspect` 检查，姿势求值用清理后的安全权重副本进行，避免坏权重崩溃；原始完整性缺陷仍会出现在 `integrity` 与 `failures` 中并令报告失败。

## 调用

```json
{"poses":["elbow","crouch"],
 "max_edge":5.0,"min_edge":0.05,"min_area":0.02,"max_area":25.0,
 "self_collision_limit":200000,
 "check_clearance":true,
 "clearance":[{"a":"left_arm","b":"torso","min_distance":0.0}]}
```

`regression.report(doc, options) -> json` 返回 `vbuilder.pose-regression/1`：

- 顶层：`ok`、`error`、`schema`、`integrity`（全局绑定/骨架/权重/有限坐标检查）、`summary`、`poses`、`failures`。
- 每个姿势：`name`、`description`、`resolved_tracks`、`unresolved_bones`、`parts`、`clearance`、`summary`、`ok`。
- 每个部件：`part`、`body_part`（按部件名优先、权重主导骨回退分类为 `arm/leg/torso/head/garment/tail/other`）、`strain`（边长比 `min_edge/max_edge`、面积比 `min_area/max_area`、`violations`、`worst_face/worst_ratio`、`ok`）、`self_collision`（`SelfCollision.scan` 的 `hits`、`pairs_tested`、采样与 `ok`）、`ok`。
- 每个间隙对（`clearance`）：`a`、`b`、`min_required`、`min_distance`（`a` 顶点到 `b` 表面的有符号最近距离，负值表示穿入）、`worst_vertex`、`missing`、`ok`。未提供 `clearance` 且 `check_clearance` 不为 false 时，自动检查不同身体部位之间、非 `garment`/`other` 的部件对，`min_distance=0`（仅要求不穿入）。
- `failures` 每行给出 `pose/part/check/detail`，`check` 为 `strain`、`self_collision`、`clearance` 或 `integrity`；`summary` 汇总 `failed_poses/strain_violations/self_collision_hits/clearance_violations/integrity_errors` 等。

## 限制

- 间隙是顶点到目标表面最近有符号距离，不是三角面之间的精确最短距离，也不做连续碰撞/软体；自动身体部位分类是启发式，不能替代人工命名。
- 自碰撞调用 `SelfCollision.scan`，受 `self_collision_limit` 限制；非流形或退化网格会被报告为完整性/自碰撞错误。
- 姿势是固定角度的单帧回归，不是动作采样；未提供批量截图或 GUI 面板。