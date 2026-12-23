# TWRP for POCO X3 Pro (vayu / bhima) with GSI Tools

A modified build of TWRP that adds tools for working with system images and dynamic partitions directly from recovery.

**Version:** 4.2.5 · **Modified by:** SAEED

> [!WARNING]
> This is an unofficial build. Several tools write to partitions or erase data and can leave the device unbootable. Keep a backup of your files and have the official fastboot ROM ready before using it.

<img src="screenshots/advanced.png" width="300" alt="Advanced menu">

## Features

All tools are under **Advanced → GSI Tools**.

<img src="screenshots/gsi-tools.png" width="300" alt="GSI Tools menu">

### Flash system.img
- Accepts raw and Android sparse images.
- Checks the image before writing: ext4/EROFS filesystem, Android SDK properties, ARM64 ABI and `framework.jar`.
- Calculates the required partition size from the expanded image.
- If `super` does not have enough space, it can release `product`, and then `system_ext` if still needed. This happens only when you tick the confirmation box.
- Creates and verifies a backup before writing, verifies the written image with SHA-256 and attempts to restore the backup if a write stage fails.

It writes `system.img` only. It does not install full ROM ZIPs, `new.dat.br` packages or firmware images.

<img src="screenshots/flash-system.png" width="300" alt="Flashing system.img">

### Patch vbmeta
- Backs up the current top-level `vbmeta` partition and verifies the backup.
- Sets the disable-verity and disable-verification flags, then verifies the result.
- Chained partitions such as `vbmeta_system` are not modified.

<img src="screenshots/patch-vbmeta.png" width="300" alt="Patch vbmeta">

### Dynamic Partitions
A read-only report of device information, the `super` partition, logical partitions, free space and storage.

<img src="screenshots/dynamic-partitions.png" width="300" alt="Dynamic Partitions report">

### Full Data Wipe
Formats `userdata` and wipes `cache` and `metadata`. **All apps, settings and files in internal storage are erased.** The MicroSD card is not touched.

<img src="screenshots/full-wipe.png" width="300" alt="Full Data Wipe confirmation">

## Requirements

- POCO X3 Pro (`vayu` or `bhima`)
- Unlocked bootloader

## Installation

### Try without installing
Extract `recovery.img` from the release ZIP, then:

```sh
fastboot boot recovery.img
```

### Install with fastboot
```sh
fastboot flash recovery recovery.img
fastboot reboot recovery
```

### Install from an existing TWRP
Flash the release ZIP from **Install**. The installer backs up the current recovery, verifies the new image after writing and reboots into recovery.

## Flashing a system image

1. Copy `system.img` to internal storage or a MicroSD card.
2. Open **Advanced → GSI Tools → Flash system.img**.
3. Select the image, read the confirmation screen and swipe to flash.
4. Check the console output. The device does not reboot automatically.

Passing the checks does not guarantee that an image will boot or is compatible with your `vendor` partition.

## Backups and logs

Backups and logs are stored in `TWRP/` folders. `system` backups are written to internal storage; `vbmeta` backups prefer the MicroSD card when it is mounted.

**Full Data Wipe erases internal storage, including these backups.** Copy them to a computer or MicroSD card first.

## Source code

| Path | Contents |
|---|---|
| `src/scripts/` | Flash, vbmeta and Dynamic Partitions scripts |
| `src/twres/` | TWRP theme files, including the GSI Tools pages |
| `installer/` | Installer script used by the release ZIP |

In the recovery ramdisk, the scripts are in `/system/bin/` and the theme files in `/twres/`.

## Downloads

The flashable ZIP, `recovery.img` and checksums are on the Releases page. Verify downloads with `sha256sum -c SHA256SUMS`.

## Credits

Based on [TWRP](https://twrp.me) by TeamWin.
- [lptools_new](https://github.com/leegarchat/lptools_new) for logical partition management
- `simg2img` from the Android Open Source Project

## License

The scripts and theme changes are released under GPL-3.0; see [LICENSE](LICENSE). Third-party tools keep their own licenses.
