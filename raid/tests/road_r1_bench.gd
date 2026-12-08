extends SceneTree
## Road R1 bench + review shots (manual, not in the suite). The real Relay Ridge scene; "before" = the Roads node hidden,
## "after" = shown, same frame, same cameras, so only the road draws differ. R0 method: 1280x720, the scene's own sun and
## shadows, median of R1_FRAMES (40) frames x R1_ROUNDS (3) rounds, before/after alternating per round. llvmpipe here:
## relative numbers only. Needs a window (Xvfb ok):
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/road_r1_bench.gd
## Env R1_MODE=bench|views, R1_OUT=<dir> (views: <dir>/<view>__before.png / __after.png), R1_VIEWS=a,b (subset; bench:
## the views to time). Prints R1_BENCH {...}.
const VIEWS := {
	"overhead_map": [Vector3(-5, 330, 0), Vector3(-5, 0, 0.5), 50.0],
	"overhead_junction": [Vector3(-104, 80, 104), Vector3(-104, 0, 104.5), 50.0],
	"ground_spawn": [Vector3(-124, 1.7, 124), Vector3(-90, 0.5, 100), 60.0],
	"ground_corner": [Vector3(-117, 1.7, 60), Vector3(-112, 0.5, 104), 60.0],
	"ground_east": [Vector3(-30, 1.7, 110), Vector3(40, 0.5, 100), 60.0],
	"ground_south": [Vector3(-126, 1.7, -20), Vector3(-131, 0.5, -70), 60.0],
	# grading PR: the deepest fill (-127.7, -91.2), the steep east leg, and an edge-line close-up
	"overhead_cut": [Vector3(-128, 70, -88), Vector3(-128, 0, -87.5), 50.0],
	"ground_cut": [Vector3(-131, 1.7, -60), Vector3(-127, 0.5, -100), 60.0],
	"ground_side_cut": [Vector3(-150, 4.0, -85), Vector3(-127, 0.0, -92), 55.0],
	"ground_j_east": [Vector3(-84, 1.7, 103), Vector3(-50, 0.5, 106), 60.0],
	"closeup_edge": [Vector3(-118.2, 1.1, 54), Vector3(-116.9, 0.0, 59), 50.0],
	# dirt PR: the T, the Y, the turnaround, the D2 / D1 at eye height, the paved-to-dirt T and transition close up
	"overhead_t": [Vector3(-112, 46, 18), Vector3(-112, 0, 18.5), 50.0],
	"overhead_y": [Vector3(-4, 52, 18), Vector3(-4, 0, 18.5), 50.0],
	"overhead_turnaround": [Vector3(94, 56, -56), Vector3(94, 0, -55.5), 50.0],
	"ground_d2_west": [Vector3(-66, 1.7, 23.5), Vector3(-30, 0.5, 25), 60.0],
	"ground_y": [Vector3(-34, 1.7, 26), Vector3(-2, 0.5, 18), 60.0],
	"ground_d2_bunker": [Vector3(56, 1.7, -53), Vector3(100, 0.5, -56), 60.0],
	"ground_d1_bay": [Vector3(-114.6, 1.7, -110), Vector3(-104, 0.5, -78), 60.0],
	"ground_t": [Vector3(-96, 1.7, 15), Vector3(-120, 0.5, 18), 60.0],
	"closeup_t": [Vector3(-111.5, 2.4, 11.5), Vector3(-118, 0.0, 17), 55.0],
	"closeup_transition": [Vector3(-121.5, 2.2, -97.5), Vector3(-125.6, 0.0, -107.5), 55.0],
	# props PR: rail close-ups (spine W-beam s ~78-102 left; d2_east timber s ~85-121), sign close-ups (T), culvert,
	# cattle grid, verge
	"overhead_props_t": [Vector3(-112, 46, 18), Vector3(-112, 0, 18.5), 50.0],
	"ground_rail_spine": [Vector3(-124, 1.7, -4), Vector3(-132, 0.3, -30), 60.0],
	"closeup_rail_spine": [Vector3(-125.5, 1.6, -14), Vector3(-131.5, 0.2, -26), 50.0],
	"closeup_rail_timber": [Vector3(31, 1.8, -4), Vector3(38, 0.2, -18), 50.0],
	"ground_timber_rail": [Vector3(31, 1.7, 8), Vector3(38, 0.3, -16), 60.0],
	"closeup_sign_t": [Vector3(-92, 1.7, 20), Vector3(-99, 1.6, 23), 45.0],
	"ground_sign_junction": [Vector3(-107, 1.7, 82), Vector3(-113.3, 1.6, 90.3), 40.0],   # on the spine, facing the junction warning at (-113, 90)
	"closeup_cattle_grid": [Vector3(70, 1.6, -50), Vector3(76, 0.0, -54.5), 45.0],
	"closeup_culvert": [Vector3(-126, 2.0, 4), Vector3(-130, 0.0, 2), 50.0],
	"ground_cattle_grid": [Vector3(64, 1.7, -54), Vector3(78, 0.3, -55), 60.0],
	"closeup_verge": [Vector3(-117.5, 1.2, 50), Vector3(-120.5, 0.0, 44), 50.0],
}

func _initialize():
	call_deferred("run")

## Ground views give (x, eye height over the terrain, z); overhead views are absolute.
func place(cam: Camera3D, scene, v: String) -> void:
	var at: Vector3 = VIEWS[v][0]; var to: Vector3 = VIEWS[v][1]
	if not v.begins_with("overhead"):
		at.y += scene.generator.height_at(Vector2(at.x, at.z)); to.y += scene.generator.height_at(Vector2(to.x, to.z))
	cam.position = at; cam.fov = VIEWS[v][2]
	cam.look_at(to, Vector3.FORWARD if v.begins_with("overhead") else Vector3.UP)

func env_i(k: String, d: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else d

func run():
	root.size = Vector2i(1280, 720); DisplayServer.window_set_size(Vector2i(1280, 720))
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not scene.is_raid_ready(): print("R1_BENCH {\"error\":\"not ready\"}"); quit(1); return
	scene.player.enabled = false
	for cl in scene.find_children("*", "CanvasLayer", true, false): cl.visible = false
	var roads: Node3D = scene.get_node_or_null("Roads")
	# R1_TOGGLE=roadside (props PR): "before" hides only the Roadside node (roads stay), so before/after differ by the props
	var roadside: Node3D = scene.get_node_or_null("Roadside")
	var toggle_roadside := OS.get_environment("R1_TOGGLE") == "roadside"
	var cam := Camera3D.new(); cam.far = 900.0; scene.add_child(cam); cam.current = true
	var mode := OS.get_environment("R1_MODE") if OS.get_environment("R1_MODE") != "" else "bench"
	var out := OS.get_environment("R1_OUT")
	var res := {"roads": scene.build_result.get("roads", {}).duplicate(true)}
	res.roads.erase("validation")
	res["roadside"] = scene.build_result.get("roadside", {})
	var only := OS.get_environment("R1_VIEWS").split(",", false)
	# R1_DIRT_TINT=<f>: multiply CT_Dirt_Relay's albedo (review of Artie's #88816b dirt tint against the terrain)
	if OS.get_environment("R1_DIRT_TINT") != "" and roads:
		var tint := float(OS.get_environment("R1_DIRT_TINT")); var done := {}
		for mi in roads.find_children("*", "MeshInstance3D", true, false):
			for si in (mi as MeshInstance3D).mesh.get_surface_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(si) as BaseMaterial3D
				if m != null and m.resource_name == "CT_Dirt_Relay" and not done.has(m):
					done[m] = true; m.albedo_color = Color(m.albedo_color.r * tint, m.albedo_color.g * tint * 0.97, m.albedo_color.b * tint * 0.9)
	if mode == "views":
		for v in VIEWS:
			if not only.is_empty() and not only.has(v): continue
			place(cam, scene, v)
			for state in ["before", "after"]:
				if toggle_roadside:
					if roadside: roadside.visible = state == "after"
				elif roads: roads.visible = state == "after"
				for i in 8: await process_frame
				var img := root.get_texture().get_image()
				if out != "": img.save_png(out.path_join("%s__%s.png" % [v, state]))
		print("R1_VIEWS ", JSON.stringify(res)); quit(0); return
	var frames := env_i("R1_FRAMES", 40)
	var rows := {}
	var bench_views := ["overhead_map", "ground_spawn", "ground_corner", "ground_east"]
	if not only.is_empty(): bench_views = Array(only)
	for v in bench_views:
		place(cam, scene, v)
		for state in ["before", "after"]: rows["%s__%s" % [v, state]] = {"ms": [], "draw_calls": 0, "primitives": 0}
		for r in env_i("R1_ROUNDS", 3):
			for state in ["before", "after"]:
				if toggle_roadside:
					if roadside: roadside.visible = state == "after"
				elif roads: roads.visible = state == "after"
				for i in 5: await process_frame
				var t := Time.get_ticks_usec()
				for i in frames: await process_frame
				var row: Dictionary = rows["%s__%s" % [v, state]]
				row.ms.append((Time.get_ticks_usec() - t) / 1000.0 / frames)
				row.draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				row.primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	for k in rows:
		var ms: Array = rows[k].ms; ms.sort()
		rows[k]["ms_median"] = snappedf(ms[ms.size() / 2], 0.01)
		rows[k].ms = ms.map(func(x): return snappedf(x, 0.01))
	res["frames"] = frames; res["rows"] = rows
	print("R1_BENCH ", JSON.stringify(res))
	quit(0)
