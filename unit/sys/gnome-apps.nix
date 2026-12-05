{ pkgs, ... }:
let
  gnomeSettings = pkgs.symlinkJoin {
    name = "gnome-control-center-standalone";
    paths = [ pkgs.gnome-control-center ];
    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      rm "$out/bin/gnome-control-center" "$out/share/dbus-1/services/org.gnome.Settings.service"
      makeWrapper ${pkgs.gnome-control-center}/bin/gnome-control-center "$out/bin/gnome-control-center" \
        --prefix XDG_CURRENT_DESKTOP : GNOME

      # Calendar starts Settings through D-Bus, not through PATH.
      substitute ${pkgs.gnome-control-center}/share/dbus-1/services/org.gnome.Settings.service \
        "$out/share/dbus-1/services/org.gnome.Settings.service" \
        --replace-fail ${pkgs.gnome-control-center}/bin/gnome-control-center "$out/bin/gnome-control-center"
    '';
  };
in
{
  environment.systemPackages = [
    pkgs.gnome-calendar
    gnomeSettings
    pkgs.gnome-online-accounts-gtk
  ];

  services.gnome = {
    gnome-online-accounts.enable = true;
    evolution-data-server.enable = true;
  };
}
