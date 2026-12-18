pkgs:
let
  inherit (pkgs) lib;
  linux = pkgs.stdenv.hostPlatform.isLinux;
  plugin = pkgs.age-plugin-yubikey.overrideAttrs (
    final: _: {
      version = "0.6.0";
      src = pkgs.fetchFromGitHub {
        owner = "str4d";
        repo = "age-plugin-yubikey";
        tag = "v${final.version}";
        hash = "sha256-BLiwOLXYR8cXV0RwB/mgGeYubAi3vwvvkHpnZz2FayY=";
      };
      cargoHash = "sha256-vtamtRysiB22GA40gaeScQiElH9+VZcSa97CjTodhHA=";
    }
  );
  releaseCard = lib.escapeShellArg ''
    if [ "''${1:-}" = --age-plugin=identity-v1 ]; then
      ${lib.getExe' pkgs.gnupg "gpgconf"} --kill scdaemon >&2 || exit "$?"
    fi
  '';
in
lib.hiPrio (
  pkgs.symlinkJoin {
    name = plugin.name;
    paths = [ plugin ];
    nativeBuildInputs = lib.optional linux pkgs.makeWrapper;
    postBuild =
      # GnuPG can cache the OpenPGP PIN in exclusive mode. Release its PC/SC
      # connection before age decrypts with PIV; public-key encryption is offline.
      lib.optionalString linux ''
        wrapProgram "$out/bin/age-plugin-yubikey" --run ${releaseCard}
      ''
      # Select the v2 recipient format instead of the v1 plugin in age 1.3.
      + ''
        ln -s age-plugin-yubikey "$out/bin/age-plugin-tagpq"
      '';
  }
)
