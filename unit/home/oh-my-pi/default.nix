{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  models = {
    default = "openai-codex/gpt-6.2-sol";
    advisor = "openai-codex/gpt-6.2-sol";
    summarizer = "openai-codex/gpt-6-luna";
  };

  linuxLibraryPath = lib.optionalString pkgs.stdenv.hostPlatform.isLinux (
    lib.makeLibraryPath [
      pkgs.alsa-lib
      pkgs.libpulseaudio
      # Bun loads GLib and libsecret dynamically for the system keyring.
      pkgs.glib
      pkgs.libsecret
    ]
  );
  # Use MCP because the native Pi plugin requires a newer Pi API than OMP.
  computerUseLinux = pkgs.symlinkJoin {
    name = "${pkgs.computer-use-linux.name}-omp";
    paths = [ pkgs.computer-use-linux ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/computer-use-linux" \
        --set-default YDOTOOL_SOCKET /run/ydotoold/socket \
        --prefix PATH : ${
          lib.makeBinPath [
            pkgs.ydotool
            pkgs.glib
          ]
        }
    '';
    inherit (pkgs.computer-use-linux) meta;
  };
  cloudflareToken = osConfig.sops.secrets."cloudflare/token" or null;
  firefoxMcp = pkgs.writeShellApplication {
    name = "omp-firefox-mcp";
    runtimeInputs = [
      pkgs.nodejs
      pkgs.geckodriver
    ];
    text = ''
      export SE_MANAGER_PATH=${lib.getExe pkgs.selenium-manager}
      exec npx --yes @mozilla/firefox-mcp@0.11.0 "$@"
    '';
  };

  plugins = [
    # 0.46.0 still needs the missing resizeImage export for direct image fetching.
    {
      name = "pi-web-access";
      version = "0.17.1";
      patch = ./pi-web-access/omp-tui.patch;
    }
    {
      name = "@juicesharp/rpiv-ask-user-question";
      version = "2.9.0";
      patch = ./rpiv-ask-user-question/omp-tui.patch;
    }
    # 2.13.1 needs ModelRegistry.streamSimple, which OMP does not expose.
    {
      name = "pi-condense";
      version = "2.4.0";
      # Cancel before OMP's message_end deadline so pending batches can retry.
      patch = pkgs.concatText "pi-condense-omp.patch" [
        ./pi-condense/omp-tui.patch
        ./pi-condense/message-end-timeout.patch
      ];
    }
  ];
  ompAntigravity = pkgs.applyPatches {
    name = "omp-antigravity-patched";
    src = pkgs.fetchFromGitHub {
      owner = "carrion256";
      repo = "omp-antigravity";
      rev = "25ec0d0a153836bf8a2971ac3af0d91ef1775146";
      hash = "sha256-s/xtLf7m+A8qDsE4D5+M8pz1kVQVJYGYoSWcYVHFhSU=";
    };
    patches = [ ./omp-antigravity/auto-mode.patch ];
  };
  configFile = (pkgs.formats.yaml { }).generate "omp-config.yml" {
    advisor.enabled = true;
    modelRoles = {
      inherit (models) default advisor;
    };
    setupVersion = 1;
    symbolPreset = "nerd";
    task.isolation.enabled = true;
    theme.light = "light";
    tools.approvalMode = "yolo";
  };
  lspFile = (pkgs.formats.json { }).generate "omp-lsp.json" {
    servers.tinymist = {
      command = lib.getExe pkgs.tinymist;
      args = [ "lsp" ];
      fileTypes = [ ".typ" ];
      languageId = "typst";
      rootMarkers = [
        "typst.toml"
        "*.typ"
      ];
    };
  };
  syncConfig = pkgs.writeShellApplication {
    name = "sync-omp-config";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.yq-go
    ];
    text = ''
      configPath="''${1:?usage: sync-omp-config CONFIG_PATH}"
      configDir="$(dirname "$configPath")"

      mkdir -p "$configDir"
      tempPath="$(mktemp "$configDir/.config.yml.XXXXXX")"
      trap 'rm -f -- "$tempPath"' EXIT

      if [[ -e "$configPath" || -L "$configPath" ]]; then
        yq eval-all --prettyPrint \
          ". as \$item ireduce ({}; . * \$item) |
            load(\"${configFile}\") as \$managed |
            .modelRoles.default = \$managed.modelRoles.default |
            .modelRoles.advisor = \$managed.modelRoles.advisor |
            .task.isolation.enabled = \$managed.task.isolation.enabled |
            .tools.approvalMode = \$managed.tools.approvalMode" \
          ${configFile} "$configPath" > "$tempPath"
      else
        cp ${configFile} "$tempPath"
      fi

      chmod 0644 "$tempPath"
      mv -f "$tempPath" "$configPath"
      trap - EXIT
    '';
  };
  settingsFile = (pkgs.formats.json { }).generate "omp-settings.json" {
    contextPrune = {
      # Also silences small-batch skips and deduplication notices.
      quietOversizedSkips = true;
      summarizerModel = models.summarizer;
      # The automatic flush deadline above cancels first and retries silently.
      summarizerIdleTimeoutMs = 45000;
    };
  };
  syncSettings = pkgs.writeShellApplication {
    name = "sync-omp-settings";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      settingsPath="''${1:?usage: sync-omp-settings SETTINGS_PATH}"
      settingsDir="$(dirname "$settingsPath")"

      mkdir -p "$settingsDir"
      tempPath="$(mktemp "$settingsDir/.settings.json.XXXXXX")"
      trap 'rm -f -- "$tempPath"' EXIT

      if [[ -e "$settingsPath" || -L "$settingsPath" ]]; then
        jq --slurp '.[0] * .[1]' "$settingsPath" ${settingsFile} > "$tempPath"
      else
        cp ${settingsFile} "$tempPath"
      fi

      chmod 0644 "$tempPath"
      mv -f "$tempPath" "$settingsPath"
      trap - EXIT
    '';
  };
  omp = pkgs.writeShellApplication {
    name = "omp";
    runtimeInputs = [ pkgs.bun ];
    text = ''
      ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        export LD_LIBRARY_PATH=${lib.escapeShellArg linuxLibraryPath}"''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      ''}
      exec ${lib.getExe pkgs.oh-my-pi} "$@"
    '';
  };
  syncPlugins = pkgs.writeShellApplication {
    name = "sync-omp-plugins";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.jq
    ];
    text = ''
      pluginsDir="$HOME/.omp/plugins"
      manifest="$pluginsDir/package.json"
      mkdir -p "$pluginsDir"
      if [[ ! -e "$manifest" ]]; then
        printf '%s\n' '{"name":"omp-plugins","private":true}' > "$manifest"
      fi

      tempPath=""
      trap 'rm -f -- "$tempPath"' EXIT

      if jq -e '.dependencies["@czottmann/pi-automode"] != null' "$manifest" >/dev/null ||
        [[ -d "$pluginsDir/node_modules/@czottmann/pi-automode" ]]; then
        ${omp}/bin/omp plugin uninstall @czottmann/pi-automode
      fi

      installPlugin() {
        local name="$1" version="$2" patch="$3" spec="$1@$2"
        local installed="$pluginsDir/node_modules/$name"
        if jq -e --arg name "$name" --arg version "$version" --arg spec "$spec" --arg patch "$patch" \
            '.dependencies[$name] == $version and .patchedDependencies[$spec] == $patch' "$manifest" >/dev/null &&
          jq -e --arg version "$version" '.version == $version' "$installed/package.json" >/dev/null 2>&1 &&
          git -C "$installed" apply --reverse --check "$patch" 2>/dev/null; then
          return
        fi

        # Bun must apply the patch before OMP validates the extension.
        tempPath="$(mktemp "$pluginsDir/.package.json.XXXXXX")"
        jq --arg name "$name" --arg spec "$spec" --arg patch "$patch" '
          .patchedDependencies |= (
            (. // {}) | with_entries(select(.key | startswith($name + "@") | not)) | .[$spec] = $patch
          )
        ' "$manifest" > "$tempPath"
        mv -f "$tempPath" "$manifest"
        ${omp}/bin/omp plugin install "$spec" --force
      }

      ${lib.concatMapStringsSep "\n" (
        plugin:
        "installPlugin ${
          lib.escapeShellArgs [
            plugin.name
            plugin.version
            "${plugin.patch}"
          ]
        }"
      ) plugins}
    '';
  };
in
{
  home = {
    packages = [ omp ] ++ lib.optional pkgs.stdenv.hostPlatform.isLinux computerUseLinux;

    file = {
      ".omp/agent/extensions/antigravity-subagent.ts".source =
        "${ompAntigravity}/antigravity-subagent.ts";

      # OMP writes runtime settings to this file. Keep it outside Home Manager's
      # read-only store links. Preserve runtime edits except the Nix-owned settings above.
      ".omp/agent/config.yml".enable = false;
      ".omp/agent/lsp.json".source = lspFile;
      ".omp/agent/mcp.json" = {
        text = builtins.toJSON {
          mcpServers = {
            cloudflare-api = {
              type = "http";
              url = "https://mcp.cloudflare.com/mcp";
            }
            // lib.optionalAttrs (cloudflareToken != null && cloudflareToken.owner == config.home.username) {
              headers.Authorization = "!${pkgs.gnused}/bin/sed 's/^/Bearer /' ${lib.escapeShellArg cloudflareToken.path}";
            };
            wiki = {
              type = "http";
              url = "https://wiki.miao.dev/mcp";
            };
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            computer-use-linux = {
              command = lib.getExe computerUseLinux;
              args = [ "mcp" ];
              env = {
                COMPUTER_USE_LINUX_AGENT_NAME = "OMP";
                COMPUTER_USE_LINUX_ENABLE_SHELL = "0";
                COMPUTER_USE_LINUX_PERSIST_REMOTE_DESKTOP = "0";
              };
            };
            firefox = {
              command = lib.getExe firefoxMcp;
              args = [
                "--firefox-path"
                (lib.getExe pkgs.firefox)
                "--headless"
                "--viewport"
                "1280x720"
              ];
              timeout = 60000;
            };
          };
        };
      };

      # Merge managed pruner settings into OMP's writable settings file.
      ".omp/agent/settings.json".enable = false;
      ".omp/agent/APPEND_SYSTEM.md".text =
        config.agent.context
        + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''

          Run resource-intensive batch tasks with `bg-run` when available.

          For screenshots in a niri session, read and use the niri-screenshot skill. Do not use computer-use tools to capture screenshots, including screenshot_after.
        '';
    };

    activation = {
      syncOmpConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        $DRY_RUN_CMD ${syncConfig}/bin/sync-omp-config "$HOME/.omp/agent/config.yml"
      '';

      syncOmpSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        $DRY_RUN_CMD ${syncSettings}/bin/sync-omp-settings "$HOME/.omp/agent/settings.json"
      '';

      installOmpPlugins = lib.hm.dag.entryAfter [ "syncOmpConfig" ] ''
        $DRY_RUN_CMD ${lib.getExe syncPlugins}
      '';
    };
  };

  dconf.settings = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    "org/gnome/desktop/interface".toolkit-accessibility = true;
  };
}
