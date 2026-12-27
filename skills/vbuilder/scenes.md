# vbuilder-pipe Scene Recipes

Practical part recipes in vbuilder-pipe. Every snippet is self-contained: `units("mm")`,
`part` names, `|>` stages, and `check` rules. Run verification from the repo root.

Conventions:

- Single-part scripts: `vbuilder-cli verify <file>.vbuilder --json`.
- Multi-part assemblies: add `--scene` so every `part` is selected.
- Cutters extend beyond both faces of the body so holes break cleanly.
- Placement kwargs `rot` / `z0` / `at` belong to primitives; on pipe stages use
  `translate(dx=..., dy=..., dz=...)` and `rotate(...)`.

## 1. Base bracket with mounting holes

```vbuilder
units("mm")

let w = 60
let d = 40
let t = 8
let hole_r = 4

part "base" = box(width=w, depth=d, height=t)
    |> translate(dy=-d/2)
    |> cut(
        cylinder(radius=hole_r, height=t+10, segments=24) |> translate(dx=-18, dz=-5),
        cylinder(radius=hole_r, height=t+10, segments=24) |> translate(dx=18, dz=-5))
    |> material("steel")

check watertight
check min_volume=5000
check max_tris=3000
```

```powershell
vbuilder-cli verify examples/bracket.vbuilder --json
vbuilder-cli eval examples/bracket.vbuilder --render build/bracket.png --view iso
```

**Fail → fix:** `W_CUT_MISS` means a hole cylinder does not overlap the plate; move it with
`translate(dx=..., dz=...)` and make its height larger than the plate thickness.

## 2. Flange with four bolt holes

```vbuilder
units("mm")

part "flange" = pipe(outer_radius=30, inner_radius=14, height=10, segments=48)
    |> cut(
        cylinder(radius=3.5, height=14, segments=24) |> place_z0(-2) |> translate(dx=22),
        cylinder(radius=3.5, height=14, segments=24) |> place_z0(-2) |> translate(dy=22),
        cylinder(radius=3.5, height=14, segments=24) |> place_z0(-2) |> translate(dx=-22),
        cylinder(radius=3.5, height=14, segments=24) |> place_z0(-2) |> translate(dy=-22))
    |> material("aluminum")

check watertight
check min_volume=15000
check max_tris=6000
```

```powershell
vbuilder-cli verify examples/flange.vbuilder --json
vbuilder-cli eval examples/flange.vbuilder --render build/flange.png --view quad
```

**Fail → fix:** If the bore wall is split, check the pipe `inner_radius` < `outer_radius` and
that bolt holes stay inside the annulus (hole center radius + hole radius < outer radius).

## 3. Hex nut

```vbuilder
units("mm")

part "nut" = polygon(sides=6, radius=12, height=8)
    |> cut(cylinder(radius=6, height=10, segments=24) |> place_z0(-1))
    |> material("steel")

check watertight
check min_volume=800
check max_tris=2000
```

```powershell
vbuilder-cli verify examples/hex_nut.vbuilder --json
vbuilder-cli eval examples/hex_nut.vbuilder --render build/nut.png --view iso
```

**Fail → fix:** Open threads? vbuilder has no thread feature; model the bore as a plain
cylinder. If the prism is non-watertight, confirm `sides ≥ 3` and `radius > 0`.

## 4. Tube connector with end bosses

```vbuilder
units("mm")

let tube_r = 10
let bore_r = 7
let length = 50

part "connector" = pipe(outer_radius=tube_r, inner_radius=bore_r, height=length, segments=32)
    |> union(
        cylinder(radius=13, height=8, segments=32) |> place_z0(-4),
        cylinder(radius=13, height=8, segments=32) |> place_z0(length-4))
    |> material("brass")

check watertight
check min_volume=8000
```

```powershell
vbuilder-cli verify examples/connector.vbuilder --json
vbuilder-cli eval examples/connector.vbuilder --render build/connector.png --view iso
```

**Fail → fix:** Bosses that only touch the tube coplanarly can leave sliver edges. Overlap the
boss and tube by a small epsilon (move boss `z0` inward ~0.5 mm) and use `union`; keep separate
shells with `join` if they should not fuse.

## 5. Radial bolt circle on a plate

```vbuilder
units("mm")

let plate = box(width=80, depth=80, height=8)
let holes = cylinder(radius=4, height=18, segments=20)
    |> place_z0(-5)
    |> radial(count=6, radius=28)

part "plate" = cut(plate, holes) |> material("steel")

check watertight
check min_volume=30000
```

```powershell
vbuilder-cli verify examples/radial_plate.vbuilder --json
vbuilder-cli eval examples/radial_plate.vbuilder --render build/radial.png --view top
```

**Fail → fix:** `radial` places copies around Z at `+radius` along local X then rotates by
`k*360/count` degrees. Keep hole centers inside the plate; shrink radius or hole radius if
they break the edge.

## 6. Linear slotted rail

```vbuilder
units("mm")

let bar = box(width=120, depth=24, height=10)
let slots = cylinder(radius=5, height=18, segments=20)
    |> place_z0(-4)
    |> array(count=5, dx=28)

part "rail" = cut(bar, slots) |> material("aluminum")

check watertight
check min_volume=15000
check max_tris=4000
```

```powershell
vbuilder-cli verify examples/rail.vbuilder --json
vbuilder-cli eval examples/rail.vbuilder --render build/rail.png --view front
```

**Fail → fix:** `array(count, dx, dy, dz)` places `count` copies from k=0; spacing is `dx`.
Ensure the first and last holes stay inside the bar length.

## 7. Camera stand / mount

```vbuilder
units("mm")

part "base" = box(width=60, depth=60, height=8)
    |> material("rubber")

part "column" = cylinder(radius=8, height=60, segments=32)
    |> translate(dz=8+30)
    |> material("steel")

part "top" = box(width=40, depth=40, height=6)
    |> translate(dz=68+3)
    |> material("aluminum")

check watertight
```

```powershell
vbuilder-cli verify examples/stand.vbuilder --scene --json
vbuilder-cli eval examples/stand.vbuilder --scene --render build/stand.png --view iso
```

**Fail → fix:** Parts are separate shells; export with `--scene`. If a part floats, re-check
its `translate(dz=...)`: the column bottom must sit on the base top (z=8), the top plate on
the column top (z=68).

## 8. Shelf stand assembly

```vbuilder
units("mm")

part "upright" = box(width=12, depth=60, height=120)
    |> material("wood")

part "shelf_low" = box(width=60, depth=56, height=6)
    |> translate(dx=24, dz=20)
    |> material("wood")

part "shelf_high" = box(width=60, depth=56, height=6)
    |> translate(dx=24, dz=80)
    |> material("wood")

part "bracket" = box(width=20, depth=10, height=30)
    |> translate(dx=12, dz=5)
    |> material("steel")

check watertight
```

```powershell
vbuilder-cli verify examples/shelf.vbuilder --scene --json
vbuilder-cli eval examples/shelf.vbuilder --scene --render build/shelf.png --view quad
```

**Fail → fix:** Shelves should meet the upright; overlap by ~1 mm to avoid touching-only
surfaces. Use `join` semantics across parts; do not fuse with `union` unless one solid is
wanted.

## 9. Mirrored asymmetric bracket

```vbuilder
units("mm")

# Arm x spans 4..24; mirror across x spans -24..-4: an 8 mm air gap keeps the two shells
# disjoint. Touching coplanar faces would create non-manifold edges under `join`.
let arm = box(width=20, depth=50, height=10)
    |> translate(dx=14)

part "pair" = join(arm, mirror(arm, axis="x"))
    |> material("rubber")

check watertight
check min_volume=1500
```

```powershell
vbuilder-cli verify examples/mirrored_pair.vbuilder --json
vbuilder-cli eval examples/mirrored_pair.vbuilder --render build/pair.png --view top
```

**Fail → fix:** `mirror(axis="x")` returns only the mirrored copy; use `join` to keep original
and mirror as separate shells. Keep mirrored copies disjoint (an air gap) so `join` does not
stitch touching coplanar faces into non-manifold edges. `mirror_both` uses CSG union — prefer
the `mirror` + `join` pattern when copies should remain separate shells.

## 10. Extruded L profile

```vbuilder
units("mm")

let profile = [(0, 0), (40, 0), (40, 10), (10, 10), (10, 40), (0, 40)]

part "profile" = extrude(points=profile, height=12)
    |> material("steel")

check watertight
check min_volume=3000
check bbox_max=(40, 40, 12)
```

```powershell
vbuilder-cli verify examples/extruded_profile.vbuilder --json
vbuilder-cli eval examples/extruded_profile.vbuilder --render build/profile.png --view front
```

**Fail → fix:** `extrude` spans local Z 0..height; the 2D polygon may be CCW or CW.
Self-intersecting outlines error in strict mode (`E_VALUE`); simplify the concave outline in
`--no-strict` mode to inspect.

## 11. Gear + shaft mount (basic profile gear)

```vbuilder
units("mm")

part "gear" = gear(teeth=16, module=2, height=8, bore=4)
    |> material("steel")

part "shaft" = cylinder(radius=4, height=30, segments=24)
    |> translate(dz=8+15)
    |> material("brass")

check watertight
```

```powershell
vbuilder-cli verify examples/gear_mount.vbuilder --scene --json
vbuilder-cli eval examples/gear_mount.vbuilder --scene --render build/gear.png --view iso
```

**Caveat:** `gear` is a basic trapezoidal-tooth profile gear, not an involute-precision
engineering gear. Its watertightness must be verified before use; if the gear body reports
open edges, fall back to a `polygon` boss plus bored cylinder (see `hex_nut`).

## 12. Hollow cup

```vbuilder
units("mm")

let outer_r = 35
let inner_r = 30
let height = 70
let wall = 5

part "cup" = cylinder(radius=outer_r, height=height, segments=40)
    |> place_z0(0)
    |> cut(cylinder(radius=inner_r, height=height+wall, segments=40) |> place_z0(wall))
    |> material("ceramic", color="#e8f0ff")

check watertight
check min_volume=20000
check max_tris=3000
```

```powershell
vbuilder-cli verify examples/mug.vbuilder --json
vbuilder-cli eval examples/mug.vbuilder --render build/mug.png --view iso
```

**Fail → fix:** The inner cutter starts at `z=wall` (bottom thickness) and extends above the
outer top, so it breaks the rim but leaves the base. If the base is cut through, lower the
cutter `z0` or raise its height; if the rim stays closed, ensure the cutter top exceeds the
outer top.
