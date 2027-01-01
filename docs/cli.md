# vbuilder CLI Reference

For machined panels and fittings, save the following as `build/trim.vbuilder` and run `vbuilder-cli verify build/trim.vbuilder --scene --json`.

```vbuilder
units("mm")
part "case" = panel_profile([(0,0),(24,0),(24,18),(0,18)],[(1,0),(0,1),(0,5),(1,6),(3,6),(4,5),(4,4)])
part "bezel" = ring_profile([(4,0),(6,0),(6,1),(5.5,1.5),(4,1.5)],64) |> translate(12,9,4)
```

Run `vbuilder-cli delivery surfaces MODEL.glb --json` for [BlackEngine-PBR delivery](delivery.md#blackengine-材质交接). It reads the material table and primitive bindings from a static or skinned GLB. Check `ok` before passing the result to `LoadConfig`. Invalid factors or indices return `E_SURFACE`.

Use `verify` to check a [multires](spec.md#multiresolution-sculpting) sculpt script. Use `agent apply` with a [mesh.multires plan](agent.md#multiresolution-sculpting) to keep the finer levels editable or project selected vertices onto a reference mesh.

Apply [ellipsoid corner normals](face-attributes.md#椭球引导) using `agent apply`, inspect the saved rest pose with `agent viewport` and export it with `agent export-static`.

`vbuilder-cli gui examples/characters/lune.vbuilder --face-light examples/characters/lune.face-light.json` opens cel mode. The editor and `agent viewport` accept the same [face light file](agent.md#face-light). To export the angle thresholds, pass the parsed object as `profile` in [agent texture](texture-tools.md#脸部转光贴图) with `channel:"face_light"`.

`vbuilder-cli gui examples/characters/noon.vproject --viewport-pbr examples/characters/noon.viewport.json` opens Material mode with the [desktop lighting controls](studio.md#gpu-视口). The native editor accepts the same option. Supply one JSON object up to 16 KiB. An explicit shading mode must be `material`.

Use `agent viewport MODEL --shading material|studio|solid|wire|cel --dry-run --json` to select the desktop shading mode. Only Material accepts `--viewport-pbr`. Set `--width` and `--height` independently from 64 through 4096 px. To require hardware rendering use `--device gpu` and check the reported backend.

For scene lighting try `vbuilder-cli agent viewport examples/noon.patrol.timeline.json --frame 120 --shot-camera --viewport-pbr examples/levels/meridian.viewport.json --device gpu --dry-run --json`. Compare `viewport_gpu.probe_rays`, `indirect_pixels` and `fog_pixels` with the same view at zero probe and fog strength.

Run `vbuilder-cli agent viewport examples/noon.patrol.timeline.json --frame 120 --actor keeper --yaw 90 --viewport-pbr examples/characters/noon.viewport.json --device gpu --dry-run --json` to [measure visibility without a window](agent.md#material-viewport). Use `-o NEW.png` in place of `--dry-run` for local output.

Replace the free camera options with `--shot-camera` to use the [cut and follow track](scene-timeline.md#shot-viewport) on a linked shot. This excludes `--yaw`, `--pitch`, `--zoom` and `--ortho`.

For [visibility over time](agent.md#visibility-over-time), replace `--frame 120` with `--range 0,288 --step 6`. Keep `--dry-run`. The last frame is always included.

**[Production](production.md)** — `production prepare RECIPE -o NEW_DIR`, `production deliver PROOF_DIR --review FILE -o NEW_DIR`, `production verify PACKAGE_DIR --expect-sha256 SHA`. Add `--json` for machine output. A proof is not an approval. Failed directories without a final receipt must not be consumed.

**[Shot sheets and H.264 MP4](film.md)** — `vbuilder-cli film spec|init|check|jobs|sample|particles|particle-cache|audit|frame|reel|render|assemble|verify`.
[Particle FX](film.md#particle-fx): `film particles FILE --frame N`, `film audit FILE --max-particles N --max-particle-pixels N`, `film particle-cache FILE --preview first.png --expect-source SHA -o NEW.particles.jsonl`.

Use `film check` for `revision_sha256`, `sample` for actor transforms and projections, `audit` for landmark checks, then `frame --frame 0 -o first.png`. After review, `film render CUT --expect-source SHA --preview first.png -o NEW.mp4`; `timeline render PROJECT.vproject` with MP4 output uses the same contract. `film verify FILE.mp4 [--against CUT] [--expect-sha256 HEX]` inspects the AVC index, access units and file hash without decoding. Read-only MCP tool: `film`.

**[Video strips](film.md#non-destructive-strip-editing)**: inspect `vbuilder-cli film sequence CUT.sequence.json --frame 0 --json`; publish via `film splice CUT.sequence.json --expect-source REV -o NEW.mp4 --json`.

**[Drawing animation](film.md#animated-ink)**: `vbuilder-cli film ink examples/ink.film.json --frame 12 --json` samples visible vector strokes without writing files.

`vbuilder-cli compare blender|maya|plugins [--json]` reports [workflow coverage](blender-replacement.md) and related test paths. Choose one inventory. `counts.not_native` includes partial plus missing areas. `area_percent` uses only the selected inventory.

**[Panel insets](spec.md#even-panel-insets)**: `vbuilder-cli eval examples/panel_inset.vbuilder --json`. Use an Agent `mesh.inset_faces` plan with `thickness` for linked skin and morph data.

Use `agent apply` with [`groom.build` and `groom.paint`](agent.md#scalp-grooming), then `agent inspect` to retrieve `parts[].groom.settings`. Use `groom.detach` to retain just the generated mesh and its binding.

Set `units("ft")` or `units("in")` at the start of a scene. Use `feet(x)` and `inches(x)` for [mixed dimensions](spec.md#2-files-units-and-coordinates). The `export --units` and `agent import --unit` overrides also accept `ft` and `in`. Skinned GLB imports with a vbuilder skin map infer the author unit from the scale.

In an `agent apply` plan, [loft two boundaries](agent.md#profile-loft) with `mesh.loft` and check `loft_segments` in the receipt.

For a scripted sleeve or collar, save the [hollow profile](spec.md#hollow-profiles) as `build/cuff.vbuilder` and run `vbuilder-cli verify build/cuff.vbuilder --json`. This `profile_loft` uses `wall=0.2` cm. The example produces 384 triangles with zero boundary edges and an open bore.

Use `uv.pack` with [`lock_groups` and `keep_overlap`](uv-tools.md#uv-锁定组) in an `agent apply` plan to preserve chart placement inside a group.

**[UDIM layout](uv-tools.md#udim)**: use `agent spec --json` → `uv_udim`, then pass the same `tiles` to `uv.pack` and `agent probe --uv`.

**[Skin repair](agent.md)**: use `skin.hammer` in an `agent apply` plan for a damaged vertex patch with an intact boundary.

**[XYZ rotation filtering](curve-edit.md)**: `anim curve-edit CURVE.json OPS.json --out FILE --json` accepts `[{"op":"euler_filter","channels":["rx","ry","rz"]}]`. For timeline tracks use Agent `anim.unwrap` with `joint_xyz:true`.

Open an editable mix with `vbuilder HERO.vproject --performance TAKE.performance.json --time 2.5`. The animation workspace starts paused at that second. Use one of `--anim`, `--timeline` or `--performance`. Capture JSON for a performance includes the recipe path in `performance`, its `layers` count, `frame` and `bank_sha256`.

For an explicit timeline, `--model HERO.vproject` resolves the active scene, binding and art review. Omit `--binding` and use a JSON take as the first argument. Passing a project as the take itself continues to select its linked timeline.

MCP `motion_compose` takes `project` and either `list:true` or an inline `recipe` object with optional `out`. Compare `project_revision`, `bank_sha256` and `timeline_sha256` when promoting a preview. The [walkthrough](ANIMATION.md#compose-a-performance) includes sampling and export.

`timeline check`, `sample` and `bake` read [graph tracks](timeline.md) directly. No conversion flag is needed for per-axis step, linear or Bézier keys. Check frames on both sides of a held key.
The same commands honor sliced strips' source phase, fade windows and exclusive end frames.

**[Anchored UV sewing](agent.md#anchored-uv-sewing)**: inspect `agent spec --json` → `uv_stitch`, then use `agent apply --dry-run` with a pinned plan.

**[Surface scatter](spec.md#surface-scatter)**: `vbuilder-cli eval examples/scatter.vbuilder --json`. To query individual placement transforms, dry-run a [model.scatter plan](agent.md#surface-scatter) with `transforms:true`.

Preview a [geometry field](agent.md#geometry-fields) with `agent apply examples/scatter.vbuilder --plan build/pleats.json --dry-run --json`. Set `device` to `gpu` in the operation to require hardware.

For [face extrusion](agent.md#face-extrusion) use `examples/cornice.field.json` with a scalar height. The reported device evaluates the graph. The topology backend stitches the resulting mesh.

[Draw an equipment badge](agent.md#ink-relief) with `model.ink`, `mode:"relief"` in an Agent plan. Choose the GLB parts with `agent export-static FILE --parts '["left_plate","badge"]' -o NEW.glb`.

For [outline lettering](agent.md#outline-lettering), pin a local TrueType, CFF 1 or CFF2 font, optionally choose `font.layout:"auto"` for HarfBuzz shaping and run `agent apply MODEL --plan build/label.json --dry-run --json`. Inspect the hole count and actual width before committing the label.

Curves → Lettering → Copy label supplies the operation for the plan. A valid preview adds `lettering` and `lettering_result` to the Studio context.

Enable Split layers for separate materials and drawing planes. Use Render → Grease → Copy relief to get a complete operation for the active frame. The film sampler and the CLI respect the same [per-frame gaps](film.md#animated-ink).

Use the same operation with [multi-input graphs](agent.md#geometry-graphs). Choose a stage by changing `graph.output` before a dry run.
Studio **Curves → Fields → Copy field** gives the operation for the plan’s `ops` array.

**[Bend a mesh](spec.md#curve-deformation)**: `vbuilder-cli eval examples/curve_deform.vbuilder --json`. For selected vertices use an Agent plan with `mesh.curve_deform`.

For branching solids, request `model.remesh` with `"method":"branch"` in `agent apply`. Check `split_strips` and the guide indices in `ring_ranges` before binding.

For a limb or hollow cuff, use `agent apply` with `"method":"limb"` on a single `model.remesh` source and inspect `joint_ring`. Use `agent apply` with [model.remesh](agent.md#solid-remesh), `"flow":4` and optional `bend_zones` to compare joint pole counts before binding.

**[Adaptive sculpt](agent.md#adaptive-sculpt)**: use `mesh.dyntopo` (optional `"collapse_ratio":0.35` to contract short edges; add `paired_collapse:true` for symmetry) or `model.remesh` for a voxel / quad / field (QEF signed-distance dual contouring) copy with `agent apply FILE --plan PLAN --dry-run --json`, or run `eval` on a script containing `box(8,8,8) |> refine(2,passes=2)`.

**[Graph factors](agent.md#bake-graph-factors)**: use `agent apply FILE --plan PLAN.json --dry-run` with `material.bake_pbr`; check `detail.set`, `detail.excluded` and `detail.samples` before writing a new project.

To convert linear Rec.709 into ACEScg use `--look examples/aces-linear.look.json --ocio examples/aces-linear.ocio`. See [OCIO profiles](agent.md#ocio-profiles). Use `--look examples/twilight.look.json` for an ordered shader grade with warm highlights and cool shadows. Use `--lut examples/visor-grade.cube` on `agent look` to apply a display grade to the beauty pass. The result reports `lut_sha256`.

Use [Send to Unreal](delivery.md#send-to-unreal) for a local editor transfer. `-ValidateOnly` checks a staged FBX without contacting Unreal.

The optional [FFmpeg 7 provider](film.md#attach-encoded-aac) enables `--audio-codec aac` on `film mux` with WAV/FLAC and on `film composite` with active audio. Use the same option in preview and publication. Trim is automatic and offsets are unavailable.

[`film mux VIDEO.mp4 --audio INPUT.aac [--priming 1024 --tail N] [--expect-source SHA -o NEW.mp4]`](film.md#attach-encoded-aac) uses wang-av for all-IDR High 4.1 and 48 kHz AAC-LC. `film audio` and `film verify` inspect packets without decoding.

[`film mux VIDEO.mp4 --audio INPUT.wav|.flac [--offset FRAMES] [--expect-source SHA -o NEW.mp4]`](film.md#attach-a-pcm-soundtrack) attaches PCM audio. `film audio MOVIE.mp4 [--expect-source SHA -o NEW.wav]` inspects or extracts it.

[`film composite FILE.sequence.json [--frame N] [--device auto|gpu|cpu] [--expect-source SHA -o NEW.mp4]`](film.md#composite-overlays) previews or publishes a layered edit. Use portable AVC, wang-av VP8 WebM, optional FFmpeg 7 VP9 WebM or system-decodable MP4 with a matching frame clock. GPU dispatch uses Metal or D3D11 compute. Active WAV (including IMA and Microsoft ADPCM), FLAC, M4A or MP4 audio strips require MP4 output. Silent output may also end in `.webm`, `.avi` or `.mov`. MCP supports inspection only.

In level kit arguments use [mesh fixture collision](game-assets.md#fixtures) to keep door openings traversable. The `collision` option also applies to level link fixtures.

Inspect a portable AVC, system MP4, wang-av VP8 WebM, optional FFmpeg 7 VP9 WebM, GIF or RGB AVI frame with [`film decode FILE --frame N --json`](film.md#decode-a-frame). Add `--expect-source SHA -o NEW.png` for a revision-checked PNG.

For refractive caustics set `"photons":16384` in a beauty look such as `examples/glass.look.json`. Check `photons_stored` in the result.

Run `vbuilder-cli spec core --json` to inspect the `curve_tube` keywords. Save the [elliptical sweep example](spec.md#paths-array-and-studio-appearance) as `build/lock.vbuilder`, then run `vbuilder-cli verify build/lock.vbuilder --json` to check the capped mesh. Inspect the silhouette from several angles after changing `aspect`, `roll`, `twist` or `widths`.

**[Look rendering](agent.md#look-and-brush)**: `vbuilder-cli agent look examples/curve_studio.vbuilder --look examples/curve_studio.look.json -o build/curve.png --json`. Use `--look examples/lens.look.json` on the same model for perspective and depth of field, or `--look examples/glass.look.json` for refractive glass on a hardware GPU. The example evaluates `curve_tube`, `curve_array` and `nurbs_patch`. Use `--dry-run` instead of `-o` for pixel and ray metrics without writing a file. For strict GPU tracing (Windows D3D11 or macOS arm64 Metal) use `--look examples/gpu.look.json` and inspect `result.device`, `result.gpu_name`, `result.dispatches` and `result.post_dispatches`. See `agent spec --json` → `result.look.gpu_limits` for UHD budgets.

**[Agent repair protocol](agent.md)** — `vbuilder-cli agent spec|devices|import|inspect|context|measure|probe|map|sample|validate|diff|apply|bake|export-uv|export-static|texture|look|graph|scene`.

Use [`agent scene`](agent.md#inspect-a-shot) with a linked timeline, `--frame N` or inclusive `--range A,B [--step N]`, optional `--actor ID --bone NAME`, `--tolerance-m N`, `--plan GRAPH.json` and `--expect-source SHA`. The MCP action accepts the graph inline.

`timeline scene rigid SHOT.timeline.json --plan MOTION.rigid.json [--expect-source SHA] [--expect-plan SHA] [-o NEW.timeline.json] --json` simulates [rigid props](scene-timeline.md#rigid-props). Omit the destination for a report with `stats.continuous_impacts` for fast linear motion. Preview a frame range with `agent scene` and the same plan.

With a [joint plan](scene-timeline.md#joint-motors), compare `stats.joints` against travel, drift and torque tolerances before saving the bake.

For [levels in a shot](game-assets.md#levels-in-a-shot), compare `agent scene` → `result.levels` with `timeline scene export` → `props[].level`. Match by zero-based `asset`.

Use `shape:"mesh"` with `mode:"static"` or `mode:"kinematic"` for [triangle contacts](scene-timeline.md#level-colliders) on a linked prop. For a thrown convex prop use `mode:"dynamic"` with 4–128 triangles.

Use `shape:"level"` with `mode:"static"` in a [rigid plan](scene-timeline.md#level-colliders). Check `levels[].boxes` in the bake report against the requested subset.

For [actor routes](scene-timeline.md#actor-routes), inspect `timeline scene compose` → `references[].waypoints`, then sample the actor root and attached props with `agent scene`. `--flatten` on compose writes the root correction as regular additive keys.

For [foot contacts](scene-timeline.md#foot-contacts) read `references[].contacts`. Probe each foot with `agent scene FILE --actor ID --bone NAME --range FIRST,LAST --json` across its contact window. With `sole_m`, confirm a nonzero `sole_samples` count on stairs and inspect `min_sole_gap_m`.

<a id="patrol"></a>
Inspect the [linked courtyard](game-assets.md#levels-in-a-shot) with `agent scene examples/noon.patrol.timeline.json --actor keeper --bone left_foot --frame 40 --json`. Export with `timeline scene export examples/noon.patrol.timeline.json -o build/patrol.cast.json --json`.
Use `agent inspect` to acquire the complete revision before any exact edit. A project may link
`--binding FILE.binding.json` in `project compose`; the same file can accompany `--model` on standalone
`timeline` commands. MCP tool `agent` accepts read operations and inline dry runs only.

`agent spec` → `binding_options.retarget_height` documents optional reference height in model units. Keep this value when moving a binding between projects with the same units; it is not the export scale.

[Shape edits](morph.md) use the Agent plan, not a new script dialect. Probe `--part NAME --shape NAME`;
sample evaluated weights at `--frame N`. `delivery audit FILE.glb --max-morph-targets N --max-morph-bytes N`
bounds per-primitive width and total decoded position/normal delta bytes.

[Surface queries](surface.md): `agent map FILE --source SRC --part DEST --surface JSON
(--vertices IDs | --range A,B | --region JSON | --all) [--axis x --origin N --frame F --offset N --limit N]`.
Use `unchanged_surface`, `strain` and `clearance` in plans or `validate --checks`.

[Editable skin import](skin-import.md): `agent import` or `project import` reads
a single-skin GLB or glTF. Start with `--dry-run`. Inspect the clip, reconstructed
vertices and sampled error. Only then write with `--expect-source SHA -o NEW.vproject`.
`agent bake FILE.vproject -o NEW.gltf` publishes a verified JSON + BIN pair;
`--allow-open` allows clean sheets in `agent bake` and `timeline bake`.

Pass `--paint-size 256` to `agent bake`, `agent export-static` or `agent export-uv` for a [verified PBR texture bake](agent.md#painted-delivery). Choose 32–1024 pixels per side.

Preview the same saved model with `agent viewport build/night.vproject --viewport-pbr examples/characters/noon.dial.viewport.json --device gpu --dry-run --json`. Use its actual output path.

The default **desktop** executable is `build/bin/vbuilder`. All headless commands below
use `build/bin/vbuilder-cli` (also `wang run src/main.wang -- ...`). They do not initialize
a window. The explicit `gui` launcher is the exception. Both binaries are pure AOT by default.

## Planning, history and direct editing

```text
project import MODEL.obj|MODEL.glb|MODEL.gltf --static [--buffers JSON] [--images JSON] [--object NAME] [--expect-source SHA] (--dry-run | -o NEW.vproject)
project status|check|build P [--only REL] [--out DIR] [--no-render] [--size WxH] [--view VIEW] [--gltf] [--textures] [--events]
project delivery-audit PATH [--expect-sha256 HASH] [--byte-limit N] [--json]
project build P --job ID [--continue-from CANCELED_ID]
project progress|cancel OUT_DIR ID
project locate P
project link P [--add-source REL|--add-scene REL] [--replace-source OLD NEW] [--entry REL] [--views REL --binding REL --timeline REL --review REL --preset NAME]
project migrate P
project snapshot|history|undo|redo P
project restore P [--revision HASH | --only REL --draft FILE.vbuilder]
project merge BASE --local LOCAL --remote REMOTE
project recover P [--apply]
project sync status|open|heartbeat|check|rebase|claim|release|close P [--window ID] [--ttl-ms N] [--token TOKEN] [--dirty]
agent context FILE [--material NAME --bounds JSON | --bone NAME --range A,B] [--offset N --limit N]
agent measure FILE --points JSON
agent probe FILE --rig JSON
agent probe FILE --part NAME [--component JSON | --uv JSON | --attributes JSON]
agent apply FILE --plan FILE [--expect-plan SHA] (--dry-run | -o NEW.vproject)
agent devices --json  # CPU availability, compatible GPU adapters and preferred index
agent look FILE --look FILE.json [--lut FILE.cube] [--ocio FILE.ocio] (--dry-run | -o NEW.png)
# In the look JSON, set frame_fill to 0.91 to centre the silhouette with a 9% total margin on its limiting axis.
agent texture FILE --part NAME --texture JSON [-o NEW.png]
agent export-uv|export-static FILE [--part NAME | --parts JSON] [--paint-size N] -o NEW.glb
assets index|find PROJECT [--type TYPE --name TEXT --source TEXT --tag TAG --state used|unused|missing|invalid --id ID --uses ID --used-by ID --offset N --limit N --thumbnail NEW.png]
views panels INPUT.png | register PLAN.json
views mask PLAN.json (--dry-run | --expect HASH -o NEW.png)
views fuse FILE [--grid 16..96] (--dry-run | --expect HASH -o NEW.vbuilder)
viewport render|inspect MODEL --view FILE.json [--expect-source SHA] [-o NEW.png]
geometry remesh FILE --part NAME [--part NAME --grid N --frame N] (--dry-run | --expect-source REV -o NEW.vbuilder)
geometry clearance FILE --part NAME --against OTHER [--min-gap N --first N --last N --step N]
geometry thickness FILE --part NAME [--min-thickness N --first N --last N --step N]
geometry self FILE --part NAME [--first N --last N --step N --substeps 0..64 --limit N]
delivery optimize FILE --settings JSON (--dry-run | --expect-source SHA -o NEW_DIR)
delivery pack FILE.delivery.json (--dry-run | --expect-source SHA -o NEW_DIR)
delivery verify-pack DIR/package.json
delivery losses FORMAT   (fbx adds skeletal FBX loss report fields)
delivery runtime lod FILE --distance D --coverage F [--current N]
delivery runtime material FILE --target unity|ue5|godot|blackengine
delivery runtime assemble FILE | delivery runtime losses FILE
delivery audit FILE --kind character|static|scene|animation|material
delivery budget MODEL [--proxy box|sphere|capsule] [--max-vertices N --max-triangles N --max-draw-batches N --max-vertex-bytes N --max-joint-samples N]
studio operations
studio ops [query | --id ID | --parity] [--context JSON]
studio layout reset|select|hide|show|dock|merge|show-defaults [--panel P --target T --side left|right|top|bottom --ratio F --layout L]
studio extensions FILE...
studio repro [--scene FILE.vbuilder --include-version --params JSON --log FILE.json] [--dry-run | --expect-source SHA -o NEW.repro.json]
studio audit locale|keymap|labels FILE
studio workspace
studio restore FILE
```

For a static JSON glTF, pass `--buffers '["models/asset.bin"]'` in external buffer order and optional `--images '["art/albedo.png"]'` in external image order. URI strings alone never authorize reads; each explicit image path must be a local PNG/JPEG whose basename matches the URI leaf and whose signature matches its extension. `--expect-source` binds the JSON, supplied BINs and supplied image hashes. Resolved images are copied into a new project-relative `<name>.textures/` folder and recorded in `meshImport.textures`; source paths are not stored in the manifest. The report `gltf_scene` preserves nodes, parent links, local/world matrices, material slots, shared mesh instance groups, unresolved images and loss counts; editable geometry remains world-space snapshots (not live instances). Without `--static`, GLB/glTF uses the skin importer. See [glTF scene analysis](gltf-scene.md).

Use `project recover` for interrupted history/materialization markers, job residues and temporary files (read-only by default; `--apply` cleans only validated committed intent markers). `project sync` manages cross-window leases, stale-base detection and single-writer claims; see [recovery and sync](recovery.md). `studio ops` queries the unified CLI/MCP/keymap/Agent operation registry; see [operations](operations.md).

[Geometry diagnostics](geometry.md), [surface binding](surface-bind.md) and [corner attributes](face-attributes.md) operate on independent revisions. `studio audit labels FILE.wang` reports literal translation gaps. [Asset index](assets.md) and [viewport diagnostics](viewport.md) are separate from [reference processing](view-tools.md). `--thumbnail` needs one mesh; `viewport inspect` returns the same view diagnostics without writing PNG. Use [extension preview](extensions.md) before installation and [sanitized reproduction](repro.md) for opt-in reports. Neither executes plugins.

Use `project build --dry-run` for the write plan. `--only` is a declared relative path: use its own output directory for a separate publication. `--textures` copies declared PNG files; it does not bind materials. See [project flow](project-flow.md) for collisions and incremental publishing. For link, migrate and changing history commands, preview with `--dry-run`, then pass `--expect-source SHA` from that preview. Link and migrate need `-o NEW.vproject` beside the original. Restore and merge need `-o NEW_DIR/NEW.vproject`. Undo/redo move the history cursor, not the live files.

Pass [inbetweens](morph.md#in-between-shapes) in `shape.configure` or `shape.set`, key the parent with `shape.key` and inspect the sampled weights via `agent sample`.

Build [`rig.modules`](agent.md#modular-control-rigs) via `agent apply`. Read `rig.control_rig` from `agent inspect`, then address the handle by `control` in `anim.control` or a body IK effector.

Use [`anim.body_ik`](agent.md#whole-body-ik) in `agent apply` for coupled reach targets and fixed contacts. Inspect each target's peak error, then use `agent bake` on the saved project.

Run [`cloth.bake`](agent.md#mesh-cloth) through `agent apply` on an animated project. Inspect `parts[].cloth_bake` and use `agent bake` to check all exported samples. `cloth.clear` removes unchanged bake targets. `cloth.detach` keeps the shapes and keys.

Use [`skin.delta_mush`](agent.md#delta-mush) with a part and `settings` to smooth posed geometry. `agent bake` checks every frame of filtered deliveries and reports the corrective target count.

Use `skin.blend` with a fraction in `value` for [dual quaternion skinning](agent.md#dual-quaternion-skinning). Export an animated GLB and keep its corrective morph channels.

Use `skin.layer` with `action:"mirror",from:"negative",all:true` to [mirror a stack](agent.md#weight-layers) using stored joint pairs.

Use `skin.layer` with `action:"mask"` in an Agent plan to paint [per-vertex layer masks](agent.md#weight-layers). `agent probe` returns mask values and effective blend factors for targeted vertices.

See [Agent editing](agent.md) for selectors and pinned retries, [budget estimates](delivery.md) for assumptions, and [Studio](studio.md) for editing a copy, locale coverage and portable controls.

Use `--texture '{"channel":"base","tile":1002,"size":512}'` to bake one UDIM tile. Include `graph` for [per-texel graph evaluation](texture-tools.md#udim). The Nodes workspace writes the same PNG. For editable weight corrections see [skin.layer](agent.md#weight-layers).

For [timed textures](texture-tools.md#flipbook) use `agent texture FILE --part shell --texture '{"channel":"base","time":0.25,"size":256,"sheet":{"columns":4,"frames":8,"fps":12}}' -o build/sheet.png --json`. Use a new output. `agent look` accepts `time` and a per-part `image_slot`.

## Reference images and reconstruction

```text
views inspect INPUT [--sections] [--json]
views sheet INPUT -o NEW.png
views build INPUT [--dry-run | -o NEW.vbuilder]
views compare INPUT --model SCENE.vbuilder|FILE.vproject [--focus PART] [-o NEW.png]
views texture INPUT --model SCENE.vbuilder|FILE.vproject [--atlas-size 512|1024|2048] [--dry-run | -o NEW.glb]
```

All accept `--json`, `--expect FINGERPRINT` and either a `.views.json` job or a front PNG with optional `--height-mm N` and `--side FILE.png` / `--back FILE.png`. For three equal columns use one PNG and `--triptych` instead. Compare/texture accept `--expect-model SHA256`. Build and texture require exactly one of dry-run and a new output. [Calibration, profile_loft, view provenance, local facial pins, reporting and limitations](views.md). No network model or automatic project changes. A static texture draft is **not** a rigged character.

## First-frame review and editor automation

The window-free editor regression is `pwsh -NoProfile -File scripts/test-editor-core.ps1`. It does not construct characters or output pictures. Use the executable `vbuilder-cli` with these commands, each accepting `--json`:

```text
review measure|check <file.review.json|project.vproject>
region probe SCENE --recipe BRUSH.json [--vertices] [--max-vertices N]
region apply SCENE --recipe BRUSH.json [--expect HASH] [--expect-source SHA256]
   [--max-vertices N] [--vertices] (--dry-run | -o NEW.vbuilder)
timeline check TAKE [--model SCENE]
timeline loop-audit FILE.vproject --parts JSON --position-m X --velocity-mps X [--vertex-limit N] [--json]
timeline sample TAKE [--model SCENE] [--time T | --frame F] [--since T] [--bone JOINT]
timeline key TAKE [--model SCENE] --frame F --bone JOINT (--axis x|y|z --degrees D | --erase)
   [--radius-frames R] [--expect-source SHA256] (--dry-run | -o NEW.timeline.json)
timeline render TAKE [--model SCENE] [--frame F] [--view studio|blackengine] [--size WxH] -o first.png
timeline render TAKE [--model SCENE] --sequence [--start F] [--end F] [--step N] -o DIR|NAME.gif
timeline bake TAKE [--model SCENE] -o FILE.glb|FILE.gltf|FILE.bvh|FILE.fbx [--events FILE.json]
delivery losses fbx [--json]
delivery audit FILE.glb [--max-triangles N] [--max-vertices N] [--max-primitives N] [--max-materials N]
   [--max-textures N] [--max-joints N] [--max-influences N] [--max-degenerate-uv N] [--max-bytes N] [--min-clips N]
delivery compare REFERENCE.png ACTUAL.png [--tolerance N] [--max-fraction F] [--max-mae F] [--max-delta N] [--heatmap FILE.png]
anim preview FILE.glb --anim CLIP --time T --view blackengine --size WxH --render FILE.png
```

- [First frame](art-review.md): one independent target and one candidate. `measure` tests input validity and reports discrepancies; `check` returns nonzero unless the visual decision is approved and current. `artReview` in a project is optional. Direct, unbound raw files do not inherit it.
- [Region](region.md): the recipe is a `sculpt_region` brush. Alternative inline flags: `--part`, `--center`, `--radius`, `--core`, `--mirror`, `--connected`, `--delta`, `--rotate`, `--scale`, `--inflate`, `--smooth`. Region rejections, including invalid input, use exit 1.
- [Timeline](timeline.md): TAKE is a timeline JSON or a project with `timeline`. With a project, the first scene is used unless overridden. A standalone take requires `--model` for bake/render. All operations accept `--rig humanoid|animal_humanoid`. Strip masks, event crossings and [IK](ik.md) are compiled in author space. Store key edits in a new document. Default render writes **one PNG**. Multi-frame output requires `--sequence` after review. GIF is a review animation, not an engine export.
- [Delivery](delivery.md): GLB budgets and PNG comparison check technical fidelity, not art direction. Threshold failure is an error. The BlackEngine profile uses a fixed orthographic camera, lighting and deformation normals; do not extrapolate its results to arbitrary games.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Success. |
| `1` | Runtime failure: script syntax/eval/check error, strict watertight gate failure, `verify` failed checks, `--set` unknown variable, inspect/convert input read failure, write/render failure, GUI launch failure. `--json` failures emit a clean JSON error/report with `ok:false`. |
| `2` | CLI usage error: unknown subcommand, unknown flag such as `--spp`, missing flag value, invalid `--size`/`--view`/`--format`/`--set`/`--until-stage`, unknown `spec` topic, missing positional file, too many positional files, `convert` without `-o`, `--preview` without `--render`. With `--json`, usage errors emit `{"schema":"vbuilder.report/1","ok":false,"error":{"code":"E_USAGE",...}}`. |

## Language & placement quick rules

- Line comments: `# ...` or `// ...` outside double-quoted strings (`d/2` division is unaffected).
- Optional numeric kwargs fall back to their documented defaults when omitted (`cylinder` `segments=32`,
  `sphere` `segments=32, rings=16`, `scale` `sx=1, sy=1, sz=1`, `cone` etc.); omitting a required kwarg
  fails with `E_ARGS: missing required argument '<name>'` instead of reading `0`.
- Primitive placement kwargs apply in order `rot -> z0 -> at`: `at=(x,y,z)` translates the primitive
  center by `(x,y,z)` (or places copies at each point when `at` is an array of positions, creating a
  multi-shell cutter). `cut(a, b)` is equivalent to subtracting `b` then `cut` sequentially.
- Default `eval` / `verify` without `--scene` uses only the last `part`; pass `--scene` for full assemblies.

## Global flags

| Flag | Meaning |
|---|---|
| `--json` | Emit machine-readable JSON instead of human text. Still prints JSON for `-q`/`--quiet`. |
| `-q`, `--quiet` | Suppress human text lines; `--json` still prints JSON. |

## 1. `vbuilder-cli spec [topic] [--json]`

Print the vbuilder-pipe specification. Topics: `core` (default, bare `vbuilder-cli spec`),
`materials`, `scene`, `cli`, `all`. Always headless, fast, exit 0, never opens a window. Bare
`vbuilder-cli spec` is the BlackEngine smoke test.

The topic may also be passed as `--topic T` or `--topic=T`.

`--json` emits schema `vbuilder.spec/1` with `language: "vbuilder-pipe"`,
`language_version: "0.1"`, `extension: ".vbuilder"`, `version: "0.2.4"`.

## 2. `vbuilder-cli eval [options] [script.vbuilder|-]`

Evaluate a `.vbuilder` script. Source: file positional, `--script TEXT` inline, or `-` / omitted
positional for stdin. Stdin reads lines via `Io.ReadLine()` until a blank line or EOF; input
must not contain blank lines — prefer a file or `--script` for multi-line scripts with blanks.

- Without `--scene`: exports/reports the last mesh (`s.last`).
- With `--scene`: uses all named `part` parts (`s.parts`).
- By default `eval` only prints per-part summary and writes files ONLY when `--out` or `--render`
  is given.

| Flag | Type / default | Meaning |
|---|---|---|
| `--script TEXT` | string | Inline script source (alternative to the file positional). |
| `--scene` | bool | Select all `part` parts. |
| `--strict` / `--no-strict` | default strict | Strict gate fails with `E_WATERTIGHT` exit 1 BEFORE writing any output files if any selected part has open/non-manifold edges. |
| `--out PATH`, `-o PATH` | repeatable | Mesh output: `.glb`, `.gltf`, `.fbx`, `.dae`, `.usda`, `.obj`, `.stl`, `.ply`. `.png` via `--out` is rejected with a hint to use `--render`. |
| `--render PATH.png` | path | Render a PNG preview. PNG is the only encoder: any other extension (`.jpg`, `.webp`, …) fails with exit 1 `E_RENDER_EXT` and writes nothing. |
| `--size WxH` | `1200x900` | Preview resolution. |
| `--width N`, `--height N` | int | Preview resolution; used alongside or instead of `--size WxH`. |
| `--view` | `iso` | One of `iso`, `front`, `back`, `left`, `right`, `top`, `bottom`, `quad`. Invalid value exits 2; never silently falls back. |
| `--shading` | `studio` | PNG only: `studio` preserves legacy shading, `cel` uses banded light, tinted contours and material highlights. Does not bake a style into the mesh. |
| `--preview` | bool | Sets size `400x300`; requires `--render PATH.png` else exit 2. |
| `--ascii` | bool | ASCII output for STL/PLY. |
| `--format glb\|gltf\|fbx\|dae\|usda\|obj\|stl\|ply` | — | Override output format from extension inference; unsupported formats like `3mf` exit 2. |
| `--set name=value` | repeatable | Override the first matching `let name = ...` binding RHS in source, preserving line numbers. Exits 1 `E_SET_UNKNOWN` if `name` has no matching `let` binding; malformed `name=value` exits 1 `E_SET_FORMAT`. Values are literal RHS expressions (numbers like `--set width=20`; tuples like `--set pos="(1,2,3)"`). |
| `--export-scale F` | number | Override export position multiplier `unit_scale`; default script `unit_scale`. |
| `--trace` | bool | Include `"stages"` trace array in JSON and stage lines in text; enables trace records. |
| `--until-stage N`, `--stage N` | int | Run pipe chains only through stage N. Stage 0 is the base primitive; stage k is after the k-th `|>`. |
| `--dump-dir DIR` | dir | Write intermediate stage `.obj` meshes and final quad PNG into `DIR`; implies `--trace`. |

## 3. `vbuilder-cli trace <file.vbuilder>|- [options]`

Run the script with stage trace enabled. Output includes an ordered `stages` array.

Stage element fields:

| Field | Type | Notes |
|---|---|---|
| `seq` | int | Stage sequence number. |
| `pipeline` | string | Pipeline / part identifier. |
| `stage` | int | Stage number: 0 base primitive/initial expression; k after k-th `|>`. |
| `op` | string | Operator / function name. |
| `args` | string | Argument summary. |
| `in_v` | int | Input vertex count. |
| `in_t` | int | Input triangle count. |
| `v` | int | Output vertex count. |
| `t` | int | Output triangle count. |
| `in_bbox_min` | string | Input bbox min as `"x,y,z"` string. |
| `mesh_hash` | string | Deterministic geometry hash. |
| `watertight` | bool | Output closed manifold. |
| `boundary_edges` | int | Output boundary edge count. |
| `volume` | number | Output volume, script units³. |
| `ms` | number | Elapsed milliseconds for the stage. |

| Flag | Meaning |
|---|---|
| `--script TEXT` | Inline script source (alternative to the file positional). |
| `--json` | Emit `vbuilder.report/1` JSON with `stages`. |
| `--scene` | Select all `part` parts. |
| `--strict` / `--no-strict` | **`trace` defaults to non-strict (`strict=false`) unless `--strict` is passed**, so broken intermediate pipelines can be traced and bisected. |
| `--until-stage N`, `--stage N` | Run only through stage N. |
| `--dump-dir DIR` | Write per-stage mesh `.obj` files and a final quad preview PNG into DIR; listed in `written`. |
| `--out PATH` | Repeatable mesh export. |
| `--set k=v` | Repeatable binding override (same semantics as `eval`). |
| `--size WxH`, `--width N`, `--height N` | Preview resolution for the dumped quad PNG. |
| `--view` | One of `iso`, `front`, `back`, `left`, `right`, `top`, `bottom`, `quad`. |

`trace` rejects `--render`, `--shading`, `--preview`, `--full`, `--quiet`/`-q`, `--ascii`, `--format`,
`--export-scale`, `--trace` with exit 2 (unknown/unsupported flag); do not pass them to
`trace`.

**Bisection workflow:** run `trace` → find the first stage where `boundary_edges` jumps > 0,
`watertight` turns false, or volume/bbox jumps unexpectedly → re-run `trace --until-stage k-1`
or export that stage with `-o` / `--dump-dir` and render the quad PNG.

## 4. `vbuilder-cli verify [--script TEXT] <file.vbuilder>|- [--json] [--scene] [--strict|--no-strict] [--set k=v]`

Run the script AND built-in geometry validation AND every script `check` assertion. Exits `0`
only if ALL pass; exits `1` on any failure with per-failure details and hints.

`verify` accepts only `--json`, `--scene`, `--strict` / `--no-strict`, `--set`, and
`--script TEXT`; it rejects `--out`, `--render`, `--dump-dir` and other export/render flags
with exit 2.

Built-in checks per selected part: finite coordinates (`finite`), zero degenerate triangles
(`degenerate == 0`), watertight closed manifold (`watertight` true / boundary edges 0 and
non-manifold edges 0), positive volume (`volume > 0`), non-empty mesh (`tris > 0`).

JSON schema `vbuilder.verify/1`:

| Field | Notes |
|---|---|
| `schema` | `"vbuilder.verify/1"`. |
| `ok` | bool. |
| `elapsed_ms` | number. |
| `unit` | string. |
| `mesh_hash` | Deterministic hash of the combined target mesh. |
| `parts` | Object mapping part name → diagnostics: `mesh_hash`, `watertight`, `volume`, `tris`, `boundary_edges`. |
| `stages` | Compact `{seq, pipeline, stage, op, v, t, watertight, mesh_hash}` array. |
| `checks` | Array of `{name, part, ok, expected, actual}`. Built-in checks carry the part name; script assertions carry the target or `"script"`. `expected`/`actual` are strings. |
| `warnings` | Array of `{code, part, message, hint}`. |
| `error` | Optional `{code, message, line, column, hint}` when the script itself failed to execute. |

`vbuilder.verify/1` is distinct from `vbuilder.report/1` used by `eval`/`trace`/`inspect`/
`convert`.

## 5. `vbuilder-cli inspect [options] <file>`

Read plain, gzip or Zstandard `.blend`/`.blend1` or `.glb`, `.obj`, `.stl`, `.ply` via `Formats.read_model` and output per-part diagnostics
(text lines or `--json` `vbuilder.report/1` with `inspected`, `all_watertight`,
`total_faces`, `total_verts`, `parts`).

`vbuilder-cli inspect FILE.blend --rig [--full] [--json]` evaluates saved armature poses without a mesh. Check `complete` and `unconverged`; `--full` includes armature-space joint frames. MCP `inspect` accepts `rig:true`.

For [Blender projects](blend.md), `vbuilder-cli inspect scene.blend --json` returns base mesh diagnostics, `blend` inventory and `W_BLEND_STATIC`; MCP `inspect` uses the same reader. Check `blend.armature_receipts[].receipt.ik_constraints` for endpoints and residuals, `bbone_segments` for segment mapping, and `blend.animation_nla[].animation_data.stack_timeline` for the whole mix. A converted strip alone is not evidence of a valid stack. No Blender installation, script execution or live scene evaluation.

| Flag | Meaning |
|---|---|
| `--json` | Emit report JSON. |
| `--full` | Add detailed topology fields (`weld_verts`, `edges`, `inconsistent_edges`, `boundary_loops`, `euler`, `degenerate`, `signed_volume`). |

Bad/unreadable file → exit 1 (with `--json`, `ok:false` error object). Note: imported GLB
from external sources may be triangle soup / non-indexed; `diagnose` welds vertices at a
`1e-5` tolerance before counting edges for watertightness.

## 6. `vbuilder-cli convert <input> -o <out> [options]`

Input is a `.vbuilder` script, a `.blend`/`.blend1` project (mesh snapshots), or `.glb`/`.obj`/`.stl`/`.ply` model. Repeatable `-o`/`--out`
outputs `.glb`, `.gltf`, `.fbx`, `.dae`, `.usda`, `.obj`, `.stl`, `.ply`, or `.png` (`.png` renders a preview instead of a mesh).
`convert` does NOT accept `--script`; script input is passed as the input file path. At least
one `-o` is required (exit 2 otherwise).

| Flag | Meaning |
|---|---|
| `--scene` | For script input: select all `part` parts. |
| `--strict` / `--no-strict` | Default strict true; fail on non-watertight before writing. |
| `--ascii` | ASCII STL/PLY. |
| `--json` | Emit report JSON. |
| `--size WxH` | Preview resolution for `.png`. |
| `--view V` | Preview view. |
| `--shading studio` or `--shading cel` | PNGs only. A GLB written in the same invocation retains the original PBR materials. |
| `--format glb\|gltf\|fbx\|dae\|usda\|obj\|stl\|ply` | Format override. |
| `--set k=v` | Binding override. |
| `--export-scale F` | Export scale override. |

Exits 2 if no `-o` given.

## 7. Desktop editor

```text
vbuilder [scene.vproject|file.vbuilder|model] [--preset camera|character|chibi|weapon|prop|level|bracket|flange|parts]
         [--lang ID] [--keymap ID] [--preferences] [--tool select|move|rotate|scale]
         [--run TRUSTED.wang] [--anim CLIP | --performance FILE.performance.json | --timeline FILE.timeline.json] [--time SECONDS] [--bones] [--no-reload]
         [--reference FILE.png|FILE.views.json [--overlay wipe|ghost|only|off]]
         [--shading studio|cel|material|solid|wire|blackengine] [--select NAME] [--ortho] [--no-grid]
         [--yaw D] [--pitch D] [--zoom F] [--tab 0..5] [--workspace modeling|level|uv|rig|animation|curves|sculpt|weights|nodes|render] [--ui-scale N]
         [--quad] [--no-quad] [--pane front|side|top|perspective] [--quad-maximize PANE] [--quad-restore]
         [--quad-bookmark NAME] [--quad-bookmark-restore NAME] [--viewport-cache] [--no-viewport-cache] [--no-viewport-gpu]
         [--agent-panel] [--capture OUT.bmp] [--capture-delay N] [--json] [--ui-map]
vbuilder-cli gui [file] [--gui-exe PATH] [--agent-panel] [--capture OUT.bmp] [--json] [--ui-map]
vbuilder-cli run TRUSTED.wang [eval options]
```

### Desktop handoff

`--agent-panel` opens the local Agent panel instead of onboarding (not with `--preferences`); it never copies automatically. `--ui-map` requires both `--capture OUT.bmp` and `--json`. The `vbuilder.gui.capture/1` receipt adds `glass_tint` (0–100) and `glass_layers` (blurred surfaces this frame); only on request it adds [`ui_map`](agent.md#desktop-context). The headless launcher forwards both switches. For component editing, `agent spec --json` includes [`loop_tools`](agent.md#loop-tools).

`viewport_gpu.residency` in desktop and Agent reports measures cumulative compute input transfers for this session. Check `uploaded_bytes` against `logical_bytes`. A repeated dispatch can reuse input without uploading any bytes. This excludes CPU preparation, GPU output, readback and display.

Desktop single-view rasterization prefers GPU unless `--no-viewport-gpu` is set. Capture JSON `viewport_gpu` reports the actual last backend, fallback reason, GPU frame count and submitted faces/tile references. Read `viewport_gpu.skinning` separately for animation and rig previews. Top-level `backend` describes window presentation only. [Limits](studio.md#gpu-viewport).

On Apple Silicon, orbiting, panning and wheel zoom in a single Studio, Solid or Cel viewport can use `metal-render` for indexed drawing and `metal-compute` for shading. Geometry, framing vertices and materials stay resident until the editor changes the document or geometry revision. The path applies to static documents with at least 12,000 triangles. In Cel, releasing the mouse also uses Metal at full viewport resolution. The first settled frame builds per-corner normals with a 45° crease. A vertex with more than 2,048 incident corners returns that revision to regular shading without dropping faces. Settled Studio and Solid views, ordinary captures, live edits, posed actors, solo selections and custom face-light or normal layers keep their regular renderer. Use `--no-viewport-cache` to disable retention.

After staging wang-gui with a normal macOS arm64 build, run the [benchmark](../scripts/bench-orbit.wang) under the desktop provider. The first invocation measures 4,096 × 2,160 drawing and readback with 2,359,297 triangles. The `--settle` run compares full-resolution Cel against the regular renderer and times 30 transitions between 2,048 × 1,080 and 4,096 × 2,160. The BMP run records 120 native window presentation intervals, including the editor interface. Use a new BMP output. Report initial upload separately.

```powershell
$w = & ./scripts/resolve-wang.ps1
& $w build-bin scripts/bench-orbit.wang --backend native --no-plugins -o build/orbit
& ./build/orbit/vbuilder
& ./build/orbit/vbuilder --settle
& ./build/orbit/vbuilder build/orbit/window.bmp
```

Use `--workspace uv` to inspect actual charts (select an existing UV-mapped part with `--select NAME`), or `--workspace rig` for bone inspection, pose and four-limb IK previews. See the [desktop workflows](studio.md).

### Cel preview without changing an export

Use `|> material("steel", npr_style="ink")` on individual parts. Choose `cel` (default), `flat`, `ink` or `halftone`. For an animated project, compare `agent viewport` at the same `--frame` with `--shading material` and `--shading cel`.

```powershell
vbuilder-cli eval hero.vbuilder --scene --view front --size 832x1620 --shading cel --render build/cel.png -o build/hero.glb
vbuilder-cli convert build/hero.glb --view iso --shading cel -o build/turn.png
```

For comparison, render the same source again with `--shading studio`, the same view and size, and a different PNG path. MCP `render` also accepts `"shading":"cel"`. In the editor use the **Cel** viewport segment or cycle with the default **Z** binding. Choose **Studio** to return. This is a live material-color approximation, not the texture-graph viewport, a baked outline shell or a guarantee of the downstream engine's lighting. Existing authored material extensions are not stripped. Headless PNGs use software rasterization; desktop and Agent GPU viewports resolve the color bands and ink in a second compute pass.

### Settings and data packs

First interactive launch opens the keymap chooser in Simplified Chinese. Tab cycles languages,
1–7 pick a preset and Enter saves. Open Settings (Ctrl+,) later to switch. A command-line
`--keymap` or a capture skips onboarding; `--preferences` explicitly opens it. The common-action
subsets are `vbuilder`, `blender`, `maya`, `max`, `cinema`, `unity` and `unreal`. The Blender preset
uses G/R/S, Shift+D, Num., F3 and middle-drag orbit / Shift+middle-drag pan. They are not
complete emulations. The navigation hints below describe the vbuilder preset.

```powershell
$vb = './build/bin/vbuilder-cli'
& $vb studio list --lang en --json
& $vb studio resolve --lang en --keymap blender --key G --label Layout --json
& $vb studio template locale --lang en | Set-Content -Encoding utf8 build/english.json
& $vb studio template keymap --lang en --keymap maya | Set-Content -Encoding utf8 build/layout.json
& $vb studio template motion --lang en | Set-Content -Encoding utf8 build/nod.json
& $vb studio install locale en-studio examples/studio/en-studio.json
& $vb studio install keymap artist examples/studio/artist.json
& $vb studio install motion greet examples/studio/greet.json
& $vb studio use --lang en-studio --keymap artist
& $vb studio check --json
& $vb studio remove motion greet
```

`list`, `resolve` and `check` do not persist overrides; `use` atomically saves preferences.
`template` prints a pack, not a status wrapper. Other operations return `vbuilder.studio/1`.
`check` exits 1 for invalid packs. The CLI reads a fresh snapshot each invocation.
`VBUILDER_HOME` overrides the user folder (%LOCALAPPDATA%/vbuilder or ~/.vbuilder).
The desktop watches locales/, keymaps/ and motions/ about every 900 ms, except for
captures and `--no-reload`. Either use Settings → Install JSON or install by CLI. IDs are
1–48 characters from A–Z, a–z, 0–9, _ and -. Existing files are never replaced by install.
Editing a file reloads it; a broken revision retains the last good one in memory. Removing
a file unloads it (active selections fall back to English, vbuilder or the first clip).
Built-ins are protected. See the [schemas](spec.md#studio-data-contracts),
[examples](../examples/studio/) and [中文操作手册](studio.md).

### Game interchange

```powershell
& $vb export examples/bracket.vbuilder --target godot --out build/bracket.gltf --json
& $vb convert examples/bracket.vbuilder -o build/prop.fbx -o build/prop.usda -o build/prop.dae
& $vb anim bake examples/characters/human_180.vbuilder --anim sprint_left -o build/sprint.bvh --json
& $vb anim bake examples/characters/human_180.vbuilder --anim walk,run -o build/hero.gltf --json
```

- Game targets: blackengine, unity, ue5, godot, gltf, blender and stl (STL output).
  `export` applies the pivot and returns `format`, `output_space`, `written` and a manifest by default.
  Target-native OBJ/STL/PLY differ from eval/convert's author axes. Other exports use RH Y-up meters.
- GLB and split glTF share positions, normals, optional UV and PBR data. Distribute the .bin in
  `written` beside the .gltf. The BIN basename uses ~HH for unsafe UTF-8 bytes, including ~.
  For split output, the writer stages both files before publishing the BIN followed by the JSON.
  These two renames are separate. If publishing the JSON fails, the writer attempts to restore
  the previous BIN. A remaining `.vbuilder-restore` holds that previous BIN. Check it against the
  JSON before retrying. A `.vbuilder-pending` file can belong to another export in progress.
- Static ASCII FBX 7.4, COLLADA 1.4.1 DAE and USDA are **static mesh subsets** with color and
  optional UV. No textures, material node graphs, cameras/lights, constraints, DCC round-trip
  or universal importer compatibility is implied.
- Skeletal FBX 7.4 ASCII is written by `anim bake ... --anim idle,walk -o out.fbx` and
  `timeline bake ... -o out.fbx`: hierarchy, bind pose, normalized skin weights, UV/base
  material factors and 1..32 named baked takes (fps/loop) are retained; textures, morph/shape
  keys, cameras, lights, constraints/IK rigs, material nodes and exact easing are not
  exported. See [fbx-skel](fbx-skel.md). `delivery losses fbx [--json]` returns the detailed
  `vbuilder.fbx.loss/1` report (`fields`, `retained`, `lost`, `unsupported`, nested
  `skeletal_fbx`) alongside legacy delivery `features`/`conditional`; MCP `fbx_losses`
  returns the same capability report.
- `anim bake`: GLB or split glTF for skinned animation (`.fbx` accepts 1..32 clips).
  BVH is motion-only (one clip, Y-up, centimeters, near 30 fps). A game-export .rig.json is
  only accepted for GLB/glTF.
  Mesh input: GLB/OBJ/STL/PLY plus read-only uncompressed Blender base meshes.

### Controls

- With no arguments the editor opens the camera scene (`--preset camera`). Existing projects can still load legacy `atelier` layers with their fitted rigs.
- **New** creates a project in a fresh directory;
  **Open** accepts a manifest, scene or mesh. Tab indices: Object, Modify, Log, .wang, View, Game.
- **Layout**: click to pick visible surfaces, left-drag orbit, right/middle-drag pan, wheel zoom.
  F fits; G toggles grid; Z cycles shading; / isolates; 1/3/7 snap front/right/top; 5 toggles projection.
  Esc returns from Focus, Motion or Script. Imported meshes are read-only.
  Click the metallic or roughness track to set that value. **Modify → Transform** moves
  along an axis or rotates/scales around the selection's bounding-box center.
  W/E/R activate the transform handles; drag an axis to preview. Ctrl snaps, Shift fine-tunes,
  Esc or right click cancels. Release commits one undoable stage. X/Y/Z then left/right
  also step the selection. Q returns to picking. Ctrl+D duplicates a named part; Ctrl+F searches.
- **Script**: F5 evaluates, Ctrl+Z/Y undo/redo, Ctrl+S saves. Ctrl+Shift+S saves to a new `.vbuilder` file without overwriting an existing file. Default Auto Save checks the last
  disk contents, evaluates after 1.2 s without edits and flushes on switch/exit. A valid edit
  atomically replaces its scene, not the manifest. Unsaved starters use `build/editor-*.vbuilder`.
  Invalid drafts or conflicts are kept in `build/recovery/draft-*.vbuilder`; reopen them with Open.
  Saved scripts follow external edits unless `--no-reload` is set. Dirty edits never auto-reload. View changes, animation and capture do not autosave a file.
- **Motion**: load the starter character or explicitly bind a standing Z-up humanoid. This is
  a procedural humanoid rig, not an importer for custom skeletons. Space plays/pauses; scrub or
  step by 1/30 s. B toggles the skeleton; the joint selector changes the highlighted track and key markers. The speed selector affects preview only.
  Choose a category, type a substring in Filter clips, scroll through pages and click to preview.
  Bake clip writes the selected format (click the format to cycle GLB/glTF/BVH).
  Bake all GLB writes the 128 built-ins plus installed clips to
  `<source>.animated.glb` (starter: `build/game/character.animated.glb`) with a joint, weight,
  quaternion and clip check. `--anim walk --time 0.28` opens a sampled pose, not playback.
- **Game**: choose target/profile/pivot and one of eight mesh formats; export the model plus `.asset.json`. A matching
  `.rig.json` next to a saved scene supplies the game exporter with authored rig/clip data.
- **Explicit Wang execution**: `--run`, the **.wang → Run trusted generator** action or
  `vbuilder-cli run` starts the selected Wang compiler with a script path as an argument.
  `VB_WANG_EXE` and then `WANG_EXE` take priority. Otherwise the runner checks absolute directories on PATH for the global compiler. For Finder launches it also supports the managed `WANG_PREFIX/current` location or `~/.local/bin/wang` on macOS.
  The program must print only a `.vbuilder` scene on stdout. The CLI evaluates in scene mode;
  desktop edits a generated copy. This runs real code: do not run untrusted files.
  See [studio_camera.wang](../examples/studio_camera.wang). Failures use `E_WANG`.
- **Capture**: save a native BMP then exit. `--json` reports `vbuilder.gui.capture/1`,
  including `ok, path, backend, parts, tris, workspace, shading, grid, perspective, language, keymap, preferences, tool` and, for a
  sampled pose, `clip, time, bones`. The CLI launcher checks `--gui-exe`, `VB_GUI_EXE`, then
  `build/bin/vbuilder` and the current directory. For full options use the desktop directly.

## 8. `vbuilder-cli mcp`

Start the pure Wang MCP stdio server. It uses JSON-RPC 2.0 with one JSON object per line (NDJSON). Closing stdin or sending a blank line exits cleanly. stdout carries only JSON.

`vbuilder-cli mcp --code-mode` advertises and accepts only `code_search` and `code_execute`. Plain `mcp` includes both alongside the existing tools.

See [docs/mcp.md](mcp.md) for the protocol, tool tables, result shapes and client configs.

### Hair guides

For [multisampled plates](../examples/characters/wanxi/README.md#对照-pdf-的局部视图), use `scripts/DetailViews.wang` with a view table such as `examples/characters/wanxi/hair-views.txt`. The extra column selects a per-axis sample grid for each image.

Generate solid ribbons or filaments with [GenerateHair.wang](../scripts/GenerateHair.wang). Its header includes a complete [guide](spec.md) example. Run these commands at the repository root with a new output name.

```powershell
$w = & ./scripts/resolve-wang.ps1
& $w build-bin scripts/GenerateHair.wang --backend native --no-plugins -o build/hair
& ./build/hair/vbuilder profile.json build/new-hair.vbuilder
```

Append a template path to regenerate matching blocks between `# @hair_locks GROUP` and `# @end_hair_locks`. Keep binding directives outside these blocks. Each group needs exactly one block. The helper checks the entire candidate scene for unique names, watertightness and positive volume before writing.

### Code Mode

For large scenes, use `vb.scene_state({path:input.path,compact:true,limit:32})` inside the program. Request another page with `offset` and `expect_sha256`.

Use `code search --name hair_generate` for editable guide groups. Add `stages:true` to the compact query to inspect the selected pipelines. [Motion programs](agent.md#retarget-edit-and-bake-a-take) can combine `vb.motion_sample`, `vb.motion_edit` and `vb.motion_bake`. Review the bake preview and repeat the request with `--commit TOKEN` to create a new GLB or timeline.

Inspect `code search --name hair_edit` to [style named locks](agent.md#style-selected-hair-guides) before generation. Preview the result with `code execute examples/code/wanxi-groom.vbcode --input-file build/hair-input.json --json` using an input object containing `guides` and optional `template`.

To [save both files](agent.md#save-an-editable-hair-copy), run `code execute examples/code/wanxi-groom-copy.vbcode --input-file build/style.json --json`. `vb.hair_open` reads the exact model and guide revision. Inspect `vb.hair_save` in the preview before repeating with `--commit TOKEN`.

For [body motion](agent.md#solve-body-motion-from-a-local-recording) use `code search --name body_capture` and `code search --name motion_solve`. Pass a local media request on macOS 14+ or provide a 3D capture as data via `--input-file`.

```text
vbuilder-cli code search [QUERY] [--limit N] [--offset N] --json
vbuilder-cli code search --name TOOL --json
vbuilder-cli code execute FILE [--input JSON | --input-file FILE] [--commit TOKEN] --json
vbuilder-cli code execute --code PROGRAM [--input JSON | --input-file FILE] [--commit TOKEN] --json
```

Use `--name` to inspect one method's argument schema. Program and input files use UTF-8. Pass program data as a JSON object through `--input` or `--input-file`. A source edit first returns a preview. Repeat the same program and input with `--commit` and the returned `commit_token` to apply the reviewed change. See [Code Mode examples and limits](agent.md#code-mode).

## 9. `version` and `help`

- `vbuilder-cli version` prints `vbuilder 0.6.0`, exit 0.
- `vbuilder-cli help` prints the built-in CLI usage text (commands and flags), exit 0; `vbuilder-cli spec` prints the language specification (`spec --help` is not needed).
- `vbuilder-cli spec` prints the full vbuilder-pipe specification (see §1).

## 10. Concrete examples

```powershell
# Bare spec smoke test (headless, exit 0)
./build/bin/vbuilder-cli spec

# 1. Verify a script with JSON report
./build/bin/vbuilder-cli verify examples/bracket.vbuilder --json

# 2. Evaluate last mesh, export GLB and render an iso preview
./build/bin/vbuilder-cli eval examples/bracket.vbuilder --out build/bracket.glb --render build/bracket.png --view iso

# 3. Multi-part scene: export every part together
./build/bin/vbuilder-cli eval examples/sphere_cone_stack.vbuilder --scene --out build/stack.glb --render build/stack.png --view quad

# 4. Batch variants via --set
./build/bin/vbuilder-cli eval examples/variants.vbuilder --set width=80 --set height=12 --out build/plate-80.glb
./build/bin/vbuilder-cli eval examples/variants.vbuilder --set width=100 --set height=16 --out build/plate-100.glb

# 5. Trace with stage dump directory
./build/bin/vbuilder-cli trace examples/flange.vbuilder --dump-dir build/trace-flange

# 6. Bisect a broken part at an earlier stage
./build/bin/vbuilder-cli trace examples/flange.vbuilder --until-stage 2 --out build/stage-2.stl

# 7. Inspect an exported model
./build/bin/vbuilder-cli inspect build/bracket.glb --full

# 8. Convert between mesh formats
./build/bin/vbuilder-cli convert build/bracket.glb -o build/bracket.stl -o build/bracket.obj

# 9. Render a quick ASCII-sized preview
./build/bin/vbuilder-cli eval examples/quad_plate.vbuilder --preview --render build/quad.png

# 10. Launch the native Metal/DX12 GUI (CLI forwards file, --capture, --ui-map and --agent-panel; --gui-exe selects the binary)
./build/bin/vbuilder-cli gui examples/flange.vbuilder

# Standalone GUI binary (--preset / --scene / --capture-delay / --yaw / --pitch / --zoom also supported)
./build/bin/vbuilder examples/flange.vbuilder --capture build/flange.bmp

# 11. MCP server over stdio (NDJSON)
./build/bin/vbuilder-cli mcp
```

## stdout / stderr behavior

- Success: human text goes to stdout; `--json` report goes to stdout.
- Failure: text error goes to stderr; `--json` error object goes to stdout.
- `eval`/`convert` write files only when `-o`/`--render` are given; `trace` writes only when
  `-o`/`--dump-dir` is given; `verify` writes no files. Each command rejects flags that do not
  belong to it (exit 2).
- Unknown flags and unsupported formats fail explicitly with exit 2; they are not silently
  ignored.

## 9. `vbuilder-cli fmt <file.vbuilder|-> [--check] [--write|-w] [--json]`

Pure Wang source formatter: CRLF→LF, strips trailing spaces, collapses blank runs, preserves
full-line and inline `#` comments, normalizes **4-space** indentation (`|>` continuation = +1 level,
continuation args inside pipes = +1 level), spaces after commas and around `|>` (strings untouched).
Idempotent; all 11 repo `examples/*.vbuilder` pass `fmt --check` unchanged.

- Default: prints formatted text to stdout.
- `--write` / `-w`: overwrites the target file (not applicable to `-` stdin).
- `--check`: exits `0` when already formatted, `1` when changes are needed (for CI/editor pre-commit).

## 10. `vbuilder-cli symbols <file.vbuilder|-> [--json]`

Pure syntax-only symbol extraction (does not evaluate geometry or trigger `E_MESH_EMPTY`).
Error-tolerant per statement: on documents with a syntax error in one statement, earlier valid
`let` and `part` symbols are still returned.

- Default output: `line:col kind name` per line.
- `--json`: `{"schema":"vbuilder.symbols/1","ok":bool,"symbols":[{"name","kind","line","col","text"}...]}` (1-based line/col).

## 11. `vbuilder-cli lsp [--stdio]`

Pure Wang LSP server over stdin/stdout using standard `Content-Length: N\r\n\r\n` framing
(incremental `Io.ReadChunk` byte reader, handles arbitrary chunk splits and UTF-8 multibyte boundaries).

Capabilities: `textDocumentSync` (Full=1, openClose), `completionProvider`, `hoverProvider`,
`documentSymbolProvider`, `definitionProvider`, `documentFormattingProvider`, `publishDiagnostics`
(on `didOpen` / `didChange`). Lifecycle: `initialize`, `initialized`, `shutdown` → `exit`
(exit code 0 after shutdown, 1 otherwise); unknown requests return JSON-RPC `-32601`.

### VS Code extension

Source in `editors/vscode/` (language id `vbuilder-pipe`, extension `.vbuilder` only so `.vb` is not hijacked from VB.NET).
Zero npm dependencies: talks to `vbuilder-cli lsp --stdio` and adds a "vbuilder: Open Current File in Native 3D Editor" command.

Build package (pure PowerShell 7, no `vsce`/npm/Python):
```powershell
pwsh -NoProfile -File ./scripts/build-vsix.ps1
# Produces build/vsix/vbuilder-0.2.4.vsix; install via:
code --install-extension ./build/vsix/vbuilder-0.2.4.vsix
```
Set `vbuilder.executablePath` in VS Code settings if `vbuilder` is not on `PATH` (point it at the pure AOT binary).

## 12. `vbuilder-cli project <init|import|compose|status|check|build>` (and `vbuilder-cli init` alias)

Pass a directory or a named file such as `props/hero.vproject` to init/status/check/build. [Project workflow and agent state](project-flow.md):

```text
project import skin.glb|skin.gltf [--buffers JSON] [--clip NAME | --clip-index I | --bind-only] [--fps N --unit mm --drop-appearance --tolerance-m F] (--dry-run | --expect-source SHA -o NEW.vproject) [--json]
project import FILE.blend|FILE.blend1 [--zstd-dict PATH --expect-dict SHA256] [-o NEW.vproject] [--scene NAME] [--collection NAME] [--object NAME ...] [--expect-source SHA256] [--dry-run] [--json]
project compose NEW.vproject --entry FILE.vbuilder [--name NAME] [--views FILE.views.json] [--timeline FILE.timeline.json] [--review FILE.review.json] [--dry-run] [--json]
project status [dir|FILE.vproject] [--check [--allow-open]] [--json]
```

For a Zstandard dictionary use `--zstd-dict PATH --dry-run`, then supply both `--expect-source SHA256` and `--expect-dict SHA256` from that report. Only the explicit local dictionary is used; neither inspect nor MCP looks one up. Check `modifiers[].evaluation_mode` and `shape_key_details[].eval_time` before accepting snapshots. Check Armature constraint receipts and NLA timeline time_map separately; neither implies full IK or NLA stack evaluation.

[Blender export](blend.md) uses `convert MODEL --scene --blend-template EMPTY.blend [--blend-binding RIG.json [--blend-timeline TAKE.json]] [--blend-shapes TARGETS.json] -o NEW.blend`. Use a trusted Blender 5.1–5.3 single-scene template. Use a matching linear binding on script inputs to edit the rest armature and vertex groups. A timeline can animate bones and named shape weights together. The output must be new. Omit `--format`.

[Blender import](blend.md) creates a new manifest and self-contained, editable sibling scene. Start with `--dry-run --json` to inventory exact selectors, topology issues and source SHA-256; no destination is required until committing. Use `--expect-source` to reject stale input. Repeated `--object` names form a union within the chosen scene and recursive collection. No overwrites. `project check`, `project status --check` and `project build` accept `--allow-open` for intentional manifold boundaries; strict by default. Other defects and explicit script checks still fail.

Compose creates just a fresh manifest with relative links; files can still be planned. Status inventories inputs without scene evaluation. Add --check for actual project verification. MCP project_status, views_inspect and views_compare are read-only. All views operations also accept a linked .vproject as INPUT; the project supplies its own model to compare/texture, so omit --model.

A directory initializes `project.vproject` (schema `vbuilder.project/1`). Directory lookup
prefers that file and falls back to legacy `vbuilder.project.json`. Source paths are
relative to the manifest directory. The desktop opens `activeScene` when set, otherwise the first scene or first model.
Test models fetched from external Releases are cached under `.cache/assets/` and never committed.

```powershell
# Scaffold a new project (8 files: manifest, model, scene, external.json, .gitignore, README, fetch script, screenshots/README)
vbuilder-cli project init my-asset --name MyAsset --json
# Short alias:
vbuilder-cli init my-asset

# Batch verify sources + sceneSources; --include-external also audits cached external models
# against min_faces / require_watertight from assets/external.json
vbuilder-cli project check my-asset --json
vbuilder-cli project check my-asset --include-external --json
# Audit against an arbitrary cache directory (also enables --include-external):
vbuilder-cli project check my-asset --external-dir .cache/assets --json

# Batch build to GLB + PNG preview (default outDir from manifest or <dir>/dist), re-inspects GLB round-trip
vbuilder-cli project build my-asset --out my-asset/dist --size 800x600 --json
vbuilder-cli project build my-asset --no-render --json
```

Exit codes & JSON errors:
- `0`: success (`"ok":true`).
- `1`: runtime/manifest/check/build failure (`E_EXISTS` on re-init without `--force`, `E_MANIFEST` missing/malformed manifest, `E_SCHEMA` unsupported schema, `E_CHECK` verification failed, `E_BUILD` build/round-trip failed). `--json` prints pure `vbuilder.project.*` JSON on **stdout** and a short `CODE: message` line on **stderr**.
- `2`: usage error (`E_USAGE`, e.g. unknown `project` subcommand).

## 13. External model fetcher: `scripts/fetch-assets.ps1`

Pure PowerShell 7 downloader for `vbuilder.assets/1` manifests (`assets/external.json` in this repo points to public GitHub Release `models-v1` in `neko233-com/vbuilder-open-library`).

```powershell
# Download all 5 test models (anime-character.glb, level-blockout.glb, stress-highpoly.glb, level-blockout.obj, open-sheet.obj)
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json

# Useful options:
#   -Manifest <path-or-url>  Local manifest, or remote https manifest
#   -CacheDir <dir>          Default .cache/assets (next to manifest's project root)
#   -Only <names-or-patterns>  Filter by item name/id (supports wildcards like 'anime-*')
#   -VerifyOnly              Never download; verify existing cache hashes and fail if missing/tampered
#   -Offline                 Never touch network; fail on uncached https items
#   -IncludeBundle           Also fetch bundle zip if manifest defines bundle
#   -Retries <N>             Max download attempts per item (default 3, backoff 1s/2s/...)
#   -TimeoutSec <sec>        Per-attempt HTTP timeout (default 120)
```

Every item downloads to a `.<pid>.part` file, verifies SHA-256 (and `bytes` when present), then atomically moves into cache. Cache hits skip network after hash check. Project-generated projects embed an identical `scripts/fetch-assets.ps1` (kept in sync by `scripts/check-repo-hygiene.ps1`).

### Path handling

Input scripts, project directories, and `-o` output paths accept both paths relative to the caller's current working directory and absolute paths outside it (including non-existent nested output directories). Path access temporarily pins the nearest existing parent directory as the sandbox root and restores the original cwd root afterwards.

## 12. `vbuilder-cli anim` and `vbuilder-cli rig`

Character animation without a DCC tool. Full naming spec and pipeline details:
[docs/ANIMATION.md](ANIMATION.md).

| Command | What it does |
|---|---|
| `anim compose HERO.vproject --list --json` | List the actor's resolved actions with source, exact name, duration, loop flag and track count. |
| `anim compose HERO.vproject RECIPE.json [-o NEW.timeline.json] [--json]` | Evaluate [ordered layers](spec.md#project-actions-and-layered-performances). Omit `-o` to preview. Output creation refuses existing files and detects changed inputs. |
| `anim compose TARGET.vproject TRANSFER.json --json` | [Use clips from another project](ANIMATION.md#transfer-a-project-action). Check mappings, omitted tracks, ankle contacts and source digests in the preview. |
| `anim names` / `anim list` | print 128 built-ins plus installed clips (name, length, loop/once, track count); `--json` adds rigs and the naming rule |
| `anim dynamics [INPUT] [--settings FILE] [--hair ID] [--cloth ID] [--surface-ccd] [--drift ID] -o NEW.vproject\|NEW.glb` | [Secondary motion](#secondary-motion): wind, costumes, hair and flying particles as portable skeletal keys. |
| `anim creature list` / `anim creature SPECIES [--motion ID] [--size MM] -o NEW.vproject\|NEW.glb\|motions.json` | [Rigged creatures](#rigged-creatures) with deformable meshes and editable actions. |
| `anim library search [QUERY] [--group ID] [--offset N --limit N]` | search all terms across IDs, labels, tags, rig, source or destination joints and loop/once. Omit group to include built-ins and local clips. Default limit 256, maximum 4096. |
| `anim library import FILE\|FOLDER\|URL [--fps N --buffers JSON] [--git\|--http] [--ref REF --path PATH] [--group ALIAS] [--sha256 HEX] [--expect-group OLD_HASH] [--dry-run]` | one [manifest](spec.md#motion-groups), a glTF/GLB or one set of BVH files per group. Preview before installing. Use the source SHA-256 to pin the input and the current **local** group SHA-256 to replace it. Default: create only. |
| `anim library add FILE --group ID --id CLIP [--name NAME --tags CSV --dry-run]` | append or create a group from a motion pack, timeline, BVH or character .vproject. Use the project for authored skeletons; bare timelines and BVH use a standard humanoid. Skeletal takes only; keep shape animation in the project. |
| `anim library map GROUP[/CLIP] --target RIG [--map FILE] [--partial] [--group NEW] [--dry-run]` | [Match joint names](#joint-mapping) against a humanoid, creature species or bound project. Preview first. Writing always needs a fresh group ID. |
| `anim library export GROUP -o NEW.json` | write the installed group to a new manifest, e.g. a repository's motions.json. Never overwrites a file. |
| `anim spec` | print the naming template plus category, length, playback and intent per clip; `--json` for machines |
| `anim bake <file.vbuilder> --rig humanoid\|animal_humanoid --height N --anim all\|idle,walk -o out.glb [--scene\|--last]` | eval the script, bind weights, write a skinned GLB with one animation per clip (or `.fbx` with 1..32 clips; see [fbx-skel](fbx-skel.md)) |
| `anim pose <file.vbuilder> --anim walk --time 0.4 --render out.png --view iso [--size WxH]` | CPU-skin one frame and render it with the built-in rasterizer (`--render` only accepts `.png`) |
| `anim retarget --anim walk,attack --from humanoid --to animal_humanoid [--height] --json` | report per-clip track mapping (`sourceTracks`, `targetTracks`, `mappedTracks`, `derivedTracks`) |
| `anim check <char.glb> [--require-core] [--json]` | validate a skinned GLB: joint mapping coverage, channel/sampler bounds, weight sums, quaternion norms, required clip coverage (`schema vbuilder.check/1`); exit 3 when required clips are missing |
| `anim inject <char.glb> [-o out.glb] [--anim all\|idle,walk] [--keep-existing] [--json]` | retarget the built-in library onto an imported skeleton, keeping its mesh/skin/hierarchy intact (`schema vbuilder.inject/1`) |
| `anim preview <char.glb> [--anim walk] [--time 0.3] --render out.png [--view iso] [--size WxH]` | CPU linear-blend-skin one frame of the file's own animation and render it; `--anim` omitted = bind pose (`schema vbuilder.preview/1`) |
| `rig list` | list rig kinds and bone counts |
| `rig info [--rig humanoid\|animal_humanoid] [--height 1800] [--json]` | bone names, parent indices and head/tail positions (`schema vbuilder.rig/1`) |

```powershell
./build/bin/vbuilder-cli anim spec
./build/bin/vbuilder-cli anim library import examples/motions/motions.json --group blue --json
./build/bin/vbuilder-cli anim library search "acting head" --group blue --json
./build/bin/vbuilder-cli anim library add examples/characters/lune.timeline.json --group mine --id routine --tags dance,stage
./build/bin/vbuilder-cli anim bake examples/characters/lune.vbuilder --scene --anim blue/look_back,mine/routine -o build/show.glb
./build/bin/vbuilder-cli anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o build/hero.glb --scene
./build/bin/vbuilder-cli anim pose examples/beastfolk_scout.vbuilder --rig animal_humanoid --height 1700 --anim run --time 0.3 --render build/beast_run.png --view iso
./build/bin/vbuilder-cli anim retarget --anim walk,attack,death --from humanoid --to animal_humanoid --json
./build/bin/vbuilder-cli anim check demo/models/hero-champion.glb --require-core --json
./build/bin/vbuilder-cli anim inject hero.glb -o hero-rigged.glb --anim all --json
./build/bin/vbuilder-cli anim preview hero-rigged.glb --anim walk --time 0.3 --render build/walk.png
```

### Secondary motion

```powershell
& $cli anim dynamics list --json
& $cli anim dynamics examples/characters/ribbon.vbuilder --settings examples/characters/ribbon.json --motion rest -o build/ribbon.vproject --json
& $cli anim dynamics --settings examples/characters/summer-breeze.json -o build/summer.vproject
& $cli anim dynamics --hair braid --color chestnut --cloth scarf --fabric silk --drift petal --wind -1,2,0.6 --motion run -o build/silk.glb --json
& $cli anim dynamics build/fly.vproject --drift feather --count 32 --seed 123 -o build/feathers.vproject
```

Without input, start with Lune. A new hairstyle replaces the starter curtain and can recolor the fringe. With a `.vbuilder` or `.vproject`, append layers instead of erasing existing geometry. Input mesh and joint names must not collide with generated names. Use named joints `head` for hair, `chest` for a cape, `neck` for scarves and `hips` for a skirt. Drift only requires a root. Unbound scenes use the fitted humanoid. A new project must be beside its source project; no overwrites.

To rebind an existing mesh, edit `guides[].points` in the [ribbon recipe](../examples/characters/ribbon.json). Re-run on the original asset with a fresh output name. Inspect `stats.rebound_vertices` and the contact metrics.

For triangle-mesh continuous self-collision between linear morph samples,
`vbuilder-cli cloth-tri-ccd --a0 FILE.json --a1 FILE.json [--b0 FILE.json --b1 FILE.json] [--limit N] [--resolve]`
finds the earliest triangle-triangle impact, applies bounded vertex separation with optional
pinned mobility, and returns `vbuilder.cloth-tri-ccd/1`. At 1,024+ faces on either mesh the
pair limit applies to overlapping swept boxes. Check `broadphase`, `cpu_rows` and `fallback_reason`
for GPU traversal and retries. With `self_contact` enabled,
`anim dynamics` also checks the garment control net at every solver step. Read
`stats.triangle_ccd.unresolved_steps` and `error` before using the baked motion.
Add `--surface-ccd` or set `"surface_ccd":true` in the cloth recipe for a separate [skinned garment pass](cloth-tri-ccd.md#skinned-garment-pass). Check `stats.surface_ccd.unresolved_samples` before handing off the take. The pass costs extra time and defaults to off.

Each substep resolves **continuous collisions** before the XPBD constraint pass: moving cloth points and tapered body capsules are sampled over the substep, the first time of impact is bisected, the point is projected out at impact, and its remaining relative motion continues from that surface. Floor crossings are clamped at the time of impact instead of tunneling through the ground. `stats.continuous_contacts` and `stats.peak_prevented_m` report how many impacts were resolved and the deepest crossing prevented; `stats.max_body_penetration_m` still reports the discrete residual after projection.

Keep the input timeline by default (or walk / first animal motion without a take). `--motion` explicitly replaces the body action with a built-in, installed `group/name`, compatible creature action or `rest`. CLI options override [recipe fields](spec.md#secondary-motion) in any order: `--hair`, `--hair-length`, `--color`, `--cloth`, `--cloth-length`, `--fabric`, `--drift`, `--count`, `--size`, `--seed`, `--wind X,Y,Z`, `--gust`. For example `--hair-length 0.6` means 60% of the reference height. Re-run against the pre-effect project to vary the recipe. The output is a regular weight-painted rig with editable curves, not a live simulation; wind changes require rebaking. GLB checks include every whole frame and the final boundary.

### Rigged creatures

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli anim creature list --json
./build/bin/vbuilder --preset dragon --anim fly  # desktop preview, optional GUI build
& $cli anim creature dragon --motion roar --size 4200 -o build/roar.vproject
& $cli anim creature cobra --motion strike -o build/strike.glb
& $cli anim creature snake -o build/serpent/motions.json
& $cli anim library import build/serpent/motions.json
```

Choose a **new** path. Size is the longest rest-pose bounding-box extent in millimetres (100–100000), not body-path length. Open the project in the desktop editor: it holds a standalone keyed take (default: the first action), weights, rest bones and editable parts. The actor's other presets appear automatically. GLB and motion group exports include all actions unless filtered. A manifest contains motion data, not geometry. Use matching skeletons: importing a group does not infer anatomy from differently named joints.

| Species | Actions at 30 fps |
|---|---|
| `snake`, `cobra` | slither, watch, coil, strike, flick |
| `dragon` (four legs), `wyvern` (two) | fly, glide, walk, run, roar, breathe, land |
| `spider` | crawl, skitter, sidestep, pounce, bite, threat, spin, watch |
| `scorpion` | crawl, skitter, sidestep, sting, pinch, threat, watch |
| `shark`, `dolphin`, `orca` | swim, burst, veer, dive, drift, roll, snap, breach |
| `koi`, `manta` | swim, burst, veer, dive, drift, roll, forage |
| `eagle`, `owl`, `raven`, `parrot` | fly, glide, bank, dive, takeoff, land, perch, call; also seize (eagle), scan (owl), peck (raven), dance (parrot) |
| `wolf` | walk, trot, run, prowl, leap, howl, sniff, bite, watch, breathe |
| `fox` | walk, trot, run, prowl, pounce, sniff, watch, wag, breathe |
| `dog` | walk, trot, run, leap, wag, bark, sniff, watch, paw, breathe |
| `cat`, `tiger` | prowl, walk, trot, run, pounce, swipe, watch, groom, breathe, then stretch (cat) or roar (tiger) |
| `horse`, `deer` | trot, walk, run, leap, graze, paw, watch, shake, breathe |
| `rabbit` | hop, leap, sniff, watch, graze, groom, breathe |
| `bear` | walk, trot, run, roar, swipe, sniff, watch, breathe |

### Motion import

To bring in every skeletal action in a GLB or glTF as **one group**, use `anim library import examples/motions/gestures.gltf --group gestures --dry-run --json`. Omit `--dry-run` to install. Local split glTF requires `--buffers '["models/actions.bin"]'` in URI order. Git `--path clips/hero.glb` and direct HTTP(S) support GLB (128 MiB) or self-contained glTF (16 MiB), never fetching linked files. `--fps 1..120` overrides the sampling grid. Inspect `sources` for generated IDs, renamed duplicates, per-action rate and omitted shape channels. [Motion profile](spec.md#motion-groups).

For one group with every BVH below a folder, use `anim library import examples/motions/capture --group team` or `anim library import --git . --path examples/motions/capture/ --group team --dry-run --json`. A trailing slash selects a tree; `./` means the whole repository. Without `--path` Git falls back to a recursive BVH scan **only when the root manifest is absent**. Review the relative filenames and IDs under `sources`; confirm with the exact commit and [aggregate digest](spec.md#motion-groups). A bad clip rejects the entire batch. HTTP takes a single document, not a directory listing.

A source may also be [one BVH capture](../examples/motions/capture/wave.bvh) instead of a hand-written manifest. Run `anim library import examples/motions/capture/wave.bvh --group mocap`, or point a direct HTTP(S) URL or Git `--path` at a `.bvh` file. This creates `mocap/wave`; the filename provides the default group and motion ID. Use `import` to keep nonhuman and custom channels for later pairing; `add` on BVH still targets the standard human timeline. Receipts distinguish `source_format` (`json`, `bvh` or `bvh-folder`) and the source digest from the installed group digest.

```powershell
$cli = './build/bin/vbuilder-cli'
$url = 'https://github.com/neko233-com/vbuilder.git'
$path = 'examples/motions/motions.json'
$plan = & $cli anim library import --git $url --path $path --group trip --dry-run --json | ConvertFrom-Json
# Inspect $plan, especially the resolved commit, count, group name and digest before confirming:
& $cli anim library import --git $url --path $path --ref $plan.commit --group trip --sha256 $plan.source_sha256
& $cli anim library import --http https://raw.githubusercontent.com/neko233-com/vbuilder/main/examples/motions/motions.json --group remote
& $cli anim library search "acting head"  # trip/look_back and remote/look_back
```

For your own repo, commit an exported `motions.json` at its root. Use `--git` with a local repository directory or an anonymous HTTP(S) Git URL. Defaults: `HEAD`, `motions.json`. Remote `.git` URLs and `git+https://…` imply Git. Other HTTP(S) addresses are direct JSON, BVH, GLB or embedded glTF downloads. Use simple URL paths without queries, credentials, escapes or redirects. Prefer HTTPS. Branch, tag and motion file path segments accept letters, numbers, underscores, dots and dashes; nested paths are fine, traversal is not. Requires a host Git or curl installation respectively, does not check out a working tree or run hooks. A shallow Git fetch may transfer more than the 16 MiB manifest limit. No automatic updates. For replacement use `--expect-group` with the previously installed digest from `anim library search --json`; a new alias keeps both copies.

MCP `motion_library` only searches the local index, accepts `query`, `group`, `offset` and `limit` (1–256, default 64). It cannot fetch or install anything. Test transfers without public network access with `pwsh -File scripts/test-motion-import.ps1`.

### Joint mapping

```powershell
./build/bin/vbuilder-cli anim library import examples/motions/stage.json
./build/bin/vbuilder-cli anim library map stage --target humanoid --dry-run --json
./build/bin/vbuilder-cli anim library map stage --target humanoid --map examples/motions/stage-to-human.json --group player
./build/bin/vbuilder-cli anim library map stage/reach --target build/actor.vproject --dry-run --json
```

The sample has five automatic matches and one custom `Look_CTRL`. Inspect `joints` for the original `source`, effective `joint`, `target`, `method` and number of clips using the joint. Save the returned `map` object (not the wrapper), edit `pairs` or `skip`, then preview with `--map`. [The file](../examples/motions/stage-to-human.json) replaces the proposal. `--target` also takes a species ID like `dragon`. If a local axis differs, replace a pair with e.g. `["mixamorig:Hips","hips",[90,0,0]]`. The correction rotates local offsets and changes the rotation basis before height scaling. Preview and the exported group use the same corrected keys. Bone proportions and rest axes are never inferred.

`--dry-run` succeeds on a valid but incomplete proposal: check `ready` and per-motion track counts under `motions`. Omitted rows block publishing unless `--partial` explicitly allows dropping them. Every included motion still needs at least one mapped track. The source never changes. MCP `motion_map` is preview-only: pass `source`, `target`, optionally inline `map` and boolean `partial`, never an output group or import URL.

## 14. `vbuilder-cli addon <builtin|list|info|run|enable|disable|catalog>` (Blender-style add-ons)

After saving `addon builtin level` output, use `export map.vbuilder --profile level_tile --pivot origin --out build/map.glb`. For a stamped static scene, omitting both flags selects the same defaults in GLB/glTF export and MCP `export_target`. Use an explicit `generic` profile for geometry alone.
GLB and glTF carry [verified gameplay data](game-assets.md#level-delivery) in `asset.extras.level` and the asset manifest. MCP `export_target` reads the source units by default.

Inspect `walk.islands`, `walk.spawn_nodes`, `walk.routes.unreachable_spawns` and `walk.issues` in the level report or the combined `level_tile` [walk graph](game-assets.md#walk-paths).

Generate [fitted cabinetry](game-assets.md#fitted-interiors) with `vbuilder-cli addon builtin level --args (Get-Content -Raw examples/levels/kitchen.json) --json`.

Generate a [nested shop layout](game-assets.md#nested-modules) with `vbuilder-cli addon builtin level --args (Get-Content -Raw examples/levels/arcade.json) --json`. Inspect `layout.resolved` before reusing the returned `layout.modules_sha256` to guard another placement. Keep the generated batch comments if you want to [reload the layout in Studio](game-assets.md#nested-modules).

Inspect `layout.walk.doorways` before placing spawn routes across arches. Only `connected` confirms floor access on both sides.

Build [Meridian Court](../examples/levels/meridian.json) using the same command with `examples/levels/meridian.json`. The `arch` and `rail` edge kinds share the panel grid. Inspect `layout.walk` before using the stair landings.
To use plain floors or stairs, remove `inlay` on those pieces. The level kit checks every generated part for watertight topology.
Add an [armillary sphere](game-assets.md#fixtures) by embedding its source in the level recipe. The desktop offers **Level design → Load fixture**.

**Game levels**: `vbuilder --workspace level` starts an editable room with a character. `vbuilder map.vbuilder --workspace level` edits an existing source. `vbuilder-cli addon builtin level --json` returns the source plus [layout metadata](game-assets.md#level-layout); omit `--json` for plain pipe. Level `--args` accepts up to 32768 characters subject to host command-line limits.

**No-plugin path**: `vbuilder-cli addon builtin lod --args '{"radius":8,"segments":32,"lod1":50,"lod2":20}' --json`. Omit `--json` for source only. `addon catalog` lists `builtins` with defaults. MCP `addon_builtin` takes `id` and optional `args`. No grants, plugin directories or writes are needed. For [selected mesh LOD](agent.md#built-in-kits-and-auto-lod), use `agent apply`.

- `bevel` takes width, depth, height, bevel (mm), segments 1..16, material and up to five decreasing `lod_segments` below the base count.
- `asset weapon --style arc --length 110 --lod 0` and `asset prop --style relay --length 18 --lod 0` generate [equipment](game-assets.md#equipment). Choose one detail tier 0, 1 or 2. Use `--out PATH` for the editable script. Desktop presets `weapon` and `prop` use ARC and Relay.
- `weapon` takes `length_cm` from 30 through 300 (default 110). Use [model.kit](agent.md#built-in-kits-and-auto-lod) in an Agent plan to insert it at a named hand socket.
- `lod`: sphere radius (cm), segments 12..192, decreasing lod1 / lod2 percentages 5..99, material. Segment counts approximate the triangle ratios; the report includes the actual sizes.
- `character`: style human / 8head (80..300 cm) or heroine (120..200 cm), height_cm.
- `modifier`: preset vase / handle / hollow_box, scale in percent, material.

External add-ons are `plugin.json` manifests with a `blenderAddon` block (category, panel, hotkey, templates)
discovered under `examples/addons/`, `examples/plugins/`, `plugins/` and `.vbuilder/plugins/`.

| Subcommand | Notes |
|---|---|
| `addon list [--json]` | Returns `vbuilder.addon.list/1` with category, panel, hotkey, commands, enabled and consent state. |
| `addon info <id> [--json]` | Full add-on manifest summary (`plugin_summary_json`). |
| `addon run <id> [--args JSON] [--json]` | Invokes the primary contributed command; `result_json` contains a verified `.vbuilder` script. |
| `addon enable|disable <id>` | Shared disabled list in `.vbuilder/plugin-state.json`. |
| `addon catalog [--json]` | Returns `vbuilder.addon.catalog/1`: honest Blender-to-vbuilder operator/panel mapping. |

Capabilities (`script:eval`, `log`) are never auto-granted; run
`vbuilder-cli plugin grant <id> script:eval,log` once before `addon run`. MCP exposes
`addon_list`, `addon_catalog`, `addon_info`, `addon_run` plus each add-on's contributed
`mcpTools`. See [docs/addons.md](addons.md) and [docs/blender-comparison.md](blender-comparison.md).

### Blender-grade modeling operators (v0.6.0)

For a rounded visor shell, use `rounded_box(473,231,244,73,6,profile="round")` in a script. Check the shell with `verify visor.vbuilder --json`. Run `spec core` for the other modeling operators.

`rounded_box`, `revolve`/`lathe`, `sweep`/`tube`, `bevel`, `inset`, `subdivide`, `smooth`,
`decimate`, `weld`, `flip`, `recalc`/`recalc_normals`, `hollow`/`solidify`, `uv`.
Every operator is strict-gate verified; see `docs/spec.md` §5–6 and `docs/addons.md`.


## 15. Advanced tool subcommands (PLAN audit batch)

The following file/JSON driven subcommands expose the pure-Wang modules added in the audit batch through the existing command families. Each accepts `--json` where applicable, returns `{schema,ok,code,errors}` on failure, and exits 1 (input/validation) or 2 (usage).

| Command | Function |
|---|---|
| `delivery model FILE.json [--path static\|projected_texture\|skinned\|animated] [--format FORMAT]` | Validate unified `vbuilder.delivery.model/1`, print canonical digest, project one export path, or print per-format loss report. |
| `delivery losses fbx [--json]` | Report skeletal FBX writer capabilities/losses: top-level `fields`/`retained`/`lost`/`unsupported` plus full `skeletal_fbx` (`vbuilder.fbx.loss/1`); preserves legacy `features`/`conditional`. MCP `fbx_losses` returns the same `vbuilder.fbx.loss/1` report. |
| `assets gas FILE [-o NEW.volume.json]` | [Simulate smoke and fire](agent.md#smoke-and-fire) from a recipe or volume descriptor. Export a sampled 3D atlas and verify all pixels. |
| `assets layers FILE [--order JSON] [--mute JSON] [-o NEW]` | [Compose a static stage](exchange-import.md#static-usda-layers), inspect winning attributes and save a new session, flat USDA or editable script. |
| `assets capabilities` | Print the ExchangeImport capability matrix for FBX/DAE/USDA/OBJ/STL/PLY/GLB/glTF. |
| `assets import FILE [--format FMT] [-o NEW.glb]` | Read static DAE/USDA, ASCII FBX 7.4, binary FBX 7.4/7.5 or delegated OBJ/STL/PLY/GLB/glTF. Report tier, units, parts, normals and losses. Optionally write static GLB. |
| `timeline bake A.json --model hero.vbuilder --add-take B.json -o set.fbx` | Repeat `--add-take` up to 31 times with distinct clip names. Omit `--events`. Read back `animations` for all takes or `animation` for the current take. |
| `assets import hero.fbx --skeletal --json` | Return `vbuilder.fbx.import/1` with joints, weights, UVs and baked tracks for the [supported layout](fbx-skel.md). Incompatible with mesh output. |
| `assets reimport LOCAL.json PREVIOUS.json INCOMING.json [--apply]` | Read up to 256 MiB of UTF-8 per input. Plan (default) or apply reimport merge preserving local overrides and emitting pending mappings for disappeared parts/materials/bones. |
| `geometry holes FILE.json [--fix]` | Validate planar multi-loop face with holes, report outer/hole/net areas and triangulate deterministically. |
| `geometry retopo DRAFT.json [--reference FILE.vbuilder [--part NAME]] [-o NEW.vbuilder]` | Reopen a surface-snapped retopology draft, build its mesh against a reference scene and optionally write a new `.vbuilder` snapshot. |
| `geometry branch SPEC.json` | Parse compact JSON branch seam spec, stitch shells/layers into continuous topology and report manifold/watertight counts. |
| `geometry rebuild PRIOR.json CANDIDATE.json REQUEST.json` | Transactional selective part rebuild with locked boundaries and neighbor approval rules. |
| `anim lip-sync TIMING.json FACE.json BODY.json [--offset-frames N] -o NEW.timeline.json` | [Merge mouth cues](lipsync.md) with an existing single-character take. |
| `anim face-presets` | List character-independent face controller presets/channels. |
| `anim face-eval BINDING.json VALUES.json` | Evaluate abstract expression channels into local bone rotations and shape weights. |
| `anim autokey PREV.json NEXT.json --frame N [--forced JSON] [--tracks FILE]` | Read snapshots and tracks up to 256 MiB each. Record only changed object/bone/shape/material/controller/custom channels and merge into timeline-style tracks. |
| `anim remap CLIP.json CURVE.json [--apply]` | Sample nonlinear local time remap curve, or apply it to a timeline JSON while preserving unaffected ranges/endpoints. |
| `views repair FILE.json [-o NEW.png]` | Run manual multi-view projection repair using `vbuilder.views-repair/1` request (atlas PNG + views + source/lock/seam/fallback rules), optionally write repaired PNG. |
| `viewport quad FILE.json [--apply]` | Resolve linked four-pane camera/selection/center workspace bookmarks and axis locks. |
| `viewport cache FILE.json [--disable-cache]` | Compute incremental viewport upload/reuse/transform-only plan from previous/new snapshots. |
| `studio props probe STATE.json SELECTION.json PROPERTIES.json [UNITS.json]` | Multi-selection property probe with mixed values and unit conversion. |
| `studio props apply STATE.json REQUEST.json` | All-or-nothing multi-selection absolute/relative/reset/copy property transaction. |

### Multi-object scene timeline

For [animated prop arrays](scene-timeline.md#animated-prop-arrays), read `objects[].instances` in a scene frame. The world matrices already include the parent transform.
Use `agent scene examples/characters/star-orbit.timeline.json --range 0,72 --step 12 --json` to sample a linked attribute driving twelve instances.

List [shared prop scripts](scene-timeline.md#shared-prop-assets) in `props` to export each static asset once. Match sampled `asset` indices to the manifest.

Use `vbuilder-cli timeline stack FILE.vproject --json` to list supported imported candidates. Select one with `--candidate N` and [edit the source curves](blend.md#editable-action-stacks) before publishing a new stack or take.

Use `vbuilder-cli timeline scene export SHOT.timeline.json -o NEW.cast.json --json` for [verified actor GLBs and a playback manifest](scene-timeline.md#cast-export). Camera-free shots are valid.

Add `--paint-size 256` to bake actor material slots per equipment segment. Accepts one integer from 32 to 1024. Check `actors[].segments[].painted_parts` against the matching [Agent bake](agent.md#painted-delivery).

For a revision check use `agent export-cast SHOT.timeline.json --expect-source SHA -o NEW.cast.json [--paint-size N] --json` with the [scene revision](agent.md#inspect-a-shot) from `agent scene` or the linked viewport.

Run `agent verify-cast FILE.cast.json --manifest-sha256 SHA --json` with the sender's `output_sha256` to [check a copied delivery](scene-timeline.md#receiving-a-cast).

Shots with active cameras also export a [camera GLB](scene-timeline.md#camera-glb). For the patrol, run `vbuilder-cli timeline scene export examples/noon.patrol.timeline.json -o build/patrol.cast.json --json` and load `camera_stream.glb` beside the manifest.

With [linked projects](scene-timeline.md#linked-projects), omit `--rig` for scene sampling, replacement and constraint baking. Keep new timelines beside their source.

Try `timeline scene compose examples/characters/astrolabe.shot.timeline.json --json` to inspect [project takes](scene-timeline.md#project-takes). Add `--flatten -o NEW.timeline.json` beside the shot to write editable motion keys for its mapped actor.

`vbuilder-cli timeline scene FILE.timeline.json [--rig FILE.binding.json] [--frame N |
--from A --to B --step N] [--camera ID] [--space OBJECT=SPACE@FRAME] [--cut FRAME=CAMERA]
[--tolerance M]` evaluates `vbuilder.timeline/1` objects, controller space switches,
camera cuts and follow aim on the rational clock; `vbuilder-cli studio scene-timeline`
exposes the same evaluator. See [multi-object scene timeline](scene-timeline.md). During simultaneous playback, the desktop capture field `viewport_gpu.scene_actors` lists submitted actors in part-ID order.

`vbuilder-cli timeline scene replace-take SCENE.timeline.json --actor ID --take MOTION.timeline.json [--rig FILE.binding.json] -o NEW.timeline.json [--json]` replaces one actor motion. Repeat `--rig` in scene index order. The frame rate, duration and loop flag must match. See [editing one actor](scene-timeline.md#editing-one-actor).

Graph JSON saved by [Motion > Constraints](scene-constraints.md#desktop-graph-editor) can be passed directly to the CLI. Both paths validate endpoints, vector lengths, channel conflicts and cycles.

`vbuilder-cli timeline scene constraints FILE.timeline.json --graph FILE.json [--from A --to B --step N] [--compare FILE.json --tolerance M | --bake NEW.timeline.json]`
evaluates a `vbuilder.scene-constraints/1` runtime graph (`copy_transform`, `aim`, `follow`,
`limit`, `parent`, [`connect`](scene-constraints.md#scalar-connections)) over the same MultiTake with channel conflict/cycle detection, and
compares desktop vs engine camera frames via `vbuilder.camera-frame-delta/1`. See
[scene constraints](scene-constraints.md). For [editable keys](scene-constraints.md#bake-an-editable-take), use `--bake` on the entire take at step 1. The command verifies the copy before writing and returns its path in `baked_timeline`.

### Motion library scale profile

`vbuilder-cli anim motion-scale DIR [--max-bytes N --max-files N --max-keyframes N --max-ms N] [--offset N --limit N] [--json]`
streams BVH / `vbuilder.timeline/1` / `vbuilder.motion-library/1` files in bounded 64 KiB chunks
and reports `vbuilder.motion-scale-report/1`: deterministic digest, file/clip/keyframe totals,
estimated memory, paging, slow-file outliers and ordered budget violations. Path escape,
file size, recursion depth and entry guards are enforced. See [motion scale](motion-scale.md).

### Cross-rig creature mapping

`vbuilder-cli fauna-cross-rig --map FILE.json --binding FILE.json [--clip FILE.json] [--tolerance M] [--json]`
evaluates `vbuilder.fauna-cross-rig/1` explicit bone-pair maps (mirror, height ratio,
joint limits) into a deterministic `vbuilder.fauna-cross-rig-report/1`, and can check
body-size variation (`0.5..2.0`) for posed bone-segment clearance and bounded
cross-mesh triangle penetration. See [cross-rig fauna mapping](fauna-cross-rig.md).

### Event-driven equipment sockets

Use `"fps":[24000,1001]` in `anim.create` for 23.976 fps. Agent key edits, markers, two-bone IK and equipment changes follow the exact frame grid. `timeline sample --frame N` and `timeline bake` use the same rate. Read `fps_num` and `fps_den` from the JSON report.

`agent apply` accepts [`equip.garment`](equip-events.md#garment-meshes) with a single inline mesh and a full-part binding. Use `agent spec --json` to list binding methods.

`vbuilder-cli equip timeline|anchors|eval|check|sweep|export FILE.vproject` evaluates
`vbuilder.equip-events/1` tracks stored on the project manifest. `timeline` lists contiguous
state segments and switches; `anchors` lists canonical socket anchors; `eval` reports one
frame's active state, costume, geometry counts and pose checksum; `check` scans posed part pairs across the take
for triangle intersections and reports the worst frame and pair; `sweep --from N --to N --pairs JSON` checks between adjacent poses with bounded linear CCD, reports exact earliest contact and marks discrete state switches as coverage gaps; `export` writes one verified,
revision-pinned segment GLB per state combination plus a `vbuilder.equip-delivery/1` manifest
mapping frame ranges, active states, targets and owner bones. New exports also pin each GLB's raw length/SHA and canonical sibling leaf. `equip audit FILE.equip.json [--expect-sha256 HASH --byte-limit N]` verifies byte custody and coverage without following manifest paths or re-evaluating poses. `equip pack FILE.equip.json --expect-sha256 HASH --out NEW_DIR [--byte-limit N]` copies the exact audited manifest and canonical sibling GLBs into a new directory, re-audits the staged bytes and uses hosted no-replace directory promotion. A change in visibility or
variant starts a new segment even in projects with only costume tracks. See
[event-driven equipment sockets](equip-events.md).

Run `studio ops --json` or `studio ops query <term>` to discover these operations through the unified registry; they are also exposed as `cli` and `menu` channels in `vbuilder.operations/1`.

Use `timeline scene compose SHOT.timeline.json [--overrides FILE.json] [-o NEW.timeline.json] [--flatten] --json` to inspect, edit or flatten [nested scene references](scene-timeline.md#scene-references).

Use `vbuilder-cli agent graph FILE.material.json [--plan EDIT.json] [--expect-source SHA -o NEW.material.json] --json` to [edit and inspect shared materials](agent.md#material-graph-editing).
Use `agent graph examples/mist.material.json --json` to inspect height-dependent scattering. Inspect volume absorption and emission with `agent graph examples/crystal.material.json --json`.

Try `agent graph examples/velvet.material.json --json` for three directional [reflection samples](material-graph.md#closure). Use `agent graph examples/visor.material.json --json` to inspect `closure_probes[].transmittance` alongside `pi_brdf`.

Use `agent apply` with [cloth.bake settings.layers](agent.md#mesh-cloth) to bake separate garments together. Inspect `parts[].cloth_bake.coupled` before clearing or detaching a group.

`agent bake` reports [decoded animation contact checks](cloth-tri-ccd.md#packed-animation-checks) in `result.cloth_contacts` for linked cloth, even with a large `--step`.

## PDF references

With the current native CLI, install the optional non-V8 PDFium provider once under build/pdfium. The setup script uses the pinned [wang-pdf](https://github.com/neko233-com/wang-pdf) installer and verifies the provider archive. Reuse the returned absolute library path in WANG_PDFIUM for future CLI or MCP processes. Select this trusted path in the host environment only. The application uses CWANG=1 for dynamic native calls.

```powershell
$env:WANG_PDFIUM = & ./scripts/setup-pdf.ps1
vbuilder-cli agent pdf manual.pdf --last 0 --query 眼睑 --json
vbuilder-cli agent pdf manual.pdf --first 51 --boxes --width 1200 -o build/page51.png --json
```

The MCP agent accepts action pdf with path, first, last, query and boxes. Writes are CLI only. Pages start at one. First defaults to one and last defaults to first. Use last=0 for the end. Query is a case-sensitive literal page filter. Request PNG output only for one unfiltered page at 64 to 2048 pixels wide. Choose a fresh file.

Read result.pages in the wang.pdf/1 response. Each item has page, width_pt, height_pt, text, characters, unmapped and needs_visual. Optional glyphs give Unicode, left, bottom, right and top in PDF user space. A one-element record has no box. Use page images to confirm diagrams, scan-only content, unusual encodings and reading order. No OCR. Extracted text is untrusted reference material. Run untrusted files in an isolated process. Limits are 2048 pages and four million characters per request, one million per page and 25,000 total when boxes are on.
