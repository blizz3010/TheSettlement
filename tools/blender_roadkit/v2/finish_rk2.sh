#!/bin/sh
# Builds the hand-off folder /workspace/artie_handoff/city_road_kit_v2 from the work folder.  usage: finish_rk2.sh <work_folder>
W="$(cd "$1" && pwd)"; H=/workspace/artie_handoff/city_road_kit_v2; export ROOT=/workspace/artie_handoff
mkdir -p $H/tools $H/textures; rm -f $H/*.gltf $H/*.bin $H/*.json; rm -rf $H/tools/*
cp -r $W/tools/*.py $W/tools/*.sh $W/tools/*.json $H/tools/; rm -f $H/tools/_*.py $H/tools/mkbuild.sh; mkdir -p $H/tools/godot_check; cp $W/tools/godot_check/check.gd $W/tools/godot_check/project.godot $W/tools/godot_check/render_nm.gd $H/tools/godot_check/
cp $W/textures/*.jpg $W/textures/*.png $H/textures/
sh $H/tools/build_all.sh $H; rm -f $H/_build_stats.json
sh $H/tools/run_godot_checks.sh $H $W/gcheck $H
sh $H/tools/rebuild_check.sh $H /tmp/rb_rk2 $H/rebuild_check.json > /dev/null
python3 $H/tools/check_road.py $H $H/road_checks.json $ROOT/city_road_kit | head -3
rm -rf $H/previews; sh $H/tools/run_previews.sh $H $W/gprev $H/previews ""
python3 $H/tools/make_charts.py $H $ROOT/city_road_kit $H/previews
python3 $H/tools/finalize_report.py $H
python3 $H/tools/make_docs.py $H
find $H -name __pycache__ -o -name work -o -name _build_stats.json | head
