# Modules and options

The [example flake](../examples/phone/flake.nix) combines hardware support,
Renegade UEFI and Phosh. For an existing flake, add the checkout as an input
and choose which modules to import.

```nix
{
  inputs = {
    vayu.url = "path:/absolute/path/to/nixos-hardware-vayu";
    nixpkgs.follows = "vayu/nixpkgs";
  };

  outputs = { nixpkgs, vayu, ... }: {
    nixosConfigurations.phone = nixpkgs.lib.nixosSystem {
      modules = [
        vayu.nixosModules.vayu
        vayu.nixosModules.renegade
        ./configuration.nix
      ];
    };
  };
}
```

In `configuration.nix`, declare your filesystems and users, enable Vayu and
select the [panel identified in recovery](installation.md#2-flash-modified-twrp).
This example enables USB tethering on a Huaxing phone.

```nix
hardware.vayu = {
  enable = true;
  panel = "huaxing";
  usbGadget.enable = true;
};
```

## Modules

Import these as `vayu.nixosModules.<name>`. Each profile is optional.

| Name | What it configures |
| --- | --- |
| `vayu` (alias `default`) | AArch64 hardware, pinned kernel, firmware, device tree and package overlay when enabled |
| `renegade` | systemd-boot with the ARM64 EFI fallback path, four generations and no EFI variable writes by default |
| `phosh` | Phosh, Calls, Chatty, Snapshot, NetworkManager, GeoClue, on-screen keyboard and display cutout |
| `stay-awake` | Disables sleep and hibernation to keep the network reachable. Logind ignores the power key |
| `development` | Imports `stay-awake`, adds diagnostic tools, disables kernel address randomization and allows initrd emergency access |

The Renegade profile configures the bootloader. Follow the
[installation guide](installation.md) to flash UEFI itself.

## Hardware options

Prefix each option with `hardware.vayu.`. The table shows subsystem defaults
when Vayu is enabled. GNSS requires the modem. Calls require both modem and audio.

| Option | Default | Effect |
| --- | --- | --- |
| `enable` | `false` | Enable Vayu hardware support |
| `panel` | Required | Select `"huaxing"` or `"tianma"` to match the display and UEFI image |
| `kernel.package` | `pkgs.vayuKernel` | Choose the kernel, modules and device trees |
| `kernel.ccache.enable` | `false` | Cache kernel compilation on the build host |
| `audio.enable` | `true` | Configure PipeWire and the Vayu ALSA UCM profile |
| `modem.enable` | `true` | Use one primary USIM at a time in either slot |
| `modem.remoteproc` | `null` | Find the modem by name or specify a remote processor instance |
| `gnss.enable` | `modem.enable` | Allow standalone GPS, including without a SIM |
| `telephony.enable` | `modem.enable && audio.enable` | Route voice calls with callaudiod and q6voiced |
| `bluetooth.enable` | `true` | Enable Bluetooth and initialize the controller address |
| `bluetooth.address` | `null` | Derive the address from the machine ID or specify one such as `"02:12:34:56:78:9A"` |
| `camera.enable` | `true` | Configure libcamera, PipeWire, WirePlumber and larger frame buffers |
| `video.enable` | `true` | Load Venus decoder firmware from the stock `modem` partition mounted read-only |
| `usbGadget.enable` | `false` | Enable USB network tethering and a serial login console |

USB tethering enables NetworkManager and IPv4 forwarding. The firewall
trusts `usb0`. The serial console uses normal account authentication.

Set `programs.feedbackd.enable = true;` to use the phone's vibration theme.

## SIMs and calls

Insert the cards before boot. ModemManager exposes one modem with two
SIM slots. Only the primary SIM receives calls and SMS or provides mobile
data. With two USIMs, choose **Primary SIM Slot** in Phosh's mobile network
settings. Changing slots briefly disconnects the modem while it registers
on the selected network.

The phone remembers the selected slot across reboots. If that slot has no
USIM or no selection has been saved, the service keeps a valid primary
session or picks the first available USIM. Reboot after changing the tray.

Use `mmcli -L` to find the modem number and `mmcli -m N` to check the SIM
slots and registration. To switch from the command line, run
`mmcli -m N --set-primary-sim-slot=2` (or `1`). The modem number may change
after a switch. Check `journalctl -b -u vayu-uim-provision -u ModemManager`
for provisioning and switch results.

## Phosh

Add `vayu.nixosModules.phosh` to the module list and choose an existing
user and group. Phosh starts that user's session directly.

```nix
services.desktopManager.phosh = {
  user = "phone";
  group = "users";
};
```

The profile permits `olm-3.2.16` for Chatty and uses the experimental Vulkan
renderer for Phoc. To switch Phoc to GLES2, set
`systemd.services.phosh.environment.WLR_RENDERER = lib.mkForce "gles2";`
in a module that takes `lib`.

Snapshot uses the largest processed frame for photos, which can slow the
main camera preview. Other desktops can use a PipeWire camera app.
See [camera checks](validation.md#camera-checks) for sensor details.

## Kernel builds

From this checkout, run `nix build .#kernel` to build the kernel or
`nix flake check` to run the project checks. On x86_64, select the
cross-compiled kernel in a module where the `vayu` input is in scope.

```nix
hardware.vayu.kernel.package = vayu.packages.x86_64-linux.kernel;
```

Userspace still needs an AArch64 builder or emulation for cache misses.
See [kernel development](kernel-development.md) for ccache setup and
`kernel-dev`, [hardware status](status.md) for device testing, and
[sources](sources.md) for patch and firmware attribution.
