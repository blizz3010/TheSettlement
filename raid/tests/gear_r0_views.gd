extends SceneTree
## Gear R0 review shots (manual, not in the suite): the full 11-piece kit of T1..T4 on four rigs, drawn the pre-R0 way
## (GEAR_MODE=raw: one node per piece, every piece casts a shadow) or the R0 way (GEAR_MODE=fast: per-piece colour + one LOD1 shadow proxy, as the raid avatar wears it). Same camera, sun and rest pose, so the two sets can be diffed pixel by pixel.
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/gear_r0_views.gd   (needs GEAR_OUT dir)
## Writes <GEAR_OUT>/<mode>_<view>.png. Prints GEAR_R0_VIEWS {mode, draw_calls per view}.
const GearArt = preload("res://raid/scripts/gear_tiers/gear_art.gd")
const DefaultOutfit = preload("res://raid/scripts/outfit/default_outfit.gd")
const SLOTS := ["helmet", "visor", "body_armor", "headset", "face_cover", "tactical_rig", "backpack", "jacket", "pants", "gloves", "boots"]

func _initialize():
	call_deferred("run")

func kit(t: int) -> Array:
	return SLOTS.map(func(s): return "gear_%s_t%d" % [s, t])

func run():
	var mode := OS.get_environment("GEAR_MODE") if OS.get_environment("GEAR_MODE") != "" else "merged"
	var out := OS.get_environment("GEAR_OUT")
	root.size = Vector2i(1280, 720); DisplayServer.window_set_size(Vector2i(1280, 720))
	var w := Node3D.new(); root.add_child(w)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("2b3532")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("b9c4c0"); env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, -35, 0); sun.light_energy = 1.4; sun.shadow_enabled = true; w.add_child(sun)
	var floor := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(30, 30); floor.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("8a8f86"); floor.material_override = fm; w.add_child(floor)
	var rigs := []
	for i in 4:
		var rig: Node3D = (load("res://models/Appearance-Proof.glb") as PackedScene).instantiate()
		w.add_child(rig); rig.position.x = (i - 1.5) * 1.0
		var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		DefaultOutfit.dress(sk, DefaultOutfit.ORDER, 0, rig.find_child("ProofBody", true, false) as MeshInstance3D)
		if mode == "fast": GearArt.show_worn_fast(sk, kit(i + 1), 0)
		else: GearArt.show_worn(sk, kit(i + 1), 0, false)
		rigs.append(rig)
	var cam := Camera3D.new(); cam.fov = 40; w.add_child(cam); cam.current = true
	var views := {
		"front": [Vector3(0.3, 1.25, 5.6), Vector3(0, 0.95, 0)],
		"back": [Vector3(-0.3, 1.25, -5.6), Vector3(0, 0.95, 0)],
		"shadow": [Vector3(0.0, 7.5, 3.2), Vector3(0.6, 0.0, -0.6)],
		"close_t1_back": [Vector3(-1.3, 1.2, -2.3), Vector3(-1.5, 0.95, 0)],
		"close_t4_front": [Vector3(2.0, 1.2, 2.4), Vector3(1.5, 0.95, 0)],
	}
	var calls := {}
	for v in views:
		cam.position = views[v][0]; cam.look_at(views[v][1])
		for i in 6: await process_frame
		var img := root.get_texture().get_image()
		calls[v] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		if out != "": img.save_png(out.path_join("%s_%s.png" % [mode, v]))
	print("GEAR_R0_VIEWS ", JSON.stringify({"mode": mode, "draw_calls": calls}))
	quit(0)
