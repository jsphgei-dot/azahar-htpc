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
# Upstream strips the exe. Keeping its line tables and symbols lets a crash's offset be turned into a function and line
sed -i '/strip -s/d' "$src/.ci/win-mxe.sh"
"$engine" run --rm --user 0 --entrypoint bash --security-opt label=disable \
    -v "$src:/src" -v "$work/windows-ccache:/ccache" -w /src \
    -e CFLAGS=-g1 -e CXXFLAGS=-g1 -e CCACHE_DIR=/ccache -e CCACHE_COMPILERCHECK=content -e CCACHE_SLOPPINESS=time_macros "$image" -euc '
    .ci/win-mxe.sh
    mv build/bundle azahar
    /opt/mxe/usr/bin/x86_64-w64-mingw32.shared-objdump -h azahar/azahar.exe | grep -q debug_line || { echo "azahar.exe has no line tables" >&2; exit 1; }
    # Copies the libjpeg library the Qt JPEG plugin needs since the Azahar bundle leaves it out
    cp /opt/mxe/usr/x86_64-w64-mingw32.shared/bin/libjpeg-*.dll azahar/
    zip -qr azahar.zip azahar
    chmod a+r azahar.zip'
mv "$src/azahar.zip" "$work/azahar-htpc-windows-x64.zip"
echo "Built $work/azahar-htpc-windows-x64.zip"
