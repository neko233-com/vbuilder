# vbuilder v3 architecture: what is structurally wrong today

This file answers one question: **why does adding features on the current foundation not converge on
"do what Blender can do"**. It is a migration plan, not a wish list. Every stage has a gate that is
measured, and the last stage deletes code.

## 1. Diagnosis: five layout decisions that cap the ceiling

| # | Current shape | What it blocks | Evidence in this repo |
|---|---|---|---|
| 1 | `Mesh` is a **triangle soup**: `x/y/z` + `tris`, no edge or face object | inset, bevel, loop cut, edge slide, quad-friendly subdivision, seam-aware booleans — all of them need faces and edges as first-class elements | `subdivide` on boolean output ripples (fan triangles); `pipe_tee` needs a global T-junction repair pass |
| 2 | No **attribute layers**; a mesh is geometry + one material | UV, vertex colour, skin weights beyond the rig path, shape keys / morph targets | `uv()` had to add fields to `Mesh` before it could exist at all |
| 3 | Every operator **rebuilds** the mesh (new lists, re-weld everywhere) | stable element IDs for incremental edits, selection sets, modifier caching, per-op invalidation | `repair_mesh` runs 40-90% of boolean time; `pegboard` 2047 ms |
| 4 | Booleans have **two kernels** (BSP + BVH) with sticky fallback | deterministic behaviour per input, one code path to profile, cross-platform hash stability | `VB_CSG_KERNEL=bsp` still exists; sticky `force_bsp` flips a whole session |
| 5 | Scene = flat list of parts, no instance/reference/modifier stack | production assembly (change a bolt size without re-running the tree), LOD, prefab variants | `part "x" = ...` evaluates eagerly, end to end, every run |

Anything that looks like "just add one more op" hits #1 or #3 within a release or two. That is the
"歪" the current route produces: each new capability costs another patch on the soup.

## 2. Target shape (v3)

**One element kernel, one attribute system, one boolean path, polygons inside, triangles only at export.**

1. **`PolyMesh`** — vertices, edges, half-edge loops, faces (n-gons, plus hole loops). Stable integer
   element IDs, append-only per mesh, invalidated explicitly. Everything else is a view over this.
2. **Attribute columns** — `(domain, type)` table: domain ∈ point | edge | corner | face; type ∈
   float | vec2 | vec3 | rgba. UV is `corner/vec2`, weights are `point/float`, shape keys are
   `point/vec3`, vertex colour is `corner/rgba`. One mechanism, not five.
3. **Modifier stack per part** — the `.vbuilder` pipeline already *is* a stack; v3 makes it
   re-evaluable: each op declares its cache key and what it invalidates, so `--set width=60` only
   re-runs the ops downstream of `width`.
4. **Boolean = BVH intersection + fuse back** — the existing BVH kernel keeps doing the hard part
   (candidate pairs, exact segments, local convex split, parity classification). The *result* gets
   fused into `PolyMesh` (coplanar merge, boundary loop rebuild, T-junction welding by topology, not
   by distance). BSP and `repair_mesh` then have no job left and get deleted.
5. **Triangulation at the boundary** — GLB/STL are triangle formats, so `export` triangulates.
   The project file, operators and subdivision stay polygonal.
6. **Determinism contract** — hash is defined over topological invariants + quantised positions,
   computed the same way on every platform; intermediate math stays float64.

## 3. Migration, in the only order that keeps the gates green

| Stage | Work | Gate (must be measured, not asserted) |
|---|---|---|
| **S1 (landed)** | Attribute columns on `Mesh`, corner-domain UV, smart-project unwrap, glTF `TEXCOORD_0` out, UV carried through transforms | `uv()` exports `TEXCOORD_0`; geometry hash, watertight and volume unchanged; matrix 160/160; tests 116/116 |
| S2 | `PolyMesh` core: tri⇄poly conversion, coplanar merge with hole loops, closedness validator | drilled box faces 12 → ≤ 10 with the hole preserved; volume drift < 1e-9; round trip tri count and hash stable |
| S3 | Boolean fuse-back into `PolyMesh`; subdivision consumes polygons; drop triangle-fan intermediates | `subdivide` after boolean shows no fan ripples; bench 17/17 strict; `pipe_tee` boundary edges 22 → 0 |
| S4 | Inset, bevel with profile, loop cut, edge slide on `PolyMesh` | volume/area cross-check against reference meshes; matrix green |
| S5 | **Delete** BSP path, `repair_mesh`, `close_topology`, `resolve_coincident`; single kernel | bench geomean within reach of 17.95 ms; no `VB_CSG_KERNEL` switch left |

S5 is the point of the exercise: a second kernel is a second set of bugs. It is deletable only after
S3 makes the BVH result polygonal and watertight by construction.

## 4. What "replace Blender" means here, precisely

Not the editor: no viewport tooling, no path tracer, no VSE, no Python addon ecosystem. What is
required is that **every modelling and animation-preparation capability is reachable from a CLI
command with JSON in/out**, because that is what an agent-operated pipeline consumes:

| Capability | CLI surface today | v3 target |
|---|---|---|
| Primitives, transforms, arrays | `box/cyl/cone/sphere/torus/pipe/polygon/extrude/gear`, `translate/rotate/scale/mirror/array/radial` | unchanged |
| Booleans | `union/cut/intersect` (BVH default, BSP fallback) | single kernel, no switch |
| Subdivision surface | `subdivide(levels=1..3)` | polygonal input, no fan ripples |
| UV | `uv(padding)` → `TEXCOORD_0` | + seam-accurate unwrap and per-island scaling |
| Materials | preset + colour + metallic/roughness factors | + image textures, PBR factor graph, bake to atlas |
| Mesh editing | mirror/transform/merge | inset, bevel, loop cut, edge slide, bridge |
| Rigging / skinning | armature build, weights, GLB skin in/out | + IK, constraints, control rigs |
| Animation | clip import (Mixamo naming), retarget, bake, GLB out | + NLA-style stacking, blend trees, morph targets |
| Scene assembly | parts, pipelines, collections | + instancing, LOD, modifier stack with cache |

## 5. Plugins: exec, not ABI

An in-process plugin ABI would freeze `PolyMesh`'s layout on day one and poison S2-S5. Plugins are
therefore external executables:

```
vbuilder plugin <name> --in in.glb --out out.glb [--json] [-- <args>]
```

Contract: exit 0 plus a valid mesh file, or non-zero plus a JSON error on stderr. No shared memory,
no dynamic loading, no versioned struct layout. This also keeps the `CGO_ENABLED=0` /
no-shared-library rule that the rest of the toolchain already follows, and lets a plugin be written
in any language, including Blender's own Python when someone needs one specific Blender-only
algorithm during migration.

## 6. Non-goals, so they stop being re-litigated

Path tracing / GI / denoise, video editing, sculpting brushes at Blender's level, Python addon
compatibility, a GUI modeller. If a task needs one of these, the answer is "use Blender for that
step", and the pipeline keeps working because GLB is the interchange.