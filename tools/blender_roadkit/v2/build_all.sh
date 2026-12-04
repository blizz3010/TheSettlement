#!/bin/sh
# Full deterministic rebuild of all city_road_kit_v2 glTFs from ../textures. usage: build_all.sh <out_dir>
set -e
H=$(cd "$(dirname "$0")" && pwd); O=$(mkdir -p "$1" && cd "$1" && pwd); B=${BLENDER:-/workspace/tools/blender-4.2.9-linux-x64/blender}
mkdir -p "$O/textures"
CT_TEX="${CT_TEX:-$H/../textures}" "$B" -b --factory-startup -P "$H/build_city_road_kit_v2.py" -- "$O" > "${TMPDIR:-/tmp}/rk2_build_log.txt" 2>&1
rm -f "$O/_build_stats.json.bak"
