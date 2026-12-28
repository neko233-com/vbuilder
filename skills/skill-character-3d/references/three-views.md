# 夜希 · 一个模型对三张图

这是 [character-3d 上游示例](https://github.com/CheshireMew/character-3d/tree/1a6adc0dd15ea0dd869eaad578acd5a4ab03dd9b/assets/readme) 的静态重建校准配方。使用同一版 README 中的成品模型视图，不是立绘，也不是 PDF 第 2 页的缩小图。三张都是外部参考，不能把同一套素材算成独立盲测。参见[来源范围](edition.md)。

## 素材与坐标

将[清单](../assets/nyxie.views.json)和获准使用的 PNG 放进项目内同一个新目录。不要改动原图、拆开缩放、把物件贴图当几何或将图片随技能发布。清单只适用于下列 832 × 1620 RGBA 图。用 Get-FileHash 核对 SHA-256，任一文件不同就重新检查标定。

| 文件 | SHA-256 |
|---|---|
| nyxie-front.png | fadd6614b6a76035d5de8f7f682ead8e8c993dc6d2b57d0e9a48ecc212057e7a |
| nyxie-side.png | c4fb344c3f090eed9530fbb34f9ae39b3d4999778a81e556c8c020454ade7dc9 |
| nyxie-back.png | fcf167c4749c9e0e25485ac1a69ca8bed495d4d53a1db9106f431fbc74fd4da1 |

统一图像中轴 416，纵向参考线 27 到 1585。为便于换算，临时约定每像素 1 mm，含呆毛外包高度 1558 mm，**不是人物实测身高**。正面 X=u−416，侧面朝画面左侧，Y=u−416；背面 X=416−u，三面 Z=1585−v。背面已由工具默认反向，勿再加 flip。原图不是左右对称设计：正面右侧有月牙和条纹袜。

## 操作

以下在素材副本目录执行。若已有模型，跳过 build 行并改用现有场景路径。每步失败就停，换版本后重新 inspect。纯数据比较不会生成一批候选图。

```powershell
$v = 'nyxie.views.json'
$p = vbuilder-cli views inspect $v --json | ConvertFrom-Json
if (!$p.ok -or !$p.back.flipped -or !$p.side.evidence) { throw '复查三面来源及方向' }
$h = $p.fingerprint
vbuilder-cli views build $v --expect $h --dry-run --json
if ($LASTEXITCODE) { throw '先解决截面或分件问题' }
vbuilder-cli views build $v --expect $h -o draft.vbuilder --json
if ($LASTEXITCODE) { throw '请使用新的底模路径' }
$m = 'draft.vbuilder'
vbuilder-cli verify $m --scene --json
if ($LASTEXITCODE) { throw '先检查分件闭合情况' }
$r = vbuilder-cli views compare $v --expect $h --model $m --json | ConvertFrom-Json
if (!$r.ok -or $r.clipped) { throw '比较失败或模型越界' }
foreach ($view in 'front','side','back') { $view; $r.projection.$view.silhouette }
$r.landmarks | Select-Object name,part,hit,side_reprojection_px
```

将最终源文件用 .vproject 的 sceneSources 关联，referenceViews 指向同目录的 nyxie.views.json。之后可直接对工程运行 views compare，不另传 --model。

## 源自此次返修的检查

- 正面和背面几乎吻合而侧面多出面积：查 error_regions.side.groups。自动底模在同一行可能让鞋和远处的裙尾共用厚度。把脚、鞋、腿、短裙与后裙各自建壳；后裙使用前面敞开的曲面，不能从前襟封到后跟。再核对[衣层](layers.md)。
- 发夹和眼睛消失时，先核对所在发束或脸面的前向深度。鼻尖、下巴、胸针和鞋尖标记均不触发自动拟合；被用于手工校准的点也不再是独立留出证据。检查命中的部件名，避免量到挡在前面的发丝。见[挂点](anchors.md)与[脸部](face.md)。
- 袜子轮廓对了仍可能露肤。按同高截面核对内外径，条纹相接的两圈共用位置和半径；不换装的静态草模可用封闭袜段替代不可见腿段，不能称为完整可换装人体。
- 三面分别记录 IoU、缺失和多余像素、最差行及标点误差。自动轮廓壳可能有更高正面分数，却不能说明脸部表情、内部结构、材质、绑定或美术已通过。回到[返修](revision.md)或[入口](../SKILL.md)。
