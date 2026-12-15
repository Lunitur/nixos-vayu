{ lib, ... }:
{
  boot.loader = {
    systemd-boot.enable = lib.mkDefault true;
    systemd-boot.configurationLimit = lib.mkDefault 4;
    efi.canTouchEfiVariables = lib.mkDefault false;
  };
  boot.kernelParams = [
    "efi=novamap"
    "earlycon=efifb"
  ];
}
