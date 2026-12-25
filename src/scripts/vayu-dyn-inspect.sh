#!/system/bin/sh
# Read-only Dynamic Partitions inspection. Output is rendered by TWRP's action console.
PATH=/sbin:/system/bin:/system/xbin:/vendor/bin:$PATH

section() {
    # console fits about 52 characters: 48-wide rule, 2-space margin
    TITLE="$1"
    RULE="  ------------------------------------------------"
    PAD=$(( 2 + (48 - ${#TITLE}) / 2 ))
    SPACES=""
    while [ "$PAD" -gt 0 ]; do SPACES="$SPACES "; PAD=$((PAD - 1)); done
    echo ""
    echo "$RULE"
    echo "$SPACES$TITLE"
    echo "$RULE"
}

section "DYNAMIC PARTITIONS REPORT"
echo "Generated: $(date 2>/dev/null)"

section "DEVICE INFORMATION"
echo "Device: $(getprop ro.product.device)"
echo "Hardware: $(getprop ro.hardware)"
echo "Slot suffix: $(getprop ro.boot.slot_suffix)"
echo "Super property: $(getprop ro.boot.super_partition)"

section "SUPER PARTITION"
SUPER=""
for p in /dev/block/bootdevice/by-name/super /dev/block/by-name/super; do
    if [ -b "$p" ]; then SUPER="$p"; break; fi
done
if [ -n "$SUPER" ]; then
    echo "Path: $SUPER"
    echo "Resolved path: $(readlink -f "$SUPER" 2>/dev/null)"
    echo "Size: $(blockdev --getsize64 "$SUPER" 2>/dev/null) bytes"
else
    echo "ERROR: super block device not found at known paths"
fi

section "LOGICAL PARTITION MAPPER NODES"
ls -l /dev/block/mapper 2>&1
for f in /sys/block/dm-*/dm/name; do
    [ -r "$f" ] || continue
    echo "$(basename "$(dirname "$(dirname "$f")")"): $(cat "$f" 2>/dev/null)"
done

section "LIBLP METADATA - PARTITION INFO"
if [ -n "$SUPER" ] && [ -x /system/bin/lptools_new ]; then
    SUFFIX="$(getprop ro.boot.slot_suffix)"
    case "$SUFFIX" in
        _a|a) SLOT=0 ;;
        _b|b) SLOT=1 ;;
        *) SLOT=0 ;;
    esac
    run_lpt() {
        if [ -n "$SUFFIX" ]; then
            /system/bin/lptools_new --super "$SUPER" --slot "$SLOT" --suffix "$SUFFIX" "$@"
        else
            # Empty slot suffix means the unsuffixed vayu/bhima metadata layout.
            # Omit --suffix so lptools uses its empty default value and slot 0.
            /system/bin/lptools_new --super "$SUPER" --slot "$SLOT" "$@"
        fi
    }
    run_lpt --get-info 2>&1
    INFO_RC=$?
    echo "get-info exit code: $INFO_RC"

    section "LIBLP METADATA - FREE SPACE"
    run_lpt --free 2>&1
    FREE_RC=$?
    echo "free exit code: $FREE_RC"
else
    echo "lptools_new or super block device is unavailable"
fi

section "OPTIONAL LPDUMP"
if command -v lpdump >/dev/null 2>&1; then
    lpdump 2>&1
else
    echo "lpdump not bundled; liblp information is shown above"
fi

section "STORAGE"
df -h /sdcard 2>&1

section "END OF REPORT"
echo "Inspection completed. No partitions were modified."
