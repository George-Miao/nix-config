{
  config,
  lib,
  pkgs,
  ...
}:
let
  models = {
    default = "openai-codex/gpt-6.1-sol";
    advisor = "openai-codex/gpt-6.1-sol";
    summarizer = "openai-codex/gpt-6-luna";
    classifier = "openai-codex/gpt-6-luna";
  };

  # Pin the official binaries until the package inputs provide this release.
  ompVersion = "18.22.1";
  ompPlatform =
    {
      aarch64-darwin = {
        name = "darwin-arm64";
        hash = "sha256-a/eEoa4dOBURYBk3KvJ765GS4ZYuk5vjVkP2cS0lfFs=";
      };
      x86_64-darwin = {
        name = "darwin-x64";
        hash = "sha256-svBCaKA2cYv/R1qV+8r7Ng87SLr9zECzNRqq6zbvYqI=";
      };
      aarch64-linux = {
        name = "linux-arm64";
        hash = "sha256-xl3VlLoz79UydPo7dmvTH2fAcHF/rBL55gTStbVGm/k=";
      };
      x86_64-linux = {
        name = "linux-x64";
        hash = "sha256-ui04C8VKbxdaMUtJ0vRegtReRpJ0Nilpr7rfLWVCP9Y=";
      };
    }
    .${pkgs.stdenv.hostPlatform.system};
  ompPackage = pkgs.oh-my-pi.overrideAttrs {
    version = ompVersion;
    # Stripping removes the embedded Bun application.
    dontStrip = true;
    src = pkgs.fetchurl {
      url = "https://github.com/can1357/oh-my-pi/releases/download/v${ompVersion}/omp-${ompPlatform.name}";
      inherit (ompPlatform) hash;
    };
  };

  linuxAudioLibraryPath = lib.optionalString pkgs.stdenv.hostPlatform.isLinux (
    lib.makeLibraryPath [
      pkgs.alsa-lib
      pkgs.libpulseaudio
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
    }
    { name = "@juicesharp/rpiv-ask-user-question"; }
    # 2.13.1 needs ModelRegistry.streamSimple, which OMP does not expose.
    {
      name = "pi-condense";
      version = "2.4.0";
    }
    { name = "@czottmann/pi-automode"; }
  ];
  # OMP stops message_end handlers after 30 seconds. Cancel automatic
  # summarization first so pi-condense restores the pending batches for retry.
  piCondensePatch = ../../patch/pi-condense/message-end-timeout.patch;
  configFile = (pkgs.formats.yaml { }).generate "omp-config.yml" {
    advisor.enabled = true;
    modelRoles = {
      inherit (models) default advisor;
    };
    setupVersion = 1;
    symbolPreset = "nerd";
    theme.light = "light";
    # pi-automode owns approval decisions. Keeping OMP's native prompt enabled
    # would ask again after the classifier already approved an action.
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
          ". as \$item ireduce ({}; . * \$item) | .modelRoles.default = load(\"${configFile}\").modelRoles.default | .modelRoles.advisor = load(\"${configFile}\").modelRoles.advisor" \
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
  automodeConfig = (pkgs.formats.json { }).generate "omp-automode.json" {
    autoMode = {
      enabled = true;
      classifierModel = models.classifier;
      classifierReasoningLevel = "low";
      allowInsideWorkingDirectory = true;
      deniedPaths = [
        "~/.aws/*"
        "~/.codex/auth.json"
        "~/.config/gh/hosts.yml"
        "~/.gnupg/*"
        "~/.nix-config/secrets/*"
        "~/.omp/agent/agent.db*"
        "~/.ssh/*"
      ];
      environment = [ "$defaults" ];
      allow = [ "$defaults" ];
      protectedPaths = [ "$defaults" ];
      soft_deny = [ "$defaults" ];
      hard_deny = [ "$defaults" ];
    };
  };
  omp = pkgs.writeShellApplication {
    name = "omp";
    runtimeInputs = [ pkgs.bun ];
    text = ''
      ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        export LD_LIBRARY_PATH=${lib.escapeShellArg linuxAudioLibraryPath}"''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      ''}
      case "''${1-}" in
        plugin | completions | --help | -h | --version | -V)
          exec ${ompPackage}/bin/omp "$@"
          ;;
      esac

      automodePath="$HOME/.omp/plugins/node_modules/@czottmann/pi-automode/extensions/auto-mode.ts"
      if [[ ! -f "$automodePath" ]]; then
        echo "omp: refusing to start without pi-automode; run rb to install it" >&2
        exit 1
      fi

      if ! ${ompPackage}/bin/omp plugin doctor --json >/dev/null; then
        echo "omp: refusing to start because an OMP plugin failed validation" >&2
        echo "omp: run 'omp plugin doctor' for details" >&2
        exit 1
      fi

      exec ${ompPackage}/bin/omp "$@"
    '';
  };
in
{
  home.packages = [ omp ] ++ lib.optional pkgs.stdenv.hostPlatform.isLinux computerUseLinux;
  dconf.settings = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    "org/gnome/desktop/interface".toolkit-accessibility = true;
  };

  # OMP writes runtime settings to this file. Keep it outside Home Manager's
  # read-only store links. Keep runtime edits except the Nix-owned default/advisor roles.
  home.file.".omp/agent/config.yml".enable = false;
  home.file.".omp/agent/lsp.json".source = lspFile;
  home.file.".omp/agent/mcp.json" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    text = builtins.toJSON {
      mcpServers = {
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

  home.activation.syncOmpConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${syncConfig}/bin/sync-omp-config "$HOME/.omp/agent/config.yml"
  '';

  # pi-condense shares OMP's writable settings file. Enforce only the selected
  # summarizer while preserving every other runtime-managed setting.
  home.file.".omp/agent/settings.json".enable = false;
  home.file.".omp/agent/APPEND_SYSTEM.md".text =
    config.agent.context
    + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''

      For screenshots in a niri session, read and use the niri-screenshot skill. Do not use computer-use tools to capture screenshots, including screenshot_after.
    '';

  home.activation.syncOmpSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${syncSettings}/bin/sync-omp-settings "$HOME/.omp/agent/settings.json"
  '';

  # pi-automode deliberately reads Pi-owned configuration even under OMP.
  # Per-project, uncommitted overrides belong in .pi/automode.local.json.
  home.file.".pi/agent/extensions/pi-automode/config.json".source = automodeConfig;

  home.activation.installOmpPlugins = lib.hm.dag.entryAfter [ "syncOmpConfig" ] ''
    ${lib.concatMapStringsSep "\n" (
      plugin:
      let
        package = plugin.name + lib.optionalString (plugin ? version) "@${plugin.version}";
        needsInstall =
          if plugin ? version then
            ''[ ! -e "$pluginManifest" ] || [ "$(${lib.getExe pkgs.jq} -r '.version // empty' "$pluginManifest" 2>/dev/null || true)" != ${lib.escapeShellArg plugin.version} ]''
          else
            ''[ ! -e "$pluginManifest" ]'';
      in
      ''
        pluginManifest="$HOME/.omp/plugins/node_modules/${plugin.name}/package.json"
        if ${needsInstall}; then
          $DRY_RUN_CMD ${omp}/bin/omp plugin install ${lib.escapeShellArg package}
        fi
      ''
    ) plugins}

    piCondenseDir="$HOME/.omp/plugins/node_modules/pi-condense"
    piCondenseIndex="$piCondenseDir/index.ts"
    if [[ -f "$piCondenseIndex" ]] && ! ${lib.getExe pkgs.gnugrep} -q "timeoutController.abort(), 25_000" "$piCondenseIndex"; then
      $DRY_RUN_CMD ${lib.getExe pkgs.git} \
        -C "$piCondenseDir" \
        apply ${piCondensePatch}
    fi
  '';
}
