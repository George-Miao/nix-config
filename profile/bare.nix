{ lib, pkgs, ... }:
{
  home.stateVersion = "23.11";
  home.sessionVariables.EDITOR = "vim";

  unit = {
    git.enabled = lib.mkDefault true;
    zsh.enabled = lib.mkDefault true;
    eza.enabled = lib.mkDefault true;
  };

  home.packages = with pkgs; [
    dig
    file
    openssl
    bat
    vim
    wget
    curl
  ];
}
