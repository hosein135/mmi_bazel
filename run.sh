#!/usr/bin/env bash
# Compile the CAD tools. After a successful build, put each tool that is
# not already on PATH into ~/.local/bin.
if [ "${BASH_SOURCE[0]}" != "$0" ]; then
  echo "run.sh: run ./run.sh instead of sourcing it." >&2
  return 1
fi

set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
cd "$ROOT"

nix_flake() {
  nix --extra-experimental-features "nix-command flakes" "$@"
}

# Write every error line from a build log to run-errors.txt beside this
# script, then print that file.
show_build_errors() {
  local log=$1
  local out="$ROOT/run-errors.txt"
  local body count label
  body=$(mktemp "$ROOT/.tmp-run-errors.XXXXXX")
  awk '
    function emit(s) {
      if (s != "" && !seen[s]++) print s
    }
    {
      prev = cur
      cur = $0
    }
    cur ~ /[Ee][Rr][Rr][Oo][Rr]:/ ||
    cur ~ /fatal error/ ||
    cur ~ /undefined reference/ ||
    cur ~ /collect2:/ ||
    cur ~ /make: \*\*\*/ ||
    cur ~ /failed with exit code/ ||
    cur ~ /builder for / {
      if (prev ~ /In function|In file included/) emit(prev)
      emit(cur)
    }
  ' "$log" > "$body"
  if [ ! -s "$body" ]; then
    {
      echo "# no error lines matched; last 120 lines of the build log"
      tail -n 120 "$log"
    } > "$body"
  fi
  count=$(wc -l < "$body" | tr -d ' ')
  if [ -n "${feature:-}" ]; then
    label="./run.sh --feature ${feature}"
  else
    label="./run.sh"
  fi
  {
    echo "# ${count} lines from ${label}"
    cat "$body"
  } > "$out"
  rm -f "$body"
  echo "run.sh: errors written to ${out}" >&2
  cat "$out" >&2
}

# Run a Nix command. On failure, pull each derivation log and write
# run-errors.txt beside this script.
run_nix() {
  local cmd=$1
  shift
  local log=$ROOT/.tmp-run-log
  local listed drv status
  : > "$log"
  set +e
  nix_flake "$cmd" --print-build-logs "$@" 2>&1 | tee "$log"
  status=$?
  set -e
  if [ "$status" -ne 0 ]; then
    listed=$(mktemp "$ROOT/.tmp-run-drvs.XXXXXX")
    grep -oE '/nix/store/[a-z0-9]+-[^[:space:]]+\.drv' "$log" | awk '!seen[$0]++' > "$listed" || true
    while IFS= read -r drv; do
      [ -n "$drv" ] || continue
      {
        echo
        echo "----- nix log ${drv} -----"
        nix_flake log "$drv" || true
      } >> "$log"
    done < "$listed"
    rm -f "$listed"
    show_build_errors "$log"
    rm -f "$log"
    exit "$status"
  fi
  rm -f "$log" "$ROOT/run-errors.txt"
}

usage() {
  cat << EOF
Usage: ./run.sh [--feature windows|flatpak]

  (no arguments)     Compile the Linux CAD tools and add them to ~/.local/bin
  --feature windows  Cross-compile and pack the x64 MSI (nix build .#windows-msi)
  --feature flatpak  Build the x64 Flatpak (nix run .#build-flatpak)

  If the build fails, every error line is written to ./run-errors.txt
EOF
}

feature=""
while [ $# -gt 0 ]; do
  case "$1" in
    --feature)
      if [ $# -lt 2 ]; then
        echo "run.sh: --feature needs windows or flatpak" >&2
        usage >&2
        exit 2
      fi
      feature="$2"
      shift 2
      ;;
    --feature=*)
      feature="${1#--feature=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "run.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -n "$feature" ]; then
  if ! command -v nix >/dev/null 2>&1; then
    echo "run.sh: nix is required for --feature ${feature}" >&2
    exit 1
  fi
  case "$feature" in
    windows|windows-msi)
      mkdir -p "$ROOT/dist"
      run_nix build --out-link "$ROOT/dist/windows-msi" .#windows-msi
      echo "MSI: $ROOT/dist/windows-msi/MicroMagic-x64.msi"
      exit 0
      ;;
    flatpak)
      MMI_REPO="$ROOT" run_nix run .#build-flatpak
      exit 0
      ;;
    *)
      echo "run.sh: unknown feature: ${feature}" >&2
      echo "run.sh: features are windows and flatpak" >&2
      exit 2
      ;;
  esac
fi

echo "Compiling CAD tools (Nix toolchain, Bazel build)"
linux_log="$ROOT/.tmp-run-log"
set +e
bash ./build.sh 2>&1 | tee "$linux_log"
linux_status=$?
set -e
if [ "$linux_status" -ne 0 ]; then
  show_build_errors "$linux_log"
  rm -f "$linux_log"
  exit "$linux_status"
fi
rm -f "$linux_log" "$ROOT/run-errors.txt"

bindir="$ROOT/bazel-bin/mmi-vendor/mmi/bin"
tools_root="$ROOT/bazel-bin/mmi-vendor/mmi"
importer="$ROOT/pdk/importer/importer"

if [ ! -d "$bindir" ]; then
  echo "run.sh: ${bindir} does not exist after the build." >&2
  exit 1
fi
if [ -z "${HOME:-}" ]; then
  echo "run.sh: HOME is not set, so the tools cannot be added to PATH." >&2
  exit 1
fi

dest="$HOME/.local/bin"
mkdir -p "$dest"

wrapper_tmp=""
cleanup() {
  if [ -n "${wrapper_tmp}" ]; then
    rm -f "${wrapper_tmp}"
  fi
}
trap cleanup EXIT

sh_quote() {
  local s=$1
  s=${s//\'/\'\\\'\'}
  printf "'%s'" "$s"
}

is_ours() {
  local f=$1 first second
  [ -f "$f" ] || return 1
  {
    IFS= read -r first || return 1
    IFS= read -r second || return 1
  } < "$f"
  [ "$first" = "#!/bin/sh" ] && [ "$second" = "# mmi-bazel-tool" ]
}

write_wrapper() {
  local src=$1 wrapper=$2 kind=$3
  wrapper_tmp=$(mktemp "${dest}/.mmi-tool.XXXXXX")
  {
    printf '%s\n' '#!/bin/sh' '# mmi-bazel-tool'
    if [ "$kind" = "cad" ]; then
      printf 'export MMI_TOOLS=%s\n' "$(sh_quote "$tools_root")"
      printf '%s\n' 'export MN_BIN_DIR="${MN_BIN_DIR:-bin.linux}"'
      if [ -d "$tools_root/lib/tcl8.0" ]; then
        printf 'export TCL_LIBRARY=%s\n' "$(sh_quote "$tools_root/lib/tcl8.0")"
      fi
      if [ -d "$tools_root/lib/tk8.0" ]; then
        printf 'export TK_LIBRARY=%s\n' "$(sh_quote "$tools_root/lib/tk8.0")"
      fi
      if [ -d "$tools_root/app-defaults" ]; then
        printf 'export XAPPLRESDIR=%s\n' "$(sh_quote "$tools_root/app-defaults")"
      fi
      if [ -d "$tools_root/max/fonts" ]; then
        printf 'export MMI_MAX_FONTS_DIR=%s\n' "$(sh_quote "$tools_root/max/fonts")"
      fi
      printf 'exec %s "$@"\n' "$(sh_quote "$src")"
    else
      printf 'exec sh %s "$@"\n' "$(sh_quote "$src")"
    fi
  } > "$wrapper_tmp"
  chmod 755 "$wrapper_tmp"
  mv -f "$wrapper_tmp" "$wrapper"
  wrapper_tmp=""
}

added=()
skipped=()
installed_ours=0

consider() {
  local src=$1 kind=$2 name existing wrapper was_present
  name=$(basename "$src")
  wrapper="${dest}/${name}"
  existing=$(type -P "$name" 2>/dev/null || true)
  if [ -n "$existing" ] && ! is_ours "$existing"; then
    skipped+=("$name")
    return 0
  fi
  if [ -e "$wrapper" ] && ! is_ours "$wrapper"; then
    echo "run.sh: ${name} is not on PATH, and ${wrapper} already exists. Left it alone." >&2
    return 0
  fi
  was_present=0
  if [ -n "$existing" ] || is_ours "$wrapper"; then
    was_present=1
  fi
  write_wrapper "$src" "$wrapper" "$kind"
  installed_ours=1
  if [ "$was_present" -eq 0 ]; then
    added+=("$name")
  fi
}

found=0
while IFS= read -r name; do
  [ -n "$name" ] || continue
  [ -x "${bindir}/${name}" ] || continue
  consider "${bindir}/${name}" cad
  found=1
done < <(LC_ALL=C find "$bindir" -maxdepth 1 \( -type f -o -type l \) -printf '%f\n' | LC_ALL=C sort)

if [ "$found" -eq 0 ]; then
  echo "run.sh: no executables in ${bindir}." >&2
  exit 1
fi

if [ -f "$importer" ]; then
  consider "$importer" importer
fi

on_path=0
case ":${PATH}:" in
  *":${dest}:"*) on_path=1 ;;
esac

# The block stays above bashrc's non-interactive "return", so
# "source ~/.bashrc" from this script actually updates PATH.
install_path_block() {
  local rc=$1 tmp body
  mkdir -p "$(dirname "$rc")"
  touch "$rc"
  tmp=$(mktemp)
  if grep -qF '# >>> mmi-bazel path >>>' "$rc"; then
    awk '
      $0 == "# >>> mmi-bazel path >>>" { skip=1; next }
      $0 == "# <<< mmi-bazel path <<<" { skip=0; next }
      !skip { print }
    ' "$rc" > "$tmp"
  else
    cat "$rc" > "$tmp"
  fi
  body=$(mktemp)
  cat > "$body" << 'EOF'
# >>> mmi-bazel path >>>
case ":${PATH}:" in
  *":${HOME}/.local/bin:"*) ;;
  *) PATH="${HOME}/.local/bin:${PATH}" ;;
esac
export PATH
# <<< mmi-bazel path <<<

EOF
  cat "$tmp" >> "$body"
  mv "$body" "$rc"
  rm -f "$tmp"
}

bashrc="$HOME/.bashrc"
parent_has_path=$on_path
if [ "$installed_ours" -eq 1 ] && [ "$parent_has_path" -eq 0 ]; then
  install_path_block "$bashrc"
  case "${SHELL:-}" in
    */zsh) install_path_block "${ZDOTDIR:-$HOME}/.zshrc" ;;
  esac
fi

if [ -f "$bashrc" ]; then
  set +e
  set +u
  set +o pipefail
  # Loaded at top level so a non-interactive "return" in bashrc does not
  # leave this script.
  source "$bashrc"
  set -euo pipefail
fi

case ":${PATH}:" in
  *":${dest}:"*) on_path=1 ;;
  *) on_path=0 ;;
esac

if [ ${#added[@]} -gt 0 ]; then
  echo "Added to PATH: ${added[*]}"
fi
if [ ${#skipped[@]} -gt 0 ]; then
  echo "Already on PATH: ${skipped[*]}"
fi
if [ ${#added[@]} -eq 0 ] && [ ${#skipped[@]} -eq 0 ] && [ "$parent_has_path" -eq 1 ]; then
  echo "CAD tools are already on PATH."
fi
if [ -f "$bashrc" ]; then
  echo "Sourced ${bashrc}."
fi
if [ "$parent_has_path" -eq 1 ] && [ ${#added[@]} -gt 0 ]; then
  echo "You can run them in this terminal."
elif [ "$parent_has_path" -eq 0 ] && [ "$installed_ours" -eq 1 ]; then
  echo "Open a new terminal to use the CAD tools."
fi
