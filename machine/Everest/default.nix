{
  config,
  pkgs,
  lib,
  unit,
  inputs,
  ...
}:
{
  imports =
    let
      kdl = inputs.nix-kdl.kdl;
      niri = unit.sys.niri {
        display = with kdl.dsl; [
          (n "output" "LG Electronics LG TV SSCR2 0x01010101" [
            (n "mode" "3840x2160@119.880")
            (n "scale" 1.3)
            (n "transform" "normal")
            (n "position" {
              x = 0;
              y = 0;
            })
            (n "focus-at-startup")
          ])
        ];
      };
      scrutiny = unit.sys.scrutiny {
        devices = [
          "/dev/nvme0"
        ];
      };
    in
    with unit.sys;
    [
      wacom
      logitech
      atd
      sshd
      btrfs
      nvidia
      steam
      obs-studio
      rotatrix
      postgresql
      vscode-server
      zellij-web
      # virtualbox # Wait for https://github.com/NixOS/nixpkgs/pull/512148

      niri
      scrutiny

      ./hardware.nix
      ./samba.nix
    ];

  home-manager.users.pop = {
    home.packages = with pkgs; [
      android-studio
      osu-lazer-bin
    ];
    programs.alacritty.settings.font.size = lib.mkForce 11;
    programs.ghostty.settings.font-size = lib.mkForce 11;
  };

  system.stateVersion = "24.05";

  networking.hostName = "Everest";

  services.netbird.clients.default.config.DisableDNS = false;
  systemd.services.netbird.restartTriggers = [
    config.environment.etc."netbird/config.d/50-nixos.json".source
  ];

  boot = {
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

  time.timeZone = "America/New_York";
}
