extends Node
## Manual rendered capture for item 12 medium/low upgrades (not in the suite). Real play flow
## (play_title -> ship settlement), waits for every startup swap, then:
##  I12_MODE=survey  JSON dump of visible primitive meshes under each target (I12_OUT/survey_<tag>.json)
##  I12_MODE=shots   (default) framed + eye-level JPEG (q88) per target, frame time per view
## Env: I12_OUT=<abs dir>, I12_TAG=before|after, I12_VIEWS=<abs json> (fixed cameras, same file for
## before and after), I12_ONLY=a,b (subset). llvmpipe timings are relative only (~9 s/frame here).
## XDG_DATA_HOME=/tmp/x xvfb-run -a -s "-screen 0 1440x900x24" godot --rendering-driver opengl3 --path . res://raid/tests/item12_capture.tscn
var out := ""
var tag := "after"
var world

const TARGETS := {
	"cooking_prep": ["WestCookingDressing/CookingPrepV095", 60.0],
	"inn": ["SettlementInnExpansion/Inn", 200.0],
	"inn_lakeside": ["InnLakesideV088", 10.0],
	"inn_lakeside_facade": ["InnLakesideV088/LakesideFacade", 10.0],
	"tailor_atelier": ["TailorAtelier", 60.0],
	"dan_stand": ["MarketExpansion/DanStand", 200.0],
	"atlas_stand": ["MarketExpansion/AtlasStand", -60.0],
	"psy_stand": ["MarketExpansion/PsyStand", -80.0],
	"fishing_trader": ["FishingTraderVisualController/FishingTraderVisuals", 20.0],
	"hall_lantern_mounts": ["TownHallLanternMounts", 30.0],
}

func _ready():
	get_tree().create_timer(3000).timeout.connect(func(): print("I12_CAP watchdog"); get_tree().quit(3))
	call_deferred("run")

func log_(s: String): print("I12_CAP ", s, "  t=", Time.get_ticks_msec() / 1000)

func shot(name: String):
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8); img.save_jpg(out.path_join(tag + "_" + name + ".jpg"), 0.88)
	print("I12_SHOT ", tag + "_" + name)

func frame_ms(frames: int) -> float:
	var t := Time.get_ticks_usec()
	for i in frames: await get_tree().process_frame
	return snappedf((Time.get_ticks_usec() - t) / 1000.0 / frames, 0.01)

func seed_settler():
	var Session = load("res://scripts/character_profiles/title_session.gd")
	var Rules = load("res://scripts/character_profiles/experimental_rules.gd")
	var session = Session.new(); session.rules = Rules.data()
	var state = session.inspect()
	if state.screen == "create":
		session.create_character("slot_1", {"name":"Settler","cheek":0.0,"hair":"hair_short02_v1","brows":"brow_009_v1","eyes":"eye_brown_v1","hair_tint":"natural"}, {"str":7,"int":7,"dex":7}, [], state.bytes, false)
		session.cancel()

func run():
	tag = OS.get_environment("I12_TAG").strip_edges() if OS.get_environment("I12_TAG").strip_edges() != "" else "after"
	out = OS.get_environment("I12_OUT").strip_edges()
	if out.is_empty(): out = ProjectSettings.globalize_path("res://raid/screenshots/item12_medium")
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().root.size = Vector2i(1440, 900)
	DisplayServer.window_set_size(Vector2i(1440, 900))
	seed_settler()
	var title = (load("res://raid/play_title.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(title); get_tree().current_scene = title
	for i in 10: await get_tree().process_frame
	title.play_button.pressed.emit()
	for i in 10: await get_tree().process_frame
	title.character_panel.cards["slot_1"].pressed.emit()
	for i in 10: await get_tree().process_frame
	title.character_panel.enter_button.pressed.emit()
	var deadline := Time.get_ticks_msec() + 1500000
	while true:
		var sc = get_tree().current_scene
		if sc != null and sc.get("world_activated") == true and sc.get("world_initialized") == true: break
		if Time.get_ticks_msec() > deadline: log_("BREAK world did not activate"); get_tree().quit(1); return
		await get_tree().process_frame
	world = get_tree().current_scene
	var has_i12 := ResourceLoader.exists("res://raid/scripts/item12/item12_medium.gd") and OS.get_environment("ITEM12_MEDIUM") != "off"
	var settle := Time.get_ticks_msec() + 900000
	while Time.get_ticks_msec() < settle:
		if world.has_meta("staff_npcs") and (world.has_meta("item12_medium") or not has_i12): break
		await get_tree().process_frame
	log_("staff " + str(world.has_meta("staff_npcs")) + " item12_medium " + str(world.get_meta("item12_medium", "n/a")))
	for i in 30: await get_tree().process_frame
	world.player.enabled = false
	for child in world.get_children():
		if child is CanvasLayer: child.visible = false
	var mode := OS.get_environment("I12_MODE")
	if mode == "survey" or mode == "both":
		survey()
		if mode == "survey": get_tree().quit(); return
	await shots()
	get_tree().quit()

func tris_of(m: MeshInstance3D) -> int:
	var t := 0
	for s in m.mesh.get_surface_count():
		var a = m.mesh.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t

func mat_info(m: MeshInstance3D) -> Dictionary:
	var mat: Material = m.material_override
	if mat == null and m.mesh.get_surface_count() > 0: mat = m.get_active_material(0)
	if mat is StandardMaterial3D:
		var s := mat as StandardMaterial3D
		return {"albedo": s.albedo_color.to_html(), "met": snappedf(s.metallic, 0.01), "rough": snappedf(s.roughness, 0.01), "tex": s.albedo_texture != null, "nrm": s.normal_enabled, "emit": s.emission_enabled}
	return {"class": mat.get_class() if mat else "none"}

func survey():
	var res := {}
	for id in TARGETS:
		var root = world.get_node_or_null(TARGETS[id][0])
		if root == null: res[id] = "missing"; continue
		var rows := []; var meshes := 0; var prims := 0; var tris := 0
		for m in root.find_children("*", "MeshInstance3D", true, false):
			if not m.is_visible_in_tree() or m.mesh == null: continue
			meshes += 1; tris += tris_of(m)
			if m.mesh is PrimitiveMesh:
				prims += 1
				var b: AABB = m.global_transform * m.get_aabb()
				rows.append({"path": str(root.get_path_to(m)), "mesh": m.mesh.get_class(), "aabb": [b.position, b.size], "scale": m.global_transform.basis.get_scale(), "mat": mat_info(m), "script": str(m.get_parent().get_script().resource_path) if m.get_parent().get_script() else ""})
		res[id] = {"meshes": meshes, "prims": prims, "tris": tris, "rows": rows}
	var rocks := []
	for mmi in world.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.is_visible_in_tree() and mmi.multimesh and mmi.multimesh.mesh:
			var n: String = mmi.name
			if n.contains("rock") or n.contains("Rock"): rocks.append([str(world.get_path_to(mmi)), mmi.multimesh.instance_count, mmi.multimesh.mesh.get_faces().size() / 3])
	res["rock_batches"] = rocks
	var f := FileAccess.open(out.path_join("survey_" + tag + ".json"), FileAccess.WRITE); f.store_string(JSON.stringify(res, " ")); f.close()
	for id in res: if res[id] is Dictionary: log_("SURVEY %s meshes=%d prims=%d tris=%d" % [id, res[id].meshes, res[id].prims, res[id].tris])

func aabb_of(n: Node3D) -> AABB:
	var box := AABB(); var first := true
	for m in n.find_children("*", "VisualInstance3D", true, false) + ([n] if n is VisualInstance3D else []):
		if not m.is_visible_in_tree() or m is Light3D: continue
		var b: AABB = m.global_transform * m.get_aabb()
		if first: box = b; first = false
		else: box = box.merge(b)
	return box

func shots():
	# Fixed hand-picked views (I12_VIEWS json: name -> [camera, look-at, time it?]) so before/after match.
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("I12_VIEWS").strip_edges()))
	var cam := Camera3D.new(); cam.fov = 55; cam.near = 0.05; cam.far = 800; world.add_child(cam)
	var timing := {}
	var only := OS.get_environment("I12_ONLY").strip_edges()
	for id in views:
		if only != "" and not (id in only.split(",")): continue
		var p: Array = views[id]
		cam.global_position = Vector3(p[0][0], p[0][1], p[0][2]); cam.current = true
		cam.look_at(Vector3(p[1][0], p[1][1], p[1][2]))
		await shot(id)
		if p[2]:
			var runs := []
			for r in 3: runs.append(await frame_ms(6))
			runs.sort()
			timing[id] = {"median_ms": runs[1], "runs": runs, "draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "prims": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
			log_("TIMING %s %s" % [id, JSON.stringify(timing[id])])
	var tf := FileAccess.open(out.path_join("timing_" + tag + ".json"), FileAccess.WRITE); tf.store_string(JSON.stringify(timing, " ")); tf.close()
