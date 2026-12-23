{ lib, pkgs, ... }:
{
  profile.bare.enabled = true;

  unit = {
    python.enabled = lib.mkDefault true;
    rust.enabled = lib.mkDefault true;
    nix-index.enabled = lib.mkDefault true;
    jujutsu.enabled = lib.mkDefault true;
    cargo.enabled = lib.mkDefault true;
    starship.enabled = lib.mkDefault true;
    gpg.enabled = lib.mkDefault true;
    direnv.enabled = lib.mkDefault true;
    gh.enabled = lib.mkDefault true;
  };

  home.packages = with pkgs; [
    dust
    pv
    rnr
    xdg-utils
    htop
    sops
    age
    xh
    fd
    ouch
    ripgrep
  ];
}
