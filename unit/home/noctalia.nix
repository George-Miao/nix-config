{
  config,
  inputs,
  lib,
  pkgs,
  util,
  ...
}:
let
  inherit (config.unit.noctalia) battery bluetooth brightness;
  monitor = stat: {
    type = "sysmon";
    inherit stat;
    visualization = "none";
  };
in
{
  imports = [
    inputs.noctalia.homeModules.default
    { options.unit.noctalia = util.panel-options lib; }
  ];

  unit.noctalia-codex.enabled = true;
  unit.pop-wallpaper.enabled = true;

  home.packages = [ pkgs.libnotify ];

  programs.noctalia = {
    enable = true;
    systemd.enable = true;
    settings = {
      theme.mode = "light";
      shell = {
        setup_wizard_enabled = false;
        launch_apps_as_systemd_services = true;
        clipboard_enabled = true;
        clipboard_auto_paste = "off";
      };
      notification.enable_daemon = true;

      wallpaper = {
        enabled = true;
        directory = "${config.home.homeDirectory}/Wallpapers";
        automation = {
          enabled = true;
          interval_seconds = 3600;
        };
      };

      bar.main = {
        position = "top";
        thickness = 30;
        margin_ends = 0;
        margin_edge = 0;
        radius = 0;
        start = [
          "launcher"
          "cpu"
          "memory"
          "temperature"
          "disk"
        ]
        ++ lib.optional battery "battery"
        ++ [
          "workspaces"
          "active_window"
        ];
        center = [ "clock" ];
        end = [
          "codex-usage"
          "volume"
        ]
        ++ lib.optional brightness "brightness"
        ++ lib.optional bluetooth "bluetooth"
        ++ [
          "network"
          "tray"
          "notifications"
          "control-center"
          "session"
        ];
      };
      widget = {
        cpu = monitor "cpu_usage";
        memory = monitor "ram_pct";
        temperature = monitor "cpu_temp";
        disk = monitor "disk_used_pct";
        clock.format = "{:%H:%M:%S %b %d %Y}";
      };
    };
  };
}
