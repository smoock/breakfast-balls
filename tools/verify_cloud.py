#!/usr/bin/env python3
"""Repeatable, offline checks for a checkout; optionally build the web export."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from install_cloud_godot import VERSION

SUITES = (
    "golf_tests.gd", "web_compat_tests.gd", "online_game_tests.gd", "export_asset_tests.gd",
    "shot_guide_tests.gd", "yardage_plan_tests.gd", "shot_planning_tests.gd", "putting_precision_tests.gd",
    "practice_drills_tests.gd", "swing_audio_tests.gd", "course_music_tests.gd", "tree_collision_tests.gd",
    "personal_tour_save.gd", "personal_tour_journey.gd", "personal_tour_physics.gd",
    "course_surface_tests.gd", "yardage_shapes_tests.gd", "augusta_course_tests.gd", "magnolia_round_tests.gd",
    "course_picker_tests.gd", "course_maps_tests.gd",
    "water_drop_tests.gd", "breakfast_challenge_tests.gd", "golfer_stats_tests.gd", "feedback_tests.gd",
    "golfer_asset_tests.gd",
)
BAD_DIAGNOSTICS = ("SCRIPT ERROR:", "Parse Error:", "Failed to load script", "ERROR:")


def run(command, label, godot=False, timeout=600):
    print("\n== " + label + " ==", flush=True)
    result = subprocess.run(command, cwd=ROOT, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout)
    print(result.stdout, end="", flush=True)
    if result.returncode or (godot and any(marker in result.stdout for marker in BAD_DIAGNOSTICS)):
        raise SystemExit(label + " failed. Inspect diagnostics above.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-web", action="store_true")
    parser.add_argument("--web-output", help="Dedicated output directory for --build-web")
    args = parser.parse_args()
    if args.web_output and not args.build_web:
        parser.error("--web-output requires --build-web")
    candidates = [os.environ.get("GODOT"), str(Path.home() / ".local/bin/godot"),
                  shutil.which("godot"), "/Applications/Godot.app/Contents/MacOS/Godot",
                  str(Path.home() / "Downloads/Godot.app/Contents/MacOS/Godot")]
    binary = next((path for path in candidates if path and Path(path).is_file()), None)
    if not binary:
        raise SystemExit("Godot missing. Run bash tools/setup_cloud.sh, or set GODOT to the executable path.")
    actual = subprocess.check_output([binary, "--version"], text=True).strip()
    if not actual.startswith(VERSION + ".stable."):
        raise SystemExit(f"Expected Godot {VERSION}.stable; found {actual}")
    # Generated exports and browser screenshots must not become imported game assets.
    for name in ("builds", "test-results"):
        folder = ROOT / name
        folder.mkdir(exist_ok=True)
        (folder / ".gdignore").touch()
    print("Engine: " + actual, flush=True)
    base = [binary, "--headless", "--path", str(ROOT)]
    run(base + ["--editor", "--import"], "Import project and assets", godot=True)
    for name in SUITES:
        run(base + ["--script", "res://tests/" + name], name, godot=True)
    node_tests = sorted(str(path.relative_to(ROOT)) for path in (ROOT / "tests").glob("*.test.mjs"))
    if not node_tests:
        raise SystemExit("No Node server tests found.")
    run(["node", "--test", *node_tests], "Node server tests")
    if args.build_web:
        export = [sys.executable, "tools/build_web.py", "--godot", binary]
        if args.web_output:
            export.extend(["--output", args.web_output])
        run(export, "Web export", timeout=1200)
    print("\nCloud checks passed. Browser journeys and human playtesting are separate checks.")


if __name__ == "__main__":
    main()
