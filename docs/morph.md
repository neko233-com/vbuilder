# Correctives and shape animation

A sparse shape changes the **pre-skin** point of a mesh, not the base mesh, UVs,
weight rows or skeleton. Each target has an identity `(part,name)`. Vertex IDs
refer to the author's indexed geometry, including when a renderer duplicates
vertices at UV seams and creases. Shape deltas are passive data; optional driver
rows on each target attach bone-channel, shape-key or custom-parameter curves.

## In-between shapes

Open a single-character take in **Motion → Shape editor**. Choose a part, then create a **New target**.
Set **Vertex IDs** to a list such as `[0,1]` and **Set delta** to an absolute rest-space offset such as
`[0,2,0]` in project units. Repeat for the final target. The green row selects the main channel.
Cycle the amber row to the intermediate shape and click **In-between** to assign its weight.
Click again to retime, or **Unlink** to keep the shape for reuse. The parent shortcut on a linked
shape returns to the channel. **Set key** and **Erase** edit the current frame. Save a new
character project to retain both the binding and take. Edit a cast actor in its source project.

For example, create `half` and `wide` on `face`, then apply these Agent operations in order.

```json
[
  {"op":"shape.configure","part":"face","name":"wide","inbetweens":[{"shape":"half","at":0.5}]},
  {"op":"shape.key","part":"face","name":"wide","keys":[[0,0],[24,1]]}
]
```

At frame 6, half the intermediate delta applies. Frame 12 uses the whole intermediate mesh.
At frame 18 the intermediate and final targets each contribute half of their own masked delta.
Drivers reading `wide` still see the continuous control weight. Values outside [0,1] use the
original target alone within its configured range. The endpoint must allow weight 1. Each
intermediate mesh needs a zero default, a range including 1, no drivers, no keys and a single
parent on the same part. Avoid linking an intermediate mesh to a driver or another chain.
Use strictly increasing `at` values inside (0,1), up to 64 per channel. Assign `[]` to detach all.
The GLB contains ordinary sampled targets and weights. For exact timing put each knot on an
exported sample. Interpolation between samples can miss a short-lived pose.

## Local retake

Use the mechanical `Swing.vproject` from [Agent repairs](agent.md). Probe the
current pose; specify an **absolute** target in Z-up author units, *not* glTF
metres. Here the last component increases by 1.25 units at frame 12. Inspect
`result.changes`, the solve residual, protection and numerical checks before
replacing `--dry-run` with `-o Corrected.vproject`. Use a new name each time.

```powershell
$p=& $cli agent probe Swing.vproject --part bar --frame 12 --vertices 0 --json | ConvertFrom-Json
if (!$p.ok) { throw 'probe failed' }
$xyz=$p.result.vertices[0].posed
$xyz[2]+=1.25
@{
  schema='vbuilder.agent-edit/1'; base_sha256=$p.revision_sha256
  ops=@(@{op='shape.correct';part='bar';name='bulge';vertices=@(0);frame=12;positions=@(,$xyz)})
  protect=@{frames=@(11,13);vertices=@(@{part='bar';vertices=@(1,2,3)})}
  limits=@{max_vertices=0;max_weights=0;max_bones=0;max_animated_bones=0
    max_frames=1;max_shapes=1;max_shape_deltas=1}
  checks=@(
    @{kind='vertex';part='bar';frame=12;vertex=0;target=$xyz;tolerance=1e-9}
    @{kind='shape_weight';part='bar';name='bulge';frame=12;target=1;tolerance=1e-12}
    @{kind='unchanged_vertex';part='bar';vertex=0;range=@(0,11);tolerance=0}
    @{kind='unchanged_vertex';part='bar';vertex=0;range=@(13,24);tolerance=0}
  )
} | ConvertTo-Json -Depth 20 | Set-Content retake.json
& $cli agent apply Swing.vproject --plan retake.json --dry-run --json
```

`mesh.pose_set` modifies the base mesh for **all poses**. `shape.pose_set`
isolates one existing active shape but affects every frame using it.
`shape.correct` creates a new shape with a bounded temporal envelope. All
three invert the actual blended affine transform and compensate for other
targets. A singular blend or inactive requested shape fails instead of
guessing. A one-frame envelope is zero on adjacent integer frames, **not**
between them. A loop endpoint aliases zero.

## Operations

Use a bound asset and a plan with `op`, `part` and `name`. A selection is
`vertices`, `range`, `all` or `region` as in [Agent repairs](agent.md). Brush
falloff blends replacements with the previous delta. For position solves use
ordered, explicit `vertices`. Unselected vertices keep their prior values.

| Operation | Additional fields |
|---|---|
| `shape.set` | Selection, `delta:[x,y,z]` or `deltas:[[x,y,z],...]`; optionally `default` and `drivers`. Create or replace selected offsets, not additive. Zero clears a row. |
| `shape.configure` | Set `default` and/or replace `drivers` (empty array clears them). |
| `shape.correct` | New name, `vertices`, `positions`, `frame`, optional `radius` in frames (default 1), `curve`. Needs a timeline. |
| `shape.pose_set` | Existing target, `vertices`, `positions` and `frame`. |
| `shape.key` | `frame` and `value` upsert one key; `keys` replaces the curve. Optional `curve`. |
| `shape.erase` | Optional `frame` removes one key. Omit for the whole weight track, not the shape itself. |
| `shape.mirror` | Destination selection, `source` name, optional `source_part`, `axis` (x/y/z), optional `origin` and mandatory distance `tolerance`. Reflect rest points and delta vectors separately. |
| `shape.transfer` | Destination selection, `source` name, optional `source_part`; use either explicit `source_vertices` (one per destination) or `tolerance` for a unique nearest vertex. Receipt includes `max_distance` in author units. |
| `shape.split` | Replace by two fresh names `negative`, `positive`, `axis`, optional `origin` and nonnegative feather `width`. Contributions sum to the original, including the centre; each inherits drivers and keys. |
| `shape.rename`, `shape.remove` | Rename with `to`, or remove. Tracks follow the target. |

`agent inspect` reports targets and curves. `agent probe FILE --part bar
--shape bulge --frame 12` pages the affected IDs, including rest, pre-skin and
posed positions. `agent sample` and `timeline sample` expose resolved `shapes`
with driver `gain` and final `weight`. Assert `shape_weight` by frame (scalar)
or `shape_delta` by vertex (XYZ) using `target` and `tolerance`. Protect
`shapes:[{"part":"bar","name":"bulge"}]`. Bound `max_shapes`,
`max_shape_deltas` and `max_animated_shapes` independently; changed effective
weights or active edited offsets also count against `max_frames`. For final
world-space invariance, use `unchanged_vertex` probes over the required range;
do not infer it from unchanged delta counts alone.

For different topology use [surface correspondence](surface.md) on
`shape.transfer` or `shape.mirror`. A fresh target can opt into `inherit:true`
to clone the original envelope, default and joint drivers as well as offsets.

## Representation and interpolation

Optional `shapes` in `vbuilder.binding/1` (maximum 512 targets):
```json
[{"part":"bar","name":"flex","default":1,
  "drivers":[{"bone":"hinge","channel":"rz","curve":"smooth","keys":[[0,0],[45,1]]}],
  "deltas":[[0,0,0,1.25],[3,0,0,1.25]]}]
```

Optional `shapes` in `vbuilder.timeline/1`:
```json
[{"part":"bar","name":"flex","curve":"linear","keys":[[0,0],[12,1],[24,0]]}]
```

All inputs strictly increase. Weight curves are clamped at the ends, linear
or smoothstep between keys. Timeline keys use integer frames, weights in
[-4,4], replacing the default (zero if omitted). Each of up to 16 unique
drivers reads a bone channel, another shape key or a custom parameter. Two to
64 knots return gains in [0,1]; gains multiply the envelope. Split edges
interpolate offsets; collapsing an edge follows the survivor/remapped indices.
Renaming bones updates driver references.

### Driver sources, clamping and validation (L04)

A driver row is one of three kinds (the optional `kind` field, when present,
must match the source; fields cannot be mixed):

```json
[
  {"bone":"hinge","channel":"ry","curve":"smooth","keys":[[0,0],[45,1]]},
  {"kind":"shape","shape":"smile","part":"face","curve":"linear","keys":[[0,0],[1,1]],"clamp":[0,1]},
  {"kind":"param","param":"squint","curve":"linear","keys":[[0,0],[2,1]],"clamp":[0,1]}
]
```

- **Bone channel** (existing behavior): `bone`/`channel` reads local rotation
  `rx ry rz` (degrees) or translation `tx ty tz` (author units). `Target.gain`
  multiplies the gain of bone drivers exactly as before; bone-only timelines
  keep their old behavior.
- **Shape-key-to-shape-key**: `shape` names another target; optional `part`
  defaults to the driven target's part. The input is the resolved weight of the
  source shape (its own envelope/default times its driver gains, clamped to
  its weight range). Target existence is validated at binding load and in the
  Agent shape edits; missing targets are rejected. Dependency cycles (self,
  two-target or longer) are rejected by `Library.load`,
  `Library.validate_graph()`, `validate_candidate` in Agent edits and again at
  evaluation.
- **Custom parameter**: `param` names a custom control value supplied at
  evaluation time as a JSON object of numbers. Missing parameters (or
  non-numeric values) are validation errors rather than silently defaulting to
  zero.
- **Clamping**: `clamp:[min,max]` (strictly increasing) clamps the driver input
  before sampling; without it input is still clamped by the curve sample to the
  first/last knot. Driver knot values must stay in 0..1 so no gain escapes the
  envelope bounds.
- **Validation**: duplicate driver references, duplicate parameter names,
  mixed sources, malformed curves, clamp errors and invalid `kind` are rejected
  by `Target.config`/`Library.load`. `Library.validate_drivers(bones, params)`
  checks bone references and declared parameter names; `Library.validate_custom_params`
  checks only parameters. Agent `shape.configure`/`shape.set`/copies validate the
  candidate driver graph before applying; renaming a shape that another driver
  references fails with an explicit "update those drivers first" error, and
  removing such a target fails on library reload.

Evaluation of all driver kinds is exposed by `Library.resolve(envelopes, channels,
params)` returning `Solve { ok, error, weights, gains }` (weights and gains are
aligned with `Library.items`; pass an empty envelopes list to use each target's
default, or one envelope per target). The resolved weight of a shape feeds any
dependent shape driver; custom parameters live in `params` (for example
`{"squint":0.4}`). Playback, per-vertex probes and GLB defaults use the same dependency order. The
sampler evaluates custom parameters at zero unless a value is supplied through
`sampler.resolved.inputs`. The standalone `Library.resolve` requires explicit
parameter values. Spatial masks scale the delta before skinning, including in
GLB position targets. Posed edits invert both the local mask and the blended
linear/dual-quaternion deformation. A zero mask excludes that vertex. Drivers round-trip
through `vbuilder.binding/1`; bone rows keep the original `bone/channel/keys`
shape and shape/param rows add `kind`, `shape`/`part` or `param`, optional
`clamp`.

Large bindings can store identical rows as `uniform` or binary64 mixed rows as
`packed` (format `u16x4_f64x4_le`, bone-name palette, hex data, SHA-256 of the
binary payload). Four little-endian 16-bit indices then four little-endian
64-bit weights per vertex; still use Agent operations instead of editing hex.
Ordinary named `rows` remain readable.

## Output boundary

The game writer emits [glTF morph targets](https://github.com/KhronosGroup/glTF/blob/main/specification/2.0/Specification.adoc#morph-targets)
with POSITION and NORMAL deltas, `extras.targetNames`, defaults and baked
SCALAR weight [animation](https://github.com/KhronosGroup/glTF/blob/main/specification/2.0/Specification.adoc#animations).
It does not export live constraints, the driver graph or editable brush history
as runtime instructions. Normals use a fixed base split layout. Interpolation
between exported keys need not equal re-evaluating a nonlinear driver there.
Use `agent bake` for decoded joint, morph, skin and position comparisons and
`delivery audit --max-morph-targets N --max-morph-bytes N` for runtime budgets.
[Khronos glTF Validator](https://github.com/KhronosGroup/glTF-Validator) is a
useful independent format check, not proof of visual parity.

## Shape key metadata and topology notices

Each shape target can carry a per-shape weight range `weight_range:[lo,hi]`
(default `[-4,4]`, within `-4..4` and containing 0 so a driver gain in 0..1
preserves the bounds). Defaults and timeline weight keys must stay inside the
range, `Tracks.envelope` clamps sampled envelopes, and `Target.mix` clamps
final weights. A target may also carry a spatial `mask`:

- vertex mask: `{"vertices":[0,1],"weights":[1,0.5]}` (weights default to 1 in
  0..1; masked-out vertices receive no delta);
- region mask: `{"region":{"center":[x,y,z],"radius":r}}` evaluated against the
  rest positions of the mesh.

`shape.set`/`shape.configure` accept `weight_range` and `mask`; `shape.copy`
inherits the source metadata unless overridden; `shape.split` carries the mask
to both halves. `weight_range` and `mask` round-trip through
`vbuilder.binding/1` shape rows.

A topology change that is not given an explicit vertex map returns an
invalidation notification: `morph.Library.topology_changed(part, old_count,
new_count, null)` marks affected targets invalidated, reports
`status:"invalidated"`, `action:"invalidate"`, `requires_reindex:true` and
per-shape reasons, and invalidated targets no longer deform the mesh. Passing
an explicit old-to-new vertex map (or using the `shape.reindex` Agent
operation with `map:[new_id,...]`, `-1` for removed vertices) returns
`status:"remapped"`; sparse deltas and vertex masks are reindexed together.
Out-of-range, duplicate or removed targets invalidate rather than silently
guessing. The existing split/collapse interpolation path remains intact.

## Combine, copy, clear, restore and exact base return

`shape.combine` blends weighted source shapes into a destination selection,
`shape.copy` duplicates a source into a fresh target, `shape.clear` can save the
prior offsets into `backup`, and `shape.restore` restores selected offsets from
another shape (such as the backup) without touching unselected rows. Zero
weights skip deformation entirely and the sampler restores base positions from
scratch every tick, so returning to a zero weight reproduces the base mesh
coordinates exactly, not approximately.

## Multi-joint relative-pose correctives and conflict report

`src/Correctives.wang` provides `vbuilder.corrective-set/1` correctives. Each
entry targets `(part,shape)` with optional `mode` (`multiply` default or
`add`), `gain`, `range`, `default` manual weight, spatial `mask` (vertex or
region, same shapes as above), and up to 32 relative-pose `drivers`. A driver
names `joint`, `channel` (`rx ry rz tx ty tz`), optional `reference`, and either
`range:[lo,hi]` or `keys:[[relative,gain],...]` with `curve`
`linear|smooth|step`. Driver gains from multiple joints multiply; the report
keeps `driver`, `manual`, and `final` values separate per corrective:

```json
{"schema":"vbuilder.corrective-set/1","correctives":[
  {"part":"body","shape":"arm_dent","mode":"multiply","gain":0.5,"range":[0,1],
   "mask":{"vertices":[0,1],"weights":[1,0.5]},
   "drivers":[
     {"joint":"shoulder_L","channel":"ry","reference":5,"range":[0,90],"curve":"smooth"},
     {"joint":"elbow_L","channel":"rz","keys":[[0,0],[60,1]]}
   ]}
]}
```

`evaluate(def, pose, manual)` reports per-joint values, reference, relative
value, gain, and the separate `driver`/`manual`/`final` weights for each
corrective. `apply_deltas(def, pose, manual, library, mesh)` combines deltas
across correctives and joints, applying each mask and final weight, and returns
the summed per-vertex `deltas`.

`conflicts(scene)` audits `vbuilder.composite-scene/1` drives from `body`,
`expressions`, `attachments`, and `secondary`, each with `id`, `joint`,
`property`, optional `mode` (`replace|add|multiply`), `depends_on`, and flags
`live`, `procedural`, `constraint`, `cycle`, `active`. `validate_scene`
rejects malformed input; `conflicts` returns findings with `joint`,
`property`, `kind` (`duplicate_drive`, `cycle`, `export_loss`), severity,
sources/reasons/path, plus an aggregate `by_joint_property`. Optional `export`
controls `format`, `bake` (default true), and `supported_properties` (default
`rx ry rz tx ty tz weight`). Duplicate drives on one joint/property, cyclic
`depends_on` graphs, unsupported properties, live constraints, procedural
secondary motion, multiply layers, additive layers without baking and cyclic
drivers are reported; clean replace/add scenes with baking export cleanly.
