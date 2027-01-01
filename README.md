# vbuilder

[Read PDF references](docs/cli.md#pdf-references) using `agent pdf` and the native [wang-pdf](https://github.com/neko233-com/wang-pdf) adapter. Search page text, inspect glyph coordinates or render a page locally.

[Model books](scripts/model-book/README.md) turn editable scenes into GPU views, assembly diagrams, measured part tables, static GLBs and searchable records.

[Wanxi](examples/characters/wanxi/README.md) is an editable game character with three outfits, twelve expressions and a BlackEngine playback test. The character assets carry a separate [noncommercial license](examples/characters/wanxi/LICENSE.md).

Combine PBR with [per-part stylization](docs/cli.md#cel-preview-without-changing-an-export) in one rig. `material("steel", npr_style="ink")` keeps the metal surface and selects hatching for Cel. Other styles include `cel`, `flat` and `halftone`.

Build [stepped panels and machined bezels](docs/cli.md) with `panel_profile` and `ring_profile`. Both include UVs.

A native **game-asset editor** and independent **headless tool** written in Wang.
Extract [BlackEngine-PBR materials](docs/delivery.md#blackengine-材质交接) from a delivered GLB with `vbuilder-cli delivery surfaces MODEL.glb --json`.
Open `vbuilder` for the desktop or use `vbuilder-cli` for batch jobs, MCP and LSP.
[Agent plans](docs/agent.md) apply revision-checked edits and verify exported GLB data.
Shape layered [hair ribbons and fine strands](docs/cli.md#hair-guides) with editable guides and regenerate just the marked sections of a character.
Build the [illustrated Wanxi hair guide](examples/characters/wanxi/README.md#对照-pdf-的局部视图) from the model. Look up each visible strand by part ID, page and camera.
Start [Code Mode](docs/agent.md#code-mode) with `vbuilder-cli mcp --code-mode` to inspect several models or preview an animation in one request and return only the fields you need.
Use `compact:true` in `vb.scene_state` to page through large part inventories.
Use [hair guides and motion takes](docs/agent.md#code-mode) to generate editable locks, transfer clips, check bone poses and preview an export before writing it.
[Style a ponytail](examples/code/wanxi-groom.vbcode) by group with `vb.hair_edit` while pinning each root.
Keep editing after a brush pass by [saving a copy of the model and guides](docs/agent.md#save-an-editable-hair-copy) with `vb.hair_open` and `vb.hair_save`.
[Render eight body angles and ten close-ups](examples/characters/wanxi/hair-views.txt) with supersampled hair and per-part pixel coverage.
[Solve 3D body motion](docs/agent.md#solve-body-motion-from-a-local-recording) from joint samples or detect one subject in local video on macOS 14+.
Try [the lip-sync example](docs/lipsync.md) to layer mouth cues over a walk and export a Blender Action.

## Noon · Keeper of Meridian Court

<a href="demo/README.md#noon"><img src="demo/screenshots/noon.jpg" width="420" alt="A clockwork rabbit in ivory and green armour with a red scarf, a luminous face and a brass chest clock"></a>

Open [Noon](examples/characters/noon.vproject) in Motion and play `noon_chime`. The keeper turns to wave, its ears spring back and the minute hand makes one turn. The [character skill](skills/skill-character-3d/SKILL.md) checks the 118 source parts. An [Agent plan](examples/characters/noon.plan.json) binds them to 18 bones and checks both feet through the clip.

[Animated GLB](demo/models/noon.glb) · [Model](examples/characters/noon.vbuilder) · [Metal render settings](examples/characters/noon.look.json) · [Rebuild and verify](demo/README.md#noon)

[Take Noon up the east stairs](examples/noon.patrol.timeline.json). The 12-second shot [links the courtyard, clockwork model and fixture](docs/game-assets.md#levels-in-a-shot). Inspect the greeting on the climb and stop at each foot contact in Motion → References.

Open the [Material preview](docs/studio.md#gpu-视口) with `vbuilder-cli gui examples/characters/noon.vproject --viewport-pbr examples/characters/noon.viewport.json`. Toggle reflections and bounce light in View to inspect the enamel and brass.

In [Meridian Court](examples/noon.patrol.timeline.json), try **Probe light** and **Volume fog** in View or load the [courtyard settings](examples/levels/meridian.viewport.json) to include light from outside the camera frame.

Desktop and Agent reports include `viewport_gpu.residency` for GPU input reuse and upload bytes.

`agent viewport` accepts 64–4096 px on each axis. For large scenes the [GPU rasterizer](docs/gpu-audit.md) budgets visible triangles and their tile lists together.

[Measure how much of Noon is visible](docs/agent.md#material-viewport) at a stair landing with `vbuilder-cli agent viewport examples/noon.patrol.timeline.json --actor keeper --frame 120 --yaw 90 --dry-run --json`.

Reuse the preview's `revision_sha256` with [Agent cast export](docs/agent.md#inspect-a-shot) to deliver the actor, courtyard and moving camera together.

Follow the [patrol walkthrough](demo/README.md#patrol-handoff) from GPU preview through export. After copying the shot, check the [manifest and every GLB](docs/scene-timeline.md#receiving-a-cast) before importing them.

Replace `--yaw 90` with [`--shot-camera`](docs/scene-timeline.md#shot-viewport) to inspect the follow camera used by the desktop timeline.

[Scan the shot](docs/agent.md#visibility-over-time) with `--range 0,288 --step 6` in place of `--frame 120` to find when the staircase hides the most of the character.

Export [the patrol and its animated camera](docs/scene-timeline.md#camera-glb) with `vbuilder-cli timeline scene export examples/noon.patrol.timeline.json -o build/patrol.cast.json --json`. Use the manifest to select the active camera in your engine.

## Star Atlas · A navigator’s pocket compass

<a href="demo/README.md#star-atlas"><img src="demo/screenshots/astrolabe.jpg" alt="Open brass pocket compass with a pierced lid, turquoise dial and red needle, rendered in vbuilder on Metal" width="560"></a>

Open the [editable project](examples/characters/astrolabe.vproject) in Motion. The lid swings open in one second and the needle settles north over the next two. The [modeling skill](skills/skill-character-3d/SKILL.md) checks the 41 source parts. An [Agent plan](examples/characters/astrolabe.plan.json) binds the case, lid and pointer and keys the motion.

[Animated GLB](demo/models/astrolabe.glb) · [Geometry](examples/characters/astrolabe.vbuilder) · [GPU lighting](examples/characters/astrolabe.look.json) · [Rebuild and verify](demo/README.md#star-atlas)

[Re-time the compass](examples/characters/astrolabe.shot.timeline.json) in a 30 fps shot. Open it quickly, hold north, then play the lid movement backwards. [Project takes](docs/scene-timeline.md#project-takes) keep the original 24 fps animation editable.

## Meridian Court · A two-storey playable space

<a href="demo/README.md#meridian-court"><img src="demo/screenshots/meridian.jpg" width="736" alt="Twin stairs flank a stone arcade. An armillary sphere stands on the inlaid upper terrace."></a>

In **Walk paths**, use **Blocked arch** to locate four openings against the stair flanks. Follow either staircase to the [armillary sphere](examples/levels/armillary.vbuilder). Load the [layout](examples/levels/meridian.json) in Level design and [place the fixture](docs/game-assets.md#fixtures) at the centre of the upper gallery. The [Metal render](examples/levels/meridian.look.json) fills 91% of the frame height. Export the same scene with collision boxes, doorways and a connected walk graph.

| Task | Workflow |
| --- | --- |
| Shade assets | [Group material nodes](docs/material-graph.md#groups), reuse finishes with instance values and bake PBR factors or textures. |
| Light a crystal | Preview [fog by height](examples/mist.material.json). Inspect [absorption and emission nodes](examples/crystal.material.json) with `agent graph`. |
| Tint a visor | Inspect the [glass graph](examples/visor.material.json) with `agent graph examples/visor.material.json --json`. The three probes report reflection and RGB transmittance per interface. |
| Preview cloth | Edit [velvet](examples/velvet.material.json) in Nodes → Surface closure and [test reflection at three angles](docs/material-graph.md#closure). |
| Model and texture | [Loft profiles](docs/agent.md#profile-loft) for cuffs or trim, [group UV charts](docs/uv-tools.md#uv-锁定组) and [bake UDIM tiles](docs/texture-tools.md#udim). |
| Shape a mesh | Use **Curves → Fields** to drive [pleats](examples/pleats.field.json) with a [point graph](docs/agent.md#geometry-fields) and bake the chosen simulation step on GPU or CPU. |
| Raise trim | [Select upward faces](examples/cornice.field.json) and [extrude the region](docs/agent.md#face-extrusion) with a height driver. |
| Build paired equipment | Feed the [plate and stud](examples/characters/pauldrons.vbuilder) into an [editable graph](examples/characters/pauldrons.field.json) to [raise, place and mirror 24 rivets](docs/agent.md#geometry-graphs). |
| Deliver the trim | [Export only the rivets](docs/agent.md#static-part-selection) with `agent export-static build/rivets.vproject --part rivets -o build/rivets.glb`. |
| Paint the dial | Apply [the crescent and stars](examples/characters/noon.dial.plan.json) and [bake matching textures](docs/agent.md#painted-delivery) for the loose dial and animated keeper. |
| Paint on a model | In **Sculpt → Texture paint**, brush the rest mesh, undo a stroke and save the project or a [replayable Agent plan](docs/agent.md#painted-delivery). |
| Export painted gear | Enable **Paint slots** and use [Export cast](docs/scene-timeline.md#cast-export) to keep the same textures as an item changes hands. |
| Preview a costume | Load the [dial settings](examples/characters/noon.dial.viewport.json) or toggle **Paint slots** in View to check the animated result on the GPU. |
| Draw a badge | Turn [four pressure strokes](examples/characters/star-badge.grease.json) into a [closed emblem](docs/agent.md#ink-relief) with separate front and back UVs. |
| Add lettering | In Curves → Lettering, [extrude a local TrueType, CFF 1 or CFF2 font with optional HarfBuzz shaping](docs/agent.md#outline-lettering) for a nameplate or sign. Preserve holes, accents and UVs in the exported mesh. |
| Layer a badge | Use Render → Grease → [Split layers](docs/agent.md#ink-relief) to create separate relief parts. |
| Animate ink | Open the drawing in Render → Grease. [Trace the previous frame](docs/film.md#animated-ink) and bake a chosen frame with **Add relief**. |
| Rig a character | [Map joint axes](docs/cli.md#joint-mapping), build [modular controls](docs/agent.md#modular-control-rigs) and pin hands and feet with [Body IK](docs/agent.md#whole-body-ik). |
| Deform the mesh | Paint [weight layers and masks](docs/agent.md#weight-layers), mix [dual quaternion skinning](docs/agent.md#dual-quaternion-skinning), apply [Delta Mush](docs/agent.md#delta-mush) and key [in-between shapes](docs/morph.md#in-between-shapes). See [GPU parity checks](docs/gpu-audit.md). |
| Style hair | [Paint scalp density and order modifiers](docs/agent.md#scalp-grooming). Generated strands inherit the scalp skin and export as tapered meshes. |
| Fit equipment | [Replace garments](docs/equip-events.md#garment-meshes), [key socket changes](docs/equip-events.md) and [bake coupled cloth layers](docs/agent.md#mesh-cloth). [Check packed animation between frames](docs/cloth-tri-ccd.md#packed-animation-checks). For secondary motion, check [control meshes](docs/cloth-tri-ccd.md#animated-cloth) and [skinned surfaces](docs/cloth-tri-ccd.md#skinned-garment-pass). |
| Assemble a cast | [Reference animated scenes](docs/scene-timeline.md#scene-references), override each instance and export a shared playback manifest. |
| Check a shot | [Inspect a joint, outfit and camera](docs/agent.md#inspect-a-shot) across frames with `agent scene` or MCP. |
| Drop or throw a prop | [Release a pearl from the compass](docs/scene-timeline.md#rigid-props), throw a convex mesh and check swept impacts against [level boxes or animated mesh surfaces](docs/scene-timeline.md#level-colliders) and bake editable keys. |
| Animate a gate | Open the [twin suns](examples/noon.gate.timeline.json) in the court. [Drive both hinges](docs/scene-timeline.md#joint-motors) and bake their motion into the shot. |
| Stage a modular set | [Reuse a verified level](docs/game-assets.md#levels-in-a-shot) and [route actors](docs/scene-timeline.md#actor-routes) around walls and up stairs with their equipment. |
| Plant feet | [Bake alternate contacts](docs/scene-timeline.md#foot-contacts) on stair treads with a measured sole length and inspect each stance in Motion → References. |
| Edit source curves | [Retain imported Actions and NLA strips](docs/blend.md#editable-action-stacks), sample between keys and export a new take. |
| Animate a shot | [Stage actors](docs/scene-timeline.md#editing-one-actor) with [camera cuts](docs/scene-timeline.md), [edit constraints](docs/scene-constraints.md#desktop-graph-editor), [connect attributes](docs/scene-constraints.md#scalar-connections) and [bake keys](docs/scene-constraints.md#bake-an-editable-take). |
| Create effects | [Simulate smoke and fire](docs/agent.md#smoke-and-fire), insert a closed surface or export sampled volume textures. |
| Assemble sets | [Reorder and mute static USDA layers](docs/exchange-import.md#static-usda-layers), then save an editable mesh copy. |
| Place props | [Share static assets](docs/scene-timeline.md#shared-prop-assets) across handoffs and [animated arrays](docs/scene-timeline.md#animated-prop-arrays). |
| Animate instances | A [ring of twelve pearls](examples/characters/star-orbit.timeline.json) shares one mesh and responds to [an animated height control](docs/scene-timeline.md#field-driven-props). |
| Read FBX | `assets import hero.fbx --skeletal --json` reads the [multi-take subset](docs/fbx-skel.md) in ASCII 7.4 or binary 7.4/7.5. Bake a set with `anim bake hero.vbuilder --anim idle,walk -o hero.fbx`. Omit `--skeletal` for static geometry and a loss report. |
| Deliver animation | [Export cast](docs/scene-timeline.md#cast-export) writes GLBs and a shared clock. BVH and [skeletal FBX](docs/fbx-skel.md) use the same [fractional frame rates](docs/timeline.md). |
| Design a level | Use [mixed dimensions](docs/spec.md#2-files-units-and-coordinates) like `feet(6)+inches(8)`. Start [a room at player scale](docs/game-assets.md#level-layout) with `vbuilder --workspace level`. Place [nested modules](docs/game-assets.md#nested-modules) and [kitchens](docs/game-assets.md#fitted-interiors), then [check walk paths and shortest spawn routes](docs/game-assets.md#walk-paths). |
| Build a gallery | [Meridian Court](examples/levels/meridian.json) connects two stairways, stone arches and balcony rails on [one walkable grid](docs/game-assets.md#arcade-construction). |
| Detail a level | Toggle **Compass inlay** or **Runner and rails** to add floor mosaics and stair trim. |
| Furnish a level | Place the [brass armillary](examples/levels/armillary.vbuilder) in a single cell and [export its placement and collisions](docs/game-assets.md#fixtures). |
| Deliver a level | Use `addon builtin level` for source, colliders and spawn transforms. Studio, CLI and MCP recognize saved batches and [export verified level data](docs/game-assets.md#level-delivery) with GLB/glTF. |

**[GPU viewport](docs/studio.md#gpu-viewport)**: Studio, Material, Wire, Cel and Solid use tiled GPU depth, shading interpolation and object picking when available. Playback, pose and IK previews also support four-weight GPU skinning. See View → GPU viewport for the actual backend.

**[Video strip editing](docs/film.md#non-destructive-strip-editing)**: trim, split and reorder existing constant-rate silent AVC footage without re-encoding. Query the frame map from CLI or MCP.

**[Layered stroke animation](docs/film.md#animated-ink)**: draw on a 2D sheet or over a 3D shot with pressure, keyed shapes and progressive reveal. [Example](examples/ink.film.json).

Run `vbuilder-cli compare maya --json` or `vbuilder-cli compare plugins --json` for [workflow gaps and test paths](docs/blender-replacement.md). For the existing [Blender inventory](docs/blender-comparison.md), `vbuilder-cli compare blender --json` reports counts and percentages by area, not product parity.

**[Even-width panel insets](examples/panel_inset.vbuilder)**: select coplanar faces to add a rim, recess or raised panel without shrinking toward the center.

**[UV seam editing](docs/agent.md#anchored-uv-sewing)**: click edges or trace a path with **Freehand** (Ctrl to erase), then cut an island or sew two shells while keeping one stationary. Agent plans share the same UV operations.

**[Scatter props on a surface](examples/scatter.vbuilder)** by area, slope, height, spacing and density. Agent plans can also return individual transforms.

**[Bend an existing mesh](examples/curve_deform.vbuilder)** with a weighted guide, roll and taper. Studio → Curves → Bend previews the selected part before applying a modifier.

**[Animated textures](docs/texture-tools.md#flipbook)**: sample embedded sprite grids by time on CPU or GPU, or bake UV paint into a PNG sheet and playback descriptor.

Use [mesh collision on fixtures](docs/game-assets.md#fixtures) to plan routes through custom gateways.

[Attach encoded AAC](docs/film.md#attach-encoded-aac) to all-IDR High 4.1 MP4 through wang-av, with packet-by-packet readback. Set `VBUILDER_FFMPEG_DIR` to a trusted FFmpeg 7 library directory for `film composite` or WAV/FLAC `film mux` with `--audio-codec aac`.

[Attach a PCM soundtrack](docs/film.md#attach-a-pcm-soundtrack) with `film mux` and inspect it with `film audio`. Game sound inputs include IMA and Microsoft ADPCM WAV via wang-audio.

[Composite a shot](docs/film.md#composite-overlays) with `film composite edit.sequence.json --device gpu --json` to check overlapping strips on Metal or D3D11 compute before MP4, WebM, AVI or MOV export. Mix WAV, FLAC, M4A or MP4 audio strips in Studio and export stereo sound with MP4.

[Inspect an animation frame](docs/film.md#decode-a-frame) with `film decode FILE --frame N --json` for portable AVC, system MP4, wang-av VP8 WebM, optional FFmpeg 7 VP9 WebM, GIF or uncompressed AVI.

[Send an FBX to Unreal](docs/delivery.md#send-to-unreal) with `scripts/send-unreal.ps1`. Use `-ValidateOnly` to inspect a static or skinned asset offline. Live editor acceptance is pending.

Use [ellipsoid normals](docs/face-attributes.md#椭球引导) to soften the cheek lighting in a saved rest pose and static GLB. To light a face, open the [cel lighting example](docs/agent.md#face-light) and use Shift + scroll in the single desktop viewport. [Bake both light directions](docs/texture-tools.md#脸部转光贴图) for a game shader.

For glass caustics choose **Caustic photons** in Render or set `photons` in a [beauty look](docs/agent.md#look-and-brush).

Use **Load grade** in Render for [custom compositor nodes](examples/twilight.look.json) or a [named OCIO conversion](docs/agent.md#ocio-profiles). Load a [3D display LUT](docs/agent.md#look-and-brush) in Render or pass `--lut examples/visor-grade.cube` to `agent look` for a repeatable grade across characters and levels.

Use [Branch loops](docs/agent.md#solid-remesh) to refine a connected body and its limbs in one cage. Choose [Limb loops](docs/agent.md#solid-remesh) for continuous elbow or knee rings, or for a hollow cuff with separate inner and outer UVs. Use [Quad flow](docs/agent.md#solid-remesh) in Sculpt or mark elbow and knee regions in an Agent plan to guide pole placement before skinning.

Use [multiresolution sculpting](docs/agent.md#multiresolution-sculpting) to reshape a cage while retaining finer brush detail in the script. Project detail from a separate reference surface at the active level.

**[Adaptive sculpt](docs/agent.md#adaptive-sculpt)**: split long edges under a brush, or use `refine(2,passes=2)` in scripts. Enable **Short edges** or set Agent `mesh.dyntopo` → `collapse_ratio: 0.35` for local contraction, or **Paired edges** with mirroring. Create voxel and quad copies with `model.remesh`. UV seams, skin and morphs are carried through edits.

**[Curves, sculpting, weights, material nodes and rendering](docs/studio.md)** are built in, not third-party plug-in loaders. Open `vbuilder examples/curve_studio.vbuilder --workspace render` or [trace the same mesh headlessly](docs/agent.md#look-and-brush) with `agent look`. The native tools include cable braiding, arc-length arrays, NURBS patches, a 21-node procedural material graph editor and paintable skin weights. In **Render** choose Auto, CPU or GPU. Both backends support [perspective and thin-lens focus](examples/lens.look.json). The GPU runs tracing, guided denoising, bloom and display grading up to 4K UHD within the scene budget. List compatible hardware with `vbuilder-cli agent devices --json`. The compass preview above used Metal compute on an Apple M4. The Windows D3D11 compute path still needs a hardware check for this scene. Use **Nodes → Bake PBR** or [`material.bake_pbr`](docs/agent.md#bake-graph-factors) to bake connected Principled/PBR graph outputs (single sample, multi-sample or UV grid) into materials and GLB/KHR extensions.

[Surface mapping and numeric QA](docs/surface.md): transfer skin, shape offsets and UVs between
different meshes. Check unedited vertices, deformation and clearance over a take without rendering.

[Edit an existing GLB or glTF](docs/skin-import.md): `vbuilder-cli agent import asset.glb --dry-run --json`.
Recover a single skin, motion and shape keys, compare every sampled vertex, then write a new project.

[Shape correctives](docs/morph.md): repair a posed vertex without changing the base mesh.
Split, mirror, transfer, key or drive sparse targets from local joint channels; inspect the sampled result.

[Agent production workflow](docs/production.md) — `production prepare examples/beacon/beacon.production.json -o build/proof` builds a rigged take, runs per-frame gates and stops at one PNG. Independent review precedes `production deliver` and pinned `production verify`.

[Particle FX](docs/film.md#particle-fx): deterministic bursts, streams and bone attachments. Probe with `film particles`, audit budgets, review frame 0, then export a separate JSONL cache or composite into MP4.

[Film and MP4](docs/film.md): `vbuilder-cli film check|sample|audit` measures shots, cameras, attached
props and projected landmarks. Inspect a single `film frame` before `film render`. Resumable reels,
exact fractional frame rates, and silent AVC MP4 without Blender or an external encoder.

Both are pure AOT by default. Platforms: Windows x64 (DX12) and macOS arm64 (Metal).

**Tools first.** Character production is paused. The existing art below is a regression fixture, not an approved visual target. Always [review one view against an independent reference](docs/art-review.md) before making other shots or animation batches.

- [Export a Blender scene with editable rigs and animated shape keys](docs/blend.md) with `convert MODEL --scene --blend-template EMPTY.blend [--blend-binding RIG.json [--blend-timeline TAKE.json]] [--blend-shapes TARGETS.json] -o NEW.blend` and a trusted Blender 5.1–5.3 template.
- **[Open Blender projects](docs/blend.md)**: `vbuilder scene.blend` or `vbuilder-cli inspect scene.blend --json`. Plain, gzip and Zstandard `.blend` / `.blend1` originals stay read-only. For a separate dictionary use `project import FILE.blend --zstd-dict PATH --dry-run --json`, then pin both digests. Choose **Import all / Import one** or run `vbuilder-cli project import scene.blend -o Props.vproject --json` for a portable editable static scene, including material groups and optional scene/collection/object filters. No Blender or `bpy`. Inspect snapshot receipts for Mirror/Array object targets and absolute Key.eval_time. For an armature-only file, use `vbuilder-cli inspect IK.blend --rig --full --json`. Inspect IK/Spline IK and B-Bone deformation receipts, layered Action and NLA stack timelines. These are snapshots and sampled tracks, not full scene playback. See [engine import and GPU checks](docs/platforms.md).
- **[Project workflow](docs/project-flow.md)**: `project compose` links planned or existing assets without scaffolding a model. `project status FILE.vproject --json` reports references, scene, review, timeline, export state and optional actions. Add `--check` for verification. CLI and read-only MCP share the same project.
- **[Images → editable profiles](docs/views.md)**: `vbuilder-cli views inspect front.png --json`. Use one image, a triptych or calibrated PNGs. `sheet` marks inferred outlines; `build` writes named UV-mapped `profile_loft` shells; `compare` measures the actual mesh (`--focus face` for a named close-up); `texture` projects visible colours to a new static GLB. Drafts only, not identity reconstruction or rigging.
- **Reference / Wipe / Ghost**: align an external PNG without changing geometry. `vbuilder-cli review measure|check` checks annotated proportions and a separate review decision.
- **Local editing**: [region probe/apply](docs/region.md) replays a `sculpt_region` brush with connected islands, symmetry, inflation, smoothing and unchanged-vertex checks.
- **Animation**: [timeline check/sample/key/bake/render](docs/timeline.md), masked strips, transitions, markers, [two-bone IK](docs/ik.md), undoable local key layers, GLB/glTF/BVH and single-frame-first preview. **Delivery**: [audit budgets and compare frames](docs/delivery.md).
- Headless editor checks without model generation: `pwsh -NoProfile -File scripts/test-editor-core.ps1`.

Use the [character PDF and multi-view calibration](skills/skill-character-3d/SKILL.md) to check proportions, hair and clothing layers. Review a first frame against independent reference art before featuring a character.

Copy [skill-character-3d](skills/skill-character-3d/SKILL.md) into your project's `.agents/skills/` for [headless iteration](skills/skill-character-3d/scripts/loop.ps1). The default output is a compact report. A human can watch the same project in the optional editor while the agent checks and commits CLI patches.

For an [anime cel preview](docs/cli.md#cel-preview-without-changing-an-export), add `--shading cel` to `eval --render` or choose **Cel** in the viewport. The style never changes the exported model.

The desktop uses a floating tool rail, scene-sampled glass and adjustable tint. In **Edit mesh → Modify**, reshape a single path with **Circle**, **Space evenly** or **Straighten**. The same operations are available through [agent plans](docs/agent.md#loop-tools). **Agent** copies a local context or read-only request; `vbuilder-cli gui --capture build/layout.bmp --json --ui-map` returns hit rectangles for that frame.

The bottom workspace switch opens a UV island editor (unwrap, pick, transform, [UDIM packing](docs/uv-tools.md#udim), undo) and a rig inspector with pose and two-bone IK skin previews. These are focused built-ins, not full DCC or plug-in compatibility.
In Weights, use Hammer (Agent `skin.hammer`) to rebuild damaged patches from healthy neighbors.
Motion → Graph: choose a joint and axis, drag keys or gold tangent handles, then Apply curves and save with Ctrl+S. Euler XYZ repairs synchronized rotation flips. [Curve operations](docs/curve-edit.md).

[Timeline graph tracks](docs/timeline.md) keep sparse per-axis keys, stepped holds and Bézier tangents in the same action file. Preview and export sample the same curves.
Splitting a repeated strip preserves the source phase and the original fade, including on reversed playback.

The editor opens an editable camera scene by default.

| Edit the path | Sculpt the mesh | Mix a material |
|---|---|---|
| ![Curve control cage](demo/screenshots/curves.jpg) | ![Sculpt workspace](demo/screenshots/sculpt.jpg) | ![Material wiring](demo/screenshots/nodes.jpg) |

**macOS installation** Open `build/dist/VBuilder-<version>-macos-arm64.dmg` and drag `VBuilder.app` to Applications. The editor and CLI run without a compiler. The [build scripts](docs/platforms.md) use the global `wang` on PATH by default.

Building from source requires [global Wang v1.1.0 or newer](docs/platforms.md) with `const` bindings and PascalCase annotations. Use `wang refactor migrate-syntax File.wang` to preview changes to older Wang code. Scene scripts (`.vbuilder`) still use `let`. Prefer `CWANG=0` including for supported FFI. The full application selects `CWANG=1` because Wang 1.1.0 requires it for dynamic `Ptr.Call*` calls. Plugin hosting stays off by default in both modes. See [provider selection](docs/platforms.md#原生后端选择).

```powershell
# PowerShell 7; set WANG_EXE to a verified Wang release compiler if needed
$env:CWANG = 1
pwsh -NoProfile -File ./scripts/build.ps1
./build/bin/vbuilder
./build/bin/vbuilder --preset wolf --anim howl --time 0.33 --bones
./build/bin/vbuilder-cli init build/props/props.vproject
./build/bin/vbuilder build/props/props.vproject
./build/bin/vbuilder-cli run examples/studio_camera.wang -o build/camera.glb --json
```

[Motion example](examples/characters/noon.vproject)

- **First launch**: Simplified Chinese by default. Press Tab for English, then 1–7 and Enter
  to choose vbuilder, Blender, Maya, 3ds Max, Cinema 4D, Unity or Unreal shortcuts.
  Settings (Ctrl+,) lets you switch or install/remove JSON language, keymap and motion packs.
  These are common-action profiles, not full DCC keymaps. [Controls & live reload](docs/cli.md#settings-and-data-packs)
- **Layout**: select, search, duplicate and modify named objects. Drag an axis to preview a
  transform; Ctrl snaps, Shift fine-tunes, Esc cancels. Release commits a single undoable edit.
- **Motion**: load a humanoid, filter **128 procedural clips**, click to play, scrub the timeline
  or step individual frames. Bake the selection (GLB, glTF + BIN, motion-only BVH) or all to GLB.
- **Game**: BlackEngine, Unity, UE5, Godot and glTF presets with manifests. Static export also
  supports ASCII FBX, DAE, USDA, OBJ, STL and PLY. [Format limits](docs/cli.md#game-interchange)
- **Script** edits declarative `.vbuilder` scenes. **Auto Save is on** after 1.2 s of inactivity.
  Invalid edits and disk conflicts go to `build/recovery/`, not over a good source.
  `.vproject` files are JSON data, not programs. Only run **trusted** `.wang` generators or add-ons.
- Use `-CliOnly` for a headless build. No external DCC or scripting runtime is needed for ordinary
  editing and export. See the [desktop and CLI manual](docs/cli.md#7-desktop-editor).

[Axis drag](demo/screenshots/handles.jpg) · [JSON examples](examples/studio/)

## Showcase

Rendered directly by the built-in zero-GPU software rasterizer. Source scripts are in
`examples/`, prebuilt GLB files and more renders are in [`demo/`](demo/README.md).

![Level blockout iso](demo/screenshots/level-iso.jpg)

The earlier blockouts remain [regression fixtures](demo/README.md), not alternate lead characters.

## Layered animation

Use the Motion panel to combine project actions, body regions and facial cues. Save an editable recipe or transfer the result to the timeline. The same [workflow](docs/ANIMATION.md#compose-a-performance) is available through `anim compose` and MCP `motion_compose`. [Wanxi](examples/characters/wanxi/README.md) includes 43 actions and a nine-layer example.
[Transfer actions across projects](docs/ANIMATION.md#transfer-a-project-action), check the mapped joints, hold a pose or preserve grounded feet when proportions change.

## Character rigs and animation (v0.3.0)

Any scene becomes a skinned, animated glTF character without leaving the CLI. Rigs are generated
from one number (`--height`), the animation library ships built in, clips retarget between a human
and a beastfolk rig, and the exporter writes real `JOINTS_0` / `WEIGHTS_0` / `inverseBindMatrices`
plus one animation sampler set per clip. Full spec: **[docs/ANIMATION.md](docs/ANIMATION.md)**.

```powershell
& .\build\bin\vbuilder-cli anim names                                   # 128 built-in clips
& .\build\bin\vbuilder-cli anim dynamics --settings examples/characters/summer-breeze.json -o build/summer.vproject # editable hair, cape and fluff
& .\build\bin\vbuilder-cli anim creature list --json                      # rigged species and their actions
& .\build\bin\vbuilder --preset dragon --anim fly                         # desktop: paw button, then Enter
& .\build\bin\vbuilder --preset spider --anim skitter                   # eight radial IK chains
& .\build\bin\vbuilder --preset orca --anim breach                      # cetacean flukes and a keyed breach
& .\build\bin\vbuilder --preset owl --anim scan                         # feathered flyers with articulated wing and tail fans
& .\build\bin\vbuilder --preset wolf --anim howl                        # also fox, dog, cat, tiger, horse, deer, rabbit, bear
& .\build\bin\vbuilder-cli anim creature dragon --motion fly -o build/fly.vproject
& .\build\bin\vbuilder-cli anim creature cobra -o build/cobra.glb         # all actions in a skinned GLB
& .\build\bin\vbuilder-cli anim library import examples/motions/motions.json # one repository, one group
& .\build\bin\vbuilder-cli anim library import --git https://github.com/neko233-com/vbuilder.git --path examples/motions/motions.json --group demo --dry-run
& .\build\bin\vbuilder-cli anim library import --http https://raw.githubusercontent.com/neko233-com/vbuilder/main/examples/motions/motions.json --group demo
& .\build\bin\vbuilder-cli anim library search "acting head" --json       # use atlas/look_back in strips
& .\build\bin\vbuilder-cli anim library import examples/motions/stage.json
& .\build\bin\vbuilder-cli anim library import examples/motions/capture/wave.bvh --group mocap # mocap/wave, original joint names retained
& .\build\bin\vbuilder-cli anim library import examples/motions/capture --group studio # one searchable group, including nested BVHs
& .\build\bin\vbuilder-cli anim library import examples/motions/gestures.gltf --group gestures # all skeletal actions in one GLB or glTF
& .\build\bin\vbuilder-cli anim library map stage --target humanoid --dry-run --json # inspect unmatched joints
& .\build\bin\vbuilder-cli anim library map stage --target humanoid --map examples/motions/stage-to-human.json --group player
& .\build\bin\vbuilder-cli anim spec                                    # naming spec + per-clip intent
& .\build\bin\vbuilder-cli anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o hero.glb --scene
& .\build\bin\vbuilder-cli anim pose examples/hero_champion.vbuilder --anim attack --time 0.44 --render attack.png
& .\build\bin\vbuilder-cli anim retarget --anim walk,attack --from humanoid --to animal_humanoid --json
```

**Naming rule (default template, non-abbreviated):** lowercase ASCII, full words, underscore
separated — `attack_heavy`, `turn_left`, `idle_combat`, `onhit`, `dodge_roll`. No `atk_h`, no
`L_upArm`, no numeric suffixes. Bone names follow the same rule (`left_upper_arm`, `right_lower_leg`).

| Category | Clips | Required |
|---|---|---|
| stance | `idle`, `idle_combat`, `crouch`, `block`, `stun`, `talk` | `idle` |
| locomotion | `walk`, `run`, `jump`, `land`, `turn_left`, `turn_right`, `dodge_roll` | `walk`, `run` |
| combat | `attack`, `attack_heavy`, `cast`, `onhit`, `death` | `attack`, `onhit`, `death` |
| expression | `victory`, `taunt` | |

| Capability | Detail |
|---|---|
| Rigs | `humanoid` (21 bones) and `animal_humanoid` (27 bones: `tail_01..03`, `left_ear`, `right_ear`, `jaw`) |
| Binding | automatic part→bone routing by name keywords + chain restriction + side restriction + rigid weapons/armour |
| Animator utilities | `mirror`, `time_scale`, `blend`, `retarget`, `sample`, `pose_worlds` / `skin_part` |
| Retarget | `walk` 8→12 tracks on the beastfolk rig, `attack` 6→10, `death` 9→13; extras derived as damped secondary motion |
| Archived demo export | skinned GLB, 42 meshes / 1 skin / 20 animations for the champion, 14,204 triangles, 1.79 MB |

Honest limit: the champion is a sculpted-primitives hero (14 k triangles, PBR colours), not a
hand-painted 30 k-triangle production asset. The pipeline — rig, weights, clips, retarget, skinning,
export — is the part that is production-shaped; the art is deliberately blockout-quality and is
expected to be replaced by an imported mesh while the same clips keep working.

## Bring your own character (v0.4.0)

The animation library is not tied to meshes authored in vbuilder. Import any skinned glTF/GLB
(Mixamo, Blender, another DCC), retarget all 128 built-in clips onto its skeleton, validate it, and look at
frames without opening a modeling tool. Full spec: **[docs/IMPORT.md](docs/IMPORT.md)**.

```powershell
& .\build\bin\vbuilder-cli anim check hero.glb --require-core --json          # joints, weights, quats, clip coverage
& .\build\bin\vbuilder-cli anim inject hero.glb -o hero-rigged.glb --anim all --json   # 128 built-in clips onto its rig
& .\build\bin\vbuilder-cli anim preview hero-rigged.glb --anim walk --time 0.3 --render walk.png
```

| Step | What actually happens |
|---|---|
| `check` | bounds-checks every channel target and sampler accessor, verifies weight sums (1 ± 0.02), quaternion norms (1 ± 0.01), and with `--require-core` reports which of `idle`/`walk`/`run`/`attack`/`onhit`/`death` are missing (exit 3) |
| `inject` | maps foreign joint names to canonical bones (`mixamorig:LeftArm`, `forearm.L`, `thigh.R`, …), retargets with height-aware translation scaling, appends one animation per clip; the original mesh, materials and skin buffers are untouched |
| `preview` | evaluates the node graph at one instant, `world(joint) × inverseBindMatrix`, 4-influence CPU LBS, then the zero-GPU rasterizer — a structural/visual gate, not a reference renderer |

| Imported character | Injected clip (`walk`, 0.30 s) |
|---|---|
| ![Hero bind pose](demo/screenshots/hero-bind-pose.jpg) | ![Hero imported walk](demo/screenshots/hero-imported-walk.jpg) |

Fixtures in `demo/models/mixamo-named-hero.glb` rename every joint to Mixamo spelling; the matrix
asserts 21/21 mapped joints, 128 clips injected, `badQuaternions: 0`.

Import limits: no general constraint stack, full curve editor, texture baker or morph targets.
Animated FBX and external-buffer glTF input are not supported here. Rest rotations in the imported hierarchy are ignored
when deriving pivots; side detection is name-based.

## Positioning

| Dimension | vbuilder | Bob ([`Bndrwe/bob`](https://github.com/Bndrwe/bob), reference) | Blender (reference) |
|---|---|---|---|
| Script language | Original `vbuilder-pipe` with explicit `|>` and `check` assertions | Bob / Sculta pipe-script language | In-process API |
| Runtime & binary | Pure Wang **pure AOT** single binary (1.08 MB Win exe); no interpreter / plugin runtime | `v1.1.1` release is also a single native binary (~1.16 MB); official release asset is **Linux x86_64 only** | Full Blender install with bundled Python |
| Target release platforms | **Windows x86_64 + macOS arm64** | `v1.1.1` publishes `bob-linux-x86_64` only | Cross-platform DCC |
| Debugging | Per-stage `trace`, deterministic `mesh_hash`, `--until-stage` bisection, `check` gate before export | `trace` / JSON eval reports | Scene outliner, modifiers, Python console |
| Built-in validation | `verify` + strict pre-export topology gate (boundary/non-manifold edges, finite coords, positive volume) | Watertight / topology diagnostics | Geometry check add-ons, manual review |
| Project engineering | `project init / check / build` (`vbuilder.project/1`), external model manifest + SHA-256 fetcher | `bench/` task scripts | `.blend` projects, asset browser |
| Editor tooling | Built-in `fmt`, `symbols`, `lsp --stdio` + VS Code `.vsix` | Script files + CLI | Native full DCC UI |
| Export formats | GLB/glTF (PBR, skinned + animated), BVH motion, static FBX/DAE/USDA/OBJ/STL/PLY; PNG preview | GLB, OBJ, STL; PNG path-traced render | Wide mesh/format suite, animations, UVs, textures |
| Character pipeline | 128 built-in clips, retargeting to **foreign** skeletons (`anim inject`), skinned+animated GLB export, CPU LBS preview of any imported GLB, `anim check` conformance gate | none — static CSG only | Full armature/IK/constraint stack, NLA, shape keys |
| Preview renderer | Zero-GPU CPU Z-buffer Gouraud + specular rasterizer; separate [CPU / GPU path tracer](docs/agent.md#look-and-brush) via `agent look` | CPU path tracer with BVH + ACES (`--spp`) | Cycles / EEVEE / Workbench |
| Agent interface | MCP stdio server (`spec`, `eval`, `render`, `inspect`, `verify`, `trace`) | CLI / JSON output | Operator / Python automation |

vbuilder-pipe is **not** compatible with Bob-Pipe or Sculta-Pipe. Bob and Sculta are product
and workflow inspirations; `bench/tasks/bob/` contains unmodified Bob benchmark scripts under
MIT license (see `bench/LICENSE.bob`). The single `|` pipe operator is rejected with a hint
to use `|>`.

## Project workflow and external test models

Keep binary test meshes out of `git clone`. Curated showcase models live in `demo/`; larger
stress and format-specific models live in GitHub Releases of
[`neko233-com/vbuilder-open-library`](https://github.com/neko233-com/vbuilder-open-library)
(`models-v1`) and are downloaded into `.cache/assets/` with SHA-256 verification:

```powershell
# Fetch the 5 external models (anime character GLB, level blockout GLB, 190k-face stress GLB,
# watertight level-blockout OBJ, and an intentional open-sheet OBJ negative test):
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json

# Scaffold and maintain your own model project (pure Wang):
./build/bin/vbuilder-cli project init my-prop --name MyProp --json
./build/bin/vbuilder-cli project check my-prop --json
./build/bin/vbuilder-cli project check my-prop --include-external --external-dir .cache/assets --json
./build/bin/vbuilder-cli project build my-prop --out my-prop/dist --json
```

`scripts/fetch-assets.ps1` supports `-Only`, `-VerifyOnly` (detects tampered cache), `-Offline`,
`-IncludeBundle`, `-Retries` (default 3) and `-TimeoutSec`, and never leaves partial files behind.

## Performance vs Bob

See **[docs/benchmarks.md](docs/benchmarks.md)** for full reproducible methodology, per-task
numbers and honest limitations. Reproduce with PowerShell 7 (`pwsh scripts/bench.ps1`).

Headline numbers (full methodology, all 17 rows, and caveats in [docs/benchmarks.md](docs/benchmarks.md)):

| Metric | vbuilder (pure AOT) | Bob `v1.1.1` | Notes |
|---|---|---|---|
| Binary size | **1.08 MB** (Win `.exe`) / **1.28 MB** (macOS) | **1.16 MB** | Both are native binaries, neither needs Python |
| Cold start (`--version`) | **1.81 ms** median on macOS M4; **8.94 ms** on shared VM | **8.49 ms** median on same shared VM | Effectively tied on the same VM |
| CSG `eval` speed (14 strict-pass tasks geomean, same VM) | 218.28 ms | 17.95 ms | **Bob is ~12.2× faster** and emits 3–8× fewer triangles |
| Volume accuracy on passing CSG tasks | **0.00%** diff vs Bob on all 14 | reference | vbuilder additionally blocks non-watertight export |
| Preview render (`640×480`, not quality-equivalent) | **~200–370 ms** zero-GPU raster | **~1,150–1,370 ms** path trace `--spp 16` | Fast orthographic feedback vs ray-traced image |
| Skinned character bake (`hero_champion`, 14,204 tris, 20 clips, M4) | **110 ms** (3 runs, identical) | not supported | Bob exports static CSG only — no rig, skin, or animation clip output |
| Strict watertight benchmark pass (v0.2.6) | **16 / 17** (`lens_cap` fixed in v0.2.4) | 17 / 17 exported | Only `pipe_tee` remains non-strict; near-tangential tube intersection, needs exact predicates |

v0.2.6 clips against the other solid's *bounds* before its planes: a polygon whose AABB misses the other AABB can be neither inside it nor split by its surface, so it is kept without any BSP walk. Native 17-task geomean **49.4 → 45.0 ms** on Apple M4 (`pipe_tee` **2025 → 1072 ms**, 1.89x), strict watertight stays **16/17**, and every closed fixture keeps its volume to 0.000% while emitting fewer triangles (`bracket` 2060 → 1430, `flange` 9334 → 4764). docs/benchmarks.md records the ray-parity classifier that reached 658 ms on `pipe_tee` yet broke strictness down to 4/17, which is why the remaining 2.5x to Bob needs a new kernel rather than a smarter clip.

v0.2.5 turns `collapse_short_edges` into a **single-pass union-find seam merge** (it used to rebuild the whole edge table and rescan every edge for one shortest seam edge, up to 96 times). Native 17-task geomean **55.5 → 49.4 ms** on Apple M4, with the `pipe_tee` outlier **5329 → 2025 ms (2.63×)**; strict watertight stays **16/17** and all 11 CLI fixture hashes are byte-identical to v0.2.4. docs/benchmarks.md records the two larger experiments that were reverted for correctness (best-splitter BSP seeding: `pipe_tee` 0.95 s but strict 13/17; AABB-pruned clipping: strict 2/17), which is why closing the remaining gap to Bob needs a new kernel rather than more micro-optimisation.

v0.2.3 CSG optimization (spatial-grid T-junction lookup, scalarized plane/poly math) improves native 17-task median geomean **1.55× on both macOS arm64 and Windows x86_64** (Mac M4: 108.71 → 69.98 ms; Windows: 204.43 → 132.23 ms; `pipe_tee` 5.7× / 5.04× faster) with 17/17 identical output hashes — details in [docs/benchmarks.md](docs/benchmarks.md).

v0.2.3 adds **batched pairwise-disjoint cutter cuts** (skipping redundant intermediate global `repair_mesh` and filtering non-overlapping cutter AABBs), fixing `pegboard` watertightness (**15/17 strict**) and improving native 17-task geomean a further **1.32× (Mac) / 1.27× (Windows)** over v0.2.2 — cumulative **2.08× / 1.97×** vs v0.2.1.

Bottom line: **Bob currently wins CSG modeling throughput by roughly an order of magnitude** on complex single curved CSG kernels. vbuilder
is for developers and agents who want a tiny, pure-Wang, pure-AOT CLI that runs on **Windows and macOS**
with strict pre-export watertight guarantees, ~2 ms-class cold start on Apple Silicon, instant shaded
previews, LSP/VS Code/MCP integration, and `project init/check/build` engineering.

## Architecture

```
.vbuilder script
    |  lex / parse / evaluate  (Script.wang)
    v
AST  --pipe stages-->  core.Mesh  (Core.wang)
    |                    |
    |  Primitives.wang   |  Ops.wang / Csg.wang
    |  (analytic solids) |  (transforms, CSG boolean)
    v                    v
Diagnostics.wang  (topology: boundary / non-manifold edges, loops,
                   components, genus, mesh_hash, warnings)
    |
    +--> Formats.wang   GLB (Z-up -> Y-up, unit_scale, PBR), OBJ / STL / PLY
    +--> Render.wang    zero-GPU orthographic Z-buffer PNG preview
    +--> Engine.wang     strict gate before any file write, report/error JSON
    +--> Mcp.wang       stdio NDJSON JSON-RPC 2.0 server
    +--> EditorLang.wang / Lsp.wang  fmt / symbols / LSP stdio (zero GUI dependency)
    +--> GuiApp.wang    native Metal/DX12 3D editor GUI (src/gui.wang entry; always pure AOT)
```

## Quickstart

Prerequisites: PowerShell 7 and a current Wang release compiler (tested: main `277ad10a`). Pin it with `-WangExe` or `WANG_EXE`. See [platforms](docs/platforms.md).
Cross-platform build, Win64 cross-compilation and per-OS verification notes: [docs/platforms.md](docs/platforms.md).

```powershell
# Build the editor and headless CLI
pwsh -NoProfile -File ./scripts/build.ps1

# Bare spec is the headless smoke test: exits 0 fast, never opens a window
./build/bin/vbuilder-cli spec
```

Create `bracket.vbuilder`:

```vbuilder
# vbuilder-pipe bracket (units: millimeters)
units("mm")

let plate_w = 60
let plate_d = 40
let hole_r = 4

part "base" = box(width=plate_w, depth=plate_d, height=8)
    |> cut(cylinder(radius=hole_r, height=20, segments=32) |> translate(dx=-16),
           cylinder(radius=hole_r, height=20, segments=32) |> translate(dx=16))
    |> material("steel")

check watertight
check min_volume=1000
check max_tris=5000
```

Run the loop:

```powershell
# 1. Validate invariants (built-in checks + every script check)
./build/bin/vbuilder-cli verify bracket.vbuilder --json

# 2. Evaluate and write a model + PNG preview
./build/bin/vbuilder-cli eval bracket.vbuilder --out build/bracket.glb --render build/bracket.png --view iso

# 3. Bisect a broken part with stage trace
./build/bin/vbuilder-cli trace bracket.vbuilder --dump-dir build/trace

# 4. Run the same CLI in source interpreter mode (zero native build)
wang run src/main.wang -- verify bracket.vbuilder --json
```

## Examples

Complete runnable scripts live in [`examples/`](examples/):

| File | What it shows |
|---|---|
| `bracket.vbuilder` | Base plate with `cut` mounting holes, material preset, volume / triangle checks |
| `flange.vbuilder` | `pipe` wall with four bolt holes, aluminum material |
| `hex_nut.vbuilder` | Hexagonal prism bored by a cylinder, steel material |
| `mug.vbuilder` | Hollow cup with bottom thickness, ceramic tinted preset |
| `gear_mount.vbuilder` | Base boss, shaft and mounting holes assembled with `join` |
| `extruded_profile.vbuilder` | Concave 2D profile extruded along Z, bbox check |
| `sphere_cone_stack.vbuilder` | Multi-part `--scene` assembly with per-part checks |
| `mirrored_pair.vbuilder` | Symmetric pair via `mirror`, radial hole pattern |
| `variants.vbuilder` | Parametric plate driven by `let`, ready for `--set` batch variants |
| `quad_plate.vbuilder` | Simple parametric plate for render / trace demos |
| `gear_spur.vbuilder` | Basic trapezoidal-tooth gear (profile gear, not involute-precision; verify before use) |
| `anime_character.vbuilder` | 45-part PBR mint twintail sailor anime character (`--scene` exports all parts; 100% watertight) |
| `level_blockout.vbuilder` | 40-part four-quadrant canal level/terrain blockout (castle, village, forest, market; `--scene`) |

## Documentation

- [docs/language-design.md](docs/language-design.md) — design rationale, grammar, units, hash spec, non-goals
- [docs/spec.md](docs/spec.md) — complete vbuilder-pipe reference: primitives, operators, materials, checks, errors, JSON schemas
- [docs/cli.md](docs/cli.md) — every subcommand, flag, exit code, JSON report schema, examples
- [docs/agent-guide.md](docs/agent-guide.md) — agent closed loop, warnings, MCP client setup, BlackEngine workflow
- [docs/architecture.md](docs/architecture.md) — module map, CSG caveats, determinism, performance notes
- [docs/testing.md](docs/testing.md) — build/test commands, headless-first discipline, clean-checkout contract
- [docs/platforms.md](docs/platforms.md) — platform support policy (Windows x64 + macOS arm64), pure AOT zero-toolchain cross-compilation
- [docs/benchmarks.md](docs/benchmarks.md) — Bob head-to-head benchmark and native platform numbers
- [demo/README.md](demo/README.md) — curated models, screenshots and reproduction commands
- [docs/mcp.md](docs/mcp.md) — MCP protocol, tool tables, result shapes, client configs
- [skills/vbuilder/SKILL.md](skills/vbuilder/SKILL.md) — concise agent skill and grammar cheat sheet
- [skills/vbuilder/scenes.md](skills/vbuilder/scenes.md) — practical part recipes with verification commands

## BlackEngine integration

BlackEngine (`https://github.com/neko233-com/BlackEngine`) auto-pulls this public repository
as sibling `../vbuilder`. A direct engine build of `src/main.wang` retains the package name
`vbuilder` for its legacy `spec` smoke; builds through this repository's script use
`vbuilder-cli` for that entry. The [native engine check](docs/game-assets.md#native-blackengine-handoff-check)
verifies GLB structure and sampled character deformation without changing the engine checkout.

## Honest limits and unverified notes

- The renderer is a shaded **software rasterizer** with orthographic Z-up views, Gouraud
  vertex-normal shading plus a Blinn-Phong-style specular term and a gradient backdrop. It is
  separate from the CPU / GPU path tracer (`agent look`). For refraction and thickness-dependent tint, use [glass look overrides](examples/glass.look.json) on closed solids. The `glass` pipe preset alone is a color preset.
- Motion supports layered strips, two-bone IK and a desktop Graph/Dope Sheet canvas (key drag, box select, interpolation and Bezier handle tools); arbitrary constraint stacks remain out of scope. Validate asset budgets, physics, LODs and shading in your game.
- BSP CSG works by plane splitting on each mesh. Exact coplanar touching faces can produce
  sliver triangles; overlap boolean unions by a small epsilon or use `join` for separate
  shells. See `docs/architecture.md`.
- Reported metrics (`volume`, `area`, `bbox_min`, `bbox_max`) are in **script units**
  (`volume` in `unit³`, `area` in `unit²`), not exported meters.
- Platform coverage and measured performance are recorded in `docs/testing.md` and
  `docs/architecture.md`. Anything not measured there is marked unverified.

## Third-party notices

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for conceptual inspirations (Bob,
Sculta, CSG concepts) and the `wang-gui` dependency license note.

## Extended agent + game-asset toolchain (this branch)

- **Plugins (OpenIDEA-inspired)**: native `.wang` hot-reload plugins by default + optional pure-Wang WASM v1 sandbox; capability risk + consent ledger (`.vbuilder/grants.json`), git/HTTP install with provenance (`vbuilder-cli plugin install <url>`, `update`, `uninstall`, `sources`). See [docs/plugins.md](docs/plugins.md).
- **Precise agent edits + human coexistence**: `vbuilder-cli scene_state` / `patch` / `session` CLI and MCP tools edit exact `let` / `part` / `stage` / `check` lines with `base_rev` CAS and NDJSON journal; automatic saving checks the on-disk source before replacement.
- **Game coordinates & animated showcases**: `vbuilder-cli spec coords`, `vbuilder-cli export --target blackengine|unity|ue5`, `vbuilder-cli asset human|tilekit|weapon`, `vbuilder-cli compare blender`. Examples include [Noon](examples/characters/noon.vproject) and `examples/levels/european_house.vbuilder` (76 watertight parts, 200 cm grid). See [docs/game-assets.md](docs/game-assets.md) and [docs/blender-comparison.md](docs/blender-comparison.md).

## v0.6.0 — Blender-grade modeling kit + add-ons (production)

- **Blender-style operators** (`src/BlenderOps.wang`, strict watertight gate):
  `curve_tube`, `nurbs_patch`, `curve_array`, `profile_loft`, `rounded_box` (use `profile="round"` for spherical corners), `revolve`/`lathe`, `sweep`/`tube`, `bevel`, `inset`, `subdivide`,
  `smooth` (Taubin), `decimate` (watertight LOD), `weld`, `flip`, `recalc`, `hollow`/`solidify`, `uv`.
- **[Hair and folds](docs/spec.md#paths-array-and-studio-appearance)**. Use `curve_tube` with `aspect` to flatten a section, `roll` and `twist` to orient it, and `widths` to vary its thickness along the path. The caps and UVs follow the profile.
- **[Hollow cuffs and guards](docs/spec.md#hollow-profiles)**. Set `wall` on `profile_loft` to build an inner surface and two rims while preserving every exterior section. Each surface has its own UV strip.
- **[Built-in kits](docs/agent.md#built-in-kits-and-auto-lod)**: bevel cases, automatic LOD, socket characters, [ARC weapons and Relay recorders](docs/game-assets.md#equipment) with three detail tiers, and modifier presets. **Insert kit** and `model.kit` preserve editable stages and place gear at named sockets. Use `addon builtin`, MCP `addon_builtin` or Studio’s .wang tab without a plugin host.
- **Blender-style add-ons** (`vbuilder-cli addon list|info|run|enable|disable|catalog`, MCP `addon_*`):
  four bundled native `.wang` hot-reload add-ons in `examples/addons/` — `quick_hardsurface`,
  `blender_lod_chain`, `blender_character_sockets`, `blender_modifier_stack` — with category,
  properties panel, hotkey, `.vbuilder` templates and strict verification of generated scripts.
- **Desktop**: Layout, Motion, Script, Focus. Select a named object to locate its script declaration.
- Docs: [docs/addons.md](docs/addons.md), [docs/blender-comparison.md](docs/blender-comparison.md),
  [docs/cli.md](docs/cli.md), [docs/spec.md](docs/spec.md).

## Editing and project planning

Use `project import model.glb --static -o build/model.vproject` for a static copy, or open an OBJ/GLB in Studio and choose **Import all → Edit mesh**. For animated assets use [skin import](docs/skin-import.md) instead. [Agent tools](docs/agent.md) cover component selections, protected sets, topology, [UV layers](docs/uv-tools.md), [texture authoring](docs/texture-tools.md) and [timeline edits](docs/timeline.md).

Preview output conflicts with `project build FILE.vproject --dry-run --json`. [Project flow](docs/project-flow.md) covers active assets, versioned delivery and history. [CLI options](docs/cli.md) include static budgets, local queries and portable controls. [Unified development plan](PLAN.md) distinguishes targets from verified support.

### Editing and delivery tools

[Character bindings](docs/agent.md) can retain `retarget_height` in model units so that a saved rig or an added bone does not change library motion distances.

Start with the [CLI workflow](docs/cli.md#planning-history-and-direct-editing). Use `project import --static` for editable OBJ/GLB/glTF snapshots; JSON glTF needs explicit BIN paths. [Assets](docs/assets.md) lists references. [Agent](docs/agent.md) covers scene operations, measurement, [rig editing](docs/rig-edit.md), [pose baking](docs/pose-constraints.md) and static export. [Studio](docs/studio.md) has command search, per-preset bindings and a pipeline stack. [View fusion](docs/view-tools.md), [offline viewport](docs/viewport.md), geometry diagnostics and [delivery](docs/delivery.md) do not certify an engine import. [Extension inspection](docs/extensions.md) and [reproduction packs](docs/repro.md) are opt-in.

For tracked builds, use `project build P --job ID` and `project progress OUT_DIR ID`. [Cancellation and continuation](docs/project-flow.md) apply at source boundaries. [Proxy binding](docs/surface-bind.md), [face attributes](docs/face-attributes.md) and [geometry diagnostics](docs/geometry.md) have distinct topology requirements.
