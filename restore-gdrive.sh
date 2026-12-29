#!/usr/bin/env bash
set -euo pipefail

# Bring back a ZIP that upload-gdrive.sh saved, e.g. to go on in a new Pod.
if [[ $(id -u) -eq 0 ]]; then
  exec runuser -u studio -- /usr/local/bin/restore-gdrive.sh "$@"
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
remote='gdrive:runpod_workspace/output'
target=/home/studio/Spirula_Output
work=/home/studio/.cache/spirula-restore
mkdir -p "$target" "$work"

echo 'Google Driveの成果物を調べています…'
list=$(TZ=UTC rclone lsf "$remote" --files-only --include '*.zip' --format tsp --separator '|')
mapfile -t rows < <(sort -r <<< "$list" | sed '/^$/d')
if [[ ${#rows[@]} -eq 0 ]]; then
  echo 'runpod_workspace/output にZIPがありません。' >&2
  exit 1
fi
echo
for i in "${!rows[@]}"; do
  IFS='|' read -r time size name <<< "${rows[$i]}"
  printf '%3d) %s  （%s、%s）\n' "$((i + 1))" "$name" "$(numfmt --to=iec "$size")" \
    "$(TZ=JST-9 date -d "$time UTC" '+%m/%d %H:%M')"
done
echo
read -r -p '戻すものの番号を入れてEnter（やめるときはそのままEnter）: ' choice || choice=''
[[ -n "$choice" ]] || exit 0
if [[ ! "$choice" =~ ^[0-9]{1,4}$ ]] || (( 10#$choice < 1 || 10#$choice > ${#rows[@]} )); then
  echo '番号が正しくありません。' >&2
  exit 1
fi
IFS='|' read -r time size name <<< "${rows[$((10#$choice - 1))]}"
# The ZIP and its contents are on the disk together for a while.
free=$(df -PB1 "$work" | awk 'NR == 2 { print $4 }')
if (( size * 2 + 1073741824 > free )); then
  echo '空き容量が足りません。不要なファイルを消してから、もう一度実行してください。' >&2
  exit 1
fi
rclone copyto "$remote/$name" "$work/restore.zip" --progress
folder=${name%.zip}
fresh=0
[[ -e "$target/$folder" || -e "$target/$name" ]] || fresh=1
echo '展開しています…'
# -n: never replace files that are already in the Pod.
unzip -q -n "$work/restore.zip" -d "$target"
# A folder restored as a whole is already on Drive: hand its ZIP to upload-gdrive.sh, so
# that it is not packed and sent again unless something in it changes.
others=$(unzip -Z1 "$work/restore.zip" | awk -v top="$folder/" 'index($0, top) != 1 && !n++')
if [[ $fresh -eq 1 && -d "$target/$folder" && -z "$others" ]]; then
  zips=/home/studio/.cache/spirula-zips
  mkdir -p "$zips"
  touch "$work/restore.zip"
  mv -f "$work/restore.zip" "$zips/$name"
  grep -Fxqs -- "$name" "$zips/.sent" || echo "$name" >> "$zips/.sent"
else
  rm -f /home/studio/.cache/spirula-restore/restore.zip
fi
echo
echo "$name を $target に戻しました（同じ名前のファイルがあれば、Pod側を残しています）。"
