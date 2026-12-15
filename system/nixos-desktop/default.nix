{
  config,
  lib,
  pkgs,
  unit,
  util,
  ...
}:
let
  vncdo = pkgs.python3Packages.vncdotool.overridePythonAttrs (oldAttrs: rec {
    pname = "vncdotool";
    version = "1.4.2";

    src = pkgs.fetchPypi {
      inherit pname version;
      hash = "sha256-A8RuGiGFSFB3Ipypd1IhKXa91kyzblXotHpUYUjn6bA=";
    };

    propagatedBuildInputs = with pkgs.python3Packages; [
      cryptography
      pillow
      twisted
    ];

    # Functional tests require the vncdo entry point before installation.
    enabledTestPaths = [ "tests/unit" ];

    meta = oldAttrs.meta // {
      changelog = "https://github.com/sibson/vncdotool/releases/tag/v${version}";
    };
  });
in
{
  imports = with unit.sys; [
    ../shared
    ../shared/nixos.nix
    (import ../shared/sops.nix { desktop = true; })
    ./fonts.nix
    ./xdg.nix

    ratbag
    fwupd
    adb
    waydroid
    # (unit.sys."usb-automount")
    spacenav
    probe-rs
    flipper
    printer
    docker
    pipewire
    keyring
    gnome-apps
    ydotool
    kdeconnect
  ];

  environment = {
    systemPackages = with pkgs; [
      (util.mk-apply {
        inherit pkgs;
        name = "rb";
        rebuildCommand = "nixos-rebuild switch";
      })
      vncdo
      pkgs.wayvnc
    ];
  };

  services.gvfs.enable = lib.mkIf config.services.displayManager.noctalia-greeter.enable true;

  home-manager.users.pop = {
    imports = with unit; [
      preset.local
      preset.gui
      home.dropbox
      (if config.services.displayManager.noctalia-greeter.enable then home.luciole else home.nautilus)
      home.plex
    ];

    home = {
      packages = with pkgs; [
        pciutils
        glibc
        usbutils
        grub2
        evince
        gnome-clocks
        eog
        gnome-2048
      ];
    };
    programs.zsh.shellAliases = {
      "open" = "setsid xdg-open";
    };
  };
}
