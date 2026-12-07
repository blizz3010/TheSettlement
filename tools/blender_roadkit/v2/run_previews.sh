#!/bin/sh
# Godot 4.6.3 strict-culling renders (Compatibility renderer, every surface forced to CULL_BACK; day + dusk; 1.75 m adult; v1 road kit + sedan / SUV / box truck) -> JPEG q88.
# usage: run_previews.sh <handoff_dir> <scratch_godot_project> <out_dir> [scenes comma list]   (needs the city_road_kit and city_vehicles hand-offs next to this folder)
H="$(cd "$1" && pwd)"; P="$2"; O="$(mkdir -p "$3" && cd "$3" && pwd)"; HERE="$(cd "$(dirname "$0")" && pwd)"; R="${ROOT:-$(dirname "$H")}"; G=${GODOT:-/workspace/tools/Godot_v4.6.3-stable_linux.x86_64}
rm -rf "$P"; mkdir -p "$P/asset" "$P/roadkit" "$P/veh"; cp "$HERE"/godot_check/render_nm.gd "$HERE"/godot_check/project.godot "$P/"; P="$(cd "$P" && pwd)"
cp -r "$H"/*.gltf "$H"/*.bin "$H"/textures "$P/asset/"; cp -r "$R"/city_road_kit/*.gltf "$R"/city_road_kit/*.bin "$R"/city_road_kit/textures "$P/roadkit/"; cp -r "$R"/city_vehicles/city_vehicle_sedan.* "$R"/city_vehicles/city_vehicle_suv.* "$R"/city_vehicles/city_vehicle_box_truck.* "$R"/city_vehicles/textures "$P/veh/"
(cd "$P" && timeout 300 $G --headless --import --path . > import.log 2>&1)
mkdir -p "$P/png"; (cd "$P" && OUT="$P/png" SCENES="$4" timeout 600 xvfb-run -a -s "-screen 0 1280x720x24" $G --path . --rendering-driver opengl3 --resolution 1280x720 -s render_nm.gd > render.log 2>&1)
python3 - "$P/png" "$O" <<'PY'
import sys, os
from PIL import Image
for f in sorted(os.listdir(sys.argv[1])):
    if f.endswith(".png"): Image.open(os.path.join(sys.argv[1], f)).convert("RGB").save(os.path.join(sys.argv[2], f[:-4] + ".jpg"), quality=88)
PY
