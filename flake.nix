{
  description = "My Nix configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nix-kdl.url = "github:Lhcfl/nix-kdl";

    noctalia.url = "github:noctalia-dev/noctalia";
    noctalia-greeter.url = "github:noctalia-dev/noctalia-greeter";
    luciole.url = "github:noctalia-dev/luciole";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flakes = {
      url = "github:George-Miao/flakes";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ts3-noweb = {
      url = "github:Jokler/ts3client-noweb-nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.utils.follows = "flake-utils";
    };

    forrit.url = "github:George-Miao/forrit";
    tamesu.url = "github:George-Miao/tamesu";

    nixos-generators = {
      url = "github:nix-community/nixos-generators";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixlib.follows = "community-lib";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "community-lib";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-skills = {
      url = "github:sudosubin/nix-skills";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    waydroid-nvidia = {
      url = "github:yigexuanmu/waydroid-nvidia-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    crane.url = "github:ipetkov/crane";
    community-lib.url = "github:nix-community/nixpkgs.lib";
    flake-utils.url = "github:numtide/flake-utils";
    flake-compat.url = "github:edolstra/flake-compat";
    vscode-server.url = "github:nix-community/nixos-vscode-server";
  };

  outputs =
    inputs@{
      self,
      flakes,
      nixpkgs,
      deploy-rs,
      nix-darwin,
      nix-skills,
      flake-parts,
      home-manager,
      nixos-generators,
      vscode-server,
      nix-index-database,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      { config, lib, ... }:
      with builtins;
      let
        consts = {
          gpg = readFile "${self}/static/gpg.pub";
          ssh = readFile "${self}/static/ssh.pub";
          popCachix = lib.trim (readFile "${self}/static/pop.cachix.pub");
        };
        discover = import ./unit;
        machines = config.machine;
        desktops = lib.filterAttrs (_: machine: machine.profile == "nixos-desktop") machines;
        util =
          nixpkgs.lib.mapAttrs'
            (
              file: _:
              nixpkgs.lib.nameValuePair (nixpkgs.lib.removeSuffix ".nix" file) (import (./util + "/${file}"))
            )
            (
              nixpkgs.lib.filterAttrs (file: type: type == "regular" && nixpkgs.lib.hasSuffix ".nix" file) (
                readDir ./util
              )
            );
        specialArgs = { inherit util inputs consts; };
        modules = name: [
          (./machine + "/${name}")
          ./system/shared
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              extraSpecialArgs = specialArgs;
              backupFileExtension = "bkup";
              sharedModules = [
                (discover { dir = ./unit/home; })
                (discover {
                  dir = ./profile;
                  namespace = "profile";
                })
                nix-index-database.homeModules.nix-index
                inputs.zen-browser.homeModules.twilight
              ];
            };

            nixpkgs.overlays = [
              # Bind flake recipes to the package set before this overlay.
              (
                final: prev:
                flakes.overlays.default final (prev // { callPackage = prev.lib.callPackageWith prev; })
              )
              nix-skills.overlays.default
            ];
          }
        ];
        mkDarwinSystem =
          name: machine:
          nix-darwin.lib.darwinSystem {
            inherit specialArgs;
            modules = modules name ++ [
              (discover {
                dir = ./unit/sys;
                only = [ "dropbox" ];
              })
              home-manager.darwinModules.home-manager
              inputs.sops-nix.darwinModules.sops
              (./system + "/${machine.profile}")
            ];
          };
        mkLinuxSystem =
          name: machine:
          nixpkgs.lib.nixosSystem {
            system = "x86_64-linux";
            inherit specialArgs;
            modules = modules name ++ [
              (discover { dir = ./unit/sys; })
              home-manager.nixosModules.home-manager
              inputs.sops-nix.nixosModules.sops
              vscode-server.nixosModules.default
              inputs.noctalia-greeter.nixosModules.default
              ./system/shared/nixos.nix
              (./system + "/${machine.profile}")
            ];
          };
        mkLinuxDeploy =
          node: hostname:
          let
            pkgs = import nixpkgs {
              system = "x86_64-linux";
              overlays = [
                deploy-rs.overlays.default
                (self: super: {
                  deploy-rs = {
                    inherit (pkgs) deploy-rs;
                    lib = deploy-rs.lib;
                  };
                })
              ];
            };
          in
          {
            inherit hostname;
            profiles.system = {
              user = "root";
              sshUser = "root";
              sshOpts = [
                "-p"
                "2222"
              ];
              path = pkgs.deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations."${node}";
            };
          };
      in
      {
        options.machine = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                profile = lib.mkOption {
                  type = lib.types.enum [
                    "nixos-desktop"
                    "nixos-server"
                    "darwin"
                  ];
                };
                deploy = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                };
              };
            }
          );
        };

        config = {
          machine = {
            Akan.profile = "nixos-desktop";
            Atlas.profile = "nixos-desktop";
            Everest.profile = "nixos-desktop";
            Fuji.profile = "darwin";
            HEL = {
              profile = "nixos-server";
              deploy = "hel.vec.sh";
            };
            LUX = {
              profile = "nixos-server";
              deploy = "lux.vec.sh";
            };
            YUL = {
              profile = "nixos-server";
              deploy = "yul.vec.sh";
            };
          };
          systems = [
            "x86_64-linux"
            "aarch64-darwin"
          ];

          perSystem =
            {
              pkgs,
              system,
              ...
            }:
            {
              formatter = pkgs.nixfmt-tree;
              devShells.default = pkgs.mkShell {
                packages = with pkgs; [
                  git-lfs
                  (util.age-plugin-yubikey pkgs)
                  age
                  sops
                ];
              };
              packages = rec {
                default = activate;

                activate = util.mk-apply {
                  inherit pkgs;
                  name = "activate";
                  rebuildCommand =
                    if pkgs.stdenv.hostPlatform.isLinux then
                      "nixos-rebuild switch"
                    else if pkgs.stdenv.hostPlatform.isDarwin then
                      "darwin-rebuild switch"
                    else
                      throw "Unsupported system: ${system}";
                };

                proxmox-lxc = nixos-generators.nixosGenerate {
                  inherit system;
                  format = "proxmox-lxc";
                  specialArgs = specialArgs // {
                    inherit pkgs;
                  };
                  modules = [
                    { nix.registry.nixpkgs.flake = nixpkgs; }
                    # The image has no Home Manager, SOPS or desktop module providers.
                    (discover {
                      dir = ./unit/sys;
                      only = [ "sshd" ];
                    })
                    ./machine/ProxmoxLXC
                  ];
                };
              }
              // lib.optionalAttrs (system == "x86_64-linux") {
                desktop-cache = pkgs.linkFarm "desktop-cache" (
                  lib.mapAttrs (name: _: self.nixosConfigurations.${name}.config.system.build.desktop-cache) desktops
                );
              };
            };

          flake = {
            checks = builtins.mapAttrs (system: deployLib: deployLib.deployChecks self.deploy) deploy-rs.lib;

            nixosConfigurations = lib.mapAttrs mkLinuxSystem (
              lib.filterAttrs (_: machine: machine.profile != "darwin") machines
            );
            darwinConfigurations = lib.mapAttrs mkDarwinSystem (
              lib.filterAttrs (_: machine: machine.profile == "darwin") machines
            );
            deploy.nodes = lib.mapAttrs (name: machine: mkLinuxDeploy name machine.deploy) (
              lib.filterAttrs (_: machine: machine.deploy != null) machines
            );
          };
        };
      }
    );
}
