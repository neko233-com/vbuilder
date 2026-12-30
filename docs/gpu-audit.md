# GPU-first device audit and parity

`vbuilder gpu devices|parity|audit [--tolerance M] [--json]` reports the actual
compute backend (Metal on macOS arm64, D3D11 compute on Windows x64) and verifies
GPU skinning against the CPU fallback on a deterministic bound box fixture.

- `devices` (`vbuilder.gpu-devices/1`) reports adapter count, backend name, whether
  GPU compute is live, CPU fallback availability, and any unavailable reason. A
  fallback is never reported as a GPU pass.
- `parity` (`vbuilder.gpu-parity/1`) executes one skinning frame through
  `GameViewport.Session` with GPU compute enabled, captures the resulting vertex
  positions, then executes the CPU path on the same transport/time and measures
  `max_position_error_m`. `passed` requires the error to be within `--tolerance`
  (default 0.0005 m); invalid tolerances fail explicitly.
- `audit` combines both reports (`vbuilder.gpu-audit/1`).

During simultaneous Motion playback, skinning dispatches reuse a packed copy of rest geometry and weights. Each actor has a separate pose buffer. All posed parts enter the same depth and picking pass. The `scene_actors` list gives actor IDs in draw order and `skinned_vertices` sums GPU work for the frame. Above 300,000 triangles rasterization falls back to CPU. Above 2 million vertices or triangles, or 65,535 submitted parts, Studio displays the selected actor with a warning.

On macOS arm64 with Metal, the eight-vertex fixture measures roughly 4.4e-6 m
GPU/CPU divergence (float32 compute vs float64 reference). The check is deterministic
and does not launch a window; real-window DPI and frame pacing still require desktop
verification on the target platform.
