{
  lib,
  pkgs,
  config,
  util,
  ...
}:
let
  webuiPort = 8080;
  torrentingPort = 6881;
  hostname = "bt-lux.miao.dev";
  zoneName = "miao.dev";
  tunnelName = "lux-qbittorrent";
  tunnelSetup = util.mk-cloudflare-tunnel {
    inherit
      pkgs
      tunnelName
      hostname
      zoneName
      ;
    origin = "http://127.0.0.1:${builtins.toString webuiPort}";
  };
in
{
  sops.secrets = lib.genAttrs [ "cloudflare/account_id" "cloudflare/token" ] (_: {
    sopsFile = ../../sops/cloudflare.json;
    restartUnits = [ "cloudflared-qbittorrent-setup.service" ];
  });

  users = {
    groups.cloudflared-qbittorrent = { };
    users.cloudflared-qbittorrent = {
      isSystemUser = true;
      group = "cloudflared-qbittorrent";
    };
  };

  systemd.services = {
    cloudflared-qbittorrent-setup = {
      description = "Provision the qBittorrent Cloudflare tunnel";
      wants = [ "network-online.target" ];
      after = [
        "network-online.target"
        "netbird.service"
      ];
      before = [ "cloudflared-qbittorrent.service" ];
      # NetBird starts its DNS resolver after the service becomes active.
      preStart = ''
        until ${pkgs.getent}/bin/getent ahosts api.cloudflare.com > /dev/null; do
          sleep 1
        done
      '';
      serviceConfig = {
        LoadCredential = [
          "account_id:${config.sops.secrets."cloudflare/account_id".path}"
          "token:${config.sops.secrets."cloudflare/token".path}"
        ];
        Type = "oneshot";
        TimeoutStartSec = "90s";
        User = "cloudflared-qbittorrent";
        Group = "cloudflared-qbittorrent";
        RuntimeDirectory = "cloudflared-qbittorrent";
        RuntimeDirectoryMode = "0700";
        RuntimeDirectoryPreserve = true;
        RemainAfterExit = true;
        ExecStart = lib.getExe tunnelSetup;
      };
    };

    cloudflared-qbittorrent = {
      description = "Cloudflare tunnel for qBittorrent";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      requires = [
        "cloudflared-qbittorrent-setup.service"
        "qbittorrent.service"
      ];
      after = [
        "cloudflared-qbittorrent-setup.service"
        "network-online.target"
        "qbittorrent.service"
      ];
      serviceConfig = {
        User = "cloudflared-qbittorrent";
        Group = "cloudflared-qbittorrent";
        ExecStart = "${lib.getExe pkgs.cloudflared} tunnel --no-autoupdate run --token-file /run/cloudflared-qbittorrent/token";
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  };

  services.qbittorrent = {
    enable = true;
    inherit webuiPort torrentingPort;
    serverConfig = {
      LegalNotice.Accepted = true;
      Preferences = {
        "WebUI\\Address" = "127.0.0.1";
        "WebUI\\ServerDomains" = hostname;
      };
    };
  };

  networking.firewall = {
    allowedTCPPorts = [ torrentingPort ];
    allowedUDPPorts = [ torrentingPort ];
  };
}
