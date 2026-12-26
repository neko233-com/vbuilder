# vbuilder

**Pure-Wang, pure-AOT parametric 3D modeling CLI** with an LSP server, MCP stdio server and
project workflow, driven by **`vbuilder-pipe`** (`.vbuilder` files). Written 100% in Wang.

AI agents and developers write small scripts, verify watertightness before any file is
written, trace pipeline stages to bisect geometry bugs, and export GLB / OBJ / STL / PLY
plus zero-GPU PNG previews. A single self-contained native binary runs with **no Python,
no C runtime toolchain, and no shared-library plugin dependency**.

- **Release & verified platforms**: **Windows (x86_64)** and **macOS (arm64)** only (v0.2.0+).
  No Linux binaries are shipped and Linux is neither cross-compiled nor validated here.
- **Default packaging is pure AOT** (`plugins off`, Go `CGO_ENABLED=0`-style cross compilation:
  macOS cross-compiles a standalone Windows `.exe` with zero MSVC/sysroot dependency).
  Hybrid AOT (`-Plugins`) and the Wang source interpreter are available for hot-reload or
  interpreter experiments, never required for normal modeling.
- **CLI first, GUI deferred**: `fmt`, `symbols` and `lsp --stdio` ship in the main binary plus a
  zero-npm VS Code extension (`vbuilder-0.3.0.vsix`). The native `wang-gui` Metal (macOS) / DX12
  (Windows) 3D editor can still be built explicitly with `-WithGui`, but is not the focus now.
- **Previews**: orthographic Z-buffer rasterizer with 45° crease-angle corner normals (crisp
  CAD faces, smooth bores), Gouraud shading and specular highlights.

## Showcase

Rendered directly by the built-in zero-GPU software rasterizer. Source scripts are in
`examples/`, prebuilt GLB files and more renders are in [`demo/`](demo/README.md).

| Anime character (`anime_character.vbuilder`, 45 parts) | Terrain blockout (`level_blockout.vbuilder`, 40 parts) |
|---|---|
| ![Anime character front](demo/screenshots/anime-front.jpg) | ![Level blockout iso](demo/screenshots/level-iso.jpg) |

| Anime character (iso) | Clean-hole bracket (`bracket.vbuilder`) |
|---|---|
| ![Anime character iso](demo/screenshots/anime-iso.jpg) | ![Bracket iso](demo/screenshots/bracket-iso.jpg) |

| Armoured champion, rigged + 20 clips (`hero_champion.vbuilder`, 34 parts) | Same champion mid `attack` (CPU skinning) |
|---|---|
| ![Hero champion iso](demo/screenshots/hero-champion-iso.jpg) | ![Hero champion attack](demo/screenshots/hero-champion-attack.jpg) |

| Beastfolk scout on the `animal_humanoid` rig (`beastfolk_scout.vbuilder`) |
|---|
| ![Beastfolk scout iso](demo/screenshots/beastfolk-scout-iso.jpg) |

More previews: [anime iso](demo/screenshots/anime-iso.jpg) · [level top](demo/screenshots/level-top.jpg)
Prebuilt GLBs: [`anime-character.glb`](demo/models/anime-character.glb) (3.06 MB) ·
[`level-blockout.glb`](demo/models/level-blockout.glb) (0.91 MB) ·
[`bracket.glb`](demo/models/bracket.glb) · [`gear-spur.glb`](demo/models/gear-spur.glb) ·
[`hero-champion.glb`](demo/models/hero-champion.glb) (1.79 MB, skinned + 20 animations) ·
[`beastfolk-scout.glb`](demo/models/beastfolk-scout.glb) (1.06 MB, skinned + 20 animations).

## Character rigs and animation (v0.3.0)

Any scene becomes a skinned, animated glTF character without leaving the CLI. Rigs are generated
from one number (`--height`), the animation library ships built in, clips retarget between a human
and a beastfolk rig, and the exporter writes real `JOINTS_0` / `WEIGHTS_0` / `inverseBindMatrices`
plus one animation sampler set per clip. Full spec: **[docs/ANIMATION.md](docs/ANIMATION.md)**.

```powershell
& .\build\bin\vbuilder anim names                                   # 20 clips
& .\build\bin\vbuilder anim spec                                    # naming spec + per-clip intent
& .\build\bin\vbuilder anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o hero.glb --scene
& .\build\bin\vbuilder anim pose examples/hero_champion.vbuilder --anim attack --time 0.44 --render attack.png
& .\build\bin\vbuilder anim retarget --anim walk,attack --from humanoid --to animal_humanoid --json
```

**Naming rule (default template, non-abbreviated):** lowercase ASCII, full words, underscore
separated — `attack_heavy`, `turn_left`, `idle_combat`, `onhit`, `dodge_roll`. No `atk_h`, no
`L_upArm`, no numeric suffixes. Bone names follow the same rule (`left_upper_arm`, `right_lower_leg`).

| Category | Clips | Required |
|---|---|---|
| stance | `idle`, `idle_combat`, `crouch`, `block`, `stun`, `talk` | `idle` |
| locomotion | `walk`, `run`, `jump`, `land`, `turn_left`, `turn_right`, `dodge_roll` | `walk`, `run` |
| combat | `attack`, `attack_heavy`, `cast`, `onhit`, `death` | `attack`, `onhit`, `death` |
| expression | `victory`, `taunt` | |

| Capability | Detail |
|---|---|
| Rigs | `humanoid` (21 bones) and `animal_humanoid` (27 bones: `tail_01..03`, `left_ear`, `right_ear`, `jaw`) |
| Binding | automatic part→bone routing by name keywords + chain restriction + side restriction + rigid weapons/armour |
| Animator utilities | `mirror`, `time_scale`, `blend`, `retarget`, `sample`, `pose_worlds` / `skin_part` |
| Retarget | `walk` 8→12 tracks on the beastfolk rig, `attack` 6→10, `death` 9→13; extras derived as damped secondary motion |
| Export | skinned GLB, 42 meshes / 1 skin / 20 animations for the champion, 14,204 triangles, 1.79 MB |

Honest limit: the champion is a sculpted-primitives hero (14 k triangles, PBR colours), not a
hand-painted 30 k-triangle production asset. The pipeline — rig, weights, clips, retarget, skinning,
export — is the part that is production-shaped; the art is deliberately blockout-quality and is
expected to be replaced by an imported mesh while the same clips keep working.

## Bring your own character (v0.4.0)

The animation library is not tied to meshes authored in vbuilder. Import any skinned glTF/GLB
(Mixamo, Blender, another DCC), retarget all 20 clips onto its skeleton, validate it, and look at
frames without opening a modeling tool. Full spec: **[docs/IMPORT.md](docs/IMPORT.md)**.

```powershell
& .\build\bin\vbuilder anim check hero.glb --require-core --json          # joints, weights, quats, clip coverage
& .\build\bin\vbuilder anim inject hero.glb -o hero-rigged.glb --anim all --json   # 20 clips onto its rig
& .\build\bin\vbuilder anim preview hero-rigged.glb --anim walk --time 0.3 --render walk.png
```

| Step | What actually happens |
|---|---|
| `check` | bounds-checks every channel target and sampler accessor, verifies weight sums (1 ± 0.02), quaternion norms (1 ± 0.01), and with `--require-core` reports which of `idle`/`walk`/`run`/`attack`/`onhit`/`death` are missing (exit 3) |
| `inject` | maps foreign joint names to canonical bones (`mixamorig:LeftArm`, `forearm.L`, `thigh.R`, …), retargets with height-aware translation scaling, appends one animation per clip; the original mesh, materials and skin buffers are untouched |
| `preview` | evaluates the node graph at one instant, `world(joint) × inverseBindMatrix`, 4-influence CPU LBS, then the zero-GPU rasterizer — a structural/visual gate, not a reference renderer |

| Imported character | Injected clip (`walk`, 0.30 s) |
|---|---|
| ![Hero bind pose](demo/screenshots/hero-bind-pose.jpg) | ![Hero imported walk](demo/screenshots/hero-imported-walk.jpg) |

Fixtures in `demo/models/mixamo-named-hero.glb` rename every joint to Mixamo spelling; the matrix
asserts 21/21 mapped joints, 20 clips injected, 438 channels, `badQuaternions: 0`.

Honest limit: no IK, no constraints, no curve editor, no UV unwrap / texture baking, no morph
targets, no FBX or `.gltf` + external buffers. Rest rotations in the imported hierarchy are ignored
when deriving pivots; side detection is name-based.

## Downloads (Release `v0.4.0`)

Get prebuilt pure-AOT binaries from [GitHub Releases](https://github.com/neko233-com/vbuilder/releases/tag/v0.3.0):

| File | Contents |
|---|---|
| `vbuilder-v0.3.0-windows-x64.zip` | Standalone `vbuilder.exe` for Windows x64 (static PE) |
| `vbuilder-v0.3.0-macos-arm64.zip` | Standalone `vbuilder` binary for Apple Silicon (macOS arm64) |
| `vbuilder-0.3.0.vsix` | VS Code extension (highlighting, completion, hover, outline, LSP) |
| `vbuilder-v0.3.0-showcase.zip` | Curated showcase GLB models (incl. skinned characters) + rendered JPG previews |
| `SHA256SUMS` | SHA-256 checksums for all release archives |

Verify downloads: `shasum -a 256 -c SHA256SUMS` (macOS) or
`Get-FileHash -Algorithm SHA256` (Windows). On macOS, if Gatekeeper quarantines the downloaded
binary, remove quarantine with `xattr -d com.apple.quarantine ./vbuilder`.

## Positioning

| Dimension | vbuilder | Bob ([`Bndrwe/bob`](https://github.com/Bndrwe/bob), reference) | Blender (reference) |
|---|---|---|---|
| Script language | Original `vbuilder-pipe` with explicit `|>` and `check` assertions | Bob / Sculta pipe-script language | Python / `bpy` |
| Runtime & binary | Pure Wang **pure AOT** single binary (1.08 MB Win exe); no interpreter / plugin runtime | `v1.1.1` release is also a single native binary (~1.16 MB); official release asset is **Linux x86_64 only** | Full Blender install with bundled Python |
| Target release platforms | **Windows x86_64 + macOS arm64** | `v1.1.1` publishes `bob-linux-x86_64` only | Cross-platform DCC |
| Debugging | Per-stage `trace`, deterministic `mesh_hash`, `--until-stage` bisection, `check` gate before export | `trace` / JSON eval reports | Scene outliner, modifiers, Python console |
| Built-in validation | `verify` + strict pre-export topology gate (boundary/non-manifold edges, finite coords, positive volume) | Watertight / topology diagnostics | Geometry check add-ons, manual review |
| Project engineering | `project init / check / build` (`vbuilder.project/1`), external model manifest + SHA-256 fetcher | `bench/` task scripts | `.blend` projects, asset browser |
| Editor tooling | Built-in `fmt`, `symbols`, `lsp --stdio` + VS Code `.vsix` | Script files + CLI | Native full DCC UI |
| Export formats | GLB (PBR, skinned + animated), OBJ, STL, PLY; PNG preview | GLB, OBJ, STL; PNG path-traced render | Wide mesh/format suite, animations, UVs, textures |
| Character pipeline | Built-in 20-clip library, retargeting to **foreign** skeletons (`anim inject`), skinned+animated GLB export, CPU LBS preview of any imported GLB, `anim check` conformance gate | none — static CSG only | Full armature/IK/constraint stack, NLA, shape keys |
| Preview renderer | Zero-GPU CPU Z-buffer Gouraud + specular rasterizer (crease-angle normals) | CPU path tracer with BVH + ACES (`--spp`) | Cycles / EEVEE / Workbench |
| Agent interface | MCP stdio server (`spec`, `eval`, `render`, `inspect`, `verify`, `trace`) | CLI / JSON output | Operator / Python automation |

vbuilder-pipe is **not** compatible with Bob-Pipe or Sculta-Pipe. Bob and Sculta are product
and workflow inspirations; `bench/tasks/bob/` contains unmodified Bob benchmark scripts under
MIT license (see `bench/LICENSE.bob`). The single `|` pipe operator is rejected with a hint
to use `|>`.

## Project workflow and external test models

Keep binary test meshes out of `git clone`. Curated showcase models live in `demo/`; larger
stress and format-specific models live in GitHub Releases of
[`neko233-com/vbuilder-open-library`](https://github.com/neko233-com/vbuilder-open-library)
(`models-v1`) and are downloaded into `.cache/assets/` with SHA-256 verification:

```powershell
# Fetch the 5 external models (anime character GLB, level blockout GLB, 190k-face stress GLB,
# watertight level-blockout OBJ, and an intentional open-sheet OBJ negative test):
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json

# Scaffold and maintain your own model project (pure Wang):
./build/bin/vbuilder project init my-prop --name MyProp --json
./build/bin/vbuilder project check my-prop --json
./build/bin/vbuilder project check my-prop --include-external --external-dir .cache/assets --json
./build/bin/vbuilder project build my-prop --out my-prop/dist --json
```

`scripts/fetch-assets.ps1` supports `-Only`, `-VerifyOnly` (detects tampered cache), `-Offline`,
`-IncludeBundle`, `-Retries` (default 3) and `-TimeoutSec`, and never leaves partial files behind.

## Performance vs Bob

See **[docs/benchmarks.md](docs/benchmarks.md)** for full reproducible methodology, per-task
numbers and honest limitations. Reproduce with PowerShell 7 (`pwsh scripts/bench.ps1`).

Headline numbers (full methodology, all 17 rows, and caveats in [docs/benchmarks.md](docs/benchmarks.md)):

| Metric | vbuilder (pure AOT) | Bob `v1.1.1` | Notes |
|---|---|---|---|
| Binary size | **1.08 MB** (Win `.exe`) / **1.28 MB** (macOS) | **1.16 MB** | Both are native binaries, neither needs Python |
| Cold start (`--version`) | **1.81 ms** median on macOS M4; **8.94 ms** on shared VM | **8.49 ms** median on same shared VM | Effectively tied on the same VM |
| CSG `eval` speed (14 strict-pass tasks geomean, same VM) | 218.28 ms | 17.95 ms | **Bob is ~12.2× faster** and emits 3–8× fewer triangles |
| Volume accuracy on passing CSG tasks | **0.00%** diff vs Bob on all 14 | reference | vbuilder additionally blocks non-watertight export |
| Preview render (`640×480`, not quality-equivalent) | **~200–370 ms** zero-GPU raster | **~1,150–1,370 ms** path trace `--spp 16` | Fast orthographic feedback vs ray-traced image |
| Skinned character bake (`hero_champion`, 14,204 tris, 20 clips, M4) | **110 ms** (3 runs, identical) | not supported | Bob exports static CSG only — no rig, skin, or animation clip output |
| Strict watertight benchmark pass (v0.2.6) | **16 / 17** (`lens_cap` fixed in v0.2.4) | 17 / 17 exported | Only `pipe_tee` remains non-strict; near-tangential tube intersection, needs exact predicates |

v0.2.6 clips against the other solid's *bounds* before its planes: a polygon whose AABB misses the other AABB can be neither inside it nor split by its surface, so it is kept without any BSP walk. Native 17-task geomean **49.4 → 45.0 ms** on Apple M4 (`pipe_tee` **2025 → 1072 ms**, 1.89x), strict watertight stays **16/17**, and every closed fixture keeps its volume to 0.000% while emitting fewer triangles (`bracket` 2060 → 1430, `flange` 9334 → 4764). docs/benchmarks.md records the ray-parity classifier that reached 658 ms on `pipe_tee` yet broke strictness down to 4/17, which is why the remaining 2.5x to Bob needs a new kernel rather than a smarter clip.

v0.2.5 turns `collapse_short_edges` into a **single-pass union-find seam merge** (it used to rebuild the whole edge table and rescan every edge for one shortest seam edge, up to 96 times). Native 17-task geomean **55.5 → 49.4 ms** on Apple M4, with the `pipe_tee` outlier **5329 → 2025 ms (2.63×)**; strict watertight stays **16/17** and all 11 CLI fixture hashes are byte-identical to v0.2.4. docs/benchmarks.md records the two larger experiments that were reverted for correctness (best-splitter BSP seeding: `pipe_tee` 0.95 s but strict 13/17; AABB-pruned clipping: strict 2/17), which is why closing the remaining gap to Bob needs a new kernel rather than more micro-optimisation.

v0.2.3 CSG optimization (spatial-grid T-junction lookup, scalarized plane/poly math) improves native 17-task median geomean **1.55× on both macOS arm64 and Windows x86_64** (Mac M4: 108.71 → 69.98 ms; Windows: 204.43 → 132.23 ms; `pipe_tee` 5.7× / 5.04× faster) with 17/17 identical output hashes — details in [docs/benchmarks.md](docs/benchmarks.md).

v0.2.3 adds **batched pairwise-disjoint cutter cuts** (skipping redundant intermediate global `repair_mesh` and filtering non-overlapping cutter AABBs), fixing `pegboard` watertightness (**15/17 strict**) and improving native 17-task geomean a further **1.32× (Mac) / 1.27× (Windows)** over v0.2.2 — cumulative **2.08× / 1.97×** vs v0.2.1.

Bottom line: **Bob currently wins CSG modeling throughput by roughly an order of magnitude** on complex single curved CSG kernels. vbuilder
is for developers and agents who want a tiny, pure-Wang, pure-AOT CLI that runs on **Windows and macOS**
with strict pre-export watertight guarantees, ~2 ms-class cold start on Apple Silicon, instant shaded
previews, LSP/VS Code/MCP integration, and `project init/check/build` engineering.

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
    |> cut(cylinder(radius=hole_r, height=20, segments=32) |> translate(dx=-16),
           cylinder(radius=hole_r, height=20, segments=32) |> translate(dx=16))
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
| `anime_character.vbuilder` | 45-part PBR mint twintail sailor anime character (`--scene` exports all parts; 100% watertight) |
| `level_blockout.vbuilder` | 40-part four-quadrant canal level/terrain blockout (castle, village, forest, market; `--scene`) |

## Documentation

- [docs/language-design.md](docs/language-design.md) — design rationale, grammar, units, hash spec, non-goals
- [docs/spec.md](docs/spec.md) — complete vbuilder-pipe reference: primitives, operators, materials, checks, errors, JSON schemas
- [docs/cli.md](docs/cli.md) — every subcommand, flag, exit code, JSON report schema, examples
- [docs/agent-guide.md](docs/agent-guide.md) — agent closed loop, warnings, MCP client setup, BlackEngine workflow
- [docs/architecture.md](docs/architecture.md) — module map, CSG caveats, determinism, performance notes
- [docs/testing.md](docs/testing.md) — build/test commands, headless-first discipline, clean-checkout contract
- [docs/platforms.md](docs/platforms.md) — platform support policy (Windows x64 + macOS arm64), pure AOT zero-toolchain cross-compilation
- [docs/benchmarks.md](docs/benchmarks.md) — Bob head-to-head benchmark and native platform numbers
- [demo/README.md](demo/README.md) — curated models, screenshots and reproduction commands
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

## Extended agent + game-asset toolchain (this branch)

- **Plugins (OpenIDEA-inspired)**: native `.wang` hot-reload plugins by default + optional pure-Wang WASM v1 sandbox; capability risk + consent ledger (`.vbuilder/grants.json`), git/HTTP install with provenance (`vbuilder plugin install <url>`, `update`, `uninstall`, `sources`). See [docs/plugins.md](docs/plugins.md).
- **Precise agent edits + human coexistence**: `vbuilder scene_state` / `patch` / `session` CLI and MCP tools edit exact `let` / `part` / `stage` / `check` lines with `base_rev` CAS and NDJSON journal; GUI outline shows line numbers so humans and agents never clobber each other.
- **Game coordinates & animated showcases**: `vbuilder spec coords`, `vbuilder export --target blackengine|unity|ue5`, `vbuilder asset human|tilekit|weapon`, `vbuilder compare blender`. Verified examples: `examples/characters/anime_heroine.vbuilder` + `anime_heroine.rig.json` (46 watertight parts, 23 joints, 3 glTF clips, 8 cloth-sim parts, 3 colliders) and `examples/levels/european_house.vbuilder` (76 watertight parts, 200 cm grid). See [docs/game-assets.md](docs/game-assets.md) and [docs/blender-comparison.md](docs/blender-comparison.md).

## v0.6.0 — Blender-grade modeling kit + add-ons (production)

- **Blender-style operators** (`src/BlenderOps.wang`, strict watertight gate):
  `rounded_box`, `revolve`/`lathe`, `sweep`/`tube`, `bevel`, `inset`, `subdivide`,
  `smooth` (Taubin), `decimate` (watertight LOD), `weld`, `flip`, `recalc`, `hollow`/`solidify`, `uv`.
- **Blender-style add-ons** (`vbuilder addon list|info|run|enable|disable|catalog`, MCP `addon_*`):
  four bundled native `.wang` hot-reload add-ons in `examples/addons/` — `quick_hardsurface`,
  `blender_lod_chain`, `blender_character_sockets`, `blender_modifier_stack` — with category,
  properties panel, hotkey, `.vbuilder` templates and strict verification of generated scripts.
- **Blender-inspired native GUI**: viewport view presets (Iso/Front/Top/Right), Grid/Wire overlays,
  Outliner with line numbers, 6 Properties tabs (Obj/Mod/Ses/Plug/Comp/Game), line-numbered Script
  Editor, session rev + CAS journal and one-click game export.
- Docs: [docs/addons.md](docs/addons.md), [docs/blender-comparison.md](docs/blender-comparison.md),
  [docs/cli.md](docs/cli.md), [docs/spec.md](docs/spec.md).
