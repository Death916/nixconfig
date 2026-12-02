{
  config,
  pkgs,
  hostName,
  ...
}:

{
  imports = [
    ./themes/aether.nix
  ];

  stylix.enable = true;
  stylix.polarity = "dark";
  stylix.enableReleaseChecks = false;

  stylix.fonts = {
    monospace = {
      package = pkgs.ioskeley-mono.normal-NF;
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

  programs.waveterm = {
    settings = {
      "term:term" = "xterm-256color";
      "term:theme" = "stylix";
      "term:fontfamily" = config.stylix.fonts.monospace.name;
      "term:fontsize" = 15;
      "window:opacity" = 0.9;
      "window:blur" = true;
      "autoupdate:channel" = "latest";
      "conn:askbeforewshinstall" = false;
      "app:globalhotkey" = "F4";
      "term:bellindicator" = true;
      "term:scrollback" = 10000;
    };
  };

  xdg.configFile."waveterm/termthemes.json".text = builtins.toJSON {
    stylix = {
      "background" = "#${config.lib.stylix.colors.base00}";
      "foreground" = "#${config.lib.stylix.colors.base05}";
      "black" = "#${config.lib.stylix.colors.base00}";
      "red" = "#${config.lib.stylix.colors.base08}";
      "green" = "#${config.lib.stylix.colors.base0B}";
      "yellow" = "#${config.lib.stylix.colors.base0A}";
      "blue" = "#${config.lib.stylix.colors.base0D}";
      "magenta" = "#${config.lib.stylix.colors.base0E}";
      "cyan" = "#${config.lib.stylix.colors.base0C}";
      "white" = "#${config.lib.stylix.colors.base05}";
      "brightBlack" = "#${config.lib.stylix.colors.base03}";
      "brightRed" = "#${config.lib.stylix.colors.base08}";
      "brightGreen" = "#${config.lib.stylix.colors.base0B}";
      "brightYellow" = "#${config.lib.stylix.colors.base0A}";
      "brightBlue" = "#${config.lib.stylix.colors.base0D}";
      "brightMagenta" = "#${config.lib.stylix.colors.base0E}";
      "brightCyan" = "#${config.lib.stylix.colors.base0C}";
      "brightWhite" = "#${config.lib.stylix.colors.base07}";
    };
  };

  xdg.configFile."waveterm/keybindings.json".text = builtins.toJSON [
    {
      "command" = "app:openWorkspaceSwitcher";
      "keys" = [ "Alt:Space" ];
    }
  ];

}
