# Cloth triangle-triangle continuous self-collision (`vbuilder.cloth-tri-ccd/1`)

`src/ClothTriCCD.wang` closes the triangle-vs-triangle continuous contact gap alongside the
point-capsule CCD in `src/SecondarySolve.wang`. It answers: *given two linearly morphing
triangle meshes over one substep (or two cloth frames), when is the earliest continuous
triangle-triangle contact, and how do we separate the involved vertices?*

Units are metres / seconds / Z up. The standalone `cloth-tri-ccd` command and the
desktop and CLI secondary motion solver use the same CPU contact calculation.

## Indexed garments

[`cloth.bake`](agent.md#mesh-cloth) couples a finite-radius shell to the XPBD solver. The GPU screens padded swept bounds. The CPU checks vertex-face and edge-edge distances, including grazing features with slowly converging time steps. A second pass measures unresolved contact on the linear segment between output samples. The standalone zero-thickness command below remains independent.

## Animated cloth

With `self_contact` enabled, `anim dynamics` triangulates the simulated cape,
skirt or scarf guides. The two scarf panels share one collision mesh. Each
substep sweeps from the saved start positions to the positions after XPBD
projection. Faces sharing a vertex are skipped. Inverse masses determine
how much each face moves. Pins follow their animated goals throughout.
After up to four corrections the solver projects the links and body constraints
again and checks the corrected sweep. A sweep tests at most two million pairs.

`stats.triangle_ccd` reports `faces`, `steps`, `corrections`, `unresolved_steps`
and the last `error`. A step with a residual hit or solver error counts as
unresolved. Motion highlights the clearance readout in amber in this case.
Hover for the correction count and the unresolved count marked with `!`.
These measurements cover the simulated guide triangles. Inspect the final
skinned mesh separately for contact at seams, decorative trim and loop blends.

## Skinned garment pass

In Secondary motion select a cloth style and turn on **Surface CCD**. The CLI equivalent is

```powershell
& $cli anim dynamics --cloth cape --surface-ccd --motion walk -o build/cape.vproject --json
```

The recipe stores `surface_ccd` (boolean, default false). After guide simulation and loop blending,
the pass skins both layers and the closed rim of every fabric panel. `self_contact` includes
cross-panel tests for the scarf. `body` tests all original skinned parts including any clothing
already in the input. Body contact at rest assumes outward-facing triangles.
The generated scarf tails and cape use gentler curvature between guide rows.
With body contact on, generated scarf wraps and cape yokes widen around long hair detected
behind the collar in parts named with `hair`. The original actor stays unchanged. Panel joints
use both grid tangents to follow twist and keep the two layers apart.
The new fixed collar, shoulder straps, belt, piping, hair and ornaments are excluded.
The first sample checks the initial pose. Each subsequent sample checks linear motion between
skinned key positions, including the final interval of a loop. Rotation arcs between keys can
differ from these linear paths.

Each correction uses signed skin weights and inverse masses to distribute face displacement.
The solver compensates for parent translations in local space. The pinned row stays fixed.
Each of four passes can move a control by up to 6 mm with a 0.5 mm separation target.
The solver keeps the fewest intersecting pairs, preferring earlier passes in ties. A loop's final
key always matches its first key. The desktop and CLI save ordinary joint tracks in the project
or GLB. Residuals are warnings. A pair overflow or oversized body stops the bake.

In `stats.surface_ccd`, `enabled`, `faces` and `body_faces` describe coverage. `samples` counts
the initial pose and intervals. `initial_hits` and `residual_hits` sum face pairs before and after
each sample's correction. The desktop shows `adjusted_samples` and `!unresolved_samples`.
For the first residual, `first_frame` is the ending frame, `time` the fraction of that interval,
`face` the panel-local triangle and `other_face` the other triangle. `contact` is `self` or
`body`, whose indices concatenate source parts in order. No hit leaves indices and time at −1.
`pairs_tested` includes retries and final verification. `broadphase`, `cpu_rows`,
`fallback_reason` and `error` distinguish GPU screening, CPU work and failures.
Limits are 200,000 source body faces and vertices, and two million swept pairs per query.

## Report schema

Detection and response both emit `vbuilder.cloth-tri-ccd/1`:

```json
{
  "schema": "vbuilder.cloth-tri-ccd/1",
  "ok": true,
  "hit": true,
  "time": 0.4999999999999999,
  "point": [0.3, 0.3, 0.0],
  "face_a": 0,
  "face_b": 0,
  "pairs_tested": 1,
  "candidates": 1,
  "error": "",
  "mode": "cross"
}
```

| Field | Meaning |
|---|---|
| `ok` | `false` on a validation or budget error; `error` then holds the reason. |
| `hit` | `true` when an actual triangle overlap was verified at a continuous time. |
| `time` | Earliest verified contact fraction in `[0,1]`, or `-1.0` when `hit` is `false`. |
| `point` | Witness point `[x,y,z]` from `SelfCollision.tri_tri`; meaningful only when `hit`. |
| `face_a`, `face_b` | Zero-based face indices, or `-1` when `hit` is `false`. In `self` mode both index the same mesh. |
| `pairs_tested` | Budgeted pairs after shared-vertex skips, summed over response passes. In BVH mode only overlapping swept boxes count. |
| `broadphase` | `cpu-direct`, `metal-compute`, `d3d11-compute`, `cpu-bvh` or `mixed` across passes. The contact calculation uses CPU float64. |
| `fallback_reason`, `cpu_rows` | Device failure reason, if any, and count of individual GPU rows retried on the CPU. |
| `candidates` | Total `TriangleSweep.candidates` roots evaluated. |
| `error` | Empty string on success; never silently swallows limit overflow. |
| `mode` | `"cross"` (two meshes A and B) or `"self"` (A against itself). |

Response adds:

| Field | Meaning |
|---|---|
| `resolved` | Number of separation passes applied. |
| `iterations` | Detection/response passes executed (includes the final verification detection). |
| `converged` | `true` only if the returned end-of-substep meshes have no remaining continuous contact. |
| `peak_depth` | Largest separation depth applied in one pass (metres). |
| `max_displacement` | Per-vertex displacement cap (metres). |
| `clamped` | `true` if any required depth exceeded `max_displacement`. |
| `vertices_a`, `vertices_b` | Corrected end-of-substep vertex arrays, present only in `evaluate` with `"resolve": true`. |

## Algorithm

1. **Validate** finite, non-degenerate meshes, `A0/A1` and `B0/B1` identical topology, and
   `limit` in `1..2000000`.
2. **Enumerate pairs** in face order for small meshes or BVH order for dense meshes. In `self` mode enumerate
   `f < h` and skip pairs sharing any vertex (manifold seams), matching `SelfCollision.scan`.
   Increment `pairs_tested` for each budgeted pair and fail with
   `"triangle-pair limit exceeded"` at `limit + 1` — never ignore the overflow.
3. **AABB-over-time culling**: each face's box is the union of its `t=0` and `t=1` boxes;
   linearity guarantees every intermediate triangle lies inside. Disjoint boxes skip the narrow phase.
4. **Candidate roots**: for the 6 moving vertices (`A` face then `B` face), call
   `TriangleSweep.candidates(pos, vel)` (vertex-face and edge-edge coplanarity roots), sort
   ascending, and check `t=0`, every root in `(0,1)`, then `t=1`.
5. **Overlap verification**: interpolate both triangles to each candidate time and call
   `SelfCollision.tri_tri` (segment-triangle plus coplanar containment/edge fallback).
   The first verified overlap in time order wins; ties keep the earliest `(f, h)` pair.
   `t=0` endpoints are reported exactly, so already-overlapping frames are not missed.
6. **Response (`resolve`, `resolve_mobility`, `resolve_options`, `resolve_self`)**:
   - Iterate at most `iterations` (`1..32`) passes. Each pass re-runs the continuous detector
     from `(A0, A1_current)` and `(B0, B1_current)` with the same pair budget.
   - Build a contact normal `n` pointing from face A toward the side B occupied *before*
     impact: oriented against relative face motion for transverse crossings, with pre-impact
     center offset and `-relative velocity` fallbacks for parallel/coplanar motion.
   - Compute the relative penetration depth from projected vertices at `t=1` relative to the
     contact witness plus `clearance` (default `0.002 m`), capped at `max_displacement`
     (default `0.25 m`).
   - Split the correction between faces by their summed mobilities `wA`, `wB`. Each vertex of
     a face moves along `±n` proportional to its own mobility (`0` = pinned, `1` = free),
     normalized by the face's maximum mobility so a fully mobile face translates the full
     share in one pass while pinned vertices never move. In `self` mode `mobility_b` defaults
     to `mobility_a`.
   - Clamp total per-vertex displacement from the original `A1`/`B1` to `max_displacement`,
     reject non-finite results, and finish with a verification detection on the returned meshes
     so `hit` always describes the output. If no vertex on either face has mobility > 0, the
     call fails with `"no mobile vertices to resolve contact"`.

## JSON bridge and CLI

`pub fn evaluate(spec: json) -> json` accepts (strict field set; unknown fields are errors):

```json
{
  "schema": "vbuilder.cloth-tri-ccd/1",
  "mode": "cross",
  "a0": {"vertices": [[0,0,0],[2,0,0],[0,2,0]], "triangles": [[0,1,2]]},
  "a1": {"vertices": [[0,0,0],[2,0,0],[0,2,0]], "triangles": [[0,1,2]]},
  "b0": {"vertices": [[0.3,0.3,0.05],[1.1,0.3,0.05],[0.3,1.1,0.05]], "triangles": [[0,1,2]]},
  "b1": {"vertices": [[0.3,0.3,-0.05],[1.1,0.3,-0.05],[0.3,1.1,-0.05]], "triangles": [[0,1,2]]},
  "limit": 100000,
  "iterations": 4,
  "resolve": true,
  "max_displacement": 0.25,
  "clearance": 0.002,
  "mobility_a": [1,1,1],
  "mobility_b": [0,0,0]
}
```

- `mode` defaults to `"self"` when `b0` is absent, otherwise `"cross"`.
- Vertex and triangle arrays accept either nested rows (`[[x,y,z],...]`, `[[i,j,k],...]`)
  or flat numeric arrays. Triangle indices must be valid integers for `vertices`.
- Optional `mobility_a` / `mobility_b` arrays must have one finite `0..1` value per vertex.

`pub fn run(args: List<string>, as_json: bool)` reads JSON files:

```text
--a0 FILE.json --a1 FILE.json [--b0 FILE.json --b1 FILE.json]
[--limit N] [--iterations N] [--max-displacement F] [--self] [--resolve] [--json]
```

It prints one JSON report to stdout (`--json` = compact, otherwise pretty) and calls
`os.exit(1)` on any error. `--b0`/`--b1` must be supplied together; `--self` forces self mode.

## Caps and honest limitations

- Caps: `limit` `1..2000000` face pairs, `iterations` `1..32`, `vertices <= 100000`,
  `faces <= 200000`, `max_displacement <= 10 m`, `clearance <= 0.1 m`, JSON file `<= 16 MiB`.
- **Linear morph only.** Between `A0->A1` and `B0->B1` every vertex moves on a straight line;
  curved cloth trajectories must be subdivided into short substeps by the caller.
- **Not a full cloth triangle solver.** No thickness volume, cloth stretching/shear/bend
  constraints, velocity restitution, friction or multi-body stacking are solved here. It is a
  contact-time detector plus a bounded positional separation pass intended to sit beside the
  XPBD point solver in `SecondarySolve.wang`; callers should re-project cloth constraints after
  applying corrected end-of-substep vertices.
- Continuous roots rely on `TriangleSweep.candidates` (quartic coplanarity roots plus plane
  alignment in persistent planes) and `SelfCollision.tri_tri` tolerances; near-tangential
  grazing contacts can be missed if the exact coplanar root is not within those tolerances.
- With at least 1,024 faces on either side, each query refits a swept BVH and tries GPU traversal.
  The GPU uses expanded float32 boxes. CPU float64 boxes reject extra candidates. If more than
  64 candidates occupy one row, the CPU repeats that traversal in full. If the GPU is unavailable
  the CPU traverses the same tree. Smaller meshes enumerate all eligible pairs before box culling.
  Large relative motion or tightly folded layers can still exhaust the budget.
- Mobility in self mode pins *end-of-substep corrections only*; it does not override motion
  already authored into the supplied `A0 -> A1` morph.

## Packed animation checks

Agent bake, desktop **Bake clip** for an editable bound timeline in GLB or glTF,
and cast and equipment GLB segments check `clothBakes` after decoding the
packed skin, morph and animation streams. The multi-clip library writer and
BVH export do not perform this check.

The reader reconstructs the indexed garment and body meshes from exported corners
in metres. It samples the actual packed interpolation, including quaternion
slerp, at the smallest even subdivision count at least as large as four and
the configured substep count. Each consecutive pair gets a linear sweep.
This can expose collisions missed by integer-frame checks, for example a
prop rotating across a garment in a single frame. Subdivision bounds sampling
density. An arbitrary continuous curved path can still pass between sweeps.

`cloth_contacts` has one report per active garment set. `samples` includes
the initial pose. Zero samples means the recipe has no contact constraints.
`divisions` is the number of intervals per frame. If present, `failed_tick`
divided by `divisions` gives the end frame of the failed sweep. Strict recipes
block publication for crossings or residuals above 1 µm. A diagnostic recipe
with `strict:false` reports measured residuals. Invalid geometry, unresolved
numeric errors and input limits still stop the export.
