extends RefCounted
## TASKS item 12, low #18-#22 (render-only, no pinned edits):
##  build    (#20/#21) code-native build pieces (stairs, railings, furniture boxes from stair_geometry /
##           railing / furniture scripts, shaded by build_piece_materials) get bevelled boxes that keep
##           the timber-grain vertex colour and the game's own build shader. Placed pieces are
##           upgraded as they are added to the settlement's `pieces` node. Collision is untouched.
##           kit foundation.glb already has bevelled tiles and kit walls already have board seams and
##           bronze edges on main, so they are not rebuilt.
##  lanterns (#22) Town Hall lantern mounts: lathed rosette, collar and round rod, bronze PBR.
##  flowers  (#19) ground_flowers_{purple,yellow} batches get a near version (stems, leaves, cupped
##           petals, ~300 tris) inside 12 m; the original stick-and-disc mesh stays as the far LOD.
##  stand    (#18) raid supply stands: Blender bevel + tarp roll (assets/item12_low, picked in
##           field_supplies.gd while `stand_enabled`; the ship settlement turns that on).
## ITEM12_LOW=off skips all; ITEM12_LOW_<ITEM>=off skips one. Idempotent.
const Kit = preload("res://raid/scripts/item12/mid_kit.gd")
const Medium = preload("res://raid/scripts/item12/item12_medium.gd")
const ITEMS := ["build", "lanterns", "flowers"]
const FLOWER_NEAR := 12.0
const FLOWER_MARGIN := 1.5
const STANDS := ["res://assets/item12_low/supply_stand_woodland.glb", "res://assets/item12_low/supply_stand_saltflat.glb"]
static var stand_enabled := false

static func enabled(item := "") -> bool:
	if OS.get_environment("ITEM12_LOW") == "off":
		return false
	return item == "" or OS.get_environment("ITEM12_LOW_" + item.to_upper()) != "off"

## Supply stand remodel (#18) or the original when off / missing.
static func stand(original: PackedScene, saltflat: bool) -> PackedScene:
	if not stand_enabled or not enabled("stand"):
		return original
	var p: String = STANDS[int(saltflat)]
	if not ResourceLoader.exists(p):
		return original
	var packed := load(p) as PackedScene
	return packed if packed != null else original

static func install(world: Node3D) -> void:
	if not enabled() or not is_instance_valid(world) or not world.is_inside_tree():
		return
	if world.has_meta("item12_low") or world.has_meta("item12_low_pending"):
		return
	world.set_meta("item12_low_pending", true)
	var tree := world.get_tree()
	var state := {"cb": Callable(), "t0": Time.get_ticks_msec(), "frames": 0}
	state.cb = func() -> void:
		if not is_instance_valid(world):
			tree.process_frame.disconnect(state.cb)
			return
		var ready: bool = world.has_meta("item12_medium") or world.has_meta("staff_npcs") or OS.get_environment("STAFF_NPCS") == "off"
		state.frames = state.frames + 1 if ready else 0
		if state.frames >= 3 or Time.get_ticks_msec() - state.t0 > Medium.TIMEOUT_MS:
			tree.process_frame.disconnect(state.cb)
			var r := apply(world)
			world.remove_meta("item12_low_pending")
			world.set_meta("item12_low", r)
	tree.process_frame.connect(state.cb)

static func apply(world: Node3D) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var res := {"ok": true, "items": {}}
	if enabled("build"):
		res.items.build = watch_pieces(world)
	if enabled("lanterns"):
		res.items.lanterns = lanterns(world)
	if enabled("flowers"):
		res.items.flowers = flowers(world)
	res["apply_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return res

# ------------------------------------------------------------------ build pieces (#20/#21)
static func watch_pieces(world: Node3D) -> Dictionary:
	var pieces = world.get("pieces")
	if not (pieces is Node):
		return {"ok": false, "reason": "no pieces node"}
	var acc := {"ok": true, "pieces": 0, "boxes": 0, "tris_before": 0, "tris_after": 0}
	for c in pieces.get_children():
		upgrade_piece(c, acc)
	if not pieces.child_entered_tree.is_connected(_on_piece):
		pieces.child_entered_tree.connect(_on_piece)
	return acc

static func _on_piece(node: Node) -> void:
	# children are added after the holder in some builders; finish on the next frame
	if node.is_inside_tree():
		node.get_tree().process_frame.connect(func() -> void:
			if is_instance_valid(node): upgrade_piece(node, {"pieces": 0, "boxes": 0, "tris_before": 0, "tris_after": 0}), CONNECT_ONE_SHOT)

static func is_build_box(mi: MeshInstance3D) -> bool:
	var m := mi.material_override
	if m == null or not String(m.resource_name).begins_with("BuildPiece_"):
		return false
	if mi.mesh is BoxMesh:
		return true
	if not (mi.mesh is ArrayMesh) or mi.mesh.get_surface_count() != 1:
		return false
	return mi.mesh.surface_get_array_len(0) == 24 and mi.mesh.surface_get_array_index_len(0) == 36

static func upgrade_piece(holder: Node, acc: Dictionary) -> void:
	if not (holder is Node3D):
		return
	var n := 0
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.has_meta("item12_mid") or mi.mesh == null or not is_build_box(mi):
			continue
		var size: Vector3 = (mi.mesh as BoxMesh).size if mi.mesh is BoxMesh else mi.mesh.get_aabb().size
		var col := Color(0, 0, 0, 0)
		if mi.mesh is ArrayMesh:
			var colors = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if colors != null and colors.size() > 0: col = colors[0]
		var sc := Medium.world_scale(mi)
		var mn := minf(size.x * sc.x, minf(size.y * sc.y, size.z * sc.z))
		var rw := clampf(mn * 0.12, 0.003, 0.02)
		acc.tris_before += Kit.tris(mi.mesh)
		mi.set_meta("item12_source_mesh", mi.mesh)
		mi.mesh = Kit.bevel_box(size, Vector3(rw / sc.x, rw / sc.y, rw / sc.z), 2 if mn >= 0.06 else 1, col)
		acc.tris_after += Kit.tris(mi.mesh)
		mi.set_meta("item12_mid", "build")
		n += 1
	if n > 0:
		acc.pieces += 1; acc.boxes += n

# ------------------------------------------------------------------ lantern mounts (#22)
## hall_lantern_mounts.gd builds, per fixture, a tall rod, a flat roof rosette and a cap collar as
## boxes (most share a name, so classify by proportion). Same extents, bronze PBR, colour kept.
static func lanterns(world: Node3D) -> Dictionary:
	var mounts := world.get_node_or_null("TownHallLanternMounts") as Node3D
	if mounts == null:
		return {"ok": false, "reason": "TownHallLanternMounts missing"}
	var acc := {"ok": true, "rods": 0, "rosettes": 0, "collars": 0, "tris_before": 0, "tris_after": 0}
	for node in mounts.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.has_meta("item12_mid") or not (mi.mesh is BoxMesh):
			continue
		var b := (mi.mesh as BoxMesh).size
		var r := minf(b.x, b.z) * 0.5; var h := b.y * 0.5
		var mesh: Mesh
		if b.y > b.x * 5.0:
			mesh = Kit.bevel_cylinder(r * 0.8, r * 0.8, b.y, 16); acc.rods += 1
		elif b.y < b.x * 0.5:
			# ceiling rosette: stepped dome with a bead, flat face to the roof
			mesh = Kit.lathe([[0.0, -h], [r * 0.25, -h], [r * 0.32, -h + b.y * 0.35], [r * 0.6, -h + b.y * 0.55], [r * 0.85, -h + b.y * 0.62],
				[r * 0.95, -h + b.y * 0.72], [r, -h + b.y * 0.85], [r, h], [0.0, h]], 28, "rosette|%s" % b); acc.rosettes += 1
		else:
			# collar: banded ring with a chamfered lip
			mesh = Kit.lathe([[0.0, -h], [r * 0.85, -h], [r, -h + b.y * 0.2], [r, -h + b.y * 0.4], [r * 0.82, -h + b.y * 0.5], [r * 0.82, h - b.y * 0.3],
				[r * 0.95, h - b.y * 0.15], [r * 0.7, h], [0.0, h]], 24, "collar|%s" % b); acc.collars += 1
		acc.tris_before += Kit.tris(mi.mesh)
		var mat := Medium.pbr_from(mi.material_override, "metal")
		mi.set_meta("item12_source_mesh", mi.mesh)
		mi.mesh = mesh
		if mat != null:
			mi.set_meta("item12_source_material", mi.material_override)
			mi.material_override = mat
		acc.tris_after += Kit.tris(mesh)
		mi.set_meta("item12_mid", "metal")
	return acc

# ------------------------------------------------------------------ flowers (#19)
const FLOWER_COLORS := {"purple": [Color("7b5aa6"), Color("e8d36a")], "yellow": [Color("e9c23d"), Color("b86a1e")]}

static func flowers(world: Node3D) -> Dictionary:
	var acc := {"ok": true, "batches": 0, "instances": 0, "near_tris": {}}
	for mmi in world.find_children("*", "MultiMeshInstance3D", true, false):
		var nm := String(mmi.name)
		var kind := "purple" if nm.contains("ground_flowers_purple") else ("yellow" if nm.contains("ground_flowers_yellow") else "")
		if kind == "" or nm.ends_with("_Item12Near") or mmi.has_meta("item12_far") or mmi.multimesh == null or not mmi.visible:
			continue
		var src: MultiMesh = mmi.multimesh
		var mesh := flower_mesh(kind, src.mesh.get_aabb())
		acc.near_tris[kind] = Kit.tris(mesh)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = src.use_colors
		mm.mesh = mesh
		var count := src.instance_count if src.visible_instance_count < 0 else src.visible_instance_count
		mm.instance_count = count
		for i in count:
			mm.set_instance_transform(i, src.get_instance_transform(i))
			if src.use_colors: mm.set_instance_color(i, src.get_instance_color(i))
		var near := MultiMeshInstance3D.new()
		near.name = nm + "_Item12Near"
		near.multimesh = mm
		near.transform = mmi.transform
		near.layers = mmi.layers
		near.cast_shadow = mmi.cast_shadow
		near.material_override = flower_material()
		near.visibility_range_end = FLOWER_NEAR; near.visibility_range_end_margin = FLOWER_MARGIN
		near.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.get_parent().add_child(near)
		mmi.visibility_range_begin = FLOWER_NEAR; mmi.visibility_range_begin_margin = FLOWER_MARGIN
		mmi.set_meta("item12_far", true)
		acc.batches += 1; acc.instances += count
	return acc

static var _flower_mat: StandardMaterial3D
static func flower_material() -> StandardMaterial3D:
	if _flower_mat == null:
		var leafset: Array = Kit.SETS.leaf
		var m := StandardMaterial3D.new()
		m.resource_name = "I12_flower"
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.75
		m.normal_enabled = true; m.normal_texture = load(leafset[0]); m.normal_scale = 0.5
		m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 6.0
		m.backlight_enabled = true; m.backlight = Color(0.25, 0.3, 0.15)
		_flower_mat = m
	return _flower_mat

## Clump of 3 stems inside the source AABB: tapered 5-sided stems, 2 folded leaves each, a head of
## 6 cupped petals around a domed centre. Vertex coloured (stem/leaf green, petal, centre).
static func flower_mesh(kind: String, box: AABB) -> ArrayMesh:
	var key := "flower|%s|%s" % [kind, box]
	if Kit._meshes.has(key): return Kit._meshes[key]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color("4f7a3a"); var leaf := Color("5e8c45")
	var petal: Color = FLOWER_COLORS[kind][0]; var centre: Color = FLOWER_COLORS[kind][1]
	var c := box.get_center(); var base_y := box.position.y; var top := box.end.y
	var rad := minf(box.size.x, box.size.z) * 0.32
	var rng := RandomNumberGenerator.new(); rng.seed = 1209 if kind == "purple" else 1210
	for s in 3:
		var a := TAU * s / 3.0 + 0.4
		var foot := Vector3(c.x + cos(a) * rad * 0.35, base_y, c.z + sin(a) * rad * 0.35)
		var h := (top - base_y) * rng.randf_range(0.82, 1.0)
		var lean := Vector3(cos(a), 0, sin(a)) * rad * rng.randf_range(0.5, 0.9)
		var pts: Array = []
		for k in 5:
			var t := k / 4.0
			pts.append(foot + Vector3(0, h * 0.9 * t, 0) + lean * t * t)
		_tube(st, pts, 0.0045, 0.0028, 5, green)
		for l in 2:
			var at: Vector3 = pts[1 + l]
			var dir := Vector3(cos(a + PI * (0.6 + l * 0.8)), 0.55, sin(a + PI * (0.6 + l * 0.8))).normalized()
			_leaf(st, at, dir, h * 0.32, h * 0.07, leaf)
		var head: Vector3 = pts[4]
		var up: Vector3 = (pts[4] - pts[3]).normalized()
		_head(st, head, up, h * 0.16, petal, centre)
	st.index(); st.generate_normals()
	var mesh := st.commit()
	Kit._meshes[key] = mesh
	return mesh

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for p in [a, b, c]:
		st.set_color(col); st.add_vertex(p)

static func _tube(st: SurfaceTool, pts: Array, r0: float, r1: float, sides: int, col: Color) -> void:
	for k in pts.size() - 1:
		var a: Vector3 = pts[k]; var b: Vector3 = pts[k + 1]
		var ra := lerpf(r0, r1, float(k) / (pts.size() - 1)); var rb := lerpf(r0, r1, float(k + 1) / (pts.size() - 1))
		var ax := (b - a).normalized(); var side := ax.cross(Vector3.RIGHT).normalized(); var side2 := ax.cross(side)
		for s in sides:
			var t0 := TAU * s / sides; var t1 := TAU * (s + 1) / sides
			var o0 := side * cos(t0) + side2 * sin(t0); var o1 := side * cos(t1) + side2 * sin(t1)
			_tri(st, a + o0 * ra, b + o0 * rb, b + o1 * rb, col)
			_tri(st, a + o0 * ra, b + o1 * rb, a + o1 * ra, col)

static func _leaf(st: SurfaceTool, at: Vector3, dir: Vector3, length: float, width: float, col: Color) -> void:
	# folded blade: midrib + two edges, 3 segments, tip droops
	var side := dir.cross(Vector3.UP).normalized() * width
	var prev := [at, at, at]
	for k in range(1, 4):
		var t := k / 3.0
		var mid := at + dir * length * t + Vector3(0, -length * 0.25 * t * t, 0)
		var w := sin(PI * minf(t, 0.95)) * (1.0 - t * 0.3)
		var cur := [mid + side * w + Vector3(0, -width * 0.25, 0), mid + Vector3(0, width * 0.15, 0), mid - side * w + Vector3(0, -width * 0.25, 0)]
		_tri(st, prev[0], cur[0], cur[1], col); _tri(st, prev[0], cur[1], prev[1], col)
		_tri(st, prev[1], cur[1], cur[2], col); _tri(st, prev[1], cur[2], prev[2], col)
		prev = cur

static func _head(st: SurfaceTool, at: Vector3, up: Vector3, size: float, petal: Color, centre: Color) -> void:
	var side := up.cross(Vector3.FORWARD).normalized()
	if side.length() < 0.1: side = Vector3.RIGHT
	var side2 := up.cross(side).normalized()
	for p in 6:
		var a := TAU * p / 6.0
		var d := side * cos(a) + side2 * sin(a); var dn := side * cos(a + 0.5) + side2 * sin(a + 0.5); var dp := side * cos(a - 0.5) + side2 * sin(a - 0.5)
		var base := at + up * size * 0.05
		var midl := base + dp * size * 0.35 + up * size * 0.18
		var midr := base + dn * size * 0.35 + up * size * 0.18
		var mid := base + d * size * 0.5 + up * size * 0.22
		var tip := base + d * size + up * size * 0.32
		_tri(st, base, midl, mid, petal); _tri(st, base, mid, midr, petal)
		_tri(st, midl, tip, mid, petal); _tri(st, mid, tip, midr, petal)
	# domed centre
	var cr := size * 0.18
	var ctop := at + up * size * 0.2
	for k in 6:
		var a0 := TAU * k / 6.0; var a1 := TAU * (k + 1) / 6.0
		_tri(st, ctop, at + up * size * 0.08 + (side * cos(a0) + side2 * sin(a0)) * cr, at + up * size * 0.08 + (side * cos(a1) + side2 * sin(a1)) * cr, centre)
