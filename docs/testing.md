# Testing

## 1. Toolchain

- Shell: pwsh 7 only. On macOS `pwsh` may be installed via Homebrew at
  `/opt/homebrew/bin/pwsh`; on Windows use the pwsh 7 `pwsh` command.
- Wang compiler resolution: the sibling `../wang/target/release/wang[.exe]` release build is the
  default. `-WangExe` or `WANG_EXE` may pin an already-verified compiler; an invalid path must
  fail loudly. Never fall back to PATH, a debug build, another worktree, or a missing feature
  by swapping compilers.

## 2. Build and check commands

```powershell
# Headless CLI build -> build/bin/vbuilder
pwsh -NoProfile -File ./scripts/build.ps1

# Headless CLI + GUI
pwsh -NoProfile -File ./scripts/build.ps1 -WithGui

# Direct native build
$w = Get-Wang
& $w build-bin src/main.wang --backend native --no-plugins -o build/bin/vbuilder

# Ownership / static check (must show ownership: ok (single-owner model))
& $w check src/main.wang
```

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
   `vbuilder gui --capture out.bmp` writes a BMP framebuffer after several frames (parent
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
