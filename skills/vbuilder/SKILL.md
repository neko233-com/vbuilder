---
name: vbuilder
description: Build, debug and verify parametric 3D models in pure-Wang vbuilder using the vbuilder-pipe language (.vbuilder files with explicit |> pipelines and check assertions), inspect geometry/topology, trace pipeline stages, render PNG previews and export GLB/OBJ/STL/PLY via vbuilder CLI or MCP.
---

# vbuilder skill

## Binary lookup

- Prefer `build/bin/vbuilder` in the repo. From BlackEngine it is `../vbuilder/build/bin/vbuilder`.
- Build if missing: `pwsh -NoProfile -File ./scripts/build.ps1` (CLI defaults to pure AOT; `-Plugins` builds host-only Hybrid AOT; `-WithGui` also builds pure-AOT Metal/DX12 native editor `build/bin/vbuilder-gui`).
- Editor subcommands: `vbuilder fmt <file|-> [--check|--write]` (pure Wang formatter), `vbuilder symbols <file|-> [--json]` (outline symbols, error-tolerant), `vbuilder lsp --stdio` (LSP server used by VS Code extension in `editors/vscode/`).
- GUI (optional, macOS Metal / Windows DX12): `vbuilder gui <file.vbuilder> [--capture out.bmp] [--json]` or `./build/bin/vbuilder-gui --preset parts --capture out.bmp --json`.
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

### Operators (pipe stage or function call)

`translate(dx=0, dy=0, dz=0)` (alias `move`), `rotate(rx=0, ry=0, rz=0, origin=(0,0,0))`,
`scale(s)` / `scale(sx, sy, sz)`, `mirror(axis="x")`, `mirror_both(axis="x")`,
`union(a, b, ...)` (alias `add`), `cut(a, b, ...)` (alias `subtract`), `intersect(a, b)`,
`join(a, b, ...)` (alias `combine`), `array(count, dx=0, dy=0, dz=0)`,
`radial(count, radius=0)`, `place_z0(z=0)` (alias `align_z0`), `center()`,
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
