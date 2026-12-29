#!/usr/bin/env bash
# Which image this Pod runs: the same text is the image's tag on GHCR.
version=$(cat /etc/image-version)
component() { sed -n '2s/ .*//p' "$1/SOURCE.txt"; }
text="このPodのイメージ
ghcr.io/simizar/spirula-runpod:$version

Spirula Studio $(component /opt/spirula-studio)
LichtFeld Studio $(component /opt/lichtfeld)"
if [[ -t 1 || -z "${DISPLAY:-}" ]]; then
  echo "$text"
else
  GTK_A11Y=none GSK_RENDERER=cairo exec zenity --info --width=560 --title="イメージの版" --text="$text"
fi
