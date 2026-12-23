# vbuilder

**纯 Wang 实现的无头 3D 建模命令行 + MCP stdio 服务**，由自研脚本语言 **`vbuilder-pipe`**
（`.vbuilder` 文件）驱动。AI 代理和人可以编写小型参数化脚本，验证水密性等几何不变量，
逐级追踪管线以定位几何缺陷，并导出 GLB / OBJ / STL / PLY 以及 PNG 预览图。

- 语言：`vbuilder-pipe` v0.1，扩展名 `.vbuilder`（`.vb` 作为部分命令的输入别名接受）。
- 运行时：单个原生 Wang 二进制，无需安装 Python 解释器或其他依赖。
- 预览渲染器：零 GPU 的纯 Wang 正交 Z 缓冲 Gouraud 软件光栅化器。
- GUI：已落地为纯 Wang 原生 3D 建模编辑器（基于 `wang-gui` 原生门面 `open_native_window`，**macOS Metal / Windows DX12**，固定**纯 AOT** 打包）。支持轨道相机 3D 预览、脚本编辑、预设、材质插入、大纲跳转、格式化、保存与 GLB 导出。同时提供纯 Wang `fmt`/`symbols`/`lsp` 子命令与 VS Code 扩展（`editors/vscode`）。原 GUI 能力：
  打开的脚本每 500 ms 轮询并实时重载。

vbuilder 聚焦于**代码驱动、类 CAD 的参数化网格建模和代理工作流**。它不是通用 DCC：
没有雕刻、绑定、UV 编辑、动画或视频合成功能。

## 定位对比

| 维度 | vbuilder | Bob（参考） | Blender（参考） |
|---|---|---|---|
| 脚本语言 | 原创 `vbuilder-pipe`，显式 `|>` 与 `check` 断言 | Bob 自有管道脚本语言 | Python / `bpy` |
| 运行时依赖 | 单个原生 Wang 二进制，无 Python 运行时 | 基于 Python 的工具链 | 完整 Blender 安装 + Python |
| 调试方式 | 逐级 trace、确定性 `mesh_hash`、`--until-stage` 二分定位 | 见 Bob 仓库 | 大纲视图、修改器、Python 控制台 |
| 内置校验 | `verify` 命令：有限坐标、退化三角形、水密、体积为正、网格非空 | 见 Bob 仓库 | 几何检查插件 + 人工审查 |
| GUI | 纯 Wang 原生编辑器（macOS Metal / Windows DX12，纯 AOT），CLI 与 LSP 优先 | 见 Bob 仓库 | 原生完整 DCC 应用 |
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
