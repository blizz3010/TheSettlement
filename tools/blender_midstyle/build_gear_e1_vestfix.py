# T2-VEST-FIX copy of build_gear_e1.py (feat/gear-e1-t2 version, md5 e8ffa61e) used by build_gear_e1b.py for the T2 Scrapplate
# Vest. It carries the same repair as the T1 vest fix (gear_t1_fix handoff) for vest_shell() / torso_surf() plus bind_frame()
# and sweep_var() helpers, which build_gear_e1b.py's scrapplate_vest() now calls for the binding tapes:
#   1. E.orient parts are wound outward again (gear_orient_fix.py).
#   2. vest_shell(): vertex-interpolated torso normals (SmoothSurf), proxy hollows closed below z 1.20 (fading out by z 1.27),
#      12 mm shoulder-strap snap radius (was 20 mm), neck / strap boundary relaxed along itself, unfold pass for folded faces
#      at the arm holes (shell edges bent > 90 deg: 2, worst 98.6 deg), and (T2 only) TIP_ROUND_*: the sharp neck-V / strap corner
#      near z 1.33 is rounded on the shell edge so no canvas horn pokes out past the rounded binding tape.
#   3. bind_frame(): binding sweep normals oriented against the torso and smoothed, sharp corners rounded; sweep_var(): tape
#      narrows where another loop's edge is close (neck and arm-hole tapes overlap on the 38 mm strap).
# The T1 padded_vest / shell_cap parts of this file are left as in the T1 fix (not used for T2). Diff: build_gear_e1_vestfix.diff.
# --- original header of build_gear_e1.py follows ---
# Gear art wave E1-A (TASKS item 22, gear_tiers_plan.md section 7b / E1 batch plan): the T1 vest
# ("Padded Vest", gear_body_armor_t1) and the T1 helmet ("Shell Cap", gear_helmet_t1) as
# mid-to-high poly, original-design PBR models SKINNED to the Appearance-Proof rig, worn over the
# default outfit. Same pipeline as build_gear_e0.py / build_outfit.py (Blender 4.2, metres,
# transforms applied before bevels, n-gons triangulated, LOD1 ~40%, external T1 texture set from
# tools/gear_art_pbr/make_textures_t1.py, GLTF_SEPARATE so Godot imports the jpgs VRAM-compressed).
#   * Padded Vest: a soft quilted canvas wrap vest. Its body is an OFFSET SHELL of the ProofBody
#     torso (like the outfit garments) cut at the hem, arm holes and neckline, pushed out to clear
#     the outfit shirt, smoothed (stiff padding bridges hollows) and puffed between horizontal
#     quilting lines (outward only, so clearance never drops). Canvas binding on every edge,
#     front placket with snaps, chest pocket + flap, hand-warmer welts, side cinch straps with
#     roller buckles, back carry loop, stencil + care tag decals. Weights: ProofBody torso bones.
#   * Shell Cap: a thin canvas-covered bump-cap shell (superellipsoid fitted 8 mm over head +
#     short02 hair), six gore seams + top button, stitched front peak, vent grommets, rim binding,
#     cotton chin strap laid on the OUTERMOST hair surface (radial rays + 3 deg cone lift),
#     slider buckle, woven label. Rigid on the head bone; worn with the short helmet hair.
#   python3 tools/gear_art_pbr/make_textures_t1.py
#   blender -b --factory-startup -P tools/blender_midstyle/build_gear_e1.py   (GEAR_E1_ONLY=vest|helmet)
import bpy, bmesh, math, os, json, sys, importlib.util
from mathutils import Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("outfit_build", os.path.join(HERE, "build_outfit.py"))
O = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(O)
E = O.E                                   # build_gear_e0 helpers (one shared module instance)
_sp = importlib.util.spec_from_file_location("gear_orient_fix", os.path.join(HERE, "gear_orient_fix.py"))
_of = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(_of); _of.install(E)   # T1-fix: outward winding for E.orient parts
ROOT = E.ROOT
TIER = int(os.environ.get("GEAR_E1_TIER", "1"))   # 1 = E1-A (T1 set), 2 = E1-B (T2 set)
E.OUT = os.path.join(ROOT, "raid", "assets", "gear", "t%d" % TIER)
E.TEX = os.path.join(E.OUT, "textures")
E.TMP = os.environ.get("GEAR_E1_TMP", "/tmp/gear_e1_export")
E.TILE = {"t1_canvas": 0.40, "t1_webbing": 0.10, "t1_steel": 0.06, "t1_decals": 1.0,
          "t2_plate": 0.36, "t2_canvas": 0.30, "t2_leather": 0.16, "t2_steel": 0.05, "t2_decals": 1.0}
E.OUTFIT = os.path.join(ROOT, "raid", "assets", "outfit", "default_outfit.gltf")
Surf, sweep, rrect, sel, tris = E.Surf, E.sweep, E.rrect, E.sel, E.tris
MATN = {"t1_canvas": "T1_Canvas", "t1_webbing": "T1_Webbing", "t1_steel": "T1_Steel", "outfit_cord": "T1_Webbing",
        "t2_plate": "T2_Plate", "t2_canvas": "T2_Canvas", "t2_leather": "T2_Leather", "t2_steel": "T2_Steel"}
if TIER == 2: MATN["outfit_cord"] = "T2_Leather"

def mat(tex):
    name = MATN.get(tex, tex); t = ("t1_webbing" if TIER == 1 else "t2_leather") if tex == "outfit_cord" else tex
    m = E.pbr(name, t)
    if name in ("T1_Canvas", "T2_Canvas"): m.use_backface_culling = False   # single-layer padded shell: liner side visible in the arm holes
    return m
O.mat = mat

# ================================================================== T1 VEST: Padded Vest
HEM = 0.945                       # rides above the outfit belt (waistband top z 0.932), like the T3 carrier
ARM_YC, ARM_ZC, ARM_RY, ARM_RZ, ARM_X = -0.012, 1.205, 0.072, 0.118, 0.100
NECK_X = 0.062
def zf(x): return 1.19 + 0.11 * (x / NECK_X) ** 2         # front V/scoop
def zb(x): return 1.262 + 0.045 * (x / NECK_X) ** 2       # back neckline (under the shirt collar rib)
def arm_x(z):
    """Arm-hole edge (skin x): full side panel below 1.00, a deep rounded scoop up to the shoulder
    strap so the hanging / swinging arms (avatar 32 deg + sprint swing) clear the padded sides."""
    if z <= 1.00: return 0.148
    t = min(1.0, (z - 1.00) / 0.09); return ARM_X + (0.148 - ARM_X) * (1 - t) ** 2
def arm_e(p): return ((p.y - ARM_YC) / ARM_RY) ** 2 + ((p.z - ARM_ZC) / ARM_RZ) ** 2
SKIP = ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky", "thigh", "calf", "foot", "ball", "neck", "head")

def torso_vert(p, d):
    """Torso skin incl. the shoulder tops / neck base (those verts are partly neck/upperarm weighted)."""
    if abs(p.x) < 0.110 and 1.2 < p.z < 1.37 and not d.startswith(("head", "hand")): return True
    return not d.startswith(SKIP)

def vest_keep(p, d):
    if not torso_vert(p, d) or p.z < HEM or p.z > 1.37: return False
    if abs(p.x) > arm_x(p.z): return False
    if abs(p.x) < NECK_X:
        if p.y < -0.02 and p.z > zf(p.x): return False
        if p.y >= -0.02 and p.z > zb(p.x): return False
    return True

def vest_snap(v):
    p = v.co
    if abs(p.z - HEM) < 0.025: p.z = HEM; return
    # T1-fix: over the shoulder (z > 1.25) the strap is only ~38 mm wide (neck cut |x| 62 mm .. arm hole |x| 100 mm).
    # The 20 mm arm-hole snap radius reached the NECK-side edge verts and pulled the whole strap onto the arm-hole
    # line (strap collapsed to a thread, folded faces, torn binding). Use a 12 mm radius there.
    if p.z > 1.0 and abs(abs(p.x) - arm_x(p.z)) < (0.012 if p.z > 1.25 else 0.02):
        p.x = math.copysign(arm_x(p.z), p.x); return
    if abs(p.x) < NECK_X + 0.012:
        if p.y < -0.02 and abs(p.z - zf(p.x)) < 0.03: p.z = zf(p.x)
        elif p.y >= -0.02 and abs(p.z - zb(p.x)) < 0.03: p.z = zb(p.x)

def vest_want(p):
    if p.y < -0.04 and p.z > 1.15 and abs(p.x) < 0.075: return 0.031   # over the henley placket / collar
    if abs(p.x) > 0.100:                                        # arm-hole bottom: over the shirt's underarm flare
        t = min(1.0, max(0.0, (p.z - 1.01) / 0.05)); return 0.026 + 0.002 * t * t * (3 - 2 * t)
    return 0.026                                                # clears the shirt (<= 17 mm at the bloused waist)

SHELL_STATS = {}
PROXY_CLOSE_IT = int(os.environ.get('PROXY_CLOSE_IT', '8'))
CLOSE_Z0 = float(os.environ.get('CLOSE_Z0', '1.20'))   # hollow closing fades out between CLOSE_Z0 and CLOSE_Z1:
CLOSE_Z1 = float(os.environ.get('CLOSE_Z1', '1.27'))   # the neck / shoulder strap keep the repo proxy surface (fit with the neck gear)
EDGE_RELAX_IT = int(os.environ.get('EDGE_RELAX_IT', '10'))
TIP_ROUND_IT = int(os.environ.get('TIP_ROUND_IT', '20')); TIP_ROUND_DEG = float(os.environ.get('TIP_ROUND_DEG', '25'))
BIND_TURN_DEG = float(os.environ.get('BIND_TURN_DEG', '50'))

class SmoothSurf(Surf):
    """Surf whose nearest() returns a CONTINUOUS normal (inverse-distance blend of the polygon's vertex
    normals) instead of the raw face normal: the ProofBody proxy is sparse (~2 cm faces) and its face
    normals jump at the shoulder tops, neck base and armpits, which made the push-out fold the shell."""
    def __init__(self, obj):
        Surf.__init__(self, obj)
        vn = [Vector() for _ in self.v]
        for f in self.f:
            n = Vector()
            for i in range(len(f)): n += self.v[f[i]].cross(self.v[f[(i + 1) % len(f)]])   # Newell
            for i in f: vn[i] += n
        self.vn = [n.normalized() if n.length > 1e-12 else Vector((0, 0, 1)) for n in vn]
    def nearest(self, p):
        loc, nor, i, d = self.bvh.find_nearest(p)
        if loc is None: return None, None
        f = self.f[i]; n = Vector()
        for k in f: n += self.vn[k] / ((self.v[k] - loc).length_squared + 1e-8)
        return loc, (n.normalized() if n.length > 1e-9 else nor)

def torso_surf(body, dom):
    t = body.copy(); t.data = body.data.copy(); t.name = "TorsoProxy"
    bpy.context.scene.collection.objects.link(t)
    if t.data.shape_keys: t.shape_key_clear()
    for md in list(t.modifiers): t.modifiers.remove(md)
    bm = bmesh.new(); bm.from_mesh(t.data); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not torso_vert(body.matrix_world @ v.co, dom[v.index]) or (body.matrix_world @ v.co).z < 0.85], context="VERTS")
    # T1-fix: "close" the hollows of the proxy (pec / front-deltoid groove, sternum, spine): where a Laplacian-smoothed
    # copy lies OUTSIDE the skin, take it; where it lies inside (bumps) keep the skin. A 26 mm offset of the raw
    # concave groove self-intersects (folded shell at the front arm holes); the closed proxy never goes inside the skin.
    bm.verts.ensure_lookup_table(); bm.normal_update()
    P0 = [v.co.copy() for v in bm.verts]; N0 = [v.normal.copy() for v in bm.verts]
    for _ in range(PROXY_CLOSE_IT):
        new = []
        for v in bm.verts:
            nb = [e.other_vert(v).co for e in v.link_edges]
            new.append(v.co.lerp(sum(nb, Vector()) / len(nb), 0.5) if nb else v.co.copy())
        for v, c in zip(bm.verts, new): v.co = c
    for v, p0, n0 in zip(bm.verts, P0, N0):
        tz = min(max((CLOSE_Z1 - p0.z) / max(CLOSE_Z1 - CLOSE_Z0, 1e-6), 0.0), 1.0); w = tz * tz * (3 - 2 * tz)
        d = (v.co - p0).dot(n0); v.co = p0 + n0 * max(0.0, d) * w
    bm.to_mesh(t.data); bm.free(); t.data.update()
    sf = SmoothSurf(t); bpy.data.objects.remove(t); return sf

def fold_verts(bm, limit=0.1):
    """Vertices of every interior edge whose two faces bend by more than ~84 deg (dot < limit)."""
    bm.normal_update(); bad = set()
    for e in bm.edges:
        if len(e.link_faces) == 2 and e.link_faces[0].normal.dot(e.link_faces[1].normal) < limit: bad.update(e.verts)
    return bad

def vest_shell(body, dom, bsurf, quilt=1.0, canvas="t1_canvas"):
    o = body.copy(); o.data = body.data.copy(); o.name = "VestShell"; o.data.name = "VestShell"
    bpy.context.scene.collection.objects.link(o)
    if o.data.shape_keys: o.shape_key_clear()
    for md in list(o.modifiers): o.modifiers.remove(md)
    o.vertex_groups.clear()
    # The ProofBody torso is sparse (~2 cm edges): cut a generous region, subdivide once, then
    # make the exact cut so the shoulder straps keep 3-4 rows of quads.
    bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table()
    rough = [torso_vert(body.matrix_world @ v.co, dom[v.index]) and HEM - 0.04 < (body.matrix_world @ v.co).z < 1.38 for v in bm.verts]
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not rough[v.index]], context="VERTS")
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True, smooth=0.0)
    tsurf = torso_surf(body, dom)   # offsets are measured from the torso only (no arm normals in the armpit)
    for v in bm.verts:   # subdivision midpoints cut corners: put them back on the skin
        loc, nor = tsurf.nearest(v.co)
        if loc is not None: v.co = loc
    bsurf = tsurf
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not vest_keep(v.co, "")], context="VERTS")
    for _ in range(3):
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if len(v.link_faces) < 2], context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    # Keep only the largest connected piece (drops stray islands near the arm holes).
    bm.verts.ensure_lookup_table(); seen = set(); parts = []
    for v in bm.verts:
        if v in seen: continue
        stack = [v]; comp = []; seen.add(v)
        while stack:
            a = stack.pop(); comp.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen: seen.add(b); stack.append(b)
        parts.append(comp)
    parts.sort(key=len)
    for comp in parts[:-1]: bmesh.ops.delete(bm, geom=comp, context="VERTS")
    bnd = lambda: [v for v in bm.verts if v.is_boundary]
    for v in bnd(): vest_snap(v)
    def push(floor=None):
        for v in bm.verts:
            loc, nor = bsurf.nearest(v.co)
            if loc is None: continue
            want = vest_want(v.co) if floor is None else min(vest_want(v.co), floor)
            s = (v.co - loc).dot(nor)
            if s < want: v.co += nor * (want - s)
    push()
    inner = [v for v in bm.verts if not v.is_boundary]
    for it in range(26):   # stiff padding: bridge the sternum / under-bust / spine hollows
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bnd(): vest_snap(v)
        push(0.020)
    # T1-fix: the vertex cut leaves a stair-stepped edge with teeth / flaps along the strap's neck side and the
    # neck base. Relax the shoulder / neck boundary along itself (re-snapping the exact curves each time).
    def relax_edge():
        bm.verts.index_update(); bv = [v for v in bm.verts if v.is_boundary and v.co.z > 1.22]; upd = []
        for v in bv:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2: upd.append((v, v.co.lerp((nb[0].co + nb[1].co) / 2, 0.6)))
        for v, c in upd: v.co = c
        for v in bnd(): vest_snap(v)
    for it in range(EDGE_RELAX_IT): relax_edge(); push(0.020)
    for it in range(4):
        push(); bmesh.ops.smooth_vert(bm, verts=inner, factor=0.4, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bnd(): vest_snap(v)
    push()
    # Unfold: the 26 mm offset of the concave pec / front-deltoid groove at the arm holes (and the cut-edge
    # snap on the shoulder straps) leaves creased / folded faces. Relax only the folded vertices (+1 ring), keep
    # the edges snapped, and hold them at a 22 mm skin offset (clears the 17 mm shirt) while they
    # relax; the rest of the shell keeps its full offset.
    touched = set()
    def push_skip(floor):
        for v in bm.verts:
            if v in touched: continue
            loc, nor = bsurf.nearest(v.co)
            if loc is None: continue
            want = min(vest_want(v.co), floor); s = (v.co - loc).dot(nor)
            if s < want: v.co += nor * (want - s)
    for it in range(160):
        bad = fold_verts(bm)
        if not bad: break
        ring = set(bad)
        for v in bad:
            for e in v.link_edges: ring.add(e.other_vert(v))
        touched |= ring
        bm.verts.index_update(); ring_o = sorted(ring, key=lambda v: v.index)       # set order is not reproducible
        bmesh.ops.smooth_vert(bm, verts=[v for v in ring_o if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        upd = []
        for v in [v for v in ring_o if v.is_boundary]:     # edge verts slide along the edge only
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2: upd.append((v, v.co.lerp((nb[0].co + nb[1].co) / 2, 0.5)))
        for v, c in upd: v.co = c
        for v in bnd(): vest_snap(v)
        for v in sorted(touched, key=lambda v: v.index):    # relaxed verts: only hold the 22 mm floor
            loc, nor = bsurf.nearest(v.co)
            if loc is not None:
                s = (v.co - loc).dot(nor); w = min(vest_want(v.co), 0.022)
                if s < w: v.co += nor * (w - s)
        push_skip(0.026)
    print("VEST_UNFOLD folded-edge verts left", len(fold_verts(bm)), "after", it, "rounds")
    # T2 vest fix: the neck V meets the shoulder strap at a sharp (up to 86 deg) corner near z 1.33. The bound-edge tape
    # rounds that corner, which left the canvas corner sticking out beyond the tape as a small horn. Round the shell
    # edge itself there (boundary-only relaxation of the sharp-turn vertices, no re-snap), then restore the skin offset.
    if TIP_ROUND_IT:
        for _r in range(TIP_ROUND_IT):
            bm.verts.index_update(); upd = []
            for v in sorted([v for v in bm.verts if v.is_boundary and v.co.z > 1.25], key=lambda v: v.index):
                nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
                if len(nb) != 2: continue
                a = (v.co - nb[0].co).normalized(); b = (nb[1].co - v.co).normalized()
                if math.acos(max(-1.0, min(1.0, a.dot(b)))) > math.radians(TIP_ROUND_DEG): upd.append((v, v.co.lerp((nb[0].co + nb[1].co) / 2, 0.5)))
            if not upd: break
            for v, c in upd: v.co = c
        push(0.020)
    # Quilting: puffed horizontal channels between stitch lines (outward only), none on the
    # front placket, fading out at the bound edges.
    bco = [v.co.copy() for v in bnd()]; kd = KDTree(len(bco))
    for i, c in enumerate(bco): kd.insert(c, i)
    kd.balance()
    CH = 0.056
    for v in bm.verts:
        if v.is_boundary: continue
        p = v.co; loc, nor = bsurf.nearest(p)
        if loc is None: continue
        if p.z > 1.24: amp = 0.0040                       # shoulders: lighter padding
        elif abs(p.x) > 0.105: amp = 0.0030               # side panels
        else: amp = 0.0085
        if p.y < 0 and abs(p.x) < 0.030: amp *= max(0.0, (abs(p.x) - 0.018) / 0.012)   # placket
        _, _, dist = kd.find(p); amp *= min(1.0, max(0.0, (dist - 0.006) / 0.016))
        puff = quilt * amp * math.sin(math.pi * (p.z - HEM) / CH) ** 2
        n = (p - loc).normalized() if (p - loc).length > 1e-6 else nor
        v.co = p + n * puff
    bm.normal_update()
    dots = [e.link_faces[0].normal.dot(e.link_faces[1].normal) for e in bm.edges if len(e.link_faces) == 2]
    SHELL_STATS.update({"shell_faces": len(bm.faces), "shell_edges_bent_over_90deg": sum(d < 0 for d in dots),
                        "shell_edges_bent_over_60deg": sum(d < 0.5 for d in dots),
                        "shell_max_edge_bend_deg": round(math.degrees(math.acos(max(-1.0, min(1.0, min(dots))))), 1)})
    bm.to_mesh(o.data); bm.free(); o.data.update()
    E.set_mats(o, [mat(canvas)])
    sel(o); bpy.ops.object.shade_smooth()
    E.uv_world(o)
    return o

def deterministic(o):
    """Canonical element order (distance from a fixed off-axis point) + UVs snapped to 1/65536: smart_project on
    the many tiny steel parts (grommets, rivets, slider) differs in the last float bits between runs."""
    bpy.context.scene.cursor.location = (0.2137, -0.4519, 1.9031)
    sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.sort_elements(type="CURSOR_DISTANCE", elements={"VERT", "EDGE", "FACE"}); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.cursor.location = (0, 0, 0)
    for uvl in o.data.uv_layers:
        co = [0.0] * (len(uvl.data) * 2); uvl.data.foreach_get("uv", co)
        uvl.data.foreach_set("uv", [round(c * 65536.0) / 65536.0 for c in co])

def sweep_var(name, path, normals, profile, scales, closed=True):
    """E.sweep (closed, uncapped) with a per-point scale on the across-tape coordinate u."""
    verts = []; faces = []; k = len(profile); n = len(path)
    for i, p in enumerate(path):
        t = (path[(i + 1) % n] - path[i - 1]).normalized()
        nn = (normals[i] - t * normals[i].dot(t)).normalized(); uu = t.cross(nn).normalized()
        for (a, b) in profile: verts.append(p + nn * a + uu * (b * scales[i]))
    for i in range(n):
        j = (i + 1) % n
        for q in range(k):
            r = (q + 1) % k
            faces.append((i * k + q, i * k + r, j * k + r, j * k + q))
    return E.mesh_obj(name, verts, faces)

def bind_frame(path, ss, tsurf):
    """Binding sweep frame: round off sharp path corners, orient each normal outward (against the torso
    proxy), then smooth the normals along the loop so the ribbon cannot flip."""
    n = len(path)
    for _ in range(60):                                   # corners tighter than BIND_TURN_DEG per 11 mm step
        turn = []
        for i in range(n):
            a = (path[i] - path[i - 1]).normalized(); b = (path[(i + 1) % n] - path[i]).normalized()
            turn.append(math.acos(max(-1.0, min(1.0, a.dot(b)))))
        hot = {i for i, t in enumerate(turn) if t > math.radians(BIND_TURN_DEG)}
        if os.environ.get('BIND_DBG') and _ == 0: print('BINDHOT', [(round(path[i].x,3),round(path[i].y,3),round(path[i].z,3),round(math.degrees(turn[i]))) for i in sorted(hot)])
        if not hot: break
        grow = set(hot)
        for i in hot: grow.update(((i - 1) % n, (i + 1) % n))
        path = [(path[(i - 1) % n] + path[i] * 2 + path[(i + 1) % n]) / 4 if i in grow else path[i] for i in range(n)]
    nn = []
    for p in path:
        ref = tsurf.nearest(p)[1]; q = ss.nearest(p)[1]
        nn.append((q if q.dot(ref) >= 0 else -q).lerp(ref, 0.35).normalized())
    for _ in range(4):
        nn = [((nn[i - 1] + nn[i] * 2 + nn[(i + 1) % n]) / 4).normalized() for i in range(n)]
    return path, nn


def around(surf, z, a0, a1, n, sgn, lift):
    """Points round the torso side at height z: angle a (deg) 0 = side (sgn*x), -90 front, +90 back."""
    pts = []; nors = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        d = Vector((sgn * math.cos(a), math.sin(a), 0))
        c = Vector((0, -0.02, z))
        loc, nor = surf.ray(c + d * 0.5, -d)
        if loc is None: continue
        pts.append(loc + nor * lift); nors.append(nor)
    return pts, nors

def stitched(name, surf, c, right, up, w, h, off, thick, r):
    """Patch + perimeter stitch: the stitch follows the open patch edge, then the patch is thickened."""
    p = O.patch(name, surf, c, right, up, w, h, off, "t1_canvas", thick=0.0, r=r)
    loop = O.edge_loop_of(p); st = None
    if loop:
        path = O.on_surf(Surf(p), O.resample(O.smooth_path(loop, 3), 0.007), thick + 0.0004)
        st = O.tube(name + "Stitch", path + [path[0]], 0.0008, "outfit_cord", seg=4)
    s = p.modifiers.new("Solid", "SOLIDIFY"); s.thickness = thick; s.offset = 1.0; E.apply_all(p)
    return [p] + ([st] if st else [])

def padded_vest():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    gname = {g.index: g.name for g in body.vertex_groups}
    dom = [gname[max(v.groups, key=lambda g: g.weight).group] if v.groups else "" for v in body.data.vertices]
    bsurf = Surf(body)
    shirt = E.outfit_shirt()
    canvas, web, steel = mat("t1_canvas"), mat("t1_webbing"), mat("t1_steel")
    dec = E.pbr("T1_Decals", "t1_decals", 0.6)
    tsurf_vest = torso_surf(body, dom)
    shell = vest_shell(body, dom, bsurf)
    ss = Surf(shell); parts = [shell]
    # Binding tape over every edge (hem, arm holes, neckline + front V).
    frames = []
    for loop in O.boundary_loops(shell):
        path = O.resample(O.smooth_path(loop, 4), 0.011); path, nn = bind_frame(path, ss, tsurf_vest); frames.append((path, nn))
    # T1-fix: on the ~38 mm shoulder strap the neck and arm-hole tapes (22 mm wide) overlap and intersect each
    # other; narrow each tape wherever another loop's edge is closer than 2 x its half width.
    kd = KDTree(sum(len(p) for p, _ in frames)); lid = []
    for li, (path, _) in enumerate(frames):
        for p in path: kd.insert(p, len(lid)); lid.append(li)
    kd.balance()
    for i, (path, nn) in enumerate(frames):
        sc = []
        for p in path:
            d = min([dd for _, k, dd in kd.find_n(p, 12) if lid[k] != i] or [1.0])
            sc.append(max(0.40, min(1.0, (0.5 * d - 0.0015) / 0.011)))
        for _ in range(3): sc = [(sc[j - 1] + 2 * sc[j] + sc[(j + 1) % len(sc)]) / 4 for j in range(len(sc))]
        prof = [(-0.0012, -0.011), (0.0024, -0.0095), (0.0036, 0.0), (0.0024, 0.0095), (-0.0012, 0.011)]
        b = sweep_var("Binding%d" % i, path, nn, prof, sc, closed=True); E.finish(b, [web], smooth_angle=70)
        parts.append(b)
    # Front placket (closure strip) with five snaps.
    path = []; nors = []
    for k in range(25):
        z = HEM + 0.004 + (zf(0.0) - HEM - 0.010) * k / 24
        loc, nor = ss.ray(Vector((0, -0.5, z)), Vector((0, 1, 0)))
        if loc is None: continue
        path.append(loc + nor * 0.0006); nors.append(nor)
    pl = sweep("Placket", path, nors, [(0, -0.019), (0.0038, -0.018), (0.0042, 0.0), (0.0038, 0.018), (0, 0.019)])
    E.finish(pl, [canvas], smooth_angle=50); parts.append(pl)
    psf = Surf(pl)
    for k in range(5):
        z = HEM + 0.030 + k * (zf(0.0) - HEM - 0.060) / 4
        parts.append(O.cyl_on("Snap%d" % k, psf, Vector((0, -0.3, z)), 0.0062, 0.0032, "t1_steel", off=0.0002))
    # Chest pocket (wearer's left = +X) with flap and snap; hand-warmer welts.
    cp = stitched("ChestPocket", ss, Vector((0.068, -0.2, 1.085)), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.088, 0.100, 0.0012, 0.0035, 0.010)
    parts += cp; cp = cp[0]
    flap = O.patch("ChestFlap", Surf(cp), Vector((0.068, -0.2, 1.124)), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.094, 0.034, 0.0012, "t1_canvas", thick=0.003, r=0.008)
    parts.append(flap); parts.append(O.cyl_on("FlapSnap", Surf(flap), Vector((0.068, -0.3, 1.118)), 0.0055, 0.003, "t1_steel", off=0.0002))
    for s in (1, -1):
        parts += stitched("Welt", ss, Vector((s * 0.072, -0.2, 0.990)), Vector((1, 0, -0.35 * s)), Vector((0.35 * s, 0, 1)), 0.110, 0.020, 0.0010, 0.0035, 0.006)
    # Side cinch strap (one per side) with roller buckles at the front end.
    for s in (1, -1):
        for z in (0.984,):   # below the arm-hole scoop (starts at 1.00)
            pts, nn = around(ss, z, -42, 58, 20, s, 0.0012)
            st = sweep("Cinch", pts, nn, rrect(0.0028, 0.024, 0.0010, 1)); E.finish(st, [web], smooth_angle=60); parts.append(st)
            p0, n0 = pts[1], nn[1]
            bpy.ops.mesh.primitive_torus_add(major_radius=0.016, minor_radius=0.0022, major_segments=16, minor_segments=6, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
            bk = bpy.context.active_object; bk.name = "RollerBuckle"; bk.scale = (0.75, 1, 1.0); E.finish(bk, [steel])
            bar = E.cyl(0.0026, 0.026, (0, 0, 0), rot=(0, 0, 0), verts=12, name="Roller"); E.finish(bar, [steel], bevel=0.0006, segs=1)
            g = E.join([bk, bar], "Buckle"); E.orient(g, p0 + n0 * 0.0045, n0); parts.append(g)
    # Back: carry loop at the neck, stencil, care tag at the front left hip.
    hp = []; hn = []
    for k, x in enumerate((-0.035, -0.028, 0.0, 0.028, 0.035)):
        z = (1.248, 1.268, 1.278, 1.268, 1.248)[k]
        loc, nor = ss.ray(Vector((x, 0.5, z)), Vector((0, -1, 0)))
        if loc is None: continue
        hp.append(loc + nor * (0.003 if k in (0, 4) else 0.011)); hn.append(Vector((0, 1, 0)))
    dh = sweep("CarryLoop", hp, hn, rrect(0.0030, 0.020, 0.0012, 2)); E.finish(dh, [web], smooth_angle=60); parts.append(dh)
    sten = O.patch("BackStencil", ss, Vector((0, 0.3, 1.165)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.150, 0.0285, 0.0009, "t1_canvas", thick=0.0, res=0.006, r=0.002)
    E.set_mats(sten, [dec]); E.decal_uv(sten, (0, 0, 1024, 192), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(sten)
    tag = O.patch("CareTag", ss, Vector((0.105, -0.2, 0.975)), Vector((0.6, -0.8, 0)), Vector((0, 0, 1)), 0.048, 0.030, 0.0016, "t1_canvas", thick=0.0, res=0.006, r=0.002)
    E.set_mats(tag, [dec]); E.decal_uv(tag, (512, 192, 1024, 512), Vector((0.6, -0.8, 0)), Vector((0, 0, 1))); parts.append(tag)
    parts = [p for p in parts if p]
    print("PARTS", sorted(((tris(p), p.name) for p in parts), reverse=True)[:12])
    vest = E.join(parts, "PaddedVest"); E.merge_duplicate_slots(vest)
    sel(vest); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = vest.modifiers.new("Tri", "TRIANGULATE"); sel(vest); bpy.ops.object.modifier_apply(modifier="Tri")
    report = {"lod0_tris": tris(vest), "materials": [m.name for m in vest.data.materials]}
    report.update(SHELL_STATS)
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(vest, [body])
    report["shirt_clearance_m"], report["verts_inside_shirt"] = E.layer_clearance(vest, shirt, body)
    if os.environ.get("GEAR_E1_DEBUG"):
        sb, su = Surf(body), Surf(shirt)
        for v in vest.data.vertices:
            q, _ = su.nearest(v.co)
            if q is None or (q - v.co).length > 0.03: continue
            h = lambda p: (p - sb.nearest(p)[0]).dot(sb.nearest(p)[1])
            if h(v.co) - h(q) < 0: print("SHIRT_IN", tuple(round(x, 3) for x in v.co), round(h(v.co) - h(q), 4), vest.data.materials[0].name)
    bpy.data.objects.remove(shirt)
    E.transfer_weights(vest, body, {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"})
    E.bind(vest, rig, None)
    lod = E.make_lod1(vest, E.LOD1_RATIO); lod.parent = rig
    report["lod1_tris"] = tris(lod); report["bones"] = sorted(g.name for g in vest.vertex_groups)
    report.update(E.export("gear_body_armor_t1", [vest, lod], rig))
    return report

# ================================================================== T1 HELMET: Shell Cap
def shell_cap():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    hair = [bpy.data.objects["hair_short02_v1"]]
    head = E.proxy_from([body], "HeadProxy", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.12)
    hb = E.proxy_from([body] + hair, "HeadHair", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.13)
    canvas, web, steel = mat("t1_canvas"), mat("t1_webbing"), mat("t1_steel")
    strap_m = E.pbr("T1_Strap", "t1_webbing", 0.9); dec = E.pbr("T1_Decals", "t1_decals", 0.6)
    C = Vector((0.0, -0.048, 1.452)); EX = 2.3
    def sgnpow(v, p): return math.copysign(abs(v) ** p, v)
    def rim_z(theta):   # 0 = front; sits a little higher than the T3 helmet (cap, not a combat shell)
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
    def surf_pt(theta, phi):
        n = Vector((math.sin(phi) * math.sin(theta), -math.sin(phi) * math.cos(theta), math.cos(phi)))
        return C + Vector((R.x * sgnpow(n.x, 2 / EX), R.y * sgnpow(n.y, 2 / EX), R.z * sgnpow(n.z, 2 / EX)))
    def phi_rim(theta):
        zc = (rim_z(theta) - C.z) / R.z; return math.acos(max(-1, min(1, sgnpow(zc, EX / 2))))
    verts = [tuple(C + Vector((0, 0, R.z)))]; faces = []
    for r in range(1, NR + 1):
        t = r / NR
        for s in range(NS):
            th = -math.pi + 2 * math.pi * s / NS; verts.append(tuple(surf_pt(th, phi_rim(th) * t)))
    for s in range(NS): faces.append((0, 1 + s, 1 + (s + 1) % NS))
    for r in range(NR - 1):
        for s in range(NS):
            a = 1 + r * NS + s; b = 1 + r * NS + (s + 1) % NS; faces.append((a, a + NS, b + NS, b))
    shell = E.mesh_obj("CapShell", verts, faces)
    sel(shell); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(shell, [canvas, web, canvas])
    so = shell.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0045; so.offset = -1.0; so.use_even_offset = True
    so.use_rim = True; so.material_offset = 1; so.material_offset_rim = 2
    E.apply_all(shell); E.finish(shell, None, bevel=0.0010, segs=2, smooth_angle=50)
    ss = Surf(shell); parts = [shell]
    def on_shell(theta, z, off):
        d = Vector((math.sin(theta), -math.cos(theta), 0))
        loc, nor = ss.ray(Vector((C.x, C.y, z)) + d * 0.4, -d)
        return loc + nor * off, nor
    # Six gore seams (raised felled seams) crown -> rim, and the top button.
    for g in range(6):
        th = -math.pi + math.pi / 6 + g * math.pi / 3
        path = []; nn = []
        for k in range(1, 15):
            p = surf_pt(th, phi_rim(th) * k / 14); loc, nor = ss.nearest(p)
            path.append(loc + nor * 0.0002); nn.append(nor)
        sm = sweep("Gore", path, nn, [(-0.0003, -0.0030), (0.0006, -0.0020), (0.0009, 0.0), (0.0006, 0.0020), (-0.0003, 0.0030)])
        E.finish(sm, [canvas], smooth_angle=60); parts.append(sm)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.0085, location=(0, 0, 0))
    btn = bpy.context.active_object; btn.scale = (1, 1, 0.42); E.finish(btn, [canvas])
    loc, nor = ss.ray(Vector((C.x, C.y, 1.8)), Vector((0, 0, -1))); E.orient(btn, loc + nor * 0.0015, nor, up=Vector((0, 1, 0))); parts.append(btn)
    # Rim binding.
    rim = []; rn = []
    for s in range(NS * 2):
        th = -math.pi + 2 * math.pi * s / (NS * 2); p = surf_pt(th, phi_rim(th))
        h = Vector((p.x - C.x, p.y - C.y, 0)).normalized(); rim.append(p - Vector((0, 0, 0.0008))); rn.append(h)
    prof = [(0.0040 * math.cos(2 * math.pi * k / 8) - 0.0018, 0.0048 * math.sin(2 * math.pi * k / 8)) for k in range(8)]
    rb = sweep("RimBinding", rim, rn, prof, closed=True, cap=False); E.finish(rb, [web], smooth_angle=70); parts.append(rb)
    # Front peak: stiffened canvas, gently down-curved, with three rows of stitching.
    NA, NL = 20, 6; PK = 42.0; LEN = 0.044
    def peak_pt(i, j):
        th = math.radians(-PK + 2 * PK * i / NA); p = surf_pt(th, phi_rim(th))
        h = Vector((p.x - C.x, p.y - C.y, 0)).normalized()
        L = LEN * math.cos(math.radians(90 * (abs(math.degrees(th)) / PK))) ** 0.55
        r = L * j / NL
        return p + h * (r + 0.002) - Vector((0, 0, 0.16 * r + 0.22 * r * r / max(LEN, 1e-6))) - Vector((0, 0, 0.0015))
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
    E.set_mats(pk, [canvas])
    so = pk.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.004; so.offset = -1.0; E.apply_all(pk)
    E.finish(pk, None, bevel=0.0012, segs=2, smooth_angle=40); parts.append(pk)
    for row in (0.35, 0.6, 0.85):
        pts = []
        for i in range(1, NA):
            th = math.radians(-PK + 2 * PK * i / NA)
            if abs(math.degrees(th)) > PK * 0.92: continue
            q = peak_pt(i, NL * row); pts.append(q + Vector((0, 0, 0.0007)))
        if len(pts) > 3: parts.append(O.tube("PeakStitch", pts, 0.0007, "outfit_cord", seg=4))
    # Vent grommets (two per side).
    for sgn in (-1, 1):
        for deg, dz in ((72, 0.030), (108, 0.026)):
            th = sgn * math.radians(deg); p, n = on_shell(th, rim_z(th) + dz, 0.0)
            bpy.ops.mesh.primitive_torus_add(major_radius=0.0052, minor_radius=0.0016, major_segments=16, minor_segments=6, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
            gr = bpy.context.active_object; gr.name = "Grommet"; E.finish(gr, [steel])
            E.orient(gr, p + n * 0.0008, n); parts.append(gr)
    # Woven label at the back.
    lab = O.patch("CapLabel", ss, Vector((0, C.y + 0.2, rim_z(math.pi) + 0.024)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.040, 0.026, 0.0008, "t1_canvas", thick=0.0, res=0.005, r=0.003)
    E.set_mats(lab, [dec]); E.decal_uv(lab, (0, 192, 512, 512), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(lab)
    # Chin strap over the OUTERMOST head/hair surface (see build_gear_e0.warden_helm).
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
    sprof = [(0, -0.007), (0.0016, -0.007), (0.0016, 0.007), (0, 0.007)]
    for sgn in (-1, 1):
        th = sgn * math.radians(96); a = surf_pt(th, phi_rim(th)) - Vector((0, 0, 0.003))
        j = Vector((sgn * 0.071, -0.094, 1.386))
        raw = [a, a.lerp(j, 0.5) + Vector((sgn * 0.008, 0, 0)), j, Vector((sgn * 0.044, -0.134, 1.352)), Vector((0.0, -0.149, 1.345))]
        path, nors = skin_path(raw, 0.004)
        s = sweep("ChinStrap", path, nors, sprof); s.data.materials.append(strap_m); E.finish(s, None, smooth_angle=60); parts.append(s)
        # Strap end tab sewn under the rim + a steel rivet.
        p0, n0 = path[0], nors[0]
        rv = E.cyl(0.0035, 0.0022, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=12, name="Rivet"); E.finish(rv, [steel], bevel=0.0006, segs=1)
        E.orient(rv, p0 + n0 * 0.0028, n0); parts.append(rv)
        if sgn > 0:   # slider buckle on the wearer's left jaw
            k = len(path) // 2 + 2; pb, nb = path[k], nors[k]; tb = (path[k + 1] - path[k - 1]).normalized()
            bpy.ops.mesh.primitive_torus_add(major_radius=0.010, minor_radius=0.0018, major_segments=20, minor_segments=6, location=(0, 0, 0), rotation=(math.pi / 2, 0, 0))
            sb = bpy.context.active_object; sb.name = "Slider"; sb.scale = (1.0, 1, 0.62); E.finish(sb, [steel])
            bar = E.box((0.017, 0.0024, 0.0022), (0, 0, 0), name="SliderBar"); E.finish(bar, [steel], bevel=0.0005, segs=1)
            g = E.join([sb, bar], "Slider"); E.orient(g, pb + nb * 0.0032, nb, up=tb); parts.append(g)
    parts = [p for p in parts if p]
    cap = E.join(parts, "ShellCap"); E.merge_duplicate_slots(cap)
    sel(cap); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    t = cap.modifiers.new("Tri", "TRIANGULATE"); sel(cap); bpy.ops.object.modifier_apply(modifier="Tri")
    report = {"lod0_tris": tris(cap), "materials": [m.name for m in cap.data.materials], "radii_m": [round(x, 4) for x in R]}
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(cap, [hb])
    buried = 0
    for p, tol in [(q, 0.002) for q in strap_pts] + [(q, 0.0005) for q in strap_edges]:
        d = (p - HC).normalized(); loc, nor = sh_head.ray(HC + d * 0.4, -d)
        if loc is not None and (loc - HC).length > (p - HC).length - tol: buried += 1
    report["strap_points"] = len(strap_pts) + len(strap_edges); report["strap_points_in_hair"] = buried
    for o in (head, hb): bpy.data.objects.remove(o)
    E.rigid_weights(cap, "head"); E.bind(cap, rig, None)
    deterministic(cap)                                  # T1-fix: the repo helmet build was not byte-reproducible
    lod = E.make_lod1(cap, E.LOD1_RATIO); lod.parent = rig
    deterministic(lod)
    report["lod1_tris"] = tris(lod); report["bones"] = ["head"]
    report.update(E.export("gear_helmet_t1", [cap, lod], rig))
    return report

# ================================================================== T2 (E1-B): Scrapplate Vest + Riveted Helm
def rivet(name, surf, p, r=0.0042, off=0.0, n_dir=None):
    """Domed iron rivet head on a surface (nearest point, or a ray along -n_dir)."""
    if n_dir is not None:
        loc, nor = surf.ray(p + n_dir * 0.2, -n_dir)
        if loc is None: loc, nor = surf.nearest(p)
    else:
        loc, nor = surf.nearest(p)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=5, radius=r, location=(0, 0, 0))
    o = bpy.context.active_object; o.name = name; o.scale = (1, 0.45, 1); E.finish(o, [mat("t2_steel")])
    E.orient(o, loc + nor * (off + r * 0.12), nor)
    return o

def plate_on(name, surf, c, right, up, w, h, off, thick=0.003, res=0.011, r=0.010, rivets=(5, 5), inset=0.009):
    """A salvaged steel plate (rounded rect projected on the carrier) with rivet rows near its top /
    bottom edges, riveted THROUGH to the carrier."""
    pl = O.patch(name, surf, c, right, up, w, h, off, "t2_plate", thick=0.0, res=res, r=r)
    s = pl.modifiers.new("Solid", "SOLIDIFY"); s.thickness = thick; s.offset = 1.0; s.use_even_offset = True
    E.apply_all(pl); E.finish(pl, None, bevel=0.0009, segs=1, smooth_angle=40)
    ps = Surf(pl); right = right.normalized(); up = (up - right * up.dot(right)).normalized(); nrm = right.cross(up)
    out = [pl]
    for row, n in ((1, rivets[0]), (-1, rivets[1])):
        for k in range(n):
            u = (k / max(n - 1, 1) - 0.5) * (w - 2 * inset - 0.01)
            out.append(rivet(name + "Rivet", ps, c + right * u + up * row * (h / 2 - inset), n_dir=nrm))
    return out

def over_shoulder(surf, x, c_y, c_z, a0, a1, n, lift):
    """Points over the shoulder at x: angle (deg) in the y-z plane around (x, c_y, c_z), -90 = front."""
    pts = []; nors = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        d = Vector((0, math.sin(a), math.cos(a)))
        loc, nor = surf.ray(Vector((x, c_y, c_z)) + d * 0.4, -d)
        if loc is None: continue
        pts.append(loc + nor * lift); nors.append(nor)
    return pts, nors

def buckle_frame(name, w=0.030, h=0.024, t=0.0026):
    parts = [E.box((w, t, t), (0, 0, (h - t) / 2)), E.box((w, t, t), (0, 0, -(h - t) / 2)),
             E.box((t, t, h), ((w - t) / 2, 0, 0)), E.box((t, t, h), (-(w - t) / 2, 0, 0)), E.box((t * 0.8, t, h), (0, 0, 0))]
    for q in parts: E.finish(q, [mat("t2_steel")], bevel=0.0006, segs=1)
    return E.join(parts, name)

def scrapplate_vest():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    gname = {g.index: g.name for g in body.vertex_groups}
    dom = [gname[max(v.groups, key=lambda g: g.weight).group] if v.groups else "" for v in body.data.vertices]
    bsurf = Surf(body); shirt = E.outfit_shirt()
    leather = mat("t2_leather"); dec = E.pbr("T2_Decals", "t2_decals", 0.6)
    shell = vest_shell(body, dom, bsurf, quilt=0.0, canvas="t2_canvas")    # flat duck carrier (no quilting)
    ss = Surf(shell); parts = [shell]
    for i, loop in enumerate(O.boundary_loops(shell)):     # leather binding
        path = O.resample(O.smooth_path(loop, 4), 0.011); nn = [ss.nearest(p)[1] for p in path]
        prof = [(-0.0012, -0.0095), (0.0022, -0.0085), (0.0032, 0.0), (0.0022, 0.0085), (-0.0012, 0.0095)]
        b = sweep("Binding%d" % i, path, nn, prof, closed=True, cap=False); E.finish(b, [leather], smooth_angle=70); parts.append(b)
    F, B = Vector((0, -1, 0)), Vector((0, 1, 0))
    R_, U = Vector((1, 0, 0)), Vector((0, 0, 1))
    def tilt(deg): a = math.radians(deg); return Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
    # Front: lamellar belly plates (three, slightly askew: cut from different scrap) + two chest plates.
    for k, (z, w, h, deg) in enumerate(((0.998, 0.200, 0.066, 1.5), (1.070, 0.196, 0.064, -2.0), (1.138, 0.176, 0.058, 1.0))):
        r, u = tilt(deg); parts += plate_on("BellyPlate%d" % k, ss, Vector((0, -0.3, z)), r, u, w, h, 0.0016)
    for sg in (1, -1):
        r, u = tilt(-4 * sg); parts += plate_on("ChestPlate", ss, Vector((sg * 0.057, -0.3, 1.180)), r, u, 0.066, 0.046, 0.0016, rivets=(2, 2), r=0.008)
    # Back: two big plates.
    for k, (z, h, deg) in enumerate(((1.035, 0.110, -1.0), (1.160, 0.110, 1.5))):
        r, u = tilt(deg); r = Vector((-r.x, 0, r.z))
        parts += plate_on("BackPlate%d" % k, ss, Vector((0, 0.3, z)), r, u, 0.190, h, 0.0016, rivets=(5, 5))
    # Stencil on the top belly plate's neighbour (the middle one): decal over the paint.
    sten = O.patch("PlateStencil", ss, Vector((0, -0.3, 1.070)), R_, U, 0.120, 0.0225, 0.0016 + 0.0032, "t2_plate", thick=0.0, res=0.006, r=0.002)
    E.set_mats(sten, [dec]); E.decal_uv(sten, (0, 0, 1024, 192), R_, U); parts.append(sten)
    # Leather shoulder straps (over the carrier straps) with an iron buckle on the chest.
    for sg in (1, -1):
        x = sg * (NECK_X + ARM_X) / 2
        pts, nn = over_shoulder(ss, x, -0.012, 1.19, -62, 58, 22, 0.0012)
        st = sweep("ShoulderStrap", pts, nn, rrect(0.0030, 0.022, 0.0010, 1)); E.finish(st, [leather], smooth_angle=60); parts.append(st)
        k = 3; bk = buckle_frame("ShoulderBuckle", 0.028, 0.022); E.orient(bk, pts[k] + nn[k] * 0.0035, nn[k], up=(pts[k + 1] - pts[k - 1]).normalized()); parts.append(bk)
    # Side cinch straps (leather) with iron buckles; care tag on the hip.
    for sg in (1, -1):
        pts, nn = around(ss, 0.975, -40, 58, 20, sg, 0.0012)
        st = sweep("Cinch", pts, nn, rrect(0.0028, 0.022, 0.0010, 1)); E.finish(st, [leather], smooth_angle=60); parts.append(st)
        bk = buckle_frame("CinchBuckle"); E.orient(bk, pts[1] + nn[1] * 0.0035, nn[1]); parts.append(bk)
    tag = O.patch("CareTag", ss, Vector((0.122, -0.2, 0.990)), Vector((0.8, -0.6, 0)), U, 0.044, 0.028, 0.0016, "t2_canvas", thick=0.0, res=0.006, r=0.002)
    E.set_mats(tag, [dec]); E.decal_uv(tag, (512, 192, 1024, 512), Vector((0.8, -0.6, 0)), U); parts.append(tag)
    parts = [q for q in parts if q]
    print("PARTS", sorted(((tris(q), q.name) for q in parts), reverse=True)[:12])
    vest = E.join(parts, "ScrapplateVest"); E.merge_duplicate_slots(vest)
    sel(vest); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vest.modifiers.new("Tri", "TRIANGULATE"); sel(vest); bpy.ops.object.modifier_apply(modifier="Tri")
    report = {"lod0_tris": tris(vest), "materials": [m.name for m in vest.data.materials]}
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(vest, [body])
    report["shirt_clearance_m"], report["verts_inside_shirt"] = E.layer_clearance(vest, shirt, body)
    bpy.data.objects.remove(shirt)
    E.transfer_weights(vest, body, {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"})
    E.bind(vest, rig, None)
    lod = E.make_lod1(vest, E.LOD1_RATIO); lod.parent = rig
    report["lod1_tris"] = tris(lod); report["bones"] = sorted(g.name for g in vest.vertex_groups)
    report.update(E.export("gear_body_armor_t2", [vest, lod], rig))
    return report

def riveted_helm():
    """Salvage-steel kettle helm: one fitted shell with four riveted seam straps, a riveted brow band,
    a flared rolled brim, a riveted crown disc, leather liner rim, leather chin strap over the hair."""
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    hair = [bpy.data.objects["hair_short02_v1"]]
    head = E.proxy_from([body], "HeadProxy", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.12)
    hb = E.proxy_from([body] + hair, "HeadHair", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.13)
    plate, leather, iron = mat("t2_plate"), mat("t2_leather"), mat("t2_steel")
    strap_m = E.pbr("T2_Strap", "t2_leather", 0.9); dec = E.pbr("T2_Decals", "t2_decals", 0.6)
    C = Vector((0.0, -0.046, 1.450)); EX = 2.15
    def sgnpow(v, p): return math.copysign(abs(v) ** p, v)
    def rim_z(theta):   # deeper than the cap: covers the temples and the back of the skull
        a = abs(math.degrees(theta))
        keys = [(0, 1.500), (30, 1.497), (55, 1.486), (72, 1.470), (100, 1.462), (130, 1.444), (155, 1.428), (180, 1.420)]
        for (a0, z0), (a1, z1) in zip(keys, keys[1:]):
            if a <= a1:
                t = (a - a0) / (a1 - a0); t = t * t * (3 - 2 * t); return z0 + (z1 - z0) * t
        return keys[-1][1]
    R = Vector((0.095, 0.106, 0.104))
    hpts = [v for v in Surf(hb).v if v.z > 1.40]
    def f(p, R):
        d = p - C; return abs(d.x / R.x) ** EX + abs(d.y / R.y) ** EX + abs(d.z / R.z) ** EX
    for _ in range(40):
        worst = max(f(p + (p - C).normalized() * 0.010, R) for p in hpts if p.z > rim_z(math.atan2(p.x, -p.y)) - 0.01)
        if worst <= 1.0: break
        R = R * (worst ** (1 / EX)) ** 0.5
    NS, NR = 48, 13
    def surf_pt(theta, phi):
        n = Vector((math.sin(phi) * math.sin(theta), -math.sin(phi) * math.cos(theta), math.cos(phi)))
        return C + Vector((R.x * sgnpow(n.x, 2 / EX), R.y * sgnpow(n.y, 2 / EX), R.z * sgnpow(n.z, 2 / EX)))
    def phi_rim(theta):
        zc = (rim_z(theta) - C.z) / R.z; return math.acos(max(-1, min(1, sgnpow(zc, EX / 2))))
    verts = [tuple(C + Vector((0, 0, R.z)))]; faces = []
    for r in range(1, NR + 1):
        for s_ in range(NS):
            th = -math.pi + 2 * math.pi * s_ / NS; verts.append(tuple(surf_pt(th, phi_rim(th) * r / NR)))
    for s_ in range(NS): faces.append((0, 1 + s_, 1 + (s_ + 1) % NS))
    for r in range(NR - 1):
        for s_ in range(NS):
            a = 1 + r * NS + s_; b = 1 + r * NS + (s_ + 1) % NS; faces.append((a, a + NS, b + NS, b))
    shell = E.mesh_obj("HelmShell", verts, faces)
    sel(shell); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(shell, [plate, leather, plate])
    so = shell.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0040; so.offset = -1.0; so.use_even_offset = True
    so.use_rim = True; so.material_offset = 1; so.material_offset_rim = 2
    E.apply_all(shell); E.finish(shell, None, bevel=0.0009, segs=2, smooth_angle=50)
    ss = Surf(shell); parts = [shell]
    # Four seam straps crown -> brow band, riveted.
    for g in range(4):
        th = -math.pi + math.pi / 4 + g * math.pi / 2
        path = []; nn = []
        for k in range(2, 13):
            p = surf_pt(th, phi_rim(th) * k / 13 * 0.97); loc, nor = ss.nearest(p); path.append(loc + nor * 0.0003); nn.append(nor)
        sm = sweep("SeamStrap", path, nn, rrect(0.0022, 0.016, 0.0008, 1)); E.finish(sm, [plate], smooth_angle=60); parts.append(sm)
        st = Surf(sm)
        for k in range(1, len(path) - 2, 3): parts.append(rivet("SeamRivet", st, path[k] + nn[k] * 0.002, r=0.0034))
    # Crown disc + 6 rivets.
    loc, nor = ss.ray(Vector((C.x, C.y, 1.8)), Vector((0, 0, -1)))
    disc = E.cyl(0.032, 0.0028, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=28, name="CrownDisc"); E.finish(disc, [plate], bevel=0.0008, segs=1)
    E.orient(disc, loc + nor * 0.0006, nor, up=Vector((0, 1, 0))); parts.append(disc)
    dsf = Surf(disc)
    for k in range(6):
        a = 2 * math.pi * k / 6; q = loc + Vector((math.cos(a) * 0.022, math.sin(a) * 0.022, 0.01))
        parts.append(rivet("CrownRivet", dsf, q, r=0.0032, n_dir=Vector((0, 0, 1))))
    # Riveted brow band just above the rim, and a rolled flared brim.
    band = []; bn = []; brim = []; brn = []
    for s_ in range(NS * 2):
        th = -math.pi + 2 * math.pi * s_ / (NS * 2)
        p = surf_pt(th, phi_rim(th)); h = Vector((p.x - C.x, p.y - C.y, 0)).normalized()
        q = surf_pt(th, phi_rim(th) * 0.90); loc, nor = ss.nearest(q); band.append(loc + nor * 0.0003); bn.append(nor)
        brim.append(p + h * 0.004 - Vector((0, 0, 0.001))); brn.append(h)
    bd = sweep("BrowBand", band, bn, rrect(0.0026, 0.024, 0.0009, 1), closed=True, cap=False); E.finish(bd, [plate], smooth_angle=60); parts.append(bd)
    bsf = Surf(bd)
    for k in range(0, NS * 2, 6): parts.append(rivet("BandRivet", bsf, band[k] + bn[k] * 0.003, r=0.0036))
    prof = [(0.0048 * math.cos(2 * math.pi * k / 8) - 0.001, 0.0040 * math.sin(2 * math.pi * k / 8)) for k in range(8)]
    rb = sweep("RolledBrim", brim, brn, prof, closed=True, cap=False); E.finish(rb, [plate], smooth_angle=70); parts.append(rb)
    # Stamped maker plate at the back.
    lab = O.patch("MakerPlate", ss, Vector((0, C.y + 0.2, rim_z(math.pi) + 0.045)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.040, 0.026, 0.0012, "t2_plate", thick=0.0, res=0.005, r=0.003)
    E.set_mats(lab, [dec]); E.decal_uv(lab, (0, 192, 512, 512), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(lab)
    # Leather chin strap over the outermost hair (same placement as the T1 cap / T3 helm).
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
    def skin_path(raw, off, n=6, half_w=0.008):
        path = []; nors = []
        for i in range(len(raw) - 1):
            for s_ in range(n):
                q, m = outer(raw[i].lerp(raw[i + 1], s_ / n), off); path.append(q); nors.append(m)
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
    sprof = [(0, -0.008), (0.0022, -0.008), (0.0022, 0.008), (0, 0.008)]
    for sgn in (-1, 1):
        th = sgn * math.radians(96); a = surf_pt(th, phi_rim(th)) - Vector((0, 0, 0.003))
        j = Vector((sgn * 0.071, -0.094, 1.386))
        raw = [a, a.lerp(j, 0.5) + Vector((sgn * 0.008, 0, 0)), j, Vector((sgn * 0.044, -0.134, 1.352)), Vector((0.0, -0.149, 1.345))]
        path, nors = skin_path(raw, 0.004)
        s = sweep("ChinStrap", path, nors, sprof); s.data.materials.append(strap_m); E.finish(s, None, smooth_angle=60); parts.append(s)
        p0, n0 = path[0], nors[0]
        rv = E.cyl(0.0040, 0.0024, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=12, name="StrapRivet"); E.finish(rv, [iron], bevel=0.0006, segs=1)
        E.orient(rv, p0 + n0 * 0.003, n0); parts.append(rv)
        if sgn > 0:
            k = len(path) // 2 + 2; pb, nb = path[k], nors[k]; tb = (path[k + 1] - path[k - 1]).normalized()
            g = buckle_frame("ChinBuckle", 0.022, 0.020, 0.0022); E.orient(g, pb + nb * 0.0034, nb, up=tb); parts.append(g)
    parts = [q for q in parts if q]
    print("PARTS", sorted(((tris(q), q.name) for q in parts), reverse=True)[:12])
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
    if TIER == 2:
        if which in ("", "vest"): report["gear_body_armor_t2"] = scrapplate_vest()
        if which in ("", "helmet"): report["gear_helmet_t2"] = riveted_helm()
    else:
        if which in ("", "vest"): report["gear_body_armor_t1"] = padded_vest()
        if which in ("", "helmet"): report["gear_helmet_t1"] = shell_cap()
    for k in report: report[k]["tool"] = "tools/blender_midstyle/build_gear_e1.py (gear art %s)" % ("E1-A" if TIER == 1 else "E1-B, GEAR_E1_TIER=2")
    print("GEAR_E1", json.dumps(report))
    rp = os.path.join(E.OUT, "BUILD-REPORT.json")
    old = json.load(open(rp)) if os.path.exists(rp) else {}
    old.update(report); json.dump(old, open(rp, "w"), indent=1)
