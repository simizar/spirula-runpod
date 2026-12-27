#!/usr/bin/env bash
# Both applications need Vulkan on the NVIDIA GPU. Say so at login if it is missing.
devices=$(env -u DISPLAY vulkaninfo --summary 2>/dev/null | grep deviceName || true)
if grep -q NVIDIA <<< "$devices"; then
  exit 0
fi
gpus=$(nvidia-smi -L 2>/dev/null | sed 's/ *(UUID.*//' || true)
message="このPodのGPUではVulkanが使えません。
Spirula StudioとLichtFeld Studioは正しく動きません。

GPU: ${gpus:-見つかりません}
"
if grep -q MIG <<< "$gpus"; then
  message+="
GPUが分割（MIG）されています。分割されていないGPUのPodを選んでください。"
fi
GTK_A11Y=none GSK_RENDERER=cairo exec zenity --warning --width=480 --title="GPUの確認" --text="$message"
