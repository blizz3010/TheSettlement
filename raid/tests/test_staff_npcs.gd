extends SceneTree
## Staff NPCs (raid/scripts/staff_npcs_install.gd, assets/staff_npcs/): Artie's trader / tailor /
## innkeeper / clerk / guard replace ProvisionalStaff at every staff spot, plus the new innkeeper and
## guard posts. Headless fixture: the real installer runs against a world with the same node paths as
## the settlement (actors made by the real trader_coverage.gd attach()) and floor bodies at the posts.
## Per spot: the new asset is loaded, exactly one AnimationPlayer playing Staff_SubtleIdle_Provisional,
## no CollisionObject3D, the 53-bone Appearance-Proof rig, only LOD0 visible, role tints kept.
const Install = preload("res://raid/scripts/staff_npcs_install.gd")
const Actor = preload("res://scripts/trader_coverage.gd")
const Fit = preload("res://scripts/staff_fit.gd")
const MARKER := "STAFF_NPCS_TESTS "
const IDLE := "Staff_SubtleIdle_Provisional"
const ROLES := ["trader", "tailor", "innkeeper", "clerk", "guard"]
## LOD0 / LOD1 / LOD2 triangles per NPC (BUILD-REPORT.json), +-1% for import.
const TRIS := {"trader": [35772, 15768, 4804], "tailor": [39828, 17866, 4673], "innkeeper": [35832, 15796, 4832],
	"clerk": [34936, 15406, 4708], "guard": [57228, 24384, 7771]}
var checks := 0
var failures: Array = []
var report := {}
var world: Node3D
var rig_bones: PackedStringArray

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize(): call_deferred("run")

func tris(m: MeshInstance3D) -> int:
	var n := 0
	for s in m.mesh.get_surface_count():
		var a = m.mesh.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n

func bone_names(sk: Skeleton3D) -> PackedStringArray:
	var out := PackedStringArray()
	for i in sk.get_bone_count(): out.append(sk.get_bone_name(i))
	return out

## Rig, clip, collision and LOD checks on one visual (the instantiated file or a spot's visual).
func check_visual(v: Node, label: String, lod0_only: bool) -> void:
	check(v != null, label + ": visual present")
	if v == null: return
	var sks := v.find_children("*", "Skeleton3D", true, false)
	check(sks.size() == 1, label + ": one Skeleton3D")
	if sks.size() == 1:
		check(sks[0].get_bone_count() == 53, label + ": 53 bones (" + str(sks[0].get_bone_count()) + ")")
		check(bone_names(sks[0]) == rig_bones, label + ": bone names/order match Appearance-Proof")
	var aps := v.find_children("*", "AnimationPlayer", true, false)
	check(aps.size() == 1, label + ": exactly one AnimationPlayer")
	if aps.size() == 1:
		check(aps[0].has_animation(IDLE), label + ": has " + IDLE)
		if aps[0].has_animation(IDLE): check(absf(aps[0].get_animation(IDLE).length - 3.04) < 0.05, label + ": idle clip ~3.04 s")
	check(v.find_children("*", "CollisionObject3D", true, false).is_empty(), label + ": no CollisionObject3D")
	var meshes := v.find_children("*", "MeshInstance3D", true, false)
	check(meshes.size() >= 15, label + ": >= 15 meshes (5 parts x 3 LODs)")
	var unskinned := 0
	for m in meshes:
		if m.skin == null and str(m.skeleton).is_empty(): unskinned += 1
	check(unskinned == 0, label + ": every mesh skinned")
	if lod0_only:
		check(Install.visible_lods(v) == ["LOD0"], label + ": only LOD0 visible " + str(Install.visible_lods(v)))

func run():
	var proof = (load("res://models/Appearance-Proof.glb") as PackedScene).instantiate()
	var psk := proof.find_children("*", "Skeleton3D", true, false)
	rig_bones = bone_names(psk[0]) if psk.size() else PackedStringArray()
	proof.free()
	check(rig_bones.size() == 53, "Appearance-Proof rig has 53 bones")
	# 1. The five files.
	var repo_tex := {}
	for r in ROLES:
		var path := Install.DIR + "staff_%s.gltf" % r
		check(ResourceLoader.exists(path), r + ": imported")
		var packed := load(path) as PackedScene
		check(packed != null, r + ": loads as PackedScene")
		if packed == null: continue
		var v := packed.instantiate()
		check_visual(v, r + " file", false)
		var per_lod := [0, 0, 0]; var workwear := 0
		for m in v.find_children("*", "MeshInstance3D", true, false):
			var n := str(m.name)
			if n.begins_with("StaffWorkwear_"): workwear += 1
			for i in 3:
				if n.ends_with("_LOD%d" % i): per_lod[i] += tris(m)
			for s in m.mesh.get_surface_count():
				var mat = m.get_active_material(s)
				if mat is BaseMaterial3D:
					for t in [mat.albedo_texture, mat.normal_texture, mat.orm_texture if mat is ORMMaterial3D else null, mat.roughness_texture, mat.metallic_texture, mat.ao_texture]:
						if t != null: repo_tex[t.resource_path] = true
		check(workwear == 3, r + ": StaffWorkwear_* at LOD0/1/2 (tints)")
		for i in 3:
			check(absf(per_lod[i] - TRIS[r][i]) <= TRIS[r][i] * 0.01, r + ": LOD%d tris %d ~ %d" % [i, per_lod[i], TRIS[r][i]])
		report[r] = {"tris": per_lod}
		Install.show_lod0(v)
		check(Install.visible_lods(v) == ["LOD0"], r + ": show_lod0 leaves only LOD0")
		v.free()
	# Every texture is an existing repo map (no copies under assets/staff_npcs/).
	check(repo_tex.size() >= 15, "textures resolved: " + str(repo_tex.size()))
	for p in repo_tex:
		check(not str(p).begins_with(Install.DIR) and not str(p).is_empty() and FileAccess.file_exists(p), "texture is an existing repo map: " + str(p))
	var own := DirAccess.get_files_at(Install.DIR)
	var images := 0
	for f in own:
		if f.get_extension() in ["png", "jpg", "jpeg", "webp", "ktx", "ktx2"]: images += 1
	check(images == 0, "no image files under assets/staff_npcs/")
	report["textures"] = repo_tex.size()
	await fixture()
	var src := FileAccess.get_file_as_string("res://raid/scripts/ship_settlement_preview.gd")
	check(src.count("StaffNpcs.install(self)") == 2, "installed in both startup passes of ship_settlement_preview.gd")
	OS.set_environment("STAFF_NPCS", "off")
	check(not Install.enabled(), "STAFF_NPCS=off disables the swap")
	OS.set_environment("STAFF_NPCS", "")
	print(MARKER, JSON.stringify({"checks": checks, "failures": failures, "report": report}))
	quit(0 if failures.is_empty() else 1)

func floor_body(center: Vector3) -> void:
	var b := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bs := BoxShape3D.new()
	bs.size = Vector3(2, 0.2, 2); cs.shape = bs; b.add_child(cs); b.position = center - Vector3(0, 0.1, 0)
	world.add_child(b)

func group(parent: Node, path: String) -> Node3D:
	var node: Node = parent
	for part in path.split("/"):
		var next := node.get_node_or_null(part)
		if next == null:
			next = Node3D.new(); next.name = part; node.add_child(next)
		node = next
	return node

func fixture() -> void:
	world = Node3D.new(); world.name = "World"
	root.add_child(world)
	world.set_meta("bundle_coverage_result", {"ok": true, "actors": []})
	# Before: the same actor names and parents as the settlement. Source asset is main's ProvisionalStaff
	# when present (git-ignored binary), else another staff file, so the swap is still exercised.
	var source := "res://assets/npc_coverage/ProvisionalStaff.glb"
	if not ResourceLoader.exists(source): source = Install.GUARD
	report["fixture_source"] = source
	var inn := group(world, "SettlementInnExpansion/Inn")
	inn.position = Vector3(0.5, 0, -0.25); inn.rotation.y = 0.1   # non-identity: posts convert to the parent
	var specs := {"CoverageStudy_Rook": ["Rook", Vector3(30, Fit.ROOK_Y, 35.35), PI, Fit.STAFF_SCALE],
		"CoverageStudy_West": ["West", Vector3(-7, Fit.WEST_Y, 2), PI / 2, Fit.STAFF_SCALE],
		"FishingTraderVisualController/FishingTraderVisuals/CoverageStudy_FishingProvisional": ["FishingProvisional", Vector3(16.8, 0.82, -38.94), -PI * .25, Fit.STAFF_SCALE],
		"TailorAtelier/CoverageStudy_Tailor": ["Tailor", Vector3(.70, .055, -.30), 0.0, 1.0],
		"CoverageStudy_HallPlotProvisional": ["HallPlotProvisional", Vector3(5.5, .255, -29.3), 0.0, Fit.STAFF_SCALE],
		"CoverageStudy_HallReceptionProvisional": ["HallReceptionProvisional", Vector3(0, .255, -23.15), 0.0, Fit.STAFF_SCALE]}
	var before := {}
	for path in specs:
		var s: Array = specs[path]
		var parent := group(world, path.get_base_dir()) if path.contains("/") else world
		var a = Actor.attach(parent, s[0], source, IDLE, s[1], s[2], s[3])
		check(is_instance_valid(a), "fixture actor " + s[0])
		if is_instance_valid(a): before[path] = [a.get_instance_id(), a.visual.get_instance_id()]
	floor_body(Install.INNKEEPER_FEET); floor_body(Install.GUARD_FEET)
	for i in 3: await physics_frame
	var r := Install.apply(world)
	report["apply"] = {"ok": r.ok, "failed": r.failed, "swapped": r.swapped.size(), "posts": r.posts}
	check(r.ok, "installer ok " + str(r.failed))
	check(r.swapped.size() == 6 and r.posts == ["Innkeeper", "Guard"], "6 swaps + 2 posts")
	await process_frame
	var expect := {"CoverageStudy_Rook": Install.TRADER, "CoverageStudy_West": Install.TRADER,
		"FishingTraderVisualController/FishingTraderVisuals/CoverageStudy_FishingProvisional": Install.TRADER,
		"TailorAtelier/CoverageStudy_Tailor": Install.TAILOR, "CoverageStudy_HallPlotProvisional": Install.CLERK,
		"CoverageStudy_HallReceptionProvisional": Install.CLERK,
		"SettlementInnExpansion/Inn/CoverageStudy_Innkeeper": Install.INNKEEPER, "CoverageStudy_Guard": Install.GUARD}
	var tints := {"CoverageStudy_Rook": Color("#bca985"), "CoverageStudy_West": Color("#8faaa1"),
		"CoverageStudy_HallPlotProvisional": Color("#a5aa8c"), "CoverageStudy_HallReceptionProvisional": Color("#bca985")}
	var spots := {}
	for path in expect:
		var a = world.get_node_or_null(path)
		check(is_instance_valid(a) and a.get_script() == Actor, path + ": coverage actor")
		if not is_instance_valid(a): continue
		check(a.asset_path == expect[path], path + ": loads " + expect[path].get_file())
		check(is_instance_valid(a.visual) and a.visual.get_parent() == a, path + ": visual attached")
		check_visual(a.visual, path, true)
		var staff_children := 0
		for c in a.get_children():
			if c.find_children("*", "Skeleton3D", true, false).size() > 0: staff_children += 1
		check(staff_children == 1, path + ": one staff visual under the actor (old one removed)")
		check(is_instance_valid(a.animator) and a.animator.current_animation == IDLE, path + ": idle playing")
		if before.has(path):
			check(a.get_instance_id() == before[path][0], path + ": same actor node kept (owners' references)")
			check(a.visual.get_instance_id() != before[path][1], path + ": visual replaced")
		if tints.has(path):
			var tinted := 0; var total := 0
			for m in a.visual.find_children("StaffWorkwear*", "MeshInstance3D", true, false):
				for s in m.mesh.get_surface_count():
					total += 1
					var o = m.get_surface_override_material(s)
					if o is StandardMaterial3D and o.albedo_color.is_equal_approx(tints[path]) and is_equal_approx(o.roughness, .88): tinted += 1
			check(total > 0 and tinted == total, path + ": StaffWorkwear tint kept (%d/%d)" % [tinted, total])
		spots[path.get_file()] = {"feet": a.global_position, "yaw": snappedf(a.global_rotation.y, 0.0001), "scale": snappedf(a.global_transform.basis.get_scale().x, 0.0001)}
	var tailor = world.get_node_or_null("TailorAtelier/CoverageStudy_Tailor")
	if is_instance_valid(tailor): check(is_equal_approx(tailor.scale.x, Fit.STAFF_SCALE), "tailor at STAFF_SCALE (default)")
	var inn_a = world.get_node_or_null("SettlementInnExpansion/Inn/CoverageStudy_Innkeeper")
	var guard = world.get_node_or_null("CoverageStudy_Guard")
	if is_instance_valid(inn_a):
		check(inn_a.global_position.distance_to(Install.INNKEEPER_FEET) < 0.001, "innkeeper feet in world space")
		check(absf(angle_difference(inn_a.global_rotation.y, Install.INNKEEPER_YAW)) < 0.001, "innkeeper yaw")
	if is_instance_valid(guard):
		check(guard.global_position.distance_to(Install.GUARD_FEET) < 0.001, "guard feet in world space")
		check(absf(angle_difference(guard.global_rotation.y, Install.GUARD_YAW)) < 0.001, "guard yaw")
	var cov: Dictionary = world.get_meta("bundle_coverage_result")
	check(inn_a in cov.actors and guard in cov.actors, "new posts follow coverage activation")
	# Idempotent: a second pass changes nothing.
	var again := Install.apply(world)
	check(again.ok and world.find_children("CoverageStudy_*", "Node3D", true, false).size() == 8, "second apply idempotent")
	# A post without a floor is refused (no floating NPC).
	var bad := Install.add_post(world, world, "NoFloor", Install.GUARD, Vector3(200, 5, 200), 0.0)
	check(not bad.ok and world.get_node_or_null("CoverageStudy_NoFloor") == null, "post without floor refused")
	report["spots"] = spots
	world.queue_free()
	await process_frame
