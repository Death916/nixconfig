{
  config,
  pkgs,
  unstablePkgs,
  ...
}:
{
  # NVIDIA & Audio
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.graphics.enable32Bit = true;
  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = true; # Required for HDMI/DP audio on many cards
    powerManagement.finegrained = false;
    open = true; # Use the open-source kernel module (recommended for RTX 20+ cards)
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
    # nvidiaPersistenced was a workaround for lock-screen/Wayland crashes when the
    # GPU slept. powerManagement (above) + kernelSuspendNotifier already set
    # NVreg_PreserveVideoMemoryAllocations=1, which is the supported fix, so the
    # daemon is off. Re-enable it if suspend/lock screen regresses.
    nvidiaPersistenced = false;
  };
  nixpkgs.config.allowUnfree = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = true;
  };
  security.rtkit.enable = true;

  # Gaming & BTRFS Packages
  programs.steam.enable = true;
  programs.gamemode.enable = true;
  environment.systemPackages = with pkgs; [
    steam
    lutris
    gamemode
    prismlauncher
    vlc
    discord
    btrfs-progs
    unstablePkgs.btrfs-assistant
    snapper
    unstablePkgs.wowup-cf
    # (proton-ge-custom.override { version = "GE-Proton9-6"; })
  ];

  # Snapper Setup
  services.snapper.configs.home = {
    SUBVOLUME = "/home";
    allowUsers = [ "death916" ];
    TIMELINE_CREATE = true;
  };
  services.snapper.configs.nix = {
    SUBVOLUME = "/nix";
    allowUsers = [ "death916" ];
    TIMELINE_CREATE = true;
  };
}
