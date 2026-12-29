# Motion Scale Profiling (`vbuilder.motion-scale/1`)

Bounded, deterministic scale profiling for large motion libraries. It answers
"how large is this motion directory, how much memory would its decoded keys
cost, and are any files slow to parse" without decoding or retaining all
keyframes at once, and without launching the GUI.

The report schema is `vbuilder.motion-scale-report/1`. Usage / path-guard error
envelopes use `vbuilder.motion-scale/1` with `ok:false`, `code`, `error`,
`passed:false` and empty `digest`.

## CLI

```text
vbuilder-cli anim motion-scale DIR [--json] [--dir DIR]
    [--max-bytes N] [--max-files N] [--max-keyframes N] [--max-ms N]
    [--max-memory-bytes N] [--max-file-bytes N] [--max-depth N]
    [--max-entries N] [--max-outliers N] [--slow-threshold-ms N]
    [--offset N] [--limit N]
```

`DIR` may be given positionally or with `--dir`. `--json` is accepted and
ignored as a positional candidate; the subcommand always emits one compact JSON
object to stdout and exits `0` when `ok` is `true`, `1` otherwise.

Library entry points in `src/MotionScale.wang`:

- `pub fn evaluate(args: List<string>) -> json` — parses flags and returns the
  report; checks `--json`, flag values and missing/unknown arguments.
- `pub fn profile_dir(dir: string, budget: json) -> json` — runs the bounded
  scan with a JSON budget object and returns `vbuilder.motion-scale-report/1`.

## Recognized inputs and counting rules

| File | Recognition | `clips` | `keyframes` | Memory model |
|---|---|---|---|---|
| `*.bvh` | extension | `1` when `MOTION` has pose rows | count of non-empty `MOTION` data rows | `keyframes * channels * 8 + 512 * clips` (one `float64` per declared `CHANNELS` entry) |
| `*.timeline.json` | `"schema":"vbuilder.timeline/1"` in first 4096 bytes | `1` | `[phase, ...]` rows inside `"keys"` arrays or inside a `"tracks"` object | `keyframes * 56 + 512 * clips` (7 `float64` fixed stride) |
| `*.json` motion group | `"schema":"vbuilder.motion-library/1"` in first 4096 bytes | objects inside `"clips"` array | `[phase, ...]` rows inside `"keys"` arrays or a `"tracks"` object | `keyframes * 56 + 512 * clips` |

Other `.json` files (e.g. rig or stage descriptors) are counted in
`caps.skipped_unknown` and excluded from totals and digest; other extensions are
ignored. Files are read in 64 KiB chunks (`fs.open_reader` / `read_chunk`), so
at most one bounded file and a small streaming state machine are resident at a
time. Neither `Json.Parse` nor `anim.Clip` / `List<float64>` keyframe lists are
built for the scanned files.

## Report fields

| Field | Meaning |
|---|---|
| `schema`, `ok`, `passed`, `code`, `error` | `vbuilder.motion-scale-report/1`; `ok` and `passed` are false when any budget or guard violation occurs; `code` is `""`, `E_BUDGET` or `E_PATH_ESCAPE` |
| `dir` | Normalized absolute root directory |
| `digest` | 64-char lowercase SHA-256 of sorted relative names, sizes, kind, clips and keyframes |
| `budget` | Normalized effective budget (defaults filled in, values clamped) |
| `totals` | `files`, `bytes`, `clips`, `keyframes`, `estimated_memory_bytes` (hard-capped), `estimated_memory_uncapped`, `memory_cap_bytes` |
| `paging` | `offset`, `limit`, `total`, `returned`, `has_more`, `pages` |
| `files_page` | Window of `paging.limit` records from sorted files: `path`, `kind`, `bytes`, `clips`, `keyframes`, `estimated_memory_bytes`, `parse_ms` |
| `outliers` | Up to `max_outliers` slow-file records sorted by `path` name: `path`, `parse_ms`, `bytes`, `relative_latency` (`parse_ms / mean_parse_ms`) |
| `caps` | `memory_hit`, `file_size_skipped`, `skipped_unknown`, `depth_skipped`, `entries_skipped`, `entries_cap_hit`, `symlinks_skipped`, `path_escapes`, `bad_paths`, `malformed_files` |
| `timing` | `scan_ms`, `parse_ms_total`, `mean_parse_ms`, `slow_threshold_ms`, `elapsed_ms` |
| `violations` | Deterministically ordered list of failed budget / guard dimensions |

`violations` order: `max_bytes`, `max_files`, `max_keyframes`, `max_ms`,
`max_memory_bytes`, `file_size_cap`, `depth_cap`, `entries_cap`, `path_escape`,
`malformed_files`.

The digest covers `"vbuilder.motion-scale/1\n"` followed by one tab-separated
line per recognized file in bytewise-sorted relative path order:
`path \t size \t kind \t clips \t keyframes \n`. It deliberately excludes file
timestamps, absolute checkout paths, paging windows, budgets, timing and
estimated memory, so repeated runs, mtime-only rewrites and different pages
produce the same digest. Changing a file's name, size, clip count or keyframe
count changes the digest.

## Budget flags and hard caps

| Flag / budget key | Default | Hard clamp | Failure dimension |
|---|---|---|---|
| `--max-bytes` / `max_bytes` | 67108864 (64 MiB) | 1 .. 1073741824 | `max_bytes` |
| `--max-files` / `max_files` | 4096 | 1 .. 65536 | `max_files` |
| `--max-keyframes` / `max_keyframes` | 2000000 | 1 .. 100000000 | `max_keyframes` |
| `--max-ms` / `max_ms` | 5000 | 1 .. 600000 | `max_ms` |
| `--max-memory-bytes` / `max_memory_bytes` | 268435456 (256 MiB) | 64 .. 4294967296 | `max_memory_bytes` |
| `--max-file-bytes` / `max_file_bytes` | 1048576 (1 MiB) | 64 .. 8388608 | `file_size_cap` |
| `--max-depth` / `max_depth` | 6 | 0 .. 16 | `depth_cap` |
| `--max-entries` / `max_entries` | 8192 | 1 .. 65536 | `entries_cap` |
| `--max-outliers` / `max_outliers` | 16 | 0 .. 64 | — |
| `--slow-threshold-ms` / `slow_threshold_ms` | 0 | 0 .. 600000 | — |
| `--offset` / `offset` | 0 | 0 .. 65536 | — |
| `--limit` / `limit` | 32 | 1 .. 256 | — |

Any `max_*` guard hit sets `passed=false` and `ok=false`: a truncated scan is
not certified as passing a budget. `estimated_memory_bytes` is hard-capped at
`max_memory_bytes`; `estimated_memory_uncapped` retains the model sum (clamped
to `int64` max) for diagnosis.

## Traversal guards

- Input `DIR` containing `..` is rejected with `E_PATH_ESCAPE`. A symlink root
  is also rejected with `E_PATH_ESCAPE`.
- A single `Sys.FsWalk` lists relative descendants from the root. Every
  candidate path is checked segment by segment (rejecting `.`, `..`, control
  chars, `/`, `\`, `:`, `"`, and dot-prefixed names), then lexically verified to
  remain under the root.
- Every entry is `lstat`'ed with `follow=false`; symlinks are skipped and never
  descended into (`caps.symlinks_skipped`).
- Depth is the number of `/` separators in the relative path; entries deeper
  than `max_depth` increment `caps.depth_skipped` and are not read.
- Entry count above `max_entries` sets `entries_cap_hit` and stops further
  per-entry stats/reads.
- File size from `lstat` above `max_file_bytes` increments
  `caps.file_size_skipped` before opening. Chunk reads are also byte-capped.
- BVH lines are capped at 64 KiB; JSON container depth is capped at 64 and
  object-key strings at 128 bytes, preventing pathological files from
  exhausting memory.

## Outliers and timing

`parse_ms` is the per-file wall-clock delta from `Time.NowMs()`. Outliers use
`relative_latency = parse_ms / mean_parse_ms` (denominator 1 when zero) and are
always sorted by path name, never by duration, so the report stays deterministic
under equal or noisy timings. `slow_threshold_ms=0` disables the duration floor
(top-K in name order); a positive value filters `parse_ms >= threshold`.

## Honest limitations

- **Estimated, not measured memory.** `estimated_memory_bytes` is a fixed
  stride model of decoded key storage, not process RSS, allocator overhead,
  GPU buffers, or the memory used by the desktop editor's cached clips.
- **Scan/parse only.** This does not measure GUI frame time, edit/commit
  latency, retargeting or skinning cost. It provides a bounded, repeatable
  memory/latency signal for large motion groups; editor interaction profiling
  still needs in-process instrumentation.
- **Environment-dependent CPU time.** `Time.NowMs()` is a 1 ms wall clock, not
  a monotonic high-resolution timer; parse and elapsed milliseconds vary by
  machine, disk cache and OS load. Never treat a reported `max_ms` pass as a
  cross-platform performance SLA. Digest and counts are deterministic; timing
  is not part of the digest.
- **`Sys.FsWalk` materializes the directory listing itself** before our
  `max_entries` cap can stop per-entry work (the platform `fs.walk` limit is
  1,048,576 items / 64 MiB of names on Win64). The cap bounds subsequent
  stats and file reads, not the internal listing buffer.
- **Lexical streaming counter.** The JSON scanner counts key rows and clip
  objects in a bounded state machine; it does not fully validate RFC 8259
  syntax, numeric ranges or library semantics. Use `JsonGuard.valid` and
  `MotionGroups.parse` for strict validation before publication.
- **No snapshot isolation.** Concurrent file changes during traversal can
  produce inconsistent stat/read pairs; no symlink following or path escape is
  permitted, but atomic directory snapshots are not provided.
