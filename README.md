# NixOS on the Poco X3 Pro

NixOS hardware support for the Xiaomi Poco X3 Pro (`vayu`), with optional
profiles for Renegade UEFI and the Phosh mobile desktop.

![Poco X3 Pro running NixOS with Phosh](docs/vayu.png) 

## Hardware support

| Feature | Status |
| --- | --- |
| Boot and storage | Renegade UEFI, systemd-boot and UFS work |
| Display and touch | Huaxing works. Tianma is untested |
| Graphics and video | Adreno 640, H.264 and 8-bit HEVC work. |
| Connectivity | Wi-Fi, Bluetooth, GNSS and mobile data work |
| Calls and SMS | Works fine. |
| Cameras | Main, ultrawide and front supported. Macro and depth unsupported |
| Power and haptics | Charging, battery reporting and vibration work |
| USB | Tethering and serial console are opt-in |
| Compass, acceloremeter, proximity sensor and other | Works |
| Fingerprint sensor | Doesn't work | 

Other minor quirks:
- Front camera is laggy due to high resolution preview. There is no simple workaround for this, fixable in the future if linux camera stack develops. 
- You can hear camera lens click once per boot.
- Building system image can take quite some time on non-ARM hosts.

Except those quirks phone is actually quite usable, no random crashes or reboots and in general performance is quite good. Main problem is really lack of linux apps. Waydroids performance is also quite bad in my case, not really viable with 6GB RAM. Native runners might fix this in near future like ATL.

Lastly, once installed NixOS can be updated online, mounting devices internal storage via recovery mode and running nixos-install is not required. Here is an example of update [script](https://github.com/Lunitur/nixos-config/blob/main/scripts/update-vayu.sh) I use. My personal vayu configuration can be found [here](https://github.com/Lunitur/nixos-config/tree/main/modules/hosts/vayu).

[Installation guide](docs/installation.md) · [Modules and options](docs/modules.md)
