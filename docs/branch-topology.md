# Branching seam topology

\`src/BranchTopology.wang\` is a standalone pure-Wang helper for sewing open boundary
loops of garment/body shells into a continuous edge-manifold surface along an
explicit branch graph. It depends on \`src/Core.wang\` and \`src/EditJson.wang\`
(for the compact JSON spec parser) and does not modify the input meshes or
\`Core.wang\`.

## Model

A \`Spec\` owns a list of \`Shell\` records and a list of \`Seam\` records:

- Each \`Shell\` has a \`name\`, an explicit \`layer\` tag (for example \`"body"\` or
  \`"coat"\`), and a mesh. Shell meshes must be finite, consistently oriented,
  edge-manifold indexed surfaces. A shell can have one or many open boundary
  loops (a torso with neck/shoulder/hip openings) or no loops (a closed shell).
- A \`Seam\` connects \`(a_shell, a_loop)\` to \`(b_shell, b_loop)\`. A loop may be
  used by at most one seam. Both endpoints must belong to the same layer tag.
  Connecting two different loops of the same shell is allowed (it closes a tube
  into a torus-like surface); connecting a loop to itself is rejected.
- Branching is expressed at the shell level: a shell with several boundary loops
  is a junction, and each loop is sewn to a loop on another shell (or another
  loop of the same shell). A tree of such seams builds one connected surface;
  seam cycles are allowed when they remain consistently oriented.

Construction:

\`\`\`wang
import "Core.wang" as core;
import "BranchTopology.wang" as bt;

let spec = bt.new_spec();
let torso = spec.add_shell("torso", "body", torso_mesh);
let neck = spec.add_shell("neck", "body", neck_mesh);
// ... add more shells ...
let rt = bt.analyze(torso_mesh);
let rn = bt.analyze(neck_mesh);
// pick loop indices from rt.loops / rn.loops (by centroid or inspection)
spec.add_seam(torso, 3, neck, 0, 0, 1); // samples=0, rows=1
let report = bt.stitch(spec);
\`\`\`

By default every input boundary loop must be sewn and every layer must end as
one closed, outward-oriented, connected watertight surface. Set
\`spec.allow_open = true\` to leave some outer loops open (for example a sleeve
cuff or hem); the validator then requires the remaining boundary edge count to
match exactly the unsewn input loops and still rejects boundaries on sewn edges,
non-manifold edges, and inconsistent winding.

## Winding and orientation

\`bt.analyze(mesh)\` extracts each boundary loop in the directed order of the
adjacent face winding (boundary edge \`ids[i] -> ids[i+1]\`). Two loops are
connected with the B loop traversed backwards relative to A, so the bridge strip
uses every A and B boundary edge with opposite orientation to the shell face.
When both shells are outward oriented this produces a consistently oriented
closed surface.

The rotational starting offset on B is chosen automatically by minimizing the
sum of squared distances between arc-length-matched points around the loops.
The direction is fixed by winding; there is no "flip" option. A shell whose
faces are inward oriented will produce a negative signed volume and is rejected
for closed results.

## Zipper bridging and sampling

\`Seam.samples\` (0..1024) is optional uniform arc-length sampling: when greater
than zero, both boundary loops receive vertices at \`k / samples\` of their
perimeter, splitting the adjacent shell triangles. Existing boundary vertices
are never removed. This is how loops with different vertex counts can be
brought to a common regular resolution; with \`samples = 0\` the zipper still
handles unequal vertex counts by merging the two loops' normalized arc-length
breakpoints directly.

\`Seam.rows\` (1..16) is the number of bridge bands between the loops. \`rows = 1\`
creates a direct zipper strip adding \`a_vertices + b_vertices\` triangles and no
new vertices. \`rows > 1\` inserts intermediate vertex rows interpolated linearly
between the two loops at the union of their arc-length parameters.

A seam report records original and sampled loop counts, chosen alignment,
added sample/bridge vertices, added triangles, and both perimeters. The result
report aggregates layers, components, boundary/non-manifold/inconsistent edge
counts, signed volume, watertight/outward flags, and added counts.

## Layers and validation

Shells sharing a \`layer\` string are combined into one output \`LayerSurface\`
(\`layer\`, \`mesh\`, \`report\`). Seams never cross layer tags, so separate
garment layers stay separate surfaces with explicit tags. The output is
validated per layer:

1. finite, non-degenerate faces;
2. zero non-manifold edges and zero inconsistent-winding edges;
3. one connected component per layer;
4. for closed results: zero boundary edges and \`signed_volume > 0\`;
5. for \`allow_open\`: remaining boundary edge count equals the sum of unsewn
   input loop edges (sewn edges must be boundary-free).

Invalid seam graphs (unknown shell/loop, duplicate loop use, self-seam,
cross-layer seam, unsewn loop without \`allow_open\`, bad option ranges) fail
before geometry changes, returning \`ok = false\` with an error message and no
layers. Validation failures after assembly return \`ok = false\` with layers and
partial counts available for inspection.

\`bt.analyze(mesh)\` is also public on its own: it reports edges, boundary and
non-manifold counts, inconsistent edges, components, Euler characteristic,
signed volume, and ordered boundary loops with centroids/lengths.

## Honest limits

- **No self-intersection / collision check.** Bridging uses topology and
  arc-length matching only. Widely separated, oddly shaped, or interpenetrating
  loops can produce folded or self-intersecting bridge triangles; the surface is
  still topologically closed and consistently oriented.
- **One loop pair per seam.** A single boundary loop cannot fan out into
  multiple loops inside the bridge; branching must be represented by shells with
  multiple boundary loops and a seam graph. There is no automatic splitting of a
  loop into several child loops.
- **No automatic twist/topology solver.** Only the best rotational alignment is
  searched. Direction is determined by the input shell winding; shells must be
  consistently outward oriented for valid closed output. Seam cycles are not
  checked for global non-self-intersection or intended genus.
- **Edge-manifold checks only.** Non-manifold edges, boundary branching, and
  inconsistent edges are rejected. A closed non-manifold "bowtie" vertex where
  two sheets touch at a single vertex without sharing an edge is not detected by
  the edge-based analyzer.
- **Input shells must be indexed manifolds with simple closed boundary loops.**
  Unwelded coincident boundary vertices are not merged; loops with zero-length
  edges or fewer than three vertices are rejected, and input loops are capped
  at 256 vertices.
- **One connected component per layer.** Separate disconnected pieces cannot
  share a layer tag; give them distinct layer tags or sew them together.
- **Material and UV limits.** Combining shells in a layer keeps the first
  shell's material only (per-shell materials are not preserved). UVs are kept
  only when every shell in the layer has a UV layer; generated bridge/sample UVs
  use arc-length along the seam and the bridge row fraction, not the original
  atlas islands. Mixed UV presence within a layer drops UVs for that layer.
- **No persistent document integration.** This module is a standalone helper
  (API + tests); the only CLI integration is the file-driven
  \`geometry branch SPEC.json\` command over compact ring/tube specs. It is not
  wired into \`Sync\` or the scene document, and meshes are not loaded from
  external mesh files by the JSON parser.

## CLI usage (`geometry branch`)

\`\`\`powershell
vbuilder-cli geometry branch build/seams.json [--json]
\`\`\`

The \`.json\` file is parsed by \`BranchTopology.parse_spec\` (schema
\`vbuilder.branch-spec/1\`, optional) and passed to \`stitch\`:

```json
{
  "schema": "vbuilder.branch-spec/1",
  "allow_open": false,
  "shells": [
    {
      "name": "lower", "layer": "body",
      "rings": [
        {"cx": 0, "cy": 0, "z": 0, "rx": 0.5, "ry": 0.5, "n": 6},
        {"cx": 0, "cy": 0, "z": 1, "rx": 0.5, "ry": 0.5, "n": 6}
      ],
      "cap_start": true, "cap_end": false
    },
    {
      "name": "upper", "layer": "body",
      "rings": [
        {"cx": 0, "cy": 0, "z": 2, "rx": 0.5, "ry": 0.5, "n": 6},
        {"cx": 0, "cy": 0, "z": 3, "rx": 0.5, "ry": 0.5, "n": 6}
      ],
      "cap_start": false, "cap_end": true
    }
  ],
  "seams": [
    {"a_shell": "lower", "a_loop": 0, "b_shell": "upper", "b_loop": 0, "samples": 0, "rows": 1}
  ]
}
```

- \`shells\`: 1–64 entries with unique nonempty \`name\`, nonempty \`layer\`, and
  2–64 \`rings\` of equal \`n\` (3–256). Ring fields: optional \`cx\`, \`cy\`, \`z\`
  (default 0), positive \`rx\`/\`ry\`, integer \`n\`; each ring is created with
  \`make_ring\` and rings are lofted with \`loft\`. \`cap_start\` / \`cap_end\` are
  optional booleans (default false); open ends become boundary loops.
- \`seams\` (optional, max 256): shell names, zero-based loop indices in
  \`analyze(mesh).loops\` order, optional \`samples\` (0–1024, default 0) and
  \`rows\` (1–16, default 1).
- Parse/spec errors return \`ok:false, code:"E_INPUT"\`; stitch/manifold
  failures return \`ok:false, code:"E_GEOMETRY"\` with partial report and
  \`error\`/\`message\`. Success returns the shell/layer/loop/seam counts, added
  counts, aggregate vertices/triangles/components/edge counts, \`watertight\`,
  \`outward\`, volumes, \`layers[]\` and \`seams[]\` under
  \`vbuilder.geometry/1\`.

## Verification

\`\`\`powershell
& .\build\wang-toolchain\release\wang.exe check src\BranchTopology.wang
& .\build\wang-toolchain\release\wang.exe test tests\branch_topology.test.wang --native
\`\`\`
