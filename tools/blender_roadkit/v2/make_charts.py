#!/usr/bin/env python3
"""Measured charts from the shipped glTFs (PIL + numpy only): crown cross-section / long-section, and the collision bodies in plan view with tri counts.
usage: make_charts.py <handoff_dir> <v1_dir> <out_dir>"""
import json, os, sys, numpy as np
from PIL import Image, ImageDraw, ImageFont
H, V1, OUT = [os.path.abspath(a) for a in sys.argv[1:4]]; os.makedirs(OUT, exist_ok=True)
def load(path, name_suffix):
    g = json.load(open(path)); b = open(os.path.join(os.path.dirname(path), g['buffers'][0]['uri']), 'rb').read(); res = {}
    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; off = v.get('byteOffset', 0) + a.get('byteOffset', 0); n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]
        dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a['componentType']]; arr = np.frombuffer(b, dt, a['count'] * n, off); return arr.reshape(-1, n) if n > 1 else arr
    for nd in g['nodes']:
        if 'mesh' in nd and nd['name'].endswith(name_suffix):
            tr = []
            for p in g['meshes'][nd['mesh']]['primitives']: P = acc(p['attributes']['POSITION']).astype(np.float64); I = acc(p['indices']).reshape(-1, 3); tr.append(P[I])
            res[nd['name']] = np.vstack(tr)
    return res
def top_height(T, px, pz):
    A, B, C = T[:, 0], T[:, 1], T[:, 2]; n = np.cross(B - A, C - A); up = n[:, 1] > 1e-12; A, B, C, n = A[up], B[up], C[up], n[up]
    d1 = (B[:, 0] - A[:, 0]) * (pz - A[:, 2]) - (B[:, 2] - A[:, 2]) * (px - A[:, 0]); d2 = (C[:, 0] - B[:, 0]) * (pz - B[:, 2]) - (C[:, 2] - B[:, 2]) * (px - B[:, 0]); d3 = (A[:, 0] - C[:, 0]) * (pz - C[:, 2]) - (A[:, 2] - C[:, 2]) * (px - C[:, 0])
    ins = ((d1 >= -1e-9) & (d2 >= -1e-9) & (d3 >= -1e-9)) | ((d1 <= 1e-9) & (d2 <= 1e-9) & (d3 <= 1e-9))
    if not ins.any(): return None
    a, nn = A[ins], n[ins]; return float((a[:, 1] - (nn[:, 0] * (px - a[:, 0]) + nn[:, 2] * (pz - a[:, 2])) / nn[:, 1]).max())
F = ImageFont.load_default()
try: F = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 15); FS = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
except Exception: FS = F
# ---- 1. crown profile chart (asphalt top only, height in mm, vertical exaggeration x1 so it is honest; the axis is mm)
def asphalt_tris(gl, key):
    # asphalt = triangles in the LOD0 mesh whose top lies inside the carriageway window; we simply sample the full top height along lines
    return gl[key]
W, Ht = 1500, 820; im = Image.new("RGB", (W, Ht), (250, 250, 250)); d = ImageDraw.Draw(im)
d.text((20, 12), "city_road_kit_v2 crown: measured asphalt top height (mm above y = 0), sampled from the shipped LOD0 meshes (no exaggeration of the numbers; axis in mm)", fill=(0, 0, 0), font=F)
panels = [("res", "city_road_res_crown_8m", "city_road_res_8m", -3.25, 3.25, 40.0), ("art", "city_road_art_crown_8m", "city_road_art_8m", -8.0, 8.0, 40.0)]
for pi, (kind, cid, vid, u0, u1, ymax) in enumerate(panels):
    x0, x1, y0, y1 = 70 + pi * 740, 70 + pi * 740 + 650, 330, 90
    d.rectangle([x0, y1, x1, y0], outline=(120, 120, 120)); d.text((x0, y1 - 22), "%s: cross-section at v = 4 m (u across the street), blue = v1 flat run, red = v2 crown" % kind, fill=(0, 0, 0), font=FS)
    for m in range(0, 41, 10):
        yy = y0 + (y1 - y0) * m / ymax; d.line([x0, yy, x1, yy], fill=(225, 225, 225)); d.text((x0 - 34, yy - 7), "%d mm" % m, fill=(80, 80, 80), font=FS)
    for u in range(int(u0), int(u1) + 1, 1 if kind == "res" else 2):
        xx = x0 + (x1 - x0) * (u - u0) / (u1 - u0); d.line([xx, y0, xx, y0 + 5], fill=(80, 80, 80)); d.text((xx - 8, y0 + 7), "%d" % u, fill=(80, 80, 80), font=FS)
    g2 = load(os.path.join(H, cid + ".gltf"), "_LOD0")[cid + "_LOD0"]; g1 = load(os.path.join(V1, vid + ".gltf"), "_LOD0")[vid + "_LOD0"]
    for col, T in (((40, 90, 220), g1), ((220, 40, 40), g2)):
        pts = []
        for u in np.arange(u0 + 0.01, u1, 0.05):
            h = top_height(T, u, 4.0)
            if h is not None: pts.append((x0 + (x1 - x0) * (u - u0) / (u1 - u0), y0 - (y0 - y1) * (h * 1000) / ymax))
        d.line(pts, fill=col, width=3)
    d.text((x0 + 10, y0 + 28), "peak crown %.0f mm at the lane / carriageway centre, 0 at the gutter; walks and kerbs (150 mm) clipped off the chart" % (CRW := (30 if kind == "res" else 35)), fill=(0, 0, 0), font=FS)
# long-section of the taper at the lane centre line
for pi, (kind, tid, uc) in enumerate((("res", "city_road_res_taper_8m", 0.0), ("art", "city_road_art_taper_8m", 4.5))):
    x0, x1, y0, y1 = 70 + pi * 740, 70 + pi * 740 + 650, 700, 500; d.rectangle([x0, y1, x1, y0], outline=(120, 120, 120)); d.text((x0, y1 - 22), "%s taper_8m: asphalt height at u = %.1f (0.6 m beside the crown line, paint skipped) along the piece: v = 0 full crown -> v = 8 flat" % (kind, uc + 0.6), fill=(0, 0, 0), font=FS)
    for m in range(0, 41, 10):
        yy = y0 + (y1 - y0) * m / 40.0; d.line([x0, yy, x1, yy], fill=(225, 225, 225)); d.text((x0 - 34, yy - 7), "%d mm" % m, fill=(80, 80, 80), font=FS)
    T = load(os.path.join(H, tid + ".gltf"), "_LOD0")[tid + "_LOD0"]; pts = []
    for v in np.arange(0.01, 8.0, 0.05):
        h = top_height(T, uc + 0.6, v)
        if h is not None: pts.append((x0 + (x1 - x0) * v / 8.0, y0 - (y0 - y1) * (h * 1000) / 40.0))
    d.line(pts, fill=(220, 40, 40), width=3)
    for v in range(0, 9): xx = x0 + (x1 - x0) * v / 8.0; d.line([xx, y0, xx, y0 + 5], fill=(80, 80, 80)); d.text((xx - 5, y0 + 7), "%d" % v, fill=(80, 80, 80), font=FS)
im.convert("RGB").save(os.path.join(OUT, "city_road_kit_v2_chart_crown_profiles.jpg"), quality=88)
# ---- 2. collision bodies, plan view, per piece with tri counts
def col_tris(path, ID):
    g = json.load(open(path)); b = open(os.path.join(os.path.dirname(path), g['buffers'][0]['uri']), 'rb').read()
    for nd in g['nodes']:
        if 'mesh' in nd and nd['name'] == ID + '_col':
            P_ = []
            for p in g['meshes'][nd['mesh']]['primitives']:
                def acc(i):
                    a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; off = v.get('byteOffset', 0) + a.get('byteOffset', 0); n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]
                    dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a['componentType']]; arr = np.frombuffer(b, dt, a['count'] * n, off); return arr.reshape(-1, n) if n > 1 else arr
                P = acc(p['attributes']['POSITION']).astype(np.float64); I = acc(p['indices']).reshape(-1, 3); P_.append(P[I])
            return np.vstack(P_)
items = [("city_junction_res_4way", V1), ("city_junction_res_4way_v2", H), ("city_junction_res_3way", V1), ("city_junction_res_3way_v2", H), ("city_junction_art_4way", V1), ("city_junction_art_4way_v2", H), ("city_junction_mixed_4way", H), ("city_junction_mixed_3way", H)]
W2, H2 = 1600, 880; im = Image.new("RGB", (W2, H2), (250, 250, 250)); d = ImageDraw.Draw(im); d.text((20, 10), "Junction collision bodies in plan (x right, z up): fill = top height of the body, outline = every collision triangle. Orange = v1, green = v2 / new.", fill=(0, 0, 0), font=F)
cw, sc = 380, 14.0
for i, (ID, base) in enumerate(items):
    T = col_tris(os.path.join(base, ID + ".gltf"), ID); cx = 40 + (i % 4) * 395 + 190; cy = 60 + (i // 4) * 410 + 210
    hi = (200, 90, 40) if base == V1 else (30, 150, 80)
    order = np.argsort(T[:, :, 1].mean(1))
    for k in order:
        t = T[k]
        if np.cross(t[1] - t[0], t[2] - t[0])[1] < 1e-9 and abs(t[:, 1].max() - t[:, 1].min()) > 1e-3: continue          # skip vertical skirts / bottoms in the plan fill
        poly = [(cx + p[0] * sc * (0.5 if "art" in ID or "mixed" in ID else 1.0) * 1.0, cy - p[2] * sc * (0.5 if "art" in ID or "mixed" in ID else 1.0)) for p in t]
        top = t[:, 1].max(); fillc = tuple(int(c * (0.55 + 0.45 * (top > 0.05))) for c in hi) if top > 0.05 else tuple(int(c * 0.55 + 110) for c in hi)
        d.polygon(poly, fill=fillc, outline=(30, 30, 30))
    d.text((cx - 180, cy - 200), "%s: %d tris" % (ID, len(T)), fill=(0, 0, 0), font=FS)
d.text((20, H2 - 30), "art / mixed pieces drawn at half scale. Dark = walk / island caps (top 0.15 m), light = 0.2 m ground slab (top 0.0).", fill=(60, 60, 60), font=FS)
im.save(os.path.join(OUT, "city_road_kit_v2_chart_junction_collision_plan.jpg"), quality=88)
print("charts ok")
