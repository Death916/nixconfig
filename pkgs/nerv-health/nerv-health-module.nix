{ config, pkgs, lib, ... }:

let
  cfg = config.services.nerv-health;

  startScript = pkgs.writeShellScript "nerv-health-start" ''
    set -euo pipefail
    build_root=${lib.escapeShellArg cfg.buildRoot}
    project_dir=${lib.escapeShellArg cfg.projectDir}

    mkdir -p "$build_root/reflex" "$build_root/tmp" "$build_root/bun-cache" \
      "$build_root/uv-cache" "$build_root/web"

    if [ ! -f "$build_root/reflex_secret" ]; then
      (umask 077; head -c 32 /dev/urandom | base64 | tr -d '\n' > "$build_root/reflex_secret")
    fi
    export REFLEX_SECRET_KEY="$(cat "$build_root/reflex_secret")"

    if [ ! -x "$build_root/venv/bin/python" ]; then
      echo "nerv-health: provisioning Reflex venv in $build_root/venv"
      ${pkgs.uv}/bin/uv venv --python ${pkgs.python314}/bin/python3.14 "$build_root/venv"
      ${pkgs.uv}/bin/uv pip install --python "$build_root/venv/bin/python" \
        -r "$project_dir/requirements.txt"
    fi

    export PATH="$build_root/venv/bin:$PATH"

    if [ ! -e "$project_dir/.web" ] && [ ! -L "$project_dir/.web" ]; then
      ln -s "$build_root/web" "$project_dir/.web"
    fi

    cd "$project_dir"
    exec python "$project_dir/scripts/reflex_launch.py" run --env prod --single-port \
      --frontend-port ${toString cfg.port} --backend-port ${toString cfg.port} \
      --backend-host 0.0.0.0
  '';
in
{
  options.services.nerv-health = {
    enable = lib.mkEnableOption "NERV health Reflex dashboard";
    port = lib.mkOption {
      type = lib.types.port;
      default = 9140;
      description = "Port for the NERV health dashboard single-port Reflex server";
    };
    projectDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/death916/code/nerv_health";
      description = "Directory containing the NERV health project";
    };
    buildRoot = lib.mkOption {
      type = lib.types.str;
      default = "/var/build/nerv-health";
      description = "Build/cache root for the venv, Reflex state and web build";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.tmpfiles.rules = [
      "d ${cfg.buildRoot} 0775 death916 users -"
    ];

    systemd.services.nerv-health = {
      description = "NERV Health Reflex Application Service";
      after = [ "network.target" "docker.service" ];
      wantedBy = [ "multi-user.target" ];
      unitConfig.RequiresMountsFor = "/var/build";

      path = with pkgs; [
        python314
        uv
        bun
        nodejs
        git
        openssh
        curl
        tailscale
        coreutils
      ];

      environment = {
        HOME = "/home/death916";
        PYTHONPATH = cfg.projectDir;
        NERV_BUILD_ROOT = cfg.buildRoot;
        REFLEX_DIR = "${cfg.buildRoot}/reflex";
        TMPDIR = "${cfg.buildRoot}/tmp";
        BUN_INSTALL_CACHE_DIR = "${cfg.buildRoot}/bun-cache";
        UV_CACHE_DIR = "${cfg.buildRoot}/uv-cache";
        NEXT_TELEMETRY_DISABLED = "1";
        REFLEX_TELEMETRY_ENABLED = "false";
        REFLEX_USE_SYSTEM_BUN = "True";
      };

      serviceConfig = {
        Type = "simple";
        User = "death916";
        Group = "users";
        WorkingDirectory = cfg.projectDir;
        Restart = "always";
        RestartSec = "10";
        ExecStart = "${startScript}";
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
