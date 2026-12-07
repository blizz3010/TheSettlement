#!/bin/sh
# Assemble textures/: nothing is generated for the bridge, every set is copied byte-for-byte from its previous hand-off:
#   city_road_kit: ct_asphalt, ct_pavers, ct_concrete (+ ct_roadmark_base.png)   city_atm: ct_paint, ct_dark   city_bank: ct_ngoods, ct_nsigns (hazard / steel tiles, LED swatches; layout in tools/br_layout.json = bank layout)
# usage: collect_textures.sh <dest_textures_dir> <handoff_root (default /workspace/artie_handoff)>
D="$1"; H="${2:-/workspace/artie_handoff}"; mkdir -p "$D"
for n in base orm normal; do cp "$H/city_road_kit/textures/ct_asphalt_$n.jpg" "$H/city_road_kit/textures/ct_pavers_$n.jpg" "$H/city_road_kit/textures/ct_concrete_$n.jpg" "$D/"; cp "$H/city_atm/textures/ct_paint_$n.jpg" "$H/city_atm/textures/ct_dark_$n.jpg" "$D/"; cp "$H/city_bank/textures/ct_ngoods_$n.jpg" "$H/city_bank/textures/ct_nsigns_$n.jpg" "$D/"; done
cp "$H/city_road_kit/textures/ct_roadmark_base.png" "$D/"; cp "$H/city_bank/textures/ct_nsigns_emit.jpg" "$D/"
