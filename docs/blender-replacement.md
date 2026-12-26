# Replacing Blender: what that actually means for vbuilder

This file is the honest scope statement behind "vbuilder should replace Blender". It exists so
the gap list is written down instead of rediscovered every release.

## The short version

"Replace Blender" is a direction, not a switch. Blender is ~10M lines, 25 years of work, and a
large part of it is not modelling at all: sequencer, compositor, 2D animation paint tools,
NURBS surface design, a full Python addon ecosystem. Chasing feature parity line by line loses
to Blender on Blender's own ground.

What vbuilder can win, and is being built for: **an agent-operable, headless, scriptable, fast
solid modeller with a stable text format** - the pipeline node a game team actually needs, not
a DCC suite. Targets in that lane:

1. Solids and booleans that are correct (watertight, exact volume) and fast enough to be run on
   every save, not once per day.
2. Every operation available from the CLI and MCP with JSON in/out, no GUI required.
3. Deterministic output: same input file, same mesh hash, on macOS arm64 and Windows x86_64.
4. A project format that diffs and merges in git.

## Capability map

| Blender area | vbuilder today | Gap |
|---|---|---|
| Solid modelling, booleans | BVH parity kernel default, 16/17 strict bench, exact volumes | `pipe_tee` seams; kernel loses to BSP on 20-hole parts |
| Primitives, extrude, revolve, sweep | yes (pipe DSL: `rounded_box`, `revolve`, `sweep`) | loft with arbitrary sections, Bezier handles |
| Mesh editing ops | mirror, transform, weld, **`inset` / `bevel` / `smooth` / `decimate` / `hollow` / `recalc`**, Catmull-Clark `subdivide(levels=1..3)` | interactive loop cut, knife, edge slide, sculpt |

`subdivide` is a CLI capability, not an editor button: `part "rounded" = box(width=2, depth=2, height=2) |> subdivide(levels=2)`
run through `vbuilder eval` / `trace` / MCP gives the limit-surface blob in
`demo/screenshots/subdiv-box-l2.png`. On fan-triangulated boolean output (a hole rim fanned to the
corners) it ripples: Catmull-Clark inherits the input triangulation, same as Blender tris + subsurf,
so boolean-then-subdivide needs a quad-friendly retopo step first.
| UV unwrap | **smart project** (`uv()`): per-face box projection, coplanar islands, shelf packing, glTF `TEXCOORD_0` out | seam-accurate unwrap with stretch relaxation, per-island scaling, UDIM |
| Texturing / PBR bake | material names only | image textures, PBR, bake to atlas |
| Rigging / skinning | armature build, weights, GLB skin import/export | IK, constraints, control rigs, morph targets |
| Animation | clip import (Mixamo naming), retarget, bake, GLB anim out | graph editor, NLA, blend trees |
| Rendering | preview raster (GUI) | path tracing, GI, denoise — out of scope for the pipeline tool |
| Scene assembly | parts, pipelines, collections in the DSL | instancing, LOD, prefab variants |
| Scripting / add-ons | `.vbuilder` DSL + MCP + native `.wang` / WASM plugins + 4 bundled Blender-style add-ons (`vbuilder addon`) | Python bpy add-on ecosystem |
| Video / VSE / compositor | none | out of scope |

Rows marked out of scope are deliberate: a path tracer and a video editor are separate products,
and pretending otherwise would cost the modelling kernel the speed that is the whole point.

## Order of work (each step ends with the bench and the matrix green)

1. **Close the seam gap** so the BSP kernel can be deleted outright. Concrete plan: in-plane
   chord arrangement (clip each intersection segment to the convex piece, split along the chord,
   propagate the new boundary vertex to the neighbour face through face topology instead of a
   distance test). Gate: 17/17 strict, then delete `Csg.wang`'s BSP path and `repair_mesh`.
2. **Kill the per-boolean probe cost** (`pegboard` 2047 ms vs 163 ms): the input ceiling and the
   watertight probe are the remaining tax; with (1) they should both disappear.
3. **Image materials / texture baking**: `uv()` smart project + glTF `TEXCOORD_0` are shipped;
   image-texture PBR remains a roadmap item.
4. **Interactive edit-mode ops**: deterministic `inset` / `bevel` / `weld` / `smooth` / `decimate`
   / `hollow` / `recalc` are shipped; interactive loop cut / knife / edge slide remain GUI work.
5. **Animation graph**: NLA-style clip stacking, blend trees, morph targets.

Step 1 is the only one that blocks deleting the old kernel, and it is where the remaining work
concentrates.