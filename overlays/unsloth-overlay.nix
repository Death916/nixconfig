# nixpkgs-unstable only packages v0.1.920-beta, so fetch upstream's released
# binary for the version we want instead of compiling. The release .deb is
# GPU-agnostic: the app bootstraps its Python/PyTorch runtime (~/.unsloth/studio)
# on first launch and picks CUDA/ROCm wheels by detection.
#
# The FHS wrapper is still required: the binary dynamically links webkitgtk 4.1,
# gtk3 and libsoup3 and expects a normal FHS layout at runtime.
final: prev:
let
  version = "0.1.931-beta";

  src = prev.fetchurl {
    url = "https://github.com/unslothai/unsloth/releases/download/v${version}/Unsloth-Desktop-Ubuntu.deb";
    hash = "sha256-V5feZL+GJ4VNOOH7DXTKwBot6+3wOo3Aa+VW1rlt4/Y=";
  };

  unwrapped = prev.stdenvNoCC.mkDerivation {
    pname = "unsloth-desktop-unwrapped";
    inherit version src;

    nativeBuildInputs = [ prev.dpkg ];

    dontConfigure = true;
    dontBuild = true;
    unpackPhase = "dpkg-deb -x $src .";
    installPhase = ''
      runHook preInstall
      mkdir -p $out/bin $out/share
      install -Dm755 usr/bin/unsloth-studio $out/bin/unsloth-studio
      cp -r usr/share/applications usr/share/icons $out/share/
      runHook postInstall
    '';

    meta = {
      description = "Desktop application for running and training AI models locally (unwrapped)";
      homepage = "https://unsloth.ai/";
      license = prev.lib.licenses.agpl3Only;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ prev.lib.sourceTypes.binaryNativeCode ];
    };
  };
in
{
  unsloth-desktop = prev.buildFHSEnv {
    pname = "unsloth-desktop";
    inherit version;
    includeClosures = true;

    targetPkgs =
      pkgs: with pkgs; [
        webkitgtk_4_1
        gtk3
        libsoup_3
        glib-networking
        gsettings-desktop-schemas
        hicolor-icon-theme
        shared-mime-info
        libayatana-appindicator
        libnghttp2
        nodejs_24
        cacert
        gcc
        pciutils
        vulkan-loader
      ];

    profile = ''
      export SSL_CERT_FILE="${prev.cacert}/etc/ssl/certs/ca-bundle.crt"
      export GIO_EXTRA_MODULES="${prev.glib-networking}/lib/gio/modules:$GIO_EXTRA_MODULES"
      export WEBKIT_DISABLE_DMABUF_RENDERER=1
      export CC=gcc
    '';

    runScript = "${unwrapped}/bin/unsloth-studio";

    extraInstallCommands = ''
      install -Dm644 ${unwrapped}/share/applications/Unsloth.desktop \
        $out/share/applications/unsloth-desktop.desktop
      substituteInPlace $out/share/applications/unsloth-desktop.desktop \
        --replace-fail "Exec=unsloth-studio" "Exec=unsloth-desktop"
      install -Dm644 ${unwrapped}/share/icons/hicolor/128x128/apps/unsloth-studio.png \
        $out/share/icons/hicolor/128x128/apps/unsloth-studio.png
    '';

    passthru.unsloth-desktop-unwrapped = unwrapped;
  };
}
