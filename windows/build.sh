#!/usr/bin/env bash
# Compile Micro Magic CAD as native x64 Windows binaries (PE32+).
#
# This is the compiler. It does not build an MSI. After it finishes,
# packaging/windows/build-msi.ps1 packs the tree it wrote.
#
# The compile needs a MinGW-w64 shell (MSYS2 "MINGW64") and several GiB
# of temporary space. It is not run from the packaging scripts.
#
#   pacman -S mingw-w64-x86_64-clang mingw-w64-x86_64-make python
#
# Usage:
#   bash windows/build.sh D:/mmi-prefix
#
# Binaries land in D:/mmi-prefix/mmi/bin. Set MMI_WORK to a roomy
# temporary directory if the default temp disk is small.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-}"
if [ -z "$DEST" ]; then
  echo "usage: bash windows/build.sh DEST" >&2
  echo "DEST is a prefix directory. The tools are installed at DEST/mmi." >&2
  echo "This script compiles. It does not create an MSI." >&2
  exit 2
fi

cc_bin="${CC:-clang}"
machine="$("$cc_bin" -dumpmachine 2>/dev/null || true)"
case "$machine" in
  *mingw*|*w64*) ;;
  *)
    echo "windows/build.sh: ${cc_bin} -dumpmachine is '${machine:-missing}'." >&2
    echo "Need a MinGW-w64 compiler (MSYS2 MINGW64, or Nix pkgsCross.mingwW64)." >&2
    exit 1
    ;;
esac
for tool in make python3 ar; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "windows/build.sh: $tool is not on PATH" >&2
    exit 1
  fi
done

# Cross-compile from Linux: the CAD makefiles choose config.windows from
# uname. The Nix host reports Linux, which would build the X11 config
# with the MinGW compiler. A PATH shim answers uname as MinGW.
if [ "$(uname -s 2>/dev/null || true)" = Linux ]; then
  MMI_UNAME_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mmi-uname.XXXXXX")"
  cat > "${MMI_UNAME_DIR}/uname" << 'EOF'
#!/bin/sh
case " ${*:-} " in
  *" -s "*|*" --kernel-name "*) printf '%s\n' MINGW64_NT ;;
  *" -m "*|*" --machine "*) printf '%s\n' x86_64 ;;
  *" -r "*|*" --kernel-release "*) printf '%s\n' 10.0.22621 ;;
  *)
    if [ $# -eq 0 ]; then
      printf '%s\n' MINGW64_NT
    else
      printf '%s\n' "MINGW64_NT 10.0.22621 x86_64"
    fi
    ;;
esac
EOF
  chmod +x "${MMI_UNAME_DIR}/uname"
  export PATH="${MMI_UNAME_DIR}:${PATH}"
fi

mkdir -p "$DEST"
DEST="$(cd "$DEST" && pwd)"
WORK="${MMI_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/mmi-win.XXXXXX")}"
cleanup() {
  rm -rf "$WORK"
  if [ -n "${MMI_UNAME_DIR:-}" ]; then
    rm -rf "$MMI_UNAME_DIR"
  fi
}
trap cleanup EXIT

echo "[mmi-win] copying sources to $WORK"
mkdir -p "$WORK"
cp -a "$REPO/vendor/mmi/." "$WORK/"

export MMI_REPO="$REPO"
export MMI_OS=windows
export PATCH_INTPTR="$REPO/nix/rebuild/patch-intptr.py"
export PATCH_PCCTS_H="$REPO/nix/rebuild/pccts-h"
export LAYOUT_SH="$REPO/nix/rebuild/layout.sh"
export SORT_FONT_INDEX_SH="$REPO/nix/x11/sort-font-index.sh"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-315532800}"

bash "$REPO/nix/rebuild/patch-source.sh" "$WORK"
(
  cd "$WORK"
  bash "$REPO/nix/rebuild/build.sh"
)
bash "$REPO/nix/rebuild/install.sh" "$WORK" "$DEST"
echo "[mmi-win] installed $DEST/mmi"
echo "[mmi-win] MSI (separate, does not compile): packaging/windows/build-msi.ps1 -Stage $DEST/mmi"
