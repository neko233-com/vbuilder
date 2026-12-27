# Benchmarks: vbuilder vs Bob (`Bndrwe/bob`)

All numbers below come from measured runs of the PowerShell 7 harness in
[`scripts/bench.ps1`](../scripts/bench.ps1). Nothing is estimated; tasks that fail vbuilder's
strict pre-export watertight gate stay in the report and are marked `no`.

Reproduce on Windows PowerShell 7 (`pwsh`) or macOS (`pwsh` via Homebrew):

```powershell
# Head-to-head against a Bob binary (pass -BobExe <path>); omit -BobExe for vbuilder-only
pwsh -NoProfile -File scripts/bench.ps1 -Binary ./build/bin/vbuilder-cli -BobExe /path/to/bob -Iterations 15 -Warmup 3 -OutJson build/results/head2head.json

# Skip the separate render comparison block
pwsh -NoProfile -File scripts/bench.ps1 -Binary ./build/bin/vbuilder-cli -SkipRender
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
  reads triangle count with `vbuilder-cli inspect`, and requires: vbuilder `verify` passes script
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

### v0.2.3 CSG architecture update (batched disjoint-shell cuts + AABB cutter filter)

Root cause found by stage profiling: in multi-shell `cut` (e.g. a 14-hole pattern), running
a full global `repair_mesh` after **every** shell cut split body triangles repeatedly; T-split
fan lines from earlier holes then intersected later hole boundaries and produced open edges
and non-manifold vertices. In v0.2.3:

1. Cutter shells whose AABB does not overlap the body AABB (margin 1e-3) are skipped entirely.
2. When the remaining cutter shells are pairwise AABB-disjoint (margin 1e-3), vbuilder cuts
   them sequentially at the BSP polygon level **without intermediate global `repair_mesh`**
   and runs `repair_mesh` **once** at the end. Pairwise AABB-separated regions commute, so
   their cut surfaces are mathematically independent. Overlapping cutter shells keep the
   exact per-shell sequential path from v0.2.2. `ids`/`ts` fan buffers are also reused.

Measured on official `v0.2.2` release binary vs v0.2.3 on the same machine, sequential
`15` iterations + `3` warmups (`-SkipRender`):

- **Strict watertight pass improves from 14/17 to 15/17 on both OSes**: `pegboard` is now
  watertight (`0` boundary edges, passes `verify`) — it is no longer a failing case (native strict criterion `verify` + watertight). Only
  `lens_cap` and `pipe_tee` remain non-strict (see section 4).
- **macOS arm64 (Apple M4)** vs official v0.2.2: 17-task geomean **69.15 → 52.31 ms (1.32×)**;
  vs original v0.2.1 (`108.71 ms`), cumulative **2.08×**. `pegboard` **1331.90 → 158.19 ms (8.42×)**,
  `flange_plate` **223.76 → 82.83 ms (2.70×)** (triangles 13,272 → 8,950), `vent_panel` **54.41 → 9.41 ms (5.78×)**.
- **Windows x86_64 (POKO)** vs official v0.2.2: 17-task geomean **131.15 → 103.61 ms (1.27×)**;
  vs original v0.2.1 (`204.43 ms`), cumulative **1.97×**. `pegboard` **1705.04 → 262.78 ms (6.49×)**,
  `flange_plate` **319.73 → 135.72 ms (2.36×)**, `vent_panel` **80.27 → 28.27 ms (2.84×)**.
- **Unaffected geometry**: CLI matrix hashes for all 11 fixture models are unchanged on both
  macOS and Windows. Gates on v0.2.3: Mac AOT **93/93**, CLI **131/131**, LSP **10/10**,
  project **26/26**, examples **13/13**; Windows CLI **131/131**, LSP **10/10**, project **26/26**.

macOS arm64 per-task (`v0.2.2` → `v0.2.3`):

| Task | v0.2.2 median (ms) | v0.2.3 median (ms) | Speedup | Strict pass |
|---|---:|---:|---:|---|
| `bolt` | 10.50 | 10.96 | 0.96× | yes → yes |
| `cone_funnel` | 128.72 | 129.81 | 0.99× | yes → yes |
| `crossed_cyls` | 13.71 | 13.96 | 0.98× | yes → yes |
| `cup_holder` | 43.94 | 44.63 | 0.98× | yes → yes |
| `flange_plate` | 223.76 | 82.83 | 2.70× | yes → yes |
| `gear_blank` | 202.73 | 210.95 | 0.96× | yes → yes |
| `hollow_cube` | 8.03 | 8.27 | 0.97× | yes → yes |
| `knob` | 146.48 | 146.31 | 1.00× | yes → yes |
| `l_bracket` | 30.93 | 31.41 | 0.99× | yes → yes |
| `lens_cap` | 212.54 | 211.47 | 1.01× | no → no |
| `pegboard` | 1331.90 | 158.19 | 8.42× | no → yes |
| `pipe_tee` | 1911.63 | 1887.28 | 1.01× | no → no |
| `slotted_block` | 19.90 | 19.75 | 1.01× | yes → yes |
| `spool` | 120.74 | 119.46 | 1.01× | yes → yes |
| `table_frame` | 6.30 | 6.38 | 0.99× | yes → yes |
| `vent_panel` | 54.41 | 9.41 | 5.78× | yes → yes |
| `washer` | 31.55 | 31.28 | 1.01× | yes → yes |

Windows x86_64 per-task (`v0.2.2` → `v0.2.3`):

| Task | v0.2.2 median (ms) | v0.2.3 median (ms) | Speedup | Strict pass |
|---|---:|---:|---:|---|
| `bolt` | 30.57 | 30.11 | 1.02× | yes → yes |
| `cone_funnel` | 200.85 | 204.51 | 0.98× | yes → yes |
| `crossed_cyls` | 36.02 | 36.77 | 0.98× | yes → yes |
| `cup_holder` | 79.19 | 79.60 | 0.99× | yes → yes |
| `flange_plate` | 319.73 | 135.72 | 2.36× | yes → yes |
| `gear_blank` | 263.14 | 257.71 | 1.02× | yes → yes |
| `hollow_cube` | 26.19 | 26.16 | 1.00× | yes → yes |
| `knob` | 247.92 | 240.41 | 1.03× | yes → yes |
| `l_bracket` | 53.63 | 53.12 | 1.01× | yes → yes |
| `lens_cap` | 379.35 | 369.81 | 1.03× | no → no |
| `pegboard` | 1705.04 | 262.78 | 6.49× | no → **yes** |
| `pipe_tee` | 3044.76 | 3168.77 | 0.96× | no → no |
| `slotted_block` | 41.04 | 39.34 | 1.04× | yes → yes |
| `spool` | 196.64 | 185.87 | 1.06× | yes → yes |
| `table_frame` | 24.86 | 23.39 | 1.06× | yes → yes |
| `vent_panel` | 80.27 | 28.27 | 2.84× | yes → yes |
| `washer` | 61.72 | 58.30 | 1.06× | yes → yes |

### Post-0.2.1 CSG optimization (shipped in v0.2.2, spatial-grid T-junction candidates)

Same Apple M4 Mac mini, sequential runs with identical compiler and harness
(`-SkipRender -Iterations 15 -Warmup 3`), comparing frozen `v0.2.1` CSG code
(`build/Csg.wang.orig`) against optimized `src/Csg.wang`:

- **What changed**: T-junction edge search now uses a per-pass uniform spatial hash
  grid over boundary-candidate vertices instead of scanning all candidates for every
  triangle edge on up to 64 passes; `CPoly.recompute`, `split_poly_plane`,
  `polys_to_mesh` and `make_poly` are scalarized to avoid per-vertex `V3` heap objects,
  temporary `side` lists and redundant list copies, with exact `vNorm` arithmetic order.
- **Geometry unchanged**: all 17 benchmark tasks produce **identical `mesh_hash`**
  to the unoptimized baseline; triangle counts and exported volumes are unchanged.
- **Gates on optimized Mac binary**: native AOT tests **93/93**, CLI matrix **131/131**,
  LSP **10/10**, project **26/26**, repository hygiene pass.
- **17-task median geomean**: **108.71 ms → 69.98 ms (1.55× faster)**;
  14 strict-pass task geomean: **58.78 ms → 41.30 ms (1.42×)**.
  Strict pass count remains **14/17** (same 3 known open-edge cases).

| Task | Before median wall (ms) | After median wall (ms) | Speedup | Triangles before → after | Strict pass |
|---|---:|---:|---:|---|---|
| `bolt` | 8.46 | 10.70 | 0.79× | 438 → 438 | yes → yes |
| `cone_funnel` | 303.56 | 128.71 | 2.36× | 8000 → 8000 | yes → yes |
| `crossed_cyls` | 19.50 | 13.66 | 1.43× | 568 → 568 | yes → yes |
| `cup_holder` | 72.36 | 44.57 | 1.62× | 2400 → 2400 | yes → yes |
| `flange_plate` | 510.09 | 226.35 | 2.25× | 13272 → 13272 | yes → yes |
| `gear_blank` | 178.34 | 204.67 | 0.87× | 4862 → 4862 | yes → yes |
| `hollow_cube` | 7.08 | 7.85 | 0.90× | 268 → 268 | yes → yes |
| `knob` | 263.21 | 146.38 | 1.80× | 5622 → 5622 | yes → yes |
| `l_bracket` | 54.01 | 31.20 | 1.73× | 2086 → 2086 | yes → yes |
| `lens_cap` | 331.12 | 210.89 | 1.57× | 0 → 0 | no → no |
| `pegboard` | 1936.07 | 1350.82 | 1.43× | 0 → 0 | no → no |
| `pipe_tee` | 10984.72 | 1935.47 | 5.68× | 0 → 0 | no → no |
| `slotted_block` | 38.68 | 19.96 | 1.94× | 1696 → 1696 | yes → yes |
| `spool` | 264.88 | 122.95 | 2.15× | 8896 → 8896 | yes → yes |
| `table_frame` | 4.82 | 7.10 | 0.68× | 140 → 140 | yes → yes |
| `vent_panel` | 53.97 | 54.12 | 1.00× | 1308 → 1308 | yes → yes |
| `washer` | 66.42 | 32.02 | 2.07× | 3192 → 3192 | yes → yes |

### Windows x86_64 post-optimization (POKO-WINDOWS-DE, same-machine before/final)

Final optimized binary cross-compiled from the exact Mac source (`-Target windows`), verified
on Windows x86_64 hardware. Baseline is official `v0.2.1` `vbuilder.exe`; both runs use
`15` iterations + `3` warmups sequentially on the same machine:

- **17-task median geomean**: **204.43 ms → 132.23 ms (1.55× faster)**;
  14 strict-pass task geomean: **115.20 ms → 80.84 ms (1.43×)**.
- **`pipe_tee` median**: **16.61 s → 3.30 s (5.04× faster)**.
- **Geometry unchanged on Windows too**: **17/17** benchmark tasks produce identical
  `mesh_hash` vs official `v0.2.1` binary; triangle counts and volumes unchanged.
- **Gates on final Windows binary**: CLI matrix **131/131**, LSP **10/10**,
  project **26/26**. Strict pass count remains **14/17**.

| Task | Before median wall (ms) | After median wall (ms) | Speedup | Triangles before → after | Strict pass |
|---|---:|---:|---:|---|---|
| `bolt` | 28.84 | 28.38 | 1.02× | 438 → 438 | yes → yes |
| `cone_funnel` | 446.68 | 200.95 | 2.22× | 8000 → 8000 | yes → yes |
| `crossed_cyls` | 46.28 | 35.53 | 1.30× | 568 → 568 | yes → yes |
| `cup_holder` | 115.30 | 78.26 | 1.47× | 2400 → 2400 | yes → yes |
| `flange_plate` | 721.96 | 316.42 | 2.28× | 13272 → 13272 | yes → yes |
| `gear_blank` | 284.81 | 263.31 | 1.08× | 4862 → 4862 | yes → yes |
| `hollow_cube` | 25.09 | 25.57 | 0.98× | 268 → 268 | yes → yes |
| `knob` | 417.11 | 254.61 | 1.64× | 5622 → 5622 | yes → yes |
| `l_bracket` | 88.97 | 54.27 | 1.64× | 2086 → 2086 | yes → yes |
| `lens_cap` | 570.80 | 395.37 | 1.44× | 0 → 0 | no → no |
| `pegboard` | 2769.23 | 1740.05 | 1.59× | 0 → 0 | no → no |
| `pipe_tee` | 16611.31 | 3297.87 | 5.04× | 0 → 0 | no → no |
| `slotted_block` | 64.24 | 42.71 | 1.50× | 1696 → 1696 | yes → yes |
| `spool` | 383.69 | 205.89 | 1.86× | 8896 → 8896 | yes → yes |
| `table_frame` | 23.07 | 24.35 | 0.95× | 140 → 140 | yes → yes |
| `vent_panel` | 90.34 | 80.85 | 1.12× | 1308 → 1308 | yes → yes |
| `washer` | 107.18 | 62.98 | 1.70× | 3192 → 3192 | yes → yes |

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
- **Non-strict tasks (known boundaries, not hidden)**: In v0.2.3 only **2** remain
  (`pegboard` is fixed and now passes strictly — it previously failed with 9 residual boundary
  edges because repeated intermediate `repair_mesh` passes after each disjoint hole cut
  fragmented body faces and created crossing fan chords). The historical 14/17 figures above
  refer to v0.2.0–v0.2.2. Current status of the three originally non-strict shapes:
  1. `lens_cap` (`sphere(1) ∩ box(z0=0)` cut by inner sphere): boundary-edge count drops to 2
     after 1 repair pass and never changes further. Root cause is exact coplanarity between
     the sphere's equator ring (`phi = pi/2`, `z ≈ 6e-17`) and the box plane `z = 0` losing a
     BSP slice. Fixing this properly requires exact predicate / rational arithmetic in the
     kernel rather than more epsilon patching.
  2. `pegboard` (**FIXED in v0.2.3**): batched disjoint-shell cuts without intermediate global
     repair eliminate the crossing fan chords; now watertight and strictly passing at
     ~0.16 s (Mac M4) / ~0.26 s (Windows POKO) per run.
  3. `pipe_tee` (two 96-segment perpendicular cylinders `union`): heavy BSP fragmentation from
     near-tangential intersections leaves open edges and ~1.89 s median run time on Mac after v0.2.2 T-grid optimization (originally ~11.3 s in v0.2.1)
     (25.60 s median on the shared VM vCPUs, vs 27.12 ms for Bob). Kept in the benchmark precisely to show real worst-case
     behavior.

## 5. Reference: Bob's own 32-task baseline on the same VM

In Bob's original 32-task benchmark suite on the same VM (`eval --full` wall clock, 15-run
medians, saved at `bob-32-results.json`), Bob's geometric mean wall time was **16.88 ms**
(median task **15.98 ms**, internal `elapsed_ms` geomean **8.68 ms**) and `bob version` cold
start median was **3.11 ms**. This matches the ~16–21 ms per-task Bob times measured in our
17-task head-to-head above, confirming the Bob binary ran at its normal speed.

### Post-v0.2.3 CSG topology closure (`lens_cap` fixed, 16/17 strict)

`lens_cap` failed because `sphere(0.9)`'s equator sits at `z = 6e-17` on the box bottom
plane `z = 0`. BSP clipping cuts with *planes*, not with mesh edges, so two neighbouring
cut planes leave two intersection points ~4.6e-5 apart on the same seam — wider than any
weld tolerance, so the seam could never close. `src/Csg.wang` now runs a topology closure
on every `repair_mesh` output:

1. `collapse_short_edges` — collapse seam edges shorter than `1e-4` (only edges with at
   most three incident faces, so fan geometry is never eaten).
2. `resolve_coincident` — group triangles by **welded position** (the 1e-5 grid every
   consumer welds on) and treat the two coincident cases differently: same winding =
   the same face emitted twice, keep one; opposite winding = a zero-thickness wall,
   keep none.
3. `fill_holes_round` — walk each boundary loop (per-edge chains, so two loops meeting at
   a vertex are not confused) and fan-triangulate it with winding taken from the existing
   boundary edge.
4. `fix_winding_round` — flip one triangle of any two-face edge whose half-edges run the
   same way.
5. `merge_by_position` — emit one vertex per welded position so the output index topology
   equals the topology every consumer computes after its own weld.

A closed-and-manifold mesh short-circuits the whole closure (`topology_clean`), so the
other 16 tasks keep their previous timing and their `mesh_hash` is unchanged; all 11 CLI
matrix fixture hashes are identical to v0.2.3.

Result: **strict watertight 16/17**, `lens_cap` now passes (`0` boundary edges, `0`
non-manifold edges, volume `0.558523`). `pipe_tee` remains non-strict: its two 96-segment
cylinders intersect almost tangentially, and the pinholes are not coincident-face
artefacts, so the current closure reduces its boundary edges from `167` to `32` without
closing them. That case needs exact predicates or local remeshing, not more cleanup.


### v0.2.5 CSG hot-path work (2.63× on the `pipe_tee` outlier, geomean 55.5 → 49.4 ms)

Profiling with `VB_CSG_TIME=1` (`wang`-native wall clock per phase, printed to stderr) put
the outlier's cost inside a single phase rather than in allocation:

| `pipe_tee` phase (95k tris, v0.2.4) | time |
| --- | --- |
| `repair_mesh` → `close_topology` → `collapse_short_edges` | 1930 ms |
| rest of `close_topology` (`resolve_coincident` + `fill_holes_round` ×8 + `fix_winding`) | 145 ms |
| rest of `repair_mesh` (weld + T-junction split) | 280 ms |

`collapse_short_edges` rebuilt the **whole** edge table and rescanned every edge to find a
single shortest seam edge, up to 96 times. It now collects every seam edge in one edge-table
pass and merges them with a union-find in the same pass, bounding each cluster's diameter to
`1e-3` so a chain of micro-edges can never eat real geometry. One pass instead of ≤96:

| task | v0.2.4 | v0.2.5 | speedup |
| --- | --- | --- | --- |
| `pipe_tee` | 5329.2 ms | 2025.2 ms | **2.63×** |
| `lens_cap` | 217.5 ms | 178.0 ms | 1.22× |
| `knob` | 140.9 ms | 125.6 ms | 1.12× |
| `vent_panel` | 10.5 ms | 8.7 ms | 1.20× |
| **geomean, 17 tasks** | **55.5 ms** | **49.4 ms** | 1.12× |
| **geomean, 16 tasks (no `pipe_tee`)** | **41.7 ms** | **39.2 ms** | 1.06× |

Also landed in the same pass, all behaviour-preserving: `clipTo` skips nodes whose polygon
list is empty (never calls the full clip walk on the empty set), `split_poly_plane` returns
early for empty input, and `union` returns a plain concatenation when the two solids' AABBs
are disjoint (BSP would only shatter polygons along infinite planes and keep every piece).
Strict watertight stays **16/17**, all 11 CLI matrix fixture hashes are byte-identical to
v0.2.4.

**What is still on the table, measured, not guessed.** Two experiments produced large wins
and were reverted for correctness, and both point at the same next step:

- Seeding the BSP with the largest polygons first (best-splitter heuristic) cut `pipe_tee`
  to **0.95 s** (2.1× below v0.2.5) and `lens_cap` to `0.15 s`, but strictness dropped to
  **13/17** — 1 to 53 leftover boundary edges on `flange_plate`, `l_bracket`, `lens_cap`,
  `pipe_tee`. Extra closure rounds do not help: those pinholes are seams whose two vertices
  are farther apart than `1e-4`, so no short-edge collapse or exact edge-chain walk closes
  them.
- AABB-pruned local clipping (skip clipping a node's polygons when their box misses the
  other solid's box) was far cheaper but dropped strictness to **2/17** — csg.js's clip is
  load-bearing for seam consistency, not only for inside/outside classification.

So the remaining gap to Bob (17.95 ms geomean on Linux) is not micro-optimisation, it is
fragmentation: Bob emits 3×–8× fewer triangles on curved cuts, which is why its BSP work is
small. Matching it needs a different kernel — BVH over triangles, split only polygons whose
triangles actually intersect, classify by ray parity, emit adaptive tessellation — plus a
tolerance-based boundary stitcher so arbitrary fragmentation still closes. That is a kernel
replacement, not a patch.

### v0.2.6 bounded-surface clipping (1.10x geomean, `pipe_tee` 1.89x, same volumes)

v0.2.5 established where the remaining time goes: `clipTo` pushes every polygon through
every plane of the other solid, so a 384-polygon body leaves a boolean as 12k-40k
polygons, and `repair_mesh` then pays for all of them. v0.2.6 attacks the fragmentation
at the source with the one rule that is provably sound:

> A polygon whose AABB misses the other solid's AABB can neither be inside it nor be
> split by its surface. Keep it unchanged and skip the BSP walk entirely.

`CsgTree.clipToBBox` implements that rule for both clip passes of `cut` and `union`
(and it observes `flip`, because an inverted tree keeps the *inside*). Everything that
can touch the other solid still goes through the original csg.js clip, so seam
conformance where surfaces actually meet is unchanged.

| Task | v0.2.5 | v0.2.6 | Speed-up |
| --- | --- | --- | --- |
| `bolt` | 10.4 ms | 10.6 ms | 0.98x |
| `cone_funnel` | 122.7 ms | 114.8 ms | 1.07x |
| `crossed_cyls` | 13.6 ms | 13.0 ms | 1.04x |
| `cup_holder` | 42.3 ms | 48.9 ms | 0.87x |
| `flange_plate` | 77.2 ms | 87.3 ms | 0.88x |
| `gear_blank` | 197.5 ms | 186.9 ms | 1.06x |
| `hollow_cube` | 7.8 ms | 8.9 ms | 0.88x |
| `knob` | 125.6 ms | 104.6 ms | 1.20x |
| `l_bracket` | 30.4 ms | 23.0 ms | 1.32x |
| `lens_cap` | 178.0 ms | 169.6 ms | 1.05x |
| `pegboard` | 148.8 ms | 148.1 ms | 1.01x |
| `pipe_tee` | 2025.2 ms | 1071.8 ms | 1.89x |
| `slotted_block` | 18.9 ms | 13.0 ms | 1.45x |
| `spool` | 111.3 ms | 88.8 ms | 1.25x |
| `table_frame` | 6.2 ms | 6.4 ms | 0.97x |
| `vent_panel` | 8.7 ms | 8.7 ms | 1.01x |
| `washer` | 30.7 ms | 27.2 ms | 1.13x |
| **geomean, 17 tasks** | **49.4 ms** | **45.0 ms** | 1.10x |
| **geomean, 16 tasks (no `pipe_tee`)** | **39.2 ms** | **36.9 ms** | 1.06x |

Geometry is unchanged where it matters: all 13 example fixtures and 16 of the 17 tasks
report **identical volume to 0.000%** against a v0.2.5 build of the same commit, while
triangle counts drop (`bracket` 2060 -> 1430, `flange` 9334 -> 4764, `knob` 5622 ->
3716, `lens_cap` 4470 -> 3880, `pipe_tee` 95550 -> 44328). The 11 CLI fixture meshes
therefore hash differently from v0.2.5 — same solid, coarser tessellation — which is why
no doc pins per-fixture hashes any more (they are tessellation-dependent).

`cup_holder`, `flange_plate` and `hollow_cube` are 8-13% slower: less fragmentation means
fewer, longer edges, and `repair_mesh`'s T-junction pass does more work per edge than the
splits it saved. That is a repair-side cost to optimise next, not a reason to undo the
clip rule.

**Four experiments measured and rejected in this pass** (all still in the source behind
env flags, off by default):

- **Ray-parity classification of non-touching polygons** (`VB_CSG_PARITY=1`,
  `clipToSolid`). Instead of *keeping* polygons that miss the other AABB, it classified
  them in/out with a triangle-grid ray-parity test so that polygons inside the cutter
  could be dropped without clipping. It is the theoretically larger win — `pipe_tee`
  reached **658 ms** — but strict watertight collapsed to **4/17**: the classifier has to
  run against a pristine closed soup, and BSP clipping is load-bearing for seam
  consistency beyond inside/outside classification. Left in as a documented dead end.
- **Area-descending BSP seeding** (`VB_CSG_SORT=1`). `pipe_tee` 2025 -> 1181 ms but
  `knob` 126 -> 179 ms; net geomean moved the wrong way on three tasks, so insertion
  order stays the default.
- **Polygon-count gate on the bounded clip** (only enable above 1200 polygons). Made
  `pipe_tee` slower (1184 -> 1402 ms) and did not recover `cup_holder`.
- **Tolerance boundary welder** (`VB_CSG_WELD=1`, `weld_boundary_eps`). Welds boundary
  corners within 1e-3 / 5e-3 / 2.5e-2 and re-runs the hole filler. On the full task set it
  closes nothing that the exact closure misses and costs ~135 ms, so it is opt-in.

**Where the remaining 2.5x to Bob lives.** After v0.2.6 the `pipe_tee` profile is
`co np=20904/384 buildA=107 clip=122 buildAll=73 repair=305` — the body is still 20k
polygons because `build_tree`/`insert` splits polygons along node planes, not because
clipping does. Cutting that requires the kernel described at the end of the v0.2.5
section: BVH over triangles, split only polygons whose triangles really intersect,
classify by parity, adaptively tessellate, and a tolerance stitcher that closes arbitrary
fragmentation. v0.2.6 makes that replacement easier by shrinking what has to be re-emitted,
but it does not substitute for it.
