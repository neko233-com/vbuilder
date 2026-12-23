# GEMINI.md

This repository is **vbuilder** — a pure-Wang 3D modeling CLI and native GUI with its own
scripting language `vbuilder-pipe` (`.vbuilder` files).

## Read first

1. `AGENTS.md` — authoritative engineering guide: build/test commands, hard constraints,
   architecture map, ownership rules, Wang gotchas.
2. `skills/vbuilder/SKILL.md` — agent-actionable vbuilder-pipe cheat sheet and CLI loop.
3. `docs/spec.md` — complete language reference; `docs/cli.md` — CLI flags and JSON schemas.

## Conventions

- Build with pwsh 7: `pwsh -NoProfile -File ./scripts/build.ps1` (headless) or
  `-WithGui` (GUI). See `AGENTS.md` for direct `wang` commands.
- Scripts are `vbuilder-pipe`, not Bob-Pipe / Sculta-Pipe compatible. Use the explicit `|>`
  operator; a single `|` is a syntax error.
- Headless / native tests pass before any windowed GUI smoke check.
- Do not commit or push without explicit owner authorization.

## MCP config (Gemini CLI)

Add the server to `.gemini/settings.json` in the project root (replace the absolute path):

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

The MCP server speaks newline-delimited JSON-RPC 2.0 over stdio. Relative file paths in tool
calls resolve against the server working directory; set `cwd` in the client or use absolute
paths. See `docs/mcp.md` for the full tool list and result shapes.
