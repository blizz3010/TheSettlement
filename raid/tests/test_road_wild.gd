extends SceneTree
## Road plan R1: the paved spine on Relay Ridge (raid/scripts/road_wild.gd), PR 1 + the grading PR + the dirt PR. Headless:
## - spec: vehicle-width (kit 2 x 3.22 m) paved roads; the spine runs extraction 0 -> extraction 1 and the spawn link
##   joins it; every leg lies on an existing trail segment (config.routes());
## - grading (asserted): both roads <= 12% over 4 m on the exact terrain triangles, flat across, on the shipped seed and
##   the matrix seeds; the terrain follows the graded profile on the centreline, pads are not regraded, terrain away
##   from the corridors is unchanged, no cliffs (< 0.7, the trail limit) and modest earthworks;
## - layout (asserted): no trail U-turns, every off-pad corner fits a fillet >= 12 m (plan RQ7);
## - centreline: fillets >= 15 m and unclamped, no U-turns, 1 m resampling, both ends trimmed off the pads;
## - clearance: road edges keep off the POI footprints and no tree trunk / rock stands on the carriageway;
## - ribbon: every LOD0 vertex sits LIFT.. above the exact terrain triangle (no sinking, no floating);
## - scene: relay_ridge builds "Roads" with merged chunks only (pieces freed), every road surface non-casting, one
##   surface per material per 32 m cell, two LOD ranges; the build is deterministic; Relay is never Cinder-skinned (the
##   Cinder Basin roads have their own test, test_cinder_roads);
## - validators: fields present, `ok` flags, stable between runs.
## - dirt PR: Artie's 14 r1_roadside pieces import (LOD0 + LOD1, vertex-colour CT_* materials, one StaticBody3D
##   collider each but the skirt, snaps where the README puts them); the D2 / D1 roads reach the medium / small POI
##   pads and join the spine (T) and each other (Y); every piece snap meets its neighbour's (< 1 cm), only the 5 road
##   ends are free; draped vertices sit exactly at mesh_height + y + lift (rut floors over the terrain); the dirt
##   roads pass the same 12% / R >= 12 m validators on the shipped and matrix seeds; only the dirt pieces' stones
##   (CT_Concrete) cast shadows; the generator's height cache returns bit-identical heights.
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
	ok(roads.size() == 5, "R1 roads: spine + spawn link + d2_east + d2_relay + d1_weather, got %d" % roads.size())
	var paved: Array = roads.filter(func(r): return r.class == "paved")
	var dirt: Array = roads.filter(func(r): return r.class == "dirt")
	ok(paved.size() == 2 and dirt.size() == 3 and roads[0].id == "spine", "2 paved + 3 dirt roads, spine first")
	ok(Wild.map_of(roads) == "Relay Ridge" and not roads.any(func(r): return r.has("map")), "Relay roads carry no map tag (Cinder's do: test_cinder_roads)")
	var spine: Dictionary = roads[0]; var link: Dictionary = roads[1]
	ok(spine.id == "spine" and (spine.points[0] as Vector2).is_equal_approx(cfg.EXTRACTS[0]) and (spine.points[-1] as Vector2).is_equal_approx(cfg.EXTRACTS[1]), "spine runs extraction 0 -> extraction 1")
	ok((link.points[0] as Vector2).is_equal_approx(cfg.SPAWN) and Wild.junctions_for("Relay Ridge", roads).any(func(j): return (j as Vector2).is_equal_approx(link.points[-1])), "spawn link joins spawn to a spine junction")
	ok(spine.points.has(link.points[-1]), "the junction lies on the spine")
	for r in paved:
		ok(r.class == "paved" and is_equal_approx(r.width, 6.44), "%s: paved, kit vehicle width 6.44 m" % r.id)
		for i in r.points.size() - 1:
			ok(on_route(r.points[i], r.points[i + 1], gen.routes), "%s leg %d lies on an existing trail segment" % [r.id, i])
	# ---- road-mark atlas rows (kit tools/road_layout.json, 2048 x 1024): solid_white y 622-654, dashed_white y 660-692
	ok(Wild.EDGE_V[0] >= 622.0 / 1024.0 and Wild.EDGE_V[1] <= 654.0 / 1024.0, "edge lines sample the solid_white rows, not the drain grates")
	ok(Wild.DASH_V[0] >= 660.0 / 1024.0 - 0.001 and Wild.DASH_V[1] <= 692.0 / 1024.0 + 0.001, "centre dash samples the dashed_white rows")
	# ---- centreline
	var lines := {}
	for r in roads:
		var cl := Wild.centreline(r)
		lines[r.id] = cl.points
		if r.class == "paved": ok(cl.corners.size() == r.points.size() - 2, "%s: one fillet per interior vertex" % r.id)
		var rmin := 15.0 if r.class == "paved" else Wild.MIN_TURN_RADIUS
		for c in cl.corners:
			ok(c.radius >= rmin - 0.01 and not c.clamped, "%s: fillet at %s >= %.0f m, unclamped" % [r.id, c.at, rmin])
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
	var min_fp := INF
	for r in roads:
		for p in lines[r.id]:
			for poi in gen.pois:
				var d: Vector2 = (p as Vector2) - (poi.at as Vector2)
				min_fp = minf(min_fp, maxf(absf(d.x) - 7.0, absf(d.y) - 6.0) - r.width * 0.5)
	ok(min_fp >= 2.0, "road edges keep >= 2 m off every POI footprint (%.2f)" % min_fp)
	facts["min_footprint_gap_m"] = snappedf(min_fp, 0.01)
	var d2e: Dictionary = roads[2]
	for kind in ["tree", "rock", "shrub", "grass"]:
		var worst := INF; var worst_dirt := INF
		for pl in gen.placements(kind):
			var q := Vector2(pl.position.x, pl.position.z)
			worst = minf(worst, minf(seg_dist(q, lines.spine), seg_dist(q, lines.spawn_link)) - 3.22)
			for r in dirt: worst_dirt = minf(worst_dirt, seg_dist(q, lines[r.id]) - float(r.clear_half))
			worst_dirt = minf(worst_dirt, q.distance_to(d2e.disc.at) - Wild.TURN_R)
		ok(worst >= 0.5 - 0.0, "no %s within 0.5 m of a road edge (closest %.2f m)" % [kind, worst])
		ok(worst_dirt >= 0.5, "no %s within 0.5 m of a dirt corridor / the turnaround (closest %.2f m)" % [kind, worst_dirt])
		facts["min_%s_clearance_m" % kind] = snappedf(worst, 0.01)
		facts["min_%s_dirt_clearance_m" % kind] = snappedf(worst_dirt, 0.01)
	# ---- pieces / ribbon heights
	var holder := Node3D.new(); root.add_child(holder)
	var built := Wild.build_pieces(holder, gen, roads, Wild.junctions_for("Relay Ridge", roads), Wild.kit_materials())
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
	var built2 := Wild.build_pieces(holder2, gen, roads, Wild.junctions_for("Relay Ridge", roads), Wild.kit_materials())
	ok(built2.tris_lod0 == built.tris_lod0 and built2.pieces.size() == built.pieces.size(), "pieces deterministic")
	holder2.free()
	holder.queue_free()
	# ---- dirt PR: the imported pieces
	var ids := ["r1_dirt_d2_4m", "r1_dirt_d2_4m_b", "r1_dirt_d2_4m_c", "r1_dirt_d2_fade_4m", "r1_dirt_d1_4m", "r1_dirt_d1_4m_b",
		"r1_dirt_d1_fade_4m", "r1_gravel_shoulder_4m", "r1_edge_skirt_4m", "r1_dirt_to_paved_8m", "r1_passing_bay_d1_12m",
		"r1_pad_turnaround_24m", "r1_junction_paved_dirt_t", "r1_junction_dirt_y"]
	var mats_ok := ["CT_Dirt_Relay", "CT_Gravel", "CT_VergeGrass", "CT_Concrete", "CT_Asphalt", "CT_RoadMark"]
	var piece_facts := {}
	for id in ids:
		var ps := load(Wild.DIRT_DIR + id + ".gltf") as PackedScene
		ok(ps != null, "%s imports" % id)
		if ps == null: continue
		var inst := ps.instantiate()
		var tri := [0, 0]
		var mat_bad := []
		for lv in [0, 1]:
			var mi := inst.find_child("%s_LOD%d" % [id, lv], true, false) as MeshInstance3D
			ok(mi != null and mi.mesh != null, "%s: LOD%d mesh" % [id, lv])
			if mi == null: continue
			for si in mi.mesh.get_surface_count():
				tri[lv] += mi.mesh.surface_get_array_index_len(si) / 3
				var m := mi.mesh.surface_get_material(si) as BaseMaterial3D
				if m == null or not mats_ok.has(m.resource_name) or not m.vertex_color_use_as_albedo or m.albedo_texture == null or not m.albedo_texture.resource_path.begins_with("res://assets/city_road_kit/textures/"): mat_bad.append(m.resource_name if m else "null")
				ok(mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_COLOR] != null, "%s: LOD%d surface %d carries vertex colour" % [id, lv, si])
		ok(mat_bad.is_empty(), "%s: CT_* materials, vertex colour as albedo, kit texture folder (%s)" % [id, mat_bad])
		ok(tri[1] > 0 and tri[1] <= tri[0] * 0.25, "%s: LOD1 %d tris <= 25%% of LOD0 %d" % [id, tri[1], tri[0]])
		var bodies := inst.find_children("*", "StaticBody3D", true, false)
		if id == "r1_edge_skirt_4m":
			ok(bodies.is_empty(), "skirt: no collider (README)")
		else:
			var shapes := 0
			for b in bodies:
				for cs in (b as Node).find_children("*", "CollisionShape3D", true, false): if (cs as CollisionShape3D).shape != null: shapes += 1
			ok(bodies.size() == 1 and shapes >= 1, "%s: one StaticBody3D collider with a shape (%d bodies, %d shapes)" % [id, bodies.size(), shapes])
		inst.free()
		piece_facts[id] = tri
	facts["pieces"] = piece_facts
	# snaps where the README / the layout expect them
	var runlen := {"r1_dirt_to_paved_8m": 8.0, "r1_passing_bay_d1_12m": 12.0}
	for id in ids:
		var sn := Wild.piece_snaps(id)
		if id == "r1_junction_paved_dirt_t":
			ok(sn.get("snap_east", Vector3.INF).is_equal_approx(Vector3(Wild.T_ARM, 0, 0)) and sn.get("snap_west", Vector3.INF).is_equal_approx(Vector3(-Wild.T_ARM, 0, 0)) and sn.get("snap_south", Vector3.INF).is_equal_approx(Vector3(0, 0, -Wild.T_ARM)), "T snaps at +-5.25 m E / W and 5.25 m S")
		elif id == "r1_junction_dirt_y":
			var ne: Vector3 = sn.get("snap_ne", Vector3.ZERO); var nw: Vector3 = sn.get("snap_nw", Vector3.ZERO)
			var bne := Wild.y_branch(Vector2(0, 1), 1.0) * Wild.Y_ARM; var bnw := Wild.y_branch(Vector2(0, 1), -1.0) * Wild.Y_ARM
			ok(sn.get("snap_south", Vector3.INF).is_equal_approx(Vector3(0, 0, -Wild.Y_STEM)), "Y stem snap 6 m S")
			ok(Vector2(ne.x, ne.z).distance_to(bne) < 0.01 and Vector2(nw.x, nw.z).distance_to(bnw) < 0.01, "Y arms 9 m out at +-32 deg = y_branch() (%s / %s)" % [ne, nw])
		elif id == "r1_pad_turnaround_24m":
			ok(sn.get("snap_entry", Vector3.INF).is_equal_approx(Vector3(0, 0, -Wild.TURN_R)), "turnaround entry snap 12 m S of the centre")
		else:
			var L: float = runlen.get(id, 4.0)
			ok(sn.get("snap_start", Vector3.INF).is_equal_approx(Vector3.ZERO) and sn.get("snap_end", Vector3.INF).is_equal_approx(Vector3(0, 0, L)), "%s: snap_start at 0, snap_end at %.0f m" % [id, L])
	# the network: D2 to the medium POIs (relay, bunker), D1 to a small one (weather), joined to the spine and each other
	var poi_at := {}
	for poi in gen.pois: poi_at[poi.id] = poi
	var reach := func(r: Dictionary, pid: String) -> bool:
		return (lines[r.id] as Array).any(func(c): return (c as Vector2).distance_to(poi_at[pid].at) <= poi_at[pid].radius + 4.0)
	ok(reach.call(roads[3], "relay") and reach.call(d2e, "bunker"), "D2 reaches the Relay Tower (spur) and the Research Annex (r 21 POIs)")
	ok(reach.call(roads[4], "weather") and roads[4].kind == "d1", "D1 track reaches the Weather Station pad")
	ok(seg_dist(d2e.end.at, lines.spine) < 0.01 and d2e.end.kind == "t", "d2_east ends on the spine at a T")
	ok(seg_dist(roads[3].points[-1], lines.d2_east) < 1.0 and roads[3].end.kind == "y", "d2_relay ends at d2_east's Y")
	var lay_d := Wild.dirt_layout(gen, roads)
	var seams := Wild.dirt_seams(lay_d)
	ok(seams.max_gap_m < 0.01 and seams.pairs.size() >= 100, "every dirt piece snap meets its neighbour: %d snaps paired, worst %.4f m" % [seams.pairs.size(), seams.max_gap_m])
	ok(seams.free.size() == 5, "only the 5 road ends are free snaps (relay pad, weather pad, E0 pad x2, the ribbon end): %s" % [seams.free])
	var ribbon_start: Vector2 = lines.spine[Wild.PAVED_END]
	ok(seams.free.any(func(f): return f.piece == "r1_dirt_to_paved_8m" and (f.at as Vector2).distance_to(ribbon_start) < 0.01), "the transition's asphalt end meets the spine ribbon's first row")
	var used := {}
	for pl in lay_d.placements: used[pl.id] = used.get(pl.id, 0) + 1
	ok(ids.all(func(id): return used.has(id)), "all 14 P1 pieces are used (%s)" % [used])
	ok(JSON.stringify(lay_d.placements) == JSON.stringify(Wild.dirt_layout(Gen.new(), roads).placements), "dirt layout deterministic")
	var stretch := [INF, -INF]
	for pl in lay_d.placements:
		if pl.mode == "run": stretch = [minf(stretch[0], pl.k), maxf(stretch[1], pl.k)]
	ok(stretch[0] > 0.9 and stretch[1] < 1.1, "runs stretched by <= 10%% to fill gaps (%.3f .. %.3f)" % stretch)
	facts["dirt_layout"] = {"placements": lay_d.placements.size(), "counts": used, "stretch": [snappedf(stretch[0], 0.001), snappedf(stretch[1], 0.001)], "seam_pairs": seams.pairs.size(), "seam_max_m": seams.max_gap_m}
	# draping: every vertex at mesh_height + its own y + lift; rut floors stay over the terrain
	var dh := Node3D.new(); root.add_child(dh)
	var cache := {}
	var drape_err := 0.0; var floor_min := INF
	for pi in lay_d.placements.size():
		var pl: Dictionary = lay_d.placements[pi]
		if not (pl.id in ["r1_dirt_d2_4m", "r1_dirt_d1_4m_b", "r1_junction_paved_dirt_t", "r1_pad_turnaround_24m", "r1_junction_dirt_y", "r1_passing_bay_d1_12m"]): continue
		var src: Dictionary = Wild._piece_src(cache, pl.id)
		var pc: Node3D = Wild._drape(dh, gen, src, pl, lay_d.lines, "chk_%d" % pi)
		var a: Array = src[0][0][0]
		var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var V2: PackedVector3Array = (pc.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, V.size(), 7):
			var w: Vector3 = pc.position + V2[i]
			var fr: Array = Wild._frame(pl, lay_d.lines, V[i].x, V[i].z)
			drape_err = maxf(drape_err, absf(w.y - (Wild.mesh_height(gen, fr[3]) + V[i].y + Wild._lift(pl, V[i].z))) + (fr[0] as Vector2).distance_to(Vector2(w.x, w.z)))
			if String(pl.id).begins_with("r1_dirt") and V[i].y > -0.105: floor_min = minf(floor_min, w.y - Wild.mesh_height(gen, Vector2(w.x, w.z)))
	dh.queue_free()
	ok(drape_err < 0.002, "draped vertices at mesh_height + y + lift (worst %.4f m)" % drape_err)
	ok(floor_min > 0.0, "dirt rut floors stay over the terrain (lowest %.3f m)" % floor_min)
	facts["dirt_drape"] = {"err_m": snappedf(drape_err, 0.0001), "rut_floor_min_m": snappedf(floor_min, 0.001)}
	# height cache: bit-identical to the uncached heights
	Gen.height_cache = false
	var raw = Gen.new()
	Gen.height_cache = true
	var same := true
	for q in [Vector2(-120, 18), Vector2(-8, 20), Vector2(100, -56), Vector2(-62, -72), Vector2(0.5, 3.25), Vector2(-144, 140), Vector2(17, -33)]:
		for dq in [Vector2.ZERO, Vector2(1, 0), Vector2(0.37, -1.6)]:
			if gen.height_at(q + dq) != raw.height_at(q + dq) or gen.pad_height_at(q + dq) != raw.pad_height_at(q + dq): same = false
	ok(same and gen._hc_w > 0 and raw._hc_w == 0, "height cache returns bit-identical heights")
	# ---- validator
	var v1 := Wild.validate(gen, roads); var v2 := Wild.validate(Gen.new(), roads)
	ok(JSON.stringify(v1) == JSON.stringify(v2), "validator deterministic")
	for id in ["spine", "spawn_link", "d2_east", "d2_relay", "d1_weather"]:
		for f in ["length_m", "corners", "uturns", "clamped_fillets", "min_radius_m", "max_long_grade", "max_cross_grade", "pct_over_12", "pct_over_6", "min_footprint_gap_m", "ok", "failures"]:
			ok(v1.has(id) and v1[id].has(f), "validator %s.%s present" % [id, f])
	facts["validation"] = {"spine": {"max_long_grade": v1.spine.max_long_grade, "pct_over_12": v1.spine.pct_over_12}, "spawn_link": {"max_long_grade": v1.spawn_link.max_long_grade}}
	# ---- trail layout validator (asserted since the grading PR: no U-turns, every off-pad corner fits >= 12 m)
	var lay := Wild.validate_layout(gen)
	ok(lay.ok, "layout validator passes: %s" % [lay.failures])
	ok(lay.routes.size() == 11 and absf(lay.total_length_m - 1786.5) < 3.0, "layout: 11 Relay routes, ~1,786 m (%.1f)" % lay.total_length_m)
	ok(lay.uturns.is_empty(), "layout: no Relay U-turns (%d)" % lay.uturns.size())
	ok(lay.min_fit_radius_m >= Wild.MIN_TURN_RADIUS and Wild.MIN_TURN_RADIUS == 12.0, "layout: every off-pad corner fits R >= 12 m (%.1f)" % lay.min_fit_radius_m)
	var cin = load("res://raid/scripts/cinder_generator.gd").new()
	var lay_c := Wild.validate_layout(cin)
	ok(lay_c.uturns.is_empty() and lay_c.routes.size() == 7, "layout: Cinder has 7 routes and no U-turns")
	ok(not gen.road_clear.is_empty() and not cin.road_clear.is_empty(), "prop clearance grid on Relay and Cinder (cinder roads PR)")
	ok(not gen.road_grade.is_empty() and not cin.road_grade.is_empty(), "road grading on Relay and Cinder (cinder roads PR)")
	ok(JSON.stringify(lay) == JSON.stringify(Wild.validate_layout(Gen.new())), "layout report deterministic")
	facts["layout"] = {"relay_uturns": lay.uturns.size(), "relay_min_fit_radius_m": lay.min_fit_radius_m, "relay_corners_ge_45": lay.corners_ge_45, "relay_trail_max_corridor_grade": lay.max_corridor_grade, "relay_trail_pct_corridor_over_12": lay.pct_corridor_over_12, "cinder_max_corridor_grade": lay_c.max_corridor_grade}
	# ---- grading: roads <= 12%, corridor follows the profile, pads untouched, shoulders blend back, no cliffs
	var val := Wild.validate(gen, roads)
	ok(val.ok, "road validator passes on the shipped seed: %s" % [roads.map(func(r): return val[r.id].failures)])
	for id in ["spine", "spawn_link"]:
		ok(val[id].max_long_grade <= Wild.GRADE_LIMIT and val[id].pct_over_12 == 0.0, "%s: max grade %.3f <= 0.12 over 4 m" % [id, val[id].max_long_grade])
		ok(val[id].max_cross_grade <= 0.04, "%s: graded flat across (cross %.3f)" % [id, val[id].max_cross_grade])
	ok(val.spine.min_radius_m >= 15.0 and val.spine.uturns == 0, "spine: fillets R >= 15 m, no U-turn")
	for r in dirt:
		var vd: Dictionary = val[r.id]
		ok(vd.ok and vd.max_long_grade <= Wild.GRADE_LIMIT and vd.pct_over_12 == 0.0, "%s: dirt road max grade %.3f <= 0.12 over 4 m" % [r.id, vd.max_long_grade])
		ok(vd.uturns == 0 and vd.clamped_fillets == 0 and (vd.min_radius_m == null or vd.min_radius_m >= Wild.MIN_TURN_RADIUS), "%s: fillets R >= 12 m unclamped, no U-turn (%s)" % [r.id, vd.min_radius_m])
		ok(vd.max_cross_grade <= 0.1, "%s: cross grade %.3f <= 0.10 (junction blends included)" % [r.id, vd.max_cross_grade])
		facts["validation"][r.id] = {"max_long_grade": vd.max_long_grade, "max_cross_grade": vd.max_cross_grade, "min_radius_m": vd.min_radius_m, "length_m": vd.length_m}
	var plan: Dictionary = gen.road_grade
	var worst_off := 0.0; var worst_cut := 0.0; var cut_at := ""
	var blends: Array = Wild.junctions_for("Relay Ridge", roads) + [d2e.y.at, d2e.disc.at]
	for rd in plan.roads:
		var cl: Array = lines[rd.id]
		for i in cl.size():
			# junction blends (both profiles meet within a few cm of grade) and pad guards are excluded
			var near_j := blends.any(func(j): return (cl[i] as Vector2).distance_to(j) < 14.0)
			var near_pad: bool = plan.guards.any(func(gd): return (cl[i] as Vector2).distance_to(gd.at) < gd.outer)
			# the lookup keeps the profile every LOOKUP_STEP m, linearly between
			var i0 := mini(i / Wild.LOOKUP_STEP, rd.f.size() - 2)
			var span := mini(Wild.LOOKUP_STEP, cl.size() - 1 - i0 * Wild.LOOKUP_STEP)
			var expect := lerpf(rd.f[i0], rd.f[i0 + 1], clampf(float(i - i0 * Wild.LOOKUP_STEP) / maxf(1, span), 0.0, 1.0))
			if not near_j and not near_pad: worst_off = maxf(worst_off, absf(gen.height_at(cl[i]) - expect))
			if absf(rd.profile[i] - rd.h0[i]) > worst_cut: worst_cut = absf(rd.profile[i] - rd.h0[i]); cut_at = "%s %s" % [rd.id, cl[i]]
		var slope := 0.0
		for i in range(1, rd.profile.size()): slope = maxf(slope, absf(rd.profile[i] - rd.profile[i - 1]) / maxf(0.01, rd.s[i] - rd.s[i - 1]))
		ok(slope <= Wild.GRADE_TARGET + 1e-4, "%s: graded profile slope %.4f <= %.2f" % [rd.id, slope, Wild.GRADE_TARGET])
	ok(worst_off < 0.06, "terrain on the centreline follows the graded profile (worst %.3f m)" % worst_off)
	ok(worst_cut <= 3.5, "earthworks stay modest: max cut / fill %.2f m at %s (<= 3.5; the D2 crosses the ridge)" % [worst_cut, cut_at])
	facts["grading"] = {"max_cut_fill_m": snappedf(worst_cut, 0.01), "max_cut_fill_at": cut_at, "centreline_vs_profile_m": snappedf(worst_off, 0.001), "spine_max_grade": val.spine.max_long_grade, "spawn_link_max_grade": val.spawn_link.max_long_grade}
	var pads_kept := true; var far_kept := true; var tri_worst := 0.0; var nan := false
	for gd in plan.guards:
		for k in 16:
			for rr in [0.0, 0.5, 0.98]:
				var q: Vector2 = gd.at + Vector2.from_angle(TAU * k / 16.0) * gd.inner * rr
				if gen.height_at(q) != gen.pad_height_at(q): pads_kept = false
	ok(pads_kept, "POI pads (inside r - 2 m) and spawn / extraction cores (inside 6 m) are not regraded")
	var touched := 0
	for z in range(-146, 146, 2):
		for x in range(-146, 146, 2):
			var p := Vector2(x + 0.5, z + 0.5)
			var hg: float = gen.height_at(p); var hp: float = gen.pad_height_at(p)
			if not is_finite(hg): nan = true
			if hg != hp: touched += 1
			if plan.cells.has(Vector2i(floori(p.x / Wild.LOOKUP_CELL), floori(p.y / Wild.LOOKUP_CELL))):
				tri_worst = maxf(tri_worst, gen.triangle_grade_at(p))
			else:
				if hg != hp: far_kept = false
	ok(not nan, "graded terrain finite everywhere")
	ok(far_kept, "terrain away from the road corridors is unchanged")
	ok(tri_worst < 0.7, "no cliffs: steepest terrain triangle near the roads %.3f < 0.7 (trail limit)" % tri_worst)
	facts["grading"]["touched_area_m2"] = touched * 4; facts["grading"]["steepest_triangle_near_roads"] = snappedf(tri_worst, 0.001)
	# matrix seeds: grading holds on every safe fixture and the sparse high-amplitude one
	for sd in [0, 1, 241108, 2147483647, 42]:
		var mcfg = load("res://raid/scripts/relay_config.gd").new(); mcfg.map_seed = sd
		if sd == 42: mcfg.terrain_amplitude = 12.0
		var vm := Wild.validate(Gen.new(mcfg), roads)
		ok(vm.ok, "seed %d: roads graded to <= 12%% (%s)" % [sd, roads.map(func(r): return "%s %.3f %s" % [r.id, vm[r.id].max_long_grade, vm[r.id].failures])])
	ok(JSON.stringify(Gen.new().road_grade.roads.map(func(r): return r.f)) == JSON.stringify(plan.roads.map(func(r): return r.f)), "grading plan deterministic")
	# ---- scene
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 90000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	ok(scene.is_raid_ready(), "Relay Ridge still reaches ready with roads")
	var rep: Dictionary = scene.build_result.get("roads", {})
	var rn: Node3D = scene.get_node_or_null("Roads")
	ok(rn != null and rep.get("roads", 0) == 5, "scene has a Roads node with 5 roads")
	if rn != null:
		await process_frame
		ok(rn.get_node_or_null("RoadPieces") == null, "source pieces freed after merge")
		var mis := rn.find_children("*", "MeshInstance3D", true, false)
		var surf := 0; var casting := 0; var ranges := {}; var flat_casting := 0
		for m in mis:
			if (m as MeshInstance3D).visibility_range_begin == 0.0: surf += (m as MeshInstance3D).mesh.get_surface_count()
			if (m as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casting += 1
				for si in (m as MeshInstance3D).mesh.get_surface_count():
					if (m as MeshInstance3D).mesh.surface_get_material(si).resource_name != "CT_Concrete": flat_casting += 1
			ranges[(m as MeshInstance3D).visibility_range_begin] = true
		ok(flat_casting == 0 and casting > 0, "only the dirt pieces' stones (CT_Concrete) cast shadows: %d casting chunks, %d flat surfaces casting" % [casting, flat_casting])
		ok(rep.dirt.pieces == Wild.dirt_layout(gen, roads).placements.size() and rep.dirt.tris_lod0 > 0, "scene: every dirt placement built (%d)" % rep.dirt.pieces)
		ok(surf == rep.surfaces_after and surf < rep.surfaces_before / 3, "merged: %d LOD0 surfaces (from %d)" % [surf, rep.surfaces_before])
		ok(ranges.size() == 2, "two LOD visibility ranges")
		ok(rep.get("skinned_surfaces", -1) == 0, "Relay Ridge roads are not Cinder-skinned")
		var ash := 0
		for p in Wild.dirt_layout(gen, roads).placements: if String(p.id).begins_with("r1_ash_drift"): ash += 1
		ok(ash == 0, "no Cinder ash cards on Relay Ridge")
		ok(rn.find_children("*", "CollisionShape3D", true, false).is_empty(), "visual only: no road colliders in PR1")
		facts["scene"] = {"chunks": rep.chunks, "surfaces_before": rep.surfaces_before, "surfaces_after": rep.surfaces_after, "pieces": rep.pieces, "tris_lod0": rep.tris_lod0, "ribbon_tris_lod0": rep.ribbon_tris_lod0, "dirt": rep.dirt, "casting_chunks": casting}
	scene.queue_free()
	await process_frame
	print("ROAD_WILD_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	for f in failures: print("FAIL ", f)
	quit(0 if failures.is_empty() else 1)
