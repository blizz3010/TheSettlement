extends SceneTree
## Finds wreck stations for road_vehicle_sites.gd WRECKS: scans road / station / side / lateral offset / yaw and ranks the
## candidates RoadVehicles.check_site accepts (grounding, slope, edge gap, props, pads) by how flat the ground under the body is.
## godot --headless --path . --script res://tools/vehicle_site_search.gd
## VS_YAWS="-20,0,20,160,180,200" limits the yaw offsets (deg from the road heading) tried.
## Windows: VS_WINDOWS="road:kind:s0:s1" (colon separated, comma between windows). VS_MAP=cinder searches Cinder Basin.
const Wild = preload("res://raid/scripts/road_wild.gd")
const Props = preload("res://raid/scripts/road_props.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
const RV = preload("res://raid/scripts/road_vehicles.gd")
const Gen = preload("res://raid/scripts/relay_generator.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var cinder := OS.get_environment("VS_MAP") == "cinder"   # VS_MAP=cinder: the Cinder Basin roads (CINDER_WRECKS)
	var g = load("res://raid/scripts/cinder_generator.gd").new() if cinder else Gen.new()
	var roads := Wild.spec_for(g.map_name(), g.config)
	var lines := {}
	for r in roads: lines[r.id] = Wild._line(r)
	var lay := Props.layout(g, roads)
	var fixed := []
	for s in Sites.sites(roads, lines):
		if s.role == "parked": fixed.append([s.name, RV.world_hull(s, RV.hull_of(s.kind))])
	var wins := OS.get_environment("VS_WINDOWS").split(",", false)
	var yaws := []
	for y in OS.get_environment("VS_YAWS").split(",", false): yaws.append(float(y))
	if yaws.is_empty(): yaws = [-40.0, -20.0, 0.0, 20.0, 40.0, 90.0]
	for w in wins:
		var q := w.split(":")
		var road: String = q[0]; var kind: String = q[1]; var s0 := float(q[2]); var s1 := float(q[3])
		var P: PackedVector2Array = lines[road].P; var T: PackedVector2Array = lines[road].T
		var cands := []
		var s := s0
		while s <= s1:
			var i0 := clampi(floori(s), 0, P.size() - 2)
			var p := P[i0].lerp(P[i0 + 1], s - i0); var t := T[i0].lerp(T[i0 + 1], s - i0).normalized()
			for side in [1.0, -1.0]:
				for off in range(4, 16):
					for yd in yaws:
						var site := {"name": "cand", "kind": kind, "role": "wreck", "road": road, "pos": p + t.orthogonal() * (side * float(off)),
							"yaw": atan2(t.x, t.y) + deg_to_rad(yd), "lift": 0.0}
						var tf := RV.place(g, site)
						var pts := RV.probes(g, site)
						var lo := INF; var hi := -INF
						for q2 in pts:
							lo = minf(lo, q2.y); hi = maxf(hi, q2.y)
						var fl: float = tf.origin.y - lo; var sk: float = hi - tf.origin.y
						if fl > RV.WRECK_FLOAT_MAX or sk > RV.WRECK_FLOAT_MAX: continue
						cands.append([fl + sk + 0.05 * off, s, side, float(off), yd, site])
			s += 2.0
		cands.sort_custom(func(a, b): return a[0] < b[0])
		print("WINDOW ", w, " ground-ok candidates: ", cands.size())
		var shown := 0
		for c in cands:
			if shown >= 6: break
			var r := RV.check_site(g, roads, lines, lay, c[5], fixed)
			r.fails = r.fails.filter(func(f): return not String(f).contains("not reserved"))   # candidates are not in WRECKS yet
			if r.fails.is_empty():
				shown += 1
				print("  OK s=%.0f side=%+.0f off=%.0f yaw=%+.0f score=%.3f pos=(%.1f, %.1f) %s" % [c[1], c[2], c[3], c[4], c[0], c[5].pos.x, c[5].pos.y, JSON.stringify(r.m)])
		if shown == 0:
			print("  (none passed the full check); first failures:")
			for c in cands.slice(0, 6): print("   s=%.0f side=%+.0f off=%.0f yaw=%+.0f: %s" % [c[1], c[2], c[3], c[4], str(RV.check_site(g, roads, lines, lay, c[5], fixed).fails.filter(func(f): return not String(f).contains("not reserved")))])
	quit()
