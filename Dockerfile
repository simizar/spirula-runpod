# The applications are built by Dockerfile.spirula, Dockerfile.lichtfeld and
# Dockerfile.lfsextra (files missing from LichtFeld's install);
# the workflow passes the exact image references.
ARG SPIRULA_IMAGE
ARG LICHTFELD_IMAGE
ARG LFSEXTRA_IMAGE
FROM ${SPIRULA_IMAGE} AS spirula
FROM ${LICHTFELD_IMAGE} AS lichtfeld
FROM ${LFSEXTRA_IMAGE} AS lfsextra

FROM ubuntu:24.04

SHELL ["/bin/bash", "-o", "pipefail", "-ec"]
ENV DEBIAN_FRONTEND=noninteractive
# Without a UTF-8 locale, dialogs and file names in Japanese fail.
ENV LANG=C.UTF-8
# The GPU host supplies the driver; these select which parts of it are mounted.
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics,display,video

# mesa-vulkan-drivers is left out on purpose: without a usable GPU the
# applications should say so instead of silently running on the CPU.
RUN apt-get update; \
    apt-get install -y --no-install-recommends \
      ca-certificates curl wget tini procps less nano unzip zip python3 rclone ffmpeg \
      xfce4 xfce4-terminal mousepad ristretto thunar-archive-plugin xarchiver \
      gvfs libglib2.0-bin dbus-x11 xauth x11-xserver-utils x11-utils xdg-utils zenity \
      adwaita-icon-theme fonts-dejavu-core fonts-noto-cjk \
      vulkan-tools libvulkan1 \
      libgl1 libglx-mesa0 libgl1-mesa-dri libegl1 libegl-mesa0 libgles2 libglu1-mesa \
      libx11-6 libxext6 libxrandr2 libxinerama1 libxcursor1 libxi6 libxfixes3 libxss1 \
      libxkbcommon0 libwayland-client0 libwayland-cursor0 libwayland-egl1 libdecor-0-0 \
      libgtk-3-0t64 libibus-1.0-5 libdbus-1-3 libsystemd0 libgomp1; \
    rm -rf /var/lib/apt/lists/*

ARG KASMVNC_SHA256=f599fe02e2175b9817b6165f74a5d2bebdc73118dde9181ba3410963bed7ae1e
RUN curl -fsSL -o /tmp/kasmvnc.deb \
      https://github.com/kasmtech/KasmVNC/releases/download/v1.5.0/kasmvncserver_noble_1.5.0_amd64.deb; \
    echo "$KASMVNC_SHA256  /tmp/kasmvnc.deb" | sha256sum -c -; \
    apt-get update; \
    apt-get install -y --no-install-recommends /tmp/kasmvnc.deb; \
    rm -rf /tmp/kasmvnc.deb /var/lib/apt/lists/*

# Lets Spirula draw its window on the GPU; see spirula.sh.
ARG VIRTUALGL_SHA256=df3f7788ce41b182a47c0d298e5cd6d2d63579522cb41825970b7726e825485e
RUN curl -fsSL -o /tmp/virtualgl.deb \
      https://github.com/VirtualGL/virtualgl/releases/download/3.1.5/virtualgl_3.1.5_amd64.deb; \
    echo "$VIRTUALGL_SHA256  /tmp/virtualgl.deb" | sha256sum -c -; \
    apt-get update; \
    apt-get install -y --no-install-recommends /tmp/virtualgl.deb; \
    rm -rf /tmp/virtualgl.deb /var/lib/apt/lists/*

# Mozilla's native DEB avoids Ubuntu's snap transition package.
RUN apt-get update; \
    apt-get install -y --no-install-recommends gnupg; \
    install -d -m 0755 /etc/apt/keyrings; \
    curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg \
      -o /etc/apt/keyrings/packages.mozilla.org.asc; \
    test "$(gpg --show-keys --with-colons /etc/apt/keyrings/packages.mozilla.org.asc | awk -F: '$1 == "fpr" && !seen++ {print $10}')" = "35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3"; \
    printf '%s\n' 'deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main' > /etc/apt/sources.list.d/mozilla.list; \
    printf '%s\n' 'Package: *' 'Pin: origin packages.mozilla.org' 'Pin-Priority: 1000' '' 'Package: firefox' 'Pin: release o=Ubuntu' 'Pin-Priority: -1' > /etc/apt/preferences.d/mozilla; \
    apt-get update; \
    apt-get install -y --no-install-recommends firefox firefox-l10n-ja; \
    test -x /usr/lib/firefox/firefox-bin; \
    rm -rf /var/lib/apt/lists/* /root/.gnupg

COPY --from=spirula /opt/spirula-studio /opt/spirula-studio
COPY --from=lichtfeld /opt/lichtfeld /opt/lichtfeld
COPY --from=lfsextra /opt/lichtfeld /opt/lichtfeld

RUN useradd -m -s /bin/bash studio; \
    usermod -aG ssl-cert studio

COPY --chmod=0755 start-desktop.sh init-rclone.py download-gdrive.sh upload-gdrive.sh restore-gdrive.sh stop-when-done.py \
  trust-desktop-icons.sh check-gpu.sh show-version.sh /usr/local/bin/
COPY --chmod=0755 spirula.sh /usr/local/bin/spirula
COPY --chmod=0755 lichtfeld.sh /usr/local/bin/lichtfeld
COPY --chmod=0644 desktop/spirula-studio.desktop desktop/lichtfeld-studio.desktop \
  desktop/gdrive-download.desktop desktop/gdrive-upload.desktop desktop/gdrive-restore.desktop desktop/stop-when-done.desktop desktop/image-version.desktop \
  /usr/share/applications/
COPY --chmod=0644 desktop/trust-desktop-icons.desktop desktop/check-gpu.desktop /etc/xdg/autostart/

# Shown on the desktop, and equal to the image's tag, so a Pod can be told apart.
# Last, because it differs in every build. The space lets the label wrap, not be cut.
ARG IMAGE_VERSION=unknown
RUN echo "$IMAGE_VERSION" > /etc/image-version; \
    sed -i "s/@VERSION@/${IMAGE_VERSION%-*} ${IMAGE_VERSION##*-}/" /usr/share/applications/image-version.desktop

WORKDIR /workspace
EXPOSE 8444

# tini reaps the processes that desktop applications leave behind.
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/usr/local/bin/start-desktop.sh"]
