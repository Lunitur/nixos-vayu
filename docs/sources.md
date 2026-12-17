# Sources and attribution

| Component | Source and attribution |
| --- | --- |
| Kernel | The [Lunitur/linux-vayu](https://gitlab.nura.eco/Lunitur/linux-vayu) `vayu` branch carries the hardware changes as commits on Linux 7.0. The migration starts at `44e77cda0d575dd63f1781d9d566a521f2b6f922`, based on the postmarketOS SM8150 kernel work. The current revision and unpacked archive hash are in `kernel/source.nix`. |
| SM8150 video decoder | Selected IRIS1 patches by snowf14k3 from [GengWei1997/linux at `c033da1fc4fef3665a61aa4d05ee81ce7e8062d8`](https://github.com/GengWei1997/linux/tree/c033da1fc4fef3665a61aa4d05ee81ce7e8062d8), backported to Linux 7.0. The [decoder commit](https://gitlab.nura.eco/Lunitur/linux-vayu/-/commit/c855a316fe8deb0b165ba35482b8a22d4ef0ab25) lists the original commits. The device-tree commit adapts the V2 decoder resources to Vayu. |
| Kernel builder | Nixpkgs `linuxManualConfig` from the revision pinned in `flake.lock`. |
| CAMSS platform patches | SM8150 CAMSS, CCI and binding commits by Andrew Gigena, with CSIPHY 1.2 and config fixes by Elmo Todurov. The kernel commits retain their authors and sign-offs. |
| Camera device tree | The shared CAMSS and OV8856 wiring comes from Elmo Todurov's patch `9544f809a0260d7591b772587fefe314645ea0a9`, based on Xiaomi's downstream camera DTS. The IMX582, autofocus and S5K3T2 fragments come from the original Vayu bringup and are recorded in the [kernel device-tree commit](https://gitlab.nura.eco/Lunitur/linux-vayu/-/commit/76a736c505625313835db1374817ec3f94a1c5f0). |
| S5K3T2 driver | Local single-mode driver based on the original IMX582/IMX412 bringup. The GPL-2.0 register tables come from the MediaTek imgsensor driver in Xiaomi's begonia kernel, as recorded in the kernel commit. |
| OV8856 driver | Adapted from Elmo Todurov's `b3b4068d28ab5a2e5916d8cf7face8bf2099ced4` with local format-state, control cleanup, and digital gain changes. |
| IMX582 driver | Luca Weiss's work from [danascape/linux-billie](https://github.com/danascape/linux-billie), as recorded in the original bringup. |
| PM8150B haptics | Local adaptation of Caleb Connolly's GPL-2.0-only ff-memless SPMI driver, carried in [ROCKNIX at `bcf3b5bc574990b96543484575b06f912153a715`](https://github.com/ROCKNIX/distribution/blob/bcf3b5bc574990b96543484575b06f912153a715/projects/ROCKNIX/devices/SM8250/patches/linux/0009-qcom-spmi-haptics.patch). PM8150B register initialization and Vayu actuator parameters come from Qualcomm's GPL-2.0-only `qti-haptics.c` and Xiaomi DTS in [LuffyTaro008/android_kernel_xiaomi_vayu at `2d65bdf9f63eddb960f51a6fca088805ee653596`](https://github.com/LuffyTaro008/android_kernel_xiaomi_vayu/tree/2d65bdf9f63eddb960f51a6fca088805ee653596). Copyright and original author attribution are retained. |
| Other kernel patches | Other kernel changes come from the original Vayu bringup, Samuel Dionne-Riel's [fbcon logo commit](https://github.com/samueldr/linux/commit/fa2b50d61364fbe3d6e2c655804605221ed43dce), and the Nixpkgs randstruct seed patch. Kernel changes retain the licensing of the modified Linux files. A copy of GPL-2.0 is in `licenses/`. |
| Device firmware | [alinasrullayev/firmware-xiaomi-vayu](https://gitlab.com/alinasrullayev/firmware-xiaomi-vayu), revision `9240ae83a70189c7513666a245a72de2c7aaf698`. Fetched separately; blobs are not vendored in this repository. |
| Venus firmware | Read directly from the device's stock `modem` partition through a read-only mount. The tested device reports `VIDEO.IR.1.2-00065-PROD-4`; its MDT SHA-256 is recorded in [video decoding](video.md). No stock-partition blobs are redistributed. |
| ALSA UCM | Adapted from postmarketOS `pmaports` device-xiaomi-vayu, with the bringup's voice-call and mixer changes. |
| Dual SIM | Local patches to ModemManager 1.24.2 in `data/modem/` add primary SIM selection and fix a netlink use-after-free. The provisioning helper uses the NAS active subscription mask from the [Qualcomm QMI service definitions](https://github.com/bcyj/android_tools_leeco_msm8996/tree/master/qmi/services). |
| q6voiced | [postmarketOS/q6voiced](https://gitlab.postmarketos.org/postmarketOS/q6voiced), revision `c44a403b4fd2fa9e4550b2d997539e68dbe607f3`, plus the patches in `data/q6voiced/`. |
| callaudiod | The Nixpkgs version plus local startup and call-control patches. `active-port.patch` carries the upstream null-port guards from commit `fe87a9267f1e074d19055d7a236e6b6f759af11d`. |
| Camera packages | Nixpkgs [`f13cc226`](https://github.com/NixOS/nixpkgs/tree/f13cc2263db2091fb4650f8029eb334455cbde33) supplies libcamera 0.8.0, PipeWire with the 0.8 compatibility patch, and GNOME Snapshot 51.0. Local patches expose maximum software ISP sizes, limit large buffer pools and select the largest built-in camera mode for photos in Snapshot. |
| Snapshot shutter | Local `data/snapshot-shutter.patch` draws the countdown ring with Cairo to avoid a crash when GTK tries to render a separate OpenGL texture on Vayu. |
| libcamera autofocus | Vasiliy Doylov's work from Pavel Machek's `millicam_af_6` branch at [tui/libcamera](https://gitlab.com/tui/libcamera), commits `4ba0503..4312a90`, ported to libcamera 0.8’s softisp IPA. Local changes separate lens events from sensor controls, measure normalized central contrast and track focus only on the IMX582. |
| libcamera helpers | Local sensor helpers for IMX582, OV8856, and S5K3T2. |
| libcamera white balance | Local `data/libcamera/awb.patch` for the software ISP. The IMX582 and OV8856 ratios come from the Sunny modules’ `refPtV1` tables in [Vayu stock camera tuning](https://github.com/TheMuppets/proprietary_vendor_xiaomi_vayu/tree/56e496052adddd8a6eec1fad261586cd2f8679bd/proprietary/vendor/lib64/camera). The YAML files record the table offsets. Entries 7, 6, 3 and 1 (zero-based) use nominal A, TL84, D50 and D65 temperatures. |
| Camera tuning | Files in `data/libcamera-tuning/` carry `CC0-1.0` SPDX headers and record their stock Qualcomm chromatix matrix sources. |
| gmobile panel data | Vayu display geometry carried from the original bringup. |
| Vayu feedbackd theme | Local actuator tuning in `data/feedbackd/xiaomi,vayu.json`, inheriting feedbackd's default theme. |

## Installation images

The [checksums](../images/SHA256SUMS) cover the files as stored in Git.

- `twrp-3.7.1_vap.img.gz` contains the [modified Vayu recovery from n00b69/woa-vayu](https://github.com/n00b69/woa-vayu/releases/tag/Recovery).
  The decompressed image matches the upstream download byte for byte.
- `uefi-huaxing.img` and `uefi-tianma.img` are panel-specific Renegade UEFI
  boot images. The [Vayu EDK2 fork](https://github.com/Lunitur/edk2-msm/tree/vayu)
  has targets for both panels. The exact build revisions are unverified.

Preserve upstream notices and check redistribution terms before publishing
images containing third-party firmware.
