# Exchange format import tiers (VB-069 / VB-070)

`src/ExchangeImport.wang` is a standalone pure-Wang module with:

1. a capability matrix for FBX / DAE / USD plus OBJ / STL / PLY / GLB / glTF;
2. real static ASCII readers for the text formats emitted by this repository
   (COLLADA `.dae`, USDA `.usda` and ASCII 7.4 or binary 7.4/7.5 `.fbx`);
3. loss/degradation reporting and precise malformed/unsupported errors.

Core.Mesh has no normal layer. Imported normals are therefore returned beside the
mesh parts as per-corner `PartNormals` layers instead of being silently dropped.

## Public API

```wang
import "ExchangeImport.wang" as Exchange;

pub fn capability_matrix() -> json       // vbuilder.exchange.capabilities/1
pub fn capabilities() -> json            // alias of capability_matrix()
pub fn field_matrix() -> json            // vbuilder.exchange.field_matrix/1 (per-format field report)
pub fn field_matrix_report() -> json     // alias of field_matrix()
pub fn read_dae(text: string) -> ImportResult
pub fn read_usda(text: string) -> ImportResult
pub fn read_fbx(text: string) -> ImportResult
pub fn read_fbx_bytes(data: bytes) -> ImportResult
pub fn import_text(text: string, format: string) -> ImportResult
pub fn import_file(path: string) -> ImportResult
```

`ImportResult` fields: `ok`, `code`, `error`, `format`, `tier`, `parts: List<core.Mesh>`,
`normals: List<PartNormals>`, `unit`, `unit_scale`, `up_axis`, `scene: json`, `report: json`.

`PartNormals` fields: `part`, `mapping`, `vectors` (3 floats per triangle corner in the
same triangle/corner order as the part's `tris`/`uvu`).

Coordinates: file coordinates are converted from Y-up to vbuilder's Z-up model space as
`(x, -z, y)` (Z-up files stay unchanged) and multiplied by the file's meter conversion
factor. UVs are unchanged. `unit_scale` is the meters-per-file-unit factor.

## Capability matrix

`capability_matrix()` returns `vbuilder.exchange.capabilities/1` with a `tiers` array and
a `formats` array. Every format entry reports `tier`, `static_mesh`, `hierarchy`, `unit`,
`normals` (+ `normal_delivery`), `uv`, `materials`, `skin`, `animation`, `textures`,
`morph_targets`, `transforms`, `readable_subset` and `dropped_reporting`.

| Format | Tier | Static mesh | Hierarchy | Unit | Normals | UV | Materials | Skin / Animation / Textures |
|---|---|---|---|---|---|---|---|---|
| DAE `.dae` | `static_ascii_subset` | yes | yes | yes (`unit/@meter`) | yes (separate corner layer) | yes (set 0) | diffuse color | no / no / no |
| USDA `.usda` | `static_ascii_subset` | yes | yes | yes (`metersPerUnit`) | yes (separate corner layer) | yes (`primvars:st`) | `displayColor` | no / no / no |
| FBX `.fbx` | `static_ascii_subset` or `static_binary_subset` | ASCII 7.4, binary 7.4/7.5 | yes | yes (`UnitScaleFactor`) | yes (separate corner layer) | yes (first layer) | color + metallic + roughness | no / no / no |
| OBJ `.obj` | `delegated_to_formats` | yes | names only | no | no | yes | no | no / no / no |
| STL `.stl` | `delegated_to_formats` | yes | no | no | no | no | no | no / no / no |
| PLY `.ply` | `delegated_to_formats` | yes | no | no | no | no | no | no / no / no |
| GLB `.glb` | `delegated_to_formats` | yes | baked (metadata only) | `extras.unit_scale` | no | yes (`TEXCOORD_0`) | PBR factors | no / no / no |
| glTF `.gltf` | `unsupported` | no | no | no | no | no | no | no (convert to `.glb`) |

OBJ / STL / PLY / GLB use the existing `Formats.read_model` readers; the module adds unit/
loss metadata and does not pretend those tiers preserve hierarchy, normals or textures.
Binary USD crates (`.usd`, `.usdc`, `.usdz`) and glTF JSON containers are
rejected with `E_EXCHANGE_UNSUPPORTED` rather than guessed.

## Per-format field matrix (VB-070)

`field_matrix()` returns the machine-readable `vbuilder.exchange.field_matrix/1` report:
8 format rows (`fbx`, `dae`, `usd`, `obj`, `stl`, `ply`, `glb`, `gltf`; the `usd` row
covers the `.usda` ASCII reader and sets `capability_id: "usda"`) x 6 fields
(`topology`, `normals`, `uv`, `skin`, `animation`, `textures`). Each cell carries:

- `status` — `retained` (delivered in `core.Mesh`/`ImportResult` and listed in `report.preserved`),
  `lost` (format/input may carry it, importer drops it and reports it in `report.dropped`/`dropped_detail`),
  or `unsupported` (importer/format has no readable representation, or the container is rejected
  with `E_EXCHANGE_UNSUPPORTED`);
- `reason` — format-specific explanation of the subset and limitation;
- `signal` — `preserved`, `dropped`, or `error` (the observable report/error channel).

The report also contains `fields`, `statuses`, `legend`, and per-field `summary` counts
(`retained/lost/unsupported`) so tests can assert the full matrix without parsing prose.

| Format | topology | normals | uv | skin | animation | textures |
|---|---|---|---|---|---|---|
| `fbx` (ASCII 7.4, binary 7.4/7.5) | retained | retained (corner layer) | retained (set 0) | lost | lost | lost |
| `dae` (COLLADA 1.4/1.5) | retained | retained (corner layer) | retained (first set) | lost | lost | lost |
| `usd` (`.usda` ASCII) | retained | retained (corner layer) | retained (first set) | lost | lost | lost |
| `obj` (delegated) | retained | lost | retained | unsupported | unsupported | lost |
| `stl` (delegated) | retained | lost | unsupported | unsupported | unsupported | unsupported |
| `ply` (delegated) | retained | lost | lost | unsupported | unsupported | unsupported |
| `glb` (delegated) | retained (transforms baked) | lost | retained (`TEXCOORD_0`) | lost | lost | lost |
| `gltf` (JSON container) | unsupported | unsupported | unsupported | unsupported | unsupported | unsupported |

Notable honest limits: static `fbx` skips skin and animation; `usd` reads `.usda`
only (binary `.usd/.usdc/.usdz` rejected); normals in ASCII readers live in
`ImportResult.normals` rather than `Core.Mesh`; delegated OBJ/STL/PLY/GLB readers keep only
their documented static subset; glTF JSON import is not implemented. `tests/subdiv_kernel_exchange.test.wang`
asserts every format/field cell, the status vocabulary, reasons/signals, and summary counts.

## Static ASCII reader subsets

### COLLADA `.dae` (COLLADA 1.4.x / 1.5.x)

Readable:

- `asset`: `unit/@meter` + `unit/@name`, `up_axis` (`Y_UP` / `Z_UP`);
- `library_effects` diffuse `color`; `library_materials` `instance_effect`;
- `library_geometries`: `source` (`float_array` + `accessor` stride/count), `vertices`
  POSITION mapping, `triangles` and `polylist` (polygons fan-triangulated);
- primitive inputs `VERTEX` / `POSITION`, `NORMAL`, `TEXCOORD` with arbitrary offsets;
  multiple TEXCOORD sets keep the lowest/first set; per-corner `<p>` indices;
- `library_visual_scenes` nested `node` tree + `instance_geometry` + `bind_material`
  `instance_material` symbol mapping; `library_controllers` base geometry via
  `instance_controller` (skin/morph weights dropped and reported);
- unreferenced geometries still become parts so headless fixtures import.

Dropped / reported (when present): `textures`, `animation`, `skin`, `morph_targets`,
`cameras`, `lights`, `node_transforms`, `extra_uv_sets`, `extra_inputs` (e.g. COLOR
becomes `vertex_colors`, TANGENT/BINORMAL becomes `tangents`), `multi_material_primitives`,
`unsupported_sections`, `instance_node`, `extra_normal_layers`.

Rejected: malformed XML/tags/attributes, unsupported root, unsupported COLLADA version,
missing/negative `meter`, `X_UP`, unsupported primitive elements (`polygons`, `lines`,
`linestrips`, `tristrips`, `trifans`), bad sources/accessors, index or `<p>` count
mismatches, missing geometry primitives, non-mesh geometry.

### USDA `.usda` (USD ASCII 1.0)

Readable:

- header `#usda 1.0` and stage metadata `upAxis` (`Y` / `Z`), `metersPerUnit`,
  `defaultPrim`;
- `def` prim hierarchy (Xform, Scope, SkelRoot and containers; unknown container prims
  are preserved as hierarchy nodes and reported);
- Mesh attributes: `point3f[] points`, `int[] faceVertexCounts`, `int[] faceVertexIndices`
  (polygons fan-triangulated), `normal3f[] normals` / `primvars:normals` (faceVarying,
  vertex, uniform, constant), `texCoord2f[] primvars:st` (same interpolations), `color3f[]
  primvars:displayColor`, `custom string sourceName` (used as part name when present);
- interpolation metadata after arrays `(interpolation = "...")`.

Dropped / reported: `materials` (`material:binding` and Material/Shader prims),
`textures` (asset `inputs:file` / texture assets), `skin` (Skeleton/`skel:*`),
`animation` (SkelAnimation), `node_transforms` (non-identity `xformOp:*`),
`subdivision` (non-`none` subdivisionScheme; base cage only), `extra_uv_sets`,
`extra_primvars`, `vertex_colors`, `geom_subsets`, camera/light
prims (`cameras`, `lights`), `unsupported_attributes`.

Rejected: missing `#usda 1.0` header or other version, unbalanced braces/brackets/quotes,
unterminated metadata/arrays, unsupported prim specifiers (`over` / `class`), missing
points/face counts/indices, invalid numbers, bad polygon counts or out-of-range indices,
`upAxis X`, missing prim names.

### FBX `.fbx`

File import and `read_fbx_bytes` recognize ASCII 7.4 and binary 7.4/7.5. The binary reader checks absolute offsets, nested sentinels, property widths, UTF-8 and raw or zlib array lengths. It maps object IDs and references as exact signed integers while preserving animation ticks. The input and decoded static text limits are each 128 MiB, with 48 nesting levels below the root, 300,000 binary nodes and 24 million properties plus array elements in total. The reader stops at the root sentinel and does not authenticate the footer.

For joint and animation data use `assets import hero.fbx --skeletal --json` with the [multi-take skeletal subset](fbx-skel.md). The following table and losses refer to the static path.

Readable:

- `; FBX` header + `FBXHeaderExtension` `FBXVersion 7400`, Creator;
- `GlobalSettings` `Properties70` `UnitScaleFactor` (centimeters per unit; `100` = meter),
  `UpAxis` / `UpAxisSign` (Y or Z, sign +1);
- `Objects`: `Geometry` subtype Mesh with `Vertices`, `PolygonVertexIndex` (negative
  terminator per polygon, fan-triangulated), `LayerElementNormal` and `LayerElementUV`
  (`ByPolygonVertex` / `ByVertice` / `ByVertex` / `ByPolygon` / `AllSame`,
  `Direct` / `IndexToDirect` with `NormalsIndex` / `UVIndex`);
- `Model` hierarchy via `Connections` OO links (Mesh, Null, LimbNode, etc.); Geometry and
  Material linked to Mesh models; Material `DiffuseColor`, `Metallic`, `Roughness`;
- orphan geometry still becomes a part; FBX names with `\\`/`\"` escapes decoded.

Dropped / reported: `skin`, `skeleton`, `bind_pose`, `animation` (animation stacks/
curves/takes), `textures` (Texture/Video objects), `audio`, cameras/lights, `constraints`,
`morph_targets`, `node_transforms` (non-identity Model Lcl Translation/Rotation/Scaling),
`extra_uv_sets`, `extra_normal_layers`, `vertex_colors`, `tangents`, `user_data`,
unsupported geometry subtypes, unknown model subtypes, multi-geometry/multi-material models,
empty mesh models and extra unsupported layers.

Rejected: malformed binary offsets and arrays, wrong header, malformed object headers, duplicate
object ids, unterminated blocks, unsupported FBX version, unexpected top-level
sections, malformed/unknown connection ids, unsupported object kinds, bad array counts,
malformed vertex/normal/UV data, non-Mesh `Geometry` only fails if no triangle geometry
remains (otherwise it is reported as dropped), invalid or out-of-range polygon indices,
unsupported normal/UV reference type is reported as dropped `normals`/`uv`.

## Loss / degradation report

`ImportResult.report` (`vbuilder.exchange.import/1`) contains:

```
schema, format, tier,
preserved: [tokens...],           // e.g. vertices, triangles, uv, normals,
dropped: [tokens...],             // hierarchy, unit, material_colors
dropped_detail: [{field, detail}],
warnings: [strings...],
notes: [strings...],
counts: {parts, vertices, triangles, uv_parts, normals, normals_parts, nodes}
```

Dropped entries are only recorded for unsupported data actually detected in the input
(or for delegated readers, the documented limitations of their tier). Malformed structure
and unsupported container/version/primitive cases return `ok=false` with `error` and one
of:

- `E_EXCHANGE_IO` — file not found;
- `E_EXCHANGE_LIMIT` covers input and geometry limits. The text readers accept up to
  128 MiB, 1,000,000 vertices per mesh, 2,000,000 triangles per mesh and 12,000,000
  scalar values per array. COLLADA and USDA allow 256 parts. Static FBX allows
  8,192 parts and 4,194,304 lines. Before cloning, FBX charges every model using
  shared geometry against a 1 GiB total for positions, indices, UVs and normals.
  Unlinked geometry is counted once. This total excludes temporary storage and metadata.
- `E_EXCHANGE_MALFORMED` — syntax/count/index/reference error;
- `E_EXCHANGE_UNSUPPORTED` — recognised format outside the readable subset (binary USD, `.gltf`, unsupported version/axis/primitive/object).

`ImportResult.scene` (`vbuilder.exchange.scene/1`) keeps `format`, `up_axis`,
`converted_up`, `unit`, `unit_scale`, `parts`, plus `nodes` with `{name, kind, parent,
parent_name, depth, path, mesh}`, `roots` indices, and format extras (`visual_scene`,
`default_prim`, `creator`). Node transforms are recorded as dropped, never baked.

## Honest limits

- No skin weights, skeletons, animation sampling, textures/image decoders, morph targets,
  constraints, cameras, lights or IK are read. Presence is reported as loss.
- Node transforms are not applied; positions remain in file-derived local coordinates
  (plus unit factor and up-axis conversion).
- DAE supports `triangles` + `polylist` only (no `polygons`/NURBS/splines); USDA supports
  tuple point/primvar arrays and the listed mesh attrs; static FBX imports the first normal and UV layers.
- Normals live in `ImportResult.normals`, not in `core.Mesh`; exporting the imported
  Core.Mesh parts through existing writers recomputes face normals rather than consuming
  this layer.
- glTF JSON import is not implemented here (GLB is delegated); `.gltf` returns
  `E_EXCHANGE_UNSUPPORTED`.

## CLI usage

The assets CLI wires this module under `vbuilder assets`:

```powershell
vbuilder-cli assets capabilities [--json]
vbuilder-cli assets import FILE [--format fbx|dae|usda|obj|stl|ply|glb|gltf] [--skeletal | --mesh-out NEW.glb|-o NEW.glb] [--json]
```

`assets capabilities` returns the `vbuilder.exchange.capabilities/1` matrix plus `ok`/`errors`.
`assets import` accepts an optional `--format` override and returns a `vbuilder.exchange.import/1`
result with top-level `format/tier/unit/unit_scale/up_axis`, counts (`parts/names/vertices/triangles/normals`),
`normal_layers`, `losses`, `report` and `scene`; errors preserve `E_EXCHANGE_*` codes. The optional
`--mesh-out NEW.glb` (`-o`) writes the imported static parts through `Formats.write_glb` to a new
`.glb` file in meters (the imported mesh is already unit-scaled; face normals are recomputed and the
separate corner-normal layer is not written). `--format gltf` still returns `E_EXCHANGE_UNSUPPORTED`.

## Verification

```powershell
& wang check src/ExchangeImport.wang
& wang test tests/exchange_import.test.wang --native
```

`tests/exchange_import.test.wang` (11 tests) covers the capability matrix, GameFormats
DAE/USDA/FBX export roundtrips (vertices/triangles/polygons/UV/materials/hierarchy/unit),
synthetic normals+unit+hierarchy+loss fixtures, quad polygon triangulation in all three
formats, FbxSkel skeletal export degradation, delegated OBJ, and malformed/unsupported
rejection. `tests/subdiv_kernel_exchange.test.wang` adds the VB-070 field-matrix assertions
(all 8 formats x 6 fields, retained/lost/unsupported reasons, signals and summary counts)
alongside the VB-076/VB-078 tests.

## Static USDA layers

Open a root `.usda` or a saved `.layers.json` in Studio. The object inspector lists direct sublayers in strength order. Use **Stronger**, **Weaker**, **Mute layer** and **Enable layer**. Undo and redo replace the composed mesh in the viewport. **Save layers** writes a new session beside the root. **Flatten USD** writes a static stage. **Save mesh copy** bakes transforms into metre-scale editable snapshots and opens the copy when there are no pending layer edits.

```powershell
vbuilder-cli assets layers room.usda --json
vbuilder-cli assets layers room.usda --order '["night.usda","day.usda","walls.usda"]' --mute '["day.usda"]' -o night.layers.json --json
vbuilder-cli assets layers night.layers.json -o set.vbuilder --json
```

The root has the strongest opinions. Within the stack, resolve each property independently by full prim path, visiting each subtree before its weaker siblings. Muting a layer skips its subtree. These rules follow the [OpenUSD layer stack](https://openusd.org/release/glossary.html) and [stage muting](https://openusd.org/release/api/class_usd_stage.html) for the supported subset. The comparison task covers [sublayer editing](https://help.autodesk.com/cloudhelp/2025/ENU/Maya-USD/files/USD-for-Maya/USD-Layer-Editor/GUID-FFEFC02A-0936-4303-A6B1-5F276998DA8B.html).

The session contains `schema`, `root` (a filename), `order` (all direct paths exactly once, strongest first) and `muted` (a subset). The report lists `active_layers` with parallel `sha256` digests, winning definitions and attributes in `prims`, and world-space bounds in `parts`. The nested `mesh_import` describes the static reader before this composition pass applies inherited transforms. Save rechecks active inputs and requires a new output path. Reopening a session reads current source files.

Use unique relative USDA paths, up to 64 active sublayers, 16 levels, 32 MiB and 4096 composed prims. Supply static Xform, Scope and Mesh definitions or overrides, explicit transform order, translation, rotateXYZ and positive scale. Inactive and invisible subtrees are omitted. The mesh copy keeps supported UVs and display color, regenerates shading normals and drops hierarchy. Binary stages, arbitrary composition arcs, time samples, variants, renderer networks and custom resolvers are outside this reader.
