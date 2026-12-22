#!/usr/bin/env python3
"""Build the browser game from a clean staging project. Python standard library only."""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
WEB_ASSETS = ("online.js", "online.css", "splash.css", "splash.js")
SPLASH_ART = ("splash.webp", "splash-portrait.webp")
LOBBY_PORTRAITS = tuple(
    f"golfer-{i}.webp" for i, _ in enumerate(json.loads((ROOT / "game/golfer_profiles.json").read_text()))
)
LOBBY_FONT = "Lobster-Regular.ttf"
COURSES = json.loads((ROOT / "game/courses.json").read_text())
MAPPED_COURSES = tuple(course["id"] for course in COURSES)
HOLE_MUSIC = tuple(f"{course['id']}-{hole:02}.ogg" for course in COURSES
                   for hole in range(1, len(course["holes"]) + 1))
GENERATED_NAMES = {
    "index.html", "index.js", "index.wasm", "index.pck", "index.png", "index.icon.png",
    "index.apple-touch-icon.png", "index.audio.worklet.js", "index.audio.position.worklet.js",
    "index.service.worker.js", "index.offline.html", "index.manifest.json",
    "build-info.json", "third-party-notices.txt", ".nojekyll", *SPLASH_ART, *WEB_ASSETS,
    LOBBY_FONT, *LOBBY_PORTRAITS, *HOLE_MUSIC, "course-data.zip", *(f"course-{name}.png" for name in MAPPED_COURSES),
    "feedback-admin.html", "feedback-admin.css", "feedback-admin.js", "feedback-sw.js",
    "feedback.webmanifest", "feedback-icon.svg", "feedback-icon.png",
}


def find_godot(override):
    explicit = override or os.environ.get("GODOT")
    if explicit:
        candidate = Path(explicit).expanduser()
        if not candidate.is_file():
            raise SystemExit(f"The selected Godot executable does not exist: {candidate}")
        return str(candidate.resolve())
    candidates = [shutil.which("godot"),
                  "/Applications/Godot.app/Contents/MacOS/Godot",
                  str(Path.home() / "Downloads/Godot.app/Contents/MacOS/Godot")]
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return str(Path(candidate).resolve())
    raise SystemExit("Godot not found. Set GODOT or pass --godot /path/to/godot (matching export templates required).")


def run_godot(binary, stage, *args):
    command = [binary, "--headless", "--path", str(stage), "--log-file", str(stage / "build.log"), *args]
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    # Godot can return zero after script parse failures, so inspect its diagnostics too.
    bad = ("SCRIPT ERROR:", "Parse Error:", "Failed to load script", "Export failed")
    if result.returncode or any(marker in result.stdout for marker in bad):
        print(result.stdout)
        raise SystemExit("Godot web build failed; see diagnostics above.")
    for line in result.stdout.splitlines():
        if "WARNING:" in line or "ERROR:" in line:
            print(line)


def stage_texture(path, size, *, mipmaps=False):
    # The staged project owns these settings. Native exports use the original art.
    path.with_suffix(path.suffix + ".import").write_text(
        '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
        'compress/mode=0\n'
        f'mipmaps/generate={str(mipmaps).lower()}\nprocess/size_limit={size}\n'
    )


def stage_course_data(directory, destination):
    # Downloadable ODbL geometry, separate from the game pack. Use a fixed ZIP
    # timestamp so identical geometry produces identical manifest hashes.
    with zipfile.ZipFile(destination / "course-data.zip", "w") as archive:
        files = [name + suffix for name in MAPPED_COURSES for suffix in (".json", "_context.png")]
        for filename in ["README.md", *files]:
            archive.writestr(zipfile.ZipInfo(filename), (directory / filename).read_bytes(),
                             compress_type=zipfile.ZIP_DEFLATED)
    # The online lobby only fetches a preview when someone opens the map.
    for name in MAPPED_COURSES:
        shutil.copy2(directory / f"{name}.png", destination / f"course-{name}.png")


def build(args):
    global ROOT
    if getattr(args, "root", None):
        ROOT = Path(args.root).resolve()
    binary = find_godot(args.godot)
    source_digest = hashlib.sha256()
    for folder in ("game", "web", "api", "server"):
        for path in sorted((ROOT / folder).rglob("*")):
            if path.is_file() and "source_blender" not in path.parts and path.suffix not in (".import", ".uid") and path.name != ".DS_Store":
                source_digest.update(str(path.relative_to(ROOT)).encode())
                source_digest.update(path.read_bytes())
    for name in ("project.godot", "export_presets.cfg", "package.json", "package-lock.json"):
        source_digest.update((ROOT / name).read_bytes())
    source_hash = source_digest.hexdigest()
    version = subprocess.check_output([binary, "--version"], text=True).strip()
    output = Path(args.output).resolve()
    # Refuse paths where cleanup could destroy source files.
    if output == ROOT or output in ROOT.parents or (output.exists() and any(output.glob("*.gd"))):
        raise SystemExit("Choose a dedicated build output directory, such as builds/web.")
    if output.exists():
        unknown = [path.name for path in output.iterdir() if path.name not in GENERATED_NAMES or not path.is_file()]
        if unknown:
            raise SystemExit(f"Output contains unrelated files; choose an empty dedicated directory: {', '.join(unknown)}")
    print(f"Building Breakfast Balls with Godot {version}", flush=True)
    with tempfile.TemporaryDirectory(prefix="breakfast-web-") as folder:
        stage = Path(folder)
        for name in ("project.godot", "export_presets.cfg"):
            shutil.copy2(ROOT / name, stage / name)
        project_file = stage / "project.godot"
        import re
        project_file.write_text(re.sub(r'config/version="[^"]*"', 'config/version="0.9.0+' + source_hash[:12] + '"', project_file.read_text()))
        # The HTML launcher displays the splash, so keep the native PNG out of the game pack.
        shutil.copytree(ROOT / "game", stage / "game", ignore=shutil.ignore_patterns(
            "source_blender", "*.blend", "*.blend1", ".DS_Store", "splash.png", "splash.png.import",
            *HOLE_MUSIC, *(name + ".import" for name in HOLE_MUSIC)))
        project_file.write_text("".join(line for line in project_file.read_text().splitlines(keepends=True)
                                        if not line.startswith("boot_splash/image=")))
        (stage / "web").mkdir()
        # The pre-game lobby reads the game's own ratings and scorecards
        # before the engine downloads.
        shell = (ROOT / "web/shell.html").read_text()
        for name in ("golfer_profiles", "courses"):
            data = json.loads((ROOT / f"game/{name}.json").read_text())
            content = json.dumps(data, separators=(",", ":")).replace("<", "\\u003c")
            element = f'<script type="application/json" id="{name.replace("_", "-")}">{content}</script>'
            shell = shell.replace(f"<!--{name.upper()}-->", element)
        (stage / "web/shell.html").write_text(shell)
        assets = stage / "game/assets"
        stage_texture(assets / "landscape/clubhouse.webp", 1440)
        stage_texture(assets / "mascot.webp", 320, mipmaps=True)
        stage_texture(assets / "portraits/bengal.png", 512, mipmaps=True)
        # One 4 x 2 sheet serves both the menus and the UV-mapped Blender
        # heads. Retain its resolution and mipmaps on phones. Compress only
        # the temporary web import, keeping the original art lossless.
        settings = stage / "game/assets/portraits/tour-roster.png.import"
        settings.write_text(settings.read_text().replace("compress/mode=0", "compress/mode=1")
                            .replace("compress/lossy_quality=0.7", "compress/lossy_quality=0.93"))
        run_godot(binary, stage, "--editor", "--import")
        destination = stage / ".godot" / "web-output"
        destination.mkdir()
        # Build in Godot's ignored directory so output cannot enter its own pack.
        # Keep the published WebP art byte-identical and encode only the lobby portraits.
        for name in SPLASH_ART:
            shutil.copy2(ROOT / "web" / name, destination / name)
        run_godot(binary, stage, "--script", str(ROOT / "tools/export_splash.gd"), "--", "--lobby", str(destination))
        shutil.copy2(assets / "fonts" / LOBBY_FONT, destination / LOBBY_FONT)
        run_godot(binary, stage, "--export-release", "Web", str(destination / "index.html"))
        required = ("index.html", "index.js", "index.wasm", "index.pck", *SPLASH_ART, *LOBBY_PORTRAITS, LOBBY_FONT)
        if not all((destination / name).is_file() and (destination / name).stat().st_size for name in required):
            raise SystemExit("Export is incomplete.")
        if "$GODOT" in (destination / "index.html").read_text():
            raise SystemExit("Unexpanded Godot HTML placeholders remain.")
        (destination / ".nojekyll").touch()
        for name in WEB_ASSETS:
            shutil.copy2(ROOT / "web" / name, destination / name)
        stage_course_data(stage / "game/courses", destination)
        # Keep the soundtrack out of the initial download. The player requests
        # one file from the same directory as index.pck on each new hole.
        for name in HOLE_MUSIC:
            shutil.copy2(ROOT / "game/assets/audio/holes" / name, destination / name)
        for name in ("feedback-admin.html", "feedback-admin.css", "feedback-admin.js", "feedback-sw.js", "feedback.webmanifest", "feedback-icon.svg"):
            shutil.copy2(ROOT / "web" / name, destination / name)
        shutil.copy2(ROOT / "game/assets/breakfast-balls-icon.png", destination / "feedback-icon.png")
        notices = [ROOT / "web/THIRD_PARTY_NOTICES.txt", *sorted((ROOT / "game/assets/fonts").glob("*OFL.txt"))]
        notice_parts = [f"{path.name}\n{'=' * len(path.name)}\n{path.read_text()}" for path in notices if path.is_file()]
        if notice_parts:
            (destination / "third-party-notices.txt").write_text("\n\n".join(notice_parts))
        manifest = {"game": "Breakfast Balls", "engine": version, "threads": False, "sourceHash": source_hash,
                    "renderer": "WebGL 2 / Compatibility", "files": {}}
        for path in sorted(destination.iterdir()):
            if path.is_file():
                data = path.read_bytes()
                manifest["files"][path.name] = {"bytes": len(data), "gzip_bytes": len(gzip.compress(data, mtime=0)),
                                                 "sha256": hashlib.sha256(data).hexdigest()}
        (destination / "build-info.json").write_text(json.dumps(manifest, indent=2) + "\n")
        output.mkdir(parents=True, exist_ok=True)
        # Replace only known generated files; never recursively delete an arbitrary user path.
        for old in output.iterdir():
            if old.is_file() and old.name in GENERATED_NAMES:
                old.unlink()
        shutil.copytree(destination, output, dirs_exist_ok=True)
    archive = output.parent / "breakfast-balls-web.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as package:
        for path in sorted(output.iterdir()):
            if path.is_file():
                package.write(path, path.name)
    total = sum(item["bytes"] for item in manifest["files"].values())
    compressed = sum(item["gzip_bytes"] for item in manifest["files"].values())
    print(f"Ready: {output}\nBundle: {total / 1048576:.1f} MiB raw; {compressed / 1048576:.1f} MiB estimated gzip\nArchive: {archive}")
    print("Preview with local room/leaderboard APIs: node tools/serve_online.mjs --port 8060")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot executable (default: GODOT environment variable or local installation)")
    parser.add_argument("--root", help="Source checkout to build (used by the trusted feedback worker)")
    parser.add_argument("--output", default=str(ROOT / "builds/web"))
    build(parser.parse_args())
