# Testing

For a headless mechanical production pass run `pwsh -NoProfile -File scripts/test-production.ps1` after building the pure AOT CLI. Also part of the Geometry tier. It checks the plan, prepared project, mid-take pose, one particle frame, budget rejection and missing-review rejection. It stops at one PNG, never approves the Beacon or runs character regressions. `tests/production.test.wang` separately uses a tiny synthetic cube and a test-only review fixture to exercise delivery, independent receipt verification and tampering. See [the production standard](production.md).

## 1. Toolchain

- Shell: pwsh 7 only. On macOS `pwsh` may be installed via Homebrew at
  `/opt/homebrew/bin/pwsh`; on Windows use the pwsh 7 `pwsh` command.
- Resolve the verified compiler through `-WangExe`, `WANG_EXE`, or the sibling
  `../wang/target/release/wang[.exe]`. Invalid pins fail without PATH/debug fallback.

## 2. Build and check commands

```powershell
# Editor and independent CLI; includes the native test suite
pwsh -NoProfile -File ./scripts/build.ps1
pwsh -NoProfile -File ./scripts/build.ps1 -CliOnly -SkipTests

# Ownership is a separate gate, not inferred from passing native tests
& $env:WANG_EXE check src/main.wang
& $env:WANG_EXE check src/gui.wang
```

AOT integration tests cover viewport picking, modifier edits, automatic saves,
recovery drafts, playback controls, pose sampling and full skinned GLB readback.
Use `-SkipGitFixture` on the CLI matrix where local fixture commits are prohibited.

## 3. Test runs

```powershell
# Native AOT test
& $w test tests/<name>.test.wang --native

# VM interpreter test (heavy geometry is ~900x slower; keep cases small)
& $w test tests/<name>.test.wang
```

Test coverage (Organizer-maintained suite):

| Test file | Area |
|---|---|
| `tests/core_smoke.test.wang` | Core mesh construction, V3 math, unit scale |
| `tests/diagnostics.test.wang` | Topology: boundary / non-manifold edges, loops, components, genus, hash, warnings |
| `tests/formats.test.wang` | GLB / OBJ / STL / PLY read-write round trips and conversions |
| `tests/render.test.wang` | Renderer: view basis, foreground pixel count, PNG encoding |
| `tests/script` / kernel-script and script-pipe cases | vbuilder-pipe parse/eval, pipe chains, `check` rules, trace records |
| MCP cases | JSON-RPC lifecycle, tool call result shapes, error mapping |
| CLI smoke | `spec` exit 0, report/error JSON, exit codes 0/1/2 |
| Examples & spec sync | Every advertised primitive/operator/flag exists; examples verify clean; docs and implementation agree |

## 4. Verification discipline

1. **Headless first.** Run static checks, strict ownership, VM / native headless unit tests,
   resource validation and deterministic replay before any windowed visual verification.
2. **Fix minimal failures.** Re-run only the failing case and its direct dependents; do not
   re-run the full suite by default.
3. **Visual only after headless green.** GUI window / GPU read-back / screenshot checks are
   scheduled separately, only when there is an actual visual change or GPU-specific behavior to
   confirm.
4. **Evidence separation.** Headless evidence and GUI smoke evidence are recorded separately.
   `vbuilder-cli gui --capture out.bmp` writes a BMP framebuffer after several frames (parent
   directory auto-created); convert with
   `sips -s format png out.bmp --out out.png` (or ImageMagick `magick out.bmp out.png`) for
   viewing. A BMP capture is a smoke aid, not a GPU or real-device validation.
5. **Reuse.** Dependency resolution, builds, tests, replays, screenshots and performance
   sampling are incremental. Reuse verified cache and prior evidence under unchanged inputs.
   Invalidate only what source, dependency, resource, compiler, parameter or environment
   changes.
6. **Honest reporting.** Anything not executed is marked `未验证` / unverified; missing
   capability is marked `[blocked]` with the reason. A passing build, empty run or skipped
   check is not recorded as passing.

## 5. Clean-checkout contract

- `wang.lock` and `.gitignore` are committed; `/build/` and `/.wang-tmp/` are ignored.
- Fresh clone: `wang get .` then the native build must leave
  `git status --porcelain --untracked-files=no` clean.
- Do not modify sibling `../wang`, `../wang-gui`, `../BlackEngine` unless explicitly assigned.

## 6. What this guide does not cover

- Real-device / mobile / browser GPU validation is recorded in the relevant platform docs and
  separate suites; do not infer those results from a headless render.
- Test files and scripts are owned by the Organizer and other agents; this documentation owns
  only the command surface and discipline described here.


## Editor / LSP / GUI tests (added in v0.1.0 editor milestone)

- `tests/editor_lang.test.wang`, `tests/lsp.test.wang` — pure Wang `@Test` suites (run with `wang test <file>` and `wang test <file> --native`). Full suite now has 14 `*.test.wang` files (all pass in VM and native AOT).
- `scripts/test-editor-lsp.ps1 -Binary <path>` — pure pwsh 7 real child-process stdio test: writes `Content-Length` frames in 7-byte fragments (exercises `Io.ReadChunk` reassembly and UTF-8 boundaries), checks 10 assertions from `initialize` through `shutdown`/`exit` exit code 0.
- `scripts/test-cli-matrix.ps1` — CLI and native desktop checks (`fmt` dirty/clean `--check` codes, idempotency, `symbols` stdin Chinese labels, help mentions new commands).
- `scripts/build-vsix.ps1` — pure pwsh 7 VSIX packager with archive read-back and `node --check` (when node exists) validation. Verified with VS Code CLI `--install-extension` into an isolated extensions directory.


## 2026-12-27 PLAN audit batch

Additional verification scripts and module suites added while auditing `PLAN.md` (full item status in [plan-audit.md](plan-audit.md)):

```powershell
# Ownership baseline (main + gui + 7 legacy kernel modules; fails on new diagnostics)
pwsh -NoProfile -File ./scripts/check-ownership.ps1 -UpdateBaseline
pwsh -NoProfile -File ./scripts/check-ownership.ps1

# Long-session stability soak (open/edit/undo/switch project/install-unload extension/exit)
pwsh -NoProfile -File ./scripts/test-soak.ps1 -Binary ./build/bin/vbuilder-cli.exe -Iterations 12
```

- Latest Windows x64 evidence (Batch 7): 134 native test files / 823 tests passed; pure AOT CLI+GUI build passed (main 230 modules / 6069 functions; gui 194 modules / 5435 functions); release-candidate.ps1 -Mode Full Windows x64 passed 13/13 suites with report build/release-candidate/windows-x64-batch7/report.json (14 passed, 0 failed, 4 untested [macos-arm64 + blackengine/unity/unreal runtime], 2 non-target [linux]); compare-platform-samples Windows 19/19 (macOS unverified); test-release-chain Windows 17/17 (+ cross-build 18/18); engine fixture report detects BlackEngine/Unity versions but real runtime import remains untested; capability-docs audit 173 checks passed with 0 warnings; ownership baseline passed (0 diagnostics across 9 targets); hygiene passed (618 tracked files); soak passed. Batch 7 added gzip/zstd-subset compressed .blend + hierarchy/instances/modifier/texture/rig/morph/action metadata migration with degraded reports (P11 scoped support), and hard native Wang plugin process timeout supervision on Windows with POSIX wrapper code unverified (VB-195).
- Latest Windows x64 evidence (Batch 8, Blender-parity focus): 138 native test files / 831 tests passed; pure AOT CLI+GUI build passed (main 231 modules / 6171 functions / 658 structs; gui 195 modules / 5537 functions / 479 structs); real Blender 5.4 zstd fixture `build/blend-probe/40_visibility.blend` decoded to 676,414 bytes byte-identical to the reference decoder (source SHA-256 `942c62c3...`), `inspect` and `project import --dry-run` imported 5 parts / 2,404 triangles with UV; generated native project `project check`/`project build` complete in ~50ms after byte-indexed `component_digests` fix (selected Cube/Icosphere/Quadsphere/Torus = 1,436 triangles check ok and build emits GLB; full 5 parts blocked by Suzanne non-manifold 42 boundary + 1 non-manifold edges as expected). `compare blender --json` reports 38 domains (22 native / 9 partial / 7 not-goal) matching `docs/blender-comparison.md`; `check-capability-docs.ps1` passed 173 checks, 0 warnings. `release-candidate.ps1 -Mode Full` Windows x64 passed 12/12 suites with report `build/release-candidate/windows-x64-batch8-final/report.json` (13 passed, 0 failed, 1 untested [macos-arm64], 2 non-target [linux]; engines blackengine/unity/unreal all `status=skipped` per user scope). Ownership baseline passed (0 diagnostics across 9 targets); hygiene passed (622 files); desktop journey/GUI captures/soak/studio CLI all passed inside the Full runner. Batch 8 added full bounded Zstandard compressed-block decoding, evaluated Mirror/Array modifier stacks, structured armature/weights/shape-key/action/timeline extraction, Blender 5.x AttributeStorage mesh attribute import, and large-comment project digest fix with synthetic regressions `blend_zstd` (4 tests), `blend_rich_migration` (1 test), `blend_attribute_storage` (2 tests), `project_blend_digest` (1 test).
- Latest Windows x64 evidence (Batch 9): 143 native test files / 841 tests passed; pure AOT CLI+GUI build passed (main 233 modules / 6255 functions / 669 structs; gui 199 modules / 5813 functions / 499 structs); desktop QuadView + ViewportCache wired: `--quad` capture has four nonblank distinct panes and capture JSON `quad`/`viewport_cache` fields, `--no-viewport-cache` BMP SHA-256 identical (plans=1, uploaded=2, transform_updates=1); Blender migration deepened: raw-content Zstandard dictionary API + dictionary ID/structured errors, evaluated Bevel/Subsurf/Solidify/Smooth/Decimate/Armature modifier stacks, bNodeTree/Principled BSDF + image node parsing, rest/pose linear-blend skinning, relative/absolute shape-key blending, Bezier/quaternion/scale action sampling and layered Action/NLA static strip metadata, 5.x AttributeStorage all-attribute metadata/samples/color_layers; real `40_visibility.blend` dry run decoded 57/57 attributes, parsed 2-node/1-link material graph and evaluated Armature rest identity; selected 4 parts (1,436 tris) `project check` 39ms + `project build` GLB pass; new tests `blend_modifiers`, `blend_nodes_attrs`, `blend_skin_shape`, `blend_actions_nla`, `desktop_quad_cache` plus extended `quad_view` 8 / `viewport_cache` 10 / `blend_zstd` 5; `check-capability-docs` 173 checks, 0 warnings; `release-candidate.ps1 -Mode Full` Windows x64 12/12 suites passed (13 passed, 0 failed, 1 untested [macos-arm64], 2 non-target [linux]; engines blackengine/unity/unreal skipped) report `build/release-candidate/windows-x64-batch9-final/report.json`; hygiene passed 629 files. These results describe Batch 9, not current import limits. For the later formatted dictionary, modifier, pose and shape-clock regressions see [Blender import](blend.md). macOS arm64 was not tested in this run.
- New module docs: [reimport](reimport.md), [exchange-import](exchange-import.md), [poly-holes](poly-holes.md), [multi-props](multi-props.md), [branch-topology](branch-topology.md), [part-rebuild](part-rebuild.md), [face-controllers](face-controllers.md), [delivery-model](delivery-model.md), [retopo-draft](retopo-draft.md), [texture-repair](texture-repair.md), [auto-key](auto-key.md), [time-remap](time-remap.md), [viewport-cache](viewport-cache.md), [quad-view](quad-view.md).
- These modules currently expose pure-Wang APIs with native tests; CLI/GUI wiring for module-only items remains tracked as explicit gaps in plan-audit.md.


## 8. Release-candidate fixture scripts (VB-045/046/189/190/200)

Pure PowerShell 7 scripts (no Python; all artifacts stay under `build/`), verified on Windows x64:

```powershell
# Self-tests (pure PS, no product suites)
pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -SelfTest
pwsh -NoProfile -File ./scripts/test-release-chain.ps1 -SelfTest
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1 -SelfTest
pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode SelfTest

# VB-045 fixed project samples (geometry/examples/characters/game/project build) + optional baseline diff
pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -Binary ./build/bin/vbuilder-cli.exe -ReportPath ./build/release-fixtures/platform-samples-windows-x64.json
# On macOS arm64: produce build/release-fixtures/platform-samples-macos-arm64.json similarly, then on Windows:
pwsh -NoProfile -File ./scripts/compare-platform-samples.ps1 -BaselinePath ./build/release-fixtures/platform-samples-macos-arm64.json
# options: -Binary -ReportPath -BaselinePath -ToleranceAbs -ToleranceRel -WorkDir -KeepWork

# VB-046 self-contained pure-AOT release chain (CLI+GUI copy, sizes, isolated spec/verify/eval/export/GUI capture)
pwsh -NoProfile -File ./scripts/test-release-chain.ps1 -ReportPath ./build/release-chain/report-windows-x64.json
# optional CLI-only cross build (no network; skipped/untested when compiler absent; cross binary not executed on target)
pwsh -NoProfile -File ./scripts/test-release-chain.ps1 -Target macos -WangExe ./build/wang-toolchain/release/wang.exe

# VB-189/VB-190: probe; only the opt-in command below launches engines
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1 -ReportPath ./build/release-fixtures/engine-fixtures.json
pwsh -NoProfile -File ./scripts/engine-fixture-report.ps1 -ReviewedFixture -UnityPipeline -RequireComplete
# env: VBUILDER_<ENGINE>_FIXTURE_CMD, VBUILDER_<ENGINE>_LOG, VBUILDER_<ENGINE>_ROOT, <ENGINE>_EXE; logs in build/release-fixtures/engine-logs/

# VB-200 release candidate (full vs bounded)
pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Full -ReviewedFixture -UnityPipeline # only after art review; all three engines required
pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Limited         # bounded: skips Geometry, soak 2
```

Reports and limits:
- `compare-platform-samples.ps1`: report `build/release-fixtures/platform-samples-<env>.json` (schema `vbuilder.platform-samples/1`), default work dir cleaned unless `-KeepWork`; samples record artifact SHA-256, exact fields, floats with `max(absolute, relative*abs(baseline))` tolerance and repo-relative normalized paths. A missing other-platform baseline / non-Windows host adds an explicit `unverified_environment` entry (e.g. `macos-arm64`) and `cross_platform_verified=false`; never fakes a cross-platform pass. Project build samples use `--no-render` so PNG raster output is not part of cross-platform hashes.
- `test-release-chain.ps1`: copies CLI/GUI into `<work>/release/` with `release-manifest.json`, checks sizes (`-MinBinaryBytes`, default 1 MiB), runs from `<work>/isolated/` with a cleared child environment (no `WANG_EXE`/`WANG_HOME`, system-only PATH, fresh empty `VBUILDER_HOME`), and verifies spec, verify, eval+PNG, export GLB+asset manifest, GUI BMP capture and file signatures. Report schema `vbuilder.release-chain/1`; exits 1 on any failed host-chain check. Cross build (`-Target`) is optional and reports `untested` when no Wang compiler is available; the cross-built binary is never executed on the target OS here.
- `engine-fixture-report.ps1`: [adapter contract and scope](platforms.md#引擎导入和首帧). Probe only by default. With `-ReviewedFixture`, bake a fresh walk and validate import and independent GPU first-frame evidence (nonce, engine/version, file digests, measurements, pixel differences and silhouette overlap). A process exit code, CPU reference or installed Editor alone never verifies a runtime. Schema `vbuilder.engine-fixtures/1`; inspect `complete` or use `-RequireComplete` to reject missing evidence. `-OnlyEngine blackengine|unity|unreal` selects one. `-UnityPipeline` opts in to the temporary Unity Play Mode project and package resolution. For an explicitly reviewed Unreal game map, pass both `-UnrealLevel` and `-UnrealLevelSha256`; see the adapter contract for required content and camera settings.
- `release-candidate.ps1`: per-suite fresh empty `VBUILDER_HOME`/`TEMP` and run dir `build/release-candidate/<run>/`; report `report.json` (schema `vbuilder.release-candidate/1`) carries explicit `passed`, `failed`, `untested`, `non_target` lists plus platforms and engines. `Limited` covers executed checks and sets `full_suite_run_complete=false`. `Full` now requires all three engine results; missing review, absent hosts, CPU-only and import-only receipts leave this suite untested, not passed. The other target platform (macOS arm64 from Windows) stays untested unless run on real hardware; Linux is `non_target`. `-Rebuild` optionally re-runs pure-AOT build before checks; `-BaselinePath` forwards a baseline to the platform sample report.

### 2026-12-27 Windows x64 historical evidence (bounded run, before integrated engine adapters)

- Self-tests: platform samples 7/7; release chain 5/5; engine fixtures 6/6; release candidate 7/7.
- `compare-platform-samples.ps1`: 19/19 samples pass, report `build/release-fixtures/platform-samples-windows-x64.json`, `cross_platform_verified=false`, `unverified_environment=[macos-arm64]` (macOS arm64 machine/baseline not available); `-BaselinePath` match/diff logic also exercised with a temporary Windows baseline and a deliberately mutated baseline (float tolerance, hash mismatch, missing sample detected, exit 1).
- `test-release-chain.ps1`: 17/17 checks pass, report `build/release-chain/report-windows-x64.json`, package `build/release-chain/work-windows-final/release/` (CLI 13,112,832 B, GUI 8,370,688 B, D3D12 GUI capture 1280x840 BMP), `cross_build_status=not_requested`; optional `-Target windows -WangExe ...` path also produced `cross_build_status=built` (18/18 checks, cross-built binary not re-executed).
- `engine-fixture-report.ps1`: BlackEngine detected (`<siblings>/BlackEngine`, git `v0.3.0-273-gcf805c3`), Unity detected (`C:/Program Files/Unity/Hub/Editor/7000.0.0a21`, file version `7000.0.0a21_b2c0d9d3a6f3`), Unreal not found; all three `untested`, `runtime_verified=false`, 0 passed / 0 failed (report `build/release-fixtures/engine-fixtures.json`).
- `release-candidate.ps1 -Mode Limited`: `ok=true`, `full_suite_run_complete=false`; 12 suites passed, 0 failed, 1 untested (`tier_geometry` skipped in Limited), `passed` includes `platform:windows-x64`, `untested` includes `platform:macos-arm64` and `engine:blackengine:runtime:untested`, `engine:unity:runtime:untested`, `engine:unreal:runtime:untested`; `non_target` includes `platform:linux-x64`, `platform:linux-arm64`. Report `build/release-candidate/windows-x64-limited/report.json`.
- Not verified: macOS arm64 execution/GUI Metal acceptance, Linux (non-target, never built/released/validated). Game engines (VB-189/190) were skipped in that run. See [current checks](platforms.md#新引擎夹具实测范围) for adapter results.
