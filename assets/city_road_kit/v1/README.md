# city_road_kit: Nova Reach road / street kit (Phase 1)
Original design. Units metres, +Y up, glTF separate (`.gltf` + `.bin`, `textures/` next to them). Local axes below: **u = across the road (glTF +X), v = along it (glTF +Z)**.
Sources: `docs/raid_city/03_vehicles.md` section 3.5 (road widths), `06_assets.md` (road kit), `city_asset_plan.md`. Human scale reference = the 1.75 m adult (Dan not used). Sedan-width proxy block = 1.9 m wide.

## Node convention (every file)
`<id>_LOD0`, `<id>_LOD1` (hand-made, no generate_lods), `<id>_col` (hidden via KHR_node_visibility; Godot turns it into a hidden mesh + StaticBody3D trimesh), empties `snap_*` (+Z = OUT of the piece, on the ground, y = 0) and, on the tree-pit piece, `mk_tree_base` (+Z = up).

## Modules and origins
* **Runs (8 m):** origin on the road centreline at the run START, run goes along +Z to z = 8. Asphalt surface y = 0 (flat, no crown), kerb / walk tops y = +0.15.
  * residential `city_road_res_8m`: lanes 2 x 3.25 (u = -3.25..3.25), kerb 0.25 + walk 1.75 each side, half-width 5.25 (10.5 m). Lane centres u = +-1.625. Dashed white centre line.
  * arterial `city_road_art_8m`: carriageways u = 1.0..8.0 and -8.0..-1.0 (2 x 3.5 m lanes each, centres +-2.75 and +-6.25), median 2 m wide incl. kerbs (concrete top, 1.5 m), 3 m walks incl. kerb, half-width 11 (22 m). Dashed white lane lines at +-4.5, solid white edge lines.
  * alley `city_road_alley_8m`: 3.5 m asphalt, central concrete V-valley (0.5 m, 4 cm deep, one drain inlet), 0.25 m flush concrete edge strips = 4 m. Manhole and one patch.
  * `_b` variants: same outline, other inlet positions + asphalt patch + manhole (use to break repetition). `_crosswalk_8m`: zebra mid-run.
  * Details (LOD0): 1 m kerb stones with 8 mm joints and rounded top, 0.3 m concrete gutter, 0.9 m drain inlet (recess + alpha-tested grate) per outer kerb, 1 m paver slabs with 4 mm chamfers, building-side wall of the walk.
  * snaps: `snap_start` (0,0,0) out -Z; `snap_end` (0,0,8) out +Z; `snap_left` (+half,0,4) out +X; `snap_right` (-half,0,4) out -X.
* **Junctions:** origin at the centre. res 10.5 x 10.5, art 22 x 22. Corner kerb radius = walk width (res 2 m, art 3 m) with 0.3 m gutter ring; arterial arms carry median islands with a 1 m nose. `_3way` has the +Z (north) arm missing: straight kerb + walk across that side. Crosswalk zebras on each arm. snaps `snap_east/north/west/south` at the edge centres, out along the arm.
  * **Snapping rule:** put a run's origin on the junction snap and rotate the run about Y by atan2(out.x, out.z) of that snap (E +90, N 0, W -90, S 180 degrees). Run end -> next run start: translate by 8 m along its +Z.
* **Kerb / sidewalk pieces:** origin on the kerb's road-side face at the start, kerb body toward +X, road toward -X. `city_kerb_8m` = kerb + gutter; `city_sidewalk_2m_8m` (walk to x = 2.0) and `_3m_` (x = 3.0) add paving and an outer wall; `_treepit_` has a 1 x 1 m, 12 cm deep pit at x 1..2, z 3..4 with `mk_tree_base`. snaps `snap_start`, `snap_end`, `snap_back` (+X side).

## Materials (4, all KHR-clean, single-sided, no emissive)
`CT_Asphalt` (tile 8 m), `CT_Concrete` (2 m), `CT_Pavers` (4 m, 0.5 m flags), `CT_RoadMark` (atlas, **alphaMode MASK 0.5**, markings at +6 mm; drain grates and manholes are regions of the same atlas, layout in `tools/road_layout.json`). ORM packed R=AO G=rough B=metal, OpenGL normals. Shared texture sets are generated at 2048 px; since Nov 19 2026 (VRAM trim) `ct_concrete` (all maps) is stored at 1024 (512 px/m on the 2 m tile) and the `ct_asphalt` ORM + normal and `ct_pavers` ORM at 1024; the other maps and the roadmark atlas (2048 x 1024) are unchanged.

## Numbers
See `BUILD-REPORT.json` (tris, sizes, sha256, materials, markers/snaps, per-asset and folder VRAM, Godot results, winding, rebuild check). Summary: runs 162-1,380 tris LOD0 (44-90 LOD1 for roads), junctions 516-2,611 (94-392 LOD1), kerb/sidewalks 178-420 (12-18 LOD1). VRAM: whole folder **111.8 MB uncompressed with mips / 28.0 MB VRAM-compressed estimate** (7.5 % / 1.9 % of the 1.5 GB Low budget; was 212.5 / 53.1 MB before the Nov 19 trim).

## Collision (`_col`)
Boxes (asphalt slab 0.2 m deep, walk+kerb boxes 0.15 high, median box) = 12-48 tris; junction corner walks are convex prisms (56-124 tris, above the 36-tri guideline). The tree pit is not cut out of the walk collision.

## Checks (all in this folder)
* `check_result.json`: Godot 4.6.3 headless import (editor importer): materials (cull back, RoadMark alpha scissor 0.5, no emission), `_col` -> 1 StaticBody3D + ConcavePolygonShape3D, snaps present. `previews/godot/godot_strict_*.png`: Compatibility renderer, every surface forced to CULL_BACK, LOD0 and LOD1 assemblies.
* `winding.json`: 100 % triangle/normal agreement, no inside-out closed parts. `road_checks.json`: no down-facing faces, 36/36 seam checks (height profile along every joining edge, 3 mm), LOD bounding boxes match, snaps on the bounding box and pointing out.
* `rebuild_check.json`: two clean builds, 40 files byte-identical.

## Previews (`previews/`, JPEG q88, Cycles)
`city_road_res_overview`, `_res_topdown` (+Z toward the bottom of the image), `_res_street_level`, `_res_kerb_closeup`, `_res_corner_closeup`, `_res_b_variant`, `_art_overview`, `_art_median_closeup`, `_art_street_level`, `_res_dusk_wet`, `_art_dusk_wet`, `_lod_compare` (LOD0 left, LOD1 right), `_alley_view`, `_treepit_closeup`, `_piece_sheet`. Adults are the 1.75 m adult; the blue/red blocks are 1.9 x 4.6 m sedan proxies. Neon signs in the dusk shots are preview-only props.

## Rebuild
```
python3 tools/make_textures_road.py <dir>        # optional, regenerates textures deterministically
CT_TEX=$PWD/textures blender -b --factory-startup -P tools/build_city_road_kit.py -- out
python3 tools/check_road.py out road_checks.json
python3 tools/make_report.py . city_road_kit tools/budgets_road.json --godot check_result.json --winding winding.json --rebuild rebuild_check.json
```
(Blender 4.2.9; Godot checks: `tools/godot_check/`, copy the glTFs into its `asset/` folder, `godot --headless --import`, then `IDS=a,b RESULT=out.json godot --headless -s res://check.gd`.)

## Known limits
Flat asphalt (no crown), no dropped-kerb ramps or stop lines, no mixed res/arterial junction, no bridge taper (B2 deck 19 m vs 22 m arterial), asphalt tile repeats at 8 m on big junctions, lane splines not included.

Preview script note: `tools/render_road.py` reuses helpers from the city_atm folder's `tools/render_previews.py` (path set at its top) and the gear tools for the adult body.
