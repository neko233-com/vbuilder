# Game 3D asset pipeline: coordinates, characters, level design

vbuilder is purpose-built for **game 3D asset production**, with human characters and
level design (地编) as first-class workflows. The goal: eliminate manual axis, handedness,
unit, pivot and winding fixes in Unity / UE5 / BlackEngine.

## 1. Coordinate standard ("业内开源最好的坐标系")

- **Canonical interchange standard: glTF 2.0** — Right-Handed, **Y-up**, **+Z forward**, **meters**.
  This is the industry's open interchange standard, and **BlackEngine's native format**.
- **Authoring space: RH Z-up** (`x=right, y=forward, z=up`, meters/cm/mm via `units(...)`),
  the Blender/CAD convention that makes parametric modeling and level-layout math natural.
  Existing `.vbuilder` scripts and all canonical `mesh_hash` baselines remain unchanged.
- One audited, deterministic conversion handles everything else:
  `author (x,y,z) → glTF (x*k, z*k, -y*k)` where `k = unit_scale` (det = +1, winding preserved).

Query the full table any time: `vbuilder-cli spec coords` or `vbuilder-cli compare blender`.

| `--target` | Up | Forward | Handedness | Native units | Winding flip | Import command |
|---|---|---|---|---|---|---|
| `blackengine` (default) | +Y | +Z | RH | m | no | `be asset gltf PROJECT assets/<file>.glb` |
| `unity` | +Y | +Z | LH | m | auto | import `.glb` (glTFast handles RH→LH) |
| `ue5` | +Z | +X | LH | cm (×100) | auto | Interchange import `.glb` |
| `gltf` | +Y | +Z | RH | m | no | any glTF 2.0 importer |
| `blender` | +Z | -Y | RH | m | no | File → Import → glTF 2.0 |
| `stl` | +Z | +Y | RH | mm | no | 3D print / slicer |

## 2. One-click export (傻瓜化)

```powershell
# Human character for BlackEngine (feet at origin, 8-head blockout + sockets)
vbuilder-cli asset human --height 180 -o assets/hero.vbuilder
vbuilder-cli export assets/hero.vbuilder --target blackengine --profile character --out assets/hero.glb

# Same character for UE5 (cm, LH Z-up, +X forward; plus native-axis OBJ & asset manifest)
vbuilder-cli export assets/hero.vbuilder --target ue5 --profile character --out build/hero_ue5.glb --native-obj build/hero_ue5.obj

# Modular level kit for Unity (exact 200 cm grid snapping)
vbuilder-cli asset tilekit --grid 200 --wall 300 --thickness 20 -o assets/tilekit.vbuilder
vbuilder-cli export assets/tilekit.vbuilder --target unity --profile level_tile --pivot origin --out assets/tilekit.glb
```

Each export automatically:
1. Runs the **strict watertight gate** on every part before writing anything;
2. Applies profile-driven pivot (`floor` for characters/props, `center_xz` for tiles),
   forward rotation (`--forward 0|90|180|270`), axis map and unit conversion;
3. Checks **signed volume > 0** in canonical space and auto-reverses winding if negative
   (no inside-out meshes in LH engines);
4. Writes a valid **canonical glTF 2.0 GLB** (PBR materials, per-part nodes, `asset.extras`
   with target/axes/handedness/units/pivot/axis_map/winding_flipped);
5. Writes `<out>.asset.json` (`vbuilder.asset.manifest/1`) with native axes, units,
   bbox in meters, triangle count, `mesh_hash`, import command hint, grid size and socket flags;
6. Optionally writes `--native-obj` baked in engine-native axes & units (e.g. UE5 cm Z-up LH)
   for custom loaders, collision proxies, or level-tools that do not use a glTF importer.

MCP equivalents: `coords_spec`, `export_target`, `asset_human`, `asset_tilekit`.

## 3. Human characters (人角色)

`vbuilder-cli asset human --height 180` generates an 8-head anatomical blockout with **23 watertight
named parts**: `head`, `neck`, `torso`, `pelvis`, `arm_upper_l/r`, `arm_lower_l/r`, `hand_l/r`,
`leg_upper_l/r`, `leg_lower_l/r`, `foot_l/r`, plus **named attachment sockets**:
`socket_root`, `socket_pelvis`, `socket_head`, `socket_hand_r`, `socket_hand_l`,
`socket_foot_l`, `socket_foot_r`.

- Feet exactly at `Z=0`, facing `+Y`, right hand at `+X` — predictable rig/socket placement.
- `vbuilder-cli asset weapon --length 110` generates a sword blockout with origin at the hand grip,
  ready to attach to `socket_hand_r`.
- Every part is an ordinary `part "name" = ...` line: use the GUI Outline/Modify tabs or
  MCP `scene_state` + `patch` to adjust height, proportions, materials or stages precisely
  without rewriting the script.

## 4. Level design / 地编

<a id="level-layout"></a>
### Level layout: authored cells and game-space data

Start with `vbuilder --workspace level` or open **Game → Level design**. [Studio controls](studio.md). The same generator is available to agents through MCP `addon_builtin`, id `level`. This example creates a room, a character facing its door, an exterior approach, a two-cell flight and an upper landing:

```powershell
$pieces = '{"grid_cm":200,"story_cm":300,"height_cm":175,"pieces":[{"kind":"room","x":-1,"y":-1,"w":3,"d":3},{"kind":"character","x":0,"y":0,"turn":2},{"kind":"floor","x":-1,"y":-2,"w":5},{"kind":"stairs","x":2,"y":-1},{"kind":"floor","x":2,"y":1,"floor":1}]}'
$r = vbuilder-cli addon builtin level --args $pieces --json | ConvertFrom-Json
if (!$r.ok) { throw $r.error }
$r.result_json | Set-Content -Encoding utf8 -Path build/room.vbuilder
$r.layout | ConvertTo-Json -Depth 12 | Set-Content -Encoding utf8 -Path build/room.layout.json
vbuilder build/room.vbuilder --workspace level
```

Grid spacing is 150–600 cm, story height 260–480 cm, human height 100–210 cm. Each entry needs `kind,x,y` (cell indices −4096…4096). Optional `floor` (−32…32) and `turn` (quarter turns 0…3 about +Z) default to zero. At most 128 expanded pieces, 16 actors and 1536 new parts per generation.

| Piece | Grid semantics |
|---|---|
| `floor` | Top at floor × story height. Optional `w,d` span 1–16 tiles along +X,+Y from the start cell. No rotation. |
| `wall`, `window`, `door` | Boundary faces −Y, +X, +Y, −X for turns 0,1,2,3. Corner posts are shared. Sills, piers and lintels are separate boxes; a doorway remains open. |
| `arch`, `rail` | Same grid edges and turns. An arch reserves an open doorway up to the spring line. A railing blocks walking across its edge. |
| `fixture` | Embed a [user model](#fixtures) in one body slot. Each closed part uses a box by default or its own mesh with `collision: "mesh"`. |
| `room`, `house` | Same footprint as floor. Entrance side follows turn. Room has no ceiling; house adds a flat upper deck. Stack by placing another story on that deck. |
| `kitchen`, `cabinet` | [Fitted runs](#fitted-interiors) backing onto the indicated cell boundary, facing into the cell. |
| `stairs` | Two cells toward +Y, −X, −Y, +X respectively. Rise at most 18 cm per step. Leave both cells open on the floor above; add a landing one cell beyond the flight. |
| `character` | Static scale figure, oriented like stairs. Measured sole-to-crown height excludes the seven attachment markers. |
| `instance` | Place a named local `module` by its origin cell. Each turn rotates all child cells and facing directions by 90° around that centre. |

#### Fitted interiors

Select **Kitchen** or **Cabinets** in Level design. Turn 0 places the back along the south boundary, with handles facing +Y. The highlighted edge is the front. Turns rotate counterclockwise. The run occupies the cell's body slot and can share the cell with a floor. A door directly behind it blocks placement. A window permits a base unit only. This check works in either placement order.

The [galley example](../examples/levels/kitchen.json) rotates a wall, kitchen, window and separate cabinet together. A kitchen puts a recessed sink and tap in the first bay, a cooktop in the last and drawers in between. A cabinet run has drawers throughout. Both support `upper:true` for overhead cupboards.

| Field | Default | Accepted values |
|---|---|---|
| `bays` | 3 | 1–6, at least 2 for kitchens |
| `width_cm` | 60 per bay, capped at grid minus 20 | Integer total, 40–120 per bay and 10 cm clearance on each side |
| `depth_cm` | 60 | 48–75 |
| `counter_cm` | 90 | 80–105 |
| `finish` | wood | wood, ceramic or steel |

Each box is editable and has its own collider. The `fittings` records give the plinth part, kind, bay count, upper-unit flag, dimensions, front direction and the center of the worktop's front edge. The layout uses Z-up centimetres. GLB and glTF use Y-up metres after pivot and forward conversion. The appliances are static geometry.

#### Arcade construction

Enable **Compass inlay** on floors, rooms or houses, or **Runner and rails** on stairs. Both controls set the optional boolean `inlay` on that piece. A floor has a brass and ceramic compass rose. A stair flight has a red runner and two handrails. Relief no higher than 1.2 mm shares the underlying slab or tread collider, keeping navigation unchanged. Uprights and sloping rails have their own conservative boxes. Without this option the original parts and surface finishes remain unchanged.

In Level design choose **Stone arch** or **Railing**. Set the floor and turn, then click **Place at cell** or stamp in the viewport. In a nested module, **Cycle panel** swaps these two kinds. Existing wall, window and door cycles stay unchanged. An edge cannot hold both a cabinet and an arch or railing. The opening persists across saves.

[Meridian Court](../examples/levels/meridian.json) repeats a three-tile gallery with a roof walk and two open stairwells. Each arch has two piers, a lintel and fifteen closed voussoirs. The wider keystone sits on the centre line. Collision uses a conservative box per stone, so use the reported rectangular doorway for clearance. The rail's foot, bars and cap are separate solids.

#### Fixtures

Open **Level design → Load fixture** and choose [armillary.vbuilder](../examples/levels/armillary.vbuilder) on a 240 cm grid with 324 cm stories. Place at cell (0,0) on floor 1 of Meridian Court. The resulting level contains the source text, independent of its former path. Choose **Fixture** to reuse the loaded model. Undo removes one placement.

```powershell
$q = Get-Content -Raw examples/levels/meridian.json | ConvertFrom-Json -AsHashtable
$q.pieces += @{kind="fixture"; x=0; y=0; floor=1
               source=(Get-Content -Raw examples/levels/armillary.vbuilder)}
$court = & $cli addon builtin level --args ($q | ConvertTo-Json -Depth 24 -Compress) --json | ConvertFrom-Json
if (!$court.ok) { throw $court.error }
$court.result_json | Set-Content build/court.vbuilder -NoNewline
& $cli export build/court.vbuilder --profile level_tile --pivot origin --out build/court.glb --json
```

For a walkthrough fixture such as [the portal](../examples/levels/portal.vbuilder), select **Mesh collision** before placing it in Studio or set `"collision":"mesh"` on the fixture in a layout or level link. Each matching `collision_boxes` row has `shape:"mesh"`. Use its box for broad-phase bounds and its named part for triangle contact. The walk grid tests actor sweeps against triangles and checks containment. Static rigid levels use the same named parts. The default `"collision":"box"` retains conservative bounds.

Each fixture uses one body slot. Start with `units("cm")` or the same syntax for mm, m, in or ft. Follow with 1–64 independent single-line declarations in the form `part "name" = expression`. Use letters, digits, underscores or hyphens for unique names up to 48 characters. Whole-line comments and `check watertight` are allowed. Keep strings free of escape characters and put comments on separate lines. The source limit is 16 KiB within the existing layout budget. Use up to 50,000 triangles per fixture and 500,000 per batch.

Use closed parts, a local Z range of 0 through story height minus 16 cm, and at least 10 cm of clearance inside the four cell edges. Turn 0 faces +Y. For non-box shapes a per-part AABB is conservative. The walk graph uses these bounds. `fixtures` records include the embedded text digest, source unit, member names, origin and forward vector. Layout positions use Z-up centimetres and the exported records use glTF Y-up metres.

#### Nested modules

[Arcade](../examples/levels/arcade.json) places the same shop twice, facing opposite directions. Each shop contains two bays. Change a bay definition to update both shops on the next generation. Local overrides such as `{"path":"west/front","kind":"door"}` replace a single window. Use `{"path":"west/panel","omit":true}` to leave a gap.

```powershell
$layout = Get-Content -Raw examples/levels/arcade.json
$r = ./build/bin/vbuilder-cli addon builtin level --args $layout --json | ConvertFrom-Json
if (!$r.ok) { throw $r.error }
$r.layout.resolved
$r.layout.modules_sha256
```

Define up to 32 `modules` with unique `id` and local `pieces`. Give each child a unique sibling ID. IDs allow up to 64 characters excluding slash. Paths address leaves relative to the instance. Overrides can switch between wall, window and door, or between room and house. Outer overrides apply last. Duplicate paths, missing targets, reachable cycles, nesting beyond eight levels and traversals over 512 nodes fail. Omitted leaves still count toward the expansion limit.

The optional top-level `modules_sha256` pins the whole local module list to a previous receipt. A mismatch stops generation. Paste a plain recipe with Ctrl+Shift+V in Studio's level panel to place its parts together. Module batches generated by Studio and the built-in kit carry a source comment with the recipe and a digest of the recipe and emitted part lines.

In Studio, select a nested wall, doorway or window frame and click **Cycle panel** to switch between wall, door and window. This writes an override on that instance, rebuilds the guarded batch and reselects the same panel. The shared module definition and neighboring instances stay unchanged.

Use **Detach + copy** (Ctrl+Shift+I) on any part of an instance to give its top-level placement an independent batch. Edit the copied module definitions and paste with Ctrl+Shift+V. The surrounding placements keep their definitions and order. Instances that share generated posts or floors are partitioned by first-emission ownership, so every shared post/deck appears exactly once and each resulting batch has its own digest-pinned recipe that can be reloaded independently. If an instance owns no unique geometry, the copy remains scoped to its existing batch. Undo the paste and the split separately. Replacement tickets belong to one saved scene path or one open untitled document. Copy again after Save As or when switching scenes.

To update a placed variant, select a part from the batch and press Ctrl+Shift+C. Edit the copied `layout` object, leaving `replace_batch_sha256` unchanged. For example, change the override for `west/front` from `door` to `wall`. Paste with Ctrl+Shift+V while the same batch is selected. Studio checks the digest, grid, module pin and occupied cells before replacing the whole batch in one undo step. If changing the module definitions themselves, refresh or remove any `modules_sha256` pin in the new layout. The clipboard envelope is specific to Studio. The CLI accepts its inner layout.

Manual edits to generated part lines invalidate replacement. Other parts keep their original source. Reload requires the batch comments, so scripts generated before this feature continue to work as ordinary parts. External scenes are never fetched or linked.

Deck and post slots can be shared. Conflicting walls, occupied body slots, stair obstructions across the middle edge and upper slabs over a flight reject the operation. These are grid occupancy rules, not continuous collision detection or a navmesh.

The response includes editable `result_json` and a `layout` object (`vbuilder.level/1`, right-handed centimeters, +Z up). `collision_boxes` records part name, center and full XYZ size per architectural solid. `doorways` records threshold position, outward normal, width and height. `stairs` records start, end, count (`steps`), rise and run. `spawns` gives a part prefix, feet, forward and height for replacing static figures.

#### Walk paths

Enable **Walk paths** in Level design to show traversable floor centres on the selected story.
Turquoise lines join neighbours and amber lines cross stories. Centre colours cycle by connected
island. The panel counts islands and flags missing or obstructed stairs and off-grid spawns.

Check `walk.doorways` before relying on an arch. Each entry refers to its architectural `door` by zero-based index. `inside` and `outside` give walk nodes on the negative and positive side of the outward normal. A missing node has index −1. The 64 cm wide character needs a clear quarter-tile approach on both sides at full standing height.

- `connected` has a clear centre-to-centre link and a landing on each side.
- `open_edge` has one landing. A blue square marks the edge. `unsupported` has neither.
- `blocked` identifies the blocking part. Use **Blocked arch** to cycle through red crosses, switch stories and select the obstacle.

Meridian Court has three connected arches, seven open edges and four openings against the sides of the stairs. Their collision checks do not remove architectural geometry.

With two or more character spawns, use **Spawn route** to cycle through
destinations from the first spawn. The overlay highlights the shortest route
on the current floor in gold. A green square marks the start. A red destination
is unreachable. Cycle past the last destination to restore the island view.

The level report includes `walk` in scene layout centimetres. The export combines all verified
batches before testing, then maps positions and dimensions into glTF metres. Each node records
its original `cell` (x, y, story), `position` and `island`. Undirected links index nodes by `a`
and `b` with an optional `stairs` index. `spawn_nodes` follows spawn order with −1 for an
unavailable centre. `issues[].index` refers to the affected spawn or stairs record. A missing
landing requires a floor one cell beyond the upper tread. For a blocked flight inspect the named
`part`. Cells with obstructed centres contribute to `blocked_cells`.

Lengths with the suffix `_m` are always metres. A link's `length_m` measures
centre-to-centre travel. For stairs this adds both approaches to the sloped
run. When spawns exist, `walk.routes` stores one shortest-path tree from
spawn 0. `root_node` is its node index. For destination spawn `s`, look up
`i = spawn_nodes[s]` and read `distance_m[i]`. A negative node or null
distance means unreachable. Follow the opposite end of `links[via_link[i]]`
until reaching the root, then reverse that list. The root and unreachable
nodes have `via_link` equal to −1. `unreachable_spawns` lists zero-based
spawn indices. If the first spawn is off-grid the entire list is unreachable.

The test sweeps an upright 64 cm square box at the tallest batch character height against authored
colliders along each cardinal path and tread. A clear off-centre detour can still appear disconnected.
Untracked meshes, dynamic obstacles, jumps and engine-specific navigation settings are outside this check.

#### Level delivery

Use Studio's **Export + manifest**, MCP `export_target` or the CLI with the `level_tile` profile.

Studio restores `level_tile` and the origin pivot when reopening a stamped scene
or a project with that scene as its active entry. Character bindings and timelines
take priority. For static GLB/glTF exports the CLI and MCP infer the same defaults
from the batch markers when the profile is omitted. Explicit profile and pivot
choices take precedence. Incomplete or unsupported batch markers fail verification.

```powershell
vbuilder-cli export build/room.vbuilder --profile level_tile --pivot origin --out build/room.glb --json
```

New Studio stamps and kit generations retain their recipe even for individual walls and floors.
For GLB and glTF, the exporter replays each guarded batch against its neighbors, then checks
the digest, vertices and triangle indices against the scene. Stale or conflicting batches
raise `E_LEVEL` before writing. Rebuild the stamp after manual changes or use the generic
profile for geometry alone.

`asset.extras.level` and the asset manifest's `level` contain the same `vbuilder.level-delivery/1`
object. Its boxes, doorways, stairs and spawns use right-handed glTF metres, +Y up, with
the mesh's pivot, quarter-turn forward rotation and export scale applied. Sizes are full
extents. Directions stay unit length. `grid_m` and `story_m` are exported distances.
`batch_sha256` lists source batch digests in order. `untracked_parts` lists meshes outside
the batches, including legacy loose stamps. Scenes without any batch markers omit `level`.

#### Levels in a shot

Open [Noon's patrol](../examples/noon.patrol.timeline.json) with the [keeper project](../examples/characters/noon.vproject). The shot links directly to [Meridian Court](../examples/levels/meridian.level.json) in its `props` array.

The follow camera looks down the stair run from above the rail and aims 160 mm above the pelvis joint. Recheck it with `agent viewport examples/noon.patrol.timeline.json --shot-camera --actor keeper --range 0,288 --step 1 --width 192 --height 144 --device gpu --dry-run --json`. On Apple M4, all 289 frames kept the visible silhouette inside the image and the highest masked fraction was 2.94% at frame 103. Coverage depends on resolution and backend.

```json
{"schema":"vbuilder.level-link/1","layout":"meridian.json",
 "fixtures":[{"file":"armillary.vbuilder","x":0,"y":0,"floor":1}]}
```

The link and the [level kit layout](../examples/levels/meridian.json) each accept up to 32 KiB of text. Include a `pieces` array. The optional `fixtures` list adds up to 32 [fixtures](#fixtures). Use `file` and cell coordinates, optionally `turn` and `floor`. Files are relative to the link's directory. Absolute paths and parent traversal are rejected. A fixture occupies its cell, so leave the route endpoints clear.

The reader assembles a stamped script in memory. Scene revision checks include the link, the layout and every source fixture. After changing any input, reopen the shot and recheck the route before exporting. The exported prop's `source_sha256` identifies the generated script.

Put a stamped `.vbuilder` script in the [shared prop list](scene-timeline.md#shared-prop-assets). Motion, Agent and cast export replay the recipes and check the evaluated geometry before sampling. A damaged batch stops scene loading. Plain props still use the ordinary static mesh path.

Inspect `agent scene SHOT.timeline.json --json` and look up `result.levels[].asset` in the scene's prop list. The corresponding `level` matches `props[asset].level` in the cast manifest and `asset.extras.level` in its GLB. The exporter compares the encoded JSON on readback. Shared props have one copy per asset even when they appear several times.

The level uses the GLB's local Y-up metres and origin pivot. For each visible instance apply the same placement matrix to its mesh and gameplay data. Convert Z-up scene translations and axes to glTF before composing. Preserve box orientations under rotation. Node positions follow the instance, while link distances describe the unscaled asset. Recompute costs for scaled actors or maps as appropriate.

### Loose tile kit

`vbuilder-cli asset tilekit --grid 200 --wall 300 --thickness 20` generates 8 seam-safe modular
parts on exact grid boundaries: `tile_floor`, `tile_wall`, `tile_wall_side`, `tile_pillar`,
`tile_doorframe_l/r/top`, `tile_ramp`.

- Floor top surface at `Z=0`, walls stand on `Z=0`, tile centered on `(0,0)` — snap at
  `(n*grid_cm, m*grid_cm, 0)` in Unity/UE5/BlackEngine with `--pivot origin`.
- Manifest records `grid_cm` and canonical bbox so level tooling can verify seams and snap spacing.
- No hidden origin offsets, no FBX axis surprises, no `0.01` scale guesswork.

## 5. Industry pain points solved

| Pain point | vbuilder solution |
|---|---|
| "Model looks rotated / lying down in engine" | `--target` applies one documented axis map; canonical glTF Y-up everywhere |
| "Mesh inside-out after LH conversion" | auto winding reversal + positive signed-volume assertion |
| "100× too big/small in UE5" | author `units()` → meters canonical + UE5 cm native metadata/OBJ |
| "Character floating / sunk in floor" | `--profile character` floor pivot (min up-axis = 0), feet at Z=0 in script |
| "Where is +forward?" | author +Y → glTF +Z / Unity +Z / UE5 +X; `--forward 0\|90\|180\|270` override |
| "What scale is the grid?" | `--profile level_tile` sets `grid_cm`; manifest records grid & bbox |
| "Which import flags/command?" | manifest `import_hint` spells out `be asset gltf ...`, Unity/UE5 Interchange |
| "Can't tell what to edit" | Pick a named part in Layout and switch to Script; MCP `scene_state` |

## 6. GUI

Start `build/bin/vbuilder` and use **Layout → Game** to select BlackEngine, Unity, UE5 or
glTF. Set profile and pivot, then **Export GLB + manifest**. An adjacent `.rig.json`
is honored for authored assets. For example:

```powershell
./build/bin/vbuilder-cli export examples/characters/anime_heroine.vbuilder --target blackengine --profile character --rig examples/characters/anime_heroine.rig.json --out build/game/hero.blackengine.glb --manifest build/game/hero.asset.json --json
./build/bin/vbuilder-cli inspect build/game/hero.blackengine.glb --json
```

**Motion** is a separate humanoid auto-rig workflow. Try `vbuilder --anim walk --time 0.28`.
**Bake GLB** exports all library clips. For an unsaved starter the check is
`vbuilder-cli anim check build/game/character.animated.glb --require-core --json`.
Weights are checked across all skinned primitives. This is file-level validation, not an engine runtime test.

### Native BlackEngine handoff check

With a local engine checkout, run `pwsh -NoProfile -File scripts/test-engine-handoff.ps1`.
This stages unmodified BlackEngine dependencies under `build/engine-check`; the application
does not link the engine. A generated character goes through the actual **GltfInspect** tool.
The test adapter reads joint hierarchies, animation samplers, inverse bind matrices,
normals and weights from this GLB. BlackEngine **Skin.SkinnedMeshDeform** then deforms
each mesh at the quarter, half and three-quarter samples of every clip. All vertex positions
must agree with the desktop CPU preview to within 10 micrometres in canonical glTF space.
No server, running game, GPU skinning or frame-budget validation is implied.

## 7. Verified showcase examples (游戏资产落地样例)

### 角色交付

[报时员工程](../examples/characters/noon.vproject)包含可编辑角色、绑定和动作。见[烘焙与验收](../demo/README.md#noon)。

### 旧版兼容测试 — `examples/characters/anime_heroine.vbuilder`
- 165 cm、~6.5 头身二次元比例；**46 个全水密命名部件**：大眼面部、发帽/刘海/双马尾、夹克、百褶裙、手套、长靴、肩章、徽章等；8 个命名挂点（`socket_root/head/hand_r/hand_l/foot_l/foot_r/weapon_r/pelvis`）。
- 配套骨架与动画 `examples/characters/anime_heroine.rig.json`（23 关节，parent-local cm 偏移 + 46 个部件绑定）：
  - **3 段 glTF 2.0 关键帧动画**：`Idle`（呼吸/发丝/裙摆轻摆）、`Walk`（双腿/双臂/臀高起伏/发丝裙摆）、`Wave`（抬手挥手）。
  - **布料/发丝模拟元数据** `cloth_sim`：8 个独立 cloth/hair 部件（裙、裙边、衣摆、双马尾根/梢）的 pin joint、刚度、阻尼、风场、重力、8 子步，以及 3 个胶囊碰撞体（骨盆/左右大腿），直接供后续 Position-Based Dynamics 布解算接入。
- 一键导出动画 GLB（BlackEngine `GltfInspect` 实测 `ok:true, nodes=46, meshes=46, triangles=4808, animations=3`）：

```powershell
vbuilder-cli export examples/characters/anime_heroine.vbuilder --target blackengine --profile character --rig examples/characters/anime_heroine.rig.json --out assets/anime_heroine.glb --json
```

### 欧洲建筑地编 — `examples/levels/european_house.vbuilder`
- 800 × 600 cm（4 × 3 个 200 cm 网格）**76 个全水密独立部件**：石基座、拱门（拱环/门扇/拱心石）、古典壁柱、三层檐口、三开间窗（窗框/玻璃/窗台/山花）、铁艺阳台、双坡屋顶、荷兰阶梯山墙、烟囱。
- 地板顶面 Z=0、建筑中心为原点，按 200 cm 网格吸附；导出 UE5/Unity/BlackEngine 时 `--pivot origin` 保持精确格点。
- 材质/碰撞/轴向/包围盒写入 `european_house_ue5.glb.asset.json`，地编可直接按网格摆放。

```powershell
vbuilder-cli export examples/levels/european_house.vbuilder --target ue5 --profile level_tile --pivot origin --out assets/european_house.glb
```

## Equipment

```powershell
vbuilder-cli asset weapon --style arc --length 110 --lod 0 --out build/arc.vbuilder
vbuilder-cli asset prop --length 18 --lod 0 --out build/relay.vbuilder
vbuilder-cli export build/arc.vbuilder --profile weapon --target blackengine --pivot origin --out build/arc.glb
```

Use Studio Kits **ARC 07** or **Relay 07**, select length and LOD, then insert or create. Plain CLI `asset weapon` and kit `weapon` still produce the original blockout. The grip sits at the origin with the blade along +Z. The recorder case is centred with its display facing −Y. Both use centimetres. Scale uniformly before fitting. The recorder's length includes both rails.

| Kit | LOD 0 parts / triangles | LOD 1 | LOD 2 |
| --- | --- | --- | --- |
| weapon / arc | 80 / 17,500 | 61 / 10,896 | 20 / 1,416 |
| prop / relay | 63 / 9,096 | 50 / 5,720 | 18 / 1,396 |

Each level is an independent static assembly. Fine ticks, leads and fasteners drop out progressively. The parts have individual UVs and may intersect at joints. No shared texture atlas, draw-call batching, automatic switching or mechanical animation is baked in. Preserve source for editing, then profile and combine render batches on the target device.
