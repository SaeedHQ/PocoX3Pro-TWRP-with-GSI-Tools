#!/system/bin/sh
# TWRP - transactional dynamic system.img flasher
# Usage: vayu-flash-system.sh <system.img> <allow-prune:0|1>
PATH=/sbin:/system/bin:/system/xbin:/vendor/bin:$PATH

IMG="$1"
ALLOW_PRUNE="$2"
LPT=/system/bin/lptools_new
SIMG2IMG=/system/bin/simg2img
OUTDIR=/sdcard/TWRP
BACKUP_DIR="$OUTDIR/backups"
mkdir -p "$BACKUP_DIR" 2>/dev/null || exit 1
STAMP="$(date +%Y%m%d-%H%M%S 2>/dev/null)"
[ -n "$STAMP" ] || STAMP=unknown
LOG="$OUTDIR/flash-system-$STAMP.log"
DD_LOG="$OUTDIR/.system-write-$STAMP.log"
TMP_RAW=""
MNT=""
BACKUP_KIND=""
SUPER_BAK=""
SYSTEM_BAK=""
CHANGED=0

cleanup() {
    if [ -n "$MNT" ]; then
        umount "$MNT" 2>/dev/null || true
        rmdir "$MNT" 2>/dev/null || true
    fi
    if [ -n "$TMP_RAW" ]; then
        rm -f "$TMP_RAW" 2>/dev/null || true
    fi
    if [ -n "$DD_LOG" ]; then
        rm -f "$DD_LOG" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

log() { echo "$*" | tee -a "$LOG"; }
die() { log "ERROR: $*"; exit 1; }
section() {
    # console fits about 52 characters: 48-wide rule, 2-space margin
    TITLE="$1"
    RULE="  ------------------------------------------------"
    PAD=$(( 2 + (48 - ${#TITLE}) / 2 ))
    SPACES=""
    while [ "$PAD" -gt 0 ]; do SPACES="$SPACES "; PAD=$((PAD - 1)); done
    log ""
    log "$RULE"
    log "$SPACES$TITLE"
    log "$RULE"
}

hex() { od -A n -t x1 -j "$2" -N "$3" "$1" 2>/dev/null | tr -d ' \n'; }
u32() { od -A n -t u4 -j "$2" -N 4 "$1" 2>/dev/null | tr -d '[:space:]'; }
sha_file() { sha256sum "$1" 2>/dev/null | awk 'NR==1 {print $1}'; }
sha_stdin() { sha256sum 2>/dev/null | awk 'NR==1 {print $1}'; }
sha_prefix() { head -c "$2" "$1" 2>/dev/null | sha_stdin; }

# Keep large storage arithmetic in KiB. Recovery's mksh arithmetic can
# overflow signed 32-bit values when byte counts exceed 2 GiB.
bytes_to_kib_ceil() {
    awk -v n="$1" 'BEGIN { if (n < 0) exit 1; printf "%.0f\n", int((n + 1023) / 1024) }'
}
bytes_to_kib_floor() {
    awk -v n="$1" 'BEGIN { if (n < 0) exit 1; printf "%.0f\n", int(n / 1024) }'
}

# mksh's test/[ numeric operators are signed 32-bit on this recovery.
# Validate arbitrary-size byte counts lexically instead of comparing them
# numerically in the shell.
is_positive_uint() {
    case "$1" in ''|*[!0-9]*) return 1 ;; esac
    case "$1" in *[1-9]*) return 0 ;; *) return 1 ;; esac
}

is_mounted() {
    awk -v m="$1" '$2 == m { found=1 } END { exit !found }' /proc/mounts
}
unmount_if_mounted() {
    MP="$1"
    while is_mounted "$MP"; do
        umount "$MP" || return 1
    done
    return 0
}

find_part_dev() {
    PART="$1"
    for CANDIDATE in "/dev/block/mapper/$PART" "/dev/block/bootdevice/by-name/$PART" "/dev/block/by-name/$PART"; do
        if [ -b "$CANDIDATE" ]; then
            echo "$CANDIDATE"
            return 0
        fi
        if [ -e "$CANDIDATE" ]; then
            REAL="$(readlink -f "$CANDIDATE" 2>/dev/null)"
            if [ -n "$REAL" ] && [ -b "$REAL" ]; then
                echo "$REAL"
                return 0
            fi
        fi
    done
    for NAMEFILE in /sys/block/dm-*/dm/name; do
        [ -r "$NAMEFILE" ] || continue
        [ "$(cat "$NAMEFILE" 2>/dev/null)" = "$PART" ] || continue
        DM="$(basename "$(dirname "$(dirname "$NAMEFILE")")")"
        [ -b "/dev/block/$DM" ] && { echo "/dev/block/$DM"; return 0; }
    done
    return 1
}

LPT_RUN() {
    # On vayu/bhima's unsuffixed metadata layout, do not pass an empty
    # --suffix argument: lptools treats an explicit empty suffix as invalid.
    if [ -n "$SUFFIX" ]; then
        "$LPT" --super "$SUPER" --slot "$SLOT" --suffix "$SUFFIX" "$@"
    else
        "$LPT" --super "$SUPER" --slot "$SLOT" "$@"
    fi
}
get_info() { LPT_RUN --get-info 2>&1; }
get_free() {
    LPT_RUN --free 2>/dev/null | awk '/^Free space:/ {print $3; exit}'
}
get_part_size() {
    printf '%s\n' "$INFO" | awk -v n="$1" '
        index($0, "NamePartInGroup->" n " Size->") == 1 {
            sub(/^.*Size->/, "")
            print $1
            exit
        }'
}

restore_super() {
    log "ROLLBACK: restoring the complete original super partition..."
    for MP in /system /system_root /product /system_ext; do
        unmount_if_mounted "$MP" || die "rollback blocked: cannot unmount $MP"
    done
    for PART in system product system_ext; do
        LPT_RUN --unmap "$PART" >> "$LOG" 2>&1 || die "rollback blocked: cannot unmap $PART. Keep $SUPER_BAK"
    done
    dd if="$SUPER_BAK" of="$SUPER" bs=4M 2>/dev/null || die "ROLLBACK FAILED: cannot restore super. Keep $SUPER_BAK"
    sync
    BACKUP_HASH="$(sha_file "$SUPER_BAK")"
    RESTORED_HASH="$(sha_file "$SUPER")"
    [ -n "$BACKUP_HASH" ] && [ "$BACKUP_HASH" = "$RESTORED_HASH" ] || die "ROLLBACK FAILED: restored super hash mismatch. Keep $SUPER_BAK"
    log "ROLLBACK VERIFIED: original super restored."
}

restore_system_only() {
    log "ROLLBACK: restoring original system partition..."
    unmount_if_mounted /system_root || die "rollback blocked: cannot unmount /system_root"
    unmount_if_mounted /system || die "rollback blocked: cannot unmount /system"
    LPT_RUN --unmap system >> "$LOG" 2>&1 || die "ROLLBACK FAILED: cannot unmap system. Keep $SYSTEM_BAK"
    LPT_RUN --resize system "$SYS_SIZE" >/dev/null 2>&1 || die "ROLLBACK FAILED: cannot restore original system size. Keep $SYSTEM_BAK"
    LPT_RUN --map system >/dev/null 2>&1 || die "ROLLBACK FAILED: cannot remap original system. Keep $SYSTEM_BAK"
    DEV="$(find_part_dev system)" || die "ROLLBACK FAILED: original system mapping not found. Keep $SYSTEM_BAK"
    dd if="$SYSTEM_BAK" of="$DEV" bs=4M 2>/dev/null || die "ROLLBACK FAILED: cannot restore system data. Keep $SYSTEM_BAK"
    sync
    BACKUP_HASH="$(sha_file "$SYSTEM_BAK")"
    RESTORED_HASH="$(sha_prefix "$DEV" "$SYS_SIZE")"
    [ -n "$BACKUP_HASH" ] && [ "$BACKUP_HASH" = "$RESTORED_HASH" ] || die "ROLLBACK FAILED: original system hash mismatch. Keep $SYSTEM_BAK"
    log "ROLLBACK VERIFIED: original system restored."
}

finish_failed() {
    REASON="$1"
    log "FAILED: $REASON"
    if [ "$CHANGED" = "1" ]; then
        if [ "$BACKUP_KIND" = "super" ]; then
            restore_super
        elif [ "$BACKUP_KIND" = "system" ]; then
            restore_system_only
        fi
    fi
    die "$REASON. No automatic reboot was performed."
}

section "TWRP SYSTEM IMAGE FLASHER"
log "Date: $(date 2>/dev/null)"
log "Image: $IMG"
log "Allow partition release: $ALLOW_PRUNE"

section "DEVICE AND TOOL CHECKS"
case "$(getprop ro.product.device)" in
    vayu|bhima) ;;
    *) die "unsupported device: $(getprop ro.product.device) (expected vayu/bhima)" ;;
esac
case "$ALLOW_PRUNE" in 0|1) ;; *) die "invalid release mode" ;; esac
[ -n "$IMG" ] && [ -f "$IMG" ] && [ -r "$IMG" ] || die "select a readable system .img file"
[ -x "$LPT" ] || die "lptools_new is missing"
command -v blockdev >/dev/null 2>&1 || die "blockdev is missing"
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is missing"
command -v dd >/dev/null 2>&1 || die "dd is missing"
command -v mount >/dev/null 2>&1 || die "mount is missing"
command -v umount >/dev/null 2>&1 || die "umount is missing"

section "DYNAMIC PARTITION METADATA"
SUFFIX="$(getprop ro.boot.slot_suffix)"
[ -z "$SUFFIX" ] || die "A/B slot suffix '$SUFFIX' is not supported by this unsuffixed vayu layout"
SLOT=0
SUPER=""
for P in /dev/block/bootdevice/by-name/super /dev/block/by-name/super; do
    if [ -b "$P" ]; then SUPER="$P"; break; fi
done
[ -n "$SUPER" ] || die "super partition not found"
SUPER_SIZE="$(blockdev --getsize64 "$SUPER" 2>/dev/null)"
case "$SUPER_SIZE" in ''|*[!0-9]*) die "cannot read super partition size" ;; esac

INFO="$(get_info)"
INFO_RC=$?
[ "$INFO_RC" = "0" ] || die "cannot read dynamic partition metadata: $INFO"
SYS_SIZE="$(get_part_size system)"
PRODUCT_SIZE="$(get_part_size product)"
SYSTEM_EXT_SIZE="$(get_part_size system_ext)"
for V in "$SYS_SIZE" "$PRODUCT_SIZE" "$SYSTEM_EXT_SIZE"; do
    case "$V" in ''|*[!0-9]*) die "metadata is missing system/product/system_ext sizes" ;; esac
done
SYS_KIB="$(bytes_to_kib_ceil "$SYS_SIZE")" || die "cannot convert system size"
PRODUCT_KIB="$(bytes_to_kib_ceil "$PRODUCT_SIZE")" || die "cannot convert product size"
SYSTEM_EXT_KIB="$(bytes_to_kib_ceil "$SYSTEM_EXT_SIZE")" || die "cannot convert system_ext size"
FREE="$(get_free)"
case "$FREE" in ''|*[!0-9]*) die "cannot read free space from liblp" ;; esac
FREE_KIB="$(bytes_to_kib_floor "$FREE")" || die "cannot convert liblp free space"

log "Super: $SUPER ($SUPER_SIZE bytes)"
log "Current system: $SYS_SIZE bytes"
log "Current product: $PRODUCT_SIZE bytes"
log "Current system_ext: $SYSTEM_EXT_SIZE bytes"
log "Current free space: $FREE bytes"

section "SYSTEM IMAGE ANALYSIS"
FILE_SIZE="$(stat -c %s "$IMG" 2>/dev/null)"
case "$FILE_SIZE" in ''|*[!0-9]*) die "cannot read input image size" ;; esac
is_positive_uint "$FILE_SIZE" || die "empty image"
SPARSE=0
if [ "$(hex "$IMG" 0 4)" = "3aff26ed" ]; then
    SPARSE=1
    [ -x "$SIMG2IMG" ] || die "simg2img is missing"
    BLOCK_SIZE="$(u32 "$IMG" 12)"
    TOTAL_BLOCKS="$(u32 "$IMG" 16)"
    case "$BLOCK_SIZE" in ''|*[!0-9]*) die "invalid sparse block size" ;; esac
    case "$TOTAL_BLOCKS" in ''|*[!0-9]*) die "invalid sparse block count" ;; esac
    [ "$BLOCK_SIZE" -gt 0 ] && [ "$TOTAL_BLOCKS" -gt 0 ] || die "invalid sparse image dimensions"
    RAW="$(awk -v b="$BLOCK_SIZE" -v n="$TOTAL_BLOCKS" 'BEGIN { if (b <= 0 || n <= 0) exit 1; printf "%.0f\n", b * n }')"
    case "$RAW" in ''|*[!0-9]*) die "sparse image expanded size overflow or calculation failed" ;; esac
else
    RAW="$FILE_SIZE"
fi
is_positive_uint "$RAW" || die "invalid raw image size"
RAW_KIB="$(bytes_to_kib_ceil "$RAW")" || die "cannot calculate expanded image size"
# Align the requested logical partition size to 4096 bytes without shell
# integer arithmetic on multi-gigabyte values.
SIZE="$(awk -v n="$RAW" 'BEGIN { if (n <= 0) exit 1; printf "%.0f\n", int((n + 4095) / 4096) * 4096 }')"
case "$SIZE" in ''|*[!0-9]*) die "cannot calculate aligned system partition size" ;; esac
TARGET_SIZE="$SIZE"
TARGET_SIZE_KIB="$(bytes_to_kib_ceil "$TARGET_SIZE")" || die "cannot convert target system size"
if [ "$TARGET_SIZE_KIB" -lt "$SYS_KIB" ]; then
    TARGET_SIZE="$SYS_SIZE"
    TARGET_SIZE_KIB="$SYS_KIB"
fi
EXTRA_KIB=$(( TARGET_SIZE_KIB - SYS_KIB ))
log "Image file size: $FILE_SIZE bytes"
log "Expanded image size: $RAW bytes"
log "Required system partition size: $TARGET_SIZE bytes"
log "Additional system space required: $EXTRA_KIB KiB"

if [ "$SPARSE" = "1" ]; then
    TMP_RAW="$OUTDIR/system-raw-$STAMP.img"
    log "Converting sparse image to raw..."
    "$SIMG2IMG" "$IMG" "$TMP_RAW" >> "$LOG" 2>&1 || die "simg2img conversion failed"
    [ "$(stat -c %s "$TMP_RAW" 2>/dev/null)" = "$RAW" ] || die "sparse conversion size mismatch"
    SRC="$TMP_RAW"
else
    SRC="$IMG"
fi

section "FILESYSTEM VALIDATION"
MAGIC_EXT4="$(hex "$SRC" 1080 2)"
MAGIC_EROFS="$(hex "$SRC" 1024 4)"
if [ "$MAGIC_EXT4" = "53ef" ]; then
    FS=ext4
    EXT_BLOCKS_LO="$(u32 "$SRC" 1028)"
    EXT_BLOCKS_HI="$(u32 "$SRC" 1360)"
    EXT_LOG_BLOCK_SIZE="$(u32 "$SRC" 1048)"
    for V in "$EXT_BLOCKS_LO" "$EXT_BLOCKS_HI" "$EXT_LOG_BLOCK_SIZE"; do
        case "$V" in ''|*[!0-9]*) die "invalid ext4 superblock geometry" ;; esac
    done
    [ "$EXT_LOG_BLOCK_SIZE" -le 6 ] || die "unsupported ext4 block size"
    EXT_BLOCK_SIZE=1024
    I=0
    while [ "$I" -lt "$EXT_LOG_BLOCK_SIZE" ]; do
        EXT_BLOCK_SIZE=$((EXT_BLOCK_SIZE * 2))
        I=$((I + 1))
    done
    EXT_FS_KIB="$(awk -v hi="$EXT_BLOCKS_HI" -v lo="$EXT_BLOCKS_LO" -v bs="$EXT_BLOCK_SIZE" 'BEGIN { blocks = hi * 4294967296 + lo; bytes = blocks * bs; if (blocks <= 0 || bytes <= 0) exit 1; printf "%.0f\n", int((bytes + 1023) / 1024) }')"
    case "$EXT_FS_KIB" in ''|*[!0-9]*) die "invalid ext4 filesystem size" ;; esac
    [ "$EXT_FS_KIB" -le "$RAW_KIB" ] || die "ext4 filesystem extends beyond the supplied image (image may be truncated)"
elif [ "$MAGIC_EROFS" = "e2e1f5e0" ]; then
    FS=erofs
else
    die "input is not a supported ext4/erofs system image"
fi
MNT="/tmp/vayu-system-check-$STAMP"
mkdir -p "$MNT" || die "cannot create image validation mountpoint"
mount -t "$FS" -o ro,loop "$SRC" "$MNT" || die "cannot mount image read-only as $FS"
PROP="$MNT/system/build.prop"
[ -f "$PROP" ] || PROP="$MNT/build.prop"
[ -f "$PROP" ] || { umount "$MNT" 2>/dev/null; die "system/build.prop not found in image"; }
grep -Eq '^(ro\.system\.build\.version\.sdk|ro\.build\.version\.sdk)=' "$PROP" || { umount "$MNT" 2>/dev/null; die "Android SDK version not found in build.prop"; }
grep -q 'arm64-v8a' "$PROP" || { umount "$MNT" 2>/dev/null; die "image does not appear to target arm64-v8a"; }
if [ -f "$MNT/system/framework/framework.jar" ] || [ -f "$MNT/framework/framework.jar" ]; then
    :
else
    umount "$MNT" 2>/dev/null
    die "Android framework.jar not found; selected image does not look like a system partition"
fi
log "Validated filesystem: $FS"
grep -E '^(ro\.system\.build\.version\.sdk|ro\.build\.version\.sdk)=' "$PROP" | head -n 1 | tee -a "$LOG"
umount "$MNT" || die "cannot unmount validation image"
rmdir "$MNT" 2>/dev/null
MNT=""

section "CAPACITY AND BACKUP PLAN"
# Determine whether the selected mode needs to remove any logical partitions.
NEED_PRUNE=0
if [ "$EXTRA_KIB" -gt "$FREE_KIB" ]; then
    [ "$ALLOW_PRUNE" = "1" ] || die "not enough free space; use the large-image option to allow product/system_ext release"
    AVAILABLE_AFTER_RELEASE_KIB=$((FREE_KIB + PRODUCT_KIB + SYSTEM_EXT_KIB))
    [ "$EXTRA_KIB" -le "$AVAILABLE_AFTER_RELEASE_KIB" ] || die "image is too large even after releasing product and system_ext"
    NEED_PRUNE=1
fi

# Check required storage in KiB. Multiplying df's available KiB by 1024
# previously overflowed mksh for devices with more than 2 GiB free.
if [ "$NEED_PRUNE" = "1" ]; then
    BACKUP_BYTES="$SUPER_SIZE"
else
    BACKUP_BYTES="$SYS_SIZE"
fi
BACKUP_KIB="$(bytes_to_kib_ceil "$BACKUP_BYTES")" || die "cannot calculate backup storage requirement"
CONVERT_KIB=0
[ "$SPARSE" = "1" ] && CONVERT_KIB="$RAW_KIB"
# 128 MiB of headroom for logs, staging and filesystem allocation.
REQUIRED_KIB=$((BACKUP_KIB + CONVERT_KIB + 131072))
AVAILABLE_KIB="$(df -Pk "$BACKUP_DIR" 2>/dev/null | awk 'END {print $4}')"
case "$AVAILABLE_KIB" in ''|*[!0-9]*) die "cannot determine available /sdcard space" ;; esac
[ "$AVAILABLE_KIB" -ge "$REQUIRED_KIB" ] || die "insufficient /sdcard space: need $REQUIRED_KIB KiB additional, have $AVAILABLE_KIB KiB"

section "BACKUP AND SHA-256 VERIFICATION"
# All validation is complete. Create and verify a recovery point before changing liblp metadata.
if [ "$NEED_PRUNE" = "1" ]; then
    BACKUP_KIND=super
    SUPER_BAK="$BACKUP_DIR/super-before-system-flash-$STAMP.img"
    for MP in /system /system_root /product /system_ext; do
        unmount_if_mounted "$MP" || die "cannot unmount $MP before super backup"
    done
    log "Backing up the complete super partition. This may take several minutes..."
    dd if="$SUPER" of="$SUPER_BAK" bs=4M 2>/dev/null || die "super backup failed"
    sync
    [ "$(stat -c %s "$SUPER_BAK" 2>/dev/null)" = "$SUPER_SIZE" ] || die "super backup size verification failed"
    SOURCE_HASH="$(sha_file "$SUPER")"
    BACKUP_HASH="$(sha_file "$SUPER_BAK")"
    [ -n "$SOURCE_HASH" ] && [ "$SOURCE_HASH" = "$BACKUP_HASH" ] || die "super backup SHA-256 verification failed"
    log "Verified full super backup: $SUPER_BAK"
else
    BACKUP_KIND=system
    SYSTEM_BAK="$BACKUP_DIR/system-before-flash-$STAMP.img"
    unmount_if_mounted /system_root || die "cannot unmount /system_root before system backup"
    unmount_if_mounted /system || die "cannot unmount /system before system backup"
    DEV="$(find_part_dev system)" || die "system logical partition is not mapped"
    [ "$(blockdev --getsize64 "$DEV" 2>/dev/null)" = "$SYS_SIZE" ] || die "mapped system size does not match metadata"
    log "Backing up current system partition..."
    dd if="$DEV" of="$SYSTEM_BAK" bs=4M 2>/dev/null || die "system backup failed"
    sync
    [ "$(stat -c %s "$SYSTEM_BAK" 2>/dev/null)" = "$SYS_SIZE" ] || die "system backup size verification failed"
    SOURCE_HASH="$(sha_prefix "$DEV" "$SYS_SIZE")"
    BACKUP_HASH="$(sha_file "$SYSTEM_BAK")"
    [ -n "$SOURCE_HASH" ] && [ "$SOURCE_HASH" = "$BACKUP_HASH" ] || die "system backup SHA-256 verification failed"
    log "Verified system backup: $SYSTEM_BAK"
fi

section "PARTITION PREPARATION"
# If needed, release the minimum number of partitions: product first, system_ext only if still required.
if [ "$NEED_PRUNE" = "1" ]; then
    for PART in product system_ext; do
        CURRENT_FREE="$(get_free)"
        case "$CURRENT_FREE" in ''|*[!0-9]*) finish_failed "cannot re-read free space" ;; esac
        CURRENT_FREE_KIB="$(bytes_to_kib_floor "$CURRENT_FREE")" || finish_failed "cannot convert current free space"
        [ "$EXTRA_KIB" -gt "$CURRENT_FREE_KIB" ] || break
        PART_SIZE="$PRODUCT_SIZE"
        PART_SIZE_KIB="$PRODUCT_KIB"
        if [ "$PART" = "system_ext" ]; then
            PART_SIZE="$SYSTEM_EXT_SIZE"
            PART_SIZE_KIB="$SYSTEM_EXT_KIB"
        fi
        [ "$PART_SIZE_KIB" -gt 0 ] || continue
        MP="/$PART"
        log "Releasing $PART ($PART_SIZE bytes) because system needs more space..."
        unmount_if_mounted "$MP" || finish_failed "cannot unmount $MP"
        LPT_RUN --unmap "$PART" >> "$LOG" 2>&1 || finish_failed "cannot unmap logical partition $PART"
        # Mark dirty before metadata writes: a failed command may still be partial.
        CHANGED=1
        LPT_RUN --remove "$PART" >> "$LOG" 2>&1 || finish_failed "failed to remove logical partition $PART"
    done
    CURRENT_FREE="$(get_free)"
    case "$CURRENT_FREE" in ''|*[!0-9]*) finish_failed "cannot read free space after partition release" ;; esac
    CURRENT_FREE_KIB="$(bytes_to_kib_floor "$CURRENT_FREE")" || finish_failed "cannot convert free space after partition release"
    [ "$EXTRA_KIB" -le "$CURRENT_FREE_KIB" ] || finish_failed "remaining free space is insufficient after partition release"
fi

# Resize and map system.
unmount_if_mounted /system_root || finish_failed "cannot unmount /system_root"
unmount_if_mounted /system || finish_failed "cannot unmount /system"
LPT_RUN --unmap system >> "$LOG" 2>&1 || finish_failed "cannot unmap current system partition"
if [ "$TARGET_SIZE_KIB" -gt "$SYS_KIB" ]; then
    # A metadata write can partially reach disk even when lptools returns failure.
    CHANGED=1
    LPT_RUN --resize system "$TARGET_SIZE" >> "$LOG" 2>&1 || finish_failed "could not resize system to $TARGET_SIZE bytes"
fi
LPT_RUN --map system >> "$LOG" 2>&1 || finish_failed "could not map resized system partition"
DEV="$(find_part_dev system)" || finish_failed "mapped system device node not found"
DEV_SIZE="$(blockdev --getsize64 "$DEV" 2>/dev/null)"
case "$DEV_SIZE" in ''|*[!0-9]*) finish_failed "cannot read mapped system size" ;; esac
DEV_SIZE_KIB="$(bytes_to_kib_floor "$DEV_SIZE")" || finish_failed "cannot convert mapped system size"
[ "$DEV_SIZE_KIB" -ge "$RAW_KIB" ] || finish_failed "mapped system is smaller than the image"

section "SYSTEM IMAGE WRITE"
log "Writing system image to $DEV ($DEV_SIZE bytes)..."
log "Using 4 MiB blocks. dd transfer statistics will be shown when the write completes."
# Set before dd because a short/failed write still changes partition data.
CHANGED=1
if ! dd if="$SRC" of="$DEV" bs=4M 2>"$DD_LOG"; then
    if [ -f "$DD_LOG" ]; then
        while IFS= read -r LINE; do log "$LINE"; done < "$DD_LOG"
    fi
    rm -f "$DD_LOG" 2>/dev/null || true
    finish_failed "system image write failed"
fi
sync
if [ -f "$DD_LOG" ]; then
    while IFS= read -r LINE; do log "$LINE"; done < "$DD_LOG"
fi
rm -f "$DD_LOG" 2>/dev/null || true

section "READ-BACK SHA-256 VERIFICATION"
IMAGE_HASH="$(sha_file "$SRC")"
READBACK_HASH="$(sha_prefix "$DEV" "$RAW")"
[ -n "$IMAGE_HASH" ] && [ "$IMAGE_HASH" = "$READBACK_HASH" ] || finish_failed "system image read-back SHA-256 mismatch"

section "FLASH COMPLETED"
log "SUCCESS: system image written and verified."
if [ "$NEED_PRUNE" = "1" ]; then
    log "Logical partitions released: product and/or system_ext (see log)."
else
    log "No logical partitions were removed."
fi
log "Rollback backup retained at: ${SUPER_BAK:-$SYSTEM_BAK}"
log "Full log: $LOG"
[ -n "$TMP_RAW" ] && rm -f "$TMP_RAW" && TMP_RAW=""
exit 0
