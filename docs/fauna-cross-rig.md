# Fauna cross-rig mapping and body-variation evaluation

`src/FaunaCrossRig.wang` provides deterministic, pure-Data cross-skeleton retargeting and
production penetration checks for rigged creatures. It is independent of the GUI and does not
mutate any rig, clip or scene on disk.

- Input schema: `vbuilder.fauna-cross-rig/1`
- Output schema: `vbuilder.fauna-cross-rig-report/1`
- Units: model space Z-up millimetres (same as `Rig.wang`, `Anim.wang`, `SelfCollision.wang`);
  Euler angles are degrees in the `Rz * Ry * Rx` convention used by `rig.Matrix.transform`.

## JSON contract

A single request object carries the map, the two rigs, the source clip and optional variation data:

```json
{
  "schema": "vbuilder.fauna-cross-rig/1",
  "name": "wolf_to_dog",
  "source": "beast:wolf",
  "target": "beast:dog",
  "source_rig": {
    "kind": "beast_wolf", "height": 1940,
    "bones": [
      {"name": "root", "parent": -1, "head": [0,0,0], "tail": [0,0,100]},
      {"name": "upper", "parent": 0, "head": [0,0,100], "tail": [0,0,400]}
    ]
  },
  "target_rig": { "kind": "beast_dog", "height": 2000, "bones": [ "...same shape..." ] },
  "pairs": [
    {"source": "root", "target": "hip", "mirror": false},
    {"source": "upper", "target": "limb", "max_angle": 45, "max_translation": 500,
     "angle_limits": [[-45,45],[-30,30],[-60,60]]}
  ],
  "mirror_axis": "x",
  "height_scale": 1.0,
  "max_angle": 60,
  "max_translation": 800,
  "clip": {
    "duration": 1.0, "loop": false,
    "tracks": [ {"bone": "upper", "keys": [[0,0,10,0,10,0,0],[1,0,10,0,10,0,0]]} ]
  },
  "parts": [
    {"name": "left_blade", "verts": [[-10,-60,250],[-10,60,250],[-10,0,650]], "tris": [[0,1,2]]}
  ],
  "body_variation": {"enabled": true, "factor": 1.5, "axis_scale": [1,1,1],
    "clearance": 20, "check_mesh": true, "pair_limit": 200000},
  "tolerance": 1.0,
  "fps": 30,
  "frames": 30,
  "step": 1,
  "limit": 200000
}
```

### Fields

| Field | Type | Default | Rules |
|---|---|---|---|
| `schema` | string | required | must be `vbuilder.fauna-cross-rig/1` |
| `name`, `source`, `target` | string | `""` | 1..256 printable labels when present |
| `source_rig`, `target_rig` | object or string | required | object `{kind?,height?,bones:[...]}`; string accepts built-in `humanoid` / `animal_humanoid` at height 1800. Bones are ordered parent-before-child, 1..512 entries, unique names, `parent` = -1 or an earlier index, finite non-degenerate `head`/`tail`. |
| `pairs` | array | required | 1..512 objects `{source, target, mirror?, max_angle?, max_translation?, angle_limits?}`. Both bone names must exist on their respective rigs; no duplicate source or target bone. |
| `mirror_axis` | string | `"none"` | `"none"`, `"x"` (YZ plane), `"y"` (XZ plane), `"z"` (XY plane) |
| `height_scale` | number | `target_rig.height / source_rig.height` | finite 0.01..1000; overrides the height ratio |
| `max_angle`, `max_translation` | number | no clamp | per-axis angle degrees 0..3600; translation length mm 0..10000000. Pair values override the map defaults. |
| `angle_limits` | array | `[-max_angle,max_angle]` per axis | exactly 3 `[min,max]` degree pairs, each finite in -3600..3600 with `min <= max` |
| `clip` | object or array | required | `{duration?,loop?,tracks}` or `{bone: keys}` or `[{bone,keys}]`; keys are `[u,rx,ry,rz,tx?,ty?,tz?]` increasing from `u=0` to `u=1`, 2..3601 rows per track, 1..1024 tracks |
| `parts` | array | none | 1..64 meshes `{name,verts,tris}`; 3..65536 vertices and 1..4096 triangles per part, at most 16384 triangles total; used only when `body_variation.check_mesh` is true |
| `body_variation` | object | none | see below |
| `tolerance` | number | `1.0` | 0..1e9; pass gate for both angle error (degrees) and reach error (mm) |
| `fps`, `frames` | int | fps=30, frames=`round(duration*fps)` clamped to 2..600 | `fps` 1..120, `frames` 2..600 (dense baked intervals; `frames+1` keys) |
| `step` | int | `1` | 1..120; subsamples frames for error checks, always including the final frame |
| `limit` | int | `200000` | 1..2000000; cross-mesh triangle-pair budget |

Unknown top-level or pair fields, non-finite numbers, duplicate names, invalid bone parents and
out-of-range values are rejected before any evaluation.

## Retargeting semantics

For each pair, the source bone's linearly interpolated key at frame `f` is transformed:

1. **Mirror**: if the pair's `mirror` is `true` (or omitted and `mirror_axis != "none"`), the local
   TRS delta is conjugated by the plane reflection. This is exact for the Euler convention:
   - `x`: `(rx, -ry, -rz)` and `(-tx, ty, tz)`
   - `y`: `(-rx, ry, -rz)` and `(tx, -ty, tz)`
   - `z`: `(-rx, -ry, rz)` and `(tx, ty, -tz)`

   A pair with `"mirror": false` disables the global axis; `"mirror": true` enables mirroring
   using the global axis (defaulting to `"x"` when `mirror_axis` is `"none"`).
2. **Height ratio**: all translation components are multiplied by `height_scale`.
3. **Limits**: rotations are clamped to `angle_limits` or symmetric `[-max_angle, max_angle]`;
   translations are scaled down to `max_translation` when their length exceeds it.

The result is a dense `target_clip` with one baked track per mapped target bone at every frame
`0..frames`. Unmapped target bones receive no track and therefore stay in bind pose.

### Errors

- `angle_error` per pair: maximum over sampled frames of the Euclidean norm (degrees) of the
  difference between the clamped target key and the unclamped (ideal) retargeted key.
- `reach_error` per pair: maximum over sampled frames of the distance (mm) between the posed
  target bone tail (`world * inverse_bind * tail`) and `mirror_axis(h_scale * posed_source_tail)`.
- `worst_frame`, `worst_time`, `worst_bone`, `worst_angle_error`, `worst_reach_error`: the first
  frame/pair attaining the largest `max(angle_error, reach_error)`.
- `unmapped_bones`: target bones without an incoming pair; `unmapped_tracks`: source clip tracks
  without an outgoing pair.
- `clamped_angle` / `clamped_translation`: largest clamp delta per pair; `clamped_pairs` counts
  pairs with a nonzero clamp.

## Body variation and penetration check

`body_variation` scales the **target** rig by `factor` (0.5..2.0) and optional `axis_scale`
(three components 0.5..2.0, Z-up) about the root head; the variant height becomes
`target_rig.height * factor * axis_scale.z`. The same map is then re-evaluated against the variant
rig (using the new height ratio unless `height_scale` was explicitly specified), so the report's
`retarget` field contains the variant's own retarget errors and baked clip.

- **Pose clearance**: for every sampled frame, posed head/tail world points are measured for every
  pair of bones that are neither the same bone, direct parent/child, nor siblings sharing a parent.
  Reported as `min_segment_distance`, `clearance_violations` (distance < `clearance`),
  `max_clearance_deficit`, `worst_frame` and `worst_pair`.
- **Cross-mesh scan** (`check_mesh: true`): each part is skinned with `rig.bind_weights` /
  `anim.skin_part` for the variant rig at every sampled frame. Distinct part pairs are culled by
  whole-mesh AABB, then triangle AABB, and tested with `SelfCollision.tri_tri`, counting at most
  `pair_limit` (or the top-level `limit`) triangle pairs. Reports `hits`, `pairs_tested`,
  `triangles_tested`, `worst_frame`, `worst_part_pair`, `budget_exceeded` and up to 16 witnesses.
  Budget exhaustion stops the scan and marks the check failed rather than silently truncating.

`body_variation.passed` is true only when there are no clearance violations and (when enabled) no
triangle hits and no budget exhaustion.

## Report schema (`vbuilder.fauna-cross-rig-report/1`)

Always deterministic and JSON-serialisable:

```
schema, ok, passed, code?, error?, errors?,
map_schema, name, source, target,
source_height, target_height, height_scale, mirror_axis,
duration, frames, step, samples, limit, tolerance,
mapped_pairs, clamped_pairs,
max_angle_error, max_reach_error,
unmapped_bones[], unmapped_tracks[],
worst_frame, worst_time, worst_bone, worst_angle_error, worst_reach_error,
bones[ {source,target,mirror_axis,angle_error,reach_error,clamped_angle,clamped_translation,worst_frame} ],
target_clip {name,duration,loop,tracks[ {bone,keys[[u,rx,ry,rz,tx,ty,tz]]} ]},
body_variation? { enabled, factor, axis_scale, clearance, check_mesh,
                  error?, variant_height?, variant_scale?, retarget?,
                  pairs_checked?, min_segment_distance?, clearance_violations?,
                  max_clearance_deficit?, worst_frame?, worst_pair?,
                  cross_mesh? { enabled, hits, pairs_tested, triangles_tested,
                                worst_frame, worst_part_pair, budget_exceeded,
                                passed, witnesses[] }, passed }
```

`ok` reports successful evaluation; `passed` is the production gate (errors within `tolerance`
and body-variation checks clear). Validation failures return `ok: false`, `passed: false`, an
`E_MAP` / `E_RIG` / `E_CLIP` / `E_PARTS` / `E_INPUT` / `E_READ` / `E_USAGE` / `E_EVAL` code and
an `errors` array.

## CLI entry

`pub fn run(args: List<string>, as_json: bool)` is provided for the main CLI to wire up; it is
**not** registered in `src/main.wang` by this module. `pub fn command(args: List<string>) -> json`
performs the same work without exiting, for tests and embeddings.

| Flag | Meaning |
|---|---|
| `--map FILE` | JSON map (or complete request); overlay onto the request |
| `--binding FILE` | full request JSON base |
| `--source-json FILE` | source asset JSON: overlays `source_rig`, `clip`, `parts` when present, otherwise used as `clip` |
| `--clip FILE` | source clip JSON (overrides `--source-json` clip) |
| `--tolerance M` | numeric tolerance override (0..1e9) |
| `--step N` | integer sampling stride override (1..120) |
| `--limit N` | integer triangle-pair budget override (1..2000000) |
| `--json` | accepted for CLI consistency; output is always JSON |

Both `--flag VALUE` and `--flag=VALUE` forms are supported. `run` prints the compact JSON report
to stdout and calls `os.exit(1)` when `!ok || !passed`; on success it returns normally.

Example:

```powershell
& ./build/bin/vbuilder-cli fauna-cross-rig --map build/wolf-dog.map.json `
  --clip build/wolf-walk.clip.json --tolerance 2 --step 2 --limit 100000 --json
```

## Limitations

- Explicit bone pairs only: there is no heuristic or fuzzy bone-name inference between arbitrary
  third-party skeletons.
- Linear key interpolation only; no inverse kinematics, foot/hand contact locking or procedural
  follow-through for unmapped bones.
- `reach_error` compares world-space tail positions around a shared origin and applies mirroring
  around that origin; rigs with different root offsets or facing axes need author-side alignment.
- Euler mirroring assumes the conventional `left_` / `right_` side naming and Z-up rig space;
  twist/roll bones and non-standard rest directions are not auto-corrected.
- Skinning for the cross-mesh scan uses `rig.bind_weights` (two-bone nearest-segment weights or
  explicit rig skins); custom per-part weights are not carried in the request.
- `SelfCollision.tri_tri` detects intersecting triangle surfaces (with a coplanar containment
  fallback), not full volumetric containment of one closed mesh inside another. AABB culling and
  the pair budget bound runtime; exhaustion is reported rather than silently ignored.
- Segment clearance is a bone-segment proxy, not a full swept-volume collision test; moving parts
  between sampled frames are not swept.
- Pure Wang: no GUI rendering, network access or third-party plugin-file compatibility.
