# vbuilder 跨平台使用与验证指南

vbuilder 100% 纯 Wang 编写，**CLI 优先**（GUI 暂缓、后续复用 `wang-gui` 跨平台 GPU 后端 Metal/DX12）。本文是 macOS / Linux / Windows 三平台的 CLI 构建、交叉编译、运行模式与已验证边界的事实记录。

> **Linux 永久最低基线：Ubuntu 24.04 LTS（noble，glibc ≥ 2.39）**。自 2026-12-23 起不再把 Ubuntu 22.04 作为支持基线（22.04 上的旧数字仅为历史测量环境，不作当前兼容承诺）。推荐直接用 musl 静态交叉产物（任意发行版零依赖直跑），或在 Ubuntu 24.04+ 上运行原生 gnu 构建。

## 1. 平台支持矩阵（实测时间 2026-12-23）

| 平台 | CLI 构建 | CLI 运行与几何确定性 | GUI 构建 | GUI 运行与截图 | 说明 |
|---|---|---|---|---|---|
| macOS arm64（Apple Silicon） | native AOT 通过（含全量测试） | **native 直跑通过**：6 示例全部 `ok=true` 无超时；`mug=321782107`、`quad_plate=1641224250`、`hex_nut=139328182`、`gear_mount=1660686843` 与交叉 Win64/Linux 逐位一致 | native AOT 通过 | **通过**（Apple M4 OpenGL，`--capture` 出 1280×840 BMP） | Wang `bd2822e5`（SHA `d8dd0df1…`） |
| Linux x86_64（Ubuntu 22.04） | native AOT 通过；macOS 交叉 gnu（动态 glibc）/ musl（静态）均通过 | **交叉 gnu 与交叉 musl 二进制实跑全部 rc=0、无超时**（`flange` 分别约 8.4 s / 10.8 s）；6 示例哈希与 Win64 交叉产物 6/6 逐位一致 | 交叉 gnu GUI native AOT 通过（动态 ELF，`ld-linux-x86-64.so.2`） | **交叉 gnu GUI native AOT 直跑通过**：Xvfb + llvmpipe，`--capture` exit 0，1280×840，像素均值 `0.160892` | musl 静态 CLI 纯自包含；musl GUI 静态不能 dlopen X11（脚本已拒绝） |
| Windows x86_64（Win64） | macOS 交叉 `windows` 通过（PE32+，Wang 内置 PE 链接器，免 MSVC） | **Windows 真机交叉 exe 直跑全部 rc=0**：6 示例哈希与 Linux 交叉 gnu/musl **6/6 逐位一致**（`flange` 约 5.6 s）；MCP `initialize`/`tools/list` 返回合法 JSON-RPC | `-Target windows -WithGui` 交叉通过（PE32+） | **交叉 exe 在主桌面直跑通过**：RTX 5060 OpenGL，`--capture` exit 0，1264×801，像素均值 `0.157807` | Windows 本机原生编译仍 `[blocked]`（该测试机无 MSVC/MinGW，交叉产物已真机跑通） |

### Windows freestanding PE 的 MCP stdin 处理

Wang 的 Win64 freestanding PE 后端把 `Io.ReadLine` 编译期桩为空串（`runtime_types.c` `wang_read_line` 的 `WANG_FREESTANDING` 分支，无 CRT stdio），直接调用会导致 MCP 启动即 EOF 退出。`src/Mcp.wang` 在 `os.platform() == "windows"` 分支改用 Win32 `ReadFile(GetStdHandle(-10))`（`Ptr.Resolve("kernel32.dll", ...)`）和固定 64 KiB 复用缓冲做行读取，支持 LF、CRLF、文件重定向与 PowerShell 管道输入（均已真机验证）。macOS / Linux 继续使用 `Io.ReadLine`（原生 AOT 已验证）。

跨平台几何与哈希口径（2026-12-23 最终实测）：`diag.mesh_hash` 对 **1e-4 量化后的顶点位置多重集 + 规范化三角形角点坐标多重集**（绕序保持循环旋转取字典序最小、再稳定字典序排序）做纯整数混合，因此**与顶点编号、顶点/三角形列表顺序、BSP 多边形输出顺序无关**，且同一二进制重复运行 100% 一致。`mesh_hash` 只在哈希内部规范化，不会重排 CSG 中间网格，避免改变串联布尔运算的 BSP 切平面选择（曾因此导致 `flange` 组合细分爆炸超时，已根除并验证恢复秒级通过）。

| 示例 | Win64 交叉 & Linux 交叉 gnu/musl（同一交叉编译器） | macOS arm64 native | Linux x86_64 本机编译 | 全平台一致的 `tris` / `volume` / `b` |
|---|---|---|---|---|
| `mug` | `321782107` | `321782107` | `321782107` | `914` / `85256.783447` / `0` |
| `quad_plate` | `1641224250` | `1641224250` | `1641224250` | `12` / `48000.0` / `0` |
| `hex_nut` | `139328182` | `139328182` | `139328182` | `332` / `2433.934658` / `0` |
| `gear_mount` | `1660686843` | `1660686843` | `1660686843` | `128` / `12485.780609` / `0` |
| `bracket` | `505606639` | `1707528876` | `1607360320` | `1072` / `18802.453947` / `0` |
| `flange` | `1066192801` | `173298894` | `1505260139` | `9334` / `20988.406248` / `0` |

如实说明边界：固定量化网格（`floor(x*10000)`）在坐标恰好贴近网格边界时，跨 CPU 架构/不同编译器代码生成路径的极微小浮点差（~1e-9 级）会让极少数坐标落到相邻量化格，导致 `bracket`、`flange` 跨编译器构建的 `mesh_hash` 不同，但 `tris`、`volume`（6 位小数）与水密性完全一致；同一交叉编译器出的 Win64 与 Linux gnu/musl 产物 6/6 哈希逐位一致。基元回归常量 `prim.box(2,3,4)` 的 `mesh_hash` 为 `20898613`（见 `tests/verify_trace.test.wang`）。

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

实测结果（2026-12-23，Mac mini 交叉 → Ubuntu 22.04 真机直跑）：
- `x86_64-unknown-linux-gnu`：CLI+GUI 交叉构建通过（gnu 动态 ELF，`PT_INTERP=/lib64/ld-linux-x86-64.so.2`）；6 个示例 `verify` 全部 rc=0（`flange` 8.4 s），哈希与 Win64 交叉 6/6 一致；GUI native ELF 在 `xvfb-run` 下直接运行 `--capture` exit 0（注意脚本文件与 `--capture` 路径传 cwd 内相对路径，传 `../examples/...` 会触发 Wang 沙箱拒绝导致空场景）。
- `linux`（`x86_64-linux-musl`）：纯静态 musl CLI 交叉构建通过（`statically linked`）；6 个示例 `verify` 全部 rc=0（`flange` 10.8 s），6/6 哈希与 gnu/Win64 交叉一致。**musl 静态 GUI 不支持**（musl 静态无动态加载器，`dlopen("libX11.so.6")` 运行期必报错），`build.ps1` 对 musl `-WithGui` 直接报错并提示改用 gnu 目标。
- `linux-arm64`：交叉 CLI+GUI 编译链接通过（静态 AArch64 ELF）；本测试环境无 arm64 Linux 机器且 VM 未装 qemu-aarch64，真机运行标为 `[blocked]`。

交叉目标产物位于 `build/<target>/bin/vbuilder[.exe]`（GUI 复制为同目录 `vbuilder-gui[.exe]`），交叉时脚本自动跳过宿主无法运行的二进制 smoke 与 native test（`smoke: "skipped-cross-target"`），必须在目标机实跑验收。

### 非 Windows 全新克隆的 GUI 依赖缓存引导（脚本已自动处理）

Wang 编译器目前在非 Windows 平台上，对已有 `wang.lock` 的项目执行普通 `wang get .` 不会补齐缺失的 typed Git 缓存，导致全新克隆首次 `build -WithGui` 报 `missing typed Git cache for dependency gui`；而精确安装接口 `--install <alias> --commit` 又仅 Windows 开放。

`scripts/build.ps1 -WithGui` 的处理：首次 GUI 编译若因该原因失败，会在 `build/.gui-dep-bootstrap/` 建隔离临时包按锁内 `tag` 解析 `wang-gui`，**严格核对解析出的 commit 与主仓 `wang.lock` 中的 commit 完全一致**（不一致立即报错拒绝漂移），再重试主包 GUI 构建，主仓 `wang.lock` 字节不变。

## 4. Linux GUI native AOT 动态链接修复与验证（重要）

- **原崩溃根因**：Wang Linux AOT 链接器对所有 glibc Linux 目标强制传 `-static`，而 `wang-gui` 在运行期用 `dlopen("libX11.so.6")` / `libGL.so.1` 加载动态库。在纯静态 glibc 进程里 `dlopen` 会把系统动态 glibc 再拉进同一进程，产生两套 libc 状态（malloc/TLS/stdio），在窗口初始化阶段直接 SIGSEGV（exit 139）。`wang run` 不崩只是因为解释器主进程本身是动态 glibc。
- **修复（Wang 链接器补丁，随仓附在 `patches/wang-linux-dlopen-dynamic.patch`）**：在 `crates/wang-aot/src/lib.rs` 中检测生成的 `.o` 是否引用 `wang_ptr_resolve` / `wang_ffi_resolve`（或启用插件宿主），若是且目标为 glibc Linux（非 musl），则 `linux_link_flags` 省略 `-static` 改动态链接 libc（仍带 `-no-pie -Wl,--gc-sections -lm -ldl -lpthread`）；纯 CLI 与 musl 目标继续保持 `-static` 自包含。同步更新了 `abi_no_unwind_tests.rs` 与单元测试 `linux_link_flags_default_static_unless_dlopen`。
- **修复已合入上游 Wang**：`neko233-com/wang` `main` commit `bd2822e563576c0e7651a6b6fd37db0f5dfbbdc3` 已内置该链接器逻辑（单测 `linux_link_flags_default_static_unless_dlopen`、`program_needs_dynamic_linux_detects_loader_symbols` 通过）。`patches/wang-linux-dlopen-dynamic.patch` 仅留给尚未升级到 `bd2822e5` 的旧 Wang 源码回贴使用。
- **本轮实测编译器与产物**（2026-12-23）：
  - macOS arm64 Wang Release（源码 `bd2822e5`）SHA-256：`d8dd0df14d205468fded42c097b7e388391a61aa432cdbd3f2ca083009ae4a75`；`scripts/build.ps1 -WithGui` 全量 native 测试（12 个测试文件）与 smoke 全过。
  - Linux x86_64 本机编译器（含同一链接器逻辑）：本机原生 GUI 为 `interpreter /lib64/ld-linux-x86-64.so.2` 动态 ELF，`xvfb-run` 直跑 exit 0；同一补丁还消除了 `wang-fetch batch` 静态 glibc `dlopen libcurl` 的 SIGSEGV（BlackEngine `test-plugin-downloader.ps1` 在 Linux VM 返回 `ok:true`）。
- **旧 Wang 产物注意**：未打补丁/未升级到 `bd2822e5` 的 Wang 编译出的纯静态 glibc GUI 二进制仍会因双 libc 而 SIGSEGV，不要把旧二进制当正常行为。Linux GUI 需要系统安装 `libX11.so.6`、`libGL.so.1`、`libXft.so.2` 等运行库；无头环境用 `xvfb-run -a -s "-screen 0 1280x840x24 +extension GLX"`。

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
