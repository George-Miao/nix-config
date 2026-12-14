username:
{
  pkgs,
  unit,
  util,
  ...
}:
{
  imports = [
    ../shared
    (import ../shared/sops.nix { desktop = true; })
    ./fonts.nix
  ];

  # Only available on Nix-Darwin
  nix.gc.interval = [
    {
      Hour = 3;
      Minute = 15;
      Weekday = 7;
    }
  ];

  home-manager = {
    users."${username}" = {
      imports = [
        unit.preset.local
      ];
      programs.zsh.shellAliases = {
        copy = "pbcopy";
        paste = "pbpaste";
      };
      home.username = username;
      home.homeDirectory = "/Users/${username}";
      home.packages = with pkgs; [
        tart
        chatgpt
        unixtools.watch
      ];
    };
  };

  security.pam.services.sudo_local.touchIdAuth = true;
  users.users."${username}" = {
    name = username;
    home = "/Users/${username}";
  };

  environment.systemPackages = [
    (util.mk-apply {
      inherit pkgs;
      name = "rb";
      rebuildCommand = "darwin-rebuild switch";
    })
  ];

  system.primaryUser = username;
  system.defaults = {
    dock = {
      autohide = false;
      orientation = "bottom";
      magnification = true;
      largesize = 96;
      mineffect = "genie";
      minimize-to-application = true;
      launchanim = true;
      show-recents = false;
      persistent-apps = [
        "/Applications/Zen.app"
        "/Applications/Spark Desktop.app"
        # "/Applications/Reeder.app"
        "/Applications/Fantastical.app"
        "${pkgs.ghostty-bin}/Applications/Ghostty.app"
        "${pkgs.zed-editor}/Applications/Zed.app"
        # "/Applications/Telegram.app"
        # "/Applications/WeChat.app"
        "/System/Applications/System Settings.app"
        # "/Applications/Things3.app"
        # "/System/Applications/iPhone Mirroring.app"
      ];
    };

    finder = {
      QuitMenuItem = true;
      AppleShowAllExtensions = true;
      _FXShowPosixPathInTitle = true;
      FXEnableExtensionChangeWarning = false;
    };

    NSGlobalDomain = {
      _HIHideMenuBar = false;
      InitialKeyRepeat = 10;
      KeyRepeat = 1;
      "com.apple.swipescrolldirection" = true;
    };

    screencapture.location = "/tmp";

    trackpad = {
      Clicking = true;
      FirstClickThreshold = 0;
      TrackpadThreeFingerDrag = true;
    };
  };
}
