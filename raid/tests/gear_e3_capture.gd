extends SceneTree
## Manual rendered capture for gear art E3 (TASKS item 22; not in the suite): studio shots of each tier on the
## Appearance-Proof rig in the default outfit. Kits: "e3" = jacket, pants, gloves, boots only; "full" = the 11-piece
## kit (E1 helmet + visor + vest, E2 headset + face cover + rig + pack, E3). On main (E3 ids have no art) the same
## ids draw the default outfit / E1 + E2 only, so running this on main gives the "before" set with the same cameras.
## Env GEAR_OUT=<abs dir>, GEAR_TIERS=1,2,3,4. Needs a display (Xvfb ok):
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/gear_e3_capture.gd
const GearArt = preload("res://raid/scripts/gear_tiers/gear_art.gd")
const GearAvatar = preload("res://raid/scripts/gear_tiers/gear_avatar.gd")
const DefaultOutfit = preload("res://raid/scripts/outfit/default_outfit.gd")
var out := ""
var cam: Camera3D

func _initialize():
	call_deferred("run")

func shot(name: String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8); img.save_jpg(out.path_join(name + ".jpg"), 0.88)
	print("GEAR_SHOT ", name)

func view(name: String, pos: Vector3, look: Vector3, fov: float):
	cam.fov = fov; cam.position = pos; cam.look_at(look)
	await shot(name)

func run():
	out = OS.get_environment("GEAR_OUT"); DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1200, 900); DisplayServer.window_set_size(Vector2i(1200, 900))
	var w := Node3D.new(); root.add_child(w)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("2b3532")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("b9c4c0"); env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, -35, 0); sun.light_energy = 1.35; sun.shadow_enabled = true; w.add_child(sun)
	var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-20, 150, 0); fill.light_energy = 0.45; w.add_child(fill)
	var floor := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(8, 8); floor.mesh = pm; w.add_child(floor)
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("3a4440"); fm.roughness = 0.95; floor.material_override = fm
	var rig: Node3D = (load("res://models/Appearance-Proof.glb") as PackedScene).instantiate(); w.add_child(rig)
	rig.rotation.y = PI   # face +Z toward the front cameras
	var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	DefaultOutfit.dress(sk, DefaultOutfit.ORDER, 0, rig.find_child("ProofBody", true, false) as MeshInstance3D)
	cam = Camera3D.new(); w.add_child(cam); cam.current = true
	var tiers: Array = Array(OS.get_environment("GEAR_TIERS").split(",")) if OS.get_environment("GEAR_TIERS") != "" else ["1", "2", "3", "4"]
	for ts in tiers:
		var t := int(ts)
		var e3 := []
		for slot in ["jacket", "pants", "gloves", "boots"]: e3.append("gear_%s_t%d" % [slot, t])
		var full := []
		for slot in ["helmet", "visor", "body_armor", "headset", "face_cover", "tactical_rig", "backpack"]: full.append("gear_%s_t%d" % [slot, t])
		full += e3
		var p := "t%d_" % t
		var av = GearAvatar.new(); av.skeleton = sk
		# E3 alone over the default outfit (arms hang as without a vest).
		av.worn = e3; sk.reset_bone_poses(); av.apply_pose("idle", 0.0)
		print("GEAR_E3_SHOWN e3 t", t, " ", GearArt.show_worn(sk, e3, 0))
		await view(p + "e3_front34", Vector3(1.25, 1.2, -2.55), Vector3(0, 0.9, 0), 36)
		await view(p + "e3_back34", Vector3(-1.3, 1.2, 2.5), Vector3(0, 0.9, 0), 36)
		await view(p + "e3_armpit", Vector3(0.75, 1.3, -0.35), Vector3(0.12, 1.15, 0), 30)
		await view(p + "e3_hands", Vector3(0.55, 0.95, -0.75), Vector3(0.2, 0.78, 0), 32)
		await view(p + "e3_boots", Vector3(0.7, 0.45, -1.1), Vector3(0, 0.2, 0), 32)
		# Full 11-piece kit (vest worn: arms out over the carrier).
		av.worn = full; sk.reset_bone_poses(); av.apply_pose("idle", 0.0)
		print("GEAR_E3_SHOWN full t", t, " ", GearArt.show_worn(sk, full, 0))
		await view(p + "full_front34", Vector3(1.25, 1.3, -2.55), Vector3(0, 0.95, 0), 36)
		await view(p + "full_back34", Vector3(-1.3, 1.35, 2.5), Vector3(0, 1.0, 0), 36)
		await view(p + "full_torso_side", Vector3(0.95, 1.3, -0.25), Vector3(0, 1.15, 0), 32)
		av.apply_pose("walk", 1.5708)
		await view(p + "walk_side", Vector3(2.4, 1.15, -0.6), Vector3(0, 0.9, 0), 36)
		av.apply_pose("sprint", 1.5708)
		await view(p + "sprint_back34", Vector3(-1.3, 1.3, 2.3), Vector3(0, 1.0, 0), 36)
		av.apply_pose("crouch", 0.0)
		await view(p + "crouch_side", Vector3(2.1, 1.1, -1.0), Vector3(0, 0.75, 0), 36)
		await view(p + "crouch_front34", Vector3(1.0, 1.0, -1.9), Vector3(0, 0.7, 0), 36)
		av.free()
		sk.reset_bone_poses()
	GearArt.detach_all(sk)
	quit(0)
