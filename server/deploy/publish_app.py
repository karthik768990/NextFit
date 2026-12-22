#!/usr/bin/env python3
"""Offers a new NextFit APK to the phones. Each phone sees it within a few hours, or at once in Settings → App updates.

    python3 server/deploy/publish_app.py app/build/app/outputs/flutter-apk/app-release.apk --notes "What changed"

Checks before it publishes: the right app, a higher version than the last one, and the same signing key as before
(Android refuses an update signed with another key, so such a file would only fail on the phone).
Keeps the newest and the previous APK; older ones are deleted. Only standard Python is needed.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
DATA = Path(os.environ.get("NEXTFIT_DATA", REPO / "server/data"))
APP = DATA / "app"
PACKAGE = "dev.nextfit.nextfit"


def tool(name):
    found = sorted((REPO / ".toolchain/android/build-tools").glob(f"*/{name}"))
    if not found:
        sys.exit(f"{name} not found in .toolchain/android/build-tools")
    return str(found[-1])


def read_apk(apk):
    badging = subprocess.run([tool("aapt2"), "dump", "badging", str(apk)], capture_output=True, text=True, check=True).stdout
    m = re.search(r"package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", badging)
    if not m:
        sys.exit("This does not look like an Android app.")
    certs = subprocess.run([tool("apksigner"), "verify", "--print-certs", str(apk)], capture_output=True, text=True)
    if certs.returncode:
        sys.exit("The APK is not signed correctly:\n" + certs.stderr.strip())
    cert = re.search(r"certificate SHA-256 digest: ([0-9a-f]+)", certs.stdout)
    return m.group(1), int(m.group(2)), m.group(3), cert.group(1) if cert else None


def main():
    a = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    a.add_argument("apk", type=Path)
    a.add_argument("--notes", default="", help="one or two sentences for the update screen")
    args = a.parse_args()
    package, build, version, cert = read_apk(args.apk)
    if package != PACKAGE:
        sys.exit(f"This is {package}, not NextFit.")
    old = {}
    if (APP / "latest.json").is_file():
        old = json.loads((APP / "latest.json").read_text())
    if build <= old.get("build", 0):
        sys.exit(f"Build {build} is not newer than the published build {old['build']} ({old['version']}). Raise the version in app/pubspec.yaml.")
    if old.get("cert") and old["cert"] != cert:
        sys.exit("This APK is signed with another key than the published one. Phones would refuse it.")
    os.umask(0o077)
    APP.mkdir(parents=True, exist_ok=True)
    name = f"nextfit-{build}.apk"
    tmp = APP / (name + ".tmp")
    shutil.copyfile(args.apk, tmp)
    digest = hashlib.sha256(tmp.read_bytes()).hexdigest()
    tmp.replace(APP / name)
    info = {"version": version, "build": build, "sha256": digest, "size": (APP / name).stat().st_size, "notes": args.notes.strip(), "file": name, "cert": cert}
    (APP / "latest.json.tmp").write_text(json.dumps(info, indent=1))
    (APP / "latest.json.tmp").replace(APP / "latest.json")
    keep = {name, old.get("file")}
    for f in APP.glob("nextfit-*.apk"):
        if f.name not in keep:
            f.unlink()
    print(f"Published NextFit {version} (build {build}, {info['size'] / 2**20:.1f} MB). Phones offer it within a few hours.")


if __name__ == "__main__":
    main()
