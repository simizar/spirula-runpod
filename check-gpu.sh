#!/usr/bin/env bash
# Both applications need Vulkan on the NVIDIA GPU. Say so at login if it is missing.
# Without a display the NVIDIA driver reaches Vulkan through its EGL library, which
# start-desktop.sh hides from the desktop, so show it again for this query only.
devices=$(env -u DISPLAY -u __EGL_VENDOR_LIBRARY_FILENAMES \
  vulkaninfo --summary 2>/dev/null | grep deviceName || true)
if grep -q NVIDIA <<< "$devices"; then
  exit 0
fi
gpus=$(nvidia-smi -L 2>/dev/null | sed 's/ *(UUID.*//' || true)
message="NVIDIAのGPUでVulkanを使えることを確認できませんでした。
Spirula StudioとLichtFeld Studioが正しく動かない可能性があります。

GPU: ${gpus:-見つかりません}
"
if grep -q MIG <<< "$gpus"; then
  message+="
GPUが分割（MIG）されています。分割されていないGPUのPodを選んでください。"
fi
GTK_A11Y=none GSK_RENDERER=cairo exec zenity --warning --width=480 --title="GPUの確認" --text="$message"
