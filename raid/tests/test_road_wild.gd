extends SceneTree
## Road plan R1 PR1: the paved spine on Relay Ridge (raid/scripts/road_wild.gd). Headless, no rendering:
## - spec: vehicle-width (kit 2 x 3.22 m) paved roads; the spine runs extraction 0 -> extraction 1 and the spawn link
##   joins it; every leg lies on an existing trail segment (config.routes()), so foliage/terrain are unchanged;
## - centreline: fillets >= 15 m and unclamped, no U-turns, 1 m resampling, both ends trimmed off the pads;
## - clearance: road edges keep off the POI footprints and no tree trunk / rock stands on the carriageway;
## - ribbon: every LOD0 vertex sits LIFT.. above the exact terrain triangle (no sinking, no floating);
## - scene: relay_ridge builds "Roads" with merged chunks only (pieces freed), every road surface non-casting, one
##   surface per material per 32 m cell, two LOD ranges; Cinder Basin gets no roads; the build is deterministic;
## - validator: report-only fields present and stable between runs.
const Wild = preload("res://raid/scripts/road_wild.gd")
const Gen = preload("res://raid/scripts/relay_generator.gd")
var failures: Array = []
var checks := 0
var facts := {}

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: failures.append(msg)

func _initialize():
	call_deferred("run")

func seg_dist(p: Vector2, poly: Array) -> float:
	var best := INF
	for i in poly.size() - 1: best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[i + 1])))
	return best

func on_route(a: Vector2, b: Vector2, routes: Array) -> bool:
	for r in routes:
		for i in r.size() - 1:
			var s: Vector2 = r[i]; var e: Vector2 = r[i + 1]
			if (a.is_equal_approx(s) and b.is_equal_approx(e)) or (a.is_equal_approx(e) and b.is_equal_approx(s)): return true
			# a sub-segment of a trail segment also counts
			if Geometry2D.get_closest_point_to_segment(a, s, e).distance_to(a) < 0.01 and Geometry2D.get_closest_point_to_segment(b, s, e).distance_to(b) < 0.01: return true
	return false

func run():
	var gen = Gen.new()
	var cfg = gen.config
	var roads := Wild.spec_for("Relay Ridge", cfg)
	# ---- spec
	ok(roads.size() == 2, "two R1 PR1 roads (spine + spawn link), got %d" % roads.size())
	ok(Wild.spec_for("Cinder Basin", cfg).is_empty(), "no roads on Cinder Basin yet")
	var spine: Dictionary = roads[0]; var link: Dictionary = roads[1]
	ok(spine.id == "spine" and (spine.points[0] as Vector2).is_equal_approx(cfg.EXTRACTS[0]) and (spine.points[-1] as Vector2).is_equal_approx(cfg.EXTRACTS[1]), "spine runs extraction 0 -> extraction 1")
	ok((link.points[0] as Vector2).is_equal_approx(cfg.SPAWN) and Wild.junctions_for("Relay Ridge").any(func(j): return (j as Vector2).is_equal_approx(link.points[-1])), "spawn link joins spawn to a spine junction")
	ok(spine.points.has(link.points[-1]), "the junction lies on the spine")
	for r in roads:
		ok(r.class == "paved" and is_equal_approx(r.width, 6.44), "%s: paved, kit vehicle width 6.44 m" % r.id)
		for i in r.points.size() - 1:
			ok(on_route(r.points[i], r.points[i + 1], gen.routes), "%s leg %d lies on an existing trail segment" % [r.id, i])
	# ---- centreline
	var lines := {}
	for r in roads:
		var cl := Wild.centreline(r)
		lines[r.id] = cl.points
		ok(cl.corners.size() == r.points.size() - 2, "%s: one fillet per interior vertex" % r.id)
		for c in cl.corners:
			ok(c.radius >= 15.0 - 0.01 and not c.clamped, "%s: fillet at %s >= 15 m, unclamped" % [r.id, c.at])
			ok(c.turn_deg < 150.0, "%s: no U-turn at %s (%.1f deg)" % [r.id, c.at, c.turn_deg])
		var pts: Array = cl.points
		var worst_step := 0.0
		for k in pts.size() - 1: worst_step = maxf(worst_step, (pts[k] as Vector2).distance_to(pts[k + 1]))
		ok(worst_step <= 1.05, "%s: centreline resampled at <= 1 m (%.2f)" % [r.id, worst_step])
		var turn_max := 0.0
		for k in range(1, pts.size() - 1):
			var d1: Vector2 = pts[k] - pts[k - 1]; var d2: Vector2 = pts[k + 1] - pts[k]
			if d1.length() > 0.2 and d2.length() > 0.2: turn_max = maxf(turn_max, absf(d1.angle_to(d2)))
		ok(rad_to_deg(turn_max) < 8.0, "%s: no kink over 8 deg between 1 m samples (%.1f)" % [r.id, rad_to_deg(turn_max)])
		ok((pts[0] as Vector2).distance_to(r.points[0]) >= r.trim[0] - 0.1, "%s: start trimmed off the pad" % r.id)
		facts[r.id + "_length_m"] = pts.size() - 1
	# ---- clearance
	var all_pts: Array = lines.spine + lines.spawn_link
	var min_fp := INF
	for p in all_pts:
		for poi in gen.pois:
			var d: Vector2 = (p as Vector2) - (poi.at as Vector2)
			min_fp = minf(min_fp, maxf(absf(d.x) - 7.0, absf(d.y) - 6.0) - 3.22)
	ok(min_fp >= 2.0, "road edges keep >= 2 m off every POI footprint (%.2f)" % min_fp)
	facts["min_footprint_gap_m"] = snappedf(min_fp, 0.01)
	for kind in ["tree", "rock", "shrub", "grass"]:
		var worst := INF
		for pl in gen.placements(kind):
			var q := Vector2(pl.position.x, pl.position.z)
			worst = minf(worst, minf(seg_dist(q, lines.spine), seg_dist(q, lines.spawn_link)) - 3.22)
		ok(worst >= 0.5 - 0.0, "no %s within 0.5 m of a road edge (closest %.2f m)" % [kind, worst])
		facts["min_%s_clearance_m" % kind] = snappedf(worst, 0.01)
	# ---- pieces / ribbon heights
	var holder := Node3D.new(); root.add_child(holder)
	var built := Wild.build_pieces(holder, gen, roads, Wild.junctions_for("Relay Ridge"), Wild.kit_materials())
	ok(built.pieces.size() > 40, "8 m pieces built (%d)" % built.pieces.size())
	var lo := INF; var hi := -INF; var n := 0
	for piece in built.pieces:
		var mi := (piece as Node3D).get_node("road_LOD0") as MeshInstance3D
		ok(mi != null and (piece as Node3D).get_node_or_null("road_LOD1") != null, "%s: LOD0 + LOD1" % piece.name)
		var arr := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v in verts:
			var w: Vector3 = (piece as Node3D).position + v
			var dh := w.y - Wild.mesh_height(gen, Vector2(w.x, w.z))
			lo = minf(lo, dh); hi = maxf(hi, dh); n += 1
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		ok(nrm.size() > 0 and nrm[0].y > 0.5, "%s: asphalt faces up" % piece.name)
	ok(lo >= 0.03, "no LOD0 asphalt vertex below terrain + 3 cm (min %.3f)" % lo)
	ok(hi <= 0.2, "no LOD0 asphalt vertex above terrain + 20 cm (max %.3f)" % hi)
	facts["lod0_height_over_terrain"] = [snappedf(lo, 0.001), snappedf(hi, 0.001)]
	var holder2 := Node3D.new()
	var built2 := Wild.build_pieces(holder2, gen, roads, Wild.junctions_for("Relay Ridge"), Wild.kit_materials())
	ok(built2.tris_lod0 == built.tris_lod0 and built2.pieces.size() == built.pieces.size(), "pieces deterministic")
	holder2.free()
	holder.queue_free()
	# ---- validator
	var v1 := Wild.validate(gen, roads); var v2 := Wild.validate(Gen.new(), roads)
	ok(JSON.stringify(v1) == JSON.stringify(v2), "validator deterministic")
	for id in ["spine", "spawn_link"]:
		for f in ["length_m", "corners", "uturns", "clamped_fillets", "max_long_grade", "max_cross_grade", "pct_over_12", "pct_over_6", "min_footprint_gap_m"]:
			ok(v1.has(id) and v1[id].has(f), "validator %s.%s present" % [id, f])
	facts["validation"] = {"spine": {"max_long_grade": v1.spine.max_long_grade, "pct_over_12": v1.spine.pct_over_12}, "spawn_link": {"max_long_grade": v1.spawn_link.max_long_grade}}
	# ---- report-only trail layout validator (plan §2.2: Relay 7 routes 1,725 m, 4 U-turns; Cinder 0)
	var lay := Wild.validate_layout(gen)
	ok(lay.routes.size() == 7 and absf(lay.total_length_m - 1725.0) < 3.0, "layout: 7 Relay routes, ~1,725 m (%.1f)" % lay.total_length_m)
	ok(lay.uturns.size() == 4, "layout: lists the 4 Relay U-turns (%d)" % lay.uturns.size())
	ok(lay.corners_ge_45 == 17, "layout: 17 Relay corners >= 45 deg (%d)" % lay.corners_ge_45)
	var cin = load("res://raid/scripts/cinder_generator.gd").new()
	var lay_c := Wild.validate_layout(cin)
	ok(lay_c.uturns.is_empty() and lay_c.routes.size() == 7, "layout: Cinder has 7 routes and no U-turns")
	ok(not gen.road_clear.is_empty() and cin.road_clear.is_empty(), "prop clearance grid on Relay only")
	ok(JSON.stringify(lay) == JSON.stringify(Wild.validate_layout(Gen.new())), "layout report deterministic")
	facts["layout"] = {"relay_uturns": lay.uturns.map(func(u): return u.turn_deg), "relay_max_corridor_grade": lay.max_corridor_grade, "relay_pct_corridor_over_12": lay.pct_corridor_over_12, "cinder_max_corridor_grade": lay_c.max_corridor_grade, "cinder_pct_corridor_over_12": lay_c.pct_corridor_over_12}
	# ---- scene
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 90000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	ok(scene.is_raid_ready(), "Relay Ridge still reaches ready with roads")
	var rep: Dictionary = scene.build_result.get("roads", {})
	var rn: Node3D = scene.get_node_or_null("Roads")
	ok(rn != null and rep.get("roads", 0) == 2, "scene has a Roads node with 2 roads")
	if rn != null:
		await process_frame
		ok(rn.get_node_or_null("RoadPieces") == null, "source pieces freed after merge")
		var mis := rn.find_children("*", "MeshInstance3D", true, false)
		var surf := 0; var casting := 0; var ranges := {}
		for m in mis:
			if (m as MeshInstance3D).visibility_range_begin == 0.0: surf += (m as MeshInstance3D).mesh.get_surface_count()
			if (m as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: casting += 1
			ranges[(m as MeshInstance3D).visibility_range_begin] = true
		ok(casting == 0, "no road chunk casts shadows (%d casting)" % casting)
		ok(surf == rep.surfaces_after and surf < rep.surfaces_before / 3, "merged: %d LOD0 surfaces (from %d)" % [surf, rep.surfaces_before])
		ok(ranges.size() == 2, "two LOD visibility ranges")
		ok(rn.find_children("*", "CollisionShape3D", true, false).is_empty(), "visual only: no road colliders in PR1")
		facts["scene"] = {"chunks": rep.chunks, "surfaces_before": rep.surfaces_before, "surfaces_after": rep.surfaces_after, "pieces": rep.pieces, "tris_lod0": rep.tris_lod0}
	scene.queue_free()
	await process_frame
	var cinder = load("res://raid/cinder_basin.tscn").instantiate(); root.add_child(cinder)
	deadline = Time.get_ticks_msec() + 90000
	while not cinder.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	ok(cinder.get_node_or_null("Roads") == null, "Cinder Basin builds no Roads node")
	cinder.queue_free()
	await process_frame
	print("ROAD_WILD_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	for f in failures: print("FAIL ", f)
	quit(0 if failures.is_empty() else 1)
