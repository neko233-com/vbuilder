# Agent-first asset repair

## Code Mode

Start `vbuilder-cli mcp --code-mode` for two tools, `code_search` and `code_execute`. Ordinary `mcp` exposes both alongside the existing tools. Use Code Mode to keep intermediate scene data, animation curves and selection logic inside vbuilder. The client receives the value you return and an execution receipt.

### Find a tool and inspect a scene

Send `{"query":"scene"}` to `code_search` for matches in `results`. The default page has up to eight matches. Set `limit` from 1 to 32 and pass `next` back as `offset` when present. For a single argument schema in `method.inputSchema`, send `{"name":"scene_state"}` alone. Inside a program, use `vb.search({query:"scene"})` and `vb.describe({name:"scene_state"})`. Each `vb.*` call takes one object.

From the repository root, try the same operations in PowerShell.

```powershell
$vb = "./build/bin/vbuilder-cli"
& $vb code search scene --json
& $vb code search --name scene_state --json
$read = 'const s = vb.scene_state({path:input.path}); return {parts:len(s.parts), sha:s.sha256};'
& $vb code execute --code $read --input '{"path":"examples/bracket.vbuilder"}' --json
```

The bracket has one part. To repeat this check over several files in one request, pass the following arguments to `code_execute`.

```json
{
  "code": "var rows = []; for path in input.files { const s = vb.scene_state({path:path}); rows = push(rows,{path:path,parts:len(s.parts),sha:s.sha256}); } return rows;",
  "input": {"files":["examples/bracket.vbuilder","examples/hero_champion.vbuilder"]}
}
```

For large scripts, page the declarations in source order. Filters run before the page is built. Use `part` for an exact match or `query` for a case-insensitive substring. Each compact row reports the declared name, one-based physical line and pipeline stage count. Add `stages:true` to include the pipeline strings for just this page. For example, `vb.scene_state({path:input.path,compact:true,part:input.part,stages:true,limit:1,expect_sha256:input.sha256})` reads one saved selection before a stage edit. This indexes explicit part declarations without evaluating geometry. Use `vb.verify` to check the evaluated scene.

```json
{
  "code": "return vb.scene_state({path:input.path,compact:true,query:input.query,limit:32});",
  "input": {"path":"examples/bracket.vbuilder","query":"base"}
}
```

`total` counts all declared parts and `matches` counts filtered parts. When `next` is present pass its value as `offset` and the returned `sha256` as `expect_sha256` to read the next page. A changed source returns `E_CONFLICT`. Restart from the first page after inspecting the change. The default page size is 256 and the maximum is 4,096 entries. The per-value budget applies to the resulting page.

For animation, `vb.motion_compose({project:input.project,list:true})` returns the resolved `clips`. Preview an inline [performance](spec.md#project-actions-and-layered-performances) with `vb.motion_compose({project:input.project,recipe:input.recipe})`. Omit `out`. Return the track and key counts if the client only needs to decide whether to bake.

The [Wanxi program](../examples/code/wanxi.vbcode) filters expressions and checks that each layer uses a project clip. It returns counts and a digest of the baked curves. Build [Wanxi](../examples/characters/wanxi/README.md) and set `$out` to its output directory. The program shares one loaded rig and action library across both calls. A change to the source project or library between calls invalidates that snapshot.

```powershell
$options = @{
    project = "$out/patrol.vproject"
    recipe = Get-Content "$out/patrol.performance.json" -Raw | ConvertFrom-Json
}
$options | ConvertTo-Json -Depth 32 -Compress | Set-Content build/wanxi-input.json -Encoding utf8NoBOM
& $vb code execute examples/code/wanxi.vbcode --input-file build/wanxi-input.json --json
& ./scripts/test-code-mode.ps1 -Character $out
```

### Retarget, edit and bake a take

Use `vb.motion_compose` with `recipe.sources` and a layer `source` to transfer clips between projects. The [jump transfer](../examples/code/wanxi-transfer.vbcode) reads the donor's saved project and action bank revisions, targets the champion's skeleton and measures hip rise in metres. Check `sources[].omitted` when opting into partial mapping. A donor change invalidates the preview even if the resulting curves happen to be identical.

The following Code Mode methods take a `project` path. Supply `project_revision` and `bank_sha256` from a previous composition to require that version. Pass actor timelines inline. Scene object and camera tracks belong in the scene timeline workflow.

| Method | Inputs and result |
|---|---|
| `vb.motion_sample` | With just `project`, inspect the rest skeleton. Otherwise choose a `clip` from the list or a `timeline`. Supply `frames` and `bones` in the desired order. Defaults are frame 0 and all bones. A clip accepts an optional `fps` integer or ratio, defaulting to its rate or 30. Timelines keep their authored rate. |
| `vb.motion_edit` | Pass a `timeline` and an ordered `ops` array. Returns a new `timeline`, track, key and marker counts and `timeline_sha256`. Each operation recompiles before the next. The original document stays unchanged. |
| `vb.motion_bake` | Pass a `timeline` and a new `path` in an existing directory. A `.timeline.json` retains editable curves and markers. A `.glb` contains the model and one skinned clip. Event markers are excluded from GLB and reported by count. The preview contains the format, byte count and SHA-256 of the output. |

The `vbuilder.motion-sample/1` report includes rest `joints` with parents, heads and tails. Each `poses[].bones[]` row contains local XYZ rotation in degrees, local translation delta and the joint's world position in Z-up author coordinates. Multiply distances by `unit_scale` to convert to metres. Request `shapes:true` for resolved morph weights. Split the frame or bone list above 4,096 sampled bones and shapes or 1,048,576 forward kinematics evaluations.

The `vbuilder.motion-edit/1` report supports up to 32 edits across a program. Operations include `anim.key`, `anim.correct`, `anim.erase`, `anim.marker`, `anim.ik`, `anim.strip`, `anim.strip_state`, `anim.flatten`, `anim.retime`, `anim.unwrap`, `anim.reduce`, `anim.interpolation`, `anim.mirror`, `anim.root_motion`, `anim.window` and `anim.seam`. Use `vb.describe({name:"motion_edit"})` to discover the supported set.

The [Wanxi bake program](../examples/code/wanxi-bake.vbcode) checks the head and neck before and after adding an eight-degree head turn and a marker. It asserts the turn at frame 48 and checks that frames 42 and 54 keep their original rotations. Continue with `$options` and `$vb` from above.

```powershell
$options.path = "build/watch-$([guid]::NewGuid().ToString('N')).glb"
$data = $options | ConvertTo-Json -Depth 32 -Compress
$plan = & $vb code execute examples/code/wanxi-bake.vbcode --input $data --json | ConvertFrom-Json
$plan.preview
```

Inspect the `vbuilder.motion-bake/1` preview. Repeat the program with the same input and the returned token to create the file.

```powershell
& $vb code execute examples/code/wanxi-bake.vbcode --input $data --commit $plan.commit_token --json
& $vb anim check $options.path --json
```

One program stages at most one write with `motion_bake`, `patch` or `hair_save`. A failed assertion, changed input, stale dependency, linked destination or existing bake target prevents publication. Check `committed` and `receipt.sha256`. Keep a new destination for each take.

### Solve body motion from a local recording

[solve-body.vbcode](../examples/code/solve-body.vbcode) accepts a rigged project, bone names to inspect and either `media` or previously reviewed `capture` data. Supply one visible, upright person. The program solves an editable take and checks both endpoints against the same rig revision. It stages a file only when given a destination.

```powershell
$vb = './build/bin/vbuilder-cli'
$media = @{paths=@('build/clip.webm'); fps=20; count=90; allowMissing=$true}
$raw = & $vb code execute --code 'return vb.body_capture(input);' --input ($media | ConvertTo-Json -Compress) --json | ConvertFrom-Json
if (!$raw.ok) { throw $raw.error }
$raw.result.missing
$request = @{
    project='build/wanxi/patrol.vproject'
    bones=@('hips','head','left_hand','right_foot')
    capture=$raw.result
    path='build/body_take.timeline.json'
}
$request | ConvertTo-Json -Depth 40 -Compress | Set-Content build/body-input.json -Encoding utf8NoBOM
$plan = & $vb code execute examples/code/solve-body.vbcode --input-file build/body-input.json --json | ConvertFrom-Json
$plan.result
```

Inspect missing frames, recovered poses, destination and digest. To create the file, repeat the program with the same saved input and `--commit $plan.commit_token`. Use a new `.glb` path to bake the skinned actor. Reusing numeric observations avoids decoding twice. Supply your own [3D joint observations](spec.md#body-capture) to skip the detector.

`vb.body_capture` uses local Apple Vision on macOS arm64 14 or later. It reads ordered PNG files, one MP4 or one VP8 WebM supported by wang-av. Video `start` is a zero-based source index. `step` is the stride and `count` the sample count. Supply the output `fps` explicitly, for example 15 with a stride of 2 on a 30 fps source. Use up to 240 samples per call. The media path must name a regular local file without links. Split long media into shots. No upload, active camera or audio track is required.

By default a missing or ambiguous 3D observation stops detection. With `allowMissing:true` those frames keep their index and empty joints. Check `missing` and each frame's `ambiguous` flag. A sequence with no reliable subject still fails. Keep cuts and changes of actor in separate takes.

`vb.motion_solve` accepts `project`, `capture` and optional `name`, `project_revision` and `bank_sha256`. It rejects observations below `confidence` (default 0.3), fills gaps up to `max_gap` (default 3, maximum 30) and applies symmetric smoothing with `smooth` from 0 to 1. Interior gaps interpolate measured positions. Ends hold the nearest observation. Set `max_gap:0` for strict coverage. `filled` counts recovered joint samples. A missing body in one frame means 17 recovered joints.

The default scale fits the target leg length. To override, give project units per metre as `scale`. World captures support `root:"source"` relative to the first sample, `"vertical"` for height only or `"lock"` to stay in place. Vision supplies root-relative coordinates and always uses `"lock"`. Check `camera_reflected_x` for a correction to the target's left/right convention. Inspect wrists, feet and axial twists manually because a single landmark does not measure their full orientation.

### Preview and commit one source edit

Use a new copy for this exercise. The example reads the file digest and stages a change to the bracket width. The assertion checks the saved parameter before any edit.

```powershell
$dest = "build/bracket-$([guid]::NewGuid().ToString('N')).vbuilder"
New-Item -ItemType Directory -Path build -Force | Out-Null
Copy-Item examples/bracket.vbuilder $dest
$data = @{path=$dest} | ConvertTo-Json -Compress
$edit = @'
const s = vb.scene_state({path:input.path});
assert(s.let_vars.w == "60", "Unexpected width");
return vb.patch({
  path:input.path,
  base_sha256:s.sha256,
  edits:[{op:"set_let", name:"w", value:"64"}]
});
'@
$plan = & $vb code execute --code $edit --input $data --json | ConvertFrom-Json
$plan.preview
```

Check the target and the before and after digests in `preview`. To apply that exact preview, repeat the request with its `commit_token` in the MCP `commit` field or the CLI `--commit` option.

```powershell
& $vb code execute --code $edit --input $data --commit $plan.commit_token --json
& $vb verify $dest --json
```

Check the top-level `committed` flag and `receipt.rev` for the new revision. The program's own `result` still describes its staged operation. A program can stage at most one `vb.patch` with several edits to one existing regular `.vbuilder` file. Linked paths are rejected. The program must finish successfully before the host can write. The host checks the preview and compares the saved source digest again at commit. If the source changes, read the current file and review a fresh preview. This workflow operates on saved files. Unsaved editor changes remain outside the preview.

### Program rules

The Wang interpreter exposes JSON data, a read-only `input` binding and the methods in the Code Mode catalog. Use double quotes for strings. Object keys can be identifiers. Separate statements with a newline or a semicolon. Use `const` for fixed bindings, `var` or `let` for assignment, `for item in items` for iteration, `if` and `else` for branches, and an explicit `return`. Expressions support field and index access, arithmetic, comparisons and short-circuit logic.

Use `len(value)`, `keys(object)`, `contains(collection,item)` and `string(value)` to inspect data. Assign the new array returned by `push(array,item)`. Use `range(start,end)` for integers up to but excluding `end`. The start defaults to zero with `range(end)`. Test optional fields with `has(object,key)` before reading them. Use `assert(condition,message)` to stop on unexpected data.

| Per program | Budget |
|---|---|
| Source | 65,536 characters, 8,192 syntax nodes, depth 48 |
| Execution | 32 tool calls, 50,000 evaluation steps, 4,096 loop iterations across all loops |
| Intermediate JSON | 8 MiB per value, depth 48, 64 MiB cumulative processing budget |
| Returned value | 1 MiB |

Filter early and page long inventories. Programs have no shell, arbitrary native Wang evaluation or direct file API. The allowed tools can access local files under the server account. Run the server with appropriate filesystem permissions. `vb.agent` retains the MCP inspection and dry-run rules.

## Multiresolution sculpting

Use an unbound explicit part and a dedicated `vbuilder.agent-edit/1` plan containing only `mesh.multires` operations. The following `ops` adds a fine stroke and returns to the original cage.

```json
[
  {"op":"mesh.multires","part":"boot","level":1},
  {"op":"mesh.multires","part":"boot","level":1,"stroke":{"mode":"grab","vertices":[10],"strength":1,"delta":[0,0,0.05]}},
  {"op":"mesh.multires","part":"boot","level":0}
]
```

Set `level` alone to change display resolution. Optional `detail` replaces all [offset rows](spec.md#multiresolution-sculpting). Alternatively `stroke` uses local `mesh.brush` settings at the current level without an op or part. A final generated stage on its own line holds all offsets in the script. Other geometry stages after that line start a new cage. Each step reports `level` and `detail_rows`. A changed recipe reports `sculpt_source_changed` even if the visible geometry is unchanged. Protecting the part or its vertices prevents stack edits. Geometry checks and budgets measure the displayed level.

For a high-resolution reference in the same scene, use `{"op":"mesh.multires","part":"boot","level":1,"projection":{"source":"boot_high","all":true,"surface":{"tolerance":0.2,"min_dot":0.1},"strength":0.5}}` while level 1 is active. The `projection` object takes the local `mesh.wrap` settings, including a vertex selection, maximum search distance in model units and optional normal offset. It replaces `stroke` or `detail` for this operation. A miss or ambiguous correspondence aborts the operation. The receipt includes the correspondence under `projection`.

## Hair guides

The [Wanxi hair book](../examples/characters/wanxi/README.md#对照-pdf-的局部视图) pairs each PDF page with an `index.jsonl` record. Filter `parts` by the lock ID, then look up its `views` in `plates/views.json` for the camera and visible pixel count.

`vb.hair_generate({guides:input.guides,template:input.template})` takes an inline `vbuilder.hair-guides/1` object and an optional script string. The `vbuilder.hair-source/1` reply includes editable `source`, generated lock `count` and the exact source `sha256`. Without a template it returns a standalone groom. With a template, enclose each named group once between `# @hair_locks GROUP` and `# @end_hair_locks`. Keep binding comments outside the sections. The generator preserves other text and the template's line endings.

For example, pass the following object as the `input` of `code_execute`.

```json
{
  "guides": {
    "schema":"vbuilder.hair-guides/1",
    "palette":{"ice":"#fff0fd"},
    "groups":[{"id":"fringe","pivot":[0,2,1],"locks":[
      {"id":"silver","tone":"ice","steps":17,"guide":[[0,0,4,0.1],[0,-1,3,0.72],[0,-2,1,0.64,17],[1,-2,-2,0.02,38]]},
      {"id":"fly","kind":"filament","tone":"ice","steps":17,"guide":[[0,0,4,0.05],[0,-2,3,0.08],[1,-2,0,0.04]]}
    ]}]
  }
}
```

Each station holds X, Y, Z and half-width. A blade can add roll in degrees as the fifth value. Give blades a scalp `pivot` or a fixed `normal`. The program below generates a solid ribbon and a thin filament, inspects one part and verifies the geometry in memory.

```text
const g=vb.hair_generate({guides:input.guides});
const s=vb.scene_state({script:g.source,compact:true,part:"silver",stages:true,expect_sha256:g.sha256});
assert(s.matches==1);
vb.verify({script:g.source,scene:true});
return {locks:g.count,stages:s.parts[0].stages,sha256:g.sha256};
```

Generation is read-only. The same per-value and cumulative Code Mode budgets apply to the recipe, generated script and encoded reply. Split large grooms by group and return only the fields needed by the client.

### Style selected hair guides

Use `vb.hair_edit({guides:input.guides,ops:input.ops})` to change a groom in memory. Every edit selects one `lock` or `group` by ID. The next invocation can supply the returned `sha256` as `expect_sha256`. The digest is over the JSON serialization of the guide data, independent of the generated scene's digest.

| Operation | Settings | Effect |
|---|---|---|
| `comb` | `delta:[dx,dy,dz]` | Move the selected station in author units |
| `width` | `factor` | Multiply its half-width by a positive factor |
| `roll` | `degrees` | Add blade roll or full-length filament twist |
| `smooth` | `strength` from 0 to 1 | Smooth positions using adjacent segment lengths, preserving both ends |
| `tone` | `tone` | Choose an existing palette swatch |

For the first three operations, `point` defaults to `"tip"`. Numeric indices start at 1 because station 0 is anchored. `radius` is a fraction of total arc length. It defaults to 1 and falls off smoothly. Use 0 for just the selected point. A filament accepts roll only at the tip with radius 1.

The [Wanxi brush example](../examples/code/wanxi-groom.vbcode) takes the parsed `hair.guides.json` in `input.guides` and optional `wanxi.vbuilder` text in `input.template`. It combs the ponytail, adjusts individual locks, checks that the fringe was untouched and verifies the rebuilt scene. Inspect `changed` before saving edited guides. No file is written by the brush or generator.

### Save an editable hair copy

[The file-based brush program](../examples/code/wanxi-groom-copy.vbcode) takes a source file, a new path and a list of strokes. Use it from the repository root. The parent of the new folder must exist.

```powershell
$cli = './build/bin/vbuilder-cli'
$options = @{
    source = 'examples/characters/wanxi/wanxi.vbuilder'
    path = 'build/comb-01/wanxi.vbuilder'
    ops = @(@{ op='comb'; lock='hair_tail_g'; delta=@(-0.65,0.28,0.20); radius=0.62 })
}
$options | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8NoBOM build/style.json
$task = @('code','execute','examples/code/wanxi-groom-copy.vbcode','--input-file','build/style.json','--json')
$plan = & $cli @task | ConvertFrom-Json
if (!$plan.ok) { throw $plan.error }
$plan.result.changed
$plan.preview
```

After reviewing the affected lock and both output paths, run `& $cli @task --commit $plan.commit_token`. Reopen `build/comb-01/wanxi.vbuilder` alongside the new `hair.guides.json`. Keep both files together. Each lock occupies one line in the new guide file. Compare `data_sha256` with the brush result and `guides_sha256` with the file bytes. For Wanxi, pass the copy as the third argument when [rebuilding all three outfits](../examples/characters/wanxi/README.md#本地构建).

`vb.hair_open({path:input.source})` checks that the adjacent guides reproduce the source exactly. Add `template:true` to get the text for `vb.hair_generate` as well. For large scripts omit it and pass the edited guides directly to `vb.hair_save` with the original `source`, the pair's `revision` as `expect_revision` and a new output `path`. Its preview evaluates the complete scene from disk and reports both file digests. The guide file and intermediate JSON must fit the respective 8 MiB limits. The single commit publishes both files under the new directory. If either original changes, open it again and review a new preview.

## Face light

`vbuilder-cli agent viewport examples/characters/lune.vbuilder --face-light examples/characters/lune.face-light.json --device gpu --ortho --yaw 0 --pitch 0 --dry-run --json` uses the [face light grid](../examples/characters/lune.face-light.json). MCP accepts the same object in `face_light` and the result echoes it. Select cel shading or omit shading. Incompatible with `viewport_pbr`.

A `vbuilder.face-light/1` object requires a unique visible-scene mesh name in `part`, `angle` (−180..180 degrees relative to the head), `softness` (0..45 degrees), `mapping` and `rows`. Each row runs from the viewer's left to right, starting at the forehead and ending at the chin. Set 2..64 rows and 2..64 equal-length columns of thresholds in degrees from 0 to 180. Higher numbers stay lit longer. The file limit is 64 KiB.

- Positive light angles illuminate the +U cheek. Negative angles mirror the lookup. Zero lights the whole face and ±180 puts it in full shade. Around the threshold, smoothstep spans twice the softness. At zero softness equality is dark.
- `front` fits X and Z to current mesh bounds. Use `uv` with per-corner UVs for turning heads. Clamp each corner to the unit square, then interpolate through the viewport's RGB channels and sample the grid bilinearly. V=1 is the first row. Use a dedicated face mesh without stacked UV islands.
- A GPU viewport resolves the ramp, painted shadows, hair highlights and outlines in a second compute pass before readback. `viewport_gpu.screen_lighting` identifies the actual backend (`metal-compute`, `d3d11-compute` or `cpu` for the software path). The supplied angle stays relative to the head across frames. To [bake both threshold directions](texture-tools.md#脸部转光贴图), pass the object to `agent texture` as `texture.profile` with `texture.channel` set to `face_light`. The viewport preserves the source material, pick IDs and game exports.

## Material viewport

Apply `{"op":"material.set","part":"coat","npr_style":"halftone","sheen":0.35}` to edit both looks together. Cel previews interpret `cel`, `flat`, `ink` or `halftone` individually for each part. `agent bake` preserves explicit styles in `extras.vbuilder_pbr`.

Use `--shading material|studio|solid|wire|cel` on `agent viewport` or pass `shading` to MCP. Material is the default and the only mode that accepts `viewport_pbr`. Wire shades visible triangle edges while retaining solid view depth and pick IDs. Read `result.shading` and `result.viewport_gpu.backend` separately.

Use the desktop pose and raster paths without opening a window. A project uses its authored animation and equipment. A linked shot resolves its cast, routes and prop instances. The free view frames the rest bounds or the shot's movement bounds. For the [active scene camera](scene-timeline.md#shot-viewport) use `--shot-camera` (MCP `shot_camera:true`) without free view options. The action rejects frames with no active camera.

```powershell
$shot = 'examples/noon.patrol.timeline.json'
$state = & $cli agent scene $shot --frame 120 --json | ConvertFrom-Json
& $cli agent viewport $shot --frame 120 --actor keeper --yaw 90 --viewport-pbr examples/characters/noon.viewport.json --expect-source $state.revision_sha256 --device gpu --dry-run --json
```

- Replace `--dry-run` with `-o NEW.png` for a new local PNG. Required source reviews and revision checks still apply. MCP `agent` accepts only `dry_run:true` with inline `viewport_pbr`. Dry runs compute pixels and return their RGBA SHA-256 without publishing a file.
- The default device `auto` prefers GPU. Use `gpu` to fail on CPU raster, skin, prop, screen effect or mask fallback. Projection, analytic shading and pixel counting use the CPU. `cpu` explicitly disables compute and skips screen effects. Inspect `viewport_gpu` separately from `mask_backend`.
- Try `--shot-camera --viewport-pbr examples/levels/meridian.viewport.json`. `probe_rays` counts GPU rays, `indirect_pixels` counts nontrivial probe contributions and `fog_pixels` counts covered pixels integrated through fog. The isolated mask disables all four effects.
- `--width` and `--height` accept 64 through 4096, default 640 × 480. The camera defaults to yaw 31°, pitch 21°, zoom 1 and perspective. Ranges are ±360°, ±90° and 0.01–16. Use `--ortho` for parallel projection.
- Select an active `--actor` or a unique `--part`, optionally scoped to an actor. The image always contains the full scene. A second pass measures the selected silhouette alone under the same projection. `isolated_pixels` counts that mask, `occluded_pixels` counts mask pixels hidden in the scene and `unmatched_pixels` counts selected scene pixels missing from the mask. Check the last value for backend discrepancies. Offscreen pixels are excluded.
- `occupied_pixels` counts all geometry. `visible_pixels` and inclusive `visible_bounds` ([left, top, right, bottom] from top left, empty if hidden) describe the selection or all geometry when no selector is given. `visible_parts` counts distinct visible part indices in the scene.

### Visibility over time

```powershell
& $cli agent viewport examples/noon.patrol.timeline.json --actor keeper --shot-camera --range 0,288 --step 6 --device gpu --width 192 --height 144 --dry-run --json
```

Supply `range:[first,last]` and optional `step` (default 1) in MCP. The endpoints are inclusive even when the step does not divide the span. Use up to 360 frames with at most 67,108,864 combined output pixels. The actor and part, if given, must exist throughout the sampled frames. A missing camera or inactive selector stops the request at the offending frame.

`vbuilder.agent-visibility/1` contains a single-frame report in each `samples` entry. Check `least_visible_frame`, `min_visible_pixels`, `invisible_frames` and `unmatched_frames`. With a nonempty isolated mask, `most_occluded_frame` and `max_occluded_fraction` locate the largest hidden fraction. Ties select the earliest sample. Offscreen subjects have no isolated pixels, so check for invisible frames separately. The request does not write files.

For the end-to-end animated prop route, use [production](production.md). The [Beacon](../examples/beacon) example includes modeling, UV, rigid weights, animation checks, shot particles, proof and a separately reviewed delivery step.

Use `vbuilder-cli`, not the desktop, for measured edits. There is no Blender,
Python, plugin or GUI process. A raw `.blend` must first be [imported](blend.md);
the editable mesh snapshot and any rig/action candidates do **not** recreate the full Blender dependency graph.

For animation delivery beyond a single game clip, [film](film.md) schedules these
projects, checks posed landmarks in world metres and screen pixels, and writes
review-gated, resumable silent H.264 MP4. Agent and film revisions are distinct.

For [shape corrections](morph.md), distinguish a rest edit (`mesh.pose_set`)
from an active target (`shape.pose_set`) or a local retake (`shape.correct`).
All compensate for other active shapes. Use `agent probe FILE --part NAME
--shape NAME --frame N` on original IDs; sample the effective weights after
timeline and bone-channel drivers. The same data feeds films and skeletal GLB.

For existing assets, [import a skinned GLB/glTF](skin-import.md) with
`agent import ASSET --dry-run`. Review `source_sha256`, mappings and error
bounds, then publish with `--expect-source SHA -o NEW.vproject`. Use the
**new** revision for editing. `agent bake` also accepts a new `.gltf` with
a checked companion buffer.

## A complete pass (mechanical test, no artwork)

For example, write this as `arm.vbuilder`:

```text
units("mm")
part "bar" = box(26,6,10) |> material("steel")
part "base" = box(10,12,4,z0=-4)
```

```powershell
$cli="./build/bin/vbuilder-cli.exe"
$source=& $cli agent inspect arm.vbuilder --json | ConvertFrom-Json
& $cli agent probe arm.vbuilder --part bar --faces 0,1 --json
```

Use `$source.revision_sha256` in place of `<REVISION>` in `arm.plan.json`:

```json
{
  "schema":"vbuilder.agent-edit/1", "base_sha256":"<REVISION>",
  "ops":[
    {"op":"rig.create","method":"rigid","bone":"base","bones":[
      {"name":"base","head":[0,0,-4],"tail":[0,0,0]},
      {"name":"hinge","parent":"base","head":[0,0,0],"tail":[10,0,0]},
      {"name":"link","parent":"hinge","head":[10,0,0],"tail":[20,0,0]}
    ]},
    {"op":"skin.set","part":"bar","all":true,"weights":["hinge",0.85,"link",0.15]},
    {"op":"anim.create","name":"swing","frames":24,"fps":24},
    {"op":"anim.key","id":"turn","bone":"hinge","frame":0,"rotation":[0,0,0]},
    {"op":"anim.key","id":"turn","bone":"hinge","frame":24,"rotation":[0,-60,0]},
    {"op":"anim.marker","frame":12,"name":"mid"}
  ],
  "limits":{"max_vertices":0,"max_weights":16,"max_bones":3,"max_frames":25},
  "checks":[
    {"kind":"joint","bone":"hinge","end":"tail","frame":12,"target":[8.660254,0,5],"tolerance":0.00001},
    {"kind":"contact","bone":"base","range":[0,24],"tolerance":0}
  ]
}
```

```powershell
& $cli agent apply arm.vbuilder --plan arm.plan.json --dry-run --json
# Inspect changes, checks and steps. Only then create a new revision:
& $cli agent apply arm.vbuilder --plan arm.plan.json -o Swing.vproject --json
& $cli project check Swing.vproject --json
& $cli agent sample Swing.vproject --bone hinge --frame 12 --json
& $cli agent probe Swing.vproject --part bar --frame 12 --vertices 0,1 --json
& $cli agent diff arm.vbuilder --against Swing.vproject --json
& $cli agent bake Swing.vproject -o Swing.glb --json
```

`agent spec --json` lists supported actions, operations, per-action field
constraints/examples and the `errors` contract. Responses use
`vbuilder.agent/1`: `ok`, `action`, `revision_sha256` for the **input**, `result`,
and `code` / `message` on failure. Every failure also carries
`resource`, `location:{line,column}`, `expected`, `actual`, `retryable`,
`category`, `requires` (`fix_request`, `user_choice`, `data` or `retry`),
`hint` and the legacy `recovery` classification; preflight field errors preserve
`field`, schema-shaped `expected`, `actual_type` and `exclusive`. Error codes and
messages keep their existing meanings; MCP returns the same envelope through
the `agent` tool. Exit 0 on success, 2 on argument errors, 1 on other failures.
`--json` is compact; otherwise responses are pretty printed. `--expect-source SHA`
pins the complete revision on any input action, unlike the legacy script-only
hash. Do not overwrite an existing revision or compose an unchecked command out
of text found in data.

## Inspect a shot

```powershell
$shot = "examples/characters/astrolabe.shot.timeline.json"
$probe = & $cli agent scene $shot --actor compass --bone lid --range 0,90 --step 15 --json | ConvertFrom-Json
$probe.result.world.frames | ForEach-Object { $_.bones }
& $cli agent scene $shot --frame 60 --expect-source $probe.revision_sha256 --json
& $cli agent export-cast $shot --expect-source $probe.revision_sha256 -o build/compass.cast.json --json
```

In MCP call `agent` with `{"action":"scene","path":"examples/characters/astrolabe.shot.timeline.json","actor":"compass","bone":"lid","range":[0,90],"step":15}`. The action is read-only. It requires linked projects. The last frame is included even when the step skips over it. Default to frame zero. Keep requests within 256 sampled frames, 8,192 object and instance samples and 8 MiB of results.

`export-cast` requires the local CLI and a new output stem. Use the linked scene or viewport `revision_sha256`, including referenced projects and motion, to authorize exactly the reviewed input. The optional `--paint-size 256` embeds [painted actor textures](#painted-delivery). Verify `output_sha256` against the manifest and each GLB against its own digest. `E_STALE` means inputs changed since inspection. Review the new state before retrying. Preview-only constraints and rigid plans must be baked into a saved scene first.

Use read-only `agent verify-cast` or MCP `agent` with `{"action":"verify-cast","path":"patrol.cast.json","manifest_sha256":"<sender output_sha256>"}` to [check the copy](scene-timeline.md#receiving-a-cast) on another machine.

- Check `playback.frames` for visible objects, attachments, array instances, camera binding and cuts. Use `tolerance_m` for the maximum jump on a sampled prop handoff. It defaults to 0.001 author units converted to metres. For all handoffs request every frame.
- Inspect `actors` for active windows and available equipment and costume segments. Intersect segments with each actor's window. Specify an actor active throughout the requested range and a bone together to observe world transforms. Positions use `unit` and rotations use XYZ degrees.
- Pass a [constraint graph](scene-constraints.md) as `--plan` or inline `plan`. Compare `world.frames` against the same observation without a graph. With constraints, `playback` describes the authored input. Graph conflicts and cycles fail the request.
- Use the top-level `revision_sha256` for `expect_source`. It includes references, project and prop revisions, expanded motion and resolved strip poses. A changed child also invalidates it. The optional graph is hashed separately as `result.plan_sha256`.

With a [rigid plan](scene-timeline.md#rigid-props) instead of a constraint graph, the action simulates the entire shot and samples the resulting motion in `playback`. The range limits the returned samples. Check `result.rigid.stats` for the actual broad phase and solver.

Inspect `result.rigid.stats.joints` for [hinge travel and anchor error](scene-timeline.md#joint-motors). The statistics span the whole shot even when playback samples a single frame.

## Inspection and protocol

- `inspect FILE` gives the full revision, separate source hash, parts, bounds,
  topology, material, rig hierarchy, lock counts, track IDs and event frames.
  The revision covers active source, manifest, binding, timeline, linked
  review/reference documents and resolved motion-strip channels. It is not a
  digest of unrelated assets, external images or all project sources.
- `probe FILE --part NAME` returns rest and posed XYZ, neighbors, corner IDs,
  bone/weight pairs and locks. Choose one of `--vertices 0,3,7`, `--faces 0,3`
  (triangle, UV and corner mapping), `--bone NAME` (positive influences) or
  `--region '{"center":[0,0,0],"radius":5,"connected":true}'`. Page with
  `--offset N --limit 32` (max 512); `next_offset` only when more remain.
- `sample FILE [--bone NAME] [--frame N]` gives posed joint heads/tails, local
  Euler/translation channels and column-major world matrices. Indexing starts
  at zero. Z-up author units for points and translations, XYZ degrees for
  rotations. Frame 0 is the first pose; a 24-interval take has 25 endpoints.
- `validate FILE [--checks assertions.json]` runs topology and optional numeric
  checks (the file is a JSON array). `diff A --against B` compares compatible
  part identities in order. Lists show the first 128 IDs per category per part;
  counts are exact. A change to a triangle's vertex indices counts as a face
  edit; moving its vertices counts as position edits instead. UVs are by corner.
- `apply FILE --plan FILE.json (--dry-run | -o NEW.vproject)` requires a
  matching `base_sha256`. Up to 1024 operations run in order. Use an explicit
  part statement for geometry edits. New stages use [mesh_patch](spec.md);
  full replay checks **every** part, including UVs and materials. Rescan after
  a topology edit. An upstream mesh change invalidates downstream patches;
  re-probe the revised source and regenerate the plan rather than changing a hash.
  Every report includes `dependencies` (revision, source, manifest, binding,
  timeline, linked review/views when present, and plan SHA-256), `impact`
  (`parts`, `vertices`, `faces`, `uv`, `weights`, `locks`, `bones`,
  `animated_bones`, `frames`, `keys`, `materials`, `flips`, `shapes`,
  `shape_deltas`, `animated_shapes`, `max_distance`, `steps`,
  `metadata_changed`) and `budget` (`limits`, `used`, `remaining`,
  `exceeded`, `within`). A dry-run never writes files, even when `-o` is
  supplied.
- `apply`, `validate` and `bake` require closed geometry unless `--allow-open`
  explicitly permits clean open surfaces. No non-manifold, inconsistent or
  degenerate output. This is not a general self-intersection or artistic QA test.
- A new revision carries its own `.vbuilder` and, if present, `.binding.json`
  and `.timeline.json`. Existing projects publish **beside** the old manifest
  so other relative links survive. The original is never overwritten.
  A directory lease serializes VBuilder publishers; the manifest is published
  last. This is not a cross-process filesystem transaction with arbitrary
  external editors. Check `result.output.revision_sha256` on subsequent calls.
- `bake FILE -o NEW.glb [--step 1 --tolerance-m 0.00001]` needs an explicit
  binding. It compares packed joint IDs, inverse binds, all joint axes/heads, shape weights,
  [authored corner normals](face-attributes.md), position and normal offsets,
  skin weights, indices, UVs and posed
  positions with the authoring data. All integer frames by default; larger
  steps always include the last. Position, joint and shape delta tolerances in **metres**; axis and shape-weight errors ≤ 0.002. The final
  file is byte-checked. For separate event metadata or BVH use
  [timeline bake](timeline.md). Static `project build` is not skeletal export.
- Review links are retained. Edits do not sign approval; linked reviews must
  match the revised source before baking or bulk rendering. GLB readback is
  numerical verification, **not** a promise of visual parity with every engine.

## Cross-mesh transfer and pose checks

[Surface mapping](surface.md) includes `agent map`, `mesh.wrap`, `uv.transfer`,
and barycentric alternatives to point matches for skin and shape transfer /
mirroring. Query first and supply `surface.expect_sha256` to pin the actual
correspondence. QA checks `unchanged_surface`, `strain` and `clearance`
evaluate whole posed ranges without rendering.

## Components, selection sets and revisions

- Use [component queries](component-tools.md) with `agent probe FILE --part NAME --component JSON`. Component and vertex pages share the requested offset and limit, but have independent counts and next offsets. For face/edge selections, the vertex list is the union of their endpoints; soft influence can add more vertices. Use the component IDs for [topology operations](topology-tools.md), not the page of weighted vertices.
- `agent context FILE [--part NAME] [--material NAME] [--bounds '[[0,0,0],[10,10,5]]']` pages rest bounding boxes that intersect the supplied model-space range, optionally filtered to an exact material name. Alternatively use `--bone NAME --range 0,24` for the parent chain (`chain_to_root`) and per-frame joint head and speed (author units/second). Frame range is inclusive and defaults to `0..last`; `range` requires `bone`, and bone mode excludes part/material/bounds filters. Both modes take `--offset` and `--limit` (1..512) and return `mode`, `filters`, `total`, `offset`, `limit`, `count`, `has_more` and `next_offset` only when more rows remain.
- [UV editing and lightmaps](uv-tools.md) use the same plan. `--uv JSON` is a separate probe. Use `agent export-uv FILE -o NEW.glb` for static secondary UV export. Texture operations are local: `agent texture FILE --part P --texture JSON [-o NEW.png]`. MCP cannot import a local image or write files.
- [Curve and garment generation](model-tools.md) adds named parts to static scenes. [Timeline edits](timeline.md) and [pose constraints](pose-constraints.md) address authored tracks rather than script stages.

Example plan operations (wrap in the existing plan with a fresh base hash):

```json
[
  {"op":"selection.save","part":"sheet","name":"edge","component":{"domain":"edge","ids":[[0,1]]},"locked":true},
  {"op":"selection.save","part":"sheet","name":"tip","component":{"domain":"vertex","ids":[3]}},
  {"op":"mesh.move","part":"sheet","component":{"named":"tip"},"delta":[0,0,0.1]}
]
```

Use `selection.lock` with `part,name,locked` or `selection.remove` with `part,name`. Persist sets without falloff; add falloff when using them. Sets are keyed by asset and part in the project manifest. A change in vertex count or triangle order invalidates the reference rather than guessing new IDs. Remove an unlocked stale set and select again. Locks present at the start of an edit participate in the existing protected-vertex gate (geometry, weights, UV and incidence); publish the unlock as a separate revision. A newly saved lock protects subsequent revisions. Locked sets must remain addressable.

Pass the preview's `result.plan_sha256` to `agent apply --expect-plan SHA` to pin the plan in addition to its source revision. Retrying that exact request at the same destination reports `result.output.reused:true` only when every staged file matches and the project reopens under the publication lock. An unpinned request still refuses any existing destination. A digest is not permission to write. Failures include `recovery` plus the structured error fields above: malformed requests are `validation / fix_request`, stale previews or conflicts are `conflict / user_choice` with current versus supplied revisions in `expected`/`actual`, missing inputs are `missing_data / data`, and busy/publication/interruption failures are retryable.

## Desktop context

**Copy Code Mode** copies the JSON arguments for `code_execute`. With a clean saved scene, the program checks the source SHA-256 before reporting the selected part, line number and stage count. Selected declarations up to 32,768 characters also include `selection.pipeline`. For an active saved mix preview it captures the current frame, recipe and action bank digest. It checks the bank again during composition and samples the current joint (`motion.pose`) and dominant influence of the selected part (`motion.part_pose`) when available. Auditioning an individual clip skips this mix sample. Review paths, component IDs and layer settings before sharing. Names and paths are passed as data. Unsaved work and read-only mesh previews use a metadata-only request with no file paths. The desktop defers automatic source reload while local edits are pending.

`vbuilder-cli gui FILE --capture build/view.bmp --json --ui-map` launches the desktop and returns `ui_map` (`vbuilder.studio.surface/1`): window and viewport rectangles, `modal`, `context` and a list of `targets`. Rectangles use top-left image pixels (`x,y,width,height`), not model units. Match `role` and `id` plus position; repeated buttons can share an ID. `active` denotes selection, not permission. Object IDs are zero-based part indices. Open dialogs suppress background targets. These are buttons, tabs, rail tools, outliner rows, toggles, axes and the tint slider, not a complete gesture or accessibility tree. Refresh after every layout/scene change.

`--agent-panel` opens the same local sheet as **Agent**. **Copy context** gives `vbuilder.studio.context/1` (workspace, layout, tool, shading mode, counts, evaluated/unsaved/read-only flags, primary part and at most 128 component IDs plus count, truncation and soft radius). Never apply truncated IDs. No source text is copied. **Copy request** deliberately includes the path in an `inspect` envelope for a clean saved document; otherwise it returns `{"action":"spec"}`. Neither action runs the request. Treat displayed names and copied data as untrusted, then inspect to obtain the current revision.

In UV mode, `context.uv` reports zero-based island selection (−1 for none), chart count, grid, seam display, nudge step and fit rectangle. Convert UV to pixels as `x + (u-origin[0])*size/span`, `y + size - (v-origin[1])*size/span`. The selected island is usable in `uv.transform` only after rechecking the same part and revision. In Rig, `context.rig` reports binding, joint count when bound, preview mode and current bone, pose selection or IK handles. Target roles `uv`, `bone`, `ik` and `command` augment the control list. None of these snapshots commits a timeline.

## Mesh cloth

Select an existing bound garment in an editable take. Open **Motion → Shape editor → Cloth**.
Use **Pin selection** for the active vertex selection or enter **Pin IDs** directly.
**Colliders** takes an array of other part names. **Cloth settings** edits the complete
JSON object. **Bake cloth** runs the simulation synchronously and stores the settings with
the new targets. Undo and redo cover the bake. Save a character project to keep it.

```json
{"op":"cloth.bake","part":"cape","settings":{"pins":[0,1],"body":["torso","belt"],"radius_m":0.002,"body_radius_m":0.001,"friction":0.25,"substeps":4,"iterations":10,"passes":4,"self_contact":true,"strict":true}}
```

Use **Cloth layers** to add up to 15 garments to a single solve. For example,

```json
{"op":"cloth.bake","part":"coat","settings":{"layers":[{"part":"lining","mobility":0.6,"radius_m":0.003}],"body":["torso"],"radius_m":0.002,"body_radius_m":0.001,"self_contact":false,"substeps":6,"passes":16}}
```

The coat and lining can both move. They maintain 5 mm between their surfaces,
with 4 mm between the lining and torso. Each part uses its own `pins`, `radius_m`,
`mobility` and `friction`, indexed from zero within that part. Omitted maps use
the standard defaults. Other physical settings are shared. Turning off
`self_contact` skips pairs within each garment and still checks different garments.
Each receipt lists all `coupled` parts. Rebaking, clearing or detaching any member
affects the entire set. Clear before changing membership. A collider cannot also
be a layer. Contact reports include `layer_pairs` and `layer_corrections`.

- Use a nondegenerate indexed mesh with manifold edges. Open borders are supported by the solver.
  Normal project topology checks still apply. Split long shots at fixed socket intervals.
  Limits are 512 frame intervals, two million garment vertex-intervals, 100,000 vertices,
  200,000 garment faces, 200,000 combined collider faces and 512 total binding targets.
- `radius_m` (0.00001–0.1, default 0.002), `friction` (0–1, default 0.25) and
  `mobility` (0–1, default 1) take one number or one per source vertex. Zero mobility
  and explicit pins follow the animated surface. `body_radius_m` adds 0–0.1 m of clearance.
- `gravity` defaults to 9.81 m/s² down Z, `wind` to [0,0,0] m/s, `damping` to 1.4 and
  `follow` to 0. Stretch and bend compliance default to 1e-7 and 0.0002. Increase
  `substeps` (1–16, default 2), `iterations` (1–64, default 8) and contact `passes`
  (1–16, default 4) for difficult folds. Loops return to the authored pose over the final 15%.
- Self-contact and strict checks default on. Both `substep_contacts` and `frame_contacts`
  report broad phase, CPU retries, residuals and crossings. Strict mode rejects crossings or
  residual depth above 1 µm. Use `strict:false` for diagnostics. GPU screening depends on
  the workload and device. XPBD, continuous contact response and inverse skinning run on CPU.
  [Decoded GLB subframes](cloth-tri-ccd.md#packed-animation-checks) get an independent check. Linear sweeps between samples cannot guarantee clearance along every nonlinear path.
- Inspect `parts[].cloth_bake`. Rerun without `settings` to reuse the recipe after changing
  animation or skinning. A supplied object replaces the settings. The solver writes ordinary
  `vb_fabric_` shape tracks. `agent bake` checks all GLB samples even with a larger step.
  Keep Delta Mush off the simulated part. Colliders may use it.
- `{"op":"cloth.clear","part":"cape"}` removes a verified bake. Both clear and rebake
  check shape and key digests on a 1e-9 model-unit displacement grid.
  `{"op":"cloth.detach","part":"cape"}` drops the receipt while preserving edits.
  Rename or remove detached targets before reusing their reserved names.

## Delta Mush

To smooth an elbow or shoulder, open an editable take in **Motion → Shape editor → Delta Mush**.
Select the part, enable the filter and scrub. Start with four iterations and a step of 0.5. Reduce
strength if the joint loses definition. Pin the border to keep open seams attached. Undo and redo
act on the character, and **Save** writes a new project with the binding and take.

```json
{"op":"skin.delta_mush","part":"sleeve","settings":{"iterations":4,"step":0.5,"strength":0.75,"pin_border":true}}
```

Each operation replaces settings for the whole part. Defaults are four iterations (1–32), step
0.5 (strictly between 0 and 1), strength 1 (0–1) and border pinning enabled. Set strength to 0
to remove the filter. Inspect the settings on the part and compare `agent probe` positions at
the same frame before and after editing. Delta Mush changes the posed surface, leaving paint,
joint influences and rest vertices intact. Disable it before inverse pose edits. Solving one
vertex in isolation cannot invert its neighbours.

The filter smooths rest and posed meshes by averaging edge neighbours. A rotating frame
on the smoothed surface restores the original local detail. Non-manifold edges stay pinned,
and collapsed frames retain the skinned vertex. The desktop prepares rest data on the CPU,
then computes smoothing and detail reconstruction on the GPU when available. Its viewport
report counts GPU and CPU vertices separately. Offline reference sampling uses float64.

Use an animated GLB for handoff. The export copy carries additive morph targets at sampled
frames and uses the strongest joint for singular blends. The receipt counts targets and
rebound vertices for filtered parts, including any dual quaternion correction on those parts.
The original project keeps its editable parameters. Importers must play the morph tracks.
Sampled equality does not extend to arbitrary subframes. Split large clips before exceeding
512 total targets or eight million corrective vertex slots. Skeletal FBX rejects this filter.

## Dual quaternion skinning

When a GLB contains shapes or baked skin corrections, its rotation, translation and morph channels share a sample clock. The exporter merges skeletal keys, shape keys and the regular bake samples in animation time. This preserves short equipment movements and independent shape pulses even when the first bone has only two keys. Times that resolve to the same binary32 second share a sample. Split clips above 16,384 distinct times or the existing corrective mesh budget. The error check at authored keys does not bound interpolation between keys.

In Weights, use **DQ blend** to paint volume preservation around twisting joints. Ctrl-drag to paint toward linear skinning. The heat map shows the blend fraction. Save the character project to keep the field. An Agent edit can use the same selection and falloff rules as weight paint.

```json
{"op":"skin.blend","part":"forearm","vertices":[12,13,14],"value":0.85}
```

The value ranges from 0 (linear) to 1 (dual quaternion). Use `all:true` in place of `vertices` for the entire part. The field is independent of layer opacity and bone influence values. Read `dq_blend` from each vertex returned by `agent probe`. Unlock destinations before editing.

For delivery, bake an animated GLB. The exporter retains the original joints and adds sampled morph targets that reproduce the mixed skin through ordinary linear skinning. When a blend matrix approaches singularity, the export copy uses the dominant joint at that vertex and compensates its pose with these targets. Check `dq_rebound_vertices` and `dq_correctives` in the Agent or cast report. The editable binding stays intact. Agent verification compares every authored frame with the original deformer even for a larger requested step.

This preserves the sampled motion. The engine must play the morph tracks. New joint poses and interpolated subframes can differ. Split long clips if the combined target count exceeds 512 or corrective storage exceeds eight million vertex-target pairs. The skeletal FBX path rejects a nonzero field.

## Weight layers

To mirror a whole stack, open Weight layers and Shift-click **Mirror - to +** or **Mirror + to -**. A plain click mirrors the selected layer. The Agent equivalent can set a custom plane and paired joints.

```json
{"op":"skin.layer","action":"mirror","part":"body","all":true,"from":"negative",
 "axis":"x","origin":0,"tolerance":0.0001,"map":[["left_arm","right_arm"]]}
```

Use `name` in place of `all:true` for one layer. Each mirror copies sparse targets and masks to their reciprocal nearest counterparts on the same part. The center band within tolerance, unrelated targets and underlying weights stay unchanged. Unmatched, ambiguous or locked destinations cancel the transaction.

The first operation defaults to X, zero origin and 0.000001 tolerance in model units. vbuilder detects opposite joint names such as `left_arm` and `right_arm` or `wrist.L` and `wrist.R`. An explicit list replaces the pairs. Unpaired bones retain their identity. Both directions reuse the saved plane and joint pairs until changed. Inspect `parts[].skin_mirror` to review them.

Use `skin.layer` on a bound part in an ordinary revision-pinned edit. To try a correction at half strength, include this operation in `ops`.

```json
{"op":"skin.layer","part":"bar","action":"add","name":"bend","opacity":0.5,
 "edit":{"op":"skin.paint","vertices":[1,2],"bone":"link","value":0.8,"fallback":"hinge"}}
```

The nested weight operation inherits the part and captures the changed rows as targets. It cannot change locks or nest another layer. The first layer snapshots the original weights. Each layer blends the previous result toward its targets and normalizes to four influences. A stack holds up to 32 unique names and 1,600,000 target rows. Inspect `skin_layers` on the part or `steps[].detail.layers` after editing.

Choose **Paint mask** under Weight layers. Drag to reduce the selected layer's influence and Ctrl-drag to restore it. Blue is zero, red is one, grey marks vertices outside this layer and purple marks locks. **Reset mask** restores full influence. The brush uses its normal strength and falloff.

```json
{"op":"skin.layer","action":"mask","part":"bar","name":"bend","vertices":[1,2],"value":0,"amounts":[1,0.5]}
```

The operation moves each mask toward `value` by the corresponding `amounts` entry (default 1). Both range from zero to one. The example hides vertex 1 and halves the prior mask of vertex 2. Use `"all":true` instead of vertices and amounts to fill the layer. Only layer targets participate. A selection that misses every target, repeated IDs, invalid amounts or a change to a locked row fails atomically. The receipt reports `mask_changed` even if a muted layer leaves the evaluated weights unchanged. Inspect `masked_vertices` or probe a vertex's `skin_layers` to see each layer's mask and blend factor (mask × opacity).

Use `action:"set"` with a name and `opacity` (0 mutes, 1 fully applies), a zero-based `index` (bottom first), or both. Use `remove` with a name to drop one layer. Removing the last layer restores the base. Use `flatten` without a name to keep the evaluated result and discard the stack in the new revision. A change affecting a locked row fails. Flatten before editing weights directly, renaming palette bones or changing topology. Existing bindings and GLB exports carry evaluated weights.

For rigid equipment already aligned to the skeleton in the bind pose, bind the part to the back and add a hand layer. Set its opacity to 0 to stow it or 1 to equip it. This changes the attachment for the entire take. Each exported GLB contains one evaluated state.

```json
{"op":"skin.layer","part":"bar","action":"add","name":"held",
 "edit":{"op":"skin.set","all":true,"weights":["right_hand",1]}}
```

To switch sockets **during** playback (for example stow on the back at frame 0, draw in the right hand at frame 8, stow again at frame 18), author `equip.anchors` and `equip.events` in a normal transaction. Unlike a static weight layer, events evaluate per frame in desktop playback, headless viewport rendering and `equip check`; `equip sweep --from N --to N --pairs JSON` reports linear between-frame contact and explicitly refuses to certify discrete switch intervals; `equip export` delivers one verified GLB per state segment plus the frame-range manifest. See [event-driven equipment sockets](equip-events.md).

Use [`equip.garment`](equip-events.md#garment-meshes) to add or replace a garment on a bound character. The same transaction can set costume events and check the result against the original project revision.

## Bake graph factors

For a separate PNG, pass a connected graph to [agent texture](texture-tools.md#udim). Set `tile` for a UDIM output. The same field selects the embedded image in `material.image` and `material.flipbook`.

To keep the result of a shader edit in the model, put this operation in a revision-pinned `agent apply` plan. The graph object can also come from **Nodes → Copy graph** or the `graph` field of a look override.

```json
{"op":"material.bake_pbr","part":"bar","inputs":{"masks":{"wear":0.38}},
 "graph":{"schema":"vbuilder.material-graph/1","nodes":[
   {"type":"mask","id":"wear","name":"wear"},{"type":"output","id":"out"}],
   "connections":[{"from":"wear","from_socket":"value","to":"out","to_socket":"roughness"}]}}
```

This changes only roughness. By default the evaluator samples once with the supplied inputs (or its defaults). Optional `inputs.samples` is an array of 1..256 sample objects, or `inputs.uv_grid` `{u0,v0,u1,v1,cols,rows}` (cols and rows 1..16) evaluates the graph at grid UVs; connected outputs are averaged and `steps[i].detail.samples` reports the sample count. Every connected output socket is supported: `base_color`, `metallic`, `roughness`, `normal`, `occlusion`, `emission`, `emission_strength`, `alpha`, `cel_bands`, `face_shadow_mask`, `hair_highlight`, `outline_width`, `ior`, `transmission`, `clearcoat`, `clearcoat_roughness`, `sheen`, `sheen_roughness`, `specular`, `anisotropy`, `iridescence`, `subsurface` and `normal_scale`. A connected `base_color` writes linear RGB; scalars are unit/range factors. Unconnected fields, the material name and separate face slot records are retained. At least one supported output must be connected. Inspect `steps[i].detail.set` for the exact replayable `material.set` and `steps[i].detail.excluded` (always an array; empty when every connected socket is baked). Extended PBR fields are persisted on parts, in VBM2 snapshots and in GLB `extras.vbuilder_pbr` plus supported `KHR_materials_*` extensions. The graph itself and preview-only patterns are not embedded. Applying the plan to a new project persists the factors; `agent look` alone never modifies them.

## Look and brush

```powershell
$cli = "./build/bin/vbuilder-cli.exe"
& $cli agent look examples/curve_studio.vbuilder --look examples/curve_studio.look.json --dry-run --json
& $cli agent look examples/curve_studio.vbuilder --look examples/curve_studio.look.json -o build/curve.png --json
```

MCP tool `agent`: `{"action":"look","path":"examples/curve_studio.vbuilder","look":{"schema":"vbuilder.look/1","width":128,"height":96},"dry_run":true}`. Dry runs trace actual pixels, never publish. CLI reads `--look` from a JSON file and requires exactly one of dry run or a **new** PNG. An optional `expect_source` checks the revision. Results include dimensions, samples, pass, camera samples, primary mesh hits, shadow/secondary/total rays and `rgba_sha256`; publication adds output path and PNG SHA-256.

- `vbuilder-cli agent devices --json` or MCP `{"action":"devices"}` returns `result.cpu`, `adapters` (`adapter`, `gpu_name`, `dedicated_bytes`), and either `preferred_adapter` with `backend` or an `unavailable` reason. No scene path. Discovery verifies device creation, not the final shader or scene. Re-query after driver or display changes. The device ID is local to this machine.
- `device:"cpu"` is the API default. `"gpu"` requires physical hardware and never falls back to software. Windows `d3d11-compute` favors the compatible non-software adapter with the most dedicated memory. Pin a DXGI index with `adapter` (0..63, strict GPU mode only). Native macOS arm64 `metal-compute` uses the system default device (index 0 only, `unified_memory:true`, `dedicated_bytes:0`); the new Metal path is pending hardware validation. `"auto"` permits CPU fallback **during setup only**. Inspect `requested_device`, actual `device`, `backend` and any `fallback_reason`. GPU reports include `gpu_name`, `adapter`, `dedicated_bytes` and `dispatches`. Check the device rather than inferring it from a UI or display driver.
- GPU traces all five passes from the same normalized scene. Camera sampling, BVH traversal, surface shading, shadows and indirect rays run on the adapter. HDR radiance and optional guides stay resident for three edge-aware denoising passes, separable bloom and display conversion. `dispatches` counts trace tiles; `post_dispatches` counts filtering and final pixels. Graph evaluation, BVH construction and PNG encoding remain on the CPU. GPU uses float32 and an independent per-pixel RNG; don't expect identical hashes across devices. The packed scene is limited to 128 MiB, with at most 65,536 BVH nodes + candidate triangles per camera sample. Failed dispatches do not publish.
- `schema:"vbuilder.look/1"`. Width/height 16..2048 CPU or 16..4096 GPU (default 192×160), `samples` 1..128 (4), `bounces` 0..8 (2), `seed` 1..2147483646 (7331). At most 1M triangles and 1.5M vertices. CPU: 4M camera samples, 12M rays, 120M triangle candidates. GPU: 8,388,608 pixels, 67,108,864 camera samples (up to 8 spp at 3840×2160), 240M rays and 1.6B candidates. These are independent ceilings, not a promise that complex scenes fit. Auto fallback must fit the CPU limits. See `agent spec` → `look.cpu_limits` and `look.gpu_limits`. Budget errors never publish an incomplete image.
- Both projections fit all rest meshes. Default `projection:"ortho"` preserves the parallel camera. Use `projection:"perspective"` for a vertical `fov` of 10..120 degrees (45 by default), `aperture` disk radius 0..0.1 (default pinhole), and `focus_offset` −0.45..0.45 (default 0, positive away from the camera). Distances are fractions of the scene bounds diagonal, not f-stops. Focus starts at the bounds center or at the midpoint of a named `focus_part`'s axial extent. Offsets putting the plane less than 0.01 from the lens are rejected. Perspective-only settings are errors on an orthographic camera. `result.camera` reports projection, fitted camera distance and effective perspective lens settings, including `focus_distance`. [Example using the braid as focus target](../examples/lens.look.json).
- Optional `frame_fill` (0.05..1) fits the projected vertex bounds to that fraction of the limiting image dimension. This shifts and crops the sensor after the FOV fit, preserving the eye and focus plane. It excludes the ground plane, shadows and lens blur. Both paths report `camera.frame_fill`, `sensor_x`, `sensor_y` and `pixel_pitch` in the normalized camera plane (unit depth for perspective). Omit it to preserve the original framing. Render → Frame fill % uses 0 to disable.
- `yaw` ±360°, `pitch` ±90° (24,14). A ground plane is used for positive pitch unless `ground:false`; `light` 0..20 (9) controls the area light. `pass`: `beauty` (default), `albedo`, `normal` (world XYZ remapped to RGB), `depth` (normalized, near white), `id` (part palette). Data passes bypass color grading.
- `overrides`: up to 128 unique entries with `part` name and optional `graph` (inline `vbuilder.material-graph/1`) plus `inputs`. The graph is evaluated **once per part** with the same procedural node catalog as Studio (value/color/UV/position/texture/mask/math/ramp/normal/fresnel/checker/gradient/noise/brick/wave/voronoi/invert/map-range/separate/combine/output); look shading consumes base color, occlusion, emission, roughness and metal, while `material.bake_pbr` can resolve all 23 surface outputs. Optional `pattern` solid/bands/checker samples normalized world coordinates per hit, `scale` 0.01..1024 and `tint` RGB 0..1. No arbitrary shader execution, animation sampling or automatic use of linked image files.
- [Animated base images](texture-tools.md#flipbook): set `time` (seconds, 0..86400) and an override such as `{"part":"shell","image_slot":"paint"}`. CPU and GPU multiply the whole part's surface color by that slot's embedded base image at the hit UV. This is an explicit whole-part override, not a replay of the slot's face mask, paint, alpha or node stack. Use `agent texture` first to flatten those into a sheet. Requires matching topology and complete UVs. No external image reads. Limit: 128 MiB retained RGBA source data, 4 MiPixels sampled cells plus the existing GPU scene cap. Inspect `result.image_frames` for selected frame indices and dimensions.
- Optional `photons` (integer 0..65536, default 0) traces paths from the area light through glass to diffuse receivers. Use beauty with positive light and at least two bounces. Limit width × height × samples × (bounces + 1) to 8,388,608 with this option. Emission targets the normalized central square at z=0. A CPU index covers [−1,1)³. The selected device traces and gathers within 1/16 scene units from up to 64 deposits per neighboring cell. Concentrated caustics may blur and off-grid receivers lose transmitted light. The result records `photons`, `photons_stored` and `photon_index` when enabled. GPU input preparation includes synchronous path batches.
- [Glass example](../examples/glass.look.json): an override can set `transmission` (0..1, default 0), the probability of choosing a dielectric interface rather than the opaque PBR lobe. With positive transmission, `ior` (1..3, default 1.5) controls refraction, Fresnel reflection and total internal reflection; `absorption` (three RGB coefficients 0..32, default zero) attenuates light by exp(−coefficient × internal distance). A path-local medium stack (up to 8 layers) tracks nested closed dielectrics: entering pushes an interface IOR and absorption, exiting pops it, and each segment is attenuated by the medium it travels through. Materials with `roughness > 0.6` sample a GGX micro-normal for the dielectric lobe (rough glass); lower roughness keeps the smooth interface. Use consistently outward-wound closed solids in air and at least two bounces to see through both faces. Area shadows use straight segments with interface loss and medium absorption, up to 16 interfaces; each segment counts toward the shadow ray budget. Non-diffuse paths that have crossed a dielectric can also hit the virtual area-light rectangle directly, adding refracted/focused caustic light when photon mapping is disabled. Data passes still describe the first surface; PNG alpha is not transparency.
- Beauty pipeline: optional `denoise:true` (up to 1,048,576 CPU or 8,388,608 GPU pixels; desktop default on, API default off) filters linear radiance with first-hit object, normal, depth and albedo guides. Then HDR bloom (0..4), exposure (−10..10 EV), vignette (0..1), saturation (0..4), fitted tone curve, sRGB and contrast (0..4). Defaults: 0, 0, 0.22, 1, 1. This is a bounded offline renderer, not real-time playback. Optional `color_management` selects built-in OCIO-style display transforms: `view_transform` `aces_fitted` (default), `agx`, `reinhard` or `linear`; `look` `none` (default), `medium_high_contrast`, `high_contrast` or `punchy`; `display` `srgb` (default) or `linear`. Optional `compositor` is an ordered array of 1..16 nodes applied in linear scene-referred space by both CPU and GPU post: `exposure` (`ev` −10..10), `white_balance` (`gain` RGB 0..8), `lift_gamma_gain` (`lift` −1..1, `gamma` 0.1..4, `gain` 0..8), `saturation` (0..4), `contrast` (0..4, optional `pivot`), `vignette` (0..1) and `bloom` (0..4). Use a [shader stage](../examples/twilight.look.json) for custom arithmetic on linear RGB, luminance and UV coordinates. In Render, **Load grade** imports only the compositor and its optional color management from a Look JSON up to 1 MiB. The camera, material overrides and independent LUT stay in place. **Clear grade** restores the manual sliders. `compositor` cannot be combined with the shorthand `exposure/contrast/saturation/vignette/bloom`; the display transform and look run after the node list. Viewport-preview color controls remain separate.

For a display grade, run `agent look examples/curve_studio.vbuilder --look examples/curve_studio.look.json --lut examples/visor-grade.cube --dry-run --json`. Studio offers **Load LUT**, **LUT %** and **Clear LUT** on the Render panel. Save or copy the look to embed the table and its digest. A look with an embedded LUT rejects a second CLI table. This reader handles the red-fastest [IRIDAS 3D cube layout](https://raw.githubusercontent.com/AcademySoftwareFoundation/OpenColorIO/main/src/OpenColorIO/fileformats/FileFormatIridasCube.cpp). It does not load an OCIO configuration or a 1D shaper.

Example plan operation: `{"op":"mesh.brush","part":"braid","region":{"center":[-33,-3,3],"radius":5},"mode":"raise","distance":0.4,"strength":0.6}`. Choose one standard vertex selector. With explicit `vertices` you may provide matching `amounts` in [0,1]. Strength is (0,1]. Raise, lower and crease require positive distance in author units; grab requires XYZ `delta`; smooth, flatten and pinch take no extra parameters. Each operation evaluates from the original vertex positions. Optional `symmetry` (`x`, `y`, `z`) reflects displacement across the `origin` coordinate (default 0). Missing, ambiguous or non-reciprocal matches within `tolerance` (default 0.00001) reject the whole stroke. A pair takes the stronger influence once and vertices on the mirror plane stay on it. The Studio handoff exposes brush settings and the active render recipe, not paths to imported textures.

## Panel insets

`{"op":"mesh.inset_faces","part":"panel","faces":[2,3],"thickness":1,"depth":-0.5,"segments":4}`. Use exactly one of thickness, factor or distance. Only [thickness](spec.md#even-panel-insets) accepts depth, segments and optional `side_chart:[u0,v0,u1,v1]`. The chart must be strictly disjoint from source UV bounds; it remaps new band corners only, requires complete finite nondegenerate source UVs and uses the bounded opt-in profile. Factor/distance reject the chart. Each generated vertex inherits its source boundary vertex’s skin, lock and sparse morph delta. Receipt includes cap_faces, first_new_face, first_new_vertex, boundary_edges and profile parameters, plus `side_chart` only on successful opt-in. The actual direct `AgentTopology.edit` bound remap has been tested; no new full CLI or publication qualification.

## Anchored UV sewing

`{"op":"uv.stitch","part":"tile","edges":[[1,4],[4,7]],"anchor_face":0}` holds the island containing face 0 fixed and fits the other island by translation, rotation and uniform scale. Use only two-sided seams between the same two islands, with matching orientation and similar shapes. Incompatible chains fail instead of warping the shell. Omit `anchor_face` for legacy corner averaging. Check UV overlaps separately. The Studio UV context exposes `edges` and `active_face`; for `uv.seam` that face identifies the **moving** side, for anchored `uv.stitch` it identifies the **fixed** side.

## Built-in kits and Auto LOD

For game levels use MCP `addon_builtin` with `{"id":"level","args":{"pieces":[{"kind":"room","x":-1,"y":-1,"w":3,"d":3},{"kind":"character","x":0,"y":0}]}}`. Use `layout.collision_boxes` for architecture and `layout.spawns` to replace character proxies with runtime actors. [Coordinates, dimensions, limits and stair openings](game-assets.md#level-layout). No agent-side plugin is needed.

`agent spec` exposes `builtins`. Invoke MCP `addon_builtin` with e.g. `{"id":"character","args":{"style":"human","height_cm":180}}`, or [use the CLI](cli.md). The response contains editable source, measured part sizes and socket names; no external code runs.

To insert kits into an existing unbound scene, choose **Insert kit** in Studio. Select a `socket_` part first to use its bounds center. Other selections place the kit at the origin. **New from kit** replaces the scene. Inserted parts share one undo step. Switch between the individual LOD parts in solo mode.

For a detailed weapon add `"args":{"style":"arc","lod":0}` to the weapon operation. For a recorder use `{"op":"model.kit","id":"prop","name":"recorder","anchor":"socket_hero_pelvis","args":{"length_cm":18,"lod":1}}`. Check the offset in the scene unit before binding.

The same Agent plan can add a character, place a weapon and attach a radio blockout to a belt location. Use these entries in `ops`.

```json
[
  {"op":"model.kit","id":"character","name":"hero","args":{"style":"human","height_cm":180}},
  {"op":"model.kit","id":"weapon","name":"sword","anchor":"socket_hero_hand_r","rotation":[0,90,0]},
  {"op":"model.kit","id":"bevel","name":"radio","args":{"segments":5,"lod_segments":[3,1]},"anchor":"socket_hero_pelvis"}
]
```

The operation converts physical units, rotates about the kit origin in XYZ degrees and adds the anchor bounds center plus `offset` in world axes. These placements are static. Bind the gear or author wardrobe events for motion. Source declarations stay parametric until another operation replaces the geometry. The receipt lists `parts`, `sockets`, `origin`, resolved `args`, `unit` and optional `lod_group` with thresholds in scene units. Use a unique prefix and export each LOD separately. **Bevel LOD** varies the number of bevel segments before generating UVs so protected seams can survive.

For an **existing** static closed part use this op in an unbound Agent plan:
`{"op":"model.lod","source":"body","name":"hero","ratios":[0.5,0.2]}`.
The original stays LOD0. The operation appends independent snapshots `hero_LOD1`, `hero_LOD2`, etc. and reports `detail.levels` plus a `detail.lod_group` suitable for runtime selection. Distances use model units, with starter coverage and hysteresis thresholds; export levels separately rather than drawing overlapping copies.

Supply 1..5 strictly decreasing ratios in [0.05,1), relative to the original triangle count. Default 50%, 20%. Allow up to 1.6 million input vertices and 4 million triangles. Each level must fit a 128 MiB editable snapshot and uses at most 24 contraction rounds. Seams, sharp corners or topology constraints can leave a level above budget (`target_met:false`). A duplicate name, unsafe contraction or inability to reduce a level rejects the chain before appending any parts. Geometry and per-mesh material factors are copied; no propagation of external layer bindings.

## Surface scatter

`{"op":"model.scatter","name":"rocks","source":"stone","surface":"terrain","count":40,"seed":31,"min_up":0.6,"min_distance":2,"transforms":true}`

Append a new mesh to an unbound scene. Both named inputs stay intact. [Script parameters and limits](spec.md#surface-scatter) also apply. Receipt detail includes count, seed, attempts and eligible_triangles (candidate faces before point rejection). With `transforms:true` (up to 2048 copies) get one row per copy: zero-based triangle, barycentric weights in triangle order, offset position, unit basis columns x/y/z and uniform scale. Reconstruct a point as `position + scale * (x*px + y*py + z*pz)`. Studio's scatter handoff omits the destination name; add a unique name before applying.

## Curve deformation

`{"op":"mesh.curve_deform","part":"trim","all":true,"points":[[0,0,0],[8,0,15],[22,0,16]],"axis":"z","end_scale":0.7,"turns":0.25}`

Use one standard vertex selector. The full part defines the source axial extent, then the selected vertices blend toward the [curve result](spec.md#curve-deformation) with selection weights. This edits rest positions, not bone or morph channels. Script and Agent accept the same path, scale and roll settings.

## Solid remesh

`{"op":"model.remesh","sources":["head","ears"],"name":"unified","method":"field","grid":32,"relax":1}`

Generate one static part from the union of 1..64 outward, watertight single solids on an unbound scene. Source parts stay unchanged. For the voxel-based methods, the copy inherits the first material factors, not UVs, indexed layers, skins or animation. Re-unwrap before texturing. `grid` is 16..96 samples across the longest dimension (default 32). `quad` builds dual surface nets with 0..8 perimeter relaxation steps (default 2); `field` keeps the same manifold all-quad topology but solves a regularized per-cell QEF from the union signed-distance field's crossing-edge normals, snaps sharp features and reports `detail.solver:"qef_distance_field"`; both `quad` and `field` allow 0..8 relaxation steps and write editable face pairings to `faceAttributes`. `voxel` uses marching tetrahedra instead and disallows `relax`. All methods are deterministic built-in solvers (not third-party QuadriFlow code).

Use **Branch loops** for one branched source or **Branch all** to take the union of all scene solids, starting with the selected material. Each command adds a new copy in one undo step. These controls split all closed strips. To concentrate geometry around an elbow or knee, supply ring guides in scene units through the Agent.

```json
{"op":"model.remesh","method":"branch","name":"skin","sources":["arms","chest"],"grid":24,"rings":[{"center":[510,0,0],"axis":[1,0,0],"radius":140}]}
```

The guide selects the closest complete strip crossing the region within one grid step of the guide plane. Each cut edge must point within 60 degrees of the axis in either direction and its midpoint must lie inside the guide sphere. No match or duplicate selection rejects the edit. Each range lists the new edge midpoints in loop order. Crossing strips also share a face centre between consecutive midpoints. The output must fit 100,000 quads. Use a grid fine enough to separate fingers and preserve thin connections. This tool does not infer a skeleton.

For a tapered forearm, shin or solid armour blank choose **Limb loops** in Sculpt, or supply the axis and joint location in the plan.

```json
{"op":"model.remesh","name":"skin","sources":["arm"],"method":"limb","grid":24,"sides":24,"joint":0.5,"axis":[0,0,1]}
```

This creates 25 loops with extra density at ring 12. The first 600 vertices are consecutive 24-vertex loops. The two end grids contain the eight three-valent corners. Default orientation follows the dominant vertex variance. Supply a signed axis to control the start end. Use one unbranched, outward solid with a straight interior axis and a single surface crossing per radial sample. For a through-bore such as a wrist cuff, use the same method on a closed genus-one mesh. Each ray must cross the inner and outer walls once each. For vertex `i` on the outer wall, the matching inner vertex is `i + inner_offset`. The reported minimum wall thickness covers sampled rays only. Straight sleeves get separate outer, inner and two rim UV strips. A solid gets one side strip and two cap islands. A failed projection, folded quad or volume change above 20% rejects the copy. Check `detail.volume_ratio` for silhouette loss before binding. Agent edits persist the diagonal pairs. The standalone script editor replays the triangulated mesh.

Use **Quad flow** in Sculpt or set `"flow":4` to rotate edges after relaxation. The default is zero. A sweep changes disjoint pairs, preserves the vertex count and may slide a former edge endpoint along its tangent plane. For an elbow, try `"bend_zones":[{"center":[0,2,0],"radius":1.5}]` in source units. The solver increases the cost of irregular valence near each center. Inspect `detail.flow_rotations`, `poles_before`, `poles_after`, `bend_poles_before` and `bend_poles_after`. These last two counts use the union of all open spheres. Local optimization can leave poles in a bend. Inspect the loops before binding.

Limits: one million source triangles, eight million sample queries, 200k output triangles. Sub-grid parts, disconnected output, invalid winding or ambiguous quad fans fail instead of producing a broken shell. Inspect `detail.spacing`, `occupied`, `vertices`, `triangles`, `volume`, `genus`, and in quad mode `quads`.

## Adaptive sculpt

`{"op":"mesh.dyntopo","part":"panel","region":{"center":[0,0,2],"radius":6},"edge_length":1,"passes":2,"collapse_ratio":0.35,"stroke":{"mode":"raise","strength":0.5,"distance":0.4}}`

Choose one vertex selector as for `mesh.brush` (including optional explicit `amounts`). Refine edges touching positive influence, optionally collapse short edges, then sculpt in the same operation. Put only brush parameters, including symmetry if needed, inside `stroke`. Midpoints inherit averaged influence, interpolated skin and morph deltas, and are locked only if both parents are locked. UVs interpolate per corner. Receipt: `passes` actually performed, `new_vertices`, `output_faces`, `stroke_vertices` (positive influences before mirroring). See [limits](spec.md#local-refinement).

`collapse_ratio` is a number in [0, 0.5], default 0. With a positive ratio and `stroke.symmetry`, explicitly set `paired_collapse:true`. Opposite endpoints must be mutual reflected matches after refinement, away from the symmetry plane. Paired edges are skipped together if either side is unsafe or the endpoints touch across the mirror. One deterministic pass contracts independent edges strictly shorter than `edge_length * collapse_ratio`. Both endpoints must be influenced directly or by reflection and have unlocked, smooth interior fans without UV seams. Reject nonmanifold links, face or UV flips, new overlong edges and renumbering of locked vertices. The existing survivor keeps its attributes and the larger influence. The receipt reports `collapsed_edges`; when nonzero, `collapse_pairs` ([removed, survivor] after splits) and `moved_vertices` ([old, compacted]) show up to 128 pairs each. Vertex count changes by `new_vertices - collapsed_edges`. Re-probe before referring to new IDs.

## Loop tools

Use `agent spec --json` → `loop_tools`. Each example is **one op** inside a normal pinned plan. CLI and MCP dry-run through the same edit path.

```json
{"op":"mesh.circle","part":"rim","vertices":[0,1,2,3],"radius":4}
```
```json
{"op":"mesh.space","part":"rim","component":{"domain":"edge","ids":[[3,0],[0,1]]}}
```
```json
{"op":"mesh.straighten","part":"rim","vertices":[1,0,3],"strength":0.5}
```

Use 3–65536 unique adjacent vertices in traversal order, or a single unbranched vertex/edge component without falloff. The vertex component includes **all** internal edges, including diagonals. Use exact edges to disambiguate. Never repeat the closing vertex. `mesh.circle` fits a regular polygon in 3D around the centroid, with optional positive author-unit radius. `mesh.space` samples equal distances along the original polyline (not equal chords); explicit lists default to open, set `closed:true` for a ring. Components infer closure. `mesh.straighten` evenly interpolates an open chain. Open endpoints stay fixed. All three take `strength` in [0,1], default 1. IDs, triangle indices and UVs stay intact. A collapsed triangle, disconnected path or invalid fit fails before writing. This is not a self-intersection test.

## Operations

The same selectors work for geometry and skin: `vertices:[id,...]` in supplied
order, `range:[start,end_exclusive]`, `all:true`, or `region:{center,radius,
core?,connected?,mirror?}`. Regions use the [brush](region.md) falloff; mirror
selects both sides (it does not invert a move vector). Locks are binary.
Every part-level operation requires `part`. Every operation has `op`.

| Operation | Other keys / behavior |
|---|---|
| `mesh.set`, `mesh.pose_set` | Explicit `vertices` and matching `positions:[[x,y,z],...]`. The latter also takes `frame`, inverts the weighted affine skin transform, and refuses singular blends. This changes **rest** geometry, so verify other poses. |
| `mesh.move`, `mesh.transform` | `delta`; transform can also take `pivot`, `rotate`, positive XYZ `scale`. |
| `mesh.relax`, `mesh.inflate` | `strength` in 0..1 and `iterations` 1..32 for relaxation, or `distance` along averaged normals. |
| `mesh.mirror` | Destination selection, `axis` x/y/z, optional `origin` on the axis, mandatory `tolerance` for unique reflected matches. |
| `mesh.split_edge` | `edge:[a,b]`, optional `factor` in (0,1). Appends one vertex and new faces, interpolates weights and per-face UVs. |
| `mesh.collapse_edge` | `edge:[remove,keep]`; retains keep's attributes, swaps last vertex into the gap and reports remap / deleted faces. Cannot remove or renumber a locked vertex. |
| `mesh.flip_faces`, `mesh.delete_faces` | Explicit `faces` IDs. Corner UVs follow their triangle vertices. |
| `mesh.add_faces` | `triangles:[[i,j,k],...]` and, on textured parts, flat `uv:[[u,v],...]` for the new corners. |
| [`groom.build`, `groom.paint`, `groom.detach`](#scalp-grooming) | Grow and style a separate skinned hair part. |
| [`mesh.loft`](#profile-loft) | Connect two boundaries through one or more explicit XYZ guide rings. |
| `mesh.fill_loop`, `mesh.bridge` | Ordered `loop` for planar fan or `loop` and `other` for matching disjoint rings. See [topology tools](topology-tools.md) for UV, grid, winding, twist and segment rules. |
| `uv.unwrap`, `uv.set`, `uv.transform` | Replace the layer with smart projection (`padding` 0..0.25), or address `corners` with matching `values:[[u,v],...]` / `pivot`, `offset`, `scale` and `rotate` degrees. |
| `material.bake_pbr` | Inline `graph` and optional object `inputs` (including `samples` or `uv_grid`). Store every wired output socket on `part` via `material.set`. See [graph baking](#bake-graph-factors). |
| `material.set` | Any of `name`, `color:[r,g,b]`, `metallic`, `roughness` and extended PBR fields (`emission`, `emission_strength`, `alpha`, `alpha_mode`, `alpha_cutoff`, `double_sided`, `ior`, `transmission`, `thickness`, `attenuation_color`, `attenuation_distance`, `clearcoat`, `clearcoat_roughness`, `sheen`, `sheen_roughness`, `sheen_color`, `specular`, `specular_color`, `anisotropy`, `anisotropy_rotation`, `iridescence`, `iridescence_ior`, `iridescence_thickness`, `subsurface`, `subsurface_color`, `normal`, `normal_scale`, `occlusion`, `cel_bands`, `face_shadow_mask`, `hair_highlight`, `outline_width`). Numeric components in their documented ranges; omitted fields stay unchanged. |
| [`rig.modules`, `anim.control`](#modular-control-rigs) | Generate a hierarchy on fitted guides and key FK controls. |
| `rig.create` | Either custom `bones` (one root, parents declared first) or `kind:humanoid/animal_humanoid`. `method:rigid` + `bone`, `method:nearest` + optional `slots` 1..4, or `method:capture` for existing fitted weights. Does not overwrite a binding. |
| `bone.add`, `bone.set`, `bone.move` | `bone` and `head`/`tail` for set, both and `parent` for add; move uses `delta` and optional `subtree:true`. |
| `bone.reparent`, `bone.rename`, `bone.remove` | `bone` with `parent`, `name` or optional `fallback` for removing an influenced leaf. Rest points stay in author space; reordering remaps slots. Rename updates keyed/IK references; flatten live library strips first. |
| `bone.mirror` | Target `bone`, `source` bone, `axis` and optional `origin`. |
| `skin.set` | `weights:["bone",fraction,...]`, or one such list per selected vertex in `rows`. 1..4 unique positive influences, normalized sum. |
| `skin.paint` | Target `bone`, `value` in 0..1, `fallback` for reducing a rigid row. Retains the target slot and redistributes the remainder. |
| `skin.smooth`, `skin.auto` | One-ring `strength` with optional `iterations`, or nearest segment weights with optional `slots`. |
| `skin.hammer` | Repair a selected patch, e.g. `{"op":"skin.hammer","part":"coat","vertices":[8,9,10]}`. Starting at intact neighbors, average equal-weight contributions from the preceding topological ring, retaining four normalized influences per vertex. Only blend in selection falloff after reconstruction. Returns `detail.rings`. Rejects locked targets or any selected component without an outside neighbor. |
| `skin.lock`, `skin.unlock` | Any selection; subsequent painting, transfer or fitting on a locked row fails, not silently skipped. |
| `skin.transfer`, `skin.mirror` | Destination selection, optional `source` part, optional `map:[[from,to],...]`, mandatory matching `tolerance`. Transfer can give exact `source_vertices` instead of a tolerance. Mirror takes `axis` and optional `origin`. |
| `skin.solve` | Explicit `vertices`, 1..4 candidate `bones`, `samples:[{frame,positions:[[x,y,z],...]}]` and `tolerance`. Constrained least squares over the weight simplex; rejects peak residual above tolerance. |
| `anim.create`, `anim.replace` | `name`, `fps` (integer or `[num,den]`, e.g. `[24000,1001]`), `frames` (intervals), optional `loop`; replace explicitly takes a complete [timeline](timeline.md) in `timeline`. |
| `anim.key` | `id`, `bone`, `frame`, XYZ `rotation` and/or `translation`, optional `mode` add/replace and `curve` linear/smooth. Keep channel width/mode on existing tracks. Neighbor interpolation can change. |
| `anim.correct`, `anim.erase` | Isolated additive layer `id`, `bone`, `frame`, rotation and/or translation; optional `radius` adds zero anchors. Reusing the ID replaces that layer. Erase takes `id` and optional `frame`, otherwise removes the layer. |
| `anim.marker`, `anim.strip` | Marker `name` and `frame`; strips take `clip`, `start` and `frames` with optional `fade_in`/`fade_out` in frames, `offset`/`limit` in seconds, `speed`, `weight`, `mask`, `repeat`, `reverse` and replacement `index`. For split clips, `phase` is source seconds; `fade_window:[elapsed,span]` uses frames and `open_end:true` excludes the last frame. Remove via `remove:true`. |
| [`anim.body_ik`](#whole-body-ik) | Bake simultaneous reach and contact goals to ordinary editable FK layers. |
| `anim.ik` | `root`, `mid`, `end`, `pole` and `keys:[[frame,x,y,z,weight],...]`. Replaces the chain with this root; root + `remove:true` removes it. |
| `anim.flatten` | Bake a keyed copy, optionally trim `start`/`end`, retime to `frames`, `reverse` and set `loop`. Markers resample as well. Removes live IK and strips. |

## Modular control rigs

Start with fitted guides from `rig.create` or a bound character. In **Motion → Body IK
→ Control rig**, choose **Build biped** for the standard 21 joints or edit a **Guide
template** for a custom skeleton. Cycle handles or type a **Control ID**. A circle
marks the selected FK joint and a square marks an IK goal. **Control key** writes
local XYZ degrees at the playhead. **Use goal** loads the configured defaults into
the body solver. Save a character project to keep the template and keys.

```json
[
  {"op":"rig.modules","preset":"humanoid"},
  {"op":"anim.control","control":"neck_1","id":"nod","frame":6,"rotation":[10,0,0]},
  {"op":"anim.body_ik","id":"reach","start":0,"end":12,"effectors":[
    {"control":"left_arm_goal","offset":[10,30,60]},
    {"control":"left_leg_goal","anchor":0},{"control":"right_leg_goal","anchor":0}]}
]
```

A custom build takes a `template` instead of a preset. Components follow the
actual guide hierarchy. Start at the skeleton root. Attach each additional
component to the FK handle of its first bone's immediate parent.

```json
{"op":"rig.modules","template":{"schema":"vbuilder.control-template/1","components":[
  {"id":"body","type":"spine","bones":["hips","spine","chest"]},
  {"id":"left","type":"limb","connect":"body_2","bones":["left_shoulder","left_upper_arm","left_lower_arm","left_hand"],"pull":0.8}
],"steps":[{"op":"mirror","source":"left","id":"right","from":"left_","to":"right_"}]}}
```

- Up to 128 components. Each has a unique safe ID of up to 36 characters
  and up to 64 consecutive deform bones. Each bone belongs to one component.
  A `chain` needs at least one guide, `spine` two, `limb` three and `socket` exactly
  one. The FK handles are `ID_0`, `ID_1` and so on. Optional `size` scales the marker.
- Set a zero-based `tip` to add `ID_goal`. Limbs default to their final joint,
  with a minimum index of 2. Configure `reach`, `pull` and `hold_rotation` here
  or override them per solve. A mirror step maps existing opposite-side guides
  by name, copies settings and can override `connect`.
- Inspect `rig.control_rig` for build order, controls and an expanded portable
  template. The project stores stable joint references under `rigJoints`.
  Rebuilding after a rename or guide move uses the current names and coordinates.
  Removing a referenced joint or breaking a connector requires a template change
  or `{"op":"rig.modules","clear":true}`. Clearing keeps previously authored
  motion. The virtual handles add no skin influences or exported helper bones.

## Whole-body IK

In **Motion → Body IK**, choose a joint and **Add target**. **Pin here** holds its
current world position. **Follow pose** uses its authored position on each frame.
Set an offset, adjust reach and pull, or enter absolute goal keys. Add the other hand
and the feet before **Apply IK**. An entire solve is one undoable timeline edit.
Use **IK settings** for locked joints, the root, tolerance or iteration limits.

```json
{"op":"anim.body_ik","id":"pickup","root":"hips","start":2,"end":20,
 "root_motion":0.25,"iterations":32,"tolerance":0.01,"strict":true,
 "effectors":[{"bone":"left_hand","offset":[20,70,80],"reach":0.5,"hold_rotation":true},
              {"bone":"right_hand","keys":[[2,120,10,402],[20,60,120,500]],"pull":0.8},
              {"bone":"left_foot","anchor":0},{"bone":"right_foot","anchor":0}]}
```

Use a fresh layer prefix of at most 40 characters and a top-level root. The frame
window is inclusive. Exclude the duplicate endpoint on loops. Flatten existing
live two-bone IK first. The selected range receives linear replacement tracks,
leaving original layers, shape curves and markers in place. Save the operation
separately to retain the rig goals for another solve on the original take.

Each of 1–12 distinct effectors addresses the bone head in model units.
`anchor` freezes an authored frame before adding `offset`. Without an anchor,
the offset follows the input pose. Absolute `keys` replace both, interpolate
linearly and hold at the ends. `reach` (0–1) blends toward the goal.
`pull` (greater than zero, at most 1) weights competing squared errors.
Both default to 1. A terminal effector may preserve its original world
orientation with `hold_rotation`. `locked` lists local rotations to keep.
Locking the root also disables translation. `root_motion` (0–1) controls
translation mobility, with zero fixing the root position.

The CPU solves a shared damped least-squares system with up to 128 movable joints
and 1–96 iterations per frame. Default tolerance is 0.00001 times the longest
participating chain. Check `detail.converged`, `max_error` and each effector's
worst `frame`. Strict mode rejects a miss. Otherwise the best pose is retained.
This positional solve does not enforce joint cones, pole targets or body collisions.
Viewport skinning and engine delivery use the ordinary compiled animation.

## Protect and verify

`protect` can contain `parts:["name"]`, `bones:["joint"]` (rest and local
channels), `vertices:[{"part":"bar","vertices":[1,3]}]` (position, weight,
lock, UV and incidence) and `frames:[0,24]` (local animation channels).
For **world** constraints, including inherited motion, use `checks`. A frame
budget does not mean geometry changes are invisible in every other pose.
Use `limits` from `agent spec`, especially `max_flips:0` to reject unchanged
triangles whose normals turn more than 90 degrees. Numeric checks use
Euclidean distance, `tolerance` and a `target` unless noted:

- `vertex`: `part` + `vertex`, `joint`: `bone` + optional `end:head/tail`.
  Omit `frame` to measure rest, or set a single frame or **inclusive**
  `range:[first,last]`. `unchanged_vertex`/`unchanged_joint` compare with
  the source in an edit plan instead of taking a target.
- `contact` uses a bone and a range, measuring drift from the start point.
- `weight` uses `part`, `vertex`, `bone` and a scalar target. `uv` uses `part`,
  `corner` and a UV target. A failed postcondition prevents publication.

`vbuilder.binding/1` uses `unit`, `kind`, ordered `bones` and `skins`.
An optional `retarget_height` in (0, 1e9] model units retains the reference height when the distance from root to furthest bone endpoint is not the intended stature. Legacy files without it use that distance (minimum 1e-6). Bone edits keep the reference scale.
Each skin carries `part`, `geometry_sha256` (little-endian u32 vertex/triangle
counts, f64 XYZ positions, u32 triangle indices), `rigid` or dense `rows`,
and optional `locked` vertex IDs. A mismatched digest fails rather than
rebinding by proximity. Link it with `project compose ... --binding arm.binding.json`,
or pass `--model arm.vbuilder --binding arm.binding.json` to standalone timeline commands.

**MCP:** `tools/call` tool `agent` accepts `{"action":"probe","path":"Swing.vproject",
"part":"bar","vertices":[0],"frame":12}`. Use JSON keys instead of flags,
`plan` and `checks` inline. No `out`, no `bake` and no `apply` without
`dry_run:true`. Keep publication as a deliberate CLI action.

## Scene editing and measurements

`agent spec` returns `result.requests` with per-action field constraints, descriptions and valid request `examples` (including material and bone/range context queries), plus the `errors` field/category contract; `studio operations` exposes the same per-action fields, required names, exclusive selectors, write effects and MCP availability. Field errors preserve `field`, schema `expected`, `actual_type` and `exclusive` while adding `resource`, `location`, `actual`, `category`, `retryable`, `requires` and `hint`. Geometry-specific validation still occurs against the selected revision. A failed plan reports its zero-based step, not an approval to apply a successful prefix.

```json
[
  {"op":"scene.object","part":"base","pivot":[0,0,0],"collection":"assembly"},
  {"op":"scene.object","part":"cap","parent":"base"},
  {"op":"scene.transform","collection":"assembly","rotate":[0,0,90],"delta":[1,0,0]},
  {"op":"scene.snap","parts":["cap"],"from":{"part":"cap","anchor":"center"},"to":[10,0,0]}
]
```

Use this array as `ops`, not as the full plan. Objects are declared per active source in `sceneObjects`. Parent changes preserve world positions. An empty parent detaches; cycles fail. `frozen:true` blocks scene transforms, including inherited movement, not arbitrary mesh edits (use `protect.parts` for that). Select by `parts` or `collection`, not both. A selected descendant moves once. Positive XYZ scale, XYZ degrees and translation are applied in that order around the first selected pivot or an explicit point. `scene.align` and `scene.distribute` use `axis:x|y|z` and bounding-box `anchor:min|center|max`. Alignment matches the first target, distribution keeps both endpoints in selection order. Movement is baked into unbound world-space meshes; it is not a live transform track.

```powershell
vbuilder-cli agent measure scene.vproject --points '[{"part":"base","vertex":0},{"part":"cap","edge":[0,1]},[1,2,3]]' --json
```

Each point is XYZ or a part plus vertex ID, edge midpoint, face centroid or bounding-box anchor. Two points report delta, model-unit distance and metres. Three add the angle at the second point in degrees. Zero-length angle arms fail.

`probe --rig JSON` is independent of part selection; see [joint IDs, controls and binding suggestions](rig-edit.md). [Constraint baking](pose-constraints.md) includes `anim.spring`. `probe --part NAME --attributes JSON` pages paired triangles and corner normals. Use `face.pair|auto_pair|diagonal|normals|override|clear` to edit those records. `export-static` emits rest meshes, corner normals and available UV layers; `export-uv` additionally requires a saved lightmap. Neither includes animation or texture painting. Part protection covers saved selections, UV layers, material slots, face metadata and scene records, not just moved vertices.

Use `scene.locator` with `part`, `name` and a `position` point (or `remove:true`). Each part stores up to 256 named, non-rendering points. Changes to the owning object via scene transforms carry its points along. Reference them as `{"part":"base","locator":"socket"}` in measurements, pivots, snaps and offline camera eye/target. These are rest points, not weighted bone sockets. `scene.object` supports `hidden` and `pickable` in the offline viewport; hiding never excludes an asset from export.

See [face attributes](face-attributes.md) for quad pairing and shading. For a static mesh proxy use `mesh.bind_surface` with `source`, `surface` and a selection, explicitly request `mesh.follow_surface` after deforming the proxy, or remove the relationship using `mesh.unbind_surface`. The `surfaceBindings` metadata is project data, not a runtime modifier.

## Unified operation discovery and recovery entry points

- `vbuilder-cli studio ops [query] [--id ID] [--parity] [--context JSON] --json` and the read-only MCP `operations` tool search one registry covering CLI commands, keymap/menu actions, Agent actions and MCP tools. Entries include effect, channels, contexts, required/exclusive fields and examples; invalid agent fields are rejected before a model is opened. See [operations](operations.md).
- Read-only MCP tools `project_recover` and `project_sync_status` expose the same recovery scan and lease status as the CLI without deleting or claiming anything. Writes stay in explicit CLI commands.
- After an interrupted run, scan with `project recover`; continue only `canceled` build jobs with `--continue-from`, and re-open history/materialization work into fresh destinations. Do not treat a lone pending marker or staging directory as a committed delivery.

## Topology, diagnostics and protected-set preflight updates

- `mesh.solidify` accepts optional explicit `charts:[[seam,u0,v0,u1,v1],...]` with `part`, positive `thickness` and optional `offset` in [-1,1]. This open UV profile requires 1–64 complete, strictly separated boundary rectangles, keyed by each actual loop’s minimum vertex ID. Original front face IDs and corner UVs remain exact; back faces and side stitches follow. The receipt includes charts, loop perimeter/edge data, wall count, signed volume, and first back/side IDs. The existing same-parent bound skin, locks and sparse morph remap is retained. Without charts the existing shell path is unchanged. Direct `AgentTopology.edit` tested; full CLI/publication not qualified.
- `mesh.inset_faces` accepts `thickness` (even width), `distance` (radial distance clamped before crossing the center) or `factor`, with `individual:true` per-triangle inset. Optional `side_chart` is available on the thickness profile only.
- `mesh.slide` accepts `distance` as fixed signed rail distance as well as `factor`; they are mutually exclusive and the distance must be shorter than each rail edge.
- `mesh.knife` validates the entire explicit path before editing and supports `through:true` to split coincident disconnected layers (`cut_vertices`/`layers` receipt). `AgentTopology.bisect_preflight(mesh, op)` returns exact affected counts, ID ranges and coordinate bounds before `mesh.bisect`.
- `mesh.bridge` accepts unequal loop counts with explicit `resample:"arc"|"index"` (up to 4096 points per loop when resampling), plus `start`, `twist` and `segments`; the receipt records those values and source/target counts.
- `mesh.dissolve` accepts `edge:[a,b]` with an `angle` limit (retriangulating a convex coplanar/near-coplanar quad and rejecting non-manifold/seam/concave cases) alongside vertex-fan dissolve. `mesh.separate` accepts `material:"name"` using the base material plus `materialSlots` face assignments, remaps slot face lists/signatures and returns capped source-element mapping receipts (`source_faces`, `source_vertices`, `face_map`, `vertex_map` with exact counts).
- `mesh.symmetry` accepts arbitrary `point`/`normal` (or legacy `axis`/`origin`), clamps near-plane and cross-plane vertices to the plane by default (`clamp:false` restores rejection), drops fully coplanar faces and reports `on_plane_vertices/clamped_vertices/removed_plane_faces/mirrored_faces`; it remains one-shot, not live symmetric editing.
- `ComponentSelect` feature selectors add face `thin` (`ratio`) and `backface` (`direction`, optional `degrees` default 90); normal selectors add `invert:true` after add/subtract and before grow/shrink. `Diagnostics` exposes `closed`, `sheet`, `cloth-single-sided` and `collision-proxy` profiles via `check_profile`, with `audit_faces` duplicate/thin counts.
- `ComponentSets.preflight(doc, part_index, op)` reports explicit counts before a locked edit: `candidate_vertices`, `locked_sets`, `locked_vertices`, `stale_locked_sets`, `touched_sets`, `touched_locked_vertices` (IDs capped at 128), `blocking` and per-set `sets[]` rows. `selection.lock`/`selection.remove` remain in the same manifest; unlock before remove, and stale locked sets block before mutation.
- GUI/Studio buttons for invert, knife through or bisect preflight remain outside this data-layer change until wired by the desktop-owned files.

## Profile loft

Remove the eight side triangles of a 2 × 2 × 2 box with `mesh.delete_faces` (faces 4 through 11). To make a flared sleeve, run this operation on the remaining two caps.

```json
{"op":"mesh.loft","part":"box","loops":[[0,1,2,3],[[-2,-2,0],[2,-2,0],[2,2,0],[-2,2,0]],[4,5,6,7]],"segments":[2,3],"twist":[0,1],"interpolation":"catmull_rom"}
```

Use disjoint open boundaries of equal size (3–4096 vertices). Order the first ring against the existing triangle winding and the last along it. Insert 1–127 guide rings of XYZ coordinates. Each span takes 1–128 segments (default 1) and a signed cyclic shift in vertex indices (default 0, cumulative). A single integer applies to every span. Use `linear` for sharp transitions or the default cubic with optional `tension` in [0,1]. Extra cuts sample the curve. One million quads is the limit. Inspect tight bends for self-intersection.

Each new row interpolates endpoint weights, shape offsets and layer sources by its fraction of total segments. UVs use column and row fractions when the mesh has UVs. The receipt includes `first_new_face`, `profile_width`, `loft_spans` and `loft_segments`.

In the desktop vertex inspector select both ordered rings in sequence and choose **Loft waist**, **Loft** or **Loft flare**. These scale the middle profile to 75%, 100% or 125% and use four segments on each side.

## Scalp grooming

Choose the scalp in **Motion → Shape editor → Groom** on an editable take. **Grow hair** adds a separate part. Paint selected vertex IDs or enter a density brush in rest coordinates. Change strand dimensions, add and reorder modifiers, then save a new project. Undo restores the geometry, binding and take together. This panel edits the first group on that scalp. Agent plans can address additional groups by name.

For a scene in metres, send these operations in a revision-bound plan.

```json
[
  {"op":"groom.build","part":"fringe","settings":{"scalp":"cap","length":0.08,"width":0.0015,"count":128,"seed":35,"modifiers":[{"type":"comb","offset":[0,0.04,-0.03],"strength":0.8},{"type":"clump","guides":12,"strength":0.6}]}},
  {"op":"groom.paint","part":"fringe","center":[0,0.07,1.72],"radius":0.05,"value":0.1,"flow":0.6},
  {"op":"groom.paint","part":"fringe","vertices":[0,1,2],"value":0}
]
```

- Supply a separate scalp with outward normals. Roots sample triangle area weighted by the linear vertex field `density` in [0,1] (default all ones). Painting changes the distribution of a fixed population. A brush blends toward `value` with smooth radial falloff and optional `flow` in (0,1]. An empty field or missed brush fails.
- Use 1–16384 strands, 2–64 `segments`, 3–16 `sides`, at most 300000 vertices, and a seed in 1–2147483646. Dimensions use model units with `0 < tip <= width < length`. Tip diameter defaults to one quarter of root width. Optional `color` is RGB in [0,1].
- Reissue `groom.build` with changed settings. Replace the whole ordered `modifiers` array to edit the stack (up to 32 steps). `comb` bends tips by a scaled XYZ offset, `shorten` varies length, `frizz` varies local points and `clump` draws strands toward the nearest of the first 1–256 guide roots. Strength defaults to 0.5 and ranges from 0 to 1, excluding 1 for shorten and clump.
- The receipt reports `weighted_area`, `active_faces`, `strands`, `modifiers`, `vertices`, `triangles` and `skinned`. Each strand gets a root blend of up to four joint influences. GLB contains capped UV meshes with those weights. Individual hair dynamics and collision are outside this bake.
- Hand edits to the output geometry, locks, weights or changed scalp data block regeneration. `{"op":"groom.detach","part":"fringe"}` removes the recipe and keeps the mesh. Make a separate group to preserve an edited result.

## Smoke and fire

Use [the campfire recipe](../examples/plume.gas.json) as a `model.gas` operation before binding. The Agent adds a closed final-frame isosurface and includes the settings, compute backend and measurements in the operation detail. Export the resulting script with `eval --scene` to include the other parts.

In Studio choose **Modify → Smoke and fire**. Run the preset, edit the recipe as JSON or open a recipe or saved volume descriptor. The small XZ view shows maximum heat and smoke along Y. Step through the samples. **Insert surface** adds the current closed mesh as a single undoable script change. **Export volume** retains the recipe and all sampled fields. Opening a descriptor simulates again with the recorded settings.

```powershell
vbuilder-cli assets gas examples/plume.gas.json -o build/fire.volume.json --json
```

Use a unique `name`, `op: "model.gas"` and a `settings` object. The cubic Z-up box has side `size_m` (default 2) and lower corner `origin_m` (default centered on XY, base at 0). `field` selects smoke, heat or fuel. The mesh threshold `iso` defaults to 0.05. `every` samples each Nth step plus the last. Omit it for only the final step. Empty isosurfaces are rejected. Closed surfaces use padded marching tetrahedra with linear crossings bounded to the interior 2–98% of each edge.

| Settings | Meaning |
| --- | --- |
| `grid`, `steps`, `dt`, `iterations` | 8–64 cells per side, 1–480 steps, 0.0001–0.05 seconds, 2–80 pressure sweeps per step. Defaults are 24, 32, 1/48 s, 16. |
| `source`, `radius`, `jet`, `emit_steps` | Spherical emitter in fractional box coordinates, acceleration in domain widths per second squared, active step count. |
| `smoke`, `heat`, `fuel` | Source rates in relative units per second. |
| `ignition`, `burn`, `soot`, `heat_yield` | Temperature threshold, fractional consumption rate, smoke and heat added per unit of burnt fuel. |
| `buoyancy`, `weight`, `drag`, `dissipation`, `cooling` | Hot gas rises, smoke weight pulls down. Drag damps velocity. Dissipation and cooling reduce smoke and heat. |
| `obstacles` | Up to 32 boxes given as normalized `[[minX,minY,minZ],[maxX,maxY,maxZ]]`. Cell centers in each half-open box become solid. |
| `device` | `auto` prefers Metal or D3D11 compute and reports any fallback. `gpu` fails when unavailable. `cpu` uses the Wang float64 reference. |

The solver stores positive face velocities and uses trilinear semi-Lagrangian transport, local combustion and Jacobi pressure projection in a uniform closed domain. Transport limits each backward displacement to 0.95 cells per axis. Check `max_face_courant` and reduce `dt` for fast jets. The field is an artistic approximation with numerical diffusion, static voxel obstacles and relative temperature. It has no adaptive grids or chemical kinetics. Limits are 600 million cell passes and 2,097,152 stored voxels across samples. For the comparison scope see [Bifrost smoke and combustion](https://help.autodesk.com/cloudhelp/ENU/Bifrost-Common/files/simulate-dynamic-effects/Bifrost_Common_simulate_dynamic_effects_create_aero_and_combustion_simulations_html.html).

**Engine sampling**. Read the new `.volume.json` and adjacent PNG as linear data with sRGB conversion and mip generation disabled. The descriptor records the file and decoded pixel SHA-256 values, per-frame seconds, grid size and origin. For cell (x,y,z) use tile `first_tile+z`, column `tile % columns`, row `floor(tile / columns)`. Multiply each tile coordinate by `grid` and add x rightward and y downward from the upper left. Multiply normalized RGB by the three `scale` values for smoke, heat and fuel. Sample at texel centers and interpolate within the same tile before blending slices and frames. Alpha is 255 for used texels. The atlas carries scalar samples. GLB carries the selected surface.

## Geometry fields

Deform an unbound part into a new editable mesh. By default the operation preserves indices, material and UVs. Keep the input and the plan for another simulation. The selected result is a snapshot and requires no shader at runtime.

```powershell
$source = & $cli agent inspect examples/scatter.vbuilder --json | ConvertFrom-Json
$graph = Get-Content examples/pleats.field.json -Raw | ConvertFrom-Json
$op = @{op="model.field"; source="posts"; name="folds"; graph=$graph
        time=0.5; drivers=@{height=@(0,0,0.25)}; device="auto"}
@{schema="vbuilder.agent-edit/1"; base_sha256=$source.revision_sha256; ops=@($op)} |
  ConvertTo-Json -Depth 32 | Set-Content build/pleats.json
& $cli agent apply examples/scatter.vbuilder --plan build/pleats.json --dry-run --json
```

The [pleat graph](../examples/pleats.field.json) settles toward a sinusoidal profile with a damped spring. Inspect `result.steps[].detail` for the compute backend, node evaluations, peak offset in scene units and a hash of the inline graph. `device` defaults to `auto`. Use `gpu` to reject fallback or `cpu` for the float64 implementation. GPU math is float32. The CPU prepares area-weighted normals and checks for collapsed triangles on both paths.

A `vbuilder.field/1` object contains 1–32 ordered `nodes`, an `offset` node ID and an optional `zone`. Unique IDs are up to 64 bytes without brackets or dots. Node values are XYZ. Scalars broadcast across XYZ. Each input names an earlier node except a memory write. Components saturate at ±1 million, angles use radians and indices start at zero.

| op | Inputs and result |
| --- | --- |
| value, parameter | Set `value` to a scalar or triple. Only parameter nodes accept a `drivers` override keyed by ID. |
| position, normal, index, time, dt | Rest point, unit normal, point index, seconds and fixed timestep. Without a zone the timestep is 1. |
| x, y, z, abs, sin, cos, floor, fract, saturate, length, normalize | Unary `a`. Components and lengths broadcast. Saturate clamps to 0–1. Zero normalizes to zero. |
| add, sub, mul, div, min, max, dot, cross, less | Binary `a` and `b`. Divisors smaller than 1e−8 in magnitude give zero. Less emits a per-component 0 or 1. |
| mix, combine | Inputs `a`, `b`, `t`. Mix interpolates with t clamped to 0–1. Combine gathers the first component of each operand. |
| memory | Initial `value` and `next` node ID, including later nodes. Up to four vector registers per point. |

Memory requires a `zone` with integer `rate` and `steps` in 1–240. Start from rest and advance floor(time × rate) whole steps up to the cap. Each update reads the previous states, evaluates the graph at the step start, then commits all writes simultaneously. Evaluate once more at the requested time for the displacement. The default time is zero. Each operation allows up to 1M vertices, 2M triangles and 32M node evaluations including the final sample.

### Face extrusion

Use [cornice.field.json](../examples/cornice.field.json) in the example above with `drivers=@{height=0.6}`. In **Curves → Fields**, select a node and choose **Extrude mask**. **Point mode** removes the mask. Save the graph or copy the operation to keep the editable recipe.

Setting `extrude` to a node ID samples the graph once per triangle, using its centroid, oriented unit normal and index. The final mask X ≥ 0.5 selects faces. The GPU or CPU computes both mask and offset. CPU assembly averages selected incident offsets per vertex, splits each boundary once and retains cap indices in the face list. The receipt adds `selected_faces`, `boundary_loops`, `side_triangles` and `topology_backend:"cpu-indexed"`. Existing corner UVs stay intact. Each new strip shares the unit square with U along perimeter distance. Repack for unique baked textures.

Use a closed consistently indexed mesh with up to 1M input faces and non-touching mask loops. Empty masks, absent boundaries, folded walls, reversed caps and failed watertight diagnostics abort the edit. Run a separate self-intersection check before delivery. Prop transform graphs reject extrusion.

### Geometry graphs

[Pauldrons](../examples/characters/pauldrons.vbuilder) supplies a plate and a reusable brass stud. Select `left_plate` under Curves → Fields, open [the geometry graph](../examples/characters/pauldrons.field.json) and choose a node with the arrows. **Set output** previews its branch. Change **Field drivers** to `{"raise":{"height":[0,0,0.3]}}`. **Save field** folds overrides into the parameter defaults. **Chain fields** converts a single field into an editable graph. **Bake field** adds a separate mesh. Keep the original sources for regeneration.

```powershell
$src = "examples/characters/pauldrons.vbuilder"
$base = & $cli agent inspect $src --json | ConvertFrom-Json
$graph = Get-Content examples/characters/pauldrons.field.json -Raw | ConvertFrom-Json
$op = @{op="model.field"; source="left_plate"; name="rivets"; device="gpu"; graph=$graph
        drivers=@{raise=@{height=@(0,0,0.3)}}}
@{schema="vbuilder.agent-edit/1"; base_sha256=$base.revision_sha256; ops=@($op)} |
  ConvertTo-Json -Depth 32 | Set-Content build/rivets.json
& $cli agent apply $src --plan build/rivets.json -o build/rivets.vproject --json
& $cli agent export-static build/rivets.vproject --part rivets -o build/rivets.glb --json
```

This example writes the construction inputs and 24 mirrored rivets to the project. Use the rivet mesh for the symmetric trim. The graph has 1–16 ordered nodes and an `output` ID. Each node has a unique `id` and an `op`. Use `source` or an earlier ID as an operand.

### Static part selection

`agent export-static` and `agent export-uv` accept either `--part rivets` or `--parts '["rivets","left_plate"]'`. The array sets the GLB mesh and node order. Omit both for document order. Empty arrays, duplicate, missing and ambiguous names fail. Full document review, revision and topology checks still apply. With `export-uv`, at least one exported part must have a saved lightmap.

The CLI checks mesh names, node and material indices, positions, corner normals and UV streams in the encoded GLB before publishing. `result` records the exported `parts`, `corners_checked`, conversion `unit_scale` and file `bytes`. Static exports are local CLI writes. MCP can preview edits and inspect scene data.

### Ink relief

For a layered emblem, add `"planes":[{"layer":"base","material":"brass","color":[0.8,0.55,0.2]},{"layer":"trim","origin":[0,0,2],"material":"enamel"}]` to a drawing with visible layers named `base` and `trim`. Each of the 1–32 unique layer IDs produces a separate part, such as `badge_L1` and `badge_L2`. A row can override `origin`, `right`, `up`, `scale`, `material` and RGB `color` in [0,1]. Hidden or empty layers, duplicate part names and totals above 500,000 triangles reject the operation. Each entry in `detail.planes` records the resulting material, part and conversion details.

Studio's **Split layers** selects visible strokes at the current frame and spaces the layer planes by eight scaled pixels. **Copy relief** copies the editable operation. **Add relief** commits all layers in one undo step.

Use [this drawing](../examples/characters/star-badge.grease.json) as the `ink` in a `model.ink` operation on [the plate](../examples/characters/pauldrons.vbuilder). In the geometry graph example replace the operation before making the plan.

```powershell
$op = @{op="model.ink"; name="badge"; mode="relief"; device="gpu"; grid=192
        scale=0.05; origin=@(17,-4,143); depth=0.6
        ink=(Get-Content examples/characters/star-badge.grease.json -Raw | ConvertFrom-Json)}
```

Export `--parts '["left_plate","badge"]'`. Scale is scene units per pixel. Origin is the bottom-left of the canvas. Unit directions from `right` and `up` must be orthogonal. The front faces their cross product. The default frame is 0.

Relief merges overlapping strokes by sampling the outer envelope of spheres with radius equal to half the pressure-adjusted stroke width. Pressure has a 3% floor. `depth` (0.05..4, default 1) scales thickness perpendicular to the page. CPU assembly clips both surfaces to a shared rim and writes front and back to the left and right halves of UV0. The combined mesh uses one width- and opacity-weighted colour. It represents one sampled frame.

In Render → Grease, **Copy relief** makes this operation from the current frame. **Add relief** inserts an undoable snapshot at the origin, centred on the canvas in XY, with 0.5 mm per pixel and depth factor 0.6. Grid cycles through 96, 192 and 384. Save the editable drawing separately. Stroke [frame gaps](film.md#animated-ink) apply to both commands.

`device` is `auto`, `gpu` or `cpu`. `grid` controls samples across the longest ink span (32..384, default 192). Thin strokes need radius ≥ 0.8 grid cells. Use at most 4,096 segments and 64M segment samples. Use `device`, `grid` and `depth` only with relief. Omitting `mode` keeps the double-sided ribbon.

| op | Parameters |
| --- | --- |
| input | Read the named scene `part`. |
| field | Apply an inline `vbuilder.field/1` in `graph` to `a`. Key the outer drivers by stage ID, then parameter ID. |
| scatter | Place `count` copies of `a` on `b`. Accepts numeric scatter options and `align`. |
| transform | Scale, rotate XYZ in degrees and translate `a` about the origin. Supply at least one XYZ vector. Negative scales reverse winding as needed. |
| join | Append `b` to `a`. Choose `material:"first"` or `"second"`. Both operands must agree on UV availability. No welding. |

Only ancestors of the output run. The `stages` array reports each executed node, inputs, backend and mesh counts. GPU requests require at least one reachable field and hardware execution for every such field. Assembly runs on CPU. The graph shares 32M field evaluations and allows up to 2M vertices and 4M triangles across stage outputs, with 1M vertices and 2M triangles per mesh.

## Material graph editing

Run `agent graph examples/lacquer.material.json --json` to inspect a graph up to 1 MiB.
To replace the [reflection network](material-graph.md#closure), pass `{"ops":[{"op":"closure","program":{"schema":"vbuilder.closure/1","nodes":[{"id":"diffuse","op":"base"}]}}]}`. Set `program` to `null` to restore GGX. `result.closure_probes` samples linear `pi_brdf` for a coaxial camera and light at cosines 1, 0.5 and 0.1. Set `closure.transmission` to a node ID to see per-interface `transmittance` at the same angles. The [visor](../examples/visor.material.json) supplies both outputs and a positive glass fraction.
The response contains `revision_sha256` and a `vbuilder.material-edit/1` result
with the editable `graph`, sampled `outputs` and a `compiled` node summary.
Pass `--plan edits.json` to preview up to 64 ordered edits. MCP accepts
the same inline `plan` without an output. For example,

```json
{"ops":[
  {"op":"values","id":"coat","values":{"amount":0.375}},
  {"op":"instance","id":"trim","group":"finish","values":{"wear":0.8}},
  {"op":"wire","from":"trim","from_socket":"matte","to":"out","to_socket":"roughness"}
],"inputs":{"uv":[0.25,0.75]}}
```

`values` replaces the instance overrides. A destination-only `wire` disconnects
that input. `{"op":"group","id":"shell","nodes":["coat","edge"]}` wraps selected
nodes. `define` takes a complete [group definition](material-graph.md#groups)
under `definition` and replaces any existing definition of the same name.
`{"op":"flatten"}` expands the groups permanently in the result.
Every step must compile. Add `--expect-source SHA -o NEW.material.json`
to publish a new file locally. Use the returned graph in `material.bake_pbr`,
`agent texture` or a look override.

## Outline lettering

In Studio, open **Curves → Lettering**. Choose **Font file** for a local outline face or **Stroke font** for the built-in alphabet. Edit the text, em size, extrusion depth, origin and tracking. Click **Alignment** to cycle between left, centre and right. For a collection choose **Font face** by index. **Curve samples** controls the quadratic approximation. Check the advance and counter count under the preview.

The draft has its own undo and redo history. **Copy label** copies the operation, including the selected font path and fingerprint. **Bake label** appends a mesh snapshot to the scene. A changed font blocks insertion until the file is selected again. Scene undo removes the inserted part.

Use a local font for a house number, equipment nameplate or other single-line inscription. The plan pins the file's SHA-256. The generated mesh is saved with the model, so recipients can open the result without installing that font.

```powershell
$cli = './build/bin/vbuilder-cli'
$src = 'examples/characters/pauldrons.vbuilder'
$file = if ($IsMacOS) { '/System/Library/Fonts/Supplemental/Arial.ttf' } else { "$env:WINDIR/Fonts/arial.ttf" }
$base = & $cli agent inspect $src --json | ConvertFrom-Json
$font = @{file=$file; sha256=(Get-FileHash $file).Hash; face=0; segments=4}
$op = @{op='model.text'; name='plate_id'; text='Noon 08'; font=$font
        size=22; depth=2; align='center'; origin=@(0,0,0)}
@{schema='vbuilder.agent-edit/1'; base_sha256=$base.revision_sha256; ops=@($op)} |
    ConvertTo-Json -Depth 8 | Set-Content build/label.json
$trial = & $cli agent apply $src --plan build/label.json --dry-run --json | ConvertFrom-Json
if (!$trial.ok) { throw $trial.message }
& $cli agent apply $src --plan build/label.json --expect-plan $trial.result.plan_sha256 -o build/label.vproject --json
if ($LASTEXITCODE) { throw 'Label creation failed' }
& $cli agent export-static build/label.vproject --part plate_id -o build/label.glb --json
```

Choose a local `.ttf`, `.ttc` or `.otf` with [TrueType](https://learn.microsoft.com/en-us/typography/opentype/spec/glyf) or [CFF 1](https://learn.microsoft.com/en-us/typography/opentype/spec/cff) or CFF2 outlines and a Unicode [format 4 or 12 character map](https://learn.microsoft.com/en-us/typography/opentype/spec/cmap). The reader accepts files up to 64 MiB. `face` is the zero-based collection index (0–255). `segments` (1–24, default 4) controls subdivisions per quadratic or cubic segment. The mesh preserves islands and counter holes. `size` is one em in scene units and `spacing` adds tracking in sixths of an em (default zero). Alignment uses the total advance. The baseline is +X, the face points along +Z, and depth grows from the origin towards +Z.

Use up to 256 Unicode scalars. By default `font.layout:"simple"` advances glyphs in input order. In Curves → Lettering, click **Font layout** to cycle through `auto`, `ltr`, `rtl` and `simple`. For one horizontal run, `auto` infers direction. The other two shaped modes choose the direction explicitly. HarfBuzz handles ligatures, kerning and combining marks. Tracking separates clusters. Split mixed-direction paragraphs into separate labels.

Set `VBUILDER_HARFBUZZ_DIR` on the host to a trusted absolute library directory. On macOS the default is `/opt/homebrew/lib` with `libharfbuzz.0.dylib` and `libharfbuzz-subset.0.dylib`. Windows uses `harfbuzz.dll` and `harfbuzz-subset.dll`. Shaping needs the base library. CFF2 needs both from the same 13+ build, including in simple mode. It uses default axis values. The receipt records the version and direction. Missing libraries fail the edit. Font files never select native libraries.

The local [CFF](https://adobe-type-tools.github.io/font-tech-notes/pdfs/5176.CFF.pdf) supports name-keyed and CID-keyed faces, FDSelect formats 0 and 3, local and global subroutines and [Type 2](https://adobe-type-tools.github.io/font-tech-notes/pdfs/5177.Type2.pdf) line, curve and flex operators. The reader uses design coordinates and skips hints and isolated attachment points when filling contours. It rejects legacy composite endchar operands and unsupported charstring instructions. Custom font matrices are outside this reader. For CFF2 or shaped runs, overlapping strokes are merged using nonzero winding, with up to 1,536 arrangement points. Missing glyphs, ambiguous contours and excessive tessellation stop the edit. A glyph may have up to 128 contours and 2,048 flattened points. Check spacing between neighbouring letters before manufacturing. Use the built-in stroke mode if you need a stroke width.

### Painted delivery

Use `--paint-size N` with `agent export-static`, `agent export-uv` or `agent bake` to carry [material slots and strokes](texture-tools.md) into the asset. Match the hashes of the dial's base-colour and packed ORM images between these two exports. Use a fresh output directory to keep linked files together.

```powershell
$dir = "build/dial-$([DateTime]::Now.Ticks)"
New-Item -ItemType Directory $dir | Out-Null
Copy-Item examples/characters/noon.* $dir
& $cli agent apply "$dir/noon.vproject" --plan "$dir/noon.dial.plan.json" -o "$dir/night.vproject" --json
& $cli agent export-static "$dir/night.vproject" --part dial --paint-size 256 -o "$dir/dial.glb" --json
& $cli agent bake "$dir/night.vproject" --paint-size 256 -o "$dir/night.glb" --json
```

The CPU samples each painted part in bind space. The base PNG stores sRGB colour and coverage. Occlusion, roughness and metallic share the red, green and blue channels of a linear PNG. Authored tangent normals and LDR emission add separate maps. Four rings of padding extend chart edges. The material uses bilinear clamp. Each PNG is extracted from the packed bytes, decoded and compared with the source pixels before publication.

Use 32–1024 pixels per side and up to 4 Mi texels across painted parts. Use distinct UV0 charts in tiles 1001 through 1100. A collapsed triangle, sampled interior overlap, an entire slot without samples or an empty selection of painted parts rejects the export. Check `sampled_faces` against the original triangle count for subpixel faces. Freeze flipbooks and separate incompatible backface rules before baking. A skinned batch must correspond to a single original part. Unassigned parts retain their original materials. Without the option the existing export behavior is unchanged.

A tiled part shares one square atlas across the smallest whole-tile rectangle that contains its UVs. The side length applies to the whole rectangle, so widely spaced tiles reduce detail. Faces may cross tile boundaries. Bilinear sampling can blend neighbouring tiles at a shared edge. The GLB retains authored UV0 and lightmap UV1 if present. Each painted texture selects a separate normalized UV set with `texCoord` for tiled parts. Check that the target importer reads this channel, especially UV2 on lightmapped props.

Check the result with `agent viewport` on the same project or a linked shot. Use `--viewport-pbr examples/characters/noon.dial.viewport.json`, or pass `viewport_pbr:{"paint_size":256}` to MCP. This requires GPU compute and at least one painted part. Check `viewport_gpu.paint_parts` and `paint_triangles` separately from visible pixels. Masked texels expose geometry behind them. Transparent blends use the studio background. The shader approximates direct material lighting, and the optional reflection and irradiance passes still use part-level material factors.

## OCIO profiles

In Render, choose **Load grade** and [aces-linear.look.json](../examples/aces-linear.look.json), then supply [aces-linear.ocio](../examples/aces-linear.ocio). **Save look** embeds the profile. The matching CLI command is

```powershell
& $cli agent look examples/bracket.vbuilder --look examples/aces-linear.look.json --ocio examples/aces-linear.ocio --dry-run --json
```

A stage names `src` and `dst` exactly. An optional lowercase `sha256` pins the UTF-8 configuration text. For MCP use the embedded `config` field. Limit the profile to 512 KiB. When targeting a display space like sRGB, set both `view_transform` and `display` to `linear` to avoid a second display transfer. PNG output remains eight-bit.

The importer reads the indented OCIO v2 block format used by Blender, with inline transform properties. It resolves scene spaces and display spaces connected by the default view, group children, named color space references, RGB matrices with offsets, exponent and exponent-with-linear curves, and the ACEScg-to-AP0 and Bradford AP0-to-XYZ-D65 builtins. Routes may expand to eight nested references and at most 16 total compositor stages. Aliases, roles as space names, external resources, alpha mixing, custom negative styles and arbitrary YAML constructs are outside the supported subset. A referenced file transform requires a different route. Independent `.cube` grading remains available after display conversion.

## Cubic lattice sculpting

The existing `mesh.lattice` edit still defaults to trilinear interpolation; `interpolation:"linear"` gives the same output and receipt. Opt in to `interpolation:"cubic"` for cardinal cubic interpolation of the authored displacement controls (X-fastest order, 2–32 controls on each axis). The tensor-product Catmull–Rom kernel folds linearly extrapolated ghost samples into boundary controls so exact control nodes and affine displacement fields are reproduced, including a two-node axis. Within the unmasked lattice the interpolant is continuously differentiable across internal grid planes. It may overshoot, fold geometry, or cause discontinuities at the bounds or mask; it is not a physical fit or collision solve.

The existing selection, per-vertex mask and closed lattice bounds apply. Cubic mode budgets 64 taps per selected vertex, at most 16,000,000 taps; the receipt includes `interpolation`, `evaluated_vertices`, and `tap_budget` (a budget, not elapsed work). Controls, selected vertices and computed targets must be finite. All cubic targets are validated before displacement is committed. Vertex/face topology and UV data remain unchanged.

Actual Apple ARM64 evidence with Wang 1.1.0, `CWANG=0`: the isolated sampler passed strict ownership (71 functions/3 modules, zero diagnostics) and three tests in each Source, WBC and native mode (9 total). The production `SculptTools.edit` path passed strict ownership (2134 functions/83 modules, zero diagnostics) and two direct Source tests: default/explicit linear equality, cubic control/oracle/mask/outside behavior and retained domains, plus invalid interpolation and late nonfinite refusal without partial edits. Full CLI, publication, GUI, and integration WBC/native were not tested. No renderer or user assets were involved.
