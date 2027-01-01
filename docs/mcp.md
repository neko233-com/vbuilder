# vbuilder MCP Server

`vbuilder-cli mcp` starts a pure-Wang Model Context Protocol stdio server. It speaks JSON-RPC 2.0 as
**newline-delimited JSON (NDJSON)** — not `Content-Length` framing.

## 1. Lifecycle and framing

The read-only `film` tool accepts `{"action":"particles","path":"examples/beacon/beacon.film.json","frame":8}`
and `{"action":"audit","path":"examples/beacon/beacon.film.json","step":1,"max_particles":144,"max_particle_pixels":200000}`.
Use `expect_source` to pin the film revision. [Particle-cache export](film.md#particle-fx) is CLI-only.

- Transport: stdin/stdout, UTF-8, one JSON object per line.
- The server exits 0 cleanly when the client closes stdin (EOF) or sends a blank line.
- stdout never carries non-JSON noise; diagnostics go elsewhere.
- Malformed JSON returns a JSON-RPC `-32700` parse error; the server is not killed.
- `notifications/*` methods are accepted and ignored with no response.
- On Windows, the production stdio reader uses existing typed `Io.ReadChunk` with at most 65,536 bytes per read; it retains raw bytes until LF, preserves the existing one trailing CR removal, blank/end termination and final unterminated line, and validates the complete UTF-8 line before dispatch. Invalid UTF-8 returns a parse error; unrepresentable line length fails explicitly rather than imposing a new smaller protocol cap. Non-Windows retains its existing `Io.ReadLine` path. There is no raw Win32 stdin bridge, new permission or all-memory bound.

Focused native reader evidence: [Windows x64 witness](https://github.com/neko233-com/vbuilder/actions/runs/53172770698) used the [official scoped Wang 1.1.0 release](https://github.com/neko233-com/wang-lang/releases/tag/v1.1.0-windows-x64), CWANG=0 and in-tree PE, with read-only exact MSI payload extraction, no installation or compiler rebuild. Strict ownership 102 functions/5 modules, zero diagnostics; one PE32+ x64 executable (57,856 bytes, SHA-256 `e704b272c16c3fe1cb7a5f6efc1373a9ac219bbca9961ad0ddbe8a86ab0819c5`). Both actual redirected synthetic stdin cases matched independent raw output hashes: 65,559 bytes default read size (including complete 65,539-byte UTF-8 line, repeated CR, whitespace and final unterminated line), and 26 bytes forced one-byte reads (split UTF-8, malformed UTF-8, valid embedded NUL and blank termination before sentinel). All eight witness commands exited 0 with empty stderr; owned runner scratch removed. This qualifies the exact Reader-only native module, not full MCP dispatch or CLI native integration, Windows ARM64, the core standard `Io.ReadLine` implementation, or the entire application stock0.

## 2. Protocol handshake

- `protocolVersion`: `"2025-06-18"` (echoes the client `params.protocolVersion` when
  provided).
- `serverInfo`: `{ "name": "vbuilder", "version": "0.6.0" }`.
- `capabilities`: `{ "tools": { "listChanged": false } }`.

Supported methods: `initialize`, `ping`, `tools/list`, `tools/call`, `notifications/*`.

## 3. Tools

### `code_search` and `code_execute`

Use `vb.scene_state({path:input.path,compact:true,limit:32})` inside a program to page through a large script. Add `stages:true` for the selected page's pipelines. The direct `scene_state` tool retains the full outline.

Inside `code_execute`, use `vb.motion_compose` for project actions and retargeting, `vb.motion_sample` for pose checks and `vb.motion_edit` for ordered animation edits. The [bake workflow](agent.md#retarget-edit-and-bake-a-take) stages a new GLB or editable timeline with `vb.motion_bake`. A program can stage one bake or one source patch. Check the preview and repeat with the returned `commit_token` in `arguments.commit` to save. The three additional motion methods are discoverable through `code_search` and run only inside a program.

`vb.body_capture` and `vb.motion_solve` are [Code Mode methods](agent.md#solve-body-motion-from-a-local-recording). They return data in memory and do not add top-level MCP tools.

Start `vbuilder-cli mcp --code-mode` to expose just these two tools. Direct tool calls and plugin contributions are unavailable on that connection. The regular server supports both tools alongside the standard catalog.

```json
{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"code_search","arguments":{"name":"scene_state"}}}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"code_execute","arguments":{"code":"const s=vb.scene_state({path:input.path}); return {names:len(s.parts),sha:s.sha256};","input":{"path":"examples/bracket.vbuilder"}}}}
```

Read the JSON report from `result.content[0].text`. An unsuccessful program sets `isError` and returns diagnostics in that report. A runtime or syntax diagnostic includes a zero-based character position and one-based line and column. No bindings or loaded models carry over to the next request. The [program guide](agent.md#code-mode) covers operation discovery, examples, limits and the write protocol.

### `spec`

`{ "topic"?: string }` → text content with the spec text. Topic: `core`, `materials`, `scene`,
`cli`, `all` (default `core`).

### `eval`

`{ "script"?: string, "path"?: string, "scene"?: bool, "strict"?: bool, "out"?: string, "format"?: string, "overrides"?: string[] }`

- Evaluate an inline `script` or a script `path`.
- `scene`: select all `part` parts (default last mesh).
- `strict`: topology gate (CLI default strict; pass `false` to allow open meshes).
- `out`: write a mesh file (`.glb`, `.obj`, `.stl`, `.ply`); the server writes files only when
  `out` is explicitly given.
- `format`: override output format.
- `overrides`: repeatable `name=value` binding overrides (same semantics as CLI `--set`).

Result: text content with a `vbuilder.report/1` JSON. `isError: true` on failure.

### `render`

`{ "script"?: string, "path"?: string, "width"?: int, "height"?: int, "view"?: string, "scene"?: bool, "strict"?: bool }`

- `width` default 800; `height` default 600; `view` default `"iso"`.
- Result content array: a text report JSON object plus an image object
  `{ "type": "image", "data": "<base64 PNG>", "mimeType": "image/png" }`. `isError` bool.

### `inspect`

`{ "path": string, "full"?: bool }` → text content with a `vbuilder.report/1` JSON for the
read model. `full` adds detailed topology fields.

### `verify`

`{ "script"?: string, "path"?: string, "scene"?: bool, "strict"?: bool }` → text content with
a `vbuilder.verify/1` JSON. `isError = !ok`.

### `trace`

`{ "script"?: string, "path"?: string, "until_stage"?: int, "scene"?: bool }` → text content
with a `vbuilder.report/1` JSON containing the `stages` array. Trace uses non-strict mode by
default so broken intermediates can be bisected.

## 4. Result and error mapping

- Successful tool call: normal JSON-RPC result with `content` (text and/or image blocks).
- Tool execution failure: normal JSON-RPC result with `"isError": true` and error text in
  `content`; agents can self-correct from the message and hint.
- Report schemas:
  - `eval` / `render` / `inspect` / `trace` → `vbuilder.report/1`.
  - `verify` → `vbuilder.verify/1`.
- Error codes follow the CLI contract: `E_SYNTAX`, `E_UNKNOWN_FN`, `E_UNKNOWN_VAR`, `E_ARGS`,
  `E_VALUE`, `E_UNIT`, `E_CHECK`, `E_MESH_EMPTY`, `E_WATERTIGHT`, `E_SET_UNKNOWN`,
  `E_SET_FORMAT`, `E_OUT_EXT`, `E_WRITE`, `E_RENDER`, `E_INSPECT`, `E_READ`, `E_USAGE`,
  `E_GUI_NOT_FOUND`.

## 5. Path resolution and sandbox notes

- Relative file paths in tool calls resolve against the server working directory (`cwd`). Set
  the client `cwd` to the project directory, or pass absolute paths in tool calls.
- The MCP server does not launch the GUI. Headless evaluation writes files only when `out` is
  given; `render` returns an image block instead of writing to disk.
- Treat external scripts as untrusted; run them inside the intended cwd sandbox and review
  before any file-writing tool call.

## 6. Client configuration

Replace `/abs/path/to/vbuilder/build/bin/vbuilder-cli` with the real absolute binary path.

### Claude Code / Claude Desktop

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

### OpenCode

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

## 7. Smoke test

Pipe two JSON-RPC lines (plus a blank line to close stdin) to the binary:

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '' \
  | ./build/bin/vbuilder-cli mcp
```

Expected: an initialize result echoing protocol version and server info, followed by a
`tools/list` result listing `spec`, `eval`, `render`, `inspect`, `verify`, `trace`.

## 8. Agent plugin + precise edit tools

Beyond the original six tools, the server advertises:

| Tool | Purpose |
|---|---|
| `scene_state` | Structured outline (`vbuilder.scene.state/1`): units, `let_vars`, parts with ordered pipeline stages + line numbers, checks |
| `patch` | Apply `vbuilder.patch/1` semantic edits with `base_rev`/`base_sha256` CAS, optional `dry_run`; returns exact diff and new revision |
| `session_status` | Shared human/GUI + agent revision, sha256, actor, and per-script journal |
| `plugin_list` / `plugin_info` | Discover plugins, capability risk + grants, contributed commands/MCP tools |
| `plugin_call` | Invoke a plugin command; `.wang` plugins hot-reload on each call |
| `plugin_grant` / `plugin_capabilities` / `plugin_enable` | Consent ledger and enable/disable without host restart |

Enabled plugins' `contributes.mcpTools` are also injected into `tools/list` and dispatched
to their `commandId` (OpenIDEA `plugin-mcp` equivalent). See [docs/plugins.md](plugins.md).

## 9. Remote plugin tools

`plugin_install({url, as?, ref?, grants?})`, `plugin_update({id})`,
`plugin_uninstall({id})`, and `plugin_sources({})` install/maintain plugins from git
repositories or HTTP(S) JSON packages. Provenance (git commit or HTTP sha256) is stored in
`.vbuilder/plugin-sources.json`; capabilities are never auto-granted.

## 10. Game asset tools

`coords_spec({})` returns the coordinate standard table; `export_target({script|path, target,
profile, pivot, forward, out, native_obj?, manifest?})` runs the strict watertight/volume gate
and writes canonical glTF GLB + asset manifest + optional native-axis OBJ;
`asset_human({height_cm?, out?})` and `asset_tilekit({grid_cm?, wall_cm?, thickness_cm?, out?})`
generate watertight character blockout and modular level kit scripts.

### Agent request discovery

Call `agent` with `{"action":"spec"}` to get the per-request field rules. `tools/list` advertises only the common read/preview surface. [Measurements](agent.md#scene-editing-and-measurements), context pages and rig/attribute probes use JSON values directly. No publication, output path, texture import, static export or bake. Supply `dry_run:true` for import or inline apply. The registry does not grant filesystem access or execute a CLI string.

### `fbx_losses`

- No arguments.
- Returns `vbuilder.fbx.loss/1` describing retained/lost/unsupported skeletal FBX fields (hierarchy, bind pose, skin weights, animation clips, mesh/UV/material factors retained; textures/morph/cameras/lights/constraints/material graphs reported lost). Read-only.
