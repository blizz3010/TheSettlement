# city_bridge_b2: Nova Reach steel truss bridge B2 (deck, truss, taper, abutment, pier, police-block props) (original near-future design, original English branding only). Blender 4.2, metres, Z-up -> glTF +Y up.
# Blender 4.2, metres, Z-up -> glTF/Godot +Y up, transforms applied.  Shell pieces: origin = bottom centre of the shop frontage ON THE BUILDING LINE, street side = glTF +Z (Blender -Y), the building extends BEHIND the line (glTF -Z).
# Interiors and props: see README.  Nodes per file: <id>_LOD0, <id>_LOD1 (<id>_LOD2 for shells), <id>_col (hidden via KHR_node_visibility) + mk_* / snap_* empties.
# The facade vocabulary (bay frame, pilasters, string course, stallriser, storefront glass, parapet, roof units) is the city_building_kit's code, copied here so this folder rebuilds on its own.
#   python3 make_textures_pw.py ../textures ; sh collect_textures.sh ../textures ; blender -b --factory-startup -P build_city_pawn_shop.py -- <out_dir> [ids]
import bpy, bmesh, math, os, sys, json, random, zlib
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.join(HERE, "out")
ONLY = ARGS[1].split(",") if len(ARGS) > 1 else None
TEX = os.environ.get("CT_TEX", os.path.join(HERE, "..", "textures"))
LAY = json.load(open(os.path.join(HERE, "br_layout.json"))); L = LAY["signs"]; GD = LAY["goods"]
WIN = json.load(open(os.path.join(HERE, "win_layout.json")))      # city_window_atlas
NPX = 1024.0
TAU = 2 * math.pi
MATS, PARTS, MARK = {}, [], {}
NOGRP = [False]
GRP, GPIV = [""], {}     # sub-node group (separate glTF node, e.g. a door leaf) and its pivot (Blender coords, piece frame)
REMAP = {}     # per-asset material substitution (shells fold CT_Paint into CT_Concrete to stay at 5 materials)
LODL = [0]
FRAME = [Matrix.Identity(4)]
GCLS, GN, ID_CUR, TAG, PN = ["shop"], [0], [""], [""], [0]
def S(hi, lo): return hi if LODL[0] == 0 else lo
def HI(): return LODL[0] == 0

# ------------------------------------------------------------------ materials
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.unit_settings.system = "METRIC"
    MATS.clear(); PARTS.clear(); REMAP.clear(); GRP[0] = ""; GPIV.clear(); MARK.clear(); FRAME[0] = Matrix.Identity(4); GN[0] = 0
def _img(n, nc, ext="jpg"):
    im = bpy.data.images.load(os.path.join(TEX, n + "." + ext), check_existing=True)
    im.colorspace_settings.name = "Non-Color" if nc else "sRGB"; return im
def _grp():
    g = bpy.data.node_groups.get("glTF Material Output")
    if g: return g
    g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree"); g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat"); return g
def pbr(name, tex, emit=None, nstr=1.0, factor=None):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    base = nt.nodes.new("ShaderNodeTexImage"); base.image = _img(tex + "_base", False)
    if factor:
        mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs[0].default_value = 1.0; mx.inputs[7].default_value = (*factor, 1.0)
        nt.links.new(base.outputs["Color"], mx.inputs[6]); nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    else: nt.links.new(base.outputs["Color"], b.inputs["Base Color"])
    orm = nt.nodes.new("ShaderNodeTexImage"); orm.image = _img(tex + "_orm", True)
    sep = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"]); nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    out = nt.nodes.new("ShaderNodeGroup"); out.node_tree = _grp(); nt.links.new(sep.outputs["Red"], out.inputs["Occlusion"])
    nor = nt.nodes.new("ShaderNodeTexImage"); nor.image = _img(tex + "_normal", True)
    nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = nstr
    nt.links.new(nor.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    if emit:
        em = nt.nodes.new("ShaderNodeTexImage"); em.image = _img(tex + "_" + emit, False)
        nt.links.new(em.outputs["Color"], b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = 1.0
    MATS[name] = m; return m
def make_materials():
    pbr("CT_Brick", "ct_brick"); pbr("CT_Concrete", "ct_concrete"); pbr("CT_Dark", "ct_dark"); pbr("CT_NSigns", "ct_nsigns", emit="emit", nstr=0.5)
    pbr("CT_Tile", "ct_tile", nstr=0.7); pbr("CT_Plaster", "ct_plaster", nstr=0.8); pbr("CT_NGoods", "ct_ngoods", nstr=0.0)
    pbr("CT_Glass", "ct_windows", emit="emit", nstr=0.0)       # the kit's ONE glass material (city_window_atlas), emissiveFactor written as 0
WORLD_UV = {"CT_Brick": 4.0, "CT_Concrete": 2.0, "CT_Tile": 2.0, "CT_Plaster": 2.0}
# ------------------------------------------------------------------ geometry helpers
def emit_bm(bm, name, mat, xf=None, small=False):
    bm.normal_update()
    if xf is not None: bm.transform(xf)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(MATS[REMAP.get(mat, mat)])
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); PARTS.append(ob); ob["grp"] = "" if NOGRP[0] else GRP[0]; return ob
def xf_of(c, rot=(0, 0, 0)):
    return Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
def uv_tile(bm, tile=.4, off=(0.0, 0.0)):
    uvl = bm.loops.layers.uv.verify()
    for fa in bm.faces:
        n = fa.normal; ax = max(range(3), key=lambda i: abs(n[i])); a, b = [i for i in range(3) if i != ax]
        for l in fa.loops: l[uvl].uv = (l.vert.co[a] / tile + off[0], l.vert.co[b] / tile + off[1])
def rect_uv(key):
    x, y, w, h = L[key] if key in L else GD[key]; return x / NPX, (x + w) / NPX, 1 - (y + h) / NPX, 1 - y / NPX
def uv_atlas(bm, key, face="front", side=None):
    """planar-map atlas rect `key` (gsigns or goods) onto the largest front (-Y) / back (+Y) / top (+Z) face; every other face samples the rect `side` (default: swatch_dark for signs, cardboard for goods)"""
    uvl = bm.loops.layers.uv.verify(); d = {"front": Vector((0, -1, 0)), "back": Vector((0, 1, 0)), "top": Vector((0, 0, 1))}[face]
    f0 = max([f for f in bm.faces if f.normal.dot(d) > .99], key=lambda f: f.calc_area())
    ax = (0, 2) if face != "top" else (0, 1)
    xs = [v.co[ax[0]] for v in f0.verts]; zs = [v.co[ax[1]] for v in f0.verts]; x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
    u0, u1, v0, v1 = rect_uv(key); sk = side or ("cardboard" if key in GD else "swatch_dark"); sw = rect_uv(sk); sc = ((sw[0] + sw[1]) / 2, (sw[2] + sw[3]) / 2)
    for f in bm.faces:
        for l in f.loops:
            if f is f0:
                t = (l.vert.co[ax[0]] - x0) / (x1 - x0); t = 1 - t if face == "back" else t; s = (l.vert.co[ax[1]] - z0) / (z1 - z0)
                if face == "top": s = 1 - s
                l[uvl].uv = (u0 + t * (u1 - u0), v0 + s * (v1 - v0))
            else: l[uvl].uv = sc
def bmbox(size, bev, segs):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bev > 0: bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bev, min(size) * .45), offset_type="OFFSET", segments=segs, profile=.5, affect="EDGES", clamp_overlap=True)
    bm.normal_update(); return bm
def rbox(name, mat, c, size, bev=0.0, segs=1, rot=(0, 0, 0), rect=None, face="front", tile=None, small=False, side=None):
    if LODL[0] == 1: bev = 0.0
    bm = bmbox(size, bev, segs); xf = FRAME[0] @ xf_of(c, rot)
    if rect is not None: uv_atlas(bm, rect, face, side); return emit_bm(bm, name, mat, xf)
    if mat in WORLD_UV: bm.transform(xf); bm.normal_update(); uv_tile(bm, tile or WORLD_UV[mat]); return emit_bm(bm, name, mat, None)
    uv_tile(bm, tile or .4); return emit_bm(bm, name, mat, xf)
def B(name, mat, x0, x1, y0, y1, z0, z1, bev=0.0, segs=1, **kw):
    return rbox(name, mat, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), bev, segs, **kw)
def _cylbm(r, h, segs, r2=None, tile=.12):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=h)
    uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops: l[uvl].uv = (l.vert.co.x / tile + .21, l.vert.co.y / tile + .43) if abs(f.normal.z) > .7 else (l.vert.co.z / tile, math.atan2(l.vert.co.y, l.vert.co.x) * r / tile)
    return bm
def cyl(name, mat, c, r, h, segs=16, rot=(0, 0, 0), r2=None, tile=.3):
    return emit_bm(_cylbm(r, h, S(segs, max(6, segs // 2)), r2, tile), name, mat, FRAME[0] @ xf_of(c, rot))
def tube(name, mat, p0, p1, r, segs=10, tile=.3):
    p0 = Vector(p0); p1 = Vector(p1); d = p1 - p0; q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return emit_bm(_cylbm(r, d.length, S(segs, max(5, segs // 2)), None, tile), name, mat, FRAME[0] @ Matrix.Translation((p0 + p1) / 2) @ q.to_matrix().to_4x4())
def bolt(name, mat, c, axis="y", r=.015, h=.012, segs=8):
    if not HI(): return None
    rot = {"z": (0, 0, 0), "y": (math.pi / 2, 0, 0), "x": (0, math.pi / 2, 0)}[axis]
    return cyl(name, mat, c, r, h, segs, rot)
def signbox(name, key, x0, x1, z0, z1, y_front, d=0.012, face="front", rot=(0, 0, 0), cx=None):
    """thin emissive sign face (closed box) whose front (-Y) face carries atlas rect `key`."""
    return rbox(name, "CT_NSigns", ((x0 + x1) / 2, y_front + (d / 2 if face == "front" else -d / 2), (z0 + z1) / 2), (x1 - x0, d, z1 - z0), 0.0, rect=key, face=face, rot=rot)
def mk(name, pos, rx=0.0, rz=0.0):
    """marker in the CURRENT frame (Blender coords of the piece frame); FRAME is applied; TAG[0] is appended to the name"""
    p = FRAME[0] @ Vector(pos); fr = FRAME[0].to_euler("XYZ").z; MARK[name + TAG[0]] = ((p.x, p.y, p.z), rx, rz + fr)
def mg(name, x, y, z, dx=0.0, dz=1.0):
    """gameplay marker given in glTF coords of the piece frame (x, y up, z); +Z of the marker points along (dx, dz) in the glTF ground plane (towards the player, ATM convention)"""
    mk(name, (x, -z, y), 0.0, math.atan2(dx, dz))
# snap rotation conventions (Blender euler on an empty; glTF +Z = Blender -Y): out -X: rz=-90 deg, +X: rz=+90, up: rx=-90, down: rx=+90, back(+Y): rz=180
SN = {"front": (0, 0), "left": (0, -math.pi / 2), "right": (0, math.pi / 2), "up": (-math.pi / 2, 0), "down": (math.pi / 2, 0), "back": (0, math.pi)}
def snap(name, pos, out): rx, rz = SN[out]; MARK[name] = (pos, rx, rz)

T = 0.6
def pilaster(H, base=0.28, cap=0.0, x0=-2.0):
    B("pilaster", "CT_Concrete", x0, x0 + .3, -.10, 0.0, 0, H, .010, S(2, 1))
    if base: B("pil_base", "CT_Concrete", x0, x0 + .36, -.14, 0.0, 0, base, .012, S(2, 1))
    if cap: B("pil_cap", "CT_Concrete", x0, x0 + .38, -.15, 0.0, H - cap - .22, H - .22, .012, S(2, 1))
def band(H, h=.20, proj=.08, x0=-2.0, x1=2.0): B("band", "CT_Concrete", x0, x1, -proj, 0.0, H - h, H, .010, S(2, 1))
def wall(name, x0, x1, z0, z1, mat="CT_Brick", y0=0.0, y1=T): B(name, mat, x0, x1, y0, y1, z0, z1)
def windowed_wall(H, ox0, ox1, oz0, oz1, mat="CT_Brick", x0=-2.0, x1=2.0):
    wall("w_left", x0, ox0, 0, H, mat); wall("w_right", ox1, x1, 0, H, mat); wall("w_bot", ox0, ox1, 0, oz0, mat); wall("w_top", ox0, ox1, oz1, H, mat)
def frame_bars(x0, x1, z0, z1, t=.07, y0=.16, y1=.32, mull=(), trans=(), mat="CT_Dark", bev=.004):
    B("fr_b", mat, x0, x1, y0, y1, z0, z0 + t, bev, 1); B("fr_t", mat, x0, x1, y0, y1, z1 - t, z1, bev, 1); B("fr_l", mat, x0, x0 + t, y0, y1, z0, z1, bev, 1); B("fr_r", mat, x1 - t, x1, y0, y1, z0, z1, bev, 1)
    if HI():
        for i, mx in enumerate(mull): B("fr_m%d" % i, mat, mx - t / 2, mx + t / 2, y0, y1, z0 + t, z1 - t, bev, 1)
        for i, tz in enumerate(trans): B("fr_tr%d" % i, mat, x0 + t, x1 - t, y0, y1, tz - t / 2, tz + t / 2, bev, 1)
def glass_cell(idx, up=False):
    """UV for a pane box = window-atlas cell `idx`: the big front (-Y) face (or the top face for a skylight) maps 0..1 over the cell, every other face samples the cell centre."""
    def fn(bm):
        uvl = bm.loops.layers.uv.verify(); d = Vector((0, 0, 1)) if up else Vector((0, -1, 0)); f0 = max([f for f in bm.faces if f.normal.dot(d) > .99], key=lambda f: f.calc_area())
        xs = [v.co.x for v in f0.verts]; ys = [v.co.y for v in f0.verts]; zs = [v.co.z for v in f0.verts]; x0, x1 = min(xs), max(xs)
        a0, a1 = (min(ys), max(ys)) if up else (min(zs), max(zs)); c = WIN["cells"][idx]; u0, v0, u1, v1 = c["gltf_uv_rect"]; cu, cv = (u0 + u1) / 2, 1 - (v0 + v1) / 2
        for f in bm.faces:
            for l in f.loops:
                if f is f0:
                    t = (l.vert.co.x - x0) / (x1 - x0); s = ((l.vert.co.y if up else l.vert.co.z) - a0) / (a1 - a0)
                    l[uvl].uv = (u0 + t * (u1 - u0), 1 - (v0 + (1 - s if not up else 1 - s) * (v1 - v0)))
                else: l[uvl].uv = (cu, cv)
    return fn
def pane(x0, x1, z0, z1, y=.26, up=False, name="glass"):
    cl = WIN["classes"][GCLS[0]]; GN[0] += 1; idx = cl[zlib.crc32(("%s|%d" % (ID_CUR[0], GN[0])).encode()) % len(cl)]
    bm = bmbox((x1 - x0, .024, z1 - z0), 0.0, 1); glass_cell(idx, up)(bm); return emit_bm(bm, name, "CT_Glass", FRAME[0] @ xf_of(((x0 + x1) / 2, y, (z0 + z1) / 2)))
ID_CUR = [""]
def sky_glass(x0, x1, y0, y1, z0, z1):
    cl = WIN["classes"]["misc"]; GN[0] += 1; idx = cl[zlib.crc32(("%s|%d" % (ID_CUR[0], GN[0])).encode()) % len(cl)]
    bm = bmbox((x1 - x0, y1 - y0, z1 - z0), 0.0, 1); glass_cell(idx, True)(bm); return emit_bm(bm, "skylight_glass", "CT_Glass", FRAME[0] @ xf_of(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)))
def finish_bay(H, ground=False, snaps=True):
    pass     # snap markers of the kit bays are not carried into the shells (the shell has its own snap_*)
UH = 3.2
GH = 4.5
def gf_common(opening_x=1.65, oz0=.70, oz1=3.45, brick_top=True, fascia=None, housing=True):
    pilaster(GH, base=.30, cap=.0); band(GH, .22, .13)
    wall("pier_r", opening_x, 2.0, 0, GH); wall("pier_l", -2.0, -opening_x, 0, GH)
    wall("head", -opening_x, opening_x, oz1, GH)
    B("stallriser", "CT_Concrete", -opening_x, opening_x, -.05, T, 0, oz0, .010, S(2, 1))
    if HI():
        for k in range(2): B("riser_reveal%d" % k, "CT_Dark", -opening_x + .05, opening_x - .05, -.056, -.05, .18 + k * .22, .20 + k * .22, .003, 1)
    if fascia:
        B("fascia_housing", "CT_Dark", -1.5, 1.5, -.16, 0.0, 3.46, 4.28, .016, S(2, 1))
        signbox("fascia_sign", fascia, -1.4, 1.4, 3.52, 4.22, -.16, .012)
        if HI():
            for sx in (-1.42, 1.42): bolt("fascia_bolt%d" % sx, "CT_Dark", (sx, -.166, 3.87), "y", .02, .01)
            for sx in (-1.42, 1.42):
                for sz in (3.56, 4.18): bolt("fascia_bolt%d_%d" % (sx, int(sz * 100)), "CT_Dark", (sx, -.166, sz), "y", .02, .01)
    gf_detail(opening_x, oz0, oz1, fascia)
def gf_detail(opening_x, oz0, oz1, fascia):
    """HI-only dressing shared by all ground floors: dentils, stallriser tile joints, sign lamps, camera, trim."""
    if not HI(): return
    for k in range(6): w = .33 if k % 2 == 0 else .2; B("quoin%d" % k, "CT_Concrete", 2.0 - w, 2.0, -.035, 0.0, .55 + k * .48, .55 + k * .48 + .26, .004, 1)
    for k in range(1, 7): x = -opening_x + k * (2 * opening_x / 7); B("riser_joint%d" % k, "CT_Dark", x - .008, x + .008, -.056, -.048, .02, oz0 - .02, .002, 1)
    if fascia:
        for sx in (-1.0, 1.0):
            tube("lamp_arm%d" % sx, "CT_Dark", (sx, -.17, 4.18), (sx, -.40, 4.40), .014, 10); B("lamp_head%d" % sx, "CT_Dark", sx - .14, sx + .14, -.50, -.34, 4.36, 4.44, .012, 1)
        for sx in (-1.46, 1.46): B("fascia_cap%d" % sx, "CT_Concrete", sx - .03, sx + .03, -.17, .0, 3.44, 4.30, .004, 1)
    B("cam_box", "CT_Dark", 1.66, 1.88, -.18, -.02, 3.0, 3.12, .008, 1); cyl("cam_dome", "CT_Dark", (1.77, -.14, 2.96), .06, .06, 10)
    B("pier_trim_l", "CT_Dark", -opening_x - .03, -opening_x, -.012, .0, oz0, oz1, .002, 1); B("pier_trim_r", "CT_Dark", opening_x, opening_x + .03, -.012, .0, oz0, oz1, .002, 1)
def storefront_glass(x0, x1, z0, z1, mull=(), trans=(2.62,), t=.08):
    frame_bars(x0, x1, z0, z1, t, y0=.14, y1=.30, mull=mull, trans=trans, bev=.005); pane(x0 + t, x1 - t, z0 + t, z1 - t, .24)
def ad_cabinet(x0, x1, z0, z1, key):
    B("ad_cabinet", "CT_Dark", x0, x1, -.04, .30, z0, z1, .016, S(2, 1))
    w = x1 - x0 - .18; h = w / (256 / 384); zc = (z0 + z1) / 2
    signbox("ad_screen", key, (x0 + x1) / 2 - w / 2, (x0 + x1) / 2 + w / 2, zc - h / 2, zc + h / 2, -.04, .012)
    if HI():
        for sx in (x0 + .05, x1 - .05): bolt("ad_bolt%.2f" % sx, "CT_Dark", (sx, -.046, z1 - .06), "y", .014, .008)
def gf_window(fascia, ad=None):
    gf_common(fascia=fascia)
    if ad:
        ad_cabinet(-1.58, -.50, .78, 3.40, ad); storefront_glass(-.50, 1.58, .78, 3.40, mull=(.55,), trans=(2.62,))
    else:
        storefront_glass(-1.58, 1.58, .78, 3.40, mull=(-.52, .52), trans=(2.62,))
    B("step", "CT_Concrete", -1.65, 1.65, -.20, 0.0, 0, .05, .008, S(2, 1))
    if HI():
        for sx in (-1.0, 1.0): B("sill_light%d" % sx, "CT_Dark", sx - .12, sx + .12, -.05, -.0, .74, .78, .003, 1)
    finish_bay(GH, True); mk("mk_stand", (0, -1.0, 0)); mk("mk_sign_light", (0, -0.30, 3.85))
def gf_door(fascia, ad=None):
    gf_common(fascia=fascia)
    if ad:
        ad_cabinet(-1.58, -.62, .78, 3.40, ad)
    else: storefront_glass(-1.58, -.97, .78, 3.40, trans=(2.62,))
    storefront_glass(.97, 1.58, .78, 3.40, trans=(2.62,))
    storefront_glass(-.97, .97, 2.50, 3.40, trans=())                       # transom light over the doors
    # doors: two glass leaves with stiles, push bars, kick plates
    for sx in (-1, 1):
        x0, x1 = (0.0, .93) if sx > 0 else (-.93, 0.0)
        frame_bars(x0 + (.015 if sx > 0 else .0), x1 - (.0 if sx > 0 else .015), .06, 2.48, .09, y0=.16, y1=.28, bev=.005); pane(x0 + .1, x1 - .1, .15, 2.39, .22)
        B("kick%d" % sx, "CT_Dark", x0 + .1, x1 - .1, .13, .30, .06, .38, .004, 1) if False else None
        if HI():
            bx = .17 * sx; tube("pushbar%d" % sx, "CT_Dark", (bx, .04, .95), (bx, .04, 1.45), .018, 10)
            for z in (.98, 1.42): tube("standoff%d_%d" % (sx, int(z * 100)), "CT_Dark", (bx, .04, z), (bx, .17, z), .008, 6)
    B("door_threshold", "CT_Concrete", -1.0, 1.0, -.45, 0.0, 0, .06, .010, S(2, 1))
    if HI():
        B("door_closer", "CT_Dark", -.2, .2, .12, .24, 2.40, 2.48, .006, 1)
    finish_bay(GH, True); mk("mk_door", (0, -0.5, 0)); mk("mk_stand", (0, -1.4, 0)); mk("mk_sign_light", (0, -0.30, 3.85))
PH = 1.2
def parapet_face(x0, x1):
    B("cornice1", "CT_Concrete", x0, x1, -.24, T, 0, .14, .010, S(2, 1)); B("cornice2", "CT_Concrete", x0, x1, -.14, T, .14, .28, .010, S(2, 1))
    if HI():
        xs = [x0 + .30 + k * .60 for k in range(int((x1 - x0) / .6))]
        for i, cx in enumerate(xs): B("corbel%d" % i, "CT_Concrete", cx - .09, cx + .09, -.20, 0.0, -.24, 0.0, .008, 1)
    B("parapet", "CT_Brick", x0, x1, 0.0, .45, .28, 1.10); B("coping", "CT_Concrete", x0, x1, -.10, .55, 1.10, PH, .012, S(2, 1))
    if HI():
        B("parapet_reveal", "CT_Concrete", x0 + .05, x1 - .05, -.02, 0.0, .62, .66, .004, 1)
def parapet_bay():
    parapet_face(-2.0, 2.0); finish_bay(PH)
def roof_hvac():
    B("curb", "CT_Concrete", -1.5, 1.5, -.8, .8, 0, .25, .012, S(2, 1))
    for i, x in enumerate((-.85, .85)):
        B("ac%d" % i, "CT_Paint", x - .6, x + .6, -.55, .55, .25, 1.15, .035, S(2, 1)); cyl("fan%d" % i, "CT_Dark", (x, 0, 1.16), .42, .03, 24)
        if HI():
            for k in range(6): B("grille%d_%d" % (i, k), "CT_Dark", x - .58, x - .55, -.45, .45, .35 + k * .12, .39 + k * .12, .003, 1)
            for a in range(4): tube("fan_bar%d_%d" % (i, a), "CT_Dark", (x - .4 * math.cos(a * math.pi / 4), -.4 * math.sin(a * math.pi / 4), 1.18), (x + .4 * math.cos(a * math.pi / 4), .4 * math.sin(a * math.pi / 4), 1.18), .008, 5)
    B("duct", "CT_Dark", -1.4, 1.4, .60, .90, .55, .85, .02, S(2, 1)); B("duct_up", "CT_Dark", 1.1, 1.4, .6, .9, .85, 2.0, .02, S(2, 1))
    cyl("duct_cap", "CT_Paint", (1.25, .75, 2.05), .22, .10, 16, r2=.12); B("pipe_rack", "CT_Dark", -1.5, -1.3, -.7, -.5, .25, 1.0, .01, S(2, 1))
    tube("refrigerant", "CT_Paint", (-.2, .55, .3), (-.2, .75, .56), .02, 8)
    mk("mk_stand", (0, -1.3, 0))
def roof_tank():
    for sx in (-1, 1):
        for sy in (-1, 1): B("leg%d%d" % (sx, sy), "CT_Dark", sx * .75 - .05, sx * .75 + .05, sy * .75 - .05, sy * .75 + .05, 0, 1.0, .01, S(2, 1))
    B("frame_x", "CT_Dark", -.8, .8, -.04, .04, .45, .52, .006, 1); B("frame_y", "CT_Dark", -.04, .04, -.8, .8, .45, .52, .006, 1)
    B("platform", "CT_Dark", -.92, .92, -.92, .92, 1.0, 1.08, .012, S(2, 1))
    cyl("tank", "CT_Paint", (0, 0, 1.9), .85, 1.6, 36, tile=.6); cyl("tank_roof", "CT_Paint", (0, 0, 2.85), .88, .3, 36, r2=.12, tile=.6)
    for z in (1.4, 1.9, 2.4): cyl("band%d" % int(z * 10), "CT_Dark", (0, 0, z), .865, .05, 36, small=True) if False else cyl("band%d" % int(z * 10), "CT_Dark", (0, 0, z), .865, .05, 36)
    for i, x in enumerate((.9, 1.0)): tube("ladder_rail%d" % i, "CT_Dark", (.9 + 0 * x, -.12 + i * .24, 0), (.9, -.12 + i * .24, 3.0), .018, 8)
    if HI():
        for k in range(10): tube("rung%d" % k, "CT_Dark", (.9, -.12, .25 + k * .27), (.9, .12, .25 + k * .27), .01, 5)
    tube("pipe_out", "CT_Dark", (0, 0, 1.1), (0, -.0, 1.0), .05, 8)
    cyl("hatch", "CT_Dark", (0, 0, 3.01), .18, .06, 14)
    mk("mk_stand", (0, -1.4, 0))

# ------------------------------------------------------------------ overrides / extras
PZ = [4.5]    # parapet base height (top of the last storey)
FLAT = [False]
FLAT_BRICK = (0.65234375, 1 - 0.65234375)
def rbox(name, mat, c, size, bev=0.0, segs=1, rot=(0, 0, 0), rect=None, face="front", tile=None, small=False, side=None):
    if LODL[0] >= 1: bev = 0.0
    segs = 1      # pawn shop: single-segment bevels everywhere (keeps the shell + interior inside the 30-50k budget)
    bm = bmbox(size, bev, segs); xf = FRAME[0] @ xf_of(c, rot)
    if rect is not None: uv_atlas(bm, rect, face, side); return emit_bm(bm, name, mat, xf)
    if mat in WORLD_UV:
        bm.transform(xf); bm.normal_update(); uv_tile(bm, tile or WORLD_UV[mat])
        if FLAT[0] and mat == "CT_Brick":
            for l in [l for f in bm.faces for l in f.loops]: l[bm.loops.layers.uv.verify()].uv = FLAT_BRICK
        return emit_bm(bm, name, mat, None)
    uv_tile(bm, tile or .4); return emit_bm(bm, name, mat, xf)
def snap(name, pos, out): rx, rz = SN[out]; mk(name, pos, rx, rz)
def R(deg): return Matrix.Rotation(math.radians(deg), 4, "Z")
def at(x, z, ry=0.0, y=0.0):
    """frame for placing a piece at glTF (x, y, z) rotated ry degrees about glTF +Y (counter-clockwise from above): Blender y = -z, same rotation about Z"""
    FRAME[0] = Matrix.Translation((x, -z, y)) @ R(ry)
def noframe(): FRAME[0] = Matrix.Identity(4)
def colbox(x0, x1, y0, y1, z0, z1): return (((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0))   # (centre, size) in Blender coords of the piece frame

# ------------------------------------------------------------------ shells (origin: bottom centre of the frontage on the building line; the building extends behind, Blender +y)
def pcorner(vx, vy, rot):
    """parapet notch at an outer vertex (the two parapet faces leave a small square open at the outside corner)"""
    FRAME[0] = Matrix.Translation((vx, vy, PZ[0])) @ R(rot)
    B("c_cornice1", "CT_Concrete", 0.0, .24, -.24, 0.0, 0, .14, .010, S(2, 1)); B("c_cornice2", "CT_Concrete", 0.0, .14, -.14, 0.0, .14, .28, .010, S(2, 1)); B("c_coping", "CT_Concrete", 0.0, .10, -.10, 0.0, 1.10, PH, .008, S(2, 1))
    noframe()
def parapets(nbx, depth_bays):
    W2 = nbx * 2.0
    for i in range(nbx):                                                      # front + back
        cx = -W2 + 2.0 + 4.0 * i
        FRAME[0] = Matrix.Translation((cx, 0, PZ[0])); parapet_face(-2.0, 2.0)
        FRAME[0] = Matrix.Translation((cx, depth_bays * 4.0, PZ[0])) @ R(180); parapet_face(-2.0, 2.0)
    for j in range(depth_bays):                                              # west + east
        cy = 2.0 + 4.0 * j
        FRAME[0] = Matrix.Translation((-W2, cy, PZ[0])) @ R(-90); parapet_face(-2.0, 2.0)
        FRAME[0] = Matrix.Translation((W2, cy, PZ[0])) @ R(90); parapet_face(-2.0, 2.0)
    noframe(); D = depth_bays * 4.0
    pcorner(W2, 0, 0); pcorner(W2, D, 90); pcorner(-W2, D, 180); pcorner(-W2, 0, 270)
def parapet_face(x0, x1):
    B("cornice1", "CT_Concrete", x0, x1, -.24, T, 0, .14, .010, S(2, 1)); B("cornice2", "CT_Concrete", x0, x1, -.14, T, .14, .28, .010, S(2, 1))
    if HI():
        for i in range(5): cx = x0 + .4 + i * .8; B("corbel%d" % i, "CT_Concrete", cx - .09, cx + .09, -.20, 0.0, -.24, 0.0, 0.0, 1)
    B("parapet", "CT_Brick", x0, x1, 0.0, .45, .28, 1.10); B("coping", "CT_Concrete", x0, x1, -.10, .55, 1.10, PH, .012, S(2, 1))
    if HI(): B("parapet_reveal", "CT_Concrete", x0 + .05, x1 - .05, -.02, 0.0, .62, .66, .004, 1)

def ell(name, mat, c, rx, ry, h, segs=18, rot=(0, 0, 0), rect=None, uvpt=None, side=None):
    """flattened cylinder (elliptical disc, axis = local Z): `rect` planar-maps an atlas tile on both caps (x -> u, y -> v), `uvpt` = (fx, fy) samples one point of the tile instead (no hole / pattern), every side face samples the tile centre"""
    bm = _cylbm(1.0, h, S(segs, max(8, segs // 2)), None, .3); bmesh.ops.scale(bm, vec=Vector((rx, ry, 1.0)), verts=bm.verts); bm.normal_update()
    uvl = bm.loops.layers.uv.verify(); u0, u1, v0, v1 = rect_uv(rect); cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
    for f in bm.faces:
        for l in f.loops:
            if abs(f.normal.z) > .7:
                if uvpt: l[uvl].uv = (u0 + uvpt[0] * (u1 - u0), v0 + uvpt[1] * (v1 - v0))
                else: l[uvl].uv = (u0 + (l.vert.co.x / rx * .5 + .5) * (u1 - u0), v0 + (l.vert.co.y / ry * .5 + .5) * (v1 - v0))
            else: l[uvl].uv = (cu, cv)
    return emit_bm(bm, name, mat, FRAME[0] @ xf_of(c, rot))
def gb(name, rect, x0, x1, y0, y1, z0, z1, bev=.006, face="front", side=None):
    """goods box: atlas tile on the front (-Y) face; other faces sample the tile centre (or `side`)"""
    return B(name, "CT_NGoods", x0, x1, y0, y1, z0, z1, bev if HI() else 0.0, 1, rect=rect, face=face, side=side or rect)
def lam(name, x0, x1, y0, y1, z0, z1, rect="wood_laminate", bev=.008): return B(name, "CT_NGoods", x0, x1, y0, y1, z0, z1, bev if HI() else 0.0, 1, rect=rect, face="top", side=rect)
def frame_bars_door(x0, x1, z0, z1, y, t=.08):
    B("stile_l", "CT_Dark", x0, x0 + t, y - .02, y + .06, z0, z1, .004, 1); B("stile_r", "CT_Dark", x1 - t, x1, y - .02, y + .06, z0, z1, .004, 1)
    B("rail_t", "CT_Dark", x0, x1, y - .02, y + .06, z1 - .10, z1, .004, 1); B("rail_b", "CT_Dark", x0, x1, y - .02, y + .06, z0, z0 + .16, .004, 1)
def door_front():
    """single hinged glass door in a dark frame for the 1.3 x 2.55 m shell opening; hinge at x = -0.65 (viewed from the street), opens OUTWARD = leaf rotated -90 deg about +Y"""
    hw = .65; H = 2.55
    B("jamb_l", "CT_Dark", -hw - .05, -hw, -.04, .12, 0, H + .05, .004, 1); B("jamb_r", "CT_Dark", hw, hw + .05, -.04, .12, 0, H + .05, .004, 1); B("lintel", "CT_Dark", -hw - .05, hw + .05, -.04, .12, H, H + .05, .004, 1); B("sill", "CT_Concrete", -hw, hw, -.06, .14, 0, .025, 0, 1)
    GRP[0] = "leaf"; GPIV["leaf"] = (-hw, .03, 0)
    frame_bars_door(-hw + .005, hw - .005, .0, H - .005, .02, .1); GCLS[0] = "shop"; pane(-hw + .10, hw - .10, .16, H - .12, .055)
    B("kick", "CT_Concrete", -hw + .1, hw - .1, -.012, .0, .0, .32, 0, 1) if False else None
    B("kick_plate", "CT_Concrete", -hw + .1, hw - .1, -.012, .0, .05, .30, 0, 1)
    signbox("open_sign", "open_sign", -.30, .30, 1.45, 1.67, -.012, .012)
    tube("pull_bar", "CT_Concrete", (hw - .20, -.07, 1.0), (hw - .20, -.07, 1.55), .016, 10); tube("pull_a", "CT_Concrete", (hw - .20, -.07, 1.02), (hw - .20, -.012, 1.02), .01, 6); tube("pull_b", "CT_Concrete", (hw - .20, -.07, 1.53), (hw - .20, -.012, 1.53), .01, 6)
    B("lock_case", "CT_Dark", hw - .17, hw - .03, -.035, 0.0, .85, .97, .006, 1)
    if HI():
        B("closer", "CT_Dark", -.2, .2, -.05, .0, H - .20, H - .08, .006, 1)
        for z in (.30, 1.25, 2.20): cyl("hinge%d" % (z * 10), "CT_Concrete", (-hw - .005, .03, z), .018, .12, 10)
        for sx in (-.32, .32): bolt("kick_bolt%d" % (sx * 100), "CT_Dark", (sx, -.014, .18), "y", .014, .008)
    GRP[0] = ""
    mg("mk_door", 0, 0, 0); mg("mk_hinge", -hw, 0, 0.03); mg("mk_lock", hw - .1, 1.0, -.07); mg("mk_sign_light", 0, 1.56, -.05)
def prop_door_front(): door_front()
DOORF_COL = [colbox(-.70, -.65, -.04, .12, 0, 2.6), colbox(.65, .70, -.04, .12, 0, 2.6), colbox(-.70, .70, -.04, .12, 2.55, 2.6)]
DOORF_LEAF = [colbox(-.64, .64, 0, .05, .03, 2.545)]
def door_steel(W=1.0, H=2.2):
    """hinged steel staff / back door (peephole, kick plate, deadbolt plate, STAFF ONLY decal); leaf is its own node pivoting at the hinge (x = -W/2); +Z of mk_door faces the player on the side the leaf swings to"""
    hw = W / 2
    B("jamb_l", "CT_Dark", -hw - .05, -hw, -.04, .12, 0, H + .05, .004, 1); B("jamb_r", "CT_Dark", hw, hw + .05, -.04, .12, 0, H + .05, .004, 1); B("lintel", "CT_Dark", -hw - .05, hw + .05, -.04, .12, H, H + .05, .004, 1); B("sill", "CT_Concrete", -hw, hw, -.06, .14, 0, .025, 0, 1)
    GRP[0] = "leaf"; GPIV["leaf"] = (-hw, .03, 0)
    B("leaf", "CT_Dark", -hw + .005, hw - .005, .0, .05, .03, H - .005, .006, 1)
    B("kick", "CT_Concrete", -hw + .05, hw - .05, -.012, .0, .08, .35, 0, 1); signbox("decal_staff", "decal_staff", -.32, .32, 1.45, 1.77, -.012, .012)
    B("handle_plate", "CT_Concrete", hw - .12, hw - .06, -.014, .0, .95, 1.15, 0, 1); tube("handle", "CT_Concrete", (hw - .09, -.014, 1.0), (hw - .09, -.07, 1.0), .012, 8); tube("lever", "CT_Concrete", (hw - .09, -.07, 1.0), (hw - .20, -.07, 1.0), .012, 8)
    B("deadbolt_plate", "CT_Concrete", hw - .15, hw - .03, -.016, .0, 1.22, 1.34, 0, 1)
    if HI():
        cyl("peephole", "CT_Concrete", (0, -.018, 1.62), .014, .02, 8, (math.pi / 2, 0, 0))
        for z in (.30, 1.10, 1.90): cyl("hinge%d" % (z * 10), "CT_Concrete", (-hw - .005, .03, z), .018, .12, 10)
        B("closer", "CT_Dark", -.2, .2, -.05, .0, H - .16, H - .04, .006, 1)
    GRP[0] = ""
    mg("mk_door", 0, 0, 0); mg("mk_hinge", -hw, 0, 0.03); mg("mk_lock", hw - .1, 1.0, -.07)
def prop_door_steel(): door_steel()
DOORS_COL = [colbox(-.55, -.5, -.04, .12, 0, 2.25), colbox(.5, .55, -.04, .12, 0, 2.25), colbox(-.55, .55, -.04, .12, 2.2, 2.25)]
DOORS_LEAF = [colbox(-.495, .495, 0, .05, .03, 2.195)]

# ---- roller shutter: <id>_slats is one node pivoting at the TOP (scale Y 1 -> 0 = open, or translate); closed it fills the 3.2 x 3.4 m opening in front of the shell shutter box
def shutter():
    GRP[0] = "slats"; GPIV["slats"] = (0, -.07, 3.47)
    n = 26 if HI() else 1
    if HI():
        for k in range(n): B("slat%d" % k, "CT_Dark", -1.55, 1.55, -.10, -.04, .10 + k * .1285, .10 + k * .1285 + .12, .003, 1)
    else: B("slats_flat", "CT_Dark", -1.55, 1.55, -.10, -.04, .10, 3.44)
    B("bottom_bar", "CT_Dark", -1.58, 1.58, -.13, -.02, .0, .10, .006, 1); B("pull_handle", "CT_Concrete", -.15, .15, -.16, -.13, .03, .07, .003, 1) if HI() else None
    GRP[0] = ""
    mg("mk_shutter", 0, 0, 0.05); mg("mk_lock", 0.0, .06, .05); mg("mk_sign_light", 0, 1.7, .1)
def prop_shutter(): shutter()
SHUT_LEAF = [colbox(-1.58, 1.58, -.13, -.02, 0, 3.44)]


# ------------------------------------------------------------------ atlas-mapped round parts (cylinders / tubes whose UV samples one atlas rect: chrome, rubber, plastic ...)
def _uvpt(bm, key):
    u0, u1, v0, v1 = rect_uv(key); uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops: l[uvl].uv = ((u0 + u1) / 2, (v0 + v1) / 2)
def cylA(name, key, c, r, h, segs=16, rot=(0, 0, 0), r2=None, mat="CT_NGoods"):
    bm = _cylbm(r, h, S(segs, max(6, segs // 2)), r2, .3); _uvpt(bm, key); return emit_bm(bm, name, mat, FRAME[0] @ xf_of(c, rot))
def tubeA(name, key, p0, p1, r, segs=10, mat="CT_NGoods"):
    p0 = Vector(p0); p1 = Vector(p1); d = p1 - p0; q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bm = _cylbm(r, d.length, S(segs, max(5, segs // 2)), None, .3); _uvpt(bm, key); return emit_bm(bm, name, mat, FRAME[0] @ Matrix.Translation((p0 + p1) / 2) @ q.to_matrix().to_4x4())
def cb(name, key, x0, x1, y0, y1, z0, z1, bev=.006):
    """plain box sampling one atlas tile on every face (metal, rubber, wood): no orientation needed"""
    return B(name, "CT_NGoods", x0, x1, y0, y1, z0, z1, bev if HI() else 0.0, 1, rect=key, face="front", side=key)
def sb(name, key, x0, x1, y0, y1, z0, z1, bev=.006):
    """same on the signs atlas (swatch_*)"""
    return B(name, "CT_NSigns", x0, x1, y0, y1, z0, z1, bev if HI() else 0.0, 1, rect=key, face="front", side=key)
def screenbox(name, key, cx, cz, w, h, y, tilt=0.0):
    """emissive screen face (front = -Y) tilted about X by `tilt` rad"""
    return rbox(name, "CT_NSigns", (cx, y, cz), (w, .012, h), 0.0, rot=(tilt, 0, 0), rect=key, face="front")
def edge_ring(name, key, x0, x1, y0, y1, z0, z1, t=.02):
    """thin 4-bar frame (a rim around a top): never a solid box, so it cannot cover the surface it trims"""
    cb(name + "_f", key, x0, x1, y0, y0 + t, z0, z1, .004); cb(name + "_b", key, x0, x1, y1 - t, y1, z0, z1, .004); cb(name + "_l", key, x0, x0 + t, y0 + t, y1 - t, z0, z1, .004); cb(name + "_r", key, x1 - t, x1, y0 + t, y1 - t, z0, z1, .004)


# ------------------------------------------------------------------ bridge B2 helpers.  Piece frame: u = across (glTF +X), v = along the bridge (glTF +Z), h = up (glTF +Y); Blender (x, y, z) = (u, -v, h).
# Deck surface (asphalt) is h = 0 like the city_road_kit; kerb / walk tops +0.15.
HK = 0.15                        # kerb / walk height (road kit)
UB, KB_, WKO = 7.0, 7.25, 9.5    # carriageway half width (4 x 3.5), kerb outer face, walkway outer edge (2.5 m incl. kerb)
TP = 10.0                        # outer face of the truss planes (clear width between the inner faces = 2 x 9.5 = 19.0 m)
HT = 6.3                         # top of the top chord
AW_, AH_ = 2048.0, 1024.0
RL = json.load(open(os.path.join(HERE, "road_layout.json")))
WORLD_UV = {"CT_Asphalt": 8.0, "CT_Concrete": 2.0, "CT_Pavers": 4.0, "CT_Paint": 2.0, "CT_Dark": 2.0}
def pbr_mask(name, tex, rough=0.55):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True; m.blend_method = "CLIP"; m.alpha_threshold = 0.5
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = 0.0
    im = nt.nodes.new("ShaderNodeTexImage"); im.image = _img(tex + "_base", False, "png"); im.interpolation = "Linear"
    nt.links.new(im.outputs["Color"], b.inputs["Base Color"]); nt.links.new(im.outputs["Alpha"], b.inputs["Alpha"]); MATS[name] = m
def make_materials():
    pbr("CT_Asphalt", "ct_asphalt"); pbr("CT_Concrete", "ct_concrete"); pbr("CT_Pavers", "ct_pavers", nstr=0.8); pbr_mask("CT_RoadMark", "ct_roadmark")
    pbr("CT_Paint", "ct_paint", nstr=0.8, factor=(0.62, 0.78, 0.66)); pbr("CT_Dark", "ct_dark"); pbr("CT_NSigns", "ct_nsigns", emit="emit", nstr=0.5); pbr("CT_NGoods", "ct_ngoods", nstr=0.0)
def BV(name, mat, u0, u1, v0, v1, h0, h1, bev=0.0, segs=1, **kw): return B(name, mat, u0, u1, -v1, -v0, h0, h1, bev, segs, **kw)
def CB(u0, u1, v0, v1, h0, h1, rot=None):
    c = colbox(u0, u1, -v1, -v0, h0, h1); return c if rot is None else (c[0], c[1], rot)
def gbv(name, key, u0, u1, v0, v1, h0, h1, bev=0.0, face="front"): return BV(name, "CT_NGoods", u0, u1, v0, v1, h0, h1, bev if HI() else 0.0, 1, rect=key, face=face, side=key)
def sbv(name, key, u0, u1, v0, v1, h0, h1): return BV(name, "CT_NSigns", u0, u1, v0, v1, h0, h1, 0.0, 1, rect=key, face="front", side=key)
def _pp(bm, mat, xf=FRAME):
    bm.transform(FRAME[0]); bm.normal_update()
    if mat in WORLD_UV: uv_tile(bm, WORLD_UV[mat])
    else: uv_tile(bm, 1.0)
    return emit_bm(bm, "pp", mat, None)
def pprism(name, mat, poly, h0, h1):
    """convex plan polygon [(u, v)...] extruded from h0 to h1 (closed solid, world-space UVs); faces recalculated outward"""
    bm = bmesh.new(); n = len(poly)
    bt = [bm.verts.new((u, -v, h0)) for (u, v) in poly]; tp = [bm.verts.new((u, -v, h1)) for (u, v) in poly]
    bm.faces.new(tp); bm.faces.new(bt[::-1])
    for i in range(n): bm.faces.new((bt[i], bt[(i + 1) % n], tp[(i + 1) % n], tp[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return _pp(bm, mat)
def prismx(name, mat, poly, u0, u1):
    """convex polygon in the truss plane [(v, h)...] extruded across from u0 to u1 (gusset plates, knee braces)"""
    bm = bmesh.new(); n = len(poly)
    a = [bm.verts.new((u0, -v, h)) for (v, h) in poly]; b = [bm.verts.new((u1, -v, h)) for (v, h) in poly]
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return _pp(bm, mat)
def prismu(name, mat, poly, v0, v1):
    """convex polygon in the cross-section plane [(u, h)...] extruded along v from v0 to v1 (knee braces, barrier profiles)"""
    bm = bmesh.new(); n = len(poly)
    a = [bm.verts.new((u, -v0, h)) for (u, h) in poly]; b = [bm.verts.new((u, -v1, h)) for (u, h) in poly]
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return _pp(bm, mat)
def mem(name, mat, p0, p1, cu, wu, tin, tile=None, ext=0.0, bev=0.0, off=0.0):
    """straight box member in the truss plane: from p0 to p1 = (v, h), centred at u = cu, across width wu, in-plane thickness tin; `off` shifts it perpendicular in-plane"""
    (va, ha), (vb, hb) = p0, p1; dy, dz = -(vb - va), hb - ha; L = math.hypot(dy, dz) + 2 * ext; th = math.atan2(dz, dy)
    ny, nz = -math.sin(th), math.cos(th); cy, cz = -(va + vb) / 2 + off * ny, (ha + hb) / 2 + off * nz
    return rbox(name, mat, (cu, cy, cz), (wu, L, tin), bev, 1, rot=(th, 0, 0), tile=tile)
def ibeam(name, mat, p0, p1, cu, wu=0.44, tin=0.34, tw=0.045, tf=0.05, ext=0.0):
    """I-section member in the truss plane: web in the plane (thin across), two flanges at the long edges (LOD1: one box)"""
    mem(name + "_web", mat, p0, p1, cu, tw, tin, ext=ext, tile=1.0)
    for s in (-1, 1): mem(name + "_fl", mat, p0, p1, cu, wu, tf, ext=ext, off=s * (tin / 2 - tf / 2), tile=1.0)
def ibeam_u(name, mat, v, h0, h1, u0, u1, wv=0.34, tw=0.04, tf=0.05):
    """cross girder along u at station v: web + top / bottom flanges (LOD1: one box)"""
    BV(name + "_web", mat, u0, u1, v - tw / 2, v + tw / 2, h0 + tf, h1 - tf); BV(name + "_ft", mat, u0, u1, v - wv / 2, v + wv / 2, h1 - tf, h1); BV(name + "_fb", mat, u0, u1, v - wv / 2, v + wv / 2, h0, h0 + tf)
def ibeam_v(name, mat, u, v0, v1, h0, h1, wu=0.22, tw=0.04, tf=0.04):
    """longitudinal girder along v at u: web + flanges"""
    BV(name + "_web", mat, u - tw / 2, u + tw / 2, v0, v1, h0 + tf, h1 - tf); BV(name + "_ft", mat, u - wu / 2, u + wu / 2, v0, v1, h1 - tf, h1); BV(name + "_fb", mat, u - wu / 2, u + wu / 2, v0, v1, h0, h0 + tf)
def rivets(face_u, sgn, nodes, r=0.028, hh=0.02):
    """round rivet heads (axis across) at (v, h) points on a plate whose outer face is at u = face_u, heads pointing sgn (+1 = +u, -1 = -u)"""
    if not HI(): return
    for (v, h) in nodes: cyl("rivet", "CT_Dark", (face_u + sgn * hh / 2, -v, h), r, hh, 6, rot=(0, math.pi / 2, 0))
def mq(rect, uc, wid, v0, v1, w=0.006, u1c=None, name="mark"):
    """road-mark quad along v on the CT_RoadMark atlas strip `rect` (key of road_layout.json). uc = centre at v0, u1c = centre at v1 (slanted lines); the pattern runs along v from the 8 m origin"""
    x0, y0 = RL[rect][0], RL[rect][1]; u1c = uc if u1c is None else u1c
    pts = [(uc - wid / 2, v0, w), (uc + wid / 2, v0, w), (u1c + wid / 2, v1, w), (u1c - wid / 2, v1, w)]
    mk_uv = lambda px, py: (px / AW_, 1.0 - py / AH_)
    def cen(v): return uc + (u1c - uc) * ((v - v0) / (v1 - v0))
    bm = bmesh.new(); uvl = bm.loops.layers.uv.verify(); vs = [bm.verts.new((p[0], -p[1], p[2])) for p in pts]; f = bm.faces.new(vs); f.normal_update()
    if f.normal.z < 0: f.normal_flip()
    for l in f.loops:
        co = l.vert.co; u, v = co.x, -co.y; l[uvl].uv = mk_uv(x0 + v * 256.0, y0 + (u - cen(v) + wid / 2) * 256.0)
    bm.normal_update(); bm.transform(FRAME[0]); bm.normal_update(); return emit_bm(bm, name, "CT_RoadMark", None)
def mrect(rect, u0, u1, v0, v1, w=0.006, name="decal", flipv=False):
    """atlas region stretched to a rectangle (drain grate etc.): rect = key of road_layout.json"""
    x, y, ww, hh = RL[rect]; mk_uv = lambda px, py: (px / AW_, 1.0 - py / AH_)
    bm = bmesh.new(); uvl = bm.loops.layers.uv.verify(); P = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]; vs = [bm.verts.new((u, -v, w)) for (u, v) in P]; f = bm.faces.new(vs); f.normal_update()
    if f.normal.z < 0: f.normal_flip()
    for l in f.loops:
        co = l.vert.co; u, v = co.x, -co.y; l[uvl].uv = mk_uv(x + (v - v0) / (v1 - v0) * ww, y + (u - u0) / (u1 - u0) * hh)
    bm.normal_update(); bm.transform(FRAME[0]); bm.normal_update(); return emit_bm(bm, name, "CT_RoadMark", None)
def vsnap(name, u, v, out):
    """snap empty at (u, 0, v) in glTF coords with +Z pointing `out` (+1 = +Z / along, -1 = -Z)"""
    mg(name, u, 0.0, v, 0.0, 1.0 if out > 0 else -1.0)

def lathe(name, mat, c, prof, segs, tile=2.4, rmod=None, rect=None, rot=(0, 0, 0)):
    """solid of revolution about local Z.  prof = [(r, z), ...] traced bottom -> out -> up the outside -> in at the top (r == 0 on the axis closes the ends).  rmod(i, j) -> radius multiplier (flutes, ribs).
    Explicit quads (outward winding), UVs per loop: cylindrical (u from the ring index, seam duplicated) or one atlas tile centre."""
    bm = bmesh.new(); uvl = bm.loops.layers.uv.verify(); V = {}
    rm = max(r for r, z in prof) or 1.0; circ = TAU * rm
    if rect is not None: u0, u1, v0, v1 = rect_uv(rect); cuv = ((u0 + u1) / 2, (v0 + v1) / 2)
    def vert(j, i):
        i %= segs
        if (j, i) not in V:
            r, z = prof[j]; m = rmod(i, j) if (rmod and r > 0) else 1.0; a = TAU * i / segs
            V[(j, i)] = bm.verts.new((r * m * math.cos(a), r * m * math.sin(a), z))
        return V[(j, i)]
    for j in range(len(prof) - 1):
        (ra, za), (rb, zb) = prof[j], prof[j + 1]
        for i in range(segs):
            q = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
            if ra == 0 and rb == 0: continue
            if ra == 0: q = [q[0], q[2], q[3]]
            elif rb == 0: q = [q[0], q[1], q[2]]
            vs = [vert(jj, ii) for (jj, ii) in q]
            if len(set(vs)) < len(vs): continue
            fa = bm.faces.new(vs)
            for l, (jj, ii) in zip(fa.loops, q): l[uvl].uv = cuv if rect is not None else (ii / segs * circ / tile, prof[jj][1] / tile)
    bm.normal_update(); return emit_bm(bm, name, mat, FRAME[0] @ xf_of(c, rot))


# ------------------------------------------------------------------ deck module (8 m) and the 24 m taper from the 22 m arterial
L8 = 8.0
def kerb_runs(v0, v1, side):
    """1 m kerb stones with 8 mm joints, rounded top (LOD1: one box)"""
    u0, u1 = (KB_ - .25, KB_) if side > 0 else (-KB_, -KB_ + .25)
    if not HI(): BV("kerb", "CT_Concrete", u0, u1, v0, v1, -0.10, HK); return
    n = int(round(v1 - v0))
    for i in range(n): BV("kerb_stone", "CT_Concrete", u0, u1, v0 + i + .004, v0 + i + 1 - .004, -0.10, HK, .02, 1)
def paver_runs(v0, v1, side):
    ua, ub = (KB_, WKO) if side > 0 else (-WKO, -KB_)
    if not HI(): BV("walk", "CT_Pavers", ua, ub, v0, v1, -0.10, HK); return
    n = int(round(v1 - v0))
    for i in range(n): BV("paver", "CT_Pavers", ua, ub, v0 + i + .003, v0 + i + 1 - .003, -0.10, HK, .004, 1)
def deck_markings(v0, v1):
    wl = 0.006
    mq("double_yellow", 0.0, 0.25, v0, v1, wl); mq("solid_white", 6.6, .125, v0, v1, wl); mq("solid_white", -6.6, .125, v0, v1, wl)
    mq("dashed_white", 3.5, .125, v0, v1, wl); mq("dashed_white", -3.5, .125, v0, v1, wl)
def guard_rail(side, v0, v1):
    """W-beam guard rail on the walkway side of the kerb: posts every 2 m, rail with ribs, amber / white reflector studs"""
    xu = side * 7.45; xr = side * 7.395
    if HI():
        n = int(round((v1 - v0) / 2.0))
        for i in range(n + 1):
            v = v0 + 0.1 + i * (v1 - v0 - 0.2) / n; BV("g_post", "CT_Dark", xu - .05, xu + .05, v - .06, v + .06, HK, 0.92, .008, 1)
            BV("g_spacer", "CT_Dark", min(xr, xu - side * .05) - .0, max(xr, xu - side * .05), v - .03, v + .03, .50, .62) if False else None
        gbv("g_rail", "steel_brushed", xr - .02, xr + .02, v0, v1, .52, .83, .012)
        gbv("g_rib_a", "steel_brushed", xr - .035 if side > 0 else xr + .0, xr if side > 0 else xr + .035, v0, v1, .60, .64)
        gbv("g_rib_b", "steel_brushed", xr - .035 if side > 0 else xr + .0, xr if side > 0 else xr + .035, v0, v1, .71, .75)
        for k in range(4): v = v0 + 1.0 + k * 2.0; sbv("g_stud", "swatch_led_amber" if side < 0 else "swatch_led_white", xr - .05 if side > 0 else xr, xr if side > 0 else xr + .05, v - .06, v + .06, .66, .70)
    else:
        n = int(round((v1 - v0) / 4.0))
        for i in range(n + 1):
            v = v0 + 0.1 + i * (v1 - v0 - 0.2) / n; BV("g_post", "CT_Dark", xu - .05, xu + .05, v - .06, v + .06, HK, 0.92)
        BV("g_rail", "CT_Dark", xr - .03, xr + .03, v0, v1, .52, .83)
def ped_rail(side, v0, v1):
    """pedestrian handrail on the inner face of the truss chord: 2 m posts, top rail and two intermediate rails"""
    xu = side * 9.40
    if HI():
        n = int(round((v1 - v0) / 2.0))
        for i in range(n + 1):
            v = v0 + 0.05 + i * (v1 - v0 - 0.1) / n; BV("p_post", "CT_Dark", xu - .03, xu + .03, v - .03, v + .03, HK, 1.25)
        for hh, r in ((1.22, .03), (.92, .015), (.55, .015)): tube("p_rail", "CT_Dark", (xu, -v0, hh), (xu, -v1, hh), r, 8)
    else: BV("p_rail", "CT_Dark", xu - .03, xu + .03, v0, v1, HK, 1.25)
def deck_under(v0, v1, joints=True):
    """concrete slab 0.35 + steel under-structure: floor beams (half beams at the module joints, full at mid), 4 stringer lines, X wind bracing, cable tray, drain pipes"""
    BV("slab", "CT_Concrete", -WKO, WKO, v0, v1, -0.45, -0.10)
    ibeam_u("floor_beam", "CT_Paint", (v0 + v1) / 2, -1.40, -0.45, -WKO, WKO, wv=.36)
    if HI():
        for (a, b) in ((v0, v0 + .18), (v1 - .18, v1)):
            BV("fb_half_web", "CT_Paint", -WKO, WKO, a if a == v0 else b - .02, (a + .02) if a == v0 else b, -1.35, -0.50)
            BV("fb_half_ft", "CT_Paint", -WKO, WKO, a, b, -0.50, -0.45); BV("fb_half_fb", "CT_Paint", -WKO, WKO, a, b, -1.40, -1.35)
    else:
        BV("fb_half", "CT_Paint", -WKO, WKO, v0, v0 + .18, -1.40, -0.45); BV("fb_half", "CT_Paint", -WKO, WKO, v1 - .18, v1, -1.40, -0.45)
    for u in (-5.25, -1.75, 1.75, 5.25): ibeam_v("stringer", "CT_Paint", u, v0 + .18, v1 - .18, -0.95, -0.45, wu=.24)
    if HI():
        mid = (v0 + v1) / 2
        for (va, vb) in ((v0, mid), (mid, v1)):
            for s in (-1, 1):
                ua, ub = (-9.3, 9.3) if s > 0 else (9.3, -9.3); (x0, y0, x1, y1) = (ua, -va, ub, -vb); L = math.hypot(x1 - x0, y1 - y0)
                rbox("wind_brace", "CT_Paint", ((x0 + x1) / 2, (y0 + y1) / 2, -1.30), (L, .09, .09), 0.0, 1, rot=(0, 0, math.atan2(y1 - y0, x1 - x0)), tile=1.0)
        for s in (-1, 1):
            BV("tray", "CT_Dark", s * 8.15 - .28, s * 8.15 + .28, v0 + .2, v1 - .2, -0.62, -0.45, .01, 1)
            tube("pipe", "CT_Dark", (s * 8.9, -(v0 + .2), -0.62), (s * 8.9, -(v1 - .2), -0.62), .07, 10); tube("pipe", "CT_Dark", (s * 8.9, -(v0 + .2), -0.62), (s * 8.9, -(v1 - .2), -0.62), .07, 10) if False else None
            tube("downpipe", "CT_Dark", (s * 6.85, -(v0 + v1) / 2, -0.10), (s * 6.85, -(v0 + v1) / 2, -2.1), .06, 8)
def deck_8m():
    v0, v1 = 0.0, L8
    deck_under(v0, v1)
    BV("asphalt", "CT_Asphalt", -UB, UB, v0, v1, -0.10, 0.0)
    for s in (-1, 1):
        BV("gutter", "CT_Concrete", min(s * 6.7, s * 7.0), max(s * 6.7, s * 7.0), v0, v1, -0.10, 0.003)
        kerb_runs(v0, v1, s); paver_runs(v0, v1, s); guard_rail(s, v0, v1); ped_rail(s, v0, v1)
    deck_markings(v0, v1)
    if HI():
        for s in (-1, 1):
            mrect("grate", min(s * 6.70, s * 7.0), max(s * 6.70, s * 7.0), 3.55, 4.45, 0.009, "drain_grate")
            BV("joint_w", "CT_Dark", min(s * KB_, s * WKO), max(s * KB_, s * WKO), v0, v0 + .06, HK, HK + .004)
        BV("joint", "CT_Dark", -UB, UB, v0, v0 + .10, -0.10, 0.004)
        for k in range(28): BV("finger", "CT_Dark", -UB + .5 * k + .02, -UB + .5 * k + .27, v0 + .10, v0 + .42, -0.02, 0.006, .004, 1)
        for u in (-3.5, 0.0, 3.5):
            for k in range(5): cyl("stud", "CT_Dark", (u, -(.8 + 1.6 * k), 0.012), .045, .024, 6)
        for s in (-1, 1): cyl("scupper", "CT_Dark", (s * 6.85, -4.0, -0.85), .09, 0.8, 10); cyl("scupper_fl", "CT_Dark", (s * 6.85, -4.0, -0.44), .14, 0.03, 10)
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, L8, 1)
    mg("mk_drain_1", -6.85, 0.0, 4.0, 0, 1); mg("mk_drain_2", 6.85, 0.0, 4.0, 0, 1)
    mg("mk_lane_l1", -5.25, 0.0, 4.0, 0, 1); mg("mk_lane_l2", -1.75, 0.0, 4.0, 0, 1); mg("mk_lane_r1", 1.75, 0.0, 4.0, 0, -1); mg("mk_lane_r2", 5.25, 0.0, 4.0, 0, -1)
def deck_8m_lod2():
    BV("slab", "CT_Concrete", -WKO, WKO, 0, L8, -0.45, -0.10); BV("asphalt", "CT_Asphalt", -UB, UB, 0, L8, -0.10, 0.0)
    for s in (-1, 1): BV("walk", "CT_Pavers", min(s * 7.0, s * WKO), max(s * 7.0, s * WKO), 0, L8, -0.10, HK)
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, L8, 1)
DECK_COL = [CB(-UB, UB, 0, L8, -0.45, 0.0), CB(KB_ - .25, WKO, 0, L8, -0.45, HK), CB(-WKO, -(KB_ - .25), 0, L8, -0.45, HK), CB(7.34, 7.51, 0, L8, HK, 0.85), CB(-7.51, -7.34, 0, L8, HK, 0.85), CB(9.37, 9.46, 0, L8, HK, 1.26), CB(-9.46, -9.37, 0, L8, HK, 1.26)]
def deck_8m_police():
    """identical deck module + heat-3 police-block slots (inbound = +v carriageway, u < 0): inner lane closed by a barrier block and two angled cruisers, outer lane open through a spike strip and a boom-gate checkpoint"""
    deck_8m()
    mg("mk_prop_barrier_block_1", -1.75, 0.0, 5.0, 0, -1); mg("mk_prop_barrier_block_2", -1.75, 0.0, 6.2, 0, -1)
    mg("mk_police_car_1", -2.2, 0.0, 3.0, math.sin(math.radians(100)), math.cos(math.radians(100))); mg("mk_police_car_2", -0.9, 0.0, 2.2, math.sin(math.radians(80)), math.cos(math.radians(80)))
    mg("mk_prop_spike_strip_1", -5.25, 0.0, 1.8, 0, -1); mg("mk_prop_checkpoint_gate_1", -7.62, 0.0, 5.0, 0, 1)
    mg("mk_lane_open", -5.25, 0.0, 5.0, 0, 1); mg("mk_checkpoint_stand", -4.0, 0.0, 5.6, 0, -1); mg("mk_officer_1", -3.0, 0.0, 4.2, 0, -1); mg("mk_officer_2", -0.4, 0.0, 4.2, 0, -1)
    mg("mk_roadblock_center", -3.5, 0.0, 4.0, 0, -1)

# ------------------------------------------------------------------ taper: arterial (22 m, road kit art_8m) -> bridge deck (19 m).  v = 0 matches the end of city_road_art_8m (snap_end), v = 24 matches deck_8m (snap_start)
TL = 24.0
def tp_a(v): return 1.3 - 1.3 * v / TL          # inner asphalt edge (gutter 0.3 beside the median kerb at v = 0, centre line at v = 24)
def tp_o(v): return 7.7 - 1.0 * v / TL          # outer asphalt edge (gutter 0.3 beside the kerb)
def tp_k(v): return 8.0 - 1.0 * v / TL          # kerb inner face
def tp_w(v): return 11.0 - 1.5 * v / TL         # walk outer edge
TN = 10.0                                         # median nose station
def taper():
    N = 24 if HI() else 6
    for s in (-1, 1):
        for i in range(N):
            va, vb = i * TL / N, (i + 1) * TL / N
            def P(f, a, b): return [(s * f(a), a), (s * f(b), b)]
            # right/left carriageway asphalt, inner edge tp_a, outer edge tp_o
            pprism("asphalt", "CT_Asphalt", [(s * tp_a(va), va), (s * tp_o(va), va), (s * tp_o(vb), vb), (s * tp_a(vb), vb)] if s > 0 else [(s * tp_o(va), va), (s * tp_a(va), va), (s * tp_a(vb), vb), (s * tp_o(vb), vb)], -0.10, 0.0)
            pprism("gutter", "CT_Concrete", [(s * tp_o(va), va), (s * tp_k(va), va), (s * tp_k(vb), vb), (s * tp_o(vb), vb)] if s > 0 else [(s * tp_k(va), va), (s * tp_o(va), va), (s * tp_o(vb), vb), (s * tp_k(vb), vb)], -0.10, 0.003)
            if HI() or True:
                kk = [(s * tp_k(va), va), (s * (tp_k(va) + .25), va), (s * (tp_k(vb) + .25), vb), (s * tp_k(vb), vb)]
                pprism("kerb", "CT_Concrete", kk if s > 0 else kk[::-1], -0.10, HK)
                ww = [(s * (tp_k(va) + .25), va), (s * tp_w(va), va), (s * tp_w(vb), vb), (s * (tp_k(vb) + .25), vb)]
                pprism("walk", "CT_Pavers", ww if s > 0 else ww[::-1], -0.10, HK)
        # median (v 0 .. TN): kerb stones along the carriageway edge, concrete top
        va, vb = 0.0, TN; e = lambda v: tp_a(v) - 0.3
        gp = [(s * e(va), va), (s * tp_a(va), va), (s * tp_a(vb), vb), (s * e(vb), vb)]
        pprism("gutter_m", "CT_Concrete", gp if s > 0 else gp[::-1], -0.10, 0.003)
        km = [(s * (e(va) - .25), va), (s * e(va), va), (s * e(vb), vb), (s * (e(vb) - .25), vb)]
        pprism("kerb_m", "CT_Concrete", km if s > 0 else km[::-1], -0.10, HK)
    mt = [(-(e(0) - .25), 0.0), ((e(0) - .25), 0.0), ((e(TN) - .25), TN), (-(e(TN) - .25), TN)]
    pprism("median_top", "CT_Concrete", mt, -0.10, HK)
    pprism("median_nose", "CT_Concrete", [(-(e(TN)), TN), (e(TN), TN), (e(TN), TN + .25), (-e(TN), TN + .25)], -0.10, HK)
    pprism("infill", "CT_Asphalt", [(-tp_a(TN), TN), (tp_a(TN), TN), (tp_a(TL), TL), (-tp_a(TL), TL)], -0.10, 0.0) if False else pprism("infill", "CT_Asphalt", [(-tp_a(TN + .25), TN + .25), (tp_a(TN + .25), TN + .25), (0.001, TL), (-0.001, TL)], -0.10, 0.0)
    # structure under the road: slab to the walk edges
    pprism("slab", "CT_Concrete", [(-tp_w(0), 0), (tp_w(0), 0), (tp_w(TL), TL), (-tp_w(TL), TL)] if False else [(-11.0, 0.0), (11.0, 0.0), (9.5, TL), (-9.5, TL)], -0.45, -0.10)
    wl = 0.006
    for s in (-1, 1):
        mq("dashed_white", s * 4.5, .125, 0, TL, wl, u1c=s * 3.5); mq("solid_white", s * 7.6, .125, 0, TL, wl, u1c=s * 6.6)
        mq("solid_white", s * 1.4, .125, 0, TN - .5 if False else 0.0001, wl) if False else None
    mq("double_yellow", 0.0, 0.25, TN + .5, TL, wl, u1c=0.0)
    for s in (-1, 1): mrect("grate", min(s * 7.7 - s * 0.0, s * 8.0), max(s * 7.7, s * 8.0), 2.2, 3.1, 0.009, "drain_grate") if False else None
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, TL, 1)
    mg("mk_arterial_match", 0.0, 0.0, 0.0, 0, -1); mg("mk_deck_match", 0.0, 0.0, TL, 0, 1)
def taper_lod2():
    pprism("asphalt", "CT_Asphalt", [(-8.0, 0.0), (8.0, 0.0), (7.0, TL), (-7.0, TL)], -0.10, 0.0)
    for s in (-1, 1):
        ww = [(s * 8.0, 0.0), (s * 11.0, 0.0), (s * 9.5, TL), (s * 7.0, TL)]; pprism("walk", "CT_Pavers", ww if s > 0 else ww[::-1], -0.10, HK)
    pprism("slab", "CT_Concrete", [(-11.0, 0.0), (11.0, 0.0), (9.5, TL), (-9.5, TL)], -0.45, -0.10)
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, TL, 1)

def rcol(p0, p1, a, b, h0, h1):
    """rotated collision box: long axis along the plan line p0 -> p1 = (u, v); spans perpendicular offsets a..b (left-hand normal of the line in the (u, v) plane) and heights h0..h1"""
    du, dv = p1[0] - p0[0], p1[1] - p0[1]; L = math.hypot(du, dv); nu, nv = -dv / L, du / L; o = (a + b) / 2
    cu, cv = (p0[0] + p1[0]) / 2 + nu * o, (p0[1] + p1[1]) / 2 + nv * o
    return ((cu, -cv, (h0 + h1) / 2), (b - a, L, h1 - h0), (0.0, 0.0, math.atan2(du, dv)))
TAPER_COL = [CB(-7.0, 7.0, 0, TL, -0.45, 0.0), CB(-1.0, 1.0, 0, TN, -0.45, HK),
             rcol((8.0, 0.0), (7.0, TL), 0.0, 1.0, -0.45, 0.0), rcol((-8.0, 0.0), (-7.0, TL), -1.0, 0.0, -0.45, 0.0),
             rcol((8.0, 0.0), (7.0, TL), -3.0, 0.0, -0.45, HK), rcol((-8.0, 0.0), (-7.0, TL), 0.0, 3.0, -0.45, HK)]


# ------------------------------------------------------------------ truss modules (8 m = two 4 m panels, Warren with verticals; top nodes at v = 4, bottom nodes at the module joints).  Through truss: planes at |u| = 9.5 .. 10.0, 6.0 m deep.
HB0, HB1 = -0.45, 0.75         # bottom chord (also the deck edge girder and the 0.6 m barrier beside the walk)
HT0, HT1 = 5.70, HT            # top chord
HS0, HS1 = 5.15, 5.70          # portal / sway cross girder (clear height under it 5.15 m)
def gusset(cu, poly, rv):
    """gusset plate in the truss plane (web plane) with rivet heads on both faces; rv = rivet (v, h) positions"""
    if not HI(): return
    prismx("gusset", "CT_Paint", poly, cu - .032, cu + .032); rivets(cu + .032, 1, rv); rivets(cu - .032, -1, rv)
def truss_side(s, end=False):
    cu = s * 9.75; ui, uo = (s * 9.5, s * 10.0) if s > 0 else (s * 10.0, s * 9.5)
    vs = 3.9 if end else 0.0
    BV("b_chord", "CT_Paint", ui, uo, 0.0, L8, HB0, HB1, .02 if HI() else 0, 1, tile=1.5)
    BV("t_chord", "CT_Paint", ui, uo, (3.8 if end else 0.0), L8, HT0, HT1, .02 if HI() else 0, 1, tile=1.5)
    if HI():
        BV("t_cover", "CT_Paint", ui - s * .03 if s > 0 else ui, uo if s > 0 else uo + .03, (3.8 if end else 0.0), L8, HT1, HT1 + .03)
        for v in (1.0, 3.0, 5.0, 7.0):     # batten plates on the inner face of the bottom chord
            if end and v < 0: continue
            BV("batten", "CT_Paint", min(s * 9.47, s * 9.5), max(s * 9.47, s * 9.5), v - .32, v + .32, -0.30, 0.60)
            rivets(s * 9.47, -s, [(v - .22, -0.18), (v + .22, -0.18), (v - .22, 0.48), (v + .22, 0.48)])
        rivets(s * 10.0, s, [(.5 + 1.0 * k, 0.15) for k in range(8)])
        rivets(s * 10.0, s, [((4.3 if end else 0.5) + 1.0 * k, 6.0) for k in range(4 if end else 8)])
        BV("endcap_0", "CT_Dark", ui, uo, 0.0, .03, HB0 + .1, HB1 - .1) if end else None
    # verticals: full at v = 4, half at the joints (v = 0 and 8 each own half of a 0.36 m post)
    ibeam("vert_4", "CT_Paint", (4.0, HB1), (4.0, HT0), cu, ext=.02)
    ibeam("vert_8", "CT_Paint", (L8 - .09, HB1), (L8 - .09, HT0), cu, tin=.18, ext=.02)
    if not end: ibeam("vert_0", "CT_Paint", (.09, HB1), (.09, HT0), cu, tin=.18, ext=.02)
    # diagonals
    if end: ibeam("endpost", "CT_Paint", (0.0, HB1 - .1), (4.0, HT0 + .1), cu, wu=.5, tin=.46, tw=.06, tf=.06)
    else: ibeam("diag_a", "CT_Paint", (0.0, HB1), (4.0, HT0), cu, ext=.05)
    ibeam("diag_b", "CT_Paint", (4.0, HT0), (L8, HB1), cu, ext=.05)
    # gussets + rivets at the nodes
    gusset(cu, [(3.15, HT0), (4.85, HT0), (4.85, 5.2), (4.35, 4.55), (3.65, 4.55), (3.15, 5.2)], [(3.4, 5.4), (4.6, 5.4), (3.6, 4.85), (4.4, 4.85), (4.0, 4.7), (3.4, 5.05), (4.6, 5.05)])
    gusset(cu, [(L8 - .0, HB1), (L8 - 1.0, HB1), (L8 - 1.0, 1.25), (L8 - .45, 1.9), (L8, 1.9)], [(L8 - .85, .98), (L8 - .85, 1.15), (L8 - .45, 1.7), (L8 - .45, 1.0), (L8 - .2, 1.75)])
    if not end: gusset(cu, [(0.0, HB1), (1.0, HB1), (1.0, 1.25), (.45, 1.9), (0.0, 1.9)], [(.85, .98), (.85, 1.15), (.45, 1.7), (.45, 1.0), (.2, 1.75)])
    if not end: gusset(cu, [(0.0, HT0), (.7, HT0), (.7, 5.2), (.3, 4.8), (0.0, 4.8)], [(.5, 5.5), (.5, 5.05), (.2, 5.0)])
    gusset(cu, [(L8, HT0), (L8 - .7, HT0), (L8 - .7, 5.2), (L8 - .3, 4.8), (L8, 4.8)], [(L8 - .5, 5.5), (L8 - .5, 5.05), (L8 - .2, 5.0)])
    gusset(cu, [(3.35, HB1), (4.65, HB1), (4.65, 1.35), (3.35, 1.35)], [(3.55, .98), (4.45, .98), (3.55, 1.2), (4.45, 1.2)])
def cross_girder(deep, knee, sign=False):
    """sway / portal girder at v = 4 spanning the clear width, with knee gussets at both posts"""
    h0 = HS1 - deep
    ibeam_u("cross", "CT_Paint", 4.0, h0, HS1, -9.5, 9.5, wv=.40)
    for s in (-1, 1):
        poly = [(s * 9.5, HS1), (s * 9.5, HS1 - knee), (s * (9.5 - knee * 1.1), HS1)] if s > 0 else [(s * (9.5 - knee * 1.1), HS1), (s * 9.5, HS1 - knee), (s * 9.5, HS1)]
        if HI() or deep > .5: prismu("knee", "CT_Paint", poly, 4.0 - .02, 4.0 + .02)
    if HI():
        for s in (-1, 1):
            for k in range(3): rivets_u = None
def lamp(u, v, hh, n):
    """LED pendant: bracket + housing + emissive lens (CT_NSigns led_white); marker mk_light_lamp_<n> at the lens"""
    if HI():
        BV("lamp_arm", "CT_Dark", u - .035, u + .035, v - .035, v + .035, hh + .20, HS0, 0.0, 1)
        BV("lamp_body", "CT_Dark", u - .42, u + .42, v - .17, v + .17, hh + .06, hh + .20, .03, 1)
    else: BV("lamp_body", "CT_Dark", u - .42, u + .42, v - .17, v + .17, hh + .06, hh + .20)
    sbv("lamp_lens", "swatch_led_white", u - .36, u + .36, v - .12, v + .12, hh, hh + .06)
    mg("mk_light_lamp_%d" % n, u, hh, v, 0, 1)
def top_bracing():
    """plan X bracing between the top chords (two panels)"""
    for (va, vb) in ((0.0, 4.0), (4.0, L8)):
        for s in (-1, 1):
            ua, ub = (-9.5, 9.5) if s > 0 else (9.5, -9.5); L = math.hypot(ub - ua, -(vb - va))
            rbox("top_brace", "CT_Paint", ((ua + ub) / 2, -(va + vb) / 2, 5.98), (L, .10, .10), 0.0, 1, rot=(0, 0, math.atan2(-(vb - va), ub - ua)), tile=1.0)
def truss_8m():
    for s in (-1, 1): truss_side(s)
    cross_girder(.55, 1.1)
    if HI(): top_bracing()
    for k, (u, hh) in enumerate(((-8.55, 4.35), (-3.5, 4.85), (3.5, 4.85), (8.55, 4.35))): lamp(u, 4.0, hh, k + 1)
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, L8, 1)
    mg("mk_cam_1", 0.0, HS0 - .15, 4.0, 0, 1)
def truss_end_8m():
    """end panel with the inclined end posts and the portal: the portal is at v = 4 (the first top node); the module's v = 0 end is the bridge end (far end: rotate 180 deg about +Y)"""
    for s in (-1, 1): truss_side(s, end=True)
    cross_girder(1.0, 2.0, True)
    if HI():
        top_bracing_end = [(4.0, L8)]
        for (va, vb) in top_bracing_end:
            for s in (-1, 1):
                ua, ub = (-9.5, 9.5) if s > 0 else (9.5, -9.5); L = math.hypot(ub - ua, -(vb - va))
                rbox("top_brace", "CT_Paint", ((ua + ub) / 2, -(va + vb) / 2, 5.98), (L, .10, .10), 0.0, 1, rot=(0, 0, math.atan2(-(vb - va), ub - ua)), tile=1.0)
        BV("portal_plate", "CT_Dark", -3.6, 3.6, 3.93, 4.07, 4.78, 5.30, .02, 1); sbv("portal_light", "swatch_led_cyan", -3.3, 3.3, 3.91, 4.09, 4.62, 4.70)
    for k, u in enumerate((-8.55, 8.55)): lamp(u, 4.0, 4.35, k + 1)
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, L8, 1)
    mg("mk_portal_sign", 0.0, 4.95, 3.9, 0, -1); mg("mk_banner", 0.0, 5.0, 3.9, 0, -1); mg("mk_cam_1", 0.0, 4.55, 3.9, 0, -1)
def truss_lod2(end=False):
    for s in (-1, 1):
        cu = s * 9.75; ui, uo = (s * 9.5, s * 10.0) if s > 0 else (s * 10.0, s * 9.5)
        BV("b_chord", "CT_Paint", ui, uo, 0.0, L8, HB0, HB1); BV("t_chord", "CT_Paint", ui, uo, (3.8 if end else 0.0), L8, HT0, HT1)
        mem("diag_b", "CT_Paint", (4.0, HT0), (L8, HB1), cu, .44, .34)
        if end: mem("endpost", "CT_Paint", (0.0, HB1), (4.0, HT0), cu, .5, .46)
        else: mem("diag_a", "CT_Paint", (0.0, HB1), (4.0, HT0), cu, .44, .34)
        mem("vert", "CT_Paint", (4.0, HB1), (4.0, HT0), cu, .44, .36)
    BV("cross", "CT_Paint", -9.5, 9.5, 3.8, 4.2, HS0, HS1)
    vsnap("snap_start", 0, 0, -1); vsnap("snap_end", 0, L8, 1)
def _td(s, v0, v1, h0, h1, p0, p1): return None
def truss_col():
    out = []
    for s in (-1, 1):
        ua, ub = (9.5, 10.0) if s > 0 else (-10.0, -9.5)
        out += [CB(ua, ub, 0, L8, HB0, HB1), CB(ua, ub, 0, L8, HT0, HT1), CB(ua, ub, 3.8, 4.2, HB1, HT0)]
        for (p0, p1) in (((0.0, HB1), (4.0, HT0)), ((4.0, HT0), (L8, HB1))): out.append(diag_col(s * 9.75, p0, p1, .5, .36))
    out.append(CB(-9.5, 9.5, 3.8, 4.2, HS0, HS1)); return out
def diag_col(cu, p0, p1, wu, tin):
    (va, ha), (vb, hb) = p0, p1; dy, dz = -(vb - va), hb - ha; L = math.hypot(dy, dz); th = math.atan2(dz, dy)
    return ((cu, -(va + vb) / 2, (ha + hb) / 2), (wu, L, tin), (th, 0.0, 0.0))
def truss_end_col():
    out = []
    for s in (-1, 1):
        ua, ub = (9.5, 10.0) if s > 0 else (-10.0, -9.5)
        out += [CB(ua, ub, 0, L8, HB0, HB1), CB(ua, ub, 3.8, L8, HT0, HT1), CB(ua, ub, 3.8, 4.2, HB1, HT0), diag_col(s * 9.75, (0.0, HB1), (4.0, HT0), .5, .46), diag_col(s * 9.75, (4.0, HT0), (L8, HB1), .5, .36)]
    out.append(CB(-9.5, 9.5, 3.8, 4.2, 4.15, HS1)); return out


# ------------------------------------------------------------------ abutment + pier.  Abutment origin: centreline of the bridge-end line at deck level (v = 0); the approach slab side is -v, the river side +v.  Piers: origin on the centreline at a module joint.
ZS = -1.45            # bearing seat level (bottom of the floor beams sits here)
ZB = -9.5             # river bed / footing top (deck-to-bed 9.5 m, scale or re-seat the pieces for other depths)
CW = 10.6             # half width of the stem
def bearing_pads(v):
    for u in (-9.75, -5.25, -1.75, 1.75, 5.25, 9.75): BV("bearing", "CT_Dark", u - .30, u + .30, v - .22, v + .22, ZS - .0, ZS + .05, .008 if HI() else 0, 1)
def abutment():
    HIh = HI()
    BV("footing", "CT_Concrete", -CW - .9, CW + .9, -2.6, 2.4, ZB - 1.0, ZB, .03 if HIh else 0, 1)
    BV("stem", "CT_Concrete", -CW, CW, -1.6, 1.0, ZB, ZS, .03 if HIh else 0, 1)
    BV("backwall", "CT_Concrete", -CW, CW, -1.6, -1.0, ZS, -0.45, .02 if HIh else 0, 1)
    BV("seat_cap", "CT_Concrete", -CW - .15, CW + .15, 0.12, 1.15, ZS - .30, ZS, .03 if HIh else 0, 1)
    bearing_pads(0.55)
    for s in (-1, 1):                                   # wing walls under the approach: top at street level, bottom rising away from the river
        ua, ub = (CW, CW + .7) if s > 0 else (-CW - .7, -CW)
        prismx("wing", "CT_Concrete", [(2.4, ZB), (-9.0, -1.2), (-9.0, 0.0), (2.4, 0.0)], ua, ub)
        BV("wing_coping", "CT_Concrete", min(s * (CW - .05), s * (CW + .78)), max(s * (CW - .05), s * (CW + .78)), -9.0, 2.45, 0.0, 0.14, .02 if HIh else 0, 1)
    if HIh:
        for u in (-9.0, -4.5, 0.0, 4.5, 9.0):           # buttress pilasters on the river face
            BV("pilaster", "CT_Concrete", u - .35, u + .35, 1.0, 1.35, ZB, ZS, .02, 1); BV("pilaster_cap", "CT_Concrete", u - .42, u + .42, 1.0, 1.45, ZS - .35, ZS, .02, 1)
        for k in range(5):                              # horizontal formwork reveals
            hz = ZB + 1.6 + k * 1.45; BV("reveal", "CT_Dark", -CW + .05, CW - .05, 1.0, 1.012, hz, hz + .05)
        for u in (-8.0, -4.0, 4.0, 8.0): BV("weep", "CT_Dark", u - .08, u + .08, 1.0, 1.02, ZB + 2.2, ZB + 2.35)
        BV("approach_joint", "CT_Dark", -UB, UB, -1.01, -0.91, -0.14, -0.10)
    # service catwalk under the deck (river face), grating + hand rail + escape ladder
    BV("catwalk", "CT_Dark", -CW + .1, CW - .1, 1.0, 2.3, -3.05, -2.95, .01 if HIh else 0, 1)
    BV("catwalk_curb", "CT_Dark", -CW + .1, CW - .1, 2.26, 2.3, -2.95, -2.85)
    if HIh:
        for k in range(18): BV("grate_bar", "CT_Dark", -CW + .1, CW - .1, 1.04 + k * .07, 1.07 + k * .07, -2.95, -2.92)
        for u in [-CW + .15 + k * (2 * CW - .3) / 8 for k in range(9)]: BV("rail_post", "CT_Dark", u - .025, u + .025, 2.22, 2.28, -2.95, -1.95)
        tube("rail_top", "CT_Dark", (-CW + .15, -2.25, -1.95), (CW - .15, -2.25, -1.95), .03, 8); tube("rail_mid", "CT_Dark", (-CW + .15, -2.25, -2.45), (CW - .15, -2.25, -2.45), .02, 6)
        for k in range(12): BV("ladder_rung", "CT_Dark", CW - .45, CW - .05, 1.55 - .02, 1.55 + .02, -2.95 + k * .25, -2.95 + k * .25 + .03) if False else None
    ladder_u = CW - .3
    for k in range(12 if HIh else 4):
        z = -2.9 + k * (2.9 / (12 if HIh else 4)); BV("ladder_rung", "CT_Dark", ladder_u - .20, ladder_u + .20, 1.0, 1.05, z, z + .035)
    BV("ladder_rail", "CT_Dark", ladder_u - .22, ladder_u - .18, 1.0, 1.07, -2.9, 0.0); BV("ladder_rail", "CT_Dark", ladder_u + .18, ladder_u + .22, 1.0, 1.07, -2.9, 0.0)
    BV("hatch_frame", "CT_Dark", -1.2, 1.2, 1.0, 1.9, -3.02, -2.95) if False else None
    vsnap("snap_deck", 0, 0, -1)
    mg("mk_bearing_line", 0.0, ZS, 0.55, 0, 1); mg("mk_service_walkway_1", -8.0, -2.95, 1.65, 0, 1); mg("mk_service_walkway_2", 8.0, -2.95, 1.65, 0, 1)
    mg("mk_stash_1", -9.2, -2.95, 1.65, 0, 1); mg("mk_stash_2", 0.0, -2.95, 1.65, 0, 1); mg("mk_ladder_bottom", CW - .3, -2.95, 1.35, 0, 1); mg("mk_ladder_top", CW - .3, 0.0, 1.35, 0, 1)
    mg("mk_escape_route", CW - .3, -2.95, 1.9, 0, 1); mg("mk_river_edge", 0.0, ZB, 3.0, 0, 1); mg("mk_cam_1", 0.0, -1.0, 1.15, 0, 1); mg("mk_light_u1", -5.0, -2.1, 1.7, 0, 1); mg("mk_light_u2", 5.0, -2.1, 1.7, 0, 1)
def abutment_lod2():
    BV("stem", "CT_Concrete", -CW, CW, -1.6, 1.0, ZB, -0.45)
    for s in (-1, 1):
        ua, ub = (CW, CW + .7) if s > 0 else (-CW - .7, -CW); prismx("wing", "CT_Concrete", [(2.4, ZB), (-9.0, -1.2), (-9.0, 0.0), (2.4, 0.0)], ua, ub)
    BV("catwalk", "CT_Dark", -CW + .1, CW - .1, 1.0, 2.3, -3.05, -2.95); vsnap("snap_deck", 0, 0, -1)
ABUT_COL = [CB(-CW, CW, -1.6, 1.0, ZB, -0.45), CB(-CW - .9, CW + .9, -2.6, 2.4, ZB - 1.0, ZB), CB(CW, CW + .7, -9.0, 2.4, -6.0, 0.14), CB(-CW - .7, -CW, -9.0, 2.4, -6.0, 0.14), CB(-CW + .1, CW - .1, 1.0, 2.3, -3.05, -2.85)]
def pier():
    HIh = HI()
    BV("footing", "CT_Concrete", -9.4, 9.4, -2.6, 2.6, ZB - 1.0, ZB, .03 if HIh else 0, 1)
    BV("cap", "CT_Concrete", -CW, CW, -1.5, 1.5, -2.9, ZS, .03 if HIh else 0, 1)
    BV("cap_seat", "CT_Concrete", -CW - .15, CW + .15, -1.2, 1.2, ZS - .25, ZS, .03 if HIh else 0, 1)
    bearing_pads(0.0)
    for u in (-6.5, 0.0, 6.5):
        lathe("column", "CT_Concrete", (u, 0.0, ZB), [(0, 0), (1.55, 0), (1.55, .45), (1.15, .75), (1.0, 1.2), (1.0, 6.2), (1.15, 6.55), (1.45, 6.95), (1.45, 7.05), (0, 7.05)] if HIh else [(0, 0), (1.5, 0), (1.0, 1.2), (1.0, 6.2), (1.45, 7.0), (0, 7.0)], S(32, 12), tile=2.0)
    if HIh:
        for u in (-6.5, 0.0, 6.5):                       # cutwater noses (up- and downstream) between the columns
            pass
        for s in (-1, 1):
            for k in range(3): BV("rib", "CT_Concrete", -CW + .3, CW - .3, s * 1.5 - (0 if s > 0 else .03), s * 1.5 + (0.03 if s > 0 else 0), -2.9 + k * .0, -2.9 + .0 + .0) if False else None
        for k in range(4): BV("reveal", "CT_Dark", -CW + .05, CW - .05, -1.512, -1.5, -2.6 + k * .28, -2.55 + k * .28)
        for u in (-6.5, 0.0, 6.5): BV("col_link", "CT_Dark", u - .5, u + .5, -1.0, 1.0, -2.95, -2.9) if False else None
        # bracing between the columns (steel ties) and a service ledge
        for (ua, ub) in ((-6.5, 0.0), (0.0, 6.5)):
            for s in (-1, 1): mem("tie", "CT_Paint", (ua + 1.0, -6.0), (ub - 1.0, -4.0), s * 1.0, .0, .0) if False else None
        BV("ledge", "CT_Dark", -CW + .5, CW - .5, 1.5, 2.2, -3.6, -3.5, .01, 1)
        tube("ledge_rail", "CT_Dark", (-CW + .5, -2.15, -2.6), (CW - .5, -2.15, -2.6), .03, 8)
    vsnap("snap_deck", 0, 0, -1)
    mg("mk_bearing_line", 0.0, ZS, 0.0, 0, 1); mg("mk_service_walkway_1", 0.0, -3.5, 1.85, 0, 1); mg("mk_stash_1", -6.5, -3.5, 1.85, 0, 1); mg("mk_stash_2", 6.5, -3.5, 1.85, 0, 1); mg("mk_river_edge", 0.0, ZB, 3.0, 0, 1)
def pier_lod2():
    BV("cap", "CT_Concrete", -CW, CW, -1.5, 1.5, -2.9, ZS)
    for u in (-6.5, 0.0, 6.5): BV("column", "CT_Concrete", u - 1.0, u + 1.0, -1.0, 1.0, ZB, -2.9)
    vsnap("snap_deck", 0, 0, -1)
PIER_COL = [CB(-CW, CW, -1.5, 1.5, -2.9, ZS), CB(-7.5, -5.5, -1.0, 1.0, ZB, -2.9), CB(-1.0, 1.0, -1.0, 1.0, ZB, -2.9), CB(5.5, 7.5, -1.0, 1.0, ZB, -2.9), CB(-9.4, 9.4, -2.6, 2.6, ZB - 1.0, ZB)]


# ------------------------------------------------------------------ police-block props (heat 3: 2 cars + spike strip, one lane open with a checkpoint) -- each is a prop with the base centre / road-facing edge at its origin
def prop_barrier_block():
    """K-rail lane blocker, 3.4 m across (u), 0.6 m deep (v), 0.9 m high; hazard panels on both approach faces, amber LED lamps on top; origin: base centre; +Z (glTF) = the face traffic approaches"""
    poly = [(-.30, 0.0), (.30, 0.0), (.30, .20), (.17, .55), (.12, .90), (-.12, .90), (-.17, .55), (-.30, .20)]
    prismx("jersey", "CT_Concrete", poly, -1.70, 1.70)
    if HI():
        for s in (-1, 1):
            gbv("haz", "hazard_stripe", -1.5, 1.5, s * .15 - (.0 if s > 0 else 0.0) + (0.0), s * .15, .0, .0) if False else None
        # hazard panels on the slanted faces: thin plates planar-mapped
        BV("haz_a", "CT_NGoods", -1.55, 1.55, -.183, -.172, .56, .86, 0, 1, rect="hazard_stripe", face="front", side="hazard_stripe") if False else None
        gbv("haz_f", "hazard_stripe", -1.55, 1.55, -.186, -.172, .58, .86, 0.0, "front"); gbv("haz_b", "hazard_stripe", -1.55, 1.55, .172, .186, .58, .86, 0.0, "back")
        for u in (-1.45, 1.45): sbv("lamp", "swatch_led_amber", u - .09, u + .09, -.09, .09, .90, .99)
        for u in (-1.2, 1.2):
            BV("lift_loop", "CT_Dark", u - .06, u + .06, -.03, .03, .86, .93)
        for sg in (-1, 1):
            for u in (-1.45, -.5, .5, 1.45):
                for hh in (.62, .82): cyl("bolt", "CT_Dark", (u, -sg * .192, hh), .022, .016, 6, rot=(math.pi / 2, 0, 0))
            BV("skid", "CT_Dark", -1.74, 1.74, sg * .30 - (.03 if sg > 0 else 0), sg * .30 + (0 if sg > 0 else .03), 0.0, .06, .008, 1)
        for u in (-1.7, 1.7): BV("pin_pocket", "CT_Dark", u - (.04 if u > 0 else 0), u + (0 if u > 0 else .04), -.07, .07, .25, .75, .01, 1)
        for u in (-1.0, 0.0, 1.0): BV("groove", "CT_Dark", u - .01, u + .01, -.125, .125, .895, .90)
    else:
        BV("haz", "CT_NGoods", -1.55, 1.55, -.18, .18, .6, .86)
    mg("mk_stand", 0.0, 0.0, 1.2, 0, 1); mg("mk_cover", 0.0, 0.0, -0.9, 0, -1); mg("mk_light", 0.0, 1.0, 0.0, 0, 1)
BARRIER_COL = [CB(-1.7, 1.7, -.30, .30, 0.0, .90)]
def prop_spike_strip():
    """deployed tyre spike strip across one 3.5 m lane: 3.5 x 0.40 m base with hazard border, two rows of 26 spikes, folded handles; origin on the road surface, centre; the strip lies along u"""
    gbv("base", "steel_brushed", -1.75, 1.75, -.20, .20, 0.0, .03, .006)
    if HI():
        gbv("haz_l", "hazard_stripe", -1.80, -1.75, -.20, .20, 0.0, .03, 0.0, "top") if False else None
        BV("end_l", "CT_NGoods", -1.84, -1.75, -.22, .22, 0.0, .05, .006, 1, rect="hazard_stripe", face="top", side="hazard_stripe"); BV("end_r", "CT_NGoods", 1.75, 1.84, -.22, .22, 0.0, .05, .006, 1, rect="hazard_stripe", face="top", side="hazard_stripe")
        for row in (-.09, .09):
            for k in range(26): cyl("spike", "CT_Dark", (-1.60 + k * .128, -row, .03 + .045), .020, .09, 5, r2=.003)
        for u in (-1.5, 1.5): BV("handle", "CT_Dark", u - .01, u + .01, -.30, -.20, .01, .05)
    else:
        for row in (-.09, .09): BV("spikes", "CT_Dark", -1.6, 1.6, row - .02, row + .02, .03, .10)
    mg("mk_stand", 0.0, 0.0, 1.0, 0, 1); mg("mk_trigger", 0.0, 0.05, 0.0, 0, 1); mg("mk_tyre_zone", 0.0, 0.05, 0.0, 0, 1)
STRIP_COL = [CB(-1.8, 1.8, -.22, .22, 0.0, .10)]
def prop_checkpoint_gate():
    """boom-gate checkpoint: control cabinet (+ blue / red / amber light bar) and a 3.5 m hazard boom (leaf node `arm`, pivot at the cabinet); origin: ground at the cabinet centre; the boom runs along +u when closed"""
    gbv("cab", "steel_brushed", -.28, .28, -.28, .28, 0.0, 1.12, .02)
    gbv("cab_plinth", "concrete_dark", -.34, .34, -.34, .34, 0.0, .12, .01)
    BV("cab_top", "CT_Dark", -.32, .32, -.32, .32, 1.12, 1.18, .015 if HI() else 0, 1)
    sbv("lamp_r", "swatch_led_red", -.24, -.02, -.12, .12, 1.18, 1.30); sbv("lamp_c", "swatch_led_cyan", .02, .24, -.12, .12, 1.18, 1.30)
    if HI():
        sbv("lamp_a", "swatch_led_amber", -.06, .06, -.28, -.2, .86, .94); BV("cab_door", "CT_Dark", -.16, .16, -.292, -.28, .20, .80, .004, 1); BV("cab_vent", "CT_Dark", -.2, .2, .28, .292, .85, 1.05)
        for z in (.05, .12): BV("bollard_stripe", "CT_Dark", -.01, .01, -.33, -.34, z, z + .02) if False else None
    GRP[0] = "arm"; GPIV["arm"] = (.30, 0.0, 1.0)
    n = 8; seg = 3.2 / n
    for k in range(n):
        if k % 2 == 0: BV("boom_w", "CT_NGoods", .30 + k * seg, .30 + (k + 1) * seg, -.045, .045, .96, 1.06, .006 if HI() else 0, 1, rect="paint_white", face="front", side="paint_white")
        else: BV("boom_r", "CT_NSigns", .30 + k * seg, .30 + (k + 1) * seg, -.045, .045, .96, 1.06, .006 if HI() else 0, 1, rect="swatch_red", face="front", side="swatch_red")
    BV("boom_hub", "CT_Dark", .22, .38, -.07, .07, .92, 1.10, .01 if HI() else 0, 1)
    sbv("boom_tip", "swatch_led_amber", 3.40, 3.52, -.05, .05, .97, 1.05)
    GRP[0] = ""
    # support post at the far end (when the boom is closed it rests on it)
    BV("rest", "CT_Dark", 3.52, 3.62, -.06, .06, 0.0, .92, .008 if HI() else 0, 1); BV("rest_cap", "CT_Dark", 3.46, 3.68, -.09, .09, .92, .98, .008 if HI() else 0, 1)
    mg("mk_hinge", .30, 1.0, 0.0, 0, 1); mg("mk_stand", -.2, 0.0, 1.0, 0, 1); mg("mk_lock", 0.0, .8, -.28, 0, -1); mg("mk_light", 0.0, 1.32, 0.0, 0, 1); mg("mk_boom_closed", 3.2, 1.0, 0.0, 0, 1)
GATE_COL = [CB(-.34, .34, -.34, .34, 0.0, 1.30), CB(3.46, 3.68, -.09, .09, 0.0, .98)]
GATE_ARM = [CB(.22, 3.52, -.07, .07, .92, 1.10)]

ASSETS = {
    "city_bridge_b2_deck_8m": (deck_8m, deck_8m_lod2, DECK_COL, "shop"),
    "city_bridge_b2_deck_8m_police": (deck_8m_police, deck_8m_lod2, DECK_COL, "shop"),
    "city_bridge_b2_taper_24m": (taper, taper_lod2, TAPER_COL, "shop"),
    "city_bridge_b2_truss_8m": (truss_8m, truss_lod2, truss_col(), "shop"),
    "city_bridge_b2_truss_end_8m": (truss_end_8m, lambda: truss_lod2(True), truss_end_col(), "shop"),
    "city_bridge_b2_abutment": (abutment, abutment_lod2, ABUT_COL, "shop"),
    "city_bridge_b2_pier": (pier, pier_lod2, PIER_COL, "shop"),
    "city_bridge_b2_barrier_block": (prop_barrier_block, None, BARRIER_COL, "shop"),
    "city_bridge_b2_spike_strip": (prop_spike_strip, None, STRIP_COL, "shop"),
    "city_bridge_b2_checkpoint_gate": (prop_checkpoint_gate, None, GATE_COL, "shop", {"arm": GATE_ARM}),
}


# ------------------------------------------------------------------ assemble / export
def sel(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
def tris(ob): return sum(len(p.vertices) - 2 for p in ob.data.polygons)
def join_parts(ID, suffix):
    outs = []; allp = list(PARTS); PARTS.clear()
    grp = {}
    for o in allp: grp.setdefault(o.get("grp", ""), []).append(o)
    for g, parts in grp.items():
        sel(parts); bpy.ops.object.join(); ob = bpy.context.active_object
        ob.name = ID + ("_" + g if g else "") + suffix; ob.data.name = ob.name
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
        wn = ob.modifiers.new("WN", "WEIGHTED_NORMAL"); wn.keep_sharp = True; wn.mode = "FACE_AREA"; wn.weight = 50
        tr = ob.modifiers.new("Tri", "TRIANGULATE"); tr.keep_custom_normals = True
        for m in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
        if g in GPIV: bpy.context.scene.cursor.location = Vector(GPIV[g]); bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        outs.append(ob)
    return outs
def make_col(ID, boxes, name=None):
    bm = bmesh.new()
    for bx in boxes:
        c, s = bx[0], bx[1]
        g = bmesh.ops.create_cube(bm, size=1.0); bmesh.ops.scale(bm, vec=Vector(s), verts=g["verts"])
        if len(bx) > 2: bmesh.ops.rotate(bm, cent=(0.0, 0.0, 0.0), matrix=Euler(bx[2], "XYZ").to_matrix(), verts=g["verts"])
        bmesh.ops.translate(bm, vec=Vector(c), verts=g["verts"])
    bmesh.ops.triangulate(bm, faces=bm.faces); me = bpy.data.meshes.new(name or ID + "_col"); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name or ID + "_col", me); bpy.context.collection.objects.link(ob); return ob
def make_markers():
    out = []
    for n, (p, rx, rz) in MARK.items():
        e = bpy.data.objects.new(n, None); e.empty_display_type = "ARROWS"; e.empty_display_size = 0.25
        e.location = p; e.rotation_euler = (rx, 0, rz); bpy.context.collection.objects.link(e); out.append(e)
    return out
def export(ID, objs):
    os.makedirs(OUT, exist_ok=True); sel(objs); path = os.path.join(OUT, ID + ".gltf")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", export_texture_dir="textures", use_selection=True, export_yup=True, export_apply=False,
                              export_image_format="AUTO", export_tangents=False, export_animations=False, export_morph=False, export_extras=False, export_materials="EXPORT", export_vertex_color="NONE")
    js = json.load(open(path))
    for n in js["nodes"]:
        if n["name"].endswith("_col"): n.setdefault("extensions", {})["KHR_node_visibility"] = {"visible": False}
        if n["name"] in HIDDEN_NODES: n.setdefault("extensions", {})["KHR_node_visibility"] = {"visible": False}
    for m in js["materials"]:
        if m["name"] == "CT_Glass": m["emissiveFactor"] = [0.0, 0.0, 0.0]; m.pop("extensions", None)     # windows are unlit until the day/night controller raises the emission (city_window_atlas README)
        if m["name"] == "CT_NSigns": m.pop("extensions", None)
        if m["name"] == "CT_RoadMark": m["alphaMode"] = "MASK"; m["alphaCutoff"] = 0.5
    used = js.setdefault("extensionsUsed", [])
    if "KHR_node_visibility" not in used: used.append("KHR_node_visibility")
    json.dump(js, open(path, "w"), indent=1); return path, js
HIDDEN_NODES = set()
def build_lod(ID, fn, lodl, suffix, gcls):
    LODL[0] = lodl; ID_CUR[0] = ID; GCLS[0] = gcls; GN[0] = 0; PN[0] = 0; GRP[0] = ""; noframe(); fn(); noframe(); GRP[0] = ""
    return join_parts(ID, suffix)
def main():
    stats = {}
    for ID, spec in ASSETS.items():
        fn, lod2, col_boxes, gcls = spec[:4]; colg = spec[4] if len(spec) > 4 else {}
        if ONLY and ID not in ONLY: continue
        reset(); random.seed(len(ID) * 31); make_materials()
        lod1 = build_lod(ID, fn, 1, "_LOD1", gcls); MARK.clear()
        lod2o = build_lod(ID, lod2, 2, "_LOD2", gcls) if lod2 else []; MARK.clear()
        LODL[0] = 0; ID_CUR[0] = ID; GCLS[0] = gcls; GN[0] = 0; PN[0] = 0; GRP[0] = ""; noframe(); fn(); noframe(); GRP[0] = ""; brk = {}
        for o in PARTS: k = o.name.split(".")[0].rstrip("0123456789"); brk[k] = brk.get(k, 0) + tris(o)
        lod0 = join_parts(ID, "_LOD0"); col = make_col(ID, col_boxes) if col_boxes else None; mk_ = make_markers(); lcols = []
        for g, boxes in colg.items():      # per-leaf collision: a child of the leaf node (moves with it), named <id>_<leaf>_col
            leaf = [o for o in lod0 if o.name == ID + "_" + g + "_LOD0"][0]; c = make_col(ID, boxes, ID + "_" + g + "_col"); c.parent = leaf; c.matrix_parent_inverse = leaf.matrix_world.inverted(); lcols.append(c)
        if os.environ.get("SAVE_BLEND"): work = os.path.join(HERE, "work"); os.makedirs(work, exist_ok=True); bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, ID + ".blend"))
        path, js = export(ID, lod0 + lod1 + ([col] if col else []) + lcols + lod2o + mk_)
        T_ = lambda L_: sum(tris(o) for o in L_)
        stats[ID] = {"lod0": T_(lod0), "lod1": T_(lod1), "lod2": T_(lod2o), "col": (tris(col) if col else 0) + sum(tris(c) for c in lcols), "materials": [m["name"] for m in js["materials"]], "breakdown": sorted(brk.items(), key=lambda kv: -kv[1])[:8]}
        print("ASSET", ID, json.dumps(stats[ID]))
    old = {}; sp = os.path.join(OUT, "_build_stats.json")
    if os.path.exists(sp): old = json.load(open(sp))
    old.update(stats); json.dump(old, open(sp, "w"), indent=1)
main()
