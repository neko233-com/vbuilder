# Character rigs, animation library and retargeting

Desktop: `vbuilder --anim run --time 0.33 --bones`. Space plays; B toggles the skeleton.
Select a joint track with the arrows to see its rotation and scrub the time ruler.
**Bake GLB** validates every skinned primitive. [BlackEngine integration check](game-assets.md#native-blackengine-handoff-check).

vbuilder can take any `.vbuilder` scene and turn it into a **skinned, animated glTF 2.0 character**
without leaving the CLI: rigs are generated procedurally, the animation library ships built in,
clips are retargeted between rigs, and the exporter writes real `JOINTS_0` / `WEIGHTS_0` /
`inverseBindMatrices` / animation samplers. Everything here is pure Wang — no cgo, no external
DCC tool, no Python.

```powershell
$vb = "./build/bin/vbuilder-cli"

& $vb anim names                                  # 128 built-in clips plus installed motion packs
& $vb anim spec                                   # naming spec + per-clip description (see below)
& $vb rig info --rig humanoid --json              # 21 bones, parents and head positions
& $vb anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o build/hero.glb --scene
& $vb anim pose examples/hero_champion.vbuilder --anim attack --time 0.44 --view iso --render build/attack.png
& $vb anim retarget --anim walk,attack,death --from humanoid --to animal_humanoid --json
```

## Compose a performance

Open a bound project and use the Animation workspace's Motion panel. Choose **动作合成** in the Chinese UI, search the actor's clips, then choose **接续动作** to append a section or **叠加动作** to layer a gesture. Under **时序** and **混合**, adjust the span, speed, fades and mask. Set the lower layer to `body` and a blink or smile to `face` to keep locomotion running. Check the overlap with **预览合成**. Save a `.performance.json` to keep the layers editable. Use **转为可编辑动作** for an editable take with sampled keys. Layer undo and redo are separate from edits to that take.

Drag a colored bar to move a layer. Drag either end to change its first or last destination frame. The source range stays intact. The diagonal edges show fades. Blue bars affect the body or the whole rig, purple bars affect the face and teal bars use other masks. Scroll over the rows to select another layer. Drag the ruler to preview a specific frame. Press Esc during a drag to cancel. Releasing the mouse commits a single undo step and refreshes the pose at the playhead. Use the timing controls for short bars or small windows.

For a complete example build [Wanxi](../examples/characters/wanxi/README.md) first. Use its output folder for `$out`. The [nine layers](../examples/characters/wanxi/patrol.performance.json) combine walking, running, jumping, landing, crouching and listening with three expression cues. The output covers 4.8 seconds at 30 fps.

```powershell
$vb = "./build/bin/vbuilder-cli"
$actor = "$out/patrol.vproject"
$mix = "$out/patrol.performance.json"
$take = "$out/harbour.timeline.json"
& ./build/bin/vbuilder $actor --performance $mix --time 2.5
& $vb anim compose $actor --list --json
& $vb anim compose $actor $mix --json
& $vb anim compose $actor $mix -o $take --json
& $vb timeline check $take --model $actor --json
& $vb timeline sample $take --model $actor --frame 17 --bone face_wink --json
& $vb timeline bake $take --model $actor -o "$out/harbour.glb" --json
```

A project's optional `.actions.json` sits next to its matching `.binding.json`. Project actions keep the character's original bone names and units. For another rig, first use the motion library mapping and retargeting tools. Changing the rest skeleton requires regenerating the local bank. The list operation reports each resolved action's origin. Composition checks the requested target, layer names, timing, masks, joint and shape tracks. Wang evaluates the layers on the CPU. The viewport can run skinning and rasterization on the GPU.

`--model HERO.vproject` applies the project's active model, binding and art review rules to the explicit take. This leaves its linked timeline intact. The exported curves can play independently of the recipe and motion library. Keep the source recipe and bank to revise the mix. [Layer reference](spec.md#project-actions-and-layered-performances)

### Transfer a project action

Build the Wanxi example first. Use the following recipe with the actual source path in place of `build/wanxi/patrol.vproject`. Paths resolve from the working directory. Save it as `build/step.json` and preview on a second bound character.

```json
{
  "schema":"vbuilder.performance/1",
  "name":"transferred_step",
  "fps":30,
  "frames":42,
  "sources":[{"id":"patrol","project":"build/wanxi/patrol.vproject","partial":true,"scale":"legs","contact":"feet"}],
  "layers":[
    {"source":"patrol","clip":"run","start":0,"end":30},
    {"source":"patrol","clip":"run","hold":0.3,"start":26,"end":42,"fadeIn":4}
  ]
}
```

```powershell
& $vb anim compose examples/characters/noon.vproject build/step.json --json
```

Inspect `sources[0].pairs` and `omitted`. The example allows missing accessory tracks because the destination has a smaller skeleton. For production, review missing tracks and specify intentional omissions in `skip`. Pin `project_revision` and `bank_sha256` from the preview on the source before baking. The reported `contacts` describe ankle support on the target's flat rest floor. Check slopes and obstacles separately in the game scene.

## Catalog and preview

The first 20 entries are the core set below. Another 108 procedural clips cover Travel
(8 gait families × forward/backward/left/right), Combat (16 right/left pairs), Social
(24 gestures) and Action (20 interactions). These include parameterized and mirrored
variants, not 128 distinct mocap sessions. Additional tracks come from
[JSON motion packs](spec.md#studio-data-contracts). In Motion, use Filter clips, click
a name to play and scrub the timeline. Under the vbuilder preset, PageUp/PageDown
change clips, B toggles bones, Space controls playback and left/right step poses.

```powershell
& $vb anim bake examples/characters/human_180.vbuilder --anim sprint_left -o build/sprint.bvh --json
& $vb anim bake examples/characters/human_180.vbuilder --anim walk,run -o build/cycles.gltf --json
```

BVH is single-clip, Y-up, centimeters, depth-first, near 30 fps. Split glTF and GLB include
skinned geometry. Keep the accompanying .bin listed in written next to the .gltf.

## 1. Animation naming spec (the default template)

Rules, enforced by the library and reported by `vbuilder-cli anim spec`:

1. **lowercase ASCII** — `attack`, never `Attack` or `ATTACK`.
2. **full words, underscore-separated** — `attack_heavy`, `turn_left`, `idle_combat`.
   No abbreviations: not `atk_h`, not `L_upArm`, not `hit1`.
3. **one verb or noun per concept**, no game-specific prefixes (`hero_`, `sw2_`) in the clip name;
   per-character variation belongs to the file name, not the clip name.
4. **loops are named after the state, one-shots after the action** — `walk` loops, `jump` does not.
5. **blast radius**: adding a clip never renames an existing one; `idle`, `walk`, `run`, `attack`,
   `onhit`, `death` are marked `[required]` and every consumer can rely on them.

| Clip | Category | Length | Playback | Required | Intent |
|---|---|---|---|---|---|
| `idle` | stance | 2.40 s | loop | yes | relaxed breathing loop, weapon lowered |
| `idle_combat` | stance | 2.00 s | loop | | weapon-ready loop, weight low, chest turned |
| `walk` | locomotion | 1.10 s | loop | yes | grounded walk cycle, opposite arm swing |
| `run` | locomotion | 0.66 s | loop | yes | run cycle, forward lean, big knee lift |
| `crouch` | stance | 1.20 s | loop | | low stance loop for stealth and cover |
| `jump` | locomotion | 0.90 s | once | | crouch, launch, airborne peak, descend |
| `land` | locomotion | 0.55 s | once | | impact absorb with deep knee bend |
| `turn_left` | locomotion | 0.70 s | once | | in-place 90° left turn, head leads |
| `turn_right` | locomotion | 0.70 s | once | | generated by the mirror utility |
| `attack` | combat | 0.85 s | once | yes | light weapon swing |
| `attack_heavy` | combat | 1.25 s | once | | overhead cleave, long windup |
| `cast` | combat | 1.00 s | once | | both arms up, chest arched back |
| `block` | stance | 1.10 s | loop | | guard loop, forearms crossed |
| `dodge_roll` | locomotion | 0.80 s | once | | forward tuck and roll, full hips pitch |
| `onhit` | combat | 0.45 s | once | yes | short recoil, head snap |
| `stun` | stance | 1.40 s | loop | | dazed loop, head lolls, knees soft |
| `death` | combat | 1.35 s | once | yes | collapse to the ground |
| `victory` | expression | 2.00 s | once | | weapon raised, hold at the end |
| `taunt` | expression | 1.60 s | once | | weapon flourish with head shake |
| `talk` | stance | 2.60 s | loop | | dialogue loop with left hand gestures |

Body-bone naming follows the same rule: `left_upper_arm`, `right_lower_leg`, `left_toe` — never
`L_upArm`. `vbuilder-cli rig info --json` is the machine-readable source of truth.

## 2. Rigs

| Rig | Bones | Extra bones | Use |
|---|---|---|---|
| `humanoid` | 21 | — | humans, armour, robots |
| `animal_humanoid` | 27 | `tail_01`, `tail_02`, `tail_03`, `left_ear`, `right_ear`, `jaw` | beastfolk, furries, dragons |

Proportions are driven by one number: `--height` (millimetres, default 1800). Hips at 0.50 h, chest
at 0.62 h, head at 0.74 h, shoulders at ±0.085 h, hips at ±0.055 h — so the same clips read
correctly on a 1.2 m dwarf and a 2.4 m giant, because root translation is rescaled by
`dst.height / 1800` during retargeting.

```
vbuilder-cli rig list
vbuilder-cli rig info --rig animal_humanoid --height 1700 --json
```

## 3. Binding (how parts become skin)

`bind_weights` runs on every `part` of the scene, with no extra markup required:

1. **Part → bone routing** by name keywords: `helmet`/`hair`/`visor` → head, `pauldron` → shoulder,
   `chest_plate`/`cape`/`torso` → chest, `skirt`/`belt`/`pelvis` → hips, `sword`/`blade` → right hand,
   `thigh` → upper leg, `greave`/`shin` → lower leg, `boot`/`toe` → foot, `tail_01..03`, `ear`, `jaw`
   for the animal rig. Left/right is decided by the part centroid's X sign.
2. **Chain restriction** — candidates are limited to the routed bone ±2 hops. Without this, a hand
   hanging beside the thigh steals thigh vertices and the leg smears into a spike when the arm moves.
3. **Side restriction** — limbs are only a few centimetres apart; a part whose centroid is off-centre
   may not take bones from the opposite side.
4. **Rigid parts** — weapons, shields, helmets, pauldrons, boots, hands and claws get 100 % weight on
   one bone, so a sword never bends.
5. Everything else blends the nearest two bones with a `1/d⁴` falloff, and the non-routed bone
   never gets more than 50 % weight, so cloth and skin follow smoothly but never detach.

## 4. Retargeting

`anim retarget` maps clips between rigs by bone name, rescales root translation by height, and
**derives** the bones the target has but the source lacks, as damped secondary motion (0.55× parent
amplitude, 0.06 s delay):

| Clip | `humanoid` tracks | `animal_humanoid` tracks | mapped | derived |
|---|---|---|---|---|
| `walk` | 8 | 12 | 8 | 4 (`tail_01..03`, `jaw`) |
| `attack` | 6 | 10 | 6 | 4 |
| `death` | 9 | 13 | 9 | 4 |

Ears are derived from `head`, the tail chain from `hips`, and the jaw from `head`, so a beastfolk
scout reuses the entire humanoid library for free — no separate authoring pass.

## 5. Human-animator utilities

Beyond the fixed library, `src/Anim.wang` exposes the primitives an animation tool needs:

| Function | What it does |
|---|---|
| `mirror(clip)` | reflects a clip across the YZ plane: swaps `left_*`/`right_*`, keeps `rx`, negates `ry`/`rz`/`tx`. `turn_right` is generated this way from `turn_left`. |
| `time_scale(clip, factor)` | retimes a clip while keeping normalised keys, e.g. `2.0` for a slow-motion death. |
| `blend(a, b, weight)` | cross-fades two clips on a shared 16-step timeline over the union of their bones — walk↔run, idle↔idle_combat. |
| `retarget(clip, rig)` | rig-to-rig mapping with derived secondary bones (see above). |
| `sample(clip, bone, seconds)` | linear key sampling with loop wrap-around; used by pose rendering and blending. |
| `pose_worlds` / `skin_part` | CPU linear-blend skinning of one frame, which is what `anim pose --render` shows. |

## 6. Export

`vbuilder-cli anim bake` writes a single `.glb` with:

- one node per `part`, each carrying `mesh` + `skin: 0`;
- a bone node hierarchy with local `translation`/`rotation` and `children`;
- `JOINTS_0` (u16×4) and `WEIGHTS_0` (f32×4) per vertex, normalised to 1.0;
- `skins[0]` with all joints, `skeleton`, and `inverseBindMatrices`;
- one `animation` per clip, sampled uniformly for built-ins (17 steps for loops, 13 for one-shots); custom bake tracks retain their knot times, rotation
  channels always, translation channels only when the track actually moves.

Units are handled once from the scene: `units("mm")` → 0.001, `cm` → 0.01, `m` → 1.0.
CLI height is in millimeters, converted to scene units before binding.

Archived 20-clip demo result (not the current full-library count):

```text
baked 20 clip(s) onto humanoid rig (21 bones), 14204 tris -> build/hero.glb
nodes 63  meshes 42  skins 1  animations 20  buffer 1741768 B
attributes POSITION NORMAL JOINTS_0 WEIGHTS_0
```

Structural check: `nodes 63 / meshes 42 / skins 1 / animations 20`, every accessor inside the
buffer bounds, `POSITION NORMAL JOINTS_0 WEIGHTS_0` present. Frame-level correctness is checked by
`anim pose --render` (CPU skinning through the same weight table) rather than by eye in a DCC tool.

## 7. Imported characters

The library is not bound to meshes built in vbuilder. `anim inject` retargets all 128 built-in clips onto any
skinned glTF/GLB skeleton (`mixamorig:Hips`, `forearm.L`, `thigh.R`, … are mapped to the canonical
names above), `anim check` validates the result and `anim preview` skins one frame through the
built-in rasterizer. Details, mapping table and limits: **[IMPORT.md](IMPORT.md)**.

```text
vbuilder-cli anim check hero.glb --require-core --json
vbuilder-cli anim inject hero.glb -o hero-rigged.glb --anim all --json
vbuilder-cli anim preview hero-rigged.glb --anim walk --time 0.3 --render walk.png
```

Editable GLB/glTF intake ([skin-import.md](skin-import.md)) also supports split
imports: `mesh_only` keeps only geometry, `skeleton_only`/`rig_only` keeps only
the skeleton binding, and `take_only` keeps the sampled take plus its reference
skeleton binding without mesh parts. Duplicate source animation names no longer
fail selection; they are exposed as distinct versioned clips (`walk`,
`walk_v2`, …) in `clip_versions`, and each version keeps the same binding.

External BVH motion can be imported into an editable `vbuilder.timeline/1`:

```powershell
& $vb anim import-bvh assets/hero_walk.bvh -o shots/hero_walk.timeline.json --fps 30 --scale 10 --json
```

The reader parses `HIERARCHY`/`ROOT`/`JOINT`/`End Site`/`OFFSET`/`CHANNELS` and
`MOTION` rows, maps joint names to canonical bones (`mixamorig:Hips` → `hips`,
`forearm.L` → `left_lower_arm`), and reports `mapping`/`unmapped` explicitly.
Frame count and fps are preserved from `Frames`/`Frame Time`; `--fps N` resamples
over the same duration when needed. `--scale F` converts BVH position units
into author units (default 1; use 0.01 for cm→m or 10 for cm→mm); rotations use
the BVH Y-up to author Z-up axis mapping `rx=X, ry=-Z, rz=Y`. Output is written
as a new file only (`E_EXISTS` on collision, read back for verification), and
malformed hierarchies, channels or motion rows fail with `E_INPUT`.

## 8. What this is not (and current capability corrections)

- The 128 built-in clips are procedural keyframes sampled by the exporters; the clip library itself does
  not bake IK or foot locking. IK is available on editable timelines and Agent edits instead: two-bone
  `ik` constraints in `vbuilder.timeline/1` plus baked chain IK, pose constraints, single-plane ground
  contact and spring secondary motion ([ik.md](ik.md), [pose-constraints.md](pose-constraints.md)).
  The [desktop rig workspace](studio.md) has interactive two-bone limb targets and poles. The desktop Graph Editor draws sampled fcurves on a zoomable canvas with key selection/drag, box select, interpolation switches and Bezier handle dragging; `CurveEdit` provides the shared curve/Bezier-handle, dope-sheet summary and onion-frame data kernel ([curve-edit.md](curve-edit.md)).
- No blend trees or root-motion extraction; engine-side state machines are expected to pick clips by
  name. Corrective morph targets are supported on editable projects through the Morph module
  ([morph.md](morph.md)), not generated by the built-in clip library.
- Skeletal FBX 7.4 ASCII export is supported by `anim bake -o out.fbx` and the matching ASCII subset can be decoded with `FbxSkel.import_scene` into `vbuilder.fbx.import/1` JSON ([fbx-skel.md](fbx-skel.md));
  editable skinned `.glb`/`.gltf` intake is documented in [skin-import.md](skin-import.md).
- The exporter samples animations uniformly, so a 20-clip bake of a 14 k-triangle character is ~1.8 MB;
  use the open library or engine-side compression for shipping assets.

## 9. Animation tools CLI: face, auto-key and time-remap

The standalone animation data modules are also available under `vbuilder-cli anim`:

| Command | Input | Output |
|---|---|---|
| `anim face-presets [--json]` | none | `FaceControllers` preset list and channel definitions (`vbuilder.face-presets/1`) |
| `anim lip-sync TIMING.json FACE.json BODY.json -o NEW.timeline.json` | [Viseme timetable and face binding](lipsync.md) | New timeline with additive bone keys, shape curves and markers |
| `anim face-eval BINDING.json VALUES.json [--json]` | `vbuilder.face-binding/1` + channel values | evaluated channels/bones/shapes (`vbuilder.face-eval/1`) |
| `anim autokey PREV.json NEXT.json --frame N [--forced JSON] [--tracks FILE] [--json]` | two state snapshots, optional forced selectors and base `vbuilder.autokey.tracks/1` | changed/forced keys plus merged tracks (`vbuilder.autokey/1`) |
| `anim remap CLIP.json CURVE.json [--apply] [--json]` | `vbuilder.timeline/1` + `vbuilder.time-remap/1` | default curve sample report; `--apply` remapped timeline on stdout (`vbuilder.remap/1`) |
| `anim import-bvh FILE.bvh -o NEW.timeline.json [--fps N] [--scale F] [--name NAME] [--json]` | BVH hierarchy + motion rows | new `vbuilder.timeline/1` file and `vbuilder.bvh-import/1` mapping report |

Successful `--json` reports carry `schema`, `ok:true`, `code:""` and `errors:[]`. Malformed input or invalid curves return `ok:false` with `E_INPUT`/`E_READ` and exit code 1; usage errors return `E_USAGE` and exit code 2, matching the rest of `anim`. Result fields follow the module APIs; details are in [face-controllers.md](face-controllers.md), [auto-key.md](auto-key.md) and [time-remap.md](time-remap.md).

```powershell
& $vb anim face-presets --json
& $vb anim face-eval build/binding.json build/values.json --json
& $vb anim autokey build/prev.json build/next.json --frame 12 --tracks build/tracks.json --json
& $vb anim remap build/clip.timeline.json build/curve.json --apply --json
```

## 10. Textured skinned + morph GLB delivery (VB-120 / P07)

`AgentBake` can embed a visible base-colour PNG from the project's whole-part `materialSlots` `images[base]` together with skin weights, morph targets and animation in the same readback GLB/glTF. The report lists `textures`, `texture_bytes`, `texture_decoded_bytes` and any `losses`; unsupported channels (normal/roughness/emission/mask/projection), partial or multiple slots, procedural paint/nodes and missing/invalid base PNGs are reported as losses instead of silently dropped. The exporter verifies the embedded PNG checksum against the source and still runs the packed player's weight/morph/pose checks. Honest limit: only one whole-part base-colour PNG per part is embedded; other material maps, procedural graphs and per-face material slots are not baked into the GLB. See [delivery.md](delivery.md) for details.


## 11. Curve editing, dope sheet, cleanup and world-space trajectories

`CurveEdit` and `TakeEdit` are now wired into the animation tool surface without changing the
canonical clip/timeline runtime:

- **Curve/dope sheet CLI** (`vbuilder-cli anim ...`, JSON in/out):
  `curve-sample`, `curve-edit` (returns `curve` and `undo` snapshot), `curve-reduce`,
  `curve-resample`, `curve-clean`, and `dope-sheet` (`vbuilder.dope-sheet/1` with
  `summary` + `panel`). `CurveEdit.graph_panel(curve, view)` is the reusable
  `vbuilder.graph-panel/1` contract with groups, channels, keys, tangent handles, box
  selection, collapse state and optional sampled curves; the Studio Graph Editor panel renders
  the same contract as a mouse-editable curve canvas (key drag, box select, step/linear/Bezier,
  tangent handles, add/delete, wheel zoom, undo/redo) alongside Dope Sheet, Take/NLA and Onion panels.
- **Box selection and group editing**: `box_select` picks keys across channels; a following
  `move`/`scale`/`copy`/`paste`/`set_interp`/`remove`/`snap`/`jitter` without a channel
  (or with `"*"`) operates on the whole selection; `group_collapse`/`group_expand` and
  `collapse_groups(curve, ids)` track collapsed groups. Every `edit_curve` call carries one
  unified `undo` snapshot.
- **Cleanup and pose error**: `jitter` (strength/threshold/iterations), `reduce` and
  `resample` protect `markers`, `events`, `contacts`, `protected/protect` lists and
  `protected/locked/contact/event` key flags; resampling preserves protected key rows.
  `curve_pose_deviation(a, b)` reports group Euclidean `max_pose_error`, and any operation
  can reject when `max_pose_error` would be exceeded.
- **World-space trajectory + onion data**: `anim curve-trajectory TIMELINE.json --bone hips,head
  --socket grip@left_hand:0,10,0 --frames "[0,5,10]" --onion-before 1 --onion-after 1
  --rig humanoid --height 1800 --json` samples selected bones/sockets in world space with
  `positions`, `velocities`, `speeds`, `key_positions` (track keys, mapped built-in clip keys
  and strip boundaries) and `onion` before/after/current frame positions. Curve inputs use
  the same command in `mode:"curve"` and include per-group velocity/speed/key positions.
  Output is data only: no image sequence is exported and onion overlays are consumed by a
  viewport (Studio overlay drawing remains separate).
- **Take/NLA strip editing**: `TakeEdit.strip_edit` adds `split`, `slice`, `crop`,
  `crossfade` (fadeIn/fadeOut frames) and `mute`/`solo`/`lock` while preserving strip flags,
  masks, weights and fades; `Take.panel_json()` exposes `vbuilder.take-panel/1` controls and
  state restores on reopen. See [timeline.md](timeline.md) for details.
- **Three-way acceptance**: `tests/curve_timeline_ui.test.wang` compares the desktop-like
  `StudioMotion.Transport` state, the CLI `anim curve-trajectory` frame sample, and GLB bake
  readback (`GlbPose`) at start, end, midpoint and loop seam, alongside curve/dope-sheet,
  cleanup and TakeEdit tests.

## 12. Cross-scale retargeting (VB-176 / N02)

`anim.retarget_scale(clip, source_rig, target_rig, options) -> RetargetResult` extends the
name-matching `retarget` pass for adult/chibi proportion changes. Options (all optional):
`align`, `compensate`, `lock_feet`, `lock_hands`, `fps` (bake rate, default 30), `contacts`
(rules `{limb:left_foot|right_foot|left_hand|right_hand, all|frames|range, target?:[x,y,z], weight?}`)
and `overrides` (`[{bone,rx,ry,rz,tx,ty,tz}]` local Euler/translation offsets applied after solving).

- **Reference pose alignment** (`align:true`): computes the shortest world swing from each shared
  bone's source bind direction (`tail-head`) to the target bind direction and applies it to that
  bone's local rotation keys, so rotated rest skeletons do not inherit the source rest orientation.
- **Chain-length compensation** (`compensate:true`): for each arm/leg chain, maps the source limb
  vector `(end-root)` onto the target chain length (`target_length/source_length`) and solves the
  analytic two-bone chain to that target on every baked frame. This is what adapts adult motion to
  a chibi skeleton whose limb proportions differ from the global height ratio; the report lists
  `source_length`, `target_length`, `scaled_source_length` and `ratio` per limb.
- **Hand/foot contact locking**: `contacts` rules pin selected frames/limbs to an explicit world
  `target` or to the proportion-scaled source endpoint (`weight` 0..1); `lock_feet`/`lock_hands`
  auto-lock frames where the source endpoint is within 1% of character height of its minimum
  height. Unreachable targets clamp to the chain's reachable distance and show up in the error
  report instead of silently stretching segments.
- **Error report** (`vbuilder.retarget-scale/1`): `hand_error`/`hand_rms`, `foot_error`/`foot_rms`
  over all baked frames, plus per-limb `contact_frames`, `contact_max_error`,
  `contact_rms_error`, global `max_contact_error`/`contact_rms`, `chains`, `overrides` state and
  embedded `metadata`. Overrides are applied last, so contact errors are measured on the final
  clip (an override that moves a locked limb is reported honestly, not hidden).
- CLI: `vbuilder-cli anim retarget-scale --anim walk --from-height 1800 --to-height 1000 [--from humanoid --to humanoid --options JSON_OR_FILE --json]`.
- Limit: the solver changes local FK rotations for two-bone limb chains; it does not move the root
  to make physically impossible contacts reachable, and it is not a constraint stack for fingers,
  twist bones or arbitrary prop sockets.

## 13. Motion asset metadata, dedup and single-clip metadata (VB-177)

`anim.Clip` now carries authoring metadata: `source`, `version`, `tags`, `target` (target
skeleton label such as `humanoid` or `chibi:1000`), `loop_point` (seconds), `root_motion`
(`none|in_place|horizontal|full`), `procedural` and optional exact `fps_num/fps_den`. Built-in
clips are decorated as `source:"vbuilder:builtin"`, `version:"1"`, `procedural:true` with
category tags and `loop_point=duration` for loops; installed pack clips use `pack:motion`.

- `anim.metadata(clip)` returns `vbuilder.motion-meta/1` (source/version/tags/target_skeleton/
  duration/loop/loop_point/root_motion/procedural/fps/tracks/fingerprint/dedup_key).
- `clip.set_metadata(row)` validates and mutates source, version, tags, target skeleton
  (`target`/`skeleton`/`target_skeleton`), `loop_point`, `root_motion` and `procedural`; unknown
  fields, duplicate/invalid tags and out-of-clip loop points fail without partial writes.
- `anim.fingerprint(clip)` hashes canonical track/shape content independent of clip name and
  metadata; `anim.dedup_key(clip)` prefixes `procedural:` or `action:` plus target skeleton.
  `anim.dedup(clips)` returns `vbuilder.motion-dedup/1` with unique/duplicate counts and
  separate `procedural_groups` / `independent_actions` so generated variants are not silently
  collapsed into hand-authored actions.
- `anim.preview_meta(clip, start, end)` returns `vbuilder.motion-preview/1` for a single trimmed
  preview range; `anim.bake_meta(clip, num, den)` returns `vbuilder.motion-bake/1` with exact
  rational frame/sample counts, loop frame and metadata for a single selected clip bake.
- CLI: `vbuilder-cli anim motion-meta [--clip NAME[,NAME] | --all] [--dedup] [--preview START,END]
  [--bake-fps N|N/D] [--json]`; `anim names` clip rows include source/version/tags/target_skeleton/
  loop_point/root_motion/procedural.
- Verified by `tests/timeline_multiobject_retarget.test.wang` (metadata validation, dedup separation,
  preview/bake metadata and CLI JSON).
