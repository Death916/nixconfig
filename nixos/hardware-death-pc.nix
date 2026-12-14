{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "usb_storage"
    "usbhid"
    "sd_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-amd" ];
  boot.extraModulePackages = [ ];

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "btrfs";
    options = [
      "subvol=@"
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/nix" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "btrfs";
    options = [
      "subvol=@nix"
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/home" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "btrfs";
    options = [
      "subvol=@home"
      "compress=zstd"
      "noatime"
    ];
  };

  # --- Bulk data subvolumes ------------------------------------------------
  # These live outside @home so snapper's /home snapshots skip them. The
  # subvolumes are created once, manually, at the btrfs top level:
  #
  #   sudo mount -o subvol=/ /dev/disk/by-label/nixos /mnt/btrfs-root
  #   sudo btrfs subvolume create /mnt/btrfs-root/@downloads   # etc.
  #   sudo chown death916:users /mnt/btrfs-root/@downloads
  #   sudo umount /mnt/btrfs-root
  #
  # Data is migrated in with `cp -a --reflink=always` (same fs, no extra
  # space). See the subvolume list below for the full layout.
  fileSystems."/home/death916/Downloads" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "btrfs";
    options = [
      "subvol=@downloads"
      "compress=zstd"
      "noatime"
    ];
  };

  # Uncomment the remaining mounts once the Downloads test is verified:
  /*
    fileSystems."/home/death916/.local/share/Steam" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [
        "subvol=@steam"
        "compress=zstd"
        "noatime"
      ];
    };

    fileSystems."/home/death916/Games" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [
        "subvol=@heroic"
        "compress=zstd"
        "noatime"
      ];
    };

    fileSystems."/home/death916/games" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [
        "subvol=@wow"
        "compress=zstd"
        "noatime"
      ];
    };

    fileSystems."/home/death916/.cache/huggingface" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [
        "subvol=@huggingface"
        "compress=zstd"
        "noatime"
      ];
    };

    fileSystems."/home/death916/.unsloth" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [
        "subvol=@unsloth"
        "compress=zstd"
        "noatime"
      ];
    };

    fileSystems."/home/death916/.lmstudio/models" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [
        "subvol=@lmstudio"
        "compress=zstd"
        "noatime"
      ];
    };
  */
  fileSystems."/var/log" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "btrfs";
    options = [
      "subvol=@log"
      "compress=zstd"
      "noatime"
    ];
    neededForBoot = true;
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/BOOT";
    fsType = "vfat";
    options = [
      "fmask=0022"
      "dmask=0022"
    ];
  };

  swapDevices = [ ];

  networking.useDHCP = lib.mkDefault true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
