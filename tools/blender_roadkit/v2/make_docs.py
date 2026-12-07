#!/usr/bin/env python3
"""usage: make_docs.py <handoff_dir> : writes README.md + NOTE-FOR-GAMER.md for city_road_kit_v2 (numbers come from BUILD-REPORT.json)."""
import json, os, sys, time
H = os.path.abspath(sys.argv[1]); R = json.load(open(H + "/BUILD-REPORT.json")); A = R["assets"]; rc = R["road_checks"]; M = rc["measured"]; fv = R["folder_texture_vram_MB"]; cc = R["junction_collision_tris_v1_vs_v2"]
assert all(v["pass"] for v in R["winding"].values()) and all(v["identical_to_handoff"] for k, v in R["rebuild"].items() if isinstance(v, dict) and "identical_to_handoff" in v) and rc["all_pass"], "checks not clean"
now = time.strftime("%a %b %d %Y, ~%-I:%M %p"); n_prev = len(os.listdir(H + "/previews")); mb = R["total_MB_folder"]
def T(k): return A[k]["tris_summary"]
def row(k, size, use):
    t = T(k); a = A[k]; b = a.get("budget", {}); fl = "" if b.get("LOD0_ok", True) and b.get("LOD1_ok", True) else " (below range)" if b.get("LOD0_below_range") else " (over)"
    return "| `%s` | %s | %s / %s / %s%s | %s | %s |" % (k, size, format(t["LOD0"], ","), format(t["LOD1"], ","), t["col"], fl, a["vram_MB"]["uncompressed_with_mips"], use)
res = [("city_road_res_crown_8m", "10.5 x 8", "crowned run (UV phase a); the `_b` / `_c` ids are the same mesh with the asphalt UV shifted / rotated / mirrored (+ inlet positions)"), ("city_road_res_crown_8m_b", "10.5 x 8", "phase b"), ("city_road_res_crown_8m_c", "10.5 x 8", "phase c"), ("city_road_res_taper_8m", "10.5 x 8", "crown at v = 0 easing to flat at v = 8"), ("city_road_res_taper_stop_8m", "10.5 x 8", "taper + stop line near the flat end (v = 7.0 .. 7.31, approach lane = +X)"), ("city_road_res_stop_8m", "10.5 x 8", "flat run + stop line (same position)"), ("city_road_res_xwalk_ramps_8m", "10.5 x 8", "flat run, zebra at v 2.8 .. 5.2 with dropped-kerb ramps both walks"), ("city_road_res_crown_xwalk_ramps_8m", "10.5 x 8", "same, crowned (crossing without stop lines between crown runs)")]
art = [(k.replace("res", "art"), "22 x 8", u) for k, _, u in res]; mixed = [("city_junction_mixed_4way", "22 x 10.5", "arterial N-S + residential E and W"), ("city_junction_mixed_3way", "22 x 10.5", "T: arterial N-S + residential E (W side is the arterial's own kerb / walk)")]
jv2 = [("city_junction_res_4way_v2", "10.5 x 10.5", "v1 visuals, lighter `_col`"), ("city_junction_res_3way_v2", "10.5 x 10.5", "v1 visuals, lighter `_col`"), ("city_junction_art_4way_v2", "22 x 22", "v1 visuals, lighter `_col`"), ("city_junction_art_3way_v2", "22 x 22", "v1 visuals, lighter `_col`")]
table = "| Piece | Size (m) | LOD0 / LOD1 / `_col` tris | VRAM MB (unc) | What |\n|---|---|---|---|---|\n" + "\n".join(row(*x) for x in res + art + mixed + jv2)
cmp_rows = "\n".join("| `%s` | %s | %d | %s |" % (k, v["v1_col_tris"] if v["v1_col_tris"] else "-", v["v2_col_tris"], "yes" if v["v2_within_guideline"] else "no") for k, v in cc.items())
seam_groups = {}
for s in rc["seam_list"]: seam_groups.setdefault(s["seam"].split(" [")[0], []).append(s)
mr, ma = M["city_road_res_xwalk_ramps_8m"], M["city_road_art_xwalk_ramps_8m"]; cr, ca = M["city_road_res_crown_8m"], M["city_road_art_crown_8m"]
wnd = sum(1 for v in R["winding"].values() if v["pass"])
prev = sorted(os.listdir(H + "/previews")); groups = {}
for p in prev:
    k = p.replace("city_road_kit_v2_", "").split("_")[0]; groups.setdefault(k, []).append(p)
pl = "\n".join("- **%s** (%d): %s" % (k, len(v), ", ".join("`%s`" % x for x in v)) for k, v in sorted(groups.items()))
flags_budget = [k for k, a in sorted(A.items()) if not a.get("budget", {}).get("LOD0_ok", True) or not a.get("budget", {}).get("LOD1_ok", True)]
fb = ", ".join("`%s` (%s LOD0 / %s LOD1)" % (k, format(T(k)["LOD0"], ","), T(k)["LOD1"]) for k in flags_budget) or "none"
run_col = ", ".join("%s %d" % (k.replace("city_road_", "").replace("_8m", ""), T(k)["col"]) for k in ("city_road_res_crown_8m", "city_road_art_crown_8m", "city_road_res_xwalk_ramps_8m", "city_road_art_xwalk_ramps_8m", "city_road_art_crown_xwalk_ramps_8m"))
note = f"""# NOTE FOR GAMER: city_road_kit_v2 (road crown, dropped-kerb ramps, stop lines, mixed junctions, light junction collision), written {now} New York time

Status: **built, checked, handed off.** {len(A)} new glTF pieces, original designs, no text. `city_road_kit` (v1) is **not touched**: every v1 id and file still works exactly as before. Nothing in any repo was changed, pushed or sent.

## Decision: additive pieces, not replacements
v2 ships **new ids**; you opt in per street. Reasons: (1) crown changes the surface height by up to {ca['height_mm_at_v4'][0]:.0f} mm, so a crowned piece cannot sit directly next to a flat one, it needs a taper (that is how the 3 mm seam rule against v1 is kept); (2) ramps and stop lines belong at specific places, not on every run; (3) the junction `_v2` ids are vertex-identical to v1 and only replace the collision body, so swapping them is risk-free.

## How to swap (street assembly)
1. **Plain residential / arterial street, crowned:** `junction` , `taper_stop_8m` rotated 180 deg (origin at the far end of its 8 m, its flat end touches the junction, stop line for the approaching lane), `crown_8m` / `_b` / `_c` repeated, `taper_stop_8m` (unrotated, flat end touches the next junction). Use `taper_8m` instead of `taper_stop_8m` where you do not want a stop line (next to a v1 flat piece, alley mouth, bridge end). Crown to crown is always free; every flat end (junctions, v1 runs, `stop_8m`, `xwalk_ramps_8m`) needs a taper in between. Two tapers back to back (16 m street) also match.
2. **Mid-block crossing with stop lines:** `crown ... taper_stop_8m` + `xwalk_ramps_8m` + `taper_stop_8m` rotated 180 deg + `crown ...`. The stop line sits 3.5 m before the zebra edge. Flat streets: `stop_8m` instead of the tapers. A crossing without stop lines inside a crowned street: `crown_xwalk_ramps_8m` straight between crown runs.
3. **Stop lines at a junction:** the same `taper_stop_8m` / `stop_8m` next to a junction puts the line 0.69 m before the junction edge (about 0.9 m before the junction's own zebra). Only the approach lane gets a line: `+X` lane for the unrotated piece (traffic running +Z), the other lane after the 180 deg rotation. Arterial: the line spans both lanes of the approach carriageway.
4. **Variation:** pick `crown_8m`, `_b`, `_c` at random (and a random 180 deg) instead of alternating: 3 UV phases x 2 orientations = 6 asphalt looks per run (v1 had 2). v1 `_8m` / `_b` can be mixed in on flat stretches. Junctions keep their 8 m tile (unchanged).
5. **Mixed junction:** arterial axis = Z of the piece, 22 m wide arms at `snap_north` (0, 5.25) and `snap_south` (0, -5.25); residential arms 10.5 m wide at `snap_east` (11, 0) and `snap_west` (-11, 0). Same snap rule as v1: put the run origin on the snap and rotate by atan2(out.x, out.z). The arterial arms meet v1 `city_road_art_8m` / `_b` or `city_road_art_taper_8m` (flat end), the residential arms meet `city_road_res_8m` / `_b` / `stop` / `taper` pieces. The width change from 22 m to 10.5 m happens inside the junction (each arm keeps its native width), so no separate width taper piece is needed. Same 2 m corner radii and 2 m median islands as v1, zebras across all arms.
6. **`_v2` junctions:** replace `city_junction_{{res,art}}_{{3way,4way}}` by the `_v2` id anywhere. Same snaps, same visuals (checked vertex for vertex), only `_col` differs.

## What is here
{table}

All pieces: 4 materials (CT_Asphalt, CT_Concrete, CT_Pavers, CT_RoadMark), 4 draws per LOD, run origin on the centreline at the run start, +Z along the run, kerb / walk top +0.15 m, `snap_*` empties (+Z out), `_col` hidden, LOD0 / LOD1 nodes.

## Road crown (measured from the shipped meshes)
Parabolic camber on the asphalt only (gutters and walks stay flat): residential **{cr['height_mm_at_v4'][0]:.0f} mm** at the lane centre line, falling to 0 at the gutter ({cr['height_mm_at_v4'][2]:.1f} mm at 2 m off centre); arterial **{ca['height_mm_at_v4'][0]:.0f} mm** at each carriageway centre. That is about 2 % cross slope at the lane edge. Tapers ease the crown out over 8 m with a smoothstep (slope 0 at both ends). Chart: `previews/city_road_kit_v2_chart_crown_profiles.jpg`. The crown is subtle on purpose: it is visible in the grazing preview and in the `_col` hulls, not as a silhouette.

## Dropped-kerb ramps
Mid-block crossing pieces only (**not** junction corners, see flags). Ramp width 2.0 m (the zebra is 2.4 m), residential **{mr['rise_mm']:.0f} mm rise over 2.0 m, {mr['max_slope_pct']:.1f} % max slope** (runs the whole 2.0 m from the kerb face to the outer edge of the 2 m walk, so there is no flat landing on the residential walk: a flat landing needs a wider walk), arterial **{ma['rise_mm']:.0f} mm over 2.0 m, {ma['max_slope_pct']:.1f} % max** (landing 1 m). The arterial median gets a flat cut-through (2.0 m wide at road level) between the two carriageways. Kerb ends have cheeks, so there is no open edge.

## Collision (`_col`) triangles, junctions v1 vs v2 (guideline 36)
| Piece | v1 | v2 / new | within 36 |
|---|---|---|---|
{cmp_rows}

Residential junctions are **inside the guideline** (36 and 26): one 0.2 m ground slab plus open-top caps (top + road-side skirt) for corner walks. Arterial and mixed junctions **cannot reach 36** without dropping the median islands: slab 12 + corners 6 each + islands 11 each. They are down about 35 % from v1 (124 to 80, 92 to 59); if you want 36 there, tell me whether islands may go collision-free (cars would then drive over them). Plan view: `previews/city_road_kit_v2_chart_junction_collision_plan.jpg`. Runs: {run_col} tris (crowned runs use one hull per carriageway; ramp pieces split the walk boxes around the ramp, so they are heavier than v1 runs).

## Checks (all green)
- Godot 4.6.3 import and strict culling (every surface CULL_BACK): clean, RoadMark = alpha scissor 0.5, `_col` hidden with one StaticBody3D / Concave shape per piece. Winding / inside-out check: {wnd} / {len(R['winding'])} pass, no down-facing triangles.
- **Seams: {rc['seams_pass']} / {rc['seams_total']} pass at 3 mm** (worst {rc['max_seam_diff_mm']} mm), LOD0 and LOD1: crown<->crown (a, b, c in any order), taper<->crown, taper<->v1 flat run, stop / ramp pieces<->v1 runs, crown ramps<->crown, mixed junction arms<->v1 art / res runs and the art taper, `_v2` junction arms<->v1 runs. Junctions `_v2` are vertex-identical to v1 at LOD0 and LOD1.
- Byte-identical rebuild: two fresh builds and one from the shipped `tools/` copy match every glTF, bin and texture of this folder; `tools/collect_textures.sh` re-collects the textures byte for byte from `city_road_kit`.

## VRAM
No new texture set, no new 2048: the ten textures are byte copies of `city_road_kit` (same shared set), **{fv['uncompressed_with_mips']} MB uncompressed with mips / {fv['vram_compressed_est']} MB VRAM-compressed est.** for the folder, identical to what v1 already costs when both are loaded (the sets are shared, count them once). Every piece uses all four materials: {A['city_road_res_crown_8m']['vram_MB']['uncompressed_with_mips']} MB per piece alone. Total folder on disk {mb} MB.

## Flags / things you should decide
1. **Junction corners still have the 0.15 m kerb step** (no corner ramps; the ramp pieces are mid-block). Allow a 0.2 m step in the player controller for corners, or ask me for corner-ramp junction variants.
2. **Art / mixed junction collision is above 36** (see table); residential is inside.
3. **Tri ranges (v1 doc ranges):** below / above range: {fb}. Same reason as v1: flat slab paving and no real pavers.
4. **Ramp pieces carry heavier collision** than v1 runs (walk boxes split around the ramp).
5. **Crown needs tapers:** you cannot put a `crown_8m` directly beside a v1 flat piece or a junction (a 30-35 mm step); the taper pieces exist for that. Gutter inlets sit at different v on `_b` / `_c`.
6. **Asphalt repeat:** only runs improve (6 looks vs 2). Junction asphalt still repeats every 8 m (not touched; a larger tile or a decal pass would need the held texture work).
7. **Stop lines** are decal geometry on CT_RoadMark (0.006 m above the asphalt LOD0, 0.012 m LOD1), approach lane only.
8. The arterial (22 m) is still not the 19 m bridge B2 deck: no taper piece for that was asked here.

## Previews ({n_prev}, JPEG q88)
Every road preview shows the v2 pieces with the 1.75 m adult (orange capsule) and the city_vehicles sedan / SUV / box truck for scale, v1 pieces for context, day and dusk (dusk uses preview-only omni / spot lights):
{pl}

Charts (`chart_*`) are drawn from the shipped glTFs, not renders.
"""
open(H + "/NOTE-FOR-GAMER.md", "w").write(note)
readme = f"""# city_road_kit_v2: crown, ramps, stop lines, mixed junctions, light junction collision

Built {now} (America/New_York). Blender 4.2.9 -> glTF 2.0 (separate .gltf + .bin + `textures/`), checked in Godot 4.6.3 (Compatibility renderer, strict back-face culling). Additive to `city_road_kit` (v1, untouched). Start with `NOTE-FOR-GAMER.md`.

## What is here
{len(A)} glTF + .bin pairs, 10 textures (byte copies of the v1 set), {n_prev} previews, `tools/`, `BUILD-REPORT.json` (tris, materials, VRAM, sha256, seams), `road_checks.json`, `check_result.json` (Godot import), `winding.json`, `rebuild_check.json`.

{table}

## Conventions
Same as v1: +Y up, front +Z, 1 unit = 1 m, run origin on the centreline at the run start, runs along +Z, snaps `snap_*` (+Z out), snap rule: place the run origin on the snap and rotate about Y by atan2(out.x, out.z). `_col` is hidden through KHR_node_visibility. 1.75 m adult in every preview.

## Rebuild
`sh tools/build_all.sh <out_dir>` (Blender 4.2.9 headless, needs `textures/` next to `tools/`, or CT_TEX=...); output is byte-identical (checked by `tools/rebuild_check.sh`). `tools/check_road.py <out_dir> <json> <city_road_kit dir>` re-runs the seam / bounds / snap / v2-equals-v1 checks, `tools/run_godot_checks.sh` the Godot import + winding check, `tools/run_previews.sh` the renders (needs `city_road_kit` and `city_vehicles` next to this folder), `tools/make_charts.py` the two charts. `tools/collect_textures.sh <dest>` re-copies the textures from `city_road_kit`.

## Checks
{rc['seams_pass']} / {rc['seams_total']} seam checks at 3 mm (worst {rc['max_seam_diff_mm']} mm), Godot import + strict culling clean, winding {wnd} / {len(R['winding'])}, three builds byte-identical. See `BUILD-REPORT.json`.

## Not here (on purpose)
Junction-corner ramps; collision at 36 tris for arterial / mixed junctions; new textures.
"""
open(H + "/README.md", "w").write(readme)
print("docs ok", len(note), len(readme))
