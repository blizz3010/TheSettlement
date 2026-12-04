# Writes BUILD-REPORT.json from the exported glTFs in a hand-off folder: tris, sizes, sha256, material count, markers/snaps, per-asset VRAM.
#   python3 make_report.py <handoff_dir> <group_name> <budgets.json> [--godot f.json ...] [--winding f.json ...] [--rebuild f.json]
#   budgets.json: {"<id>": [lod0_min, lod0_max, lod1_max], ...}   (ids without an entry are listed without a budget check)
import json, os, sys, glob, hashlib
from PIL import Image
H, GROUP, BUD = sys.argv[1], sys.argv[2], json.load(open(sys.argv[3]))
opts = {}; cur = None
for a in sys.argv[4:]:
    if a.startswith("--"): cur = a[2:]; opts[cur] = []
    else: opts[cur].append(a)
sha = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
MB = 1e6
def tex_mb(path):
    w, h = Image.open(path).size; unc = w * h * 4 * 4 / 3 / MB; return unc, unc / 4
IDS = sorted(os.path.basename(g)[:-5] for g in glob.glob(os.path.join(H, "*.gltf")))
rep = {"asset_group": GROUP, "units": "meters", "up": "+Y (glTF)", "front": "+Z (glTF) = Blender -Y", "budget_source": "docs/raid_city/05_tech_and_budgets.md + city_asset_plan.md section 3",
       "vram_model": "RGBA8 with full mip chain = w*h*4*4/3 bytes (uncompressed); VRAM-compressed (BC7/DXT) estimated at 1/4. Textures shared between assets are counted once in the folder total and in full for each asset that uses them.",
       "low_budget_vram_MB": 1500, "assets": {}}
tot = 0; used_tex = set()
for ID in IDS:
    g = os.path.join(H, ID + ".gltf"); js = json.load(open(g)); a = {"nodes": {}, "markers": {}, "snaps": {}}; acc = js["accessors"]
    for n in js["nodes"]:
        if "mesh" not in n:
            e = {"translation_m": [round(v, 4) for v in n.get("translation", [0, 0, 0])], "rotation_quat": [round(v, 4) for v in n.get("rotation", [0, 0, 0, 1])]}
            if n["name"].startswith("mk_"): a["markers"][n["name"]] = e
            elif n["name"].startswith("snap_"): a["snaps"][n["name"]] = e
            continue
        prims = js["meshes"][n["mesh"]]["primitives"]; t = sum(acc[p["indices"]]["count"] // 3 for p in prims)
        mn = [min(acc[p["attributes"]["POSITION"]]["min"][i] for p in prims) for i in range(3)]; mx = [max(acc[p["attributes"]["POSITION"]]["max"][i] for p in prims) for i in range(3)]
        mats = sorted({js["materials"][p["material"]]["name"] for p in prims if "material" in p})
        a["nodes"][n["name"]] = {"tris": t, "primitives": len(prims), "materials": len(mats), "size_xyz_m": [round(mx[i] - mn[i], 3) for i in range(3)], "min": [round(v, 3) for v in mn], "max": [round(v, 3) for v in mx],
                                 "hidden_KHR_node_visibility": bool(n.get("extensions", {}).get("KHR_node_visibility"))}
    l0 = sum(d["tris"] for n, d in a["nodes"].items() if n.startswith(ID) and n.endswith("_LOD0")); l1 = sum(d["tris"] for n, d in a["nodes"].items() if n.startswith(ID) and n.endswith("_LOD1")); a["lod1_ratio"] = round(l1 / l0, 3)
    if ID in BUD:
        lo, hi, l1m = BUD[ID]; a["budget"] = {"LOD0_range": [lo, hi], "LOD1_max": l1m, "LOD0_ok": lo <= l0 <= hi, "LOD0_below_range": l0 < lo, "LOD1_ok": l1 <= l1m}
    a["material_count"] = len(js["materials"]); a["materials"] = [m["name"] for m in js["materials"]]; a["draw_calls_per_LOD"] = len(js["materials"])
    a["double_sided_materials"] = [m["name"] for m in js["materials"] if m.get("doubleSided")]
    a["emissive_materials"] = [m["name"] for m in js["materials"] if "emissiveTexture" in m]
    a["alpha_mask_materials"] = [m["name"] for m in js["materials"] if m.get("alphaMode") == "MASK"]
    a["textures"] = sorted({i["uri"] for i in js.get("images", [])}); used_tex |= set(a["textures"])
    unc = comp = 0.0
    for t in a["textures"]: u, c = tex_mb(os.path.join(H, t)); unc += u; comp += c
    a["vram_MB"] = {"uncompressed_with_mips": round(unc, 1), "vram_compressed_est": round(comp, 1)}
    b = g[:-5] + ".bin"; a["bytes_gltf"] = os.path.getsize(g); a["bytes_bin"] = os.path.getsize(b)
    a["sha256"] = {ID + ".gltf": sha(g), ID + ".bin": sha(b)}; tot += a["bytes_gltf"] + a["bytes_bin"]; rep["assets"][ID] = a
tex = {}; U = C = 0.0
for t in sorted(glob.glob(os.path.join(H, "textures", "*.jpg")) + glob.glob(os.path.join(H, "textures", "*.png"))):
    im = Image.open(t); u, c = tex_mb(t); rel = "textures/" + os.path.basename(t)
    tex[os.path.basename(t)] = {"size": list(im.size), "bytes": os.path.getsize(t), "sha256": sha(t), "vram_MB_uncompressed": round(u, 2), "vram_MB_compressed_est": round(c, 2), "used_by_this_folder": rel in used_tex}
    tot += os.path.getsize(t); U += u; C += c
rep["textures"] = tex
rep["folder_texture_vram_MB"] = {"uncompressed_with_mips": round(U, 1), "vram_compressed_est": round(C, 1),
                                  "share_of_Low_1500MB_uncompressed_pct": round(100 * U / 1500, 1), "share_of_Low_1500MB_compressed_pct": round(100 * C / 1500, 1)}
rep["total_MB_runtime"] = round(tot / MB, 3)
rep["total_MB_folder"] = round(sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(H) for f in fs) / MB, 3)
for key, files in opts.items():
    for f in files:
        if os.path.exists(f):
            d = json.load(open(f)); rep.setdefault(key, {}); rep[key].update(d if key != "winding" else {k: {"pass": v["pass"], "bad_normals": v["bad_normals"], "inside_out_closed": v["inside_out_closed"], "meshes": v["meshes"], "open_components": v["open_components"]} for k, v in d.items()})
json.dump(rep, open(os.path.join(H, "BUILD-REPORT.json"), "w"), indent=1)
for k, v in rep["assets"].items(): print(k, sum(d["tris"] for n, d in v["nodes"].items() if n.startswith(k) and n.endswith("_LOD0")), sum(d["tris"] for n, d in v["nodes"].items() if n.startswith(k) and n.endswith("_LOD1")), v["nodes"].get(k + "_col", {}).get("tris", 0), v["material_count"], v["vram_MB"], v.get("budget", {}).get("LOD0_ok"), v.get("budget", {}).get("LOD1_ok"))
print(rep["total_MB_runtime"], rep["total_MB_folder"], rep["folder_texture_vram_MB"])
