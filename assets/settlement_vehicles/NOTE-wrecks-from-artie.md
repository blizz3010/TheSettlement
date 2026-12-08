# Note for Gamer: settlement_pickup_wrecks

Three static roadside wrecks from `settlement_pickup`. They are plain props: no leaves, no animation, no vehicle logic.

- **Nodes:** each GLB has `<id>_LOD0`, `<id>_LOD1` and `<id>_LOD2` (one merged mesh each), a hidden `<id>_col`, and the `mk_nose` and `mk_tail` markers. Nothing else moves.
  - Tris (LOD0 / LOD1 / LOD2): stripped 17.2k / 4.1k / 0.78k, burnt 24.4k / 4.5k / 0.76k, rolled 27.4k / 4.8k / 0.80k.
- **Placement:** +Y up, metres, ground at y = 0, the body centred on the origin. Put the node on the terrain surface (the pickup's `put()` approach in `tools/capture/capture_wrecks.gd` averages 5 footprint samples).
  - The wreck is posed in the file (yaw, sag, roll). `mk_nose` → `mk_tail` is its heading.
  - You can spin the whole node about Y for variety, but the debris spins with it.
  - The stripped wreck sits on blocks, so on a slope let it sink slightly rather than float.
  - The rolled wreck lies on its roof and is the heaviest.
- **Collider:** `<id>_col` is 2 boxes (24 tris), hidden. Godot imports it as a StaticBody3D with a ConcavePolygonShape3D. It never dips below y = 0. The debris (wheels, planks, hood, door) is visual only.
  - For a lighter static collider, replace it with a BoxShape3D.
- **LODs:** use visibility ranges as for the city vehicles. Suggested: LOD0 below about 25 m, LOD1 25–60 m, LOD2 beyond 60 m.
  - Beyond about 120 m you can hide it, or fade it out like other dressing.
- **Material:** one `SW_Atlas`, which is double-sided on purpose (the cabs are open, with no glass). Keep it double-sided or the cab interiors will show holes.
  - The rolled file also has `VEH_Glass`, `VEH_Headlight` and `VEH_Taillight` flat materials (shards, one lens, taillights). Nothing is emissive.
- **Textures:** each GLB embeds its own copy of the wreck atlas (about 3.6 MB each). To share it, extract the textures/material on import for one wreck and reuse it for the other two, or point all three at `textures/sw_atlas_*.jpg`.
- **Scale:** `previews/relay_ridge_sheet.jpg` shows the three wrecks beside the D2 dirt road at Relay Ridge, with the 1.75 m adult proxy (main @8f34ea9).
- **Suggested use:**
  - Relay Ridge: stripped and burnt on the verge of the D2 east arm and the turnaround, rolled where a bend runs off the road.
  - City roads: any of them at the kerb or on the shoulder.
  - Use only one or two per stretch.
