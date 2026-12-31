# Blender-style add-ons & modifier kit

vbuilder ships a Blender-inspired add-on layer on top of the pure-Wang plugin host
(`src/Addons.wang`, `src/BlenderOps.wang`). Add-ons are standard `plugin.json` manifests
with an optional `blenderAddon` block declaring category, properties panel, hotkey and
`.vbuilder` template scripts. They run as native `.wang` hot-reload plugins (or WASM
sandboxed modules) and contribute CLI commands, MCP tools, and entries in the GUI
**Plug** properties tab.

## Quick start

```powershell
# Discover bundled add-ons (and show category / panel / hotkey)
vbuilder-cli addon list
vbuilder-cli addon info quick_hardsurface

# Capabilities are never auto-granted: approve explicitly once
vbuilder-cli plugin grant quick_hardsurface script:eval,log

# Run an add-on; result_json is a verified watertight .vbuilder script
vbuilder-cli addon run quick_hardsurface --args '{"width":80,"depth":50,"height":24,"bevel":3}' --json

# Honest Blender -> vbuilder operator mapping
vbuilder-cli addon catalog --json
```

MCP exposes `addon_list`, `addon_catalog`, `addon_info`, `addon_run`, plus each
add-on's declarative `mcpTools` (e.g. `addon_quick_hardsurface_make`).

## Bundled add-ons (`examples/addons/`)

| Add-on | Category | Panel | Hotkey | Purpose |
|---|---|---|---|---|
| `quick_hardsurface` | Add Mesh | Modifiers | Ctrl+Shift+B | Beveled hard-surface box via `rounded_box` + `uv` + PBR material |
| `blender_lod_chain` | Optimization | Game Assets | Ctrl+Alt+L | LOD0/LOD1/LOD2 watertight decimate chain |
| `blender_character_sockets` | Character | Game Assets | Ctrl+Shift+C | Stylized heroine or 8-head human with named sockets & cloth-ready parts |
| `blender_modifier_stack` | Modifiers | Modifiers | Ctrl+Shift+M | `revolve` vase, `sweep` handle, `hollow` shell presets |

Each add-on reports `ok:true` only after `host.eval_script` verifies strict watertight
topology. Edit `src/plugin.wang` inside an add-on and the next call loads the new code
(source-level hot reload; no host rebuild).

## Writing an add-on

```json
{
  "schema": "vbuilder.plugin/1",
  "id": "my_addon",
  "version": "0.1.0",
  "api": "vb:wang-plugin/1",
  "runtime": "wang",
  "entry": "src/plugin.wang",
  "description": "...",
  "capabilities": ["log", "script:eval"],
  "blenderAddon": {
    "category": "Add Mesh",
    "panel": "Modifiers",
    "hotkey": "Ctrl+Shift+K",
    "templates": ["templates/example.vbuilder"]
  },
  "contributes": {
    "commands": [{"id": "my_addon.make", "title": "My Add-on"}],
    "mcpTools": [{"name": "my_addon_make", "description": "...", "commandId": "my_addon.make"}]
  }
}
```

```wang
import "PluginHost.wang" as Ph;

pub fn run(req: json, host: Ph.HostState) -> json {
    const args = Ph.arg_json(req);
    const src = "part \"p\" = rounded_box(10, 10, 10, 1)\ncheck watertight\n";
    const report = host.eval_script(src);
    if (report.StartsWith("E_DENIED")) { return host.envelope(false, "E_DENIED", report); }
    const rep = Json.Parse(report);
    if (!Json.AsBool(Json.Get(rep, "ok"))) {
        return host.envelope(false, "E_VERIFY", Json.AsString(Json.Get(rep, "error")));
    }
    const _ = host.log("my_addon: generated");
    host.set_result(src);
    return host.envelope(true, "", "");
}
```

## New Blender-grade DSL operators (`src/BlenderOps.wang`)

All operators are deterministic, watertight-checked and available from CLI, MCP and GUI:

| Operator | Blender equivalent | Example |
|---|---|---|
| `rounded_box(w,d,h,radius,segments=2)` | Add Cube + Bevel | `rounded_box(20,12,6,2,segments=2)` |
| `revolve(profile,segments=32)` | Screw / Lathe modifier | `revolve(profile=[(0,0),(4,0),(4,12),(0,12)],segments=24)` |
| `sweep(profile,path)` | Curve to Mesh / Skin | `sweep(profile=[(1,0),(0,1),(-1,0),(0,-1)],path=[(0,0,0),(0,0,10)])` |
| `bevel(amount,segments)` | Bevel modifier | `box(10,10,10) |> bevel(amount=1,segments=2)` |
| `inset(amount)` | Inset Faces | `box(10,10,10) |> inset(amount=1)` |
| `subdivide(levels)` | Subdivision Surface | `box(2,2,2) |> subdivide(levels=1)` |
| `smooth(iterations,factor)` | Smooth / Corrective Smooth | `sphere(6,20,10) |> smooth(iterations=2,factor=0.35)` |
| `decimate(ratio)` | Decimate | `sphere(6,24,12) |> decimate(ratio=0.5)` |
| `weld(distance)` | Merge by Distance | `box(2,2,2) |> weld(distance=0.001)` |
| `hollow(thickness)` | Solidify | `box(10,10,10) |> hollow(thickness=1.2)` |
| `flip()` | Flip Normals | `box(2,2,2) |> flip()` |
| `recalc()` | Recalculate Outside | `box(2,2,2) |> flip() |> recalc()` |
| `uv(padding)` | Smart UV Project | `rounded_box(10,10,10,1) |> uv(padding=0.01)` |

Topology-changing operators (`decimate`, `hollow`, `recalc`) fall back to the
unmodified input if their result would violate the strict watertight/positive-volume
gate; `smooth` and `flip` preserve topology and corner UV ordering.
