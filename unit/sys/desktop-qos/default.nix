{
  config,
  lib,
  pkgs,
  util,
  ...
}:
let
  batch = {
    serviceConfig = {
      Slice = "batch.slice";
      IOAccounting = true;
    };
  };
  userSlice = weight: {
    overrideStrategy = "asDropin";
    sliceConfig = {
      CPUWeight = weight;
      IOAccounting = true;
    };
  };
  sync = {
    Service = {
      Slice = "background.slice";
      IOAccounting = true;
    };
  };
  python = pkgs.python3.withPackages (ps: [ ps.dbus-python ]);
  systemdRun = lib.getExe' config.systemd.package "systemd-run";
  # The display manager starts Gamescope outside the user manager. Gamescope
  # prepends its own tools, so the Steam launcher is not first in PATH.
  sessionEntry =
    name: slice:
    pkgs.writeShellScriptBin name ''
      entry="''${0%/*}:"
      export PATH="''${PATH/"$entry"/}"
      exec ${systemdRun} --user --scope --quiet --collect --slice=${slice}.slice \
        --unit="${slice}-${name}-$$.scope" --expand-environment=no -- ${name} "$@"
    '';
  sessionPath = lib.makeBinPath [
    (sessionEntry "gamescope" "session")
    (sessionEntry "steam" "app")
  ];
  bgRun = pkgs.writeShellApplication {
    name = "bg-run";
    text = ''
      if (( $# == 0 )); then
        echo 'usage: bg-run COMMAND [ARG...]' >&2
        exit 2
      fi

      # Keep the caller's terminal, working directory, environment and literal arguments.
      exec ${systemdRun} \
        --user --scope --quiet --collect --slice=background.slice \
        --property=IOAccounting=yes --description="Background: ''${1##*/}" \
        --expand-environment=no -- "$@"
    '';
  };
in
{
  nix.settings.max-jobs = 2;

  # Root otherwise builds directly in the caller's cgroup. Only the daemon's
  # work belongs in batch.slice, not the activation itself.
  system.build.rb = util.mk-apply {
    inherit pkgs;
    name = "rb";
    rebuildCommand = "NIX_REMOTE=daemon nixos-rebuild switch";
  };

  programs.steam.gamescopeSession.env.PATH =
    lib.mkIf config.programs.steam.gamescopeSession.enable "${sessionPath}:$PATH";

  systemd = {
    # Compete with user.slice directly, not with login and networking in system.slice.
    slices.batch = {
      description = "Local builds and scheduled maintenance";
      sliceConfig = {
        CPUWeight = 25;
        IOAccounting = true;
      };
    };
    services = {
      nix-daemon = batch;
      nix-gc = batch;
      nix-optimise = batch;
      "btrfs-scrub@" = lib.mkIf config.services.btrfs.autoScrub.enable batch;
      fstrim = lib.mkIf config.services.fstrim.enable (batch // { enableDefaultPath = false; });
    };

    user.slices = {
      session = userSlice 200;
      game = {
        description = "Running Steam games";
        sliceConfig = {
          CPUWeight = 180;
          IOAccounting = true;
        };
      };
      app = userSlice 100;
      background = userSlice 30;
    };
    # The desktop autostart generator puts the input method in app.slice.
    user.services."app-org.fcitx.Fcitx5@autostart" = {
      overrideStrategy = "asDropin";
      enableDefaultPath = false;
      serviceConfig.Slice = "session.slice";
    };
  };

  home-manager.users.pop = {
    # Install iostat and pidstat for on-demand measurements, not a collector.
    home.packages = [
      bgRun
      pkgs.sysstat
    ];
    systemd.user.services = {
      desktop-qos = {
        Unit.Description = "Classify desktop jobs and Steam games";
        Install.WantedBy = [ "default.target" ];
        Service = {
          ExecStart = "${python}/bin/python3 -su ${./desktop_qos.py}";
          Restart = "on-failure";
          RestartSec = 5;
          NoNewPrivileges = true;
        };
      };
      syncthing = sync;
      maestral = sync;
    };
  };
}
