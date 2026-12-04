# cua-driver — the background desktop driver Hermes's Computer Use tool talks to
# over MCP (tools/computer_use/*, env override HERMES_CUA_DRIVER_CMD).
#
# Why a prebuilt archive rather than buildRustPackage: upstream trycua/cua ships
# per-platform Rust binaries and Hermes pins one exact version with a per-asset
# sha256 in its own lock (pm/lock.json -> "cua-driver": version 0.52.0). The URL
# and hash below are copied from that lock, so this derivation produces the same
# artifact `hermes computer-use install` would have fetched, but declaratively:
# no PM/pip step, and nothing downloaded at runtime.
#
# Bumping the pin means matching Hermes's own lock, not taking upstream's latest
# — the runtime contract check compares the binary's reported version.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  zlib,
  libX11,
  libXtst,
  libXi,
  libxcb,
  glib,
  gtk3,
  at-spi2-core,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "cua-driver";
  version = "0.52.0";

  src = fetchurl {
    url = "https://github.com/trycua/cua/releases/download/cua-driver-rs-v${finalAttrs.version}/cua-driver-rs-${finalAttrs.version}-linux-x86_64-binary.tar.gz";
    hash = "sha256-VcmexBdxcLGkQKXv1B5Vusrh6f4lfJbc2eW4HvkIUDY=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];

  # The driver is a dynamically linked Rust binary; these are what the Linux
  # build is expected to need (X11 input synthesis, GTK/GLib selection and
  # clipboard surfaces, AT-SPI for the accessibility tree). A missing library
  # shows up as an autoPatchelf "not found" error naming itself, which is the
  # list to extend.
  buildInputs = [
    stdenv.cc.cc.lib
    zlib
    libX11
    libXtst
    libXi
    libxcb
    glib
    gtk3
    at-spi2-core
  ];

  dontConfigure = true;
  dontBuild = true;

  # The archive unpacks to one directory holding `cua-driver`, plus an sdk/ tree
  # that only the Python/TypeScript clients use.
  unpackPhase = ''
    runHook preUnpack
    tar -xzf "$src"
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    bin=$(find . -maxdepth 2 -type f -name cua-driver | head -1)
    if [ -z "$bin" ]; then
      echo "cua-driver: no cua-driver binary in $src" >&2
      exit 1
    fi
    install -Dm755 "$bin" $out/bin/cua-driver
    runHook postInstall
  '';

  meta = {
    description = "Background desktop driver used by Hermes Computer Use";
    homepage = "https://github.com/trycua/cua";
    license = lib.licenses.asl20;
    mainProgram = "cua-driver";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
