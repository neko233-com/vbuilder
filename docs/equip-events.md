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
Variant labels alone do not change mesh data.

For an edited garment with the same topology, use the separate `action:"refit"` with `mesh`, `vertex_map` and `face_map`, and **no** `bind`. Each array lists the incoming index for every original index, in original order; both must be exact bijections. Refit verifies equal counts and every mapped directed triangle, permitting a cyclic corner rotation but refusing reversed winding or changed incidence. It retains the original vertex/face/corner order, UVs, material, weights, locked rows, skin layers, shape deltas, animation and equipment events; only incoming rest coordinates are taken. The source may be a self-contained imported mesh snapshot, in the same author units. It does not infer a correspondence, transfer rigging to new topology, solve morphs, or establish physical fit; relative morph offsets and authored appearance may need review on the changed rest shape. Active cloth, groom or surface-binding links are conservatively refused because they can depend on rest geometry, including another part. The selected limits are 100,000 vertices, 200,000 faces and 8 MiB inline mesh. Ordinary add/replace behavior is unchanged. Refit remains an ordinary revision-pinned Agent transaction with replay and topology checks. Use the existing no-output dry-run to review changes; actual publication still requires the unchanged publisher/lock path. The stock0 full CLI native build and Source publication path are currently blocked, not qualified by this dry-run witness.

Dry-run the plan before publishing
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
vbuilder-cli equip sweep    FILE.vproject --from N --to N --pairs JSON [--limit N] [--json]
vbuilder-cli equip export   FILE.vproject --out PREFIX.glb [--step N] [--json]
vbuilder-cli equip audit    FILE.equip.json [--expect-sha256 HASH --byte-limit N] [--json]
vbuilder-cli equip pack     FILE.equip.json --expect-sha256 HASH --out NEW_DIR [--byte-limit N] [--json]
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
- `sweep` checks final posed triangle pairs over each adjacent integer-frame interval in an explicit range. It reuses the linear triangle CCD kernel on endpoint vertices converted to metres and returns the first contact per part-pair interval, including face IDs, alpha, fractional frame, seconds and `point_m`. Require explicit JSON pairs (1..64), a 1..256 interval range, at most 4,096 pair intervals, and a shared 1..2,000,000 triangle-pair budget. The report bounds pose work and witnesses (256 each), records actual broadphase backends/CPU rows, and is read-only with revision checks. It never sweeps across a socket, visibility or costume variant switch: these intervals are reported as gaps, `coverage_complete:false`, `passed:false`. A part hidden at both adjacent endpoints is inactive. A completed query is `ok:true` (exit 0) even if contact or a gap makes `passed:false`; limits/invalid inputs refuse with exit 1 and no partial contacts. This is piecewise linear endpoint geometry, not continuous curved interpolation, response, or packed-export parity. Use `check` for discrete switch poses. Small triangle counts use CPU direct; large meshes use the existing GPU-preferred broadphase with reported fallback.
- `export` writes one verified, revision-pinned segment GLB per distinct state combination
  (`PREFIX-segN.glb`), derived `.vproject` files where the rest alignment or rigid binding
  changed, and a `vbuilder.equip-delivery/1` manifest (`PREFIX.equip.json`) with exact
  `from`/`to` frame ranges, states, targets, owner bones, `hidden_parts`, `variants` and
  per-segment position errors.
  Every segment GLB is decoded and compared against posed vertices by `AgentBake` before
  publication. A single GLB holds one evaluated state; the engine switches attachment at the
  manifest's event frames. Each segment also records `glb_leaf`, raw `glb_bytes` and `glb_sha256` from the verified output; the export result gives the raw `manifest_sha256` and `manifest_bytes`.
- `audit` verifies a complete `vbuilder.equip-delivery/1` manifest with the new byte-custody fields, contiguous frame coverage and exact canonical sibling filename per segment. It validates the entire manifest and byte budget before opening any asset, rejects missing/nonregular/symlink sibling files, and compares the held GLB header, size and raw streaming SHA-256. It never reads the manifest's source/project paths or follows its legacy GLB parent paths. A moved delivery can be checked using its canonical sibling leaves; legacy paths are not authoritative for this audit. Optional `--expect-sha256` binds the exact raw manifest; without it the audit checks self-described consistency, not provenance. Default cumulative budget 4 GiB, explicit cap 8 GiB, per-GLB cap 1 GiB and manifest cap 8 MiB. Legacy manifests without complete custody fields return `E_CUSTODY_UNSUPPORTED` and must be re-exported. This is read-only held-file evidence, not a concurrent directory snapshot (including concurrent same-size writes), an all-ancestor no-symlink guarantee, pose re-verification, or atomic multi-file publication. Existing manifest-last output behavior and legacy fields are unchanged.

- `pack` requires the exact raw manifest SHA-256 and a new output directory under an existing parent. It pre-audits the source and copies only the canonical manifest and sibling GLBs into a newly created sibling staging directory with the existing bounded held-reader/stream writer, then independently re-audits the same pinned staged manifest and checks the exact accepted stage roster (at most 8194 regular canonical files, no extras; the existing `FsWalk` materializes its listing before the count guard). Hosted directory promotion uses the existing no-replace platform rename (macOS/Windows); it does not modify or follow the manifest's source/project paths. The published directory is a byte-identical portable handoff, not a concurrent source snapshot, durability guarantee, or pose qualification. Use a caller-controlled parent without concurrent external writers; no all-ancestor symlink guarantee. GLB/manifest budgets match audit; the original export behavior is unchanged. If a failure occurs after stage creation, `pending_directory` identifies the incomplete private stage for explicit caller cleanup; it is not a successful package. No automatic recursive deletion of an untrusted directory. Native verification scope is recorded separately.

### Focused macOS arm64 witness (2027-01-01)

Run against the built headless CLI:

```powershell
pwsh -NoProfile -File ./scripts/test-equip-sweep.ps1 -Binary ./build/bin/vbuilder-cli
# Optional independent stock-only source query (native binary creates the synthetic fixture).
pwsh -NoProfile -File ./scripts/test-equip-sweep.ps1 -Binary ./build/bin/vbuilder-cli -StockSourceWang (./scripts/resolve-wang.ps1)
```

Actual on official Wang 1.1.0 and the unchanged wang-gui v0.7.0 / `946c36be976a566874c49dea9a332193668d8904` lock: strict CLI ownership check 11,129 functions / 555 modules, zero diagnostics. Source CLI spec discovery passed. The native application built with its declared **CWANG=1**, plugins off (26,641,912 bytes, SHA-256 `9703ca5945f08fb31b7f991ac0fb289c41196d009d5c2e655823cc2b0a351b5b`).
The ten native CLI checks passed: discrete control clear at every frame, a real crossing at alpha 0.4 / 0.016666666666666666 seconds, repeated pose clear, discrete visibility gap, continuously hidden pair, atomic total-budget refusal, reversed duplicate refusal, int32 overflow refusal, CLI spec discovery, and byte-identical read-only fixture. The crossing visited 144 triangle pairs, `cpu-direct`. Actual operation registry discovery reports effect `read` and required `file/from/to/pairs`. The separate **CWANG=0 source** query reproduced alpha 0.4 / 144 pairs and read-only fixture (2/2); fixture creation still used the native application. No full stock-native application, physical GPU, Windows, render, release or curved-path guarantee is claimed. The owned fixture is removed after the script.

### Equipment custody witness (2027-01-01)

```powershell
pwsh -NoProfile -File ./scripts/test-equip-audit.ps1 -Binary ./build/bin/vbuilder-cli -StockSourceWang (./scripts/resolve-wang.ps1)
```

Actual on macOS arm64, official Wang 1.1.0, unchanged locked dependencies: strict ownership 11,142 functions / 556 modules, zero diagnostics; one hosted CWANG=1 native build, plugins off, 26,668,424 bytes, SHA-256 `1e367430ce3578fa671232ed7a7575d6e9095fe4d9263264b58133247f9612d6`. The tiny owned two-GLB fixture covered three frames and 13,464 raw GLB bytes. All 15 hosted checks passed: export pin, both independent raw digests and lengths, pinned audit, read-only snapshots, total budget, same-size tamper, missing and symlink sibling, forged leaf, gap, legacy refusal, wrong pin and registry effect. A separate CWANG=0 source query matched raw custody and read-only behavior (2/2), using the hosted application to create the fixture. No old sweep suite, rendering, physical GPU, other platform, full stock-native application or release validation rerun. Fixture cleanup completed; no user artwork was used.

### Portable equipment package witness (2027-01-01)

```powershell
pwsh -NoProfile -File ./scripts/test-equip-pack.ps1 -Binary ./build/bin/vbuilder-cli
```

Actual on macOS arm64, official Wang 1.1.0, unchanged locked dependencies: strict ownership 11,150 functions / 556 modules, zero diagnostics, one hosted CWANG=1 native application build, plugins off (26,690,872 bytes, SHA-256 `c40b02e7a17f747051b21786669e1a0fd83e64964f770f83b1406ceabe1c6cb4`). All 17 targeted checks passed, including the actual two-segment export, fixed manifest pin and independently checked bytes, preflight budget/pin/tamper/forged-leaf refusals, exact three-file roster, no-replace publication, independent raw bytes/lengths for all three files, existing destination untouched, source unchanged, and a relocated package that audits after the original source directory is moved away. The two GLBs covered three frames and 13,464 bytes. No pending stage remained on success or these preflight refusals, and the selected fixture was cleaned. The existing large-file spill backend, late stage failure, concurrent hostile writers, Windows execution, full stock-native application, rendering/GPU and release are not qualified by this tiny fixture; the old audit and sweep suites were not replayed.


### Same-topology garment refit: actual stock0 no-output Source witness (2027-01-01)

The original synthetic input fixture `tests/garment_refit_dry_input.vbuilder` is 1,038 bytes, SHA256 `aee4467e8f785c9090637d0f430b8eab8eab283887f811934f391e359e94e76a`. Use a disposable copy for the independent source witness; there is no output project or publisher step:

```powershell
$env:CWANG = '0'
wang check --ownership --json tests/garment_refit_dry_source.wang
# Copy only the checked-in original input fixture into your own disposable folder.
wang run tests/garment_refit_dry_source.wang -- <owned-copy-of-garment_refit_dry_input.vbuilder>
````

Actual macOS arm64 official Wang 1.1.0: strict ownership 5,194 functions / 249 modules / zero diagnostics, one selected Source process exit 0. The same original input was independently evaluated by the existing `Edit.apply(..., true, "", false)` transaction first with nine authored rig/skin-layer/lock/morph/take/equipment operations, then with the same operations plus the exact refit. The valid permuted tetra retained all four directed faces, UV corners, material, exact weight slots, locked rows, skin layers, shape offsets and authored animation/costume metadata; only the four rest positions moved by (1,2,0.5) in author units. The binding geometry pin changed only for the garment; the complete binding with geometry pins removed and the authored take remained identical in memory. Four invalid correspondences (duplicate vertex or face, reversed winding, unequal topology counts) refused in the operation stage. Original input SHA256 and sole-file roster were unchanged, two stderr outputs empty, and all owned scratch was removed. Active geometry-dependent link refusal was source-reviewed, not separately exercised by this fixture.

The actual full stock0 native CLI compilation previously refused an existing `Ptr.CallI32` external FFI path, and the ordinary stock0 Source publication attempt refused at `FsUtil.lock_darwin` before refit was reached. No hosted fallback or change to publisher ownership/locking was used. The new evidence covers only the existing no-output dry-run transaction and its in-memory replay/rebuild, not publishing a new project, reopening a published result, installed/native/WBC CLI, renderer/physics, or other platforms. Full publication acceptance remains pending the approved stock0 lock/provider work.
