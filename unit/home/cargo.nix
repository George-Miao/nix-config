{ config, osConfig, ... }:
{
  home.file.cargo_config = {
    target = ".cargo/config.toml";
    text = ''
      [build]
      target-dir = "/tmp/rust-target"
    '';
  };

  home.file.".cargo/credentials.toml".source =
    config.lib.file.mkOutOfStoreSymlink
      osConfig.sops.templates."cargo.toml".path;
}
