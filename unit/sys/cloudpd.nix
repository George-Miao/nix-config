{
  mount,
  timezone ? "America/New_York",
  webui ? true,
  port ? 8080,
}:
{ config, lib, ... }:
let
  keys = [
    "cloudpd/username"
    "smtp/host"
    "smtp/password"
    "smtp/username"
  ];
in
{
  sops.secrets = lib.genAttrs keys (_: {
    sopsFile = ../../sops/other.json;
    restartUnits = [ "${config.virtualisation.oci-containers.backend}-cloudpd.service" ];
  });
  virtualisation.oci-containers.containers.cloudpd = {
    image = "icloudpd/icloudpd:latest";
    environment = {
      TZ = "America/New_York";
    };
    volumes = [
      "${mount}:/data"
    ]
    ++ map (key: "${config.sops.secrets.${key}.path}:/run/credentials/${key}:ro") keys;
    ports = lib.optional webui "${builtins.toString port}:8080";
    entrypoint = "/bin/sh";
    cmd = lib.flatten [
      "-ec"
      ''
        exec /app/icloudpd --directory /data \
          --username "$(cat /run/credentials/cloudpd/username)" \
          --smtp-host "$(cat /run/credentials/smtp/host)" \
          --smtp-password "$(cat /run/credentials/smtp/password)" \
          --smtp-username "$(cat /run/credentials/smtp/username)" "$@"
      ''
      "icloudpd"
      "--notification-email"
      "gm@miao.dev"
      "--notification-email-from"
      "icloudpd@miao.dev"
      (lib.optional webui [
        "--password-provider"
        "webui"
      ])
      (lib.optional webui [
        "--mfa-provider"
        "webui"
      ])
    ];
  };
}
