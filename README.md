# TWRP for POCO X3 Pro (vayu / bhima) with GSI Tools

A modified build of TWRP that adds tools for working with system images, dynamic partitions and ROM backups directly from recovery.

**Version:** 5.0 (Beta) · **Modified by:** SAEED

> [!WARNING]
> This is an unofficial beta build. Several tools write to partitions or erase data and can leave the device unbootable. Keep a backup of your files and have the official fastboot ROM ready before using it.

<p align="center">
  <img src="screenshots/advanced.png" height="320" alt="Advanced menu">
  <img src="screenshots/gsi-tools.png" height="320" alt="GSI Tools menu">
</p>

## What's new in v5.0

- ROM backup, restore and backup management.
- Persian and Arabic menus.
- More time zones, including Iran, Afghanistan, India, Sri Lanka and Nepal.

## Features

All tools are under **Advanced → GSI Tools**.

### Flash system.img
- Accepts raw and Android sparse images.
- Checks the image before writing: ext4/EROFS filesystem, Android SDK properties, ARM64 ABI and `framework.jar`.
- Calculates the required partition size from the expanded image.
- If `super` does not have enough space, it can release `product`, and then `system_ext` if still needed. This happens only when you tick the confirmation box.
- Creates and verifies a backup before writing, verifies the written image with SHA-256 and attempts to restore the backup if a write stage fails.

It writes `system.img` only. It does not install full ROM ZIPs, `new.dat.br` packages or firmware images.

<p align="center">
  <img src="screenshots/flash-system.png" height="320" alt="Flashing system.img">
</p>

### Backup ROM
- Saves the `super` partition table, `system`, `system_ext`, `product`, `vendor`, `odm`, `boot`, `dtbo`, `vbmeta` and `vbmeta_system`.
- Writes to the `RomBackups` folder on a MicroSD card or USB OTG drive and verifies each file with SHA-256.
- Can back up Data first, using TWRP's own backup.

### Restore ROM (experimental)
Checks every file before writing, then restores the partition table and images. Data is not restored by this tool; restore it from TWRP's **Restore** menu.

> [!CAUTION]
> Restore has been tested only on a computer with simulated partitions. It has **not** been tested on a device.

### Manage backups
Lists the backups on both the MicroSD card and USB OTG. For each one you can view its details, check its files, restore it or delete it.

<p align="center">
  <img src="screenshots/backup.png" height="320" alt="Backup ROM">
  <img src="screenshots/restore.png" height="320" alt="Restore ROM">
  <img src="screenshots/manage.png" height="320" alt="Manage backups">
</p>

### Patch vbmeta
- Backs up the current top-level `vbmeta` partition and verifies the backup.
- Sets the disable-verity and disable-verification flags, then verifies the result.
- Chained partitions such as `vbmeta_system` are not modified.

<p align="center">
  <img src="screenshots/patch-vbmeta.png" height="320" alt="Patch vbmeta">
</p>

### Dynamic Partitions
A read-only report of device information, the `super` partition, logical partitions, free space and storage.

<p align="center">
  <img src="screenshots/dynamic-partitions.png" height="320" alt="Dynamic Partitions report">
</p>

### Full Data Wipe
Formats `userdata` and wipes `cache` and `metadata`. **All apps, settings and files in internal storage are erased.** The MicroSD card is not touched.

<p align="center">
  <img src="screenshots/full-wipe.png" height="320" alt="Full Data Wipe confirmation">
</p>

## Languages
Choose Persian or Arabic in **Settings → Language**. Console output and some system messages stay in English.

<p align="center">
  <img src="screenshots/persian.png" height="320" alt="Persian interface">
  <img src="screenshots/arabic.png" height="320" alt="Arabic interface">
</p>

## Requirements

- POCO X3 Pro (`vayu` or `bhima`)
- Unlocked bootloader
- For ROM backups: an exFAT MicroSD card or USB drive with about 9 GB free, plus extra space for Data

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

**ROM backups** are stored in `RomBackups/` on the MicroSD card or USB drive. They do not include your internal storage files (photos, downloads and documents).

## Source code

| Path | Contents |
|---|---|
| `src/scripts/` | Flash, vbmeta, Dynamic Partitions and ROM backup scripts |
| `src/twres/` | TWRP theme files, including the GSI Tools pages |
| `src/twres/languages/` | English, Persian and Arabic strings |
| `installer/` | Installer script used by the release ZIP |

In the recovery ramdisk, the scripts are in `/system/bin/` and the theme files in `/twres/`.

## Downloads

The flashable ZIP and `recovery.img` are available on the Releases page.

## Credits

Based on [TWRP](https://twrp.me) by TeamWin.
- [lptools_new](https://github.com/leegarchat/lptools_new) for logical partition management
- `simg2img` from the Android Open Source Project
- [Vazirmatn](https://github.com/rastikerdar/vazirmatn) font (SIL OFL 1.1)

## License

The scripts and theme changes are released under GPL-3.0; see [LICENSE](LICENSE). Third-party tools keep their own licenses.
