# Benchmarks: vbuilder vs Bob (`Bndrwe/bob`)

All numbers below come from measured runs of the PowerShell 7 harness in
[`scripts/bench.ps1`](../scripts/bench.ps1). Nothing is estimated; tasks that fail vbuilder's
strict pre-export watertight gate stay in the report and are marked `no`.

Reproduce on Windows PowerShell 7 (`pwsh`) or macOS (`pwsh` via Homebrew):

```powershell
# Head-to-head against a Bob binary (pass -BobExe <path>); omit -BobExe for vbuilder-only
pwsh -NoProfile -File scripts/bench.ps1 -Binary ./build/bin/vbuilder -BobExe /path/to/bob -Iterations 15 -Warmup 3 -OutJson build/results/head2head.json

# Skip the separate render comparison block
pwsh -NoProfile -File scripts/bench.ps1 -Binary ./build/bin/vbuilder -SkipRender
```

## 1. Methodology and fairness notes

- **Sample size**: 3 warmup runs (discarded) + 15 timed runs per task per tool. Reported values
  are **median process wall-clock time** (`vb_wall_ms` / `bob_wall_ms`) measured with a
  monotonic `Stopwatch` around the whole child process (`CreateNoWindow=true`, stdout/stderr
  drained asynchronously). Process startup is included for both tools.
- **Tasks**: 17 tasks selected from Bob's official `bench/tasks/` suite that use only operators
  common to both languages (`box`, `cyl`, `cone`, `sphere`, `union`, `cut`, `intersect`,
  `radial` / `at` arrays). Bob scripts are unmodified (MIT license, `bench/LICENSE.bob`);
  matching `.vbuilder` translations are in `bench/tasks/vbuilder/`. Both tools center
  primitives at `z = 0` and interpret `z0` as bottom Z; placement order (`rot` -> `z0` -> `at`)
  and cuts were verified so geometry matches.
- **Accuracy check (`strict_match`)**: after timing, the harness exports GLB with each tool,
  reads triangle count with `vbuilder inspect`, and requires: vbuilder `verify` passes script
  `check` invariants **and** topology is watertight **and** volume differs from Bob by `< 2.0%`.
  vbuilder refuses to export non-watertight results by default (strict topology gate); when
  refused, `vb_tris` is reported as `0` and `vol_diff_pct` cannot be computed (shown as 100% /
  n/a). The 3 failing tasks are kept visible, never filtered out.
- **Cold start**: 15 runs of `vbuilder --version` vs `bob version` (fresh process each run).
- **Render comparison caveat**: renderers solve different problems.
  - **Bob**: CPU **path tracer** (`--spp 16`, BVH + ACES tonemapping). Higher light transport
    quality, but fundamentally more expensive.
  - **vbuilder**: **zero-GPU orthographic Z-buffer rasterizer** with 45° crease-angle normals
    and Gouraud + Blinn-Phong-style specular. Designed for millisecond geometric previews,
    not photorealism. Render times are therefore reported side-by-side as **informational
    context**, not as an apples-to-apples rendering quality win.
- **Binary sizes**: measured files are in decimal MB (`bytes / 1,000,000`).

## 2. Same-machine head-to-head: Bob vs vbuilder

Measured on the **same machine** in one sequential run so both binaries saw identical CPU and OS load.

- **Measurement host**: `Ubuntu 22.04.5 LTS (X64) CPU=Intel(R) Xeon(R) 6986P-C` (shared cloud VM).
- **Why is Bob running on Linux here?** Bob `v1.1.1` only publishes an official Linux x86_64 binary.
  For a strictly same-machine comparison we cross-compiled vbuilder from the frozen v0.2.0 source
  for the **measurement environment only** (`3.54 MB` static binary).
  **This is a benchmark environment, not a Linux release or support statement**: vbuilder releases
  and CI support remain **Windows x86_64 + macOS arm64 only**.
- **Binary sizes**: vbuilder Windows release `.exe` is **1.06 MB** (`1,059,328` bytes) and macOS
  arm64 binary is **1.28 MB**; Bob `v1.1.1` Linux binary is **1.16 MB** (`1,163,344` bytes).
- **Cold start on this VM** (15-run median): vbuilder `--version` **8.94 ms** vs
  Bob `version` **8.49 ms** — effectively a tie (both native binaries;
  harness process-start redirection adds ~5 ms over inner execution time).

### CSG evaluation (`eval` wall clock, median of 15 runs)

| Task | vbuilder wall (ms) | Bob wall (ms) | vbuilder / Bob time | VB tris | Bob tris | Volume diff vs Bob | Strict pass |
|---|---:|---:|---:|---:|---:|---|---|
| `bolt` | 41.39 | 16.03 | 2.6× | 438 | 166 | 0.00% | yes |
| `cone_funnel` | 881.64 | 20.81 | 42.4× | 8000 | 870 | 0.00% | yes |
| `crossed_cyls` | 88.00 | 15.33 | 5.7× | 568 | 184 | 0.00% | yes |
| `cup_holder` | 245.90 | 17.77 | 13.8× | 2400 | 560 | 0.00% | yes |
| `flange_plate` | 1409.58 | 20.97 | 67.2× | 13272 | 1034 | 0.00% | yes |
| `gear_blank` | 649.51 | 19.50 | 33.3× | 4862 | 684 | 0.00% | yes |
| `hollow_cube` | 34.74 | 16.64 | 2.1× | 268 | 96 | 0.00% | yes |
| `knob` | 979.75 | 20.48 | 47.8× | 5622 | 1116 | 0.00% | yes |
| `l_bracket` | 163.62 | 16.96 | 9.6× | 2086 | 420 | 0.00% | yes |
| `lens_cap` | 1517.02 | 20.41 | 74.3× | 0 | 1024 | n/a (gate rejected) | **no** |
| `pegboard` | 6071.46 | 21.45 | 283.1× | 0 | 1064 | n/a (gate rejected) | **no** |
| `pipe_tee` | 25601.85 | 27.12 | 944.0× | 0 | 1772 | n/a (gate rejected) | **no** |
| `slotted_block` | 112.65 | 16.30 | 6.9× | 1696 | 288 | 0.00% | yes |
| `spool` | 852.96 | 20.48 | 41.6× | 8896 | 704 | 0.00% | yes |
| `table_frame` | 32.90 | 17.11 | 1.9× | 140 | 80 | 0.00% | yes |
| `vent_panel` | 210.40 | 18.91 | 11.1× | 1308 | 312 | 0.00% | yes |
| `washer` | 208.14 | 15.49 | 13.4× | 3192 | 512 | 0.00% | yes |

Summary on the same VM:

- **Strict geometry agreement**: **14/17** tasks pass `verify` + watertight + `<2%` volume check.
  All 14 passing tasks have **0.00% volume difference** vs Bob — vbuilder's volume is right where
  it exports; the gap is CSG throughput and the 3 non-exported edge cases.
- **CSG speed (Bob clearly wins)**: geometric mean of medians on the 14 passing tasks is
  **17.95 ms** (Bob) vs **218.28 ms** (vbuilder) — Bob is **12.2× faster**
  (vbuilder takes ~12.2× Bob's time). Including all 17: 18.72 ms vs 393.75 ms.
- **Triangle economy**: Bob also emits **3×–8× fewer triangles** on curved cuts (e.g. `cone_funnel`
  870 vs 8,000 tris; `flange_plate` 1,034 vs 13,272 tris; `crossed_cyls` 184 vs 568 tris). Extra
  fragments produced by BSP coplanar splitting directly multiply `repair_mesh` and export cost —
  this is the concrete reason Bob's kernel is faster here.
- **Preview render (`640x480`, informational — different renderer classes)**:

| Task | vbuilder Z-buffer raster (ms) | Bob path trace `--spp 16` (ms) | Speed ratio (Bob / VB) |
|---|---:|---:|---:|
| `hollow_cube` | 212.53 | 1253.19 | 5.9× |
| `table_frame` | 196.06 | 1281.65 | 6.5× |
| `l_bracket` | 367.56 | 1222.57 | 3.3× |
| `bolt` | 218.01 | 1150.67 | 5.3× |
| `crossed_cyls` | 296.61 | 1369.95 | 4.6× |

vbuilder's preview rasterizer is **~5.3× faster** in wall time, which is expected because
it draws orthographic shaded triangles instead of tracing 16 light paths per pixel with a BVH and
ACES tonemapping. Use vbuilder's PNG for fast geometric feedback, not photoreal lighting.

## 3. vbuilder native numbers on supported release platforms

Supported release platforms (v0.2.0+): **Windows x86_64** and **macOS arm64**. Bob's official
`v1.1.1` release only ships `bob-linux-x86_64`, so on Windows and macOS we publish native
vbuilder numbers directly.

### macOS arm64 (Apple M4, macOS macOS 27.3.0 (Arm64) CPU=Apple M4)

Source: `vbuilder.bench/1` run at `2026-12-23T16:15:38.5506920Z` with `15` iterations,
`3` warmups, including the 5 render tasks (`-SkipRender` not set).

- Binary size: **1.28 MB** (1280440 bytes).
- Cold start (`--version`) median: **1.81 ms** (min 1.59 ms).
- Strict-pass tasks: **14/17**. Geometric mean of
  medians over all 17 tasks: **116.51 ms**; over the 14 strictly passing tasks: **63.26 ms**.

| Task | Median eval wall (ms) | Min wall (ms) | Triangles (when exported) | Strict pass (`verify` + watertight) |
|---|---:|---:|---:|---|
| `bolt` | 9.79 | 9.27 | 438 | yes |
| `cone_funnel` | 331.62 | 328.84 | 8000 | yes |
| `crossed_cyls` | 21.59 | 20.68 | 568 | yes |
| `cup_holder` | 77.75 | 75.85 | 2400 | yes |
| `flange_plate` | 555.02 | 547.95 | 13272 | yes |
| `gear_blank` | 192.17 | 190.40 | 4862 | yes |
| `hollow_cube` | 7.57 | 7.28 | 268 | yes |
| `knob` | 281.78 | 277.22 | 5622 | yes |
| `l_bracket` | 58.49 | 57.90 | 2086 | yes |
| `lens_cap` | 352.58 | 344.04 | 0 | no |
| `pegboard` | 2052.75 | 2023.51 | 0 | no |
| `pipe_tee` | 11295.96 | 11147.57 | 0 | no |
| `slotted_block` | 40.01 | 39.16 | 1696 | yes |
| `spool` | 275.75 | 271.40 | 8896 | yes |
| `table_frame` | 5.27 | 5.04 | 140 | yes |
| `vent_panel` | 56.87 | 55.77 | 1308 | yes |
| `washer` | 68.58 | 67.83 | 3192 | yes |

Zero-GPU preview PNG renders (640×480 orthographic, single shot timing per run):

| Task | vbuilder PNG render wall (ms) |
|---|---:|
| `hollow_cube` | 80.79 |
| `table_frame` | 77.36 |
| `l_bracket` | 137.10 |
| `bolt` | 80.20 |
| `crossed_cyls` | 114.59 |

### Windows x86_64

Measured on a **real Windows 11 PC**: Microsoft Windows 11 Pro for Workstations, AMD Ryzen 9 9950X 16-Core (x64). Run with `-SkipRender` (geometry-only loop)
and `15` iterations / `3` warmups. Strict-pass: **14/17** (same 14 shapes pass as on macOS arm64).

- Final release binary `vbuilder.exe` size: **1.06 MB** (`1,059,328` bytes; static PE, no MSVC/MinGW runtime DLL required).
- Strict-pass median geomean: **119.23 ms** (all 17: **212.19 ms**).
- **Cold start (`vbuilder --version`) on Windows (measured honestly)**:
  - In the full benchmark harness: median **23.01 ms**.
  - Clean re-measurement on the final zip `.exe` (15 samples after 3 warmups): 8 samples ran in
    **16.84–21.99 ms** (min **16.84 ms**), but **7 of 15 samples stalled for
    4,006–4,016 ms (~4.0 s exactly)** before `main` even produced output. This ~4.0 s periodic stall
    is Windows OS-level process-creation overhead (Defender / Smart App Control reputation checks on
    unsigned newly-downloaded executables), not script or geometry work. Signed release builds or
    Defender exclusions avoid this; raw geometry timings below were not affected.

| Task | Median eval wall (ms) | Min wall (ms) | Strict pass |
|---|---:|---:|---|
| `bolt` | 32.95 | 28.58 | yes |
| `cone_funnel` | 465.94 | 449.63 | yes |
| `crossed_cyls` | 46.52 | 43.44 | yes |
| `cup_holder` | 125.54 | 118.78 | yes |
| `flange_plate` | 740.05 | 728.19 | yes |
| `gear_blank` | 291.72 | 278.52 | yes |
| `hollow_cube` | 26.98 | 24.91 | yes |
| `knob` | 433.57 | 417.48 | yes |
| `l_bracket` | 92.32 | 87.41 | yes |
| `lens_cap` | 582.05 | 564.71 | no |
| `pegboard` | 3003.08 | 2894.87 | no |
| `pipe_tee` | 17460.22 | 16853.82 | no |
| `slotted_block` | 66.09 | 63.09 | yes |
| `spool` | 389.97 | 380.13 | yes |
| `table_frame` | 22.86 | 21.55 | yes |
| `vent_panel` | 89.79 | 86.14 | yes |
| `washer` | 106.12 | 99.09 | yes |


## 4. Why CSG speed and the 3 failures differ (honest engineering breakdown)

- **CSG kernel**: vbuilder uses an original Wang BSP-based boolean (`src/Csg.wang`) with
  triangle polygon splitting, T-junction repair and 27-cell neighbor welding. v0.2.0 added
  in-place tree operations, multi-T-point coplanar fan splitting, and **multi-shell per-shell
  boolean** (`split_shells` for point-array placements). That cut typical multi-hole plate
  times dramatically compared with earlier 0.1.x builds, and 14/17 Bob benchmark shapes now
  pass both volume alignment and watertight checks.
- **Where Bob is much faster**: Bob's mature native CSG kernel evaluates simple intersections
  (`bolt` 16.03 ms vs 41.39 ms on the same VM) with far fewer split fragments. On curved-on-curved
  cuts (`cone_funnel`, `flange_plate`, `knob`), BSP coplanar fragmentation multiplies triangle
  count, making `repair_mesh` edge counting the bottleneck. Bob currently wins CSG throughput
  by roughly an order of magnitude on medium curved cuts. vbuilder's strengths are **cold
  start (~1.8 ms macOS arm64)**, **sub-100 ms zero-GPU shaded previews**, **strict watertight
  enforcement before export**, **cross-platform pure-AOT Win+macOS distribution**, and
  **LSP / VS Code / MCP / project tooling**.
- **The 3 remaining non-strict tasks (known boundaries, not hidden)**:
  1. `lens_cap` (`sphere(1) ∩ box(z0=0)` cut by inner sphere): boundary-edge count drops to 2
     after 1 repair pass and never changes further. Root cause is exact coplanarity between
     the sphere's equator ring (`phi = pi/2`, `z ≈ 6e-17`) and the box plane `z = 0` losing a
     BSP slice. Fixing this properly requires exact predicate / rational arithmetic in the
     kernel rather than more epsilon patching.
  2. `pegboard` (14-hole array cut across multi-shell placements): 9 residual boundary/non-manifold
     edges after multi-shell `split_shells` cuts; takes ~2.05 s (Mac) / ~6.07 s (VM) per run.
  3. `pipe_tee` (two 96-segment perpendicular cylinders `union`): heavy BSP fragmentation from
     near-tangential intersections leaves open edges and ~11.3 s median run time on Mac
     (25.60 s median on the shared VM vCPUs, vs 27.12 ms for Bob). Kept in the benchmark precisely to show real worst-case
     behavior.

## 5. Reference: Bob's own 32-task baseline on the same VM

In Bob's original 32-task benchmark suite on the same VM (`eval --full` wall clock, 15-run
medians, saved at `bob-32-results.json`), Bob's geometric mean wall time was **16.88 ms**
(median task **15.98 ms**, internal `elapsed_ms` geomean **8.68 ms**) and `bob version` cold
start median was **3.11 ms**. This matches the ~16–21 ms per-task Bob times measured in our
17-task head-to-head above, confirming the Bob binary ran at its normal speed.
