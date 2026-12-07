extends SceneTree
## Road phase R0 (c) draw-call / frame-time spike and before/after review shots (manual, not in the suite). Needs a
## display (Xvfb ok), one Godot on the box at a time:
##   xvfb-run -a godot --rendering-driver opengl3 --path . --script res://raid/tests/road_r0_bench.gd
## Env R0_MODE = bench | views (default bench), R0_OUT = absolute PNG dir (views), R0_FRAMES (40), R0_ROUNDS (3).
## Same scene, sun (4 shadow splits), 1280x720 and cameras as the #44 bench (road_kit_capture.gd), so "raw" rows
## reproduce raid/screenshots/road_kit/frame_time_bench.json. Rows:
##   raw_*      : the imported pieces as #44 placed them (lod0 = LOD0 everywhere, ranges = LOD0 0-40 m, LOD1 40-90, LOD2 90+)
##   merged_*   : road_batch.gd merge(), 32 m cells, shadow budget on
##   mergedsh_* : merge() with the shadow budget off (every surface casts), to split merging from shadows
##   mm_*       : road_batch.gd instance() (MultiMesh per unique mesh per cell)
## Scenes: empty ground, the #44 street (17 pieces), the #44 B2 bridge (22 pieces + props), and a 400 m arterial
## sightline (plan §7: v2 junction + 50 runs, LOD0 0-60 m, LOD1 beyond, the Low row of the budget table).
## Dusk rows (R0 (d), lamp budget): the B2 bridge at dusk with a light at every mk_light_* marker (24, as the #44
## dusk shots) on raw pieces and on merged chunks, against merged chunks + road_lamp_pool.gd (4 / 8 / 12 pool lights
## plus glow quads). Also reports the most lights touching one merged chunk (Compatibility drops lights past 8).
## Prints R0_BENCH {...}.
const Show = preload("res://raid/tests/road_kit_showcase.gd")
const Batch = preload("res://raid/scripts/road_batch.gd")
const LampPool = preload("res://raid/scripts/road_lamp_pool.gd")
var world: Node3D
var sun: DirectionalLight3D
var sky: ProceduralSkyMaterial
var cam: Camera3D
var ground: MeshInstance3D
var out_dir := ""

func _initialize():
	call_deferred("run")

func env_i(k: String, d: int) -> int:
	return int(OS.get_environment(k)) if OS.get_environment(k) != "" else d

func setup(w: int, h: int) -> void:
	root.size = Vector2i(w, h); DisplayServer.window_set_size(Vector2i(w, h))
	world = Node3D.new(); root.add_child(world)
	var env := Environment.new()
	sky = ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("5d8fc4"); sky.sky_horizon_color = Color("b9d2e6"); sky.ground_horizon_color = Color("a8b0ae"); sky.ground_bottom_color = Color("6f7774")
	var sm := Sky.new(); sm.sky_material = sky
	env.background_mode = Environment.BG_SKY; env.sky = sm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0); sun.light_energy = 1.0; sun.shadow_enabled = true
	world.add_child(sun)
	ground = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 1000); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("4a5247"); gm.roughness = 1.0; ground.material_override = gm
	ground.position = Vector3(0, -0.12, 350); world.add_child(ground)
	cam = Camera3D.new(); cam.near = 0.05; cam.far = 900; world.add_child(cam); cam.current = true

func look(eye: Vector3, at: Vector3, fov := 60.0) -> void:
	cam.fov = fov; cam.position = eye; cam.look_at(at, Vector3.UP)

func sedan(at: Vector3, yaw: float, col: Color) -> void:
	var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(1.9, 1.5, 4.6); m.mesh = b
	var mat := StandardMaterial3D.new(); mat.albedo_color = col; mat.roughness = 0.5; m.material_override = mat
	m.position = at + Vector3(0, 0.75, 0); m.rotation.y = yaw; world.add_child(m)

func person(at: Vector3) -> void:
	var m := MeshInstance3D.new(); var c := CapsuleMesh.new(); c.radius = 0.25; c.height = 1.75; m.mesh = c
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color("c9c0a8"); m.material_override = mat
	m.position = at + Vector3(0, 0.875, 0); world.add_child(m)

## Same banks and river as road_kit_capture.gd.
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

## 400 m arterial sightline (plan §7): v2 four-way at the origin, then stop line, taper, and crowned runs cycling the
## a / b / c UV phases with a crowned zebra every 12th run, 50 runs in all on the +Z arm.
static func build_sightline(holder: Node3D, lod := 0) -> Dictionary:
	var seams := []
	var jn := Show.add(holder, "v2", "city_junction_art_4way_v2", lod)
	var items := [["v2", "city_road_art_stop_8m"], ["v2", "city_road_art_taper_8m", true]]
	var phases := ["city_road_art_crown_8m", "city_road_art_crown_8m_b", "city_road_art_crown_8m_c"]
	var i := 0
	while items.size() < 50:
		items.append(["v2", "city_road_art_crown_xwalk_ramps_8m"] if items.size() % 12 == 0 else ["v2", phases[i % 3]])
		i += 1
	var arm := Show.chain(holder, jn, "snap_north", items, seams, lod)
	return {"nodes": [jn] + arm, "runs": arm.size()}

## A scene variant: its own holder with freshly built pieces, optionally merged / instanced.
func variant(scene: String, kind: String, at: Vector3) -> Dictionary:
	var h := Node3D.new(); h.position = at; world.add_child(h)
	var b: Dictionary
	var props := []
	match scene:
		"street": b = Show.build_street(h, 0)
		"bridge": b = Show.build_bridge(h, 0, true); props = b.extras
		"sightline": b = build_sightline(h, 0)
	var ranges := [60.0] if scene == "sightline" else [40.0, 90.0]
	var info := {"holder": h, "build": b, "pieces": b.nodes.size(), "kind": kind}
	match kind:
		"raw": pass
		"merged_lod0": info["batch"] = Batch.merge(h, b.nodes, {"props": props})
		"merged": info["batch"] = Batch.merge(h, b.nodes, {"props": props, "lod_ranges": ranges})
		"mergedsh": info["batch"] = Batch.merge(h, b.nodes, {"props": props, "lod_ranges": ranges, "shadow_policy": false})
		"mm": info["batch"] = Batch.instance(h, b.nodes, {"props": props, "lod_ranges": ranges})
	h.visible = false
	return info

func raw_lod(info: Dictionary, mode: String, scene: String) -> void:
	for n in (info.build.nodes as Array):
		for m in (n as Node3D).find_children("*_LOD?", "MeshInstance3D", true, false):
			(m as MeshInstance3D).visibility_range_begin = 0.0; (m as MeshInstance3D).visibility_range_end = 0.0
		if mode == "lod0": Show.set_lod(n, 0)
		elif scene == "sightline": Show.set_lod_ranges(n, 60.0, 90.0)
		else: Show.set_lod_ranges(n, 40.0, 90.0)

func median(a: Array) -> float:
	var s := a.duplicate(); s.sort(); return s[s.size() / 2]

func run() -> void:
	out_dir = OS.get_environment("R0_OUT")
	if out_dir == "": out_dir = "/tmp/r0_caps"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var mode := OS.get_environment("R0_MODE") if OS.get_environment("R0_MODE") != "" else "bench"
	if mode == "bench": setup(1280, 720)
	else: setup(960, 600)
	var t0 := Time.get_ticks_msec()
	var v := {}
	var bo := Vector3(500, 0, 0)
	for k in ["raw", "merged_lod0", "merged", "mergedsh", "mm"]:
		v["street_" + k] = variant("street", k, Vector3.ZERO)
		v["bridge_" + k] = variant("bridge", k, bo)
	for k in ["raw", "merged", "mergedsh", "mm"]:
		v["sightline_" + k] = variant("sightline", k, Vector3(-500, 0, 0))
	var build_ms := Time.get_ticks_msec() - t0
	bank_ground(v.bridge_raw.build, bo)
	for i in 3: sedan(Vector3(2.75, 0, 17.0 + i * 25.0), 0.0, Color("8a3a36"))
	if mode == "views": await views(v)
	else: await bench(v, build_ms)
	if mode == "views": await dusk_views(v)
	elif OS.get_environment("R0_DUSK") != "0": await dusk_bench(v)
	quit(0)

func show_only(v: Dictionary, key: String) -> void:
	for k in v: (v[k].holder as Node3D).visible = k == key

func bench(v: Dictionary, build_ms: int) -> void:
	var z0: float = (v.bridge_raw.build.decks[0] as Node3D).position.z
	var cams := {
		"street": [Vector3(0, 1.62, 4), Vector3(0, 1.0, 60), 70.0],
		"bridge": [Vector3(500, 1.62, z0 - 30.0), Vector3(500, 2.2, z0 + 40.0), 70.0],
		"sightline": [Vector3(-500, 1.62, 4), Vector3(-500, 1.0, 60), 70.0],
		"empty": [Vector3(0, 1.62, 4), Vector3(0, 1.0, 60), 70.0],
	}
	# [row, variant key or "", raw lod mode]
	var rows := [["empty", "", ""]]
	for s in ["street", "bridge"]:
		rows.append_array([[s + "_raw_lod0", s + "_raw", "lod0"], [s + "_raw_ranges", s + "_raw", "ranges"],
			[s + "_merged_lod0", s + "_merged_lod0", ""], [s + "_merged_ranges", s + "_merged", ""],
			[s + "_mergedsh_ranges", s + "_mergedsh", ""], [s + "_mm_ranges", s + "_mm", ""]])
	rows.append_array([["sightline_raw_ranges", "sightline_raw", "ranges"], ["sightline_merged_ranges", "sightline_merged", ""],
		["sightline_mergedsh_ranges", "sightline_mergedsh", ""], ["sightline_mm_ranges", "sightline_mm", ""]])
	var res := {}
	for r in rows: res[r[0]] = {"ms": [], "draw_calls": 0, "primitives": 0, "objects": 0}
	var frames := env_i("R0_FRAMES", 40)
	for round in env_i("R0_ROUNDS", 3):
		for r in rows:
			show_only(v, r[1])
			if r[2] != "": raw_lod(v[r[1]], r[2], String(r[1]).get_slice("_", 0))
			var c: Array = cams[String(r[0]).get_slice("_", 0)]
			look(c[0], c[1], c[2])
			for i in 6: await process_frame
			var t := Time.get_ticks_usec()
			for i in frames: await process_frame
			res[r[0]].ms.append((Time.get_ticks_usec() - t) / 1000.0 / frames)
			res[r[0]].draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			res[r[0]].primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			res[r[0]].objects = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	for k in res:
		res[k]["ms_median"] = snappedf(median(res[k].ms), 0.01)
		res[k].ms = (res[k].ms as Array).map(func(x): return snappedf(x, 0.01))
	var merges := {}
	for k in v:
		if v[k].has("batch"):
			var m: Dictionary = v[k]["batch"]
			merges[k] = {"pieces": v[k].pieces, "surfaces_before": m.get("surfaces_before", -1), "surfaces_after": m.get("surfaces_after", -1),
				"chunks": (m.get("chunks", m.get("instances", [])) as Array).size(), "no_shadow_surfaces": m.get("no_shadow_surfaces", 0), "tris": m.get("tris", {})}
		else: merges[k] = {"pieces": v[k].pieces}
	print("R0_BENCH ", JSON.stringify({"frames": frames, "res": "1280x720", "build_ms_all_variants": build_ms,
		"sightline_runs": v.sightline_raw.build.runs, "variants": merges, "results": res}))

func shoot(name: String) -> void:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("R0 shot ", name)

## Before / after: the #44 review cameras, raw pieces (LOD ranges) vs merged chunks with the shadow budget.
func views(v: Dictionary) -> void:
	person(Vector3(4.5, 0.15, 27.0)); person(Vector3(-4.5, 0.15, 33.0))
	sedan(Vector3(-2.75, 0, 45.0), PI, Color("33527a")); sedan(Vector3(6.25, 0, 60.0), 0.0, Color("c9c0a8"))
	var o := Vector3(500, 0, 0)
	var z0: float = (v.bridge_raw.build.decks[0] as Node3D).position.z
	var zc := z0 + 24.0
	var pd: Node3D = v.bridge_raw.build.decks[3]
	var shots := {
		"street": [["street_aerial", Vector3(0, 90, -45), Vector3(0, 0, 38), 50.0], ["street_eye_north", Vector3(0, 1.62, 4), Vector3(0, 1.0, 40), 70.0],
			["street_eye_crossing", Vector3(5.0, 1.62, 26.0), Vector3(-2.0, 0.5, 40), 65.0], ["street_junction_eye", Vector3(-14, 1.62, -10), Vector3(0, 0.2, 0), 70.0],
			["street_junction_high", Vector3(0, 14, -8), Vector3(0, 0, 14), 55.0]],
		"bridge": [["bridge_aerial", o + Vector3(70, 30, zc - 40), o + Vector3(0, 2, zc), 50.0], ["bridge_side", o + Vector3(45, 3.0, zc), o + Vector3(0, 3.0, zc), 55.0],
			["bridge_approach_eye", o + Vector3(0, 1.62, z0 - 30.0), o + Vector3(0, 2.2, z0 + 20.0), 70.0], ["bridge_deck_eye", o + Vector3(-5.0, 1.62, z0 + 14.0), o + Vector3(-1.0, 1.5, z0 + 40.0), 70.0],
			["bridge_police_block", o + pd.position + Vector3(7.0, 3.4, -9.0), o + pd.position + Vector3(-2.0, 0.6, 5.0), 60.0],
			["bridge_under", o + Vector3(14, -6.0, z0 + 20.0), o + Vector3(0, -2.0, z0 + 30.0), 65.0]],
		"sightline": [["sightline_eye", Vector3(-500, 1.62, 4), Vector3(-500, 1.0, 60), 70.0], ["sightline_high", Vector3(-500, 25, -20), Vector3(-500, 0, 150), 55.0]],
	}
	for s in shots:
		for kind in ["raw", "merged"]:
			show_only(v, "%s_%s" % [s, kind])
			if kind == "raw": raw_lod(v[s + "_raw"], "ranges", s)
			for sh in shots[s]:
				look(sh[1], sh[2], sh[3]); await shoot("%s__%s" % [sh[0], kind])

func dusk_env() -> void:
	sun.rotation_degrees = Vector3(-9, -60, 0); sun.light_energy = 0.55; sun.light_color = Color("ffb78a")
	sky.sky_top_color = Color("1d2a44"); sky.sky_horizon_color = Color("c98a6a"); sky.ground_horizon_color = Color("5a4a46"); sky.ground_bottom_color = Color("1a1d22")
	(world.get_child(0) as WorldEnvironment).environment.ambient_light_energy = 0.3

## Every mk_light_* of a bridge variant as a plain unshadowed light (the #44 dusk shots), parented to its holder.
func all_lights(info: Dictionary) -> Array:
	var out := []
	for n in (info.build.nodes as Array):
		for mk in (n as Node3D).find_children("mk_light_*", "Node3D", true, false):
			var l := OmniLight3D.new(); l.omni_range = 12.0; l.light_energy = 2.6; l.light_color = Color("ffd9a8"); l.shadow_enabled = false
			(info.holder as Node3D).add_child(l); l.global_position = (mk as Node3D).global_position; l.visible = false
			out.append(l)
	return out

func max_touch(chunks: Array, lights: Array) -> int:
	var best := 0
	for c in chunks:
		var box: AABB = (c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb()
		var n := 0
		for l in lights:
			var p: Vector3 = (l as OmniLight3D).global_position
			var q := Vector3(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y), clampf(p.z, box.position.z, box.end.z))
			if (l as OmniLight3D).visible and q.distance_to(p) < (l as OmniLight3D).omni_range: n += 1
		best = maxi(best, n)
	return best

func dusk_setup(v: Dictionary) -> Dictionary:
	dusk_env()
	var d := {"raw_lights": all_lights(v.bridge_raw), "merged_lights": all_lights(v.bridge_merged), "pools": {}}
	for t in ["low", "medium", "high"]:
		var pool = LampPool.new(t)
		(v.bridge_merged.holder as Node3D).add_child(pool)
		pool.register_markers(v.bridge_merged.holder, 0.0)
		var boxes := []
		for c in (v.bridge_merged["batch"].chunks as Array):
			if String(c.name).contains("_lod0"):
				boxes.append((c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb())
		pool.register_chunks(boxes)
		pool.visible = false
		d.pools[t] = pool
	return d

func dusk_bench(v: Dictionary) -> void:
	var d := dusk_setup(v)
	var z0: float = (v.bridge_raw.build.decks[0] as Node3D).position.z
	var o := Vector3(500, 0, 0)
	var eye := o + Vector3(0, 1.62, z0 - 20.0)
	var rows := ["dusk_bridge_raw_nolights", "dusk_bridge_raw_all24", "dusk_bridge_merged_nolights", "dusk_bridge_merged_all24",
		"dusk_bridge_merged_pool_low", "dusk_bridge_merged_pool_medium", "dusk_bridge_merged_pool_high"]
	var res := {}
	for r in rows: res[r] = {"ms": [], "draw_calls": 0, "primitives": 0, "lights_on": 0, "max_lights_per_chunk": 0}
	var frames := env_i("R0_FRAMES", 40)
	look(eye, o + Vector3(0, 2.4, z0 + 30.0), 70.0)
	for round in env_i("R0_ROUNDS", 3):
		for r in rows:
			var merged: bool = r.contains("merged")
			show_only(v, "bridge_merged" if merged else "bridge_raw")
			if not merged: raw_lod(v.bridge_raw, "ranges", "bridge")
			for l in d.raw_lights: l.visible = r == "dusk_bridge_raw_all24"
			for l in d.merged_lights: l.visible = r == "dusk_bridge_merged_all24"
			for t in d.pools: d.pools[t].visible = r == "dusk_bridge_merged_pool_" + t
			for t in d.pools:
				if d.pools[t].visible:
					d.pools[t]._last_daylight = -1.0
					d.pools[t].update(eye, 0.1, 30.0)
			for i in 6: await process_frame
			var t0 := Time.get_ticks_usec()
			for i in frames: await process_frame
			res[r].ms.append((Time.get_ticks_usec() - t0) / 1000.0 / frames)
			res[r].draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			res[r].primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var on := []
			if r.ends_with("all24"): on = d.raw_lights if not merged else d.merged_lights
			for t in d.pools:
				if r == "dusk_bridge_merged_pool_" + t: on = d.pools[t].lights.filter(func(l): return l.visible)
			res[r].lights_on = on.size()
			var chunks: Array = v.bridge_merged["batch"].chunks.filter(func(c): return String(c.name).contains("_lod0"))
			res[r].max_lights_per_chunk = max_touch(chunks, on) if merged else -1
			for t in d.pools:
				if r == "dusk_bridge_merged_pool_" + t: res[r]["glow_quads"] = d.pools[t].glow.multimesh.visible_instance_count
	for k in res:
		res[k]["ms_median"] = snappedf(median(res[k].ms), 0.01)
		res[k].ms = (res[k].ms as Array).map(func(x): return snappedf(x, 0.01))
	print("R0_DUSK ", JSON.stringify({"frames": frames, "res": "1280x720", "lamp_markers": d.raw_lights.size(), "results": res}))

## Dusk before / after: 24 marker lights on raw pieces vs merged chunks + the medium lamp pool (8 lights + glow quads).
func dusk_views(v: Dictionary) -> void:
	var d := dusk_setup(v)
	var z0: float = (v.bridge_raw.build.decks[0] as Node3D).position.z
	var zc := z0 + 24.0
	var o := Vector3(500, 0, 0)
	var cams := [["bridge_dusk_aerial", o + Vector3(60, 18, z0 - 30.0), o + Vector3(0, 2, zc), 55.0],
		["bridge_dusk_eye", o + Vector3(0, 1.62, z0 - 20.0), o + Vector3(0, 2.4, z0 + 30.0), 70.0]]
	for kind in ["raw", "merged"]:
		show_only(v, "bridge_" + kind)
		if kind == "raw": raw_lod(v.bridge_raw, "ranges", "bridge")
		for l in d.raw_lights: l.visible = kind == "raw"
		d.pools.medium.visible = kind == "merged"
		for c in cams:
			look(c[1], c[2], c[3])
			if kind == "merged":
				d.pools.medium._last_daylight = -1.0
				d.pools.medium.update(c[1], 0.1, 30.0)
			await shoot("%s__%s" % [c[0], kind])
