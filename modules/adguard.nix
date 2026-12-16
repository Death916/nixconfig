{
  config,
  lib,
  pkgs,
  ...
}:

{
  config = {
    # systemd.tmpfiles.rules = [
    # "d /var/lib/AdGuardHome/data 0700 adguardhome adguardhome -"
    # ];

    services.adguardhome = {
      enable = true;
      openFirewall = true;
      mutableSettings = true;
      settings = {
        http = {
          address = "0.0.0.0:3000";
        };
        dns = {
          bind_hosts = [
            "0.0.0.0"
          ];
          port = 53;
          upstream_dns = [
            "9.9.9.9"
            "8.8.8.8"
          ];
          bootstrap_dns = [
            "9.9.9.9"
            "8.8.4.4"
          ];
          rewrites = [
            {
              domain = "orac.death";
              answer = "100.64.0.3";
              enabled = true;
            }
            {
              domain = "homelab.death";
              answer = "100.64.0.5";
              enabled = true;
            }
            {
              domain = "desktop.death";
              answer = "100.64.0.4";
              enabled = true;
            }
            {
              domain = "laptop.death";
              answer = "100.64.0.2";
              enabled = true;
            }
            {
              domain = "orac";
              answer = "100.64.0.3";
              enabled = true;
            }
            {
              domain = "homelab";
              answer = "100.64.0.5";
              enabled = true;
            }
            {
              domain = "desktop";
              answer = "100.64.0.4";
              enabled = true;
            }
            {
              domain = "laptop";
              answer = "100.64.0.2";
              enabled = true;
            }
          ];
        };
        filtering = {
          protection_enabled = true;
          filtering_enabled = true;
          parental_enabled = false;
          safe_search = {
            enabled = false;
          };
          rewrites = [
            {
              domain = "orac.death";
              answer = "100.64.0.3";
              enabled = true;
            }
            {
              domain = "homelab.death";
              answer = "100.64.0.5";
              enabled = true;
            }
            {
              domain = "desktop.death";
              answer = "100.64.0.4";
              enabled = true;
            }
            {
              domain = "laptop.death";
              answer = "100.64.0.2";
              enabled = true;
            }
            {
              domain = "orac";
              answer = "100.64.0.3";
              enabled = true;
            }
            {
              domain = "homelab";
              answer = "100.64.0.5";
              enabled = true;
            }
            {
              domain = "desktop";
              answer = "100.64.0.4";
              enabled = true;
            }
            {
              domain = "laptop";
              answer = "100.64.0.2";
              enabled = true;
            }
          ];
        };
        filters =
          lib.map
            (url: {
              enabled = true;
              url = url;
            })
            [
              "https://adguardteam.github.io/HostlistsRegistry/assets/filter_9.txt"
              "https://adguardteam.github.io/HostlistsRegistry/assets/filter_11.txt"
              "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt"
            ];
      };
    };

    systemd.services.adguardhome.after = [
      "network-online.target" # "nebula@deathmesh.service"
    ];
    systemd.services.adguardhome.requires = [
      "network-online.target" # "nebula@deathmesh.service"
    ];
  };
}
