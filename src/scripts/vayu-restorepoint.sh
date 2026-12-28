#!/system/bin/sh
# TWRP - ROM restore point for vayu/bhima
# Usage: backup|prepare <storage>   |   restore|info|verify|delete <file.rp>
FOLDER=RomBackups
LISTDIR=${LISTDIR:-/tmp/rp_list}
STORAGES=${STORAGES:-"/external_sd /usb_otg"}
PATH=$PATH:/sbin:/system/bin:/system/xbin
MODE="$1"; ARG="$2"
LPT=${LPT:-/system/bin/lptools_new}
BYNAME=${BYNAME:-/dev/block/bootdevice/by-name}
MAPPER=${MAPPER:-/dev/block/mapper}
BATT=${BATT:-/sys/class/power_supply/battery/capacity}
MOUNTS=${MOUNTS:-/proc/mounts}
LOGICAL="system system_ext product vendor odm"
PHYSICAL="boot dtbo vbmeta vbmeta_system"
SUPER="$BYNAME/super"
TMP_META=/tmp/rp-current-meta.bin

say() { echo "$*"; }
die() { echo "ERROR: $*"; exit 1; }
section() {
    TITLE="$1"; RULE="  ------------------------------------------------"
    PAD=$(( 2 + (48 - ${#TITLE}) / 2 )); SPACES=""
    while [ "$PAD" -gt 0 ]; do SPACES="$SPACES "; PAD=$((PAD - 1)); done
    echo ""; echo "$RULE"; echo "$SPACES$TITLE"; echo "$RULE"
}
# awk for arithmetic: shell numbers may be 32-bit
calc() { awk "BEGIN { printf \"%.0f\", $1 }"; }
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a+0 >= b+0) }'; }
sha() { sha256sum "$1" | awk '{print $1}'; }
size_of() { blockdev --getsize64 "$1"; }
u32() { od -A n -t u4 -j "$2" -N 4 "$1" | tr -d ' \n'; }
mounted() { awk -v m="$1" '$2 == m { f=1 } END { exit !f }' "$MOUNTS"; }

checks() {
    case "$(getprop ro.product.device)" in vayu|bhima) ;; *) die "this device is not vayu/bhima" ;; esac
    [ -z "$(getprop ro.boot.slot_suffix)" ] || die "A/B layout is not supported"
    [ -x "$LPT" ] || die "lptools_new is missing"
    [ -e "$SUPER" ] || die "super partition not found"
    LEVEL=$(cat "$BATT" 2>/dev/null)
    [ -z "$LEVEL" ] || ge "$LEVEL" 30 || die "battery is ${LEVEL}%, charge to at least 30%"
}
lpt() { "$LPT" --super "$SUPER" --slot 0 "$@"; }
unmap_all() {
    for M in /system_root /system /system_ext /product /vendor /odm; do
        if mounted "$M"; then umount "$M" || return 1; fi
    done
    for P in $LOGICAL; do
        [ -e "$MAPPER/$P" ] || continue
        lpt --unmap "$P" >/dev/null 2>&1 || return 1
    done
}
map_part() {
    [ -e "$MAPPER/$1" ] || lpt --map "$1" >/dev/null 2>&1
    [ -e "$MAPPER/$1" ]
}
# bytes used by the liblp geometry and all metadata slots
meta_bytes() {
    [ "$(od -A n -t x1 -j 4096 -N 4 "$SUPER" | tr -d ' \n')" = "67446c61" ] || return 1
    calc "int((4096 + 8192 + 2 * $(u32 "$SUPER" 4136) * $(u32 "$SUPER" 4140) + 4095) / 4096) * 4096"
}
dev_of() {
    case " $LOGICAL " in
        *" $1 "*) echo "$MAPPER/$1" ;;
        *) echo "$BYNAME/$1" ;;
    esac
}

do_backup() {
    section "CREATE ROM RESTORE POINT"
    checks
    [ -d "$ARG" ] || die "storage not found: $ARG"
    mounted "$ARG" || mount "$ARG" || die "cannot mount $ARG"
    META=$(meta_bytes) || die "cannot read super metadata"

    LIST=""; TOTAL=$META
    for P in $LOGICAL; do
        map_part "$P" || continue
        LIST="$LIST $P"; TOTAL=$(calc "$TOTAL + $(size_of "$MAPPER/$P")")
    done
    case " $LIST " in *" system "*) ;; *) die "system partition not found" ;; esac
    case " $LIST " in *" vendor "*) ;; *) die "vendor partition not found" ;; esac
    for P in $PHYSICAL; do
        [ -e "$BYNAME/$P" ] || continue
        LIST="$LIST $P"; TOTAL=$(calc "$TOTAL + $(size_of "$BYNAME/$P")")
    done

    FSTYPE=$(awk -v m="$ARG" '$2 == m { t=$3 } END { print t }' "$MOUNTS")
    if [ "$FSTYPE" = "vfat" ]; then
        for P in $LIST; do
            ge "$(size_of "$(dev_of "$P")")" 4294967295 && die "$P is over 4 GB: format this storage as exFAT"
        done
    fi
    FREE=$(df -k "$ARG" | tail -n 1 | awk '{print $(NF-2)}')
    ge "$FREE" "$(calc "$TOTAL / 1024 + 102400")" || die "not enough space: need $(calc "$TOTAL / 1048576") MB"

    ROOT="$ARG/$FOLDER"; ID=$(date +%Y%m%d-%H%M%S); DIR="$ROOT/$ID"
    mkdir -p "$DIR" || die "cannot create $DIR"
    INFO="$DIR/manifest.tmp"
    # remove the folder if the backup does not finish
    trap '[ -f "$ROOT/$ID.rp" ] || rm -rf "$DIR"' EXIT
    trap 'exit 130' INT TERM HUP
    say "Needed: $(calc "$TOTAL / 1048576") MB. This takes several minutes."
    ROM=""
    mkdir -p /tmp/rpmnt 2>/dev/null
    if mount -o ro "$MAPPER/system" /tmp/rpmnt 2>/dev/null; then
        ROM=$(cat /tmp/rpmnt/system/build.prop 2>/dev/null | grep '^ro.build.display.id=' | head -n 1 | cut -d= -f2-)
        umount /tmp/rpmnt 2>/dev/null
    fi
    {
        echo "device vayu"
        echo "rom $ROM"
        echo "date $(date)"
        echo "super $(size_of "$SUPER")"
    } > "$INFO" || die "cannot write to storage"

    say "Saving super partition table..."
    dd if="$SUPER" of="$DIR/super_meta.img" bs=4096 count="$(calc "$META / 4096")" 2>/dev/null || die "metadata backup failed"
    echo "meta super_meta $META $(sha "$DIR/super_meta.img")" >> "$INFO"

    for P in $LIST; do
        DEV=$(dev_of "$P")
        SIZE=$(size_of "$DEV")
        say "Saving $P ($(calc "$SIZE / 1048576") MB)..."
        dd if="$DEV" of="$DIR/$P.img" bs=4M 2>/dev/null || die "$P backup failed"
        sync
        SUM=$(sha "$DIR/$P.img")
        [ "$SUM" = "$(sha "$DEV")" ] || die "$P verification failed"
        echo "part $P $SIZE $SUM" >> "$INFO"
    done
    mv "$INFO" "$ROOT/$ID.rp" || die "cannot finish restore point"
    sync
    section "RESTORE POINT CREATED"
    say "Saved to: $DIR"
    [ -n "$ROM" ] && say "ROM: $ROM"
    say "Internal storage files are NOT included."
}

# set DIR (the images) from the selected .rp file
open_point() {
    # entries in the manage list point to the real file
    case "$ARG" in "$LISTDIR"/*)
        ARG=$(sed -n 's/^path //p' "$ARG" 2>/dev/null)
        [ -n "$ARG" ] || die "no backup selected" ;;
    esac
    [ -f "$ARG" ] || die "select a backup (.rp) file"
    grep -q '^device vayu$' "$ARG" || die "this is not a vayu backup"
    if [ "$(basename "$ARG")" = "point.rp" ]; then DIR=$(dirname "$ARG"); else DIR="${ARG%.rp}"; fi
}

check_files() {
    PARTS=$(awk '$1=="part" {print $2}' "$ARG")
    case " $(echo $PARTS) " in *" system "*) ;; *) die "backup has no system image" ;; esac
    section "CHECKING ALL FILES"
    META=""
    while read -r KIND NAME SIZE SUM; do
        case "$KIND" in meta|part) ;; *) continue ;; esac
        case " super_meta $LOGICAL $PHYSICAL " in *" $NAME "*) ;; *) die "unknown entry: $NAME" ;; esac
        say "Checking $NAME..."
        [ -f "$DIR/$NAME.img" ] || die "$NAME.img is missing"
        [ "$(stat -c %s "$DIR/$NAME.img")" = "$SIZE" ] || die "$NAME.img has the wrong size"
        [ "$(sha "$DIR/$NAME.img")" = "$SUM" ] || die "$NAME.img is damaged"
        [ "$KIND" = meta ] && META=$SIZE
    done < "$ARG"
    [ -n "$META" ] || die "partition table backup is missing"
}

do_info() {
    section "BACKUP DETAILS"
    open_point
    say "Path: $DIR"
    say "Name: $(basename "$ARG" .rp)"
    say "ROM:  $(sed -n 's/^rom //p' "$ARG")"
    say "Date: $(sed -n 's/^date //p' "$ARG")"
    say "Size: $(du -sk "$DIR" | awk '{printf "%.0f", $1/1024}') MB"
    say ""
    awk '$1=="part" {printf "  %-14s %6.0f MB\n", $2, $3/1048576}' "$ARG"
}

do_verify() {
    open_point
    check_files
    section "BACKUP IS COMPLETE AND UNDAMAGED"
}

do_delete() {
    section "DELETE BACKUP"
    open_point
    # only ever remove a folder that belongs to the selected backup
    case "$DIR" in */$FOLDER/?*) ;; *) die "only backups inside $FOLDER can be deleted" ;; esac
    case "$DIR" in *..*) die "bad path" ;; esac
    say "Deleting $(basename "$DIR")..."
    rm -rf "$DIR" || die "delete failed"
    rm -f "$ARG"
    sync
    say "Backup deleted."
}

# create the folder and move backups made by the older test build
do_prepare() {
    mounted "$ARG" || mount "$ARG" 2>/dev/null
    mounted "$ARG" || die "storage is not available"
    mkdir -p "$ARG/$FOLDER" || die "cannot create $FOLDER"
    for OLD in "$ARG"/VayuRP/*/; do
        OLD="${OLD%/}"
        [ -f "$OLD/point.rp" ] || continue
        ID=$(basename "$OLD")
        [ -e "$ARG/$FOLDER/$ID" ] && continue
        mv "$OLD" "$ARG/$FOLDER/$ID" && mv "$ARG/$FOLDER/$ID/point.rp" "$ARG/$FOLDER/$ID.rp"
    done
    rmdir "$ARG/VayuRP" 2>/dev/null
    exit 0
}

# one list of the backups on the SD card and the USB drive
do_scan() {
    rm -rf "$LISTDIR" "$LISTDIR.empty"; mkdir -p "$LISTDIR" || exit 1
    FOUND=0
    for S in $STORAGES; do
        mounted "$S" || mount "$S" 2>/dev/null
        mounted "$S" || continue
        [ -d "$S/VayuRP" ] && ( ARG="$S"; do_prepare )
        case "$S" in */usb_otg) TAG=USB ;; *) TAG=SD ;; esac
        for F in "$S/$FOLDER"/*.rp; do
            [ -f "$F" ] || continue
            { cat "$F"; echo "path $F"; } > "$LISTDIR/$TAG $(basename "$F" .rp)"
            FOUND=1
        done
    done
    [ $FOUND = 1 ] || : > "$LISTDIR.empty"
    exit 0
}

do_restore() {
    section "RESTORE ROM"
    checks
    open_point
    [ "$(awk '$1=="super" {print $2}' "$ARG")" = "$(size_of "$SUPER")" ] || die "super size does not match"
    check_files
    for P in $PARTS; do
        case " $PHYSICAL " in
            *" $P "*) [ "$(size_of "$BYNAME/$P")" = "$(awk -v n="$P" '$1=="part" && $2==n {print $3}' "$ARG")" ] || die "$P partition size does not match" ;;
        esac
    done
    [ "$META" = "$(meta_bytes)" ] || die "partition table does not match this device"

    section "RESTORING PARTITION TABLE"
    unmap_all || die "cannot unmount or unmap partitions. Reboot recovery and retry"
    COUNT=$(calc "$META / 4096")
    dd if="$SUPER" of="$TMP_META" bs=4096 count="$COUNT" 2>/dev/null || die "cannot save current partition table"
    put_back() {
        unmap_all
        dd if="$TMP_META" of="$SUPER" bs=4096 count="$COUNT" conv=notrunc 2>/dev/null
        sync
        die "$1. Previous partition table was written back"
    }
    dd if="$DIR/super_meta.img" of="$SUPER" bs=4096 count="$COUNT" conv=notrunc 2>/dev/null || put_back "partition table write failed"
    sync
    for P in $PARTS; do
        case " $LOGICAL " in *" $P "*) ;; *) continue ;; esac
        map_part "$P" || put_back "cannot map $P"
        [ "$(size_of "$MAPPER/$P")" = "$(awk -v n="$P" '$1=="part" && $2==n {print $3}' "$ARG")" ] || put_back "$P size mismatch"
    done

    section "WRITING IMAGES"
    for P in $PARTS; do
        DEV=$(dev_of "$P")
        say "Restoring $P..."
        dd if="$DIR/$P.img" of="$DEV" bs=4M conv=notrunc 2>/dev/null || die "$P write failed. Do not reboot, run restore again"
        sync
        [ "$(sha "$DEV")" = "$(sha "$DIR/$P.img")" ] || die "$P verification failed. Do not reboot, run restore again"
    done
    section "ROM RESTORED AND VERIFIED"
    say "Data was not changed. If you formatted Data,"
    say "restore your Data backup from TWRP > Restore."
}

case "$MODE" in
    backup) do_backup ;;
    restore) do_restore ;;
    info) do_info ;;
    verify) do_verify ;;
    delete) do_delete ;;
    prepare) do_prepare ;;
    scan) do_scan ;;
    *) die "unknown mode" ;;
esac
