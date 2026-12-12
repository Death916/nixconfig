{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  unmanaged = pkgs.writeText "hermes-managed" "false";

  hindsight-hermes = pkgs.stdenv.mkDerivation {
    pname = "hindsight-hermes";
    version = "1.2.1";
    src = "${inputs.hindsight}/hindsight-integrations/hermes";
    dontBuild = true;
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
      printf '\npython_runtime: external\n' >> $out/plugin.yaml
    '';
  };

  # cua-driver is the only OS path for Computer Use; Hermes resolves it from
  # HERMES_CUA_DRIVER_CMD (gateway) or PATH (interactive shells). Both are fed
  # from this one derivation, so the version always matches Hermes's own pin.
  cua-driver = pkgs.callPackage ../modules/pkgs/cua-driver.nix { };

  hindsight-client = config.services.hermes-agent.package.python.pkgs.buildPythonPackage {
    pname = "hindsight-client";
    # Must track the hardcoded version in the locked hindsight input's
    # hindsight-clients/python/pyproject.toml, or pythonMetadataCheckPhase fails
    # ("derivation has version X but .dist-info/METADATA specifies version Y").
    src = "${inputs.hindsight}/hindsight-clients/python";
    version =
      (lib.importTOML "${inputs.hindsight}/hindsight-clients/python/pyproject.toml").project.version;

    pyproject = true;
    build-system = [ config.services.hermes-agent.package.python.pkgs.hatchling ];
    # Every runtime dependency of hindsight-client (aiohttp, aiohttp-retry,
    # urllib3, python-dateutil, pydantic, typing-extensions, yarl) already ships
    # in the hermes sealed venv, and anything listed here that the venv also
    # contains trips the build guard ("plugin package X collides with a package
    # in hermes sealed venv"). Keep this list empty and import from the venv.
    propagatedBuildInputs = [ ];
    dontCheckRuntimeDeps = true;
    doCheck = false;
  };
in
{
  programs.hermes-agent.enable = true;

  services.hermes-agent = {
    enable = true;
    gateway.enable = true;
    environmentFiles = [ "/home/death916/.hermes/hermes.env" ];
    extraPythonPackages = [ hindsight-client ];
  };

  home.activation.hermesHindsight = lib.hm.dag.entryAfter [ "hermesAgentSetup" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p ${config.home.homeDirectory}/.hermes/plugins
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/ln -sfn ${hindsight-hermes} ${config.home.homeDirectory}/.hermes/plugins/hindsight
  '';

  systemd.user.services.hermes-agent.Service.Environment = lib.mkAfter [
    "HERMES_MANAGED=false"
    "HERMES_CUA_DRIVER_CMD=${cua-driver}/bin/cua-driver"
    # The gateway starts before the graphical session, so it has no DISPLAY;
    # cua-driver drives Linux through X11/XWayland only, and :0 is where
    # Hyprland's XWayland lands.
    "DISPLAY=:0"
  ];

  # Set by the upstream module; it blocks any sudo from the agent's own shells
  # (setuid cannot elevate), which makes root-only device work impossible.
  systemd.user.services.hermes-agent.Service.NoNewPrivileges = lib.mkForce false;

  home.packages = [ cua-driver ];

  home.sessionVariables = {
    HERMES_CUA_DRIVER_CMD = "${cua-driver}/bin/cua-driver";
    CUA_DRIVER_RS_ENABLE_WAYLAND = "1";
    QT_LINUX_ACCESSIBILITY_ALWAYS_ON = "1";
  };

  dconf.settings."org/gnome/desktop/interface".toolkit-accessibility = true;

  systemd.user.services.cua-driver = {
    Unit = {
      Description = "Cua Driver daemon";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${cua-driver}/bin/cua-driver serve";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  home.activation.hermesUnmanaged = lib.hm.dag.entryAfter [ "hermesAgentSetup" ] ''
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 0600 ${unmanaged} ${config.home.homeDirectory}/.hermes/.managed
  '';
}
