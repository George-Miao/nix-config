{
  config,
  lib,
  pkgs,
  ...
}:
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  configDir =
    if isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/Tern"
    else
      "${config.xdg.configHome}/tern";

  # Tern layers user shortcuts over the defaults instead of replacing them by action.
  defaultSplits =
    if isDarwin then
      [
        "cmd+d"
        "cmd+shift+d"
      ]
    else
      [
        "ctrl+shift+enter"
        "ctrl+shift+d"
        "ctrl+shift+o"
      ];
  defaultFocus = if isDarwin then "cmd+alt" else "ctrl+alt+shift";
  focusKeys = lib.mergeAttrsList (
    map
      (direction: {
        "${defaultFocus}+${direction}" = "unbind";
        "ctrl+alt+${direction}" = "focus_pane:${direction}";
      })
      [
        "left"
        "right"
        "up"
        "down"
      ]
  );

  monoFont = "CaskaydiaCove Nerd Font Mono";
  settings = {
    font_family = monoFont;
    code_font = monoFont;
    font_size = 14;
    ui_font_size = 14;
    theme = "Light";
    theme_light = "everforest-light";
    scroll_speed = 250;
    focus_edge = "Tab";
    focus_enters_files = false;
    link_target = "Browser";
    github_links = false;
    keybinds =
      lib.genAttrs defaultSplits (_: "unbind")
      // focusKeys
      // lib.listToAttrs (
        map (n: lib.nameValuePair "alt+${toString (lib.mod n 10)}" "goto_tab:${toString n}") (
          lib.range 1 10
        )
      )
      // {
        "ctrl+shift+right" = "split_right";
        "ctrl+shift+down" = "split_down";
        "ctrl+shift+backspace" = "close_pane";
        "ctrl+shift+[" = "previous_tab";
        "ctrl+shift+]" = "next_tab";
        "ctrl+shift+t" = "new_tab";
        "alt+minus" = "shrink_pane";
        "alt+=" = "grow_pane";
        "alt+shift+=" = "grow_pane";
        "alt+plus" = "grow_pane";
        "ctrl+shift+r" = "rename_tab";
        "ctrl+s>up" = "scroll_line_up";
        "ctrl+s>down" = "scroll_line_down";
        "ctrl+s>left" = "scroll_page_up";
        "ctrl+s>right" = "scroll_page_down";
        "ctrl+s>e" = "open_scrollback";
        "ctrl+alt+o>w" = "switch_session";
        "ctrl+alt+o>p" = "preferences";
        "ctrl+alt+o>l" = "plugin.zellij.layouts";
        "alt+[" = "plugin.zellij.previous";
        "alt+]" = "plugin.zellij.next";
        "alt+f" = "plugin.zellij.float";
      };
  };
in
{
  home.packages = [ pkgs.tern ];

  home.file."${configDir}/themes/everforest-light.css".source =
    ../../static/tern/themes/everforest-light.css;
  home.file."${configDir}/plugins/zellij".source = ../../static/tern/plugins/zellij;

  # Keep settings writable for Tern, but restore the full Nix configuration on activation.
  home.activation.ternSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      format = "json";
      empty = "{}";
      jqOperation = "$static";
      path = "${configDir}/settings.json";
      staticSettings = (pkgs.formats.json { }).generate "tern-settings.json" settings;
    }
  );

  # Skip the first-launch Stencil sign-in prompt.
  xdg.stateFile = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    "tern/welcomed".text = "";
  };
}
