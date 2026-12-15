{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
in
lib.mkIf (cfg.enable && cfg.bluetooth.enable) {
  hardware.bluetooth = {
    enable = lib.mkDefault true;
    settings.General.AutoEnable = true;
  };

  # The controller lacks a burned-in address and UEFI leaves local-bd-address
  # unset. Configure hci0 via the management API before bluetoothd probes it.
  systemd.services.vayu-bt-bdaddr = {
    description = "Set Bluetooth public address on wcn3998";
    wantedBy = [ "multi-user.target" ];
    before = [ "bluetooth.service" ];
    path = [
      pkgs.bluez
      pkgs.coreutils
      pkgs.gawk
      pkgs.gnused
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      addr=${lib.escapeShellArg (if cfg.bluetooth.address == null then "" else cfg.bluetooth.address)}
      if [ -z "$addr" ]; then
        identity=$(cat /etc/machine-id)
        suffix=$(printf '%s' "$identity" | sha256sum | cut -c1-10 | sed 's/../:&/g')
        addr="02$suffix"
      fi
      addr=$(printf '%s' "$addr" | tr '[:lower:]' '[:upper:]')
      # hci0 registers ~12s into boot (serdev probe + firmware download).
      for _ in $(seq 60); do
        [ -d /sys/class/bluetooth/hci0 ] && break
        sleep 1
      done
      # btmgmt exits nonzero and prints nothing over non-tty even on
      # success, so verify by re-reading the address instead.
      for _ in $(seq 10); do
        btmgmt --index 0 public-addr "$addr" || true
        cur=$(hciconfig hci0 | awk '/BD Address/ { print $3 }')
        [ "$cur" = "$addr" ] && exit 0
        sleep 1
      done
      echo "hci0 BD address not applied" >&2
      exit 1
    '';
  };
}
