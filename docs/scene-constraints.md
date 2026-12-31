# Multi-object runtime constraints and cross-camera frame comparison

`SceneConstraints` adds a deterministic runtime constraint graph on top of
`Timeline.MultiTake` (`vbuilder.timeline/1`) and a numeric comparison of
evaluated camera/frame reports across desktop and engine samples. It is pure
headless Wang and does not depend on the GUI.

## Desktop graph editor

Open a multi-object timeline in Motion, save any actor edits with **Save scene**,
then open **Constraints**. Add a copy, follow, aim, parent, limit or scalar connection. Rows
show source, operation and target in evaluation order. Click a row to inspect it
and use the wheel to move through longer graphs. **Up** and **Down** change
execution order. **Undo** and **Redo** also cover deletes and graph loads.

Click an object or bone to cycle through available choices. Shift-click cycles
backwards. Click **Source** or **Target** to type an exact `object` or
`object::bone`. Toggle position, rotation and scale axes individually.
Enter vectors as three numbers in brackets, for example `[0,-200,50]`.
Clear a property to restore its default. The editor shows conflicts and cycles
as you edit. An invalid draft cannot be saved, previewed or baked.

Use the frame slider or arrow keys to inspect the current solve. **Preview**
solves the full range and verifies a temporary in-memory timeline. Scrubbing
uses the solved camera and actor poses on the current binding. **Back** returns
to the graph. **Save graph** writes a new JSON sidecar for the CLI. **Bake scene**
creates a separate editable timeline. Reopen it in Motion to edit the keys or
export an actor. The source scene and binding must still match the open revision.
The graph and baked scene are independent files. Save the graph to retain its
editable links. The preview has the [same limits as baking](#bake-an-editable-take).

## Holding articulated equipment

Add a second actor for a rigged tool. Use its root joint as the target of a
**Parent** row and the holder’s hand as the source. In this example the
[compass](../examples/characters/astrolabe.vproject) uses millimetres. The
offset places the suspension bow at the hand joint when the case has no
local rotation. Set `"project_take":{}` on the equipment actor for the
same three-second, 24 fps clock or [map the source frames](scene-timeline.md#project-takes).
Use [Agent scene inspection](agent.md#inspect-a-shot) with `--actor compass --bone lid`
and the graph below to check how the lid follows the hand.

```json
{"schema":"vbuilder.scene-constraints/1","constraints":[
  {"id":"carry","type":"parent","source":"pilot","bone":"right_hand",
   "target":"compass","target_bone":"case","offset":[0,66,-2]}
]}
```

After each edit, descendant bones inherit the parent's rigid transform.
The solver preserves animated local motion through intermediate joints.
Earlier world-space edits pin only the channels they wrote. Later rows,
attached props and following cameras read the updated pose. A constraint
driving a parent from its own descendant or attached prop can introduce a
cycle. The editor rejects that dependency before preview.

For a handoff, set disjoint frame windows on two Parent rows. Check the
handoff frames before baking. The solver does not align the two hands
automatically. Bake the scene and export its cast to embed the solved
motion in each actor GLB.

## Scalar connections

Choose **Connect**. Set the source and target nodes, then enter one input and one
output channel. An object or bone exposes `tx ty tz rx ry rz sx sy sz`. Objects
also expose `attr.NAME`, and lights expose `intensity`. For example, key
`"attributes":{"grip":[[0,0],[1,1]]}` on the actor in the scene. The following
links animate a lever and a light from that control.

```json
{"schema":"vbuilder.scene-constraints/1","constraints":[
  {"id":"lever","type":"connect","source":"hero","input":"attr.grip","target":"handle","output":"rz","remap":[[0,0],[0.5,0.75],[1,1]],"gain":80},
  {"id":"lamp","type":"connect","source":"handle","input":"rz","target":"lamp","output":"intensity","gain":2,"bias":1}
]}
```

The optional `remap` is a piecewise linear curve with 2–256 strictly increasing
input values. Outside the curve the end values hold. Multiply the result by
`gain` (default 1), add `bias` (default 0) and blend numerically by `weight`.
The output must stay within ±1e9, or 0–1e6 for lights. A new named output starts
at zero. Read a keyed attribute or the output of an earlier row. An input typo
fails validation. Use an explicit transform channel to drive a joint.

Bake writes sampled object attributes and light intensity keys, then reads back
every sample. Cast delivery carries the values on each visible object in the
manifest. Engine scripts can use them for gameplay cues. Connections handle
scalar scene data only. Materials, renderer internals and arbitrary code are
outside this graph.

## Graph schema (`vbuilder.scene-constraints/1`)

```json
{
  "schema": "vbuilder.scene-constraints/1",
  "constraints": [
    {"id": "c1", "type": "copy_transform", "source": "anchor", "target": "relay",
     "weight": 1.0, "channels": ["tx", "ty", "tz"]},
    {"id": "c2", "type": "follow", "source": "relay", "target": "drone",
     "offset": [0, -200, 50], "aim": true, "weight": 1.0},
    {"id": "c3", "type": "aim", "source": "anchor", "target": "cam_a",
     "forward": [0, 1, 0], "up": [0, 0, 1], "weight": 1.0},
    {"id": "l1", "type": "limit", "target": "relay",
     "channels": ["rx"], "min": [-10, -10, -10], "max": [10, 10, 10]}
  ]
}
```

Top-level fields: `schema` (required), optional `name`, `constraints` (required
array of 1..256 objects). Every constraint declares a unique safe lowercase `id`,
a `type`, and a `target` object id. Optional `target_bone` addresses a bone on an
`actor` target; node keys are `object` for root transforms and `object::bone`
for posed actor bones. Sources use `source` plus optional `bone` (source bone);
`limit` has no source and treats optional `bone` as an alias for `target_bone`.

Vector fields must be numeric XYZ arrays. The follow aim flag is a boolean. Object and bone names are strings.

Common fields: `weight` (numeric 0..1, default 1), `from` and `to` (inclusive
whole frames within the timeline, default `0..frames`).

| Type | Extra fields | Written channels |
|---|---|---|
| `connect` | `input`, `output`, optional `gain`, `bias`, `remap` | one scalar output |
| `copy_transform` | `channels` (default all 9), `space` (`world` default / `local`), `offset` (source-local XYZ) | `channels` |
| `aim` | `offset` (source-local aim target offset), `forward` (default `[0,1,0]`), `up` (default `[0,0,1]`) | `rx, ry, rz` |
| `follow` | `offset` (source-local XYZ), `aim` (bool, default false), `forward`, `up` | `tx, ty, tz` plus `rx, ry, rz` when `aim` is true |
| `parent` | `channels` (default `tx,ty,tz,rx,ry,rz`), `offset` | `channels` |
| `limit` | `min`, `max` (XYZ vectors, `min <= max`), `channels` (default `rx,ry,rz`, at most one per axis) | clamps `channels` (role `modify`) |

Channel tokens are single channels (`tx`, `ty`, `tz`, `rx`, `ry`, `rz`, `sx`,
`sy`, `sz`) or groups (`position`, `rotation`, `scale`, `transform`). `offset`
is rotated by the source Euler XYZ frame for `copy_transform`, `follow` and
`aim`. `copy_transform` in `space: "local"` composes the copied transform with
the target object's parent root transform; `parent` composes the target's
authored base transform under the source transform. Both operations compose
the rotation matrices before converting back to XYZ channels. `aim`/`follow.aim` build a
shortest-arc rigid basis that maps `forward` onto the direction to the aim
point while aligning its up axis with `up`; Euler XYZ degrees are recovered
with `PoseMath.euler`.

## Evaluation order and report

`evaluate(mt, graph, from, to, step)` returns
`vbuilder.scene-constraints-report/1`:

1. Validate graph fields, object/bone references, weights, windows and bounds.
2. Detect channel-level dependency cycles (DFS over `(node, channel)` edges in
   declared order). Self-dependencies and multi-hop cycles return `ok: false`,
   `error: "constraint cycle detected"` and a `cycles` path list.
3. Detect channel conflicts (below); conflicts return `ok: false`,
   `error: "constraint channel conflict"` and a `conflicts` list.
4. For each sampled frame `f` (`from..to` by `step`, with the last sample
   clamped to `to`): build the authored base state from `mt.transform_at` for
   all objects and `mt.pose_worlds` for every referenced actor bone, then apply
   constraints **in declared array order**. Each constraint reads the currently
   resolved state, so earlier results feed later constraints in a chain.
5. Emit per-frame `objects`, referenced `bones`, `camera`, `residual` and
   `checksum`; top-level `frames_checked`, `constraints_checked`,
   `worst_residual`, `checksum`, `conflicts`, `cycles`, `ok`, `error`.

Weight blending is linear per channel. Transform constraints use the nearest Euler representative. Scalar connections preserve unwrapped angles. For source-driven constraints the per-frame residual is
`(1 - weight) * ||desired - current||` over the written channels; for `limit`
it is `||clamped - current|| * weight`. `worst_residual` is the maximum across
all sampled frames and constraints. The deterministic `checksum` is an additive
weighted sum of absolute node channel values with a per-frame factor
`1 + (frame % 97) * 0.001`, plus per-frame residual and time multiplied by `(frame + 1)`.
the top-level value is the sum over sampled frame checksums.

The per-frame `camera` object carries `active`, `id`, `frame`, `time`,
`position`, `target`, `forward`, `rotation`, `fov`, `near`, `far`, `roll`,
`cut`, `follow_actor`, `follow_bone`, `aimed`, `aim_dot` and `ok`. If the
timeline camera has a built-in `camera.follow` binding, that binding takes
precedence and reads the **resolved** `actor::bone` node, so constraints on
actor bones propagate into the camera. Otherwise an `aim` constraint on the
camera sets its forward/target, and with no aim the forward is the resolved
Euler rotation applied to `[0,1,0]`.

## Conflict rules

Two constraints conflict when all of the following hold:

- they write the same `(target node, channel)` with the same role (`write` for
  `copy_transform`/`aim`/`follow`/`parent`, `modify` for `limit`);
- their inclusive `from..to` windows overlap.

Conflicts list `target`, `channel`, `a`, `b`, `role`, `from`, `to` and make the
report fail. Use disjoint `channels`, disjoint `from`/`to` windows, or separate
targets to resolve them. A `limit` declared after a writer is a legal post-pass
clamp (declared order decides whether the clamp sees the driven value); two
`limit` constraints on the same channel still conflict.

## Cross-camera frame delta (`vbuilder.camera-frame-delta/1`)

`camera_frame_delta(a, b, tolerance)` compares two evaluated camera/frame
reports (desktop vs engine sample). Each argument may be a full report with
`frames[].camera`, a single frame with `camera`, or a bare camera object.
Rows are matched by their whole `frame` index; the output reports
`frames_compared`, `unmatched_left`, `unmatched_right`, `max_error` (Euclidean
distance for `position`, `target`, `forward`; absolute difference for `fov`),
`worst_error`, `tolerance`, `passed`, `ok` and `error`. Any unmatched frame,
missing required field, non-ok input report, or `worst_error > tolerance`
fails.

## CLI

```text
vbuilder-cli timeline scene constraints FILE.timeline.json --graph FILE.json
  [--from A --to B --step N] [--compare FILE.json --tolerance M | --bake NEW.timeline.json]
  [--rig FILE.binding.json] [--json]
```

`--rig` is repeatable for multi-rig actor indices (mirroring `timeline scene`).
Without `--compare`, the evaluator emits
`vbuilder.scene-constraints-report/1`. With `--compare`, it emits
`vbuilder.camera-frame-delta/1` augmented with `constraints_checksum` and
`frames_checked`. Any evaluation or comparison failure writes the JSON report
and exits with status 1.

## Bake an editable take

```powershell
vbuilder-cli timeline scene constraints stage.timeline.json --graph follow.json --bake build/solved.timeline.json --json
vbuilder-cli timeline scene build/solved.timeline.json --json
```

`--bake` requires a new JSON path, every frame including both endpoints, step 1
and no comparison. The report returns `baked_timeline` after creation. Keep
the original take for editing the graph, strips, IK, attachments and space switches.
The copy flattens these into world-space object keys and local bone tracks.
The compiler removes redundant joint samples, reopens the candidate and compares
object transforms, referenced joint matrices and active camera position, target and
direction at every frame with tolerance 0.000001. A mismatch stops publication.
Retain the same rigs when opening the copy. Camera cuts, object windows, light
settings, markers, shape tracks and the rational clock survive the bake.

The copy stores active follow and aim targets as world-space `camera.target_keys`.
Use the `camera_binding` rows from `timeline scene` directly with `--compare`.
An aim whose forward direction differs from its target direction cannot round-trip
through target keys. The verifier rejects such a bake.

## Honest limitations

- **Stateless per frame.** Every frame starts from authored `MultiTake` values;
  constraints do not integrate velocity, carry over the previous frame's solved
  transform, or model springs/damping.
- **Euler XYZ world channels.** No quaternion blending, joint-cone limits or
  iterative IK. `aim` uses a single rigid basis with explicit up and falls back
  to a perpendicular axis on collinear singularities.
- **Rigid joint tracks.** Direct actor rotation should target a bone. Actor
  and joint scale changes, conflicting object and root-joint positions, and
  incompatible loop endpoints cannot be baked. Prop, camera and light scale
  keys can vary per frame.
- **Single-pass DAG.** Cycle detection prevents circular dependencies; there is
  no iterative constraint solver, so conflicting but acyclic writers are
  rejected rather than averaged.
- **Whole-frame camera numeric parity.** Comparison matches integer frames by
  index only: no temporal resampling, sub-frame interpolation, pixel/image
  comparison, or coordinate-unit conversion between desktop and engine samples.
  Only `position`, `target`, `forward` and `fov` are compared (not `near`,
  `far`, `roll`, or object/bone transforms).
- **Camera follow precedence.** A timeline camera with `camera.follow` ignores
  an `aim` constraint targeted at the camera object itself; constrain the
  followed actor/bone instead.
- **Static limit bounds.** `limit` uses constant per-axis bounds, not animated
  bounds or controller-space switching.
- **JSON graph only.** There is no GUI constraint-graph editor or `.vbuilder`
  script verb yet; graphs are authored as JSON and passed with `--graph`.
