# vbuilder 跨平台使用与验证指南

> **v0.2.0 起平台口径（最高优先级，覆盖下文 v0.1.0 历史矩阵）**：vbuilder 属于涉及视觉的桌面应用，**只发布并验证 Windows (x86_64) 与 macOS (arm64)** 两个平台的纯 AOT CLI 产物（原生 GUI 若用 `-WithGui` 开启则同样仅限这两平台，且 GUI 暂缓作为主打，后续统一走 `wang-gui`）。**不发布 Linux 版本，不做 Linux 交叉编译，也不做 Linux 验证**（文中 Linux 相关矩阵为 v0.1.0 历史实测记录；唯一例外是 Bob 官方只发布 Linux 二进制，性能对比中的 Bob 对拍环境如实单独标注，不作为 vbuilder Linux 支持承诺）。若有人自行从源码在 Linux 编译，**永久最低基线为 Ubuntu 24.04 LTS（glibc 2.39），绝不低于 Ubuntu 22.04**。


vbuilder 100% 纯 Wang 编写：**headless CLI（默认纯 AOT）+ MCP stdio + LSP（`fmt`/`symbols`/`lsp`）+ 原生 3D 编辑器 GUI**（基于 `wang-gui` 原生 `open_native_window`：macOS **Metal**、Windows **Direct3D 12**，GUI 固定纯 AOT `--no-plugins`）。GUI 替代旧自绘 OpenGL viewer，不复用任何遗留 X11/GLX dlopen 代码，因此 **Linux 纯 musl 静态 GUI dlopen 崩溃问题不复存在**（Linux 只发行纯 AOT CLI/LSP 与静态/动态基线二进制）。CLI 与保留 GUI 共用同一套 `vbuilder-pipe` 脚本、几何内核、`mesh_hash` 与检查器。本文是 macOS / Linux / Windows 三平台的构建、交叉编译、自动拉取与已验证边界的事实记录。

**Linux 最低基线（永久）**：Ubuntu **24.04 LTS（glibc 2.39）**，不再以 Ubuntu 22.04 为基线。glibc 动态链接二进制按不高于目标基线的 glibc 符号版本构建（或使用 musl 静态零依赖产物，在任意 Linux 发行版直接运行）。

## 1. 平台支持矩阵（实测时间 2026-12-23）

| 平台 | CLI 纯 AOT 构建与运行 | Hybrid AOT（`-Plugins`） | 源码解释器（`wang run`） | GUI | 说明 |
|---|---|---|---|---|---|
| macOS arm64（Apple M4） | **129/129**（6.39 s）+ LSP **10/10** | **129/129**（6.44 s）+ LSP **10/10** | **129/129**（7 min 17 s）+ 14/14 Wang 测试文件 VM 模式全过 | **Metal 原生 GUI 纯 AOT 真机截图通过**（Apple M4） | Wang `fix/cross-aot-register` 编译 `feat/cli-pure-aot`；三模式 11 个 `mesh_hash` 完全一致 |
| Linux x86_64（Ubuntu 24.04 LTS 基线，glibc 2.39） | **129/129** musl 宿主全过 + **129/129** Ubuntu 24.04 chroot（30.96 s）+ **129/129** gnu chroot（27.36 s），LSP **10/10** | Hybrid 12 项单测组已验 | VM 14/14 测试文件全过 | Linux 不发行 GUI（Metal/DX12 仅 macOS/Windows） | 24.04 chroot（glibc `2.39-0ubuntu8.5`）实跑交叉产物全过 |
| Windows x86_64（Win64） | Mac 交叉纯 AOT **129/129**（1 min 4 s）+ LSP **10/10** | **121/121**（1 min 7 s），`plugins on` | **121/121**（9 min 37 s） | **DX12 原生 GUI 纯 AOT 真机截图通过**（`D3D12 GPU`） | Mac 零 MSVC 交叉出 Win64 CLI + DX12 GUI 在 POKO 真机全过 |

矩阵 121 项 / 10 组覆盖：version/help/spec、11 示例 verify、eval/override/export/scale、PNG 软件渲染、trace/dump-dir、inspect/check、MCP stdio JSON-RPC 端到端（6 工具 + image content）等。`scripts/test-cli-matrix.ps1` 输出单行 `MATRIX-RESULT` JSON 作为唯一通过判据。

### Windows freestanding PE 的 MCP stdin 处理

Wang 的 Win64 freestanding PE 后端把 `Io.ReadLine` 编译期桩为空串（`runtime_types.c` `wang_read_line` 的 `WANG_FREESTANDING` 分支，无 CRT stdio），直接调用会导致 MCP 启动即 EOF 退出。`src/Mcp.wang` 在 `os.platform() == "windows"` 分支改用 Win32 `ReadFile(GetStdHandle(-10))`（`Ptr.Resolve("kernel32.dll", ...)`）和固定 64 KiB 复用缓冲做行读取，支持 LF、CRLF、文件重定向与 PowerShell 管道输入（均已真机验证）。macOS / Linux 继续使用 `Io.ReadLine`（原生 AOT 已验证）。非 MCP 的管道输入（`pipe` 子命令）统一走 `src/main.wang` `read_stdin()` → 新增内建 `Io.ReadAllStdin() -> string`（Wang `66fee668` 起支持，freestanding Win64 用 `GetStdHandle(-10)` + `ReadFile` 读到 EOF，完整保留空行，AOT 与解释器逐字节一致）。

跨平台几何与哈希口径：`diag.mesh_hash` 对 **1e-4 量化（原 `floor(x*10000)` 实现保持不变）后的顶点位置多重集 + 规范化三角形角点坐标多重集**（绕序保持循环旋转取字典序最小、再稳定字典序排序）做纯整数混合，因此与顶点编号、列表输出顺序无关，且同一二进制重复运行 100% 一致。此前纯 AOT 与源码解释器在 `extruded_profile` 上出现哈希分叉的真根因已在 Wang 编译器定位并修复：寄存器快路径 `crates/wang-core/src/interp/register.rs` 对一元负号 `UnOp::Neg` 误用整数 `u64::wrapping_neg` 处理浮点位模式，导致 `-1e-10` 阈值变成巨大负数，使耳切 `point_in_tri` 内点判定在解释器寄存器叶函数路径误判（加 `Io.Println` 不走快路径结果就正确，正是这一差异暴露的）。修复后几何源码零改动即可三模式一致。

**`mesh_hash` 跨平台分组（如实记录，不伪装成全平台单一常数）**：

- 三模式一致性：**同一宿主、同一 libc 下，纯 AOT、Hybrid AOT、源码解释器的 11 个示例 `mesh_hash` 全部逐位一致**（Linux 三模式全等、macOS arm64 三模式全等、Windows 纯 AOT = Hybrid AOT）。原 `extruded_profile` 跨模式分叉根因（寄存器 `UnOp::Neg` 对浮点位模式做整数取负）已修复；原 `pipe` 在 Windows 解释器与 AOT 分叉根因（`Io.ReadLine` 在 freestanding Win64 桩为空 + `ReadLine` 吞空行）已改用 `Io.ReadAllStdin()` 修复（探针输入含空行的 `alpha\n\n\nbeta\n` 解释器与纯 AOT 输出逐字节相同）。
- 跨 libc/libm 差异：`flange`（48 段 `pipe`）与 `bracket` 含多次圆柱布尔 `cut`（BSP 共面判定对 `sin`/`cos` 末位精度敏感）。不同 C 运行时的 libm `sin/cos` 末位舍入差被几何布尔放大后落到相邻量化格，因此出现下述分组；其余 9 个示例在所有平台、所有模式下**完全相同**：
  - 公共 9 项：`extruded_profile=`893383807`、`gear_mount=1660686843`、`gear_spur=1092545041`、`hex_nut=139328182`、`mirrored_pair=680065725`、`mug=321782107`、`quad_plate=1641224250`、`sphere_cone_stack=2102253843`、`variants=703988308`。
  - G 组（Linux glibc：本机三模式 + Windows/macOS 交叉的 gnu ELF）：`bracket=1607360320`、`flange=1505260139`。
  - W 组（Win64 freestanding PE 纯 AOT/Hybrid + 各宿主交叉的 musl 静态 ELF）：`bracket=505606639`、`flange=1066192801`。
  - M 组（macOS arm64 native 三模式）：`bracket=1707528876`、`flange=173298894`。
  - Windows UCRT 源码解释器：`bracket=505606639`、`flange=1600018410`（仅 `flange` 与 W 组不同；三模式 121 项功能矩阵仍全过）。

基元回归常量 `prim.box(2,3,4)` 的 `mesh_hash` 参考值保持 `20898613`（见 `tests/verify_trace.test.wang`）。

## 2. 本机构建（在仓库根目录）

所有脚本均用 **pwsh 7**（跨平台 PowerShell），禁止用 Windows PowerShell 5.1。

```powershell
# 1. 解析编译器：-WangExe 参数 > WANG_EXE 环境变量 > 兄弟目录 ../wang/target/release/wang[.exe]
# 2. 构建 CLI（native AOT，默认纯 AOT 不带插件宿主），输出 build/bin/vbuilder[.exe] 并跑 tests/*.test.wang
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

Wang 编译器（`cross-aot` 修复版起）**内置零预装工具链交叉 C 编译**：对 Linux 交叉目标，若未显式设置 `TARGET_CC` / `CC_<triple>`，Wang 自动解析 `zig cc`（`WANG_ZIG`/`ZIG` 环境变量 → PATH 中的 `zig` → `~/.wang/tools/zig` 缓存的官方 Zig 0.14.1 → 首次自动从 ziglang.org 下载（≥4 MiB 自动启用 **16 路并发 HTTP Range 分块下载**，合并核对总长与硬编码 SHA-256，失败自动回退单流；Windows 子进程带 `CREATE_NO_WINDOW` 隐藏窗口，`tar` 解包缓存，支持 `WANG_ZIG_CACHE_DIR` 指定缓存根）；设 `WANG_ZIG_AUTO_DOWNLOAD=0` 可禁用联网下载）。`glibc` 目标固定 `zig cc -target <arch>-linux-gnu.2.39`，把 glibc 最低版本锁在 **Ubuntu 24.04 LTS（2.39）**；`--target linux`（musl）直接产静态自包含 ELF。`build.ps1` 不再生成临时 shell wrapper（避免 Windows 宿主无法执行 shell wrapper 的问题）。`build-bin` 默认纯 AOT（`plugins off`），交叉产物同样默认纯 AOT；只有显式 `-Plugins`（传 `--plugins`）才构建带插件宿主的 Hybrid 二进制。

```bash
# 1. 交叉 Linux gnu CLI（动态 glibc，锁 gnu.2.39 即 Ubuntu 24.04 LTS 基线）
#    自动调用 zig cc -target x86_64-linux-gnu.2.39，产出 PT_INTERP=/lib64/ld-linux-x86-64.so.2 的标准 ELF
pwsh -NoProfile -File ./scripts/build.ps1 -Target x86_64-unknown-linux-gnu

# 2. 交叉纯静态 musl Linux CLI（无 GUI 需求时；零动态库依赖，任何 Linux 发行版可直跑）
#    自动调用 zig cc -target x86_64-linux-musl，musl 目标始终保持 -static
pwsh -NoProfile -File ./scripts/build.ps1 -Target linux -Force
```

2026-12-23 终验实测（Wang `fix/cross-aot-register`（含 `41d4de09` 及并发下载提交），vbuilder `feat/cli-pure-aot`（`read_stdin` 已用 `Io.ReadAllStdin()`），全部默认纯 AOT `plugins off`；Linux 产物统一在 **Ubuntu 24.04 LTS chroot（glibc `2.39-0ubuntu8.5`）** 实跑 121 项矩阵）：

| 交叉宿主 | 目标三元组 / 参数 | 产物与依赖 | 在 Ubuntu 24.04 chroot 实测 |
|---|---|---|---|
| Windows x64（零预装 CC，Wang 自动拉 Zig） | `--target linux`（musl） | 静态 ELF（3.17 MB），`GLIBC_` 依赖 0 | **121/121**（31.73 s），hash 同 W 组 |
| Windows x64（零预装 CC，Wang 自动拉 Zig） | `--target x86_64-unknown-linux-gnu` | 动态 ELF（1.67 MB），`PT_INTERP=/lib64/ld-linux-x86-64.so.2`，最高 `GLIBC_` 引用 `2.38`（≤2.39） | **121/121**（30.63 s），hash 同 G 组 |
| Linux x64（全新空缓存触发新 16 路并发分块下载） | `--target linux`（musl） | 静态 ELF（自包含） | **121/121**（31.86 s），hash 同 W 组 |
| macOS arm64（Apple M4） | `--target linux`（musl） | 静态 ELF | **121/121**（33.33 s），hash 同 W 组 |
| macOS arm64（Apple M4） | `--target x86_64-unknown-linux-gnu` | 动态 ELF，最高 `GLIBC_` 引用 `2.34`（≤2.39） | **121/121**（30.50 s），hash 同 G 组 |

基线行为核对：交叉 gnu ELF 在 Ubuntu 22.04（glibc 2.35）上运行会因 `GLIBC_2.38`/`GLIBC_2.34` 版本高于 2.35 拒绝加载——这是**永久最低基线 Ubuntu 24.04 LTS（glibc 2.39）**的预期行为；musl 静态 ELF 无 glibc 版本约束。

- **零环境依赖交叉验证方法**：Windows 宿主机不设置 `TARGET_CC`/`CC`/`CC_<triple>`/`WANG_ZIG`/`ZIG`、缓存目录为全新空目录，仅传 `WANG_ZIG_CACHE_DIR`，Wang `build-bin` 自动并发下载官方 Zig 0.14.1 → SHA-256 校验 → 解压缓存 → `zig cc` 交叉编译与链接，无需目标机或宿主机预装 sysroot。对标 Go `CGO_ENABLED=0` 开箱交叉体验。
- **Win64 交叉**：Wang 内置 freestanding COFF 运行时 + in-tree PE 链接器，免 MSVC / Windows SDK / zig；产物在 Windows 真机 121/121 通过。
- **`linux-arm64`（`aarch64-linux-gnu` / `aarch64-linux-musl`）**：Linux x86_64 宿主交叉编译与链接通过（静态 AArch64 ELF），但当前验证环境无 arm64 Linux 真机且未安装 `qemu-aarch64`，实机运行标 **`[blocked]`（未实机运行）**。
- **`-Backend vm`（WBC）边界**：`wang build-bin --backend vm` 因 OOP 标量寄存器图尚不能完整 lowering 报 `E_WBC_INCOMPLETE`，当前 CLI 交付以纯 AOT（默认）/ Hybrid AOT（显式 `--plugins`）与 `wang run` 解释器三路径为准。
- **musl 静态 GUI 不支持**：musl 静态无动态加载器，`dlopen("libX11.so.6")` 运行期必报错，`build.ps1` 对 musl `-WithGui` 直接报错（GUI 暂缓，未来复用 `wang-gui`）。

交叉目标产物位于 `build/<target>/bin/vbuilder[.exe]`（GUI 复制为同目录 `vbuilder-gui[.exe]`），交叉时脚本自动跳过宿主无法运行的二进制 smoke 与 native test（`smoke: "skipped-cross-target"`），必须在目标机实跑验收。

### 非 Windows 全新克隆的 GUI 依赖缓存引导（脚本已自动处理）

Wang 编译器目前在非 Windows 平台上，对已有 `wang.lock` 的项目执行普通 `wang get .` 不会补齐缺失的 typed Git 缓存，导致全新克隆首次 `build -WithGui` 报 `missing typed Git cache for dependency gui`；而精确安装接口 `--install <alias> --commit` 又仅 Windows 开放。

`scripts/build.ps1 -WithGui` 的处理：首次 GUI 编译若因该原因失败，会在 `build/.gui-dep-bootstrap/` 建隔离临时包按锁内 `tag` 解析 `wang-gui`，**严格核对解析出的 commit 与主仓 `wang.lock` 中的 commit 完全一致**（不一致立即报错拒绝漂移），再重试主包 GUI 构建，主仓 `wang.lock` 字节不变。

## 4. 【legacy 历史 OpenGL GUI 记录，当前 GUI 暂缓】Linux GUI native AOT 动态链接修复与验证

- **原崩溃根因**：Wang Linux AOT 链接器对所有 glibc Linux 目标强制传 `-static`，而 `wang-gui` 在运行期用 `dlopen("libX11.so.6")` / `libGL.so.1` 加载动态库。在纯静态 glibc 进程里 `dlopen` 会把系统动态 glibc 再拉进同一进程，产生两套 libc 状态（malloc/TLS/stdio），在窗口初始化阶段直接 SIGSEGV（exit 139）。`wang run` 不崩只是因为解释器主进程本身是动态 glibc。
- **修复（Wang 链接器补丁，随仓附在 `patches/wang-linux-dlopen-dynamic.patch`）**：在 `crates/wang-aot/src/lib.rs` 中检测生成的 `.o` 是否引用 `wang_ptr_resolve` / `wang_ffi_resolve`（或启用插件宿主），若是且目标为 glibc Linux（非 musl），则 `linux_link_flags` 省略 `-static` 改动态链接 libc（仍带 `-no-pie -Wl,--gc-sections -lm -ldl -lpthread`）；纯 CLI 与 musl 目标继续保持 `-static` 自包含。同步更新了 `abi_no_unwind_tests.rs` 与单元测试 `linux_link_flags_default_static_unless_dlopen`。
- **修复已合入上游 Wang**：`neko233-com/wang` `main` commit `bd2822e563576c0e7651a6b6fd37db0f5dfbbdc3` 已内置该链接器逻辑（单测 `linux_link_flags_default_static_unless_dlopen`、`program_needs_dynamic_linux_detects_loader_symbols` 通过）。自 v0.1.0 起 GUI 已改为 `wang-gui` 原生 Metal（macOS）/ DX12（Windows）后端，Linux 只发行纯 AOT CLI（无 GUI/dlopen 依赖），因此该回贴补丁文件 `patches/wang-linux-dlopen-dynamic.patch` 已从仓库移除；链接器修复本就已在上游 Wang `main` 内置。
- **本轮实测编译器与产物**（2026-12-23）：
  - macOS arm64 Wang Release（源码 `bd2822e5`）SHA-256：`d8dd0df14d205468fded42c097b7e388391a61aa432cdbd3f2ca083009ae4a75`；`scripts/build.ps1 -WithGui` 全量 native 测试（12 个测试文件）与 smoke 全过。
  - Linux x86_64 本机编译器（含同一链接器逻辑）：本机原生 GUI 为 `interpreter /lib64/ld-linux-x86-64.so.2` 动态 ELF，`xvfb-run` 直跑 exit 0；同一补丁还消除了 `wang-fetch batch` 静态 glibc `dlopen libcurl` 的 SIGSEGV（BlackEngine `test-plugin-downloader.ps1` 在 Linux VM 返回 `ok:true`）。
- **Linux GUI 说明**：自 v0.1.0 起 GUI 只支持 macOS Metal 与 Windows DX12，Linux 只发行纯 AOT CLI + MCP + LSP，不再依赖 X11/OpenGL/dlopen 库，因此旧版纯静态 Linux GUI 的双 libc `SIGSEGV` 与 musl `dlopen` 崩溃均从架构上消除。

## 5. 跨平台路径与 `gui` 命令行为

- **路径分隔符**：`src/FsUtil.wang` 的 `normalize_sep` 统一把 `\` 归一为 `/`；`to_fs_path` 处理 `os.cwd()` 前缀剥离（Windows 下大小写不敏感，兼容根目录 `/` / `C:/` 尾斜杠）；`ensure_parent` 按归一后的 `/` 创建父目录；`ext_lower` 只在最后一个 `/` 分隔符之后匹配扩展名，目录名带点（如 `dir.v1/model`）不会误判后缀。
- **Wang `fs` 沙箱**：`fs.read_text` / `fs.write_text` / `fs.exists` 只能访问当前工作目录（cwd）树内文件，越界路径会报 `SandboxViolation`。因此 CLI 脚本输入、导出 `-o`、`--capture` 建议传 cwd 内相对路径（或位于 cwd 内的绝对路径，`to_fs_path` 会自动转相对）。GUI 自身写 `--capture` 走原生文件接口，但 `vbuilder gui` 的包装校验仍在沙箱内。
- **截图格式**：`wang-gui` 的 `capture` 在 macOS、Linux、Windows 三端都写标准 BMP（54 字节头 + 32 位像素，扩展名建议 `.bmp`）。如需 PNG，用系统转换工具（macOS `sips -s format png`、Linux `convert` / ImageMagick）或 Wang 内 PNG 编码模块转换。
- **`vbuilder gui` 当前行为（CLI-first）**：默认纯 AOT 构建只产出 headless CLI，不构建 GUI；直接运行 `gui` 会返回结构化错误 `E_GUI_NOT_FOUND`（hint 指向可选 GUI 构建或 `--gui-exe PATH`）。保留外部 GUI 启动兼容：查找顺序 `--gui-exe PATH` > `VB_GUI_EXE` > `build/bin/vbuilder-gui[.exe]` > `build/gui/vbuilder[.exe]`，找到才启动并透传退出码。后续正式 GUI 直接基于 `wang-gui`（macOS Metal、Windows Direct3D 12）实现，不在 vbuilder 内自研窗口渲染层；下表历史 OpenGL GUI 段落均为 legacy 记录。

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


## Go `CGO_ENABLED=0` 式零环境交叉与打包策略（当前实现事实）

- **Wang 默认打包 = 纯 AOT**：`wang build-bin` 默认 `--no-plugins`，产出自包含本机机器码二进制，不依赖 `.whm` 插件或动态插件宿主；仅显式 `--plugins`（`build.ps1 -Plugins`）用于需要热更新/插件宿主的 Hybrid AOT。GUI 无条件固定 `--no-plugins`。
- **交叉编译不依赖目标机工具链**：
  - Win64：Wang 内建 freestanding C 运行时（clang 交叉编译 `runtime-types-x64-windows.obj`，含 `Io.ReadAllStdin` 与 `Io.ReadChunk`）+ 内建 PE 链接器直接产 `.exe`（无需在构建机或目标机装 MSVC/Windows SDK；已验证从 macOS 交叉出 Win64 CLI 和 DX12 GUI 并在 Windows 真机运行）。
  - Linux：`zig cc` 零预装 sysroot 交叉（自动拉取并 SHA-256 校验缓存官方 Zig 0.14.1，16 路 HTTP Range 并发下载），`--target linux` 产全静态 musl ELF，`--target x86_64-unknown-linux-gnu` 锁 `gnu.2.39`（实测最高需求符号 `GLIBC_2.38 <= 2.39`，可在 Ubuntu 24.04 glibc 2.39 运行且永不退回 22.04 基线）。
- **LSP 增量 stdin**：`Io.ReadChunk(max: int64) -> bytes`（Wang `main` `1d88990f` 起提供，Win64 `.obj` 随 `6592d46a` 入库并真机验证）按系统 `read`/`ReadFile` 单次返回，不等 EOF，保证 `vbuilder lsp` 跨平台实时交互响应。
