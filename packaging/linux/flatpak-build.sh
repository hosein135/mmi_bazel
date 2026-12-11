#!/usr/bin/env bash
# Compile and install into /app. flatpak-builder runs this inside the
# Freedesktop SDK. It does not download a runtime and it does not
# produce a .flatpak bundle; packaging/flathub/build-flatpak.sh does.
set -euo pipefail

if [ ! -d /app ] && [ -z "${PREFIX:-}" ]; then
  echo "flatpak-build.sh installs into /app and is meant to run inside flatpak-builder." >&2
  echo "On a host machine, run packaging/flathub/build-flatpak.sh (that downloads the SDK)." >&2
  exit 1
fi

ROOT="$(pwd)"
PREFIX="${PREFIX:-/app}"
WORK="${ROOT}/.flatpak-work"

unset CFLAGS CXXFLAGS NIX_CFLAGS_COMPILE NIX_CXXFLAGS_COMPILE || true

export MMI_REPO="$ROOT"
export MMI_OS=linux
export MMI_BIN_OS=linux
export PATCH_INTPTR="$ROOT/nix/rebuild/patch-intptr.py"
export PATCH_PCCTS_H="$ROOT/nix/rebuild/pccts-h"
export LAYOUT_SH="$ROOT/nix/rebuild/layout.sh"
export SORT_FONT_INDEX_SH="$ROOT/nix/x11/sort-font-index.sh"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-315532800}"

rm -rf "$WORK"
mkdir -p "$WORK"
cp -a "$ROOT/vendor/mmi/." "$WORK/"
bash "$ROOT/nix/rebuild/patch-source.sh" "$WORK"
(
  cd "$WORK"
  bash "$ROOT/nix/rebuild/build.sh"
)
bash "$ROOT/nix/rebuild/install.sh" "$WORK" "$PREFIX"

mkdir -p "$PREFIX/bin" \
  "$PREFIX/share/applications" \
  "$PREFIX/share/metainfo" \
  "$PREFIX/share/icons/hicolor/scalable/apps"

for cmd in max sue nst; do
  cat > "$PREFIX/bin/$cmd" << EOF
#!/bin/sh
export MMI_TOOLS="\${MMI_TOOLS:-${PREFIX}/mmi}"
export TCL_LIBRARY="\${TCL_LIBRARY:-\$MMI_TOOLS/lib/tcl8.0}"
export TK_LIBRARY="\${TK_LIBRARY:-\$MMI_TOOLS/lib/tk8.0}"
export PATH="\$MMI_TOOLS/bin:\$PATH"
exec "\$MMI_TOOLS/bin/${cmd}" "\$@"
EOF
  chmod 755 "$PREFIX/bin/$cmd"
done

for id in com.micromagic.CAD com.micromagic.CAD.SUE com.micromagic.CAD.NST; do
  install -Dm644 "$ROOT/packaging/flathub/${id}.desktop" \
    "$PREFIX/share/applications/${id}.desktop"
done
install -Dm644 "$ROOT/packaging/flathub/com.micromagic.CAD.metainfo.xml" \
  "$PREFIX/share/metainfo/com.micromagic.CAD.metainfo.xml"
install -Dm644 "$ROOT/packaging/flathub/com.micromagic.CAD.svg" \
  "$PREFIX/share/icons/hicolor/scalable/apps/com.micromagic.CAD.svg"
for extra in com.micromagic.CAD.SUE com.micromagic.CAD.NST; do
  install -Dm644 "$ROOT/packaging/flathub/com.micromagic.CAD.svg" \
    "$PREFIX/share/icons/hicolor/scalable/apps/${extra}.svg"
done
