# Bring your own character (import pipeline)

vbuilder does not need you to model inside it to use its animation library. The
`anim check` / `anim inject` / `anim preview` loop below reads binary `.glb` characters — a Mixamo
download, a Blender export, a DCC-authored rig — and stamps them with the built-in clip library.
Editable `.glb` or `.gltf` + explicit external `.bin` skin intake into a native project is a
separate path documented in [skin-import.md](skin-import.md) and [gltf-scene.md](gltf-scene.md).

Three commands make up the loop:

```powershell
# 1. what is in this file? (skin shape, joint naming coverage, weights, clip coverage)
vbuilder-cli anim check hero.glb --require-core --json

# 2. retarget the built-in library onto its skeleton, keep mesh + skin untouched
vbuilder-cli anim inject hero.glb -o hero-rigged.glb --anim all --json

# 3. look at the result without a DCC (CPU LBS + the built-in rasterizer)
vbuilder-cli anim preview hero-rigged.glb --anim walk --time 0.3 --view iso --size 900x1200 --render walk.png
```

## What `inject` does

1. Reads `skins[0].joints`, node names, the node parent graph and rest translations.
2. Maps every joint name to a canonical bone name (see the table below). Unmapped joints keep
   their own identity and are simply not animated.
3. Rebuilds the rig from those joints and runs the same `anim.retarget` used for the built-in rigs,
   so translation amplitudes scale with the character's own height.
4. Appends one glTF animation per clip: a shared input accessor for time, one rotation sampler per
   joint, and one translation sampler for the root when the clip actually moves.
5. Writes a new GLB with the original JSON, mesh buffers, materials and skin data untouched. Only
   `accessors`, `bufferViews`, `animations`, `buffers[0].byteLength` and the file header change.

`animations` is replaced by default (re-running is idempotent); pass `--keep-existing` to append
next to the clips already in the file.

## Joint name mapping

Recognised spellings per canonical bone. Colon prefixes (`mixamorig:`), `.L`/`.R` suffixes and
`left`/`right` prefixes are all handled; matching ignores case, spaces, `-` and `_`.

| Canonical bone | Accepted spellings |
|---|---|
| `hips` | hips, hip, pelvis, root |
| `spine` | spine (no numeric suffix) |
| `chest` | chest, upperchest, lowerchest, spine1, spine2, spine.001 … |
| `neck` | neck |
| `head` | head |
| `jaw` | jaw |
| `*_shoulder` | shoulder, clavicle |
| `*_upper_arm` | arm, upperarm, uparm |
| `*_lower_arm` | forearm, lowerarm, loarm |
| `*_hand` | hand |
| `*_upper_leg` | upleg, thigh, upperleg |
| `*_lower_leg` | leg, shin, calf, lowerleg |
| `*_foot` | foot |
| `*_toe` | toe, toebase |
| `*_ear` | ear |
| `tail_01` | tail |

`check` reports `mappedJoints`; anything below the full joint count means part of the skeleton will
not animate. Mixamo and default Blender naming both reach 100% on `demo/models/mixamo-named-hero.glb` (the
champion with every joint renamed to Mixamo spelling) — `anim check` reports `mappedJoints: 21`.

## What `check` validates

| Field | Meaning |
|---|---|
| `joints` / `mappedJoints` | skeleton size and how much of it the canonical mapping covers |
| `clips` / `channels` | animation count and channel count |
| `verticesChecked` / `badWeightVertices` | first skinned primitive; weights must sum to 1 ± 0.02 |
| `badQuaternions` | rotation samplers whose quaternion norm is not 1 ± 0.01 |
| `missingRequired` | with `--require-core`: which of `idle`, `walk`, `run`, `attack`, `onhit`, `death` are absent |
| exit code | 0 clean, 1 broken file / missing skin, 3 valid file but required clips missing |

Channel targets and sampler accessor references are bounds-checked; a file that points at a
missing node or accessor fails instead of producing a silently broken GLB.

## Limits (honest)

- **Clip-library scope.** The built-in clips are procedural keyframes stamped by sampling; this pipeline
  does not bake IK into clips and has no solver for uneven terrain. IK and constraints are available in
  editable timelines and Agent edits: two-bone/chain IK, pose constraints, single-plane `anim.ground`
  contact and spring secondary motion ([ik.md](ik.md), [pose-constraints.md](pose-constraints.md)).
  Curve/Bezier-handle editing, dope-sheet summaries and onion frames are provided by the
  [CurveEdit](curve-edit.md) data kernel and the Studio Graph Editor, Dope Sheet and Onion panels.
- **Rest rotations in the imported hierarchy are ignored** when deriving joint pivots (translations
  only). Non-trivial rest rotations therefore shift pivots slightly; the emitted animation itself is
  still authored in the joint's local space.
- **Joint-side detection is name-based.** A skeleton with mirrored names (both arms called `arm`)
  cannot be split into left/right.
- **UV/texture scope for this pipeline.** `anim check/inject/preview` pass source UVs and textures through
  untouched and never sample textures in the preview renderer. vbuilder can author/unwrap UVs via
  `uv()` and the Agent `uv.*` seams/islands/packing/lightmap tools ([uv-tools.md](uv-tools.md)); there is
  a [desktop island editor](studio.md), but no freehand seam drawing or texture baking in this importer.
- **Morph scope.** `anim inject` neither creates nor edits morph targets; editable projects support
  corrective shape animation through the Morph module ([morph.md](morph.md)). Blend trees are out of
  scope for this pipeline.
- **Format scope.** `anim check`, `anim inject` and `anim preview` read binary `.glb` only. Editable
  `.glb` / `.gltf` skin intake with explicit `--buffers` for external `.bin` is available through
  `project import` / `agent import` ([skin-import.md](skin-import.md), [gltf-scene.md](gltf-scene.md));
  static FBX/DAE/USDA/OBJ/STL/PLY mesh intake is covered in [assets.md](assets.md), and skeletal FBX 7.4
  ASCII export and matching `FbxSkel.import_scene` JSON import in [fbx-skel.md](fbx-skel.md) (the ASCII subset only; no arbitrary binary FBX or USD scene pipeline).

## Preview renderer path

`anim preview` evaluates the node graph at one instant (LINEAR + normalized quaternion
interpolation), builds joint matrices as `world(joint) * inverseBindMatrix`, runs 4-influence linear
blend skinning on the CPU, converts Y-up to the model Z-up convention and hands triangles to the same
zero-GPU rasterizer used by `eval --render`. It is a structural/visual check, not a reference
renderer: no shadowing, no per-pixel lighting, no texture sampling.
