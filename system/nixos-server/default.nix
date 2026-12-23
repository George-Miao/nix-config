{
  imports = [ (import ../shared/sops.nix { desktop = false; }) ];

  unit.sshd.enabled = true;
  home-manager.users.pop.profile.server.enabled = true;
}
