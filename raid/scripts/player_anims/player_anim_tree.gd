extends AnimationTree
## Player AnimationTree (anims P1). Built in code on top of PlayerAnims (p1 + p2 libraries) and driven from the
## pinned player.gd's own state (velocity, crouched, is_on_floor); player.gd itself is not edited (r8 pin).
## Root blend tree:  sm (StateMachine) -> oneshot.in, shot_anim -> oneshot.shot, oneshot -> output.
## sm states:
##   Locomotion  BlendTree: BlendSpace1D on ground speed (Idle 0, Walk 4.2 = Artie's jog, Sprint 7.0, sync) -> TimeScale
##   Crouch      BlendSpace2D on player-local velocity / 2.0 (Crouch 0,0; CrouchWalk 0,1; p2 CrouchWalkBack 0,-1;
##               CrouchStrafeL -1,0; CrouchStrafeR 1,0). Falls back to a 1D-style 2-point space without p2.
##   JumpStart -> JumpLoop (at end, xfade 0) -> JumpLand (on floor, xfade 0.08) -> Locomotion (at end)
##   LootStart -> LootLoop (at end, xfade 0) -> LootEnd -> Locomotion (p2)
##   DeathBackward / DeathForward  entered with start() (no fade), no way out but revive(); clip holds its last frame.
## OneShot: InteractWaist / InteractEye / Pickup / HitReactFront / HitReactBack / IdleAlt, fade in 0.1 s / out 0.15 s.
const PlayerAnims = preload("res://raid/scripts/player_anims/player_anims.gd")
const L1 := "player/"
const L2 := "player2/"
const WALK_SPEED := 4.2
const SPRINT_SPEED := 7.0
const CROUCH_SPEED := 2.0
const ONESHOTS := ["InteractWaist", "InteractEye", "Pickup", "HitReactFront", "HitReactBack", "IdleAlt"]
const P_LOCO := "parameters/sm/Locomotion/bs/blend_position"
const P_LOCO_TS := "parameters/sm/Locomotion/ts/scale"
const P_CROUCH := "parameters/sm/Crouch/blend_position"
const P_SHOT := "parameters/oneshot/request"
const P_SHOT_ACTIVE := "parameters/oneshot/active"
var player: Node
var events1: Dictionary = {}
var events2: Dictionary = {}
var has_p2 := false
var dead := false
var looting := false
var shot_anim: AnimationNodeAnimation
var _idle_time := 0.0
var _idle_alt_at := 10.0
var _rng := RandomNumberGenerator.new()

static func clip(name: String) -> String:
	return L1 + "Player_%s_Provisional" % name

static func clip2(name: String) -> String:
	return L2 + "Player_%s_Provisional" % name

static func _anim(path: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = path
	return a

static func _tr(xfade: float, mode := AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE,
		advance := AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED) -> AnimationNodeStateMachineTransition:
	var t := AnimationNodeStateMachineTransition.new()
	t.xfade_time = xfade
	t.switch_mode = mode
	t.advance_mode = advance
	return t

## Installs AnimationPlayer + this tree under the avatar rig. Returns null when the clips are not in the project.
static func install(avatar_rig: Node3D, p: Node):
	var ap := PlayerAnims.install(avatar_rig)
	if ap == null: return null
	var t = load("res://raid/scripts/player_anims/player_anim_tree.gd").new()
	t.name = "PlayerAnimTree"
	t.player = p
	avatar_rig.add_child(t)
	t.anim_player = t.get_path_to(ap)
	t.root_node = t.get_path_to(ap.get_node(ap.root_node))   # same root as the AnimationPlayer
	t.setup(ap)
	return t

func setup(ap: AnimationPlayer) -> void:
	_rng.seed = 5113
	events1 = PlayerAnims.load_events(PlayerAnims.P1_EVENTS)
	events2 = PlayerAnims.load_events(PlayerAnims.P2_EVENTS)
	has_p2 = ap.has_animation_library(PlayerAnims.LIB2)
	tree_root = build_root(has_p2)
	shot_anim = (tree_root as AnimationNodeBlendTree).get_node("shot_anim") as AnimationNodeAnimation
	active = true
	_idle_alt_at = _rng.randf_range(8.0, 15.0)

static func build_root(p2: bool) -> AnimationNodeBlendTree:
	var sm := AnimationNodeStateMachine.new()
	# Locomotion
	var loco := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0; bs.max_space = SPRINT_SPEED; bs.sync = true
	bs.add_blend_point(_anim(clip("Idle")), 0.0)
	bs.add_blend_point(_anim(clip("Walk")), WALK_SPEED)
	bs.add_blend_point(_anim(clip("Sprint")), SPRINT_SPEED)
	loco.add_node("bs", bs, Vector2(0, 0))
	loco.add_node("ts", AnimationNodeTimeScale.new(), Vector2(200, 0))
	loco.connect_node("ts", 0, "bs")
	loco.connect_node("output", 0, "ts")
	sm.add_node("Locomotion", loco, Vector2(0, 0))
	# Crouch (p2 completes the 2D space)
	var cs := AnimationNodeBlendSpace2D.new()
	cs.min_space = Vector2(-1, -1); cs.max_space = Vector2(1, 1); cs.sync = true
	cs.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	cs.add_blend_point(_anim(clip("Crouch")), Vector2(0, 0))
	cs.add_blend_point(_anim(clip("CrouchWalk")), Vector2(0, 1))
	if p2:
		cs.add_blend_point(_anim(clip2("CrouchWalkBack")), Vector2(0, -1))
		cs.add_blend_point(_anim(clip2("CrouchStrafeL")), Vector2(-1, 0))
		cs.add_blend_point(_anim(clip2("CrouchStrafeR")), Vector2(1, 0))
	else:
		cs.add_blend_point(_anim(clip("Crouch")), Vector2(0, -1))
		cs.add_blend_point(_anim(clip("Crouch")), Vector2(1, 0))
	sm.add_node("Crouch", cs, Vector2(0, 200))
	for n in ["JumpStart", "JumpLoop", "JumpLand", "DeathBackward", "DeathForward"]:
		sm.add_node(n, _anim(clip(n)))
	var AT_END := AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	var AUTO := AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition("Start", "Locomotion", _tr(0.0, AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, AUTO))
	sm.add_transition("Locomotion", "Crouch", _tr(0.2))
	sm.add_transition("Crouch", "Locomotion", _tr(0.2))
	for from in ["Locomotion", "Crouch"]:
		sm.add_transition(from, "JumpStart", _tr(0.05))
		sm.add_transition(from, "JumpLoop", _tr(0.15))   # walked off a ledge
	sm.add_transition("JumpStart", "JumpLoop", _tr(0.0, AT_END, AUTO))
	sm.add_transition("JumpStart", "JumpLand", _tr(0.08))   # short hop: landed before JumpStart ended
	sm.add_transition("JumpLoop", "JumpLand", _tr(0.08))
	sm.add_transition("JumpLand", "Locomotion", _tr(0.1, AT_END, AUTO))
	sm.add_transition("JumpLand", "Crouch", _tr(0.15))
	sm.add_transition("JumpLand", "JumpStart", _tr(0.05))   # bunny hop
	if p2:
		for n in ["LootStart", "LootLoop", "LootEnd"]:
			sm.add_node(n, _anim(clip2(n)))
		for from in ["Locomotion", "Crouch"]:
			sm.add_transition(from, "LootStart", _tr(0.2))
		sm.add_transition("LootStart", "LootLoop", _tr(0.0, AT_END, AUTO))
		sm.add_transition("LootStart", "LootEnd", _tr(0.15))
		sm.add_transition("LootLoop", "LootEnd", _tr(0.1))
		sm.add_transition("LootEnd", "Locomotion", _tr(0.2, AT_END, AUTO))
	var root := AnimationNodeBlendTree.new()
	root.add_node("sm", sm, Vector2(0, 0))
	root.add_node("shot_anim", _anim(clip("InteractWaist")), Vector2(0, 200))
	var os := AnimationNodeOneShot.new()
	os.fadein_time = 0.1; os.fadeout_time = 0.15
	root.add_node("oneshot", os, Vector2(250, 0))
	root.connect_node("oneshot", 0, "sm")
	root.connect_node("oneshot", 1, "shot_anim")
	root.connect_node("output", 0, "oneshot")
	return root

func playback() -> AnimationNodeStateMachinePlayback:
	return get("parameters/sm/playback")

func current_state() -> String:
	var pb := playback()
	return str(pb.get_current_node()) if pb != null else ""

## One-shot over the state machine (interactions, pickup, hit reacts, IdleAlt). Returns false for unknown names / dead.
func fire(name: String) -> bool:
	if dead or not name in ONESHOTS: return false
	shot_anim.animation = clip(name)
	set(P_SHOT, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true

func begin_loot() -> bool:
	if dead or not has_p2: return false
	looting = true
	playback().travel("LootStart")
	return true

func end_loot() -> void:
	if not looting: return
	looting = false
	playback().travel("LootEnd")

## Death plays in place; the caller (gear_avatar.gd) detaches the body from the capsule. No fade-out, no way back but revive().
func play_death(forward: bool) -> void:
	dead = true
	looting = false
	set(P_SHOT, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	playback().start("DeathForward" if forward else "DeathBackward")

func revive() -> void:
	dead = false
	playback().start("Locomotion")

## Per-frame drive from the player body. Values passed in explicitly so headless tests can drive it without physics.
func drive(velocity: Vector3, basis_y: Basis, crouched: bool, on_floor: bool, delta: float) -> void:
	if dead: return
	var pb := playback()
	if pb == null: return
	var cur := str(pb.get_current_node())
	var ground := Vector2(velocity.x, velocity.z).length()
	set(P_LOCO, minf(ground, SPRINT_SPEED))
	# Gear slows the jog (x0.90 band): scale Walk playback by actual / tuned speed so the feet stay planted.
	# Between jog and sprint the 1D space blends Walk and Sprint (sync on).
	var ts := 1.0
	if ground > WALK_SPEED * 0.5 and ground < WALK_SPEED * 0.98:
		ts = PlayerAnims.speed_scale(events1, "Player_Walk_Provisional", ground)
	set(P_LOCO_TS, ts)
	var local := basis_y.inverse() * velocity
	set(P_CROUCH, Vector2(clampf(local.x / CROUCH_SPEED, -1, 1), clampf(-local.z / CROUCH_SPEED, -1, 1)))
	if not on_floor:
		if cur != "JumpStart" and cur != "JumpLoop":
			looting = false
			pb.travel("JumpStart" if velocity.y > 1.0 else "JumpLoop")
		_idle_time = 0.0
		return
	if cur == "JumpStart" or cur == "JumpLoop":
		pb.travel("JumpLand")
		return
	if looting or cur.begins_with("Loot"):
		return
	if crouched:
		if cur != "Crouch": pb.travel("Crouch")
	elif cur == "Crouch":
		pb.travel("Locomotion")
	# IdleAlt every 8-15 s of standing idle.
	if cur == "Locomotion" and not crouched and ground < 0.3 and not bool(get(P_SHOT_ACTIVE)):
		_idle_time += delta
		if _idle_time >= _idle_alt_at:
			_idle_time = 0.0
			_idle_alt_at = _rng.randf_range(8.0, 15.0)
			fire("IdleAlt")
	else:
		_idle_time = 0.0

func drive_from_player(delta: float) -> void:
	if player == null or not is_instance_valid(player): return
	var v: Vector3 = player.get("velocity") if player.get("velocity") != null else Vector3.ZERO
	var b: Basis = Basis(Vector3.UP, player.rotation.y) if player is Node3D else Basis()
	var floor_ok: bool = player.is_on_floor() if player.has_method("is_on_floor") else true
	drive(v, b, player.get("crouched") == true, floor_ok, delta)
