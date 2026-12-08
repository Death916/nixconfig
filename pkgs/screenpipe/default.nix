# pkgs/screenpipe/default.nix
{
  lib,
  stdenv,
}:

let
  # The real binary is compiled by cargo inside the project's devenv shell, so it
  # carries no usable RPATH of its own — only the shell's store paths, which have
  # NO GC root. systemd runs it with a clean environment, so the first
  # `nix-collect-garbage` / `nh` cleanup that drops one of those paths kills the
  # service with:
  #   error while loading shared libraries: libdbus-1.so.3: cannot open ...
  #   Main process exited, code=exited, status=127
  # (observed 2026-09-09 → 2026-09-11: 8765 failed restarts).
  #
  # This wrapper IS referenced by the systemd unit, hence part of the system
  # closure, so naming the libraries here roots them and keeps them alive.
  #
  # These are the EXACT store paths baked into the binary's DT_RUNPATH (readelf
  # -d on 2026-12-03), not `pkgs.*` lookups. That is deliberate: the binary's
  # ELF interpreter is glibc-2.42-67's ld.so, and glibc requires ld.so and
  # libc.so.6 to be the same build. Pinning the wrapper to the current nixpkgs
  # meant every `nh os switch` silently moved it to glibc-2.44-57 + dbus 1.16.4
  # + gcc-16.2 while the binary stayed a glibc-2.42-67 build, and systemd died
  # with:
  #   symbol lookup error: ...-glibc-2.44-57/lib/libc.so.6:
  #     undefined symbol: __pointer_chk_guard, version GLIBC_PRIVATE
  # (2026-12-03). LD_LIBRARY_PATH is searched before the binary's own RUNPATH,
  # so a newer glibc here always wins and always breaks the loader.
  #
  # AFTER REBUILDING the cargo binary, refresh this list from its new RUNPATH:
  #   readelf -d target/release/screenpipe \
  #     | sed -n 's/.*RUNPATH.*\[\(.*\)\]/\1/p' | tr ':' '\n'
  # (drop the devenv-shell-env entry). Keeping the list in lockstep with the
  # binary is what keeps both the ABI and the GC roots correct.
  runtimeLibs = [
    "/nix/store/8kvxvr3pmsypxiypq4g8zy13glnfr7nx-glibc-2.42-67/lib"
    "/nix/store/hngmi01i8wgi25a0byrxcn4ysz5j79mw-gcc-15.2.0-lib/lib"
    "/nix/store/wfj219mxvjcdrgdv7dpj7vjqyrd78m1q-gfortran-15.2.0-lib/lib"
    "/nix/store/l0vl4dali2mvbpi30a8da1f71jl85myg-openssl-3.6.2/lib"
    "/nix/store/b7znxzn9wa1wm20dxz05p8f82xpij1cv-dbus-1.16.2-lib/lib"
    "/nix/store/gs6yp7hrpb6x8f0bgxslyf2c79ydkaii-pulseaudio-17.0/lib"
    "/nix/store/6y2b9qs1npwsvcsl9m66hjarzj0yagb4-pipewire-1.6.5/lib"
    "/nix/store/clvzgv5kqq953s4azqhkg3ddgpvgl9wc-wayland-1.25.0/lib"
    "/nix/store/6rffq8f7j8f6szmd7wdnyddbm7kgr76h-libglvnd-1.7.0/lib"
    "/nix/store/4z1k9vq4dgzsa8ifbmdgv1y7wqdqq234-oniguruma-6.9.10-lib/lib"
    "/nix/store/xpzd2xmvqpkv1la78qkfpybkfwak27xd-libxcb-1.17.0/lib"
    "/nix/store/wq42x6sf3mqxbx641bwh8msmhh5g8bsn-mesa-libgbm-26.0.3/lib"
  ];
in
stdenv.mkDerivation {
  pname = "screenpipe";
  version = "local-npu-ocr-wrapper";

  dontUnpack = true;

  installPhase = ''
        runHook preInstall
        mkdir -p $out/bin

        # DO NOT replace this heredoc with makeWrapper. makeWrapper runs
        # assertExecutable (`[[ -f $file && -x $file ]]`) on the target at build
        # time, and this target lives in $HOME, not in the store:
        #   * /etc/nix/nix.conf has `sandbox = true` and empty extra-sandbox-paths,
        #     so /home is not mounted inside the build chroot at all;
        #   * builds run as nixbld1 and /home/death916 is drwx------ anyway.
        # Either way the file is invisible -> die "not an executable file".
        # This heredoc never touches the target. The store paths below are still
        # interpolated into the drv, so they remain real inputs of this derivation
        # and stay alive as long as the systemd unit references this wrapper.
        cat > $out/bin/screenpipe <<'WRAPPER'
    #!/bin/sh
    LD_LIBRARY_PATH="${lib.concatStringsSep ":" runtimeLibs}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export LD_LIBRARY_PATH
    exec /home/death916/Documents/code/vibed/screenpipe/target/release/screenpipe "$@"
    WRAPPER

        chmod +x $out/bin/screenpipe
        runHook postInstall
  '';

  meta = with lib; {
    description = "24/7 local screen and audio capture (Wrapper pointing to local compiled NPU binary)";
    homepage = "https://screenpi.pe";
    license = licenses.mit;
    platforms = platforms.linux;
    maintainers = with maintainers; [ "death916" ];
  };
}
