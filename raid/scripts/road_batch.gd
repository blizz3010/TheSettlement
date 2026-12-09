extends RefCounted
## Road chunk batching (road plan §7 and phase R0 (c)). Turns placed road-kit pieces into a few merged meshes so the
## Compatibility renderer draws one surface per material per chunk instead of one per material per piece.
##
## Why: every draw on Compatibility also repeats once per directional-shadow split (4 by default), and per-draw cost,
## not triangles, dominated the #44 bench (street LOD1 had 10x fewer triangles than LOD0 and saved only 30%).
##
## merge(): pieces are bucketed by the 32 m cell their origin falls in (plan §6 "32 m sub-chunks near the player").
## Per cell and per LOD level, every visible surface is appended (SurfaceTool.append_from) into one ArrayMesh surface per
## material, so a cell costs `materials` draws instead of `pieces x materials`. LOD levels become per-chunk
## visibility ranges (hierarchical LOD by chunk centre). Collision (_col StaticBody3D) and snap_* / mk_* markers stay
## on the original pieces; only their render meshes are hidden or freed.
##
## Shadow budget (plan §7): surfaces that lie flat on the road (asphalt, road marks, pavers) cast no shadow, they only
## receive one; pieces passed as `props` cast none when their LOD0 box is under SMALL_PROP_HEIGHT (cones, spike
## strips, drains). Kerbs, trusses, rails, barriers and abutments keep casting. Lamps are budgeted separately (R0 (d)).
##
## instance(): the MultiMesh alternative for comparison (one MultiMeshInstance3D per unique mesh per cell and level).
## It keeps the import's per-piece meshes untouched but can't split shadows per surface.
const CELL := 32.0
const NO_SHADOW_MATERIALS := ["CT_Asphalt", "CT_RoadMark", "CT_Pavers", "CT_Dirt_Relay", "CT_Gravel", "CT_VergeGrass", "CT_GrassCards", "CT_EdgeCrumble", "CT_AshDrift"]  # + R1 dirt surfaces (flat on the ground)
const SMALL_PROP_HEIGHT := 1.2

static func _tex(t: Texture) -> String:
	if t == null: return "-"
	return t.resource_path if t.resource_path != "" else "#%d" % t.get_instance_id()

## Materials that render identically share one merged surface. Imported glTFs each carry their own material copy, so
## identity is the material's name plus everything that changes how it draws (incl. vertex colour as albedo: the R1
## roadside pieces carry their own CT_Asphalt / CT_RoadMark copies with it on, the kit's have it off).
static func mat_key(m: Material) -> String:
	if m == null: return "<null>"
	if not (m is BaseMaterial3D): return "%s#%d" % [m.resource_name, m.get_instance_id()]
	var b := m as BaseMaterial3D
	return "|".join([b.resource_name, _tex(b.albedo_texture), _tex(b.normal_texture), _tex(b.roughness_texture),
		_tex(b.metallic_texture), _tex(b.emission_texture), _tex(b.ao_texture), str(b.albedo_color), str(b.uv1_scale),
		str(b.uv1_offset), str(b.roughness), str(b.metallic), str(b.transparency), str(b.alpha_scissor_threshold),
		str(b.cull_mode), str(b.emission_enabled), str(b.emission), str(b.emission_energy_multiplier),
		str(b.normal_enabled), str(b.normal_scale), str(b.shading_mode), str(b.vertex_color_use_as_albedo)])

## Render meshes of a piece by LOD level: {0: [MeshInstance3D], 1: [...], ...} (nodes named *_LOD<n>).
static func lod_meshes(piece: Node) -> Dictionary:
	var out := {}
	for n in piece.find_children("*_LOD?", "MeshInstance3D", true, false):
		var lv := int(String(n.name).right(1))
		if not out.has(lv): out[lv] = []
		out[lv].append(n)
	return out

static func lod0_height(piece: Node3D) -> float:
	var box := AABB(); var first := true
	var inv := piece.global_transform.affine_inverse()
	for mi in lod_meshes(piece).get(0, []):
		var a: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		box = a if first else box.merge(a); first = false
	return box.size.y

static func casts_shadow(mat: Material, small_prop: bool) -> bool:
	if small_prop: return false
	return mat == null or not NO_SHADOW_MATERIALS.has(mat.resource_name)

static func _cell_of(into_inv: Transform3D, p: Node3D, cell: float) -> Vector2i:
	var o := into_inv * p.global_position
	return Vector2i(floori(o.x / cell), floori(o.z / cell))

## Visibility range for chunk LOD level `lv` given ranges [r1, r2, ...] (LOD0 to r1, LOD1 r1..r2, last level onwards).
static func _set_range(g: GeometryInstance3D, lv: int, ranges: Array, levels: int) -> void:
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	g.visibility_range_begin = 0.0 if lv == 0 else float(ranges[lv - 1])
	g.visibility_range_end = float(ranges[lv]) if lv < levels - 1 else 0.0

## Chunk LOD levels actually needed: ranges + 1, capped by the deepest LOD any piece has (the last level is open-ended).
static func _levels(pieces: Array, ranges: Array) -> int:
	var deepest := 0
	for p in pieces:
		for lv in lod_meshes(p).keys(): deepest = maxi(deepest, lv)
	return mini(ranges.size() + 1, deepest + 1)

## Merge `pieces` (Node3D piece roots already in the tree) into chunk MeshInstance3Ds under `into`.
## opts: cell (32.0), lod_ranges ([] = LOD0 only, e.g. [40.0, 90.0]), props ([] piece roots treated as props),
##       shadow_policy (true), source ("hide" | "free" | "keep").
## Returns {chunks: [MeshInstance3D], surfaces_before, surfaces_after, tris: {level: n}, no_shadow_surfaces}.
static func merge(into: Node3D, pieces: Array, opts := {}) -> Dictionary:
	var cell: float = opts.get("cell", CELL)
	var ranges: Array = opts.get("lod_ranges", [])
	var props: Array = opts.get("props", [])
	var policy: bool = opts.get("shadow_policy", true)
	var levels := _levels(pieces, ranges)
	var inv := into.global_transform.affine_inverse()
	var buckets := {}  # "cx,cz|lv|shadow" -> {"cell", "lv", "shadow", "mats": {key: [SurfaceTool, Material]}}
	var before := 0
	for p in pieces:
		var piece := p as Node3D
		var lm := lod_meshes(piece)
		if lm.is_empty(): continue
		var have: Array = lm.keys(); have.sort()
		var small := policy and props.has(piece) and lod0_height(piece) < SMALL_PROP_HEIGHT
		var c := _cell_of(inv, piece, cell)
		var origin := Vector3(c.x * cell, 0.0, c.y * cell)
		for lv in levels:
			var use: int = have[0]
			for h in have: if h <= lv: use = h
			for mi_node in lm[use]:
				var mi := mi_node as MeshInstance3D
				if mi.mesh == null: continue
				var xf := Transform3D(Basis.IDENTITY, -origin) * inv * mi.global_transform
				for s in mi.mesh.get_surface_count():
					if lv == 0: before += 1
					var mat := mi.get_active_material(s)
					var sh := casts_shadow(mat, small) if policy else true
					var bk := "%d,%d|%d|%s" % [c.x, c.y, lv, sh]
					if not buckets.has(bk): buckets[bk] = {"cell": c, "lv": lv, "shadow": sh, "mats": {}}
					var mats: Dictionary = buckets[bk].mats
					var mk := mat_key(mat)
					if not mats.has(mk):
						var st := SurfaceTool.new()
						mats[mk] = [st, mat]
					(mats[mk][0] as SurfaceTool).append_from(mi.mesh, s, xf)
	var chunks := []
	var after := 0
	var tris := {}
	var no_shadow := 0
	var keys := buckets.keys(); keys.sort()
	for bk in keys:
		var b: Dictionary = buckets[bk]
		var am := ArrayMesh.new()
		var mkeys: Array = b.mats.keys(); mkeys.sort()
		for mk in mkeys:
			var st: SurfaceTool = b.mats[mk][0]
			st.commit(am)
			am.surface_set_material(am.get_surface_count() - 1, b.mats[mk][1])
			var a := am.surface_get_arrays(am.get_surface_count() - 1)
			var idx = a[Mesh.ARRAY_INDEX]
			var t: int = (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
			tris[b.lv] = tris.get(b.lv, 0) + t
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.name = "road_chunk_%d_%d_lod%d%s" % [b.cell.x, b.cell.y, b.lv, "" if b.shadow else "_noshadow"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if b.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if levels > 1: _set_range(mi, b.lv, ranges, levels)
		into.add_child(mi)
		mi.position = Vector3(b.cell.x * cell, 0.0, b.cell.y * cell)
		chunks.append(mi)
		if b.lv == 0:
			after += am.get_surface_count()
			if not b.shadow: no_shadow += am.get_surface_count()
	_retire(pieces, opts.get("source", "hide"))
	return {"chunks": chunks, "surfaces_before": before, "surfaces_after": after, "tris": tris, "no_shadow_surfaces": no_shadow}

## MultiMesh alternative: one MultiMeshInstance3D per (unique mesh, cell, level). Same opts as merge().
static func instance(into: Node3D, pieces: Array, opts := {}) -> Dictionary:
	var cell: float = opts.get("cell", CELL)
	var ranges: Array = opts.get("lod_ranges", [])
	var props: Array = opts.get("props", [])
	var policy: bool = opts.get("shadow_policy", true)
	var levels := _levels(pieces, ranges)
	var inv := into.global_transform.affine_inverse()
	var groups := {}  # "meshid|cx,cz|lv|shadow" -> {mesh, cell, lv, shadow, xfs}
	for p in pieces:
		var piece := p as Node3D
		var lm := lod_meshes(piece)
		if lm.is_empty(): continue
		var have: Array = lm.keys(); have.sort()
		var small := policy and props.has(piece) and lod0_height(piece) < SMALL_PROP_HEIGHT
		var c := _cell_of(inv, piece, cell)
		var origin := Vector3(c.x * cell, 0.0, c.y * cell)
		for lv in levels:
			var use: int = have[0]
			for h in have: if h <= lv: use = h
			for mi_node in lm[use]:
				var mi := mi_node as MeshInstance3D
				if mi.mesh == null: continue
				var gk := "%d|%d,%d|%d|%s" % [mi.mesh.get_instance_id(), c.x, c.y, lv, not small]
				if not groups.has(gk): groups[gk] = {"mesh": mi.mesh, "cell": c, "lv": lv, "shadow": not small, "xfs": []}
				groups[gk].xfs.append(Transform3D(Basis.IDENTITY, -origin) * inv * mi.global_transform)
	var out := []
	var draws := 0
	for gk in groups:
		var g: Dictionary = groups[gk]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g.mesh
		mm.instance_count = g.xfs.size()
		for i in g.xfs.size(): mm.set_instance_transform(i, g.xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if levels > 1: _set_range(mmi, g.lv, ranges, levels)
		into.add_child(mmi)
		mmi.position = Vector3(g.cell.x * cell, 0.0, g.cell.y * cell)
		out.append(mmi)
		if g.lv == 0: draws += (g.mesh as Mesh).get_surface_count()
	_retire(pieces, opts.get("source", "hide"))
	return {"instances": out, "surfaces_after": draws}

static func _retire(pieces: Array, how: String) -> void:
	if how == "keep": return
	for p in pieces:
		for lv_list in lod_meshes(p).values():
			for mi in lv_list:
				if how == "free": (mi as Node).queue_free()
				else: (mi as MeshInstance3D).visible = false

## Undo a "hide" merge (bench / review shots only): drop the chunks and show the pieces again at `lod` (-1 = all).
static func unmerge(chunks: Array, pieces: Array) -> void:
	for c in chunks: (c as Node).queue_free()
	for p in pieces:
		for lv_list in lod_meshes(p).values():
			for mi in lv_list: (mi as MeshInstance3D).visible = true
