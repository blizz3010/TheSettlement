extends SceneTree
## Road R1 bench + review shots (manual, not in the suite). The real Relay Ridge scene; "before" = the Roads node hidden,
## "after" = shown, same frame, same cameras, so only the road draws differ. R0 method: 1280x720, the scene's own sun and
## shadows, median of R1_FRAMES (40) frames x R1_ROUNDS (3) rounds, before/after alternating per round. llvmpipe here:
## relative numbers only. Needs a window (Xvfb ok):
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/road_r1_bench.gd
## Env R1_MODE=bench|views, R1_OUT=<dir> (views: <dir>/<view>__before.png / __after.png). Prints R1_BENCH {...}.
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
	var cam := Camera3D.new(); cam.far = 900.0; scene.add_child(cam); cam.current = true
	var mode := OS.get_environment("R1_MODE") if OS.get_environment("R1_MODE") != "" else "bench"
	var out := OS.get_environment("R1_OUT")
	var res := {"roads": scene.build_result.get("roads", {}).duplicate(true)}
	res.roads.erase("validation")
	if mode == "views":
		for v in VIEWS:
			place(cam, scene, v)
			for state in ["before", "after"]:
				if roads: roads.visible = state == "after"
				for i in 8: await process_frame
				var img := root.get_texture().get_image()
				if out != "": img.save_png(out.path_join("%s__%s.png" % [v, state]))
		print("R1_VIEWS ", JSON.stringify(res)); quit(0); return
	var frames := env_i("R1_FRAMES", 40)
	var rows := {}
	for v in ["overhead_map", "ground_spawn", "ground_corner", "ground_east"]:
		place(cam, scene, v)
		for state in ["before", "after"]: rows["%s__%s" % [v, state]] = {"ms": [], "draw_calls": 0, "primitives": 0}
		for r in env_i("R1_ROUNDS", 3):
			for state in ["before", "after"]:
				if roads: roads.visible = state == "after"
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
