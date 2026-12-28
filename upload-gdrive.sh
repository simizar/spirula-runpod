#!/usr/bin/env bash
set -euo pipefail

# Counterpart of download-gdrive.sh: copy results from the Pod to Google Drive.
if [[ $(id -u) -eq 0 ]]; then
  exec runuser -u studio -- /usr/local/bin/upload-gdrive.sh "$@"
fi
if [[ $(id -un) != studio ]]; then
  echo 'studioユーザーの端末で実行してください。' >&2
  exit 1
fi
export HOME=/home/studio
export XDG_CONFIG_HOME=/home/studio/.config
export RCLONE_CONFIG=/home/studio/.config/rclone/rclone.conf
if [[ ! -r "$RCLONE_CONFIG" ]]; then
  echo 'rclone設定がありません。RunPod Secretを設定してPodを起動してください。' >&2
  exit 1
fi
if ! rclone listremotes | grep -Fxq 'gdrive:'; then
  echo 'rclone設定に gdrive: がありません。remote名を確認してください。' >&2
  exit 1
fi
# On the container disk: the volume is too small for results.
source=/home/studio/Spirula_Output
if [[ -z $(find "$source" -type f -print -quit 2>/dev/null) ]]; then
  echo "$source に送るファイルがありません。" >&2
  exit 1
fi
# copy never deletes anything on Drive. Extra flags allow --dry-run, for example.
if ! rclone copy "$source" 'gdrive:runpod_workspace/output' --progress "$@"; then
  echo >&2
  echo 'Google Driveへの保存に失敗しました。' >&2
  echo '権限のエラー（403、insufficient）の場合は、rclone設定のscopeが drive か確認してください。' >&2
  exit 1
fi
