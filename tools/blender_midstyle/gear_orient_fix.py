# Winding repair for E.orient (build_gear_e0.py).
#
# E.orient builds its placement basis as (x = up x f, f, u = f x x), a MIRRORED frame (determinant -1).
# transform_apply with a mirroring matrix leaves every face of the part wound inside-out (negative signed
# volume): Cycles / Blender Material Preview don't show it, but Godot's back-face culling does (see-through
# parts, inverted shading).
#
# install(E) replaces E.orient with a version that places the part EXACTLY where the original did (same
# vertex positions, UVs, materials, tri count) and then reverses the face winding whenever the placement
# matrix is mirrored, so the part is wound outward again. Everything that calls E.orient (E.place_on,
# O.cyl_on, ladder buckles, rivets, ...) picks it up, because they look the name up on the module at call time.
import bpy, bmesh
from mathutils import Vector, Matrix

def install(E):
    sel = E.sel
    def orient(obj, point, normal, up=Vector((0, 0, 1))):
        f = -normal.normalized(); x = up.cross(f).normalized()
        if x.length < 1e-4: x = Vector((1, 0, 0))
        u = f.cross(x).normalized()
        basis = Matrix((x, f, u)).transposed()
        obj.matrix_world = Matrix.Translation(point) @ basis.to_4x4()
        sel(obj); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if basis.determinant() < 0:                       # mirrored placement -> faces came out inside-out
            bm = bmesh.new(); bm.from_mesh(obj.data)
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
            bm.to_mesh(obj.data); bm.free(); obj.data.update()
    orient.__doc__ = "E.orient with the winding repaired (same placement as the original)."
    E.orient = orient
    return orient
