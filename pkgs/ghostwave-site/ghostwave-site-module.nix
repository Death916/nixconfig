{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.services.ghostwave-site;
in
{
  options.services.ghostwave-site = {
    enable = lib.mkEnableOption "ghostwave static product page";
    port = lib.mkOption {
      type = lib.types.port;
      default = 3006;
    };
    repoUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://git.death916.xyz/death916/ghostwave.git";
      description = "Git repository URL for ghostwave";
    };
    branch = lib.mkOption {
      type = lib.types.str;
      default = "master";
      description = "Git branch to pull";
    };
    repoDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/death916/prod/ghostwave-site";
      description = "Local directory where the ghostwave repo is cloned";
    };
    subDir = lib.mkOption {
      type = lib.types.str;
      default = "docs";
      description = "Subdirectory inside the repo to serve";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.ghostwave-site-sync = {
      description = "Sync ghostwave static site from git";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      path = [ pkgs.coreutils pkgs.git ];
      serviceConfig = {
        Type = "oneshot";
        User = "death916";
        Group = "users";
        ExecStart = pkgs.writeShellScript "ghostwave-site-sync" ''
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

    systemd.timers.ghostwave-site-sync = {
      description = "Periodically sync ghostwave static site";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "30s";
        OnUnitActiveSec = "5m";
      };
    };

    systemd.services.ghostwave-site = {
      description = "ghostwave Static Product Page";
      after = [ "network.target" "ghostwave-site-sync.service" ];
      wants = [ "ghostwave-site-sync.service" ];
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
