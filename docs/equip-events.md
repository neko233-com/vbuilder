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
- `events` are ascending integer frames within `0..frames`; the first event's state defines the
  authored bind alignment, so the part never jumps at frame 0. Later states apply a bind-pose
  alignment from the reference socket to the active socket, then follow that socket's posed
  rigid transform. Any number of tracks (up to 64), states (up to 32 per track) and events
  (up to 4096 total) are allowed.
- The desktop playback transport (`StudioMotion.Transport.sync_equip`, `GameViewport.Session`)
  applies the same bind-aligned rest meshes and rigid weights to both the GPU compute skinning
  packet and the CPU fallback. The headless viewport (`ViewportScene.load`) uses the identical
  evaluator (`EquipEvents.posed`).

## Agent ops

| Op | Description |
|---|---|
| `equip.anchors` | `{"op":"equip.anchors","anchors":{...vbuilder.socket-anchors/1...}}` persists canonical bone-local socket anchors into `rigJoints`. |
| `equip.events` | `{"op":"equip.events","action":"set","tracks":[...]}` or `"action":"clear"` writes the revision-pinned event link. Invalid states, bones, anchors, frames or order fail the transaction without publishing. |

## CLI

```text
vbuilder-cli equip timeline FILE.vproject [--json]
vbuilder-cli equip anchors  FILE.vproject [--json]
vbuilder-cli equip eval     FILE.vproject --frame N [--part NAME] [--json]
vbuilder-cli equip check    FILE.vproject [--step N] [--limit N] [--pairs a:b,... | --pairs JSON] [--json]
vbuilder-cli equip export   FILE.vproject --out PREFIX.glb [--step N] [--json]
```

- `timeline` reports contiguous frame segments, active states and target sockets; `switches`
  counts state changes.
- `eval` reports the active state per part, posed part bounds and a deterministic pose checksum.
- `check` scans posed part pairs across the take for triangle intersections, returning total
  `hits`, `per_frame` counts, `worst_frame`, `worst_hits`, `worst_pair` and witness points.
  `--pairs` restricts the check to specific part pairs; AABB culling and a pair budget
  (`--limit`) keep it bounded. This is the garment/body and equipment penetration check during
  animation.
- `export` writes one verified, revision-pinned segment GLB per distinct state combination
  (`PREFIX-segN.glb`), derived `.vproject` files where the rest alignment or rigid binding
  changed, and a `vbuilder.equip-delivery/1` manifest (`PREFIX.equip.json`) with exact
  `from`/`to` frame ranges, states, targets, owner bones and per-segment position errors.
  Every segment GLB is decoded and compared against posed vertices by `AgentBake` before
  publication. A single GLB holds one evaluated state; the engine switches attachment at the
  manifest's event frames.
