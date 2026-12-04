#!/usr/bin/env python3
"""Writes BUILD-REPORT.json for a Neon Market hand-off folder (tris of every node, materials, draws, VRAM, sha256, markers, budget check, city-wide texture VRAM).
usage: python3 finalize_report.py <handoff_dir>     (reads tools/final_cfg.json; needs check_result.json, winding.json, rebuild_check.json produced by the shipped check scripts)"""
import json, os, glob, subprocess, sys
from PIL import Image
H = os.path.abspath(sys.argv[1]); CFG = json.load(open(H + "/tools/final_cfg.json")); GROUP = CFG["group"]
subprocess.run(["python3", H + "/tools/make_report.py", H, GROUP, H + "/tools/budgets.json", "--godot", H + "/check_result.json", "--winding", H + "/winding.json", "--rebuild", H + "/rebuild_check.json"], check=True, stdout=subprocess.DEVNULL)
r = json.load(open(H + "/BUILD-REPORT.json"))
def node_sums(a, lod):
    t = 0; draws = 0
    for n, d in a["nodes"].items():
        if n.endswith("_LOD%d" % lod): t += d["tris"]; draws += d["primitives"]
    return t, draws
chk = json.load(open(H + "/check_result.json"))
for k, a in r["assets"].items():
    t0, d0 = node_sums(a, 0); t1, d1 = node_sums(a, 1); t2, d2 = node_sums(a, 2)
    a["tris_all_nodes"] = {"LOD0": t0, "LOD1": t1, "LOD2": t2}; a["draws_all_nodes_est"] = {"LOD0": d0, "LOD1": d1, "LOD2": d2}
    a["gameplay_markers"] = sorted(a["markers"]); a["col_bodies"] = [{"node": b["parent"], "tris": b["tris"], "child_of_leaf_node": b["under_leaf_node"]} for b in chk[k]["col"]["bodies"]]
A = r["assets"]
doc = {"LOD0": CFG["doc_lod0"], "LOD1": CFG["doc_lod1"], "source": CFG["doc_source"]}
def tot(ids, key): return sum(A[i]["tris_all_nodes"][key] for i in ids)
def drw(ids, key): return sum(A[i]["draws_all_nodes_est"][key] for i in ids)
base, dressed = CFG["base"], CFG["dressed"]
r["store_totals"] = {
    "shell_plus_interior": {"pieces": base, "tris": {"LOD0": tot(base, "LOD0"), "LOD1": tot(base, "LOD1"), "LOD2": A[base[0]]["tris_all_nodes"]["LOD2"]}, "draws_est": {"LOD0": drw(base, "LOD0"), "LOD1": drw(base, "LOD1")}},
    "fully_dressed_as_in_previews": {"pieces": dressed, "tris": {"LOD0": tot(dressed, "LOD0"), "LOD1": tot(dressed, "LOD1")}, "draws_est": {"LOD0": drw(dressed, "LOD0"), "LOD1": drw(dressed, "LOD1")}, "note": CFG.get("dressed_note", "")},
    "doc_budget": doc,
    "dressed_LOD0_in_range": doc["LOD0"][0] <= tot(dressed, "LOD0") <= doc["LOD0"][1], "dressed_LOD1_ok": tot(dressed, "LOD1") <= doc["LOD1"],
    "note": "Draw estimate = (mesh node x material) pairs per LOD, shadows excluded, no instancing. Repeated props are MultiMesh-able."}
root = os.path.dirname(H); seen = {}; others = {os.path.basename(f) for d in glob.glob(root + '/city_*') if os.path.basename(d) != os.path.basename(H) for f in glob.glob(d + '/textures/*')}
for d in sorted(glob.glob(root + "/city_*")):
    for f in sorted(glob.glob(d + "/textures/*.jpg") + glob.glob(d + "/textures/*.png")):
        n = os.path.basename(f)
        if n in seen: continue
        w, h = Image.open(f).size; seen[n] = (os.path.basename(d), w * h * 4 * 4 / 3 / 1e6)
tot_ = sum(v[1] for v in seen.values()); mine = sum(v[1] for n, v in seen.items() if n not in others and os.path.exists(H + '/textures/' + n))
r["texture_vram_city_wide"] = {"unique_textures_over_all_handoffs": len(seen), "uncompressed_with_mips_MB": round(tot_, 1), "compressed_est_MB": round(tot_ / 4, 1), "new_in_this_folder_uncompressed_MB": round(mine, 1), "new_in_this_folder_compressed_est_MB": round(mine / 4, 1),
    "plan_target_MB": {"uncompressed": 200, "compressed": 60}, "note": "same model as the other hand-offs; shared sets counted once; the held cuts (pavers / brick / asphalt) are NOT applied; Gamer imports with VRAM compression"}
r["day_night"] = {"rule": CFG["day_night"], "night_renders": "previews/*dusk* use preview-only lights; the assets contain no lights, only mk_light_* markers."}
json.dump(r, open(H + '/BUILD-REPORT.json', 'w'), indent=1)
print(json.dumps(r["store_totals"]["shell_plus_interior"]), json.dumps(r["store_totals"]["fully_dressed_as_in_previews"]["tris"]), r["store_totals"]["fully_dressed_as_in_previews"]["draws_est"], r["folder_texture_vram_MB"], r["texture_vram_city_wide"]["uncompressed_with_mips_MB"], r["texture_vram_city_wide"]["compressed_est_MB"], r["total_MB_folder"])
for k, a in sorted(A.items()): print(k, a["tris_all_nodes"], a["draws_all_nodes_est"]["LOD0"], a["material_count"], a["vram_MB"]["uncompressed_with_mips"], a["vram_MB"]["vram_compressed_est"], len(a["markers"]))
