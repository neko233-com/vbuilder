# vbuilder CLI Reference

CLI binary: `build/bin/vbuilder` (**pure AOT by default** — no `.whm` plugin or dynamic host runtime needed; `-Plugins` opts into host-only Hybrid AOT for hot plugins; also runs via `wang run src/main.wang -- ...`). Headless workflows (`spec`, `eval`, `trace`, `verify`, `inspect`, `convert`, `fmt`, `symbols`, `lsp`, `mcp`) never open a window. Optional native 3D editor GUI (§7): macOS Metal / Windows DX12, packaged pure AOT via `wang-gui`. Cross-compilation needs no preinstalled MSVC/Xcode/Linux sysroot on the host (Go `CGO_ENABLED=0`-style self-contained toolchain).

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Success. |
| `1` | Runtime failure: script syntax/eval/check error, strict watertight gate failure, `verify` failed checks, `--set` unknown variable, inspect/convert input read failure, write/render failure, GUI launch failure. `--json` failures emit a clean JSON error/report with `ok:false`. |
| `2` | CLI usage error: unknown subcommand, unknown flag such as `--spp`, missing flag value, invalid `--size`/`--view`/`--format`/`--set`/`--until-stage`, unknown `spec` topic, missing positional file, too many positional files, `convert` without `-o`, `--preview` without `--render`. With `--json`, usage errors emit `{"schema":"vbuilder.report/1","ok":false,"error":{"code":"E_USAGE",...}}`. |

## Language & placement quick rules

- Line comments: `# ...` or `// ...` outside double-quoted strings (`d/2` division is unaffected).
- Optional numeric kwargs fall back to their documented defaults when omitted (`cylinder` `segments=32`,
  `sphere` `segments=32, rings=16`, `scale` `sx=1, sy=1, sz=1`, `cone` etc.); omitting a required kwarg
  fails with `E_ARGS: missing required argument '<name>'` instead of reading `0`.
- Primitive placement kwargs apply in order `rot -> z0 -> at`: `at=(x,y,z)` translates the primitive
  center by `(x,y,z)` (or places copies at each point when `at` is an array of positions, creating a
  multi-shell cutter). `cut(a, b)` is equivalent to subtracting `b` then `cut` sequentially.
- Default `eval` / `verify` without `--scene` uses only the last `part`; pass `--scene` for full assemblies.

## Global flags

| Flag | Meaning |
|---|---|
| `--json` | Emit machine-readable JSON instead of human text. Still prints JSON for `-q`/`--quiet`. |
| `-q`, `--quiet` | Suppress human text lines; `--json` still prints JSON. |

## 1. `vbuilder spec [topic] [--json]`

Print the vbuilder-pipe specification. Topics: `core` (default, bare `vbuilder spec`),
`materials`, `scene`, `cli`, `all`. Always headless, fast, exit 0, never opens a window. Bare
`vbuilder spec` is the BlackEngine smoke test.

The topic may also be passed as `--topic T` or `--topic=T`.

`--json` emits schema `vbuilder.spec/1` with `language: "vbuilder-pipe"`,
`language_version: "0.1"`, `extension: ".vbuilder"`, `version: "0.2.4"`.

## 2. `vbuilder eval [options] [script.vbuilder|-]`

Evaluate a `.vbuilder` script. Source: file positional, `--script TEXT` inline, or `-` / omitted
positional for stdin. Stdin reads lines via `Io.ReadLine()` until a blank line or EOF; input
must not contain blank lines — prefer a file or `--script` for multi-line scripts with blanks.

- Without `--scene`: exports/reports the last mesh (`s.last`).
- With `--scene`: uses all named `part` parts (`s.parts`).
- By default `eval` only prints per-part summary and writes files ONLY when `--out` or `--render`
  is given.

| Flag | Type / default | Meaning |
|---|---|---|
| `--script TEXT` | string | Inline script source (alternative to the file positional). |
| `--scene` | bool | Select all `part` parts. |
| `--strict` / `--no-strict` | default strict | Strict gate fails with `E_WATERTIGHT` exit 1 BEFORE writing any output files if any selected part has open/non-manifold edges. |
| `--out PATH`, `-o PATH` | repeatable | Mesh output: `.glb`, `.obj`, `.stl`, `.ply`. `.png` via `--out` is rejected with a hint to use `--render`. |
| `--render PATH.png` | path | Render a PNG preview. PNG is the only encoder: any other extension (`.jpg`, `.webp`, …) fails with exit 1 `E_RENDER_EXT` and writes nothing. |
| `--size WxH` | `1200x900` | Preview resolution. |
| `--width N`, `--height N` | int | Preview resolution; used alongside or instead of `--size WxH`. |
| `--view` | `iso` | One of `iso`, `front`, `back`, `left`, `right`, `top`, `bottom`, `quad`. Invalid value exits 2; never silently falls back. |
| `--preview` | bool | Sets size `400x300`; requires `--render PATH.png` else exit 2. |
| `--ascii` | bool | ASCII output for STL/PLY. |
| `--format glb\|obj\|stl\|ply` | — | Override output format from extension inference; unsupported formats like `3mf` exit 2. |
| `--set name=value` | repeatable | Override the first matching `let name = ...` binding RHS in source, preserving line numbers. Exits 1 `E_SET_UNKNOWN` if `name` has no matching `let` binding; malformed `name=value` exits 1 `E_SET_FORMAT`. Values are literal RHS expressions (numbers like `--set width=20`; tuples like `--set pos="(1,2,3)"`). |
| `--export-scale F` | number | Override export position multiplier `unit_scale`; default script `unit_scale`. |
| `--trace` | bool | Include `"stages"` trace array in JSON and stage lines in text; enables trace records. |
| `--until-stage N`, `--stage N` | int | Run pipe chains only through stage N. Stage 0 is the base primitive; stage k is after the k-th `|>`. |
| `--dump-dir DIR` | dir | Write intermediate stage `.obj` meshes and final quad PNG into `DIR`; implies `--trace`. |

## 3. `vbuilder trace <file.vbuilder>|- [options]`

Run the script with stage trace enabled. Output includes an ordered `stages` array.

Stage element fields:

| Field | Type | Notes |
|---|---|---|
| `seq` | int | Stage sequence number. |
| `pipeline` | string | Pipeline / part identifier. |
| `stage` | int | Stage number: 0 base primitive/initial expression; k after k-th `|>`. |
| `op` | string | Operator / function name. |
| `args` | string | Argument summary. |
| `in_v` | int | Input vertex count. |
| `in_t` | int | Input triangle count. |
| `v` | int | Output vertex count. |
| `t` | int | Output triangle count. |
| `in_bbox_min` | string | Input bbox min as `"x,y,z"` string. |
| `mesh_hash` | string | Deterministic geometry hash. |
| `watertight` | bool | Output closed manifold. |
| `boundary_edges` | int | Output boundary edge count. |
| `volume` | number | Output volume, script units³. |
| `ms` | number | Elapsed milliseconds for the stage. |

| Flag | Meaning |
|---|---|
| `--script TEXT` | Inline script source (alternative to the file positional). |
| `--json` | Emit `vbuilder.report/1` JSON with `stages`. |
| `--scene` | Select all `part` parts. |
| `--strict` / `--no-strict` | **`trace` defaults to non-strict (`strict=false`) unless `--strict` is passed**, so broken intermediate pipelines can be traced and bisected. |
| `--until-stage N`, `--stage N` | Run only through stage N. |
| `--dump-dir DIR` | Write per-stage mesh `.obj` files and a final quad preview PNG into DIR; listed in `written`. |
| `--out PATH` | Repeatable mesh export. |
| `--set k=v` | Repeatable binding override (same semantics as `eval`). |
| `--size WxH`, `--width N`, `--height N` | Preview resolution for the dumped quad PNG. |
| `--view` | One of `iso`, `front`, `back`, `left`, `right`, `top`, `bottom`, `quad`. |

`trace` rejects `--render`, `--preview`, `--full`, `--quiet`/`-q`, `--ascii`, `--format`,
`--export-scale`, `--trace` with exit 2 (unknown/unsupported flag); do not pass them to
`trace`.

**Bisection workflow:** run `trace` → find the first stage where `boundary_edges` jumps > 0,
`watertight` turns false, or volume/bbox jumps unexpectedly → re-run `trace --until-stage k-1`
or export that stage with `-o` / `--dump-dir` and render the quad PNG.

## 4. `vbuilder verify [--script TEXT] <file.vbuilder>|- [--json] [--scene] [--strict|--no-strict] [--set k=v]`

Run the script AND built-in geometry validation AND every script `check` assertion. Exits `0`
only if ALL pass; exits `1` on any failure with per-failure details and hints.

`verify` accepts only `--json`, `--scene`, `--strict` / `--no-strict`, `--set`, and
`--script TEXT`; it rejects `--out`, `--render`, `--dump-dir` and other export/render flags
with exit 2.

Built-in checks per selected part: finite coordinates (`finite`), zero degenerate triangles
(`degenerate == 0`), watertight closed manifold (`watertight` true / boundary edges 0 and
non-manifold edges 0), positive volume (`volume > 0`), non-empty mesh (`tris > 0`).

JSON schema `vbuilder.verify/1`:

| Field | Notes |
|---|---|
| `schema` | `"vbuilder.verify/1"`. |
| `ok` | bool. |
| `elapsed_ms` | number. |
| `unit` | string. |
| `mesh_hash` | Deterministic hash of the combined target mesh. |
| `parts` | Object mapping part name → diagnostics: `mesh_hash`, `watertight`, `volume`, `tris`, `boundary_edges`. |
| `stages` | Compact `{seq, pipeline, stage, op, v, t, watertight, mesh_hash}` array. |
| `checks` | Array of `{name, part, ok, expected, actual}`. Built-in checks carry the part name; script assertions carry the target or `"script"`. `expected`/`actual` are strings. |
| `warnings` | Array of `{code, part, message, hint}`. |
| `error` | Optional `{code, message, line, column, hint}` when the script itself failed to execute. |

`vbuilder.verify/1` is distinct from `vbuilder.report/1` used by `eval`/`trace`/`inspect`/
`convert`.

## 5. `vbuilder inspect [options] <file>`

Read `.glb`, `.obj`, `.stl`, `.ply` via `Formats.read_model` and output per-part diagnostics
(text lines or `--json` `vbuilder.report/1` with `inspected`, `all_watertight`,
`total_faces`, `total_verts`, `parts`).

| Flag | Meaning |
|---|---|
| `--json` | Emit report JSON. |
| `--full` | Add detailed topology fields (`weld_verts`, `edges`, `inconsistent_edges`, `boundary_loops`, `euler`, `degenerate`, `signed_volume`). |

Bad/unreadable file → exit 1 (with `--json`, `ok:false` error object). Note: imported GLB
from external sources may be triangle soup / non-indexed; `diagnose` welds vertices at a
`1e-5` tolerance before counting edges for watertightness.

## 6. `vbuilder convert <input> -o <out> [options]`

Input is a `.vbuilder` script OR `.glb`/`.obj`/`.stl`/`.ply` model. Repeatable `-o`/`--out`
outputs `.glb`, `.obj`, `.stl`, `.ply`, or `.png` (`.png` renders a preview instead of a mesh).
`convert` does NOT accept `--script`; script input is passed as the input file path. At least
one `-o` is required (exit 2 otherwise).

| Flag | Meaning |
|---|---|
| `--scene` | For script input: select all `part` parts. |
| `--strict` / `--no-strict` | Default strict true; fail on non-watertight before writing. |
| `--ascii` | ASCII STL/PLY. |
| `--json` | Emit report JSON. |
| `--size WxH` | Preview resolution for `.png`. |
| `--view V` | Preview view. |
| `--format glb\|obj\|stl\|ply` | Format override. |
| `--set k=v` | Binding override. |
| `--export-scale F` | Export scale override. |

Exits 2 if no `-o` given.

## 7. `vbuilder gui [file.vbuilder] [--gui-exe PATH] [--capture OUT.bmp] [--json]`

Launches the separate native 3D editor GUI binary (`vbuilder-gui[.exe]`, built from `src/gui.wang`).
Never called implicitly by headless commands.

- Subcommand flags: optional positional file (`.vbuilder` / `.vb` script or `.glb`/`.obj`/`.stl`/`.ply` model),
  `--gui-exe PATH`, `--capture OUT.bmp` (forwarded to GUI for smoke capture), `--json`.
- Lookup order: `--gui-exe PATH` → `VB_GUI_EXE` env → `build/bin/vbuilder-gui[.exe]` →
  `build/gui/vbuilder[.exe]` → `vbuilder-gui` / `vbuilder-gui.exe` in cwd. Missing → exit 1 `E_GUI_NOT_FOUND`.
- Build: `pwsh -NoProfile -File ./scripts/build.ps1 -WithGui` (GUI is always built with `--no-plugins`
  pure AOT regardless of CLI `-Plugins` mode).

### Standalone GUI binary (`vbuilder-gui`)

Flags: `[file.vbuilder|model] [--preset bracket|flange|parts] [--scene] [--capture out.bmp] [--capture-delay N] [--json] [--yaw D] [--pitch D] [--zoom Z]`.

UI panels:
- Left: 3 presets, material palette (click inserts `|> material("...")` at cursor), clickable outline (jumps cursor to symbol line).
- Center: orbit 3D viewport (CPU Z-buffer Gouraud + specular shaded into BGRA texture uploaded to GPU). Left-drag rotates, wheel zooms, right-drag pans.
- Right: live script editor with line numbers, cursor line highlight, insert/backspace/enter indent/tab/arrow keys. Click code area to focus.
- Bottom bar: `Re-eval`, `Strict` toggle, `Scene` toggle, `Format` (pure Wang formatter + re-eval), `Save` (`Ctrl/Cmd+S`), `Export GLB`, `Reload File`. `F5` or `Ctrl/Cmd+Enter` re-evaluates; `Esc` quits when viewport focused.

`--capture` writes BMP via the native backend (`Metal` on macOS, `D3D12` on Windows) and emits
`{"schema":"vbuilder.gui.capture/1","ok":true,...}` with `--json`. Capture is a smoke aid; Metal and DX12 have both been verified with real on-screen renders.

## 8. `vbuilder mcp`

Start the pure Wang MCP stdio server. JSON-RPC 2.0 newline-delimited JSON (NDJSON), NOT
`Content-Length` framing. Exits 0 cleanly when the client closes stdin (EOF) or sends a blank
line. Never prints non-JSON noise to stdout.

See [docs/mcp.md](mcp.md) for the protocol, tool tables, result shapes and client configs.

## 9. `version` and `help`

- `vbuilder version` prints `vbuilder 0.4.0`, exit 0.
- `vbuilder help` prints the built-in CLI usage text (commands and flags), exit 0; `vbuilder spec` prints the language specification (`spec --help` is not needed).
- `vbuilder spec` prints the full vbuilder-pipe specification (see §1).

## 10. Concrete examples

```powershell
# Bare spec smoke test (headless, exit 0)
./build/bin/vbuilder spec

# 1. Verify a script with JSON report
./build/bin/vbuilder verify examples/bracket.vbuilder --json

# 2. Evaluate last mesh, export GLB and render an iso preview
./build/bin/vbuilder eval examples/bracket.vbuilder --out build/bracket.glb --render build/bracket.png --view iso

# 3. Multi-part scene: export every part together
./build/bin/vbuilder eval examples/sphere_cone_stack.vbuilder --scene --out build/stack.glb --render build/stack.png --view quad

# 4. Batch variants via --set
./build/bin/vbuilder eval examples/variants.vbuilder --set width=80 --set height=12 --out build/plate-80.glb
./build/bin/vbuilder eval examples/variants.vbuilder --set width=100 --set height=16 --out build/plate-100.glb

# 5. Trace with stage dump directory
./build/bin/vbuilder trace examples/flange.vbuilder --dump-dir build/trace-flange

# 6. Bisect a broken part at an earlier stage
./build/bin/vbuilder trace examples/flange.vbuilder --until-stage 2 --out build/stage-2.stl

# 7. Inspect an exported model
./build/bin/vbuilder inspect build/bracket.glb --full

# 8. Convert between mesh formats
./build/bin/vbuilder convert build/bracket.glb -o build/bracket.stl -o build/bracket.obj

# 9. Render a quick ASCII-sized preview
./build/bin/vbuilder eval examples/quad_plate.vbuilder --preview --render build/quad.png

# 10. Launch the native Metal/DX12 GUI (CLI forwards file + --capture + --gui-exe)
./build/bin/vbuilder gui examples/flange.vbuilder

# Standalone GUI binary (--preset / --scene / --capture-delay / --yaw / --pitch / --zoom also supported)
./build/bin/vbuilder-gui examples/flange.vbuilder --capture build/flange.bmp

# 11. MCP server over stdio (NDJSON)
./build/bin/vbuilder mcp
```

## stdout / stderr behavior

- Success: human text goes to stdout; `--json` report goes to stdout.
- Failure: text error goes to stderr; `--json` error object goes to stdout.
- `eval`/`convert` write files only when `-o`/`--render` are given; `trace` writes only when
  `-o`/`--dump-dir` is given; `verify` writes no files. Each command rejects flags that do not
  belong to it (exit 2).
- Unknown flags and unsupported formats fail explicitly with exit 2; they are not silently
  ignored.

## 9. `vbuilder fmt <file.vbuilder|-> [--check] [--write|-w] [--json]`

Pure Wang source formatter: CRLF→LF, strips trailing spaces, collapses blank runs, preserves
full-line and inline `#` comments, normalizes **4-space** indentation (`|>` continuation = +1 level,
continuation args inside pipes = +1 level), spaces after commas and around `|>` (strings untouched).
Idempotent; all 11 repo `examples/*.vbuilder` pass `fmt --check` unchanged.

- Default: prints formatted text to stdout.
- `--write` / `-w`: overwrites the target file (not applicable to `-` stdin).
- `--check`: exits `0` when already formatted, `1` when changes are needed (for CI/editor pre-commit).

## 10. `vbuilder symbols <file.vbuilder|-> [--json]`

Pure syntax-only symbol extraction (does not evaluate geometry or trigger `E_MESH_EMPTY`).
Error-tolerant per statement: on documents with a syntax error in one statement, earlier valid
`let` and `part` symbols are still returned.

- Default output: `line:col kind name` per line.
- `--json`: `{"schema":"vbuilder.symbols/1","ok":bool,"symbols":[{"name","kind","line","col","text"}...]}` (1-based line/col).

## 11. `vbuilder lsp [--stdio]`

Pure Wang LSP server over stdin/stdout using standard `Content-Length: N\r\n\r\n` framing
(incremental `Io.ReadChunk` byte reader, handles arbitrary chunk splits and UTF-8 multibyte boundaries).

Capabilities: `textDocumentSync` (Full=1, openClose), `completionProvider`, `hoverProvider`,
`documentSymbolProvider`, `definitionProvider`, `documentFormattingProvider`, `publishDiagnostics`
(on `didOpen` / `didChange`). Lifecycle: `initialize`, `initialized`, `shutdown` → `exit`
(exit code 0 after shutdown, 1 otherwise); unknown requests return JSON-RPC `-32601`.

### VS Code extension

Source in `editors/vscode/` (language id `vbuilder-pipe`, extension `.vbuilder` only so `.vb` is not hijacked from VB.NET).
Zero npm dependencies: talks to `vbuilder lsp --stdio` and adds a "vbuilder: Open Current File in Native 3D Editor" command.

Build package (pure PowerShell 7, no `vsce`/npm/Python):
```powershell
pwsh -NoProfile -File ./scripts/build-vsix.ps1
# Produces build/vsix/vbuilder-0.2.4.vsix; install via:
code --install-extension ./build/vsix/vbuilder-0.2.4.vsix
```
Set `vbuilder.executablePath` in VS Code settings if `vbuilder` is not on `PATH` (point it at the pure AOT binary).

## 12. `vbuilder project <init|check|build>` (and `vbuilder init` alias)

Pure Wang project workflow for maintainable model repositories (schema `vbuilder.project/1`).
Test models fetched from external Releases are cached under `.cache/assets/` and never committed.

```powershell
# Scaffold a new project (8 files: manifest, model, scene, external.json, .gitignore, README, fetch script, screenshots/README)
vbuilder project init my-asset --name MyAsset --json
# Short alias:
vbuilder init my-asset

# Batch verify sources + sceneSources; --include-external also audits cached external models
# against min_faces / require_watertight from assets/external.json
vbuilder project check my-asset --json
vbuilder project check my-asset --include-external --json
# Audit against an arbitrary cache directory (also enables --include-external):
vbuilder project check my-asset --external-dir .cache/assets --json

# Batch build to GLB + PNG preview (default outDir from manifest or <dir>/dist), re-inspects GLB round-trip
vbuilder project build my-asset --out my-asset/dist --size 800x600 --json
vbuilder project build my-asset --no-render --json
```

Exit codes & JSON errors:
- `0`: success (`"ok":true`).
- `1`: runtime/manifest/check/build failure (`E_EXISTS` on re-init without `--force`, `E_MANIFEST` missing/malformed manifest, `E_SCHEMA` unsupported schema, `E_CHECK` verification failed, `E_BUILD` build/round-trip failed). `--json` prints pure `vbuilder.project.*` JSON on **stdout** and a short `CODE: message` line on **stderr**.
- `2`: usage error (`E_USAGE`, e.g. unknown `project` subcommand).

## 13. External model fetcher: `scripts/fetch-assets.ps1`

Pure PowerShell 7 downloader for `vbuilder.assets/1` manifests (`assets/external.json` in this repo points to public GitHub Release `models-v1` in `neko233-com/vbuilder-open-library`).

```powershell
# Download all 5 test models (anime-character.glb, level-blockout.glb, stress-highpoly.glb, level-blockout.obj, open-sheet.obj)
pwsh -NoProfile -File scripts/fetch-assets.ps1 -Json

# Useful options:
#   -Manifest <path-or-url>  Local manifest, or remote https manifest
#   -CacheDir <dir>          Default .cache/assets (next to manifest's project root)
#   -Only <names-or-patterns>  Filter by item name/id (supports wildcards like 'anime-*')
#   -VerifyOnly              Never download; verify existing cache hashes and fail if missing/tampered
#   -Offline                 Never touch network; fail on uncached https items
#   -IncludeBundle           Also fetch bundle zip if manifest defines bundle
#   -Retries <N>             Max download attempts per item (default 3, backoff 1s/2s/...)
#   -TimeoutSec <sec>        Per-attempt HTTP timeout (default 120)
```

Every item downloads to a `.<pid>.part` file, verifies SHA-256 (and `bytes` when present), then atomically moves into cache. Cache hits skip network after hash check. Project-generated projects embed an identical `scripts/fetch-assets.ps1` (kept in sync by `scripts/check-repo-hygiene.ps1`).

### Path handling

Input scripts, project directories, and `-o` output paths accept both paths relative to the caller's current working directory and absolute paths outside it (including non-existent nested output directories). Path access temporarily pins the nearest existing parent directory as the sandbox root and restores the original cwd root afterwards.

## 12. `vbuilder anim` and `vbuilder rig`

Character animation without a DCC tool. Full naming spec and pipeline details:
[docs/ANIMATION.md](ANIMATION.md).

| Command | What it does |
|---|---|
| `anim names` / `anim list` | print the 20 built-in clips (name, length, loop/once, track count); `--json` adds rigs and the naming rule |
| `anim spec` | print the naming template plus category, length, playback and intent per clip; `--json` for machines |
| `anim bake <file.vbuilder> --rig humanoid\|animal_humanoid --height N --anim all\|idle,walk -o out.glb [--scene\|--last]` | eval the script, bind weights, write a skinned GLB with one animation per clip |
| `anim pose <file.vbuilder> --anim walk --time 0.4 --render out.png --view iso [--size WxH]` | CPU-skin one frame and render it with the built-in rasterizer (`--render` only accepts `.png`) |
| `anim retarget --anim walk,attack --from humanoid --to animal_humanoid [--height] --json` | report per-clip track mapping (`sourceTracks`, `targetTracks`, `mappedTracks`, `derivedTracks`) |
| `anim check <char.glb> [--require-core] [--json]` | validate a skinned GLB: joint mapping coverage, channel/sampler bounds, weight sums, quaternion norms, required clip coverage (`schema vbuilder.check/1`); exit 3 when required clips are missing |
| `anim inject <char.glb> [-o out.glb] [--anim all\|idle,walk] [--keep-existing] [--json]` | retarget the built-in library onto an imported skeleton, keeping its mesh/skin/hierarchy intact (`schema vbuilder.inject/1`) |
| `anim preview <char.glb> [--anim walk] [--time 0.3] --render out.png [--view iso] [--size WxH]` | CPU linear-blend-skin one frame of the file's own animation and render it; `--anim` omitted = bind pose (`schema vbuilder.preview/1`) |
| `rig list` | list rig kinds and bone counts |
| `rig info [--rig humanoid\|animal_humanoid] [--height 1800] [--json]` | bone names, parent indices and head/tail positions (`schema vbuilder.rig/1`) |

```powershell
./build/bin/vbuilder anim spec
./build/bin/vbuilder anim bake examples/hero_champion.vbuilder --rig humanoid --anim all -o build/hero.glb --scene
./build/bin/vbuilder anim pose examples/beastfolk_scout.vbuilder --rig animal_humanoid --height 1700 --anim run --time 0.3 --render build/beast_run.png --view iso
./build/bin/vbuilder anim retarget --anim walk,attack,death --from humanoid --to animal_humanoid --json
./build/bin/vbuilder anim check demo/models/hero-champion.glb --require-core --json
./build/bin/vbuilder anim inject hero.glb -o hero-rigged.glb --anim all --json
./build/bin/vbuilder anim preview hero-rigged.glb --anim walk --time 0.3 --render build/walk.png
```

## 14. `vbuilder addon <list|info|run|enable|disable|catalog>` (Blender-style add-ons)

Add-ons are `plugin.json` manifests with a `blenderAddon` block (category, panel, hotkey, templates)
discovered under `examples/addons/`, `examples/plugins/`, `plugins/` and `.vbuilder/plugins/`.

| Subcommand | Notes |
|---|---|
| `addon list [--json]` | Returns `vbuilder.addon.list/1` with category, panel, hotkey, commands, enabled and consent state. |
| `addon info <id> [--json]` | Full add-on manifest summary (`plugin_summary_json`). |
| `addon run <id> [--args JSON] [--json]` | Invokes the primary contributed command; `result_json` contains a verified `.vbuilder` script. |
| `addon enable|disable <id>` | Shared disabled list in `.vbuilder/plugin-state.json`. |
| `addon catalog [--json]` | Returns `vbuilder.addon.catalog/1`: honest Blender-to-vbuilder operator/panel mapping. |

Capabilities (`script:eval`, `log`) are never auto-granted; run
`vbuilder plugin grant <id> script:eval,log` once before `addon run`. MCP exposes
`addon_list`, `addon_catalog`, `addon_info`, `addon_run` plus each add-on's contributed
`mcpTools`. See [docs/addons.md](addons.md) and [docs/blender-comparison.md](blender-comparison.md).

### Blender-grade modeling operators (v0.6.0)

`rounded_box`, `revolve`/`lathe`, `sweep`/`tube`, `bevel`, `inset`, `subdivide`, `smooth`,
`decimate`, `weld`, `flip`, `recalc`/`recalc_normals`, `hollow`/`solidify`, `uv`.
Every operator is strict-gate verified; see `docs/spec.md` §5–6 and `docs/addons.md`.
