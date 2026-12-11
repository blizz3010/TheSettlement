# Road plan (TASKS item 20: vehicles plus roads)

[Raid City index](../raid_city_design.md) · related: [2. World layout](../raid_city/02_world_layout.md) · [3. Vehicles](../raid_city/03_vehicles.md) §3.5 · [5. Tech](../raid_city/05_tech_and_budgets.md) · [7. Build plan](../raid_city/07_build_plan.md)

Status: **R1: paved spine on Relay Ridge ([§2.2.1](#221-r1-pr-1-relay-ridge-paved-spine-measured)), graded to ≤ 12% with no trail U-turns ([§2.2.2](#222-r1-grading-pr-spine--spawn-link-graded-u-turns-removed-measured)), D2 / D1 dirt roads from Artie's P1 pieces ([§2.2.3](#223-r1-dirt-pr-d2--d1-dirt-roads-measured)).** R0 (c)(d) measurements are in §7. The class / route / phase plan is unchanged (Ori's 14 defaults stand). Dec 7 2026.
Q21 combat is decided ([§4.8](../raid_city/04_systems_integration.md#48-combat-q21-decided)) and is not reopened here.

**Ask behind this doc.** Michael, Nov 16 via Ori: "roads on all the maps like going to the POI's etc" and "a variety, like some dirt roads to smaller POIs, guardrails, road signs, stop signs, traffic lights, etc."
Standing rule: map layouts leave room for vehicle-width roads to POIs.

**How to read it.** Numbers that come from the repo, the raid city docs or Artie's handoffs say where. Anything marked *estimate* is arithmetic from those numbers, not a measurement.
No frame time was measured for this doc. The box has no GPU, so real frame times need the min-spec machine ([5.6](../raid_city/05_tech_and_budgets.md)).
Open questions use the prefix **RQ** (road question) so they don't collide with Q1–Q23 in [8. Open questions](../raid_city/08_open_questions.md). Every one has a bolded default.

## 0. What exists today

| Thing | State | Where |
|---|---|---|
| Vehicle or road code | **None.** The player is a `CharacterBody3D` (walk 4.2, sprint 7.0 m/s) | `scripts/player.gd`, [3. Vehicles](../raid_city/03_vehicles.md) |
| Road art by Artie | **Built, not in the repo.** `city_road_kit` (15 pieces), `city_road_kit_v2` (22 pieces: crown, tapers, stop lines, dropped-kerb ramps, mixed junctions), `city_bridge_b2` (10 pieces incl. police-block props), `city_vehicles_v2`, `city_police_cruiser`, `city_street_retheme` | `/workspace/artie_handoff/` |
| Unique size of road kit v1 + v2 + B2 if imported once (shared textures deduplicated, previews and tools left out) | **about 12.5 MB** (7.5 MB textures, 4.9 MB meshes), no LFS needed (*estimate from file hashes*) | same |
| Texture cost of that kit | 111.8 MB uncompressed with mips, **28.0 MB VRAM-compressed estimate** for the road kit; 39.8 MB compressed estimate for kit + B2 together (shared sets counted once) | Artie `BUILD-REPORT.json` |
| Wild-map trails | `routes()` polylines in `relay_config.gd` and `cinder_config.gd`. 7 routes each, **about 1.7 km** each. Foot-trail checks only (grade sampled ±0.6 m, limit 0.7) | `raid/scripts/relay_generator.gd` `validate_travel_layout()` |
| Terrain along trails | **Not graded.** Only POI, spawn and extract pads are flattened (pad radius + 19 m blend). Terrain noise amplitude is 5.0 m (Relay) and 3.2 m (Cinder) | `height_at()` in `relay_generator.gd` |
| Day-night cycle | Exists **in the Settlement** (`DayNightCycle.add_to` in `settlement.gd`). Lamps follow it read-only: lamp glass 0.2 by day, 1.6 at night, dusk `OmniLight3D`s fade in. No raid map adds one yet; the city raid does ([7](../raid_city/07_build_plan.md) Phase 1) | `scripts/day_night_cycle.gd`, `scripts/night_hierarchy_v094.gd`, `raid/scripts/p2b_lamp_cycle.gd` |
| Engine | Godot 4.6.3, Compatibility renderer (pinned) | `tools/pinned-r8-runtime.json` |

Two facts from the engine docs shape the lighting section. In Compatibility, **Decal nodes are not supported** (Compatibility decal support merged upstream in Aug 2026 and ships with Godot 4.8, which we don't use), and **at most 8 omni lights affect one mesh by default** (`rendering/limits/opengl/max_lights_per_object`).

## 1. Road classes

Widths follow [3. Vehicles](../raid_city/03_vehicles.md) §3.5 and the pieces Artie has built. Sizes are for the **hover car** and the **ground vehicles** together.

### 1.1 Vehicle widths used for sizing

| Vehicle | Doc width (m) | Artie v2 measured (m, LOD0 bounds) | Length (m) |
|---|---|---|---|
| Scooter / motorcycle | 0.8 / 0.9 | 0.9 / 0.99 (handlebars) | 1.6 |
| Sedan / police cruiser | 1.9 | 1.89 / 1.90 | 4.76 / 4.89 |
| SUV | 2.0 | 2.14 | 4.92 |
| Box truck (van / light truck role) | 2.1–2.5 | 2.60 | 7.64 |
| **Hover car** | **2.2** | **2.48** | 4.66 |

The hover car is 0.28 m wider than the doc says. **Default:** keep lane widths as designed and use **2.5 m** as the hover car's routing width. It still clears a 3.5 m lane with 0.5 m each side.
A 2.6 m truck in a 3.25 m residential lane has only 0.33 m each side, so NPC trucks stay on arterials, highways and dirt (RQ10).

### 1.2 Class table

| Class | Cross-section | Clear width | Limit / design speed | Surface | Built by Artie? |
|---|---|---|---|---|---|
| **S0 Footpath** | 1.2–3 m | — | on foot | pavers, dirt | Existing Settlement paths; not for vehicles |
| **A1 Alley / service** | 1 × 3.5 m asphalt + 0.25 m flush edge strips | **4 m** | 10 m/s | asphalt, concrete valley | Yes (`city_road_alley_8m`) |
| **A2 Residential** | 2 × 3.25 m + 2 × (0.25 kerb + 1.75 walk) | **10.5 m** (doc says ~11) | 30 km/h (8 m/s) | crowned asphalt | Yes (v1 + v2 crown) |
| **A3 Arterial** | 2 × 2 × 3.5 m, 2 m median, 2 × 3 m walks | **22 m** | 50 km/h (14 m/s) | crowned asphalt | Yes (v1 + v2 crown) |
| **H1 Highway** | 2 + 2 × 3.75 m, 2 × 2.5 m shoulder, 1 m central barrier | **21 m** | 100 km/h (28 m/s) | asphalt, rumble strips | **No** |
| **D2 Dirt road** | 2 × 3 m surface, 1 m graded verge each side | surface **6 m**, graded corridor **8 m** | 15 m/s design | packed earth, ruts, gravel | **No** (only the texture look exists as the trail tint) |
| **D1 Dirt track** | 1 × 3 m surface, 0.5 m verge each side, passing bay every 80–120 m (6 m wide, 12 m long) | surface **3 m** (4 m with verges) | 10 m/s design | packed earth, ruts | **No** |
| **B-main Main bridge** | 4 × 3.5 m + 2 × 2.5 m walkways | **19 m** | as arterial | steel truss deck (B2) | Yes (B2, 19.0 m, 48 m span) |
| **B-old Old bridge** | 2 × 3.5 m + 2 m walkway | **~10 m** | 30 km/h | concrete | No (B3 concrete span, B1 suspension are on the asset list) |
| **X1 Hover slipway** | one 12 m wide ramp cut through a river embankment, ≤ 12% grade | 12 m | 20 m/s | concrete | No (new, see RQ5) |

Why the dirt numbers: the existing trail corridor is already 8 m wide in code (`reserved()` keeps trees and rocks 4 m from the trail centre), so D2 fits the same footprint with no change to prop clearance. D1 fits inside it with room to spare.

**Lane geometry (for the lane splines).** Lane centres measured from the road centreline: residential ±1.625 m; arterial ±2.75 and ±6.25 m; highway ±2.375 and ±6.125 m measured from the barrier's centre; D2 ±1.5 m; D1 and alley 0 m.
Traffic is **right-hand** (RQ2).

**Corners and turning.** Artie's junctions use 2 m kerb radii (residential) and 3 m (arterial). A 7.64 m box truck turning in a 10.5 m residential junction will swing wide. A swept-path check is part of Phase R2; the default is that NPC trucks don't use residential junctions.

**Slopes.** The city is flat (kit height 0, kerbs +0.15 m). Defaults for the region: highway ≤ 6%, D2 ≤ 12%, D1 ≤ 12%, with 2% cross-slope.

## 2. Route network

The Settlement is reached by ship, so "Settlement hub to POIs" is three connected pieces: the hub's own walking spine, the ship, and the road network of whichever map the ship lands on.

### 2.1 Settlement hub (vehicle-ready, not drivable)

What is in the code today (all pedestrian scale):

| Element | Size | Source |
|---|---|---|
| Plaza paving | disc, radius 10 m, at the origin | `scripts/settlement.gd` |
| North spur to Town Hall | 7 m × 18 m (z −21 to −3); Town Hall anchor (0, 0, −23) | `settlement.gd`, `town_hall_geometry.gd` |
| West route | 24 m × 5 m (x −24 to 0) | `settlement.gd` |
| Ship connector | 2.2 m then 3.2 m wide, (5.2, 7.8) → (11, 10) → (22, 10) → (22, 2.8) | `scripts/launchpad_ship.gd` |
| Ship pad and ramp | pad centre (22, −16), radius 7.9 m; ramp reserve x 19.9–24.1, z −9 to 11.7 | `launchpad_ship.gd` |
| Hard limits | dome radius 64.85 m; map survey assumes a 108 m production ground | `settlement_envelope.gd`, `settlement_map.gd` |
| Reserved | home plot at (−26, 3, 13), 8 m wide (12 m expanded), three preserved sites at z 29.5–41.5, inn terrace (−9, 43.2, 18, 17) | `plot_layout.gd`, `settlement_envelope.gd` |

**Plan.** The Settlement stays pedestrian ([2.2](../raid_city/02_world_layout.md): home base "unchanged"). Vehicles deploy from the briefcase after the drop, not in the dome (RQ9).
The garage station (build Phase 2, [7](../raid_city/07_build_plan.md)) needs a **vehicle-width apron**: a 4 m service lane from the plaza plus a 10 m × 6 m bay, with 0.5 m clearance around a 2.5 m hover car.
**Candidate site: the east yard**, roughly x 30–50, z 4–24. It is clear of the ship ramp (x ≤ 24.1), the supplies counter (30, 34) and the preserved sites (z ≥ 29.5), and sits inside the dome (radius 64.85 m at x = 50 leaves |z| up to ~41 m).
This is read from constants only. **It still needs a top-down overlay check against the live scene** (Phase R0), because trees, rocks and the lake aren't in the constants.

### 2.2 Wild maps (Relay Ridge, Cinder Basin): "roads to the POIs"

Both maps are 384 m squares with a 292 m play area (`HALF_SIZE 192`, `PLAY_HALF 146`). Checked against the committed `routes()`:

| | Relay Ridge | Cinder Basin |
|---|---|---|
| Routes | 7, total **1,725 m** | 7, total **1,728 m** |
| Corners ≥ 45° | 17 | 11 |
| Corners ≥ 150° (effectively U-turns) | **4** (151°, 156°, 164°, 180°): out-and-back spurs to the substation, weather station and yard | **0** (largest turn 93°) |
| Shortest leg | 22 m (a dead-end leg to an extract) | 27 m |
| POIs | camp, substation, relay, bunker (Research Annex), yard, weather | caravan, glasskiln, helion, obsidian, sump, cistern |

**Class assignment (default).** D2 for the spawn-to-extract spine and the cross links (Relay routes 0–3 = 1,207 m; Cinder routes 0–3 = 1,196 m). D1 for the second approaches and single-POI spurs (Relay routes 4–6 = 517 m; Cinder routes 4–6 = 532 m).

**Corner fillets fit without moving a single waypoint.** A centreline fillet of R = 12 m (D2) needs a tangent length of 12·tan(θ/2); I checked this against every consecutive corner pair on every route. All corners under 140° fit (two 90° corners on a 27 m leg need 24 m of tangent). Cinder also fits at R = 14 m.
The four Relay near-U-turns can't be filleted. They become **turnaround loops on the POI pads**, which are already flattened and have radius 15–21 m. A 24 m turnaround circle fits the smallest (camp, r = 15 m).

**What has to change for vehicles later** (all additive; none of it is in this PR):

1. A road-layout validator that samples the **full corridor width** (±4 m, not ±0.6 m) and fails above 12% grade, not 70%.
2. Corridor grading: blend terrain height to a smoothed longitudinal profile inside the 8 m corridor (the same idea `height_at()` already uses for pads). Without it, raw noise reaches grades of about 0.3–0.4 across a trail (*estimate: amplitude 5 m × 2π × frequency 0.012*).
3. Centreline fillets and pad turnarounds, then foliage and rock placement recomputed from the filleted spline instead of the polyline.
4. The road ribbon mesh and PBR (§3).

Steps 2–3 move terrain and props, so Relay and Cinder seeds, matrices and screenshots must be re-baselined. That is its own review PR (RQ1).

**Speed caveat.** The play area is 292 m wide. At sedan cruise (30 m/s) a vehicle crosses it in about 10 s, and all 1.7 km of trail takes about a minute. Default: **no vehicles in the existing wild raids for v1** (RQ1). The corridors are built vehicle-ready so we never have to re-lay them.

#### 2.2.1 R1 PR 1: Relay Ridge paved spine (measured)

Code: `raid/scripts/road_wild.gd` (built from `raid_world.gd` after the terrain), test `raid/tests/test_road_wild.gd` (in the suite), bench and shots `raid/tests/road_r1_bench.gd` (manual). Sheets and bench JSON: `raid/screenshots/road_r1/r1_spine_*`.

- **Roads.** `spine` runs extraction 0 (-124,-120) → (-132,-58) → (-120,18) → (-120,100) → junction (-90,100) → (0,112) → (76,78) → extraction 1 (126,92), 459 m. `spawn_link` runs spawn (-122,118) → the junction, 33 m. Every leg is an existing `routes()` segment.
- **Cross-section.** Kit residential carriageway, 2 × 3.22 m = 6.44 m (CT_Asphalt), centre dash and both edge lines (CT_RoadMark), no marks within 6 m of the junction. Ends trimmed 6 m (extracts) / 4 m (spawn) into the pads.
- **Corners.** Centreline fillets R = 15 m, none clamped. Turns: 16°, 9°, 90°, 8°, 32°, 40°. No U-turns on the spine (the 4 trail U-turns are on spurs, see below).
- **Draped, not graded (RQ1).** The ribbon follows the terrain triangles +6 cm (LOD1 +12 cm). The test checks every LOD0 vertex is 5–6 cm over the exact terrain triangle. The spine is far over the 12% limit in places (max 31% over 4 m, 27.9% of samples over 12%). The spawn link is fine (max 9%). Grading is the separate re-layout PR.
- **Props.** Along the legs the trail reserve already clears the carriageway. On fillets the road leaves the trail line by up to ~4.4 m, so `reserved()` now also keeps props ≥ 0.5 m off the asphalt. Measured edge clearance: trees 2.9 m, rocks 2.0 m, shrubs 0.8 m, grass 0.9 m. Footprints: ≥ 8.5 m from every POI box.
- **Batching (R0).** There are 63 pieces of 8 m with LOD0/LOD1, merged into 32 m cells. LOD0 surfaces go from 124 to 34, and none cast shadows. LOD0 is 10,704 triangles. LOD ranges are 0–70 m and 70 m+. The source pieces are freed.
- **Visual only.** No collider: the player walks on the terrain collider 6 cm below.
- **Report-only layout validator (`validate_layout`).** Relay has 7 routes, 1,725 m, 17 corners ≥ 45°, and U-turns of 150.6°, 180°, 155.8° and 164.4°. Max full-corridor (±4 m) grade is 0.369, with 26.6% of samples over 12%. Cinder has no U-turns, max 0.272, and 6.6% over 12%.

**llvmpipe bench** (R0 method: 1280×720, the scene's own sun and shadows, median of 40 frames × 3 rounds, alternating). "Before" is the same build with `Roads` hidden. Relative numbers only:

| View | ms before → after | draw calls | primitives |
|---|---|---|---|
| overhead_map (whole map) | 169.3 → 168.3 | 545 → 562 | 115,958 → 116,946 |
| ground_spawn | 573.2 → 580.9 (+1.3%) | 1,171 → 1,184 | 1,253,623 → 1,256,541 |
| ground_corner (road fills the right half) | 208.0 → 243.1 (+17%) | 298 → 307 | 381,725 → 385,035 |
| ground_east | 447.3 → 468.8 (+4.8%) | 651 → 661 | 917,125 → 919,421 |

The draw cost is +9 to +17 per frame. The ground_corner rise is mostly fill: textured PBR asphalt covers half the screen, and llvmpipe shades it on the CPU. Recheck on min-spec before reading it as a GPU cost.

#### 2.2.2 R1 grading PR: spine + spawn link graded, U-turns removed (measured)

- **Grading** (`road_wild.grade_plan` / `graded_height`, hooked into `relay_generator.height_at`, so the terrain mesh, the collider, props and POIs all see the same ground):
  - Each road gets a longitudinal profile with slope ≤ 9%. It is the average of the two 9%-Lipschitz envelopes of the smoothed natural height, clamped to the pad heights, and the spine is held at the spawn junction within reach of the spawn link.
  - Across the carriageway plus a 1 m verge, the terrain is that profile, so the road is flat across. It then blends back to natural ground over a shoulder of 4 m + 4 m per metre of cut/fill.
  - POI pads (inside r − 2 m) and the spawn/extraction cores (6 m) are not regraded. Terrain away from the corridors is bit-identical.
- **Before → after** (shipped seed):

| | before (main 208f524, draped) | after |
|---|---|---|
| spine max grade over 4 m | 0.314 | **0.091** |
| spine samples over 12% | 27.9% | **0%** |
| spawn link max grade | 0.092 | 0.045 |
| cross grade, spine | 0.199 | 0.017 |
| trail U-turns (≥ 150°) | 4 | **0** |
| smallest fillet an off-pad trail corner fits | 2.8 m | **24 m** (asserted ≥ 12 m, RQ7) |
| spine fillet radius | 15 m | 15 m |

- **Earthworks.** Max cut/fill is 1.62 m, at (−128, −91) on the south leg. About 11,400 m² of terrain is touched. The steepest terrain triangle near the roads is 0.615 (the trail limit is 0.7), up from 0.503 for the same area ungraded; that's the shoulders.
- **Matrix seeds.** Graded spine ≤ 9.2% on seeds 0, 1, 241108 and 2147483647, plus the sparse amplitude-12 fixture (seed 42), all asserted. On the dense amplitude-12 "unsafe" fixture (seed 7) the link reaches 12.5%. That fixture is expected not-ready anyway, and the travel-layout verdicts are unchanged on all six.
- **U-turns.** The old trails doubled back at the spawn junction (150.6°), the substation spur (180°), the weather junction (155.8°) and the yard junction (164.4°). `routes()` now splits those into separate routes over the same segments (11 routes), with three short chords: spawn → (−120,100), (−115,−40) → (−100,−62), and (117,78) → extraction 1, +61 m in total. Every through path now turns gently, and the substation spur ends on its pad (r 18) for a turnaround.
- **Edge lines.** `EDGE_V` sampled the drain-grate rows of the CT_RoadMark atlas (v 0.875–0.953). It now samples `solid_white` (rows 622–654 of 1024, v 0.609–0.637). The kit's solid line has painted wear gaps by design.
- **Cost.**
  - Draw calls are unchanged (the same 34 road chunks; terrain chunk count unchanged).
  - Frame time on llvmpipe is within noise (`r1_grade_bench.json`).
  - Headless scene ready goes from about 5.3 s to about 7.3 s, because `height_at` costs about 16 µs instead of 9 µs inside road cells.

#### 2.2.3 R1 dirt PR: D2 / D1 dirt roads (measured)

- **Pieces.** Artie's 14 P1 roadside pieces live in `assets/city_road_kit/r1_roadside/` (glTF texture URIs point at `../textures/`, so the three kit sets are not duplicated; 9 new textures: CT_Dirt_Relay, CT_Gravel, CT_VergeGrass). Imported in a scratch project. P2 props and P3 verge dressing are left for a later PR (that one uses `p3/p2_revisions/r1_guardrail_timber_4m` and its endpost, not the P2 timber rail).
- **Network** (`road_wild.spec_for`, class `dirt`, same `grade_plan` / validators as the paved roads):
  - `d2_east` (D2, 6 m + 1 m gravel verges, 283 m): a paved-to-dirt **T** on the spine at (−120, 18) (last 14 m along the spine normal), east 4 m off the West Substation pad, a dirt **Y** at (−8, 20), then east and south to the Research Annex and a **24 m pad turnaround** at (100, −56) (bunker footprint 7 m away).
  - `d2_relay` (D2, 21 m): the Y's south arm, ending on the Relay Tower pad.
  - `d1_weather` (D1, 3 m, 92 m): E0 pad to the Weather Station pad, **passing bay** on the long first leg (s 16–28 m, right side).
  - The spine's last 12 m into the E0 pad break up into dirt (`r1_dirt_to_paved_8m` + a D2 fade): the only place the paved road ends.
  - Medium POIs (r 21): relay and bunker by D2, the yard is already on the spine. Small POIs: weather by D1; camp (3 m from the spine) and substation (4 m from the D2) need no spur. The turnaround sits at the D2's dead end by the Annex, not on the camp pad: the camp has no spur.
- **Placement.** 4 m runs (D2 a/b/c, D1 a/b) bent along the filleted centreline, stretched 0.982–1.002 to fill each gap exactly; a fade with its flat end on every junction snap, the turnaround entry and each road end; T bent with the spine, Y and turnaround rigid. Every vertex is moved to `mesh_height + y + lift` (dirt lift 0.11 m so the −0.10 rut floors stay over the terrain; T asphalt 0.075 ramping to 0.11 on the arm; transition 0.06 → 0.11). Snaps: 178 paired, worst 2 µm; the only free snaps are the 5 road ends. Gravel shoulders: both sides of the spine for 16 m each side of the T and past the paved end (24). Edge skirts: where the ribbon edge stands > 0.10 m over the terrain 0.5 m out (1 on the shipped seed).
- **Grading.** Same `graded_height`: profile ≤ 9%, corridor flat, shoulders back to the natural ground. Changes: a road ending on any earlier road (spine T, the Y) meets that road's lookup profile; junction bounds use the branch length off the pads and yield to the anchors; a turnaround disc is a flat core of r 12 + 1 m whose shoulder is sized from the worst cut / fill around its rim (the Annex disc stands 2.5 m above the ground on its east side; sized from the road end alone, the trail across it hit 0.77 and the `adjacent_seed` matrix case caught it); the softmin measures distance past each segment's core (identical to before where the cores are equal). Results (shipped seed): d2_east 0.099, d2_relay 0.102, d1_weather 0.093 max grade over 4 m; spine 0.091 → 0.097 (T blend); fillets R 12 m (dirt) / 15 m (paved); max cut / fill 3.37 m at (−31.5, 24.4) where the D2 crosses the ridge flank (was 1.62 m); ~21,500 m² touched (was ~11,400). Matrix seeds 0, 1, 241108, 2147483647 and 42 pass for all five roads.
- **Batching.** One `road_batch.merge` for ribbon + dirt: 445 → 89 LOD0 surfaces, 72 chunks. CT_Dirt_Relay, CT_Gravel and CT_VergeGrass join the no-shadow list (flat on the ground); only the pieces' stones / boulders (CT_Concrete) cast (16 chunks). `mat_key` now includes `vertex_color_use_as_albedo`, so Artie's CT_Asphalt / CT_RoadMark copies (vertex colour on) don't merge into the kit's ribbon surfaces.
- **Size.** LOD0 302,487 tris (ribbon 10,356 + dirt 292,131), LOD1 dirt 16,980; LOD0 only within 70 m. Repo +9.0 MB (pieces 2.5 MB, textures 5.2 MB, sheets 1.4 MB). VRAM: imported textures 18.3 MB (VRAM-compressed with mips; Artie's estimate 25.3 MB; plan budget ≤ 40 MB).
- **Ready time** (headless, 5 loads, median): main 03b751c 5.0 s today (7.3 s in the grading PR run, busier box) → this PR **2.1 s** with the height cache; 18.9 s with it switched off (the draping reads ~300k terrain heights).
- **Frame time** (R0 method: 1280×720, scene sun + shadows, median of 40 frames × 3 rounds, `Roads` hidden vs shown in the same run; llvmpipe, relative only; the two runs had different box load, so compare the roads cost columns, not absolute ms). `raid/tests/road_r1_bench.gd`, JSON `raid/screenshots/road_r1/r1_dirt_bench.json`.

| view | main: hidden → shown (roads cost) | this PR: hidden → shown (roads cost) | roads draws main → PR | roads primitives main → PR |
|---|---|---|---|---|
| ground_corner | 194.4 → 200.7 ms (**+6.3**, +3%) | 189.4 → 194.4 ms (**+5.0**, +3%) | 9 → 10 | 3,310 → 5,670 |
| ground_d1_bay | 407.5 → 409.3 ms (**+1.8**, +0%) | 389.1 → 425.2 ms (**+36.1**, +9%) | 21 → 72 | 2,748 → 83,436 |
| ground_d2_west | 520.3 → 525.7 ms (**+5.3**, +1%) | 481.7 → 519.4 ms (**+37.6**, +8%) | 5 → 33 | 248 → 63,574 |
| ground_east | 399.7 → 423.8 ms (**+24.0**, +6%) | 348.0 → 371.2 ms (**+23.2**, +7%) | 10 → 11 | 2,296 → 3,046 |
| ground_spawn | 543.1 → 541.8 ms (**-1.3**, -0%) | 479.2 → 507.5 ms (**+28.3**, +6%) | 13 → 44 | 2,918 → 17,434 |
| ground_t | 164.5 → 170.6 ms (**+6.1**, +4%) | 158.7 → 208.3 ms (**+49.7**, +31%) | 6 → 22 | 2,112 → 71,079 |
| ground_y | 409.6 → 410.1 ms (**+0.5**, +0%) | 383.0 → 438.3 ms (**+55.3**, +14%) | 2 → 35 | 120 → 102,890 |
| overhead_map | 162.6 → 160.3 ms (**-2.3**, -1%) | 126.3 → 140.4 ms (**+14.0**, +11%) | 17 → 58 | 988 → 17,864 |

  The dirt costs +5 to +14% where it fills the view, and **+31% at ground_t** (standing at the T, 71k road primitives on screen: the D2 runs' rut geometry plus the T apron and shoulders). Draws stay small (≤ 72 road draws in any view) because of the batching; the cost is triangles and fill, not draw calls. See the §7 backlog.
- **Dirt tint.** `#88816b` reads too pale: a washed cream next to the light-green terrain, and it disappears into the trail tint from overhead. `r1_dirt_tint_compare.jpg` shows albedo × 0.78 with a slight warm shift (≈ `#6a624b`), which sits better. Not applied: Artie's or Ori's call.
- **Sheets** (`raid/screenshots/road_r1/`): `r1_dirt_overhead_before_after.jpg`, `_2`, `r1_dirt_ground_before_after.jpg`, `_2`, `r1_dirt_junction_closeup_before_after.jpg` (paved-to-dirt T), `r1_dirt_transition_closeup_before_after.jpg`, `r1_dirt_tint_compare.jpg`, `r1_dirt_bench.json`.

#### 2.2.4 R1 props PR: P2 roadside props and P3 verge dressing (measured)

- **Pieces.** Artie's P2 set (22 pieces; his P2 timber rail is not used) and P3 set (11 pieces) plus `p3/p2_revisions/r1_guardrail_timber_4m` and `r1_guardrail_timber_endpost` live in `assets/city_road_kit/r1_roadside/p2/`, `p3/` and `p3/p2_revisions/` (glTF texture URIs point at the shared `../../textures/`); 16 new textures. Imported in a scratch project, never in the worktree. Previews and check files stay in `artie_handoff`. Orientation, as the READMEs give it: signs face +Z with the plate bottom at 2.10 m; W-beam rails face -X, posts at z = 0 and 2; culvert face along +Z.
- **Placement** (`raid/scripts/road_props.gd`, deterministic, no RNG state: integer hashes of the station). Pieces are draped with `road_wild._drape` (every vertex on the terrain triangles) and merged per 32 m cell by `road_batch.merge` under their own `Roadside` node (a sibling of `Roads`, so the bench can toggle them on their own). Visual only, no colliders. Defaults (all constants at the top of the file):
  - **Guardrails** where the terrain 6 m beyond the graded corridor is >= 1.0 m below the road edge (`RAIL_DROP`), over >= 12 m (`RAIL_MIN_RUN`), gaps <= 8 m bridged, rail line 0.6 m outside the corridor edge. Paved: flared terminals (4 m each end) + W-beam modules. Dirt: the revised timber modules + timber end posts. Found: spine west leg, left side, s 78-102 (max drop 1.5 m, 6 W-beam + 2 terminals); `d2_east`, right side, s 85-121 (max drop 1.63 m, 9 timber + 2 end posts).
  - **Culverts**: placed in the props PR at 3 spine / D1 sags, **dropped in the perf pass** (§2.2.5): the headwalls stood on open grass with no ditch or road over them and read as floating. The asset stays in the tree, unused.
  - **Cattle grid** across `d2_east` at s 24 from the turnaround disc centre (the compound boundary at the bunker turnaround, 12 m past the disc rim). The props PR placed the 4.6 m P2 grid there (not spanning the 6 m D2); the perf pass replaces it with Artie's 6 m D2 grid (`r1_cattle_grid_6m4`, §2.2.5). The P2 grid stays for D1 / narrow tracks (not placed today).
  - **Signs** (pole 0.9 m outside the corridor edge, face turned to the approaching traffic): junction warning 30 m before the spawn junction on both spine legs and on the spawn link; at the T, junction warning 32 m out on both spine legs and a yield on the D2 arm 24 m before it; at the Y, junction warning 26 m out on each arm; curve warning (paved) or chevron (dirt) 22 m before and after every curve tighter than R 20 m, on the outside of the curve; a timber pointer post at the nearest road to each of the 6 POIs (camp, substation, relay, bunker, yard, weather). 24 signs.
  - **Delineators** every 8 m on the outside of paved curves tighter than R 30 m: 5.
  - **Verge dressing** (alpha scissor, no shadows): edge crumble decals on 80% of the 2 m slots along the paved asphalt edge (skipped within 12 m of a junction and over the gravel shoulders; 298); gravel scatter strips on 45% of the 4 m dirt-verge slots (carriageway edge + 0.3 m, so they never overlap the dirt surface; 76); grass edge strips on 30% and tufts on 15% of the 4 m / 2 m slots outside the corridor (185). *(Densities, LOD / cull distances and shadow receive were changed in the perf pass, §2.2.5; the numbers in this bullet are the props PR's.)*
  - Total **611 pieces**: 52 structure, 559 dressing.
- **Validators** (`road_props.validate`, asserted in `test_road_props`, 118 checks): no prop vertex on a carriageway (the cattle grid is a crossing and is exempt; crumble decals may reach <= 0.15 m into the asphalt edge by design; worst measured overlap 0.00 m); every standing prop (rails, signs, delineators, culvert) keeps >= 0.30 m clear of the carriageway edge (min measured 0.49 m: a timber pointer post); two layouts are identical. The test also checks that the P3 alpha pieces use alpha scissor, the timber rail comes from `p2_revisions`, each rail run is capped at both ends and chained every 4 m on a drop-off side, every POI has a post, every junction a sign, the source pieces are freed after the merge, and the dressing chunks end at the cull distance.
- **Batching and culling.** 140 LOD0 surfaces in 122 chunks. LOD0 996,849 tris built (dressing 909k, structure 87k), LOD1 400,133; LOD0 only within 70 m. **The dressing chunks are hidden past 150 m** (`DRESS_CULL`); the structure is never culled. The 330 m `overhead_map` review view therefore shows the structure but no dressing. Before thinning the grass edge (45% -> 30%) and the gravel strips (75% -> 45%) the scene had 1.45M LOD0 tris. CT_GrassCards and CT_EdgeCrumble join the no-shadow list.
- **Size.** Repo +9.2 MB in blobs (pieces 3.6 MB, textures 6.0 MB), no LFS, plus the sheets. VRAM: the 16 new textures import lossless without mipmaps (the scratch import's defaults, as the dirt textures): 12.2 MB of `.ctex`, **78 MB** resident as RGBA8 (the two 2048x1024 alpha atlases are 16 MB of it, the 2048x2048 sign atlas 16 MB). Imported VRAM-compressed with mipmaps it would be **about 26 MB** (1 byte per pixel + a third for mips; plan budget <= 40 MB for new sets). The import mode is still to be decided with Artie / Ori before the perf pass.
- **Frame time** (R0 method, `road_r1_bench.gd` with `R1_TOGGLE=roadside`: `Roadside` hidden then shown in the same run, so the box load cancels; 1280x720, scene sun + shadows, median of 40 frames x 3 rounds; llvmpipe, relative only). Main (8f34ea9) has no `Roadside` node: its two columns are two identical runs, i.e. the noise floor. That floor is not small (ground_east 692 / 547 ms), so compare the within-run cost, not main against the PR in absolute ms. `raid/screenshots/road_r1/r1_props_bench.json`.

| view | main 8f34ea9, run A / run B | this PR: props hidden -> shown (props cost) | draws | primitives |
|---|---|---|---|---|
| closeup_verge | 231.7 / 243.7 ms | 250.4 -> 326.4 ms (**+76.0**, +30%) | 364 -> 432 | 469,835 -> 685,192 |
| ground_rail_spine | 254.0 / 240.1 ms | 210.9 -> 267.2 ms (**+56.3**, +27%) | 377 -> 448 | 355,568 -> 589,566 |
| ground_corner | 211.6 / 211.5 ms | 183.9 -> 213.2 ms (**+29.3**, +16%) | 308 -> 376 | 387,043 -> 539,457 |
| ground_east | 692.0 / 547.0 ms | 392.1 -> 457.5 ms (**+65.3**, +17%) | 658 -> 701 | 908,232 -> 1,004,868 |
| ground_t | 270.7 / 277.7 ms | 208.6 -> 243.7 ms (**+35.1**, +17%) | 180 -> 212 | 413,312 -> 615,273 |
| ground_timber_rail | 482.3 / 541.2 ms | 476.3 -> 548.6 ms (**+72.4**, +15%) | 772 -> 839 | 1,176,559 -> 1,522,821 |
| ground_spawn | 561.9 / 568.2 ms | 481.1 -> 543.4 ms (**+62.2**, +13%) | 1,202 -> 1,349 | 1,244,107 -> 1,500,233 |
| ground_sign_junction | 276.3 / 269.9 ms | 157.5 -> 177.8 ms (**+20.3**, +13%) | 126 -> 158 | 163,785 -> 246,213 |
| overhead_map | 155.6 / 156.6 ms | 137.7 -> 158.3 ms (**+20.7**, +15%) | 604 -> 676 | 133,902 -> 166,431 |

  The props cost **+13% to +30%** on llvmpipe in every view, on top of the roads. That is the honest number, and it is more than the dirt PR (+5 to +14%). The cost is mostly the dressing's alpha-scissor cards (closeup_verge, ground_rail_spine) and, in the overhead view where the dressing is culled, ~70 extra structure draws. Not tuned here: the perf pass is next (see the §7 backlog row).
- **Sheets** (`raid/screenshots/road_r1/`, left main 8f34ea9, right this PR): `r1_props_overhead_before_after.jpg`, `_2`, `r1_props_ground_before_after.jpg`, `_2`, `r1_props_rail_closeup_before_after.jpg` (W-beam + terminal, timber + end post), `r1_props_sign_closeup_before_after.jpg`, `r1_props_crossings_before_after.jpg` (culvert, cattle grid), `r1_props_verge_before_after.jpg`, `r1_props_bench.json`.

#### 2.2.5 R1 perf pass: textures, dressing, T, corner, culvert, cattle grid v2 (measured)

**How it is measured.** `raid/tests/road_perf_bench.gd` (manual, not in the suite): the real Relay Ridge scene, 1280x720, the scene sun and shadows, median of 20 frames x 3 rounds, states hidden / shown alternating inside every round (the R0 method), llvmpipe on Xvfb. **Primary metric: CPU ms per frame** (process user + system over all threads, from `/proc`): llvmpipe rasterises on worker threads, so this is the work done, and it does not move when other jobs share the box. **Wall ms is reported next to it but is not usable as a ratio here**: with the box shared it was bimodal for the same state (ground_corner "all": 227 / 230 / 269 / 385 / 387 / 403 ms inside one run, while its CPU ms stayed within 1,359 - 1,423). Noise floor of the CPU metric: the same hidden state (ground_rail_spine, `noroadside`) measured in eight separate runs gave 1,169 - 1,244, i.e. about +-3%, and within one run the rounds agree to ~1%; treat differences under ~4% between runs as noise. All numbers are relative to llvmpipe; draws and primitives are the engine counters.

**llvmpipe decodes S3TC / BPTC in software.** VRAM-compressed textures therefore cost more CPU on this box than the lossless ones they replace, and a real GPU does the opposite (less bandwidth, faster fetch). The shipping choice is compressed + mipmaps (Ori approved). To keep that artefact out of the comparison every table has a third column: **PR with the old lossless imports** (the same PR head in a second tree whose 25 `.import` files are main's). "Props cost" = all / props hidden; "total" = whole-frame CPU ms.

| view | props cost, main d3a8812 | props cost, PR (shipped, compressed) | props cost, PR (textures lossless) | total CPU ms: main -> PR shipped -> PR lossless |
|---|---|---|---|---|
| closeup_verge | +27.6% | **+2.7%** | +2.3% | 1750 -> 1458 -> 1417 (-16.7% / -19.0%) |
| ground_rail_spine | +36.8% | **+13.7%** | +8.0% | 1608 -> 1330 -> 1276 (-17.3% / -20.7%) |
| ground_corner | +23.4% | +5.8% | +4.6% | 1402 -> 1168 -> 1165 (-16.7% / -16.9%) |
| ground_east | +14.9% | +5.0% | +2.8% | 2702 -> 2426 -> 2454 (-10.2% / -9.2%) |
| ground_t | +24.8% | +5.2% | +4.9% | 1511 -> 1466 -> 1308 (-3.0% / -13.4%) |
| ground_timber_rail | +13.4% | +4.8% | +3.8% | 3068 -> 2856 -> 2720 (-6.9% / -11.3%) |
| ground_spawn | +11.2% | +2.9% | +2.6% | 3162 -> 2864 -> 2882 (-9.5% / -8.9%) |
| ground_sign_junction | +16.9% | +3.5% | +3.2% | 1140 -> 1073 -> 997 (-5.9% / -12.6%) |
| overhead_map | +5.1% | +3.1% | +2.9% | 958 -> 986 -> 942 (+3.0% / -1.6%) |

Worst-case props cost went from +36.8% (ground_rail_spine; +27.6% at closeup_verge) to **+13.7% / +2.7%**, under the +15% target everywhere. The remainder at ground_rail_spine is split between the rails and signs (hiding the structure: -86 CPU ms, ~6.5%: fill of the foreground W-beam, i.e. galvanised-steel / timber shading, not triangles or shadow casting: `nocast` saved 9 ms) and the verge crumble / grass (about 98 ms). Wall ms for the same views (all / props hidden): main 329 / 235 (verge), 266 / 200 (rail spine), 238 / 197 (corner), 249 / 194 (T); PR 238 / 232, 203 / 188, 193 / 192, 226 / 217 (single-run medians; treat as indicative given the bimodal wall time above). Draws main -> PR: 473 -> 403 (verge), 502 -> 427 (rail spine), 244 -> 200 (T), 676 -> 669 (overhead). Full per-state data: `raid/screenshots/road_r1/r1_perf_bench.json`, and the probe runs behind the attribution below in `r1_perf_attribution.json`.

**Per-change attribution** (CPU ms; same-run state hides):
- *Dressing before the pass* (main d3a8812, verge / rail spine): 283 / 336 ms of the 283 / 382 ms the roadside cost. The grass cards alone: 221 / 268 ms (`r1_grass_edge_4m` is 3,840 LOD0 tris per 4 m, a tuft 1,440, both alpha-scissor); gravel 28 / 24; crumble 6-58; the structure (rails, signs) 0 / 109.
- *No shadow receive on the dressing* (per-fragment cascade lookup, `disable_receive_shadows` on a duplicate material per source material): 78 / 174 ms of that, measured in the baseline run before anything else changed. Also set on the structure (rails / signs / grid), which still casts.
- *Density and distance* (grass edge 30% -> 12% of 4 m slots, tufts 15% -> 4%, gravel 45% -> 30%, crumble 80% -> 45%; LOD0 only within 24 / 32 / 22 m of a 32 m cell centre for crumble / gravel / grass, LOD1 beyond; hidden past 60 / 70 / 55 m instead of 150 m): the rest. LOD0 tris built 996,849 -> **524,714**, LOD1 400,133 -> 214,783; 611 -> 323 pieces; 158 chunks (the dressing is merged per kind now, so each kind has its own ranges).
- Sequence of the cumulative bench (rail spine / verge props cost): main (baseline run A) 32% / 21% -> dressing cuts + no recv +22% / +6% -> structure no recv + roads LOD1 at 48 m +19% / +5% -> second density / cull round +15.5% / +3.4% -> crumble 0.45 +13.7% / +2.7%.

**1. Textures: VRAM-compressed with mipmaps** for all 25 R1 textures added by the dirt and props PRs (the 16 roadside ones as briefed, and the 9 dirt / gravel / verge-grass ones that had the same scratch-import defaults). Only the `.import` files change (`compress/mode=2`, `mipmaps/generate=true`, `detect_3d/compress_to=0`, `compress/normal_map=1` on `*_normal.*`), imported in a scratch `/tmp` project; the `.ctex` cache is not in git. **VRAM (RGBA8 lossless, no mips -> compressed with mips): the 16 roadside textures 78.0 MB -> 17.8 MB; the 9 dirt ones 60.0 MB -> 12.0 MB; together 138 -> 29.8 MB.** Measured at runtime (`RENDERING_INFO_TEXTURE_MEM_USED`, whole Relay Ridge scene): **302.2 MB -> 195.4 MB (-106.8 MB)**. Source files unchanged (repo size +0; the `.import` diffs are ~160 lines). The price on llvmpipe is the software S3TC decode: at ground_t it adds ~158 CPU ms (1,308 -> 1,466, +12%) and nothing elsewhere that is visible above the noise; the dirt textures cover the most pixels there. `test_road_props` now asserts every kit `.import` is mode 2 + mipmaps (normals as normal maps).

**2. Verge dressing** and the structure: see the attribution above. Sheet `r1_perf_verge_before_after.jpg`. Visible change: sparser grass edges and crumble, the dressing is gone past 55-70 m, rails and signs no longer receive shadows. `test_road_props` asserts per kind: LOD0 range < cull range, chunks at both, no shadow receive on any dressing surface, structure never culled.

**3. T junction (ground_t) and 4. corner (ground_corner).** What was tried and measured, honestly: the roads' cost there is **fill, not geometry** (the paved ribbon is 10k tris, the dirt LOD0 292k but LOD1 17k; 71k road primitives on screen at the T). Same-run hides at ground_t (lossless textures): roads cost ~340 CPU ms; `noshrecv` on the road materials -160, `unshaded` -250, normal / ORM maps ~0; render_priority (draw roads before terrain) 0, per-vertex shading 0. With the compressed textures the normal + ORM samples are what costs (-183 ms: the software decode), and hiding `CT_Dirt_Relay` -118, `CT_Gravel` -58, asphalt / marks / concrete ~0 at the T. **Changed:** road LOD1 from 48 m instead of 70 m (dirt runs' 2,880-tri rut geometry 17x lighter beyond it; `LOD_RANGES` in `road_wild.gd`), and the T / corner now cost less only through the props around them (the dressing next to the road). The roads' own cost did not move: **roads cost at the T is +27.7% on main and +38% with lossless textures in the PR (the denominator, the frame without roads, got cheaper), and the whole frame at ground_t is -13.4% vs main with lossless textures, -3.0% shipped**; corner roads cost +10.4% on main and +9.9% in the PR, whole frame -16.7%. **Not done, deliberately:** no shadow receive on the road surfaces (it would save ~160 ms at the T, but the tree shadows across the dirt are the best thing in that view), and no cheaper "far" road material (tried: no gain at the T, and the overhead view's road came out darker with the marks lost; reverted). What would cut the T / corner further is a lighter dirt material (one texture set instead of base + normal + ORM) or checking on a min-spec GPU, where the fill is hardware-sampled; left in the §7 backlog.

**5. Culvert: dropped.** The three headwalls (spine s 36 and 116, `d1_weather` s 32) sat on flat open grass: the sags in the road profile are real, but there is no ditch, stream or road over them, and the terrain is not this module's to shape. `_sags` / `_crossings` culvert code removed; `test_road_props` asserts no `r1_culvert_headwall` and no `culvert` role. Sheet `r1_perf_culvert_before_after.jpg` (closeup_culvert: headwall on the left, nothing on the right).

**6. Cattle grid v2 (Ori via Artie).** `assets/city_road_kit/r1_roadside/p2_cattle_grid_v2/` (copied from `/workspace/artie_handoff/r1_roadside/p2_cattle_grid_v2`: the 6.4 m `r1_cattle_grid_6m4`, the modular `mod_2m` / `wing_l` / `wing_r`, README and the note; his `textures/` folder (byte-identical to the kit's galv + concrete) is not copied, the glTFs point at `../../textures/` like `p2/`). `r1_cattle_grid_6m4` replaces the 4.6 m grid on `d2_east` (origin at the start of the 4 m run, x = 0 on the centreline, +Z along the road, station 24 m from the disc centre as before): the road spec carries `grid_s`, `dirt_layout` puts an `r1_dirt_d2_fade_4m` on each side (ruts -> flat D2 at s 20-24 and 28-32), cuts the road run under the grid's own 4 m, and records the site (`grid_sites`; `dirt_seams` pairs the grid's `snap_start` / `snap_end` with the fades' flat ends, 0.000 m, still only the 5 road-end free snaps). The grid is a rigid piece **pitched to the road**: `_drape` takes a plane `y = a + b z + c x` fitted by least squares to the road reference (terrain + `DIRT_LIFT`) over 3 x 3 samples across the 4 m x +-3 m footprint (measured slope 9.19% along, 0.11% across, matching Artie's ~9%), shear-bent normals. **Raise: +3 cm** (`CATTLE_GRID_RAISE`) because it stands between two fades on flat D2 (crown +3 cm, 0 at +-3 m): flush at the centre, aprons 3 cm proud at the edges. **+5.5 cm** (`CATTLE_GRID_RAISE_RUTTED`, Artie's figure for the rutted profile where berms +5 cm and rut floors -9 cm) is kept as a constant for an unfaded rutted D2; it is not used while the fades are there. Gravel strips are not laid beside the grid (the wing bays stand there). The old `r1_cattle_grid` stays unplaced for D1 / narrow tracks (the map has no D1 grid today). **Triangles: LOD0 8,440 / LOD1 3,316 for the one grid** (the P2 grid was 1,904 / 576: +6.5k LOD0, ~1.2% of the roadside LOD0 built); asserted in `test_road_props`. Terrain is not carved: the pit's floor (-0.42 m) is below the terrain under the road (0.11 m under the reference), so dirt shows between the bars (Artie's note: same in his captures). Sheet `r1_perf_cattle_grid_before_after.jpg` (ground and close up, left main's 4.6 m grid on rutted D2, right the 6 m grid with its wing fences on the fades).

**Sheets** (`raid/screenshots/road_r1/`, left main d3a8812, right this PR): `r1_perf_verge_before_after.jpg`, `r1_perf_t_before_after.jpg`, `r1_perf_corner_before_after.jpg`, `r1_perf_culvert_before_after.jpg`, `r1_perf_cattle_grid_before_after.jpg`; data `r1_perf_bench.json` (final three-way bench, per state CPU / wall / draws / primitives) and `r1_perf_attribution.json` (the probe runs).


#### 2.2.6 R1 parked vehicles PR: pickup, buggy, three roadside wrecks (measured)

Branch `feat/vehicles-parked` (from main `ff44687`, #55), review-only. Artie's hand-offs `settlement_vehicles_pickup_buggy/` (pickup 28.7k, buggy 24.0k LOD0 tris, one `SV_Atlas` 2048) and `settlement_pickup_wrecks/` (stripped / burnt / rolled, LOD0/1/2 + hidden `_col`, one `SW_Atlas`), copied in as `assets/settlement_vehicles/`. Import, shared-atlas conversion and sizes: `assets/settlement_vehicles/README.md`.

**Placement** (deterministic, derived from the road specs in `raid/scripts/road_vehicle_sites.gd`):
- **Pickup** parked on the D2 turnaround pad, on the **north-east rim**: 310 deg (measured from +x, map xz) at 8 m from the disc centre. The first spot, 40 deg on the south-east rim, stood on the authored trail (84,-55) -> (117,-44) that crosses the pad: the batched suite's seed matrix (relay-matrix-case 0-3, "standing capsule clear across 1.2 m trail corridor") failed on 3 samples against the pickup's collider. Due north (270 deg) overlaps the bunker POI pad; 310 deg clears every authored trail by ~4.5 m and the bunker pad by ~3 m. It is pitched and rolled to the plane fitted under its 4 wheels (tilt 0.0 deg, wheel error 0.00 m).
- **Buggy** in the D1 passing bay (bay frame x 3.15, z 6), same fit (tilt 4.6 deg, wheel error 0.02 m; limit 0.10 m / 8 deg).
- **Wrecks**, rotated about Y only, resting on the mean of 5 body probes: `wreck_stripped_d2_east` (D2 arm, s 46, right side, 9 m off the centreline, 3.1 m off the carriageway edge), `wreck_rolled_d2_bend` (outside the D2 bend, s 70, left, 9 m, 2.2 m off the edge), `wreck_burnt_d1_leg2` (D1, s 60, left, 6 m, 2.3 m off the edge). Float / sink at the body: stripped 0.29 / 0.26 m (marginal against the 0.30 m limit: it sits on a 5.5 deg camber and sinks a little rather than floating), rolled 0.07 / 0.03, burnt 0.19 / 0.19.
- Sites are reserved for foliage (`road_clear` grid, radius = footprint + 1 m) and skipped by the roadside dressing. Nearest rail / sign / grid: 5.6 m (buggy) to 20.7 m; no dressing under any site.
- **Validators** (`RoadVehicles.validate`, in `test_road_vehicles`, 283 checks): off the carriageway by >= 2.0 m (wreck footprint), >= 1.0 m from rails / signs / delineators / the cattle grid, >= 1.0 m between sites, grounding and slope (<= 9 deg wrecks), wheel fit / tilt (parked), no dressing overlap, LOD presence and ranges, shadow proxy, Y-only rotation, **authored trail corridors** (footprint >= 1.3 m from every generator route centreline: the 0.6 m corridor side + the 0.32 m standing capsule + margin). Synthetic bad sites (a wreck on the D2 carriageway, by a guardrail, a buggy moved out of the bay, the old 40 deg pickup spot on the trail) are rejected.

**LOD and shadows.** Artie's LOD0 / LOD1 / LOD2 via visibility ranges: 0-25 m, 25-60 m, 60-160 m (hidden past 160 m; tightened to 0-15-50-140 m in §2.2.10), no fade; `meshes/generate_lods=false`. The pickup and buggy are merged per LOD (`Batch.merge`, cell 1024, source free: ~35 leaf nodes -> a handful of surfaces per LOD). **Shadow proxy:** LOD0 does not cast; a shadows-only copy of the LOD1 mesh (0-25 m) casts instead (same silhouette to the eye, a quarter of the shadow-pass triangles). Measured gain: within noise (see the probes).

**Frame cost** (`raid/tests/vehicles_bench.gd`, manual, not in the suite; R0 method: 1280x720, median of 25 frames x 3 rounds, states alternating inside every round, `ParkedVehicles` hidden = before). llvmpipe on Xvfb: relative numbers; **primary metric CPU ms per frame** (process user + system, all threads), wall ms secondary. Site views `v_*` stand ~15-25 m from the vehicle, close-ups `c_*` ~5-8 m.

| view | CPU ms: hidden -> shown | wall ms: hidden -> shown | draws | prims (hidden -> shown) | noise (round spread) |
|---|---|---|---|---|---|
| v_pickup (new north-east rim spot, bunker in frame) | 2694 -> 2998 (**+11.3%**) | 431 -> 477 (+10.6%) | 783 -> 819 | 994,338 -> 1,062,062 | 7.8% |
| v_buggy | 1596 -> 1719 (**+7.7%**) | 256 -> 269 (+5.3%) | 538 -> 564 | 590,087 -> 644,547 | 5.7% |
| v_stripped | 3036 -> 3330 (**+9.7%**) | 514 -> 550 (+6.9%) | 985 -> 1001 | 1,313,348 -> 1,357,254 | 3.3% |
| v_rolled | 2402 -> 2778 (**+15.6%**) | 400 -> 456 (+14.1%) | 1086 -> 1118 | 1,189,357 -> 1,237,982 | 3.6% |
| v_burnt | 2902 -> 3348 (**+15.4%**) | 472 -> 539 (+14.1%) | 922 -> 930 | 1,018,740 -> 1,054,437 | 3.0% |
| c_pickup (new spot) | 2696 -> 3217 (**+19.3%**) | 462 -> 873 (+88.8%, noisy: rounds 408-928 hidden, 467-998 shown) | 709 -> 743 | 897,604 -> 964,528 | 4.7% |
| c_buggy | 1713 -> 1995 (**+16.5%**) | 562 -> 431 (-23.2%, noisy) | 444 -> 465 | 568,702 -> 615,546 | 4.6% |
| c_stripped | 2924 -> 3911 (**+33.8%**) | 510 -> 655 (+28.4%) | 863 -> 867 | 1,220,091 -> 1,249,675 | 5.3% |
| c_rolled | 2155 -> 3239 (**+50.3%**) | 363 -> 501 (+38.0%) | 1011 -> 1039 | 1,047,369 -> 1,091,220 | 2.1% |
| c_burnt | 2941 -> 4530 (**+54.0%**) | 462 -> 696 (+50.6%) | 981 -> 985 | 1,068,652 -> 1,106,422 | 4.6% |
| overhead_turnaround | 1413 -> 1448 (**+2.5%**) | 268 -> 282 (+5.6%) | 645 -> 667 | 784,967 -> 809,151 | 3.4% |
| ground_d2_bunker | 2425 -> 2495 (**+2.9%**) | 378 -> 390 (+3.1%) | 749 -> 769 | 855,884 -> 885,988 | 7.6% |

R0 / context views, earlier bench of the same build family (25 frames x 3 rounds): overhead_map +3.1%, ground_spawn -1.8%, ground_corner +1.9%, ground_east -0.8%, ground_d2_bunker -1.2%, ground_d1_bay +2.6%, overhead_turnaround +2.0%: **within the 3-7% noise**. The vehicles are only paid for near a site. The close-ups cost +16% to +54%: a parked hero vehicle fills the frame there; that is honest and accepted.

**Pickup moved after the suite (batch 2).** The table above is the re-run with the pickup on the north-east rim (310 deg). Before the move (south-east rim, 40 deg) the same views read v_pickup +20.5% (1256 -> 1514) and c_pickup +48.8% (1053 -> 1568). The pickup cameras are placed relative to the vehicle, so they turned with it and now look at the bunker: the hidden baseline at v_pickup went from 1256 to 2694 CPU ms (draws 212 -> 783). The lower percentages at the pickup views are mostly that heavier baseline, not a cheaper pickup; in absolute CPU ms the pickup adds +304 ms at v_pickup (was +258) and +521 ms at c_pickup (was +514). The other views kept their cameras; their changes (v_buggy +11.7% -> +7.7%, c_buggy +14.8% -> +16.5%) are within the run-to-run noise of 3-8%.

**Where the cost is (probes, 5 site views, 25 frames x 2 rounds, run twice):** delta against hidden, replicate 1 / replicate 2.

| view | none | all | fullshadow | forcelod1 | nonormal | noshrecv |
|---|---|---|---|---|---|---|
| v_pickup | +0.0% / +0.0% | +23.7% / +22.5% | +22.8% / +23.6% | +13.7% / +14.7% | +18.9% / +20.2% | +16.5% / +13.5% |
| v_buggy | +0.0% / +0.0% | +19.4% / +5.9% | +16.0% / +6.3% | +4.4% / -3.9% | +8.0% / +4.1% | +11.0% / +8.0% |
| v_stripped | +0.0% / +0.0% | +14.7% / +14.9% | +12.7% / +14.9% | +9.2% / +11.7% | +15.2% / +15.4% | +14.5% / +16.2% |
| v_rolled | +0.0% / +0.0% | +14.4% / +18.4% | +7.7% / +10.7% | +2.0% / +2.1% | +13.3% / +16.4% | +10.9% / +12.1% |
| v_burnt | +0.0% / +0.0% | +13.1% / +14.1% | +8.7% / +8.6% | +5.4% / +5.1% | +13.1% / +13.4% | +11.6% / +12.6% |

Reading: `fullshadow` (LOD0 casts its own shadow, no proxy) is within noise of `all` at v_pickup, so the shadow proxy is kept for its triangle saving but is not a CPU lever. `nocast` in the attribution bench removed only ~18 ms of the +278 ms at v_pickup. `forcelod1` (LOD1 at every distance, a quarter of the LOD0 tris) removes ~9 points of v_pickup's +23%, so geometry is part of it; turning off the normal map or shadow receive on the vehicle materials removes 4-9 points, at a visible cost. The rest is fill: the vehicle covers a large part of the frame at the site views, and llvmpipe shades it in software (and decodes the compressed atlas in software, §2.2.5). **No cheap lossless lever found**; LOD distances are already 25 / 60 m. Left for a min-spec GPU check, like the T-junction fill item.

**Tris, VRAM, size.** Scene: 5 vehicles, LOD0 121,646 tris, LOD1 28,263, LOD2 3,537 (shadow proxies included). Textures: 6 atlas maps, VRAM-compressed (S3TC/BPTC) with mips: 10.7 MB per atlas set, **21.3 MB** for both (128 MB as uncompressed RGBA8 with mips). Bench totals for the whole scene: texture memory 216.7 MB, video memory 269.8 MB. Repo: **+15.4 MB** in 37 new files (14.6 MB under `assets/settlement_vehicles/`: the GLBs were 26.5 MB before the shared-atlas extraction), no LFS.

**Sheets** (`raid/screenshots/road_r1/`, left = `ParkedVehicles` hidden, right = shown, same run, same camera; the small foliage / dressing reservations near the sites stay in the "before"): `r1_veh_parked_before_after.jpg` (pickup on the D2 turnaround, buggy in the D1 bay), `r1_veh_wrecks_before_after.jpg` (the three wrecks), `r1_veh_closeups_parked.jpg`, `r1_veh_closeups_wrecks.jpg`, `r1_veh_context_before_after.jpg` (D2 toward the turnaround, D1 bay, overhead turnaround), `r1_veh_r0_views_before_after.jpg` (overhead map, ground east: identical). Data `r1_veh_bench.json` (final bench) and `r1_veh_probes.json` (probe runs).

**Drivable follow-up:** `docs/roads/drivable_vehicle_plan.md` (custom raycast `RigidBody3D`, box collider swap for the `_col` concave shape, enter / exit via the door / mount markers, chase / hood cameras, rail / sign colliders, no netcode now, 6 headless tests, order of work).

#### 2.2.7 Wreck frame cost pass (branch `feat/wreck-cost`, from main `41ae6f0`)

**Problem.** On the #56 bench the wreck close-ups cost c_stripped +33.8%, c_rolled +50.3%, c_burnt +54.0% CPU ms/frame; the site views +9.7% to +15.6%.

**Probe pass** (close-ups, 25 frames x 3 rounds, states alternating inside every round; delta against `ParkedVehicles` hidden):

| view | all (wrecks as shipped) | fullshadow | nocast | forcelod1 | nonormal | noshrecv | cullback | unshaded | proxylod2 |
|---|---|---|---|---|---|---|---|---|---|
| c_burnt | +51.6% | +55.7% | +89.4% | +31.8% | +47.0% | +36.5% | +28.3% | +8.4% | +52.5% |
| c_rolled | +43.8% | +45.0% | +68.8% | +22.7% | +36.8% | +30.2% | +20.0% | +9.2% | +51.0% |
| c_stripped | +30.8% | +30.8% | +48.8% | +21.0% | +23.8% | +19.0% | +11.0% | +2.9% | +29.7% |

Reading: the shadow proxy is not the lever (`fullshadow` = `all`; `nocast` is slower, not faster). The cost is **fragment shading of the wrecks, and most of it is the double-sided `SW_Atlas`**: back-face culling the whole atlas (`cullback`) removes about half of the wreck cost, `unshaded` removes nearly all of it. But Artie's note says `SW_Atlas` is double-sided on purpose (open cabs), and full `cullback` opens holes in the cab interiors. `forcelod1` (LOD1 everywhere) saves 10-20 points but is visibly coarser in the close-ups; `noshrecv` and vertex lighting change the look; specular off changes little.

**Change: hybrid back-face cull.** `tools/bake_wreck_two_sided.gd` (manual, headless) tests, for every triangle of each wreck's LOD0 / LOD1 `SW_Atlas` surface, whether any of 576 sampled viewer positions (6 rings 2.5-25 m x 24 angles x eye heights 0.6-2.6 m; the ground at y = 0 blocks rays that dive) can see the triangle's back. The result is `assets/settlement_vehicles/wrecks/wreck_two_sided.json` (min_escape 1). At build time `road_vehicles.gd` splits each surface in two: triangles whose back a viewer can see keep the double-sided material, the others move to a copy with back-face culling. Same vertices, same atlas, same triangles, one extra surface per LOD. Share kept double-sided: stripped 74% / 77% (LOD0 / LOD1), burnt 67% / 72%, rolled 69% / 74% of the area. `RoadVehicles.wreck_cull = false` restores the shipped wrecks. `test_road_vehicles` checks the split (triangle counts, ranges, cull modes).

**Before / after** (`vehicles_bench.gd`, 25 frames x 3 rounds; before = `twosided`, every wreck atlas surface double-sided again = main `41ae6f0`; after = the hybrid; CPU ms/frame, delta against hidden):

| view | before | after |
|---|---|---|
| c_burnt | +55.6% | +45.2% |
| c_rolled | +47.2% | +44.1% |
| c_stripped | +36.2% | +25.0% |
| v_burnt | +12.7% | +10.0% |
| v_rolled | +13.1% | +13.2% |
| v_stripped | +7.8% | +9.5% |
| R0 views (overhead_map, ground_spawn, ground_corner, ground_east) | -2.4% to -0.0% | -0.7% to +2.1% |

Paired per round the close-up cuts are burnt -7 to -12 points, rolled -3 to -8, stripped -5 to -6 (two runs); the site views and R0 guard are within noise. **The gain is modest**: only about a quarter of the wreck triangles can be culled without a viewer being able to see their back.

**Parity** (`raid/screenshots/road_r1/`): `r1_wreck_cost_closeups_before_after.jpg` and `r1_wreck_cost_site_before_after.jpg`: the three close-ups and three site views are identical (0.00-0.05% of pixels differ by > 16). `r1_wreck_cost_elevated_before_after.jpg`: extra views from 4.5 m out, eye 2.6 m, looking down: small patches differ (up to 0.65% of pixels). There the double-sided "before" shows dark grey overlays on the bed floor / panels that the hybrid removes (the plank lines continue under them), i.e. back faces drawn dark over the front; the rolled close-up underbody loses a few small light shards.

#### 2.2.8 Cinder Basin roads (branch `feat/cinder-roads`, from main `f1c2909`)
Same road classes, pieces, grading (`grade_plan`, 9% design / 12% limit) and validators (grade <= 12% over 4 m, fillets >= 12 m,
no U-turns / clamped fillets, POI footprints >= 2 m) as Relay Ridge, on Cinder's trails (`road_wild._cinder_spec`, roads tagged `map`):
- **spine** (paved 6.44 m, 227 m): extraction 1 (122, -115) -> (118, -60) -> west along the z = -60 trail past the Echo Cistern
  forecourt -> Obsidian Archive forecourt (-69, -56). The trail on to extraction 0 crosses the Glasskiln pad (r 45, not regraded), so the spine stops there.
- **d2_sump** (D2 6 m, 97 m): paved-to-dirt T at (62, -60), north on the (62, -46..14) trail, east to a 24 m turnaround at (84, 24) by the sump forecourt.
- **d1_caravan** (D1 3 m, 117 m): 12 m out of the spawn core along spawn -> Siltway Caravan -> Helion forecourt, 3 m north of the trail
  points (82, 111) / (-5, 96) (on the trail line the amp-12 fixture hit 12.8% at the caravan pad edge), passing bay at s 14.
- Validators on the shipped seed and the Cinder matrix fixtures 0 (amp 0), 1, 611205, 2147483647 and 2 (amp 12 sparse): all pass, worst 9.8%.
- Artie's Cinder kit: `raid/scripts/cinder_skin.gd` (enabled_concrete = false) on the merged Roads and Roadside chunks, Cinder only; ash drift cards
  (edge a/b every 10 m on both asphalt edges, rut card on every 3rd D2 run piece, CT_AshDrift no shadows). Props (rails, signs, POI pointers at
  Cinder forecourts within 12 m of a road, verge dressing) from the generic road_props layout.
- Vehicles: Artie's single-sided Cinder wrecks (settlement_wrecks_singlesided/cinder, CULL_BACK, no two-sided mask) and the v1 parked buggy
  (8 cm sink compensated on the bay) with the cost pass LOD 0-25-60-160 m and LOD1 shadow proxy; sites from `tools/vehicle_site_search.gd` (VS_MAP=cinder)
  validated by RoadVehicles.validate (grounding, slope, edge gap, props, trail corridors, pads, foliage).
- Cost and sheets: `raid/tests/cinder_roads_bench.gd`; `raid/screenshots/road_r1/r1_cinder_{roads,wrecks}_before_after.jpg`. Test: `test_cinder_roads`.

#### 2.2.9 Single-sided Relay wrecks (branch `feat/wrecks-singlesided`, from main `696f3a7`)

The three Relay Ridge wrecks are Artie's single-sided set (`settlement_wrecks_singlesided/relay`, including the LOD2 hole-closing pass): every material is `CULL_BACK`, and the inside faces are real inward copies. The #58 hybrid back-face-cull mask is retired: the `RoadVehicles.wreck_cull` split path, `assets/settlement_vehicles/wrecks/wreck_two_sided.json` and `tools/bake_wreck_two_sided.gd` (which had a parse error) are removed. The build report keeps `wreck_culled_lod0/1` as 0 for the Cinder tests. LOD ranges 0-25-60-160 m and the LOD1 shadow proxy are unchanged.

Tris LOD0 / LOD1 / LOD2, old > new: stripped 17,152 / 4,144 / 784 > 19,724 / 4,765 / 1,071; burnt 24,399 / 4,457 / 757 > 28,058 / 5,125 / 1,024; rolled 27,351 / 4,774 / 800 > 30,241 / 5,299 / 1,051.

**Cost** (`vehicles_bench.gd`, 25 frames x 3 rounds, states `all` vs `none` alternating inside every round, CPU ms/frame; before = main 696f3a7 with the #58 mask, after = single-sided; paired runs back to back):

| view | before: hidden / shown | before delta | after: hidden / shown | after delta |
|---|---|---|---|---|
| c_burnt | 3945 / 5657 | +1712 ms (+43.4%) | 4018 / 5247 | +1230 ms (+30.6%) |
| c_stripped | 3377 / 4387 | +1010 ms (+29.9%) | 3534 / 4180 | +646 ms (+18.3%) |
| c_rolled | 2699 / 4058 | +1359 ms (+50.3%) | 2839 / 3753 | +914 ms (+32.2%) |
| v_burnt | 3576 / 3984 | +407 ms (+11.4%) | 3441 / 3760 | +318 ms (+9.3%) |
| v_stripped | 3909 / 4114 | +205 ms (+5.2%) | 3658 / 3943 | +286 ms (+7.8%) |
| v_rolled | 3066 / 3449 | +383 ms (+12.5%) | 2918 / 3167 | +249 ms (+8.5%) |
| R0 views (overhead_map, ground_spawn, ground_corner, ground_east) | | -2.4% to +2.7% | | -3.5% to +4.4% |

The close-up wreck cost drops by about a third (burnt -28%, stripped -36%, rolled -33% of the added ms), not by half. Another agent's Blender was loading the box during parts of the runs, so absolute ms are inflated; the deltas within a run are the comparison.

**Sheets** (`raid/screenshots/road_r1/`): `r1_wrecks_singlesided_closeups_before_after.jpg` (c_stripped, c_rolled, c_burnt) and `r1_wrecks_singlesided_sites_before_after.jpg` (v_stripped, v_rolled, v_burnt), before | after | diff x4. Pixels differing by > 16: c_stripped 0.70%, c_burnt 0.41%, c_rolled 0.05%, site views 0.02-0.09%. In the c_stripped close-up the differing pixels are a sunlit patch on the ground by the debris planks that is darker in the after frame.


#### 2.2.10 Cinder thinning and tighter wreck LODs (branch `feat/cinder-thin`, from main `5a1ac9d`)

**Probe pass by category** (`cinder_roads_bench.gd` probe states, everything reset between states, 25 frames x 3 rounds, CPU ms saved against `all`; logs `cin_probe_p1` / `p2`). Ground views ground_t / ground_d2 / ground_d1_bay / closeup_ash_edge:
- roads (hidden): 293 / 472 / 223 / 246; road materials without shadow receive 138 / 114 / 97 / 90; ORM maps off 74 / 122 / 100 / 62 (metallic + roughness maps alone 64 / 72 / 24 / 18); normal maps off 37 / 71 / 79 / 22.
- roadside dressing: 129 / 62 / 85 / 40 (grass cards 110 / 38 / 89 / 51, gravel 71 / 47 / 34 / 9, crumble 54 / 6 / 21 / 20); structure 56 / 33 / 22 / 18; roadside shadow receive (structure only, the dressing has none) <= 33.
- ash cards (`m:CT_AshDrift`): -27 to +44, within noise; casting (`nocast`): <= 48.
- wrecks: only the close-ups: c_burnt 720, c_rolled 779 (the rest of the views: <= 129 at ground_t).

**What changed** (Cinder only unless noted):
- *Dressing density* (`road_props.DENS_CINDER`, the Relay pass one step further; Cinder is dry salt flat with sparse hardy plants): crumble 0.45 -> 0.30, gravel 0.30 -> 0.20, grass edge 0.12 -> 0.05, tufts 0.04 -> 0.025. Cinder roadside 168 -> 114 props, 92 -> 80 chunks, LOD0 258,440 -> 154,196 tris (-40%). LOD0 / cull distances and no shadow receive are the Relay ones.
- *Flat ORM on the Cinder skin* (`cinder_skin.FLAT_ORM`): the Cinder asphalt / dirt / gravel / verge ORMs carry no metal (blue <= 29/255, p99 <= 12) and an even roughness (green mean 218-238), so the skinned material drops the metallic and roughness maps (metallic 0, roughness = the map mean: 0.87 / 0.92 / 0.85 / 0.93). AO stays mapped. Relay Ridge materials are untouched (the skin works on duplicates).
- *Not changed*: road shadow receive (the wrecks', rocks' and ruins' shadows on the road are visible), normal maps, ash cards (in the noise).
- *Wreck LODs, Relay and Cinder* (`road_vehicles.LOD_RANGES` / `FAR_HIDE`): 0-25-60-160 m -> **0-15-50-140 m**, LOD1 shadow proxy 0-15 m. Pop check (`vehicles_bench` `R1_POPD` views d m out from the site towards its road, states `lod0` / `lod1` / `lod2` force one level at every distance, the proxy following LOD0): LOD0 vs LOD1 at 15 m 0.15-0.39% of pixels differ by > 16 (the old switch at 25 m: 0.18-0.30%); LOD1 vs LOD2 at 50 m 0.00-0.25%, at 35-45 m the rolled wreck's LOD2 was visibly coarser (1.2-3.1%), so the LOD2 switch stays at 50 m; at 140 m the hide changes 0.00-0.01%. The c_* / v_* close-ups are inside 15 m and still draw LOD0; the m_* views (12 m) too.

**Relay Ridge cost, paired** (`vehicles_bench.gd`, 25 frames x 3 rounds, `all` vs `none`, CPU ms/frame; before = main 5a1ac9d, after = this branch, back to back on a quiet box, 1:27-2:06 PM ET Dec 10):

| view | before: hidden / shown | before delta | after: hidden / shown | after delta |
|---|---|---|---|---|
| c_stripped | 2644 / 3182 | +538 ms (+20.4%) | 2708 / 3252 | +544 ms (+20.1%) |
| c_burnt | 2691 / 3606 | +915 ms (+34.0%) | 2785 / 3742 | +956 ms (+34.3%) |
| c_rolled | 2005 / 2575 | +570 ms (+28.4%) | 2034 / 2649 | +614 ms (+30.2%) |
| v_stripped | 2806 / 2962 | +156 ms (+5.5%) | 2779 / 2944 | +165 ms (+5.9%) |
| v_burnt | 2680 / 2910 | +230 ms (+8.6%) | 2723 / 3019 | +296 ms (+10.9%) |
| v_rolled | 2241 / 2424 | +183 ms (+8.2%) | 2227 / 2414 | +187 ms (+8.4%) |
| m_stripped | 2820 / 2946 | +126 ms (+4.5%) | 2822 / 2965 | +143 ms (+5.1%) |
| m_burnt | 2360 / 2537 | +177 ms (+7.5%) | 2334 / 2510 | +176 ms (+7.5%) |
| m_rolled | 2483 / 2670 | +187 ms (+7.5%) | 2428 / 2631 | +202 ms (+8.3%) |
| ground_d1_bay | 2708 / 2820 | +112 ms (+4.2%) | 2673 / 2711 | +38 ms (+1.4%) |
| ground_d2_bunker | 2214 / 2240 | +25 ms (+1.1%) | 2211 / 2218 | +7 ms (+0.3%) |
| overhead_turnaround | 1281 / 1308 | +27 ms (+2.1%) | 1249 / 1245 | -4 ms (-0.3%) |
| overhead_map | 961 / 975 | +14 ms (+1.5%) | 959 / 939 | -20 ms (-2.1%) |
| ground_spawn | 2844 / 2838 | -6 ms (-0.2%) | 2849 / 2829 | -20 ms (-0.7%) |
| ground_corner | 1232 / 1237 | +5 ms (+0.4%) | 1190 / 1183 | -7 ms (-0.6%) |
| ground_east | 2489 / 2508 | +19 ms (+0.8%) | 2482 / 2492 | +10 ms (+0.4%) |

The close-up and site views are unchanged within noise (they still draw LOD0, by design); the mid and far views lose 9-74 ms of vehicle cost (ground_d1_bay +112 -> +38 ms).

**Cinder Basin cost, paired** (`cinder_roads_bench.gd`, states none / roads / roadside / all alternating inside every round; each cell before / after):

| view | none ms (before / after) | roads | roadside (props) | vehicles | total added: before -> after | whole frame before -> after |
|---|---|---|---|---|---|---|
| c_buggy | 863 / 843 | +239 / +202 | -0 / +50 | +1295 / +1237 | +1534 (+177.7%) -> +1490 (+176.7%) | 2397 -> 2332 |
| c_burnt | 712 / 688 | +117 / +5 | +13 / +10 | +785 / +876 | +915 (+128.5%) -> +890 (+129.4%) | 1628 -> 1578 |
| c_rolled | 1421 / 1386 | +54 / +36 | +12 / +19 | +991 / +980 | +1056 (+74.3%) -> +1034 (+74.6%) | 2478 -> 2420 |
| c_stripped | 870 / 855 | +5 / -2 | -0 / +12 | +674 / +668 | +679 (+78.1%) -> +677 (+79.2%) | 1548 -> 1532 |
| closeup_ash_edge | 1368 / 1368 | +315 / +274 | +68 / +44 | +58 / +32 | +440 (+32.2%) -> +350 (+25.6%) | 1809 -> 1718 |
| ground_d1_bay | 1248 / 1220 | +290 / +247 | +91 / +35 | +76 / +46 | +458 (+36.7%) -> +328 (+26.9%) | 1706 -> 1548 |
| ground_d1_west | 1107 / 1101 | +315 / +262 | +35 / +0 | +221 / +104 | +571 (+51.6%) -> +366 (+33.2%) | 1678 -> 1467 |
| ground_d2 | 886 / 859 | +545 / +478 | +109 / +83 | +19 / +34 | +673 (+76.0%) -> +595 (+69.2%) | 1559 -> 1454 |
| ground_e1 | 843 / 832 | +246 / +190 | +58 / +60 | +30 / +7 | +334 (+39.7%) -> +257 (+30.9%) | 1178 -> 1090 |
| ground_spine | 1277 / 1253 | +249 / +190 | +90 / +101 | +39 / +29 | +378 (+29.6%) -> +320 (+25.5%) | 1656 -> 1573 |
| ground_t | 1258 / 1244 | +353 / +307 | +150 / +119 | +178 / +66 | +681 (+54.2%) -> +492 (+39.6%) | 1939 -> 1737 |
| overhead_map | 1152 / 1128 | +108 / +89 | +12 / -5 | -22 / +11 | +98 (+8.5%) -> +95 (+8.4%) | 1250 -> 1222 |
| overhead_t | 508 / 493 | +537 / +460 | +59 / +50 | -1 / +8 | +595 (+117.3%) -> +518 (+105.2%) | 1103 -> 1011 |
| overhead_turnaround | 529 / 514 | +162 / +146 | +23 / +6 | +22 / +12 | +207 (+39.1%) -> +165 (+32.1%) | 736 -> 679 |
| v_buggy | 913 / 885 | +358 / +314 | +80 / +19 | +265 / +282 | +703 (+77.0%) -> +615 (+69.5%) | 1616 -> 1500 |
| v_burnt | 681 / 683 | +538 / +461 | +46 / +33 | +247 / +243 | +831 (+122.0%) -> +737 (+107.8%) | 1512 -> 1420 |
| v_rolled | 1388 / 1358 | +103 / +94 | +33 / +7 | +302 / +304 | +438 (+31.5%) -> +406 (+29.9%) | 1826 -> 1763 |
| v_stripped | 998 / 958 | +177 / +168 | +35 / +26 | +209 / +212 | +421 (+42.2%) -> +406 (+42.4%) | 1418 -> 1364 |

Columns "roads / roadside / vehicles" are the added CPU ms of that layer (before / after); "total added" is all vs none, in ms and % of the none frame. **Noisy**: Artie's fit_measure / Blender jobs kept the box at load average 8-10 during the before run (21:15-21:46 PM ET Dec 10) and 3 during the after run (12:12-12:40 AM Dec 11; the first after attempts died rc=1 mid-run and were rerun); the none / all states alternate inside every round, so load largely cancels in the "added" columns, but the whole-frame numbers carry the load difference. Cinder roadside: 168 -> 114 props, 92 -> 80 chunks, LOD0 258,440 -> 154,196 tris; roads unchanged (44 chunks, 161,359 tris). The c_* / v_* wreck columns are unchanged within noise (LOD0 inside 15 m); the ground views lose their roadside and (mid-range) vehicle cost.

**Sheets** (`raid/screenshots/road_r1/`): `thin_wreck_lod_pop.jpg` (forced LOD0 | LOD1 at 15 m and LOD1 | LOD2 at 50 m, the three Relay wrecks: 0.15-0.39% / 0.00-0.25% px > 16), `thin_relay_closeups_before_after.jpg` (c_stripped / c_burnt / c_rolled: 0.00%), `thin_relay_sites_before_after.jpg` (v_* / m_* 0.00%, ground_d1_bay 0.13%, overhead_turnaround 0.19%), `thin_cinder_ground_before_after.jpg` (ground_t / d2 / d1_bay / spine / ash edge / d1_west: 0.28-0.85%, the sparser grass and gravel), `thin_cinder_wrecks_before_after.jpg` (c_* 0.00%, v_* 0.00-0.70%), `thin_cinder_overheads_before_after.jpg` (0.00-0.15%, ground_e1 1.25%). Before | after | diff x4; before = main 5a1ac9d.

### 2.3 Raid city street grid

Facts used: 128 m city block, 8 m road module, 22 m arterial, 10.5 m residential, 3 bridges, Neon Market core about 0.6 × 0.4 km, Phase 1 slice about 1.6 × 0.6 km ([2](../raid_city/02_world_layout.md), Artie `city_asset_plan.md`).

| Item | Default |
|---|---|
| Grid | Orthogonal, **128 m pitch** centreline to centreline. **Arterials every third line (384 m)**, residential on the lines between, alleys inside blocks |
| Neon Market core | 5 × 3 blocks = 640 × 384 m (matches the 0.6 × 0.4 km core), one arterial through it |
| Kit fit | The kit is 8 m runs plus junctions 10.5 m or 22 m wide. A street segment between two crossings has (128 − average crossing width) of straight road: 117.5 m, 111.75 m or 106 m. That is **not a multiple of 8**. Stretch each segment's runs along their length by **−2.1% to +1.9%** so every block is exactly 128 m. No filler pieces; kerb stones, crown and dashes stay visually inside tolerance |
| B2 bridge block | Artie's B2 assembly is **112 m** (taper 24 + approach deck 8 + abutment + 48 m span + mirrored). Between two 22 m junctions that is **134 m**, 6 m over the grid. Default: the east bank grid is offset 6 m from the west bank grid |
| River | B2 spans 48 m (as built). The region sketch draws the river about 110 m wide but says it is not to scale. Default: the river is drawn to match the bridges, not the sketch (RQ4) |
| Curved streets | Suburbs in `city_topdown.jpg` are curved. Straight 8 m modules can't make a curve (an 8 m run on a 200 m radius yaws 2.3°, which opens a 0.4 m wedge at the edge of an arterial). Default: **suburbs and the highway are spline-extruded** from Artie's cross-section profiles (RQ5) |
| Junction control | arterial × arterial: **traffic signal**. arterial × residential: **signal** (short side phase). residential × residential: **stop signs on all arms, give way to traffic from the right** (rule in [3.8](../raid_city/03_vehicles.md)). Alley × anything: yield |
| Length estimate | Phase 1 slice about 10–16 km of street, about 1,200–2,000 runs (*estimate*: 128 m pitch over 1.6 × 0.6 km, minus river and backdrop). Full city about 40–45 km if docks, park and river banks drop their share of grid lines (*estimate*; 70 km if every grid line were a street) |

Road kit assembly rule (from Artie): put a run's origin on the junction snap and rotate about Y by `atan2(out.x, out.z)`. Flat pieces meet crowned pieces only through a `taper`. B2 needs a 24 m taper from the 22 m arterial to the 19 m deck (already built).

### 2.4 Region: highway, dirt roads, town

From `region_sketch.py` (not to scale; measured on its coordinates, *estimate*):

```mermaid
flowchart TB
  TP(("Town ship pad")) --- TOWN["Small town (low police)"]
  TOWN ==>|"H1 highway, ~3.2 km"| JCT{{"Highway junctions"}}
  JCT ==>|"H1, to city entry"| CITY["Big city: arterial grid"]
  JCT -.->|"D2 ~0.5 km"| QUARRY["Quarry"]
  JCT -.->|"D2 ~1.6 km"| MINE["Mine, then logging"]
  JCT -.->|"D2 ~1.6 km"| SALV["Salvage yard, then outpost"]
  JCT -.->|"D2 ~1.8 km"| WF["Waterfall forest, off-road trail"]
  JCT -.->|"D1 ~1.0 km"| FARMS["Farms"]
  JCT -.->|"D1 ~0.6 km"| SHIP["Crashed ship"]
  JCT --- TOLL(("Highway toll extract"))
  SALV -.->|"D1 spur"| BUS(("Bus station extract"))
```

| Road | Class | Length (sketch estimate) | Notes |
|---|---|---|---|
| Town ↔ city highway | H1 | 3.2 km to the city's north edge | ~90 s at 35 m/s, matches [2.2](../raid_city/02_world_layout.md); guardrails on embankments and curves around the mountain |
| Dirt to quarry, mine, logging, salvage yard, outpost, waterfall | D2 | 0.5 + 1.6 + 1.6 + 1.8 km | Sketch dirt total about **7.1 km** with farms and crashed ship |
| Dirt to farms and crashed ship | D1 | 1.0 + 0.6 km | Small POIs: single lane, passing bays |
| Waterfall forest | D1 off-road trail | — | Stream ford slab, no guardrail |
| Statue lookout | D1 spur from the highway | — | **Not drawn in the sketch.** Default: add one |

The reused wild sites (outpost, crashed ship, salvage yard) are the existing campus-style raid zones ([2.1](../raid_city/02_world_layout.md)). Their pad radii (15–21 m) already give turnarounds.

## 3. Surface materials

Standing rules: mid-to-high poly, real PBR, **meter-scale** (texture sized to real-world size, detail at real texel density).

**Existing set (Artie, all KHR-clean, no emissive):**

| Material | Tile | Notes |
|---|---|---|
| `CT_Asphalt` | 8 m | ORM and normal 1024, base 2048 (the held 2048 sets) |
| `CT_Concrete` | 2 m | all maps 1024 (512 px/m) |
| `CT_Pavers` | 4 m (0.5 m flags) | |
| `CT_RoadMark` | atlas 2048 × 1024 | alpha mask 0.5, marks 6 mm above asphalt; drain grates and manholes are atlas regions |

All four use packed ORM (R = AO, G = roughness, B = metal) and OpenGL normals. Every road piece uses all four, so a piece is 4 draws before merging.
Real geometry already there: 1 m kerb stones with joints, gutters, drain recesses, crown of 30 mm (residential) and 35 mm (arterial), dropped-kerb ramps at 7.5% max.

**Gap: meter-scale detail.** Asphalt normal and ORM at 1024 over 8 m is **128 px/m, about 8 mm per texel**, which is as coarse as the aggregate itself. Default: add a **tiling micro-detail normal** (1 m tile, 512 px, about 2 mm per texel) through the detail layer of `StandardMaterial3D`. That needs no custom shader and works in Compatibility. Verify on one asphalt piece in the Phase R2 shots.

**New sets needed (all Artie, same texel rules, 1024 for props and 2048 for shared sets):**

| Set | For | Notes |
|---|---|---|
| `ct_dirt_relay`, `ct_dirt_cinder` | D1, D2 | packed earth with real ruts in geometry (8–12 cm deep, 1.6–1.9 m track), tint matches the trail colours already in the generators (`88816b` Relay; Cinder: trail tint v2/v3 lerp target `000000` in `cinder_generator.gd`, was `a89172`, so the trail centre reads as the dark Cinder dirt, albedo mean `#322d2a`; v3 drops the POI / spawn / extraction pad tint so clearings stay pale salt, and narrows the edge falloff to 3.6-4.1 m) |
| `ct_gravel` | verges, passing bays, shoulders | |
| `ct_asphalt_worn` | highway, old bridge | cracks and patches; blends to dirt at edges by vertex colour |
| `ct_roadmark_hwy` | highway | double yellow, rumble strips, arrows, chevrons, hover-lane glyph |
| `ct_steel_galv` | guardrails, poles | galvanised steel with light rust variant |
| `ct_roadsigns` | sign faces | one atlas, numerals and symbols only (RQ3) |

**Wet look.** No SSR in Compatibility ([5.4](../raid_city/05_tech_and_budgets.md)). Wet streets are a separate material variant (lower roughness through a puddle mask, per-block `ReflectionProbe`), swapped by state, not computed per frame.

**Surface types for physics and audio.** The Settlement already tags colliders with an `audio_surface` meta (`stone`, `metal`). Reuse it and add a grip value. Starting defaults (tune in the vehicle controller): asphalt 1.0, concrete 1.0, pavers 0.9, wet asphalt 0.8, dirt 0.7, gravel 0.65, grass 0.5.

**Spline extrusion.** For highway, dirt and curved suburb streets the kit's straight modules aren't enough. Ask Artie to export every class's **cross-section profile** (polyline, material per segment, UV rule, crown) from the build scripts he already has, so the code side extrudes along a spline and gets the same look. D1 and D2 profiles are new.

## 4. Props and what Artie would need to make

Already built and usable: runs, junctions, kerbs, sidewalks, stop lines, crossings (road kit v1/v2); B2 deck, truss, abutment, pier, `barrier_block`, `spike_strip`, `checkpoint_gate` with open-lane markers (B2); `city_lantern_led` and `city_bench` (street retheme); retaining walls (for river banks).
Artie's plan sets prop budgets: signs, lights and lamp posts **1.5–4k tris LOD0, LOD1 about 40%**, max **4 materials per prop**, no trimesh colliders, `snap_*` and `mk_*` marker empties, hand-made LODs.

| # | Asset | LOD0 target | Markers / notes |
|---|---|---|---|
| **P1 Streetlamps** | | | |
| 1 | Residential post, single arm, 4.5 m | 2–3k | `mk_light` at the lens; lens on its own emissive surface |
| 2 | Arterial post, double arm, 8–9 m | 3–4k | two `mk_light`; sits on the median or the walk |
| 3 | Highway lamp, 10–12 m | 3–4k | optional (RQ12) |
| **P2 Traffic signals** | | | |
| 4 | Post-mounted signal, 3.5 m (residential crossings) | 2–3k | 3 lens surfaces (red, amber, green) |
| 5 | Mast-arm signal, 7 m pole, 8–10 m arm (arterials) | 3–4k | heads hang at ≥ 4.6 m clearance over lanes |
| 6 | Pedestrian signal head | 1.5–2k | walk and stop glyphs, emissive |
| 7 | Controller cabinet | 1.5k | static |
| **P3 Signs** (plate on post, one atlas) | | | |
| 8 | Stop sign (octagon) | 1.5k | face and back; 2.1 m to the bottom edge |
| 9 | Yield, no entry, one-way | 1.5k each | |
| 10 | Speed limit 30, 50, 100 (km/h) | 1.5k each | numerals only |
| 11 | Warning: junction, curve, pedestrians, slippery, **hover lane** | 1.5k each | |
| 12 | Highway guide gantry, ~24 m span over 21 m | 4k | symbols and distance numerals only |
| 13 | Dirt: timber sign post, chevron board, mile marker | 1.5k each | |
| **P4 Barriers** | | | |
| 14 | Guardrail W-beam, 4 m module, real corrugation, posts every 2 m | 1.2k | `snap_start`, `snap_end`; top at 0.75–0.8 m |
| 15 | Guardrail end terminal (flared) | 1.5k | |
| 16 | Guardrail post-and-rail, timber (dirt) | 1k | for drops on mountain roads |
| 17 | Jersey barrier 4 m, highway median 1 m | 1k | B2's `barrier_block` can be reused for police |
| 18 | Bollard, traffic cone, work barricade | 0.5–1.5k | |
| **P5 Dirt extras** | | | |
| 19 | Culvert headwall (0.9 m pipe), stream ford slab, cattle grid | 1.5–3k | |
| **P6 Cross-section profiles** | | | for the spline extruder (§3) |
| 20 | Profiles for A1, A2, A3, H1, D1, D2, B-old | n/a | polyline plus material ids plus UV rules |
| **P7 Larger kit** | | | |
| 21 | Highway kit: 8 m run (21 m), shoulder, on/off ramp taper, toll plaza, junction with an arterial | per kit budget | `city_beacon_gantry` is only the extract marker |
| 22 | Old narrow bridge (B3 concrete span), B1 suspension | per [5.6](../raid_city/05_tech_and_budgets.md): 40–60k per 50 m span | already on the asset list |
| 23 | Hover slipway ramp (12 m, ≤ 12%) | 3k | `snap` to a retaining-wall bank |

**Guardrail placement rule (default).** Guardrails go where the ground drops more than 1.0 m within 3 m of the shoulder edge, on highway curves tighter than 150 m, and on bridge approaches. A curved run uses straight 2 m modules; the sag is L²/8R, 2 cm at R = 25 m for a 2 m module.
Bridge decks already have rails (B2: 0.85 m guard rail, 1.26 m handrail).

**Colliders.** Surfaces are boxes per module (Artie: one flat box per module plus kerb box). Guardrails, signs and poles are box or capsule colliders, **static in v1** (knock-over is RQ13).

## 5. Traffic and police chase

Everything below sits on one data structure, the **road graph**, which [3.8](../raid_city/03_vehicles.md) already calls for: "a road graph of splines with lane ids, built from the same data as the road meshes."

### 5.1 Road graph

- **Nodes:** junctions, road ends, bridge ends, pad turnarounds. **Edges:** one per street segment.
- **Edge data:** class, lane count, length, speed limit, one-way flag, tags (`bridge_id`, `alley`, `dirt`, `highway`, `lit`), per-lane splines sampled about every 2 m, and `roadblock` slot markers.
- **Junction data:** turn connectors (straight, left, right) with a conflict list, the control type (signal, stop, yield), stop-line positions (Artie's stop lines already mark the approach lane), signal groups.
- **Built from the layout data that spawns the meshes**, so the graph and the road can't drift. Deterministic from the layout and seed.
- Alleys are **one-way for NPC traffic** (RQ10 lists the other NPC restrictions). The player and police can go either way.

### 5.2 Civilian traffic

Follows [3.8](../raid_city/03_vehicles.md): kinematic followers on lane splines with IDM-style gap keeping; only cars within about 60 m of the player, or hit by something, become physics bodies. Counts come from [5.6](../raid_city/05_tech_and_budgets.md): kinematic cars 20 / 40 / 70 and physics bodies 4 / 8 / 12 (Low / Medium / High).

**Signals (defaults, tune in play):**

| Junction | Plan | Cycle |
|---|---|---|
| art × art | 2 phases, 30 s green, 3 s amber, 2 s all-red each, left turns permissive | 70 s |
| art × res | 2 phases, arterial 30 s, residential 15 s | 55 s |
| res × res | all-way stop, give way to traffic from the right | — |

Pedestrian crossings wait on the walk signal at signalised junctions ([3.8](../raid_city/03_vehicles.md) pedestrian rules).

### 5.3 Police chase, tied to the wanted level

[1.4](../raid_city/01_rules_and_loop.md) heat table mapped to what the road side must provide:

| Heat | Response (from §1.4) | Road and traffic needs |
|---|---|---|
| 1 | Shop security | Nearby civilian cars slow and honk (no road work) |
| 2 | 2 patrol cars converge, witness reports | Police route on the graph to the last-known position (cost by travel time); **police ignore signals and stop signs** with siren on; civilians within 60 m stop at the right lane edge (no shoulder needed) |
| 3 | 4 cars, **bridge block** on the nearest bridge, traffic thins | `bridge_id` edges: B2's `deck_8m_police` and its `mk_prop_*`, `mk_police_car_*`, `mk_lane_open` markers; **civilian density × 0.4** (default) |
| 4 | SWAT van, drones, spike strips, roadblocks on 2 bridges | Same block prefab on a second bridge; spike strip on the player's predicted route 150–200 m ahead (hover ignores it, run-flat tyres only slow) |
| 5 | Gunship, anti-air, **all bridges blocked** | All three bridge edges blocked with one lane open at the checkpoint; no new road work |

Other chase needs:

- **Spawners** on graph nodes at the police HQ and district edges, at least 200 m from the player and out of line of sight (ray cast against the coarse occluders, [1.4](../raid_city/01_rules_and_loop.md)).
- **Roadblock prefab** assembled at runtime from B2's `barrier_block`, `spike_strip`, `checkpoint_gate` and two cruisers, placeable on any two consecutive 8 m modules. It carves the lane mask on that edge; the checkpoint lane stays open. Bridges only for v1 (RQ8).
- **Getaway tuning.** "Lose them in corners and side streets" ([3.1](../raid_city/03_vehicles.md)). Cruisers cost ×3 in routing through alleys, so alleys buy the player a gap without being closed to police. A police cruiser is 1.9 m wide and fits a 3.5 m alley; so does the 2.5 m hover car.
- **Chase graph check** (a test, §9): every point in Neon Market has ≥ 2 edge-disjoint routes to each bridge, and the path from the bank to each criminal extract is **600–1,200 m** ([2.2](../raid_city/02_world_layout.md)).
- Out-of-sight decay (30–45 s) is about 1–1.5 km at car speed. That is roughly one bridge plus one district, which the grid size supports (with RQ4's grid the three bridges are 384 m apart).

### 5.4 Hover-car getaways

[3.1](../raid_city/03_vehicles.md): the hover car flies at ≤ 3 m, **crosses rivers and off-road without slowing, and ignores spike strips**. Bridge blocks therefore only stop ground cars. Road-side consequences, all defaults (RQ5):

| Obstacle | Height | Hover car |
|---|---|---|
| Kerb, median island | 0.15 m | clears |
| Guardrail W-beam | 0.75–0.8 m | clears above 20 m/s |
| Standard Jersey barrier | 0.81 m | clears above 20 m/s |
| Highway 1 m centre barrier, B2 handrail | 1.0 / 1.26 m | **blocks** |
| River embankment | B2: deck at 0, water about −9.5 m (Artie) | **blocks**; crossing only at **slipways**, at least 3 per bank, 12 m wide, ≤ 12% grade |

Slipways are what makes "hover crosses the river" real: without them a 9.5 m wall stops a 3 m hover. Police cruisers can't use them, so a hover getaway forces air units (heat 4: drones, heat 5: gunship). Hover traffic on lanes ([3.8](../raid_city/03_vehicles.md)) uses the ground lane splines at about 1 m altitude. Air lanes for flying cars (60–90 m and 120–150 m, [3.4](../raid_city/03_vehicles.md)) are separate and not part of this plan.

## 6. Day-night cycle (emissive signals and streetlights)

Decided: a full day-night cycle (Michael, Nov 19 2026; [5.7](../raid_city/05_tech_and_budgets.md)). City materials must read in daylight; neon, signs and lit windows are emissives that switch on at night.
The Settlement already runs `DayNightCycle` and its lamps follow it (`p2b_lamp_cycle.gd`, `night_hierarchy_v094.gd`); the city raid adds the same node. Road code **reads** `cycle.sample(t).daylight` and never writes the clock.
Note: `DEFAULT_CYCLE_SECONDS` is **24 min** in code and §5.7 proposes about 20 min. Road code doesn't care; it only reads `daylight`.

| Element | Day | Night | Rule |
|---|---|---|---|
| Streetlamp lens (own emissive surface) | 0.2 | 1.6, the same numbers the Settlement lamp glass uses (`p2b_lamp_cycle.gd`; the city window atlas is 0 by day, ×1.6 at night) | Switch with a ramp on `daylight` (starting point: off above 0.45, fully on below 0.22), **staggered 0–20 s per block** so a street doesn't pop on at once |
| Streetlamp light | off | unshadowed `OmniLight3D`, radius about 14 m, from a pool | See below |
| Signal lens (active colour only) | on, bright enough for sun | on, slightly dimmer to avoid blowout; glow shows only at night | Signals aren't day-night driven; they are always on. Starting values: ×3.0 day, ×1.5 night |
| Pedestrian head, sign faces | on / retroreflective stand-in: faint emissive floor at night (about 0.12) plus the vehicle's headlights | | Sign faces get the floor only; no real retroreflection |
| Roadmarks, kerbs, asphalt | none | none | The wet-neon look comes from the puddle mask and probes ([5.4](../raid_city/05_tech_and_budgets.md)) |

**Signal materials without per-instance cost.** Signals in the same phase group share state. Use **6 shared materials** (2 phase groups × red, amber, green), switched globally per phase, instead of one material per signal. Verify in the Phase R2 shots; if shared state turns out to be wrong for any reason, fall back to per-instance copies.

**Lamp lights under the Compatibility limits.** Decals aren't available (4.6.3), and **8 omni lights per mesh** is the default cap. A merged 128 m road chunk would be touched by far more than 8 lamps. Defaults:

1. Surface chunks are split into **32 m sub-chunks near the player** (about 3–4 lamps in range of each), merging to 128 m chunks only at LOD1 distance, where the lights are off.
2. Real lamp lights come from a **pool** moved to the nearest N lamps: **4 / 8 / 12** (Low / Medium / High), unshadowed, so they don't count against the shadowed-light budget in [5.6](../raid_city/05_tech_and_budgets.md).
3. Farther lamps get a **light-pool glow quad** on the ground (additive, unshaded, small depth offset), batched in a MultiMesh, up to about **24 / 48 / 80** per frame. This is the stand-in for a decal (RQ11).
4. Lamps register `(night, day)` energies with the same registry pattern as `night_hierarchy_v094.gd` and update only when `daylight` moves by ≥ 0.001.

Police spotlights at night already count against the dynamic-light budget ([5.7](../raid_city/05_tech_and_budgets.md)); this plan adds nothing shadowed.
**Optional gameplay tie (off by default, RQ10b):** the `lit` tag on graph edges would let unlit alleys and dirt lower witness range further at night. v1 keeps the global 60% from §5.7.

## 7. Frame-time budget

Totals from [5.6](../raid_city/05_tech_and_budgets.md): draw calls ≤ 900 / 1,500 / 2,500, visible tris ≤ 1.2M / 2.5M / 4M, traffic and AI script ≤ 4 / 5 / 6 ms, physics ≤ 3 / 4 / 5 ms (Low / Medium / High). Roads and their props get about **13–14% of draws and about 10% of triangles**:

| Budget (visible, per frame) | Low | Medium | High |
|---|---|---|---|
| Road surface draws | ≤ 90 | ≤ 140 | ≤ 220 |
| Prop draws (lamps, signs, signals, rails) | ≤ 40 | ≤ 70 | ≤ 110 |
| **Roads + props draws** | **≤ 130** (14%) | **≤ 210** (14%) | **≤ 330** (13%) |
| Surface tris | ≤ 60k | ≤ 120k | ≤ 200k |
| Prop tris | ≤ 60k | ≤ 110k | ≤ 180k |
| **Roads + props tris** | **≤ 120k** (10%) | **≤ 230k** (9%) | **≤ 380k** (9.5%) |
| Surface LOD0 range / LOD1 range | 60 m / 300 m | 90 m / 400 m | 120 m / 500 m |
| Prop LOD0 range | 30 m | 40 m | 60 m |
| Lamp light pool (unshadowed) | 4 | 8 | 12 |
| Glow quads | 24 | 48 | 80 |
| Active signals within 150 m | 12 | 24 | 40 |
| CPU: road graph queries + signal controllers + lamp registry | ≤ 0.6 ms of the AI script budget | ≤ 0.7 ms | ≤ 0.8 ms |
| CPU: chunk instantiation | ≤ 2 ms per frame (existing rule, [5.2](../raid_city/05_tech_and_budgets.md)) | same | same |
| Texture VRAM (road + props, compressed est.) | ≤ 80 MB | ≤ 80 MB | ≤ 80 MB |

VRAM line: the existing kit + B2 is **39.8 MB compressed** (*Artie estimate*); new sets in §3 are budgeted at ≤ 40 MB more, so about 80 MB total, **5.3% of the 1.5 GB Low ceiling**.

**Why merging is the whole game (pre-measure estimate, kept for the record).** Every Artie piece uses 4 materials, so 4 draws per instance. A straight 400 m arterial sightline is 50 runs. Unmerged, that is **200 draws, more than the Low road share by itself**. Merged into 32 m sub-chunks near the player and 128 m chunks beyond, the same sightline is about 4 materials × (4 near + 3 far chunks) = **28 draws**.
Triangles are not the problem: an arterial LOD0 run is 1,372 tris and LOD1 is 94, so 15 LOD0 runs plus a junction is about 23k tris, and the LOD1 tail to 300 m is under 10k per sightline. Draw calls and lights are the limits, as the Compatibility notes in [5.3](../raid_city/05_tech_and_budgets.md) already warn.

**R0 measurements (Dec 2026, this PR).** llvmpipe (software GL), Compatibility renderer, sun shadows on (4 cascades), 1280×720, median of 40 frames × 3 rounds. Same cameras and street / B2 scenes as the #44 bench (`raid/screenshots/road_kit/frame_time_bench.json`). These numbers are **relative only**; the box has no GPU, and min-spec machine numbers will replace them when that machine runs the same script (`raid/tests/road_r0_bench.gd`). Full JSON: `raid/screenshots/road_r0/frame_time_bench.json`.

Street over baseline: **#44 raw +50.7 ms** (202 draws) → **this PR merged +37.0 ms** (40 draws). Full B2 bridge over baseline: **#44 raw +129.7 ms** (402 draws) → **this PR merged +73.6 ms** (86 draws). This re-run's own raw street LOD0 was 75.23 ms / 202 draws (should be close to #44).

| Scene | Raw pieces (this re-run) | vs empty | Merged 32 m chunks + shadow budget | vs empty | MultiMesh instancing | Change (merged vs raw) |
|---|---|---|---|---|---|---|
| Street, all LOD0 | 202 draws, 75.23 ms  (#44 was 202 draws, 74.8 ms) | +50.56 ms | 40 draws, 68.27 ms | +43.60 ms | — | −9% frame time; draws 202→40 |
| Street, LOD ranges | 202 draws, 68.07 ms  (#44 was 202 draws, 68.29 ms) | +43.40 ms | 40 draws, 61.67 ms | +37.00 ms | 202 draws, 73.8 ms | −9% frame time; draws 202→40 |
| B2 bridge, all LOD0 | 402 draws, 153.41 ms  (#44 was 402 draws, 153.77 ms) | +128.74 ms | 96 draws, 138.12 ms | +113.45 ms | — | −10% frame time; draws 402→96 |
| B2 bridge, LOD ranges | 351 draws, 119.59 ms  (#44 was 351 draws, 114.74 ms) | +94.92 ms | 86 draws, 98.27 ms | +73.60 ms | 237 draws, 107.13 ms | −18% frame time; draws 351→86 |
| 400 m arterial sightline, LOD ranges | 457 draws, 59.86 ms | +35.19 ms | 70 draws, 51.71 ms | +27.04 ms | 369 draws, 64.14 ms | −14% frame time; draws 457→70 |
| Empty ground (baseline) | 18 draws, 24.67 ms  (#44 was 18 draws, 24.11 ms) | — | — | — | — | — |

Merge accounting (LOD0 surfaces after 32 m chunking: street: 68→24 LOD0 surfaces, 24 chunk meshes, 18 no-shadow surfaces; bridge: 102→31 LOD0 surfaces, 30 chunk meshes, 16 no-shadow surfaces; sightline: 204→52 LOD0 surfaces, 52 chunk meshes, 39 no-shadow surfaces). The plan's pre-measure estimate for a 400 m arterial was 200 unmerged draws vs 28 merged. Measured on this bench: **457 draws / 59.86 ms** raw vs **70 draws / 51.71 ms** merged. Turning the shadow budget off (every surface casts) on the street ranges view was 71.99 ms / 70 draws vs 61.67 ms / 40 with the budget on. MultiMesh instancing on the same street view was 73.8 ms / 202 draws (raw 68.07 ms / 202; merged 61.67 ms / 40).

Chunk merging is the default going into R2. The MultiMesh path stays in the helper for props and glow quads (and as a comparison row). The shadow budget (flat road surfaces and small props cast no shadow; kerbs, trusses, rails, barriers and abutments still do) is on by default.


**Lamp spike (R0 (d)), same B2 dusk camera, 24 `mk_light_*` markers.** Unshadowed lights, Compatibility cap 8 per mesh.

| Setup | Draws | Frame time | Lights on | Max lights on one merged chunk | Glow quads |
|---|---|---|---|---|---|
| Raw pieces, no lamp lights | 326 | 144.97 ms | 0 | -1 | — |
| Raw pieces, 24 marker lights (as #44 dusk shots) | 326 | 152.45 ms | 24 | -1 | — |
| Merged, no lamp lights | 87 | 154.25 ms | 0 | 0 | — |
| Merged, 24 marker lights | 87 | 165.07 ms | 24 | 22 | — |
| Merged + lamp pool Low (4 + glow) | 88 | 157.3 ms | 4 | 4 | 20 |
| Merged + lamp pool Medium (8 + glow) | 88 | 162.04 ms | 8 | 8 | 16 |
| Merged + lamp pool High (12 + glow) | 88 | 162.04 ms | 10 | 8 | 14 |

Lamp markers counted: 24. The Medium pool is the default (plan §6).

**Gear (E3 full kit) draw budget, 6 rigs (R0, gear part).** Same box, same method as the E1/E2/E3 bench (`raid/tests/gear_e1_bench.gd`, 6 rigs in the default outfit, 40 frames × 3 rounds, median; relative only, llvmpipe). Kit = T1 "vec" (all 11 pieces) unless noted. Full JSON: `raid/screenshots/road_r0_gear/gear_frame_time_bench.json`.

| Mode | Draws | Primitives | Frame time | What it is |
|---|---|---|---|---|
| Empty kit (default outfit only) | 511 | 1.49 M | 283 ms | baseline |
| **Before**: per-piece nodes, every piece casts (E3, T1 full kit) | 1528 | 3.04 M | **505.6 ms** | |
| Shadow budget only (small slots and covered outfit stop casting) | 980 | 1.95 M | 461.9 ms | `show_worn` default |
| **After**: shadow budget + one LOD1 shadow proxy (`show_worn_fast`, the raid avatar) | 503 | 1.63 M | **430.9 ms** | −15% frame time, draws ÷3.0 |
| T4 full kit before → after | 1768 → 551 | 3.32 M → 1.75 M | 527.4 → 428.2 ms | −19% |
| T1 E1+E2 only ("ve") before → after | 1261 → 685 | 2.28 M → 1.98 M | 414.1 → 397.4 ms | −4% (these pieces are mostly small) |
| Diagnostic: the kit casts nothing at all | 479 | 1.06 M | 382.5 ms | lower bound for any shadow trick |

What changed: (1) gloves, visor, headset, face cover and the tactical rig cast no shadow (small, inside another layer's silhouette), and the default shirt / pants / boots stop casting once the E3 jacket / pants / boots cover them; (2) the casting pieces no longer cast themselves, one `GearShadowProxy` does: their LOD1 meshes (~40% of the triangles) merged into one skinned surface, `SHADOWS_ONLY`. The colour pass stays one node per piece, so ids, LOD, fit and the select stage are unchanged. All 44 gear glTFs share one 53-joint skin, so the proxy needs no bone remap (`test_gear_batch.gd` proves it). Pixel diff of the 5 review views against the old draw: mean 0.1–1.1 of 255, 0.4–2.8% of pixels differ by more than 8 levels (shadow edges only; max 171 at silhouette edges), see `gear_pixel_diff.json`.

Dead ends, measured, not shipped: merging the gear's **colour** meshes into one surface per material (T1 full kit 34 → 9 surfaces, 1528 → 329 draws) was **slower** on llvmpipe than per-piece colour (423 vs 352 ms with shadows off), and one merged mesh that also casts doubled the shadow work (4.09 M prims vs 3.04 M) because per-piece culling per cascade is lost. Draw count alone is not the llvmpipe cost; the box can't judge a real GPU, where fewer draws should help more. Re-run the same script on the min-spec machine.

Worth knowing for R2: the same lesson holds for roads. Chunk merging cut draws 4–6.5× but frame time only 9–18% on llvmpipe, and the merged dusk bridge is not faster than raw on llvmpipe (154 vs 145 ms without lamp lights). Treat draw counts as the CPU-side budget and the frame times above as relative.

**R1 perf backlog (wild roads).**

| item | cost | status |
|---|---|---|
| Corner fill: the paved ribbon covers half the ground_corner frame (PR 1) | +17% wall on llvmpipe in PR 1; CPU-metric roads cost +10.4% (main) / +9.9% (perf pass) at ground_corner | **measured, not reduced** (§2.2.5): fill, 10k ribbon tris; the whole frame there is -16.7% vs main thanks to the thinner props. Recheck on a min-spec GPU before acting |
| T junction frame cost (dirt PR): standing at the paved-to-dirt T, ground_t | +31% wall (PR 2); CPU metric: roads cost +27.7% on main, whole frame -3.0% (shipped, compressed textures) / -13.4% (lossless textures) vs main in the perf pass | **partly done** (§2.2.5): roads LOD1 from 48 m; props around it 5.2% instead of 24.8%. The roads' own fill is unchanged (shadow receive is ~160 ms of it, kept on purpose). llvmpipe pays ~158 ms for the software S3TC decode of the compressed dirt textures; a lighter dirt material or a min-spec GPU check is the remaining lever |
| Graded height lookups (grading PR) | Relay ready 5.3 s → 7.3 s (`height_at` ~16 µs vs ~9 µs inside road cells) | **done in the dirt PR**: constant pad heights, pads past r + 19 m skipped, whole-metre heights computed once (bit-identical). Ready 5.0 s (main, today) → 2.1 s with the dirt roads; 18.9 s with the cache off |
| Dirt LOD0 density (292k tris, mostly the D2 runs' 2,880-tri rut geometry) | +31% at ground_t, +14% at ground_y on llvmpipe (§2.2.3) | LOD1 from 48 m instead of 70 m done in the perf pass; the T cost is fill, not these tris (§2.2.5) |
| Roadside props + dressing (props PR, §2.2.4) | was +13% to +30% wall; CPU metric main +36.8% (rail spine), +27.6% (verge) | **done in the perf pass** (§2.2.5): +13.7% worst case (ground_rail_spine), +2.7% at closeup_verge; LOD0 996,849 -> 524,714 tris, 611 -> 323 pieces; 25 R1 textures VRAM-compressed with mips (302.2 -> 195.4 MB resident); culvert dropped; cattle grid v2 |
| Parked vehicles near a site (parked vehicles PR, §2.2.6) | CPU metric: site views +7.7% to +15.6% (v_pickup +11.3% on the north-east rim spot, +20.5% before the move), close-ups +16.5% to +54.0%; R0 / context views within noise | **measured, not reduced** (§2.2.6): fill (hero vehicle covers the frame), shadow proxy and LOD1-forcing probes within noise / small; recheck on a min-spec GPU |

## 8. Phases

Aligned with [7. Build plan](../raid_city/07_build_plan.md). Each phase lands as review-only PRs with before/after shots. Rendered tests run one at a time, as now.

| Phase | Scope | Depends on | Exit criteria |
|---|---|---|---|
| **R0 Spikes and import** (alongside doc Phase 0) | (a) Import Artie's road kit v1/v2 and B2 **once**, textures shared, about 12.5 MB, no LFS (Ori's OK first). (b) Road graph data model in script, with unit tests, no rendering. (c) Draw-call spike: a 400 m arterial sightline, merged chunks vs instances, on min-spec. (d) Lamp spike: pool lights, glow quads, the 8-lights-per-mesh cap. (e) Top-down overlay of the Settlement's east yard against the live scene. (f) Detail-normal check on one asphalt piece | Ori's go; Artie's handoffs | Written results with frame times; chunking and lamp defaults confirmed or replaced |
| **R1 Wild-map vehicle readiness** | Report-only `validate_road_layout()` (full corridor, 12% grade, fillet radius, U-turn list). Then, as its own PR after Michael agrees: corridor grading, fillets, pad turnarounds, foliage recompute, D1 and D2 ribbons, matrix and screenshot re-baseline | R0 | Validator lists the 4 Relay U-turns and any grade failures; after the re-layout: Relay and Cinder matrices pass and shots reviewed |
| **R2 City slice roads** (doc Phase 1) | Grid generator, junction control, stops and stop lines, lamps, a few sign types, 8–10 slice signals (RQ6), 32 m sub-chunk merging, day-night hooks, road graph feeding ambient kinematic traffic | R0; Artie props P1–P3 | One dusk-to-night pass with lit streets, `test_road_budget` within §7 on min-spec |
| **R3 Drivable roads** (doc Phase 2) | Surface grip and audio types, sedan and cruiser on the graph, chase routing, B2 police block at heat 3–4, spike strips, guardrails and barrier colliders, swept-path check | R2; vehicles | Vehicle chase over B2; heat 3–5 blocks per §5.3 |
| **R4 Full city** (doc Phase 3) | B1 and B3, the rest of the grid, curved suburbs by extrusion, full traffic AI obeying signals, crosswalk pedestrians, trucks and buses on arterials | R3; Artie bridges | All 3 bridges as chokepoints; traffic within §5.6 |
| **R5 Region** (doc Phase 4) | H1 highway and dirt by spline extrusion, guardrail rule, toll, 256 m tile streaming of road chunks, statue lookout spur | R4; terrain choice | Town to city in about 2 min |
| **R6 Hover** (doc Phase 5) | Slipways, barrier-hop rules, hover traffic on lanes | R5 | A hover getaway across a river works and ground cruisers can't follow |

## 9. Tests (names follow `raid/tests/test_*.gd`)

- `test_road_graph`: lane connectivity, every junction has a control type, lane offsets match §1.2, dead ends only where tagged as spurs with turnarounds.
- `test_road_layout_wild`: full-corridor grade, fillet fit for every corner under 140°, U-turns have a pad turnaround.
- `test_road_chase_graph`: ≥ 2 edge-disjoint routes from Neon Market to each bridge; bank to each criminal extract 600–1,200 m.
- `test_signal_phases`: no conflicting greens, cycle times match §5.2.
- `test_road_daynight`: lamp and lens state at phases 0.0, 0.25, 0.5, 0.75; lamp pool count within budget.
- `test_road_budget`: draw calls and triangles on a fixed camera path against §7 (extends `test_city_budget`, [7](../raid_city/07_build_plan.md)).

## 10. Open questions (RQ), each with a default

1. **RQ1. Vehicles in the existing wild raids?** **No for v1.** The 292 m play area is crossed in about 10 s. Trails are built vehicle-ready (R1) so the layout doesn't have to be redone. The R1 re-layout moves terrain and props, so it is its own review PR after Michael agrees.
2. **RQ2. Traffic side and units?** **Right-hand traffic; speed signs in km/h** (the game is metric). Changing units later is only an atlas swap.
3. **RQ3. Sign language?** **Original Nova Reach signage with real-world shapes and colours (octagon stop, triangle yield) and symbols only. No readable text except numerals,** the same rule Artie already follows. Street names aren't shown.
4. **RQ4. Grid and river?** **Orthogonal 128 m pitch, arterials every 384 m, runs stretched −2.1% to +1.9%, B2 block 134 m with a 6 m east-bank offset, river drawn to match the 48 m B2 span** and bridge widths set as B1 and B3 arrive. Sketch distances (bridges about 460 m apart, river about 110 m) aren't authoritative.
5. **RQ5. Curves, slopes and hover rules?** **Straight 8 m modules in the grid; spline extrusion from Artie's exported cross-section profiles for highway, dirt and curved suburbs.** Hover clears obstacles up to 0.9 m above 20 m/s, is blocked by 1 m barriers and embankments, and crosses rivers at **at least 3 slipways per bank (12 m wide, ≤ 12%)**.
6. **RQ6. When do signals land?** **Phase R2 (doc Phase 1) on the slice's arterial junctions** (about 8–10): obeying a red is one edge-state check, and signals prove the day-night emissive path. Full traffic AI stays in doc Phase 3.
7. **RQ7. Dirt corridor numbers?** **D2 6 m surface in an 8 m graded corridor, D1 3 m with passing bays; D2 fillet radius ≥ 12 m, D1 ≥ 8 m; grade ≤ 12% dirt, ≤ 6% highway.** Fits every Cinder corner and every Relay corner under 140° with no waypoint changes.
8. **RQ8. Roadblocks beyond bridges?** **Bridges only for v1** (as [1.4](../raid_city/01_rules_and_loop.md) and [2.4](../raid_city/02_world_layout.md) say). The runtime roadblock prefab can serve the toll and city entry later.
9. **RQ9. Driving inside the Settlement?** **No.** The dome is 129.7 m across, and every existing path is pedestrian scale. The garage gets a static vehicle apron at the east yard (candidate, to verify in R0). Vehicles deploy only in raids.
10. **RQ10. NPC vehicle restrictions and the night tie?** **NPC trucks and buses stay on arterials, highway and dirt; alleys are one-way for NPCs; the player and police are unrestricted.** (10b) **No `lit`-based night gameplay change in v1**; keep the tag in the graph.
11. **RQ11. Lamp light-pool technique?** **Unshadowed light pool plus additive glow quads in a MultiMesh.** Decals are Compatibility-only from Godot 4.8, so we don't use them on the pinned 4.6.3. No engine bump is proposed here.
12. **RQ12. Highway lamps?** **No** highway lamps in v1 (headlights and moon only); city streets and the toll get lamps.
13. **RQ13. Breakable signs and lamps?** **Static colliders in v1**; knock-over is a later polish item.
14. **RQ14. Import of the existing Artie road kit?** **Yes: one import PR, shared textures, about 12.5 MB, no LFS, repo size reported in the PR.** Needs Ori's go before it opens.
