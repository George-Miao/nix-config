{
  config,
  osConfig,
  pkgs,
  lib,
  ...
}:
let
  keys = osConfig.sops.templates."forgejo-keys.json".path;
in
{
  home.packages = [ pkgs.forgejo-cli ];

  programs.zsh.shellAliases = {
    fj = ''${lib.getExe pkgs.forgejo-cli} --host "$(${lib.getExe pkgs.jq} -r '.hosts | keys[0]' ${keys})"'';
  };

  xdg.dataFile."forgejo-cli/keys.json".source = config.lib.file.mkOutOfStoreSymlink keys;
}
