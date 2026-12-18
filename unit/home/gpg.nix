{
  consts,
  lib,
  pkgs,
  ...
}:
{
  programs.gpg = {
    enable = true;
    scdaemonSettings = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      disable-ccid = true;
    };
    publicKeys = [
      {
        text = consts.gpg;
        trust = 5;
      }
    ];
  };
}
