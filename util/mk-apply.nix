{
  pkgs,
  name,
  rebuildCommand,
}:
pkgs.writeShellApplication {
  inherit name;

  text = ''
    config_dir="''${NIX_CONFIG_DIR:-$HOME/.nix-config}"

    # Resolve relative paths from the caller, bypassing CDPATH and cd's special "-" argument.
    if [[ $config_dir != /* ]]; then
      config_dir="./$config_dir"
    fi
    cd "$config_dir"

    ${pkgs.git}/bin/git add --all
    sudo ${rebuildCommand} --flake .
  '';
}
