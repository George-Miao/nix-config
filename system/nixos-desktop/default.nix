{
  config,
  lib,
  pkgs,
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
  imports = [
    (import ../shared/sops.nix { desktop = true; })
    ./cache.nix
    ./fonts.nix
    ./xdg.nix
  ];

  unit = {
    ratbag.enabled = lib.mkDefault true;
    fwupd.enabled = lib.mkDefault true;
    adb.enabled = lib.mkDefault true;
    usb-automount.enabled = lib.mkDefault true;
    waydroid.enabled = lib.mkDefault true;
    spacenav.enabled = lib.mkDefault true;
    probe-rs.enabled = lib.mkDefault true;
    flipper.enabled = lib.mkDefault true;
    printer.enabled = lib.mkDefault true;
    docker.enabled = lib.mkDefault true;
    pipewire.enabled = lib.mkDefault true;
    oo7.enabled = lib.mkDefault true;
    gnome-apps.enabled = lib.mkDefault true;
    ydotool.enabled = lib.mkDefault true;
    kdeconnect.enabled = lib.mkDefault true;
  };

  system.build.rb = lib.mkDefault (
    util.mk-apply {
      inherit pkgs;
      name = "rb";
      rebuildCommand = "nixos-rebuild switch";
    }
  );

  environment = {
    systemPackages = with pkgs; [
      config.system.build.rb
      vncdo
      pkgs.wayvnc
    ];
  };

  services.gvfs.enable = lib.mkIf config.services.displayManager.noctalia-greeter.enable true;

  home-manager.users.pop = {
    profile.local.enabled = true;
    profile.gui.enabled = true;
    unit = {
      dropbox.enabled = lib.mkDefault true;
      luciole.enabled = lib.mkDefault config.services.displayManager.noctalia-greeter.enable;
      nautilus.enabled = lib.mkDefault (!config.services.displayManager.noctalia-greeter.enable);
      plex.enabled = lib.mkDefault true;
    };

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
