# player_anims_p1

Player locomotion and interaction clips on the rig the game already uses for the third-person player avatar:
`models/Appearance-Proof.glb` (53-joint `AppearanceProofRig`), which `raid/scripts/gear_tiers/gear_avatar.gd` instances at x1.12
under `player.gd`'s `avatar` holder. No new rig. Provisional, hand-keyed procedural motion (not mocap), same as the earlier
`civilian_reaction_anims` / `rig_weapon_anims` sets.

## What the code has today (read from the repo, branch feat/cinder-roads @ f318498)
- `scripts/player.gd`: walk **4.2 m/s**, sprint **7.0 m/s**, crouched **2.0 m/s** (cap), jump `velocity.y = 6`, gravity 20 m/s^2
  (0.6 s in the air on flat ground, 0.9 m apex), accel 20 m/s^2. Crouch capsule 1.1 m, standing 1.8 m.
- `gear_avatar.gd`: no AnimationPlayer / AnimationTree. A procedural poser with states `idle`, `walk`, `sprint` (speed > 5.0),
  `crouch`, `crouch_walk`, `seated`. No code anywhere plays a player clip, so there are no expected clip names. These clips are named after
  the gear_avatar states (repo convention `<Char>_<Clip>_Provisional`, as `Staff_SubtleIdle_Provisional`).

## Files
| file | what |
|---|---|
| `player_anims_p1.glb` | clip library: `AppearanceProofRig` (53 joints) + hidden 159-vert proxy skin (`KHR_node_visibility` false) + 16 clips. Same format as `rig_weapon_anims.glb` / `civilian_reaction_anims.glb` / the repo clip GLBs |
| `player_anims_p1_events.json` | per clip: loop flag, kind, gear_avatar state, frames / length, tuned speed, stride, events (footsteps, takeoff, land, use, grab, impact) |
| `player_anims_p1_checks.json` | Blender-side checks: IK reach, seams, stance slide, skinned-body floor clearance and crouch height per clip |
| `tools/` | `build.sh` (Blender 4.2.9), `build_player_anims.py`, `post.py`, `run_godot.sh` + `godot_check/` (check, renders, **`player_anims.gd` installer**), `make_sheet.py`, `rebuild_check.sh` |
| `checks/` | `godot_anim_check.json`, Godot import / run logs, `rebuild_check.json`, originals md5 before / after |
| `previews/player_anims_p1_sheet.jpg` | 1600 x 1808 key-pose sheet, 5 poses per clip, on the real player avatar (default outfit) |

## Format
- 24 fps (the existing clips are 24 fps, so not 30), frame f at f/24 s. Loop clips also carry a frame-0 key = copy of frame N, so the wrap is an
  ordinary step (same as civilian_reaction_anims). Godot re-bakes at 30 fps on import (repo setting).
- **Root motion off, in place**, as every existing clip: `Root` never moves (its constant track is dropped on import). Move the
  CharacterBody at `speed_mps_game` and play at 1x; for other speeds set playback scale = actual / tuned (`player_anims.gd speed_scale()`).
- Track paths `AppearanceProofRig/Skeleton3D:<bone>`. On the player that resolves from `GearAvatar/AvatarRig` (checked: 0 unresolved).
- glTF has no loop flag: set `loop_mode` at runtime from the events JSON (`player_anims.gd` does it).
- Base pose = frame 1 of the repo idle `Staff_SubtleIdle_Provisional` (same rest as Appearance-Proof). One-shots start and end on it.

## Clips
| clip | gear_avatar state | frames | length | loop | tuned for | notes |
|---|---|---|---|---|---|---|
| `Player_Idle_Provisional` | idle | 96 | 4.0 s | yes | - | 2 slow breaths (chest + shoulders), light weight shift |
| `Player_IdleAlt_Provisional` | idle (variation) | 144 | 6.0 s | yes | - | deep breath, weight onto left leg, glance right; frame 1 = base, mix in now and then |
| `Player_Walk_Provisional` | walk | 15 | 0.625 s | yes | **4.2 m/s** | 4.2 m/s is a jog, so this is an easy run (flight phase); 2.63 m stride, 144 steps/min |
| `Player_Sprint_Provisional` | sprint | 14 | 0.583 s | yes | **7.0 m/s** | the "run" you asked for; 4.08 m stride, 206 steps/min, forward lean, high knees |
| `Player_Crouch_Provisional` | crouch | 96 | 4.0 s | yes | - | deep crouch, breathing, small head scan; top of head 1.057 m (fits the 1.1 m capsule) |
| `Player_CrouchWalk_Provisional` | crouch_walk | 15 | 0.625 s | yes | **2.0 m/s** | 1.25 m stride; top of head <= 1.065 m |
| `Player_JumpStart_Provisional` | jump | 8 | 0.333 s | no | v_y 6 | player.gd leaves the floor on the press frame, so no wind-up: 2-frame load, push off the balls of the feet, tuck. Ends exactly on JumpLoop frame 1 |
| `Player_JumpLoop_Provisional` | air | 12 | 0.5 s | yes | - | tucked, arms out, gentle drift |
| `Player_JumpLand_Provisional` | land | 14 | 0.583 s | no | - | touchdown on the balls of the feet, absorb (pelvis -19 cm), recover; ends on the base pose |
| `Player_InteractWaist_Provisional` | - | 26 | 1.083 s | no | - | right-palm push / press at 1.03 m height, 40 cm ahead (door bar, lever, lid). `use` event f12 |
| `Player_InteractEye_Provisional` | - | 26 | 1.083 s | no | - | index-finger press at 1.47 m (keypad, button). `use` f12 |
| `Player_Pickup_Provisional` | - | 34 | 1.417 s | no | - | squat, right hand to the floor ~37 cm ahead, grip, rise. `grab` f16 |
| `Player_HitReactFront_Provisional` | - | 20 | 0.833 s | no | - | hit from the front: jolt back, step back with the right foot, recover |
| `Player_HitReactBack_Provisional` | - | 20 | 0.833 s | no | - | hit from behind: jolt forward, step with the left foot, recover |
| `Player_DeathBackward_Provisional` | - | 40 | 1.667 s | no | - | knees buckle, sits back, falls onto the back; holds the last frame. `body_impact` f33 |
| `Player_DeathForward_Provisional` | - | 38 | 1.583 s | no | - | crumples to the knees, falls onto the chest, face turned, toes tucked; holds the last frame. `body_impact` f31 |

## Checks (numbers in `checks/godot_anim_check.json` and `player_anims_p1_checks.json`)
- **Godot 4.6.3 import: 0 errors, 0 warnings. Check run: 0 errors, 0 warnings.** The check builds the real player: `scripts/player.gd` +
  `gear_avatar.gd` (Appearance-Proof x1.12, default outfit) copied from the repo. It stops the procedural poser and plays every clip through `player_anims.gd`:
  16 clips, 53 tracks each, **0 unresolved tracks**. (The separate render run logs one xvfb "could not set V-Sync" driver warning; it is not from the assets.)
- **Loops:** first and last pose match exactly (0.0 mm) in all 7 loops. Sampled at 120 Hz across the wrap: the wrap step is 0.29 to 1.0x the
  largest step elsewhere, with 0 frozen samples.
- **Foot slide in Godot**, with the body moved at the tuned speed and world positions taken from the foot bones. A ball joint or heel point
  counts as planted while it is within 3 mm of its lowest height. Drift is the horizontal travel of a planted point within one contact:

  | clip | speed | max drift per contact | max planted-point speed |
  |---|---|---|---|
  | Walk | 4.2 m/s | 5.8 mm | 0.34 m/s |
  | Sprint | 7.0 m/s | 9.3 mm | 0.56 m/s |
  | CrouchWalk | 2.0 m/s | 9.3 mm | 0.65 m/s |

  The peak speeds are single samples at heel strike and toe-off, from the 30 fps re-bake. In Blender (exact keys), stance slide is
  <= 3.0 / 1.6 / 7.5 mm per frame (rig scale).
- **IK:** leg reach misses 0 in every clip. The pickup hand is 4.5 mm short of its floor target at the bottom of the squat. Every other arm target is reached.
- **Floor:** the skinned body (Blender, every frame) never goes below the floor by more than 2.8 mm. In the deaths the pelvis is lifted by any
  penetration as the body falls (`ground_fix_pelvis_lift_m`): DeathBackward at most 4.8 mm, DeathForward at most 6.7 cm in frames 17-21 and 25-27 (knees taking the weight). Both end 4.5 / 6.8 mm off the floor.
- **One-shots:** frame 1 = base pose and last frame = base pose exactly in Blender (0.0 mm). In Godot, sampled at 1/24 s after the 30 fps re-bake,
  they are within 0.7 to 23 mm.
- **Rebuild:** byte-identical (`checks/rebuild_check.json`, 2 fresh builds + 1 from a copy of tools/).
- **Originals untouched:** md5 of `models/Appearance-Proof.glb`, `ProvisionalStaff.glb`, `player.gd` and `gear_avatar.gd` are the same before and after (`checks/originals_md5_*.txt`).

## Hooking it up (for Gamer)
```gdscript
const PlayerAnims = preload("res://.../player_anims.gd")      # tools/godot_check/player_anims.gd
var ap := PlayerAnims.install(gear_avatar.rig, "res://.../player_anims_p1.glb", "res://.../player_anims_p1_events.json")
# library "player", loop flags set, root_node -> the node above AppearanceProofRig
```
1. In `gear_avatar.gd`, skip `apply_pose()` and keep `rig.position.y = 0` while clips drive the skeleton. `apply_pose()` resets the bones every frame,
   and the clips already keep the feet on the floor, crouch included.
2. Add an `AnimationTree` with `anim_player` = that AnimationPlayer, and the same `root_node`. Root state machine:
   - **Locomotion:** BlendSpace1D on ground speed, Idle at 0, Walk at 4.2, Sprint at 7.0 (sync on). Put a TimeScale after it set from
     `PlayerAnims.speed_scale()` when gear slows the player (walk x0.90, sprint x0.78 bands in `gear_defs.gd`).
   - **Crouch:** BlendSpace1D, Crouch at 0, CrouchWalk at 2.0. Transitions Locomotion <-> Crouch on `player.crouched`, xfade 0.2 s.
   - **Jump:** on the jump press, go to JumpStart. JumpStart -> JumpLoop at end (exact match, xfade 0). JumpLoop -> JumpLand on
     `is_on_floor()`, xfade 0.08. JumpLand -> Locomotion at end. Walking off a ledge goes straight to JumpLoop (xfade 0.15).
   - **OneShots** over the state machine: InteractWaist / InteractEye / Pickup / HitReactFront / HitReactBack, fade-in 0.1 s / out 0.15 s.
     Fire gameplay on the `use` / `grab` frame from the events JSON. For moving hits, filter the OneShot to `spine_01` and up.
   - **Death:** Transition node, no fade-out. The clip holds its last frame.
   - IdleAlt: every 8-15 s of idle, play it once inside the Idle state.
3. Footstep audio: `footstep_l` / `footstep_r` events (frame numbers per loop) match `settlement_audio.gd`-style one-shots.

## Caveats
- **No code-expected names to match.** No player clips are loaded anywhere today. Names follow the gear_avatar states (`walk`, `sprint`, `crouch`,
  `crouch_walk`). There is no separate "run": code has only walk (4.2) and sprint (7.0), so Sprint is the run, and Walk is a jog because 4.2 m/s
  is faster than people walk. A true walk (~1.5 m/s) needs a new speed in player.gd first.
- No `seated` clip (gear_avatar's procedural seated pose still works), and no vault, valve turn or loot-rummage (audit AN1 / AN3 extras).
  Those would be a p2.
- In-place only. Transitions in and out of the deaths are not root-moved: the body lies about 1.4 m behind (backward death) or in front (forward death)
  of the capsule origin.
- Arms are authored over the default outfit. Over a plate carrier (`jacket_torso` gear), gear_avatar opens the arms by 6 degrees. These clips
  do not, so the upper arms may touch the vest in idle. Not fit-checked against the gear kits.
- Forward death: while the body goes from kneeling to prone (frames 17-21 and 25-27), the pelvis is lifted by up to 6.7 cm to keep the knees out of the floor,
  so the feet hover a few cm for those frames.
- Hand-keyed provisional motion. Swap clip by clip if mocap arrives.

## Rebuild
```sh
REPO=/workspace/settlement_r1/repo sh tools/build.sh .                     # Blender 4.2.9, reads models/Appearance-Proof.glb + ProvisionalStaff.glb (read only)
sh tools/run_godot.sh . /tmp/pa_check checks check                         # Godot 4.6.3 import + clip check -> checks/
sh tools/run_godot.sh . /tmp/pa_render previews render                     # renders + previews/player_anims_p1_sheet.jpg
sh tools/rebuild_check.sh . /tmp/pa_rebuild checks/rebuild_check.json
```
