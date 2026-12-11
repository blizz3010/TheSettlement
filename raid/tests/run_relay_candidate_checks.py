#!/usr/bin/env python3
"""Run bounded headless candidate checks with fresh, isolated disposable profiles.

Usage: python3 raid/tests/run_relay_candidate_checks.py /absolute/output-directory
Godot 4.6.3 must be on PATH. This never restores imports or exports a build.
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

PROJECT = Path(__file__).resolve().parents[2]
TESTS = [
    ("test_research_annex", "RESEARCH_ANNEX_TESTS "),
    ("test_research_annex_asset", "RESEARCH_ANNEX_ASSET_TESTS "),
    ("test_raid_wayfinding", "RAID_WAYFINDING_TESTS "),
    ("test_obsidian_archive", "OBSIDIAN_ARCHIVE_TESTS "),
    ("test_obsidian_independent", "OBSIDIAN_INDEPENDENT_TESTS "),
    ("test_relay_contracts", "RELAY_CONTRACTS "),
    ("test_relay_scene", "RELAY_SCENE_TESTS "),
    ("test_ship_startup_contract", "SHIP_STARTUP_CONTRACT_TESTS "),
    ("test_play_flow_entry", "PLAY_FLOW_ENTRY_TESTS "),
    ("test_ship_contract", "Ship contract: "),
    ("test_ship_flow", "Ship flow: "),
    ("test_ship_boarding_geometry", "SHIP_BOARDING_GEOMETRY_TESTS "),
    ("test_ship_live_maps", "SHIP_LIVE_MAP_TESTS "),
    ("test_relay_walkthrough", "RELAY_WALKTHROUGH_TESTS "),
    ("test_relay_extraction", "RELAY_EXTRACTION_TESTS "),
    ("test_relay_readiness", "RELAY_READINESS_TESTS "),
    ("test_relay_extraction_schedule", "RELAY_EXTRACTION_SCHEDULE_TESTS "),
    ("test_ship_selection", "RELAY_SHIP_SELECTION_TESTS "),
    ("test_ship_takeoff_cutscene", "SHIP_TAKEOFF_CUTSCENE_TESTS "),
    ("test_cinder_contracts", "CINDER_CONTRACTS "),
    ("test_cinder_scene", "CINDER_SCENE_TESTS "),
    ("test_cinder_walkthrough", "CINDER_WALKTHROUGH_TESTS "),
    ("test_cinder_extraction", "CINDER_EXTRACTION_TESTS "),
    ("test_cinder_extraction_schedule", "CINDER_EXTRACTION_SCHEDULE_TESTS "),
    ("test_cinder_readiness", "CINDER_READINESS_TESTS "),
    ("test_glasskiln_campus", "GLASSKILN_CAMPUS_TESTS "),
    ("test_raid_audio", "RAID_AUDIO_TESTS "),
    ("test_biome_vegetation", "BIOME_VEGETATION_TESTS "),
    ("test_relay_landmark", "RELAY_LANDMARK_TESTS "),
    ("test_cinder_landmarks", "CINDER_LANDMARK_TESTS "),
    ("test_raid_props", "RAID_PROPS_TESTS "),
    ("test_puzzle_controls", "PUZZLE_CONTROLS_TESTS "),
    ("test_field_supplies", "FIELD_SUPPLIES_TESTS "),
    ("test_cargo_scenery", "CARGO_SCENERY_TESTS "),
    ("test_raid_ui_lifecycle", "RAID_UI_LIFECYCLE_TESTS "),
    ("test_health_damage", "HEALTH_DAMAGE_TESTS "),
    ("test_trader_buy_menus", "TRADER_BUY_MENUS_TESTS "),
    ("test_dan_player_listings", "DAN_PLAYER_LISTINGS_TESTS "),
    ("test_atlas_recovery", "ATLAS_RECOVERY_TESTS "),
    ("test_midstyle_rollout", "MIDSTYLE_ROLLOUT_TESTS "),
    ("test_midstyle_rollout2", "MIDSTYLE_ROLLOUT2_TESTS "),
    ("test_far_scenery", "FAR_SCENERY_TESTS "),
    ("test_town_hall_stall", "TOWN_HALL_STALL_TESTS "),
    ("test_gear_tiers", "GEAR_TIERS_TESTS "),
    ("test_gear_raid", "GEAR_RAID_TESTS "),
    ("test_gear_shop", "GEAR_SHOP_TESTS "),
    ("test_raid_loot", "RAID_LOOT_TESTS "),
    ("test_gear_storage", "GEAR_STORAGE_TESTS "),
    ("test_gear_loot", "GEAR_LOOT_TESTS "),
    ("test_gear_art", "GEAR_ART_TESTS "),
    ("test_default_outfit", "DEFAULT_OUTFIT_TESTS "),
    ("test_inventory_model", "INVENTORY_MODEL_TESTS "),
    ("test_staff_npcs", "STAFF_NPCS_TESTS "),
    ("test_item12_medium", "ITEM12_MEDIUM_TESTS "),
    ("test_item12_low", "ITEM12_LOW_TESTS "),
    ("test_road_kit", "ROAD_KIT_TESTS "),
    ("test_road_batch", "ROAD_BATCH_TESTS "),
    ("test_road_wild", "ROAD_WILD_TESTS "),
    ("test_road_props", "ROAD_PROPS_TESTS "),
    ("test_road_vehicles", "ROAD_VEHICLES_TESTS "),
    ("test_cinder_roads", "CINDER_ROADS_TESTS "),
    ("test_player_anims", "PLAYER_ANIMS_TESTS "),
    # Rendered: real Play flow + mouse capture (xvfb-run, opengl3). Skipped with SKIP_RENDERED=1.
    ("test_ship_boarding_route", "SHIP_BOARDING_ROUTE_TESTS ", "rendered"),
    ("test_jump_tuning", "JUMP_TUNING_TESTS "),
    ("test_playtest_bundle", "PLAYTEST_BUNDLE_TESTS ", "rendered"),
    ("test_p2_art", "P2_ART_TESTS ", "rendered"),
    ("test_p1_visual", "P1_VISUAL_TESTS ", "rendered"),
    ("test_camera_collision", "CAMERA_COLLISION_TESTS ", "rendered"),
    ("test_p2_walls_fixes", "P2_WALLS_FIXES_TESTS ", "rendered"),
    ("test_gear_e2_art", "GEAR_E2_ART_TESTS ", "rendered"),
    ("test_gear_e3_art", "GEAR_E3_ART_TESTS ", "rendered"),
    ("test_gear_batch", "GEAR_BATCH_TESTS "),
]
RENDERED_TIMEOUT = 1800

def main():
    if len(sys.argv) != 2 or not Path(sys.argv[1]).is_absolute():
        raise SystemExit("Supply an absolute output directory.")
    output = Path(sys.argv[1])
    output.mkdir(parents=True, exist_ok=True)
    profiles = Path(tempfile.mkdtemp(prefix="relay-candidate-checks-"))
    results = []

    def invoke(name, args, rendered=False):
        env = os.environ.copy()
        for variable, directory in [("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")]:
            path = profiles / name / directory
            path.mkdir(parents=True)
            env[variable] = str(path)
        try:
            command = ["xvfb-run", "-a", "-s", "-screen 0 1440x900x24", "godot", *args] if rendered else ["godot", *args]
            if rendered:
                # One interleaved stream, so errors can be ordered against the marker line.
                process = subprocess.run(command, cwd=PROJECT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=RENDERED_TIMEOUT)
                log = process.stdout
            else:
                process = subprocess.run(command, cwd=PROJECT, env=env, capture_output=True, text=True, timeout=180)
                log = process.stdout + process.stderr
            code = process.returncode
        except subprocess.TimeoutExpired as error:
            log = "CHECK TIMED OUT\n" + str(error)
            code = -1
        (output / f"{name}.log").write_text(log)
        return code, log

    version_code, version = invoke("engine-version", ["--version"])
    if version_code or not version.startswith("4.6.3."):
        raise SystemExit("Godot 4.6.3 required. See engine-version.log.")
    tests = list(TESTS)
    tests += [(f"{biome}-matrix-case-{i}", f"{biome.upper()}_SEED_MATRIX_TESTS ") for biome in ("relay", "cinder") for i in range(6)]
    # Optional batching (default: every test, unchanged). RELAY_CHECKS_ONLY=name,name,... runs only those entries
    # (matrix cases are named e.g. relay-matrix-case-3); unknown names abort so a typo cannot silently skip a test.
    only = [n.strip() for n in os.environ.get("RELAY_CHECKS_ONLY", "").split(",") if n.strip()]
    if only:
        known = {e[0] for e in tests}
        unknown = [n for n in only if n not in known]
        if unknown:
            raise SystemExit(f"RELAY_CHECKS_ONLY names unknown tests: {unknown}")
        tests = [e for e in tests if e[0] in only]
    # Optional audio driver (default: engine default, unchanged), e.g. RELAY_CHECKS_AUDIO_DRIVER=Dummy on boxes without ALSA.
    audio_driver = os.environ.get("RELAY_CHECKS_AUDIO_DRIVER", "").strip()
    for entry in tests:
        name, marker = entry[0], entry[1]
        rendered = len(entry) > 2 and entry[2] == "rendered"
        if rendered and os.environ.get("SKIP_RENDERED") == "1":
            continue
        matrix = "-matrix-case-" in name
        script = "test_" + name.split("-", 1)[0] + "_seed_matrix" if matrix else name
        if rendered:
            args = ["--rendering-driver", "opengl3", "--path", str(PROJECT), "--script", f"res://raid/tests/{script}.gd"]
        else:
            args = ["--headless", "--fixed-fps", "60", "--path", str(PROJECT), "--script", f"res://raid/tests/{script}.gd"]
        if audio_driver:
            args = ["--audio-driver", audio_driver] + args
        if matrix:
            args += ["--", f"--matrix-index={name.rsplit('-', 1)[1]}"]
        code, log = invoke(name, args, rendered)
        line = next((line for line in log.splitlines() if line.startswith(marker)), "")
        result = {"test": name, "exit_code": code, "marker_found": bool(line), "checks": 0}
        result["errors"] = [line for line in log.splitlines() if re.match(r"^(SCRIPT ERROR|ERROR):", line)]
        if rendered and line:
            # GLES3 teardown of the full settlement reports GPU buffer/RID leaks at exit, after the
            # marker line. Only errors logged before the marker (during the test) count.
            before = log.split(line, 1)[0]
            result["errors"] = [l for l in before.splitlines() if re.match(r"^(SCRIPT ERROR|ERROR):", l)]
        try:
            payload = line[len(marker):]
            if marker.startswith("Ship "):
                count = re.search(r"PASS \((\d+) checks", payload)
                result["checks"] = int(count.group(1)) if count else 0
                result["pass"] = bool(count)
            else:
                data = json.loads(payload)
                result["checks"] = data["checks"]
                result["pass"] = result["checks"] > 0 and not data["failures"]
        except (ValueError, KeyError, TypeError):
            result["pass"] = False
        result["pass"] = bool(result["pass"] and code == 0 and not result["errors"])
        results.append(result)
        print(f"{name}: {'PASS' if result['pass'] else 'FAIL'} ({result['checks']} checks)", flush=True)
    summary = {
        "engine": version.strip(), "checks": sum(item["checks"] for item in results),
        "pass": all(item["pass"] for item in results), "results": results,
        "disposable_profile_root": str(profiles), "rendered_acceptance": False,
        "native_input_acceptance": False, "windows_acceptance": False,
        "real_settlement_save_reload_acceptance": False, "performance_acceptance": False,
    }
    (output / "aggregate-results.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(f"Profiles retained: {profiles}\nResults: {output / 'aggregate-results.json'}")
    return 0 if summary["pass"] else 1

if __name__ == "__main__":
    raise SystemExit(main())
