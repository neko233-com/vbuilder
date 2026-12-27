# Surface correspondence and motion QA

The [Agent protocol](agent.md) can move offsets, corner UVs and weights between
different triangulations in **one** scene. No viewport or generated image is
needed. Distances use the project's Z-up author units. Measure against the
rest mesh before editing. Posed queries are diagnostic only.

```powershell
$m = & $cli agent map Assembly.vproject --source panel --part shell --all --surface '{"tolerance":1,"side":"positive"}' --json | ConvertFrom-Json
if (!$m.ok) { $m.result.failures; throw $m.message }
$m.result | Select-Object matched,missing,ambiguous,max_distance,rms_distance,map_sha256
```

Use `--vertices 0,1`, `--range 0,4` (end exclusive), `--region JSON` or
`--all`. Optional `--axis x --origin 0` reflects query points and normals;
`--frame N` evaluates a posed pair. Use `--offset N --limit 32` to page
results. Counts, maximum/RMS distance, minimum normal alignment and the
digest cover **all** selected IDs, not just the page. Each match reports
the source face and its three IDs, barycentric weights, point, normal,
signed plane distance and UV where available. No arbitrary fallback for
ambiguous or out-of-range results.

## `surface` settings

- Required `tolerance` is the maximum distance to a closest point on a
  triangle. This includes exact oblique-edge and corner projections.
- `faces:[...]` masks source faces. Alternatively `component:FACE_ID`
  isolates the sheet connected through original vertex IDs. Alternatively
  `gap:D` rejects a different eligible component less than D farther
  away than the best hit. Coincident unconnected seams are not welded.
- `min_dot` in [-1,1] filters by destination area-weighted normal versus
  source face normal. `side` accepts `either` (default), `positive` or
  `negative` relative to source winding.
- `attribute` defaults to `position`. Request `uv` for UV transfer and
  `normal` for offset wraps: ties across differing UVs or hard normals
  then fail. For position only, optional `edge_epsilon` allows an
  equal-distance shared-edge tie when two triangles have dot ≥ 0.999,
  overlap of barycentric support ≥ 99.5% and the two candidate points
  differ by at most that physical distance. Lower face ID wins. Default
  zero. Inspect `equivalent_edges` and `max_edge_separation`.
- Set `expect_sha256` to the preflight `map_sha256` to reject changed
  matches including intervening operations. Keep the plan's
  `base_sha256` as well. A correspondence hash does not cover skin or
  shape values. A failed match set cannot be applied partially.

## Plan operations

```json
[
  {"op":"skin.transfer","part":"shell","source":"panel","all":true,
   "surface":{"tolerance":1,"side":"positive"},"max_pruned":0.000001},
  {"op":"shape.transfer","part":"shell","source_part":"panel","source":"raise",
   "name":"lift","inherit":true,"all":true,"surface":{"tolerance":1}},
  {"op":"uv.transfer","part":"shell","source":"panel","all":true,
   "surface":{"tolerance":1,"attribute":"uv"}},
  {"op":"mesh.wrap","part":"shell","source":"panel","range":[0,4],
   "offset":0.25,"surface":{"tolerance":0.6,"attribute":"normal"}}
]
```

`skin.transfer` / `skin.mirror` and `shape.transfer` / `shape.mirror`
accept the nested `surface` **instead of** explicit source IDs or top-level
nearest-vertex tolerance. Mirror keeps existing axis and bone-map semantics.
Weights combine three source rows and brush falloff **before** deterministic
four-slot reduction. The discarded mass must be ≤ `max_pruned` (default 1e-6);
locked targets still fail. `inherit:true` on a **new** shape copies the source
default, drivers and timeline envelope. Without inheritance only offsets
transfer. `mesh.wrap` and `uv.transfer` allow `strength` in (0,1]. A signed
wrap `offset` follows the source normal. A new UV layer requires `all:true`
at full strength. An existing UV layer can also restrict `corners`.

## Numerical acceptance

Use the following as plan `checks` or a JSON array for
`agent validate NEW.vproject --against OLD.vproject --checks qa.json --json`.
The frame `range` here is **inclusive**, defaults to the whole take; `step`
defaults to one and always includes the last frame. Reported tolerance
defaults to 1e-6. Each failed check includes measurements or a reason.

```json
[
  {"kind":"unchanged_surface","part":"shell","except_vertices":[0,1],"tolerance":0.00001},
  {"kind":"strain","part":"shell","min_area":0.75,"max_area":1.25,"min_edge":0.8,"max_edge":1.2},
  {"kind":"clearance","part":"shell","source":"panel","min_distance":0.24,
   "surface":{"faces":[2,3],"tolerance":2}}
]
```

- `unchanged_surface` checks posed coordinates, including inherited motion and
  drivers. Requires matching topology and a baseline. Select `vertices` or
  `except_vertices`, or omit both for the whole part.
- `strain` compares posed to basis triangle areas and edge lengths as ratios.
  Optionally scope to `faces`. A collapsed triangle always fails. This test
  is invariant to global rigid rotation; it does not establish orientation.
- `clearance` checks vertices against the moving source surface, refitting
  its BVH per sample. Distances are signed by the nearest face's winding;
  require consistently outward-facing normals. It accepts `vertices` and
  `surface` settings `tolerance`, `faces`, `component`, `gap`, `edge_epsilon`.
  This is **not** an exhaustive triangle/triangle or continuous collision test.
