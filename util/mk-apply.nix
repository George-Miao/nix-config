{
  pkgs,
  name,
  rebuildCommand,
}:
pkgs.writeShellApplication {
  inherit name;
  runtimeInputs = [
    pkgs.git
    pkgs.git-lfs
  ];

  text = ''
    config_dir="''${NIX_CONFIG_DIR:-$HOME/.nix-config}"

    # Resolve relative paths from the caller, bypassing CDPATH and cd's special "-" argument.
    if [[ $config_dir != /* ]]; then
      config_dir="./$config_dir"
    fi
    cd "$config_dir"

    # Never stage the binary itself, even on a checkout without LFS filters.
    git -c 'filter.lfs.clean=git-lfs clean -- %f' -c filter.lfs.required=true add --all

    ${pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      image=assets/Rotatrix-linux-x86_64.AppImage
      if git lfs pointer --check --file="$image"; then
        enabled=$(nix eval --json ".#nixosConfigurations.$(< /proc/sys/kernel/hostname).config.unit.rotatrix.enabled")
        if [[ $enabled == true ]]; then
          # Without a clean filter, LFS downloads the object but skips checkout.
          if ! git config --get filter.lfs.clean >/dev/null; then
            git lfs install --local --skip-repo
          fi
          git lfs pull --include="$image" --exclude=""
          if git lfs pointer --check --file="$image"; then
            echo "Git LFS did not check out $image" >&2
            exit 1
          fi
        fi
      fi
    ''}
    sudo ${rebuildCommand} --flake .
  '';
}
