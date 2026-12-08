extends SceneTree
## Bakes assets/settlement_vehicles/wrecks/wreck_two_sided.json: which triangles of a wreck's LOD0 / LOD1 mesh must stay
## double-sided (Artie's SW_Atlas is double-sided on purpose: the cabs are open, planks and panels are thin sheets).
## A triangle's back is "exposed" when a viewer could see it: a ray from just behind the triangle, over the back hemisphere,
## reaches one of the sampled viewer positions (VIEW_RINGS x VIEW_ANGLES x VIEW_EYES, the ground at y = 0 blocks the rays
## that dive) without touching the mesh.
## Triangles whose back lies inside a closed volume, or only opens downward or high above any eye, are never seen from
## behind, so road_vehicles.gd draws them back-face culled and only the exposed ones double-sided.
##   godot --headless --path . --script res://tools/bake_wreck_two_sided.gd     (manual; the result is committed)
## Env: WTS_RAYS (128) rays per triangle, WTS_MIN_ESCAPE (2) escaping rays that mark a triangle exposed, WTS_OUT (the json path).
const DIR := "res://assets/settlement_vehicles/wrecks/"
const KINDS := ["stripped", "burnt", "rolled"]
const LODS := [0, 1]
const EPS := 0.004          # m: ray origin behind the triangle
const VIEW_RINGS := [2.5, 4.0, 6.0, 9.0, 14.0, 25.0]   # m: viewers stand on these horizontal circles around the wreck's origin ...
const VIEW_ANGLES := 24                               # ... at this many angles each ...
const VIEW_EYES := [0.6, 1.2, 1.7, 2.6]
const SAMPLE_VERTS := true                # ... and these eye heights over the ground
const FAR := 60.0
const MIN_COS := 0.05       # back-hemisphere directions closer to the plane than this (about 14 deg) are not sampled

func _initialize():
	call_deferred("run")

func fib_dirs(n: int) -> Array:
	var out := []
	var ga := PI * (3.0 - sqrt(5.0))
	for i in n:
		var z := 1.0 - (i + 0.5) / n * (1.0 - MIN_COS)        # cos to the axis, MIN_COS .. 1
		var r := sqrt(maxf(0.0, 1.0 - z * z)); var a := ga * i
		out.append(Vector3(cos(a) * r, sin(a) * r, z))
	return out

func run():
	var rays := int(OS.get_environment("WTS_RAYS")) if OS.get_environment("WTS_RAYS") != "" else 128
	var min_esc := int(OS.get_environment("WTS_MIN_ESCAPE")) if OS.get_environment("WTS_MIN_ESCAPE") != "" else 2
	var out_path := OS.get_environment("WTS_OUT") if OS.get_environment("WTS_OUT") != "" else ProjectSettings.globalize_path(DIR + "wreck_two_sided.json")
	var dump_path := OS.get_environment("WTS_DUMP")      # optional: per-triangle escape counts (no early exit), to pick WTS_MIN_ESCAPE
	var dump := {}
	var viewers := []
	for R in VIEW_RINGS:
		for ai in VIEW_ANGLES:
			var ang := TAU * ai / VIEW_ANGLES
			for ey in VIEW_EYES:
				viewers.append(Vector3(sin(ang) * float(R), float(ey), cos(ang) * float(R)))
	print("WTS viewers ", viewers.size())
	var jobs := []       # [name, kind, lod, arrays, material name, surface]
	for kind in KINDS:
		var inst := (load(DIR + "settlement_wreck_%s.gltf" % kind) as PackedScene).instantiate()
		for lod in LODS:
			var mi := inst.find_child("settlement_wreck_%s_LOD%d" % [kind, lod], true, false) as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var bm := mi.mesh.surface_get_material(si) as BaseMaterial3D
				if bm == null or bm.resource_name != "SW_Atlas": continue
				jobs.append([String(mi.name), kind, lod, mi.mesh.surface_get_arrays(si), bm.resource_name, si])
		inst.free()
	# every mesh gets its own static body 1000 m apart so the rays of one never see another
	var bodies := []
	var space_z := 0.0
	for j in jobs:
		var arr: Array = j[3]
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var faces := PackedVector3Array(); faces.resize(I.size())
		for k in I.size(): faces[k] = V[I[k]]
		var sh := ConcavePolygonShape3D.new(); sh.backface_collision = true; sh.set_faces(faces)
		var b := StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = sh; b.add_child(cs)
		b.position = Vector3(0, 0, space_z); space_z += 1000.0
		root.add_child(b); bodies.append(b)
	# the ground (y = 0, the wrecks stand on it): a back that only opens downward is not seen from a player's eye height
	var gb := StaticBody3D.new(); var gc := CollisionShape3D.new(); var gs := BoxShape3D.new(); gs.size = Vector3(4000, 10, 3000.0 + 1000.0 * jobs.size())
	gc.shape = gs; gb.add_child(gc); gb.position = Vector3(0, -5.0, gs.size.z * 0.5 - 1500.0); root.add_child(gb)
	for i in 4: await physics_frame
	var space := (root.get_world_3d() as World3D).direct_space_state
	var res := {"version": 1, "params": {"rays": rays, "min_escape": min_esc, "eps_m": EPS, "far_m": FAR, "min_cos": MIN_COS}, "meshes": {}}
	for ji in jobs.size():
		var j: Array = jobs[ji]
		var arr: Array = j[3]
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var off := Vector3(0, 0, ji * 1000.0)
		var n := I.size() / 3
		var flagged := PackedInt32Array(); var area_all := 0.0; var area_flag := 0.0; var counts := PackedInt32Array(); var areas := PackedFloat32Array()
		var q := PhysicsRayQueryParameters3D.new(); q.hit_back_faces = true; q.collide_with_areas = false
		for t in n:
			var a := V[I[t * 3]]; var b := V[I[t * 3 + 1]]; var c := V[I[t * 3 + 2]]
			var cr := (b - a).cross(c - a); var area := cr.length() * 0.5
			area_all += area; areas.append(snappedf(area, 0.000001))
			if area < 1e-9:
				counts.append(0); continue
			var nr := cr.normalized()
			var cen := (a + b + c) / 3.0
			# basis whose +Z is the back direction -nr
			var zax := -nr
			var xax := zax.cross(Vector3.UP if absf(zax.y) < 0.9 else Vector3.RIGHT).normalized()
			var yax := zax.cross(xax)
			var esc := 0
			var samples := [cen]
			if SAMPLE_VERTS:
				for k in 3:
					var vk: Vector3 = [a, b, c][k]
					samples.append(cen.lerp(vk, 0.6))
			for vw in viewers:
				for smp in samples:
					var V3: Vector3 = vw
					var dir: Vector3 = (V3 - smp).normalized()
					if dir.dot(-nr) < MIN_COS: continue       # the viewer is on the front side of this triangle (or grazing)
					var o: Vector3 = smp + off - nr * EPS
					q.from = o; q.to = V3 + off
					if space.intersect_ray(q).is_empty():
						esc += 1
				if esc >= min_esc and dump_path == "": break
			counts.append(esc)
			if esc >= min_esc:
				flagged.append(t); area_flag += area
		# run-length ranges [start, count, ...]
		var rl := []
		var s := -1; var prev := -2
		for t in flagged:
			if t == prev + 1: prev = t; continue
			if s >= 0: rl.append(s); rl.append(prev - s + 1)
			s = t; prev = t
		if s >= 0: rl.append(s); rl.append(prev - s + 1)
		res.meshes[j[0]] = {"surface": j[5], "material": j[4], "tris": n, "two_sided_tris": flagged.size(), "two_sided_area_share": snappedf(area_flag / maxf(area_all, 1e-9), 0.0001), "ranges": rl}
		if dump_path != "": dump[j[0]] = {"counts": counts, "areas": areas}
		print("WTS %s tris %d two-sided %d (%.1f%% of tris, %.1f%% of area), %d ranges" % [j[0], n, flagged.size(), flagged.size() * 100.0 / n, area_flag * 100.0 / area_all, rl.size() / 2])
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(res)); f.close()
	if dump_path != "":
		var fd := FileAccess.open(dump_path, FileAccess.WRITE); fd.store_string(JSON.stringify(dump)); fd.close()
	print("WTS wrote ", out_path)
	quit(0)
