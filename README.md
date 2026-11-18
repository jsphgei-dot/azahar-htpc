# azahar-htpc

The Flathub build of Azahar with patches that [Sofabox](https://github.com/jsphgei-dot/htpc) needs. Sofabox installs the latest release in
place of Flathub Azahar for the user, so configs, saves and Steam shortcuts keep working.

## Patches

* `0001-secondary-display-layout.patch` lets the desktop secondary window show its own layout, such as the
  bottom screen only, while the main window keeps its layout. Set `secondary_display_layout=2` with
  `secondary_display_layout\default=false` under `[Layout]` in `qt-config.ini`.
* `0002-game-list-exit-crash.patch` stops Azahar crashing on exit while the game list is still scanning a
  slow folder.
* `0003-present-thread-exit-crash.patch` stops Azahar crashing on exit when a Vulkan window still has a
  frame to show, which the second window makes likely.
* `0004-mouse-tilt-exit-crash.patch` stops Azahar crashing on exit when the mouse moves over a game window
  after input has shut down, which a fullscreen bottom screen window makes likely.

## Releasing

    ./build.sh --release

builds the bundle on this machine (about 30 minutes the first time) and uploads it as the next
`<azahar version>-htpc<n>` release. Without `--release` it only builds.

## Moving to a new Azahar version

Copy the `azahar` module source URL and sha256 from the Flathub manifest at
https://github.com/flathub/org.azahar_emu.Azahar into `org.azahar_emu.Azahar.json`, check the patches
still apply, then release.

## License

The patches are under the GNU General Public License version 2 or later, the same as Azahar, see [LICENSE](LICENSE). Not affiliated with or endorsed by the Azahar project.
