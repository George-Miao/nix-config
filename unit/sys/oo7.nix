{
  config,
  lib,
  pkgs,
  ...
}:
{
  services.oo7.enable = true;
  services.gnome = {
    gnome-keyring.enable = false;
    gcr-ssh-agent.enable = false;
  };

  services.dbus.packages = [ pkgs.gcr_3 ];
  programs.seahorse.enable = true;

  xdg.portal.config = lib.mkIf config.programs.niri.enable {
    niri."org.freedesktop.impl.portal.Secret" = lib.mkForce "oo7-portal";
  };

  environment.systemPackages = [ config.system.build.provisionOo7Keyring ];
  system.build.provisionOo7Keyring = pkgs.writeShellApplication {
    name = "provision-oo7-keyring";
    runtimeEnv.OO7_DAEMON = "${pkgs.oo7-server}/libexec/oo7-daemon";
    runtimeInputs = with pkgs; [
      coreutils
      dbus
      glib.bin
      oo7
      systemd
    ];
    text = ''
      usage() {
        cat <<'EOF'
      Usage: provision-oo7-keyring [--migrate-gnome | --password-stdin]

      Seal the separate oo7 Login keyring password to this user, host, and TPM.
      With an existing oo7 keyring, verify its password before replacing the seal.
      With no keyring, provision a password for the first oo7 startup.

        --migrate-gnome   Migrate a copy of the GNOME Login keyring and rekey it.
        --password-stdin  Read the oo7 password from a private recovery stream.

      Passwords and TPM credentials are not part of the Nix configuration.
      Restart oo7-daemon.service after successful provisioning to load the seal.
      EOF
      }

      fail() { printf '%s\n' "$*" >&2; exit 1; }

      case "$#:''${1-}" in
        0: | 1:--migrate-gnome | 1:--password-stdin) ;;
        1:--help | 1:-h) usage; exit ;;
        *) usage >&2; exit 2 ;;
      esac

      [[ $EUID != 0 && -n "''${XDG_RUNTIME_DIR:-}" ]] || fail 'Run as the desktop user in a login session.'
      umask 077
      ulimit -c 0

      name=oo7.keyring-encryption-password
      keyrings=''${XDG_DATA_HOME:-$HOME/.local/share}/keyrings
      legacy=$keyrings/login.keyring
      login=$keyrings/v1/login.keyring
      stamp=$legacy.migrated
      cred_dir=''${XDG_CONFIG_HOME:-$HOME/.config}/credstore.encrypted
      credential=$cred_dir/$name
      mode=''${1-}

      if [[ $mode == --migrate-gnome ]]; then
        [[ -f $legacy && ! -e $login && ! -e $stamp && ! -e $credential ]] ||
          fail 'Migration requires a GNOME Login keyring and no existing oo7 keyring or credential.'
      elif [[ ! -e $login && -e $legacy ]]; then
        fail 'A GNOME Login keyring exists. Run with --migrate-gnome first.'
      fi

      mkdir -p -- "$keyrings" "$cred_dir"
      work=$(mktemp -d "$keyrings/.oo7-provision.XXXXXX")
      sealed=
      trap 'rm -rf -- "$work"; if [[ -n $sealed ]]; then rm -f -- "$sealed"; fi' EXIT
      sealed=$(mktemp "$cred_dir/.oo7-provision.XXXXXX")
      mkdir -p -- "$work/keyrings/v1"
      copy=$work/keyrings/v1/login.keyring

      if [[ $mode == --password-stdin ]]; then
        mapfile -t lines
        (( ''${#lines[@]} == 1 )) || fail 'Provide exactly one password on standard input.'
        password=''${lines[0]}
        unset lines
      else
        [[ -t 0 ]] || fail 'Use a terminal or --password-stdin.'
        password=$(systemd-ask-password -n 'Separate oo7 Login keyring password (not the Linux login password):')
      fi
      [[ -n $password ]] || fail 'The oo7 password cannot be empty.'

      if [[ $mode == --migrate-gnome ]]; then
        old=$(systemd-ask-password -n 'Current GNOME Login keyring password:')
        [[ -n $old && $old != "$password" ]] || fail 'Choose a password different from the GNOME Login password.'
        install -m 0600 -- "$legacy" "$work/keyrings/login.keyring"
        printf %s "$old" | oo7-cli migrate --secret - "$work/keyrings/login.keyring"
        printf '%s\n' 'Re-enter the new oo7 password at the next prompt.'
        printf %s "$old" | oo7-cli change-secret --keyring "$copy" --secret -
        unset old
        rm -- "$work/keyrings/login.keyring"
        : > "$work/migrated"
      elif [[ -e $login ]]; then
        install -m 0600 -- "$login" "$copy"
      fi

      printf %s "$password" | systemd-creds --user --with-key=host+tpm2 --name="$name" encrypt - - > "$sealed"
      unset password

      # Validate a copy on a private bus: oo7-cli search can succeed with no matches
      # even if the password cannot decrypt the keyring.
      verify=$(cat <<'BASH'
      exec 3<&0
      "$1" --login <&3 3<&- >/dev/null &
      daemon=$!
      trap 'kill "$daemon" 2>/dev/null || :; wait "$daemon" 2>/dev/null || :' EXIT
      exec 3<&-
      gdbus wait --session --timeout 5 org.freedesktop.secrets
      bus=(busctl --address="$DBUS_SESSION_BUS_ADDRESS")
      service=org.freedesktop.secrets
      alias=$("''${bus[@]}" call "$service" /org/freedesktop/secrets org.freedesktop.Secret.Service ReadAlias s default)
      [[ $alias == 'o "/org/freedesktop/secrets/collection/'* ]]
      path=''${alias#*\"}
      [[ $("''${bus[@]}" get-property "$service" "''${path%\"}" org.freedesktop.Secret.Collection Locked) == "b false" ]]
      BASH
      )
      if ! systemd-creds --user --name="$name" decrypt "$sealed" - |
        XDG_DATA_HOME="$work" OO7_PAM_SOCKET="$work/pam.sock" dbus-run-session -- bash -euc "$verify" bash "$OO7_DAEMON"; then
        fail 'The TPM-backed password did not unlock the copy. The live keyring and credential were not changed.'
      fi

      if [[ $mode == --migrate-gnome ]]; then
        mkdir -p -- "$keyrings/v1"
        ln -T -- "$copy" "$login"
        ln -T -- "$work/migrated" "$stamp"
        printf '%s\n' 'Migrated the Login keyring. The original GNOME file is intact.'
      fi
      mv -T -- "$sealed" "$credential"
      printf '%s\n' 'Provisioned the TPM-backed oo7 credential. To load it: systemctl --user restart oo7-daemon.service'
    '';
  };
}
