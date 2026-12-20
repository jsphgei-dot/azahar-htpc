#!/usr/bin/env bash
# Builds the patched Azahar flatpak bundle. --release also uploads it as the next GitHub release, and --upload only
# uploads the bundle already built (CI tests it in between). A release also needs the Windows build, which
# tools/build_windows.sh makes. PRERELEASE=1 marks the release as a prerelease, and
# BUILD_JOBS caps the compile jobs. A release is signed with the key in AZAHAR_SIGNING_KEY_FILE (default
# ~/.ssh/azahar-htpc-signing), since the suite installs only a bundle signed by it
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
app=org.azahar_emu.Azahar
repo=jsphgei-dot/azahar-htpc
work=${XDG_CACHE_HOME:-$HOME/.cache}/azahar-htpc
bundle=$work/azahar-htpc.flatpak
windows=$work/azahar-htpc-windows-x64.zip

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
key=${AZAHAR_SIGNING_KEY_FILE:-$HOME/.ssh/azahar-htpc-signing}
[ -f "$key" ] || { echo "no signing key at $key, so nothing was released" >&2; exit 1; }
[ -f "$windows" ] || { echo "no Windows build at $windows, so nothing was released" >&2; exit 1; }
rm -f "$bundle.sig" "$windows.sig"
ssh-keygen -q -Y sign -f "$key" -n azahar-htpc "$bundle"
ssh-keygen -q -Y sign -f "$key" -n azahar-htpc "$windows"
version=$(grep -oP 'releases/download/\K[^/]+' "$here/$app.json" | head -1)
count=$(gh release list --repo "$repo" --limit 100 --json tagName --jq "[.[] | select(.tagName | startswith(\"$version-htpc\"))] | length")
tag=$version-htpc$((count + 1))
notes="Azahar $version from Flathub with these patches"$'\n'
for p in "$here"/patches/htpc/*.patch; do
    notes+=$'\n'"* $(sed -n '/^Subject:/,/^$/p' "$p" | tr -s '\n ' ' ' | sed -E 's/^Subject: (\[PATCH[^]]*\] )?//; s/ $//')"
done
pre=()
[ "${PRERELEASE:-}" = 1 ] && pre=(--prerelease)
gh release create "$tag" "$bundle" "$bundle.sig" "$windows" "$windows.sig" --repo "$repo" --title "Azahar $tag" --notes "$notes" "${pre[@]}"
echo "Released $tag"
