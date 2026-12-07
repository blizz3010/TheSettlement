extends SceneTree
## Road kit review shots + frame-time bench (manual, not in the suite). Needs a display (Xvfb ok):
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/road_kit_capture.gd
## Env ROADKIT_MODE = tiles | views | bench (default tiles), ROADKIT_OUT = absolute output dir (PNG; compose JPEG sheets
## with tools/make_sheets.py). Bench: ROADKIT_FRAMES (default 40), ROADKIT_ROUNDS (default 3). Prints
## ROADKIT_BENCH {...}. Scale props are plain primitives: a 1.75 m capsule and a 1.9 x 1.5 x 4.6 m sedan box.
const Show = preload("res://raid/tests/road_kit_showcase.gd")
var world: Node3D
var cam: Camera3D
var ground: MeshInstance3D
var out_dir := ""

func _initialize():
	call_deferred("run")

func env_i(k: String, d: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else d

func setup(w: int, h: int, dusk := false, studio := false) -> void:
	root.size = Vector2i(w, h); DisplayServer.window_set_size(Vector2i(w, h))
	world = Node3D.new(); root.add_child(world)
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	if dusk:
		sky.sky_top_color = Color("1d2a44"); sky.sky_horizon_color = Color("c98a6a"); sky.ground_horizon_color = Color("5a4a46"); sky.ground_bottom_color = Color("1a1d22")
	else:
		sky.sky_top_color = Color("5d8fc4"); sky.sky_horizon_color = Color("b9d2e6"); sky.ground_horizon_color = Color("a8b0ae"); sky.ground_bottom_color = Color("6f7774")
	var sm := Sky.new(); sm.sky_material = sky
	env.background_mode = Environment.BG_SKY; env.sky = sm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = 0.4 if not dusk else 0.3
	if studio:
		env.background_mode = Environment.BG_COLOR; env.background_color = Color("39434a")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("aab4ba"); env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0) if not dusk else Vector3(-9, -60, 0)
	sun.light_energy = 1.0 if not dusk else 0.55; sun.shadow_enabled = true
	if dusk: sun.light_color = Color("ffb78a")
	world.add_child(sun)
	ground = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(1200, 1200); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("4a5247"); gm.roughness = 1.0; ground.material_override = gm
	ground.position.y = -0.12; world.add_child(ground)
	cam = Camera3D.new(); cam.near = 0.05; cam.far = 900; world.add_child(cam); cam.current = true

## The street's own ground (the bridge is 500 m east and has its banks / river instead).
func street_ground() -> void:
	(ground.mesh as PlaneMesh).size = Vector2(400, 600); ground.position = Vector3(0, -0.12, 150)

func person(at: Vector3) -> void:
	var m := MeshInstance3D.new(); var c := CapsuleMesh.new(); c.radius = 0.25; c.height = 1.75; m.mesh = c
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color("c9c0a8"); m.material_override = mat
	m.position = at + Vector3(0, 0.875, 0); world.add_child(m)

func sedan(at: Vector3, yaw: float, col: Color) -> void:
	var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(1.9, 1.5, 4.6); m.mesh = b
	var mat := StandardMaterial3D.new(); mat.albedo_color = col; mat.roughness = 0.5; m.material_override = mat
	m.position = at + Vector3(0, 0.75, 0); m.rotation.y = yaw; world.add_child(m)

func shoot(name: String) -> void:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("ROADKIT shot ", name)

func look(eye: Vector3, at: Vector3, fov := 60.0) -> void:
	cam.fov = fov; cam.position = eye; cam.look_at(at, Vector3.UP)

func piece_bounds(p: Node3D) -> AABB:
	var box := AABB(); var first := true
	for mi in p.find_children("*_LOD0", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var a := Show.rel_xf(p, m) * m.get_aabb()
		box = a if first else box.merge(a); first = false
	return box

func run() -> void:
	out_dir = OS.get_environment("ROADKIT_OUT")
	if out_dir == "": out_dir = "/tmp/roadkit_caps"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var mode := OS.get_environment("ROADKIT_MODE") if OS.get_environment("ROADKIT_MODE") != "" else "tiles"
	match mode:
		"tiles": await tiles()
		"views": await views()
		"bench": await bench()
	quit(0)

## One tile per piece (LOD0, oblique, scale capsule), PNG per piece: <kit>__<id>.png
func tiles() -> void:
	setup(640, 400, false, true)
	var holder := Node3D.new(); world.add_child(holder)
	for kit in Show.KITS:
		for id in Show.piece_ids(kit):
			var p := Show.add(holder, kit, id, 0)
			p.position = Vector3.ZERO
			var b := piece_bounds(p)
			var c := b.get_center()
			ground.position.y = b.position.y - 0.02
			var person_pos := Vector3(c.x * 0.0, 0.0, 0.0)
			var props := []
			if kit == "bridge_b2" and (id.contains("deck") or id.contains("truss")):
				person_pos = Vector3(1.75, 0.15, 2.0)
			elif kit != "bridge_b2" and id.contains("_8m"):
				person_pos = Vector3(0.0, 0.0, 2.0) if not id.contains("kerb") and not id.contains("sidewalk") else Vector3(1.0, 0.15, 2.0)
			else:
				person_pos = Vector3(0.0, 0.0, 0.0)
			if not (id.contains("pier") or id.contains("abutment")): person(person_pos)
			var r := b.size.length() * 0.5
			var dir := Vector3(0.62, 0.52, -0.80).normalized()
			if id.contains("kerb") or id.contains("sidewalk"): dir = Vector3(-0.8, 0.5, -0.6).normalized()
			if id.contains("alley"): dir = Vector3(0.5, 0.6, -0.9).normalized()
			var fov := 40.0
			var dist := r / sin(deg_to_rad(fov * 0.5)) * 0.78
			look(c + dir * dist, c, fov)
			await shoot("%s__%s" % [kit, id])
			p.queue_free()
			for n in world.find_children("*", "MeshInstance3D", false, false):
				if n.mesh is CapsuleMesh: n.queue_free()
			await process_frame

func views() -> void:
	setup(960, 600); street_ground()
	var holder := Node3D.new(); world.add_child(holder)
	var st := Show.build_street(holder, 0)
	var br_holder := Node3D.new(); br_holder.position = Vector3(500, 0, 0); world.add_child(br_holder)
	var br := Show.build_bridge(br_holder, 0, true)
	bank_ground(br, Vector3(500, 0, 0))
	# street: sedans + people for scale
	person(Vector3(4.5, 0.15, 27.0)); person(Vector3(-4.5, 0.15, 33.0))
	sedan(Vector3(2.75, 0, 17.0), 0.0, Color("8a3a36")); sedan(Vector3(-2.75, 0, 45.0), PI, Color("33527a")); sedan(Vector3(6.25, 0, 60.0), 0.0, Color("c9c0a8"))
	look(Vector3(0, 90, -45), Vector3(0, 0, 38), 50); await shoot("street_aerial")
	look(Vector3(0, 1.62, 4), Vector3(0, 1.0, 40), 70); await shoot("street_eye_north")
	look(Vector3(5.0, 1.62, 26.0), Vector3(-2.0, 0.5, 40), 65); await shoot("street_eye_crossing")
	look(Vector3(-14, 1.62, -10), Vector3(0, 0.2, 0), 70); await shoot("street_junction_eye")
	look(Vector3(0, 14, -8), Vector3(0, 0, 14), 55); await shoot("street_junction_high")
	# street LOD0 vs LOD1 side by side: same camera, LOD1 forced on every piece
	for n in holder.get_children(): if n is Node3D and not (n is MeshInstance3D): Show.set_lod(n, 1)
	look(Vector3(0, 40, -30), Vector3(0, 0, 25), 60); await shoot("street_lod1_aerial")
	for n in holder.get_children(): if n is Node3D and not (n is MeshInstance3D): Show.set_lod(n, 0)
	look(Vector3(0, 40, -30), Vector3(0, 0, 25), 60); await shoot("street_lod0_aerial")
	# bridge (offset 500 m in x)
	var o := Vector3(500, 0, 0)
	var z0: float = (br.decks[0] as Node3D).position.z
	var zc := z0 + 24.0
	look(o + Vector3(70, 30, zc - 40), o + Vector3(0, 2, zc), 50); await shoot("bridge_aerial")
	look(o + Vector3(45, 3.0, zc), o + Vector3(0, 3.0, zc), 55); await shoot("bridge_side")
	look(o + Vector3(0, 1.62, z0 - 30.0), o + Vector3(0, 2.2, z0 + 20.0), 70); await shoot("bridge_approach_eye")
	look(o + Vector3(-5.0, 1.62, z0 + 14.0), o + Vector3(-1.0, 1.5, z0 + 40.0), 70); await shoot("bridge_deck_eye")
	var pd: Node3D = br.decks[3]
	look(o + pd.position + Vector3(7.0, 3.4, -9.0), o + pd.position + Vector3(-2.0, 0.6, 5.0), 60); await shoot("bridge_police_block")
	look(o + Vector3(14, -6.0, z0 + 20.0), o + Vector3(0, -2.0, z0 + 30.0), 65); await shoot("bridge_under")
	look(o + Vector3(6, -6.5, z0 + 26.0), o + Vector3(0, -3.5, z0 - 1.0), 62); await shoot("bridge_abutment")
	# dusk: lamps at every mk_light_* marker
	root.remove_child(world); world.queue_free()
	setup(960, 600, true); street_ground()
	var bh := Node3D.new(); bh.position = Vector3(500, 0, 0); world.add_child(bh)
	var br2 := Show.build_bridge(bh, 0, true)
	bank_ground(br2, Vector3(500, 0, 0))
	for n in br2.nodes:
		for mk in (n as Node3D).find_children("mk_light_*", "Node3D", true, false):
			var l := OmniLight3D.new(); l.omni_range = 12.0; l.light_energy = 2.6; l.light_color = Color("ffd9a8"); l.shadow_enabled = false
			world.add_child(l); l.global_position = (mk as Node3D).global_position
	await process_frame
	look(o + Vector3(60, 18, z0 - 30.0), o + Vector3(0, 2, zc), 55); await shoot("bridge_dusk_aerial")
	look(o + Vector3(0, 1.62, z0 - 20.0), o + Vector3(0, 2.4, z0 + 30.0), 70); await shoot("bridge_dusk_eye")

## Banks (land to y = -0.12 beyond each abutment's bank face) and a river plane at the abutment waterline (y = -9.5).
func bank_ground(br: Dictionary, o: Vector3) -> void:
	var z0: float = (br.decks[0] as Node3D).position.z
	var z1: float = (br.decks[br.decks.size() - 1] as Node3D).position.z + 8.0
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color("4a5247"); mat.roughness = 1.0
	for span in [[z0 - 400.0, z0 - 1.0], [z1 + 1.0, z1 + 400.0]]:
		var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(400, 12, span[1] - span[0]); m.mesh = b; m.material_override = mat
		m.position = o + Vector3(0, -0.12 - 6.0, (span[0] + span[1]) * 0.5); world.add_child(m)
	var river := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, z1 - z0 + 2.0); river.mesh = pm
	var rm := StandardMaterial3D.new(); rm.albedo_color = Color("2f4a52"); rm.roughness = 0.2; river.material_override = rm
	river.position = o + Vector3(0, -9.5, (z0 + z1) * 0.5); world.add_child(river)

func median(a: Array) -> float:
	var s := a.duplicate(); s.sort(); return s[s.size() / 2]

## Frame time on llvmpipe, relative only. Scenes: street / bridge x {LOD0 all, LOD ranges (0-40 / 40-90 / 90+), LOD1 all},
## plus an empty ground baseline. Shadows on, 1280x720. Alternating rounds so drift hits every config alike.
func bench() -> void:
	setup(1280, 720)
	var street_h := Node3D.new(); world.add_child(street_h)
	var st := Show.build_street(street_h, 0)
	var bridge_h := Node3D.new(); bridge_h.position = Vector3(500, 0, 0); world.add_child(bridge_h)
	var br := Show.build_bridge(bridge_h, 0, true)
	for i in 3: sedan(Vector3(2.75, 0, 17.0 + i * 25.0), 0.0, Color("8a3a36"))
	street_ground(); bank_ground(br, Vector3(500, 0, 0))
	var z0: float = (br.decks[0] as Node3D).position.z
	var views := {
		"street": [Vector3(0, 1.62, 4), Vector3(0, 1.0, 60), 70.0],
		"bridge": [Vector3(500, 1.62, z0 - 30.0), Vector3(500, 2.2, z0 + 40.0), 70.0],
		"empty": [Vector3(0, 1.62, 4), Vector3(0, 1.0, 60), 70.0],
	}
	var configs := [["empty", "empty", "lod0"], ["street", "street", "lod0"], ["street", "street", "ranges"], ["street", "street", "lod1"],
		["bridge", "bridge", "lod0"], ["bridge", "bridge", "ranges"], ["bridge", "bridge", "lod1"]]
	var res := {}
	for c in configs: res["%s_%s" % [c[0], c[2]]] = {"ms": [], "draw_calls": 0, "primitives": 0}
	var frames := env_i("ROADKIT_FRAMES", 40)
	for round in env_i("ROADKIT_ROUNDS", 3):
		for c in configs:
			var key := "%s_%s" % [c[0], c[2]]
			street_h.visible = c[1] == "street"; bridge_h.visible = c[1] == "bridge"
			for h in [street_h, bridge_h]:
				for n in h.get_children():
					if not (n is Node3D) or n is MeshInstance3D: continue
					for m in n.find_children("*_LOD?", "MeshInstance3D", true, false):
						(m as MeshInstance3D).visibility_range_begin = 0.0; (m as MeshInstance3D).visibility_range_end = 0.0
					match c[2]:
						"lod0": Show.set_lod(n, 0)
						"lod1": Show.set_lod(n, 1)
						"ranges": Show.set_lod_ranges(n, 40.0, 90.0)
			var v: Array = views[c[0]]
			look(v[0], v[1], v[2])
			for i in 6: await process_frame
			var t := Time.get_ticks_usec()
			for i in frames: await process_frame
			var ms := (Time.get_ticks_usec() - t) / 1000.0 / frames
			res[key].ms.append(ms)
			res[key].draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			res[key].primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	for k in res:
		var ms: Array = res[k].ms
		res[k]["ms_median"] = snappedf(median(ms), 0.01)
		res[k].ms = ms.map(func(x): return snappedf(x, 0.01))
	print("ROADKIT_BENCH ", JSON.stringify({"frames": frames, "res": "1280x720", "street_pieces": st.nodes.size(), "bridge_pieces": br.nodes.size(), "results": res}))
