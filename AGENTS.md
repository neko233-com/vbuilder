# AGENTS.md — vbuilder

## Mission

- 新角色按[夜希手册增订版](skills/skill-character-3d/references/edition.md)和[同版三视图](skills/skill-character-3d/references/three-views.md)研究建模，独立检查脸型、分束、衣装层次与轮廓。露弥仅作旧工程兼容性测试，禁止用于新模型底稿、默认场景、宣传图和发布演示。首帧未获认可前不公开展示候选角色。

- 产品方向是将游戏 3D 制作工作流内置于 vbuilder，以 BlackEngine 为首要运行时，把模型、骨骼、动作、材质、装备、场景与关卡交付串起来。PBR 和 NPR 是同一份可编辑资产的两种渲染需求，包含卡通和其他风格化着色。通用编解码、格式解析与设备能力优先完善并复用 Wang 库。制作和运行逻辑使用 Wang，禁止引入 bpy 或依赖外部 DCC 才能完成编辑。允许使用真实 DCC 检查导出文件。对标清单作为回归参考，按实际生产工作流验收。
- 产品优先级：游戏角色（建模、绑定、动画与装备）、模块化建筑、关卡地编及其引擎交付。优先接通同一份可编辑场景的桌面、Agent 与导出流程；视口与渲染优先使用 GPU。区分 GPU 计算、窗口显示与 CPU 回退，不以功能清单百分比替代游戏制作可用性。

`vbuilder` is 100% pure Wang and **CLI-first**: pure AOT headless 3D modeling CLI, project workflow (`project init|check|build`), MCP stdio server, LSP server (`fmt`/`symbols`/`lsp` subcommands), plus a native 3D editor GUI (included by default, omit with `-CliOnly`) built on `wang-gui` native `open_native_window` (macOS Metal / Windows Direct3D 12; GUI is always pure AOT, CLI defaults to pure AOT unless `-Plugins` hybrid is explicitly requested). Its self-maintained scripting
language is **`vbuilder-pipe`** (version `0.1`), canonical file extension **`.vbuilder`**
(`.vb` is accepted as an input alias by some commands). Scripts build watertight triangle
meshes, assert geometry invariants, trace pipeline stages, and export GLB / OBJ / STL / PLY
plus PNG previews.

- Language identity: `language: "vbuilder-pipe"`, `language_version: "0.1"`,
  reported by `vbuilder-cli spec --json` as `"schema":"vbuilder.spec/1"`.
- vbuilder-pipe is an **original grammar** with the explicit `|>` operator. It is NOT
  compatible with Bob-Pipe or Sculta-Pipe. Bob and Sculta are only product/workflow
  inspirations (see `THIRD_PARTY_NOTICES.md`).
- The single `|` pipe operator is rejected by vbuilder-pipe with an error hint to use `|>`.

## Hard constraints

- Engine, tools, scripts and business code are 100% Wang (`.wang`). Shell entry points use
  pwsh 7 only. **No Python, C/C++, C#, Rust, Go, `go.mod`**; never invoke `python3` in a
  command. Existing historical files aside, do not add new `.py`.
- All temporary / verification artifacts live inside this repo under `build/`. Never write to
  system temp dirs (`/tmp`, `%TEMP%`) or outside the project tree.
- Do not modify sibling repositories `../wang`, `../wang-gui`, `../BlackEngine` unless
  explicitly assigned to you.
- Only `.vbuilder` extension is auto-associated by the VS Code extension; `.vb` is accepted by CLI commands as an input alias but must not hijack VB.NET files.
- **Platform scope (v0.2.0+)**: vbuilder is a visual desktop tool and ships / verifies **only Windows (x86_64) and macOS (arm64)**. Do NOT release Linux packages, cross-compile for Linux, or validate on Linux. If someone builds from source on Linux anyway, Ubuntu **24.04 LTS (glibc 2.39)** remains the permanent minimum baseline (never target Ubuntu 22.04).
- Pure AOT (`plugins off`, no cgo/shared-library plugin host) is the default build and package mode for both `vbuilder` and user models (`vbuilder` CLI itself is a pure AOT tool). Hybrid AOT (`-Plugins`) or source interpreter is only for hot-reload/plugin experiments. Prefer the built-in freestanding PE linker for Windows cross-builds. Validate native FFI bindings on their target host and record any actual toolchain prerequisites.
- Showcase assets: curated models and compressed screenshots MAY live in `demo/` (with `demo/README.md` and embedded previews in `README.md`); binary test meshes elsewhere in git are forbidden and fetched from GitHub Releases (`neko233-com/vbuilder-open-library` Release `models-v1`) via `scripts/fetch-assets.ps1` into `.cache/assets/`.
- During the current rapid-build phase the owner authorizes phased commits and fast-forward pushes directly to `main` for requested work. Do not push unrelated work or force-push. Development pushes never imply release permission; the conditional release gate below applies.

## Owner native toolchain policy

- Prefer CWANG=0, including for supported FFI. CWANG selects a compilation and linking mode. Determine FFI / ABI support, external toolchain requirements and plugin hosting independently. Choose 1 explicitly only when the best production provider requires it on the target and current formal compiler. Verify this per interface on upgrades. Keep implementation code in Wang, isolate ABI calls, validate inputs, manage native resources explicitly and document the choice.
- Select the provider before compilation. Honor an explicit CWANG setting for the application target. The current full CLI and desktop use CWANG=1 because their dynamic Ptr.Call* paths require it on Wang 1.1.0. Build independent stock-only WGDL probes with CWANG=0. Prefer stock for standalone tools and checks. Do not retry a failed job under a different mode or mix incompatible providers in one program. Scope mode selection to each script, restoring the incoming environment on success or failure. Log actual modes and retain the original attribution of earlier results.
- FFI is independent of plugin hosting. Keep pure native AOT with plugins disabled by default, both supported hosts, and all existing real GPU, engine and release checks. Require evidence for the selected production configuration. A stock-only implementation of an FFI service is not a separate prerequisite for shipping.

## Build and test commands

Use the **latest user-wide formal Wang release on PATH** and the **latest published
`wang-gui` release** for all builds, checks, tests, editor tooling, packaging and target
validation. This is a hard requirement, not an optional upgrade:

- Verify the compiler with `wang --version` and `wang update --list`; select the newest
  stable formal release (currently `v1.1.0`, never older cached/preview builds for
  ordinary work). Install the compiler, matching host library and reference docs together.
- Verify the newest `wang-gui` tag with
  `git ls-remote --tags https://github.com/neko233-com/wang-gui`, pin that tag and its
  commit together in `wang.toml` and `wang.lock` (currently `v0.7.0` /
  `946c36be976a566874c49dea9a332193668d8904`), and refresh both files on every upgrade.
  Do not keep a stale `wang-gui` pin while upgrading Wang or vice versa.
- After any toolchain or `wang-gui` upgrade re-run `wang check src/main.wang`,
  `wang check src/gui.wang`, pure AOT CLI+GUI builds, `scripts/check-ownership.ps1`,
  and a real desktop capture (GPU backend must report Metal on macOS arm64 or D3D12 on
  Windows x64, not a silent CPU fallback). Do not relabel earlier receipts from older
  versions as verified against the latest pair.

On macOS use `~/.local/share/wang/versions/<version>`, the managed `current` link and
`~/.local/bin/wang`. Keep build intermediates in `build/`. Never select a sibling checkout,
debug binary or project-local compiler automatically. An explicit `-WangExe` or `WANG_EXE`
pin takes priority and must fail if invalid. Resolve via `scripts/resolve-wang.ps1`.
Use a stable Wang tag (v1.1.0 or newer). See [platforms](docs/platforms.md).

```powershell
$w = & ./scripts/resolve-wang.ps1
# Read-only compiler preview for current bindings and PascalCase annotations
pwsh -NoProfile -File ./scripts/check-wang-syntax.ps1
# Native editor + headless CLI. Apple Silicon also produces build/dist/VBuilder-<version>-macos-arm64.dmg.
pwsh -NoProfile -File ./scripts/build.ps1

# Build hybrid AOT (native with hot-plugin host; host-only) -> build/bin-hybrid/vbuilder-cli
pwsh -NoProfile -File ./scripts/build.ps1 -Backend native -Plugins

# Run from source interpreter (no binary build)
& $w run src/main.wang -- verify examples/bracket.vbuilder --json

# Full 129-check CLI matrix (includes fmt/symbols + legacy spec/verify/eval/render/trace/convert/inspect/errors/MCP)
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -Binary ./build/bin/vbuilder-cli -Label host-pure-aot
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -WangExe $w -InterpEntry src/main.wang -Label host-interp

# Note: `-Backend vm` delegates to Wang `--backend vm` (WBC bytecode bundle, host-only).
# WBC currently requires complete scalar-register-graph lowering, so general OOP vbuilder
# code fails with E_WBC_INCOMPLETE; use pure AOT, hybrid AOT, or source interpreter.
# Native Metal/DX12 3D editor GUI (always pure AOT) -> build/bin/vbuilder[.exe]:
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui
# LSP stdio real child-process verification (10 checks) and VS Code VSIX packaging:
pwsh -NoProfile -File ./scripts/test-editor-lsp.ps1 -Binary ./build/bin/vbuilder-cli
pwsh -NoProfile -File ./scripts/build-vsix.ps1

# Project scaffolding/check/build + external asset fetcher tests (25 checks; -IncludeExternal hits public GitHub):
pwsh -NoProfile -File ./scripts/test-project.ps1 -Binary ./build/bin/vbuilder-cli -IncludeExternal

# Repository hygiene gates (zero .py, zero binary models outside demo/, size caps, embedded fetch script sync):
pwsh -NoProfile -File ./scripts/check-repo-hygiene.ps1

# Bob head-to-head / vbuilder-only benchmark (pure pwsh 7, task pairs in bench/tasks):
pwsh -NoProfile -File ./scripts/bench.ps1 -Binary ./build/bin/vbuilder-cli [-BobExe /path/to/bob]

# Cross-compile pure AOT Windows x64 CLI from macOS (zero MSVC, Go CGO_ENABLED=0 style):
pwsh -NoProfile -File ./scripts/build.ps1 -Target windows -SkipTests -WangExe /path/to/wang

# Direct native build
$env:CWANG = '1' # Full application uses native system services
& $w build-bin src/main.wang --backend native --no-plugins -o build/cli

# Headless checks and standalone tests supported by the default linker
$env:CWANG = '0'
& $w check src/main.wang
& $w test tests/<name>.test.wang --native
& $w test tests/<name>.test.wang        # VM interpreter (heavy geometry: ~900x slower)

# GUI launch (with script + optional BMP smoke capture)
pwsh -NoProfile -File ./scripts/run-gui.ps1 -Script <path.vbuilder> -Capture <path.bmp>
```

## 轻量 Harness 与开发/验证节奏

### 一个小型变更契约

- 开工前先读相关实现与现有规范，并用一份不超过一屏的变更契约对齐：**目标、范围/不做什么、可观察的验收条件、影响面、验证命令**。简单任务可直接记在当前任务上下文，不要求新建文档。
- 不照搬 OpenSpec 的多文档、多阶段审批流程：禁止把 proposal/spec/design/tasks 拆成必填文档，也不为局部修复制造模板、重复规格或纯流程性 checklist。计划只细化到足以顺利完成任务的程度。
- 只有当改动会长期改变语言/CLI/文件格式/JSON/API/架构等产品契约时，才更新已有的权威文档；优先就地同步，不另建重复 spec。一次任务涉及多模块时仍维护同一份契约，列出必要的交付项即可。
- 若实现中发现需求歧义或范围变化，先更新这份契约中的相关条目再继续；不要因此重启一套繁重文档流程。完成时逐条对照验收条件，并如实标记未验证项。

```text
目标：
范围 / 非目标：
验收（可观察）：
影响面：
验证命令：
```

### 按功能分阶段，默认只验证增量

- 以可独立交付的小功能为一阶段。先读相关代码，完成该阶段实现、必要的契约同步和用例，再做针对性检查；不要等整张功能清单做完才推送。
- 日常只验证**本次新增、修改的行为和直接受影响的调用链**。优先选择最小的 `wang check`、单个测试文件、过滤到相关用例的原生测试或已有 CLI 的定向请求。失败只修复并复测受影响项；不重复跑已通过且未变化的范围。
- **数据优先，默认不做视觉验收。** 用顶点/面、拓扑、UV、权重、矩阵、误差、序列化回读、状态变化和 GUI 事件/命中数据等判断功能。除非用户明确要求，或问题本身只能靠视觉判断，不启动 GUI 截图、渲染对比、录屏或人工美术评审。
- **不把打包、全量编译、完整测试矩阵、全库卫生扫描或跨平台验收作为日常提交、推送前置条件。** 用户明确要求全量验收或正式发布时才按发布门禁运行 CLI/LSP、项目、原生矩阵、仓库卫生与对应平台检查；不因普通功能跨模块就自动升级到全量。除下述用户已授权的有条件发布外，正式发布仍需另行授权。
- 汇报 Blender / Maya 补齐进度时给出当前清单的分母、内置/部分/缺失项数和待补占比（部分 + 缺失）；同一能力域内的增量单独说明。不要把清单占比说成全产品功能或工时百分比。
- 每个阶段按下文 Git 规则独立提交并快进推送。没有现成自动用例或暂时缺乏验证条件时，复核差异、确认没有已知错误后即可推送；不必为推送专门补一套验收程序。已发现错误须先处理，未验证项如实说明，不能把没有报错写成已通过测试。

### 本轮交付与发布条件

- 当前仅支持 **Windows x64 和 macOS arm64**，二者同等优先。按独立功能分阶段推送到 `main`，不在开发阶段生成分发包、打标签或创建 Release。
- 用户已授权本轮在**剩余目标全部完成后**打包发布。先逐项核实用户要求的 Blender / Maya 功能、常用插件的内置能力、Agent 与桌面功能；对照清单和实际差距核验，不以空白项为零、隐藏缺项、调整分母、仅有接口或 CPU 回退代替完成。无需兼容第三方插件文件格式。
- 所有目标完成后再进入发布阶段：固定同一提交，执行现有完整发布门禁（含 `scripts/release-candidate.ps1 -Mode Full`）、两平台原生 AOT 与对应 GPU 真机数据检查；核对分发包、版本和校验和后再正式发布。平台缺失、用例失败或未验证时报告阻塞，不把交叉编译或单平台通过算成双平台验收，不提前发布。

## BlackEngine integration contract

- Public repo: `https://github.com/neko233-com/vbuilder`. BlackEngine auto-pulls it as
  sibling `../vbuilder` via `ensure-vbuilder.ps1` (runs `wang get .` +
  `wang build-bin src/main.wang --backend native --no-plugins -o build/bin` (`--no-plugins` kept as compatible alias for default pure AOT), then smoke-runs
  bare `vbuilder spec` which must exit 0 quickly).
- `src/main.wang` is the headless entry and must NOT import the GUI module.
- Fresh checkout must leave `git status --porcelain --untracked-files=no` clean:
  `wang.lock` committed, `.gitignore` covers `/build/` and `/.wang-tmp/`.
- GLB export converts Z-up to glTF Y-up `(x, z, -y)`, multiplies positions by `unit_scale`
  (overridable with `--export-scale`), embeds PBR material color / metallic / roughness, and
  writes `asset.extras.unit_scale`.

## Wang language and ownership gotchas (battle-tested)

- **Module-level type declarations only**: Declare every `class`, `struct`, `interface` and
  `enum` at module top level. Never declare an inner type inside a class, method, function,
  closure or local block. A field may reference a separately declared top-level type only
  within the checked ownership/lifetime contract; this is composition, not an inner type
  declaration, and must not create unchecked self-references, aliases or dangling graphs.
  Follow the canonical [Wang language design and code guide](https://github.com/neko233-com/wang-mig/blob/main/docs/style-guide.md);
  do not invent syntax or bypass compiler rejection.
- **No GC**: Wang has no garbage collector. Do not introduce inner/nested class instances,
  hidden closures, or long-lived references into short-lived owner graphs; they create
  dangling pointers and native AOT crashes. Keep classes top-level with explicit single-owner
  lifetimes, prefer flat fields/value structs for synchronous locals, release `ptr` buffers
  explicitly, and never let returned child references outlive their parent container.
  `wang check` must report `ownership: ok (single-owner model)` on every target.
- Methods have no explicit `self` parameter; `self` is implicit.
- In Wang source, use `const` for a fixed binding and `var` for reassignment. A list
  bound with `const` can still be mutated. Write PascalCase annotations such as `@Test`.
  Preserve `let` in the separate vbuilder-pipe language, including embedded scenes.
- On Wang main from `6df86d85`, wide local value structs can have 5–8 flat
  `int32`, `uint32` or `float32` fields. Restrict them to synchronous local
  construction, reads and whole-value copies. Keep them out of parameters,
  returns, stored fields, containers and FFI. See the installed
  `current/docs/language-reference.md` for the exact value layout rules.
- List indices are `int32` (`list.Get(i as int32)`); construct `List.New()`; append with `list.Push(item)`.
- Ordinary strings accept escaped quotes. Use raw strings such as `r#"{"name":"bar"}"#` for JSON.
- Numeric parsing: `ToF64()` / `ParseF64()` as appropriate. The identifier `val` is reserved;
  use `sval` / other names.
- `Io.Eprintln` is unsupported in native AOT; use `os.stdio_write`. `Io.ReadLine` EOF returns
  `""`.
- Avoid `fs.set_root_for_test("/")` sandbox traps in tests.
- `wang check` must show `ownership: ok (single-owner model)` — do not treat a passing
  `wang run` as an ownership check.
- Wang supports top-level `var`. Initialize global `any` and `ptr` explicitly. Use
  `hot var` for reloadable globals. Prefer passing mutable state as parameters in this project.

## Architecture map

| Module | Responsibility |
|---|---|
| `src/Core.wang` | Flat `List<float64>` x/y/z + `List<int32>` tris, per-mesh PBR material fields; scene container; Euler XYZ rotation; unit scale. |
| `src/Primitives.wang` | Analytic watertight solids: box, cylinder, cone, pipe, sphere, torus, polygon, extrude, basic trapezoidal gear. |
| `src/Csg.wang` | BSP constructive solid geometry: union, cut (difference), intersect. |
| `src/Ops.wang` | Pure transforms: translate, rotate, scale, mirror, mirror_both, array, radial, place_z0, center, material. |
| `src/Script.wang` | vbuilder-pipe lexer, parser, evaluator, trace records, `check` rules. |
| `src/Diagnostics.wang` | Welded-vertex topology: boundary / non-manifold edges, boundary loops, union-find components, Euler characteristic and genus, `mesh_hash`, warnings. |
| `src/Formats.wang` | GLB (Z-up→Y-up + unit scale + PBR + extras), OBJ / STL / PLY readers and writers. |
| `src/Render.wang` | Zero-GPU orthographic Z-buffer Gouraud software rasterizer; Blinn-Phong-ish specular; gradient backdrop. |
| `src/Engine.wang` | Headless workflows (`eval`, `inspect`, `convert`), strict topology gate before any file write, report/error JSON. |
| `src/Project.wang` / `src/ProjectTemplates.wang` | Pure Wang `project init/check/build` + `init` alias, `vbuilder.project/1` schemas, embedded pwsh `fetch-assets.ps1` template. |
| `src/Mcp.wang` | Pure Wang MCP stdio server (NDJSON JSON-RPC 2.0). |
| `src/GuiApp.wang` / `src/gui.wang` | Pure Wang native 3D editor GUI on `wang-gui` NativeWindow (Metal / DX12), pure AOT only; never imported or launched implicitly by headless commands. |
| `src/EditorLang.wang` / `src/Lsp.wang` | Pure Wang formatter, symbol extraction, completion/hover/definition/diagnostics and `Content-Length` LSP stdio server (`Io.ReadChunk` framed reader). Zero GUI dependency. |
| `src/Plugin.wang` / `src/PluginHost.wang` / `src/PluginInstall.wang` | OpenIDEA-inspired plugin host: capability risk + consent ledger, native `.wang` hot reload/unload, optional WASM sandbox, git/HTTP install with provenance. |
| `src/Wasm.wang` / `src/WasmEmit.wang` | Optional pure-Wang WASM v1 sandboxed interpreter (`vb:wasm/1`) and JSON IR → `.wasm` emitter (`vbuilder.wasmir/1`). |
| `src/Patch.wang` / `src/Session.wang` | Precise semantic script patch engine + per-script CAS revision/journal for GUI/agent coexistence. |
| `src/Coords.wang` / `src/ExportGame.wang` / `src/GameAnim.wang` | glTF 2.0 canonical coordinate standard + one-click Unity/UE5/BlackEngine export; glTF keyframe animation baker. |
| `src/GameAssets.wang` / `src/BlenderCompare.wang` | Human/anime character blockouts with sockets, modular level tile kit + European townhouse, honest Blender capability matrix. |
| `src/BlenderOps.wang` / `src/Addons.wang` | Blender-grade watertight operators (`rounded_box`, `revolve`, `sweep`, `smooth`, `decimate`, `weld`, `flip`, `recalc`, `hollow`) + Blender-style add-on catalog/discovery over the plugin host (`vbuilder addon`, MCP `addon_*`, GUI Plug tab); bundled add-ons in `examples/addons/`. |
| `editors/vscode/` | Zero-npm VS Code extension (language id `vbuilder-pipe`, `.vbuilder` only) talking to `vbuilder lsp --stdio`; packaged to `.vsix` by pure pwsh 7 `scripts/build-vsix.ps1`. |

## Ownership and spec sync rules

- One file, one writer. Cross-agent changes must not collide.
- When grammar, primitives, operators, CLI flags, or JSON fields change, update in the SAME
  change: `src/Script.wang`, `src/main.wang` / CLI dispatch, `docs/spec.md`, `docs/cli.md`,
  `docs/language-design.md`, `skills/vbuilder/SKILL.md`, `README.md`, `README-CN.md`.
  Verify only the affected spec entries and examples; do not run both suites for unrelated changes.
- Spec sync source of truth: `docs/spec.md` documents the language; `vbuilder spec` summarizes
  it; tests assert advertised functions exist and appear in docs.

## Git / PR rules

- 当前快速补齐阶段：直接在 `main` 开发，一文件一写者；每个独立阶段完成后复核差异、按上述增量规则检查并单独提交、快进推送，不积压到最后，不默认开 PR 或新建 worktree。用户另有要求或远端保护阻止时暂停确认，不绕过保护。
- Before push: verify clean checkout, review the diff, confirm remote URL and default branch,
  read back after push. Never force-push or mix in unrelated changes.
