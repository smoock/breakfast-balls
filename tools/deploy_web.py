#!/usr/bin/env python3
"""Publish the verified browser build and private-room API to Vercel."""
import argparse
import hashlib
import json
import re
from pathlib import Path
import shutil
import subprocess

from build_web import GENERATED_NAMES, ROOT


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", default="breakfast-balls")
    parser.add_argument("--scope", default="smoocks-projects")
    parser.add_argument("--vercel", help="Path to a current Vercel CLI executable")
    parser.add_argument("--prepare-only", action="store_true", help="Validate and stage files without calling Vercel")
    parser.add_argument("--root", help="Source checkout to stage")
    parser.add_argument("--preview", action="store_true", help="Publish a preview without changing the live game")
    parser.add_argument("--staged-production", action="store_true", help="Create a production candidate without assigning the live domain")
    args = parser.parse_args()
    root = Path(args.root).resolve() if args.root else ROOT
    if args.preview and args.staged_production:
        raise SystemExit("Choose preview or staged production, not both.")
    source = root / "builds/web"
    target = root / "builds/vercel"
    manifest_file = source / "build-info.json"
    if not manifest_file.is_file():
        raise SystemExit("Build first: python3 tools/build_web.py")
    manifest = json.loads(manifest_file.read_text())
    names = set(manifest["files"]) | {"build-info.json"}
    if not names <= GENERATED_NAMES or {path.name for path in source.iterdir()} != names:
        raise SystemExit("Unexpected files in the build. Rebuild in a clean dedicated output directory.")
    for name, details in manifest["files"].items():
        path = source / name
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != details["sha256"]:
            raise SystemExit(f"Build hash mismatch: {name}. Rebuild before publishing.")
    target.mkdir(parents=True, exist_ok=True)
    # Keep only Vercel's project-link metadata between publications.
    for path in target.iterdir():
        if path.name in (".vercel", ".gitignore", ".env.local", ".vercelignore", ".agents", "skills-lock.json"):
            continue
        if path.name == "game" and path.is_dir() and all(p.name == "courses.json" and p.is_file() for p in path.iterdir()):
            continue
        if path.name in ("public", "api", "server") and path.is_dir():
            continue
        if path.name not in GENERATED_NAMES | {"vercel.json", "package.json", "package-lock.json"} or not path.is_file():
            raise SystemExit(f"Unexpected deployment file: {path}. Remove it manually or use a fresh builds/vercel directory.")
    for path in target.iterdir():
        if path.is_file() and path.name not in (".gitignore", "skills-lock.json"):
            path.unlink()
    for name in ("public", "api", "server"):
        folder = target / name
        if folder.exists():
            shutil.rmtree(folder)
        folder.mkdir()
    for name in names:
        shutil.copy2(source / name, target / "public" / name)
    for path in (root / "api").glob("*.js"):
        shutil.copy2(path, target / "api" / path.name)
    for path in (root / "server").glob("*.mjs"):
        shutil.copy2(path, target / "server" / path.name)
    for path in (root / "server").glob("*.js"):
        shutil.copy2(path, target / "server" / path.name)
    # The room API validates course IDs and challenge routes against this
    # catalog. Only the scorecards are needed outside the Godot pack.
    (target / "game").mkdir(exist_ok=True)
    shutil.copy2(root / "game/courses.json", target / "game/courses.json")
    # Keep the exact dependency lock; no keys or development credentials are staged.
    shutil.copy2(root / "package.json", target / "package.json")
    shutil.copy2(root / "package-lock.json", target / "package-lock.json")
    shutil.copy2(root / "web/vercel.json", target / "vercel.json")
    (target / ".vercelignore").write_text(".vercel\n.env*\n.gitignore\n.agents\nskills-lock.json\n")
    print(f"Verified {len(names)} build files. Staged in {target}", flush=True)
    if args.prepare_only:
        return
    cli = args.vercel or shutil.which("vercel")
    if not cli:
        raise SystemExit("Install the Vercel CLI and run vercel login, then retry. Staged files are ready.")
    version = subprocess.run([cli, "--version"], capture_output=True, text=True, check=True)
    match = re.search(r"(\d+)\.(\d+)\.(\d+)", version.stdout)
    if not match or tuple(map(int, match.groups())) < (47, 2, 2):
        raise SystemExit("Vercel CLI 47.2.2+ is required. Use a current CLI with --vercel, or run the pinned npx command in WEB.md.")
    subprocess.run([cli, "link", "--yes", "--project", args.project, "--scope", args.scope], cwd=target, check=True)
    # Current CLI versions download development credentials when linking. This
    # production API receives its secrets from Vercel, never uploaded files.
    (target / ".env.local").unlink(missing_ok=True)
    command = [cli, "deploy", "--yes", "--scope", args.scope]
    if not args.preview: command.append("--prod")
    if args.staged_production: command.append("--skip-domain")
    result = subprocess.run(command, cwd=target, check=True, text=True, stdout=subprocess.PIPE)
    print(result.stdout, end="")
    urls = re.findall(r"https://[A-Za-z0-9.-]+\.vercel\.app", result.stdout)
    if urls:
        (root / "builds/last-deployment.json").write_text(json.dumps({"url": urls[-1], "staged": args.staged_production, "preview": args.preview}) + "\n")


if __name__ == "__main__":
    main()
