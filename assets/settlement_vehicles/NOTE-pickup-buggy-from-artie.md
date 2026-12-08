# Note for Gamer: settlement_pickup + settlement_buggy

These follow the same contract as `city_vehicles_v2`, so the existing vehicle import path should take them unchanged.

- **Frame:** +Y up, front +Z, driver side +X (the vehicle's left), origin on the ground at the footprint centre. Scale is metres.
  - The pickup is about 5.7 m long (5.9 m with the hitch), 1.97 m wide and 1.87 m to the roof.
  - The buggy is 3.55 × 1.95 × 1.58 m to the cage.
- **Wheels:** `<id>_wheel_fl/fr/rl/rr_LOD#`. The origin is at the axle centre; spin about local X and steer about Y (front only). `mk_wheel_*` sits on the same points.
  - Pickup: r 0.40, wheelbase 3.20, track 1.66.
  - Buggy: r 0.36, wheelbase 2.30, track 1.60 front / 1.64 rear.
- **Pickup moving parts:**
  - Doors `door_fl/fr` hinge at their front edge about Y and open outward, so rotate toward +X on the left door and -X on the right.
  - The hood hinges at its rear edge about X.
  - The tailgate hinges at its bottom edge about X and drops about 90°.
  - Each part has `mk_*_hinge`, `_interact` and `_exit` (doors), `mk_hood`, `mk_tailgate_hinge`, `mk_trunk` and `mk_cargo_floor`.
- **Buggy (no doors):** you get in over the side bar. Use `mk_mount_l/r_interact` for the prompt, `mk_mount_l/r` for the step-over point, `mk_mount_l/r_exit` for the ground point, and `mk_grab_l/r` for the hand IK on the cage.
- **Seats:** `mk_driver_seat` (+X side) and `mk_passenger_seat_1`.
- **Lights:**
  - `VEH_Brake` and `VEH_Reverse` ship OFF. Set the emission from the material extras `emission_on_rgb` / `emission_energy_on` when braking or reversing (leaf nodes `*_brake_lights_LOD#` / `*_reverse_lights_LOD#`).
  - The headlights are always emissive. The pickup's right headlamp (`mk_headlight_r`) is cracked, so only drive a light from it if you want it on anyway.
- **Collider:** `<id>_col` is 2 boxes (24 tris). It imports as a hidden StaticBody3D (ConcavePolygonShape3D). Swap it for a convex or box shape if you use a VehicleBody3D.
- **LODs:** use `_LOD0/1/2` with visibility ranges as for the city vehicles. Roughly: LOD1 from about 25 m, LOD2 from about 60 m.
- **Textures:**
  - Each GLB embeds its own copy of the shared atlas (about 4 MB each).
  - To share it in Godot, set the import option to extract materials and textures (or point both at `textures/sv_atlas_*.jpg`). Both use the single material `SV_Atlas` plus the flat lamp/glass materials.
- **Static parts:** the spare tyre, engine, steering wheel, suspension arms and coil-overs are static. Only the leaves listed above have their own pivots.
- **Reference:** `previews/relay_ridge_sheet.jpg` shows scale against the 1.75 m adult proxy on the R1 dirt (main @8f34ea9).
