extends RefCounted
## TASKS item 12, medium #11-#15 (+ #10/#13 residue): render-only mid-poly pass over the hub's
## remaining script-built primitives. Every visible BoxMesh / CylinderMesh / SphereMesh under the
## target roots gets a bevelled or lathed mid-poly mesh of the same size, and a triplanar PBR
## material (normal + ORM from textures already on main) that keeps the original art-directed colour.
## A few hero props get modelled shapes: pantry crocks + knob lids, wicker baskets (#11),
## tapered 16-32 side fishing rods, spool reels and waisted bobbers (#15).
## Pinned builders (cooking_prep_detail.gd, inn_*.gd, tailor_atelier.gd, market_expansion.gd,
## fishing_trader_visuals.gd ...) are untouched; colliders, node names, transforms and metas stay.
## Runs after the staff NPC swap (so after P2 / P2B). ITEM12_MEDIUM=off skips all;
## ITEM12_<ITEM>=off skips one item (COOKING, INN, TAILOR, MARKET, FISHING). Idempotent.
const Kit = preload("res://raid/scripts/item12/mid_kit.gd")

## id -> [node paths under the world]
const TARGETS := {
	"cooking": ["WestCookingDressing"],
	"inn": ["SettlementInnExpansion", "InnLakesideV088"],
	"tailor": ["TailorAtelier"],
	"market": ["MarketExpansion/DanStand", "MarketExpansion/AtlasStand", "MarketExpansion/PsyStand"],
	"fishing": ["FishingTraderVisualController"],
}
const TIMEOUT_MS := 900000

static func enabled(item := "") -> bool:
	if OS.get_environment("ITEM12_MEDIUM") == "off":
		return false
	return item == "" or OS.get_environment("ITEM12_" + item.to_upper()) != "off"

static func install(world: Node3D) -> void:
	if not enabled() or not is_instance_valid(world) or not world.is_inside_tree():
		return
	if world.has_meta("item12_medium") or world.has_meta("item12_medium_pending"):
		return
	world.set_meta("item12_medium_pending", true)
	var tree := world.get_tree()
	var state := {"cb": Callable(), "t0": Time.get_ticks_msec(), "frames": 0}
	state.cb = func() -> void:
		if not is_instance_valid(world):
			tree.process_frame.disconnect(state.cb)
			return
		# The staff swap is the last startup swap; without it (STAFF_NPCS=off) wait for P2B, then P2.
		var ready: bool = world.has_meta("staff_npcs") or (OS.get_environment("STAFF_NPCS") == "off" and (world.has_meta("p2b") or world.has_meta("p2_art")))
		state.frames = state.frames + 1 if ready else 0
		if state.frames >= 3 or Time.get_ticks_msec() - state.t0 > TIMEOUT_MS:
			tree.process_frame.disconnect(state.cb)
			var r := apply(world)
			r["after_settle"] = ready
			world.remove_meta("item12_medium_pending")
			world.set_meta("item12_medium", r)
	tree.process_frame.connect(state.cb)

static func apply(world: Node3D) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var res := {"ok": true, "items": {}}
	for id in TARGETS:
		if not enabled(id):
			res.items[id] = {"skipped": true}
			continue
		var acc := {"roots": 0, "replaced": 0, "boxes": 0, "cylinders": 0, "spheres": 0, "hero": 0, "material_kept": 0, "tris_before": 0, "tris_after": 0, "kinds": {}}
		for path in TARGETS[id]:
			var root := world.get_node_or_null(path) as Node3D
			if root == null:
				continue
			acc.roots += 1
			upgrade(root, acc)
		if acc.roots == 0:
			acc["ok"] = false; res.ok = false
		res.items[id] = acc
	res["apply_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return res

static func skip_branch(n: Node) -> bool:
	var p := n
	while p != null:
		var nm := String(p.name)
		if nm.begins_with("Midstyle") or nm.begins_with("P2") or nm.begins_with("Staff") or nm.begins_with("CoverageStudy"):
			return true
		if p is Skeleton3D:
			return true
		p = p.get_parent()
	return false

static func upgrade(root: Node3D, acc: Dictionary) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.has_meta("item12_mid"):
			continue
		if not (mi.mesh is PrimitiveMesh) or skip_branch(mi):
			continue
		var before := Kit.tris(mi.mesh)
		var src: Material = mi.material_override
		if src == null:
			src = mi.get_active_material(0)
		var kind := classify(mi, src)
		var new_mesh: Mesh = hero(mi, kind, acc)
		if new_mesh == null:
			new_mesh = generic(mi, acc)
		if new_mesh == null:
			continue   # paper-thin decals, hemispheres, prisms/quads: left as main has them
		var mat := pbr_from(src, kind)
		mi.set_meta("item12_source_mesh", mi.mesh)
		mi.mesh = new_mesh
		acc.replaced += 1
		if mat == null:
			acc.material_kept += 1
			# a material that lived on the primitive resource itself must follow onto the new mesh
			if mi.material_override == null and mi.get_surface_override_material(0) == null and src != null:
				mi.material_override = src
		else:
			mi.set_meta("item12_source_material", src)
			mi.material_override = mat
		acc.kinds[kind] = acc.kinds.get(kind, 0) + 1
		acc.tris_before += before
		acc.tris_after += Kit.tris(mi.mesh)
		mi.set_meta("item12_mid", kind)

const WORDS := {
	"metal": ["iron", "metal", "hinge", "bracket", "nail", "bolt", "reel", "latch", "hook", "chain", "lamp", "lantern", "pipe", "rod_tip", "steel", "brass", "bronze", "rivet", "pot", "kettle"],
	"cloth": ["cloth", "towel", "linen", "awning", "canopy", "banner", "textile", "lining", "curtain", "fabric", "drape", "rug", "cushion", "flag", "bolt_cloth", "garment", "sack"],
	"wicker": ["basket"],
	"leaf": ["hangingherb", "leaf", "plant", "moss", "fern"],
	"ceramic": ["jar", "crock", "bottle", "vase", "bowl", "cup", "mug", "displayfish", "fisheye"],
	"stone": ["stone", "foundation", "step", "plinth", "footing", "pier", "hearth", "chimney"],
	"plaster": ["wall", "plaster", "render"],
}

static func classify(mi: MeshInstance3D, src: Material) -> String:
	# own name first, then the parent's (market parts are named on their parent Node3D)
	for nm in [String(mi.name).to_lower(), String(mi.get_parent().name).to_lower()]:
		for k in ["cloth", "leaf", "ceramic", "metal", "wicker", "stone", "plaster"]:
			for w in WORDS[k]:
				if nm.contains(w):
					return k
	if src is StandardMaterial3D:
		var s := src as StandardMaterial3D
		if s.metallic > 0.4:
			return "metal"
		var c := s.albedo_color
		if c.s < 0.14 and c.v > 0.62:
			return "plaster"
		if c.s < 0.16:
			return "stone"
		if (c.h < 0.15 or c.h > 0.95) and c.s < 0.75 and c.v < 0.75:
			return "wood"
		if c.h >= 0.18 and c.h < 0.45 and c.s > 0.15:
			return "leaf"
		if c.h >= 0.15 and c.h < 0.95 and c.s > 0.2:
			return "cloth"
	return "wood"

static func pbr_from(src: Material, kind: String) -> Material:
	if not (src is StandardMaterial3D):
		return null
	var s := src as StandardMaterial3D
	# Painted signs / textured / glowing / see-through parts keep their material.
	if s.albedo_texture != null or s.emission_enabled or s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or s.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return null
	return Kit.pbr(kind, s.albedo_color, maxf(s.metallic, 0.6) if kind == "metal" else -1.0)

static func world_scale(mi: MeshInstance3D) -> Vector3:
	var b := mi.global_transform.basis.get_scale()
	return Vector3(maxf(absf(b.x), 1e-4), maxf(absf(b.y), 1e-4), maxf(absf(b.z), 1e-4))

static func generic(mi: MeshInstance3D, acc: Dictionary) -> Mesh:
	var sc := world_scale(mi)
	if mi.mesh is BoxMesh:
		var bm := mi.mesh as BoxMesh
		var ws := bm.size * sc
		var mn := minf(ws.x, minf(ws.y, ws.z))
		if mn < 0.002:
			return null   # flat decals / paper: keep
		var rw := clampf(mn * 0.14, 0.003, 0.035)
		var seg := 2 if mn >= 0.06 else 1
		acc.boxes += 1
		return Kit.bevel_box(bm.size, Vector3(rw / sc.x, rw / sc.y, rw / sc.z), seg)
	if mi.mesh is CylinderMesh:
		var cm := mi.mesh as CylinderMesh
		var sides := clampi(cm.radial_segments * 2, 16, 32)
		acc.cylinders += 1
		if minf(cm.top_radius, cm.bottom_radius) < 0.0005:
			var h := cm.height * 0.5
			return Kit.lathe([[0.0, -h], [cm.bottom_radius, -h], [cm.top_radius, h], [0.0, h]], sides, "cone|%.4f|%.4f|%.4f" % [cm.bottom_radius, cm.top_radius, cm.height])
		return Kit.bevel_cylinder(cm.bottom_radius, cm.top_radius, cm.height, sides)
	if mi.mesh is SphereMesh:
		var sm := mi.mesh as SphereMesh
		if sm.is_hemisphere:
			return null
		acc.spheres += 1
		return Kit.smooth_sphere(sm.radius, sm.height, 12)
	return null

## Modelled shapes for hero props; returns null to fall back to the generic bevel.
static func hero(mi: MeshInstance3D, kind: String, acc: Dictionary) -> Mesh:
	var nm := String(mi.name)
	var m: Mesh = null
	if nm.begins_with("PantryJar") and mi.mesh is CylinderMesh:
		var c := mi.mesh as CylinderMesh
		var r := c.bottom_radius; var h := c.height * 0.5
		# glazed crock: foot, belly, shoulder, neck, rolled rim
		m = Kit.lathe([[0.0, -h], [r * 0.80, -h], [r * 0.88, -h + 0.006], [r * 0.97, -h + c.height * 0.25], [r, -h + c.height * 0.55],
			[r * 0.93, h - c.height * 0.18], [r * 0.80, h - c.height * 0.10], [r * 0.78, h - 0.012], [r * 0.86, h - 0.006], [r * 0.84, h], [0.0, h]], 28, "crock|%.4f|%.4f" % [r, c.height])
	elif nm.begins_with("PantryLid") and mi.mesh is CylinderMesh:
		var c := mi.mesh as CylinderMesh
		var r := c.bottom_radius; var h := c.height * 0.5
		m = Kit.lathe([[0.0, -h], [r * 0.98, -h], [r, -h + c.height * 0.4], [r * 0.9, h - c.height * 0.15], [r * 0.35, h], [r * 0.3, h + 0.012], [r * 0.22, h + 0.03], [0.0, h + 0.032]], 28, "lid|%.4f|%.4f" % [r, c.height])
	elif nm.begins_with("GroundBobber") and mi.mesh is SphereMesh:
		var s := mi.mesh as SphereMesh
		var r := s.radius; var h := s.height * 0.5
		# float body with a waist and a stem
		m = Kit.lathe([[0.0, -h], [r * 0.25, -h + 0.006], [r * 0.85, -h * 0.45], [r, -h * 0.05], [r * 0.92, h * 0.2], [r * 0.4, h * 0.55], [r * 0.12, h * 0.6], [r * 0.1, h], [0.0, h + 0.002]], 20, "bobber|%.4f|%.4f" % [r, s.height])
	elif nm.begins_with("Reel") and mi.mesh is BoxMesh:
		var b := (mi.mesh as BoxMesh).size
		var r := minf(b.x, b.z) * 0.5; var w := b.y * 0.5
		# spool reel (axis up), the node keeps its box transform
		m = Kit.lathe([[0.0, -w], [r, -w], [r, -w + 0.006], [r * 0.55, -w + 0.009], [r * 0.5, w - 0.009], [r, w - 0.006], [r, w], [0.0, w]], 20, "reel|%.4f|%.4f" % [r, b.y])
	if m != null:
		acc.hero += 1
	return m
