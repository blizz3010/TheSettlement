# r1_roadside / p2_cattle_grid_v2 — cattle grid that spans the D2 dirt road

Revision of `p2/r1_cattle_grid` (4.6 m wide). **The P2 original is untouched** (md5 of all 239 files under `..` before/after: `checks/r1_roadside_md5_{before,after}.txt`, identical). Original design, same generator family, materials (`CT_Steel_Galv`, `CT_Concrete`) and textures (byte-identical copies of the P2 galv + concrete maps) as the P2 grid.

## Why: D2 widths (from `../r1_profiles.json`, `road_wild.gd` `D2_WIDTH := 6.0`)
| | width | x range |
|---|---|---|
| D2 packed earth (drivable) | **6.0 m** | ±3.0 (y = 0 at ±3.0) |
| D2 gravel verges | 1 m each side | 3.0 … 3.92 |
| D2 corridor / footprint incl. lips | **8.0 m** | ±4.0 (lip −0.20) |
| D2 rut pairs (centres) | track 1.8 m | ±0.6 and ±2.4 (floors −0.071 / −0.089) |
| old P2 grid | 4.6 m outer, 3.8 m clear (bars) | ±2.3 / ±1.9 |

The old grid (outer ±2.3) ends **inside** the outer ruts (±2.4) and 0.7 m short of the packed-earth edge on each side: vehicles in the outer lane and cattle can pass beside it.

## Pieces (LOD0 / LOD1 tris, size X × Y × Z of LOD0 in m)
| id | LOD0 | LOD1 | LOD1 % | size | what it is |
|---|---|---|---|---|---|
| `r1_cattle_grid_mod_2m` | 1,232 | 552 | 45 % | 2.0 × 0.52 × 4.0 | grid module 2 m wide (x −1…+1) × 4 m run: concrete aprons 0.8 m at each end, pit (floor top −0.42, bottom −0.52), 17 galv tube bars (90 mm, 140 mm pitch, bar top y = 0), 3 cross beams. No side beams: its x edges are joints. Tiles along X to any road width |
| `r1_cattle_grid_wing_l` | 2,372 | 830 | 35 % | 1.05 × 1.65 × 4.0 | left wing: concrete side beam 0.2 m (x −0.2…0, closes the pit side, bars rest in it) + apron extensions, and a short galv wing fence (3 posts: two end posts + middle, 2 rails at 0.50 / 0.98, post top 1.15) on the fence line x = −1.0, with return rails at both ends back to the side beam |
| `r1_cattle_grid_wing_r` | 2,372 | 830 | 35 % | 1.05 × 1.65 × 4.0 | mirror of wing_l (x 0…+1.045) |
| `r1_cattle_grid_6m4` | 8,440 | 3,316 | 39 % | 8.09 × 1.67 × 4.0 | **pre-assembled**: 3 modules (x −3…+3) + wing_l (origin x −3) + wing_r (origin x +3). Grid body (concrete side beams) **6.4 m** (±3.2), bar span 6.0 m, wing-fence lines ±4.0, overall 8.09 m |

Widths: assembled body 6.4 m = 6.0 m packed earth + 0.2 m side beam on each side (0.2 m onto each gravel verge). Wing fences sit at ±4.0 = corridor edge, so cattle cannot walk round the grid on the verges. The name `6m4` = 6.4 m.

Detail: same construction as P2 (18-sided bars at LOD0, 8-sided at LOD1; chamfered concrete on the wings; bolt heads / domes on LOD0). Modules have no chamfer on their x edges (a chamfer at a joint would leave a V-groove).

## Node convention
`<id>_LOD0`, `<id>_LOD1`, `<id>_col` (hidden via KHR_node_visibility; Godot: StaticBody3D + trimesh), empties `snap_*` (+Z = out of the piece, y = 0). glTF +Y up. Run along +Z, z 0…4, origin at the **start** of the run (z = 0) like the P2 grid.

| piece | snaps (position, out) |
|---|---|
| mod_2m | `snap_start` (0,0,0) −Z, `snap_end` (0,0,4) +Z, `snap_mod_left` (−1,0,0) −X, `snap_mod_right` (+1,0,0) +X, `snap_centre` (0,0,2) +Z |
| wing_l / wing_r | `snap_grid` (0,0,0) toward the grid (+X for l, −X for r), `snap_start`, `snap_end` (0,0,4), `snap_fence_end_start` (±1,0,0.35) −Z, `snap_fence_end_end` (±1,0,3.65) +Z (fence end posts, for chaining a fence line) |
| 6m4 | `snap_start`, `snap_end`, `snap_centre` (0,0,2), `snap_wing_left` (−3,0,0), `snap_wing_right` (+3,0,0) |

**Modular assembly for D2:** module centres at x = −2, 0, +2 (each module's `snap_mod_right` meets the next one's `snap_mod_left`); wing_l origin on the left module's `snap_mod_left` (x = −3), wing_r origin on the right module's `snap_mod_right` (x = +3). Other widths: n modules of 2 m + two wings (body = 2n + 0.4 m).
**Grid centre to road centreline:** `snap_centre` (0, 0, 2) is the middle of the 4 m run on x = 0. Put it on the road centreline, or put the origin 2 m before that point along the road.

## Colliders
- mod_2m: one solid deck box x −1…1, y −0.5…0, z 0…4 (drive on top, pit not enterable), same as P2.
- wings: curb box (y −0.5…0) + fence box along the fence line (|x| 0.95…1.05, y −0.3…1.15).
- 6m4: deck box x −3.2…3.2 + two fence boxes at ±4.0.

## Placement in the D2 rut profile (important)
The grid is a flat deck, bar top / apron top at local **y = 0**. The D2 cross profile is not flat: within the packed earth it runs from **+0.052 m** (berms) to **−0.089 m** (rut floors) relative to the road reference, crown +0.03 at x = 0. So a flat deck cannot be flush everywhere:
- deck at the road reference (y = 0): flush at ±3.0, bars **covered by up to 5 cm** of dirt on the berms, and 7–9 cm above the rut floors (bars show in the ruts). This is what happens with no offset.
- deck raised **+5.5 cm** above the road reference: clears every berm, so the whole bar field is visible; the aprons then stand about 5 cm above the road at ±3.0 and above the rut floors.

**Captures use +5.5 cm** and the grid is tilted to the road plane (longitudinal slope of the road reference over the 4 m run ~9 % here, plus the small cross slope). Recommendation for Gamer: put `r1_dirt_d2_fade_4m` before and after the grid so the ruts fade to D2_flat (flat D2 still has a +3 cm crown / 0 at ±3), then a raise of ~+3 cm is enough. The pit (floor −0.42, bottom −0.52) stays below the deck; the terrain under the road is 0.11 m below the road reference (DIRT_LIFT), so the pit bottom is ~0.4 m into the terrain.
Vertical: piece y = 0 is the road reference = `mesh_height + DIRT_LIFT` (0.11) of `road_wild.gd`.

## Checks (`checks/`)
- `rebuild_check.json`: two clean builds from the shipped tools, md5 vs delivered, 14 files, identical.
- `geometry_checks.json`: +Y up, winding vs normals 100 %, sizes, snaps, D2 profile table.
- `godot_import_check.json` + logs: Godot 4.6.3 standalone import of the 4 pieces, **0 errors**; LOD0/LOD1, hidden colliders (StaticBody3D), markers.
- `r1_roadside_md5_{before,after}.txt`: P1/P2/P3 files unchanged (239 files).

## Rebuild
```
cd tools && R1_TEX=<drop>/textures R1_P1_SCRIPT=p1/build_r1_roadside.py blender -b --factory-startup -P build_cattle_grid_v2.py -- <out_dir>
sh tools/rebuild_check.sh <drop> <scratch> <out.json>
python3 tools/check_cg.py <drop> ../r1_profiles.json ../p2 checks/geometry_checks.json
```
Blender 4.2.9.

## Previews (`previews/`)
In-game Relay Ridge (Godot 4.6.3, opengl3), D2 road `d2_east`, sedan + adult proxies, grid centre on the road centreline:
`new_6m4_ground.jpg`, `new_6m4_over.jpg`, `old_p2_grid_ground.jpg`, `old_p2_grid_over.jpg`, `sbs_old_vs_new_ground.jpg`, `sbs_old_vs_new_over.jpg`, `modular_3x2m_plus_wings_{ground,over}.jpg` (3 modules + 2 wings placed separately = same result as 6m4).
Studio renders: `assembled_top_dimensions.jpg` (widths vs D2), `parts_and_assembled_sheet.jpg`.

## Deviations
- The pre-assembled `6m4` is 6.4 m across the concrete side beams; including the wing fences it is 8.09 m.
- Captures lift the grid +5.5 cm and tilt it to the road plane (see placement); the road mesh is not cut, so at y = 0 the berms would hide parts of the bars.
- Wing fence: one fence per side running along the road at ±4.0 with end posts at both ends and return rails to the side beam (a closed side bay).
- The in-game captures place the grids with the capture script (no game code places cattle grids).

## Gamer's import note (feat/road-perf-r1)
The drop's `textures/` folder (6 files, byte-identical to `city_road_kit/textures/ct_{steel_galv,concrete}_*`) is not copied; the four glTFs reference `../../textures/...` exactly like `p2/*.gltf`, so the textures import (and sit in VRAM) once. Nothing else is changed.
