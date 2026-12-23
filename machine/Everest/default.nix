{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  imports = [
    ./hardware.nix
    ./samba.nix
  ];

  unit = {
    wacom.enabled = true;
    logitech.enabled = true;
    atd.enabled = true;
    sshd.enabled = true;
    btrfs.enabled = true;
    nvidia.enabled = true;
    steam.enabled = true;
    obs-studio.enabled = true;
    rotatrix.enabled = true;
    postgresql.enabled = true;
    vscode-server.enabled = true;
    zellij-web.enabled = true;

    niri = {
      enabled = true;
      display = with inputs.nix-kdl.kdl.dsl; [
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
    scrutiny = {
      enabled = true;
      devices = [ "/dev/nvme0" ];
    };
  };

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
