{ lib, pkgs, ... }:
{
  services.wluma = {
    enable = true;
    # https://github.com/NixOS/nixpkgs/pull/596513
    package = pkgs.wluma.overrideAttrs (
      final: old: {
        version = "5.0.4";
        src = pkgs.fetchFromGitHub {
          owner = "max-baz";
          repo = "wluma";
          tag = final.version;
          hash = "sha256-74DUlFkLK4RncESgKTmUfLH6aZPnDPzrISpJ8OKc0sg=";
        };
        cargoHash = "sha256-SQwtziGI8/RLynrj6dqTsqqmBlYFU/wfnBfrkyiYK0k=";
        nativeBuildInputs = lib.remove pkgs.marked-man old.nativeBuildInputs;
        buildInputs = old.buildInputs ++ [ pkgs.pipewire ];
        patches = (old.patches or [ ]) ++ [ ./backlight.patch ];
      }
    );
  };
}
