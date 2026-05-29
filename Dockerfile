# syntax=docker/dockerfile:1.6
#
# FS25 Steam Dedicated Server — Linux / GE-Proton
#
# Strategy: bake OS deps + steamcmd into the image. GE-Proton (~490 MB) is
# downloaded at first container start into the persistent /data/proton volume
# so it survives image rebuilds without re-downloading. The Proton compat
# prefix lives on /data/proton_pfx and is initialized automatically on the
# first server launch (takes ~1-2 min, once).
#
# No Wine or winetricks installed in the image — GE-Proton ships its own.

FROM steamcmd/steamcmd:debian-12

ARG DEBIAN_FRONTEND=noninteractive

RUN set -eux; \
    dpkg --add-architecture i386; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        locales \
        tzdata \
        tini \
        procps \
        psmisc \
        xvfb \
        xauth \
        x11-utils \
        xdotool \
        python3 \
        libvulkan1 \
        mesa-vulkan-drivers \
        rsync \
        unzip \
        zip \
        strace \
        less \
        nano \
        x11vnc \
        dbus-x11 \
        steam; \
    rm -rf /var/lib/apt/lists/*; \
    sed -i '/en_US.UTF-8/s/^# //' /etc/locale.gen; \
    locale-gen; \
    dd if=/dev/urandom bs=16 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n' > /etc/machine-id

ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    LANGUAGE=en_US:en

RUN set -eux; \
    groupadd --system --gid 1000 steam; \
    useradd  --system --uid 1000 --gid 1000 \
             --home-dir /home/steam --create-home \
             --shell /bin/bash steam; \
    mkdir -p /data/steamcmd-config /data/game /data/savegame \
             /data/mods /data/proton /data/proton_pfx /data/logs; \
    chown -R steam:steam /home/steam /data

ENV DISPLAY=:99 \
    STEAM_INSTALL_DIR=/data/game \
    STEAM_CONFIG_DIR=/data/steamcmd-config \
    FS25_APPID=2300320 \
    FS25_SAVEGAME_DIR=/data/savegame \
    FS25_MODS_DIR=/data/mods \
    PROTON_DIR=/data/proton \
    STEAM_COMPAT_DATA_PATH=/data/proton_pfx \
    PROTON_NO_SANDBOX=1

# Pre-create X11 socket dir as root so Xvfb doesn't warn about ownership.
RUN mkdir -p /tmp/.X11-unix && chmod 1777 /tmp/.X11-unix

COPY --chown=steam:steam entrypoint.sh /usr/local/bin/entrypoint.sh
COPY --chown=steam:steam scripts/ /usr/local/bin/scripts/
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/scripts/*.sh

RUN ln -sf /usr/games/steam /usr/bin/steam

USER steam
WORKDIR /home/steam
ENV HOME=/home/steam \
    USER=steam

EXPOSE 10823/tcp 10823/udp 8080/tcp 8443/tcp

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
CMD ["server"]
