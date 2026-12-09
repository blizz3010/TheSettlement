extends SceneTree
## Cinder Basin roads bench + review shots (cinder roads PR; manual, not in the suite). The real cinder_basin scene; the
## states alternate inside every round on the same frame and cameras: none (Roads, Roadside and ParkedVehicles hidden) |
## roads (Roads only) | roadside (Roads + Roadside) | all (+ the Cinder wrecks and buggy). R0 method: 1280x720, the scene's
## own sun and shadows, median of R1_FRAMES (25) frames x R1_ROUNDS (3) rounds; CPU ms/frame from /proc (user + system, all
## threads) is the metric on llvmpipe. Needs a window (Xvfb ok):
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/cinder_roads_bench.gd
## Env R1_MODE=bench|views, R1_OUT=<dir> (views: <dir>/<view>__<state>.png), R1_VIEWS=a,b, R1_STATES=none,all,...
## Prints CINDER_ROADS_BENCH {...} / CINDER_ROADS_VIEWS {...}.
const Wild = preload("res://raid/scripts/road_wild.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
## [at, to, fov]; y is over the terrain except for the overheads (absolute)
const VIEWS := {
	"overhead_map": [Vector3(20, 330, 0), Vector3(20, 0, 0.5), 50.0],
	"overhead_t": [Vector3(64, 46, -50), Vector3(64, 0, -49.5), 50.0],
	"overhead_turnaround": [Vector3(78, 56, 18), Vector3(78, 0, 18.5), 50.0],
	"ground_e1": [Vector3(121, 1.7, -104), Vector3(117, 0.5, -62), 60.0],
	"ground_spine": [Vector3(104, 1.7, -58), Vector3(40, 0.5, -60), 60.0],
	"ground_t": [Vector3(78, 1.7, -52), Vector3(60, 0.5, -60), 60.0],
	"ground_d2": [Vector3(60.5, 1.7, -36), Vector3(63, 0.5, 14), 60.0],
	"ground_d1_bay": [Vector3(112, 1.7, 117.5), Vector3(80, 0.5, 110), 60.0],
	"ground_d1_west": [Vector3(60, 1.7, 108.5), Vector3(10, 0.5, 99), 60.0],
	"closeup_ash_edge": [Vector3(96, 1.5, -56.5), Vector3(90, 0.0, -57.5), 50.0],
}
const SHORT := {"parked_buggy_c_d1_bay": "buggy", "wreck_stripped_c_spine": "stripped", "wreck_burnt_c_d2": "burnt", "wreck_rolled_c_d1": "rolled"}

func _initialize():
	call_deferred("run")

func env_i(k: String, d: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else d

func _cpu() -> float:
	var out := []
	if OS.execute("cat", ["/proc/%d/stat" % OS.get_process_id()], out) != 0 or out.is_empty(): return 0.0
	var line: String = out[0]
	var parts := line.substr(line.rfind(")") + 2).split(" ")
	return (float(parts[11]) + float(parts[12])) / 100.0

## v_<site> from the road 6 m before the station (eye 1.7 m), c_<site> half-way to the site (eye 1.4 m).
func site_views(gen) -> Dictionary:
	var roads := Wild.spec_for("Cinder Basin", gen.config)
	var lines := {}
	for r in roads: lines[r.id] = Wild._line(r)
	var out := {}
	for s in Sites.sites(roads, lines):
		var k: String = SHORT.get(s.name, s.name)
		var p: Vector2 = s.pos
		var P: PackedVector2Array = lines[s.road].P; var T: PackedVector2Array = lines[s.road].T
		var st: float = s.get("s", float(Wild._s_of(lines[s.road].pts, p)))
		var i0 := clampi(floori(st), 0, P.size() - 2)
		var pr := P[i0].lerp(P[i0 + 1], clampf(st - i0, 0.0, 1.0)); var t := T[i0].lerp(T[i0 + 1], clampf(st - i0, 0.0, 1.0)).normalized()
		var cam_g := pr - t * 6.0; var cam_c := p + (pr - t * 3.0 - p) * 0.5
		var y0 := float(gen.height_at(p))
		out["v_" + k] = [Vector3(cam_g.x, 1.7 + gen.height_at(cam_g), cam_g.y), Vector3(p.x, y0 + 0.9, p.y), 60.0]
		out["c_" + k] = [Vector3(cam_c.x, 1.4 + gen.height_at(cam_c), cam_c.y), Vector3(p.x, y0 + 0.8, p.y), 55.0]
	return out

func place(cam: Camera3D, scene, v: String, sv: Dictionary) -> void:
	if sv.has(v):
		cam.position = sv[v][0]; cam.fov = sv[v][2]; cam.look_at(sv[v][1], Vector3.UP); return
	var at: Vector3 = VIEWS[v][0]; var to: Vector3 = VIEWS[v][1]
	if not v.begins_with("overhead"):
		at.y += scene.generator.height_at(Vector2(at.x, at.z)); to.y += scene.generator.height_at(Vector2(to.x, to.z))
	cam.position = at; cam.fov = VIEWS[v][2]
	cam.look_at(to, Vector3.FORWARD if v.begins_with("overhead") else Vector3.UP)

func run():
	root.size = Vector2i(1280, 720); DisplayServer.window_set_size(Vector2i(1280, 720))
	var scene = load("res://raid/cinder_basin.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not scene.is_raid_ready(): print("CINDER_ROADS_BENCH {\"error\":\"not ready\"}"); quit(1); return
	scene.player.enabled = false
	for cl in scene.find_children("*", "CanvasLayer", true, false): cl.visible = false
	var rn: Node3D = scene.get_node_or_null("Roads"); var rs: Node3D = scene.get_node_or_null("Roadside"); var pv: Node3D = scene.get_node_or_null("ParkedVehicles")
	if rn == null or rs == null or pv == null: print("CINDER_ROADS_BENCH {\"error\":\"missing Roads / Roadside / ParkedVehicles\"}"); quit(1); return
	var cam := Camera3D.new(); cam.far = 900.0; scene.add_child(cam); cam.current = true
	var sv := site_views(scene.generator)
	var mode := OS.get_environment("R1_MODE") if OS.get_environment("R1_MODE") != "" else "bench"
	var out := OS.get_environment("R1_OUT")
	var only := OS.get_environment("R1_VIEWS").split(",", false)
	var states := OS.get_environment("R1_STATES").split(",", false)
	if states.is_empty(): states = PackedStringArray(["none", "roads", "roadside", "all"])
	var apply_state := func(st: String) -> void:
		rn.visible = st != "none"
		rs.visible = st in ["roadside", "all"]
		pv.visible = st == "all"
	var br: Dictionary = scene.build_result
	var res := {"roads": {"chunks": br.roads.chunks, "pieces": br.roads.pieces, "tris_lod0": br.roads.tris_lod0, "skinned": br.roads.skinned_surfaces},
		"roadside": {"props": br.roadside.props, "chunks": br.roadside.chunks, "tris_lod0": br.roadside.tris_lod0},
		"vehicles": {"count": br.vehicles.vehicles, "tris_lod0": br.vehicles.tris_lod0, "culled_lod0": br.vehicles.wreck_culled_lod0}}
	var views: Array = VIEWS.keys() + sv.keys()
	if not only.is_empty(): views = Array(only)
	if mode == "views":
		for v in views:
			place(cam, scene, v, sv)
			for state in states:
				apply_state.call(state)
				for i in 8: await process_frame
				var img := root.get_texture().get_image()
				if out != "": img.save_png(out.path_join("%s__%s.png" % [v, state]))
		print("CINDER_ROADS_VIEWS ", JSON.stringify(res)); quit(0); return
	var frames := env_i("R1_FRAMES", 25)
	var rows := {}
	for v in views:
		place(cam, scene, v, sv)
		for st in states: rows["%s__%s" % [v, st]] = {"ms": [], "cpu": [], "draw_calls": 0, "primitives": 0}
		for r in env_i("R1_ROUNDS", 3):
			for st in states:
				apply_state.call(st)
				for i in 5: await process_frame
				var t := Time.get_ticks_usec(); var c0 := _cpu()
				for i in frames: await process_frame
				var row: Dictionary = rows["%s__%s" % [v, st]]
				row.ms.append((Time.get_ticks_usec() - t) / 1000.0 / frames)
				row.cpu.append((_cpu() - c0) * 1000.0 / frames)
				row.draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				row.primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	for k in rows:
		var ms: Array = rows[k].ms; ms.sort()
		rows[k]["ms_median"] = snappedf(ms[ms.size() / 2], 0.01)
		rows[k].ms = ms.map(func(x): return snappedf(x, 0.01))
		var cp: Array = rows[k].cpu; cp.sort()
		rows[k]["cpu_median"] = snappedf(cp[cp.size() / 2], 0.1)
		rows[k].cpu = cp.map(func(x): return snappedf(x, 0.1))
	res["frames"] = frames; res["states"] = Array(states); res["rows"] = rows
	print("CINDER_ROADS_BENCH ", JSON.stringify(res))
	quit(0)
