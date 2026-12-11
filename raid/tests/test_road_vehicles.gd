extends SceneTree
## Road R1 parked vehicles and roadside wrecks (raid/scripts/road_vehicles.gd, road_vehicle_sites.gd). Headless:
## - assets: the five glTFs import with LOD0/1/2, a hidden collider body, their markers; the pickup / buggy share ONE
##   SV_Atlas (and the wrecks one SW_Atlas): the same three CompressedTexture2D files, not embedded copies; the atlases are
##   VRAM-compressed with mipmaps; brake / reverse lights ship off; wreck materials are single-sided (CULL_BACK, Artie's single-sided set); tri counts match the hand-off;
## - sites: deterministic; the pickup stands on the D2 turnaround pad, the buggy in the D1 passing bay, three wrecks on the
##   D2 / D1 roadsides; validators: clearance off the carriageway, no overlap with roads / props / pads / each other,
##   grounding (wheels on the fitted plane, wrecks within 0.3 m of the ground, rotated about Y only), foliage reserved;
##   the validators also reject synthetic bad sites (on the road, on a rail, floating on a slope);
## - scene: Relay Ridge builds a "ParkedVehicles" node with colliders, LOD ranges 15 / 50 m (RV.LOD_RANGES), nothing past FAR_HIDE (140 m).
const Wild = preload("res://raid/scripts/road_wild.gd")
const Props = preload("res://raid/scripts/road_props.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
const RV = preload("res://raid/scripts/road_vehicles.gd")
const Gen = preload("res://raid/scripts/relay_generator.gd")
var failures: Array = []
var checks := 0
var facts := {}

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: failures.append(msg)

func _initialize():
	call_deferred("run")

func _tris(mi: MeshInstance3D) -> int:
	var t := 0
	for s in mi.mesh.get_surface_count(): t += mi.mesh.surface_get_array_index_len(s) / 3
	return t

func _lod_tris(inst: Node, kind: String, lv: int) -> int:
	var t := 0
	for mi in inst.find_children("*_LOD%d" % lv, "MeshInstance3D", true, false): t += _tris(mi)
	return t

func _import_param(path: String, key: String) -> String:
	var f := FileAccess.open(path + ".import", FileAccess.READ)
	if f == null: return ""
	for line in f.get_as_text().split("\n"):
		if line.begins_with(key + "="): return line.substr(key.length() + 1)
	return ""

func run():
	var g = Gen.new()
	var roads := Wild.spec_for("Relay Ridge", g.config)
	# ---- assets
	var want_tris := {"settlement_pickup": [28748, 7272, 864], "settlement_buggy": [23996, 7616, 332],
		"settlement_wreck_stripped": [19724, 4765, 1071], "settlement_wreck_burnt": [28058, 5125, 1024], "settlement_wreck_rolled": [30241, 5299, 1051]}   # single-sided set incl. the LOD2 hole-closing pass
	var atlas := {}
	for kind in RV.PATHS:
		var ps := load(RV.PATHS[kind]) as PackedScene
		ok(ps != null, "%s imports" % kind)
		if ps == null: continue
		var inst := ps.instantiate()
		for lv in 3:
			var mi := inst.find_child("%s_LOD%d" % [kind, lv], true, false) as MeshInstance3D
			ok(mi != null and mi.mesh != null, "%s: body LOD%d mesh" % [kind, lv])
			ok(_lod_tris(inst, kind, lv) == want_tris[kind][lv], "%s: LOD%d tris %d (hand-off %d)" % [kind, lv, _lod_tris(inst, kind, lv), want_tris[kind][lv]])
		ok(_lod_tris(inst, kind, 1) < _lod_tris(inst, kind, 0) and _lod_tris(inst, kind, 2) < _lod_tris(inst, kind, 1), "%s: LOD tris strictly decrease" % kind)
		var body := inst.find_child("StaticBody3D", true, false) as StaticBody3D
		ok(body != null and body.find_children("*", "CollisionShape3D", true, false).size() == 1, "%s: one collider body (the hidden _col)" % kind)
		if body != null:
			var cs := body.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
			ok(cs.shape is ConcavePolygonShape3D and (cs.shape as ConcavePolygonShape3D).get_faces().size() == 72, "%s: collider is 24 triangles" % kind)
			var box := AABB()
			for v in (cs.shape as ConcavePolygonShape3D).get_faces(): box = box.expand(v)
			ok(box.position.y >= -0.01, "%s: collider never below y = 0 (%.3f)" % [kind, box.position.y])
		if RV.PATHS[kind].contains("wreck"):
			var n_mat := 0; var n_back := 0; var split_names := []
			for lv in 3:
				var lm := inst.find_child("%s_LOD%d" % [kind, lv], true, false) as MeshInstance3D
				if lm == null: continue
				for si in lm.mesh.get_surface_count():
					var wm := lm.mesh.surface_get_material(si) as BaseMaterial3D
					if wm == null: continue
					n_mat += 1
					if wm.cull_mode == BaseMaterial3D.CULL_BACK: n_back += 1
					if String(wm.resource_name).ends_with("_culled"): split_names.append(wm.resource_name)
			ok(n_mat > 0 and n_back == n_mat and split_names.is_empty(), "%s: every LOD material back-face culled, no split surfaces (%d / %d)" % [kind, n_back, n_mat])
		if RV.PATHS[kind].contains("wreck"):
			ok(inst.find_child("mk_nose", true, false) != null and inst.find_child("mk_tail", true, false) != null, "%s: mk_nose / mk_tail" % kind)
			ok(inst.find_children("*_LOD0", "MeshInstance3D", true, false).size() == 1, "%s: one merged mesh per LOD" % kind)
		else:
			for mk in ["mk_wheel_fl", "mk_wheel_fr", "mk_wheel_rl", "mk_wheel_rr", "mk_driver_seat", "mk_cam_chase"]:
				ok(inst.find_child(mk, true, false) != null, "%s: %s" % [kind, mk])
			for w in ["fl", "fr", "rl", "rr"]:
				for lv in 3: ok(inst.find_child("%s_wheel_%s_LOD%d" % [kind, w, lv], true, false) != null, "%s: wheel_%s LOD%d" % [kind, w, lv])
			var wh: Array = RV.WHEELS[kind]
			for i in 4:
				var mk := inst.find_child(["mk_wheel_fl", "mk_wheel_fr", "mk_wheel_rl", "mk_wheel_rr"][i], true, false) as Node3D
				ok(Vector2(mk.position.x, mk.position.z).distance_to(wh[i]) < 0.02, "%s: WHEELS[%d] matches mk_wheel" % [kind, i])
		# materials: one shared atlas, VRAM compressed
		var rolled_lights := {}
		for mi in inst.find_children("*_LOD0", "MeshInstance3D", true, false):
			for s in (mi as MeshInstance3D).mesh.get_surface_count():
				var mat := (mi as MeshInstance3D).mesh.surface_get_material(s) as BaseMaterial3D
				if mat == null: continue
				if mat.resource_name.ends_with("_Atlas"):
					atlas[kind] = [mat.albedo_texture.resource_path, mat.normal_texture.resource_path, mat.roughness_texture.resource_path]
					ok(mat.albedo_texture is CompressedTexture2D, "%s: atlas albedo is a compressed texture file" % kind)
				if mat.resource_name in ["VEH_Brake", "VEH_Reverse"]:
					ok(not mat.emission_enabled or mat.emission_energy_multiplier <= 0.001 or mat.emission == Color.BLACK, "%s: %s ships off" % [kind, mat.resource_name])
					rolled_lights[mat.resource_name] = true
		if not kind.contains("wreck"): ok(rolled_lights.has("VEH_Brake") and rolled_lights.has("VEH_Reverse"), "%s: brake and reverse lights present" % kind)
		inst.free()
	ok(atlas.get("settlement_pickup", []) == atlas.get("settlement_buggy", ["x"]) and not atlas.get("settlement_pickup", []).is_empty(), "pickup and buggy share ONE atlas (%s)" % str(atlas.get("settlement_pickup")))
	ok(atlas.get("settlement_wreck_stripped", []) == atlas.get("settlement_wreck_burnt", ["x"]) and atlas.get("settlement_wreck_burnt", []) == atlas.get("settlement_wreck_rolled", ["y"]), "the three wrecks share ONE atlas")
	for tex in ["sv_atlas_base", "sv_atlas_normal", "sv_atlas_orm", "sw_atlas_base", "sw_atlas_normal", "sw_atlas_orm"]:
		var path := RV.DIR + "textures/%s.jpg" % tex
		ok(_import_param(path, "compress/mode") == "2", "%s: VRAM compressed" % tex)
		ok(_import_param(path, "mipmaps/generate") == "true", "%s: mipmaps" % tex)
		ok(_import_param(path, "compress/normal_map") == ("1" if tex.ends_with("normal") else "0"), "%s: normal-map flag" % tex)
	for kind in RV.PATHS: ok(_import_param(RV.PATHS[kind], "meshes/generate_lods") == "false", "%s: auto mesh LOD off (the LODs are the hand-off's own)" % kind)
	# no embedded atlas left in the glTFs: the three images are uris into the shared textures folder
	for kind in RV.PATHS:
		var txt := FileAccess.get_file_as_string(RV.PATHS[kind])
		var js = JSON.parse_string(txt)
		var imgs: Array = js.get("images", [])
		ok(imgs.size() == 3, "%s: three atlas images" % kind)
		for im in imgs: ok(im.has("uri") and not im.has("bufferView") and String(im.uri).contains("textures/"), "%s: image %s is external" % [kind, im.get("name", "?")])
	# ---- sites
	var lines := {}
	for r in roads: lines[r.id] = Wild._line(r)
	var ss := Sites.sites(roads, lines)
	var names := []
	var by := {}
	for s in ss: names.append(s.name); by[s.name] = s
	ok(ss.size() == 5, "five sites (pickup, buggy, three wrecks)")
	ok(by.has("parked_pickup_d2_turnaround") and by.has("parked_buggy_d1_bay"), "pickup at the D2 turnaround, buggy at the D1 bay")
	var kinds := {}
	for s in ss: kinds[s.kind] = kinds.get(s.kind, 0) + 1
	ok(kinds.get("settlement_wreck_stripped", 0) == 1 and kinds.get("settlement_wreck_burnt", 0) == 1 and kinds.get("settlement_wreck_rolled", 0) == 1, "one of each wreck")
	var on_d1 := 0; var on_d2 := 0
	for s in ss:
		if s.role == "wreck":
			if s.road == "d1_weather": on_d1 += 1
			if s.road == "d2_east": on_d2 += 1
	ok(on_d1 >= 1 and on_d2 >= 1, "wrecks on both D2 (%d) and D1 (%d)" % [on_d2, on_d1])
	var lay := Props.layout(g, roads)
	var rep := RV.validate(g, roads, lay)
	for f in rep.failures: failures.append("validate: " + String(f))
	ok(rep.ok and rep.count == 5, "validate: %d sites, %d failures" % [rep.count, rep.failures.size()])
	ok(rep.deterministic, "sites deterministic")
	facts["validate"] = rep.sites
	# per-metric asserts (the brief's clearance / overlap / grounding)
	for n in rep.sites:
		var m: Dictionary = rep.sites[n]
		if String(n).begins_with("wreck_"):
			ok(m.min_edge_gap_m >= RV.WRECK_EDGE_GAP, "%s: %.2f m off the carriageway edge (>= %.1f)" % [n, m.min_edge_gap_m, RV.WRECK_EDGE_GAP])
			ok(m.float_m <= RV.WRECK_FLOAT_MAX and m.sink_m <= RV.WRECK_FLOAT_MAX, "%s: float %.2f / sink %.2f m" % [n, m.float_m, m.sink_m])
			ok(m.slope_deg <= RV.WRECK_SLOPE_MAX_DEG, "%s: slope %.1f deg" % [n, m.slope_deg])
		else:
			ok(m.wheel_err_m <= RV.VEHICLE_WHEEL_ERR, "%s: wheels within %.3f m of the plane" % [n, m.wheel_err_m])
			ok(m.tilt_deg <= RV.VEHICLE_TILT_MAX_DEG, "%s: tilt %.2f deg" % [n, m.tilt_deg])
		ok(m.min_prop_gap_m >= RV.PROP_GAP, "%s: %.1f m from the nearest rail / sign / grid (%s)" % [n, m.min_prop_gap_m, m.min_prop_id])
		ok(m.dressing_overlaps == 0, "%s: no dressing under it" % n)
	# the whole layout still validates (the dressing now skips the sites)
	var pv := Props.validate(g, roads, lay)
	ok(pv.ok, "road props validate with the sites (%s)" % str(pv.failures.slice(0, 3)))
	# foliage: every site's centre is reserved for the generator
	for s in ss: ok(g.reserved(s.pos), "%s: centre reserved (no trees / rocks)" % s.name)
	# rotation about Y only for the wrecks
	for s in ss:
		var tf := RV.place(g, s)
		if s.role == "wreck":
			ok(tf.basis.y.is_equal_approx(Vector3.UP) and tf.basis.orthonormalized().is_equal_approx(tf.basis), "%s: wreck rotated about Y only" % s.name)
		else:
			ok(tf.basis.orthonormalized().is_equal_approx(tf.basis) and tf.basis.determinant() > 0.99, "%s: proper rotation" % s.name)
	# ---- the validators reject bad sites
	var h := {}
	var sample: Dictionary = by["wreck_stripped_d2_east"].duplicate()
	var d2: Dictionary = {}
	for r in roads:
		if r.id == "d2_east": d2 = r
	var others := []
	var bad := sample.duplicate(); bad.pos = (lines["d2_east"].P as PackedVector2Array)[60]
	var rb := RV.check_site(g, roads, lines, lay, bad, others)
	ok(not rb.fails.is_empty() and rb.m.min_edge_gap_m < 0.0, "a wreck on the D2 carriageway is rejected (%s)" % str(rb.fails.slice(0, 1)))
	var near := sample.duplicate(); near.pos = Wild._line(d2).P[70] + (Wild._line(d2).T[70] as Vector2).orthogonal() * 4.2
	var rn := RV.check_site(g, roads, lines, lay, near, others)
	ok(rn.fails.any(func(f): return String(f).contains("carriageway edge")), "a wreck 1.2 m off the carriageway edge is rejected")
	var rail_pos := Vector2.ZERO; var have_rail := false
	for pl in lay.placements:
		if pl.role == "rail": rail_pos = Props.world_of(pl, lay.lines, 0.0, 2.0); have_rail = true; break
	if have_rail:
		var on_rail := sample.duplicate(); on_rail.pos = rail_pos; on_rail.road = "d2_east"
		var rr := RV.check_site(g, roads, lines, lay, on_rail, others)
		ok(rr.fails.any(func(f): return String(f).contains("guardrail") or String(f).contains("rail")), "a wreck on a guardrail is rejected")
	var steep := sample.duplicate(); steep.pos = Vector2(-20.0, 60.0)   # the ridge flank
	var best_slope := 0.0
	for xz in [Vector2(-20, 60), Vector2(10, -20), Vector2(40, 30), Vector2(-60, 40), Vector2(20, 60)]:
		steep.pos = xz
		var rs := RV.check_site(g, roads, lines, lay, steep, others)
		best_slope = maxf(best_slope, rs.m.get("slope_deg", 0.0))
	ok(best_slope > RV.WRECK_SLOPE_MAX_DEG, "some natural slope exceeds the wreck limit (%.1f deg), so the slope check can fail" % best_slope)
	var sp: Dictionary = by["parked_pickup_d2_turnaround"].duplicate(); sp.pos = d2.disc.at + Vector2(11.5, 0.0)
	var rp := RV.check_site(g, roads, lines, lay, sp, others)
	ok(rp.fails.any(func(f): return String(f).contains("pad")), "a pickup hanging off the pad rim is rejected")
	# the earlier pickup spot (40 deg on the south-east rim) stood on the authored trail crossing the pad: the seed matrix caught it
	var old_pk: Dictionary = by["parked_pickup_d2_turnaround"].duplicate()
	var oa := deg_to_rad(40.0); var orad := Vector2(cos(oa), sin(oa))
	old_pk.pos = d2.disc.at + orad * Sites.PICKUP_RADIUS; old_pk.yaw = atan2(-orad.y, orad.x)
	var ro := RV.check_site(g, roads, lines, lay, old_pk, others)
	ok(ro.fails.any(func(f): return String(f).contains("authored trail")), "the old pickup spot on the trail across the pad is rejected (%s)" % str(ro.fails.slice(0, 1)))
	ok(by["parked_pickup_d2_turnaround"].has("pos") and float(RV.validate(g, roads).sites["parked_pickup_d2_turnaround"].get("min_trail_gap_m", 0.0)) >= RV.TRAIL_GAP, "the parked pickup clears every authored trail corridor")
	var sb: Dictionary = by["parked_buggy_d1_bay"].duplicate(); sb.pos += Vector2(1.5, 1.5)
	var rbb := RV.check_site(g, roads, lines, lay, sb, others)
	ok(not rbb.fails.is_empty(), "a buggy moved out of the bay is rejected")
	# the footprint radii used for the foliage reservation cover the real LOD0 hulls
	for kind in Sites.RADIUS:
		var far := 0.0
		for p in RV.hull_of(kind): far = maxf(far, p.length())
		ok(far <= Sites.RADIUS[kind], "%s: reserved radius %.1f covers the footprint (%.2f m)" % [kind, Sites.RADIUS[kind], far])
	# ---- scene
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	ok(scene.is_raid_ready(), "Relay Ridge reaches ready with the parked vehicles")
	var pv_node: Node3D = scene.get_node_or_null("ParkedVehicles")
	ok(pv_node != null, "scene has a ParkedVehicles node")
	var vrep: Dictionary = scene.build_result.get("vehicles", {})
	if pv_node != null:
		await process_frame
		ok(pv_node.get_child_count() >= 5 and vrep.get("vehicles", 0) == pv_node.get_child_count(), "five vehicle roots built (%d)" % pv_node.get_child_count())
		var ground_ok := true
		for s in ss:
			var n := pv_node.get_node_or_null(String(s.name)) as Node3D
			ok(n != null, "%s built" % s.name)
			if n == null: continue
			ok(n.find_children("*", "CollisionShape3D", true, false).size() == 1, "%s: collider kept" % s.name)
			var tf := RV.place(g, s)
			ok(n.transform.origin.is_equal_approx(tf.origin), "%s: at the validated spot" % s.name)
			var lods := {}
			for mi in n.find_children("*_LOD?", "MeshInstance3D", true, false): lods[String((mi as Node).name).right(1)] = mi
			if s.role == "wreck":
				for lv in 3:
					ok(lods.has(str(lv)), "%s: LOD%d node" % [s.name, lv])
				var px := n.find_child("%s_shadow" % s.kind, true, false) as MeshInstance3D
				ok(px != null and px.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and px.visibility_range_begin == 0.0 and px.visibility_range_end == RV.LOD_RANGES[0] and px.mesh == (lods["1"] as MeshInstance3D).mesh, "%s: LOD1 shadows-only proxy under 15 m" % s.name)
				ok(lods.has("0") and (lods["0"] as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: LOD0 casts no shadow (the proxy does)" % s.name)
				if lods.has("0"): ok((lods["0"] as GeometryInstance3D).visibility_range_end == RV.LOD_RANGES[0] and (lods["0"] as GeometryInstance3D).visibility_range_begin == 0.0, "%s: LOD0 under 15 m" % s.name)
				if lods.has("1"): ok((lods["1"] as GeometryInstance3D).visibility_range_begin == RV.LOD_RANGES[0] and (lods["1"] as GeometryInstance3D).visibility_range_end == RV.LOD_RANGES[1], "%s: LOD1 15 to 50 m" % s.name)
				if lods.has("2"): ok((lods["2"] as GeometryInstance3D).visibility_range_begin == RV.LOD_RANGES[1] and (lods["2"] as GeometryInstance3D).visibility_range_end == RV.FAR_HIDE, "%s: LOD2 50 m to %.0f m" % [s.name, RV.FAR_HIDE])
				# single-sided Relay wrecks (Artie): every material of every LOD is back-face culled; the #58 two-sided split / mask is retired
				var n_mat := 0; var n_back := 0; var n_split := 0
				for lv in 3:
					if not lods.has(str(lv)): continue
					var wm := lods[str(lv)] as MeshInstance3D
					for si in wm.mesh.get_surface_count():
						var bm := wm.mesh.surface_get_material(si) as BaseMaterial3D
						if bm == null: continue
						n_mat += 1
						if bm.cull_mode == BaseMaterial3D.CULL_BACK: n_back += 1
						if String(bm.resource_name).ends_with("_culled"): n_split += 1
				ok(n_mat > 0 and n_back == n_mat and n_split == 0, "%s: every LOD material back-face culled, no two-sided split (%d / %d materials)" % [s.name, n_back, n_mat])
		# the merged vehicle chunks: three levels, the same ranges, shared atlas, no per-leaf meshes left
		var chunks := pv_node.find_children("road_chunk_*", "MeshInstance3D", false, false)
		var by_lv := {}
		for c in chunks:
			var ci := c as MeshInstance3D
			var nm := String(ci.get_meta("site", ""))
			if not by_lv.has(nm): by_lv[nm] = {}
			by_lv[nm][ci.visibility_range_begin] = ci.visibility_range_end
		for nm in ["parked_pickup_d2_turnaround", "parked_buggy_d1_bay"]:
			ok(by_lv.has(nm) and by_lv[nm].size() == 3, "%s: merged chunks at 3 LOD levels (%s)" % [nm, str(by_lv.get(nm))])
			if by_lv.has(nm):
				ok(by_lv[nm].get(0.0, -1.0) == RV.LOD_RANGES[0] and by_lv[nm].get(RV.LOD_RANGES[0], -1.0) == RV.LOD_RANGES[1] and by_lv[nm].get(RV.LOD_RANGES[1], -1.0) == RV.FAR_HIDE, "%s: ranges 0-15 / 15-50 / 50-%.0f" % [nm, RV.FAR_HIDE])
			var proxies := 0; var l0_cast := 0
			for c in chunks:
				var ci2 := c as MeshInstance3D
				if not ci2.get_meta("shadow_proxy", false) and String(ci2.get_meta("site", "")) == nm and ci2.visibility_range_begin == 0.0 and ci2.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: l0_cast += 1
			for c in pv_node.find_children("*_shadow", "MeshInstance3D", false, false):
				if String(c.get_meta("site", "")) == nm and (c as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and (c as MeshInstance3D).visibility_range_end == RV.LOD_RANGES[0]: proxies += 1
			ok(proxies == 1 and l0_cast == 0, "%s: LOD0 chunk casts no shadow, one LOD1 shadows-only proxy (%d, %d)" % [nm, proxies, l0_cast])
			var nroot := pv_node.get_node_or_null(nm)
			ok(nroot != null and nroot.find_children("*_LOD?", "MeshInstance3D", true, false).is_empty(), "%s: leaf meshes retired after the merge" % nm)
		ok(vrep.get("tris_lod0", 0) > 0 and vrep.get("tris_lod1", 0) < vrep.get("tris_lod0", 0), "tri report: LOD0 %s > LOD1 %s" % [vrep.get("tris_lod0"), vrep.get("tris_lod1")])
	facts["scene"] = vrep
	print("ROAD_VEHICLES_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	for f in failures: print("FAIL ", f)
	quit(0 if failures.is_empty() else 1)
