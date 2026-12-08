# ~/nixconfig/modules.new/nixos/common/base.nix
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    ./fish.nix
    ./ssh-keys.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # CPU frequency policy is set per device: amd-pstate-epp has no "ondemand"
  # governor, so setting one here only made cpufreq.service fail on every boot.
  #  hardware.cpu.amd.updateMicrocode = true; # same

  nixpkgs.config.allowUnfree = true;

  time.timeZone = "America/Los_Angeles";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.settings.auto-optimise-store = true;

  nix.settings.substituters = lib.mkForce [
    "https://cache.nixos.org/"
    "https://hyprland.cachix.org"
    "https://cache.flox.dev"
    "https://nix-community.cachix.org"
    "https://nix-amd-ai.cachix.org"
    "https://cache.numtide.com"
  ];
  nix.settings.trusted-public-keys = lib.mkForce [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
    "flox-cache-public-1:7F4OyH7ZCnFhcze3fJdfyXYLQw/aV7GEed86nQ7IsOs="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "nix-amd-ai.cachix.org-1:F4OU4vw/lV2oiG6SBHZ+nqjl4EFJuqI4X9A7pvaBmhQ="
    "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
  ];


  nix.settings.trusted-users = [ "root" "death916" ];

  environment.systemPackages = with pkgs; [
    wireguard-tools
  ];

  zramSwap.enable = true;
  swapDevices = [
    {
      device = "/swapfile";
      size = 16 * 1024;
      priority = -1;
    }
  ];

  networking.networkmanager.enable = true;

}
