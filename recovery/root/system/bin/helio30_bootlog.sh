#!/system/bin/sh
# Save recovery boot logs to the metadata partition so a crash loop can be
# read later from Android: /metadata/twrp-logs
DEV=/dev/block/platform/bootdevice/by-name/md_udc
MNT=/mnt/twrplog
OUT=$MNT/twrp-logs

i=0
while [ ! -e "$DEV" ] && [ $i -lt 20 ]; do sleep 1; i=$((i + 1)); done
mkdir -p $MNT
mount -t ext4 -o noatime,nosuid,nodev $DEV $MNT || exit 1

# keep one previous attempt
rm -rf $OUT.prev
[ -d $OUT ] && mv $OUT $OUT.prev
mkdir -p $OUT

# 60 seconds covers many restarts without filling the small partition
i=0
while [ $i -lt 60 ]; do
    echo "t=$i recovery=$(getprop init.svc.recovery) pid=$(pidof recovery)" >> $OUT/timeline.txt
    dmesg > $OUT/dmesg.txt
    [ -s /tmp/recovery.log ] && cp /tmp/recovery.log $OUT/recovery.log
    [ -s /tmp/prep_helio30_decrypt.log ] && cp /tmp/prep_helio30_decrypt.log $OUT/decrypt.log
    getprop > $OUT/getprop.txt
    sync
    sleep 1
    i=$((i + 1))
done
umount $MNT
