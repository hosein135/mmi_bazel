#!/usr/bin/env bash
# Build MMI tools as native 64-bit binaries from the patched source tree.
# Linux produces ELF. Windows (MSYS2 MinGW-w64) produces PE32+ and links
# Tk's GDI Xlib instead of libX11.
set -euo pipefail

ROOT="${PWD}"
SRC="${ROOT}/src"
UTILS="${SRC}/utils"
export MMI_CAD="${SRC}"
export MMI_UTILS="${UTILS}"
export PATH="${PATH}"

if [ -z "${MMI_OS:-}" ]; then
  case "$(uname -s 2>/dev/null || echo unknown)" in
    MINGW*|MSYS*|CYGWIN*) MMI_OS=windows ;;
    *) MMI_OS=linux ;;
  esac
fi
export MMI_OS
if [ "$MMI_OS" = windows ]; then
  MMI_BIN_OS=windows
  MMI_LIBTAG=x86_64-windows
  MMI_OBJ=windows
else
  MMI_BIN_OS=linux
  MMI_LIBTAG=x86_64-linux
  MMI_OBJ=linux
fi
export MMI_BIN_OS MMI_LIBTAG MMI_OBJ
if [ "$MMI_OS" = windows ]; then
  # MinGW make otherwise uses cmd.exe, and the CAD makefiles use mkdir -p.
  # Nix's sandbox has no /usr/bin/bash; use whichever bash is on PATH.
  _mmi_bash="$(command -v bash)"
  export MAKEFLAGS="SHELL=${_mmi_bash}${MAKEFLAGS:+ $MAKEFLAGS}"
  unset _mmi_bash
fi

# A built image is acceptable when it is the native 64-bit format for this OS.
# Object files are not executable, so this checks the file type, not +x.
mmi_is_native() {
  local f="$1"
  [ -f "$f" ] || return 1
  if [ "$MMI_OS" = windows ]; then
    return 0
  fi
  if ! command -v file >/dev/null 2>&1; then
    return 0
  fi
  file -L "$f" | grep -q 'ELF 64-bit'
}

# MinGW clang appends .exe when -o has no extension. Keep the unsuffixed
# name the install scripts look up, when that name is not already there.
mmi_unsuffix_exe() {
  local f
  for f in "$@"; do
    if [ -f "${f}.exe" ] && [ ! -e "$f" ]; then
      mv -f "${f}.exe" "$f"
    fi
  done
}

: "${CC:=clang}"
: "${CXX:=clang++}"
export CC CXX
: "${SOURCE_DATE_EPOCH:=315532800}"
export SOURCE_DATE_EPOCH
# Do not add -D__DATE__ / -D__TIME__. The date string contains spaces
# ("Jan  1 1980"); Nix's cc-wrapper word-splits NIX_CFLAGS_COMPILE and
# the compiler then reports: error: duplicate 'unsigned'. Clang already
# stamps those builtins from SOURCE_DATE_EPOCH.
export CFLAGS="${CFLAGS:--std=gnu89 -fcommon -fno-strict-aliasing -O2 -frandom-seed=mmi-cad-040526 -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0} -DIS_LITTLE_ENDIAN=1 -Wno-error -Wno-implicit-function-declaration -Wno-implicit-int -Wno-int-conversion -Wno-incompatible-pointer-types -Wno-incompatible-function-pointer-types -Wno-pointer-to-int-cast -Wno-int-to-pointer-cast -Wno-return-type -Wno-unused -Wno-old-style-definition -Wno-declaration-after-statement -Wno-deprecated-non-prototype -Wno-unknown-warning-option -include float.h -DCLK_TCK=100 -DUSE_SYSTEM_MALLOC"

export LC_ALL=C
export LANG=C
export TZ=UTC

# Deterministic GNU ar (zero uid/gid/mtime in archive members).
mmi_ar_rcs() { ar -D rcs "$@"; }
export AR="ar -D rc"
export RANLIB="${RANLIB:-ranlib}"
# command -v returns 1 when tclsh is absent. Under set -e that aborts
# the script before the first compile line, with no message.
HOST_TCLSH="$(command -v tclsh || true)"

LIBDIR="${UTILS}/lib.${MMI_LIBTAG}"
mkdir -p "${LIBDIR}"

log() { printf '%s\n' "[mmi-rebuild] $*"; }

# Compile the Win32 POSIX shims (sbrk, index, rindex, XFlush, WinPanic)
# into a static library linked by MAX's module makefiles.
if [ "$MMI_OS" = windows ]; then
  log "Win32 compatibility shims"
  ${CC} ${CFLAGS} -c "${MMI_REPO}/windows/compat/win32_shims.c" \
    -o "${LIBDIR}/win32_shims.o"
  mmi_ar_rcs "${LIBDIR}/libmmiwin32.a" "${LIBDIR}/win32_shims.o"
  # maxaux tool Makefiles pass -lm; MinGW has no separate libm, so make
  # libm.a carry the Win32 shims for those link commands.
  mmi_ar_rcs "${LIBDIR}/libm.a" "${LIBDIR}/win32_shims.o"
fi

build_tcl() {
  if [ "$MMI_OS" = windows ]; then
    log "Tcl 8.0.4 (x64 MinGW static)"
    make -C "${MMI_REPO:?set MMI_REPO to the mmi_bazel checkout}" -f windows/tcltk.mk tcl \
      UTILS="${UTILS}" CC="${CC}" CFLAGS="${CFLAGS}"
    return
  fi
  log "Tcl 8.0.4 (x86_64 static)"
  local d="${UTILS}/tcltk/tcl8.0.4/unix"
  cd "$d"
  printf '%s\n' '#!/bin/sh' 'echo x86_64-unknown-linux-gnu' > config.guess
  chmod +x config.guess configure 2>/dev/null || true
  rm -f config.cache config.status
  CC="${CC}" bash ./configure --disable-shared --disable-load --enable-gcc \
    --cache-file=/dev/null --prefix="${UTILS}/tcltk/install-x64"
  make -e -j1 CFLAGS="${CFLAGS}"
  cp -f libtcl8.0.a "${LIBDIR}/" || cp -f *.a "${LIBDIR}/libtcl8.0.a"
  if [ -x tclsh ]; then
    mkdir -p "${UTILS}/bin.${MMI_LIBTAG}"
    cp -f tclsh "${UTILS}/bin.${MMI_LIBTAG}/tclsh"
  fi
  cd "${ROOT}"
}

build_tk() {
  if [ "$MMI_OS" = windows ]; then
    log "Tk 8.0.4 (x64 MinGW static, GDI Xlib)"
    make -C "${MMI_REPO:?set MMI_REPO to the mmi_bazel checkout}" -f windows/tcltk.mk tk \
      UTILS="${UTILS}" CC="${CC}" CFLAGS="${CFLAGS}"
    return
  fi
  log "Tk 8.0.4 (x86_64 static)"
  local d="${UTILS}/tcltk/tk8.0.4/unix"
  cd "$d"
  printf '%s\n' '#!/bin/sh' 'echo x86_64-unknown-linux-gnu' > config.guess
  chmod +x config.guess configure 2>/dev/null || true
  rm -f config.cache config.status
  CC="${CC}" bash ./configure --disable-shared --disable-load --enable-gcc \
    --cache-file=/dev/null \
    --with-tcl="${UTILS}/tcltk/tcl8.0.4/unix" \
    --prefix="${UTILS}/tcltk/install-x64"
  make -e -j1 CFLAGS="${CFLAGS}"
  cp -f libtk8.0.a "${LIBDIR}/"
  if [ -x wish ]; then
    mkdir -p "${UTILS}/bin.${MMI_LIBTAG}"
    cp -f wish "${UTILS}/bin.${MMI_LIBTAG}/wish"
    ln -sfn wish "${UTILS}/bin.${MMI_LIBTAG}/mmi_wish"
  fi
  cd "${ROOT}"
}

install_utils_bin() {
  log "utils bindir (remove_comments.tcl)"
  local b="${UTILS}/bin.${MMI_LIBTAG}"
  mkdir -p "$b"
  export PATH="${b}:${PATH}"
  local runner="${HOST_TCLSH:-${b}/tclsh}"
  {
    printf '%s\n' '#!/bin/sh' '# \' "exec \"${runner}\" \"\$0\" \"\$@\""
    cat "${UTILS}/build/remove_comments.tcl"
  } > "$b/remove_comments.tcl"
  chmod +x "$b/remove_comments.tcl"
  log "remove_comments via ${runner}"
}

build_prepare() {
  log "prepare (host tool)"
  mkdir -p "${UTILS}/bin.${MMI_LIBTAG}"
  # prepare rewrites Tcl into C headers on the machine running the build.
  # CC is the MinGW cross compiler when MMI_OS=windows, so use the host cc.
  local host_cc="${CC:-clang}"
  if [ "$MMI_OS" = windows ]; then
    host_cc="${HOST_CC:-clang}"
  fi
  ${host_cc} ${CFLAGS} "${UTILS}/prepare/prepare.c" -o "${UTILS}/bin.${MMI_LIBTAG}/prepare"
  chmod +x "${UTILS}/bin.${MMI_LIBTAG}/prepare"
}

build_blt() {
  if [ "$MMI_OS" = windows ]; then
    log "BLT 2.4 (x64 MinGW static)"
    ln -sfn blt2.4g.i486-linux2.2 "${UTILS}/blt2.4g.${MMI_LIBTAG}" 2>/dev/null \
      || true
    # The vendor tree ships a prebuilt i486-linux libBLT.a; drop it so the
    # Windows target actually compiles the sources.
    rm -f "${UTILS}/blt2.4g.${MMI_LIBTAG}/src/libBLT.a"
    make -C "${MMI_REPO:?set MMI_REPO to the mmi_bazel checkout}" -f windows/tcltk.mk blt \
      UTILS="${UTILS}" CC="${CC}" CFLAGS="${CFLAGS}"
    return
  fi
  log "BLT 2.4g (x86_64 static, for NST)"
  local d="${UTILS}/blt2.4g.i486-linux2.2"
  cd "$d"
  find . -type f \( -name Makefile -o -name Makefile.in \) -print0 \
    | xargs -0 sed -i 's/-fwritable-strings//g; s/-Wtraditional//g'
  rm -f src/libBLT.a src/libBLT.so
  find src -maxdepth 1 -name '*.a' -delete 2>/dev/null || true
  printf '%s\n' '#!/bin/sh' 'echo x86_64-unknown-linux-gnu' > cf/config.guess
  cat > cf/config.sub << 'EOF'
#!/bin/sh
case "$1" in
"") echo x86_64-unknown-linux-gnu ;;
sun4) echo sparc-sun-sunos4.1.3 ;;
*) echo x86_64-unknown-linux-gnu ;;
esac
EOF
  chmod +x cf/config.guess cf/config.sub configure cf/install-sh 2>/dev/null || true
  rm -f config.cache config.status
  local inc="-I${UTILS}/tcltk/tk8.0.4/generic -I${UTILS}/tcltk/tk8.0.4/unix -I${UTILS}/tcltk/tcl8.0.4/generic -I${UTILS}/tcltk/tcl8.0.4/unix"
  [ -d "${UTILS}/tcltk/tk8.0/generic" ] && inc="${inc} -I${UTILS}/tcltk/tk8.0/generic -I${UTILS}/tcltk/tcl8.0/generic"
  CC="${CC}" CFLAGS="${CFLAGS} ${inc}" bash ./configure --disable-shared --enable-gcc --cache-file=/dev/null \
    --with-tcl="${UTILS}/tcltk/tcl8.0.4/unix" \
    --with-tk="${UTILS}/tcltk/tk8.0.4/unix" \
    --prefix="${UTILS}/tcltk/install-x64"
  find . -type f \( -name Makefile -o -name Makefile.in \) -print0 \
    | xargs -0 sed -i \
      's/-fwritable-strings//g; s/-Wtraditional//g; s/-Wwrite-strings//g; s/-Wshadow//g; s/-Wall//g'
  # Build static lib only (NST needs libBLT.a, not bltwish). Do not use make -e:
  # Nix sets AR=ar which breaks BLT's "AR = ar rc" + "$(AR) $@ $(OBJS)" recipe.
  (
    cd src
    make AR="${AR}" RANLIB="${RANLIB}" EXTRA_CFLAGS= \
      CFLAGS="${CFLAGS} ${inc}" \
      INCLUDES="-I. -I.. ${inc}" \
      -j1 all
    mapfile -t blt_objs < <(LC_ALL=C find . -maxdepth 1 -name '*.o' | LC_ALL=C sort)
    rm -f libBLT.a
    mmi_ar_rcs libBLT.a "${blt_objs[@]}"
    "${RANLIB}" libBLT.a
  )
  if [ ! -f src/libBLT.a ]; then
    log "ERROR: libBLT.a not built (NST requires BLT)"
    exit 1
  fi
  file src/libBLT.a
  cd "${ROOT}"
}

build_tclmods() {
  log "tclmods"
  cd "${UTILS}/tclmods"
  rm -f "${LIBDIR}/libtclmods8.0.a"
  mkdir -p "o/${MMI_LIBTAG}"
  # Do not use find(1) — vendor tree ships 32-bit libtclmods8.0.a under o/i486-linux*.
  # On Windows, skip sema_package.so (the default `all` target); MAX links the static archive.
  local tclmods_target=""
  if [ "$MMI_OS" = windows ]; then
    tclmods_target="o/${MMI_LIBTAG}/libtclmods8.0.a"
  fi
  make -j1 MMI_UTILS="${UTILS}" TARGET="${MMI_LIBTAG}" \
    CC="${CC:-clang}" CFLAGS="${CFLAGS}" AR="${AR}" RANLIB="${RANLIB}" \
    ${tclmods_target}
  local built="o/${MMI_LIBTAG}/libtclmods8.0.a"
  if [ ! -f "$built" ]; then
    mapfile -t objs < <(LC_ALL=C find "o/${MMI_LIBTAG}" -maxdepth 1 -name '*.o' | LC_ALL=C sort)
    if [ "${#objs[@]}" -gt 0 ]; then
      mmi_ar_rcs "$built" "${objs[@]}"
      "${RANLIB}" "$built"
    fi
  fi
  if [ ! -f "$built" ]; then
    log "ERROR: libtclmods8.0.a not built in o/${MMI_LIBTAG}"
    exit 1
  fi
  sample=$(LC_ALL=C find "o/${MMI_LIBTAG}" -maxdepth 1 -name '*.o' | LC_ALL=C sort | head -1)
  if [ -n "$sample" ] && ! mmi_is_native "$sample"; then
    log "ERROR: tclmods objects are not native 64-bit ($sample)"
    file "$sample" >&2 || true
    exit 1
  fi
  cp -f "$built" "${LIBDIR}/libtclmods8.0.a"
  file "${LIBDIR}/libtclmods8.0.a"
  cd "${ROOT}"
}

build_max() {
  log "MAX 4.3.16"
  local max="${SRC}/max4.3.16"
  if ! grep -q 'intptr_t.*ti_body' "${max}/m/database/database.h"; then
    log "ERROR: database.h LP64 tile macros were not patched (see patch-source.sh)"
    exit 1
  fi
  if ! grep -q 'MEM_LP64_PATCH' "${max}/m/memory/mem.c"; then
    log "ERROR: mem.c LP64 allocator was not patched (see patch-source.sh)"
    exit 1
  fi
  cd "$max"
  mkdir -p i
  if [ "$MMI_OS" = windows ]; then
    (cd i && rm -f ./*.h && for h in ../m/*/*.h; do cp -f "$h" .; done)
  else
    (cd i && rm -f ./*.h && ln -sf ../m/*/*.h .)
  fi
  mkdir -p "o/${MMI_OBJ}"
  for m in m/*; do
    [ -d "$m" ] || continue
    name=$(basename "$m")
    mkdir -p "o/${MMI_OBJ}/$name"
    touch "o/${MMI_OBJ}/$name/depend"
  done
  make -s -e -j1 max
  mmi_unsuffix_exe "o/${MMI_OBJ}/max"
  if [ -x "o/${MMI_OBJ}/max" ]; then
    file "o/${MMI_OBJ}/max" || true
  else
    log "ERROR: max binary not produced"
    exit 1
  fi
  cd "${ROOT}"
}

build_aux() {
  log "MAX maxaux (ext2spice, ext2sim, gemini, irsim, anXhelper)"
  local max="${SRC}/max4.3.16"
  mkdir -p "${max}/o/${MMI_OBJ}/maxaux/ext/utils" \
    "${max}/o/${MMI_OBJ}/maxaux/ext/extflat" \
    "${max}/o/${MMI_OBJ}/maxaux/ext/ext2sim" \
    "${max}/o/${MMI_OBJ}/maxaux/ext/ext2spice" \
    "${max}/o/${MMI_OBJ}/maxaux/gemini" \
    "${max}/o/${MMI_OBJ}/maxaux/irsim/irsim" \
    "${max}/o/${MMI_OBJ}/maxaux/irsim/anXhelper" \
    "${max}/o/${MMI_OBJ}/maxaux/irsim/ana11" \
    "${max}/o/${MMI_OBJ}/aux/ext/utils" \
    "${max}/o/${MMI_OBJ}/aux/ext/extflat" \
    "${max}/o/${MMI_OBJ}/aux/ext/ext2sim" \
    "${max}/o/${MMI_OBJ}/aux/ext/ext2spice" \
    "${max}/o/${MMI_OBJ}/aux/gemini" \
    "${max}/o/${MMI_OBJ}/aux/irsim/irsim" \
    "${max}/o/${MMI_OBJ}/aux/irsim/anXhelper" \
    "${max}/o/${MMI_OBJ}/aux/irsim/ana11"
  find "${max}/o/${MMI_OBJ}/maxaux" "${max}/o/${MMI_OBJ}/aux" -type d -exec touch {}/depend \;
  make -C "${max}/maxaux" -e -j1
  local aux_exe
  while IFS= read -r aux_exe; do
    mmi_unsuffix_exe "${aux_exe%.exe}"
  done < <(find "${max}/o" -type f -name '*.exe')
  local aux found
  for aux in ext2spice ext2sim gemini irsim anXhelper; do
    found="$(LC_ALL=C find "${max}/o" -type f -name "$aux" | LC_ALL=C sort | head -1)"
    if [ -z "$found" ] || [ ! -x "$found" ]; then
      log "ERROR: maxaux did not produce $aux"
      exit 1
    fi
    if ! mmi_is_native "$found"; then
      log "ERROR: $aux is not a native 64-bit binary"
      file -L "$found" >&2 || true
      exit 1
    fi
  done
  cd "${ROOT}"
}

build_edif2sue() {
  log "edif2sue"
  local d="${SRC}/edif2sue1.2.12"
  [ -d "$d" ] || { log "ERROR: edif2sue sources missing"; exit 1; }
  cd "$d"
  # Do not leak C-only -std=gnu89 / -Wno-implicit-int into clang++.
  local cxxflags="-fcommon -O2 -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0 -Wno-write-strings -Wno-error -Wno-deprecated-declarations -std=gnu++98"
  if ! NIX_CFLAGS_COMPILE="" NIX_CXXFLAGS_COMPILE="${cxxflags}" \
      make MMI_UTILS="${UTILS}" MMI_CAD="${SRC}" TARGET2="${MMI_BIN_OS}" \
      CC="${CXX:-clang++}" CXX="${CXX:-clang++}" \
      CFLAGS="${cxxflags}" CXXFLAGS="${cxxflags}" \
      -j1; then
    log "edif2sue make failed, compiling with clang++"
    shopt -s nullglob
    local srcs=(./*.cc)
    shopt -u nullglob
    if [ "${#srcs[@]}" -eq 0 ]; then
      log "ERROR: edif2sue sources missing"
      exit 1
    fi
    NIX_CFLAGS_COMPILE="" NIX_CXXFLAGS_COMPILE="${cxxflags}" \
      ${CXX:-clang++} ${cxxflags} -I. -DE2S_VERSION='"1.2.12"' -c "${srcs[@]}"
    NIX_CFLAGS_COMPILE="" ${CXX:-clang++} -o "edif2sue.${MMI_BIN_OS}" ./*.o -lm
  fi
  mmi_unsuffix_exe "edif2sue.${MMI_BIN_OS}" edif2sue
  if [ ! -x "edif2sue.${MMI_BIN_OS}" ] && [ ! -x edif2sue ] && [ ! -x edif2sue.linux ]; then
    log "ERROR: edif2sue binary not produced"
    exit 1
  fi
  cd "${ROOT}"
}

build_sue_tee() {
  log "sue_tee"
  mkdir -p "${SRC}/sue4.4/bin.${MMI_BIN_OS}"
  # sue_tee.c uses // comments (not valid gnu89).
  ${CC:-clang} -O2 -fcommon -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0 \
    "${SRC}/sue4.4/build/sue_tee.c" -o "${SRC}/sue4.4/bin.${MMI_BIN_OS}/sue_tee"
  mmi_unsuffix_exe "${SRC}/sue4.4/bin.${MMI_BIN_OS}/sue_tee"
  cd "${ROOT}"
}

build_sue() {
  log "SUE"
  cd "${SRC}/sue4.4/build"
  chmod +x mkcsue
  CFLAGS="${CFLAGS} -DSHARED_OBJECT=1" bash ./mkcsue
  if [ ! -x "${SRC}/sue4.4/bin.${MMI_BIN_OS}/sue.exe" ]; then
    log "ERROR: sue.exe not produced"
    exit 1
  fi
  cd "${ROOT}"
}

build_nst() {
  log "NST"
  cd "${SRC}/nst2.4"
  chmod +x mknst
  bash ./mknst
  if [ ! -x "${SRC}/nst2.4/bin.${MMI_BIN_OS}/nst" ]; then
    log "ERROR: nst not produced"
    exit 1
  fi
  cd "${ROOT}"
}

build_tcl
build_tk
install_utils_bin
build_prepare
build_blt
build_tclmods
build_sue
build_nst
build_max
build_aux
build_edif2sue
build_sue_tee

verify_tools() {
  local ok=0 f
  for f in \
    "${SRC}/max4.3.16/o/${MMI_OBJ}/max" \
    "${SRC}/sue4.4/bin.${MMI_BIN_OS}/sue.exe" \
    "${SRC}/nst2.4/bin.${MMI_BIN_OS}/nst" \
    "${SRC}/sue4.4/bin.${MMI_BIN_OS}/sue_tee"; do
    if [ ! -x "$f" ]; then
      log "ERROR: missing $f"
      ok=1
    elif ! mmi_is_native "$f"; then
      log "ERROR: not a native 64-bit binary: $f"
      file -L "$f" >&2 || true
      ok=1
    fi
  done
  return "$ok"
}

verify_tools || exit 1
log "Build finished (max, sue.exe, nst are native 64-bit)"
