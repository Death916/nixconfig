# Bump nixpkgs-unstable's unsloth-desktop (0.1.920-beta) to v0.1.929-beta.
# Only the source and the three fixed-output hashes change; everything else
# (patches, FHS env, hooks) is reused from the nixpkgs derivation.
#
# The hashes are fakeHash on purpose: the tarball, the cargo vendor tree and the
# npm deps are all new. The first build prints the three "got: sha256-..." lines.
final: prev:
let
  lib = prev.lib;
  version = "0.1.929-beta";

  src = prev.fetchFromGitHub {
    owner = "unslothai";
    repo = "unsloth";
    tag = "v${version}";
    hash = lib.fakeHash;
  };

  unwrapped = prev.unsloth-desktop.passthru.unsloth-desktop-unwrapped.overrideAttrs (old: {
    inherit version src;
    cargoHash = lib.fakeHash;
    npmDeps = prev.fetchNpmDeps {
      name = "unsloth-desktop-unwrapped-${version}-npm-deps";
      inherit src;
      sourceRoot = "${src.name}/studio/frontend";
      hash = lib.fakeHash;
    };
    preBuild = lib.replaceStrings [ "0.1.920-beta" ] [ version ] old.preBuild;
  });
in
{
  unsloth-desktop = prev.unsloth-desktop.override {
    inherit version;
    runScript = "${unwrapped}/bin/unsloth-studio";
    extraInstallCommands = ''
      install -Dm644 ${unwrapped}/share/applications/Unsloth.desktop \
        $out/share/applications/unsloth-desktop.desktop
      substituteInPlace $out/share/applications/unsloth-desktop.desktop \
        --replace-fail "Exec=unsloth-studio" "Exec=unsloth-desktop"
      install -Dm644 ${unwrapped}/share/icons/hicolor/128x128/apps/unsloth-studio.png \
        $out/share/icons/hicolor/128x128/apps/unsloth-studio.png
    '';
    passthru = prev.unsloth-desktop.passthru // {
      unsloth-desktop-unwrapped = unwrapped;
    };
  };
}
