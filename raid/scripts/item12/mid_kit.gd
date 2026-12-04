extends RefCounted
## Item 12 mid-poly kit: procedural bevelled / lathed meshes and triplanar PBR materials built from
## textures already in the repo (no new binary assets). Meshes and materials are cached so repeated
## sizes and colours share one resource.
static var _meshes := {}
static var _mats := {}

## PBR sets already on main: [albedo (unused, colour stays art-directed), normal, ORM, uv scale per metre]
const SETS := {
	"wood": ["res://assets/tailor_dyes_stall/textures/tds_wood_normal.jpg", "res://assets/tailor_dyes_stall/textures/tds_wood_orm.jpg", 1.4],
	"timber": ["res://assets/screens_planters/textures/sp_timber_normal.jpg", "res://assets/screens_planters/textures/sp_timber_orm.jpg", 1.0],
	"metal": ["res://assets/tailor_dyes_stall/textures/tds_metal_normal.jpg", "res://assets/tailor_dyes_stall/textures/tds_metal_orm.jpg", 2.0],
	"cloth": ["res://assets/tailor_dyes_stall/textures/tds_cloth_normal.jpg", "res://assets/tailor_dyes_stall/textures/tds_cloth_orm.jpg", 2.5],
	"plaster": ["res://assets/tailor_dyes_stall/textures/tds_plaster_normal.jpg", "res://assets/tailor_dyes_stall/textures/tds_plaster_orm.jpg", 0.8],
	"stone": ["res://assets/tailor_dyes_stall/textures/tds_stone_normal.jpg", "res://assets/tailor_dyes_stall/textures/tds_stone_orm.jpg", 0.9],
	"wicker": ["res://assets/screens_planters/textures/sp_wicker_normal.jpg", "res://assets/screens_planters/textures/sp_wicker_orm.jpg", 3.0],
	"leaf": ["res://assets/screens_planters/textures/sp_leaf_normal.jpg", "res://assets/screens_planters/textures/sp_leaf_orm.jpg", 4.0],
	"ceramic": ["res://assets/tailor_dyes_stall/textures/tds_plaster_normal.jpg", "", 3.0],
}

static func clear_cache() -> void:
	_meshes.clear(); _mats.clear()

## Triplanar PBR material: keeps the art-directed albedo, adds normal + ORM roughness/AO response.
static func pbr(kind: String, albedo: Color, metallic := -1.0, emission := Color(0, 0, 0, 0)) -> StandardMaterial3D:
	var key := "%s|%s|%.2f|%s" % [kind, albedo.to_html(), metallic, emission.to_html()]
	if _mats.has(key): return _mats[key]
	var set: Array = SETS.get(kind, SETS.wood)
	var m := StandardMaterial3D.new()
	m.resource_name = "I12_" + kind
	m.albedo_color = albedo
	if albedo.a < 0.999: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = metallic if metallic >= 0.0 else (0.85 if kind == "metal" else 0.0)
	m.roughness = 1.0
	if kind == "ceramic":
		m.roughness = 0.32; m.metallic_specular = 0.6; m.clearcoat_enabled = true; m.clearcoat = 0.35
	if set[0] != "" and ResourceLoader.exists(set[0]):
		m.normal_enabled = true; m.normal_texture = load(set[0]); m.normal_scale = 0.25 if kind == "ceramic" else 0.9
	if set[1] != "" and ResourceLoader.exists(set[1]):
		var orm: Texture2D = load(set[1])
		m.roughness_texture = orm; m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.ao_enabled = true; m.ao_texture = orm; m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED; m.ao_light_affect = 0.6
		if kind == "metal":
			m.metallic_texture = orm; m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_triplanar_sharpness = 4.0
	var s: float = set[2]; m.uv1_scale = Vector3(s, s, s)
	if emission.a > 0.0:
		m.emission_enabled = true; m.emission = Color(emission.r, emission.g, emission.b); m.emission_energy_multiplier = emission.a
	_mats[key] = m
	return m

## Box of `size` with chamfered-rounded edges (radius r per axis, `seg` steps), smooth bevel normals.
## Built as a superellipsoid-style mapped cube: every face grid vertex is pushed to the rounded shell.
static func bevel_box(size: Vector3, r: Vector3, seg := 2, color := Color(0, 0, 0, 0)) -> ArrayMesh:
	var key := "bb|%s|%s|%d|%s" % [size, r, seg, color.to_html()]
	if _meshes.has(key): return _meshes[key]
	var h := size * 0.5
	var rr := Vector3(minf(r.x, h.x * 0.49), minf(r.y, h.y * 0.49), minf(r.z, h.z * 0.49))
	var inner := h - rr
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
		[Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]
	for f in faces:
		var n: Vector3 = f[0]; var u: Vector3 = f[1]; var v: Vector3 = f[2]
		var us := _ticks(absf((u * inner).dot(u)), absf((u * rr).dot(u)), seg)
		var vs := _ticks(absf((v * inner).dot(v)), absf((v * rr).dot(v)), seg)
		var grid := []
		for j in vs.size():
			var row := []
			for i in us.size():
				# point on the face plane of the inner box extended by r, then rounded
				var q: Vector3 = n * (n * h).abs().dot(Vector3.ONE) + u * us[i] + v * vs[j]
				row.append(_round(q, inner, rr))
			grid.append(row)
		for j in vs.size() - 1:
			for i in us.size() - 1:
				var a: Array = grid[j][i]; var b: Array = grid[j][i + 1]; var c: Array = grid[j + 1][i + 1]; var d: Array = grid[j + 1][i]
				for tri in [[a, c, b], [a, d, c]]:
					for p in tri:
						if color.a > 0.0: st.set_color(color)
						st.set_normal(p[1]); st.set_uv(Vector2(p[0].dot(u), p[0].dot(v))); st.add_vertex(p[0])
	st.index()
	var mesh := st.commit()
	_fix_winding(mesh)
	_meshes[key] = mesh
	return mesh

static func _ticks(inner: float, r: float, seg: int) -> PackedFloat32Array:
	var t := PackedFloat32Array()
	for k in seg + 1: t.append(-(inner + r) + r * float(k) / seg)
	if inner > 0.0005:
		for k in seg + 1: t.append(inner + r * float(k) / seg)
	return t

## Push a point on the expanded box surface onto the rounded shell; returns [position, normal].
static func _round(q: Vector3, inner: Vector3, r: Vector3) -> Array:
	var c := Vector3(clampf(q.x, -inner.x, inner.x), clampf(q.y, -inner.y, inner.y), clampf(q.z, -inner.z, inner.z))
	var d := q - c
	# ellipsoidal corner: normalise in radius space
	var e := Vector3(d.x / maxf(r.x, 1e-5), d.y / maxf(r.y, 1e-5), d.z / maxf(r.z, 1e-5))
	if e.length() < 1e-6: return [q, Vector3.UP]
	e = e.normalized()
	var p := c + Vector3(e.x * r.x, e.y * r.y, e.z * r.z)
	var nrm := Vector3(e.x / maxf(r.x, 1e-5), e.y / maxf(r.y, 1e-5), e.z / maxf(r.z, 1e-5)).normalized()
	return [p, nrm]

## Make every triangle face along its vertex normals (cheap guard for the face-basis handedness).
static func _fix_winding(mesh: ArrayMesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vtx: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var flipped := false
	for t in range(0, idx.size(), 3):
		var a := vtx[idx[t]]; var b := vtx[idx[t + 1]]; var c := vtx[idx[t + 2]]
		var fn := (c - a).cross(b - a)  # Godot front face = clockwise
		if fn.dot(nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]) < 0.0:
			var tmp := idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = tmp; flipped = true
	if flipped:
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.clear_surfaces(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

## Lathe: profile = [[radius, y], ...] bottom to top, revolved with `sides` steps. Smooth normals.
static func lathe(profile: Array, sides := 24, key := "") -> ArrayMesh:
	var k := "lathe|%s|%d|%s" % [key if key != "" else str(profile), sides, ""]
	if _meshes.has(k): return _meshes[k]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	for i in n - 1:
		var p0: Array = profile[i]; var p1: Array = profile[i + 1]
		for s in sides:
			var a0 := TAU * s / sides; var a1 := TAU * (s + 1) / sides
			var v := [Vector3(cos(a0) * p0[0], p0[1], sin(a0) * p0[0]), Vector3(cos(a1) * p0[0], p0[1], sin(a1) * p0[0]),
				Vector3(cos(a1) * p1[0], p1[1], sin(a1) * p1[0]), Vector3(cos(a0) * p1[0], p1[1], sin(a0) * p1[0])]
			var uv := [Vector2(float(s) / sides, float(i) / n), Vector2(float(s + 1) / sides, float(i) / n), Vector2(float(s + 1) / sides, float(i + 1) / n), Vector2(float(s) / sides, float(i + 1) / n)]
			for tri in [[0, 2, 1], [0, 3, 2]]:
				for t in tri:
					st.set_uv(uv[t]); st.add_vertex(v[t])
	st.index(); st.generate_normals()
	var mesh := st.commit()
	_fix_winding_outward(mesh)
	_meshes[k] = mesh
	return mesh

## Lathe winding: faces point away from the axis (or up/down on flat caps).
static func _fix_winding_outward(mesh: ArrayMesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vtx: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in nrm.size():
		var radial := Vector3(vtx[i].x, 0, vtx[i].z)
		if nrm[i].dot(radial) < -0.01: nrm[i] = -nrm[i]
	for t in range(0, idx.size(), 3):
		var a := vtx[idx[t]]; var b := vtx[idx[t + 1]]; var c := vtx[idx[t + 2]]
		var fn := (c - a).cross(b - a)
		if fn.dot(nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]) < 0.0:
			var tmp := idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = tmp
	arrays[Mesh.ARRAY_INDEX] = idx; arrays[Mesh.ARRAY_NORMAL] = nrm
	mesh.clear_surfaces(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

## Cylinder with rounded cap edges (radius tr at top, br at bottom), centred like CylinderMesh.
static func bevel_cylinder(br: float, tr: float, height: float, sides := 24) -> ArrayMesh:
	var e := minf(minf(br, tr) * 0.18, height * 0.2)
	var h := height * 0.5
	var prof := [[0.0, -h], [br - e, -h], [br - e * 0.3, -h + e * 0.3], [br, -h + e], [tr, h - e], [tr - e * 0.3, h - e * 0.3], [tr - e, h], [0.0, h]]
	return lathe(prof, sides, "bcyl|%.4f|%.4f|%.4f" % [br, tr, height])

## Smooth UV sphere (radius 0.5, height 1, like a default SphereMesh) at higher density.
static func smooth_sphere(radius := 0.5, height := 1.0, rings := 12) -> ArrayMesh:
	var prof := []
	for i in rings + 1:
		var a := -PI * 0.5 + PI * float(i) / rings
		prof.append([cos(a) * radius, sin(a) * height * 0.5])
	prof[0][0] = 0.0; prof[rings][0] = 0.0
	return lathe(prof, rings * 2, "sph|%.4f|%.4f|%d" % [radius, height, rings])

static func tris(mesh: Mesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t
