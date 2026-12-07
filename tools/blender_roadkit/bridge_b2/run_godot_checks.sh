#!/bin/sh
# Godot 4.6.3 import + structural check + winding check.  usage: run_godot_checks.sh <handoff_dir> <godot_project_dir (scratch, created)> <out_dir for the json results>
H="$(cd "$1" && pwd)"; P="$2"; O="$(mkdir -p "$3" && cd "$3" && pwd)"; HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$P"; cp "$HERE"/godot_check/check.gd "$HERE"/godot_check/project.godot "$P/"; P="$(cd "$P" && pwd)"
WINDING_OUT="$O/winding.json" sh "$HERE/run_checks.sh" "$H" "$P"
cp "$P/check_result.json" "$O/check_result.json"
