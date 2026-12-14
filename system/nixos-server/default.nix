{
  unit,
  ...
}:
{
  imports = [
    ../shared
    ../shared/nixos.nix
    (import ../shared/sops.nix { desktop = false; })
    unit.sys.sshd
  ];

  home-manager.users.pop = {
    imports = [ unit.preset.server ];
  };
}
