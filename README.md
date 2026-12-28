<div align="center">

# TWRP with GSI Tools

### POCO X3 Pro (`vayu` / `bhima`)

An unofficial TWRP build with tools for flashing system images, managing dynamic partitions, patching `vbmeta`, and backing up or restoring ROM partitions from recovery.

[![Latest release](https://img.shields.io/github/v/release/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools?include_prereleases&label=release)](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/releases)
[![License: GPL-3.0](https://img.shields.io/github/license/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools?style=flat)](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/stargazers)

**Version 5.0 (Beta)** · Modified by **SAEED**

[Download](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/releases) ·
[Installation](#installation) ·
[Features](#features) ·
[Report an issue](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/issues)

</div>

> [!WARNING]
> This is an **unofficial beta build**. Some tools write to partitions or erase data and can leave the device unbootable. Back up your files and keep the official fastboot ROM ready.

<p align="center">
  <img src="screenshots/advanced.png" height="280" alt="TWRP Advanced menu">
  <img src="screenshots/gsi-tools.png" height="280" alt="GSI Tools menu">
</p>

## What's new in v5.0

ROM backup, restore and backup management; Persian and Arabic menus; and more regional time zones, including Iran, Afghanistan, India, Sri Lanka and Nepal.

All added tools are under **Advanced → GSI Tools**.

## Before you start

- For **POCO X3 Pro (`vayu` / `bhima`)** with an unlocked bootloader only.
- ROM backups need an exFAT MicroSD card or USB OTG drive with about **9 GB** free, plus extra space for Data.
- Passing the image checks does not guarantee that a system image will boot or work with your `vendor` partition.

## Installation

Download the ZIP or `recovery.img` from [Releases](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/releases).

Try it without installing:

```sh
fastboot boot recovery.img
```

Install it with fastboot:

```sh
fastboot flash recovery recovery.img
fastboot reboot recovery
```

You can also flash the release ZIP from an existing TWRP. The installer backs up the current recovery, verifies the new image and reboots into recovery.

## Features

### Flash system.img

<p align="center">
  <img src="screenshots/flash-system.png" height="260" alt="Flashing system.img">
</p>

- Flashes raw and Android sparse `system.img` files from internal storage or MicroSD.
- Checks the ext4/EROFS filesystem, Android SDK properties, ARM64 ABI and `framework.jar` before writing.
- Creates and verifies a backup first, verifies the result with SHA-256 and tries to restore the backup if writing fails.
- If `super` is too small, it can release `product`, then `system_ext` if needed, only after you tick the confirmation box.

It writes `system.img` only—not full ROM ZIPs, `new.dat.br` packages or firmware. The device does not reboot automatically after flashing.

### Backup ROM

<p align="center">
  <img src="screenshots/backup.png" height="260" alt="Backup ROM">
</p>

Saves the `super` partition table and `system`, `system_ext`, `product`, `vendor`, `odm`, `boot`, `dtbo`, `vbmeta` and `vbmeta_system` to `RomBackups/` on MicroSD or USB OTG. Every file is verified with SHA-256, and Data can be backed up first through TWRP.

Personal files in internal storage are not included.

### Restore ROM (experimental)

<p align="center">
  <img src="screenshots/restore.png" height="260" alt="Restore ROM">
</p>

Checks every backup file before restoring the partition table and ROM images. Data must be restored separately from TWRP's **Restore** menu.

> [!CAUTION]
> Restore has only been tested with simulated partitions. It has **not** been tested on a real device.

### Manage backups

<p align="center">
  <img src="screenshots/manage.png" height="260" alt="Manage backups">
</p>

Lists backups on MicroSD and USB OTG. You can view details, check files, restore a backup or delete it.

### Patch vbmeta

<p align="center">
  <img src="screenshots/patch-vbmeta.png" height="260" alt="Patch vbmeta">
</p>

Backs up and verifies the top-level `vbmeta`, sets the disable-verity and disable-verification flags, then verifies the result. Chained partitions such as `vbmeta_system` are not changed.

### Dynamic Partitions

<p align="center">
  <img src="screenshots/dynamic-partitions.png" height="260" alt="Dynamic Partitions report">
</p>

A read-only report of device information, `super`, logical partitions, free space and storage.

### Full Data Wipe

<p align="center">
  <img src="screenshots/full-wipe.png" height="260" alt="Full Data Wipe confirmation">
</p>

Formats `userdata` and wipes `cache` and `metadata`. **All apps, settings and internal-storage files are erased**, including backups stored there. The MicroSD card is not touched.

## Languages

<p align="center">
  <img src="screenshots/persian.png" height="260" alt="Persian interface">
  <img src="screenshots/arabic.png" height="260" alt="Arabic interface">
</p>

Choose Persian or Arabic in **Settings → Language**. Console output and some system messages remain in English.

## Backups and logs

General backups and logs are stored in `TWRP/` folders. `system` backups use internal storage, `vbmeta` backups prefer MicroSD when mounted, and ROM backups use `RomBackups/` on MicroSD or USB OTG.

## Source code

Scripts are in `src/scripts/`, theme files in `src/twres/`, language files in `src/twres/languages/`, and the ZIP installer in `installer/`. In the recovery ramdisk, scripts are in `/system/bin/` and theme files in `/twres/`.

## Credits and license

Based on [TWRP](https://twrp.me) by TeamWin, with [lptools_new](https://github.com/leegarchat/lptools_new), `simg2img` from AOSP and the [Vazirmatn](https://github.com/rastikerdar/vazirmatn) font (SIL OFL 1.1).

Scripts and theme changes are released under [GPL-3.0](LICENSE); third-party tools keep their own licenses.
