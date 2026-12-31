# Lip-sync timetable import

## Add dialogue cues to Lune's walk

Use a timed phoneme or viseme list from your dialogue workflow. This command reads JSON only. It does not transcribe audio. In Studio, search for `anim.lip-sync` to prepare the same command in the Tools panel.

```powershell
$cli = './build/bin/vbuilder-cli'
& $cli anim lip-sync examples/characters/lune.lipsync.json examples/characters/lune.face-binding.json examples/characters/lune.timeline.json --offset-frames 48 -o build/voice.timeline.json --json
```

The example drives one existing lower-lip target from the `jaw` channel. At 30 fps the first cue lands at 1.6 s and the widest opening lands on frame 57. Use `build/voice.timeline.json` for `--blend-timeline` in the [Blender example](blend.md), with the same Lune binding and shape file. Check the target names against your own rig and test the take in the destination application.

The CLI accepts a single-character body timeline with an integer frame rate matching the cues. It uses only jaw and mouth channels from the face binding. Existing blink and gaze animation stays intact. Existing shape tracks with the same part and name cause an error. The optional offset defaults to zero. Include silent keys at both ends to close the mouth outside the dialogue.

The output path must be new. Limits include 3,600 frames, 128 markers including cues, 1,024 bone tracks and 512 shape tracks. The command validates the merge without loading a skeleton. The timeline compiler checks model-specific targets and ranges when loading or baking.

## Module interface

`src/LipSync.wang` imports a character-independent lip-sync timetable
(`vbuilder.lipsync/1`) and maps viseme or phoneme keyframes into the abstract
mouth controls used by [FaceControllers](face-controllers.md). It also exposes
canonical mouth shape weights and timeline-ready rows, allows the same
controller names to be reused across different characters via per-character
bindings, and synchronizes keyframes/markers with a body timeline.

## Timetable format (`vbuilder.lipsync/1`)

```json
{
  "schema": "vbuilder.lipsync/1",
  "character": "talker",
  "fps": 24,
  "frames": 48,
  "keys": [
    {"frame": 0, "viseme": "sil"},
    {"frame": 8, "phoneme": "M"},
    {"frame": 16, "viseme": "AA", "weight": 0.8},
    {"frame": 32, "phoneme": "O"},
    {"frame": 40, "viseme": "U", "weight": 0.5}
  ]
}
```

- Top-level fields: `schema` (required), optional `character` label, `fps`
  integer 1..120, and either `frames` (1..36000) or `duration` seconds (must be
  a whole number of frames). Supplying both is rejected.
- `keys` is 1..4096 keyframes with strictly increasing integer `frame` in
  `0..frames`. Each key supplies exactly one of `viseme` or `phoneme`
  (case-insensitive) and optional `weight` in 0..1 (default 1).
- Visemes: `sil pp ff th dd kk ch ss nn rr aa e i o u`. Phonemes map through a
  fixed table (`M/B/P -> pp`, `F/V -> ff`, `T/D -> dd`, `K/G -> kk`,
  `CH/SH/J -> ch`, `S/Z -> ss`, `N/L -> nn`, `R -> rr`, vowels to
  `aa/e/i/o/u`, `sil` for silence); an unknown phoneme/viseme is rejected.
- Each key produces all eight FaceControllers channels: non-mouth channels are
  0, while `jaw`, `mouth_wide`, `mouth_pucker`, `mouth_smile` come from the
  viseme table scaled by `weight`.

## Public API

| Function | Purpose |
|---|---|
| `schema()` / `visemes()` / `phonemes()` | Schema id and deterministic catalog rows |
| `parse(doc)` / `import_doc(doc)` / `import_text(text)` | Validate/normalize a timetable; malformed JSON or fields return `{ok:false,error:"..."}` |
| `sample(doc, frame)` | Linearly interpolate all eight channel values at a frame |
| `to_face_keys(doc)` | FaceControllers-compatible `{frame, values}` keys with fps/frames/markers |
| `to_shapes(doc)` | Canonical `part:"mouth"` shape tracks `jaw_open`, `mouth_wide`, `mouth_pucker`, `mouth_smile` |
| `to_timeline(doc, binding)` | Evaluates a per-character FaceControllers binding into `shapes`/bone `tracks`; null/empty binding yields canonical shapes |
| `sync(doc, body, binding, offset)` | Aligns keys by `offset` frames, requires matching body fps and enough body duration, merges body + `lipsync_<viseme>` markers in ascending time order, returns ready-to-merge `shapes`/`tracks`/`markers` |
| `merge_timeline(doc, body, binding, offset)` | Copies a `vbuilder.timeline/1` body, assigns collision-free `ls_N` track IDs and inserts sorted markers. Converts new bone key times from controller frames to seconds. Shape keys stay in frames. |

## Cross-character reuse

Controller names are always the abstract FaceControllers channels
(`jaw`, `mouth_wide`, `mouth_pucker`, `mouth_smile`). A character binding maps
those names to that character's own bones and `(part,name)` shapes, so the
same timetable and `to_timeline`/`sync` calls produce identical channel values
and mapped tracks for different characters. See the binding rules in
[Face Controllers](face-controllers.md).

## Body timeline synchronization

`body` is either a full `vbuilder.timeline/1` document or an object with
`fps` and either `duration` or `frames`. `sync` rejects fps mismatches,
timelines shorter than `offset + timetable frames`, negative offsets, bad
marker rows, out-of-range marker times, and body markers that are not in
ascending time order. Marker times are seconds; lip-sync markers are placed at
`(frame + offset) / fps` and named `lipsync_<viseme>`. Keyframes are shifted
by `offset` and use linear interpolation between timetable keys.

## Example

```json
{"schema":"vbuilder.lipsync/1","fps":24,"frames":48,
 "keys":[{"frame":0,"viseme":"sil"},{"frame":8,"phoneme":"M"},{"frame":16,"viseme":"AA","weight":0.8}]}
```

With a face binding, `to_timeline` returns shape tracks such as
`{"part":"face","name":"jaw_open","curve":"linear","keys":[[0,0],[8,0.05],[16,0.76]]}`
and add-mode bone tracks for the same character; `sync` with a 2 second body
timeline merges `body_step` and lip-sync markers into a sorted marker list.
