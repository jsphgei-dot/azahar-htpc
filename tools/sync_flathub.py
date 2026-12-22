#!/usr/bin/env python3
# Rebuilds this repo's manifest from Flathub's, so the bundle follows Flathub's runtime and dependencies and only adds the
# htpc patches. Flathub packages stable Azahar releases only, so for an alpha or release candidate (--upstream TAG) it
# takes Flathub's newest manifest and points the azahar source at that release's unified source instead.
#
#   tools/sync_flathub.py                 Flathub's newest version
#   tools/sync_flathub.py --upstream TAG  an upstream release Flathub doesn't have, such as 2127.2-rc1
#
# Prints the Azahar version the manifest now builds.
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
APP = "org.azahar_emu.Azahar"
FLATHUB = "https://github.com/flathub/org.azahar_emu.Azahar"
UPSTREAM = "https://github.com/azahar-emu/azahar/releases/download"
# CMake 4.5 in the KDE SDK looks for the C++ library modules under /include, so it is given their real place
OUR_OPTS = [
    "-DCMAKE_C_COMPILER_LAUNCHER=ccache",
    "-DCMAKE_CXX_COMPILER_LAUNCHER=ccache",
    "-DCMAKE_CXX_STDLIB_MODULES_JSON=/usr/lib/x86_64-linux-gnu/libstdc++.modules.json",
]
# Line tables, symbols and a build id stay in the binary the suite installs, so a crash's stack names the function and
# line (coredumpctl reads them there). no-debuginfo stops flatpak-builder from stripping them into a .Debug extension
OUR_BUILD_OPTIONS = {"cflags": "-g1", "cxxflags": "-g1", "ldflags": "-Wl,--build-id", "no-debuginfo": True}
# Files taken from Flathub as they are. Our own patches live in patches/htpc and are never overwritten
FILES = [f"{APP}.json", "azahar-launcher.sh", f"{APP}.metainfo.xml"]


def azahar_module(manifest):
    for module in manifest["modules"]:
        if isinstance(module, dict) and module.get("name") == "azahar":
            return module
    sys.exit("Flathub's manifest has no azahar module, so it changed shape and needs a look by hand")


def upstream_source(tag):
    tarball = f"azahar-unified-source-{tag}.tar.xz"
    with urllib.request.urlopen(f"{UPSTREAM}/{tag}/{tarball}.sha256sum", timeout=60) as r:
        digest = r.read().decode().split()[0]
    if len(digest) != 64:
        sys.exit(f"{tag} has no usable sha256sum file")
    return {"type": "archive", "url": f"{UPSTREAM}/{tag}/{tarball}", "sha256": digest}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--upstream", help="an upstream release tag to build instead of Flathub's version")
    args = ap.parse_args()

    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["git", "clone", "--quiet", "--depth=1", FLATHUB, tmp], check=True)
        for name in FILES:
            shutil.copyfile(Path(tmp, name), HERE / name)
        # Flathub's own patches (rapidjson today) come along, beside ours
        for path in Path(tmp, "patches").iterdir():
            if path.is_dir():
                shutil.rmtree(HERE / "patches" / path.name, ignore_errors=True)
                shutil.copytree(path, HERE / "patches" / path.name)

    path = HERE / f"{APP}.json"
    manifest = json.loads(path.read_text(encoding="utf-8"))
    sources = azahar_module(manifest)["sources"]
    archive = next((i for i, s in enumerate(sources) if s.get("type") == "archive" and "azahar-unified-source" in s.get("url", "")), None)
    if archive is None:
        sys.exit("Flathub's azahar module no longer builds from the unified source, so it needs a look by hand")
    if args.upstream:
        sources[archive] = upstream_source(args.upstream)
    patches = sorted(str(p.relative_to(HERE)) for p in (HERE / "patches" / "htpc").glob("*.patch"))
    sources.insert(archive + 1, {"type": "patch", "paths": patches})
    # flatpak-builder's --ccache only wraps cc and c++, and Azahar builds with clang, so CMake is told to use ccache
    opts = azahar_module(manifest).setdefault("config-opts", [])
    opts += [o for o in OUR_OPTS if o not in opts]
    azahar_module(manifest).setdefault("build-options", {}).update(OUR_BUILD_OPTIONS)
    path.write_text(json.dumps(manifest, indent=4) + "\n", encoding="utf-8")
    print(sources[archive]["url"].split("/")[-2])


if __name__ == "__main__":
    main()
