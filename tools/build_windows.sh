#!/usr/bin/env bash
# Builds the patched Azahar for Windows from the manifest's source and the htpc patches, in the image Azahar's own CI
# makes its MXE build in, and leaves azahar-htpc-windows-x64.zip where build.sh uploads it from. Needs podman or docker
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
image=docker.io/opensauce04/azahar-build-environment:latest
work=${XDG_CACHE_HOME:-$HOME/.cache}/azahar-htpc
src=$work/windows
engine=$(command -v podman || command -v docker) || { echo "needs podman or docker" >&2; exit 2; }

mkdir -p "$work/windows-ccache"
rm -rf "$src" "$work/azahar-htpc-windows-x64.zip"
SOURCE_DIR=$src "$here/tools/check_patches.sh" "$work/patches.md"
# With a git folder there, Azahar's CMake wants its submodules from git, which the release source already has
rm -rf "$src/.git"
"$engine" run --rm --user 0 --entrypoint bash --security-opt label=disable \
    -v "$src:/src" -v "$work/windows-ccache:/ccache" -w /src \
    -e CCACHE_DIR=/ccache -e CCACHE_COMPILERCHECK=content -e CCACHE_SLOPPINESS=time_macros "$image" -euc '
    .ci/win-mxe.sh
    mv build/bundle azahar
    # Azahar's bundling leaves out what Qt's JPEG plugin needs, and without it no phone camera picture decodes
    cp /opt/mxe/usr/x86_64-w64-mingw32.shared/bin/libjpeg-*.dll azahar/
    zip -qr azahar.zip azahar
    chmod a+r azahar.zip'
mv "$src/azahar.zip" "$work/azahar-htpc-windows-x64.zip"
echo "Built $work/azahar-htpc-windows-x64.zip"
