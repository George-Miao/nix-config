{ lib, pkgs, ... }:
let
  hanFallbacks =
    family:
    let
      variant =
        suffix: comparison:
        lib.concatMapStrings (lang: ''
          <match target="pattern">
            <test name="lang" compare="${comparison}"><string>${lang}</string></test>
            <test name="family" qual="not_first"><string>${family} SC</string></test>
            <edit name="family" mode="assign" binding="same">
              <string>${family}${suffix}</string>
            </edit>
          </match>
        '');
      # Fontconfig keeps script tags case-sensitive. Exact matches avoid matching bare zh.
      chinese = suffix: tags: variant suffix "eq" (lib.unique (tags ++ map lib.toLower tags));
    in
    variant "" "contains" [ "ja" ]
    + variant " K" "contains" [ "ko" ]
    + chinese " HC" [
      "zh-hk"
      "zh-mo"
      "zh-Hant-HK"
      "zh-Hant-MO"
    ]
    + chinese " TC" [
      "zh-tw"
      "zh-Hant"
      "zh-Hant-TW"
    ];
in
{
  fonts = {
    fontDir.enable = true;
    packages = import ../shared/font-pkgs.nix { inherit pkgs; };

    fontconfig = {
      # Run after 52-nixos-default-fonts.conf so only the Han fallback changes.
      confPackages = [
        (pkgs.writeTextDir "etc/fonts/conf.d/53-source-han.conf" ''
          <fontconfig>
            ${hanFallbacks "Source Han Sans"}
            ${hanFallbacks "Source Han Serif"}
          </fontconfig>
        '')
      ];

      defaultFonts = {
        emoji = [ "Noto Color Emoji" ];
        monospace = [
          "CaskaydiaCove Nerd Font Mono"
          "Cascadia Code"
          "Caskaydia Cove"
          "Source Han Sans SC"
        ];
        sansSerif = [
          "Noto Sans"
          "Source Han Sans SC"
        ];
        serif = [
          "Noto Serif"
          "Source Han Serif SC"
        ];
      };
    };
  };
}
