#!/usr/bin/env python3
"""Lens sets for gear art wave E1-D (visors T1-T4). Original art, deterministic; same conventions / size
policy as make_textures_t1.py (EXTERNAL jpgs, ORM: R=AO, G=rough, B=metal, OpenGL +Y normals).
Writes ONLY the new lens set into each tier's existing texture dir (the visor frames reuse the tier sets):
  raid/assets/gear/t<N>/textures/t<N>_lens_{base,orm,normal}.jpg   (512 x 512)
  t1_lens  amber-brown sun shade, smudges + light scratches
  t2_lens  clear polycarbonate, slightly yellowed, hazed edges + scuffs
  t3_lens  smoked grey, fine wipe scratches
  t4_lens  "prism" coating: copper -> violet -> teal sweep across the lens, faint coating streaks
           (blended 38% toward graphite smoke so it reads as a coated lens, not candy)
Lens transparency is NOT in the texture (JPG): the build script sets the base-colour alpha factor and
alphaMode BLEND per visor. UVs: u = across the lens (left -> right), v = bottom -> top.
Run: python3 tools/gear_art_pbr/make_textures_visors.py   (GEAR_VISOR_TEX_ROOT=<dir with t1..t4/textures>)"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_textures_t1 as t1  # noqa: E402  (save() with size policy; t1.pf = PR F helpers)
pf = t1.pf
fbm, scratches, srgb, rng = pf.fbm, pf.scratches, pf.srgb, pf.rng
GEAR = os.environ.get("GEAR_VISOR_TEX_ROOT") or os.path.join(t1.ROOT, "raid", "assets", "gear")
N = 512

def out(tier):
    d = os.path.join(GEAR, tier, "textures"); os.makedirs(d, exist_ok=True); t1.OUT = d

def lens(name, tier, base, seed, rough0, metal0, scr_n, haze_edge=0.0, scr_bright=0.25):
    out(tier)
    y, x = np.mgrid[0:N, 0:N] / (N - 1.0)
    smudge = np.clip(fbm(N, seed, 5, 3) - 0.55, 0, 1) * 2.0
    scr = scratches(N, scr_n, seed + 7, width=(1, 2))
    edge = np.clip(1 - np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y)) / 0.08, 0, 1) * haze_edge
    col = base * (0.94 + 0.08 * fbm(N, seed + 3, 4, 2)[..., None])
    col = col + (scr_bright * scr + 0.10 * smudge + 0.25 * edge)[..., None]
    rough = rough0 + 0.25 * smudge + 0.45 * scr + 0.3 * edge
    metal = np.full((N, N), metal0) * (1 - scr)
    t1.save(name, np.clip(col, 0, 1), rough, metal, 0.4 * smudge - 0.8 * scr, 1.2)

def solid(c): return np.broadcast_to(srgb(c)[None, None, :], (N, N, 3)).copy()

def prism():
    y, x = np.mgrid[0:N, 0:N] / (N - 1.0)
    t = np.clip(0.75 * x + 0.25 * (1 - y), 0, 1)       # sweep across the lens, a little diagonal
    stops = [(0.0, "#2f6f73"), (0.30, "#5b3f8c"), (0.55, "#9a4a6a"), (0.78, "#b87333"), (1.0, "#c9924a")]
    col = np.zeros((N, N, 3))
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        m = (t >= a) & (t <= b); f = ((t - a) / (b - a))[..., None]
        col = np.where(m[..., None], srgb(ca)[None, None] * (1 - f) + srgb(cb)[None, None] * f, col)
    streak = (np.sin((x * 0.6 + y) * 90.0) * 0.5 + 0.5) ** 8 * 0.02      # faint coating streaks
    grey = srgb("#3a3d42")[None, None]
    return 0.62 * col + 0.38 * grey + streak[..., None]                  # coated graphite-smoke, not candy

if __name__ == "__main__":
    lens("t1_lens", "t1", solid("#6b4a22"), 1201, 0.10, 0.0, 30, haze_edge=0.2, scr_bright=0.12)
    lens("t2_lens", "t2", solid("#d8d4b0"), 1202, 0.06, 0.0, 50, haze_edge=0.6, scr_bright=0.12)
    lens("t3_lens", "t3", solid("#23272b"), 1203, 0.05, 0.0, 24, scr_bright=0.07)
    lens("t4_lens", "t4", prism(), 1204, 0.05, 0.55, 18, scr_bright=0.08)
