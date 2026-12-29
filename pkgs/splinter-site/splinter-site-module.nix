{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.services.splinter-site;
in
{
  options.services.splinter-site = {
    enable = lib.mkEnableOption "Splinter static product page";
    port = lib.mkOption {
      type = lib.types.port;
      default = 3002;
    };
    repoUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://git.death916.xyz/death916/splinter-site.git";
      description = "Git repository URL for splinter-site";
    };
    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "Git branch to pull";
    };
    root = lib.mkOption {
      type = lib.types.str;
      default = "/home/death916/prod/splinter-site";
      description = "Directory containing the static Splinter product page files";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.splinter-site-sync = {
      description = "Sync Splinter static site from git";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      path = [ pkgs.coreutils pkgs.git ];
      serviceConfig = {
        Type = "oneshot";
        User = "death916";
        Group = "users";
        ExecStart = pkgs.writeShellScript "splinter-site-sync" ''
          set -euo pipefail
          mkdir -p "$(dirname "${cfg.root}")"
          if [ ! -d "${cfg.root}/.git" ]; then
            rm -rf "${cfg.root}"
            ${pkgs.git}/bin/git clone --depth 1 --branch "${cfg.branch}" "${cfg.repoUrl}" "${cfg.root}"
          else
            ${pkgs.git}/bin/git -C "${cfg.root}" fetch --depth 1 origin "${cfg.branch}"
            ${pkgs.git}/bin/git -C "${cfg.root}" reset --hard "origin/${cfg.branch}"
          fi
        '';
      };
    };

    systemd.timers.splinter-site-sync = {
      description = "Periodically sync Splinter static site";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "30s";
        OnUnitActiveSec = "5m";
      };
    };

    systemd.services.splinter-site = {
      description = "Splinter Static Product Page";
      after = [ "network.target" "splinter-site-sync.service" ];
      wants = [ "splinter-site-sync.service" ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        Type = "simple";
        User = "death916";
        Group = "users";
        Restart = "always";
        RestartSec = "5";
        ExecStart = "${pkgs.caddy}/bin/caddy file-server --root ${cfg.root} --listen :${toString cfg.port}";
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
