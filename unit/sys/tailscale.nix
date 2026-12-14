{
  isServer ? false,
  autoStart ? isServer,
  hostname ? null,
}:
{
  pkgs,
  lib,
  config,
  ...
}:
{
  sops.secrets."tailscale/key".sopsFile = ../../sops/other.json;
  sops.secrets."tailscale/server".sopsFile = ../../sops/other.json;

  # Logout tailscale so any change in the configuration can take effect
  system.activationScripts.logout-tailscale = ''
    ${pkgs.tailscale}/bin/tailscale logout || true
  '';

  services.tailscale =
    let
      optional = lib.lists.optional;
    in
    {
      enable = true;
      useRoutingFeatures = "both";
      openFirewall = isServer;
      extraUpFlags = [
        "--reset"
        "--ssh"
        "--advertise-tags=tag:node"
        "--accept-dns=false"
        "--operator=pop"
      ]
      ++ optional isServer "--advertise-exit-node"
      ++ optional (hostname != null) "--hostname=${hostname}";
    };

  systemd.services.tailscaled-autoconnect = {
    after = [ "tailscaled.service" ];
    wantedBy = [ "tailscaled.service" ];
    serviceConfig.Type = "oneshot";
    script = ''
      ${lib.getExe pkgs.tailscale} up --auth-key=file:${config.sops.secrets."tailscale/key".path} \
        --login-server="$(< ${config.sops.secrets."tailscale/server".path})" \
        ${lib.escapeShellArgs config.services.tailscale.extraUpFlags}
    '';
  };
}
