# vbuilder MCP Server

`vbuilder mcp` starts a pure-Wang Model Context Protocol stdio server. It speaks JSON-RPC 2.0 as
**newline-delimited JSON (NDJSON)** — not `Content-Length` framing.

## 1. Lifecycle and framing

- Transport: stdin/stdout, UTF-8, one JSON object per line.
- The server exits 0 cleanly when the client closes stdin (EOF) or sends a blank line.
- stdout never carries non-JSON noise; diagnostics go elsewhere.
- Malformed JSON returns a JSON-RPC `-32700` parse error; the server is not killed.
- `notifications/*` methods are accepted and ignored with no response.

## 2. Protocol handshake

- `protocolVersion`: `"2025-06-18"` (echoes the client `params.protocolVersion` when
  provided).
- `serverInfo`: `{ "name": "vbuilder", "version": "0.2.0" }`.
- `capabilities`: `{ "tools": { "listChanged": false } }`.

Supported methods: `initialize`, `ping`, `tools/list`, `tools/call`, `notifications/*`.

## 3. Tools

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

Replace `/abs/path/to/vbuilder/build/bin/vbuilder` with the real absolute binary path.

### Claude Code / Claude Desktop

```json
{
  "mcpServers": {
    "vbuilder": {
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder",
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
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder",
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
      "command": "/abs/path/to/vbuilder/build/bin/vbuilder",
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
  | ./build/bin/vbuilder mcp
```

Expected: an initialize result echoing protocol version and server info, followed by a
`tools/list` result listing `spec`, `eval`, `render`, `inspect`, `verify`, `trace`.
