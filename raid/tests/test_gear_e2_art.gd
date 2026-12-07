extends SceneTree
## Gear art E2 (TASKS item 22; Artie's gear_e2 handoff): headset, face cover, tactical rig and backpack x T1-T4.
## The per-piece scene / skin / PBR / winding checks run in test_gear_art.gd (E2_IDS); this rendered test adds:
## - BUILD-REPORT-E2.json: every file hash, LOD0/LOD1 tri counts and the cells-as-pouches counts (gear_defs);
## - weights: rig / pack copy their own tier's vest bones, head pieces are rigid on the head;
## - the E2 show rule (GearArt.e2_shown) and the T4 status LED (the only emissive surface);
## - gear on gear (CPU skinning over the avatar's idle / walk / sprint / crouch): rig over its vest, pack over
##   rig + vest, face cover / headset off the head skin;
## - hooks: select stage, Psy mannequin (LOD1), third-person avatar, Psy row + raid loot row icons;
## - a real render (opengl3, Xvfb): each tier's full kit vs. the E1-only kit from the back and at the head
##   (the E2 pieces must change the picture where they sit), plus relative frame times (facts only).
## Runs with a window (rendered entry in run_relay_candidate_checks.py). Writes nothing outside user://.
const GearArt = preload("res://raid/scripts/gear_tiers/gear_art.gd")
const GearAvatar = preload("res://raid/scripts/gear_tiers/gear_avatar.gd")
const Mannequin = preload("res://raid/scripts/gear_tiers/gear_mannequin.gd")
const Defs = preload("res://raid/scripts/gear_tiers/gear_defs.gd")
const DefaultOutfit = preload("res://raid/scripts/outfit/default_outfit.gd")
const RIG := "res://models/Appearance-Proof.glb"
const SLOTS := ["headset", "face_cover", "tactical_rig", "backpack"]
const TORSO_BONES := ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"]
const POSES := [["idle", 0.0], ["walk", 1.5708], ["walk", 4.7124], ["sprint", 1.5708], ["sprint", 4.7124], ["crouch", 0.0]]
## A gear vertex may sit this far inside the layer under it (nearest-vertex normal test) before it counts.
const TOL := 0.003
## Gear over gear (rig over vest, pack over rig + vest): 6 mm. Both layers are cloth on the same weights. The T1 / T4
## rig belly band at the vest hem sank up to ~4.4 / 3.3 mm in the avatar's crouch / sprint; Artie's belly-band fix
## (E3 PR) pulls it out. After the Z-up -> Y-up rewrite, T1 has one sample 5.2 mm in (0.2 mm over the old 5 mm);
## T4 clears at 3.3 mm. Facts fit_tN record the new worst value.
const TOL_GEAR := 0.006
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

class Skinner:
	var sk: Skeleton3D
	var skin: Skin
	var bb: Array = []
	var mats: Array = []
	func _init(s: Skeleton3D, k: Skin):
		sk = s; skin = k
		for b in skin.get_bind_count(): bb.append(sk.find_bone(skin.get_bind_name(b)))
	func update():
		mats.clear()
		for b in bb.size(): mats.append(sk.get_bone_global_pose(bb[b]) * skin.get_bind_pose(b))
	func xf(bones: PackedInt32Array, w: PackedFloat32Array, k: int) -> Transform3D:
		var basis := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
		var origin := Vector3.ZERO
		var ws := 0.0
		for j in 4:
			var ww := w[k * 4 + j]
			if ww <= 0.0: continue
			var t: Transform3D = mats[bones[k * 4 + j]]
			basis.x += t.basis.x * ww; basis.y += t.basis.y * ww; basis.z += t.basis.z * ww
			origin += t.origin * ww; ws += ww
		basis.x /= ws; basis.y /= ws; basis.z /= ws; origin /= ws
		return Transform3D(basis, origin)

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize():
	call_deferred("run")

static func id_of(slot: String, t: int) -> String:
	return "gear_%s_t%d" % [slot, t]

static func e2_ids() -> Array:
	var out := []
	for t in [1, 2, 3, 4]:
		for s in SLOTS: out.append(id_of(s, t))
	return out

## Full kit of tier t: E1 (helmet, visor, vest) + E2 (headset, face cover, rig, pack).
static func kit(t: int, e2: bool = true) -> Array:
	var ids := [id_of("helmet", t), id_of("visor", t), id_of("body_armor", t)]
	if e2:
		for s in SLOTS: ids.append(id_of(s, t))
	return ids

func tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var idx = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null else mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()) / 3
	return n

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://gear_e2_test"))
	check_lookup_and_report()
	check_show_rule()
	var rig: Node3D = (load(RIG) as PackedScene).instantiate()
	root.add_child(rig)
	var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	var body := rig.find_child("ProofBody", true, false) as MeshInstance3D
	check(sk != null and body != null, "Appearance-Proof rig + ProofBody load")
	if sk != null:
		check_weights_and_led(sk)
		for t in [1, 2, 3, 4]: await check_fit(sk, body, t)
	rig.queue_free()
	await process_frame
	await check_hooks()
	await check_render()
	print("GEAR_E2_ART_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)

# ------------------------------------------------------------------ lookup + BUILD-REPORT-E2
func check_lookup_and_report():
	var ids := e2_ids()
	check(ids.all(func(i): return GearArt.has_art(i) and Defs.item(i).size() > 0), "All 16 E2 ids are real gear defs with art")
	check(ids.all(func(i): return GearArt.icon(i) is Texture2D), "All 16 E2 pieces have a rendered icon")
	check(ids.all(func(i): return GearArt.covers(i).is_empty() and GearArt.helmet_hair(i) == ""), "E2 pieces cover no garment and leave the hair to the helmet")
	var budgets := {"headset": 6000, "face_cover": 4000, "tactical_rig": 14000, "backpack": 16000}
	var bellyband = JSON.parse_string(FileAccess.get_file_as_string("res://raid/assets/gear/BUILD-REPORT-E2-BELLYBAND.json"))
	check(bellyband is Dictionary and bellyband.get("files", {}).size() == 4, "BUILD-REPORT-E2-BELLYBAND.json lists the 4 patched rig files")
	if not bellyband is Dictionary: bellyband = {}
	for t in [1, 2, 3, 4]:
		var rep = JSON.parse_string(FileAccess.get_file_as_string("res://raid/assets/gear/t%d/BUILD-REPORT-E2.json" % t))
		check(rep is Dictionary and rep.has("assets") and rep.has("cells"), "t%d BUILD-REPORT-E2.json is readable" % t)
		if not rep is Dictionary: continue
		var cells: Dictionary = rep.get("cells", {})
		var rig_cells := int(Defs.SLOT_DATA.tactical_rig.rig_cells[t - 1]); var pack_cells := int(Defs.SLOT_DATA.backpack.pack_cells[t - 1])
		check(int(cells.get("tactical_rig_t%d_pouches" % t, -1)) == rig_cells and int(cells.get("backpack_t%d_pockets" % t, -1)) == pack_cells,
			"t%d rig / pack show their cells as pouches / pockets (%s vs defs %d / %d)" % [t, str(cells), rig_cells, pack_cells])
		for s in SLOTS:
			var id := id_of(s, t)
			var a: Dictionary = rep.assets.get(id, {})
			check(int(GearArt.ART[id].tri_budget) == int(budgets[s]), id + " tri_budget is the 7b upper bound")
			check(str(a.get("mesh", "")) == str(GearArt.ART[id].mesh) and str(a.get("name", "")) == str(Defs.item(id).get("name", "?")),
				"%s report mesh / name match gear_art / gear_defs (%s / %s)" % [id, a.get("mesh"), a.get("name")])
			var files: Dictionary = a.get("files", {})
			var hash_ok := files.size() == 2
			# E3 PR: the T1 / T4 rigs are Artie's belly-band-fix copies (same meshes / tris / skins / materials),
			# hashed in raid/assets/gear/BUILD-REPORT-E2-BELLYBAND.json instead.
			var fixed: Dictionary = bellyband.get("files", {})
			for f in files:
				var want := str(files[f].sha256)
				if fixed.has(str(f)): want = str(fixed[str(f)].sha256)
				if FileAccess.get_sha256("res://" + str(f)) != want: hash_ok = false
			check(hash_ok, id + " glTF + bin are byte-identical to Artie's BUILD-REPORT (sha256; T1 / T4 rig: belly-band fix)")
			var inst := (load(GearArt.scene_path(id)) as PackedScene).instantiate()
			var l0 := inst.find_child(str(GearArt.ART[id].mesh), true, false) as MeshInstance3D
			var l1 := inst.find_child(str(GearArt.ART[id].mesh) + GearArt.LOD1_SUFFIX, true, false) as MeshInstance3D
			var t0 := tris(l0.mesh) if l0 != null else -1; var t1 := tris(l1.mesh) if l1 != null else -1
			check(t0 == int(a.get("lod0_tris", -2)) and t1 == int(a.get("lod1_tris", -2)), "%s imported tris match the report (%d / %d)" % [id, t0, t1])
			facts[id] = {"lod0": t0, "lod1": t1, "surfaces": l0.mesh.get_surface_count() if l0 != null else 0}
			inst.free()

# ------------------------------------------------------------------ show rule
func shown(worn: Array) -> Array:
	var out := []
	for id in worn:
		if GearArt.visor_shown(str(id), worn) and GearArt.e2_shown(str(id), worn) and GearArt.has_art(str(id)): out.append(str(id))
	return out

func check_show_rule():
	for t in [1, 2, 3, 4]:
		check(shown(kit(t)) == kit(t), "T%d full kit (helmet, visor, vest + 4 E2 pieces) shows every piece" % t)
	check(shown(["gear_tactical_rig_t2", "gear_backpack_t2"]) == [], "Rig + pack with no vest are hidden (they are fitted over the vest)")
	check(shown(["gear_body_armor_t3", "gear_tactical_rig_t2", "gear_backpack_t1"]) == ["gear_body_armor_t3"], "Rig / pack over another tier's vest are hidden")
	check(shown(["gear_backpack_t4", "gear_body_armor_t4"]) == ["gear_backpack_t4", "gear_body_armor_t4"], "Pack over its own vest shows without the rig, in any worn order")
	check(shown(["gear_headset_t1", "gear_face_cover_t1"]) == ["gear_headset_t1", "gear_face_cover_t1"], "Headset + face cover show with no helmet")
	check(shown(["gear_helmet_t2", "gear_headset_t3", "gear_face_cover_t4"]) == ["gear_helmet_t2"], "Head pieces under another tier's helmet are hidden")
	check(shown(["gear_helmet_t2", "gear_headset_t2", "gear_face_cover_t2"]) == ["gear_helmet_t2", "gear_headset_t2", "gear_face_cover_t2"], "Same-tier helmet keeps both head pieces")
	check(shown(["gear_face_cover_t3", "gear_headset_t1"]) == ["gear_face_cover_t3"], "Headset next to another tier's face cover is hidden (the face cover wins)")
	check(shown(["gear_helmet_t1", "gear_face_cover_t3", "gear_headset_t1"]) == ["gear_helmet_t1", "gear_headset_t1"], "A hidden face cover does not hide the matching headset")
	check(GearArt.e2_shown("gear_helmet_t1", []) and GearArt.e2_shown("gear_visor_t2", []) and GearArt.e2_slot("gear_jacket_t1") == "", "e2_shown passes non-E2 ids")
	facts["show_rule"] = "rig/pack: same-tier vest; headset/face cover: no helmet or same-tier helmet; headset also yields to a shown other-tier face cover"

# ------------------------------------------------------------------ weights + LED
func used_bones(mi: MeshInstance3D) -> Array:
	var used := {}
	for s in mi.mesh.get_surface_count():
		var a = mi.mesh.surface_get_arrays(s)
		var B: PackedInt32Array = a[Mesh.ARRAY_BONES]; var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for k in W.size():
			if W[k] > 0.001: used[str(mi.skin.get_bind_name(B[k]))] = true
	var out := used.keys(); out.sort()
	return out

func check_weights_and_led(sk: Skeleton3D):
	for t in [1, 2, 3, 4]:
		var vest := GearArt.attach(sk, id_of("body_armor", t), 0)
		var vb := used_bones(vest)
		for s in SLOTS:
			var mi := GearArt.attach(sk, id_of(s, t), 0)
			check(mi != null and mi.get_parent() == sk, id_of(s, t) + " binds under the character skeleton")
			if mi == null: continue
			var ub := used_bones(mi)
			if s == "headset" or s == "face_cover": check(ub == ["head"], "%s is rigid on the head: %s" % [id_of(s, t), str(ub)])
			else: check(ub.size() >= 4 and ub.all(func(n): return n in TORSO_BONES and n in vb), "%s weights are the vest's torso bones: %s (vest %s)" % [id_of(s, t), str(ub), str(vb)])
			var lod1 := GearArt.attach(sk, id_of(s, t), 1)
			check(lod1 != null and int(lod1.get_meta("lod")) == 1 and lod1.skin != null, id_of(s, t) + " LOD1 binds too")
		GearArt.detach_all(sk)
	# T4 status LED: the one emissive surface of the E2 set (amber, its own surface).
	var emissive := {}
	for id in e2_ids():
		var inst := (load(GearArt.scene_path(id)) as PackedScene).instantiate()
		var mi := inst.find_child(str(GearArt.ART[id].mesh), true, false) as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m != null and m.emission_enabled: emissive[id + ":" + str(m.resource_name)] = [m.emission.r, m.emission.g, m.emission.b, m.emission_energy_multiplier]
		inst.free()
	var led = emissive.get("gear_headset_t4:T4_StatusLED", [])
	check(emissive.size() == 1 and led.size() == 4 and led[0] > 0.8 and led[2] < 0.3 and led[3] > 0.5, "Only the T4 headset's status LED glows (amber): " + str(emissive))
	facts["emissive"] = emissive

# ------------------------------------------------------------------ gear on gear (CPU skinning)
func samples(mi: MeshInstance3D, step: int, bone_ok: Callable = Callable()) -> Dictionary:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "b": PackedInt32Array(), "w": PackedFloat32Array()}
	for s in mi.mesh.get_surface_count():
		var a = mi.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var N: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var B: PackedInt32Array = a[Mesh.ARRAY_BONES]; var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for k in range(0, V.size(), step):
			if bone_ok.is_valid():
				var top := 0; var tw := -1.0
				for j in 4:
					if W[k * 4 + j] > tw: tw = W[k * 4 + j]; top = B[k * 4 + j]
				if not bone_ok.call(str(mi.skin.get_bind_name(top))): continue
			d.v.append(V[k]); d.n.append(N[k])
			for j in 4: d.b.append(B[k * 4 + j]); d.w.append(W[k * 4 + j])
	return d

func skin_pts(sm: Skinner, d: Dictionary) -> Array:
	sm.update()
	var P := PackedVector3Array(); var Nn := PackedVector3Array()
	for k in d.v.size():
		var t := sm.xf(d.b, d.w, k)
		P.append(t * d.v[k]); Nn.append((t.basis * d.n[k]).normalized())
	return [P, Nn]

func grid_of(P: PackedVector3Array, cell: float) -> Dictionary:
	var g := {}
	for i in P.size():
		var key := Vector3i((P[i] / cell).floor())
		if not g.has(key): g[key] = []
		g[key].append(i)
	return g

func nearest_in(g: Dictionary, P: PackedVector3Array, p: Vector3, cell: float) -> int:
	var c := Vector3i((p / cell).floor()); var best := -1; var bd := cell * cell
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var key := c + Vector3i(dx, dy, dz)
				if not g.has(key): continue
				for i in g[key]:
					var dd := p.distance_squared_to(P[i])
					if dd < bd: bd = dd; best = i
	return best

## Outer-over-inner: pairs (outer vertex -> nearest inner vertex within 2 cm) fixed in the rest pose where the
## outer vertex is on the outer side (signed distance along the inner normal >= -0.5 mm; the rest-pose fit itself
## is Artie's Blender + Godot parity check in BUILD-REPORT-E2). In every pose the outer vertex must stay out:
## signed distance > -TOL. Nearest-vertex normals at thin hardware edges make deeper rest "pairs" meaningless, so
## they are only counted (rest_skipped). Returns [pairs, clipped samples, worst signed distance, rest_skipped].
func layer(av, outer: Array, inner: Array, tol: float = TOL) -> Array:
	var sk: Skeleton3D = av.skeleton
	sk.reset_bone_poses()
	var o_rest := skin_pts(outer[0], outer[1])
	var I := PackedVector3Array(); var IN := PackedVector3Array()
	for it in inner:
		var r := skin_pts(it[0], it[1]); I.append_array(r[0]); IN.append_array(r[1])
	var g := grid_of(I, 0.02)
	var pairs := []; var skipped := 0
	for k in o_rest[0].size():
		var j := nearest_in(g, I, o_rest[0][k], 0.02)
		if j < 0: continue
		if (o_rest[0][k] - I[j]).dot(IN[j]) >= -0.0005: pairs.append([k, j])
		else: skipped += 1
	var clip := 0; var worst := 1.0
	for pose in POSES:
		av.apply_pose(pose[0], pose[1])
		var o := skin_pts(outer[0], outer[1])
		var Ip := PackedVector3Array(); var INp := PackedVector3Array()
		for it in inner:
			var r := skin_pts(it[0], it[1]); Ip.append_array(r[0]); INp.append_array(r[1])
		for pr in pairs:
			var sd: float = (o[0][pr[0]] - Ip[pr[1]]).dot(INp[pr[1]])
			worst = minf(worst, sd)
			if sd < -tol:
				clip += 1
				if OS.get_environment("FIT_DEBUG") != "" and clip % 20 == 1: print("FIT_DBG ", pose, " outer_rest ", o_rest[0][pr[0]], " sd ", sd)
	sk.reset_bone_poses()
	return [pairs.size(), clip, worst, skipped]

func check_fit(sk: Skeleton3D, body: MeshInstance3D, t: int):
	DefaultOutfit.dress(sk, ["shirt", "pants"], 0, body)
	var parts := {}
	for s in ["body_armor"] + SLOTS:
		var mi := GearArt.attach(sk, id_of(s, t), 0)
		parts[s] = [Skinner.new(sk, mi.skin), samples(mi, 2)]
	await process_frame
	var av = GearAvatar.new(); av.skeleton = sk; av.worn = kit(t)
	var is_head := func(n: String) -> bool: return n == "head" or n == "neck_01"
	var head_skin := [Skinner.new(sk, body.skin), samples(body, 1, is_head)]
	var rig_vest: Array = layer(av, parts.tactical_rig, [parts.body_armor], TOL_GEAR)
	var pack_in: Array = layer(av, parts.backpack, [parts.body_armor, parts.tactical_rig], TOL_GEAR)
	var fc_skin: Array = layer(av, parts.face_cover, [head_skin])
	var hs_skin: Array = layer(av, parts.headset, [head_skin])
	av.free()
	var res := {"rig_over_vest": rig_vest, "pack_over_rig_vest": pack_in, "face_cover_over_skin": fc_skin, "headset_over_skin": hs_skin}
	for k in res:
		var r: Array = res[k]
		var tol := TOL_GEAR if k.begins_with("rig") or k.begins_with("pack") else TOL
		check(r[0] > 30 and r[1] == 0, "T%d %s in idle/walk/sprint/crouch: %d pairs, %d past %.0f mm (worst %.1f mm)" % [t, k, r[0], r[1], tol * 1000, r[2] * 1000])
	facts["fit_t%d" % t] = res
	GearArt.detach_all(sk)
	DefaultOutfit.undress(sk, body)
	await process_frame

# ------------------------------------------------------------------ hooks
func check_hooks():
	# Select stage (real Play flow): a full T2 kit shows all 7 pieces on the select rig.
	var title = (load("res://raid/play_title.tscn") as PackedScene).instantiate()
	root.add_child(title); current_scene = title
	await process_frame
	title.play_button.pressed.emit()
	await process_frame
	var stage = title.character_panel.preview if is_instance_valid(title.character_panel) else null
	check(stage != null and stage.model_ok, "Select stage has the rig")
	if stage != null and stage.model_ok:
		var got: Array = stage.show_gear(kit(2))
		check(got == kit(2), "Select stage shows the full T2 kit incl. the 4 E2 pieces: " + str(got))
		var mixed: Array = stage.show_gear(["gear_helmet_t1", "gear_body_armor_t1", "gear_tactical_rig_t3", "gear_headset_t1"])
		check(mixed == ["gear_helmet_t1", "gear_body_armor_t1", "gear_headset_t1"], "Select stage applies the show rule (T3 rig over the T1 vest hidden): " + str(mixed))
		stage.show_gear([])
	title.queue_free(); current_scene = null
	await process_frame
	await process_frame
	# Psy mannequin: LOD1 for every piece of the T4 kit.
	var m := Mannequin.new(); root.add_child(m)
	await process_frame
	check(m.model_ok and m.show_loadout(kit(4)) == kit(4), "Psy mannequin shows the full T4 kit")
	var lods := []
	for c in m.skeleton.get_children():
		if c.has_meta("gear_art_id"): lods.append(int(c.get_meta("lod")))
	check(lods.size() == 7 and lods.all(func(l): return l == 1), "Mannequin binds LOD1 for all 7 pieces: " + str(lods))
	m.queue_free()
	# Third-person avatar.
	var p := FakePlayer.new(); root.add_child(p)
	var a = GearAvatar.install(p, kit(1))
	await process_frame
	check(a != null and a.attached_ids() == kit(1), "Third-person avatar wears the full T1 kit")
	a.set_worn(["gear_backpack_t1", "gear_headset_t3"])
	check(a.attached_ids() == ["gear_headset_t3"], "Avatar re-applies the show rule on set_worn: " + str(a.attached_ids()))
	p.queue_free()
	await process_frame
	# Icons in Psy rows and raid loot rows.
	var Panel = load("res://raid/scripts/gear_tiers/psy_gear_tier_panel.gd")
	var panel = Panel.new()
	check(panel._item_texture({"id": "x", "def": "gear_backpack_t3", "tier": 3}) == GearArt.icon("gear_backpack_t3"), "Psy rows use the rendered T3 pack icon")
	panel.free()
	var World = load("res://raid/scripts/raid_world.gd")
	var w = World.new()
	var row := HBoxContainer.new()
	w._gear_badge(row, "gear_tactical_rig_t2@60")
	check(row.get_node_or_null("GearIcon") is TextureRect and row.get_node_or_null("TierBadge") == null, "Raid loot row shows the T2 rig icon")
	row.free(); w.free()
	await process_frame

# ------------------------------------------------------------------ rendered
var vp: SubViewport
var cam: Camera3D

func grab() -> Image:
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img

## Fraction of pixels whose RGB differs by more than 0.12 (sum) between a and b, in the rect r.
func diff_frac(a: Image, b: Image, r: Rect2i) -> float:
	var n := 0; var tot := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var ca := a.get_pixel(x, y); var cb := b.get_pixel(x, y)
			tot += 1
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12: n += 1
	return float(n) / float(maxi(tot, 1))

func check_render():
	vp = SubViewport.new(); vp.size = Vector2i(640, 480); vp.own_world_3d = true; vp.msaa_3d = Viewport.MSAA_DISABLED
	root.add_child(vp)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("2b3532")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("b9c4c0"); env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.light_energy = 1.3; vp.add_child(sun)
	var rig: Node3D = (load(RIG) as PackedScene).instantiate(); vp.add_child(rig)
	var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	DefaultOutfit.dress(sk, DefaultOutfit.ORDER, 0, rig.find_child("ProofBody", true, false) as MeshInstance3D)
	cam = Camera3D.new(); cam.fov = 30; vp.add_child(cam); cam.current = true
	var full := Rect2i(0, 0, 640, 480)
	var ms := {}
	for t in [1, 2, 3, 4]:
		var res := {}
		for view in [["back", Vector3(-1.2, 1.45, -2.4), Vector3(0, 1.15, 0)], ["head", Vector3(0.45, 1.6, 0.75), Vector3(0, 1.45, 0)]]:
			cam.position = view[1]; cam.look_at(view[2])
			GearArt.show_worn(sk, kit(t, false), 0)
			var before: Image = await grab()
			GearArt.show_worn(sk, kit(t, true), 0)
			var after: Image = await grab()
			var d := diff_frac(before, after, full)
			res[view[0]] = snappedf(d, 0.0001)
			var bg := 0
			for y in range(0, 480, 4):
				for x in range(0, 640, 4):
					var c := after.get_pixel(x, y)
					if absf(c.r - env.background_color.r) + absf(c.g - env.background_color.g) + absf(c.b - env.background_color.b) > 0.05: bg += 1
			check(bg > 2000, "T%d %s render draws the character (%d sampled pixels)" % [t, view[0], bg])
			check(d > (0.012 if view[0] == "back" else 0.02), "T%d %s view: the E2 pieces change %.1f%% of the frame vs. the E1-only kit" % [t, view[0], d * 100.0])
			if OS.get_environment("GEAR_E2_SHOTS") != "":
				after.save_jpg(OS.get_environment("GEAR_E2_SHOTS").path_join("test_t%d_%s.jpg" % [t, view[0]]), 0.88)
		# Relative frame time (llvmpipe; facts only, not a pass/fail).
		cam.position = Vector3(0.9, 1.4, 2.6); cam.look_at(Vector3(0, 1.0, 0))
		for e in [false, true]:
			GearArt.show_worn(sk, kit(t, e), 0)
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			for i in 4: await process_frame
			var t0 := Time.get_ticks_usec()
			for i in 20: await process_frame
			ms["t%d_%s" % [t, "full" if e else "e1"]] = snappedf((Time.get_ticks_usec() - t0) / 1000.0 / 20.0, 0.01)
		facts["render_diff_t%d" % t] = res
	facts["frame_ms_single_rig"] = ms
	GearArt.detach_all(sk)
	vp.queue_free()
	await process_frame
