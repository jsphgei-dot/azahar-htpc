#!/usr/bin/env bash
# Checks the htpc patches against the Azahar source the manifest builds, in order, so the pipeline stops on a broken patch
# before spending an hour on a build. Each patch either applies, is already in upstream (it applies in reverse, so drop
# it), or is broken and needs reworking by hand. Writes a Markdown report to $1 (default: stdout) and exits 1 when any
# patch is broken or already upstream. SOURCE_DIR keeps the patched source there, for a build outside Flatpak
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
report=${1:-/dev/stdout}
# The checks run in the extracted source, so a relative report path is resolved first
[[ $report == /* ]] || report=$PWD/$report
read -r url digest < <(python3 -c '
import json, sys
m = json.load(open(sys.argv[1]))
for mod in m["modules"]:
    if isinstance(mod, dict) and mod.get("name") == "azahar":
        s = next(s for s in mod["sources"] if s.get("type") == "archive")
        print(s["url"], s["sha256"])' "$here/org.azahar_emu.Azahar.json")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 3 -o "$work/src.tar.xz" "$url"
echo "$digest  $work/src.tar.xz" | sha256sum -c --quiet -
src=${SOURCE_DIR:-$work/src}
mkdir "$src"
tar -xJf "$work/src.tar.xz" -C "$src" --strip-components=1
cd "$src"
git init -q && git add -A && git -c user.name=ci -c user.email=ci@localhost commit -qm source

failed=0
{
    echo "Patches against \`$(basename "$url")\`:"
    echo
    for p in "$here"/patches/htpc/*.patch; do
        name=$(basename "$p")
        if git apply --check "$p" 2>/dev/null; then
            git apply "$p"
            echo "* \`$name\`: applies"
        elif git apply --reverse --check "$p" 2>/dev/null; then
            echo "* \`$name\`: **already in upstream**, so drop it"
            failed=1
        else
            echo "* \`$name\`: **doesn't apply**, so it needs reworking:"
            echo
            echo '```'
            git apply --check "$p" 2>&1 | head -20 || true
            echo '```'
            failed=1
        fi
    done
} > "$report"
exit "$failed"
