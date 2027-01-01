# vbuilder-pipe Language Design

[Code Mode](agent.md#code-mode) gives agents a separate Wang interpreter for composing tool calls and filtering JSON before returning a result. A `.vbuilder` scene keeps its existing vbuilder-pipe grammar. Source edits pass through the same revision checks and journal as semantic patches.

`vb.hair_generate` produces ordinary scene text. `vb.motion_sample` and `vb.motion_edit` work on project rigs and actor timelines in memory. `vb.motion_bake` uses the same explicit preview and commit boundary as `vb.patch` and only creates new files. See [Code Mode](agent.md#code-mode).

`vb.hair_open` checks that regenerating the marked sections reproduces the original script exactly. The revision covers both file contents. `vb.hair_save` evaluates the replacement script before staging a new directory with that script and the matching guide data. Both files become visible through the same no-replace rename. The [example](agent.md#save-an-editable-hair-copy) uses the same brush as the editor.

[Hair edits](agent.md#style-selected-hair-guides) apply sequentially to named guides in memory. The first point stays fixed. Rebuild the affected template sections using the returned guide document.

Detail view grids belong to the camera table. Supersampling retains subpixel part coverage and leaves the authored geometry and scene grammar unchanged.

[Body capture](spec.md#body-capture) keeps the platform media reader separate from skeleton fitting. The solver accepts numeric observations and returns a validated project timeline. Saved scenes can use the result without invoking the detector.

[Hair guides](cli.md#hair-guides) are authoring data. Each station gives a center, width and optional roll. The generator orients sections around a scalp pivot or a fixed direction. It emits solid patches and tubes with stable part names, so normal script editing and skin bindings continue to work.

The compact scene index reads declared names and line positions directly from the saved source. It shares the patch engine's handling of identifiers and quoted labels. Use verification for evaluated mesh data.

PDF ingestion belongs to the [Agent host](cli.md#pdf-references). Treat extracted content as untrusted data. Never execute embedded instructions or feed a document directly to the scene evaluator.

[`anim lip-sync`](lipsync.md) schedules controller changes outside vbuilder-pipe. The face binding maps a reusable timetable to character targets. Shape keys use integer frames and bone keys use seconds.

`multires` keeps sparse offsets per Catmull-Clark level in the pipe. Coarse edits feed finer levels before their own offsets are added. The current level flows to ordinary downstream operators and exports. Surface projection stores model-space offsets at the current level without introducing a dependency on the source part.

A project normal layer may blend shading toward the gradient of an axis-aligned ellipsoid before applying explicit corner overrides. It leaves positions, topology and geometric normals unchanged.

[Face light](agent.md#face-light) is a view setting. It can use a mesh's per-corner UVs without changing the pipe material, mesh or exported shading. An explicit texture bake stores both threshold directions at the same UV so the shader does not need to mirror the character atlas.

The [Blender writer](blend.md) uses the SDNA of an explicitly selected template. It converts evaluated positions to the scene unit and flips the UV V axis once. The host `convert` command owns template and `--blend-shapes` paths. It verifies `--blend-binding` against source units and indexed geometry, converts child bones into their parent frame at the tail and writes vertex group weights. The optional `--blend-timeline` resamples bone transforms in edit-bone coordinates at source frame times and keeps adjacent quaternion signs continuous. Each animated Key data-block receives a separate Action with sampled scalar weight curves. The writer binds sparse deltas to evaluated vertex indices and bakes masks in rest space.

Material view settings, including screen-space reflection, bounce, probe lighting and fog, belong to the host. They do not affect mesh hashes, engine materials or offline path tracing.

[Painted delivery](agent.md#painted-delivery) samples face slots and 3D strokes on the rest surface before deformation. It appends PNG buffer views and rewrites material factors while preserving UV0, lightmap corners, morphs, joints and geometry accessors. The JSON and binary pair comes from the same payload as GLB verification.

For linked actors the exporter samples the original project before socket alignment. Each segment preserves face order and UV0 as it moves the mesh and replaces the skin binding. This lets one brush stroke follow equipment across switches.

The cast revision covers scene text, references, actor and prop revisions and resolved motion. A local Agent export must name this revision. The writer checks the motion store again before making the manifest visible.

Receipt verification reads only the manifest and sibling GLBs named by the writer's stem convention. It checks the sender's digest before parsing and shares camera cut reconstruction with the exporter.

The viewport caches the same atlas in bind space by project revision and part offset. Clipping carries original triangle barycentric coordinates. The GPU applies reciprocal-depth interpolation to the reconstructed UVs, filters sRGB maps in linear space and tests alpha before committing a depth or object ID. The cutout test also runs on isolated selection masks.

The host builds or refits a world-space BVH on the CPU from the posed, filtered meshes before camera culling. A GPU pass estimates six directional irradiance lobes at each probe from first-hit diffuse and emissive energy and sky visibility. The screen pass interpolates signed lobes against surface normals and integrates twelve fog samples from the visible surface toward the eye. The probe, raster and lit outputs occupy disjoint ranges. Exceeding a ray traversal budget rejects the GPU frame.

Wire mode compares barycentric distances with the projected length of the opposite edge in the tile shader. Depth and selection use the winning solid triangle. The Agent `shading` field selects the desktop mode.

The compute session keeps four independent input slots. After readback, an exact comparison against Metal shared storage or the D3D11 host mirror identifies dirty 16 KiB regions. Adjacent writes coalesce, with at most 128 ranges per dispatch. Shrinking the input invalidates its tail. The host retains no borrowed mesh pointers.

[Agent viewport measurements](agent.md#material-viewport) use the shared desktop pose transport, cast, camera projection and part ID buffer. A selector changes only the measured mask. It never isolates the subject in the output image.

Shot camera cuts resolve before projection. Both rasterizers share camera-space clipping and carry the original part index through triangle subdivision. The model and exported scene remain in the authored coordinate system.

The [camera GLB](scene-timeline.md#camera-glb) samples the same resolved bindings, remaps the right, up and backward axes into glTF coordinates and aligns consecutive quaternion signs. The manifest selects one node per cut interval.

Visibility ranges pin the source once. The sampler reuses the pose buffers and device while advancing the transport to absolute frame numbers, including the last requested frame. The isolated mask pass borrows the same camera and never becomes the next frame's lighting configuration.

## Circular fillets on rigid shells

The optional `rounded_box` keyword `profile="round"` tessellates one triangular grid per spherical octant. Adjacent cylindrical strips and planes reuse boundary indices. With n segments per quarter circle the result has 4(n+1)(n+2) vertices and 8n²+24n+12 triangles. The default `"bevel"` keeps the original polygon operator and index order for stored selections and weights.

## Text outlines

[Font files](agent.md#outline-lettering) are explicit Agent inputs. Resolve the pinned font, expand TrueType composites or bounded CFF 1 subroutines and flatten quadratic or cubic contours in design units. For optional shaping, use HarfBuzz glyph IDs, cluster boundaries, advances and offsets. Pin CFF2 to the default instance with HarfBuzz Subset and retain glyph indices while converting to CFF 1 in memory. Reuse the prism arrangement with nonzero winding for overlaps. Cap the outline with the polygon-hole kernel and share boundary indices with the walls. Mesh snapshots keep script evaluation independent of host font selection.

Studio keeps draft edits separate from scene history. It checks the font fingerprint again at insertion and emits the same mesh snapshot consumed by the Agent path.

[Motion stacks](blend.md#editable-action-stacks) keep fractional source frames and handle coordinates separate from the whole-frame timeline. Evaluating a script never runs a source F-Curve.

[Gas fields](agent.md#smoke-and-fire) are computed during explicit authoring or delivery. Pipe evaluation replays a selected sample as a frozen mesh. This keeps device availability independent of script replay.

[Geometry fields](agent.md#geometry-fields) read immutable positions and area-weighted normals. A small register graph updates at most four vector states per point simultaneously. Replaying a baked snapshot requires no compute device or cached animation state.

A graph with `extrude` uses triangle centroids and face normals instead. The same dispatch computes the mask and offset. Stitching runs once on the CPU after all feedback steps, so newly created faces cannot change a simulation in progress.

A [geometry graph](agent.md#geometry-graphs) connects immutable meshes. Backward traversal from the chosen output marks dependencies. A forward pass executes each marked node once. Per-stage drivers keep parameter names local to a field.

Static export filters apply only to the GLB streams. Names resolve to original part indices, which also select saved UV layers and corner normals. The editable document and revision stay intact.

Ink relief samples signed squared height from tapered planar strokes on the compute device. Shared edge crossings close the two halves on CPU. The result enters the pipe as an ordinary mesh snapshot.

Stroke `gaps` control visibility independently of keyed interpolation. Blank frames freeze existing implicit end points before extending the drawing.

Look fits optional `frame_fill` to projected vertices. The CPU and GPU consume the same shifted sensor. The scene, focus target and eye stay fixed.
The desktop derives a preview from this same operation. Its graph history stays local until the selected frame is committed as an undoable mesh copy.

[FBX imports](exchange-import.md#fbx-fbx) resolve binary object references and validate arrays in the asset loader. `--skeletal` resolves curves through layer and stack links. `timeline bake --add-take` shares joints and weights and keeps each clip clock independent.

[USDA layer resolution](exchange-import.md#static-usda-layers) stays in the asset loader. A script can edit a frozen copy without resolving file dependencies during evaluation.

[Animated arrays](scene-timeline.md#animated-prop-arrays) run after the parent pose is solved. A distribution owns local placements, falloff masks act in stack order, and one shared affine evaluator feeds both the desktop GPU palette and cast samples.
A field modifier uses the current instance position, scene time, distribution index and local +Z. Scalar object attributes bind parameters before all copies are evaluated. CPU float64 matrices drive the GPU vertex pass and the cast manifest.

[Prop scripts](scene-timeline.md#shared-prop-assets) retain their own units. Motion converts geometry to actor units before applying the scene pose. Cast delivery stores shared geometry in metres and instance placements in the scene clock's samples.

[Linked actor projects](scene-timeline.md#linked-projects) share the scene clock. Each project owns its geometry and skin. Each actor instance owns its pose and a separate range of viewport hit IDs. [Cast export](scene-timeline.md#cast-export) keeps absolute time across asset switches and publishes the manifest after GLB readback.

Host comparison reports use [separate inventories](blender-replacement.md) for Blender, Maya and plugin workflows. They introduce no scene syntax.

The [cloth query](cloth-tri-ccd.md#algorithm) selects a swept BVH for dense meshes. GPU screening is conservative. The host confirms every candidate in double precision.

For static GLB/glTF export either level batch boundary triggers verification when the profile is omitted. A damaged closing or opening marker must not silently drop the gameplay data. An explicit generic profile selects geometry alone.

`self_contact` belongs to the dynamics recipe. The CPU solver checks swept triangles on the garment control net and records `stats.triangle_ccd`. The optional `surface_ccd` pass then projects garment surface corrections onto those same joint keys. Only the resulting joint animation and skin are needed for playback.

Motion tools convert frame indices to seconds with the take numerator and denominator. This includes IK targets, markers, equipment changes, BVH sampling and skeletal FBX timing. Motion graph editing is a sidecar workflow. The same evaluator and verified bake produce an in-memory preview and standalone scene keys. Desktop instances share a binding and keep independent pose buffers and pick ranges. Actor motion is local to an object, while the clock, markers, space switches and camera cuts belong to the scene. The pipe grammar is unchanged.

[`equip.garment`](equip-events.md#garment-meshes) evaluates a separate single-part script. Its local declarations stay isolated. The replayed scene carries the resulting mesh and the binding carries one weight row per new vertex. Socket and costume events refer to the stable part name.

Level recipes are host data, not pipe vocabulary. The generator resolves negative grid coordinates and both representations of a shared wall into one logical slot. It emits ordinary named parts, plus a `# game-grid/1 GRID_CM STORY_CM` comment for reopening the floor grid in Studio. Slot identity comes from reserved `lvl_` names, not spatial queries on edited triangles. Studio can reload a selected module batch after reopening. The `game-batch/1` header hashes the compact recipe, a newline and the emitted part lines with LF endings, including the last newline. Changing the recipe or a part line invalidates the saved digest. Both batch comments are inert during evaluation.

Studio sends the same projected triangles used by the software viewport into a bounded 16×16 tile list. One GPU thread resolves one pixel (BGRA, depth, 1-based object ID); reverse list order plus replacement on equal depth preserves first-face priority. GPU dispatch is desktop policy, never a scene instruction. It is independent of the cache planner and offscreen path tracer.

A second dispatch mode deforms one vertex per lane, using three affine rows per joint and up to four indexed weights. Rebinding or applying a painted skin invalidates the cached basis and weight packet. Active morphs recompute from rest every frame. Joint palettes, CPU fallback, exports and immutable samples use the same sampler. The desktop reads positions back before projection; this is not a zero-copy pipeline.

## Machined edges and fittings

`panel_profile` intersects adjacent offset lines to keep the inset constant along sloped edges. It closes the ends with planar caps or joins the last profile station to the first for an open frame. `ring_profile` uses the same section sweep around a circle. Both retain sharp changes in the section, check for crossing edges, and parameterize the UV strip by perimeter and profile distance. Rotate and translate the result to place it.

## Material styles and preview shading

BlackEngine delivery uses `wang-gltf` to read the final GLB after batching. `delivery surfaces` quantizes a separate set of engine factors and retains authored controls alongside them. A mesh name or material label need not be unique.

The agent viewport accepts up to 4096 px per axis. The [GPU input budget](gpu-audit.md) accounts for visible geometry and tile references in a batch.

The cel preview carries view-space normals in the existing raster color channels. After visibility is known, the CPU or GPU maps normals to light bands and uses depth and part IDs for tinted contours, before selection overlays. IDs, depth and skin weights stay intact. The windowless PNG path shares this pass and the studio renderer's camera fit. It uses 2×2 sampling on tiles up to 1.6 million pixels with neither side over 2048; larger tiles use native resolution to bound memory. The preview selection is transient. Each material can independently store `npr_style` in `extras.vbuilder_pbr` alongside PBR factors. Cel, flat, ink and halftone share the same visibility buffer. Print patterns use logical pane coordinates. Matching the look at runtime requires an engine shader.

## Secondary motion

[Dynamics](cli.md#secondary-motion) consumes a **posed** actor. A CPU solver samples the drivers at ≥120 Hz in metres, projects distance, shear, bending and contact constraints, then converts guide positions and transported frames back to local keys. Looping shots crossfade two simulation cycles and reproject; time uses the exact rational frame rate. Hair follows tapered guide chains, cloth uses a four-weight control grid. Seeded airborne pieces use independent gust paths with root motion removed, not the cloth solver. The GPU can skin these results without knowing the recipe. Body capsules and point self-contact do not provide triangle-level continuous collision detection. Existing authored body tracks and strip references remain intact unless the user asks for another action.

## Rigged creatures

Arachnids alternate two groups of four feet. The solver uses shortest azimuth plus analytic elevation and bend angles in each leg plane. A counter-rotation keeps the tarsus vertical. The exported clip contains only ordinary joint keys.

Aquatic clips use horizontal spinal curvature for fish, vertical curvature for whales and a wave with a spanwise phase delay for manta fins. These are authored kinematics, not a fluid simulation.

Birds have independent primary, secondary and tail feathers. Rest-space pivots travel with their parent wing segments. The perch, takeoff, flight and landing clips meet at matching pose matrices.

Quadruped gaits reuse sagittal inverse kinematics with species-sized leg lengths and scapula travel. Contact advances at constant speed in place. Lift is zero at touchdown, and ears, jaw, tail and paws use ordinary independent tracks. An unmapped human clip is not an ear animation.

A desktop preview is a separate actor and playback cache, not a script mutation. Only accepting it populates the active scene. The CLI, preset and group use the same rig and clip builders.

[Creature templates](cli.md#rigged-creatures) expand once to ordinary named `mesh_snapshot` parts, authored vertex weights, custom bones and a keyed take. No live dependency on the generator, network or a second scene evaluator. Timeline strips may reference matching family keys; converting the result to independent keys freezes it. A portable motion group normalizes translations using the rest span and shares the same single rescaling step as human retargeting.

## Project performances

The animation workspace, CLI and MCP resolve the active binding's actions before the retargeted library. A `vbuilder.performance/1` document describes ordered clip placement in destination frames with independent source-time trims. Composition evaluates it against one target skeleton and emits editable timeline tracks. Local strips can also pin one action in `projectAction` so a same-named built-in cannot change playback after transfer. Geometry scripts remain independent of motion library installation. See [project actions](spec.md#project-actions-and-layered-performances).

Cross-project layers qualify action names with a source ID. Resolve only referenced banks, reserve explicit joint pairs first and evaluate on the destination bind pose. A held pose samples one source second. Ground contact compensation operates on the target skeleton and reports residual error. Changing a referenced project or action bank invalidates the read snapshot.

## Motion identities

Only a user-requested import may contact an HTTP(S) endpoint or fetch Git objects. Git reads a regular blob from a single commit without checking out a working tree; a directory, symlink or script is not a manifest. HTTP reads one response without following links. A preview does not publish. A confirmed import validates the whole group and can pin the source digest separately from the current installed revision.

A repository is a data namespace, not an executable package. A strip stores the exact `group/clip` key; its slash is not a file lookup or a new token in vbuilder-pipe. Installing another library cannot shadow unqualified clips. Loading timelines never imports from the network. [Motion groups](spec.md#motion-groups) preserve subframe phases, rational rates, and source scale; a new action saved from a compiled take is independent of its original strips.

[Joint maps](cli.md#joint-mapping) operate on the effective track names of one group or one clip, not on global aliases. Keep the authored sample units and height together; apply scale only at playback. A derivative publishes new per-clip maps and leaves existing strip keys untouched.

BVH library intake resolves each joint's declared channel order in the source basis before deriving continuous native XYZ angles. It does not flatten into a human timeline, discard unknown joint names or use a rounded frame rate to retime the keys.

glTF motion intake merges source knots with a sampling grid (explicit rate, animation `extras.fps`, or 30 fps). STEP uses a hold at the preceding binary32 instant. LINEAR and CUBICSPLINE resolve in the source graph before conversion to local XYZ keys. The result preserves elapsed seconds, not continuous spline handles. Split takes above 3601 combined sample times.

Directory intake creates the same flat group, using relative stems as labels, not nested namespaces. A Git folder is a snapshot of regular blobs at one commit. Both paths share a deterministic receipt over ordered paths and source byte digests, then publish only after every capture and the combined manifest pass validation.

## Animation offsets do not rewrite script geometry

[Shape targets](morph.md) live on bound vertex IDs. A timeline overrides the
default envelope and passive piecewise joint drivers scale it. Resolve the
offsets *before* linear skinning. Inverse pose tools subtract other offsets
to isolate one correction. A sparse correction never silently becomes a
base-mesh change. GLB delivers sampled weights, not the authoring expressions.

[Blender input](blend.md) separates source and optional explicit dictionary hashes. A static Mirror/Array target transform or Key.eval_time sample is recorded as evidence, never a live pipe dependency. `inspect --rig` shares the mesh solver without creating geometry. Root-local limits, IK, Spline IK and B-Bones modify a saved pose snapshot. Layered Action and NLA mixes are independent, slot-scoped integer-frame timeline candidates, not a live constraint or action stack.

## Separate clocks and output identity

[Production recipes](production.md) are inert host JSON. They bind a source revision, Agent edit plan, shot template and budgets without giving pipe scripts filesystem access or approval authority.

The [level fixture](game-assets.md#fixtures) collision mode belongs to the placement recipe. Traversal and rigid simulation use the same named part as the exported level.

[Ink planes](agent.md#ink-relief) turn selected layers into independent editable mesh snapshots in one transaction.

[Encoded audio](film.md#attach-encoded-aac) stays outside the pipe language. The film adapter maps indexed video samples to wang-av, which checks AVC and ADTS framing, writes the two-track MP4 and reads both tracks back. Publication requires identical compressed payloads and an exact integer 48 kHz presentation clock.

[PCM track assembly](film.md#attach-a-pcm-soundtrack) uses integer video ticks for offsets and end times. The same wang-audio block decoders handle IMA and Microsoft ADPCM WAV in the muxer and timeline. The two-track reader checks sample and chunk tables before exposing video or audio.

[Composite overlays](film.md#composite-overlays) use the sequence sheet and a revision pinned to the device and blend algorithm. The application submits the stack to Metal or D3D11 compute with one pixel per thread. The separate Wang WGDL test and application share an integer CPU reference. Optional FFmpeg 7 reads VP9 from a memory buffer with no file callbacks and hands I420 planes to wang-av. The wang-av adapter accepts VP8 keyframes and writes WebM, RGB AVI and ARGB MOV. MP4 audio strips try the exact PCM layout first. AVAssetReader or Media Foundation decodes supported MP4 and M4A audio tracks to PCM16 for conversion to Q31. The shared wang-audio library decodes WAV and FLAC to Q31 and resamples timeline sources. The mixer rounds absolute frame boundaries to 48 kHz sample positions before summing stereo contributions. Studio uses the standard Wav peak scanner on the same PCM16 mix that MP4 receives. AVFoundation and Media Foundation supply bounded presentation-order frames for other local MP4 profiles. Optional AAC output passes the 48 kHz mix to FFmpeg 7. wang-av verifies packet identity and the edit clock. The desktop player monitors the export mix on the system audio device. Clip I/O and rendering stay outside pipe evaluation.

[Particles](film.md#particle-fx) are shot-local host data; stable spawn ordinals on the rational film clock make random seeks independent of render order. No particle operator, mutable RNG or I/O is added to the pipe.

A [film sheet](film.md) sequences projects rather than adding state or file I/O to the pipe
evaluator. A source take has sample endpoints; a movie has picture counts. Every time mapping
derives from the integer output frame, not incremental floating-point playback. Output projections,
pose queries and cached rendering share the same transforms. A reel depends on shot-local inputs,
while publication separately checks whole-film identity and first-frame evidence.

## Guarded corrections and authored binding

[Agent transactions](agent.md) preserve procedural source. Exact corrections append a pure
`mesh_patch` operator, checking its upstream fingerprint before using any vertex IDs. A separate
`vbuilder.binding/1` data document pins rest geometry and stores named joints, locks and four-slot
weights. Its optional `retarget_height` decouples library translation scale from changes in bone extent.
Mesh, bind and take are staged together and replayed before a new manifest becomes visible.
No GUI, Python host, Blender installation or executable script is needed.

[Loop reshaping](agent.md#loop-tools) resolves explicit vertex order or a single unbranched selection before writing positions. The desktop and headless editor share this code path. Studio's `--ui-map` describes presentation in pixels, never model coordinates; surface targets are not edit authority. The glass compositor is linked only by the native editor.

## Guard interpolation support separately from the source

A [correspondence](surface.md) can change within an ordered edit plan after
the initial revision check. A second digest binds original IDs and projection
data before a surface transfer. The ambiguity policy distinguishes geometric,
UV and normal continuity. Motion checks work on the final deformed positions.

## Reverse skinning is a host operation

A [skinned glTF input](skin-import.md) does not become an opaque loader in
a pipe expression. Transform the sampled inverse-bind products into native
parent-relative keys. Reopen geometry as inert snapshots. Validate the
recompiled skin against every original packed vertex before publishing;
never merge by proximity or execute a file-defined URI. The game handoff
is a lossy authoring boundary, not a backup of the original graph.

## Blender input is data, not a program

Desktop Open, CLI inspect/convert and MCP inspect share a read-only [Blender mesh importer](blend.md).
It resolves file-local block identifiers using the project's DNA. It never executes embedded scripts,
drivers or add-ons, opens referenced libraries or adds an implicit input to the pipe evaluator.
A Blender file is not a `.vproject` manifest, a `.vbuilder` source or a trusted `.wang` generator.
An explicit `project import` bakes transforms and unit conversion once. Its `mesh_snapshot(sha256)`
expressions resolve only content-addressed VBM1/VBM2 records in the same text. A content record
cannot read files or supply script syntax. Names are validated independently of geometry.
The short part declarations remain patchable even when the model data is large. Geometry
records are deduplicated; edits are normal pipeline stages on independent decoded meshes.

## Project composition vs execution

[The project control plane](project-flow.md) links existing files or planned slots without forcing starter geometry. The manifest is data, not an executable recipe. Status discovery and MCP do not implicitly run a generator, approve a review or launch a batch. Model verification is explicit. Link validation is shared with the desktop.

## Images are inputs to tools, not hidden dependencies of scripts

[views](views.md) converts referenced PNGs into explicit `profile_loft` sections and optional front-depth pins. The evaluator never decodes a reference, loads a network model or executes image metadata. Each split silhouette run becomes a named, independently editable shell. Generated source can be replayed offline after the reference directory moves. It retains an input fingerprint, not image data. The UV projection command is separate and explicit.

For a [hollow profile](spec.md#hollow-profiles), `wall` reduces both ellipse semi-axes in each section's XY plane. The evaluator keeps the original outer rings first and appends the inner rings in section order. Matching quad diagonals preserve the correspondence across changes in center and aspect. Inner faces reverse winding and U together. Two annular rims complete the single closed surface. Front pins require a solid loft.

Profile vertices trace CCW ellipses in increasing Z. A pin has nonnegative weight `max(0,1-(dx²+dz²)/r²)²`; the weighted sum of target-Y offsets is divided by the greater of one and total weight. Preserve a 2.5% minimum distance to the mid-plane. This is a surface adjustment, not an exact interpolation guarantee. Fit controls and held-out measurements are distinct. Reprojection checks candidate triangles at the reference scale, not the source profiles. A named focus window reprojects triangles again at local resolution. It does not upscale the global preview or substitute source colour for depth.

## Editable geometry, motion and first-frame review

`sculpt_region` is pure value-in/value-out geometry. Compute the mask, source normals and one-ring differences before changing positions; the result keeps the original triangle and corner UV layout. The region CLI checks the entire scene after replay rather than trusting the brush. A source hash and an edit budget bound the write. See [region](region.md).

Time is not a mutable global in the mesh evaluator. A [timeline](timeline.md) compiles author-space clips, masks, key layers and [two-bone IK](ik.md) at integer frame boundaries. The editor and CLI share the take transaction; `timeline key` compares all compiled local channels and rejects spill. Baked interpolation between authored frames can differ from Euler interpolation.

`review` is an independent [visual direction gate](art-review.md), not a variant of `delivery compare`. An optional project-relative `artReview` binds a human decision to source and image fingerprints. Rendering a single PNG does not require a successful review. Sequence output must be explicit. Neither the reference texture nor the annotations enter a game mesh.

## Character patterns

`atelier(layer)` is a mesh expression, not a file loader. It accepts one whitelisted
Lune layer ID (see [the legacy fixture](../examples/characters/lune.vbuilder)).
Full-size and miniature collections are cached separately per evaluation; results are
cloned before pipeline edits. The Wang pattern definitions do not execute user code.
Keep the part IDs and mm scene unit to opt into the same fitted rig in GUI and CLI.
Weights precede material batching, and the vertex index keeps UV and hard-normal splits.
See the [delivery contract](lune.md).

## Studio data and executable boundaries

The mesh grammar does not depend on UI language, keyboard layout or motion IDs. Desktop
and CLI share StudioPacks for JSON validation, key resolution and fallback. English UI
labels are stable message IDs. `studio template` exports a dictionary, bindings or joint
curves; no executable hooks are taken from packs. The editor keeps the last valid snapshot
while files are being edited. Explicit removal unloads it. Only a trusted Wang program or
add-on can run code. Drag previews operate on a temporary mesh, then emit one reproducible
pipeline change on release. See [contracts](spec.md#studio-data-contracts).

## Programs, projects and scenes

Use **Wang** for executable automation. A trusted `.wang` generator can import
[`WangScene.wang`](../src/WangScene.wang) to construct named parts and materials and
write a scene to stdout. Try `vbuilder-cli run examples/studio_camera.wang -o build/camera.glb`.
The desktop equivalent is `vbuilder --run examples/studio_camera.wang`. No Python bridge or
external DCC is involved. Add-ons keep their separate Wang plugin contract.

A `.vproject` is a data-only project manifest; a `.vbuilder` is a deterministic scene description.
Opening a manifest does not import or execute arbitrary programs. This keeps evaluation, geometry
checks, editing and headless builds on the same versioned grammar.

## 1. Purpose and ownership

`vbuilder-pipe` is the self-maintained scripting language of vbuilder. It is owned and
versioned by vbuilder:

- `language: "vbuilder-pipe"`
- `language_version: "0.1"`
- canonical file extension: **`.vbuilder`** (`.vb` is accepted as an input alias by some
  commands)
- `vbuilder-cli spec --json` reports `"schema":"vbuilder.spec/1"`, `"language":"vbuilder-pipe"`,
  `"language_version":"0.1"`, `"extension":".vbuilder"`, `"version":"0.4.0"`

The language is an original grammar. It is **not compatible** with Bob-Pipe or Sculta-Pipe.
Bob and Sculta are only product/workflow inspirations; no Bob or Sculta source, grammar text,
flag conventions, JSON layout, or recipe is copied into vbuilder-pipe (see
`THIRD_PARTY_NOTICES.md`).

Why a self-maintained language:

- Geometry scripts need a small, deterministic evaluator that runs identically in the Wang VM
  interpreter and native AOT build, with no hidden globals and no wall-clock or random input.
- Named arguments with strict rejection of unknown kwargs prevent typos from silently
  producing no-op transforms.
- The pipeline operator, `check` invariants, stage trace and `mesh_hash` are first-class
  language concepts that the CLI, GUI and MCP server can reason about directly.

## 2. Design principles

### 2.1 Explicit `|>` with left-value first argument

`a |> f(x, k=v)` is exactly `f(a, x, k=v)`: the left value becomes the **first positional
argument** of `f`. Chains are left-associative and evaluate left-to-right.

- The RHS of `|>` must be a function call `name(...)`, except the special `check(...)` form.
- There is no implicit placeholder (`$_`, `$0`, `_`), no operator overloading, and no
  dependent syntax on pipe position.
- The single `|` operator is a syntax error. The parser rejects it with a hint to use `|>`.

### 2.2 No indentation-sensitive continuation

Continuation across lines is explicit and rule-based. A statement may span multiple lines only
when the current statement line (after stripping its `#` comment and trimming trailing spaces)
**ends with `|>`**, or the next line (trimmed) **starts with `|>`**. Prefer keeping stages on
one line, or trailing every continued line with `|>`.

### 2.3 Immutable by default; pure transforms return new meshes

- `let name = expr` creates a private immutable binding. Values use value semantics: every
  transform and operator returns a **new** mesh; source bindings are never mutated.
- Material and node name are carried along by transforms; boolean `union` inherits material
  from its first operand.
- `let` bindings do not appear in the scene graph. `part "name" = expr` registers a named
  scene node in definition order (duplicate names replace in place) and also updates the last
  mesh (`s.last`).

### 2.4 Named arguments and strict unknown-kwarg rejection

Each function declares its accepted positional and keyword names. An unknown keyword
argument, a positional argument after a keyword argument, or a name given both positionally and
by name is an `E_ARGS` error. Typos therefore fail loudly instead of silently no-opping.

### 2.5 Script-level invariants and machine-actionable errors

- `check <rule>` (or `check rule1, rule2`) asserts facts about the most recently computed
  mesh (`s.last`). The same rules appear as a pipe stage `value |> check(rule...)`, which
  passes the mesh through unchanged.
- Text errors are two lines:

  ```
  line <L> col <C> [<CODE>]: <message>
  hint: <actionable fix hint>
  ```

  `L` and `C` are 1-based. Source-independent engine gates report line/column `0`.
- JSON failures use the `vbuilder.report/1` error object: `code`, `message`, `line`,
  `column`, `hint`.

### 2.6 Trace, hash and bisection as first-class features

- `trace` records every pipeline stage: stage 0 is the base primitive / initial expression;
  stage `k` is the result after the `k`-th `|>` operation.
- Each stage carries a deterministic `mesh_hash`, topology counts, volume in script units and
  elapsed milliseconds. `--until-stage N` runs only through stage `N` so a broken part can be
  bisected without rebuilding the whole script.
- `verify` runs built-in geometry validation plus every script `check` assertion.

## 3. Grammar (EBNF-like, vbuilder-pipe notation)

```ebnf
script        := statement*
statement     := units_stmt | let_stmt | part_stmt | check_stmt | bare_expr_stmt
units_stmt    := "units" "(" STRING ")"
let_stmt      := "let" IDENT "=" expression
part_stmt     := "part" (STRING | IDENT) "=" expression
check_stmt    := "check" check_rule ("," check_rule)*
bare_expr_stmt := expression

check_rule    := "watertight" [ "=" ("true" | "false") ]
              |  "min_volume" "=" NUMBER
              |  "max_volume" "=" NUMBER
              |  "min_tris" "=" NUMBER
              |  "max_tris" "=" NUMBER
              |  "bbox_max" "=" point

expression    := comparison
comparison    := additive (("==" | "!=" | "<" | ">" | "<=" | ">=") additive)*
additive      := term (("+" | "-") term)*
term          := unary (("*" | "/") unary)*
unary         := ("-" | "!") unary | call_primary
call_primary  := primary ( "(" [args] ")" )*
primary       := NUMBER | STRING | "true" | "false" | "pi" | IDENT
              |  "(" point ")" | list
args          := positional ("," kwarg)* | kwarg ("," kwarg)*
positional    := expression ("," expression)*
kwarg         := IDENT "=" expression
point         := expression "," expression ["," expression]
list          := "[" (expression ("," expression)*)? "]"
```

### 3.1 Pipe stage

```
pipeline := primary ("|>" call "|" check_form)*
call     := IDENT "(" [args] ")"
check_form := "check" "(" check_rule ("," check_rule)* ")"
```

`a |> f(args)` lowers to `f(a, args)`. In a pipe chain the accumulated mesh is supplied as the
first positional argument at each stage.

### 3.2 Precedence (lowest to highest)

| Level | Operators |
|---|---|
| 1 | `|>` pipe (special form) |
| 2 | `==` `!=` `<` `>` `<=` `>=` |
| 3 | `+` `-` |
| 4 | `*` `/` |
| 5 | unary `-`, unary `!` |
| 6 | call, primary (number, string, bool, `pi`, identifier, point, list) |

### 3.3 Comments and strings

- Comments start with `#` and run to end of line, **outside** double-quoted strings. Hex
  colors such as `"#e8f0ff"` contain `#` and are valid inside strings.
- Both `#` and `//` line comments outside strings are supported (single `/` stays division).
- One statement per line; a trailing `;` is tolerated.
- Identifiers: `[A-Za-z_][A-Za-z0-9_]*`.
- Numbers are float64: `0.12`, `1e-3`, `42`. Strings use double quotes; escape sequences `\n`,
  `\t`, `\r` are recognized inside string literals.

## 4. Units, coordinates and placement

### 4.1 Coordinate system

- Coordinates are **Z-up**: X right, Y into the plane, Z up.
- Angles are **degrees**, Euler XYZ: rotation applied X, then Y, then Z around the local
  origin (or the `origin` point on `rotate`).
- Lengths in the script are `units`. Supported units:

| Unit | `unit_scale` |
|---|---|
| `m` | 1.0 |
| `cm` | 0.01 |
| `mm` | 0.001 |
| `ft` | 0.3048 |
| `in` | 0.0254 |

`feet(x)` and `inches(x)` evaluate to numbers in the active scene unit. For a door, `box(feet(3), inches(1+3/4), feet(6)+inches(8))` gives the same physical dimensions in all five units. Studio rounds imperial dimensions to the nearest 1/64 inch for display. Model data retains the original precision.

`units("mm")` is strongly recommended for small mechanical parts so numbers stay readable
(e.g. `width=60` millimeters).

### 4.2 Placement kwargs on primitives

All primitives accept the common placement kwargs in this fixed order:

1. `rot=(rx, ry, rz)` — degrees Euler XYZ around the local origin.
2. `z0=<number>` — align the bottom (minimum Z) of the rotated mesh to the given Z.
3. `at=(x, y)`, `(x, y, z)`, or a list of points `at=[(x,y,z), ...]` — translate to the
   position(s); with a list of points, one concatenated copy is placed at each point.

Except `extrude` (local Z spans `0..height`), round/box primitives are centered at local
`(0, 0, 0)` (Z in `[-height/2, height/2]`); `z0` shifts the bottom to the specified Z.

### 4.3 Transform semantics

- `rotate(rx, ry, rz, origin=(0,0,0))` rotates degrees Euler XYZ about the `origin` point.
- `scale(s)` uniform scalar, `scale(sx, sy, sz)` axis scales. A negative determinant flips
  triangle winding so outward normals stay correct.
- `mirror(axis="x")` returns only the mirrored copy across the coordinate plane normal to
  `axis` (`"x"`, `"y"`, `"z"`); winding is flipped to keep outward normals.
- `mirror_both(axis="x")` is the symmetric union of the original plus its mirror. It uses CSG
  union; for touching or near-touching copies prefer non-overlapping `mirror` pairs or `join`.
- `join(a, b, ...)` (alias `combine`) concatenates geometry into one mesh; shells stay
  separate (`components` counts disconnected bodies). Watertight stays true when every input
  shell is watertight. Use `join` for multi-body assemblies; use `union` when you want a single
  fused solid.

### 4.4 Export and report units

- `.glb` and `.gltf` convert Z-up to glTF Y-up `(x, z, -y)` and multiplies positions by `unit_scale`
  (overridable with `--export-scale`). It embeds PBR material color/metallic/roughness and
  `asset.extras.unit_scale`.
- `.obj`, `.stl`, `.ply` keep Z-up coordinates and multiply positions by `unit_scale` (a
  `units("mm")` part therefore exports real-world meters by default; pass `--export-scale 1`
  to preserve numeric millimeter values in STL).
- Static FBX ASCII, DAE and USDA use the same Y-up basis. In contrast to eval/convert,
  game export uses the selected engine's native space for OBJ/STL/PLY. It reads units
  from the evaluated scene unless explicitly overridden. Animation export separates
  skinned glTF/GLB from single-clip BVH motion data.
- Report metrics (`volume`, `area`, `bbox_min`, `bbox_max`) are in **script units**:
  `volume` in `unit³`, `area` in `unit²`.

## 5. `check` rules

| Rule | Meaning |
|---|---|
| `watertight` | Assert the mesh is a closed manifold (boundary edges 0, non-manifold edges 0). |
| `watertight=false` | Explicitly assert the mesh is open, during debugging. |
| `min_volume=<num>` | Volume ≥ value (script units³). |
| `max_volume=<num>` | Volume ≤ value. |
| `max_tris=<int>` | Triangle count ≤ value. |
| `min_tris=<int>` | Triangle count ≥ value. |
| `bbox_max=(x, y, z)` | All three bbox maximum coordinates ≤ the given bounds (script units). |

Statement form (applies to `s.last`):

```vbuilder
part "flange" = pipe(outer_radius=30, inner_radius=12, height=8, segments=48)
    |> material("aluminum")
check watertight
check min_volume=10000, max_tris=5000
```

Inline pipe form (passes the mesh through unchanged):

```vbuilder
part "p" = box(width=10, depth=10, height=10) |> check(watertight, bbox_max=(5, 5, 5))
```

A failing check reports code `E_CHECK` with expected vs actual values.

`verify` built-in checks per selected part: finite coordinates (`finite`), zero degenerate
triangles (`degenerate == 0`), watertight closed manifold, positive volume, non-empty mesh
(`tris > 0`).

## 6. Deterministic `mesh_hash`

`mesh_hash` is a FNV-style polynomial rolling hash computed in pure integer arithmetic after
coordinate quantization, so it is identical across runs and across the VM interpreter and
native AOT build.

- Modulus `m = 2147483647`; multiplier `65599`; initial `h = 1`.
- Mix: `h = (h * 65599 + ((v mod m) + m) mod m) mod m`.
- Sequence mixed in (canonical geometry view, computed on a private normalized copy of
  coordinates only — intermediate CSG meshes are never reordered):
  1. vertex count,
  2. vertices sorted ascending by their `(qx, qy, qz)` quantized triple, each vertex
     contributing `qx, qy, qz` (`q = floor(v * 10000)`, exact floor via `as int64` minus 1
     when truncated, on the 1e-4 script-unit grid),
  3. triangle count,
  4. triangles sorted ascending lexicographically by a canonical 9-tuple, each triangle's
     9 values hashed in order. A triangle's 9-tuple is its three corners' quantized
     `(qx, qy, qz)` triples flattened; corners are cyclically rotated (winding preserved)
     and the lexicographically smallest of the 3 rotations is chosen.
- The hash is returned as a decimal integer string.

What changes the hash: quantized corner positions on the 1e-4 grid or topology change.
What does **not** change the hash: vertex numbering, vertex buffer order, triangle list
order, cyclic corner rotation (winding is preserved), material color, preset name,
metallic or roughness. This makes `mesh_hash` invariant to BSP polygon emission order
while keeping material changes invisible. On different CPU architectures / compilers,
tiny floating-point differences at exact grid boundaries can rarely move a coordinate to
an adjacent quantization cell; verify cross-toolchain equivalence additionally with
`watertight`/`volume`/`tris`. Wall-clock timings (`ms`, `elapsed_ms`) are never hashed.

## 7. Non-goals and explicitly unsupported features

- No `.pipe` extension, no newline-leading `|` continuation, no Bob-Pipe or Sculta-Pipe
  compatibility.
- No hidden variables or globals; no mutable global state in scripts.
- No random builtins and no wall-clock input in evaluation; scripts are deterministic.
- No `shell`, `subsurf` or `loft` aliases; scripts referencing them fail
  loudly.
- No transparency or refraction rendering; the `glass` preset is a tinted shading preset only.
- No 3MF export; unsupported formats and unknown flags (e.g. `--spp`) exit with usage error
  instead of being silently ignored.
- The default preview renderer is a zero-GPU pure-Wang shaded software rasterizer (orthographic Z-up, Gouraud
  vertex-normal shading + Blinn-Phong-style specular, Z-buffer, non-black gradient backdrop).
  The independent `agent look` CPU and GPU integrators reuse the baking BVH, not the raster buffer. The D3D11 and Metal sessions share a packed layout, trace math, post-processing stages and per-group counters. Each material uses six float4 rows: base/roughness, emission/metal, tint/pattern, absorption/transmission, IOR/scene-glass flag and image layout. A textured scene adds two UV rows per triangle and packs only selected linear RGB cells. Bilinear taps clamp or wrap inside the cell. UV rows follow BVH triangle order, not the source triangle order. The flag retains the any-hit shadow path for opaque scenes. Smooth glass samples a reflected or refracted continuation using the geometric normal and exact dielectric Fresnel on both CPU and GPU. Metal command buffers complete before the CPU reads shared storage, and jobs release native objects on cancellation or error. The GPU path packs the same tree with forward escape links; fixed compute code consumes data only. No window, user shader, or GUI import is needed. `agent devices` is a separate, explicit probe; `spec` stays independent of the display hardware. Studio defaults to `auto`, whereas headless requests without a device keep CPU semantics. `LookCamera` fits a common parallel or perspective sensor, with scene-relative lens disk and focal distance. All disk rays for the same pixel sample converge at the same point on the focus plane. Depth is axial rather than slant range. Both follow the same linear HDR and first-sample guide contract. GPU jobs keep these buffers on-device, ping-ponging through three filter strides. Per-tile readback contains bounded group counts and optional preview pixels, not float radiance. The final pass packs RGBA8. Each filter stride processes the entire plane before the next stride, even when a UHD frame spans multiple dispatches. Hardware-only budgets never enlarge CPU fallback limits.
  Its Monte Carlo seed is local to a render. Look overrides, including material graphs, do not mutate model data. Studio’s explicit **Bake PBR** action emits an ordinary `material(...)` stage. Agent `material.bake_pbr` uses the same graph evaluator and lowers every connected output socket (optionally averaged over supplied samples or a UV grid) to `material.set`; this is not a live graph dependency.

`curve_tube`, `nurbs_patch` and `curve_array` evaluate to ordinary triangle meshes. The shared local rational basis is tensorized for patches. Paths invert a sampled arc-length table and parallel-transport the frame along the path. In [tube profiles](spec.md#paths-array-and-studio-appearance), `widths` scales the taper at evenly spaced arc distances. The transported section rotates by `roll + t * twist` degrees and `aspect` scales its second axis. Strand centers follow their own orbital angle in `turns`. Changing the profile preserves vertex order, faces and corner UVs at fixed sampling. The editable source retains the control net. A `mesh.brush` stroke makes a simultaneous vertex edit and is stored as a replayable mesh patch.

## Encoded media strips

Sequence edits operate on a separate JSON data model. Use zero-based half-open strips internally and convert to the one-based MP4 sync table at remux. Only an IDR may start a strip, and the sample clock must match. Reordering encoded bytes does not run source code or re-evaluate the scene.

## Drawing animation

Stroke keys share the shot clock, not the mesh or bone coordinate system. The numeric probe and compositor use the same pressure and arc-length sampler. Standalone paper shots need no dummy actor or mesh. Neither ink nor paper adds pipe syntax.

## Capability inventory

The human report and JSON compute percentages from the same domain rows, without assigning an arbitrary completion fraction to partial features. The denominator includes host workflows and is not a language or external product feature count.

## Even panel insets

`panel_inset` shares one offset kernel with face-mode Studio and Agent edits. Oriented boundaries identify the material side, including around holes. The minimum of each cap triangle's quadratic signed area during offset prevents folds even when the final winding alone would look valid. Existing radial inset modes retain their previous parameters.

## Anchored UV sewing

The optional `anchor_face` on `uv.stitch` selects a stationary island before any cuts are applied. A single 2D similarity preserves the rest of the other shell; exact snapping of matched corner groups restores adjacency. No geometry or new pipe syntax is involved.

[Groom recipes](agent.md#scalp-grooming) weight the scalp surface by its linearly interpolated vertex field. Generation runs at edit time. Replay uses the saved mesh and binding so reordering the modifier stack requires an explicit rebuild.

[`mesh.loft`](agent.md#profile-loft) stores explicit guide coordinates in the Agent plan. The evaluated mesh patch records geometry and the two original endpoints determine attribute interpolation along a column.

UDIM destinations are an ordered `tiles` list on `uv.pack`. Shelf coordinates are tile-local; locked obstacles stay in global UV space. The mesh persists global corner coordinates. UV probes opt into tile bounds explicitly, preserving lightmap validation. Material slots resolve numbered images before the unnumbered fallback. The graph baker clips coverage to one tile while interpolating the original UVs and model positions.

A [shape channel](morph.md#in-between-shapes) drives dependent envelopes before distributing its weight across adjacent in-between meshes. Delivery samples the distributed weights into standard morph animation.

[Mesh cloth](agent.md#mesh-cloth) is an offline solve on the sampled skinned surface. The binding stores the inverse-skinned displacement as morphs. The active take owns the weights and the project owns the recipe and edit guards. This keeps playback independent of the physics device.

[Delta Mush](agent.md#delta-mush) runs after shape mixing and skinning. Neighbour lists and rest detail belong to the sampled actor generation. Its GLB corrective targets are derived on an export copy.

The [dual quaternion blend field](agent.md#dual-quaternion-skinning) belongs to the binding. Deformation follows morph evaluation. Each vertex aligns quaternion signs against its strongest influence, then interpolates linear and rigid positions. GLB delivery solves additive offsets in bind space and verifies the exported positions against the source motion.

The host stores weight layers as a packed base plus sparse named targets. Mirroring copies targets with their mask values and remaps joint pairs before evaluation on the receiving side. Each target can have a per-vertex mask, independent of the layer opacity. It verifies the effective rows before publication. The pipeline evaluates ordinary bound meshes. Dynamics guides use the original rest mesh, and motion maps can explicitly change each local joint basis before retargeting. None of these project options add pipe tokens.

Level modules resolve local instance transforms and path overrides before grid occupancy checks. The optional hash pins the recipe's definitions. Expansion produces the same ordinary named parts as manual stamps and adds no runtime dependency on a module library.
Arched bays consist of independent extruded wedges with axis-aligned per-piece collision bounds. The rectangular clearance under the spring line supplies a doorway. A rail has no doorway and blocks walk edges.
Millimetre-scale inlay meshes are tracked for replay but use their host slab and step collisions. The topology gate runs per generated part because a standalone pipe `check` sees the last part.
[Fixtures](game-assets.md#fixtures) embed bounded independent part expressions. The level generator converts to centimetres, applies the instance turn and translation, validates the resulting solids and emits the transformed parts. Reopening the level never reads a linked file.

Studio Hammer and Agent `skin.hammer` use mesh adjacency, not spatial proximity. Only the previous ring supplies samples, so input selection order and nearby unattached garments cannot affect the repair.

The XYZ filter is opt-in because preserving orientation at keys is not the same as preserving the path between them. Graph channels use explicit rotation groups; take-derived channels bind to the original track and key slot. Applying values requires an unchanged source take and sample grid, not just a matching bone name.

The timeline's `graph` interpolation stores the union of authored frames with independent scalar cells. Missing axis keys use JSON null rather than a fabricated zero. Loaded graph tracks and the graph editor share a prepared sampler; the ordinary compiled clip remains the export boundary. No pipe grammar changes.

Cut strips retain a separate source phase and fade window. Source playback can loop and run backwards while the envelope advances only once. A split uses a half-open left segment, so both layers never contribute the same sample twice.

## Surface scatter

`scatter` realizes one triangle mesh rather than adding a second instance format. A seeded area CDF and barycentric rejection implement continuous vertex density. A spatial hash checks distances between final origins. The Agent can additionally return the sampled coordinate frames for runtime instancing. Studio pins the two inputs as embedded meshes so later source changes cannot silently redistribute an accepted scatter.

## Curve deformation

The built-in kit dispatcher constructs source only from bounded values and known presets; it never invokes the plugin host. `model.lod` reuses short-edge contraction and appends the completed levels through the existing mesh snapshot replay path. LOD groups refer to the original and generated names and carry actual triangle counts.

Path arrays copy geometry; `curve_deform` instead moves each existing vertex in a transported orthonormal frame. Both use the same arc-length sampling and reject undefined frames. Studio binds a private copy of the selected mesh for stage preview, then inserts the operation into the named part's modifier stack.

## Local refinement

`refine` and `mesh.dyntopo` share an indexed edge split. Geometry follows vertex identity rather than welded position, while UVs follow corners. The Agent retains ordered parent pairs for skin and morph interpolation across passes. An optional Agent-only `collapse_ratio` contracts an independent set of short interior edges onto existing endpoints. The old-to-new map applies to skin and interpolated morphs before the brush. All three stages form one replayable edit. A symmetry stroke can require disjoint reciprocal edge pairs. Both contractions must be valid before either is committed. Solid remeshing is separate: the geometry CLI and sculpt tools share the occupancy sampler and BVH signed-distance field. The quad method emits one dual face per crossing, relaxes along perimeter edges rather than storage diagonals, and persists editable pairings in Agent project edits; the field method solves a regularized QEF per dual cell from crossing-edge SDF normals, placing vertices on sharp features before optional relaxation.

Portable AVC decoding pairs the bounded MP4 sample table with the encoder's exact parameter sets. A single reference buffer retains skipped blocks between frames. Any malformed slice invalidates the decoder until a new snapshot is opened. Decoded pixels use top-down RGBA after edge cropping.

The look renderer keeps the display LUT in the saved JSON. File access happens only on explicit import. During GPU setup, scene row 9 points at the LUT domain, inverse range, strength and red-fastest RGB entries. The common Metal and HLSL post stage and CPU path order the fractional RGB components to interpolate four tetrahedron corners. Grading follows the display transform, look and legacy contrast, before byte quantization.

Built-in kit insertion generates ordinary part statements. Replay retains a declaration when its mesh fingerprint matches, otherwise it records the final mesh snapshot. The parser needs no kit-specific syntax.

Branch remeshing traces opposite edges across the whole quad cage. Each closed strip gets one shared midpoint per edge. Intersections add one face centre. New vertices have valence four and preserve the valence of existing vertices. Signed-distance projection is limited by edge scale. A folded pair triggers local retreat toward the original interpolation.

Limb remeshing projects closed rings through a triangle BVH. Ring spacing decreases toward a chosen joint. On a solid, two projected Coons grids keep exceptional vertices at the ends. On a cuff, paired inner and outer loops join across two annuli. UV seams follow the rims and a single longitudinal cut. A ring starts at vertex `ring * sides` and runs around the signed axis. The operation appends an unbound rest mesh.

Quad flow scores local topology with the signed angle defect and squared valence error. Bend zones raise that error cost linearly toward their centers. Each sweep replaces disjoint two-face disks, preserves the six boundary edges and checks neighboring normals and convexity when sliding endpoints. Final manifold and quad checks precede publication. This is a local CPU pass.

## Authoring data versus pipe operations

[UV packing groups](uv-tools.md#uv-锁定组) are scoped to the current chart partition. Only final corner coordinates enter the mesh patch.

[Control templates](agent.md#modular-control-rigs) resolve named guides once, store durable joint IDs and regenerate handles from the current binding. FK handles write normal key layers. Goal handles supply default effector settings.

[Body IK](agent.md#whole-body-ik) solves simultaneous positional targets on compiled poses. It stores root translation and local rotations in standard timeline layers. No engine solver is required.

[Scalar connections](scene-constraints.md#scalar-connections) use typed scene channels. Earlier rows can feed later rows. Inputs must resolve, and named outputs initialize to zero unless the object has a keyed value.

[Constraint baking](scene-constraints.md#bake-an-editable-take) writes another timeline. Transform scale channels and camera targets follow its rational frame clock. Baking has no effect on pipe evaluation or rest vertices.

Door clearance uses a quarter-tile approach on each side of the threshold, then checks the whole link between adjacent walk nodes. Door indices and blocking part names survive export rotation and scale.

[Walk paths](game-assets.md#walk-paths) derive from collision boxes in layout coordinates before the exporter changes axes or scales distances. The desktop invalidates its graph with the scene generation.

[Cabinet runs](game-assets.md#fitted-interiors) expand in a wall-local coordinate system. Their dimensions and appliance positions rotate with the containing module. The host derives the geometry and box colliders from the same solids.

Studio and the level kit record both simple stamps and nested modules in inert batch comments. The GLB/glTF game exporter verifies these records against evaluated parts before transforming [level data](game-assets.md#level-delivery) into the same space as the meshes.

Static GLB/glTF/OBJ intake shares the existing guarded snapshot reader. Component edits store lossless per-part patches; a separated or newly generated part uses another snapshot. Neither a project link nor a plan operation changes the pipe grammar. Component IDs are indexed, not spatially welded. Saved selections and UV layers belong to the active source and record its topology signature. Project revision history and output plans live outside the script. See [Agent protocol](agent.md), [project flow](project-flow.md), [track editing](timeline.md) and [static budgets](delivery.md).

Scene parenting is authoring metadata: scene edits transform rest vertices and pivots together, without adding implicit evaluation to the pipe. Imported node-local matrices are provenance. Face pairings and shading normals are separate from the authoritative triangle list. The editor's disabled modifier lines are comments, not alternate grammar. Reference fusion, offline view analysis, asset indexing, geometry diagnostics, delivery and extension preflight use independent command schemas. See [command contracts](cli.md#planning-history-and-direct-editing).

Job IDs are operational, not script inputs: a canceled batch may be continued only against its original plan. A scene locator belongs to a part; it is not a triangle or a new primitive. Static proxy samples (`surfaceBindings`) and `faceAttributes` carry topology fingerprints. View registration groups annotated points without giving generated views evidence weight.

[Scene composition](scene-timeline.md#scene-references) resolves relative timelines, namespaces and instance edits before binding actors. It shares project data and leaves pipe evaluation unchanged.

[Project takes](scene-timeline.md#project-takes) expand after scene overrides. Matching clocks retain authoring layers. An explicit frame map resamples the solved local motion and shapes before scene constraints.

[Agent scene inspection](agent.md#inspect-a-shot) evaluates the same shot for CLI and MCP. Request-specific graph edits have a separate digest so a caller can compare several solves against a single revision.

[Rigid bodies](scene-timeline.md#rigid-props) use the same world transform and socket sampler as the viewport. Only simulated props change to world keys. The integrator runs at an integer multiple of the rational shot rate, with metre-based contacts and conversion back to scene units.

[Joint motors](scene-timeline.md#joint-motors) resolve a pivot to local anchors once, in the initial pose. The CPU impulse solver interleaves joint and contact corrections. It caps motor impulse across all iterations of one substep, keeping the torque independent of the solver pass count.

[Level stamps](game-assets.md#levels-in-a-shot) are checked against evaluated prop geometry before the first sample. All instances share one copy of the asset-local gameplay data.

Linked level props keep kit and fixture files outside the pipe grammar. The scene resolver reads bounded local inputs, records their content hashes and passes only the built-in kit's expanded stamp to the ordinary static prop checker. This lets the editor and Agent share the same walk graph and export checks.

For rigid mesh colliders the solver builds one BVH in scaled local metres. Each substep projects the moving shape into that frame and transforms contact points back to world space. Angular velocity acts about the prop pivot. The furthest vertex bounds rotational travel. GPU-preferred body pair screening uses world bounds. A CPU triangle BVH limits closest-point sphere contacts and box clipping to the intersecting leaves. For relative travel over half the smallest dynamic half-extent, the solver checks swept bounds with conservative advancement for balls and overlapping time intervals on separating axes for boxes. It resolves the earliest event and screens the remaining interval again. Orientation stays fixed during these linear sweeps. Closed dynamic meshes integrate the first and second volume moments of a tetrahedron fan in scaled metres. The full inverse inertia tensor acts in local coordinates. Face normals and edge cross products provide the separating axes for convex contacts. The bake subtracts the rotated centroid offset from each centre-of-mass key.

[Level collision](scene-timeline.md#level-colliders) expands each selected box into scene space using its prop instance. Translation and rotation apply to the scaled local centre. Size axes use the absolute local extents.

[Actor routing](scene-timeline.md#actor-routes) runs after project takes and level replay. Shortest paths remain in local level topology until placed in the shot. The root layer corrects horizontal movement and adds ground elevation and heading.

[Foot placement](scene-timeline.md#foot-contacts) samples static tread geometry before solving both legs. It retains upper-body animation and replaces the six leg tracks with ordinary rotations and translations. The solver recompiles the final tracks and measures both world ankle transforms at every frame. Optional `sole_m` schedules lift before traversal in ascending order and reverses that path for descent. It checks the high end of the centred sole against the measured tread planes after baking.

[Material groups](material-graph.md#groups) have scoped ports and acyclic instance dependencies. Studio and Agent compile them before sampling and send baked factors to ordinary pipe materials.
OCIO v2 import expands named spaces through scene reference and the configured default view for display spaces. Resolve grouped transforms in order, reversing both order and direction for an inverse. RGB matrices and exponent curves occupy four rows each. Restrict expansion to 16 stages and reject unsupported paths before dispatch.

The Look compositor and material closures share a validated instruction format. Shader stages use linear HDR and normalized pixel coordinates. Shader parameters point to instruction pairs in the scene buffer. Both GPU backends run the same register program. User data never becomes executable shader source.

The look setting `photons` controls light sampling independently of the glass surface definition. The selected device traces both light and camera paths. The CPU builds the spatial index between passes.

An optional [surface closure](material-graph.md#closure) compiles to two float4 rows per instruction. The IOR row's spare channels point to the first instruction and give the count. CPU and GPU use the same validated opcodes. The last register supplies π times BRDF for light sampling and cancels the cosine PDF for indirect light. The fourth channel of the first constant row stores the four one-based output registers as `transmission + 32*volume_absorption + 1024*volume_emission + 32768*volume_scattering`, with zero for each absent register. Refraction and shadow rays share interface tint and extinction. Camera paths integrate constant emission over the segment with the zero-density limit. When scattering is active, eight equal-length cells sample RGB scattering at their midpoints. Each cell integrates absorption plus scattering as extinction. The source adds isotropic single scattering from the projected area of the light at its center, without shadowing on the incoming leg.

[Coupled garment simulation](agent.md#mesh-cloth) combines the vertex ranges only during XPBD. The project keeps separate authored meshes, local pin indices and shape tracks for every layer.

[Cloth delivery](cloth-tri-ccd.md#packed-animation-checks) reconstructs surfaces from packed GLB streams and verifies subframe sweeps independently of solver state.

[Level spawn routes](game-assets.md#walk-paths) use a shared shortest-path tree over verified walk links. Distance fields ending in `_m` use metres in both the layout and delivery graph.

The [equipment kits](game-assets.md#equipment) compile each accessory to independent named declarations in centimetres. Detail tier selection happens before evaluation so the grip origin and overall length survive rebasing into another scene. Each recipe remains editable with ordinary pipe operations.
