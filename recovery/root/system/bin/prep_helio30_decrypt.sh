#!/system/bin/sh
# Adapt the recovery Android version and security patch to the installed system.
#
# The boot image keeps the stock Android 11 kernel, dtb and first-stage ramdisk.
# Keymaster 4.0 reads ro.build.version.release and ro.build.version.security_patch.
# They must match the Android version that created the encryption keys on /data.
# Read them from the installed system and vendor, so the same boot.img decrypts
# /data on stock Android 11 or on any Android GSI.

export PATH=/system/bin:/sbin:/vendor/bin
export LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/vendor/lib64/hw

LOG=/tmp/prep_helio30_decrypt.log
MNT=/tmp/prep_helio30_mnt
SLOT="$(getprop ro.boot.slot_suffix)"

log() { echo "$*" >> "$LOG"; }

mkdir -p /tmp 2>/dev/null
: > "$LOG"
log "start: slot=$SLOT"

# Make sure the TEE node has the mode the Beanpod keymaster needs.
i=0
while [ ! -e /dev/isee_tee0 ] && [ $i -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
done
chmod 0666 /dev/isee_tee0 2>/dev/null
chown system drmrpc /dev/isee_tee0 2>/dev/null
log "tee node: $(ls -l /dev/isee_tee0 2>/dev/null)"

# TWRP maps the super partition after init starts this service. Wait up to 20 s.
find_dev() {
    name="$1"
    i=0
    while [ $i -lt 100 ]; do
        for cand in \
            "/dev/block/mapper/${name}${SLOT}" \
            "/dev/block/mapper/${name}" \
            "/dev/block/bootdevice/by-name/${name}${SLOT}" \
            "/dev/block/bootdevice/by-name/${name}" \
            "/dev/block/platform/bootdevice/by-name/${name}${SLOT}" \
            "/dev/block/platform/bootdevice/by-name/${name}"; do
            if [ -e "$cand" ]; then
                echo "$cand"
                return 0
            fi
        done
        sleep 0.2
        i=$((i + 1))
    done
    return 1
}

prop_from_file() {
    # $1 = build.prop, $2 = property name
    grep "^${2}=" "$1" 2>/dev/null | head -n 1 | cut -d= -f2- | tr -d '\r'
}

mount_ro() {
    # $1 = block device, $2 = mount point
    mount -t ext4 -o ro "$1" "$2" 2>/dev/null || mount -t erofs -o ro "$1" "$2" 2>/dev/null
}

REL=""
PATCH=""
SYS_DEV="$(find_dev system)"
if [ -n "$SYS_DEV" ]; then
    mkdir -p "$MNT/system"
    if mount_ro "$SYS_DEV" "$MNT/system"; then
        BP=""
        if [ -f "$MNT/system/system/build.prop" ]; then
            BP="$MNT/system/system/build.prop"
        elif [ -f "$MNT/system/build.prop" ]; then
            BP="$MNT/system/build.prop"
        fi
        if [ -n "$BP" ]; then
            REL="$(prop_from_file "$BP" ro.build.version.release)"
            [ -n "$REL" ] || REL="$(prop_from_file "$BP" ro.build.version.release_or_codename)"
            PATCH="$(prop_from_file "$BP" ro.build.version.security_patch)"
        fi
        umount "$MNT/system"
    else
        log "cannot mount system at $SYS_DEV"
    fi
else
    log "system device not found"
fi

VEN_PATCH=""
VEN_DEV="$(find_dev vendor)"
if [ -n "$VEN_DEV" ]; then
    mkdir -p "$MNT/vendor"
    if mount_ro "$VEN_DEV" "$MNT/vendor"; then
        if [ -f "$MNT/vendor/build.prop" ]; then
            VEN_PATCH="$(prop_from_file "$MNT/vendor/build.prop" ro.vendor.build.security_patch)"
        fi
        umount "$MNT/vendor"
    else
        log "cannot mount vendor at $VEN_DEV"
    fi
fi

log "installed: release=$REL patch=$PATCH vendor_patch=$VEN_PATCH"

if [ -n "$REL" ]; then
    resetprop ro.build.version.release "$REL"
    resetprop ro.build.version.release_or_codename "$REL"
fi
if [ -n "$PATCH" ]; then
    resetprop ro.build.version.security_patch "$PATCH"
fi
if [ -n "$VEN_PATCH" ]; then
    resetprop ro.vendor.build.security_patch "$VEN_PATCH"
fi

log "live: release=$(getprop ro.build.version.release) patch=$(getprop ro.build.version.security_patch) vendor_patch=$(getprop ro.vendor.build.security_patch)"
log "keymaster=$(getprop init.svc.keymaster-4-0-beanpod) teei=$(getprop init.svc.teei_daemon) gatekeeper=$(getprop init.svc.gatekeeper-1-0)"

# Start the stock Beanpod TEE stack again if any service stopped.
setprop twrp.decrypt.props_ready true
