{
  config,
  pkgs,
  lib,
  inputs,
  util,
  ...
}:
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
    ./disk.nix
    ./hardware.nix
  ];

  unit = {
    fprintd.enabled = true;
    logitech.enabled = true;
    atd.enabled = true;
    btrfs.enabled = true;
    desktop-qos.enabled = true;
    steam.enabled = true;
    swaylock.enabled = true;
    scrutiny.enabled = true;

    niri = {
      enabled = true;
      battery = true;
      bluetooth = true;
      brightness = true;
      display = with inputs.nix-kdl.kdl.dsl; [
        (n "output" "China Star Optoelectronics Technology Co., Ltd MND508ZB1-1 Unknown" [
          (n "scale" 1.7)
        ])
      ];
      extraKeybinds = with inputs.nix-kdl.kdl.dsl; [
        (n "Mod+L"
          {
            hotkey-overlay-title = "Lock the Computer";
            repeat = false;
          }
          [
            (n "spawn" (lib.getExe pkgs.swaylock-effects) "--screenshots" "--effect-blur" "10x10")
          ]
        )
        (n "XF86AudioPrev" { allow-when-locked = true; } [
          (n "spawn" (lib.getExe pkgs.playerctl) "previous")
        ])
        (n "XF86AudioPlay" { allow-when-locked = true; } [
          (n "spawn" (lib.getExe pkgs.playerctl) "play-pause")
        ])
        (n "XF86AudioNext" { allow-when-locked = true; } [
          (n "spawn" (lib.getExe pkgs.playerctl) "next")
        ])
        (n "XF86MonBrightnessDown" { allow-when-locked = true; } [
          (n "spawn" (lib.getExe pkgs.brightnessctl) "--class=backlight" "set" "5%-")
        ])
        (n "XF86MonBrightnessUp" { allow-when-locked = true; } [
          (n "spawn" (lib.getExe pkgs.brightnessctl) "--class=backlight" "set" "+5%")
        ])
        (n "XF86RFKill"
          {
            allow-when-locked = true;
            repeat = false;
          }
          [
            (n "spawn" (lib.getExe' pkgs.util-linux "rfkill") "toggle" "all")
          ]
        )
        (n "XF86AudioMedia" { repeat = false; } [
          (n "spawn" (lib.getExe pkgs.playerctl) "play-pause")
        ])
      ];
      gestureSwipeFingers = 4;
      gaps = 5;
      macbookTouchpad = true;
      swapCaps = true;
      threeFingerDrag = true;
    };
  };

  home-manager.users.pop = {
    unit.network-manager-applet.enabled = true;
    unit.wluma.enabled = true;
    home.packages = [ pkgs.osu-lazer-bin ];

    services.swayidle = {
      enable = true;
      events.before-sleep = "${lib.getExe pkgs.swaylock-effects} --daemonize --screenshots --effect-blur 10x10";
    };

    services.wluma.settings = {
      als.iio.path = "/sys/bus/iio/devices";
      # Keep automatic brightness limited to the panel, as before wluma 5.
      idle.enabled = false;
      keyboard = [
        {
          name = "chromeos::kbd_backlight";
          path = "/sys/class/leds/chromeos::kbd_backlight";
          enabled = false;
        }
      ];
      output.backlight = [
        {
          name = "eDP-1";
          capturer = "none";
          gamma = false;
          path = "/sys/class/backlight/intel_backlight";
        }
      ];
    };
    programs.alacritty.settings.font.size = lib.mkForce 11;
    programs.ghostty.settings.font-size = lib.mkForce 11;
  };

  # Only public package outputs belong here. CI publishes their runtime closures.
  system.build.akan-cache =
    let
      home = config.home-manager.users.pop;
      niri = config.programs.niri.package;
    in
    pkgs.linkFarm "akan-cache" {
      inherit niri;
      # The compiled binary is a build input, not a runtime dependency of the rewrite.
      niri-base = niri.unwrapped or niri;
      wluma = home.services.wluma.package;
      mailspring = home.unit.mailspring.package;
      fzf = home.programs.fzf.package;
      age-plugin-yubikey = util.age-plugin-yubikey pkgs;
      tamesu = inputs.tamesu.packages.${pkgs.stdenv.hostPlatform.system}.tamesu;
    };

  system.stateVersion = "26.05";

  networking.hostName = "Akan";
  networking.networkmanager.enable = true;

  hardware.bluetooth.enable = true;
  hardware.framework.enableKmod = false;

  boot = {
    # Linux 6.18 lacks the Xe fix for reclaim during 4 MiB allocations.
    kernelPackages = pkgs.linuxPackages_latest;

    # Read the RTC before systemd restores the saved clock.
    initrd.kernelModules = [ "rtc_cmos" ];
    extraModprobeConfig = ''
      options cros_charge_control probe_with_fwk_charge_control=1
    '';
    kernelModules = [
      "cros_ec"
      "cros_ec_lpcs"
      "cros_charge_control"
    ];
    kernel.sysctl."vm.swappiness" = 100;
    zswap.enable = true;
    loader = {
      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };
      systemd-boot = {
        enable = true;
        configurationLimit = 3;
        edk2-uefi-shell.enable = true;
      };
    };
  };

  time.timeZone = lib.mkDefault "America/New_York";

  systemd.sleep.settings.Sleep.HibernateDelaySec = "1h";

  systemd.services.framework-charge-thresholds = {
    description = "Set Framework battery charge thresholds";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-modules-load.service" ];
    unitConfig.ConditionPathExists = "/sys/class/power_supply/BAT1/charge_control_start_threshold";
    serviceConfig.Type = "oneshot";
    script = ''
      echo 75 > /sys/class/power_supply/BAT1/charge_control_start_threshold
      echo 80 > /sys/class/power_supply/BAT1/charge_control_end_threshold
    '';
  };

  systemd.services.btintel-pcie-hibernate = {
    description = "Unload Intel Bluetooth before hibernation";
    requiredBy = [ "systemd-hibernate.service" ];
    before = [ "systemd-hibernate.service" ];
    path = [ pkgs.kmod ];
    script = "modprobe -r btintel_pcie";
    postStop = "modprobe btintel_pcie";
    unitConfig = {
      DefaultDependencies = false;
      StopWhenUnneeded = true;
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
  };

  services = {
    logind.settings.Login.HandleLidSwitch = "suspend-then-hibernate";
    automatic-timezoned.enable = true;
    fprintd.tod.enable = lib.mkForce false;
  };
}
