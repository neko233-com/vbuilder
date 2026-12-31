# Agent-first film workflow

A `vbuilder.film/1` shot sheet is **data**, not a script. A film references
[Agent-ready projects](agent.md) or pipe scenes; it does not execute generators,
plugins or Blender. One project timeline describes an individual take. A shot
sheet can sequence many takes, actors and cameras without creating a single
enormous skeletal clip. The same evaluated pose can be probed numerically, shown
as a single PNG, or streamed to H.264 MP4.

## Decode a frame

```powershell
$proof = & $cli film decode walk.mp4 --frame 50 --json | ConvertFrom-Json
if ($proof.ok) { & $cli film decode walk.mp4 --frame 50 --expect-source $proof.revision_sha256 -o build/walk50.png --json }
```

The CLI and read-only MCP `film` tool can inspect a zero-based frame. Inputs up to 64 MiB include GIF, uncompressed RGB AVI, wang-av VP8 keyframe WebM, optional VP9 WebM and MP4 produced by the portable VBuilder AVC encoder. The portable MP4 path checks the codec description, seeks from the preceding IDR and reads limited-range 4:2:0 PCM macroblocks and P skips. Other local MP4 files can use AVFoundation on macOS or Media Foundation on Windows, including inter-frame AVC and HEVC when the system has a decoder. These readers return display-order samples in stored pixel orientation. Color conversion can vary across systems. A device name in the composite report describes blending only.

For system MP4, inspection retains the selected frame. Studio and `film composite` retain decoded video for scrubbing. The limits are 8,192 frames per input, 4,096 pixels per axis, 2,097,152 pixels per frame and 67,108,864 decoded pixels across system clips. The sequence clock must match presentation times within 1 ms. Only explicit audio strips play sound. To include embedded sound, add an audio strip referencing the same MP4 source. The portable stream-copy and verification contracts remain unchanged.

PNG output is CLI-only and requires a new path, a matching input digest and at most 8 MiB encoded. `film verify` independently checks the index and access units.

## Attach encoded AAC

```powershell
$proof = & $cli film mux silent.mp4 --audio track.aac --json | ConvertFrom-Json
if ($proof.ok) { & $cli film mux silent.mp4 --audio track.aac --expect-source $proof.revision_sha256 -o build/mix.mp4 --json }
& $cli film verify build/mix.mp4 --json
```

This path accepts a silent constant-rate MP4 with one High 4.1 AVC track, no edit list, all IDR, four-byte NAL lengths and no reordered frames. Use up to 1,024 frames, an integer number of 48 kHz ticks per frame, and up to 8 MiB per movie. Supply up to 1 MiB of mono or stereo AAC-LC ADTS at 48 kHz without CRC, with at most 1,024 packets. The two durations must agree exactly. Omit `--offset`.

For WAV or FLAC use `film mux VIDEO.mp4 --audio SOUND.wav --audio-codec aac` with the same video constraints. For a sequence with active audio use `film composite EDIT.sequence.json --audio-codec aac --device gpu`. Repeat the codec option on publication with `--expect-source SHA -o NEW.mp4`. PCM is still the default. The optional FFmpeg 7 provider described [below](#composite-overlays) must include the native AAC encoder. wang-audio converts to 48 kHz, FFmpeg encodes AAC-LC at 64 kbit/s per channel, and wang-av muxes the packets. Delay and padding are automatic. Omit offset and manual trim options. A changed AAC bitstream invalidates the preview revision. The composite writer uses 8-bit intra High 4.1 with at most 8,192 macroblocks per frame and 12,000 per second, including edge padding. For example, 320×240 at 30 fps fits this rate. The 8 MiB file limit still applies.

By default the track uses the entire coded duration. If the encoder declares one 1,024-sample delay and a final padding count of 0–1,023, pass both `--priming 1024 --tail N` during preview and export. The shared wang-av muxer writes the edit and final duration. VBuilder compares every video and audio packet against the inputs before writing. `film audio` and `film verify` inspect this profile without decoding or extracting WAV.

When configured, the FFmpeg AAC decoder handles this wang-av profile on timeline reimport, decoding the priming packet before discarding delay and padding. A six-frame test at 24 fps recovered 12,000 stereo frames. AVFoundation alone returned 9,888 on the same file. Use PCM when downstream tools require exact sample counts.

Reported samples follow the MP4 presentation clock. Player handling varies. On macOS, `afconvert` applied 2,112 priming samples to the 30-frame wang-av fixture, yielding 47,040 samples for a 48,000-tick movie with declared priming 1,024 and tail 128. Use PCM below when downstream sample counts must match exactly.

## Attach a PCM soundtrack

```powershell
$job = & $cli film mux walk.mp4 --audio foley.wav --offset 2 --json | ConvertFrom-Json
if ($job.ok) { & $cli film mux walk.mp4 --audio foley.wav --offset 2 --expect-source $job.revision_sha256 -o build/mix.mp4 --json }
& $cli film verify build/mix.mp4 --json
& $cli film audio build/mix.mp4 --json
```

Start with silent VBuilder portable AVC, up to 8192 frames and 64 Mi pixels total. After validating every video sample, the writer copies the AVC data unchanged. It converts mono or stereo WAV or FLAC at 8000–48000 Hz to signed little-endian 16-bit `ipcm`. The sample entry follows the [FFmpeg PCM configuration reference](https://github.com/FFmpeg/FFmpeg/blob/master/libavformat/movenc.c). Player support varies.

The optional offset is in whole video frames, starting at zero. Both delay and final duration round independently to the nearest sample on the rational video clock. Short inputs receive trailing silence. Long inputs end with the video. The revision pins both input files and the offset.

Use `film audio` to inspect this exact two-track layout. Add `--expect-source SHA -o NEW.wav` to extract it. Both actions allow read-only MCP inspection and CLI publication to new paths. Each input and output is limited to 8 MiB. `film decode` reads video frames from this layout and `film verify` checks the audio tables and decodes the video. Finish splicing and compositing before attaching audio.

## Composite overlays

Use this `edit.sequence.json` beside two silent portable AVC movies at 24 fps. The first active base clip sets the canvas. Here it must be at least 80 × 48 pixels.

```json
{"schema":"vbuilder.sequence/1","fps":24,
 "sources":[{"id":"a","path":"walk.mp4"},{"id":"b","path":"detail.mp4"}],
 "strips":[{"id":"shot","source":"a","out":24},
           {"id":"inset","source":"b","in":1,"out":13,
            "overlay":{"start":4,"rect":[16,12,64,36],"opacity":80,"fade_in":4,"fade_out":4,"wipe":6}}]}
```

```powershell
$proof = & $cli film composite edit.sequence.json --frame 7 --device gpu --json | ConvertFrom-Json
if ($proof.ok) { & $cli film composite edit.sequence.json --frame 7 --device gpu --expect-source $proof.revision_sha256 -o build/layered.mp4 --json }
```

- Base strips concatenate using explicit exclusive `out`. Each overlay starts at its zero-based output frame, must fit the base duration and draws in strip order. A trim can begin between IDRs. A repeated strip gets one envelope across all repeats. Muted strips contribute no frames.
- `rect` is an optional top-left pixel rectangle [x,y,width,height] within the canvas, default full size. Opacity defaults to 100 percent. Fade-in and wipe reach full strength on their Nth frame. Fade-out applies the same ramp in reverse. Lengths default to zero. Sampling uses nearest pixel centres and source-over in display RGB.
- In Studio use Overlay, At head, the opacity percentage, Fade, Wipe and Base. Next cycles through obscured strips. Red indicates an overrun. The edit `{"op":"overlay","id":"inset","layer":{"start":4,"opacity":60}}` replaces the whole overlay. Use `{"op":"base","id":"inset"}` before splitting. Copy JSON preserves resolved layers. Stream-copy commands reject overlays.
- CLI and read-only MCP return a decoded frame digest (default frame 0). CLI output renders the whole edit. The revision pins the sheet, every source and the active backend. Default `auto` prefers Metal on macOS or D3D11 compute on Windows and reports CPU fallback. D3D12 presents the Windows desktop. The GPU blends all visible layers in one integer pass. Explicit `gpu` requires hardware. AVC decoding and encoding run on CPU.
- VP9 input requires a trusted FFmpeg 7 shared build. Set `VBUILDER_FFMPEG_DIR` to its absolute library directory containing avutil 59, avcodec 61, avformat 61 and their dependencies. Use versioned dylibs on macOS or DLLs on Windows. After wang-av rejects a VP9 WebM, the reader sends only the byte snapshot to the Matroska demuxer. It accepts one constant-size, even-dimension 8-bit I420 video stream. wang-av converts limited-range BT.601 to RGBA. Audio, transparency, HDR and color metadata are outside this profile. System MP4 and VP9 share a 64 Mi pixel decode budget. VP9 is input only.
- Up to eight MP4, WebM, WAV, M4A or FLAC sources totalling 64 MiB, 4096 per side, 2,097,152 pixels per source frame, 15 simultaneous layers under 8,388,608 input pixels. Up to 8192 base frames, 64 Mi output pixels, 512 Mi pixels of seek/decode work and 8 MiB per new movie. Use matching frame rates.
- Choose the container with the output extension. The shared [wang-av](https://github.com/neko233-com/wang-av/tree/v0.15.0) adapter supports RGB24 AVI, ARGB32 MOV and intra VP8 WebM. WebM requires width and height divisible by 16. It uses BT.601 limited range, quantizer 12, up to 4 MiB per keyframe and millisecond timestamps rounded from the absolute frame clock. `film decode` and `film composite` read this finite Wang WebM layout, including matching OpenSpine exports. Compositing validates each block time against the edit rate. Stream-copy editing still requires MP4.

### Sound strips

Add a source such as `{"id":"fx","path":"steps.wav"}` and a strip such as
`{"id":"foot","source":"fx","in":0,"out":8,"repeat":2,"audio":{"start":4,"gain":80,"pan":-25,"fade_in":1,"fade_out":2}}`.
The video timeline must cover all 16 frames starting at frame 4. WAV, M4A and FLAC sources require an audio layer. Audio and overlay layers are mutually exclusive. Use `{"op":"audio","id":"foot","layer":{"start":2}}` to replace the layer. Split only unrepeated audio without fades. The second half retains its original output time.

- Set the start in output frames. The gain range is 0–400 percent (default 100). Pan attenuates the opposite channel linearly from centre (0) to full left (−100) or right (+100). Fades span the whole strip including repeats. The mixer rounds absolute times independently, trimming or holding one final sample at repeat boundaries when necessary.
- Studio shows two rows of audio clips, a stereo peak display and the video playhead. Select a clip or cycle with **Next**, then use **At head**, gain, **Pan**, **Fade** or **Mute**. **Play** monitors the same 48 kHz stereo mix as export, using AVAudioPlayer on macOS or waveOut on Windows. The device sample position drives video where available. An unavailable device leaves the picture running with a warning. No device is opened by CLI renders or when there are no active audio strips. **Copy JSON** preserves the edit for CLI rendering.
- To play an MP4 picture and its audio together use two strips such as `[{"id":"take","source":"camera","out":24},{"id":"dialog","source":"camera","out":24,"audio":{"start":0}}]`. VBuilder reads its own PCM exports directly. For other MP4 or M4A inputs, use one continuous mono or stereo audio track decodable by AVFoundation or Media Foundation, such as AAC-LC. Audio time starts at the first decoded sample. Set the strip offset explicitly for tracks with a delayed start. Preview again if the decoded mix changes. The revision includes the mixed WAV digest.
- Both audio actions and composite strips use [wang-audio v0.27.0](https://github.com/neko233-com/wang-audio/tree/v0.27.0) for input. Use mono or stereo WAV (8/16/24/32-bit PCM, extensible PCM, finite float32, IMA ADPCM or Microsoft ADPCM) or the supported 16/24-bit FLAC subset. Composite accepts up to 16 active audio strips, 8–192 kHz subject to codec support, up to 8 MiB per WAV or FLAC source and 8,388,608 channel samples total after resampling. Each system track must also fit the remaining sample budget before resampling. The 44.1 kHz to 48 kHz conversion uses the wang-audio bandlimited filter. Other rate changes use linear interpolation. Mix on CPU, clip once at PCM16 conversion and mux 48 kHz stereo into MP4. Other destinations reject active audio. The 8 MiB movie cap includes both tracks.
- Preview reports `audio_strips`, `audio_samples` (stereo sample frames) and `wav_sha256` for the entire mix. Compare the latter with `film audio` after export.

## Non-destructive strip editing

`film sequence` reads a **.sequence.json** sheet and existing silent VBuilder MP4 files, not a film render recipe. No preview or re-encoding is required for byte-range copies. Use a new output. For example, place the following beside an existing 24 fps movie of at least 72 frames with an IDR at frame 48.

```json
{
  "schema":"vbuilder.sequence/1","fps":24,
  "sources":[{"id":"shot","path":"take.mp4"}],
  "strips":[{"id":"whole","source":"shot","in":0,"out":72}],
  "edits":[
    {"op":"split","id":"whole","at":48,"new_id":"tail"},
    {"op":"move","id":"tail","index":0},
    {"op":"trim","id":"whole","out":24},
    {"op":"repeat","id":"tail","count":2}
  ]
}
```

```powershell
$plan = & $cli film sequence cut.sequence.json --frame 24 --json | ConvertFrom-Json
if ($plan.ok) { & $cli film splice cut.sequence.json --expect-source $plan.revision_sha256 -o new.mp4 --json }
```

- Source ids and strip ids are unique within their respective lists. Each source takes a relative MP4 path (no traversal) and optional `expect_sha256`. Use matching constant fps (integer or rational pair), dimensions and AVC sample descriptions. Only silent single-track AVC without frame reordering, not a general external video importer.
- Strips concatenate in order. Ranges are zero-based source frames **[in,out)**, defaulting to the whole source. In points must be IDR sync frames; invalid starts report the preceding sync without silently rounding. Optional `repeat` 1..128 and `muted` boolean. A muted strip contributes no frames.
- Optional `edits` run in order. Use `trim` with in and/or out, `split` with an interior source frame at and new_id on a non-repeated strip, `duplicate` with new_id, `move` to a zero-based final index, `mute` with muted, `repeat` with count, or `delete`. Each targets id. `{"op":"undo"}` and `{"op":"redo"}` have no id. New edits after undo clear redo. Sources and the input sheet never change.
- The read-only CLI/MCP action `sequence` reports resolved strips with inclusive first/last output frames and optional sample (strip, source, source_frame, iteration). Its revision covers the sheet and all source digests. CLI-only `splice` rechecks pinned input bytes, remaps sync and sample tables, verifies the staged movie and never overwrites a file. No frame decoding, transitions, or sound.
- Use **Open** with a `.sequence.json` path or choose **VSE** in Render to load the desktop Sequence Editor: it draws the frame ruler, sequential lane, muted lane and a seekable playhead; click strips to select, drag either edge handle to trim, and use Split/Mute/Repeat/Copy/Delete/Move buttons with 64-step undo/redo and Copy JSON (`vbuilder.sequence/1` with resolved strips and empty edits). **Play** uses the rational timeline clock and stops at the end. Seeking pauses playback. The preview reuses the composite renderer and displays its device. In-memory edits keep the original movie snapshots until **Reload** or reopening the panel. Pause, seek, a strip edit or closing the panel stops speaker output. Loading just JSON without a file path keeps the editing controls available without opening media. Use `film splice` for lossless cuts or `film composite` for overlays.
- Up to 1 MiB per sheet, 64 sources, 512 strips, 128 edits, 5M total input frames and 5M output frames, 20M cumulative index scans and 64 GiB cumulative input rechecks.

## Audio and frame decode modules

- `WavAudio.wang` provides deterministic PCM WAV editing and mixing without external codecs: `load_wav`/`save_wav` (8/16/24/32-bit mono/stereo PCM input, 16-bit WAV output), `trim`, `gain`, `fade`, `resample`, `adapt_channels`, `mix` (offset, gain, optional looping), `concat`, `reverse`, `normalize`, `peak`/`rms` and `report` (`vbuilder.wav-audio/1`). File helpers `load_wav_file`/`save_wav_file` use explicit `.wav` paths. Use `film mux` to attach the edited WAV or a supported FLAC file to a short portable AVC MP4.
- `VideoFrames.wang` decodes bounded animated `GIF87a/89a` (global/local palettes, transparency, disposal, interlace, LZW) and uncompressed `BI_RGB` 24/32-bit AVI (`decode_gif`, `decode_avi`, file variants) into RGBA `Video` frames with rational `num/den` rate and per-frame delays. Limits: 2048 px GIF / 4096 px AVI, 4096/8192 frames, 64M pixels and 256 MiB decoded output. For portable H.264 input use `AvcPicture.wang` via `film decode`.

## Animated ink

Inspect [an editable drawing](../examples/ink.film.json) without generating media: `vbuilder-cli film ink examples/ink.film.json --frame 12 --json`. MCP `film` accepts `{"action":"ink","path":"examples/ink.film.json","frame":12}`. The result lists contributing shots in order, local frame, combined fade/dissolve gain, optional paper RGB and visible strokes with effective style, length and sampled [x,y,pressure] points. `film check` lists ink_layers and ink_strokes. Normal film output composites strokes above particles, before shot fades, dissolves and resolution reduction.

- Add `ink` to a 3D shot, or set `paper:[r,g,b]`, `actors:[]` and nonempty ink for 2D-only shots (no camera or particles). A paper-only film uses `assets:[]`. Pixel coordinates start at the top left, +Y down, independent of supersampling.
- Studio's Render workspace **Grease Pencil** button opens the live ink canvas over the same `vbuilder.grease/1` layer format (pen/erase, Core Graphics and Windows Pointer pressure with manual levels for a mouse, frame stepping, clear, layer API, undo/redo, Copy JSON); `ink_film_json()` drops directly into a Film shot `ink` array. `model.ink` samples a frame into an editable 3D double-sided ribbon mesh at `origin` with `right`/`up` axes and pixel `scale` (see [model tools](model-tools.md)); it is scene geometry, not a screen-space overlay.
- Layers draw in listed order. Each needs a unique `id` and `strokes`. Optional `visible` (true), `blend` (alpha/add/multiply), `curve` (linear/smooth/hold), scalar or keyed `x`, `y` offsets and `opacity` multiplier. Overlapping strokes composite independently.
- Empty layers are valid. **Blank frame** appends a frame without extending existing strokes. **Onion skin** shows the previous drawing. Erasing hits the visible interpolated stroke on the active layer, including between recorded points. **Clear** hides visible strokes on that layer for the current frame. For a stroke spanning several frames, `gaps` stores up to 4,096 unique hidden frame indices inside its range. These omissions also apply to Film and relief sampling.
- Strokes need a layer-unique id and **either** static `points` or ascending `keys:[{"frame":0,"points":[...]}]`. Points are [x,y] or [x,y,pressure] with pressure 0..1 (default 1) multiplying line width. Supply 2..4096 points, no consecutive repeats; for `closed:true` supply at least three without repeating the start. Matching uses normalized arc length, so point counts can change. Endpoints hold outside the keyed range; `start` and `end` restrict visibility inclusively.
- Stroke `curve` defaults to linear, independent of the layer. `color` (RGB 0..255, white), `width` (0.1..512 px, default 3), `opacity` and `reveal` (0..1, default 1) accept constants or shot-local tracks. Reveal clips the interpolated line by length. Up to 32 layers, 512 strokes per layer, 1024 drawings per stroke, 2048 strokes and 65536 keyed points including closures per shot. Raster budget: 67,108,864 segment and stroke bounding-box pixels per sampled shot.

## Particle FX

[Beacon ignition](../examples/beacon/beacon.film.json) pairs a UV-mapped mechanical prop with a local halo, continuous ions and a world-space spark burst. These are authored CPU effects, not Blender particle import, GPU simulation, mesh collision, lighting or an engine-native asset.

```powershell
$cli='./build/bin/vbuilder-cli.exe'
$sheet='examples/beacon/beacon.film.json'
$check=& $cli film check $sheet --json | ConvertFrom-Json
if (!$check.ok) { throw $check.message }
$rev=$check.revision_sha256
& $cli film particles $sheet --frame 8 --expect-source $rev --json
& $cli film audit $sheet --step 1 --max-outside 0 --max-particles 144 --max-particle-pixels 200000 --expect-source $rev --json
if ($LASTEXITCODE) { throw 'Inspect issues' }
& $cli film frame $sheet --frame 0 --expect-source $rev -o build/first.png --json
# STOP: independently review this exact frame. Only after acceptance:
& $cli film particle-cache $sheet --expect-source $rev --preview build/first.png -o build/beacon.particles.jsonl --json
```

Each shot optionally has up to 32 `particles` emitters. Unknown fields, duplicate IDs and invalid ranges fail check. There are no new pipe operators.

| Field | Contract |
|---|---|
| `id`, `seed` | Unique safe ID per shot (1–48 ASCII letters, digits, underscore or dash), integer seed 0..2147483647 (default 1). Identity is (shot, emitter, ordinal); choose different seeds to decorrelate emitters. |
| `start`, `end`, `life` | Inclusive local emission window (default whole shot); required life 1..3600 output frames. Alive on [birth,birth+life), clipped at cut. |
| `burst`, `rate` | Integer initial burst 0..2048, stream 0..4096/s; at least one positive. Burst IDs first. Stream k starts at start + floor(k × fps_num / (fps_den × rate)), k from 0. Seek/reel order independent. |
| `actor`, `bone` | Optional local simulation attached to current actor or its bone. Actor must cover first birth through the last actual live frame. Without actor: world Z-up metres. Positions follow the anchor including scale; billboard radii stay in world metres. |
| `position`, `curve`, `disk` | XYZ constant or track sampled **at birth**; linear/smooth/hold as for actors. Uniform local XY disk radius (0..1000 m). |
| `velocity`, `jitter`, `gravity` | XYZ m/s, radial speed variation 0..1000 m/s, XYZ m/s²; components ±1000. Defaults zero. Analytic p + vt + ½at², in the selected space. |
| `floor_z`, `bounce` | Optional plane in simulation space, one analytic rebound of the centre then slide. Restitution 0..1 (default 0), nonpositive Z acceleration, all birth positions on/above plane. No mesh collision. |
| `radius`, `end_radius`, `color`, `end_color`, `alpha`, `end_alpha` | Radius (0,100] m → [0,100] (default .01 → 0); display RGB triples 0..255 (white → same); opacity 0..1 (1 → 0). Linear interpolation at age/life. |
| `blend` | `add` (default) or `alpha`. Soft discs, far to near, stable ties, opaque mesh depth test without depth writes; before supersample resolve, fades and dissolve. No HDR or premultiplied linear-light guarantee. |

`check` reports emitters and conservative summed live bound ≤2048 per shot. `particles` returns an output frame (default 0) in authored order, with shot layers and composite weights, world centres, radius, display color, opacity, birth frame, projected centre/radius and depth (larger is closer). `audit` reports sampled peaks and their first frames (-1 for zero); `--max-particles` and `--max-particle-pixels` are inclusive. Dissolves sum both layers. Raster work counts clipped enclosing rectangles at **internal** resolution, including overlap and occluded areas; not GPU time. 16,777,216 pixels per layer is a hard safety limit. Offscreen counts only completely missed rectangles, not mesh vertices. Crossing the near plane fails evaluation. Use step 1 for acceptance.

Cache: CLI-only new `.particles.jsonl`, at most 10,000 frames / 128 MiB, gated by film revision, linked reviews and frame-0 PNG receipt. The first line is a `vbuilder.particles/1` header (film SHA, rational fps, frame count, size, samples, space and color); then one `film particles` result per output frame. Verify file SHA-256, header and row order before use. For glTF placement map metres (x,y,z) → (x,z,-y). The GLB does not embed this file; target playback, exposure, scaling and profiling require separate integration.

## 1. Inspect and prepare

The [mechanical example](agent.md#a-complete-pass-mechanical-test-no-artwork)
produces `Swing.vproject`. A project can be used directly, or `init` creates an
editable, revision-pinned sheet beside it. Existing outputs are never replaced.

```powershell
$cli="./build/bin/vbuilder-cli.exe"
& $cli film spec --json
& $cli film init Swing.vproject -o Cut.film.json --json
```

The direct path uses 1280×720, the source's fps and duration, or 120 frames at
24 fps for a static scene. A one-second take at 24 fps has 25 editable sample
points (including its endpoint) but **24 output pictures**. To display the
endpoint, add a hold frame or reverse the take in a subsequent shot.

Example hand-authored `Cut.film.json` (replace the generated sheet in an editor
or use a different name). For production, retain the `expect_source` values
created by `init` or supply the result of `agent inspect` per asset.

```json
{
  "schema":"vbuilder.film/1",
  "name":"Hinge test",
  "size":[1280,720], "fps":[24000,1001],
  "samples":1, "bitrate_kbps":6000, "reel_frames":18,
  "assets":[{"id":"assembly","source":"Swing.vproject"}],
  "shots":[
    {
      "id":"move","frames":36,
      "actors":[{"id":"main","asset":"assembly","play":"pingpong"}],
      "camera":{"curve":"smooth","yaw":[[0,26],[35,-18]],"pitch":18}
    },
    {
      "id":"return","frames":30,"dissolve":6,"fade_out":5,
      "actors":[{"id":"main","asset":"assembly","speed":-0.8}],
      "camera":{"yaw":-42,"pitch":[[0,10],[29,48]],"distance":0}
    }
  ],
  "markers":[{"frame":0,"name":"in"},{"frame":30,"name":"reverse"},{"frame":59,"name":"out"}]
}
```

## 2. Check numerically, then inspect one frame

```powershell
$sheet="Cut.film.json"
$check=& $cli film check $sheet --json | ConvertFrom-Json
if (!$check.ok) { throw $check.message }
$rev=$check.revision_sha256
& $cli film jobs $sheet --limit 20 --expect-source $rev --json
& $cli film sample $sheet --frame 12 --actor main --bone link --part bar --vertex 5 --json
& $cli film audit $sheet --step 1 --max-outside 0 --json
& $cli film frame $sheet --frame 0 --expect-source $rev -o first.png --json
```

**Stop here.** Compare that PNG to an independent reference for composition,
silhouette, lighting and model direction. If wrong, repair the inputs and use a
new output name. Do not self-sign a linked [art review](art-review.md). The
`first.png.frame.json` receipt records file integrity and film identity, **not**
artistic approval. Never edit a receipt to make it pass.

- `check` reports dimensions, clock, duration, shot boundaries, markers, asset
  revisions, linked review blockers, reel count and approximate storage.
  `revision_sha256` pins the sheet text, renderer version and resolved scene,
  rig, motion channels, references and review data. It differs from the asset
  digest used by `agent`. `--expect-source` pins any film read.
- `sample` returns active shots, gains, dissolve weights, camera, actors, source
  frames, column-major transforms and projected vertex bounds. Add `--actor ID`
  and `--bone NAME` for a world joint transform, or `--part NAME --vertex N` for
  an original vertex. `--shot ID` disambiguates two actors during a dissolve.
  Coordinates are **metres**, Z-up, XYZ degrees; pixels start at top left.
  Projected coordinates do not imply visibility or test occlusion.
- `audit` samples `--start` through `--end` inclusively with `--step N` (also
  tests the endpoint). It evaluates both shots during a dissolve, counts
  projected vertices, near-plane crossings and out-of-frame projections, and
  records up to 64 offending actor/frame rows. Crossing the camera near plane
  fails; intentional framing crops are allowed unless `--max-outside N` is
  given (per actor per sample). One CLI pass can test up to 5 million samples;
  read-only MCP limits a request to 2048 samples. No raster output.
- `film audit --checks checks.json` adds up to 1024 exact landmark tests, even
  if the sampled range does not hit the landmark frame. An entry selects one
  frame, shot, visible actor and **either** a joint head **or** a named part and
  vertex. Supply `world_m` with `tolerance_m`, `pixel` with `tolerance_px`, or
  both. Distances are Euclidean. The response contains measured values and
  residuals, with `E_ASSERT` and a non-zero exit on a violation.

```json
[
  {"frame":0,"shot":"move","actor":"main","bone":"link",
   "world_m":[0.01,0,0],"tolerance_m":0.000001}
]
```

## 3. Render, distribute or resume

Only after frame review and any linked approval:

```powershell
$pinned=@("--expect-source",$rev,"--preview","first.png","--encoder","auto","--json")
& $cli film render $sheet @pinned -o final.mp4
& $cli film verify final.mp4 --against $sheet --json
```

For a distributed or incremental job, use one common cache and **the same
encoder** for every worker. These commands are an alternative to `render`:

```powershell
& $cli film jobs $sheet --offset 0 --limit 64 --encoder portable --json
# Submit each scheduled index separately. Here is one example.
& $cli film reel $sheet --index 0 --encoder portable --cache .vbuilder/reels --expect-source $rev --preview first.png --json
# Only after all reels exist:
& $cli film assemble $sheet --encoder portable --cache .vbuilder/reels --expect-source $rev --preview first.png -o portable.mp4 --json
```

- `render` reuses completed reels and generates missing ones; `assemble` never
  renders. `reel` works on exactly one zero-based job, including checksum
  verification of an existing result. `jobs` paginates by `--offset` and
  `--limit` (1–512). `timeline render Swing.vproject -o new.mp4` is an alias
  for `film render` with the same movie guards; it does not accept a bare take.
- The default cache is `.vbuilder/films` next to the input. Each reel starts
  independently, uses a writer lock and stores an MP4 plus a receipt. Its key
  includes the encoding/render settings, shot-local interval, shot data, source
  revisions and, during a dissolve, the preceding shot. Editing one shot does
  not invalidate unrelated shots. Reorder or retime edits still require a new
  first-frame proof of the whole film. A stale, missing or corrupt receipt
  never authorizes a movie. Select a new cache to recover from corruption.
- The final file is staged, indexed, verified and published without replacing
  an existing destination. Reels are checked on the same open handles used for
  assembly. Keep disk space for **both** encoded reels and assembled output.
  `film verify FILE.mp4 [--against SHEET] [--expect-sha256 HEX]` checks the
  single-track layout, AVC configuration, sample sizes and offsets, sync
  table, decode clock, NAL boundaries and whole-file digest. `--against`
  compares dimensions, count and exact clock, **not** visual identity; pin
  the output digest for byte identity. This is **not** a video decoder.
- MCP `film` exposes `spec/check/jobs/sample/ink/sequence/particles/audit/verify` only. Arguments use
  snake_case names; `checks` is the inline array. No writes or auto-rendering.

## Sheet reference

Fields are case-sensitive; unknown keys are rejected.

| Field | Meaning |
|---|---|
| `name`, `schema` | Non-empty label and `vbuilder.film/1`. IDs use 1–48 ASCII letters, digits, hyphens or underscores. |
| `size`, `samples` | Even width and height, each ≥16. `samples` 1 or 2 renders at 1× or 2× per axis then box filters. Each internal dimension ≤4096. |
| `fps` | Integer or `[numerator,denominator]`, 1–120 fps, numerator ≤120000, denominator ≤1001. No accumulated frame rounding. |
| `bitrate_kbps`, `reel_frames` | System bitrate target 64–200000 (default 8000); 1–3600 pictures per reel (default 120). Jobs also split at shot starts. |
| `assets` | 0–256 unique `{id,source}` entries. Sources relative to the sheet, no absolute paths or traversal. Optional `expect_source` and `allow_open:true` for intentional valid open surfaces. |
| `shots` | 1–10000 unique `{id,frames,actors}` entries. `frames` counts pictures; film total ≤5000000 and ≤100000 reels. Optional `camera`, `dissolve` (overlap with preceding cut), `fade_in` and `fade_out` (black, in frames). No triple overlap. |
| `actors` | 1–128 per 3D shot; empty for paper shots. Each needs `id` and `asset`. Optional `parts` filters named source parts; `start` and `end` are inclusive local frames. At least one actor must be active per frame. |
| `parent`, `bone` | Follow an earlier actor, optionally at a named joint. Local offset/rotation/scale follow that joint's posed head transform. Child visibility cannot exceed the parent's. |
| `source_in`, `source_out`, `speed`, `play` | Source frame interval, within `[0,take.frames]`. Speed −128…128; zero freezes, negative starts from the end. `hold` clamps, `loop` omits the duplicate endpoint, `pingpong` reverses. |
| `position`, `rotation`, `scale` | Actor local XYZ translation in metres, Euler degrees, positive uniform scale. |
| `camera` | `target` XYZ metres, `yaw`/`pitch` degrees, `height` vertical world span, `distance` in metres (zero orthographic), `offset_x`/`offset_y` fractions of frame, `floor` metres, `sky`/`ground` RGB 0…255, `key`/`fill`/`rim` gains, `shadows` boolean. Default fit is computed once from the first sampled pose of the shot. A moving actor never silently changes framing. |
| `curve` | On an actor or camera: `linear`, `smooth` (smoothstep) or `hold`. A scalar/XYZ channel is a constant or sorted rows `[frame,value]` / `[frame,x,y,z]`. Keys are shot-local, pre/post hold. |
| `markers` | Up to 10000 sorted `{frame,name}` cue points on the output clock. Metadata in the sheet/report, not embedded subtitles. |

## Animated camera, timeline bindings and first-frame gate (O03 / VB-180)

- Film shots already carry a keyed camera (`camera` in the sheet reference: `target`, `yaw`,
  `pitch`, `distance`, `height`, `offset_x/y`, `sky/ground`, `floor`, lights and `shadows`;
  `curve` linear/smooth/hold with constant, scalar or XYZ rows). A dolly or pan is authored as
  sorted shot-local rows, e.g. `"distance":[[0,0.12],[11,0.07],[23,0.12]]` and
  `"yaw":[[0,-25],[23,25]]`; `FilmTrack.Camera.sample(f,center,span,bottom)` evaluates the same
  lens used by `FilmFrame` and `FilmPose`. Cuts remain separate shots with `dissolve`.
- Project take timelines (`vbuilder.timeline/1`) can carry `kind:"camera"` objects with keyed
  `transform` tracks, `follow` actor/bone bindings and non-overlapping `start..end` windows for
  camera cuts, evaluated per frame by `MultiTake.camera_at(frame)` and included in
  `MultiTake.preview(frame)` (see [timeline.md](timeline.md)). A camera object can follow an
  actor's head/hand socket while its keyed transform adds local dolly/offset motion; a manual
  `select_camera(id)` pins a camera against the automatic cut. These take cameras and Film's
  per-shot `camera` track are separate authoring surfaces: Timeline provides the take-level
  evaluation/preview API; Film renders its own shot camera and does not implicitly import a
  timeline camera object.
- **First-frame confirmation gate**: `vbuilder.film.frame.write(f, 0, first.png)` writes the
  frame plus `first.png.frame.json` (film revision, PNG SHA-256, frame, size);
  `FilmFrame.preview_ok(f, first.png)` accepts that receipt only for the unchanged film revision
  and PNG bytes. Any sheet edit, stale receipt or changed PNG blocks batch render/reel/assemble
  (`--preview`) and the revision gate in `FilmFrame`/`FilmQueue`. The gate is a mechanical
  first-frame integrity receipt, **not** artistic approval; an [art review](art-review.md) remains
  an independent sign-off.
- `tests/timeline_multiobject_retarget.test.wang` covers a short animated-camera film (smooth
  distance/yaw keys sampled at frames 0/11/23, target/size/revision stable), writes the frame-0
  PNG + receipt gate artifact under `build/test-out/`, confirms that the same revision passes
  `preview_ok` while a changed revision fails, and covers the same-frame camera cut, marker event
  and two-actor prop handoff in the timeline take.

## Encoders, verification and limits

`auto` chooses the Windows system encoder on Windows, or the Wang portable
encoder on macOS. The Windows route uses Media Foundation; if unavailable or
the size is unsupported, explicitly choose `portable`. The portable writer uses
uncompressed changed 4:2:0 blocks and skipped unchanged blocks, **not** full
motion compensation. Do not assume it meets the bitrate target or that large
files play on low-bitrate hardware. Both paths produce silent H.264 MP4. No
audio mixer, path tracer, compositor, arbitrary MP4 importer or third-party
codec runtime is implied. The studio preview is not a claim of game-engine
pixel identity.

The Windows x64 mechanical soak produced a 160×90, 24 fps, 90-minute file:
129600 independently decoded frames, 144 reels, 11 reused after interruption.
Assembly-only replay matched the full file SHA-256. This tests duration and
continuity, not production-quality artwork, real-time 4K throughput or macOS.
For local regression run `wang test tests/film.test.wang --native` and
`wang test tests/movie.test.wang --native`.

Implementation references: [Microsoft sink writer](https://learn.microsoft.com/en-us/windows/win32/medfound/tutorial--using-the-sink-writer-to-encode-video),
[H.264 encoder](https://learn.microsoft.com/en-us/windows/win32/medfound/h-264-video-encoder),
[Windows ABI headers](https://github.com/microsoft/win32metadata/tree/main/generation/WinSDK/RecompiledIdlHeaders/um),
[MP4 registration](https://mp4ra.org/registered-types/boxes),
[Apple sample tables](https://developer.apple.com/documentation/quicktime-file-format/sample_table_atom),
[ITU-T H.264](https://www.itu.int/rec/T-REC-H.264/),
[Windows streaming hash](https://learn.microsoft.com/en-us/windows/win32/api/bcrypt/nf-bcrypt-bcryptcreatehash),
[Apple streaming hash](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man3/CC_SHA256.3cc.html).
