# azahar-htpc

The Flathub build of [Azahar](https://github.com/azahar-emu/azahar) with a few patches for couch play on a TV with a
second screen. The [HTPC suite](https://github.com/jsphgei-dot/htpc) installs the latest release in place of Flathub
Azahar, so configs, saves and Steam shortcuts keep working.

## Changes from Flathub Azahar

* **Bottom screen in its own window:** the secondary window can show its own layout, such as the bottom screen only,
  while the main window keeps its layout (`0001`). Choose it under Emulation, Configure, Layout, Second Window Layout
  (`0010`), or set `secondary_display_layout=2` with `secondary_display_layout\default=false` under `[Layout]` in
  `qt-config.ini`.
* **No crash on exit while the game list scans** a slow folder (`0002`).
* **No crash on close from the Vulkan present thread:** it stops before the frames and command pool it uses are freed
  (`0003`).
* **No crash on close from late input:** mouse and key events that reach the game window after input shut down are
  ignored (`0004`).
* **Closing the bottom screen window closes Azahar,** like closing the main window, instead of stopping the game and
  leaving the game list open (`0005`).
* **Audio stretching stays on by default** (`0006`). Azahar 2127 turned it off to cut sound latency, which turns any
  slowdown into crackling; stretching delays only the sound, not input.
* **No black patches on Pokemon models** with AMD graphics: both passes that draw a model get the same depth
  (`0007`). Upstream does this only on Apple.
* **Wireless networks for games that scan for them:** The Denpa Men finds its characters in the networks around the
  console. Azahar didn't answer that scan; now it returns made up networks that change every 5 minutes (`0008`). The PC's
  real networks are never read.
* **The phone's cameras and microphone:** a camera source named Phone and a microphone named Phone read what
  [Sunshine HTPC](https://github.com/jsphgei-dot/sunshine-htpc) gets from a phone, through `127.0.0.1:47995` (`0009`).
  The PC needs no camera driver.
* **No double free at start from controllers:** the poll thread opens the connected controllers itself (`0011`).
  SDL2 on SDL3 (sdl2-compat) frees and replaces one joystick list on each `SDL_NumJoysticks` call, and the main thread
  and the poll thread both called it at start, so Azahar sometimes aborted within its first second.
* **Games run straight from `.cia` files,** with nothing to install (`0012`). The game inside a decrypted `.cia` is read in
  place, like one in a `.cci`. Updates and DLC still have to be installed, and an encrypted `.cia` still can't run.
* **No vanishing model pieces with Intel Gen11 graphics on Linux:** Vulkan shaders always go through the optimizer there, whatever
  the setting says (`0013`). Without it, The Denpa Men's trees and buildings flicker on Ice Lake.
* **Builds with Clang:** Azahar 2128.0 alpha 2 has a line that Clang rejects with GCC's C++ library, so one constructor is
  written out (`0014`). It changes nothing in how Azahar runs.
* **Debug symbols stay in:** both builds keep line tables (`-g1`) and symbols, and the Linux one a build id, so a
  crash on any PC names its function and line. On Linux `coredumpctl info` shows them, and on Windows the crash's
  offset in `azahar.exe` turns into one with `addr2line -e azahar.exe`. CI refuses to release a build without them.
* **Everything else is Flathub's:** the manifest is Flathub's with the patch list and
  CMake's ccache launcher added (Flathub's build uses clang, which flatpak-builder's `--ccache` doesn't wrap), and `build.sh` builds it as a
  release bundle.

## Building and releasing

    ./build.sh            # builds ~/.cache/azahar-htpc/azahar-htpc.flatpak
    tools/build_windows.sh  # builds ~/.cache/azahar-htpc/azahar-htpc-windows-x64.zip, with podman or docker
    ./build.sh --release  # also uploads both as the next <azahar version>-htpc<n> release
    ./build.sh --upload   # uploads the two already built

`BUILD_JOBS=n` caps the compile jobs.

To build on a faster PC, name it in `~/.config/azahar-htpc/builder` as its SSH target and WSL distro (or `-` for a
Linux PC), run `tools/remote_build.sh --setup 'F:\wsl\<distro>'` once (on WSL it makes the distro there; leave the folder out
for a Linux PC), then `tools/remote_build.sh`, or `tools/remote_build.sh --windows` for the Windows build. It sends this checkout, uncommitted
patches included, builds there, and brings the result (for Linux, its debug files too) back to where `build.sh` leaves them.

The first build takes about 30 minutes. Later builds reuse compiled files through ccache and take a few minutes.

## Moving to a new Azahar version

    tools/sync_flathub.py                 # Flathub's newest version
    tools/sync_flathub.py --upstream TAG  # an alpha or release candidate Flathub doesn't package
    tools/check_patches.sh                # whether each patch applies, is already upstream, or needs reworking

Then build, test and release.

## Automatic updates

`.github/workflows/update.yml` runs every day. When upstream Azahar has a newer release (alphas and release
candidates too while the `FOLLOW_PRERELEASES` variable is `true`, Flathub's stable releases otherwise), it:

* checks the patches, and when one needs reworking, fails once with an issue instead of building. Later daily runs stop
  there until the patches apply again, which closes the issue,
* builds with a cached ccache, starts the app headless as a smoke test, and commits the synced manifest,
* builds the Windows version from the same source and patches,
* releases both signed with the `AZAHAR_SIGNING_KEY` secret, as a prerelease when upstream's is one,
* opens a pull request in the suite repo that moves Nightly's pin in `shared/suite/release-pins` to it (`HTPC_TOKEN` secret).
  It still needs a live dual screen test before it's merged. Without the secret the suite repo's own daily check opens an
  issue about the new build instead.

Start it by hand with `gh workflow run update -f force=true` to release a new patch on the version the manifest has.

After that it deletes releases no branch or tag of the suite uses once they're 30 days old, keeping the newest
(`tools/prune_releases.py`).

## License

The patches are under Azahar's own license (GPL, see [upstream](https://github.com/azahar-emu/azahar)). Each release
is built from the manifest and patches at its tag, from Azahar's published source for that version.

<sub>this code was made using ai assistance</sub>
