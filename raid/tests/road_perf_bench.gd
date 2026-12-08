extends SceneTree
## Road R1 perf bench (manual, not in the suite). The real Relay Ridge scene, R0 method: 1280x720, the scene's own sun and
## shadows, median of R1_FRAMES (40) frames x R1_ROUNDS (3) rounds; the states alternate inside every round, so box load
## cancels. llvmpipe here: relative numbers only. Needs a window (Xvfb ok):
##   R1_VIEWS=ground_t,ground_corner R1_STATES=all,noroadside,noroads,none \
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/road_perf_bench.gd
## A state is "all" or ops joined by "+":
##   shadows: nocast (structure chunks stop casting shadows)
##   hide:    noroads, noroadside, nostructure, nocrumble, nogravel, nograss, nodressing (crumble+gravel+grass)
##   roads material probes (reset between states): prio (render_priority -10: drawn before the terrain), nonormal, noorm,
##            vtx (per-vertex shading), noshrecv (no shadow receive), unshaded
##   roadside material probes: rprio, rvtx, rnoshrecv
##   surface hides (a discard shader on every surface of that material, so only the vertex work is left): m:CT_Dirt_Relay,
##            r:CT_GrassCards (roads / roadside). resource names as in the glTFs
## "none" = noroads+noroadside. Prints R1_PERF {...} with per view/state median ms, draw calls, primitives, and texture memory.
const R1 := preload("res://raid/tests/road_r1_bench.gd")
const DRESS := ["crumble", "gravel", "grass"]

func env_i(k: String, d: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else d

func place(cam: Camera3D, scene, v: String) -> void:
	var at: Vector3 = R1.VIEWS[v][0]; var to: Vector3 = R1.VIEWS[v][1]
	if not v.begins_with("overhead"):
		at.y += scene.generator.height_at(Vector2(at.x, at.z)); to.y += scene.generator.height_at(Vector2(to.x, to.z))
	cam.position = at; cam.fov = R1.VIEWS[v][2]
	cam.look_at(to, Vector3.FORWARD if v.begins_with("overhead") else Vector3.UP)

## Process CPU seconds (user+system, all threads: llvmpipe rasterises on worker threads) from /proc: far less sensitive to
## other jobs on the box than wall time, which is what this bench's "ms" column is.
func _cpu() -> float:
	var out := []
	if OS.execute("cat", ["/proc/%d/stat" % OS.get_process_id()], out) != 0 or out.is_empty(): return 0.0
	var line: String = out[0]
	var parts := line.substr(line.rfind(")") + 2).split(" ")   # field 3 (state) is parts[0]
	return (float(parts[11]) + float(parts[12])) / 100.0

func _initialize():
	call_deferred("run")

func _mats(node: Node) -> Array:
	var out := []
	if node == null: return out
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null: continue
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			if mat is BaseMaterial3D and not out.has(mat): out.append(mat)
	return out

var _saved := {}   # material -> {prop: value}
var _ovr := []     # [MeshInstance3D, surface] with a discard override
var _discard: ShaderMaterial

func _hide_mats(node: Node, ops: Array, pre: String) -> void:
	if node == null: return
	if _discard == null:
		_discard = ShaderMaterial.new(); _discard.shader = Shader.new()
		_discard.shader.code = "shader_type spatial; void fragment() { discard; }"
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null: continue
		for sf in m.get_surface_count():
			var mat := m.surface_get_material(sf)
			if mat != null and ops.has(pre + mat.resource_name):
				(mi as MeshInstance3D).set_surface_override_material(sf, _discard); _ovr.append([mi, sf])
func _probe(mats: Array, ops: Array, pre: String) -> void:
	for m in mats:
		var b := m as BaseMaterial3D
		if not _saved.has(b):
			_saved[b] = {"render_priority": b.render_priority, "normal_enabled": b.normal_enabled, "shading_mode": b.shading_mode,
				"disable_receive_shadows": b.disable_receive_shadows, "ao": b.ao_texture, "rough": b.roughness_texture, "metal": b.metallic_texture,
				"ao_en": b.ao_enabled}
		if ops.has(pre + "prio"): b.render_priority = -10
		if ops.has(pre + "nonormal"): b.normal_enabled = false
		if ops.has(pre + "noorm"):
			b.ao_enabled = false; b.roughness_texture = null; b.metallic_texture = null
		if ops.has(pre + "vtx"): b.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		if ops.has(pre + "noshrecv"): b.disable_receive_shadows = true
		if ops.has(pre + "unshaded"): b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _reset() -> void:
	for o in _ovr: (o[0] as MeshInstance3D).set_surface_override_material(o[1], null)
	_ovr.clear()
	for b in _saved:
		var m := b as BaseMaterial3D; var d: Dictionary = _saved[b]
		m.render_priority = d.render_priority; m.normal_enabled = d.normal_enabled; m.shading_mode = d.shading_mode
		m.disable_receive_shadows = d.disable_receive_shadows; m.ao_texture = d.ao; m.roughness_texture = d.rough
		m.metallic_texture = d.metal; m.ao_enabled = d.ao_en
	_saved.clear()

func run():
	root.size = Vector2i(1280, 720); DisplayServer.window_set_size(Vector2i(1280, 720))
	var t_load := Time.get_ticks_msec()
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not scene.is_raid_ready(): print("R1_PERF {\"error\":\"not ready\"}"); quit(1); return
	var ready_ms := Time.get_ticks_msec() - t_load
	scene.player.enabled = false
	for cl in scene.find_children("*", "CanvasLayer", true, false): cl.visible = false
	var roads: Node3D = scene.get_node_or_null("Roads")
	var roadside: Node3D = scene.get_node_or_null("Roadside")
	var cam := Camera3D.new(); cam.far = 900.0; scene.add_child(cam); cam.current = true
	var road_mats := _mats(roads); var side_mats := _mats(roadside)
	var groups := {}   # group -> [chunks]
	if roadside:
		for mi in roadside.find_children("*", "MeshInstance3D", true, false):
			var g: String = (mi as Node).get_meta("group", "structure")
			if not groups.has(g): groups[g] = []
			groups[g].append(mi)
	var states := OS.get_environment("R1_STATES").split(",", false)
	if states.is_empty(): states = PackedStringArray(["all", "noroadside", "noroads", "none"])
	var only := OS.get_environment("R1_VIEWS").split(",", false)
	var views: Array = ["overhead_map", "ground_spawn", "ground_corner", "ground_east", "ground_rail_spine", "ground_timber_rail", "ground_t", "ground_sign_junction", "closeup_verge"]
	if not only.is_empty(): views = Array(only)
	var frames := env_i("R1_FRAMES", 40)
	var rows := {}
	for v in views:
		place(cam, scene, v)
		for st in states: rows["%s__%s" % [v, st]] = {"ms": [], "cpu": [], "draw_calls": 0, "primitives": 0}
		for r in env_i("R1_ROUNDS", 3):
			for st in states:
				var ops: Array = [] if st == "all" else (["noroads", "noroadside"] if st == "none" else Array(st.split("+")))
				_reset()
				if roads: roads.visible = not ops.has("noroads")
				if roadside: roadside.visible = not ops.has("noroadside")
				for g in groups:
					var hide: bool = ops.has("no" + g) or (ops.has("nodressing") and DRESS.has(g))
					for c in groups[g]:
						(c as Node3D).visible = not hide
						if g == "structure":
							(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if ops.has("nocast") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_probe(road_mats, ops, ""); _probe(side_mats, ops, "r")
				_hide_mats(roads, ops, "m:"); _hide_mats(roadside, ops, "r:")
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
	var rs: Dictionary = scene.build_result.get("roadside", {})
	var res := {"frames": frames, "states": Array(states), "rows": rows, "ready_ms": ready_ms,
		"texture_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"buffer_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, 0.1),
		"video_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"roadside": {"props": rs.get("props", 0), "chunks": rs.get("chunks", 0), "tris_lod0": rs.get("tris_lod0", 0), "tris_lod1": rs.get("tris_lod1", 0), "counts": rs.get("counts", {})},
		"roads": {"chunks": scene.build_result.get("roads", {}).get("chunks", 0)}}
	print("R1_PERF ", JSON.stringify(res))
	quit(0)
