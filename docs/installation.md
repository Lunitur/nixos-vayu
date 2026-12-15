# Install NixOS on the Poco X3 Pro (vayu)

**Back up first.** This erases Android data and replaces recovery and boot.
Start with an unlocked bootloader and stock partitions. Stop if a command
fails. The full procedure still needs a hardware test.

## 1. Prepare your Linux host

Install [Nix](https://nixos.org/download/) with `nix-command` and `flakes`,
[ADB and Fastboot](https://developer.android.com/tools/releases/platform-tools),
`gzip`, `dosfstools`, `e2fsprogs` and `util-linux`.

On x86_64, enable static QEMU AArch64 emulation via `binfmt_misc` with the
`F` flag. Add `extra-platforms = aarch64-linux` to `/etc/nix/nix.conf` and
restart `nix-daemon`. The installer runs ARM binaries locally.

Start in the repository root. Use the same Bash session throughout.

```sh
repo=$PWD
(cd images && sha256sum -c SHA256SUMS)
mkdir ~/vayu-install
cp -r examples/phone ~/vayu-install/
cd ~/vayu-install
gzip -dc "$repo/images/twrp-3.7.1_vap.img.gz" > recovery.img
```

## 2. Flash modified TWRP

Hold **Power + Volume Down** for Fastboot and connect USB.
Run `fastboot getvar product`. Continue only if it reports `vayu`.

```sh
fastboot flash recovery recovery.img
fastboot reboot recovery
```

In TWRP, cancel decryption and uncheck **Mount → Data**. Back up the boot
image and [identify the display](https://github.com/dd6ds/nura-xiaomi-vayu#readme).

```sh
adb pull /dev/block/by-name/boot stock-boot.img
adb shell cat /proc/cmdline | grep -o 'dsi_j20s[^ ]*'
```

| Display ID | Panel setting | Bundled Renegade image |
| --- | --- | --- |
| `dsi_j20s_42_02_0b_video_display` | `huaxing` | `uefi-huaxing.img` |
| `dsi_j20s_36_02_0a_video_display` | `tianma` (untested) | `uefi-tianma.img` |

Stop if neither ID matches.

## 3. Build NixOS before erasing Android

Generate a password hash for the `phone` account.

```sh
nix shell nixpkgs#mkpasswd -c mkpasswd -m yescrypt
```

Edit your copy of [`phone/flake.nix`](../examples/phone/flake.nix).

- Set `vayu.url` to `path:` followed by the output of `echo "$repo"`.
- Replace `REPLACE_WITH_PANEL` with `huaxing` or `tianma` from the table.
- Replace `REPLACE_WITH_HASH` with the full password hash.

```sh
nix build ./phone#nixosConfigurations.phone.config.system.build.toplevel
panel=$(nix eval --raw ./phone#nixosConfigurations.phone.config.hardware.vayu.panel)
```

## 4. Repartition in recovery

Save the partition table and find `userdata`.

```sh
adb shell sgdisk --backup=/tmp/vayu.gpt /dev/block/sda
adb pull /tmp/vayu.gpt
adb shell readlink -f /dev/block/by-name/userdata
adb shell parted /dev/block/sda unit MiB print
```

Confirm `userdata` is **last** on `/dev/block/sda` and matches the symlink.
Replace `N` with its number. Delete **only** `userdata`. Keep `modem` and
all other partitions intact.

```sh
adb shell parted /dev/block/sda rm N
adb shell sgdisk --resize-table=64 /dev/block/sda
adb shell -t parted /dev/block/sda
```

At `(parted)`, use the large free space at the end. Replace `START` with
the first whole MiB inside it and `SPLIT` with `START + 1024` (e.g. `11160`
and `12184`). Replace `E` with the number printed beside `esp`.

```text
unit MiB
print free
mkpart esp fat32 START SPLIT
mkpart nixos ext4 SPLIT 100%
print
set E esp on
print
quit
```

## 5. Format and install from Linux

Expose the phone's disk over USB. If prompted, repeat `adb shell msc`
after ADB reconnects.

```sh
adb shell msc
lsblk -o PATH,TRAN,SIZE,PARTLABEL,LABEL,MOUNTPOINTS
```

**Check the new USB disk.** Substitute the actual paths for `esp` (1 GiB
EFI system partition) and `nixos` (root). Both must be unmounted and
`/mnt` empty.

```sh
esp=/dev/sdX32
root=/dev/sdX33
sudo mkfs.fat -F 32 -s 1 -n ESP "$esp"
sudo mkfs.ext4 -L nixos "$root"
sudo mount "$root" /mnt
sudo mkdir /mnt/boot
sudo mount "$esp" /mnt/boot
findmnt -R /mnt
```

Confirm both mounts point to the phone, then install.

On NixOS, run the installed `nixos-install` command.

```sh
sudo nixos-install \
  --root /mnt --system "$(readlink -f result)" --no-root-passwd --no-channel-copy
```

On other Linux distributions, use `nix shell` to run the installer.

```sh
sudo "$(command -v nix)" --extra-experimental-features 'nix-command flakes' \
  shell --inputs-from ./phone nixpkgs#nix nixpkgs#nixos-install -c nixos-install \
  --root /mnt --system "$(readlink -f result)" --no-root-passwd
```

After either command succeeds, verify the bootloader and device tree on the mounted ESP.

```sh
ls /mnt/boot/EFI/BOOT/BOOTAA64.EFI
grep '^devicetree ' /mnt/boot/loader/entries/*.conf
```

## 6. Flash Renegade UEFI and boot

Check that `BOOTAA64.EFI` exists and `devicetree` names your panel.

```sh
sync
sudo umount /mnt/boot /mnt
```

In TWRP choose **Reboot → Bootloader**. Flash the image selected by your
NixOS panel setting.

```sh
fastboot flash boot "$repo/images/uefi-$panel.img"
fastboot reboot
```

Renegade should load systemd-boot, then NixOS and Phosh. Unlock the
`phone` session with your password. See [validation](validation.md) for checks.
