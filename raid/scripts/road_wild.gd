extends RefCounted
## Wild-map roads (road plan phase R1), Relay Ridge first. Builds vehicle-width road ribbons on the seeded terrain along
## the existing trail corridors, with Artie's city_road_kit materials (CT_Asphalt, CT_RoadMark) and the R0 chunk merge
## (road_batch.gd) from the start.
##
## PR 1 (this file's first cut): the paved main spine extract 0 <-> extract 1 plus the spawn link.
## - Corridors: every leg is an existing `routes()` segment. Along the legs the trail reserve (trees >= 6 m, rocks >= 4.8 m,
##   grass / shrubs >= 4 m from the line) already clears a 6.44 m carriageway; on the corner fillets the road leaves the
##   line by up to ~4.4 m, so clearance_grid() makes the generator's reserved() also keep props >= 0.5 m off the asphalt.
##   (Grading PR: the corridor terrain is regraded, see below; the props still sit on height_at.)
## - Vehicle width: two 3.22 m lanes (the kit's residential carriageway), > SUV 2.14 m + 0.5 m clearance each side.
## - Corners: centreline fillets, R 15 m for paved (RQ7 asks >= 12 m for D2), never cutting a leg past its middle.
## - Graded (grading PR): grade_plan() gives each road a profile <= GRADE_TARGET 9% (the average of the two Lipschitz
##   envelopes of the smoothed natural height, clamped to meet the pads and the junction); graded_height() makes the
##   terrain that profile across the carriageway + 1 m verge and blends it back to the natural terrain over a shoulder
##   of 4 m + 4 m per metre of cut / fill. POI pads (inside r - 2 m) and spawn / extraction cores (6 m) are left as built.
##   The ribbon still follows the terrain triangles (+LIFT). validate() / validate_layout() now return ok / failures:
##   grade <= 12% (plan §1.2), fillets >= MIN_TURN_RADIUS 12 m (RQ7), no U-turns; test_road_wild asserts them.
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
const EDGE_V := [0.609, 0.637]     # kit atlas solid_white rows 622-654 of 1024 (tools/road_layout.json), inset; u 0..1 per 8 m
static var enabled := true         # benches / review shots switch roads off for the "before" frame
# Grading (road plan R1 grading PR): cut / fill along the road corridor so vehicles see <= 12% (plan §1.2 dirt limit).
const GRADE_LIMIT := 0.12          # validator limit (asserted by test_road_wild)
const GRADE_TARGET := 0.09         # design profile slope; leaves room for fillet insides and the 2 m terrain triangles
const MIN_TURN_RADIUS := 12.0      # plan RQ7: D2 fillet >= 12 m; the paved spine itself uses PAVED_FILLET 15 m
const VERGE := 1.0                 # flat (graded) verge each side of the carriageway
const SHOULDER_MIN := 4.0          # blend from the graded corridor back to the natural terrain, metres
const SHOULDER_PER_M := 4.0        # + 4 m of blend per metre of cut / fill (max shoulder slope ~ 1.5 / 4 = 0.375)
const SHOULDER_MAX := 26.0
const LOOKUP_STEP := 4             # graded profile kept every 4 centreline metres
const LOOKUP_CELL := 8.0
const SOFTMIN_M := 1.5             # neighbouring profile segments blend over this distance (no seams inside curves)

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
								_strip(ms, mctr, gen, pts, run_start, run_end, [half - 0.22, half - 0.02], ml, origin, func(o: float, kk: float) -> Vector2: return Vector2(kk / 8.0, EDGE_V[1] if o > half - 0.1 else EDGE_V[0]))
								_strip(ms, mctr, gen, pts, run_start, run_end, [-half + 0.02, -half + 0.22], ml, origin, func(o: float, kk: float) -> Vector2: return Vector2(kk / 8.0, EDGE_V[1] if o < -half + 0.1 else EDGE_V[0]))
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
	var val := validate(gen, roads); var lay := validate_layout(gen)
	if not val.ok or not lay.ok: push_warning("road_wild: %s fails road validation (see build_result.roads)" % map_name)
	return {"roads": roads.size(), "length_m": built.length, "pieces": built.pieces.size(), "chunks": merged.chunks.size(),
		"surfaces_before": merged.surfaces_before, "surfaces_after": merged.surfaces_after, "no_shadow_surfaces": merged.no_shadow_surfaces,
		"tris_lod0": built.tris_lod0, "materials": mats.keys(), "validation": val, "layout": lay, "graded": not gen.road_grade.is_empty()}

# ------------------------------------------------------------------ validators (asserted since the grading PR)
## Per road: length, corner fillets, U-turns, longitudinal grade over 4 m on the exact terrain triangles, cross grade
## edge to edge, the share above the 12% / 6% limits, and clearance from the POI building footprints.
## `ok` / `failures`: grade <= GRADE_LIMIT everywhere, every fillet at the road's radius (>= MIN_TURN_RADIUS) and
## unclamped, no U-turn, footprints >= 2 m away. test_road_wild asserts ok on the shipped seed and the matrix seeds.
static func validate(gen, roads: Array) -> Dictionary:
	var out := {}
	var all_ok := true
	for road in roads:
		var cl := centreline(road)
		var pts: Array = cl.points
		var half: float = road.width * 0.5
		var max_long := 0.0; var max_cross := 0.0; var over12 := 0; var over6 := 0; var n := 0
		var min_fp := INF
		var worst_at := Vector2.ZERO
		for k in pts.size():
			var c: Vector2 = pts[k]
			var nrm := _tangent(pts, k).orthogonal()
			if k + 4 < pts.size():
				var g := absf(mesh_height(gen, pts[k + 4]) - mesh_height(gen, c)) / maxf(0.1, c.distance_to(pts[k + 4]))
				if g > max_long: max_long = g; worst_at = c
				n += 1
				if g > GRADE_LIMIT: over12 += 1
				if g > 0.06: over6 += 1
			max_cross = maxf(max_cross, absf(mesh_height(gen, c + nrm * half) - mesh_height(gen, c - nrm * half)) / road.width)
			for poi in gen.pois:
				var d := c - (poi.at as Vector2)
				var gap := maxf(absf(d.x) - 7.0, absf(d.y) - 6.0) - half
				min_fp = minf(min_fp, gap)
		var uturns: Array = cl.corners.filter(func(x): return x.turn_deg >= 150.0)
		var clamped: Array = cl.corners.filter(func(x): return x.clamped)
		var min_r := INF
		for c in cl.corners: min_r = minf(min_r, c.radius)
		var failures := []
		if max_long > GRADE_LIMIT: failures.append("grade %.3f > %.2f at %s" % [max_long, GRADE_LIMIT, worst_at])
		if not uturns.is_empty(): failures.append("%d U-turns" % uturns.size())
		if not clamped.is_empty(): failures.append("%d clamped fillets" % clamped.size())
		if min_r < MIN_TURN_RADIUS: failures.append("fillet radius %.1f < %.1f" % [min_r, MIN_TURN_RADIUS])
		if min_fp < 2.0: failures.append("footprint gap %.2f < 2" % min_fp)
		all_ok = all_ok and failures.is_empty()
		out[road.id] = {"class": road.class, "width_m": road.width, "length_m": float(pts.size() - 1), "corners": cl.corners,
			"uturns": uturns.size(), "clamped_fillets": clamped.size(), "min_radius_m": snappedf(min_r, 0.01) if min_r < INF else null,
			"max_long_grade": snappedf(max_long, 0.001), "max_cross_grade": snappedf(max_cross, 0.001),
			"pct_over_12": snappedf(100.0 * over12 / maxf(1, n), 0.1), "pct_over_6": snappedf(100.0 * over6 / maxf(1, n), 0.1),
			"min_footprint_gap_m": snappedf(min_fp, 0.01), "ok": failures.is_empty(), "failures": failures}
	out["ok"] = all_ok
	return out

## `validate_road_layout` for the committed trails (plan §2.2): per route its length, corners >= 45 deg, U-turns
## (>= 150 deg), the largest fillet each corner fits (tangent <= half of each leg, the whole leg at a route end) and the
## full-corridor (+/- 4 m) grades. Corners whose apex is on a pad (spawn, extraction, POI) are pad junctions / turnarounds
## and are listed but not held to the radius. `ok`: no U-turn and every other corner fits >= MIN_TURN_RADIUS. Trail
## grades off the roads stay report-only until the dirt roads are graded.
static func validate_layout(gen) -> Dictionary:
	var routes := []
	var total := 0.0; var uturns := []; var corners45 := 0; var worst := 0.0; var over12 := 0; var n := 0
	var min_fit := INF; var min_fit_at := Vector2.ZERO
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
			if t < 1.0: continue
			var on_pad := false
			for pad in gen.pads:
				if (r[i] as Vector2).distance_to(pad.at) <= pad.radius: on_pad = true
			if on_pad: continue
			var lp := d1.length() * (1.0 if i == 1 else 0.5); var ln := d2.length() * (1.0 if i == r.size() - 2 else 0.5)
			var fit := minf(lp, ln) / tan(deg_to_rad(t) * 0.5) if t < 179.9 else 0.0
			if fit < min_fit: min_fit = fit; min_fit_at = r[i]
		var g_max := 0.0
		for i in r.size() - 1:
			var a: Vector2 = r[i]; var b: Vector2 = r[i + 1]; var dir := (b - a).normalized(); var nrm := dir.orthogonal()
			var s := 0.0
			while s + 4.0 <= a.distance_to(b):
				for off in [-4.0, 0.0, 4.0]:
					var p: Vector2 = a + dir * s + nrm * float(off)
					var g := absf(mesh_height(gen, p + dir * 4.0) - mesh_height(gen, p)) / 4.0
					g_max = maxf(g_max, g); n += 1
					if g > GRADE_LIMIT: over12 += 1
				s += 2.0
		worst = maxf(worst, g_max); total += length
		routes.append({"length_m": snappedf(length, 0.1), "turns_deg": turns, "max_corridor_grade": snappedf(g_max, 0.001)})
	var failures := []
	if not uturns.is_empty(): failures.append("%d U-turns" % uturns.size())
	if min_fit < MIN_TURN_RADIUS: failures.append("corner at %s fits only R %.1f < %.1f" % [min_fit_at, min_fit, MIN_TURN_RADIUS])
	return {"routes": routes, "total_length_m": snappedf(total, 0.1), "corners_ge_45": corners45, "uturns": uturns,
		"min_fit_radius_m": snappedf(min_fit, 0.1) if min_fit < INF else 0.0, "min_turn_radius_m": MIN_TURN_RADIUS,
		"max_corridor_grade": snappedf(worst, 0.001), "pct_corridor_over_12": snappedf(100.0 * over12 / maxf(1, n), 0.1),
		"ok": failures.is_empty(), "failures": failures}

# ------------------------------------------------------------------ grading (cut / fill along the corridor)
## Largest g-Lipschitz function under h (lower = false: smallest above h) by two distance-transform passes.
static func _envelope(h: PackedFloat64Array, s: PackedFloat64Array, g: float, upper: bool) -> PackedFloat64Array:
	var out := h.duplicate()
	var n := out.size()
	for i in range(1, n):
		var lim := out[i - 1] + (g if upper else -g) * (s[i] - s[i - 1])
		out[i] = minf(out[i], lim) if upper else maxf(out[i], lim)
	for i in range(n - 2, -1, -1):
		var lim := out[i + 1] + (g if upper else -g) * (s[i + 1] - s[i])
		out[i] = minf(out[i], lim) if upper else maxf(out[i], lim)
	return out

## Graded profile for one centreline: smoothed natural height, pulled to slope <= g by averaging the two Lipschitz
## envelopes, then clamped into the cones of the anchors (pad heights, the junction height) so it meets them exactly.
static func _profile(h0: PackedFloat64Array, s: PackedFloat64Array, anchors: Dictionary, g: float, bounds: Dictionary = {}) -> PackedFloat64Array:
	var n := h0.size()
	var sm := PackedFloat64Array(); sm.resize(n)
	for i in n:
		var acc := 0.0; var c := 0
		for k in range(maxi(0, i - 8), mini(n, i + 9)): acc += h0[k]; c += 1
		sm[i] = acc / c
	for i in anchors: sm[i] = anchors[i]
	var lo := _envelope(sm, s, g, true); var hi := _envelope(sm, s, g, false)
	var f := PackedFloat64Array(); f.resize(n)
	for i in n: f[i] = 0.5 * (lo[i] + hi[i])
	if anchors.is_empty() and bounds.is_empty(): return f
	var up := PackedFloat64Array(); var dn := PackedFloat64Array(); up.resize(n); dn.resize(n)
	for i in n:
		up[i] = anchors[i] if anchors.has(i) else (bounds[i][1] if bounds.has(i) else INF)
		dn[i] = anchors[i] if anchors.has(i) else (bounds[i][0] if bounds.has(i) else -INF)
	up = _envelope(up, s, g, true); dn = _envelope(dn, s, g, false)
	for i in n: f[i] = clampf(f[i], dn[i], up[i]) if dn[i] <= up[i] else 0.5 * (dn[i] + up[i])
	return f

## Pads the grading leaves alone: POI pads inside radius - 2 m (buildings, loot), spawn / extraction pads inside 6 m.
static func _pad_guard(gen) -> Array:
	var out := []
	for pad in gen.pads:
		var poi: bool = not (String(pad.id).begins_with("extract") or pad.id == "spawn")
		var inner: float = pad.radius - 2.0 if poi else 6.0
		out.append({"at": pad.at, "inner": inner, "outer": inner + 4.0 if poi else 9.0, "radius": pad.radius, "h": gen.base_height(pad.at)})
	return out

## Build the grading plan for the generator (called from its _init, before any terrain is sampled). Uses
## gen.pad_height_at (terrain without roads). {} when the map has no roads.
static func grade_plan(gen) -> Dictionary:
	var specs := spec_for(gen.map_name(), gen.config)
	if specs.is_empty(): return {}
	var guards := _pad_guard(gen)
	var roads := []
	var cells := {}
	var spine_pts: Array = []; var spine_f := PackedFloat64Array()
	# flat per-segment arrays for graded_height (one entry per 4 m lookup segment of every road)
	var seg := {"a": PackedVector2Array(), "ab": PackedVector2Array(), "il": PackedFloat64Array(), "fa": PackedFloat64Array(),
		"fb": PackedFloat64Array(), "wa": PackedFloat64Array(), "wb": PackedFloat64Array(), "core": PackedFloat64Array()}
	for ri in specs.size():
		var road: Dictionary = specs[ri]
		var pts: Array = centreline(road).points
		var n := pts.size()
		var s := PackedFloat64Array(); s.resize(n)
		var h0 := PackedFloat64Array(); h0.resize(n)
		for i in n:
			s[i] = 0.0 if i == 0 else s[i - 1] + (pts[i] as Vector2).distance_to(pts[i - 1])
			h0[i] = gen.pad_height_at(pts[i])
		var anchors := {0: h0[0]}
		# samples on a pad stay at the pad height
		for i in n:
			for gd in guards:
				if (pts[i] as Vector2).distance_to(gd.at) < gd.radius: anchors[i] = gd.h
		# a road ending on the spine meets the spine's graded height
		var last: Vector2 = pts[n - 1]
		if ri > 0 and spine_pts.size() > 0:
			var best := 0; var bd := INF
			for k in spine_pts.size():
				var d := last.distance_to(spine_pts[k])
				if d < bd: bd = d; best = k
			if bd < 2.0: anchors[n - 1] = spine_f[best]
			else: anchors[n - 1] = h0[n - 1]
		else: anchors[n - 1] = h0[n - 1]
		# On the spine, each junction is held within reach of the branch road's far end (its pad height +/- g * length),
		# so the branch can meet both ends at <= GRADE_TARGET.
		var bounds := {}
		if ri == 0:
			for rj in range(1, specs.size()):
				var br: Dictionary = specs[rj]
				var bpts: Array = centreline(br).points
				var far: Vector2 = bpts[0]; var j: Vector2 = bpts[bpts.size() - 1]
				var blen := 0.0
				for k in range(1, bpts.size()): blen += (bpts[k] as Vector2).distance_to(bpts[k - 1])
				var hf: float = gen.pad_height_at(far)
				var best := 0; var bd := INF
				for k in n:
					var d := j.distance_to(pts[k])
					if d < bd: bd = d; best = k
				if bd < 2.0: bounds[best] = [hf - GRADE_TARGET * blen * 0.9, hf + GRADE_TARGET * blen * 0.9]
		var f := _profile(h0, s, anchors, GRADE_TARGET, bounds)
		if ri == 0: spine_pts = pts; spine_f = f
		# shoulder width from the worst cut / fill at the corridor edges, dilated along the road
		var half: float = road.width * 0.5
		var core := half + VERGE
		var dh := PackedFloat64Array(); dh.resize(n)
		for i in n:
			var nrm := _tangent(pts, i).orthogonal()
			var p: Vector2 = pts[i]
			dh[i] = maxf(absf(f[i] - h0[i]), maxf(absf(f[i] - gen.pad_height_at(p + nrm * core)), absf(f[i] - gen.pad_height_at(p - nrm * core))))
		var ws := PackedFloat64Array(); ws.resize(n)
		for i in n:
			var m := 0.0
			for k in range(maxi(0, i - 12), mini(n, i + 13)): m = maxf(m, dh[k])
			ws[i] = clampf(SHOULDER_MIN + SHOULDER_PER_M * m, SHOULDER_MIN, SHOULDER_MAX)
		# keep every LOOKUP_STEP-th sample (and the last)
		var idx := []
		for i in range(0, n, LOOKUP_STEP): idx.append(i)
		if idx[idx.size() - 1] != n - 1: idx.append(n - 1)
		var lp := PackedVector2Array(); var lf := PackedFloat64Array(); var lw := PackedFloat64Array()
		for i in idx: lp.append(pts[i]); lf.append(f[i]); lw.append(ws[i])
		var entry := {"id": road.id, "pts": lp, "f": lf, "ws": lw, "core": core, "profile": f, "h0": h0, "s": s}
		roads.append(entry)
		for i in lp.size() - 1:
			var gi: int = seg.a.size()
			var a: Vector2 = lp[i]; var b: Vector2 = lp[i + 1]
			seg.a.append(a); seg.ab.append(b - a); seg.il.append(1.0 / maxf((b - a).length_squared(), 1e-6))
			seg.fa.append(lf[i]); seg.fb.append(lf[i + 1]); seg.wa.append(lw[i]); seg.wb.append(lw[i + 1]); seg.core.append(core)
			var reach := core + maxf(lw[i], lw[i + 1]) + SOFTMIN_M * 4.0
			var x0 := floori((minf(a.x, b.x) - reach) / LOOKUP_CELL); var x1 := floori((maxf(a.x, b.x) + reach) / LOOKUP_CELL)
			var z0 := floori((minf(a.y, b.y) - reach) / LOOKUP_CELL); var z1 := floori((maxf(a.y, b.y) + reach) / LOOKUP_CELL)
			for z in range(z0, z1 + 1):
				for x in range(x0, x1 + 1):
					# keep the segment only if it can reach this 8 m cell
					var cc := Vector2((x + 0.5) * LOOKUP_CELL, (z + 0.5) * LOOKUP_CELL)
					if cc.distance_to(Geometry2D.get_closest_point_to_segment(cc, a, b)) > reach + LOOKUP_CELL * 0.7072: continue
					var k := Vector2i(x, z)
					if not cells.has(k): cells[k] = PackedInt32Array()
					var arr: PackedInt32Array = cells[k]; arr.append(gi); cells[k] = arr
	return {"roads": roads, "cells": cells, "guards": guards, "seg": seg}

## Graded terrain height at p given the pad terrain h there. Inside the corridor (carriageway + verge) the height is
## the road profile; across the shoulder it blends back to h with a smoothstep; pad cores are left untouched.
static func graded_height(plan: Dictionary, p: Vector2, h: float) -> float:
	var cand = plan.cells.get(Vector2i(floori(p.x / LOOKUP_CELL), floori(p.y / LOOKUP_CELL)))
	if cand == null: return h
	var seg: Dictionary = plan.seg
	var A: PackedVector2Array = seg.a; var AB: PackedVector2Array = seg.ab; var IL: PackedFloat64Array = seg.il
	var FA: PackedFloat64Array = seg.fa; var FB: PackedFloat64Array = seg.fb; var WA: PackedFloat64Array = seg.wa
	var WB: PackedFloat64Array = seg.wb; var CO: PackedFloat64Array = seg.core
	# online softmin over the candidate segments (rescaled whenever a nearer one turns up)
	var dmin := INF; var sw := 0.0; var F := 0.0; var WS := 0.0; var C := 0.0
	for gi: int in cand:
		var a: Vector2 = A[gi]; var ab: Vector2 = AB[gi]
		var t := clampf((p - a).dot(ab) * IL[gi], 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		var ws := WA[gi] + (WB[gi] - WA[gi]) * t
		var co: float = CO[gi]
		if d >= co + ws + SOFTMIN_M * 4.0: continue
		var f := FA[gi] + (FB[gi] - FA[gi]) * t
		if d < dmin:
			var r := exp(-(dmin - d) / SOFTMIN_M) if dmin < INF else 0.0
			sw *= r; F *= r; WS *= r; C *= r
			dmin = d
		var e := exp(-(d - dmin) / SOFTMIN_M)
		sw += e; F += e * f; WS += e * ws; C += e * co
	if sw <= 0.0: return h
	F /= sw; WS /= sw; C /= sw
	var w := 1.0 - smoothstep(C, C + WS, dmin)
	if w <= 0.0: return h
	for gd in plan.guards:
		var dist := p.distance_to(gd.at)
		if dist < gd.outer: w *= smoothstep(gd.inner, gd.outer, dist)
	return lerpf(h, F, w)
