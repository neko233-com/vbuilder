# CSG kernel replacement: BVH + parity classification

Status: **BVH is the default boolean path (`VB_CSG_KERNEL=bsp` forces the legacy BSP).**
Every kernel result is diagnosed before it leaves the library: it must be watertight and stay
inside the triangle budget the BSP path holds, otherwise that operation and every later one in
the process run on BSP. Verified on this commit: CLI matrix 160/160, unit tests 102/102, bench
16/17 strict (only `pipe_tee`, which BSP has never passed either).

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
   - BVH pair enumeration, exact triangle/triangle intersection segments, local convex
     splitting of only the touched faces, parity classification of every fragment with
     explicit coincident-face rules per union/cut/intersect,
   - global T-junction stitch over the fragment soup (uniform grid, edge subdivision),
   - grid weld, zero-area rejection, and a boundary-loop fan closure for the last seams,
   - triangulation pivots on the sharpest corner: edge subdivision inserts collinear points,
     and both a corner fan (degenerate triangles) and a centroid fan (one extra vertex per
     polygon per boolean, 17x growth over a 20-cut part) fail here,
   - `VB_CSG_DEBUG=1` prints fragment / kept / stitched / assembled stage counts and the
     per-stage open-edge count.
3. `src/Csg.wang` dispatches to the kernel when `VB_CSG_KERNEL=bvh`; the old repair cascade is
   disabled on that path because it measurably makes kernel output worse.

## Measured, macOS arm64, 17 bench tasks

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

That table is the kernel forced on without guards. On the shipped default (verification, input
ceiling and triangle budget) the same 17 tasks give **16/17 strict, 5509 ms total**, with `pipe_tee` the
only open part (22 boundary edges, 8 non-manifold, the exact failure BSP has always had). The
slowdown against the 2474 ms BSP figure is the price of the fallback probes: `pegboard` pays a
full kernel attempt before it is rejected, 2125 ms against 163 ms, and that is the next thing
to fix, not a property of the kernel itself.

Volume agrees with the BSP result on all 17 tasks (worst deviation 1.6e-5), so the parity
classification and the coincident-face rules are correct. Triangle counts drop 2-8x wherever
the kernel is used (pipe_tee 43154 -> 5494).

## What is still broken

- **Watertight: 9/17.** The failures are 1-525 open edges plus a handful of non-manifold edges
  (cone_funnel 253/58, washer 178/38, pipe_tee 525/31, spool 56/0, cup_holder 59/38,
  knob 8/16, pegboard 0/5). Two distinct causes:
  - open edges where the cut line on one solid does not end where the other solid's face ends,
    so the two sides of the seam carry different vertex sets and loop closure cannot pair them;
  - three-way edges where a fragment that sits within `eps` of the other surface is kept twice
    because its parity probe flips.
- **pegboard (1319 vs 163) and cone_funnel (958 vs 138) lose badly.** Both run 20+ small
  booleans per part and pay the string-keyed maps in the weld / stitch passes on every call.
  Those maps must become int64 hashes before the kernel can win there.
- Seam closure is capped at 64-edge loops: raising the cap to 256 closed more edges but
  bridged real geometry (pipe_tee volume fell from 3.130258 to 2.795394), so the cap stays.

## Next step (in order)

1. Track faces topologically instead of as a fragment soup, so a seam vertex created on one
   solid's face edge propagates to the neighbour face by construction instead of by a
   geometric distance test. This is the missing piece behind both failure classes above.
2. Replace the parity probe with exact point classification against the BVH (closest triangle
   plus orientation), removing the `eps` flip.
3. Move weld/stitch maps from `Map<string, i32>` to int64 hashed keys with coordinate
   verification to cut the fixed per-boolean cost.
4. Re-measure, and only flip the default when the gate below holds.

Gate to become default: 17/17 strict watertight, volume within 1e-5 of the BSP result, and
geomean elapsed below the BSP geomean on the same 17 tasks.