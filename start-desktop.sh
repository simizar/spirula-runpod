#!/usr/bin/env bash
set -euo pipefail

# RunPodで設定するパスワードを確認
: "${VNC_PASSWORD:?VNC_PASSWORD is required}"

# Some volumes (e.g. network volumes) refuse chown even for root. What matters is
# that studio can write, so check that instead of requiring ownership.
# Existing contents are left untouched.
studio_can_write() {
  runuser -u studio -- bash -c 'f=$(mktemp "$1/.studio-write-check.XXXXXX") && rm -f "$f"' _ "$1" 2>/dev/null
}
allow_studio() {
  if chown studio:studio "$1" 2>/dev/null; then
    chmod u+rwx "$1"
  fi
  studio_can_write "$1" && return
  chmod a+rwx "$1" 2>/dev/null || true
  studio_can_write "$1" && return
  # Keep going: a restart loop would leave no desktop to investigate from.
  echo "WARNING: studio cannot write to $1" >&2
  stat -c 'owner=%u:%g mode=%a' "$1" >&2
  stat -f -c 'filesystem=%T' "$1" >&2
}

mkdir -p /workspace
allow_studio /workspace
# Prepare only the managed transfer directory; leave other volume data untouched.
for directory in /workspace/Spirula_Input; do
  if [[ -L "$directory" ]]; then
    echo "$directory must be a real directory, not a symlink." >&2
    exit 1
  fi
  if mkdir -p "$directory"; then
    allow_studio "$directory"
  fi
done

# Run as studio so that the files it creates need no chown.
install -d -o studio -g studio /home/studio/.config
if ! runuser -u studio -- python3 /usr/local/bin/init-rclone.py; then
  echo 'WARNING: continuing without Google Drive settings.' >&2
fi
unset RCLONE_CONF_B64

# studioユーザーのホームを準備
mkdir -p /home/studio/.vnc
# Results go to the container disk, which is erased when the Pod stops, because the
# volume is small. upload-gdrive.sh copies them to Google Drive.
mkdir -p /home/studio/Spirula_Output
# -h: do not follow the ~/.config/rclone symlink onto the volume.
chown -hR studio:studio /home/studio

# アプリのアイコンをデスクトップに置く
install -d -o studio -g studio /home/studio/Desktop
install -o studio -g studio -m 0755 \
  /usr/share/applications/spirula-studio.desktop \
  /usr/share/applications/lichtfeld-studio.desktop \
  /usr/share/applications/gdrive-download.desktop \
  /usr/share/applications/gdrive-upload.desktop \
  /usr/share/applications/gdrive-restore.desktop \
  /usr/share/applications/stop-when-done.desktop \
  /usr/share/applications/image-version.desktop \
  /home/studio/Desktop/

# XFCEの起動設定
cat > /home/studio/.vnc/xstartup <<'EOF'
#!/bin/sh
exec dbus-launch --exit-with-session startxfce4
EOF

touch /home/studio/.vnc/.de-was-selected
chmod +x /home/studio/.vnc/xstartup
# KasmVNC touches .de-was-selected as studio, so root must not own it.
chown studio:studio /home/studio/.vnc/xstartup /home/studio/.vnc/.de-was-selected

# KasmVNCのログインユーザーを登録
printf '%s\n%s\n' "$VNC_PASSWORD" "$VNC_PASSWORD" |
  runuser -u studio -- \
  kasmvncpasswd -u studio -wo

# A hard stop leaves these behind, and vncserver then refuses to start again.
# Nothing else runs yet when the container starts, so no live server is using them.
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1

# Xvnc sets up software OpenGL while starting, and on GPU hosts NVIDIA's EGL
# library crashes inside it (libnvidia-egl-gbm). Show only Mesa's EGL to Xvnc and
# the desktop. Vulkan and CUDA are unaffected, and spirula.sh turns NVIDIA's EGL
# back on for Spirula's window.
export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json

# 仮想デスクトップを起動
exec runuser -u studio -- \
  vncserver :1 -fg -select-de manual
