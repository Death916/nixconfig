{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  imports = [
    ./hardware-death-pc.nix
    ../modules/nixos/desktop/desktop.nix
    ../modules/nixos/common/base.nix
    ../modules/nixos/laptop/user.nix
    ../modules/nixos/common/tailscale.nix
    # ../modules/nixos/common/nebula.nix
    ../modules/nixos/laptop/hyprland-deps.nix
    ../modules/nixos/desktop/gaming.nix
    ../modules/nixos/desktop/restic.nix
    # ../modules/containers/docker/pearl-miner.nix
  ];

  /*
  services.nebula.networks.deathmesh = {
    isLighthouse = false;
    lighthouses = [ "10.0.100.1" ];
    staticHostMap = {
      "10.0.100.1" = [ "lighthouse.death916.xyz:4242" ];
    };
    ca = "/etc/nixos/secrets/ca.crt";
    cert = "/etc/nixos/secrets/desktop.crt";
    key = "/etc/nixos/secrets/desktop.key";
  };
  */

  networking.hostName = "death-pc";

  # Pinned to the last working linux-zen kernel (7.1.10) because linux-zen 7.2+ breaks the NVIDIA driver (os-interface.c strncpy removal)
  boot.kernelPackages = (import inputs.nixpkgs-kernel-zen {
    inherit (pkgs) system;
    config.allowUnfree = true;
  }).linuxKernel.packages.linux_zen;
  boot.kernelModules = [
    "btusb"
    "nct6775" # Nuvoton NCT6797 Super-I/O: CPU/case fan RPM + PWM sensors
  ];
  boot.kernelParams = [ 
    "nvidia-drm.modeset=1" 
    "nvidia_drm.fbdev=1" 
  ];

  # --- CPU power / thermals (desktop only) ---
  # "ondemand" does not exist under amd-pstate-epp, so the old setting only made
  # cpufreq.service fail at boot. powersave is the only sane choice here.
  powerManagement.cpuFreqGovernor = "powersave";

  # amd-pstate-epp defaults to the 2.22 GHz "lowest non-linear" floor with an EPP
  # of balance_performance. Allowing the real 563 MHz floor and preferring power
  # measured ~5°C cooler idle (59 -> 54°C) and 3.3 -> 2.1 GHz idle clocks.
  systemd.services.cpu-power-policy = {
    description = "Set AMD P-state energy preference and idle frequency floor";
    wantedBy = [ "multi-user.target" ];
    after = [ "cpufreq.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      for p in /sys/devices/system/cpu/cpufreq/policy*; do
        echo power > "$p/energy_performance_preference" || true
        echo 563000 > "$p/scaling_min_freq" || true
      done
    '';
  };

  # --- Snapper ---
  # snapper-timeline was failing for /home and /nix because their .snapshots
  # subvolumes never existed. Create them (idempotently) before any timeline run.
  systemd.services.snapper-snapshot-subvols = {
    description = "Create .snapshots btrfs subvolumes for snapper";
    wantedBy = [ "multi-user.target" ];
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

  # Fix for resume lockups on Systemd 256+ (Common in 2025/2026)
  systemd.services.systemd-suspend.environment.SYSTEMD_SLEEP_FREEZE_USER_SESSIONS = "false";
  systemd.services.systemd-hibernate.environment.SYSTEMD_SLEEP_FREEZE_USER_SESSIONS = "false";
  systemd.services.systemd-hybrid-sleep.environment.SYSTEMD_SLEEP_FREEZE_USER_SESSIONS = "false";

  # Fix for NVIDIA power management sleep/resume crash on desktop
  hardware.nvidia.powerManagement.kernelSuspendNotifier = true;

  # --- Bootloader: systemd-boot ---
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 10;

  # --- System Optimizations ---
  hardware.enableRedistributableFirmware = true;
  services.btrfs.autoScrub.enable = true;

  # --- NVIDIA G-SYNC / Tear-Free ---
  services.xserver.screenSection = ''
    Option "AllowGNULL" "False"
    Option "metamodes" "nvidia-auto-select +0+0 {ForceFullCompositionPipeline=On, AllowGSYNC=On}"
  '';

  # --- SSH Configuration ---
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "death916" ];
    };
  };

  # State version for this specific machine
  system.stateVersion = "25.11";

  # Set wallpaper for Stylix
  stylix.base16Scheme = (import ../home-manager/themes/aether.nix).stylix.base16Scheme;
}
