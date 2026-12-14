{
  config,
  lib,
  pkgs,
  ...
}:
let
  envFile = config.sops.templates."netbird.env".path;
in
{
  sops.templates."netbird.env" = {
    content = ''
      NB_MANAGEMENT_SERVER=${config.sops.placeholder."netbird/domain"}
      NB_ADMIN_SERVER=${config.sops.placeholder."netbird/domain"}
    '';
    restartUnits = [ "netbird.service" ];
  };
  sops.secrets."netbird/domain".sopsFile = ../../sops/linux.json;
  sops.secrets."netbird/setup_key" = {
    sopsFile = ../../sops/linux.json;
    restartUnits = [ "netbird-login.service" ];
  };

  services.netbird = {
    enable = true;
    ui.enable = true;
    clients.default = {
      environment.NB_ALLOW_SERVER_SSH = "true";
      autoStart = true;
      login = {
        enable = true;
        setupKeyFile = config.sops.secrets."netbird/setup_key".path;
      };
    };
  };
  systemd.services.netbird = {
    serviceConfig.EnvironmentFile = envFile;
    # The upstream pre-start script prints a diff of the private client config.
    preStart = lib.mkBefore "exec >/dev/null";
  };
  systemd.services.netbird-login.serviceConfig.EnvironmentFile = envFile;
  home-manager.users.pop.programs.zsh.initContent = ''
    source <(${pkgs.netbird}/bin/netbird completion zsh)
  '';
}
