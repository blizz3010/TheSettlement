#!/usr/bin/env python3
"""Shared T2 ("scrapyard") PBR set for gear art wave E1-B (Scrapplate Vest, Riveted Helm).
Original art, deterministic; same conventions / size policy as make_textures_t1.py (EXTERNAL jpgs,
ORM: R=AO, G=rough, B=metal, OpenGL +Y normals, <= 2048, aux maps 1024):
raid/assets/gear/t2/textures/t2_<set>_{base,orm,normal}.jpg + the t2_decals sheet.
  t2_plate   2048 / 1024  salvaged sheet steel: olive-drab enamel, chipped to bare metal, rust bloom
  t2_canvas  1024         olive duck for the carrier and the helm's brow pad cover
  t2_leather 1024         oiled harness leather (straps, liner rim, chin strap)
  t2_steel    512         blackened iron rivets, buckles, D-rings
Run: python3 tools/gear_art_pbr/make_textures_t2.py"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_textures_t1 as t1  # noqa: E402  (shared helpers: save / blur / canvas / webbing / steel)
pf = t1.pf
fbm, scratches, srgb, rng, blur = pf.fbm, pf.scratches, pf.srgb, pf.rng, t1.blur
t1.OUT = os.environ.get("GEAR_T2_TEX_OUT") or os.path.join(t1.ROOT, "raid", "assets", "gear", "t2", "textures")
os.makedirs(t1.OUT, exist_ok=True)
save = t1.save

def plate(name, paint, seed, n=2048):
    """Salvaged sheet steel: faded enamel over primer, chipped edges to bare steel, rust streaks
    and bloom, hammer dents, grinder swirls on the bare spots."""
    paint_mask = 0.6 * fbm(n, seed, 6, 9) + 0.4 * fbm(n, seed + 8, 4, 36)
    chips = np.clip((paint_mask - 0.62) * 5.0, 0, 1)                     # 0 = painted, 1 = bare
    primer = np.clip((paint_mask - 0.55) * 6.0, 0, 1) * (1 - chips)
    rust = np.clip(fbm(n, seed + 1, 6, 6) - 0.55, 0, 1) * 2.4
    # rust runs: thin vertical drips hanging under the rust bloom (irregular columns, fading down)
    cols = (rng(seed + 2).random(n) > 0.985).astype(np.float32)
    drip = blur(np.repeat(cols[None, :], n, 0), 1.2) * np.clip(fbm(n, seed + 10, 3, 2) - 0.45, 0, 1) * 2
    streak = np.clip(drip * (0.6 + 0.4 * fbm(n, seed + 11, 4, 12)), 0, 1) * 0.9
    dents = fbm(n, seed + 3, 4, 10); swirl = scratches(n, 220, seed + 4, length=(0.01, 0.05), width=(1, 2))
    grime = fbm(n, seed + 5, 5, 4)
    c_paint = srgb(paint)[None, None, :] * (0.82 + 0.22 * fbm(n, seed + 6, 5, 16)[..., None])
    c_primer = srgb("#70432a")[None, None, :]; c_bare = srgb("#8f8e88")[None, None, :] * (0.85 + 0.25 * swirl[..., None])
    c_rust = srgb("#6b3a1f")[None, None, :] * (0.8 + 0.3 * fbm(n, seed + 7, 4, 40)[..., None])
    base = c_paint * (1 - chips - primer)[..., None] + c_primer * primer[..., None] + c_bare * chips[..., None]
    r = np.clip(rust + streak, 0, 1)[..., None] * 0.8
    base = base * (1 - r) + c_rust * r
    base = base * (0.82 + 0.2 * grime[..., None])
    metal = np.clip(chips * (1 - np.clip(rust + streak, 0, 1)) * 0.9, 0, 1)
    rough = 0.62 - 0.28 * chips * (1 - rust) + 0.3 * np.clip(rust + streak, 0, 1) + 0.06 * grime
    pits = fbm(n, seed + 9, 4, 160)
    height = 0.35 * dents - 0.5 * blur(chips, 1.5) + 0.3 * rust - 0.15 * swirl + 0.25 * pits
    save(name, base, rough, metal, height, 9.0, 0.86 + 0.14 * (1 - grime), base_px=2048, aux_px=1024)

def leather(name, col, seed, n=1024):
    """Oiled harness leather: pebbled grain, darker oiled patches, scuffed lighter wear, cracks."""
    grain = fbm(n, seed, 5, 96); oil = fbm(n, seed + 1, 5, 5); scuff = np.clip(fbm(n, seed + 2, 5, 12) - 0.6, 0, 1) * 2.2
    crack = scratches(n, 90, seed + 3, length=(0.005, 0.03), width=(1, 1))
    base = srgb(col)[None, None, :] * (0.78 + 0.26 * grain[..., None]) * (0.8 + 0.3 * oil[..., None])
    base = base + 0.12 * scuff[..., None] * srgb("#b08a62")[None, None, :] - 0.08 * crack[..., None]
    save(name, base, 0.55 + 0.2 * grain - 0.15 * oil + 0.2 * scuff, np.zeros((n, n)), 0.6 * grain - 0.4 * crack, 2.0, base_px=1024, aux_px=1024)

def iron(name, seed, n=512):
    """Blackened (forge-scale) iron hardware with rubbed bright high points."""
    r = rng(seed); spk = blur(r.random((n, n)), 0.7); rub = np.clip(fbm(n, seed + 1, 5, 8) - 0.55, 0, 1) * 2.5
    base = srgb("#3a3733")[None, None, :] * (0.8 + 0.35 * spk[..., None]) * (1 - rub[..., None]) + srgb("#9a968c")[None, None, :] * rub[..., None]
    save(name, base, 0.62 - 0.3 * rub + 0.1 * spk, np.clip(0.55 + 0.4 * rub, 0, 1), 0.5 * spk - 0.3 * rub, 1.6, base_px=512, aux_px=512)

def decals(name, seed, w=1024, h=512):
    """T2 decal sheet. Regions (image px, origin top-left):
    A (0,0)-(1024,192): Scrapplate Vest chest-plate stencil; B (0,192)-(512,512): Riveted Helm
    stamped maker plate; C (512,192)-(1024,512): vest care tag."""
    img = Image.new("RGB", (w, h), (92, 96, 84)); d = ImageDraw.Draw(img)
    F = ImageFont.truetype(pf.FONT, 84); Fs = ImageFont.truetype(pf.FONT, 44); M = ImageFont.truetype(pf.MONO, 30)
    # A: chalky white stencil + hazard tick bars on olive enamel
    d.rectangle([0, 0, w - 1, 191], fill=(74, 76, 42))   # olive enamel (matches t2_plate)
    d.text((150, 50), "SCRAP  ·  T2", font=F, fill=(214, 210, 192))
    for i in range(4):
        d.polygon([(20 + i * 30, 160), (40 + i * 30, 160), (70 + i * 30, 30), (50 + i * 30, 30)], fill=(196, 150, 40))
        d.polygon([(880 + i * 30, 160), (900 + i * 30, 160), (930 + i * 30, 30), (910 + i * 30, 30)], fill=(196, 150, 40))
    # B: stamped brass maker plate
    d.rectangle([0, 192, 511, h - 1], fill=(150, 124, 70)); d.rectangle([10, 202, 501, h - 11], outline=(96, 76, 40), width=6)
    d.text((40, 236), "RIVETED HELM", font=Fs, fill=(70, 54, 28)); d.text((40, 300), "SALVAGE STEEL  ·  M", font=M, fill=(84, 66, 34))
    d.text((40, 352), "SETTLEMENT FORGE", font=M, fill=(84, 66, 34)); d.text((40, 400), "BATCH 02", font=M, fill=(84, 66, 34))
    for (cx, cy) in ((24, 216), (487, 216), (24, 487), (487, 487)): d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], fill=(80, 64, 34))
    # C: sewn care tag
    d.rectangle([512, 192, w - 1, h - 1], fill=(222, 216, 198))
    d.text((540, 210), "SCRAPPLATE VEST", font=Fs, fill=(36, 34, 30))
    for i, t in enumerate(["PLATES / DUCK CARRIER", "SIZE  M/L", "WIPE PLATES, OIL STRAPS", "RE-RIVET AT THE FORGE"]):
        d.text((540, 272 + i * 52), t, font=M, fill=(48, 46, 40))
    base = np.asarray(img, np.float32) / 255.0
    yy, xx = np.mgrid[0:h, 0:w]
    dirt = fbm(w, seed, 5, 4)[:h, :w]; scr = scratches(w, 60, seed + 1, width=(1, 2))[:h, :w]
    chip = np.clip(fbm(w, seed + 2, 5, 10)[:h, :w] - 0.66, 0, 1) * 3 * (yy < 192)
    base = base * (0.86 + 0.16 * dirt[..., None]) * (1 - 0.5 * chip[..., None]) + 0.05 * scr[..., None]
    metalA = (yy >= 192) & (xx < 512)
    rough = np.where(metalA, 0.45, 0.8) + 0.08 * dirt
    metal = np.where(metalA, 0.8, 0.0) + 0.0 * dirt
    hh = 0.3 * dirt - 0.3 * scr + 0.4 * (np.asarray(img.convert("L"), np.float32) / 255 < 0.3) * metalA
    save(name, base, rough, metal, hh, 1.6, base_px=1024, aux_px=512)

if __name__ == "__main__":
    # Olive fix (Artie, after E1-B review): the old "#5b6650" grey-green read mint/teal on the character
    # under AgX; "#4e5026" is a true olive drab (hue ~62 deg), same seed so the wear/rust/camo pattern is unchanged.
    plate("t2_plate", "#4e5026", 901)         # olive-drab enamel on salvaged sheet
    t1.canvas("t2_canvas", "#56583f", 902, n=1024, period=6)   # olive duck (carrier)
    cb = os.path.join(t1.OUT, "t2_canvas_base.jpg")           # t1.canvas always writes a 2048 albedo: keep 1024
    Image.open(cb).resize((1024, 1024), Image.LANCZOS).save(cb, quality=90)
    leather("t2_leather", "#5a3a22", 903)
    iron("t2_steel", 904)
    decals("t2_decals", 905)
