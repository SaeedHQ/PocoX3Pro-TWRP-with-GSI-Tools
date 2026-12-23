# TWRP for POCO X3 Pro (vayu / bhima) with GSI Tools

A modified build of TWRP that adds tools for working with system images and dynamic partitions directly from recovery.

**Version:** 4.2.5 · **Modified by:** SAEED

> [!WARNING]
> This is an unofficial build. Several tools write to partitions or erase data and can leave the device unbootable. Keep a backup of your files and have the official fastboot ROM ready before using it.

<!-- Screenshot: main screen -->

## Features

All tools are under **Advanced → GSI Tools**.

<!-- Screenshot: GSI Tools menu -->

### Flash system.img
- Accepts raw and Android sparse images.
- Checks the image before writing: ext4/EROFS filesystem, Android SDK properties, ARM64 ABI and `framework.jar`.
- Calculates the required partition size from the expanded image.
- If `super` does not have enough space, it can release `product`, and then `system_ext` if still needed. This happens only when you tick the confirmation box.
- Creates and verifies a backup before writing, verifies the written image with SHA-256 and attempts to restore the backup if a write stage fails.

It writes `system.img` only. It does not install full ROM ZIPs, `new.dat.br` packages or firmware images.

<!-- Screenshot: system.img flashing -->

### Patch vbmeta
- Backs up the current top-level `vbmeta` partition and verifies the backup.
- Sets the disable-verity and disable-verification flags, then verifies the result.
- Chained partitions such as `vbmeta_system` are not modified.

### Dynamic Partitions
A read-only report of device information, the `super` partition, logical partitions, free space and storage.

<!-- Screenshot: Dynamic Partitions report -->

### Full Data Wipe
Formats `userdata` and wipes `cache` and `metadata`. **All apps, settings and files in internal storage are erased.** The MicroSD card is not touched.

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

They are stored in the `TWRP/` folder on internal storage or the MicroSD card. Move them off the device before a Full Data Wipe if they are on internal storage.

## Credits

Based on [TWRP](https://twrp.me) by TeamWin.