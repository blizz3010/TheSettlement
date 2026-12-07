# Gear art wave E2 (gear_tiers_plan.md 7b), tier 2 "scrapyard" (olive enamel + salvaged steel + leather):
#   gear_face_cover_t2   "Filter Mask"  (FilterMask)  olive duck half-hood mask, leather-bound edges, riveted steel nose
#                                                     clip, TWIN plate-steel FILTER CARTRIDGES low on the jaw (clear of
#                                                     the Polycarb Shield), leather nape strap with a steel buckle
#   gear_headset_t2      "Relay Cans"   (RelayCans)   olive-enamel cans with leather cushions, riveted steel rims, steel
#                                                     neckband, leather neck pad, RELAY BOX with a whip antenna on the
#                                                     band; cups sized/placed by search to clear the shield + helmet
#   gear_tactical_rig_t2 "Pouch Rig"    (PouchRig)    olive canvas belly band, leather H-harness with leather pads,
#                                                     steel D-rings / ladder locks / side buckles, riveted plate on the
#                                                     back yoke, 3 POUCHES (= rig cells T2: 3), leather lids + steel snaps
#   gear_backpack_t2     "Field Pack"   (FieldPack)   bigger olive canvas pack: lid flap with a leather-trimmed lid
#                                                     pocket ("SCRAP · T2" stencil), leather closure straps + steel
#                                                     buckles, 3 front + 2 side + 1 lid POCKETS (= pack cells T2: 6),
#                                                     riveted steel corner plates, leather shoulder straps, grab loop
# Reuses the T2 olive set from the gear_t2 handoff (t2_plate / t2_canvas / t2_leather / t2_steel / t2_decals); nothing new.
# Fitted to the Appearance-Proof body + hair_short02_v1 + default outfit and to the T2 kit: RivetedHelm (gear_t2),
# ScrapplateVest (gear_t2), PolycarbShield (gear_visors), and to the E2 pieces built before (face -> headset -> rig -> pack).
# Library: build_gear_e2.py (the T1 E2 script) for all helpers; it is imported, not modified.
#   blender -b --factory-startup -P tools/blender_midstyle/build_gear_e2_t2.py   (GEAR_E2_ONLY=face_cover,headset,...)
import bpy, bmesh, math, os, json, sys, importlib.util
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
_spec = importlib.util.spec_from_file_location("gear_e2_lib", os.path.join(HERE, "build_gear_e2.py"))
M = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(M)
E, O, G1 = M.E, M.O, M.G1
U, Surf, sweep, rrect, sel, tris, tube, rbox = M.U, M.Surf, M.sweep, M.rrect, M.sel, M.tris, M.tube, M.rbox
place_on, push_clear, outer_hit, world_pts = M.place_on, M.push_clear, M.outer_hit, M.world_pts
smooth_open, smooth_closed, grid_mesh, recalc_out = M.smooth_open, M.smooth_closed, M.grid_mesh, M.recalc_out
E.TMP = os.environ.get("GEAR_E2_TMP", "/tmp/gear_e2_export")
GEAR = M.GEAR
SP = dict(names={"face_cover": "FilterMask", "headset": "RelayCans", "tactical_rig": "PouchRig", "backpack": "FieldPack"},
          helmet="RivetedHelm", vest="ScrapplateVest", visor="PolycarbShield", rig_cells=3, pack_cells=6)
M.TIERS["t2"] = SP
TIER = "t2"

# Winding fix (self-review E2 T2): the shared E.orient builds its basis as (up x f, f, f x (up x f)), which has
# determinant -1, i.e. a MIRROR; transform_apply keeps the loop order, so every part placed with it (pockets, buckles,
# rivets, cartridges...) came out inside-out (normals inward -> back-face culled in Godot). Here the basis is
# right-handed (x = f x u): same placement for the x-symmetric parts, outward normals. The library file is untouched.
def _orient_rh(obj, point, normal, up=Vector((0, 0, 1))):
    f = -normal.normalized(); x0 = up.cross(f)
    if x0.length < 1e-4: x0 = Vector((1, 0, 0))
    u = f.cross(x0.normalized()).normalized(); x = f.cross(u).normalized()
    obj.matrix_world = Matrix.Translation(point) @ Matrix((x, f, u)).transposed().to_4x4()
    sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
E.orient = _orient_rh

def mats_t2():
    plate, canvas, leather, steel = G1.mat("t2_plate"), G1.mat("t2_canvas"), G1.mat("t2_leather"), G1.mat("t2_steel")
    dec = E.pbr("T2_Decals", "t2_decals", 0.6)
    return plate, canvas, leather, steel, dec

def rivet(steel, r=0.0024, h=0.0016, name="Rivet", n=6):
    """Dome rivet head built directly (no primitive op / smart-project, which was not deterministic on such tiny
    parts): open dome around local -Y (outward), flat back at y = 0, planar UVs, smooth shaded."""
    verts = []; faces = []
    for k, (rr, yy) in enumerate(((1.0, 0.0), (0.72, -0.70))):
        for q in range(n):
            a_ = 2 * math.pi * q / n
            verts.append((r * rr * math.cos(a_), h * yy, r * rr * math.sin(a_)))
    verts.append((0.0, -h, 0.0)); ap = len(verts) - 1
    for q in range(n):
        q1 = (q + 1) % n
        faces.append((q, n + q, n + q1, q1))
        faces.append((n + q, ap, n + q1))
    o = E.mesh_obj(name, verts, faces)
    if o.data.polygons[1].normal.y > 0:                      # apex face must face local -Y (outward)
        bpy.data.objects.remove(o); o = E.mesh_obj(name, verts, [tuple(reversed(f)) for f in faces])
    E.set_mats(o, [steel])
    for p_ in o.data.polygons: p_.use_smooth = True
    uvl = o.data.uv_layers.new(name="UVMap"); t = E.TILE["t2_steel"]
    for lp in o.data.loops:
        v = o.data.vertices[lp.vertex_index].co; uvl.data[lp.index].uv = (v.x / t + 0.5, v.z / t + 0.5)
    return o

def rivets_on(parts, steel, pts_nrms, r=0.0024):
    for p, n in pts_nrms:
        rv = rivet(steel, r); place_on(rv, p, n); parts.append(rv)

def mindist(objs, u):
    md = 9.0
    for o in objs:
        for v in o.data.vertices: md = min(md, u.dist(o.matrix_world @ v.co))
    return md

def finalize(parts, mesh_name):
    if os.environ.get("GEAR_E2_HASH"):
        import hashlib
        for o in parts:
            me = o.data; h = hashlib.md5()
            co = [0.0] * (len(me.vertices) * 3); me.vertices.foreach_get("co", co); h.update(np.round(np.array(co), 7).tobytes())
            hc = h.hexdigest()[:8]; h2 = hashlib.md5()
            for uvl in me.uv_layers:
                uv = [0.0] * (len(uvl.data) * 2); uvl.data.foreach_get("uv", uv); h2.update(np.round(np.array(uv), 6).tobytes())
            nn = [0.0] * (len(me.loops) * 3); me.loops.foreach_get("normal", nn) if hasattr(me.loops[0], "normal") else None
            h3 = hashlib.md5(np.round(np.array(nn), 5).tobytes()).hexdigest()[:8]
            sh = [p_.use_smooth for p_ in me.polygons]
            print("PARTHASH", o.name, hc, h2.hexdigest()[:8], h3, sum(sh), [m.name for m in me.materials])
    obj = E.join(parts, mesh_name); E.merge_duplicate_slots(obj)
    sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = obj.modifiers.new("Tri", "TRIANGULATE"); sel(obj); bpy.ops.object.modifier_apply(modifier="Tri")
    return obj

# ================================================================== FACE COVER (T2: Filter Mask)
AYF = M.AYF
def face_cover(tier=TIER):
    mesh_name = SP["names"]["face_cover"]
    rig, body, hair, eyes = M.scene_base(tier)
    refs = M.load_refs(os.path.join(E.OUT, "gear_helmet_%s.gltf" % tier), {SP["helmet"]})
    refs.update(M.load_refs(os.path.join(E.OUT, "gear_visor_%s.gltf" % tier), {SP["visor"]}))
    refs.update(M.load_refs(os.path.join(E.OUT, "gear_body_armor_%s.gltf" % tier), {SP["vest"]}))
    shirt = E.outfit_shirt()
    plate, canvas, leather, steel, dec = mats_t2()
    dom = M.body_dom(body); BV, _ = world_pts(body)
    face_pts = [p for p, d in zip(BV, dom) if d in ("head", "neck_01") and p.z > 1.26]
    HV, _ = world_pts(hair); helm = refs[SP["helmet"]]; HMV, _ = world_pts(helm)
    SV, _ = world_pts(shirt); VV, _ = world_pts(refs[SP["vest"]]); SHV, _ = world_pts(refs[SP["visor"]])
    srcs = [(face_pts, 0.0040), (HV, 0.0030), ([p for p in HMV if p.z < 1.47], 0.0035),
            ([p for p in SV if p.z > 1.27], 0.0040), ([p for p in VV if p.z > 1.27], 0.0040)]
    NT, NZ = 40, 10
    TH = np.linspace(-math.pi, math.pi, NT, endpoint=False) + math.pi / NT
    a = np.degrees(np.abs(TH))
    def smooth01(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)
    # Mask: a little higher over the nose bridge than the T1 wrap, a firmer (less draped) chin.
    zt = np.where(a <= 90, 1.428 - (1.428 - 1.396) * smooth01(a / 90), 1.396 + 0.004 * smooth01((a - 90) / 90))
    zb = np.where(a <= 90, 1.306 + (1.368 - 1.306) * (a / 90) ** 1.35, 1.368 + 0.002 * smooth01((a - 90) / 90))
    V = np.linspace(0, 1, NZ + 1)
    Z = zb[:, None] + V[None, :] * (zt - zb)[:, None]
    def polar(pts):
        P = np.array([tuple(p) for p in pts])
        return np.arctan2(P[:, 0], -(P[:, 1] - AYF)), np.hypot(P[:, 0], P[:, 1] - AYF), P[:, 2]
    REQ = np.zeros_like(Z)
    for pts, clr in srcs:
        if not pts: continue
        t, r, z = polar(pts)
        for i in range(NT):
            dt = np.angle(np.exp(1j * (t - TH[i]))); m = np.abs(dt) * r < 0.010
            if not m.any(): continue
            rr, zz = r[m], z[m]
            for j in range(NZ + 1):
                mm = np.abs(zz - Z[i, j]) < 0.009
                if mm.any(): REQ[i, j] = max(REQ[i, j], rr[mm].max() + clr)
    # Outer limit: the Polycarb Shield (inner side) minus 4 mm minus the mask thickness.
    LIM = np.full_like(Z, 9.0); ts, rs, zs = polar(SHV)
    for i in range(NT):
        dt = np.angle(np.exp(1j * (ts - TH[i]))); m = np.abs(dt) * rs < 0.008
        if not m.any(): continue
        for j in range(NZ + 1):
            mm = m & (np.abs(zs - Z[i, j]) < 0.008)
            if mm.any(): LIM[i, j] = rs[mm].min() - 0.0040 - 0.0026
    R = REQ.copy()
    for i in range(NT):
        for j in range(NZ - 1, -1, -1):
            R[i, j] = max(R[i, j], R[i, j + 1] - 0.40 * (Z[i, j + 1] - Z[i, j]))
    for j in range(NZ + 1):
        ring = [(R[i, j] * math.sin(TH[i]), AYF - R[i, j] * math.cos(TH[i])) for i in range(NT) if R[i, j] > 0]
        poly = M.hull2d([(round(x, 6), round(y, 6)) for x, y in ring])
        for i in range(NT):
            d = (math.sin(TH[i]), -math.cos(TH[i])); t = M.ray_poly((0.0, AYF), d, poly)
            if t is not None: R[i, j] = max(R[i, j], t)
    for i in range(NT): R[i] = smooth_open(R[i], 3)
    for j in range(NZ + 1): R[:, j] = smooth_closed(R[:, j], 2)
    over = np.maximum(R - LIM, 0); R = np.minimum(R, np.maximum(LIM, REQ))    # never under REQ (reported if clamped)
    clamp_info = {"shield_limited_cells": int((over > 0).sum()), "max_pull_in_m": round(float(over.max()), 4),
                  "req_over_limit_cells": int((REQ > LIM).sum())}
    # Stitched panel seams (slight ridges) at +-35 deg instead of the wrap's folds.
    seam = 0.0010 * np.exp(-((a - 35) / 4.0) ** 2)[:, None] * np.ones_like(V)[None, :]
    R = R + seam
    P3 = np.zeros((NT, NZ + 1, 3))
    for i in range(NT):
        for j in range(NZ + 1):
            P3[i, j] = (R[i, j] * math.sin(TH[i]), AYF - R[i, j] * math.cos(TH[i]), Z[i, j])
    circ = 2 * math.pi * 0.095; tile = E.TILE["t2_canvas"]
    mk = grid_mesh("Mask", P3, closed_u=True, uv=lambda i, j: (i / NT * circ / tile, (Z[i % NT, j] - 1.25) / tile))
    E.set_mats(mk, [canvas]); recalc_out(mk)
    pc = mk.data.polygons[len(mk.data.polygons) // 2]
    if pc.normal.dot((pc.center - Vector((0, AYF, pc.center.z))).normalized()) < 0:
        sel(mk); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode="OBJECT")
    so = mk.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0026; so.offset = 1.0; so.use_even_offset = True; so.use_rim = True
    E.apply_all(mk); E.finish(mk, None, uv=False, smooth_angle=60)
    parts = [mk]; ms = Surf(mk)
    def outward(p): return (p - Vector((0, AYF, p.z))).normalized()
    # Leather edge binding top + bottom.
    for nm, j in (("BindTop", NZ), ("BindBot", 0)):
        path = [Vector(tuple(P3[i, j])) for i in range(NT)]
        path = [p + outward(p) * 0.0014 for p in path]
        parts.append(tube(nm, path, 0.0021, leather, seg=4, closed=True))
    # Riveted steel nose clip over the bridge (front +-28 deg, just under the top binding).
    ncl = []; nn = []
    for i in range(NT):
        if a[i] <= 28:
            p = Vector(tuple(P3[i, NZ - 1])); p = p + outward(p) * 0.0027; ncl.append((TH[i], p))
    ncl.sort(key=lambda q: q[0]); npth = [q[1] for q in ncl]; nnr = [outward(p) for p in npth]
    nc = sweep("NoseClip", npth, nnr, rrect(0.0012, 0.0075, 0.0005, 1)); E.finish(nc, [steel], smooth_angle=50); parts.append(nc)
    rivets_on(parts, steel, [(npth[0] + nnr[0] * 0.0012, nnr[0]), (npth[-1] + nnr[-1] * 0.0012, nnr[-1])], r=0.0020)
    # Leather nape strap across the back + steel buckle (replaces the T1 knot).
    jm = NZ // 2; back = [(TH[i], i) for i in range(NT) if a[i] >= 120]
    back.sort(key=lambda q: (q[0] % (2 * math.pi)))
    bpth = []; bnr = []
    for th, i in back:
        p = Vector(tuple(P3[i, jm])); p = p + outward(p) * 0.0027; bpth.append(p); bnr.append(outward(p))
    ns = sweep("NapeStrap", bpth, bnr, rrect(0.0022, 0.016, 0.0008, 1)); E.finish(ns, [leather], smooth_angle=50); parts.append(ns)
    ib = int(np.argmin(np.abs(np.abs(TH) - math.pi))); pb = Vector(tuple(P3[ib, jm])); nb = outward(pb)
    bk = M.ladder_buckle("NapeBuckle", steel, w=0.022, h=0.020); place_on(bk, pb + nb * 0.0055, nb); parts.append(bk)
    # Side rivets where the strap meets the mask (4) .
    for th0 in (-120, 120):
        i = int(np.argmin(np.abs(np.degrees(TH) - th0))); p = Vector(tuple(P3[i, jm])); n = outward(p)
        rivets_on(parts, steel, [(p + n * 0.0050 + Vector((0, 0, 0.004)), n), (p + n * 0.0050 - Vector((0, 0, 0.004)), n)], r=0.0018)
    # Twin filter cartridges: placed by search on the jaw sides, axis tilted down; clear of shield/helmet/vest/shirt.
    obst = U([refs[SP["visor"]], helm, refs[SP["vest"]], shirt])
    def make_cart(nm):
        can = E.cyl(0.0155, 0.016, (0, -0.008, 0), rot=(math.pi / 2, 0, 0), verts=14, name=nm)
        E.finish(can, [plate], bevel=0.0016, segs=1, smooth_angle=40)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.0158, minor_radius=0.0026, major_segments=14, minor_segments=4, location=(0, -0.0015, 0), rotation=(math.pi / 2, 0, 0))
        gs = bpy.context.active_object; gs.name = nm + "Gasket"; E.finish(gs, [leather], smooth_angle=70)
        gr = E.cyl(0.0122, 0.0022, (0, -0.0165, 0), rot=(math.pi / 2, 0, 0), verts=14, name=nm + "Grille")
        E.finish(gr, [steel], bevel=0.0006, segs=1)
        bars = []
        for k in range(-2, 3):
            b = E.box((0.0018, 0.0012, 0.0175 - abs(k) * 0.003), (k * 0.0044, -0.0180, 0), name=nm + "Slot"); bars.append(b)
        sl = E.join(bars, nm + "Slots"); E.finish(sl, [plate], smooth_angle=30)
        rv = []
        for k in range(3):
            ang = 2 * math.pi * k / 3 + 0.5; r_ = rivet(steel, 0.0017); r_.location = (0.0138 * math.cos(ang), -0.0142, 0.0138 * math.sin(ang)); E.apply_all(r_); rv.append(r_)
        return E.join([can, gs, gr, sl] + rv, nm)
    best = None; tried = 0
    for s in (1,):
        for th0 in (28, 34, 40, 46, 52, 58):
            for zc in (1.352, 1.344, 1.336, 1.328, 1.320):
                for tilt in (35, 45, 55):
                    tried += 1
                    th = math.radians(th0)
                    o = Vector((0.0, AYF, zc)); d = Vector((math.sin(th), -math.cos(th), 0))
                    loc, nor = ms.ray(o + d * 0.4, -d)
                    if loc is None: continue
                    n = Vector((nor.x, nor.y, 0)).normalized()
                    n = (n * math.cos(math.radians(tilt)) + Vector((0, 0, -1)) * math.sin(math.radians(tilt))).normalized()
                    c = make_cart("CartProbe"); place_on(c, loc + nor * 0.0004, n)
                    md = mindist([c], obst); mf = mindist([c], U([body]))
                    cm = Vector((0, 0, 0))
                    for v in c.data.vertices: cm += v.co
                    cm /= len(c.data.vertices)
                    bpy.data.objects.remove(c)
                    if md >= 0.0035 and mf >= 0.003:
                        score = -th0 + 0.2 * (zc - 1.32) * 1000      # most frontal, then highest
                        if best is None or score > best[0]: best = (score, th0, zc, tilt, round(md, 4), round(mf, 4))
    if best is None: raise RuntimeError("no clear cartridge position")
    _, th0, zc, tilt, md, mf = best
    cart_info = {"angle_deg": th0, "z": zc, "tilt_down_deg": tilt, "clear_obstacles_m": md, "clear_skin_m": mf, "candidates": tried}
    for s in (1, -1):
        th = math.radians(th0) * s
        o = Vector((0.0, AYF, zc)); d = Vector((math.sin(th), -math.cos(th), 0))
        loc, nor = ms.ray(o + d * 0.4, -d)
        n = Vector((nor.x, nor.y, 0)).normalized()
        n = (n * math.cos(math.radians(tilt)) + Vector((0, 0, -1)) * math.sin(math.radians(tilt))).normalized()
        c = make_cart("Cartridge"); place_on(c, loc + nor * 0.0004, n); parts.append(c)
    obj = finalize(parts, mesh_name)
    rep = {"name": "Filter Mask", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials],
           "cartridges": 2, "cartridge_placement": cart_info, "shield_clamp": clamp_info}
    rep["rest_fit"] = M.report_dists([obj], {"skin": U([body], keep=lambda p: p.z > 1.25), "eyes_brows": U(eyes), "hair": U([hair]),
                                             "helmet": U([helm]), "visor": U([refs[SP["visor"]]]), "shirt": U([shirt]), "vest": U([refs[SP["vest"]]])})
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_") or o is shirt: bpy.data.objects.remove(o)
    lod = M.finish_piece(obj, rig, rigid_bone="head")
    rep["lod1_tris"] = tris(lod); rep["bones"] = ["head"]
    rep.update(E.export("gear_face_cover_%s" % tier, [obj, lod], rig))
    return rep

# ================================================================== HEADSET (T2: Relay Cans)
AYH = M.AYH
EAR = {"y": (-0.055, -0.020), "z": (1.400, 1.450)}       # ear bulge on the proof body (probe t2ear: x up to 0.081)
def headset(tier=TIER):
    mesh_name = SP["names"]["headset"]
    rig, body, hair, eyes = M.scene_base(tier)
    refs = M.load_refs(os.path.join(E.OUT, "gear_helmet_%s.gltf" % tier), {SP["helmet"]})
    refs.update(M.load_refs(os.path.join(E.OUT, "gear_visor_%s.gltf" % tier), {SP["visor"]}))
    refs.update(M.load_refs(os.path.join(E.OUT, "gear_face_cover_%s.gltf" % tier), {SP["names"]["face_cover"]}))
    refs.update(M.load_refs(os.path.join(E.OUT, "gear_body_armor_%s.gltf" % tier), {SP["vest"]}))
    plate, canvas, leather, steel, dec = mats_t2()
    dom = M.body_dom(body); BV, _ = world_pts(body)
    head_pts = [p for p, d in zip(BV, dom) if d in ("head", "neck_01")]
    helm, shield, fc, vest = refs[SP["helmet"]], refs[SP["visor"]], refs[SP["names"]["face_cover"]], refs[SP["vest"]]
    HV, _ = world_pts(hair); HMV, _ = world_pts(helm); FCV, _ = world_pts(fc)
    OBS = np.array([tuple(p) for p in head_pts + HV + HMV + FCV]); HELM = np.array([tuple(p) for p in HMV])
    BODYF = np.array([tuple(p) for p in head_pts + HV + FCV])
    U_sh, U_hm, U_fc = U([shield]), U([helm]), U([fc])
    CU = [0.010]                                   # cushion thickness (searched with the shell depth)
    def xin_at(s, yc, zc, RY, RZ, pts, infl=0.004):
        m = (((pts[:, 1] - yc) / (RY + infl)) ** 2 + ((pts[:, 2] - zc) / (RZ + infl)) ** 2 <= 1) & (s * pts[:, 0] > 0.02)
        return float((s * pts[m, 0]).max()) + 0.003 if m.any() else 0.0
    def cup(s, C, RY, RZ, xin, SHELL, NS=24, full=True):
        ps = []; ax = Vector((s, 0, 0))
        path = M.ellipse(C, RY - 0.006, RZ - 0.006, NS, s * xin)
        cu = sweep("Cushion", path, [ax] * len(path), rrect(CU[0], 0.012, 0.0042, 1), closed=True, cap=False)
        E.finish(cu, [leather], smooth_angle=75); ps.append(cu)
        K = 5; a0 = xin + CU[0] - 0.003; rings = []
        for k in range(K):
            t = k / K; sc = (1 - t ** 3.0) ** (1 / 3.0)          # flatter "can" than the T1 dome
            rings.append([Vector((s * (a0 + SHELL * t), C.y + RY * sc * math.cos(2 * math.pi * q / NS), C.z + RZ * sc * math.sin(2 * math.pi * q / NS))) for q in range(NS)])
        verts = [v for r_ in rings for v in r_] + [Vector((s * (a0 + SHELL), C.y, C.z))]
        faces = []
        for k in range(K - 1):
            for q in range(NS): faces.append((k * NS + q, k * NS + (q + 1) % NS, (k + 1) * NS + (q + 1) % NS, (k + 1) * NS + q))
        ci = len(verts) - 1
        for q in range(NS): faces.append(((K - 1) * NS + q, (K - 1) * NS + (q + 1) % NS, ci))
        faces.append(tuple(range(NS))[::-1])
        sh = E.mesh_obj("CupShell", [tuple(v) for v in verts], faces); recalc_out(sh)
        E.finish(sh, [plate], smooth_angle=50); ps.append(sh)
        ps.append(tube("CupRim", M.ellipse(C, RY + 0.0006, RZ + 0.0006, NS, s * (a0 + 0.0018)), 0.0026, steel, seg=5, closed=True))
        if not full: return ps, a0
        # 8 rivets on the rim (outer face).
        for k in range(8):
            ang = 2 * math.pi * (k + 0.5) / 8
            p = Vector((s * (a0 + 0.0018 + 0.0024), C.y + (RY + 0.0006) * math.cos(ang), C.z + (RZ + 0.0006) * math.sin(ang)))
            rv = rivet(steel, 0.0016, 0.0012); place_on(rv, p, Vector((s, 0, 0))); ps.append(rv)
        # Hub with a cross-head screw boss + yoke bar to the rear rim.
        hub = E.cyl(0.0095, 0.004, (0, 0, 0), rot=(0, math.pi / 2, 0), verts=12, name="Hub")
        E.finish(hub, [steel], bevel=0.0010, segs=1); hub.location = (s * (a0 + SHELL + 0.0015), C.y, C.z); E.apply_all(hub); ps.append(hub)
        rv = rivet(steel, 0.0035, 0.0022); place_on(rv, Vector((s * (a0 + SHELL + 0.0035), C.y, C.z)), Vector((s, 0, 0))); ps.append(rv)
        yp = []
        for k in range(8):
            rho = k / 7 * 0.98; y = C.y + RY * rho
            yp.append(Vector((s * (a0 + SHELL * (1 - rho ** 3.0) ** (1 / 3.0) + 0.0016), y, C.z - 0.003)))
        p_end = Vector((s * (a0 + 0.004), C.y + RY + 0.0045, C.z - 0.006)); yp.append(p_end)
        yk = sweep("Yoke", yp, [Vector((s, 0, 0))] * len(yp), rrect(0.0026, 0.0095, 0.0010, 1)); E.finish(yk, [steel], smooth_angle=45); ps.append(yk)
        return ps, p_end
    # ---- cup search (left side; right side re-derived with the same yc/size and its own zc/xin, then verified)
    cand = []; tried = 0
    for RY, RZ in ((0.030, 0.031), (0.027, 0.030), (0.024, 0.029)):
        for CUSH_, SHELL in ((0.010, 0.018), (0.010, 0.014), (0.008, 0.010)):
            CU[0] = CUSH_
            for yc in np.arange(-0.046, -0.0095, 0.003):
                yc = round(float(yc), 4)
                for k in range(0, 41, 2):
                    zc = round(1.448 - 0.001 * k, 4)
                    xb = xin_at(1, yc, zc, RY, RZ, BODYF); xh = xin_at(1, yc, zc, RY, RZ, HELM)
                    if xh - xb >= 0.0075: continue
                    xin = max(xb, xh); tried += 1
                    ps, _ = cup(1, Vector((0, yc, zc)), RY, RZ, xin, SHELL, full=False)
                    dsh, dhm = mindist(ps, U_sh), mindist(ps, U_hm)
                    for o in ps: bpy.data.objects.remove(o)
                    if dsh < 0.0035 or dhm < 0.0025: continue
                    # ear coverage: fraction of the ear box inside the cushion's outer ellipse
                    gy, gz = np.meshgrid(np.linspace(*EAR["y"], 15), np.linspace(*EAR["z"], 11))
                    cov = float((((gy - yc) / RY) ** 2 + ((gz - zc) / RZ) ** 2 <= 1).mean())
                    cand.append((cov, SHELL, -abs(zc - 1.425), yc, zc, RY, RZ, round(dsh, 4), round(dhm, 4), CUSH_))
                    break                                  # highest clear zc for this yc
    if not cand: raise RuntimeError("no shield/helmet-clear cup")
    cand.sort(reverse=True); cov, SHELL, _, YC, ZC, RY, RZ, dsh, dhm, _c = cand[0]
    info = {"search": {"tried": tried, "clear": len(cand), "ear_coverage": round(cov, 3), "yc": YC, "ry": RY, "rz": RZ, "shell_depth": SHELL,
                       "clear_shield_m": dsh, "clear_helmet_m": dhm}}
    # Validate the full cups (rivets, hub, yoke) on both sides, best candidate first.
    parts = []; starts = {}; tried_full = 0
    for c in cand:
        cov, SHELL, _, YC, ZC, RY, RZ, dsh, dhm, CU[0] = c; tried_full += 1
        side_ps = {}; ok = True; cinfo = {}
        for s in (1, -1):
            xin = max(xin_at(s, YC, ZC, RY, RZ, BODYF), xin_at(s, YC, ZC, RY, RZ, HELM))
            ps, p_end = cup(s, Vector((0, YC, ZC)), RY, RZ, xin, SHELL)
            d1, d2, d3 = mindist(ps, U_sh), mindist(ps, U_hm), mindist(ps, U_fc)
            side_ps[s] = (ps, p_end)
            cinfo["cup_%s" % ("l" if s > 0 else "r")] = {"zc": ZC, "yc": YC, "x_inner": round(s * xin, 4), "clear_shield_m": round(d1, 4),
                                                       "clear_helmet_m": round(d2, 4), "clear_face_cover_m": round(d3, 4)}
            if d1 < 0.0035 or d2 < 0.0025 or d3 < 0.0025: ok = False
        if ok:
            for s in (1, -1): parts += side_ps[s][0]; starts[s] = side_ps[s][1]
            info.update(cinfo); info["search"].update({"ear_coverage": round(cov, 3), "yc": YC, "zc": ZC, "ry": RY, "rz": RZ, "shell_depth": SHELL, "cushion": CU[0],
                                                       "full_cup_candidates_checked": tried_full})
            break
        for s in (1, -1):
            for o in side_ps[s][0]: bpy.data.objects.remove(o)
    if not parts: raise RuntimeError("no candidate passes with full cups")
    # Neckband (steel spring band) round the back of the head, lifted 7.5 mm off head / hair / helmet / mask.
    ph0 = math.atan2(starts[1].x, -(starts[1].y - AYH)); r0 = math.hypot(starts[1].x, starts[1].y - AYH)
    NB = 56; PH = np.linspace(ph0, 2 * math.pi - ph0, NB)
    zb_back = 1.405
    def ease(x): x = min(max(x, 0.0), 1.0); return x * x * (3 - 2 * x)
    Zp = np.array([starts[1].z + (zb_back - starts[1].z) * ease(1 - abs(ph - math.pi) / (math.pi - ph0)) for ph in PH])
    t_o = np.arctan2(OBS[:, 0], -(OBS[:, 1] - AYH)); r_o = np.hypot(OBS[:, 0], OBS[:, 1] - AYH)
    REQ = np.zeros(NB)
    for i, ph in enumerate(PH):
        dt = np.angle(np.exp(1j * (t_o - ph))); m = (np.abs(dt) * r_o < 0.009) & (np.abs(OBS[:, 2] - Zp[i]) < 0.009)
        if m.any(): REQ[i] = r_o[m].max() + 0.0075
    Rb = np.maximum(REQ, 0); Rb[0] = Rb[-1] = r0
    for i in range(1, NB - 1):
        w = ease(1 - min(i, NB - 1 - i) / 6.0); Rb[i] = max(Rb[i], r0 * w + Rb[i] * (1 - w))
    Rb = smooth_open(Rb, 12, floor=np.maximum(REQ, 0)); Rb[0] = Rb[-1] = r0
    bp = [Vector((Rb[i] * math.sin(PH[i]), AYH - Rb[i] * math.cos(PH[i]), Zp[i])) for i in range(NB)]
    bp[0] = starts[1]; bp[-1] = starts[-1]
    nrm_b = [Vector((p.x, p.y - AYH, 0)).normalized() for p in bp]
    band = sweep("Neckband", bp, nrm_b, rrect(0.0022, 0.011, 0.0008, 1)); E.finish(band, [steel], smooth_angle=45); parts.append(band)
    # Leather neck pad over the middle, two steel sliders, rivets through the pad ends.
    mid = [(p, n) for p, n, ph in zip(bp, nrm_b, PH) if abs(ph - math.pi) < 0.85]
    pad = sweep("NeckPad", [p - n * 0.0030 for p, n in mid], [n for p, n in mid], rrect(0.0045, 0.020, 0.0018, 1))
    E.finish(pad, [leather], smooth_angle=60); parts.append(pad)
    for p, n in (mid[0], mid[-1]): rivets_on(parts, steel, [(p + n * 0.0012, n)], r=0.0020)
    for i in (8, NB - 9):
        p = bp[i]; n = nrm_b[i]
        b = rbox("Slider", (0.0065, 0.016, 0.0145), 0.0016); E.finish(b, [steel], smooth_angle=40); place_on(b, p, n); parts.append(b)
    # Relay box on the band (back-right) with a whip antenna angled down/back; placed by search clear of vest/helmet/hair.
    obst = U([vest, helm, hair, fc])
    best = None
    for ph_off in (0.55, 0.45, 0.65, 0.75):
        for el in (35, 50, 65):
            ph = math.pi + ph_off; i = int(np.argmin(np.abs(PH - ph))); p = bp[i]; n = nrm_b[i]
            box = rbox("RelayBox", (0.014, 0.030, 0.022), 0.003); E.finish(box, [plate], smooth_angle=40)
            place_on(box, p + n * 0.0085, n)
            tng = (bp[i + 1] - bp[i - 1]).normalized()
            d = (n * math.cos(math.radians(el)) + Vector((0, 0, -1)) * math.sin(math.radians(el))).normalized()
            base = p + n * 0.012 + tng * 0.010 - Vector((0, 0, 0.004))
            ant = tube("Antenna", [base + d * (0.064 * k / 4) for k in range(5)], 0.0012, steel, seg=4)
            md = min(mindist([box], obst), mindist([ant], obst))
            for o in (box, ant): bpy.data.objects.remove(o)
            if md >= 0.004:
                best = (ph_off, el, round(md, 4)); break
        if best: break
    if best is None: raise RuntimeError("no relay box spot")
    ph_off, el, md = best
    ph = math.pi + ph_off; i = int(np.argmin(np.abs(PH - ph))); p = bp[i]; n = nrm_b[i]; tng = (bp[i + 1] - bp[i - 1]).normalized()
    box = rbox("RelayBox", (0.014, 0.030, 0.022), 0.003); E.finish(box, [plate], smooth_angle=40); place_on(box, p + n * 0.0085, n); parts.append(box)
    up = Vector((0, 0, 1)); side = n.cross(up).normalized()
    for sy in (-1, 1):
        for sz in (-1, 1):
            rivets_on(parts, steel, [(p + n * 0.0155 + side * sy * 0.011 + up * sz * 0.0075, n)], r=0.0013)
    d = (n * math.cos(math.radians(el)) + Vector((0, 0, -1)) * math.sin(math.radians(el))).normalized()
    base = p + n * 0.012 + tng * 0.010 - Vector((0, 0, 0.004))
    parts.append(tube("Antenna", [base + d * (0.064 * k / 4) for k in range(5)], 0.0012, steel, seg=4))
    tip = rivet(steel, 0.0022, 0.0022, "AntennaTip"); place_on(tip, base + d * 0.064, d); parts.append(tip)
    info["relay_box"] = {"phi_off_rad": ph_off, "antenna_down_deg": el, "clear_m": md}
    obj = finalize(parts, mesh_name)
    rep = {"name": "Relay Cans", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials], "cups": info,
           "band_back_z": zb_back}
    rep["rest_fit"] = M.report_dists([obj], {"skin": U([body], keep=lambda p: p.z > 1.25), "eyes_brows": U(eyes), "hair": U([hair]),
                                             "helmet": U_hm, "visor": U_sh, "face_cover": U_fc, "vest": U([vest])})
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_"): bpy.data.objects.remove(o)
    lod = M.finish_piece(obj, rig, rigid_bone="head")
    rep["lod1_tris"] = tris(lod); rep["bones"] = ["head"]
    rep.update(E.export("gear_headset_%s" % tier, [obj, lod], rig))
    return rep

# ================================================================== RIG (T2: Pouch Rig)
def tactical_rig(tier=TIER):
    mesh_name = SP["names"]["tactical_rig"]
    rig, body, hair, eyes, refs, shirt, tproxy, sproxy = M.torso_refs(tier, SP)
    vest = refs[SP["vest"]]
    plate, canvas, leather, steel, dec = mats_t2()
    TU = U([vest, sproxy, tproxy])
    parts = []
    # Olive canvas belly band round the vest; narrower + lower at the flanks (arm swing), 3 mm skinning margin.
    BZ0, BZ1 = 1.004, 1.046; BZC = (BZ0 + BZ1) / 2; NA = 96; CY = -0.012
    al = np.linspace(0, 2 * math.pi, NA, endpoint=False)
    def flank(a):
        t = min(max((abs(math.sin(a)) - 0.55) / 0.35, 0.0), 1.0); return t * t * (3 - 2 * t)
    zb = np.array([BZ0 - 0.010 * flank(a) for a in al]); zt = np.array([BZ1 - 0.030 * flank(a) for a in al])
    rb = np.zeros(NA)
    for i, a in enumerate(al):
        d = Vector((math.sin(a), -math.cos(a), 0)); best = 0.0
        for z in np.linspace(zb[i] - 0.004, zt[i] + 0.004, 8):      # +-4 mm: the leather piping overhangs the edges
            loc = outer_hit(TU, Vector((0, CY, z)), d)
            if loc is not None: best = max(best, (loc - Vector((0, CY, z))).dot(d))
        rb[i] = best + 0.0030
    rb = smooth_closed(rb, 3)
    rows = []
    for i, a in enumerate(al):
        d = Vector((math.sin(a), -math.cos(a), 0)); h = zt[i] - zb[i]; zc = (zt[i] + zb[i]) / 2
        base = Vector((rb[i] * math.sin(a), CY - rb[i] * math.cos(a), zc)); row = []
        for (n, u) in rrect(0.0034, h, 0.0012, 2): row.append(tuple(base + d * n + Vector((0, 0, u))))
        row.append(row[0]); rows.append(row)
    perim = sum(math.hypot(rows[(i + 1) % NA][0][0] - rows[i][0][0], rows[(i + 1) % NA][0][1] - rows[i][0][1]) for i in range(NA))
    tile = E.TILE["t2_canvas"]
    band = grid_mesh("Band", np.array(rows), closed_u=True)
    bm = bmesh.new(); bm.from_mesh(band.data); bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6); bm.to_mesh(band.data); bm.free()
    recalc_out(band); E.finish(band, [canvas], smooth_angle=60); parts.append(band)
    bpath = [Vector((rb[i] * math.sin(a), CY - rb[i] * math.cos(a), (zt[i] + zb[i]) / 2)) for i, a in enumerate(al)]
    bn = [Vector((math.sin(a), -math.cos(a), 0)) for a in al]
    # Leather edge piping top + bottom (front 3/4 only; the flanks stay plain so the arm swing has room).
    fl = np.array([flank(a) for a in al]); keep = fl < 0.35
    runs = []; i0 = None                                    # contiguous non-flank arcs (front, back), wrap-aware
    order = list(range(int(np.argmin(keep)), NA)) + list(range(0, int(np.argmin(keep))))
    for i in order:
        if keep[i]:
            if i0 is None: runs.append([])
            i0 = i; runs[-1].append(i)
        else: i0 = None
    for nm, zz in (("PipeTop", zt), ("PipeBot", zb)):
        for run in runs:
            if len(run) < 3: continue
            pp = [Vector((rb[i] * math.sin(al[i]), CY - rb[i] * math.cos(al[i]), zz[i])) + bn[i] * 0.0030 for i in run]
            parts.append(tube(nm, pp, 0.0016, leather, seg=4))
    # Band buckle moved to the left side (the centre pouch covers the front).
    ib = int(np.argmin(np.abs(al - math.radians(52))))
    fb = M.ladder_buckle("BandBuckle", steel, w=0.030, h=0.026); place_on(fb, bpath[ib] + bn[ib] * 0.0048, bn[ib]); push_clear(fb, TU, bn[ib], 0.0025); parts.append(fb)
    # Leather H-harness.
    straps = {}
    for s in (1, -1):
        xs = s * 0.081
        st, pts, dirs = M.strap_over("ShoulderStrap", TU, xs, -0.008, 1.13, -62, 242, 120, 0.030, 0.0032, leather, clr=0.0024, zmin=BZ1 + 0.002, seg=2)
        parts.append(st); straps[s] = (st, pts, dirs)
        idx = [i for i, p in enumerate(pts) if p.z > 1.29]
        if len(idx) > 3:
            pp = [pts[i] for i in idx]; dd = [dirs[i] for i in idx]
            pad = sweep("ShoulderPad", pp, dd, [(0.0, -0.020), (0.0048, -0.019), (0.0072, -0.011), (0.0076, 0.0), (0.0072, 0.011), (0.0048, 0.019), (0.0, 0.020)])
            E.finish(pad, [canvas], smooth_angle=60); parts.append(pad)
            # Stitch-down rivets at both pad ends.
            for i in (idx[0] + 1, idx[-1] - 1):
                rivets_on(parts, steel, [(pts[i] + dirs[i] * 0.0072, dirs[i])], r=0.0019)
        fi = min(range(len(pts)), key=lambda i: abs(pts[i].z - 1.175) + (0 if pts[i].y < 0 else 1))
        tg = (pts[fi + 1] - pts[fi - 1]).normalized()
        lb = M.ladder_buckle("Adjuster", steel, w=0.038, h=0.024); place_on(lb, pts[fi] + dirs[fi] * 0.0048, dirs[fi], up=tg); parts.append(lb)
        tail = [pts[fi] + dirs[fi] * 0.0058 + (pts[fi - k] - pts[fi]) for k in range(0, 9)]
        tl = sweep("StrapTail", tail, [dirs[fi - k] for k in range(9)], rrect(0.0028, 0.028, 0.001, 1)); E.finish(tl, [leather], smooth_angle=60); parts.append(tl)
        di = min(range(len(pts)), key=lambda i: abs(pts[i].z - 1.255) + (0 if pts[i].y < 0 else 1))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.012, minor_radius=0.0024, major_segments=14, minor_segments=5, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
        dr = bpy.context.active_object; dr.name = "DRing"; dr.scale = (1.0, 1.0, 0.8); E.finish(dr, [steel])
        place_on(dr, pts[di] + dirs[di] * 0.0054, dirs[di], up=(pts[di + 1] - pts[di - 1]).normalized()); parts.append(dr)
        for kz in (1.12, 1.215):
            ki = min(range(len(pts)), key=lambda i: abs(pts[i].z - kz) + (0 if pts[i].y < 0 else 1))
            kp = [pts[i] for i in range(ki - 1, ki + 2)]
            kpr = [(0.0, -0.0175), (0.0060, -0.0175), (0.0060, 0.0175), (0.0, 0.0175)]
            kk = sweep("Keeper", kp, [dirs[i] for i in range(ki - 1, ki + 2)], kpr); E.finish(kk, [leather], bevel=0.0007, segs=1, smooth_angle=40); parts.append(kk)
        for end in (0, len(pts) - 1):
            g = M.ladder_buckle("BandGlide", steel, w=0.036, h=0.014, bar=0.002)
            p = pts[end]; nrm = dirs[end]; nrm = Vector((nrm.x, nrm.y, 0)).normalized()
            place_on(g, Vector((p.x, p.y, BZ1 + 0.003)) + nrm * 0.0044, nrm); parts.append(g)
    # Leather back yoke + riveted salvage plate at its centre.
    TU2 = U([vest, sproxy, tproxy, straps[1][0], straps[-1][0]])
    yp = []; yn = []
    for k in range(25):
        x = -0.098 + 0.196 * k / 24; best = None
        for dz in (-0.011, 0.0, 0.011):
            loc = outer_hit(TU2, Vector((x, 0.0, 1.19 + dz)), Vector((0, 1, 0)))
            if loc is not None: best = loc.y if best is None else max(best, loc.y)
        yp.append(best); yn.append(Vector((0, 1, 0)))
    yv = smooth_open(np.array(yp) + 0.0015, 3)
    ypath = [Vector((-0.098 + 0.196 * k / 24, yv[k], 1.19)) for k in range(25)]
    yk = sweep("BackYoke", ypath, yn, rrect(0.0032, 0.026, 0.0011, 1)); E.finish(yk, [leather], smooth_angle=60); parts.append(yk)
    yc = yv[12] + 0.0032
    pl = rbox("YokePlate", (0.054, 0.0035, 0.036), 0.003, 1); E.finish(pl, [plate], smooth_angle=40)
    place_on(pl, Vector((0, yc + 0.0018, 1.19)), Vector((0, 1, 0))); parts.append(pl)
    for sx in (-1, 1):
        for sz in (-1, 1):
            rivets_on(parts, steel, [(Vector((sx * 0.021, yc + 0.0036, 1.19 + sz * 0.012)), Vector((0, 1, 0)))], r=0.0021)
    # 3 pouches (= rig cells T2): olive canvas, leather lid + lip, steel snap, leather band; olive enamel tab on the centre one.
    TU3 = U([vest, sproxy, tproxy, band])
    ncell = SP["rig_cells"]; xs_list = {3: (-0.060, 0.0, 0.060)}[ncell]
    W, D, H = 0.052, 0.030, 0.078
    pinfo = []
    for i, xp in enumerate(xs_list):
        zt_ = BZ1 + 0.004
        loc = outer_hit(TU3, Vector((xp, CY, zt_ - H / 2)), Vector((0, -1, 0)))
        _, nor, _ = TU3.nearest(loc)
        n = Vector((nor.x, nor.y, 0)).normalized(); n = (n + Vector((0, -1, 0))).normalized()
        body_ = rbox("PouchBody", (W, D, H), 0.0065, 2); body_.location = (0, -D / 2, -H / 2); E.apply_all(body_)
        lid = rbox("PouchLid", (W + 0.004, D + 0.006, 0.006), 0.0025, 1); lid.location = (0, -D / 2 - 0.001, 0.001); E.apply_all(lid)
        lip = rbox("PouchLip", (W + 0.004, 0.005, 0.030), 0.002, 1); lip.location = (0, -D - 0.0035, -0.013); E.apply_all(lip)
        sn = E.cyl(0.0050, 0.003, (0, -D - 0.0065, -0.020), rot=(math.pi / 2, 0, 0), verts=12, name="Snap")
        el = rbox("PouchBand", (W + 0.001, 0.003, 0.012), 0.001, 1); el.location = (0, -D - 0.0008, -0.054); E.apply_all(el)
        E.finish(body_, [canvas], smooth_angle=40); E.finish(lid, [leather], smooth_angle=40); E.finish(lip, [leather], smooth_angle=40)
        E.finish(sn, [steel], bevel=0.0008, segs=1); E.finish(el, [leather], smooth_angle=40)
        pp = [body_, lid, lip, sn, el]
        for sx in (-1, 1):
            r_ = rivet(steel, 0.0016, 0.0012); r_.location = (sx * (W / 2 - 0.004), -D - 0.0024, -0.054); E.apply_all(r_); pp.append(r_)
        pouch = E.join(pp, "Pouch%d" % i)
        place_on(pouch, Vector((xp, loc.y, zt_)), n)
        lift = push_clear(pouch, TU3, n, 0.0015); parts.append(pouch)
        pinfo.append({"x": xp, "lift_m": round(lift, 4)})
    obj = finalize(parts, mesh_name)
    rep = {"name": "Pouch Rig", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials], "pouches": ncell,
           "pouch_info": pinfo, "band_buckle": "left side (52 deg)"}
    rep["rest_fit"] = M.report_dists([obj], {"skin": U([body]), "shirt": U([shirt]), "vest": U([vest])})
    lp = M.layer_proxy(body); LS = Surf(lp)
    rep["verts_under_vest_ray"] = M.layer_under(obj, U([vest]), LS)
    if M.DEBUG:
        uv_ = U([vest])
        for v in obj.data.vertices:
            p = obj.matrix_world @ v.co; d = uv_.dist(p)
            if d < 0.0012: print("DBGV", tuple(round(c, 4) for c in p), round(d, 4), uv_.inside(p))
    lod = M.finish_piece(obj, rig, weight_src=vest, allowed=M.TORSO_BONES, smooth=8)
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_") or o in (shirt, tproxy, sproxy, lp): bpy.data.objects.remove(o)
    rep["lod1_tris"] = tris(lod); rep["bones"] = sorted(g.name for g in obj.vertex_groups)
    rep.update(E.export("gear_tactical_rig_%s" % tier, [obj, lod], rig))
    return rep

# ================================================================== BACKPACK (T2: Field Pack)
def pocket2(name, W, D, H, canvas, leather, steel, lid_drop=0.024, band=True):
    """T2 pocket: olive canvas body, leather lid + lip, steel snap, optional leather band with 2 rivets.
    Back on local y = 0, front towards local -Y, top at z = 0."""
    body = rbox(name + "Body", (W, D, H), 0.006, 2); body.location = (0, -D / 2, -H / 2); E.apply_all(body)
    lid = rbox(name + "Lid", (W + 0.004, D + 0.005, 0.005), 0.0022, 1); lid.location = (0, -D / 2 - 0.001, 0.0015); E.apply_all(lid)
    lip = rbox(name + "Lip", (W + 0.004, 0.0045, lid_drop), 0.0018, 1); lip.location = (0, -D - 0.0032, -lid_drop / 2 + 0.003); E.apply_all(lip)
    sn = E.cyl(0.0046, 0.003, (0, -D - 0.006, -lid_drop + 0.009), rot=(math.pi / 2, 0, 0), verts=12, name=name + "Snap")
    E.finish(body, [canvas], smooth_angle=40); E.finish(lid, [leather], smooth_angle=40); E.finish(lip, [leather], smooth_angle=40)
    E.finish(sn, [steel], bevel=0.0008, segs=1)
    ps = [body, lid, lip, sn]
    if band:
        bnd = rbox(name + "Band", (W + 0.0012, 0.003, 0.009), 0.001, 1); bnd.location = (0, -D - 0.0006, -H + 0.012); E.apply_all(bnd)
        E.finish(bnd, [leather], smooth_angle=40); ps.append(bnd)
        for sx in (-1, 1):
            r_ = rivet(steel, 0.0014, 0.0011); r_.location = (sx * (W / 2 - 0.0035), -D - 0.0022, -H + 0.012); E.apply_all(r_); ps.append(r_)
    return E.join(ps, name)

def backpack(tier=TIER):
    mesh_name = SP["names"]["backpack"]
    rig, body, hair, eyes, refs, shirt, tproxy, sproxy = M.torso_refs(tier, SP, extra=[("gear_tactical_rig_%s.gltf" % tier, {SP["names"]["tactical_rig"]})])
    vest = refs[SP["vest"]]; trig = refs[SP["names"]["tactical_rig"]]
    plate, canvas, leather, steel, dec = mats_t2()
    parts = []
    TU = U([vest, trig, sproxy, tproxy])
    xs = np.linspace(-0.17, 0.17, 69); zs = np.linspace(0.96, 1.32, 73)
    G = M.height_field(TU, xs, zs, 0.0072)     # +3 mm over T1: the coarse bag faces chord across the rig yoke otherwise
    W, D, Z0, Z1 = 0.236, 0.090, 1.022, 1.262; ZC = (Z0 + Z1) / 2; R = 0.022
    bag = M.soft_box("Bag", (W, D, Z1 - Z0), (0, D / 2, ZC), R, 6)
    for v in bag.data.vertices:
        c = v.co; ux = min(abs(c.x) / (W / 2), 1); uz = min(abs(c.z - ZC) / ((Z1 - Z0) / 2), 1)
        c.y += 0.010 * max(0.0, (c.y - D * 0.45) / (D * 0.55)) * (1 - ux ** 2) * (1 - uz ** 2)
        c.x += math.copysign(0.004, c.x) * (1 - uz ** 2) * max(0.0, min(1.0, (abs(c.x) - W * 0.3) / (W * 0.2)))
    M.bend(bag, G, xs, zs); E.finish(bag, [canvas], smooth_angle=50); parts.append(bag)
    BAG = U([bag])
    # Lid flap over the top and down the outer face to FZ.
    T = 0.0032; FZ = 1.160; nx = 26; sec = []
    for k in range(7): sec.append((0.014 + (D - R - 0.014) * k / 6, Z1 + T))
    for k in range(1, 8):
        a = math.radians(90 - 90 * k / 7); sec.append((D - R + (R + T + 0.006) * math.cos(a), Z1 - R + (R + T) * math.sin(a)))
    for k in range(1, 9): sec.append((D + T + 0.006 + 0.002 * math.sin(math.pi * k / 8), Z1 - R - (Z1 - R - FZ) * k / 8))
    P = np.zeros((nx + 1, len(sec), 3))
    for i in range(nx + 1):
        x = (-0.5 + i / nx) * (W + 0.008)
        for j, (d, z) in enumerate(sec): P[i, j] = (x, d, z)
    flap = grid_mesh("Flap", P)
    md = flap.modifiers.new("Sol", "SOLIDIFY"); md.thickness = 0.0024; md.offset = 1.0; E.apply_all(flap)
    M.bend(flap, G, xs, zs); recalc_out(flap); E.finish(flap, [canvas], bevel=0.0008, segs=1, smooth_angle=50); parts.append(flap)
    FL = Surf(flap)
    eb = [Vector((x, M.field_eval(G, xs, zs, x, FZ) + D + T + 0.006 + 0.0012, FZ)) for x in [(-0.5 + i / nx) * (W + 0.008) for i in range(nx + 1)]]
    parts.append(tube("FlapBinding", eb, 0.0022, leather, seg=5))
    # Lid pocket (cell 6) on the flap, "SCRAP · T2" stencil under its leather lid.
    LW, LD, LH, LZ = 0.120, 0.013, 0.056, 1.238
    loc, nor = FL.ray(Vector((0, 0.5, LZ - LH / 2)), Vector((0, -1, 0)))
    lp_ = pocket2("LidPocket", LW, LD, LH, canvas, leather, steel, lid_drop=0.020, band=False)
    place_on(lp_, Vector((0, loc.y, LZ)), Vector((0, 1, 0))); push_clear(lp_, U([flap]), Vector((0, 1, 0)), 0.0006); parts.append(lp_)
    LPS = Surf(lp_)
    sten = O.patch("FlapStencil", LPS, Vector((0, 0.4, LZ - 0.0375)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.108, 0.0203, 0.0007, "t2_canvas", thick=0.0, res=0.006, r=0.002)
    E.set_mats(sten, [dec]); E.decal_uv(sten, (0, 0, 1024, 192), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(sten)
    if M.DEBUG:
        sv = [sten.matrix_world @ v.co for v in sten.data.vertices]
        print("DBGS", len(sv), [round(min(q[k] for q in sv), 4) for k in range(3)], [round(max(q[k] for q in sv), 4) for k in range(3)],
              [tuple(round(c, 3) for c in pp.normal) for pp in sten.data.polygons[:3]], sten.data.materials[:])
        lv = [lp_.matrix_world @ v.co for v in lp_.data.vertices]
        print("DBGL", [round(min(q[k] for q in lv), 4) for k in range(3)], [round(max(q[k] for q in lv), 4) for k in range(3)])
    # Two leather closure straps from the flap through steel buckles on leather tabs (outside the lid pocket).
    for sx in (-0.088, 0.088):
        sp_pts = []; sp_n = []
        BS = Surf(bag); y_edge = None
        for k in range(13):
            z = 1.214 - (1.214 - 1.128) * k / 12
            if z > FZ + 0.004:
                loc, nor = FL.ray(Vector((sx, 0.5, z)), Vector((0, -1, 0))); y_edge = loc.y
            else:                                   # over the binding, then easing down onto the bag (no tuck under the flap)
                loc, nor = BS.ray(Vector((sx, 0.5, z)), Vector((0, -1, 0)))
                loc = Vector((loc.x, max(loc.y, y_edge + 0.0030 - 0.35 * (FZ + 0.004 - z)), loc.z))
            sp_pts.append(loc + Vector((0, 1, 0)) * 0.0006); sp_n.append(Vector((0, 1, 0)))
        cs = sweep("ClosureStrap", sp_pts, sp_n, rrect(0.0028, 0.020, 0.0010, 1)); E.finish(cs, [leather], smooth_angle=60); parts.append(cs)
        tab = O.patch("BuckleTab", Surf(bag), Vector((sx, 0.3, 1.118)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.024, 0.030, 0.0004, "t2_leather", thick=0.0022, res=0.006, r=0.003)
        E.set_mats(tab, [leather]); E.finish(tab, None, smooth_angle=40); parts.append(tab)
        bk = M.ladder_buckle("ClosureBuckle", steel, w=0.028, h=0.020); place_on(bk, sp_pts[-3] + Vector((0, 1, 0)) * 0.0040, Vector((0, 1, 0))); parts.append(bk)
        rivets_on(parts, steel, [(sp_pts[1] + Vector((0, 0.0034, 0)), Vector((0, 1, 0)))], r=0.0019)
    # Cells: 3 front pockets (low) + 2 side pockets + the lid pocket = 6 (pack cells T2).
    ncell = SP["pack_cells"]; assert ncell == 6
    cells = [{"pocket": "lid", "x": 0.0, "z_top": LZ}]
    for i, px in enumerate((-0.074, 0.0, 0.074)):
        zt = 1.102
        loc, nor = Surf(bag).ray(Vector((px, 0.5, zt - 0.03)), Vector((0, -1, 0)))
        pk = pocket2("FrontPocket%d" % i, 0.066, 0.022, 0.064, canvas, leather, steel)
        place_on(pk, Vector((px, loc.y, zt)), Vector((0, 1, 0)))
        push_clear(pk, BAG, Vector((0, 1, 0)), -0.0012); parts.append(pk); cells.append({"pocket": "front", "x": px, "z_top": zt})
    for i, sx in enumerate((-1, 1)):
        zt = 1.168; yc = M.field_eval(G, xs, zs, sx * W / 2, zt - 0.04) + D * 0.5
        n = Vector((sx, 0, 0))
        loc = outer_hit(BAG, Vector((0, yc, zt - 0.04)), n)
        pk = pocket2("SidePocket%d" % i, 0.056, 0.020, 0.076, canvas, leather, steel)
        place_on(pk, Vector((loc.x, yc, zt)), n)
        push_clear(pk, BAG, n, -0.0012); parts.append(pk); cells.append({"pocket": "side", "x": sx, "z_top": zt})
    # Riveted steel corner guards on the bottom side corners (below the side pockets).
    for sx in (-1, 1):
        yc = M.field_eval(G, xs, zs, sx * W / 2, Z0 + 0.03) + D * 0.5
        n = Vector((sx, 0, 0)); loc = outer_hit(BAG, Vector((0, yc, Z0 + 0.026)), n)
        cg = rbox("CornerGuard", (0.0028, 0.062, 0.034), 0.004, 1); E.finish(cg, [plate], smooth_angle=40)
        cg.location = loc + n * 0.0016; cg.rotation_euler = (0, 0, 0); E.apply_all(cg)
        push_clear(cg, BAG, n, 0.0006); parts.append(cg)
        bb = [cg.matrix_world @ Vector(v.co) for v in cg.data.vertices]; xo = max(b.x * sx for b in bb) * sx
        cx = sum(bb, Vector((0, 0, 0))) / len(bb)                # guard centre (origin was applied away)
        for dy in (-0.022, 0.0, 0.022):
            for dz in (-0.009, 0.009):
                rivets_on(parts, steel, [(Vector((xo, cx.y + dy, cx.z + dz)), n)], r=0.0018)
    # Grab loop (leather) on top with two rivets.
    gl = []
    for k in range(9):
        a = math.pi * k / 8; x = -0.028 * math.cos(a); y0 = M.field_eval(G, xs, zs, x, Z1) + D * 0.30
        gl.append(Vector((x, y0, Z1 + T + 0.0025 + 0.017 * math.sin(a) * (0.6 + 0.4 * math.sin(a)))))
    glo = sweep("GrabLoop", gl, [Vector((0, 1, 0))] * len(gl), [(-0.0015, -0.011), (0.0015, -0.011), (0.0015, 0.011), (-0.0015, 0.011)])
    E.finish(glo, [leather], smooth_angle=50); parts.append(glo)
    for p in (gl[0], gl[-1]): rivets_on(parts, steel, [(p + Vector((0, 0, 0.0016)), Vector((0, 0, 1)))], r=0.0018)
    # Leather shoulder straps over the rig straps + pads; steel ladder locks; riveted strap roots.
    SU = U([vest, trig, sproxy, tproxy])
    for s in (1, -1):
        st, pts, dirs = M.strap_over("PackStrap", SU, s * 0.097, -0.008, 1.13, -4, 150, 104, 0.026, 0.0038, leather, clr=0.0025, seg=2)
        parts.append(st)
        fi = 3; tg = (pts[fi + 1] - pts[fi - 1]).normalized()
        lb = M.ladder_buckle("PackStrapLock", steel, w=0.032, h=0.020); place_on(lb, pts[fi] + dirs[fi] * 0.0054, dirs[fi], up=tg); parts.append(lb)
        tail = [pts[0] + dirs[0] * (0.0064 + 0.0004 * k) + (pts[0] - pts[1]).normalized() * (0.0040 * k) for k in range(8)]
        tl = sweep("PackStrapTail", tail, [dirs[0]] * 8, rrect(0.0026, 0.024, 0.0009, 1)); E.finish(tl, [leather], smooth_angle=60); parts.append(tl)
        bi = min(range(len(pts)), key=lambda i: abs(pts[i].z - (Z1 + 0.006)) + (0 if pts[i].y > 0 else 1))
        rf = sweep("StrapRoot", pts[bi - 3:bi + 2], dirs[bi - 3:bi + 2], [(0.0032, -0.016), (0.0066, -0.016), (0.0066, 0.016), (0.0032, 0.016)])
        E.finish(rf, [plate], smooth_angle=60); parts.append(rf)
        rivets_on(parts, steel, [(pts[bi - 1] + dirs[bi - 1] * 0.0066, dirs[bi - 1])], r=0.0020)
    obj = finalize(parts, mesh_name)
    rep = {"name": "Field Pack", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials], "pockets": ncell,
           "cells": cells}
    rep["rest_fit"] = M.report_dists([obj], {"skin": U([body]), "shirt": U([shirt]), "vest": U([vest]), "rig": U([trig])})
    lpx = M.layer_proxy(body); LS = Surf(lpx)
    rep["verts_under_vest_ray"] = M.layer_under(obj, U([vest]), LS)
    rep["verts_under_rig_ray"] = M.layer_under(obj, U([trig]), LS)
    lod = M.finish_piece(obj, rig, weight_src=vest, allowed=M.TORSO_BONES, smooth=10)
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_") or o in (shirt, tproxy, sproxy, lpx): bpy.data.objects.remove(o)
    rep["lod1_tris"] = tris(lod); rep["bones"] = sorted(g.name for g in obj.vertex_groups)
    rep.update(E.export("gear_backpack_%s" % tier, [obj, lod], rig))
    return rep

BUILDERS = [("face_cover", face_cover), ("headset", headset), ("tactical_rig", tactical_rig), ("backpack", backpack)]
if __name__ == "__main__":
    only = [s for s in os.environ.get("GEAR_E2_ONLY", "").split(",") if s]
    report = {}
    for slot, fn in BUILDERS:
        if only and slot not in only: continue
        rid = "gear_%s_%s" % (slot, TIER)
        report[rid] = fn(TIER)
        print("E2PIECE", rid, json.dumps(report[rid]))
    out = os.path.join(GEAR, "BUILD-REPORT-e2-t2.json")
    old = json.load(open(out)) if os.path.exists(out) else {}
    old.update(report); json.dump(old, open(out, "w"), indent=1)
