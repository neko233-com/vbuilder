# Multi-object scene timeline and camera linkage

Each object can carry up to 64 scalar tracks in `attributes`. Each name uses 1–48 letters, digits, underscores or hyphens. Values are linear `[seconds,value]` keys on strictly increasing whole frames. End values hold. For example, `"attributes":{"charge":[[0,0],[1,1]]}` reaches 0.5 after half a second. [Connect](scene-constraints.md#scalar-connections) routes these values across objects. Actor replacement preserves scene attributes and cast manifests include them with the visible object samples.

`vbuilder.timeline/1` can now carry controller-space switches, parented objects and
camera cuts on the same rational clock as its actor/prop/light tracks. The evaluator
(`Timeline.MultiTake`, `SceneTimeline`) is shared by the desktop transport, the headless
CLI and MCP-free preview tools.

```json
{
  "schema": "vbuilder.timeline/1", "name": "stagescene", "fps": 10, "duration": 2,
  "objects": [
    {"id": "hero", "kind": "actor", "rig": 0, "tracks": [{"bone": "hips", "keys": [[0,0,0,0],[2,0,0,40]]}]},
    {"id": "satellite", "kind": "prop", "parent": "hero",
     "transform": {"position": [20,0,0], "keys": [[0,20,0,0],[2,120,0,0]]}},
    {"id": "cam_a", "kind": "camera", "start": 0, "end": 0.9,
     "transform": {"position": [0,-500,100]},
     "camera": {"fov": 40, "follow": {"actor": "hero", "bone": "hips",
       "offset": [0,-400,80], "target_offset": [0,0,0], "aim": true}}},
    {"id": "cam_b", "kind": "camera", "start": 1.0, "end": 2.0,
     "transform": {"position": [200,-600,120]}, "camera": {"fov": 60}}
  ],
  "space_events": [
    {"object": "satellite", "frame": 0, "space": "world"},
    {"object": "satellite", "frame": 1, "space": "local"},
    {"object": "satellite", "frame": 1.5, "space": "parent"}
  ],
  "camera_cuts": [
    {"frame": 0, "camera": "cam_a"},
    {"frame": 1.0, "camera": "cam_b"}
  ],
  "active": "hero"
}
```

- `parent` on an object composes its local transform with the parent's world transform;
  parent cycles and unknown parents fail compilation.
- `space_events` switch an object's controller space between `world`, `local`, `parent`
  and `ik` at ascending whole frames (seconds on the rational clock). `local`/`parent`/`ik`
  evaluate against the object's parent or active attachment; `world` keeps absolute keys.
- `camera_cuts` pin the active camera at a frame, overriding camera windows and static
  `camera` pin. Follow bindings use an actor bone's posed world matrix and optionally aim
  the camera at a bone-local target; `aim_dot` verifies alignment frame by frame.
- Prop `attach` segments and `handoff_report` measure continuity across actor switches.

## CLI

For an editable copy with resolved object transforms, bone poses and camera
targets, use [constraint baking](scene-constraints.md#bake-an-editable-take).
Object keys may append positive XYZ scale to position and Euler rotation.
Camera `target_keys` are linear world-space `[seconds,x,y,z]` samples and
exclude a live `follow` binding. Range reports retain the `camera` ID and
include the full `camera_binding` for numeric comparison.

```text
vbuilder-cli timeline scene FILE.timeline.json [--rig FILE.binding.json] [--frame N]
  [--from A --to B --step N] [--camera ID] [--space OBJECT=SPACE@FRAME]
  [--cut FRAME=CAMERA] [--tolerance M] [--json]
vbuilder-cli studio scene-timeline FILE.timeline.json [same options]
```

For scenes without `projects`, `--rig` may be repeated for multi-rig actor indices. Both scene and constraint
evaluation read the skeleton and retarget height from full project bindings or
skeleton-only bindings. All rigs must share the same author unit. These commands
have no rest meshes to validate skins or resolve mesh-dependent shape tracks.
`--space` and `--cut` apply
in-memory overrides for trials without modifying the source file. Output schemas are
`vbuilder.scene-frame/1`, `vbuilder.scene-timeline/1` and `vbuilder.scene-camera/1`,
carrying per-object space/transform, camera cut and follow aim error, space switch frames,
camera cut frames, worst handoff jump and a deterministic frame checksum.

## Shot viewport

In Motion, open a linked scene and enable **View → Shot camera** (on by default). The desktop follows the active cut, pin or camera window. Disable it to orbit freely. The free camera stays intact while the shot plays. Quad view, solo and rig editing retain their own projections.

`agent viewport examples/noon.patrol.timeline.json --shot-camera --frame 120 --actor keeper --device gpu --dry-run --json` uses the same frame and optics. The shot uses vertical `fov` in degrees, the frame aspect ratio, camera position and forward direction, world Z up and explicit `roll` in degrees around forward. Distances `near` and `far` are in scene units. The view excludes the editor grid and synthetic ground shadow.

Triangles are clipped against the six camera planes before perspective division, retaining source part IDs and interpolated corner colours. `viewport_gpu.shot_camera` carries the active binding. `frustum.culled` counts fully rejected triangles, `clipped` counts surviving triangles that crossed a plane, and `emitted` counts triangles after splitting. These counts precede pixel coverage tests. An unsupported precision range causes an Agent error and a reported free-view fallback on desktop.

## Linked projects

Place the timeline beside the bound projects or above them in the directory tree.

```json
{
  "schema":"vbuilder.timeline/1", "name":"duo", "fps":24, "duration":1,
  "projects":["hero.vproject","robots/helper.vproject"],
  "objects":[{"id":"hero","kind":"actor"},{"id":"helper","kind":"actor","rig":1}]
}
```

Each actor selects a zero-based project index with `rig` (default 0). Reuse the same index for multiple instances. Supply 1–64 distinct relative project paths without parent traversal. Each project must have a saved model and matching binding in the same units as its peers. The editor estimates 1 GiB for the combined source geometry and weights and 512 MiB for visible poses and prop batches. An actor reuses its source asset but owns its pose. A budget error identifies the project, actor or prop and lists the estimated and permitted bytes. Decoder scratch space and GPU buffers are additional.

Omit explicit rig arguments. Open a listed project first in Motion. The desktop selects its active or first matching actor. Picking another actor loads its project at the same frame, including its equipment events. Save local edits first. Changes to a referenced project on disk require a reload. Save scene copies and constraint bakes beside the original so relative paths resolve identically.

## Project takes

An actor can play the animation saved in its bound project. Set `"project_take":{}` to reuse tracks, strips, IK, shapes and clip metadata with the same frame rate, final frame and loop flag. Use the scene for markers. Keep inline animation off that actor. The source must be a single take.

The [compass shot](../examples/characters/astrolabe.shot.timeline.json) maps 24 fps onto 30 fps. Each pair is a scene frame and a source frame.

```json
{"id":"compass","kind":"actor","project_take":{"map":[[0,0],[15,24],[60,72],[75,24],[90,0]]}}
```

Scene frames increase from zero through the last frame. Source frames may be fractional, repeat to hold a pose, or decrease to reverse motion. The map interpolates linearly between pairs and samples solved local keys and shape weights. Looping shots must return to the first sample or span a complete source loop. A mapped take drops clip metadata and rejects projects with equipment events or cloth bakes. Use matching clocks for those. The composition allows up to 1,048,576 mapped channel samples and 256 MiB of expanded JSON.

In Motion select an animated project actor and open **References → Project take**. Edit the JSON, scrub, undo or redo, then **Save refs** to retain a local override. **Make local** or CLI `--flatten` detaches the motion from its take and keeps the project link for the model and binding. Inspect the take in `references` from `timeline scene compose`. Copy its `revision_sha256` inside `project_take` to reject a changed project on reload.

## Actor routes

Place a [stamped level](game-assets.md#levels-in-a-shot) in the scene as a prop. In Motion choose **References → Level route** on the actor. The editor suggests a connected pair of cells. Edit the level object ID and the list of `[x,y,story]` waypoints. Enter `false` to disable a route. Use **Undo**, **Redo** and **Save refs** to retain the live route. **Make local** writes an editable `vb_level_route` additive root track.

```json
{"id":"pilot","kind":"actor","project_take":{},
 "level_route":{"level":"tower","cells":[[0,-1,0],[0,2,1],[1,2,1]],"turn_frames":4}}
```

Choose 2–32 cells from the prop's `level.walk.nodes`. Each leg uses a shortest traversable route on the [walk graph](game-assets.md#walk-paths). Missing cells, disconnected legs and repeated adjacent cells fail. Check each record in `references` for distance in metres, traversed links, stair flights and world-space ground waypoints in scene units. The level instance must remain stationary and unparented with uniform scale and only Z rotation. Use at most 16 routed actors.

The route places the first joint over the path, replacing horizontal displacement while retaining the source pose and vertical bob. Use a single-root, unparented actor. Bake live IK before routing. The default facing is +Y with four frames to turn after a corner. Add `yaw` in degrees to correct a model's facing. Use `turn_frames:0` for instant turns. Optional `start` and `end` frames default to the actor window. Outside that interval the route holds its endpoints. Loop routes must return to the first cell over the entire shot.

The sampler allocates time by distance and keeps exact samples at corners and stair approaches. Stair elevation follows the flight slope. Without a gait the lower body keeps the source pose. Moving obstacles require separate checks. Check carried props and camera motion with [Agent scene inspection](agent.md#inspect-a-shot).

### Foot contacts

Add a `gait` object to a non-looping route. The names refer to ankle joints, each with a knee parent and hip grandparent on separate branches below the root.

```json
{"level":"tower","cells":[[0,-1,0],[0,2,1]],
 "gait":{"feet":["left_foot","right_foot"],"step_m":0.38,"lift_m":0.08,"max_drop_m":0.32}}
```

The first foot starts planted. Flat runs use a maximum nominal step length (default 0.42 m, range 0.05–2 m). Stairs use each physical tread centre, including descending flights. Swing height defaults to 0.08 m (0.005–0.75 m). The ankle offset above ground comes from each bind Z or a shared `ankle_m` (0–1 m). Set `yaw` for the rig's forward axis. Foot orientation stays level with the route heading during stance.

**Prev contact** and **Next contact** in References move to contact boundaries. The panel shows the stance foot, inclusive frame range and one-based tread number. The reference receipt uses zero-based `tread`, counted from the bottom. `ankle` is the world target in scene units. `yaw` is in degrees. At a change of support both ankles are pinned.

The bake adds a vertical pelvis correction and six editable leg tracks. It aborts on unreachable targets, excess pelvis drop (`max_drop_m` defaults to 0.32 m, allowed 0–1 m), or position or orientation errors above 0.00001 m or 0.00001 per rotation matrix component. Each swing requires at least two frames. Use up to 512 contact windows, 3,600 frames and 262,144 joint samples. For a stair swing with `sole_m` and a height change, allow at least four frames.

### Shoe clearance

Measure the longest forward or backward reach from the ankle to the shoe edge in metres. Double that value for `sole_m`, a centred length along the stairs. Noon's sole spans −121 to +121 mm, so use `"sole_m":0.242`. The value must be positive, at most 2 m and shorter than a scaled tread. The planner pads the approaches, raises the shoe before advancing on ascent and reverses the transfer on descent.

`sole_samples` counts baked ankle checks against the active flight during each stair contact and its adjacent swings. `min_sole_gap_m` measures the smallest vertical gap to the highest tread under the interval, with the ankle height subtracted. Gaps below −0.00001 m stop the bake. This samples contact planes at frame times. Test actual boot triangles, interpolation between frames, lateral obstacles and decorative trim separately.

## Rigid props

Open a linked scene in Motion and choose **Constraints → Rigid bodies**. **Next prop** cycles through eligible objects. Hold Shift to cycle backwards. Choose **Static**, **Kinematic** or **Dynamic** to add a collider. The initial box uses the asset's local bounds converted to scene units. A transform-only prop starts with a 10 cm cube. Click the shape to switch to a sphere. Use **Edit collider** for exact dimensions, friction or velocity. **Release here** uses the current frame.

Change the simulation rate or device in **Rigid settings**. **Undo** and **Redo** affect the plan. **Save rigid** writes a new `.rigid.json`. In **Preview**, scrub the solved shot and check the compute backend and contact counts. **Bake rigid** saves that preview as an editable timeline beside the source. **Back** returns to editing. Save or discard outstanding plan changes before leaving the panel. To combine constraints with rigid motion, first bake and open the constrained shot.

The [star drop](../examples/characters/star-drop.timeline.json) carries a pearl on the lid, releases it at frame 12 and lets it bounce and roll across the table. Copy the linked files together when working in a separate directory. Use new filenames beside the shot for all outputs.

```powershell
$shot = "examples/characters/star-drop.timeline.json"
$plan = "examples/characters/star-drop.rigid.json"
$probe = & $cli agent scene $shot --plan $plan --range 0,72 --step 6 --json | ConvertFrom-Json
if (!$probe.ok) { throw $probe.error }
$take = "examples/characters/drop-baked.timeline.json"
$bake = & $cli timeline scene rigid $shot --plan $plan --expect-source $probe.revision_sha256 --expect-plan $probe.result.plan_sha256 -o $take --json | ConvertFrom-Json
if (!$bake.ok -or $bake.baked_sha256 -ne $probe.result.rigid.baked_sha256) { throw "Check the solve" }
& $cli timeline scene export $take -o examples/characters/drop.cast.json --json
```

Use a [`vbuilder.rigid/1` plan](../examples/characters/star-drop.rigid.json) for a non-looping linked scene. List 1–128 unique full-length prop IDs in `bodies`. Each entry needs `object`, `mode` and `shape`. For a `box`, provide XYZ full `size`. For a `sphere`, provide `radius` and use uniform scale. Optional local `center` is the collider centre of mass. Dimensions and centre use scene units before prop scale. The minimum scaled half extent is 0.5 mm. Use constant scale, no arrays or dynamic collider ancestors.

| Mode | Behaviour |
|---|---|
| `static` | Fixed floor, wall or obstacle. Animated transforms fail validation. |
| `kinematic` | A moving platform or socket-driven tool transfers motion at contact. |
| `dynamic` | Keep authored motion through `release` (default frame zero), then simulate. A positive release inherits point and angular velocities unless `inherit_velocity` is false. Add world-space `velocity_m_s` and `spin_deg_s` vectors. Mass defaults to 1 kg (0.001–100000). |

All bodies accept `friction` (0–4, default 0.6) and `bounce` (0–1, default zero). Gravity defaults to `gravity_m_s2:[0,0,-9.80665]`. Set `hz` to 60–960 (default 180, rounded up to whole substeps per frame) and `iterations` to 1–64 (default 16). Increase the rate for small or fast objects. Fast linear motion uses swept collision detection. Rotation is sampled at substep boundaries and excessive angular travel still fails validation. Dynamic bodies use oriented boxes, spheres or closed convex meshes. Rolling resistance is unavailable.

### Joint motors

In **Rigid settings** add a `joints` array after setting up the two colliders, or load the [twin suns plan](../examples/noon.gate.rigid.json) in [Noon's gate shot](../examples/noon.gate.timeline.json). Scrub frames 0, 36 and 72 to see the doors open to 87° and return. The desktop shows joint count and the worst anchor error in micrometres.

```powershell
$shot = "examples/noon.gate.timeline.json"
$plan = "examples/noon.gate.rigid.json"
vbuilder-cli agent scene $shot --plan $plan --range 0,72 --step 6 --json
vbuilder-cli timeline scene rigid $shot --plan $plan --json
```

Each joint needs distinct box or sphere IDs `a` and `b` and a world XYZ `pivot` in scene units at frame zero. Include at least one dynamic body. Delayed release and repeated pairs are rejected. Connected partners skip mutual contact and still collide with other bodies. The solver accepts up to 128 joints and four million joint iterations per shot.

- `"type":"ball"` keeps the pivot together while allowing free rotation.
- `"type":"hinge"` also needs a nonzero world `axis`. Positive rotation moves B relative to A by the right-hand rule. Optional `limits_deg:[lo,hi]` constrain travel from the initial pose. Use increasing bounds in ±3600° containing zero.
- For a powered hinge add `"motor":{"torque_nm":48,"keys":[[0,0],[0.25,118],[1,0]]}`. Supply 1–256 increasing [seconds, degrees per second] pairs starting at zero. Speed interpolates linearly and holds at the end. Zero speed brakes within the torque cap (positive, up to 1,000,000 N·m). Omit the motor to let the hinge swing freely.

`stats.joints` lists each pair and its peak `max_anchor_error_m`. Hinges report final, minimum and maximum angles, peak axis tilt and limit overshoot in degrees, peak motor torque in N·m and substeps applying torque or reaching stops. Anchor gaps above 5 mm or tilt or travel errors above 0.02 radians abort the bake. Increase the rate or iterations and recheck. Export the baked timeline to deliver sampled motion. Engine runtime constraints are outside the cast format.

`device:auto` prefers GPU broad phase. `gpu` requires compute dispatch and `cpu` selects CPU BVH. Check `stats.broadphase`, `gpu_dispatches`, `cpu_rows` and `fallback_reason`. Metal or D3D11 compute screens potential contacts. CPU doubles resolve clipped contact faces, edge contacts, restitution, friction and split penetration impulses. `max_overlap_m` is measured before correction. GPU screening is independent of the desktop display backend.

The bake flattens scene references, replaces dynamic attachments and parent spaces with world-space position, rotation and scale keys and reopens every key for verification. Actor motion, shared prop assets, attributes and camera tracks remain available. Keep the source and plan for re-simulation.

### Level colliders

For thrown equipment, choose **Mesh**, then **Dynamic** or **Release here**. The plan uses `"shape":"mesh","mode":"dynamic"` with the same mass, release, velocity and spin settings as a box. Use one closed, outward-facing convex shell with 4–128 triangles and constant scale. The solver integrates the centre of mass and inertia tensor from the scaled mesh. It bakes the transform back at the original pivot. An open or concave dynamic asset fails the bake. A static or kinematic level can still have holes and concave surfaces.

Select a stationary linked prop and click **Mesh** to collide with its triangles, including openings and slopes. The equivalent entry is `{"object":"bridge","shape":"mesh","mode":"static"}`. All parts participate. For a lift or swinging door, choose **Mesh** then **Kinematic** (`"mode":"kinematic"`). Animate the pivot position and rotation, keeping scale fixed. A distant hinge increases tip speed and may require a higher solver rate. Mesh bodies cannot be joint endpoints. Use outward-facing surfaces and start the moving body outside the solid. Surface contacts are one-sided. For fast linear motion, the solver checks relative paths against finite triangles, resolves the earliest impact and tests the remaining travel again. `stats.continuous_impacts` counts these events. The limit is 16 per substep. Increase `hz` for rapid rotation or repeated bounces. The solver rejects more than 200,000 faces or 400,000 vertices per collider, 400,000 faces across the shot, or an overloaded contact query. Use simpler geometry when that happens.

Select a stamped set in the rigid panel and click **Level boxes**. The equivalent plan entry is `{"object":"bridge","shape":"level","mode":"static"}`. This uses every verified [level collision box](game-assets.md#levels-in-a-shot) for the selected instance. The instance can be rotated, translated and scaled non-uniformly, but must remain stationary. Untracked meshes have no generated contacts.

For a large set, add a non-empty `parts` array of unique exact part names from the level's `collision_boxes`. Omitted boxes cannot block objects. Invalid names fail the entire solve. The limit is 256 expanded colliders including dynamic bodies, with a budget of one million body substeps. Check `levels` in the rigid report for the source batch hashes and number of active boxes per set.

## Shared prop assets

Add `props` alongside `projects`. Each of the 1–64 paths points to a distinct static, closed `.vbuilder` script or [`.level.json` link](game-assets.md#levels-in-a-shot) relative to the timeline. The same zero-based `asset` can appear on several prop objects. Leave out `asset` for a transform-only prop. The source mesh may use a different author unit. Placement, offsets and camera tracks always use the actors' common unit.

```json
{
  "schema":"vbuilder.timeline/1","name":"exchange","fps":24,"duration":1,
  "projects":["hero.vproject"],"props":["key.vbuilder"],
  "objects":[
    {"id":"hero","kind":"actor"},
    {"id":"key","kind":"prop","asset":0,
     "attach":[{"actor":"hero","bone":"left_hand","start":0,"end":1,"inherit_rotation":true}]},
    {"id":"spare","kind":"prop","asset":0,"transform":{"position":[200,0,0]}}
  ]
}
```

For a handoff give the same prop consecutive, non-overlapping attachment windows. Positions follow the bone in both modes. Set `inherit_rotation:true` to compose bone, socket and object rotations in order. The default keeps the existing world-axis rotation convention. Use **Motion** to preview the actual geometry. Picking a prop leaves actor editing focused on the current character. GPU and CPU rigid vertex counts appear separately in `viewport_gpu.prop_gpu_vertices` and `prop_cpu_vertices`. Check `prop_reason` if the GPU cannot run.

Each prop source exports once. An entry in the manifest's `props` lists its GLB, source and file checksums, source unit, corner count and peak position and UV errors. The GLB mesh is in metres. Apply the sampled transform after converting translation from scene units and conjugating rotation and scale into the glTF coordinate basis. `streams` counts all GLBs and `actor_streams` isolates animated ones when props are present.

## Animated prop arrays

In **Motion → Constraints → Prop array**, choose a linked prop. Add a distribution node, then add or edit modifiers as JSON. Scrub the scene, reorder modifiers, undo or redo, and save a fresh timeline beside the original. Reopen that copy to export it. The editor protects unsaved changes when leaving the panel. The CLI samples the same graph with `timeline scene`.

An example prop object for a row of rising lamps follows. The moving sphere reaches the second lamp after 0.5 seconds.

```json
{"id":"lamps","kind":"prop","asset":0,"transform":{"position":[-50,0,0]},
 "array":[
   {"type":"grid","count":6,"step":[20,0,0]},
   {"type":"falloff","center":[0,0,0],"radius":20,"velocity":[40,0,0]},
   {"type":"translate","vector":[0,0,20]}
 ]}
```

1. Start with `grid` and a step vector. Set `columns` and `row_step` for multiple rows. Alternatively use `{"type":"radial","count":8,"radius":30,"orient":true}` in the XY plane. Angles `start` and `arc` are degrees. A full turn omits the repeated endpoint. Partial arcs include both ends.
2. Each of up to 32 modifiers accepts optional linear `keys` as increasing `[seconds,weight]` pairs in [0,1] with endpoint holds. A `falloff` sets a smooth mask on following nodes using the current local position. Its `center` moves by optional `velocity` per second. The mask is full inside `inner` (default 0) and zero at `radius`. The next falloff replaces it.
3. `translate` adds XYZ, `rotate` adds local XYZ degrees and `scale` multiplies by positive factors, each using a three-component `vector`. `jitter` uses a positive integer `seed` and per-axis amplitudes in `vector`. `wave` uses amplitudes in `vector`, frequency `hz` (1), phase `phase` (0°) and `phase_step` between instances (30°). Changes in node order can change which instances enter a falloff.
4. One object carries 1–512 instances. A scene allows 4096 instances and a range request allows 65536 instance samples. Read `frames[].objects[].instances` in a scene range, `result.playback.frames[].objects[].instances` in Agent and `samples[].objects[].instances` in the cast. Each contains one **column-major world matrix** per instance, in stable distribution order. Translation is at indices 12–14 in Z-up scene units. The matrix includes the parent prop transform. For GLB, scale translation by `unit_scale` and change the basis using `(x,z,-y)`. Draw only the instances when this array is present.
5. Constraints drive the array's parent prop. Baking retains the procedural nodes. Each member shares its source mesh and visibility interval. Independent collision rigid bodies are outside this graph.

### Field-driven props

[Star Orbit](../examples/characters/star-orbit.timeline.json) uses one pearl mesh for twelve clock marks. Its `field` modifier maps `channels: {"height":"amplitude"}` from a [graph parameter](agent.md#geometry-fields) to the prop's keyed scalar attribute. At frame 36 the fourth pearl is at Z = 12 mm and its opposite at 60 mm. Reopen a saved scene and compare the same matrix entries in the cast.

Set `target` to `translate` (default, local distances) or `rotate` (local XYZ degrees). Field inputs use the position after preceding modifiers, a local +Z normal and the instance index. The output is weighted by the preceding falloff and optional keys. Each parameter takes either a constant `drivers` override or a `channels` link. Links broadcast the current value across XYZ and hold it fixed during any simulation replay for that sample. Use graph time for changes within a replay.

The scene permits 1M field node evaluations per frame and a range permits 64M, conservatively estimated at the last time. CPU evaluation produces shared double-precision matrices. The viewport can apply these transforms to vertices on GPU.

## Cast export

Save the scene, or reopen a constraint bake. In Motion, choose **Export cast** and supply a new manifest path. The equivalent headless request is

```powershell
vbuilder-cli timeline scene export duo.timeline.json -o build/duo.cast.json --json
```

Read `vbuilder.cast-delivery/1` as follows.

1. Advance the scene clock at `fps_num/fps_den`. The last sample is frame `frames`. For each actor, choose the single segment whose inclusive `from` and `to` cover the current frame. Hide the actor outside its window.
2. Resolve `glb` beside the manifest and verify `sha256`. Load the default scene and play `animation` at **absolute scene time**. Socket changes and outfit visibility can create additional files. The pose already includes root motion. Applying the actor sample as an additional translation would move the actor twice.
3. Read camera bindings, lights and prop transforms from `samples` in Z-up author units. Convert positions to glTF metres with `(x,z,-y) * unit_scale`. For props with `asset`, resolve the matching [shared geometry](#shared-prop-assets) in `props`.
4. Check `losses` for material limitations. Every actor GLB undergoes skin, attribute and pose readback on every frame with a position tolerance of 0.00001 m. The exporter checks the project revisions and file digests before publishing the manifest. Use a new stem for each export.

One shot can contain up to 65,536 object-frame combinations and 512 GLB streams. Equipment keys use the scene frame numbers and must fit the shot.

Enable **Paint slots** before **Export cast** or add `--paint-size 256` on the CLI. Each segment with assigned actor slots receives a [verified atlas](agent.md#painted-delivery) per painted part at the selected size (32–1024, up to 4 Mi texels per segment). Inspect `painted_parts` on each segment. A socket switch can change the GLB digest while preserving the image digests. Static props and actors without slots keep their normal export path. Disable **Paint slots** or omit the option to skip this bake.

For automation, use [agent export-cast](agent.md#inspect-a-shot) with the reviewed scene revision. Compare `revision_sha256` in the manifest to that review. The root file's `source_sha256` alone cannot detect a changed actor or prop.

### Receiving a cast

Keep the `output_sha256` from the sender's Agent receipt or `manifest_sha256` from the timeline export response. Copy the manifest and GLBs together without renaming them. Run the following in the receiving directory with the original digest.

```powershell
& $cli agent verify-cast patrol.cast.json --manifest-sha256 $receipt.output_sha256 --json
```

This checks the manifest bytes (up to 64 MiB), consecutive frame numbers, camera cuts, actor windows, equipment coverage, prop indices and stream totals. Every sibling GLB must have a matching filename, glTF 2 header, declared length and SHA-256. No source projects are required. This check establishes transfer integrity. Engine import and playback need their own tests.

### Camera GLB

When any sample has an active camera, **Export cast** writes `STEM-cameras.glb` and adds `camera_stream` to the manifest. It counts towards `streams`. `actor_streams` counts only the actor segments. Shots with no active camera emit no camera file.

1. Verify `camera_stream.sha256` and load `glb` relative to the manifest. Play animation `shot` at absolute scene time. Each active camera ID has one node with a perspective camera, translation and normalized quaternion keys. Positions and clip distances are metres. Vertical field of view is in radians. Set the aspect ratio from the render target. The camera faces local −Z with local +Y up, following the [glTF camera convention](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#cameras).
2. Select `cuts[].node` for the inclusive interval `from..to`. Gaps leave the engine camera in control. Repeated IDs reuse their node. The intervals also appear in `asset.extras.camera_cuts`. Applications must handle camera selection themselves. Loading animation alone does not switch the active view.
3. The exporter reads back every active key, checking the clock, lens and forward and up axes. `keys_checked`, `max_position_error_m`, `max_axis_error` (vector length) and `max_time_error_s` report the differences. Maximum accepted position and axis errors are 0.00001 m and 0.000001. A collision with an existing camera file cancels publication and leaves the existing file intact.

## Desktop

Use **Open timeline** or `vbuilder --timeline FILE.timeline.json [--scene-rig FILE.binding.json]`
to open the active actor on the current model in Motion. If a
camera or prop is selected, Motion uses the first actor. Camera-only scenes play
over a rest pose. Without project links the desktop uses a single binding, preferring the explicit file,
then the project binding, then a 1.8 m humanoid. A full binding must match the
model's geometry and units. Use `--time` in seconds on the scene's rational clock.

The viewport follows camera cuts and bone targets as you scrub or edit keys.
Switching to a library clip or changing the take's duration or rate suspends
camera linkage. Single-clip GLB export contains the selected actor's motion.

## Editing one actor

**Next actor** cycles through actors at the
same frame. The actor ID appears above the take controls. The viewport shows all actors within their inclusive start and end frames. Each actor has its own pose and shape samples. Instances of a project share its model and equipment state. Pick a visible part to switch to its actor or use **Next actor** to reach an occluded actor. Save edits before switching. Bone editing, solo mode and the single-clip engine preview focus on the selected actor. **Save scene** writes a new scene and makes it the source
for the next edit. The original file stays untouched. A changed source scene or
binding blocks saving and switching. **Save copy** only saves the detached actor
take. Switching actors reloads the last saved scene, so use **Save scene** to
keep that motion in the scene before switching.

```powershell
vbuilder-cli timeline scene replace-take shot.timeline.json --actor hero --take reach.timeline.json -o revised.timeline.json --json
vbuilder-cli timeline scene revised.timeline.json --frame 6 --json
```

Use the actor ID, including `main` for implicit top-level tracks. Supply the same
`--rig` files in index order for both commands. The incoming single take replaces
tracks, strips, shapes and IK together. Omitted channels clear the previous ones.
Take metadata replaces actor metadata when supplied. Frame rate, duration and loop
flag must match. Omit markers in the CLI input or supply the same markers. The
scene keeps its markers, actor windows, active ID, camera cuts, space switches,
attachments and other actors. Vbuilder recompiles the scene before publishing a
new file and verifies the saved bytes.

## Scene references

A shot can instance another linked timeline more than once. For example, when
`actors/guard.timeline.json` defines an actor named `hero` with a root
translation of 12 at its second key, this document reverses that translation
for the second guard. Each source must declare its own relative project and
prop paths. The files must be below the containing scene directory.

```json
{
  "schema": "vbuilder.timeline/1", "name": "pair",
  "fps": [24000,1001], "duration": 1.001, "active": "red_hero",
  "references": [
    {"id":"red","file":"actors/guard.timeline.json"},
    {"id":"blue","file":"actors/guard.timeline.json","cameras":false,
     "overrides":[{"id":"hero","field":"tracks[0].keys[1][4]","expect":12,"value":-12}]}
  ]
}
```

Each instance prefixes object and marker names with its ID and an underscore.
Parent, follow, socket, space event and cut references follow the same mapping.
`enabled:false` skips a file. `cameras:false` omits its cameras and cuts.
Use one pinned camera or distinct cut times. Multiple objects may change space
at the same frame. A child in parent space uses the parent rotation and scale
for its position. For an actor parent, enable `follow_root_rotation:true`
on the child to turn with the root. The default follows its position only. Rotations compose as matrices. This TRS convention omits shear.

Edits run from inner documents to outer documents in array order. A link's
`overrides` addresses child IDs. Top-level `overrides` addresses composed IDs.
Use existing JSON paths or replace a whole editable field. Allowed roots are
`start end strips tracks shapes ik metadata transform array camera light attributes attach parent follow_root_rotation`.
Object references inside replacement values use final scene IDs. An optional
`expect` tests the current value before replacement. Conflicts, cycles,
duplicate IDs, mismatched rates, frame counts or loop modes fail composition.
Limits include 12 nesting levels, 128 visited scenes including the root,
128 objects, 256 edits per list and 256 MiB of expanded source text.

Open a listed actor project and the shot, then choose **Motion → References**.
Toggle loading and cameras, or paste a JSON object into **Edit refs** to replace
the root references or overrides array. Scrub the preview and undo or redo.
**Save refs** preserves links. **Make local**, actor take replacement and constraint
bakes produce flat timelines that still use the project and prop files.
Save beside the source with a new name. **Reload refs** rereads the shot and
its dependencies. A stale input blocks export.

`timeline scene compose SHOT.timeline.json --json` validates and reports the
resolved object IDs, project and prop tables and reference records with file
hashes. Supply `--overrides FILE.json` for the same edits as the desktop.
Add `-o NEW.timeline.json` to save the linked source or add `--flatten` to
save its resolved contents. The cast manifest records the source digest,
composition digest and references for a linked shot.
