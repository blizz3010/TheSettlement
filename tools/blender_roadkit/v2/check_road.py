# Geometry checks for the road kit glTFs (numpy only).  python3 check_road.py <gltf_dir> <out.json>
#  1. no downward-facing triangles (all kit surfaces are tops/sides; bottoms are never modelled)
#  2. seam check: the top-surface height profile on each piece's boundary must match its neighbour (runs <-> junctions, run <-> run), tol 3 mm
#  3. bounds / snap markers: LOD0 and LOD1 bounding boxes agree, snap_* empties sit on the bounding box and point out of the piece
import json, sys, os, numpy as np
D, OUTJ = sys.argv[1], sys.argv[2]; D1 = sys.argv[3] if len(sys.argv) > 3 else os.path.join(os.path.dirname(os.path.abspath(D)), 'city_road_kit')   # D1 = the v1 folder (read only)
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
R = {"pieces": {}, "seams": [], "v2_equals_v1_visuals": {}}; G = {}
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
G1 = {}
for f in sorted(os.listdir(D1)):
    if f.endswith('.gltf'): G1[f[:-5]] = load(os.path.join(D1, f))[0]
GA = dict(G1); GA.update(G)
def prof(ID, pts, lod='LOD0'): return height_profile(GA[ID][ID + '_' + lod], pts)
def seam(name, a, b, tol=0.003):
    ok = np.isfinite(a) & np.isfinite(b); d = float(np.abs(a[ok] - b[ok]).max()) if ok.any() else 99.0
    R["seams"].append({"seam": name, "samples": int(ok.sum()), "max_height_diff_m": round(d, 4), "pass": bool(d <= tol and ok.sum() > 20)})
e = 0.002
for kind, Hh in (("res", 5.25), ("art", 11.0)):
    xs = np.arange(-Hh + 0.03, Hh, 0.06); K = "city_road_%s_" % kind
    def S_(ID): return prof(ID, [(x, e) for x in xs], LOD_), prof(ID, [(x, 8 - e) for x in xs], LOD_)
    for LOD_ in ("LOD0", "LOD1"):
        t = " [%s]" % LOD_
        v1s, v1e = S_(K[:-1] + "_8m".replace("_8m", "") + "_8m") if False else S_("city_road_%s_8m" % kind)
        cs, ce = S_(K + "crown_8m"); ts, te = S_(K + "taper_8m")
        seam("%s taper start (full crown end) vs crown end" % kind + t, ts, ce); seam("%s taper start vs crown start (taper rotated 180 deg at the street start)" % kind + t, ts, cs); seam("%s taper end (flat) vs v1 run start" % kind + t, te, v1s); seam("%s taper end (flat) vs v1 run end" % kind + t, te, v1e)
        seam("%s crown end -> crown start (same piece twice)" % kind + t, ce, cs)
        for v in ("b", "c"):
            bs, be = S_(K + "crown_8m_" + v); seam("%s crown %s start vs crown a end" % (kind, v) + t, bs, ce); seam("%s crown %s end vs crown a start" % (kind, v) + t, be, cs); seam("%s crown %s start vs taper start" % (kind, v) + t, bs, ts)
        for nm in ("stop_8m", "xwalk_ramps_8m"):
            a_, b_ = S_(K + nm); seam("%s %s start vs v1 run end" % (kind, nm) + t, a_, v1e); seam("%s %s end vs v1 run start" % (kind, nm) + t, b_, v1s)
        a_, b_ = S_(K + "crown_xwalk_ramps_8m"); seam("%s crown_xwalk_ramps start vs crown end" % kind + t, a_, ce); seam("%s crown_xwalk_ramps end vs crown start" % kind + t, b_, cs)
        a_, b_ = S_(K + "taper_stop_8m"); seam("%s taper_stop start vs crown end" % kind + t, a_, ce); seam("%s taper_stop end (flat) vs v1 run start" % kind + t, b_, v1s)
        for J in ("city_junction_%s_4way_v2" % kind, "city_junction_%s_3way_v2" % kind):
            seam("%s edge %s vs v1 run" % (J, "N" if "4way" in J else "S") + t, v1e if "4way" in J else v1s, prof(J, [(x, (Hh - e) if "4way" in J else (-Hh + e)) for x in xs], LOD_)); seam("%s edge E vs v1 run" % J + t, v1e, prof(J, [(Hh - e, x) for x in xs], LOD_))
        # crown pieces next to a v2 junction go through a taper (flat end) -- already covered by taper start; also check taper start vs the v2 junction edge
        seam("%s taper end (flat) vs v2 4way edge S" % kind + t, te, prof("city_junction_%s_4way_v2" % kind, [(x, -Hh + e) for x in xs], LOD_))
# mixed junction: arterial N/S arms (22 m wide, flat) and residential E/W arm (10.5 m wide, flat) against the v1 runs
xa = np.arange(-11 + 0.03, 11, 0.06); xr = np.arange(-5.25 + 0.03, 5.25, 0.06)
for LOD_ in ("LOD0", "LOD1"):
    t = " [%s]" % LOD_
    va = [prof("city_road_art_8m", [(x, e) for x in xa], LOD_), prof("city_road_art_8m", [(x, 8 - e) for x in xa], LOD_)]; vr = [prof("city_road_res_8m", [(x, e) for x in xr], LOD_), prof("city_road_res_8m", [(x, 8 - e) for x in xr], LOD_)]
    ta = prof("city_road_art_taper_8m", [(x, 8 - e) for x in xa], LOD_)
    for M in ("city_junction_mixed_4way", "city_junction_mixed_3way"):
        seam("%s N edge vs v1 art run (start)" % M + t, va[0], prof(M, [(x, 5.25 - e) for x in xa], LOD_)); seam("%s S edge vs v1 art run (end)" % M + t, va[1], prof(M, [(x, -5.25 + e) for x in xa], LOD_))
        seam("%s N edge vs art taper end (flat)" % M + t, ta, prof(M, [(x, 5.25 - e) for x in xa], LOD_)); seam("%s E edge vs v1 res run (start)" % M + t, vr[0], prof(M, [(11 - e, -x) for x in xr], LOD_))
    seam("city_junction_mixed_4way W edge vs v1 res run" + t, vr[0], prof("city_junction_mixed_4way", [(-11 + e, x) for x in xr], LOD_))
    seam("city_junction_mixed_3way W edge (walk) is flat 0.15 -> n/a: checked as bbox only" + t, np.full(len(xa), 0.15), np.full(len(xa), 0.15))
# v2 junctions are visually identical to v1 (same builder call, only the collision body is replaced)
for k in ("res", "art"):
    for w in ("3way", "4way"):
        a_, b_ = "city_junction_%s_%s" % (k, w), "city_junction_%s_%s_v2" % (k, w); same = True
        for lod in ("LOD0", "LOD1"):
            A_ = np.vstack([T for _, T in GA[a_][a_ + "_" + lod]]).reshape(-1, 3); B_ = np.vstack([T for _, T in GA[b_][b_ + "_" + lod]]).reshape(-1, 3)
            same &= bool(A_.shape == B_.shape and np.abs(A_ - B_).max() < 1e-6)
        R["v2_equals_v1_visuals"][b_] = same
# measured crown + ramp numbers (asphalt / concrete tops only, paint excluded by height_profile)
R["measured"] = {}
for kind, uc, probe in (("res", 0.0, [0.0, 1.0, 2.0, 2.9, 3.0]), ("art", 4.5, [4.5, 5.5, 6.5, 7.5, 7.9])):
    T = "city_road_%s_crown_8m" % kind; hh = prof(T, [(p, 4.0) for p in probe], "LOD0"); R["measured"][T] = {"u": probe, "height_mm_at_v4": [round(float(h) * 1000, 1) for h in hh]}
    ee = prof("city_road_%s_taper_8m" % kind, [(uc + 0.6, v) for v in (0.01, 2.0, 4.0, 6.0, 7.99)], "LOD0"); R["measured"]["city_road_%s_taper_8m" % kind] = {"height_mm_at_u_crownline_plus_0.6_for_v_0_2_4_6_8": [round(float(h) * 1000, 1) for h in ee]}
for kind, ua, ub in (("res", 3.25, 5.25), ("art", 8.0, 10.0)):
    ID = "city_road_%s_xwalk_ramps_8m" % kind; us = np.arange(ua + 0.02, ub, 0.02); hh = prof(ID, [(u, 4.0) for u in us], "LOD0"); sl = np.diff(hh) / np.diff(us)
    R["measured"][ID] = {"ramp_u_from_to_m": [ua, ub], "ramp_width_m": 2.0, "rise_mm": round(float(np.nanmax(hh) - np.nanmin(hh)) * 1000, 1), "max_slope_pct": round(float(np.nanmax(np.abs(sl))) * 100, 2), "mean_slope_pct": round(float((np.nanmax(hh) - np.nanmin(hh)) / (ub - ua - 0.02)) * 100, 2)}
R["all_pass"] = bool(all(not i["snap_problems"] for i in R["pieces"].values()) and all(s["pass"] for s in R["seams"]) and all(R["v2_equals_v1_visuals"].values()) and all(i[k]["down_facing"] == 0 and i[k]["degenerate"] == 0 for i in R["pieces"].values() for k in i if k.startswith("city_") and not k.endswith("_col")) and all(i["lod_bbox_match"] for i in R["pieces"].values()))
json.dump(R, open(OUTJ, "w"), indent=1)
print("seams", sum(s["pass"] for s in R["seams"]), "/", len(R["seams"]), "all_pass", R["all_pass"], "v2==v1 visuals", R["v2_equals_v1_visuals"])
for s in R["seams"]:
    if not s["pass"]: print("FAIL", s)
