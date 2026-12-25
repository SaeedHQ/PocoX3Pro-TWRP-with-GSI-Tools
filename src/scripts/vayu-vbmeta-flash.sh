#!/system/bin/sh
# TWRP - patch the currently installed top-level vbmeta partition.
# No external vbmeta.img is required.
PATH=/sbin:/system/bin:/system/xbin:/vendor/bin:$PATH
STAMP="$(date +%Y%m%d-%H%M%S 2>/dev/null)"
[ -n "$STAMP" ] || STAMP=unknown
LOG="/tmp/vayu-vbmeta-flash-$STAMP.log"
PATCHED="/tmp/vayu-vbmeta-patched-$STAMP.img"
VERIFY="/tmp/vayu-vbmeta-readback-$STAMP.img"
BACKUP=""
OUTDIR=""

log() { echo "$*" | tee -a "$LOG"; }
die() { log "ERROR: $*"; exit 1; }
sha_file() { sha256sum "$1" 2>/dev/null | awk 'NR==1 {print $1}'; }
read_byte() { od -A n -t u1 -j "$2" -N 1 "$1" 2>/dev/null | tr -d '[:space:]'; }
cleanup() {
    if [ -n "$OUTDIR" ] && [ -f "$LOG" ]; then
        cp "$LOG" "$OUTDIR/vbmeta-flash-$STAMP.log" 2>/dev/null || true
    fi
    [ -n "$PATCHED" ] && rm -f "$PATCHED" 2>/dev/null || true
    [ -n "$VERIFY" ] && rm -f "$VERIFY" 2>/dev/null || true
}
trap cleanup EXIT

log "TWRP - patch current on-device vbmeta"
log "Date: $(date 2>/dev/null)"
case "$(getprop ro.product.device)" in
    vayu|bhima) ;;
    *) die "unsupported device: $(getprop ro.product.device)" ;;
esac
[ -z "$(getprop ro.boot.slot_suffix)" ] || die "A/B slot suffix is not supported by this unsuffixed vayu layout"

TARGET=""
for CANDIDATE in /dev/block/bootdevice/by-name/vbmeta /dev/block/by-name/vbmeta; do
    if [ -b "$CANDIDATE" ]; then
        TARGET="$(readlink -f "$CANDIDATE" 2>/dev/null)"
        [ -n "$TARGET" ] && [ -b "$TARGET" ] && break
        TARGET=""
    fi
done
[ -n "$TARGET" ] || die "top-level vbmeta partition not found"
PART_SIZE="$(blockdev --getsize64 "$TARGET" 2>/dev/null)"
case "$PART_SIZE" in ''|*[!0-9]*) die "cannot read vbmeta partition size" ;; esac
[ "$PART_SIZE" -ge 256 ] || die "vbmeta partition is too small"

# Keep the verified rollback copy on persistent storage. Prefer MicroSD so a
# later full userdata wipe does not remove the backup.
STORAGE_ROOT=""
for BASE in /external_sd /sdcard; do
    [ -d "$BASE" ] || continue
    if [ "$BASE" = "/external_sd" ]; then
        grep -q ' /external_sd ' /proc/mounts 2>/dev/null || continue
    else
        grep -q ' /data ' /proc/mounts 2>/dev/null || continue
    fi
    PROBE="$BASE/.vayu-vbmeta-write-test-$$"
    if (umask 077; : > "$PROBE") 2>/dev/null; then
        rm -f "$PROBE" 2>/dev/null || true
        STORAGE_ROOT="$BASE"
        break
    fi
done
[ -n "$STORAGE_ROOT" ] || die "mount Internal Storage or MicroSD in TWRP before patching vbmeta"
OUTDIR="$STORAGE_ROOT/TWRP/vbmeta"
BACKUP_DIR="$OUTDIR/backups"
mkdir -p "$BACKUP_DIR" 2>/dev/null || die "cannot create persistent vbmeta backup folder"

AVAILABLE_KB="$(df -Pk "$BACKUP_DIR" 2>/dev/null | awk 'END {print $4}')"
case "$AVAILABLE_KB" in ''|*[!0-9]*) die "cannot determine persistent backup storage" ;; esac
NEED_KB=$(( (PART_SIZE + 1023) / 1024 + 512 ))
[ "$AVAILABLE_KB" -ge "$NEED_KB" ] || die "not enough space for a full vbmeta backup"
TMP_AVAILABLE_KB="$(df -Pk /tmp 2>/dev/null | awk 'END {print $4}')"
case "$TMP_AVAILABLE_KB" in ''|*[!0-9]*) die "cannot determine temporary storage" ;; esac
TMP_NEED_KB=$(( (PART_SIZE * 2 + 1023) / 1024 + 128 ))
[ "$TMP_AVAILABLE_KB" -ge "$TMP_NEED_KB" ] || die "not enough temporary space to verify vbmeta"

BACKUP="$BACKUP_DIR/vbmeta-before-$STAMP.img"
log "Target: $TARGET ($PART_SIZE bytes)"
log "Creating a full partition backup at: $BACKUP"
dd if="$TARGET" of="$BACKUP" bs=1M 2>/dev/null || die "vbmeta backup read failed"
sync
[ "$(stat -c %s "$BACKUP" 2>/dev/null)" = "$PART_SIZE" ] || die "vbmeta backup size mismatch"
SOURCE_HASH="$(sha_file "$TARGET")"
BACKUP_HASH="$(sha_file "$BACKUP")"
[ -n "$SOURCE_HASH" ] && [ "$SOURCE_HASH" = "$BACKUP_HASH" ] || die "full vbmeta backup SHA-256 verification failed"
log "Backup SHA-256 verified: $BACKUP_HASH"

MAGIC="$(od -An -tc -N4 "$BACKUP" 2>/dev/null | tr -d '[:space:]')"
[ "$MAGIC" = "AVB0" ] || die "current vbmeta partition does not contain an AVB0 image"
OLD_FLAGS="$(read_byte "$BACKUP" 123)"
case "$OLD_FLAGS" in ''|*[!0-9]*) die "cannot read current AVB flags" ;; esac
NEW_FLAGS=$((OLD_FLAGS | 3))
log "AVB flags byte: $OLD_FLAGS -> $NEW_FLAGS"
if [ "$NEW_FLAGS" = "$OLD_FLAGS" ]; then
    log "SUCCESS: disable-verity and disable-verification flags are already set; no write needed."
    log "Verified original backup retained: $BACKUP"
    exit 0
fi

cp "$BACKUP" "$PATCHED" || die "cannot stage patched vbmeta"
printf "\\$(printf '%03o' "$NEW_FLAGS")" | dd of="$PATCHED" bs=1 seek=123 conv=notrunc 2>/dev/null || die "cannot patch AVB flags"
[ "$(read_byte "$PATCHED" 123)" = "$NEW_FLAGS" ] || die "patched AVB flags verification failed"
PATCHED_HASH="$(sha_file "$PATCHED")"
[ -n "$PATCHED_HASH" ] || die "cannot hash patched vbmeta"

restore_original() {
    log "Attempting to restore the original vbmeta partition..."
    dd if="$BACKUP" of="$TARGET" bs=1M conv=notrunc 2>/dev/null || return 1
    sync
    dd if="$TARGET" of="$VERIFY" bs=1M 2>/dev/null || return 1
    [ "$(stat -c %s "$VERIFY" 2>/dev/null)" = "$PART_SIZE" ] || return 1
    [ "$(sha_file "$VERIFY")" = "$BACKUP_HASH" ]
}

log "Writing patched current vbmeta..."
if ! dd if="$PATCHED" of="$TARGET" bs=1M conv=notrunc 2>/dev/null; then
    restore_original || die "ROLLBACK FAILED; keep the verified original backup at $BACKUP"
    die "write failed; original vbmeta restored and verified"
fi
sync
dd if="$TARGET" of="$VERIFY" bs=1M 2>/dev/null || {
    restore_original || die "ROLLBACK FAILED; keep the verified original backup at $BACKUP"
    die "readback failed; original vbmeta restored and verified"
}
[ "$(stat -c %s "$VERIFY" 2>/dev/null)" = "$PART_SIZE" ] || {
    restore_original || die "ROLLBACK FAILED; keep the verified original backup at $BACKUP"
    die "readback size mismatch; original vbmeta restored and verified"
}
READBACK_HASH="$(sha_file "$VERIFY")"
if [ "$READBACK_HASH" != "$PATCHED_HASH" ] || [ "$(read_byte "$VERIFY" 123)" != "$NEW_FLAGS" ]; then
    restore_original || die "ROLLBACK FAILED; keep the verified original backup at $BACKUP"
    die "readback verification failed; original vbmeta restored and verified"
fi
log "SUCCESS: current vbmeta patched and full-partition readback verified."
log "AVB disable-verity and disable-verification flags are set."
log "Verified original backup retained: $BACKUP"
log "Log: $OUTDIR/vbmeta-flash-$STAMP.log"
exit 0
