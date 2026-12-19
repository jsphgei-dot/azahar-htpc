#!/usr/bin/env bash
# Runs the installed Azahar for 30 s on the current X display and lists the open windows near the end in the file $1.
# Exits with 124 when Azahar was still running after the 30 s
timeout 30 flatpak run --command=azahar org.azahar_emu.Azahar &
sleep 25
xwininfo -root -tree > "$1"
wait $!
