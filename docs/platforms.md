# vbuilder 构建平台

支持 Windows x86_64 和 macOS arm64，不构建、发布或验证 Linux 目标。

| 产物 | 源入口 | 默认模式 |
|---|---|---|
| `build/bin/vbuilder[.exe]` | `src/gui.wang` | 纯 AOT 桌面；Windows 使用 GUI 子系统，DX12 / Metal 负责原生呈现 |
| `build/bin/vbuilder-cli[.exe]` | `src/main.wang` | 纯 AOT 无头工具；无需初始化窗口或 GUI 依赖 |

## PowerShell 7

```powershell
# 可用 -WangExe 或 WANG_EXE 指定已经验证的 Release 编译器
pwsh -NoProfile -File ./scripts/build.ps1
# 仅构建 CLI，跳过 GUI 依赖解析；-SkipTests 仍执行 spec 冒烟
pwsh -NoProfile -File ./scripts/build.ps1 -CliOnly -SkipTests
# 在 macOS 上用 Wang 的 PE 链接器构建 Win64 CLI
pwsh -NoProfile -File ./scripts/build.ps1 -CliOnly -Target windows -SkipTests
```

编译器优先级：`-WangExe`、进程 `WANG_EXE`、Windows 用户级 `WANG_EXE`、相邻
`../wang/target/release/wang[.exe]`。显式路径无效直接错误，不查 PATH 或 debug。
Wang 版本号相同不代表具备相同的标准库。此次 Windows 验证使用 Wang
`1.0.0` 的 main 修订 `277ad10a`，`wang-gui` 使用锁定的 v0.5.0。
安装 Wang 后，常规编辑和导出不需要外部 DCC；从源码首次构建 GUI 需要取得锁定包。

`-WithGui` 仅用于兼容旧调用；默认已构建 GUI。`-Plugins` 仅对本机 CLI 开启混合 AOT。
构建脚本将两个入口分别暂存，避免同包同名产物覆盖。在未设置 `WANG_HOME` 时默认使用
`build/wang-home`；若缺少 typed Git 缓存，仅在隔离的 `build/.gui-dep-bootstrap`
内解析同一 tag，并比对 `wang.lock` 的 commit，不接受漂移。

跨目标输出在 `build/<target>/bin/`，跳过不能在宿主执行的检查。必须在目标平台重新执行
[测试流程](testing.md)，跨编译成功不等于在目标平台做过 GUI 或游戏运行验收。


## 发布候选与跨平台夹具（VB-045/046/189/190/200）

新增纯 PowerShell 7 脚本（无 Python，临时产物全部位于 `build/`）：

- `scripts/compare-platform-samples.ps1`：在 CLI 二进制上运行固定 19 个样例（geometry / examples / characters / game project / project build），记录 SHA-256、精确字段、浮点数值与容差、相对仓库的归一化路径，并可与 `-BaselinePath` 基线做差异比较。默认报告 `build/release-fixtures/platform-samples-<platform>-<arch>.json`。缺少 macOS arm64 基线或非 Windows 主机时在报告中写入 `unverified_environment`，不会伪造跨平台通过；`-SelfTest` 为 7 项纯 PS 自检。
  ```powershell
  pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -Binary ./build/bin/vbuilder-cli.exe
  # 另一个目标平台生成基线后对比：
  pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -BaselinePath ./build/release-fixtures/platform-samples-macos-arm64.json
  ```
  参数：`-Binary`、`-ReportPath`、`-BaselinePath`、`-ToleranceAbs`、`-ToleranceRel`、`-WorkDir`、`-KeepWork`、`-SelfTest`。
- `scripts/test-release-chain.ps1`：复制已构建的纯 AOT CLI+GUI 到自包含 `release/` 目录并写 `release-manifest.json`，检查体积（≥1 MiB），在隔离工作目录、清空环境（无 `WANG_EXE`/`WANG_HOME`、最小 PATH）中运行 `spec`、`verify`、`eval`+PNG 渲染、`export` GLB+manifest、GUI `--capture` BMP。可用 `-Target` + `-WangExe` 触发 CLI-only 跨构建检查（不联网，编译器缺失记录为 untested）；跨目标二进制不在目标 OS 执行。默认报告 `build/release-chain/release-chain.json`；`-SelfTest` 为 5 项纯 PS 自检。
- `scripts/engine-fixture-report.ps1`：探测 BlackEngine / Unity / Unreal 的根目录、可执行文件、版本与已有日志，报告默认 `build/release-fixtures/engine-fixtures.json`。仅在通过 `-<Engine>FixtureCommand` 或 `VBUILDER_BLACKENGINE_FIXTURE_CMD` / `VBUILDER_UNITY_FIXTURE_CMD` / `VBUILDER_UNREAL_FIXTURE_CMD` 配置了夹具命令并实际执行成功（exit 0）时才记录 `passed`；仅检测到安装或仅有 CPU/软件适配器一律记录 `untested` / `runtime_verified: false`。执行日志写入 `build/release-fixtures/engine-logs/`；配置的命令失败则脚本以非零退出。`-SelfTest` 为 6 项纯 PS 自检。
- `scripts/release-candidate.ps1`：发布候选总验收，每套件使用全新空 `VBUILDER_HOME` 与工作目录，报告写入 `build/release-candidate/<run>/report.json`，含 `passed` / `failed` / `untested` / `non_target` 列表与 Windows/macOS 状态；游戏引擎条目按用户范围固定标记 `status=skipped`，不阻塞验收。
  - `-Mode Full`：完整套件（ownership、build check、Quick/Native/Geometry tiers、studio-cli、desktop-journey、capability docs、hygiene、短 soak、platform report、release chain；可选 `-Rebuild`）。游戏引擎（Unity/Unreal/BlackEngine）验证按用户要求全部跳过，不再调用 engine-fixture-report。
  - `-Mode Limited`：有界模式，跳过重型 Geometry tier（明确标为 untested），soak 2 轮；`ok` 只表示已执行范围通过，`full_suite_run_complete=false`。
  - `-Mode SelfTest`：7 项纯 PS 运行器/报告逻辑自检，不执行产品验收。
  ```powershell
  # 完整发布候选（在两种目标平台各自执行；需要时加 -Rebuild）
  pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Full
  # Windows 有界验收（本次运行方式）
  pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Limited
  pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode SelfTest
  ```

### 2026-12-27 Windows x64 实测与诚实限制

- `compare-platform-samples.ps1`：19/19 样例通过；报告 `build/release-fixtures/platform-samples-windows-x64.json`，未提供 macOS arm64 基线，`unverified_environment` 明确包含 `macos-arm64`；`-SelfTest` 7/7。
- `test-release-chain.ps1`：自包含发布链 17/17 检查通过（`build/release-chain/work-windows-final/release/`，含 CLI+GUI 复制、体积、隔离 `spec`/`verify`/`eval` PNG/`export` GLB/`gui` BMP D3D12 截图与 manifest）；`-SelfTest` 5/5。
- `engine-fixture-report.ps1`：检测到 BlackEngine 根 `../BlackEngine`（git `v0.3.0-273-gcf805c3`，无夹具命令）与 Unity `7000.0.0a21_b2c0d9d3a6f3`（`C:/Program Files/Unity/Hub/Editor/7000.0.0a21/Editor/Unity.exe`）；Unreal 未检测到。三者均为 `untested`、`runtime_verified=false`；未伪造真实引擎通过。`-SelfTest` 6/6。
- `release-candidate.ps1 -Mode Limited`：`ok=true`、`full_suite_run_complete=false`；12 个已执行套件全部通过，`tier_geometry` 因 Limited 跳过为 untested；`passed` 含 `platform:windows-x64`，`untested` 含 `platform:macos-arm64` 与 `engine:blackengine/unity/unreal:runtime:untested`，`non_target` 为 `platform:linux-x64`、`platform:linux-arm64`。
- 未验证/非目标：macOS arm64 实机运行与 GUI/Metal 验收、Linux（不构建、不发布、不验证）；游戏引擎（VB-189/190）按用户最新要求跳过，不阻塞发布候选。跨构建成功不等于目标平台验收通过。
- Batch 8（2026-12-27，Blender 对标验证范围）：`release-candidate.ps1 -Mode Full` 在当前脚本下执行 12/12 套件通过（`passed=13` 含 Windows 平台项、`failed=0`、`untested=1` 仅 `platform:macos-arm64`、`non_target=2` Linux；Unity/Unreal/BlackEngine 三项 `status=skipped`，不阻塞验收），报告 `build/release-candidate/windows-x64-batch8-final/report.json`。真实 Blender 5.4 工程 `.blend` 导入/原生工程检查构建、Blender 能力表与测试证据见 [testing.md](testing.md) 与 [blend.md](blend.md)。
- Batch 9（2026-12-27）：`release-candidate.ps1 -Mode Full`（引擎跳过）Windows x64 12/12 suites 通过（13 passed / 0 failed / 1 untested [macos-arm64] / 2 non-target；engines 3 skipped），报告 `build/release-candidate/windows-x64-batch9-final/report.json`；桌面 QuadView/ViewportCache 接线与 P11 深度 Blender 迁移验证见 [testing.md](testing.md)、[blend.md](blend.md)。
