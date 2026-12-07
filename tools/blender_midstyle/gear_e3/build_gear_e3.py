# E3 clothing wave: jacket, pants, gloves, boots for T1-T4.
# Offset shells of the Appearance-Proof ProofBody (same method as tools/blender_midstyle/build_outfit.py),
# skinned to the 53-bone rig, LOD1 at 40%, shared per-tier PBR sets (no new 2048 textures).
# The jacket torso is clamped under every repaired E1 vest.
#   GEAR_E3_TIER=1 GEAR_E3_OUT=... GEAR_E3_ONLY=jacket,pants,gloves,boots \
#   blender -b --factory-startup -P build_gear_e3.py
import bpy, bmesh, math, os, json, sys, shutil, importlib.util
from mathutils import Vector, Matrix, geometry
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "fit_check")))
try:
    import gear_scene as GS
except Exception:
    GS = None
spec = importlib.util.spec_from_file_location("e0", os.path.join(HERE, "build_gear_e0.py"))
E = importlib.util.module_from_spec(spec); spec.loader.exec_module(E)
# corrected mirrored placement (same fix as E2)
fixp = os.path.join(HERE, "gear_orient_fix.py")
if os.path.isfile(fixp):
    fx = importlib.util.spec_from_file_location("gear_orient_fix", fixp)
    importlib.util.module_from_spec(fx).loader.exec_module(fx) if False else None
    specf = importlib.util.spec_from_file_location("gof", fixp)
    gof = importlib.util.module_from_spec(specf); specf.loader.exec_module(gof)

speco = importlib.util.spec_from_file_location("outfit", os.path.join(HERE, "build_outfit.py"))
O = importlib.util.module_from_spec(speco); speco.loader.exec_module(O)

TIER = int(os.environ.get("GEAR_E3_TIER", "1"))
ONLY = [s for s in os.environ.get("GEAR_E3_ONLY", "jacket,pants,gloves,boots").split(",") if s]
HANDOFF = os.environ.get("GEAR_E3_HANDOFF", "/workspace/artie_handoff")
WORKROOT = os.environ.get("GEAR_E3_ROOT", "/workspace/artie/gear_e3/root")
OUT = os.environ.get("GEAR_E3_OUT", os.path.join(HANDOFF, "gear_e3", "t%d" % TIER, "raid", "assets", "gear", "t%d" % TIER))
TEXSRC = {
    1: os.path.join(HANDOFF, "gear_t1_fix/raid/assets/gear/t1/textures"),
    2: os.path.join(HANDOFF, "gear_t2/raid/assets/gear/t2/textures"),
    3: os.path.join(HANDOFF, "gear_t3_fix/raid/assets/gear/t3/textures"),
    4: os.path.join(HANDOFF, "gear_t4/raid/assets/gear/t4/textures"),
}
# T3 textures may live in the repo if the handoff set is a pointer; fall back.
if TIER == 3 and not os.path.isdir(TEXSRC[3]):
    TEXSRC[3] = "/workspace/settlement_bundle/repo/raid/assets/gear/t3/textures"
if TIER == 1 and not os.path.isdir(TEXSRC[1]):
    TEXSRC[1] = "/workspace/settlement_bundle/repo/raid/assets/gear/t1/textures"

E.ROOT = WORKROOT
E.RIG = os.path.join(WORKROOT, "models", "Appearance-Proof.glb")
E.OUT = OUT
E.TEX = os.environ.get("GEAR_E3_TEX", "/tmp/gear_e3_tex_t%d" % TIER)
E.TMP = os.environ.get("GEAR_E3_TMP", "/tmp/gear_e3_export_t%d" % TIER)
os.makedirs(E.TEX, exist_ok=True)
# outfit.py imported its own copy of e0; keep both modules on the same TEX / TILE / pbr
O.E.TEX = E.TEX; O.E.OUT = E.OUT; O.E.TMP = E.TMP; O.E.ROOT = E.ROOT; O.E.TILE.update(E.TILE)
# Always COPY textures into the temp dir. Never symlink into a repo (a later
# cleanup that followed a textures/ symlink deleted repo T1 jpgs; they were restored).
for fn in os.listdir(TEXSRC[TIER]):
    if fn.endswith((".jpg", ".png")):
        dst = os.path.join(E.TEX, fn)
        src = os.path.join(TEXSRC[TIER], fn)
        if os.path.islink(dst):
            os.remove(dst)
        if not os.path.isfile(dst):
            shutil.copy2(src, dst)

# material tiles (metres per UV unit), copied from E0/E1/E2
E.TILE = {
    "t1_canvas": 0.28, "t1_webbing": 0.10, "t1_steel": 0.08, "t1_decals": 0.20,
    "t2_canvas": 0.28, "t2_leather": 0.22, "t2_steel": 0.08, "t2_plate": 0.20, "t2_decals": 0.20,
    "t3_cordura": 0.35, "t3_webbing": 0.10, "t3_polymer": 0.12, "t3_steel": 0.08, "t3_shell": 0.30,
    "t3_loop": 0.15, "t3_decals": 0.20,
    "t4_fabric": 0.28, "t4_weave": 0.22, "t4_copper": 0.08, "t4_polymer": 0.12, "t4_decals": 0.20,
}

VESTS = {
    1: os.path.join(HANDOFF, "gear_t1_fix/raid/assets/gear/t1/gear_body_armor_t1.gltf"),
    2: os.path.join(HANDOFF, "gear_t2/raid/assets/gear/t2/gear_body_armor_t2.gltf"),
    3: os.path.join(HANDOFF, "gear_t3_fix/raid/assets/gear/t3/gear_body_armor_t3.gltf"),
    4: os.path.join(HANDOFF, "gear_t4/raid/assets/gear/t4/gear_body_armor_t4.gltf"),
}

NAMES = {
    "jacket": ["WorkJacket", "LinedJacket", "RipstopShell", "StormweaveShell"],
    "pants": ["WorkTrousers", "ReinforcedTrousers", "RipstopTrousers", "StormweaveTrousers"],
    "gloves": ["KnitGloves", "LeatherGloves", "InsulatedGloves", "ShockproofGauntlets"],
    "boots": ["TrailBoots", "HobnailBoots", "DropBoots", "ShockstepBoots"],
}
BUDGET = {"jacket": 14000, "pants": 10000, "gloves": 5000, "boots": 8000}

def mats_for(tier):
    if tier == 1:
        return {"cloth": ("T1_Canvas", "t1_canvas"), "trim": ("T1_Webbing", "t1_webbing"),
                "hard": ("T1_Steel", "t1_steel"), "alt": ("T1_Webbing", "t1_webbing")}
    if tier == 2:
        return {"cloth": ("T2_Canvas", "t2_canvas"), "trim": ("T2_Leather", "t2_leather"),
                "hard": ("T2_Steel", "t2_steel"), "alt": ("T2_Plate", "t2_plate")}
    if tier == 3:
        return {"cloth": ("T3_Cordura", "t3_cordura"), "trim": ("T3_Webbing", "t3_webbing"),
                "hard": ("T3_Steel", "t3_steel"), "alt": ("T3_Polymer", "t3_polymer")}
    return {"cloth": ("T4_Fabric", "t4_fabric"), "trim": ("T4_Weave", "t4_weave"),
            "hard": ("T4_Copper", "t4_copper"), "alt": ("T4_Polymer", "t4_polymer")}

def M(kind):
    n, tex = MATS[kind]
    return E.pbr(n, tex)

sel, tris, mesh_obj, sweep, rrect, Surf = E.sel, E.tris, E.mesh_obj, E.sweep, E.rrect, E.Surf
ARMS = ("lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")
FINGERS = ("thumb", "index", "middle", "ring", "pinky")
LEGS = ("thigh", "calf", "foot", "ball")
JACKET_HEM = 0.875
JACKET_WRIST = 0.92          # fraction along lowerarm (0 at elbow, 1 at wrist)
PANT_Z = 0.145
WAIST_Z = 0.860
BOOT_Z = {1: 0.210, 2: 0.215, 3: 0.245, 4: 0.230}
COLLAR_C = Vector((0, 0, 1.308)); COLLAR_N = Vector((0, -0.32, 1)).normalized()

def body_data():
    return O.body_data()

def wrist_plane(bones, side):
    h, t = bones["lowerarm_" + side]
    p = h.lerp(t, JACKET_WRIST)
    return p, (t - h).normalized()

def jacket_region(p, dom, bones):
    if any(dom.startswith(l) for l in LEGS) or dom in ("head",) or any(dom.startswith(f) for f in FINGERS):
        return False
    if p.z < JACKET_HEM: return False
    if (p - COLLAR_C).dot(COLLAR_N) > 0: return False
    if dom.startswith("hand"):
        return False
    if dom.startswith("lowerarm"):
        P, d = wrist_plane(bones, dom[-1])
        return (p - P).dot(d) < 0
    return True

def pants_region(p, dom, bones):
    if any(dom.startswith(a) for a in ARMS) or dom.startswith("upperarm") or dom in ("head", "neck_01"):
        return False
    if any(dom.startswith(f) for f in FINGERS): return False
    return PANT_Z < p.z < WAIST_Z

def boot_region(p, dom, bones, ztop):
    return p.z < ztop and any(dom.startswith(l) for l in ("calf", "foot", "ball"))

def glove_region(p, dom, bones):
    if any(dom.startswith(f) for f in FINGERS) or dom.startswith("hand"): return True
    if dom.startswith("lowerarm"):
        h, t = bones["lowerarm_" + dom[-1]]
        # cuff overlaps the last 8 cm of the forearm
        return (p - t).length < 0.08
    return False

def jacket_planes(bones):
    out = [(Vector((0, 0, JACKET_HEM)), Vector((0, 0, -1))), (COLLAR_C, COLLAR_N)]
    for s in ("l", "r"): out.append(wrist_plane(bones, s))
    return out

def offset_jacket(p, nor=None):
    # Sleeves fuller; torso close to the shirt so it stays under every vest.
    if p.z < 0.94:
        base = 0.016
    elif abs(p.x) > 0.16 or (nor is not None and abs(nor.x) > 0.55 and p.z < 1.28 and abs(p.x) > 0.13):
        base = 0.018
    else:
        base = 0.0115
    # corrective inflate at the armpit (LBS collapses here in walk/sprint/crouch)
    ax = abs(p.x)
    if 0.98 < p.z < 1.24 and 0.10 < ax < 0.20 and -0.10 < p.y < 0.10:
        w = (1.0 - abs(p.z - 1.11) / 0.13) * (1.0 - abs(ax - 0.145) / 0.055)
        base += 0.007 * max(0.0, min(1.0, w))
    return base

def offset_pants(p, nor=None):
    e = O._lerp_z(p.z, [(0.90, 0.004), (0.86, 0.009), (0.74, 0.017), (0.62, 0.022),
                        (0.44, 0.024), (0.32, 0.018), (0.27, 0.014), (0.16, 0.008)])
    if nor is not None and p.z < 0.80:
        inward = max(0.0, -math.copysign(1.0, p.x) * nor.x)
        e *= 1.0 - inward * 0.7
    base = 0.011 + e
    # front rise: bridge the crotch so a crouch does not pull the cloth into the skin
    if abs(p.x) < 0.08 and 0.70 < p.z < 0.88 and p.y < 0.04:
        env = (1.0 - abs(p.x) / 0.08) * min(1.0, (p.z - 0.70) / 0.05, (0.88 - p.z) / 0.05)
        base += 0.014 * max(0.0, env)
    # knee ease (walk/sprint fold)
    if 0.36 < p.z < 0.54:
        env = min(1.0, (p.z - 0.36) / 0.05, (0.54 - p.z) / 0.05)
        base += 0.005 * env
    # ankle ease above the boot collar
    if 0.16 < p.z < 0.24:
        env = min(1.0, (p.z - 0.16) / 0.03, (0.24 - p.z) / 0.03)
        base += 0.004 * env
    # anterior mid-thigh only (rest z ~0.58-0.68): this panel folds up under
    # the T3 Bulwark hem in a deep squat. Do not flatten the upper thigh
    # (walk skin lives there).
    if 0.52 < p.z < 0.68 and p.y < -0.08:
        base = min(base, 0.006)
    # front waist: a modest offset (the T3 poke is mid-thigh, not the hem)
    if p.z > 0.84 and p.y < -0.02:
        base = min(base, 0.015)
    return base

def offset_boots(p):
    # shaft a little fuller than the default outfit boot; sole stays close
    if p.z > 0.12: return 0.028
    if p.z > 0.06: return 0.018
    return 0.013

def offset_gloves(p):
    return 0.0085

def shell_from(name, body, keep_fn, planes, offset_fn, smooth_iter=10, smooth_fac=0.45, subdivide=False):
    o = body.copy(); o.data = body.data.copy(); o.name = name; o.data.name = name
    bpy.context.scene.collection.objects.link(o)
    if o.data.shape_keys: o.shape_key_clear()
    bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table()
    keep = [keep_fn(body.matrix_world @ v.co, v.index) for v in bm.verts]
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context="VERTS")
    for _ in range(2):
        lone = [v for v in bm.verts if len(v.link_faces) < 2]
        if lone: bmesh.ops.delete(bm, geom=lone, context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    if subdivide:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True, smooth=0.0)
    def snap(v):
        if not planes: return
        best = min(planes, key=lambda pl: abs((v.co - pl[0]).dot(pl[1])))
        dd = (v.co - best[0]).dot(best[1])
        if abs(dd) < 0.03: v.co -= best[1] * dd
    def push():
        for v in bm.verts:
            loc, nor = BSURF.nearest(v.co)
            if loc is None: continue
            want = offset_fn(v.co, nor)
            s = (v.co - loc).dot(nor)
            if s < want: v.co += nor * (want - s)
    for v in bm.verts:
        if v.is_boundary: snap(v)
    push()
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(smooth_iter):
        if inner: bmesh.ops.smooth_vert(bm, verts=inner, factor=smooth_fac, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bm.verts:
            if v.is_boundary: snap(v)
        push()
    bm.to_mesh(o.data); bm.free(); o.data.update()
    for md in list(o.modifiers):
        if md.type != "ARMATURE": o.modifiers.remove(md)
    sel(o); bpy.ops.object.shade_smooth()
    return o

def load_vests():
    vests = []
    for t, path in VESTS.items():
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        meshes = [o for o in new if o.type == "MESH" and not o.name.endswith("_LOD1") and "Icosphere" not in o.name]
        # pick the largest
        meshes.sort(key=lambda o: len(o.data.polygons), reverse=True)
        o = meshes[0]
        for md in list(o.modifiers): o.modifiers.remove(md)
        o.parent = None
        for x in new:
            if x is not o and x.name not in ("AppearanceProofRig", "ProofBody"):
                try: bpy.data.objects.remove(x, do_unlink=True)
                except: pass
        vests.append((t, o, Surf(o)))
    return vests

def load_rigs():
    """E2 tactical rigs (rest pose) so the jacket can be clamped under the
    tightest strap as well as the vest. Read-only import from gear_e2."""
    rigs = []
    for t in (1, 2, 3, 4):
        path = os.path.join(HANDOFF, "gear_e2/t%d/raid/assets/gear/t%d/gear_tactical_rig_t%d.gltf" % (t, t, t))
        if not os.path.isfile(path):
            print("RIG_MISSING", path); continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        meshes = [o for o in new if o.type == "MESH" and not o.name.endswith("_LOD1") and "Icosphere" not in o.name]
        meshes.sort(key=lambda o: len(o.data.polygons), reverse=True)
        o = meshes[0]
        for md in list(o.modifiers): o.modifiers.remove(md)
        o.parent = None
        for x in new:
            if x is not o:
                try: bpy.data.objects.remove(x, do_unlink=True)
                except: pass
        rigs.append(("rig%d" % t, o, Surf(o)))
        print("LOADED_RIG", t, o.name, len(o.data.polygons))
    return rigs

def height(p):
    loc, nor = BSURF.nearest(p)
    if loc is None: return None, None
    return (p - loc).dot(nor), nor

def clamp_under_vests(obj, vests, margin=0.003):
    """Ray from the skin through each jacket vert: pull it under the first vest hit."""
    trees = []
    for t, o, s in vests:
        vs = [o.matrix_world @ v.co for v in o.data.vertices]
        fs = [tuple(p.vertices) for p in o.data.polygons]
        trees.append((t, BVHTree.FromPolygons(vs, fs)))
    hits = {t: 0 for t, _, _ in vests}; worst = {t: 0.0 for t, _, _ in vests}
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        if p.z < 0.90 or p.z > 1.38: continue
        loc, nor = BSURF.nearest(p)
        if loc is None: continue
        outward = p - loc
        if outward.length < 1e-6: outward = nor
        else: outward = outward.normalized()
        h = (p - loc).length
        cap = None; src = None
        origin = loc + outward * 0.001
        for t, tree in trees:
            hit = tree.ray_cast(origin, outward)
            if hit[0] is None: continue
            vd = (hit[0] - loc).length
            if cap is None or vd < cap:
                cap, src = vd, t
        if cap is None: continue
        target = max(0.007, cap - margin)
        if h > target + 1e-4:
            w = loc + outward * target
            v.co = obj.matrix_world.inverted() @ w
            hits[src] += 1; worst[src] = min(worst[src], target - h)
    obj.data.update()
    return {t: {"moved": hits[t], "worst_adjust_m": round(worst[t], 4)} for t in hits}

def decimate_to(obj, target_tris):
    t0 = tris(obj)
    if t0 <= target_tris: return t0
    d = obj.modifiers.new("Decimate", "DECIMATE"); d.decimate_type = "COLLAPSE"; d.ratio = max(0.15, target_tris / max(1, t0))
    sel(obj); bpy.ops.object.modifier_apply(modifier="Decimate")
    return tris(obj)


def unify_mats(obj):
    groups = {}
    for i, sl in enumerate(obj.material_slots):
        m = sl.material
        if not m: continue
        key = (m.get("tex") or m.name.split(".")[0]).lower().replace("t1_canvas","t1_canvas").replace("t1_webbing","t1_webbing")
        for kind, (dn, t) in MATS.items():
            if m.name.split(".")[0] in (dn, t) or m.get("tex") == t: key = t; break
        groups.setdefault(key, []).append((i, m))
    keeper = {}
    for key, lst in groups.items():
        pref = None
        for i, m in lst:
            if m.name.split(".")[0] in [MATS[k][0] for k in MATS]: pref = m
        keeper[key] = pref or lst[0][1]
    new = list(keeper.values())
    old = list(obj.data.materials)
    index_map = {}
    for i, m in enumerate(old):
        key = m.get("tex") if m else None
        if key is None and m:
            for kind, (dn, t) in MATS.items():
                if m.name.split(".")[0] in (dn, t): key = t; break
            if key is None: key = m.name.split(".")[0]
        if m and key in keeper:
            index_map[i] = new.index(keeper[key])
        elif m:
            if m not in new: new.append(m)
            index_map[i] = new.index(m)
    for p in obj.data.polygons:
        p.material_index = index_map.get(p.material_index, p.material_index)
    obj.data.materials.clear()
    for m in new: obj.data.materials.append(m)
    E.merge_duplicate_slots(obj)


def lift_out_of_skin(obj, body, min_off=0.008):
    """Keep clothing at least min_off outside the body (vest clamp can overshoot into skin)."""
    sf = Surf(body); n = 0
    bm = bmesh.new(); bm.from_mesh(obj.data); bm.verts.ensure_lookup_table()
    for v in bm.verts:
        loc, nor = sf.nearest(v.co)
        if loc is None or nor is None: continue
        nor = nor.normalized()
        sd = (v.co - loc).dot(nor)
        if sd < min_off:
            v.co = loc + nor * min_off; n += 1
    bm.to_mesh(obj.data); bm.free(); obj.data.update()
    return n

def enforce_offset(obj, body, offset_fn, min_off=0.008):
    """Shrinkwrap-style push: every vert sits at least max(min_off, offset_fn) along the skin normal."""
    sf = Surf(body); n = 0
    bm = bmesh.new(); bm.from_mesh(obj.data); bm.verts.ensure_lookup_table()
    for v in bm.verts:
        loc, nor = sf.nearest(v.co)
        if loc is None or nor is None: continue
        nor = nor.normalized()
        want = max(min_off, offset_fn(v.co, nor))
        sd = (v.co - loc).dot(nor)
        if sd < want:
            v.co = loc + nor * want; n += 1
    bm.to_mesh(obj.data); bm.free(); obj.data.update()
    return n


POSES_FIT = [("idle", 0.0), ("walk", math.pi / 2), ("walk", -math.pi / 2),
             ("sprint", math.pi / 2), ("sprint", -math.pi / 2), ("crouch", 0.0)]

def _invert_skin(posed_local, vert, obj, rig):
    """Approximate rest-space position of a posed (object-local) coordinate."""
    acc = Vector((0, 0, 0)); wsum = 0.0
    for g in vert.groups:
        if g.weight <= 1e-6: continue
        name = obj.vertex_groups[g.group].name
        pb = rig.pose.bones.get(name)
        if pb is None: continue
        # deformed = bone.matrix @ bone.matrix_local.inverted() @ rest
        M = pb.bone.matrix_local @ pb.matrix.inverted()
        acc += g.weight * (M @ posed_local)
        wsum += g.weight
    return acc / wsum if wsum > 1e-6 else posed_local

def pose_inflate_vs_skin(obj, body, rig, min_off=0.010, cap=0.040):
    """Bake a rest-pose envelope: for each fit pose, shrinkwrap the deformed mesh
    out of the skin and invert that push back to rest. Keeps clothing outside the
    body in idle/walk/sprint/crouch without runtime shapekeys."""
    if GS is None:
        print("POSE_INFLATE skipped (no gear_scene)"); return 0
    rest_surf = Surf(body)
    best = [v.co.copy() for v in obj.data.vertices]
    best_h = []
    for v in obj.data.vertices:
        loc, nor = rest_surf.nearest(v.co)
        best_h.append((v.co - loc).dot(nor) if loc is not None else 0.0)
    moved = 0
    for kind, ph in POSES_FIT:
        GS.apply_pose(rig, kind, ph, torso_gear=True)
        dg = bpy.context.evaluated_depsgraph_get()
        be = body.evaluated_get(dg); bme = be.to_mesh()
        bvs = [be.matrix_world @ v.co for v in bme.vertices]
        bfs = [tuple(p.vertices) for p in bme.polygons]
        tree = BVHTree.FromPolygons(bvs, bfs)
        oe = obj.evaluated_get(dg); ome = oe.to_mesh()
        inv_w = oe.matrix_world.inverted()
        for i, ev in enumerate(ome.vertices):
            p = oe.matrix_world @ ev.co
            loc, nor, fi, dist = tree.find_nearest(p)
            if loc is None or nor is None: continue
            nor = nor.normalized()
            sd = (p - loc).dot(nor)
            if sd >= min_off: continue
            target_w = loc + nor * min_off
            posed_local = inv_w @ target_w
            rest_local = _invert_skin(posed_local, obj.data.vertices[i], obj, rig)
            rloc, rnor = rest_surf.nearest(rest_local)
            if rloc is None or rnor is None: continue
            rnor = rnor.normalized()
            # clamp inflation
            h = (rest_local - rloc).dot(rnor)
            if h > cap:
                rest_local = rloc + rnor * cap; h = cap
            if h > best_h[i] + 1e-5:
                best[i] = rest_local; best_h[i] = h; moved += 1
        be.to_mesh_clear(); oe.to_mesh_clear()
    GS.reset(rig)
    for i, v in enumerate(obj.data.vertices):
        v.co = best[i]
    obj.data.update()
    print("POSE_INFLATE", obj.name, "updates", moved, "max_h_mm", round(max(best_h) * 1000, 1))
    return moved


def import_skinnable_layers(paths, rig):
    """Import vest/rig glTFs, retarget their armature modifiers to our rig, hide them."""
    out = []
    for path in paths:
        if not path or not os.path.isfile(path):
            print("LAYER_MISSING", path); continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            if o.type == "ARMATURE":
                o.hide_render = True; o.hide_viewport = True
                continue
            if o.type != "MESH":
                continue
            if "_LOD1" in o.name or "Icosphere" in o.name or "Ico" in o.name:
                o.hide_render = True; o.hide_viewport = True
                continue
            for md in o.modifiers:
                if md.type == "ARMATURE":
                    md.object = rig
            o.parent = rig
            o.matrix_parent_inverse = Matrix.Identity(4)
            # Match gear_scene.character(): only zero X, leave Y/Z so the
            # imported rest transform stays aligned with the fit test.
            o.location.x = 0
            # Keep visible during pose_clamp: hide_viewport can skip armature eval.
            o.hide_render = True; o.hide_viewport = False
            out.append(o)
            print("SKINNED_LAYER", o.name, path)
    bpy.context.view_layer.update()
    return out


def pose_clamp_under_layers(obj, layers, rig, body, margin=0.003, min_skin=0.008, cap_pull=0.020):
    """For each fit pose, if a clothing vert has passed through a posed vest/rig,
    pull it just under that hit and invert the move back to rest. Never pull a
    rest vert inside min_skin of the body."""
    if GS is None or not layers:
        print("POSE_CLAMP skipped"); return 0
    for lo in layers:
        lo.hide_viewport = False
        lo.hide_render = True
    bpy.context.view_layer.update()
    rest_surf = Surf(body)
    best = [v.co.copy() for v in obj.data.vertices]
    updates = 0
    poke_log = {}
    for _iter in range(3):
        for kind, ph in POSES_FIT:
            GS.apply_pose(rig, kind, ph, torso_gear=True)
            dg = bpy.context.evaluated_depsgraph_get()
            trees = []
            for lo in layers:
                le = lo.evaluated_get(dg)
                vs = [le.matrix_world @ v.co for v in le.data.vertices]
                fs = [tuple(p.vertices) for p in lo.data.polygons]
                trees.append((lo.name, BVHTree.FromPolygons(vs, fs)))
            be = body.evaluated_get(dg)
            bvs = [be.matrix_world @ v.co for v in be.data.vertices]
            bfs = [tuple(p.vertices) for p in body.data.polygons]
            btree = BVHTree.FromPolygons(bvs, bfs)
            oe = obj.evaluated_get(dg); ome = oe.to_mesh()
            inv_w = oe.matrix_world.inverted()
            npose = 0
            worst = 0.0
            for i, ev in enumerate(ome.vertices):
                p = oe.matrix_world @ ev.co
                sloc, snor, _fi, _d = btree.find_nearest(p)
                if sloc is None: continue
                outward = p - sloc
                if outward.length < 1e-6:
                    outward = snor.normalized() if snor is not None else Vector((0, -1, 0))
                else:
                    outward = outward.normalized()
                # Exact fit_e3.layer_under test: origin just outside the skin,
                # graze if hit normal is not a head-on inner face, vest_d <= 0.10.
                origin = sloc + outward * 0.001
                cap = None
                for name, tree in trees:
                    hit = tree.ray_cast(origin, outward)
                    if hit[0] is None: continue
                    hnor = hit[1]
                    if hnor is not None and hnor.dot(outward) > -0.30:
                        continue
                    vest_d = (hit[0] - sloc).length
                    if vest_d > 0.10: continue
                    if cap is None or vest_d < cap:
                        cap = vest_d
                if cap is None: continue
                h = (p - sloc).length
                target = max(min_skin, cap - margin)
                if h <= target + 1e-4: continue
                pull = min(h - target, cap_pull)
                target_w = sloc + outward * (h - pull)
                if (target_w - sloc).dot(outward) < min_skin:
                    target_w = sloc + outward * min_skin
                posed_local = inv_w @ target_w
                rest_local = _invert_skin(posed_local, obj.data.vertices[i], obj, rig)
                rloc, rnor = rest_surf.nearest(rest_local)
                if rloc is None or rnor is None: continue
                rnor = rnor.normalized()
                if (rest_local - rloc).dot(rnor) < min_skin:
                    rest_local = rloc + rnor * min_skin
                cloc, cnor = rest_surf.nearest(best[i])
                if cloc is not None and cnor is not None:
                    ch = (best[i] - cloc).dot(cnor.normalized())
                    nh = (rest_local - rloc).dot(rnor)
                    if nh >= ch - 1e-6:
                        continue
                best[i] = rest_local
                npose += 1
                worst = min(worst, target - h)
            # write this iteration so the next pose / next iter sees it
            for i, v in enumerate(obj.data.vertices):
                v.co = best[i]
            obj.data.update()
            be.to_mesh_clear(); oe.to_mesh_clear()
            key = "i%d_%s%+.2f" % (_iter, kind, ph)
            poke_log[key] = {"moved": npose, "worst_m": round(worst, 4)}
            updates += npose
    GS.reset(rig)
    for i, v in enumerate(obj.data.vertices):
        v.co = best[i]
    obj.data.update()
    for lo in layers:
        lo.hide_viewport = True
        lo.hide_render = True
    print("POSE_CLAMP", obj.name, "updates", updates, poke_log)
    return updates


def pose_shrink_pokes(obj, layers, rig, body, margin=0.004, min_skin=0.008, step=0.006):
    """Residual pokes the LBS invert misses: move rest verts directly toward
    the skin along the posed outward axis, in small confirmed steps."""
    if GS is None or not layers:
        return 0
    for lo in layers:
        lo.hide_viewport = False
    rest_surf = Surf(body)
    total = 0
    log = {}
    for it in range(8):
        moved_it = 0
        worst = 0.0
        for kind, ph in POSES_FIT:
            GS.apply_pose(rig, kind, ph, torso_gear=True)
            dg = bpy.context.evaluated_depsgraph_get()
            trees = []
            for lo in layers:
                le = lo.evaluated_get(dg)
                vs = [le.matrix_world @ v.co for v in le.data.vertices]
                fs = [tuple(p.vertices) for p in lo.data.polygons]
                trees.append(BVHTree.FromPolygons(vs, fs))
            be = body.evaluated_get(dg)
            bvs = [be.matrix_world @ v.co for v in be.data.vertices]
            btree = BVHTree.FromPolygons(bvs, [tuple(p.vertices) for p in body.data.polygons])
            oe = obj.evaluated_get(dg); ome = oe.to_mesh()
            for i, ev in enumerate(ome.vertices):
                p = oe.matrix_world @ ev.co
                sloc, snor, _fi, _d = btree.find_nearest(p)
                if sloc is None: continue
                outward = p - sloc
                if outward.length < 1e-6:
                    outward = snor.normalized() if snor is not None else Vector((0, -1, 0))
                else:
                    outward = outward.normalized()
                origin = sloc + outward * 0.001
                cap = None
                for tree in trees:
                    hit = tree.ray_cast(origin, outward)
                    if hit[0] is None: continue
                    hnor = hit[1]
                    if hnor is not None and hnor.dot(outward) > -0.30:
                        continue
                    vest_d = (hit[0] - sloc).length
                    if vest_d > 0.10: continue
                    if cap is None or vest_d < cap:
                        cap = vest_d
                if cap is None: continue
                h = (p - sloc).length
                if h <= cap - margin + 1e-4:
                    continue
                pull = min(h - (cap - margin), step)
                world_rest = obj.matrix_world @ obj.data.vertices[i].co
                new_world = world_rest - outward * pull
                rloc, rnor = rest_surf.nearest(new_world)
                if rloc is not None and rnor is not None:
                    rnor = rnor.normalized()
                    if (new_world - rloc).dot(rnor) < min_skin:
                        new_world = rloc + rnor * min_skin
                obj.data.vertices[i].co = obj.matrix_world.inverted() @ new_world
                moved_it += 1
                worst = min(worst, cap - h)
            obj.data.update()
            oe.to_mesh_clear()
        log["i%d" % it] = {"moved": moved_it, "worst_m": round(worst, 4)}
        total += moved_it
        if moved_it == 0:
            break
    GS.reset(rig)
    for lo in layers:
        lo.hide_viewport = True
    print("POSE_SHRINK", obj.name, "updates", total, log)
    return total


def pose_inflate_tracked(obj, body, rig, min_off=0.014, cap=0.030, step=0.006):
    """Push clothing out of the tracked body point (rest-associated skin,
    deformed), not the nearest posed surface. Catches sleeve-root verts that
    sink into the arm while sitting next to the chest."""
    if GS is None: return 0
    rest_surf = Surf(body)
    refs = []
    for v in obj.data.vertices:
        pt = obj.matrix_world @ v.co
        loc, nor = rest_surf.nearest(pt)
        refs.append((loc, nor.normalized() if nor is not None else None))
    total = 0
    log = {}
    for it in range(6):
        moved_it = 0
        worst = 0.0
        for kind, ph in POSES_FIT:
            GS.apply_pose(rig, kind, ph, torso_gear=True)
            dg = bpy.context.evaluated_depsgraph_get()
            be = body.evaluated_get(dg)
            bvs = [be.matrix_world @ v.co for v in be.data.vertices]
            btree = BVHTree.FromPolygons(bvs, [tuple(p.vertices) for p in body.data.polygons])
            oe = obj.evaluated_get(dg); ome = oe.to_mesh()
            for i, ev in enumerate(ome.vertices):
                pv = oe.matrix_world @ ev.co
                rloc, rnor = refs[i]
                if rloc is None or rnor is None: continue
                loc, nor, _fi, dist = btree.find_nearest(pv)
                if loc is None or nor is None: continue
                nor = nor.normalized()
                eloc, enor, _e, ed = btree.find_nearest(rloc)
                expect = eloc if (eloc is not None and ed is not None and ed < 0.06) else loc
                en = enor.normalized() if enor is not None else nor
                use_loc, use_n = loc, nor
                if expect is not None and (loc - expect).length > 0.04:
                    use_loc, use_n = expect, en
                elif expect is not None and (expect - loc).length < 0.05:
                    use_loc, use_n = expect, en
                sd = (pv - use_loc).dot(use_n)
                if sd >= min_off - 1e-4: continue
                pull = min(min_off - sd, step)
                world_rest = obj.matrix_world @ obj.data.vertices[i].co
                new_world = world_rest + use_n * pull
                aloc, anor = rest_surf.nearest(new_world)
                if aloc is not None and anor is not None:
                    h = (new_world - aloc).dot(anor.normalized())
                    if h > cap:
                        new_world = aloc + anor.normalized() * cap
                obj.data.vertices[i].co = obj.matrix_world.inverted() @ new_world
                moved_it += 1
                worst = min(worst, sd)
            obj.data.update()
            oe.to_mesh_clear()
        log["i%d" % it] = {"moved": moved_it, "worst_m": round(worst, 4)}
        total += moved_it
        if moved_it == 0: break
    GS.reset(rig)
    print("POSE_INFLATE_TRACKED", obj.name, "updates", total, log)
    return total




def pose_inflate_sleeve_root(obj, body, rig, min_off=0.016, cap=0.028, step=0.007):
    """Local armpit/sleeve-root inflate. Only verts with high upperarm weight at
    the sleeve root (rest z 1.05-1.16, |x| 0.13-0.28). Push along the posed
    upperarm radial so we do not inflate toward the chest."""
    if GS is None or rig is None:
        print("SLEEVE_ROOT_INFLATE skipped"); return 0
    def dseg(q, a, b):
        ab = b - a; l2 = ab.length_squared
        if l2 < 1e-8: return (q - a).length, a
        t = max(0.0, min(1.0, (q - a).dot(ab) / l2))
        c = a + ab * t
        return (q - c).length, c
    rest_surf = Surf(body)
    # candidate rest verts
    cands = []
    for i, v in enumerate(obj.data.vertices):
        p = obj.matrix_world @ v.co
        if not (1.04 < p.z < 1.18 and 0.13 < abs(p.x) < 0.30):
            continue
        side = "l" if p.x > 0 else "r"
        ua = _bone_w(obj, i, "upperarm_" + side)
        la = _bone_w(obj, i, "lowerarm_" + side)
        if ua + la < 0.55:
            continue
        cands.append(i)
    print("SLEEVE_ROOT_CANDIDATES", len(cands))
    if not cands:
        return 0
    total = 0
    log = {}
    for it in range(5):
        moved_it = 0
        worst = 0.0
        for kind, ph in POSES_FIT:
            GS.apply_pose(rig, kind, ph, torso_gear=True)
            dg = bpy.context.evaluated_depsgraph_get()
            be = body.evaluated_get(dg)
            bvs = [be.matrix_world @ v.co for v in be.data.vertices]
            btree = BVHTree.FromPolygons(bvs, [tuple(p.vertices) for p in body.data.polygons])
            oe = obj.evaluated_get(dg); ome = oe.to_mesh()
            pb_bones = {}
            for side in ("l", "r"):
                pb = rig.pose.bones.get("upperarm_" + side)
                if pb is None: continue
                pb_bones[side] = (rig.matrix_world @ pb.head, rig.matrix_world @ pb.tail)
            for i in cands:
                ev = ome.vertices[i]
                p = oe.matrix_world @ ev.co
                side = "l" if (obj.matrix_world @ obj.data.vertices[i].co).x > 0 else "r"
                if side not in pb_bones: continue
                a, b = pb_bones[side]
                rad_len, foot = dseg(p, a, b)
                radial = p - foot
                if radial.length < 1e-6: continue
                radial = radial.normalized()
                # body hit along the arm radial (from slightly inside the bone)
                origin = foot + radial * 0.01
                hit = btree.ray_cast(origin, radial)
                if hit[0] is None:
                    loc, nor, _fi, d = btree.find_nearest(p)
                    if loc is None or nor is None: continue
                    # only if the nearest body is on the arm (close to this shaft)
                    darm, _c = dseg(loc, a, b)
                    if darm > 0.08: continue
                    body_p = loc
                    n = nor.normalized()
                    # prefer radial if it agrees
                    if n.dot(radial) < 0.2:
                        n = radial
                else:
                    body_p = hit[0]
                    n = radial
                    if hit[1] is not None and hit[1].dot(radial) > 0.2:
                        n = hit[1].normalized()
                sd = (p - body_p).dot(n)
                if sd >= min_off - 1e-4: continue
                pull = min(min_off - sd, step)
                world_rest = obj.matrix_world @ obj.data.vertices[i].co
                new_world = world_rest + n * pull
                aloc, anor = rest_surf.nearest(new_world)
                if aloc is not None and anor is not None:
                    h = (new_world - aloc).dot(anor.normalized())
                    if h > cap:
                        new_world = aloc + anor.normalized() * cap
                obj.data.vertices[i].co = obj.matrix_world.inverted() @ new_world
                moved_it += 1
                worst = min(worst, sd)
            obj.data.update()
            oe.to_mesh_clear()
        log["i%d" % it] = {"moved": moved_it, "worst_m": round(worst, 4)}
        total += moved_it
        if moved_it == 0: break
    GS.reset(rig)
    print("SLEEVE_ROOT_INFLATE", obj.name, "updates", total, log)
    return total


def _set_weights(obj, index, pairs):
    """pairs: [(group_name, weight), ...] already normalized."""
    v = obj.data.vertices[index]
    have = {g.group for g in v.groups}
    for g in list(v.groups):
        obj.vertex_groups[g.group].remove([index])
    for name, w in pairs:
        if w <= 1e-5: continue
        grp = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
        grp.add([index], w, "REPLACE")

def _bone_w(obj, i, name):
    g = obj.vertex_groups.get(name)
    if g is None: return 0.0
    for gr in obj.data.vertices[i].groups:
        if gr.group == g.index: return gr.weight
    return 0.0

def corrective_weights(obj, kind, bones=None):
    """Stop clothing verts on the torso/hip panels from inheriting limb weights
    (those swing through the ribcage or pelvis in walk/crouch)."""
    n = 0
    for i, v in enumerate(obj.data.vertices):
        p = obj.matrix_world @ v.co
        if kind == "jacket":
            # Rib panel only (not the sleeve). Sleeve verts sit close to the upperarm shaft.
            def _dseg(q, a, b):
                ab = b - a; l2 = ab.length_squared
                if l2 < 1e-8: return (q - a).length
                t = max(0.0, min(1.0, (q - a).dot(ab) / l2))
                return (q - (a + ab * t)).length
            d_arm = 99.0
            rig = obj.find_armature() or obj.parent
            if rig and rig.type == "ARMATURE":
                for bn in ("upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"):
                    pb = rig.pose.bones.get(bn)
                    if pb is None: continue
                    a = rig.matrix_world @ pb.head; b = rig.matrix_world @ pb.tail
                    d_arm = min(d_arm, _dseg(p, a, b))
            if 0.96 < p.z < 1.22 and abs(p.x) < 0.17 and d_arm > 0.075:
                ua = _bone_w(obj, i, "upperarm_l") + _bone_w(obj, i, "upperarm_r")
                if ua > 0.25:
                    # keep a little clavicle, dump arm into spine_03
                    pairs = []
                    tot = 0.0
                    for name, w in [
                        ("spine_03", _bone_w(obj, i, "spine_03") + ua * 0.85),
                        ("spine_02", _bone_w(obj, i, "spine_02")),
                        ("clavicle_l", _bone_w(obj, i, "clavicle_l") * 0.5),
                        ("clavicle_r", _bone_w(obj, i, "clavicle_r") * 0.5),
                        ("upperarm_l", _bone_w(obj, i, "upperarm_l") * 0.12),
                        ("upperarm_r", _bone_w(obj, i, "upperarm_r") * 0.12),
                    ]:
                        if w > 0: pairs.append((name, w)); tot += w
                    if tot > 0:
                        _set_weights(obj, i, [(n_, w / tot) for n_, w in pairs]); n += 1
        elif kind == "pants":
            # waistband only (z above 0.86): pull residual thigh weight onto the pelvis
            if p.z > 0.83 and p.z < 0.95:
                th = _bone_w(obj, i, "thigh_l") + _bone_w(obj, i, "thigh_r")
                if th > 0.10:
                    pairs = []
                    tot = 0.0
                    for name, w in [
                        ("pelvis", _bone_w(obj, i, "pelvis") + th * 0.9),
                        ("spine_01", _bone_w(obj, i, "spine_01") + th * 0.08),
                        ("spine_02", _bone_w(obj, i, "spine_02")),
                        ("thigh_l", _bone_w(obj, i, "thigh_l") * 0.08),
                        ("thigh_r", _bone_w(obj, i, "thigh_r") * 0.08),
                    ]:
                        if w > 0: pairs.append((name, w)); tot += w
                    if tot > 0:
                        _set_weights(obj, i, [(n_, w / tot) for n_, w in pairs]); n += 1
            # crotch: add pelvis so the rise does not collapse into the body
            if abs(p.x) < 0.09 and 0.70 < p.z < 0.84 and p.y < 0.06:
                pel = _bone_w(obj, i, "pelvis")
                if pel < 0.35:
                    pairs = []
                    tot = 0.0
                    extra = 0.35 - pel
                    for name, w in [
                        ("pelvis", pel + extra),
                        ("thigh_l", _bone_w(obj, i, "thigh_l") * 0.7),
                        ("thigh_r", _bone_w(obj, i, "thigh_r") * 0.7),
                        ("spine_01", _bone_w(obj, i, "spine_01")),
                    ]:
                        if w > 0: pairs.append((name, w)); tot += w
                    if tot > 0:
                        _set_weights(obj, i, [(n_, w / tot) for n_, w in pairs]); n += 1
        elif kind == "boots":
            # ankle: keep foot/calf mix, but don't let thigh yank the shaft
            if 0.05 < p.z < 0.22:
                th = _bone_w(obj, i, "thigh_l") + _bone_w(obj, i, "thigh_r")
                if th > 0.05:
                    pairs = []
                    tot = 0.0
                    for name, w in [
                        ("calf_l", _bone_w(obj, i, "calf_l") + _bone_w(obj, i, "thigh_l") * 0.5),
                        ("calf_r", _bone_w(obj, i, "calf_r") + _bone_w(obj, i, "thigh_r") * 0.5),
                        ("foot_l", _bone_w(obj, i, "foot_l")),
                        ("foot_r", _bone_w(obj, i, "foot_r")),
                        ("ball_l", _bone_w(obj, i, "ball_l")),
                        ("ball_r", _bone_w(obj, i, "ball_r")),
                    ]:
                        if w > 0: pairs.append((name, w)); tot += w
                    if tot > 0:
                        _set_weights(obj, i, [(n_, w / tot) for n_, w in pairs]); n += 1
        elif kind == "gloves":
            # already finger-weighted; just drop stray torso
            pass
    print("CORRECTIVE", kind, n)
    return n


def extract_sleeve_from_vest(obj, vests):
    """Legacy rest-only extract; kept as a first pass. Recut does the pose-aware work."""
    if not vests: return 0
    trees = []
    for t, o, _s in vests:
        vs = [o.matrix_world @ v.co for v in o.data.vertices]
        fs = [tuple(p.vertices) for p in o.data.polygons]
        trees.append(BVHTree.FromPolygons(vs, fs))
    n = 0
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        if p.z < 0.95 or p.z > 1.30 or abs(p.x) < 0.13: continue
        ua = _bone_w(obj, v.index, "upperarm_l") + _bone_w(obj, v.index, "upperarm_r")
        la = _bone_w(obj, v.index, "lowerarm_l") + _bone_w(obj, v.index, "lowerarm_r")
        if ua + la < 0.3: continue
        inward = Vector((-1 if p.x > 0 else 1, 0, 0))
        origin = p + inward * 0.08
        direction = -inward
        blocked = False
        for tree in trees:
            hit = tree.ray_cast(origin, direction)
            if hit[0] is not None and (hit[0] - origin).length < 0.12:
                if (hit[0] - p).dot(direction) < 0.02:
                    blocked = True; break
        if not blocked: continue
        side = Vector((1 if p.x > 0 else -1, 0, 0))
        w = p.copy(); moved = False
        for _ in range(8):
            w = w + side * 0.008
            still = False
            for tree in trees:
                hit = tree.ray_cast(w + inward * 0.08, direction)
                if hit[0] is not None and (hit[0] - w).dot(direction) < 0.015 and (hit[0] - (w + inward * 0.08)).length < 0.12:
                    still = True; break
            if not still:
                moved = True; break
        if moved:
            v.co = obj.matrix_world.inverted() @ w; n += 1
    obj.data.update()
    print("SLEEVE_EXTRACT", n)
    return n

def _vest_blocks(trees, p, margin=0.003):
    """True if p sits in or just inside a vest side panel (armhole clip)."""
    inward = Vector((-1 if p.x > 0 else 1, 0, 0))
    origin = p + inward * 0.12
    direction = -inward
    for tree in trees:
        hit = tree.ray_cast(origin, direction)
        if hit[0] is None: continue
        # hit on the way to p, or just past p: p is in the wall or still inside
        trav = (hit[0] - origin).length
        if trav > 0.22: continue
        # if the hit is outboard of p, p has not yet exited the vest
        if (hit[0] - p).dot(direction) >= -margin:
            return True
        loc, nrm, _i, d = tree.find_nearest(p)
        if loc is not None and d < 0.025 and (p - loc).dot(nrm) < -margin:
            return True
    return False

def recut_armhole(obj, vests, bones):
    """Move sleeve-root verts at rest so a 32° upperarm swing (idle/torso_gear)
    stays outboard of every vest side panel. Geometry only — do not dump arm
    weights onto the spine (that leaves the sleeve in the armpit skin)."""
    if not vests or not bones: return 0
    trees = []
    xmax = 0.0
    for t, o, _s in vests:
        vs = [o.matrix_world @ v.co for v in o.data.vertices]
        fs = [tuple(p.vertices) for p in o.data.polygons]
        trees.append(BVHTree.FromPolygons(vs, fs))
        for q in vs:
            if 0.96 < q.z < 1.22:
                xmax = max(xmax, abs(q.x))
    # clearance just outside the widest vest at armhole height
    xclear = max(0.162, xmax + 0.006)
    piv = {}
    for side in ("l", "r"):
        h, t = bones["upperarm_" + side]
        piv[side] = h.copy()
    def posed(p, side):
        # same axis as gear_avatar / gear_scene idle arms
        deg = 32.0 if side == "l" else -32.0
        R = Matrix.Rotation(math.radians(deg), 4, Vector((0, 1, 0)))
        h = piv[side]
        return h + (R.to_3x3() @ (p - h))
    n = 0
    inv = obj.matrix_world.inverted()
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        if not (0.92 < p.z < 1.26 and 0.12 < abs(p.x) < 0.36):
            continue
        side = "l" if p.x > 0 else "r"
        # skip pure torso panel
        ua = _bone_w(obj, v.index, "upperarm_" + side)
        la = _bone_w(obj, v.index, "lowerarm_" + side)
        if ua + la < 0.20 and abs(p.x) < 0.18:
            continue
        q = posed(p, side)
        # only verts that actually enter a vest panel (not every sleeve whose |x| dips)
        if not _vest_blocks(trees, q):
            continue
        sign = 1.0 if p.x > 0 else -1.0
        best = None
        for dx in (0.006, 0.012, 0.018, 0.024, 0.030):
            for dy in (0.0, 0.008, 0.014, -0.006):
                for dz in (0.0, 0.006, -0.004):
                    p2 = Vector((p.x + sign * dx, p.y + dy, p.z + dz))
                    q2 = posed(p2, side)
                    if _vest_blocks(trees, q2):
                        continue
                    best = p2
                    break
                if best is not None: break
            if best is not None: break
        if best is not None:
            v.co = inv @ best; n += 1
    obj.data.update()
    print("ARMHOLE_RECUT", n, "xclear", round(xclear, 4))
    return n

def blend_sleeve_root_weights(obj):
    """Disabled: dumping arm weights onto the spine left the sleeve in the
    armpit skin (jacket tracked skin went to -48 mm). Armhole clearance is
    handled by recut_armhole()."""
    print("SLEEVE_BLEND", 0, "(disabled)")
    return 0

def finish_piece(mesh_name, parts, rig, body, allowed):
    # The shell is a ProofBody copy: KEEP its original weights. Re-transferring from
    # the nearest body surface after the offset makes side-chest verts pick up
    # upperarm weights (they now sit closer to the arm) and swing through the ribs.
    keep = parts[0]; details = [p for p in parts[1:] if p is not None]
    if details:
        det = E.join(details, mesh_name + "_detail")
        # inherit weights from the shell, not the naked body
        E.transfer_weights(det, keep, allowed, smooth=1)
        E.bind(det, rig, None)
        for md in list(det.modifiers):
            if md.type == "ARMATURE" and md.object is None: det.modifiers.remove(md)
        sel(keep)
        g = E.join([keep, det], mesh_name)
    else:
        g = keep; g.name = mesh_name; g.data.name = mesh_name
    E.merge_duplicate_slots(g)
    t = g.modifiers.new("Tri", "TRIANGULATE")
    sel(g); bpy.ops.object.modifier_apply(modifier="Tri")
    g.parent = rig
    if not any(m.type == "ARMATURE" for m in g.modifiers): E.bind(g, rig, None)
    for md in g.modifiers:
        if md.type == "ARMATURE": md.object = rig
    # limit/normalize only (do not smooth or re-source weights)
    sel(g); bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # Corrective weights are applied only at the rib panel (not the sleeve). See corrective_weights().
    kind = "jacket"
    if any(k in mesh_name.lower() for k in ("trouser", "pant")): kind = "pants"
    elif any(k in mesh_name.lower() for k in ("glove", "gauntlet")): kind = "gloves"
    elif "boot" in mesh_name.lower(): kind = "boots"
    elif any(k in mesh_name.lower() for k in ("jacket", "shell")): kind = "jacket"
    # temporarily skip the broad correctives; tight rib-panel pass:
    corrective_weights(g, kind)
    if kind == "jacket":
        blend_sleeve_root_weights(g)
    sel(g); bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    if hasattr(E, "sort_elements"):
        try: E.sort_elements(g)
        except Exception: pass
    return g

# ------------------------------------------------------------------ pieces
def build_jacket(body, dom, bones, vests):
    def keep(p, i): return jacket_region(p, dom[i], bones)
    sh = shell_from("jacket_shell", body, keep, jacket_planes(bones), offset_jacket, 8, 0.4, subdivide=False)
    E.set_mats(sh, [M("cloth")]); E.uv_world(sh)
    enforce_offset(sh, body, offset_jacket, 0.008)
    clamp = clamp_under_vests(sh, vests, margin=0.003)
    clamp["lift_skin"] = lift_out_of_skin(sh, body, 0.008)
    clamp["sleeve_extract"] = extract_sleeve_from_vest(sh, vests)
    clamp["armhole_recut"] = recut_armhole(sh, vests, bones)
    clamp["lift_skin_after_recut"] = lift_out_of_skin(sh, body, 0.008)
    E.uv_world(sh)
    ss = Surf(sh); parts = [sh]
    # collar, cuffs
    for i, loop in enumerate(O.boundary_loops(sh)):
        c = sum(loop, Vector()) / len(loop)
        if c.z > 1.22 and abs(c.x) < 0.12:
            parts.append(O.band("Collar", loop, ss, MATS["trim"][1], 0.007, 0.028, 0.0018, step=0.008))
            E.set_mats(parts[-1], [M("trim")])
    # clean cuffs at the wrist plane (do not use the raw hem loop: it is jagged)
    for side in ("l", "r"):
        P, d = wrist_plane(bones, side)
        # ring of surface points in the wrist plane
        ring = []
        for k in range(16):
            ang = k / 16 * 2 * math.pi
            # around the lowerarm: pick two axes perpendicular to d
            a = d.cross(Vector((0, 0, 1)))
            if a.length < 0.2: a = d.cross(Vector((1, 0, 0)))
            a.normalize(); b = d.cross(a).normalized()
            q = P + (a * math.cos(ang) + b * math.sin(ang)) * 0.08
            loc, nor = ss.nearest(q)
            if loc: ring.append(loc)
        if len(ring) > 8:
            parts.append(O.band("Cuff", ring, ss, MATS["trim"][1], 0.006, 0.024, 0.0010, step=0.008))
            E.set_mats(parts[-1], [M("trim")])
    right, up = Vector((1, 0, 0)), Vector((0, 0, 1))
    # placket / zipper
    if TIER in (3, 4):
        pk = O.patch("StormFlap", ss, Vector((0.0, -0.13, 1.12)), right, up, 0.038, 0.34, 0.0010, MATS["trim"][1], thick=0.0022, r=0.006, res=0.010)
        parts.append(pk)
        for z in (1.24, 1.16, 1.08, 1.00, 0.94):
            parts.append(O.cyl_on("Snap", Surf(pk), Vector((0.0, -0.145, z)), 0.0055, 0.003, MATS["hard"][1], off=0.0004, verts=10))
    else:
        pk = O.patch("Placket", ss, Vector((0.0, -0.13, 1.12)), right, up, 0.028, 0.32, 0.0008, MATS["cloth"][1], thick=0.0018, r=0.005, res=0.010)
        parts.append(pk)
        for z in (1.26, 1.18, 1.10, 1.02, 0.94):
            parts.append(O.cyl_on("Button", Surf(pk), Vector((0.0, -0.145, z)), 0.006, 0.003, MATS["hard"][1], off=0.0004, verts=10))
    # lower pockets (below the vest hem, so they stay visible)
    for s in (1, -1):
        pocket = O.patch("Pocket", ss, Vector((s * 0.09, -0.14, 0.96)), right, up, 0.10, 0.11, 0.0010, MATS["cloth"][1], thick=0.003, r=0.012, res=0.010)
        parts.append(pocket)
        flap = O.patch("PocketFlap", Surf(pocket), Vector((s * 0.09, -0.15, 1.00)), right, up, 0.105, 0.035, 0.0012, MATS["trim"][1], thick=0.0022, r=0.008, res=0.010)
        parts.append(flap)
    if TIER == 2:
        # leather elbow patches
        for s, side in ((1, "l"), (-1, "r")):
            h, t = bones["lowerarm_" + side]
            mid = h.lerp(t, 0.15) + Vector((0, -0.02, 0))
            parts.append(O.patch("Elbow", ss, mid, Vector((0, 0, 1)), Vector((s, 0, 0)), 0.08, 0.10, 0.0010, MATS["trim"][1], thick=0.002, r=0.02, res=0.012))
    if TIER == 4:
        # shoulder yoke
        for s in (1, -1):
            parts.append(O.patch("Yoke", ss, Vector((s * 0.10, -0.02, 1.28)), Vector((0, 1, 0)), right, 0.12, 0.10, 0.0010, MATS["trim"][1], thick=0.002, r=0.02, res=0.012))
    # assign materials on bands already set; finish leftover
    for p in parts[1:]:
        if p and not p.data.materials: E.set_mats(p, [M("cloth")]); E.finish(p, [p.data.materials[0]], uv=True)
        elif p: E.uv_world(p)
    allowed = {g.name for g in body.vertex_groups if not any(g.name.startswith(f) for f in FINGERS)}
    return parts, clamp

def build_pants(body, dom, bones):
    def keep(p, i): return pants_region(p, dom[i], bones)
    sh = shell_from("pants_shell", body, keep, [(Vector((0, 0, WAIST_Z)), Vector((0, 0, 1))), (Vector((0, 0, PANT_Z)), Vector((0, 0, -1)))],
                    offset_pants, 8, 0.4, subdivide=False)
    E.set_mats(sh, [M("cloth")]); E.uv_world(sh)
    enforce_offset(sh, body, offset_pants, 0.008)
    decimate_to(sh, 6200)
    E.uv_world(sh)
    ps = Surf(sh); parts = [sh]
    loops = O.boundary_loops(sh)
    top = max(loops, key=lambda l: sum(p.z for p in l) / len(l))
    parts.append(O.band("Waistband", top, ps, MATS["trim"][1], 0.006, 0.032, 0.0012, step=0.010))
    E.set_mats(parts[-1], [M("trim")])
    right, up = Vector((1, 0, 0)), Vector((0, 0, 1))
    # fly
    fly = O.patch("Fly", ps, Vector((0.01, -0.14, 0.84)), right, up, 0.028, 0.11, 0.0006, MATS["cloth"][1], thick=0.0015, r=0.008, res=0.012)
    parts.append(fly)
    for s in (1, -1):
        bp = O.patch("BackPocket", ps, Vector((s * 0.075, 0.12, 0.80)), Vector((-1, 0, 0)), up, 0.11, 0.12, 0.0008, MATS["cloth"][1], thick=0.002, r=0.012, res=0.012)
        parts.append(bp)
        if TIER >= 2:
            # knee reinforcement
            kh, _ = bones["calf_" + ("l" if s > 0 else "r")]
            kp = O.patch("Knee", ps, kh + Vector((0, -0.04, 0.0)), right, up, 0.09, 0.13, 0.0008, MATS["trim"][1], thick=0.0018, r=0.02, res=0.012)
            parts.append(kp)
        if TIER in (1, 2, 3):
            th, tt = bones["thigh_" + ("l" if s > 0 else "r")]
            mid = th.lerp(tt, 0.55)
            cp = O.patch("Cargo", ps, mid + Vector((s * 0.07, -0.01, 0)), Vector((0, s, 0)), up, 0.11, 0.14, 0.0012, MATS["cloth"][1], thick=0.005, r=0.012, res=0.012)
            parts.append(cp)
            flap = O.patch("CargoFlap", Surf(cp), mid + Vector((s * 0.07, -0.01, 0.06)), Vector((0, s, 0)), up, 0.115, 0.04, 0.0012, MATS["trim"][1], thick=0.0025, r=0.008, res=0.012)
            parts.append(flap)
    for p in parts[1:]:
        if p and not p.data.materials: E.set_mats(p, [M("cloth")])
        if p: E.uv_world(p)
    allowed = {g.name for g in body.vertex_groups if not any(g.name.startswith(a) for a in ARMS + ("upperarm", "head", "neck"))}
    return parts

def build_gloves(body, dom, bones):
    def keep(p, i): return glove_region(p, dom[i], bones)
    sh = shell_from("glove_shell", body, keep, [], lambda p, n=None: offset_gloves(p), 2, 0.2, subdivide=False)
    E.set_mats(sh, [M("trim" if TIER in (1, 2) else "cloth")]); E.uv_world(sh)
    enforce_offset(sh, body, lambda p, n=None: offset_gloves(p), 0.005)
    decimate_to(sh, 3800)
    E.uv_world(sh)
    ss = Surf(sh); parts = [sh]
    # cuff bands at the forearm cut
    for loop in O.boundary_loops(sh):
        c = sum(loop, Vector()) / len(loop)
        if abs(c.x) > 0.15 and c.z > 0.7:
            h = 0.055 if TIER == 4 else 0.028
            parts.append(O.band("GloveCuff", loop, ss, MATS["trim"][1], 0.005, h, 0.0010, step=0.006))
            E.set_mats(parts[-1], [M("trim")])
    if TIER >= 3:
        for s, side in ((1, "l"), (-1, "r")):
            h, t = bones["hand_" + side]
            parts.append(O.patch("Knuckle", ss, h + Vector((0, -0.01, 0.01)), Vector((0, 0, 1)), Vector((s, 0, 0)), 0.055, 0.04, 0.0008, MATS["alt"][1], thick=0.002, r=0.01, res=0.01))
    for p in parts[1:]:
        if p and not p.data.materials: E.set_mats(p, [M("trim")])
        if p: E.uv_world(p)
    allowed = {g.name for g in body.vertex_groups if any(g.name.startswith(a) for a in FINGERS + ("hand", "lowerarm"))}
    return parts

def build_boots(body, dom, bones):
    ztop = BOOT_Z[TIER]
    def keep(p, i): return boot_region(p, dom[i], bones, ztop)
    sh = shell_from("boot_shell", body, keep, [(Vector((0, 0, ztop)), Vector((0, 0, 1)))], lambda p, n=None: offset_boots(p), 8, 0.45, subdivide=False)
    E.set_mats(sh, [M("trim" if TIER != 1 else "cloth")]); E.uv_world(sh)
    enforce_offset(sh, body, lambda p, n=None: offset_boots(p), 0.008)
    # drop the sole plane
    bm = bmesh.new(); bm.from_mesh(sh.data)
    for v in bm.verts:
        if v.co.z < 0.018: v.co.z = 0.018
    bm.to_mesh(sh.data); bm.free()
    E.uv_world(sh)
    bsf = Surf(sh); parts = [sh]
    for loop in O.boundary_loops(sh):
        parts.append(O.band("BootCollar", loop, bsf, MATS["trim"][1], 0.010, 0.020, 0.0018, step=0.008))
        E.set_mats(parts[-1], [M("trim")])
    for side, s in (("l", 1), ("r", -1)):
        fh, ft = bones["foot_" + side]; bh, bt = bones["ball_" + side]
        foot = [Vector((v.x, v.y)) for v in (sh.matrix_world @ w.co for w in sh.data.vertices) if v.z < 0.06 and v.x * s > 0]
        if len(foot) < 8: continue
        hull = [foot[i] for i in geometry.convex_hull_2d(foot)]
        cen = sum(hull, Vector((0, 0))) / len(hull)
        ring = [cen + (p - cen) + (p - cen).normalized() * 0.006 for p in hull]
        ring = [Vector((p.x, p.y, 0)) for p in O.resample([Vector((q.x, q.y, 0)) for q in ring], 0.012)]
        ring = O.smooth_path(ring, 2)
        sole_h = 0.028 if TIER == 4 else 0.024
        vs = [Vector((p.x, p.y, -0.003)) for p in ring] + [Vector((p.x, p.y, sole_h)) for p in ring]
        n = len(ring)
        faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        sole = mesh_obj("Sole", vs, faces)
        sel(sole); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
        E.finish(sole, [M("alt")], bevel=0.003, segs=2, smooth_angle=40)
        parts.append(sole)
        if TIER == 2:
            # hobnails: a few studs under the sole
            for px, py in ((0.04, -0.08), (0.00, -0.10), (-0.03, -0.07), (0.04, 0.02), (-0.02, 0.03)):
                c = Vector((fh.x + px * s * 0 + s * abs(px) * (1 if px >= 0 else -1) * 0 + (fh.x + px), fh.y + py, -0.004))
                # simpler: scatter in sole footprint
            for i, p in enumerate(ring[:: max(1, len(ring)//8)][:8]):
                stud = E.cyl(0.004, 0.006, (p.x, p.y, -0.004), verts=8, name="Hobnail")
                E.finish(stud, [M("hard")], bevel=0.0006, segs=1, uv=False)
                parts.append(stud)
        toe_c = bh.lerp(bt, 0.5) + Vector((0, -0.01, 0.03))
        tc = O.patch("ToeCap", bsf, toe_c, Vector((-1, 0, 0)), Vector((0, -1, 0.25)), 0.09, 0.09, 0.0009, MATS["trim"][1], thick=0.002, r=0.025, res=0.012)
        heel = fh + Vector((0, 0.07, -0.015))
        hc = O.patch("HeelCounter", bsf, heel, Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.09, 0.07, 0.0009, MATS["trim"][1], thick=0.002, r=0.02, res=0.012)
        parts += [tc, hc]
        # 4 eyelets + simple laces (budget)
        a = Vector((fh.x + 0.002 * s, -0.055, min(0.17, ztop - 0.04))); b = Vector((bh.x, bh.y + 0.02, 0.075))
        eye = []
        for k in range(4):
            t = 0.08 + k * 0.22
            c = a.lerp(b, t); row = []
            for sgn in (-1, 1):
                p = c + Vector((sgn * 0.026, -0.055, 0.025))
                loc, nor = bsf.nearest(p)
                e = E.cyl(0.004, 0.0026, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=10, name="Eyelet")
                E.orient(e, loc + nor * 0.0015, nor); E.finish(e, [M("hard")], bevel=0.0006, segs=1)
                parts.append(e); row.append(loc + nor * 0.004)
            eye.append(row)
        for k in range(3):
            p0, p1 = eye[k][0], eye[k + 1][1]
            mid = (p0 + p1) / 2; loc, nor = bsf.nearest(mid)
            arc = [p0.lerp(p1, t) + nor * (0.003 * math.sin(math.pi * t)) for t in [i / 6 for i in range(7)]]
            parts.append(O.tube("Lace", arc, 0.0016, MATS["trim"][1], seg=5))
        # tongue covers the instep gap between lace rows
        mid_t = a.lerp(b, 0.45) + Vector((0, -0.02, 0.01))
        tg = O.patch("Tongue", bsf, mid_t, Vector((-1, 0, 0)), Vector((0, -0.35, 1)), 0.05, 0.12, 0.0008, MATS["trim"][1], thick=0.003, r=0.01, res=0.010)
        parts.append(tg)
    for p in parts[1:]:
        if p and not p.data.materials: E.set_mats(p, [M("trim")])
        if p and p.data.polygons: 
            try: E.uv_world(p)
            except Exception: pass
    allowed = {g.name for g in body.vertex_groups if any(g.name.startswith(l) for l in ("calf", "foot", "ball", "thigh"))}
    return parts


def dedup_images():
    keep = {}
    for img in list(bpy.data.images):
        key = img.name.split(".00")[0]
        if key not in keep and (getattr(img, "has_data", False) or (img.filepath and os.path.exists(bpy.path.abspath(img.filepath)))):
            keep[key] = img
        elif key in keep and img != keep[key]:
            try: img.user_remap(keep[key]); bpy.data.images.remove(img)
            except Exception: pass
    for img in bpy.data.images:
        if not getattr(img, "has_data", True):
            try: img.reload()
            except Exception: pass

def export_piece(slot, obj, rig):
    os.makedirs(E.OUT, exist_ok=True); dedup_images()
    for mat in obj.data.materials:
        if mat and ".00" in mat.name: mat.name = mat.name.split(".00")[0]
    name = "gear_%s_t%d" % (slot, TIER)
    lod = E.make_lod1(obj, E.LOD1_RATIO); lod.parent = rig
    rep = E.export(name, [obj, lod], rig)
    # drop baked texture copies: point at textures/<file> only; do not ship 2048 sets
    path = os.path.join(E.OUT, name + ".gltf")
    js = json.load(open(path))
    texdir = os.path.join(E.OUT, "textures")
    # remove any copied images from this export (we don't ship the shared set twice)
    # Never follow a textures/ symlink (that could point at the repo).
    if os.path.islink(texdir):
        raise RuntimeError("refusing to clean a textures symlink: " + texdir)
    if os.path.isdir(texdir):
        for fn in list(os.listdir(texdir)):
            fp = os.path.join(texdir, fn)
            if os.path.islink(fp) or os.path.isdir(fp):
                continue
            if fn.endswith((".jpg", ".png")) and os.path.isfile(fp):
                try: os.remove(fp)
                except: pass
        if os.path.isdir(texdir) and not os.listdir(texdir):
            try: os.rmdir(texdir)
            except: pass
    for im in js.get("images", []):
        uri = im.get("uri", "")
        im["uri"] = "textures/" + os.path.basename(uri)
    # Vest/rig imports occupy the canonical material names, so Blender keeps
    # .00N suffixes on the clothing mats even after a pre-export rename.
    # Strip those suffixes in the glTF so a second build is byte-identical.
    for mat in js.get("materials", []):
        n = mat.get("name", "")
        if ".00" in n:
            mat["name"] = n.split(".00")[0]
    json.dump(js, open(path, "w"), indent=1)
    return {"mesh": obj.name, "lod0_tris": tris(obj), "lod1_tris": tris(lod),
            "materials": [m.name for m in obj.data.materials], "budget": BUDGET[slot], **rep}

def main():
    global BSURF, MATS, TIER
    E.reset()
    # E.reset imports the rig from E.RIG (Appearance-Proof)
    body, rig, dom, bones = body_data()
    bsurf = Surf(body)
    globals()["BSURF"] = bsurf
    globals()["MATS"] = mats_for(TIER)
    def _mat(name):
        for kind, (dn, t) in MATS.items():
            if name in (dn, t): return E.pbr(dn, t)
        return E.pbr(name, name)
    O.mat = _mat
    O.E.pbr = E.pbr; O.E.MATS = E.MATS
    # pbr looks up E.TEX
    vests = load_vests() if "jacket" in ONLY else []
    rigs = load_rigs() if "jacket" in ONLY else []
    layers = list(vests) + list(rigs)
    report = {"tier": TIER, "tool": "tools/blender_midstyle/build_gear_e3.py", "pieces": {}}
    allowed_body = {g.name for g in body.vertex_groups}
    builders = {
        "jacket": lambda: build_jacket(body, dom, bones, vests),
        "pants": lambda: build_pants(body, dom, bones),
        "gloves": lambda: build_gloves(body, dom, bones),
        "boots": lambda: build_boots(body, dom, bones),
    }
    allowed_map = {
        "jacket": {n for n in allowed_body if not any(n.startswith(f) for f in FINGERS)},
        "pants": {n for n in allowed_body if any(n.startswith(x) for x in ("pelvis", "spine", "thigh", "calf", "foot", "ball"))},
        "gloves": {n for n in allowed_body if any(n.startswith(x) for x in FINGERS + ("hand", "lowerarm"))},
        "boots": {n for n in allowed_body if any(n.startswith(x) for x in ("calf", "foot", "ball", "thigh"))},
    }
    for slot in ONLY:
        print("BUILD", slot, "t", TIER)
        res = builders[slot]()
        clamp = None
        if slot == "jacket":
            parts, clamp = res
        else:
            parts = res
        mesh = NAMES[slot][TIER - 1]
        g = finish_piece(mesh, parts, rig, body, allowed_map[slot])
        if slot == "jacket":
            # Weights are final: bake a modest posed skin envelope, rest-clamp
            # details under vest/rig, then a posed clamp so arm-swing and walk
            # cannot carry the sleeve or a pocket through a layer.
            try:
                clamp_pi = pose_inflate_vs_skin(g, body, rig, min_off=0.014, cap=0.035)
            except Exception as ex:
                print("POSE_INFLATE_FAIL", ex); clamp_pi = 0
            if layers:
                c2 = clamp_under_vests(g, layers, margin=0.003)
                print("FINAL_CLAMP", c2)
                if clamp is None: clamp = {}
                clamp["final_layers"] = c2
                clamp["pose_inflate"] = clamp_pi
            if GS is not None:
                vest_paths = [VESTS[t] for t in VESTS]
                rig_paths = [os.path.join(HANDOFF, "gear_e2/t%d/raid/assets/gear/t%d/gear_tactical_rig_t%d.gltf" % (t, t, t)) for t in (1, 2, 3, 4)]
                skinned = import_skinnable_layers(vest_paths + rig_paths, rig)
                pc = pose_clamp_under_layers(g, skinned, rig, body, margin=0.004, min_skin=0.008, cap_pull=0.028)
                ps = pose_shrink_pokes(g, skinned, rig, body, margin=0.005, min_skin=0.007, step=0.008)
                # Two local sleeve-root inflate attempts were tried (16/28 mm then
                # 22/42 mm cap). Attempt 1 left skin unchanged; attempt 2 made
                # sprint skin worse (-43 mm) and reopened a vest poke. Reverted.
                # The under-layer-clean shrink is the accepted T1 recipe.
                if clamp is None: clamp = {}
                clamp["pose_clamp"] = pc
                clamp["pose_shrink"] = ps
            # do not lift_out_of_skin here: it pushes clamped placket/side
            # verts back through the rig/vest.
        elif slot == "pants" and GS is not None:
            vest_paths = [VESTS[t] for t in VESTS]
            skinned = import_skinnable_layers(vest_paths, rig)
            pc = pose_clamp_under_layers(g, skinned, rig, body, margin=0.004, min_skin=0.005, cap_pull=0.030)
            ps = pose_shrink_pokes(g, skinned, rig, body, margin=0.004, min_skin=0.005, step=0.006)
            print("PANTS_POSE_CLAMP", pc, "SHRINK", ps)
        elif slot == "gloves" and GS is not None:
            try:
                pose_inflate_vs_skin(g, body, rig, min_off=0.005, cap=0.014)
            except Exception as ex:
                print("GLOVE_INFLATE_FAIL", ex)
        # if still over budget, collapse a little more on LOD0 (keep details readable)
        if tris(g) > BUDGET[slot]:
            decimate_to(g, BUDGET[slot] - 80)
        rec = export_piece(slot, g, rig)
        if clamp is not None: rec["vest_clamp"] = clamp
        rec["over_budget"] = rec["lod0_tris"] > BUDGET[slot]
        report["pieces"][slot] = rec
        print("DONE", slot, rec["lod0_tris"], rec["lod1_tris"])
    os.makedirs(E.OUT, exist_ok=True)
    json.dump(report, open(os.path.join(E.OUT, "_build_details.json"), "w"), indent=1)
    print("E3_BUILD_OK", json.dumps({k: (v.get("lod0_tris"), v.get("lod1_tris")) for k, v in report["pieces"].items()}))

if __name__ == "__main__":
    main()
