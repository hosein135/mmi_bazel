#!/usr/bin/env bash
# Assemble $out/mmi: flattened 2004 data + newly built ELF 64-bit tools.
set -euo pipefail
ROOT="${1:?extracted tree}"
OUT="${2:?nix $out}"
LAYOUT="${LAYOUT_SH:-$(cd "$(dirname "$0")" && pwd)/layout.sh}"

export LC_ALL=C
export LANG=C
export TZ=UTC

BIN_OS="${MMI_BIN_OS:-linux}"
OBJ_OS="${MMI_OBJ:-linux}"
LIBTAG="${MMI_LIBTAG:-x86_64-linux}"
OS_NAME="${MMI_OS:-linux}"

mmi_is_native() {
  local f="$1"
  [ -f "$f" ] && [ -x "$f" ] || return 1
  if [ "$OS_NAME" = windows ]; then
    return 0
  fi
  if ! command -v file >/dev/null 2>&1; then
    return 0
  fi
  file -L "$f" | grep -q 'ELF 64-bit'
}

# MinGW may leave the PE image as name.exe. Prefer the unsuffixed path.
mmi_first() {
  local f
  for f in "$@"; do
    if [ -f "$f" ]; then
      printf '%s\n' "$f"
      return 0
    fi
  done
  return 1
}
max_bin="$(mmi_first "$ROOT/src/max4.3.16/o/${OBJ_OS}/max" "$ROOT/src/max4.3.16/o/${OBJ_OS}/max.exe" || true)"
sue_bin="$(mmi_first "$ROOT/src/sue4.4/bin.${BIN_OS}/sue.exe" "$ROOT/src/sue4.4/bin.${BIN_OS}/sue" || true)"
nst_bin="$(mmi_first "$ROOT/src/nst2.4/bin.${BIN_OS}/nst" "$ROOT/src/nst2.4/bin.${BIN_OS}/nst.exe" || true)"

missing=0
for src in "$max_bin" "$sue_bin" "$nst_bin"; do
  name=$(basename "$src")
  if [ ! -x "$src" ]; then
    echo "install: missing $name ($src)" >&2
    missing=1
  elif ! mmi_is_native "$src"; then
    echo "install: $name is not a native 64-bit binary" >&2
    file -L "$src" >&2 || true
    missing=1
  fi
done
if [ "$missing" != 0 ]; then
  echo "install: x86_64 tools failed to build (see log)." >&2
  exit 1
fi

mkdir -p "$OUT/mmi"
# Data/scripts/tech only — not source, not prebuilt bindir ELFs.
epoch="${SOURCE_DATE_EPOCH:-315532800}"
( cd "$ROOT" && tar --sort=name \
    --mtime="@${epoch}" \
    --owner=0 --group=0 --numeric-owner \
    --exclude='./src' \
    --exclude='./bin' \
    --exclude='./.x64-bin' \
    -cf - \
    . ) | ( cd "$OUT/mmi" && tar -xf - )

bash "$LAYOUT" "$OUT/mmi"

bindir="$OUT/mmi/bin"
mkdir -p "$bindir"

install_bin() {
  local src="$1" dest="$2"
  [ -e "$src" ] || return 0
  if mmi_is_native "$src"; then
    install -Dm755 "$src" "$dest"
    file "$dest" || true
  elif [ -f "$src" ] && { [ "$OS_NAME" = windows ] || { command -v file >/dev/null 2>&1 && ! file -L "$src" | grep -q ELF; }; }; then
    install -Dm755 "$src" "$dest"
  fi
}

install_bin "$max_bin" "$bindir/max.bin"
if [ "$OS_NAME" = windows ]; then
  install_bin "$max_bin" "$bindir/max.exe"
fi
install_bin "$sue_bin" "$bindir/sue.exe"
install_bin "$nst_bin" "$bindir/nst"
if [ "$OS_NAME" = windows ]; then
  install_bin "$nst_bin" "$bindir/nst.exe"
fi

if [ -x "$bindir/max.bin" ]; then
  cat > "$bindir/max" << 'EOF'
#!/bin/sh
export MN_BIN_DIR="${MN_BIN_DIR:-bin.linux}"
exec "$(dirname "$0")/max.bin" "$@"
EOF
  chmod +x "$bindir/max"
fi

maxtcl_src="$ROOT/src/max4.3.16/maxtcl"
if [ -d "$maxtcl_src" ]; then
  mkdir -p "$OUT/mmi/max"
  cp -a "$maxtcl_src" "$OUT/mmi/max/"
  echo "install: maxtcl -> $OUT/mmi/max/maxtcl"
fi

fonts_src="$ROOT/src/utils/mmi_local/max/fonts"
if [ -d "$fonts_src" ]; then
  mkdir -p "$OUT/mmi/max/fonts"
  cp -a "$fonts_src"/. "$OUT/mmi/max/fonts/"
  if command -v mkfontdir >/dev/null 2>&1; then
    (cd "$OUT/mmi/max/fonts" && mkfontdir . 2>/dev/null || true)
    if [ -n "${SORT_FONT_INDEX_SH:-}" ] && [ -f "${SORT_FONT_INDEX_SH}" ]; then
      bash "${SORT_FONT_INDEX_SH}" "$OUT/mmi/max/fonts"
    fi
  fi
  echo "install: max fonts -> $OUT/mmi/max/fonts"
fi

for aux in ext2spice ext2sim gemini irsim anXhelper; do
  found=$(LC_ALL=C find "$ROOT/src/max4.3.16/o" -type f -name "$aux" | LC_ALL=C sort | head -1)
  if [ -z "$found" ]; then
    echo "install: missing maxaux binary $aux" >&2
    exit 1
  fi
  install_bin "$found" "$bindir/$aux"
  if [ ! -x "$bindir/$aux" ]; then
    echo "install: failed to install $aux" >&2
    exit 1
  fi
done

e2s=""
for cand in \
  "$ROOT/src/edif2sue1.2.12/edif2sue.${BIN_OS}" \
  "$ROOT/src/edif2sue1.2.12/edif2sue.linux" \
  "$ROOT/src/edif2sue1.2.12/edif2sue.exe" \
  "$ROOT/src/edif2sue1.2.12/edif2sue"; do
  if [ -x "$cand" ]; then
    e2s="$cand"
    break
  fi
done
if [ -z "$e2s" ]; then
  echo "install: missing edif2sue" >&2
  exit 1
fi
install_bin "$e2s" "$bindir/edif2sue"
if [ "$OS_NAME" = windows ]; then
  install_bin "$e2s" "$bindir/edif2sue.exe"
fi

sue_tee_bin="$(mmi_first "$ROOT/src/sue4.4/bin.${BIN_OS}/sue_tee" "$ROOT/src/sue4.4/bin.${BIN_OS}/sue_tee.exe" || true)"
install_bin "$sue_tee_bin" "$bindir/sue_tee"
if [ "$OS_NAME" = windows ]; then
  install_bin "$sue_tee_bin" "$bindir/sue_tee.exe"
fi
if [ ! -x "$bindir/sue_tee" ]; then
  echo "install: missing sue_tee" >&2
  exit 1
fi

if [ -f "$OUT/mmi/max/tech/tech_target/make_tech" ]; then
  ln -sfn ../max/tech/tech_target/make_tech "$bindir/make_tech"
elif [ -f "$ROOT/src/max4.3.16/proto/tech/tech_target/make_tech" ]; then
  install -Dm755 "$ROOT/src/max4.3.16/proto/tech/tech_target/make_tech" "$bindir/make_tech"
else
  echo "install: missing make_tech" >&2
  exit 1
fi

# make_tech compiles .tech → .tech27 with mmi_cpp | mmi_m4 (old i486 ELFs).
# Wrap the clang preprocessor and GNU m4.
cat > "$bindir/mmi_cpp" << 'EOF'
#!/bin/bash
cpp_bin="$(command -v cpp || true)"
if [ -z "$cpp_bin" ]; then
  cpp_bin="$(command -v clang || true)"
fi
if [ -z "$cpp_bin" ]; then
  echo "mmi_cpp: cpp/clang not on PATH (need clang in the CAD environment)" >&2
  exit 1
fi
args=()
case "$(basename "$cpp_bin")" in
  clang|clang-*) args+=(-E) ;;
esac
for a in "$@"; do
  if [ "$a" = "-traditional" ]; then
    args+=(-traditional-cpp)
  else
    args+=("$a")
  fi
done
# make_tech uses Tcl exec; any cpp warning on stderr is treated as failure.
exec "$cpp_bin" "${args[@]}" 2>/dev/null
EOF
chmod 755 "$bindir/mmi_cpp"
cat > "$bindir/mmi_m4" << 'EOF'
#!/bin/sh
m4_bin="$(command -v m4 || true)"
if [ -z "$m4_bin" ]; then
  echo "mmi_m4: m4 not on PATH (need GNU m4 in the CAD environment)" >&2
  exit 1
fi
exec "$m4_bin" "$@" 2>/dev/null
EOF
chmod 755 "$bindir/mmi_m4"

if [ -x "$ROOT/src/utils/bin.${LIBTAG}/tclsh" ] || [ -x "$ROOT/src/utils/bin.${LIBTAG}/tclsh.exe" ]; then
  tcl_src="$ROOT/src/utils/bin.${LIBTAG}/tclsh"
  [ -x "$tcl_src" ] || tcl_src="$ROOT/src/utils/bin.${LIBTAG}/tclsh.exe"
  install_bin "$tcl_src" "$bindir/mmi_tclsh"
  if [ "$OS_NAME" = windows ]; then
    install_bin "$tcl_src" "$bindir/mmi_tclsh.exe"
  fi
  cp -f "$bindir/mmi_tclsh" "$bindir/mmi_tclsh.8.0"
  chmod +x "$bindir/mmi_tclsh.8.0"
fi
if [ -x "$ROOT/src/utils/bin.${LIBTAG}/wish" ] || [ -x "$ROOT/src/utils/bin.${LIBTAG}/wish.exe" ]; then
  wish_src="$ROOT/src/utils/bin.${LIBTAG}/wish"
  [ -x "$wish_src" ] || wish_src="$ROOT/src/utils/bin.${LIBTAG}/wish.exe"
  install_bin "$wish_src" "$bindir/mmi_wish"
  if [ "$OS_NAME" = windows ]; then
    install_bin "$wish_src" "$bindir/mmi_wish.exe"
  fi
  cp -f "$bindir/mmi_wish" "$bindir/mmi_wish.8.0"
  chmod +x "$bindir/mmi_wish.8.0"
fi

cat > "$bindir/sue" << 'EOF'
#!/bin/sh
exec "$(dirname "$0")/sue.exe" "$@"
EOF
chmod +x "$bindir/sue"

# Versioned trees some scripts still name: same 64-bit binaries.
for pair in "sue:sue.exe" "nst:nst" "max:max.bin" "edif2sue:edif2sue"; do
  prod="${pair%%:*}"
  name="${pair##*:}"
  if [ -d "$OUT/mmi/$prod" ] && [ -x "$bindir/$name" ]; then
    mkdir -p "$OUT/mmi/$prod/bin"
    cp -f "$bindir/$name" "$OUT/mmi/$prod/bin/$(basename "$name")"
    if [ "$OS_NAME" = windows ]; then
      rm -rf "$OUT/mmi/$prod/bin.windows"
      mkdir -p "$OUT/mmi/$prod/bin.windows"
      cp -a "$OUT/mmi/$prod/bin/." "$OUT/mmi/$prod/bin.windows/"
    else
      ln -sfn bin "$OUT/mmi/$prod/bin.linux"
    fi
  fi
done
if [ -x "$bindir/max" ] && [ -d "$OUT/mmi/max/bin" ]; then
  cp -f "$bindir/max" "$OUT/mmi/max/bin/max"
fi
if [ -x "$bindir/sue" ] && [ -d "$OUT/mmi/sue/bin" ]; then
  cp -f "$bindir/sue" "$OUT/mmi/sue/bin/sue"
fi

if [ "$OS_NAME" = windows ]; then
  rm -rf "$OUT/mmi/bin.windows"
  mkdir -p "$OUT/mmi/bin.windows"
  cp -a "$bindir/." "$OUT/mmi/bin.windows/"
  # cmd launchers so a machine without MSYS can start the GUI tools.
  # MMI_TOOLS is the directory that contains bin/, lib/, and max/.
  for spec in "max:max.exe" "sue:sue.exe" "nst:nst.exe"; do
    cmd="${spec%%:*}"
    exe="${spec##*:}"
    cat > "$bindir/${cmd}.cmd" << EOF
@echo off
setlocal
set "MMI_TOOLS=%~dp0.."
set "TCL_LIBRARY=%MMI_TOOLS%\lib\tcl8.0"
set "TK_LIBRARY=%MMI_TOOLS%\lib\tk8.0"
set "PATH=%MMI_TOOLS%\\bin;%PATH%"
"%~dp0${exe}" %*
EOF
    cp -f "$bindir/${cmd}.cmd" "$OUT/mmi/bin.windows/${cmd}.cmd"
  done
  printf 'windows\n' > "$OUT/BINDIR"
else
  ln -sfn bin "$OUT/mmi/bin.linux"
  ln -sfn bin "$OUT/mmi/bin.i486-linux"
  printf 'linux\n' > "$OUT/BINDIR"
fi
printf '64\n' > "$OUT/BITS"

echo "install: native 64-bit tools in $bindir"
ls -la "$bindir"
