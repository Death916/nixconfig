# Bump nixpkgs-unstable's unsloth-desktop (0.1.920-beta) to v0.1.930-beta.
# The build half just overrides attrs on the existing derivation. The FHS
# wrapper is rebuilt because nixpkgs bakes ${runScript} into the bwrap script at
# eval time, and `.override` on this package is callPackage's dependency
# override (package.nix:1), not buildFHSEnv's.
final: prev:
let
  lib = prev.lib;
  version = "0.1.930-beta";

  src = prev.fetchFromGitHub {
    owner = "unslothai";
    repo = "unsloth";
    tag = "v${version}";
    hash = "sha256-izd90TZ+L2tvRkhb8Yq4hZoeCOpFre1BKQMDDYX2KFk=";
  };

  unwrapped = prev.unsloth-desktop.passthru.unsloth-desktop-unwrapped.overrideAttrs (old: {
    inherit version src;
    cargoHash = "sha256-2J/rzAs4nC1lwvdgezqtPX3fVr6EVITyo9t2QK72hpc=";
    npmDeps = prev.fetchNpmDeps {
      name = "unsloth-desktop-unwrapped-${version}-npm-deps";
      inherit src;
      sourceRoot = "${src.name}/studio/frontend";
      hash = "sha256-if/lxGbYglDZZFG35A41Zb7tF3pTXi/LWrWlcnyxuZI=";
    };
    preBuild = lib.replaceStrings [ "0.1.920-beta" ] [ version ] old.preBuild;
  });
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
