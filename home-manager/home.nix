# ~/nixconfig/home-manager/home.nix.new
{
  hostName,
  pkgs,
  unstablePkgs,
  lib,
  ...
}:

{
  imports = [
    ../modules/home-manager/common.nix
    ./hypr-lua.nix
    ./waybar.nix
    ./theme.nix # Import the stylix theme configuration
    ./halloy.nix
    ./quickshell.nix
    ./apod-wallpaper.nix
  ];

  home.username = "death916";
  home.homeDirectory = "/home/death916";

  # xresources.properties = {
  #   "Xcursor.size" = 16;
  #   "Xft.dpi" = 172;
  # };
  home.stateVersion = "24.11";
  home.packages = with pkgs; [
    nnn
    zip
    xz
    unzip
    p7zip
    ripgrep
    jq
    yq-go
    eza
    fzf
    mtr
    iperf3
    dnsutils
    ldns
    aria2
    socat
    nmap
    ipcalc
    file
    which
    tree
    gnused
    gnutar
    gawk
    zstd
    gnupg
    nix-output-monitor
    glow
    btop
    iotop
    iftop
    strace
    ltrace
    lsof
    sysstat
    lm_sensors
    ethtool
    pciutils
    usbutils
    tmux
    nextcloud-client
    unstablePkgs.obsidian
    manix
    wl-clipboard
    unstablePkgs.gemini-cli
    zellij
    microsoft-edge
    fastfetch
    golly # alife/gameoflife sim
    asciiquarium # fishies in my term
    vlc
    syncterm
    tradingview
    mdcat
    bash-completion
    pamixer
    brightnessctl
    nautilus
    strawberry
    gcr_4 # gnome keyring prompter
    # libsForQt5.kdeconnect-kde
    kdePackages.kdeconnect-kde
    restic-browser
    fedistar
    thunderbird
    pavucontrol
    cavasik # cava audio visualizer GUI (cavalier successor)
    (writeShellScriptBin "cavalier" "exec ${cavasik}/bin/cavasik \"$@\"")
    meli
    w3m-full
    newsboat
    hypnotix
    pokemon-colorscripts
    awscli2
    unstablePkgs.qwen-code
    # nixpkgs installs the desktop file with "Exec=tauonmb" but renames the
    # binary to tauon; alias it so menu/rofi launches work. Drop when fixed upstream.
    (unstablePkgs.tauon.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        ln -s tauon $out/bin/tauonmb
      '';
    }))
    unstablePkgs.discord
    poweralertd
    senpai
    duf
    # unstablePkgs.firefoxpwa
    unstablePkgs.weathr
    rclone
    smartgit
    unstablePkgs.devenv
    unstablePkgs.antigravity-cli
    unstablePkgs.distrobox
    rpi-imager
    libxcb-cursor
    lmstudio
    resources
    lolcat
    unstablePkgs.opencode
    unstablePkgs.cosmic-monitor
    unstablePkgs.cura-appimage
    unstablePkgs.bitwarden-desktop
    unstablePkgs.halloy
    unstablePkgs.unsloth-desktop
  ];

  programs.ghostty = {
    enable = true;
    enableBashIntegration = true;
    enableFishIntegration = true;
    settings = {
      window-save-state = "always";
      initial-command = "fish";
      # include = "config/css";
      keybind = "global:cmd+backquote=toggle_quick_terminal";
    };
  };

  # Ghostwave Manual Setup Reference (for Rofi / Desktop Launcher):
  # To make the standalone ghostwave binary work and show in Rofi (drun mode) on other systems:
  # 1. Place the compiled binary at ~/.local/bin/ghostwave
  # 2. Create the launcher wrapper at ~/.local/bin/ghostwave-launcher (chmod +x):
  #    - Scans /nix/store to dynamically assemble LD_LIBRARY_PATH for:
  #      libglvnd (libEGL), wayland (libwayland-client), libxkbcommon, and X11 libs (libX11, libXcursor, etc.)
  #      to prevent miniquad/libghostty runtime dlopen failures when launched from GUI.
  #    - Executes: exec ~/.local/bin/ghostwave "$@"
  # 3. Create ~/.local/share/applications/ghostwave.desktop:
  #    - Exec=~/.local/bin/ghostwave-launcher
  #    - Icon=ghostwave
  #    - Type=Application, Categories=TerminalEmulator;
  # 4. (Optional) Place icon SVG at ~/.local/share/icons/hicolor/scalable/apps/ghostwave.svg

  xdg.configFile."ghostty/css".text = ''
    headerbar {
      min-height: 24px;
      padding: 0;
      margin: 0;
    }

    tabbar tabbox {
      margin: 0;
      padding: 0;
      min-height: 10px;
      background-color: #1a1a1a;
      font-family: monospace;
    }

    tabbar tabbox tab {
      margin: 0;
      padding: 0;
      color: #9ca3af;
      border-right: 1px solid #374151;
    }

    tabbar tabbox tab:selected {
      background-color: #2d2d2d;
      color: #ffffff;
    }

    tabbar tabbox tab label {
      font-size: 13px;
    }
  '';

  xdg.configFile."discord/settings.json".text = builtins.toJSON {
    SKIP_HOST_UPDATE = true;
  };

  services.udiskie = {
    enable = true;
    settings = {
      # workaround for
      # https://github.com/nix-community/home-manager/issues/632
      program_options = {
        file_manager = "${pkgs.nautilus}";
      };
    };
  };
  programs.starship = {
    enable = true;
    enableBashIntegration = true;
    enableFishIntegration = true;
    settings = {
      add_newline = false;
      aws.disabled = true;
      gcloud.disabled = true;
      line_break.disabled = true;

      time = {
        disabled = false;
        format = "at [$time]($style) ";
        style = "dimmed green";
      };

      conda = {
        truncation_length = 1;
        format = "[$symbol$environment]($style) ";
        symbol = " ";
        style = "green bold";
        ignore_base = false;
        disabled = false;
      };
      nix_shell = {
        disabled = false;
        symbol = "❄️ ";
        style = "blue bold";
        format = "[$symbol($state)]($style) ";
      };

      env_var = {
        variable = "FLOX_PROMPT_ENVIRONMENTS";
        format = "[flox:$env_value]($style) ";
        style = "purple bold";
        disabled = false;
      };

      format = "$nix_shell$directory $git_branch $conda$env_var$time$cmd_duration$status$character";
    };
  };

  programs.emacs = {
    enable = true;
    package = pkgs.emacs;
  };

  programs.firefox = {
    enable = true;
    package = pkgs.firefox;
    configPath = ".mozilla/firefox";
    # nativeMessagingHosts = [ unstablePkgs.firefoxpwa ];
  };

  stylix.targets.firefox.profileNames = lib.mkIf (hostName == "death-pc") [
    "6mb9fjvv.default"
  ];

  programs.alacritty = {
    enable = true;
    settings = {
      env.TERM = "xterm-256color";
      font = {
        size = 12;
      };
      scrolling.multiplier = 5;
      selection.save_to_clipboard = true;
    };
  };
  services.gnome-keyring.enable = true;

  programs.vscode = {
    enable = true;
    package = pkgs.vscode.fhsWithPackages (
      ps: with ps; [
        rustup
        zlib
        openssl.dev
        pkg-config
        cargo
      ]
    );
  };

  programs.fish = {
    enable = true;
    shellAliases = {
      l = "eza -alh --icons";
    };
    functions = {
      nh-push = {
        body = ''
          bash ~/Documents/nix*config/scripts/nh-push $argv
        '';
        description = "Wrapper for nh that runs git pull and git push on success";
      };
      fastfetch = {
        body = ''
          set -l preset (random choice 1 7 20 31 25)
          command fastfetch -c examples/$preset.jsonc $argv
        '';
        description = "Run fastfetch with a random example preset (1, 7, 20, 31, 25)";
      };
    };
    shellInit = ''
      [ -f /etc/nixos/secrets/opencode-go-key ] && set -gx OPENCODE_GO_KEY (cat /etc/nixos/secrets/opencode-go-key)
    '';
    interactiveShellInit = ''
      pokemon-colorscripts -r
    '';
  };

  programs.bash = {
    enable = true;
    enableCompletion = true;
    bashrcExtra = ''
      export PATH="$PATH:$HOME/bin:$HOME/.local/bin:$HOME/go/bin"
      [ -f /etc/nixos/secrets/opencode-go-key ] && export OPENCODE_GO_KEY="$(cat /etc/nixos/secrets/opencode-go-key)"
    '';
    initExtra = ''
      pokemon-colorscripts -r
    '';
    shellAliases = {
      k = "kubectl";
      pimox = "tailscale ssh pimox";
      homelab = "tailscale ssh homelab";
      urldecode = "python3 -c 'import sys, urllib.parse as ul; print(ul.unquote_plus(sys.stdin.read()))'";
      urlencode = "python3 -c 'import sys, urllib.parse as ul; print(ul.quote_plus(sys.stdin.read()))'";
      nh-push = "bash ~/Documents/nix*config/scripts/nh-push";
      l = "eza -alh --icons";
    };
  };

  programs.zellij = {
    enable = true;
    settings = {
      theme = "tokyo-night-dark";
      default_mode = "normal";
      default_shell = "${pkgs.fish}/bin/fish";
      default_layout = "compact";
      mouse_mode = true;
      on_force_close = "detach";
      scrollback_buffer_size = 10000;
      copy_clipboard = "system";
      attach_to_session = true;
      session_serialization = true;
      serialize_pane_viewport = true;
      scrollback_lines_to_serialize = 10000;
      support_kitty_keyboard_protocol = true;
      show_startup_tips = true;
    };
    extraConfig = ''
      plugins {
        about location="zellij:about"
        compact-bar location="zellij:compact-bar" {
          tooltip "F1"
        }
        configuration location="zellij:configuration"
        filepicker location="zellij:strider" {
          cwd "/"
        }
        plugin-manager location="zellij:plugin-manager"
        session-manager location="zellij:session-manager"
        status-bar location="zellij:status-bar"
        strider location="zellij:strider"
        tab-bar location="zellij:tab-bar"
        welcome-screen location="zellij:session-manager" {
          welcome_screen true
        }
      }
    '';
  };
  programs.zed-editor = {
    enable = true;
    package = unstablePkgs.zed-editor-fhs;
  };

  programs.btop.enable = true;
  programs.yazi = {
    enable = true;
    shellWrapperName = "yy";
    settings = {
      show-hidden = true;
    };
  };
  programs.cava.enable = true;
  programs.lazygit.enable = true;
  # programs.obsidian.enable = true;
  programs.element-desktop.enable = true;

  home.file.".w3m/config".text = "display_image 1";

  programs.newsboat = {
    enable = true;
    extraConfig = ''
      urls-source "miniflux"
      miniflux-url "http://orac:8086"
      miniflux-login "death916"
      miniflux-passwordfile "/etc/nixos/secrets/minifluxpassword"

      # Macro 'w' to open in w3m with image support
      macro w set browser "w3m -o display_image=1 %u"; open-in-browser; set browser "newsboat-browser"
    '';
    autoFetchArticles = {
      enable = true;
      onCalendar = "daily";
    };
    autoReload = true;
    autoVacuum = {
      enable = true;
      onCalendar = "weekly";
    };
  };

  programs.eza.enable = true;
}
