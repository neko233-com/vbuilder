# CSG kernel replacement: BVH + parity classification

**The default path tries shared planes, prism outlines and local face arrangements before the general BVH kernel and a verified BSP fallback
(`VB_CSG_KERNEL=bsp` forces the legacy BSP).** Every nonempty solid result is diagnosed before it
leaves the library: it must be watertight and stay inside the triangle budget the BSP path
holds, otherwise that operation and every later one in the same script evaluation run on BSP. The legacy
BSP path and its repair cascade are **not retired**: the historical Windows run needs a fresh check on the target host.

## Architectural solids

`OrthoCsg` compresses face planes in the local basis of rotated orthogonal
solids. `PrismCsg` handles straight extrusions along a shared axis, including
nonparallel walls, polygonal bores, interior rings and islands. It splits
projected edges at crossings and coincident endpoints, classifies the two
sides by winding, then triangulates each bounded face with its holes.
Each input must have two cap planes and simple wall contours. The outline
path classifies each depth interval independently. It emits caps only at
occupancy changes, so a blind recess, an enclosed void and a stepped landing
can use the same projected edges. A single closed cycle around each vertex
rejects joins that touch at just one point or edge.
Ambiguous contacts, excessive fragmentation and invalid topology return
control to the general kernel. Checks live in `ortho_csg` and `prism_csg`.

### Coplanar faces and sheets

`FaceCsg` partitions candidate faces by the other mesh's supporting planes and
the edges of coincident triangles. Each cut tests the finite footprint against
the current convex cell. BVH parity and face orientation decide ownership.
Inserting shared vertices into edges before triangulation avoids T-junctions.
Closed results require positive signed volume. For an open first operand,
`cut` and `intersect` keep only pieces of that sheet, without generating
cutter walls. Boundary contact belongs to the intersection. The sheet retains
its material and interpolated corner UVs. Strict watertight export checks
still reject an open result.

The arrangement handles up to 1,536 total input triangles, 4,096 welded
vertices before triangulation and 200,000 cell tests. The usual output
triangle budget also applies. Out-of-budget cases defer to the existing
general kernel and fallback. See `tests/face_csg.test.wang`.

## Shared-seam propagation (VB-076)

`src/CsgKernel.wang` now builds a `SeamData` registry from the BVH pair segments:

- every intersection segment endpoint is registered once by weld-grid coordinate, not
  re-derived per fragment;
- endpoints lying on an original triangle edge are propagated through that edge's incident
  triangle list on **both** solids (`topological_propagations` in the stats), and every
  touched/neighbour triangle inserts its propagated seam points onto the boundary of its
  split pieces before triangulation;
- untouched neighbour faces that only received a seam point are split as well, so the seam
  vertex exists on both sides by topology instead of relying on a later geometric weld.

This reduces dependence on the end-of-pipeline passes, but it does **not** remove them:
`fix_soup` (global T-junction stitch + grid weld), `assemble` (grid weld/degenerate cull)
and `close_loops` (<= 64-edge fan closure) remain as safety nets for mismatches not covered
by edge topology (e.g. a vertex landing inside another face away from an original edge).
Stats are exposed through `CsgKernel.last_seam_stats()` (`shared_points`,
`tri_point_links`, `topological_propagations`) and embedded in the fallback log under
`seam`. The planar paths clear these BVH-only counters. The tilted drill
test exercises BVH propagation independently of the coaxial bore.

## Structured fallback log (VB-076)

Fallback reasons are no longer only env-gated stderr lines. `src/Csg.wang` exposes:

```wang
Csg.kernel_fallback_log() -> json        // schema vbuilder.csg.fallback_log/1
Csg.kernel_fallback_text() -> string     // compact JSON for CLI/log capture
Csg.reset_kernel_log()                   // clear counters/events, keep forced state
Csg.reset_kernel_state()                 // clear log and force_bsp=false
```

The log contains `kernel_default`, `forced_bsp`, `env_kernel`, `attempts`, `kept`,
`total_fallbacks`, a `reasons` array with counts for every code (`input_ceiling`,
`open_nonmanifold`, `inconsistent_winding`, `degenerate_triangles`, `empty_output`,
`triangle_budget`, `forced_env_bsp`, `fallback_cascade`, `other_state`), a ring of the
last 4 trigger `events` (reason, op, input triangle counts, output tris, mesh_state, budget/
ceiling, human-readable detail), and the last kernel `seam` stats. `VB_CSG_DEBUG=1`
stderr lines still exist and now include the same reason name. An input-ceiling fallback
also sets `force_bsp`, matching the documented “one fallback switches the rest of the
evaluation to BSP” rule. Each new script evaluation starts with a fresh kernel state and
diagnostic log. This keeps a procedural part identical on initial load, patch replay,
undo/redo and a fresh CLI read. Direct library calls still share state until reset.

Note: the headless CLI dispatch in `src/main.wang` is outside this change's ownership, so
the log is accessible through the public `Csg` API and the gate script's JSON report/CLI
output rather than a new `vbuilder` subcommand.

## Kernel gate (VB-077)

`scripts/test-kernel-gate.ps1` generates and compiles a native pure-Wang probe under
`build/kernel-gate/<run>/`, runs the same 14-case degenerate/closed corpus twice (default
BVH kernel with per-case state reset, then `VB_CSG_KERNEL=bsp`), and writes
`build/kernel-gate/<run>/kernel-gate-report.json` (`vbuilder.kernel-gate/1`). Corpus
cases cover box/box and box/cylinder union/cut/intersect, cylinder hole, coincident and
coplanar faces, empty disjoint intersect, nested cavity, sliver cut, thin overlap, disjoint
union, and a zero-area degenerate cutter. The script exits 1 when the gate criteria fail
unless `-AllowGateFailure` is passed; it never removes or disables the BSP fallback.

### macOS arm64, Wang 1.1.0

The native 14-case corpus passed strict checks on both paths, including
the zero-area cutter. The default path had zero fallbacks. Total measured
times were 30 ms for the kernel and 62 ms for forced BSP on this run.

### Historical Windows x64 run, release Wang compiler

`pwsh -NoProfile -File scripts/test-kernel-gate.ps1 -AllowGateFailure`:

- **gate_passed = false**; `bsp_retired = false`; BSP fallback stays shipped.
- kernel strict correctness: **14/14 cases pass** expected watertight/volume/empty checks;
  all outputs finite.
- BSP baseline: fails `degenerate_cutter_cut` (volume 5.33 vs expected 8.0, non-watertight;
  kernel gives the correct box of volume 8.0). This is reported honestly as
  `bsp_baseline_all_ok=false`, not hidden.
- volume parity (1e-5 vs BSP on BSP-valid cases): **fails** — `cyl_hole_cut` differs by
  5.9e-5 (both are watertight; the difference is above the 1e-5 gate).
- kernel fallbacks in the corpus: **2** — `box_cyl_cut` (`triangle_budget`: 328 tris over
  its budget) and `empty_intersect` (`empty_output`, where BSP returns the same empty
  mesh). Zero-fallback criterion is not met.
- performance baseline: **fails badly on this corpus** — repeated runs on this commit
  recorded geomean roughly 18–33 ms vs BSP 0.02–0.03 ms and total 1266–1344 ms vs BSP
  93–94 ms (probe runs 6 repetitions per case with integer-ms clock; small BSP cases round
  to 0–1 ms, so treat the absolute values as coarse, but the direction matches the earlier
  17-task result where kernel probes made the default slower than BSP).
- The earlier 17-task macOS arm64 table below is historical evidence from the initial
  kernel landing, not a re-measurement of this commit.

### Historical initial landing table (macOS arm64, 17 bench tasks)

| task | BSP ms | kernel ms | BSP tris | kernel tris | kernel watertight |
|---|---|---|---|---|---|
| pipe_tee | 1307 | **293** | 43154 | 5494 | no |
| lens_cap | 171 | **91** | 3880 | 1252 | **yes** |
| gear_blank | 201 | **112** | 4492 | 2184 | **yes** |
| knob | 116 | **106** | 3716 | 1558 | no |
| cup_holder | 64 | 65 | 2312 | 1209 | no |
| spool | 105 | 131 | 5980 | 1512 | no |
| crossed_cyls | 13 | 34 | 568 | 568 | **yes** |
| bolt | 12 | 48 | 384 | 438 | **yes** |
| hollow_cube | 7 | 45 | 304 | 312 | **yes** |
| l_bracket | 24 | 224 | 1416 | 5590 | no |
| flange_plate | 100 | 223 | 10474 | 6238 | **yes** |
| slotted_block | 13 | 165 | 978 | 3324 | **yes** |
| vent_panel | 7 | 17 | 476 | 644 | **yes** |
| table_frame | 5 | 6 | 138 | 128 | **yes** |
| washer | 28 | 40 | 3104 | 1056 | no |
| cone_funnel | 138 | 958 | 6226 | 2198 | no |
| pegboard | 163 | 1319 | 12054 | 16972 | no |
| **total** | **2474** | **3877** | | | **9 / 17** |

Historical shipped-default result on that table (verification, input ceiling and triangle
budget): 16/17 strict, 5509 ms total, with `pipe_tee` the only open part (22 boundary
edges, 8 non-manifold, the same failure BSP has always had). Volume agreed with BSP on all
17 tasks (worst deviation 1.6e-5) at that time.

## What landed earlier

1. `src/Bvh.wang` - triangle BVH with deterministic median build (ties broken by triangle
   index), overlap traversal, candidate pair enumeration, parity ray cast, point-triangle
   distance and coplanar-surface classification. Six unit tests in `tests/bvh.test.wang`.
2. `src/CsgKernel.wang` - BSP-free boolean:
   - BVH pair enumeration, exact triangle/triangle intersection segments, local convex
     splitting of only the touched faces, parity classification of every fragment with
     explicit coincident-face rules per union/cut/intersect,
   - global T-junction stitch over the fragment soup, grid weld, zero-area rejection, and a
     boundary-loop fan closure for the last seams (now supplemented by shared-seam topology
     propagation above),
   - triangulation pivots on the sharpest corner; `VB_CSG_DEBUG=1` prints stage counts.
3. `src/Csg.wang` dispatches to the kernel unless `VB_CSG_KERNEL=bsp`; the old repair
   cascade is disabled on that path because it measurably makes kernel output worse.

## What is still broken / next step (in order)

1. **Fallbacks and budget**: `box_cyl_cut` still exceeds the kernel triangle budget;
   `empty_intersect` falls back because `mesh_state` treats zero triangles as failure even
   when the empty output is the correct intersection result. Fix budget classification and
   empty-output acceptance before zero-fallback gate can pass.
2. **Volume parity**: `cyl_hole_cut` is 5.9e-5 away from BSP, above the 1e-5 gate; decide
   whether the gate measures against an analytic fixture tolerance or tighten the seam/snap
   handling so both kernels agree.
3. **Performance**: replace string-keyed weld/stitch/seam maps with int64 hashed keys; the
   shared-seam registry must stay cheap enough that small booleans do not pay more than BSP.
4. **Seam closure**: raising the 64-edge loop cap to 256 previously bridged real geometry,
   so the cap stays; topological propagation should reduce rather than hide remaining loops.
5. Re-measure the 17-task bench and the gate script on Windows x64 and macOS arm64, then flip
   the retirement decision only when every gate criterion holds simultaneously.

Retirement gate (unchanged in spirit): all strict boolean/degenerate cases pass with
correct volume, volume within 1e-5 of BSP on valid cases, zero kernel fallbacks, and
geomean elapsed below BSP on the same task set. Current status: **not met, BSP retained**.
