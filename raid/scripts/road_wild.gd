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
## Dirt PR: Artie's P1 roadside pieces (assets/city_road_kit/r1_roadside) draped per vertex on the graded terrain:
## - d2_east (D2, 6 m + verges): paved-to-dirt T on the spine at (-120, 18), 4 m off the West Substation pad, a dirt
##   Y at (-8, 20) whose south arm (d2_relay) ends on the Relay Tower pad, east and south to the Research Annex and a
##   24 m pad turnaround. d1_weather (D1, 3 m): E0 pad to the Weather Station pad with a passing bay on the long leg.
##   The paved spine now breaks up into dirt over its last 12 m into the E0 pad (r1_dirt_to_paved_8m + a D2 fade).
## - Runs are 4 m pieces bent along the filleted centreline (stretched <= ~12% to fill a gap exactly), fades put their
##   flat end on every junction snap, the turnaround entry and road ends. Junctions / turnaround are placed rigidly
##   (the T bends with the spine). Every vertex sits at mesh_height + its own y + lift, so seams meet in height.
## - Same grading (grade_plan) and validators (12%, R >= 12 m) as the paved roads; road_batch merges everything.
## - Gravel shoulders beside the spine ribbon next to the T and the paved end; edge skirts where the ribbon edge
##   stands > SKIRT_DROP over the terrain 0.5 m out.
const Batch = preload("res://raid/scripts/road_batch.gd")
const KIT_PIECE := "res://assets/city_road_kit/v1/city_road_res_8m.gltf"
const PAVED_WIDTH := 6.44          # kit residential carriageway (2 x 3.22 m)
const PAVED_FILLET := 15.0
const PIECE_LEN := 8.0
const LIFT := 0.06                 # asphalt over the terrain triangles
const LINK_LIFT := 0.05            # a road joining another sits under it at the junction
const MARK_LIFT := 0.012           # road marks over the asphalt (kit: 6 mm)
const JUNCTION_CLEAR := 6.0        # no road marks this close to a junction
const LOD_RANGES := [48.0]          # LOD0 -> LOD1 (was 70 m; the dirt runs' 2,880-tri rut geometry is 17x lighter at LOD1)
const DASH_V := [0.6445, 0.6758]   # kit atlas rows: centre dash (u 0..1 per 8 m)
const EDGE_V := [0.609, 0.637]     # kit atlas solid_white rows 622-654 of 1024 (tools/road_layout.json), inset; u 0..1 per 8 m
static var enabled := true         # benches / review shots switch roads off for the "before" frame
# Dirt roads (dirt PR)
const DIRT_DIR := "res://assets/city_road_kit/r1_roadside/"
const D2_WIDTH := 6.0              # D2 packed earth (the piece adds 1 m gravel verges: 8 m corridor)
const D1_WIDTH := 3.0              # D1 track (0.5 m verges: 4 m corridor)
const DIRT_FILLET := 12.0          # RQ7 minimum
const DIRT_LIFT := 0.11            # rut floors (-0.10) stay ~1 cm over the terrain; the -0.18 / -0.20 lips hide the edge
const T_LIFT := 0.075              # T junction asphalt 1.5 cm over the spine ribbon, ramping to DIRT_LIFT on the arm
const SHOULDER_LIFT := 0.05        # gravel shoulder top just under the ribbon edge
const SKIRT_DROP := 0.10           # edge skirt where the ribbon edge stands this far over the terrain 0.5 m out
const SHOULDER_SPAN := 16.0        # shoulders this far along the spine each side of the T (and past the paved end)
const GRID_S := 24.0               # d2_east station of the cattle grid (from the turnaround disc centre; the disc ends at 12 m)
const GRID_LEN := 4.0              # the grid's run (r1_cattle_grid_6m4, z 0..4); the road under it is cut, fades on both sides
const T_ARM := 5.25
const Y_ARM := 9.0
const Y_STEM := 6.0
const Y_ANGLE := 32.0
const TURN_R := 12.0
const PAVED_END := 12              # spine metres at the E0 end that are dirt (8 m transition + 4 m fade)
static var dirt_enabled := true
# Cinder Basin (cinder roads PR; defaults noted in the PR)
const CINDER := "Cinder Basin"
const CINDER_SPINE := [Vector2.ZERO, Vector2(118, -60), Vector2(31, -60), Vector2(-69, -56)]   # [0] = extraction 1
const CINDER_T := Vector2(62, -60)        # the D2 arm's T on the spine
const CINDER_D2_BEND := Vector2(62, 14)
const CINDER_TURN := Vector2(84, 24)      # D2 turnaround pad centre
const CINDER_D1 := [Vector2(82, 111), Vector2(-5, 96)]   # after the start 12 m out of the spawn core
const CINDER_D1_SPAWN_GAP := 12.0
const CINDER_BAY_S := 14.0
const CINDER_BAY_SIDE := 1.0
const ASH_EDGE_STEP := 10.0               # Cinder ash edge cards: one 2 m card every 10 m along each paved edge (a / b alternating)
const ASH_RUT_STEP := 3                   # Cinder ash rut cards: on every 3rd D2 run piece, one rut (cycling the four)
const ASH_RUTS := [-2.4, 0.6, 2.4, -0.6]  # D2 rut centrelines (m from the road centreline)
const CINDER_SKIN := "res://assets/city_road_kit/cinder_skin.gd"
const ASH_LIFT := 0.06                    # edge cards: the asphalt LIFT (the card's own +0.006 puts it over the ribbon)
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
	if map_name == CINDER: return _cinder_spec(config)
	if map_name != "Relay Ridge": return []
	var e0: Vector2 = config.EXTRACTS[0]; var e1: Vector2 = config.EXTRACTS[1]; var sp: Vector2 = config.SPAWN
	var j := Vector2(-90, 100)
	var spine := {"id": "spine", "class": "paved", "width": PAVED_WIDTH, "fillet": PAVED_FILLET, "lift": LIFT, "trim": [6.0, 6.0],
			"points": [e0, Vector2(-132, -58), Vector2(-120, 18), Vector2(-120, 100), j, Vector2(0, 112), Vector2(76, 78), e1]}
	var out := [spine,
		{"id": "spawn_link", "class": "paved", "width": PAVED_WIDTH, "fillet": PAVED_FILLET, "lift": LINK_LIFT, "trim": [4.0, 0.0],
			"points": [sp, j]}]
	if not dirt_enabled: return out
	spine["ribbon_skip"] = PAVED_END
	# T on the spine's west leg; the D2 arm leaves east (+x) along the spine normal for its last 14 m
	var t := _attach(spine, Vector2(-120, 18))
	var tn: Vector2 = t.n if (t.n as Vector2).x > 0.0 else -(t.n as Vector2)
	var fork := Vector2(-8, 20)
	var h := (fork - Vector2(-40, 26)).normalized()
	var tc := Vector2(100, -56)
	out.append({"id": "d2_east", "class": "dirt", "kind": "d2", "width": D2_WIDTH, "fillet": DIRT_FILLET, "lift": DIRT_LIFT,
		"trim": [0.0, 0.0], "clear_half": 4.0, "grid_s": GRID_S,
		"points": [tc, Vector2(84, -55), Vector2(35, -52), Vector2(32, 16), fork + y_branch(h, -1.0) * 14.0, fork,
			Vector2(-40, 26), Vector2(-83, 22), (t.p as Vector2) + tn * 14.0, t.p],
		"start": {"kind": "turnaround", "at": tc}, "end": {"kind": "t", "at": t.p, "side": tn},
		"y": {"at": fork, "heading": h, "arm": -1.0}, "disc": {"at": tc, "r": TURN_R}})
	out.append({"id": "d2_relay", "class": "dirt", "kind": "d2", "width": D2_WIDTH, "fillet": DIRT_FILLET, "lift": DIRT_LIFT,
		"trim": [0.0, 0.0], "clear_half": 4.0, "points": [fork + y_branch(h, 1.0) * 21.0, fork],
		"start": {"kind": "fade"}, "end": {"kind": "y", "at": fork, "heading": h, "arm": 1.0}})
	out.append({"id": "d1_weather", "class": "dirt", "kind": "d1", "width": D1_WIDTH, "fillet": DIRT_FILLET, "lift": DIRT_LIFT,
		"trim": [0.0, 0.0], "clear_half": 2.0,
		"points": [Vector2(-116, -114), Vector2(-100, -62), Vector2(-74, -64), Vector2(-62, -72)],
		"start": {"kind": "fade"}, "end": {"kind": "fade"}, "bay": {"s": 16.0, "side": 1.0}})
	return out

## Cinder Basin (cinder roads PR): the same road classes, pieces, grading and validators as Relay Ridge, on Cinder's trails.
## - spine (paved): extraction 1 (122, -115) north to the basin road at (118, -60), then west along the z = -60 trail past
##   the Echo Cistern forecourt (31, -60) to the Obsidian Archive forecourt (-69, -56). (The trail on to extraction 0 crosses
##   the Glasskiln campus pad, r 45, which grading leaves as built, so the spine stops at the Archive.)
## - d2_sump (D2): paved-to-dirt T on the spine at (62, -60), north up the (62, -40) .. (62, 14) trail, then east to a 24 m pad
##   turnaround at (84, 24) beside the Wreckwater Sump forecourt (89, 14) (disc 26 m clear of the sump pad).
## - d1_caravan (D1): 12 m out of the spawn core along the spawn -> Siltway Caravan -> Helion trail, past the caravan forecourt
##   (82, 108) to the Helion forecourt (-5, 94), with a passing bay (the parked buggy's) on the first leg.
## Road ids carry the map in `map` so the sites / props tables can tell the maps apart.
static func _cinder_spec(config) -> Array:
	var e1: Vector2 = config.EXTRACTS[1]; var sp: Vector2 = config.SPAWN
	var spine := {"id": "spine", "map": CINDER, "class": "paved", "width": PAVED_WIDTH, "fillet": PAVED_FILLET, "lift": LIFT, "trim": [6.0, 4.0],
		"points": CINDER_SPINE.duplicate()}
	spine.points[0] = e1
	var out := [spine]
	if not dirt_enabled: return out
	var t := _attach(spine, CINDER_T)
	var tn: Vector2 = t.n if (t.n as Vector2).y > 0.0 else -(t.n as Vector2)
	out.append({"id": "d2_sump", "map": CINDER, "class": "dirt", "kind": "d2", "width": D2_WIDTH, "fillet": DIRT_FILLET, "lift": DIRT_LIFT,
		"trim": [0.0, 0.0], "clear_half": 4.0,
		"points": [CINDER_TURN, CINDER_D2_BEND, (t.p as Vector2) + tn * 14.0, t.p],
		"start": {"kind": "turnaround", "at": CINDER_TURN}, "end": {"kind": "t", "at": t.p, "side": tn}, "disc": {"at": CINDER_TURN, "r": TURN_R}})
	var d1_start: Vector2 = sp + (CINDER_D1[0] - sp).normalized() * CINDER_D1_SPAWN_GAP
	out.append({"id": "d1_caravan", "map": CINDER, "class": "dirt", "kind": "d1", "width": D1_WIDTH, "fillet": DIRT_FILLET, "lift": DIRT_LIFT,
		"trim": [0.0, 0.0], "clear_half": 2.0, "points": [d1_start] + CINDER_D1,
		"start": {"kind": "fade"}, "end": {"kind": "fade"}, "bay": {"s": CINDER_BAY_S, "side": CINDER_BAY_SIDE}})
	return out

## Unit direction of a Y junction arm: heading h is the Y's local +Z (stem -> fork); side +1 = snap_ne (local +X).
static func y_branch(h: Vector2, side: float) -> Vector2:
	var a := deg_to_rad(Y_ANGLE)
	return h * cos(a) + h.orthogonal() * (side * sin(a))

## Nearest 1 m centreline sample of `road` to `near`: {p, n (left-hand normal), s (sample index)}.
static func _attach(road: Dictionary, near: Vector2) -> Dictionary:
	var pts: Array = centreline(road).points
	var best := 0; var bd := INF
	for k in pts.size():
		var d := near.distance_to(pts[k])
		if d < bd: bd = d; best = k
	return {"p": pts[best], "n": _tangent(pts, best).orthogonal(), "s": best}

## Spine junctions that keep the ribbon marks clear (spawn link; the dirt T at (-120, 18), exact point from the spec).
static func junctions_for(map_name: String, roads: Array = []) -> Array:
	if map_name == CINDER:
		if roads.is_empty(): roads = spec_for(CINDER, preload("res://raid/scripts/cinder_config.gd").new())
		return roads.filter(func(r): return r.has("end") and r.end.kind == "t").map(func(r): return r.end.at)
	if map_name != "Relay Ridge": return []
	var out := [Vector2(-90, 100)]
	for r in roads:
		if r.has("end") and r.end.kind == "t": out.append(r.end.at)
	if roads.is_empty() and dirt_enabled: out.append(Vector2(-120, 18))
	return out

## Prop clearance for the generator's reserved(): 1 m cell -> distance from the cell centre to the nearest road edge,
## for cells within 6 m of an edge. Empty when the map has no roads.
static func clearance_grid(map_name: String, config) -> Dictionary:
	var grid := {}
	for road in spec_for(map_name, config):
		var half: float = road.get("clear_half", road.width * 0.5)
		var pts: Array = centreline(road).points
		var discs := []
		if road.has("disc"): discs.append([road.disc.at, road.disc.r])
		if road.has("bay"):
			var k0 := int(road.bay.s) + 6
			discs.append([(pts[k0] as Vector2) + _tangent(pts, k0).orthogonal() * (3.5 * float(road.bay.side)), 6.5])
		for c in pts: discs.append([c, half])
		for dc in discs:
			var p: Vector2 = dc[0]; var r: float = dc[1]
			var reach := r + 6.0
			for z in range(floori(p.y - reach), floori(p.y + reach) + 1):
				for x in range(floori(p.x - reach), floori(p.x + reach) + 1):
					var d := Vector2(x + 0.5, z + 0.5).distance_to(p) - r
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
		if road.class != "paved": continue
		var cl := centreline(road)
		var pts: Array = cl.points
		var half: float = road.width * 0.5
		var cols0 := []; var nc := 9
		for q in nc: cols0.append(-half + road.width * q / (nc - 1))
		var cols1 := [-half, 0.0, half]
		var per := int(PIECE_LEN)
		var start: int = road.get("ribbon_skip", 0)
		length += float(pts.size() - 1 - start)
		while start < pts.size() - 1:
			var stop := mini(start + per, pts.size() - 1)
			var c: Vector2 = pts[start]
			var origin := Vector3(c.x, mesh_height(gen, c), c.y)
			var piece := Node3D.new(); piece.name = "%s_%03d" % [road.id, (start - int(road.get("ribbon_skip", 0))) / per]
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
	var built := build_pieces(src, gen, roads, junctions_for(map_name, roads), mats)
	var dirt := build_dirt(src, gen, roads)
	var merged := Batch.merge(root, built.pieces + dirt.pieces, {"lod_ranges": LOD_RANGES, "source": "free"})
	src.queue_free()  # the empty 8 m piece nodes: the merged chunks are all that stays
	var skinned := skin(root, map_name)
	var val := validate(gen, roads); var lay := validate_layout(gen)
	if not val.ok or not lay.ok: push_warning("road_wild: %s fails road validation (see build_result.roads)" % map_name)
	return {"roads": roads.size(), "length_m": built.length, "pieces": built.pieces.size() + dirt.pieces.size(), "chunks": merged.chunks.size(),
		"dirt": {"pieces": dirt.pieces.size(), "counts": dirt.counts, "tris_lod0": dirt.tris_lod0, "tris_lod1": dirt.tris_lod1},
		"surfaces_before": merged.surfaces_before, "surfaces_after": merged.surfaces_after, "no_shadow_surfaces": merged.no_shadow_surfaces,
		"tris_lod0": built.tris_lod0 + dirt.tris_lod0, "ribbon_tris_lod0": built.tris_lod0, "materials": mats.keys(), "validation": val, "layout": lay, "graded": not gen.road_grade.is_empty(), "skinned_surfaces": skinned}

## Cinder Basin only: Artie's material swap (assets/city_road_kit/cinder_skin.gd) on the merged chunks under `root`, kerb /
## barrier concrete left alone (enabled_concrete = false). Relay Ridge is never skinned. Returns the overridden surfaces.
static func skin(root: Node, map_name: String) -> int:
	if map_name != CINDER: return 0
	var Skin = load(CINDER_SKIN)
	Skin.enabled_concrete = false
	return Skin.apply(root)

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
		up[i] = anchors[i] if anchors.has(i) else INF
		dn[i] = anchors[i] if anchors.has(i) else -INF
	up = _envelope(up, s, g, true); dn = _envelope(dn, s, g, false)
	if not bounds.is_empty():
		# the anchors (pads, ends) win: a junction bound is cut to what they leave reachable
		var up2 := PackedFloat64Array(); var dn2 := PackedFloat64Array(); up2.resize(n); dn2.resize(n)
		for i in n:
			up2[i] = anchors[i] if anchors.has(i) else INF
			dn2[i] = anchors[i] if anchors.has(i) else -INF
			if bounds.has(i) and not anchors.has(i):
				var blo := maxf(float(bounds[i][0]), dn[i]); var bhi := minf(float(bounds[i][1]), up[i])
				if blo > bhi: blo = clampf(0.5 * (float(bounds[i][0]) + float(bounds[i][1])), dn[i], up[i]); bhi = blo
				up2[i] = bhi; dn2[i] = blo
		up = _envelope(up2, s, g, true); dn = _envelope(dn2, s, g, false)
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
	var planned := []  # [centreline points, graded profile] of the roads done so far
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
		# a turnaround disc is flat at the road end's natural height
		if road.has("disc"):
			for i in n:
				if (pts[i] as Vector2).distance_to(road.disc.at) <= road.disc.r: anchors[i] = h0[0]
		# a road ending on an earlier road (spine, or a dirt road's Y) meets that road's graded height
		anchors[n - 1] = h0[n - 1]
		var last: Vector2 = pts[n - 1]
		var bd_last := 2.0
		for pr in planned:  # the parent's 4 m lookup profile (what graded_height gives there), not its 1 m samples
			var lpp: PackedVector2Array = pr[0]; var lff: PackedFloat64Array = pr[1]
			for k in lpp.size() - 1:
				var la: Vector2 = lpp[k]; var lab: Vector2 = lpp[k + 1] - la
				var lt := clampf((last - la).dot(lab) / maxf(lab.length_squared(), 1e-9), 0.0, 1.0)
				var d := last.distance_to(la + lab * lt)
				if d < bd_last: bd_last = d; anchors[n - 1] = lerpf(lff[k], lff[k + 1], lt)
		# Each junction on this road is held within reach of the branch road's far end (its pad height +/- g * length),
		# so the branch can meet both ends at <= GRADE_TARGET.
		var bounds := {}
		for rj in range(ri + 1, specs.size()):
			var br: Dictionary = specs[rj]
			var bpts: Array = centreline(br).points
			var far: Vector2 = bpts[0]; var j: Vector2 = bpts[bpts.size() - 1]
			var blen := 0.0  # the branch's length off the pads (its pad samples are pinned to the pad height)
			for k in range(1, bpts.size()):
				var pinned := false
				for gd in guards:
					if (bpts[k] as Vector2).distance_to(gd.at) < gd.radius or (bpts[k - 1] as Vector2).distance_to(gd.at) < gd.radius: pinned = true
				if not pinned: blen += (bpts[k] as Vector2).distance_to(bpts[k - 1])
			var hf: float = gen.pad_height_at(far)
			var best := 0; var bd := INF
			for k in n:
				var d := j.distance_to(pts[k])
				if d < bd: bd = d; best = k
			if bd < 2.0: bounds[best] = [hf - GRADE_TARGET * blen * 0.9, hf + GRADE_TARGET * blen * 0.9]
		var f := _profile(h0, s, anchors, GRADE_TARGET, bounds)
		# shoulder width from the worst cut / fill at the corridor edges, dilated along the road
		var half: float = road.width * 0.5
		var core := half + VERGE
		var dh := PackedFloat64Array(); dh.resize(n)
		for i in n:
			var nrm := _tangent(pts, i).orthogonal()
			var p: Vector2 = pts[i]
			dh[i] = maxf(absf(f[i] - h0[i]), maxf(absf(f[i] - gen.pad_height_at(p + nrm * core)), absf(f[i] - gen.pad_height_at(p - nrm * core))))
		# a turnaround disc sits on one level but its rim can stand well off the natural ground: size its shoulder
		# from the worst cut / fill around the whole rim (rings at the rim and half way in), not just the road end
		var disc_m := 0.0
		if road.has("disc"):
			var dc: Vector2 = road.disc.at
			for rr: float in [float(road.disc.r) + VERGE, (float(road.disc.r) + VERGE) * 0.5]:
				for a in 24:
					var q: Vector2 = dc + Vector2.from_angle(TAU * float(a) / 24.0) * float(rr)
					disc_m = maxf(disc_m, absf(f[0] - gen.pad_height_at(q)))
		var ws := PackedFloat64Array(); ws.resize(n)
		for i in n:
			var m := 0.0
			for k in range(maxi(0, i - 12), mini(n, i + 13)): m = maxf(m, dh[k])
			if road.has("disc") and (pts[i] as Vector2).distance_to(road.disc.at) <= float(road.disc.r) + VERGE + 4.0: m = maxf(m, disc_m)
			ws[i] = clampf(SHOULDER_MIN + SHOULDER_PER_M * m, SHOULDER_MIN, SHOULDER_MAX)
		# keep every LOOKUP_STEP-th sample (and the last)
		var idx := []
		for i in range(0, n, LOOKUP_STEP): idx.append(i)
		if idx[idx.size() - 1] != n - 1: idx.append(n - 1)
		var lp := PackedVector2Array(); var lf := PackedFloat64Array(); var lw := PackedFloat64Array()
		for i in idx: lp.append(pts[i]); lf.append(f[i]); lw.append(ws[i])
		planned.append([lp, lf])
		var entry := {"id": road.id, "pts": lp, "f": lf, "ws": lw, "core": core, "profile": f, "h0": h0, "s": s}
		roads.append(entry)
		var segs := []
		for i in lp.size() - 1: segs.append([lp[i], lp[i + 1], lf[i], lf[i + 1], lw[i], lw[i + 1], core])
		# a turnaround disc: one point segment whose core is the disc (+ verge)
		if road.has("disc"): segs.append([road.disc.at, (road.disc.at as Vector2) + Vector2(0.001, 0.0), f[0], f[0], ws[0], ws[0], float(road.disc.r) + VERGE])
		for sg in segs:
			var gi: int = seg.a.size()
			var a: Vector2 = sg[0]; var b: Vector2 = sg[1]
			var sc: float = sg[6]
			seg.a.append(a); seg.ab.append(b - a); seg.il.append(1.0 / maxf((b - a).length_squared(), 1e-6))
			seg.fa.append(sg[2]); seg.fb.append(sg[3]); seg.wa.append(sg[4]); seg.wb.append(sg[5]); seg.core.append(sc)
			var reach := sc + maxf(sg[4], sg[5]) + SOFTMIN_M * 4.0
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
	# distances are measured past each segment's core (corridor half width; a turnaround disc's radius)
	var dmin := INF; var sw := 0.0; var F := 0.0; var WS := 0.0
	for gi: int in cand:
		var a: Vector2 = A[gi]; var ab: Vector2 = AB[gi]
		var t := clampf((p - a).dot(ab) * IL[gi], 0.0, 1.0)
		var ws := WA[gi] + (WB[gi] - WA[gi]) * t
		var d := p.distance_to(a + ab * t) - CO[gi]
		if d >= ws + SOFTMIN_M * 4.0: continue
		var f := FA[gi] + (FB[gi] - FA[gi]) * t
		if d < dmin:
			var r := exp(-(dmin - d) / SOFTMIN_M) if dmin < INF else 0.0
			sw *= r; F *= r; WS *= r
			dmin = d
		var e := exp(-(d - dmin) / SOFTMIN_M)
		sw += e; F += e * f; WS += e * ws
	if sw <= 0.0: return h
	F /= sw; WS /= sw
	var w := 1.0 - smoothstep(0.0, WS, dmin)
	if w <= 0.0: return h
	for gd in plan.guards:
		var dist := p.distance_to(gd.at)
		if dist < gd.outer: w *= smoothstep(gd.inner, gd.outer, dist)
	return lerpf(h, F, w)

# ------------------------------------------------------------------ dirt pieces (dirt PR)
## Fractional sample index of the point of the 1 m polyline `pts` nearest p.
static func _s_of(pts: Array, p: Vector2) -> float:
	var best := 0.0; var bd := INF
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]; var ab: Vector2 = (pts[i + 1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < bd: bd = d; best = i + t
	return best

## A road's 1 m centreline as packed points + tangents (draping reads these per vertex).
static func _line(road: Dictionary) -> Dictionary:
	var pts: Array = centreline(road).points
	var P := PackedVector2Array(); var T := PackedVector2Array()
	for i in pts.size():
		P.append(pts[i]); T.append(_tangent(pts, i))
	return {"pts": pts, "P": P, "T": T}

## Placement of one piece. mode "run": local +Z along the road from sample s0 (dir -1 = laid backwards, so its z = 0
## end is at s0 and it runs toward lower s), local X across (+ lat; mirror = scale X -1), z stretched by k.
## mode "x" (the T): local X along the road, local -Z across to side dir. mode "rigid": origin `at`, +Z = `ez`.
static func _pl_run(id: String, road: String, s0: float, dir: float) -> Dictionary:
	return {"id": id, "road": road, "mode": "run", "s0": s0, "dir": dir, "k": 1.0, "mirror": false, "lat": 0.0,
		"lift": DIRT_LIFT, "ramp": []}

static func _pl_rigid(id: String, road: String, at: Vector2, ez: Vector2) -> Dictionary:
	return {"id": id, "road": road, "mode": "rigid", "at": at, "ez": ez.normalized(), "dir": 1.0, "k": 1.0, "mirror": false,
		"lat": 0.0, "lift": DIRT_LIFT, "ramp": []}

## Local (x, z) of a placed piece -> [world xz, image of local +X, image of local +Z, xz where the height is read].
static func _frame(pl: Dictionary, lines: Dictionary, x: float, z: float) -> Array:
	if pl.mode == "rigid":
		var rz: Vector2 = pl.ez; var rx := rz.orthogonal()
		var rw: Vector2 = (pl.at as Vector2) + rx * x + rz * z
		return [rw, rx, rz, rw]
	var ln: Dictionary = lines[pl.road]
	var P: PackedVector2Array = ln.P; var T: PackedVector2Array = ln.T
	var sg: float = pl.dir
	var along: float; var lat: float
	if pl.mode == "x":
		along = pl.s0 + sg * x; lat = -sg * z
	else:
		along = pl.s0 + sg * z * pl.k; lat = sg * (-x if pl.mirror else x) + pl.lat
	var i0 := clampi(floori(along), 0, P.size() - 2)
	var f := along - i0
	var c := P[i0].lerp(P[i0 + 1], f)
	var t := T[i0].lerp(T[i0 + 1], clampf(f, 0.0, 1.0)).normalized()
	var nn := t.orthogonal()
	var w := c + nn * lat
	var ex: Vector2; var ez: Vector2
	if pl.mode == "x":
		ex = t * sg; ez = -nn * sg
	else:
		ex = nn * (sg * (-1.0 if pl.mirror else 1.0)); ez = t * sg
	var hp := (c + nn * float(pl.edge)) if pl.has("edge") else w  # skirts hang from the road edge height
	return [w, ex, ez, hp]

static func _lift(pl: Dictionary, z: float) -> float:
	var r: Array = pl.ramp
	if r.is_empty(): return pl.lift
	var u := float(r[0]) * z
	return lerpf(r[3], r[4], clampf((u - float(r[1])) / (float(r[2]) - float(r[1])), 0.0, 1.0))

## Where every dirt piece goes: {lines: {road id: line}, placements: [placement]}. Deterministic (no randomness).
static func dirt_layout(gen, roads: Array) -> Dictionary:
	var lines := {}; var pls := []
	var cinder := map_of(roads) == CINDER
	var grid_sites := []   # {road, s}: a 4 m cattle grid between two fades (the grid itself is a roadside prop)
	if not roads.any(func(r): return r.class == "dirt"): return {"lines": lines, "placements": pls, "grid_sites": grid_sites}
	var spine: Dictionary = roads[0]
	for r in roads:
		if r.class == "paved": lines[r.id] = _line(r)
	for r in roads:
		if r.class != "dirt": continue
		var ln := _line(r); lines[r.id] = ln
		var pts: Array = ln.pts
		var L := float(pts.size() - 1)
		var kind: String = r.kind
		var runs := ["r1_dirt_d2_4m", "r1_dirt_d2_4m_b", "r1_dirt_d2_4m_c"] if kind == "d2" else ["r1_dirt_d1_4m", "r1_dirt_d1_4m_b"]
		var fade := "r1_dirt_%s_fade_4m" % kind
		var lo := 0.0; var hi := L
		var cuts := []
		match String(r.start.kind):
			"turnaround":
				pls.append(_pl_rigid("r1_pad_turnaround_24m", r.id, r.start.at, (pts[0] as Vector2) - (pts[int(TURN_R)] as Vector2)))
				pls.append(_pl_run(fade, r.id, TURN_R + 4.0, -1.0)); lo = TURN_R + 4.0
			"fade":
				pls.append(_pl_run(fade, r.id, 4.0, -1.0)); lo = 4.0
		match String(r.end.kind):
			"t":
				var st := _s_of(pts, (r.end.at as Vector2) + (r.end.side as Vector2) * T_ARM)
				pls.append(_pl_run(fade, r.id, st - 4.0, 1.0)); hi = st - 4.0
			"y":
				var sy := _s_of(pts, (r.end.at as Vector2) + y_branch(r.end.heading, r.end.arm) * Y_ARM)
				pls.append(_pl_run(fade, r.id, sy - 4.0, 1.0)); hi = sy - 4.0
			"fade":
				pls.append(_pl_run(fade, r.id, L - 4.0, 1.0)); hi = L - 4.0
		if r.has("y"):
			var sa := _s_of(pts, (r.y.at as Vector2) + y_branch(r.y.heading, r.y.arm) * Y_ARM)
			var ss := _s_of(pts, (r.y.at as Vector2) - (r.y.heading as Vector2) * Y_STEM)
			pls.append(_pl_run(fade, r.id, sa - 4.0, 1.0))
			pls.append(_pl_rigid("r1_junction_dirt_y", r.id, r.y.at, r.y.heading))
			pls.append(_pl_run(fade, r.id, ss + 4.0, -1.0))
			cuts.append([sa - 4.0, ss + 4.0])
		if r.has("bay"):
			var bp := _pl_run("r1_passing_bay_d1_12m", r.id, r.bay.s, 1.0); bp.mirror = float(r.bay.side) < 0.0
			pls.append(bp); cuts.append([float(r.bay.s), float(r.bay.s) + 12.0])
		if r.has("grid_s"):   # ruts fade to flat D2 on each side of the grid; nothing under the grid's own 4 m
			var gs := float(r.grid_s)
			pls.append(_pl_run(fade, r.id, gs - 4.0, 1.0))
			pls.append(_pl_run(fade, r.id, gs + GRID_LEN + 4.0, -1.0))
			cuts.append([gs - 4.0, gs + GRID_LEN + 4.0]); grid_sites.append({"road": r.id, "s": gs})
		var free := [[lo, hi]]
		for c in cuts:
			var nf := []
			for iv in free:
				if c[1] <= iv[0] or c[0] >= iv[1]: nf.append(iv); continue
				if c[0] > iv[0]: nf.append([iv[0], c[0]])
				if c[1] < iv[1]: nf.append([c[1], iv[1]])
			free = nf
		var ri := 0
		for iv in free:
			var span: float = iv[1] - iv[0]
			if span < 0.05: continue
			var cnt := maxi(1, roundi(span / 4.0))
			var k := span / (4.0 * cnt)
			for q in cnt:
				var pl := _pl_run(runs[(ri * 5 + 1) % runs.size()], r.id, iv[0] + q * 4.0 * k, 1.0)
				pl.k = k; pls.append(pl)
				if cinder and kind == "d2" and ri % ASH_RUT_STEP == 0:   # ash settles in the ruts (dished card, floor 1.6 cm over the rut floor)
					var ash := _pl_run("r1_ash_drift_rut_4m", r.id, pl.s0, 1.0)
					ash.k = k; ash.lat = float(ASH_RUTS[(ri / ASH_RUT_STEP) % ASH_RUTS.size()])
					pls.append(ash)
				ri += 1
	# The spine: its E0 end breaks up into dirt, the paved-to-dirt T, gravel shoulders, edge skirts.
	var sp: Dictionary = lines[spine.id]
	var half := PAVED_WIDTH * 0.5
	var shoulder_at := []  # [road id, s0] of 4 m spans that get a shoulder on both sides
	var keep_out := []     # [road id, s from, s to] with no skirts
	if spine.has("ribbon_skip"):
		var e := float(spine.ribbon_skip)
		var tr := _pl_run("r1_dirt_to_paved_8m", spine.id, e, -1.0); tr.ramp = [1.0, 0.0, 8.0, LIFT, DIRT_LIFT]
		pls.append(tr)
		pls.append(_pl_run("r1_dirt_d2_fade_4m", spine.id, e - 8.0, -1.0))
		for q in int(SHOULDER_SPAN / 4.0): shoulder_at.append([spine.id, e + q * 4.0])
		keep_out.append([spine.id, -INF, e + SHOULDER_SPAN])
	for r in roads:
		if not (r.has("end") and r.end.kind == "t"): continue
		var st := _s_of(sp.pts, r.end.at)
		var nn: Vector2 = sp.T[clampi(roundi(st), 0, sp.T.size() - 1)].orthogonal()
		var tp := _pl_run("r1_junction_paved_dirt_t", spine.id, st, 1.0 if nn.dot(r.end.side) > 0.0 else -1.0)
		tp.mode = "x"; tp.lift = T_LIFT; tp.ramp = [-1.0, 3.4, T_ARM, T_LIFT, DIRT_LIFT]
		pls.append(tp)
		for q in int(SHOULDER_SPAN / 4.0):
			shoulder_at.append([spine.id, st + 6.0 + q * 4.0]); shoulder_at.append([spine.id, st - 10.0 - q * 4.0])
		keep_out.append([spine.id, st - 6.0 - SHOULDER_SPAN, st + 6.0 + SHOULDER_SPAN])
	for sa in shoulder_at:
		for side in [1.0, -1.0]:
			var sh := _pl_run("r1_gravel_shoulder_4m", sa[0], sa[1], 1.0)
			sh.mirror = side < 0.0; sh.lat = side * half; sh.lift = SHOULDER_LIFT
			pls.append(sh)
	# Skirts: 4 m spans of the paved ribbons whose edge stands > SKIRT_DROP over the terrain 0.5 m out (not at
	# junctions / shoulders / where a dirt road comes near).
	var dirt_pts := {}  # 8 m cell -> [[point, reach]]
	for r in roads:
		if r.class == "dirt":
			for c in (lines[r.id] as Dictionary).pts:
				var dk := Vector2i(floori((c as Vector2).x / 8.0), floori((c as Vector2).y / 8.0))
				if not dirt_pts.has(dk): dirt_pts[dk] = []
				dirt_pts[dk].append([c, float(r.clear_half) + 1.5])
	var juncs := junctions_for(map_of(roads), roads)
	for r in roads:
		if r.class != "paved": continue
		var ln: Dictionary = lines[r.id]
		var lift: float = r.lift
		var s := float(r.get("ribbon_skip", 0))
		while s + 4.0 <= float(ln.P.size() - 1):
			var mid := int(s) + 2
			var c: Vector2 = ln.P[mid]; var nn: Vector2 = (ln.T[mid] as Vector2).orthogonal()
			var blocked := false
			for ko in keep_out:
				if ko[0] == r.id and s + 4.0 > ko[1] and s < ko[2]: blocked = true
			for j in juncs:
				if c.distance_to(j) < 12.0: blocked = true
			if not blocked:
				for side in [1.0, -1.0]:
					var edge: Vector2 = c + nn * (side * half)
					var near_dirt := false
					var ek := Vector2i(floori(edge.x / 8.0), floori(edge.y / 8.0))
					for dz in range(-1, 2):
						for dx in range(-1, 2):
							for dp in dirt_pts.get(ek + Vector2i(dx, dz), []):
								if edge.distance_to(dp[0]) < dp[1]: near_dirt = true
					if near_dirt: continue
					var drop := mesh_height(gen, edge) + lift - mesh_height(gen, edge + nn * (side * 0.5))
					if drop > SKIRT_DROP:
						var sk := _pl_run("r1_edge_skirt_4m", r.id, s, 1.0)
						sk.mirror = side < 0.0; sk.lat = side * half; sk.lift = lift; sk.edge = side * half
						pls.append(sk)
			s += 4.0
	# Cinder: ash drift cards along the paved edges (origin on the asphalt edge, x -0.5 .. +0.9; the -side one is the
	# card turned 180 deg, laid backwards), not near junctions, shoulders or dirt roads.
	if cinder:
		var ai := 0
		for r in roads:
			if r.class != "paved": continue
			var ln: Dictionary = lines[r.id]
			var L := float(ln.P.size() - 1)
			var s := 6.0
			while s + 2.0 <= L - 6.0:
				var c: Vector2 = ln.P[int(s) + 1]
				var blocked := false
				for ko in keep_out:
					if ko[0] == r.id and s + 2.0 > ko[1] and s < ko[2]: blocked = true
				for j in juncs:
					if c.distance_to(j) < 12.0: blocked = true
				if not blocked:
					for side in [1.0, -1.0]:
						var id := "r1_ash_drift_edge_a_2m" if ai % 2 == 0 else "r1_ash_drift_edge_b_2m"
						var ash := _pl_run(id, r.id, s if side > 0.0 else s + 2.0, side)
						ash.lat = side * half; ash.lift = ASH_LIFT
						pls.append(ash); ai += 1
				s += ASH_EDGE_STEP
	return {"lines": lines, "placements": pls, "grid_sites": grid_sites}

## Which map a road list belongs to (Cinder roads carry `map`; Relay Ridge's predate it).
static func map_of(roads: Array) -> String:
	return String(roads[0].get("map", "Relay Ridge")) if not roads.is_empty() else ""

## Render meshes of a piece by LOD: {0: [[arrays, material], ...], 1: [...]} (cached per build).
static func _piece_src(cache: Dictionary, id: String) -> Dictionary:
	if cache.has(id): return cache[id]
	var out := {}
	var ps := load(DIRT_DIR + id + ".gltf") as PackedScene
	if ps != null:
		var inst := ps.instantiate()
		for lv in [0, 1]:
			var mi := inst.find_child("%s_LOD%d" % [id, lv], true, false) as MeshInstance3D
			if mi == null or mi.mesh == null: continue
			var l := []
			for s in mi.mesh.get_surface_count(): l.append([mi.mesh.surface_get_arrays(s), mi.mesh.surface_get_material(s)])
			out[lv] = l
		inst.free()
	cache[id] = out
	return out

## Snap empties of a piece in its own space: {snap name: Vector3}.
static func piece_snaps(id: String) -> Dictionary:
	var out := {}
	var ps := load(DIRT_DIR + id + ".gltf") as PackedScene
	if ps == null: return out
	var inst := ps.instantiate()
	for n in inst.find_children("snap_*", "Node3D", true, false): out[String(n.name)] = (n as Node3D).position
	inst.free()
	return out

## One draped copy of a piece under `into`: every vertex bent / moved into place and set on the terrain triangles
## (same frame as _frame(), inlined: ~300k vertices per map).
static func _drape(into: Node3D, gen, src: Dictionary, pl: Dictionary, lines: Dictionary, name: String) -> Node3D:
	var o := _frame(pl, lines, 0.0, 0.0)
	var ow: Vector2 = o[0]
	var plane: Array = pl.get("plane", [])   # [a, b, c]: road reference y = a + b z + c x in the piece frame (a rigid, pitched piece)
	var has_plane := not plane.is_empty()
	var origin := Vector3(ow.x, float(plane[0]) if has_plane else mesh_height(gen, o[3]), ow.y)
	var piece := Node3D.new(); piece.name = name
	into.add_child(piece); piece.position = origin
	var mir: bool = pl.mirror
	var rigid: bool = pl.mode == "rigid"; var xmode: bool = pl.mode == "x"
	var sg: float = pl.dir; var k: float = pl.k; var s0: float = pl.get("s0", 0.0); var plat: float = pl.lat
	var msg := -1.0 if mir else 1.0
	var has_edge: bool = pl.has("edge"); var edge: float = pl.get("edge", 0.0)
	var ramp: Array = pl.ramp; var lift0: float = pl.lift
	var rz := Vector2.ZERO; var rx := Vector2.ZERO; var rat := Vector2.ZERO
	var P := PackedVector2Array(); var T := PackedVector2Array()
	if rigid:
		rz = pl.ez; rx = rz.orthogonal(); rat = pl.at
	else:
		P = lines[pl.road].P; T = lines[pl.road].T
	var np := P.size()
	# terrain triangles straight from the generator's whole-metre height cache when it has one
	var H := PackedFloat64Array(); var hh := 0; var hw := 0
	if "_hc_w" in gen and gen._hc_w > 0 and is_equal_approx(float(gen.config.CELL), 2.0):
		H = gen._hc; hh = gen._hc_half; hw = gen._hc_w
	for lv in src.keys():
		var am := ArrayMesh.new()
		for sf in src[lv]:
			var a: Array = sf[0]
			var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var N: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var TG: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			var nv := V.size()
			var V2 := PackedVector3Array(); V2.resize(nv)
			var N2 := PackedVector3Array(); N2.resize(nv)
			var T2 := PackedFloat32Array(); T2.resize(nv * 4)
			for i in nv:
				var v := V[i]
				var w: Vector2; var ex: Vector2; var ez: Vector2; var hp: Vector2
				if rigid:
					w = rat + rx * v.x + rz * v.z; ex = rx; ez = rz; hp = w
				else:
					var along := (s0 + sg * v.x) if xmode else (s0 + sg * v.z * k)
					var lat := (-sg * v.z) if xmode else (sg * msg * v.x + plat)
					var i0 := clampi(floori(along), 0, np - 2)
					var f := along - i0
					var c := P[i0].lerp(P[i0 + 1], f)
					var t := T[i0].lerp(T[i0 + 1], clampf(f, 0.0, 1.0)).normalized()
					var nn := t.orthogonal()
					w = c + nn * lat
					if xmode:
						ex = t * sg; ez = -nn * sg
					else:
						ex = nn * (sg * msg); ez = t * sg
					hp = (c + nn * edge) if has_edge else w
				var y := NAN
				if has_plane: y = float(plane[0]) + float(plane[1]) * v.z + float(plane[2]) * v.x
				elif hw > 0:
					var hx := hp.x * 0.5; var hz := hp.y * 0.5
					var cx := floori(hx); var cz := floori(hz)
					var ix := cx * 2 + hh; var iz := cz * 2 + hh
					if ix >= 0 and iz >= 0 and ix + 2 < hw and iz + 2 < hw:
						var lx := hx - cx; var lz := hz - cz
						var ia := iz * hw + ix
						if lx + lz <= 1.0:
							var ha := H[ia]; var hb := H[ia + 2]; var hc := H[ia + 2 * hw]
							y = ha + (hb - ha) * lx + (hc - ha) * lz
						else:
							var hb := H[ia + 2]; var hc := H[ia + 2 * hw]; var hd := H[ia + 2 * hw + 2]
							y = hd + (hc - hd) * (1.0 - lx) + (hb - hd) * (1.0 - lz)
				if is_nan(y): y = mesh_height(gen, hp)  # also fills the cache
				var lift := lift0
				if not ramp.is_empty():
					lift = lerpf(ramp[3], ramp[4], clampf((float(ramp[0]) * v.z - float(ramp[1])) / (float(ramp[2]) - float(ramp[1])), 0.0, 1.0))
				V2[i] = Vector3(w.x - origin.x, y + v.y + lift - origin.y, w.y - origin.z)
				var nr := N[i]
				if has_plane: nr = Vector3(nr.x - float(plane[2]) * nr.y, nr.y, nr.z - float(plane[1]) * nr.y).normalized()
				N2[i] = Vector3(ex.x * nr.x + ez.x * nr.z, nr.y, ex.y * nr.x + ez.y * nr.z)
				var tx := TG[i * 4]; var tz := TG[i * 4 + 2]
				T2[i * 4] = ex.x * tx + ez.x * tz; T2[i * 4 + 1] = TG[i * 4 + 1]; T2[i * 4 + 2] = ex.y * tx + ez.y * tz
				T2[i * 4 + 3] = -TG[i * 4 + 3] if mir else TG[i * 4 + 3]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			if mir:
				idx = idx.duplicate()
				for q in range(0, idx.size(), 3):
					var tmp := idx[q + 1]; idx[q + 1] = idx[q + 2]; idx[q + 2] = tmp
			var arr := []; arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = V2; arr[Mesh.ARRAY_NORMAL] = N2; arr[Mesh.ARRAY_TANGENT] = T2
			arr[Mesh.ARRAY_COLOR] = a[Mesh.ARRAY_COLOR]; arr[Mesh.ARRAY_TEX_UV] = a[Mesh.ARRAY_TEX_UV]; arr[Mesh.ARRAY_INDEX] = idx
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, sf[1])
		var mi := MeshInstance3D.new(); mi.name = "%s_LOD%d" % [pl.id, lv]; mi.mesh = am
		piece.add_child(mi)
	piece.set_meta("road_id", pl.road); piece.set_meta("piece", pl.id)
	return piece

## Builds the draped dirt pieces under `into`. {pieces, counts: {piece id: n}, tris_lod0, tris_lod1}.
static func build_dirt(into: Node3D, gen, roads: Array) -> Dictionary:
	var out := {"pieces": [], "counts": {}, "tris_lod0": 0, "tris_lod1": 0}
	var lay := dirt_layout(gen, roads)
	var cache := {}
	var pls: Array = lay.placements
	for i in pls.size():
		var pl: Dictionary = pls[i]
		var src := _piece_src(cache, pl.id)
		if src.is_empty(): continue
		var pc := _drape(into, gen, src, pl, lay.lines, "%s_%s_%03d" % [pl.road, String(pl.id).trim_prefix("r1_"), i])
		out.pieces.append(pc)
		out.counts[pl.id] = out.counts.get(pl.id, 0) + 1
		for mi in pc.get_children():
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				if String(mi.name).ends_with("_LOD0"): out.tris_lod0 += m.surface_get_array_index_len(s) / 3
				else: out.tris_lod1 += m.surface_get_array_index_len(s) / 3
	return out

## Snap check: every snap of every placed junction / run / fade / bay / transition / turnaround in world xz, paired
## with the nearest snap of another piece. {pairs: [{a, b, gap_m}], free: [{piece, snap, at}], max_gap_m}.
static func dirt_seams(lay: Dictionary) -> Dictionary:
	var ends := []
	var snaps := {}
	var pls: Array = lay.placements
	for i in pls.size():
		var pl: Dictionary = pls[i]
		if pl.id in ["r1_gravel_shoulder_4m", "r1_edge_skirt_4m"] or String(pl.id).begins_with("r1_ash_drift"): continue   # overlays (Cinder ash cards too)
		if not snaps.has(pl.id): snaps[pl.id] = piece_snaps(pl.id)
		for sn in snaps[pl.id]:
			if pl.id == "r1_junction_paved_dirt_t" and sn != "snap_south": continue  # east / west lie on the ribbon
			var v: Vector3 = snaps[pl.id][sn]
			ends.append({"i": i, "piece": pl.id, "snap": sn, "at": _frame(pl, lay.lines, v.x, v.z)[0]})
	for g in lay.get("grid_sites", []):   # the cattle grid's snap_start / snap_end sit on its two fades' flat ends
		var gp := _pl_run("r1_cattle_grid_6m4", g.road, g.s, 1.0)
		ends.append({"i": 1000000, "piece": "r1_cattle_grid_6m4", "snap": "snap_start", "at": _frame(gp, lay.lines, 0.0, 0.0)[0]})
		ends.append({"i": 1000001, "piece": "r1_cattle_grid_6m4", "snap": "snap_end", "at": _frame(gp, lay.lines, 0.0, GRID_LEN)[0]})
	var pairs := []; var free := []; var worst := 0.0
	for a in ends:
		var bd := INF; var bb = null
		for b in ends:
			if b.i == a.i: continue
			var d: float = (a.at as Vector2).distance_to(b.at)
			if d < bd: bd = d; bb = b
		if bd < 1.0:
			pairs.append({"a": "%s.%s" % [a.piece, a.snap], "b": "%s.%s" % [bb.piece, bb.snap], "gap_m": bd})
			worst = maxf(worst, bd)
		else: free.append({"piece": a.piece, "snap": a.snap, "at": a.at})
	return {"pairs": pairs, "free": free, "max_gap_m": worst}
