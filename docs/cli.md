# vbuilder CLI Reference

Headless binary: `build/bin/vbuilder`. All subcommands are headless except `gui`, which opens
a native window. The CLI never launches the GUI implicitly.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Success. |
| `1` | Runtime failure: script syntax/eval/check error, strict watertight gate failure, `verify` failed checks, `--set` unknown variable, inspect/convert input read failure, write/render failure, GUI launch failure. `--json` failures emit a clean JSON error/report with `ok:false`. |
| `2` | CLI usage error: unknown subcommand, unknown flag such as `--spp`, missing flag value, invalid `--size`/`--view`/`--format`/`--set`/`--until-stage`, unknown `spec` topic, missing positional file, too many positional files, `convert` without `-o`, `--preview` without `--render`. With `--json`, usage errors emit `{"schema":"vbuilder.report/1","ok":false,"error":{"code":"E_USAGE",...}}`. |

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
`language_version: "0.1"`, `extension: ".vbuilder"`, `version: "0.1.0"`.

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
| `--render PATH.png` | path | Render a PNG preview. |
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

GUI is **optional and deferred**; vbuilder is CLI-first. The `gui` subcommand launches the
separate optional native GUI binary; no headless command ever launches it implicitly.

**Accepted by the `vbuilder gui` subcommand:** an optional positional script/model path,
`--gui-exe PATH`, `--capture OUT.bmp` (forwarded to the GUI binary) and `--json`. Other flags
(`--preset`, `--scene`, `--capture-delay`) are rejected with exit 2 and belong to the standalone
GUI binary below.

Binary lookup order: `--gui-exe PATH` → `VB_GUI_EXE` env var → `build/bin/vbuilder-gui[.exe]` →
`build/gui/vbuilder[.exe]` (relative to cwd). Missing → exit 1 with `E_GUI_NOT_FOUND` and a
CLI-first hint; `--json` emits `ok:false` JSON. Unknown flags → exit 2.

Build GUI: `pwsh -NoProfile -File ./scripts/build.ps1 -WithGui` (places
`build/bin/vbuilder-gui` and builds `build/gui/vbuilder`). Also
`pwsh -NoProfile -File ./scripts/run-gui.ps1 -Script <path> -Capture <path>`.

### Standalone GUI binary

The GUI binary (`build/bin/vbuilder-gui` or `build/gui/vbuilder`, entry `src/gui.wang`) accepts:
`[file.vbuilder] [--capture out.bmp] [--preset bracket|flange|parts] [--scene] [--json]
[--capture-delay N]`.

### GUI controls

- **Left panel**
  - `All parts (N)` (`part_all`) and per-part buttons (`part_<i>`) to select a mesh.
  - Presets: `Bracket (CSG holes)` (`preset_bracket`), `Flange pipe` (`preset_flange`),
    `Multi-part assembly` (`preset_parts`).
  - Camera: `Iso`, `Front`, `Right`, `Top`; `Zoom+`, `Zoom-`.
- **Top bar**: path text field (`Open: ...`) + `Load` button. Enter a `.vbuilder` (or `.vb`)
  script path, or a model path (`.glb` / `.obj` / `.stl` / `.ply`), then press Enter or click
  `Load`.
- **Bottom bar**: `Export: ...` field + `Export` button (`.glb` / `.obj` / `.stl` / `.ply`),
  `Re-eval script`, `Strict: true/false` toggle, `Scene: true/false` toggle.
- **Canvas**: left-mouse drag on the 3D viewport to orbit; mouse wheel to zoom; arrow keys to
  orbit when no text field is focused; Esc to quit.

### Live reload

When an open `.vbuilder` / `.vb` file is loaded, the GUI polls file text every 500 ms and
re-evaluates automatically when the file changes on disk. Loaded model files do not auto-reload.

### Capture

`--capture <file.bmp>` (standalone binary only) saves the OpenGL backbuffer after
several frames (`--capture-delay N` = frame count, default 6) and exits 0; the parent
directory is created automatically. Example:
`./build/gui/vbuilder examples/quad_plate.vbuilder --capture cap_ok/shot.bmp --json` →
exit 0 and `{"ok":true,"capture":"cap_ok/shot.bmp","parts":12}` (client area 1280×840).

Two measured constraints of the current `wang-gui` backend:
- **Always BMP bytes:** `wang-gui` `mac_capture` writes BMP bytes unconditionally
  (54-byte BMP header + BGRA pixels), even if you name the file `out.png`. Always pass a
  `.bmp` filename (`--capture out.bmp`); convert to PNG afterwards with
  `sips -s format png out.bmp --out out.png` (or ImageMagick `magick`).
- **Path location:** use a path relative to (or inside) the process cwd. Wang sandbox
  file APIs reject paths outside the cwd sandbox (`SandboxViolation` ELOOP on `fs.exists`),
  so keep `--capture` and `--export` paths inside the run directory for portable runs.

BMP capture is a smoke verification aid, not a GPU or real-device validation.

## 8. `vbuilder mcp`

Start the pure Wang MCP stdio server. JSON-RPC 2.0 newline-delimited JSON (NDJSON), NOT
`Content-Length` framing. Exits 0 cleanly when the client closes stdin (EOF) or sends a blank
line. Never prints non-JSON noise to stdout.

See [docs/mcp.md](mcp.md) for the protocol, tool tables, result shapes and client configs.

## 9. `version` and `help`

- `vbuilder version` prints `vbuilder 0.1.0`, exit 0.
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

# 10. Launch the GUI with a script (CLI subcommand: file + --gui-exe only)
./build/bin/vbuilder gui examples/flange.vbuilder

# Standalone GUI binary (--capture / --preset / --scene / --json / --capture-delay live here)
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

# 12. Plugins, precise patch, and coexistence session
./build/bin/vbuilder plugin list --json
./build/bin/vbuilder plugin capabilities --json
./build/bin/vbuilder plugin grant parametric_box_wang script:eval --json
./build/bin/vbuilder plugin call parametric_box_wang --args '{"width":80,"depth":50,"height":12}' --json
./build/bin/vbuilder plugin enable parametric_box_wang --json

./build/bin/vbuilder session status part.vbuilder --json
./build/bin/vbuilder patch part.vbuilder --apply patch.json --json
./build/bin/vbuilder patch part.vbuilder --apply '{"edits":[{"op":"set_let","name":"width","value":"80"}]}' --dry-run --json
```

See [docs/plugins.md](plugins.md) for the full plugin manifest, capability catalog,
precise edit operations, CAS journal, and GUI/agent coexistence protocol.

# 13. Remote plugins + Blender comparison
./build/bin/vbuilder plugin install https://github.com/user/plugin.git --as my_plugin --json
./build/bin/vbuilder plugin update my_plugin --json
./build/bin/vbuilder plugin uninstall my_plugin --json
./build/bin/vbuilder plugin sources --json
./build/bin/vbuilder compare blender --json
./build/bin/vbuilder spec blender
```

# 14. Human GUI with precise "where to change" inspector
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui
./build/bin/vbuilder-gui examples/bracket.vbuilder --tab 0
# Tabs (cycle with Tab): Outline (exact line + patch locator), Edit (apply precise patch),
# Session (rev/actor/journal), Plugins (install/call/grant), Blender (capability overview).

# 15. Game asset export & generators
./build/bin/vbuilder asset human --height 180 -o assets/hero.vbuilder
./build/bin/vbuilder asset tilekit --grid 200 --wall 300 --thickness 20 -o assets/tilekit.vbuilder
./build/bin/vbuilder asset weapon --length 110 -o assets/sword.vbuilder
./build/bin/vbuilder export assets/hero.vbuilder --target blackengine|unity|ue5|gltf|blender|stl --profile character|level_tile|prop|weapon|generic --out assets/hero.glb [--native-obj PATH] [--manifest PATH] [--pivot floor|center_xz|center|origin] [--forward 0|90|180|270] [--json]
./build/bin/vbuilder spec coords
