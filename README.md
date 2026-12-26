# vbuilder

**CLI-first pure-Wang 3D modeling toolkit**, driven by its own scripting language
**`vbuilder-pipe`** (`.vbuilder` files). AI agents and humans write small parametric scripts,
verify watertightness and other invariants, trace pipeline stages to bisect geometry bugs,
and export GLB / OBJ / STL / PLY plus PNG previews.

- Language: `vbuilder-pipe` v0.1, extension `.vbuilder` (`.vb` accepted as an input alias).
- Runtime: one native Wang CLI binary (`build-bin`). No Python runtime.
- Preview renderer: zero-GPU pure-Wang orthographic Z-buffer Gouraud software rasterizer.
- Execution modes: **pure AOT** (default, `--no-plugins`), **hybrid AOT** (native backend with
  embedded plugin host, `-Plugins`), and **source interpreter** (`wang run src/main.wang -- ...`).
- GUI: **deferred / optional secondary**. When revisited, the GUI will be built on
  [`wang-gui`](https://github.com/neko233-com/wang-gui) cross-platform GPU backends (Metal on
  macOS, DX12 on Windows, OpenGL on Linux) — vbuilder will not maintain its own windowing or
  custom OpenGL viewport layer. The legacy optional GUI entry (`gui` subcommand / `-WithGui`)
  remains available for compatibility and is never launched by headless commands.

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
| GUI tech | `wang-gui` native OpenGL | See Bob repository | Native full DCC application |
| Export formats | GLB, OBJ, STL, PLY; PNG preview | See Bob repository | Wide mesh/format suite, animations, UVs |
| Preview renderer | Zero-GPU software rasterizer (orthographic, Gouraud + specular, Z-buffer) | See Bob repository | GPU/Cycles renderer, path tracing |
| Agent interface | MCP stdio server (`spec`, `eval`, `render`, `inspect`, `verify`, `trace`) | See Bob repository | Operator / Python automation |
| Integration | Auto-pulls as sibling `../vbuilder` into BlackEngine | — | Imports GLB from vbuilder |

vbuilder-pipe is **not** compatible with Bob-Pipe or Sculta-Pipe. Bob and Sculta are only
product/workflow inspirations. The single `|` operator is rejected by vbuilder-pipe with a hint
to use `|>`.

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
    +--> GuiApp.wang    wang-gui OpenGL interactive viewer
```

## Quickstart

Prerequisites: the sibling Wang compiler at `../wang/target/release/wang[.exe]` and pwsh 7.
Cross-platform build, Win64 cross-compilation and per-OS verification notes: [docs/platforms.md](docs/platforms.md).

```powershell
# Build headless CLI -> build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1

# Bare spec is the headless smoke test: exits 0 fast, never opens a window
./build/bin/vbuilder spec
```

### Execution modes (CLI)

| Mode | Command | Output | Notes |
|---|---|---|---|
| Pure AOT (default) | `pwsh -NoProfile -File ./scripts/build.ps1` | `build/bin/vbuilder[.exe]` | Native Cranelift AOT with `--no-plugins`, standalone binary |
| Hybrid AOT (embedded plugin host) | `pwsh -NoProfile -File ./scripts/build.ps1 -Plugins -SkipTests` | `build/bin-hybrid/vbuilder[.exe]` | Native AOT **with** hot-plugin host linked in. Native host builds only; Wang cross builds require `--no-plugins` (`build.ps1` rejects `-Plugins` with `-Target` explicitly). Linux glibc output links dynamically (no static dual-libc `dlopen` crash). Verifies host binary behavior, not hot-swap plugin loading itself. |
| Source interpreter | `wang run src/main.wang -- <args>` (matrix: `-WangExe ... -InterpEntry src/main.wang`) | No binary | Runs directly through Wang interpreter. Cold start and heavy CSG are much slower (use generous timeouts for `flange`). |
| `--backend vm` WBC bundle | `pwsh -NoProfile -File ./scripts/build.ps1 -Backend vm` (pass-through only) | (not produced on current Wang) | **Upstream-blocked:** Wang `bd2822e5` fails with `E_WBC_INCOMPLETE` (`not a scalar register graph` / `UnsupportedCall`). Do not treat it as supported. |

Cross-compiled pure AOT (`-Target windows` / `x86_64-pc-windows-msvc`, `x86_64-unknown-linux-gnu`, `linux` musl) always uses `--no-plugins` and writes to `build/<Target>/bin/`.

Full CLI matrix (121 assertions / 90 process invocations, pure pwsh 7, isolated binary dir, JSON exit codes, MCP 6 tools, PNG IHDR, GLB/OBJ/STL/PLY roundtrip, stdin, spaces in paths):

```powershell
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -Binary ./build/bin/vbuilder
# Interpreter mode:
pwsh -NoProfile -File ./scripts/test-cli-matrix.ps1 -WangExe ../wang/target/release/wang -InterpEntry ./src/main.wang -Label interp -TimeoutSec 900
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

# 4. Open the native GUI (auto-reloads the script when the file changes on disk)
./build/bin/vbuilder gui bracket.vbuilder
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

## Plugins, precise agent edits, and GUI/agent coexistence

vbuilder ships an OpenIDEA-inspired plugin host with **two runtimes**: native `.wang`
plugins (default; hot source reload / hot unload without rebuilding vbuilder) and an
optional pure-Wang WASM v1 sandbox (`src/Wasm.wang` + `src/WasmEmit.wang`). Capabilities
(`log`, `script:eval`, `fs:read`, `fs:write`, `scene:write`) are gated by an explicit
consent ledger (`.vbuilder/grants.json`); missing grants return `E_DENIED`.

Agents make **precise, revision-checked edits** with `vbuilder patch` / MCP `patch` and
`scene_state` instead of rewriting files. `.vbuilder/session.json` + `journal.ndjson`
provide compare-and-swap revisions so the GUI (live reload every 500 ms, displaying
session rev/actor) and headless agents coexist without clobbering each other's work.

```powershell
./build/bin/vbuilder plugin list --json
./build/bin/vbuilder plugin call parametric_box_wang --args '{"width":80,"depth":50,"height":12}' --json
./build/bin/vbuilder session status part.vbuilder --json
./build/bin/vbuilder patch part.vbuilder --apply patch.json --json
```

Full reference: [docs/plugins.md](docs/plugins.md).

### Remote plugins, human GUI, and Blender comparison

Install plugins from git repositories or HTTP(S) JSON packages with provenance and explicit
capability consent (`--grant`), update/uninstall them, and manage all of it from the GUI
Plugins tab or MCP tools. The GUI inspector lists exact `LET` / `STAGE` / `CHECK` lines and
the corresponding `vbuilder.patch/1` locator — so both humans and agents can see precisely
where to change a model, with shared CAS revisions preventing overwrites.

```powershell
./build/bin/vbuilder plugin install https://github.com/user/plugin.git --as my_plugin --json
./build/bin/vbuilder compare blender --json
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui
./build/bin/vbuilder-gui examples/bracket.vbuilder
```

See [docs/blender-comparison.md](docs/blender-comparison.md) for the 33-domain capability
table vs Blender and [docs/plugins.md](docs/plugins.md) for the full plugin/GUI reference.

## Game 3D assets: glTF 2.0 standard, one-click Unity / UE5 / BlackEngine export

vbuilder is purpose-built for game 3D asset production (human characters + level design).
Canonical interchange is **glTF 2.0 (RH, Y-up, +Z forward, meters)** — BlackEngine's native
format; authoring stays RH Z-up (Blender/CAD friendly). One `--target` solves axes, handedness,
units, pivot, forward direction, winding flip and import hints:

```powershell
vbuilder asset human --height 180 -o assets/hero.vbuilder      # 23 parts + named sockets
vbuilder export assets/hero.vbuilder --target blackengine --profile character --out assets/hero.glb
vbuilder export assets/hero.vbuilder --target ue5 --profile character --out build/hero_ue5.glb --native-obj build/hero_ue5.obj
vbuilder asset tilekit --grid 200 --wall 300 -o assets/tilekit.vbuilder
vbuilder export assets/tilekit.vbuilder --target unity --profile level_tile --pivot origin --out assets/tilekit.glb
vbuilder spec coords                                           # coordinate standard table
```

Every export runs a strict watertight + positive-volume gate and writes `<out>.asset.json`
with native axes/units, bbox, grid/socket hints and the exact engine import command.

The **Blender-inspired GUI** (`pwsh ./scripts/build.ps1 -WithGui` → `./build/bin/vbuilder-gui`)
has header menus, tool strip, grid viewport with wire/grid/gizmo, Outliner, Properties
(Obj/Mod/Ses/Plug/Comp/Game), Script Editor with line numbers, and a Game export tab —
showing exact file:line + patch locators for precise human or agent edits.

Full reference: [docs/game-assets.md](docs/game-assets.md) and [docs/blender-comparison.md](docs/blender-comparison.md).

### Verified game-asset showcases

- **Anime-style female character**: `examples/characters/anime_heroine.vbuilder` + `anime_heroine.rig.json`
  — 46 watertight parts, 23 joints, 3 baked glTF animations (`Idle/Walk/Wave`), 8 cloth/hair sim
  parts with pin joints, wind, gravity and 3 capsule colliders, plus 8 named sockets.
- **European townhouse for level design**: `examples/levels/european_house.vbuilder`
  — 76 watertight parts on an exact 200 cm grid (arched door, pilasters, balcony, stepped gables, tiled roof).
- Both exported to Unity / UE5 / BlackEngine coordinates and validated by BlackEngine's `GltfInspect`.
