extends RefCounted
## Road R1 roadside props (P2 props + P3 verge dressing from Artie's r1_roadside/p2 and p3 drops).
##
## Deterministic placement along the R1 spine (paved), the spawn link and the D2 / D1 dirt routes:
##   guardrails   fill / drop-off sides: the terrain 6 m beyond the graded corridor is >= RAIL_DROP below the road,
##                over >= RAIL_MIN_RUN m. Paved: W-beam modules + flared terminals. Dirt: revised timber modules
##                (p3/p2_revisions) + timber end posts.
##   (culverts    dropped in the perf pass: the headwall stood on open grass with no ditch or road over it; the asset stays unused)
##   cattle grid  across the D2 to the bunker turnaround, before the disc (a compound boundary). On the road by design.
##   signs        yield + junction warning at the T, junction warning at the Y and the spawn junction, curve warnings
##                before curves with radius < CURVE_WARN_R, timber pointer posts at the POI approaches.
##   delineators  every DELIN_STEP m on the outside of paved curves (radius < CURVE_R).
##   verge        crumble decals along the paved asphalt edges (not where gravel shoulders lie), gravel strips on the
##                dirt verges, grass edge strips and tufts further out on both.
## Pieces are draped with road_wild._drape (every vertex on the terrain triangles) and merged per 32 m chunk by
## road_batch under a separate "Roadside" node (a sibling of "Roads"), so the bench can toggle them on their own.
## Visual only (no colliders), like the roads.

const Wild = preload("res://raid/scripts/road_wild.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
const Batch = preload("res://raid/scripts/road_batch.gd")

static var enabled := true
static var debug := false

const DIR := "res://assets/city_road_kit/r1_roadside/"
const PIECE_DIR := {
	"r1_guardrail_timber_4m": "p3/p2_revisions/", "r1_guardrail_timber_endpost": "p3/p2_revisions/",
	"r1_cattle_grid_6m4": "p2_cattle_grid_v2/",
}

# ---- defaults (noted in the PR)
const RAIL_DROP := 1.0            # m: terrain 6 m beyond the corridor edge below the road edge
const RAIL_OUT := 6.0
const RAIL_MIN_RUN := 12.0        # m of contiguous drop-off for a rail run (3 modules)
const RAIL_GAP := 8.0             # gaps this short inside a run are bridged
const RAIL_OFFSET := 0.6          # rail line (local x = 0) this far outside the corridor edge
const CORRIDOR_EXTRA := 1.0       # graded flat verge each side of the carriageway (Wild.VERGE)
const CATTLE_GRID := "r1_cattle_grid_6m4"   # D2 (6 m packed earth + 0.2 m beams, wing fences at the 8 m corridor edge); the 4.6 m r1_cattle_grid stays for D1 / narrow tracks
const CATTLE_GRID_RAISE := 0.03     # m over the road reference: the grid stands between two r1_dirt_d2_fade_4m (flat D2, crown +3 cm, 0 at +-3), so it is flush at the centre
const CATTLE_GRID_RAISE_RUTTED := 0.055   # m: what it needs on an unfaded rutted D2 (berms +5 cm, rut floors -9 cm) to clear every bar (Artie's note); not used while the fades are there
const CURVE_R := 30.0             # delineators on curves tighter than this
const CURVE_WARN_R := 20.0        # curve warning signs before curves tighter than this
const DELIN_STEP := 8.0
const DELIN_OFFSET := 0.4
const SIGN_OFFSET := 0.9          # sign pole this far outside the corridor edge
const CRUMBLE_LIFT := 0.012       # decal over the asphalt (road lift + this)
const VERGE_LIFT := 0.01
const LOD_RANGES := [70.0]        # LOD0 -> LOD1 at 70 m, as the roads
const DRESS_LOD0 := {"crumble": 24.0, "gravel": 32.0, "grass": 22.0}   # m (from a 32 m cell's centre): LOD0 inside, LOD1 beyond
const DRESS_CULL := {"crumble": 60.0, "gravel": 70.0, "grass": 55.0}    # m: the dressing is hidden past this (its LOD1 is still ~40% of LOD0); structure (rails, signs, grid) is never culled
const DENS_CRUMBLE := 0.45        # share of the 2 m asphalt-edge slots that get a crumble decal
const DENS_GRAVEL := 0.30         # share of the 4 m dirt-verge slots that get a gravel strip
const DENS_GRASS := 0.12          # share of the 4 m slots (both sides) that get a grass edge strip ...
const DENS_TUFT := 0.04           # ... and a tuft (the grass edge strip is 3,840 LOD0 tris, a tuft 1,440: ~75% of the dressing cost)
## Cinder Basin (the cinder-thin pass): the same Relay-style thinning one step further. Cinder is dry salt flat with sparse hardy
## plants, and its probe pass put the dressing at 40-130 CPU ms per ground view (grass the most), so it gets fewer cards:
const DENS_CINDER := {"crumble": 0.30, "gravel": 0.20, "grass": 0.05, "tuft": 0.025}
const VEHICLE_CLEAR := 0.3        # m: standing props keep this far outside the carriageway edge

const ON_ROAD := ["r1_cattle_grid", "r1_cattle_grid_6m4", "r1_ford_slab_4m"]   # crossing structures, flush, on the road by design
const DRESSING := ["r1_edge_crumble_a_2m", "r1_edge_crumble_b_2m", "r1_edge_crumble_c_2m", "r1_edge_crumble_d_2m",
	"r1_gravel_scatter_strip_4m", "r1_gravel_scatter_a_2m", "r1_gravel_scatter_b_2m", "r1_grass_edge_4m",
	"r1_grass_tuft_dry", "r1_grass_tuft_green", "r1_grass_tuft_tall"]
const CINDER_POI_REACH := 12.0   # m: Cinder POI forecourts this near a road get a pointer post
const POIS := {"camp": Vector2(-90, 82), "substation": Vector2(-83, 0), "relay": Vector2(0, -8),
	"bunker": Vector2(84, -79), "yard": Vector2(76, 54), "weather": Vector2(-66, -86)}

static func piece_path(id: String) -> String:
	if PIECE_DIR.has(id): return DIR + PIECE_DIR[id] + id + ".gltf"
	if id.begins_with("r1_edge_crumble") or id.begins_with("r1_grass") or id.begins_with("r1_gravel_scatter"):
		return DIR + "p3/" + id + ".gltf"
	return DIR + "p2/" + id + ".gltf"

static func _src(cache: Dictionary, id: String) -> Dictionary:
	if cache.has(id): return cache[id]
	var out := {}
	var ps := load(piece_path(id)) as PackedScene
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

## Deterministic 0..1 hash of integers (no RNG state).
static func _h(a: int, b: int, c: int = 0) -> float:
	var n := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0

static func _corridor_half(r: Dictionary) -> float:
	return float(r.width) * 0.5 + CORRIDOR_EXTRA

## A run placement on `road`: local +Z along +s (dir 1) or -s (dir -1, so its z = 0 end is at s0 and it runs to
## lower s). `side` +1 = the left of +s (tangent.orthogonal() is the left-hand normal). The piece is mirrored when its local +X would point
## to the left of its own +Z, so a rail's -X face always looks at the road and a verge strip's +X always points out.
static func _run(id: String, road: String, s0: float, dir: float, side: float, lat_abs: float, lift: float, role: String) -> Dictionary:
	var pl := Wild._pl_run(id, road, s0, dir)
	pl.mirror = dir * side < 0.0
	pl.lat = side * lat_abs
	pl.lift = lift
	pl.role = role; pl.side = side
	return pl

static func _rigid(id: String, road: String, at: Vector2, ez: Vector2, lift: float, role: String) -> Dictionary:
	var pl := Wild._pl_rigid(id, road, at, ez)
	pl.lift = lift
	pl.role = role
	return pl

## World xz of a piece-local (x, z).
static func world_of(pl: Dictionary, lines: Dictionary, x: float, z: float) -> Vector2:
	return Wild._frame(pl, lines, x, z)[0]

static func _at_s(ln: Dictionary, s: float) -> Array:
	var P: PackedVector2Array = ln.P; var T: PackedVector2Array = ln.T
	var i0 := clampi(floori(s), 0, P.size() - 2)
	var f := clampf(s - i0, 0.0, 1.0)
	return [P[i0].lerp(P[i0 + 1], f), T[i0].lerp(T[i0 + 1], f).normalized()]

## Signed curvature over +-6 m at s (rad / m; Godot angle_to: > 0 = turning right, < 0 = turning left seen from above).
static func _curv(ln: Dictionary, s: float) -> float:
	var a: Vector2 = _at_s(ln, s - 6.0)[1]; var b: Vector2 = _at_s(ln, s + 6.0)[1]
	return a.angle_to(b) / 12.0

# ------------------------------------------------------------------ analysis
## Terrain drop from the corridor edge to RAIL_OUT m beyond it, per road / side: {road: {side: PackedFloat64Array}}
## (one value per 1 m station). Also the road's longitudinal height profile.
static func _drops(gen, roads: Array, lines: Dictionary) -> Dictionary:
	var out := {}
	for r in roads:
		var ln: Dictionary = lines[r.id]
		var n: int = ln.P.size()
		var ch := _corridor_half(r)
		var d := {1.0: PackedFloat64Array(), -1.0: PackedFloat64Array()}
		var prof := PackedFloat64Array()
		for i in n:
			var c: Vector2 = ln.P[i]; var nn: Vector2 = (ln.T[i] as Vector2).orthogonal()
			prof.append(Wild.mesh_height(gen, c))
			for side in [1.0, -1.0]:
				var e: Vector2 = c + nn * (side * ch)
				var o: Vector2 = c + nn * (side * (ch + RAIL_OUT))
				d[side].append(Wild.mesh_height(gen, e) - Wild.mesh_height(gen, o))
		out[r.id] = {"drops": d, "profile": prof}
	return out

## Contiguous runs [s_from, s_to] of stations with v >= thr, bridging gaps <= RAIL_GAP, at least RAIL_MIN_RUN long.
static func _runs_above(v: PackedFloat64Array, thr: float) -> Array:
	var runs := []
	var i := 0
	while i < v.size():
		if v[i] < thr: i += 1; continue
		var j := i
		var last := i
		while j < v.size():
			if v[j] >= thr: last = j
			elif j - last > RAIL_GAP: break
			j += 1
		if float(last - i) >= RAIL_MIN_RUN: runs.append([float(i), float(last)])
		i = j
	return runs

## Stations where road corridors of other roads, junctions, the turnaround disc or the D1 bay come near this side:
## returns true if the point (s, side) is within `margin` of another road's corridor.
static func _near_other_road(r: Dictionary, roads: Array, lines: Dictionary, p: Vector2, margin: float) -> bool:
	for o in roads:
		if o.id == r.id: continue
		var P: PackedVector2Array = lines[o.id].P
		var reach: float = _corridor_half(o) + margin
		for c in P:
			if p.distance_to(c) < reach: return true
	if r.has("disc") and p.distance_to(r.disc.at) < Wild.TURN_R + margin + 2.0: return true
	return false

# ------------------------------------------------------------------ layout
## {lines, placements: [pl], analysis}. Deterministic.
static func layout(gen, roads: Array) -> Dictionary:
	var lines := {}
	for r in roads: lines[r.id] = Wild._line(r)
	var pls := []
	if roads.is_empty(): return {"lines": lines, "placements": pls}
	var an := _drops(gen, roads, lines)
	var ctx := {"roads": roads, "lines": lines, "an": an, "gen": gen, "by_id": {}, "sites": Sites.sites(roads, lines)}
	for r in roads: ctx.by_id[r.id] = r
	_guardrails(ctx, pls)
	_crossings(ctx, pls)
	_signs(ctx, pls)
	_delineators(ctx, pls)
	_verge(ctx, pls)
	return {"lines": lines, "placements": pls, "analysis": an}

## Stations [s0, s1] of `r` where no other road's corridor (or the turnaround) comes within `margin` of the side point.
static func _side_clear(ctx: Dictionary, r: Dictionary, s: float, side: float, off: float, margin: float) -> bool:
	var a := _at_s(ctx.lines[r.id], s)
	var p: Vector2 = (a[0] as Vector2) + (a[1] as Vector2).orthogonal() * (side * off)
	return not _near_other_road(r, ctx.roads, ctx.lines, p, margin) and not Sites.near(ctx.sites, p, 2.0)   # nor under a parked vehicle / wreck

static func _guardrails(ctx: Dictionary, pls: Array) -> void:
	for r in ctx.roads:
		var paved: bool = r.class == "paved"
		var ch := _corridor_half(r)
		var rail_lat := ch + RAIL_OFFSET
		var module := "r1_guardrail_wbeam_4m" if paved else "r1_guardrail_timber_4m"
		var n: int = (ctx.lines[r.id].P as PackedVector2Array).size()
		for side in [1.0, -1.0]:
			var v: PackedFloat64Array = ctx.an[r.id].drops[side]
			for run in _runs_above(v, RAIL_DROP):
				var a: float = run[0]; var b: float = run[1]
				if debug: print("RUN ", r.id, side, run)
				# trim the ends that run into junctions / other roads / road ends
				while a < b and (not _side_clear(ctx, r, a, side, rail_lat, 3.0) or a < 2.0): a += 1.0
				while b > a and (not _side_clear(ctx, r, b, side, rail_lat, 3.0) or b > n - 3.0): b -= 1.0
				# the run (incl. its caps) covers the drop-off: paved = flared terminals (4 m each) + W-beam modules,
				# dirt = timber modules + end posts (~1 m each)
				var cap := 4.0 if paved else 1.0
				var cnt := floori((b - a - 2.0 * cap) / 4.0 + 0.001)
				if cnt < (1 if paved else 3): continue
				var total := cnt * 4.0 + 2.0 * cap
				var start := (a + b) * 0.5 - total * 0.5 + cap
				for q in cnt:
					pls.append(_run(module, r.id, start + q * 4.0, 1.0, side, rail_lat, 0.0, "rail"))
				var end_s := start + cnt * 4.0
				var endp := "r1_guardrail_terminal_4m" if paved else "r1_guardrail_timber_endpost"
				pls.append(_run(endp, r.id, start, -1.0, side, rail_lat, 0.0, "rail_end"))
				pls.append(_run(endp, r.id, end_s, 1.0, side, rail_lat, 0.0, "rail_end"))

## Crossing structures. (The R1 culvert headwalls are dropped: the spine's longitudinal sags are plain grass with no ditch or
## road over them - nothing for the headwall to drain - so they floated; terrain shaping is not this module's job.)
static func _crossings(ctx: Dictionary, pls: Array) -> void:
	# cattle grid across d2_east before the bunker turnaround: rigid, pitched to the road plane, between two fades
	for r in ctx.roads:
		if not r.has("grid_s"): continue
		var ln: Dictionary = ctx.lines[r.id]
		var gs := float(r.grid_s)
		var a0 := _at_s(ln, gs); var a1 := _at_s(ln, gs + Wild.GRID_LEN)
		var ez: Vector2 = ((a1[0] as Vector2) - (a0[0] as Vector2)).normalized()
		var pl := _rigid(CATTLE_GRID, r.id, a0[0], ez, CATTLE_GRID_RAISE, "cattle_grid")
		pl.plane = grid_plane(ctx.gen, pl, ctx.lines)
		pls.append(pl)

## Least-squares plane y = a + b z + c x of the road reference (terrain + DIRT_LIFT) under a rigid grid: 3 x 3 samples over the
## 4 m run and +-3 m across. Returns [a, b, c] in the piece frame.
static func grid_plane(gen, pl: Dictionary, lines: Dictionary) -> Array:
	var sh := 0.0; var sz := 0.0; var sx := 0.0; var zz := 0.0; var xx := 0.0
	for xi in [-3.0, 0.0, 3.0]:
		for zi in [0.0, 2.0, 4.0]:
			var h := Wild.mesh_height(gen, Wild._frame(pl, lines, xi, zi)[0]) + Wild.DIRT_LIFT
			sh += h; sz += (zi - 2.0) * h; sx += xi * h; zz += (zi - 2.0) * (zi - 2.0); xx += xi * xi
	var b := sz / zz; var c := sx / xx
	return [sh / 9.0 - b * 2.0, b, c]

## A standing sign at station s on `side`, `off` m outside the corridor edge. `face` -1: the plate looks back toward
## lower s (traffic driving +s sees it); +1: it looks toward higher s.
static func _sign(ctx: Dictionary, pls: Array, id: String, r: Dictionary, s: float, side: float, face: float, role: String) -> void:
	var a := _at_s(ctx.lines[r.id], s)
	var t: Vector2 = a[1]; var nn := t.orthogonal()
	var at: Vector2 = (a[0] as Vector2) + nn * (side * (_corridor_half(r) + SIGN_OFFSET))
	var pl := _rigid(id, r.id, at, t * face, -0.02, role)
	pl.side = side; pl.s = s
	pls.append(pl)

static func _signs(ctx: Dictionary, pls: Array) -> void:
	var roads: Array = ctx.roads
	var spine: Dictionary = roads[0]
	var sp: Dictionary = ctx.lines[spine.id]
	# spawn junction (-90, 100): junction warning 30 m before it for traffic on the spine from both ends and on the link
	# (Relay Ridge only: Cinder Basin has no spawn link)
	if ctx.by_id.has("spawn_link"):
		var js := Wild._s_of(sp.pts, Vector2(-90, 100))
		_sign(ctx, pls, "r1_sign_warn_junction", spine, js - 30.0, 1.0, -1.0, "sign")
		_sign(ctx, pls, "r1_sign_warn_junction", spine, js + 30.0, -1.0, 1.0, "sign")
		var lk: Dictionary = ctx.by_id.spawn_link
		var ll: float = (ctx.lines.spawn_link.P as PackedVector2Array).size() - 1
		_sign(ctx, pls, "r1_sign_warn_junction", lk, ll - 22.0, 1.0, -1.0, "sign")
	# the T (dirt D2 arm joins the spine): yield on the dirt arm, junction warning on the spine both ways
	for r in roads:
		if not (r.has("end") and r.end.kind == "t"): continue
		var st := Wild._s_of(sp.pts, r.end.at)
		_sign(ctx, pls, "r1_sign_warn_junction", spine, st - 32.0, 1.0, -1.0, "sign")
		_sign(ctx, pls, "r1_sign_warn_junction", spine, st + 32.0, -1.0, 1.0, "sign")
		var dl: float = (ctx.lines[r.id].P as PackedVector2Array).size() - 1
		var ys := dl - 24.0
		_sign(ctx, pls, "r1_sign_yield", r, ys, 1.0, -1.0, "sign")   # d2_east runs from the turnaround to the T (+s)
	# the Y: junction warning on d2_east before the fork, and on the relay branch before it joins
	for r in roads:
		if r.has("y"):
			var sy := Wild._s_of(ctx.lines[r.id].pts, r.y.at)
			_sign(ctx, pls, "r1_sign_warn_junction", r, sy + 26.0, -1.0, 1.0, "sign")   # traffic from the T side (-s)
			_sign(ctx, pls, "r1_sign_warn_junction", r, sy - 26.0, 1.0, -1.0, "sign")   # traffic from the turnaround (+s)
	# curve warnings before tight curves, on the outside, facing the approaching traffic
	for r in roads:
		var ln: Dictionary = ctx.lines[r.id]
		var n: int = ln.P.size()
		var s := 8.0
		while s < n - 8:
			var k := _curv(ln, s)
			if absf(k) > 1.0 / CURVE_WARN_R:
				var e := s
				while e < n - 8 and absf(_curv(ln, e)) > 1.0 / CURVE_WARN_R and signf(_curv(ln, e)) == signf(k): e += 1.0
				var outside := 1.0 if k > 0.0 else -1.0   # Godot angle_to is negative for a left turn seen from above (+X -> -Z); k > 0 = right turn, outside = left = +nn
				var id := "r1_sign_warn_curve" if r.class == "paved" else "r1_sign_chevron"
				if s - 22.0 > 4.0: _sign(ctx, pls, id, r, s - 22.0, outside, -1.0, "sign_curve")
				if e + 22.0 < n - 5: _sign(ctx, pls, id, r, e + 22.0, -outside, 1.0, "sign_curve")
				s = e + 30.0
			else:
				s += 2.0
	# POI pointer posts: where each POI is nearest a road, on the POI's side, the boards facing along the road
	var targets := poi_targets(ctx.gen, roads)
	for poi in targets:
		var pp: Vector2 = targets[poi]
		var best_r: Dictionary = {}; var best_s := 0.0; var bd := INF
		for r in roads:
			var ss := Wild._s_of(ctx.lines[r.id].pts, pp)
			var d: float = (_at_s(ctx.lines[r.id], ss)[0] as Vector2).distance_to(pp)
			if d < bd: bd = d; best_s = ss; best_r = r
		var a := _at_s(ctx.lines[best_r.id], best_s)
		var nn: Vector2 = (a[1] as Vector2).orthogonal()
		var side := 1.0 if (pp - (a[0] as Vector2)).dot(nn) > 0.0 else -1.0
		_sign(ctx, pls, "r1_sign_timber_post", best_r, best_s, side, -1.0, "sign_poi")
		pls[-1].poi = poi

## POI approach points that get a pointer post. Relay Ridge: POIS. Cinder Basin: the forecourt of every POI whose forecourt is
## within CINDER_POI_REACH of a road centreline (the post goes where that POI is nearest a road).
static func poi_targets(gen, roads: Array) -> Dictionary:
	if Wild.map_of(roads) != Wild.CINDER: return POIS
	var out := {}
	for poi in gen.pois:
		if not poi.has("forecourt"): continue
		var fc: Vector2 = poi.forecourt
		var d := INF
		for r in roads:
			var pts: Array = Wild.centreline(r).points
			for i in pts.size() - 1: d = minf(d, fc.distance_to(Geometry2D.get_closest_point_to_segment(fc, pts[i], pts[i + 1])))
		if d <= CINDER_POI_REACH: out[poi.id] = fc
	return out

static func _delineators(ctx: Dictionary, pls: Array) -> void:
	for r in ctx.roads:
		if r.class != "paved": continue
		var ln: Dictionary = ctx.lines[r.id]
		var n: int = ln.P.size()
		var s := 8.0
		while s < n - 8:
			var k := _curv(ln, s)
			if absf(k) > 1.0 / CURVE_R:
				var outside := 1.0 if k > 0.0 else -1.0   # same as the curve signs: outside of the curve
				if _side_clear(ctx, r, s, outside, _corridor_half(r) + DELIN_OFFSET, 4.0):
					var pl := _run("r1_delineator_post", r.id, s, 1.0, outside, _corridor_half(r) + DELIN_OFFSET, 0.0, "delineator")
					pls.append(pl)
			s += DELIN_STEP

## Paved asphalt edge offset from the centreline (the carriageway half width).
static func _paved_edge(r: Dictionary) -> float:
	return float(r.width) * 0.5

static func _verge(ctx: Dictionary, pls: Array) -> void:
	var roads: Array = ctx.roads
	# gravel shoulders along the spine at the T and the paved end (from the dirt layout): no crumble there
	var shoulders := []
	for pl in Wild.dirt_layout(ctx.gen, roads).placements:
		if pl.id == "r1_gravel_shoulder_4m": shoulders.append([pl.road, float(pl.s0), float(pl.s0) + 4.0])
	var juncs := Wild.junctions_for(Wild.map_of(roads), roads)
	var cin := Wild.map_of(roads) == Wild.CINDER
	var d_crumble: float = DENS_CINDER.crumble if cin else DENS_CRUMBLE
	var d_gravel: float = DENS_CINDER.gravel if cin else DENS_GRAVEL
	var d_grass: float = DENS_CINDER.grass if cin else DENS_GRASS
	var d_tuft: float = DENS_CINDER.tuft if cin else DENS_TUFT
	for r in roads:
		var ln: Dictionary = ctx.lines[r.id]
		var n: int = ln.P.size()
		var L := float(n - 1)
		var paved: bool = r.class == "paved"
		var ch := _corridor_half(r)
		var lo := float(r.get("ribbon_skip", 0)) + 1.0
		for side in [1.0, -1.0]:
			# --- paved: edge crumble decals every 2 m along the asphalt edge
			if paved:
				var s := lo
				while s + 2.0 <= L - 1.0:
					var mid: Vector2 = _at_s(ln, s + 1.0)[0]
					var ok := true
					for j in juncs:
						if mid.distance_to(j) < 12.0: ok = false
					for sh in shoulders:
						if sh[0] == r.id and s + 2.0 > sh[1] - 0.1 and s < sh[2] + 0.1: ok = false
					if ok and not _side_clear(ctx, r, s + 1.0, side, _paved_edge(r), 2.0): ok = false
					if ok and _h(int(s), int(side) + 3, 11) < d_crumble:
						var v: String = ["a", "b", "c", "d"][int(_h(int(s), int(side) + 3, 5) * 3.999)]
						pls.append(_run("r1_edge_crumble_%s_2m" % v, r.id, s, 1.0, side, _paved_edge(r), float(r.lift) + CRUMBLE_LIFT, "crumble"))
					s += 2.0
			# --- dirt: gravel strip along the verge (from the carriageway edge out) and grass edge beyond it
			else:
				var s := 6.0
				while s + 4.0 <= L - 6.0:
					if _side_clear(ctx, r, s + 2.0, side, ch, 3.0) and not _near_grid(r, s, s + 4.0) and _h(int(s), int(side) + 3, 21) < d_gravel:
						pls.append(_run("r1_gravel_scatter_strip_4m", r.id, s, 1.0, side, float(r.width) * 0.5 + 0.3, VERGE_LIFT, "gravel"))
					s += 4.0
			# --- both: grass edge strips and tufts outside the corridor
			var s2 := 4.0
			while s2 + 4.0 <= L - 4.0:
				var hv := _h(int(s2), int(side) + 3, 31 + r.id.length())
				if _side_clear(ctx, r, s2 + 2.0, side, ch + 1.5, 3.0):
					if hv < d_grass:
						pls.append(_run("r1_grass_edge_4m", r.id, s2, 1.0, side, ch + 0.6, VERGE_LIFT, "grass"))
					elif hv < d_grass + d_tuft:
						var tv: String = ["r1_grass_tuft_dry", "r1_grass_tuft_green", "r1_grass_tuft_tall"][int(_h(int(s2), int(side) + 3, 41) * 2.999)]
						var off := ch + 1.0 + 1.2 * _h(int(s2), int(side) + 3, 51)
						pls.append(_run(tv, r.id, s2 + 2.0, 1.0, side, off, 0.0, "grass"))
				s2 += 4.0

## True if the station span [s0, s1] of `r` is within 1 m of its cattle grid (its wing bays stand where a gravel strip would lie).
static func _near_grid(r: Dictionary, s0: float, s1: float) -> bool:
	if not r.has("grid_s"): return false
	var gs := float(r.grid_s)
	return s1 > gs - 1.0 and s0 < gs + Wild.GRID_LEN + 1.0

## Cost group of a piece id: "structure", "crumble", "gravel" or "grass" (chunks carry it as meta "group").
static func group_of(id: String) -> String:
	if id.begins_with("r1_edge_crumble"): return "crumble"
	if id.begins_with("r1_gravel_scatter"): return "gravel"
	if id.begins_with("r1_grass"): return "grass"
	return "structure"

## Dressing lies on the ground (its shadows would only be the trees' on grass cards / decals) and the rails / signs / grid are
## thin: no shadow receive (a per-fragment cascade lookup; ~45% of the dressing's cost, ~25% of the rails'). They still cast.
## One duplicate per source material, so the chunks still batch.
static func _no_shadow_receive(chunks: Array) -> void:
	var cache := {}
	for c in chunks:
		var m := (c as MeshInstance3D).mesh as ArrayMesh
		for si in m.get_surface_count():
			var mat := m.surface_get_material(si)
			if not (mat is BaseMaterial3D): continue
			if not cache.has(mat):
				var d := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				d.disable_receive_shadows = true
				cache[mat] = d
			m.surface_set_material(si, cache[mat])

static func _tag(chunks: Array, group: String) -> void:
	for c in chunks: (c as Node).set_meta("group", group)

# ------------------------------------------------------------------ build
## Builds the draped props under a new "Roadside" node (sibling of "Roads") and merges them per 32 m chunk
## (structure and dressing separately, so the dressing can be distance-culled). Report for build_result.
static func build(world: Node3D, gen, map_name: String) -> Dictionary:
	var roads := Wild.spec_for(map_name, gen.config)
	if roads.is_empty() or not enabled: return {"props": 0}
	var root := Node3D.new(); root.name = "Roadside"; world.add_child(root)
	var src := Node3D.new(); src.name = "PropPieces"; root.add_child(src)
	var lay := layout(gen, roads)
	var cache := {}
	var structure := []; var dressing := []
	var counts := {}; var roles := {}
	var t0 := 0; var t1 := 0
	var pls: Array = lay.placements
	for i in pls.size():
		var pl: Dictionary = pls[i]
		var psrc := _src(cache, pl.id)
		if psrc.is_empty(): push_warning("road_props: missing piece %s" % pl.id); continue
		var pc := Wild._drape(src, gen, psrc, pl, lay.lines, "%s_%s_%03d" % [pl.road, String(pl.id).trim_prefix("r1_"), i])
		counts[pl.id] = counts.get(pl.id, 0) + 1
		roles[pl.role] = roles.get(pl.role, 0) + 1
		for mi in pc.get_children():
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				if String(mi.name).ends_with("_LOD0"): t0 += m.surface_get_array_index_len(s) / 3
				else: t1 += m.surface_get_array_index_len(s) / 3
		if DRESSING.has(pl.id): dressing.append(pc)
		else: structure.append(pc)
		pc.set_meta("group", group_of(pl.id))
	var ms := Batch.merge(root, structure, {"lod_ranges": LOD_RANGES, "source": "free"})
	_tag(ms.chunks, "structure")
	_no_shadow_receive(ms.chunks)
	var md := {"chunks": [], "surfaces_after": 0}
	for g in ["crumble", "gravel", "grass"]:   # merged per kind: own LOD / cull range, and the bench can attribute their cost
		var part := []
		for pc in dressing:
			if pc.get_meta("group") == g: part.append(pc)
		if part.is_empty(): continue
		var m := Batch.merge(root, part, {"lod_ranges": [DRESS_LOD0[g]], "source": "free"})
		_tag(m.chunks, g)
		for c in m.chunks:
			var mi := c as MeshInstance3D
			if mi.visibility_range_end == 0.0 or mi.visibility_range_end > DRESS_CULL[g]: mi.visibility_range_end = DRESS_CULL[g]
		md.chunks += m.chunks; md.surfaces_after += m.surfaces_after
	_no_shadow_receive(md.chunks)
	src.queue_free()
	var skinned := Wild.skin(root, map_name)   # Cinder Basin: verge crumble / gravel / grass and the dirt-road props' CT_* textures
	return {"props": structure.size() + dressing.size(), "structure": structure.size(), "dressing": dressing.size(),
		"counts": counts, "roles": roles, "chunks": ms.chunks.size() + md.chunks.size(), "skinned_surfaces": skinned,
		"surfaces_lod0": ms.surfaces_after + md.surfaces_after, "tris_lod0": t0, "tris_lod1": t1}

# ------------------------------------------------------------------ validators
## Local xz footprint (convex hull of the LOD0 vertices, piece space) of a piece.
static func _footprint(cache: Dictionary, id: String) -> PackedVector2Array:
	var key := "fp:" + id
	if cache.has(key): return cache[key]
	var pts := PackedVector2Array()
	var ps := load(piece_path(id)) as PackedScene
	if ps != null:
		var inst := ps.instantiate()
		var mi := inst.find_child("%s_LOD0" % id, true, false) as MeshInstance3D
		if mi != null and mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				for v in (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array): pts.append(Vector2(v.x, v.z))
		inst.free()
	var hull := Geometry2D.convex_hull(pts)
	cache[key] = hull
	return hull

## Nearest road to p: [road, signed lateral offset (right of +s positive), s, distance].
static func _nearest_road(roads: Array, lines: Dictionary, p: Vector2) -> Array:
	var best := INF; var out := []
	for r in roads:
		var P: PackedVector2Array = lines[r.id].P
		for i in P.size() - 1:
			var a := P[i]; var ab := P[i + 1] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
			var q := a + ab * t
			var d := p.distance_to(q)
			if d < best:
				best = d
				var nn := ab.normalized().orthogonal()
				out = [r, (p - q).dot(nn), i + t, d]
	return out

## Placement validators:
## - road overlap: no vertex of a standing / verge prop lies on a carriageway (cattle grid excepted: a crossing);
##   crumble decals lie on the asphalt edge by design and must not reach more than CRUMBLE_IN m into it;
## - clearance: standing props (rails, signs, delineators) keep >= VEHICLE_CLEAR m outside the carriageway
##   edge, so a vehicle on the road has the full carriageway;
## - determinism: two layouts give identical placements.
const CRUMBLE_IN := 0.15
static func validate(gen, roads: Array, lay: Dictionary = {}) -> Dictionary:
	if lay.is_empty(): lay = layout(gen, roads)
	var cache := {}
	var fails := []
	var worst_overlap := 0.0; var worst_overlap_id := ""
	var min_clear := INF; var min_clear_id := ""
	for pl in lay.placements:
		var hull := _footprint(cache, pl.id)
		var on_road: bool = ON_ROAD.has(pl.id)
		var crumble: bool = String(pl.id).begins_with("r1_edge_crumble")
		var standing: bool = pl.role in ["rail", "rail_end", "sign", "sign_curve", "sign_poi", "delineator"]
		for h in hull:
			var w := world_of(pl, lay.lines, h.x, h.y)
			for r in roads:
				var nr := _nearest_road([r], lay.lines, w)
				if nr.is_empty(): continue
				var d: float = nr[3]
				if r.has("disc"): d = minf(d, w.distance_to(r.disc.at))
				var inside: float = float(r.width) * 0.5 - d     # > 0 = on the carriageway
				if on_road: continue
				if crumble:
					if inside > CRUMBLE_IN: fails.append("crumble %s reaches %.2f m into the %s carriageway" % [pl.id, inside, r.id])
					continue
				if inside > 0.0:
					fails.append("%s (%s) on the %s carriageway (%.2f m in)" % [pl.id, pl.role, r.id, inside])
					if inside > worst_overlap: worst_overlap = inside; worst_overlap_id = pl.id
				if standing and -inside < VEHICLE_CLEAR:
					fails.append("%s (%s) within %.2f m of the %s carriageway edge" % [pl.id, pl.role, -inside, r.id])
				if standing and -inside < min_clear: min_clear = -inside; min_clear_id = pl.id
	var lay2 := layout(gen, roads)
	var det := JSON.stringify(_sig(lay)) == JSON.stringify(_sig(lay2))
	if not det: fails.append("layout not deterministic")
	return {"ok": fails.is_empty(), "failures": fails, "placements": lay.placements.size(), "worst_overlap_m": worst_overlap,
		"worst_overlap_id": worst_overlap_id, "min_standing_clearance_m": min_clear, "min_standing_clearance_id": min_clear_id, "deterministic": det}

static func _sig(lay: Dictionary) -> Array:
	var out := []
	for pl in lay.placements:
		var w := world_of(pl, lay.lines, 0.0, 0.0)
		out.append([pl.id, pl.road, snappedf(w.x, 0.001), snappedf(w.y, 0.001), pl.dir, pl.mirror])
	return out
