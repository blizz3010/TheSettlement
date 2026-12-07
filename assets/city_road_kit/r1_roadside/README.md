# r1_roadside: R1 roadside pieces, Priority 1 (dirt roads for the wild maps)
Original design. Built Dec 7 2026 for Gamer's R1 PR 2 (dirt roads to the small POIs, Relay Ridge). Spec: `/workspace/settlement_r1/artie_request.md` items 1-9. **P2 props and P3 verge dressing are not in this drop** (they come as separate drops).
Units: metres, glTF **+Y up** (checked, see below), `.gltf` + `.bin` + `textures/`, KHR-clean (only `KHR_node_visibility` on `_col`), single-sided (cull back), no emissive.

## Pieces (LOD0 / LOD1 tris, footprint X x Z)
| id | LOD0 | LOD1 | footprint | materials | what it is |
|---|---|---|---|---|---|
| `r1_dirt_d2_4m` | 2,880 | 144 | 8 x 4 | Dirt, Gravel, Concrete | D2 run: 6 m packed earth, **2 rut pairs in geometry** (lane centres +-1.5, track 1.8 m, ruts 10 +-2 cm deep with 2 cm berms), 3 cm centre crown/hump, 1 m gravel verges at -5 %, 8 m corridor, edge lip to -0.20 |
| `r1_dirt_d2_4m_b`, `_c` | 2,880 | 144 | 8 x 4 | same | variants: other rut wander/depth, potholes (b: 2, c: 3 shallow dips). All variation fades to zero at both ends, so a/b/c chain in any order |
| `r1_dirt_d2_fade_4m` | 2,880 | 288 | 8 x 4 | same | ruts at z = 0 fade to the **flat D2 profile** at z = 4. Put one between rutted runs and every junction arm / the turnaround entry |
| `r1_dirt_d1_4m`, `_b` | 1,768 | 96 | 4 x 4 | Dirt, Gravel, VergeGrass, Concrete | D1 track: 3 m surface, one rut pair (+-0.875, track 1.75 m, 9 cm), **grass centre hump** (4.5 cm, CT_VergeGrass), 0.5 m gravel verges, lip to -0.18 |
| `r1_dirt_d1_fade_4m` | 1,768 | 192 | 4 x 4 | same | D1 ruts fade to flat at z = 4 |
| `r1_gravel_shoulder_4m` | 1,180 | 24 | 1.04 x 4 | Gravel | 1 m gravel strip, 44 loose stones, vertex colour gravel -> dirt -> grass in the outer 0.4 m, lip. **Origin on the road-side edge, body toward +X** (kit kerb convention); mirror for the left side |
| `r1_edge_skirt_4m` | 728 | 24 | 0.55 x 4 | Dirt, Concrete | sloped apron 0.5 m out, 0.3 m down, starts 5 cm under the road edge; clods/stones. Origin on the road edge, apron toward +X. Works on paved (6.44 m ribbon edge at +-3.22) and dirt edges. No collider |
| `r1_dirt_to_paved_8m` | 6,936 | 370 | 8 x 8 | Asphalt, RoadMark, Dirt, Gravel | kit asphalt 6.44 m at z = 0 (top y = 0, UV u = x/8+0.5, v = z/8 like `road_wild.gd`) narrows by up to 0.28 m and breaks off at z 2.4-4.9 with ragged 3.5 cm edge walls; 46 asphalt crumbs, ~260 spilled gravel stones; edge lines end raggedly at z ~1.1-2.2, one worn centre dash z 0-1.6; dirt reaches the full rutted D2 profile at z = 8. Mirror for the other hand |
| `r1_passing_bay_d1_12m` | 5,220 | 414 | 7 x 12 | Dirt, Gravel, VergeGrass, Concrete | D1 with a 3 m compacted-gravel widening on +X (6 m total), 3.5 m tapers each end, faint wheel paths in the bay; ruts continue on the track. `mk_bay_centre` at (3, 0, 6). Mirror (scale X -1) for a left-hand bay |
| `r1_pad_turnaround_24m` | 12,068 | 1,280 | 24 x 24 | Dirt, Gravel, VergeGrass, Concrete | 24 m circle (fits camp pad r = 15), **origin at the circle centre**. Raised grass island r 5 m (+0.10-0.14) with 34 border stones and a 3-boulder group, 0.6 m gravel apron, compacted dirt ring r 5.6-11.2 with a circular rut pair (r 7.5 / 9.3, track 1.8 m), gravel rim + lip. D2 enters at z = -12 (`snap_entry`, flat profile, corners filleted back into the circle). `mk_centre` on the island |
| `r1_junction_paved_dirt_t` | 4,571 | 266 | 10.6 x 8.47 | Asphalt, RoadMark, Dirt, Gravel | res 3-way footprint (10.5 m), origin at the centre. Kit asphalt E-W (6.44 m, z +-3.22) with a frayed south edge, D2 arm south to z = -5.25 (flat profile), 1-1.3 m gravel apron along the asphalt, 1.25 m flare fillets to the 10.5 m width; north edge line full length, south edge stubs outside the mouth, no centre marks (6 m rule); crumbs + spill |
| `r1_junction_dirt_y` | 5,966 | 1,282 | 16.3 x 15.8 | Dirt, Gravel, Concrete | D2 stem south (`snap_south` z = -6), branches at +-32 deg off +Z, 9 m from the fork (`snap_ne`, `snap_nw`), smooth inner fillets, flat D2 at all arm ends, two worn dips at the fork |

Budgets: these are road surfaces, so LOD1 follows the kit's road ratio (5-20 %, 70 m+), not the 40 % prop rule. The turnaround is the only big one (12k LOD0 over 452 m2, 1.3k LOD1).

## Node convention (every file)
`<id>_LOD0`, `<id>_LOD1` (hand-made: same generator at coarse stations, no decimation), `<id>_col` (box / convex prism, hidden via KHR_node_visibility; Godot makes a StaticBody3D; the skirt has none), empties `snap_*` (+Z = out of the piece, y = 0) and `mk_*`.
Runs: origin on the centreline at the start, run along +Z; `snap_start` (0,0,0) out -Z, `snap_end` (0,0,L) out +Z. Snapping is as in the kit: put the next piece's origin on the snap and yaw it by atan2(out.x, out.z). **Fade pieces have ruts at z = 0 and flat at z = 4**: toward a junction place the fade with its z = 4 end on the junction snap (origin 4 m further out, same heading as the arm's inward direction).

## Materials and textures
| material | set | tile | status |
|---|---|---|---|
| `CT_Dirt_Relay` | `ct_dirt_relay` base 2048 (512 px/m), ORM + normal 1024 | 4 m | **new**. Packed earth, fines, 6-45 mm pebbles, dried cracks, faint tyre scuffs along v. Mean albedo = `#88816b` (Relay trail tint) |
| (Cinder swap) | `ct_dirt_cinder_base.jpg` 2048 | 4 m | **new**, same height field re-tinted to mean `#a89172`; reuse the Relay ORM + normal. Not referenced by any piece yet (swap the albedo for Cinder Basin) |
| `CT_Gravel` | `ct_gravel` base 2048 (1024 px/m), ORM + normal 1024 | 2 m | **new**. 8-40 mm crushed stone on dusty fines |
| `CT_VergeGrass` | `ct_verge_grass` all 1024 (512 px/m) | 2 m | **new** (needed for the D1 hump and the island; not in the plan's list). Short dry turf with bare patches |
| `CT_Asphalt`, `CT_Concrete`, `CT_RoadMark` | kit v1 | 8 m / 2 m / atlas | **reused**, byte-identical copies of `city_road_kit/textures` (dedupe on import). Concrete is used for the field stones |
ORM packed R = AO, G = rough, B = metal (0); OpenGL normals. RoadMark is alpha MASK 0.5, marks +6 mm. VRAM for the new sets: 101.3 MB uncompressed with mips / **25.3 MB compressed** (plan budget for new road sets <= 40 MB).
**Vertex colour:** every surface carries COLOR_0. RGB multiplies albedo (verge and shoulder edges tint gravel -> dirt -> grass, the rut floors and the turnaround ring are slightly darker), A = edge blend weight 0..1 for a custom shader. Godot turns on `vertex_color_use_as_albedo` for these materials (asphalt and mark vertices are white, so they look the same as the kit; but they are separate material instances from the ribbon's when batching).

## Cross-section profiles (item 9)
`r1_profiles.json`: `D2`, `D2_flat`, `D1`, `D1_flat` (LOD0 and LOD1 station lists) and `PAVED_WILD` (6.44 m, marks with atlas rows). Each: polyline `[x, y]`, material per segment, vertex colour per station, UV rules (dirt u = x/4, v = s/4; gravel and grass /2; asphalt u = x/8 + 0.5, v = s/8). Same functions the pieces are built from, so a spline extrusion matches the fixed pieces at the seams.

## Checks (`checks/`)
* **Orientation:** every LOD is < 0.75 m tall and spans its footprint in X/Z; snaps point the expected way in Godot (e.g. `snap_ne` out = (0.53, 0, 0.85)). +Y up confirmed in Blender export, the glTF accessors and Godot AABBs.
* `godot_check_result.json`: Godot 4.6.3 headless import, Compatibility project, 0 import errors; all 14 load; every material cull back, no emission, RoadMark alpha scissor; `_col` -> 1 StaticBody3D each; snaps / markers present.
* `geometry_checks.json`: winding vs normals 100 % on all LODs; down-facing tris only on the sunk lower flanks of stones/pebbles (LOD1: 0); LOD0/LOD1 bounds match (Y junction LOD1 within 6 cm). **Seams:** 16 joints x 2 LODs measured (top-surface height along the joining edge both ways): run-to-run, run-to-fade, transition-to-run, bay-to-D1 **0.0 mm**; fade-to-turnaround / T arm / Y stem <= 0.2 mm (LOD1 <= 1.9 mm); Y branch ends (not grid-aligned) 1.35 mm LOD0, 4.0 mm LOD1.
* `rebuild_check.json`: two clean builds, 46 files byte-identical; textures regenerate byte-identical.

## Previews (`previews/`, JPEG q88, Cycles, 1600 x 1200)
`r1_d2_overview`, `r1_d2_street_level`, `r1_d2_rut_closeup`, `r1_transition_overview`, `r1_transition_closeup`, `r1_d1_bay`, `r1_turnaround_overview`, `r1_junction_t`, `r1_junction_y`, `r1_shoulder_skirt`, `r1_skirt_closeup`, `r1_lod_compare` (LOD0 left, LOD1 right), `r1_piece_sheet` (top-down; +Z toward the top, +X toward the left). Adults are the 1.75 m Appearance-Proof adult; the boxes are 1.9 x 4.6 m sedan proxies. The flat asphalt strips are a preview stand-in for the `road_wild.gd` ribbon (kit CT_Asphalt, same UV rule); the ground is a flat grass plane 10 cm down, so lips and skirts show as they would on terrain.

## Rebuild
```
python3 tools/make_textures_r1.py <tex_dir>                 # new sets (deterministic); copy the kit ct_asphalt_*, ct_concrete_*, ct_roadmark_base.png next to them
R1_TEX=<tex_dir> blender -b --factory-startup -P tools/build_r1_roadside.py -- <out_dir> [id,id]
python3 tools/check_r1.py <out_dir> geometry_checks.json
blender -b --factory-startup -P tools/render_r1.py -- <out_dir> <preview_dir> [views] [samples]
python3 tools/make_report.py <handoff_dir>
```
Blender 4.2.9. Godot check: copy the glTFs + textures into `tools/godot_check/asset/`, `godot --headless --import`, then `IDS=a,b RESULT=res://out.json godot --headless -s res://check.gd`. `render_r1.py` reuses the helpers in `/workspace/artie/city_atm/render_previews.py` and the gear tools for the adult.

## Known limits
* Pieces are flat-bottomed at y = 0 with lips (runs -0.18/-0.20) and the separate skirt; they are meant to be draped per vertex like the ribbon. On 30 % grades use 4 m pieces only (the 8 m transition and 12 m bay are flat within their length).
* The Y branch ends are not on the grid, so their seam is 1-4 mm instead of 0; the T arm, Y stem and turnaround entry are exact to 0.2 mm.
* No asphalt crown (matches `road_wild.gd`). No left-hand versions (mirror). The Cinder albedo ships without its own material.
* The dirt albedo is the Relay trail tint exactly (`#88816b`), which reads pale and grey under the preview's AgX sky; tune in the material if it looks too light next to the terrain.
