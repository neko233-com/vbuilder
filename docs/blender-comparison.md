# Blender capability comparison

This table is derived from `src/BlenderCompare.wang` (query it live with `vbuilder-cli compare blender --json` or `vbuilder-cli spec blender`) and cross-checked by `scripts/check-capability-docs.ps1`. Inspect the Blender-style add-on command table with `vbuilder-cli addon catalog --json`.

**How to read progress:** `counts.total` is the number of rows, each weighted equally. `area_percent.native`, `.partial` and `.missing` give the share of rows at each status; `.not_native` is (partial + missing) / total × 100. Figures are independently rounded to one decimal. This is not a time estimate, does not assume partial means half finished and cannot measure the full Blender/Maya or add-on feature set.

Blender capability vs vbuilder (native | partial | missing)
| Domain | Blender | Status | vbuilder equivalent | Notes |
|---|---|---|---|---|
| Mesh primitives | Cube/Cylinder/Cone/UV Sphere/Torus | native | box, rounded_box, cylinder/cyl, cone, sphere, torus, pipe, polygon, extrude, gear, revolve, sweep | Analytic watertight solids; exact parameters in .vbuilder |
| Boolean CSG | Boolean modifier (Exact) | native | union, cut, intersect (BSP + T-junction repair) | Deterministic; overlap by epsilon; strict watertight gate |
| Parametric modeling | Geometry Nodes / drivers | native | vbuilder-pipe let bindings + |> pipelines + --set / precise patch, area-weighted surface scatter | Human GUI inspector & agent scene_state/patch target exact lines |
| Modifiers / array / mirror | Array, Mirror, Bevel, Solidify, Subdivision, Smooth, Decimate | native | mirror, mirror_both, array, radial, bevel, inset, subdivide, smooth, decimate, hollow/solidify, weld, recalc | Desktop stage toggles and arrays; linked data needs an Agent plan |
| Edit-mode mesh ops | Extrude/inset/loop-cut/knife/bevel/smooth | native | Component selection, extrusion, inset, loop cuts, knife, bevel, welded edits, paired triangles and circle/space/straighten loops | Deterministic code-driven topology, no interactive BMesh |
| Curve / Bezier / text | Curves, bevel depth, 3D Text | native | Editable clamped NURBS paths and patches, cubic Bezier cables, arc-length trim, axis deformation, taper, twist, arc-length arrays and extruded built-in 3D text | Built-in ASCII vector stroke glyphs and closed/open curve trim; no external TTF/OTF font files |
| Sculpting / remesh / voxel | Sculpt brushes, Voxel Remesh, QuadriFlow | native | Desktop depth-aware sculpt brushes (raise/lower/smooth/pinch/crease/grab/flatten) with X symmetry, dynamic topology and paired/repaired edge collapse; voxel marching-tetrahedra union, relaxed quad surface nets and QEF signed-distance field dual-contouring remesh with editable face pairing | Field copy solves per-cell QEF from signed-distance normals at crossing edges; deterministic built-in solver (not third-party QuadriFlow code), 16..96 grid and 0..8 relaxation steps |
| UV unwrapping / editing | Smart UV, seams, UV editor | native | Corner-domain UV workflow: uv(padding) projection, Smart UV unwrap, seams, live island drag move, island transforms, pack, relax and density in Studio; Agent adds straighten, named/lightmap UV layers and TEXCOORD_0/TEXCOORD_1 GLB export | Desktop live drag move and relax/density buttons commit one undo step; seam cutting/sewing and freehand edge paths share the same UV corner data; specialized layers/straighten via Agent (docs/uv-tools.md) |
| Materials / PBR | Principled BSDF, node graphs | native | Principled / glTF PBR fields (emission, alpha, transmission, clearcoat, sheen, specular, anisotropy, iridescence, subsurface, normal, occlusion, cel) with Studio / Agent single, multi-sample and UV-grid graph factor bake into GLB KHR extensions and VBM2 snapshots | Per-part and average factor bake, not per-pixel texture baking; unsupported third-party shader plugins and glTF texture maps remain outside scalar bake |
| Shader node editor | Full procedural node network | native | 21-node procedural DAG: value/color/UV/position/texture/mask/math (add, sub, mul, div, mod, mix, min, max, pow, abs, sqrt, floor, fract, clamp)/ramp/normal/fresnel/checker/gradient/noise/brick/wave/voronoi/invert/map-range/separate/combine plus 23 surface outputs; Studio node workspace adds, removes, wires and edits parameters on the same graph JSON with path-traced preview and bake | Deterministic UV/position factor networks and graph baking; no arbitrary shader code or texture-node pixel bake |
| Texture painting / images | Image textures, baking | native | Image slots, UV paint, procedural baking, timed flipbooks, PNG sheets and CPU/GPU UV lookup | Frames use embedded sprite grids, not video codecs or animated GLB materials |
| Viewport shading | Solid / Material / Rendered (EEVEE) | native | Studio, Material, Solid: GPU tile coverage, depth and picking with CPU fallback; CPU Wire; DX12/Metal presentation | Interactive human GUI |
| Headless previews | Background render | native | zero-GPU orthographic Z-buffer Gouraud renderer (PNG, iso/front/quad) + MCP image block | Fast, deterministic, no GPU dependency |
| Raytracing / Cycles / path tracing | Cycles CPU/GPU, denoising | partial | agent look: CPU, D3D11 and Metal BVH tracing, area shadows, secondary rays and five passes | Ortho, perspective, denoising and smooth glass; no nested media or caustics, Metal hardware validation pending |
| EEVEE / realtime PBR | EEVEE Next | partial | Native raster viewport, PBR factors and BlackEngine comparison profile | No EEVEE shader pipeline |
| Compositor / color management | Compositor nodes, OCIO/AgX | partial | Linear exposure, bloom, saturation, vignette, fitted tone curve, display contrast and sRGB output | Fixed stage order, no OCIO |
| Rigging / armatures / skinning | Armature, bones, weight paint | native | Rig build, GLB skin, retarget, pose and limb IK, paint/erase/smooth/lock and heatmap, four-influence GPU pose and playback preview | Export edited weights as a new validated binding |
| Keyframe animation / NLA | Timeline, fcurves, constraints | native | Motion strips, masks, crossfades, bone keys, events, 128 procedural clips plus JSON packs, GLB/glTF, BVH, PNG sequences, GIF; timeline IK/pose constraints/spring bake; Chain IK, Spline IK, B-Bone snapshots, slot-scoped tracks and scale companions; CurveEdit kernel with interactive Studio Graph Editor canvas (sampled curves, key drag, box select, interpolation, Bezier tangent drag, wheel zoom) plus Dope Sheet, Take/NLA and Onion panels; .blend sampled Action layers and NLA stacks | Built-in deterministic graph and NLA tools; .blend Action/NLA stacks are read-only sampled snapshots and arbitrary third-party constraint plugins are not supported |
| Physics / cloth / fluid / particles | Rigid body, Mantaflow, Geometry Nodes sims | native | Pattern sewing, draped meshes with body projection and vertex-face self-collision, secondary motion, runtime collider tags, deterministic Film particles (CPU), and bounded staggered shallow-water fluid simulation with watertight heightfield mesh output | Built-in deterministic fixed-step solvers; fluid is shallow-water heightfield (no volumetric smoke/Mantaflow cache or third-party solver import), and cloth self-collision resolves vertex-face thickness rather than full continuous triangle-triangle impact |
| Grease Pencil / 2D animation | Grease Pencil | partial | Film drawing layers, pressure, keyed stroke interpolation and animated reveal | Screen-space strokes and standalone paper shots; no live tablet canvas or 3D attachment |
| Video Sequence Editor | VSE editing and rendering | partial | Editable MP4 strip list with trim, split, move, repeat, mute and undo | Single sequential video lane; no desktop strip editor or effects tracks |
| Audio / Video editing | Sequencer strips, audio | partial | IDR-aligned lossless trimming and assembly of silent AVC strips | No audio mixing or general-purpose video decoding |
| Scripting API | In-process scripting | native | .wang generators and add-ons, vbuilder-pipe scene data | No separate DCC runtime required |
| Plugin system | Python add-ons | native | OpenIDEA-inspired .wang / WASM plugins, capability consent ledger, git/HTTP install | 4 bundled Blender-style add-ons + plugin install/update/uninstall + enable/disable |
| Blender add-on parity | Bevel Kit / Auto LOD / Character generator / Modifier presets | native | Compiled bevel kit, selected-mesh and sphere LOD, socket characters and modifier stacks via Studio, CLI and MCP | Covers the four named tool families without plugin loading, not the third-party ecosystem |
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
| Level-design modular kit | manual tile modeling + snap settings | native | Studio grid stamping and addon builtin level: rooms, buildings, stairs, actor scale and colliders; asset tilekit | Exact grid boundaries, floor top at Z=0, origin pivot for snapping |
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
