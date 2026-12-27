# Agent Guide

Start with [project status](project-flow.md) for a .vproject. Discovery is read-only; --check explicitly verifies source and linked motion. The MCP tools project_status, views_inspect and views_compare do not publish assets. Use one selected argv, never run the entire action list. Existing models can be measured without fitting a new one.

How an AI agent (or a human) drives vbuilder in a tight, verifiable loop.

## 1. The closed loop

1. **Write** a `.vbuilder` script: `units(...)`, `let` parameters, `part "name" = ...`
   pipelines with `|>`, and `check` invariants right after each part.
2. **Verify** headless:

   ```powershell
   vbuilder-cli verify part.vbuilder --json
   ```

   `verify` runs built-in checks (finite coords, degenerate tris, watertight, positive volume,
   non-empty) plus every script `check`. Exit 0 only if all pass.
3. **Evaluate and inspect** the report:

   ```powershell
   vbuilder-cli eval part.vbuilder --json
   ```

   Read `parts` diagnostics and `warnings`. Without `--scene`, the target is `s.last`; with
   `--scene`, all `part` parts are selected.
4. **Render** a preview:

   ```powershell
   vbuilder-cli eval part.vbuilder --render build/preview.png --view quad
   ```

   `quad` renders a 2×2 grid of front / right / top / iso views. Use `--view iso` for a single
   3/4 view.
5. **Bisect** on any failure:

   ```powershell
   vbuilder-cli trace part.vbuilder --dump-dir build/trace
   vbuilder-cli trace part.vbuilder --until-stage 2
   ```

   Find the first stage where `boundary_edges` jumps > 0, `watertight` turns false, or volume
   / bbox jumps unexpectedly.
6. **Fix** the geometry, re-run `verify`, then **final export**:

   ```powershell
   vbuilder-cli eval part.vbuilder --out assets/model.glb
   ```

## 2. Reading human text lines

Per-part diagnostic line (`diag_text_line`) format:

```
<name>: F=<faces> V=<verts> WT=ok|NO vol=<volume> area=<area> [pieces=<components>] [g=<genus>] bbox=[<minx>,<miny>,<minz>]..[<maxx>,<maxy>,<maxz>] [B=<boundary_edges> NM=<non_manifold_edges> open_at=(<x>,<y>,<z>)]
```

- `WT=ok` — closed manifold; `WT=NO` — open or non-manifold.
- `pieces` — disconnected bodies (omitted when 1).
- `g` — genus (omitted when 0).
- `B` / `NM` — boundary / non-manifold edge counts, shown only when not watertight.
- `open_at` — midpoint of an open edge, the place to look first.

Warning line format:

```
warn [<CODE>] (<part>): <message> (hint: <fix>)
```

## 3. Warnings and concrete fixes

| Code | When it triggers | Fix |
|---|---|---|
| `W_OPEN_MESH` | A selected part is not a closed manifold (boundary / non-manifold edges). | Close boundary holes near `open_at`; ensure boolean cutters pass fully through the target; review the last `cut`/`union` stage. |
| `W_ALMOST_TOUCH` | Two parts have a tiny gap `0 < gap < 1% * min(max_dim_a, max_dim_b)` along one axis while overlapping on the other two axes. | Overlap them slightly for `union()` (an epsilon such as `0.1` mm), or separate them clearly beyond the contact tolerance. For separate shells use `join`. |
| `W_CUT_MISS` | A cutter's bbox does not overlap the body, so the cut was skipped. | Translate or resize the cutter so it overlaps and passes through the target solid. |
| `W_SCRIPT` | Other script-produced observation. | Review the script step that produced the warning. |

### CSG touching rules

- Exact coplanar touching faces can create sliver triangles and non-manifold shared edges. For
  boolean unions, overlap bodies by a small epsilon (e.g. `0.1` mm) and use `union`.
- Multi-body assemblies that should stay separate use `join` (alias `combine`); `components`
  counts the disconnected shells. Keep mirrored/duplicated copies disjoint (an air gap) so
  `join` does not stitch touching coplanar faces into non-manifold edges; if bodies should fuse,
  overlap them by an epsilon and use `union`.
- Cutters should extend beyond both faces of the body (e.g. cutter height larger than plate
  thickness, positioned with `z0` so it breaks the far side).

## 4. Parametric variants with `--set`

Drive dimensions from top-level `let` bindings, then override them per batch:

```vbuilder
units("mm")
let width = 60
let height = 8
let wall = 3

part "plate" = box(width=width, depth=width, height=height) |> material("steel")
check min_volume=1000
```

```powershell
vbuilder-cli eval plate.vbuilder --set width=80 --set height=12 --out build/plate-80.glb
vbuilder-cli eval plate.vbuilder --set width=100 --set height=16 --out build/plate-100.glb
```

`--set name=value` replaces the RHS of the first matching top-level `let` line while preserving
line numbers. Values are literal RHS expressions: numbers `--set width=20`, tuples
`--set pos="(1,2,3)"`. If `name` has no matching `let` binding, exit 1 `E_SET_UNKNOWN`;
malformed override exits 1 `E_SET_FORMAT`.

## 5. MCP client setup

The MCP server speaks newline-delimited JSON-RPC 2.0 over stdio. Relative file paths in tool
calls resolve against the server working directory (`cwd`); set the client `cwd` or use absolute
paths.

Replace `/abs/path/to/vbuilder/build/bin/vbuilder-cli` with the real absolute binary path.

### Claude Code (`.mcp.json`)

```json
{
  "mcpServers": {
    "vbuilder": {
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder-cli",
      "args": ["mcp"]
    }
  }
}
```

### Claude Desktop (`claude_desktop_config.json`)

```json
{
  "mcpServers": {
    "vbuilder": {
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder-cli",
      "args": ["mcp"]
    }
  }
}
```

### Cursor (`.cursor/mcp.json`)

```json
{
  "mcpServers": {
    "vbuilder": {
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder-cli",
      "args": ["mcp"]
    }
  }
}
```

### OpenCode (`opencode.json` / `.opencode/`)

```json
{
  "mcp": {
    "vbuilder": {
      "type": "stdio",
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder-cli",
      "args": ["mcp"]
    }
  }
}
```

MCP tools: `spec`, `eval`, `render`, `inspect`, `verify`, `trace`. Full parameter tables and
result shapes are in [docs/mcp.md](mcp.md).

## 6. Safety rules

- Never run untrusted geometry scripts outside a cwd sandbox without review. Scripts are
  deterministic and file writes are explicit, but still treat external scripts as untrusted.
- `--strict` is the default for `eval`/`convert`; the strict gate refuses to write any output
  when a selected part is open / non-manifold.
- `eval`, `verify`, `trace` do not write files unless `-o` / `--render` / `--dump-dir` are
  given.
- Unsupported flags and formats fail explicitly (exit 2); do not assume they are accepted.
- Do not treat a software rasterizer preview as a GPU or path-traced result.

## 7. BlackEngine integration

BlackEngine (`https://github.com/neko233-com/BlackEngine`) auto-pulls this public repository
as sibling `../vbuilder` through `ensure-vbuilder.ps1`, which runs `wang get .` and a native
`wang build-bin src/main.wang --backend native --no-plugins -o build/bin`, then smoke-runs bare
`vbuilder-cli spec` (must exit 0 fast).

Typical invocation from a BlackEngine project or script:

```powershell
# Export a GLB with PBR material, Z-up -> Y-up conversion and unit_scale
../vbuilder/build/bin/vbuilder-cli eval part.vbuilder --out assets/model.glb

# Render a preview alongside the model
../vbuilder/build/bin/vbuilder-cli eval part.vbuilder --out assets/model.glb --render build/preview.png --view iso
```

GLB output embeds PBR color/metallic/roughness and `asset.extras.unit_scale`, so models import
cleanly into BlackEngine, Blender, Unity, Unreal and Godot. The vbuilder skill in this repo
(`skills/vbuilder/SKILL.md`) can be copied or linked into BlackEngine's skills folder.

## 8. Quick failure → fix lookup

| Symptom | Likely cause | Action |
|---|---|---|
| `E_SYNTAX` near a pipe | Used single `|` or malformed stage | Use `|> name(...)`; check continuation ends/starts with `|>` |
| `E_ARGS` unknown kwarg | Typo or op called with primitive placement kwargs | Primitives take `rot`/`z0`/`at`; pipe stages use `translate(dx=..., dy=..., dz=...)`, `rotate(...)` |
| `W_CUT_MISS` | Cutter does not overlap body | Move cutter to overlap and extend through both faces |
| `W_ALMOST_TOUCH` | Parts near-touching along one axis | Overlap by epsilon for `union`, or `join` for separate shells |
| `E_WATERTIGHT` | Strict gate: open mesh before write | Close holes near `open_at`; re-run `verify`; `--no-strict` only for diagnostics |
| `E_SET_UNKNOWN` | `--set` name has no `let` | Add top-level `let name = <default>` |
| Stage hash/volume jumps | Bad transform or CSG stage | `trace --until-stage k-1`, dump stage mesh, inspect preview |

## 9. Precise modification & coexistence (recommended agent loop)

Do not rewrite whole `.vbuilder` files to change one dimension or stage. Use the
revision-checked precise edit protocol:

1. Read the structured outline via MCP `scene_state({path})` (or inspect the script's
   `let` / `part` / `check` lines) and the shared revision via `session_status({path})`.
2. Apply minimal semantic edits via MCP `patch` or `vbuilder-cli patch <file> --apply <patch.json>`:
   `set_let`, `set_stage`, `insert_stage`, `remove_stage`, `insert_part`, `remove_part`,
   `set_check`, `replace_line`, etc. Include `base_rev` (or `base_sha256`) and `actor`.
   Use `dry_run: true` to inspect the exact line diff first.
3. On `E_CONFLICT`, re-read the file (`session_status` gives `current_rev` and
   `current_actor`), understand the human/external edit, then rebase your patch.
4. Re-run `verify` and compare `mesh_hash`.

The GUI live-reloads committed patches and shows the session revision/actor; human edits
advance the revision as `actor: "external"` and prevent stale agent patches from
clobbering them. See [docs/plugins.md](plugins.md).

## 10. Plugins from CLI or MCP

```powershell
vbuilder-cli plugin list --json
vbuilder-cli plugin grant parametric_box_wang script:eval --json
vbuilder-cli plugin call parametric_box_wang --args '{"width":80,"depth":50,"height":12}' --json
```

Native `.wang` plugins (`runtime: "wang"`) hot-reload on every call and hot-unload via
`plugin disable`; optional WASM plugins (`runtime: "wasm"`) execute in a fuel/memory-limited
sandbox with capability-gated host imports. Plugins can also contribute their own MCP tools
that appear in `tools/list`. See [docs/plugins.md](plugins.md).
