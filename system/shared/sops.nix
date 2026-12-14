{ desktop }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.sops) placeholder;
  linux = pkgs.stdenv.hostPlatform.isLinux;
  desktopFile = ../../sops/desktop.json;
  userFile = content: {
    inherit content;
    owner = "pop";
  };
in
{
  sops = {
    age = {
      keyFile = "/var/lib/sops-nix/key.txt";
      sshKeyPaths = [ ];
    };
    gnupg.sshKeyPaths = [ ];
    defaultSopsFormat = "json";
    defaultSopsFile = ../../sops/common.json;

    secrets = {
      "github/user" = { };
      "github/oauth_token" = { };
      "cargo/token" = { };
    }
    // lib.optionalAttrs desktop (
      lib.genAttrs
        [ "forgejo/host" "forgejo/name" "forgejo/token" "headscale/address" "headscale/api_key" ]
        (_: {
          sopsFile = desktopFile;
        })
      // lib.genAttrs [ "github/zed_mcp_token" "bitwarden" "syncthing/settings" ] (
        _:
        {
          sopsFile = desktopFile;
          owner = "pop";
        }
        // lib.optionalAttrs linux { restartUnits = [ "home-manager-pop.service" ]; }
      )
    );

    templates = {
      "cargo.toml" = userFile ''
        [registry]
        token = "${placeholder."cargo/token"}"
      '';
      "gh-hosts.yml" = userFile (
        builtins.toJSON {
          "github.com" = {
            users.${placeholder."github/user"}.oauth_token = placeholder."github/oauth_token";
            git_protocol = "https";
            oauth_token = placeholder."github/oauth_token";
            user = placeholder."github/user";
          };
        }
      );
    }
    // lib.optionalAttrs desktop {
      "forgejo-keys.json" = userFile (
        builtins.toJSON {
          hosts.${placeholder."forgejo/host"} = {
            type = "Application";
            name = placeholder."forgejo/name";
            token = placeholder."forgejo/token";
          };
        }
      );
      "headscale.yaml" = userFile ''
        cli:
          address: "${placeholder."headscale/address"}"
          api_key: "${placeholder."headscale/api_key"}"
      '';
    };
  };
}
