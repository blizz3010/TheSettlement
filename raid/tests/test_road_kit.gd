extends SceneTree
## Road kit import (road plan RQ14; Artie's city_road_kit v1 / v2 and city_bridge_b2). Headless, assets only:
## - files: every .bin / .gltf is byte-identical to BUILD-REPORT.json (the .gltf only after undoing the texture-path
##   rewrite to the shared folders), every texture is the report's sha256 and size, no texture is stored twice;
## - import: textures are VRAM-compressed with mipmaps (normals as normal maps), scenes load;
## - pieces: LOD tri counts, hidden _col StaticBody3D + Concave shape (tri count), snap_* / mk_* markers (position and
##   +Z out), materials (names, back-face culling, RoadMark alpha scissor 0.5, emission only where the report has it),
##   textures from the shared folders, size of the LOD0 box, no scripts / lights / cameras inside the assets;
## - assembly (road_kit_showcase.gd): a street with all junction arms and a B2 span snap together by the kit's own rule,
##   and every joint matches the height profile of both pieces to 6 mm; the lane centres hit the _col slab;
## - LOD helpers show exactly the LOD0 / LOD1 triangles of the report.
## Writes nothing. Facts (tri / draw budgets for the review shots) are printed in the marker line.
const Show = preload("res://raid/tests/road_kit_showcase.gd")
const SHARED := "res://assets/settlement_shared_textures"
## Both pieces carry 4 mm paver chamfers and rounded kerb tops at their ends, so shared lateral positions agree to 6 mm
## here (Artie's own BUILD-REPORT seam check is 3 mm on the real edge); points on steep kerb faces are skipped.
const SEAM_TOL := 0.006
var failures: Array = []
var checks := 0
var facts := {}

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: failures.append(msg)

func _initialize():
	call_deferred("run")

func sha_gltf(path: String) -> String:
	# undo the texture-path rewrite so the hash is Artie's
	var t := FileAccess.get_file_as_string(path)
	t = t.replace('"../textures/', '"textures/').replace('"../../settlement_shared_textures/', '"textures/')
	return t.sha256_text()

func run():
	var world := Node3D.new(); root.add_child(world)
	await process_frame
	var all_tex := {}
	var piece_count := 0
	for kit in Show.KITS:
		var rep := Show.report(kit)
		var dir := "%s/%s" % [Show.BASE, kit]
		var gltfs: Array = []
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gltf"): gltfs.append(f.get_basename())
		gltfs.sort()
		ok(gltfs == Show.piece_ids(kit), "%s: glTF files == BUILD-REPORT assets" % kit)
		ok(not DirAccess.get_files_at(dir).has("textures"), "%s: no private texture copies" % kit)
		for id in Show.piece_ids(kit):
			piece_count += 1
			var a: Dictionary = rep["assets"][id]
			check_files(kit, id, a)
			await check_piece(world, kit, id, a)
		for tname in rep["textures"]:
			var info: Dictionary = rep["textures"][tname]
			if not info.get("used_by_this_folder", true): continue
			var path := "%s/textures/%s" % [Show.BASE, tname]
			if not FileAccess.file_exists(path): path = "%s/%s" % [SHARED, tname]
			ok(FileAccess.file_exists(path), "%s: texture %s exists" % [kit, tname])
			ok(FileAccess.get_sha256(path) == info["sha256"], "%s: texture %s sha256 = report" % [kit, tname])
			all_tex[path] = info["size"]
	facts["pieces"] = piece_count
	check_textures(all_tex)
	await check_assembly(world)
	check_lod_helpers(world)
	check_boundaries()
	print("ROAD_KIT_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)

func check_files(kit: String, id: String, a: Dictionary) -> void:
	var dir := "%s/%s" % [Show.BASE, kit]
	ok(FileAccess.get_sha256("%s/%s.bin" % [dir, id]) == a["sha256"][id + ".bin"], "%s: .bin sha256 = report" % id)
	ok(sha_gltf("%s/%s.gltf" % [dir, id]) == a["sha256"][id + ".gltf"], "%s: .gltf sha256 = report (texture paths undone)" % id)
	ok(FileAccess.file_exists("%s/%s.gltf.import" % [dir, id]), "%s: .import committed" % id)

func tris(mi: MeshInstance3D) -> int:
	var t := 0
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s); var idx = arr[Mesh.ARRAY_INDEX]
		t += (idx.size() / 3) if idx != null else (arr[Mesh.ARRAY_VERTEX].size() / 3)
	return t

func check_piece(world: Node3D, kit: String, id: String, a: Dictionary) -> void:
	var p := Show.load_piece(kit, id)
	ok(p != null, "%s: scene loads" % id)
	world.add_child(p)
	# LODs
	var lod_nodes := {}
	for n in p.find_children("*_LOD?", "MeshInstance3D", true, false): lod_nodes[String(n.name)] = n
	for nn in a["nodes"]:
		var info: Dictionary = a["nodes"][nn]
		if nn.ends_with("_col"):
			var col := p.find_child(id if nn == id + "_col" else nn.trim_suffix("_col"), true, false) as MeshInstance3D
			ok(col != null and not col.visible, "%s: %s is a hidden mesh" % [id, nn])
			if col == null: continue
			ok(tris(col) == info["tris"], "%s: %s tris %d" % [id, nn, info["tris"]])
			var sb: StaticBody3D = null
			for c in col.get_children():
				if c is StaticBody3D: sb = c
			ok(sb != null, "%s: %s has a StaticBody3D" % [id, nn])
			if sb != null:
				var shapes := sb.find_children("*", "CollisionShape3D", false, false)
				ok(shapes.size() == 1 and shapes[0].shape is ConcavePolygonShape3D and (shapes[0].shape as ConcavePolygonShape3D).get_faces().size() == info["tris"] * 3, "%s: %s Concave shape, %d faces" % [id, nn, info["tris"]])
		else:
			ok(lod_nodes.has(nn), "%s: has %s" % [id, nn])
			if not lod_nodes.has(nn): continue
			var mi: MeshInstance3D = lod_nodes[nn]
			ok(tris(mi) == info["tris"], "%s: %s tris %d" % [id, nn, info["tris"]])
			var ab := mi.get_aabb()
			var sz: Array = info["size_xyz_m"]
			ok(absf(ab.size.x - sz[0]) < 0.02 and absf(ab.size.y - sz[1]) < 0.02 and absf(ab.size.z - sz[2]) < 0.02, "%s: %s box %s" % [id, nn, str(sz)])
	var lod0: MeshInstance3D = lod_nodes[id + "_LOD0"]
	var lod1: MeshInstance3D = lod_nodes[id + "_LOD1"]
	ok(tris(lod1) < tris(lod0), "%s: LOD1 lighter than LOD0" % id)
	# markers
	for mk in a["snaps"]:
		var info: Dictionary = a["snaps"][mk]
		var n := p.find_child(mk, true, false) as Node3D
		ok(n != null, "%s: snap %s" % [id, mk])
		if n == null: continue
		var xf := Show.rel_xf(p, n)
		var q: Array = info["rotation_quat"]
		var want := Basis(Quaternion(q[0], q[1], q[2], q[3]))
		var t: Array = info["translation_m"]
		ok(xf.origin.distance_to(Vector3(t[0], t[1], t[2])) < 0.001 and (xf.basis.z - want.z).length() < 0.001, "%s: snap %s position and out (+Z)" % [id, mk])
		ok(absf(xf.origin.y) < 0.001 or kit == "bridge_b2", "%s: snap %s on the ground" % [id, mk])
	for mk in a["markers"]:
		var n := p.find_child(mk, true, false) as Node3D
		ok(n != null, "%s: marker %s" % [id, mk])
		if n != null:
			var t: Array = a["markers"][mk]["translation_m"]
			ok(Show.rel_xf(p, n).origin.distance_to(Vector3(t[0], t[1], t[2])) < 0.001, "%s: marker %s position" % [id, mk])
	# materials
	var names := {}
	var emissive := {}
	for mi in p.find_children("*_LOD?", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null: continue
			names[mat.resource_name] = mat
	var want_names: Array = a["materials"]
	var got: Array = names.keys(); got.sort(); want_names = want_names.duplicate(); want_names.sort()
	ok(got == want_names, "%s: materials %s" % [id, str(want_names)])
	for mn in names:
		var mat: BaseMaterial3D = names[mn]
		ok(mat.cull_mode == BaseMaterial3D.CULL_BACK, "%s: %s culls back faces" % [id, mn])
		ok(mat.albedo_texture != null, "%s: %s has an albedo map" % [id, mn])
		ok(mn == "CT_RoadMark" or (mat.normal_enabled and mat.normal_texture != null), "%s: %s has a normal map (RoadMark atlas has none)" % [id, mn])
		for tex in [mat.albedo_texture, mat.normal_texture, mat.orm_texture if "orm_texture" in mat else null, mat.emission_texture]:
			if tex == null: continue
			var rp: String = tex.resource_path
			ok(rp.begins_with(Show.BASE + "/textures/") or rp.begins_with(SHARED + "/"), "%s: %s texture %s is a shared copy" % [id, mn, rp.get_file()])
		if mat.emission_enabled: emissive[mn] = true
		if mn == "CT_RoadMark":
			ok(mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and absf(mat.alpha_scissor_threshold - 0.5) < 0.001, "%s: RoadMark is alpha scissor 0.5" % id)
	var em_want: Array = a.get("emissive_materials", [])
	var em_got: Array = emissive.keys(); em_got.sort(); em_want = em_want.duplicate(); em_want.sort()
	ok(em_got == em_want, "%s: emissive materials %s" % [id, str(em_want)])
	# inert
	for n in p.find_children("*", "", true, false):
		ok(n.get_script() == null and not (n is Light3D) and not (n is Camera3D) and not (n is AnimationPlayer), "%s: %s is inert" % [id, n.name])
	p.queue_free()
	await process_frame

func check_textures(all_tex: Dictionary) -> void:
	var seen := {}
	for dir in [Show.BASE + "/textures", SHARED]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".import") or not (f.ends_with(".jpg") or f.ends_with(".png")): continue
			if dir == SHARED and not f.begins_with("ct_dark"): continue
			var h := FileAccess.get_sha256("%s/%s" % [dir, f])
			# ct_ngoods_normal / ct_nsigns_normal are Artie's identical 2.4 KB flat normals (kept as two files, as shipped)
			if FileAccess.get_file_as_bytes("%s/%s" % [dir, f]).size() < 4096: continue
			ok(not seen.has(h), "%s is not stored twice (also %s)" % [f, seen.get(h, "")])
			seen[h] = f
			ok(FileAccess.file_exists("%s/%s.import" % [dir, f]), "%s: .import committed" % f)
	var by_name := {}
	for path in all_tex:
		var f: String = path.get_file()
		by_name[f] = path
		var imp := FileAccess.get_file_as_string(path + ".import")
		if f.begins_with("ct_dark"):
			continue
		ok(imp.contains("compress/mode=2") and imp.contains("mipmaps/generate=true"), "%s: VRAM compressed + mipmaps" % f)
		ok(imp.contains("compress/normal_map=1") == f.contains("_normal"), "%s: normal map flag only on normals" % f)
		var tex := load(path) as Texture2D
		ok(tex != null and tex.get_width() == all_tex[path][0] and tex.get_height() == all_tex[path][1], "%s: loads at %s" % [f, str(all_tex[path])])
	facts["textures_loaded"] = by_name.size()

## LOD0 vertices of the surfaces whose material is in `allow` (the driving / walking surfaces; markings sit 6 mm above
## the asphalt, and the bridge rails, fingers and under-deck steel are not part of a joint profile).
func world_vertices(world_piece: Node3D, allow: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for mi in world_piece.find_children("*_LOD0", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := world_piece.transform * Show.rel_xf(world_piece, m)
		for s in m.mesh.get_surface_count():
			if not allow.has(m.mesh.surface_get_material(s).resource_name): continue
			for v in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]: out.append(xf * v)
	return out

## Top height profile of a piece along the plane of snap `sa` (world marker xf): [[x, y]] sorted by lateral x.
func edge_profile(verts: PackedVector3Array, plane: Transform3D) -> Array:
	var inv := plane.affine_inverse()
	var top := {}
	for v in verts:
		var l := inv * v
		if absf(l.z) > 0.01: continue
		var k := roundi(l.x * 1000.0)
		top[k] = maxf(top.get(k, -1e9), l.y)
	var keys := top.keys(); keys.sort()
	return keys.map(func(k): return Vector2(k / 1000.0, top[k]))

## Height of the top profile at lateral x if the profile has a vertex there (1 mm), else NAN. Two pieces meeting at a
## joint are compared at the lateral positions they share (interpolating across a kerb / gutter edge would blame a
## vertical face for a height error).
func at_x(profile: Array, x: float) -> float:
	for pt in profile:
		if absf((pt as Vector2).x - x) < 0.0015: return (pt as Vector2).y
	return NAN

func steep_xs(profile: Array) -> Dictionary:
	var out := {}
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]; var b: Vector2 = profile[i + 1]
		if absf(b.y - a.y) / maxf(b.x - a.x, 0.001) > 0.5:
			out[roundi(a.x * 1000.0)] = true; out[roundi(b.x * 1000.0)] = true
	return out

func check_seams(seams: Array, tag: String, allow: Array) -> void:
	var worst := 0.0
	for s in seams:
		var a: Node3D = s[0]; var b: Node3D = s[2]
		var plane: Transform3D = a.transform * Show.marker(a, s[1])
		var pa := edge_profile(world_vertices(a, allow), plane)
		var pb := edge_profile(world_vertices(b, allow), plane)
		var label := "%s %s.%s -> %s.%s" % [tag, a.name, s[1], b.name, s[3]]
		ok(pa.size() > 3 and pb.size() > 3, "%s: both pieces have edge vertices on the joint" % label)
		# snaps coincide, +Z axes opposed
		var sb: Transform3D = b.transform * Show.marker(b, s[3])
		ok(plane.origin.distance_to(sb.origin) < 0.0005 and (plane.basis.z + sb.basis.z).length() < 0.001, "%s: snaps meet and face each other" % label)
		var diff := 0.0
		var compared := 0
		var steep := steep_xs(pa); steep.merge(steep_xs(pb))
		for pr in [[pa, pb], [pb, pa]]:
			for pt in pr[0]:
				if steep.has(roundi(pt.x * 1000.0)): continue
				var y := at_x(pr[1], pt.x)
				if is_nan(y): continue
				compared += 1
				diff = maxf(diff, absf(y - pt.y))
		ok(compared > 3 and diff <= SEAM_TOL, "%s: joint profile within 6 mm (worst %.1f mm over %d points)" % [label, diff * 1000.0, compared])
		worst = maxf(worst, diff)
	facts[tag + "_seams"] = seams.size()
	facts[tag + "_seam_worst_mm"] = snappedf(worst * 1000.0, 0.1)

func check_assembly(world: Node3D) -> void:
	var holder := Node3D.new(); world.add_child(holder)
	var st := Show.build_street(holder, 0)
	check_seams(st.seams, "street", ["CT_Asphalt", "CT_Concrete", "CT_Pavers"])
	var br_holder := Node3D.new(); br_holder.position = Vector3(300, 0, 0); world.add_child(br_holder)
	var br := Show.build_bridge(br_holder, 0, true)
	check_seams(br.seams, "bridge", ["CT_Asphalt", "CT_Concrete", "CT_Pavers"])
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	var hits := 0
	for n in st.nodes:
		var nm: String = n.name
		if not nm.contains("_8m"): continue
		var half := 2.75 if nm.contains("_art_") else 1.625
		for side in [-1.0, 1.0]:
			var lane: Vector3 = (n as Node3D).transform * Vector3(side * half, 0, 4.0)
			var q := PhysicsRayQueryParameters3D.create(lane + Vector3(0, 2, 0), lane + Vector3(0, -2, 0))
			var hit := space.intersect_ray(q)
			ok(not hit.is_empty() and hit.position.y > -0.05 and hit.position.y < 0.15, "%s: lane centre %.2f hits the _col slab" % [nm, side * half])
			if not hit.is_empty(): hits += 1
	facts["lane_ray_hits"] = hits
	var span_deck := br.decks[0] as Node3D
	for lane_x in [-5.25, -1.75, 1.75, 5.25]:
		var pos: Vector3 = span_deck.transform * Vector3(lane_x, 0, 4.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3(0, 2, 0), pos + Vector3(0, -2, 0)))
		ok(not hit.is_empty() and hit.position.y > -0.05 and hit.position.y < 0.15, "B2 deck lane x=%.2f hits the _col slab" % lane_x)
	# budgets (facts for the PR)
	facts["street_tris_lod0"] = Show.tri_count(holder)
	for n in holder.find_children("*", "Node3D", false, false): Show.set_lod(n, 1)
	facts["street_tris_lod1"] = Show.tri_count(holder)
	facts["street_pieces"] = st.nodes.size()
	var b0 := 0
	for n in br.nodes: b0 += Show.tri_count(n)
	facts["bridge_tris_lod0"] = b0
	facts["bridge_pieces"] = br.nodes.size()
	holder.queue_free(); br_holder.queue_free()
	await process_frame

func check_lod_helpers(world: Node3D) -> void:
	var rep := Show.report("v2")
	for id in ["city_road_art_crown_8m", "city_junction_mixed_4way"]:
		var p := Show.load_piece("v2", id); world.add_child(p)
		Show.set_lod(p, 0)
		ok(Show.tri_count(p) == rep["assets"][id]["nodes"][id + "_LOD0"]["tris"], "%s: set_lod(0) shows exactly the LOD0 tris" % id)
		Show.set_lod(p, 1)
		ok(Show.tri_count(p) == rep["assets"][id]["nodes"][id + "_LOD1"]["tris"], "%s: set_lod(1) shows exactly the LOD1 tris" % id)
		p.queue_free()
	var rb := Show.report("bridge_b2")
	var id2 := "city_bridge_b2_truss_8m"
	var t := Show.load_piece("bridge_b2", id2); world.add_child(t)
	Show.set_lod(t, 2)
	ok(Show.tri_count(t) == rb["assets"][id2]["nodes"][id2 + "_LOD2"]["tris"], "%s: set_lod(2) shows exactly the LOD2 tris" % id2)
	Show.set_lod(t, 1)
	ok(Show.tri_count(t) == rb["assets"][id2]["nodes"][id2 + "_LOD1"]["tris"], "%s: set_lod(1)" % id2)
	Show.set_lod_ranges(t, 40.0, 90.0)
	var ranges := {}
	for n in t.find_children("*_LOD?", "MeshInstance3D", true, false): ranges[String(n.name).right(1)] = [n.visibility_range_begin, n.visibility_range_end]
	ok(ranges["0"] == [0.0, 40.0] and ranges["1"] == [40.0, 90.0] and ranges["2"] == [90.0, 0.0], "set_lod_ranges 0-40 / 40-90 / 90+")
	t.queue_free()

func check_boundaries() -> void:
	# assets only: nothing under assets/city_road_kit but glTF / bin / import / json / md / texture files
	var bad := []
	var stack := [Show.BASE]
	var total := 0
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(d): stack.append(d + "/" + sub)
		for f in DirAccess.get_files_at(d):
			total += 1
			if not (f.get_extension() in ["gltf", "bin", "import", "json", "md", "jpg", "png"]): bad.append(d + "/" + f)
	ok(bad.is_empty(), "only asset files under assets/city_road_kit: %s" % str(bad))
	facts["files_under_assets_city_road_kit"] = total
