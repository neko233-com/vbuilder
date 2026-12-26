# vbuilder-pipe Specification

This document is the complete reference for vbuilder-pipe v0.1. `vbuilder spec` summarizes
the language; tests assert advertised functions exist and appear in these docs. For the
machine-readable spec, run `vbuilder spec --json`.

## 1. Identity

| Field | Value |
|---|---|
| Language | `vbuilder-pipe` |
| Language version | `0.1` |
| Canonical extension | `.vbuilder` (`.vb` accepted as input alias) |
| Report schema | `vbuilder.report/1` |
| Spec schema | `vbuilder.spec/1` |
| Verify schema | `vbuilder.verify/1` |
| Product version | `0.4.0` |

## 2. Files, units and coordinates

- Coordinates **Z-up**; angles **degrees** (Euler XYZ: applied X, then Y, then Z around local
  origin or `origin` point).
- Lengths are script units. Supported units:

| Unit | `unit_scale` |
|---|---|
| `m` | 1.0 |
| `cm` | 0.01 |
| `mm` | 0.001 |

- Exports: `.glb` converts Z-up to glTF Y-up `(x, z, -y)` and multiplies positions by
  `unit_scale` (or `--export-scale` override), embeds PBR material color/metallic/roughness and
  `asset.extras.unit_scale`. `.obj`, `.stl`, `.ply` keep Z-up and multiply by `unit_scale`.
- Report metrics are in **script units**: `volume` in `unit³`, `area` in `unit²`.

## 3. Statements and comments

- Line comments `#` or `//` outside double-quoted strings. `"#e8f0ff"` is valid inside a string.
  A single `/` stays division (e.g. `d/2`); `//` outside strings comments to end of line.
- One statement per line; a trailing `;` is tolerated.
- Multi-line continuation: a statement spans lines only when the current line (after stripping
  `#` comment and trimming trailing spaces) ends with `|>`, or the next trimmed line starts with
  `|>`.
- Identifiers: `[A-Za-z_][A-Za-z0-9_]*`.

| Statement | Form | Effect |
|---|---|---|
| Unit | `units("m" \| "cm" \| "mm")` | Sets script length unit. |
| Binding | `let name = expr` | Private immutable value; does NOT add to `scene.parts`. Value semantics: transforms return new meshes. |
| Part | `part "name" = expr` (or `part name = expr`) | Named scene node; added to `s.parts` in definition order (duplicate name replaces in place); also updates `s.last`. |
| Check | `check rule1, rule2` | Assertion on the most recent mesh (`s.last`). `check(...)` parens tolerated. |
| Bare expression | `<expr>` | Evaluates and sets current/last mesh; no named part. |

## 4. Expressions

### 4.1 Literals and values

- Numbers: float64 (`0.12`, `1e-3`, `42`).
- Strings: `"..."`.
- Booleans: `true`, `false`.
- Constant: `pi`.
- Points/tuples: `(x, y)`, `(x, y, z)`.
- Point lists: `[(x,y), (x,y), ...]`; list literals `[e1, e2]`.

### 4.2 Operators

Arithmetic: `+`, `-`, `*`, `/`, unary `-`, unary `!` on booleans.
Comparisons: `>`, `<`, `>=`, `<=`, `==`, `!=` (usable in bindings and expressions).

### 4.3 Math functions

| Function | Notes |
|---|---|
| `sqrt(x)` | Square root. |
| `abs(x)` | Absolute value. |
| `sin(deg)`, `cos(deg)`, `tan(deg)` | Trig takes **degrees**. |
| `min(a, b)`, `max(a, b)` | Two-argument min/max. |
| `floor(x)`, `ceil(x)` | Rounding. |

### 4.4 Geometry query functions

| Function | Returns |
|---|---|
| `volume(m)` | Absolute volume (script units³). |
| `area(m)` | Surface area (script units²). |
| `tris(m)` | Triangle count. |

Usable in `let` bindings or numeric expressions.

## 5. Primitives

All return a new `core.Mesh` with CCW outward normals. All accept the common placement kwargs
in fixed order: `rot=(rx,ry,rz)` → `z0=<number>` → `at=(x,y)` / `(x,y,z)` / point list.

Except `extrude`, primitives are centered at local `(0,0,0)`; `z0` shifts the bottom to the
given Z.

| Primitive | Parameters, defaults, valid ranges |
|---|---|
| `box(width, depth, height)` | Required `width`, `depth`, `height` > 0. |
| `cylinder(radius, height, segments=32)` | Alias `cyl`. `radius > 0`, `height > 0`, `segments` integer ≥ 6. |
| `cone(radius1, radius2, height, segments=32)` | Bottom `radius1`, top `radius2` (≥ 0; at least one > 0; `radius2=0` for pointed cone), `height > 0`, `segments` ≥ 6. |
| `sphere(radius, segments=32, rings=16)` | `radius > 0`, `segments` ≥ 6, `rings` ≥ 3. |
| `torus(major_radius, minor_radius, major_segments=40, minor_segments=20)` | `major_radius > minor_radius > 0`, `major_segments` ≥ 6, `minor_segments` ≥ 3. |
| `pipe(outer_radius, inner_radius, height, segments=32)` | Hollow tube `outer_radius > inner_radius > 0`, `height > 0`, `segments` ≥ 6. |
| `polygon(sides, radius, height)` | Regular `sides`-gon prism; `sides` integer ≥ 3, `radius > 0`, `height > 0`. |
| `extrude(points, height)` | Extrudes 2D polygon `points=[(x,y), ...]` (CCW or CW accepted; concave supported via ear-clipping; first point auto-deduped if repeated) along local Z from `0` to `height`. Self-intersecting outlines error in strict mode (`E_VALUE`) or warn in `--no-strict`. |
| `gear(teeth, module, height, bore=0)` | **Basic trapezoidal-tooth gear** from `Primitives.gear` (`teeth ≥ 3`). This is a profile gear, not an involute-precision engineering gear; verify watertightness before use. |
| `rounded_box(width, depth, height, radius, segments=2)` | Alias `bevel_box`. Beveled/rounded box built on the polygon bevel kernel; `radius` is clamped to 45% of the smallest dimension. |
| `revolve(profile, segments=32)` | Alias `lathe`. Axisymmetric solid around +Z from `profile=[(r,z), ...]` (2D pairs, bottom→top; `r=0` creates a pole instead of a flat cap). |
| `sweep(profile, path)` | Alias `tube`. Closed 2D `profile=[(x,y), ...]` swept along a 3D polyline `path=[(x,y,z), ...]` with parallel-transport frames; caps triangulated by ear clipping. |

## 6. Mesh operators

Operators work both as pipe stage `a |> op(...)` and as function `op(a, ...)`.

| Operator | Alias | Semantics |
|---|---|---|
| `translate(dx=0, dy=0, dz=0)` | `move` | Also positional `translate(dx, dy, dz)`. Pure translation; returns new mesh. |
| `rotate(rx=0, ry=0, rz=0, origin=(0,0,0))` | — | Degrees Euler XYZ about `origin` point. |
| `scale(s)` / `scale(sx, sy, sz)` / `scale(sx=..., sy=..., sz=...)` | — | Uniform or axis scale. Negative determinant flips winding so outward normals stay correct. |
| `mirror(axis="x")` | — | Mirrored copy only, across plane normal to `axis` (`"x"`, `"y"`, `"z"`); winding flipped. |
| `mirror_both(axis="x")` | — | Symmetric union of original + mirror (CSG union). Prefer non-overlapping mirror pairs or `join` for touching cases. |
| `union(a, b, ...)` | `add` | CSG boolean union of ≥ 2 meshes; inherits material from first operand. |
| `cut(a, b, ...)` | `subtract` | CSG boolean difference; each cutter `b...` is cut from `a` sequentially. A cutter whose bbox does not overlap the body is skipped with warning `W_CUT_MISS` instead of failing. |
| `intersect(a, b)` | — | CSG boolean intersection. |
| `join(a, b, ...)` | `combine` | Non-boolean concatenation into one mesh; shells stay separate (`components` counts disconnected bodies). Watertight stays true when every input shell is watertight. |
| `array(count, dx=0, dy=0, dz=0)` | — | Linear array of `count` copies (original at k=0), concatenated. |
| `radial(count, radius=0)` | — | `count` rotated copies around Z: placed at `+radius` along local X then rotated by `k*360/count` degrees. |
| `place_z0(z=0)` | `align_z0` | Shifts mesh vertically so min-Z equals `z`. |
| `center()` | — | Translates mesh so bbox center is `(0,0,0)`. |
| `subdivide(levels=1)` | `subdiv` | Catmull-Clark subdivision surface. Each level replaces every triangle with three quads (six triangles), so `tris x6` per level; closed shells stay watertight and shrink toward the limit surface. `levels` is clamped to 1..3. |
| `uv(padding=0.01)` | — | Smart-project UV unwrap. Faces are box-projected along their dominant normal, coplanar edge-neighbours are grouped into islands, islands are shelf-packed into 1x1 UV space with `padding` between them. Produces a corner-domain UV layer (`3 x tris` pairs) that exports to glTF `TEXCOORD_0`; geometry, hash and watertightness are unchanged. Boolean/subdivide/array drop the layer, so call `uv()` last. |
| `inset(amount=0.05)` | --- | Polygon inset. Every face shrinks by `amount` (measured perpendicular to its edges, clamped to 45% of the shorter edge) and a quad band bridges the old boundary, so the silhouette does not move while each face gets its own editable border. Runs on the polygon kernel: the input is welded (boolean T-junctions) and straight-run vertices are dissolved first. Output stays watertight and keeps volume. |
| `bevel(amount=0.02, segments=1)` | --- | Polygon bevel. Every face is inset, every manifold edge becomes a strip that arcs from one side to the other through a point offset by `amount` along the edge, and every original vertex closes with an angle-sorted patch. `segments=1` is a hard chamfer, higher counts round the profile through a quadratic Bezier (the apices are interior points of the strip, corners include them, so the result stays closed). Edge strips and corner patches are real polygons, so loop/quad topology survives for further editing. |
| `smooth(iterations=2, factor=0.35)` | — | Taubin λ/μ vertex smoothing (λ=`factor`, μ=−1.06λ) using area-uniform neighbor averages. Shrinkage-free; topology, winding, UV order and watertightness are preserved. |
| `decimate(ratio=0.5)` | — | Watertight LOD reduction via uniform 3D grid vertex clustering (cell derived from bbox and `ratio`, clamped to 0.05..1). Rejects topology-breaking collapses by returning the unmodified mesh (strict gate stays authoritative). |
| `weld(distance=0.001)` | — | Spatial-hash union-find merge of near-coincident vertices within `distance` (T-junction / seam cleanup); drops degenerate triangles. |
| `flip()` | — | Reverse every triangle's winding and reorder corner UVs accordingly. |
| `recalc()` | `recalc_normals` | BFS consistent-orientation repair over welded-edge adjacency, then outward orientation via positive signed volume. |
| `hollow(thickness=1.0)` | `solidify` | Closed-solid shelling: offsets an inverted inner skin inward along welded vertex normals and joins it with the outer skin (watertight 2-component shell with positive volume). Falls back unchanged if the offset self-intersects. |
| `material(preset="plastic", color="", metallic=..., roughness=...)` | — | Preset material; also positional `material("steel")`. `color=` overrides base color as hex `"#rrggbb"` or `(r,g,b)` floats 0..1. `metallic=` / `roughness=` override preset values in 0..1. Unknown preset without explicit color → `E_VALUE` listing presets. |
| `color(r, g, b)` / `color("#rrggbb")` / `color((r,g,b))` | — | Sets RGB color 0..1 on material; keeps metallic/roughness. |

## 7. Material presets

Exact RGB (0..1), metallic and roughness values from the implementation:

| Preset | R | G | B | Metallic | Roughness |
|---|---|---|---|---|---|
| `plastic` | 0.80 | 0.82 | 0.86 | 0.00 | 0.45 |
| `ceramic` | 0.91 | 0.94 | 1.00 | 0.00 | 0.22 |
| `steel` | 0.70 | 0.73 | 0.78 | 0.90 | 0.28 |
| `aluminum` | 0.84 | 0.86 | 0.89 | 0.85 | 0.32 |
| `brass` | 0.86 | 0.68 | 0.30 | 0.88 | 0.30 |
| `copper` | 0.85 | 0.48 | 0.32 | 0.90 | 0.28 |
| `gold` | 1.00 | 0.78 | 0.28 | 1.00 | 0.22 |
| `rubber` | 0.16 | 0.17 | 0.19 | 0.00 | 0.85 |
| `wood` | 0.58 | 0.40 | 0.24 | 0.00 | 0.72 |
| `concrete` | 0.62 | 0.62 | 0.60 | 0.00 | 0.90 |
| `glass` | 0.75 | 0.88 | 0.95 | 0.05 | 0.08 |

`glass` is a tinted shading preset only; there is no refraction or transmission in the
renderer.

## 8. `check` rules

| Rule | Meaning |
|---|---|
| `watertight` (or `watertight=true`) | Closed manifold: boundary edges 0, non-manifold edges 0. |
| `watertight=false` | Explicitly assert an open mesh during debugging. |
| `min_volume=<num>` | Volume ≥ value (script units³). |
| `max_volume=<num>` | Volume ≤ value. |
| `max_tris=<int>` | Triangle count ≤ value. |
| `min_tris=<int>` | Triangle count ≥ value. |
| `bbox_max=(x, y, z)` | All three bbox maximum coordinates ≤ given bounds (script units). |

Statement form applies to `s.last`; put `check` immediately after the `part` or pipeline you
want to check. Inline: `value |> check(rule...)` passes the mesh through unchanged. Failing
checks report code `E_CHECK` with expected vs actual.

`verify` built-in checks per selected part: finite coordinates (`finite`), zero degenerate
triangles (`degenerate == 0`), watertight closed manifold, positive volume, non-empty mesh
(`tris > 0`).

## 9. Error codes

Text errors: two lines `line <L> col <C> [<CODE>]: <message>` and `hint: <actionable fix
hint>`. `L`/`C` are 1-based; source-independent engine gates report line/column `0`.

| Code | Cause | Typical fix hint |
|---|---|---|
| `E_SYNTAX` | Parser / lexer failure: unexpected token, unterminated string, unsupported `|`, trailing token, missing `(` after `|>`. | Review the script line; use `|>` instead of `|`; close strings and call parens. |
| `E_UNKNOWN_FN` | Function name not recognized. | Check the primitive/operator name against this spec; unknown kwargs also rejected. |
| `E_UNKNOWN_VAR` | Variable / binding name not defined. | Add a top-level `let name = ...` binding or fix the name. |
| `E_ARGS` | Wrong argument count, duplicate keyword, positional after keyword, both positional and named, missing required argument, unknown check rule, empty part name. | Put positional args before keyword args; pass each kwarg once; use supported rule names. |
| `E_VALUE` | Numeric value out of range (e.g. non-positive radius/height, unknown preset without color, self-intersecting outline in strict mode). | Use positive dimensions within documented ranges; pick a listed preset or pass explicit `color`. |
| `E_UNIT` | `units(...)` received a non-string or unsupported unit name. | Use `units("m")`, `units("cm")` or `units("mm")`. |
| `E_CHECK` | A `check` rule failed (expected vs actual). | Inspect the reported mesh near `open_at`; adjust geometry or rule threshold. |
| `E_MESH_EMPTY` | Script produced no exportable mesh part. | Add a `part "name" = ...` statement. |
| `E_WATERTIGHT` | Strict topology gate: a selected part has open / non-manifold edges, before any output file is written. | Close boundary holes near `open_at`, ensure cutters pass fully through the target, or pass `--no-strict`. |
| `E_SET_UNKNOWN` | `--set name=value` has no matching top-level `let` binding. | Add `let name = <default>` at top level of the script. |
| `E_SET_FORMAT` | Override string malformed, or variable name not an identifier. | Use `--set width=2.5` or `--set radius=0.04` form. |
| `E_OUT_EXT` | PNG passed to `--out` (mesh output). | Use `--render <path.png>` for PNG previews. |
| `E_WRITE` | Model file could not be written. | Use a writable path ending in `.glb`, `.obj`, `.stl` or `.ply`. |
| `E_RENDER` | PNG preview could not be rendered/written. | Use a writable `.png` path and a supported `--view`. |
| `E_INSPECT` | Input model could not be read or contains no mesh parts. | Pass a readable `.glb`, `.obj`, `.stl` or `.ply` mesh file. |
| `E_READ` | Script or model input file could not be read. | Pass an existing script/model path. |
| `E_USAGE` | CLI usage error: unknown subcommand/flag, missing flag value, invalid `--size`/`--view`/`--format`/`--set`/`--until-stage`, unknown spec topic, missing positional file, too many positionals, `convert` without `-o`, `--preview` without `--render`. | See `docs/cli.md`; invalid flags fail explicitly instead of being silently ignored. |
| `E_GUI_NOT_FOUND` | GUI binary not found in `--gui-exe`, `build/bin/vbuilder-gui[.exe]`, or `build/gui/vbuilder[.exe]`. | Build with `scripts/build.ps1 -WithGui` or pass `--gui-exe` with an absolute path. |

## 10. Report and JSON schemas

### 10.1 `vbuilder.report/1` (eval / trace / inspect / convert)

Success fields:

| Field | Type | Notes |
|---|---|---|
| `schema` | string | `"vbuilder.report/1"`. |
| `ok` | bool | `true` on success. |
| `elapsed_ms` | number | Total elapsed milliseconds. |
| `unit` | string | Script unit name. |
| `unit_scale` | number | Export position multiplier (after `--export-scale` override). |
| `scene_mode` | bool | Whether all `part` parts were selected. |
| `strict` | bool | Strict topology gate enabled. |
| `scene_parts` | number | Number of named parts in the script. |
| `timings` | object | `{eval_ms, export_ms, render_ms}`. |
| `parts` | object | Keyed by part name; per-part diagnostics below. |
| `warnings` | array | `{code, part, message, hint}`. |
| `log` | array | Script observation strings (excluding trace/check records). |
| `written` | array | Written file path strings. |
| `render` | object / null | `{path, width, height, view}` or null. |
| `stages` | array | Present when trace is enabled; see `docs/cli.md` for stage fields. |

Per-part object fields:

| Field | Type | Notes |
|---|---|---|
| `name` | string | Part name. |
| `faces` | int | Triangle face count. |
| `verts` | int | Raw vertex count. |
| `tris` | int | Triangle count. |
| `watertight` | bool | Closed manifold. |
| `volume` | number | Absolute volume (script units³). |
| `area` | number | Surface area (script units²). |
| `bbox_min` | [number, number, number] | Minimum bbox corner. |
| `bbox_max` | [number, number, number] | Maximum bbox corner. |
| `material` | string | Material preset / name. |
| `components` | int | Disconnected bodies. |
| `genus` | int | Genus (closed manifolds). |
| `boundary_edges` | int | Boundary edge count. |
| `non_manifold_edges` | int | Non-manifold edge count. |
| `open_at` | [number, number, number] | Present only when not watertight; midpoint of a boundary/non-manifold edge. |
| `mesh_hash` | string | Deterministic geometry hash (see language-design §6). |

`--full` adds: `weld_verts`, `edges`, `inconsistent_edges`, `boundary_loops`, `euler`,
`degenerate`, `signed_volume`.

Inspect variant adds top-level `inspected` (path), `all_watertight` (bool), `total_faces`,
`total_verts`, and sets `render: null`. Convert variant reports `unit`, `unit_scale`, `written`,
`render`, `warnings`.

Error object:

```json
{
  "schema": "vbuilder.report/1",
  "ok": false,
  "error": { "code": "E_VALUE", "message": "...", "line": 3, "column": 5, "hint": "..." },
  "warnings": [],
  "written": [],
  "elapsed_ms": 0
}
```

`line` / `column` are 0 for non-source-line engine gates.

### 10.2 `vbuilder.verify/1`

| Field | Type | Notes |
|---|---|---|
| `schema` | string | `"vbuilder.verify/1"`. |
| `ok` | bool | `true` only if every built-in check and script `check` passes. |
| `elapsed_ms` | number | Total elapsed milliseconds. |
| `unit` | string | Script unit name. |
| `mesh_hash` | string | Deterministic hash of the combined target mesh. |
| `parts` | object | Per-part diagnostics: `mesh_hash`, `watertight`, `volume`, `tris`, `boundary_edges` (plus the shared part fields above). |
| `stages` | array | Compact `{seq, pipeline, stage, op, v, t, watertight, mesh_hash}` summaries. |
| `checks` | array | `{name, part, ok, expected, actual}`. Built-in checks carry the part name; script assertions carry the target or `"script"`. `expected`/`actual` are strings. |
| `warnings` | array | `{code, part, message, hint}`. |
| `error` | object | Optional `{code, message, line, column, hint}` when the script itself failed to execute. |

### 10.3 `vbuilder.spec/1`

Top-level fields: `schema`, `language`, `language_version`, `extension`, `version`, `topic` plus
topic-specific arrays. Run `vbuilder spec --json` as the machine source of truth for inner
keys; this document summarizes the same surface.

## 11. Source of truth

`docs/spec.md` documents the language; `vbuilder spec` summarizes it. When grammar, primitives,
operators, flags or JSON fields change, update this file and the CLI/Script implementation in
the same change, then run spec-sync and examples tests.
