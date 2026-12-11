#!/usr/bin/env bash
# Build an x86_64 Flatpak from packaging/flathub/com.micromagic.CAD.yaml.
#
# This downloads org.freedesktop.Sdk//25.08 (several GiB) and writes the
# bundle under dist/. It is separate from the compile scripts and is not
# run unless you start it.
#
#   bash packaging/flathub/build-flatpak.sh
#   bash packaging/flathub/build-flatpak.sh /path/to/com.micromagic.CAD.flatpak
#
# For a Flathub submission, change the manifest source from type:dir to
# the git tag you publish, then push the manifest to the Flathub repo.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
MANIFEST="$REPO/packaging/flathub/com.micromagic.CAD.yaml"
BUNDLE="${1:-$REPO/dist/com.micromagic.CAD.flatpak}"
STATE="${MMI_FLATPAK_STATE:-$REPO/dist/flathub-state}"
BUILD="${MMI_FLATPAK_BUILD:-$REPO/dist/flathub-build}"
OSTREE="${MMI_FLATPAK_REPO:-$REPO/dist/flathub-repo}"

if ! command -v flatpak-builder >/dev/null 2>&1; then
  echo "flatpak-builder is not on PATH." >&2
  exit 1
fi

mkdir -p "$(dirname "$BUNDLE")" "$STATE" "$OSTREE"
flatpak-builder --force-clean --arch=x86_64 \
  --state-dir="$STATE" \
  --repo="$OSTREE" \
  "$BUILD" \
  "$MANIFEST"
flatpak build-bundle --arch=x86_64 "$OSTREE" "$BUNDLE" com.micromagic.CAD
echo "wrote $BUNDLE"
