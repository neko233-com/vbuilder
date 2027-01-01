# English desktop journey acceptance (VB-100)

End-to-end acceptance for the first English desktop session starting from an empty
profile: first-run onboarding (language + keymap), create/open a project, select a part,
modify geometry/material, undo/redo, save, reopen, export, and render.

Two acceptance layers cover the journey:

| Layer | File | What it runs |
|---|---|---|
| Headless interactive state | `tests/desktop_journey.test.wang` | Real `StudioUi`, `StudioPacks`, `EditorState`, `Project`/`ProjectFile`, `Formats`, and `Render` APIs with no window. |
| Shipped binaries + native capture | `scripts/test-desktop-journey.ps1` | Existing `vbuilder-cli` and native `vbuilder` GUI binaries in an isolated `VBUILDER_HOME` and workdir under `build/test-out/`. |

## Headless journey test

```powershell
$w = & ./scripts/resolve-wang.ps1
& $w check tests/desktop_journey.test.wang
& $w test tests/desktop_journey.test.wang --native
```

The test creates its own empty profile directory under `build/test-out/desktop-journey/`
and asserts:

1. **Empty profile and first-run onboarding**: no `preferences.json`; defaults are
   `zh-CN` + `vbuilder`; `settings()` opens the Preferences dialog; the initial title is
   the translated onboarding label. Pointer clicks on the Language `<` arrow and the
   `Blender` preset select English + the Blender keymap; Enter (`finish_settings(true)`)
   writes `preferences.json` with `language=en`, `keymap=blender`, resolves `G` to
   `move` and `Ctrl+Shift+Z` to `redo`. Reopening configured Preferences and pressing Esc
   restores the saved choice.
2. **Create project**: header **New** opens the New project dialog; typing a
   `.vproject` path and confirming calls `project.init`, writes the starter files, and
   loads `scenes/main.vbuilder` as a 4-part scene. `ProjectFile.read` confirms the
   manifest, active entry, and inputs.
3. **Select part**: a pointer click on outliner row 1 selects `post_l`, updates the
   shared viewport selection, outliner selection IDs, and footer status.
4. **Modify geometry through the UI**: Modify tab -> Transform -> `Move +` on X applies
   `translate(dx=1)` to `post_l`; its bounding box moves +1 and the selection survives.
5. **Modify material through the UI**: Object tab -> `Brass` applies `material("brass")`;
   the part has brass RGB / metallic / roughness and still keeps the selection.
6. **Undo/redo**: Ctrl+Z twice and Ctrl+Shift+Z twice restore and replay the geometry and
   material states; selection and outliner state remain on `post_l`.
7. **Save**: header **Save** writes the edited scene script, leaves the manifest
   untouched, keeps selection, and `project check` passes.
8. **Reopen**: a fresh `Studio` instance reloads the persisted profile and opens the
   saved project through the header Open dialog. The reopened scene has the same final
   geometry, material, triangle count, unit (`mm`), and `unit_scale` (`0.001`).
   Reopen resets transient selection to `-1`; clicking the outliner row re-selects
   `post_l`.
9. **Export GLB**: header **Export GLB** writes `scenes/main.glb`; `Formats.read_glb`
   reads it back and verifies all 4 parts, `post_l` brass material, triangle count, and
   bounding box.
10. **Game export**: Game tab -> **Export + manifest** writes
    `scenes/main.blackengine.glb` and its `.asset.json` manifest (`target=blackengine`,
    `profile=generic`, `parts=4`).
11. **Render**: `Render.render_file` writes a valid PNG preview of the reopened scene;
    `Render.count_foreground_pixels` confirms the model is visible.

## Shipped CLI + native GUI capture script

```powershell
pwsh -NoProfile -File scripts/test-desktop-journey.ps1 `
  -Binary ./build/bin/vbuilder-cli.exe `
  -GuiBinary ./build/bin/vbuilder.exe
```

Parameters:

- `-Binary`: headless CLI binary (default `build/bin/vbuilder-cli.exe` on Windows).
- `-GuiBinary`: native desktop binary (default `build/bin/vbuilder.exe` on Windows).
- `-Report`: report path (default `<workdir>/report.json`).
- `-CaptureDelay`: frames to render before each BMP capture (default `3`).
- `-TimeoutSec`: per-process timeout (default `120`).
- `-SkipGui`: explicit CLI-only run; records the GUI skip as a reported limit.

The script creates a unique workdir under `build/test-out/desktop-journey-<id>/`, sets
`VBUILDER_HOME` to `<workdir>/home` for every child process, and never reads or writes
the real user profile. It runs:

1. **CLI onboarding**: `studio resolve` on the empty profile (zh-CN/vbuilder,
   session-only English+Blender), `studio use --lang en --keymap blender` to persist
   `preferences.json`, then `studio resolve --key G` to verify the reloaded profile.
2. **Project init/check**: `project init <workdir>/journey.vproject --name "English
   Journey"` and `project check`.
3. **Native GUI captures** (real shipped `vbuilder.exe`, D3D12 on Windows in this
   verification):
   - `onboarding-preferences.bmp`: `--lang en --keymap blender --preferences` in a
     fresh empty GUI home; JSON reports `preferences=true`.
   - `onboarding-capture-skip.bmp`: the same empty-profile capture without
     `--preferences`; JSON reports `preferences=false` (see findings).
   - `project-baseline.bmp`: opens the project with the persisted profile, selects
     `plate`, reports `parts=4`, `language=en`, `keymap=blender`, Layout, Studio shading.
4. **CLI edit/save/export/reopen**: edits `scenes/main.vbuilder` (plate `translate(dx=12)`
   + `material("brass")`), runs `verify --scene`, `project check`, `project build
   --size 160x120`, `inspect` on the exported GLB (asserts brass material and moved
   bbox), `project status` (reopen identity), and verifies the PNG signature.
5. **Final GUI captures**: `journey-final-move.bmp` opens the edited project with
   `--tool move --tab 1` and its BMP hash differs from the baseline capture;
   `game-export-tab.bmp` captures the Game export tab.

The JSON report (schema `vbuilder.desktop-journey.report/1`) contains:

- `ok`, `platform`, `os`, `started_at`, `duration_ms`, `binaries`;
- `workdir`, `vbuilder_home`, `outputs` (project, scene, dist, exports, preferences);
- `passed`, `failed`, `checks[]` with per-check detail;
- `captures[]` with path, byte size, BMP width/height, SHA-256, and captured JSON;
- `findings[]` with `category` (`misclick` / `blocker` / `undiscoverable`), `area`,
  `detail`, `evidence`;
- `limits[]` with honest acceptance boundaries.

## Manual English desktop journey

From a clean `VBUILDER_HOME` (or empty preferences directory):

1. Launch `vbuilder.exe`; in **Choose your controls**, click the Language `>` / `<`
   arrow until `English` appears, choose a keymap preset (for example `2 Blender`), and
   press Enter / **Continue`.
2. Click **New**, enter a new `.vproject` path, press Enter. The project opens on
   `scenes/main.vbuilder` with four parts.
3. Click `post_l` (or `plate`) in the outliner.
4. Open **Modify** -> **Transform** and click `Move +` (or drag an axis handle); apply a
   material from **Object** -> **Apply material**.
5. Press `Ctrl+Z` / `Ctrl+Shift+Z` (Blender preset; `Ctrl+Y` on the vbuilder preset)
   to undo/redo.
6. Click **Save**; click **Open** and choose the same `.vproject` to reopen.
7. Click **Export GLB** in the header to save a static mesh as `<scene>.glb`.
   If that file already exists and the project specifies a binding or the scene has a
   `<scene>.binding.json` or `<scene>.parts.json` companion, the editor preserves the
   existing GLB and writes `<scene>.static.glb`. Repeat exports update the static copy.
   The footer shows the destination. For an engine manifest, use **Game** ->
   **Export + manifest** (`<scene>.blackengine.glb` + `<scene>.blackengine.glb.asset.json`).

## Observed UX gaps and limits

Recorded by the script in the JSON report and verified against the current build:

| Category | Area | Finding |
|---|---|---|
| `undiscoverable` | first-run onboarding | An empty profile starts in `zh-CN`; English is only reachable through the unlabeled `<`/`>` arrow next to Language (or cycling with Tab), and the English labels appear only after switching. |
| `blocker` | automated native onboarding capture | `GuiApp` opens the first-run Preferences dialog only when `capture == ""`. A capture run in an empty profile skips onboarding unless `--preferences` is passed, so the capture without the flag reports `preferences=false`. |
| `misclick` | header action bar | At 1280x840, New/Open/Save/Export GLB are 6-9 px apart (`New 970..1022`, `Open 1028..1088`, `Save 1094..1154`, `Export GLB 1163..1266`); rapid clicks near Save or Export GLB can hit the neighbor, and success is reported only in the footer status. |
| `undiscoverable` | export destinations | Header **Export GLB** writes `<scene>.glb` or `<scene>.static.glb`. The Game tab **Export + manifest** writes `<scene>.blackengine.glb` plus `<scene>.blackengine.glb.asset.json`. The two destinations are not explained side by side. |

Honest limits:

- Reopening a saved project clears transient selection (`selected=-1`) and resets the
  undo/redo stack; the journey expects a fresh outliner click to restore selection.
- `tests/desktop_journey.test.wang` drives `StudioUi` draw/pointer/shortcut state plus
  EditorState/Project/Formats/Render headlessly; it does not run the native D3D12/Metal
  window event loop.
- Native interaction is accepted through real GUI captures and isolated preferences;
  the script does not synthesize mouse input inside the native window.
- The script runs the already-built shipped binaries; it does not rebuild, sign, install
  or test a clean machine.
- `wang check src/gui.wang` requires the locked `gui` dependency cache; this
  verification ran the built native binary and checked `src/main.wang` plus the new
  test file instead.

## Current verification (Windows x64, 2026-12-27)

- `wang check tests/desktop_journey.test.wang`: ok, ownership ok (single-owner model).
- `wang check src/main.wang`: ok, ownership ok (single-owner model).
- `wang test tests/desktop_journey.test.wang --native`: 1 passed, 0 failed.
- `pwsh -NoProfile -File scripts/test-desktop-journey.ps1 -Binary ./build/bin/vbuilder-cli.exe
  -GuiBinary ./build/bin/vbuilder.exe`: 22 checks passed, 0 failed; 5 native BMP captures
  (1280x840, D3D12 GPU backend), 4 recorded findings; report written under
  `build/test-out/desktop-journey-<id>/report.json`.
