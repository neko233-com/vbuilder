# AGENTS.md — vbuilder

## Mission

`vbuilder` is a **CLI-first** pure-Wang 3D modeling toolkit. GUI is deferred and secondary;
if revisited it must reuse `wang-gui` cross-platform GPU backends (Metal on macOS, DX12 on
Windows, OpenGL on Linux) rather than a custom window/OpenGL layer. Its self-maintained scripting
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
- Do not touch `wang.toml`, `wang.lock`, `.gitignore` — the integrator owns those.
- Do not run `git commit` / `git push`; commit and push happen only with owner authorization.

## Build and test commands

Wang compiler resolution: the sibling `../wang/target/release/wang[.exe]` release build is
the default compiler. `-WangExe` / `WANG_EXE` may pin an already-verified compiler; an
invalid path must fail loudly, never fall back to PATH, a debug build, or another worktree.

```powershell
# Build headless CLI -> build/bin/vbuilder (pure AOT, --no-plugins)
pwsh -NoProfile -File ./scripts/build.ps1

# Build hybrid AOT (native backend + embedded plugin host) -> build/bin-hybrid/vbuilder
# Native host builds only; cross targets always require --no-plugins.
pwsh -NoProfile -File ./scripts/build.ps1 -Plugins -SkipTests

# Run via Wang source interpreter (no binary produced)
& $w run src/main.wang -- verify examples/mug.vbuilder --json

# Full 121-assertion CLI matrix (binary or interpreter; pure pwsh 7)
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -Binary ./build/bin/vbuilder
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -WangExe <wang> -InterpEntry src/main.wang -Label interp -TimeoutSec 900

# Optional deferred GUI (not required for CLI; reuses wang-gui)
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui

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

Verification discipline: Headless / native tests first. Window GUI smoke evidence is recorded
separately and only after headless passes. `vbuilder gui --capture out.bmp` writes a BMP
framebuffer; convert with `sips -s format png` (or ImageMagick `magick`) for viewing.

## BlackEngine integration contract

- Public repo: `https://github.com/neko233-com/vbuilder`. BlackEngine auto-pulls it as
  sibling `../vbuilder` via `ensure-vbuilder.ps1` (runs `wang get .` +
  `wang build-bin src/main.wang --backend native --no-plugins -o build/bin`, then smoke-runs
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
| `src/Mcp.wang` | Pure Wang MCP stdio server (NDJSON JSON-RPC 2.0); built-in + plugin-contributed tools. |
| `src/Plugin.wang` / `src/PluginHost.wang` | OpenIDEA-inspired plugin host: manifest/contributions, capability risk + consent ledger, crash backoff, native `.wang` hot-source staging and optional WASM dispatch. |
| `src/Wasm.wang` / `src/WasmEmit.wang` | Optional pure-Wang WASM v1 sandboxed interpreter (`vb:wasm/1`) and JSON IR → `.wasm` emitter (`vbuilder.wasmir/1`). |
| `src/Patch.wang` / `src/Session.wang` | Precise semantic script patch engine + per-script CAS revision/journal for GUI/agent coexistence. |
| `src/Coords.wang` / `src/ExportGame.wang` | glTF 2.0 canonical coordinate standard + one-click Unity/UE5/BlackEngine axis/unit/pivot/winding export with asset manifest. |
| `src/GameAnim.wang` | glTF 2.0 keyframe animation baker (joint hierarchy, quaternions, canonical Y-up translation/rotation channels) for animated game characters. |
| `src/GameAssets.wang` / `src/BlenderCompare.wang` | Human/anime character blockouts with sockets, modular level-design tile kit + European townhouse, weapon blockout, and honest Blender capability matrix. |
| `src/GuiApp.wang` / `src/gui.wang` | `wang-gui` OpenGL interactive viewer; 500 ms live reload reports session rev/actor; never launched implicitly by headless commands. |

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
