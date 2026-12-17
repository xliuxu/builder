#!/bin/bash
set -euo pipefail

repo_root=$(cd "$(dirname "$0")" && pwd)
version=${HA_VERSION:-2026.12.2}
arch=${HA_ARCH:-arm64}
suite=${HA_SUITE:-bookworm}
languages=${HA_LANGUAGES:-all}
out="$repo_root/out/debs"
mkdir -p "$out"
rm -rf "$out/build"

docker buildx build --platform "linux/$arch" \
    --build-arg HA_VERSION="$version" \
    --build-arg DEBIAN_SUITE="$suite" \
    --build-arg HA_LANGUAGES="$languages" \
    --output "type=local,dest=$out/build" \
    -f "$repo_root/Dockerfile" "$repo_root"

deb="$out/build/homeassistant-bundle_${version}-1_${arch}.deb"
test -s "$deb"
mv "$deb" "$out/"
rmdir "$out/build"
dpkg-deb --info "$out/homeassistant-bundle_${version}-1_${arch}.deb"
