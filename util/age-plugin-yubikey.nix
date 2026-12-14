pkgs:
let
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
in
# Select the v2 recipient format instead of the v1 plugin in age 1.3.
pkgs.lib.hiPrio (
  pkgs.symlinkJoin {
    name = plugin.name;
    paths = [ plugin ];
    postBuild = ''
      ln -s age-plugin-yubikey "$out/bin/age-plugin-tagpq"
    '';
  }
)
