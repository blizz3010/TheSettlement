# city_road_kit import notes (road plan RQ14)

Artie's `city_road_kit` (v1), `city_road_kit_v2` and `city_bridge_b2`, imported once with the textures shared. Assets only: no gameplay, vehicle or road-graph code. Nothing in the game loads these files yet.

## Layout
- `v1/` 15 pieces, `v2/` 22 pieces, `bridge_b2/` 10 pieces: `<id>.gltf` + `<id>.bin` + `<id>.gltf.import`, plus Artie's `BUILD-REPORT.json` and `README.md`.
- `textures/` the 20 `ct_*` files that are new to the repo, used by all three kits (the three kits ship byte-identical copies; stored once here). `ct_dark_*` already lives in `assets/settlement_shared_textures/` and B2 points there.
- The only edit to Artie's glTF files is the `uri` of each texture (`textures/x` -> `../textures/x`, or `../../settlement_shared_textures/x` for `ct_dark_*`). `test_road_kit` undoes that and checks the sha256 against `BUILD-REPORT.json`; `.bin` files are untouched.
- Build scripts are in `tools/blender_roadkit/{v1,v2,bridge_b2}`.

## Import settings
Imported in a scratch project, never in a worktree (`tools/sync_import.sh` style: two passes). Textures: VRAM compressed (S3TC/BPTC), mipmaps on, `_normal` files imported as normal maps. Scenes: default glTF import (hidden `_col` mesh becomes a StaticBody3D with a ConcavePolygonShape3D; snap and `mk_` markers stay Node3D).

## Using the kit
- Every piece has `<id>_LOD0`, `<id>_LOD1` (B2 also `_LOD2`) meshes, all visible after import. Show one (as the staff NPCs do) or give them visibility ranges: `raid/tests/road_kit_showcase.gd` has `set_lod` and `set_lod_ranges`.
- Snap rule: marker +Z points out of the piece; two pieces meet with origins equal and +Z axes opposed (`join_snaps` in the showcase; same as "put a run's origin on the junction snap and rotate about Y by atan2(out.x, out.z)").
- Flat pieces meet crowned pieces only through a taper; B2 needs the 24 m taper from the 22 m arterial.
- No lights, cameras or scripts are inside the assets; put lamps on `mk_light_*` markers.
