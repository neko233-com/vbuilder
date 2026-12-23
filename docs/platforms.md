# vbuilder 跨平台使用与验证指南

vbuilder 100% 纯 Wang 编写，CLI 与 GUI 共用同一套 `vbuilder-pipe` 脚本、几何内核、`mesh_hash` 与检查器。本文是 macOS / Linux / Windows 三平台的构建、交叉编译、自动拉取与已验证边界的事实记录。

## 1. 平台支持矩阵（实测时间 2026-12-23）

| 平台 | CLI 构建 | CLI 运行与几何确定性 | GUI 构建 | GUI 运行与截图 | 说明 |
|---|---|---|---|---|---|
| macOS arm64（Apple Silicon） | native AOT 通过（约 4–6 s） | 通过；`mug` `mesh_hash=258830456`、`quad_plate` `mesh_hash=106367482` | native AOT 通过 | **通过**（Apple M4 OpenGL，`--capture` 出 1280×840 BMP，非全黑） | 主开发宿主之一 |
| Linux x86_64（Ubuntu 22.04） | native AOT 通过（约 4.7 s） | **通过**；`mug` `mesh_hash=258830456`、`quad_plate` `mesh_hash=106367482`，与 macOS 逐位一致 | native AOT **编译通过**（23 模块） | `wang run src/gui.wang` 解释器模式在 Xvfb + llvmpipe OpenGL 下**运行与截图通过**；静态 native AOT 运行见 §4 已知限制 | 解释器运行入口可独立出窗 |
| Windows x86_64（Win64） | 在 macOS / Linux 上用 `--target windows` 交叉编译通过（PE32+，Wang 内置链接器，无需 MSVC） | **真机通过**（POKO-WINDOWS-DE 原生执行 `vbuilder.exe`）：`mug` `mesh_hash=258830456`、`quad_plate` `mesh_hash=106367482` 与 macOS/Linux 逐位一致；反斜杠/带点目录导出与 `trace --dump-dir` 通过；MCP stdio 通过 | `--target windows` 交叉编译通过（PE32+） | **真机通过**（桌面 NVIDIA RTX 5060 OpenGL，`vbuilder.exe gui` 自动找到同目录 `vbuilder-gui.exe`、开窗截图并退出码 0，约 1.1 s） | Win64 交叉 exe 可直接在 Windows 运行；MCP stdin 已适配 freestanding PE |

### Windows freestanding PE 的 MCP stdin 处理

Wang 的 Win64 freestanding PE 后端把 `Io.ReadLine` 编译期桩为空串（`runtime_types.c` `wang_read_line` 的 `WANG_FREESTANDING` 分支，无 CRT stdio），直接调用会导致 MCP 启动即 EOF 退出。`src/Mcp.wang` 在 `os.platform() == "windows"` 分支改用 Win32 `ReadFile(GetStdHandle(-10))`（`Ptr.Resolve("kernel32.dll", ...)`）和固定 64 KiB 复用缓冲做行读取，支持 LF、CRLF、文件重定向与 PowerShell 管道输入（均已真机验证）。macOS / Linux 继续使用 `Io.ReadLine`（原生 AOT 已验证）。

跨平台几何一致性保证：脚本使用定点/双精度一致的算法路径，同一脚本在不同宿主、不同架构（arm64 vs x86_64）下 `mesh_hash`、`volume`、`bbox` 完全一致，可直接跨机器做 `verify` 对照。

## 2. 本机构建（在仓库根目录）

所有脚本均用 **pwsh 7**（跨平台 PowerShell），禁止用 Windows PowerShell 5.1。

```powershell
# 1. 解析编译器：-WangExe 参数 > WANG_EXE 环境变量 > 兄弟目录 ../wang/target/release/wang[.exe]
# 2. 构建 CLI（native AOT，--no-plugins），输出 build/bin/vbuilder[.exe] 并跑 tests/*.test.wang
pwsh -NoProfile -File ./scripts/build.ps1

# 3. 连同 GUI 一起构建，GUI 会被复制为 build/bin/vbuilder-gui[.exe]
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui

# 4. 若 Wang 编译器不在默认兄弟目录，显式指定：
pwsh -NoProfile -File ./scripts/build.ps1 -WangExe /path/to/wang -WithGui
```

`scripts/build.ps1` 在 Windows 下自动补 `.exe` 后缀；测试中的 `tests/cli_smoke.test.wang` 和 `tests/platform_paths.test.wang` 也按 `os.platform() == "windows"` 推导 `.exe`。

## 3. 交叉编译（无 Windows SDK / MSVC 也可出 Win64 原生包）

Wang Release 的 Win64 MSVC 后端在 macOS / Linux / Windows 上都使用内置 in-tree PE 链接器：

```powershell
# 在 macOS 或 Linux 上交叉出 Windows x64 原生 CLI + GUI：
# 输出独立放在 build/windows/bin/ 下，不覆盖当前宿主 build/bin/ 里的二进制
pwsh -NoProfile -File ./scripts/build.ps1 -Target windows -WithGui

# 同时支持 linux / linux-arm64 / macos / windows-arm64 等 Wang --target 名称：
pwsh -NoProfile -File ./scripts/build.ps1 -Target linux -SkipTests
```

交叉目标产物位于 `build/<target>/bin/vbuilder[.exe]`（GUI 为同目录 `vbuilder-gui[.exe]`），`wang build-bin` 的中间输出在 `build/<target>/gui/`。交叉编译时脚本自动跳过宿主无法运行的二进制 smoke 与 native test，并在 JSON 输出里标注 `"target":"windows","smoke":"skipped-cross-target"`——拿到目标宿主后再实跑 `spec` / `verify` 验收，绝不拿交叉产物冒充本机已验。

### 非 Windows 全新克隆的 GUI 依赖缓存引导（脚本已自动处理）

Wang 编译器目前在非 Windows 平台上，对已有 `wang.lock` 的项目执行普通 `wang get .` 不会补齐缺失的 typed Git 缓存，导致全新克隆首次 `build -WithGui` 报 `missing typed Git cache for dependency gui`；而精确安装接口 `--install <alias> --commit` 又仅 Windows 开放。

`scripts/build.ps1 -WithGui` 的处理：首次 GUI 编译若因该原因失败，会在 `build/.gui-dep-bootstrap/` 建隔离临时包按锁内 `tag` 解析 `wang-gui`，**严格核对解析出的 commit 与主仓 `wang.lock` 中的 commit 完全一致**（不一致立即报错拒绝漂移），再重试主包 GUI 构建，主仓 `wang.lock` 字节不变。

## 4. Linux GUI 的已知限制与可用路径（实测）

- **Wang Linux native AOT 默认纯静态链接（`static ET_EXEC`，无 `.dynamic` 段）**。`wang-gui` 在 Linux 运行期通过 `dlopen` 加载 `libX11.so.6` / `libGL.so.1`，在纯静态进程内会引入第二套动态 glibc 状态，实测在窗口初始化阶段 SIGSEGV（exit 139）。
- **可用路径（已实测通过）**：在 Linux 仓库根目录用 Wang Release 直接运行 GUI 入口（解释器主进程是动态链接可执行文件）：

```bash
./path/to/wang run src/gui.wang -- examples/quad_plate.vbuilder --capture build/lin-cap/shot.bmp --json
```

  实测在 Ubuntu 22.04 + Xvfb（`llvmpipe` OpenGL）下输出 `wang-gui OpenGL: llvmpipe (LLVM 15.0.7, 256 bits)` 与 `{"ok":true,"capture":...,"parts":12}`，截图非全黑。
- 桌面无头 CI 可使用 `xvfb-run -a -s "-screen 0 1280x840x24 +extension GLX"` 提供 X11/GLX 环境。Linux GUI 运行同样依赖系统存在 X11/OpenGL 运行库（`libX11.so.6`、`libGL.so.1`、`libXft.so.2`）。
- 此限制属于 Wang 上游静态链接后端与 `wang-gui` 运行期 `dlopen` 的组合问题，vbuilder 源码本身在 Linux 解释器模式下已验证可完整渲染交互。

## 5. 跨平台路径与 `gui` 命令行为

- **路径分隔符**：`src/FsUtil.wang` 的 `normalize_sep` 统一把 `\` 归一为 `/`；`to_fs_path` 处理 `os.cwd()` 前缀剥离（Windows 下大小写不敏感，兼容根目录 `/` / `C:/` 尾斜杠）；`ensure_parent` 按归一后的 `/` 创建父目录；`ext_lower` 只在最后一个 `/` 分隔符之后匹配扩展名，目录名带点（如 `dir.v1/model`）不会误判后缀。
- **Wang `fs` 沙箱**：`fs.read_text` / `fs.write_text` / `fs.exists` 只能访问当前工作目录（cwd）树内文件，越界路径会报 `SandboxViolation`。因此 CLI 脚本输入、导出 `-o`、`--capture` 建议传 cwd 内相对路径（或位于 cwd 内的绝对路径，`to_fs_path` 会自动转相对）。GUI 自身写 `--capture` 走原生文件接口，但 `vbuilder gui` 的包装校验仍在沙箱内。
- **截图格式**：`wang-gui` 的 `capture` 在 macOS、Linux、Windows 三端都写标准 BMP（54 字节头 + 32 位像素，扩展名建议 `.bmp`）。如需 PNG，用系统转换工具（macOS `sips -s format png`、Linux `convert` / ImageMagick）或 Wang 内 PNG 编码模块转换。
- **`vbuilder gui` 查找顺序**：`--gui-exe PATH` 显式参数 > 环境变量 `VB_GUI_EXE` > 当前目录 `build/bin/vbuilder-gui[.exe]` > 当前目录 `build/gui/vbuilder[.exe]`。调用时会把 GUI 可执行文件和脚本路径转成绝对路径，避免跨目录启动歧义；`vbuilder gui` 同步等待 GUI 进程退出并透传退出码与 stdout/stderr。

## 6. 与 BlackEngine 默认 skill 自动拉取的跨平台配合

BlackEngine 默认 skill 通过 `tools/ensure-vbuilder.ps1`（由 `tools/default-skills.ps1` 调用）把 vbuilder 拉取到 BlackEngine 兄弟目录 `../vbuilder` 并用 `Invoke-BeBuildBin` 构建 native CLI 到该仓库 `build/bin/vbuilder[.exe]`：

- `ensure-vbuilder.ps1` 与 `default-skills.ps1` 全部使用 pwsh 跨平台语法、`Join-Path` 与 BlackEngine `Invoke-BeProcess`（无 shell 字符串拼接）。
- 产物定位由 `scripts/build-cache.ps1` 的 `Get-BeBuiltExecutable` 自动扫描（Windows 下自动识别 `.exe`）。
- 构建完成后自动执行 `vbuilder spec` 冒烟；Windows / Linux / macOS 上拉取与冒烟命令相同：

```powershell
pwsh -NoProfile -File ./tools/ensure-vbuilder.ps1 -Action Ensure
pwsh -NoProfile -File ./tools/default-skills.ps1 -Action Ensure
```

## 7. 跨平台测试入口

- `tests/platform_paths.test.wang`：Windows 反斜杠分隔符、带点目录名扩展名识别、cwd 前缀剥离、嵌套反斜杠目录写入/读取。
- 各平台本机增量验收命令：

```bash
wang test tests/platform_paths.test.wang --native
wang test tests/cli_smoke.test.wang --native
./build/bin/vbuilder verify examples/mug.vbuilder --json
./build/bin/vbuilder verify examples/quad_plate.vbuilder --json
```
