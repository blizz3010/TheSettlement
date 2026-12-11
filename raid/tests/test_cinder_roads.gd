extends SceneTree
## Road plan R1 on Cinder Basin (cinder roads PR): road_wild._cinder_spec + Artie's Cinder road skin, ash cards and the
## Cinder wrecks / parked buggy. Headless:
## - spec: spine (paved, extraction 1 -> Obsidian forecourt), d2_sump (D2, T on the spine -> turnaround by the sump),
##   d1_caravan (D1 with a passing bay, spawn -> caravan -> Helion forecourt); Relay widths (vehicle width); map tagged;
## - validators (asserted): every road <= 12% over 4 m and fillets >= 12 m, unclamped, no U-turns, POI footprints >= 2 m,
##   on the shipped seed and 5 Cinder matrix seeds (incl. the amp-12 sparse one); validate_layout ok; pads not regraded;
## - dirt: the T / turnaround / bay / fades / runs, every snap meets its neighbour, ash rut + edge cards on Cinder only;
## - props: road_props.validate ok, POI pointers at the Cinder forecourts (not Relay's table);
## - vehicles: buggy in the D1 bay + 3 wrecks; RoadVehicles.validate ok (grounding, slope, edge gap, props, sites, trail
##   corridors, pads, foliage reservation); the wrecks are Artie's single-sided copies (CULL_BACK, his tri table, no mask);
## - scene: cinder_basin builds Roads / Roadside / ParkedVehicles; road surfaces skinned with the ct_*_cinder textures,
##   CT_Concrete left alone; wrecks carry the cost pass's LOD ranges, shadow proxy.
const Wild = preload("res://raid/scripts/road_wild.gd")
const Props = preload("res://raid/scripts/road_props.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
const RV = preload("res://raid/scripts/road_vehicles.gd")
const Gen = preload("res://raid/scripts/cinder_generator.gd")
const Cfg = preload("res://raid/scripts/cinder_config.gd")
const SEEDS := [[0, 0.0], [1, 3.2], [611205, 3.2], [2147483647, 3.2], [2, 12.0]]   # Cinder matrix fixtures + the shipped 611204 (6 seeds; 2 @ amp 12 is the sparse stress case)
var failures: Array = []
var checks := 0
var facts := {}

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: failures.append(msg)

func _initialize():
	call_deferred("run")

func run():
	var gen = Gen.new()
	var cfg = gen.config
	var roads := Wild.spec_for("Cinder Basin", cfg)
	var by := {}
	for r in roads: by[r.id] = r
	# ---- spec
	ok(roads.size() == 3 and roads[0].id == "spine" and by.has("d2_sump") and by.has("d1_caravan"), "Cinder roads: spine + d2_sump + d1_caravan, got %s" % [roads.map(func(r): return r.id)])
	ok(roads.all(func(r): return r.get("map", "") == "Cinder Basin") and Wild.map_of(roads) == "Cinder Basin", "Cinder roads carry map = Cinder Basin")
	ok(by.spine.class == "paved" and is_equal_approx(by.spine.width, Wild.PAVED_WIDTH) and is_equal_approx(by.d2_sump.width, Wild.D2_WIDTH) and is_equal_approx(by.d1_caravan.width, Wild.D1_WIDTH), "Relay road classes and widths (paved 2 x 3.22 m, D2 6 m, D1 3 m)")
	ok((by.spine.points[0] as Vector2).is_equal_approx(cfg.EXTRACTS[1]), "spine starts at extraction 1")
	ok(by.d2_sump.start.kind == "turnaround" and by.d2_sump.end.kind == "t" and Wild.junctions_for("Cinder Basin", roads).size() == 1, "d2_sump: turnaround -> T on the spine (one junction)")
	ok(Wild.junctions_for("Cinder Basin").size() == 1, "junctions_for(Cinder) without roads builds the spec")
	ok((by.d1_caravan.points[0] as Vector2).distance_to(cfg.SPAWN) >= 11.9, "d1_caravan starts outside the spawn core")
	for pad in gen.pads:
		var dd: float = (by.d2_sump.disc.at as Vector2).distance_to(pad.at) - float(by.d2_sump.disc.r) - float(pad.radius)
		ok(dd > 0.0, "turnaround disc clear of the %s pad (%.1f m)" % [pad.id, dd])
	# ---- validators, 5 seeds
	var val := Wild.validate(gen, roads)
	ok(val.ok, "Cinder road validator passes on the shipped seed: %s" % [roads.map(func(r): return val[r.id].failures)])
	for r in roads:
		var mr = val[r.id].min_radius_m   # null: no fillet (straight road)
		ok(val[r.id].max_long_grade <= Wild.GRADE_LIMIT and (mr == null or mr >= Wild.MIN_TURN_RADIUS) and val[r.id].uturns == 0 and val[r.id].clamped_fillets == 0,
			"%s: grade %.3f <= 0.12, R %s >= 12, no U-turn / clamped fillet" % [r.id, val[r.id].max_long_grade, mr])
	facts["validation"] = {}
	for r in roads: facts["validation"][r.id] = {"length_m": val[r.id].length_m, "min_radius_m": val[r.id].min_radius_m, "max_long_grade": val[r.id].max_long_grade, "max_cross_grade": val[r.id].max_cross_grade, "pct_over_6": val[r.id].pct_over_6, "min_footprint_gap_m": val[r.id].min_footprint_gap_m}
	facts["seeds"] = {"611204": roads.map(func(r): return val[r.id].max_long_grade)}
	var seed_gens := []
	for sd in SEEDS:
		var mc = Cfg.new(); mc.map_seed = sd[0]; mc.terrain_amplitude = sd[1]
		var sg = Gen.new(mc); seed_gens.append(sg)
		var vm := Wild.validate(sg, roads)
		ok(vm.ok, "seed %d (amp %.1f): Cinder roads graded to <= 12%% (%s)" % [sd[0], sd[1], roads.map(func(r): return "%s %.3f %s" % [r.id, vm[r.id].max_long_grade, vm[r.id].failures])])
		facts["seeds"][str(sd[0])] = roads.map(func(r): return vm[r.id].max_long_grade)
	var lay := Wild.validate_layout(gen)
	ok(lay.ok, "Cinder trail layout validator ok: %s" % [lay.get("failures", [])])
	ok(not gen.road_grade.is_empty() and gen.road_grade.roads.size() == 3, "Cinder terrain graded along the 3 roads")
	var pads_kept := true
	for pad in gen.pads:
		var core: float = float(pad.radius) - 2.0 if not String(pad.id) in ["spawn", "extract0", "extract1"] else 6.0
		for k in 16:
			var a := TAU * k / 16.0
			for rr in [0.0, core * 0.5, core * 0.95]:
				var p: Vector2 = (pad.at as Vector2) + Vector2(cos(a), sin(a)) * float(rr)
				if gen.height_at(p) != gen.pad_height_at(p): pads_kept = false
	ok(pads_kept, "Cinder POI pads (inside r - 2 m) and spawn / extraction cores (6 m) are not regraded")
	# ---- dirt layout
	var dl := Wild.dirt_layout(gen, roads)
	var cnt := {}
	for p in dl.placements: cnt[p.id] = cnt.get(p.id, 0) + 1
	ok(cnt.get("r1_junction_paved_dirt_t", 0) == 1 and cnt.get("r1_pad_turnaround_24m", 0) == 1 and cnt.get("r1_passing_bay_d1_12m", 0) == 1, "dirt: one T, one turnaround, one passing bay")
	ok(cnt.get("r1_ash_drift_rut_4m", 0) > 0 and cnt.get("r1_ash_drift_edge_a_2m", 0) > 0 and cnt.get("r1_ash_drift_edge_b_2m", 0) > 0, "ash rut and edge cards placed on Cinder: %s" % [cnt])
	var seams := Wild.dirt_seams(dl)
	facts["dirt"] = {"counts": cnt, "seams": seams}
	ok(seams.free.size() == 2, "only the 2 D1 road ends are free dirt snaps: %s" % [seams.free.map(func(f): return "%s.%s" % [f.piece, f.snap])])
	ok(seams.get("max_gap_m", 1.0) < 0.01, "every dirt snap meets its neighbour (< 1 cm): %s" % [seams.get("max_gap_m")])
	var ash_ok := true
	for p in dl.placements:
		if p.id == "r1_ash_drift_rut_4m" and not (absf(float(p.lat)) in [0.6, 2.4]): ash_ok = false
		if String(p.id).begins_with("r1_ash_drift_edge") and not is_equal_approx(absf(float(p.lat)), Wild.PAVED_WIDTH * 0.5): ash_ok = false
	ok(ash_ok, "ash rut cards on the D2 rut lines (+-0.6 / +-2.4 m), edge cards on the asphalt edge")
	# ---- props
	var pv := Props.validate(gen, roads)
	ok(pv.ok, "Cinder roadside props validate: %s" % [pv.failures])
	var tg := Props.poi_targets(gen, roads)
	ok(not tg.is_empty() and not tg.has("bunker") and tg.keys().all(func(k): return gen.pois.any(func(p): return p.id == k)), "POI pointers target Cinder forecourts: %s" % [tg.keys()])
	facts["props"] = {"placements": pv.placements, "min_standing_clearance_m": pv.min_standing_clearance_m, "poi_targets": tg.keys()}
	# ---- vehicles
	var ss := Sites.sites(roads)
	ok(ss.size() == 4 and ss.filter(func(s): return s.role == "wreck").size() == 3 and ss.any(func(s): return s.kind == "buggy_parked_cinder"), "Cinder sites: the buggy + 3 wrecks")
	ok(ss.all(func(s): return Sites.MODEL.has(s.kind) and RV.CINDER_PATHS.has(s.kind) and ResourceLoader.exists(RV.path_of(s.kind))), "every Cinder site uses Artie's Cinder copy")
	var vv := RV.validate(gen, roads)
	ok(vv.ok, "Cinder vehicle sites validate (grounding, slope, edge gap, props, trail corridors, pads, foliage): %s" % [vv.failures])
	facts["vehicles"] = vv.sites
	# matrix seeds: the seed-independent site checks (trail corridors, carriageway edge gap, props, other sites, pads, play
	# area) hold; grounding follows the shipped terrain like Relay's (test_road_vehicles validates the shipped seed only)
	facts["vehicles_matrix_grounding"] = {}
	for i in SEEDS.size():
		var vm := RV.validate(seed_gens[i], roads)
		var hard: Array = vm.failures.filter(func(f): return not (String(f).contains(" floats ") or String(f).contains(" sinks ") or String(f).contains(" slope")))
		ok(hard.is_empty(), "seed %d: Cinder vehicle sites keep trails / edges / props / pads clear (%s)" % [SEEDS[i][0], hard])
		facts["vehicles_matrix_grounding"][str(SEEDS[i][0])] = vm.failures.size() - hard.size()
	seed_gens.clear()
	# Artie's single-sided Cinder wrecks (settlement_wrecks_singlesided/cinder): every material CULL_BACK, his LOD tri table
	var want := {"wreck_stripped_cinder": [19724, 4765, 901], "wreck_burnt_cinder": [28058, 5125, 870], "wreck_rolled_cinder": [30241, 5299, 920]}
	for kind in want:
		var inst := (load(RV.path_of(kind)) as PackedScene).instantiate()
		var all_back := true
		for lv in 3:
			var mi := inst.find_child("%s_LOD%d" % [Sites.model_of(kind), lv], true, false) as MeshInstance3D
			var tris := 0
			for si in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_array_index_len(si) / 3
				var bm := mi.mesh.surface_get_material(si) as BaseMaterial3D
				if bm != null and bm.cull_mode != BaseMaterial3D.CULL_BACK: all_back = false
			ok(tris == int(want[kind][lv]), "%s LOD%d: %d tris (single-sided hand-off %d)" % [kind, lv, tris, want[kind][lv]])
			ok(is_equal_approx(mi.position.y, -0.08), "%s LOD%d: Artie's 8 cm sink kept" % [kind, lv])
		ok(all_back, "%s: every material CULL_BACK (single-sided)" % kind)
		inst.free()
	# ---- scene
	var scene = load("res://raid/cinder_basin.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	ok(scene.is_raid_ready(), "Cinder Basin reaches ready with roads")
	var br: Dictionary = scene.build_result
	var rn: Node3D = scene.get_node_or_null("Roads")
	ok(rn != null and br.get("roads", {}).get("roads", 0) == 3, "Cinder scene has a Roads node with 3 roads")
	ok(scene.get_node_or_null("Roadside") != null and scene.get_node_or_null("ParkedVehicles") != null, "Roadside and ParkedVehicles built on Cinder")
	ok(br.roads.get("validation", {}).get("ok", false) and br.roads.get("layout", {}).get("ok", false), "scene build: road validation ok")
	if rn != null:
		await process_frame
		ok(br.roads.skinned_surfaces > 0 and br.roadside.skinned_surfaces > 0, "Cinder skin applied to the roads (%d) and the verge (%d)" % [br.roads.skinned_surfaces, br.roadside.skinned_surfaces])
		var cinder_tex := 0; var relay_tex := 0; var concrete_skinned := 0; var flat_casting := 0; var orm_maps := 0; var flat_orm := 0
		for node in [rn, scene.get_node("Roadside")]:
			for m in node.find_children("*", "MeshInstance3D", true, false):
				var mi := m as MeshInstance3D
				for si in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(si) as BaseMaterial3D
					if mat == null: continue
					var path := String(mat.albedo_texture.resource_path) if mat.albedo_texture != null else ""
					if mat.resource_name == "CT_Concrete":
						if path.contains("_cinder"): concrete_skinned += 1
						continue
					if mat.resource_name in ["CT_Asphalt", "CT_Dirt_Relay", "CT_Gravel", "CT_EdgeCrumble"]:
						if path.contains("_cinder"): cinder_tex += 1
						else: relay_tex += 1
						if mat.resource_name != "CT_EdgeCrumble":   # cinder-thin: flat metallic / roughness, AO still mapped
							if mat.metallic_texture != null or mat.roughness_texture != null or mat.metallic != 0.0: orm_maps += 1
							elif mat.ao_texture != null and String(mat.ao_texture.resource_path).contains("_cinder_orm"): flat_orm += 1
					if node == rn and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and mat.resource_name in Wild.Batch.NO_SHADOW_MATERIALS: flat_casting += 1
		ok(cinder_tex > 0 and relay_tex == 0, "every asphalt / dirt / gravel / crumble surface uses the Cinder texture (%d cinder, %d relay)" % [cinder_tex, relay_tex])
		ok(flat_orm > 0 and orm_maps == 0, "Cinder asphalt / dirt / gravel: no metallic or roughness map, metallic 0, AO from the Cinder ORM (%d flat, %d with maps)" % [flat_orm, orm_maps])
		ok(concrete_skinned == 0, "CT_Concrete left alone (enabled_concrete = false)")
		ok(flat_casting == 0, "flat road surfaces (incl. CT_AshDrift) cast no shadows")
		var pv2: Node3D = scene.get_node("ParkedVehicles")
		var wr := 0; var wr_ok := 0
		for s in ss:
			var inst := pv2.get_node_or_null(String(s.name)) as Node3D
			ok(inst != null, "%s built" % s.name)
			if inst == null or s.role != "wreck": continue
			wr += 1
			var model := Sites.model_of(s.kind)
			var l0 := inst.find_child(model + "_LOD0", true, false) as MeshInstance3D
			var l1 := inst.find_child(model + "_LOD1", true, false) as MeshInstance3D
			var px := inst.find_child(model + "_shadow", true, false) as MeshInstance3D
			var good := l0 != null and l1 != null and px != null and l0.visibility_range_end == RV.LOD_RANGES[0] and l1.visibility_range_begin == RV.LOD_RANGES[0]
			good = good and l0.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and px.mesh == l1.mesh
			var mats := []
			if l0 != null:
				for si in l0.mesh.get_surface_count(): mats.append(String(l0.mesh.surface_get_material(si).resource_name))
			good = good and mats.has("SW_Atlas") and not mats.has("SW_Atlas_culled")   # single-sided: no two-sided split
			if good: wr_ok += 1
		ok(wr == 3 and wr_ok == 3, "Cinder wrecks: LOD 0-15-50 m, shadow proxy on LOD1, no two-sided split (%d / %d)" % [wr_ok, wr])
		ok(br.vehicles.wreck_culled_lod0 == 0 and br.vehicles.wreck_culled_lod1 == 0, "no two-sided mask on the single-sided Cinder wrecks")
		facts["scene"] = {"roads": {"chunks": br.roads.chunks, "pieces": br.roads.pieces, "tris_lod0": br.roads.tris_lod0, "surfaces_after": br.roads.surfaces_after, "skinned": br.roads.skinned_surfaces},
			"roadside": {"props": br.roadside.props, "chunks": br.roadside.chunks, "tris_lod0": br.roadside.tris_lod0, "skinned": br.roadside.skinned_surfaces},
			"vehicles": {"count": br.vehicles.vehicles, "kinds": br.vehicles.kinds, "tris_lod0": br.vehicles.tris_lod0, "culled_lod0": br.vehicles.wreck_culled_lod0, "culled_lod1": br.vehicles.wreck_culled_lod1}}
	scene.queue_free()
	await process_frame
	print("CINDER_ROADS_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	for f in failures: print("FAIL ", f)
	quit(0 if failures.is_empty() else 1)
