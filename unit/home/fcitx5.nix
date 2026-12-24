{ pkgs, ... }:
let
  slang = "https://raw.githubusercontent.com/zhangzixin1221/rime-dict/c1bd0c8865e795689547d3315908be5acf0d5c32/cn_dicts";
  meme = pkgs.fetchurl {
    url = "${slang}/meme.dict.yaml";
    hash = "sha256-fgSrsW2FGItj8Mv6/ThnJQAYn1QVA1g0h8ZyjTP18Hg=";
  };
  hot = pkgs.fetchurl {
    url = "${slang}/cell_hot.dict.yaml";
    hash = "sha256-9gvEQAS7lMtOlcMZ2gJzF4fmhFk3MbAmI+jLGmZ31YA=";
  };
  daily = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/2ouf3i/rime-hotwords-dict/cab32a72cf6b5249a8cb6dddf951612a86ce7361/inputs/2026-12-20-ranked/everyday-phrases.txt";
    hash = "sha256-Sg8FafZ0E6OAS4aXToDjVFFDItqhzKD1tedL3H4rJYs=";
  };

  # Keep only new headwords, at the same weight as Ice's extension table.
  # Ninan puts pinyin in column 3 instead of column 2.
  iceDictionary = pkgs.runCommand "rime_ice.dict.yaml" { } ''
    cd ${pkgs.rime-ice}/share/rime-data
    mapfile -t tables < <(sed -nE 's|^  - (cn_dicts/[^ ]+).*|\1.dict.yaml|p' rime_ice.dict.yaml)
    cat rime_ice.dict.yaml > "$out"
    awk -F '\t' '
      /^#/ { next }
      code && NF >= 2 { extra[$1] = $code }
      !code { delete extra[$1] }
      END {
        for (word in extra) print word "\t" extra[word] "\t100"
      }
    ' code=2 ${pkgs.rime-moegirl}/share/rime-data/moegirl.dict.yaml ${hot} ${meme} \
      code=3 ${daily} \
      code=0 rime_ice.dict.yaml "''${tables[@]}" | LC_ALL=C sort >> "$out"
  '';

  nicoPixiv = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/ncaq/dic-nico-intersection-pixiv/4f70c459a3ae9792ba66c857d892d6e353dd3598/public/dic-nico-intersection-pixiv-google.txt";
    hash = "sha256-8IFLbi3lMC2MRIMQZrhRGho0E1bTjTHkUIyeMfcRIx8=";
  };

  # UT merges every mozcdic-ut-*.txt.bz2 in its inputs. Use the same initial
  # cost as Japanese Wikipedia and let UT deduplicate and rank both lists.
  mozc = pkgs.mozc-ut.override {
    mozcdic-ut-jawiki = pkgs.mozcdic-ut-jawiki.overrideAttrs {
      postInstall = ''
        awk -F '\t' 'NF == 4 { print $1 "\t0000\t0000\t8000\t" $2 }' ${nicoPixiv} \
          | bzip2 > "$out/mozcdic-ut-nico-pixiv.txt.bz2"
      '';
    };
  };
in
{
  xdg.dataFile."fcitx5/rime/rime_ice.dict.yaml".source = iceDictionary;
  xdg.dataFile."fcitx5/rime/default.custom.yaml".text = ''
    patch:
      __include: rime_ice_suggestion:/
      schema_list:
        - schema: double_pinyin
      menu/page_size: 7
      ascii_composer/switch_key/Shift_L: noop
      ascii_composer/switch_key/Shift_R: noop
      key_binder/bindings:
        - { when: has_menu, accept: Tab, send: Down }
        - { when: has_menu, accept: Shift+Tab, send: Up }
        - { when: has_menu, accept: Up, send: Page_Up }
        - { when: has_menu, accept: Down, send: Page_Down }
        - { when: has_menu, accept: minus, send: Page_Up }
        - { when: has_menu, accept: equal, send: Page_Down }
  '';

  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      waylandFrontend = true;
      addons = with pkgs; [
        (fcitx5-rime.override { rimeDataPkgs = [ rime-ice ]; })
        libsForQt5.fcitx5-qt
        fcitx5-gtk
        (fcitx5-mozc.override { inherit mozc; })
      ];
      settings = {
        globalOptions = {
          "Hotkey" = {
            "TriggerKeys" = "";
            "ModifierOnlyKeyTimeout" = 250;
          };
          "Hotkey/EnumerateForwardKeys" = {
            "0" = "Super+space";
          };
          "Hotkey/EnumerateBackwardKeys" = {
            "0" = "Shift+Super+space";
          };
          "Hotkey/PrevPage" = {
            "0" = "Up";
          };
          "Hotkey/NextPage" = {
            "0" = "Down";
          };
          "Hotkey/NextCandidate" = {
            "0" = "Tab";
          };
          "Hotkey/PrevCandidate" = {
            "0" = "Shift+Tab";
          };
          "Hotkey/TogglePreedit" = {
            "0" = "Control+Alt+P";
          };
          "Behavior" = {
            "ActiveByDefault" = false;
            "resetStateWhenFocusIn" = "All";
            "ShareInputState" = "Program";
            "PreeditEnabledByDefault" = true;
            "ShowInputMethodInformation" = true;
            "showInputMethodInformationWhenFocusIn" = false;
            "CompactInputMethodInformation" = true;
            "ShowFirstInputMethodInformation" = true;
            "DefaultPageSize" = 5;
            "OverrideXkbOption" = false;
            "PreloadInputMethod" = true;
            "AllowInputMethodForPassword" = false;
            "AutoSavePeriod" = 30;
          };
        };
        inputMethod = {
          "GroupOrder"."0" = "Default";
          "Groups/0" = {
            Name = "Default";
            "Default Layout" = "us";
            DefaultIM = "rime";
          };
          "Groups/0/Items/0" = {
            Name = "keyboard-us";
            Layout = "";
          };
          "Groups/0/Items/1" = {
            Name = "rime";
            Layout = "";
          };
          "Groups/0/Items/2" = {
            Name = "mozc";
            Layout = "";
          };
        };
        addons = {
          keyboard = {
            globalSection = {
              PageSize = 5;
              EnableEmoji = true;
              EnableQuickPhraseEmoji = true;
              "Choose Modifier" = "Alt";
              EnableHintByDefault = false;
              UseNewComposeBehavior = true;
              EnableLongPress = true;
            };
            sections = {
              PrevCandidate = {
                "0" = "Shift+Tab";
              };
              NextCandidate = {
                "0" = "Tab";
              };
              "Hint Trigger" = {
                "0" = "Control+Alt+H";
              };
              "One Time Hint Trigger" = {
                "0" = "Control+Alt+J";
              };
              LongPressBlocklist = {
                "0" = "konsole";
                "1" = "org.kde.konsole";
              };
            };
          };
          mozc = {
            globalSection = {
              ExpandMode = "On Focus";
              ExpandKey = "Control+Alt+H";
            };
          };
        };
      };
    };
  };
}
