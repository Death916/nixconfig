# modules/matrirc.nix
#
# matrirc: a local IRCd that bridges one Matrix account into IRC.
#
# Intended shape on orac: matrirc listens on loopback with no auth, and soju is
# its only client, so unmodified IRC clients (Halloy) see Matrix rooms as a
# normal IRC network through soju's bouncer (playback, replay after restart).
#
# The IRC listener deliberately has NO authentication, hence loopback-only. The
# attachment proxy is reachable from the whole tailnet on purpose (so image URLs
# open from a phone without ssh -L); it is unauthenticated too, which is
# acceptable only because the tailnet is the trust boundary.
#
# Login is interactive and cannot be done by a service:
#   sudo systemctl stop matrirc
#   matrirc login @you:matrix.org     # prompts for password, then SAS emoji verify
#   sudo systemctl start matrirc
# Until ~/.config/matrirc/config.toml exists matrirc still serves IRC, it just
# has no Matrix sync (it logs a warning and keeps going).
{ config, pkgs, lib, ... }:

let
  cfg = config.services.matrirc;
in
{
  options.services.matrirc = {
    enable = lib.mkEnableOption "matrirc — local IRCd bridging a Matrix account into IRC";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../pkgs/matrirc { };
      defaultText = lib.literalExpression "pkgs.callPackage ../pkgs/matrirc { }";
      description = "matrirc package to run.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "death916";
      description = ''
        User the bridge runs as. It must own the Matrix session: the access
        token, E2EE keys and crypto store live in that user's
        ~/.config/matrirc, ~/.local/share/matrirc and ~/.local/state/matrirc.
      '';
    };

    bind = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:6667";
      description = ''
        IRC listener. The listener has no auth, so keep it on loopback; soju is
        the only thing that should connect to it.
      '';
    };

    attachBind = lib.mkOption {
      type = lib.types.str;
      default = "100.64.0.3:6680";
      description = ''
        Address for the attachment/media proxy. Attachment URLs are printed as
        http://<attachBind>/attach/<event_id>. Unauthenticated: any tailnet
        device holding an event id can fetch a decrypted attachment.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # Puts the binary on PATH so `matrirc login` / `matrirc verify` work from a
    # normal shell: login must run as the service user, by hand, before the
    # bridge can sync anything.
    environment.systemPackages = [ cfg.package ];

    systemd.services.matrirc = {
      description = "matrirc — Matrix-to-IRC bridge";
      wantedBy = [ "multi-user.target" ];
      # attachBind is a tailnet address, so tailscaled has to be up before the
      # first bind attempt; if it is not, the bind fails and Restart recovers.
      after = [ "network-online.target" "tailscaled.service" ];
      wants = [ "network-online.target" ];

      environment = {
        HOME = "/home/${cfg.user}";
        MATRIRC_BIND = cfg.bind;
        MATRIRC_ATTACH_BIND = cfg.attachBind;
        RUST_LOG = "matrirc=info";
      };

      serviceConfig = {
        Type = "simple";
        ExecStart = "${cfg.package}/bin/matrirc run";
        User = cfg.user;
        Group = "users";
        Restart = "on-failure";
        RestartSec = 5;
        # config.toml holds an access token and the crypto store holds E2EE keys
        UMask = "0077";
        NoNewPrivileges = true;
        PrivateTmp = true;
      };
    };
  };
}
