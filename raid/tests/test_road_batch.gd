extends SceneTree
## Road chunk batching (road plan §7, phase R0 (c); raid/scripts/road_batch.gd). Headless, no rendering:
## - merge() keeps every triangle: per chunk LOD level the merged triangles equal the source pieces' triangles at that
##   LOD, the chunk boxes cover every source LOD0 box, and geometry is not moved (sampled vertices match);
## - one surface per material per 32 m cell, far fewer surfaces than the pieces had; sources hidden ("hide") or freed
##   ("free"), while _col StaticBody3D colliders and snap_* / mk_* markers stay;
## - LOD levels become non-overlapping visibility ranges; the shadow budget turns off casting only for flat road
##   materials (asphalt, road marks, pavers) and props under 1.2 m;
## - instance() (MultiMesh) keeps the same instance count per mesh; the 400 m sightline of the R0 bench is 50 runs
##   long, merged into at most 4 materials x 14 cells of LOD0.
## - road_lamp_pool.gd (R0 (d)): 4 / 8 / 12 unshadowed pool lights and 24 / 48 / 80 glow quads (one MultiMesh) by
##   tier, nearest lamps first, off by day, the §6 ramp (off above 0.45, full below 0.22) and the 0-20 s block
##   stagger, and no merged B2 chunk touched by more than 8 pool lights (the Compatibility per-mesh cap).
## Writes nothing. Facts (surface counts before / after) go in the marker line.
const Show = preload("res://raid/tests/road_kit_showcase.gd")
const Batch = preload("res://raid/scripts/road_batch.gd")
const Bench = preload("res://raid/tests/road_r0_bench.gd")
const LampPool = preload("res://raid/scripts/road_lamp_pool.gd")
var failures: Array = []
var checks := 0
var facts := {}

func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: failures.append(msg)

func _initialize():
	call_deferred("run")

func tris_at(pieces: Array, lv: int) -> int:
	var total := 0
	for p in pieces:
		var lm := Batch.lod_meshes(p)
		var have: Array = lm.keys(); have.sort()
		var use: int = have[0]
		for h in have: if h <= lv: use = h
		for mi in lm[use]:
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var a := m.surface_get_arrays(s)
				var idx = a[Mesh.ARRAY_INDEX]
				total += (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
	return total

func materials_of(pieces: Array) -> Dictionary:
	var out := {}
	for p in pieces:
		for mi in Batch.lod_meshes(p).get(0, []):
			for s in (mi as MeshInstance3D).mesh.get_surface_count():
				out[Batch.mat_key((mi as MeshInstance3D).get_active_material(s))] = true
	return out

func global_box(n: Node3D, mi: MeshInstance3D) -> AABB:
	return mi.global_transform * mi.get_aabb()

func run():
	var world := Node3D.new(); root.add_child(world)
	await process_frame
	for scene in ["street", "bridge", "sightline"]:
		var h := Node3D.new(); h.position = Vector3(37.0, 0.0, -11.0) if scene != "bridge" else Vector3(500.0, 0.0, 0.0)
		h.rotation.y = 0.3 if scene == "street" else 0.0
		world.add_child(h)
		var b: Dictionary
		var props := []
		match scene:
			"street": b = Show.build_street(h, 0)
			"bridge": b = Show.build_bridge(h, 0, true); props = b.extras
			"sightline": b = Bench.build_sightline(h, 0)
		var pieces: Array = b.nodes
		var ranges := [40.0, 90.0]
		var want_levels := 3 if scene == "bridge" else 2
		var src_tris := {}
		for lv in want_levels: src_tris[lv] = tris_at(pieces, lv)
		var src_boxes := []
		for p in pieces:
			for mi in Batch.lod_meshes(p).get(0, []): src_boxes.append(global_box(p, mi))
		# a few world-space sample vertices from the first piece's LOD0
		var mi0: MeshInstance3D = Batch.lod_meshes(pieces[0])[0][0]
		var va: PackedVector3Array = mi0.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var samples := []
		for i in range(0, va.size(), maxi(1, va.size() / 7)): samples.append(mi0.global_transform * va[i])
		var mats := materials_of(pieces)
		var cols_before := 0
		for p in pieces: cols_before += (p as Node).find_children("*", "StaticBody3D", true, false).size()
		var markers_before := 0
		for p in pieces: markers_before += (p as Node).find_children("snap_*", "Node3D", true, false).size() + (p as Node).find_children("mk_*", "Node3D", true, false).size()
		var m := Batch.merge(h, pieces, {"lod_ranges": ranges, "props": props})
		var chunks: Array = m.chunks
		# triangles per level
		for lv in want_levels:
			ok(int(m.tris.get(lv, -1)) == src_tris[lv], "%s: merged LOD%d tris %d == source %d" % [scene, lv, m.tris.get(lv, -1), src_tris[lv]])
		ok(not m.tris.has(want_levels), "%s: no chunk level beyond the deepest piece LOD" % scene)
		# surfaces: one per material per cell (x2 when a cell has shadow and no-shadow chunks)
		var cells := {}
		for c in chunks: cells[String(c.name).get_slice("_lod", 0)] = true
		ok(m.surfaces_after <= mats.size() * cells.size(), "%s: LOD0 surfaces %d <= materials %d x cells %d" % [scene, m.surfaces_after, mats.size(), cells.size()])
		ok(m.surfaces_after * 2 <= m.surfaces_before, "%s: merging cuts LOD0 surfaces at least 2x (%d -> %d)" % [scene, m.surfaces_before, m.surfaces_after])
		facts[scene] = {"pieces": pieces.size(), "surfaces_before": m.surfaces_before, "surfaces_after": m.surfaces_after, "cells": cells.size(),
			"chunks": chunks.size(), "no_shadow_surfaces": m.no_shadow_surfaces, "tris": m.tris}
		# geometry unchanged: chunk boxes cover the source boxes, samples are on a chunk vertex
		var lod0_chunks := chunks.filter(func(c): return String(c.name).contains("_lod0"))
		var cover := AABB(); var first := true
		for c in lod0_chunks:
			var a: AABB = (c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb()
			cover = a if first else cover.merge(a); first = false
		var all_in := true
		for sb in src_boxes: all_in = all_in and cover.grow(0.002).encloses(sb)
		ok(all_in, "%s: LOD0 chunks cover every source LOD0 box" % scene)
		var hits := 0
		for sp in samples:
			var found := false
			for c in lod0_chunks:
				var cm: Mesh = (c as MeshInstance3D).mesh
				var local: Vector3 = (c as MeshInstance3D).global_transform.affine_inverse() * sp
				for s in cm.get_surface_count():
					for v in (cm.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
						if v.distance_to(local) < 0.001: found = true; break
					if found: break
				if found: break
			if found: hits += 1
		ok(hits == samples.size(), "%s: sampled source vertices found unchanged in the chunks (%d/%d)" % [scene, hits, samples.size()])
		# ranges
		for c in chunks:
			var g := c as GeometryInstance3D
			var lv := int(String(g.name).get_slice("_lod", 1).left(1))
			var want_b := 0.0 if lv == 0 else float(ranges[lv - 1])
			var want_e := 0.0 if lv == want_levels - 1 else float(ranges[lv])
			ok(is_equal_approx(g.visibility_range_begin, want_b) and is_equal_approx(g.visibility_range_end, want_e), "%s: %s range %s-%s" % [scene, g.name, g.visibility_range_begin, g.visibility_range_end])
		# shadow budget
		for c in chunks:
			var g := c as MeshInstance3D
			if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: continue
			for s in g.mesh.get_surface_count():
				var mn := g.mesh.surface_get_material(s).resource_name
				ok(Batch.NO_SHADOW_MATERIALS.has(mn) or scene == "bridge", "%s: no-shadow surface %s is a flat road material" % [scene, mn])
		var casting := chunks.filter(func(c): return (c as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		ok(not casting.is_empty(), "%s: kerbs / structure still cast shadows" % scene)
		for c in casting:
			for s in (c as MeshInstance3D).mesh.get_surface_count():
				var mn := (c as MeshInstance3D).mesh.surface_get_material(s).resource_name
				ok(not Batch.NO_SHADOW_MATERIALS.has(mn), "%s: casting chunk has no flat road material (%s)" % [scene, mn])
		# sources hidden, colliders and markers kept
		var vis := 0
		for p in pieces:
			for l in Batch.lod_meshes(p).values():
				for x in l: if (x as MeshInstance3D).visible: vis += 1
		ok(vis == 0, "%s: every source LOD mesh hidden after merge (%d visible)" % [scene, vis])
		var cols_after := 0
		for p in pieces: cols_after += (p as Node).find_children("*", "StaticBody3D", true, false).size()
		ok(cols_after == cols_before and cols_before >= pieces.size(), "%s: colliders kept (%d)" % [scene, cols_after])
		var markers_after := 0
		for p in pieces: markers_after += (p as Node).find_children("snap_*", "Node3D", true, false).size() + (p as Node).find_children("mk_*", "Node3D", true, false).size()
		ok(markers_after == markers_before, "%s: markers kept" % scene)
		if scene == "bridge":
			var small := 0
			for p in props: if Batch.lod0_height(p) < Batch.SMALL_PROP_HEIGHT: small += 1
			facts.bridge["small_props"] = small
			ok(small >= 1 and small < props.size(), "bridge: some props are small (no shadow), abutments are not (%d of %d)" % [small, props.size()])
		if scene == "sightline":
			var z_end := 0.0
			for p in pieces: z_end = maxf(z_end, (p as Node3D).position.z)
			ok(b.runs == 50, "sightline: 50 runs (%d)" % b.runs)
			ok(z_end >= 390.0 and z_end <= 420.0, "sightline: arm reaches about 400 m (%.1f)" % z_end)
			ok(m.surfaces_after <= 4 * 15, "sightline: LOD0 surfaces <= 4 materials x 15 cells (%d)" % m.surfaces_after)
	# MultiMesh: instance counts per mesh; "free" removes the render meshes only
	var h2 := Node3D.new(); world.add_child(h2)
	var b2 := Bench.build_sightline(h2, 0)
	var per_mesh := {}
	for p in b2.nodes:
		for mi in Batch.lod_meshes(p).get(0, []): per_mesh[(mi as MeshInstance3D).mesh] = per_mesh.get((mi as MeshInstance3D).mesh, 0) + 1
	var inst := Batch.instance(h2, b2.nodes, {"lod_ranges": [60.0], "cell": 1000.0})
	var got := {}
	for mmi in inst.instances:
		var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
		if is_equal_approx((mmi as GeometryInstance3D).visibility_range_begin, 0.0): got[mm.mesh] = got.get(mm.mesh, 0) + mm.instance_count
	ok(got == per_mesh, "multimesh: LOD0 instance count per mesh matches the pieces")
	facts["sightline_multimesh_lod0_surfaces"] = inst.surfaces_after
	var h3 := Node3D.new(); world.add_child(h3)
	var b3 := Show.build_street(h3, 0)
	Batch.merge(h3, b3.nodes, {"source": "free"})
	await process_frame
	var left := 0
	for p in b3.nodes: left += Batch.lod_meshes(p).size()
	ok(left == 0, "free: source LOD meshes removed")
	var cols3 := 0
	for p in b3.nodes: cols3 += (p as Node).find_children("*", "StaticBody3D", true, false).size()
	ok(cols3 >= b3.nodes.size(), "free: colliders kept")
	await lamp_checks(world)
	print("ROAD_BATCH_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)

func lamp_checks(world: Node3D) -> void:
	var h := Node3D.new(); h.position = Vector3(-300, 0, 40); world.add_child(h)
	var b := Show.build_bridge(h, 0, true)
	var m := Batch.merge(h, b.nodes, {"props": b.extras, "lod_ranges": [40.0, 90.0]})
	var lod0: Array = m.chunks.filter(func(c): return String(c.name).contains("_lod0"))
	var z0: float = (b.decks[0] as Node3D).global_position.z
	for t in ["low", "medium", "high"]:
		var pool = LampPool.new(t)
		h.add_child(pool)
		var n: int = pool.register_markers(h, 0.0)
		pool.register_chunks(lod0.map(func(c): return (c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb()))
		ok(n == 24, "lamps: B2 has 24 mk_light_* markers (%d)" % n)
		ok(pool.lights.size() == LampPool.POOL[t], "lamps %s: pool size %d" % [t, pool.lights.size()])
		ok(pool.lights.all(func(l): return not l.shadow_enabled), "lamps %s: pool lights unshadowed" % t)
		ok(pool.glow.multimesh.instance_count == LampPool.GLOW[t], "lamps %s: glow quad budget %d" % [t, LampPool.GLOW[t]])
		ok(pool.glow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "lamps %s: glow quads cast no shadow" % t)
		# day: nothing on
		pool.update(Vector3(-300, 1.6, z0), 0.9, 0.016)
		ok(pool.lights.all(func(l): return not l.visible) and pool.glow.multimesh.visible_instance_count == 0, "lamps %s: off by day" % t)
		# night after the stagger: nearest N lit, the rest as glow
		for i in 30: pool.update(Vector3(-300, 1.6, z0 - 20.0 + i * 0.01), 0.1, 1.0)
		var on: Array = pool.lights.filter(func(l): return l.visible)
		ok(on.size() <= LampPool.POOL[t] and on.size() >= mini(LampPool.POOL[t], 4), "lamps %s: %d pool lights on at night (budget %d, may cap at 8/chunk)" % [t, on.size(), LampPool.POOL[t]])
		ok(pool.glow.multimesh.visible_instance_count == mini(LampPool.GLOW[t], 24 - on.size()), "lamps %s: rest as glow quads (%d)" % [t, pool.glow.multimesh.visible_instance_count])
		var cam := Vector3(-300, 1.6, z0 - 20.0 + 29 * 0.01)
		# Greedy nearest, subject to the 8-light cap: a nearer unlit lamp was skipped
		# only if adding it would push a registered chunk over MAX_LIGHTS_PER_MESH.
		var far_lit := 0.0
		for l in on: far_lit = maxf(far_lit, (l as OmniLight3D).global_position.distance_to(cam))
		var skipped_ok := true
		for li in pool.lamps.size():
			if pool.assigned.has(li): continue
			if pool.lamps[li].distance_to(cam) >= far_lit - 0.001: continue
			var overflow := false
			var head: Vector3 = pool.lamps[li]
			for box in pool.chunk_boxes:
				var touching: int = pool.lights_touching(box)
				var q := Vector3(clampf(head.x, box.position.x, box.end.x), clampf(head.y, box.position.y, box.end.y), clampf(head.z, box.position.z, box.end.z))
				if touching >= LampPool.MAX_LIGHTS_PER_MESH and q.distance_to(head) < LampPool.RANGE: overflow = true; break
			if not overflow: skipped_ok = false
		ok(skipped_ok, "lamps %s: pool takes the nearest lamps that stay within the 8-light cap" % t)
		var worst := 0
		for c in lod0: worst = maxi(worst, pool.lights_touching((c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb()))
		ok(worst <= 8, "lamps %s: at most 8 pool lights touch one merged chunk (%d)" % [t, worst])
		facts["lamps_" + t] = {"lights": on.size(), "glow": pool.glow.multimesh.visible_instance_count, "max_lights_per_chunk": worst}
		pool.queue_free()
	# ramp and stagger
	var p2 = LampPool.new("low"); world.add_child(p2)
	p2.register(Vector3(0, 4.6, 0)); p2.register(Vector3(700, 4.6, 0))
	p2._switch_time = 100.0
	ok(is_equal_approx(p2.level(0.5, 0), 0.0) and is_equal_approx(p2.level(0.2, 0), 1.0), "lamps: off above 0.45, full below 0.22")
	ok(p2.level(0.335, 0) > 0.4 and p2.level(0.335, 0) < 0.6, "lamps: halfway at 0.335")
	ok(p2.stagger.size() == 2 and p2.stagger[0] >= 0.0 and p2.stagger[0] <= 20.0 and p2.stagger[1] <= 20.0, "lamps: stagger within 0-20 s")
	p2._switch_time = 0.0
	ok(p2.level(0.1, 0) <= 0.0 or p2.stagger[0] < 0.01, "lamps: stagger delays switch-on")
	p2.queue_free()
	await process_frame
