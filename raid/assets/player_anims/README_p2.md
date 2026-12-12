# player_anims_p2

Animation batch 2 for the player avatar rig (`models/Appearance-Proof.glb`, 53 joints, x1.12 in `gear_avatar.gd`). The format,
GLB layout and check pipeline are the same as `player_anims_p1` (p1 is untouched). 17 clips, 24 fps, in place (root motion off),
named `Player_<Clip>_Provisional`. Hand-keyed provisional motion.

## Files
| Path | What |
|---|---|
| `player_anims_p2.glb` | 17 clips on the 53-joint rig + default outfit (same layout as p1, KHR_node_visibility) |
| `player_anims_p2_events.json` | per-clip frames, loop, speed / turn rate, events, vault travel per frame, door leaf angle per frame, seat / door / crate geometry |
| `player_anims_p2_checks.json` | Blender-side checks (contacts, penetration, chains, slide) |
| `checks/` | `godot_anim_check.json`, `godot_import.log`, `godot_run_check.log`, `godot_import_fps.txt`, render logs, `rebuild_check.json`, `originals_md5_before/after.txt` |
| `previews/player_anims_p2_sheet.jpg` | 1600 x 2029 key-pose sheet, rendered in Godot 4.6.3 on the player avatar (props are schematic) |
| `tools/` | `build.sh` (Blender 4.2.9 headless), `build_player_anims_p2.py`, `post.py`, `rebuild_check.sh`, `run_godot.sh`, `make_sheet.py`, `godot_check/` (installer `player_anims_p2.gd`, check script) |

## Clip table
Frames are 1-based at 24 fps. Speeds are game metres. Loops: frame 1 = last key (seamless; glTF has no loop flag, set `LOOP_LINEAR` for loop = yes).

| Clip | Frames (s) | Loop | Speed / rate | Travel | Events (frame) |
|---|---|---|---|---|---|
| SitDown | 40 (1.67) | no | - | none; root = seat origin, starts standing 0.51 m ahead, 0.52 m below | step_l 12, step_r 19, seat_contact 33, seated 40 |
| SeatedIdle | 96 (4.0) | yes | - | none (bench, root = seat origin) | - |
| StandUp | 36 (1.5) | no | - | none; root = exit point on floor, seat origin 0.51 m behind, 0.52 m up | lift_off_seat 15, step_l 29, step_r 36 |
| SeatedIdleVehicle | 96 (4.0) | yes | - | none (root = vehicle_seating `mk_driver_seat`) | - |
| VaultLow (0.5-0.8 m, authored 0.65) | 28 (1.17) | no | - | fwd 1.972 m, up peak 0.65 m (table in events) | footstep_l 6, takeoff 9, hand_plant_l 11, hand_release_l 16, land_r 19, footstep_l 24 |
| VaultMid (0.9-1.2 m, authored 1.05) | 34 (1.42) | no | - | fwd 1.569 m, up peak 1.05 m (table in events) | footstep_l 7, hand_plant_l/r 9, takeoff 12, foot_on_top_r 16, hand_release_l/r 16, land_l 26, footstep_r 31 |
| LootStart | 16 (0.67) | no | - | none | hands_in 16 |
| LootLoop | 48 (2.0) | yes | - | none | rummage_a 1, lift_item 33 |
| LootEnd | 18 (0.75) | no | - | none | item_taken 4, hands_out 10 |
| SearchGround | 48 (2.0) | yes | - | none | rummage_a 1, lift_item 32 |
| DoorOpenPush | 30 (1.25) | no | - | none (leaf 0 -> 90 deg, table in events) | hand_on_handle 11, unlatch 13, release 20 |
| DoorOpenPull | 34 (1.42) | no | - | none (leaf 0 -> 90 deg, table in events) | hand_on_handle 12, unlatch 14, release 24 |
| CrouchStrafeL | 10 (0.42) | yes | 2.0 m/s, dir (-1,0,0) | move capsule | footstep_l 1, footstep_r 6 |
| CrouchStrafeR | 10 (0.42) | yes | 2.0 m/s, dir (+1,0,0) | move capsule | footstep_l 1, footstep_r 6 |
| CrouchWalkBack | 13 (0.54) | yes | 2.0 m/s, dir (0,0,+1) | move capsule | footstep_l 1, footstep_r 7 |
| CrouchTurnL | 24 (1.0) | yes | +90 deg/s | none | footstep_l 1, footstep_r 13 |
| CrouchTurnR | 24 (1.0) | yes | -90 deg/s | none | footstep_r 1, footstep_l 13 |

p1 supplies Crouch (idle) and CrouchWalk (2.0 m/s forward), which complete the crouch blend space.

## Conventions
- **Player frame:** CharacterBody3D basis, -Z forward, +X right. `*_rfu_m` vectors are [right, up, forward] metres at the clip root.
- **Base pose:** frame 1 of Staff_SubtleIdle (= p1 base). One-shots start and end on it unless the events say otherwise.
- **Seats:** `seat_interaction.gd` teleports the player root to the seat origin on `try_begin_sit` and to the exit point on `try_stand_from_seat`.
  SitDown and SeatedIdle are authored at the seat origin (bench top 2 cm below it); StandUp at the exit point (0.51 m ahead, on the floor).
  So SitDown can start right after the teleport with no pop, and StandUp starts right after the exit teleport.
  The vehicle idle sits at the `vehicle_seating` driver anchor (0.44 m seat, hip 0.17 m above the heels, hands on `mk_hand_wheel_l/r`)
  and chains with `Veh_Car_DriverEnter/Exit_Provisional` (frame 1 = DriverSit frame 1, checked 0.0 m).
- **Vaults:** root motion off. Each frame f place the capsule at `start + basis * Vector3(0, up_m[f], -forward_m[f])` from
  `travel_per_frame_m` (cumulative from frame 1; last frame up 0, forward = `end_root_forward_m`). Start with the near face of the obstacle
  `start_near_face_ahead_m` ahead (Low 0.8 m, Mid 0.6 m). Obstacle depth 0.4 m. Hand plants in `hand_plant_rfu_m`. Disable the capsule's collision
  with the obstacle (or shrink it) during the clip. For heights other than the authored one, scale the up column by height / authored height.
- **Doors (hinge side):** described from the player standing facing the closed door.
  - **Push:** hinge on the player's **right**, leaf swings **away**, left hand on the handle. Stand at `stand_in_door_frame_m`.
  - **Pull:** hinge on the player's **left**, player on the latch side outside the swing arc, leaf swings **toward** the player, left hand.
  - `hinge_rfu_m` / `handle_rfu_m` give the hinge and handle relative to the clip root; `door_leaf_open_deg_per_frame` drives the leaf
    (push releases at 20 deg, pull at 30 deg, then the door's own tween finishes to 90). Matches `door_geometry.gd` (90 deg swing,
    handle 1.30 m up, 0.85 m from the hinge). For the opposite hinge side, mirror the clip (not supplied).
  - Inn doors (`inn_door_install.gd`) open automatically by proximity, so they get no clip.
- **Loot crate:** rim 0.8 m, front face 0.3 m ahead, back 0.7 m, width 0.6 m.

## AnimationTree wiring
```gdscript
const P1 = preload("res://.../player_anims.gd")       # p1 installer
const P2 = preload("res://.../player_anims_p2.gd")    # tools/godot_check/player_anims_p2.gd
var ap := P1.install(gear_avatar.rig, "res://.../player_anims_p1.glb", "res://.../player_anims_p1_events.json")   # library "player"
P2.install(gear_avatar.rig, "res://.../player_anims_p2.glb", "res://.../player_anims_p2_events.json")             # library "player_p2", same AnimationPlayer
```
Import both GLBs with `animation/fps = 24` (repo default 30 resamples). Clips are referenced as `player_p2/Player_<Clip>_Provisional`.
Root state machine (adds to p1's):
- **Crouch:** replace p1's BlendSpace1D with a **BlendSpace2D** on the player-local velocity / 2.0 (x = right, y = forward):
  Crouch (0,0), CrouchWalk (0,1), CrouchWalkBack (0,-1), CrouchStrafeL (-1,0), CrouchStrafeR (1,0), sync on, blend mode interpolated.
  Diagonals blend. (Smoke-tested in Godot: built, evaluated at 6 points incl. (0.7,0.7), 0 errors.)
- **CrouchTurn:** when crouched, ground speed < 0.2 and |yaw rate| > ~20 deg/s, go to CrouchTurnL (yaw increasing) or CrouchTurnR, xfade 0.2 s,
  TimeScale = |yaw rate| / 90. Back to Crouch when the yaw rate drops.
- **Seated:** on `try_begin_sit` -> SitDown -> (at end, xfade 0) SeatedIdle. On `try_stand_from_seat` -> StandUp -> Locomotion (at end, xfade 0.15).
  Vehicle: DriverEnter -> SeatedIdleVehicle -> DriverExit.
- **Vault:** VaultLow for obstacles 0.5-0.8 m, VaultMid for 0.9-1.2 m. Drive the capsule from the travel table (`P2.vault_travel(events, clip, t)`
  returns the Vector3 in player basis). Ends on the base pose -> Locomotion, xfade 0.1.
- **Loot:** LootStart -> (at end, xfade 0) LootLoop (loop until done) -> LootEnd -> Locomotion. Fire pickup on `item_taken`.
- **SearchGround:** from Crouch, xfade 0.25 s in and out (it starts lower than Crouch).
- **Doors:** play DoorOpenPush/Pull as a state (not a filtered OneShot; legs step). Call the door's open on `unlatch`; drive or start the leaf
  from `door_leaf_open_deg_per_frame` (`P2.door_leaf_deg(events, clip, t)`). Ends on the base pose.
- Events as method-call times: `P2.event_times(events, clip)` returns {name: seconds}.
- As in p1, skip `apply_pose()` in `gear_avatar.gd` while clips drive the skeleton.

## Checks (Godot 4.6.3, 24 fps import, real player scene)
- Import: 0 errors, 0 warnings. Run: 0 errors, 0 warnings. 17 clips played with p1's library on the same AnimationPlayer; 0 unresolved tracks;
  every length = frames / 24.
- **Loops seamless:** first key vs last key 0.0 m on all 9 loops. Seam step / largest other step 0.02-0.93 (no pop).
- **Foot slide** (240 Hz, feet in contact, capsule moved at the tuned speed / turn rate):

  | Clip | Peak slip | Max drift per contact |
  |---|---|---|
  | CrouchStrafeL / R (2.0 m/s) | 0.32 / 0.23 m/s | 1.0 / 0.9 cm |
  | CrouchWalkBack (2.0 m/s) | 0.12 m/s | 1.1 cm |
  | CrouchTurnL / R (90 deg/s) | 0.35 / 0.32 m/s | 0.5 cm |

  For comparison, p1 CrouchWalk: 0.65 m/s, 0.9 cm.
- **Chains:** LootStart last -> LootLoop 0.3 mm; LootEnd first <- LootLoop 0.5 mm; SitDown last -> SeatedIdle 0.4 mm; StandUp first vs SeatedIdle (seat offset) 0.4 mm;
  SitDown first vs base (offset) 4.7 mm.
- **Base pose:** one-shot first / last frames vs p1 Idle 4.7 mm (Godot's import keyframe optimizer; exact in the GLB).
- **Vaults:** palm drift while planted Low 3.9 cm, Mid 3.0 cm; palm height at plant Low 0.73 m (box 0.65), Mid 1.09 m (box 1.05);
  world max joint step at 240 Hz Low 7.7 cm, Mid 10.2 cm.
- **Doors:** palm to handle at `hand_on_handle` push 3.9 cm, pull 5.9 cm (intended: palm 3-5 cm off the leaf face so the fingers clear it).
- **Blender side** (`player_anims_p2_checks.json`): seat penetration 0.2 mm; crate fingers 8.9 mm; door contacts 7-11 mm; strafe feet 9.9 cm apart.
- **Rebuild:** byte-identical (sha256 of GLB, events, checks; 2 fresh builds + 1 from a copy of tools/) - `checks/rebuild_check.json`.
- **Originals unchanged:** md5 of the repo inputs (rig, ProvisionalStaff, player.gd, gear_avatar.gd, seat_interaction.gd, door_geometry.gd,
  inn_door_install.gd) and the vehicle_seating hand-off are the same before and after; p1 folder unchanged.

## Caveats
- **Vault contacts are approximate:** the trailing thigh brushes the box edge by up to 3 cm, thumbs about 1 cm into the top, planted palms drift
  3-4 cm, and a hand can sit up to 4 cm off its plant point. The fast leg swing moves the knee / ball up to ~0.45 rig units in one frame.
- No vault / climb code exists in `player.gd` (only a 0.32 m step-up and the jump), so obstacle heights come from the brief and detection is up to code.
- Doors: one hinge side each (push right, pull left), left hand only. No mirrored variants. Palm stops 4-6 cm from the handle centre on purpose.
- No player driving code in the repo; the vehicle idle follows the vehicle_seating hand-off only.
- Base-pose comparisons in Godot show 4.7 mm from the import optimizer.
- Sheet props (bench, box, crate, door, seat) are schematic. The render run logs 1 V-Sync warning from the headless xvfb driver (render mode only; the check run is clean).
- Arms are authored over the default outfit (not fit-checked against gear kits), as in p1.

## Rebuild
```sh
sh tools/build.sh <out_dir>                                   # REPO=/workspace/settlement_r1/repo by default, Blender 4.2.9
sh tools/rebuild_check.sh . /tmp/p2_rebuild checks/rebuild_check.json
sh tools/run_godot.sh . /tmp/p2_gd checks check                # Godot 4.6.3 check
sh tools/run_godot.sh . /tmp/p2_gd_r /tmp/p2_r render          # sheet -> copy player_anims_p2_sheet.jpg to previews/
```

## Progress log (America/New_York)
- 2026-12-10 13:40 EST - Step 1 done: read the repo (branch feat/cinder-thin @ 5a1ac9d, read only). Findings:
  - `player.gd`: no vault / climb / mantle code. Only a 0.32 m auto step-up and the jump (v 6 m/s, g 20 -> 0.9 m apex). Vault heights come from the brief.
  - Seats: `seat_interaction.gd` benches, `seat_local_origin` (0, 0.52, -0.14); `try_begin_sit` teleports the player root to that point
    (seat top 0.50 m, so root = 2 cm above the slats); `try_stand_from_seat` teleports to the first clear exit (nearest front exit 0.51 m ahead, on the floor).
  - `gear_avatar.gd` seated pose: pelvis 0.09 m above the root, shins hanging (implies a ~0.42 m seat; feet float on the 0.52 m bench).
  - Vehicles: no player driving code in the repo. `vehicle_seating` hand-off (same rig) uses a sedan driver anchor 0.44 m up with feet at 0.268 m
    (hip 0.17 m above the heels): a different height, so a vehicle-seat idle is added, chained to `Veh_Car_DriverEnter/Exit`.
  - Doors: player-built doors (`door_geometry.gd`, toggled by `settlement.gd toggle_aimed_door`, swing 90 deg about a hinge at x -0.5, leaf toward +Z,
    handle plates at x +0.35, y 1.30 on both faces). Inn doors (`inn_door_install.gd`) open by proximity, outward, with no player input.
  - Turning: `player.gd` turns the body directly from the mouse, so turn-in-place clips are useful.
- 2026-12-10 13:54 EST - Step 2 done: 17 clips built and tuned in Blender (`tools/build.sh`), per-clip checks in `player_anims_p2_checks.json`.
  Vaults use a time warp (more frames for the crossing), monotone-cubic pelvis travel and a knee-continuity limit (60 deg/frame);
  doors approach the handle along the leaf normal; the pull hand is carried back to the hanging pose by its IK target.
- 2026-12-10 14:02 EST - Step 3 done: final build into this folder; byte-identical rebuild (3/3); Godot check 0/0 errors/warnings, 0 unresolved;
  sheet rendered (`previews/player_anims_p2_sheet.jpg`, 1600 x 2029); originals and p1 unchanged.
- 2026-12-10 14:06 EST - Step 4 done: README completed (clip table, conventions, wiring, checks, caveats); scratch deleted.
