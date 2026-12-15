# NixOS on the Poco X3 Pro

NixOS hardware support for the Xiaomi Poco X3 Pro (`vayu`), with optional
profiles for Renegade UEFI and the Phosh mobile desktop.

<!-- ![Poco X3 Pro running NixOS with Phosh](docs/vayu.jpg) -->

## Hardware support

| Feature | Status |
| --- | --- |
| Boot and storage | Renegade UEFI, systemd-boot and UFS work |
| Display and touch | Huaxing works. Tianma is untested |
| Graphics and video | Adreno 640, H.264 and 8-bit HEVC work. |
| Connectivity | Wi-Fi, Bluetooth, GNSS and cellular registration work |
| Audio and calls | Speakers and microphone work. Updated call controls need a live call test |
| Cameras | Main, ultrawide and front supported. Macro and depth unsupported |
| Power and haptics | Charging, battery reporting and vibration work |
| Suspend | Network access drops until wake-up |
| USB | Tethering and serial console are opt-in |
| Fingerprint reader and other sensors | Untested |

[Installation guide](docs/installation.md) · [Modules and options](docs/modules.md)
