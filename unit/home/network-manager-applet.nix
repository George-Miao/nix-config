{ lib, pkgs, ... }:
{
  services.network-manager-applet.enable = true;
  systemd.user.services.network-manager-applet.Service.ExecStart =
    lib.mkForce "${lib.getExe' pkgs.networkmanagerapplet "nm-applet"} --indicator";
}
