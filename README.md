# azahar-htpc

The Flathub build of [Azahar](https://github.com/azahar-emu/azahar) with a few patches for couch play on a TV with a
second screen. The [HTPC suite](https://github.com/jsphgei-dot/htpc) installs the latest release in place of Flathub
Azahar, so configs, saves and Steam shortcuts keep working.

## Changes from Flathub Azahar

* **Bottom screen in its own window:** the secondary window can show its own layout, such as the bottom screen only,
  while the main window keeps its layout (`0001`). Set `secondary_display_layout=2` with
  `secondary_display_layout\default=false` under `[Layout]` in `qt-config.ini`.
* **No crash on exit while the game list scans** a slow folder (`0002`).
* **No crash on close from the Vulkan present thread:** it stops before the frames and command pool it uses are freed
  (`0003`).
* **No crash on close from late input:** mouse and key events that reach the game window after input shut down are
  ignored (`0004`).
* **Closing the bottom screen window closes Azahar,** like closing the main window, instead of stopping the game and
  leaving the game list open (`0005`).
* **Everything else is Flathub's:** the manifest is Flathub's with the patch list and
  CMake's ccache launcher added (Flathub's build uses clang, which flatpak-builder's `--ccache` doesn't wrap), and `build.sh` builds it as a
  release bundle.

## Building and releasing

    ./build.sh            # builds ~/.cache/azahar-htpc/azahar-htpc.flatpak
    ./build.sh --release  # also uploads it as the next <azahar version>-htpc<n> release
    ./build.sh --upload   # uploads the bundle already built

`BUILD_JOBS=n` caps the compile jobs.

To build on a faster PC, name it in `~/.config/azahar-htpc/builder` as its SSH target and WSL distro (or `-` for a
Linux PC), run `tools/remote_build.sh --setup 'F:\wsl\<distro>'` once (on WSL it makes the distro there; leave the folder out
for a Linux PC), then `tools/remote_build.sh`. It sends this checkout, uncommitted
patches included, builds there, and brings the bundle and its debug files back to where `build.sh` leaves them.

The first build takes about 30 minutes. Later builds reuse compiled files through ccache and take a few minutes.

## Moving to a new Azahar version

    tools/sync_flathub.py                 # Flathub's newest version
    tools/sync_flathub.py --upstream TAG  # an alpha or release candidate Flathub doesn't package
    tools/check_patches.sh                # whether each patch applies, is already upstream, or needs reworking

Then build, test and release.

## License

The patches are under Azahar's own license (GPL, see [upstream](https://github.com/azahar-emu/azahar)). Each release
is built from the manifest and patches at its tag, from Azahar's published source for that version.

<sub>this code was made using ai assistance</sub>
