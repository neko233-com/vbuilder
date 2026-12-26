# Architecture

vbuilder is a pure-Wang toolchain. Headless workflows never import the GUI module; the GUI is a
separate `wang-gui` OpenGL application.

## 1. Module map

| Module | Responsibility |
|---|---|
| `src/Core.wang` | Mesh representation: flat `List<float64>` x/y/z + `List<int32>` tris, per-mesh PBR material fields (`mat_name`, `r`, `g`, `b`, `metallic`, `roughness`); scene container; V3 math; Euler XYZ rotation; unit scale table. |
| `src/Primitives.wang` | Analytic watertight solids: box, cylinder, cone, pipe, sphere, torus, polygon, extrude, basic trapezoidal gear. |
| `src/Csg.wang` | BSP constructive solid geometry: union, cut (difference), intersect. |
| `src/Ops.wang` | Pure transforms: translate, rotate, scale, mirror, mirror_both, array, radial, place_z0, center, material. Every call returns a new mesh and preserves name/material. |
| `src/Script.wang` | vbuilder-pipe lexer, parser, evaluator, trace records, `check` rules, material preset table. |
| `src/Diagnostics.wang` | Welded-vertex undirected + directed edge topology, boundary loops, union-find connected components, Euler characteristic and genus for closed manifolds, `mesh_hash`, warning collection. |
| `src/Formats.wang` | GLB writer/reader (Z-up→Y-up, `unit_scale`, PBR, `asset.extras.unit_scale`); OBJ / STL / PLY readers and writers. |
| `src/Render.wang` | Zero-GPU orthographic Z-buffer Gouraud software rasterizer; Blinn-Phong-style specular; two-sided shading; gradient backdrop; view basis and 2×2 quad layout. |
| `src/Engine.wang` | Headless `eval`, `inspect`, `convert` workflows; strict topology gate before any file write; report/error JSON; `--set` script override. |
| `src/Mcp.wang` | Pure Wang MCP stdio server, NDJSON JSON-RPC 2.0. |
| `src/GuiApp.wang` / `src/gui.wang` | `wang-gui` OpenGL interactive viewer; orbit camera, presets, `.vbuilder`/`.vb` and model load, re-eval, strict/scene toggles, export, 500 ms script live reload. |
| `src/main.wang` | Headless CLI entry; no GUI import. |

## 2. Data flow

```
.vbuilder script
    |  Script.wang: lex -> parse -> evaluate
    v
AST / evaluated expressions
    |  Primitives.wang        analytic solids
    |  Ops.wang               transforms (new meshes)
    |  Csg.wang               boolean union / cut / intersect
    v
core.Mesh (Core.wang)
    |
    +--> Diagnostics.wang  topology, components, genus, hash, warnings
    |        |
    |        +--> Engine.wang  strict gate (fail before write)
    |        +--> verify / check  invariants
    |
    +--> Formats.wang      GLB / OBJ / STL / PLY export
    +--> Render.wang       PNG preview (zero-GPU rasterizer)
    +--> Mcp.wang          JSON-RPC tools over stdio
    +--> GuiApp.wang       OpenGL viewport (separate build)
```

## 3. Mesh representation

- Vertices: three parallel `List<float64>` (`x`, `y`, `z`); triangles: one `List<int32>` of
  index triples.
- Material lives per mesh: preset name, RGB 0..1, metallic 0..1, roughness 0..1.
- Transforms are value semantics: each operator clones and returns a new mesh; source bindings
  are never mutated. `join`/`array`/`radial` concatenate geometry into one mesh while keeping
  shells separate.
- Booleans: `union` inherits material from its first operand; `cut` cuts each cutter
  sequentially from the body; `intersect` keeps the shared volume.

## 4. CSG approach and caveats

- `Csg.wang` uses BSP plane splitting: each boolean plane splits the two operands, then inside
  / outside fragments are combined per the boolean operation.
- Complexity is roughly O(n²)-ish on plane splits for dense meshes; heavy geometry should be
  tested natively rather than in the slow interpreter.
- **Overlap, don't just touch.** Exact coplanar touching faces can produce sliver triangles and
  non-manifold shared edges. For `union`, overlap bodies by a small epsilon (e.g. `0.1` mm).
  For assemblies that remain separate shells, use `join` instead of a touching boolean union.
- A cutter whose bbox does not overlap the body is skipped with `W_CUT_MISS` instead of
  failing; inspect warnings and ensure cutters pass fully through the target.
- CSG traversal order is fixed and deterministic; results do not depend on hash-map iteration
  order.

## 5. Determinism guarantees

- Evaluation is seed-free and wall-clock free: no random builtins, no system clock read in the
  simulation path. Same initial state + same statement sequence yields the same geometry.
- CSG traversal, edge counting, component union-find and hash computation follow fixed orders.
- `mesh_hash` is pure integer arithmetic after `floor(x * 10000)` quantization over a
  canonical sorted view of vertex positions and winding-preserving triangle corner
  9-tuples (independent of vertex numbering and polygon emission order), so it matches
  across the VM interpreter and native AOT build. Material changes do not alter the hash.
- Timing fields (`ms`, `elapsed_ms`) naturally vary between runs and are excluded from
  `mesh_hash`.

## 6. Diagnostics details

- Vertex welding tolerance: coordinates are rounded at `1e-5` (`Math.Round(x * 100000.0)`)
  before edge keys are built.
- Boundary edge: welded undirected edge with count 1. Non-manifold edge: count > 2.
  Inconsistent edge: count 2 but oriented direction sum nonzero.
- Components: union-find over triangles sharing welded edges.
- Euler: `E = weld_verts - edges + tris`; genus derived for closed manifolds
  (`genus = (2*components - E)/2`, floored at 0).
- Watertight requires: non-empty, finite coordinates, zero degenerate triangles, zero boundary
  edges, zero non-manifold edges, zero inconsistent edges.

## 7. Renderer notes

- Orthographic fit per view; scene bbox centered and scaled to the canvas with 1.2 margin.
- Shading: accumulated vertex normals per vertex, two-sided, dual diffuse lights, Blinn-Phong
  specular exponent 24 scaled by roughness and metallic.
- Depth test per pixel; non-black gradient backdrop (dark blue-gray vertical gradient).
- Views: `iso`, `front`, `back`, `left`, `right`, `top`, `bottom`, `quad` (2×2: front,
  right, top, iso). Dimension clamp 16..4096.
- This is a software rasterizer, not a raytracer/path tracer. No transparency/refraction;
  `glass` is a tinted shading preset only.

## 8. Performance notes

Honest measured numbers from the native AOT build (10,092 triangles / 841 boxes), renderer
benchmark:

| View / size | Measured |
|---|---|
| iso 800×600 | 127 ms |
| iso 1920×1080 | 453 ms |
| quad 800×600 | 162 ms |

The interpreter is roughly 900× slower than native AOT per project measurements, so heavy
geometry tests must run natively. Small interpreter cases are fine; do not rank or compare
platforms from interpreter timings.

Optimization priorities: incremental/cached builds where available, parallel build jobs, and
SIMD where it applies to numeric loops. Performance changes must record before/after measured
numbers rather than estimates.

## 9. Build and runtime boundaries

- Headless binary: `build/bin/vbuilder`, entry `src/main.wang`, no GUI import.
- GUI binary: `build/bin/vbuilder-gui` and `build/gui/vbuilder`, built with
  `scripts/build.ps1 -WithGui`.
- The CLI never launches the GUI; the GUI is only started on explicit `vbuilder gui` or the
  `run-gui.ps1` script.
- Fresh checkout: `wang.lock` committed, `/build/` and `/.wang-tmp/` ignored; `wang get .` +
  native build leaves tracked status clean.

## 10. Plugins, precise edits and coexistence modules

| Module | Responsibility |
|---|---|
| `src/Plugin.wang` | OpenIDEA-inspired plugin host: manifest/contributions, capability risk + consent ledger, state/crash backoff, native `.wang` staging and optional WASM dispatch |
| `src/PluginHost.wang` | Capability-gated host ABI library imported by native `.wang` plugins (`HostState`) |
| `src/Wasm.wang` | Pure-Wang WASM v1 binary parser, validator and sandboxed interpreter (`vb:wasm/1`, fuel/memory/call limits, `vb:host/*` imports) |
| `src/WasmEmit.wang` | Pure-Wang WASM binary emitter from `vbuilder.wasmir/1` JSON IR |
| `src/Patch.wang` | Precise semantic script edits (let/part/stage/check/line locators), diff generation, structured scene outline |
| `src/Session.wang` | Shared per-script revision + sha256 + append-only NDJSON journal; CAS conflict detection for GUI/human ↔ agent coexistence |
| `src/GuiApp.wang` | GUI live reload (500 ms) now reports the session revision/actor so humans see agent edits |
