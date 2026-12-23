# AGENTS.md — vbuilder

## Mission

`vbuilder` is 100% pure Wang: headless 3D modeling CLI, MCP stdio server, LSP server (`fmt`/`symbols`/`lsp` subcommands) and a native 3D editor GUI built on `wang-gui` native `open_native_window` (macOS Metal / Windows Direct3D 12; GUI is always pure AOT, CLI defaults to pure AOT unless `-Plugins` hybrid is explicitly requested). Its self-maintained scripting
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
- Linux distribution baseline is **Ubuntu 24.04 LTS (glibc 2.39)** permanently. Do not target Ubuntu 22.04. Static musl CLI remains fully portable across distros.
- Do not run `git commit` / `git push`; commit and push happen only with owner authorization.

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

# Full 128-check CLI matrix (includes fmt/symbols + legacy spec/verify/eval/render/trace/convert/inspect/errors/MCP)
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

Verification discipline: CLI matrix (128 assertions) + LSP stdio script (`scripts/test-editor-lsp.ps1`, 10 assertions) + `wang test tests/*.test.wang` (14 files, VM and `--native`), verified in pure AOT (default `build-bin`), hybrid AOT (`-Plugins`, host-only CLI) and source interpreter modes. Linux binaries are verified on the Ubuntu 24.04 LTS baseline (glibc 2.39; never target 22.04). Cross-compilation follows Go `CGO_ENABLED=0` philosophy: Wang's built-in PE linker (freestanding Win64 `.obj` / clang) and `zig cc` (16-way concurrent cached Zig bootstrap) cross-compile without host MSVC/Xcode/Linux sysroots. GUI capture smoke uses `--capture out.bmp --json`. `vbuilder gui --capture out.bmp` writes a BMP
framebuffer; convert with `sips -s format png` (or ImageMagick `magick`) for viewing.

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
| `src/Mcp.wang` | Pure Wang MCP stdio server (NDJSON JSON-RPC 2.0). |
| `src/GuiApp.wang` / `src/gui.wang` | Pure Wang native 3D editor GUI on `wang-gui` NativeWindow (Metal / DX12), pure AOT only; never imported or launched implicitly by headless commands. |
| `src/EditorLang.wang` / `src/Lsp.wang` | Pure Wang formatter, symbol extraction, completion/hover/definition/diagnostics and `Content-Length` LSP stdio server (`Io.ReadChunk` framed reader). Zero GUI dependency. |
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

- Branch work on `main` as the integrator directs; no feature worktrees for this repo.
- Before push: verify clean checkout, review the diff, confirm remote URL and default branch,
  read back after push. Never auto-commit or push without owner authorization.
