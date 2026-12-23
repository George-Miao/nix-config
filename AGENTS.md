# Repository Guidelines

## Security & Secret Handling

Never read files under `secrets/`. Legacy secrets are protected with `git-crypt`; do not commit decrypted credentials, private keys, generated secret exports, build results, or machine-local state.

Use `sops-nix` for runtime secrets. Edit encrypted files in `sops/` with `sops`. Use `config.sops.secrets."section/key".path` or a SOPS template. In Home Manager, use `osConfig.sops`. Never decrypt credentials during Nix evaluation or put plaintext in the Nix store.

### SOPS host keys

Before you activate Akan, Atlas or Fuji, add its public key. Use the same procedure for a new host or a replacement age key. A successful build does not verify decryption.

1. On the target, use age 1.3 or later. As root, run `install -d -m 700 /var/lib/sops-nix`. If the key does not exist, run `age-keygen -pq -o /var/lib/sops-nix/key.txt`. Keep the private key on that host with mode `0600`.
2. Run `age-keygen -y /var/lib/sops-nix/key.txt` as root. Verify the public key through a trusted channel.
3. Check the target's `sops.secrets` declarations and `sops.defaultSopsFile`. In `.sops.yaml`, add the `age1pq1...` key under `keys` and add its alias to only the required `age` lists. Keep the YubiKey and recovery recipients. Do not add GPG or SSH recipients.
4. From the repository root, use the administrator's YubiKey and `sops updatekeys <file>` for each affected file. Review the changes before confirmation. If you remove a recipient, also run `sops rotate -i <file>` and replace any exposed credentials.
5. Verify each affected file on the target as root with `SOPS_AGE_KEY_FILE=/var/lib/sops-nix/key.txt sops decrypt <file> >/dev/null`. Commit `.sops.yaml` and the encrypted files together.

## Project Structure & Module Organization

`flake.nix` is the `flake-parts` entry point. Set `machine.<Host>.profile` there to select the system profile. `unit/default.nix` discovers `<name>.nix` and `<name>/default.nix` under `unit/home/`, `unit/sys/` and `profile/`. Keep unit-specific patches and scripts beside `default.nix`. Set `unit.<name>.enabled` in the owning Home Manager or system configuration, and `profile.<name>.enabled` for Home Manager profiles. Use `lib.mkDefault` for defaults a host can override.

Put platform-wide defaults in `system/{shared,darwin,nixos-desktop,nixos-server}/` and host-specific hardware, networking, or services in `machine/<Host>/`. Put shared Nix helpers in `util/` and use `util.<name>` in modules. Put executable maintenance tools in `scripts/` and public static files in `static/`.

## Documentation

Do not add change records or task summaries to `README.md`.

## Build, Test, and Development Commands

- `nix develop`: enter the development shell.
- `nix fmt`: format Nix files with `nixfmt-tree`.
- `nix flake check`: evaluate outputs and run deploy-rs checks.
- `nix build .#nixosConfigurations.<Host>.config.system.build.toplevel`: build one NixOS host without activating it.
- `nix build .#proxmox-lxc`: generate the Proxmox LXC image.
- `rb` or `nix run .#activate`: activate the local system and decrypt its SOPS files.
- `deploy .#<Host>`: deploy a configured remote node.

Keep this repository at `$HOME/.nix-config`; activation depends on that location.

## Coding Style & Testing

Use two-space indentation and `nixfmt-tree` output. Prefer small declarative modules. Name reusable files in lowercase kebab-case, such as `unit/sys/netbird-client.nix`; retain capitalized host directories such as `machine/Everest/`. Never edit `flake.lock` manually.

There is no dedicated unit-test framework. At minimum, run `nix fmt`, `nix flake check`, and `git diff --check`. Build the affected host output for system changes. Test scripts with `bash -n` and use test credentials for secret handling. Do not activate or deploy merely to validate syntax.

## Commits & Pull Requests

Use a concise, imperative commit subject. For changes to a machine, skill, unit, or system, put the broad scope first and the specific scope second. Use `machine`, `skill`, `unit`, or `system` as the broad scope. For example, write `feat(unit,nautilus): configure file sorting`.

Keep commits focused. Pull requests should identify affected hosts or modules, summarize behavior, list validation commands, and highlight deployment, hardware, or secret-handling implications.
