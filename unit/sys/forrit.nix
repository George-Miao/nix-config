{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (config.unit.forrit) configFile port;
  forrit-server = inputs.forrit.forrit-server.${pkgs.stdenv.hostPlatform.system};
in
{
  options.unit.forrit = {
    configFile = lib.mkOption { type = lib.types.path; };
    port = lib.mkOption { type = lib.types.port; };
  };

  config = {
    systemd.services.forrit-server = {
      description = "Bangumi tracker and downloader";
      requires = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        LoadCredential = "config.json:${configFile}";
        ExecStart = "${forrit-server}/bin/forrit-server %d/config.json";
      };
    };

    networking.firewall.allowedTCPPorts = [ port ];
  };
}
