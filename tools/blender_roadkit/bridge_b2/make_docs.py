#!/usr/bin/env python3
"""usage: docs_nm.py <handoff_dir> <cfg.json>   (generates README.md + NOTE-FOR-GAMER.md numbers from BUILD-REPORT.json; text blocks come from cfg)"""
import json, sys, os, time
H = os.path.abspath(sys.argv[1]); C = json.load(open(sys.argv[2])); R = json.load(open(H + "/BUILD-REPORT.json")); A = R["assets"]; st = R["store_totals"]; tv = R["texture_vram_city_wide"]; fv = R["folder_texture_vram_MB"]
sp = st["shell_plus_interior"]; dr = st["fully_dressed_as_in_previews"]; ID = C["folder"]
assert all(v["pass"] for v in R["winding"].values()) and all(v["identical_to_handoff"] for k,v in R["rebuild"].items() if isinstance(v,dict) and "identical_to_handoff" in v), "checks not clean"
rows = []
for k in sorted(A):
    a = A[k]; t = a["tris_all_nodes"]; c = sum(b["tris"] for b in a["col_bodies"])
    rows.append("| %s | %s / %s / %s | %s | %d (%s) | %s | %s / %s |" % (k, format(t["LOD0"], ","), format(t["LOD1"], ","), format(t["LOD2"], ",") if t["LOD2"] else "-", c, a["material_count"], ", ".join(m.replace("CT_", "") for m in a["materials"]), a["draws_all_nodes_est"]["LOD0"], a["vram_MB"]["uncompressed_with_mips"], a["vram_MB"]["vram_compressed_est"]))
table = "\n".join(rows); n_assets = len(A); n_tex = len(os.listdir(H + "/textures")); n_prev = len(os.listdir(H + "/previews")); mb = round(sum(os.path.getsize(os.path.join(dp, f)) for dp, _, fs in os.walk(H) for f in fs) / 1e6, 1)
now = time.strftime("%a %b %d %Y ~%-I:%M %p")
numbers = f"""## Numbers (Godot import counts; all LODs, every node)
| Asset | LOD0 / LOD1 / LOD2 tris | `_col` tris | Materials | Draws LOD0 (est) | Texture VRAM MB (unc / comp est) |
|---|---|---|---|---|---|
{table}

Per-asset VRAM counts shared textures once per asset; the whole folder is **{fv['uncompressed_with_mips']} MB uncompressed / {fv['vram_compressed_est']} MB compressed est. ({fv['share_of_Low_1500MB_uncompressed_pct']}% / {fv['share_of_Low_1500MB_compressed_pct']}% of the Low 1.5 GB budget)**. New in this folder: {C['new_sets']} ({tv['new_in_this_folder_uncompressed_MB']} MB uncompressed new to the city). {C.get('reuse_text','')}

**Store totals vs doc budget ({st['doc_budget']['source']}):**
- Shell + interior: **{sp['tris']['LOD0']:,} / {sp['tris']['LOD1']:,} / {sp['tris']['LOD2']}** tris, {sp['draws_est']['LOD0']} draws at LOD0 (est.).
- Fully dressed as in the previews ({dr['note']}): **{dr['tris']['LOD0']:,} LOD0 / {dr['tris']['LOD1']:,} LOD1**, about {dr['draws_est']['LOD0']} draws at LOD0 / {dr['draws_est']['LOD1']} at LOD1 without instancing. Target {C.get('target_text','30-50k LOD0 / 10k LOD1')}: **LOD0 {'inside' if st['dressed_LOD0_in_range'] else 'OUTSIDE'} the range, LOD1 {'inside' if st['dressed_LOD1_ok'] else 'OVER'} the budget**.
- City-wide texture VRAM over all hand-offs: **{tv['uncompressed_with_mips_MB']} MB uncompressed / {tv['compressed_est_MB']} MB compressed est.** (plan target 200 / 60; the held pavers / brick / asphalt cuts are not applied)."""
readme = f"""# {ID}: {C['title']}

Built {now} (America/New_York). Blender 4.2.9 -> glTF 2.0 (separate .gltf + .bin + `textures/`), checked in Godot 4.6.3 (Compatibility renderer, strict back-face culling). Near-future look, mid-to-high poly, original English branding only ({C['brand']}; no real brands). Hand LODs, hand `_col` (doors included), `mk_*` markers, no lights or scripts inside the assets.

## What is here
{C['what']}

{n_assets} glTF + .bin pairs, {n_tex} textures, {n_prev} previews (JPEG q88), about {mb} MB.

{numbers}

## Conventions
+Y up, front = +Z, 1 unit = 1 m, 1.75 m adult. Nodes `<id>_LOD0/_LOD1/(_LOD2)`, `<id>_col` hidden via KHR_node_visibility (Godot: hidden MeshInstance + StaticBody3D / Concave); door leaves (and any other moving part) carry `<id>_<leaf>_col` parented to the leaf so collision moves with it. Interaction markers: +Z faces the player. Stand / seat markers (`mk_npc_*`, `mk_seat_*`, `mk_cook_*`): +Z = actor facing. `mk_prop_*`: +Z = the way the prop faces. {C.get('conv_tail','')}

## Markers
{C['markers']}

## Day / night
{R['day_night']['rule']}

## Checks
- Godot 4.6.3 import of every file (`check_result.json`): meshes, nodes, markers, materials, `_col` bodies (incl. under-leaf bodies), culling.
- Strict back-face culling renders: {n_prev} previews in `previews/` ({C.get('prev_text','street day / dusk, LOD1 / LOD2, prop sheets')}), each with the 1.75 m adult capsule and the road kit ({C.get('kit_text','residential run, sidewalk')}).
- Winding check (`winding.json`): {sum(1 for _ in A)} / {sum(1 for _ in A)} pass.
- Rebuild (`rebuild_check.json`): two fresh builds and a build from the shipped tools are byte-identical on every file; {C.get('rebuild_tex_text','the new textures regenerate byte for byte.')}

## Rebuild
`sh tools/build_all.sh <out_dir>` (Blender 4.2.9 + Pillow), `sh tools/run_godot_checks.sh <handoff> <scratch> <out>`, `sh tools/run_previews.sh <handoff> <scratch> <out>`, `sh tools/rebuild_check.sh <handoff> <scratch> <out.json>`, `python3 tools/finalize_report.py <handoff>`. {C.get('rebuild_tail','')}
"""
note = f"""# NOTE FOR GAMER: {ID} ({C['title']}), FINAL, {now} New York time

Folder: /workspace/artie_handoff/{ID}/ ({n_assets} glTF + bin pairs, {n_tex} textures, about {mb} MB, README.md and BUILD-REPORT.json inside). Nothing was pushed, nothing in the repo.

## Doc check (06_assets.md, 01 section 1.7, 02, 05, city_asset_plan.md)
{C['doc_check']}

## What to wire
{C['wire']}

{numbers.replace('## Numbers', '## Numbers')}

## Day / night
{R['day_night']['rule']}

## Checks (all pass)
Godot 4.6.3 import of all {n_assets} files; strict back-face culling renders ({n_prev} previews, JPEG q88, day and dusk, 1.75 m adult + road kit); winding {n_assets} / {n_assets}; two fresh builds and a build from the shipped tools byte-identical, {C.get('rebuild_tex_text','the new textures regenerate byte for byte.')}

## Flags for you
{C['flags']}
"""
open(H + "/README.md", "w").write(readme); open(H + "/NOTE-FOR-GAMER.md", "w").write(note); print("docs written", len(readme), len(note))
