# city_road_kit: Nova Reach road + street kit, Phase 1 (raid_city 06_assets #5, vehicle-width roads from 03_vehicles section 3.5). Original design.
# Blender 4.2 -> glTF/Godot +Y up. Local frame used in the code: u = across the road (glTF +X), v = along the run (glTF +Z), w = up (glTF +Y); Blender (x, y, z) = (u, -v, w).
# Runs: origin on the road centreline at the START of the 8 m run, run toward +Z, asphalt surface at y = 0, kerb / walk tops at +0.15.
# Junctions: origin at the centre of the intersection (square footprint). Kerb / sidewalk pieces: origin on the kerb's road-side face at the run start, walk toward +X.
# Every piece: <id>_LOD0, <id>_LOD1, <id>_col (hidden), snap_* empties (their +Z axis points OUT of the piece). Materials: CT_Asphalt, CT_Concrete, CT_Pavers, CT_RoadMark (alpha-tested).
#   python3 make_textures_road.py
#   blender -b --factory-startup -P build_city_road_kit.py -- <out_dir> [ids,comma,separated]
import bpy, bmesh, math, os, sys, json, random
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.join(HERE, "out")
ONLY = ARGS[1].split(",") if len(ARGS) > 1 else None
TEX = os.environ.get("CT_TEX", os.path.join(HERE, "textures"))
LAY = json.load(open(os.path.join(HERE, "road_layout.json")))
AW, AH = LAY["size"]
TAU = math.tau
H = 0.15            # kerb / sidewalk height
KW = 0.25           # kerb width
GW = 0.30           # gutter width
RUN = 8.0
TILE = {"CT_Asphalt": 8.0, "CT_Concrete": 2.0, "CT_Pavers": 4.0}

# ------------------------------------------------------------------ materials
MATS, BM, SNAPS = {}, {}, {}
SN_MK = {}
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.unit_settings.system = "METRIC"; MATS.clear(); BM.clear(); SNAPS.clear()
def _img(n, nc, ext="jpg"):
    im = bpy.data.images.load(os.path.join(TEX, n + "." + ext), check_existing=True); im.colorspace_settings.name = "Non-Color" if nc else "sRGB"; return im
def _grp():
    g = bpy.data.node_groups.get("glTF Material Output")
    if g: return g
    g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree"); g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat"); return g
def pbr(name, tex, nstr=1.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    base = nt.nodes.new("ShaderNodeTexImage"); base.image = _img(tex + "_base", False); nt.links.new(base.outputs["Color"], b.inputs["Base Color"])
    orm = nt.nodes.new("ShaderNodeTexImage"); orm.image = _img(tex + "_orm", True)
    sep = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"]); nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    out = nt.nodes.new("ShaderNodeGroup"); out.node_tree = _grp(); nt.links.new(sep.outputs["Red"], out.inputs["Occlusion"])
    nor = nt.nodes.new("ShaderNodeTexImage"); nor.image = _img(tex + "_normal", True)
    nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = nstr
    nt.links.new(nor.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], b.inputs["Normal"]); MATS[name] = m
def pbr_mask(name, tex, rough=0.55):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True; m.blend_method = "CLIP"; m.alpha_threshold = 0.5
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = 0.0
    im = nt.nodes.new("ShaderNodeTexImage"); im.image = _img(tex + "_base", False, "png"); im.interpolation = "Linear"
    nt.links.new(im.outputs["Color"], b.inputs["Base Color"]); nt.links.new(im.outputs["Alpha"], b.inputs["Alpha"]); MATS[name] = m
def make_materials():
    pbr("CT_Asphalt", "ct_asphalt"); pbr("CT_Concrete", "ct_concrete"); pbr("CT_Pavers", "ct_pavers", nstr=0.8); pbr_mask("CT_RoadMark", "ct_roadmark")

# ------------------------------------------------------------------ mesh builder (local u,v,w)
def _bm(mat):
    if mat not in BM: b = bmesh.new(); b.loops.layers.uv.verify(); BM[mat] = b
    return BM[mat]
def B(u, v, w): return (u, -v, w)
def face(mat, pts, hint=None, center=None, toward=None, off=(0.0, 0.0), uvfn=None):
    """add one planar face (pts = (u,v,w) tuples). Orientation: n.hint > 0 (hint a direction), or away from `center`, or toward `toward` (points)."""
    bm = _bm(mat); vs = [bm.verts.new(B(*p)) for p in pts]
    try: f = bm.faces.new(vs)
    except ValueError: return None
    f.normal_update()
    if f.calc_area() < 1e-10: bm.faces.remove(f); return None
    n = f.normal; cx = sum(p[0] for p in pts) / len(pts); cy = sum(p[1] for p in pts) / len(pts); cz = sum(p[2] for p in pts) / len(pts)
    flip = False
    if center is not None: flip = n.dot(Vector(B(cx, cy, cz)) - Vector(B(*center))) < 0
    elif toward is not None: flip = n.dot(Vector(B(*toward)) - Vector(B(cx, cy, cz))) > 0
    elif hint is not None: flip = n.dot(Vector(B(*hint))) < 0
    if flip: f.normal_flip(); f.normal_update(); n = f.normal
    uvl = bm.loops.layers.uv.active; t = TILE.get(mat, 1.0)
    for l in f.loops:
        co = l.vert.co; u, v, w = co.x, -co.y, co.z
        if uvfn is not None: l[uvl].uv = uvfn(u, v, w)
        else:
            if abs(n.z) >= max(abs(n.x), abs(n.y)): a, b = u, v
            elif abs(n.x) >= abs(n.y): a, b = v, w
            else: a, b = u, w
            l[uvl].uv = (a / t + off[0], b / t + off[1])
    return f
def tri_fan(mat, centre, ring, hint, **kw):
    for i in range(len(ring) - 1): face(mat, [centre, ring[i], ring[i + 1]], hint=hint, **kw)

# ---- road-mark atlas uv helpers (px, top-left origin)
def mk_uv(px, py): return (px / AW, 1.0 - py / AH)
def strip_quad(rect, uc, wid, v0, v1, w, mat="CT_RoadMark"):
    x0, y0 = rect[0], rect[1]; umin = uc - wid / 2
    f = lambda u, v, ww: mk_uv(x0 + (v - v0) * 256 + 0 * ww, y0 + (u - umin) * 256)
    face(mat, [(umin, v0, w), (umin + wid, v0, w), (umin + wid, v1, w), (umin, v1, w)], hint=(0, 0, 1), uvfn=f)
def zebra_quad(across, a0, a1, l0, l1, w):
    """stripes run along the travel direction. across = 'u' (travel along v) or 'v' (travel along u); ranges in metres."""
    x0, y0 = LAY["zebra"][0], LAY["zebra"][1]
    if across == "u":
        f = lambda u, v, ww: mk_uv(x0 + (u - a0) * 256, y0 + (v - l0) * 256); pts = [(a0, l0, w), (a1, l0, w), (a1, l1, w), (a0, l1, w)]
    else:
        f = lambda u, v, ww: mk_uv(x0 + (v - a0) * 256, y0 + (u - l0) * 256); pts = [(l0, a0, w), (l1, a0, w), (l1, a1, w), (l0, a1, w)]
    face("CT_RoadMark", pts, hint=(0, 0, 1), uvfn=f)

# ------------------------------------------------------------------ paths (plan view) for kerbs / gutters
class Path:
    def __init__(s, P, M):
        s.P = [Vector(p) for p in P]; s.M = [Vector(m).normalized() for m in M]; s.S = [0.0]
        for i in range(1, len(s.P)): s.S.append(s.S[-1] + (s.P[i] - s.P[i - 1]).length)
        s.L = s.S[-1]
    def at(s, x):
        x = max(0.0, min(s.L, x))
        for i in range(1, len(s.S)):
            if x <= s.S[i] + 1e-9:
                t = (x - s.S[i - 1]) / max(1e-9, s.S[i] - s.S[i - 1]); return s.P[i - 1].lerp(s.P[i], t), s.M[i - 1].lerp(s.M[i], t).normalized()
        return s.P[-1], s.M[-1]
    def stations(s, x0, x1):
        out = [x0] + [x for x in s.S if x0 + 1e-6 < x < x1 - 1e-6] + [x1]; return out
def straight(p0, p1, m): return Path([p0, p1], [m, m])
def arc(C, r, a0, a1, n):
    P, M = [], []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n; d = Vector((math.cos(a), math.sin(a))); P.append(Vector(C) + d * r); M.append(d)      # m = (P - C)/r : toward the road
    return Path(P, M)
def concat(paths):
    P, M = [], []
    for p in paths:
        for q, m in zip(p.P, p.M):
            if P and (q - P[-1]).length < 1e-6: continue
            P.append(q); M.append(m)
    return Path(P, M)

def kerb_profile(h, lod, w=KW):
    if lod == 1: return [(0, 0), (0, h), (w, h), (w, 0)]
    r = min(0.02, h * 0.45); k = 2; pts = [(0, 0), (0, h - r)]
    for i in range(1, k + 1):
        a = math.pi - i * (math.pi / 2) / k; pts.append((r + r * math.cos(a), h - r + r * math.sin(a)))
    pts += [(w - 0.006, h), (w, h - 0.006), (w, 0)]; return pts
def loft(mat, stations, prof_fn, off=(0, 0), caps=True):
    """stations: list of (P (Vector uv), m (Vector uv), h). prof_fn(h) -> [(d, h)] closed polygon (last edge = hidden bottom)."""
    profs = [prof_fn(h) for (_, _, h) in stations]
    def pt(si, j):
        P, m, _ = stations[si]; d, hh = profs[si][j]; return (P.x - m.x * d, P.y - m.y * d, hh)
    mid = [(P.x - m.x * KW / 2, P.y - m.y * KW / 2, 0.06) for (P, m, _) in stations]; ctr = tuple(sum(c[i] for c in mid) / len(mid) for i in range(3))
    n = len(profs[0])
    for si in range(len(stations) - 1):
        for j in range(n - 1): face(mat, [pt(si, j), pt(si, j + 1), pt(si + 1, j + 1), pt(si + 1, j)], center=ctr, off=off)
    if caps:
        for si in (0, len(stations) - 1): face(mat, [pt(si, j) for j in range(n)], center=ctr, off=off)
def kerb_stones(path, lod, rnd, heights=None, step=1.0, gap=0.008):
    if lod == 1:
        sts = [(*path.at(x), H) for x in path.S]; loft("CT_Concrete", sts, lambda h: kerb_profile(h, 1), caps=True); return
    cnt = max(1, round(path.L / step)); hh = heights or (lambda s: H)
    for i in range(cnt):
        s0 = i * path.L / cnt + gap / 2; s1 = (i + 1) * path.L / cnt - gap / 2
        sts = [(*path.at(x), hh(x)) for x in path.stations(s0, s1)]
        loft("CT_Concrete", sts, lambda h: kerb_profile(h, 0), off=(rnd.random(), rnd.random()))
def gutter_strip(path, w, lod, s0=None, s1=None, inset=0.0, width=GW):
    s0 = 0.0 if s0 is None else s0; s1 = path.L if s1 is None else s1
    xs = path.stations(s0, s1) if lod == 0 else [s0, s1] if len(path.S) <= 2 else path.stations(s0, s1)
    prev = None
    for x in xs:
        P, m = path.at(x); a = (P.x + m.x * inset, P.y + m.y * inset, w); b = (P.x + m.x * (inset + width), P.y + m.y * (inset + width), w)
        if prev: face("CT_Concrete", [prev[0], prev[1], b, a], hint=(0, 0, 1))
        prev = (a, b)
def gutter_inlet(u_k, mu, v0, v1, lod):
    """straight gutter along u = u_k (road toward mu = +-1) with a 0.9 m drain inlet at v0..v1: frame strips, recess walls, dark floor, grate (alpha-tested atlas)."""
    ua, ub = u_k, u_k + mu * GW; fr = 0.03; uo0, uo1 = u_k + mu * fr, ub - mu * fr
    quad = lambda p: face("CT_Concrete", p, hint=(0, 0, 1))
    quad([(ua, 0, 0), (ub, 0, 0), (ub, v0, 0), (ua, v0, 0)]); quad([(ua, v1, 0), (ub, v1, 0), (ub, RUN, 0), (ua, RUN, 0)])
    if lod == 1: quad([(ua, v0, 0), (ub, v0, 0), (ub, v1, 0), (ua, v1, 0)]); return
    quad([(ua, v0, 0), (uo0, v0, 0), (uo0, v1, 0), (ua, v1, 0)]); quad([(uo1, v0, 0), (ub, v0, 0), (ub, v1, 0), (uo1, v1, 0)])
    dn = -0.14; c = ((uo0 + uo1) / 2, (v0 + v1) / 2, dn / 2)
    for p, q in (((uo0, v0), (uo1, v0)), ((uo1, v0), (uo1, v1)), ((uo1, v1), (uo0, v1)), ((uo0, v1), (uo0, v0))):
        face("CT_Asphalt", [(p[0], p[1], 0), (q[0], q[1], 0), (q[0], q[1], dn), (p[0], p[1], dn)], toward=c)
    face("CT_Asphalt", [(uo0, v0, dn), (uo1, v0, dn), (uo1, v1, dn), (uo0, v1, dn)], hint=(0, 0, 1))
    g = LAY["grate"]; um, uM = min(uo0, uo1), max(uo0, uo1)
    f = lambda u, v, w: mk_uv(g[0] + (v - v0) / (v1 - v0) * g[2], g[1] + (u - um) / (uM - um) * g[3])
    face("CT_RoadMark", [(um, v0, -0.012), (uM, v0, -0.012), (uM, v1, -0.012), (um, v1, -0.012)], hint=(0, 0, 1), uvfn=f)

def slab(mat, u0, u1, v0, v1, h, ch, off):
    a0, a1 = min(u0, u1), max(u0, u1); top = [(a0 + ch, v0 + ch, h), (a1 - ch, v0 + ch, h), (a1 - ch, v1 - ch, h), (a0 + ch, v1 - ch, h)]
    face(mat, top, hint=(0, 0, 1), off=off)
    ctr = ((a0 + a1) / 2, (v0 + v1) / 2, h - 0.2)
    if ch <= 0: return
    cor = [(a0, v0, h - ch), (a1, v0, h - ch), (a1, v1, h - ch), (a0, v1, h - ch)]
    for i in range(4): face(mat, [top[i], top[(i + 1) % 4], cor[(i + 1) % 4], cor[i]], center=ctr, off=off)
def cuts(a, b, step=1):
    """slab cell boundaries: every whole metre between a and b (joints then fall on the 0.5 m paver joints of ct_pavers), ends at a / b."""
    lo, hi = min(a, b), max(a, b); k = (math.floor(lo / step + 1e-9) + 1) * step; out = [lo]
    while k < hi - 1e-6: out.append(float(k)); k += step
    out.append(hi); return out
def slab_grid(mat, u0, u1, v0, v1, h, ch, rnd, skip=None, step=1):
    cu, cv = cuts(u0, u1, step), cuts(v0, v1, step)
    for i in range(len(cu) - 1):
        for j in range(len(cv) - 1):
            if skip and skip(cu[i], cu[i + 1], cv[j], cv[j + 1]): continue
            slab(mat, cu[i], cu[i + 1], cv[j], cv[j + 1], h, ch, (rnd.randrange(8) / 8.0, rnd.randrange(8) / 8.0))
def walk_slabs(u0, u1, lod, rnd, v0=0.0, v1=RUN, mat="CT_Pavers", ch=0.004, skip=None, step=1):
    if lod == 1: face(mat, [(u0, v0, H), (u1, v0, H), (u1, v1, H), (u0, v1, H)], hint=(0, 0, 1))
    else: slab_grid(mat, u0, u1, v0, v1, H, ch, rnd, skip, step)
def vwall(mat, u, v0, v1, hh, side):
    face(mat, [(u, v0, 0), (u, v1, 0), (u, v1, hh), (u, v0, hh)], hint=(side, 0, 0))

# ------------------------------------------------------------------ run pieces
SPEC = {
 "res": dict(carr=[(-3.25, 3.25)], kerbs=[(3.25, -1), (-3.25, 1)], walks=[(3.5, 5.25), (-5.25, -3.5)], medians=[], dashes=[0.0], edges=[], half=5.25, inlets=[3.25, -3.25]),
 "art": dict(carr=[(1.0, 8.0), (-8.0, -1.0)], kerbs=[(8.0, -1), (-8.0, 1), (1.0, 1), (-1.0, -1)], walks=[(8.25, 11.0), (-11.0, -8.25)], medians=[(-0.75, 0.75)], dashes=[4.5, -4.5], edges=[7.6, 1.4, -1.4, -7.6], half=11.0, inlets=[8.0, -8.0]),
 "alley": dict(carr=[(-1.75, 1.75)], kerbs=[], walks=[], medians=[], dashes=[], edges=[], half=2.0, inlets=[]),
}
def manhole(cu, cv):
    man = LAY["manhole"]; ring = [(cu + 0.39 * math.cos(TAU * i / 14), cv + 0.39 * math.sin(TAU * i / 14)) for i in range(15)]
    fu = lambda u, v, w: mk_uv(man[0] + 64 + (u - cu) * 160, man[1] + 64 + (v - cv) * 160)
    for i in range(14): face("CT_RoadMark", [(cu, cv, 0.008), (*ring[i], 0.008), (*ring[i + 1], 0.008)], hint=(0, 0, 1), uvfn=fu)
    for i in range(14): face("CT_RoadMark", [(*ring[i], 0), (*ring[i + 1], 0), (*ring[i + 1], 0.008), (*ring[i], 0.008)], center=(cu, cv, 0), uvfn=lambda u, v, w: mk_uv(man[0] + 40, man[1] + 64))
def alley_valley(lod, rnd):
    """central concrete V-valley (depth 4 cm, 0.5 m wide) with one 0.9 m drain inlet; asphalt halves either side, flush concrete edge strips (2 m slabs)."""
    d = -0.04; vw = lambda u: d * (1 - abs(u) / 0.25); v0, v1 = 3.55, 4.45; q = lambda p, **k: face("CT_Concrete", p, hint=(0, 0, 1), **k)
    for (a_, b_) in ((0.0, v0), (v1, RUN)):
        q([(-0.25, a_, 0), (0, a_, d), (0, b_, d), (-0.25, b_, 0)], off=(rnd.random(), 0)); q([(0, a_, d), (0.25, a_, 0), (0.25, b_, 0), (0, b_, d)], off=(rnd.random(), 0))
    if lod == 1: q([(-0.25, v0, 0), (0, v0, d), (0, v1, d), (-0.25, v1, 0)]); q([(0, v0, d), (0.25, v0, 0), (0.25, v1, 0), (0, v1, d)]); return
    q([(-0.25, v0, 0), (-0.1, v0, vw(-0.1)), (-0.1, v1, vw(-0.1)), (-0.25, v1, 0)]); q([(0.1, v0, vw(0.1)), (0.25, v0, 0), (0.25, v1, 0), (0.1, v1, vw(0.1))])
    cc = (0, (v0 + v1) / 2, -0.08); fl = -0.16
    for vv in (v0, v1): face("CT_Asphalt", [(-0.1, vv, vw(-0.1)), (0, vv, d), (0.1, vv, vw(0.1)), (0.1, vv, fl), (-0.1, vv, fl)], toward=cc)
    for uu in (-0.1, 0.1): face("CT_Asphalt", [(uu, v0, vw(uu)), (uu, v1, vw(uu)), (uu, v1, fl), (uu, v0, fl)], toward=cc)
    face("CT_Asphalt", [(-0.1, v0, fl), (0.1, v0, fl), (0.1, v1, fl), (-0.1, v1, fl)], hint=(0, 0, 1))
    g = LAY["grate"]; f = lambda u, v, w: mk_uv(g[0] + (v - v0) / (v1 - v0) * g[2], g[1] + (u + 0.1) / 0.2 * g[3])
    face("CT_RoadMark", [(-0.1, v0, -0.03), (0.1, v0, -0.03), (0.1, v1, -0.03), (-0.1, v1, -0.03)], hint=(0, 0, 1), uvfn=f)
def build_run(kind, lod, variant="a", crosswalk=False):
    S = SPEC[kind]; rnd = random.Random({"res": 11, "art": 23, "alley": 37}[kind] * 10 + (5 if variant == "b" else 0) + (2 if crosswalk else 0))
    zv0, zv1 = (2.8, 5.2) if crosswalk else (None, None)
    # asphalt (flat); a margin of GW is left at each kerb for the concrete gutter
    if kind == "alley":
        alley_valley(lod, rnd)
        for (a0, a1) in ((-1.75, -0.25), (0.25, 1.75)): face("CT_Asphalt", [(a0, 0, 0), (a1, 0, 0), (a1, RUN, 0), (a0, RUN, 0)], hint=(0, 0, 1))
        if lod == 0:
            slab("CT_Asphalt", 0.55, 1.45, 5.6, 7.2, 0.004, 0.003, (0.31, 0.57)); manhole(-1.05, 2.2)
        for (u0, u1) in ((1.75, 2.0), (-2.0, -1.75)):
            if lod == 1: face("CT_Concrete", [(u0, 0, 0), (u1, 0, 0), (u1, RUN, 0), (u0, RUN, 0)], hint=(0, 0, 1))
            else:
                for i in range(4): slab("CT_Concrete", u0, u1, i * 2.0, i * 2.0 + 2.0, 0.0, 0.004, (rnd.random(), rnd.random()))
    for (c0, c1) in ([] if kind == "alley" else S["carr"]):
        ku = {k[0]: k[1] for k in S["kerbs"]}; a0 = c0 + (GW if c0 in ku else 0.0); a1 = c1 - (GW if c1 in ku else 0.0)
        face("CT_Asphalt", [(a0, 0, 0), (a1, 0, 0), (a1, RUN, 0), (a0, RUN, 0)], hint=(0, 0, 1), off=(0.5 if variant == "b" else 0.0, 0.0))
    if variant == "b" and lod == 0 and kind != "alley":
        pu = 1.2 if kind == "res" else 2.7; slab("CT_Asphalt", pu - 0.7, pu + 0.7, 1.0, 3.3, 0.004, 0.003, (0.31, 0.57))
    # kerbs + gutters + inlets
    for (uk, mu) in S["kerbs"]:
        path = straight((uk, 0.0), (uk, RUN), (mu, 0.0)); kerb_stones(path, lod, rnd)
        if uk in S["inlets"]:
            v0 = (2.2 if (uk > 0) == (variant == "a") else 5.0); gutter_inlet(uk, mu, v0, v0 + 0.9, lod)
        else: gutter_strip(path, 0.0, lod)
    # walks
    for (u0, u1) in S["walks"]:
        walk_slabs(u0, u1, lod, rnd); outer = u1 if abs(u1) > abs(u0) else u0; vwall("CT_Pavers", outer, 0, RUN, H, 1 if outer > 0 else -1)
    for (u0, u1) in S["medians"]:
        walk_slabs(u0, u1, lod, rnd, mat="CT_Concrete", ch=0.004, step=2)
    # markings
    if variant == "b" and lod == 0: manhole(-1.6 if kind == "res" else 6.2, 6.4)
    wl = 0.006 if lod == 0 else 0.012
    for uc in S["dashes"]:
        if crosswalk: strip_quad(LAY["dashed_white"], uc, 0.125, 0, zv0, wl); strip_quad(LAY["dashed_white"], uc, 0.125, zv1, RUN, wl)
        else: strip_quad(LAY["dashed_white"], uc, 0.125, 0, RUN, wl)
    for uc in S["edges"]: strip_quad(LAY["solid_white"], uc, 0.125, 0, RUN, wl)
    if crosswalk:
        for (c0, c1) in S["carr"]:
            ku = {k[0]: k[1] for k in S["kerbs"]}; a0 = c0 + (GW if c0 in ku else 0) + 0.2; a1 = c1 - (GW if c1 in ku else 0) - 0.2
            zebra_quad("u", a0, a1, zv0, zv1, wl)
    h = S["half"]
    SN = {"snap_start": ((0, 0, 0), math.pi), "snap_end": ((0, RUN, 0), 0.0), "snap_left": ((h, RUN / 2, 0), math.pi / 2), "snap_right": ((-h, RUN / 2, 0), -math.pi / 2)}
    cols = [((0, RUN / 2, -0.1), (2 * (S["carr"][0][1] if kind != "art" else 8.0), RUN, 0.2))]
    for (u0, u1) in S["walks"]: cols.append((((u0 + u1) / 2 - (0.125 if u1 > 0 else -0.125), RUN / 2, H / 2 - 0.0), (abs(u1 - u0) + 0.25, RUN, H)))
    for (u0, u1) in S["medians"]: cols.append((((u0 + u1) / 2, RUN / 2, H / 2), (u1 - u0 + 0.5, RUN, H)))
    if kind == "alley": cols = [((0, RUN / 2, -0.1), (4.0, RUN, 0.2))]
    return SN, cols

# ------------------------------------------------------------------ junctions
JS = {"res": dict(a=3.25, w=2.0, H=5.25, zeb=(3.45, 5.05)), "art": dict(a=8.0, w=3.0, H=11.0, zeb=(8.2, 10.6), med=1.0)}
def R(k, p):
    x, y = p[0], p[1]
    for _ in range(k % 4): x, y = -y, x
    return (x, y) + tuple(p[2:])
def Rn(k, p):
    return R(-k, p)
def ang_rot(a, k): return a + k * math.pi / 2
def build_junction(kind, lod, arms):
    """arms: subset of 'ENWS'. Corners are filleted where two adjacent arms exist; a missing arm leaves a straight kerb + sidewalk across that side."""
    J = JS[kind]; a, w, Hh = J["a"], J["w"], J["H"]; r = w; rr = r + GW; ain = a - GW; rnd = random.Random(7 + len(arms) * 13 + (3 if kind == "art" else 0))
    narc = 6 if lod == 0 else 3; order = "ENWS"; present = [i for i in range(4) if order[i] in arms]
    # corner k connects arm k and arm k+1 (CCW): centre direction theta = 45 + 90 k
    def corner_C(k): return (Hh * math.copysign(1, math.cos(math.radians(45 + 90 * k))), Hh * math.copysign(1, math.sin(math.radians(45 + 90 * k))))
    def corner_arc(k, radius): C = corner_C(k); th = 45 + 90 * k; return arc(C, radius, math.radians(th + 225), math.radians(th + 135), narc)
    def arm_seg(i):
        pts = [(Hh, -ain), (Hh, ain)]; return [R(i, p) for p in pts]
    outline = []; kerb_paths = []; gut_paths = []; fillets = []; straights = []
    for idx, i in enumerate(present):
        outline += arm_seg(i); nxt = present[(idx + 1) % len(present)]
        if nxt == (i + 1) % 4 and len(present) > 1:         # adjacent -> fillet at corner i
            k = i; pa = corner_arc(k, rr); outline += [(p.x, p.y) for p in pa.P]; fillets.append(k)
        else:                                               # skip -> straight side across the missing arm (only valid when exactly one arm is missing)
            miss = (i + 1) % 4; straights.append(miss)
    # asphalt: fan from the origin
    ring = outline + [outline[0]]
    for i in range(len(ring) - 1): face("CT_Asphalt", [(0, 0, 0), (*ring[i], 0), (*ring[i + 1], 0)], hint=(0, 0, 1), off=(0.25, 0.25))
    # fillet kerbs, gutters, walks
    for k in fillets:
        C = corner_C(k); kp = corner_arc(k, r); kerb_stones(kp, lod, rnd, step=1.0); gutter_strip(kp, 0.0, lod)
        th = 45 + 90 * k; wr = r - KW; pa = arc(C, wr, math.radians(th + 225), math.radians(th + 135), narc)
        walk_ring = [(p.x, p.y, H) for p in pa.P]; tri_fan("CT_Pavers", (C[0], C[1], H), walk_ring, hint=(0, 0, 1), off=(rnd.random(), rnd.random()))
    # straight side(s) for a missing arm
    for miss in straights:
        # side at direction `miss`: kerb line at distance a from the centre, running across the whole piece, road toward the centre
        p0 = R(miss, (a, -Hh)); p1 = R(miss, (a, Hh)); m = R(miss, (-1.0, 0.0)); kp = straight(p0, p1, m)
        kerb_stones(kp, lod, rnd); gutter_strip(kp, 0.0, lod)
        u0, u1 = a + KW, Hh
        A = R(miss, (u0, -Hh)); Bq = R(miss, (u1, Hh)); xa, xb, ya, yb = min(A[0], Bq[0]), max(A[0], Bq[0]), min(A[1], Bq[1]), max(A[1], Bq[1])
        if lod == 1: face("CT_Pavers", [(xa, ya, H), (xb, ya, H), (xb, yb, H), (xa, yb, H)], hint=(0, 0, 1))
        else: slab_grid("CT_Pavers", xa, xb, ya, yb, H, 0.004, rnd)
        wall = [(*R(miss, (u1, -Hh)), 0), (*R(miss, (u1, Hh)), 0), (*R(miss, (u1, Hh)), H), (*R(miss, (u1, -Hh)), H)]; face("CT_Pavers", wall, hint=(*R(miss, (1.0, 0.0)), 0))
    # arterial: median islands in each arm
    isl = []
    if kind == "art":
        for i in present:
            cn = (Hh - 2.0 * 1.0 + 0.0, 0.0); cn = (a + 1.0, 0.0); P1 = Path([(Hh, 1.0), (cn[0], 1.0)], [(0, 1), (0, 1)]); P3 = Path([(cn[0], -1.0), (Hh, -1.0)], [(0, -1), (0, -1)])
            nn = 12 if lod == 0 else 4; Pn = arc(cn, 1.0, math.pi / 2, 3 * math.pi / 2, nn)
            def rot_path(p): return Path([R(i, (q.x, q.y)) for q in p.P], [R(i, (q.x, q.y)) for q in p.M])
            kp = concat([rot_path(P1), rot_path(Pn), rot_path(P3)]); kerb_stones(kp, lod, rnd, step=1.0); gutter_strip(kp, 0.002, lod)
            top = [(Hh, 0.75), (cn[0], 0.75)] + [(cn[0] + 0.75 * math.cos(t), 0.75 * math.sin(t)) for t in [math.pi / 2 + math.pi * j / nn for j in range(nn + 1)]][1:] + [(cn[0], -0.75), (Hh, -0.75)]
            c0 = (cn[0] + 0.4, 0.0); tp = [(*R(i, p), H) for p in top]; tri_fan("CT_Concrete", (*R(i, c0), H), tp + [tp[0]], hint=(0, 0, 1), off=(rnd.random(), rnd.random()))
            isl.append(i)
    # crosswalks
    wl = 0.006 if lod == 0 else 0.012; z0, z1 = J["zeb"]
    for i in present:
        spans = [(-(ain - 0.2), ain - 0.2)] if kind == "res" else [(1.5, 7.5), (-7.5, -1.5)]
        for (s0, s1) in spans:
            pts = [R(i, (z0, s0)), R(i, (z1, s0)), R(i, (z1, s1)), R(i, (z0, s1))]; zx, zy = LAY["zebra"][0], LAY["zebra"][1]
            def fz(u, v, ww, i=i, s0=s0): e = Rn(i, (u, v)); return mk_uv(zx + (e[1] - s0) * 256, zy + (e[0] - z0) * 256)
            face("CT_RoadMark", [(*p, wl) for p in pts], hint=(0, 0, 1), uvfn=fz)
    # snaps + collision
    SN = {}; names = ["snap_east", "snap_north", "snap_west", "snap_south"]
    for i in present:
        e = R(i, (Hh, 0.0)); SN[names[i]] = ((e[0], e[1], 0.0), [math.pi / 2, 0.0, -math.pi / 2, math.pi][i])
    cols = [("box", (0, 0, -0.1), (2 * Hh, 2 * Hh, 0.2))]; hulls = []
    for k in fillets:
        C = corner_C(k); th = 45 + 90 * k; hp = [C] + [(p.x, p.y) for p in arc(C, r, math.radians(th + 225), math.radians(th + 135), 3).P]; hulls.append(hp)
    for miss in straights:
        c = R(miss, ((a + KW + Hh) / 2, 0.0)); sz = (Hh - a - KW, 2 * Hh) if miss in (0, 2) else (2 * Hh, Hh - a - KW)
        cc = R(miss, ((a + Hh) / 2 - KW / 2 + KW / 2 * 0, 0.0)); lo = a - 0.0
        cl = R(miss, ((lo + Hh) / 2, 0.0)); szz = ((Hh - lo), 2 * Hh) if miss in (0, 2) else (2 * Hh, (Hh - lo)); cols.append(("box", (cl[0], cl[1], H / 2), (szz[0], szz[1], H)))
    for i in isl:
        c = R(i, ((a + 1.0 + Hh) / 2 - 0.5 * 0, 0.0)); sz = (Hh - a, 2.0) if i in (0, 2) else (2.0, Hh - a); cols.append(("box", (c[0], c[1], H / 2), (sz[0], sz[1], H)))
    return SN, cols, hulls

# ------------------------------------------------------------------ kerb / sidewalk standalone pieces
def build_sidewalk(width, lod, with_walk=True, pit=False):
    rnd = random.Random(int(width * 10) + (50 if with_walk else 0) + (7 if pit else 0)); path = straight((0.0, 0.0), (0.0, RUN), (-1.0, 0.0)); kerb_stones(path, lod, rnd); gutter_strip(path, 0.0, lod)
    cols = []
    if with_walk:
        PU0, PU1, PV0, PV1 = 1.0, 2.0, 3.0, 4.0
        skip = (lambda a_, b_, c_, d_: a_ >= PU0 - 1e-6 and b_ <= PU1 + 1e-6 and c_ >= PV0 - 1e-6 and d_ <= PV1 + 1e-6) if (pit and lod == 0) else None
        walk_slabs(KW, width, lod, rnd, skip=skip); vwall("CT_Pavers", width, 0, RUN, H, 1); cols.append(("box", ((width) / 2, RUN / 2, H / 2), (width, RUN, H)))
        SN = {"snap_start": ((0, 0, 0), math.pi), "snap_end": ((0, RUN, 0), 0.0), "snap_back": ((width, RUN / 2, 0), math.pi / 2)}
        if pit:
            if lod == 1:                                             # LOD1: the pit is a flat dark quad on the walk
                face("CT_Asphalt", [(PU0, PV0, H + 0.002), (PU1, PV0, H + 0.002), (PU1, PV1, H + 0.002), (PU0, PV1, H + 0.002)], hint=(0, 0, 1))
            else:                                                    # 1 x 1 m pit, 12 cm deep, gravel floor (CT_Asphalt) with a 4 cm concrete rim
                dn = H - 0.12; c = ((PU0 + PU1) / 2, (PV0 + PV1) / 2, (H + dn) / 2); rim = 0.04
                rect = [(PU0, PV0), (PU1, PV0), (PU1, PV1), (PU0, PV1)]
                for i in range(4):
                    p, q = rect[i], rect[(i + 1) % 4]
                    face("CT_Concrete", [(p[0], p[1], H), (q[0], q[1], H), (q[0], q[1], dn), (p[0], p[1], dn)], toward=c)
                face("CT_Asphalt", [(PU0, PV0, dn), (PU1, PV0, dn), (PU1, PV1, dn), (PU0, PV1, dn)], hint=(0, 0, 1), off=(0.3, 0.2))
            SN_MK["mk_tree_base"] = (((PU0 + PU1) / 2, (PV0 + PV1) / 2, H - 0.12), 0.0, -math.pi / 2)
    else:
        cols.append(("box", (KW / 2, RUN / 2, H / 2), (KW, RUN, H))); SN = {"snap_start": ((0, 0, 0), math.pi), "snap_end": ((0, RUN, 0), 0.0)}
    return SN, cols, []

# ------------------------------------------------------------------ finish: join, collision, markers, export
def sel(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
def tris(ob): return sum(len(p.vertices) - 2 for p in ob.data.polygons)
def finish_lod(ID, lod):
    objs = []
    for m in ["CT_Asphalt", "CT_Concrete", "CT_Pavers", "CT_RoadMark"]:
        if m not in BM or not BM[m].faces: continue
        bm = BM[m]; bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); me = bpy.data.meshes.new(m); bm.to_mesh(me); bm.free()
        ob = bpy.data.objects.new(m, me); bpy.context.collection.objects.link(ob); me.materials.append(MATS[m]); objs.append(ob)
    BM.clear(); sel(objs); bpy.ops.object.join(); ob = bpy.context.active_object; ob.name = ID + "_LOD%d" % lod; ob.data.name = ob.name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
    wn = ob.modifiers.new("WN", "WEIGHTED_NORMAL"); wn.keep_sharp = True; wn.mode = "FACE_AREA"; wn.weight = 50
    tr = ob.modifiers.new("Tri", "TRIANGULATE"); tr.keep_custom_normals = True
    for m in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
    return ob
def make_col(ID, cols, hulls):
    bm = bmesh.new()
    for kind, c, s in cols:
        g = bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, vec=Vector((s[0], s[1], s[2])), verts=g["verts"]); bmesh.ops.translate(bm, vec=Vector(B(*c)), verts=g["verts"])
    for hp in hulls:
        vs = [bm.verts.new(B(p[0], p[1], z)) for p in hp for z in (0.0, H)]; bmesh.ops.convex_hull(bm, input=vs, use_existing_faces=False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new(ID + "_col"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new(ID + "_col", me); bpy.context.collection.objects.link(ob); return ob
def make_markers(SN):
    out = []
    SN = dict(SN); SN.update(SN_MK); SN_MK.clear()
    for n, v in SN.items():
        p, rz = v[0], v[1]; rx = v[2] if len(v) > 2 else 0.0
        e = bpy.data.objects.new(n, None); e.empty_display_type = "ARROWS"; e.empty_display_size = 0.3
        e.location = B(*p); e.rotation_euler = (rx, 0, rz or 0.0); bpy.context.collection.objects.link(e); out.append(e)
    return out
def export(ID, objs):
    os.makedirs(OUT, exist_ok=True); sel(objs); path = os.path.join(OUT, ID + ".gltf")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", export_texture_dir="textures", use_selection=True, export_yup=True, export_apply=False,
                              export_image_format="AUTO", export_tangents=False, export_animations=False, export_morph=False, export_extras=False, export_materials="EXPORT", export_vertex_color="NONE")
    js = json.load(open(path))
    for n in js["nodes"]:
        if n["name"].endswith("_col"): n.setdefault("extensions", {})["KHR_node_visibility"] = {"visible": False}
    for m in js["materials"]:                                # the 4.2 exporter writes BLEND for a linked alpha; the roadmark atlas is a cut-out -> MASK (Godot: alpha scissor, no sorting issues)
        if m["name"] == "CT_RoadMark": m["alphaMode"] = "MASK"; m["alphaCutoff"] = 0.5
    used = js.setdefault("extensionsUsed", [])
    if "KHR_node_visibility" not in used: used.append("KHR_node_visibility")
    json.dump(js, open(path, "w"), indent=1); return path, js

# =================================================================== city_road_kit_v2: additive pieces (v1 files stay unchanged). Everything above this line is the v1 builder.
WL_ = lambda lod: 0.006 if lod == 0 else 0.012
CRW = {"res": 0.030, "art": 0.035}                                                   # crown height at the lane / carriageway centre (m)
CARR2 = {"res": [(-2.95, 2.95, 0.0, 2.95)], "art": [(1.3, 7.7, 4.5, 3.2), (-7.7, -1.3, -4.5, 3.2)]}   # (u0, u1, crown line u, half width): asphalt only (the 0.3 m gutters stay flat at y = 0 like v1)
def sstep(v): t = max(0.0, min(1.0, v / RUN)); return t * t * (3 - 2 * t)
CF = {"full": lambda v: 1.0, "flat": lambda v: 0.0, "taper": lambda v: 1.0 - sstep(v)}   # crown factor along the run: full crown, none (= v1 flat), taper = full crown at v = 0 easing to flat at v = 8 (smoothstep: slope 0 at both ends)
def hcrown(kind, u, k):
    c = CRW[kind] * k
    for a0, a1, uc, hw in CARR2[kind]:
        if a0 - 1e-9 <= u <= a1 + 1e-9: return c * max(0.0, 1.0 - ((u - uc) / hw) ** 2)
    return 0.0
def asph_uvfn(var):                                  # three UV phases of the 8 m asphalt tile (a: as v1, b: rotated 90 deg + offset, c: mirrored + offset) to break the 8 m repeat
    if var == "b": return lambda u, v, w: (v / 8.0 + 0.37, -u / 8.0 + 0.11)
    if var == "c": return lambda u, v, w: (-u / 8.0 + 0.50, v / 8.0 + 0.21)
    return lambda u, v, w: (u / 8.0, v / 8.0)
def crown_asphalt(kind, lod, cfname, var):
    cf = CF[cfname]; nu = 1 if cfname == "flat" else (12 if lod == 0 else 4)
    vs = [0.0, RUN] if cfname in ("full", "flat") else ([float(i) for i in range(9)] if lod == 0 else [0.0, 2.0, 4.0, 6.0, 8.0]); uvf = asph_uvfn(var)
    for a0, a1, uc, hw in CARR2[kind]:
        us = [a0 + (a1 - a0) * i / nu for i in range(nu + 1)]
        for i in range(nu):
            for j in range(len(vs) - 1):
                P = [(us[i], vs[j]), (us[i + 1], vs[j]), (us[i + 1], vs[j + 1]), (us[i], vs[j + 1])]
                face("CT_Asphalt", [(u, v, hcrown(kind, u, cf(v))) for u, v in P], hint=(0, 0, 1), uvfn=uvf)
def dash_h(kind, lod, cfname, rect, uc, wid, v0, v1):
    cf = CF[cfname]; x0, y0 = rect[0], rect[1]; umin = uc - wid / 2; n = 1 if cfname != "taper" else max(1, int(round(v1 - v0)))
    vs = [v0 + (v1 - v0) * i / n for i in range(n + 1)]; f = lambda u, v, w: mk_uv(x0 + (v - v0) * 256, y0 + (u - umin) * 256)
    for j in range(n):
        P = [(umin, vs[j]), (umin + wid, vs[j]), (umin + wid, vs[j + 1]), (umin, vs[j + 1])]
        face("CT_RoadMark", [(u, v, hcrown(kind, uc, cf(v)) + WL_(lod)) for u, v in P], hint=(0, 0, 1), uvfn=f)
def zebra_h(kind, lod, cfname, a0, a1, l0, l1):
    cf = CF[cfname]; x0, y0 = LAY["zebra"][0], LAY["zebra"][1]; n = max(1, int(round((a1 - a0) / 0.5))); us = [a0 + (a1 - a0) * i / n for i in range(n + 1)]
    f = lambda u, v, w: mk_uv(x0 + (u - a0) * 256, y0 + (v - l0) * 256)
    for i in range(n):
        P = [(us[i], l0), (us[i + 1], l0), (us[i + 1], l1), (us[i], l1)]
        face("CT_RoadMark", [(u, v, hcrown(kind, (u if True else 0), cf(v)) + WL_(lod)) for u, v in P], hint=(0, 0, 1), uvfn=f)
def stop_h(kind, lod, cfname, ua, ub, v0=7.0):
    cf = CF[cfname]; r = LAY["stopline"]; t = r[3] / 256.0; n = max(1, int(round((ub - ua) / 0.5))); us = [ua + (ub - ua) * i / n for i in range(n + 1)]
    f = lambda u, v, w: mk_uv(r[0] + (u - ua) * 256, r[1] + (v - v0) * 256)
    for i in range(n):
        P = [(us[i], v0), (us[i + 1], v0), (us[i + 1], v0 + t), (us[i], v0 + t)]
        face("CT_RoadMark", [(u, v, hcrown(kind, u, cf(v)) + WL_(lod)) for u, v in P], hint=(0, 0, 1), uvfn=f)
RAMP = {"res": 5.25, "art": 10.0}           # u (absolute) where the dropped-kerb ramp reaches walk height; the ramp starts at the kerb's road face at y = 0
def build_run_v2(kind, lod, var="a", cfname="full", xwalk=False, ramps=False, stop=False):
    S = SPEC[kind]; cf = CF[cfname]; rnd = random.Random(2000 + {"res": 1, "art": 2}[kind] * 100 + ord(var) * 3 + (7 if xwalk else 0) + (5 if ramps else 0) + (11 if stop else 0) + {"full": 0, "flat": 1, "taper": 2}[cfname] * 17)
    zv0, zv1 = (2.8, 5.2) if xwalk else (None, None); RV = (3.0, 5.0); top = RAMP[kind]; wl = WL_(lod); ku = {k[0]: k[1] for k in S["kerbs"]}
    crown_asphalt(kind, lod, cfname, var)
    spans = [(0.0, RUN)] if not ramps else [(0.0, RV[0]), (RV[1], RUN)]
    for (uk, mu) in S["kerbs"]:
        for (s0, s1) in spans: kerb_stones(straight((uk, s0), (uk, s1), (mu, 0.0)), lod, rnd)
        if uk in S["inlets"]:
            v0 = (0.9 if uk > 0 else 6.1) if ramps else {"a": (2.2 if uk > 0 else 5.0), "b": (5.0 if uk > 0 else 2.2), "c": (0.8 if uk > 0 else 6.3)}[var]; gutter_inlet(uk, mu, v0, v0 + 0.9, lod)
        else:
            for (s0, s1) in spans: gutter_strip(straight((uk, s0), (uk, s1), (mu, 0.0)), 0.0, lod)
    for (u0, u1) in S["walks"]:
        sgn = 1 if u1 > 0 else -1; outer = u1 if sgn > 0 else u0
        if not ramps: walk_slabs(u0, u1, lod, rnd)
        else:
            lo, hi = (top, u1) if sgn > 0 else (u0, -top)
            if lod == 1:
                for (a_, b_) in ((0.0, RV[0]), (RV[1], RUN)): face("CT_Pavers", [(u0, a_, H), (u1, a_, H), (u1, b_, H), (u0, b_, H)], hint=(0, 0, 1))
                if hi - lo > 0.01: face("CT_Pavers", [(lo, RV[0], H), (hi, RV[0], H), (hi, RV[1], H), (lo, RV[1], H)], hint=(0, 0, 1))
            else:
                skip = (lambda a_, b_, c_, d_: c_ >= RV[0] - 1e-6 and d_ <= RV[1] + 1e-6 and ((b_ <= top + 1e-6) if sgn > 0 else (a_ >= -top - 1e-6)))
                slab_grid("CT_Pavers", u0, u1, 0.0, RUN, H, 0.004, rnd, skip)
            ua = sgn * abs([k for k in ku if (k > 0) == (sgn > 0) and abs(k) > 1.5][0]); ub = sgn * top
            face("CT_Concrete", [(ua, RV[0], 0), (ub, RV[0], H), (ub, RV[1], H), (ua, RV[1], 0)], hint=(0, 0, 1), off=(rnd.random(), rnd.random()))
            face("CT_Concrete", [(ua, RV[0], 0), (ub, RV[0], H), (ua, RV[0], H)], hint=(0, 1, 0)); face("CT_Concrete", [(ua, RV[1], 0), (ub, RV[1], H), (ua, RV[1], H)], hint=(0, -1, 0))
        vwall("CT_Pavers", outer, 0, RUN, H, sgn)
    for (u0, u1) in S["medians"]:
        if not ramps: walk_slabs(u0, u1, lod, rnd, mat="CT_Concrete", ch=0.004, step=2)
        elif lod == 1:
            for (a_, b_) in ((0.0, RV[0]), (RV[1], RUN)): face("CT_Concrete", [(u0, a_, H), (u1, a_, H), (u1, b_, H), (u0, b_, H)], hint=(0, 0, 1))
        else: walk_slabs(u0, u1, lod, rnd, mat="CT_Concrete", ch=0.004, step=1, skip=lambda a_, b_, c_, d_: c_ >= RV[0] - 1e-6 and d_ <= RV[1] + 1e-6)
        if ramps:                                            # median cut-through: flat concrete at road level, cheeks at both ends
            face("CT_Concrete", [(-1.3, RV[0], 0), (1.3, RV[0], 0), (1.3, RV[1], 0), (-1.3, RV[1], 0)], hint=(0, 0, 1), off=(0.2, 0.7))
            face("CT_Concrete", [(-1.0, RV[0], 0), (1.0, RV[0], 0), (1.0, RV[0], H), (-1.0, RV[0], H)], hint=(0, 1, 0)); face("CT_Concrete", [(-1.0, RV[1], 0), (1.0, RV[1], 0), (1.0, RV[1], H), (-1.0, RV[1], H)], hint=(0, -1, 0))
    for uc in S["dashes"]:
        if xwalk: dash_h(kind, lod, cfname, LAY["dashed_white"], uc, 0.125, 0, zv0); dash_h(kind, lod, cfname, LAY["dashed_white"], uc, 0.125, zv1, RUN)
        else: dash_h(kind, lod, cfname, LAY["dashed_white"], uc, 0.125, 0, RUN)
    for uc in S["edges"]: dash_h(kind, lod, cfname, LAY["solid_white"], uc, 0.125, 0, RUN)
    if xwalk:
        for (c0, c1) in S["carr"]:
            a0 = c0 + (GW if c0 in ku else 0) + 0.2; a1 = c1 - (GW if c1 in ku else 0) - 0.2; zebra_h(kind, lod, cfname, a0, a1, zv0, zv1)
        if ramps and kind == "art": zebra_h(kind, lod, cfname, -0.95, 0.95, zv0, zv1)
    if stop: stop_h(kind, lod, cfname, *((0.15, 2.95) if kind == "res" else (1.5, 7.5)))
    h = S["half"]; SN = {"snap_start": ((0, 0, 0), math.pi), "snap_end": ((0, RUN, 0), 0.0), "snap_left": ((h, RUN / 2, 0), math.pi / 2), "snap_right": ((-h, RUN / 2, 0), -math.pi / 2)}
    c = CRW[kind] if cfname != "flat" else 0.0; cols = []
    if kind == "res":
        cols.append(("box", (0, RUN / 2, -0.1), (6.5, RUN, 0.2)) if cfname == "flat" else ("hull", [(u, v, z) for v in (0.0, RUN) for (u, z) in ((-3.25, -0.2), (3.25, -0.2), (3.25, 0.0), (0.0, c * (cf(v) if cfname == "taper" else 1.0)), (-3.25, 0.0))]))
    else:
        for (ua_, ub_, cc_) in ((1.0, 8.0, 4.5), (-8.0, -1.0, -4.5)):
            cols.append(("box", ((ua_ + ub_) / 2, RUN / 2, -0.1), (7.0, RUN, 0.2)) if cfname == "flat" else ("hull", [(u, v, z) for v in (0.0, RUN) for (u, z) in ((ua_, -0.2), (ub_, -0.2), (ub_, 0.0), (cc_, c * (cf(v) if cfname == "taper" else 1.0)), (ua_, 0.0))]))
        cols.append(("box", (0, RUN / 2, -0.1), (2.0, RUN, 0.2)))
    for (u0, u1) in S["walks"]:
        sgn = 1 if u1 > 0 else -1; wc = (u0 + u1) / 2 - (0.125 if u1 > 0 else -0.125); ww = abs(u1 - u0) + 0.25
        if not ramps: cols.append(("box", (wc, RUN / 2, H / 2), (ww, RUN, H)))
        else:
            for (a_, b_) in ((0.0, RV[0]), (RV[1], RUN)): cols.append(("box", (wc, (a_ + b_) / 2, H / 2), (ww, b_ - a_, H)))
            kf = [k for k in ku if (k > 0) == (sgn > 0) and abs(k) > 1.5][0]; ua = kf; ub = sgn * top; ow = u1 if sgn > 0 else u0
            cols.append(("hull", [(uu, vv, zz) for vv in RV for (uu, zz) in sorted({(ua, 0.0), (ub, 0.0), (ub, H), (ow, 0.0), (ow, H)})]))   # ramp wedge + landing as one convex body
    for (u0, u1) in S["medians"]:
        if not ramps: cols.append(("box", ((u0 + u1) / 2, RUN / 2, H / 2), (u1 - u0 + 0.5, RUN, H)))
        else:
            for (a_, b_) in ((0.0, RV[0]), (RV[1], RUN)): cols.append(("box", ((u0 + u1) / 2, (a_ + b_) / 2, H / 2), (u1 - u0 + 0.5, b_ - a_, H)))
    return SN, cols
# ------------------------------------------------------------------ mixed residential / arterial junctions: arterial along v (N / S arms, 22 m wide), residential arm(s) E (and W), footprint 22 x 10.5 m
MX = dict(E=5.25, hx=11.0, r=2.0, tip=3.25)
def mx_corner_defs(both):
    d = [("NE", (10.0, 5.25), 180.0, 270.0), ("SE", (10.0, -5.25), 90.0, 180.0)]
    if both: d += [("NW", (-10.0, 5.25), 270.0, 360.0), ("SW", (-10.0, -5.25), 0.0, 90.0)]
    return d
def build_mixed(lod, arms):
    both = "W" in arms; rnd = random.Random(4000 + len(arms)); Ea, r = MX["E"], MX["r"]; narc = 6 if lod == 0 else 3; wl = WL_(lod)
    def A(C, a0, a1, rad=r): return arc(C, rad, math.radians(a0), math.radians(a1), narc)
    # asphalt outline (CCW), fan from the origin
    ol = []
    def add(pts):
        for p in pts:
            q = (p.x, p.y) if hasattr(p, "x") else p
            if not ol or (abs(ol[-1][0] - q[0]) > 1e-9 or abs(ol[-1][1] - q[1]) > 1e-9): ol.append(q)
    add([(-8.0, -Ea), (8.0, -Ea)]); add(A((10.0, -Ea), 180.0, 90.0).P); add([(11.0, -3.25), (11.0, 3.25), (10.0, 3.25)]); add(A((10.0, Ea), 270.0, 180.0).P); add([(-8.0, Ea)])
    if both: add(A((-10.0, Ea), 0.0, -90.0).P); add([(-11.0, 3.25), (-11.0, -3.25), (-10.0, -3.25)]); add(A((-10.0, -Ea), 90.0, 0.0).P)
    ring = ol + [ol[0]]
    for i in range(len(ring) - 1): face("CT_Asphalt", [(0, 0, 0), (*ring[i], 0), (*ring[i + 1], 0)], hint=(0, 0, 1), off=(0.25, 0.25))
    # kerbs + gutters + walk discs at the corners (the straight kerb of the residential arm continues the arc)
    for (nm, C, a0, a1) in mx_corner_defs(both):
        sx = 1 if C[0] > 0 else -1; sz = 1 if C[1] > 0 else -1
        pa = A(C, a0, a1); ext = straight((10.0 * sx, 3.25 * sz), (11.0 * sx, 3.25 * sz), (0.0, -float(sz)))
        # direction of the arc path: always end at the arm side (10, +-3.25) for the E corners; reversed for the W corners
        kp = concat([pa, ext]) if (nm in ("NE", "SW")) else concat([ext, pa]) if False else None
        paths = []
        if nm == "NE": paths = [concat([pa, ext])]
        elif nm == "SE": paths = [concat([ext, pa])]
        elif nm == "NW": paths = [concat([ext, pa])]
        elif nm == "SW": paths = [concat([pa, ext])]
        for kp in paths: kerb_stones(kp, lod, rnd, step=1.0); gutter_strip(kp, 0.0, lod)
        wr = A(C, a0, a1, r - KW); tri_fan("CT_Pavers", (C[0], C[1], H), [(p.x, p.y, H) for p in wr.P], hint=(0, 0, 1), off=(rnd.random(), rnd.random()))
        xa, xb = sorted((10.0 * sx, 11.0 * sx)); za, zb = sorted((3.5 * sz, 5.25 * sz))
        if lod == 1: face("CT_Pavers", [(xa, za, H), (xb, za, H), (xb, zb, H), (xa, zb, H)], hint=(0, 0, 1))
        else: slab_grid("CT_Pavers", xa, xb, za, zb, H, 0.004, rnd)
    if not both:                                                         # T: the arterial's own outer kerb / walk continues on the W side
        kp = straight((-8.0, -Ea), (-8.0, Ea), (1.0, 0.0)); kerb_stones(kp, lod, rnd); gutter_strip(kp, 0.0, lod)
        if lod == 1: face("CT_Pavers", [(-11.0, -Ea, H), (-8.25, -Ea, H), (-8.25, Ea, H), (-11.0, Ea, H)], hint=(0, 0, 1))
        else: slab_grid("CT_Pavers", -11.0, -8.25, -Ea, Ea, H, 0.004, rnd)
        vwall("CT_Pavers", -11.0, -Ea, Ea, H, -1)
    # median islands (N, S)
    cn = (Ea - 1.0, 0.0); nn = 12 if lod == 0 else 4
    for i in (1, 3):
        P1 = Path([(Ea, 1.0), (cn[0], 1.0)], [(0, 1), (0, 1)]); P3 = Path([(cn[0], -1.0), (Ea, -1.0)], [(0, -1), (0, -1)]); Pn = arc(cn, 1.0, math.pi / 2, 3 * math.pi / 2, nn)
        def rot_path(p, i=i): return Path([R(i, (q.x, q.y)) for q in p.P], [R(i, (q.x, q.y)) for q in p.M])
        kp = concat([rot_path(P1), rot_path(Pn), rot_path(P3)]); kerb_stones(kp, lod, rnd, step=1.0); gutter_strip(kp, 0.002, lod)
        top = [(Ea, 0.75), (cn[0], 0.75)] + [(cn[0] + 0.75 * math.cos(t), 0.75 * math.sin(t)) for t in [math.pi / 2 + math.pi * j / nn for j in range(nn + 1)]][1:] + [(cn[0], -0.75), (Ea, -0.75)]
        tp = [(*R(i, p), H) for p in top]; tri_fan("CT_Concrete", (*R(i, (cn[0] + 0.4, 0.0)), H), tp + [tp[0]], hint=(0, 0, 1), off=(rnd.random(), rnd.random()))
    # crossings: zebras across the two arterial arms (per carriageway, as v1) and across the residential arm(s)
    for (z0, z1) in ((3.45, 5.05), (-5.05, -3.45)):
        for (a0, a1) in ((1.5, 7.5), (-7.5, -1.5)): zebra_quad("u", a0, a1, z0, z1, wl)
    for sx in ((1,) if not both else (1, -1)):
        l0, l1 = (9.4, 10.8) if sx > 0 else (-10.8, -9.4); zebra_quad("v", -3.05, 3.05, l0, l1, wl)
    SN = {"snap_north": ((0, Ea, 0.0), 0.0), "snap_south": ((0, -Ea, 0.0), math.pi), "snap_east": ((11.0, 0, 0.0), math.pi / 2)}
    if both: SN["snap_west"] = ((-11.0, 0, 0.0), -math.pi / 2)
    cols = [("box", (0, 0, -0.1), (22.0, 2 * Ea, 0.2))]
    for (nm, C, a0, a1) in mx_corner_defs(both): cols.append(("open", cap_arc(C, r, a0, a1)))
    if not both: cols.append(("open", cap_rect(-11.0, -8.0, -Ea, Ea, (1.0, 0.0))))
    for i in (1, 3): cols.append(("open", cap_island(i, Ea, cn[0])))
    return SN, cols
def cap_arc(C, rad, a0, a1, n=2):
    P = [(C[0] + rad * math.cos(math.radians(a0 + (a1 - a0) * j / n)), C[1] + rad * math.sin(math.radians(a0 + (a1 - a0) * j / n))) for j in range(n + 1)]; out = []
    for j in range(n):
        out.append(([(C[0], C[1], H), (*P[j], H), (*P[j + 1], H)], (0, 0, 1)))
        mx_, my_ = (P[j][0] + P[j + 1][0]) / 2 - C[0], (P[j][1] + P[j + 1][1]) / 2 - C[1]
        out.append(([(*P[j], 0.0), (*P[j + 1], 0.0), (*P[j + 1], H), (*P[j], H)], (mx_, my_, 0)))
    return out
def cap_rect(x0, x1, z0, z1, toward):          # walk strip, skirt on the road side (face toward `toward`)
    out = [([(x0, z0, H), (x1, z0, H), (x1, z1, H), (x0, z1, H)], (0, 0, 1))]
    if toward[0] > 0: out.append(([(x1, z0, 0.0), (x1, z1, 0.0), (x1, z1, H), (x1, z0, H)], (1, 0, 0)))
    elif toward[0] < 0: out.append(([(x0, z0, 0.0), (x0, z1, 0.0), (x0, z1, H), (x0, z0, H)], (-1, 0, 0)))
    return out
def cap_island(i, E_, cn0, a_unused=None):
    pts = [R(i, p) for p in ((E_, 1.0), (cn0, 1.0), (cn0 - 1.0, 0.0), (cn0, -1.0), (E_, -1.0))]; cx = sum(p[0] for p in pts) / 5; cy = sum(p[1] for p in pts) / 5
    out = [([(*pts[0], H), (*pts[1], H), (*pts[2], H)], (0, 0, 1)), ([(*pts[0], H), (*pts[2], H), (*pts[3], H)], (0, 0, 1)), ([(*pts[0], H), (*pts[3], H), (*pts[4], H)], (0, 0, 1))]
    for k in range(1, 4):
        p, q = pts[k], pts[k + 1]; mx_, my_ = (p[0] + q[0]) / 2 - cx, (p[1] + q[1]) / 2 - cy
        out.append(([(*p, 0.0), (*q, 0.0), (*q, H), (*p, H)], (mx_, my_, 0)))
    p, q = pts[0], pts[1]; out.append(([(*p, 0.0), (*q, 0.0), (*q, H), (*p, H)], ((p[0] + q[0]) / 2 - cx, (p[1] + q[1]) / 2 - cy, 0)))
    return out
def junction_v2(kind, lod, arms):
    """same visual geometry as v1 (build_junction is called unchanged); only the collision is replaced: one 0.2 m ground slab + open-top caps (top + road-side skirt) for the corner walks, straight sides and median islands"""
    SN, cols, hulls = build_junction(kind, lod, arms); J = JS[kind]; a, w, Hh = J["a"], J["w"], J["H"]; r = w; present = [i for i in range(4) if "ENWS"[i] in arms]
    new = [("box", (0, 0, -0.1), (2 * Hh, 2 * Hh, 0.2))]
    for idx, i in enumerate(present):
        nxt = present[(idx + 1) % len(present)]
        if nxt == (i + 1) % 4 and len(present) > 1:
            k = i; C = (Hh * math.copysign(1, math.cos(math.radians(45 + 90 * k))), Hh * math.copysign(1, math.sin(math.radians(45 + 90 * k)))); th = 45 + 90 * k; new.append(("open", cap_arc(C, r, th + 225, th + 135)))
        else:
            miss = (i + 1) % 4; A_ = R(miss, (a, -Hh)); B_ = R(miss, (Hh, Hh)); x0, x1 = sorted((A_[0], B_[0])); z0, z1 = sorted((A_[1], B_[1])); tw = R(miss, (-1.0, 0.0)); new.append(("open", cap_rect(x0, x1, z0, z1, tw)))
    if kind == "art":
        for i in present: new.append(("open", cap_island(i, Hh, a + 1.0)))
    return SN, new, []
def make_col(ID, cols, hulls=None):
    bm = bmesh.new()
    for e in cols:
        k = e[0]
        if k == "box":
            c, s = e[1], e[2]; g = bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, vec=Vector((s[0], s[1], s[2])), verts=g["verts"]); bmesh.ops.translate(bm, vec=Vector(B(*c)), verts=g["verts"])
        elif k == "hull":
            vs = [bm.verts.new(B(*p)) for p in e[1]]; bmesh.ops.convex_hull(bm, input=vs, use_existing_faces=False)
        elif k == "open":
            for pts, hint in e[1]:
                vs = [bm.verts.new(B(*p)) for p in pts]; f = bm.faces.new(vs); f.normal_update()
                if f.normal.dot(Vector(B(*hint))) < 0: f.normal_flip()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new(ID + "_col"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new(ID + "_col", me); bpy.context.collection.objects.link(ob); return ob
ASSETS = {}
for _k in ("res", "art"):
    for _v in ("a", "b", "c"): ASSETS["city_road_%s_crown_8m%s" % (_k, "" if _v == "a" else "_" + _v)] = (lambda lod, k=_k, v=_v: build_run_v2(k, lod, v, "full"))
    ASSETS["city_road_%s_taper_8m" % _k] = (lambda lod, k=_k: build_run_v2(k, lod, "a", "taper"))
    ASSETS["city_road_%s_taper_stop_8m" % _k] = (lambda lod, k=_k: build_run_v2(k, lod, "a", "taper", stop=True))
    ASSETS["city_road_%s_stop_8m" % _k] = (lambda lod, k=_k: build_run_v2(k, lod, "a", "flat", stop=True))
    ASSETS["city_road_%s_xwalk_ramps_8m" % _k] = (lambda lod, k=_k: build_run_v2(k, lod, "a", "flat", xwalk=True, ramps=True))
    ASSETS["city_road_%s_crown_xwalk_ramps_8m" % _k] = (lambda lod, k=_k: build_run_v2(k, lod, "a", "full", xwalk=True, ramps=True))
ASSETS["city_junction_mixed_4way"] = lambda lod: build_mixed(lod, "EW")
ASSETS["city_junction_mixed_3way"] = lambda lod: build_mixed(lod, "E")
for _k in ("res", "art"):
    ASSETS["city_junction_%s_4way_v2" % _k] = (lambda lod, k=_k: junction_v2(k, lod, "ENWS"))
    ASSETS["city_junction_%s_3way_v2" % _k] = (lambda lod, k=_k: junction_v2(k, lod, "ESW"))
def norm(ret):
    if len(ret) == 2: return ret[0], ret[1], []
    return ret
def main():
    stats = {}
    for ID, fn in ASSETS.items():
        if ONLY and ID not in ONLY: continue
        reset(); make_materials()
        SN, cols, hulls = norm(fn(1)); lod1 = finish_lod(ID, 1)
        SN, cols, hulls = norm(fn(0)); lod0 = finish_lod(ID, 0)
        col = make_col(ID, cols); mk = make_markers(SN)
        path, js = export(ID, [lod0, lod1, col] + mk)
        stats[ID] = {"lod0": tris(lod0), "lod1": tris(lod1), "col": tris(col), "materials": [m["name"] for m in js["materials"]]}
        print("ASSET", ID, json.dumps(stats[ID]))
    old = {}; sp = os.path.join(OUT, "_build_stats.json")
    if os.path.exists(sp): old = json.load(open(sp))
    old.update(stats); json.dump(old, open(sp, "w"), indent=1)
main()
