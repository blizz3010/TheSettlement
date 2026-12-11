extends SceneTree
## Parked vehicles PR bench / view capture (manual, not in the suite). The real Relay Ridge scene, R0 method: 1280x720, the
## scene's own sun and shadows, median of R1_FRAMES (40) frames x R1_ROUNDS (3) rounds; the states alternate inside every
## round (hide / show in one run), so box load cancels. llvmpipe: relative numbers; CPU ms per frame (process user+system
## from /proc, all threads) is the primary metric, wall ms the secondary. Needs a window (Xvfb ok).
##   R1_MODE=bench|views  R1_OUT=<dir>  R1_VIEWS=a,b  R1_STATES=all,none,nowrecks,noparked,nocast
## Probes (reset between states): forcelod1 (LOD1 at every distance), nonormal, noshrecv (vehicle materials: normal map off / no shadow receive),
## cullback (wreck atlas back-face culled instead of double-sided), unshaded (vehicle materials unshaded: lighting cost), proxylod2 (shadow proxy
## uses the LOD2 mesh), twosided (every wreck atlas surface double-sided; `all` is the shipped single-sided wrecks, Artie's set with real inside faces).
## States: fullshadow (LOD0 casts, no shadow proxy) | all | none (the ParkedVehicles node hidden) | nowrecks | noparked (pickup + buggy hidden) | nocast (vehicles stop
## casting shadows) | lod0 / lod1 / lod2 (only that LOD level drawn, at every distance: the LOD pop check).
## Views: the R0 views of road_r1_bench plus ground (v_*) and close-up (c_*) views of every site. R1_POPD=15,40 adds p<d>_<site>
## views (eye 1.7 m, d metres out from the site towards its road, so a LOD switch at d is what the camera sees there).
const R1 := preload("res://raid/tests/road_r1_bench.gd")
const Wild = preload("res://raid/scripts/road_wild.gd")
const Sites = preload("res://raid/scripts/road_vehicle_sites.gd")
const RV = preload("res://raid/scripts/road_vehicles.gd")
const R0_VIEWS := ["overhead_map", "ground_spawn", "ground_corner", "ground_east"]
const DIRT_VIEWS := ["ground_d2_bunker", "ground_d1_bay", "overhead_turnaround"]
const SHORT := {"parked_pickup_d2_turnaround": "pickup", "parked_buggy_d1_bay": "buggy", "wreck_stripped_d2_east": "stripped",
	"wreck_rolled_d2_bend": "rolled", "wreck_burnt_d1_leg2": "burnt"}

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

## {view: [at, to, fov, absolute y?]}: eye 1.7 m (close-ups 1.4 m) over the terrain, looking at the site's middle.
func site_views(gen) -> Dictionary:
	var roads := Wild.spec_for("Relay Ridge", gen.config)
	var lines := {}
	for r in roads: lines[r.id] = Wild._line(r)
	var out := {}
	for s in Sites.sites(roads, lines):
		var k: String = SHORT[s.name]
		var p: Vector2 = s.pos
		var h := Vector2(sin(s.yaw), cos(s.yaw))      # the model's heading (+Z)
		var cam_g: Vector2; var cam_c: Vector2
		if s.role == "parked" and k == "pickup":
			var rad := Vector2(-h.y, h.x) * -1.0       # h is the tangent (-r.y, r.x): r = (h.y, -h.x)
			rad = Vector2(h.y, -h.x)
			cam_g = p + h * 7.5 - rad * 4.0; cam_c = p + h * 5.2 - rad * 3.2
		elif s.role == "parked":
			var ex := h.orthogonal() * -1.0
			cam_g = p + h * 8.5 + ex * 3.0; cam_c = p + h * 4.8 + ex * 3.2
			# camera on the lane side: away from the bay (the bay is on the model's local +X side of the road)
			var P: PackedVector2Array = lines[s.road].P
			var near := P[0]; var best := INF
			for q in P:
				if q.distance_to(p) < best: best = q.distance_to(p); near = q
			var to_lane := (near - p).normalized()
			cam_g = p + h * 8.5 + to_lane * 4.5; cam_c = p + h * 4.8 + to_lane * 3.6
		else:
			var P: PackedVector2Array = lines[s.road].P; var T: PackedVector2Array = lines[s.road].T
			var i0 := clampi(floori(s.s), 0, P.size() - 2)
			var pr := P[i0].lerp(P[i0 + 1], s.s - i0); var t := T[i0].lerp(T[i0 + 1], s.s - i0).normalized()
			cam_g = pr - t * 6.0; cam_c = p + (pr - t * 3.0 - p) * 0.5
		var y0 := float(gen.height_at(p))
		if s.role == "wreck":      # parity-only orbit views (not in the default bench list): o<i>_ at 6 m / eye 1.6 m, h<i>_ at 4.5 m / eye 2.6 m looking down
			for i in 4:
				var ang: float = s.yaw + i * PI / 2.0 + 0.6
				var co := p + Vector2(sin(ang), cos(ang)) * 6.0; var ch := p + Vector2(sin(ang + 0.5), cos(ang + 0.5)) * 4.5
				out["o%d_%s" % [i, k]] = [Vector3(co.x, 1.6 + gen.height_at(co), co.y), Vector3(p.x, y0 + 0.8, p.y), 60.0]
				out["h%d_%s" % [i, k]] = [Vector3(ch.x, 2.6 + gen.height_at(ch), ch.y), Vector3(p.x, y0 + 0.6, p.y), 60.0]
		if s.role == "wreck":      # m_: the mid view, 12 m out on the road side, eye 1.7 m (where LOD0 -> LOD1 would switch)
			var P2: PackedVector2Array = lines[s.road].P
			var near2 := P2[0]; var best2 := INF
			for q2 in P2:
				if q2.distance_to(p) < best2: best2 = q2.distance_to(p); near2 = q2
			var cm := p + (near2 - p).normalized() * 12.0
			out["m_" + k] = [Vector3(cm.x, 1.7 + gen.height_at(cm), cm.y), Vector3(p.x, y0 + 0.8, p.y), 60.0]
		var P3: PackedVector2Array = lines[s.road].P
		var near3 := P3[0]; var best3 := INF
		for q3 in P3:
			if q3.distance_to(p) < best3: best3 = q3.distance_to(p); near3 = q3
		var dir3 := (near3 - p).normalized() if best3 > 0.5 else Vector2(sin(s.yaw + PI / 2.0), cos(s.yaw + PI / 2.0))
		for ds in OS.get_environment("R1_POPD").split(",", false):
			var cp := p + dir3 * float(ds)
			out["p%s_%s" % [ds, k]] = [Vector3(cp.x, 1.7 + gen.height_at(cp), cp.y), Vector3(p.x, y0 + 0.8, p.y), 60.0]
		out["v_" + k] = [Vector3(cam_g.x, 1.7 + gen.height_at(cam_g), cam_g.y), Vector3(p.x, y0 + 0.9, p.y), 60.0]
		out["c_" + k] = [Vector3(cam_c.x, 1.4 + gen.height_at(cam_c), cam_c.y), Vector3(p.x, y0 + 0.8, p.y), 55.0]
	return out

func place(cam: Camera3D, scene, v: String, sv: Dictionary) -> void:
	if sv.has(v):
		cam.position = sv[v][0]; cam.fov = sv[v][2]; cam.look_at(sv[v][1], Vector3.UP); return
	var at: Vector3 = R1.VIEWS[v][0]; var to: Vector3 = R1.VIEWS[v][1]
	if not v.begins_with("overhead"):
		at.y += scene.generator.height_at(Vector2(at.x, at.z)); to.y += scene.generator.height_at(Vector2(to.x, to.z))
	cam.position = at; cam.fov = R1.VIEWS[v][2]
	cam.look_at(to, Vector3.FORWARD if v.begins_with("overhead") else Vector3.UP)

func run():
	root.size = Vector2i(1280, 720); DisplayServer.window_set_size(Vector2i(1280, 720))
	var scene = load("res://raid/relay_ridge.tscn").instantiate(); root.add_child(scene)
	var deadline := Time.get_ticks_msec() + 120000
	while not scene.is_raid_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not scene.is_raid_ready(): print("VEH_BENCH {\"error\":\"not ready\"}"); quit(1); return
	scene.player.enabled = false
	for cl in scene.find_children("*", "CanvasLayer", true, false): cl.visible = false
	var pv: Node3D = scene.get_node_or_null("ParkedVehicles")
	if pv == null: print("VEH_BENCH {\"error\":\"no ParkedVehicles\"}"); quit(1); return
	var cam := Camera3D.new(); cam.far = 900.0; scene.add_child(cam); cam.current = true
	var sv := site_views(scene.generator)
	var mode := OS.get_environment("R1_MODE") if OS.get_environment("R1_MODE") != "" else "bench"
	var out := OS.get_environment("R1_OUT")
	var only := OS.get_environment("R1_VIEWS").split(",", false)
	# groups: wreck roots, parked roots + their merged chunks
	var wreck_nodes := []; var parked_nodes := []; var all_geo := []; var orig_cast := {}; var proxies := []; var lod0s := []
	for n in pv.get_children():
		var is_wreck := String(n.name).begins_with("wreck_")
		var site := String(n.get_meta("site", ""))
		if String(n.name).begins_with("road_chunk"): is_wreck = site.begins_with("wreck_")
		(wreck_nodes if is_wreck else parked_nodes).append(n)
		for mi in (n.find_children("*", "GeometryInstance3D", true, false) + ([n] if n is GeometryInstance3D else [])):
			all_geo.append(mi); orig_cast[mi] = (mi as GeometryInstance3D).cast_shadow
			if (mi as Node).get_meta("shadow_proxy", false): proxies.append(mi)
			elif (mi as GeometryInstance3D).visibility_range_begin == 0.0 and (mi as GeometryInstance3D).visibility_range_end == RV.LOD_RANGES[0]: lod0s.append(mi)
	var lod1s := []; var lod_of := {}; var range0 := {}; var mats := []; var mat_orig := {}; var proxy_mesh := {}
	for g in all_geo:
		var gi := g as GeometryInstance3D
		if gi.visibility_range_begin == RV.LOD_RANGES[0] and gi.visibility_range_end == RV.LOD_RANGES[1]: lod1s.append(gi)
		if not gi.get_meta("shadow_proxy", false) and (gi.visibility_range_begin > 0.0 or gi.visibility_range_end > 0.0):
			range0[gi] = [gi.visibility_range_begin, gi.visibility_range_end, gi.visible]
			lod_of[gi] = 0 if gi.visibility_range_begin == 0.0 else (1 if gi.visibility_range_begin == RV.LOD_RANGES[0] else 2)
		if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			for si in (g as MeshInstance3D).mesh.get_surface_count():
				var bm := (g as MeshInstance3D).mesh.surface_get_material(si) as BaseMaterial3D
				var om := (g as MeshInstance3D).get_surface_override_material(si)
				if om is BaseMaterial3D: bm = om
				if bm != null and not mats.has(bm):
					mats.append(bm); mat_orig[bm] = [bm.normal_enabled, bm.disable_receive_shadows, bm.cull_mode, bm.shading_mode, bm.specular_mode]
	for g in proxies:
		var mi3 := g as MeshInstance3D
		var l2 := mi3.get_parent().find_child(String(mi3.name).replace("_shadow", "_LOD2"), false, false) as MeshInstance3D
		proxy_mesh[g] = [mi3.mesh, l2.mesh if l2 != null else mi3.mesh]
	var states := OS.get_environment("R1_STATES").split(",", false)
	if states.is_empty(): states = PackedStringArray(["all", "none", "nowrecks", "noparked", "nocast"])
	var res := {"vehicles": scene.build_result.get("vehicles", {}), "roadside": scene.build_result.get("roadside", {}).duplicate()}
	res.roadside.erase("counts")
	var views: Array = R0_VIEWS + DIRT_VIEWS + sv.keys().filter(func(k): return not (k.begins_with("o") or k.begins_with("h")))
	if not only.is_empty(): views = Array(only)
	var apply_state := func(st: String) -> void:
		pv.visible = st != "none"
		for n in wreck_nodes: (n as Node3D).visible = st != "nowrecks"
		for n in parked_nodes: (n as Node3D).visible = st != "noparked"
		for g in all_geo: (g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if st == "nocast" else orig_cast[g]
		if st == "fullshadow":
			for g in lod0s: (g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for g in proxies: (g as Node3D).visible = st != "fullshadow"
		for g in lod0s: (g as Node3D).visible = st != "forcelod1"
		for g in lod1s: (g as GeometryInstance3D).visibility_range_begin = 0.0 if st == "forcelod1" else RV.LOD_RANGES[0]
		for g in range0:   # lod0 / lod1 / lod2: only that level, at every distance (restored otherwise)
			var gi2 := g as GeometryInstance3D; var r0: Array = range0[g]
			if st in ["lod0", "lod1", "lod2"]:
				gi2.visibility_range_begin = 0.0; gi2.visibility_range_end = 0.0; gi2.visible = int(st[3]) == lod_of[g]
			elif st != "forcelod1":
				gi2.visibility_range_begin = r0[0]; gi2.visibility_range_end = r0[1]; gi2.visible = r0[2]
		for bm in mats:
			(bm as BaseMaterial3D).normal_enabled = false if st == "nonormal" else mat_orig[bm][0]
			(bm as BaseMaterial3D).disable_receive_shadows = true if st == "noshrecv" else mat_orig[bm][1]
			var wm: bool = String(bm.resource_name).begins_with("SW_Atlas")
			(bm as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK if (st == "cullback" and wm) else (BaseMaterial3D.CULL_DISABLED if (st == "twosided" and wm) else mat_orig[bm][2])
			(bm as BaseMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if st == "unshaded" else (BaseMaterial3D.SHADING_MODE_PER_VERTEX if st == "vtxlit" else mat_orig[bm][3])
			(bm as BaseMaterial3D).specular_mode = BaseMaterial3D.SPECULAR_DISABLED if st == "nospec" else mat_orig[bm][4]
		for g in proxies: (g as MeshInstance3D).mesh = proxy_mesh[g][1 if st == "proxylod2" else 0]
		for g in proxies:   # lod0: the LOD1 shadow proxy goes with LOD0 at every distance (as under the switch); lod1 / lod2 cast their own
			(g as GeometryInstance3D).visibility_range_end = 0.0 if st == "lod0" else RV.LOD_RANGES[0]
			if st in ["lod1", "lod2"]: (g as Node3D).visible = false
	if mode == "views":
		var vstates := OS.get_environment("R1_STATES").split(",", false)
		for v in views:
			place(cam, scene, v, sv)
			for state in (Array(vstates) if not vstates.is_empty() else ["before", "after"]):
				if vstates.is_empty(): pv.visible = state == "after"
				else: apply_state.call(state)
				for i in 8: await process_frame
				var img := root.get_texture().get_image()
				if out != "": img.save_png(out.path_join("%s__%s.png" % [v, state]))
		print("VEH_VIEWS ", JSON.stringify(res)); quit(0); return
	var frames := env_i("R1_FRAMES", 40)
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
	res["texture_mem_mb"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1)
	res["video_mem_mb"] = snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1)
	print("VEH_BENCH ", JSON.stringify(res))
	quit(0)
