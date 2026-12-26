# Benchmark task pairs (vbuilder vs Bob)

17 modeling tasks translated line-for-line from the official benchmark suite of
[`Bndrwe/bob`](https://github.com/Bndrwe/bob) (`v1.1.1`, MIT license — see `LICENSE.bob`)
into `.vbuilder`. Only tasks using primitives and CSG supported by both tools
(`box`, `cylinder`, `cone`, `sphere`, `union`, `cut`, `intersect`, `radial`, `at` arrays)
were selected; Bob-only `bevel` / `shell` / `revolve` / `subsurf` operators were excluded.

- `tasks/bob/<name>.pipe`: unmodified Bob benchmark scripts.
- `tasks/vbuilder/<name>.vbuilder`: faithful `.vbuilder` equivalents (note placement order
  is `rot -> z0 -> at` in vbuilder, and `at` on a primitive places the primitive center).
- `tasks/tasks.json`: ordered task name list used by `scripts/bench.ps1`.

Run a head-to-head benchmark with PowerShell 7 (`pwsh`) and no Python:

```powershell
pwsh scripts/bench.ps1 -Binary ./build/bin/vbuilder -BobExe /path/to/bob -Iterations 15
```

vbuilder-only on any supported host (macOS arm64, Windows x64):

```powershell
pwsh scripts/bench.ps1 -Binary ./build/bin/vbuilder -SkipRender
```

Raw JSON is written to `build/bench/results.json`. Full methodology, caveats and measured
numbers are in [`docs/benchmarks.md`](../docs/benchmarks.md).
