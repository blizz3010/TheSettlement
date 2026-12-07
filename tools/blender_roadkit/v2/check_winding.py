# Winding / culling check for city_atm glTFs (no body reference needed).
#   per mesh: (a) triangle geometric normal vs stored vertex normal  -> % agreeing (must be 100 for back-face culling to be right)
#             (b) welded (1e-5) connected components: closed -> signed volume (negative = inside-out)
#                 open -> listed with area, centre and mean outward-ness for manual review (glass, sign quads, key plates are open sheets)
# usage: python3 check_winding.py file.gltf ...      (run in the gltf dir)
import json, sys, os, numpy as np
def load(path):
    g = json.load(open(path)); d = os.path.dirname(os.path.abspath(path)); b = open(os.path.join(d, g['buffers'][0]['uri']), 'rb').read()
    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]; dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a['componentType']]
        arr = np.frombuffer(b, dt, a['count'] * n, off, ) if v.get('byteStride') is None else None
        if arr is None:
            st = v['byteStride']; raw = np.frombuffer(b, np.uint8, v['byteLength'], v.get('byteOffset', 0))
            arr = np.stack([np.frombuffer(raw[i * st + a.get('byteOffset', 0):i * st + a.get('byteOffset', 0) + 4 * n].tobytes(), dt) for i in range(a['count'])]).ravel()
        return arr.reshape(-1, n) if n > 1 else arr
    res = {}
    for ni, nd in enumerate(g['nodes']):
        if 'mesh' not in nd: continue
        m = g['meshes'][nd['mesh']]; P = []; N = []; I = []; base = 0
        for p in m['primitives']:
            v = acc(p['attributes']['POSITION']); n = acc(p['attributes']['NORMAL']); idx = acc(p['indices']).reshape(-1, 3).astype(np.int64)
            P.append(v); N.append(n); I.append(idx + base); base += len(v)
        res[nd['name']] = (np.vstack(P).astype(np.float64), np.vstack(N).astype(np.float64), np.vstack(I))
    return res
def components(P, I):
    key = {}; 
    W = np.zeros(len(P), int)
    q = np.round(P / 1e-5).astype(np.int64)
    for i, k in enumerate(map(tuple, q)): W[i] = key.setdefault(k, len(key))
    F = W[I]; par = list(range(len(key)))
    def f(x):
        while par[x] != x: par[x] = par[par[x]]; x = par[x]
        return x
    for a, b, c in F: par[f(a)] = f(b); par[f(b)] = f(c)
    comp = np.array([f(a) for a in F[:, 0]]); return F, comp
out = {}
for path in sys.argv[1:]:
    R = load(path); rep = {"meshes": {}, "bad_normals": [], "inside_out_closed": [], "open_components": []}
    for name, (P, N, I) in R.items():
        if name.endswith("_col"): kind = "col"
        else: kind = "LOD1" if name.endswith("_LOD1") else "LOD0"
        a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]; gn = np.cross(b - a, c - a); area = np.linalg.norm(gn, axis=1) / 2
        vn = N[I[:, 0]] + N[I[:, 1]] + N[I[:, 2]]; ok = (gn * vn).sum(1) > 0; nz = area > 1e-12
        agree = float(ok[nz].mean() * 100) if nz.any() else 100.0
        F, comp = components(P, I); nclosed = 0; nopen = 0
        for cid in np.unique(comp):
            sel = comp == cid; ff = F[sel]
            edges = {}
            for t in ff:
                for e in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])): edges[e] = edges.get(e, 0) + 1
            closed = all(edges.get((e[1], e[0]), 0) == cnt for e, cnt in edges.items())
            Pw = P[I[sel]]; vol = float(np.einsum('ij,ij->i', Pw[:, 0], np.cross(Pw[:, 1], Pw[:, 2])).sum() / 6)
            if closed:
                nclosed += 1
                if vol <= 0: rep["inside_out_closed"].append([name, round(vol, 8)])
            else:
                nopen += 1; ar = float(area[sel].sum()); ctr = Pw.reshape(-1, 3).mean(0)
                rep["open_components"].append([name, int(sel.sum()), round(ar, 5), [round(x, 3) for x in ctr], round(vol, 8)]) if kind != "LOD1" else None
        rep["meshes"][name] = {"kind": kind, "tris": int(len(I)), "normal_winding_agree_pct": round(agree, 3), "closed_components": nclosed, "open_components": nopen}
        if agree < 99.99: rep["bad_normals"].append([name, round(agree, 3)])
    rep["pass"] = (not rep["bad_normals"]) and (not rep["inside_out_closed"]); out[os.path.basename(path)] = rep
print(json.dumps(out, indent=1))
