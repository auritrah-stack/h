#!/system/bin/sh
# Save recovery boot logs to the metadata partition so a crash loop can be
# read later: /metadata/twrp-logs
# Mount metadata at the same path TWRP uses so TWRP does not mount the same
# filesystem a second time.

DEV=/dev/block/platform/bootdevice/by-name/md_udc
MNT=/metadata
OUT=$MNT/twrp-logs

# Also create the by-name links TWRP expects for the super partition.
if [ ! -e /dev/block/by-name/super ] && [ -e /dev/block/platform/bootdevice/by-name/super ]; then
    mkdir -p /dev/block/by-name
    ln -s /dev/block/platform/bootdevice/by-name/super /dev/block/by-name/super
fi

i=0
while [ ! -e "$DEV" ] && [ $i -lt 20 ]; do sleep 1; i=$((i + 1)); done
mkdir -p $MNT
if ! grep -q " $MNT " /proc/mounts; then
    mount -t ext4 -o noatime,nosuid,nodev "$DEV" "$MNT" || exit 1
fi

# keep one previous attempt
rm -rf $OUT.prev
[ -d $OUT ] && mv $OUT $OUT.prev
mkdir -p $OUT

# 60 seconds covers many restarts without filling the small partition
i=0
while [ $i -lt 60 ]; do
    echo "t=$i recovery=$(getprop init.svc.recovery) pid=$(pidof recovery) usb=$(getprop sys.usb.config)/$(getprop sys.usb.state) ffs=$(getprop sys.usb.ffs.ready)/$(getprop sys.usb.ffs.mtp.ready) adbd=$(getprop init.svc.adbd)" >> $OUT/timeline.txt
    cat /config/usb_gadget/g1/UDC > $OUT/udc.txt 2>/dev/null
    ls -l /dev/usb-ffs/adb /dev/usb-ffs/mtp /dev/mtp_usb > $OUT/usb-ffs.txt 2>&1
    dmesg > $OUT/dmesg.txt
    [ -s /tmp/recovery.log ] && cp /tmp/recovery.log $OUT/recovery.log
    [ -s /tmp/prep_helio30_decrypt.log ] && cp /tmp/prep_helio30_decrypt.log $OUT/decrypt.log
    getprop > $OUT/getprop.txt
    sync
    sleep 1
    i=$((i + 1))
done
