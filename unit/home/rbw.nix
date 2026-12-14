{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  pinentry = if isDarwin then pkgs.pinentry_mac else pkgs.pinentry-gnome3;
  configDir =
    if isDarwin then
      "${config.home.homeDirectory}/Library/Application Support"
    else
      config.xdg.configHome;
  configure = pkgs.writeShellApplication {
    name = "configure-rbw";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      umask 077
      dir=${lib.escapeShellArg "${configDir}/rbw"}
      mkdir -p "$dir"
      tmp="$(mktemp "$dir/.config.json.XXXXXX")"
      trap 'rm -f -- "$tmp"' EXIT

      if ! jq -e --arg pinentry ${lib.escapeShellArg (lib.getExe pinentry)} '
        select(.email | type == "string")
        | {lock_timeout: 3600, pinentry: $pinentry} + .
        | with_entries(select(.value != null))
      ' ${lib.escapeShellArg osConfig.sops.secrets.bitwarden.path} > "$tmp" 2>/dev/null; then
        echo "Could not generate rbw settings from the Bitwarden secret." >&2
        exit 1
      fi
      mv -fT -- "$tmp" "$dir/config.json"
    '';
  };
in
{
  programs.rbw.enable = true;

  # Wait for Home Manager to unlink its old store-backed config.
  home.activation.rbwSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${lib.getExe configure}
  '';
}
