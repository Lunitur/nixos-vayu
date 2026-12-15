{
  config,
  pkgs,
  lib,
  ...
}:
lib.mkIf config.hardware.vayu.enable {
  hardware.firmware = [ pkgs.vayuFirmware ];

  # The built-in Novatek driver needs firmware before the root mount.
  # The sandboxed initrd contents builder cannot populate /lib/firmware.
  boot.initrd.systemd.storePaths = [ pkgs.vayuFirmware ];
  boot.initrd.systemd.services.touchscreen-firmware = {
    description = "Copy Novatek touchscreen firmware into initrd";
    wantedBy = [ "initrd.target" ];
    before = [ "systemd-modules-load.service" ];
    unitConfig.DefaultDependencies = "no";
    script = ''
      mkdir -p /lib/firmware/novatek
      cp ${pkgs.vayuFirmware}/lib/firmware/novatek/* /lib/firmware/novatek/
      echo "touchscreen-firmware: copied novatek fw to /lib/firmware/novatek" > /dev/kmsg
    '';
    serviceConfig.Type = "oneshot";
  };
}
