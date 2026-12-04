#!/bin/sh
# Textures: nothing is generated in this folder; every file is a byte-for-byte copy of the city_road_kit (v1) set.  usage: collect_textures.sh <dest> [handoff_root]
D="$1"; H="${2:-/workspace/artie_handoff}"; mkdir -p "$D"
for f in ct_asphalt_base ct_asphalt_orm ct_asphalt_normal ct_concrete_base ct_concrete_orm ct_concrete_normal ct_pavers_base ct_pavers_orm ct_pavers_normal; do cp "$H/city_road_kit/textures/$f.jpg" "$D/"; done
cp "$H/city_road_kit/textures/ct_roadmark_base.png" "$D/"
