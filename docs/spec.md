# vbuilder-pipe Specification

[Code Mode](agent.md#code-mode) runs in the Agent host. `code_search` accepts `query`, `offset` and `limit` for search or `name` alone for schema lookup. Its report uses `vbuilder.code.search/1`. `code_execute` takes a program string in `code`, an optional JSON object in `input` and an optional `commit` token. A successful `vbuilder.code.execute/1` report contains the returned `result`, `steps`, `calls` and `committed`. `vb.scene_state` includes the source `sha256`. A staged `vb.patch` requires `path`, `base_sha256` and `edits`. Inspect `preview` before sending its `commit_token` as `commit`. A successful write sets `committed` to true and adds a `receipt`.

[Compact Code Mode queries](agent.md#code-mode) on `vb.scene_state` with `compact:true` yield `vbuilder.scene.index/1` with `sha256`, `total`, `matches`, `offset`, `parts` and optional `next`. Each row contains `name`, `line` and `stage_count`. The selector accepts an exact `part` or a substring `query` and optional `offset`, `limit` and `expect_sha256`.

With `compact:true`, set `stages:true` to add pipeline strings to the selected rows. `vb.hair_generate` expands inline guides into `vbuilder.hair-source/1` with `source`, `count` and `sha256`. For [actor timelines](agent.md#retarget-edit-and-bake-a-take), `vb.motion_sample` returns `vbuilder.motion-sample/1` with rest joints and requested poses. `vb.motion_edit` returns `vbuilder.motion-edit/1` with the edited timeline and digest. `vb.motion_bake` stages a `vbuilder.motion-bake/1` preview for a new `.glb` or `.timeline.json`. A program may stage a single patch, motion bake or hair copy. Commit with the same program, input, dependencies and token.

[Hair guides](cli.md#hair-guides) use `vbuilder.hair-guides/1`. The document has a `palette` of named `#RRGGBB` colors and an array of `groups`. Each group has a unique `id`, a `locks` array and an optional common `pivot` or `normal`. Each lock has a unique part `id`, a palette key in `tone`, 2–256 `steps` and at least two `guide` rows of `[x,y,z,half_width]` in model units. For the default `blade`, an optional fifth number rolls that section in degrees. Supply either a scalp `pivot` or a fixed `normal` at lock or group scope. Adjust `arch`, `thickness` and `across` for a curved solid ribbon. For `kind:"filament"`, adjust `aspect`, `roll` and `twist` instead. The resulting scene remains editable without its guide file.

[Detail views](../examples/characters/wanxi/README.md#对照-pdf-的局部视图) accept an optional thirteenth column, a sample grid from 1 to 4. For grids above 1, each view record adds `sample_grid` and `visible_pixels` records fractional coverage in output pixels. Part masks require grid 1.

[Brush operations](agent.md#style-selected-hair-guides) use `vb.hair_edit` with inline `guides`, 1–256 ordered `ops` and optional `expect_sha256`. Select a `lock` or `group` for each `comb`, `width`, `roll`, `smooth` or `tone` operation. `vbuilder.hair-edit/1` returns `guides`, the original and resulting guide digests (`base_sha256`, `sha256`), changed lock IDs in source order (`changed`), their `count` and the number of `ops`. Any failure rejects the batch.

[Editable hair copies](agent.md#save-an-editable-hair-copy) use `vb.hair_open({path,template?})` to read an existing script and adjacent `hair.guides.json`. The `vbuilder.hair-pair/1` result includes `source` (absolute path), `revision` covering both files, their individual `source_sha256` and `guides_sha256`, parsed `guides` and optional `template` text. `vb.hair_save({source,expect_revision,guides,path})` stages `vbuilder.hair-copy/1` with `base_revision`, `source`, output `path`, `guide_path`, `sha256`, `guides_sha256`, `parts`, `locks` and `dry_run`. Both replies include `data_sha256` for the parsed, compact guide JSON used by `hair_edit`. `guides_sha256` covers the actual file, including whitespace. Only a new directory can be published.

The host action [agent pdf](cli.md#pdf-references) returns reference data. It introduces no file reads, execution or grammar changes in a scene.

[`anim lip-sync`](lipsync.md) emits a separate `vbuilder.timeline/1` document. Its `vbuilder.lip-sync/1` CLI receipt reports `out`, `offset_frames`, `fps` and `frames`. The model grammar is unchanged.

The editor's `--viewport-pbr FILE` and handoff `viewport_pbr` use a [Material view settings object](studio.md#gpu-视口). Optional `reflections` (0..1), `bounce` (0..2), `probes` (0..3) and `fog` (0..5) default to zero. Capture `viewport_gpu` reports `screen_lighting` (off, unavailable, paint overlay, cpu for software cel shading or the compute backend), `reflected_pixels`, `bounce_pixels`, `probe_rays`, `indirect_pixels` and `fog_pixels`. Counts can overlap. Set integer `paint_size` to 32..1024 to sample project slots in the GPU Material pass, or zero to disable. `paint_parts` counts uploaded sheets and `paint_triangles` counts submitted textured triangles after clipping.

Optional `face.normals.ellipsoid` settings in an Agent plan are documented in [face attributes](face-attributes.md#椭球引导). The `face_normal_guide` entry in Agent spec describes the vectors and strength range.

Agent viewport requests accept `width` and `height` from 64 to 4096 px each. The same bounds apply to the CLI and MCP. A visibility range retains its own 67,108,864 pixel budget.

Optional `face_light` on agent viewport selects cel shading and echoes the validated [vbuilder.face-light/1 profile](agent.md#face-light). `agent texture` accepts `channel:"face_light"` and the same `profile` object for a linear RGBA8 UV bake. The result echoes `profile` and `agent spec` describes the channel order in `texture_face_light`. Desktop captures instead report `face_light_part` and `face_light_angle` when active.

Agent viewport requests accept `shading` (`material` by default, `studio`, `solid`, `wire` or `cel`). The report echoes `shading`. `viewport_pbr` requires `material`.

`viewport_gpu.residency` reports current `input_capacity_bytes` and cumulative `logical_bytes`, `uploaded_bytes`, `input_allocations`, `unchanged_inputs` and `submissions` for the device session. Transfers count writes into Metal shared memory or D3D11 buffer updates. This excludes display memory and output buffers.

The [Agent viewport](agent.md#material-viewport) reports `vbuilder.agent-viewport/1` with the evaluated frame, normalized view settings, compute paths, visible part count, pixel coverage and RGBA digest. Local publication adds the PNG digest. The input revision matches `agent inspect` or `agent scene`.

For linked scenes, `shot_camera:true` selects the active timeline camera. `viewport_gpu.shot_camera` reports the binding and `viewport_gpu.frustum` counts culled, clipped and emitted triangles. See [shot projection](scene-timeline.md#shot-viewport).

`agent viewport` accepts a [dry-run visibility range](agent.md#visibility-over-time) in place of one frame. Each `vbuilder.agent-visibility/1` result preserves the per-frame raster, mask and device observations at one source revision.

The host stores [Action and NLA sources](blend.md#editable-action-stacks) as `vbuilder.motion-stack/1`. A `vbuilder.stack-report/1` includes available candidates and, when selected, the edited graph and baked channels.

[Gas recipes](agent.md#smoke-and-fire) use `model.gas`. Reports use `vbuilder.gas/1` and sampled RGB data uses `vbuilder.volume/1` with a linear PNG atlas and a metre-scale box.

[Geometry fields](agent.md#geometry-fields) use `model.field` with a `vbuilder.field/1` graph. Receipts include `requested_device`, `device`, `backend`, `dispatches`, `steps`, `states`, `node_evaluations`, `graph_sha256` and `max_offset`. Auto fallback records `fallback_reason`.

[Static GLB selection](agent.md#static-part-selection) accepts `part` or an ordered, unique, nonempty `parts` array. Both export actions report `parts`, `corners_checked`, `unit_scale` and `bytes`.

`model.ink` accepts optional `planes` for separate drawing-layer parts and returns `detail.planes` in that mode. See the [plane fields](agent.md#ink-relief).

[`model.ink`](agent.md#ink-relief) adds `mode` (ribbon or relief), with optional relief `device`, `grid` and `depth`. Detail includes the mode. Relief adds `grid_width`, `grid_height`, `pitch_px`, `segment_samples`, `depth`, `topology_backend` and device diagnostics.

[`model.text`](agent.md#outline-lettering) also accepts an object `font:{file,sha256,face?,segments?,layout?}` for TrueType, CFF 1 or default-instance CFF2 outlines. `layout` accepts `simple` (default), `auto`, `ltr` or `rtl`. Receipts include `harfbuzz` (library version) and `direction` when the optional backend runs. The receipt adds `font:"opentype"`, `font_sha256`, `face`, `segments`, `counter_holes`, `islands` and `units_per_em` alongside glyph count, width, height and depth.

Studio context includes `lettering` (the pending operation) and `lettering_result` (its evaluated detail) while the lettering preview is valid.

[Film ink](film.md#animated-ink) accepts empty layers and optional stroke `gaps` containing up to 4,096 distinct hidden frames within the inclusive stroke range.

Optional [`extrude`](agent.md#face-extrusion) names a face mask output. The receipt additionally reports `selected_faces`, `boundary_loops`, `side_triangles` and `topology_backend`.

`model.field` also accepts [`vbuilder.geometry/1`](agent.md#geometry-graphs) with 1–16 ordered input, field, scatter, transform and join nodes and a named output. The result adds `output` and ordered `stages`.

[Look framing](agent.md#look-and-brush) accepts optional `frame_fill` from 0.05 to 1. The camera result then includes the fraction, sensor offsets `sensor_x` and `sensor_y`, and `pixel_pitch`.
When a Fields preview matches the active selection and document generation, `vbuilder.studio.context/1` includes the `field` operation and `field_result` compute receipt.

The host reads [USD sessions](exchange-import.md#static-usda-layers) as `vbuilder.usd-layers/1` and reports `vbuilder.usd-composition/1`. A mesh copy uses metre-scale snapshots.

An asset-linked prop can declare an [animated `array`](scene-timeline.md#animated-prop-arrays) of distribution and modifier nodes. Samples include `instances` in stable order as column-major affine matrices in Z-up scene units.
A `field` modifier accepts a `vbuilder.field/1` graph, optional `drivers`, `channels`, `keys` and `target` (`translate` or `rotate`). See [field-driven props](scene-timeline.md#field-driven-props).

[Shared prop assets](scene-timeline.md#shared-prop-assets) use `props` paths, prop `asset` indices and optional attachment `inherit_rotation`. Cast manifests include prop GLB checksums and geometry readback errors. Desktop `viewport_gpu` reports `prop_gpu_vertices`, `prop_cpu_vertices` and `prop_reason`.

A [scene timeline](scene-timeline.md#linked-projects) may reference bound character files via `projects`. The zero-based actor `rig` selects a project. This field belongs to the scene JSON. The derived [`vbuilder.cast-delivery/1`](scene-timeline.md#cast-export) manifest links inclusive actor windows to GLB animations, checksums and scene samples.

Preview contract (host only): `eval`/`run` with `--render` and `convert` with a PNG output support `--shading studio|cel` (default `studio`). MCP `render.shading` accepts the same values. A cel PNG adds `"shading":"cel"` to the report's `render` object. Other previews retain their existing report shape. The option has no effect on mesh-only writes. No pipe keyword, material tag, mesh hash or export setting is added. See [preview examples](cli.md#cel-preview-without-changing-an-export).

Desktop capture metadata (not pipe syntax): `viewport_gpu` contains `device`, `backend`, `reason`, `gpu_frames`, `triangles` and `tile_references`. Skinning is reported separately: `skinning` (none, cpu, mixed, d3d11-compute or metal-compute), `skin_reason`, `gpu_skin_frames` and `skinned_vertices`. The vertex counter covers GPU skinning on the current frame. The two frame counters are cumulative for the window. `scene_actors` lists IDs in draw order for simultaneous playback. `mixed` indicates both CPU and GPU skinning in the frame.

## Body capture

[Code Mode](agent.md#solve-body-motion-from-a-local-recording) exposes two read-only methods. `vb.body_capture({paths,fps,start?,step?,count?,allowMissing?})` uses Apple Vision locally on macOS 14+. Supply 1–240 upright PNGs or one supported movie (MP4 or VP8 WebM). Keep each source within 64 MiB. Video sampling defaults to frame 0, stride 1 and one sample. Provide the output rate as an integer 1–120 or a timeline ratio such as `[30000,1001]`. The response includes the decoder, dimensions, detected body frame count and zero-based `missing` indices. With `allowMissing:true`, frames without an unambiguous 3D pose contain empty joints. Multiple detections set `ambiguous:true`. At least one frame must contain a body.

`vb.motion_solve` accepts a rigged project and an inline `capture` with the following fields.

| Field | Contract |
|---|---|
| `schema`, `dimension`, `fps` | `vbuilder.body-capture/1`, 3, timeline rate |
| `space` | `root-z-up-m` or `world-z-up-m`, in metres. Vision uses camera right as +X, up as +Z and toward the camera as −Y. |
| `frames` | Ordered observations with increasing integer `frame` indices from 0 through at most 3600, `joints` and optional `confidence` from 0 to 1 |
| `joints` | Each value is `[x,y,z]` or `[x,y,z,confidence]`. Use `root`, `spine`, `centerShoulder`, `centerHead`, `topHead` and both `left` and `right` prefixes on `Hip`, `Knee`, `Ankle`, `Shoulder`, `Elbow`, `Wrist`. |

`vbuilder.capture-solve/1` includes `timeline`, `timeline_sha256`, project and bank revisions, sample, frame, track and key counts, `scale`, `root`, `camera_reflected_x`, `filled` and `rejected` joint counts. A single observation holds for one frame interval. Longer takes end at the last sample. A low-confidence or missing joint must have a reliable observation in the same take. Repair obeys `max_gap`. Unmarked or populated multi-person frames fail. Use `vb.motion_sample` to inspect the timeline before publication.

## Binding and morph host contract

`timeline scene replace-take` produces a fresh `vbuilder.timeline/1` with the selected motion channels replaced. The `vbuilder.scene-timeline/1` result includes `ok`, `op`, `actor` and `output` on success or `ok` and `error` on failure.

[`rig.modules`](agent.md#modular-control-rigs) accepts `preset:"humanoid"`, a `vbuilder.control-template/1` or `clear:true`. It stores `rigJoints[].controlTemplate` by stable joint identity. `rig.control_rig` is a derived `vbuilder.control-rig/1` with portable template, build order and controls. `anim.control` keys FK handles and `anim.body_ik` accepts goal handles.

[`anim.body_ik`](agent.md#whole-body-ik) writes sampled FK layers. Its receipt reports `converged`, `iterations`, `layers`, `max_error`, `tolerance` and `effectors[{bone,frame,max_error}]` in model units.

Object `attributes` map names to linear `[seconds,value]` tracks. [Scalar connections](scene-constraints.md#scalar-connections) use `type:"connect"` with `input`, `output`, optional `remap`, `gain` and `bias`. Scene samples include named values under `attributes`. Constraint reports include the evaluated `intensity` on lights.

The desktop [constraint graph](scene-constraints.md#desktop-graph-editor) uses `vbuilder.scene-constraints/1`. The shared validator rejects non-string node references, malformed XYZ vectors and non-boolean follow aim flags before solving.

In [multi-object takes](scene-timeline.md), `transform.keys` accepts 4, 7 or 10 columns. Each row gives seconds, XYZ position, optional XYZ Euler degrees and optional XYZ scale in (0,100000]. Missing scale uses the track default. Linear `camera.target_keys` rows contain seconds and world XYZ and exclude `camera.follow`. Times must ascend on whole frames. Range reports add `frames[].camera_binding`. A successful [constraint bake](scene-constraints.md#bake-an-editable-take) adds `baked_timeline` to the constraint report.

`vbuilder.binding/1` accepts optional numeric `retarget_height` in (0, 1e9] **model units**. It preserves reference height for retargeting library translations, not mesh scale. Omitted values retain the legacy maximum distance from the root head to a bone head or tail, with minimum 1e-6. It is not a pipe argument.

[Shapes](morph.md) are optional in `vbuilder.binding/1` and `vbuilder.timeline/1`:
a unique `(part,name)`, sparse XYZ offsets on original IDs, optional default and
local joint drivers in a binding; frame/weight pairs in a timeline. Evaluate
the default or keyed value times all gains, sum offsets and then skin. One
skin row encoding per part: `rigid`, `rows`, `uniform` or checksummed `packed`.
Agent edits, sampling and GLB morph budgets do not extend pipe grammar.
Project `grooms` rows store the active source, generated part, settings and scalp, output mesh and optional skin SHA-256 digests. [Groom operations](agent.md#scalp-grooming) support deterministic rebuilds, density edits and detach. Inspect the active recipe at `parts[].groom`.

[`mesh.loft`](agent.md#profile-loft) takes ordered `loops`, `segments`, `twist`, `interpolation` and optional cubic `tension`. The receipt adds `profile_width`, `loft_spans` and `loft_segments`.

`uv.pack` accepts [`lock_groups`](uv-tools.md#uv-锁定组) of disjoint island IDs and boolean `keep_overlap`. A position lock on any member pins the group. Desktop UV context adds `active_lock_group` and the active packing options.

The [UDIM layout](uv-tools.md#udim) option `tiles` belongs to Agent `uv.pack` and UV probes, not the pipe `uv()` stage.
[Level modules](game-assets.md#nested-modules) are local to the built-in level recipe. With modules, the `vbuilder.level/1` result adds `modules_sha256` and `resolved` entries containing a leaf `path`, world-grid `piece` and inherited quarter-turn `spin`. Supplying `modules_sha256` pins the next expansion. The generated source brackets module parts with `# game-batch/1 DIGEST RECIPE` and `# game-batch-end/1`. Studio copies `{replace_batch_sha256, layout}` for a guarded batch replacement. The CLI takes the inner layout only.
Level edges also accept `arch` and `rail` with the same slot and quarter-turn rules as `door`. [Arcade construction](game-assets.md#arcade-construction) preserves individual collision boxes.
Level `floor`, `room`, `house` and `stairs` pieces accept optional boolean `inlay`, default false. Generated trim shares the support collider. Rails have separate bounds.
`kind: fixture` requires inline `source`. Optional [fixtures](game-assets.md#fixtures) records in `vbuilder.level/1` and `vbuilder.level-delivery/1` include `parts`, `origin`, `forward`, `source_unit` and `source_sha256`.
Optional `tile` 1001–1100 selects a [numbered texture](texture-tools.md#udim) in an embedded channel or a single output PNG. `agent texture` also accepts a connected `vbuilder.material-graph/1` in `graph`. Results include `tile` and `graph:true` when requested.
Binding targets optionally carry [`inbetweens`](morph.md#in-between-shapes), up to 64 ordered `{shape,at}` references on the same part, with 0 < at < 1. Detached targets use their own curves.

[`cloth.bake`](agent.md#mesh-cloth) writes `clothBakes[]` records with `source`, `part`, `settings` and `targets[{name,sha256}]` plus ordinary binding shapes and timeline weights. Agent inspection exposes the matching record in `parts[].cloth_bake`. The edit receipt separates `substep_contacts` and `frame_contacts`.

Each binding skin can store [`delta_mush`](agent.md#delta-mush) with `iterations`, `step`, `strength` and `pin_border`. Viewport data counts `delta_mush_gpu_vertices` and `delta_mush_cpu_vertices`. Filtered Agent bakes report `delta_mush_correctives` and `delta_mush_rebound_vertices`.

In `vbuilder.binding/1`, each skin may contain `dq_blend`, one number in [0,1] per original vertex. Omission selects linear skinning. [Dual quaternion paint](agent.md#dual-quaternion-skinning) uses `skin.blend`. Animated GLB bake receipts report `dq_correctives` and `dq_rebound_vertices` when enabled.

[Weight layers](agent.md#weight-layers) are optional project metadata in `skinLayers`. Each active source and part has one topology signature, a packed base and up to 32 ordered sparse targets. The optional `mask` array aligns with the layer's ascending `ids`. Each value is in 0..1 and defaults to one when the array is absent. `action:"mask"` changes only those values. Inspection includes `masked_vertices`, receipts count `mask_changed` and vertex probes return `skin_layers` with `name`, `mask` and `factor`. The binding contains their evaluated four-influence result. A [mirror](agent.md#weight-layers) operation persists `axis`, `origin`, `tolerance` and the disjoint joint pairs in `skinLayers[].mirror`. Agent inspection returns `skin_mirror` for configured parts. Each edit reports `mirrored_rows` and `max_match_distance`.
Agent `skin.hammer` rebuilds selected skin rows from the surrounding mesh and reports `detail.rings` without changing topology.
For XYZ rotation continuity use [timeline](timeline.md) `anim.unwrap` with optional boolean `joint_xyz` (default false), or [curve-edit](curve-edit.md) `euler_filter` with three synchronized channels. Neither adds a pipe operator.
Timeline joint tracks with `curve:"graph"` support independent axis keys: a numeric cell is linear, `null` skips that axis and a point object carries `value`, interpolation and tangent handles. See [timeline](timeline.md) for the sparse row format.
For a cut strip, `phase` is in source seconds, `fadeWindow` holds elapsed and total envelope seconds, and `openEnd` excludes the cut frame from the left segment. All three fields are optional.

## Production host contract

Level fixtures accept optional `collision` (`box` or `mesh`). Mesh fixtures expose `fixtures[].collision` and `collision_boxes[].shape` as `mesh` with the named part supplying the collider. Rigid level summaries count them separately in `meshes`.

When architectural doors exist, `walk.doorways[]` links each `door` index to `inside` and `outside` walk nodes (−1 if unavailable). `status` is `connected`, `open_edge`, `unsupported` or `blocked`. A blocked crossing identifies its `blocker` part.

Level reports and `asset.extras.level` expose [`walk`](game-assets.md#walk-paths) (`vbuilder.level-walk/1`) with node indices, undirected links, islands and spawn or stair issues.

[Fitted interiors](game-assets.md#fitted-interiors) use level pieces `kitchen` and `cabinet`. When present, `layout.fittings` and `asset.extras.level.fittings` contain `kind,part,bays,upper,width,depth,height,worktop,forward` in their respective coordinate spaces.

The [level delivery contract](game-assets.md#level-delivery) applies to GLB/glTF exports with profile `level_tile` or `tile`. Static scenes with batch markers and no explicit profile default to `level_tile` and an origin pivot unless a pivot was specified. Ordinary and nested stamps use the same batch comments. Optional `asset.extras.level` and manifest `level` use `vbuilder.level-delivery/1` with `unit`, `up`, `handedness`, `grid_m`, `story_m`, `batch_sha256`, `untracked_parts`, `collision_boxes`, `doorways`, `stairs` and `spawns`. Invalid batches fail with `E_LEVEL`.

[Production](production.md) is a CLI-only workflow. `vbuilder.production/1` references one source, pinned Agent plan, film and budgets. Prepare writes `vbuilder.production-proof/1`; deliver consumes a matching external `vbuilder.production-review/1` and writes `vbuilder.production-package/1` last. Verify requires its SHA-256. All three return `vbuilder.production-report/1` with `ok`, `runtime_verified:false` and error `code` / `message` on failure.

## Film host contract

`vbuilder.sequence/1` defines ordered silent video strips, half-open sync-aligned cuts, a non-destructive edit history and output fps. [Contract](film.md#non-destructive-strip-editing). The `sequence` and `splice` actions use the existing film report envelope.

Optional shot `ink` and `paper` use the [animated drawing contract](film.md#animated-ink). Read-only CLI/MCP action `ink` samples stroke coordinates and appearance without a media file.

Optional `shots[].particles`: [emission, local space and budget contract](film.md#particle-fx). `film particles` and `film audit` are read-only. CLI-only `film particle-cache` writes a `vbuilder.particles/1` JSONL header followed by one frame per line, never GLB geometry.

[`vbuilder.film/1`](film.md) is a non-executable JSON document separate from the pipe language.
Film revisions cover sheet bytes, evaluated asset revisions and renderer version. Actors reference
original part names and vertex IDs; shot-local transforms use metres and XYZ degrees. The output
clock uses integer frame numbers and an integer or rational fps. CLI/MCP reports use
`vbuilder.film-report/1`. New PNG proofs and reel cache entries are paired with
`vbuilder.film.frame/1` and `vbuilder.film.reel/1` receipts. No operator or language version change.

## Guarded mesh revisions

### Local refinement

### Multiresolution sculpting

`mesh |> multires(level, detail="[]")` evaluates level 0 (the input cage) through 5. Each additional Catmull-Clark step keeps the previous polygon rings, triangulating only for display. The first step treats each indexed triangle as a face. Preserve corner UV seams and the original material. The display budget is 524,288 triangles.

The optional JSON string contains at most 32,768 distinct `[level,vertex,dx,dy,dz]` rows (2 MiB). Offsets are in model axes and author units. Each layer adds its offsets after subdivision and before the next level. Finer layers remain dormant until displayed, when their vertex IDs are checked. Keep the input connectivity and vertex order stable across edits. Use [desktop and Agent level editing](agent.md#multiresolution-sculpting) to retain the full stack. Projected detail uses the same rows and remains editable even if the reference is later removed.

`mesh |> refine(edge_length, passes=1)` bisects edges longer than the positive threshold (≤1e9 author units). Optional `center=(x,y,z), radius=r` together select vertices inside a sphere: only edges touching selected vertices or their new midpoints split. Each pass retriangulates both sides of a split with a shared midpoint and independent corner UVs. Only edge length can be positional after the mesh. Use 1..5 passes; this is a pass budget, not a guarantee of final edge length. Requires consistent edge winding, at most 250,000 vertices and 500,000 triangles. No edge collapse or smoothing in `refine`. The separate [Agent edit](agent.md#adaptive-sculpt) supports `collapse_ratio` (0..0.5, default 0) between refinement and sculpting. For symmetry opt into `paired_collapse:true`. `model.remesh` is an independent [Agent operation](agent.md#solid-remesh) that produces a new indexed mesh, not an in-place pipe stage; its `quad`, `voxel` and `field` (QEF distance-field dual contouring) methods share the solid occupancy and BVH signed-distance sampler.

For branching solids `method:"branch"` refines a field cage after optional flow and relaxation. Omit `rings` for all strips or give 1..32 objects with scene-space `center`, nonzero `axis` and positive `radius`. The receipt adds `solver:"branch_loops"`, `coarse_quads`, `closed_strips`, `split_strips`, `crossings`, `projection_candidates` (accepted before repair) and `repair_passes`. Up to 32 splits also report `ring_ranges` with `first_vertex`, `count` and zero-based `guide` (−1 in automatic mode). See [solid remesh](agent.md#solid-remesh).

For a single unbranched solid or hollow sleeve, `method:"limb"` uses `grid` longitudinal intervals (16..96), optional `axis` (nonzero vector), `sides` (8..96, multiple of four, default 24) and `joint` (0.1..0.9 along the axis, default 0.5). This method excludes `relax`, `flow` and `bend_zones`. The receipt includes `solver:"limb_rings"`, `rings`, `sides`, zero-based `joint_ring` and `volume_ratio` instead of voxel spacing and occupancy. A through-bore adds `inner_offset` and `sampled_wall_min` in source units. All limb results include generated UVs.

On `quad` and `field`, `flow` is an optional integer from 0 to 8 (default 0). A positive value enables curvature-guided quad edge rotations. Optional `bend_zones` requires positive flow and 1–32 objects with `center` (three numbers) and positive `radius` in source units. A pole has a quad valence other than four. The [remesh receipt](agent.md#solid-remesh) records pole counts before and after optimization.

### Paths, array and studio appearance

For a tapered lock of hair or a raised cloth fold, control the cross-section of `curve_tube` independently of its centerline.

```vbuilder
part "lock" = curve_tube([(0,0,18),(3,2,10),(2,0,0)],radius=1.2,end_radius=0.04,aspect=0.32,roll=12,twist=-40,widths=[0.7,1.4,1],segments=48,sides=16)
```

At normalized arc distance `t`, the first semi-axis is the linear taper from `radius` to `end_radius` multiplied by the interpolated width. The second semi-axis is the first times `aspect`. An empty `widths` gives a factor of one. Otherwise supply 2 to `segments+1` numbers spaced evenly from root to tip. Factors between keys interpolate linearly. To sample each key exactly, pick a segment count divisible by the number of intervals. Each factor and `aspect` must be in 0.0001..10000. Both sampled semi-axes must be positive and at most 1e6.

The initial width axis follows the normalized cross product of +Y and the tangent. For an absolute tangent Y component of at least 0.92 it uses +Z instead of +Y. The second axis is tangent cross width. Parallel transport carries these axes along the path. The right-handed section angle about the tangent is `roll + t * twist` in degrees, with `abs(roll) <= 360000` and `abs(twist) < 90 * segments`. The separate `turns` option orbits the strand centers in revolutions. For thin sections use enough segments to avoid folding a twisted quad over itself.

`mesh |> curve_array(points, count=8, kind="nurbs", degree=auto, weights=[], turns=0)` or `curve_array(mesh, points, count, ...)` makes 2..4097 copies; local +Z follows the tangent, turns are total roll revolutions. At most 1M vertices and 2M triangles. The mesh origin follows the curve; material and corner UVs are copied.

### Capability inventory

The `vbuilder.blender.comparison/1`, `vbuilder.maya.comparison/1` and `vbuilder.plugins.comparison/1` reports contain `target`, `areas`, `counts`, `area_percent` and `basis`. Each area has `area`, a reference field named after `target`, `status`, `vbuilder`, `notes` and `related_test` (empty for missing tasks). `counts.total` and `counts.not_native` refer to the selected list. See [scope](blender-replacement.md) and [rounding](blender-comparison.md).

### Even panel insets

`mesh |> panel_inset(faces, thickness, depth=0, segments=1, individual=false, side_chart=optional)` offsets each boundary inward by a perpendicular distance in author units, not a distance toward the centroid. Supply unique zero-based triangle IDs. Grouped faces must be coplanar, consistently oriented and bounded by disjoint contours. Holes expand while the exterior contracts. Alternatively `individual=true` operates on each triangle in its own plane. Thickness (0,1e9], depth ±1e9; positive depth raises the panel, negative cuts a recess. One to 32 rings use linear width and cubic smoothstep depth. Only faces and thickness can be positional after the mesh.

Cap triangle IDs, corner UVs and material stay in place. Interior cap vertices move only along the normal. Rim UVs span the combined perimeter and normalized profile. Collapsing edges and inverted cap triangles reject the operation. No global collision or UV overlap test. Maximum 1M output vertices / 2M triangles for the default. With named `side_chart=(u0,v0,u1,v1)`, the existing side-strip geometry is unchanged and only its appended UV corners map into a strictly disjoint source-UV bounding-box rectangle, with the tighter validated [direct profile limits](geometry.md#explicit-panel-inset-side-chart-direct-geometry-api). Complete finite nondegenerate source UVs are required; omitting the chart retains old defaults. [Example](../examples/panel_inset.vbuilder).

### UV seam editing

This is an Agent/Studio operation, not new pipe syntax. `uv.stitch` accepts optional `anchor_face` for a two-island similarity fit; omitting it retains corner averaging. Studio UV handoff includes `edge_mode` and, in that mode, `edges` as vertex pairs and `active_face` (−1 if none). See [UV tools](uv-tools.md).

### Surface scatter

`prop |> scatter(surface, count=32, seed=1, min_distance=0, min_scale=1, max_scale=min_scale, min_up=-1, max_up=1, min_z=-1e9, max_z=1e9, spin=360, offset=0, align=true, density=[])`. Only surface (a mesh) and count may be positional after the source. Output contains **copies only**, with the source material and corner UVs, in placement order. Center the prop's base at the origin before scattering. See [example](../examples/scatter.vbuilder).

- Sample by triangle area, skipping degenerate triangles. Filter by face normal Z in [−1,1] and sample height in ±1e9 before offset. Optional density is one 0..1 weight per surface vertex, interpolated across each triangle. Zero-weight regions cannot receive samples.
- Move the source origin along the surface normal by `offset` (±1e9). Align local +Z to that normal or keep upright with `align=false`. Random spin is 0..spin degrees (limit 360); scale is uniform between positive bounds ≤10000. Minimum 3D distance between **offset origins** is 0 (off) or 1e-6..1e9; this does not test prop collisions.
- Integer count 1..100000 and seed 1..2147483646. At most 2M surface vertices and triangles, 1M output vertices and 2M output triangles. Up to min(64×count+64,500000) attempts and 5M neighbor comparisons; no partial result if placement fails. Same seed and ordered inputs reproduce placements.

### Curve deformation

`mesh |> curve_deform(points, axis="z", kind="nurbs", segments=96, start=0, end=1, scale=1, end_scale=scale, roll=0, turns=0)` uses the source extent along `x`, `y`, `z` or a negative axis (e.g. `"-x"`) to fit the existing vertices to an arc interval (0 ≤ start < end ≤ 1). Keep the profile centered on the chosen axis through the origin. The right-handed cross-section basis is YZ for +X, ZX for +Y, XY for +Z; a negative axis also reverses the second transverse direction. Rotate by initial `roll` in degrees (±360000) plus total twist in revolutions, and linearly interpolate positive profile scales up to 10000. Use 1..4096 path segments. No new geometry: add longitudinal subdivisions **before** deforming a coarse mesh. Up to 1M vertices. UVs and index buffers stay in place.

Optional `area_guard=(min_ratio,max_ratio)` bounds the accepted per-triangle area ratio of the deformed candidate relative to its source. Finite inclusive bounds 1e-6..1,000,000; the guarded profile checks at most 65,536 vertices/131,072 faces, finite coordinates and UVs, valid indices, nondegenerate faces and exact index/UV bit retention. Invalid candidates fail with E_VALUE; the default curve path is unchanged. It is not an inversion, collision or global self-intersection test.

All four curve tools take a flat list of 2..4096 XYZ tuples (coordinates within ±1e6). Only the first two tool parameters can be positional. Optional weights are per control in 1e-6..1e6. `auto` means omit the degree: each clamped uniform rational B-spline dimension uses min(3, controls−1), with explicit degrees 1..7 below the control count. Paths also take `kind="bezier"` (piecewise cubic, 3k+1 controls) or `"poly"` (degree one), without a degree option. Paths use sampled arc length, parallel transport and up to ±1024 turns. No collision removal: inspect self-intersections, especially with thick profiles. See [example](../examples/curve_studio.vbuilder).

`agent devices` explicitly probes compute capability without a model and returns `result.schema:"vbuilder.look-devices/1"`. `vbuilder.look/1` accepts `device: cpu|gpu|auto` (default `cpu`) and an optional hardware `adapter` index for `gpu` (DXGI on Windows, system-default 0 on macOS arm64). `metal-compute` reports `unified_memory:true` instead of assuming a discrete VRAM capacity. The [result](agent.md#look-and-brush) distinguishes requested and actual execution backend; GPU results separately count `dispatches` (tracing) and `post_dispatches` (filtering/output). Hardware allows up to 8,388,608 pixels and 67,108,864 camera samples; `agent spec` reports independent `look.cpu_limits` and `look.gpu_limits`. Set `projection:"perspective"` to enable `fov`, `aperture`, `focus_part` and `focus_offset`; `result.camera` reports the fitted lens. This does not select the raster viewport.

[Flipbooks](texture-tools.md#flipbook) are optional material image metadata (`material.image` or `material.flipbook`), not pipe syntax. Texture and look requests accept `time` in seconds; `sheet` on a texture request emits a PNG atlas with a reusable `flipbook` descriptor. `image_slot` selects the embedded base image on a look override.

The native [tool kits](agent.md#built-in-kits-and-auto-lod) emit existing pipe syntax. `vbuilder.builtin/1` returns `id`, `ok`, resolved `args`, `parts`, `sockets`, source text in `result_json` and optional `lod_group` or `layout` ([vbuilder.level/1](game-assets.md#level-layout)); failures contain `error`. The MCP `addon_builtin` result carries the serialized report in `content[0].text`. `weapon` uses `length_cm` (30..300) and `style` (`blockout` default or `arc`). `prop` uses `length_cm` (8..90, default 18) and `style` (`relay`). Both accept integer `lod` (0 default, 1, 2). Blockout only accepts 0. `bevel` accepts optional `lod_segments` with up to five strictly decreasing positive counts below `segments`. `model.kit` takes `id` (bevel, lod, character, weapon, prop or modifier), `name` and optional `args`, `anchor`, `offset` and `rotation`. Both vectors have three components. See [placement and receipt](agent.md#built-in-kits-and-auto-lod). `model.lod` and `model.kit` are Agent operations.

For WAV/FLAC mux and audio composites, optional `audio_codec: "aac"` selects AAC-LC. Report fields include `audio_codec: "aac-lc"`, `priming` and `tail`. The revision covers the encoded audio. The CLI option is `--audio-codec aac`. Omit the field for PCM.

[AAC film actions](film.md#attach-encoded-aac) accept a paired optional `priming` (1024) and `tail` (0–1023) on `mux`. For this wang-av MP4 profile, `mux`, `audio` and `verify` return `video`, `frames`, `audio_codec:"aac-lc"`, `sample_rate:48000`, `channels`, `priming`, `tail`, presentation `audio_samples` and `decoded:false`. The revision includes the trim. There is no WAV digest or extraction for AAC.

[PCM film actions](film.md#attach-a-pcm-soundtrack) accept PCM, float, IMA ADPCM and Microsoft ADPCM WAV inputs to `mux`. Both `mux` and `audio` report `frames`, `audio_codec`, `sample_rate`, `channels`, `audio_samples` per channel, `revision_sha256`, `wav_sha256` and optional file `sha256`. `mux` also reports `delay_samples` and `copied_samples`. `verify` includes audio format and sample count for this layout.

[Film composite](film.md#composite-overlays) accepts `vbuilder.sequence/1` with explicit `out` and optional `overlay` or `audio` strip objects. WAV, FLAC and M4A strips require `audio.start`. A separate strip with `audio.start` selects sound from an MP4 source. Its picture strips remain silent. The revision includes the mixed WAV digest when sound is active. Active audio adds `audio_strips`, `audio_samples` (stereo sample frames) and `wav_sha256` and requires MP4 output. `film spec` lists composite `inputs` (portable AVC MP4, system MP4, wang-av VP8 WebM, optional FFmpeg 7 VP9 WebM, WAV, FLAC, M4A or MP4 audio track) and `outputs` (`mp4`, `webm`, `avi`, `mov`). The `vbuilder.film-report/1` response includes `device` (`Metal`, `D3D11` or `cpu`), `decoded`, `frame`, `frames`, `width`, `height`, `rgba_sha256`, `revision_sha256` and optional output `sha256`.

[Film decode](film.md#decode-a-frame) returns `vbuilder.film-report/1` with `decoded`, `frame`, `frames`, `width`, `height`, `delay_us`, `rgba_sha256`, `revision_sha256` and optional output `sha256`. For system MP4, `delay_us` follows presentation times and the final sample duration. GIF delay zero is preserved. For wang-av WebM, `delay_us` follows the explicit block duration.

[Send to Unreal](delivery.md#send-to-unreal) is a separate PowerShell entry point. Its `vbuilder.unreal-transfer/1` receipt includes `operation`, `class`, `meshes`, `triangles`, `sha256` and `live_verified`. Live successes include `packages` and `source`. A reimport also reports `previous_sha256`. Offline validation cannot claim live import.

In `vbuilder.look/1`, `photons` selects 0..65536 area light paths for glass caustics. The default is zero. See [limits and result fields](agent.md#look-and-brush).

An optional `vbuilder.look/1` field `lut` accepts `cube` (IRIDAS 3D table text), optional `sha256` of that exact text and `strength` from 0 to 1 (default 1). The file importer accepts ASCII up to 4 MiB, 40,000 line breaks and 1,024 bytes per line. Set `LUT_3D_SIZE` to 2..33. Optional `DOMAIN_MIN` and `DOMAIN_MAX` default to black and white. Each channel span must be at least 0.000001. Entries and bounds have maximum absolute value 65,504. Beauty output uses tetrahedral interpolation on the clamped display color and reports `lut_sha256`. Auxiliary passes skip the grade.

`mesh.brush` is a replayable mesh edit; `vbuilder.look/1` is a separate [render request](agent.md#look-and-brush), not a pipe token. The [Agent operation `material.bake_pbr`](agent.md#bake-graph-factors) takes one sample, a sample array or a UV grid and records every connected PBR output socket. The comparison API reports `native`, `partial` or `missing`; `counts.not_goal` remains zero for older readers.

`mesh.circle`, `mesh.space` and `mesh.straighten` are [Agent plan operations](agent.md#loop-tools), not new pipeline syntax. The desktop and Agent both encode their result with the existing `mesh_patch` stage. Neither glass appearance nor `--ui-map` capture metadata is part of a scene file.

Timeline reports, skeletal FBX animation metadata and loss counts, Agent joint samples with velocities, root motion reports and extracted curves, equipment timelines and manifests retain rounded `fps` and expose exact `fps_num` and `fps_den`. Reinjection checks the pair when present.

The [Agent operation `equip.garment`](equip-events.md#garment-meshes) evaluates one named part in the model unit. An addition uses `mesh_snapshot` and a replacement uses `mesh_patch`. The binding stores fresh weights in original vertex order.

`mesh |> mesh_patch(sha256)` applies the inert `#@vpatch1 <sha256> <payload>` record in this
document. [Agent edits](agent.md) generate these records. The outer SHA-256 hashes the ASCII payload;
the first 64 characters pin the upstream VBM1/VBM2 binary at author scale. Mode D carries sorted,
unique position and UV corner deltas (little-endian u32 counts followed by u32 IDs and f64 XYZ/UV);
mode F carries a replacement VBM1/VBM2 binary for topology, material or dense changes. Both are hex
encoded after the one-letter mode. No code, paths or plugin loading. Missing, stale, duplicated,
out-of-range or corrupt records fail evaluation rather than silently moving another vertex.

This document is the complete reference for vbuilder-pipe v0.1. `vbuilder-cli spec` summarizes
the language; tests assert advertised functions exist and appear in these docs. For the
machine-readable spec, run `vbuilder-cli spec --json`.

## Agent surface measurements

[Surface mapping](surface.md) addresses source triangles with barycentric
coordinates. `map_sha256` covers the full ordered correspondence despite
paging. Plan consumers include `mesh.wrap`, `uv.transfer`, skin/shape transfer
and mirroring. `unchanged_surface`, `strain` and `clearance` use inclusive
**frame** ranges, not end-exclusive vertex ranges. No new pipe syntax.

## Skinned asset interchange

[GLB/glTF intake](skin-import.md) uses a read-only preflight (`agent import` or
`project import`), explicit external buffers, sampled pose comparisons and
new-file publication. A `vbuilder.skin-map/1` in asset extras and the
`_VBUILDER_ID` stream preserve source IDs across normal and UV splits.
Numbers in that map are in native author units, not already scaled.
No script URI is executed. `mesh_snapshot` and validated binding/timeline
documents are the editable output. `agent bake` writes GLB or glTF + BIN.

For Agent `bake`, `export-static` and `export-uv`, optional integer `paint_size` (32–1024) enables [UV0 atlas delivery](agent.md#painted-delivery). The result reports `paint_size`, `textures` (embedded image count), `texture_bytes`, `texture_decoded_bytes` and `painted_parts` entries with part, slots, covered texels, sampled faces and each PNG SHA-256.

`timeline scene export --paint-size N` applies the same limits per actor segment. The optional segment fields `paint_size`, `painted_parts`, `texture_bytes` and `texture_decoded_bytes` describe embedded textures. Actors without assigned slots omit these fields.

Local `agent export-cast` requires `path`, `expect_source` and `out`. Optional `paint_size` is integer 32–1024. The cast file includes `revision_sha256` for the resolved inputs. The response adds `manifest_sha256` over the published bytes, also available as `output_sha256` on the Agent envelope.

Read-only `agent verify-cast` requires `path` and `manifest_sha256`. It reports `streams_checked`, `actor_streams`, `samples_checked`, `manifest_sha256` and the optional original `revision_sha256`. An invalid delivery fails with `E_ASSERT`.

## Read-only Blender projects

`cli.mesh_imports` lists `blend`, `blend1`, `glb`, `obj`, `stl`, `ply`. Neither Blender extension is a mesh export or script.
For [Blender projects](blend.md) (uncompressed, gzip, or Zstandard standard frames including compressed blocks; raw or formatted dictionaries via explicit project import) successful `inspect` / `convert` reports include
`blend` (mode `static-mesh`, `read_only: true`, integer `version_code`, `scenes`, `objects`, `imported`,
`skipped_meshes`, `non_mesh_objects`, `modifier_stacks`, `modifiers_evaluated`, `cameras`, `lights`, `armatures`, `actions`,
`libraries`, `with_uv`, `with_material`, `compression`, source `unit_scale`, `source_sha256`, `scene_names`, `collection_names`, `mesh_names`, `filtered_objects`, `material_groups`, plus structured `modifiers`, `material_details`, `custom_attributes`, `weight_details`, `shape_key_details`, `action_details`, `action_timelines`, `degraded` and `capabilities`) and a `W_BLEND_STATIC` warning (with `W_BLEND_DEGRADED` when scoped metadata remains).
For a Zstandard `project import` that uses a separate dictionary, pass `--zstd-dict PATH --dry-run`; publication requires `--expect-source` and `--expect-dict`. The additional `dict_sha256` is recorded on the report, preimport/import_report and blenderImport, not a dictionary path. Armature receipts count `local_location_limits`, `inactive_constraints` and `ik_settings_channels`, plus `ik_count`/`ik_constraints[]` (including Spline IK) and `bbone_count`/`bbone_segments[]`. `bone_details[].segments` records the bind subdivision. Layered actions expose `timeline.slot_handle` or `timeline.slot_timelines[]`; `animation_nla[].animation_data.stack_timeline` carries the mixed document or an explicit reason. `blenderImport.timelines[].source` distinguishes `action`, `action-slot` and `nla-stack`. Isolated NLA retiming reports `timeline.time_map` and `sampled_keys`. Cross-object modifiers may have `evaluation_mode` of `mirror-object` or `array-object-offset` with snapshot matrices. Absolute keys report `eval_time` on `shape_key_details` (including failure reasons), successful `shape_key_receipts` and matching `morph_definitions`. See [boundaries](blend.md).
`convert MODEL --scene --blend-template TEMPLATE.blend [--blend-binding RIG.json [--blend-timeline TAKE.json]] [--blend-shapes TARGETS.json] -o NEW.blend` writes a [Blender project](blend.md) with per-part objects, mesh topology, UV0, material factors, an optional armature with linear vertex groups, one sampled skeletal Action and optional independent relative shape keys with per-mesh weight Actions. It requires one exclusive destination and a trusted supported template. No other writer may target `.blend` or `.blend1`.

`inspect --rig` (MCP `inspect` with `rig:true`) reads armatures even without mesh objects. `vbuilder.blend.rig/1` reports `space=armature`, `evaluated`, `unconverged`, `armatures[].receipt` or `reason` and optional `joints` with `--full`. Check `complete` for partial results; no successful armature returns `E_INSPECT`.
These are inventory and imported/evaluated counts with explicit degraded items, not proof of full Blender scene/dependency-graph parity.
Direct opening and conversion use the read-only source. Explicit `project import` emits
`vbuilder.project.import/1`: input SHA-256, scale, static import warnings, mapping, open_surfaces,
repair_required, triangles, script_sha256 and written files. The new `vbuilder.project/1` has a
relative sceneSources entry and optional `blenderImport` provenance (`vbuilder.blend.source/1`).
The original is not required to load it. `project check`, `project status --check` and
`project build` default to closed meshes; `--allow-open` accepts finite, nondegenerate,
consistently wound surfaces with boundary edges and no non-manifold edges, without claiming
they have a volume. Explicit checks are never removed.

## Project control plane

`project compose` emits `vbuilder.project.compose/1` and optionally writes a fresh `vbuilder.project/1` with project-relative source and links. Optional `referenceViews` points to a .views.json; it is not an approval gate. The desktop, views CLI and MCP use the same active entry (`activeScene`, falling back to the first scene then first source). `defaultAsset` pins legacy top-level links; `assetLinks` rows resolve by source. Each source is declared once. `componentSets`, `uvLayers` and `materialSlots` are asset-scoped metadata, not new language constructs. `project status` emits `vbuilder.project.status/1`: source inventory, input digests, link states, advisory next step and explicit argv lists with a writes flag. Only --check runs geometry verification. [Project workflow](project-flow.md).

The shared status/check/build plan is `vbuilder.project.plan/1`. Build receipts use `vbuilder.project.delivery/1`, and history records use `vbuilder.project.revision/1`. `advice`, `blockers` and `readiness` distinguish optional steps from required ones. A static OBJ/GLB copy records `meshImport` (`vbuilder.mesh.source/1`); no silent fallback from skinned import. [Project options](cli.md) include read-only planning and immutable revision output. Existing aggregate readiness remains unchanged. The additive `sourceReadiness` object (`vbuilder.project.source-readiness/1`) reports per-declaration geometry, binding, animation and textures from the exact matching current-plan check receipt only; unselected, unconfigured, absent, stale or invalid evidence cannot become checked for another alias. See [receipt states and limits](project-flow.md). This is receipt projection, not publication, independent authentication or engine validation. For project checks, geometry and bound-model source text, explicitly linked binding/timeline text, and requested PNG texture bytes must match their existing plan digests before being verified. The latter uses a held read capped at 64 MiB and the same raw bytes for hashing and decode. Text retains the existing logical digest and timeline contract. This does not constitute an atomic multi-file snapshot or external action-library provenance.

[Component probes and selections](agent.md) expose indexed vertex, edge and triangle domains. Lock identity binds the number of indexed vertices and ordered triangle stream, not spatial proximity. `vbuilder.agent-edit/1` also supports [UV layers](uv-tools.md), [topology edits](topology-tools.md), [curve parts](model-tools.md), [timeline edits](timeline.md) and [baked constraints](pose-constraints.md). Query `agent spec --json` for the operation list. The pipe version is unchanged.

## Orthographic reconstruction

`vbuilder.views/1` and `vbuilder.views-report/1` are opt-in CLI documents, not project requirements or a new scripting language. [Reference pipeline](views.md): `views inspect|sheet|build|compare|texture`. The profile builder writes pipe source, one named `profile_loft` per closed shell, with explicit millimetre units. Image provenance can be observed, generated or inferred. The last two are not reference measurements. Per-window segment counts can override the default. Compare with `--focus PART` reprojects a named front window at its own scale. No view command approves art or rewrites the input.

### Project authoring and independent tools

`project import --static` supports OBJ, GLB and glTF with explicit local BIN inputs. `meshImport.source_scene` records source node indices, parent indices, local column-major matrices (Y-up metres), primitive bindings and unresolved image hints. Editable snapshots use world coordinates. The indexed `faceAttributes`, `sceneObjects` and `rigJoints` records follow the active source on relocation. No new pipe operator is required.

[Agent](agent.md) spec includes request rules, measurement, scene changes, face attributes and static GLB. [Fusion](view-tools.md) may write a new snapshot script from masks. [Viewport](viewport.md) consumes `vbuilder.viewport/1` and reports `vbuilder.viewport-report/1`. [Resources](assets.md) use `vbuilder.asset-index/1`, distinct from the external fetch manifest. `geometry remesh|clearance|thickness` use `vbuilder.geometry/1`. [Delivery](delivery.md) separates optimization, loss analysis, package integrity and runtime verification. [Studio](studio.md) preference overrides, [extension reports](extensions.md) and [reproduction packs](repro.md) are data, not executable scripts.

## Region edits and animated character delivery

`mesh |> sculpt_region(center=(x,y,z), radius=r, delta=(0,0,0), core=0, connected=false, mirror="none", scale=(1,1,1), rotate=(0,0,0), inflate=0, smooth=0)`

A deterministic mesh modifier, also callable as `sculpt_region(mesh, ...)`. Supply at least one non-identity edit. The open sphere and pivot are in the input mesh's author coordinates. `core` is the full-influence radius fraction [0,1], followed by smooth falloff. `connected` limits the brush to the nearest vertex's indexed component. `mirror` is none/x/y/z across the origin. Apply positive scale, XYZ Euler degrees, translation, normal inflation in model units and one-ring smoothing (0..1) from the original mesh, then feather the result. Indices and corner UVs stay intact. [Region CLI and edit receipts](region.md).

A project's optional `artReview` is a relative `.review.json` file. [Review](art-review.md) compares paired pixel landmarks normalized by a single height; `review check` needs a current affirmative decision in addition to numeric tolerances. This gates project build, scene-bound desktop export and project-bound timeline bake and batch render. The first PNG is permitted before approval. `timeline render` defaults to a single frame; multi-frame output requires `--sequence`.

A project's optional `timeline` is a relative `.timeline.json` for its first scene (or first source). `project check` compiles the take; static builds do not implicitly bake it. Use `timeline check|sample|key|bake|render` against the project or a standalone document. The JSON protocols are additive and separate from the pipe grammar:

| Schema | Purpose |
|---|---|
| `vbuilder.review/1` → `vbuilder.review-report/1` | One independent reference, first frame, source, view and points → normalized error, pixel corrections, state and fingerprint |
| `vbuilder.region/1` → `vbuilder.region.report/1` | Named brush, selection, source SHA-256, mesh hashes, affected vertices and preservation checks |
| `vbuilder.timeline/1` → `vbuilder.timeline-report/1` | FPS, seconds, strips, tracks, markers and optional two-bone IK → frame count, pose, outputs or event crossings |
| `vbuilder.events/1` | Baked clip identity, fps, duration, loop and timed event names + frame numbers |
| `vbuilder.delivery.audit/1`, `vbuilder.delivery.compare/1` | GLB validation and frame comparison; failing thresholds return `ok:false` and a nonzero exit |
| `vbuilder.workflow/1` | Local acceptance report written by `scripts/test-character-workflow.ps1` |

`vbuilder.preview/1` includes `view`. Reference captures include `reference` and `overlay`. Timeline reports include `source_sha256`; key edits include `before`, `after`, local key counts and `after_sha256`. A desktop timeline capture adds `timeline`, `frame`, `fps`, `strips`, `markers` to `vbuilder.gui.capture/1`. See [timeline](timeline.md), [IK](ik.md), [delivery](delivery.md) and [CLI](cli.md).

## 1. Identity

| Field | Value |
|---|---|
| Language | `vbuilder-pipe` |
| Language version | `0.1` |
| Canonical extension | `.vbuilder` (`.vb` accepted as input alias) |
| Report schema | `vbuilder.report/1` |
| Spec schema | `vbuilder.spec/1` |
| Verify schema | `vbuilder.verify/1` |
| Product version | `0.6.0` |
| Desktop / headless (`desktop_executable`, `headless_executable`) | `vbuilder` / `vbuilder-cli` |
| Project / automation (`project_extension`, `automation_extension`) | `.vproject` / `.wang` |

The four executable and extension fields are additive in every `vbuilder.spec/1` topic.
They do not change the scene grammar. A `.vproject` is UTF-8 JSON, for example:

```json
{"schema":"vbuilder.project/1","name":"Hero","sceneSources":["scenes/main.vbuilder"],"sources":["models/prop.vbuilder"],"outDir":"dist"}
```

One or both source arrays must contain at least one project-relative `.vbuilder` or `.vb`
path. Absolute paths and `..` components are rejected. Opening selects the first scene, else the
first model; saving writes the source, not the manifest. A project cannot run a generator.
Use `vbuilder-cli run generator.wang` or desktop `vbuilder --run generator.wang` only for trusted code.
See [desktop options, Auto Save and capture JSON](cli.md#7-desktop-editor).

## 2. Files, units and coordinates

- Coordinates **Z-up**; angles **degrees** (Euler XYZ: applied X, then Y, then Z around local
  origin or `origin` point).
- Lengths are script units. Supported units:

| Unit | `unit_scale` |
|---|---|
| `m` | 1.0 |
| `cm` | 0.01 |
| `mm` | 0.001 |
| `ft` | 0.3048 |
| `in` | 0.0254 |

- `feet(x)` and `inches(x)` convert one numeric argument into the active script unit. Set the unit before defining lengths. In an inch scene `feet(6)+inches(8)` yields 80. In a metre scene it yields 2.032.

- Exports: `.glb` / `.gltf` convert Z-up to glTF Y-up `(x, z, -y)` and multiplies positions by
  `unit_scale` (or `--export-scale` override), embeds PBR material color/metallic/roughness and
  `asset.extras.unit_scale`. `.obj`, `.stl`, `.ply` keep Z-up and multiply by `unit_scale`.
- Report metrics are in **script units**: `volume` in `unit³`, `area` in `unit²`.

- Static FBX (ASCII 7.4), DAE (1.4.1) and USDA emit Y-up meshes with base colors
  and optional corner UVs. Game `export` applies the target's native axes and units to
  OBJ/STL/PLY, and records `format` and `output_space` in the report and manifest.
  Each split glTF references its accompanying .bin by filename; consult `written`.
- `assets import` reads ASCII FBX 7.4 and binary 7.4/7.5. The static result reports `static_ascii_subset` or `static_binary_subset`. With `--skeletal` it returns [geometry, skin and 1..32 named takes](fbx-skel.md) as `vbuilder.fbx.import/1` JSON.
- Skeletal FBX 7.4 ASCII is written by `anim bake ... -o out.fbx` (e.g. `--anim idle,walk`) and
  `timeline bake ... -o out.fbx`: bone hierarchy, bind pose, normalized skin weights,
  UV/base material factors, linear curves and per-take fps/loop metadata are retained. Repeat `--add-take FILE.json` to share the rig across timelines. The bake report includes `take_count` for multiple timelines. `animations` lists all stacks and `animation` selects `Takes.Current`.
  Textures, morph/shape keys, cameras, lights, constraints/IK rigs, material node graphs,
  authoring layers and exact interpolation/easing are not exported; see [fbx-skel](fbx-skel.md).
  `delivery losses fbx` and the MCP `fbx_losses` tool expose the `vbuilder.fbx.loss/1`
  capability/loss report with `ok`, `fields` (`retained`/`lost`/`unsupported`),
  `retained`, `lost` and `unsupported`. `anim bake` also supports GLB/glTF skins and
  a single motion-only BVH.

## 3. Statements and comments

A reserved standalone comment `#@vmesh1 SHA256 LOWERCASE_HEX` stores a VBM1 or VBM2 snapshot. It is data, not a statement. `mesh_snapshot` requires exactly one matching record, whose raw bytes must have the stated SHA-256. No path lookup. Missing, duplicate, invalid, oversized or modified records fail with `E_SNAPSHOT`. VBM1 little-endian layout: ASCII magic `VBM1`, four u32 (vertex count, triangle count, UV flag 0/1, UTF-8 material name byte length), five f64 (RGB, metallic, roughness), material name, XYZ f64 triples, then triangle corners (u32 vertex index and, if flagged, two f64 UVs). Default materials still encode byte-identically as VBM1. When extended Principled/glTF PBR fields are present, magic `VBM2`, header length 64 with a u32 PBR JSON byte length at offset 60, and the validated UTF-8 PBR object bytes follow the material name before geometry. Limit 128 MiB per decoded record and per import selection.

- Line comments `#` or `//` outside double-quoted strings. `"#e8f0ff"` is valid inside a string.
  A single `/` stays division (e.g. `d/2`); `//` outside strings comments to end of line.
- One statement per line; a trailing `;` is tolerated.
- Multi-line continuation: a statement spans lines only when the current line (after stripping
  `#` comment and trimming trailing spaces) ends with `|>`, or the next trimmed line starts with
  `|>`.
- Identifiers: `[A-Za-z_][A-Za-z0-9_]*`.

| Statement | Form | Effect |
|---|---|---|
| Unit | `units("m" \| "cm" \| "mm" \| "ft" \| "in")` | Sets script length unit. |
| Binding | `let name = expr` | Private immutable value; does NOT add to `scene.parts`. Value semantics: transforms return new meshes. |
| Part | `part "name" = expr` (or `part name = expr`) | Named scene node; added to `s.parts` in definition order (duplicate name replaces in place); also updates `s.last`. |
| Check | `check rule1, rule2` | Assertion on the most recent mesh (`s.last`). `check(...)` parens tolerated. |
| Bare expression | `<expr>` | Evaluates and sets current/last mesh; no named part. |

## 4. Expressions

### 4.1 Literals and values

- Numbers: float64 (`0.12`, `1e-3`, `42`).
- Strings: `"..."`.
- Booleans: `true`, `false`.
- Constant: `pi`.
- Points/tuples: `(x, y)`, `(x, y, z)`.
- Point lists: `[(x,y), (x,y), ...]`; list literals `[e1, e2]`.

### 4.2 Operators

Arithmetic: `+`, `-`, `*`, `/`, unary `-`, unary `!` on booleans.
Comparisons: `>`, `<`, `>=`, `<=`, `==`, `!=` (usable in bindings and expressions).

### 4.3 Math functions

| Function | Notes |
|---|---|
| `sqrt(x)` | Square root. |
| `abs(x)` | Absolute value. |
| `sin(deg)`, `cos(deg)`, `tan(deg)` | Trig takes **degrees**. |
| `min(a, b)`, `max(a, b)` | Two-argument min/max. |
| `floor(x)`, `ceil(x)` | Rounding. |

### 4.4 Geometry query functions

| Function | Returns |
|---|---|
| `volume(m)` | Absolute volume (script units³). |
| `area(m)` | Surface area (script units²). |
| `tris(m)` | Triangle count. |

Usable in `let` bindings or numeric expressions.

## 5. Primitives

All return a new `core.Mesh`; closed primitives use CCW outward normals, and `open_panel` / `open_polygon` / `open_polygon_allowance` use +Z orientation and `open_loft` produces outward uncapped side faces. All except `curve_tube`, `nurbs_patch`, `mesh_snapshot`, `atelier`, `panel_profile`, `ring_profile`, `profile_loft`, `open_panel`, `open_polygon`, `open_polygon_allowance` and `open_loft` accept the common placement kwargs
in fixed order: `rot=(rx,ry,rz)` → `z0=<number>` → `at=(x,y)` / `(x,y,z)` / point list.

Except `curve_tube`, `nurbs_patch`, `mesh_snapshot`, `atelier`, `panel_profile`, `ring_profile`, `profile_loft`, `open_panel`, `open_polygon`, `open_polygon_allowance`, `open_loft` and `extrude`, primitives are centered at local `(0,0,0)`; `z0` shifts the bottom to the
given Z.

| Primitive | Parameters, defaults, valid ranges |
|---|---|
| `mesh_snapshot(sha256)` | One quoted digest. Reads an embedded immutable VBM1/VBM2 record as a fresh editable mesh in script units. Generated by `project import`. |
| `curve_tube(points, radius=1, kind="nurbs", degree=auto, weights=[], segments=48, sides=12, end_radius=radius, strands=1, spread=0, turns=0, aspect=1, roll=0, twist=0, widths=[])` | Open path with capped, UV-mapped round or elliptical rings. Positive radii, 1..4096 segments, 3..128 sides, 1..32 strands, at most 500000 ring vertices. Multiple strands require positive spread. See [section orientation and width keys](#paths-array-and-studio-appearance). |
| `nurbs_patch(points, cols, thickness=1, degree_u=auto, degree_v=auto, steps_u=24, steps_v=24, weights=[])` | Rectangular control grid, U varies fastest. Offset both ways by half the positive thickness along sampled normals and close all four edges. Steps 1..256 per direction. |
| `panel_profile(points, profile, frame=false)` | 3..256 strictly convex XY points in perimeter order. Each section point gives (inward distance from original edges, absolute Z). Use 2..128 points from one cap to the other. Keyword `frame=true` closes the section around a through opening and needs ≥3 points. A cut that collapses an edge is rejected. |
| `ring_profile(profile, segments=48)` | Revolve a simple closed section of 3..128 (positive radius, absolute Z) points around Z. 3..256 integer segments. Both profile tools accept either winding, omit the repeated endpoint and include UVs. |
| `profile_loft(sections, segments=48, pins=[], wall=0)` | 2..1024 numeric tuples `(z,xmin,xmax,ymin,ymax)` in **strictly increasing Z**, with positive width and depth. Segments 8..256, multiple of four. Coordinates and pin values within ±1e6 in scene units. At `wall=0` the solid has a +X seam and two cap islands. Up to 64 optional `(x,z,target_y,radius)` pins of positive radius affect only front vertices, keeping X/Z and the end rings fixed. A positive `wall` creates a [hollow profile](#hollow-profiles). Use keyword arguments for pins and wall, and pipeline operators for placement. |
| `atelier(layer)` | One string, e.g. `atelier("lune_head_porcelain")`. Loads a fresh UV-mapped layer at its authored position in mm. The [legacy fixture](../examples/characters/lune.vbuilder) enumerates legal IDs. Prefix an ID with `mini_` only for the optional miniature. Unknown or extra arguments produce E_ARGS. Apply transforms via `\|>`. |
| `box(width, depth, height)` | Required `width`, `depth`, `height` > 0. |
| `open_panel(width,height)` | Explicit open XY rectangle from origin to (width,height,0), two +Z-oriented triangles, no UV. Dimensions required, finite positive ≤1,000,000 scene units and product >1e-12; use pipeline transforms. |
| `open_polygon(points,holes=[])` | Authored XY outline with optional holes, +Z orientation, outer CCW and holes CW, no repeated endpoint. 3–256 points per loop, at most 16 holes/512 points total; finite coordinates ±1,000,000. Validated triangulation retains declared vertex order; no UV; use existing `uv()`/solidification pipeline. |
| `open_polygon_allowance(points,distance,max_miter=...,holes=[])` | Signed XY pattern offset with the same loop limits: required distance magnitude 1e-6–10,000 and explicit miter ratio 1–16. Positive expands outer/shrinks holes; negative reverses. Preserves vertex IDs and refuses malformed/collapsed/non-nested endpoint results, no automatic repair or physical fit. No UV; use pipeline operations. |
| `open_loft(rings,uv=true/false)` | Uncapped side loft of 2–32 strictly increasing-Z horizontal, matching 3–128 CCW XYZ vertex rows. Explicit UV boolean, per-ring arclength U/seam and normalized height V. Validates finite bounds and local correspondence/side degeneration; no automatic twist, global intersection or cap. |
| `cylinder(radius, height, segments=32)` | Alias `cyl`. `radius > 0`, `height > 0`, `segments` integer ≥ 6. |
| `cone(radius1, radius2, height, segments=32)` | Bottom `radius1`, top `radius2` (≥ 0; at least one > 0; `radius2=0` for pointed cone), `height > 0`, `segments` ≥ 6. |
| `sphere(radius, segments=32, rings=16)` | `radius > 0`, `segments` ≥ 6, `rings` ≥ 3. |
| `torus(major_radius, minor_radius, major_segments=40, minor_segments=20)` | `major_radius > minor_radius > 0`, `major_segments` ≥ 6, `minor_segments` ≥ 3. |
| `pipe(outer_radius, inner_radius, height, segments=32)` | Hollow tube `outer_radius > inner_radius > 0`, `height > 0`, `segments` ≥ 6. |
| `polygon(sides, radius, height)` | Regular `sides`-gon prism; `sides` integer ≥ 3, `radius > 0`, `height > 0`. |
| `extrude(points, height)` | Extrudes 2D polygon `points=[(x,y), ...]` (CCW or CW accepted; concave supported via ear-clipping; first point auto-deduped if repeated) along local Z from `0` to `height`. Self-intersecting outlines error in strict mode (`E_VALUE`) or warn in `--no-strict`. |
| `gear(teeth, module, height, bore=0)` | **Basic trapezoidal-tooth gear** from `Primitives.gear` (`teeth ≥ 3`). This is a profile gear, not an involute-precision engineering gear; verify watertightness before use. |
| `rounded_box(width, depth, height, radius, segments=2, profile="bevel")` | Alias `bevel_box`. The default polygon bevel preserves existing meshes. Use the keyword `profile="round"` for tangent planes, quarter cylinders and spherical corners with 1–64 equal angular segments per quarter arc. Both modes cap the radius at 45% of the shortest side. |
| `revolve(profile, segments=32)` | Alias `lathe`. Axisymmetric solid around +Z from `profile=[(r,z), ...]` (2D pairs, bottom→top; `r=0` creates a pole instead of a flat cap). |
| `sweep(profile, path)` | Alias `tube`. Closed 2D `profile=[(x,y), ...]` swept along a 3D polyline `path=[(x,y,z), ...]` with parallel-transport frames; caps triangulated by ear clipping. |

### Hollow profiles

```vbuilder
units("cm")
part "cuff" = profile_loft([(0,-4,4,-3,3),(2,-4.2,4.2,-3.2,3.2),(3,-4,4,-3,3)],segments=32,wall=0.2)
```

The outer ellipses keep their original dimensions and positions. At each height, subtract `wall` from both semi-axes to make a concentric inner ellipse. On tapered or elliptical surfaces the perpendicular thickness can vary. The rims join the two surfaces while keeping the bore open through the entire part. Outer wall, inner wall and each rim occupy separate UV strips with seams at +X. A loft with `k` sections and `n` segments has `2kn` vertices and `4kn` triangles.

Omit `pins` or use `pins=[]`. The wall must be smaller than every semi-axis. To keep vertices distinct on the diagnostic weld grid, the wall, successive Z gaps and the inner ring chord bound `2 * min(rx-wall, ry-wall) * sin(pi/segments)` must each be at least 0.00002 scene units.

## 6. Mesh operators

Operators work both as pipe stage `a |> op(...)` and as function `op(a, ...)`.

| Operator | Alias | Semantics |
|---|---|---|
| `translate(dx=0, dy=0, dz=0)` | `move` | Also positional `translate(dx, dy, dz)`. Pure translation; returns new mesh. |
| `rotate(rx=0, ry=0, rz=0, origin=(0,0,0))` | — | Degrees Euler XYZ about `origin` point. |
| `scale(s)` / `scale(sx, sy, sz)` / `scale(sx=..., sy=..., sz=...)` | — | Uniform or axis scale. Negative determinant flips winding so outward normals stay correct. |
| `mirror(axis="x")` | — | Mirrored copy only, across plane normal to `axis` (`"x"`, `"y"`, `"z"`); winding flipped. |
| `mirror_both(axis="x")` | — | Symmetric union of original + mirror (CSG union). Prefer non-overlapping mirror pairs or `join` for touching cases. |
| `union(a, b, ...)` | `add` | CSG boolean union of ≥ 2 meshes; inherits material from first operand. |
| `cut(a, b, ...)` | `subtract` | CSG boolean difference; each cutter `b...` is cut from `a` sequentially. A cutter whose bbox does not overlap the body is skipped with warning `W_CUT_MISS` instead of failing. |
| `intersect(a, b)` | — | CSG boolean intersection. |
| `join(a, b, ...)` | `combine` | Non-boolean concatenation into one mesh; shells stay separate (`components` counts disconnected bodies). Watertight stays true when every input shell is watertight. |
| `array(count, dx=0, dy=0, dz=0)` | — | Linear array of `count` copies (original at k=0), concatenated. |
| `radial(count, radius=0)` | — | `count` rotated copies around Z: placed at `+radius` along local X then rotated by `k*360/count` degrees. |
| `place_z0(z=0)` | `align_z0` | Shifts mesh vertically so min-Z equals `z`. |
| `center()` | — | Translates mesh so bbox center is `(0,0,0)`. |
| `subdivide(levels=1)` | `subdiv` | Catmull-Clark subdivision surface. Each level replaces every triangle with three quads (six triangles), so `tris x6` per level; closed shells stay watertight and shrink toward the limit surface. `levels` is clamped to 1..3. |
| `uv(padding=0.01)` | — | Smart-project UV unwrap. Faces are box-projected along their dominant normal, coplanar edge-neighbours are grouped into islands, islands are shelf-packed into 1x1 UV space with `padding` between them. Produces a corner-domain UV layer (`3 x tris` pairs) that exports to glTF `TEXCOORD_0`; geometry, hash and watertightness are unchanged. The [local face arrangement](kernel-plan.md#coplanar-faces-and-sheets) interpolates UVs on clipped sheets and on solids with both inputs mapped. Other boolean paths, subdivision and array can drop UVs, so call `uv()` last. |
| `inset(amount=0.05)` | --- | Polygon inset. Every face shrinks by `amount` (measured perpendicular to its edges, clamped to 45% of the shorter edge) and a quad band bridges the old boundary, so the silhouette does not move while each face gets its own editable border. Runs on the polygon kernel: the input is welded (boolean T-junctions) and straight-run vertices are dissolved first. Output stays watertight and keeps volume. |
| `bevel(amount=0.02, segments=1)` | --- | Polygon bevel. Every face is inset, every manifold edge becomes a strip that arcs from one side to the other through a point offset by `amount` along the edge, and every original vertex closes with an angle-sorted patch. `segments=1` is a hard chamfer, higher counts round the profile through a quadratic Bezier (the apices are interior points of the strip, corners include them, so the result stays closed). Edge strips and corner patches are real polygons, so loop/quad topology survives for further editing. |
| `smooth(iterations=2, factor=0.35)` | — | Taubin λ/μ vertex smoothing (λ=`factor`, μ=−1.06λ) using area-uniform neighbor averages. Shrinkage-free; topology, winding, UV order and watertightness are preserved. |
| `decimate(ratio=0.5)` | — | Watertight LOD reduction via uniform 3D grid vertex clustering (cell derived from bbox and `ratio`, clamped to 0.05..1). Rejects topology-breaking collapses by returning the unmodified mesh (strict gate stays authoritative). |
| `weld(distance=0.001)` | — | Spatial-hash union-find merge of near-coincident vertices within `distance` (T-junction / seam cleanup); drops degenerate triangles. |
| `flip()` | — | Reverse every triangle's winding and reorder corner UVs accordingly. |
| `recalc()` | `recalc_normals` | BFS consistent-orientation repair over welded-edge adjacency, then outward orientation via positive signed volume. |
| `hollow(thickness=1.0)` | `solidify` | Closed-solid shelling: offsets an inverted inner skin inward along welded vertex normals and joins it with the outer skin (watertight 2-component shell with positive volume). Falls back unchanged if the offset self-intersects. |
| `solidify_open(lower,upper)` | — | Explicit open, oriented indexed geometry-only shelling, lower≤0≤upper in scene units. Required finite offsets within ±10,000; thickness >1e-6. Reverses back and stitches boundary, refuses UV/malformed/closed geometry with E_VALUE. See [geometry limits](geometry.md#open-surface-solidification-direct-geometry-api). No collision or physical-fit guarantee. |
| `solidify_open_uv(lower,upper,charts=[(seam,u0,v0,u1,v1),...])` | — | Explicit UV-aware open surface solidification. Required 1–64 numeric chart tuples keyed by each boundary's minimum vertex ID; exact loop coverage and strictly disjoint side rectangles outside source UV bounds. Preserves front/back corner UVs and per-loop arclength seams. No automatic packing; malformed/missing/extra charts refuse. See [UV geometry profile](geometry.md#explicit-multi-boundary-uv-profile). |
| `material(preset="plastic", color="", metallic=..., roughness=...)` | — | Preset material; also positional `material("steel")`. `color=` overrides base color as hex `"#rrggbb"` or `(r,g,b)` floats 0..1. `metallic=` / `roughness=` override preset values in 0..1. Extended Principled/glTF keywords are stored on the part and snapshot: `emission=(r,g,b)`, `emission_strength`, `alpha`, `alpha_mode="opaque|cutout|blend"`, `alpha_cutoff`, `double_sided`, `ior`, `transmission`, `thickness`, `attenuation_color`, `attenuation_distance`, `clearcoat`, `clearcoat_roughness`, `sheen`, `sheen_roughness`, `sheen_color`, `specular`, `specular_color`, `anisotropy`, `anisotropy_rotation` (radians), `iridescence`, `iridescence_ior`, `iridescence_thickness`, `subsurface`, `subsurface_color`, `normal=(x,y,z)`, `normal_scale`, `occlusion`, `cel_bands`, `face_shadow_mask`, `hair_highlight` and `outline_width`. Unknown preset without explicit color → `E_VALUE` listing presets. |
| `color(r, g, b)` / `color("#rrggbb")` / `color((r,g,b))` | — | Sets RGB color 0..1 on material; keeps metallic/roughness. |

## 7. Material presets

`delivery surfaces` reads the exported GLB. The `vbuilder.delivery.surfaces/1` report has `materials` in glTF order and `bindings` entries with zero-based `mesh`, `primitive` and a file-local material `id`. See the [BlackEngine field mapping](delivery.md#blackengine-材质交接).

`material("steel", roughness=0.36, npr_style="ink")` selects a per-part style for cel previews. Valid strings are `cel` (default), `flat`, `ink` and `halftone`. GLB stores explicit choices in `material.extras.vbuilder_pbr.npr_style` alongside standard PBR properties.

Exact RGB (0..1), metallic and roughness values from the implementation:

| Preset | R | G | B | Metallic | Roughness |
|---|---|---|---|---|---|
| `plastic` | 0.80 | 0.82 | 0.86 | 0.00 | 0.45 |
| `ceramic` | 0.91 | 0.94 | 1.00 | 0.00 | 0.22 |
| `steel` | 0.70 | 0.73 | 0.78 | 0.90 | 0.28 |
| `aluminum` | 0.84 | 0.86 | 0.89 | 0.85 | 0.32 |
| `brass` | 0.86 | 0.68 | 0.30 | 0.88 | 0.30 |
| `copper` | 0.85 | 0.48 | 0.32 | 0.90 | 0.28 |
| `gold` | 1.00 | 0.78 | 0.28 | 1.00 | 0.22 |
| `rubber` | 0.16 | 0.17 | 0.19 | 0.00 | 0.85 |
| `wood` | 0.58 | 0.40 | 0.24 | 0.00 | 0.72 |
| `concrete` | 0.62 | 0.62 | 0.60 | 0.00 | 0.90 |
| `glass` | 0.75 | 0.88 | 0.95 | 0.05 | 0.08 |

`glass` is still a tinted preset in the pipe and raster preview. For physical interfaces use a separate `vbuilder.look/1` part override with `transmission` (0..1), optional `ior` (1..3) and `absorption` (RGB, each 0..32). See [Agent look](agent.md#look-and-brush).

## 8. `check` rules

| Rule | Meaning |
|---|---|
| `watertight` (or `watertight=true`) | Closed manifold: boundary edges 0, non-manifold edges 0. |
| `watertight=false` | Explicitly assert an open mesh during debugging. |
| `min_volume=<num>` | Volume ≥ value (script units³). |
| `max_volume=<num>` | Volume ≤ value. |
| `max_tris=<int>` | Triangle count ≤ value. |
| `min_tris=<int>` | Triangle count ≥ value. |
| `bbox_max=(x, y, z)` | All three bbox maximum coordinates ≤ given bounds (script units). |

Statement form applies to `s.last`; put `check` immediately after the `part` or pipeline you
want to check. Inline: `value |> check(rule...)` passes the mesh through unchanged. Failing
checks report code `E_CHECK` with expected vs actual.

`verify` built-in checks per selected part: finite coordinates (`finite`), zero degenerate
triangles (`degenerate == 0`), watertight closed manifold, positive volume, non-empty mesh
(`tris > 0`).

## 9. Error codes

Text errors: two lines `line <L> col <C> [<CODE>]: <message>` and `hint: <actionable fix
hint>`. `L`/`C` are 1-based; source-independent engine gates report line/column `0`.

| Code | Cause | Typical fix hint |
|---|---|---|
| `E_SYNTAX` | Parser / lexer failure: unexpected token, unterminated string, unsupported `|`, trailing token, missing `(` after `|>`. | Review the script line; use `|>` instead of `|`; close strings and call parens. |
| `E_UNKNOWN_FN` | Function name not recognized. | Check the primitive/operator name against this spec; unknown kwargs also rejected. |
| `E_UNKNOWN_VAR` | Variable / binding name not defined. | Add a top-level `let name = ...` binding or fix the name. |
| `E_ARGS` | Wrong argument count, duplicate keyword, positional after keyword, both positional and named, missing required argument, unknown check rule, empty part name. | Put positional args before keyword args; pass each kwarg once; use supported rule names. |
| `E_VALUE` | Numeric value out of range (e.g. non-positive radius/height, unknown preset without color, self-intersecting outline in strict mode). | Use positive dimensions within documented ranges; pick a listed preset or pass explicit `color`. |
| `E_UNIT` | `units(...)` received a non-string or unsupported unit name. | Choose `m`, `cm`, `mm`, `ft` or `in`. |
| `E_CHECK` | A `check` rule failed (expected vs actual). | Inspect the reported mesh near `open_at`; adjust geometry or rule threshold. |
| `E_MESH_EMPTY` | Script produced no exportable mesh part. | Add a `part "name" = ...` statement. |
| `E_WATERTIGHT` | Strict topology gate: a selected part has open / non-manifold edges, before any output file is written. | Close boundary holes near `open_at`, ensure cutters pass fully through the target, or pass `--no-strict`. |
| `E_SET_UNKNOWN` | `--set name=value` has no matching top-level `let` binding. | Add `let name = <default>` at top level of the script. |
| `E_SET_FORMAT` | Override string malformed, or variable name not an identifier. | Use `--set width=2.5` or `--set radius=0.04` form. |
| `E_OUT_EXT` | PNG passed to `--out` (mesh output). | Use `--render <path.png>` for PNG previews. |
| `E_WRITE` | Model file could not be written. | Use a writable path ending in `.glb`, `.gltf`, `.fbx`, `.dae`, `.usda`, `.obj`, `.stl` or `.ply`. |
| `E_RENDER` | PNG preview could not be rendered/written. | Use a writable `.png` path and a supported `--view`. |
| `E_INSPECT` | Input model could not be read or contains no mesh parts. | Pass an uncompressed `.blend`/`.blend1` containing mesh faces, or a readable `.glb`, `.obj`, `.stl` or `.ply` file. |
| `E_READ` | Script or model input file could not be read. | Pass an existing script/model path. |
| `E_USAGE` | CLI usage error: unknown subcommand/flag, missing flag value, invalid `--size`/`--view`/`--format`/`--set`/`--until-stage`, unknown spec topic, missing positional file, too many positionals, `convert` without `-o`, `--preview` without `--render`. | See `docs/cli.md`; invalid flags fail explicitly instead of being silently ignored. |
| `E_GUI_NOT_FOUND` | Editor not found by the explicit CLI launcher. | Build both binaries or supply `--gui-exe`. |
| `E_WANG` | Trusted generator not found, failed or emitted no scene. | Check the .wang path and pinned Wang compiler. |

## 10. Report and JSON schemas

### 10.1 `vbuilder.report/1` (eval / trace / inspect / convert)

Success fields:

| Field | Type | Notes |
|---|---|---|
| `schema` | string | `"vbuilder.report/1"`. |
| `ok` | bool | `true` on success. |
| `elapsed_ms` | number | Total elapsed milliseconds. |
| `unit` | string | Script unit name. |
| `unit_scale` | number | Export position multiplier (after `--export-scale` override). |
| `scene_mode` | bool | Whether all `part` parts were selected. |
| `strict` | bool | Strict topology gate enabled. |
| `scene_parts` | number | Number of named parts in the script. |
| `timings` | object | `{eval_ms, export_ms, render_ms}`. |
| `parts` | object | Keyed by part name; per-part diagnostics below. |
| `warnings` | array | `{code, part, message, hint}`. |
| `log` | array | Script observation strings (excluding trace/check records). |
| `written` | array | Written file path strings. |
| `render` | object / null | `{path, width, height, view}` or null. |
| `stages` | array | Present when trace is enabled; see `docs/cli.md` for stage fields. |

Per-part object fields:

| Field | Type | Notes |
|---|---|---|
| `name` | string | Part name. |
| `faces` | int | Triangle face count. |
| `verts` | int | Raw vertex count. |
| `tris` | int | Triangle count. |
| `watertight` | bool | Closed manifold. |
| `volume` | number | Absolute volume (script units³). |
| `area` | number | Surface area (script units²). |
| `bbox_min` | [number, number, number] | Minimum bbox corner. |
| `bbox_max` | [number, number, number] | Maximum bbox corner. |
| `material` | string | Material preset / name. |
| `components` | int | Disconnected bodies. |
| `genus` | int | Genus (closed manifolds). |
| `boundary_edges` | int | Boundary edge count. |
| `non_manifold_edges` | int | Non-manifold edge count. |
| `open_at` | [number, number, number] | Present only when not watertight; midpoint of a boundary/non-manifold edge. |
| `mesh_hash` | string | Deterministic geometry hash (see language-design §6). |

`--full` adds: `weld_verts`, `edges`, `inconsistent_edges`, `boundary_loops`, `euler`,
`degenerate`, `signed_volume`.

Inspect variant adds top-level `inspected` (path), `all_watertight` (bool), `total_faces`,
`total_verts`, and sets `render: null`. Convert variant reports `unit`, `unit_scale`, `written`,
`render`, `warnings`.

Error object:

```json
{
  "schema": "vbuilder.report/1",
  "ok": false,
  "error": { "code": "E_VALUE", "message": "...", "line": 3, "column": 5, "hint": "..." },
  "warnings": [],
  "written": [],
  "elapsed_ms": 0
}
```

`line` / `column` are 0 for non-source-line engine gates.

### 10.2 `vbuilder.verify/1`

| Field | Type | Notes |
|---|---|---|
| `schema` | string | `"vbuilder.verify/1"`. |
| `ok` | bool | `true` only if every built-in check and script `check` passes. |
| `elapsed_ms` | number | Total elapsed milliseconds. |
| `unit` | string | Script unit name. |
| `mesh_hash` | string | Deterministic hash of the combined target mesh. |
| `parts` | object | Per-part diagnostics: `mesh_hash`, `watertight`, `volume`, `tris`, `boundary_edges` (plus the shared part fields above). |
| `stages` | array | Compact `{seq, pipeline, stage, op, v, t, watertight, mesh_hash}` summaries. |
| `checks` | array | `{name, part, ok, expected, actual}`. Built-in checks carry the part name; script assertions carry the target or `"script"`. `expected`/`actual` are strings. |
| `warnings` | array | `{code, part, message, hint}`. |
| `error` | object | Optional `{code, message, line, column, hint}` when the script itself failed to execute. |

### 10.3 `vbuilder.spec/1`

Top-level fields: `schema`, `language`, `language_version`, `extension`, `version`, `topic` plus
topic-specific arrays. Run `vbuilder-cli spec --json` as the machine source of truth for inner
keys; this document summarizes the same surface.

### Studio data contracts

`vbuilder-cli spec cli --json` publishes `cli.mesh_exports`, `cli.animation_exports` (including `fbx`, written by `anim bake`/`timeline bake` for one skeletal take) and commands. Skeletal FBX capability/loss reporting is available through `delivery losses fbx` and MCP `fbx_losses` (`vbuilder.fbx.loss/1`).
`studio list|resolve|check|use|install|remove` emits `vbuilder.studio/1`: ok, home, configured,
language, keymap, languages, keymaps, label, action, bindings, extensions and invalid on success;
usage/pack errors include ok=false and error. `studio template KIND` prints an installable object.
Desktop captures also report language, keymap, preferences (chooser visible) and tool.
`vbuilder.preferences/1` stores language and keymap IDs; packs are data, never executable code.
Each pack requires a nonempty name and schema. Filenames supply the IDs.

- `vbuilder.locale/1`: strings maps English labels (periods encoded as underscores) to text.
  Missing labels use English. Logs, paths, user script text, object and clip names remain data.
- `vbuilder.keymap/1`: base is a built-in preset; bindings maps known commands to chords such
  as Ctrl+Shift+S or the empty string (unbind). An override claims its shortcut; duplicate
  nonempty chords within the same pack are rejected.
- `vbuilder.motion/1`: duration in (0.01,600] seconds, loop boolean, tracks keyed by humanoid
  joint. Each track has 2–1024 strictly increasing [u,rx,ry,rz] or [u,rx,ry,rz,tx,ty,tz]
  rows spanning 0..1, degrees and reference millimeters. Clip ID = custom_ + file ID.

See [CLI](cli.md#settings-and-data-packs) and [sample packs](../examples/studio/).

### Secondary motion

`anim dynamics list --json` returns `vbuilder.dynamics-result/1`, `ok` and `choices` (arrays for `hair`, `color`, `cloth`, `fabric`, `drift`). Generation returns the same schema with `settings`, `stats`, `output`, resolved `motion`, `frames`, and either `project` (published revision) or `proof` (GLB stream and whole-frame pose readback). Invalid inputs use `E_DYNAMICS`. The [example recipe](../examples/characters/summer-breeze.json) is a **host data file**, not executable pipe syntax.

`vbuilder.dynamics/1` requires `schema` and at least one enabled layer. Unknown keys and parameters of disabled layers are rejected. Defaults below; lengths, thickness and spawn radius are fractions of the rig reference height.

[Guide binding](../examples/characters/ribbon.json) also counts as a layer. `guides` accepts up to 16 entries, one per original `part`. Set `anchor` to an original bone and `points` to 2–32 ordered rest-space XYZ triples in **model units**. The first point follows the anchor. The remaining points use the same XPBD solver as hair. Optional `radius` is a positive contact radius up to half the rig height (default 0.5% of height). Optional positive `distance` limits vertex capture. Both distances use model units. `stiffness` defaults to 1 and accepts 0.1–4. The closest segment determines two adjacent joint weights by linear interpolation. Locked and out-of-range rows survive unchanged. Empty selections fail. `stats.rebound_vertices` counts assigned vertices.

| Layer | Settings |
|---|---|
| `hair` | `none`, `loose`, `ponytail`, `twintails`, `braid`. `color`: moon, ink, chestnut, honey, rose. `hair_length` 0.55 (0.16–0.85), `volume` 1 (0.5–1.65), `wave` 1 (0–2), `stiffness` 1 (0.1–4), `locks` 9 (5–18, braid uses a single plait), `nodes` 9 (5–16 per guide). Two extra temple guides. |
| `cloth` | `none`, `cape`, `scarf`, `skirt`. `fabric`: linen, silk, wool, leather. `cloth_length` 0.12–0.86, `width` 0.45–1.8, `folds` 0–12, `columns` 2–21, `rows` 4–18, `thickness` 0.0005–0.008. Defaults: cape 0.61/7×10/5 folds, scarf 0.54/two 3×10 silk panels/1 fold, skirt 0.39/15×7/11 folds. |
| `drift` | `none`, `fluff`, `seed`, `petal`, `feather`. `count` 24 (1–96), `size` 1 (0.35–4), `radius` 0.68 (0.12–3), `lift` 0.015 (−0.5–0.5), `seed` 31 (0–2147483645). |
| Environment | `wind` [1.4,1.6,0.48] m/s, magnitude ≤30; `gust` 0.65 (0–1), `floor` 0 m (±1000), `gravity` 9.81 m/s² (0–30), `damping` 1.4 (0–18), `friction` 0.25 (0–1), `iterations` 8 (2–32), booleans `body` and `self_contact` true. Optional `colliders`: up to 64 objects `{"bone":"chest","radii":[0.08,0.07]}` following the named segment, radii in (0,0.5] of height. |

`stats`: `solver` (cpu-xpbd, cpu-drift or cpu-xpbd+drift), `controls`, `particles`, `capsules`, `links`, `steps`, projection counts `contacts` and `pairs`, `peak_strain` (relative stretch), `max_body_penetration_m`, `max_guide_overlap_m`, `new_joints`, `bones`, `new_parts`, `parts`, `triangles` and `vertices`. Residuals refer to simulated guide points at sampled frames, **not** surface intersections. Joint limit 1024; up to 1200 frame intervals, 140000 joint samples and 60 s of constraint simulation. See [usage](cli.md#secondary-motion).

Standalone [cloth detection](cloth-tri-ccd.md#report-schema) reports the candidate search method
in `broadphase`, per-row retries in `cpu_rows` and device errors in `fallback_reason`.

[`stats.triangle_ccd`](cloth-tri-ccd.md#animated-cloth) adds the cloth control net's
`faces`, swept `steps`, applied `corrections`, `unresolved_steps` and last `error`
(empty string if no solver error). Disabling `self_contact` leaves the triangle
step count at zero. Hair strands have no triangular control faces.

Optional boolean `surface_ccd` requires cloth with `body` or `self_contact` enabled.
It uses the grid width to orient cloth joints. With `body` enabled, scarf and cape generation accounts
for long hair behind the collar in source parts whose names contain `hair` (case insensitive).
[`stats.surface_ccd`](cloth-tri-ccd.md#skinned-garment-pass) records surface sweeps, corrected samples,
residuals, first contact and compute backend independently of the guide solver.

### Creatures

The optional desktop accepts a listed species as `--preset` and the short action ID as `--anim`. The window reports the full key; the short form does not shadow a key on other skeletons. Without `--anim`, the first preset action is selected. See [desktop workflow](studio.md#动物工作台).

`anim creature list --json` returns `vbuilder.creature/1` with `ok`, `fps`, and `creatures[]`. Each entry has `species`, default `span_mm` and `actions[]` with short `id`, exact strip `key`, duration in `frames` and `loop`. The last frame is the boundary of the interval. Generation returns the same schema with `species`, actual `span_mm`, `parts`, `vertices`, `triangles`, `bones`, `motions[]` and `output`. Projects add `project` and `frames`; GLBs add `channels` and `checked_vertices` from readback. Invalid input uses `E_CREATURE`.

The root joint `beast_<species>` selects a compatible preset family. Its built-in keys `beast_<species>_<action>` resolve on that rig only. Portable groups use independent identifiers such as `fauna_dragon/fly`. No new primitive or script-side I/O. See [examples](cli.md#rigged-creatures).

`spider` and `scorpion` address eight legs by `left_` / `right_`, `femur` / `tibia` / `tarsus`, and `_0` … `_3` from front to rear. `spin` moves the abdomen and spinnerets, without generating a web.

The fish and cetacean rigs `shark`, `koi`, `dolphin`, `orca` contain `axial_00` … `_07`; `manta` extends through `_11` with paired `left_fin_00` … `_04` and `right_fin_00` … `_04`.

The avian rigs `eagle`, `owl`, `raven`, `parrot` include `left_primary_00` … `_09`, `left_secondary_00` … `_11` (mirrored on the right), `fan_00` … `fan_10`, articulated wing joints, talons and bill.

Four-legged mammals use `left_` / `right_` + `fore_` / `hind_` + `upper`, `lower`, `heel`, `paw`; e.g. `beast_horse_trot` has a `left_fore_paw` track. Actions are in place, not world trajectories.

### Project actions and layered performances

A binding named `hero.binding.json` may have a sibling `hero.actions.json`. The latter uses `vbuilder.motion-library/1` with group ID `project`, authored joint names and original scene units. Its version is the SHA-256 of the canonical rest skeleton from `ActionBank.signature`. The fingerprint includes the kind, height and ordered bones, with named parents and joint endpoints. Height and endpoint components round to 0.000001 author units for identity only. Editing a skin does not change the skeleton fingerprint. A malformed or mismatched bank fails binding and composition. Project clips take precedence over same-named defaults. Installed groups retain their qualified names.

`project status` can include `actionBank` on the active source and selected entries in `sources`. A linked file reports its path, SHA-256 and clip count. Invalid format produces a repair notice. Snapshots validate the rest skeleton and store the exact bytes as an animation asset of kind `actions`. A timeline strip can carry a single local action in `projectAction` with that same schema and matching clip name. An absent field preserves ordinary strip resolution.

A `vbuilder.performance/1` recipe produces a `vbuilder.timeline/1` document. Only the recipe holds layer settings. Layer order is evaluation order. The output contains the evaluated curves. This is a document operation with no new vbuilder-pipe syntax.

| Field | Meaning |
|---|---|
| `name`, `fps`, `frames` | 1–48 lowercase ASCII letters, digits or underscores. Use a timeline frame rate or rational pair. Frame zero and the endpoint `frames` (1–3600) are both sampled. |
| `layers`, `loop`, `markers` | Nonempty array of layers, optional timeline loop flag and ascending `{name,time}` markers. Marker time is in seconds on whole frames. |
| `sources`, layer `source` | Optional array of source projects. Address one by ID on a layer to resolve a project-owned clip on the target skeleton. Omit `source` for the target's own library. |
| Layer `hold` | Absolute source second from zero through the clip duration. The held pose overrides source trimming, speed, repeat and reverse. Windows, fades and masks still apply. |
| Layer `clip`, `start`, `end` | Exact resolved name and inclusive destination frames. Defaults are 0 and the last frame. End must exceed start. |
| `offset`, `limit`, `speed`, `reverse`, `repeat` | Source range in seconds, defaulting to the whole clip. Speed is greater than zero and at most 16. Reverse and repeat are boolean. |
| `mask` | `all`, `body`, `upper`, `lower`, `root`, `head`, `face`, `hands`, `left_hand`, `right_hand`, `left_arm`, `right_arm` or a nonempty array of unique destination joint names. Shape tracks use `face` or `all`. |
| `mode`, `weight`, `fadeIn`, `fadeOut` | `override` or `add`, weight in [0,1], two nonnegative fade lengths in frames whose sum cannot exceed the layer span. |
| `mirror`, `mute`, `solo` | Boolean flags. Mirroring exchanges left and right before applying the target mask. |
| `root` | `source` retains authored root motion. `match` aligns entry to earlier motion and carries loop displacement. `lock` fixes horizontal root position and keeps vertical motion. |

A source requires a unique `id` (1–48 ASCII letters, digits or underscores) and a local `project` path to a bound `.vproject` with an action bank. Relative paths use the process working directory. Use the reported `project_revision` and `bank_sha256` to pin the two inputs. Changing either yields `E_CONFLICT`. The `sources` report includes mappings, joint counts, scale, omitted channels and the resolved clips.

- Reserve unique `pairs` as `[sourceJoint,targetJoint]` before automatic matching. `skip` names source joints intentionally excluded. Review `omitted` when opting into `partial:true`. Unmatched tracks fail by default.
- The root translation `scale` defaults to `height`. Choose `legs` for leg proportions, or set a positive number up to 1e9. Non-root segments use their relative lengths. Bind-axis alignment defaults to `align:true`.
- Optional `contact:"feet"` requires mapped leg chains. It uses two-bone IK to restore ankle support while preserving airborne motion. Inspect the resulting `contacts` diagnostics, including `support_samples`, `reach_limited`, `max_before`, `max_after` and `root_drop`. Distances are in target model units.

Desktop `--performance` resolves the same recipe in the animation workspace. The `vbuilder.gui.capture/1` report for a mix includes the `performance` path, `layers` count, current `frame` and `bank_sha256`.

The command and MCP tool return `vbuilder.performance-report/1` on success. It includes the operation, project revision, bank digest, number of project clips and rig identity. List results include resolved clip records. Preview and write report frames, active layers, tracks, shapes, keys and the timeline SHA-256. Preview returns the document, write returns the new path. See the [animation walkthrough](ANIMATION.md#compose-a-performance).

### Motion groups

`source_format` can also be `glb` or `gltf`. The importer validates the default TRS hierarchy, dense float streams and samplers for 1–512 animations. It uses one skin or derives the rest transforms of an unskinned hierarchy (up to 1024 joints). Skin deltas must be rigid. GLB export writes `asset.extras.motion_height_m` for translation retargeting; import estimates height when absent. `sources` rows contain `index`, `source_name`, `name`, `id`, `samples`, `fps` and `omitted_weights`. Missing names become `action_N`; collisions gain numeric suffixes in file order. Mixed takes import only skeletal motion; shape-only actions reject the group. The source pin covers the original file, or the glTF composite fingerprint for explicit external buffers. The converted manifest still has a 16 MiB limit.

BVH folder intake produces one group of 1–512 clips. The display name is the relative path without the extension (forward slashes, up to 96 characters); use the returned ID when it is not a simple slug. Skip dot-prefixed paths and non-BVH files. Reject ambiguous names or IDs, unsafe paths, unreadable captures or invalid content as a unit. Source content and converted group each have a 16 MiB limit.

For `source_format:"bvh-folder"` the receipt's `sources` list contains `{path,id,sha256}` ordered by UTF-8 path bytes. The source pin is the SHA-256 of `vbuilder.bvh-folder/1` and an LF, followed by each lowercase file SHA-256, **two spaces**, path including extension and LF. Paths are relative to the selected root, independent of the local alias or absolute repository path. File hashes cover unmodified bytes, including line endings.

Explicit `anim library import` returns `vbuilder.anim.library/1` with `transport` (local, http, git), `source_sha256` of the original JSON, and `group` metadata including the local `sha256`. Git also reports the resolved `commit` and relative `path`. A preview sets `dry_run:true` and reports `exists`. No source URL, credentials, repository hooks or remote assets are embedded. See [CLI](cli.md#motion-import).

One portable [motions.json](../examples/motions/motions.json) represents one independent group. It is UTF-8 data, never a plug-in. The strict root fields are `schema:"vbuilder.motion-library/1"`, `id`, `name`, optional string `version` and `clips` (1–512). Use lowercase alphanumeric IDs up to 48 characters, with optional non-initial underscores and dashes. Group IDs exclude `builtin`, `custom`, `all` and reserved device names. Both clip IDs and display names must be unique within that group; names cannot have surrounding whitespace or differ only in case. Different groups may have identical names and clips. Use `group/clip` as the exact timeline and export key; the existing unqualified built-ins and `custom_*` packs retain their names.

- Required clip fields: `id`, `name`, `duration` in seconds (0.01 exclusive to 600 inclusive), boolean `loop`, `tracks`. Optional: string array `tags` (up to 32), source `height` (default 1800), `rig` label (default humanoid), `fps` (1–120 integer or rational pair, default 30), `map` (pairs of source and destination joint names).
- Tracks: object from joint to keys, or rows `{"bone":"Head.001","keys":[…]}` for arbitrary names. 1–1024 tracks. Each holds 2–3601 tuples `[phase,rx,ry,rz]` or `[phase,rx,ry,rz,tx,ty,tz]`. Phases increase strictly from 0 through 1. Local XYZ angles are in degrees. Translation uses the source height's units, scaled by target/source height. Map sources must exist; duplicate sources or resulting destinations are invalid. Incompatible strips fail instead of silently selecting a same-named clip.
- Maximum 16 MiB per group, 262144 keys per clip, 524288 per group. Validate the complete group before publishing to `motion-groups/<id>.json` under the configured home. A malformed refresh never partially replaces a loaded group.

BVH library import builds the same schema with one non-looping motion. Use a UTF-8 `.bvh` file with distinct joints and 2–3601 samples at 1–120 Hz (maximum 262144 joint samples). Hierarchy limit: 1024 joints and 256 levels. Convert Y-up channels to Z-up (X → X, Y → Z, Z → −Y) **in declared order**; keep unrecognized tracks and store unambiguous human aliases as map pairs. Linear interiors can be omitted. Duration is `(samples − 1) × Frame Time` with independent rational FPS metadata. Position rows nearer to OFFSET than zero on the first sample are interpreted as including OFFSET for the entire joint. Estimate the source height from rest extents including end sites (vertical span with hips, largest span otherwise, 180 for a point, twice the hip offset for the native humanoid). Check this estimate for partial rigs. The raw BVH digest—not the converted JSON—is the pin for `--sha256`.

The [joint assignment file](../examples/motions/stage-to-human.json) for `anim library map` has `schema:"vbuilder.motion-map/1"`, `pairs:[[effectiveSource,target],…]` (each pair may include a third `[rx,ry,rz]` in XYZ degrees from −360 to 360) and optional `skip:[effectiveSource,…]`. Effective means **after** each clip's existing map. Up to 4096 distinct effective sources. All entries must exist, with unique sources across both arrays and unique targets. A file replaces all suggestions. Without a file, exact names outrank normalized names (namespace, common prefixes, punctuation and case), then common anatomy aliases; equal priority collisions stay unassigned. Output preserves original spellings, sample phases, FPS and source height. A supplied rotation B changes each local rotation R to B R B⁻¹ and offset t to B t. Omitted or zero corrections preserve the original keys. It stores the composed mapping in ordinary group data. No runtime map file, rig modification or implicit import is needed.

## 11. Source of truth

`docs/spec.md` documents the language; `vbuilder-cli spec` summarizes it. When grammar, primitives,
operators, flags or JSON fields change, update this file and the CLI/Script implementation in
the same change, then run spec-sync and examples tests.

An opt-in `project build --job ID` exposes `vbuilder.build-job/1` through `project progress|cancel OUT_DIR ID` (`vbuilder.build-job-control/1`). Cancellation is cooperative at source boundaries. `--continue-from` requires a canceled predecessor with the same plan and an unused job ID. See [project flow](project-flow.md).

[Scene references](scene-timeline.md#scene-references) extend `vbuilder.timeline/1` with ordered `references` and `overrides`. `timeline scene compose` reports `vbuilder.scene-composition/1`. Linked cast manifests include `composition_sha256` and `references` in addition to `source_sha256`.

Linked actors may use [`project_take`](scene-timeline.md#project-takes) with optional `map` and `revision_sha256`. Each take contributes a reference record with `actor`, `project` index, `revision_sha256`, `timeline_sha256`, `source_frames` (last frame), `remapped` and `project_take`.

Read-only [`agent scene`](agent.md#inspect-a-shot) returns `vbuilder.agent-scene/1` in `result`. `playback` samples the authored scene or rigid bake. Optional `world` reports observed bones and solved constraints. `revision_sha256` covers the shot and dependencies, `source_sha256` the root file and `composition_sha256` the expanded shot.

A [mesh body](scene-timeline.md#level-colliders) accepts `object`, `shape:"mesh"`, `mode` (`static`, `kinematic` or `dynamic`) and optional `friction` and `bounce`. Use a full-length linked prop with constant scale. Dynamic meshes must have one closed outward convex shell with 4–128 triangles. They accept `mass`, `release`, `inherit_velocity`, `velocity_m_s` and `spin_deg_s`. The volume centroid determines the centre of mass. Joint endpoints still require a box or sphere.

[Physical prop plans](scene-timeline.md#rigid-props) use `vbuilder.rigid/1`. `timeline scene rigid` returns `vbuilder.rigid-report/1` with source revision, plan and baked timeline SHA-256 values, dynamics summaries and solver counters. `stats.continuous_impacts` counts swept contacts resolved before the substep endpoint. Agent `scene` returns this under `result.rigid` with playback sampled from the bake.

Optional `joints` connect two full-shot body IDs at a world pivot. A [hinge](scene-timeline.md#joint-motors) accepts an axis, optional limits and a speed curve with a torque cap. A ball joint leaves rotation free. `stats.joints` reports per-pair errors and motion when present.

[Stamped props](game-assets.md#levels-in-a-shot) add `vbuilder.level-delivery/1` in `vbuilder.agent-scene/1.levels[]` entries `{asset,level}`, cast `props[].level` and prop GLB `asset.extras.level`. The data is local to the shared mesh.

A [cast camera stream](scene-timeline.md#camera-glb) is optional in `vbuilder.cast-delivery/1`. `camera_stream` carries `glb`, `sha256`, `animation`, `nodes`, inclusive `cuts[]` with `id/node/from/to`, `keys_checked` and maximum position, axis and clock errors. The GLB adds `asset.extras.camera_cuts`.

A [`vbuilder.level-link/1`](game-assets.md#levels-in-a-shot) file in `props` ends in `.level.json`. Its fields are `layout` (relative kit JSON) and optional `fixtures` (relative `file` plus placement). Hashes of all inputs participate in the scene revision.

A [level collider](scene-timeline.md#level-colliders) in `vbuilder.rigid/1` has `shape:"level"`, `mode:"static"` and optional `parts`. The rigid report adds `levels[]` records with `object`, `asset`, `boxes` and `batch_sha256`.

An actor's [`level_route`](scene-timeline.md#actor-routes) selects a `level` prop and ordered `cells`. Optional fields are `start`, `end`, `turn_frames` and `yaw`. A route record in `references` reports `actor`, `asset`, `batch_sha256`, `level_route`, `links`, `flights`, `distance_m` and `waypoints`.

Optional [`gait`](scene-timeline.md#foot-contacts) takes two `feet`, optional `step_m`, `lift_m`, `ankle_m`, `sole_m` and `max_drop_m`. The record adds `contacts` (foot, first, last, ankle, yaw and optional tread), `ankle_samples`, `peak_drop_m`, `max_ankle_error_m` and `max_axis_error`. With `sole_m` it reports `sole_samples` and, for nonempty stair samples, `min_sole_gap_m`.

`vbuilder.material-graph/1` supports [named groups](material-graph.md#groups). The `agent graph` result uses `vbuilder.material-edit/1` with `graph`, `compiled` and `outputs`.
An OCIO stage uses `{"op":"ocio","src":"Linear Rec.709","dst":"ACEScg","config":"…"}`. `config` is embedded OCIO v2 text up to 512 KiB. Optional `sha256` pins that exact text. `agent look --ocio FILE.ocio` supplies one unbound stage. The 16-stage limit applies after expanding the [supported transforms](agent.md#ocio-profiles).

An ordered Look compositor may include `{"op":"shader","nodes":[{"id":"rgb","op":"color"}]}`. Use 1..16 nodes with the same ID, operand and scalar/RGB constant rules as material closures. The inputs are `color` (current linear HDR), `red`, `green`, `blue`, `luma`, `u` and `v` (pixel centers in 0..1 from the upper left). Supported functions are `one_minus`, `saturate`, `add`, `sub`, `mul`, `min`, `max`, `pow` and `mix`. The last node emits RGB to the next stage. Each arithmetic result is limited to −32..32. See the [grade example](../examples/twilight.look.json).

An optional [closure](material-graph.md#closure) is a `vbuilder.closure/1` expression. Graph edits accept `op: closure` with `program` or explicit `null` and return `closure_probes` when active. Optional `closure.transmission` names the RGB interface filter node. It adds `transmittance` to each probe. `volume_absorption`, `volume_emission` and `volume_scattering` also accept node IDs. Only the scattering branch can use `position` (normalized scene XYZ) and `height` (Z in each channel). Scattering probes report `position` at [0, 0, cosine − 0.5]. Their nonnegative RGB probe values use the same field names. Active volume node IDs appear in Look receipts. Look receipts list `closures` with `part`, `instructions`, optional `transmission` node ID and `sha256` of the compact expression. `material.bake_pbr` records `closure` in `detail.excluded`.

`cloth.bake` accepts `settings.layers` for [coupled garments](agent.md#mesh-cloth). Each receipt includes `coupled` when multiple parts share the solve. `parts`, `layer_pairs` and `layer_corrections` identify the solve and its interlayer work.

Linked garment exports expose [`cloth_contacts`](cloth-tri-ccd.md#packed-animation-checks) per bake and per cast or equipment segment. Fields include `parts`, `samples`, `divisions`, `strict`, contact counters and optional `failed_tick`.

[Level walk graphs](game-assets.md#walk-paths) include `links[].length_m` and, when spawns exist, `routes` with `root_node`, `distance_m`, `via_link` and `unreachable_spawns`.
