extends SceneTree
## Anims P1: Artie's player clips (player_anims_gearfit p1 + p2) on the third-person avatar through an AnimationTree.
## Headless: libraries + loop flags + 24 fps, tree states / transitions driven by fake player state (manual advance),
## procedural poser off while clips play, rig at height 0, death detaches the body from the capsule, jump stays 1.03 m.
const PlayerAnims = preload("res://raid/scripts/player_anims/player_anims.gd")
const PlayerAnimTree = preload("res://raid/scripts/player_anims/player_anim_tree.gd")
const GearAvatar = preload("res://raid/scripts/gear_tiers/gear_avatar.gd")
const RIG := "res://models/Appearance-Proof.glb"
const P1 := ["Idle", "IdleAlt", "Walk", "Sprint", "Crouch", "CrouchWalk", "JumpStart", "JumpLoop", "JumpLand",
	"InteractWaist", "InteractEye", "Pickup", "HitReactFront", "HitReactBack", "DeathBackward", "DeathForward"]
const P2_USED := ["CrouchWalkBack", "CrouchStrafeL", "CrouchStrafeR", "LootStart", "LootLoop", "LootEnd"]
var checks := 0
var failures := []
var facts := {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _init():
	run.call_deferred()

func run():
	check(PlayerAnims.available(), "p1 clip library and events are in the project")
	await check_library()
	await check_tree()
	await check_avatar()
	check_jump_height()
	print("PLAYER_ANIMS_TESTS ", JSON.stringify({"checks": checks, "failures": failures, "facts": facts}))
	quit(0 if failures.is_empty() else 1)

func new_rig() -> Node3D:
	var rig: Node3D = (load(RIG) as PackedScene).instantiate()
	root.add_child(rig)
	return rig

func check_library():
	var rig := new_rig()
	var ap := PlayerAnims.install(rig)
	check(ap != null, "Installer puts an AnimationPlayer on the avatar rig")
	if ap == null:
		rig.queue_free(); return
	var lib := ap.get_animation_library(PlayerAnims.LIB)
	var e1 := PlayerAnims.load_events(PlayerAnims.P1_EVENTS)
	var missing := []
	var bad_loop := []
	var unresolved := 0
	var root_node := ap.get_node(ap.root_node)
	for c in P1:
		var nm := "Player_%s_Provisional" % c
		if not lib.has_animation(nm):
			missing.append(nm); continue
		var a := lib.get_animation(nm)
		var want: bool = e1["clips"][nm].get("loop", false)
		if (a.loop_mode == Animation.LOOP_LINEAR) != want: bad_loop.append(nm)
		if absf(a.length - float(e1["clips"][nm]["length_s"])) > 0.05: bad_loop.append(nm + " length")
		for t in a.get_track_count():
			var path := a.track_get_path(t)
			var n := root_node.get_node_or_null(NodePath(str(path).split(":")[0]))
			var sk := n as Skeleton3D
			if sk == null or sk.find_bone(path.get_concatenated_subnames()) < 0: unresolved += 1
	check(missing.is_empty(), "All 16 p1 clips are in library 'player' (missing %s)" % [missing])
	check(bad_loop.is_empty(), "Loop flags + lengths follow the events JSON (24 fps) (%s)" % [bad_loop])
	check(unresolved == 0, "Every p1 track resolves to a bone of the avatar skeleton (%d unresolved)" % unresolved)
	facts["p1_clips"] = lib.get_animation_list().size()
	var has2 := ap.has_animation_library(PlayerAnims.LIB2)
	check(has2, "p2 library 'player2' is installed")
	if has2:
		var l2 := ap.get_animation_library(PlayerAnims.LIB2)
		var m2 := []
		for c in P2_USED:
			if not l2.has_animation("Player_%s_Provisional" % c): m2.append(c)
		check(m2.is_empty(), "p2 crouch blend-space + loot clips present (missing %s)" % [m2])
		facts["p2_clips"] = l2.get_animation_list().size()
		var e2 := PlayerAnims.load_events(PlayerAnims.P2_EVENTS)
		var doors := []
		for k in ["push", "pull"]:
			for h in ["left", "right"]:
				var dc := PlayerAnims.door_clip(e2, k, h)
				if dc == "" or not l2.has_animation(dc): doors.append(k + "/" + h)
		check(doors.is_empty(), "p2 door clips (push/pull x hinge side, mirrors) resolve via door_clip (missing %s)" % [doors])
		check(l2.has_animation("Player_VaultLow_Provisional") and l2.has_animation("Player_VaultMid_Provisional"), "p2 vault clips present (wired in a later PR)")
	rig.queue_free()
	await process_frame

func step(t, v: Vector3, crouched: bool, on_floor: bool, secs: float) -> void:
	var n := int(ceil(secs / (1.0 / 60.0)))
	for i in n:
		t.drive(v, Basis(), crouched, on_floor, 1.0 / 60.0)
		t.advance(1.0 / 60.0)

func check_tree():
	var rig := new_rig()
	var t = PlayerAnimTree.install(rig, null)
	check(t != null, "AnimationTree installs on the avatar rig")
	if t == null:
		rig.queue_free(); return
	t.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sk := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	step(t, Vector3.ZERO, false, true, 0.2)
	check(t.current_state() == "Locomotion", "Starts in Locomotion (got %s)" % t.current_state())
	var rest := sk.get_bone_pose_rotation(sk.find_bone("thigh_l"))
	step(t, Vector3(0, 0, -4.2), false, true, 0.3)
	check(is_equal_approx(float(t.get(PlayerAnimTree.P_LOCO)), 4.2), "Locomotion blend follows ground speed (4.2 = Artie's jog)")
	check(not sk.get_bone_pose_rotation(sk.find_bone("thigh_l")).is_equal_approx(rest), "Clips drive the skeleton")
	step(t, Vector3(0, 0, -7.0), false, true, 0.2)
	check(is_equal_approx(float(t.get(PlayerAnimTree.P_LOCO)), 7.0), "Sprint end of the blend space at 7.0 m/s")
	step(t, Vector3(0, 0, -3.78), false, true, 0.1)
	check(absf(float(t.get(PlayerAnimTree.P_LOCO_TS)) - 0.9) < 0.01, "Gear-slowed jog scales playback (x0.90)")
	step(t, Vector3.ZERO, true, true, 0.4)
	check(t.current_state() == "Crouch", "Crouched -> Crouch (got %s)" % t.current_state())
	step(t, Vector3(2.0, 0, 0), true, true, 0.1)
	check((t.get(PlayerAnimTree.P_CROUCH) as Vector2).is_equal_approx(Vector2(1, 0)), "Crouch 2D blend: strafe right = (1, 0)")
	step(t, Vector3(0, 0, 2.0), true, true, 0.1)
	check((t.get(PlayerAnimTree.P_CROUCH) as Vector2).is_equal_approx(Vector2(0, -1)), "Crouch 2D blend: backwards = (0, -1)")
	step(t, Vector3.ZERO, false, true, 0.4)
	check(t.current_state() == "Locomotion", "Stand up -> Locomotion (got %s)" % t.current_state())
	step(t, Vector3(0, 6, 0), false, false, 0.05)
	check(t.current_state() == "JumpStart", "Leaving the floor upwards -> JumpStart (got %s)" % t.current_state())
	step(t, Vector3(0, 1, 0), false, false, 0.45)
	check(t.current_state() == "JumpLoop", "JumpStart -> JumpLoop at end (got %s)" % t.current_state())
	step(t, Vector3.ZERO, false, true, 0.05)
	check(t.current_state() == "JumpLand", "Touch down -> JumpLand (got %s)" % t.current_state())
	step(t, Vector3.ZERO, false, true, 0.8)
	check(t.current_state() == "Locomotion", "JumpLand -> Locomotion at end (got %s)" % t.current_state())
	step(t, Vector3(0, -2, -4.2), false, false, 0.05)
	check(t.current_state() == "JumpLoop", "Walking off a ledge -> JumpLoop (got %s)" % t.current_state())
	step(t, Vector3.ZERO, false, true, 1.0)
	check(t.fire("Pickup"), "Pickup one-shot fires")
	step(t, Vector3.ZERO, false, true, 0.1)
	check(bool(t.get(PlayerAnimTree.P_SHOT_ACTIVE)), "One-shot is playing over the state machine")
	step(t, Vector3.ZERO, false, true, 1.6)
	check(not bool(t.get(PlayerAnimTree.P_SHOT_ACTIVE)), "One-shot ends on its own")
	check(not t.fire("Nope"), "Unknown one-shot is refused")
	if t.has_p2:
		check(t.begin_loot(), "Loot starts")
		step(t, Vector3.ZERO, false, true, 0.9)
		check(t.current_state() == "LootLoop", "LootStart -> LootLoop at end (got %s)" % t.current_state())
		t.end_loot()
		step(t, Vector3.ZERO, false, true, 0.2)
		check(t.current_state() == "LootEnd", "end_loot -> LootEnd (got %s)" % t.current_state())
		step(t, Vector3.ZERO, false, true, 1.0)
		check(t.current_state() == "Locomotion", "LootEnd -> Locomotion at end (got %s)" % t.current_state())
	t.play_death(true)
	step(t, Vector3(0, 0, -4.2), true, true, 2.0)
	check(t.current_state() == "DeathForward", "Death holds and ignores movement input (got %s)" % t.current_state())
	t.revive()
	step(t, Vector3.ZERO, false, true, 0.2)
	check(t.current_state() == "Locomotion", "Revive -> Locomotion")
	t.play_death(false)
	step(t, Vector3.ZERO, false, true, 0.1)
	check(t.current_state() == "DeathBackward", "Backward death state")
	rig.queue_free()
	await process_frame

func check_avatar():
	var p = load("res://scripts/player.gd").new()
	root.add_child(p)
	p.set_physics_process(false)   # the test drives the avatar itself; player.gd reads input actions the headless project lacks
	await process_frame
	p.avatar.visible = true
	var a = GearAvatar.install(p, [])
	check(a != null, "Gear avatar installs on the player")
	if a == null:
		p.queue_free(); return
	await process_frame
	check(a.anim_tree != null and a.clips_driving(), "Avatar uses the AnimationTree (procedural poser off)")
	for i in 5: await process_frame
	check(is_zero_approx(a.rig.position.y), "Rig stays at height 0 while clips play")
	a.pose_override = "crouch"
	await process_frame
	check(not a.clips_driving(), "pose_override (captures/tests) still uses the procedural poser")
	a.pose_override = ""
	await process_frame
	check(a.clips_driving(), "Clips take over again")
	var before: Vector3 = a.global_position
	check(a.play_death(true), "Death plays on the avatar")
	p.global_position += Vector3(5, 0, 0)
	await process_frame
	await process_frame
	check(a.top_level and a.global_position.distance_to(before) < 0.01, "Death detaches the body from the capsule (stays put when the capsule moves)")
	a.revive()
	await process_frame
	check(not a.top_level and a.global_position.distance_to(p.global_position + Vector3(0, 0, 0)) < 0.05, "Revive re-attaches the body to the capsule")
	GearAvatar.clips_enabled = false
	var holder = p.avatar
	var old = holder.get_node("GearAvatar"); holder.remove_child(old); old.free()
	var b = GearAvatar.install(p, [])
	await process_frame
	check(b.anim_tree == null and not b.clips_driving(), "clips_enabled = false keeps the procedural poser")
	GearAvatar.clips_enabled = true
	p.queue_free()
	await process_frame

## Jump height unchanged: v_y 6, gravity 20 -> 0.9 m ballistic + step snap; the pinned player.gd is not touched.
func check_jump_height():
	var src := FileAccess.get_file_as_string("res://scripts/player.gd")
	check(src.sha256_text() == "82ae3c68ec12757c13256d8808c53956fcb9e0fa8998e67096da022588e93db8", "player.gd untouched (r8 pin), so jump height stays 1.03 m")
