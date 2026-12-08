{
  imports = [
    ../modules/nixos/common/base.nix
    # ../modules/nixos/common/tailscale.nix
    ../nixos/oracle-proxy-hardware.nix
    ../modules/nixos/oracle-proxy/services.nix
    ../modules/soju.nix
  ];

  users.users.death916 = {
    isNormalUser = true;
    home = "/home/death916";
    description = "death916";
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
    openssh.authorizedKeys.keys = [
      # hermes@orac — the agent's key, added 2026-12-08 so fetch/snapshot jobs can reach the
      # read-only proxy over an SSH tunnel. Scoped to this host; the shared ssh-keys.nix is untouched.
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ+DAziNu0O+hylZ75XEKxMiUl2DTCjtsM9Eyl5ywYEE hermes@orac"
    ];
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "yes";
      AllowUsers = [ "death916" ];
      AllowTcpForwarding = true;
      AllowStreamLocalForwarding = "yes";
      StreamLocalBindUnlink = "yes";
    };
  };

  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  # Required by the module system; this host has no value anywhere else in its import chain, and the
  # build fails without it. Keep 23.11 — bumping stateVersion changes package-migration defaults.
  system.stateVersion = "23.11";

  networking.hostName = "oracle-proxy";
  networking.domain = "";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

}
