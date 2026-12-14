{
  config,
  pkgs,
  ...
}:
let
  automount_opts = "x-systemd.automount,noauto,x-systemd.idle-timeout=60,x-systemd.device-timeout=5s,x-systemd.mount-timeout=5s";
  options = [
    automount_opts
    "uid=1000"
    "gid=100"
    "credentials=${config.sops.templates."syr-smb.credentials".path}"
  ];
  shares = [
    "download"
    "immich"
    "photo"
    "video"
    "reolink"
    "dev"
  ];
in
{
  sops.secrets."syr/smb/username".sopsFile = ../../sops/everest.json;
  sops.secrets."syr/smb/password".sopsFile = ../../sops/everest.json;
  sops.templates."syr-smb.credentials".content = ''
    username=${config.sops.placeholder."syr/smb/username"}
    password=${config.sops.placeholder."syr/smb/password"}
  '';

  environment.systemPackages = [ pkgs.cifs-utils ];
  fileSystems = builtins.listToAttrs (
    map (share: {
      name = "/data/${share}";
      value = {
        inherit options;
        device = "//truenas.cgs.vec.sh/${share}";
        fsType = "cifs";
      };
    }) shares
  );
}
