{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
  # Match either Wi-Fi or modem egress and reuse the exact rule on reload.
  tetherRule = "POSTROUTING -s 10.42.0.0/24 ! -o usb0 -j MASQUERADE";
in
lib.mkIf (cfg.enable && cfg.usbGadget.enable) {
  networking.networkmanager.enable = lib.mkDefault true;
  # Let tethered hosts reach NetworkManager's DHCP and DNS server.
  networking.firewall.trustedInterfaces = [ "usb0" ];

  # NetworkManager shared mode doesn't reliably enable forwarding or NAT here.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;
  networking.firewall.extraCommands = ''
    iptables -t nat -C ${tetherRule} 2>/dev/null \
      || iptables -t nat -A ${tetherRule}
  '';
  networking.firewall.extraStopCommands = ''
    iptables -t nat -D ${tetherRule} 2>/dev/null || true
  '';

  systemd.services.vayu-usb-gadget = {
    description = "USB composite gadget (NCM tether + ACM console)";
    wantedBy = [ "multi-user.target" ];
    after = [ "sys-kernel-config.mount" ];
    before = [ "serial-getty@ttyGS0.service" ];
    path = [
      pkgs.kmod
      pkgs.util-linux
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      # configfs holds the gadget tree — mount it if the standard
      # sys-kernel-config.mount unit didn't (name/ordering can vary).
      if [ ! -d /sys/kernel/config/usb_gadget ]; then
        mountpoint -q /sys/kernel/config \
          || mount -t configfs none /sys/kernel/config
      fi
      g=/sys/kernel/config/usb_gadget/vayu
      # Idempotent: if already bound, do nothing (re-runs on switch).
      if [ -e "$g/UDC" ] && [ -n "$(cat "$g/UDC" 2>/dev/null)" ]; then
        echo "gadget already bound to $(cat "$g/UDC")"
        exit 0
      fi
      mkdir -p "$g"
      echo 0x18d1 > "$g/idVendor"   # keep the same VID/PID as the old
      echo 0xd00d > "$g/idProduct"  # g_serial gadget for host familiarity
      echo 0x0100 > "$g/bcdDevice"
      echo 0x0200 > "$g/bcdUSB"
      mkdir -p "$g/strings/0x409"
      echo "vayu-$(tr -d - < /proc/sys/kernel/random/boot_id | head -c12)" \
        > "$g/strings/0x409/serialnumber"
      echo "Xiaomi" > "$g/strings/0x409/manufacturer"
      echo "Poco X3 Pro (vayu)" > "$g/strings/0x409/product"

      mkdir -p "$g/configs/c.1/strings/0x409"
      echo "NCM + ACM" > "$g/configs/c.1/strings/0x409/configuration"
      echo 250 > "$g/configs/c.1/MaxPower"

      # CDC-NCM ethernet — host sees this as a wired NIC, device side = usb0.
      mkdir -p "$g/functions/ncm.usb0"
      # ACM serial — gives back /dev/ttyGS0 for the debug getty.
      mkdir -p "$g/functions/acm.GS0"

      ln -sf "$g/functions/ncm.usb0" "$g/configs/c.1/"
      ln -sf "$g/functions/acm.GS0" "$g/configs/c.1/"

      # Bind to the (only) DWC3 UDC to activate the gadget.
      for controller in /sys/class/udc/*; do
        if [ ! -e "$controller" ]; then
          echo "No USB device controller found" >&2
          exit 1
        fi
        udc=$(basename "$controller")
        echo "$udc" > "$g/UDC"
        echo "vayu-usb-gadget: bound to $udc (ncm usb0 + acm ttyGS0)"
        break
      done
    '';
  };

  # NetworkManager otherwise leaves the configfs interface unmanaged.
  environment.etc."NetworkManager/conf.d/10-usb0-managed.conf".text = ''
    [device-usb0]
    match-device=interface-name:usb0
    managed=1
  '';

  environment.etc."NetworkManager/system-connections/usb-tether.nmconnection" = {
    mode = "0600";
    text = ''
      [connection]
      id=usb-tether
      type=ethernet
      interface-name=usb0
      autoconnect=true

      [ipv4]
      method=shared

      [ipv6]
      method=ignore
    '';
  };

  systemd.services."serial-getty@ttyGS0" = {
    enable = true;
    after = [ "vayu-usb-gadget.service" ];
  };
}
