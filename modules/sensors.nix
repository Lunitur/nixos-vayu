{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.vayu;
  modemFirmware = "/run/vayu-modem-firmware";
  dspFirmware = "/run/vayu-sensor-dsp";
  persist = "/run/vayu-sensor-persist";
  firmware = pkgs.runCommand "vayu-slpi-firmware" { passthru.compressFirmware = false; } ''
    directory=$out/lib/firmware/qcom/sm8150/xiaomi/vayu
    mkdir -p "$directory"
    for file in slpi_vy.mdt slpi_vy.b{00..20}; do
      ln -s ${modemFirmware}/image/$file "$directory/$file"
    done
  '';
  hexagonrpc = pkgs.stdenv.mkDerivation {
    pname = "hexagonrpc";
    version = "0.5.0";
    src = pkgs.fetchFromGitHub {
      owner = "linux-msm";
      repo = "hexagonrpc";
      rev = "v0.5.0";
      hash = "sha256-njhDLpkEuA2PSPe9rpYvlDN4JLgkYCfgZ5oX/NFx2Ho=";
    };
    nativeBuildInputs = [
      pkgs.meson
      pkgs.ninja
    ];
  };
in
lib.mkIf (cfg.enable && cfg.sensors.enable) {
  hardware.deviceTree.overlays = [
    {
      name = "vayu-sensors";
      filter = "sm8150-xiaomi-vayu-";
      dtsFile = ../data/vayu-sensors.dts;
    }
  ];
  hardware.firmware = [ firmware ];
  systemd.mounts = [
    {
      what = "/dev/disk/by-partlabel/dsp";
      where = dspFirmware;
      type = "ext4";
      options = "ro,noload,nosuid,nodev,noexec";
    }
    {
      what = "/dev/disk/by-partlabel/persist";
      where = persist;
      type = "ext4";
      options = "ro,noload,nosuid,nodev,noexec";
    }
  ]
  ++ lib.optional (!cfg.video.enable) {
    what = "/dev/disk/by-partlabel/modem";
    where = modemFirmware;
    type = "vfat";
    options = "ro,nosuid,nodev,noexec";
  };

  environment.systemPackages = [
    pkgs.libssc
    pkgs.iio-sensor-proxy
  ];
  services.dbus.packages = [ pkgs.iio-sensor-proxy ];
  services.udev.packages = [ pkgs.iio-sensor-proxy ];
  services.udev.extraRules = ''
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp", ENV{IIO_SENSOR_PROXY_TYPE}+="ssc-accel ssc-proximity", ENV{ACCEL_MOUNT_MATRIX}="-1, 0, 0; 0, -1, 0; 0, 0, 1"
  '';
  systemd.packages = [ pkgs.iio-sensor-proxy ];

  systemd.services.vayu-sensors = {
    description = "Serve the Vayu sensor DSP firmware and calibration";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-udev-trigger.service" ];
    before = [ "iio-sensor-proxy.service" ];
    unitConfig = {
      ConditionPathExists = "/sys/bus/platform/devices/2400000.remoteproc";
      RequiresMountsFor = [
        modemFirmware
        dspFirmware
        persist
      ];
    };
    serviceConfig = {
      Type = "exec";
      RuntimeDirectory = "vayu-sensors";
      TimeoutStartSec = 45;
    };
    script = ''
      ${pkgs.kmod}/bin/modprobe qcom_q6v5_pas
      ${pkgs.systemd}/bin/udevadm settle --timeout=15
      for state in /sys/bus/platform/devices/2400000.remoteproc/remoteproc/remoteproc*/state; do
        if [ "$(cat "$state")" != running ]; then
          echo start > "$state"
        fi
      done
      ${pkgs.systemd}/bin/udevadm wait --timeout=15 /dev/fastrpc-sdsp
      mkdir -p "$RUNTIME_DIRECTORY/dsp" "$RUNTIME_DIRECTORY/sensors"
      ln -s ${dspFirmware}/sdsp "$RUNTIME_DIRECTORY/dsp/sdsp"
      ln -s ${persist}/sensors/registry/registry "$RUNTIME_DIRECTORY/sensors/registry"
      ln -s /sys/devices/soc0 "$RUNTIME_DIRECTORY/socinfo"
      exec ${hexagonrpc}/bin/hexagonrpcd -s -f /dev/fastrpc-sdsp -R "$RUNTIME_DIRECTORY"
    '';
    postStart = ''
      until ${pkgs.qrtr}/bin/qrtr-lookup 400 | grep -E '^[[:space:]]*400[[:space:]]' >/dev/null; do
        sleep 1
      done
    '';
  };
  systemd.services.iio-sensor-proxy = {
    wantedBy = [ "multi-user.target" ];
    after = [ "vayu-sensors.service" ];
    before = [ "phosh.service" ];
    postStart = ''
      for _ in {1..15}; do
        if [ "$(busctl --timeout=1s get-property net.hadess.SensorProxy /net/hadess/SensorProxy net.hadess.SensorProxy HasAccelerometer)" = 'b true' ]; then
          break
        fi
        sleep 1
      done
    '';
  };
}
