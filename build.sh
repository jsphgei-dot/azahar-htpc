#!/usr/bin/env bash
# Builds the patched Azahar flatpak bundle. --release also uploads it as the next GitHub release, and --upload only
# uploads the bundle already built (CI tests it in between). PRERELEASE=1 marks the release as a prerelease, and
# BUILD_JOBS caps the compile jobs
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
app=org.azahar_emu.Azahar
repo=jsphgei-dot/azahar-htpc
work=${XDG_CACHE_HOME:-$HOME/.cache}/azahar-htpc
bundle=$work/azahar-htpc.flatpak

mkdir -p "$work"
if [ "${1:-}" != "--upload" ]; then
flatpak install --user -y --noninteractive flathub org.flatpak.Builder
# The builder runs in its own sandbox so it is pointed at the user flatpak folder to find the SDK
flatpak run --env=FLATPAK_USER_DIR="$HOME/.local/share/flatpak" --command=flatpak-builder org.flatpak.Builder \
    --user --install-deps-from=flathub --force-clean --disable-rofiles-fuse --ccache ${BUILD_JOBS:+--jobs="$BUILD_JOBS"} \
    --state-dir="$work/state" --repo="$work/repo" "$work/build" "$here/$app.json"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo "$work/repo" "$bundle" "$app"
echo "Built $bundle"
fi

[ "${1:-}" = "--release" ] || [ "${1:-}" = "--upload" ] || exit 0
version=$(grep -oP 'releases/download/\K[^/]+' "$here/$app.json" | head -1)
count=$(gh release list --repo "$repo" --limit 100 --json tagName --jq "[.[] | select(.tagName | startswith(\"$version-htpc\"))] | length")
tag=$version-htpc$((count + 1))
notes="Azahar $version from Flathub with these patches"$'\n'
for p in "$here"/patches/htpc/*.patch; do
    notes+=$'\n'"* $(sed -n '/^Subject:/,/^$/p' "$p" | tr -s '\n ' ' ' | sed -E 's/^Subject: (\[PATCH[^]]*\] )?//; s/ $//')"
done
pre=()
[ "${PRERELEASE:-}" = 1 ] && pre=(--prerelease)
gh release create "$tag" "$bundle" --repo "$repo" --title "Azahar $tag" --notes "$notes" "${pre[@]}"
echo "Released $tag"
