# Item 12 low #18: Blender 4.2 bevel pass over the raid supply stand (both palettes) plus a lashed
# tarp roll on the lower shelf. Pivot, outer bounds and the original material slots are kept.
# (#20/#21 build pieces are code-native boxes, handled at runtime by raid/scripts/item12/item12_low.gd.)
# blender -b --python build_item12_low.py -- <repo>
import bpy, bmesh, sys, os, math, random, json
from mathutils import Vector
repo = sys.argv[sys.argv.index("--") + 1]
out = os.path.join(repo, "assets/item12_low")
os.makedirs(out, exist_ok=True)
report = {}

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def tris(o):
    o.data.calc_loop_triangles(); return len(o.data.loop_triangles)

def bevel(o, width, segs=2, angle=40):
    # the source GLBs are flat-shaded with split vertices; weld first so edges are shared
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0002)
    bm.to_mesh(o.data); bm.free()
    m = o.modifiers.new("bevel", "BEVEL")
    m.width = width; m.segments = segs; m.limit_method = "ANGLE"; m.angle_limit = math.radians(angle)
    m.harden_normals = True; m.use_clamp_overlap = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)

def export(name):
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
        export_materials="EXPORT", export_image_format="NONE", export_texcoords=True, export_normals=True)
    return path

def dims(o):
    return [round(x, 4) for x in o.dimensions]

for pal in ("woodland", "saltflat"):
    reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(repo, "raid/assets/field_supplies", "supply_stand_%s.glb" % pal))
    o = [o for o in bpy.data.objects if o.type == "MESH"][0]
    before = tris(o); d0 = dims(o)
    # lower shelf: the lowest large upward-facing face above 10 cm (object space, Blender Z up)
    mw = o.matrix_world
    shelves = sorted({round((mw @ f.center).z, 3) for f in o.data.polygons if f.normal.z > 0.9 and f.area > 0.05})
    low = [z for z in shelves if z > 0.1]
    shelf_z = low[0] if low else 0.2
    bevel(o, 0.004, 2, 35)
    # tarp bundle: rolled, lashed canvas on the lower shelf (subdivided, displaced, smooth)
    random.seed(18 if pal == "woodland" else 19)
    bb = [mw @ Vector(c) for c in o.bound_box]
    cx = (min(v.x for v in bb) + max(v.x for v in bb)) * 0.5; cy = (min(v.y for v in bb) + max(v.y for v in bb)) * 0.5
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.085, depth=0.62, location=(cx - 0.22, cy + 0.04, shelf_z + 0.085), rotation=(0, math.pi / 2, 0))
    roll = bpy.context.active_object; roll.name = "Tarp_Roll"
    bm = bmesh.new(); bm.from_mesh(roll.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=3, use_grid_fill=True)
    for v in bm.verts:
        r = Vector((0, v.co.y, v.co.z))
        squash = 0.82 if v.co.z < 0 else 1.0   # sits flat on the shelf
        v.co.z *= squash
        v.co += r.normalized() * random.uniform(-0.006, 0.006) if r.length > 1e-4 else Vector()
    bm.to_mesh(roll.data); bm.free()
    for p in roll.data.polygons: p.use_smooth = True
    mat = bpy.data.materials.new("Stand_Tarp_" + pal.capitalize())
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.20, 0.23, 0.13, 1) if pal == "woodland" else (0.45, 0.38, 0.26, 1)
    bsdf.inputs["Roughness"].default_value = 0.9
    roll.data.materials.append(mat)
    # two lashing straps
    for dx in (-0.17, 0.17):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.088, minor_radius=0.006, major_segments=20, minor_segments=6,
            location=(cx - 0.22 + dx, cy + 0.04, shelf_z + 0.085), rotation=(0, math.pi / 2, 0))
        s = bpy.context.active_object; s.name = "Tarp_Strap"
        s.data.materials.append(o.material_slots[0].material)
    # join the roll + straps into the stand mesh (one node, as the original)
    for x in bpy.data.objects: x.select_set(x.type == "MESH")
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    report["supply_stand_" + pal] = {"tris_before": before, "tris_after": tris(o), "dims_before": d0, "dims_after": dims(o), "shelf_z": shelf_z, "shelves": shelves,
        "slots": [s.material.name if s.material else "" for s in o.material_slots]}
    export("supply_stand_" + pal)

with open(os.path.join(out, "BUILD-REPORT.json"), "w") as f:
    json.dump(report, f, indent=1)
print("ITEM12_LOW_BUILD", json.dumps(report))
