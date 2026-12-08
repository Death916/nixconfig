# ~/nixconfig/modules.new/nixos/homelab/services.nix
{
  config,
  pkgs,
  unstablePkgs,
  ...
}:
{
  imports = [
    ../../adguard.nix
    ./restic.nix
    ./monitoring.nix
    ../../c2cscrape.nix
    ../../abs-bookorbit-sync.nix
    ../../../modules/containers/docker/dispatcharr/docker-compose.nix
    ../../../modules/containers/haos.nix
    ../../../modules/containers/docker/nextcloud/aio-compose.nix
    ../../../modules/containers/docker/navidrome.nix
    ../../../modules/containers/docker/tunarr/docker-compose.nix
    ../../../modules/containers/docker/bookorbit.nix
    # ./frigate.nix
  ];
  arrSuite.enable = true;
  services.samba.shares.Media.path = "/media/storage/media";

  services.c2cscrape = {
    enable = true;
    dataDir = "/media/storage/media/books/c2c";
    user = "c2c";
    environmentFile = "/etc/nixos/secrets/c2c.env";
  };

  services.abs-bookorbit-sync = {
    enable = true;
    environmentFile = "/etc/nixos/secrets/bookorbit.env";
    interval = "*:0/15"; # Every 15 minutes
  };
  #  virtualisation.incus.enable = true;
  services.qbittorrent = {
    enable = true;
    profileDir = "/storage/services/qbittorrent";
    user = "qbittorrent";
    group = "media_services";
    webuiPort = 8090;
    openFirewall = true;
    package = pkgs.qbittorrent-nox;
  };

  systemd.services.qbittorrent.unitConfig.RequiresMountsFor = [ "/media" ];
  systemd.services.qbittorrent.unitConfig.ConditionPathIsMountPoint = "/media";
  systemd.services.qbittorrent.serviceConfig.UMask = "0002";
  users.users.audiobookshelf = {
    isSystemUser = true;
    group = "media_services";
  };

  users.users.c2c = {
    isSystemUser = true;
    group = "media_services";
    extraGroups = [ "media_services" ];
  };

  services.audiobookshelf = {
    enable = true;
    user = "audiobookshelf";
    group = "media_services";
    host = "0.0.0.0";
    port = 13378;
  };

  # Ownership/modes are set on the roots only. The old `Z` rules chowned the
  # whole multi-TB tree at every boot and every nixos-rebuild; a walk stalled on
  # the media LV is what blocked service activation and got the rebuild stuck.
  # Group access for new entries is handled by the default ACLs below instead.
  systemd.tmpfiles.rules = [
    "d /storage/services/qbittorrent 2775 qbittorrent media_services - -"
    "d /storage/services/qbittorrent/config 0775 qbittorrent media_services - -"
    "d /media/storage/media 2775 death916 media_services - -"
    "d /media/storage/media/books/c2c 2775 c2c media_services - -"
    "d /storage/services/immich 2775 immich media_services - -"
    "d /storage/services/immich/upload 2775 immich media_services - -"
    "d /storage/services/immich/upload/library 2775 immich media_services - -"
    "d /storage/services/immich/upload/thumbs 2775 immich media_services - -"
    "d /storage/services/immich/upload/encoded-video 2775 immich media_services - -"
    "d /storage/services/immich/upload/profile 2775 immich media_services - -"
    "d /storage/services/immich/upload/upload 2775 immich media_services - -"
    "d /storage/services/immich/upload/backups 2775 immich media_services - -"
    "f /storage/services/immich/upload/library/.immich 0660 immich media_services -"
    "f /storage/services/immich/upload/thumbs/.immich 0660 immich media_services -"
    "f /storage/services/immich/upload/encoded-video/.immich 0660 immich media_services -"
    "f /storage/services/immich/upload/upload/.immich 0660 immich media_services -"
    "f /storage/services/immich/upload/profile/.immich 0660 immich media_services -"
    # Default ACLs: anything created under these roots inherits group r/w,
    # whatever umask the creating service runs with. `A` is non-recursive, so
    # this costs nothing at boot or on a rebuild. Replaces the old recursive `Z`.
    "A /media/storage/media - - - - d:g:media_services:rwX"
    "A /storage/services/qbittorrent - - - - d:g:media_services:rwX"
    "A /storage/services/immich - - - - d:g:media_services:rwX"
  ];

  # Files copied into these trees (cp does not inherit ACLs and lands 0644) are
  # repaired nightly instead of during boot or a rebuild. Anything a service
  # creates is already covered by the default ACLs above.
  systemd.services.media-acls = {
    description = "Repair media_services group ACLs on the media trees";
    serviceConfig = {
      Type = "oneshot";
      Nice = 19;
      IOSchedulingClass = "idle";
      ExecStart = pkgs.writeShellScript "media-acls" ''
        set -u
        for d in /media/storage/media /storage/services/qbittorrent /storage/services/immich; do
          if [ ! -d "$d" ]; then
            continue
          fi
          if [ "$d" = /media/storage/media ] && [ "$(${pkgs.coreutils}/bin/stat -c %d /media)" = "$(${pkgs.coreutils}/bin/stat -c %d /)" ]; then
            echo "skipping $d: /media is not mounted"
            continue
          fi
          ${pkgs.acl}/bin/setfacl -R -m g:media_services:rwX "$d"
          ${pkgs.findutils}/bin/find "$d" -type d -exec ${pkgs.acl}/bin/setfacl -m d:g:media_services:rwX {} +
        done
      '';
    };
  };

  systemd.timers.media-acls = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "04:00";
      Persistent = false;
      RandomizedDelaySec = "15m";
    };
  };

  services.jellyfin = {
    enable = true;
    package = unstablePkgs.jellyfin;
  };

  services.actual = {
    enable = true;
    settings = {
      port = 5006;
    };
  };

  virtualisation.docker.enable = true;

  virtualisation.oci-containers = {
    backend = "docker";
    containers = {
      dufs = {
        user = "1000:1000";
        image = "sigoden/dufs:latest";
        pull = "always";
        ports = [ "4000:5000" ];
        volumes = [ "/media/storage/media/:/data" ];
        cmd = [
          "/data"
          "-A"
        ];
      };
    };
  };

  systemd.services.docker-dufs = {
    unitConfig = {
      RequiresMountsFor = [ "/media" ];
      ConditionPathIsMountPoint = "/media";
      After = [ "media.mount" ];
      Wants = [ "media.mount" ];
    };
  };

  users.users.adguardhome = {
    isSystemUser = true;
    group = "adguardhome";
    extraGroups = [ "adgaurdhome-access" ];
  };
  users.groups.adguardhome-access = { };
  users.groups.adguardhome = { };

  security.sudo.wheelNeedsPassword = true;

  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_full;
      runAsRoot = true;
      # ovmf.enable = true;
    };
  };

  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 7d --keep 10";
    flake = "/home/death916/nixconfig/";
  };

  users.users.immich = {
    isSystemUser = true;
    extraGroups = [ "media_services" ];
  };

  users.users.navidrome = {
    isSystemUser = true;
    group = "media_services";
    extraGroups = [ "media_services" ];
  };

  systemd.services.immich-server.unitConfig.RequiresMountsFor = [ "/storage" ];
  systemd.services.immich-microservices.unitConfig.RequiresMountsFor = [ "/storage" ];
  systemd.services.immich-machine-learning.unitConfig.RequiresMountsFor = [ "/storage" ];
  systemd.services.immich-server.serviceConfig.ReadWritePaths = [ "/storage/services/immich" ];
  systemd.services.immich-microservices.serviceConfig.ReadWritePaths = [ "/storage/services/immich" ];
  systemd.services.immich-machine-learning.serviceConfig.ReadWritePaths = [
    "/storage/services/immich"
  ];

  services.immich = {
    enable = true;
    host = "0.0.0.0";
    package = unstablePkgs.immich;
    port = 2283;
    mediaLocation = "/storage/services/immich/upload";
    environment.IMMICH_IGNORE_MOUNT_CHECK_ERRORS = "true";
    machine-learning.enable = false;

    database = {
      enable = true;
      host = "/run/postgresql";
      name = "immich";
      user = "immich";
      createDB = false;
    };
  };

  services.calibre-web = {
    enable = true;
    listen.ip = "0.0.0.0";
    # port = "6712";
    options = {
      calibreLibrary = "/media/storage/media/books/ebooks";
      enableBookUploading = true;
      enableBookConversion = true;
    };
  };

  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_16.withPackages (p: [ p.vectorchord ]);
    ensureDatabases = [ "immich" ];
    ensureUsers = [
      {
        name = "immich";
        ensureDBOwnership = true;
      }
    ];
  };

  environment.systemPackages = with pkgs; [
    git
    vim
    htop
    tmux
    tailscale
    lvm2
    rsync
    multipath-tools
    btop
    wget
    unstablePkgs.jellyfin-web
    unstablePkgs.jellyfin-ffmpeg
    unstablePkgs.jellyfin
    unzip
    manix
    qemu
    virt-manager
    usbutils
    yazi
    nixfmt
    nil
    nixd
  ];
}
