# vbuilder

**100% 纯 Wang 编写的纯 AOT 参数化 3D 建模 CLI**（自带 `fmt`/`symbols`/`lsp --stdio`、MCP stdio 与工程化子命令），
由自研脚本语言 **`vbuilder-pipe`**（`.vbuilder` 文件）驱动。单个自包含原生二进制即可运行，
**不依赖 Python、不依赖外部 C 工具链或共享库插件宿主**。

- **发布与验证平台**：自 v0.2.0 起**只做 Windows (x86_64) + macOS (arm64)**（涉及视觉的桌面应用定位）。
  不发布 Linux 包，不做 Linux 交叉编译，也不做 Linux 验证。若有人自行从源码在 Linux 编译，永久最低基线为 Ubuntu **24.04 LTS**。
- **默认纯 AOT**：CLI 和用户模型默认都是纯 AOT 打包（`plugins off`）。从 macOS 交叉出 Windows `.exe` 采用 Go `CGO_ENABLED=0` 式零环境交叉（内置 freestanding PE 链接器，无需 MSVC/sysroot）。`-Plugins`（Hybrid AOT）和源码解释器仅用于插件热更或解释执行实验。
- **CLI 优先，GUI 暂缓**：内置 `fmt`、`symbols`、`lsp --stdio` 与零 npm 依赖的 VS Code 扩展。原生 `wang-gui` 编辑器（Mac Metal / Windows DX12）可用 `-WithGui` 显式开启，但当前不作为主打。
- **预览渲染**：纯 CPU 正交 Z 缓冲光栅器，采用 45° 折痕角法线（平面锐利、孔洞圆滑）+ Gouraud + 高光。

## 效果预览（内置光栅器直出，无 GPU）

模型脚本在 `examples/`，预生成 GLB 与更多截图在 [`demo/`](demo/README.md)：

| 二次元角色（`anime_character.vbuilder`，45 个零件） | 地编沙盘（`level_blockout.vbuilder`，40 个零件） |
|---|---|
| ![二次元角色正面](demo/screenshots/anime-front.jpg) | ![地编沙盘斜视图](demo/screenshots/level-iso.jpg) |

| 二次元角色（斜视） | 干净内孔板件（`bracket.vbuilder`） |
|---|---|
| ![二次元角色斜视](demo/screenshots/anime-iso.jpg) | ![板件内孔斜视图](demo/screenshots/bracket-iso.jpg) |

| 铠甲英雄，带骨骼 + 20 条动画（`hero_champion.vbuilder`，34 个零件） | 同一英雄 `attack` 中段（CPU 蒙皮） |
|---|---|
| ![英雄斜视](demo/screenshots/hero-champion-iso.jpg) | ![英雄攻击帧](demo/screenshots/hero-champion-attack.jpg) |

| 兽人斥候，`animal_humanoid` 骨架（`beastfolk_scout.vbuilder`） |
|---|
| ![兽人斥候斜视](demo/screenshots/beastfolk-scout-iso.jpg) |

更多预览： [地编顶视图](demo/screenshots/level-top.jpg) · [齿轮](demo/screenshots/gear-iso.jpg)
预生成 GLB：[`anime-character.glb`](demo/models/anime-character.glb)（3.06 MB）· [`level-blockout.glb`](demo/models/level-blockout.glb)（0.91 MB）·
[`hero-champion.glb`](demo/models/hero-champion.glb)（1.79 MB，带蒙皮 + 20 条动画）· [`beastfolk-scout.glb`](demo/models/beastfolk-scout.glb)（1.06 MB，带蒙皮 + 20 条动画）

## 骨骼与动画（v0.3.0）

任意场景都能在 CLI 内直接变成**带蒙皮、带动画的 glTF 角色**：骨架由一个数字（`--height`）生成，
内置动画库开箱可用，动作可在人形骨架与兽人骨架之间重定向，导出的是真正的
`JOINTS_0` / `WEIGHTS_0` / `inverseBindMatrices` + 每条 clip 一组动画采样器。
完整规范见 **[docs/ANIMATION.md](docs/ANIMATION.md)**。

```powershell
& .\build\bin\vbuilder anim names                                   # 20 条内置 clip
& .\build\bin\vbuilder anim spec                                    # 命名规范 + 每条 clip 意图
& .\build\bin\vbuilder anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o hero.glb --scene
& .\build\bin\vbuilder anim pose examples/hero_champion.vbuilder --anim attack --time 0.44 --render attack.png
& .\build\bin\vbuilder anim retarget --anim walk,attack --from humanoid --to animal_humanoid --json
```

**命名规范（默认模板，禁止缩写）**：全小写 ASCII、完整单词、下划线分隔——`attack_heavy`、
`turn_left`、`idle_combat`、`onhit`、`dodge_roll`；不允许 `atk_h`、`L_upArm`、数字后缀。
骨骼命名同理：`left_upper_arm`、`right_lower_leg`。

| 分类 | Clip | 必需 |
|---|---|---|
| stance | `idle`、`idle_combat`、`crouch`、`block`、`stun`、`talk` | `idle` |
| locomotion | `walk`、`run`、`jump`、`land`、`turn_left`、`turn_right`、`dodge_roll` | `walk`、`run` |
| combat | `attack`、`attack_heavy`、`cast`、`onhit`、`death` | `attack`、`onhit`、`death` |
| expression | `victory`、`taunt` | |

| 能力 | 细节 |
|---|---|
| 骨架 | `humanoid`（21 骨）与 `animal_humanoid`（27 骨：`tail_01..03`、`left_ear`、`right_ear`、`jaw`） |
| 绑定 | 按零件名关键词自动路由到骨骼 + 骨链限制 + 左右限制 + 武器/护甲刚性绑定 |
| 动画工具 | `mirror`、`time_scale`、`blend`、`retarget`、`sample`、`pose_worlds` / `skin_part` |
| 重定向 | `walk` 在兽人骨架上 8→12 轨、`attack` 6→10、`death` 9→13；多出的骨骼按阻尼次级运动派生 |
| 导出 | 英雄 = 42 mesh / 1 skin / 20 animation / 14,204 三角形 / 1.79 MB |

说明：英雄是基础几何拼装的 blockout 级角色（14k 三角形，PBR 配色），不是手绘 30k 面角色资产；
可生产化的是**管线**（骨架、权重、clip、重定向、蒙皮、导出），美术本身预期由导入网格替换，而同一套 clip 继续可用。

## 接入自有角色（v0.4.0）

动画库不绑定 vbuilder 自己建的网格。任何带蒙皮的 glTF/GLB（Mixamo、Blender、其他 DCC 导出）都能导入、
把 20 条内置 clip 重定向到它的骨架上、做一致性校验，并在不开建模软件的情况下渲帧检查。
完整规范见 **[docs/IMPORT.md](docs/IMPORT.md)**。

```powershell
& .\build\bin\vbuilder anim check hero.glb --require-core --json                    # 骨骼/权重/四元数/必需 clip
& .\build\bin\vbuilder anim inject hero.glb -o hero-rigged.glb --anim all --json    # 20 条 clip 打到它骨架上
& .\build\bin\vbuilder anim preview hero-rigged.glb --anim walk --time 0.3 --render walk.png
```

| 步骤 | 实际行为 |
|---|---|
| `check` | 逐条校验 channel 目标与 sampler accessor 越界、权重和（1 ± 0.02）、四元数模长（1 ± 0.01）；`--require-core` 时报告 `idle`/`walk`/`run`/`attack`/`onhit`/`death` 缺哪条（缺则退出码 3） |
| `inject` | 外来骨名映射到规范骨名（`mixamorig:LeftArm`、`forearm.L`、`thigh.R` 等），按角色身高缩放位移做重定向，每条 clip 追加一组动画；原网格、材质、蒙皮 buffer 一律不动 |
| `preview` | 在单个时间点求值节点图 → `world(joint) × inverseBindMatrix` → 4 影响 CPU LBS → 零 GPU 光栅器；属于结构与视觉门禁，不是参考级渲染器 |

| 导入后的角色（绑定姿态） | 注入 clip（`walk` 0.30 s） |
|---|---|
| ![英雄绑定姿态](demo/screenshots/hero-bind-pose.jpg) | ![导入后行走](demo/screenshots/hero-imported-walk.jpg) |

`demo/models/mixamo-named-hero.glb` 把全部骨名改成 Mixamo 写法，矩阵断言 21/21 骨映射、注入 20 条 clip、
438 条 channel、`badQuaternions: 0`。

诚实的限制：没有 IK、没有约束、没有曲线编辑器、没有 UV 展开与贴图烘焙、没有 morph target，
不支持 FBX 与 `.gltf` + 外置 buffer。导入层级里的静态旋转在推导枢轴时被忽略；左右判定只看骨名。

## 下载（Release `v0.4.0`）

从 [GitHub Releases](https://github.com/neko233-com/vbuilder/releases/tag/v0.3.0) 下载：

- `vbuilder-v0.3.0-windows-x64.zip`：Windows x64 纯 AOT 单文件 `vbuilder.exe`（约 1.08 MB）。
- `vbuilder-v0.3.0-macos-arm64.zip`：macOS Apple Silicon 单文件 `vbuilder`。
- `vbuilder-0.3.0.vsix`：VS Code 扩展（`code --install-extension` 安装）。
- `vbuilder-v0.3.0-showcase.zip`：精选模型 GLB + 效果图打包。
- `SHA256SUMS`：所有包的 SHA-256 校验值。

## 定位对比

| 维度 | vbuilder | Bob（[`Bndrwe/bob`](https://github.com/Bndrwe/bob)，参考） | Blender（参考） |
|---|---|---|---|
| 脚本语言 | 原创 `vbuilder-pipe`，显式 `|>` 与 `check` 断言 | Bob / Sculta 管道脚本语言 | Python / `bpy` |
| 运行时与二进制 | 纯 Wang **纯 AOT** 单二进制（Win exe 约 1.08 MB），无插件宿主依赖 | `v1.1.1` 也是单原生二进制（约 1.16 MB），官方 Release **只有 Linux x86_64** | 完整 Blender + 内置 Python |
| 发布/验证平台 | **Windows x86_64 + macOS arm64** | `v1.1.1` 仅发 `bob-linux-x86_64` | 跨平台 DCC |
| 调试方式 | 逐级 `trace`、确定性 `mesh_hash`、`--until-stage` 二分定位、导出前 `check` 门禁 | JSON eval/trace 报告 | 大纲、修改器、Python 控制台 |
| 内置校验 | `verify` + 严格导出前拓扑门禁（边界/非流形边、有限坐标、正体积） | 拓扑诊断 | 几何检查插件 |
| 工程化 | `project init/check/build` + SHA-256 外置模型拉取器 | `bench/` 基准脚本 | `.blend` 工程 |
| 编辑器工具 | 内置 `fmt`、`symbols`、`lsp` + VS Code `.vsix` | 脚本文件 + CLI | 原生完整 DCC |
| 导出格式 | GLB（PBR，含蒙皮与动画）、OBJ、STL、PLY；PNG 预览 | GLB、OBJ、STL；PNG 路径追踪渲染 | 丰富网格/动画/UV/贴图格式 |
| 角色管线 | 20 条内置 clip、**外来骨架**重定向（`anim inject`）、蒙皮+动画 GLB 导出、任意导入 GLB 的 CPU LBS 预览、`anim check` 一致性门禁 | 无——只做静态 CSG | 完整骨骼/IK/约束栈、NLA、形态键 |
| 预览渲染 | 零 GPU CPU Z 缓冲 Gouraud + 高光（折痕角法线） | CPU 路径追踪（BVH + ACES，`--spp`） | Cycles / EEVEE |
| 代理接口 | MCP stdio（`spec`、`eval`、`render`、`inspect`、`verify`、`trace`） | CLI / JSON | Python 自动化 |

vbuilder-pipe **不兼容** Bob-Pipe 或 Sculta-Pipe，仅借鉴工作流。`bench/tasks/bob/` 保留了未改动的 Bob MIT 基准脚本（见 `bench/LICENSE.bob`）。单竖线 `|` 会被拒绝并提示使用 `|>`。

## 工程化与外置测试模型

仓库 `git clone` 不拉大体积测试模型：精选模型放在 `demo/`，其余 5 个测试模型（二次元 GLB、地编 GLB、19 万面压力模型、水密地编 OBJ、故意开放的负例 OBJ）放在外置仓 `neko233-com/vbuilder-open-library` 的 GitHub Release `models-v1`，按需拉取到 `.cache/assets/` 并逐文件校验 SHA-256：

```powershell
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json
./build/bin/vbuilder project init my-prop --name MyProp --json
./build/bin/vbuilder project check my-prop --include-external --external-dir .cache/assets --json
./build/bin/vbuilder project build my-prop --out my-prop/dist --json
```

## 性能对比 Bob

完整可复现脚本、逐任务实测数据与短板说明见 **[docs/benchmarks.md](docs/benchmarks.md)**，一键复现：`pwsh scripts/bench.ps1`。

核心实测结论（完整 17 项数据、方法与短板见 [docs/benchmarks.md](docs/benchmarks.md)）：

| 指标 | vbuilder（纯 AOT） | Bob `v1.1.1` | 说明 |
|---|---|---|---|
| 二进制体积 | **1.08 MB**（Win exe）/ **1.28 MB**（macOS） | **1.16 MB** | 两边都是单原生二进制，均不依赖 Python |
| 冷启动 | macOS M4 中位 **1.81 ms**；同机 VM 中位 **8.94 ms** | 同机 VM 中位 **8.49 ms** | 同机基本打平 |
| CSG `eval` 速度（14 项严格通过几何均值，同机 VM） | 218.28 ms | 17.95 ms | **Bob 快约 12.2 倍**，且三角面数少 3–8 倍 |
| 通过项体积误差 | 14 项全部 **0.00%** | 基准 | vbuilder 额外强制非水密不可导出 |
| 预览渲染（640×480，非同类画质） | **约 200–370 ms** 零 GPU 光栅 | **约 1150–1370 ms** `--spp 16` 路径追踪 | 正交预览反馈快，但不等同路径追踪画质 |
| 严格水密基准通过（v0.2.6） | **16 / 17**（`lens_cap` 已在 v0.2.4 修复） | 17 / 17 导出 | 仅剩 `pipe_tee` 未严格通过（近切向圆管相交，需精确谓词） |

**v0.2.6**：布尔运算先按**包围盒**裁剪——多边形的 AABB 与其他实体 AABB 不相交时，它既不可能在其内部、也不可能被其表面切开，直接保留、不进 BSP。17 项基准几何平均 **49.4 → 45.0 ms**（`pipe_tee` **2025 → 1072 ms**，1.89x），严格水密仍 **16/17**；所有闭合夹具体积与 v0.2.5 完全一致（0.000%），三角形更少（`bracket` 2060 → 1430、`flange` 9334 → 4764）。光线奇偶分类实验把 `pipe_tee` 压到 658 ms 但严格率掉到 4/17，已记录为死路——剩下 2.5 倍差距需要换内核，不是调裁剪。

一句话：**CSG 建模吞吐目前 Bob 领先约一个数量级**，vbuilder 胜在纯 Wang 纯 AOT 单文件跨 Windows/macOS 分发、
约 1.81 ms 级 Apple Silicon 冷启动、极快的正交预览、导出前强制水密门禁，以及 LSP / VS Code / MCP / `project` 工程化链路。

## 架构

```
.vbuilder 脚本
    |  词法 / 语法分析 / 求值  (Script.wang)
    v
AST  --管道阶段-->  core.Mesh  (Core.wang)
    |                    |
    |  Primitives.wang   |  Ops.wang / Csg.wang
    |  (解析几何体)      |  (变换、CSG 布尔)
    v                    v
Diagnostics.wang  (拓扑：边界/非流形边、边界环、连通分量、
                   欧拉示性数与亏格、mesh_hash、警告)
    |
    +--> Formats.wang   GLB（Z-up→Y-up、unit_scale、PBR）、OBJ / STL / PLY
    +--> Render.wang    零 GPU 正交 Z 缓冲 PNG 预览
    +--> Engine.wang    写文件前的严格拓扑门禁、报告/错误 JSON
    +--> Mcp.wang       stdio NDJSON JSON-RPC 2.0 服务
    +--> GuiApp.wang    纯 Wang 原生 3D 编辑器 GUI（wang-gui Metal/DX12，纯 AOT，CLI 不依赖）
```

## 快速开始

前置条件：兄弟目录 `../wang/target/release/wang[.exe]` 中的 Wang 编译器，以及 pwsh 7。

```powershell
# 构建无头 CLI -> build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1

# 裸 spec 即无头冒烟测试：快速退出 0，绝不弹窗
./build/bin/vbuilder spec
```

创建 `bracket.vbuilder`：

```vbuilder
# vbuilder-pipe 支架（单位：毫米）
units("mm")

let plate_w = 60
let plate_d = 40
let hole_r = 4

part "base" = box(width=plate_w, depth=plate_d, height=8)
    |> translate(dy=-20)
    |> cut(cylinder(radius=hole_r, height=20, segments=24) |> translate(dx=-18, dz=-1),
           cylinder(radius=hole_r, height=20, segments=24) |> translate(dx=18, dz=-1))
    |> material("steel")

check watertight
check min_volume=1000
check max_tris=5000
```

运行闭环：

```powershell
# 1. 校验不变量（内置检查 + 脚本内每条 check）
./build/bin/vbuilder verify bracket.vbuilder --json

# 2. 求值并写出模型 + PNG 预览
./build/bin/vbuilder eval bracket.vbuilder --out build/bracket.glb --render build/bracket.png --view iso

# 3. 用逐级 trace 二分定位出错部件
./build/bin/vbuilder trace bracket.vbuilder --dump-dir build/trace

# 4. 用源码解释器跑同一 CLI（免本地编译）
wang run src/main.wang -- verify bracket.vbuilder --json
```

## 示例

完整可运行脚本见 [`examples/`](examples/)：

| 文件 | 展示内容 |
|---|---|
| `bracket.vbuilder` | 底板 + `cut` 安装孔，金属材质，体积/三角形数检查 |
| `flange.vbuilder` | `pipe` 管壁 + 四个螺栓孔，铝材质 |
| `hex_nut.vbuilder` | 六棱柱被圆柱通孔，钢材质 |
| `mug.vbuilder` | 带底厚的空心杯，陶瓷着色预设 |
| `gear_mount.vbuilder` | 基座凸台、轴和安装孔，用 `join` 装配 |
| `extruded_profile.vbuilder` | 凹多边形 2D 轮廓沿 Z 拉伸，包围盒检查 |
| `sphere_cone_stack.vbuilder` | 多部件 `--scene` 装配，逐部件检查 |
| `mirrored_pair.vbuilder` | 用 `mirror` 生成对称件，径向孔阵 |
| `variants.vbuilder` | `let` 驱动的参数化板，供 `--set` 批量出变体 |
| `quad_plate.vbuilder` | 简单参数化板，用于渲染 / trace 演示 |
| `gear_spur.vbuilder` | 基础梯形齿齿轮（轮廓齿轮，非渐开线精密齿轮；使用前需验证） |

## 文档

- [docs/language-design.md](docs/language-design.md) — 设计动机、文法、单位、哈希规范、非目标
- [docs/spec.md](docs/spec.md) — 完整 vbuilder-pipe 参考图元、算子、材质、检查、错误、JSON 规范
- [docs/cli.md](docs/cli.md) — 每个子命令、标志、退出码、JSON 报告规范、示例
- [docs/agent-guide.md](docs/agent-guide.md) — 代理闭环、警告、MCP 客户端配置、BlackEngine 工作流
- [docs/architecture.md](docs/architecture.md) — 模块划分、CSG 注意事项、确定性、性能说明
- [docs/testing.md](docs/testing.md) — 构建/测试命令、无头优先纪律、干净检出契约
- [docs/mcp.md](docs/mcp.md) — MCP 协议、工具表、返回结构、客户端配置
- [skills/vbuilder/SKILL.md](skills/vbuilder/SKILL.md) — 精简代理技能与文法速查
- [skills/vbuilder/scenes.md](skills/vbuilder/scenes.md) — 实用零件配方及验证命令

## BlackEngine 集成

BlackEngine（`https://github.com/neko233-com/BlackEngine`）通过 `ensure-vbuilder.ps1`
自动把本公开仓库拉取为兄弟目录 `../vbuilder`，构建原生二进制并冒烟运行裸 `vbuilder
spec`。脚本导出的 GLB 带 PBR 材质、完成 Z-up→Y-up 转换并写入 `unit_scale`，可直接
导入 BlackEngine、Blender、Unity、Unreal 和 Godot。

## 诚实的限制与未验证项

- 渲染器是带着色的**软件光栅化器**：正交 Z-up 视图、Gouraud 顶点法线着色 + Blinn-Phong
  式高光、渐变背景。它**不是**光线追踪器或路径追踪器。不支持透明/折射；`glass`
  材质预设只是着色偏色预设。
- 不存在 `bevel`、`shell`、`subsurf`、`loft`、`smooth` 修改器；引用它们的脚本会明确
  报错。不支持的导出格式（如 3MF）和未知标志（如 `--spp`）以用法错误退出，不会静默
  忽略。
- BSP CSG 通过对每个网格做平面分割完成。精确共面接触可能产生碎三角形；做布尔并集时
  用微小 epsilon 让体素略微重叠，独立壳体用 `join`。见 `docs/architecture.md`。
- 报告中的度量（`volume`、`area`、`bbox_min`、`bbox_max`）以**脚本单位**计
  （`volume` 单位 `unit³`，`area` 单位 `unit²`），不是导出后的米。
- 各平台覆盖范围和实测性能记录在 `docs/testing.md` 和 `docs/architecture.md`；未测量
  的内容标注为未验证。

## 第三方声明

概念启发来源（Bob、Sculta、CSG 概念）以及 `wang-gui` 依赖的许可说明，见
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 扩展代理与游戏资产工具链（本分支）

- **插件（借鉴 OpenIDEA）**：默认原生 `.wang` 源码热加载/热卸载，可选纯 Wang WASM v1 沙箱；能力风险 + 授权账本（`.vbuilder/grants.json`），支持 git/HTTP 安装与溯源（`vbuilder plugin install <url>` / `update` / `uninstall` / `sources`）。见 [docs/plugins.md](docs/plugins.md)。
- **代理精确修改 + 人机共存**：`vbuilder scene_state` / `patch` / `session` CLI 与 MCP 工具按 `let` / `part` / `stage` / `check` 精确定位，用 `base_rev` CAS 与 NDJSON 日志防覆盖；GUI Outline 同步显示行号。
- **游戏坐标系与动画样例**：`vbuilder spec coords`、`vbuilder export --target blackengine|unity|ue5`、`vbuilder asset human|tilekit|weapon`、`vbuilder compare blender`。已验证样例：`examples/characters/anime_heroine.vbuilder` + `anime_heroine.rig.json`（46 水密部件、23 关节、3 段 glTF 动画、8 个布料/发丝模拟部件、3 胶囊碰撞体）和 `examples/levels/european_house.vbuilder`（76 水密部件、200 cm 网格）。见 [docs/game-assets.md](docs/game-assets.md) 与 [docs/blender-comparison.md](docs/blender-comparison.md)。

## v0.6.0 — Blender 级建模算子 + 插件包（生产可用）

- **Blender 风格算子**（`src/BlenderOps.wang`，严格水密门禁）：
  `rounded_box`、`revolve`/`lathe`、`sweep`/`tube`、`bevel`、`inset`、`subdivide`、
  `smooth`（Taubin）、`decimate`（水密 LOD）、`weld`、`flip`、`recalc`、`hollow`/`solidify`、`uv`。
- **Blender 风格插件包**（`vbuilder addon list|info|run|enable|disable|catalog`，MCP `addon_*`）：
  `examples/addons/` 内置 4 个原生 `.wang` 热加载插件 —— `quick_hardsurface`、
  `blender_lod_chain`、`blender_character_sockets`、`blender_modifier_stack` —— 带分类、属性面板、
  快捷键、`.vbuilder` 模板，并对生成脚本做严格水密校验。
- **参考 Blender 的原生 GUI**：视图预设（Iso/Front/Top/Right）、Grid/Wire 叠加、带行号 Outliner、
  6 个属性页（Obj/Mod/Ses/Plug/Comp/Game）、带行号脚本编辑器、CAS 会话修订与日志、一键游戏导出。
- 文档：[docs/addons.md](docs/addons.md)、[docs/blender-comparison.md](docs/blender-comparison.md)、
  [docs/cli.md](docs/cli.md)、[docs/spec.md](docs/spec.md)。
