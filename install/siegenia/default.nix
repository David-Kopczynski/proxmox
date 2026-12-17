{ domain }:
{
  config,
  lib,
  pkgs,
  ...
}:

{
  services.minecraft-server.enable = true;
  services.minecraft-server = {

    # General configuration
    declarative = true;
    eula = true;
    openFirewall = true;

    # Version
    package = with pkgs; papermcServers.papermc-26_3;

    # Game configuration and tweaks
    jvmOpts = "-Xms4G -Xmx4G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+DisableExplicitGC";

    serverProperties.motd = "Inoffizieller SIEGENIA MC Server";
    serverProperties.difficulty = "normal";
    serverProperties.view-distance = 32;
    serverProperties.white-list = false;
    serverProperties.enforce-secure-profile = false;
    serverProperties.level-seed = 2419633;
  };

  # Geyser libcrypto.so.3 patch
  systemd.services."minecraft-server".environment."LD_LIBRARY_PATH" = lib.makeLibraryPath (
    with pkgs; [ openssl ]
  );

  # Geyser NetherNet support
  systemd.services."minecraft-server".serviceConfig."RestrictAddressFamilies" = [ "AF_NETLINK" ];

  # Nginx reverse proxy to BlueMap with port 8100
  imports = [ ../nginx/proxy-pass.client.nix ];

  services.nginx.enable = true;
  services.nginx = {

    # General configuration
    recommendedOptimisation = true;
    recommendedProxySettings = true;
  };
  services.nginx.virtualHosts."localhost" = {

    locations."/" = {
      proxyPass = "http://127.0.0.1:8100";
    };
  };

  networking.firewall.allowedTCPPorts = [ 19132 ] ++ [ 80 ];
  networking.firewall.allowedUDPPorts = [ 19132 ];

  # Enable ACME for Geyser
  security.acme.acceptTerms = true;
  security.acme = {

    # General
    defaults.email = "mail@davidkopczynski.com";

    # Certificate
    certs.${domain} = {
      dnsProvider = "cloudflare";
      group = config.users.users."minecraft".group;
      credentialFiles."CLOUDFLARE_DNS_API_TOKEN_FILE" = config.sops.secrets."cloudflare/token".path;
      postRun = ''
        if [ -p /run/minecraft-server.stdin ]; then
          echo "geyser reload" > /run/minecraft-server.stdin
        fi
      '';
    };
  };

  # Automatically propagate IP address changes to DNS
  services.ddclient.enable = true;
  services.ddclient = {

    protocol = "cloudflare";
    zone = domain;
    domains = [ domain ];
    username = "token";
    passwordFile = config.sops.secrets."cloudflare/token".path;
    interval = "1min";
  };

  # Prevent incorrect IPv6 address resolution
  networking.tempAddresses = "disabled";

  # User
  users.users."ddclient".isSystemUser = true;
  users.users."ddclient" = {

    group = "ddclient";
  };
  users.groups."ddclient" = { };

  # Secrets
  sops.secrets."cloudflare/token" = {
    owner = config.users.users."ddclient".name;
    group = config.users.users."ddclient".group;
  };
}
