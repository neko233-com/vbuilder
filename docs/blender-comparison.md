# Blender capability comparison

This table is generated from `src/BlenderCompare.wang`; query it live with `vbuilder compare blender --json` or `vbuilder spec blender`, and inspect the Blender-style add-on command table with `vbuilder addon catalog --json`.

Blender capability vs vbuilder (native | partial | not-goal)
| Domain | Blender | Status | vbuilder equivalent | Notes |
|---|---|---|---|---|
| Mesh primitives | Cube/Cylinder/Cone/UV Sphere/Torus | native | box, rounded_box, cylinder/cyl, cone, sphere, torus, pipe, polygon, extrude, gear, revolve, sweep | Analytic watertight solids; exact parameters in .vbuilder |
| Boolean CSG | Boolean modifier (Exact) | native | union, cut, intersect (BSP + T-junction repair) | Deterministic; overlap by epsilon; strict watertight gate |
| Parametric modeling | Geometry Nodes / drivers | native | vbuilder-pipe let bindings + |> pipelines + --set / precise patch | Human GUI inspector & agent scene_state/patch target exact lines |
| Modifiers / array / mirror | Array, Mirror, Bevel, Solidify, Subdivision, Smooth, Decimate | native | mirror, mirror_both, array, radial, bevel, inset, subdivide, smooth, decimate, hollow/solidify, weld, recalc | Strict watertight gate after every modifier |
| Edit-mode mesh ops | Extrude/inset/loop-cut/knife/bevel/smooth | native | inset, bevel, smooth, weld, decimate, recalc, flip, polygon/extrude; line-level stage patching | Deterministic code-driven topology, no interactive BMesh |
| Curve / Bezier / text | Curves, bevel depth, 3D Text | partial | sweep(profile, path) tube along 3D polyline; revolve(profile) lathe | No Bezier handles or font text; polyline sweep is watertight |
| Sculpting / remesh / voxel | Sculpt brushes, Voxel Remesh, QuadriFlow | not-goal | - | Out of scope: deterministic code-driven modeling |
| UV unwrapping / editing | Smart UV, seams, UV editor | partial | uv(padding) smart box projection with shelf packing; glTF TEXCOORD_0 out | No interactive seam/UV editor |
| Materials / PBR | Principled BSDF, node graphs | partial | material() presets + explicit RGB/metallic/roughness embedded in GLB | No node editor; deterministic PBR scalars |
| Shader node editor | Full procedural node network | not-goal | - | Not planned |
| Texture painting / images | Image textures, baking | not-goal | - | Not planned |
| Viewport shading | Solid / Material / Rendered (EEVEE) | native | GUI wang-gui GPU viewport (Metal/DX12/OpenGL) + orbit/zoom/pan/part selection | Interactive human GUI |
| Headless previews | bpy.ops.render.render() | native | zero-GPU orthographic Z-buffer Gouraud renderer (PNG, iso/front/quad) + MCP image block | Fast, deterministic, no GPU dependency |
| Raytracing / Cycles / path tracing | Cycles CPU/GPU, denoising | not-goal | - | Software rasterizer is explicitly not a raytracer |
| EEVEE / realtime PBR | EEVEE Next | not-goal | - | GUI is a CAD-style viewer, not a game renderer |
| Compositor / color management | Compositor nodes, OCIO/AgX | not-goal | - | Not planned |
| Rigging / armatures / skinning | Armature, bones, weight paint | native | rig.json joints/sockets + rig build/check/import + GLB skin/pose/retarget | No interactive weight paint brush |
| Keyframe animation / NLA | Timeline, fcurves, constraints | partial | anim bake/preview/check + 3 glTF clips on anime heroine showcase | No graph editor/NLA UI or IK constraints |
| Physics / cloth / fluid / particles | Rigid body, Mantaflow, Geometry Nodes sims | partial | cloth/hair part tags + capsule colliders in rig.json for runtime sim | Simulation runs in BlackEngine/game engines |
| Grease Pencil / 2D animation | Grease Pencil | not-goal | - | Out of scope |
| Video Sequence Editor | VSE editing and rendering | not-goal | - | Out of scope |
| Audio / Video editing | Sequencer strips, audio | not-goal | - | Out of scope |
| Scripting API | Python bpy (in-process) | native | vbuilder-pipe DSL + pure-Wang modules; native .wang plugins hot-reload per call | No Python runtime installed |
| Plugin system | Python add-ons | native | OpenIDEA-inspired .wang / WASM plugins, capability consent ledger, git/HTTP install | 4 bundled Blender-style add-ons + plugin install/update/uninstall + enable/disable |
| Blender add-on parity | Bevel Kit / Auto LOD / Character generator / Modifier presets | native | vbuilder addon list|info|run|catalog: quick_hardsurface, blender_lod_chain, blender_character_sockets, blender_modifier_stack | Native .wang hot-reload add-ons with hotkeys, panels, templates and MCP tools |
| Agent CLI | blender --background --python script.py | native | eval/verify/trace/inspect/convert/patch/session/plugin/addon --json; deterministic exit codes + schemas | First-class headless contract |
| Agent MCP | third-party bridges | native | built-in stdio MCP (NDJSON), scene_state, precise patch, addon_* + plugin tools + contributed mcpTools | Native, no bridge process |
| Precise modification | bpy.data lookup by name / fragile scripts | native | semantic locators (let/part/stage/check/line) + base_rev CAS + exact diff + GUI line hints | UI shows exact file:line and locator JSON to change |
| Human ↔ agent coexistence | file save conflicts / manual merge | native | session rev + sha256 + NDJSON journal; GUI live reload shows rev/actor; E_CONFLICT on stale patch | Designed for shared editing |
| Geometry verification | manual/manifold add-on | native | finite, degenerate, watertight, non-manifold, consistent winding, volume, genus, components, mesh_hash, check rules | Strict gate before any export write |
| Pipeline debugging | modifier stack toggles | native | trace --until-stage / --dump-dir; per-stage bbox/volume/watertight/mesh_hash | Bisect geometry defects deterministically |
| Version control friendliness | .blend binary diff | native | plain-text .vbuilder scripts + JSON manifests/journals | git diff / git review of geometry changes |
| Import / Export | glTF, OBJ, FBX, STL, PLY, USD, .blend | partial | glTF 2.0 GLB, OBJ, STL, PLY in/out | No FBX/USD/.blend; GLB targets BlackEngine/Unity/Unreal/Godot/Blender |
| Engine coordinate presets | manual axis/scale/forward/export settings | native | --target blackengine|unity|ue5 --profile character|level_tile + auto winding/pivot/manifest | glTF 2.0 RH Y-up meters canonical; one flag solves axes, units, handedness |
| Human character blockout | manual primitive assembly / MakeHuman | native | vbuilder asset human --height 180 (8-head parts + named sockets) | Feet at Z=0, +Y forward, root/head/hand/foot sockets for rig & weapon attachment |
| Level-design modular kit | manual tile modeling + snap settings | native | vbuilder asset tilekit --grid 200 (floor/wall/corner/pillar/doorframe/ramp) | Exact grid boundaries, floor top at Z=0, origin pivot for snapping |
| Units / scale | metric/imperial + unit scale | native | units(m|cm|mm), --export-scale, asset.extras.unit_scale | Deterministic conversion |
| Scale / performance | C++/Python hybrid, heavy scenes | partial | pure-Wang native AOT; O(n²)-ish BSP CSG; 10k tris render ~127 ms | Fine for CAD-scale parametric parts; not million-poly scanned meshes |

Intent: replace Blender for deterministic, code-driven parametric CAD-mesh asset creation,
human GUI inspection + agent loops; leave sculpting/animation/raytracing/video to DCCs.

## Bundled Blender-style add-ons

Installed under `examples/addons/` as native `.wang` hot-reload add-ons (pending explicit grants via `vbuilder plugin grant <id> script:eval,log`):

| Add-on | Category | Panel | Hotkey | Command |
|---|---|---|---|---|
| `quick_hardsurface` | Add Mesh | Modifiers | Ctrl+Shift+B | `quick_hardsurface.make` |
| `blender_lod_chain` | Optimization | Game Assets | Ctrl+Alt+L | `blender_lod_chain.make` |
| `blender_character_sockets` | Character | Game Assets | Ctrl+Shift+C | `blender_character_sockets.make` |
| `blender_modifier_stack` | Modifiers | Modifiers | Ctrl+Shift+M | `blender_modifier_stack.make` |

Run with `vbuilder addon run <id> --args '{"width":80}' --json` or via MCP `addon_run`; each generated `.vbuilder` script is verified watertight before being returned.
