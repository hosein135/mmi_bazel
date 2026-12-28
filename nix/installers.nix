# Installer packages for x86_64-linux.
#
# windows-msi cross-compiles with clang targeting mingwW64 and packs
# the tree with msitools (wixl / wixl-heat). The derivation stays a
# Linux build so `nix build .#windows-msi` runs on the Nix host.
#
# build-flatpak is a program. `nix run .#build-flatpak` uses Nix's
# flatpak and flatpak-builder; the Freedesktop SDK download happens then.
{ pkgs }:
let
  src = pkgs.lib.cleanSourceWith {
    src = ./..;
    filter = path: _type:
      let
        base = baseNameOf path;
      in
      !(
        base == ".git"
        || base == "dist"
        || base == "result"
        || pkgs.lib.hasPrefix "result-" base
      );
  };

  # Prefixed mingw tools, exposed as clang/clang++/ld/ar so the CAD
  # makefiles pick them up without a cross stdenv (whose .system is Windows).
  mingwBin = pkgs.runCommand "mmi-mingw-bin" {
    nativeBuildInputs = [
      pkgs.pkgsCross.mingwW64.buildPackages.llvmPackages.clang
      pkgs.pkgsCross.mingwW64.buildPackages.binutils
    ];
  } ''
    mkdir -p "$out/bin"
    link() {
      local name="$1" src
      src=$(command -v "x86_64-w64-mingw32-$name" || true)
      if [ -z "$src" ]; then
        src=$(command -v "$name" || true)
      fi
      if [ -n "$src" ]; then
        ln -s "$src" "$out/bin/$name"
      fi
    }
    for t in clang clang++ cpp ar as ld nm objcopy objdump ranlib strip; do
      link "$t"
    done
    if [ ! -x "$out/bin/cpp" ] && [ -x "$out/bin/clang" ]; then
      cat > "$out/bin/cpp" << 'EOF'
#!/bin/sh
exec clang -E "$@"
EOF
      chmod 755 "$out/bin/cpp"
    fi
    test -x "$out/bin/clang"
    test -x "$out/bin/clang++"
    test -x "$out/bin/ld"
    test -x "$out/bin/ar"
    "$out/bin/clang" -dumpmachine | grep -E 'mingw|w64'
  '';

  windows-msi = pkgs.llvmPackages.stdenv.mkDerivation {
    pname = "mmi-windows-msi";
    version = "4.3.16";
    inherit src;
    nativeBuildInputs = [
      mingwBin
      pkgs.llvmPackages.clang
      pkgs.python3
      pkgs.tcl
      pkgs.msitools
      pkgs.gnumake
      (pkgs.file.out or pkgs.file)
      pkgs.gawk
      pkgs.gnused
      pkgs.findutils
      pkgs.gnutar
      pkgs.diffutils
      pkgs.patch
      pkgs.perl
    ];
    dontConfigure = true;
    dontStrip = true;
    dontFixup = true;
    # Vendor config.guess/config.sub are not used for the MinGW build.
    dontUpdateAutotoolsGnuConfigScripts = true;
    hardeningDisable = [ "all" ];
    NIX_CFLAGS_COMPILE = "";
    NIX_LDFLAGS = "";
    buildPhase = ''
      runHook preBuild
      export MMI_OS=windows
      export CC=clang
      export CXX=clang++
      # build_prepare compiles a host tool that runs during the build.
      # mingwBin's clang is the cross compiler, so use the native clang.
      export HOST_CC="${pkgs.llvmPackages.clang}/bin/clang"
      export SOURCE_DATE_EPOCH="''${SOURCE_DATE_EPOCH:-315532800}"
      bash windows/build.sh "$TMPDIR/prefix"
      bash nix/build-windows-msi.sh "$TMPDIR/prefix/mmi" "$TMPDIR/MicroMagic-x64.msi"
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      cp -f "$TMPDIR/MicroMagic-x64.msi" "$out/MicroMagic-x64.msi"
      runHook postInstall
    '';
    meta = {
      description = "Micro Magic CAD x64 Windows MSI (mingw clang + msitools wixl)";
      platforms = [ "x86_64-linux" ];
    };
  };

  build-flatpak = pkgs.writeShellApplication {
    name = "mmi-build-flatpak";
    runtimeInputs = [
      pkgs.flatpak
      pkgs.flatpak-builder
      pkgs.ostree
    ];
    text = ''
      cd "''${MMI_REPO:?set MMI_REPO to the mmi_bazel checkout}"
      exec bash packaging/flathub/build-flatpak.sh "$@"
    '';
    meta = {
      description = "Build the x86_64 Flatpak with Nix's flatpak-builder";
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  inherit windows-msi build-flatpak;
}
