# Strata local AI inference engine + desktop app (https://github.com/Niko1221/Strata).
# Not packaged in nixpkgs, so package upstream's official signed release artifacts:
#   - Strata Desktop AppImage (bundles Tauri shell, App Host, Node, Strata Control / CLI, Harness)
#   - Main CUDA 13 engine (`strata-engine`) + all 0.1.83 CUDA 13 model-shape engines
#     (`q4_lite` / Qwen4-35B-A3B, `hy4` / Hy4-Flash, `inkling2` / Inkling-2-Mini, `ling32` / Ling-3.2-Air)
#
# Important packaging constraints from upstream (`strata_control/engine_component.py`):
#   1. Before starting an engine, Strata verifies the Ed25519 signature and every file's
#      exact byte size + SHA-256 against `engine-component.json`. Engine archives MUST be
#      unpacked byte-for-byte (`dontPatchELF`, `dontStrip`, `dontFixup`).
#   2. Both the desktop app and the unpatched engine binaries expect an FHS layout
#      (`/lib64/ld-linux-x86-64.so.2`, `/usr/bin/tar`, `/usr/bin/env`, WebKitGTK 4.1).
#   3. No nixpkgs `cudaPackages` build is required: the FHS wrapper reuses the host's
#      existing NVIDIA driver (`/run/opengl-driver/lib` + `nvidia-smi`), matching
#      `unsloth-desktop` and `lmstudio`.
final: prev:
let
  appVersion = "0.2.33";
  engineVersion = "0.1.83";
  releaseBase = "https://github.com/Niko1221/Strata/releases/download/v${appVersion}";
  engineFolder = "${engineVersion}-linux-x86_64-cuda-cuda13";

  appImageSrc = prev.fetchurl {
    url = "${releaseBase}/Strata-${appVersion}-linux-x86_64.AppImage";
    hash = "sha256-0+wOcXmNsUswtj3ZOegXM4rfwQgP3ghQbGZfIPxE8Ak=";
  };

  appimageContents = prev.appimageTools.extract {
    pname = "strata-desktop";
    version = appVersion;
    src = appImageSrc;
  };

  # Unpack an official signed engine tarball byte-for-byte so `engine-component.json`
  # SHA-256 and Ed25519 signature verification pass untouched.
  mkEngine =
    {
      pname,
      filename,
      hash,
    }:
    prev.stdenvNoCC.mkDerivation {
      inherit pname;
      version = engineVersion;
      src = prev.fetchurl {
        url = "${releaseBase}/${filename}";
        inherit hash;
      };

      dontUnpack = true;
      dontConfigure = true;
      dontBuild = true;
      dontPatchELF = true;
      dontStrip = true;
      dontFixup = true;

      installPhase = ''
        runHook preInstall
        work="$(mktemp -d)"
        tar -xzf "$src" -C "$work"
        manifest="$(find "$work" -maxdepth 2 -name engine-component.json -print -quit)"
        if [ -z "$manifest" ]; then
          echo "engine-component.json not found in $src" >&2
          exit 1
        fi
        srcDir="$(dirname "$manifest")"
        mkdir -p "$out"
        cp -a "$srcDir/." "$out/"
        rm -rf "$work"
        runHook postInstall
      '';

      meta = {
        description = "Strata signed CUDA 13 inference engine component (${pname})";
        homepage = "https://github.com/Niko1221/Strata";
        license = prev.lib.licenses.mit;
        platforms = [ "x86_64-linux" ];
        sourceProvenance = [ prev.lib.sourceTypes.binaryNativeCode ];
      };
    };

  engines = {
    main = mkEngine {
      pname = "strata-engine-cuda13";
      filename = "strata-engine-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-My294xqlIUIjUe6yqO2jyXfAY5KLW7TVLHz40CJq7cA=";
    };
    q4_lite = mkEngine {
      pname = "strata-q4-lite-cuda13";
      filename = "strata-q4-lite-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-AkbvRkBhIr6vlKdkbbT/qZ+zjdSS3qTuKC3Dt1nGySc=";
    };
    hy4 = mkEngine {
      pname = "strata-hy4-cuda13";
      filename = "strata-hy4-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-cFZODtJyrGjjyjqE/BXA6cR+hf7ZV5gvR4UVR4k7ZH4=";
    };
    inkling2 = mkEngine {
      pname = "strata-inkling-cuda13";
      filename = "strata-inkling-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-0hIq9xksIbxZZg8lgvhL+wIy3KE7IvXRkQNmHojlTjo=";
    };
    ling32 = mkEngine {
      pname = "strata-ling32-cuda13";
      filename = "strata-ling32-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-FlHjXCIKZaZhKMgOqaZZv3d4vb0WQLGhMqxvQUGCwRA=";
    };
  };

  # Link the immutable Nix-packaged engine directories into the user's writable
  # Strata components folder (`~/.local/share/strata/components` by default).
  # Strata's integrity verifier follows the component directory symlink and checks
  # that every file inside it is a regular file with its exact manifest SHA-256,
  # while keeping the components root writable for `.updates/` and drafters.
  syncEnginesScript = ''
    strata_components="''${STRATA_COMPONENTS_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/components}"

    link_component() {
      local parent="$1"
      local folder="$2"
      local store_path="$3"
      mkdir -p "$parent" 2>/dev/null || return 0
      for existing in "$parent"/*; do
        [ -L "$existing" ] || continue
        case "$(readlink "$existing")" in
          /nix/store/*)
            if [ "$(basename "$existing")" != "$folder" ]; then
              rm -f "$existing" 2>/dev/null || true
            fi
            ;;
        esac
      done
      local dst="$parent/$folder"
      if [ ! -e "$dst" ] || [ -L "$dst" ]; then
        ln -sfn "$store_path" "$dst" 2>/dev/null || true
      fi
    }

    link_component "$strata_components/engine" "${engineFolder}" "${engines.main}"
    link_component "$strata_components/shapes/q4_lite/engine" "${engineFolder}" "${engines.q4_lite}"
    link_component "$strata_components/shapes/hy4/engine" "${engineFolder}" "${engines.hy4}"
    link_component "$strata_components/shapes/inkling2/engine" "${engineFolder}" "${engines.inkling2}"
    link_component "$strata_components/shapes/ling32/engine" "${engineFolder}" "${engines.ling32}"
  '';

  fhsCommon = {
    version = appVersion;
    includeClosures = true;

    targetPkgs =
      pkgs: with pkgs; [
        # Tauri / WebKitGTK 4.1 desktop UI + media framework
        webkitgtk_4_1
        gtk3
        libsoup_3
        glib
        glib-networking
        gsettings-desktop-schemas
        hicolor-icon-theme
        adwaita-icon-theme
        shared-mime-info
        libayatana-appindicator
        libdbusmenu-gtk3
        dbus
        cairo
        pango
        gdk-pixbuf
        librsvg
        atk
        harfbuzz
        fontconfig
        freetype
        gst_all_1.gstreamer
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
        gst_all_1.gst-plugins-bad
        xdg-utils
        zenity

        # Graphics / Wayland / X11 (host NVIDIA driver comes from /run/opengl-driver/lib)
        libglvnd
        mesa
        vulkan-loader
        wayland
        libxkbcommon
        libx11
        libxcursor
        libxrandr
        libxi
        libxext
        libxfixes
        libxrender
        libxcomposite
        libxdamage
        libxcb
        libxtst

        # Native C++ engine + bundled Node / CPython runtime libs & POSIX tools
        stdenv.cc.cc.lib
        numactl
        liburing
        libaio
        zlib
        bzip2
        xz
        zstd
        libffi
        openssl
        sqlite
        ncurses
        readline
        expat
        libuuid
        libnghttp2
        e2fsprogs
        cacert
        coreutils
        gnutar
        gzip
        which
        pciutils
        procps
        util-linux
        iproute2
        findutils
        gnused
        gawk
        gnugrep
        curl
        bash
      ];

    profile = ''
      export SSL_CERT_FILE="${prev.cacert}/etc/ssl/certs/ca-bundle.crt"
      export GIO_EXTRA_MODULES="${prev.glib-networking}/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}"
      export WEBKIT_DISABLE_DMABUF_RENDERER="''${WEBKIT_DISABLE_DMABUF_RENDERER:-1}"
      # Put Nix FHS /usr/lib first so strata-desktop's AppImage RUNPATH ($ORIGIN/../lib)
      # does not pull in Ubuntu's bundled GTK/WebKit/Kerberos libraries. Strata prepends
      # each engine's own directory to LD_LIBRARY_PATH before launching an engine, so the
      # signed CUDA runtime libraries inside the engine packages still take precedence.
      export LD_LIBRARY_PATH="/usr/lib:/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    '';
  };

  desktopLauncher = prev.writeShellScript "strata-desktop-launch" ''
    set -euo pipefail
    ${syncEnginesScript}

    exe="${appimageContents}/usr/bin/strata-desktop"
    if [ ! -x "$exe" ]; then
      exe="$(find "${appimageContents}/usr/bin" -maxdepth 1 -type f -executable -print -quit)"
    fi
    exec "$exe" "$@"
  '';

  cliLauncher = prev.writeShellScript "strata-cli-launch" ''
    set -euo pipefail
    ${syncEnginesScript}

    control_dir=""
    for d in "${appimageContents}/usr/lib/Strata/control" "${appimageContents}/usr/lib/strata-desktop/control"; do
      if [ -f "$d/strata.py" ]; then
        control_dir="$d"
        break
      fi
    done
    if [ -z "$control_dir" ]; then
      echo "strata: bundled control directory not found in ${appimageContents}" >&2
      exit 1
    fi

    unset PYTHONHOME PYTHONPATH VIRTUAL_ENV
    export PYTHONNOUSERSITE=1
    export PYTHONDONTWRITEBYTECODE=1
    exec "$control_dir/python/bin/python3" "$control_dir/strata.py" "$@"
  '';

  strata-desktop-gui = prev.buildFHSEnv (
    fhsCommon
    // {
      pname = "strata-desktop";
      runScript = desktopLauncher;

      extraInstallCommands = ''
        if [ -d "${appimageContents}/usr/share/icons" ]; then
          mkdir -p "$out/share"
          cp -r --no-preserve=mode "${appimageContents}/usr/share/icons" "$out/share/"
        fi

        icon_src=""
        for candidate in \
          "${appimageContents}/usr/share/icons/hicolor/128x128/apps/"*.png \
          "${appimageContents}/usr/share/icons/hicolor/256x256/apps/"*.png \
          "${appimageContents}/Strata.png" \
          "${appimageContents}/strata-desktop.png" \
          "${appimageContents}/.DirIcon"; do
          if [ -f "$candidate" ]; then
            icon_src="$candidate"
            break
          fi
        done
        if [ -n "$icon_src" ]; then
          install -Dm644 "$icon_src" "$out/share/icons/hicolor/128x128/apps/strata-desktop.png"
        fi

        mkdir -p "$out/share/applications"
        cat > "$out/share/applications/strata-desktop.desktop" <<'EOF'
        [Desktop Entry]
        Type=Application
        Name=Strata
        GenericName=Local AI Engine
        Comment=Run powerful local AI models on your own computer
        Exec=strata-desktop %U
        Icon=strata-desktop
        Terminal=false
        Categories=Development;Science;ArtificialIntelligence;
        StartupWMClass=strata-desktop
        EOF
      '';
    }
  );

  strata-cli = prev.buildFHSEnv (
    fhsCommon
    // {
      pname = "strata";
      runScript = cliLauncher;
    }
  );
in
{
  strata-engines = engines;
  strata-cli = strata-cli;

  strata-desktop = prev.symlinkJoin {
    name = "strata-desktop-${appVersion}";
    paths = [
      strata-desktop-gui
      strata-cli
    ];
    passthru = {
      inherit
        appimageContents
        engines
        strata-desktop-gui
        strata-cli
        ;
    };
    meta = {
      description = "Strata local AI inference engine, desktop application, and CLI";
      homepage = "https://github.com/Niko1221/Strata";
      license = prev.lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
      mainProgram = "strata-desktop";
      sourceProvenance = [ prev.lib.sourceTypes.binaryNativeCode ];
    };
  };
}
