#!/usr/bin/env python3
# Deletes old releases no version of the HTPC suite uses. A release stays while any branch or tag of the suite repo pins
# it (linux/suite/azahar-release, or AZAHAR_TAG in linux/suite/htpc-suite-helper before that), so Stable, Nightly and every tagged version the update guard can go
# back to still install. Of the rest, the newest stays and the others go once they are 30 days old.
# Without a way to read the suite repo's pins it deletes nothing.
#
#   tools/prune_releases.py [--dry-run]    needs gh signed in, and HTPC_TOKEN when the suite repo is private
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile

REPO = "jsphgei-dot/azahar-htpc"
SUITE = "jsphgei-dot/htpc"
HELPER = "linux/suite/htpc-suite-helper"
RELEASE = "linux/suite/azahar-release"
KEEP_DAYS = 30


def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def pinned():
    token = os.environ.get("HTPC_TOKEN")
    url = f"https://x-access-token:{token}@github.com/{SUITE}" if token else f"https://github.com/{SUITE}"
    pins = {}
    with tempfile.TemporaryDirectory() as tmp:
        try:
            # Blobs come only for the helper files read below
            git("clone", "--quiet", "--bare", "--filter=blob:none", url, tmp)
        except subprocess.CalledProcessError:
            sys.exit(f"couldn't read {SUITE}, so nothing was deleted (set HTPC_TOKEN while it is private)")
        refs = git("for-each-ref", "--format=%(refname)", "refs/heads", "refs/tags", cwd=tmp).split()
        for ref in refs:
            tag = None
            try:
                tag = git("show", f"{ref}:{RELEASE}", cwd=tmp).split()[0]
            except (subprocess.CalledProcessError, IndexError):
                try:
                    m = re.search(r"^AZAHAR_TAG=(\S+)", git("show", f"{ref}:{HELPER}", cwd=tmp), re.M)
                    tag = m and m.group(1)
                except subprocess.CalledProcessError:
                    pass  # versions from before the patched Azahar
            if tag:
                pins.setdefault(tag, []).append(ref.rsplit("/", 1)[-1])
    if not refs:
        sys.exit(f"{SUITE} showed no branches or tags, so nothing was deleted")
    return pins


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    pins = pinned()
    out = subprocess.run(
        ["gh", "release", "list", "--repo", REPO, "--limit", "1000", "--json", "tagName,publishedAt"],
        check=True, capture_output=True, text=True,
    ).stdout
    releases = sorted(json.loads(out), key=lambda r: r["publishedAt"], reverse=True)
    cutoff = datetime.datetime.now(datetime.UTC) - datetime.timedelta(days=KEEP_DAYS)
    for i, r in enumerate(releases):
        tag = r["tagName"]
        published = datetime.datetime.fromisoformat(r["publishedAt"].replace("Z", "+00:00"))
        if tag in pins:
            print(f"keep {tag}: pinned by {', '.join(sorted(pins[tag]))}")
        elif i == 0:
            print(f"keep {tag}: the newest")
        elif published > cutoff:
            print(f"keep {tag}: under {KEEP_DAYS} days old")
        elif args.dry_run:
            print(f"would delete {tag}: published {published:%Y-%m-%d}, not pinned")
        else:
            subprocess.run(["gh", "release", "delete", tag, "--repo", REPO, "--yes", "--cleanup-tag"], check=True)
            print(f"deleted {tag}: published {published:%Y-%m-%d}, not pinned")


if __name__ == "__main__":
    main()
