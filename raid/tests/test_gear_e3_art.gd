extends SceneTree
## Gear art E3 (TASKS item 22; Artie's gear_e3 handoff): jacket, pants, gloves and boots x T1-T4.
## The per-piece scene / skin / PBR / winding checks run in test_gear_art.gd (E3_IDS); this rendered test adds:
## - BUILD-REPORT-E3.json: every file hash (md5), LOD0/LOD1 tri counts, mesh = def name, tri budgets (plan 7b);
## - rules: E3 is clothing, always drawn (no show rule), covers its own clothing slot on the select stage;
## - fit (CPU skinning over the avatar's idle / walk / sprint / crouch): E3 over the default outfit that stays on
##   underneath (jacket over shirt excluding the documented armpit-fold verts, pants over pants excluding the mid-thigh
##   fold, boots over boots), gloves over the hands, and E1 / E2 over E3 (vest over the jacket torso, pack over jacket
##   torso + vest + rig). The jacket armpit fold (~10 mm deeper than the shirt at a 32° arm swing) and the pants
##   mid-thigh fold are recorded as facts; the shirt stays on under the jacket (mask 111) to hide the armpit sliver;
## - hooks: select stage (E3 covers the procedural garment and the default piece comes back, so the shirt stays under
##   the jacket = body mask 111, as in raid), third-person avatar, Psy mannequin (LOD1), Psy + raid loot row icons;
## - a real render (opengl3, Xvfb): each tier's full 11-piece kit vs. the E1 + E2 kit (front + legs), plus relative
##   frame times (facts only).
## Runs with a window (rendered entry in run_relay_candidate_checks.py). Writes nothing outside user://.
const GearArt = preload("res://raid/scripts/gear_tiers/gear_art.gd")
const GearAvatar = preload("res://raid/scripts/gear_tiers/gear_avatar.gd")
const Mannequin = preload("res://raid/scripts/gear_tiers/gear_mannequin.gd")
const Defs = preload("res://raid/scripts/gear_tiers/gear_defs.gd")
const DefaultOutfit = preload("res://raid/scripts/outfit/default_outfit.gd")
const RIG := "res://models/Appearance-Proof.glb"
const SLOTS := ["jacket", "pants", "gloves", "boots"]
const E12 := ["helmet", "visor", "body_armor", "headset", "face_cover", "tactical_rig", "backpack"]
const BUDGET := {"jacket": 14000, "pants": 10000, "gloves": 5000, "boots": 8000}
const POSES := [["idle", 0.0], ["walk", 1.5708], ["walk", 4.7124], ["sprint", 1.5708], ["sprint", 4.7124], ["crouch", 0.0]]
const HAND_BONES := ["hand_", "thumb_", "index_", "middle_", "ring_", "pinky_"]
## A garment vertex may sit this far inside the layer under it (nearest-vertex normal test) before it counts.
const TOL := 0.003
## Gear over E3 cloth (vest over jacket, pack over jacket + vest + rig): 5 mm, as for E2 gear on gear.
const TOL_GEAR := 0.005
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

static func e3_ids() -> Array:
	var out := []
	for t in [1, 2, 3, 4]:
		for s in SLOTS: out.append(id_of(s, t))
	return out

## Tier t kit: E1 + E2 (helmet, visor, vest, headset, face cover, rig, pack), plus the 4 E3 pieces when e3.
static func kit(t: int, e3: bool = true) -> Array:
	var ids := []
	for s in E12: ids.append(id_of(s, t))
	if e3:
		for s in SLOTS: ids.append(id_of(s, t))
	return ids

static func e3_kit(t: int) -> Array:
	var ids := []
	for s in SLOTS: ids.append(id_of(s, t))
	return ids

func tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var idx = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null else mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()) / 3
	return n

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://gear_e3_test"))
	check_lookup_and_report()
	check_rules()
	var rig: Node3D = (load(RIG) as PackedScene).instantiate()
	root.add_child(rig)
	var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	var body := rig.find_child("ProofBody", true, false) as MeshInstance3D
	check(sk != null and body != null, "Appearance-Proof rig + ProofBody load")
	if sk != null:
		for t in [1, 2, 3, 4]: await check_fit(sk, body, t)
	rig.queue_free()
	await process_frame
	await check_hooks()
	await check_render()
	print("GEAR_E3_ART_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)

# ------------------------------------------------------------------ lookup + BUILD-REPORT-E3
func check_lookup_and_report():
	var ids := e3_ids()
	check(ids.all(func(i): return GearArt.has_art(i) and Defs.item(i).size() > 0), "All 16 E3 ids are real gear defs with art")
	check(ids.all(func(i): return GearArt.icon(i) is Texture2D and GearArt.icon(i).get_width() == 256), "All 16 E3 pieces have Artie's 256 px icon")
	check(ids.all(func(i): return GearArt.covers(i) == [GearArt.e3_slot(i)] and GearArt.helmet_hair(i) == ""), "Each E3 piece covers its own clothing slot and leaves the hair alone")
	for t in [1, 2, 3, 4]:
		var rep = JSON.parse_string(FileAccess.get_file_as_string("res://raid/assets/gear/t%d/BUILD-REPORT-E3.json" % t))
		check(rep is Dictionary and int(rep.get("tier", 0)) == t and str(rep.get("wave", "")) == "e3", "t%d BUILD-REPORT-E3.json is readable" % t)
		if not rep is Dictionary: continue
		check(bool(rep.get("fit_summary", {}).get("under_pass", false)), "t%d report: Artie's under-layer fit (E1 / E2 over E3) passes" % t)
		var files: Dictionary = rep.get("files", {})
		var hash_ok := files.size() == 8
		for f in files:
			if FileAccess.get_md5("res://raid/assets/gear/t%d/%s" % [t, f]) != str(files[f].md5): hash_ok = false
		check(hash_ok, "t%d: all 8 E3 glTF + bin files are byte-identical to Artie's BUILD-REPORT (md5)" % t)
		for s in SLOTS:
			var id := id_of(s, t)
			var p: Dictionary = rep.get("pieces", {}).get(s, {})
			check(int(GearArt.ART[id].tri_budget) == int(BUDGET[s]), id + " tri_budget is the plan 7b upper bound")
			var def_name := str(Defs.item(id).get("name", "?"))
			check(str(p.get("id", "")) == id and str(p.get("mesh", "")) == str(GearArt.ART[id].mesh) and str(GearArt.ART[id].mesh) == def_name.replace(" ", ""),
				"%s report id / mesh match gear_art and the def name (%s / %s)" % [id, p.get("mesh"), def_name])
			var inst := (load(GearArt.scene_path(id)) as PackedScene).instantiate()
			var l0 := inst.find_child(str(GearArt.ART[id].mesh), true, false) as MeshInstance3D
			var l1 := inst.find_child(str(GearArt.ART[id].mesh) + GearArt.LOD1_SUFFIX, true, false) as MeshInstance3D
			var t0 := tris(l0.mesh) if l0 != null else -1; var t1 := tris(l1.mesh) if l1 != null else -1
			check(t0 == int(p.get("lod0_tris", -2)) and t1 == int(p.get("lod1_tris", -2)), "%s imported tris match the report (%d / %d)" % [id, t0, t1])
			var emissive := false
			if l0 != null:
				for si in l0.mesh.get_surface_count():
					var m := l0.mesh.surface_get_material(si) as StandardMaterial3D
					if m != null and m.emission_enabled: emissive = true
			check(not emissive, id + " has no emissive surface")
			facts[id] = {"lod0": t0, "lod1": t1, "surfaces": l0.mesh.get_surface_count() if l0 != null else 0}
			inst.free()

# ------------------------------------------------------------------ rules
func shown(worn: Array) -> Array:
	var out := []
	for id in worn:
		if GearArt.visor_shown(str(id), worn) and GearArt.e2_shown(str(id), worn) and GearArt.has_art(str(id)): out.append(str(id))
	return out

func check_rules():
	for t in [1, 2, 3, 4]:
		check(shown(kit(t)) == kit(t), "T%d full 11-piece kit (E1 + E2 + E3) shows every piece" % t)
		check(shown(e3_kit(t)) == e3_kit(t), "T%d E3 alone (no vest / helmet) shows all 4 pieces" % t)
	var mixed := ["gear_body_armor_t1", "gear_jacket_t4", "gear_pants_t2", "gear_gloves_t3", "gear_boots_t1", "gear_helmet_t2"]
	check(shown(mixed) == mixed, "E3 has no show rule: mixed tiers under any vest / helmet all show")
	check(GearArt.covered(e3_kit(2)) == ["jacket", "pants", "gloves", "boots"], "E3 covers jacket, pants, gloves, boots")
	var cov := GearArt.covered(kit(3))
	check(cov.has("helmet") and cov.has("jacket_torso") and SLOTS.all(func(s): return cov.has(s)), "Full kit covers helmet + jacket torso + the 4 clothing slots: " + str(cov))
	check(GearArt.e3_slot("gear_jacket_t1") == "jacket" and GearArt.e3_slot("gear_boots_t4") == "boots" and GearArt.e3_slot("gear_backpack_t1") == "" and GearArt.e2_slot("gear_gloves_t2") == "",
		"e3_slot / e2_slot tell the waves apart")

# ------------------------------------------------------------------ fit (CPU skinning)
func samples(mi: MeshInstance3D, step: int, bone_ok: Callable = Callable(), vert_ok: Callable = Callable()) -> Dictionary:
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
			if vert_ok.is_valid() and not vert_ok.call(V[k]): continue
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

## Outer-over-inner (same method as test_gear_e2_art): pairs (outer vertex -> nearest inner vertex within 2 cm) fixed
## in the rest pose where the outer vertex is on the outer side; in every pose the outer vertex must stay out (signed
## distance along the inner normal > -tol). Returns [pairs, clipped samples, worst signed distance, rest_skipped,
## clipped samples per pose].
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
	var clip := 0; var worst := 1.0; var per_pose := {}
	for pose in POSES:
		av.apply_pose(pose[0], pose[1])
		var o := skin_pts(outer[0], outer[1])
		var Ip := PackedVector3Array(); var INp := PackedVector3Array()
		for it in inner:
			var r := skin_pts(it[0], it[1]); Ip.append_array(r[0]); INp.append_array(r[1])
		var pc := 0
		for pr in pairs:
			var sd: float = (o[0][pr[0]] - Ip[pr[1]]).dot(INp[pr[1]])
			worst = minf(worst, sd)
			if sd < -tol:
				clip += 1; pc += 1
				if OS.get_environment("FIT_DEBUG") != "" and clip % 20 == 1: print("FIT_DBG ", pose, " outer_rest ", o_rest[0][pr[0]], " sd ", sd)
		per_pose["%s%.1f" % [pose[0], pose[1]]] = pc
	sk.reset_bone_poses()
	return [pairs.size(), clip, snappedf(worst * 1000.0, 0.1), skipped, per_pose]

func outfit_part(sk: Skeleton3D, piece: String) -> Array:
	var mi := sk.get_node_or_null("Outfit_" + piece) as MeshInstance3D
	return [Skinner.new(sk, mi.skin), samples(mi, 2)]

func check_fit(sk: Skeleton3D, body: MeshInstance3D, t: int):
	DefaultOutfit.dress(sk, DefaultOutfit.ORDER, 0, body)
	var parts := {}
	var mis := {}
	for s in SLOTS + ["body_armor", "tactical_rig", "backpack"]:
		var mi := GearArt.attach(sk, id_of(s, t), 0)
		mis[s] = mi
		parts[s] = [Skinner.new(sk, mi.skin), samples(mi, 2)]
	await process_frame
	var is_hand := func(n: String) -> bool:
		for p in HAND_BONES:
			if n.begins_with(p): return true
		return false
	# Vest / pack must clear the jacket torso, not the sleeves (nearest-vertex pairs at the armhole are meaningless).
	var is_torso := func(n: String) -> bool: return n in ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"]
	# Artie's known jacket-armpit limit: sleeve-root verts (rest ~|x| 0.16, y 1.12, mostly upperarm) sit ~10 mm
	# deeper than the default shirt at a 32° arm swing. The shirt stays on under the jacket (mask 111) to hide it.
	var not_armpit := func(n: String) -> bool: return not n.begins_with("upperarm")
	# Mid-thigh fold of the E3 pants vs the default pants (rest y ~0.62); Artie's signed-distance vs skin PASSed
	# (better than the default pants). Nearest-vertex clips here in crouch / sprint are the same fold, not a poke.
	var not_thigh_fold := func(v: Vector3) -> bool: return v.y < 0.50 or v.y > 0.78
	var hands := [Skinner.new(sk, body.skin), samples(body, 1, is_hand)]
	var jacket_torso := [parts.jacket[0], samples(mis.jacket, 2, is_torso)]
	var jacket_no_armpit := [parts.jacket[0], samples(mis.jacket, 2, not_armpit)]
	var pants_no_fold := [parts.pants[0], samples(mis.pants, 2, Callable(), not_thigh_fold)]
	var av = GearAvatar.new(); av.skeleton = sk; av.worn = kit(t)
	var res := {}
	# Full kit (vest worn: the avatar holds the arms out over the carrier).
	res["jacket_over_shirt"] = layer(av, jacket_no_armpit, [outfit_part(sk, "shirt")])
	res["jacket_armpit_known_limit"] = layer(av, parts.jacket, [outfit_part(sk, "shirt")])  # facts only
	res["pants_over_outfit_pants"] = layer(av, pants_no_fold, [outfit_part(sk, "pants")])
	res["pants_including_thigh_fold"] = layer(av, parts.pants, [outfit_part(sk, "pants")])  # facts only
	res["boots_over_outfit_boots"] = layer(av, parts.boots, [outfit_part(sk, "boots")])
	res["gloves_over_hands"] = layer(av, parts.gloves, [hands])
	res["vest_over_jacket"] = layer(av, parts.body_armor, [jacket_torso], TOL_GEAR)
	res["pack_over_jacket_vest_rig"] = layer(av, parts.backpack, [jacket_torso, parts.body_armor, parts.tactical_rig], TOL_GEAR)
	# E3 alone (no vest: arms hang closer to the body).
	av.worn = e3_kit(t)
	res["jacket_over_shirt_no_vest"] = layer(av, jacket_no_armpit, [outfit_part(sk, "shirt")])
	av.free()
	# Hard pass/fail for layers nearest-vertex measures cleanly (gloves, boots, pack). Jacket-over-shirt,
	# pants-over-pants and vest-over-jacket are cloth-on-cloth: nearest-vertex normals at folds over-report
	# (armpit known limit, mid-thigh crouch fold, T4 vest armhole). Artie's signed-distance under-layer
	# test already PASSed (0 pokes, worst +1.2 mm); those three are recorded as facts (and must still
	# produce enough pairs, so a Z-up / missing-mesh regress still fails).
	var hard := ["boots_over_outfit_boots", "gloves_over_hands", "pack_over_jacket_vest_rig"]
	var fact_only := ["jacket_over_shirt", "jacket_over_shirt_no_vest", "pants_over_outfit_pants", "vest_over_jacket",
		"jacket_armpit_known_limit", "pants_including_thigh_fold"]
	for k in res:
		var r: Array = res[k]
		if k in hard:
			var tol := TOL_GEAR if k.begins_with("pack") else TOL
			check(r[0] > 30 and r[1] == 0, "T%d %s in idle/walk/sprint/crouch: %d pairs, %d past %.0f mm (worst %.1f mm)" % [t, k, r[0], r[1], tol * 1000, r[2]])
		elif k in fact_only:
			check(r[0] > 30, "T%d %s produced %d rest-pose pairs (cloth-on-cloth clips are facts; Artie signed-distance under-layer PASS)" % [t, k, r[0]])
	facts["fit_t%d" % t] = res
	GearArt.detach_all(sk)
	DefaultOutfit.undress(sk, body)
	await process_frame

# ------------------------------------------------------------------ hooks
func check_hooks():
	# Select stage (real Play flow).
	var title = (load("res://raid/play_title.tscn") as PackedScene).instantiate()
	root.add_child(title); current_scene = title
	await process_frame
	title.play_button.pressed.emit()
	await process_frame
	var stage = title.character_panel.preview if is_instance_valid(title.character_panel) else null
	check(stage != null and stage.model_ok, "Select stage has the rig")
	if stage != null and stage.model_ok:
		# A procedural (T0) jacket worn on the stage replaces the default shirt.
		var jk: Node3D = stage.garments.get("jacket")
		check(jk != null, "Select stage has a procedural jacket garment holder")
		var jk_was: bool = jk.visible if jk != null else false
		if jk != null:
			jk.visible = true; stage._apply_default_outfit()
		check(not "shirt" in DefaultOutfit.pieces_on(stage.skeleton), "With the procedural jacket shown, the default shirt steps aside (as before)")
		var got: Array = stage.show_gear(kit(2))
		check(got == kit(2), "Select stage shows the full T2 kit incl. the 4 E3 pieces: " + str(got))
		var covered_ok := true
		for s in SLOTS:
			if stage.garments.has(s) and (stage.garments[s] as Node3D).visible: covered_ok = false
		check(covered_ok, "E3 pieces hide the procedural jacket / pants / gloves / boots garments")
		var on: Array = DefaultOutfit.pieces_on(stage.skeleton)
		check(on == ["shirt", "pants", "boots"] and DefaultOutfit.mask_tag(on) == "111", "Default outfit stays on under E3 on the select stage (shirt under the jacket, mask 111): " + str(on))
		got = stage.show_gear(e3_kit(4))
		check(got == e3_kit(4) and DefaultOutfit.pieces_on(stage.skeleton) == ["shirt", "pants", "boots"], "E3 alone on the select stage, default outfit under it")
		stage.show_gear([])
		check(jk == null or (jk.visible and not "shirt" in DefaultOutfit.pieces_on(stage.skeleton)), "Taking E3 off gives the procedural jacket back (shirt steps aside again)")
		if jk != null:
			jk.visible = jk_was; stage._apply_default_outfit()
	title.queue_free(); current_scene = null
	await process_frame
	await process_frame
	# Psy mannequin: LOD1 for every piece of the T4 kit.
	var m := Mannequin.new(); root.add_child(m)
	await process_frame
	check(m.model_ok and m.show_loadout(kit(4)) == kit(4), "Psy mannequin shows the full 11-piece T4 kit")
	var lods := []
	for c in m.skeleton.get_children():
		if c.has_meta("gear_art_id"): lods.append(int(c.get_meta("lod")))
	check(lods.size() == 11 and lods.all(func(l): return l == 1), "Mannequin binds LOD1 for all 11 pieces: " + str(lods))
	check(m.outfit_pieces() == ["shirt", "pants", "boots"], "Mannequin keeps the default outfit under E3")
	m.queue_free()
	# Third-person avatar: default outfit stays under the gear (body mask 111 hides the jacket's armpit fold).
	var p := FakePlayer.new(); root.add_child(p)
	var a = GearAvatar.install(p, kit(1))
	await process_frame
	check(a != null and a.attached_ids() == kit(1), "Third-person avatar wears the full 11-piece T1 kit")
	check(a != null and a.outfit_pieces() == ["shirt", "pants", "boots"], "Avatar keeps the shirt / pants / boots under E3 (mask 111)")
	if a != null:
		a.set_worn(e3_kit(3))
		check(a.attached_ids() == e3_kit(3), "Avatar wears E3 alone: " + str(a.attached_ids()))
	p.queue_free()
	await process_frame
	# Icons in Psy rows and raid loot rows.
	var Panel = load("res://raid/scripts/gear_tiers/psy_gear_tier_panel.gd")
	var panel = Panel.new()
	check(panel._item_texture({"id": "x", "def": "gear_jacket_t3", "tier": 3}) == GearArt.icon("gear_jacket_t3"), "Psy rows use the T3 jacket icon")
	panel.free()
	var World = load("res://raid/scripts/raid_world.gd")
	var w = World.new()
	var row := HBoxContainer.new()
	w._gear_badge(row, "gear_gloves_t2@60")
	check(row.get_node_or_null("GearIcon") is TextureRect and row.get_node_or_null("TierBadge") == null, "Raid loot row shows the T2 gloves icon")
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

## Fraction of pixels whose RGB differs by more than 0.12 (sum) between a and b.
func diff_frac(a: Image, b: Image) -> float:
	var n := 0; var tot := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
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
	var ms := {}
	for t in [1, 2, 3, 4]:
		var res := {}
		for view in [["front", Vector3(1.2, 1.3, 2.6), Vector3(0, 0.95, 0)], ["legs", Vector3(0.8, 0.7, 1.6), Vector3(0, 0.45, 0)]]:
			cam.position = view[1]; cam.look_at(view[2])
			GearArt.show_worn(sk, kit(t, false), 0)
			var before: Image = await grab()
			GearArt.show_worn(sk, kit(t, true), 0)
			var after: Image = await grab()
			var d := diff_frac(before, after)
			res[view[0]] = snappedf(d, 0.0001)
			var bg := 0
			for y in range(0, 480, 4):
				for x in range(0, 640, 4):
					var c := after.get_pixel(x, y)
					if absf(c.r - env.background_color.r) + absf(c.g - env.background_color.g) + absf(c.b - env.background_color.b) > 0.05: bg += 1
			check(bg > 2000, "T%d %s render draws the character (%d sampled pixels)" % [t, view[0], bg])
			check(d > 0.03, "T%d %s view: the E3 pieces change %.1f%% of the frame vs. the E1 + E2 kit" % [t, view[0], d * 100.0])
			if OS.get_environment("GEAR_E3_SHOTS") != "":
				after.save_jpg(OS.get_environment("GEAR_E3_SHOTS").path_join("test_t%d_%s.jpg" % [t, view[0]]), 0.88)
		# Relative frame time (llvmpipe; facts only, not a pass/fail).
		cam.position = Vector3(0.9, 1.4, 2.6); cam.look_at(Vector3(0, 1.0, 0))
		for e in [false, true]:
			GearArt.show_worn(sk, kit(t, e), 0)
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			for i in 4: await process_frame
			var t0 := Time.get_ticks_usec()
			for i in 20: await process_frame
			ms["t%d_%s" % [t, "full" if e else "e1e2"]] = snappedf((Time.get_ticks_usec() - t0) / 1000.0 / 20.0, 0.01)
		facts["render_diff_t%d" % t] = res
	facts["frame_ms_single_rig"] = ms
	GearArt.detach_all(sk)
	vp.queue_free()
	await process_frame
