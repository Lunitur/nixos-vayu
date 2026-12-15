{ pkgs, ... }:
{
  imports = [ ./stay-awake.nix ];
  boot.kernelParams = [
    "nokaslr"
    "consoleblank=0"
  ];
  boot.initrd.systemd.emergencyAccess = true;
  environment.systemPackages = with pkgs; [
    alsa-utils
    dtc
    evtest
    libqmi
    pciutils
    usbutils
    v4l-utils
  ];
}
