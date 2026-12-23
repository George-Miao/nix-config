{ modulesPath, ... }:
{
  imports = [
    "${modulesPath}/installer/scan/not-detected.nix"
    ./hardware.nix
  ];

  networking = {
    hostName = "HEL";
    useDHCP = true;
  };

  boot.tmp.cleanOnBoot = true;
  zramSwap.enable = true;

  nixpkgs.hostPlatform = "x86_64-linux";

  time.timeZone = "Europe/Helsinki";

  system.stateVersion = "23.11";
}
