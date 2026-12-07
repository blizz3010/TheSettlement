extends SceneTree
## Item 12 low (raid/scripts/item12/item12_low.gd, assets/item12_low). Headless fixture built by the
## REAL pinned builders: stair_geometry / railing_geometry assemblies under a `pieces` node,
## hall_lantern_mounts.add_to, hideout_terrace.add_base_planting (flower batches), and the
## field_supplies stand pick. Checks extents, grain colours, the game's build shader and colliders
## are kept; pieces added later are upgraded; flower near/far ranges; stand remodel bounds; switches.
const Low = preload("res://raid/scripts/item12/item12_low.gd")
const Kit = preload("res://raid/scripts/item12/mid_kit.gd")
const Stair = preload("res://scripts/stair_geometry.gd")
const Railing = preload("res://scripts/railing_geometry.gd")
const Mounts = preload("res://scripts/hall_lantern_mounts.gd")
const Terrace = preload("res://scripts/hideout_terrace.gd")
const Supplies = preload("res://raid/scripts/field_supplies.gd")
const MARKER := "ITEM12_LOW_TESTS "
var checks := 0
var failures: Array = []
var report := {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize(): call_deferred("run")

func make_world() -> Node3D:
	var gs := GDScript.new(); gs.source_code = "extends Node3D\nvar pieces: Node3D\n"; gs.reload()
	var world := Node3D.new(); world.set_script(gs); world.name = "World"; root.add_child(world)
	var pieces := Node3D.new(); pieces.name = "Pieces"; world.add_child(pieces); world.set("pieces", pieces)
	return world

func boxes(n: Node) -> Array:
	var out := []
	for m in n.find_children("*", "MeshInstance3D", true, false):
		if m.material_override != null and String(m.material_override.resource_name).begins_with("BuildPiece_"): out.append(m)
	return out

func snap(n: Node) -> Array:
	var out := []
	for m in boxes(n):
		var c = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		out.append([m, m.mesh.get_aabb().size, m.material_override, c[0] if c != null and c.size() else Color(0, 0, 0, 0), m.transform])
	return out

func check_piece(before: Array, label: String) -> void:
	var ok_ext := true; var ok_col := true; var ok_mat := true; var ok_new := true; var ok_xf := true
	for e in before:
		var m: MeshInstance3D = e[0]
		if not m.has_meta("item12_mid"): ok_new = false; continue
		if m.mesh.get_aabb().size.distance_to(e[1]) > 0.001: ok_ext = false
		var c = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if c == null or c.size() == 0 or not c[0].is_equal_approx(e[3]): ok_col = false
		if m.material_override != e[2]: ok_mat = false
		if not m.transform.is_equal_approx(e[4]): ok_xf = false
	check(before.size() > 0, label + ": has build boxes (%d)" % before.size())
	check(ok_new, label + ": every build box bevelled")
	check(ok_ext, label + ": extents kept")
	check(ok_col, label + ": timber grain vertex colour kept")
	check(ok_mat, label + ": build shader material kept")
	check(ok_xf, label + ": transforms kept")

func run():
	# --- build pieces (#20/#21)
	var world := make_world()
	var pieces: Node3D = world.get("pieces")
	var stairs := Stair.assembly(true, Vector2i.ZERO); stairs.name = "Stairs"; pieces.add_child(stairs)
	var rail := Railing.assembly(true, Vector2i.ZERO, 0); rail.name = "Railing"; pieces.add_child(rail)
	await process_frame
	var s_before := snap(stairs); var r_before := snap(rail)
	var cols := world.find_children("*", "CollisionShape3D", true, false).size()
	var r := Low.apply(world)
	report["apply"] = r
	check(r.items.build.get("ok", false), "build watcher installed")
	check_piece(s_before, "stairs")
	check_piece(r_before, "railing")
	check(world.find_children("*", "CollisionShape3D", true, false).size() == cols, "colliders untouched")
	var tb: int = r.items.build.tris_before; var ta: int = r.items.build.tris_after
	check(ta > tb and ta < tb * 30, "build tris %d -> %d bounded" % [tb, ta])
	# a piece placed after install is upgraded on the next frame
	var later := Stair.assembly(true, Vector2i(1, 0)); later.name = "Stairs2"
	var l_before: Array = []
	pieces.add_child(later); l_before = snap(later)
	await process_frame; await process_frame
	check_piece(l_before, "stairs placed later")
	# --- lantern mounts (#22), the real builder
	var mounts := Mounts.add_to(world)
	var m_before := {}
	for m in mounts.find_children("*", "MeshInstance3D", true, false): m_before[m] = [m.mesh.get_aabb(), m.material_override.albedo_color]
	var lr := Low.lanterns(world)
	report["lanterns"] = lr
	check(lr.ok and lr.rods == 4 and lr.rosettes == 4 and lr.collars == 4, "4 rods, 4 rosettes, 4 collars")
	var inside := true; var pbr := true
	for m in m_before:
		if not m_before[m][0].grow(0.001).encloses(m.mesh.get_aabb()): inside = false
		var mat = m.material_override
		if not (mat is StandardMaterial3D and mat.normal_enabled and mat.metallic >= 0.6 and mat.albedo_color.is_equal_approx(m_before[m][1])): pbr = false
	check(inside, "mount shapes inside their source boxes")
	check(pbr, "mounts bronze PBR, colour kept")
	check(Low.lanterns(world).rods == 0, "lanterns idempotent")
	# --- flowers (#19), the real terrace planting
	var garden := Node3D.new(); garden.name = "Garden"; world.add_child(garden)
	Terrace.add_base_planting(garden)
	var fr := Low.flowers(world)
	report["flowers"] = fr
	check(fr.batches == 2 and fr.instances == 14, "2 flower batches, 14 clumps (%d, %d)" % [fr.batches, fr.instances])
	for kind in ["purple", "yellow"]:
		var far := garden.get_node("Base planting ground_flowers_" + kind) as MultiMeshInstance3D
		var near := garden.get_node_or_null("Base planting ground_flowers_%s_Item12Near" % kind) as MultiMeshInstance3D
		check(near != null, kind + " near batch added")
		if near == null: continue
		check(is_equal_approx(near.visibility_range_end, Low.FLOWER_NEAR) and is_equal_approx(far.visibility_range_begin, Low.FLOWER_NEAR), kind + " near/far split at 12 m")
		var same := near.multimesh.instance_count == far.multimesh.instance_count
		for i in near.multimesh.instance_count:
			if not near.multimesh.get_instance_transform(i).is_equal_approx(far.multimesh.get_instance_transform(i)): same = false
		check(same, kind + " same clump transforms")
		var t := Kit.tris(near.multimesh.mesh)
		check(t >= 200 and t <= 500, kind + " near flower 200-500 tris (%d)" % t)
		check(far.multimesh.mesh.get_aabb().grow(0.03).encloses(near.multimesh.mesh.get_aabb()), kind + " near flower inside the far footprint")
		check(near.material_override.vertex_color_use_as_albedo and near.material_override.normal_enabled, kind + " vertex colour + normal map")
	check(Low.flowers(world).batches == 0, "flowers idempotent")
	world.queue_free(); await process_frame
	# --- supply stand (#18)
	for salt in [false, true]:
		var orig: PackedScene = Supplies.STANDS[int(salt)]
		Low.stand_enabled = false
		check(Low.stand(orig, salt) == orig, "stand off -> original (%s)" % salt)
		Low.stand_enabled = true
		var remodel := Low.stand(orig, salt)
		check(remodel != orig, "stand on -> remodel (%s)" % salt)
		var a := orig.instantiate(); var b := remodel.instantiate()
		var ma := a.find_children("*", "MeshInstance3D", true, false); var mb := b.find_children("*", "MeshInstance3D", true, false)
		check(ma.size() == 1 and mb.size() == 1, "stand single mesh node")
		if ma.size() == 1 and mb.size() == 1:
			var ab: AABB = ma[0].mesh.get_aabb(); var bb: AABB = mb[0].mesh.get_aabb()
			check(ab.grow(0.003).encloses(bb), "stand remodel inside original bounds +3 mm (%s vs %s)" % [ab, bb])
			check(mb[0].mesh.get_surface_count() == ma[0].mesh.get_surface_count() + 1, "stand keeps its 4 materials + tarp")
			var t := Kit.tris(mb[0].mesh)
			check(t > 3000 and t < 8000, "stand 3k-8k tris (%d)" % t)
		a.free(); b.free()
	# attach_stand goes through the pick
	var body := Node3D.new(); root.add_child(body)
	var art := Supplies.attach_stand(body, false)
	check(art.scene_file_path == Low.STANDS[0], "attach_stand uses the remodel when on")
	Low.stand_enabled = false
	body.queue_free(); await process_frame
	# --- switches
	OS.set_environment("ITEM12_LOW_FLOWERS", "off")
	check(not Low.enabled("flowers") and Low.enabled("build"), "ITEM12_LOW_FLOWERS=off skips flowers only")
	OS.set_environment("ITEM12_LOW_FLOWERS", "")
	OS.set_environment("ITEM12_LOW", "off")
	Low.stand_enabled = true
	check(not Low.enabled() and Low.stand(Supplies.STANDS[0], false) == Supplies.STANDS[0], "ITEM12_LOW=off disables all")
	Low.stand_enabled = false
	OS.set_environment("ITEM12_LOW", "")
	print(MARKER, JSON.stringify({"checks": checks, "failures": failures, "report": report}))
	quit(0 if failures.is_empty() else 1)
