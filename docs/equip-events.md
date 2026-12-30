# Event-driven equipment sockets

Rigid equipment can change which bone or socket anchor holds it **during** a take, without
changing the animation clip or the underlying rest mesh. Event tracks are stored as an inert
`equipEvents` link (`vbuilder.equip-events/1`) on the `.vproject` manifest and are revision
pinned by the Agent transaction writer, like `skinLayers`.

```json
{
  "schema": "vbuilder.equip-events/1",
  "tracks": [
    {
      "part": "bar",
      "states": {"stowed": "back", "held": "right_hand"},
      "events": [
        {"frame": 0, "state": "stowed"},
        {"frame": 8, "state": "held"},
        {"frame": 18, "state": "stowed"}
      ]
    }
  ]
}
```

- `states` maps a state name to an existing bone name or a socket anchor name from
  `vbuilder.socket-anchors/1` (stored in `rigJoints[].sockets`).
- Equipment timelines and export manifests include `fps_num` and `fps_den`. Compute seconds as `frame * fps_den / fps_num`. The legacy `fps` rounds to an integer.
- `events` are ascending integer frames within `0..frames`; the first event's state defines the
  authored bind alignment, so the part never jumps at frame 0. Later states apply a bind-pose
  alignment from the reference socket to the active socket, then follow that socket's posed
  rigid transform. Any number of tracks (up to 64), states (up to 32 per track) and events
  (up to 4096 total) are allowed.
Costume visibility and named variants can switch on the same event link:

```json
{
  "schema": "vbuilder.equip-events/1",
  "tracks": [ ... ],
  "costume": [
    {"part": "cape", "events": [
      {"frame": 0, "visible": true, "variant": "summer"},
      {"frame": 12, "visible": false},
      {"frame": 20, "visible": true, "variant": "winter"}
    ]}
  ]
}
```

Hidden parts keep their part indices but have no vertices, triangles or skin rows in
the preview. The original mesh and weights remain editable. Each segment GLB excludes
hidden mesh nodes from its default scene. Mesh data and node indices stay in the file
so skin, morph and animation references remain stable. An importer that instantiates
every mesh regardless of scene membership must honor the manifest's `hidden_parts`.
The `variants` map carries labels for the engine. Socket events and costume events
can be authored together or updated separately with `action:"costume"`.

- The desktop playback transport (`StudioMotion.Transport.sync_equip`, `GameViewport.Session`)
  applies the same bind-aligned rest meshes and rigid weights to both the GPU compute skinning
  packet and the CPU fallback. The headless viewport (`ViewportScene.load`) uses the identical
  evaluator (`EquipEvents.posed`).
  Alignment uses project units, including offsets on rotated anchors. Conversion to
  metres happens at GLB export. A switch refreshes the GPU rest positions and weights
  even when the total vertex count stays constant. Scrubbing uses the take's rational
  frame rate and leaves the authored binding and its edit revision untouched.

## Garment meshes

Use `equip.garment` in an Agent plan to add a skinned garment to a bound model
or replace an existing part. For example, this adds a rigid cuff to a millimetre
project with a `right_hand` joint.

```json
{
  "op": "equip.garment", "action": "add", "part": "cuff",
  "mesh": "units(\"mm\")\npart \"cuff\" = cylinder(radius=30,height=20,segments=32)\n",
  "bind": {"op": "skin.set", "weights": ["right_hand", 1]}
}
```

`mesh` contains a complete inline vbuilder-pipe script with exactly one part.
Match its name and unit to the destination and place it in rest coordinates.
Imported meshes can use the same self-contained `mesh_snapshot` records as a
project source. The script runs in isolation. The resulting geometry and material
are stored in the project. Use `action:"replace"` to keep the part's position in
the part list and preserve its socket and costume tracks across topology changes.

The nested `bind` applies to **all** new vertices. Omit the part and selection
fields. Choose `skin.set` with weights or rows, `skin.auto`, `skin.transfer`
from another part, or `skin.garment_transfer` for layer-aware surface matching.
Replacement rejects locked weights, shape targets and linked component, face,
UV, skin layer, material slot or surface binding data on the target. Add another
part and use complementary costume visibility events to keep both outfits.
Variant labels alone do not change mesh data. Dry-run the plan before publishing
to a fresh project and check garment/body intersections over the take.

## Desktop export

In Motion, open the project's saved timeline, select **GLB** and choose **Bake clip**.
For a take with socket or costume events this writes the same segment GLBs and
`.equip.json` manifest as `equip export`, checking every frame. The status line
shows the manifest path. Existing exports are preserved with a numbered suffix
on the new output. Save edits first. Reload the project if the model, binding,
timeline or installed motion pack has changed since opening it. Library clips,
whole-library export, BVH and separate glTF exports do not include event switches.

## Agent ops

| Op | Description |
|---|---|
| `equip.anchors` | `{"op":"equip.anchors","anchors":{...vbuilder.socket-anchors/1...}}` persists canonical bone-local socket anchors into `rigJoints`. |
| `equip.events` | `{"op":"equip.events","action":"set","tracks":[...]}` (optionally with `"costume":[...]`), `"action":"costume"` with `"costume":[...]` to update visibility/variant tracks without touching socket events, or `"action":"clear"` writes the revision-pinned event link. Invalid states, bones, anchors, frames or order fail the transaction without publishing. |

## CLI

```text
vbuilder-cli equip timeline FILE.vproject [--json]
vbuilder-cli equip anchors  FILE.vproject [--json]
vbuilder-cli equip eval     FILE.vproject --frame N [--part NAME] [--json]
vbuilder-cli equip check    FILE.vproject [--step N] [--limit N] [--pairs a:b,... | --pairs JSON] [--json]
vbuilder-cli equip export   FILE.vproject --out PREFIX.glb [--step N] [--json]
```

- `timeline` and `export` split at the union of socket, visibility and variant changes.
  Simultaneous changes create one boundary. Repeating an unchanged state creates none.
  A costume-only project uses `"tracks":[]` and has empty socket arrays in each segment.
  The separate `costume` report lists each part's own intervals.
- `eval` reports the active state, visibility, variant, posed vertex and triangle counts
  and a deterministic pose checksum. `--part` filters geometry and costume rows.
- `check` scans posed part pairs across the take for triangle intersections, returning total
  `hits`, `per_frame` counts, `worst_frame`, `worst_hits`, `worst_pair` and witness points.
  `--pairs` restricts the check to specific part pairs; AABB culling and a pair budget
  (`--limit`) keep it bounded. This is the garment/body and equipment penetration check during
  animation.
- `export` writes one verified, revision-pinned segment GLB per distinct state combination
  (`PREFIX-segN.glb`), derived `.vproject` files where the rest alignment or rigid binding
  changed, and a `vbuilder.equip-delivery/1` manifest (`PREFIX.equip.json`) with exact
  `from`/`to` frame ranges, states, targets, owner bones, `hidden_parts`, `variants` and
  per-segment position errors.
  Every segment GLB is decoded and compared against posed vertices by `AgentBake` before
  publication. A single GLB holds one evaluated state; the engine switches attachment at the
  manifest's event frames.
