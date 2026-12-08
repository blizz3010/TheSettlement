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
			"r1_culvert_headwall", "r1_cattle_grid", "r1_sign_warn_junction", "r1_sign_yield", "r1_sign_timber_post",
			"r1_delineator_post", "r1_gravel_scatter_strip_4m", "r1_grass_edge_4m"]:
		ok(counts.get(id, 0) > 0, "%s is placed (%d)" % [id, counts.get(id, 0)])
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
		var at_cull := 0
		for m in mis:
			if is_equal_approx((m as MeshInstance3D).visibility_range_end, Props.DRESS_CULL): at_cull += 1
		ok(Props.DRESS_CULL > 0.0 and at_cull > 0, "verge dressing is distance-culled at %.0f m (%d LOD1 chunks end there)" % [Props.DRESS_CULL, at_cull])
		ok(rs.find_children("*", "CollisionShape3D", true, false).is_empty(), "visual only: no prop colliders")
		ok(rep.get("props", 0) == pls.size(), "every placement built (%s / %d)" % [rep.get("props", 0), pls.size()])
	facts["scene"] = rep
	print("ROAD_PROPS_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	for f in failures: print("FAIL ", f)
	quit(0 if failures.is_empty() else 1)
