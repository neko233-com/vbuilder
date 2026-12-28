# 材质与返修

## 93-97 · 先排除渲染条件

锁定相机、曝光、背景和光源方向。先判断无贴图轮廓，再对照大面积底色、粗糙度和小面积高光。发丝反射应顺着束走。检查不对称件有没有换侧。参考图的成品像素不是线性材质参数。

## 99 · 局部修改先测影响范围

优先改命名分件的源截面。只有局部拉形才用 vbuilder-cli region probe hero.vbuilder --recipe edit.json --max-vertices 64 --json。按实际选区设预算；把 mesh_hash、source_sha256 传给 region apply 的 --expect、--expect-source，沿用同一配方和上限，先 --dry-run 再 -o 新文件。哈希变化就重测。检查移动数量、未改部件、拓扑和 UV。

## 101 · 重做前冻结接受版本

列出已经保留的局部修改和可撤销试稿。比较对象是用户选定的基准，不是最老的示例。固定一张同机位图，若有独立参考和标点记录，执行 vbuilder-cli review measure first.review.json --json。数值达标仍需人工判断；方向不符先停，不补更多图。

## 126 · 合回时逐件记账

记录接收工程、部件来源、替换与保留项、受影响的父子件。合并后重新 verify，复测原问题并选一个邻近不应变化的区域作对照。场景变化后不能沿用旧图审批。

关联：[基准](brief.md) · [头发](hair.md) · [衣层](layers.md) · [交付](motion.md) · [入口](../SKILL.md)
