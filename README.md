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
```

For a direct Everest build, check out the Rotatrix AppImage first. `rb` and `nix run .#activate` do this automatically on hosts with Rotatrix enabled.

```bash
nix develop -c git lfs install --local --skip-repo
nix develop -c git lfs pull --include=assets/Rotatrix-linux-x86_64.AppImage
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
- `machine.<Host>.profile` in `flake.nix` selects a system directory under `system/`. The flake loads `machine/<Host>/default.nix` and `system/shared/` alongside it. Set `machine.<Host>.deploy` to the deployment hostname for a deploy-rs target.
- `profile/` contains composable Home Manager profiles. For example, `profile.gui.enabled = true;` enables the GUI defaults. Set `unit.tern.enabled = false;` in the same Home Manager configuration to override just Tern.
- `unit/sys/` (NixOS and macOS) is separate from `unit/home/` (Home Manager). Use `unit.sshd.enabled = true;` in a NixOS module or `home-manager.users.pop.unit.tern.enabled = true;` for a user.
- A unit can be `<name>.nix` or `<name>/default.nix`. Both get `unit.<name>.enabled`, off by default. Keep patches, scripts and helper modules beside `default.nix` and reference them with relative paths. Only the entry point is discovered. Options and imports are unconditional, so use switches rather than imports to enable other units.
- `util/` contains shared Nix functions. The flake imports each `.nix` file as `util.<name>`.
- `static/` contains public files, including GPG and SSH public keys.
