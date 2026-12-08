# settlement_vehicles

Artie's hand-off folders `settlement_vehicles_pickup_buggy/` and `settlement_pickup_wrecks/` (read-only there), imported for the
parked vehicles PR. His notes are kept next to the assets (`NOTE-pickup-buggy-from-artie.md`, `NOTE-wrecks-from-artie.md`).

| file | what | LOD0 / LOD1 / LOD2 tris |
|---|---|---|
| `settlement_pickup.gltf` | beat-up long-bed pickup, leaves: 4 wheels, 2 doors, hood, tailgate, brake / reverse lenses | 28,748 / 7,272 / 864 |
| `settlement_buggy.gltf` | 2-seat buggy, leaves: 4 wheels, brake / reverse lenses | 23,996 / 7,616 / 332 |
| `wrecks/settlement_wreck_stripped.gltf` | stripped pickup on blocks | 17,152 / 4,144 / 784 |
| `wrecks/settlement_wreck_burnt.gltf` | burnt-out pickup | 24,399 / 4,457 / 757 |
| `wrecks/settlement_wreck_rolled.gltf` | pickup on its roof | 27,351 / 4,774 / 800 |

## What changed from the GLBs (and nothing else)
- **One shared atlas per family.** Each GLB embedded its own copy of the atlas (about 4 MB for `SV_Atlas`, 3.6 MB for
  `SW_Atlas`; byte-identical across the pair / trio, checked). `tools/glb_to_shared_gltf.py` turns every GLB into `.gltf` + `.bin`
  with the three atlas JPEGs external (`textures/sv_atlas_{base,orm,normal}.jpg`, `textures/sw_atlas_*.jpg`), the same layout the
  road kit uses. Nodes, meshes, accessors, materials, extras and extensions are untouched; the image bytes are only cut out of
  the binary buffer. Result: 14.6 MB in the repo instead of 26.5 MB of GLBs, and one `CompressedTexture2D` per atlas map at run time.
- **VRAM-compressed with mipmaps.** The six atlas JPEGs import as `compress/mode=2` (S3TC / BPTC on desktop) with mipmaps; the
  normal maps use the normal-map flag. A 2048 atlas map is 16 MB as RGBA8 (21.3 MB with mips); compressed with mips it is 2.67 MB
  (base, ORM) / 5.33 MB (normal): 10.7 MB per atlas set, 21.3 MB for both, against 128 MB as uncompressed RGBA8 with mips.
- **No auto mesh LOD.** `meshes/generate_lods=false`: the hand-off's own LOD0/1/2 are used (visibility ranges, 25 m / 60 m).
- Wreck materials stay double-sided on purpose (open cabs); `VEH_Brake` / `VEH_Reverse` ship off.
- Each model keeps its hidden `<id>_col` (2 boxes, 24 tris), imported as a `StaticBody3D` with a `ConcavePolygonShape3D`.

Placement, LOD wiring and validators: `raid/scripts/road_vehicle_sites.gd`, `road_vehicles.gd`, `raid/tests/test_road_vehicles.gd`;
numbers and sheets: `docs/roads/road_plan.md` section 2.2.6. Drivable follow-up: `docs/roads/drivable_vehicle_plan.md`.
