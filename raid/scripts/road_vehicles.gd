extends RefCounted
## Parked vehicles and roadside wrecks on Relay Ridge (road plan R1, parked vehicles PR). Sites: road_vehicle_sites.gd.
## Static props: the imported glTFs (assets/settlement_vehicles) instanced under "ParkedVehicles", each with its own
## hidden `_col` StaticBody3D. The pickup and the buggy are merged per LOD (Batch.merge: the leaves are static while
## parked, ~35 mesh nodes -> a handful of surfaces per LOD); the wrecks are one mesh per LOD already. LOD0 under 25 m,
## LOD1 to 60 m, LOD2 beyond (visibility ranges, no fade), everything hidden past FAR_HIDE.
const Wild = preload("res://raid/scripts/road_wild.gd")
const Props = preload("res://raid/scripts/road_props.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
const Batch = preload("res://raid/scripts/road_batch.gd")

const DIR := "res://assets/settlement_vehicles/"
const PATHS := {"settlement_pickup": DIR + "settlement_pickup.gltf", "settlement_buggy": DIR + "settlement_buggy.gltf",
	"settlement_wreck_stripped": DIR + "wrecks/settlement_wreck_stripped.gltf",
	"settlement_wreck_burnt": DIR + "wrecks/settlement_wreck_burnt.gltf",
	"settlement_wreck_rolled": DIR + "wrecks/settlement_wreck_rolled.gltf"}
## Cinder Basin copies (cinder roads PR): node names are the Relay model's (Sites.model_of). The three wrecks are Artie's
## single-sided v3 variants (settlement_wrecks_singlesided/cinder: inside faces are real inward copies, every material
## CULL_BACK), so the two-sided mask / split is skipped for them; the shadow proxy and LOD ranges still apply.
const CINDER_PATHS := {"wreck_stripped_cinder": DIR + "cinder/wreck_stripped_cinder.gltf", "wreck_burnt_cinder": DIR + "cinder/wreck_burnt_cinder.gltf",
	"wreck_rolled_cinder": DIR + "cinder/wreck_rolled_cinder.gltf", "buggy_parked_cinder": DIR + "cinder/buggy_parked_cinder.gltf"}
const LOD_RANGES := [25.0, 60.0]
const FAR_HIDE := 160.0
const TWO_SIDED_JSON := "res://assets/settlement_vehicles/wrecks/wreck_two_sided.json"
## mk_wheel_* (x, z) of the vehicles: the contact patches the parked pose is fitted to.
const WHEELS := {"settlement_pickup": [Vector2(0.83, 1.72), Vector2(-0.83, 1.72), Vector2(0.83, -1.48), Vector2(-0.83, -1.48)],
	"settlement_buggy": [Vector2(0.8, 1.18), Vector2(-0.8, 1.18), Vector2(0.82, -1.12), Vector2(-0.82, -1.12)]}
## Wreck body probe grid (half extents, m, in the wreck's frame): the ground under the body, for grounding.
const WRECK_BODY := Vector2(1.4, 2.7)
# validator limits
const WRECK_EDGE_GAP := 2.0         # m: wreck footprint (debris included) stays this far off any carriageway edge
const PROP_GAP := 1.0               # m: from rails, signs, delineators, the cattle grid ... (not the flat dressing)
const SITE_GAP := 1.0               # m between two sites' footprints
const TRAIL_GAP := 1.3              # m: footprint to an authored trail centreline (corridor +-0.6 m + standing capsule r 0.32 + 0.38 margin)
const WRECK_FLOAT_MAX := 0.30       # m: gap under / bite into the ground at the body probes
const WRECK_SLOPE_MAX_DEG := 9.0
const VEHICLE_WHEEL_ERR := 0.10     # m: terrain vs the fitted plane under a wheel
const VEHICLE_TILT_MAX_DEG := 8.0

static var enabled := true
static var wreck_cull := true     # wrecks: back-face cull every triangle whose back no viewer can see (tools/bake_wreck_two_sided.gd), the rest stays double-sided
static var shadow_proxy := true   # LOD0 casts no shadow; its LOD1 mesh casts it while LOD0 is shown (the shadow splits redraw LOD0 up to 5x)
static var _cache := {}
static var _split_cache := {}

static func path_of(kind: String) -> String:
	return String(CINDER_PATHS.get(kind, PATHS.get(kind, "")))

# ------------------------------------------------------------------ geometry
static func rot(p: Vector2, yaw: float) -> Vector2:
	return Vector2(p.x * cos(yaw) + p.y * sin(yaw), -p.x * sin(yaw) + p.y * cos(yaw))   # Basis(UP, yaw) * (x, 0, z)

static func world_hull(site: Dictionary, hull: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for h in hull: out.append(site.pos + rot(h, site.yaw))
	return out

## Convex hull (local xz) of the LOD0 meshes of a model, leaves included.
static func hull_of(kind: String) -> PackedVector2Array:
	var key := "hull:" + kind
	if _cache.has(key): return _cache[key]
	var pts := PackedVector2Array()
	var ps := load(path_of(kind)) as PackedScene
	var inst := ps.instantiate()
	for mi in inst.find_children("*_LOD0", "MeshInstance3D", true, false):
		var xf: Transform3D = (mi as Node3D).transform
		var n: Node = mi.get_parent()
		while n != inst:
			xf = (n as Node3D).transform * xf; n = n.get_parent()
		for s in (mi as MeshInstance3D).mesh.get_surface_count():
			for v in ((mi as MeshInstance3D).mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var w := xf * v
				pts.append(Vector2(w.x, w.z))
	inst.free()
	var hull := Geometry2D.convex_hull(pts)
	_cache[key] = hull
	return hull

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

## Distance between two polygons (0 when they overlap).
static func poly_dist(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if a.size() < 3 or b.size() < 3: return INF
	if not Geometry2D.intersect_polygons(a, b).is_empty(): return 0.0
	var best := INF
	for i in a.size():
		for j in b.size():
			best = minf(best, _seg_dist(a[i], b[j], b[(j + 1) % b.size()]))
			best = minf(best, _seg_dist(b[j], a[i], a[(i + 1) % a.size()]))
	return best

## Least-squares plane y = a + b x + c z through [Vector3(x, y, z)]: [a, b, c].
static func fit_plane(pts: Array) -> Array:
	var n := float(pts.size())
	var mx := 0.0; var mz := 0.0
	for p in pts:
		mx += p.x; mz += p.z
	mx /= n; mz /= n   # centred: the 3x3 solve is single precision (Basis), world coordinates reach 140 m
	var sy := 0.0; var sxx := 0.0; var szz := 0.0; var sxz := 0.0; var sxy := 0.0; var szy := 0.0
	for p in pts:
		var x: float = p.x - mx; var z: float = p.z - mz
		sy += p.y; sxx += x * x; szz += z * z; sxz += x * z; sxy += x * p.y; szy += z * p.y
	var M := Basis(Vector3(n, 0.0, 0.0), Vector3(0.0, sxx, sxz), Vector3(0.0, sxz, szz))
	var sol := M.inverse() * Vector3(sy, sxy, szy)
	return [sol.x - sol.y * mx - sol.z * mz, sol.y, sol.z]

# ------------------------------------------------------------------ ground
## Terrain probes of a site: [Vector3(x, terrain y, z)] at the wheels (vehicles) or the body grid (wrecks).
static func probes(gen, site: Dictionary) -> Array:
	var pts := []
	var offs := []
	if site.role == "parked":
		for w in WHEELS[Sites.model_of(site.kind)]: offs.append(w)
	else:
		for ix in [-1.0, 0.0, 1.0]:
			for iz in [-1.0, -0.5, 0.0, 0.5, 1.0]: offs.append(Vector2(ix * WRECK_BODY.x, iz * WRECK_BODY.y))
	for o in offs:
		var w: Vector2 = site.pos + rot(o, site.yaw)
		pts.append(Vector3(w.x, Wild.mesh_height(gen, w), w.y))
	return pts

## World transform of a site. Vehicles: origin on the plane fitted under the wheels (+ road lift), pitched and rolled to it
## (a parked car follows the pad). Wrecks: rotated about Y only, resting on the mean of 5 body probes (Artie's put():
## on a camber the stripped wreck sinks a little rather than floating).
static func place(gen, site: Dictionary) -> Transform3D:
	var pts := probes(gen, site)
	if site.role == "parked":
		var pl := fit_plane(pts)
		var y: float = pl[0] + pl[1] * site.pos.x + pl[2] * site.pos.y + float(site.lift)
		var up := Vector3(-pl[1], 1.0, -pl[2]).normalized()
		var fwd := Vector3(sin(site.yaw), 0.0, cos(site.yaw))
		fwd = (fwd - up * up.dot(fwd)).normalized()
		return Transform3D(Basis(up.cross(fwd), up, fwd), Vector3(site.pos.x, y, site.pos.y))
	var s := 0.0
	var centre: Vector3 = pts[7]
	s += centre.y
	for i in [0, 4, 10, 14]: s += (pts[i] as Vector3).y   # the four body corners
	return Transform3D(Basis(Vector3.UP, site.yaw), Vector3(site.pos.x, s / 5.0, site.pos.y))

# ------------------------------------------------------------------ build
static func _set_lod_ranges(root: Node) -> int:
	var n := 0
	for mi in root.find_children("*_LOD?", "MeshInstance3D", true, false):
		var lv := int(String(mi.name).right(1))
		var g := mi as GeometryInstance3D
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		g.visibility_range_begin = 0.0 if lv == 0 else float(LOD_RANGES[lv - 1])
		g.visibility_range_end = float(LOD_RANGES[lv]) if lv < LOD_RANGES.size() else FAR_HIDE
		n += 1
	return n

## LOD0 stops casting; a shadows-only copy of the LOD1 mesh (0 .. LOD_RANGES[0]) casts instead: the shadow silhouette is the
## same to the eye and the shadow passes draw a quarter of the triangles.
static func _shadow_proxy_chunks(root: Node3D, chunks: Array) -> int:
	var n := 0
	for c in chunks.duplicate():
		var g := c as MeshInstance3D
		if g.visibility_range_begin == 0.0:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif g.visibility_range_begin == float(LOD_RANGES[0]):
			var p := MeshInstance3D.new()
			p.mesh = g.mesh; p.name = String(g.name) + "_shadow"; root.add_child(p); p.position = g.position
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			p.visibility_range_begin = 0.0; p.visibility_range_end = float(LOD_RANGES[0])
			p.set_meta("site", g.get_meta("site", "")); p.set_meta("shadow_proxy", true)
			n += 1
	return n

static func _shadow_proxy_node(inst: Node3D, kind: String) -> void:
	var l0 := inst.find_child("%s_LOD0" % kind, true, false) as MeshInstance3D
	var l1 := inst.find_child("%s_LOD1" % kind, true, false) as MeshInstance3D
	if l0 == null or l1 == null: return
	l0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var p := MeshInstance3D.new()
	p.mesh = l1.mesh; p.name = kind + "_shadow"; l1.get_parent().add_child(p); p.transform = l1.transform
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	p.visibility_range_begin = 0.0; p.visibility_range_end = float(LOD_RANGES[0])
	p.set_meta("shadow_proxy", true)

## wreck_two_sided.json (tools/bake_wreck_two_sided.gd): {mesh node name: {surface, tris, ranges: [first tri, count, ...]}} of the triangles
## whose back a viewer can see (open cabs, thin planks and panels). {} when the file is missing.
static func two_sided_spec() -> Dictionary:
	if _cache.has("two_sided"): return _cache["two_sided"]
	var out := {}
	var f := FileAccess.open(TWO_SIDED_JSON, FileAccess.READ)
	if f != null:
		var j = JSON.parse_string(f.get_as_text())
		if j is Dictionary and j.has("meshes"): out = j.meshes
	_cache["two_sided"] = out
	return out


## Artie's SW_Atlas is double-sided on purpose (open cabs, thin sheets) and double-sided fill is what the close wrecks cost.
## Splits the SW_Atlas surface of a wreck LOD mesh in two: the exposed-back triangles keep the double-sided material, the rest
## move to a copy of it with back-face culling. Same vertices, same atlas, same triangles; returns the culled triangle count.
static func split_two_sided(mi: MeshInstance3D, spec: Dictionary) -> int:
	var src := mi.mesh as ArrayMesh
	if src == null or spec.is_empty(): return 0
	if _split_cache.has(src):
		mi.mesh = _split_cache[src].mesh
		return _split_cache[src].culled
	var si := int(spec.surface)
	if si >= src.get_surface_count(): return 0
	var arrays := src.surface_get_arrays(si)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tris := idx.size() / 3
	if tris != int(spec.tris):
		push_warning("road_vehicles: %s has %d triangles, the two-sided bake %d (re-bake)" % [mi.name, tris, int(spec.tris)])
		return 0
	var two := PackedByteArray(); two.resize(tris)
	var r: Array = spec.ranges
	for i in range(0, r.size(), 2):
		for t in range(int(r[i]), int(r[i]) + int(r[i + 1])): two[t] = 1
	var idx_cull := PackedInt32Array(); var idx_two := PackedInt32Array()
	for t in tris:
		var dst := idx_two if two[t] == 1 else idx_cull
		dst.append(idx[t * 3]); dst.append(idx[t * 3 + 1]); dst.append(idx[t * 3 + 2])
	var mat := src.surface_get_material(si) as BaseMaterial3D
	var cmat := mat.duplicate() as BaseMaterial3D
	cmat.cull_mode = BaseMaterial3D.CULL_BACK
	cmat.resource_name = String(mat.resource_name) + "_culled"
	var out := ArrayMesh.new()
	out.resource_name = src.resource_name
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var prim := src.surface_get_primitive_type(s)
		if s != si:
			out.add_surface_from_arrays(prim, a)
			out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
			continue
		for k in 2:
			var ia := idx_cull if k == 0 else idx_two
			if ia.is_empty(): continue
			var b := a.duplicate()
			b[Mesh.ARRAY_INDEX] = ia
			out.add_surface_from_arrays(prim, b)
			out.surface_set_material(out.get_surface_count() - 1, cmat if k == 0 else mat)
	mi.mesh = out
	_split_cache[src] = {"mesh": out, "culled": idx_cull.size() / 3}
	return idx_cull.size() / 3

static func build(world: Node3D, gen, map_name: String) -> Dictionary:
	var roads := Wild.spec_for(map_name, gen.config)
	if roads.is_empty() or not enabled or not Sites.enabled: return {"vehicles": 0}
	var root := Node3D.new(); root.name = "ParkedVehicles"; world.add_child(root)
	var tris := {0: 0, 1: 0, 2: 0}
	var culled := {}
	var kinds := {}
	var chunks := 0
	for site in Sites.sites(roads):
		var ps := load(path_of(site.kind)) as PackedScene
		if ps == null: push_warning("road_vehicles: missing %s" % path_of(site.kind)); continue
		var inst := ps.instantiate() as Node3D
		inst.name = site.name
		root.add_child(inst)
		inst.transform = place(gen, site)
		inst.set_meta("site", site.name)
		kinds[site.kind] = kinds.get(site.kind, 0) + 1
		if site.role == "parked":
			var m := Batch.merge(root, [inst], {"lod_ranges": LOD_RANGES, "source": "free", "cell": 1024.0})
			for c in m.chunks:
				if (c as GeometryInstance3D).visibility_range_end == 0.0: (c as GeometryInstance3D).visibility_range_end = FAR_HIDE
				(c as Node).set_meta("site", site.name)
			chunks += m.chunks.size()
			if shadow_proxy: chunks += _shadow_proxy_chunks(root, m.chunks)
			for lv in m.tris: tris[lv] = tris.get(lv, 0) + int(m.tris[lv])
		else:
			var model := Sites.model_of(site.kind)
			_set_lod_ranges(inst)
			if shadow_proxy: _shadow_proxy_node(inst, model)
			if wreck_cull and not Sites.MODEL.has(site.kind):   # Cinder wrecks are Artie's single-sided copies (every material CULL_BACK): no mask
				var two_spec := two_sided_spec()
				for lv in 2:
					var wl := inst.find_child("%s_LOD%d" % [model, lv], true, false) as MeshInstance3D
					if wl != null: culled[lv] = culled.get(lv, 0) + split_two_sided(wl, two_spec.get(String(wl.name), {}))
				var px := inst.find_child("%s_shadow" % model, true, false) as MeshInstance3D
				var l1s := inst.find_child("%s_LOD1" % model, true, false) as MeshInstance3D
				if px != null and l1s != null: px.mesh = l1s.mesh   # the proxy shares the (split) LOD1 mesh
			for lv in 3:
				var mi := inst.find_child("%s_LOD%d" % [model, lv], true, false) as MeshInstance3D
				if mi == null: continue
				for si in mi.mesh.get_surface_count(): tris[lv] = tris.get(lv, 0) + mi.mesh.surface_get_array_index_len(si) / 3
	return {"vehicles": root.get_child_count(), "kinds": kinds, "chunks": chunks, "tris_lod0": tris[0], "tris_lod1": tris[1], "tris_lod2": tris[2], "wreck_culled_lod0": culled.get(0, 0), "wreck_culled_lod1": culled.get(1, 0)}

# ------------------------------------------------------------------ validators
## Everything wrong with one site: {fails: [String], m: {metrics}}. `lay` is the Props layout; `others` the other sites'
## world hulls ([name, hull]).
static func check_site(gen, roads: Array, lines: Dictionary, lay: Dictionary, site: Dictionary, others: Array) -> Dictionary:
	var fails := []
	var m := {}
	var hull := hull_of(site.kind)
	var wh := world_hull(site, hull)
	var by := {}
	for r in roads: by[r.id] = r
	var wreck: bool = site.role == "wreck"
	# --- grounding
	var pts := probes(gen, site)
	var tf := place(gen, site)
	if wreck:
		var y: float = tf.origin.y
		var lo := INF; var hi := -INF
		for p in pts:
			lo = minf(lo, p.y); hi = maxf(hi, p.y)
		var fl := y - lo; var sink := hi - y
		var pl := fit_plane(pts)
		var slope := rad_to_deg(atan(Vector2(pl[1], pl[2]).length()))
		m["float_m"] = fl; m["sink_m"] = sink; m["slope_deg"] = slope
		if fl > WRECK_FLOAT_MAX: fails.append("%s floats %.2f m over the ground" % [site.name, fl])
		if sink > WRECK_FLOAT_MAX: fails.append("%s sinks %.2f m into the ground" % [site.name, sink])
		if slope > WRECK_SLOPE_MAX_DEG: fails.append("%s stands on a %.1f deg slope" % [site.name, slope])
	else:
		var pl := fit_plane(pts)
		var worst := 0.0
		for p in pts: worst = maxf(worst, absf(p.y - (pl[0] + pl[1] * p.x + pl[2] * p.z)))
		var tilt := rad_to_deg(acos(clampf(tf.basis.y.dot(Vector3.UP), -1.0, 1.0)))
		m["wheel_err_m"] = worst; m["tilt_deg"] = tilt
		if worst > VEHICLE_WHEEL_ERR: fails.append("%s: a wheel is %.2f m off the fitted ground plane" % [site.name, worst])
		if tilt > VEHICLE_TILT_MAX_DEG: fails.append("%s tilted %.1f deg" % [site.name, tilt])
	# --- roads: carriageway clearance (edge gap) of the whole footprint
	var min_edge := INF; var min_edge_road := ""
	for r in roads:
		if r.id == site.road and not wreck: continue   # parked: the pad / bay it stands on (checked below)
		var P: PackedVector2Array = lines[r.id].P
		var half := float(r.width) * 0.5
		for w in wh:
			var d := INF
			for i in P.size() - 1: d = minf(d, _seg_dist(w, P[i], P[i + 1]) - half)
			if r.has("disc"): d = minf(d, w.distance_to(r.disc.at) - float(Wild.TURN_R))
			if d < min_edge: min_edge = d; min_edge_road = r.id
	m["min_edge_gap_m"] = min_edge
	if wreck and min_edge < WRECK_EDGE_GAP: fails.append("%s footprint %.2f m from the %s carriageway edge (< %.1f)" % [site.name, min_edge, min_edge_road, WRECK_EDGE_GAP])
	# --- parked: inside the pad / bay, off the through lane
	if site.role == "parked":
		var rd: Dictionary = by[site.road]
		var P: PackedVector2Array = lines[site.road].P
		var half := float(rd.width) * 0.5
		if site.kind == "settlement_pickup":
			var c: Vector2 = rd.disc.at
			var far := 0.0; var near_ := INF
			for w in wh:
				far = maxf(far, w.distance_to(c)); near_ = minf(near_, w.distance_to(c))
			m["pad_reach_m"] = far; m["pad_inner_m"] = near_
			if far > Wild.TURN_R - 0.5: fails.append("%s reaches %.2f m from the pad centre (pad r %.0f)" % [site.name, far, Wild.TURN_R])
			var mouth := INF   # the D2 stub into the pad: stations 0..TURN_R + 4
			for w in wh:
				for i in mini(int(Wild.TURN_R) + 4, P.size() - 2): mouth = minf(mouth, _seg_dist(w, P[i], P[i + 1]) - half)
			m["mouth_gap_m"] = mouth
			if mouth < 2.0: fails.append("%s is %.2f m from the road mouth lane (< 2)" % [site.name, mouth])
		else:
			var bp := Wild._pl_run("r1_passing_bay_d1_12m", site.road, float(rd.bay.s), 1.0)
			bp.mirror = float(rd.bay.side) < 0.0
			var f0: Array = Wild._frame(bp, lines, 0.0, 6.0)
			var umin := INF; var umax := -INF; var vmin := INF; var vmax := -INF
			for w in wh:
				var u: float = (w - f0[0]).dot(f0[1]); var v: float = (w - f0[0]).dot(f0[2]) + 6.0
				umin = minf(umin, u); umax = maxf(umax, u); vmin = minf(vmin, v); vmax = maxf(vmax, v)
			m["bay_u_m"] = [umin, umax]; m["bay_v_m"] = [vmin, vmax]
			if umin < half + 0.3: fails.append("%s within %.2f m of the D1 lane (< 0.3)" % [site.name, umin - half])
			if umax > 4.7 or vmin < 1.6 or vmax > 10.2: fails.append("%s leaves the bay surface (u %.2f..%.2f, z %.2f..%.2f)" % [site.name, umin, umax, vmin, vmax])
	# --- pad radius, POI pads, play area
	for pad in gen.pads:
		var d := INF
		for w in wh: d = minf(d, w.distance_to(pad.at) - float(pad.radius))
		if d < 0.5: fails.append("%s overlaps the %s pad (%.2f m)" % [site.name, pad.id, d])
	for w in wh:
		if maxf(absf(w.x), absf(w.y)) > float(gen.config.PLAY_HALF) - 2.0: fails.append("%s outside the play area" % site.name); break
	# --- props: rails, signs, delineators, the cattle grid, wing fences (standing structure); dressing is skipped under sites
	var cache := _cache   # footprints of the prop pieces are kept across calls (the search scans thousands)
	var min_prop := INF; var min_prop_id := ""
	var dress_hits := 0
	for pl in lay.placements:
		var ph := Props._footprint(cache, pl.id)
		var wp := PackedVector2Array()
		for h in ph: wp.append(Props.world_of(pl, lay.lines, h.x, h.y))
		var dd := poly_dist(wh, wp)
		if Props.DRESSING.has(pl.id):
			if dd < 0.05: dress_hits += 1
			continue
		if dd < min_prop: min_prop = dd; min_prop_id = pl.id
		if dd < PROP_GAP: fails.append("%s within %.2f m of %s (%s)" % [site.name, dd, pl.id, pl.role])
	m["min_prop_gap_m"] = min_prop; m["min_prop_id"] = min_prop_id; m["dressing_overlaps"] = dress_hits
	if dress_hits > 0: fails.append("%s overlaps %d dressing pieces" % [site.name, dress_hits])
	# --- other sites
	for o in others:
		var dd := poly_dist(wh, o[1])
		m["gap_to_" + String(o[0])] = dd
		if dd < SITE_GAP: fails.append("%s within %.2f m of %s" % [site.name, dd, o[0]])
	# --- authored trail corridors: the seed matrix sweeps a standing capsule (r 0.32) along the centre and both sides
	# (+-0.6 m) of every generator route; a site whose footprint reaches into that band blocks the trail
	if "routes" in gen:
		var min_trail := INF
		for route in gen.routes:
			for i in range(route.size() - 1):
				for k in wh.size():
					var a: Vector2 = wh[k]; var b: Vector2 = wh[(k + 1) % wh.size()]
					for q in 9:
						min_trail = minf(min_trail, _seg_dist(a.lerp(b, q / 8.0), route[i], route[i + 1]))
		if min_trail < INF:
			m["min_trail_gap_m"] = min_trail
			if min_trail < TRAIL_GAP: fails.append("%s footprint %.2f m from an authored trail centreline (< %.2f: 0.6 m corridor side + 0.32 m capsule + margin)" % [site.name, min_trail, TRAIL_GAP])
	# --- foliage reservation (relay_generator.reserved)
	if gen.road_clear.get(Vector2i(floori(site.pos.x), floori(site.pos.y)), INF) >= 1.21: fails.append("%s centre not reserved for foliage" % site.name)
	return {"fails": fails, "m": m}

## All sites. {ok, failures, sites: {name: metrics}, deterministic}
static func validate(gen, roads: Array, lay: Dictionary = {}) -> Dictionary:
	if lay.is_empty(): lay = Props.layout(gen, roads)
	var lines := {}
	for r in roads: lines[r.id] = Wild._line(r)
	var ss := Sites.sites(roads, lines)
	var hulls := []
	for s in ss: hulls.append([s.name, world_hull(s, hull_of(s.kind))])
	var fails := []
	var per := {}
	for i in ss.size():
		var others := []
		for j in ss.size():
			if j != i: others.append(hulls[j])
		var r := check_site(gen, roads, lines, lay, ss[i], others)
		fails.append_array(r.fails); per[ss[i].name] = r.m
	var s2 := Sites.sites(roads)
	var det := JSON.stringify(_sig(ss)) == JSON.stringify(_sig(s2))
	if not det: fails.append("sites not deterministic")
	return {"ok": fails.is_empty(), "failures": fails, "sites": per, "count": ss.size(), "deterministic": det}

static func _sig(ss: Array) -> Array:
	var out := []
	for s in ss: out.append([s.name, s.kind, snappedf(s.pos.x, 0.001), snappedf(s.pos.y, 0.001), snappedf(s.yaw, 0.0001)])
	return out
