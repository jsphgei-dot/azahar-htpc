#!/usr/bin/env bash
# Builds the bundle on another PC over SSH, in a WSL distro or any Linux with Flatpak, and brings it back to where
# build.sh leaves it, so ./build.sh --upload works after. The app and its debug files are also unpacked into the build
# folder, as a local build would leave them, so they can be run with flatpak build and crashes symbolized
#
# With --windows it makes the Windows build (tools/build_windows.sh) there instead, and brings back its zip
#
# The builder is one line in ~/.config/azahar-htpc/builder: the SSH target, then the WSL distro, or "-" when the target
# is Linux itself. For example: user@windows-pc htpc-builder
# Set it up once with tools/remote_build.sh --setup. On WSL that makes the distro too, with its disk where you say:
#   tools/remote_build.sh --setup 'F:\wsl\htpc-builder'
# installs Fedora 45 there, adds the packages and a user named builder, makes that user the default, and installs
# flatpak-builder from Flathub. A distro can't be moved while the WSL VM holds its disk, and other distros like Docker
# Desktop's keep the VM up, so to move it, remove it with wsl --unregister and set it up again where you want it
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
app=org.azahar_emu.Azahar
work=${XDG_CACHE_HOME:-$HOME/.cache}/azahar-htpc
config=${AZAHAR_BUILDER_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/azahar-htpc/builder}

read -r target distro < "$config" 2>/dev/null || { echo "no builder in $config" >&2; exit 2; }
# Builds on one PC take turns: a second one started from this PC waits here and starts when the first ends
mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/htpc-build-locks"
exec 8>"${XDG_CACHE_HOME:-$HOME/.cache}/htpc-build-locks/${target#*@}.lock"
flock -n 8 || { echo "waiting for the build already running on ${target#*@}"; flock 8; }
# Runs bash with the script on stdin on the builder, in its home folder
on_builder() {
    if [ "$distro" = - ]; then ssh -o BatchMode=yes "$target" 'cd && bash -s' "$@"
    else ssh -o BatchMode=yes "$target" "wsl -d $distro --cd ~ -- bash -s" "$@"
    fi
}

if [ "${1:-}" = --setup ]; then
    if [ "$distro" != - ]; then
        [ -n "${2:-}" ] || { echo "give the Windows folder for the distro's disk, such as F:\\wsl\\$distro" >&2; exit 2; }
        ssh -o BatchMode=yes "$target" "wsl --install FedoraLinux-45 --name $distro --location $2 --no-launch"
        ssh -o BatchMode=yes "$target" "wsl -d $distro -u root -- bash -s" <<'END'
set -e
dnf -y -q install flatpak git tar xz gawk podman
id builder >/dev/null 2>&1 || useradd -m builder
printf '[user]\ndefault=builder\n[boot]\nsystemd=true\n' > /etc/wsl.conf
END
        # The default user only applies once the distro starts again
        ssh -o BatchMode=yes "$target" "wsl --terminate $distro"
    fi
    on_builder <<'EOF'
set -e
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y --noninteractive flathub org.flatpak.Builder
EOF
    exit
fi

# The tracked and new files of this checkout go over, so an uncommitted patch is built too
payload=$(cd "$here" && git ls-files -co --exclude-standard -z | tar --null -T - -cz | base64 -w 0)
start=$SECONDS
on_builder <<EOF
set -euo pipefail
rm -rf azahar-htpc && mkdir azahar-htpc
echo '$payload' | base64 -d | tar -xz -C azahar-htpc
# One job per core. flatpak-builder also holds ninja back while the load is over twice the jobs, and a WSL VM's load
# counts its other distros (Docker Desktop's among them), so fewer jobs there left the build running about one at a time
jobs=\$(nproc)
# One build at a time in the WSL VM: the sunshine-htpc runner distro takes the same lock (/mnt/wsl is shared by every
# distro), since two builds together ran the VM out of memory and stalled both
if [ -d /mnt/wsl ]; then
    exec 9>/mnt/wsl/htpc-build.lock
    flock -n 9 || { echo "waiting for the other build on this PC"; flock 9; }
fi
echo "building with \$jobs jobs on \$(nproc) cores"
if [ "${1:-}" = --windows ]; then exec ./azahar-htpc/tools/build_windows.sh; fi
BUILD_JOBS=\$jobs ./azahar-htpc/build.sh
w=\${XDG_CACHE_HOME:-\$HOME/.cache}/azahar-htpc
flatpak build-bundle --runtime "\$w/repo" "\$w/azahar-htpc.debug.flatpak" $app.Debug
echo "ccache holds \$(du -sh "\$w/state/ccache" | cut -f1)"
EOF
echo "remote build took $(( (SECONDS - start) / 60 )) min $(( (SECONDS - start) % 60 )) s"

mkdir -p "$work"
files=(azahar-htpc.flatpak azahar-htpc.debug.flatpak)
[ "${1:-}" = --windows ] && files=(azahar-htpc-windows-x64.zip)
for f in "${files[@]}"; do
    on_builder > "$work/$f.part" <<EOF
cat "\${XDG_CACHE_HOME:-\$HOME/.cache}/azahar-htpc/$f"
EOF
    sum=$(on_builder <<EOF
sha256sum "\${XDG_CACHE_HOME:-\$HOME/.cache}/azahar-htpc/$f" | cut -d' ' -f1
EOF
)
    [ "$(sha256sum < "$work/$f.part" | cut -d' ' -f1)" = "$sum" ] || { echo "$f changed on the way back" >&2; exit 1; }
    mv "$work/$f.part" "$work/$f"
done

if [ "${1:-}" = --windows ]; then echo "Built $work/${files[0]}"; exit; fi

# Unpacked like a local build: the app in build, its debug files in build/files/lib/debug
rm -rf "$work/remote-repo" "$work/build"
ostree --repo="$work/remote-repo" init --mode=bare-user-only
flatpak build-import-bundle "$work/remote-repo" "$work/azahar-htpc.flatpak" >/dev/null
flatpak build-import-bundle "$work/remote-repo" "$work/azahar-htpc.debug.flatpak" >/dev/null
ostree --repo="$work/remote-repo" checkout -U "app/$app/x86_64/master" "$work/build"
ostree --repo="$work/remote-repo" checkout -U --union --subpath=/files "runtime/$app.Debug/x86_64/master" "$work/build/files/lib/debug"
# The remote builder leaves its debug sections in the old .zdebug form, which addr2line can't fully read
find "$work/build/files/lib/debug" -name '*.debug' -exec objcopy --decompress-debug-sections {} \;
echo "Built $work/azahar-htpc.flatpak on $target"
