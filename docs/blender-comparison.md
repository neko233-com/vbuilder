# Blender capability comparison

This table is derived from `src/BlenderCompare.wang` (query it live with `vbuilder-cli compare blender --json` or `vbuilder-cli spec blender`) and cross-checked by `scripts/check-capability-docs.ps1`. Inspect the Blender-style add-on command table with `vbuilder-cli addon catalog --json`.

Blender capability vs vbuilder (native | partial | not-goal)
| Domain | Blender | Status | vbuilder equivalent | Notes |
|---|---|---|---|---|
| Mesh primitives | Cube/Cylinder/Cone/UV Sphere/Torus | native | box, rounded_box, cylinder/cyl, cone, sphere, torus, pipe, polygon, extrude, gear, revolve, sweep | Analytic watertight solids; exact parameters in .vbuilder |
| Boolean CSG | Boolean modifier (Exact) | native | union, cut, intersect (BSP + T-junction repair) | Deterministic; overlap by epsilon; strict watertight gate |
| Parametric modeling | Geometry Nodes / drivers | native | vbuilder-pipe let bindings + |> pipelines + --set / precise patch | Human GUI inspector & agent scene_state/patch target exact lines |
| Modifiers / array / mirror | Array, Mirror, Bevel, Solidify, Subdivision, Smooth, Decimate | native | mirror, mirror_both, array, radial, bevel, inset, subdivide, smooth, decimate, hollow/solidify, weld, recalc | Desktop stage toggles and arrays; linked data needs an Agent plan |
| Edit-mode mesh ops | Extrude/inset/loop-cut/knife/bevel/smooth | native | Component selection, extrusion, inset, loop cuts, knife, bevel, welded edits, paired triangles and circle/space/straighten loops | Deterministic code-driven topology, no interactive BMesh |
| Curve / Bezier / text | Curves, bevel depth, 3D Text | partial | sweep(profile, path) tube along 3D polyline; revolve(profile) lathe; animation CurveEdit cubic Bezier/Hermite data kernel | No editable modeling Bezier spline or font text; polyline sweep is watertight; no full desktop graph editor UI |
| Sculpting / remesh / voxel | Sculpt brushes, Voxel Remesh, QuadriFlow | partial | sculpt_region soft selections, connected islands, mirrored transforms, hash-guarded agent edits | Static voxel remesh is separate; no full freehand sculpt workspace |
| UV unwrapping / editing | Smart UV, seams, UV editor | partial | uv(padding) box projection + Agent seams/islands/density/packing/lightmaps (TEXCOORD_0/TEXCOORD_1) | Desktop UV island picking, transforms, unwrap and pack; no interactive seam drawing; CLI/Agent data tools documented in docs/uv-tools.md |
| Materials / PBR | Principled BSDF, node graphs | partial | material() presets + explicit RGB/metallic/roughness embedded in GLB; .blend Principled BSDF/node graph import | No vbuilder node editor; imported .blend node graphs extract Principled factors and image links |
| Shader node editor | Full procedural node network | not-goal | - | Not planned |
| Texture painting / images | Image textures, baking | partial | Material slots, image links, UV paint and texture baking | No live node graph or animated texture delivery |
| Viewport shading | Solid / Material / Rendered (EEVEE) | native | Studio, Material, Solid, Wire; CPU rasterization + DX12/Metal presentation and depth picking | Interactive human GUI |
| Headless previews | Background render | native | zero-GPU orthographic Z-buffer Gouraud renderer (PNG, iso/front/quad) + MCP image block | Fast, deterministic, no GPU dependency |
| Raytracing / Cycles / path tracing | Cycles CPU/GPU, denoising | not-goal | - | Software rasterizer is explicitly not a raytracer |
| EEVEE / realtime PBR | EEVEE Next | not-goal | - | Fixed orthographic BlackEngine comparison profile, not EEVEE |
| Compositor / color management | Compositor nodes, OCIO/AgX | not-goal | - | Not planned |
| Rigging / armatures / skinning | Armature, bones, weight paint | native | rig.json joints/sockets + rig build/check/import + GLB skin/pose/retarget + interactive pose and limb IK previews | No interactive weight paint brush |
| Keyframe animation / NLA | Timeline, fcurves, constraints | partial | Motion strips, masks, crossfades, bone keys, events, 128 procedural clips plus JSON packs, GLB/glTF, BVH, PNG sequences, GIF; timeline IK/pose constraints/spring bake; CurveEdit kernel; .blend sampled Action layers and NLA stacks | Chain IK, pose constraints and spring baking; Blender IK/Spline IK and B-Bone snapshots, slot-scoped tracks and scale companions; no full graph editor |
| Physics / cloth / fluid / particles | Rigid body, Mantaflow, Geometry Nodes sims | partial | Pattern sewing, draped meshes, secondary motion, runtime collider tags and deterministic Film particles (CPU) | No general self-collision or fluid simulation |
| Grease Pencil / 2D animation | Grease Pencil | not-goal | - | Out of scope |
| Video Sequence Editor | VSE editing and rendering | not-goal | - | Out of scope |
| Audio / Video editing | Sequencer strips, audio | not-goal | - | Out of scope |
| Scripting API | In-process scripting | native | .wang generators and add-ons, vbuilder-pipe scene data | No separate DCC runtime required |
| Plugin system | Python add-ons | native | OpenIDEA-inspired .wang / WASM plugins, capability consent ledger, git/HTTP install | 4 bundled Blender-style add-ons + plugin install/update/uninstall + enable/disable |
| Blender add-on parity | Bevel Kit / Auto LOD / Character generator / Modifier presets | partial | vbuilder-cli addon list/info/run/catalog: quick_hardsurface, blender_lod_chain, blender_character_sockets, blender_modifier_stack | Native .wang tools and built-in loop operations; no arbitrary Blender plug-in compatibility |
| Agent CLI | blender --background --python script.py | native | eval/verify/trace/inspect/convert/patch/session/plugin/addon --json; deterministic exit codes + schemas | First-class headless contract |
| Agent MCP | third-party bridges | native | built-in stdio MCP (NDJSON), scene_state, precise patch, addon_* + plugin tools + contributed mcpTools | Native, no bridge process |
| Precise modification | Data lookup by name | native | semantic locators (let/part/stage/check/line) + base_rev CAS + exact diff + GUI line hints | Pick a named part to locate its source |
| Human ↔ agent coexistence | file save conflicts / manual merge | native | session rev + sha256 + NDJSON journal; GUI reload and conflict-safe automatic saving; E_CONFLICT on stale patch | Local Agent handoff and opt-in capture hit map; no remote control |
| Geometry verification | manual/manifold add-on | native | finite, degenerate, watertight, non-manifold, consistent winding, volume, genus, components, mesh_hash, check rules | Strict gate before any export write |
| Pipeline debugging | modifier stack toggles | native | trace --until-stage / --dump-dir; per-stage bbox/volume/watertight/mesh_hash | Bisect geometry defects deterministically |
| Version control friendliness | .blend binary diff | native | plain-text .vbuilder scripts + JSON manifests/journals | git diff / git review of geometry changes |
| Import / Export | glTF, OBJ, FBX, STL, PLY, USD, .blend | partial | Read-only .blend/.blend1 input (gzip/zstd compressed blocks and raw content dictionary, 5.x AttributeStorage, evaluated modifiers/materials/rig/skin/shape keys/actions/NLA), editable project import; GLB/OBJ/STL/PLY in/out; split glTF, static FBX/DAE/USDA and BVH motion | No .blend write, full dependency graph evaluation; skeletal FBX import remains unsupported; test the target importer |
| Engine coordinate presets | manual axis/scale/forward/export settings | native | --target blackengine|unity|ue5|godot --profile character|level_tile + auto winding/pivot/manifest | glTF 2.0 RH Y-up meters canonical; one flag solves axes, units, handedness |
| Human character blockout | manual primitive assembly / MakeHuman | native | vbuilder-cli asset human --height 180 (8-head parts + named sockets) | Feet at Z=0, +Y forward, root/head/hand/foot sockets for rig & weapon attachment |
| Level-design modular kit | manual tile modeling + snap settings | native | vbuilder-cli asset tilekit --grid 200 (floor/wall/corner/pillar/doorframe/ramp) | Exact grid boundaries, floor top at Z=0, origin pivot for snapping |
| Units / scale | metric/imperial + unit scale | native | units(m|cm|mm), --export-scale, asset.extras.unit_scale | Deterministic conversion |
| Scale / performance | C++/Python hybrid, heavy scenes | partial | pure-Wang native AOT; O(n²)-ish BSP CSG; 10k tris render ~127 ms | Fine for CAD-scale parametric parts; not million-poly scanned meshes |

Native denotes a built-in workflow, not full product or plugin parity.
This inventory is not an exhaustive feature list or a percentage of Blender or Maya.

## Capability fact audit

`scripts/check-capability-docs.ps1` verifies this table's domains/statuses against `compare blender --json`, checks `help`/`spec cli`/OperationRegistry parity, desktop panel docs, and stale capability claims across the assigned docs (IK, UV, CurveEdit, skeletal FBX, glTF intake, Morph, pose constraints). Corrected references: [ik](ik.md), [uv-tools](uv-tools.md), [curve-edit](curve-edit.md), [fbx-skel](fbx-skel.md), [skin-import](skin-import.md), [gltf-scene](gltf-scene.md), [morph](morph.md), [pose-constraints](pose-constraints.md).

## Bundled Blender-style add-ons

Installed under `examples/addons/` as native `.wang` hot-reload add-ons (pending explicit grants via `vbuilder-cli plugin grant <id> script:eval,log`):

| Add-on | Category | Panel | Hotkey | Command |
|---|---|---|---|---|
| `quick_hardsurface` | Add Mesh | Modifiers | Ctrl+Shift+B | `quick_hardsurface.make` |
| `blender_lod_chain` | Optimization | Game Assets | Ctrl+Alt+L | `blender_lod_chain.make` |
| `blender_character_sockets` | Character | Game Assets | Ctrl+Shift+C | `blender_character_sockets.make` |
| `blender_modifier_stack` | Modifiers | Modifiers | Ctrl+Shift+M | `blender_modifier_stack.make` |

Run with `vbuilder-cli addon run <id> --args '{"width":80}' --json` or via MCP `addon_run`; each generated `.vbuilder` script is verified watertight before being returned.
