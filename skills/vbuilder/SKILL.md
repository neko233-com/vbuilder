---
name: vbuilder
description: Build, debug and verify parametric 3D models in pure-Wang vbuilder using the vbuilder-pipe language (.vbuilder files with explicit |> pipelines and check assertions), inspect geometry/topology, trace pipeline stages, render PNG previews and export GLB/OBJ/STL/PLY via vbuilder CLI or MCP.
---

# vbuilder skill

## Binary lookup

- Prefer `build/bin/vbuilder` in the repo. From BlackEngine it is `../vbuilder/build/bin/vbuilder`.
- Platforms: **Windows (x86_64) and macOS (arm64) only** (v0.2.0+). Release zip contains a single pure AOT binary (~0.38 MB zip; ~1 MB Win exe). Do not build, cross-compile or test Linux targets. Ubuntu 24.04 LTS is only the floor if someone self-builds on Linux.
- Build if missing: `pwsh -NoProfile -File ./scripts/build.ps1` (CLI is **pure AOT by default** — zero plugins, no C runtime/toolchain dependency, Go `CGO_ENABLED=0`-style cross-compile). `-Plugins` builds optional Hybrid AOT for plugin experiments; `-WithGui` builds optional deferred Metal/DX12 GUI (`wang-gui`).
- Editor subcommands: `vbuilder fmt <file|-> [--check|--write]`, `vbuilder symbols <file|-> [--json]`, `vbuilder lsp --stdio`.
- Project workflow (`project` or `init` shortcut):
  - `vbuilder project init <dir> [--name N] [--force] --json` -> scaffolds `vbuilder.project/1` (`vbuilder.project.json`, `models/prop.vbuilder`, `scenes/main.vbuilder`, `assets/external.json`, `scripts/fetch-assets.ps1`, etc.).
  - `vbuilder project check <dir> [--include-external] [--external-dir DIR] --json` -> batch `verify` + external model audit (`min_faces`, `require_watertight`).
  - `vbuilder project build <dir> [--out DIR] [--no-render] [--size WxH] --json` -> batch GLB export + round-trip `inspect` + PNG previews.
  - Fetch external test models (anime character GLB, level blockout GLB, highpoly stress GLB, level blockout OBJ, intentional open-sheet negative OBJ) with `pwsh scripts/fetch-assets.ps1 -Json` into `.cache/assets/` (cached by SHA-256, supports `-Only`, `-VerifyOnly`, `-Offline`, `-IncludeBundle`, `-Retries`; never commit binary models outside `demo/`).
  - Prebuilt curated models & renders are in `demo/` (`demo/README.md`) so you can inspect `anime-character.glb` / `level-blockout.glb` immediately without downloading external packs.
- Always run `vbuilder spec` first for the machine spec; read `docs/spec.md` for the full
  reference.

## Core loop

1. Write a `.vbuilder` script.
2. `vbuilder verify part.vbuilder --json` — built-in checks + every script `check`.
3. `vbuilder eval part.vbuilder --json` — inspect `parts` and `warnings`.
4. `vbuilder eval part.vbuilder --render build/preview.png --view quad` — preview.
5. On failure: `vbuilder trace part.vbuilder --dump-dir build/trace`; bisect with
   `--until-stage N`.
6. Final export: `vbuilder eval part.vbuilder --out assets/model.glb`.

Multi-part assemblies: select all `part` parts with `--scene` (verify + eval + trace).

## Grammar cheat sheet

```vbuilder
units("mm")

let width = 60
let height = 8

part "base" = box(width=width, depth=width, height=height)
    |> translate(dx=0, dy=-width/2, dz=0)
    |> cut(cylinder(radius=4, height=height+10, segments=24) |> translate(dx=-18, dz=-5),
           cylinder(radius=4, height=height+10, segments=24) |> translate(dx=18, dz=-5))
    |> material("steel")

check watertight
check min_volume=5000
check max_tris=3000
```

### Statements

- Comments: `#` or `//` outside strings (single `/` stays division, e.g. `d/2`).
- Optional numeric kwargs use documented defaults when omitted (`segments=32`, `rings=16`, `sx/sy/sz=1`); required missing kwargs raise `E_ARGS`.
- Primitive placement order is `rot -> z0 -> at`; `at` array creates multi-shell copies (safe in `cut`/`union` — multi-shell booleans run per connected shell).
- `units("m" | "cm" | "mm")` — length unit (default `m`).
- `let name = expr` — private immutable binding; not in scene graph.
- `part "name" = expr` — named scene node; also updates `s.last`.
- `check rule1, rule2` — asserts on most recent mesh (`s.last`); put it right after the part.
- Bare expression — sets last mesh only.

### Primitives (all accept `rot`, `z0`, `at` placement kwargs in that order)

| Primitive | Signature |
|---|---|
| `box(width, depth, height)` | all > 0 |
| `cylinder(radius, height, segments=32)` | alias `cyl`; segments ≥ 6 |
| `cone(radius1, radius2, height, segments=32)` | `radius2=0` pointed cone; ≥0, one > 0 |
| `sphere(radius, segments=32, rings=16)` | rings ≥ 3 |
| `torus(major_radius, minor_radius, major_segments=40, minor_segments=20)` | major > minor > 0 |
| `pipe(outer_radius, inner_radius, height, segments=32)` | outer > inner > 0 |
| `polygon(sides, radius, height)` | sides ≥ 3 |
| `extrude(points, height)` | 2D polygon list, concave via ear-clipping |
| `gear(teeth, module, height, bore=0)` | basic trapezoidal profile gear; verify before use |
| `rounded_box(width, depth, height, radius, segments=2)` | alias `bevel_box`; beveled/rounded box |
| `revolve(profile, segments=32)` | alias `lathe`; `profile=[(r,z), ...]` bottom→top around +Z |
| `sweep(profile, path)` | alias `tube`; closed 2D profile swept along 3D polyline |

### Operators (pipe stage or function call)

`translate(dx=0, dy=0, dz=0)` (alias `move`), `rotate(rx=0, ry=0, rz=0, origin=(0,0,0))`,
`scale(s)` / `scale(sx, sy, sz)`, `mirror(axis="x")`, `mirror_both(axis="x")`,
`union(a, b, ...)` (alias `add`), `cut(a, b, ...)` (alias `subtract`), `intersect(a, b)`,
`join(a, b, ...)` (alias `combine`), `array(count, dx=0, dy=0, dz=0)`,
`radial(count, radius=0)`, `place_z0(z=0)` (alias `align_z0`), `center()`,
`subdivide(levels=1)` (alias `subdiv`, Catmull-Clark; `tris x6` per level, stays watertight),
`inset(amount=0.05)` (polygon inset, silhouette unchanged), `bevel(amount=0.02, segments=1)` (real chamfer/rounded bevel on the polygon kernel),
`uv(padding=0.01)` (smart-project UV unwrap, exports glTF `TEXCOORD_0`; call it last),
`smooth(iterations=2, factor=0.35)` (Taubin smoothing, topology/UV preserved),
`decimate(ratio=0.5)` (watertight grid-clustering LOD), `weld(distance=0.001)` (merge near verts),
`hollow(thickness=1.0)` (alias `solidify`, inverted inner shell), `flip()`, `recalc()` (alias `recalc_normals`, consistent outward winding),
`material(preset="plastic", color="", metallic=..., roughness=...)`,
`color(r, g, b)` / `color("#rrggbb")` / `color((r,g,b))`.

### Material presets

`plastic`, `ceramic`, `steel`, `aluminum`, `brass`, `copper`, `gold`, `rubber`, `wood`,
`concrete`, `glass`. `glass` is a tinted shading preset only — no refraction/transmission.

### `check` rules

`watertight` / `watertight=false`, `min_volume=<num>`, `max_volume=<num>`, `max_tris=<int>`,
`min_tris=<int>`, `bbox_max=(x, y, z)`.

### Expressions

Numbers, strings, `true`/`false`, `pi`, points `(x,y)` / `(x,y,z)`, point lists `[(x,y), ...]`.
Arithmetic `+ - * /`, unary `-` `!`, comparisons `== != < > <= >=`.
Math: `sqrt`, `abs`, `sin`, `cos`, `tan` (degrees), `min`, `max`, `floor`, `ceil`.
Queries: `volume(m)`, `area(m)`, `tris(m)`.

## Pitfalls

- Single `|` is a syntax error — use `|>`. `//` comments are unsupported; use `#`.
- Unknown kwargs error out (no silent no-op). Primitives take `rot`/`z0`/`at`; pipe stages use
  `translate(dx=..., dy=..., dz=...)`, `rotate(...)`. There is no `translate(at=...)`.
- `cut` disjoint from body warns `W_CUT_MISS`; move/resize the cutter to overlap and pass
  through both faces.
- Overlap boolean unions by an epsilon (e.g. 0.1 mm); exact coplanar touching can make slivers
  and non-manifold edges. Separate shells use `join`, but keep mirrored/duplicated copies
  disjoint (air gap) so `join` does not stitch touching faces into non-manifold edges.
- `eval`/`convert` default strict; `trace` defaults non-strict so broken intermediates can be
  bisected.
- Reported metrics are in script units (`volume` unit³, `area` unit²), not exported meters.
- No `bevel`/`shell`/`subsurf`/`loft`/`smooth`, no 3MF, no path tracing, no `--spp`;
  unsupported flags/formats exit 2 explicitly.
- `--set name=value` overrides a top-level `let` RHS; unknown name → `E_SET_UNKNOWN`.

## References

- `docs/spec.md` — complete language reference, materials, checks, errors, JSON schemas
- `docs/cli.md` — subcommands, flags, exit codes, report schemas, examples
- `docs/agent-guide.md` — loop, warning fixes, MCP setup, BlackEngine workflow
- `docs/architecture.md` — module map, CSG caveats, determinism, performance
- `docs/mcp.md` — MCP protocol and tool tables
- `skills/vbuilder/scenes.md` — practical part recipes with verification commands

### Blender-style add-ons (`vbuilder addon`)

Bundled native `.wang` add-ons in `examples/addons/` with category/panel/hotkey metadata:
`quick_hardsurface`, `blender_lod_chain`, `blender_character_sockets`, `blender_modifier_stack`.

```powershell
vbuilder addon list --json
vbuilder addon catalog --json
vbuilder plugin grant quick_hardsurface script:eval,log   # consent is never auto-granted
vbuilder addon run quick_hardsurface --args '{"width":80}' --json
```

MCP tools: `addon_list`, `addon_catalog`, `addon_info`, `addon_run` + add-on-contributed
`mcpTools`. GUI **Plug** tab lists every add-on with its hotkey and runs it on click.
See [docs/addons.md](../../docs/addons.md) and [docs/blender-comparison.md](../../docs/blender-comparison.md).
