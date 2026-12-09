extends RefCounted
## Where the parked vehicles and roadside wrecks stand on Relay Ridge (road plan R1, parked vehicles PR).
## Pure data + geometry from the road specs, no terrain and no scene: the generator reserves these footprints for
## foliage at _init (relay_generator.gd) and the roadside dressing skips slots under them (road_props.gd), so this
## script must not preload road_props.gd (the heights, scene build and validators live in road_vehicles.gd).
##
## Sites (all deterministic; positions are derived from the road specs, so they follow the roads):
## - the pickup parks on the D2 turnaround pad (d2_east disc), tangent to the rim, away from the road mouth;
## - the buggy parks in the D1 passing bay, nose along +s;
## - wrecks stand on the verge off the carriageway (WRECKS table: road, station s, side, lateral offset of the body
##   centre, yaw relative to the road heading). They are rotated about Y only. Stations were found with
##   tools/vehicle_site_search.gd and are re-checked by RoadVehicles.validate (clearance, slope, props, grounding).
const Wild = preload("res://raid/scripts/road_wild.gd")

static var enabled := true

const PICKUP_ANGLE_DEG := 310.0     # on the turnaround disc, measured from +x (map xz) around the pad centre: the north-east rim.
                                    # 40 deg (south-east rim) put the pickup on the authored trail (84,-55)->(117,-44) that crosses the pad, and the
                                    # seed matrix's standing-capsule corridor check failed (relay-matrix-case 0-3). Due north (270 deg) overlaps the bunker POI pad;
                                    # 310 deg clears every trail by ~4.5 m and the bunker pad by ~3 m
const PICKUP_RADIUS := 8.0          # m from the pad centre to the vehicle centre (the pad is 12 m); the ring inside it stays free
const BUGGY_X := 3.15               # passing-bay local x (the bay's wide side, local +x, 1.5..4.7 m) and z of the buggy centre
const BUGGY_Z := 6.0

## Conservative planar radius (m) of each model's LOD0 footprint (debris included), asserted by test_road_vehicles.
const RADIUS := {"settlement_pickup": 3.1, "settlement_buggy": 2.0, "settlement_wreck_stripped": 4.7,
	"settlement_wreck_burnt": 3.7, "settlement_wreck_rolled": 4.6,
	"wreck_stripped_cinder": 4.7, "wreck_burnt_cinder": 3.7, "wreck_rolled_cinder": 4.6, "buggy_parked_cinder": 2.0}
## Cinder Basin (cinder roads PR): Artie's weathered copies (assets/settlement_vehicles/cinder): the single-sided v3 wrecks
## and the v1 parked buggy. Node names as the Relay models (MODEL), every node sunk 8 cm in the file. The parked buggy gets the 8 cm back (CINDER_BUGGY_RAISE) so its
## tyres stand on the bay surface like Relay's; the wrecks keep the sink (they rest in the salt).
const MODEL := {"wreck_stripped_cinder": "settlement_wreck_stripped", "wreck_burnt_cinder": "settlement_wreck_burnt",
	"wreck_rolled_cinder": "settlement_wreck_rolled", "buggy_parked_cinder": "settlement_buggy"}
const CINDER_BUGGY_RAISE := 0.08
## Cinder wrecks: same table format as WRECKS (stations found with tools/vehicle_site_search.gd on the Cinder roads).
const CINDER_WRECKS := [
	{"name": "wreck_stripped_c_spine", "kind": "wreck_stripped_cinder", "road": "spine", "s": 94.0, "side": -1.0, "off": 9.0, "yaw_deg": 15.0},    # south verge of the spine, across from the T
	{"name": "wreck_burnt_c_d2", "kind": "wreck_burnt_cinder", "road": "d2_sump", "s": 26.0, "side": -1.0, "off": 8.0, "yaw_deg": 200.0},       # D2 arm, just out of the turnaround
	{"name": "wreck_rolled_c_d1", "kind": "wreck_rolled_cinder", "road": "d1_caravan", "s": 66.0, "side": -1.0, "off": 8.0, "yaw_deg": 180.0},  # D1, west of the caravan forecourt
]
const FOLIAGE_MARGIN := 1.0         # m around the radius that keeps trees, rocks and dressing off

## {name, kind, road, s, side, off, yaw_deg}: the wrecks; `off` is the lateral offset of the body origin from the centreline (m).
const WRECKS := [
	{"name": "wreck_stripped_d2_east", "kind": "settlement_wreck_stripped", "road": "d2_east", "s": 46.0, "side": 1.0, "off": 9.0, "yaw_deg": 180.0},   # D2 arm, ~34 m past the turnaround
	{"name": "wreck_rolled_d2_bend", "kind": "settlement_wreck_rolled", "road": "d2_east", "s": 70.0, "side": -1.0, "off": 9.0, "yaw_deg": 20.0},       # outside of the bend at (35, -52)
	{"name": "wreck_burnt_d1_leg2", "kind": "settlement_wreck_burnt", "road": "d1_weather", "s": 60.0, "side": -1.0, "off": 6.0, "yaw_deg": 20.0},     # D1 past its first bend
]

static func is_wreck(kind: String) -> bool:
	return model_of(kind).begins_with("settlement_wreck")

## Node-name prefix of a kind's model (`<model>_LOD0`, `<model>_col`, the wheel table): the Cinder copies keep the Relay names.
static func model_of(kind: String) -> String:
	return String(MODEL.get(kind, kind))

static func _heading_yaw(h: Vector2) -> float:
	return atan2(h.x, h.y)   # Godot rotation.y that turns local +Z (the vehicle's front) onto h

## [{name, kind, role, road, pos: Vector2 (world xz), yaw: float (rotation.y), lift: float (m over the terrain)}]
static func sites(roads: Array, lines: Dictionary = {}) -> Array:
	var out := []
	var by := {}
	for r in roads: by[r.id] = r
	if not enabled: return out
	var cinder := Wild.map_of(roads) == Wild.CINDER
	if cinder:
		if not by.has("d2_sump") or not by.has("d1_caravan"): return out
	elif not by.has("d2_east") or not by.has("d1_weather"): return out
	if lines.is_empty():
		for r in roads: lines[r.id] = Wild._line(r)
	if cinder:
		out.append(_bay_buggy(by["d1_caravan"], lines, "parked_buggy_c_d1_bay", "buggy_parked_cinder", CINDER_BUGGY_RAISE))
		_add_wrecks(out, CINDER_WRECKS, lines)
		return out
	# pickup: turnaround pad of d2_east
	var d2: Dictionary = by["d2_east"]
	var a := deg_to_rad(PICKUP_ANGLE_DEG)
	var c: Vector2 = d2.disc.at
	var radial := Vector2(cos(a), sin(a))
	out.append({"name": "parked_pickup_d2_turnaround", "kind": "settlement_pickup", "role": "parked", "road": "d2_east",
		"pos": c + radial * PICKUP_RADIUS, "yaw": _heading_yaw(Vector2(-radial.y, radial.x)), "lift": Wild.DIRT_LIFT - 0.05})
	out.append(_bay_buggy(by["d1_weather"], lines, "parked_buggy_d1_bay", "settlement_buggy", 0.0))
	_add_wrecks(out, WRECKS, lines)
	return out

## The buggy in a D1 passing bay (piece local x 1.5..4.7 is the pull-out, z 1.6..10.2 its flat part), nose along +s.
static func _bay_buggy(d1: Dictionary, lines: Dictionary, name: String, kind: String, raise: float) -> Dictionary:
	var bp := Wild._pl_run("r1_passing_bay_d1_12m", d1.id, float(d1.bay.s), 1.0)
	bp.mirror = float(d1.bay.side) < 0.0
	var fr: Array = Wild._frame(bp, lines, BUGGY_X, BUGGY_Z)
	return {"name": name, "kind": kind, "role": "parked", "road": d1.id, "pos": fr[0], "yaw": _heading_yaw(fr[2]), "lift": Wild.DIRT_LIFT - 0.05 + raise}

## Wrecks: station / lateral offset / yaw relative to the road heading.
static func _add_wrecks(out: Array, table: Array, lines: Dictionary) -> void:
	for w in table:
		var ln: Dictionary = lines[w.road]
		var P: PackedVector2Array = ln.P; var T: PackedVector2Array = ln.T
		var i0 := clampi(floori(float(w.s)), 0, P.size() - 2)
		var f := clampf(float(w.s) - i0, 0.0, 1.0)
		var p := P[i0].lerp(P[i0 + 1], f)
		var t := T[i0].lerp(T[i0 + 1], f).normalized()
		var pos := p + t.orthogonal() * (float(w.side) * float(w.off))
		out.append({"name": w.name, "kind": w.kind, "role": "wreck", "road": w.road, "pos": pos,
			"yaw": _heading_yaw(t) + deg_to_rad(float(w.yaw_deg)), "lift": 0.0, "s": float(w.s), "side": float(w.side)})

## True when xz point `p` is within the reserved disc (radius + margin + `extra`) of a site.
static func near(site_list: Array, p: Vector2, extra: float = 0.0) -> bool:
	for s in site_list:
		if p.distance_to(s.pos) < float(RADIUS[s.kind]) + FOLIAGE_MARGIN + extra: return true
	return false

## Marks the generator's prop-clearance grid (1 m cells, distance to the nearest road edge) so foliage, rocks and the
## like keep out of every site's disc. Called from relay_generator.gd right after Wild.clearance_grid.
static func reserve(grid: Dictionary, map_name: String, config) -> void:
	var roads := Wild.spec_for(map_name, config)
	for s in sites(roads):
		var p: Vector2 = s.pos
		var r := float(RADIUS[s.kind]) + FOLIAGE_MARGIN
		for z in range(floori(p.y - r) - 1, floori(p.y + r) + 2):
			for x in range(floori(p.x - r) - 1, floori(p.x + r) + 2):
				if Vector2(x + 0.5, z + 0.5).distance_to(p) <= r + 0.71: grid[Vector2i(x, z)] = -1.0
