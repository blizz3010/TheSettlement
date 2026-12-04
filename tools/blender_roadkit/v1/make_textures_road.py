#!/usr/bin/env python3
"""Shared city PBR texture sets for the road kit (original art, deterministic numpy + PIL), generated at 2048^2; ct_concrete (all maps), ct_asphalt orm + normal and ct_pavers orm are stored at 1024 (see SMALL).
ORM = R occlusion / G roughness / B metal; normals OpenGL (+Y).
  ct_asphalt   tileable, 8 m per tile (256 px/m): aggregate, hairline cracks, oil stains, a few damp (low-roughness) patches
  ct_concrete  tileable, 2 m per tile, stored 1024 (512 px/m): kerbs, gutters, medians: pores, hairline cracks, stains
  ct_pavers    tileable, 4 m per tile: 8 x 8 flags of 0.5 m with sand joints, per-flag tint, chipped edges
  ct_roadmark  NON-tiling RGBA atlas 2048x1024 (alpha-tested, 256 px/m): zebra, lane lines, stop line, drain grate, manhole
Layout rects (px, top-left origin) -> road_layout.json.   Run: python3 make_textures_road.py [out_dir]"""
import os, sys, json, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "textures")
os.makedirs(OUT, exist_ok=True)
N = 2048
def rng(s): return np.random.default_rng(s)
def vn(cx, cy, seed, n=N):
    g = rng(seed).random((cy, cx))
    def ax(c):
        x = np.linspace(0, c, n, endpoint=False); i = np.floor(x).astype(int); f = x - i
        return i, (i + 1) % c, f * f * (3 - 2 * f)
    ix, jx, fx = ax(cx); iy, jy, fy = ax(cy)
    a = g[np.ix_(iy, ix)]; b = g[np.ix_(iy, jx)]; c = g[np.ix_(jy, ix)]; d = g[np.ix_(jy, jx)]
    fx = fx[None, :]; fy = fy[:, None]
    return ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy).astype(np.float32)
def fbm(seed, oct=5, bx=4, by=None):
    by = by or bx; t = 0; a = 1; s = 0
    for o in range(oct): t = t + a * vn(bx * 2 ** o, by * 2 ** o, seed + o); s += a; a *= .5
    return (t / s).astype(np.float32)
def blur(a, r): return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32) / 255
def srgb(h): h = h.lstrip("#"); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
def nrm(h, s):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5 * s; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .5 * s
    nx, ny, nz = -dx, dy, np.ones_like(h); l = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / l, ny / l, nz / l], -1) * .5 + .5
def img(a, mode="RGB"): return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), mode)
def lerp(a, b, t): return a * (1 - t[..., None]) + b * t[..., None]
# VRAM trim (Gamer, Nov 19 2026): maps generated at 2048 and stored at 1024 where the loss is not visible: all of ct_concrete (2 m tile -> 512 px/m), the ORM of asphalt / pavers, the asphalt normal
SMALL = {"ct_concrete_base", "ct_concrete_orm", "ct_concrete_normal", "ct_asphalt_orm", "ct_asphalt_normal", "ct_pavers_orm"}
def out_img(im, nm): return im.resize((1024, 1024), Image.LANCZOS) if nm in SMALL else im
def save(name, base, ao, rough, metal, h, strength):
    out_img(img(base), name + "_base").save(os.path.join(OUT, name + "_base.jpg"), quality=90)
    m = metal if isinstance(metal, np.ndarray) else np.full_like(ao, metal)
    out_img(img(np.stack([ao, rough, m], -1)), name + "_orm").save(os.path.join(OUT, name + "_orm.jpg"), quality=90)
    out_img(img(nrm(h, strength)), name + "_normal").save(os.path.join(OUT, name + "_normal.jpg"), quality=92)
def wrapline(d, pts, fill, width):
    for ox in (-N, 0, N):
        for oy in (-N, 0, N): d.line([(x + ox, y + oy) for x, y in pts], fill=fill, width=width)
def cracks(count, seed, width=2, length=(120, 600)):
    m = Image.new("L", (N, N), 0); d = ImageDraw.Draw(m); r = rng(seed)
    for _ in range(count):
        x, y = r.random() * N, r.random() * N; a = r.random() * math.tau; pts = [(x, y)]
        for _k in range(int(r.uniform(*length) / 24)):
            a += r.normal(0, .5); x += math.cos(a) * 24; y += math.sin(a) * 24; pts.append((x, y))
        wrapline(d, pts, int(r.uniform(130, 255)), width)
    return np.asarray(m.filter(ImageFilter.GaussianBlur(.8)), np.float32) / 255

def asphalt(seed=3101):
    coarse = vn(700, 700, seed); fine = vn(1400, 1400, seed + 1); mott = fbm(seed + 2, 4, 3, 3); mott2 = fbm(seed + 9, 3, 9, 9)
    agg = np.clip((coarse * .6 + fine * .4 - .62) * 7, 0, 1)                     # light aggregate stones
    pit = np.clip((.30 - fine) * 5, 0, 1)                                        # dark pits
    cr = cracks(18, seed + 3, 2); hair = cracks(60, seed + 4, 1, (60, 300)) * .6
    oil = np.clip((fbm(seed + 5, 4, 6, 6) - .64) * 6, 0, 1); damp = np.clip((fbm(seed + 6, 5, 3, 3) - .66) * 8, 0, 1)
    pat = np.zeros((N, N), np.float32); r = rng(seed + 7)
    for _ in range(5):
        x, y, w, h = r.integers(0, N), r.integers(0, N, endpoint=False), r.integers(200, 520), r.integers(120, 420); pat[y:y + h, x:x + w] = 1
        pat[:, :] = np.maximum(pat, 0)
    pat = blur(pat, 1.2)
    base = srgb("#303135") * (.82 + .36 * mott[..., None]) * (.94 + .12 * mott2[..., None])
    base = lerp(base, srgb("#6a6b70"), agg * .55); base = lerp(base, srgb("#17181a"), np.maximum(pit * .5, np.maximum(cr, hair) * .85))
    base = lerp(base, srgb("#1b1c1f"), oil * .55); base = base * (1 - .09 * pat[..., None]) ; base = lerp(base, base * .62, damp)
    rough = np.clip(.90 - .10 * agg + .05 * pit - .55 * oil * .6 - .32 * damp + .03 * mott, .18, 1)
    ao = np.clip(1 - .5 * pit - .6 * np.maximum(cr, hair) - .08 * (1 - fine), 0, 1)
    h = coarse * .5 + fine * .35 + agg * .5 - cr * 1.6 - hair * .8 - pit * .5 + pat * .04
    save("ct_asphalt", base, ao, rough, 0.0, h, 5.0)

def concrete(seed=3201):
    pore = vn(900, 900, seed); pores = np.clip((.22 - pore) * 8, 0, 1); fine = vn(1600, 1600, seed + 1); mott = fbm(seed + 2, 5, 3, 3)
    cr = cracks(7, seed + 3, 2, (100, 420)); hair = cracks(26, seed + 4, 1, (60, 260)) * .6
    stain = np.clip((fbm(seed + 5, 4, 4, 4) - .58) * 5, 0, 1); drip = np.clip((vn(24, 3, seed + 6) - .6) * 3, 0, 1) * np.clip((fbm(seed + 8, 3, 2, 8) - .45) * 3, 0, 1)
    base = srgb("#8f8e8a") * (.86 + .26 * mott[..., None]) * (.96 + .08 * fine[..., None])
    base = lerp(base, srgb("#4a4a48"), np.maximum(pores * .5, np.maximum(cr, hair) * .8)); base = lerp(base, srgb("#6d6c68"), np.clip(stain * .6 + drip * .5, 0, 1))
    rough = np.clip(.80 - .06 * fine + .1 * pores + .06 * stain, .4, 1); ao = np.clip(1 - .6 * pores - .5 * np.maximum(cr, hair), 0, 1)
    h = fine * .4 + mott * .25 - pores * .6 - cr * 1.3 - hair * .6
    save("ct_concrete", base, ao, rough, 0.0, h, 5.0)

def pavers(seed=3301):
    S = 256; J = 8; n = N // S
    flag = np.zeros((N, N), np.float32); tint = np.zeros((N, N), np.float32); lvl = np.zeros((N, N), np.float32); r = rng(seed)
    yy, xx = np.mgrid[0:N, 0:N]; lx = xx % S; ly = yy % S
    inside = ((lx >= J // 2) & (lx < S - J // 2) & (ly >= J // 2) & (ly < S - J // 2)).astype(np.float32)
    ex = np.minimum(np.minimum(lx - J // 2, S - J // 2 - 1 - lx), np.minimum(ly - J // 2, S - J // 2 - 1 - ly)).astype(np.float32)
    for j in range(n):
        for i in range(n):
            sl = (slice(j * S, (j + 1) * S), slice(i * S, (i + 1) * S)); tint[sl] = r.uniform(-1, 1); lvl[sl] = r.uniform(-1, 1)
    edge = np.clip(1 - ex / 6.0, 0, 1) * inside; chip = np.clip((vn(500, 500, seed + 1) - .72) * 6, 0, 1) * edge
    fine = vn(1500, 1500, seed + 2); mott = fbm(seed + 3, 4, 8, 8); grain = vn(900, 900, seed + 4)
    cr = cracks(26, seed + 5, 1, (40, 200)) * inside; stain = np.clip((fbm(seed + 6, 4, 5, 5) - .6) * 5, 0, 1)
    jmask = 1 - inside; jd = np.clip(1 - np.minimum(ex, 0) * 0, 0, 1)
    base = srgb("#7a7873") * (1 + .09 * tint[..., None]) * (.88 + .22 * mott[..., None]) * (.95 + .1 * fine[..., None])
    base = lerp(base, srgb("#3e3b36"), np.clip(chip * .6 + cr * .8, 0, 1)); base = lerp(base, srgb("#5f5d58"), stain * .5)
    base = lerp(base, srgb("#2a2824") * (.8 + .4 * grain[..., None]), blur(jmask, 1.0))
    rough = np.clip(.78 + .1 * (1 - fine) - .18 * stain * 0 + .17 * blur(jmask, 1.0), .3, 1); ao = np.clip(1 - .85 * blur(jmask, 2.2) - .4 * cr - .2 * chip, 0, 1)
    h = (fine * .25 + mott * .2 + lvl * .22) * inside - (1 - inside) * .9 - chip * .3 - cr * .6 + blur(inside, 1.6) * .3
    save("ct_pavers", base, ao, rough, 0.0, blur(h, .7), 4.5)

LAYOUT = {"zebra": [0, 0, 2048, 614], "solid_white": [0, 622, 2048, 32], "dashed_white": [0, 660, 2048, 32], "solid_yellow": [0, 698, 2048, 32],
          "double_yellow": [0, 736, 2048, 64], "stopline": [0, 806, 2048, 80], "grate": [0, 896, 256, 80], "manhole": [264, 896, 128, 128], "px_per_m": 256, "size": [2048, 1024]}
def roadmark(seed=3401):
    W, Hh = 2048, 1024; A = np.zeros((Hh, W), np.float32); C = np.zeros((Hh, W, 3), np.float32)
    white, yel = srgb("#e9e7dc"), srgb("#dcb02c")
    def rect(x, y, w, h, col, a=1.0): A[y:y + h, x:x + w] = a; C[y:y + h, x:x + w] = col
    z = LAYOUT["zebra"]
    for i in range(8): rect(z[0] + i * 256, z[1], 128, z[3], white)
    rect(0, 622 + 2, 2048, 28, white); rect(0, 698 + 2, 2048, 28, yel)
    for i in range(2): rect(i * 1024, 660 + 2, 512, 28, white)                  # 2 m dash, 2 m gap: 8 m tile, seamless
    rect(0, 736 + 4, 2048, 24, yel); rect(0, 736 + 36, 2048, 24, yel)
    rect(0, 806 + 2, 2048, 76, white)
    # wear: holes + fade, per-region seed so strips differ
    mott = fbm(seed, 5, 10, 5); fine = vn(1800, 900, seed + 1, 2048)[:Hh, :W] if False else None
    gen = rng(seed + 2); sp = blur(gen.random((Hh, W)).astype(np.float32), 1.2); sp = (sp - sp.mean()) / (sp.std() + 1e-6)
    m2 = np.asarray(Image.fromarray((np.clip(mott, 0, 1) * 255).astype(np.uint8)).resize((W, Hh)), np.float32) / 255
    wear = np.clip((m2 - .60) * 7, 0, 1) * .75 + np.clip((sp - 1.9) * 1.5, 0, 1) * .5
    A = A * (1 - np.clip(wear, 0, 1) * (A > 0)) ; C = C * (.93 + .07 * m2[..., None])
    # drain grate: iron frame + slots (alpha holes) ; manhole: disc with relief rings (opaque)
    g = LAYOUT["grate"]; iron = srgb("#2a2b2e")
    A[g[1]:g[1] + g[3], g[0]:g[0] + g[2]] = 1; C[g[1]:g[1] + g[3], g[0]:g[0] + g[2]] = iron
    for k in range(9):
        x0 = g[0] + 18 + k * 24; A[g[1] + 12:g[1] + g[3] - 12, x0:x0 + 11] = 0
    C[g[1]:g[1] + 6, g[0]:g[0] + g[2]] = srgb("#5a5c60"); C[g[1] + g[3] - 6:g[1] + g[3], g[0]:g[0] + g[2]] = srgb("#5a5c60")
    mh = LAYOUT["manhole"]; yy, xx = np.mgrid[0:mh[3], 0:mh[2]]; rr = np.hypot(xx - 63.5, yy - 63.5)
    disc = (rr < 62).astype(np.float32); rings = (np.abs(rr - 52) < 2.2) | (np.abs(rr - 30) < 2) | ((np.abs((xx - 63.5)) < 2) & (rr < 52)) | ((np.abs((yy - 63.5)) < 2) & (rr < 52))
    col = np.where(rings[..., None], srgb("#5b5d61"), srgb("#323437")) * (.9 + .2 * gen.random((mh[3], mh[2], 1)))
    A[mh[1]:mh[1] + 128, mh[0]:mh[0] + 128] = disc; C[mh[1]:mh[1] + 128, mh[0]:mh[0] + 128] = col
    out = np.dstack([C, A]); Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "ct_roadmark_base.png"), optimize=True)

if __name__ == "__main__":
    asphalt(); concrete(); pavers(); roadmark()
    json.dump(LAYOUT, open(os.path.join(HERE, "road_layout.json"), "w"), indent=1)
    print("textures ->", OUT, sorted(os.listdir(OUT)))
