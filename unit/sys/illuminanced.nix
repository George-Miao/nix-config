{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.unit.illuminanced) backlight;
  panel = "/sys/class/backlight/${backlight}";
  settings = (pkgs.formats.toml { }).generate "illuminanced.toml" {
    general = {
      illuminance_file = "/sys/bus/iio/devices/iio:device*/in_illuminance_raw";
      backlight_file = "${panel}/brightness";
      max_backlight_file = "${panel}/max_brightness";
      # Niri handles the keys. Don't open any input devices.
      event_device_mask = "";
      event_device_name = "";
      switch_key_code = 0;
      enable_max_brightness_mode = false;
      check_period_in_seconds = 1;
      step_barrier = 0.1;
      min_backlight = 0;
      light_steps = 21; # Levels 0 through 20 in 5% increments.
    };
    light = {
      points_count = 6;
      illuminance_0 = 0;
      light_0 = 2;
      illuminance_1 = 20;
      light_1 = 4;
      illuminance_2 = 100;
      light_2 = 7;
      illuminance_3 = 300;
      light_3 = 10;
      illuminance_4 = 700;
      light_4 = 14;
      illuminance_5 = 2500;
      light_5 = 20;
    };
  };
in
{
  options.unit.illuminanced.backlight = lib.mkOption { type = lib.types.str; };

  config = {
    # Grant the session access to this panel only, on switch and on device add.
    systemd.tmpfiles.rules = [ "z ${panel}/brightness - pop - -" ];
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="backlight", KERNEL=="${backlight}", RUN+="${pkgs.coreutils}/bin/chown pop ${panel}/brightness"
    '';

    system.build.adjustBrightness = pkgs.writeShellApplication {
      name = "adjust-brightness";
      runtimeInputs = [
        pkgs.systemd
        pkgs.brightnessctl
      ];
      text = ''
        systemctl --user restart illuminanced.timer
        exec brightnessctl --device=${lib.escapeShellArg backlight} set "$1"
      '';
    };

    home-manager.users.pop.systemd.user = {
      services.illuminanced = {
        Unit = {
          Description = "Adjust panel brightness to ambient light";
          PartOf = [ "graphical-session.target" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          ExecStart = "${lib.getExe pkgs.illuminanced} --no-fork --config ${settings}";
          # Foreground mode traces every sensor sample to stdout.
          StandardOutput = "null";
          StandardError = "journal";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };

      # Starting the timer stops the writer before brightnessctl changes the panel.
      timers.illuminanced = {
        Unit = {
          Description = "Resume automatic brightness after the last manual adjustment";
          PartOf = [ "graphical-session.target" ];
          Conflicts = [ "illuminanced.service" ];
          # Holding a brightness key restarts the timer on every repeat.
          StartLimitIntervalSec = 0;
        };
        Timer = {
          OnActiveSec = "30min";
          AccuracySec = "1s";
          RemainAfterElapse = false;
        };
      };
    };
  };
}
