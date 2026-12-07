extends RefCounted
## Gear shadow proxy (road/perf phase R0, gear part). One worn kit is up to 11 skinned pieces x 1-5 surfaces, and every
## surface is drawn 5 times (colour + 4 directional-shadow cascades) = ~170 draws per rig (llvmpipe, 6 rigs: 1528 draws).
## The colour pass keeps one node per piece (merging the colour meshes was tried and measured SLOWER, see
## docs/roads/road_plan.md section 7: it loses per-piece culling / draw ordering). What the shadow cascades draw is
## replaced by ONE skinned proxy mesh: the casting pieces' LOD1 meshes (~40% of the triangles, no materials to switch)
## merged into one surface per vertex format, drawn SHADOWS_ONLY. All gear glTFs share the same 53-joint Appearance-Proof
## skin (same bind names and poses, checked by test_gear_batch.gd), so bone indices need no remap and one Skin serves
## the proxy. Results are cached by key, so six rigs in the same kit share one mesh.
static var _cache := {}

static func clear_cache() -> void:
	_cache.clear()

static func surface_tris(mesh: Mesh, s: int) -> int:
	var arr := mesh.surface_get_arrays(s)
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx != null and idx.size() > 0: return idx.size() / 3
	return (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3

## sources: [{id, mesh (the LOD1 mesh), skin}] of the CASTING pieces. Returns {mesh: ArrayMesh, skin, tris, surfaces,
## ids}; mesh is null for an empty list.
static func shadow_proxy(sources: Array, key: String) -> Dictionary:
	if _cache.has(key): return _cache[key]
	var groups := {}        # vertex format -> SurfaceTool
	var tris := 0
	var aabb := AABB()
	var first := true
	var skin: Skin = null
	var ids := []
	for src in sources:
		var mesh: Mesh = src.mesh
		ids.append(src.id)
		if skin == null: skin = src.skin
		var a := mesh.get_aabb()
		aabb = a if first else aabb.merge(a)
		first = false
		for s in mesh.get_surface_count():
			var fmt: int = mesh.surface_get_format(s)
			if not groups.has(fmt):
				var st := SurfaceTool.new()
				if fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS: st.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS)
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[fmt] = st
			groups[fmt].append_from(mesh, s, Transform3D.IDENTITY)
			tris += surface_tris(mesh, s)
	var out := {"mesh": null, "skin": skin, "tris": tris, "surfaces": 0, "ids": ids}
	if not groups.is_empty():
		var am := ArrayMesh.new()
		var fks := groups.keys(); fks.sort()
		for fk in fks:
			(groups[fk] as SurfaceTool).commit(am)
			out.surfaces += 1
		am.custom_aabb = aabb
		out.mesh = am
	_cache[key] = out
	return out
