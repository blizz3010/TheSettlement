#!/bin/sh
# Godot 4.6.3 import + structural check and winding check for the hand-off folder.  usage: run_checks.sh <handoff_dir> <work_dir (godot project, default ./godot_check)>
H="$(cd "$1" && pwd)"; W="$(cd "${2:-./godot_check}" && pwd)"; G=${GODOT:-/workspace/tools/Godot_v4.6.3-stable_linux.x86_64}; HERE="$(cd "$(dirname "$0")" && pwd)"
rm -rf "$W/asset"; mkdir -p "$W/asset"; cp -r "$H"/*.gltf "$H"/*.bin "$H"/textures "$W/asset/"
(cd "$W" && timeout 300 $G --headless --import --path . > import.log 2>&1)
IDS=$(ls "$W"/asset/*.gltf | xargs -n1 basename | sed 's/.gltf//' | paste -sd,)
(cd "$W" && IDS=$IDS RESULT=$PWD/check_result.json timeout 300 $G --headless --path . -s res://check.gd > check.log 2>&1)
(cd "$H" && python3 "$HERE/check_winding.py" *.gltf > "${WINDING_OUT:-$W/../winding.json}")
