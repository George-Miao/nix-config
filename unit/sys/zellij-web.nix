{
  config,
  lib,
  pkgs,
  util,
  ...
}:
let
  machine = config.networking.hostName;
  tunnelName = "${lib.toLower machine}-zellij";
  zoneName = "vec.sh";
  hostname = "${tunnelName}.${zoneName}";
  port = "8082";
  provision = util.mk-cloudflare-tunnel {
    inherit
      pkgs
      tunnelName
      hostname
      zoneName
      ;
    origin = "http://127.0.0.1:${port}";
    userCredential = true;
  };
in
{
  sops.secrets = lib.genAttrs [ "cloudflare/account_id" "cloudflare/token" ] (_: {
    sopsFile = ../../sops/cloudflare.json;
    owner = "pop";
  });

  system.build.provisionZellijWeb = pkgs.writeShellApplication {
    name = "provision-zellij-web";
    text = ''
      if [[ $(id -un) != pop || $(< /proc/sys/kernel/hostname) != ${lib.escapeShellArg machine} ]]; then
        echo 'Run as pop on ${machine}.' >&2
        exit 1
      fi
      export CREDENTIALS_DIRECTORY=${builtins.dirOf config.sops.secrets."cloudflare/token".path}
      exec ${lib.getExe provision}
    '';
  };

  home-manager.users.pop.systemd.user.services = {
    zellij-web = {
      Unit.Description = "Zellij web server";
      Service = {
        ExecStart = "${lib.getExe pkgs.zellij} web --start --ip 127.0.0.1 --port ${port}";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    cloudflared-zellij = {
      Unit = {
        Description = "Cloudflare tunnel for ${hostname}";
        After = [ "zellij-web.service" ];
        Requires = [ "zellij-web.service" ];
      };
      Service = {
        LoadCredentialEncrypted = "tunnel:%h/.config/credstore.encrypted/${hostname}";
        ExecStart = "${lib.getExe pkgs.cloudflared} tunnel --no-autoupdate run --token-file %d/tunnel";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
