# AGENTS.md — vbuilder

## Mission

`vbuilder` is 100% pure Wang and **CLI-first**: pure AOT headless 3D modeling CLI, project workflow (`project init|check|build`), MCP stdio server, LSP server (`fmt`/`symbols`/`lsp` subcommands), plus an optional deferred native 3D editor GUI (`-WithGui`) built on `wang-gui` native `open_native_window` (macOS Metal / Windows Direct3D 12; GUI is always pure AOT, CLI defaults to pure AOT unless `-Plugins` hybrid is explicitly requested). Its self-maintained scripting
language is **`vbuilder-pipe`** (version `0.1`), canonical file extension **`.vbuilder`**
(`.vb` is accepted as an input alias by some commands). Scripts build watertight triangle
meshes, assert geometry invariants, trace pipeline stages, and export GLB / OBJ / STL / PLY
plus PNG previews.

- Language identity: `language: "vbuilder-pipe"`, `language_version: "0.1"`,
  reported by `vbuilder spec --json` as `"schema":"vbuilder.spec/1"`.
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
- Pure AOT (`plugins off`, no cgo/shared-library plugin host) is the default build and package mode for both `vbuilder` and user models (`vbuilder` CLI itself is a pure AOT tool). Hybrid AOT (`-Plugins`) or source interpreter is only for hot-reload/plugin experiments. Cross-compilation from macOS to Windows x64 must work Go `CGO_ENABLED=0`-style with zero host C toolchain/sysroot (Wang built-in freestanding PE linker).
- Showcase assets: curated models and compressed screenshots MAY live in `demo/` (with `demo/README.md` and embedded previews in `README.md`); binary test meshes elsewhere in git are forbidden and fetched from GitHub Releases (`neko233-com/vbuilder-open-library` Release `models-v1`) via `scripts/fetch-assets.ps1` into `.cache/assets/`.
- During the current rapid-build phase the owner authorizes phased commits and fast-forward pushes directly to `main` for requested work. Do not push unrelated work, force-push or release packages.

## Build and test commands

Wang compiler resolution: the sibling `../wang/target/release/wang[.exe]` release build is
the default compiler. `-WangExe` / `WANG_EXE` may pin an already-verified compiler; an
invalid path must fail loudly, never fall back to PATH, a debug build, or another worktree.

```powershell
# Build headless CLI -> build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1

# Build hybrid AOT (native with hot-plugin host; host-only) -> build/bin-hybrid/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1 -Backend native -Plugins

# Run from source interpreter (no binary build)
& $w run src/main.wang -- verify examples/bracket.vbuilder --json

# Full 129-check CLI matrix (includes fmt/symbols + legacy spec/verify/eval/render/trace/convert/inspect/errors/MCP)
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -Binary ./build/bin/vbuilder -Label host-pure-aot
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -WangExe $w -InterpEntry src/main.wang -Label host-interp

# Note: `-Backend vm` delegates to Wang `--backend vm` (WBC bytecode bundle, host-only).
# WBC currently requires complete scalar-register-graph lowering, so general OOP vbuilder
# code fails with E_WBC_INCOMPLETE; use pure AOT, hybrid AOT, or source interpreter.
# Native Metal/DX12 3D editor GUI (always pure AOT) -> build/bin/vbuilder-gui[.exe]:
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui
# LSP stdio real child-process verification (10 checks) and VS Code VSIX packaging:
pwsh -NoProfile -File ./scripts/test-editor-lsp.ps1 -Binary ./build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build-vsix.ps1

# Project scaffolding/check/build + external asset fetcher tests (25 checks; -IncludeExternal hits public GitHub):
pwsh -NoProfile -File ./scripts/test-project.ps1 -Binary ./build/bin/vbuilder -IncludeExternal

# Repository hygiene gates (zero .py, zero binary models outside demo/, size caps, embedded fetch script sync):
pwsh -NoProfile -File ./scripts/check-repo-hygiene.ps1

# Bob head-to-head / vbuilder-only benchmark (pure pwsh 7, task pairs in bench/tasks):
pwsh -NoProfile -File ./scripts/bench.ps1 -Binary ./build/bin/vbuilder [-BobExe /path/to/bob]

# Cross-compile pure AOT Windows x64 CLI from macOS (zero MSVC, Go CGO_ENABLED=0 style):
pwsh -NoProfile -File ./scripts/build.ps1 -Target windows -SkipTests -WangExe /path/to/wang

# Direct native build
$w = Get-Wang
& $w build-bin src/main.wang --backend native --no-plugins -o build/bin/vbuilder

# Headless checks and tests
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

### 批量实现，分层验证

- 开始测试前完成本次已约定范围内的全部功能实现，以及必要的规范/用户文档和测试用例更新。可以边实现边编写测试，但不要每完成一个子问题就启动测试，更不要触发全面回归。
- 实现期间持续自查调用链、错误路径、边界条件、文档同步和变更范围；把互相关联的工作作为一个连贯批次完成，避免因过早验收打断迭代。
- 整批实现完成后才开始验证，并按影响面由窄到宽：先运行直接覆盖改动的定向测试，再运行相关集成检查；完整 CLI/LSP/项目/原生矩阵和仓库卫生检查只用于交付前最终验收，或确有跨模块风险时。
- 定向测试失败时先修复，再重跑失败用例及直接受影响的检查；不要因单个修复反复重跑全套。若后续改动没有触及已验证范围，可复用已有结果；依赖、编译器、环境或输入变化时才使相关结果失效。
- 最终报告只列实际改动、实际运行的检查及结果；未运行的测试明确标注未验证，不把计划执行或跳过项说成通过。

Verification discipline (release gate on Windows x64 + macOS arm64 only): CLI matrix (`scripts/test-cli-matrix.ps1`, 129 assertions) + LSP stdio (`scripts/test-editor-lsp.ps1`, 10 assertions) + `test-project.ps1` (25 assertions, plus `-IncludeExternal` public release fetch) + `wang test tests/*.test.wang --native` (15 files) + `check-repo-hygiene.ps1`, verified on the pure AOT binary (`build/bin/vbuilder` on macOS arm64 and cross-compiled `vbuilder.exe` run on Windows real hardware). Cross-compilation follows Go `CGO_ENABLED=0` philosophy: Wang's built-in freestanding PE linker produces a single ~1 MB static Win64 executable without MSVC, LLVM or host sysroots. Optional GUI (`-WithGui`) smoke uses `--capture out.bmp --json` (convert with `sips -s format png`).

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

- Methods have no explicit `self` parameter; `self` is implicit.
- No `const`, `enum`, `match`, `trait`, `null`, ternary, or bitwise operators (`^ & | << >>`).
- No `if` expression; `let` bindings hold values.
- List indices are `int32` (`list.Get(i as int32)`); construct `List.New()`; append `push`
  (no `add`).
- `(expr) as T` is disallowed in expression position: bind a local first, then cast.
- String literals cannot escape a quote; use raw strings where needed. `string` has no
  `byte_at`. Only `Trim` is available (no `TrimStart` / `TrimEnd`).
- Numeric parsing: `ToF64()` / `ParseF64()` as appropriate. The identifier `val` is reserved;
  use `sval` / other names.
- `Io.Eprintln` is unsupported in native AOT; use `os.stdio_write`. `Io.ReadLine` EOF returns
  `""`.
- Avoid `fs.set_root_for_test("/")` sandbox traps in tests.
- `wang check` must show `ownership: ok (single-owner model)` — do not treat a passing
  `wang run` as an ownership check.
- No top-level `var` globals; mutable objects / Lists must be passed explicitly as parameters.
  A `let` global holding a mutable object does not persist across calls under native AOT.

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
  `docs/language-design.md`, `skills/vbuilder/SKILL.md`, `README.md`, `README-CN.md`. Run the
  spec-sync and examples tests after the change.
- Spec sync source of truth: `docs/spec.md` documents the language; `vbuilder spec` summarizes
  it; tests assert advertised functions exist and appear in docs.

## Git / PR rules

- 当前快速补齐阶段：直接在 `main` 并行开发互不冲突的模块，一文件一写者；由集成者统一复核、验证和分阶段提交、推送，不默认开 PR 或新建 worktree。用户另有要求或远端保护阻止时暂停确认，不绕过保护。
- Before push: verify clean checkout, review the diff, confirm remote URL and default branch,
  read back after push. Never force-push or mix in unrelated changes.
