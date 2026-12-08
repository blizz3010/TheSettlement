# Drivable vehicles: plan for the separate PR

Status: plan only. The parked vehicles PR (`feat/vehicles-parked`) puts the pickup, the buggy and three wrecks on Relay Ridge as
static props; nothing here is built yet. The assets already follow the `city_vehicles_v2` contract (+Y up, front +Z, +X driver
side, origin on the ground at the footprint centre, metres; `<id>_wheel_*`, doors / hood / tailgate leaves with their pivots on
the hinge, `mk_*` markers).

## 1. Scope and non-goals
- In: one drivable pickup and buggy on the R1 wild roads (D2, D1, the spine, the turnaround and the bay), enter / exit, a chase and
  a hood camera, collision with the world, headlights, brake and reverse lights.
- Out (own PRs): damage and repair, fuel, loot in the cargo bed (`mk_cargo_floor`, `mk_trunk` are only reserved), NPC drivers,
  audio beyond a placeholder engine loop, wreck interaction.

## 2. Physics
- **Recommendation: a custom raycast vehicle on a `RigidBody3D`**, not `VehicleBody3D`. Reasons: `VehicleBody3D` has no
  suspension travel limit control, its friction model is hard to tune for dirt vs asphalt, and it is awkward with a terrain
  collider of 2 m triangles plus the 12% grades the roads allow. A raycast setup (4 `RayCast3D` / `PhysicsDirectSpaceState3D`
  ray queries at `mk_wheel_*`, spring + damper along the suspension axis, lateral grip from a friction curve per surface,
  engine / brake force along the wheel forward) is about 300 lines, deterministic at a fixed physics step, and testable headless.
  Keep `VehicleBody3D` as a fallback if the first prototype finds the custom grip too costly to tune.
- Body collider: the hand-off's `<id>_col` is two boxes imported as a `ConcavePolygonShape3D` (24 tris), valid only for static
  bodies. Replace it with two `BoxShape3D`s (or one `ConvexPolygonShape3D`) built from the same boxes for the `RigidBody3D`
  (`_col` AABB is the source: pickup ~1.97 x 1.87 x 5.7 m, buggy 1.95 x 1.58 x 3.55 m); centre of mass low (about 0.45 m up,
  slightly forward on the pickup).
- Wheels: pickup r 0.40, wheelbase 3.20, track 1.66; buggy r 0.36, wheelbase 2.30, track 1.60 / 1.64. Wheel nodes are the
  `<id>_wheel_fl/fr/rl/rr` leaves (origin on the axle: spin about local X, steer about Y on the front pair); the raycast origins
  are the `mk_wheel_*` markers. Visual suspension = the leaf's y; spin = accumulated rolling angle.
- Surfaces: asphalt (spine), dirt (D1 / D2, `CT_Dirt_Relay`), gravel (verges, bay), grass / terrain. Surface by a lookup on the
  road mask the road code already has (`Wild.clearance_grid`-style 1 m grid; the road centreline + width per road), not by
  material name. Grip and rolling resistance per surface in one table.
- Ground contact reality check: the roads are visual only (draped meshes 0.06 to 0.11 m over the terrain; ruts and berms are
  +-0.1 m). Physics sees the terrain triangles. Either accept that (the ruts are cosmetic, as for the player today) or add a
  thin collider strip per road chunk; the first is the plan, the second is a follow-up if the ride feels wrong on the D2 ruts.
- The cattle grid and the culvert-free road need no extra colliders (the grid is flush within 3 cm; the bars are cosmetic).

## 3. Enter / exit
- Pickup: `mk_door_fl_interact` / `mk_door_fr_interact` (prompt volume, ~0.9 m sphere), `mk_door_*_hinge` and `door_fl/fr` leaves
  (hinge at the front edge, about Y, open outward: left door toward +X, right toward -X, ~65 deg), `mk_door_*_exit` for the
  ground placement. Seats: `mk_driver_seat` (+X side), `mk_passenger_seat_1`.
- Buggy (no doors): `mk_mount_l/r_interact` for the prompt, `mk_mount_l/r` the step-over point (animate the player capsule
  over the side bar), `mk_mount_l/r_exit` ground exit, `mk_grab_l/r` hand IK targets on the cage.
- Flow: interact -> lock player input, tween the player (or its proxy) along door / mount -> seat marker, parent it to the
  vehicle (collision layers off for the player capsule while seated) -> vehicle input on. Exit reverses to the `_exit` marker
  and checks the spot is clear (a short capsule cast; fall back to the other side, then to the roof marker).
- The parked prop of this PR is replaced, not duplicated: the drivable scene is spawned at the site transform
  (`RoadVehicles.place`) and the static root + merged chunks of that site are removed (they carry `meta("site")` for this).
  Wrecks stay static.

## 4. Camera
- Chase: `mk_cam_chase` (pickup 2.4 m up, 5.5 m back) with spring-arm collision against the world layer and speed-based FOV;
  hood: `mk_cam_hood`; the roof marker `mk_roof` for a free look orbit. Camera follows yaw smoothed, not roll.
- First person seat view reuses the player camera parented to `mk_driver_seat`.

## 5. Collision and interaction with the world
- Layers: vehicle body on its own layer, mask = world + props + other vehicles; player capsule ignores it while seated.
- Static roadside props are visual only today (no colliders in `Roadside`): rails, signs and delineators need simple colliders
  (box per rail module / post) or the car drives through them. Add them with the colliders the pieces already carry (`_col`) at
  placement time, behind a flag, as part of this PR (they are static, ~600 shapes in total; merge per 32 m chunk if the broadphase
  cost shows).
- Parked wrecks and the parked vehicles remain `StaticBody3D` with the hand-off's 2-box colliders (already built here).
- Roads: the D2 grade is <= 9.9%, D1 <= 9.3%, fillets R >= 12 m; the pickup turns inside that (target turning circle 11 m, so the
  24 m turnaround pad works); check the T, Y and the 8 m paved-to-dirt transition for bottoming out (wheel travel 0.25 m).
- Lights: brake / reverse leaves (`*_brake_lights_LOD#`, `*_reverse_lights_LOD#`; materials `VEH_Brake`, `VEH_Reverse` ship off,
  extras `emission_on_rgb`, `emission_energy_on`): switch the material emission, never mutate the shared material (duplicate it per
  vehicle). Headlights always emissive; add `SpotLight3D`s at `mk_headlight_l/r` (pickup's right lamp is cracked: dimmer / off).
- LOD: drive LOD0 / LOD1 / LOD2 with the same visibility ranges (25 / 60 m); leaves are separate nodes (wheels, doors, hood,
  tailgate) so the drivable scene keeps all of them, unlike the merged parked chunks.

## 6. Networking
- Raid is single-player today; no netcode is planned in this PR. Keep the vehicle state in one small serialisable dictionary
  (transform, linear / angular velocity, steer, throttle, brake, gear, seat occupancy) and the simulation on a fixed step with no
  frame-time input, so a later host-authoritative setup only has to replicate that state. Do not add any sync code now.

## 7. Tests (headless, in the suite)
1. `test_vehicle_assets`: both scenes expose the markers the controller reads (4 wheels, seats, door / mount markers, cam
   markers, lights) with the documented positions; wheel leaves are centred on their axle; box collider swap matches the `_col` AABB.
2. `test_vehicle_physics`: drop on flat ground -> settles with 4 wheels in contact, body height within 2 cm of the rest height;
   straight-line acceleration to a target speed on asphalt vs dirt (dirt slower); braking distance; a 9% grade climb and hold on
   the brake; steer circle radius within 10% of the design value; no NaN over 10 s of random input (fixed seed).
3. `test_vehicle_enter_exit`: interact from each marker puts the player in the seat, input routes to the vehicle, exit lands on
   a clear spot, blocked exit falls back, the parked-prop root is removed and no collider is left behind.
4. `test_vehicle_roads`: drive the D2 from the turnaround to the T and the D1 to the bay with a scripted driver; max body
   tilt, no stuck > 3 s, no fall-through, cattle grid and Y crossed.
5. `test_vehicle_camera`: chase camera never inside world geometry on the route; FOV at speed.
6. Bench (manual): CPU ms per frame with a driving vehicle vs the parked one (the merged parked chunks cost less than the live
   leaf meshes; this PR's numbers are the baseline), physics step cost per vehicle.

## 8. Order of work
1. Controller prototype + collider swap + wheels (assets test, physics test).  2. Surfaces and the road lookup.  3. Enter / exit
   and camera.  4. Lights and audio placeholder.  5. Rail / sign colliders.  6. Route test, bench, docs.  Each is a small commit
   on one branch; the PR stays review-only like the road PRs.
