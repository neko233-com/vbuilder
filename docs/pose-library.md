# 姿势库（PoseLibrary）

`PoseLibrary`（`vbuilder.pose-library/1`）用纯 JSON 保存可复用的本地骨骼姿势快照，与[姿势约束](pose-constraints.md)的烘焙层共用同一套 `anim.pose` 语义。它是模块 API（`src/PoseLibrary.wang`），不依赖桌面窗口。

## 快照文档

```json
{
  "schema": "vbuilder.pose-library/1",
  "poses": [
    {"name": "reach_r", "kind": "chain", "bones": [
      {"bone": "right_upper_arm", "rotation": [0, 0, 30], "translation": [0, 0, 0]},
      {"bone": "right_lower_arm", "rotation": [0, 0, 40], "translation": [0, 0, 0]},
      {"bone": "right_hand", "rotation": [0, 0, 90], "translation": [100, 0, 0]}
    ]}
  ]
}
```

- 每个姿势有唯一安全 `name`（1–48 个字母、数字、`_` 或 `-`）与 `kind`：`chain`（直接父子骨链，`save` 需给 `bones` 1..32 个连续骨名）、`upper_body`（脊柱、胸、颈、头、双臂；忽略下盘和根骨）或 `full`（绑定全部骨骼）。
- 快照记录局部 `rotation`（XYZ 欧拉度）与 `translation`（模型单位）；`save` 从已编译时间轴的整数帧采样，返回新库 JSON 而不修改输入库。同名快照默认拒绝，`replace:true` 才覆盖。
- `dump` / `load` 做 JSON 文本往返校验；`save_file(path, lib)` / `open_file(path)` 读写文件（文件缺失或校验失败返回 `ok:false` 与错误）。

## 套用与镜像

- `paste_op(lib, op)` 生成普通 `anim.pose` 操作：`pose`、`start`、`end`，可选 `id`（默认 `pose_<name>`）、`weight`（`(0,1]`）与 `mirror`（`x`/`y`/`z`）。
- `paste(doc, lib, op)` 调用 `PoseConstraints.apply` 把快照烘焙成新层并返回 `{ok,error,timeline,op}`。只写入快照列出的骨骼，未列出的躯干/脚部轨道、区间外帧、事件与标记原样保留；`upper_body` 套用不会覆盖腿部或根位移。
- `mirror` 会同时反射局部数值（`x`：`tx` 与 `ry/rz` 取反；`y`：`ty` 与 `rx/rz` 取反；`z`：`tz` 与 `rx/ry` 取反）并交换 `left_`/`right_` 或 `_left`/`_right` 骨名；`swap_sides:true` 可只换左右骨名而不反射数值。
- `weight` 小于 1 时按局部欧拉/位移线性混合，不保证末端精确到达目标。

## 验证与边界

```powershell
.\build\wang-toolchain\release\wang.exe test tests\pose_motion_advanced.test.wang --native
```

当前只提供纯 Wang 模块 API 与 JSON 持久化；不包含桌面缩略图浏览器/拖拽面板。时间轴仍有活跃 IK 时，`paste` 会按 `PoseConstraints.apply` 规则拒绝，需先 `anim.match_fk` 或移除 IK。
