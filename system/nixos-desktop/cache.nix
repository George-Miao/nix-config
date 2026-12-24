{
  config,
  consts,
  lib,
  pkgs,
  ...
}:
let
  home = config.home-manager.users.pop;
  patched = lib.filterAttrs (name: package: package != pkgs.${name}) (
    lib.optionalAttrs home.unit.zsh.enabled { fzf = home.programs.fzf.package; }
    // lib.optionalAttrs home.unit.direnv.enabled {
      nix-direnv = home.programs.direnv.nix-direnv.package;
    }
    // lib.optionalAttrs home.unit.mailspring.enabled { mailspring = home.unit.mailspring.package; }
    // lib.optionalAttrs home.unit.wluma.enabled { wluma = home.services.wluma.package; }
    // lib.optionalAttrs config.unit.niri.enabled { niri = config.programs.niri.package; }
  );
in
{
  nix.settings = {
    substituters = [ "https://pop.cachix.org" ];
    trusted-public-keys = [ consts.popCachix ];
  };

  system.build.desktop-cache = pkgs.linkFarm "desktop-cache-${config.networking.hostName}" (
    patched
    // lib.optionalAttrs config.unit.xe-reclaim.enabled { xe = config.system.build.xe-reclaim; }
    # Missing secondary outputs would force the same package to compile again.
    // lib.optionalAttrs (patched ? fzf) { fzf-man = patched.fzf.man; }
    // lib.optionalAttrs (patched ? niri) { niri-doc = patched.niri.doc; }
    // lib.optionalAttrs (patched ? niri.libinput) {
      niri-base = patched.niri.unwrapped;
      libinput = patched.niri.libinput.out;
      libinput-dev = patched.niri.libinput.dev;
    }
  );
}
