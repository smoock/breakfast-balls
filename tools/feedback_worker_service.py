#!/usr/bin/env python3
"""Install/remove the owner's local feedback worker login service."""
import argparse
import json
import os
from pathlib import Path
import plistlib
import subprocess

ROOT = Path(__file__).resolve().parents[1]
LABEL = "com.breakfastballs.feedback-worker"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("action", choices=["install", "stop", "status"])
args = parser.parse_args()
config = json.loads((ROOT / ".feedback-local/config.json").read_text())
domain = f"gui/{os.getuid()}"
plist = Path.home() / "Library/LaunchAgents" / (LABEL + ".plist")
if args.action == "status":
    raise SystemExit(subprocess.run(["launchctl", "print", domain + "/" + LABEL]).returncode)
subprocess.run(["launchctl", "bootout", domain + "/" + LABEL], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
if args.action == "stop":
    if plist.exists():
        plist.unlink()
    print("Feedback worker stopped. Online feedback and approvals remain available.")
else:
    plist.parent.mkdir(parents=True, exist_ok=True)
    data = {"Label": LABEL, "ProgramArguments": [config["node"], str(ROOT / "tools/feedback_worker.mjs")],
            "WorkingDirectory": str(ROOT), "RunAtLoad": True, "KeepAlive": True, "ThrottleInterval": 60,
            "StandardOutPath": str(ROOT / ".feedback-local/worker.log"), "StandardErrorPath": str(ROOT / ".feedback-local/worker-error.log"),
            "EnvironmentVariables": {"PATH": os.environ["PATH"], "HOME": str(Path.home())}}
    plist.write_bytes(plistlib.dumps(data))
    os.chmod(plist, 0o600)
    subprocess.run(["launchctl", "bootstrap", domain, str(plist)], check=True)
    print("Feedback worker installed for this Mac login. It resumes when the Mac is awake and online.")
