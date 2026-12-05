{ configFile, port }:
{ pkgs, inputs, ... }:
let
  forrit-server = inputs.forrit.forrit-server.${pkgs.stdenv.hostPlatform.system};
in
{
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
}
