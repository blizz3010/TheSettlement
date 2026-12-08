# r1_roadside / p2: R1 roadside props, Priority 2
Original design. Built Dec 7 2026, separate drop after P1. Spec: `/workspace/settlement_r1/artie_request.md` items 10-15. **P3 verge dressing (item 16) is not started.** **The P1 files one folder up are unchanged** (md5 of all 71 P1 files compared before and after; this folder only adds `p2/`).
Units: metres, glTF **+Y up** (checked, see below), `.gltf` + `.bin` + `textures/` per folder, KHR-clean (only `KHR_node_visibility` on `_col`), single-sided (cull back), no emissive, no vertex colour (textured only). 23 pieces. **Rule note:** props are 1-4k tris at LOD0 (this drop: 1.0k to 3.1k), hand-made LOD1 at 24-47 % of LOD0 (the 40 % prop rule; see known limits).

## Pieces (LOD0 / LOD1 tris, footprint X x height Y x Z of LOD0, in m)
| id | LOD0 | LOD1 | LOD1 % | size X x Y x Z | materials | what it is |
|---|---|---|---|---|---|---|
| `r1_sign_timber_post` | 1,802 | 696 | 39% | 1.5 x 2.63 x 0.22 | Galv, Timber | dirt-road timber sign post: weathered log post (r 7.5 cm, 3 m tall incl. 0.45 m buried), two pointer boards (arrow shape, chamfered, bolted with galv straps), no lettering; origin at the ground, boards face +Z |
| `r1_sign_chevron` | 1,944 | 804 | 41% | 0.9 x 1.67 x 0.14 | Galv, Timber, RoadSigns | dirt-road chevron board 0.9 x 0.6 m on two log posts (plate bottom 1.0 m), atlas cell chevron (yellow, black chevron), bolted to galv straps |
| `r1_sign_milemarker` | 1,228 | 424 | 34% | 0.26 x 1.27 x 0.15 | Galv, Timber, RoadSigns | dirt-road mile marker: small plate 0.26 x 0.4 m on a log post (plate bottom 0.72 m), atlas cell shows the numeral 12 only |
| `r1_sign_stop` | 1,174 | 522 | 44% | 0.75 x 3.02 x 0.32 | Galv, RoadSigns, Concrete | road sign on a 76 mm galv post, stop sign (octagon 0.75 m, white hand symbol, no text), plate bottom edge at 2.10 m, concrete footing collar |
| `r1_sign_yield` | 1,004 | 372 | 37% | 0.87 x 3.03 x 0.32 | Galv, RoadSigns, Concrete | road sign on a galv post, yield (down triangle 0.9 m), plate bottom 2.10 m |
| `r1_sign_speed30` | 1,334 | 486 | 36% | 0.6 x 2.87 x 0.32 | Galv, RoadSigns, Concrete | road sign on a galv post, speed 30 (round 0.6 m, numerals only), plate bottom 2.10 m |
| `r1_sign_speed50` | 1,334 | 486 | 36% | 0.6 x 2.87 x 0.32 | Galv, RoadSigns, Concrete | road sign on a galv post, speed 50 (round 0.6 m, numerals only), plate bottom 2.10 m |
| `r1_sign_warn_junction` | 1,000 | 372 | 37% | 0.87 x 3.03 x 0.32 | Galv, RoadSigns, Concrete | road sign on a galv post, warning: junction (triangle 0.9 m, symbol only), plate bottom 2.10 m |
| `r1_sign_warn_curve` | 1,000 | 372 | 37% | 0.87 x 3.03 x 0.32 | Galv, RoadSigns, Concrete | road sign on a galv post, warning: curve (triangle 0.9 m, symbol only), plate bottom 2.10 m |
| `r1_sign_hover_lane` | 1,054 | 406 | 38% | 0.6 x 2.87 x 0.32 | Galv, RoadSigns, Concrete | road sign on a galv post, hover lane (blue square 0.6 m, hover craft + arrow symbol, no text), plate bottom 2.10 m |
| `r1_guardrail_wbeam_4m` | 1,968 | 830 | 42% | 0.41 x 0.781 x 4.05 | Galv, Timber | W-beam guardrail module 4 m: real corrugation (83 mm, 0.31 m deep profile from y 0.47 to 0.78), I-beam posts at z = 0 and 2 with timber blockouts, bolts, 4 splice bolts per end; rail face toward -X, posts toward +X; the module has NO post at z = 4 (the next module or a terminal brings it) |
| `r1_guardrail_wbeam_rust_4m` | 1,968 | 830 | 42% | 0.41 x 0.781 x 4.05 | Rust, Timber | same as the W-beam module with the light-rust steel (CT_Steel_Rust) |
| `r1_guardrail_terminal_4m` | 3,118 | 1,162 | 37% | 1.2 x 0.78 x 4.05 | Galv, Timber | flared end terminal 4 m: W-beam that flares 0.9 m outward (+X) and drops 0.28 m at the tip, 3 posts (z 0, 2, 3.8); connects to a W-beam module at z = 0 (snap_start) |
| `r1_guardrail_terminal_rust_4m` | 3,118 | 1,162 | 37% | 1.2 x 0.78 x 4.05 | Rust, Timber | same flared terminal in light rust |
| `r1_guardrail_timber_4m` | 2,424 | 828 | 34% | 0.32 x 0.8 x 4.18 | Galv, Timber | timber post-and-rail guardrail for dirt drops, 4 m: two log rails (top 0.78 m) on three log posts (top 0.80 m) with galv carriage bolts; rails on the -X side of the posts |
| `r1_culvert_headwall` | 2,315 | 559 | 24% | 4.96 x 1.42 x 3.06 | Galv, Concrete, Gravel | culvert headwall: concrete wall 2.6 m wide with a 0.9 m (inner diameter) corrugated galv pipe stub + smooth bore, two 35 deg wingwalls, coping cap, apron and riprap (CT_Gravel); face looks along +Z, pipe centre at y = 0.60 (mk_pipe_centre), snap_outlet at the wall face |
| `r1_ford_slab_4m` | 1,286 | 486 | 38% | 9.75 x 0 x 4.24 | Concrete, Gravel | stream ford slab 4 m x 7 m (3.5 m each side of the axis) concrete, flush top at y = 0, transverse grooves every 0.25 m (LOD0), toe walls and bed stones; run along +Z, stream axis along X (mk_stream_axis_pos/neg) |
| `r1_cattle_grid` | 1,904 | 576 | 30% | 4.6 x 0 x 4.0 | Galv, Concrete | cattle grid 4 x 4.6 m: concrete aprons and pit, 17 galv tube bars (90 mm, 140 mm pitch) over a 3.8 m clear width, bar top at y = 0.0, pit floor at -0.42, cross beams; run along +Z |
| `r1_bollard` | 1,328 | 620 | 47% | 0.28 x 1.02 x 0.28 | RoadPlastic, Concrete | road bollard 1.02 m: yellow plastic with moulding ridges, retroreflective band, concrete collar sunk 0.25 m; origin at the ground |
| `r1_cone` | 1,378 | 436 | 32% | 0.4 x 0.74 x 0.4 | RoadPlastic | traffic cone 0.72 m: orange with two retroreflective bands, black rubber base 0.4 m square |
| `r1_work_barricade` | 1,160 | 332 | 29% | 1.8 x 1.111 x 1.28 | Galv, RoadPlastic | work barricade 1.8 x 1.1 m: three striped boards (red / retroreflective white, both sides), galv A-frame legs, rubber feet; boards face +/-Z |
| `r1_jersey_barrier_4m` | 1,124 | 316 | 28% | 0.61 x 0.878 x 4.0 | Concrete, Galv | Jersey barrier 4 m: concrete, 0.81 m (steel lifting loops to 0.878 m), 0.61 m wide base, joint grooves at 1.3 / 2.65 m; run along +Z |
| `r1_delineator_post` | 1,156 | 412 | 36% | 0.17 x 1.1 x 0.17 | RoadPlastic, Galv | edge delineator post 1.1 m: white flexible post (r 4 cm, tapered), retroreflective cap band + dome, rubber base with anchor bolts |

Draw calls: 1-3 materials per piece (max 3, limit 4) per LOD. The sign footprint (0.32 m in Z) is the concrete footing collar; Y is the pole top (3.0 m class) for the road signs.

## Node convention (every file)
Same as P1: `<id>_LOD0`, `<id>_LOD1` (hand-made: same generator at coarser rings/stations, no decimation), `<id>_col` (convex box or hull, hidden via KHR_node_visibility; Godot imports it as a StaticBody3D with a trimesh of 12 tris), empties `snap_*` (+Z = out of the piece, y = 0) and `mk_*`.
* **Signs (10):** origin on the ground at the pole centre, the **face looks along +Z** (plate back at z = 0.058, face at z = 0.064). Yaw the piece so +Z points at the approaching traffic. `snap_base` (0,0,0) out +Z, `mk_sign_face` at the plate centre out +Z. Road signs: 76 mm galv pole sunk 0.5 m, concrete footing collar (top at y = 0), **plate bottom edge at y = 2.10 m** (checked on the exported mesh, 2.100 for all seven), two clamps, galv back flange. Dirt signs: round log posts (r 5.5-7.5 cm, 0.4-0.45 m buried), plate bottoms at 1.0 m (chevron) and 0.72 m (mile marker); timber post boards are blank pointers (no lettering).
* **Atlas** `ct_roadsigns` (2048 x 2048, 4 x 4 cells of 512 px; the sign face UVs use 94 % of a cell): stop (hand symbol, no word), yield, speed **30** / **50**, warning junction (T symbol), warning curve (arrow), hover lane (blue square with a hover craft and an arrow; my symbol design), chevron board (yellow), mile marker (numeral **12**). Numerals and symbols only (RQ3). To get other numbers or symbols later, paint another cell and point a copy's face UVs at it (`CELLS` in `tools/r1_signshapes.py`).
* **Guardrails (5):** run along +Z from z = 0 to 4. **Rail face toward -X (traffic side), posts and blockouts toward +X** (rail plane at x about 0, corrugation to x = -0.083, I-beam posts at x 0.154-0.304). Mirror for the other side by yawing 180 deg (the run then goes along -Z). W-beam: real 83 mm corrugation profile, 0.31 m deep, rail y 0.47-0.78 (**top 0.781**), I-beam posts with timber blockouts at **z = 0 and 2 only: no post at z = 4**, because the next module (or a terminal) brings it; chaining modules by origin on `snap_end` gives posts every 2 m. `snap_start` (0,0,0) out -Z, `snap_end` (0,0,4) out +Z. **Terminal** (`..._terminal_4m`): starts like a module at z = 0 (post there), then flares **0.9 m outward (+X) and drops 0.28 m** by the tip at z = 4 (3 posts at z 0, 2, 3.8); `snap_end` is at the tip (0.9, -0.28, 4). Use it as the last piece of a run (origin on the previous `snap_end`); for the run's start end, yaw it 180 deg. **Timber**: two log rails (top 0.762) on log posts (**top 0.80**), carriage bolts; posts at z = 0, 2 and 4 (so a chain doubles the post at the joint: put the next piece's origin 0.0 on `snap_end` and delete one, or overlap, they are identical).
* **Culvert headwall:** origin at the centre of the wall's front face at ground level, **face looks along +Z**, pipe centre y = 0.60 (`mk_pipe_centre`), pipe **inner diameter 0.90 m**, corrugated galv stub 0.35 m out of the wall plus a smooth bore running on to z = -1.0 (wall 0.3 m thick, 2.6 m wide, top y = 1.35, coping 1.42, buried 0.4 m); 35 deg wingwalls splay toward +Z; apron slab and riprap (CT_Gravel) in front. `snap_outlet` at the origin out +Z.
* **Ford slab:** flush concrete top at **y = 0**, runs 4 m along +Z (road direction), 7 m wide in X; stream flows along X: `mk_stream_axis_pos` (3.5, 0, 2) out +X and `mk_stream_axis_neg` out -X, toe walls to y = -0.7 and bed stones at y -0.32 beyond x = +-3.5 (to +-4.8). Transverse grooves every 0.25 m (LOD0), every 0.5 m (LOD1). `snap_start` / `snap_end` as runs.
* **Cattle grid:** 4 m run along +Z, 4.6 m wide; concrete aprons 0.8 m at each end, 2.4 m pit, **17 galv tube bars** (90 mm on a 140 mm pitch, along X) over a **3.8 m clear width**, bar top y = 0.0 (bolt heads +1.2 cm), pit floor top y = -0.42, three cross beams. `snap_start` / `snap_end`; collider is one solid box (-0.5 to 0).
* **Jersey barrier 4 m:** concrete, 0.61 m base, **0.81 m high** (lifting loops +6.8 cm), joint grooves at 1.3 / 2.65 m, run along +Z, `snap_start` / `snap_end`, hull collider.
* **Bollard** (1.02 m incl. a 0.25 m buried concrete collar), **cone** (0.72 m, 0.4 m base), **work barricade** (1.8 x 1.1 m, boards face +-Z), **delineator** (1.10 m, white, retro cap): origin on the ground, `snap_base` at the origin.

## Materials and textures
| material | set | tile | status |
|---|---|---|---|
| `CT_Steel_Galv` | `ct_steel_galv` base / ORM / normal, all 1024 | 1 m (1024 px/m) | **new**: hot-dip galvanised steel, spangle, scratches, faint dulling |
| `CT_Steel_Rust` | `ct_steel_rust` base + ORM 1024 | 1 m | **new**: light-rust variant of the above; **shares `ct_steel_galv_normal`** (no extra normal map) |
| `CT_Timber` | `ct_timber` base / ORM / normal, all 1024 | 1 m, grain along v | **new**: weathered grey-brown timber, checks and knots |
| `CT_RoadSigns` | `ct_roadsigns` base 2048, ORM + normal 1024 | atlas 4 x 4 | **new**: sign faces, retroreflective look via low roughness, numerals and symbols only |
| `CT_RoadPlastic` | `ct_roadplastic` base 1024, ORM + normal 512 | atlas 4 x 4 solid cells (orange, retro white, yellow, black, red, white) | **new**: cone, bollard, barricade, delineator; no vertex colour needed |
| `CT_Concrete` | kit `ct_concrete` 3 files | 2 m | **reused**: byte-identical copy of `city_road_kit/textures` (same files as P1) |
| `CT_Gravel` | P1 `ct_gravel` 3 files (2048 base) | 2 m | **reused** from P1 (culvert + ford riprap/bed stones), byte-identical copy |
ORM packed R = AO, G = rough, B = metal; OpenGL normals. New sets: **82.6 MB uncompressed with mips / 20.6 MB compressed** (plan budget for new sets <= 40 MB); the reused Concrete and Gravel sets are already in the P1 budget. The sign atlas is the biggest new item (2048 base, 22 MB uncompressed) and is shared by 9 pieces: load once. `textures/` here has the 20 files the P2 pieces use (the 14 new + 6 reused); they dedupe on import with P1's.

## Checks (`checks/`)
* **Orientation:** +Y up confirmed from the exported accessors (every design height matches: sign plate bottoms 2.100 m, rail top 0.781, timber posts 0.800, Jersey 0.81 / 0.878 with loops, delineator 1.100, cone 0.74, bollard 1.02, culvert top 1.42, ford and grid tops at 0) and from Godot AABBs; snaps and markers are present and point +Z / -Z / +-X as listed. `geometry_checks_p2.json`.
* `godot_check_result_p2.json`: Godot 4.6.3 headless import, Compatibility project, **0 import errors; all 23 load**; every material cull back, no emission, albedo + normal present; `_col` -> 1 StaticBody3D each, hidden mesh; snaps / markers present. Runner: `tools/godot_check/`.
* `geometry_checks_p2.json`: winding vs normals 100 % on every LOD except the timber sign post LOD0 (99.4 %: 10 sub-millimetre sliver tris at the nail-head dome apexes, no visible effect). "Down-facing" tris are the undersides of rocks, tube bars, the pipe bore's upper half and the I-beam flanges (counts per piece are in the json). LOD0/LOD1 X/Z bounds agree within 1 cm on every piece except the ford (4.7 cm: its LOD1 bed stones have fewer facets).
* `rebuild_check_p2.json`: three clean builds (two from the shipped tools), 67 files byte-identical; the 14 new textures regenerate byte-identical. `build_stats_p2.json`: raw build output (tris per LOD, materials).

## Previews (`previews/`, JPEG q88, Cycles, 1600 x 1200, adult 1.75 m and 1.9 x 4.6 m sedan proxies where they fit)
`r1_guardrail_overview` (W-beam and timber rails along a P1 D2 road), `r1_guardrail_closeup` (galv + rust modules, adult at the rail), `r1_guardrail_terminal`, `r1_signs_row` (all 7 road signs beside the road, sedan), `r1_sign_closeup` (faces at adult scale), `r1_dirt_signs`, `r1_culvert_ford`, `r1_cattle_barriers` (grid, cones, barricade, bollards, delineators, Jersey on the kit asphalt), `r1_lod_compare` (front row LOD0, back row LOD1, culvert / grid / stop sign / bollard / delineator / cone), `r1_piece_sheet` (all pieces).

## Rebuild (from this `p2/` folder; needs the P1 `../tools/` it reuses for the mesh helpers)
```
python3 tools/make_textures_r1_p2.py <tex_dir>                      # 14 new textures, deterministic; then copy the kit ct_concrete_* and P1 ct_gravel_* next to them (or use textures/ as is)
R1_TEX=textures blender -b --factory-startup -P tools/build_r1_p2.py -- <out_dir> [id,id]
python3 tools/check_p2.py <out_dir> geometry_checks_p2.json
tools/stage_view.sh <out_dir> .. <stage_dir>                        # merges P1 + P2 glTFs for the preview scenes
blender -b --factory-startup -P tools/render_p2.py -- <stage_dir> <preview_dir> [views] [samples] [res_pct]
python3 tools/make_report_p2.py .
```
Blender 4.2.9. Godot check: copy the glTFs + textures into `tools/godot_check/asset/`, `godot --headless --import`, then `IDS=a,b RESULT=<out>.json godot --headless --path tools/godot_check -s check.gd`. `render_p2.py` reuses the P1 `render_r1.py` helpers, which use `/workspace/artie/city_atm/render_previews.py`.

## Known limits
* The W-beam module has no post at z = 4 (by design, see above); a run must end with a terminal or a module plus a separate post. The timber rail has posts at 0, 2 and 4 (duplicates at joints).
* The terminal's post tops follow the drop (rail top 0.78 at z = 0, 0.50 at the tip), so "top 0.75-0.8 m" holds where it connects to the run, not at the dropped tip (that is the point of the terminal).
* Colliders import as trimesh (Godot's rule for `_col`): swap for Box / Convex shapes on the physics side if needed. The culvert collider is the wall slab only, not the wingwalls or the pipe bore.
* The culvert pipe bore is a visual stub (1 m behind the wall); the road or terrain has to cover its end. The ford has no water.
* LOD1 ratios are 24-47 %: 17 of 23 sit at 24-39 %, a little under the 40 % target (the W-beam modules, chevron board, stop sign and bollard are at 41-47 %). The lowest are the culvert (24 %, riprap), Jersey barrier (28 %), barricade (29 %) and cattle grid (30 %), whose silhouettes survive at fewer triangles.
* Sign poles are the same on all seven road signs; only the plate shape and atlas cell change.
* The `_about` text in P1's `r1_profiles.json` says "+X = right when looking along +Z"; in glTF it is +X = left. Harmless (the profiles are symmetric) and left unedited so the P1 folder stays untouched.
