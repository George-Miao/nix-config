{ pkgs, ... }:
{
  fonts = {
    fontDir.enable = true;
    packages = import ../shared/font-pkgs.nix { inherit pkgs; };

    fontconfig = {
      defaultFonts = {
        emoji = [ "Noto Color Emoji" ];
        monospace = [
          "Cascadia Code"
          "Caskaydia Cove"
          "Source Han Sans"
        ];
        sansSerif = [
          "Noto Sans"
          "Source Han Sans"
        ];
        serif = [
          "Noto Serif"
          "Source Han Serif"
        ];
      };
    };
  };
}
