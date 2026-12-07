extends SceneTree
## Gear draw budget (road/perf phase R0, gear part): shadow budget + gear_batch.gd shadow proxy + GearArt.show_worn_fast.
## - every gear glTF (44 pieces, LOD0 + LOD1) carries the SAME skin (53 joints, same names, same bind poses), the
##   precondition for merging pieces into one skinned proxy with no bone remap;
## - shadow budget: which slots cast; default shirt / pants / boots stop casting under an E3 piece; budget=false lifts it;
## - show_worn_fast: same shown ids / order / per-piece colour nodes as show_worn, no piece casts, ONE SHADOWS_ONLY proxy
##   holding exactly the casting pieces' LOD1 triangles / vertices / positions / bone data (all tiers, kits, LODs);
## - cache, replace, detach, empty / no-art / show-rule cases; the raid avatar wears the fast form.
## Headless (no window). Writes nothing.
const GearArt = preload("res://raid/scripts/gear_tiers/gear_art.gd")
const Batch = preload("res://raid/scripts/gear_tiers/gear_batch.gd")
const GearAvatar = preload("res://raid/scripts/gear_tiers/gear_avatar.gd")
const DefaultOutfit = preload("res://raid/scripts/outfit/default_outfit.gd")
const RIG := "res://models/Appearance-Proof.glb"
const SLOTS_ALL := ["helmet", "visor", "body_armor", "headset", "face_cover", "tactical_rig", "backpack", "jacket", "pants", "gloves", "boots"]
var failures: Array = []
var checks := 0
var facts := {}

class FakePlayer:
	extends Node3D
	var avatar: MeshInstance3D
	var velocity := Vector3.ZERO
	var crouched := false
	func _init():
		avatar = MeshInstance3D.new(); avatar.mesh = CapsuleMesh.new(); avatar.position.y = 0.9; add_child(avatar)

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize():
	call_deferred("run")

static func kit(t: int, slots: Array = SLOTS_ALL) -> Array:
	return slots.map(func(s): return "gear_%s_t%d" % [s, t])

func rig() -> Skeleton3D:
	var r: Node3D = (load(RIG) as PackedScene).instantiate()
	root.add_child(r)
	var sk := r.find_child("Skeleton3D", true, false) as Skeleton3D
	DefaultOutfit.dress(sk, DefaultOutfit.ORDER, 0, r.find_child("ProofBody", true, false) as MeshInstance3D)
	return sk

func run():
	check_skins()
	check_policy_rules()
	var sk := rig()
	check_proxy(sk)
	check_nodes(sk)
	await check_avatar()
	print("GEAR_BATCH_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)

# ------------------------------------------------------------------ one shared skin
func check_skins():
	var ref: Skin = null
	var n := 0
	var same := true
	var names_ok := true
	for id in GearArt.ids():
		if not GearArt.has_art(id): continue
		for lod in [0, 1]:
			var m := GearArt._source(id, lod)
			if m.is_empty(): same = false; continue
			var sk: Skin = m.skin
			if ref == null: ref = sk
			n += 1
			if sk.get_bind_count() != ref.get_bind_count(): same = false; continue
			for b in sk.get_bind_count():
				if sk.get_bind_name(b) != ref.get_bind_name(b): names_ok = false
				if not sk.get_bind_pose(b).is_equal_approx(ref.get_bind_pose(b)): same = false
	check(n >= 88, "Skin check covers every gear piece at LOD0 + LOD1 (%d meshes)" % n)
	check(ref != null and ref.get_bind_count() == 53, "The shared gear skin has 53 joints")
	check(names_ok, "All gear skins list the same joint names in the same order")
	check(same, "All gear skins share identical bind poses (merge needs no bone remap)")
	facts["pieces_with_skin"] = n

# ------------------------------------------------------------------ shadow rules
func check_policy_rules():
	for t in [1, 2, 3, 4]:
		for s in ["visor", "headset", "face_cover", "tactical_rig", "gloves"]:
			check(not GearArt.casts_shadow("gear_%s_t%d" % [s, t]), "T%d %s casts no shadow (small / hidden layer)" % [t, s])
		for s in ["helmet", "body_armor", "backpack", "jacket", "pants", "boots"]:
			check(GearArt.casts_shadow("gear_%s_t%d" % [s, t]), "T%d %s keeps casting (silhouette)" % [t, s])
	check(GearArt.slot_of("gear_body_armor_t3") == "body_armor" and GearArt.slot_of("gear_visor_t1") == "visor" and GearArt.slot_of("junk") == "", "slot_of parses ids")
	check(GearArt.outfit_casts_shadow("shirt", []) and GearArt.outfit_casts_shadow("pants", [GearArt_id("jacket", 1)]), "Default shirt / pants cast unless their E3 piece is worn")
	check(not GearArt.outfit_casts_shadow("shirt", [GearArt_id("jacket", 2)]) and not GearArt.outfit_casts_shadow("pants", [GearArt_id("pants", 4)]) and not GearArt.outfit_casts_shadow("boots", [GearArt_id("boots", 3)]), "E3 jacket / pants / boots hide the default shirt / pants / boots from the shadow pass")
	check(GearArt.outfit_casts_shadow("boots", [GearArt_id("gloves", 3)]), "Gloves do not hide the default boots")

func GearArt_id(slot: String, t: int) -> String:
	return "gear_%s_t%d" % [slot, t]

# ------------------------------------------------------------------ proxy integrity
func stats(meshes: Array) -> Dictionary:
	var d := {"verts": 0, "idx": 0, "pos": Vector3i.ZERO, "wsum": 0.0, "bmax": 0, "surfaces": 0, "bone_w": 0}
	for m in meshes:
		if m == null: continue
		var mesh := m as Mesh
		for s in mesh.get_surface_count():
			d.surfaces += 1
			var a := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			d.verts += v.size()
			for p in v: d.pos += Vector3i((p * 10000.0).round())
			var idx = a[Mesh.ARRAY_INDEX]
			d.idx += idx.size() if idx != null else v.size()
			var bones = a[Mesh.ARRAY_BONES]; var w = a[Mesh.ARRAY_WEIGHTS]
			if bones != null and v.size() > 0:
				d.bone_w = bones.size() / v.size()
				for b in bones: d.bmax = maxi(d.bmax, b)
				for x in w: d.wsum += x
	return d

func children_of(sk: Skeleton3D, meta: String) -> Array:
	return sk.get_children().filter(func(c): return c.has_meta(meta))

func check_proxy(sk: Skeleton3D):
	var summary := {}
	for t in [1, 2, 3, 4]:
		var kits := {"full": kit(t), "e3": kit(t, ["jacket", "pants", "gloves", "boots"]), "e1": kit(t, ["helmet", "visor", "body_armor"]), "vest_rig_pack": kit(t, ["body_armor", "tactical_rig", "backpack"])}
		for kname in kits:
			var ids: Array = kits[kname]
			for lod in [0, 1]:
				var per := GearArt.show_worn(sk, ids, lod)
				var cast_lod1 := []
				var cast_as_worn := []
				var all_surfaces := 0
				for c in children_of(sk, "gear_art_id"):
					var id := str(c.get_meta("gear_art_id"))
					all_surfaces += (c as MeshInstance3D).mesh.get_surface_count()
					if GearArt.casts_shadow(id):
						cast_lod1.append(GearArt._source(id, 1).mesh)
						cast_as_worn.append((c as MeshInstance3D).mesh)
				var shown := GearArt.show_worn_fast(sk, ids, lod)
				var label := "T%d %s lod%d" % [t, kname, lod]
				check(shown == per, label + ": show_worn_fast shows the same ids in the same order")
				var pieces := children_of(sk, "gear_art_id")
				check(pieces.map(func(c): return str(c.get_meta("gear_art_id"))) == per, label + ": one colour node per piece, in order")
				check(pieces.all(func(c): return c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), label + ": no piece casts a shadow itself")
				var px: MeshInstance3D = sk.get_node_or_null("GearShadowProxy")
				var proxies := children_of(sk, "gear_shadow_proxy")
				check(px != null and proxies.size() == 1 and px.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, label + ": one SHADOWS_ONLY proxy")
				if px == null: continue
				var sa := stats(cast_lod1)
				var sb := stats([px.mesh])
				check(sb.verts == sa.verts and sb.idx == sa.idx, label + ": proxy = the casting pieces' LOD1 triangles (%d) and vertices (%d)" % [sa.idx / 3, sa.verts])
				check(Vector3(sb.pos - sa.pos).length() <= 30.0, label + ": proxy positions identical to the LOD1 meshes (order-free sum)")
				check(absf(sb.wsum - sa.wsum) < 1e-3 * maxf(1.0, sa.wsum) and sb.bmax == sa.bmax and sb.bmax < 53 and sb.bone_w == sa.bone_w, label + ": proxy bone weights / indices (< 53) unchanged, %d weights per vertex" % sb.bone_w)
				check(sb.surfaces <= 2, label + ": proxy has %d surface(s) (vs %d piece surfaces)" % [sb.surfaces, all_surfaces])
				check(px.skin != null and px.skin.get_bind_count() == 53 and px.skeleton == NodePath("..") and px.mesh.get_aabb().size.length() > 0.2, label + ": proxy is bound to the rig (53-joint skin) with an AABB")
				if lod == 0:
					summary["t%d_%s" % [t, kname]] = {"piece_surfaces": all_surfaces, "proxy_surfaces": sb.surfaces, "casting_tris_lod0": stats(cast_as_worn).idx / 3, "proxy_tris_lod1": sb.idx / 3}
	facts["proxy_lod0"] = summary

# ------------------------------------------------------------------ nodes, cache, replace, budget off
func check_nodes(sk: Skeleton3D):
	var ids := kit(1)
	GearArt.show_worn_fast(sk, ids, 0)
	var px: MeshInstance3D = sk.get_node_or_null("GearShadowProxy")
	var sk2 := rig()
	GearArt.show_worn_fast(sk2, ids, 0)
	check(px != null and sk2.get_node("GearShadowProxy").mesh == px.mesh, "Two rigs in the same kit share the cached proxy mesh")
	GearArt.show_worn_fast(sk, ids, 0)
	check(children_of(sk, "gear_shadow_proxy").size() == 1 and children_of(sk, "gear_art_id").size() == 11, "Re-dressing replaces the proxy and the pieces (no pile-up)")
	GearArt.show_worn_fast(sk, kit(2, ["gloves"]), 0)
	check(children_of(sk, "gear_art_id").size() == 1 and sk.get_node_or_null("GearShadowProxy") == null, "Gloves alone cast nothing: no proxy")
	GearArt.show_worn_fast(sk, kit(2, ["helmet", "body_armor"]), 0)
	check(children_of(sk, "gear_art_id").size() == 2 and sk.get_node_or_null("GearShadowProxy") != null, "Helmet + vest: two colour nodes + proxy")
	# LOD1 (mannequin-style) works too.
	GearArt.show_worn_fast(sk, ids, 1)
	check(children_of(sk, "gear_art_id").all(func(c): return int(c.get_meta("lod")) == 1) and sk.get_node_or_null("GearShadowProxy") != null, "lod 1 pieces + proxy")
	# Default outfit under the pieces.
	GearArt.show_worn_fast(sk, ids, 0)
	var under := {}
	for c in children_of(sk, "outfit_piece"): under[str(c.get_meta("outfit_piece"))] = (c as MeshInstance3D).cast_shadow
	check(under.size() == 3 and under.values().all(func(v): return v == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "Full kit: shirt, pants and boots under the E3 pieces stop casting")
	GearArt.show_worn_fast(sk, kit(1, ["helmet", "body_armor"]), 0)
	under.clear()
	for c in children_of(sk, "outfit_piece"): under[str(c.get_meta("outfit_piece"))] = (c as MeshInstance3D).cast_shadow
	check(under.size() == 3 and under.values().all(func(v): return v == GeometryInstance3D.SHADOW_CASTING_SETTING_ON), "No E3 piece: the default outfit keeps casting")
	# Per-piece path (select stage, mannequin): one node per piece, budget on by default, off on request.
	var shown := GearArt.show_worn(sk, ids, 0)
	var per := children_of(sk, "gear_art_id")
	check(shown.size() == 11 and per.size() == 11 and sk.get_node_or_null("GearShadowProxy") == null, "show_worn attaches one node per piece and no proxy")
	var offs := per.filter(func(c): return c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).map(func(c): return str(c.get_meta("gear_art_id")))
	offs.sort()
	check(offs == ["gear_face_cover_t1", "gear_gloves_t1", "gear_headset_t1", "gear_tactical_rig_t1", "gear_visor_t1"], "show_worn applies the shadow budget to the five small slots: " + str(offs))
	GearArt.show_worn(sk, ids, 0, false)
	check(children_of(sk, "gear_art_id").all(func(c): return c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON) and children_of(sk, "outfit_piece").all(func(c): return c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON), "show_worn(budget=false) = everything casts (pre-R0)")
	GearArt.show_worn_fast(sk, ids, 0)
	GearArt.detach_all(sk)
	check(children_of(sk, "gear_art_id").is_empty() and children_of(sk, "gear_shadow_proxy").is_empty(), "detach_all clears the pieces and the proxy")
	GearArt.show_worn_fast(sk, [], 0)
	check(children_of(sk, "gear_art_id").is_empty() and sk.get_node_or_null("GearShadowProxy") == null, "Empty kit shows nothing")
	check(GearArt.show_worn_fast(sk, ["gear_nope_t9", "gear_jacket_t1"], 0) == ["gear_jacket_t1"], "Ids without art are skipped by the fast path too")
	check(GearArt.show_worn_fast(sk, [GearArt_id("visor", 1)], 0).is_empty(), "A lone visor stays hidden (visor rule)")
	check(GearArt.show_worn_fast(sk, [GearArt_id("tactical_rig", 2)], 0).is_empty(), "A rig with no same-tier vest stays hidden (E2 rule)")
	check(GearArt.show_worn_fast(null, ids, 0) == [], "A null skeleton is harmless")

# ------------------------------------------------------------------ the raid avatar
func check_avatar():
	var p := FakePlayer.new(); root.add_child(p)
	var a = GearAvatar.install(p, kit(3))
	await process_frame
	check(a != null and a.attached_ids() == kit(3), "Raid avatar reports the full T3 kit")
	check(a != null and a.skeleton.get_node_or_null("GearShadowProxy") != null and children_of(a.skeleton, "gear_art_id").all(func(c): return c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "Raid avatar wears the fast form (proxy casts, pieces do not)")
	a.set_worn(kit(3, ["jacket", "pants"]))
	check(a.attached_ids() == kit(3, ["jacket", "pants"]) and a.outfit_pieces() == ["shirt", "pants", "boots"], "Avatar set_worn re-dresses and keeps the default outfit")
	a.set_worn([])
	check(a.attached_ids().is_empty() and a.skeleton.get_node_or_null("GearShadowProxy") == null, "Avatar set_worn([]) clears the gear and the proxy")
	p.queue_free()
	await process_frame
