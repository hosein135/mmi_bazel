# Micro Magic CAD (Nix toolchain, Bazel build)

Nix prepares the compiler environment. Bazel compiles the CAD sources.

The toolchain derivation `.#bazel-env` installs gcc, GNU make, Python, Tcl, tar, m4, and the X11 headers and libraries, then writes those paths and the compiler flags into `bin/mmi-env-bash`. It does not compile MAX, SUE, or NST.

`bazel build //:mmi-vendor` runs that wrapper. The wrapper's shell executes `bazel/compile.sh`, which patches `vendor/mmi`, runs the existing makefiles, and installs the ELF 64-bit tools.

## Requirements

- x86_64 Linux (bare metal, a VM, or WSL2), or x64 Windows in an MSYS2 MINGW64 shell
- On Linux: Nix with flakes (Nix 2.28 or newer is fine) and a few GiB free on the first build, so Nix can fetch nixpkgs and Bazel can compile the tree
- On Windows: MinGW-w64 gcc, GNU make, and Python 3. `bash windows/build.sh DEST` compiles PE32+ binaries into `DEST/mmi`. That compile is separate from the installer scripts and needs several GiB of temporary space

Bazel 7 comes from the Nix shell and still targets x86_64 Linux. The Windows compile uses the same patched sources and links Tk's Win32 GDI layer instead of libX11. x64 Windows is LLP64 (`long` is 32 bits), so pointer-sized values stay in `intptr_t`.

## Build

```bash
bash build.sh
```

That is:

```bash
nix develop --command bazel build //:mmi-vendor
```

The first Bazel invocation runs `nix build .#bazel-env` to materialize the toolchain, then compiles. Later builds reuse the toolchain and recompile only when sources or the toolchain description change.

Installed tools:

```text
bazel-bin/mmi-vendor/mmi/bin/
```

`max.bin`, `sue.exe`, `nst`, `sue_tee`, `ext2spice`, `ext2sim`, `gemini`, `irsim`, `anXhelper`, and `edif2sue` are in that directory.

Toolchain only, without compiling CAD:

```bash
nix build .#bazel-env
# or, once Nix and Bazel are both on PATH:
bazel build //:bazel-env
```

nixpkgs is NixOS 25.05, pinned by `flake.lock`.

The previous all-in-Nix FHS runner is described in `README.nix-fhs.md`. This tree's flake no longer builds the CAD binaries itself.

## Installers

The installer scripts pack a tree that was already compiled. They do not compile the CAD tools.

Windows x64 MSI, from the `mmi` directory `windows/build.sh` wrote:

```powershell
powershell -File packaging\windows\build-msi.ps1 -Stage DEST\mmi -Out D:\MicroMagic-x64.msi
```

WiX Toolset 4 (`wix` on `PATH`) produces the MSI. The package is per-machine, x64, and adds MAX, SUE, and NST shortcuts.

Linux x64 Flatpak, for a local bundle or as the manifest to send to Flathub:

```bash
bash packaging/flathub/build-flatpak.sh
```

That downloads the Freedesktop 25.08 SDK and writes `dist/com.micromagic.CAD.flatpak`. The app id is `com.micromagic.CAD`.
