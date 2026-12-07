#!/usr/bin/env python3
"""Writes BUILD-REPORT.json for city_road_kit_v2: make_report.py (tris of every node, materials, draws, VRAM, sha256, snaps, budget check) + road-specific extras (seams, crown / ramp measurements, collision tris v1 vs v2).
usage: python3 finalize_report.py <handoff_dir>   (needs check_result.json, winding.json, rebuild_check.json, road_checks.json from the shipped check scripts; v1 report read from ../city_road_kit/BUILD-REPORT.json)"""
import json, os, subprocess, sys
H = os.path.abspath(sys.argv[1]); V1 = os.path.join(os.path.dirname(H), "city_road_kit")
subprocess.run(["python3", H + "/tools/make_report.py", H, "city_road_kit_v2", H + "/tools/budgets.json", "--godot", H + "/check_result.json", "--winding", H + "/winding.json", "--rebuild", H + "/rebuild_check.json"], check=True, stdout=subprocess.DEVNULL)
r = json.load(open(H + "/BUILD-REPORT.json")); rc = json.load(open(H + "/road_checks.json")); v1 = json.load(open(V1 + "/BUILD-REPORT.json"))["assets"]; A = r["assets"]
for k, a in A.items():
    t = {n: d["tris"] for n, d in a["nodes"].items()}; a["tris_summary"] = {"LOD0": t[k + "_LOD0"], "LOD1": t[k + "_LOD1"], "col": t[k + "_col"]}
    a["tris_all_nodes"] = {"LOD0": t[k + "_LOD0"], "LOD1": t[k + "_LOD1"], "LOD2": 0}; a["draws_all_nodes_est"] = {"LOD0": a["draws_per_LOD"] if "draws_per_LOD" in a else a["material_count"], "LOD1": a["material_count"], "LOD2": 0}
    a["col_bodies"] = [{"node": b["parent"], "tris": b["tris"], "child_of_leaf_node": b["under_leaf_node"]} for b in r["godot"][k]["col"]["bodies"]]
r["road_checks"] = {"seams_total": len(rc["seams"]), "seams_pass": sum(s["pass"] for s in rc["seams"]), "seam_tolerance_mm": 3, "max_seam_diff_mm": round(max(s["max_height_diff_m"] for s in rc["seams"]) * 1000, 2), "v2_junction_visuals_vertex_identical_to_v1": rc["v2_equals_v1_visuals"], "all_pass": rc["all_pass"], "measured": rc["measured"], "seam_list": rc["seams"]}
cmp_ = {}
for k in ("city_junction_res_4way", "city_junction_res_3way", "city_junction_art_4way", "city_junction_art_3way"):
    n = v1[k]["nodes"][k + "_col"]["tris"]; n2 = A[k + "_v2"]["nodes"][k + "_v2_col"]["tris"]; cmp_[k] = {"v1_col_tris": n, "v2_col_tris": n2, "guideline": 36, "v2_within_guideline": n2 <= 36}
for k in ("city_junction_mixed_4way", "city_junction_mixed_3way"): cmp_[k] = {"v1_col_tris": None, "v2_col_tris": A[k]["nodes"][k + "_col"]["tris"], "guideline": 36, "v2_within_guideline": A[k]["nodes"][k + "_col"]["tris"] <= 36}
r["junction_collision_tris_v1_vs_v2"] = cmp_
r["day_night"] = {"rule": "Nothing in this kit is emissive or lit; markings are alpha-scissor decals (CT_RoadMark, 0.5), asphalt / concrete / pavers are plain PBR. Dusk previews use preview-only lights, the assets contain no light nodes.", "night_renders": "previews/*dusk*"}
r["textures_note"] = "all ten textures are byte copies of city_road_kit (v1); no new texture set, no 2048 added (ct_roadmark_base.png is the existing 2048 x 1024 atlas)"
json.dump(r, open(H + "/BUILD-REPORT.json", "w"), indent=1)
print("report ok", {k: a["tris_summary"] for k, a in sorted(A.items())}, r["folder_texture_vram_MB"], r["total_MB_folder"])
