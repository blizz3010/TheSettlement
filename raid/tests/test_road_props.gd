extends SceneTree
## Road R1 roadside props (P2 props + P3 verge dressing, raid/scripts/road_props.gd). Headless:
## - pieces: the P2 / P3 / p3/p2_revisions pieces used import with LOD0 + LOD1; the P3 alpha pieces (crumble, grass)
##   use alpha scissor; the P2 timber rail is not used (the p3/p2_revisions timber is);
## - placement: deterministic; guardrails on the drop-off sides only, chained (module snaps meet) and capped by
##   terminals / end posts; signs at the junctions and POI approaches; delineators on paved curves;
## - road overlap: no prop on a carriageway (the cattle grid is a crossing on the road by design); crumble decals
##   stay within 0.15 m of the asphalt edge;
## - clearance: standing props keep >= 0.3 m outside the carriageway edge (vehicle-width clearance);
## - scene: Relay Ridge builds a "Roadside" node of merged 32 m chunks, no colliders, dressing distance-culled.
const Wild = preload("res://raid/scripts/road_wild.gd")
const Props = preload("res://raid/scripts/road_props.gd")
const Gen = preload("res://raid/scripts/relay_generator.gd")
var failures: Array = []
var checks := 0
var facts := {}

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: failures.append(msg)

func _initialize():
	call_deferred("run")

func run():
	var g = Gen.new()
	var roads := Wild.spec_for("Relay Ridge", g.config)
	var lay := Props.layout(g, roads)
	var pls: Array = lay.placements
	var counts := {}
	for pl in pls: counts[pl.id] = counts.get(pl.id, 0) + 1
	facts["counts"] = counts
	# ---- pieces import
	for id in counts:
		var ps := load(Props.piece_path(id)) as PackedScene
		ok(ps != null, "%s imports (%s)" % [id, Props.piece_path(id)])
		if ps == null: continue
		var inst := ps.instantiate()
		for lv in [0, 1]:
			var mi := inst.find_child("%s_LOD%d" % [id, lv], true, false) as MeshInstance3D
			ok(mi != null and mi.mesh != null, "%s: LOD%d mesh" % [id, lv])
		if String(id).begins_with("r1_edge_crumble") or String(id).begins_with("r1_grass"):
			var scissor := false
			for mi in inst.find_children("*_LOD0", "MeshInstance3D", true, false):
				for si in (mi as MeshInstance3D).mesh.get_surface_count():
					var m := (mi as MeshInstance3D).mesh.surface_get_material(si) as BaseMaterial3D
					if m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: scissor = true
			ok(scissor, "%s: alpha scissor" % id)
		inst.free()
	ok(not Props.piece_path("r1_guardrail_timber_4m").contains("/p2/"), "timber rail is the p3/p2_revisions piece")
	# ---- roles present
	for id in ["r1_guardrail_wbeam_4m", "r1_guardrail_terminal_4m", "r1_guardrail_timber_4m", "r1_guardrail_timber_endpost",
			"r1_cattle_grid_6m4", "r1_sign_warn_junction", "r1_sign_yield", "r1_sign_timber_post",
			"r1_delineator_post", "r1_gravel_scatter_strip_4m", "r1_grass_edge_4m"]:
		ok(counts.get(id, 0) > 0, "%s is placed (%d)" % [id, counts.get(id, 0)])
	# ---- culvert dropped (it stood on open grass); cattle grid v2 on D2 only, pitched to the road
	ok(counts.get("r1_culvert_headwall", 0) == 0 and not pls.any(func(pl): return pl.role == "culvert"), "no culvert headwalls (dropped: no ditch or road over them)")
	ok(counts.get("r1_cattle_grid_6m4", 0) == 1 and counts.get("r1_cattle_grid", 0) == 0, "one 6 m D2 cattle grid; the 4.6 m P2 grid is not placed (kept for D1)")
	for pl in pls:
		if pl.id != "r1_cattle_grid_6m4": continue
		ok(pl.road == "d2_east" and pl.mode == "rigid", "grid is a rigid piece on d2_east")
		var pla: Array = pl.plane
		var slope := sqrt(float(pla[1]) * float(pla[1]) + float(pla[2]) * float(pla[2]))
		ok(pla.size() == 3 and slope < 0.15, "grid pitched to the road plane: slope %.3f along %.3f across" % [slope, pla[2]])
		ok(is_equal_approx(pl.lift, Props.CATTLE_GRID_RAISE) and Props.CATTLE_GRID_RAISE < Props.CATTLE_GRID_RAISE_RUTTED, "raised %.1f cm on the flat fades (%.1f cm would be needed on rutted D2)" % [Props.CATTLE_GRID_RAISE * 100.0, Props.CATTLE_GRID_RAISE_RUTTED * 100.0])
		facts["grid"] = {"slope_along": snappedf(pla[1], 0.0001), "slope_across": snappedf(pla[2], 0.0001), "raise_m": pl.lift}
	var dl := Wild.dirt_layout(g, roads)
	var gsite: Dictionary = dl.grid_sites[0] if dl.grid_sites.size() == 1 else {}
	ok(not gsite.is_empty(), "one grid site in the dirt layout")
	if not gsite.is_empty():
		var fades := []
		for pl in dl.placements:
			if pl.road == gsite.road and pl.id == "r1_dirt_d2_fade_4m": fades.append(pl)
		var before := fades.filter(func(pl): return is_equal_approx(pl.s0, gsite.s - 4.0) and pl.dir > 0.0)
		var after := fades.filter(func(pl): return is_equal_approx(pl.s0, gsite.s + Wild.GRID_LEN + 4.0) and pl.dir < 0.0)
		ok(before.size() == 1 and after.size() == 1, "a D2 fade on each side of the grid (flat ends at s=%.0f and %.0f)" % [gsite.s, gsite.s + Wild.GRID_LEN])
		var under := 0
		for pl in dl.placements:
			if pl.road == gsite.road and pl.mode == "run" and pl.s0 + 3.99 > gsite.s and pl.s0 < gsite.s + Wild.GRID_LEN - 0.01 and pl.id != "r1_dirt_d2_fade_4m": under += 1
		ok(under == 0, "no dirt run piece under the grid's 4 m")
	var gsrc := Props._src({}, "r1_cattle_grid_6m4")
	var gt0 := 0; var gt1 := 0
	for sf in gsrc.get(0, []): gt0 += (sf[0][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	for sf in gsrc.get(1, []): gt1 += (sf[0][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	ok(gt0 == 8440 and gt1 == 3316, "r1_cattle_grid_6m4 tris LOD0 %d / LOD1 %d (Artie: 8,440 / 3,316)" % [gt0, gt1])
	facts["grid_tris"] = [gt0, gt1]
	var crumble := 0
	for id in counts:
		if String(id).begins_with("r1_edge_crumble"): crumble += counts[id]
	ok(crumble > 0, "edge crumble decals placed (%d)" % crumble)
	# ---- guardrails: on drop-off sides, chained and capped
	var rails := {}   # "road|side" -> [placements sorted by s0]
	for pl in pls:
		if pl.role in ["rail", "rail_end"]:
			var k := "%s|%d" % [pl.road, int(pl.side)]
			if not rails.has(k): rails[k] = []
			rails[k].append(pl)
	ok(rails.size() >= 2, "guardrail runs on >= 2 road sides (%d)" % rails.size())
	for k in rails:
		var run: Array = rails[k]
		run.sort_custom(func(a, b):
			var ka := float(a.s0) - (4.0 if float(a.dir) < 0.0 else 0.0)   # a backwards cap starts 4 m before its s0
			var kb := float(b.s0) - (4.0 if float(b.dir) < 0.0 else 0.0)
			return ka < kb)
		var paved: bool = String(k).begins_with("spine") or String(k).begins_with("spawn_link")
		var capname := "r1_guardrail_terminal_4m" if paved else "r1_guardrail_timber_endpost"
		ok(run[0].id == capname and float(run[0].dir) < 0.0, "%s: run starts with a %s laid backwards (%s dir %s)" % [k, capname, run[0].id, run[0].dir])
		ok(run[-1].id == capname and float(run[-1].dir) > 0.0, "%s: run ends with a %s (%s dir %s)" % [k, capname, run[-1].id, run[-1].dir])
		for q in range(1, run.size() - 1):
			var gap: float = float(run[q].s0) - float(run[q - 1].s0)
			ok(absf(gap - 4.0) < 0.01 or (q == 1 and absf(gap) < 0.01), "%s: modules chain every 4 m (gap %.2f at %d)" % [k, gap, q])
		# drop-off check: the side drops >= RAIL_DROP somewhere along the run
		var parts: PackedStringArray = String(k).split("|")
		var side := float(parts[1])
		var v: PackedFloat64Array = lay.analysis[parts[0]].drops[side]
		var best := -INF
		for i in range(int(run[0].s0), mini(v.size(), int(run[-1].s0) + 5)): best = maxf(best, v[i])
		ok(best >= Props.RAIL_DROP, "%s: the side is a drop-off (max drop %.2f m >= %.2f)" % [k, best, Props.RAIL_DROP])
		facts["rail_" + k] = {"pieces": run.size(), "s": [run[0].s0, run[-1].s0], "max_drop_m": snappedf(best, 0.01)}
	# ---- signs at junctions / POIs
	var poi_posts := {}
	for pl in pls:
		if pl.role == "sign_poi": poi_posts[pl.poi] = true
	ok(poi_posts.size() == Props.POIS.size(), "a timber pointer post at every POI approach (%d / %d)" % [poi_posts.size(), Props.POIS.size()])
	var near_j := 0
	for pl in pls:
		if pl.id == "r1_sign_warn_junction" or pl.id == "r1_sign_yield":
			var w := Props.world_of(pl, lay.lines, 0.0, 0.0)
			for j in [Vector2(-90, 100), Vector2(-120, 18), Vector2(-8, 20)]:
				if w.distance_to(j) < 45.0: near_j += 1; break
	ok(near_j >= 6, "junction signs within 45 m of the spawn junction, the T and the Y (%d)" % near_j)
	# ---- texture imports: every R1 texture is VRAM-compressed with mipmaps (the perf pass: 78 MB lossless no-mip -> ~19 MB)
	var tdir := "res://assets/city_road_kit/textures/"
	var n_tex := 0; var bad_tex := []
	for f in DirAccess.get_files_at(tdir):
		if not f.ends_with(".import"): continue
		var cf := ConfigFile.new()
		if cf.load(tdir + f) != OK: bad_tex.append(f); continue
		n_tex += 1
		var mode := int(cf.get_value("params", "compress/mode", -1)); var mips := bool(cf.get_value("params", "mipmaps/generate", false))
		var nrm := int(cf.get_value("params", "compress/normal_map", 0))
		if mode != 2 or not mips or (f.contains("_normal.") and nrm != 1): bad_tex.append(f)
	ok(n_tex >= 45 and bad_tex.is_empty(), "all %d kit textures import VRAM-compressed with mipmaps (normals as normal maps): bad %s" % [n_tex, bad_tex])
	# ---- validators
	var val := Props.validate(g, roads, lay)
	ok(val.ok, "placement validators: %s" % [val.failures.slice(0, 5)])
	ok(val.deterministic, "layout deterministic")
	facts["validate"] = {"placements": val.placements, "worst_overlap_m": val.worst_overlap_m, "min_standing_clearance_m": val.min_standing_clearance_m,
		"min_standing_clearance_id": val.min_standing_clearance_id}
	# ---- scene
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	ok(scene.is_raid_ready(), "Relay Ridge reaches ready with roadside props")
	var rs: Node3D = scene.get_node_or_null("Roadside")
	ok(rs != null, "scene has a Roadside node")
	var rep: Dictionary = scene.build_result.get("roadside", {})
	if rs != null:
		await process_frame
		ok(rs.get_node_or_null("PropPieces") == null, "source prop pieces freed after merge")
		var mis := rs.find_children("*", "MeshInstance3D", true, false)
		ok(mis.size() > 0 and mis.size() == rep.get("chunks", -1), "Roadside holds merged chunks only (%d)" % mis.size())
		# dressing: per-kind LOD0 range and cull, no shadow receive (the perf pass); structure never culled
		for grp in ["crumble", "gravel", "grass"]:
			var n0 := 0; var n1 := 0; var recv := 0
			for m in mis:
				var mi := m as MeshInstance3D
				if mi.get_meta("group", "") != grp: continue
				if is_equal_approx(mi.visibility_range_end, Props.DRESS_LOD0[grp]): n0 += 1
				if is_equal_approx(mi.visibility_range_end, Props.DRESS_CULL[grp]): n1 += 1
				for si in mi.mesh.get_surface_count():
					var bm := mi.mesh.surface_get_material(si) as BaseMaterial3D
					if bm != null and not bm.disable_receive_shadows: recv += 1
			ok(n0 > 0 and n1 > 0 and Props.DRESS_LOD0[grp] < Props.DRESS_CULL[grp], "%s: LOD0 to %.0f m (%d chunks), culled at %.0f m (%d LOD1 chunks)" % [grp, Props.DRESS_LOD0[grp], n0, Props.DRESS_CULL[grp], n1])
			ok(recv == 0, "%s: no shadow receive on any surface" % grp)
		var st_open := 0
		for m in mis:
			if (m as MeshInstance3D).get_meta("group", "") == "structure" and (m as MeshInstance3D).visibility_range_end == 0.0: st_open += 1
		ok(st_open > 0, "structure (rails, signs, grid) is never culled (%d open-ended chunks)" % st_open)
		ok(rs.find_children("*", "CollisionShape3D", true, false).is_empty(), "visual only: no prop colliders")
		ok(rep.get("props", 0) == pls.size(), "every placement built (%s / %d)" % [rep.get("props", 0), pls.size()])
	facts["scene"] = rep
	print("ROAD_PROPS_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	for f in failures: print("FAIL ", f)
	quit(0 if failures.is_empty() else 1)
