# Gear art wave E1-C (TASKS item 22, gear_tiers_plan.md 7b): the T4 "graphite + copper" vest ("Ridgeline
# Composite", gear_body_armor_t4) and helmet ("Crestline Helm", gear_helmet_t4). Per 7b, T4 is a NEW silhouette
# (not a T1/T2 kitbash) that reuses the T3 base topology (build_gear_e0.py plate bags / cummerbund / high-cut
# superellipsoid shell / retention harness) with composite panels and its own set (make_textures_t4.py, which
# reuses the PR F composite-insert twill weave + copper). Original designs. Blender 4.2, metres, transforms
# applied before bevels, n-gons triangulated, skinned to the Appearance-Proof rig, LOD1 ~40%, GLTF_SEPARATE.
#   * Ridgeline Composite: slimmer graphite plate bags (16 mm, lighter than T3) with chevron hems, faceted
#     composite strike plates with a raised centre RIDGE (front ridge plate + two articulated lames; back
#     ridge plate with the copper legend), copper piping + copper fasteners, articulated composite shoulder
#     guards on the straps, composite flank plates on the cummerbund, polymer/copper quick-release buckles,
#     drag handle, care label.
#   * Crestline Helm: T3 high-cut shell topology in graphite composite with a raised front-to-back CREST
#     (copper inlay), a brow lip, raised composite ear panels with copper bolts, copper-trimmed edge, polymer
#     accessory rails + NVG shroud, T3 retention harness / chin cup / dial (copper cap), etched copper maker plate.
#   python3 tools/gear_art_pbr/make_textures_t4.py   (once)
#   blender -b --factory-startup -P tools/blender_midstyle/build_gear_e1c.py   (GEAR_E1C_ONLY=vest|helmet)
import bpy, bmesh, math, os, json, sys, importlib.util
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
def _load(name, fn):
    sp = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn)); m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m); return m
E = _load("gear_e0_base", "build_gear_e0.py")
_of = _load("gear_orient_fix", "gear_orient_fix.py"); _of.install(E)   # orient-fix: E.orient parts wound outward (mirrored basis fix); must precede the `orient = E.orient` binding below
O = _load("outfit_base", "build_outfit.py")
E.OUT = os.path.join(E.ROOT, "raid", "assets", "gear", "t4"); E.TEX = os.path.join(E.OUT, "textures")
E.TMP = os.environ.get("GEAR_E1C_TMP", "/tmp/gear_e1c_export")
E.TILE = {"t4_weave": 0.18, "t4_fabric": 0.30, "t4_copper": 0.06, "t4_polymer": 0.12, "t4_decals": 1.0}
Surf, sweep, rrect, sel, tris, finish, orient, cyl, box = E.Surf, E.sweep, E.rrect, E.sel, E.tris, E.finish, E.orient, E.cyl, E.box
MATN = {"t4_weave": ("T4_Weave", 1.0), "t4_fabric": ("T4_Fabric", 0.8), "t4_copper": ("T4_Copper", 0.7), "t4_polymer": ("T4_Polymer", 0.8), "t4_decals": ("T4_Decals", 0.6)}
def mat(tex):
    n, s = MATN[tex]; return E.pbr(n, tex, s)
O.mat = mat; O.E = E

def screw(name, surf, p, n_dir=None, r=0.0034, h=0.0022, off=0.0):
    if n_dir is not None:
        loc, nor = surf.ray(p + n_dir * 0.2, -n_dir)
        if loc is None: loc, nor = surf.nearest(p)
    else: loc, nor = surf.nearest(p)
    o = cyl(r, h, (0, 0, 0), rot=(math.pi / 2, 0, 0), verts=8, name=name)
    orient(o, loc + nor * (off + h * 0.4), nor); finish(o, [mat("t4_copper")], smooth_angle=40, tile=0.06)   # 28 tris
    return o

def flip_to(o, axis_sign):
    """Make the mesh normals face +/-Y (axis_sign) on average."""
    sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    if sum(p.normal.y for p in o.data.polygons) * axis_sign < 0:
        sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode="OBJECT")

def strike_plate(name, outline, bag, side_y, res, ridge_h, ridge_w, thick=0.0050, screws=(), pipe=True, off=0.0016):
    """Composite strike plate laid on a bag, faceted with a raised centre ridge, copper piping on its edge."""
    pd = 1 if side_y < 0 else -1                        # project toward the body
    g = E.grid_panel(name, outline, side_y, res, pd, bag, off)
    out_n = Vector((0, -1, 0)) if side_y < 0 else Vector((0, 1, 0))
    for v in g.data.vertices:                           # chevron ridge along x = 0 (sharp crease, flat facets)
        v.co += out_n * (ridge_h * max(0.0, 1.0 - abs(v.co.x) / ridge_w))
    g.data.update(); flip_to(g, out_n.y)
    E.set_mats(g, [mat("t4_weave"), mat("t4_weave"), mat("t4_polymer")])
    loops = O.boundary_loops(g)
    so = g.modifiers.new("Solid", "SOLIDIFY"); so.thickness = thick; so.offset = 1.0; so.use_even_offset = True; so.use_rim = True; so.material_offset_rim = 2
    E.apply_all(g); finish(g, None, bevel=0.0012, segs=2, smooth_angle=28)
    parts = [g]; ps = Surf(g)
    if pipe:
        for lp in loops:
            path = O.resample(O.smooth_path(lp, 2), 0.012)
            path = [p + out_n * (thick * 0.5) for p in path]
            parts.append(O.tube(name + "Pipe", path + [path[0]], 0.0021, "t4_copper", seg=4))
    for (x, z) in screws: parts.append(screw(name + "Screw", ps, Vector((x, side_y, z)), n_dir=out_n))
    return parts

# ================================================================== T4 VEST: Ridgeline Composite
def ridgeline_composite():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    shirt = E.outfit_shirt()
    torso = E.proxy_from([body], "TorsoProxy", keep=lambda c: 0.80 < c.z < 1.36 and abs(c.x) < 0.215, smooth_iter=14)
    fab, poly, cu, wv, dec = mat("t4_fabric"), mat("t4_polymer"), mat("t4_copper"), mat("t4_weave"), mat("t4_decals")
    parts = []
    def bag_outline(z0, z1, half, top_half, cut_z, dip):
        r = E.arc_pts(half - 0.034, z0 + 0.034, 0.034, 270, 360, 4) + [(half, cut_z)]
        r += [(half - (half - top_half) * (1 - math.cos(math.pi / 2 * t / 6)), cut_z + (z1 - cut_z - 0.02) * math.sin(math.pi / 2 * t / 6)) for t in range(1, 7)]
        r += E.arc_pts(top_half - 0.02, z1 - 0.02, 0.02, 0, 90, 3)[1:]
        out = [(0.0, z0 - dip)]                          # chevron hem: centre point below the corners
        for p in r + [(-x, z) for (x, z) in reversed(r)]:
            if abs(out[-1][0] - p[0]) > 1e-5 or abs(out[-1][1] - p[1]) > 1e-5: out.append(p)
        return out
    bags = {}
    for side, y, pdir, z0, z1, cutz in (("Front", -0.45, 1, 0.958, 1.218, 1.120), ("Back", 0.45, -1, 0.958, 1.250, 1.150)):
        g = E.grid_panel("PlateBag" + side, bag_outline(z0, z1, 0.124, 0.062, cutz, 0.013), y, (16, 20), pdir, torso, 0.025, plate_curve=2.4)
        E.set_mats(g, [fab, fab, poly])
        so = g.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.016; so.offset = 1.0; so.use_even_offset = True; so.use_rim = True; so.material_offset_rim = 2
        E.apply_all(g); finish(g, None, bevel=0.006, segs=2, smooth_angle=50)
        bags[side] = g; parts.append(g)
    front, back = bags["Front"], bags["Back"]; sf = Surf(front); sb = Surf(back); st = Surf(torso)
    # Front ridge plate (upper chest) + two articulated lames over the abdomen.
    parts += strike_plate("RidgePlate", [(-0.098, 1.040), (0.098, 1.040), (0.106, 1.098), (0.072, 1.170), (0.030, 1.196), (0.0, 1.200), (-0.030, 1.196), (-0.072, 1.170), (-0.106, 1.098)],
                          front, -0.45, (16, 12), 0.0075, 0.11, screws=((-0.084, 1.052), (0.084, 1.052), (-0.060, 1.165), (0.060, 1.165)))
    parts += strike_plate("Lame", [(-0.104, 1.004), (0.104, 1.004), (0.104, 1.033), (-0.104, 1.033)], front, -0.45, (16, 3), 0.0045, 0.12,
                          screws=((-0.092, 1.019), (0.092, 1.019)))
    parts += strike_plate("Lame", [(-0.100, 0.966), (0.0, 0.954), (0.100, 0.966), (0.104, 1.000), (-0.104, 1.000)], front, -0.45, (16, 3), 0.0040, 0.12,
                          screws=((-0.090, 0.982), (0.090, 0.982)))
    # Back ridge plate with the legend, and a spine ridge plate above it.
    parts += strike_plate("BackRidge", [(-0.104, 1.000), (0.104, 1.000), (0.108, 1.120), (0.070, 1.185), (-0.070, 1.185), (-0.108, 1.120)],
                          back, 0.45, (16, 12), 0.0070, 0.12, screws=((-0.092, 1.012), (0.092, 1.012), (-0.070, 1.172), (0.070, 1.172)))
    parts += strike_plate("SpineRidge", [(-0.050, 1.190), (0.050, 1.190), (0.052, 1.226), (-0.052, 1.226)], back, 0.45, (8, 3), 0.0050, 0.06, screws=())
    br = [o for o in parts if o.name.startswith("BackRidge") and o.name.split(".")[0] == "BackRidge"][0]
    leg = O.patch("Legend", Surf(br), Vector((0, 0.45, 1.040)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.150, 0.028, 0.0006, "t4_decals", thick=0.0, res=0.006, r=0.002)
    E.set_mats(leg, [dec]); E.decal_uv(leg, (0, 0, 1024, 192), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(leg)
    # Cummerbund (T3 topology), graphite fabric, with composite flank plates.
    ring = []; faces = []; NA, NZ = 40, 4
    for j in range(NZ + 1):
        for i in range(NA):
            a = 2 * math.pi * i / NA; top = 1.060 - 0.032 * abs(math.sin(a)) ** 2
            ring.append((0.16 * math.sin(a), -0.045 + 0.13 * -math.cos(a), 0.952 + (top - 0.952) * j / NZ))
    for j in range(NZ):
        for i in range(NA):
            k = (i + 1) % NA; faces.append((j * NA + i, j * NA + k, (j + 1) * NA + k, (j + 1) * NA + i))
    cb = E.mesh_obj("Cummerbund", ring, faces); E.shrink(cb, torso, 0.028); E.apply_all(cb)
    bm = bmesh.new(); bm.from_mesh(cb.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if abs(f.calc_center_median().x) < 0.085], context="FACES"); bm.to_mesh(cb.data); bm.free()
    sel(cb); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(cb, [fab, fab, poly])
    so = cb.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.008; so.offset = 1.0; so.use_rim = True; so.material_offset_rim = 2
    E.apply_all(cb); finish(cb, None, bevel=0.0025, segs=2, smooth_angle=50); parts.append(cb); scb = Surf(cb)
    for sgn in (-1, 1):
        # Flank plates sit forward of the side seam (~62 deg from front) so the idle/ARMS_DOWN_VEST arm
        # swings past the bare cummerbund instead of grazing the plate (v1 at the side seam: 0.2 mm gap).
        fa = math.radians(62); c = Vector((sgn * 0.40 * math.sin(fa), -0.045 - 0.40 * math.cos(fa), 0.988))
        d = (Vector((0, -0.045, 0.988)) - c).normalized()
        loc, nor = scb.ray(c, d)
        if loc is None: continue
        right = Vector((0, -sgn, 0)).cross(nor).cross(nor) * -1 if False else Vector((nor.y, -nor.x, 0)).normalized() * sgn
        fp = O.patch("FlankPlate", scb, loc, right, Vector((0, 0, 1)), 0.070, 0.050, 0.0012, "t4_weave", thick=0.0, res=0.010, r=0.010)
        E.set_mats(fp, [wv]); s2 = fp.modifiers.new("Solid", "SOLIDIFY"); s2.thickness = 0.0035; s2.offset = 1.0
        E.apply_all(fp); finish(fp, None, bevel=0.0012, segs=2, smooth_angle=35); parts.append(fp)
        fs = Surf(fp)
        for w in (-0.026, 0.026):
            parts.append(screw("FlankScrew", fs, loc + right * w + Vector((0, 0, 0.016)), n_dir=nor))
    # Shoulder straps with articulated composite shoulder guards; polymer quick-release buckles with copper latch.
    for sgn in (-1, 1):
        x = sgn * 0.090
        raw = [Vector((x, -0.090, 1.196)), Vector((x, -0.085, 1.250)), Vector((x, -0.060, 1.292)), Vector((x, -0.020, 1.312)),
               Vector((x, 0.020, 1.302)), Vector((x, 0.045, 1.262)), Vector((x, 0.052, 1.222))]
        path = []; nors = []
        for i in range(len(raw) - 1):
            for s in range(4):
                p = raw[i].lerp(raw[i + 1], s / 4); loc, nor = st.nearest(p); path.append(loc + nor * 0.025); nors.append(nor)
        loc, nor = st.nearest(raw[-1]); path.append(loc + nor * 0.025); nors.append(nor)
        strap = sweep("Strap", path, nors, rrect(0.010, 0.050, 0.003, 2)); strap.data.materials.append(fab)
        finish(strap, None, smooth_angle=60); parts.append(strap)
        # Two overlapping guard segments (front + rear), arched across the shoulder.
        prof = []
        for k in range(7):
            u = -0.033 + 0.066 * k / 6; prof.append((0.0105 + 0.0050 - 0.0075 * (u / 0.033) ** 2, u))
        for k in range(6, -1, -1):
            u = -0.033 + 0.066 * k / 6; prof.append((0.0105 + 0.0010 - 0.0075 * (u / 0.033) ** 2, u))
        for seg, (i0, i1) in enumerate(((5, 14), (12, 21))):
            gp = [p + n * (0.0012 * seg) for p, n in zip(path[i0:i1 + 1], nors[i0:i1 + 1])]
            gd = sweep("ShoulderGuard", gp, nors[i0:i1 + 1], prof); gd.data.materials.append(wv)
            finish(gd, None, bevel=0.0010, segs=1, smooth_angle=40); parts.append(gd)
            gs = Surf(gd); m = (i0 + i1) // 2
            for e in ((i0 + 1,) if seg == 0 else (i1 - 1,)):
                t = (path[e + 1] - path[e - 1]).normalized(); side = t.cross(nors[e]).normalized()
                for w in (-0.022, 0.022): parts.append(screw("GuardScrew", gs, path[e] + side * w + nors[e] * 0.02, n_dir=nors[e], r=0.0030))
        p0 = path[1]; n0 = nors[1]
        bk = box((0.044, 0.010, 0.030), (0, -0.005, 0), name="Buckle"); finish(bk, [poly], bevel=0.003, segs=2, uv=False)
        prong = box((0.030, 0.008, 0.020), (0, -0.006, -0.022), name="Prong"); finish(prong, [poly], bevel=0.0025, segs=2, uv=False)
        latch = box((0.020, 0.003, 0.010), (0, -0.0115, 0.004), name="Latch"); finish(latch, [cu], bevel=0.0010, segs=1, uv=False)
        for o in (bk, prong): E.uv_world(o)
        E.uv_world(latch, 0.06)
        b = E.join([bk, prong, latch], "Buckle"); orient(b, p0 + n0 * 0.011, n0); E.merge_duplicate_slots(b); parts.append(b)
    # Drag handle (polymer) between the back plate and the spine ridge, care label at the back hem.
    hp = [Vector((-0.050, 0.0, 1.233)), Vector((-0.040, 0.0, 1.262)), Vector((0.0, 0.0, 1.276)), Vector((0.040, 0.0, 1.262)), Vector((0.050, 0.0, 1.233))]
    hpath = []; hn = []
    for p in hp:
        loc, nor = sb.ray(Vector((p.x, 0.4, min(p.z, 1.236))), Vector((0, -1, 0)))
        base = loc if loc is not None else Vector((p.x, 0.07, p.z))
        hpath.append(Vector((p.x, base.y + 0.012, p.z))); hn.append(Vector((0, 1, 0)))
    dh = sweep("DragHandle", hpath, hn, rrect(0.010, 0.024, 0.004, 2)); dh.data.materials.append(poly)
    finish(dh, None, smooth_angle=60); parts.append(dh)
    lab = E.grid_panel("CareLabel", [(-0.032, 0.962), (0.032, 0.962), (0.032, 0.992), (-0.032, 0.992)], 0.4, (6, 4), -1, back, 0.0012)
    E.set_mats(lab, [dec]); E.decal_uv(lab, (512, 192, 1024, 512), Vector((-1, 0, 0)), Vector((0, 0, 1)))
    finish(lab, None, uv=False); parts.append(lab)
    parts = [q for q in parts if q]
    grp = {}
    for q in parts: k = q.name.split(".")[0]; grp[k] = grp.get(k, 0) + tris(q)
    print("GROUPS", sorted(((v, k) for k, v in grp.items()), reverse=True))
    if os.environ.get("GEAR_E1C_DEBUG"):
        for q in parts:
            vs = [q.matrix_world @ v.co for v in q.data.vertices]
            lo = [round(min(v[i] for v in vs), 3) for i in range(3)]; hi = [round(max(v[i] for v in vs), 3) for i in range(3)]
            if max(h - l for h, l in zip(hi, lo)) > 0.30 or abs(lo[0]) > 0.2 or abs(hi[0]) > 0.2: print("BBOX", q.name, lo, hi)
    vest = E.join(parts, "RidgelineComposite"); E.merge_duplicate_slots(vest)
    sel(vest); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vest.modifiers.new("Tri", "TRIANGULATE"); sel(vest); bpy.ops.object.modifier_apply(modifier="Tri")
    report = {"lod0_tris": tris(vest), "materials": [m.name for m in vest.data.materials]}
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(vest, [body])
    report["shirt_clearance_m"], report["verts_inside_shirt"] = E.layer_clearance(vest, shirt, body)
    bpy.data.objects.remove(torso); bpy.data.objects.remove(shirt)
    E.transfer_weights(vest, body, {"pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"})
    E.bind(vest, rig, None)
    lod = E.make_lod1(vest, E.LOD1_RATIO); lod.parent = rig
    report["lod1_tris"] = tris(lod); report["bones"] = sorted(g.name for g in vest.vertex_groups)
    report.update(E.export("gear_body_armor_t4", [vest, lod], rig))
    return report

# ================================================================== T4 HELMET: Crestline Helm
def sort_elements(o):
    """Deterministic vert/edge/face order: distance from a fixed off-axis point."""
    bpy.context.scene.cursor.location = (0.2137, -0.4519, 1.9031)
    sel(o); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.sort_elements(type="CURSOR_DISTANCE", elements={"VERT", "EDGE", "FACE"}); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.scene.cursor.location = (0, 0, 0)

def crestline_helm():
    E.reset()
    rig = bpy.data.objects["AppearanceProofRig"]; body = bpy.data.objects["ProofBody"]
    hair = [bpy.data.objects["hair_short02_v1"]]
    head = E.proxy_from([body], "HeadProxy", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.12)
    hb = E.proxy_from([body] + hair, "HeadHair", keep=lambda c: c.z > 1.33 and abs(c.x) < 0.13)
    wv, fab, poly, cu, dec = mat("t4_weave"), mat("t4_fabric"), mat("t4_polymer"), mat("t4_copper"), mat("t4_decals")
    C = Vector((0.0, -0.050, 1.452)); EX = 2.5
    def sgnpow(v, p): return math.copysign(abs(v) ** p, v)
    def rim_z(theta):   # T3 high cut, slightly lower at the brow for the lip
        a = abs(math.degrees(theta))
        keys = [(0, 1.497), (30, 1.497), (55, 1.488), (72, 1.474), (100, 1.470), (130, 1.452), (155, 1.428), (180, 1.418)]
        for (a0, z0), (a1, z1) in zip(keys, keys[1:]):
            if a <= a1:
                t = (a - a0) / (a1 - a0); t = t * t * (3 - 2 * t); return z0 + (z1 - z0) * t
        return keys[-1][1]
    R = Vector((0.100, 0.112, 0.112))
    hpts = [v for v in Surf(hb).v if v.z > 1.40]
    def f(p, R):
        d = p - C; return abs(d.x / R.x) ** EX + abs(d.y / R.y) ** EX + abs(d.z / R.z) ** EX
    for _ in range(40):
        worst = max(f(p + (p - C).normalized() * 0.011, R) for p in hpts if p.z > rim_z(math.atan2(p.x, -p.y)) - 0.01)
        if worst <= 1.0: break
        R = R * (worst ** (1 / EX)) ** 0.5
    NS, NR = 56, 14
    def surf_pt(theta, phi):
        n = Vector((math.sin(phi) * math.sin(theta), -math.sin(phi) * math.cos(theta), math.cos(phi)))
        return C + Vector((R.x * sgnpow(n.x, 2 / EX), R.y * sgnpow(n.y, 2 / EX), R.z * sgnpow(n.z, 2 / EX)))
    def phi_rim(theta):
        zc = (rim_z(theta) - C.z) / R.z; return math.acos(max(-1, min(1, sgnpow(zc, EX / 2))))
    verts = [tuple(C + Vector((0, 0, R.z)))]; faces = []
    for r in range(1, NR + 1):
        t = r / NR
        for s in range(NS):
            th = -math.pi + 2 * math.pi * s / NS; p = surf_pt(th, phi_rim(th) * t)
            flare = 0.006 * max(0.0, (t - 0.82) / 0.18) ** 2
            q = p + (Vector((p.x - C.x, p.y - C.y, 0)).normalized() * flare if (p - C).length > 0 else Vector())
            verts.append(tuple(q))
    for s in range(NS): faces.append((0, 1 + s, 1 + (s + 1) % NS))
    for r in range(NR - 1):
        for s in range(NS):
            a = 1 + r * NS + s; b = 1 + r * NS + (s + 1) % NS; faces.append((a, a + NS, b + NS, b))
    shell = E.mesh_obj("Shell", verts, faces)
    sel(shell); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(shell, [wv, fab, poly])
    so = shell.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.008; so.offset = -1.0; so.use_even_offset = True
    so.use_rim = True; so.material_offset = 1; so.material_offset_rim = 2
    E.apply_all(shell); finish(shell, None, bevel=0.0012, segs=2, smooth_angle=50)
    ss = Surf(shell); parts = [shell]
    # Edge trim (polymer) with a copper bead.
    rim = []; rn = []
    for s in range(NS):
        th = -math.pi + 2 * math.pi * s / NS
        p = surf_pt(th, phi_rim(th)); h = Vector((p.x - C.x, p.y - C.y, 0)).normalized(); p = p + h * 0.006
        rim.append(p - Vector((0, 0, 0.0005))); rn.append(h)
    prof = [(0.0055 * math.cos(2 * math.pi * k / 8) - 0.004, 0.0055 * math.sin(2 * math.pi * k / 8)) for k in range(8)]
    trim = sweep("EdgeTrim", rim, rn, prof, closed=True, cap=False); trim.data.materials.append(poly); finish(trim, None, smooth_angle=70); parts.append(trim)
    bead = sweep("EdgeBead", [p + Vector((0, 0, 0.0052)) + h * 0.0012 for p, h in zip(rim, rn)], rn,
                 [(0.0016 * math.cos(2 * math.pi * k / 4), 0.0016 * math.sin(2 * math.pi * k / 4)) for k in range(4)], closed=True, cap=False)
    bead.data.materials.append(cu); finish(bead, None, smooth_angle=70, tile=0.06); parts.append(bead)
    def on_shell(theta, z, off):
        d = Vector((math.sin(theta), -math.cos(theta), 0))
        loc, nor = ss.ray(Vector((C.x, C.y, z)) + d * 0.4, -d)
        return loc + nor * off, nor
    # CREST: raised composite fin front-to-back over the crown, copper inlay along its spine.
    cpath = []; cn = []
    NC = 34
    for k in range(NC + 1):
        u = k / NC; th = 0.0 if u <= 0.5 else math.pi
        frac = (1 - 2 * u) if u <= 0.5 else (2 * u - 1)
        phi = phi_rim(th) * (0.30 + 0.62 * frac) if False else phi_rim(th) * frac
        if frac < 0.02: phi = 0.0
        p = surf_pt(th, max(phi, 0.0)); loc, nor = ss.nearest(p); cpath.append(loc); cn.append(nor)
    keep = [i for i in range(len(cpath)) if 0.12 <= i / NC <= 0.90]
    cpath = [cpath[i] for i in keep]; cn = [cn[i] for i in keep]
    m = len(cpath); crest_h = []
    for i in range(m):
        t = i / (m - 1); h = 0.0135 * math.sin(math.pi * min(1.0, t * 1.15)) ** 0.7 if t < 0.87 else 0.0135 * math.sin(math.pi * 0.9995) ** 0.7
        crest_h.append(max(0.002, 0.021 * (math.sin(math.pi * t) ** 0.55)))
    verts = []; faces = []; W = 0.016
    for i, (p, n) in enumerate(zip(cpath, cn)):
        t = (cpath[min(i + 1, m - 1)] - cpath[max(i - 1, 0)]).normalized(); side = t.cross(n).normalized(); h = crest_h[i]
        for (a, b) in ((-0.0008, -W), (h * 0.55, -W * 0.55), (h, -0.0016), (h, 0.0016), (h * 0.55, W * 0.55), (-0.0008, W)):
            verts.append(p + n * a + side * b)
    K = 6
    for i in range(m - 1):
        for q in range(K - 1): faces.append((i * K + q, i * K + q + 1, (i + 1) * K + q + 1, (i + 1) * K + q))
    faces.append(tuple(range(K))[::-1]); faces.append(tuple((m - 1) * K + q for q in range(K)))
    cr = E.mesh_obj("Crest", verts, faces)
    sel(cr); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(cr, [wv]); finish(cr, None, bevel=0.0009, segs=1, smooth_angle=35); parts.append(cr)
    inlay = [p + n * (crest_h[i] + 0.0006) for i, (p, n) in enumerate(zip(cpath, cn))][2:-2]
    parts.append(O.tube("CrestInlay", inlay, 0.0016, "t4_copper", seg=5))
    # Brow lip: short composite peak over the front rim.
    NA, NL = 16, 3; PK = 40.0; LEN = 0.020
    def lip_pt(i, j):
        th = math.radians(-PK + 2 * PK * i / NA); p = surf_pt(th, phi_rim(th)); h = Vector((p.x - C.x, p.y - C.y, 0)).normalized()
        L = LEN * math.cos(math.radians(90 * abs(math.degrees(th)) / PK)) ** 0.5; r = L * j / NL
        return p + h * (0.007 + r) + Vector((0, 0, 0.0035 - 0.25 * r))
    lv = []; lf = []
    for i in range(NA + 1):
        for j in range(NL + 1): lv.append(lip_pt(i, j))
    for i in range(NA):
        for j in range(NL):
            a = i * (NL + 1) + j; lf.append((a, a + NL + 1, a + NL + 2, a + 1))
    lip = E.mesh_obj("BrowLip", lv, lf)
    bm = bmesh.new(); bm.from_mesh(lip.data); bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0006); bmesh.ops.dissolve_degenerate(bm, dist=0.0006, edges=bm.edges[:]); bm.to_mesh(lip.data); bm.free()
    sel(lip); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    if sum(p.normal.z for p in lip.data.polygons) < 0:
        sel(lip); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode="OBJECT")
    E.set_mats(lip, [wv]); so = lip.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.0035; so.offset = -1.0; E.apply_all(lip)
    finish(lip, None, bevel=0.0010, segs=2, smooth_angle=40); parts.append(lip)
    # Raised composite ear panels with copper bolts (the high-cut sides get armour back).
    for sgn in (-1, 1):
        th = sgn * math.radians(90); p, n = on_shell(th, rim_z(th) + 0.026, 0.0)
        ep = O.patch("EarPanel", ss, p, Vector((0, -sgn * 1.0, 0)).cross(n).cross(n) * -1 if False else Vector((n.y, -n.x, 0)).normalized() * -sgn, Vector((0, 0, 1)),
                     0.074, 0.040, 0.0010, "t4_weave", thick=0.0, res=0.008, r=0.012)
        E.set_mats(ep, [wv]); s2 = ep.modifiers.new("Solid", "SOLIDIFY"); s2.thickness = 0.0050; s2.offset = 1.0; E.apply_all(ep)
        finish(ep, None, bevel=0.0012, segs=2, smooth_angle=35); parts.append(ep)
        es = Surf(ep); tv = Vector((n.y, -n.x, 0)).normalized()
        for w in (-0.027, 0.027): parts.append(screw("EarBolt", es, p + tv * w + n * 0.01, n_dir=n, r=0.0036))
        # polymer accessory rail just above the panel (T3), copper end screws
        path = []; nors = []
        for k in range(13):
            t2 = sgn * math.radians(64 + 52 * k / 12); q, nn = on_shell(t2, rim_z(t2) + 0.052, 0.0); path.append(q); nors.append(nn)
        rail = sweep("Rail", path, nors, rrect(0.0065, 0.012, 0.002, 2)); rail.data.materials.append(poly); finish(rail, None, smooth_angle=45); parts.append(rail)
        rs = Surf(rail)
        for k in (0, 12): parts.append(screw("RailScrew", rs, path[k] + nors[k] * 0.012, n_dir=nors[k], r=0.0030))
    # Front NVG shroud (T3 shape) in polymer with copper screws.
    loc, nor = on_shell(0.0, 1.522, 0.0)
    shd = box((0.048, 0.013, 0.030), (0, -0.0065, 0), name="Shroud")
    for v in shd.data.vertices:
        if v.co.z > 0: v.co.x *= 0.78
    finish(shd, [poly], bevel=0.0025, segs=2, uv=False); E.uv_world(shd)
    orient(shd, loc, nor); parts.append(shd); shs = Surf(shd)
    for x, z in ((-0.016, -0.008), (0.016, -0.008)):
        parts.append(screw("ShroudScrew", shs, loc + Vector((x, -0.03, z)), n_dir=nor, r=0.0028))
    # Etched copper maker plate at the rear.
    mp = O.patch("MakerPlate", ss, Vector((0, C.y + 0.25, 1.462)), Vector((-1, 0, 0)), Vector((0, 0, 1)), 0.044, 0.028, 0.0008, "t4_decals", thick=0.0, res=0.005, r=0.003)
    E.set_mats(mp, [dec]); E.decal_uv(mp, (0, 192, 512, 512), Vector((-1, 0, 0)), Vector((0, 0, 1))); parts.append(mp)
    # Retention harness (T3 path + checks): front/rear straps to a jaw junction, chin strap, buckle, chin cup, dial.
    import numpy as np
    sh_head = Surf(hb); HC = Vector((0.0, -0.035, 1.425)); strap_pts = []; strap_edges = []
    hv = np.array([tuple(hb.matrix_world @ v.co) for v in hb.data.vertices]) - np.array(tuple(HC))
    hr = np.linalg.norm(hv, axis=1); hd = hv / hr[:, None]; ccos = math.cos(math.radians(3.0))
    def cone_r(q):
        d = np.array(tuple((q - HC).normalized())); mm = hd @ d > ccos
        return float(hr[mm].max()) if mm.any() else 0.0
    def outer(p, off):
        d = (p - HC).normalized(); loc, nor = sh_head.ray(HC + d * 0.4, -d)
        if loc is None: loc, nor = sh_head.nearest(p)
        n = nor if nor.dot(d) > 0 else -nor
        return loc + d * off, n.lerp(d, 0.5).normalized()
    def skin_path(raw, off, n=5, half_w=0.0085):
        path = []; nors = []
        for i in range(len(raw) - 1):
            for s in range(n):
                q, mm = outer(raw[i].lerp(raw[i + 1], s / n), off); path.append(q); nors.append(mm)
        q, mm = outer(raw[-1], off); path.append(q); nors.append(mm)
        sm = E.smooth_pts(path); out = []
        for p0 in sm:
            q, mm = outer(p0, off); out.append(q if (q - HC).length > (p0 - HC).length else p0)
        for i in range(len(out)):
            t = (out[min(i + 1, len(out) - 1)] - out[max(i - 1, 0)]).normalized(); side = t.cross(nors[i]).normalized()
            dr = (out[i] - HC).normalized(); lift = 0.0
            for e in (-half_w, 0.0, half_w):
                q = out[i] + side * e; h, _ = outer(q, 0.0)
                lift = max(lift, (h - HC).length + 0.0015 - (q - HC).length, cone_r(q) + 0.0012 - (q - HC).length)
            if lift > 0.0: out[i] = out[i] + dr * lift
            strap_edges.extend([out[i] - side * half_w, out[i] + side * half_w])
        strap_pts.extend(out); return out, nors
    def rim_point(deg, sgn):
        th = sgn * math.radians(deg); p = surf_pt(th, phi_rim(th)); return p - Vector((0, 0, 0.004))
    sprof = [(0, -0.0080), (0.0016, -0.0080), (0.0016, 0.0080), (0, 0.0080)]
    for sgn in (-1, 1):
        j = Vector((sgn * 0.072, -0.095, 1.385))
        for deg in (72, 128):
            a = rim_point(deg, sgn)
            # Front strap: T3 ran it over the cheekbone, where the neck-weighted jaw skin rises into it in
            # the sprint pose (T3 and v1 of this helm: -7.5 mm). Start it further back and stand it off more.
            if deg < 90: raw = [a, a.lerp(j, 0.5) + Vector((sgn * 0.014, 0.008, 0)), j]
            # The T3 rear strap cut across the back of the ear (T3 report: clearance -0.0039 at the ear):
            # route it behind the ear and under the lobe (ear spans y -0.053..-0.026, z 1.39..1.45).
            else: raw = [a, Vector((sgn * 0.083, 0.004, 1.400)), Vector((sgn * 0.079, -0.040, 1.374)), j]
            path, nors = skin_path(raw, 0.0065 if deg < 90 else 0.0045, half_w=0.008)
            s = sweep("Strap", path, nors, sprof); s.data.materials.append(fab); finish(s, None, smooth_angle=60); parts.append(s)
        path, nors = skin_path([j, Vector((sgn * 0.045, -0.135, 1.352)), Vector((0.0, -0.150, 1.345))], 0.0045, half_w=0.008)
        s = sweep("ChinStrap", path, nors, sprof); s.data.materials.append(fab); finish(s, None, smooth_angle=60); parts.append(s)
        jn = box((0.020, 0.006, 0.020), (0, 0, 0), name="Junction"); loc, nor = sh_head.nearest(j)
        orient(jn, loc + nor * 0.0085, nor); finish(jn, [poly], bevel=0.0018, segs=2); parts.append(jn)
        parts.append(screw("JunctionRivet", Surf(jn), loc + nor * 0.03, n_dir=nor, r=0.0030))
    loc, nor = sh_head.nearest(Vector((0.040, -0.140, 1.350)))
    bk = box((0.026, 0.008, 0.016), (0, 0, 0), name="ChinBuckle"); orient(bk, loc + nor * 0.009, nor, up=Vector((0, -0.3, 1)))
    finish(bk, [poly], bevel=0.002, segs=2); parts.append(bk)
    loc, nor = sh_head.nearest(Vector((0.0, -0.160, 1.352)))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.022, location=(0, 0, 0))
    cup = bpy.context.active_object; cup.scale = (1.0, 0.30, 0.58)   # flatter than T3 (read as a mic ball)
    bm = bmesh.new(); bm.from_mesh(cup.data); bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.002], context="VERTS"); bm.to_mesh(cup.data); bm.free()
    so = cup.modifiers.new("Solid", "SOLIDIFY"); so.thickness = 0.003; E.apply_all(cup)
    orient(cup, loc + nor * 0.008, nor); finish(cup, [fab], smooth_angle=60); parts.append(cup)
    loc, nor = sh_head.ray(Vector((0, 0.4, 1.408)), Vector((0, -1, 0)))
    band_raw = [rim_point(140, -1), Vector((-0.045, loc.y - 0.004, 1.405)), Vector((0, loc.y, 1.404)), Vector((0.045, loc.y - 0.004, 1.405)), rim_point(140, 1)]
    path, nors = skin_path(band_raw, 0.005, half_w=0.009)
    hband = sweep("Harness", path, nors, [(0, -0.009), (0.0022, -0.009), (0.0022, 0.009), (0, 0.009)]); hband.data.materials.append(poly)
    finish(hband, None, smooth_angle=60); parts.append(hband)
    dial = cyl(0.017, 0.011, (0, -0.0055, 0), rot=(math.pi / 2, 0, 0), verts=32, name="Dial")
    for i, v in enumerate(dial.data.vertices):
        if i % 2 == 0: v.co.x *= 0.93; v.co.z *= 0.93
    finish(dial, [poly], bevel=0.0012, segs=2, uv=False); E.uv_world(dial)
    capd = cyl(0.009, 0.003, (0, -0.0115, 0), rot=(math.pi / 2, 0, 0), verts=20, name="DialCap"); finish(capd, [cu], bevel=0.0008, segs=1, tile=0.06)
    d = E.join([dial, capd], "Dial"); orient(d, Vector((0, loc.y + 0.008, 1.404)), Vector((0, 1, 0))); E.merge_duplicate_slots(d); parts.append(d)
    parts = [q for q in parts if q]
    if os.environ.get("GEAR_E1C_DEBUG"):
        for q in parts:
            c, n = E.clearance(q, [hb])
            if n: print("PART_INSIDE", q.name, c, n, "vs head only:", E.clearance(q, [head]), "vs hair only:", E.clearance(q, hair))
    grp = {}
    for q in parts: k = q.name.split(".")[0]; grp[k] = grp.get(k, 0) + tris(q)
    print("GROUPS", sorted(((v, k) for k, v in grp.items()), reverse=True))
    helm = E.join(parts, "CrestlineHelm"); E.merge_duplicate_slots(helm)
    sel(helm); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    helm.modifiers.new("Tri", "TRIANGULATE"); sel(helm); bpy.ops.object.modifier_apply(modifier="Tri")
    # Some fabric (harness) faces come out in run-to-run varying order, which also made the decimated LOD1
    # vary. Sort verts/faces by distance from a fixed off-axis point so the export is byte-reproducible.
    sort_elements(helm)
    report = {"lod0_tris": tris(helm), "materials": [m.name for m in helm.data.materials], "radii_m": [round(x, 4) for x in R]}
    report["clearance_m"], report["verts_inside_skin"] = E.clearance(helm, [hb])
    buried = 0
    for p, tol in [(q, 0.002) for q in strap_pts] + [(q, 0.0005) for q in strap_edges]:
        dd = (p - HC).normalized(); loc, nor = sh_head.ray(HC + dd * 0.4, -dd)
        if loc is not None and (loc - HC).length > (p - HC).length - tol: buried += 1
    report["strap_points"] = len(strap_pts) + len(strap_edges); report["strap_points_in_hair"] = buried
    for o in (head, hb): bpy.data.objects.remove(o)
    E.rigid_weights(helm, "head"); E.bind(helm, rig, None)
    lod = E.make_lod1(helm, E.LOD1_RATIO); lod.parent = rig
    # Decimate COLLAPSE keeps the same LOD1 geometry run to run but not the same element order (harness
    # fabric); re-sort it the same way as LOD0 so the export is byte-reproducible.
    sort_elements(lod)
    # ...and its collapse-interpolated UVs differ in the last float bits; snap them to a 1/65536 grid.
    for uvl in lod.data.uv_layers:
        co = [0.0] * (len(uvl.data) * 2); uvl.data.foreach_get("uv", co)
        uvl.data.foreach_set("uv", [round(c * 65536.0) / 65536.0 for c in co])
    report["lod1_tris"] = tris(lod); report["bones"] = ["head"]
    report.update(E.export("gear_helmet_t4", [helm, lod], rig))
    return report

if __name__ == "__main__":
    which = os.environ.get("GEAR_E1C_ONLY", "")
    report = {}
    if which in ("", "vest"): report["gear_body_armor_t4"] = ridgeline_composite()
    if which in ("", "helmet"): report["gear_helmet_t4"] = crestline_helm()
    for k in report: report[k]["tool"] = "tools/blender_midstyle/build_gear_e1c.py (gear art E1-C, T3 base topology + composite panels)"
    print("GEAR_E1C", json.dumps(report))
    rp = os.path.join(E.OUT, "BUILD-REPORT.json")
    old = json.load(open(rp)) if os.path.exists(rp) else {}
    old.update(report); json.dump(old, open(rp, "w"), indent=1)
