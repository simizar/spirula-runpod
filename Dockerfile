# Built by Dockerfile.lichtfeld; the workflow passes the exact image reference.
ARG LICHTFELD_IMAGE
FROM ${LICHTFELD_IMAGE} AS lichtfeld

FROM runpod/pytorch:1.5.0-cu1281-torch280-ubuntu2404

ENV DEBIAN_FRONTEND=noninteractive
ENV NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics,display

RUN apt-get update && apt-get install -y \
    git cmake ninja-build build-essential \
    pkg-config python3 rclone \
    libvulkan-dev vulkan-tools \
    libgl1-mesa-dev libx11-dev \
    libxrandr-dev libxinerama-dev \
    libxcursor-dev libxi-dev \
    libwayland-dev libwayland-bin \
    wayland-protocols libxkbcommon-dev \
    xfce4 xfce4-terminal dbus-x11 \
    xauth x11-xserver-utils \
    ffmpeg curl wget ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt

# To update Spirula Studio: change the tag and commit together.
ARG SPIRULA_TAG=v2026.12.15
ARG SPIRULA_COMMIT=3b01378e8a610346d39dd8b895a4cf7fc052a856
RUN git clone --depth 1 --branch "$SPIRULA_TAG" \
      https://github.com/harry7557558/spirula-studio.git \
    && cd spirula-studio \
    && test "$(git rev-parse HEAD)" = "$SPIRULA_COMMIT" \
    && bash build_develop.bash -DSS_BACKEND=vulkan \
    && ln -s /opt/spirula-studio/build_vulkan/spirula /usr/local/bin/spirula

# Install KasmVNC 1.5.0 for Ubuntu 24.04
RUN python3 - <<'PY'
import json
import urllib.request

url = "https://api.github.com/repos/kasmtech/KasmVNC/releases/tags/v1.5.0"
req = urllib.request.Request(
    url, headers={"User-Agent": "spirula-runpod-build"}
)

with urllib.request.urlopen(req) as response:
    release = json.load(response)

matches = [
    asset for asset in release["assets"]
    if "noble" in asset["name"].lower()
    and "amd64" in asset["name"].lower()
    and asset["name"].endswith(".deb")
]

if len(matches) != 1:
    raise RuntimeError(
        f"Expected one Noble amd64 package, found: {matches}"
    )

download_url = matches[0]["browser_download_url"]
print("Downloading:", matches[0]["name"])
urllib.request.urlretrieve(download_url, "/tmp/kasmvnc.deb")
PY

RUN apt-get update && \
    apt-get install -y /tmp/kasmvnc.deb && \
    rm -f /tmp/kasmvnc.deb && \
    rm -rf /var/lib/apt/lists/*


# Mozilla's native DEB avoids Ubuntu's snap transition package.
# Keep this after the expensive, unchanged Spirula/KasmVNC layers.
RUN apt-get update \
    && apt-get install -y gnupg fonts-noto-cjk \
    && install -d -m 0755 /etc/apt/keyrings \
    && curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg \
       -o /etc/apt/keyrings/packages.mozilla.org.asc \
    && test "$(gpg --show-keys --with-colons /etc/apt/keyrings/packages.mozilla.org.asc | awk -F: '$1 == "fpr" {print $10; exit}')" = "35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3" \
    && printf '%s\n' 'deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main' > /etc/apt/sources.list.d/mozilla.list \
    && printf '%s\n' 'Package: *' 'Pin: origin packages.mozilla.org' 'Pin-Priority: 1000' '' 'Package: firefox' 'Pin: release o=Ubuntu' 'Pin-Priority: -1' > /etc/apt/preferences.d/mozilla \
    && apt-get update \
    && apt-get install -y firefox firefox-l10n-ja \
    && firefox --version \
    && test -x /usr/lib/firefox/firefox-bin \
    && rm -rf /var/lib/apt/lists/*

# LichtFeld Studio bundles its CUDA and vcpkg libraries; these come from Ubuntu.
RUN apt-get update \
    && apt-get install -y libgtk-3-0t64 libglu1-mesa libegl1 libdecor-0-0 \
       libibus-1.0-5 libdbus-1-3 libsystemd0 libxkbcommon0 libxss1 zenity \
    && rm -rf /var/lib/apt/lists/*
COPY --from=lichtfeld /opt/lichtfeld /opt/lichtfeld

# Create desktop user
RUN useradd -m -s /bin/bash studio \
    && usermod -aG ssl-cert studio

EXPOSE 8444


# Copy desktop startup script
COPY start-desktop.sh /usr/local/bin/start-desktop.sh
COPY init-rclone.py /usr/local/bin/init-rclone.py
COPY download-gdrive.sh /usr/local/bin/download-gdrive.sh
COPY lichtfeld.sh /usr/local/bin/lichtfeld
COPY trust-desktop-icons.sh /usr/local/bin/trust-desktop-icons.sh
COPY desktop/spirula-studio.desktop desktop/lichtfeld-studio.desktop /usr/share/applications/
COPY desktop/trust-desktop-icons.desktop /etc/xdg/autostart/

RUN chmod 0755 /usr/local/bin/start-desktop.sh /usr/local/bin/download-gdrive.sh \
      /usr/local/bin/lichtfeld /usr/local/bin/trust-desktop-icons.sh

# Start KasmVNC automatically
CMD ["/usr/local/bin/start-desktop.sh"]

