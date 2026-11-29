# Gear art wave E1-D (TASKS item 22, gear_tiers_plan.md 7b, E1 "visor x 4"): the four visors, each fitted to its
# own tier's helmet and rigid on the head bone like the helmets (Appearance-Proof rig, rest pose):
#   gear_visor_t1 "Clip Shade"        (ClipShade)       amber flip-down shade hung under the Shell Cap peak on a
#                                                        steel hinge rod, canvas-bound top edge, two spring clips
#                                                        over the peak (T1 worn canvas + steel)
#   gear_visor_t2 "Polycarb Shield"   (PolycarbShield)  clear, slightly yellowed full face shield under the Riveted
#                                                        Helm brim, riveted steel top band, steel pivot spacers with
#                                                        leather washers on the helm sides (T2 olive + steel)
#   gear_visor_t3 "Smoked Faceguard"  (SmokedFaceguard) smoked wraparound guard, polymer top frame + rubber lower
#                                                        trim, polymer pivot hubs with steel screws (T3 dark ranger)
#   gear_visor_t4 "Prism Faceguard"   (PrismFaceguard)  prism-coated wraparound guard with a raised centre ridge,
#                                                        composite top frame, copper edge bead + copper pivot hubs
#                                                        (T4 graphite + copper)
# Lens: a smooth wrap (per-row polar ellipse about a vertical axis through the head, rows blended in z) sized so
# that its BACK face clears every face / eye / brow / hair vertex by `clear_face` and every helmet vertex by
# `clear_helm` (all measured, then verified with BVH distances in the report). Frames reuse the tier's existing
# texture set; only the lens set is new (tools/gear_art_pbr/make_textures_visors.py). Lens transparency: base
# colour alpha factor + alphaMode BLEND (set on the material and asserted in the exported glTF).
#   python3 tools/gear_art_pbr/make_textures_visors.py   (once)
#   blender -b --factory-startup -P tools/blender_midstyle/build_gear_e1d.py   (GEAR_E1D_ONLY=t1,t3 ...)
import bpy, bmesh, math, os, json, sys, importlib.util
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
def _load(name, fn):
    sp = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn)); m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m); return m
E = _load("gear_e0_base", "build_gear_e0.py")
# Winding fix: E.orient (build_gear_e0.py) uses a mirrored basis -> parts placed with it (pivot spacers, caps, rivets, washers)
# came out inside-out. gear_orient_fix.py keeps the placement and flips the winding back.
_of = _load("gear_orient_fix", "gear_orient_fix.py"); _of.install(E)
GEAR = os.path.join(E.ROOT, "raid", "assets", "gear")
E.TMP = os.environ.get("GEAR_E1D_TMP", "/tmp/gear_e1d_export")
E.TILE = {"t1_canvas": 0.30, "t1_steel": 0.08, "t2_steel": 0.08, "t2_leather": 0.15, "t3_polymer": 0.12, "t3_steel": 0.08,
          "t4_weave": 0.18, "t4_copper": 0.06, "t4_polymer": 0.12}
AY = -0.035          # vertical lens axis (through the head, y)
DEBUG = bool(os.environ.get("GEAR_E1D_DEBUG"))

SPECS = {
    "t1": dict(id="gear_visor_t1", mesh="ClipShade", helm="ShellCap", lens_alpha=0.62, thmax=50, nt=32, nz=9,
               zt_c=1.476, zt_s=1.476, zb_c=1.400, zb_s=1.414, zb_p=2.0, k=0.90, tuck=1.0, clear_face=0.012, clear_helm=0.004,
               thick=0.0022, peak_floor=True, helm_win_up=0.004),
    "t2": dict(id="gear_visor_t2", mesh="PolycarbShield", helm="RivetedHelm", lens_alpha=0.30, thmax=84, nt=34, nz=10,
               zt_c=1.473, zt_s=1.500, zb_c=1.332, zb_s=1.420, zb_p=1.6, k=0.86, tuck=3.0, clear_face=0.014, clear_helm=0.004,
               thick=0.0028, helm_win_up=0.004),   # hangs under the brim (brim underside z ~1.485)
    "t3": dict(id="gear_visor_t3", mesh="SmokedFaceguard", helm="WardenHelm", lens_alpha=0.72, thmax=84, nt=36, nz=9,
               zt_c=1.481, zt_s=1.500, zb_c=1.366, zb_s=1.432, zb_p=1.6, k=0.84, tuck=3.0, clear_face=0.013, clear_helm=0.004,
               thick=0.0028, helm_win_up=0.010),
    "t4": dict(id="gear_visor_t4", mesh="PrismFaceguard", helm="CrestlineHelm", lens_alpha=0.66, thmax=86, nt=38, nz=10,
               zt_c=1.479, zt_s=1.500, zb_c=1.352, zb_s=1.428, zb_p=1.6, k=0.84, tuck=3.0, clear_face=0.013, clear_helm=0.004,
               thick=0.0028, ridge=(0.006, 32.0), helm_win_up=0.010),
}

def sort_elements(o):
    """Deterministic vert/edge/face order (distance from a fixed off-axis point)."""
    bpy.context.scene.cursor.location = (0.2137, -0.4519, 1.9031)
    E.sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.sort_elements(type="CURSOR_DISTANCE", elements={"VERT", "EDGE", "FACE"}); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.cursor.location = (0, 0, 0)

def world_pts(o):
    dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); me = e.to_mesh()
    v = [o.matrix_world @ x.co for x in me.vertices]; f = [tuple(p.vertices) for p in me.polygons]; e.to_mesh_clear(); return v, f

def polar(P):
    return np.arctan2(P[:, 0], -(P[:, 1] - AY)), np.hypot(P[:, 0], P[:, 1] - AY), P[:, 2]

def xyz(th, r, z): return Vector((r * math.sin(th), AY - r * math.cos(th), z))

def lens_mat(name, tex, alpha):
    m = E.pbr(name, tex, 0.4)
    m.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = alpha
    m.blend_method = "BLEND"
    try: m.surface_render_method = "BLENDED"
    except Exception: pass
    m["lens_alpha"] = alpha
    return m

def tube(name, path, r, seg=6, mat=None):
    prof = [(r + r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg)) for i in range(seg)]
    nors = [(p - Vector((0, AY, p.z))).normalized() for p in path]
    o = E.sweep(name, [p - n * r for p, n in zip(path, nors)], nors, prof)
    if mat: o.data.materials.append(mat)
    return o

def build(tier):
    sp = SPECS[tier]
    E.reset()
    E.OUT = os.path.join(GEAR, tier); E.TEX = os.path.join(E.OUT, "textures")
    rig = bpy.data.objects["AppearanceProofRig"]
    face_objs = [o for o in bpy.data.objects if o.type == "MESH" and o.name.split(".")[0] in ("ProofBody", "eye_brown_v1", "brow_001_v1", "hair_short02_v1")]
    FV = []; FF = []
    for o in face_objs:
        v, f = world_pts(o); off = len(FV); FV += v; FF += [tuple(i + off for i in t) for t in f]
    face_bvh = BVHTree.FromPolygons(FV, FF)
    F = np.array([tuple(p) for p in FV]); F = F[(F[:, 1] < 0.02) & (F[:, 2] > 1.28) & (F[:, 2] < 1.56)]
    # The tier's helmet (rest pose) to fit under / around.
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(GEAR, tier, "gear_helmet_%s.gltf" % tier))
    new = [o for o in bpy.data.objects if o not in before]
    helm = [o for o in new if o.type == "MESH" and o.name.split(".")[0] == sp["helm"]][0]
    HV, HF = world_pts(helm); helm_bvh = BVHTree.FromPolygons(HV, HF)
    H = np.array([tuple(p) for p in HV])
    for o in new: bpy.data.objects.remove(o)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)   # its materials would clash by name
    ft, fr, fz = polar(F); ht, hr, hz = polar(H)
    # ---- required back-face radius on the lens grid
    thmax = math.radians(sp["thmax"]); nt, nz = sp["nt"], sp["nz"]
    TH = np.linspace(-thmax, thmax, nt + 1); V = np.linspace(0, 1, nz + 1)
    a = np.abs(TH) / thmax
    zbot = sp["zb_c"] + (sp["zb_s"] - sp["zb_c"]) * a ** sp["zb_p"]; ztop = sp["zt_c"] + (sp["zt_s"] - sp["zt_c"]) * a ** 2
    Z = zbot[:, None] + V[None, :] * (ztop - zbot)[:, None]
    REQ = np.zeros_like(Z)
    # Helmet points count up to `helm_win_up` above each lens point: the top frame/binding stands that tall.
    for (t, r, z, clr, win, up) in ((ft, fr, fz, sp["clear_face"], 0.014, 0.014), (ht, hr, hz, sp["clear_helm"], 0.007, sp["helm_win_up"])):
        for i in range(nt + 1):
            m = np.abs(t - TH[i]) * r < win
            if not m.any(): continue
            rr, zz = r[m], z[m]
            for j in range(nz + 1):
                dz = zz - Z[i, j]; mm = (dz > -win) & (dz < up)
                if mm.any(): REQ[i, j] = max(REQ[i, j], rr[mm].max() + clr)
    # ---- per-row polar ellipse (convex, smooth) scaled to clear that row, rows blended in z
    k = sp["k"]; e = 1.0 / np.sqrt(np.cos(TH) ** 2 + (np.sin(TH) / k) ** 2)
    b_row = (REQ / e[:, None]).max(axis=0)                    # (nz+1,)
    zc = Z[nt // 2, nz // 2]
    zrow = Z[nt // 2]
    b = np.maximum(b_row.max() - sp["tuck"] * (zrow - zc) ** 2, b_row)
    for _ in range(30):
        bs = b.copy(); bs[1:-1] = (b[:-2] + 2 * b[1:-1] + b[2:]) / 4; b = np.maximum(bs, b_row)
    R = b[None, :] * e[:, None]
    if sp.get("peak_floor"):
        # T1: the shade hangs from the peak edge and slants back to the eyes.
        for i in range(nt + 1):
            m = (np.abs(ht - TH[i]) * hr < 0.008) & (hz > 1.481) & (hz < 1.505)
            if not m.any(): continue
            rpk = hr[m].max() - 0.012
            for j in range(nz + 1):
                w = max(0.0, (V[j] - 0.35) / 0.65)
                R[i, j] = max(R[i, j], R[i, j] + (rpk - R[i, j]) * w)
    if sp.get("ridge"):
        h, wdeg = sp["ridge"]; R = R + h * np.maximum(0, 1 - np.abs(TH) / math.radians(wdeg))[:, None] * (0.4 + 0.6 * V[None, :])
    R = np.maximum(R, REQ)
    # ---- lens mesh (back face at R, solidified outward)
    verts = [xyz(TH[i], R[i, j], Z[i, j]) for i in range(nt + 1) for j in range(nz + 1)]
    faces = [(i * (nz + 1) + j, (i + 1) * (nz + 1) + j, (i + 1) * (nz + 1) + j + 1, i * (nz + 1) + j + 1) for i in range(nt) for j in range(nz)]
    lens = E.mesh_obj("Lens", verts, faces)
    uvl = lens.data.uv_layers.new(name="UVMap")
    for p in lens.data.polygons:
        for li in p.loop_indices:
            vi = lens.data.loops[li].vertex_index; i, j = divmod(vi, nz + 1); uvl.data[li].uv = (i / nt, j / nz)
    P = {}
    t = tier
    LM = lens_mat(t.upper() + "_Lens", t + "_lens", sp["lens_alpha"]); E.set_mats(lens, [LM])
    so = lens.modifiers.new("Solid", "SOLIDIFY"); so.thickness = sp["thick"]; so.offset = 1.0; so.use_rim = True; so.use_even_offset = True
    E.apply_all(lens); E.finish(lens, None, uv=False, smooth_angle=70)
    parts = [lens]; mounts = []
    top = [xyz(TH[i], R[i, nz], Z[i, nz]) for i in range(nt + 1)]
    bot = [xyz(TH[i], R[i, 0], Z[i, 0]) for i in range(nt + 1)]
    rn = lambda p: (p - Vector((0, AY, p.z))).normalized()
    def edge_band(name, pts, w_n, w_u, mat, z_shift=0.0, seg=1, inset=0.0012):
        path = [p - rn(p) * inset + Vector((0, 0, z_shift)) for p in pts]
        o = E.sweep(name, path, [rn(p) for p in path], E.rrect(w_n, w_u, min(w_n, w_u) * 0.45, seg)); o.data.materials.append(mat)
        E.finish(o, None, smooth_angle=60); return o
    def r_lens(i, zz):
        jf = (zz - Z[i, 0]) / (Z[i, nz] - Z[i, 0]) * nz; j0 = int(max(0, min(nz - 1, math.floor(jf)))); f = jf - j0
        return R[i, j0] * (1 - f) + R[i, j0 + 1] * f
    def hub_at(thd, zz, r_out, mats, name):
        """Pivot spacer from the helmet surface out to the lens back + cap on the lens front."""
        th = math.radians(thd); d = Vector((math.sin(th), -math.cos(th), 0))
        o = Vector((0, AY, zz)) + d * 0.4
        loc, nor, fi, dist = helm_bvh.ray_cast(o, -d)
        if loc is None: raise RuntimeError("pivot ray missed the helmet at %.1f deg z %.3f" % (thd, zz))
        r_h = (loc - Vector((0, AY, zz))).length
        depth = max(0.002, r_out - r_h + 0.001)
        res = []
        sp_ = E.cyl(0.010, depth, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=16, name=name + "Spacer")
        E.finish(sp_, [mats[0]], bevel=0.0012, segs=1); E.orient(sp_, xyz(th, r_h + depth / 2 - 0.0005, zz), d); res.append(sp_)
        cap = E.cyl(0.0075, 0.003, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=16, name=name + "Cap")
        E.finish(cap, [mats[1]], bevel=0.0010, segs=1); E.orient(cap, xyz(th, r_out + sp["thick"] + 0.0015, zz), d); res.append(cap)
        return res, r_h
    if tier == "t1":
        canvas = E.pbr("T1_Canvas", "t1_canvas", 0.8); steel = E.pbr("T1_Steel", "t1_steel", 0.7)
        parts.append(edge_band("Binding", top, sp["thick"] + 0.003, 0.010, canvas, seg=2))
        rod = tube("HingeRod", [p + rn(p) * (sp["thick"] + 0.0035) + Vector((0, 0, 0.003)) for p in top[3:-3]], 0.0022, 8, steel)
        E.finish(rod, None, smooth_angle=60); parts.append(rod)
        for thd in (-26.0, 26.0):
            th = math.radians(thd); T = Vector((math.cos(th), math.sin(th), 0))
            m = (np.abs(ht - th) * hr < 0.006) & (hz > 1.478) & (hz < 1.51)
            rpk = hr[m].max(); band = m & (hr > rpk - 0.020); zu = hz[band].min(); zt = hz[band].max()
            i = int(round((th + thmax) / (2 * thmax) * nt)); rl = R[i, nz] + sp["thick"] + 0.0035; zl = Z[i, nz] + 0.003
            rz = [(rl, zl), (rl + 0.002, zu - 0.003), (rpk - 0.004, zu - 0.0032), (rpk + 0.0030, zu - 0.0022), (rpk + 0.0042, (zu + zt) / 2),
                  (rpk + 0.0030, zt + 0.0022), (rpk - 0.004, zt + 0.0032), (rpk - 0.016, zt + 0.0034)]
            path = E.smooth_pts([xyz(th, r, z) for r, z in rz], 1)
            nors = []
            for q in range(len(path)):
                tg = (path[min(q + 1, len(path) - 1)] - path[max(q - 1, 0)]).normalized(); nors.append(T.cross(tg).normalized())
            c = E.sweep("SpringClip", path, nors, E.rrect(0.0012, 0.010, 0.0005, 1)); c.data.materials.append(steel)
            E.finish(c, None, smooth_angle=50); parts.append(c); mounts.append(c)
    elif tier == "t2":
        steel = E.pbr("T2_Steel", "t2_steel", 0.7); leather = E.pbr("T2_Leather", "t2_leather", 0.8)
        band_pts = [p + rn(p) * (sp["thick"] - 0.0003) for p in top]
        b = E.sweep("TopBand", [p + Vector((0, 0, -0.0065)) for p in band_pts], [rn(p) for p in band_pts], E.rrect(0.0022, 0.017, 0.0009, 1))
        b.data.materials.append(steel); E.finish(b, None, smooth_angle=50); parts.append(b)
        for q in range(7):
            th = -thmax * 0.82 + q * thmax * 0.82 * 2 / 6; i = int(round((th + thmax) / (2 * thmax) * nt))
            rv = E.cyl(0.0032, 0.002, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=10, name="Rivet")
            E.finish(rv, [steel], bevel=0.0009, segs=1); E.orient(rv, xyz(TH[i], R[i, nz] + sp["thick"] + 0.0028, Z[i, nz] - 0.0065), rn(xyz(TH[i], 1, 0))); parts.append(rv)
        for sgn in (-1, 1):
            i = 1 if sgn < 0 else nt - 1
            zh = Z[i, nz] - 0.016; res, _ = hub_at(math.degrees(TH[i]), zh, r_lens(i, zh), [steel, steel], "Pivot")
            parts += res; mounts.append(res[0])
            w = E.cyl(0.0105, 0.0016, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=16, name="Washer")
            E.finish(w, [leather], bevel=0.0005, segs=1); E.orient(w, xyz(TH[i], r_lens(i, zh) + sp["thick"] + 0.0008, zh), rn(xyz(TH[i], 1, 0))); parts.append(w)
    elif tier == "t3":
        poly = E.pbr("T3_Polymer", "t3_polymer", 0.8); steel = E.pbr("T3_Steel", "t3_steel", 0.7)
        parts.append(edge_band("TopFrame", top, sp["thick"] + 0.0035, 0.013, poly, z_shift=0.0012))
        parts.append(edge_band("LowerTrim", bot, sp["thick"] + 0.003, 0.006, poly))
        for sgn in (-1, 1):
            i = 1 if sgn < 0 else nt - 1
            zh = Z[i, nz] - 0.018; res, _ = hub_at(math.degrees(TH[i]), zh, r_lens(i, zh), [poly, steel], "Pivot")
            parts += res; mounts.append(res[0])
    elif tier == "t4":
        wv = E.pbr("T4_Weave", "t4_weave", 0.8); cu = E.pbr("T4_Copper", "t4_copper", 0.7); poly = E.pbr("T4_Polymer", "t4_polymer", 0.8)
        parts.append(edge_band("TopFrame", top, sp["thick"] + 0.0035, 0.013, wv, z_shift=0.0012))
        bead = tube("EdgeBead", [p + rn(p) * (sp["thick"] * 0.5 - 0.0005) + Vector((0, 0, -0.0005)) for p in bot], 0.0021, 6, cu)
        E.finish(bead, None, smooth_angle=60); parts.append(bead)
        for sgn in (-1, 1):
            i = 1 if sgn < 0 else nt - 1
            zh = Z[i, nz] - 0.018; res, _ = hub_at(math.degrees(TH[i]), zh, r_lens(i, zh), [cu, poly], "Pivot")
            parts += res; mounts.append(res[0])
    # ---- report + checks (rest pose): lens & frame vs face and helmet; mounts vs helmet (contact allowed, no burying)
    rep = {"name": {"t1": "Clip Shade", "t2": "Polycarb Shield", "t3": "Smoked Faceguard", "t4": "Prism Faceguard"}[tier],
           "mesh": sp["mesh"], "fitted_to": "gear_helmet_%s (%s)" % (tier, sp["helm"]), "lens_alpha": sp["lens_alpha"]}
    def dists(objs, bvh, signed=True):
        worst = 1.0; inside = 0
        for o in objs:
            for v in o.data.vertices:
                p = o.matrix_world @ v.co; loc, nor, fi, d = bvh.find_nearest(p)
                if loc is None: continue
                s = d if (not signed or (p - loc).dot(nor) >= 0) else -d
                worst = min(worst, s); inside += s < 0
        return round(worst, 4), inside
    non_mount = [o for o in parts if o not in mounts]
    rep["face_min_dist_m"], _ = dists(non_mount + mounts, face_bvh, signed=False)
    rep["helmet_min_dist_m_lens_frame"], _ = dists(non_mount, helm_bvh, signed=False)
    mn, ins = dists(mounts, helm_bvh); rep["mount_vs_helmet_min_signed_m"] = mn; rep["mount_verts_inside_helmet_nearest_face"] = ins
    RAYS = [Vector((0.31, 0.17, 0.93)).normalized(), Vector((-0.77, 0.41, -0.49)).normalized(), Vector((0.12, -0.95, 0.28)).normalized()]
    def parity(p):
        votes = 0
        for d in RAYS:
            o = p.copy(); n = 0
            for _ in range(64):
                loc, nor, fi, dist = helm_bvh.ray_cast(o, d)
                if loc is None: break
                n += 1; o = loc + d * 1e-5
            votes += n % 2
        return votes >= 2
    deep = [helm_bvh.find_nearest(o.matrix_world @ v.co)[3] for o in mounts for v in o.data.vertices if parity(o.matrix_world @ v.co)]
    rep["mount_verts_inside_helmet_confirmed"] = len(deep); rep["mount_max_depth_in_helmet_m"] = round(max(deep), 4) if deep else 0.0
    if DEBUG:
        for o in parts:
            fd, _ = dists([o], face_bvh, signed=False); hd, _ = dists([o], helm_bvh, signed=False)
            print("PART", tier, o.name, E.tris(o), "face", fd, "helm", hd)
        print("HUBS", tier, [(o.name, [round(c, 3) for c in o.matrix_world.translation]) for o in mounts])
        print("RGRID", tier, np.round(R[::max(1, nt // 8), ::max(1, nz // 3)], 3).tolist())
    vis = E.join(parts, sp["mesh"]); E.merge_duplicate_slots(vis)
    E.sel(vis); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vis.modifiers.new("Tri", "TRIANGULATE"); E.sel(vis); bpy.ops.object.modifier_apply(modifier="Tri")
    sort_elements(vis)
    rep["lod0_tris"] = E.tris(vis); rep["materials"] = [m.name for m in vis.data.materials]
    E.rigid_weights(vis, "head"); E.bind(vis, rig, None)
    lod = E.make_lod1(vis, E.LOD1_RATIO); lod.parent = rig
    sort_elements(lod)
    for uvl in lod.data.uv_layers:
        co = [0.0] * (len(uvl.data) * 2); uvl.data.foreach_get("uv", co); uvl.data.foreach_set("uv", [round(c * 65536.0) / 65536.0 for c in co])
    rep["lod1_tris"] = E.tris(lod); rep["bones"] = ["head"]
    rep["lod1_face_min_dist_m"], _ = dists([lod], face_bvh, signed=False)
    rep.update(E.export(sp["id"], [vis, lod], rig))
    # Lens transparency must survive the export: alphaMode BLEND + base-colour alpha factor on the lens material.
    gp = os.path.join(E.OUT, sp["id"] + ".gltf"); g = json.load(open(gp)); changed = False
    for m in g.get("materials", []):
        if m["name"].endswith("_Lens"):
            pbr = m.setdefault("pbrMetallicRoughness", {}); f = pbr.get("baseColorFactor", [1, 1, 1, 1])
            if m.get("alphaMode") != "BLEND" or abs(f[3] - sp["lens_alpha"]) > 1e-4:
                m["alphaMode"] = "BLEND"; pbr["baseColorFactor"] = [f[0], f[1], f[2], sp["lens_alpha"]]; changed = True
            rep["lens_material"] = {"alphaMode": m["alphaMode"], "baseColorFactor": pbr["baseColorFactor"], "patched_after_export": changed}
    if changed:
        with open(gp, "w") as fh: json.dump(g, fh, indent=2)
        rep["bytes_gltf"] = os.path.getsize(gp)
    return rep

if __name__ == "__main__":
    only = [s for s in os.environ.get("GEAR_E1D_ONLY", "").split(",") if s]
    report = {}
    for tier in ("t1", "t2", "t3", "t4"):
        if only and tier not in only: continue
        report[SPECS[tier]["id"]] = build(tier)
        print("VISOR", tier, json.dumps(report[SPECS[tier]["id"]]))
    out = os.path.join(GEAR, "BUILD-REPORT-visors.json")
    old = json.load(open(out)) if os.path.exists(out) else {}
    old.update(report); json.dump(old, open(out, "w"), indent=1)
