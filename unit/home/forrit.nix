{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = (pkgs.formats.json { }).generate "forrit.json" config.unit.forrit.settings;
  forrit-server = inputs.forrit.outputs.forrit-server."x86_64-linux";
in
{
  options.unit.forrit.settings = lib.mkOption { type = (pkgs.formats.json { }).type; };

  config.systemd.user.services.forrit-server = {
    Unit.Description = "Bangumi tracker and downloader";

    Install.WantedBy = [ "default.target" ];

    Service = {
      Type = "simple";
      ExecStart = "${forrit-server}/bin/forrit-server ${cfg}";
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };
}
