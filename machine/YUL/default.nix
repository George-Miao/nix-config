{
  modulesPath,
  inputs,
  pkgs,
  unit,
  ...
}:
{
  imports = with unit.sys; [
    inputs.disko.nixosModules.disko

    "${modulesPath}/installer/scan/not-detected.nix"

    caprover
    # (tailscale {isServer = true;})
    (scrutiny {
      devices = [
        "/dev/nvme0"
        "/dev/nvme1"
      ];
    })
    (zurg_rclone "/data/zurg")

    ./disk.nix
  ];

  home-manager.users.pop.imports = [ ];

  networking =
    let
      mail_ports = [
        25
        110
        143
        46
        465
        587
        993
        995
        4190
      ];
    in
    {
      hostName = "YUL";
      useDHCP = true;
      firewall = {
        allowedTCPPorts = mail_ports;
        allowedUDPPorts = mail_ports;
      };
    };

  boot.tmp.cleanOnBoot = true;
  boot.swraid.mdadmConf =
    let
      alert = pkgs.writeShellScript "mdadm-alert" ''
        exec ${pkgs.util-linux}/bin/logger -t mdadm -p daemon.warning -- "$@"
      '';
    in
    "PROGRAM ${alert}";
  zramSwap.enable = true;

  boot.loader = {
    efi = {
      efiSysMountPoint = "/boot";
    };
    grub = {
      enable = true;
      efiInstallAsRemovable = true;
      efiSupport = true;
      device = "nodev";
    };
  };

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "ahci"
    "nvme"
    "usb_storage"
    "usbhid"
    "sr_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-intel" ];
  boot.extraModulePackages = [ ];

  nixpkgs.hostPlatform = "x86_64-linux";

  time.timeZone = "America/New_York";

  system.stateVersion = "24.11";
}
