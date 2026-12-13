# Shared snapper config for the btrfs /home and /nix subvolumes.
#
# Snapper's real config keys are TIMELINE_CLEANUP / NUMBER_CLEANUP /
# EMPTY_PRE_POST_CLEANUP. Earlier configs used CLEANUP_TIMELINE / CLEANUP_NUMBER
# / CLEANUP_EMPTY, which NixOS writes verbatim but snapper silently ignores, so
# hourly snapshots were created but never pruned.
{
  config,
  pkgs,
  ...
}:

{
  # snapper-timeline/-cleanup fail when a subvolume's .snapshots does not exist.
  # Create them idempotently before either service runs. A plain directory is
  # not enough for snapper (and would end up inside the snapshotted subvolume).
  systemd.services.snapper-snapshot-subvols = {
    description = "Create .snapshots btrfs subvolumes for snapper";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    before = [
      "snapper-timeline.service"
      "snapper-cleanup.service"
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      for sv in /home /nix; do
        if [ ! -e "$sv/.snapshots" ]; then
          ${pkgs.btrfs-progs}/bin/btrfs subvolume create "$sv/.snapshots"
        fi
      done
    '';
  };

  services.snapper = {
    # Default is once a day, which lets up to ~24 hourly snapshots pile up.
    cleanupInterval = "1h";

    configs.home = {
      SUBVOLUME = "/home";
      ALLOW_USERS = [ "death916" ];

      TIMELINE_CREATE = true;
      TIMELINE_CLEANUP = true;
      TIMELINE_LIMIT_HOURLY = 5;
      TIMELINE_LIMIT_DAILY = 7;
      TIMELINE_LIMIT_WEEKLY = 0;
      TIMELINE_LIMIT_MONTHLY = 0;
      TIMELINE_LIMIT_YEARLY = 0;
    };

    configs.nix = {
      SUBVOLUME = "/nix";
      ALLOW_USERS = [ "death916" ];

      # /nix is reproducible and the biggest space consumer (snapshots pin old
      # store paths so nix-collect-garbage cannot free them). Skip hourly and
      # keep only a couple of dailies.
      TIMELINE_CREATE = true;
      TIMELINE_CLEANUP = true;
      TIMELINE_LIMIT_HOURLY = 0;
      TIMELINE_LIMIT_DAILY = 2;
      TIMELINE_LIMIT_WEEKLY = 0;
      TIMELINE_LIMIT_MONTHLY = 0;
      TIMELINE_LIMIT_YEARLY = 0;
    };
  };
}
