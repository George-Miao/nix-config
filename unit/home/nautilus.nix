{ lib, pkgs, ... }:
{
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    home.packages = [ pkgs.nautilus ];

    dconf.settings."org/gnome/nautilus/preferences" = {
      default-sort-order = "mtime";
      default-sort-in-reverse-order = true;
      show-delete-permanently = true;
      thumbnail-limit = lib.hm.gvariant.mkUint64 200;
    };
  };
}
