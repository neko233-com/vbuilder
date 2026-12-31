# PolyHoles — planar faces with holes

`src/PolyHoles.wang` is a pure-Wang module for planar polygon faces made of one
outer loop and zero or more inner hole loops. It validates the loops, reports
signed areas separately, repairs orientation on request, and deterministically
triangulates the face into a `Core.Mesh`.

It depends only on `Core.wang` and `EditJson.wang`. It does not touch the
editor, GUI, scene documents or existing polygon operators.

## Representation

```wang
import "PolyHoles.wang" as Holes;

const f = Holes.make(outer_points, hole_loops);                 // zero normal: derive from outer
const f2 = Holes.make_with_normal(outer_points, hole_loops, n); // n fixes the front side
```

- `Face` stores `outer: List<core.V3>`, `holes: List<List<core.V3>>` and
  `normal: core.V3`. `make` / `make_with_normal` copy the point lists.
- A zero `normal` means "derive the front side from the outer loop's
  right-hand Newell normal". A non-zero `normal` is normalized and fixes the
  front side, so orientation can be tested against it.
- Loops are cyclic; the closing edge from the last point back to the first is
  implicit. If the last point repeats the first point (within tolerance) it is
  accepted as an explicit closure and stripped during validation.
- A loop needs at least 3 distinct vertices. All loops must be planar, simple
  and non-degenerate. Collinear redundant boundary vertices are allowed.

## Validation and report

```wang
const rep = Holes.check(face, false); // strict: wrong orientation is an error
const fixed = Holes.check(face, true); // auto-reverse wrong outer / hole loops
```

`Report` fields:

| Field | Meaning |
| --- | --- |
| `ok`, `code`, `error` | Result and first error (code is `""` when ok). |
| `outer_ccw`, `holes_cw` | Whether the **input** loops already have the required orientation relative to the face normal. |
| `orientation_ok` | `outer_ccw && all holes_cw` for the input. |
| `reversed_outer`, `reversed_holes` | Whether/what the normalizer reversed to build `face`. |
| `face` | Owned, closure-stripped, orientation-normalized face (outer CCW, holes CW). |
| `areas` | `Areas` computed on the normalized `face`. |

`check` validates in this order:

1. Structure and limits, finite coordinates, zero-length edges, repeated
   vertices. Malformed or degenerate input returns a code such as
   `malformed`, `degenerate`, or `self_intersection`.
2. Face normal (explicit or outer Newell). A loop with zero area is
   `degenerate`.
3. Coplanarity of all outer and hole points against the plane through the
   first outer point and face normal (`coplanar`).
4. Simplicity and non-zero signed area of each loop
   (`self_intersection`, `degenerate`). Adjacent collinear continuation is
   allowed; doubling back, repeated vertices, crossing or touching edges are
   rejected.
5. Orientation. Strict `check` returns `orientation` if the outer loop is CW
   or any hole is CCW relative to the face normal. With `fix_orientation=true`
   the loops are reversed and reported instead.
6. Containment: every hole vertex must be strictly inside the outer loop and
   no hole edge may cross or touch the outer boundary (`containment`). Holes
   must not cross or touch each other (`hole_crossing`) and must not be nested
   inside one another (`hole_nested`).
7. Net signed area must be positive (`area`).

The orientation convention is: looking along `-normal`, the outer loop is
counter-clockwise and each hole is clockwise, so the face interior is always on
the left of every directed boundary edge.

### Areas

`Report.areas` is an `Areas` object, all signed values measured in the plane
basis whose `u x v = normal`:

- `normal`: unit face normal used for projection.
- `outer_signed`, `outer_area`: signed and absolute outer loop area.
- `holes_signed`, `holes_area`: per-hole signed and absolute area arrays.
- `holes_total`: sum of absolute hole areas.
- `net_signed`: `outer_signed + sum(holes_signed)`.
- `net_area`: `abs(net_signed)`.

On a valid normalized face `outer_signed > 0`, every `holes_signed[i] < 0`
and `net_signed = outer_area - holes_total > 0`.

Low-level helpers are also public:

```wang
pub fn newell(pts: List<core.V3>) -> core.V3
pub fn signed_area(pts: List<core.V3>, normal: core.V3) -> float64
```

## Triangulation

```wang
const tr = Holes.triangulate(face, "plate", true);
if (tr.ok) {
    const m = tr.mesh; // Core.Mesh, name = "plate"
}
```

With `fix_orientation=false` the face must pass strict validation; with `true`
wrong loop orientation is corrected first and reported in `tr.report`.
`Result` contains `ok`, `code`, `error`, `report` and `mesh`.

Algorithm:

1. Validate and normalize `face` (outer CCW, holes CW).
2. Project loops onto a right-handed 2D basis of the face plane.
3. Bridge each hole into the current outer ring in input order. For every
   pair of hole vertex and ring vertex the bridge segment must stay inside the
   face region: it may not cross or touch any ring/hole edge except clean
   shared endpoints, its midpoint must be strictly inside the outer loop and
   outside all holes. The shortest valid bridge wins; ties keep the first in
   deterministic `(hole vertex, ring vertex)` order. The hole loop is spliced
   at the chosen ring vertex, duplicating the bridge endpoints.
4. Ear-clip the bridged ring deterministically (first valid ear in ring
   order), checking convexity, no other vertex in the ear, and no diagonal
   crossing an existing ring edge.
5. Verify the triangle count `N + 2*H - 2` (`N` loop vertices, `H` holes),
   positive oriented area for every triangle, and total area equal to
   `report.areas.net_signed` before filling the mesh.

Output properties:

- Vertices are the normalized loop points (one shared mesh vertex per input
  point, in outer-then-hole order), so adjacent triangles and hole boundaries
  share indices.
- Every triangle normal follows the face normal; the sum of triangle areas is
  the net face area.
- On a flat face the mesh has boundary edges equal to the sum of loop edge
  counts, zero non-manifold edges, and zero degenerate triangles. It is an
  open surface with the outer and hole boundary loops (not a closed solid).
- Same input and flags produce identical vertex and index order.

Triangulation errors use `code = "triangulation"` only if the internal bridge,
ear clipping or area verification fails; a valid validated face should not hit
them.

## JSON input

`Holes.parse(doc)` uses `EditJson` strict helpers and returns `Parsed`
(`ok`, `code`, `error`, `face`). It parses structure only; call `check` for
geometry validation.

```json
{
  "outer": [[0,0,0],[4,0,0],[4,4,0],[0,4,0]],
  "holes": [
    [[1,1,0],[1,2,0],[2,2,0],[2,1,0]]
  ],
  "normal": [0,0,1]
}
```

- Allowed top-level keys: `outer` (required), `holes` (optional array),
  `normal` (optional `[x,y,z]`; omitted/zero means derive).
- Each loop may be a plain array of `[x,y,z]` points, or an object
  `{"points":[...],"closed":true}`. `closed:false` is rejected with
  `code="closure"`. Unknown fields, wrong types, wrong point arity, non-number
  or non-finite coordinates are rejected with `code="malformed"`.
- Fewer than 3 points in a loop returns `code="degenerate"` from `parse`.
- Explicitly repeating the first point at the end is accepted by validation and
  stripped.

## Limits and non-goals

- Planar simple loops only: one outer loop, any number of disjoint holes.
  Non-planar faces, self-intersecting loops, holes outside/crossing/touching
  the outer loop, crossing holes and nested holes are rejected, not repaired.
  Only orientation is auto-fixed, and only when `fix_orientation=true`.
- Limits: `max_loop_points() = 2048` per loop, `max_holes() = 128`,
  `max_total_points() = 8192` across the face.
- Tolerances are scale-aware from the bounding-box diagonal `L`:
  - geometry / vertex equality: `max(1e-9, L * 1e-9)`
  - 2D orientation / collinearity: `max(1e-14, L^2 * 1e-12)`
  - coplanarity: `max(1e-7, L * 1e-6)`
  - zero / net area: `max(1e-12, L^2 * 1e-12)`
- Validation is quadratic in loop edge counts; bridging checks all vertex
  pairs against the current ring and holes, and ear clipping is quadratic in
  the bridged ring size. Intended for moderate planar faces, not huge
  tessellations. There is no constrained Delaunay refinement, quality
  optimization, UV generation, or 3D intersection handling.
- Original 3D coordinates are preserved in the output mesh. Points within the
  coplanarity tolerance may have tiny normal deviation; exactly planar inputs
  produce triangle normals aligned with the face normal within floating-point
  error.

## CLI usage (`geometry holes`)

```powershell
vbuilder-cli geometry holes build/face.json [--fix] [--json]
```

The `.json` file is parsed with `Holes.parse` and triangulated with
`Holes.triangulate(face, "holes", fix)`. Without `--fix`, wrong loop orientation
is rejected with `code:"E_INPUT"` and `detail:"orientation"`; with `--fix` the
report records `reversed_outer` / `reversed_holes`. Success returns
`schema:"vbuilder.geometry/1"`, `operation:"holes"`, `fix`, `report`,
`areas`, `face` counts, `vertices`, `triangles` (count), `triangle_indices`
(`[a,b,c]` rows) and `mesh` diagnostics. Malformed JSON, unsupported fields,
closures, degenerate/self-intersecting/non-coplanar loops, containment or hole
nesting errors return `ok:false` with `code:"E_INPUT"`, `message` from the
module and `detail` holding the module error code; bad CLI arguments return
`E_USAGE`.
