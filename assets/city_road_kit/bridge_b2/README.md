# city_bridge_b2: Nova Reach steel truss bridge B2 (deck, truss, taper, abutment, pier, police-block props)

Built Thu Nov 19 2026 ~10:18 PM (America/New_York). Blender 4.2.9 -> glTF 2.0 (separate .gltf + .bin + `textures/`), checked in Godot 4.6.3 (Compatibility renderer, strict back-face culling). Near-future look, mid-to-high poly, original English branding only (Nova Reach (no text or logos on the geometry; portal sign / banner are markers only); no real brands). Hand LODs, hand `_col` (doors included), `mk_*` markers, no lights or scripts inside the assets.

## What is here
- **Design (mine, original):** a through steel truss (Warren with verticals) carrying **4 x 3.5 m lanes + 2 x 2.5 m walkways = 19.0 m clear between the truss planes** (doc 02 s2.4 / 03 s3.5: "main bridge 19-20 m"); 20.04 m over the outside of the trusses. Truss planes at |x| 9.5-10.0 m, 6.3 m high (clear height under the sway girders 5.15 m), I-beam members, gusset plates with rivet heads, plan X-bracing, LED pendants. Deck surface = y 0 = the road-kit asphalt level, kerb / walk tops +0.15 m: **the deck is at street level, no approach ramps** (the docs name none), so every snap meets `city_road_kit` exactly.
- `city_bridge_b2_deck_8m`: 8 m deck module, bridge-wide: asphalt (4 lanes, double yellow centre, dashed lane lines, edge lines), gutters with drain grates and scuppers, kerb stones, 2 x 2.5 m paver walkways, W-beam guard rail between road and walk, pedestrian handrail on the truss side, expansion-joint fingers, cat-eye studs, under-deck steel (stringers, floor beams, bracing), cable tray. `snap_start` out -Z, `snap_end` out +Z, `mk_lane_*`, `mk_drain_*`.
- `city_bridge_b2_deck_8m_police`: the same deck module plus the heat-3 police-block slots (see Markers). One of the 6 modules of a span (the previews use module 4).
- `city_bridge_b2_truss_8m`: 8 m truss module (both trusses, a sway girder at v = 4, top X-bracing, 4 LED pendants `mk_light_lamp_1..4`, `mk_cam_1`). Sits on the same 8 m grid as the deck (place both at the same origin).
- `city_bridge_b2_truss_end_8m`: first / last module with the inclined end posts and the portal (portal plate + cyan light bar, `mk_portal_sign`, `mk_banner`, `mk_cam_1`). Its v = 0 end is the bridge end; rotate 180 deg about Y for the far end.
- `city_bridge_b2_taper_24m`: **22 m arterial -> 19 m deck** transition, 24 m long: carriageway lines shift 1.0 m inward, walks narrow 3.0 -> 2.5 m, the 2 m median ends in a nose at 10 m, the double yellow takes over. `snap_start` (v = 0) = the `snap_end` of `city_road_art_8m`; `snap_end` (v = 24) = the `snap_start` of `deck_8m` (rotate 180 deg about Y for the far bank).
- `city_bridge_b2_abutment`: concrete abutment at each bank (footing, stem, backwall, bearing seat with 6 bearings, wing walls with coping, pilasters, reveals, weeps), a service catwalk with grating and handrail plus a ladder (stash spots, on-foot escape route under the deck). `snap_deck`; origin on the bearing line; far end rotate 180 deg about Y.
- `city_bridge_b2_pier`: optional river pier (3 round columns, cap, ledge walkway) for a second span or a longer crossing; the 48 m single span does not need it.
- Props: `city_bridge_b2_barrier_block` (K-rail lane blocker with hazard panels and amber lamps), `city_bridge_b2_spike_strip` (3.5 m strip, 2 x 26 spikes), `city_bridge_b2_checkpoint_gate` (cabinet + light bar + 3.2 m boom as leaf node `arm`, pivot at the cabinet).
- `textures/`: **nothing new**. Byte-for-byte copies of the sets already handed off: `city_road_kit` (ct_asphalt and ct_pavers at 2048, held as agreed; ct_concrete 1024; ct_roadmark atlas), `city_atm` (ct_paint, ct_dark), `city_bank` (ct_nsigns with emissive, ct_ngoods). `tools/collect_textures.sh` copies them. CT_Paint is tinted to a steel green-blue with a base-colour factor (0.62, 0.78, 0.66); CT_RoadMark is alphaMode MASK (cutoff 0.5) like the road kit.
- Not modelled: vehicles / cruisers / officers (markers only), water, river banks, a retaining-wall geometry reuse (the abutment is self-contained and sits flush with the `retaining_walls` top level; its bank face is at +1.0 m from the bearing line).

10 glTF + .bin pairs, 23 textures, 27 previews (JPEG q88), about 13.3 MB.

## Numbers (Godot import counts; all LODs, every node)
| Asset | LOD0 / LOD1 / LOD2 tris | `_col` tris | Materials | Draws LOD0 (est) | Texture VRAM MB (unc / comp est) |
|---|---|---|---|---|---|
| city_bridge_b2_abutment | 1,708 / 264 / 48 | 60 | 2 (Concrete, Dark) | 2 | 33.6 / 8.4 |
| city_bridge_b2_barrier_block | 632 / 40 / - | 12 | 4 (Concrete, NGoods, NSigns, Dark) | 4 | 47.5 / 11.9 |
| city_bridge_b2_checkpoint_gate | 720 / 204 / - | 36 | 3 (NGoods, Dark, NSigns) | 6 | 30.8 / 7.7 |
| city_bridge_b2_deck_8m | 4,658 / 430 / 48 | 84 | 8 (Concrete, Paint, Asphalt, Pavers, Dark, RoadMark, NGoods, NSigns) | 8 | 159.4 / 39.8 |
| city_bridge_b2_deck_8m_police | 4,658 / 430 / 48 | 84 | 8 (Concrete, Paint, Asphalt, Pavers, Dark, RoadMark, NGoods, NSigns) | 8 | 159.4 / 39.8 |
| city_bridge_b2_pier | 2,052 / 396 / 48 | 60 | 2 (Concrete, Dark) | 2 | 33.6 / 8.4 |
| city_bridge_b2_spike_strip | 988 / 36 / - | 12 | 2 (NGoods, Dark) | 2 | 23.1 / 5.8 |
| city_bridge_b2_taper_24m | 2,410 / 682 / 48 | 72 | 4 (Asphalt, Concrete, Pavers, RoadMark) | 4 | 111.8 / 28.0 |
| city_bridge_b2_truss_8m | 4,660 / 556 / 132 | 132 | 3 (Paint, Dark, NSigns) | 3 | 41.2 / 10.3 |
| city_bridge_b2_truss_end_8m | 3,644 / 436 / 132 | 132 | 3 (Paint, Dark, NSigns) | 3 | 41.2 / 10.3 |

Per-asset VRAM counts shared textures once per asset; the whole folder is **159.4 MB uncompressed / 39.8 MB compressed est. (10.6% / 2.7% of the Low 1.5 GB budget)**. New in this folder: no new texture set (0 MB uncompressed new to the city). Every texture is a byte-for-byte copy from an earlier hand-off (road kit, ATM, bank); no new 2048 (the two 2048 sets, asphalt and pavers, are the road kit's held ones; Gamer imports with VRAM compression).

**Store totals vs doc budget (05_tech_and_budgets.md, Bridge (per 50 m span): 40-60k LOD0 / 15k LOD1 / 3k LOD2):**
- Shell + interior: **19,132 / 2,764 / 48** tris, 22 draws at LOD0 (est.).
- Fully dressed as in the previews (ONE 48 m span as in the previews: 5 deck_8m + 1 deck_8m_police + 4 truss_8m + 2 truss_end_8m, plus the heat-3 police-block props (2 barrier blocks, 1 spike strip, 1 checkpoint gate). Taper (x2), abutments (x2), approach decks and the optional pier sit outside the 50 m span the doc budgets and are not counted): **56,848 LOD0 / 5,996 LOD1**, about 82 draws at LOD0 / 66 at LOD1 without instancing. Target 40-60k LOD0 / 15k LOD1 / 3k LOD2 per 50 m span: **LOD0 inside the range, LOD1 inside the budget**.
- City-wide texture VRAM over all hand-offs: **436.2 MB uncompressed / 109.1 MB compressed est.** (plan target 200 / 60; the held pavers / brick / asphalt cuts are not applied).

## Conventions
+Y up, front = +Z, 1 unit = 1 m, 1.75 m adult. Nodes `<id>_LOD0/_LOD1/(_LOD2)`, `<id>_col` hidden via KHR_node_visibility (Godot: hidden MeshInstance + StaticBody3D / Concave); door leaves (and any other moving part) carry `<id>_<leaf>_col` parented to the leaf so collision moves with it. Interaction markers: +Z faces the player. Stand / seat markers (`mk_npc_*`, `mk_seat_*`, `mk_cook_*`): +Z = actor facing. `mk_prop_*`: +Z = the way the prop faces. Bridge frame: x = across, +Z = along the bridge, deck asphalt at y = 0, kerb / walk tops +0.15. Modules are 8 m (taper 24 m) on an 8 m grid with `snap_start` (out -Z) and `snap_end` (out +Z); symmetric about x = 0 so the far end is a 180 deg rotation about Y.

## Markers
Deck: `snap_start`, `snap_end`, `mk_lane_l1/l2` (+v-bound lanes, u < 0) and `mk_lane_r1/r2` (-v-bound lanes, u > 0) with the travel direction as marker +Z, `mk_drain_1/2`. `deck_8m_police`: `mk_prop_barrier_block_1/2` (inner lane closed, facing -Z = oncoming traffic from the near bank), `mk_prop_spike_strip_1` (outer lane), `mk_prop_checkpoint_gate_1` (boom across the outer lane from the kerb side), `mk_police_car_1/2` (angled cruisers behind the block), `mk_lane_open` (the open lane), `mk_checkpoint_stand`, `mk_officer_1/2`, `mk_roadblock_center`. Truss: `mk_light_lamp_1..4` (end module 1..2), `mk_cam_1`, `mk_portal_sign`, `mk_banner`. Taper: `snap_start`, `snap_end`, `mk_arterial_match`, `mk_deck_match`. Abutment / pier: `snap_deck`, `mk_bearing_line`, `mk_service_walkway_*`, `mk_stash_1/2`, `mk_ladder_bottom/top`, `mk_escape_route`, `mk_river_edge` (waterline y -9.5), `mk_cam_1`, `mk_light_u1/2`. Props: `mk_stand`, `mk_cover`, `mk_light` (barrier), `mk_trigger`, `mk_tyre_zone` (strip), `mk_hinge`, `mk_lock`, `mk_boom_closed` (gate). Every `mk_light_*` is a lamp mount: no light nodes are inside the assets.

## Day / night
Every material reads in full daylight (albedo / roughness / normal carry the look). The truss pendants use the CT_NSigns led_white swatch (emissive map: lit day and night; scale emission_energy_multiplier by day) and the portal light bar is led_cyan; the barrier lamps use led_amber, the gate cabinet light bar led_red + led_cyan. The assets contain no light nodes: put an OmniLight3D / SpotLight3D at every mk_light_* marker at dusk (previews do exactly that: lamps_dusk-style omni 2.6 energy / 12 m at each mk_light_lamp_*).

## Checks
- Godot 4.6.3 import of every file (`check_result.json`): meshes, nodes, markers, materials, `_col` bodies (incl. under-leaf bodies), culling.
- Strict back-face culling renders: 27 previews in `previews/` (span from the river side / above / on the deck / walkway, taper top-down and street, police block, truss close-up, under the deck, abutment, pier, catwalk, LOD1 / LOD2, prop sheet; day and dusk), each with the 1.75 m adult capsule and the road kit (arterial runs, taper, approach decks, sedan boxes).
- Winding check (`winding.json`): 10 / 10 pass.
- Rebuild (`rebuild_check.json`): two fresh builds and a build from the shipped tools are byte-identical on every file; the textures are byte-identical to the copies in `city_road_kit`, `city_atm` and `city_bank`.

## Rebuild
`sh tools/build_all.sh <out_dir>` (Blender 4.2.9 + Pillow), `sh tools/run_godot_checks.sh <handoff> <scratch> <out>`, `sh tools/run_previews.sh <handoff> <scratch> <out>`, `sh tools/rebuild_check.sh <handoff> <scratch> <out.json>`, `python3 tools/finalize_report.py <handoff>`. Textures: nothing is generated here; `tools/collect_textures.sh <dest> [handoff_root]` copies the reused sets (road kit, ATM, bank) byte for byte.
