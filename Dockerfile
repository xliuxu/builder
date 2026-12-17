ARG DEBIAN_SUITE=bookworm
FROM debian:${DEBIAN_SUITE} AS package-build
ARG HA_VERSION=2026.12.2
ARG PYTHON_VERSION=3.14.11
ARG UV_VERSION=0.13.17
ARG HA_LANGUAGES=all
ARG TARGETARCH
ENV DEBIAN_FRONTEND=noninteractive \
    UV_NO_CACHE=1 \
    UV_PYTHON_INSTALL_DIR=/opt/ha/python

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl xz-utils libffi8 libssl3 libjpeg62-turbo zlib1g \
    libsqlite3-0 libbz2-1.0 liblzma5 libreadline8 libncursesw6 libexpat1 \
    && rm -rf /var/lib/apt/lists/*

RUN curl -LsSf https://astral.sh/uv/install.sh | env UV_VERSION="${UV_VERSION}" UV_NO_MODIFY_PATH=1 sh
ENV PATH="/root/.local/bin:$PATH"
RUN uv python install "${PYTHON_VERSION}" && \
    uv venv --python "${PYTHON_VERSION}" /opt/ha/venv && \
    uv pip install --python /opt/ha/venv/bin/python --only-binary=:all: \
      --no-binary pyric "homeassistant==${HA_VERSION}"

RUN HA_LANGUAGES="${HA_LANGUAGES}" /opt/ha/venv/bin/python - <<'PY'
from pathlib import Path
import os

root = Path("/opt/ha/venv/lib/python3.14/site-packages/homeassistant/components")
raw = os.environ["HA_LANGUAGES"].strip()
if raw.casefold() != "all":
    aliases = {"zh_cn": "zh-hans", "zh-cn": "zh-hans", "zh_hans": "zh-hans"}
    normalize = lambda value: aliases.get(value.strip().casefold(), value.strip().casefold())
    requested = {normalize(item) for item in raw.split(",") if item.strip()}
    if not requested:
        raise SystemExit("HA_LANGUAGES must be 'all' or a comma-separated locale list")
    available = {
        path.stem.casefold()
        for folder in root.rglob("translations")
        for path in folder.glob("*.json")
    }
    missing = requested - available
    if missing:
        raise SystemExit(f"Requested translation locales not found: {', '.join(sorted(missing))}")
    removed = kept = 0
    for folder in root.rglob("translations"):
        for path in folder.glob("*.json"):
            if normalize(path.stem) in requested:
                kept += 1
            else:
                path.unlink()
                removed += 1
    print(f"Home Assistant translations: kept {kept} files, removed {removed} files")
PY

RUN /opt/ha/venv/bin/python -m compileall -q /opt/ha/venv && \
    rm -rf /root/.cache /root/.local/bin/uv /root/.local/bin/uvx

RUN mkdir -p /pkg/DEBIAN /pkg/opt/ha /pkg/lib/systemd/system /pkg/usr/share/doc/homeassistant-bundle && \
    cp -a /opt/ha/python /opt/ha/venv /pkg/opt/ha/ && \
    printf 'Package: homeassistant-bundle\nVersion: %s-1\nSection: misc\nPriority: optional\nArchitecture: %s\nMaintainer: local-build\nDepends: adduser, ca-certificates, tzdata, libffi8, libssl3 | libssl3t64, libjpeg62-turbo, zlib1g, libsqlite3-0, libbz2-1.0, liblzma5, libreadline8, libncursesw6, libexpat1, libstdc++6, libgcc-s1\nRecommends: avahi-daemon, bluez, ffmpeg, mosquitto\nDescription: Self-contained Home Assistant Core and Python runtime\n' "${HA_VERSION}" "${TARGETARCH}" > /pkg/DEBIAN/control && \
    printf '[Unit]\nDescription=Home Assistant Core\nAfter=network-online.target dbus.service\nWants=network-online.target\n\n[Service]\nType=simple\nUser=homeassistant\nGroup=homeassistant\nEnvironment=HOME=/var/lib/homeassistant\nWorkingDirectory=/var/lib/homeassistant\nExecStart=/opt/ha/venv/bin/hass -c /var/lib/homeassistant\nRestart=on-failure\nRestartSec=5\n\n[Install]\nWantedBy=multi-user.target\n' > /pkg/lib/systemd/system/homeassistant.service && \
    printf '#!/bin/sh\nset -e\ninstall -d -m 0750 /var/lib/homeassistant\nif ! getent passwd homeassistant >/dev/null; then\n  adduser --system --group --home /var/lib/homeassistant --no-create-home homeassistant\nfi\nchown homeassistant:homeassistant /var/lib/homeassistant\nif command -v systemctl >/dev/null 2>&1; then\n  systemctl enable homeassistant.service >/dev/null 2>&1 || true\n  if [ -d /run/systemd/system ]; then systemctl daemon-reload; systemctl start homeassistant.service || true; fi\nfi\n' > /pkg/DEBIAN/postinst && \
    printf '#!/bin/sh\nset -e\ncase "${1:-}" in\n  remove|deconfigure)\n    if command -v systemctl >/dev/null 2>&1; then\n      if [ -d /run/systemd/system ]; then systemctl stop homeassistant.service || true; fi\n      systemctl disable homeassistant.service >/dev/null 2>&1 || true\n    fi\n    ;;\nesac\nexit 0\n' > /pkg/DEBIAN/prerm && \
    chmod 0755 /pkg/DEBIAN/postinst /pkg/DEBIAN/prerm && \
    printf 'Home Assistant bundle %s\n' "${HA_VERSION}" > /pkg/usr/share/doc/homeassistant-bundle/version

RUN mkdir -p /out && dpkg-deb --root-owner-group -Zgzip --build /pkg \
    "/out/homeassistant-bundle_${HA_VERSION}-1_${TARGETARCH}.deb"

FROM scratch AS artifact
COPY --from=package-build /out/ /
