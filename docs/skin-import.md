# Editable GLB and glTF intake

This is a **skin** importer, not a static preview, a Blender converter, or
animation injection into an existing file. It produces a new native project
with a self-contained mesh snapshot, editable binding and sampled timeline.
No Blender, plug-in, converter or generator is launched.

## Two-phase import

```powershell
$cli = 'build/bin/vbuilder-cli.exe'
$inputPath = 'assets/assembly.glb'
$options = @('--clip-index','0','--fps','30','--unit','mm')
$scan = & $cli agent import $inputPath @options --dry-run --json | ConvertFrom-Json
if (!$scan.ok) { $scan.result.clips; throw $scan.message }
$scan.result | Select-Object vertices,packed_vertices,open_parts,repair_parts
$scan.result.joint_map
$scan.result.parts
$scan.result.verification

# Use identical options and the digest from the inspected input.
$save = & $cli project import $inputPath @options --expect-source $scan.source_sha256 -o build/Assembly.vproject --json | ConvertFrom-Json
if (!$save.ok) { throw $save.message }
& $cli agent probe build/Assembly.vproject --part $scan.result.parts[0].part --vertices 0 --frame 0 --json
& $cli agent bake build/Assembly.vproject -o build/Rebuilt.glb --json
```

`agent import` and `project import` for these formats return `vbuilder.agent/1`.
The read-only MCP `agent` tool accepts `{"action":"import","path":"assembly.glb","dry_run":true}`.
Never send an output path to MCP. `source_sha256` binds the inspected input
**bytes**, not conversion options. The editable result has a different
`result.output.revision_sha256`; use that for [subsequent plans](agent.md).
A different request must use a fresh output basename. Stale or conflicting
inputs fail before publication. New sidecars publish first; the project is
the last discoverable file. Existing files are never intentionally replaced.

| Option | Meaning |
|---|---|
| `--clip NAME` or `--clip-index N` | Select one action. Index starts at 0. Multiple actions require selection. Duplicate names are accepted instead of rejected: `--clip NAME` picks the first matching version, while `--clip-index N` picks the exact occurrence. `result.clips` and `result.clip_versions` list every entry; each row reports `index`, original `name`, 1-based `version` and unique versioned `clip` name (`walk`, `walk_v2`, ...). `result.clip_name`, `result.clip_version` and `result.clip_matches` describe the selection; `duplicate_clips` lists duplicated raw names. |
| `--bind-only` | Ignore animation channels, not the authored default pose. If the latter differs from bind, preserve it as a constant take. |
| `--take-only` (`take_only`) | Split import: generate only the editable take (and its reference skeleton binding), with no mesh parts. Mutually exclusive with `--bind-only` and with the other split modes. |
| `--skeleton-only` / `--rig-only` (`skeleton_only` / `rig_only`) | Split import: decode only the skeleton hierarchy/binding, with no mesh parts and no take. |
| `--mesh-only` (`mesh_only`) | Split import: decode only editable mesh parts; no skeleton binding and no timeline are emitted. |
| `--fps 1..120` | Sample at this frame grid. Default 30 or the VBuilder take rate. Round the last interval up, holding the final pose. More than 3,600 intervals requires shorter shots or a lower sample rate. |
| `--unit m\|cm\|mm` | Native author units. Default metres, or recover compatible VBuilder units. GLB/glTF always uses Y-up metres. |
| `--drop-appearance` | Explicit consent to drop unrepresented extras such as texture connections, extra UVs and colour/tangent attributes. No automatic loss of weights or extra joints. Only PBR RGB / metallic / roughness factors and UV0 are stored. Normals are always regenerated. Required extensions are not decoded. |
| `--buffers JSON` | For .gltf only. Supply local .bin paths as a JSON array in **external** buffer order. E.g. `--buffers '["assets/assembly.gltf.bin"]'`. Basenames must match. |
| `--tolerance-m N` | Maximum sampled position and joint-origin error, default 0.00001 metres. Joint-axis component error ≤ 0.0001, effective shape-weight error ≤ 0.00001. |

JSON glTF supports inline application/gltf-buffer and application/octet-stream
base64 URIs. External files are **never** inferred, downloaded or opened from
a URI. Call without paths to inspect `result.external_buffers`. Only after
authorizing the exact local files, pass their paths explicitly. Each view is
checked against its own original buffer before merging. External digest =
SHA-256 of `vbuilder.gltf-buffers/1:` followed by the lower-case SHA-256 hex
of the JSON and each explicit binary, in order. With no external buffers it
is just the SHA-256 of the file. The importer rechecks all inputs before write.

## Reconstruction and proof

- One skin, up to 1,024 joints, dense indexed or non-indexed triangles,
  one set of four influences, optional UV0, interleaved attributes, normalized
  u8/u16 weights and UVs. Missing materials use glTF factors. A mesh primitive
  becomes one part. Labels are made unique and safe for pipe expressions.
- The original graph is evaluated with helper nodes, original joint order
  and inverse bind matrices. Following the [glTF skinning rule](https://github.com/KhronosGroup/glTF/blob/main/specification/2.0/Specification.adoc#skinned-mesh-primitives),
  use each joint's world times inverse bind, **not** a second mesh transform.
  In author axes the native animated world is that skin transform times the
  translation to the recovered rest origin. Parent-relative XYZ channels
  then reproduce the same linear-blend skin. Rigid rotated rest bases are
  supported; unresolved shear, reflection or non-rigid joint scale fails.
  Matrix nodes, multiple skins and sparse accessors are outside this profile.
- `joint_map` reports node / palette / new name. A synthetic root may join
  several independent branches. Foreign files lack bone tails; a child or
  incoming segment supplies a display length and `inferred_tails` is true.
  Tails do not determine the matrix inverse bind.
- New authored exports include `asset.extras.vbuilder` (schema
  `vbuilder.skin-map/1`, Z-up heads, tails and per-mesh counts) plus a
  `_VBUILDER_ID` scalar vertex attribute. Copies may be rejoined only if
  their positions, influences and every shape offset agree. Distinct UVs
  remain per corner. Missing or conflicting IDs fail rather than guessing.
  Foreign files without these fields retain per-primitive vertex order;
  coincident points are **not** silently welded. Unused author vertices
  outside the runtime stream cannot be recovered.
- STEP, LINEAR and CUBICSPLINE motion, POSITION shape deltas and effective
  weights are sampled. The result is editable curves, **not** restoration
  of the original rig controls, drivers, event markers, locks or exact
  parametric script. A new document is re-evaluated and its poses checked
  against the original packed vertex stream on every sampled frame, including
  split normals and UV seams. This verifies the chosen grid, not subframes
  or final shading. The [Khronos SimpleSkin example](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/SimpleSkin)
  is a small external interoperability fixture.
- Geometry issues are reported separately. Open surfaces are editable;
  pass `--allow-open` only for intentionally open clean meshes in Agent
  checks/edits/bake or `timeline bake`. [Delivery audit](delivery.md) still
  enforces its own stricter runtime profile, including UV0.

## Split import and duplicate clips

The import job accepts the mutually exclusive split booleans `take_only`,
`skeleton_only` (alias `rig_only`) and `mesh_only`. The JSON report records
`import_mode` (`full`, `take_only`, `skeleton_only`, `mesh_only`), plus
`binding`/`take` booleans and the imported `parts`/`joint_map`. A split import
never mutates the source file or an existing project:

- `mesh_only` keeps the editable geometry snapshot and per-vertex weights in
  memory, but publishes no binding sidecar and no timeline; `joints` is 0 and
  `source_joints` reports the discarded source skeleton size.
- `skeleton_only`/`rig_only` keeps the recovered bone hierarchy in the binding
  text (`skins: []`) and emits no mesh parts and no timeline.
- `take_only` keeps that skeleton binding plus the sampled editable take and
  emits no mesh parts. The take still compiles against the imported skeleton, so
  reusing or extracting motion does not overwrite the binding.
- `--bind-only` still means "no animation"; combining it with `--take-only` or
  two split modes is rejected as a usage error.
- Decode scenes and reports for `skeleton_only`/`take_only` contain zero mesh
  parts. When publishing such a split artifact as a `.vproject`, the native
  project format requires one entry part, so a tiny internal `rig_anchor`
  triangle bound to the root bone is added to the staged project only; the
  imported geometry and timeline names stay untouched.

Duplicate glTF animation names are preserved as distinct versioned takes:
`[{name:"Walk"},{name:"Walk"}]` produces versions `walk` (version 1) and
`walk_v2` (version 2), with the same `clip_versions` list in dry-run and
write reports. Selecting either version yields an independent timeline name
while the binding text, mesh snapshots and joints stay byte-for-byte
identical. Selection by name is deterministic (first occurrence) and reports
`clip_matches`; unsupported names still fail with `E_CLIP`.

Limits: 512 MiB container / merged package, 128 MiB JSON (including encoded data URIs), 128 MiB snapshot
and morph attribute budgets each, 1.6M packed vertices, 4M triangles,
2,048 primitives, 512 editable shape targets, 1,048,576 joint samples,
1 billion packed position comparisons. Split large sequences into
[film shots](film.md) instead of reducing the verification range.
## Mapping table, anchors and advanced skin data

Imported skeletons keep their original node names in `joint_map` (`original`, `bone`, `node`, `joint`). The mapping workbench in `src/RigGuide.wang` validates explicit source-to-target tables (unique sources, target bones must exist, twist rows may share a target, left/right labels must agree and unlabelled sources mapping to sided bones need an explicit `side`). `mapping_save` persists the normalized `vbuilder.bone-mapping/1` table in the project `rigJoints` group (`mapping`) and `mapping_load` restores it; `mapping_resolve` resolves one source and `mapping_joint_map(table, joint_map)` projects a saved table over an import `joint_map` without editing the source GLB. This consumes the same joint map emitted by editable import; `GlbSkin.canonical_bone` remains the heuristic default and is not silently overridden by a saved table. See [rig-edit.md](rig-edit.md) for the mapping, bind-pose/roll, weight cleanup, garment layer and socket-anchor module APIs and their documented limits.

`Binding.RestPose` computes full inverse-bind matrices (including rotated, pre-rotated and non-uniformly scaled imported bones) rather than translation-only pivots; `inverse_bind` is recalculated from the hierarchy on edit/reset. Rest poses and socket anchors are project metadata in the `rigJoints` group, not extra fields in the GLB container; callers that need them after import should load them from the project document (`AgentRig.rest_load`, `SocketAnchors.load`). The [pose regression](pose-regression.md) module checks deformation quality across built-in elbow, knee, shoulder, wrist and crouch poses.