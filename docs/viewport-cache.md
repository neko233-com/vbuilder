# Incremental viewport upload cache (VB-105)

`src/ViewportCache.wang` is a pure-Wang **data-level** upload planner and content-addressed cache for headless and desktop viewport renderers. It is now wired into the desktop Studio/GuiApp frame path as well as exposed through `vbuilder-cli viewport cache`. It separates geometry, material and skeleton/pose buffers so that:

- the first frame uploads every unique buffer;
- moving one object produces only a transform update and reuses all geometry, material and skeleton keys;
- editing a material reuses geometry and skeleton buffers and re-uploads only the material;
- changing a skeleton pose re-uploads only the skeleton buffer;
- editing one geometry re-uploads only that geometry;
- disabling or bypassing the cache produces the same draw plan and draw-plan digest.

The module owns the planner/cache data and still does not open a GPU/window or bind native vertex buffers. The desktop renderer consumes the returned plan on scene transitions and tracks applied upload/reuse/transform counts in its render path; the headless CLI returns the same plan JSON.

## Snapshot format

Input snapshots use schema `vbuilder.viewport-snapshot/1`:

```json
{
  "schema": "vbuilder.viewport-snapshot/1",
  "parts": [
    {
      "name": "body",
      "geometry": { "positions": [0, 0, 0], "indices": [0, 1, 2] },
      "material": { "base": [0.8, 0.7, 0.6], "metallic": 0.1, "roughness": 0.5 },
      "skeleton": { "joints": ["root", "arm"], "pose": [0, 0, 0, 15] },
      "transform": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
    }
  ]
}
```

- `name` is a non-empty unique label. Duplicate names, unknown fields, wrong types and missing required fields are rejected.
- `geometry` and `material` are JSON objects. They are the extracted data input; no GPU binary format is implied.
- `skeleton` is an optional object (joint/pose/skin data) or `null` (or omitted) for a static part. Static parts have an empty `skeleton_key` and do not upload a skeleton buffer.
- `transform` is a column-major 4x4 affine matrix of 16 finite numbers, matching `vbuilder.scene-doc/1`.
- Validation also rejects non-object snapshots, a wrong schema, non-array/oversized `parts`, invalid part names and malformed transforms. `parse(text)` checks JSON syntax before parsing so malformed text is reported instead of trapping the runtime.

Helpers: `empty_snapshot()`, `snapshot(parts)`, `part(name, geometry, material, skeleton, transform)`, `static_part(name, geometry, material, transform)`, `identity_transform()` and `translate_transform(x, y, z)` (translation at matrix entries 12..14).

## Content hashing and buffer extraction

Each part is reduced to:

| Field in draw record | Content |
|---|---|
| `geometry_key` | SHA-256 of canonical JSON for `geometry` |
| `material_key` | SHA-256 of canonical JSON for `material` |
| `skeleton_key` | SHA-256 of canonical JSON for `skeleton`, or `""` for static parts |
| `transform_key` | SHA-256 of canonical JSON for `transform` |
| `transform` | The matrix itself |

`canonical(value)` sorts object keys by UTF-8 bytes, preserves array order and serializes primitives through the runtime JSON writer. Equivalent objects whose keys were written in a different order therefore share a content key. Extracted buffers are stored in the cache as that canonical JSON text; a plan upload row contains the key, kind, UTF-8 byte length, text buffer and the list of parts using it. Buffers shared by multiple parts are uploaded once per unique content key.

## API

```wang
import "ViewportCache.wang" as vc;

let cache = vc.cache();                          // enabled, 4096 entries, 64 MiB
let first = vc.plan(cache, vc.empty_snapshot(), sceneA);
let next  = vc.plan(cache, sceneA, sceneB);      // stateful cache transition
let delta = vc.diff(sceneA, sceneB);             // stateless: sceneA is the baseline
```

`plan(cache, previous, next)` and `diff(previous, next)` return a `Result` with `error` (`""` on success) and `data` (the plan JSON). Invalid input returns a non-empty `error`, `data.ok == false` and leaves cache counters/entries untouched.

`diff(previous, next)` (alias `plan_snapshots(previous, next)`) warms a fresh default cache from `previous`, resets its counters and plans the transition to `next`. `plan_first(cache, next)` is `plan(cache, empty_snapshot(), next)`. `warm(cache, snapshot)` seeds buffers from a snapshot without counting hits/misses/plans.

Cache controls:

- `cache()`, `cache_with(capacity, max_bytes, enabled)`
- `enable(cache)`, `disable(cache)`, `set_enabled(cache, on)`
- `set_capacity(cache, n)`, `set_max_bytes(cache, n)`, `trim(cache)` (return evicted count)
- `evict(cache, kind, key)` (`kind`: `"geometry"`, `"material"`, `"skeleton"`)
- `clear(cache)`, `reset_stats(cache)`, `stats(cache)`
- `contains(cache, kind, key)`, `get_buffer(cache, kind, key)`
- `validate(scene)`, `parse(text)`, `canonical(value)`, `content_hash(value)`

## Upload plan format

Successful plans use schema `vbuilder.viewport-upload-plan/1`:

| Field | Meaning |
|---|---|
| `ok`, `first_build`, `cache_enabled` | Status flags; `first_build` means `previous` had no parts |
| `scene_digest` | SHA-256 over canonical snapshot + domain prefix |
| `draw_plan_digest` | SHA-256 over canonical `draws` + domain prefix; independent of cache state |
| `draws` | Ordered per-part records: `part`, three buffer keys, `transform_key`, `transform` |
| `reuse.geometry/material/skeleton` | Unique content keys served from the cache |
| `reuse_keys` | Flat `kind:key` list of reused buffers |
| `uploads.geometry/material/skeleton` | Upload rows: `kind`, `key`, `bytes`, `buffer`, `parts` |
| `upload_keys` | Flat `kind:key` list of uploaded buffers |
| `transform_updates` | Rows for new or moved parts: `part`, `reason` (`new`/`moved`), `transform`, `transform_key`, optional `previous_transform_key`, `transform_only` |
| `removed` | Part names present in `previous` but absent from `next` |
| `summary` | Part/reuse/upload/transform/removal counts, including `transform_only` |
| `stats` | Cache statistics snapshot after the plan |

A moved object whose geometry, material and skeleton keys are unchanged has `transform_only: true` and its buffers appear only in `reuse`, never in `uploads`.

## Cache behavior, eviction and disabled mode

The cache has separate geometry, material and skeleton stores keyed by content SHA-256. Stats (`vbuilder.viewport-cache-stats/1`) report enabled flag, limits, total/per-kind entries and bytes, hits, misses, evictions, insertions and plans.

- **LRU eviction:** `capacity` limits total entries across all three stores and `max_bytes` limits total UTF-8 buffer bytes. A limit of `0` means unlimited. `enforce_limits()` removes the least-recently-used entries deterministically until both limits hold; each removal increments `evictions`. Hits and insertions refresh recency. `set_capacity`/`set_max_bytes` trim immediately.
- **Plan commit order:** lookups/upload decisions use the cache state at the start of the plan. Missed buffers are inserted after their lookup; trimming runs once at the end of the plan. If the live working set exceeds the limits, recently used entries survive and older ones are evicted, so the next frame may re-upload evicted keys; the current plan's upload rows and draws are still complete.
- **Disabled cache:** `enabled == false` bypasses lookups and inserts. Every unique buffer needed by `next` is emitted in `uploads`, `reuse_keys` is empty, and hits/insertions stay zero while misses count the required uploads. Existing entries are left untouched until `clear`/`enable`. Draw records, `scene_digest` and `draw_plan_digest` are identical to an enabled plan for the same `previous`/`next` pair, giving semantic equality while upload traffic differs.
- **Manual eviction/clear:** `evict` removes one key and counts one eviction; `clear` empties all stores without resetting counters; `reset_stats` resets counters without dropping entries.

## Desktop integration (StudioUi / GuiApp)

The desktop editor now maintains a real `ViewportCache.Cache` across frames:

- **Snapshot from current scene parts/SceneDoc**: `StudioUi.cache_snapshot()` derives one snapshot part per current `st.parts` mesh (with unique sanitized names to satisfy the snapshot schema):
  - `geometry`: flat `positions` relative to the part bounds center (quantized to `1e-9` so translating an object does not perturb its geometry key) and flat `indices` from the triangle list;
  - `material`: base RGB, metallic, roughness and material name;
  - `skeleton`: `null` for static desktop parts (the cache still supports skeleton snapshots for callers that supply them);
  - `transform`: a column-major 4×4 translation matrix at the bounds center, so moving an object changes only `transform_key` and produces a transform-only update.
- **Transition planning + logical apply**: `StudioUi.cache_sync()` (and `cache_sync_if_stale()` used by the GUI frame loop) computes the snapshot digest, calls `plan(cache, previous, next)` whenever the scene snapshot or cache enable state changes, updates `cache_plan`/stats, and applies the plan counts logically to `applied_uploads`, `applied_reuses`, `applied_transform_updates` and `applied_transform_only`. Stable frames do not re-plan or re-upload.
- **No stale geometry**: the render path always rasterizes the current `st.parts` on the same frame after `cache_sync_if_stale()`; geometry edits change the geometry key and emit a geometry upload before drawing, so stale geometry is never displayed. Material edits only re-upload the material buffer while geometry/skeleton are reused; transform-only moves reuse every buffer and only update transforms.
- **Toggle**: `--no-viewport-cache` disables the cache for the desktop process (`--viewport-cache` enables it explicitly; default enabled). Disabled mode still calls `plan` with `enabled:false`, so `draws`, `scene_digest`, `draw_plan_digest` and rendered pixels/BMP frames are identical to enabled mode for the same scene, while every unique buffer is reported as an upload, `reuse_keys` is empty, and cache entries/inserts/hits stay empty/zero.
- **Capture JSON**: `GuiApp --capture out.bmp --json` includes top-level `viewport_cache` from `StudioUi.cache_stats_json()`: the standard `vbuilder.viewport-cache-stats/1` counters (`enabled`, `capacity`, `max_bytes`, `entries`, `bytes`, `hits`, `misses`, `evictions`, `inserted`, `plans`, per-kind stats) plus desktop extras (`frames`, `applied_uploads`, `applied_reuses`, `applied_transform_updates`, `applied_transform_only`, `plan_error`, `scene_digest`, `draw_plan_digest`, `last_summary`).

```powershell
build/bin/vbuilder.exe examples/quad_plate.vbuilder --select plate --capture build/cache-on.bmp --json
build/bin/vbuilder.exe examples/quad_plate.vbuilder --select plate --no-viewport-cache --capture build/cache-off.bmp --json
```

The two capture JSON outputs have different `viewport_cache.enabled`/upload/reuse stats but the same scene/draw-plan digest and equivalent rendered BMP content.

## Tests

`tests/viewport_cache.test.wang` covers:

1. first build uploads all unique geometry/material/skeleton buffers and deduplicates shared content;
2. moving one object only emits a transform-only update and reuses all buffers;
3. material edit reuses geometry and re-uploads only the material;
4. skeleton pose change uploads only the skeleton;
5. geometry edit uploads only that geometry;
6. disabled cache produces the same draw plan/digest while re-uploading all buffers;
7. LRU capacity/byte eviction, manual eviction, clearing, stats and re-upload after eviction;
8. stateless `diff`, canonical key-order equality and warm/diff reuse;
9. malformed snapshot / JSON / transform / duplicate / unknown-field rejection without cache mutation;
10. sequential desktop-style transitions (transform → material → geometry) with enabled/disabled draw-plan/digest equivalence.

`tests/desktop_quad_cache.test.wang` covers native Studio integration: desktop snapshot derivation, transform-only/material-only/geometry transitions, applied counts, disabled-cache pixel equivalence, stale-geometry rejection, and real quad pane rendering.

Run from the repository root:

```powershell
& ./build/wang-toolchain/release/wang.exe check src/ViewportCache.wang
& ./build/wang-toolchain/release/wang.exe check tests/viewport_cache.test.wang
& ./build/wang-toolchain/release/wang.exe test tests/viewport_cache.test.wang --native
```

## Limits (honest scope)

- **Data-level planner, not GPU upload itself.** The module does not create, allocate, bind, map or copy GPU buffers, compile shaders, or submit draw calls. `uploads[].buffer` is canonical JSON text, not a packed GPU vertex/index/SSBO layout. The desktop renderer applies the plan's upload/reuse/transform counts logically to its render bookkeeping and rasterizes from the current parts; it does not maintain native GPU VBO/VAO objects from these buffers.
- **Desktop snapshot covers static parts, not skinning.** The desktop path stores geometry relative to each part bounds center with `skeleton:null`; animation/rig playback is still rendered through the existing motion buffer path and is not decomposed into skeleton-only cache updates. The `ViewportCache` API itself supports skeleton buffers for callers that provide them (including `vbuilder-cli viewport cache` requests).
- **Whole-buffer granularity.** Keys cover the entire extracted geometry/material/skeleton content of a part. There is no sub-buffer/range update, vertex-stream delta, texture-image decoding/hash, morph-only channel split, or binary compression. Moving an object is transform-only only because the desktop snapshot stores geometry relative to the part bounds center; rotation/scale still changes relative vertex positions and therefore re-uploads geometry.
- **No persistence or GPU lifetime management.** The cache is in-memory for one process; there are no disk receipts, refcounts, defragmentation, cross-process sharing or thread locks. Callers own concurrency and must not call a cache from multiple threads simultaneously. Desktop bookmarks/workspace state are also in-memory for the process.
- **No scene graph evaluation.** The planner compares snapshots by part name and explicit 4x4 transforms; it does not evaluate parent hierarchies, skinning/animations, modifiers, instancing, visibility, frustum culling or draw-order sorting beyond the snapshot part order. Desktop snapshot derivation uses the already-evaluated `st.parts` meshes rather than traversing SceneDoc parent transforms.
- **Validation is structural.** It rejects malformed snapshot shape/types, duplicate names and bad transforms, but does not verify mesh manifoldness, index ranges, UV validity, material channel names or skeleton bone graphs. Those remain renderer/authoring checks.
- **Canonical hash semantics.** Core `ViewportCache` equality is exact canonical-JSON text equality after key sorting and runtime number serialization; there is no floating-point tolerance. The desktop snapshot quantizes relative positions to `1e-9` to absorb translation rounding for transform-only moves; an edit smaller than that quantum may leave the geometry key unchanged (the desktop render path still draws current parts, so this affects cache reuse accounting, never stale pixels). Reordering geometry arrays changes the geometry hash. Including renderer-version or external texture bytes in a material/skeleton object is the caller's responsibility.

## CLI usage: `viewport cache`

```powershell
vbuilder-cli viewport cache build/cache-request.json --json
vbuilder-cli viewport cache build/cache-request.json --disable-cache --json
```

`FILE.json` must be a JSON object with schema `vbuilder.viewport-cache-request/1` (maximum 64 MiB, unknown fields rejected):

| Field | Required | Meaning |
|---|---|---|
| `schema` | yes | Must be `vbuilder.viewport-cache-request/1`. |
| `next` | yes | Target `vbuilder.viewport-snapshot/1` snapshot to plan uploads for. |
| `previous` | no | Baseline `vbuilder.viewport-snapshot/1` snapshot; defaults to `empty_snapshot()`. Used for transform updates/removals and, when the cache is enabled, to warm the cache as the baseline state. |
| `cache` | no | Optional cache configuration object with only `enabled` (boolean, default `true`), `capacity` (integer 0–1000000, default `4096`; 0 = unlimited) and `max_bytes` (integer 0–68719476736, default `67108864`; 0 = unlimited). |

Example:

```json
{
  "schema": "vbuilder.viewport-cache-request/1",
  "previous": {
    "schema": "vbuilder.viewport-snapshot/1",
    "parts": [
      {"name": "body", "geometry": {"positions": [0, 0, 0]}, "material": {"base": [0.8, 0.7, 0.6]}, "transform": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]}
    ]
  },
  "next": {
    "schema": "vbuilder.viewport-snapshot/1",
    "parts": [
      {"name": "body", "geometry": {"positions": [0, 0, 0]}, "material": {"base": [0.8, 0.7, 0.6]}, "transform": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 5, 0, 0, 1]}
    ]
  },
  "cache": {"enabled": true, "capacity": 4096, "max_bytes": 67108864}
}
```

The command creates a cache with the requested configuration. When enabled, it warms the cache from `previous` (seeding the baseline buffers without counting hits/misses/plans), resets counters and calls `plan(cache, previous, next)`. Reuse keys therefore describe buffers unchanged from `previous`; with no `previous` (or an empty one) the first plan uploads every unique buffer and reports `first_build:true`.

`--disable-cache` forces `enabled:false` regardless of the request `cache.enabled` value. No baseline is warmed, no lookup or insertion occurs, all unique buffers of `next` are emitted in `uploads`, `reuse_keys` is empty and hits/insertions stay zero, while `draws`, `scene_digest` and `draw_plan_digest` remain identical to an enabled run.

Successful output uses schema `vbuilder.viewport-upload-plan/1` with the standard plan fields (`ok`, `first_build`, `cache_enabled`, `scene_digest`, `draw_plan_digest`, `draws`, `reuse`/`reuse_keys`, `uploads`/`upload_keys`, `transform_updates`, `removed`, `summary`, `stats`) plus `errors: []`. Failure output keeps the same schema with `ok:false`, `code`, `message` and `errors:[message]`: `E_USAGE` (bad arguments/options; exit code 2), `E_READ` (unreadable file) or `E_INPUT` (invalid JSON, schema, snapshot, cache configuration or unsupported size; exit code 1). `--json` selects compact single-line JSON; otherwise the result is pretty-printed.
