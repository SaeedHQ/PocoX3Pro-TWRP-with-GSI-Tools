<div align="center">

# TWRP with GSI Tools

### POCO X3 Pro (`vayu` / `bhima`)

An unofficial TWRP build with integrated tools for flashing system images, managing dynamic partitions, patching `vbmeta`, and backing up or restoring ROM partitions directly from recovery.

[![Latest release](https://img.shields.io/github/v/release/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools?include_prereleases&label=release)](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/releases)
[![License: GPL-3.0](https://img.shields.io/github/license/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools?style=flat)](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/stargazers)

**Version 5.0 (Beta)** · Modified by **SAEED**

[Download](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/releases) ·
[Installation](#installation) ·
[Features](#features) ·
[Safety](#before-you-start) ·
[Report an issue](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/issues)

</div>

> [!WARNING]
> This is an **unofficial beta build**. Several tools write to partitions or erase data and can leave the device unbootable. Back up your files and keep the official fastboot ROM for your device ready before using it.

<p align="center">
  <img src="screenshots/advanced.png" height="320" alt="TWRP Advanced menu">
  <img src="screenshots/gsi-tools.png" height="320" alt="GSI Tools menu">
</p>

## Highlights

- Flash raw or Android sparse `system.img` files from recovery.
- Validate image type, filesystem, Android SDK properties, ARM64 ABI, and `framework.jar` before writing.
- Back up, verify, restore, and manage ROM partition backups.
- Patch the top-level `vbmeta` partition with verified backup and result checks.
- Inspect `super`, logical partitions, free space, and storage in a read-only report.
- Use Persian or Arabic menus, with additional regional time zones.
- Access every added tool from **Advanced → GSI Tools**.

## What's new in v5.0

- ROM backup, restore, and backup management.
- Persian and Arabic interface languages.
- More time zones, including Iran, Afghanistan, India, Sri Lanka, and Nepal.

## Before you start

- Use this build only on a **POCO X3 Pro (`vayu` or `bhima`)** with an unlocked bootloader.
- Keep a separate backup of important files. A backup stored only in internal storage can be erased by **Full Data Wipe**.
- Keep the official fastboot ROM available in case the device does not boot.
- For ROM backups, prepare an exFAT MicroSD card or USB OTG drive with about **9 GB** free, plus additional space if you also back up Data.
- Read each confirmation screen carefully. Passing the image checks does not guarantee that a system image will boot or that it is compatible with the installed `vendor` partition.

## Download

Download the flashable ZIP or `recovery.img` from the [Releases page](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/releases).

## Installation

### Try without installing

Extract `recovery.img` from the release ZIP, then run:

```sh
fastboot boot recovery.img
```

### Install with fastboot

```sh
fastboot flash recovery recovery.img
fastboot reboot recovery
```

### Install from an existing TWRP

Flash the release ZIP from **Install**. The installer backs up the current recovery, verifies the new image after writing, and reboots into recovery.

## Quick start: flash a system image

1. Copy `system.img` to internal storage or a MicroSD card.
2. Open **Advanced → GSI Tools → Flash system.img**.
3. Select the image and read the confirmation screen.
4. Swipe to flash.
5. Review the console output before rebooting. The device does not reboot automatically.

> [!NOTE]
> This tool writes `system.img` only. It does not install full ROM ZIPs, `new.dat.br` packages, or firmware images.

## Features

| Tool | Purpose | Notes |
|---|---|---|
| **Flash system.img** | Write a raw or sparse system image | Validates the image and verifies the result with SHA-256 |
| **Backup ROM** | Save ROM partitions to MicroSD or USB OTG | Each file is verified with SHA-256 |
| **Restore ROM** | Restore a saved ROM backup | **Experimental; not yet tested on a real device** |
| **Manage backups** | View, check, restore, or delete backups | Supports MicroSD and USB OTG |
| **Patch vbmeta** | Disable verity and verification flags | Backs up and verifies the current `vbmeta` first |
| **Dynamic Partitions** | Inspect `super` and logical partitions | Read-only |
| **Full Data Wipe** | Format `userdata`; wipe `cache` and `metadata` | Erases internal storage |

### Flash system.img

- Accepts raw and Android sparse images.
- Checks the ext4/EROFS filesystem, Android SDK properties, ARM64 ABI, and `framework.jar` before writing.
- Calculates the required partition size from the expanded image.
- If `super` does not have enough space, it can release `product`, and then `system_ext` if still needed. This happens only when the confirmation box is ticked.
- Creates and verifies a backup before writing.
- Verifies the written image with SHA-256.
- Attempts to restore the backup if a write stage fails.

<details>
<summary>Screenshot: Flash system.img</summary>
<br>
<p align="center">
  <img src="screenshots/flash-system.png" height="320" alt="Flashing system.img">
</p>
</details>

### Backup ROM

- Saves the `super` partition table and the `system`, `system_ext`, `product`, `vendor`, `odm`, `boot`, `dtbo`, `vbmeta`, and `vbmeta_system` partitions.
- Writes to `RomBackups/` on a MicroSD card or USB OTG drive.
- Verifies every saved file with SHA-256.
- Can back up Data first through TWRP's own backup function.

ROM backups do not include personal files from internal storage, such as photos, downloads, and documents.

### Restore ROM (experimental)

Checks every backup file before writing, then restores the partition table and saved images.

Data is not restored by this tool. Restore Data separately from TWRP's **Restore** menu.

> [!CAUTION]
> Restore has been tested only on a computer with simulated partitions. It has **not** been tested on a device.

### Manage backups

Lists ROM backups found on MicroSD and USB OTG storage. For each backup, you can:

- View its details.
- Check its files.
- Restore it.
- Delete it.

<details>
<summary>Screenshots: Backup, Restore, and Manage backups</summary>
<br>
<p align="center">
  <img src="screenshots/backup.png" height="320" alt="Backup ROM">
  <img src="screenshots/restore.png" height="320" alt="Restore ROM">
  <img src="screenshots/manage.png" height="320" alt="Manage backups">
</p>
</details>

### Patch vbmeta

- Backs up the current top-level `vbmeta` partition and verifies the backup.
- Sets the disable-verity and disable-verification flags.
- Verifies the patched result.
- Does not modify chained partitions such as `vbmeta_system`.

<details>
<summary>Screenshot: Patch vbmeta</summary>
<br>
<p align="center">
  <img src="screenshots/patch-vbmeta.png" height="320" alt="Patch vbmeta">
</p>
</details>

### Dynamic Partitions

Shows a read-only report covering:

- Device information.
- The `super` partition.
- Logical partitions.
- Free space.
- Storage.

<details>
<summary>Screenshot: Dynamic Partitions</summary>
<br>
<p align="center">
  <img src="screenshots/dynamic-partitions.png" height="320" alt="Dynamic Partitions report">
</p>
</details>

### Full Data Wipe

Formats `userdata` and wipes `cache` and `metadata`.

> [!CAUTION]
> **All apps, settings, and files in internal storage are erased**, including backups stored there. Copy anything important to a computer or MicroSD card first. The MicroSD card itself is not touched.

<details>
<summary>Screenshot: Full Data Wipe</summary>
<br>
<p align="center">
  <img src="screenshots/full-wipe.png" height="320" alt="Full Data Wipe confirmation">
</p>
</details>

## Languages

Choose Persian or Arabic in **Settings → Language**. Console output and some system messages remain in English.

<p align="center">
  <img src="screenshots/persian.png" height="320" alt="Persian interface">
  <img src="screenshots/arabic.png" height="320" alt="Arabic interface">
</p>

## Backups and logs

| Data | Location |
|---|---|
| General backups and logs | `TWRP/` folders |
| `system` backups | Internal storage |
| `vbmeta` backups | MicroSD card preferred when mounted |
| ROM backups | `RomBackups/` on MicroSD or USB OTG |

Full Data Wipe erases internal storage, including backups stored there.

## Known limitations

- **Restore ROM is experimental** and has not yet been tested on a real device.
- Flash system.img writes only `system.img`; it is not a full ROM or firmware installer.
- Image validation cannot guarantee boot compatibility with the installed `vendor` partition.
- Console output and some system messages remain in English when Persian or Arabic is selected.
- ROM backups do not include personal files from internal storage.

## Troubleshooting

### The image passed validation but Android does not boot

Validation checks the image structure and selected properties; it cannot prove compatibility with your `vendor` partition or the rest of the installed ROM. Restore your backup or use the official fastboot ROM if needed.

### There is not enough space in `super`

Review the confirmation screen. When offered, ticking the confirmation box allows the tool to release `product`, and then `system_ext` if more space is still required.

### Data was not restored with the ROM

This is expected. Restore ROM handles the saved partition table and ROM images; restore Data separately from TWRP's **Restore** menu.

### A backup disappeared after Full Data Wipe

Backups in internal storage are erased with the rest of internal storage. Keep important backups on a MicroSD card, USB drive, or computer.

## Reporting issues

Please open an issue with:

- Recovery version.
- Device codename (`vayu` or `bhima`).
- The tool and exact steps used.
- The console output or relevant log.
- A screenshot, if it helps explain the problem.

Do not post passwords, IMEI numbers, serial numbers, or other private device identifiers.

[Open an issue](https://github.com/SaeedHQ/PocoX3Pro-TWRP-with-GSI-Tools/issues)

## Source layout

| Path | Contents |
|---|---|
| `src/scripts/` | Flash, vbmeta, Dynamic Partitions, and ROM backup scripts |
| `src/twres/` | TWRP theme files, including the GSI Tools pages |
| `src/twres/languages/` | English, Persian, and Arabic strings |
| `installer/` | Installer script used by the release ZIP |

In the recovery ramdisk, scripts are located in `/system/bin/` and theme files in `/twres/`.

## Credits

Based on [TWRP](https://twrp.me) by TeamWin.

- [lptools_new](https://github.com/leegarchat/lptools_new) for logical partition management.
- `simg2img` from the Android Open Source Project.
- [Vazirmatn](https://github.com/rastikerdar/vazirmatn) font, licensed under SIL OFL 1.1.

## License

The scripts and theme changes are released under the [GNU General Public License v3.0](LICENSE). Third-party tools retain their own licenses.
