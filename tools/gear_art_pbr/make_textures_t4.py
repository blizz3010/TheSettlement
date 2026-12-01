#!/usr/bin/env python3
"""Shared T4 ("graphite + copper") PBR set for gear art wave E1-C (Ridgeline Composite, Crestline Helm).
Original art, deterministic; same conventions / size policy as make_textures_t1.py / _t2.py (EXTERNAL jpgs,
ORM: R=AO, G=rough, B=metal, OpenGL +Y normals): raid/assets/gear/t4/textures/t4_<set>_{base,orm,normal}.jpg.
REUSES the PR F composite-insert look (tools/gear_parts_pbr/make_textures.py, gear_plan 7b "reuse the PR F weave"):
  t4_weave   1024        PR F twill_weave() unchanged (2x2 graphite twill, toned-down bronze tracer tow, resin gloss) - same
                         seed (401) as insert_weave, so the T4 armour and the Composite insert loot item match
  t4_copper   512        PR F brushed_steel("#b87333") copper (trim, fasteners, tracer piping)
  t4_fabric  1024        graphite 500D cordura (T3 cordura() generator, graphite palette) - carrier, straps, webbing
  t4_polymer  512        PR F rubber() near-black polymer (edge trim, buckles, pads, dial)
  t4_decals  1024x512    A (0,0)-(1024,192) vest back plate legend; B (0,192)-(512,512) helm etched copper plate;
                         C (512,192)-(1024,512) care / insert label
Run: python3 tools/gear_art_pbr/make_textures_t4.py   (GEAR_T4_TEX_OUT=<dir> to write elsewhere)"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_textures_t1 as t1  # noqa: E402  (JPG save with size policy; also loads gear_parts_pbr as t1.pf)
import importlib.util  # noqa: E402
_sp = importlib.util.spec_from_file_location("make_textures_t3", os.path.join(HERE, "make_textures.py"))  # T3 set (name clashes with PR F's)
t3 = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(t3)
pf = t1.pf
fbm, scratches, srgb, rng, blur = pf.fbm, pf.scratches, pf.srgb, pf.rng, t1.blur
OUT = os.environ.get("GEAR_T4_TEX_OUT") or os.path.join(t1.ROOT, "raid", "assets", "gear", "t4", "textures")
os.makedirs(OUT, exist_ok=True); t1.OUT = OUT; t3.OUT = OUT
save = t1.save

def pr_f(fn, name, *a, base_px=None, aux_px=None, **k):
    """Run a PR F generator unchanged, routing its PNG save() into the T4 JPG save()."""
    orig = pf.save
    pf.save = lambda nm, base, rough, metal, height, strength: save(name, base, rough, metal, height, strength, None, base_px, aux_px)
    try: fn(name, *a, **k)
    finally: pf.save = orig

def fabric(name, col, seed):
    t3.cordura(name, col, seed, n=1024, period=6)   # writes t4_fabric_{base,orm,normal}.jpg at 1024 via t3.save

def decals(name, seed, w=1024, h=512):
    img = Image.new("RGB", (w, h), (34, 36, 40)); d = ImageDraw.Draw(img)
    F = ImageFont.truetype(pf.FONT, 78); Fs = ImageFont.truetype(pf.FONT, 44); M = ImageFont.truetype(pf.MONO, 28)
    cu = (184, 115, 51); cu_d = (120, 70, 32)
    # A: back plate legend - copper print on graphite, chevron ridge marks either side.
    d.rectangle([0, 0, w - 1, 191], fill=(30, 32, 36))
    d.text((190, 52), "RIDGELINE  ·  T4", font=F, fill=cu)
    for i in range(3):
        for x0 in (40 + i * 34, 900 + i * 34):
            d.polygon([(x0, 150), (x0 + 16, 150), (x0 + 32, 96), (x0 + 16, 42), (x0, 42), (x0 + 16, 96)], fill=cu)
    # B: etched copper maker plate for the helm.
    d.rectangle([0, 192, 511, h - 1], fill=(170, 104, 52)); d.rectangle([10, 202, 501, h - 11], outline=cu_d, width=6)
    d.text((40, 232), "CRESTLINE", font=Fs, fill=(58, 34, 18))
    for i, t in enumerate(["GRAPHITE / CU MESH  ·  L", "COMPOSITE WORKS", "LOT 2611-HX"]):
        d.text((40, 300 + i * 52), t, font=M, fill=(70, 42, 22))
    for (cx, cy) in ((24, 216), (487, 216), (24, 487), (487, 487)): d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], fill=(90, 54, 26))
    # C: care / insert label.
    d.rectangle([512, 192, w - 1, h - 1], fill=(222, 218, 206)); d.rectangle([512, 192, w - 1, 236], fill=cu)
    d.text((540, 196), "RIDGELINE COMPOSITE", font=ImageFont.truetype(pf.FONT, 34), fill=(30, 30, 32))
    for i, t in enumerate(["CI-4 INSERT POCKETS F/B", "SIZE  M/L", "INSPECT AFTER EACH HIT", "DO NOT CUT  ·  CU MESH"]):
        d.text((540, 256 + i * 56), t, font=M, fill=(40, 40, 44))
    base = np.asarray(img, np.float32) / 255.0
    yy, xx = np.mgrid[0:h, 0:w]
    dirt = fbm(w, seed, 5, 4)[:h, :w]; scr = scratches(w, 60, seed + 1, width=(1, 2))[:h, :w]
    base = base * (0.9 + 0.12 * dirt[..., None]) + 0.04 * scr[..., None]
    metalB = (yy >= 192) & (xx < 512)
    ink = (np.asarray(img.convert("RGB"), np.float32)[..., 0] > 150) & (yy < 192)   # copper print reads metallic
    rough = np.where(metalB, 0.38, np.where(ink, 0.45, 0.7)) + 0.08 * dirt
    metal = np.where(metalB, 0.9, np.where(ink, 0.6, 0.0))
    hh = 0.3 * dirt - 0.3 * scr + 0.4 * (np.asarray(img.convert("L"), np.float32) / 255 < 0.2) * metalB
    save(name, base, rough, metal, hh, 1.6, base_px=1024, aux_px=512)

if __name__ == "__main__":
    # PR F twill_weave() unchanged, same seed/colours for the tows; only its tracer arguments are toned down
    # for full-size armour: at character distance PR F's bright copper tracer every 22 rows read as orange
    # plaid. A dark, desaturated bronze tracer every 44 rows keeps a faint warm glint (still metallic) and leaves
    # the bright copper to the accents (piping, latches, inlay, bolts).
    pr_f(pf.twill_weave, "t4_weave", 401, tracer="#4a4038", tracer_every=44, base_px=1024, aux_px=1024)
    pr_f(pf.brushed_steel, "t4_copper", "#b87333", 403, base_px=512, aux_px=512)  # == PR F copper
    fabric("t4_fabric", "#2e3135", 1101)
    pr_f(pf.rubber, "t4_polymer", "#17191b", 402, base_px=512, aux_px=512)     # == PR F insert_edge
    decals("t4_decals", 1105)
