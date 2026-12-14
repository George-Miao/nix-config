{ inputs, config, ... }:
{
  sops.templates."nix-access-tokens.conf" = {
    owner = "pop";
    content = "access-tokens = github.com=${config.sops.placeholder."github/oauth_token"}\n";
  };
  nixpkgs.config = {
    problems.handlers = {
      nvidia-x11.broken = "ignore"; # or "ignore"
    };
  };

  nix = {
    registry.nixpkgs.flake = inputs.nixpkgs;
    extraOptions = "!include ${config.sops.templates."nix-access-tokens.conf".path}";
    settings = {
      download-buffer-size = 4294967296;
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [
        "pop"
        "root"
        "wheel"
      ];
      substituters = [
        "https://zed.cachix.org"
        "https://tamesu.cachix.org"
        "https://cache.nixos.org/"
      ];
      trusted-public-keys = [
        "zed.cachix.org-1:/pHQ6dpMsAZk2DiP4WCL0p9YDNKWj2Q5FL20bNmw1cU="
        "tamesu.cachix.org-1:4IOfeuqbrbZWW5ZS1BpgVAMI8+sB2CjhlBCpQ4/xlLQ="
      ];
    };
    gc = {
      automatic = true;
      options = "--delete-older-than 30d";
    };
  };
}
