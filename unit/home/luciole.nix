{ config, inputs, ... }:
{
  imports = [ inputs.luciole.homeModules.default ];

  programs.luciole = {
    enable = true;
    settings.browser = {
      color_scheme = "light";
      sort_by = "modified";
      sort_descending = true;
      show_permanent_deletion = true;
      thumbnail_max_file_mib = 200;
    };
  };

  # Prefer Luciole for “Show in Folder” even if another file manager is installed.
  xdg.dataFile."dbus-1/services/org.freedesktop.FileManager1.service".source =
    "${config.programs.luciole.package}/share/dbus-1/services/dev.noctalia.luciole.FileManager1.service";
}
