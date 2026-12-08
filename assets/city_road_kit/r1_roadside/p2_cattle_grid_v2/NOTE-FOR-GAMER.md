# Note for Gamer — cattle grid v2 (D2)

1. Use `r1_cattle_grid_6m4` on D2: origin at the start of the 4 m run (z = 0), x = 0 on the road centreline, +Z along the road. `snap_centre` (0,0,2) is the grid centre; `snap_start` / `snap_end` chain along the road like the P2 grid. Grid body 6.4 m (concrete side beams ±3.2), bars span 6.0 m = D2 packed earth, wing fences at ±4.0 = corridor edge.
2. Modular alternative: `wing_l` + 3 × `r1_cattle_grid_mod_2m` + `wing_r`. Module ends: `snap_mod_left` (−1,0,0) / `snap_mod_right` (+1,0,0). Put each next module's origin on the previous `snap_mod_right` (centres at −2, 0, +2). Wing origin on the outer module's outer snap (`snap_grid` of the wing points back at the grid). Other road widths: n × 2 m modules + 2 wings.
3. Height: y = 0 of the piece is the road reference (`mesh_height + DIRT_LIFT` 0.11). The flat deck cannot be flush with the rutted D2 profile (berms +5 cm, rut floors −7…−9 cm). At the reference the berms cover the bars by up to 5 cm; raised **+5.5 cm** the whole bar field is clear (used in the previews) but the aprons stand ~5 cm over the road at the edges. Best: `r1_dirt_d2_fade_4m` before/after the grid (ruts fade to flat D2, crown +3 cm) and raise ~+3 cm.
4. Tilt: the grid is rigid. On a sloping road pitch it to the road slope (captures fit a plane to the road reference over the 4 m run and ±3 m across).
5. Colliders: solid deck box (top y = 0) plus fence boxes on the wings; pit is not enterable.
6. Old `p2/r1_cattle_grid` is unchanged; keep it for D1 / narrow tracks.
