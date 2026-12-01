# Gear art wave E1-B (TASKS item 22, gear_tiers_plan.md 7b): the T2 'scrapyard' vest ("Scrapplate Vest",
# gear_body_armor_t2) and helmet ("Riveted Helm", gear_helmet_t2) as KITBASHES of the T1 base meshes
# (build_gear_e1.py padded_vest / shell_cap), re-skinned with the shared T2 set (tools/gear_art_pbr/
# make_textures_t2.py, commit 3c16bc9). Original designs. Same pipeline as E1-A: Blender 4.2, metres,
# transforms applied before bevels, n-gons triangulated, skinned to the Appearance-Proof rig, LOD1 ~40%,
# GLTF_SEPARATE with the external T2 jpgs.
#   * Scrapplate Vest = the T1 Padded Vest shell (same cut, arm holes, neckline, clearance), olive duck,
#     quilting kept but flattened into stitched PLATE POCKETS under salvaged steel plates: two chest
#     plates, two overlapping belly lames, two back plates (stencilled), riveted steel epaulettes on
#     leather shoulder straps with iron buckles, leather binding, leather cinch straps + iron buckles,
#     placket + iron snaps, leather carry loop, care tag. Weights: ProofBody torso bones (as T1).
#   * Riveted Helm = the T1 Shell Cap shell (same fit over head + short02 hair) in olive duck, armoured
#     with a riveted steel crown cross (raised front-to-back comb), a riveted steel brow band, a steel
#     peak with a rolled edge, a flared riveted neck guard, iron vent grommets and a leather chin strap
#     laid over the outermost hair like T1. Rigid on the head bone (as T1).
#   python3 tools/gear_art_pbr/make_textures_t2.py      (once; the T2 set is committed)
#   blender -b --factory-startup -P tools/blender_midstyle/build_gear_e1b.py   (GEAR_E1_ONLY=vest|helmet)
import bpy, bmesh, math, os, json, sys, importlib.util
from mathutils import Vector, Matrix
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ["GEAR_E1_TIER"] = "2"                    # build_gear_e1 reads it at import: OUT = raid/assets/gear/t2
_spec = importlib.util.spec_from_file_location("gear_e1_base", os.path.join(HERE, "build_gear_e1_vestfix.py"))   # T2 vest fix: build_gear_e1.py (feat/gear-e1-t2) + the T1-fix vest shell / binding repair
B = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(B)
E, O, mat = B.E, B.O, B.mat
# Winding fix: E.orient (build_gear_e0.py) uses a mirrored basis, which left every part placed with it (rivets, grommets,
# buckles, snaps, plates ...) inside-out. gear_orient_fix.py keeps the exact placement and flips the winding back.
_sp = importlib.util.spec_from_file_location("gear_orient_fix", os.path.join(HERE, "gear_orient_fix.py"))
_of = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(_of); _of.install(E)
Surf, sweep, rrect, sel, tris = E.Surf, E.sweep, E.rrect, E.sel, E.tris
E.TMP = os.environ.get("GEAR_E1_TMP", "/tmp/gear_e1b_export")
E.TILE["t2_plate"] = 0.24                           # smaller rust blooms on the hand-sized plates
F_, U_ = Vector((0, -1, 0)), Vector((0, 0, 1))

# ------------------------------------------------------------------ shared kitbash parts
def dome(name, r=0.0040, h=0.0021, seg=8):
    """Low-poly domed rivet head (24 tris), apex along local -Y (E.orient convention)."""
    v = []
    for k in range(seg): a = 2 * math.pi * k / seg; v.append((r * math.cos(a), 0.0, r * math.sin(a)))
    for k in range(seg): a = 2 * math.pi * (k + 0.5) / seg; v.append((0.66 * r * math.cos(a), -0.72 * h, 0.66 * r * math.sin(a)))
    v.append((0.0, -h, 0.0)); f = []
    for k in range(seg):
        a, b = k, (k + 1) % seg; c, d = seg + k, seg + (k + 1) % seg
        f.append((a, b, c)); f.append((b, d, c)); f.append((c, d, 2 * seg))
    o = E.mesh_obj(name, v, f); E.set_mats(o, [mat("t2_steel")])
    sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth(); E.uv_world(o, 0.05); return o

def rivet_at(name, surf, p, r=0.0040, lift=0.0, n_dir=None):
    if n_dir is not None:
        loc, nor = surf.ray(p + n_dir * 0.2, -n_dir)
        if loc is None: loc, nor = surf.nearest(p)
    else: loc, nor = surf.nearest(p)
    o = dome(name, r); E.orient(o, loc + nor * (lift - 0.0004), nor); return o

def rr_perim(w, h, r, step):
    """Rounded-rectangle perimeter in (u, v), closed, ~even spacing."""
    pts = []; segs = []
    straight = [((-w / 2 + r, -h / 2), (w / 2 - r, -h / 2)), ((w / 2, -h / 2 + r), (w / 2, h / 2 - r)),
                ((w / 2 - r, h / 2), (-w / 2 + r, h / 2)), ((-w / 2, h / 2 - r), (-w / 2, -h / 2 + r))]
    corners = [((w / 2 - r, -h / 2 + r), -90), ((w / 2 - r, h / 2 - r), 0), ((-w / 2 + r, h / 2 - r), 90), ((-w / 2 + r, -h / 2 + r), 180)]
    for (a, b), (cc, a0) in zip(straight, corners):
        L = math.hypot(b[0] - a[0], b[1] - a[1]); n = max(1, int(L / step))
        for i in range(n): t = i / n; pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        n = max(2, int(r * math.pi / 2 / step))
        for i in range(n): ang = math.radians(a0 + 90 * i / n); pts.append((cc[0] + r * math.cos(ang), cc[1] + r * math.sin(ang)))
    return pts

class Plate:
    def __init__(s, name, c, right, up, w, h, r=0.012, thick=0.0034, rivets=((5, 1), (5, -1)), stitch=True, inset=0.010):
        s.name, s.c, s.w, s.h, s.r, s.thick, s.rivets, s.stitch, s.inset = name, c, w, h, r, thick, rivets, stitch, inset
        s.right = right.normalized(); s.up = (up - s.right * up.dot(s.right)).normalized(); s.n = s.right.cross(s.up)
    def local(s, p):
        d = p - s.c; return d.dot(s.right), d.dot(s.up)
    def covers(s, p, margin):
        if (p - s.c).dot(s.n) < -0.25: return 1e9          # other side of the torso
        u, v = s.local(p)
        du = max(abs(u) - (s.w / 2 + margin), 0.0); dv = max(abs(v) - (s.h / 2 + margin), 0.0)
        return math.hypot(du, dv)

def flatten_pockets(quilted, flat, plates, margin=0.012, feather=0.012):
    """Plate pockets: under each plate (+margin) the quilted canvas is pressed flat, feathering back out."""
    for vq, vf in zip(quilted.data.vertices, flat.data.vertices):
        d = min(pl.covers(vf.co, margin) for pl in plates)
        k = min(1.0, d / feather); k = k * k * (3 - 2 * k)
        vq.co = vf.co.lerp(vq.co, k)
    quilted.data.update()

def build_plate(pl, surf, off=0.0012):
    p = O.patch(pl.name, surf, pl.c, pl.right, pl.up, pl.w, pl.h, off, "t2_plate", thick=0.0, res=0.016, r=pl.r)
    s = p.modifiers.new("Solid", "SOLIDIFY"); s.thickness = pl.thick; s.offset = 1.0; s.use_even_offset = True; s.use_quality_normals = True
    E.apply_all(p); E.finish(p, None, bevel=0.0012, segs=1, smooth_angle=40)
    out = [p]; ps = Surf(p)
    for (n, row) in pl.rivets:
        for k in range(n):
            u = (k / max(n - 1, 1) - 0.5) * (pl.w - 2 * pl.inset) if n > 1 else 0.0
            q = pl.c + pl.right * u + pl.up * row * (pl.h / 2 - pl.inset)
            out.append(rivet_at(pl.name + "Rivet", ps, q, n_dir=pl.n))
    if pl.stitch:   # pocket stitching on the canvas, 6 mm outside the plate edge
        pts = []
        for (u, v) in rr_perim(pl.w + 0.012, pl.h + 0.012, pl.r + 0.006, 0.012):
            q = pl.c + pl.right * u + pl.up * v; loc, nor = surf.ray(q + pl.n * 0.25, -pl.n)
            if loc is None: loc, nor = surf.nearest(q)
            pts.append(loc + nor * 0.0006)
        if len(pts) > 8: out.append(O.tube(pl.name + "Stitch", pts + [pts[0]], 0.0008, "outfit_cord", seg=3))
    return out

def buckle_frame(name, w=0.030, h=0.024, t=0.0026):
    parts = [E.box((w, t, t), (0, 0, (h - t) / 2)), E.box((w, t, t), (0, 0, -(h - t) / 2)),
             E.box((t, t, h), ((w - t) / 2, 0, 0)), E.box((t, t, h), (-(w - t) / 2, 0, 0)), E.box((t * 0.8, t, h), (0, 0, 0))]
    for q in parts: E.finish(q, [mat("t2_steel")], bevel=0.0006, segs=1)
    return E.join(parts, name)

def strap_path(surf, x, a0, a1, n, lift, body=None):
    """Over-the-shoulder path at x (deg in the y-z plane around (x, -0.012, 1.19); -90 = front), smoothed.
    The T1 shell is cut open over the top of the shoulder (the bindings meet there), so where the shell
    ray misses, the path follows the BODY surface at the shell's interpolated stand-off instead."""
    O_ = Vector((x, -0.012, 1.19)); rows = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n); d = Vector((0, math.sin(a), math.cos(a)))
        sl, sn = surf.ray(O_ + d * 0.4, -d)
        bl, bn = body.ray(O_ + d * 0.4, -d) if body else (None, None)
        rows.append([d, sl, sn, bl, bn])
    known = [(i, (r[1] - O_).length - ((r[3] - O_).length if r[3] is not None else 0.0)) for i, r in enumerate(rows) if r[1] is not None and r[3] is not None]
    pts = []; nn = []
    for i, (d, sl, sn, bl, bn) in enumerate(rows):
        if sl is not None and (sl - O_).length > 0.07: pts.append(sl + sn * lift); nn.append(sn); continue
        if bl is None or not known: continue
        lo = [k for k in known if k[0] < i]; hi = [k for k in known if k[0] > i]
        if lo and hi:
            (i0, o0), (i1, o1) = lo[-1], hi[0]; off = o0 + (o1 - o0) * (i - i0) / (i1 - i0)
        else: off = (lo or hi)[-1 if lo else 0][1]
        pts.append(bl + d * (off + lift)); nn.append(bn)
    pts = E.smooth_pts(pts, 3)
    for _ in range(3): nn = [nn[0]] + [(nn[i - 1] + nn[i] * 2 + nn[i + 1]).normalized() for i in range(1, len(nn) - 1)] + [nn[-1]]
    return pts, nn

# ================================================================== T2 VEST: Scrapplate Vest
def scrapplate_vest():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    gname = {g.index: g.name for g in body.vertex_groups}
    dom = [gname[max(v.groups, key=lambda g: g.weight).group] if v.groups else "" for v in body.data.vertices]
    bsurf = Surf(body); shirt = E.outfit_shirt()
    canvas, leather, steel = mat("t2_canvas"), mat("t2_leather"), mat("t2_steel")
    dec = E.pbr("T2_Decals", "t2_decals", 0.6)
    flat = B.vest_shell(body, dom, bsurf, quilt=0.0, canvas="t2_canvas"); flat.name = "FlatShell"
    shell = B.vest_shell(body, dom, bsurf, quilt=0.75, canvas="t2_canvas")
    assert len(flat.data.vertices) == len(shell.data.vertices)
    def tilt(deg, back=False):
        a = math.radians(deg); r = Vector((math.cos(a), 0, math.sin(a))); u = Vector((-math.sin(a), 0, math.cos(a)))
        return (Vector((-r.x, 0, r.z)), u) if back else (r, u)
    plates = []
    for sg in (1, -1):                       # chest plates either side of the placket (cut from different scrap)
        r, u = tilt(-3 * sg + (1.0 if sg > 0 else 0.0))
        plates.append(Plate("ChestPlate", Vector((sg * 0.058, -0.3, 1.128)), r, u, 0.064, 0.098, r=0.011, rivets=((2, 1), (2, -1)), inset=0.009))
    r, u = tilt(1.5); plates.append(Plate("BellyLame", Vector((0.0, -0.3, 1.040)), r, u, 0.178, 0.056, r=0.010, rivets=((6, 1),), inset=0.009))
    r, u = tilt(-1.0); plates.append(Plate("BellyLame", Vector((0.004, -0.3, 0.986)), r, u, 0.170, 0.052, r=0.010, rivets=((6, 1),), inset=0.009))
    r, u = tilt(-1.0, True); plates.append(Plate("BackPlate", Vector((0.0, 0.3, 1.035)), r, u, 0.196, 0.104, r=0.013, rivets=((5, 1), (5, -1))))
    r, u = tilt(1.5, True); plates.append(Plate("BackPlate", Vector((0.0, 0.3, 1.158)), r, u, 0.150, 0.084, r=0.013, rivets=((4, 1), (4, -1))))
    flatten_pockets(shell, flat, plates)
    fsurf = Surf(flat); bpy.data.objects.remove(flat)
    ss = Surf(shell); parts = [shell]
    # T1 kit: binding on every edge (now oiled leather), placket with iron snaps.
    # T2 vest fix (same repair as the T1 vest): the sweep frames come from bind_frame() (corners rounded, normals oriented
    # against the torso and smoothed, so the ribbon cannot flip into shards) and each tape narrows where another loop's
    # edge is close (neck and arm-hole tapes overlap on the ~38 mm shoulder strap).
    tsurf_vest = B.torso_surf(body, dom); frames = []
    for loop in O.boundary_loops(shell):
        path = O.resample(O.smooth_path(loop, 4), 0.015); path, nn = B.bind_frame(path, ss, tsurf_vest); frames.append((path, nn))
    kd = KDTree(sum(len(pp) for pp, _ in frames)); lid = []
    for li, (path, _) in enumerate(frames):
        for p in path: kd.insert(p, len(lid)); lid.append(li)
    kd.balance()
    for i, (path, nn) in enumerate(frames):
        sc = []
        for p in path:
            d = min([dd for _, k, dd in kd.find_n(p, 12) if lid[k] != i] or [1.0])
            sc.append(max(0.40, min(1.0, (0.5 * d - 0.0015) / 0.0100)))
        for _ in range(3): sc = [(sc[j - 1] + 2 * sc[j] + sc[(j + 1) % len(sc)]) / 4 for j in range(len(sc))]
        prof = [(-0.0012, -0.0100), (0.0024, -0.0088), (0.0034, 0.0), (0.0024, 0.0088), (-0.0012, 0.0100)]
        b = B.sweep_var("Binding%d" % i, path, nn, prof, sc, closed=True); E.finish(b, [leather], smooth_angle=70); parts.append(b)
    path = []; nors = []
    for k in range(25):
        z = B.HEM + 0.004 + (B.zf(0.0) - B.HEM - 0.010) * k / 24
        loc, nor = ss.ray(Vector((0, -0.5, z)), Vector((0, 1, 0)))
        if loc is None: continue
        path.append(loc + nor * 0.0006); nors.append(nor)
    pl = sweep("Placket", path, nors, [(0, -0.017), (0.0036, -0.016), (0.0040, 0.0), (0.0036, 0.016), (0, 0.017)])
    E.finish(pl, [canvas], smooth_angle=50); parts.append(pl); psf = Surf(pl)
    for z in (1.090, 1.170):                # snaps between the chest plates (belly lames cover the lower ones)
        parts.append(O.cyl_on("Snap", psf, Vector((0, -0.3, z)), 0.0058, 0.0030, "t2_steel", verts=12, off=0.0002))
    # Steel plates in stitched pockets.
    for p_ in plates: parts += build_plate(p_, fsurf, off=0.0014)
    # Stencil on the upper back plate.
    up_back = [q for q in parts if q.name.startswith("BackPlate") and not q.name.startswith("BackPlateRivet") and not "Stitch" in q.name]
    top = max(up_back, key=lambda o: sum((o.matrix_world @ v.co).z for v in o.data.vertices) / len(o.data.vertices))
    sten = O.patch("PlateStencil", Surf(top), Vector((0, 0.3, 1.158)), Vector((-1, 0, 0)), U_, 0.105, 0.020, 0.0005, "t2_plate", thick=0.0, res=0.006, r=0.002)
    E.set_mats(sten, [dec]); E.decal_uv(sten, (0, 0, 1024, 192), Vector((-1, 0, 0)), U_); parts.append(sten)
    # Leather shoulder straps with riveted steel epaulettes and an iron buckle on the chest.
    for sg in (1, -1):
        x = sg * (B.NECK_X + B.ARM_X) / 2
        pts, nn = strap_path(ss, x, -66, 62, 26, 0.0016, bsurf)
        st = sweep("ShoulderStrap", pts, nn, rrect(0.0030, 0.021, 0.0010, 1)); E.finish(st, [leather], smooth_angle=60); parts.append(st)
        k = 4; bk = buckle_frame("ShoulderBuckle", 0.027, 0.021); E.orient(bk, pts[k] + nn[k] * 0.0034, nn[k], up=(pts[k + 1] - pts[k - 1]).normalized()); parts.append(bk)
        ep, en = strap_path(ss, x, -36, 30, 14, 0.0050, bsurf)
        e = sweep("Epaulette", ep, en, rrect(0.0032, 0.030, 0.0014, 2)); E.finish(e, [mat("t2_plate")], smooth_angle=50); parts.append(e)
        es = Surf(e)
        for i in (1, len(ep) - 2):
            t = (ep[i + 1] - ep[i - 1]).normalized(); side = t.cross(en[i]).normalized()
            for w in (-0.0075, 0.0075): parts.append(rivet_at("EpRivet", es, ep[i] + side * w + en[i] * 0.004, r=0.0036, n_dir=en[i]))
    # Side cinch straps (leather) with iron buckles at the front end (as T1: below the arm-hole scoop).
    for sg in (1, -1):
        pts, nn = B.around(ss, 0.984, -36, 58, 20, sg, 0.0013)
        pts = E.smooth_pts(pts, 2)
        st = sweep("Cinch", pts, nn, rrect(0.0028, 0.022, 0.0010, 1)); E.finish(st, [leather], smooth_angle=60); parts.append(st)
        bk = buckle_frame("CinchBuckle"); E.orient(bk, pts[1] + nn[1] * 0.0036, nn[1]); parts.append(bk)
    # Leather carry loop at the back neck (T1 shape).
    hp = []; hn = []
    for k, x in enumerate((-0.035, -0.028, 0.0, 0.028, 0.035)):
        z = (1.248, 1.268, 1.278, 1.268, 1.248)[k]
        loc, nor = ss.ray(Vector((x, 0.5, z)), Vector((0, -1, 0)))
        if loc is None: continue
        hp.append(loc + nor * (0.003 if k in (0, 4) else 0.011)); hn.append(Vector((0, 1, 0)))
    dh = sweep("CarryLoop", hp, hn, rrect(0.0032, 0.020, 0.0012, 2)); E.finish(dh, [leather], smooth_angle=60); parts.append(dh)
    tag = O.patch("CareTag", ss, Vector((0.118, -0.2, 0.975)), Vector((0.75, -0.66, 0)), U_, 0.044, 0.028, 0.0016, "t2_canvas", thick=0.0, res=0.006, r=0.002)
    E.set_mats(tag, [dec]); E.decal_uv(tag, (512, 192, 1024, 512), Vector((0.75, -0.66, 0)), U_); parts.append(tag)
    parts = [q for q in parts if q]
    print("PARTS", sorted(((tris(q), q.name) for q in parts), reverse=True)[:16])
    grp = {}
    for q in parts: k = q.name.split(".")[0]; grp[k] = grp.get(k, 0) + tris(q)
    print("GROUPS", sorted(((v, k) for k, v in grp.items()), reverse=True))
    vest = E.join(parts, "ScrapplateVest"); E.merge_duplicate_slots(vest)
    sel(vest); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vest.modifiers.new("Tri", "TRIANGULATE"); sel(vest); bpy.ops.object.modifier_apply(modifier="Tri")
    report = {"lod0_tris": tris(vest), "materials": [m.name for m in vest.data.materials]}
    report.update(B.SHELL_STATS)
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(vest, [body])
    report["shirt_clearance_m"], report["verts_inside_shirt"] = E.layer_clearance(vest, shirt, body)
    bpy.data.objects.remove(shirt)
    E.transfer_weights(vest, body, {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"})
    E.bind(vest, rig, None)
    lod = E.make_lod1(vest, E.LOD1_RATIO); lod.parent = rig
    report["lod1_tris"] = tris(lod); report["bones"] = sorted(g.name for g in vest.vertex_groups)
    if os.environ.get("GEAR_E1B_SAVE"): bpy.ops.wm.save_as_mainfile(filepath=os.path.join(E.TMP, "vest_t2.blend"))
    report.update(E.export("gear_body_armor_t2", [vest, lod], rig))
    return report

# ================================================================== T2 HELMET: Riveted Helm
def riveted_helm():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    hair = [bpy.data.objects["hair_short02_v1"]]
    head = E.proxy_from([body], "HeadProxy", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.12)
    hb = E.proxy_from([body] + hair, "HeadHair", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.13)
    canvas, leather, steel, plate = mat("t2_canvas"), mat("t2_leather"), mat("t2_steel"), mat("t2_plate")
    strap_m = E.pbr("T2_Strap", "t2_leather", 0.9); dec = E.pbr("T2_Decals", "t2_decals", 0.6)
    # ---- T1 Shell Cap base, unchanged fit (same centre, exponent, rim line, 8 mm over head + hair)
    C = Vector((0.0, -0.048, 1.452)); EX = 2.3
    def sgnpow(v, p): return math.copysign(abs(v) ** p, v)
    def rim_z(theta):
        a = abs(math.degrees(theta))
        keys = [(0, 1.506), (30, 1.504), (55, 1.495), (72, 1.483), (100, 1.477), (130, 1.459), (155, 1.441), (180, 1.433)]
        for (a0, z0), (a1, z1) in zip(keys, keys[1:]):
            if a <= a1:
                t = (a - a0) / (a1 - a0); t = t * t * (3 - 2 * t); return z0 + (z1 - z0) * t
        return keys[-1][1]
    R = Vector((0.095, 0.106, 0.104))
    hpts = [v for v in Surf(hb).v if v.z > 1.40]
    def f(p, R):
        d = p - C; return abs(d.x / R.x) ** EX + abs(d.y / R.y) ** EX + abs(d.z / R.z) ** EX
    for _ in range(40):
        worst = max(f(p + (p - C).normalized() * 0.008, R) for p in hpts if p.z > rim_z(math.atan2(p.x, -p.y)) - 0.01)
        if worst <= 1.0: break
        R = R * (worst ** (1 / EX)) ** 0.5
    NS, NR = 48, 12
    def surf_pt(theta, phi, grow=0.0):
        n = Vector((math.sin(phi) * math.sin(theta), -math.sin(phi) * math.cos(theta), math.cos(phi)))
        Rg = R + Vector((grow, grow, grow))
        return C + Vector((Rg.x * sgnpow(n.x, 2 / EX), Rg.y * sgnpow(n.y, 2 / EX), Rg.z * sgnpow(n.z, 2 / EX)))
    def phi_rim(theta):
        zc = (rim_z(theta) - C.z) / R.z; return math.acos(max(-1, min(1, sgnpow(zc, EX / 2))))
    verts = [tuple(C + Vector((0, 0, R.z)))]; faces = []
    for r in range(1, NR + 1):
        for s in range(NS):
            th = -math.pi + 2 * math.pi * s / NS; verts.append(tuple(surf_pt(th, phi_rim(th) * r / NR)))
    for s in range(NS): faces.append((0, 1 + s, 1 + (s + 1) % NS))
    for r in range(NR - 1):
        for s in range(NS):
            a = 1 + r * NS + s; b = 1 + r * NS + (s + 1) % NS; faces.append((a, a + NS, b + NS, b))
    shell = E.mesh_obj("CapShell", verts, faces)
    sel(shell); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(shell, [canvas, leather, canvas])          # liner side = leather sweatband colour
    so = shell.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0045; so.offset = -1.0; so.use_even_offset = True
    so.use_rim = True; so.material_offset = 1; so.material_offset_rim = 2
    E.apply_all(shell); E.finish(shell, None, bevel=0.0010, segs=2, smooth_angle=50)
    ss = Surf(shell); parts = [shell]
    def on_shell(theta, z, off):
        d = Vector((math.sin(theta), -math.cos(theta), 0))
        loc, nor = ss.ray(Vector((C.x, C.y, z)) + d * 0.4, -d)
        return loc + nor * off, nor
    def band_path(th, k0, k1, n, off):
        path = []; nn = []
        for k in range(n + 1):
            phi = phi_rim(th) * (k0 + (k1 - k0) * k / n); p = surf_pt(th, phi); loc, nor = ss.nearest(p)
            path.append(loc + nor * off); nn.append(nor)
        return path, nn
    # ---- steel crown cross: front-to-back comb strap (raised centre rib) + side-to-side strap, riveted
    comb_prof = [(0.0, -0.011), (0.0026, -0.010), (0.0034, -0.004), (0.0080, -0.0016), (0.0086, 0.0), (0.0080, 0.0016), (0.0034, 0.004), (0.0026, 0.010), (0.0, 0.011)]
    for th in (0.0, math.pi):                                # front half + back half meet at the crown
        path, nn = band_path(th, 0.0, 0.80, 12, 0.0004)
        sm = sweep("Comb", path, nn, comb_prof); E.finish(sm, [plate], smooth_angle=55); parts.append(sm)
        st = Surf(sm)
        for k in (3, 6, 9):
            side = (path[k + 1] - path[k - 1]).normalized().cross(nn[k]).normalized()
            for w in (-0.0072, 0.0072): parts.append(rivet_at("CombRivet", st, path[k] + side * w + nn[k] * 0.004, r=0.0028, n_dir=nn[k]))
    for th in (math.pi / 2, -math.pi / 2):
        path, nn = band_path(th, 0.06, 0.84, 11, 0.0004)
        sm = sweep("CrossStrap", path, nn, rrect(0.0024, 0.018, 0.0008, 1)); E.finish(sm, [plate], smooth_angle=55); parts.append(sm)
        st = Surf(sm)
        for k in (3, 6, 9): parts.append(rivet_at("CrossRivet", st, path[k] + nn[k] * 0.004, r=0.0030, n_dir=nn[k]))
    loc, nor = ss.ray(Vector((C.x, C.y, 1.8)), Vector((0, 0, -1)))
    boss = E.cyl(0.015, 0.0040, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=16, name="CrownBoss"); E.finish(boss, [steel], bevel=0.0012, segs=2)
    E.orient(boss, loc + nor * 0.0058, nor, up=Vector((0, 1, 0))); parts.append(boss)
    # ---- riveted steel brow band just above the rim (rim line itself stays canvas-bound like T1)
    NB = 64; band = []; bn = []
    for s in range(NB):
        th = -math.pi + 2 * math.pi * s / NB
        q = surf_pt(th, phi_rim(th) * 0.92); loc, nor = ss.nearest(q); band.append(loc + nor * 0.0004); bn.append(nor)
    bd = sweep("BrowBand", band, bn, rrect(0.0026, 0.022, 0.0009, 1), closed=True, cap=False); E.finish(bd, [plate], smooth_angle=60); parts.append(bd)
    bsf = Surf(bd)
    for s in range(0, NB, 4):
        th = -math.pi + 2 * math.pi * s / NB
        if abs(math.degrees(th)) < 40: continue              # peak covers the front
        parts.append(rivet_at("BandRivet", bsf, band[s] + bn[s] * 0.004, r=0.0032, n_dir=bn[s]))
    # ---- rim binding (leather now), T1 profile
    rim = []; rn = []
    for s in range(NS * 2):
        th = -math.pi + 2 * math.pi * s / (NS * 2); p = surf_pt(th, phi_rim(th))
        h = Vector((p.x - C.x, p.y - C.y, 0)).normalized(); rim.append(p - Vector((0, 0, 0.0008))); rn.append(h)
    prof = [(0.0040 * math.cos(2 * math.pi * k / 8) - 0.0018, 0.0048 * math.sin(2 * math.pi * k / 8)) for k in range(8)]
    rb = sweep("RimBinding", rim, rn, prof, closed=True, cap=False); E.finish(rb, [leather], smooth_angle=70); parts.append(rb)
    # ---- steel peak (T1 peak shape, a touch longer) with a rolled front edge and two rivets
    NA, NL = 20, 6; PK = 44.0; LEN = 0.050
    def peak_pt(i, j):
        th = math.radians(-PK + 2 * PK * i / NA); p = surf_pt(th, phi_rim(th))
        h = Vector((p.x - C.x, p.y - C.y, 0)).normalized()
        L = LEN * math.cos(math.radians(90 * (abs(math.degrees(th)) / PK))) ** 0.55
        r = L * j / NL
        return p + h * (r + 0.003) - Vector((0, 0, 0.14 * r + 0.18 * r * r / max(LEN, 1e-6))) - Vector((0, 0, 0.0010))
    pv = []; pf = []
    for i in range(NA + 1):
        for j in range(NL + 1): pv.append(peak_pt(i, j))
    for i in range(NA):
        for j in range(NL):
            a = i * (NL + 1) + j; pf.append((a, a + NL + 1, a + NL + 2, a + 1))
    pk = E.mesh_obj("Peak", pv, pf)
    bm = bmesh.new(); bm.from_mesh(pk.data); bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0006)
    bmesh.ops.dissolve_degenerate(bm, dist=0.0006, edges=bm.edges[:]); bm.to_mesh(pk.data); bm.free()
    sel(pk); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    if sum(p.normal.z for p in pk.data.polygons) < 0:
        sel(pk); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(pk, [plate])
    so = pk.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0026; so.offset = -1.0; E.apply_all(pk)
    E.finish(pk, None, bevel=0.0009, segs=2, smooth_angle=40); parts.append(pk)
    edge = [peak_pt(i, NL) - Vector((0, 0, 0.0013)) for i in range(1, NA)]
    en = [Vector((0, 0, 1)) for _ in edge]
    roll = sweep("PeakRoll", edge, en, [(0.0026 * math.cos(2 * math.pi * k / 6), 0.0026 * math.sin(2 * math.pi * k / 6)) for k in range(6)])
    E.finish(roll, [steel], smooth_angle=70); parts.append(roll)
    psf = Surf(pk)
    for sg in (-1, 1):
        q = peak_pt(NA // 2 + sg * 7, 1) + Vector((0, 0, 0.004)); parts.append(rivet_at("PeakRivet", psf, q, r=0.0030, n_dir=Vector((0, 0, 1))))
    # ---- flared, riveted neck guard (steel) at the back, hung from the brow band
    NG, NGL = 16, 4; GA = 56.0
    def guard_pt(i, j):
        th = math.pi + math.radians(-GA + 2 * GA * i / NG); p = surf_pt(th, phi_rim(th) * 0.95)
        h = Vector((p.x - C.x, p.y - C.y, 0)).normalized(); t = j / NGL
        drop = 0.040 * math.cos(math.radians(90 * abs(-GA + 2 * GA * i / NG) / GA)) ** 0.6 * t
        return p + h * (0.005 + 0.009 * t * t + 0.004 * t) - Vector((0, 0, drop))
    gv = []; gf = []
    for i in range(NG + 1):
        for j in range(NGL + 1): gv.append(guard_pt(i, j))
    for i in range(NG):
        for j in range(NGL):
            a = i * (NGL + 1) + j; gf.append((a, a + NGL + 1, a + NGL + 2, a + 1))
    gd = E.mesh_obj("NeckGuard", gv, gf)
    bm = bmesh.new(); bm.from_mesh(gd.data); bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0006)
    bmesh.ops.dissolve_degenerate(bm, dist=0.0006, edges=bm.edges[:]); bm.to_mesh(gd.data); bm.free()
    sel(gd); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    mid = gd.data.polygons[len(gd.data.polygons) // 2]
    if mid.normal.dot((mid.center - Vector((C.x, C.y, mid.center.z))).normalized()) < 0:
        sel(gd); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(gd, [plate])
    so = gd.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0026; so.offset = -1.0; E.apply_all(gd)
    E.finish(gd, None, bevel=0.0009, segs=2, smooth_angle=40); parts.append(gd)
    gs = Surf(gd)
    for i in (2, 5, 8, 11, 14):
        q = guard_pt(i, 0.6); d = Vector((q.x - C.x, q.y - C.y, 0)).normalized()
        parts.append(rivet_at("GuardRivet", gs, q, r=0.0030, n_dir=d))
    # ---- iron vent grommets (T1 positions)
    for sgn in (-1, 1):
        for deg, dz in ((72, 0.034), (108, 0.030)):
            th = sgn * math.radians(deg); p, n = on_shell(th, rim_z(th) + dz, 0.0)
            bpy.ops.mesh.primitive_torus_add(major_radius=0.0052, minor_radius=0.0017, major_segments=12, minor_segments=5, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
            gr = bpy.context.active_object; gr.name = "Grommet"; E.finish(gr, [steel]); E.orient(gr, p + n * 0.0008, n); parts.append(gr)
    # ---- stamped maker plate on the neck guard
    lab = O.patch("MakerPlate", gs, Vector((0, C.y + 0.25, rim_z(math.pi) - 0.004)), Vector((-1, 0, 0)), U_, 0.034, 0.021, 0.0006, "t2_plate", thick=0.0, res=0.005, r=0.003)
    E.set_mats(lab, [dec]); E.decal_uv(lab, (0, 192, 512, 512), Vector((-1, 0, 0)), U_); parts.append(lab)
    # ---- leather chin strap over the OUTERMOST head/hair surface (T1 path + checks)
    import numpy as np
    sh_head = Surf(hb); HC = Vector((0.0, -0.035, 1.425))
    strap_pts, strap_edges = [], []
    hv = np.array([tuple(hb.matrix_world @ v.co) for v in hb.data.vertices]) - np.array(tuple(HC))
    hr = np.linalg.norm(hv, axis=1); hd = hv / hr[:, None]; ccos = math.cos(math.radians(3.0))
    def cone_r(q):
        d = np.array(tuple((q - HC).normalized())); m = hd @ d > ccos
        return float(hr[m].max()) if m.any() else 0.0
    def outer(p, off):
        d = (p - HC).normalized(); loc, nor = sh_head.ray(HC + d * 0.4, -d)
        if loc is None: loc, nor = sh_head.nearest(p)
        n = nor if nor.dot(d) > 0 else -nor
        return loc + d * off, n.lerp(d, 0.5).normalized()
    def skin_path(raw, off, n=6, half_w=0.007):
        path = []; nors = []
        for i in range(len(raw) - 1):
            for s in range(n):
                q, m = outer(raw[i].lerp(raw[i + 1], s / n), off); path.append(q); nors.append(m)
        q, m = outer(raw[-1], off); path.append(q); nors.append(m)
        sm = E.smooth_pts(path); out = []
        for p0 in sm:
            q, m = outer(p0, off); out.append(q if (q - HC).length > (p0 - HC).length else p0)
        for i in range(len(out)):
            t = (out[min(i + 1, len(out) - 1)] - out[max(i - 1, 0)]).normalized(); side = t.cross(nors[i]).normalized()
            dr = (out[i] - HC).normalized(); lift = 0.0
            for e in (-half_w, 0.0, half_w):
                q = out[i] + side * e; h, _ = outer(q, 0.0)
                lift = max(lift, (h - HC).length + 0.0015 - (q - HC).length, cone_r(q) + 0.0012 - (q - HC).length)
            if lift > 0.0: out[i] = out[i] + dr * lift
            strap_edges.extend([out[i] - side * half_w, out[i] + side * half_w])
        strap_pts.extend(out); return out, nors
    sprof = [(0, -0.007), (0.0016, -0.007), (0.0016, 0.007), (0, 0.007)]   # T1 strap section (the WIP 16 mm x 2.2 mm one dug 5.5 mm into the hair)
    for sgn in (-1, 1):
        th = sgn * math.radians(96); a = surf_pt(th, phi_rim(th)) - Vector((0, 0, 0.003))
        j = Vector((sgn * 0.071, -0.094, 1.386))
        raw = [a, a.lerp(j, 0.5) + Vector((sgn * 0.008, 0, 0)), j, Vector((sgn * 0.044, -0.134, 1.352)), Vector((0.0, -0.149, 1.345))]
        path, nors = skin_path(raw, 0.004)
        s = sweep("ChinStrap", path, nors, sprof); s.data.materials.append(strap_m); E.finish(s, None, smooth_angle=60); parts.append(s)
        p0, n0 = path[0], nors[0]
        rv = E.cyl(0.0042, 0.0024, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=12, name="StrapRivet"); E.finish(rv, [steel], bevel=0.0006, segs=1)
        E.orient(rv, p0 + n0 * 0.0030, n0); parts.append(rv)
        if sgn > 0:
            k = len(path) // 2 + 2; pb, nb = path[k], nors[k]; tb = (path[k + 1] - path[k - 1]).normalized()
            g = buckle_frame("ChinBuckle", 0.022, 0.020, 0.0022); E.orient(g, pb + nb * 0.0034, nb, up=tb); parts.append(g)
    parts = [q for q in parts if q]
    print("PARTS", sorted(((tris(q), q.name) for q in parts), reverse=True)[:14])
    if os.environ.get("GEAR_E1B_DEBUG"):
        for q in parts:
            c, n = E.clearance(q, [hb])
            if n: print("PART_INSIDE", q.name, c, n)
    helm = E.join(parts, "RivetedHelm"); E.merge_duplicate_slots(helm)
    sel(helm); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    helm.modifiers.new("Tri", "TRIANGULATE"); sel(helm); bpy.ops.object.modifier_apply(modifier="Tri")
    report = {"lod0_tris": tris(helm), "materials": [m.name for m in helm.data.materials], "radii_m": [round(x, 4) for x in R]}
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(helm, [hb])
    buried = 0
    for p, tol in [(q, 0.002) for q in strap_pts] + [(q, 0.0005) for q in strap_edges]:
        d = (p - HC).normalized(); loc, nor = sh_head.ray(HC + d * 0.4, -d)
        if loc is not None and (loc - HC).length > (p - HC).length - tol: buried += 1
    report["strap_points"] = len(strap_pts) + len(strap_edges); report["strap_points_in_hair"] = buried
    for o in (head, hb): bpy.data.objects.remove(o)
    E.rigid_weights(helm, "head"); E.bind(helm, rig, None)
    lod = E.make_lod1(helm, E.LOD1_RATIO); lod.parent = rig
    report["lod1_tris"] = tris(lod); report["bones"] = ["head"]
    report.update(E.export("gear_helmet_t2", [helm, lod], rig))
    return report

if __name__ == "__main__":
    which = os.environ.get("GEAR_E1_ONLY", "")
    report = {}
    if which in ("", "vest"): report["gear_body_armor_t2"] = scrapplate_vest()
    if which in ("", "helmet"): report["gear_helmet_t2"] = riveted_helm()
    for k in report: report[k]["tool"] = "tools/blender_midstyle/build_gear_e1b.py (gear art E1-B, kitbash of build_gear_e1.py T1 bases)"
    print("GEAR_E1", json.dumps(report))
    rp = os.path.join(E.OUT, "BUILD-REPORT.json")
    old = json.load(open(rp)) if os.path.exists(rp) else {}
    old.update(report); json.dump(old, open(rp, "w"), indent=1)
