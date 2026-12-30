#!/usr/bin/env bash
# XFCE asks for confirmation unless a launcher's checksum is recorded.
# Best effort: without this the first double-click only shows one extra dialog.
for name in spirula-studio lichtfeld-studio gdrive-download gdrive-upload gdrive-restore stop-when-done image-version; do
  launcher="$HOME/Desktop/$name.desktop"
  [[ -f "$launcher" ]] || continue
  checksum=$(sha256sum "$launcher" | cut -d' ' -f1)
  gio set -t string "$launcher" metadata::xfce-exe-checksum "$checksum" || true
done
