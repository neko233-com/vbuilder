# Noon

[Animated GLB](models/noon.glb) · [Editable project](../examples/characters/noon.vproject) · [Geometry](../examples/characters/noon.vbuilder) · [Rig and keyframes](../examples/characters/noon.plan.json)

<img src="screenshots/noon.jpg" width="360" alt="Noon in the rest pose, facing the camera at a slight angle">

**Study 1** follows an original brief for a rabbit automaton that keeps time at Meridian Court. The visor, chest dial and independently hinged ears should read at a distance. The boots must rest at Z = 0 with ankle pivots 100 mm above the ground. Each sole measures 195 × 242 mm. The first visor rim broke through the face at the corners. Switching both shells to circular fillets kept the 8 mm central projection, gave the rim 12 mm of border per side and preserved the boot pivots. This is a design study awaiting an independent art reference.

In Motion load [the patrol](../examples/noon.patrol.timeline.json) from the keeper project. The level uses centimetres and the actor uses millimetres. Both export in metres. The [link](../examples/levels/meridian.level.json) assembles the same 1,301 courtyard parts as the [manual kit recipe](../docs/game-assets.md#fixtures). The keeper climbs 18 steps and turns on the upper floor. The 289-frame export checked 5,822,194 actor positions and 142,416 prop corners. Peak errors were below 0.0000016 m and 0.00000032 m respectively. [Inspect and export the shot](../docs/cli.md#patrol).

The [character skill](../skills/skill-character-3d/SKILL.md) checked all 118 parts. The source has 19,744 triangles, UVs and 18 rigid joints. The [studio recipe](../examples/characters/noon.look.json) produced the single image above at 800 × 1,000 and 72 samples per pixel on Apple M4 Metal. The GLB contains the three-second `noon_chime` greeting. Its 20,146 exported vertices were checked at all 73 frames with peak position error below 0.00000016 m and zero weight error.

Run from the repository root with fresh output paths under `build/`.

```powershell
$env:CWANG = 0
$w = & ./scripts/resolve-wang.ps1
$cli = './build/bin/vbuilder-cli'
$src = 'examples/characters/noon'
& ./skills/skill-character-3d/scripts/loop.ps1 "$src.vbuilder" -Binary $cli -WangExe $w
& $cli project check "$src.vproject" --json
& $cli agent look "$src.vbuilder" --look "$src.look.json" -o build/noon.png --json
$trial = & $cli agent apply "$src.vbuilder" --plan "$src.plan.json" --dry-run --json | ConvertFrom-Json
if (!$trial.ok) { throw $trial.message }
& $cli agent apply "$src.vbuilder" --plan "$src.plan.json" --expect-plan $trial.result.plan_sha256 -o build/keeper.vproject --json
if ($LASTEXITCODE) { throw 'Rig creation failed' }
& $cli agent bake build/keeper.vproject -o build/keeper.glb --json
if ($LASTEXITCODE) { throw 'Bake failed' }
& $cli agent bake "$src.vproject" -o build/noon.glb --json
if ($LASTEXITCODE -or (Get-FileHash build/noon.glb).Hash -ne (Get-FileHash build/keeper.glb).Hash) { throw 'Check animation' }
```

## Patrol handoff

Use the CLI from the previous example. Check the stair landing with the shot camera, then export the reviewed revision. If the assets change, inspect them again. The three files contain the keeper, the courtyard and the moving camera.

```powershell
$shot = 'examples/noon.patrol.timeline.json'
$stem = "build/patrol-$([DateTime]::UtcNow.Ticks)"
$preview = & $cli agent viewport $shot --actor keeper --frame 120 --shot-camera --device gpu --width 320 --height 240 --dry-run --json | ConvertFrom-Json
if (!$preview.ok -or $preview.result.visible_pixels -le 0) { throw 'Check the stair landing and GPU backend' }
$receipt = & $cli agent export-cast $shot --expect-source $preview.revision_sha256 -o "$stem.cast.json" --json | ConvertFrom-Json
if (!$receipt.ok) { throw $receipt.message }
$copy = & $cli agent verify-cast "$stem.cast.json" --manifest-sha256 $receipt.output_sha256 --json | ConvertFrom-Json
if (!$copy.ok -or $copy.result.streams_checked -ne 3 -or $copy.result.samples_checked -ne 289) { throw 'Incomplete patrol' }
```

To [check a delivered copy](../docs/scene-timeline.md#receiving-a-cast), repeat the last two lines with the receiver's path and the sender's digest. The shot runs from frame 0 through 288, inclusive. A successful receipt still needs a playback test in the target engine.

# Star Atlas

[Animated compass](models/astrolabe.glb) · [Open in Motion](../examples/characters/astrolabe.vproject) · [Source](../examples/characters/astrolabe.vbuilder) · [Skill](../skills/skill-character-3d/SKILL.md)

<img src="screenshots/astrolabe.jpg" width="480" alt="Openwork lid and compass rose at frame 24">

This original equipment study uses the navigator’s brass and sea-green palette. The image shows the source rest pose, also reached at frame 24. The [GPU recipe](../examples/characters/astrolabe.look.json) sets the studio light and lens. The GLB carries the geometry, materials, skin and three-second `find_north` clip. Viewers supply their own lighting.

The scene uses millimetres. The case origin is the centre of the dial in XY. The suspension bow is at the case bone tail (0, −66, 2). The lid rotates about +X through (0, 50, 19.5), and the needle turns about +Z. Closing the lid leaves a 0.94 mm axial gap between the two central jewels. This measurement covers those two parts only.

The source has 41 closed parts and 32,288 triangles. GLB verification checked 48,963 vertices at each of 73 frames. Peak position error was below 0.000000012 m. To reproduce from the repository root, use new output names under `build/`.

```powershell
$env:CWANG = 0
$w = & ./scripts/resolve-wang.ps1
$cli = './build/bin/vbuilder-cli'
$src = 'examples/characters/astrolabe'
& ./skills/skill-character-3d/scripts/loop.ps1 "$src.vbuilder" -Binary $cli -WangExe $w
& $cli project check "$src.vproject" --json
& $cli agent look "$src.vbuilder" --look "$src.look.json" -o build/compass.png --json
$trial = & $cli agent apply "$src.vbuilder" --plan "$src.plan.json" --dry-run --json | ConvertFrom-Json
if (!$trial.ok) { throw $trial.message }
& $cli agent apply "$src.vbuilder" --plan "$src.plan.json" --expect-plan $trial.result.plan_sha256 -o build/Compass.vproject --json
if ($LASTEXITCODE) { throw 'Rig creation failed' }
& $cli agent bake build/Compass.vproject -o build/compass.glb --json
if ($LASTEXITCODE) { throw 'Bake failed' }
& $cli anim check build/compass.glb --json
```

# Meridian Court

<img src="screenshots/meridian.jpg" width="736" alt="Armillary sphere above the colonnade of Meridian Court">

The [24-part armillary](../examples/levels/armillary.vbuilder) uses the same [model checks](../skills/skill-character-3d/SKILL.md) as the compass. The [layout](../examples/levels/meridian.json) assembles the gallery, inlaid floors, rails and twin staircases. Adding the fixture yields 1,301 closed parts. Both stairways join the same walk network of 26 nodes and 33 links. The level export carries 1,031 collision boxes and 14 doorways.

Follow the [assembly and GLB export commands](../docs/game-assets.md#fixtures), then run this command from the repository root for a new PNG. The image above is a JPEG of that render on Apple M4 Metal at 1,104 × 768, with 20 samples per pixel and three bounces.

```powershell
& $cli agent look build/court.vbuilder --look examples/levels/meridian.look.json -o build/court.png --json
```

# Lune · Star Atlas

**Art direction on hold.** These are historical regression fixtures, not an approved likeness or release candidate. [First-frame review policy](../docs/art-review.md).

[Animated glTF 2.0 GLB](models/lune.glb) · [Source layers](../examples/characters/lune.vbuilder) · [Project](../examples/game.vproject) · [Rebuild and inspect](../docs/lune.md)

![Lune — generated from the exported GLB](screenshots/lune.jpg)

The permanent official character is full-size Lune. The GLB contains 56,420 triangles,
32 material batches, a 25-joint skin and 128 animations. Source and output are original
Wang geometry. The studio cel preview shader is not embedded in the PBR file.

The built-in [curve tools](screenshots/curves.jpg), [sculpt brushes](screenshots/sculpt.jpg) and [shader graph](screenshots/nodes.jpg) are captured in Simplified Chinese. These are live editor views; the cable/chain source and a separate headless render recipe are in [examples](../examples/curve_studio.vbuilder).

```powershell
& ./build/bin/vbuilder examples/curve_studio.vbuilder --lang zh-CN --workspace curves --capture build/curves.bmp
& ./build/bin/vbuilder examples/curve_studio.vbuilder --lang zh-CN --workspace nodes --capture build/nodes.bmp
& ./build/bin/vbuilder --preset camera --select 'Focus ring' --lang zh-CN --workspace sculpt --capture build/sculpt.bmp
```

Native Windows desktop captures (PNG, no external renderer). The floating rail, glass sheets and axis compass are part of the editor, not overlaid after capture:
[Layout](screenshots/studio.jpg), [Axis handles](screenshots/handles.jpg),
[First run](screenshots/preferences.jpg), [Game export](screenshots/game.jpg)
and [Motion](screenshots/motion.jpg). Reproduce in English:

```powershell
$vb = './build/bin/vbuilder'
& $vb --lang en --keymap blender --capture build/studio.bmp
& $vb --lang en --keymap blender --preset camera --tool rotate --select 'Focus ring' --capture build/handles.bmp
& $vb --lang en --keymap blender --preferences --capture build/preferences.bmp
& $vb --lang en --keymap blender --preset weapon --tab 5 --capture build/game.bmp
& $vb --lang en --keymap blender examples/game.vproject --anim idle --time 0.60 --yaw 14 --pitch 4 --no-grid --capture build/motion.bmp
```

## Historical geometry and regression fixtures

These are not the official character. Selected models built from the example scripts in [`../examples/`](https://github.com/neko233-com/vbuilder/tree/v0.2.4/examples). These are
intentionally committed so anyone browsing the repository can preview vbuilder's output
without building or downloading large external test packs.

Large stress-test models and the full 5-model external library are **not** stored in git;
fetch them on demand from GitHub Releases via
[`neko233-com/vbuilder-open-library`](https://github.com/neko233-com/vbuilder-open-library)
and `pwsh scripts/fetch-assets.ps1`.

## Screenshots (rendered by vbuilder's built-in zero-GPU software rasterizer)

| Model | Script | Parts / triangles | Rendered previews |
|---|---|---|---|
| Mint twintail sailor anime character | `examples/anime_character.vbuilder` | 45 parts (PBR colors), ~42k faces | `screenshots/anime-front.jpg`, `screenshots/anime-iso.jpg` |
| Four-quadrant canal terrain / blockout | `examples/level_blockout.vbuilder` | 40 parts (castle, village, forest, market), ~2.9k faces | `screenshots/level-iso.jpg`, `screenshots/level-top.jpg` |
| Spur gear | `examples/gear_spur.vbuilder` | ~0.4k faces | `screenshots/gear-iso.jpg` |
| Armoured champion, rigged (`examples/hero_champion.vbuilder`) | 34 parts, 14,204 triangles, 20 clips | `screenshots/hero-champion-iso.jpg`, `screenshots/hero-champion-attack.jpg`, `screenshots/hero-imported-walk.jpg` |
| Beastfolk scout, animal rig (`examples/beastfolk_scout.vbuilder`) | 24 parts, 8,352 triangles, 20 clips | `screenshots/beastfolk-scout-iso.jpg` |
| Clean-hole plate bracket | `examples/bracket.vbuilder` | ~0.2k faces | `screenshots/bracket-iso.jpg` |

Preview engine note: orthographic Z-buffer rasterizer with 45° crease-angle corner normals
(crisp CAD edges, smooth bores), Gouraud shading and Blinn-Phong specular — no GPU, OpenGL or
Metal/DX12 context required.

## Prebuilt GLB files (commit-friendly showcase sizes)

- `models/anime-character.glb` (~3.06 MB) — full PBR multi-material character scene.
- `models/level-blockout.glb` (~0.91 MB) — full terrain/level blockout scene.
- `models/bracket.glb` (~0.15 MB) — boolean through-hole bracket.
- `models/gear-spur.glb` (~0.03 MB) — parametric involute-style spur gear.
- `models/hero-champion.glb` (~3.05 MB) — freshly baked skinned champion: 42 meshes, 1 skin, 21 joints, **128 animation clips**.
- `models/mixamo-named-hero.glb` (~1.75 MB) — the same champion with every joint renamed to Mixamo spelling (import test fixture).
- `models/beastfolk-scout.glb` (~1.04 MB) — skinned beastfolk: 27 joints including `tail_01..03`, `left_ear`,
  `right_ear`, `jaw`, **20 animation clips** (secondary bones derived by retargeting).

Open in any glTF 2.0 viewer (macOS Quick Look, Blender, three.js, VS Code glTF viewer).

## Reproduce from source

All models below pass `vbuilder verify` (strict watertightness, finite coordinates, positive volume).
Always pass `--scene` so every `part` in the script is exported (default exports only the last `part`).

```powershell
$env:CWANG = 0
pwsh -NoProfile -File scripts/build.ps1
$vb = "./build/bin/vbuilder"
& $vb verify examples/anime_character.vbuilder --scene --json
& $vb eval examples/anime_character.vbuilder --scene -o demo/models/anime-character.glb
& $vb eval examples/anime_character.vbuilder --scene --render demo/screenshots/anime-front.png --view front --size 1200x900
& $vb eval examples/level_blockout.vbuilder --scene -o demo/models/level-blockout.glb
& $vb eval examples/bracket.vbuilder --scene -o demo/models/bracket.glb
& $vb eval examples/bracket.vbuilder --scene --render demo/screenshots/bracket-iso.png --view iso --size 1200x900

# rigged characters: skinned GLB with 128 clips, plus a CPU-skinned pose frame
& $vb anim bake examples/hero_champion.vbuilder --rig humanoid --anim all --scene -o demo/models/hero-champion.glb
& $vb anim bake examples/beastfolk_scout.vbuilder --rig animal_humanoid --height 1700 --anim all --scene -o demo/models/beastfolk-scout.glb
& $vb anim pose examples/hero_champion.vbuilder --anim attack --time 0.44 --view iso --size 700x900 --render demo/screenshots/hero-champion-attack.png
& $vb eval examples/hero_champion.vbuilder --scene --render demo/screenshots/hero-champion-iso.png --view iso --size 700x900
& $vb eval examples/beastfolk_scout.vbuilder --scene --render demo/screenshots/beastfolk-scout-iso.png --view iso --size 700x900
```

Animation specifics — naming rule, rig layouts, weight routing, retarget table — live in
[`../docs/ANIMATION.md`](../docs/ANIMATION.md). `& $vb anim spec` prints the same template from the binary.

`--render` only writes PNG (any other extension is rejected with `E_RENDER_EXT`). The committed
`.jpg` screenshots are those PNGs converted down for size:

```bash
sips -s format jpeg -s formatOptions high shot.png --out demo/screenshots/shot.jpg   # macOS
```

## Test full character and terrain end-to-end with external library

```powershell
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json
./build/bin/vbuilder inspect .cache/assets/anime-character.glb --json
# In any scaffolded project (vbuilder project init):
#   pwsh -NoProfile -File ./scripts/fetch-assets.ps1 -Manifest assets/external.json
#   ./build/bin/vbuilder project check . --include-external --json
```

## Imported-character preview (v0.4.0)

`vbuilder anim preview` skins one frame of any glTF/GLB through the built-in rasterizer, so an
imported character can be inspected without a DCC tool. Reproduce:

```powershell
& $vb anim preview demo/models/hero-champion.glb --anim walk --time 0.3 --view iso --size 700x900 --render build/hero-imported-walk.png
& $vb anim preview demo/models/hero-champion.glb --view iso --size 700x900 --render build/hero-bind-pose.png
& $vb anim inject demo/models/hero-champion.glb -o build/hero-rigged.glb --anim all --json
```
