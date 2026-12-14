# Nix Config

Personal NixOS and macOS configurations built with `flake-parts`.

Keep this repository at `$HOME/.nix-config`. The activation command uses this path.

## Machines

| System               | Machines             | Flake output                          |
| -------------------- | -------------------- | ------------------------------------- |
| NixOS desktop        | Akan, Atlas, Everest | `nixosConfigurations`                 |
| NixOS server         | HEL, LUX, YUL        | `nixosConfigurations`, `deploy.nodes` |
| macOS                | Fuji                 | `darwinConfigurations`                |
| Proxmox LXC template | ProxmoxLXC           | `packages.x86_64-linux.proxmox-lxc`   |

## Secrets

`sops-nix` decrypts the files in `sops/` during activation. Each machine uses its own hybrid age key. You do not need the administrator's YubiKey for `rb`, deployment or startup.

### Edit a secret

Connect the administrator's YubiKey. The development shell includes SOPS and the YubiKey plugin. On a new workstation, run `age-plugin-yubikey --identity --slot SLOT` with the existing PIV slot number. Save the identity reference in the SOPS age key file. On Linux, the default path is `~/.config/sops/age/keys.txt`. Do not generate a new identity for an existing slot.

```bash
sops edit sops/cloudflare.json
```

Keep the encrypted recovery key offline. Store its password separately. For recovery, set `SOPS_AGE_KEY_CMD` to `age -d /absolute/path/to/sops-recovery.age` for the SOPS command.

In NixOS and nix-darwin modules, use `config.sops.secrets."section/key".path` for a runtime file. In Home Manager, use `osConfig.sops.secrets."section/key".path`. Use `sops.templates` when a program needs a configuration file with several values. Do not decrypt secrets during Nix evaluation.

## Usage

### Check and build

Run these commands from the repository root. A build does not activate the system.

```bash
nix fmt
nix flake check
git diff --check
nix build --no-link .#nixosConfigurations.Everest.config.system.build.toplevel
```

### Activate the local system

After [key setup](AGENTS.md#sops-host-keys), run `rb` from any directory or `nix run .#activate` from the repository root. The activation wrapper stages all changes in the repository. Check `git status` first.

### Deploy a server

Use `deploy-rs` with a target from `deploy.nodes`. For example:

```bash
deploy .#HEL
```

### Build a Proxmox LXC template

```bash
nix build .#proxmox-lxc
```

## Architecture

- `flake.nix` defines the flake inputs, system builders, packages and deployment targets. It passes shared arguments to system modules and Home Manager.
- `unit/home/` contains Home Manager modules. `unit/sys/` contains system modules. `unit/default.nix` imports them and defines the `bare`, `core`, `local`, `server` and `gui` presets.
- `system/shared/` contains common settings. `system/darwin/`, `system/nixos-desktop/` and `system/nixos-server/` select presets and platform defaults.
- `machine/<Host>/` contains hardware, network and service settings for one machine.
- `util/` contains shared Nix functions. The flake imports each `.nix` file as `util.<name>`.
- `static/` contains public files, including GPG and SSH public keys.
