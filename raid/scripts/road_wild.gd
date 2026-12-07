extends RefCounted
## Wild-map roads (road plan phase R1), Relay Ridge first. Builds vehicle-width road ribbons on the seeded terrain along
## the existing trail corridors, with Artie's city_road_kit materials (CT_Asphalt, CT_RoadMark) and the R0 chunk merge
## (road_batch.gd) from the start.
##
## PR 1 (this file's first cut): the paved main spine extract 0 <-> extract 1 plus the spawn link.
## - Corridors: every leg is an existing `routes()` segment. Along the legs the trail reserve (trees >= 6 m, rocks >= 4.8 m,
##   grass / shrubs >= 4 m from the line) already clears a 6.44 m carriageway; on the corner fillets the road leaves the
##   line by up to ~4.4 m, so clearance_grid() makes the generator's reserved() also keep props >= 0.5 m off the asphalt.
##   Terrain is not moved.
## - Vehicle width: two 3.22 m lanes (the kit's residential carriageway), > SUV 2.14 m + 0.5 m clearance each side.
## - Corners: centreline fillets, R 15 m for paved (RQ7 asks >= 12 m for D2), never cutting a leg past its middle.
## - Draped, not graded: the ribbon follows the terrain triangles (+LIFT). Corridor grading moves terrain and props, so
##   per RQ1 it is its own review PR; validate() reports the grades a vehicle would see (12% dirt / 6% highway limits).
## - Visual only: no collider (the player still walks on the terrain collider, 6 cm under the asphalt).
## - Pieces: the centreline is cut into 8 m pieces (the kit module length), each a Node3D with road_LOD0 / road_LOD1
##   meshes, then road_batch.merge() folds them into 32 m chunks with the flat-surface shadow budget.
const Batch = preload("res://raid/scripts/road_batch.gd")
const KIT_PIECE := "res://assets/city_road_kit/v1/city_road_res_8m.gltf"
const PAVED_WIDTH := 6.44          # kit residential carriageway (2 x 3.22 m)
const PAVED_FILLET := 15.0
const PIECE_LEN := 8.0
const LIFT := 0.06                 # asphalt over the terrain triangles
const LINK_LIFT := 0.05            # a road joining another sits under it at the junction
const MARK_LIFT := 0.012           # road marks over the asphalt (kit: 6 mm)
const JUNCTION_CLEAR := 6.0        # no road marks this close to a junction
const LOD_RANGES := [70.0]
const DASH_V := [0.6445, 0.6758]   # kit atlas rows: centre dash (u 0..1 per 8 m)
const EDGE_V := [0.875, 0.9531]    # solid edge line (u 0..0.125 per 8 m)
static var enabled := true         # benches / review shots switch roads off for the "before" frame

## Road specs for a map ([] = no roads yet). Points are Vector2 (x, z) map coordinates.
static func spec_for(map_name: String, config) -> Array:
	if map_name != "Relay Ridge": return []
	var e0: Vector2 = config.EXTRACTS[0]; var e1: Vector2 = config.EXTRACTS[1]; var sp: Vector2 = config.SPAWN
	var j := Vector2(-90, 100)
	return [
		{"id": "spine", "class": "paved", "width": PAVED_WIDTH, "fillet": PAVED_FILLET, "lift": LIFT, "trim": [6.0, 6.0],
			"points": [e0, Vector2(-132, -58), Vector2(-120, 18), Vector2(-120, 100), j, Vector2(0, 112), Vector2(76, 78), e1]},
		{"id": "spawn_link", "class": "paved", "width": PAVED_WIDTH, "fillet": PAVED_FILLET, "lift": LINK_LIFT, "trim": [4.0, 0.0],
			"points": [sp, j]},
	]

static func junctions_for(map_name: String) -> Array:
	return [Vector2(-90, 100)] if map_name == "Relay Ridge" else []

## Prop clearance for the generator's reserved(): 1 m cell -> distance from the cell centre to the nearest road edge,
## for cells within 6 m of an edge. Empty when the map has no roads.
static func clearance_grid(map_name: String, config) -> Dictionary:
	var grid := {}
	for road in spec_for(map_name, config):
		var half: float = road.width * 0.5
		var reach := half + 6.0
		for c in centreline(road).points:
			var p: Vector2 = c
			for z in range(floori(p.y - reach), floori(p.y + reach) + 1):
				for x in range(floori(p.x - reach), floori(p.x + reach) + 1):
					var d := Vector2(x + 0.5, z + 0.5).distance_to(p) - half
					if d > 6.0: continue
					var k := Vector2i(x, z)
					if d < grid.get(k, INF): grid[k] = d
	return grid

# ------------------------------------------------------------------ terrain sampling (same triangles as build_terrain)
static func mesh_height(gen, p: Vector2) -> float:
	var cell: float = gen.config.CELL
	var corner := Vector2(floorf(p.x / cell) * cell, floorf(p.y / cell) * cell)
	var l := (p - corner) / cell
	var a: float = gen.height_at(corner)
	var b: float = gen.height_at(corner + Vector2(cell, 0))
	var c: float = gen.height_at(corner + Vector2(0, cell))
	if l.x + l.y <= 1.0: return a + (b - a) * l.x + (c - a) * l.y
	var d: float = gen.height_at(corner + Vector2(cell, cell))
	return d + (c - d) * (1.0 - l.x) + (b - d) * (1.0 - l.y)

# ------------------------------------------------------------------ centreline
## Filleted, trimmed centreline resampled every `step` m: {points: [Vector2], corners: [{at, turn_deg, radius, clamped}]}.
static func centreline(road: Dictionary, step: float = 1.0) -> Dictionary:
	var pts: Array = road.points
	var r: float = road.fillet
	var dense: Array = [pts[0]]
	var corners := []
	for i in range(1, pts.size() - 1):
		var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]; var c: Vector2 = pts[i + 1]
		var d1 := (a - b).normalized(); var d2 := (c - b).normalized()
		var turn := PI - absf(d1.angle_to(d2))
		if turn < 0.01:
			dense.append(b); continue
		var t := r * tan(turn * 0.5)
		var limit := 0.5 * minf(a.distance_to(b), b.distance_to(c))
		var clamped := t > limit
		if clamped: t = limit
		var rad := t / tan(turn * 0.5)
		var p1 := b + d1 * t; var p2 := b + d2 * t
		var bis := (d1 + d2).normalized()
		var centre := b + bis * (rad / cos(turn * 0.5))
		var s0 := (p1 - centre).angle(); var s1 := (p2 - centre).angle()
		var sweep := wrapf(s1 - s0, -PI, PI)
		var n := maxi(2, ceili(absf(sweep) * rad / step))
		for k in n + 1:
			dense.append(centre + Vector2.from_angle(s0 + sweep * k / n) * rad)
		corners.append({"at": b, "turn_deg": snappedf(rad_to_deg(turn), 0.1), "radius": snappedf(rad, 0.01), "clamped": clamped})
	dense.append(pts[pts.size() - 1])
	# Resample at `step`, then trim the ends.
	var out: Array = [dense[0]]
	var need := step
	for i in range(1, dense.size()):
		var p0: Vector2 = dense[i - 1]; var p1: Vector2 = dense[i]
		var seg := p0.distance_to(p1)
		var t := 0.0
		while seg - t >= need:
			t += need; need = step
			out.append(p0.lerp(p1, t / seg))
		need -= seg - t
	if (out[out.size() - 1] as Vector2).distance_to(dense[dense.size() - 1]) > 0.05: out.append(dense[dense.size() - 1])
	var trim: Array = road.get("trim", [0.0, 0.0])
	var a_n := int(roundf(float(trim[0]) / step)); var b_n := int(roundf(float(trim[1]) / step))
	out = out.slice(a_n, out.size() - b_n)
	return {"points": out, "corners": corners}

static func _tangent(pts: Array, i: int) -> Vector2:
	var a: Vector2 = pts[maxi(0, i - 1)]; var b: Vector2 = pts[mini(pts.size() - 1, i + 1)]
	return (b - a).normalized()

# ------------------------------------------------------------------ build
static func kit_materials() -> Dictionary:
	var out := {}
	var packed := load(KIT_PIECE) as PackedScene
	if packed == null: return out
	var inst := packed.instantiate()
	for mi in inst.find_children("*_LOD0", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			if mat != null: out[mat.resource_name] = mat
	inst.free()
	return out

## One ribbon strip (columns at `offsets` across) over centreline samples [i0, i1], relative to `origin` (Vector3).
static func _strip(st: SurfaceTool, ctr: Array, gen, pts: Array, i0: int, i1: int, offsets: Array, lift: float, origin: Vector3, uvf: Callable, every: int = 1) -> void:
	var rows := []
	var i := i0
	while true:
		rows.append(i)
		if i >= i1: break
		i = mini(i + every, i1)
	var base: int = ctr[0]
	var cols := offsets.size()
	for r in rows.size():
		var k: int = rows[r]
		var c: Vector2 = pts[k]
		var n := _tangent(pts, k).orthogonal()
		for o in offsets:
			var p: Vector2 = c + n * float(o)
			st.set_uv(uvf.call(float(o), float(k)))
			st.add_vertex(Vector3(p.x, mesh_height(gen, p) + lift, p.y) - origin)
	for r in rows.size() - 1:
		for q in cols - 1:
			var a := base + r * cols + q; var b := a + 1; var c2 := a + cols; var d := c2 + 1
			st.add_index(a); st.add_index(b); st.add_index(c2)
			st.add_index(b); st.add_index(d); st.add_index(c2)
	ctr[0] = base + rows.size() * cols

static func _near_junction(p: Vector2, junctions: Array) -> bool:
	for j in junctions:
		if p.distance_to(j) < JUNCTION_CLEAR: return true
	return false

## Builds the pieces for `roads` under `into` (a Node3D in the tree). Returns {pieces: [Node3D], tris_lod0, length}.
static func build_pieces(into: Node3D, gen, roads: Array, junctions: Array, mats: Dictionary) -> Dictionary:
	var pieces := []
	var tris := 0
	var length := 0.0
	var asphalt: Material = mats.get("CT_Asphalt"); var mark: Material = mats.get("CT_RoadMark")
	for road in roads:
		var cl := centreline(road)
		var pts: Array = cl.points
		var half: float = road.width * 0.5
		var cols0 := []; var nc := 9
		for q in nc: cols0.append(-half + road.width * q / (nc - 1))
		var cols1 := [-half, 0.0, half]
		var per := int(PIECE_LEN)
		var start := 0
		length += float(pts.size() - 1)
		while start < pts.size() - 1:
			var stop := mini(start + per, pts.size() - 1)
			var c: Vector2 = pts[start]
			var origin := Vector3(c.x, mesh_height(gen, c), c.y)
			var piece := Node3D.new(); piece.name = "%s_%03d" % [road.id, start / per]
			into.add_child(piece); piece.position = origin  # `into` sits at the origin
			for lv in [0, 1]:
				var am := ArrayMesh.new()
				var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
				var uv_asph := func(o: float, k: float) -> Vector2: return Vector2(o / 8.0 + 0.5, k / 8.0)
				_strip(st, [0], gen, pts, start, stop, cols0 if lv == 0 else cols1, float(road.lift) + (0.0 if lv == 0 else 0.06), origin, uv_asph, 1 if lv == 0 else 2)
				st.generate_normals(); st.generate_tangents(); st.set_material(asphalt)
				st.commit(am)
				if lv == 0:
					var ms := SurfaceTool.new(); ms.begin(Mesh.PRIMITIVE_TRIANGLES)
					var mctr := [0]
					var any := false
					# marks per sample run, skipping junction zones
					var run_start := -1
					for k in range(start, stop + 1):
						var ok := not _near_junction(pts[k], junctions)
						if ok and run_start < 0: run_start = k
						if (not ok or k == stop) and run_start >= 0:
							var run_end := k if ok else k - 1
							if run_end > run_start:
								any = true
								var ml := float(road.lift) + MARK_LIFT
								_strip(ms, mctr, gen, pts, run_start, run_end, [-0.1, 0.1], ml, origin, func(o: float, kk: float) -> Vector2: return Vector2(kk / 8.0, DASH_V[0] if o < 0.0 else DASH_V[1]))
								_strip(ms, mctr, gen, pts, run_start, run_end, [half - 0.22, half - 0.02], ml, origin, func(o: float, kk: float) -> Vector2: return Vector2(kk / 64.0, EDGE_V[1] if o > half - 0.1 else EDGE_V[0]))
								_strip(ms, mctr, gen, pts, run_start, run_end, [-half + 0.02, -half + 0.22], ml, origin, func(o: float, kk: float) -> Vector2: return Vector2(kk / 64.0, EDGE_V[1] if o < -half + 0.1 else EDGE_V[0]))
							run_start = -1
					if any:
						ms.generate_normals(); ms.set_material(mark)
						ms.commit(am)
				var mi := MeshInstance3D.new(); mi.name = "road_LOD%d" % lv; mi.mesh = am
				piece.add_child(mi)
				if lv == 0:
					for s in am.get_surface_count(): tris += am.surface_get_array_index_len(s) / 3
			piece.set_meta("road_id", road.id)
			pieces.append(piece)
			start = stop
	return {"pieces": pieces, "tris_lod0": tris, "length": snappedf(length, 0.1)}

## Map entry point (raid_world): builds "Roads" with merged chunks. Returns a report for build_result.
static func build(world: Node3D, gen, map_name: String) -> Dictionary:
	var roads := spec_for(map_name, gen.config)
	if roads.is_empty() or not enabled: return {"roads": 0}
	var root := Node3D.new(); root.name = "Roads"; world.add_child(root)
	var src := Node3D.new(); src.name = "RoadPieces"; root.add_child(src)
	var mats := kit_materials()
	var built := build_pieces(src, gen, roads, junctions_for(map_name), mats)
	var merged := Batch.merge(root, built.pieces, {"lod_ranges": LOD_RANGES, "source": "free"})
	src.queue_free()  # the empty 8 m piece nodes: the merged chunks are all that stays
	return {"roads": roads.size(), "length_m": built.length, "pieces": built.pieces.size(), "chunks": merged.chunks.size(),
		"surfaces_before": merged.surfaces_before, "surfaces_after": merged.surfaces_after, "no_shadow_surfaces": merged.no_shadow_surfaces,
		"tris_lod0": built.tris_lod0, "materials": mats.keys(), "validation": validate(gen, roads), "layout": validate_layout(gen)}

# ------------------------------------------------------------------ report-only validator (plan R1 step 1)
## Per road: length, corner fillets, U-turns, longitudinal grade over 4 m, cross grade edge to edge, the share of the
## centreline above the 12% dirt / 6% highway limits, and clearance from the POI building footprints. Report only:
## nothing here fails a raid (the corridors are draped, not graded, until the grading PR).
static func validate(gen, roads: Array) -> Dictionary:
	var out := {}
	for road in roads:
		var cl := centreline(road)
		var pts: Array = cl.points
		var half: float = road.width * 0.5
		var max_long := 0.0; var max_cross := 0.0; var over12 := 0; var over6 := 0; var n := 0
		var min_fp := INF
		for k in pts.size():
			var c: Vector2 = pts[k]
			var nrm := _tangent(pts, k).orthogonal()
			if k + 4 < pts.size():
				var g := absf(mesh_height(gen, pts[k + 4]) - mesh_height(gen, c)) / maxf(0.1, c.distance_to(pts[k + 4]))
				max_long = maxf(max_long, g); n += 1
				if g > 0.12: over12 += 1
				if g > 0.06: over6 += 1
			max_cross = maxf(max_cross, absf(mesh_height(gen, c + nrm * half) - mesh_height(gen, c - nrm * half)) / road.width)
			for poi in gen.pois:
				var d := c - (poi.at as Vector2)
				var gap := maxf(absf(d.x) - 7.0, absf(d.y) - 6.0) - half
				min_fp = minf(min_fp, gap)
		var uturns: Array = cl.corners.filter(func(x): return x.turn_deg >= 150.0)
		out[road.id] = {"class": road.class, "width_m": road.width, "length_m": float(pts.size() - 1), "corners": cl.corners,
			"uturns": uturns.size(), "clamped_fillets": cl.corners.filter(func(x): return x.clamped).size(),
			"max_long_grade": snappedf(max_long, 0.001), "max_cross_grade": snappedf(max_cross, 0.001),
			"pct_over_12": snappedf(100.0 * over12 / maxf(1, n), 0.1), "pct_over_6": snappedf(100.0 * over6 / maxf(1, n), 0.1),
			"min_footprint_gap_m": snappedf(min_fp, 0.01)}
	return out

## Report-only `validate_road_layout` for the existing trails (plan §2.2, R1 step 1): per committed route its length,
## corners >= 45 deg, U-turns (>= 150 deg) and the full-corridor (+/- 4 m) grades. Nothing here changes the map.
static func validate_layout(gen) -> Dictionary:
	var routes := []
	var total := 0.0; var uturns := []; var corners45 := 0; var worst := 0.0; var over12 := 0; var n := 0
	for ri in gen.routes.size():
		var r: Array = gen.routes[ri]
		var length := 0.0; var turns := []
		for i in r.size() - 1: length += (r[i] as Vector2).distance_to(r[i + 1])
		for i in range(1, r.size() - 1):
			var d1: Vector2 = r[i] - r[i - 1]; var d2: Vector2 = r[i + 1] - r[i]
			var t := rad_to_deg(absf(d1.angle_to(d2)))
			if t >= 45.0: corners45 += 1
			if t >= 150.0: uturns.append({"route": ri, "at": r[i], "turn_deg": snappedf(t, 0.1)})
			turns.append(snappedf(t, 0.1))
		var g_max := 0.0
		for i in r.size() - 1:
			var a: Vector2 = r[i]; var b: Vector2 = r[i + 1]; var dir := (b - a).normalized(); var nrm := dir.orthogonal()
			var s := 0.0
			while s + 4.0 <= a.distance_to(b):
				for off in [-4.0, 0.0, 4.0]:
					var p: Vector2 = a + dir * s + nrm * float(off)
					var g := absf(mesh_height(gen, p + dir * 4.0) - mesh_height(gen, p)) / 4.0
					g_max = maxf(g_max, g); n += 1
					if g > 0.12: over12 += 1
				s += 2.0
		worst = maxf(worst, g_max); total += length
		routes.append({"length_m": snappedf(length, 0.1), "turns_deg": turns, "max_corridor_grade": snappedf(g_max, 0.001)})
	return {"routes": routes, "total_length_m": snappedf(total, 0.1), "corners_ge_45": corners45, "uturns": uturns,
		"max_corridor_grade": snappedf(worst, 0.001), "pct_corridor_over_12": snappedf(100.0 * over12 / maxf(1, n), 0.1)}
