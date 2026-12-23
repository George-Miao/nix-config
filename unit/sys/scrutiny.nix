{ config, lib, ... }:
{
  options.unit.scrutiny.devices = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
  };

  config = {
    sops.secrets."scrutiny/collector_api".sopsFile = ../../sops/scrutiny.json;
    sops.templates."scrutiny-collector.env" = {
      content = ''
        COLLECTOR_API_ENDPOINT=${config.sops.placeholder."scrutiny/collector_api"}
      '';
      restartUnits = [ "docker-scrutiny-collector.service" ];
    };

    virtualisation.oci-containers = {
      backend = "docker";
      containers = {
        scrutiny-collector = {
          image = "ghcr.io/analogj/scrutiny:master-collector";
          hostname = "caprover";
          environmentFiles = [ config.sops.templates."scrutiny-collector.env".path ];
          environment = {
            COLLECTOR_RUN_STARTUP = "true";
            COLLECTOR_CRON_SCHEDULE = "0 * * * *";
          };
          extraOptions = [
            "--cap-add=SYS_RAWIO"
            "--cap-add=SYS_ADMIN"
          ]
          ++ builtins.map (d: "--device=${d}") config.unit.scrutiny.devices;
          volumes = [ "/run/udev:/run/udev:ro" ];
        };
      };
    };
  };
}
