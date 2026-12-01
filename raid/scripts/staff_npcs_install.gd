extends RefCounted
## Staff NPCs (Artie's settlement_staff_npcs handoff): render-side swap at runtime, no pinned edits.
## trader_coverage.gd, trader_coverage_bundle.gd, hall_staff_coverage.gd, fishing_trader_visuals.gd,
## tailor_atelier.gd and staff_fit.gd are pinned (tools/pinned-r8-runtime.json), so:
##   * the six existing ProvisionalStaff spots keep their CoverageStudy_* actor node (every owner keeps
##     its reference: coverage / hall results, the reception weakref, the fishing controller) and get the
##     new visual swapped in with the same checks trader_coverage.gd _ready() makes (no collision, exactly
##     one AnimationPlayer with Staff_SubtleIdle_Provisional, private animation libraries) and the same
##     StaffWorkwear_* role tints (staff_role_materials.gd for Rook/West, hall_staff_coverage.gd colours);
##   * the two new spots (innkeeper behind the inn bar, guard at the Town Hall door) are attached with
##     trader_coverage.gd attach(), like every other spot.
## Each file carries _LOD0/_LOD1/_LOD2 meshes, all visible. There is no staff LOD switch in the repo, so
## only LOD0 is shown (LOD1/LOD2 hidden before the visual enters the tree); Godot's automatic mesh LOD
## (generate_lods on import) still thins LOD0 with distance.
## Installed from ship_settlement_preview.gd after P2Walls; waits until P2B has run (so the inn and its
## door kit exist) and every startup controller has settled. Runs once; world meta "staff_npcs".
## STAFF_NPCS=off skips everything (main's ProvisionalStaff stays).
const Actor = preload("res://scripts/trader_coverage.gd")
const Fit = preload("res://scripts/staff_fit.gd")
const Roles = preload("res://scripts/staff_role_materials.gd")
const Hall = preload("res://scripts/hall_staff_coverage.gd")
const P2Walls = preload("res://raid/scripts/p2_walls_fixes.gd")
const IDLE := "Staff_SubtleIdle_Provisional"
const DIR := "res://assets/staff_npcs/"
const TRADER := DIR + "staff_trader.gltf"
const TAILOR := DIR + "staff_tailor.gltf"
const INNKEEPER := DIR + "staff_innkeeper.gltf"
const CLERK := DIR + "staff_clerk.gltf"
const GUARD := DIR + "staff_guard.gltf"
const META := "staff_npcs"
const TIMEOUT_MS := 900000
## Existing spots: actor node path (from the world) -> [asset, hall tint or null]
const SWAPS := {
	"CoverageStudy_Rook": [TRADER, null],
	"CoverageStudy_West": [TRADER, null],
	"FishingTraderVisualController/FishingTraderVisuals/CoverageStudy_FishingProvisional": [TRADER, null],
	"TailorAtelier/CoverageStudy_Tailor": [TAILOR, null],
	"CoverageStudy_HallPlotProvisional": [CLERK, "#a5aa8c"],
	"CoverageStudy_HallReceptionProvisional": [CLERK, "#bca985"],
}
## New spots, world space (feet on the measured floor, yaw about +Y; the glTF faces +Z at yaw 0).
## Innkeeper: behind the inn bar (BarWorktop z 54.45..55.15, back-bar shelves at z 57.94, floor 3.40),
##   facing the stools and the entry (-Z). Attached under SettlementInnExpansion/Inn.
## Guard: Town Hall approach, 0.8 m in front of the glazed facade, right of the 4.84 m doorway
##   (threshold x -2.42..2.42), facing the plaza (+Z). Off the door line and the plaza; not a roadway.
const INNKEEPER_FEET := Vector3(-4.8, 3.40, 56.2)
const INNKEEPER_YAW := PI
const GUARD_FEET := Vector3(3.4, 0.08, -12.2)
const GUARD_YAW := 0.0
## Tailor default: STAFF_SCALE like every other staff spot (main attaches the atelier at 1.0, ~12.5% small).
const TAILOR_SCALE := Fit.STAFF_SCALE

static func enabled() -> bool:
	return OS.get_environment("STAFF_NPCS") != "off"

static func install(world: Node3D) -> void:
	if not enabled() or not is_instance_valid(world) or not world.is_inside_tree():
		return
	if world.has_meta(META) or world.has_meta("staff_npcs_pending"):
		return
	world.set_meta("staff_npcs_pending", true)
	var tree := world.get_tree()
	var state := {"cb": Callable(), "settled": 0, "activated_ms": -1}
	state.cb = func() -> void:
		if not is_instance_valid(world):
			tree.process_frame.disconnect(state.cb)
			return
		if world.get("world_activated") == true and state.activated_ms < 0:
			state.activated_ms = Time.get_ticks_msec()
		var p2b_done: bool = world.has_meta("p2b") or not P2Walls.enabled()
		var settled: bool = p2b_done and P2Walls.controllers_settled(world) if P2Walls.enabled() else world.get("world_activated") == true
		state.settled = state.settled + 1 if settled else 0
		var timed_out: bool = state.activated_ms >= 0 and Time.get_ticks_msec() - state.activated_ms > TIMEOUT_MS
		if state.settled >= 3 or timed_out:
			tree.process_frame.disconnect(state.cb)
			var r := apply(world)
			r["after_settle"] = settled
			world.remove_meta("staff_npcs_pending")
			world.set_meta(META, r)
	tree.process_frame.connect(state.cb)

## Hide every _LOD1/_LOD2 mesh (show LOD0 only).
static func show_lod0(visual: Node) -> void:
	for m in visual.find_children("*", "MeshInstance3D", true, false):
		var n := str(m.name)
		if n.ends_with("_LOD1") or n.ends_with("_LOD2"):
			m.visible = false

static func visible_lods(visual: Node) -> Array:
	var lods := {}
	for m in visual.find_children("*", "MeshInstance3D", true, false):
		if not m.visible: continue
		var n := str(m.name)
		var i := n.rfind("_LOD")
		lods[n.substr(i + 1) if i >= 0 else "none"] = true
	var out := lods.keys(); out.sort()
	return out

## Instantiate and check a staff visual the way trader_coverage.gd _ready() does. Returns null on failure.
static func prepare_visual(asset: String) -> Node3D:
	if not ResourceLoader.exists(asset): return null
	var packed := load(asset) as PackedScene
	if packed == null: return null
	var visual := packed.instantiate() as Node3D
	if visual == null: return null
	if not visual.find_children("*", "CollisionObject3D", true, false).is_empty():
		visual.free(); return null
	var players := visual.find_children("*", "AnimationPlayer", true, false)
	if players.size() != 1 or not players[0].has_animation(IDLE):
		visual.free(); return null
	show_lod0(visual)
	return visual

## Swap the visual of an existing CoverageStudy actor in place.
static func swap(actor: Node3D, asset: String, hall_tint) -> Dictionary:
	if not is_instance_valid(actor) or actor.get_script() != Actor or not is_instance_valid(actor.visual):
		return {"ok": false, "reason": "actor missing or not a coverage actor"}
	if actor.asset_path == asset:
		return {"ok": true, "already": true}
	var visual := prepare_visual(asset)
	if visual == null:
		return {"ok": false, "reason": "asset failed checks: " + asset}
	var old: Node3D = actor.visual
	var was_mode := old.process_mode
	actor.add_child(visual)
	actor.move_child(visual, old.get_index())
	var animator: AnimationPlayer = visual.find_children("*", "AnimationPlayer", true, false)[0]
	# Imported animations may be shared between instances; never mutate them (same as _ready()).
	for library_name in animator.get_animation_library_list():
		var local = animator.get_animation_library(library_name).duplicate(true)
		animator.remove_animation_library(library_name); animator.add_animation_library(library_name, local)
	var id: String = actor.actor_id
	if id in ["Rook", "West"]:
		if not Roles.apply_to(visual, id):
			actor.remove_child(visual); visual.free()
			return {"ok": false, "reason": "role tint failed"}
	elif hall_tint != null:
		var changes: Array = Hall.prepare_tint(visual, Color(hall_tint))
		if changes.is_empty():
			actor.remove_child(visual); visual.free()
			return {"ok": false, "reason": "hall tint failed"}
		for c in changes: c.mesh.set_surface_override_material(c.surface, c.replacement)
	animator.get_animation(actor.idle_name).loop_mode = Animation.LOOP_LINEAR
	animator.play(actor.idle_name); animator.advance(0.0)
	if is_instance_valid(actor.animator): actor.animator.stop()
	actor.remove_child(old); old.queue_free()
	actor.visual = visual; actor.animator = animator; actor.asset_path = asset
	visual.process_mode = was_mode
	actor._sync()
	return {"ok": true}

static func ground_ok(world: Node3D, feet: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3(0, 1.2, 0), feet - Vector3(0, 1.0, 0))
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and absf(hit.position.y - feet.y) <= 0.05 and hit.normal.y > 0.9

## New spot through trader_coverage.gd attach(); feet/yaw given in world space, converted to the parent.
static func add_post(world: Node3D, parent: Node3D, id: String, asset: String, feet: Vector3, yaw: float) -> Dictionary:
	if not is_instance_valid(parent): return {"ok": false, "reason": "parent missing for " + id}
	if not ground_ok(world, feet): return {"ok": false, "reason": "no floor under " + id}
	var inv := parent.global_transform.affine_inverse()
	var local_feet := inv * feet
	var local_yaw := yaw - parent.global_rotation.y
	var actor = Actor.attach(parent, id, asset, IDLE, local_feet, local_yaw, Fit.STAFF_SCALE)
	if not is_instance_valid(actor): return {"ok": false, "reason": "attach failed for " + id}
	show_lod0(actor.visual)
	actor.set_activation_enabled(world.get("world_activated") == true)
	var coverage = world.get_meta("bundle_coverage_result", {})
	if coverage is Dictionary and coverage.get("ok", false) and not actor in coverage.get("actors", []):
		var list: Array = coverage.get("actors", []).duplicate(); list.append(actor); coverage["actors"] = list
	return {"ok": true, "actor": actor, "feet": actor.global_position, "yaw": actor.global_rotation.y}

static func apply(world: Node3D) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var out := {"ok": true, "swapped": [], "failed": [], "posts": []}
	for path in SWAPS:
		var actor = world.get_node_or_null(path)
		var r := swap(actor, SWAPS[path][0], SWAPS[path][1])
		if r.ok: out.swapped.append(path)
		else: out.failed.append([path, r.reason]); out.ok = false
	var tailor = world.get_node_or_null("TailorAtelier/CoverageStudy_Tailor")
	if is_instance_valid(tailor): tailor.scale = Vector3.ONE * TAILOR_SCALE
	var inn = world.get_node_or_null("SettlementInnExpansion/Inn")
	for post in [[inn, "Innkeeper", INNKEEPER, INNKEEPER_FEET, INNKEEPER_YAW], [world, "Guard", GUARD, GUARD_FEET, GUARD_YAW]]:
		var r := add_post(world, post[0], post[1], post[2], post[3], post[4])
		if r.ok: out.posts.append(post[1])
		else: out.failed.append([post[1], r.reason]); out.ok = false
	out["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return out
