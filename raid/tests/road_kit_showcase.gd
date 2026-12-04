extends RefCounted
## Road kit showcase helpers (test / capture / bench only; no gameplay code, nothing in the game loads this).
## Artie's city_road_kit v1 / v2 and bridge B2 live under res://assets/city_road_kit/{v1,v2,bridge_b2}. Every glTF has
## <id>_LOD0 / _LOD1 (B2 also _LOD2) meshes that are all visible after import, a hidden <id> mesh holding the _col
## StaticBody3D, and snap_* / mk_* Node3D markers (+Z = OUT of the piece). This file wires pieces together with the
## kit's own snap rule and picks the LOD to show.
const BASE := "res://assets/city_road_kit"
const KITS := ["v1", "v2", "bridge_b2"]
const BRIDGE := "city_bridge_b2_"

static func report(kit: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/%s/BUILD-REPORT.json" % [BASE, kit]))

static func piece_ids(kit: String) -> Array:
	var ids: Array = report(kit)["assets"].keys()
	ids.sort()
	return ids

static func load_piece(kit: String, id: String) -> Node3D:
	return (load("%s/%s/%s.gltf" % [BASE, kit, id]) as PackedScene).instantiate() as Node3D

## Show only the mesh node named <id>_LOD<lod> (LOD1 / LOD2 fall back to the last LOD the piece has).
static func set_lod(root: Node, lod: int) -> void:
	var have := {}
	for n in root.find_children("*_LOD?", "MeshInstance3D", true, false):
		have[int(String(n.name).right(1))] = true
	var want := lod
	while want > 0 and not have.has(want): want -= 1
	for n in root.find_children("*_LOD?", "MeshInstance3D", true, false):
		(n as MeshInstance3D).visible = int(String(n.name).right(1)) == want

## Hierarchical LOD by distance: LOD0 out to lod1_at, LOD1 to lod2_at (or forever when the piece has no LOD2).
static func set_lod_ranges(root: Node, lod1_at: float, lod2_at: float, margin := 4.0) -> void:
	var has2 := not root.find_children("*_LOD2", "MeshInstance3D", true, false).is_empty()
	for n in root.find_children("*_LOD?", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		m.visible = true
		m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		match int(String(m.name).right(1)):
			0: m.visibility_range_begin = 0.0; m.visibility_range_end = lod1_at
			1: m.visibility_range_begin = lod1_at; m.visibility_range_end = lod2_at if has2 else 0.0
			2: m.visibility_range_begin = lod2_at; m.visibility_range_end = 0.0

## Transform of a node relative to its piece root.
static func rel_xf(root: Node, n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur := n
	while cur != root and cur != null:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

static func marker(root: Node, name: String) -> Transform3D:
	return rel_xf(root, root.find_child(name, true, false))

## Place `b` (already a child of the same world) so its snap `b_snap` meets snap `a_snap` of `a`, facing the other way
## (marker +Z points out of the piece, so a joint has the two +Z axes opposed, origins equal).
static func join_snaps(a: Node3D, a_snap: String, b: Node3D, b_snap: String) -> void:
	var sa: Transform3D = a.transform * marker(a, a_snap)
	var flip := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	b.transform = sa * flip * marker(b, b_snap).affine_inverse()

static func add(world: Node3D, kit: String, id: String, lod := 0) -> Node3D:
	var p := load_piece(kit, id)
	world.add_child(p)
	p.name = id + "_" + str(world.get_child_count())
	if lod >= 0: set_lod(p, lod)
	return p

## Chain pieces start -> end along an arm from `from`/`from_snap`; each entry is [kit, id] or [kit, id, reversed].
## Returns the nodes; `seams` collects [a, a_snap, b, b_snap] for the seam check.
static func chain(world: Node3D, from: Node3D, from_snap: String, items: Array, seams: Array, lod := 0) -> Array:
	var out := []
	var prev := from
	var prev_snap := from_snap
	for it in items:
		var p := add(world, it[0], it[1], lod)
		var rev: bool = it.size() > 2 and it[2]
		var join := "snap_end" if rev else "snap_start"
		join_snaps(prev, prev_snap, p, join)
		seams.append([prev, prev_snap, p, join])
		prev = p
		prev_snap = "snap_start" if rev else "snap_end"
		out.append(p)
	return out

## Representative arterial street: v2 22 m four-way junction at the origin, and on the +Z arm
## stop-line run -> taper (flat end first) -> crowned runs (UV phases a / b / c) -> crowned zebra with dropped kerbs ->
## crowned runs; on the -Z arm a shorter flat arm with the zebra. Returns {root, nodes, seams}.
static func build_street(world: Node3D, lod := 0) -> Dictionary:
	var seams := []
	var jn := add(world, "v2", "city_junction_art_4way_v2", lod)
	var north := chain(world, jn, "snap_north", [
		["v2", "city_road_art_stop_8m"], ["v2", "city_road_art_taper_8m", true],
		["v2", "city_road_art_crown_8m"], ["v2", "city_road_art_crown_8m_b"], ["v2", "city_road_art_crown_8m_c"],
		["v2", "city_road_art_crown_xwalk_ramps_8m"], ["v2", "city_road_art_crown_8m"], ["v2", "city_road_art_crown_8m_b"],
		["v2", "city_road_art_crown_8m_c"], ["v2", "city_road_art_crown_8m"]], seams, lod)
	var south := chain(world, jn, "snap_south", [
		["v2", "city_road_art_stop_8m"], ["v2", "city_road_art_xwalk_ramps_8m"], ["v1", "city_road_art_8m_b"],
		["v1", "city_road_art_8m"]], seams, lod)
	var east := chain(world, jn, "snap_east", [["v2", "city_road_art_stop_8m"], ["v1", "city_road_art_8m"]], seams, lod)
	return {"junction": jn, "nodes": [jn] + north + south + east, "seams": seams}

## B2 span: v1 arterial runs -> 24 m taper -> end truss + deck, four truss + deck modules, the police deck with
## its truss, end truss + deck -> far taper -> arterial runs; abutments under each bank end; heat-3 props on markers.
static func build_bridge(world: Node3D, lod := 0, with_props := true) -> Dictionary:
	var seams := []
	var nodes := []
	var first := add(world, "v1", "city_road_art_8m", lod)
	nodes.append(first)
	var prev := first
	var prev_snap := "snap_end"
	var taper := add(world, "bridge_b2", BRIDGE + "taper_24m", lod)
	join_snaps(prev, prev_snap, taper, "snap_start"); seams.append([prev, prev_snap, taper, "snap_start"]); nodes.append(taper)
	var decks := []
	var d_prev := taper
	var d_snap := "snap_end"
	var plan := ["deck_8m", "deck_8m", "deck_8m", "deck_8m_police", "deck_8m", "deck_8m"]
	for i in plan.size():
		var d := add(world, "bridge_b2", BRIDGE + plan[i], lod)
		join_snaps(d_prev, d_snap, d, "snap_start"); seams.append([d_prev, d_snap, d, "snap_start"])
		d_prev = d; d_snap = "snap_end"; decks.append(d); nodes.append(d)
	var far_taper := add(world, "bridge_b2", BRIDGE + "taper_24m", lod)
	join_snaps(d_prev, d_snap, far_taper, "snap_end"); seams.append([d_prev, d_snap, far_taper, "snap_end"]); nodes.append(far_taper)
	var far_run := add(world, "v1", "city_road_art_8m", lod)
	join_snaps(far_taper, "snap_start", far_run, "snap_start"); seams.append([far_taper, "snap_start", far_run, "snap_start"]); nodes.append(far_run)
	# trusses ride the deck origins (same 8 m grid)
	for i in decks.size():
		var tid := "truss_end_8m" if (i == 0 or i == decks.size() - 1) else "truss_8m"
		var t := add(world, "bridge_b2", BRIDGE + tid, lod)
		t.transform = (decks[i] as Node3D).transform
		if i == decks.size() - 1: t.transform = t.transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 8))
		nodes.append(t)
	var extras := []
	if with_props:
		# heat-3 police block on the police deck's own markers (marker +Z = the way the prop faces)
		var pd: Node3D = decks[3]
		for mk in pd.find_children("mk_prop_*", "Node3D", true, false):
			var pid := String(mk.name).trim_prefix("mk_prop_")
			pid = pid.substr(0, pid.rfind("_"))
			var prop := add(world, "bridge_b2", BRIDGE + pid, lod)
			prop.transform = pd.transform * rel_xf(pd, mk)
			extras.append(prop)
		# abutments under both bank ends (snap_deck faces the span)
		var near := add(world, "bridge_b2", BRIDGE + "abutment", lod)
		near.transform = (decks[0] as Node3D).transform * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		var far := add(world, "bridge_b2", BRIDGE + "abutment", lod)
		far.transform = (decks[decks.size() - 1] as Node3D).transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 8))
		extras.append(near); extras.append(far)
	nodes.append_array(extras)
	return {"nodes": nodes, "decks": decks, "seams": seams, "taper": taper, "far_taper": far_taper, "extras": extras}

## All visible mesh triangles under a node (what a frame draws for it).
static func tri_count(root: Node) -> int:
	var total := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.visible: continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			total += (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
	return total
