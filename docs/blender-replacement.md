# Replacing Blender: what that actually means for vbuilder

This file is the honest scope statement behind "vbuilder should replace Blender". It exists so
the gap list is written down instead of rediscovered every release.

## The short version

The goal is a reliable game model and animation pipeline: a native editor for artists,
Wang automation for repeatable generation, and a standalone CLI for validation and
engine handoff. Delivery is measured by editable scenes, valid meshes, skinning and
clip data, then real imports and performance tests in the target game. This is not
a claim of feature parity or a certified production budget.

1. Solids and booleans that are correct (watertight, exact volume) and fast enough to be run on
   every save, not once per day.
2. Every operation available from the CLI and MCP with JSON in/out, no GUI required.
3. Deterministic output: same input file, same mesh hash, on macOS arm64 and Windows x86_64.
4. A project format that diffs and merges in git.

## Working inventories

Use the three CLI reports to inspect current coverage. Each has its own denominator. Do not add
the counts across reports. A Blender area, a Maya operation and a plug-in workflow can exercise
the same code.

```powershell
& $cli compare blender --json
& $cli compare maya --json
& $cli compare plugins --json
```

The [38 Blender areas](blender-comparison.md) keep their original boundaries. The Maya list
tracks 26 specific production tasks. The plug-in list tracks 16 workflows including the four
bundled tool families. The latter two are initial working inventories. All three can have
gaps beyond their named tasks. The assessment uses the observable result described in the
reference column. Third-party plug-in loading and file compatibility are outside this comparison.

- **Native** means the named task has a built-in implementation and an inspectable path.
- **Partial** means there is a working subset. Read the notes to identify the remaining work.
- **Missing** means the implementation could not be found. A neighbouring command, an API
  declaration or an unrelated test cannot stand in for it.

Each report points to relevant test source in `related_test`. Run the indicated case to verify
a particular build. A test path alone provides no run status. For GPU work, check the compute
backend separately from Metal or D3D12 window presentation. Record engine imports separately
from file readback. A release still requires both supported hosts.

## Production priorities

Use the [patrol handoff](../demo/README.md#patrol-handoff) as a repeatable integration test. Advance each area against the evidence below. Keep the existing comparison rows open where a workflow still lacks coverage.

| Order | Work | Evidence to collect |
|---|---|---|
| 1 | Deforming characters, clothing and gear | Pair the rigid keeper with a deforming figure. Replay shoulder twist, elbow flexion, planted feet, outfit changes and cloth contacts. Compare skin weights, shape deltas and per-frame vertex errors after import. Check quad flow and pole placement at joints and verify multi-tile paint across socket switches. |
| 2 | Modular levels and traversal | Exercise adjoining coplanar pieces, rotated stairs, obstructed portals and moving doors in [Meridian Court](../examples/levels/meridian.json). Check manifold edges, reachable cells, foot clearance and mesh contact against the same authored geometry. Include shaped lettering and CFF signs. |
| 3 | GPU rendering and scale | Replay the full shot on Metal and Windows hardware. Track compute dispatch, presentation, CPU fallback, peak memory and frame time separately. Use thin walls, translucent layers and offscreen lights to test visibility and probe leaks. Measure transmission, volume, indirect light and color transforms against reference samples. |
| 4 | Engine playback | Run the same checked delivery through Unity, Unreal and BlackEngine. Record import, runtime motion, camera cuts, collisions, texture channels and first frame per engine. Reimport changed assets and check scale, root motion, FBX interchange and the Unreal transfer workflow. |
| 5 | Authoring and review | Record actual pen pressure, compare sequencer overlaps and transitions at frame boundaries, and check decoded audio sync after muxing. Exercise the outstanding add-on tasks through desktop editing and Agent replay. |

For release, recheck every remaining row and run the full candidate gates on one commit with native macOS arm64 and Windows x64 results. Keep the runtime receipts separate from GLB verification and art review.

## Reference workflows and local checks

| Work | Reference | Local check |
|---|---|---|
| Multi-actor playback | [Blender NLA](https://docs.blender.org/manual/en/5.2/editors/nla/introduction.html) and [Maya Time Editor](https://help.autodesk.com/cloudhelp/2026/ENU/Maya-Animation/files/GUID-63B2245A-5D4E-4844-A2F0-A2DFCA39F10C.htm) | [Concurrent pose buffers and picking](../tests/desktop_rig_motion.test.wang), [clip edits](../tests/action_montage.test.wang) |
| Constraints and retargeting | [Blender constraint stack](https://docs.blender.org/manual/en/3.6/animation/constraints/interface/stack.html), [HumanIK](https://help.autodesk.com/view/MAYAUL/2026/ENU/?guid=GUID-FB339D36-C8C0-42E4-B210-AC52E51BB173), [Auto-Rig Pro Remap](https://lucky3d.fr/auto-rig-pro/doc/remap_doc.html) | [Coupled effectors](../tests/body_ik.test.wang), [desktop hand and foot targets](../tests/studio_body_ik.test.wang), [desktop graph](../tests/studio_constraints.test.wang), [mapping](../tests/motion_map.test.wang) |
| Guides and control rigs | [Rigify](https://docs.blender.org/manual/en/5.2/addons/rigify/basics.html), [mGear Shifter](https://mgear4.readthedocs.io/en/master/shifterUserDocumentation.html) | [Template rebuild and export](../tests/rig_modules.test.wang), [FK and IK desktop controls](../tests/studio_body_ik.test.wang), [guide preview, pairing and control stripping](../tests/rig_edit.test.wang) |
| Skin and shape editing | [Smooth skinning methods](https://help.autodesk.com/cloudhelp/2024/ENU/Maya-CharacterAnimation/files/GUID-630C335C-B63E-4F2E-A4A4-AEA1DD00B0D6.htm), [Delta Mush](https://help.autodesk.com/cloudhelp/2025/ENU/Maya-CharacterAnimation/files/GUID-139B703C-28E7-4787-8FD4-C2991BD6C990.htm), [ngSkinTools](https://www.ngskintools.com/v2/features/) | [Detail preservation](../tests/delta_mush.test.wang), [shape channels](../tests/studio_shapes.test.wang), [weight editing](../tests/agent.test.wang), [painting and pose regression](../tests/rig_skin_advanced.test.wang) |
| Cloth | [Blender collision settings](https://docs.blender.org/manual/en/5.3/physics/cloth/settings/collisions.html), [nCloth quality](https://help.autodesk.com/view/MAYAUL/2026/ENU/?guid=GUID-6BF99673-E935-48ED-B371-C62EFD380F1B) | [Indexed cloth, maps, moving body and GLB](../tests/agent_cloth.test.wang), [desktop mesh bake](../tests/studio_shapes.test.wang), [actual panel sweeps](../tests/cloth_surface.test.wang), [desktop and original actor](../tests/studio_dynamics.test.wang) |
| Topology and UVs | [Quad Draw](https://help.autodesk.com/cloudhelp/2026/ENU/Maya-Modeling/files/GUID-03933C1F-1BA7-4E7E-AAB5-31FB0E6A77B2.htm), [LoopTools](https://docs.blender.org/manual/en/3.3/addons/mesh/looptools.html), [UVPackmaster](https://uvpackmaster.com/doc3/blender/3.1.2/20-packing-functionalities/50-lock-overlapping/) | [Retopology](../tests/retopo_chain.test.wang), [loop fitting](../tests/loop_tools.test.wang), [packing constraints](../tests/texture_uv_advanced.test.wang) |
| Buildings and distribution | [Archimesh](https://docs.blender.org/manual/en/3.6/addons/add_mesh/archimesh.html), [Geometry Nodes instances](https://docs.blender.org/manual/en/latest/modeling/geometry_nodes/instances.html), [MASH](https://help.autodesk.com/cloudhelp/2026/ENU/Maya-MotionGraphics/files/GUID-5F45C398-D87D-424E-9F00-51D9FAB5A40B.htm) | [Module splitting](../tests/level_split.test.wang), [surface distribution](../tests/surface_scatter.test.wang), [colliders](../tests/level_delivery.test.wang) |
| Engine handoff | [Game Exporter](https://help.autodesk.com/cloudhelp/ENU/MayaCRE-ManagingScenes/files/GUID-2DB6E7B0-04B8-4585-91E9-7D64B02D0338.htm), [Send to Unreal](https://github.com/EpicGames/BlenderTools/blob/main/docs/send2ue/introduction/quickstart.md) | [Skeletal FBX](../tests/fbx_skel.test.wang), [equipment segments](../tests/equip_events.test.wang), [runtime budgets](../tests/delivery_runtime_advanced.test.wang), [Unreal transfer and registry verification](delivery.md#send-to-unreal) |

## Modeling kernel

Keep the existing BSP fallback until strict topology checks also cover the outstanding
coplanar seams. See the [kernel plan](kernel-plan.md). Prior timings need a new measurement
on the current compiler and hardware before guiding a performance decision.
