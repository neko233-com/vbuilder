# 先审一帧，再决定是否继续

**造型是否正确**和**导出前后是否一致**是两件事。相同的错误造型，也可以通过引擎像素对照。先比较外部目标与第一张工作图，不要把模型自身的渲染、另一个角度或同源 GLB 的回读结果当作目标。

## 一次只看一个机位

1. 明确主参考和关键特征。要求同一机位、朝向、姿势和相近透视。不要拿正视图量斜侧面的眼距。没有可比目标就停在“待参考”，不要凭数值自行放行。
2. 桌面打开场景，在工具栏用 **Reference** 加载一张已有 PNG；也能从 **Open** 输入 PNG 路径，或在启动时指定 `--reference target.png --overlay wipe`。Wipe 可拖分界线；Ghost 叠图，点击百分比切换 25%、50%、75%；Only 单看参考区域，Off 隐藏。Shift 拖动对齐，Shift 滚轮等比缩放，Reset 复位，× 移除。只修改显示缓冲，不把图片加进网格、材质或导出物。桌面截屏会含叠图，不能把它当作独立候选图。
3. 首次评审仅允许一张候选图。已有图直接用，不必再渲染。以后确需输出时，`timeline render project.vproject --frame 0 -o first.png` 默认只产生一帧，不覆盖旧文件。GIF 或多帧序列必须显式加 `--sequence`。没有必要先烘焙整套动作。
4. 对照大轮廓、头身和四肢比例、五官与发际线、衣物结构、材质层级。**任何大方向不符就停**，指出具体偏差；先修方向，不做后续镜头、动作集或批量图。数值合格也不意味着外观达标。

## 可计算的比例检查

测量文件放在项目根目录，例如 `first.review.json`。以下是**纯坐标格式示例**，不是某个角色的测量结果，也不是通过记录。两张图应是独立 RGB/RGBA 8 位非交错 PNG。文件均相对评审文件，不接受绝对路径和 `..`。

```json
{
  "schema": "vbuilder.review/1",
  "source": "scene.vbuilder",
  "reference": "target.png",
  "candidate": "first.png",
  "view": "front, neutral, orthographic",
  "limit": 0.02,
  "points": [
    {"name":"crown","reference":[300,30],"candidate":[225,20]},
    {"name":"ground_center","reference":[300,930],"candidate":[225,695]},
    {"name":"chin","reference":[300,157],"candidate":[225,130]},
    {"name":"shoulder_left","reference":[192,210],"candidate":[118,155]},
    {"name":"shoulder_right","reference":[408,210],"candidate":[332,155]}
  ]
}
```

两张图各自从左上角量像素，向右、向下为正；允许分辨率不同。4–128 对唯一标志点，第一点是顶部，第二点是地面中点，跨度至少 8 像素。只消去整体平移和等比缩放，不自动拉宽、镜像、旋转或重新构图。误差是投影距离相对于各自可见高度的比例；`limit` 在 (0, 0.2] 内。每个点的 `adjust_x_px`、`adjust_y_px` 是候选图在当前机位的像素修正方向，**不是**可以直接用于网格的三维位移。遮挡或透视失配需要先人工排查。

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli review measure first.review.json --json
& $cli review check first.review.json --json
```

- `measure` 成功仅说明算完了，检查 `state`、`worst`、`violations`、`max_error`、`rms` 和 `points`。超过阈值即 `mismatch`。合格但未经人工核准是 `needs_review`，不是通过。
- `check` 只有 `approved` 才以 0 退出。缺少文件、完全相同的参考与候选像素、无效标注均拒绝。得到真实评审结论后，在同一文件附加 `decision` 对象：`verdict` 为 `approve` 或 `reject`，`reviewer` 记录实际评审者，`notes` 写具体判断依据，`fingerprint` 来自本次测量。不要代替用户签字。输入场景文本、任一 PNG 字节、视图、阈值或标注更改时，旧批准失效。它不是加密签名或图像来源证明，也不能追踪未写入场景的编译器、材质或生成器改动。
- 在 `.vproject` 加入可选 `"artReview":"first.review.json"`（相对工程路径）。`review measure|check` 也接受该工程。工程 `project build`、`timeline bake`、`timeline render --sequence` 以及从该工程进入的桌面导出会检查当前场景文本与批准记录。单张预览、改稿、采样和 `project check` 不需要放行。未绑定此字段的旧工程、独立脚本或直接调用底层导出器没有这个门禁，不能把它当作权限控制。
- 完成造型评审后，才用 [delivery](delivery.md) 做几何预算和跨渲染器对照。两种报告不能互相替代。
