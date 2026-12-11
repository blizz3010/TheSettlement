extends RefCounted
## Player clip libraries (Artie's player_anims_gearfit p1 + p2, 24 fps, in place, 53-bone AppearanceProofRig).
## Adapted from Artie's tools/godot_check/player_anims.gd installer: puts library "player" (p1, 16 clips) and
## "player2" (p2: crouch blend-space + loot clips are used now; seating / doors / vault come in later PRs) on an
## AnimationPlayer under the third-person avatar rig, with loop flags from the events JSON (glTF has no loop flag).
const DIR := "res://raid/assets/player_anims/"
const P1_GLB := DIR + "player_anims_p1.glb"
const P1_EVENTS := DIR + "player_anims_p1_events.json"
const P2_GLB := DIR + "player_anims_p2.glb"
const P2_EVENTS := DIR + "player_anims_p2_events.json"
const LIB := "player"
const LIB2 := "player2"

static func available() -> bool:
	return ResourceLoader.exists(P1_GLB) and FileAccess.file_exists(P1_EVENTS)

static func load_events(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"clips": {}}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {"clips": {}}

static func library(glb_path: String, events: Dictionary) -> AnimationLibrary:
	var packed := load(glb_path) as PackedScene
	if packed == null: return null
	var src: Node = packed.instantiate()
	var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lib: AnimationLibrary = null
	if ap != null and ap.has_animation_library(""):
		lib = ap.get_animation_library("").duplicate(true)
	src.free()
	if lib == null: return null
	for nm in lib.get_animation_list():
		var c: Dictionary = events.get("clips", {}).get(str(nm), {})
		lib.get_animation(nm).loop_mode = Animation.LOOP_LINEAR if c.get("loop", false) else Animation.LOOP_NONE
	return lib

## The node whose child is "AppearanceProofRig" (track paths are AppearanceProofRig/Skeleton3D:<bone>).
static func rig_root(avatar_rig: Node) -> Node:
	var r := avatar_rig.find_child("AppearanceProofRig", true, false)
	return r.get_parent() if r != null else null

static func install(avatar_rig: Node3D) -> AnimationPlayer:
	if avatar_rig == null or not available(): return null
	var root := rig_root(avatar_rig)
	if root == null: return null
	var lib1 := library(P1_GLB, load_events(P1_EVENTS))
	if lib1 == null: return null
	var ap := AnimationPlayer.new()
	ap.name = "PlayerAnims"
	avatar_rig.add_child(ap)
	ap.root_node = ap.get_path_to(root)
	ap.add_animation_library(LIB, lib1)
	if ResourceLoader.exists(P2_GLB):
		var lib2 := library(P2_GLB, load_events(P2_EVENTS))
		if lib2 != null: ap.add_animation_library(LIB2, lib2)
	return ap

## Playback speed for a locomotion clip at the body's actual ground speed (gear slow-down etc.): feet stay planted.
static func speed_scale(events: Dictionary, clip: String, ground_speed: float) -> float:
	var c: Dictionary = events.get("clips", {}).get(clip, {})
	if not c.has("speed_mps_game"): return 1.0
	return clampf(ground_speed / float(c["speed_mps_game"]), 0.5, 1.5)

## Door clip for a door whose hinge is on the player's `hinge_side` ("right" / "left", seen facing the closed door); kind = "push" or "pull".
## Push + hinge right and Pull + hinge left are the originals (left hand); the other two are the *Mirror clips (right hand). Returns "" if none.
## Doors, vault and seating are wired in later PRs; the clips ride along in library "player2" so the assets stay consistent.
static func door_clip(events: Dictionary, kind: String, hinge_side: String) -> String:
	for nm in events.get("clips", {}):
		var c: Dictionary = events["clips"][nm]
		if c.get("kind", "") == "door" and c.get("door", "") == kind and c.get("hinge_side", "") == hinge_side: return str(nm)
	return ""
