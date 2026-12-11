extends SceneTree
## Cinder Basin roads bench + review shots (cinder roads PR; manual, not in the suite). The real cinder_basin scene; the
## states alternate inside every round on the same frame and cameras: none (Roads, Roadside and ParkedVehicles hidden) |
## roads (Roads only) | roadside (Roads + Roadside) | all (+ the Cinder wrecks and buggy). R0 method: 1280x720, the scene's
## own sun and shadows, median of R1_FRAMES (25) frames x R1_ROUNDS (3) rounds; CPU ms/frame from /proc (user + system, all
## threads) is the metric on llvmpipe. Needs a window (Xvfb ok):
## xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/cinder_roads_bench.gd
## Env R1_MODE=bench|views, R1_OUT=<dir> (views: <dir>/<view>__<state>.png), R1_VIEWS=a,b, R1_STATES=none,all,...
## A state is one of none | roads | roadside | all, or ops joined by "+" (probe pass, everything reset between states):
##   hide:    noroads, noroadside, noveh (ParkedVehicles), nowrecks, nostructure, nocrumble, nogravel, nograss, nodressing (crumble+gravel+grass)
##   shadows: nocast (the road + roadside chunks stop casting)
##   road materials: prio, nonormal, noorm, nometal (no metallic map, metallic 0), norough (no roughness map, 0.87), noao, vtx, noshrecv,
##   unshaded; roadside: the same with an "r" prefix (rnoshrecv, rnonormal, rnoorm, rnometal, ...)
##   surface hides (a discard shader on every surface of that material): m:CT_AshDrift (Roads), r:CT_GrassCards (Roadside)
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

const DRESS := ["crumble", "gravel", "grass"]
var _saved := {}   # material -> {prop: value}
var _ovr := []     # [MeshInstance3D, surface] with a discard override
var _discard: ShaderMaterial

## The material a surface is drawn with (the Cinder skin applies surface overrides).
func _surf_mat(mi: MeshInstance3D, s: int) -> Material:
	var o := mi.get_surface_override_material(s)
	return o if o != null else mi.mesh.surface_get_material(s)

func _mats(node: Node) -> Array:
	var out := []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null: continue
		for s in m.mesh.get_surface_count():
			var mat := _surf_mat(m, s)
			if mat is BaseMaterial3D and not out.has(mat): out.append(mat)
	return out

func _hide_mats(node: Node, ops: Array, pre: String) -> void:
	if _discard == null:
		_discard = ShaderMaterial.new(); _discard.shader = Shader.new()
		_discard.shader.code = "shader_type spatial; void fragment() { discard; }"
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null: continue
		for sf in m.mesh.get_surface_count():
			var mat := _surf_mat(m, sf)
			if mat != null and ops.has(pre + mat.resource_name):
				var prev := m.get_surface_override_material(sf)
				m.set_surface_override_material(sf, _discard); _ovr.append([m, sf, prev])

func _probe(mats: Array, ops: Array, pre: String) -> void:
	for m in mats:
		var b := m as BaseMaterial3D
		if not _saved.has(b):
			_saved[b] = {"render_priority": b.render_priority, "normal_enabled": b.normal_enabled, "shading_mode": b.shading_mode,
				"disable_receive_shadows": b.disable_receive_shadows, "ao": b.ao_texture, "rough": b.roughness_texture, "metal": b.metallic_texture, "ao_en": b.ao_enabled,
				"metallic": b.metallic, "roughness": b.roughness}
		if ops.has(pre + "prio"): b.render_priority = -10
		if ops.has(pre + "nonormal"): b.normal_enabled = false
		if ops.has(pre + "noorm"):
			b.ao_enabled = false; b.roughness_texture = null; b.metallic_texture = null
		if ops.has(pre + "nometal"): b.metallic_texture = null; b.metallic = 0.0
		if ops.has(pre + "norough"): b.roughness_texture = null; b.roughness = 0.87
		if ops.has(pre + "noao"): b.ao_enabled = false
		if ops.has(pre + "vtx"): b.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		if ops.has(pre + "noshrecv"): b.disable_receive_shadows = true
		if ops.has(pre + "unshaded"): b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _reset() -> void:
	for o in _ovr: (o[0] as MeshInstance3D).set_surface_override_material(o[1], o[2])
	_ovr.clear()
	for b in _saved:
		var m := b as BaseMaterial3D; var d: Dictionary = _saved[b]
		m.render_priority = d.render_priority; m.normal_enabled = d.normal_enabled; m.shading_mode = d.shading_mode
		m.disable_receive_shadows = d.disable_receive_shadows; m.ao_texture = d.ao; m.roughness_texture = d.rough
		m.metallic_texture = d.metal; m.ao_enabled = d.ao_en; m.metallic = d.metallic; m.roughness = d.roughness
	_saved.clear()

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
	var road_mats := _mats(rn); var side_mats := _mats(rs)
	var groups := {}   # roadside group -> [chunks]
	for mi in rs.find_children("*", "MeshInstance3D", true, false):
		var g: String = (mi as Node).get_meta("group", "structure")
		if not groups.has(g): groups[g] = []
		groups[g].append(mi)
	var cast0 := {}
	for c in rn.find_children("*", "MeshInstance3D", true, false) + rs.find_children("*", "MeshInstance3D", true, false): cast0[c] = (c as GeometryInstance3D).cast_shadow
	var wreck_nodes := []
	for n in pv.get_children():
		if String(n.get_meta("site", n.name)).begins_with("wreck_"): wreck_nodes.append(n)
	var apply_state := func(st: String) -> void:
		var ops: Array = []
		match st:
			"all": ops = []
			"none": ops = ["noroads", "noroadside", "noveh"]
			"roads": ops = ["noroadside", "noveh"]
			"roadside": ops = ["noveh"]
			_: ops = Array(st.split("+"))
		_reset()
		rn.visible = not ops.has("noroads"); rs.visible = not ops.has("noroadside"); pv.visible = not ops.has("noveh")
		for n in wreck_nodes: (n as Node3D).visible = not ops.has("nowrecks")
		for gname in groups:
			var hide: bool = ops.has("no" + gname) or (ops.has("nodressing") and DRESS.has(gname))
			for c in groups[gname]: (c as Node3D).visible = not hide
		for c in rn.find_children("*", "MeshInstance3D", true, false) + rs.find_children("*", "MeshInstance3D", true, false):
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if ops.has("nocast") else cast0[c]
		_probe(road_mats, ops, ""); _probe(side_mats, ops, "r")
		_hide_mats(rn, ops, "m:"); _hide_mats(rs, ops, "r:")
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
