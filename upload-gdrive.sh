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

# Drive is slow with thousands of small files, so each folder is sent as one ZIP.
# The ZIPs are kept, so that an unchanged folder is neither packed nor sent again.
target='gdrive:runpod_workspace/output'
zips=/home/studio/.cache/spirula-zips
sent=$zips/.sent
mkdir -p "$zips"
touch "$sent"
now=$(date +%Y%m%d-%H%M%S)
failed=0
# Spirula's finish command may run this while an earlier upload is still busy.
exec 9> "$zips/.lock"
flock -n 9 || { echo '前の保存が終わるのを待っています…'; flock 9; }

# send FILE [rclone options]: a file of the same name from an earlier Pod is first moved
# to output_previous. Nothing is deleted on Drive.
send() {
  local file=$1 name options=()
  shift
  name=$(basename "$file")
  if ! grep -Fxq -- "$name" "$sent"; then
    options=(--backup-dir "gdrive:runpod_workspace/output_previous/$now")
  fi
  if rclone copy "$file" "$target" --progress "${options[@]}" "$@"; then
    [[ " $* " == *' --dry-run '* ]] || grep -Fxq -- "$name" "$sent" || echo "$name" >> "$sent"
  else
    failed=1
  fi
}

cd "$source"
for item in *; do
  if [[ -f "$item" ]]; then
    echo "== $item"
    send "$source/$item" "$@"
    continue
  fi
  [[ -d "$item" ]] || continue
  [[ -n $(find "./$item" -type f -print -quit) ]] || continue
  echo "== $item"
  archive="$zips/$item.zip"
  # A ZIP that the user made next to the folder keeps its name.
  [[ ! -e "$item.zip" ]] || archive="$zips/$item-folder.zip"
  if [[ -f "$archive" && -z $(find "./$item" -newer "$archive" -print -quit) ]]; then
    echo '前回から変わっていないので、作成済みのZIPを使います。'
  else
    need=$(du -sk "./$item" | cut -f1)
    free=$(df -Pk "$zips" | awk 'NR == 2 { print $4 }')
    if (( need + 1048576 > free )); then
      echo 'ZIPを作る空き容量がないため、フォルダのまま送ります（時間がかかります）。'
      rclone copy "$source/$item" "$target/$item" --progress "$@" || failed=1
      continue
    fi
    echo "ZIPにまとめています（約$(( need / 1024 )) MB）…"
    # Files that change while packing are newer than this and are packed next time.
    touch "$zips/.start"
    # -1: photos and videos hardly shrink, so do not spend time on them. Written as a
    # stream, so that an unfinished file of an earlier run is replaced, not extended.
    status=0
    zip -q -r -1 -n .jpg:.jpeg:.png:.mp4:.osv:.insv:.zip - "./$item" > "$zips/.new" || status=$?
    # 18: some files vanished or could not be read, e.g. temporary ones of a running job.
    if [[ $status -ne 0 && $status -ne 18 ]]; then
      echo "$item をZIPにできませんでした。" >&2
      failed=1
      continue
    fi
    [[ $status -eq 0 ]] || echo '注意：読めなかったファイルがあります。処理が終わってから、もう一度保存してください。' >&2
    touch -r "$zips/.start" "$zips/.new"
    mv -f "$zips/.new" "$archive"
  fi
  send "$archive" "$@"
done

echo
if [[ $failed -ne 0 ]]; then
  echo 'Google Driveへ保存できなかったものがあります。Podはまだ止めないでください。' >&2
  echo '権限のエラー（403、insufficient）の場合は、rclone設定のscopeが drive か確認してください。' >&2
  exit 1
fi
echo 'すべてGoogle Driveへ保存しました（runpod_workspace/output）。'
