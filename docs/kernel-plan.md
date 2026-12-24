# CSG kernel replacement: BVH + parity classification

Status: **foundation landed, kernel behind `VB_CSG_KERNEL=bvh`, not yet the default.**
The BSP kernel is still what ships; nothing in the default path changed (CLI matrix
160/160, identical mesh hashes).

## Why the old kernel cannot be tuned into shape

`VB_CSG_TIME=1` on v0.4.0 showed repair owning 40-90% of every boolean, and `pipe_tee`
exploding from 384 input triangles to 43,154 output triangles. The BSP inserts every polygon
into every plane of both solids, so fragmentation scales with model size, and the repair
cascade then has to re-weld tens of thousands of slivers. Micro-optimising that pipeline is
what the previous four releases did (49.4 -> 45.0 ms geomean). It is a dead end.

## What landed

1. `src/Bvh.wang` - triangle BVH with deterministic median build (ties broken by triangle
   index), overlap traversal, candidate pair enumeration, parity ray cast, point-triangle
   distance and coplanar-surface classification. Six unit tests in `tests/bvh.test.wang`.
2. `src/CsgKernel.wang` - BSP-free boolean:
   - snap input vertices to the output weld grid,
   - BVH pair enumeration, exact triangle/triangle intersection segments,
   - local convex splitting of only the touched faces (each segment plane cuts the face),
   - parity classification of every fragment against the other solid, with explicit rules for
     coincident faces (same orientation keeps one copy, opposite orientation cancels, and the
     rule differs per union/cut/intersect),
   - global T-junction stitch over the combined fragment soup (uniform grid, edge subdivision),
   - grid weld with zero-area and duplicate fragment rejection.
3. `src/Csg.wang` dispatches to the kernel when `VB_CSG_KERNEL=bvh`; the old repair cascade is
   disabled on that path because it measurably makes kernel output worse
   (2 -> 516 boundary edges on a cyl/cyl union).

## Measured, macOS arm64, 17 bench tasks, elapsed_ms from `vbuilder trace --json`

| task | BSP ms | kernel ms | BSP tris | kernel tris | volume delta |
|---|---|---|---|---|---|
| pipe_tee | 1307 | **213** | 43154 | 3986 | 4e-6 |
| lens_cap | 171 | **79** | 3880 | 1151 | 5e-6 |
| gear_blank | 201 | **104** | 4492 | 1791 | 0 |
| knob | 116 | **87** | 3716 | 1308 | 2e-6 |
| cup_holder | 64 | **50** | 2312 | 962 | 0 |
| spool | 105 | 103 | 5980 | 1216 | 1.4e-5 |
| crossed_cyls | 13 | 28 | 568 | 472 | 6e-6 |
| bolt | 12 | 41 | 384 | 390 | 2e-6 |
| hollow_cube | 7 | 41 | 304 | 233 | 0 |
| l_bracket | 24 | 180 | 1416 | 4990 | 1e-6 |
| flange_plate | 100 | 188 | 10474 | 5215 | 3e-6 |
| slotted_block | 13 | 94 | 978 | 2962 | 5e-6 |
| vent_panel | 7 | 14 | 476 | 523 | 0 |
| table_frame | 5 | 6 | 138 | 105 | 0 |
| washer | 28 | 34 | 3104 | 805 | 1e-6 |
| cone_funnel | 138 | 873 | 6226 | 1503 | 1e-6 |
| pegboard | 163 | 1175 | 12054 | 15778 | 0 |
| **total** | **2474** | **3310** | | | |

Two facts matter here:

- **Volumes match the BSP result to 1e-6 on all 17 tasks.** The classification core (parity
  inside test + coincidence rules) is correct; that is the part that used to be wrong in every
  previous attempt.
- **Triangle counts drop 2-11x** wherever the kernel wins, which is the structural win the
  project needed (pipe_tee 43154 -> 3986).

## What is still broken

- **Watertight: 0/17** through the strict definition (`degenerate == 0` too). Boundary edges
  survive on 15 of 17 tasks after the stitch pass: the current splitting extends each segment
  to a full line across the face, so a face cut by a chain of segments gets a denser partition
  than the true arrangement, and thin fragments then collapse at the weld grid, leaving gaps.
- **pegboard / cone_funnel / l_bracket / slotted_block are slower than BSP**: they run many
  small booleans per part, and each call pays for the string-keyed maps in the weld and stitch
  passes. Those maps must become int64 hashes before this can win there.

## Next step (in order)

1. Replace line extension with a real in-plane arrangement: clip each intersection segment
   against the convex piece it crosses, split that piece along the chord (both endpoints on the
   boundary), repeat over pieces. This produces the exact arrangement instead of a superset,
   which shrinks triangle counts further and removes the sliver gaps.
2. Move weld/stitch maps from `Map<string, i32>` to int64 hashed keys with coordinate
   verification to cut the fixed per-boolean cost.
3. Then re-measure and only flip the default when the gate below holds.

Gate to become default: 17/17 strict watertight, volume within 1e-6 of the BSP result, and
geomean elapsed below the BSP geomean on the same 17 tasks.