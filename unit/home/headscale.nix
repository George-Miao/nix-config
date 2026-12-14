{
  pkgs,
  config,
  osConfig,
  ...
}:
{
  home.packages = with pkgs; [
    headscale
  ];

  home.file.".headscale/config.yaml".source =
    config.lib.file.mkOutOfStoreSymlink
      osConfig.sops.templates."headscale.yaml".path;
}
