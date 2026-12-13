{ pkgs, ... }:
{
  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
    nix-direnv.package = pkgs.nix-direnv.overrideAttrs (old: {
      # Patch the original script before resholve resolves its commands.
      src = old.src.overrideAttrs (src: {
        patches = (src.patches or [ ]) ++ [ ../../patch/nix-direnv/refresh-gcroot-symlinks.patch ];
      });
    });
  };
}
