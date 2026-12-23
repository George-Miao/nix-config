{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (config.unit.zurg_rclone) target;
  cmd = lib.strings.concatMapStrings (x: " " + x) [
    "${pkgs.rclone}/bin/rclone"
    "--config=${config.sops.templates."zurg-rclone.conf".path}"
    "mount"
    "zurg:"
    target
    "--allow-non-empty"
    "--allow-other"
    "--uid=1000"
    "--gid=1000"
    "--umask=002"
    "--dir-cache-time=30s"
    "--vfs-cache-mode=writes"
  ];
in
{
  options.unit.zurg_rclone.target = lib.mkOption { type = lib.types.str; };

  config = {
    sops.secrets."zurg/webdav".sopsFile = ../../sops/yul.json;
    sops.templates."zurg-rclone.conf" = {
      content = ''
        [zurg]
        type = webdav
        url = ${config.sops.placeholder."zurg/webdav"}
        vendor = other
        pacer_min_sleep = 0
      '';
      restartUnits = [ "zurg_rclone.service" ];
    };

    systemd.services.zurg_rclone = {
      description = "Rclone service for zurg";
      requires = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];
      script = cmd;
      postStop = ''
        fusermount -u ${target}
      '';
    };
  };
}
