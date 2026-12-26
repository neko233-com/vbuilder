# vbuilder

**CLI 优先的纯 Wang 3D 建模工具集**，由自研脚本语言 **`vbuilder-pipe`**（`.vbuilder` 文件）
驱动。AI 代理和人可以编写小型参数化脚本，验证水密性等几何不变量，逐级追踪管线以定位几何
缺陷，并导出 GLB / OBJ / STL / PLY 以及 PNG 预览图。

- 语言：`vbuilder-pipe` v0.1，扩展名 `.vbuilder`（`.vb` 作为部分命令的输入别名接受）。
- 运行时：单个原生 Wang CLI 二进制（`build-bin`），无需 Python 运行时。
- 预览渲染器：零 GPU 的纯 Wang 正交 Z 缓冲 Gouraud 软件光栅化器。
- 运行模式：纯 AOT（默认，`--no-plugins`）、Hybrid AOT（native 后端内嵌插件宿主，`-Plugins`）、
  源码解释器（`wang run src/main.wang -- ...`）。
- GUI：**暂缓，属于可选次要功能**。后续重做 GUI 时直接复用
  [`wang-gui`](https://github.com/neko233-com/wang-gui) 跨平台 GPU 后端（macOS Metal、
  Windows DX12、Linux OpenGL），vbuilder 不自写窗口层和自定义 OpenGL 视口。旧的 `gui`
  子命令与 `-WithGui` 仅作兼容保留，任何无头命令都不会隐式拉起 GUI。

vbuilder 聚焦于**代码驱动、类 CAD 的参数化网格建模和代理工作流**。它不是通用 DCC：
没有雕刻、绑定、UV 编辑、动画或视频合成功能。

## 定位对比

| 维度 | vbuilder | Bob（参考） | Blender（参考） |
|---|---|---|---|
| 脚本语言 | 原创 `vbuilder-pipe`，显式 `|>` 与 `check` 断言 | Bob 自有管道脚本语言 | Python / `bpy` |
| 运行时依赖 | 单个原生 Wang 二进制，无 Python 运行时 | 基于 Python 的工具链 | 完整 Blender 安装 + Python |
| 调试方式 | 逐级 trace、确定性 `mesh_hash`、`--until-stage` 二分定位 | 见 Bob 仓库 | 大纲视图、修改器、Python 控制台 |
| 内置校验 | `verify` 命令：有限坐标、退化三角形、水密、体积为正、网格非空 | 见 Bob 仓库 | 几何检查插件 + 人工审查 |
| GUI 技术 | `wang-gui` 原生 OpenGL | 见 Bob 仓库 | 原生完整 DCC 应用 |
| 导出格式 | GLB、OBJ、STL、PLY；PNG 预览 | 见 Bob 仓库 | 丰富的网格/格式套件，含动画、UV |
| 预览渲染 | 零 GPU 软件光栅化（正交、Gouraud + 高光、Z 缓冲） | 见 Bob 仓库 | GPU/Cycles 渲染器、路径追踪 |
| 代理接口 | MCP stdio 服务（`spec`、`eval`、`render`、`inspect`、`verify`、`trace`） | 见 Bob 仓库 | 操作符 / Python 自动化 |
| 集成方式 | 作为兄弟目录 `../vbuilder` 自动拉取进 BlackEngine | — | 从 vbuilder 导入 GLB |

vbuilder-pipe **不兼容** Bob-Pipe 或 Sculta-Pipe。Bob 和 Sculta 仅是产品/工作流层面的
启发。单竖线 `|` 会被 vbuilder-pipe 拒绝，并提示改用 `|>`。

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
    +--> GuiApp.wang    wang-gui OpenGL 交互查看器
```

## 快速开始

前置条件：兄弟目录 `../wang/target/release/wang[.exe]` 中的 Wang 编译器，以及 pwsh 7。

```powershell
# 构建无头 CLI -> build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1

# 裸 spec 即无头冒烟测试：快速退出 0，绝不弹窗
./build/bin/vbuilder spec
```

### CLI 运行模式

| 模式 | 命令 | 输出 | 说明 |
|---|---|---|---|
| 纯 AOT（默认） | `pwsh -NoProfile -File ./scripts/build.ps1` | `build/bin/vbuilder[.exe]` | Cranelift 原生 AOT + `--no-plugins`，单文件独立运行 |
| Hybrid AOT（内嵌插件宿主） | `pwsh -NoProfile -File ./scripts/build.ps1 -Plugins -SkipTests` | `build/bin-hybrid/vbuilder[.exe]` | native 后端带热插插件宿主链接进二进制；仅限本机宿主构建（Wang 交叉编译要求 `--no-plugins`，`build.ps1` 对 `-Plugins -Target ...` 明确报错）。glibc Linux 下动态链接 libc，杜绝双 libc `dlopen` 崩溃。已验证宿主二进制 CLI 全矩阵，不把它冒充热插拔验证。 |
| 源码解释器 | `wang run src/main.wang -- <args>` | 不产二进制 | 用 Wang 解释器直接跑源码；冷启动与大件 CSG 慢很多（`flange` 需给足超时）。 |
| `--backend vm` WBC 镜像 | `build.ps1 -Backend vm`（仅透传） | 当前 Wang 不生成 | **上游未支持**：Wang `bd2822e5` 报 `E_WBC_INCOMPLETE`（`not a scalar register graph` / `UnsupportedCall`），如实拒绝，不伪装支持。 |

交叉编译纯 AOT（`-Target windows` / `x86_64-pc-windows-msvc`、`x86_64-unknown-linux-gnu`、`linux` musl）一律 `--no-plugins`，输出在 `build/<Target>/bin/`。

全量 CLI 矩阵（121 断言 / 90 次进程调用，纯 pwsh 7）：

```powershell
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -Binary ./build/bin/vbuilder
# 解释器模式
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -WangExe ../wang/target/release/wang -InterpEntry ./src/main.wang -Label interp -TimeoutSec 900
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

# 4. 打开原生 GUI（磁盘上的脚本改动后自动重载）
./build/bin/vbuilder gui bracket.vbuilder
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

## 插件、代理精确修改与人机共存

vbuilder 提供借鉴 OpenIDEA 的插件宿主，支持**两种运行时**：原生 `.wang` 插件（默认，源码级热加载/热卸载，
无需重新编译 vbuilder 宿主）与可选的纯 Wang WASM v1 沙箱（`src/Wasm.wang` + `src/WasmEmit.wang`）。
能力（`log`、`script:eval`、`fs:read`、`fs:write`、`scene:write`）由显式授权账本
`.vbuilder/grants.json` 控制，未授权返回 `E_DENIED`。

代理通过 `vbuilder patch` / MCP `patch` 与 `scene_state` 做**精确、带版本校验的修改**，无需整文件重写。
`.vbuilder/session.json` + `journal.ndjson` 提供 CAS 版本号：GUI 每 500 ms 实时重载并显示会话版本与作者，
人类编辑会推进版本为 `external`，阻止过期的代理补丁覆盖人工修改。

```powershell
./build/bin/vbuilder plugin list --json
./build/bin/vbuilder plugin call parametric_box_wang --args '{"width":80,"depth":50,"height":12}' --json
./build/bin/vbuilder session status part.vbuilder --json
./build/bin/vbuilder patch part.vbuilder --apply patch.json --json
```

完整规范见 [docs/plugins.md](docs/plugins.md)。

### 远程插件、人类 GUI 与 Blender 能力对比

支持从 git 仓库或 HTTP(S) JSON 包安装插件，记录 git commit / HTTP sha256 溯源，能力默认拒绝、
需显式 `--grant` 授权；可 update / uninstall，并在 GUI 插件面板或 MCP 中管理。
GUI 检视面板列出每个 `LET` / `STAGE` / `CHECK` 的精确行号与 `vbuilder.patch/1` 定位器——
人与代理都能明确知道"要改哪里"，共享 CAS 版本避免互相覆盖。

```powershell
./build/bin/vbuilder plugin install https://github.com/user/plugin.git --as my_plugin --json
./build/bin/vbuilder compare blender --json
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui
./build/bin/vbuilder-gui examples/bracket.vbuilder
```

33 项能力与 Blender 的诚实对照见 [docs/blender-comparison.md](docs/blender-comparison.md)，
插件与 GUI 完整说明见 [docs/plugins.md](docs/plugins.md)。

## 游戏 3D 资产：glTF 2.0 标准，一键导出 Unity / UE5 / BlackEngine

vbuilder 专为**游戏 3D 资产制作**打造（人角色与地编为核心）。规范交换坐标系采用
**glTF 2.0（右手、Y 向上、+Z 向前、米）**——也是 BlackEngine 的原生格式；建模空间保持
右手 Z 向上（Blender/CAD 习惯）。一个 `--target` 自动解决轴向、左右手系、单位、轴心、
朝向、面绕序翻转与导入提示：

```powershell
vbuilder asset human --height 180 -o assets/hero.vbuilder      # 23 个部件 + 命名挂点
vbuilder export assets/hero.vbuilder --target blackengine --profile character --out assets/hero.glb
vbuilder export assets/hero.vbuilder --target ue5 --profile character --out build/hero_ue5.glb --native-obj build/hero_ue5.obj
vbuilder asset tilekit --grid 200 --wall 300 -o assets/tilekit.vbuilder
vbuilder export assets/tilekit.vbuilder --target unity --profile level_tile --pivot origin --out assets/tilekit.glb
vbuilder spec coords
```

每次导出前强制水密 + 正体积门禁，并生成 `<out>.asset.json`（原生轴向/单位、包围盒、网格尺寸、
挂点提示与引擎导入命令）。

**Blender 风格 GUI**（`pwsh ./scripts/build.ps1 -WithGui` → `./build/bin/vbuilder-gui`）：
顶部菜单/工作区、左侧工具栏、网格 3D 视口（Wire/Grid/XYZ 轴标）、右侧 Outliner 与属性面板
（Obj/Mod/Ses/Plug/Comp/Game）、底部带行号的脚本编辑器；直接显示精确文件行号与 patch 定位器。

完整说明见 [docs/game-assets.md](docs/game-assets.md) 与 [docs/blender-comparison.md](docs/blender-comparison.md)。

### 已验证的游戏资产样例

- **二次元女角色**：`examples/characters/anime_heroine.vbuilder` + `anime_heroine.rig.json`
  —— 46 个水密部件、23 关节、3 段烘焙 glTF 动画（Idle/Walk/Wave）、8 个布料/发丝模拟部件（挂点/风场/重力/3 胶囊碰撞体）、8 个命名挂点。
- **欧洲建筑地编**：`examples/levels/european_house.vbuilder` —— 76 个水密部件，严格 200 cm 网格，拱门/壁柱/阳台/阶梯山墙/坡屋顶。
- 两者均已导出 Unity / UE5 / BlackEngine 坐标并经 BlackEngine `GltfInspect` 校验通过。
