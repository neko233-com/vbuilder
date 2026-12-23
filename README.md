# vbuilder

**Pure-Wang 3D modeling CLI + LSP + native Metal/DX12 3D editor GUI + MCP stdio server**, driven by its own scripting language
**`vbuilder-pipe`** (`.vbuilder` files). AI agents and humans write small parametric scripts,
verify watertightness and other invariants, trace pipeline stages to bisect geometry bugs,
and export GLB / OBJ / STL / PLY plus PNG previews.

- Language: `vbuilder-pipe` v0.1, extension `.vbuilder` (`.vb` accepted as an input alias).
- Runtime: one native Wang binary (pure AOT by default (Wang `build-bin` defaults to pure AOT; pass `-Plugins` for hybrid AOT)), or source interpreter (`wang run src/main.wang -- ...`). No Python runtime.
- Preview renderer: zero-GPU pure-Wang orthographic Z-buffer Gouraud software rasterizer.
- Native editor GUI: **pure Wang** on `wang-gui` native `open_native_window` — **Metal on macOS, Direct3D 12 on Windows**, always packaged **pure AOT** (`--no-plugins`). Left/right 3D orbit viewport, script editor, presets, material swatches, outline jump, format/save/re-eval/GLB export.
- Editor tooling: pure Wang `fmt`, `symbols` and `lsp` subcommands plus a zero-npm VS Code extension (`editors/vscode`, `.vsix` built by pure PowerShell 7 `scripts/build-vsix.ps1`).

vbuilder focuses on **code-driven, CAD-like parametric mesh modeling and agent loops**. It is
not a general-purpose DCC: it has no sculpting, rigging, UV editing, animation, or video
compositing.

## Positioning

| Dimension | vbuilder | Bob (reference) | Blender (reference) |
|---|---|---|---|
| Script language | Original `vbuilder-pipe` with explicit `|>` and `check` assertions | Bob's own pipe-script language | Python / `bpy` |
| Runtime dependency | Single native Wang binary; no Python runtime | Python-based toolchain | Full Blender install with Python |
| Debugging | Per-stage trace, deterministic `mesh_hash`, `--until-stage` bisection | See Bob repository | Scene outliner, modifiers, Python console |
| Built-in validation | `verify` command: finite coords, degenerate tris, watertight, positive volume, non-empty | See Bob repository | Geometry checker add-ons, manual review |
| GUI | Native `wang-gui` 3D editor (macOS Metal / Windows DX12, pure AOT); headless CLI & LSP first | See Bob repository | Native full DCC application |
| Export formats | GLB, OBJ, STL, PLY; PNG preview | See Bob repository | Wide mesh/format suite, animations, UVs |
| Preview renderer | Zero-GPU software rasterizer (orthographic, Gouraud + specular, Z-buffer) | See Bob repository | GPU/Cycles renderer, path tracing |
| Agent interface | MCP stdio server (`spec`, `eval`, `render`, `inspect`, `verify`, `trace`) | See Bob repository | Operator / Python automation |
| Integration | Auto-pulls as sibling `../vbuilder` into BlackEngine | — | Imports GLB from vbuilder |

vbuilder-pipe is **not** compatible with Bob-Pipe or Sculta-Pipe. Bob and Sculta are only
product/workflow inspirations. The single `|` operator is rejected by vbuilder-pipe with a hint
to use `|>`.

## Editor tooling and native GUI

```powershell
# Pure AOT CLI by default (Go CGO_ENABLED=0-style zero-toolchain cross compile via Wang):
pwsh -NoProfile -File ./scripts/build.ps1
# Optional native 3D editor GUI (macOS Metal / Windows DX12; always pure AOT):
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui
# Cross-compile Windows x64 CLI + DX12 GUI from macOS/Linux without MSVC:
pwsh -NoProfile -File ./scripts/build.ps1 -Target windows -WithGui -SkipTests

# Code editor commands (pure Wang):
./build/bin/vbuilder fmt examples/bracket.vbuilder --check
./build/bin/vbuilder symbols examples/bracket.vbuilder --json
./build/bin/vbuilder lsp --stdio

# VS Code extension (.vsix built with pure pwsh 7, zero npm dependencies):
pwsh -NoProfile -File ./scripts/build-vsix.ps1
code --install-extension ./build/vsix/vbuilder-0.1.0.vsix
```

See [docs/cli.md](docs/cli.md#11-vbuilder-lsp---stdio) and [docs/platforms.md](docs/platforms.md).

## Architecture

```
.vbuilder script
    |  lex / parse / evaluate  (Script.wang)
    v
AST  --pipe stages-->  core.Mesh  (Core.wang)
    |                    |
    |  Primitives.wang   |  Ops.wang / Csg.wang
    |  (analytic solids) |  (transforms, CSG boolean)
    v                    v
Diagnostics.wang  (topology: boundary / non-manifold edges, loops,
                   components, genus, mesh_hash, warnings)
    |
    +--> Formats.wang   GLB (Z-up -> Y-up, unit_scale, PBR), OBJ / STL / PLY
    +--> Render.wang    zero-GPU orthographic Z-buffer PNG preview
    +--> Engine.wang     strict gate before any file write, report/error JSON
    +--> Mcp.wang       stdio NDJSON JSON-RPC 2.0 server
    +--> EditorLang.wang / Lsp.wang  fmt / symbols / LSP stdio (zero GUI dependency)
    +--> GuiApp.wang    native Metal/DX12 3D editor GUI (src/gui.wang entry; always pure AOT)
```

## Quickstart

Prerequisites: Wang compiler `main >= 6592d46a` (provides `Io.ReadChunk` for LSP and updated freestanding Win64 `.obj`; default lookup `../wang/target/release/wang[.exe]` or `-WangExe` / `WANG_EXE`) and pwsh 7.
Cross-platform build, Win64 cross-compilation and per-OS verification notes: [docs/platforms.md](docs/platforms.md).

```powershell
# Build headless CLI -> build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1

# Bare spec is the headless smoke test: exits 0 fast, never opens a window
./build/bin/vbuilder spec
```

Create `bracket.vbuilder`:

```vbuilder
# vbuilder-pipe bracket (units: millimeters)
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

Run the loop:

```powershell
# 1. Validate invariants (built-in checks + every script check)
./build/bin/vbuilder verify bracket.vbuilder --json

# 2. Evaluate and write a model + PNG preview
./build/bin/vbuilder eval bracket.vbuilder --out build/bracket.glb --render build/bracket.png --view iso

# 3. Bisect a broken part with stage trace
./build/bin/vbuilder trace bracket.vbuilder --dump-dir build/trace

# 4. Run the same CLI in source interpreter mode (zero native build)
wang run src/main.wang -- verify bracket.vbuilder --json
```

## Examples

Complete runnable scripts live in [`examples/`](examples/):

| File | What it shows |
|---|---|
| `bracket.vbuilder` | Base plate with `cut` mounting holes, material preset, volume / triangle checks |
| `flange.vbuilder` | `pipe` wall with four bolt holes, aluminum material |
| `hex_nut.vbuilder` | Hexagonal prism bored by a cylinder, steel material |
| `mug.vbuilder` | Hollow cup with bottom thickness, ceramic tinted preset |
| `gear_mount.vbuilder` | Base boss, shaft and mounting holes assembled with `join` |
| `extruded_profile.vbuilder` | Concave 2D profile extruded along Z, bbox check |
| `sphere_cone_stack.vbuilder` | Multi-part `--scene` assembly with per-part checks |
| `mirrored_pair.vbuilder` | Symmetric pair via `mirror`, radial hole pattern |
| `variants.vbuilder` | Parametric plate driven by `let`, ready for `--set` batch variants |
| `quad_plate.vbuilder` | Simple parametric plate for render / trace demos |
| `gear_spur.vbuilder` | Basic trapezoidal-tooth gear (profile gear, not involute-precision; verify before use) |

## Documentation

- [docs/language-design.md](docs/language-design.md) — design rationale, grammar, units, hash spec, non-goals
- [docs/spec.md](docs/spec.md) — complete vbuilder-pipe reference: primitives, operators, materials, checks, errors, JSON schemas
- [docs/cli.md](docs/cli.md) — every subcommand, flag, exit code, JSON report schema, examples
- [docs/agent-guide.md](docs/agent-guide.md) — agent closed loop, warnings, MCP client setup, BlackEngine workflow
- [docs/architecture.md](docs/architecture.md) — module map, CSG caveats, determinism, performance notes
- [docs/testing.md](docs/testing.md) — build/test commands, headless-first discipline, clean-checkout contract
- [docs/mcp.md](docs/mcp.md) — MCP protocol, tool tables, result shapes, client configs
- [skills/vbuilder/SKILL.md](skills/vbuilder/SKILL.md) — concise agent skill and grammar cheat sheet
- [skills/vbuilder/scenes.md](skills/vbuilder/scenes.md) — practical part recipes with verification commands

## BlackEngine integration

BlackEngine (`https://github.com/neko233-com/BlackEngine`) auto-pulls this public repository
as sibling `../vbuilder` through `ensure-vbuilder.ps1`, builds the native binary, and
smoke-runs bare `vbuilder spec`. Scripts export GLB with PBR materials, Z-up→Y-up conversion
and `unit_scale`, so models import cleanly into BlackEngine, Blender, Unity, Unreal and Godot.

## Honest limits and unverified notes

- The renderer is a shaded **software rasterizer** with orthographic Z-up views, Gouraud
  vertex-normal shading plus a Blinn-Phong-style specular term and a gradient backdrop. It is
  **not** a raytracer or path tracer. There is no transparency / refraction; the `glass`
  material preset is a tinted shading preset only.
- No `bevel`, `shell`, `subsurf`, `loft`, or `smooth` modifier exists; scripts referencing
  them fail loudly. Unsupported export formats (e.g. 3MF) and unknown flags (e.g. `--spp`)
  exit with usage error instead of being silently ignored.
- BSP CSG works by plane splitting on each mesh. Exact coplanar touching faces can produce
  sliver triangles; overlap boolean unions by a small epsilon or use `join` for separate
  shells. See `docs/architecture.md`.
- Reported metrics (`volume`, `area`, `bbox_min`, `bbox_max`) are in **script units**
  (`volume` in `unit³`, `area` in `unit²`), not exported meters.
- Platform coverage and measured performance are recorded in `docs/testing.md` and
  `docs/architecture.md`. Anything not measured there is marked unverified.

## Third-party notices

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for conceptual inspirations (Bob,
Sculta, CSG concepts) and the `wang-gui` dependency license note.
