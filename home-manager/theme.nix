{
  pkgs,
  hostName,
  ...
}:

{
  imports = [
    ./themes/gruv_hard.nix
  ];

  stylix.enable = true;
  stylix.polarity = "dark";
  stylix.enableReleaseChecks = false;

  stylix.fonts = {
    monospace = {
      package = pkgs.ioskeley-mono.nf;
      name = "IoskeleyMono Nerd Font Mono";
      # package = pkgs.nerd-fonts.jetbrains-mono;
      # name = "JetBrainsMono Nerd Font";
    };
    sansSerif = {
      package = pkgs.noto-fonts;
      name = "Noto Sans";
    };
    serif = {
      package = pkgs.noto-fonts;
      name = "Noto Serif";
    };
    emoji = {
      package = pkgs.noto-fonts-color-emoji;
      name = "Noto Color Emoji";
    };
  };

  stylix.targets = {
    hyprland.enable = false; # stylix injects hyprlang-format settings that break configType = "lua"
    waybar.enable = true;
    rofi.enable = true;
    dunst.enable = true;
    gtk.enable = hostName != "nix-asus";
    kde.enable = true;
    zed.enable = true;
    zed.colors.enable = true;
    zellij.enable = true;
    zellij.colors.enable = true;
    btop.enable = true;
    wayprompt.enable = false; # stylix target sets removed programs.wayprompt; unused here
    halloy.enable = true;
    qt.enable = true;
    firefox.enable = true;
    obsidian.enable = true;
  };

}
