#!/usr/bin/env bash
# XFCE asks for confirmation unless a launcher's checksum is recorded.
# Best effort: without this the first double-click only shows one extra dialog.
for launcher in "$HOME/Desktop/spirula-studio.desktop" "$HOME/Desktop/lichtfeld-studio.desktop"; do
  [[ -f "$launcher" ]] || continue
  checksum=$(sha256sum "$launcher" | cut -d' ' -f1)
  gio set -t string "$launcher" metadata::xfce-exe-checksum "$checksum" || true
done
