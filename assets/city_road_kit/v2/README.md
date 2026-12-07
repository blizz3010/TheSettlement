# city_road_kit_v2: crown, ramps, stop lines, mixed junctions, light junction collision

Built Thu Nov 19 2026, ~11:55 PM (America/New_York). Blender 4.2.9 -> glTF 2.0 (separate .gltf + .bin + `textures/`), checked in Godot 4.6.3 (Compatibility renderer, strict back-face culling). Additive to `city_road_kit` (v1, untouched). Start with `NOTE-FOR-GAMER.md`.

## What is here
22 glTF + .bin pairs, 10 textures (byte copies of the v1 set), 40 previews, `tools/`, `BUILD-REPORT.json` (tris, materials, VRAM, sha256, seams), `road_checks.json`, `check_result.json` (Godot import), `winding.json`, `rebuild_check.json`.

| Piece | Size (m) | LOD0 / LOD1 / `_col` tris | VRAM MB (unc) | What |
|---|---|---|---|---|
| `city_road_res_crown_8m` | 10.5 x 8 | 902 / 50 / 40 | 111.8 | crowned run (UV phase a); the `_b` / `_c` ids are the same mesh with the asphalt UV shifted / rotated / mirrored (+ inlet positions) |
| `city_road_res_crown_8m_b` | 10.5 x 8 | 902 / 50 / 40 | 111.8 | phase b |
| `city_road_res_crown_8m_c` | 10.5 x 8 | 902 / 50 / 40 | 111.8 | phase c |
| `city_road_res_taper_8m` | 10.5 x 8 | 1,084 / 88 / 38 | 111.8 | crown at v = 0 easing to flat at v = 8 |
| `city_road_res_taper_stop_8m` | 10.5 x 8 | 1,096 / 100 / 38 | 111.8 | taper + stop line near the flat end (v = 7.0 .. 7.31, approach lane = +X) |
| `city_road_res_stop_8m` | 10.5 x 8 | 892 / 56 / 36 | 111.8 | flat run + stop line (same position) |
| `city_road_res_xwalk_ramps_8m` | 10.5 x 8 | 704 / 100 / 74 (below range) | 111.8 | flat run, zebra at v 2.8 .. 5.2 with dropped-kerb ramps both walks |
| `city_road_res_crown_xwalk_ramps_8m` | 10.5 x 8 | 726 / 106 / 78 (below range) | 111.8 | same, crowned (crossing without stop lines between crown runs) |
| `city_road_art_crown_8m` | 22 x 8 | 1,372 / 94 / 76 | 111.8 | crowned run (UV phase a); the `_b` / `_c` ids are the same mesh with the asphalt UV shifted / rotated / mirrored (+ inlet positions) |
| `city_road_art_crown_8m_b` | 22 x 8 | 1,372 / 94 / 76 | 111.8 | phase b |
| `city_road_art_crown_8m_c` | 22 x 8 | 1,372 / 94 / 76 | 111.8 | phase c |
| `city_road_art_taper_8m` | 22 x 8 | 1,792 / 226 / 72 (over) | 111.8 | crown at v = 0 easing to flat at v = 8 |
| `city_road_art_taper_stop_8m` | 22 x 8 | 1,816 / 250 / 72 (over) | 111.8 | taper + stop line near the flat end (v = 7.0 .. 7.31, approach lane = +X) |
| `city_road_art_stop_8m` | 22 x 8 | 1,352 / 106 / 66 | 111.8 | flat run + stop line (same position) |
| `city_road_art_xwalk_ramps_8m` | 22 x 8 | 1,190 / 210 / 128 | 111.8 | flat run, zebra at v 2.8 .. 5.2 with dropped-kerb ramps both walks |
| `city_road_art_crown_xwalk_ramps_8m` | 22 x 8 | 1,234 / 222 / 138 | 111.8 | same, crowned (crossing without stop lines between crown runs) |
| `city_junction_mixed_4way` | 22 x 10.5 | 1,570 / 314 / 58 | 111.8 | arterial N-S + residential E and W |
| `city_junction_mixed_3way` | 22 x 10.5 | 1,684 / 238 / 50 | 111.8 | T: arterial N-S + residential E (W side is the arterial's own kerb / walk) |
| `city_junction_res_4way_v2` | 10.5 x 10.5 | 516 / 148 / 36 (below range) | 111.8 | v1 visuals, lighter `_col` |
| `city_junction_res_3way_v2` | 10.5 x 10.5 | 846 / 94 / 26 (below range) | 111.8 | v1 visuals, lighter `_col` |
| `city_junction_art_4way_v2` | 22 x 22 | 2,208 / 392 / 80 | 111.8 | v1 visuals, lighter `_col` |
| `city_junction_art_3way_v2` | 22 x 22 | 2,611 / 277 / 59 | 111.8 | v1 visuals, lighter `_col` |

## Conventions
Same as v1: +Y up, front +Z, 1 unit = 1 m, run origin on the centreline at the run start, runs along +Z, snaps `snap_*` (+Z out), snap rule: place the run origin on the snap and rotate about Y by atan2(out.x, out.z). `_col` is hidden through KHR_node_visibility. 1.75 m adult in every preview.

## Rebuild
`sh tools/build_all.sh <out_dir>` (Blender 4.2.9 headless, needs `textures/` next to `tools/`, or CT_TEX=...); output is byte-identical (checked by `tools/rebuild_check.sh`). `tools/check_road.py <out_dir> <json> <city_road_kit dir>` re-runs the seam / bounds / snap / v2-equals-v1 checks, `tools/run_godot_checks.sh` the Godot import + winding check, `tools/run_previews.sh` the renders (needs `city_road_kit` and `city_vehicles` next to this folder), `tools/make_charts.py` the two charts. `tools/collect_textures.sh <dest>` re-copies the textures from `city_road_kit`.

## Checks
116 / 116 seam checks at 3 mm (worst 2.0 mm), Godot import + strict culling clean, winding 22 / 22, three builds byte-identical. See `BUILD-REPORT.json`.

## Not here (on purpose)
Junction-corner ramps; collision at 36 tris for arterial / mixed junctions; new textures.
