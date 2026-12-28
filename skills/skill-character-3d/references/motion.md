# 绑定与交付

## 98 · 核对绑定姿势

先 vbuilder-cli verify hero.vbuilder --scene --json，再 vbuilder-cli rig info --rig humanoid --height 1800 --json（按实际单位换高度）。比较肘、腕、髋、膝、踝的几何中心与骨端，不能只对骨名。默认人形按部件质心 X 区分左右，负 X 对应 left；优先用 upper_arm、lower_arm、thigh、shin、hand、foot 等明确片段。换名后重新检查权重。

## 107-108 · 支撑要看接触点和关节

脚跟、前掌、踝、膝分别量高度、滑移和朝向。足底静止不代表脚踝没有扭折。手撑地时跟踪掌根、指尖、手肘和身体重心，不能只让一根手指碰地。报告具体动作、相位与检查对象。

## 111-113 · 两个动作间也要取样

有动作需求且已过所需评审时，查进入、极值、退出和衔接帧。脚先落地再转移重心，指向目标时分别检查视线和指尖。长片段额外查循环接点，单帧通过不能外推整段。

## 114-116 · 换件后从成品回读

保留骨名、父子关系、静止矩阵、表情映射和源网格 ID。静态 eval 不能证明带蒙皮。对独立技术样例用 vbuilder-cli anim bake hero.vbuilder --scene --height 1800 --anim idle -o build/hero.glb --json。已有评审门禁的项目按原工程走，不拆掉门禁。

对新文件运行 vbuilder-cli anim check build/hero.glb --json 和 vbuilder-cli delivery audit build/hero.glb --min-clips 1 --max-influences 4 --json。分开报告三角形、关节、坏权重、片段数量和未查内容。文件合规、动作不穿插、目标引擎实测是不同结论。

关联：[身体](body.md) · [衣层](layers.md) · [挂点](anchors.md) · [返修](revision.md) · [入口](../SKILL.md)
