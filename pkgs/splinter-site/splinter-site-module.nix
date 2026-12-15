{ config, pkgs, lib, ... }:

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
    root = lib.mkOption {
      type = lib.types.str;
      default = "/home/death916/prod/splinter-site";
      description = "Directory containing the static Splinter product page files";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.splinter-site = {
      description = "Splinter Static Product Page";
      after = [ "network.target" ];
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
