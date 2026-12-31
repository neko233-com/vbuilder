# Plugins, precise agent edits, and human/agent coexistence

vbuilder uses an **OpenIDEA-inspired** plugin architecture adapted to a 100% pure-Wang
toolchain. Two runtimes share one manifest, capability ledger, contribution registry,
and CLI + MCP control surface:

| Runtime | Primary use | Mechanism |
|---|---|---|
| `wang` (default) | Native `.wang` plugins, hot source reload/unload | Fresh Wang VM staging on every call; no host binary rebuild |
| `wasm` (optional) | Strongly sandboxed plugins | Pure-Wang WASM v1 core-module interpreter (`src/Wasm.wang`) + JSON IR emitter (`src/WasmEmit.wang`) |

The user guidance is explicit: **native `.wang` is the convenient default** because Wang
already has first-class hot module loading/unloading; the WASM backend stays available
when a hard sandbox boundary is desired.

## 1. OpenIDEA architecture mapping

| OpenIDEA | vbuilder |
|---|---|
| WIT package `openidea:plugin` + worlds | `vbuilder.plugin/1` manifest + `vb:wang-plugin/1` / `vb:plugin/1` ABI |
| `wasmtime` Store, one actor per plugin, epoch/fuel/memory caps | `WasmStore` (fuel, linear memory pages, call depth 32) for WASM; isolated staged Wang VM per `.wang` call |
| Capability manifest + risk + grant ledger + consent | `capabilities` + risk catalog + `.vbuilder/grants.json`; missing grant → `E_DENIED` and graceful degradation |
| `ExtensionRegistry::prepare/commit`, declarative contributions | `contributes.commands`, `contributes.mcpTools` validated at `load_plugin`; disabled plugins removed from `tools/list` |
| `lifecycle` activate/deactivate, `commands.run`, `event-handler` | `plugin enable/disable`, `plugin call`, `plugin grant/revoke`, `plugin reset`; activation events recorded in manifest |
| Crash backoff / Failed / idle reclaim | `.vbuilder/plugin-state.json`: activations, crashes, `Active`/`Failed` after 3 consecutive crashes, `plugin reset <id>` recovers |
| `ide-host::plugins` shared by desktop & `openidea-server` | `src/Plugin.wang` shared by CLI and MCP stdio server; no GUI import |
| Sandbox: no preopened dirs / env / net; host calls only | WASM imports restricted to `vb:host/*`; `.wang` plugins receive a capability-gated `Ph.HostState`; `fs:*` resolves inside workspace root with `..` rejection |

**Trust boundary (honest):** a native `.wang` plugin runs in a Wang VM child process with
the workspace as cwd; the `HostState` methods enforce declared capability grants, but the
Wang stdlib itself is not a syscall sandbox. Install only plugins you trust (same model as
trusted-workspace VS Code extensions). For untrusted code use `runtime: "wasm"`, whose
import table, memory, fuel and call depth are validated before execution.

## 2. Native `.wang` plugin (recommended)

Directory layout (`examples/plugins/parametric_box_wang/`):

```
plugin.json
src/plugin.wang
```

`plugin.json`:

```json
{
  "schema": "vbuilder.plugin/1",
  "id": "parametric_box_wang",
  "version": "0.1.0",
  "api": "vb:wang-plugin/1",
  "runtime": "wang",
  "entry": "src/plugin.wang",
  "capabilities": ["log", "script:eval"],
  "contributes": {
    "commands": [{"id": "parametric_box_wang.generate", "title": "Generate and verify a parametric box"}],
    "mcpTools": [{"name": "parametric_box_wang_generate", "description": "...", "commandId": "parametric_box_wang.generate"}]
  }
}
```

`src/plugin.wang` (no mutable globals, native-AOT ownership clean):

```wang
import "PluginHost.wang" as Ph;

pub fn run(req: json, host: Ph.HostState) -> json {
    const args = Ph.arg_json(req);
    const width = Ph.arg_num(args, "width", 60);
    const src = "part \"box\" = box(width=" + ToString(width) + ", depth=40, height=8)\n";
    const report = host.eval_script(src);   // requires "script:eval" grant
    if (report.StartsWith("E_DENIED")) { return host.envelope(false, "E_DENIED", report); }
    const _ = host.log("generated");        // requires "log" grant
    host.set_result(src);
    return host.envelope(true, "", "");
}
```

**Hot load / hot reload / hot unload:** on every `plugin call` / MCP `plugin_call`, vbuilder
copies the plugin's `.wang` sources plus the trusted kernel and `PluginHost.wang` into
`build/plugins/<id>/src/`, generates `_shim.wang`, and executes `wang run _shim.wang -- <request>`.
Editing a plugin `.wang` file takes effect on the **next call** with no vbuilder rebuild and
no GUI/MCP server restart. `plugin disable <id>` removes its contributions immediately;
`plugin enable <id>` restores them. No in-process mutable plugin state persists between calls,
so unload is complete by construction.

## 3. Optional WASM backend

`examples/plugins/parametric_box/` has `"runtime": "wasm"` and
`"wasm": "parametric_box.wasm.json"` (`vbuilder.wasmir/1` JSON IR). The emitter generates a
**standard WebAssembly v1 binary** (verifiable by `WebAssembly.validate` in Node/V8), and
`src/Wasm.wang` parses, validates and executes it with:

- Sections: custom, type, import, function, memory (max 1), global (const init), export, start, code, data
- Table/element/imported-memory/imported-global sections rejected (`E_WASM_SANDBOX`)
- Canonical LEB128 decoding, structured control flow (`block`, `loop`, `if`, `else`, `br`, `br_if`, `return`, `call`), i32/i64/f64 arithmetic, comparisons, memory load/store, `memory.size`/`grow`
- Host imports `vb:host/*`: `arg_len`, `arg_read`, `arg_num`, `format_template_z`, `result_write`, `result_read`, `script_eval`, `script_eval_z`, `script_eval_ok`, `log`, `log_z`, `fs_read`, `fs_write`
- Limits: fuel budget (manifest `limits.fuel`, default 2,000,000), linear memory pages (default ≤ 4), call depth 32

WASM plugins are authored in pure Wang as readable JSON IR; no Rust/C/Python toolchain is
required to build or run them.

## 4. Capabilities and consent ledger

```powershell
vbuilder-cli plugin capabilities --json
vbuilder-cli plugin grant parametric_box_wang script:eval --json
vbuilder-cli plugin grant parametric_box_wang log --json
vbuilder-cli plugin revoke parametric_box_wang script:eval --json
```

Grants live in `.vbuilder/grants.json` (`vbuilder.grants/1`). A plugin cannot self-grant:
the trusted shim / host injects only granted capabilities. Denied host calls return
`E_DENIED:<capability>` and appear in the result `denied` array.

## 5. Agent CLI + MCP dual mode

Every plugin operation is available in both native surfaces:

| CLI | MCP tool |
|---|---|
| `vbuilder-cli plugin list --json` | `plugin_list` |
| `vbuilder-cli plugin info <id> --json` | `plugin_info` |
| `vbuilder-cli plugin call <id> --args JSON --json` | `plugin_call` / contributed `<mcpTool>` |
| `vbuilder-cli plugin grant/revoke <id> <cap>` | `plugin_grant` |
| `vbuilder-cli plugin capabilities --json` | `plugin_capabilities` |
| `vbuilder-cli plugin enable/disable <id>` | `plugin_enable` |
| `vbuilder-cli plugin reset <id>` | (state file) |

Contributed `mcpTools` from enabled plugins appear dynamically in `tools/list` and route
to their `commandId`, equivalent to OpenIDEA's `plugin-mcp` world.

## 6. Precise agent edits + GUI coexistence

Agents should **read the structured outline, then apply a minimal CAS-checked patch**:

```powershell
# 1. Read structured scene outline (units, let_vars, parts with stages + line numbers, checks)
vbuilder-cli eval part.vbuilder --json   # geometry
# MCP: scene_state({ path: "part.vbuilder" })  -> vbuilder.scene.state/1

# 2. Check shared revision
vbuilder-cli session status part.vbuilder --json    # rev, sha256, actor, journal

# 3. Apply precise edits with base_rev (or base_sha256)
vbuilder-cli patch part.vbuilder --apply '{
  "base_rev": 1,
  "actor": "agent",
  "edits": [
    {"op": "set_let", "name": "width", "value": "80"},
    {"op": "insert_stage", "part": "plate", "index": 1, "stage": "translate(dx=2,dy=0,dz=0)"}
  ]
}' --json

# 4. Verify geometry
vbuilder-cli verify part.vbuilder --json
```

Supported `edits` operations (`vbuilder.patch/1`):

- `set_let` (`name`, `value`), `set_units` (`units`)
- `set_part_expr` (`part`, `expr`)
- `set_stage` / `insert_stage` / `remove_stage` (`part`, `index`, `stage` or `op_name`+`args`)
- `insert_part` (`name`, `expr`, `after`), `remove_part` (`name`)
- `insert_check` (`expr`), `set_check` (`index`, `expr`)
- `replace_line` / `insert_before` / `insert_after` (`line`, `text`), `delete_lines` (`start`, `end`)
- Optional `anchor` on any edit rejects a stale line with `E_PATCH_ANCHOR`
- `dry_run: true` returns the exact line diff without writing

**Coexistence protocol:** `.vbuilder/session.json` (`vbuilder.session/1`) stores per-script
`rev`, `sha256`, `actor`, and `last_op`; `.vbuilder/journal.ndjson` (`vbuilder.journal/1`)
is append-only. Clean scenes follow external edits unless `--no-reload` is set. The **Log** tab can refresh session history and reload saved scenes.
An agent with an older `base_rev` receives `E_CONFLICT` after session sync. Desktop Auto Save
compares the on-disk scene with its last saved contents. Divergent edits are written to a draft
in `build/recovery/`, not merged or applied over the agent's work.

For [live character work](../skills/skill-character-3d/SKILL.md), keep the editor on
the same project and patch its active saved pipe entry, not the manifest. Patches and
desktop saves recheck the saved text inside a short directory lock
(`.vbuilder/scene-write.lock` beside the script). Session and journal updates use a
separate lock under the CLI working directory. On a busy writer or conflict, stop and
read the latest state; never retry by dropping the base. These locks coordinate
participating writers, not arbitrary external programs. A clean editor keeps the
selected part by name on reload and retains the last valid scene if evaluation fails.

## 7. Remote plugin installation (git / HTTP)

```powershell
# git repository (https://, ssh://, git@, or file:// for local dev)
vbuilder-cli plugin install https://github.com/user/vbuilder-plugin.git --as my_plugin --ref v1.0 --json
vbuilder-cli plugin update my_plugin --json
vbuilder-cli plugin uninstall my_plugin --json
vbuilder-cli plugin sources --json

# HTTP(S) single-file plugin package (manifest JSON or vbuilder.wasmir/1 IR)
vbuilder-cli plugin install https://example.com/box.wasm.json --as http_box --json
```

Prepare → Consent → Commit → Activate:
- `git clone --depth 1 --config core.hooksPath=/dev/null` into `.vbuilder/plugins/<id>`;
  URL is argv-only (no shell), rejects shell metacharacters, records `commit` via `git rev-parse HEAD`.
- HTTP uses OS `curl` (`--max-time 15`, `--max-redirs 3`, `--max-filesize 2097152`) because
  native AOT does not include `Net.HttpFetch`. Only text JSON payloads are accepted; multi-file
  plugins use git. Records `sha256` of the fetched body.
- **Never auto-grants capabilities**: HTTP-installed WASM IR declares the capabilities its
  imports require, but all are denied until you run `plugin grant <id> <cap>` (or pass
  `--grant cap1,cap2` as explicit consent at install time).
- Failed installs roll back the staged directory; `plugin uninstall` verifies the path is
  inside `.vbuilder/plugins/` before removal and clears provenance + grants.

MCP equivalents: `plugin_install`, `plugin_update`, `plugin_uninstall`, `plugin_sources`.

## 8. Human GUI, precise "where to change", and Blender comparison

The default desktop opens with `vbuilder`. Pick a part in Layout and switch to Script
to locate the declaration. Use Object and Modify for stage edits, Log for session history.
The **.wang** tab lists discovered add-ons and can run a trusted generator explicitly.
Opening a project never executes a generator. See [desktop controls](cli.md#7-desktop-editor).

## 9. Blender-style add-on pack (`vbuilder-cli addon`)

The plugin host also understands the `blenderAddon` contribution block (`category`, `panel`,
`hotkey`, `templates`) so Blender-style add-ons are first-class citizens. Four native `.wang`
add-ons ship in `examples/addons/`: `quick_hardsurface`, `blender_lod_chain`,
`blender_character_sockets`, `blender_modifier_stack`. They appear in the GUI **.wang** tab and can be run directly from the GUI, `vbuilder-cli addon run <id>`, or MCP
`addon_run`. Consent rules are identical to all plugins: no capability is auto-granted.
Full guide: [docs/addons.md](addons.md).
