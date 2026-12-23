# vbuilder 跨平台使用与验证指南

vbuilder 100% 纯 Wang 编写，CLI 与 GUI 共用同一套 `vbuilder-pipe` 脚本、几何内核、`mesh_hash` 与检查器。本文是 macOS / Linux / Windows 三平台的构建、交叉编译、自动拉取与已验证边界的事实记录。

## 1. 平台支持矩阵（实测时间 2026-12-23）

| 平台 | CLI 构建 | CLI 运行与几何确定性 | GUI 构建 | GUI 运行与截图 | 说明 |
|---|---|---|---|---|---|
| macOS arm64（Apple Silicon） | native AOT 通过（约 4–6 s） | 通过；`mug` `mesh_hash=258830456`、`quad_plate` `mesh_hash=106367482` | native AOT 通过 | **通过**（Apple M4 OpenGL，`--capture` 出 1280×840 BMP，非全黑） | 主开发宿主之一 |
| Linux x86_64（Ubuntu 22.04） | native AOT 通过（约 10 s 含 GUI）；macOS 交叉 gnu CLI 约 1 s / musl 静态 CLI 约 3 s | **通过**；`mug` `mesh_hash=258830456`、`quad_plate` `mesh_hash=106367482`、`hex_nut` `mesh_hash=2090284890` 与 macOS/Windows 逐位一致 | native AOT 通过（23 模块）；macOS 交叉 gnu GUI 通过 | **native AOT 直跑通过**（打过动态链接补丁的 Wang，`xvfb-run` 下 Xvfb + llvmpipe OpenGL 直接启动，exit 0，截图像素与交叉版/`wang run` 完全一致） | 交叉 gnu GUI 见 §3、§4 |
| Windows x86_64（Win64） | 在 macOS 上用 `--target windows` 交叉编译通过（PE32+，Wang 内置链接器，无需 MSVC，含 `f490302` 约 1 s） | **真机通过**（`f490302` 交叉 PE 在 POKO-WINDOWS-DE 实跑，SHA-256 与 macOS 构建一致）：`mug=258830456`、`hex_nut=2090284890`、`quad_plate=106367482` 跨平台一致；`bracket` 水密 b=0、体积 `18802.453947`；MCP stdio 返回 2 条 JSON-RPC（6 tools） | `--target windows` 交叉编译通过（PE32+） | **真机通过**（桌面 NVIDIA RTX 5060 OpenGL，`vbuilder.exe gui` 自动找到 `vbuilder-gui.exe`，exit 0，约 0.5 s） | MCP stdin 已适配 freestanding PE |

### Windows freestanding PE 的 MCP stdin 处理

Wang 的 Win64 freestanding PE 后端把 `Io.ReadLine` 编译期桩为空串（`runtime_types.c` `wang_read_line` 的 `WANG_FREESTANDING` 分支，无 CRT stdio），直接调用会导致 MCP 启动即 EOF 退出。`src/Mcp.wang` 在 `os.platform() == "windows"` 分支改用 Win32 `ReadFile(GetStdHandle(-10))`（`Ptr.Resolve("kernel32.dll", ...)`）和固定 64 KiB 复用缓冲做行读取，支持 LF、CRLF、文件重定向与 PowerShell 管道输入（均已真机验证）。macOS / Linux 继续使用 `Io.ReadLine`（原生 AOT 已验证）。

跨平台几何一致性：简单基元与规则 CSG（`mug`、`quad_plate`、`hex_nut`）的 `mesh_hash`、`volume`、`bbox` 在不同宿主与架构（arm64 / x86_64、不同编译器构建）下逐位一致。复杂多面共面切（如 `bracket` 的平行通孔弦边细分）在不同编译器构建之间 `volume`、`tris`、`boundary_edges=0` 完全一致，但共面面片三角剖分的顶点排列顺序可能不同导致 `mesh_hash` 不同；跨编译器版本对照时以 `verify` 的水密性、体积与检查项通过为准，同一份编译器重复构建/重复运行哈希稳定。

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

## 3. 交叉编译（Win64 免 MSVC；Linux 自动 zig cc sysroot）

### Win64（Wang 内置 PE 链接器，无需 MSVC / Windows SDK）

```powershell
# 在 macOS 或 Linux 上交叉出 Windows x64 原生 CLI + GUI：
# 输出独立放在 build/windows/bin/ 下，不覆盖当前宿主 build/bin/ 里的二进制
pwsh -NoProfile -File ./scripts/build.ps1 -Target windows -WithGui
```

Win64 交叉产物已在 Windows 真机全量验证（见 §1）。

### Linux 交叉编译（macOS 上交叉出 Linux CLI / GUI）

Linux 交叉编译 C 运行时需要目标 libc 头文件（`stdio.h`）与库，直接用 macOS 的 `cc --target=x86_64-unknown-linux-musl` 会因缺 musl sysroot 报 `stdio.h file not found`。

`scripts/build.ps1` 已内置自动处理：当目标是含 `linux` 的交叉目标、且未显式设置 `TARGET_CC` / `CC_<target_label>` 时，自动在 `build/.cross-cc/` 生成 `zig cc` 包装脚本（zig 自带完整 musl 与 glibc 交叉 sysroot；若找不到 `zig` 会立即给出明确安装提示 `brew install zig`，不再报难懂的 C 头文件错误）：

```bash
# 1. 交叉 Linux GUI + CLI（推荐 GUI 用这个目标：动态 glibc，支持 dlopen X11/GLX）
#    自动调用 zig cc -target x86_64-linux-gnu，产出 PT_INTERP=/lib64/ld-linux-x86-64.so.2 的标准 ELF
pwsh -NoProfile -File ./scripts/build.ps1 -Target x86_64-unknown-linux-gnu -WithGui

# 2. 交叉纯静态 musl Linux CLI（无 GUI 需求时；零动态库依赖，任何 Linux 发行版可直跑）
#    自动调用 zig cc -target x86_64-linux-musl，musl 目标始终保持 -static
pwsh -NoProfile -File ./scripts/build.ps1 -Target linux -Force
```

实测结果（2026-12-23，在 Mac mini 交叉、上传到 Ubuntu 22.04 真机执行）：
- `x86_64-unknown-linux-gnu`：CLI+GUI 交叉构建 **1 s**；CLI `mug`/`hex_nut` `verify` 通过且 `mesh_hash` 与 Windows/Mac 一致；GUI native ELF 在 `xvfb-run` 下**直接运行**（不经解释器）OpenGL 开窗截图 exit 0。
- `linux`（`x86_64-linux-musl`）：纯静态 musl CLI 交叉构建 **3 s**；在 Ubuntu 上直跑 `spec` exit 0、`mug` `mesh_hash=258830456`、`hex_nut` `mesh_hash=2090284890` 全对。**不要用 musl 静态产物跑 GUI**（musl 静态不支持 `dlopen`）。

交叉目标产物位于 `build/<target>/bin/vbuilder[.exe]`（GUI 复制为同目录 `vbuilder-gui[.exe]`），交叉时脚本自动跳过宿主无法运行的二进制 smoke 与 native test（`smoke: "skipped-cross-target"`），必须在目标机实跑验收。

### 非 Windows 全新克隆的 GUI 依赖缓存引导（脚本已自动处理）

Wang 编译器目前在非 Windows 平台上，对已有 `wang.lock` 的项目执行普通 `wang get .` 不会补齐缺失的 typed Git 缓存，导致全新克隆首次 `build -WithGui` 报 `missing typed Git cache for dependency gui`；而精确安装接口 `--install <alias> --commit` 又仅 Windows 开放。

`scripts/build.ps1 -WithGui` 的处理：首次 GUI 编译若因该原因失败，会在 `build/.gui-dep-bootstrap/` 建隔离临时包按锁内 `tag` 解析 `wang-gui`，**严格核对解析出的 commit 与主仓 `wang.lock` 中的 commit 完全一致**（不一致立即报错拒绝漂移），再重试主包 GUI 构建，主仓 `wang.lock` 字节不变。

## 4. Linux GUI native AOT 动态链接修复与验证（重要）

- **原崩溃根因**：Wang Linux AOT 链接器对所有 glibc Linux 目标强制传 `-static`，而 `wang-gui` 在运行期用 `dlopen("libX11.so.6")` / `libGL.so.1` 加载动态库。在纯静态 glibc 进程里 `dlopen` 会把系统动态 glibc 再拉进同一进程，产生两套 libc 状态（malloc/TLS/stdio），在窗口初始化阶段直接 SIGSEGV（exit 139）。`wang run` 不崩只是因为解释器主进程本身是动态 glibc。
- **修复（Wang 链接器补丁，随仓附在 `patches/wang-linux-dlopen-dynamic.patch`）**：在 `crates/wang-aot/src/lib.rs` 中检测生成的 `.o` 是否引用 `wang_ptr_resolve` / `wang_ffi_resolve`（或启用插件宿主），若是且目标为 glibc Linux（非 musl），则 `linux_link_flags` 省略 `-static` 改动态链接 libc（仍带 `-no-pie -Wl,--gc-sections -lm -ldl -lpthread`）；纯 CLI 与 musl 目标继续保持 `-static` 自包含。同步更新了 `abi_no_unwind_tests.rs` 与单元测试 `linux_link_flags_default_static_unless_dlopen`。
- **使用打过补丁的 Wang Release 实测**（基线 Wang `7d7f4a0` + 上述补丁）：
  - macOS arm64 编译器 SHA-256：`ace03f5bba95c0d660f8ee0eca97d1f518512d8d490fe5368a7e39b9dd14b52e`（单测通过；`scripts/build.ps1 -WithGui` 13 个 native 测试文件与 smoke 全过）。
  - Linux x86_64 原生编译器 SHA-256：`c6f43fa6934500b61dbd9064072d9b8ceb37d9dd4532194850fc050551474c93`（单测通过；Linux 原生 `build-bin src/gui.wang` 10 s 出包，`file` 确认为 `interpreter /lib64/ld-linux-x86-64.so.2` 动态 ELF；`examples.test.wang` native **4/4**、`platform_paths.test.wang` native **3/3** 通过；GUI 二进制在 `xvfb-run` 下**直接运行** exit 0，截图均值 `0.161045`、标准差 `0.15498`，与交叉版 GUI 和 `wang run` 完全一致）。
- **给别人机器用**：若使用的 Wang 官方发行版尚未合入该补丁，Linux 上 GUI 可用 §3 交叉出的 gnu GUI 二进制直跑，或临时用 `wang run src/gui.wang -- ...` 解释器模式；纯静态未打补丁的 Linux native GUI 二进制仍会 SIGSEGV，不要把它当成正常行为。Linux GUI 需要系统已安装 `libX11.so.6`、`libGL.so.1`、`libXft.so.2` 等运行库；无头环境用 `xvfb-run -a -s "-screen 0 1280x840x24 +extension GLX"`。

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
