{ config, osConfig, ... }:
{
  programs.gh.enable = true;
  xdg.configFile."gh/hosts.yml".source =
    config.lib.file.mkOutOfStoreSymlink
      osConfig.sops.templates."gh-hosts.yml".path;
}
