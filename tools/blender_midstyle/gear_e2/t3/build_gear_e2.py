# Gear art wave E2 (TASKS item 22, gear_tiers_plan.md 7b "E2: headset, face cover, rig, backpack"), tier 1:
#   gear_face_cover_t1   "Cloth Wrap"   (ClothWrap)   worn-canvas bandana wrap over nose + mouth, tied at the nape,
#                                                     rolled hems, sewn-in tin FILTER CARTRIDGE at the mouth
#   gear_headset_t1      "Earmuff Set"  (EarmuffSet)  canvas-covered ear cups on a steel NECKBAND (behind the head,
#                                                     so it works under any helmet), padded neck sleeve, sliders
#   gear_tactical_rig_t1 "Strap Rig"    (StrapRig)    webbing H-harness over the Padded Vest: belly band, padded
#                                                     shoulder straps, back yoke, ladder-lock adjusters,
#                                                     2 canvas POUCHES (= rig cells T1: 2)
#   gear_backpack_t1     "Satchel"      (Satchel)     canvas haversack high on the back: lid flap with SETTLER stencil
#                                                     + two buckled closure straps, 2 front + 2 side POCKETS (= pack
#                                                     cells T1: 4), canvas shoulder straps over the rig straps with
#                                                     ladder locks + tails, grab loop
# All pieces reuse the T1 texture set (t1_canvas / t1_webbing / t1_steel / t1_decals); nothing new.
# Fitting (rest pose, metres): every piece is fitted to the Appearance-Proof body + hair_short02_v1 + default
# outfit AND to the rest of the T1 kit it is layered with (Shell Cap + chin strap, Clip Shade, Padded Vest),
# and to the E2 pieces built before it (order: face cover -> headset -> rig -> backpack).
#   Head pieces: rigid on `head` (like the helmets).  Rig + pack: weights transferred from the Padded Vest
#   (pelvis / spine_01-03 / clavicles) so they deform exactly like the layer under them.
#   blender -b --factory-startup -P tools/blender_midstyle/build_gear_e2.py   (GEAR_E2_ONLY=face_cover,headset,...)
# Needs, next to it: build_gear_e1.py (feat/gear-e1-t2 version, GEAR_E1_TIER default 1), build_outfit.py, and
# build_gear_e0.py (E0-fix version from the gear_t3_fix handoff). Outputs raid/assets/gear/t1/gear_<slot>_t1.{gltf,bin}
# + raid/assets/gear/BUILD-REPORT-e2.json. Deterministic (two clean builds give byte-identical files).
import bpy, bmesh, math, os, json, sys, importlib.util
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
_spec = importlib.util.spec_from_file_location("gear_e1_t1", os.path.join(HERE, "build_gear_e1.py"))
G1 = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(G1)
E, O = G1.E, G1.O
# T1-fix pass: E.orient (build_gear_e0.py) uses a mirrored basis, which left every part placed with it inside-out
# (negative signed volume -> back-face culled in Godot). gear_orient_fix.py keeps the placement and flips the winding.
_sp = importlib.util.spec_from_file_location("gear_orient_fix", os.path.join(HERE, "gear_orient_fix.py"))
_of = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(_of); _of.install(E)
ROOT = E.ROOT
GEAR = os.path.join(ROOT, "raid", "assets", "gear")
E.TMP = os.environ.get("GEAR_E2_TMP", "/tmp/gear_e2_export")
DEBUG = bool(os.environ.get("GEAR_E2_DEBUG"))
Surf, sweep, rrect, sel, tris = E.Surf, E.sweep, E.rrect, E.sel, E.tris

TIERS = {
    "t1": dict(names={"face_cover": "ClothWrap", "headset": "EarmuffSet", "tactical_rig": "StrapRig", "backpack": "Satchel"},
               helmet="ShellCap", vest="PaddedVest", visor="ClipShade", rig_cells=2, pack_cells=4),
}
TORSO_BONES = {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"}
RAYS = [Vector((0.31, 0.17, 0.93)).normalized(), Vector((-0.77, 0.41, -0.49)).normalized(), Vector((0.12, -0.95, 0.28)).normalized()]

# ------------------------------------------------------------------ generic helpers
def world_pts(o):
    dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); me = e.to_mesh()
    v = [o.matrix_world @ x.co for x in me.vertices]; f = [tuple(p.vertices) for p in me.polygons]; e.to_mesh_clear(); return v, f

def static_copy(o, name, keep_groups=True):
    v, f = world_pts(o)
    r = E.mesh_obj(name, [tuple(p) for p in v], f)
    if keep_groups and o.vertex_groups:
        gi = {g.index: g.name for g in o.vertex_groups}
        for nm in gi.values(): r.vertex_groups.new(name=nm)
        for vx in o.data.vertices:
            for ge in vx.groups: r.vertex_groups[gi[ge.group]].add([vx.index], ge.weight, "REPLACE")
    return r

def load_refs(path, names):
    """Import a glTF, keep static world-space copies (with vertex groups) of the named meshes, drop the rest."""
    if not os.path.exists(path): raise FileNotFoundError(path)
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]; out = {}
    for o in new:
        nm = o.name.split(".")[0]
        if o.type == "MESH" and nm in names: out[nm] = static_copy(o, "REF_" + nm)
    for o in new: bpy.data.objects.remove(o)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)   # imported materials clash by name
    return out

class U:
    """Union of meshes (world space): outermost ray hits, nearest points, parity inside test."""
    def __init__(self, objs, keep=None):
        V = []; F = []
        for o in objs:
            v, f = world_pts(o); off = len(V)
            if keep:
                ok = [keep(p) for p in v]
                f = [t for t in f if all(ok[i] for i in t)]
            V += v; F += [tuple(i + off for i in t) for t in f]
        self.v = V; self.bvh = BVHTree.FromPolygons(V, F)
        self.P = np.array([tuple(p) for p in V]) if V else np.zeros((0, 3))
        self._F = F; self._comps = None

    def _components(self):
        """Weld split glTF verts (1e-5 m), split into loose parts, keep closed (manifold) ones for parity."""
        if self._comps is not None: return self._comps
        key = {}; wid = []
        for p in self.v:
            k = (round(p.x / 1e-5), round(p.y / 1e-5), round(p.z / 1e-5)); wid.append(key.setdefault(k, len(key)))
        par = list(range(len(key)))
        def find(a):
            while par[a] != a: par[a] = par[par[a]]; a = par[a]
            return a
        for t in self._F:
            r0 = find(wid[t[0]])
            for i in t[1:]:
                r = find(wid[i])
                if r != r0: par[r] = r0
        groups = {}
        for t in self._F: groups.setdefault(find(wid[t[0]]), []).append(t)
        comps = []
        for fs in groups.values():
            ec = {}
            for t in fs:
                w = [wid[i] for i in t]
                for a2, b2 in zip(w, w[1:] + w[:1]):
                    e = (min(a2, b2), max(a2, b2)); ec[e] = ec.get(e, 0) + 1
            if any(c != 2 for c in ec.values()): continue
            pts = np.array([tuple(self.v[i]) for t in fs for i in t])
            comps.append((pts.min(0) - 1e-4, pts.max(0) + 1e-4, BVHTree.FromPolygons(self.v, fs)))
        self._comps = comps; return comps
    def ray(self, o, d):
        loc, nor, i, dist = self.bvh.ray_cast(o, d); return loc, nor
    def nearest(self, p):
        loc, nor, i, d = self.bvh.find_nearest(p); return loc, nor, d
    def dist(self, p):
        r = self.bvh.find_nearest(p); return r[3] if r[0] is not None else 9.0
    def inside(self, p):
        """Inside any closed loose part (parity, 2 of 3 rays). Open parts are judged by layer tests instead."""
        q = np.array(tuple(p))
        for lo, hi, bvh in self._components():
            if (q < lo).any() or (q > hi).any(): continue
            votes = 0
            for d in RAYS:
                o = p.copy(); n = 0
                for _ in range(64):
                    loc, nor, i, dist = bvh.ray_cast(o, d)
                    if loc is None: break
                    n += 1; o = loc + d * 1e-5
                votes += n % 2
            if votes >= 2: return True
        return False

def polar_xy(p, ay):
    return math.atan2(p[0], -(p[1] - ay)), math.hypot(p[0], p[1] - ay)

def xyz_p(th, r, z, ay): return Vector((r * math.sin(th), ay - r * math.cos(th), z))

def hull2d(pts):
    pts = sorted(set(pts))
    if len(pts) < 3: return pts
    def cross(o, a, b): return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo = []; hi = []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0: lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0: hi.pop()
        hi.append(p)
    return lo[:-1] + hi[:-1]

def ray_poly(c, d, poly):
    """Distance along unit ray c + t d to the polygon boundary (max t of intersections)."""
    best = None
    for i in range(len(poly)):
        a = poly[i]; b = poly[(i + 1) % len(poly)]
        ex, ey = b[0] - a[0], b[1] - a[1]
        den = d[0] * (-ey) - d[1] * (-ex)
        if abs(den) < 1e-12: continue
        rx, ry = a[0] - c[0], a[1] - c[1]
        t = (rx * (-ey) - ry * (-ex)) / den; s = (d[0] * ry - d[1] * rx) / den
        if t > 0 and -1e-9 <= s <= 1 + 1e-9: best = t if best is None else max(best, t)
    return best

def smooth_closed(a, it, outward=True):
    a = np.array(a, float); base = a.copy()
    for _ in range(it):
        s = (np.roll(a, 1) + 2 * a + np.roll(a, -1)) / 4
        a = np.maximum(s, base) if outward else s
    return a

def smooth_open(a, it, floor=None):
    a = np.array(a, float); base = a.copy() if floor is None else np.array(floor, float)
    for _ in range(it):
        s = a.copy(); s[1:-1] = (a[:-2] + 2 * a[1:-1] + a[2:]) / 4; a = np.maximum(s, base)
    return a

def sort_elements(o):
    bpy.context.scene.cursor.location = (0.2137, -0.4519, 1.9031)
    sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.sort_elements(type="CURSOR_DISTANCE", elements={"VERT", "EDGE", "FACE"}); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.cursor.location = (0, 0, 0)

def snap_uvs(o):
    for uvl in o.data.uv_layers:
        co = [0.0] * (len(uvl.data) * 2); uvl.data.foreach_get("uv", co)
        uvl.data.foreach_set("uv", [round(c * 65536.0) / 65536.0 for c in co])

def grid_mesh(name, P, closed_u=False, uv=None):
    """P: array (nu, nv, 3) -> quad grid object (optionally closed in u), explicit UVs uv(i, j) -> (u, v)."""
    nu, nv = P.shape[0], P.shape[1]
    verts = [tuple(P[i, j]) for i in range(nu) for j in range(nv)]
    faces = []
    for i in range(nu if closed_u else nu - 1):
        i2 = (i + 1) % nu
        for j in range(nv - 1):
            faces.append((i * nv + j, i2 * nv + j, i2 * nv + j + 1, i * nv + j + 1))
    o = E.mesh_obj(name, verts, faces)
    if uv:
        uvl = o.data.uv_layers.new(name="UVMap")
        for p in o.data.polygons:
            vs = [o.data.loops[li].vertex_index for li in p.loop_indices]
            iis = [v // nv for v in vs]
            wrap = closed_u and (max(iis) - min(iis) > 1)
            for li, v in zip(p.loop_indices, vs):
                i, j = divmod(v, nv)
                if wrap and i == 0: i = nu
                uvl.data[li].uv = uv(i, j)
    return o

def recalc_out(o, center=None):
    sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")

def rbox(name, size, r, segs=2):
    """Rounded box centred at the origin (bevelled cube)."""
    o = E.box(size, (0, 0, 0), name=name)
    md = o.modifiers.new("Bevel", "BEVEL"); md.width = r; md.segments = segs; md.limit_method = "NONE"
    E.apply_all(o); return o

def tube(name, pts, r, mat, seg=6, closed=False):
    prof = [(r * math.cos(2 * math.pi * k / seg), r * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
    nors = []
    for i, p in enumerate(pts):
        t = (pts[(i + 1) % len(pts)] - pts[i - 1]) if closed else (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
        n = t.cross(Vector((0, 0, 1)))
        if n.length < 1e-4: n = t.cross(Vector((1, 0, 0)))
        nors.append(n.normalized())
    o = sweep(name, pts, nors, prof, closed=closed, cap=not closed); E.finish(o, [mat], smooth_angle=70); return o

def ladder_buckle(name, steel, w=0.030, h=0.022, bar=0.0022):
    """Flat steel ladder-lock / tri-glide: rectangular frame + centre bar, built in the local XZ plane (normal -Y)."""
    parts = []
    for (cx, cz, sx, sz) in ((0, h / 2, w, bar * 1.6), (0, -h / 2, w, bar * 1.6), (w / 2, 0, bar * 1.6, h), (-w / 2, 0, bar * 1.6, h), (0, 0.002, w, bar * 1.3)):
        b = E.box((sx, bar * 1.4, sz), (cx, 0, cz), name=name + "Bar"); parts.append(b)
    g = E.join(parts, name); E.finish(g, [steel], bevel=0.0006, segs=1, smooth_angle=40); return g

def place_on(obj, point, normal, up=Vector((0, 0, 1))):
    E.orient(obj, point, normal, up)

def report_dists(objs, refs):
    """Unsigned min distance + parity-inside count of objs' verts against each named reference union."""
    out = {}
    P = []
    for o in objs: P += [o.matrix_world @ v.co for v in o.data.vertices]
    for k, u in refs.items():
        md = 9.0; ins = 0
        for p in P:
            d = u.dist(p); md = min(md, d)
            if d < 0.01 and u.inside(p): ins += 1
        out[k] = {"min_m": round(md, 4), "verts_inside": ins}
    return out

def mats_t1():
    canvas, web, steel = G1.mat("t1_canvas"), G1.mat("t1_webbing"), G1.mat("t1_steel")
    dec = E.pbr("T1_Decals", "t1_decals", 0.6)
    return canvas, web, steel, dec

def finish_piece(obj, rig, rigid_bone=None, weight_src=None, allowed=None, smooth=6):
    if rigid_bone: E.rigid_weights(obj, rigid_bone)
    else: E.transfer_weights(obj, weight_src, allowed, smooth=smooth)
    E.bind(obj, rig, None)
    sort_elements(obj)
    lod = E.make_lod1(obj, E.LOD1_RATIO); lod.parent = rig
    sort_elements(lod); snap_uvs(lod)
    return lod

def scene_base(tier):
    E.reset()
    E.OUT = os.path.join(GEAR, tier); E.TEX = os.path.join(E.OUT, "textures")
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    hair = bpy.data.objects["hair_short02_v1"]
    eyes = [bpy.data.objects[n] for n in ("eye_brown_v1", "brow_001_v1")]
    return rig, body, hair, eyes

def body_dom(body):
    g = {x.index: x.name for x in body.vertex_groups}
    return [g[max(v.groups, key=lambda q: q.weight).group] if v.groups else "" for v in body.data.vertices]

# ================================================================== FACE COVER (T1: Cloth Wrap)
AYF = -0.035
HEM_LIFT = float(os.environ.get('HEM_LIFT', '0.018'))
def face_cover(tier):
    sp = TIERS[tier]; mesh_name = sp["names"]["face_cover"]
    rig, body, hair, eyes = scene_base(tier)
    refs = load_refs(os.path.join(E.OUT, "gear_helmet_%s.gltf" % tier), {sp["helmet"]})
    refs.update(load_refs(os.path.join(E.OUT, "gear_visor_%s.gltf" % tier), {sp["visor"]}))
    refs.update(load_refs(os.path.join(E.OUT, "gear_body_armor_%s.gltf" % tier), {sp["vest"]}))
    shirt = E.outfit_shirt()
    canvas, web, steel, dec = mats_t1()
    dom = body_dom(body)
    BV, _ = world_pts(body)
    face_pts = [p for p, d in zip(BV, dom) if d in ("head", "neck_01") and p.z > 1.26]
    HV, _ = world_pts(hair)
    helm = refs["REF_" + sp["helmet"]] if ("REF_" + sp["helmet"]) in refs else refs[sp["helmet"]]
    HMV, _ = world_pts(helm)
    SV, _ = world_pts(shirt); VV, _ = world_pts(refs[sp["vest"]])
    # Required radius sources: (points, clearance)
    srcs = [(face_pts, 0.0040), (HV, 0.0030), ([p for p in HMV if p.z < 1.47], 0.0035),
            ([p for p in SV if p.z > 1.27], 0.0040), ([p for p in VV if p.z > 1.27], 0.0040)]
    NT, NZ = 48, 10
    TH = np.linspace(-math.pi, math.pi, NT, endpoint=False) + math.pi / NT   # no column exactly at the back seam
    a = np.degrees(np.abs(TH))
    def smooth01(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)
    zt = np.where(a <= 90, 1.424 - (1.424 - 1.393) * smooth01(a / 90), 1.393 + 0.004 * smooth01((a - 90) / 90))
    zb = np.where(a <= 90, 1.300 + (1.368 - 1.300) * (a / 90) ** 1.35, 1.368 + 0.002 * smooth01((a - 90) / 90))
    # T1-fix pass: the repaired vest keeps its full-width shoulder strap, so the rig strap, pad and satchel strap stack
    # (to z ~1.355) passes the wrap's front hem at 50-70 deg off the centre line: lift the hem there (up to 18 mm) so it
    # ends above the stack instead of kissing it.
    zb = zb + HEM_LIFT * smooth01(1 - np.abs(a - 60.0) / 24.0)
    V = np.linspace(0, 1, NZ + 1)
    Z = zb[:, None] + V[None, :] * (zt - zb)[:, None]
    REQ = np.zeros_like(Z)
    for pts, clr in srcs:
        if not pts: continue
        P = np.array([tuple(p) for p in pts])
        t = np.arctan2(P[:, 0], -(P[:, 1] - AYF)); r = np.hypot(P[:, 0], P[:, 1] - AYF); z = P[:, 2]
        for i in range(NT):
            dt = np.angle(np.exp(1j * (t - TH[i])))
            m = np.abs(dt) * r < 0.010
            if not m.any(): continue
            rr, zz = r[m], z[m]
            for j in range(NZ + 1):
                mm = np.abs(zz - Z[i, j]) < 0.009
                if mm.any(): REQ[i, j] = max(REQ[i, j], rr[mm].max() + clr)
    # Cloth hangs: going down a column it may only tuck in at 0.45 m per m of drop (chin -> drape, nape).
    R = REQ.copy()
    for i in range(NT):
        for j in range(NZ - 1, -1, -1):
            R[i, j] = max(R[i, j], R[i, j + 1] - 0.45 * (Z[i, j + 1] - Z[i, j]))
    # Pulled taut: per row, the convex hull of the required ring (cloth bridges nose -> cheeks -> ears).
    for j in range(NZ + 1):
        ring = [(R[i, j] * math.sin(TH[i]), AYF - R[i, j] * math.cos(TH[i])) for i in range(NT) if R[i, j] > 0]
        poly = hull2d([(round(x, 6), round(y, 6)) for x, y in ring])
        for i in range(NT):
            d = (math.sin(TH[i]), -math.cos(TH[i]))
            t = ray_poly((0.0, AYF), d, poly)
            if t is not None: R[i, j] = max(R[i, j], t)
    for i in range(NT): R[i] = smooth_open(R[i], 3)
    for j in range(NZ + 1): R[:, j] = smooth_closed(R[:, j], 2)
    # Soft folds running back to the knot (outward only), strongest mid-band.
    fold = 0.0017 * ((0.5 + 0.5 * np.cos(TH * 11)) * smooth01((a - 40) / 50))[:, None] * np.sin(np.pi * V)[None, :]
    R = R + fold
    P3 = np.zeros((NT, NZ + 1, 3))
    for i in range(NT):
        for j in range(NZ + 1):
            P3[i, j] = (R[i, j] * math.sin(TH[i]), AYF - R[i, j] * math.cos(TH[i]), Z[i, j])
    circ = 2 * math.pi * 0.095; tile = 0.25          # dyed cotton wrap: the T1 webbing set at a cloth scale
    wrap = grid_mesh("Wrap", P3, closed_u=True, uv=lambda i, j: (i / NT * circ / tile, (Z[i % NT, j] - 1.25) / tile))
    E.set_mats(wrap, [web]); recalc_out(wrap)
    # outward = away from the axis
    pc = wrap.data.polygons[len(wrap.data.polygons) // 2]
    if pc.normal.dot((pc.center - Vector((0, AYF, pc.center.z))).normalized()) < 0:
        sel(wrap); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode="OBJECT")
    so = wrap.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0022; so.offset = 1.0; so.use_even_offset = True; so.use_rim = True
    E.apply_all(wrap); E.finish(wrap, None, uv=False, smooth_angle=60)
    parts = [wrap]
    ws = Surf(wrap)
    # Rolled hems along the top and bottom edges (webbing-tone cotton tape).
    for nm, j in (("HemTop", NZ), ("HemBot", 0)):
        path = [Vector(tuple(P3[i, j])) for i in range(NT)]
        path = [p + (p - Vector((0, AYF, p.z))).normalized() * 0.0012 for p in path]
        parts.append(tube(nm, path, 0.0017, canvas, seg=4, closed=True))
    # Knot + two short tails at the nape (back centre).
    ib = int(np.argmin(np.abs(np.abs(TH) - math.pi)))
    zk = float((Z[ib, 0] + Z[ib, NZ]) / 2); rk = float(R[ib, NZ // 2]) + 0.0022 + 0.0105
    kc = Vector((0.0, AYF + rk, zk))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=7, radius=1.0, location=kc)
    kn = bpy.context.active_object; kn.name = "Knot"; kn.scale = (0.018, 0.010, 0.013); E.apply_all(kn)
    E.finish(kn, [web], smooth_angle=80); parts.append(kn)
    for s in (-1, 1):
        pts = []; nors = []
        for k in range(9):
            t = k / 8
            p = kc + Vector((s * (0.006 + 0.020 * t), 0.004 + 0.010 * t + 0.010 * t * t, -0.004 - 0.044 * t))
            pts.append(p); nors.append(Vector((s * 0.25, 1, 0.15)).normalized())
        w0, w1 = 0.024, 0.016
        prof = [(0, -0.5), (0.0018, -0.45), (0.0018, 0.45), (0, 0.5)]
        verts = []; faces = []
        n = len(pts)
        for i, p in enumerate(pts):
            tt = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            nn = (nors[i] - tt * nors[i].dot(tt)).normalized(); uu = tt.cross(nn).normalized()
            w = w0 + (w1 - w0) * i / (n - 1)
            for (pa, pb) in prof: verts.append(p + nn * pa + uu * pb * w)
        k = len(prof)
        for i in range(n - 1):
            for q in range(k):
                r_ = (q + 1) % k; faces.append((i * k + q, i * k + r_, (i + 1) * k + r_, (i + 1) * k + q))
        faces.append(tuple(range(k))[::-1]); faces.append(tuple((n - 1) * k + q for q in range(k)))
        tl = E.mesh_obj("Tail", verts, faces); E.finish(tl, [web], smooth_angle=60); parts.append(tl)
    # Filter cartridge sewn in at the mouth: tin canister, perforated end, webbing binding ring.
    zc = 1.366; ic = int(np.argmin(np.abs(TH)))
    loc, nor = ws.ray(Vector((0, -0.6, zc)), Vector((0, 1, 0)))
    nor = Vector((0, nor.y, nor.z * 0.5)).normalized()
    can = E.cyl(0.019, 0.017, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=20, name="Cartridge")
    E.finish(can, [steel], bevel=0.0018, segs=2, smooth_angle=40); place_on(can, loc + nor * 0.0075, nor)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.0195, minor_radius=0.0032, major_segments=20, minor_segments=5, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
    ring = bpy.context.active_object; ring.name = "CartridgeBinding"; E.finish(ring, [canvas], smooth_angle=70); place_on(ring, loc + nor * 0.0018, nor)
    end = E.cyl(0.0145, 0.002, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=20, name="CartridgeGrille")
    E.finish(end, [steel], bevel=0.0006, segs=1); place_on(end, loc + nor * 0.0165, nor)
    parts += [can, ring, end]
    holes = []
    for k in range(7):
        if k == 0: off = Vector((0, 0, 0))
        else:
            ang = 2 * math.pi * (k - 1) / 6; off = Vector((0.0085 * math.cos(ang), 0, 0.0085 * math.sin(ang)))
        h = E.cyl(0.0022, 0.0016, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=8, name="Vent")
        h.location = off; E.apply_all(h); holes.append(h)
    hg = E.join(holes, "Vents"); E.finish(hg, [web], smooth_angle=30); place_on(hg, loc + nor * 0.0180, nor); parts.append(hg)
    obj = E.join(parts, mesh_name); E.merge_duplicate_slots(obj)
    sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = obj.modifiers.new("Tri", "TRIANGULATE"); sel(obj); bpy.ops.object.modifier_apply(modifier="Tri")
    rep = {"name": "Cloth Wrap", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials]}
    face_u = U([body], keep=lambda p: p.z > 1.25); eye_u = U(eyes); hair_u = U([hair]); helm_u = U([helm]); vis_u = U([refs[sp["visor"]]])
    rep["rest_fit"] = report_dists([obj], {"skin": face_u, "eyes_brows": eye_u, "hair": hair_u, "helmet": helm_u, "visor": vis_u,
                                            "shirt": U([shirt]), "vest": U([refs[sp["vest"]]])})
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_") or o is shirt: bpy.data.objects.remove(o)
    lod = finish_piece(obj, rig, rigid_bone="head")
    rep["lod1_tris"] = tris(lod); rep["bones"] = ["head"]
    rep.update(E.export("gear_face_cover_%s" % tier, [obj, lod], rig))
    return rep

# ================================================================== HEADSET (T1: Earmuff Set)
AYH = -0.020
def ellipse(c, ry, rz, n, xs):
    return [Vector((xs, c.y + ry * math.cos(2 * math.pi * k / n), c.z + rz * math.sin(2 * math.pi * k / n))) for k in range(n)]

def headset(tier):
    sp = TIERS[tier]; mesh_name = sp["names"]["headset"]
    rig, body, hair, eyes = scene_base(tier)
    refs = load_refs(os.path.join(E.OUT, "gear_helmet_%s.gltf" % tier), {sp["helmet"]})
    refs.update(load_refs(os.path.join(E.OUT, "gear_visor_%s.gltf" % tier), {sp["visor"]}))
    refs.update(load_refs(os.path.join(E.OUT, "gear_face_cover_%s.gltf" % tier), {sp["names"]["face_cover"]}))
    refs.update(load_refs(os.path.join(E.OUT, "gear_body_armor_%s.gltf" % tier), {sp["vest"]}))
    canvas, web, steel, dec = mats_t1()
    dom = body_dom(body); BV, _ = world_pts(body)
    head_pts = [p for p, d in zip(BV, dom) if d in ("head", "neck_01")]
    HV, _ = world_pts(hair); HMV, _ = world_pts(refs[sp["helmet"]]); FCV, _ = world_pts(refs[sp["names"]["face_cover"]])
    OBS = np.array([tuple(p) for p in head_pts + HV + HMV + FCV]); HELM = np.array([tuple(p) for p in HMV])
    BODYF = np.array([tuple(p) for p in head_pts + HV + FCV])
    parts = []; info = {}
    YC, RY, RZ = -0.040, 0.035, 0.029
    CUSH, SHELL = 0.012, 0.021
    starts = {}
    for s in (1, -1):
        def xin_at(zc, pts, infl=0.004):
            m = (((pts[:, 1] - YC) / (RY + infl)) ** 2 + ((pts[:, 2] - zc) / (RZ + infl)) ** 2 <= 1) & (s * pts[:, 0] > 0.02)
            return float((s * pts[m, 0]).max()) + 0.003 if m.any() else 0.0
        # Highest cup (<= ear centre) whose footprint only meets the thin chin strap of the helmet, not its rim:
        # the helmet (chin strap ~4 mm proud of the ear) may lift the cushion by at most 7.5 mm.
        best = None
        for yc in (-0.040, -0.036, -0.032, -0.028):
            YC = yc
            for k in range(45):
                z = 1.436 - 0.001 * k
                xb = xin_at(z, BODYF); xh = xin_at(z, HELM)
                if xh - xb < 0.0075:
                    if best is None or z > best[1] + 1e-9: best = (yc, z)
                    break
        if best is None: raise RuntimeError("no helmet-clear cup height")
        YC, zc = best
        xin = max(xin_at(zc, BODYF), xin_at(zc, HELM)); C = Vector((0, YC, zc)); info["cup_%s" % ("l" if s > 0 else "r")] = {"zc": round(zc, 4), "yc": YC, "x_inner": round(s * xin, 4)}
        ax = Vector((s, 0, 0))
        # Cushion ring (cotton over padding).
        path = ellipse(C, RY - 0.0065, RZ - 0.0065, 28, s * xin)
        cu = sweep("Cushion", path, [ax] * len(path), rrect(CUSH, 0.013, 0.0045, 1), closed=True, cap=False)
        E.finish(cu, [web], smooth_angle=75); parts.append(cu)
        # Domed canvas-covered cup shell.
        K, NS = 6, 28; a0 = xin + CUSH - 0.003
        rings = []
        for k in range(K):
            t = k / K; sc = (1 - t ** 2.6) ** (1 / 2.6)
            rings.append([Vector((s * (a0 + SHELL * t), C.y + RY * sc * math.cos(2 * math.pi * q / NS), C.z + RZ * sc * math.sin(2 * math.pi * q / NS))) for q in range(NS)])
        verts = [v for r_ in rings for v in r_] + [Vector((s * (a0 + SHELL), C.y, C.z))]
        faces = []
        for k in range(K - 1):
            for q in range(NS):
                faces.append((k * NS + q, k * NS + (q + 1) % NS, (k + 1) * NS + (q + 1) % NS, (k + 1) * NS + q))
        ci = len(verts) - 1
        for q in range(NS): faces.append(((K - 1) * NS + q, (K - 1) * NS + (q + 1) % NS, ci))
        faces.append(tuple(range(NS))[::-1])
        sh = E.mesh_obj("CupShell", [tuple(v) for v in verts], faces); recalc_out(sh)
        E.finish(sh, [canvas], smooth_angle=50); parts.append(sh)
        # Steel rim ring where the cup meets the cushion.
        parts.append(tube("CupRim", ellipse(C, RY + 0.0004, RZ + 0.0004, 28, s * (a0 + 0.0015)), 0.0022, steel, seg=5, closed=True))
        # Hub + yoke (flat steel bar from the hub over the dome to the rear rim).
        hub = E.cyl(0.0085, 0.004, (0, 0, 0), rot=(0, math.pi / 2, 0), verts=16, name="Hub")
        E.finish(hub, [steel], bevel=0.0012, segs=2); hub.location = (s * (a0 + SHELL + 0.0015), C.y, C.z); E.apply_all(hub); parts.append(hub)
        yp = []
        for k in range(10):
            rho = k / 9 * 0.98; y = C.y + RY * rho
            yp.append(Vector((s * (a0 + SHELL * (1 - rho ** 2.6) ** (1 / 2.6) + s * 0.0016 * s), y, C.z - 0.003)))
        yp = [Vector((p.x if s > 0 else p.x, p.y, p.z)) for p in yp]
        p_end = Vector((s * (a0 + 0.004), C.y + RY + 0.0045, C.z - 0.006)); yp.append(p_end)
        yn = [Vector((s, 0, 0))] * len(yp)
        yk = sweep("Yoke", yp, yn, rrect(0.0024, 0.0085, 0.0010, 1)); E.finish(yk, [steel], smooth_angle=45); parts.append(yk)
        starts[s] = p_end
    # Neckband: steel spring wire from the left yoke round the back of the head (above the wrap knot,
    # under the cap rim) to the right yoke, lifted 7 mm off head / hair / helmet / face cover.
    ph0 = math.atan2(starts[1].x, -(starts[1].y - AYH)); r0 = math.hypot(starts[1].x, starts[1].y - AYH)
    NB = 64; PH = np.linspace(ph0, 2 * math.pi - ph0, NB)
    zb_back = 1.412
    def ease(x): x = min(max(x, 0.0), 1.0); return x * x * (3 - 2 * x)
    Zp = np.array([starts[1].z + (zb_back - starts[1].z) * ease(1 - abs(ph - math.pi) / (math.pi - ph0)) for ph in PH])
    t_o = np.arctan2(OBS[:, 0], -(OBS[:, 1] - AYH)); r_o = np.hypot(OBS[:, 0], OBS[:, 1] - AYH)
    REQ = np.zeros(NB)
    for i, ph in enumerate(PH):
        dt = np.angle(np.exp(1j * (t_o - ph))); m = (np.abs(dt) * r_o < 0.009) & (np.abs(OBS[:, 2] - Zp[i]) < 0.009)
        if m.any(): REQ[i] = r_o[m].max() + 0.0075
    base = REQ.copy(); base[0] = base[-1] = r0
    Rb = np.maximum(REQ, 0)
    Rb[0] = Rb[-1] = r0
    # From the yoke the band runs straight back before curving in (no kink at the cup).
    for i in range(1, NB - 1):
        w = ease(1 - min(i, NB - 1 - i) / 6.0)
        Rb[i] = max(Rb[i], r0 * w + Rb[i] * (1 - w))
    Rb = smooth_open(Rb, 12, floor=np.maximum(REQ, 0)); Rb[0] = Rb[-1] = r0
    bp = [Vector((Rb[i] * math.sin(PH[i]), AYH - Rb[i] * math.cos(PH[i]), Zp[i])) for i in range(NB)]
    bp[0] = starts[1]; bp[-1] = starts[-1]
    parts.append(tube("Neckband", bp, 0.0028, steel, seg=7))
    # Padded neck sleeve over the middle of the band; steel sliders at the size adjusters.
    mid = [p for p, ph in zip(bp, PH) if abs(ph - math.pi) < 0.95]
    parts.append(tube("NeckPad", mid, 0.0060, canvas, seg=8))
    for side in (0, 1):
        i = 9 if side == 0 else NB - 10
        p = bp[i]; tng = (bp[i + 1] - bp[i - 1]).normalized(); nrm = (p - Vector((0, AYH, p.z))).normalized()
        b = rbox("Slider", (0.0075, 0.012, 0.0095), 0.0018); E.finish(b, [steel], smooth_angle=40)
        place_on(b, p + nrm * 0.0, nrm, up=Vector((0, 0, 1)).cross(tng).cross(nrm) if False else Vector((0, 0, 1)))
        parts.append(b)
    obj = E.join(parts, mesh_name); E.merge_duplicate_slots(obj)
    sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = obj.modifiers.new("Tri", "TRIANGULATE"); sel(obj); bpy.ops.object.modifier_apply(modifier="Tri")
    rep = {"name": "Earmuff Set", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials], "cups": info,
           "band_back_z": zb_back}
    rep["rest_fit"] = report_dists([obj], {"skin": U([body], keep=lambda p: p.z > 1.25), "eyes_brows": U(eyes), "hair": U([hair]),
                                            "helmet": U([refs[sp["helmet"]]]), "visor": U([refs[sp["visor"]]]),
                                            "face_cover": U([refs[sp["names"]["face_cover"]]]), "vest": U([refs[sp["vest"]]])})
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_"): bpy.data.objects.remove(o)
    lod = finish_piece(obj, rig, rigid_bone="head")
    rep["lod1_tris"] = tris(lod); rep["bones"] = ["head"]
    rep.update(E.export("gear_headset_%s" % tier, [obj, lod], rig))
    return rep

# ================================================================== TORSO helpers (rig + pack)
def torso_refs(tier, sp, extra=()):
    rig, body, hair, eyes = scene_base(tier)
    refs = load_refs(os.path.join(E.OUT, "gear_body_armor_%s.gltf" % tier), {sp["vest"]})
    for fn, names in extra: refs.update(load_refs(os.path.join(E.OUT, fn), names))
    shirt = E.outfit_shirt()
    tproxy = E.proxy_from([body], "TorsoProxy", keep=lambda c: 0.85 < c.z < 1.37 and abs(c.x) < 0.165)
    sproxy = E.proxy_from([shirt], "ShirtProxy", keep=lambda c: abs(c.x) < 0.165)
    return rig, body, hair, eyes, refs, shirt, tproxy, sproxy

def outer_hit(u, origin, d):
    """Outermost hit of a ray coming from far outside along d (unit) towards origin."""
    loc, nor = u.ray(origin + d * 0.5, -d)
    return loc

def push_clear(obj, u, n, clr):
    """Translate obj along n until every vertex is >= clr above the union surface below it (along -n)."""
    worst = 0.0
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        loc, nor = u.ray(p + n * 0.15, -n)
        if loc is None: continue
        gap = (p - loc).dot(n)
        worst = max(worst, clr - gap)
    if worst > 0:
        obj.location += n * worst; E.apply_all(obj)
    return worst

def strap_over(name, u, xs, c_y, c_z, b0, b1, nb, width, thick, mat, clr=0.0015, zmin=None, lat=(-0.026, -0.019, -0.010, 0.0, 0.010, 0.019, 0.026), seg=1, verts=None):
    """Webbing strap in the sagittal plane x = xs, laid over union u from angle b0 to b1 (deg; 0 = front
    horizontal, 90 = up, 180 = back). Returns (obj, path, dirs)."""
    C = Vector((xs, c_y, c_z)); pts = []; dirs = []; rr = []
    F = 4; fine = []                       # 4x angular oversampling, max-pooled: no missed binding crests
    for k in range(nb * F + 1):
        b = math.radians(b0 + (b1 - b0) * k / (nb * F)); d = Vector((0, -math.cos(b), math.sin(b)))
        best = None
        for l in lat:
            o = C + Vector((l, 0, 0))
            loc = outer_hit(u, o, d)
            if loc is None: continue
            r = (loc - o).dot(d); best = r if best is None else max(best, r)
        fine.append(best)
    known = [r for r in fine if r is not None]
    fine = [r if r is not None else min(known) for r in fine]
    for k in range(nb + 1):
        b = math.radians(b0 + (b1 - b0) * k / nb); dirs.append(Vector((0, -math.cos(b), math.sin(b))))
        rr.append(max(fine[max(0, k * F - F):k * F + F + 1]))
    req = np.array(rr) + clr
    if verts is not None:                   # vertex-driven pass: no crest/edge vertex of the garment may sit inside the strap
        vv = [v for v in verts if abs(v.x - xs) < width / 2 + 0.004]
        for k, d in enumerate(dirs):
            for v in vv:
                w = v - C; r = w.dot(d)
                if r > 0 and (w - d * r).length < 0.010: req[k] = max(req[k], r + clr + thick * 0.5)
    rr = req.copy()
    for _ in range(6):                      # upper-envelope smoothing: never dips under the requirement
        rr = np.maximum(smooth_open(rr, 3), req)
    rr = smooth_open(rr, 1) + 0.0006
    pts = [C + d * r for d, r in zip(dirs, rr)]
    if zmin is not None:
        keep = [i for i, p in enumerate(pts) if p.z >= zmin]
        i0, i1 = keep[0], keep[-1]
        pts, dirs = pts[i0:i1 + 1], dirs[i0:i1 + 1]
    o = sweep(name, pts, dirs, rrect(thick, width, min(thick, width) * 0.4, seg)); E.finish(o, [mat], smooth_angle=60)
    return o, pts, dirs

def layer_proxy(body):
    """Torso skin below the jaw (z < 1.31, |x| < 0.17): outward reference for the layer test, so points on the
    shoulder top look up, not down from the chin."""
    return E.proxy_from([body], "LayerProxy", keep=lambda c: 0.85 < c.z < 1.31 and abs(c.x) < 0.17)

def layer_under(obj, under, bsurf, maxd=0.03):
    """Verts of obj that the garment `under` covers: a ray from the vertex outward along the skin normal
    (nearest ProofBody point) hits `under` within maxd. 0 = obj lies entirely on top."""
    n = 0
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        loc, nor = bsurf.nearest(p)
        d = (p - loc).normalized() if (p - loc).length > 1e-6 else nor
        hit, hn = under.ray(p + d * 0.0005, d)
        if hit is not None and (hit - p).length < maxd: n += 1
    return n

# ================================================================== RIG (T1: Strap Rig)
def tactical_rig(tier):
    sp = TIERS[tier]; mesh_name = sp["names"]["tactical_rig"]
    rig, body, hair, eyes, refs, shirt, tproxy, sproxy = torso_refs(tier, sp)
    vest = refs[sp["vest"]]
    canvas, web, steel, dec = mats_t1()
    TU = U([vest, sproxy, tproxy])
    parts = []
    # Belly band round the vest (above the vest's cinch-strap buckles, below the arm-hole scoop).
    BZ0, BZ1 = 1.006, 1.044; BZC = (BZ0 + BZ1) / 2; NA = 96; CY = -0.012
    al = np.linspace(0, 2 * math.pi, NA, endpoint=False)
    # At the flanks (under the arms) the band narrows and drops: 38 mm -> 24 mm, top edge 1.044 -> 1.022, so the
    # swinging upper arm clears it (the arms hang abducted, lower = further out).
    def flank(a):
        t = min(max((abs(math.sin(a)) - 0.55) / 0.35, 0.0), 1.0); return t * t * (3 - 2 * t)
    zb = np.array([BZ0 - 0.008 * flank(a) for a in al]); zt = np.array([BZ1 - 0.022 * flank(a) for a in al])
    rb = np.zeros(NA)
    for i, a in enumerate(al):
        d = Vector((math.sin(a), -math.cos(a), 0)); best = 0.0
        for z in np.linspace(zb[i], zt[i], 6):
            loc = outer_hit(TU, Vector((0, CY, z)), d)
            if loc is not None: best = max(best, (loc - Vector((0, CY, z))).dot(d))
        rb[i] = best + 0.0030          # 3 mm: margin for skinning differences where the vest flares
    rb = smooth_closed(rb, 3)
    prof = rrect(0.0032, 1.0, 0.0012, 2)          # u in [-0.5, 0.5] -> scaled per angle (corners re-rounded below)
    rows = []
    for i, a in enumerate(al):
        d = Vector((math.sin(a), -math.cos(a), 0)); h = zt[i] - zb[i]; zc = (zt[i] + zb[i]) / 2
        base = Vector((rb[i] * math.sin(a), CY - rb[i] * math.cos(a), zc)); row = []
        for (n, u) in rrect(0.0032, h, 0.0012, 2):
            row.append(tuple(base + d * n + Vector((0, 0, u))))
        row.append(row[0]); rows.append(row)
    band = grid_mesh("Band", np.array(rows), closed_u=True)
    bm = bmesh.new(); bm.from_mesh(band.data); bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6); bm.to_mesh(band.data); bm.free()
    recalc_out(band); E.finish(band, [web], smooth_angle=60)
    bpath = [Vector((rb[i] * math.sin(a), CY - rb[i] * math.cos(a), BZC)) for i, a in enumerate(al)]
    bn = [Vector((math.sin(a), -math.cos(a), 0)) for a in al]
    parts.append(band)
    fb = ladder_buckle("BandBuckle", steel, w=0.046, h=0.030); place_on(fb, bpath[0] + bn[0] * 0.0045, bn[0]); parts.append(fb)
    # Shoulder straps (H harness) from the band front, over the shoulder, down the back to the band.
    straps = {}
    for s in (1, -1):
        xs = s * 0.081
        st, pts, dirs = strap_over("ShoulderStrap", TU, xs, -0.008, 1.13, -62, 242, 120, 0.030, 0.0030, web, clr=0.0022, zmin=BZ1 + 0.002, seg=2)
        parts.append(st); straps[s] = (st, pts, dirs)
        # Shoulder pad: canvas sleeve over the strap on the shoulder top.
        idx = [i for i, p in enumerate(pts) if p.z > 1.29]
        if len(idx) > 3:
            pp = [pts[i] for i in idx]; dd = [dirs[i] for i in idx]
            pad = sweep("ShoulderPad", pp, dd, [(0.0, -0.019), (0.0045, -0.018), (0.0068, -0.010), (0.0072, 0.0), (0.0068, 0.010), (0.0045, 0.018), (0.0, 0.019)])
            E.finish(pad, [canvas], smooth_angle=60); parts.append(pad)
        # Front adjuster (ladder lock) + loose tail; tri-glide where each end meets the band.
        fi = min(range(len(pts)), key=lambda i: abs(pts[i].z - 1.175) + (0 if pts[i].y < 0 else 1))
        tg = (pts[fi + 1] - pts[fi - 1]).normalized()
        lb = ladder_buckle("Adjuster", steel, w=0.038, h=0.024); place_on(lb, pts[fi] + dirs[fi] * 0.0045, dirs[fi], up=tg); parts.append(lb)
        tail = [pts[fi] + dirs[fi] * 0.0055 + (pts[fi - k] - pts[fi]) for k in range(0, 9)]
        tl = sweep("StrapTail", tail, [dirs[fi - k] for k in range(9)], rrect(0.0026, 0.028, 0.001, 1)); E.finish(tl, [web], smooth_angle=60); parts.append(tl)
        # Steel D-ring on the upper chest + two webbing keepers on each strap.
        di = min(range(len(pts)), key=lambda i: abs(pts[i].z - 1.255) + (0 if pts[i].y < 0 else 1))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.012, minor_radius=0.0022, major_segments=16, minor_segments=6, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
        dr = bpy.context.active_object; dr.name = "DRing"; dr.scale = (1.0, 1.0, 0.8); E.finish(dr, [steel])
        place_on(dr, pts[di] + dirs[di] * 0.0052, dirs[di], up=(pts[di + 1] - pts[di - 1]).normalized()); parts.append(dr)
        for kz in (1.12, 1.215):
            ki = min(range(len(pts)), key=lambda i: abs(pts[i].z - kz) + (0 if pts[i].y < 0 else 1))
            kp = [pts[i] + dirs[i] * 0.0 for i in range(ki - 1, ki + 2)]
            kpr = [(0.0, -0.0175), (0.0058, -0.0175), (0.0058, 0.0175), (0.0, 0.0175)]
            kk = sweep("Keeper", kp, [dirs[i] for i in range(ki - 1, ki + 2)], kpr); E.finish(kk, [web], bevel=0.0007, segs=1, smooth_angle=40); parts.append(kk)
        for end in (0, len(pts) - 1):
            g = ladder_buckle("BandGlide", steel, w=0.036, h=0.014, bar=0.002)
            p = pts[end]; nrm = dirs[end]; nrm = Vector((nrm.x, nrm.y, 0)).normalized()
            place_on(g, Vector((p.x, p.y, BZ1 + 0.003)) + nrm * 0.0042, nrm); parts.append(g)
    # Back yoke between the straps (over them at the ends).
    TU2 = U([vest, sproxy, tproxy, straps[1][0], straps[-1][0]])
    yp = []; yn = []
    for k in range(25):
        x = -0.098 + 0.196 * k / 24
        best = None
        for dz in (-0.011, 0.0, 0.011):
            loc = outer_hit(TU2, Vector((x, 0.0, 1.19 + dz)), Vector((0, 1, 0)))
            if loc is not None: best = loc.y if best is None else max(best, loc.y)
        yp.append(best); yn.append(Vector((0, 1, 0)))
    yv = smooth_open(np.array(yp) + 0.0015, 3)
    ypath = [Vector((-0.098 + 0.196 * k / 24, yv[k], 1.19)) for k in range(25)]
    yk = sweep("BackYoke", ypath, yn, rrect(0.0030, 0.026, 0.0011, 1)); E.finish(yk, [web], smooth_angle=60); parts.append(yk)
    # Pouches (= rig cells): canvas, lid flap with steel snap, elastic band, stitched belt loop.
    TU3 = U([vest, sproxy, tproxy, band])
    ncell = sp["rig_cells"]; xs_list = {2: (-0.064, 0.064)}[ncell]
    W, D, H = 0.066, 0.030, 0.080
    for i, xp in enumerate(xs_list):
        zt = BZ1 + 0.004
        loc = outer_hit(TU3, Vector((xp, CY, zt - H / 2)), Vector((0, -1, 0)))
        _, nor, _ = TU3.nearest(loc)
        n = Vector((nor.x, nor.y, 0)).normalized(); n = (n + Vector((0, -1, 0))).normalized()
        pb = [rbox("PouchBody", (W, D, H), 0.0065, 2)]
        pb[0].location = (0, -D / 2, -H / 2); E.apply_all(pb[0])
        lid = rbox("PouchLid", (W + 0.004, D + 0.006, 0.006), 0.0025, 1); lid.location = (0, -D / 2 - 0.001, 0.001); E.apply_all(lid)
        lip = rbox("PouchLip", (W + 0.004, 0.005, 0.030), 0.002, 1); lip.location = (0, -D - 0.0035, -0.013); E.apply_all(lip)
        sn = E.cyl(0.0052, 0.003, (0, -D - 0.0065, -0.020), rot=(math.pi / 2, 0, 0), verts=14, name="Snap")
        el = rbox("Elastic", (W + 0.001, 0.003, 0.012), 0.001, 1); el.location = (0, -D - 0.0008, -0.052); E.apply_all(el)
        E.finish(pb[0], [canvas], smooth_angle=40); E.finish(lid, [canvas], smooth_angle=40); E.finish(lip, [canvas], smooth_angle=40)
        E.finish(sn, [steel], bevel=0.0008, segs=1); E.finish(el, [web], smooth_angle=40)
        pouch = E.join(pb + [lid, lip, sn, el], "Pouch%d" % i)
        place_on(pouch, Vector((xp, loc.y, zt)), n)
        push_clear(pouch, TU3, n, 0.0015); parts.append(pouch)
    obj = E.join(parts, mesh_name); E.merge_duplicate_slots(obj)
    sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = obj.modifiers.new("Tri", "TRIANGULATE"); sel(obj); bpy.ops.object.modifier_apply(modifier="Tri")
    rep = {"name": "Strap Rig", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials], "pouches": ncell}
    rep["rest_fit"] = report_dists([obj], {"skin": U([body]), "shirt": U([shirt]), "vest": U([vest])})
    lp = layer_proxy(body); LS = Surf(lp)
    rep["verts_under_vest_ray"] = layer_under(obj, U([vest]), LS)
    lod = finish_piece(obj, rig, weight_src=vest, allowed=TORSO_BONES, smooth=8)
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_") or o in (shirt, tproxy, sproxy, lp): bpy.data.objects.remove(o)
    rep["lod1_tris"] = tris(lod); rep["bones"] = sorted(g.name for g in obj.vertex_groups)
    rep.update(E.export("gear_tactical_rig_%s" % tier, [obj, lod], rig))
    return rep


# ================================================================== BACKPACK (T1: Satchel)
def height_field(u, xs, zs, clr):
    """Outermost +Y (back) surface of union u on an (x, z) grid, dilated and envelope-smoothed (+clr)."""
    F = np.full((len(xs), len(zs)), np.nan)
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            loc = outer_hit(u, Vector((x, 0.0, z)), Vector((0, 1, 0)))
            if loc is not None: F[i, j] = loc.y
    F = np.where(np.isnan(F), np.nanmin(F), F)
    R = F.copy()                                     # dilate +-2 cells (bridges strap edges / buckles)
    for di in range(-2, 3):
        for dj in range(-2, 3):
            R = np.maximum(R, np.roll(np.roll(F, di, 0), dj, 1))
    req = R.copy(); G = req.copy()
    for _ in range(10):
        S = G.copy()
        S[1:-1, :] = (G[:-2, :] + 2 * G[1:-1, :] + G[2:, :]) / 4
        S[:, 1:-1] = (S[:, :-2] + 2 * S[:, 1:-1] + S[:, 2:]) / 4
        G = np.maximum(S, req)
    return G + clr

def field_eval(G, xs, zs, x, z):
    fx = min(max((x - xs[0]) / (xs[1] - xs[0]), 0), len(xs) - 1.001); fz = min(max((z - zs[0]) / (zs[1] - zs[0]), 0), len(zs) - 1.001)
    i, j = int(fx), int(fz); a, b = fx - i, fz - j
    return (G[i, j] * (1 - a) * (1 - b) + G[i + 1, j] * a * (1 - b) + G[i, j + 1] * (1 - a) * b + G[i + 1, j + 1] * a * b)

def bend(obj, G, xs, zs):
    """Flat build space (x, d, z), d = depth away from the back -> world y = back field(x, z) + d."""
    for v in obj.data.vertices:
        v.co.y = field_eval(G, xs, zs, v.co.x, v.co.z) + v.co.y
    obj.data.update()

def soft_box(name, size, center, r, cuts, segs=3):
    o = E.box(size, center, name=name)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    bm.to_mesh(o.data); bm.free()
    md = o.modifiers.new("Bevel", "BEVEL"); md.width = r; md.segments = segs; md.limit_method = "ANGLE"; md.angle_limit = math.radians(30)
    E.apply_all(o); return o

def pocket(name, W, D, H, canvas, web, steel, lid_drop=0.026):
    """Small canvas pocket built around the origin: back on local y = 0, front towards local -Y,
    top at z = 0. Lid flap + snap + webbing edge binding."""
    body = rbox(name + "Body", (W, D, H), 0.006, 2); body.location = (0, -D / 2, -H / 2); E.apply_all(body)
    lid = rbox(name + "Lid", (W + 0.004, D + 0.005, 0.005), 0.0022, 1); lid.location = (0, -D / 2 - 0.001, 0.0015); E.apply_all(lid)
    lip = rbox(name + "Lip", (W + 0.004, 0.0045, lid_drop), 0.0018, 1); lip.location = (0, -D - 0.0032, -lid_drop / 2 + 0.003); E.apply_all(lip)
    sn = E.cyl(0.0048, 0.003, (0, -D - 0.006, -lid_drop + 0.009), rot=(math.pi / 2, 0, 0), verts=14, name=name + "Snap")
    bnd = rbox(name + "Bind", (W + 0.0012, 0.003, 0.009), 0.001, 1); bnd.location = (0, -D - 0.0006, -H + 0.012); E.apply_all(bnd)
    for o in (body, lid, lip): E.finish(o, [canvas], smooth_angle=40)
    E.finish(sn, [steel], bevel=0.0008, segs=1); E.finish(bnd, [web], smooth_angle=40)
    return E.join([body, lid, lip, sn, bnd], name)

def backpack(tier):
    sp = TIERS[tier]; mesh_name = sp["names"]["backpack"]
    rig, body, hair, eyes, refs, shirt, tproxy, sproxy = torso_refs(tier, sp, extra=[("gear_tactical_rig_%s.gltf" % tier, {sp["names"]["tactical_rig"]})])
    vest = refs[sp["vest"]]; trig = refs[sp["names"]["tactical_rig"]]
    canvas, web, steel, dec = mats_t1()
    parts = []
    TU = U([vest, trig, sproxy, tproxy])
    xs = np.linspace(-0.16, 0.16, 65); zs = np.linspace(0.97, 1.31, 69)
    G = height_field(TU, xs, zs, 0.0042)
    W, D, Z0, Z1 = 0.210, 0.078, 1.034, 1.246; ZC = (Z0 + Z1) / 2; R = 0.020
    # Main bag: soft canvas box, pillowed outer face.
    bag = soft_box("Bag", (W, D, Z1 - Z0), (0, D / 2, ZC), R, 6)
    for v in bag.data.vertices:
        c = v.co; ux = min(abs(c.x) / (W / 2), 1); uz = min(abs(c.z - ZC) / ((Z1 - Z0) / 2), 1)
        c.y += 0.009 * max(0.0, (c.y - D * 0.45) / (D * 0.55)) * (1 - ux ** 2) * (1 - uz ** 2)
        c.x += math.copysign(0.004, c.x) * (1 - uz ** 2) * max(0.0, min(1.0, (abs(c.x) - W * 0.3) / (W * 0.2)))
    bend(bag, G, xs, zs); E.finish(bag, [canvas], smooth_angle=50); parts.append(bag)
    BAG = U([bag])
    # Lid flap: over the top and two thirds down the outer face (flat build -> bend).
    T = 0.0032; FZ = 1.152; nx = 26; sec = []
    for k in range(7): sec.append((0.014 + (D - R - 0.014) * k / 6, Z1 + T))                  # top, hinge -> corner
    for k in range(1, 8):
        a = math.radians(90 - 90 * k / 7); sec.append((D - R + (R + T + 0.006) * math.cos(a), Z1 - R + (R + T) * math.sin(a)))
    for k in range(1, 9): sec.append((D + T + 0.006 + 0.002 * math.sin(math.pi * k / 8), Z1 - R - (Z1 - R - FZ) * k / 8))
    P = np.zeros((nx + 1, len(sec), 3))
    for i in range(nx + 1):
        x = (-0.5 + i / nx) * (W + 0.008)
        for j, (d, z) in enumerate(sec): P[i, j] = (x, d, z)
    flap = grid_mesh("Flap", P)
    md = flap.modifiers.new("Sol", "SOLIDIFY"); md.thickness = 0.0024; md.offset = 1.0; E.apply_all(flap)
    bend(flap, G, xs, zs); recalc_out(flap); E.finish(flap, [canvas], bevel=0.0008, segs=1, smooth_angle=50); parts.append(flap)
    FL = Surf(flap)
    # Edge binding (webbing) along the flap's free edge.
    eb = []
    for i in range(nx + 1):
        x = (-0.5 + i / nx) * (W + 0.008); p = Vector((x, field_eval(G, xs, zs, x, FZ) + D + T + 0.006 + 0.0012, FZ))
        eb.append(p)
    ebo = tube("FlapBinding", eb, 0.0021, web, seg=6); parts.append(ebo)
    # Stencil on the flap.
    sten = O.patch("FlapStencil", FL, Vector((0, 0.4, 1.205)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.150, 0.0281, 0.0008, "t1_canvas", thick=0.0, res=0.006, r=0.002)
    E.set_mats(sten, [dec]); E.decal_uv(sten, (0, 0, 1024, 192), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(sten)
    # Two closure straps: down from the flap, through a steel buckle on a tab sewn to the bag.
    for sx in (-0.062, 0.062):
        sp_pts = []; sp_n = []
        for k in range(13):
            z = 1.196 - (1.196 - 1.118) * k / 12
            src = FL if z > FZ + 0.004 else Surf(bag)
            loc, nor = src.ray(Vector((sx, 0.5, z)), Vector((0, -1, 0)))
            sp_pts.append(loc + Vector((0, 1, 0)) * 0.0006); sp_n.append(Vector((0, 1, 0)))
        cs = sweep("ClosureStrap", sp_pts, sp_n, rrect(0.0026, 0.020, 0.0010, 1)); E.finish(cs, [web], smooth_angle=60); parts.append(cs)
        tl, tn = BAG.nearest(Vector((sx, 0.3, 1.112)))[:2]
        tab = O.patch("BuckleTab", Surf(bag), Vector((sx, 0.3, 1.108)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.024, 0.030, 0.0004, "t1_webbing", thick=0.0022, res=0.006, r=0.003)
        E.set_mats(tab, [web]); E.finish(tab, None, smooth_angle=40); parts.append(tab)
        bk = ladder_buckle("ClosureBuckle", steel, w=0.028, h=0.020); place_on(bk, sp_pts[-3] + Vector((0, 1, 0)) * 0.0040, Vector((0, 1, 0))); parts.append(bk)
    # Cells: 2 front pockets + 2 side pockets.
    ncell = sp["pack_cells"]; assert ncell == 4
    for i, px in enumerate((-0.052, 0.052)):
        zt = 1.106
        loc, nor = Surf(bag).ray(Vector((px, 0.5, zt - 0.03)), Vector((0, -1, 0)))
        pk = pocket("FrontPocket%d" % i, 0.084, 0.022, 0.066, canvas, web, steel)
        place_on(pk, Vector((px, loc.y, zt)), Vector((0, 1, 0)))
        push_clear(pk, BAG, Vector((0, 1, 0)), -0.0012); parts.append(pk)
    for i, sx in enumerate((-1, 1)):
        zt = 1.150; yc = field_eval(G, xs, zs, sx * W / 2, zt - 0.04) + D * 0.5
        n = Vector((sx, 0, 0))
        loc = outer_hit(BAG, Vector((0, yc, zt - 0.04)), n)
        pk = pocket("SidePocket%d" % i, 0.052, 0.020, 0.074, canvas, web, steel)
        place_on(pk, Vector((loc.x, yc, zt)), n)
        push_clear(pk, BAG, n, -0.0012); parts.append(pk)
    # Grab loop on top.
    gl = []
    for k in range(9):
        a = math.pi * k / 8; x = -0.026 * math.cos(a); y0 = field_eval(G, xs, zs, x, Z1) + D * 0.32
        gl.append(Vector((x, y0, Z1 + T + 0.0025 + 0.016 * math.sin(a) * (0.6 + 0.4 * math.sin(a)))))
    gn = [Vector((0, 1, 0))] * len(gl)
    glo = sweep("GrabLoop", gl, gn, [(-0.0013, -0.010), (0.0013, -0.010), (0.0013, 0.010), (-0.0013, 0.010)]); E.finish(glo, [web], smooth_angle=50); parts.append(glo)
    # Shoulder straps: over the rig straps and shoulder pads, front end with a ladder lock and tail.
    SU = U([vest, trig, sproxy, tproxy])
    for s in (1, -1):
        st, pts, dirs = strap_over("PackStrap", SU, s * 0.095, -0.008, 1.13, -4, 150, 104, 0.024, 0.0036, canvas, clr=0.0025, seg=2)
        parts.append(st)
        fi = 3; tg = (pts[fi + 1] - pts[fi - 1]).normalized()
        lb = ladder_buckle("PackStrapLock", steel, w=0.030, h=0.020); place_on(lb, pts[fi] + dirs[fi] * 0.0052, dirs[fi], up=tg); parts.append(lb)
        tail = [pts[0] + dirs[0] * (0.0062 + 0.0004 * k) + (pts[0] - pts[1]).normalized() * (0.0040 * k) for k in range(8)]
        tl = sweep("PackStrapTail", tail, [dirs[0]] * 8, rrect(0.0024, 0.022, 0.0009, 1)); E.finish(tl, [web], smooth_angle=60); parts.append(tl)
        # Webbing reinforcement where the strap enters the bag.
        bi = min(range(len(pts)), key=lambda i: abs(pts[i].z - (Z1 + 0.006)) + (0 if pts[i].y > 0 else 1))
        rf = sweep("StrapRoot", pts[bi - 3:bi + 2], dirs[bi - 3:bi + 2], [(0.0030, -0.015), (0.0062, -0.015), (0.0062, 0.015), (0.0030, 0.015)])
        E.finish(rf, [web], smooth_angle=60); parts.append(rf)
    obj = E.join(parts, mesh_name); E.merge_duplicate_slots(obj)
    sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = obj.modifiers.new("Tri", "TRIANGULATE"); sel(obj); bpy.ops.object.modifier_apply(modifier="Tri")
    rep = {"name": "Satchel", "mesh": mesh_name, "lod0_tris": tris(obj), "materials": [m.name for m in obj.data.materials], "pockets": ncell}
    rep["rest_fit"] = report_dists([obj], {"skin": U([body]), "shirt": U([shirt]), "vest": U([vest]), "rig": U([trig])})
    lp = layer_proxy(body); LS = Surf(lp)
    rep["verts_under_vest_ray"] = layer_under(obj, U([vest]), LS)
    rep["verts_under_rig_ray"] = layer_under(obj, U([trig]), LS)
    lod = finish_piece(obj, rig, weight_src=vest, allowed=TORSO_BONES, smooth=10)
    for o in list(bpy.data.objects):
        if o.name.startswith("REF_") or o in (shirt, tproxy, sproxy, lp): bpy.data.objects.remove(o)
    rep["lod1_tris"] = tris(lod); rep["bones"] = sorted(g.name for g in obj.vertex_groups)
    rep.update(E.export("gear_backpack_%s" % tier, [obj, lod], rig))
    return rep

# ================================================================== main
BUILDERS = [("face_cover", face_cover), ("headset", headset), ("tactical_rig", tactical_rig), ("backpack", backpack)]
if __name__ == "__main__":
    only = [s for s in os.environ.get("GEAR_E2_ONLY", "").split(",") if s]
    tiers = [s for s in os.environ.get("GEAR_E2_TIERS", "t1").split(",") if s]
    report = {}
    for tier in tiers:
        for slot, fn in BUILDERS:
            if only and slot not in only: continue
            rid = "gear_%s_%s" % (slot, tier)
            report[rid] = fn(tier)
            print("E2PIECE", rid, json.dumps(report[rid]))
    out = os.path.join(GEAR, "BUILD-REPORT-e2.json")
    old = json.load(open(out)) if os.path.exists(out) else {}
    old.update(report); json.dump(old, open(out, "w"), indent=1)
