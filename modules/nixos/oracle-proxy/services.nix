{
  config,
  pkgs,
  ...
}:
{

  virtualisation.docker.enable = true;

  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 7d --keep 10";
    flake = "/home/death916/nixconfig/";
  };

  environment.systemPackages = with pkgs; [
    git
    vim
    htop
    tailscale
    rsync
    multipath-tools
    btop
    wget
    unzip
    manix
    curl
  ];

  # ── read-only forward proxy for the agent's fetch/snapshot jobs (added 2026-12-08) ──────────────
  # Bound to LOOPBACK on purpose: orac reaches it through an SSH local-forward
  #   ssh -N -L 3128:127.0.0.1:3128 death916@<this box>
  # so it is never a public relay and no firewall port is opened.
  # Plain-HTTP writes are refused outright (POST/PUT/DELETE/PATCH); CONNECT is an opaque TLS tunnel,
  # so a method cannot be filtered inside it — for those the limit is the client, not squid.
  # Cookies and Authorization headers are stripped so an accidental authenticated fetch cannot happen.
  services.squid = {
    enable = true;
    extraConfig = ''
      http_port 127.0.0.1:3128
      visible_hostname oracle-proxy

      acl localnet src 127.0.0.1/32
      acl SSL_ports port 443
      acl Safe_ports port 80 443
      acl CONNECT method CONNECT
      acl read_methods method GET HEAD

      http_access deny !Safe_ports
      http_access deny CONNECT !SSL_ports
      http_access deny !read_methods !CONNECT
      http_access allow localnet
      http_access deny all

      cache deny all
      cache_mem 0 MB
      via off
      forwarded_for delete
      request_header_access Cookie deny all
      request_header_access Authorization deny all

      access_log syslog:daemon:info
      cache_log /dev/null
    '';
  };
}
