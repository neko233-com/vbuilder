# Showcase models and renders

Selected models built from the example scripts in [`../examples/`](https://github.com/neko233-com/vbuilder/tree/v0.2.4/examples). These are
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
| Clean-hole plate bracket | `examples/bracket.vbuilder` | ~0.2k faces | `screenshots/bracket-iso.jpg` |

Preview engine note: orthographic Z-buffer rasterizer with 45° crease-angle corner normals
(crisp CAD edges, smooth bores), Gouraud shading and Blinn-Phong specular — no GPU, OpenGL or
Metal/DX12 context required.

## Prebuilt GLB files (commit-friendly showcase sizes)

- `models/anime-character.glb` (~3.06 MB) — full PBR multi-material character scene.
- `models/level-blockout.glb` (~0.91 MB) — full terrain/level blockout scene.
- `models/bracket.glb` (~0.15 MB) — boolean through-hole bracket.
- `models/gear-spur.glb` (~0.03 MB) — parametric involute-style spur gear.

Open in any glTF 2.0 viewer (macOS Quick Look, Blender, three.js, VS Code glTF viewer).

## Reproduce from source

All models below pass `vbuilder verify` (strict watertightness, finite coordinates, positive volume).
Always pass `--scene` so every `part` in the script is exported (default exports only the last `part`).

```powershell
pwsh -NoProfile -File scripts/build.ps1
$vb = "./build/bin/vbuilder"
& $vb verify examples/anime_character.vbuilder --scene --json
& $vb eval examples/anime_character.vbuilder --scene -o demo/models/anime-character.glb
& $vb eval examples/anime_character.vbuilder --scene --render demo/screenshots/anime-front.png --view front --size 1200x900
& $vb eval examples/level_blockout.vbuilder --scene -o demo/models/level-blockout.glb
& $vb eval examples/bracket.vbuilder --scene -o demo/models/bracket.glb
& $vb eval examples/bracket.vbuilder --scene --render demo/screenshots/bracket-iso.png --view iso --size 1200x900
```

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
