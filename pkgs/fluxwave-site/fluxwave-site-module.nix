{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.services.fluxwave-site;
in
{
  options.services.fluxwave-site = {
    enable = lib.mkEnableOption "fluxwave static product page";
    port = lib.mkOption {
      type = lib.types.port;
      default = 3007;
    };
    repoUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://git.death916.xyz/death916/fluxwave.git";
      description = "Git repository URL for fluxwave";
    };
    branch = lib.mkOption {
      type = lib.types.str;
      default = "master";
      description = "Git branch to pull";
    };
    repoDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/death916/prod/fluxwave-site";
      description = "Local directory where the fluxwave repo is cloned";
    };
    subDir = lib.mkOption {
      type = lib.types.str;
      default = "docs";
      description = "Subdirectory inside the repo to serve";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.fluxwave-site-sync = {
      description = "Sync fluxwave static site from git";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      path = [
        pkgs.coreutils
        pkgs.git
      ];
      serviceConfig = {
        Type = "oneshot";
        User = "death916";
        Group = "users";
        ExecStart = pkgs.writeShellScript "fluxwave-site-sync" ''
          set -euo pipefail
          mkdir -p "$(dirname "${cfg.repoDir}")"
          if [ ! -d "${cfg.repoDir}/.git" ]; then
            rm -rf "${cfg.repoDir}"
            ${pkgs.git}/bin/git clone --depth 1 --branch "${cfg.branch}" "${cfg.repoUrl}" "${cfg.repoDir}"
          else
            ${pkgs.git}/bin/git -C "${cfg.repoDir}" fetch --depth 1 origin "${cfg.branch}"
            ${pkgs.git}/bin/git -C "${cfg.repoDir}" reset --hard "origin/${cfg.branch}"
          fi
        '';
      };
    };

    systemd.timers.fluxwave-site-sync = {
      description = "Periodically sync fluxwave static site";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "30s";
        OnUnitActiveSec = "5m";
      };
    };

    systemd.services.fluxwave-site = {
      description = "fluxwave Static Product Page";
      after = [
        "network.target"
        "fluxwave-site-sync.service"
      ];
      wants = [ "fluxwave-site-sync.service" ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        Type = "simple";
        User = "death916";
        Group = "users";
        Restart = "always";
        RestartSec = "5";
        ExecStart = "${pkgs.caddy}/bin/caddy file-server --root ${cfg.repoDir}/${cfg.subDir} --listen :${toString cfg.port}";
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
