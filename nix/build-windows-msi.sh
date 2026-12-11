#!/usr/bin/env bash
# Pack an already-installed mmi tree into an x64 MSI with Nix's msitools
# (wixl / wixl-heat). Does not compile.
set -euo pipefail

STAGE="${1:?path to the mmi directory (contains bin/, lib/, max/)}"
OUT="${2:?output .msi path}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WXS="${ROOT}/packaging/windows/wixl.wxs"

for tool in wixl wixl-heat find; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "build-windows-msi: ${tool} is not on PATH (Nix package: msitools)" >&2
    exit 1
  fi
done

STAGE="$(cd "$STAGE" && pwd)"
for name in max.exe sue.exe nst.exe max.cmd sue.cmd nst.cmd; do
  if [ ! -f "${STAGE}/bin/${name}" ]; then
    echo "build-windows-msi: missing ${STAGE}/bin/${name}" >&2
    exit 1
  fi
done

heat="$(mktemp)"
cleanup() { rm -f "$heat"; }
trap cleanup EXIT

# wixl-heat reads the file list on stdin. The prefix is stripped so the
# MSI tree starts at bin/, lib/, max/ under Program Files.
find "$STAGE" -print | wixl-heat \
  -p "${STAGE}/" \
  --directory-ref INSTALLDIR \
  --component-group MmiFiles \
  --var var.SourceDir \
  --win64 > "$heat"

mkdir -p "$(dirname "$OUT")"
wixl \
  -D "SourceDir=${STAGE}" \
  --arch x64 \
  -o "$OUT" \
  "$WXS" \
  "$heat"
echo "wrote $OUT"
