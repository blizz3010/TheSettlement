extends SceneTree
## Anims P1 review shots + frame-time cost (not in the suite). Rendered:
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/player_anims_capture.gd -- --out=<abs dir>
## Shots: the real player + gear avatar (default outfit, T3 helmet + carrier) with the clips seeked to key poses, JPEG q88 640x640.
## Bench: CPU ms/frame of the player avatar with clips vs the procedural poser, hide/show in the same run, 25 frames x 3 rounds.
const GearAvatar = preload("res://raid/scripts/gear_tiers/gear_avatar.gd")
const POSES := [["Idle", 0.5], ["Walk", 0.15], ["Sprint", 0.15], ["Crouch", 1.0], ["CrouchWalk", 0.15], ["JumpStart", 0.3],
	["JumpLoop", 0.25], ["JumpLand", 0.15], ["InteractWaist", 0.5], ["Pickup", 0.67], ["HitReactFront", 0.25],
	["DeathBackward", 1.66], ["DeathForward", 1.58], ["p2:CrouchStrafeL", 0.2], ["p2:LootLoop", 1.4]]
var out := "/tmp/anims_caps"

func _init():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	run.call_deferred()

func run():
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, -35, 0); sun.light_energy = 1.4; sun.shadow_enabled = true
	root.add_child(sun)
	var floor := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(12, 12); floor.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.36, 0.34, 0.3); floor.material_override = fm
	root.add_child(floor)
	var p = load("res://scripts/player.gd").new()
	root.add_child(p)
	p.set_physics_process(false)   # after _ready (Godot re-enables it on ready): no input map / floor here, so the body must not fall
	p.global_position = Vector3.ZERO
	await process_frame
	p.camera.current = false
	p.avatar.visible = true
	var a = GearAvatar.install(p, ["gear_helmet_t3", "gear_body_armor_t3"])
	await process_frame
	# The player's own camera stays current otherwise (it sits in the avatar's head): take it out of the tree.
	p.camera.current = false
	p.remove_child(p.camera)
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 40
	await process_frame
	cam.make_current()
	root.size = Vector2i(640, 640)
	var ap: AnimationPlayer = a.rig.get_node("PlayerAnims")
	a.anim_tree.active = false
	a.set_process(false)
	a.position.y = -p.avatar.position.y
	var shots := []
	for pose in POSES:
		var nm: String = pose[0]
		var lib := "player2/" if nm.begins_with("p2:") else "player/"
		var clip := "Player_%s_Provisional" % nm.trim_prefix("p2:")
		ap.play(lib + clip); ap.seek(pose[1], true); ap.pause()
		var side := nm.begins_with("Death") or nm.begins_with("Jump") or nm == "Pickup"
		cam.global_position = Vector3(3.6, 1.3, -0.6) if side else Vector3(2.2, 1.4, -3.2)
		var look := Vector3(0, 0.8, 0)
		if nm == "DeathBackward": look = Vector3(0, 0.3, 1.0); cam.global_position = Vector3(4.2, 1.8, 1.0)
		if nm == "DeathForward": look = Vector3(0, 0.3, -1.0); cam.global_position = Vector3(4.2, 1.8, -1.0)
		cam.look_at(look)
		for i in 3: await process_frame
		var img := root.get_texture().get_image()
		var path := out + "/anim_%02d_%s.jpg" % [shots.size(), nm.trim_prefix("p2:").to_lower()]
		img.save_jpg(path, 0.88)
		shots.append(path)
	# Bench: clips vs procedural on the live avatar, same run.
	a.set_process(true); ap.stop()
	var vel := Vector3(0, 0, -4.2)
	var res := {"clips": [], "procedural": []}
	for r in 3:
		for mode in ["clips", "procedural"]:
			GearAvatar.clips_enabled = mode == "clips"
			if mode == "clips": a.anim_tree.active = true
			else: a.anim_tree.active = false
			var keep_tree = a.anim_tree
			if mode == "procedural": a.anim_tree = null
			p.velocity = vel
			for i in 5: await process_frame
			var t0 := Time.get_ticks_usec()
			for i in 25: await process_frame
			res[mode].append((Time.get_ticks_usec() - t0) / 25000.0)
			a.anim_tree = keep_tree
	print("PLAYER_ANIMS_CAPTURE ", JSON.stringify({"shots": shots, "bench_ms_per_frame": res}))
	quit(0)
