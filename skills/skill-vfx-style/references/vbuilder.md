# 潮锁 · 可复现实验

将 [镜头](../assets/tidelock.film.json) 和 [底座](../assets/tidelock.vbuilder) 放在同一目录。它们是原创的单镜头练习：三股青光聚合，短暖闪解锁，碎屑落下，冷色浮尘退场。底座只给尺度，镜头标记不是游戏事件。无引擎依赖的提示词见 [配方库](prompts.md)。

## 逐层看时间

24 fps，从 0 开始编号。模型为毫米，镜头世界为米，Z 向上。所有粒子均在世界空间。

| 层 | 存活帧（含两端） | 需要读出的动作 |
|---|---|---|
| left / right / drop | 0–11 / 0–11 / 4–11 | 两侧加速内收，上方迟到；按轨迹外推在第 12 帧汇于 (0,0,0.12) |
| flash | 12–14 | 用一颗短命光芯接替三股来光，不靠多粒子堆白 |
| wash | 12–18 | 低透明度冷光扩散，末段仍可能是面积峰值 |
| chips | 13–24 | 14 颗暖碎屑晚一帧落下，平面反弹一次 |
| drift | 15–29 | 6 颗冷色浮尘，光芯撤掉后才出现 |

例：左侧从 x=−0.18 m 静止出发，0.5 s 内到中心，所需加速度 2×0.18/0.5²=1.44 m/s²。粒子寿命区间是左闭右开，第 12 帧不再显示左侧粒子。想改聚合时间时，重算三条轨迹并同步触发帧，不能只拉长寿命。

## 只读验证

从 vbuilder 仓库根用 PowerShell 7 运行；安装到其他目录或使用 macOS 时改前两行路径。练习改参时先把两个文件复制到 build 下的新目录，改副本。每次修改都重新 check 获取版本。

```powershell
$cli = './build/bin/vbuilder-cli.exe'
$sheet = 'skills/skill-vfx-style/assets/tidelock.film.json'
$check = & $cli film check $sheet --json | ConvertFrom-Json
if ($LASTEXITCODE -or !$check.ok) { throw '检查镜头和引用的模型' }
$rev = $check.revision_sha256
foreach ($n in 11,12,15,18,29,30) {
    $p = & $cli film particles $sheet --frame $n --expect-source $rev --json | ConvertFrom-Json
    if ($LASTEXITCODE -or !$p.ok) { throw "帧 $n 探测失败" }
    $ids = $p.result.layers[0].particles.emitter | Sort-Object -Unique
    "$n live=$($p.result.live) pixels=$($p.result.raster_pixels) $ids"
}
$a = & $cli film audit $sheet --step 1 --max-outside 0 --max-particles 21 --max-particle-pixels 55000 --expect-source $rev --json | ConvertFrom-Json
if ($LASTEXITCODE -or !$a.ok) { $a.result.issues; throw '检查投影与预算' }
$a.result | Select-Object sampled_frames,peak_particles,peak_particles_frame,peak_particle_pixels,peak_particle_pixels_frame,offscreen_particle_samples
```

原版六帧存活数依次为 **3、2、21、21、6、0**。第 12 帧只有 flash 和 wash。检查取样 36 帧、离屏粒子样本 0。预算是本练习的约束，不是全项目默认值。

## 两次独立对照

每次从原版开始，固定 640×480、samples=1、种子与相机。下表为 Windows x64 本地 CLI 数据，面积按内部像素计。

| 单一改动 | 存活峰值（首次帧） | 栅格面积峰值（首次帧） |
|---|---:|---:|
| 原版 | 21（15） | 52,640（18） |
| chips 的 burst 从 14 改 7 | 14（15） | 51,960（18） |
| wash 的 end_radius 从 0.125 改 0.09 m | 21（15） | 29,846（18） |

第 18 帧光晕已很淡，但仍按裁剪后的包围矩形计费。降低透明度不等于减少计费面积。若要压到 32,000 以下，优先缩末半径，复测聚合节拍和清场；需要保住光晕视觉宽度时，再比较缩短其寿命的代价。这个指标包含重叠和遮挡，**不是 GPU 帧耗时，也不是可见像素数**。

## 改成自己的效果

- burst 在 start 一次出生，rate 是每秒数量，end 是最后允许发射的局部帧，不是强制清场帧。二者同时设置时首帧也有流式粒子。用最后实际出生帧加 life 查清场；切镜会截断。
- position 轨道仅在出生采样。拖尾可沿轨迹连续出生并留在世界空间；设置 actor 或 bone 则存活期间跟随挂点。不要用一颗长寿命粒子的 position 轨道模拟飞行。
- 半径、显示 RGB 和透明度按年龄/寿命线性插值，最后一个存活帧还没到终值。独立层错开起点比填入未支持的曲线字段可靠。add 用于发光，alpha 用于有遮盖的碎屑。
- 当前 film 是 CPU 软圆片、网格深度测试和可选平面反弹，不提供真实刀带、碰撞判定或原生 GPU 特效。缓存不嵌入 GLB。若另有缓存或电影交付需求，按仓库 film 流程停止在首帧独立评审，不能用 audit 代替批准。

[返回入口](../SKILL.md)
