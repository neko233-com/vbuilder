# Manual retopology draft (D06)

`src/RetopoDraft.wang` is a standalone pure-Wang workflow for drawing low-poly
topology over a high-resolution reference mesh. It does not require a viewport
and does not modify the reference surface. Points snap to the reference through
a BVH with configurable offset and penetration limits, edges connect snapped
point IDs, and triangles/quads can only be closed from ordered existing
boundary edge loops. A finished draft emits a normal `core.Mesh` or a
deterministic JSON document that can be reopened later.

Coordinates and distances are the project's Z-up model units (same as the
reference mesh). IDs are assigned in insertion order and are preserved when the
draft is saved and reopened. Each snapped point also stores high-to-low
correspondence metadata (reference face/vertices, barycentric weights, surface
frame, signed distance and limit flags). That metadata is persisted in draft
JSON and embedded in snapshots written by `geometry retopo -o`.

## Workflow

```wang
import "RetopoDraft.wang" as retopo;

let d = retopo.create();
d.configure(Json.Parse(r#"{"max_deviation":0.05,"offset":0.0,"inside_tolerance":0.01,"outside_tolerance":0.05,"symmetry_axis":"x","symmetry_origin":0.0,"symmetry_tolerance":0.05,"uv_axis":"z","uv_scale":1.0}"#));

// Snap points: closest point or ray (offset/inside/outside may be overridden per call).
let a = d.add_point(ref, Json.Parse(r#"{"point":[-0.5,-0.5,1.0],"offset":-0.2}"#));
let b = d.add_point(ref, Json.Parse(r#"{"mode":"ray","origin":[0.5,-0.5,5],"direction":[0,0,-1]}"#));
// ... add remaining points ...
d.add_edge(a.id, b.id);
// ... add the rest of the loop ...
d.add_face(Json.Parse(r#"[0,1,2,3]"#));

let out = d.build_mesh(ref);
if (out.error != "") { /* reject */ }
let mesh = out.mesh;

let saved = d.save();
let loaded = retopo.reopen(saved);
```

## API

All draft mutations are methods on `Draft` so the single-owner checker stays
clean. Helper functions and result classes are exported from the module.

| Symbol | Result | Description |
|---|---|---|
| `create()` | `Draft` | New empty draft with default options and fresh indexes. |
| `d.configure(op)` | error string | Validate and atomically update options. Unknown fields and invalid values reject the whole update. |
| `d.add_point(ref, op)` | `PointResult` | Snap one point to `ref`, clamp it to the allowed band, append it and record correspondence. On error `id == -1` and the draft is unchanged. |
| `d.add_edge(a, b)` | error string | Connect two existing point IDs with an undirected edge. |
| `d.add_face(loop)` | error string | Add a triangle or quad from a JSON loop such as `[0,1,2,3]`. |
| `d.validate()` | error string | Rebuild/check all options, points, edges, faces, geometry constraints and correspondence invariants without mutating the draft. |
| `d.build_mesh(ref)` | `EmitResult` | Emit `mesh` with consistent outward winding and optional UVs; verify reference fingerprint when a reference is supplied. `error` is empty on success. |
| `d.save()` | JSON string | Serialize `vbuilder.retopo-draft/1`; returns `""` if the draft is invalid. |
| `reopen(text)` | `LoadResult` | Parse and fully validate JSON including reference/correspondence metadata; on failure returns an empty draft and a nonempty `error`. |
| `d.options_json()` | json | Canonical option object used by draft JSON and CLI reports. |
| `d.reference_json()` | json | Reference identity `{used,name,vertices,triangles,sha256}`. |
| `d.correspondence_rows_json()` | json array | Per-point correspondence rows in point-ID order. |
| `d.correspondence_info()` | json | `vbuilder.retopo-correspondence/1` summary with reference, symmetry/limit stats and points. |
| `d.correspondence_sha256()` | string | SHA-256 of the canonical stringified `correspondence_info()`. |
| `snapshot_correspondence(text)` | `SnapshotCorrespondence` | Extract and verify the `#@retopo1` record embedded in a `.vbuilder` snapshot. |

Result fields:

- `PointResult`: `id`, `point`, `normal`, `deviation`, `error`, plus
  `face`, `signed_distance`, `symmetry_projected`, `clamped`,
  `penetration_clamped`, `outside_clamped`.
  `deviation` is the closest-point distance from the requested point to the
  reference (zero for ray hits). `normal` is the final nearest reference face
  normal. `signed_distance` is positive outside and negative inside that face.
- `EmitResult`: `mesh`, `error`, `correspondence` (same object as
  `correspondence_info()`) and `correspondence_sha256`.
- `LoadResult`: `draft`, `error`.
- `SnapshotCorrespondence`: `found`, `sha256`, `data`, `error`.
- `Draft`: public fields `points`, `edges`, `faces`, `face_sizes`,
  `correspondences` and the options below. `edges` is flat `[a,b,...]`;
  `faces` is flat loops and `face_sizes` stores 3 or 4 per face.

## Options

`configure` accepts any subset of these keys; values are applied only after all
present keys validate.

| Key | Default | Meaning |
|---|---|---|
| `max_deviation` | `0.01` | Maximum allowed closest-point distance from a requested point to the reference, and deviation budget (with `|offset|`) for post-snap checks. Nonnegative. |
| `offset` | `0.0` | Default signed offset added along the snapped reference face normal. Positive is outside, negative is inside. A per-point `offset` overrides it. |
| `merge_epsilon` | `1e-6` | Reject a new point within this distance of an existing point; also the minimum crossing-check tolerance. Nonnegative. |
| `symmetry_axis` | `""` | Empty, or `"x"`, `"y"`, `"z"`. Enables symmetry-plane clipping/projection. |
| `symmetry_origin` | `0.0` | Coordinate of the symmetry plane along the chosen axis. |
| `symmetry_tolerance` | `0.0` | Points within this distance of the symmetry plane are projected exactly onto it. Points farther away are unchanged. |
| `uv_axis` | `""` | Empty means no UV layer. Otherwise planar UV projection along `x`, `y` or `z`. |
| `uv_scale` | `1.0` | Positive multiplier for planar UVs. |
| `ray_limit` | `1e9` | Default maximum positive ray distance; a ray request may override it with `limit`. |
| `inside_tolerance` | `0.0` | Maximum penetration depth below the reference surface. Negative offsets and symmetry movement that would go deeper are clamped to `-inside_tolerance`; `0` means never cross the reference surface. Nonnegative. |
| `outside_tolerance` | `1e9` | Maximum outward distance above the reference surface. Larger offsets/projections are clamped to `+outside_tolerance`. Nonnegative. The large default preserves ordinary positive offsets. |

Planar UV formulas (`scale = uv_scale`):

| `uv_axis` | `u` | `v` |
|---|---|---|
| `x` | `y * scale` | `z * scale` |
| `y` | `z * scale` | `x * scale` |
| `z` | `x * scale` | `y * scale` |

## Point snapping and penetration limits

`add_point(ref, op)` accepts these request fields:

- Closest mode (default, `"mode":"closest"`): `point:[x,y,z]`. Finds the
  nearest point on any reference triangle using the BVH and `bvh.Projection`
  (including exact oblique-edge/corner projection). Reject if distance exceeds
  `max_deviation`.
- Ray mode (`"mode":"ray"`): `origin:[x,y,z]`, `direction:[x,y,z]` (normalized
  internally; zero direction rejects), optional `limit` (positive, overrides
  `ray_limit`). Uses BVH slab traversal and double-sided Moller-Trumbore triangle
  tests; nearest positive hit wins (ties prefer lower face ID). Missing surface
  rejects.
- Optional per-call overrides: `offset` (signed), `inside_tolerance` and
  `outside_tolerance` (nonnegative). They do not mutate draft options.

Snapping and constraint order:

1. Snap to the reference face and compute the final offset. The requested
   offset is first clamped to `[-inside_tolerance, +outside_tolerance]` so a
   large negative offset cannot tunnel through a closed reference and emerge on
   the far side. Clamping sets `penetration_clamped` or `outside_clamped`.
2. Add the clamped offset along the reference normal to form the candidate
   point.
3. If `symmetry_axis` is configured and the candidate axis coordinate is within
   `symmetry_tolerance`, project it exactly to `symmetry_origin`.
4. If the point was offset or symmetry-projected, verify it is still within
   `|offset| + max_deviation` of the reference surface; otherwise reject with
   `snapped point deviates from the reference surface`.
5. Compute nearest-surface signed distance (positive outside, negative inside).
   If it exceeds the allowed band, clamp along the nearest reference normal to
   `-inside_tolerance` / `+outside_tolerance`. Re-apply the symmetry plane
   after clamping and repeat up to six times. If both constraints cannot be
   satisfied together, reject instead of crossing the reference.
6. Reject duplicate final positions within `merge_epsilon`, including
   collisions created by symmetry projection. All failures leave the draft
   unchanged.

The reference BVH is built inside each `add_point` call. There is no persistent
reference cache on the draft; instead reference identity
(`reference_recorded/name/vertices/triangles/sha256`) is stored once with the
first successful point.

## High-low correspondence metadata

The first successful snap in a draft records the reference identity using
`MeshSnapshot.encode(ref, 1)` SHA-256 plus name/vertex/triangle counts. Later
`add_point` calls from the same draft reject a reference with a different name
or counts; `build_mesh(ref)` verifies the full hash whenever a nonempty
reference is supplied (an empty reference still uses the centroid winding
fallback).

Every point gets one correspondence row aligned by point ID:

| Field | Meaning |
|---|---|
| `id` | Low-poly point ID (array index). |
| `mode` | `closest` or `ray`. |
| `face`, `vertices` | High-res reference face ID and its three vertex IDs. |
| `barycentric` | `[wa,wb,wc]` projection weights on the reference triangle. |
| `position`, `normal` | Closest reference surface point and face normal. |
| `deviation` | Requested-to-surface distance for closest mode (zero for rays). |
| `offset` | Requested signed offset (before clamping). |
| `signed_distance` | Final low-point height relative to the nearest reference surface (negative = inside/penetration). |
| `inside_tolerance`, `outside_tolerance` | Effective band limits for this point (draft options or per-call overrides), used by `validate`/`reopen`. |
| `symmetry_projected` | True when this point was projected onto the symmetry plane. |
| `penetration_clamped`, `outside_clamped` | True when the point hit the respective tolerance band. |

`correspondence_info()` wraps these rows in
`schema:"vbuilder.retopo-correspondence/1"` with `reference`, `count`,
`symmetry:{axis,origin,tolerance,projected}`,
`limits:{inside_tolerance,outside_tolerance,penetration_clamped,outside_clamped,clamped,max_penetration,max_outside}`
and `points`. Numeric correspondence values are normalized to stable decimal
precision so save/reopen round trips remain byte-stable.

## Edges and faces

- `add_edge(a,b)` requires two distinct existing point IDs. It rejects
  duplicate undirected edges, zero-length edges, and edges whose non-adjacent
  segments come within `max(merge_epsilon, 1e-9)` of each other (self-crossing
  or touching without a shared endpoint).
- `add_face(loop)` accepts only arrays of 3 or 4 distinct point IDs. Every
  consecutive pair, including the closing pair, must already be a draft edge.
  An edge may be incident to at most two faces, so a new face can only close a
  boundary edge loop. On a shared edge the new loop must traverse the edge in
  the opposite direction to the existing face; same-direction traversal is a
  winding conflict. Duplicate faces are rejected by sorted vertex signature.
- Face geometry rejects repeated vertices, zero-length edges, collinear or
  zero-area triangles, self-crossing/touching quads (tested in the best-fit
  plane and by 3D segment distance for zero-area symmetric bowties), and quads
  for which neither diagonal yields two same-orientation nondegenerate triangles.

## Mesh emission

`build_mesh(ref)` copies all draft points to the output mesh (wire points stay
as unused vertices, preserving point IDs) and triangulates each face:

- Triangles keep their loop order.
- Quads choose the shorter valid diagonal that places both triangles on the
  positive side of the quad's Newell normal.

Faces sharing an edge are already consistently wound; they are grouped into
connected winding components. Each component is oriented by area-weighted dot
product with the closest reference face normal. If the reference has no usable
triangles or the component vote is zero, a deterministic centroid fallback is
used. If `uv_axis` is set, every emitted triangle gets corner UVs from the
planar projection formulas above in final mesh corner order. Otherwise
`has_uv` stays false. Material fields are copied when the reference has
triangles; the output mesh name is `retopo`.

The result also carries `correspondence` and `correspondence_sha256`. The module
does not automatically unwrap, transfer weights/materials/attributes from the
high-res mesh, subdivide, weld new points into the reference, or check global
self-intersection between separate faces/components.

## JSON interchange

`save()` emits a compact `Json.Stringify` document:

```json
{
  "schema": "vbuilder.retopo-draft/1",
  "options": {
    "max_deviation": 0.05,
    "offset": 0.0,
    "merge_epsilon": 0.000001,
    "symmetry_axis": "x",
    "symmetry_origin": 0.0,
    "symmetry_tolerance": 0.05,
    "uv_axis": "z",
    "uv_scale": 1.0,
    "ray_limit": 1000000000.0,
    "inside_tolerance": 0.04,
    "outside_tolerance": 0.08
  },
  "reference": {
    "used": true,
    "name": "body",
    "vertices": 8,
    "triangles": 12,
    "sha256": "c0f3f375..."
  },
  "points": [[0.0, -0.4, 0.96], [0.4, -0.4, 1.0], [0.4, 0.4, 1.0], [0.0, 0.4, 1.08]],
  "edges": [[0, 1], [1, 2], [2, 3], [3, 0]],
  "faces": [[0, 1, 2, 3]],
  "correspondence": [
    {
      "id": 0, "mode": "closest", "face": 2, "vertices": [4, 5, 6],
      "barycentric": [0.5, 0.2, 0.3],
      "position": [0.0, -0.4, 1.0], "normal": [0.0, 0.0, 1.0],
      "deviation": 0.0, "offset": -1.0, "signed_distance": -0.04,
      "inside_tolerance": 0.04, "outside_tolerance": 0.08,
      "symmetry_projected": true, "penetration_clamped": true, "outside_clamped": false
    }
  ]
}
```

`reopen(text)` checks JSON syntax with `JsonGuard.valid` before parsing,
requires the exact schema string, rejects unknown fields at the root/options/
reference/correspondence rows, requires finite bounded points, rebuilds
edge/face indexes, validates reference metadata and correspondence rows
(alignment, IDs, mode, vertex IDs, barycentric sum, finite surface frame,
tolerance band) and runs the same duplicate/crossing/boundary/winding/geometry
validation as live edits. Edges and faces are replayed through `add_edge` and
`add_face`, so a damaged payload cannot restore an invalid draft. Legacy
documents without `reference`/`correspondence` still reopen for compatibility.
Reopening preserves options, point IDs and correspondence; unmodified save is
byte-stable.

## Limits and practical boundaries

| Limit | Value |
|---|---|
| Points per draft | 20,000 |
| Edges per draft | 40,000 |
| Faces per draft | 40,000 |
| JSON text size | 64,000,000 characters |
| Face arity | 3 or 4 only |
| Coordinates | finite, abs <= 1e12 (configured numbers use JSON guard abs <= 1e9) |

- Duplicate-point, edge-crossing and validation scans are quadratic in the
  number of points/edges they check; there is no spatial index for draft
  primitives. These caps target manual low-poly retopology, not dense automatic
  remeshing.
- One reference mesh is used per draft. Overlapping reference layers and
  ambiguous nearest triangles resolve deterministically by distance and lower
  face ID, without rejecting ambiguity.
- Symmetry is plane clipping/projection plus recorded projection flags; it does
  not mirror/copy points or faces to the other side or remap left/right topology.
- Signed distance is local to the nearest reference face normal (same sign
  convention as `Bvh.signed_dist`). `inside_tolerance`/`outside_tolerance`
  clamp the local band; they are not a continuous collision or global
  self-intersection solve.
- `max_deviation` is measured from the requested point to the surface snap;
  symmetry clipping may move a point within `symmetry_tolerance` and is then
  subject to the deviation, symmetry and penetration checks above.
- `build_mesh` validates before emission; an empty draft or a draft with no
  faces returns an error instead of an empty mesh. A nonempty reference that
  does not match the stored correspondence fingerprint is rejected.
- This module is a library-style workflow; CLI integration is
  `geometry retopo DRAFT.json`, which reopens a saved draft, optionally builds
  its mesh against a reference scene part, reports options/correspondence/mesh
  stats and can publish a new `.vbuilder` snapshot part with the correspondence
  record embedded.

## CLI usage (`geometry retopo`)

```powershell
vbuilder-cli geometry retopo build/draft.json --reference build/actor.vbuilder --part body -o build/retopo.vbuilder --json
vbuilder-cli geometry retopo build/draft.json --offset 0 --inside-tolerance 0.04 --outside-tolerance 0.08 --symmetry-axis x --symmetry-origin 0 --symmetry-tolerance 0.05 --json
```

`DRAFT.json` must be a `.json` `vbuilder.retopo-draft/1` document produced by
`save()`; the command validates it with `reopen()` then emits the mesh with
`build_mesh(ref)`. `--reference` is optional and must be a `.vbuilder` file:
a single-part scene is selected automatically, while a multi-part scene
requires `--part NAME`. Omitting the reference uses the deterministic centroid
orientation fallback. `-o NEW.vbuilder` must name a new file; the command writes
a single `retopo` part backed by an embedded `mesh_snapshot`, verifies the
replay hash, verifies the embedded correspondence digest, and writes a
`#@retopo1 <sha256> <hex-json>` comment. `RetopoDraft.snapshot_correspondence`
extracts and verifies that record from a snapshot.

Optional CLI option flags override validated draft options before build:
`--offset N` (signed), `--inside-tolerance N`, `--outside-tolerance N`
(nonnegative), `--symmetry-axis x|y|z|none`, `--symmetry-origin N`,
`--symmetry-tolerance N` (nonnegative). Invalid/duplicate/missing values return
`E_USAGE`; overrides that make stored correspondence violate the requested
band return `E_INPUT`.

Output fields are `points`, `edges`, `faces`, `vertices`, `triangles`,
`unit`, `reference` (`used`, `path`, `part`, `vertices`, `triangles`,
`unit` when used), `options` (effective canonical options), `correspondence`
(`vbuilder.retopo-correspondence/1` object with `count`, `reference`,
`symmetry`, `limits`, `points`), `correspondence_sha256`, `symmetry`
(alias of `correspondence.symmetry`), `penetration` (alias of
`correspondence.limits`), `mesh` diagnostics and optional `output`. Invalid
args return `E_USAGE`; damaged drafts/references or reference hash mismatch
return `E_INPUT` (missing reference file returns its scene read error);
existing output returns `E_EXISTS`; publish failures return `E_WRITE`.

## Tests

`tests/retopo_draft.test.wang` covers closest/ray snapping, max deviation,
per-point and configured offsets, duplicate rejection, edge/quad/triangle
creation, boundary-loop and winding checks, UVs, outward mesh validity via
`Diagnostics`, symmetry projection, option atomicity, crossing/self-crossing
and degenerate face rejection, and JSON save/reopen plus damaged payload
rejection.

`tests/retopo_chain.test.wang` adds end-to-end coverage of high-res sphere
snapping with symmetry, penetration/outside clamping (including huge negative
offset tunneling prevention), per-call tolerance overrides, quad validation,
correspondence persistence across save/reopen/build, reference fingerprint
mismatch, CLI option flags, verified snapshot replay plus `#@retopo1`
extraction, and malformed draft/reference/flag errors.

```powershell
& .\build\wang-toolchain\release\wang.exe check src\RetopoDraft.wang
& .\build\wang-toolchain\release\wang.exe check tests\retopo_draft.test.wang
& .\build\wang-toolchain\release\wang.exe test tests\retopo_draft.test.wang --native
& .\build\wang-toolchain\release\wang.exe test tests\retopo_chain.test.wang --native
```
