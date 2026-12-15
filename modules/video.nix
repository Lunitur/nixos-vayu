{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.vayu;
  firmwareMount = "/run/vayu-modem-firmware";
  firmware = pkgs.runCommand "vayu-venus-firmware" { passthru.compressFirmware = false; } ''
    directory=$out/lib/firmware/qcom/sm8150/xiaomi/vayu
    mkdir -p "$directory"
    for file in venus.mdt venus.b00 venus.b01 venus.b02 venus.b03 venus.b04; do
      ln -s ${firmwareMount}/image/$file "$directory/$file"
    done
  '';
in
lib.mkIf cfg.enable {
  # The device's signed firmware must be available before the driver probes.
  boot.blacklistedKernelModules = [ "venus_core" ];

  hardware.firmware = lib.mkIf cfg.video.enable [ firmware ];
  systemd.mounts = lib.mkIf cfg.video.enable [
    {
      what = "/dev/disk/by-partlabel/modem";
      where = firmwareMount;
      type = "vfat";
      options = "ro,nosuid,nodev,noexec";
    }
  ];
  systemd.services.vayu-video-decoder = lib.mkIf cfg.video.enable {
    description = "Initialize the Vayu hardware video decoder";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    unitConfig.RequiresMountsFor = firmwareMount;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.kmod}/bin/modprobe venus_core";
    };
  };
}
