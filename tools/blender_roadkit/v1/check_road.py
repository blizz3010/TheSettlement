# Geometry checks for the road kit glTFs (numpy only).  python3 check_road.py <gltf_dir> <out.json>
#  1. no downward-facing triangles (all kit surfaces are tops/sides; bottoms are never modelled)
#  2. seam check: the top-surface height profile on each piece's boundary must match its neighbour (runs <-> junctions, run <-> run), tol 3 mm
#  3. bounds / snap markers: LOD0 and LOD1 bounding boxes agree, snap_* empties sit on the bounding box and point out of the piece
import json, sys, os, numpy as np
D, OUTJ = sys.argv[1], sys.argv[2]
def load(path):
    g = json.load(open(path)); b = open(os.path.join(os.path.dirname(path), g['buffers'][0]['uri']), 'rb').read()
    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]; dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a['componentType']]
        arr = np.frombuffer(b, dt, a['count'] * n, off); return arr.reshape(-1, n) if n > 1 else arr
    out = {}; snaps = {}
    for nd in g['nodes']:
        if 'mesh' in nd:
            tr = []; 
            for p in g['meshes'][nd['mesh']]['primitives']:
                P = acc(p['attributes']['POSITION']).astype(np.float64); I = acc(p['indices']).reshape(-1, 3); mname = g['materials'][p['material']]['name'] if 'material' in p else 'none'
                tr.append((mname, P[I]))
            out[nd['name']] = tr
        elif nd['name'].startswith('snap_'):
            q = nd.get('rotation', [0, 0, 0, 1]); x, y, z, w = q; fwd = np.array([2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)])
            snaps[nd['name']] = {"pos": [round(float(c), 4) for c in nd.get('translation', [0, 0, 0])], "out": [round(float(c), 3) for c in fwd]}
    return out, snaps
def height_profile(tr, pts):
    """max top height (y) over non-roadmark triangles at each (x, z) sample"""
    H = np.full(len(pts), np.nan)
    for m, T in tr:
        if m == 'CT_RoadMark': continue
        A, B, C = T[:, 0], T[:, 1], T[:, 2]
        n = np.cross(B - A, C - A); up = n[:, 1] > 1e-12; A, B, C, n = A[up], B[up], C[up], n[up]
        for i, (px, pz) in enumerate(pts):
            d1 = (B[:, 0] - A[:, 0]) * (pz - A[:, 2]) - (B[:, 2] - A[:, 2]) * (px - A[:, 0]); d2 = (C[:, 0] - B[:, 0]) * (pz - B[:, 2]) - (C[:, 2] - B[:, 2]) * (px - B[:, 0]); d3 = (A[:, 0] - C[:, 0]) * (pz - C[:, 2]) - (A[:, 2] - C[:, 2]) * (px - C[:, 0])
            ins = ((d1 >= -1e-9) & (d2 >= -1e-9) & (d3 >= -1e-9)) | ((d1 <= 1e-9) & (d2 <= 1e-9) & (d3 <= 1e-9))
            if ins.any():
                a, b, c, nn = A[ins], B[ins], C[ins], n[ins]; y = a[:, 1] - (nn[:, 0] * (px - a[:, 0]) + nn[:, 2] * (pz - a[:, 2])) / nn[:, 1]; h = y.max()
                H[i] = h if np.isnan(H[i]) else max(H[i], h)
    return H
R = {"pieces": {}, "seams": []}; G = {}
files = sorted(f for f in os.listdir(D) if f.endswith('.gltf'))
for f in files:
    ID = f[:-5]; meshes, snaps = load(os.path.join(D, f)); G[ID] = meshes; info = {}
    for nm, tr in meshes.items():
        T = np.vstack([t for _, t in tr]); n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); ln = np.linalg.norm(n, axis=1); good = ln > 1e-12; nn = n[good] / ln[good][:, None]
        info[nm] = {"tris": int(len(T)), "down_facing": int((nn[:, 1] < -0.5).sum()), "degenerate": int((~good).sum()), "bbox_min": [round(float(v), 3) for v in T.reshape(-1, 3).min(0)], "bbox_max": [round(float(v), 3) for v in T.reshape(-1, 3).max(0)]}
    l0, l1 = info[ID + '_LOD0'], info[ID + '_LOD1']
    info['lod_bbox_match'] = bool(np.allclose(l0['bbox_min'][:1] + l0['bbox_min'][2:], l1['bbox_min'][:1] + l1['bbox_min'][2:], atol=0.02) and np.allclose(l0['bbox_max'], l1['bbox_max'], atol=0.02))
    info['snaps'] = snaps
    bmn, bmx = np.array(l0['bbox_min']), np.array(l0['bbox_max']); bad = []
    for n_, sp in snaps.items():
        p, o = np.array(sp['pos']), np.array(sp['out'])
        if abs(p[1]) > 1e-3: bad.append((n_, 'not on ground'))
        ax = int(np.argmax(np.abs(o)))                                                   # outward axis must be horizontal and the snap must sit on that side of the bbox
        if ax == 1: bad.append((n_, 'points up/down')); continue
        side = bmx[ax] if o[ax] > 0 else bmn[ax]
        if abs(p[ax] - side) > 0.30: bad.append((n_, 'not on bbox face (%.2f vs %.2f)' % (p[ax], side)))
    info['snap_problems'] = bad; R["pieces"][ID] = info
def prof(ID, axis_pts, lod='LOD0'): return height_profile(G[ID][ID + '_' + lod], axis_pts)
def seam(name, a, b, tol=0.003):
    ok = np.isfinite(a) & np.isfinite(b); d = float(np.abs(a[ok] - b[ok]).max()) if ok.any() else 99.0
    R["seams"].append({"seam": name, "samples": int(ok.sum()), "max_height_diff_m": round(d, 4), "pass": bool(d <= tol and ok.sum() > 20)})
e = 0.002
for kind, Hh in (("res", 5.25), ("art", 11.0)):
    xs = np.arange(-Hh + 0.03, Hh, 0.06)
    for lod in ("LOD0", "LOD1"):
        run = "city_road_%s_8m" % kind; j4 = "city_junction_%s_4way" % kind; j3 = "city_junction_%s_3way" % kind
        end = prof(run, [(x, 8 - e) for x in xs], lod); start = prof(run, [(x, e) for x in xs], lod)
        seam("%s run end(v=8) vs run start(v=0) [%s]" % (kind, lod), end, start)
        seam("%s run end vs 4way arm edge N [%s]" % (kind, lod), end, prof(j4, [(x, Hh - e) for x in xs], lod))
        seam("%s run start vs 4way arm edge S [%s]" % (kind, lod), start, prof(j4, [(x, -Hh + e) for x in xs], lod))
        seam("%s 4way E edge vs run [%s]" % (kind, lod), end, prof(j4, [(Hh - e, x) for x in xs], lod))
        seam("%s 3way S edge vs run [%s]" % (kind, lod), start, prof(j3, [(x, -Hh + e) for x in xs], lod))
        seam("%s 3way E edge vs run [%s]" % (kind, lod), end, prof(j3, [(Hh - e, x) for x in xs], lod))
        seam("%s 3way W edge vs run [%s]" % (kind, lod), end, prof(j3, [(-Hh + e, x) for x in xs], lod))
        seam("%s run variant b end vs run start [%s]" % (kind, lod), prof(run + "_b", [(x, 8 - e) for x in xs], lod), start)
        seam("%s run crosswalk end vs run start [%s]" % (kind, lod), prof("city_road_%s_crosswalk_8m" % kind, [(x, 8 - e) for x in xs], lod), start)
R["all_pass"] = bool(all(not i["snap_problems"] for i in R["pieces"].values()) and all(s["pass"] for s in R["seams"]) and all(i[k]["down_facing"] == 0 and i[k]["degenerate"] == 0 for i in R["pieces"].values() for k in i if k.startswith("city_") and not k.endswith("_col")) and all(i["lod_bbox_match"] for i in R["pieces"].values()))
json.dump(R, open(OUTJ, "w"), indent=1)
print("seams", sum(s["pass"] for s in R["seams"]), "/", len(R["seams"]), "all_pass", R["all_pass"])
for s in R["seams"]:
    if not s["pass"]: print("FAIL", s)
for ID, i in R["pieces"].items():
    for k, v in i.items():
        if k.startswith("city_") and not k.endswith("_col") and (v["down_facing"] or v["degenerate"]): print("DOWN/DEGEN", ID, k, v["down_facing"], v["degenerate"])
    if i["snap_problems"]: print("SNAP", ID, i["snap_problems"])
    if not i["lod_bbox_match"]: print("LOD BBOX", ID, i[ID + "_LOD0"]["bbox_min"], i[ID + "_LOD0"]["bbox_max"], i[ID + "_LOD1"]["bbox_min"], i[ID + "_LOD1"]["bbox_max"])
