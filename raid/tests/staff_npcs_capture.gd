extends Node
## Manual rendered capture for the staff NPC swap (not in the suite). Real play flow, then:
##  STAFF_MODE=survey  dumps inn / hall / path geometry (spot picking)
##  STAFF_MODE=shots   (default) one JPEG (q88) per staff spot + close-ups + frame time/draw calls
## XDG_DATA_HOME=/tmp/x xvfb-run -a -s "-screen 0 1440x900x24" godot --rendering-driver opengl3 --path . res://raid/tests/staff_npcs_capture.tscn
## Env STAFF_OUT=<abs dir> (default raid/screenshots/staff_npcs), STAFF_TAG=before|after (file prefix).
## llvmpipe timings: relative only.
var out := ""
var tag := "after"
var world

const SPOTS := {
	"Rook": "CoverageStudy_Rook", "West": "CoverageStudy_West",
	"HallReception": "CoverageStudy_HallReceptionProvisional", "HallPlot": "CoverageStudy_HallPlotProvisional",
	"Tailor": "CoverageStudy_Tailor", "FishingTrader": "CoverageStudy_FishingProvisional",
	"Innkeeper": "CoverageStudy_Innkeeper", "Guard": "CoverageStudy_Guard",
}

func _ready():
	get_tree().create_timer(2400).timeout.connect(func(): print("STAFF_CAP watchdog"); get_tree().quit(3))
	call_deferred("run")

func log_(s: String): print("STAFF_CAP ", s, "  t=", Time.get_ticks_msec() / 1000)

func shot(name: String):
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8); img.save_jpg(out.path_join(tag + "_" + name + ".jpg"), 0.88)
	print("STAFF_SHOT ", tag + "_" + name)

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
		var r = session.create_character("slot_1", {"name":"Settler","cheek":0.0,"hair":"hair_short02_v1","brows":"brow_009_v1","eyes":"eye_brown_v1","hair_tint":"natural"}, {"str":7,"int":7,"dex":7}, [], state.bytes, false)
		session.cancel()

func hide_ui():
	for child in world.get_children():
		if child is CanvasLayer: child.visible = false

func run():
	tag = OS.get_environment("STAFF_TAG").strip_edges() if OS.get_environment("STAFF_TAG").strip_edges() != "" else "after"
	out = OS.get_environment("STAFF_OUT").strip_edges()
	if out.is_empty(): out = ProjectSettings.globalize_path("res://raid/screenshots/staff_npcs")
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
	# Same scene state before/after: wait for P2B (and, on this branch, the staff swap) to finish.
	var settle := Time.get_ticks_msec() + 900000
	while Time.get_ticks_msec() < settle:
		if world.has_meta("p2b") and (world.has_meta("staff_npcs") or not ResourceLoader.exists("res://raid/scripts/staff_npcs_install.gd") or OS.get_environment("STAFF_NPCS") == "off"): break
		await get_tree().process_frame
	log_("p2b " + str(world.has_meta("p2b")) + " staff_npcs " + str(world.get_meta("staff_npcs", "n/a")))
	for i in 30: await get_tree().process_frame
	world.player.enabled = false
	hide_ui()
	if OS.get_environment("STAFF_MODE") == "survey":
		survey(); await survey_views(); get_tree().quit(); return
	await shots()
	get_tree().quit()

func aabb_of(n: Node3D) -> AABB:
	var box := AABB(); var first := true
	for m in n.find_children("*", "VisualInstance3D", true, false) + ([n] if n is VisualInstance3D else []):
		if not m.is_visible_in_tree(): continue
		var b: AABB = m.global_transform * m.get_aabb()
		if first: box = b; first = false
		else: box = box.merge(b)
	return box

func survey():
	var info := {"player": world.player.global_position, "top": []}
	for c in world.get_children():
		if c is Node3D: info.top.append([str(c.name), str(aabb_of(c))])
	var inn = world.get_node_or_null("SettlementInnExpansion")
	var rows := []
	if inn:
		for m in inn.find_children("*", "Node3D", true, false):
			if m is VisualInstance3D or m is CollisionObject3D:
				var b: AABB = m.global_transform * m.get_aabb() if m is VisualInstance3D else AABB(m.global_position, Vector3.ZERO)
				rows.append([str(inn.get_path_to(m)), str(b)])
	info["inn"] = rows
	for c in world.get_children():
		if str(c.name).begins_with("CoverageStudy_"): info[str(c.name)] = [c.global_position, c.global_rotation.y, c.scale.x]
	for c in world.find_children("CoverageStudy_*", "Node3D", true, false):
		info[str(world.get_path_to(c))] = [c.global_position, c.global_rotation.y, c.global_transform.basis.get_scale().x]
	print("STAFF_SURVEY ", JSON.stringify(info))

func cam_at(cam: Camera3D, target: Vector3, from: Vector3):
	cam.global_position = from; cam.look_at(target); cam.current = true

func actor(id: String) -> Node3D:
	var list = world.find_children(SPOTS[id], "Node3D", true, false)
	return list[0] if list.size() else null

func shots():
	var cam := Camera3D.new(); cam.fov = 50; cam.near = 0.05; world.add_child(cam)
	var info := {}
	for id in SPOTS:
		var a := actor(id)
		var feet: Vector3; var yaw := 0.0
		if a == null:
			# Before (main): new spots have no actor; frame the same place from the after-side table.
			var spot = NEW_SPOTS.get(id)
			if spot == null: info[id] = "missing"; continue
			feet = spot[0]; yaw = spot[1]
		else:
			feet = a.global_position; yaw = a.global_rotation.y
		var front := Vector3(sin(yaw), 0, cos(yaw))   # glTF +Z front
		var side := Vector3(front.z, 0, -front.x)
		cam_at(cam, feet + Vector3(0, 1.05, 0), feet + front * 3.6 + side * 1.4 + Vector3(0, 1.6, 0))
		await shot("spot_%s" % id)
		info[id] = {"feet": feet, "yaw": yaw, "present": a != null, "draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
		if a != null and id in ["Rook", "Innkeeper", "Guard", "HallPlot", "Tailor"]:
			cam.fov = 30
			cam_at(cam, feet + Vector3(0, 1.55 * a.scale.y / 1.143, 0), feet + front * 1.6 + side * 0.5 + Vector3(0, 1.6 * a.scale.y / 1.143, 0))
			await shot("closeup_%s" % id)
			cam.fov = 50
	# Frame time: the game's own third-person camera at spawn, plus a fixed overview of the hall/market.
	var views := {"overview": [Vector3(2, 9, 8), Vector3(0, 1, -18)]}
	for v in views:
		cam_at(cam, views[v][1], views[v][0])
		for i in 20: await get_tree().process_frame
		var runs := []
		for r in 3: runs.append(await frame_ms(40))
		runs.sort()
		info["frame_" + v] = {"ms_median": runs[1], "runs": runs, "draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
		await shot("view_" + v)
	print("STAFF_CAP_INFO ", JSON.stringify(info))

## Before (main has no actor there): frame the same place. Mirrors staff_npcs_install.gd.
const NEW_SPOTS := {"Innkeeper": [Vector3(-4.8, 3.40, 56.2), PI], "Guard": [Vector3(3.4, 0.08, -12.2), 0.0]}

func ground(x: float, z: float, top: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, top - 8.0, z))
	var hit = world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): return {}
	return {"y": hit.position.y, "n": hit.normal, "by": str(hit.collider.get_path()) if hit.collider else ""}

func region(box: AABB) -> Array:
	var rows := []
	for m in world.find_children("*", "VisualInstance3D", true, false):
		if not m.is_visible_in_tree() or m is Light3D: continue
		var b: AABB = m.global_transform * m.get_aabb()
		if b.size.length() > 30.0: continue
		if b.intersects(box): rows.append([str(world.get_path_to(m)), str(b)])
	return rows

func survey_views():
	var probes := {}
	for p in [[-4.8, 56.0, 4.6], [-4.8, 56.6, 4.6], [-3.5, 56.2, 4.6], [-6.0, 56.2, 4.6], [3.4, -12.4, 2.0], [-3.4, -12.4, 2.0], [3.8, -11.8, 2.0], [4.2, -12.6, 2.0], [-4.2, -12.6, 2.0], [0.0, -12.0, 2.0]]:
		probes[str(p)] = ground(p[0], p[1], p[2])
	print("STAFF_PROBES ", JSON.stringify(probes))
	print("STAFF_REGION_HALLFRONT ", JSON.stringify(region(AABB(Vector3(-9, 0.05, -15.5), Vector3(18, 2.5, 8)))))
	print("STAFF_REGION_BAR ", JSON.stringify(region(AABB(Vector3(-7.6, 3.45, 54.0), Vector3(5.4, 1.6, 4.2)))))
	var cam := Camera3D.new(); cam.near = 0.05; world.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 22
	cam_at(cam, Vector3(0, 0, -11), Vector3(0, 40, -10.999))
	await shot("survey_hallfront_top")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE; cam.fov = 60
	cam_at(cam, Vector3(0, 1.2, -13.5), Vector3(0.5, 3.2, -1.0))
	await shot("survey_hallfront_persp")
	cam_at(cam, Vector3(-4.8, 4.2, 56.4), Vector3(-1.0, 5.4, 49.0))
	await shot("survey_bar_persp")
	var roof = world.get_node_or_null("SettlementInnExpansion/Inn/RoofRemovableForCutaway")
	if roof: roof.visible = false
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 18
	for n in world.get_node("SettlementInnExpansion/Inn").find_children("*", "VisualInstance3D", true, false):
		var b: AABB = n.global_transform * n.get_aabb()
		if b.position.y > 6.3: n.visible = false
	cam_at(cam, Vector3(0, 3.4, 52.5), Vector3(0, 40, 52.501))
	await shot("survey_inn_top")
