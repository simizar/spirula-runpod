#!/usr/bin/env bash
# Spirula draws its window with OpenGL, which the desktop only offers in software.
# VirtualGL moves that drawing to the NVIDIA GPU. Commands such as "spirula train"
# have no window and start directly.
app=/opt/spirula-studio/spirula
if [[ $# -gt 0 || -z "${DISPLAY:-}" ]]; then
  exec "$app" "$@"
fi

nvidia_egl=${SPIRULA_EGL_VENDOR:-/usr/share/glvnd/egl_vendor.d/10_nvidia.json}
if [[ -r "$nvidia_egl" ]]; then
  # Try each GPU in a separate process, so that a driver crash only ends the test.
  for device in egl0 egl1 egl2 egl3 egl4 egl5 egl6 egl7; do
    info=$(__EGL_VENDOR_LIBRARY_FILENAMES=$nvidia_egl timeout 20 \
      vglrun -d "$device" /opt/VirtualGL/bin/glxinfo 2>/dev/null)
    renderer=$(sed -n 's/^OpenGL renderer string: //p' <<< "$info")
    if [[ "$renderer" == ${SPIRULA_GL_RENDERER:-*NVIDIA*} ]]; then
      echo "Drawing the window with: $renderer ($device)"
      export __EGL_VENDOR_LIBRARY_FILENAMES=$nvidia_egl
      exec vglrun -d "$device" "$app"
    fi
  done
fi
echo 'Drawing the window in software: OpenGL on the NVIDIA GPU is not available.' >&2
exec "$app"
