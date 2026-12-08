# r1_roadside / p3: R1 roadside verge dressing, Priority 3 (+ `p2_revisions/`)
Original design. Built Dec 7 2026 (America/New_York), separate drop after P2. Spec: `/workspace/settlement_r1/artie_request.md` item 16 (gravel scatter, grass tuft / dry grass edge cards, asphalt edge crumble decals), plus one change request from Gamer: a timber guardrail module on the W-beam chaining convention and a timber end post. **The P1 files (`..`) and P2 files (`../p2`) are unchanged**: md5 of all 163 P1 + P2 files was taken before this build and compared again after it (identical).
Units: metres, glTF **+Y up** (checked from the accessors and Godot AABBs), `.gltf` + `.bin` + `textures/` per folder, KHR-clean (only `KHR_node_visibility` on `_col`), single-sided (cull back), no emissive, no vertex colour. 13 pieces (11 in this folder, 2 in `p2_revisions/`).

## `p2_revisions/`: replaces `p2/r1_guardrail_timber_4m`
**`p2_revisions/r1_guardrail_timber_4m.gltf` replaces `p2/r1_guardrail_timber_4m.gltf`** (same id and node names, drop-in). The P2 original is left untouched in `p2/` for reference; use the revision.
* **Chaining convention (same as the W-beam module):** posts at **z = 0 and z = 2 only**. The joint post at z = 4 is supplied by the **next module's z = 0 post**, or by the **end post** that caps the run. So a chain of N modules has N x 2 posts, none doubled.
* The rail ends are now neutral (same scale and offset at z = 0 and z = 4), so consecutive modules meet exactly; carriage bolts at z = 0.05, 2.0 and 3.95 on the posts and joint. Rails on the -X side, posts toward +X, rail top 0.78 m, post top 0.80 m, `snap_start` (0,0,0) out -Z, `snap_end` (0,0,4) out +Z, box collider (0,0,-0.09)-(0.3,0.8,4.0).
* **`r1_guardrail_timber_endpost`** (new): place its origin on the **last module's `snap_end`** (so its post sits where the joint post would be). Log post at local z = 0 (top 0.80 m), an outward log **strut toward +Z** with a buried foot and sleeper, notched cleats, three galv bands, bolts at z = -0.05 for the last rail ends. `snap_start` (0,0,0) out -Z, `mk_run_end` at the strut foot (0.205, 0, 0.90) out +Z, box collider. To cap the other end of a run, yaw the end post 180 deg about Y and put its origin on the first module's `snap_start`.
* Both have LOD0 + LOD1 (hand-made), own `textures/` (the P2 timber and galv files, byte-identical copies). Preview: `previews/r1_timber_run.jpg` (3 modules + end post, person and road), `r1_timber_endpost_front.jpg` / `_rear.jpg` (2 modules + end post).

## Pieces (LOD0 / LOD1 tris, size X x Y x Z of LOD0 in m)
| id | LOD0 | LOD1 | LOD1 % | size | materials | what it is |
|---|---|---|---|---|---|---|
| `r1_edge_crumble_a_2m` | 256 | 100 | 39% | 1.0 x 0.0 x 2.0 | EdgeCrumble | kerb-less asphalt edge crumble decal, flat grid 1 m x 2 m at y = +0.004, atlas cell a of CT_EdgeCrumble (alpha-tested chips and stones, solid asphalt lip at x = 0); asphalt edge at x = 0, crumble spills toward +X |
| `r1_edge_crumble_b_2m` | 256 | 100 | 39% | 1.0 x 0.0 x 2.0 | EdgeCrumble | crumble decal variant b (different chip pattern; same footprint and snaps) |
| `r1_edge_crumble_c_2m` | 256 | 100 | 39% | 1.0 x 0.0 x 2.0 | EdgeCrumble | crumble decal variant c |
| `r1_edge_crumble_d_2m` | 256 | 100 | 39% | 1.0 x 0.0 x 2.0 | EdgeCrumble | crumble decal variant d |
| `r1_grass_edge_4m` | 3,840 | 1,440 | 38% | 1.139 x 0.625 x 3.984 | GrassCards | dry-grass edge strip 4 m along +Z (x 0.06 to 0.75 m), 30 clumps of mixed cards, taller away from the road edge (max 0.62 m); snap_start / snap_end |
| `r1_grass_tuft_dry` | 1,440 | 512 | 36% | 0.474 x 0.567 x 0.539 | GrassCards | dry straw grass tuft, 0.57 m tall, same construction |
| `r1_grass_tuft_green` | 1,440 | 512 | 36% | 0.474 x 0.503 x 0.539 | GrassCards | lush green grass tuft, 4 bent alpha-tested cards x2 faces in a radial clump, 0.5 m tall; origin at the roots |
| `r1_grass_tuft_tall` | 1,320 | 480 | 36% | 0.495 x 0.897 x 0.544 | GrassCards | tall dry grass tuft with seed heads, 0.89 m tall (largest of the three) |
| `r1_gravel_scatter_a_2m` | 3,233 | 1,492 | 46% | 2.672 x 0.066 x 2.526 | Gravel | roadside gravel scatter patch 2 x 2 m (centre origin): flat gravel lenses (CT_Gravel) plus ~3 size classes of real stones (rock generator, buried 30%), max stone height 4 cm; no collider (decoration) |
| `r1_gravel_scatter_b_2m` | 3,402 | 1,665 | 49% | 2.374 x 0.073 x 1.987 | Gravel | second 2 x 2 m gravel patch, different layout and stone mix, same rules as a |
| `r1_gravel_scatter_strip_4m` | 3,790 | 1,777 | 47% | 1.604 x 0.058 x 4.009 | Gravel | gravel shoulder strip 1.3 x 4 m along +Z, densest at x = 0 (the road edge) and thinning out toward +X; snap_start / snap_end so strips chain |
| `p2_revisions/r1_guardrail_timber_4m` | 2,032 | 768 | 38% | 0.316 x 1.2 x 4.088 | Galv, Timber | REVISION (replaces p2/r1_guardrail_timber_4m): timber post-and-rail guardrail 4 m, posts at z = 0 and 2 ONLY (the next module or the end post supplies z = 4), two log rails (top 0.78 m) with neutral rail ends so chained modules meet exactly, galv carriage bolts at z = 0.05 / 2.0 / 3.95, posts top 0.80 m; rail face toward -X, posts toward +X |
| `p2_revisions/r1_guardrail_timber_endpost` | 960 | 268 | 28% | 0.316 x 1.2 x 1.092 | Galv, Timber | NEW timber end post that caps a run: origin on the previous module's snap_end, post at local z = 0 (top 0.80 m), outward log strut toward +Z with a buried foot and sleeper, notched cleats, three galv bands and bolts at z = -0.05 for the last rail ends; snap_start, mk_run_end at the strut foot |

Draw calls: 1 material per verge piece, 2 per timber piece (limit 4). Every piece is 1-4k tris at LOD0 except the end post (960; a short cap piece) and the crumble decals (256; flat grids). Gravel strip 3.8k tris is the heaviest.

## Node convention (every file)
Same as P1/P2: `<id>_LOD0`, `<id>_LOD1` (hand-made: same generator with coarser rings / fewer stones or cards, no decimation), optional `<id>_col` (box, hidden through KHR_node_visibility; Godot imports a StaticBody3D with a 12-tri trimesh), empties `snap_*` (+Z = out, y = 0) and `mk_*`.
* **Gravel scatter (3):** `r1_gravel_scatter_a_2m` / `_b_2m` are patches with the origin at the **centre** (`snap_base`); nominal 2 x 2 m, but the flat gravel lenses and stray stones overhang by up to about 0.3-0.5 m (bbox 2.7 x 2.5 and 2.4 x 2.0 m), so they overlap neatly when placed on a 2 m grid. `r1_gravel_scatter_strip_4m` runs x 0..1.3, z 0..4, densest at x = 0 (the road edge); `snap_start` / `snap_end` chain strips. Real geometry: flat lenses 3 mm above the ground (y = 0.003) and stones of three size classes (rock generator, buried 30%, max height about 4-5 cm, LOD1 drops every other small stone). **No collider** (decoration). Material `CT_Gravel` = the P1 set, reused unchanged.
* **Grass (4):** alpha-tested **bent cards** (2 x 4 subdivisions per card, front and back as separate single-sided faces so the material stays cull-back), arranged as radial clumps. `r1_grass_tuft_green` (0.50 m), `_dry` (0.57 m), `_tall` (0.90 m, seed heads): origin at the roots, `snap_base`. `r1_grass_edge_4m`: x 0.06..0.75 (cards reach about 1.1 m wide), z 0.1..3.9, 30 clumps, taller away from the road, max 0.62 m, `snap_start` / `snap_end`. No collider. Material `CT_GrassCards` (new, below). LOD1 uses 3 cards per clump and drops every third clump.
* **Edge crumble (4):** `r1_edge_crumble_a..d_2m`: flat grids 1 m (X) x 2 m (Z) at **y = +0.004** (above the asphalt; draw them after the road or use polygon offset / `render_priority`), faces up, **asphalt edge at x = 0** (a solid asphalt lip along the cell's top edge), chips and tan stones spilling toward **+X**. `snap_start` (0,0,0) out -Z, `snap_end` (0,0,2) out +Z. Mirror to the left side of the road by yawing 180 deg (the decal then spills toward -X, z runs the other way). LOD0 256 tris (8 x 16 grid), LOD1 100 tris. No collider. The sheet can also be used as a Godot `Decal` texture (the edge-lip row is the cell's top row).

## Materials and textures
| material | set | tile | status |
|---|---|---|---|
| `CT_GrassCards` | `ct_grass_cards_base.png` 2048 x 1024 RGBA (no ORM / normal, like the kit's `CT_RoadMark`) | atlas: 4 cells of 512 x 1024 = 0.5 x 1 m clumps (lush green, straw, tall dry with seed heads, mixed); base on the cell's bottom edge | **new**; glTF `alphaMode MASK`, cutoff 0.5 (Godot: alpha scissor 0.5); roughness 0.85, metallic 0 |
| `CT_EdgeCrumble` | `ct_edge_crumble_base.png` 2048 x 1024 RGBA (no ORM / normal) | atlas: 4 cells of 1024 x 512 = 2 m (along z) x 1 m (outward), 512 px/m | **new**; `alphaMode MASK` 0.5; asphalt-colour chips (mean 47, 48, 52) and tan stones, solid lip |
| `CT_Gravel` | P1 `ct_gravel` base / ORM / normal (2048) | 2 m | **reused** (P1, byte-identical copy) |
| `CT_Timber`, `CT_Steel_Galv` | P2 sets (in `p2_revisions/textures`) | 1 m | **reused** (P2, byte-identical copies) |
The two alpha materials use PNG so the alpha is lossless; the post-export `alphaMode` patch is the same as P1 does for `CT_RoadMark` (Blender's exporter writes BLEND otherwise). New sets: **21.3 MB uncompressed with mips / 5.3 MB compressed** (plan budget for new sets <= 40 MB). Texture-wise the grass blades are fine (about 1-2 px wide at 1024 px/m); if they shimmer at distance in Godot, enable alpha antialiasing or use `alpha_scissor` with a lower threshold or `Alpha Hash`.

## Reuse notes
* Existing foliage / rock assets: nothing in the kit or repo fits as-is. The `bed_rocks` pieces are 4.3-5.4k tris each (too heavy for scatter), so I reused the **P1 rock / blob generators** and the P1 `CT_Gravel` material for the scatter instead. The grass is new (no existing grass-card asset).
* P1 and P2 materials reused: `CT_Gravel`, `CT_Timber`, `CT_Steel_Galv`. No kit asphalt was needed (the decal carries its own asphalt-colour lip).

## Checks (`checks/`)
* **Orientation:** +Y up confirmed from the exported accessors (grass heights 0.50 / 0.57 / 0.90 / 0.62 m from y = 0; crumble all faces up at y = 0.004; timber post tops 0.80 m, post-top clusters only at z = 0 and 2; scatter stones y -0.02..0.05). Winding vs normals 100% on all 13 pieces, both LODs. "Down-facing" tris are the undersides of stones and the back faces of the grass cards (front/back pairs; single-sided).
* `godot_check_result_p3.json` (11 pieces) and `godot_check_result_p3_p2_revisions.json` (2 pieces): Godot 4.6.3 headless import, Compatibility project, **0 import errors; all 13 load**; every material cull back, no emission; the two alpha materials import as **alpha scissor 0.5**; `_col` -> 1 StaticBody3D each (timber only); snaps / markers present. Runner: `godot_check_p3.gd`.
* `geometry_checks_p3.json`, `geometry_checks_p3_p2_revisions.json`: tri counts, bboxes, LOD bbox deltas, snaps.
* `rebuild_check_p3.json`: three clean builds (two from scratch tools, one from the shipped `tools/`) are **byte-identical** (sha256 of every output file); the 2 new textures regenerate identically; reused textures are byte-identical to P1/P2. `build_stats_p3*.json`: per-piece build stats.
* **Rebuild:** `PYTHONDONTWRITEBYTECODE=1 R1_TEX=<p3>/textures:<p2>/textures blender -b --factory-startup -P tools/build_r1_p3.py -- <out>` (needs the P1/P2 `tools/` one and two folders up, the same layout as in this drop). `python3 tools/make_textures_r1_p3.py <dir>` regenerates the two sheets; `python3 tools/make_report_p3.py .` rewrites `BUILD-REPORT.json`.

## Previews (`previews/`, Cycles 1600 x 1200, 1.75 m adult and 1.9 x 4.6 m sedan proxies)
`r1_verge_overview.jpg`, `r1_verge_street_level.jpg` (road edge with crumble + gravel + grass), `r1_gravel_closeup.jpg`, `r1_grass_closeup.jpg`, `r1_crumble_closeup.jpg`, `r1_timber_run.jpg` (chained revised timber run + end post), `r1_timber_endpost_front.jpg`, `r1_timber_endpost_rear.jpg`, `r1_lod_compare.jpg` (front LOD0, back LOD1), `r1_piece_sheet.jpg`. The preview renders use 64 transparent bounces (deep card stacks go black at Blender's default 8; not an asset issue).

## Known limits
* Gravel lenses are flat opaque patches with a hard outline (no alpha edge); they read best with the stones on top and on a dirt / grass ground.
* Grass cards are alpha-tested (hash or scissor); distant tufts will lose thin blades to mip filtering.
* P1 doc nit (not changed): `r1_profiles.json` `_about` says "+X = right when looking along +Z", but in glTF +X is left when looking along +Z.
