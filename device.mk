LOCAL_PATH := device/symphony/helio_30

# Virtual A/B & Dynamic Partitions
AB_OTA_UPDATER := true
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Recovery-as-Boot (Boot Header v2)
TARGET_NO_KERNEL := false
TARGET_NO_RECOVERY := true
BOARD_USES_RECOVERY_AS_BOOT := true

# Stock first API level (ro.product.first_api_level = 30)
PRODUCT_SHIPPING_API_LEVEL := 30

# Recovery Init RC (fstab is installed through TARGET_RECOVERY_FSTAB in BoardConfig.mk;
# kernel/dtb come from TARGET_PREBUILT_KERNEL / BOARD_MKBOOTIMG_ARGS, so they are not copied here)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/init.recovery.mt6771.rc:$(TARGET_COPY_OUT_RECOVERY)/root/init.recovery.mt6771.rc \
    $(LOCAL_PATH)/recovery/root/init.recovery.mt6771.usb.rc:$(TARGET_COPY_OUT_RECOVERY)/root/init.recovery.mt6771.usb.rc

# Boot-time helper: reads the installed system/vendor build.prop and sets the
# Android version and security patch before Keymaster starts. This keeps the
# stock Android 11 base while adapting /data decryption to any installed GSI.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/system/bin/prep_helio30_decrypt.sh:$(TARGET_COPY_OUT_RECOVERY)/root/system/bin/prep_helio30_decrypt.sh

# Boot logger (writes /metadata/twrp-logs) and HAL start triggers
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/system/bin/helio30_bootlog.sh:$(TARGET_COPY_OUT_RECOVERY)/root/system/bin/helio30_bootlog.sh \
    $(LOCAL_PATH)/recovery/root/system/etc/init/helio30.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/helio30.rc

# MTK boot-control / fastboot HAL impls and mtk_plpath_utils, taken from the stock boot.img recovery ramdisk
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/system/bin/mtk_plpath_utils:$(TARGET_COPY_OUT_RECOVERY)/root/system/bin/mtk_plpath_utils \
    $(LOCAL_PATH)/recovery/root/system/lib64/hw/android.hardware.boot@1.0-impl-1.1-mtkimpl.so:$(TARGET_COPY_OUT_RECOVERY)/root/system/lib64/hw/android.hardware.boot@1.0-impl-1.1-mtkimpl.so \
    $(LOCAL_PATH)/recovery/root/system/lib64/hw/android.hardware.fastboot@1.0-impl-mtk.so:$(TARGET_COPY_OUT_RECOVERY)/root/system/lib64/hw/android.hardware.fastboot@1.0-impl-mtk.so

# First-stage ramdisk from the stock boot.img. On a normal power-on the bootloader passes
# androidboot.force_normal_boot=1 and init uses /first_stage_ramdisk (fstab + AVB keys + e2fsck)
# to mount system/vendor/product and continue into Android. Without it, normal boot loops.
# The q/r/s-gsi.avbpubkey files and e2fsck are already installed by the TWRP build
# system into first_stage_ramdisk, so copy only the stock fstab here to avoid
# overriding those build targets.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/first_stage_ramdisk/fstab.mt6771:$(TARGET_COPY_OUT_RECOVERY)/root/first_stage_ramdisk/fstab.mt6771

# Copy only the early TEE / Keymaster / Gatekeeper files that recovery needs
# before /vendor is mounted. The full vendor/product dumps stay in the repo,
# but copying all of them into the boot ramdisk makes it too large for the
# MT6771 LK 16 MiB window and forces pruning of libraries TWRP needs to start.
VENDOR_RAMDISK_FILES := \
    bin/hw/android.hardware.gatekeeper@1.0-service \
    bin/hw/android.hardware.keymaster@4.0-service.beanpod \
    bin/teei_daemon \
    etc/vintf/manifest.xml \
    lib64/hw/gatekeeper.beanpod.so \
    lib64/hw/kmsetkey.beanpod.so \
    lib64/libTEECommon.so \
    lib64/libimsg_log.so \
    lib64/libkeymaster4.so \
    lib64/libkeymaster4support.so \
    lib64/libkeymaster_messages.so \
    lib64/libkeymaster_portable.so \
    lib64/libpuresoftkeymasterdevice.so \
    lib64/libsoft_attestation_cert.so \
    thh/ta/93feffccd8ca11e796c7c7a21acb4932.ta \
    thh/ta/bd038be8f6724256887c1fa734524012.ta \
    thh/ta/c09c9c5daa504b78b0e46eda61556c3a.ta \
    thh/ta/c1882f2d885e4e13a8c8e2622461b2fa.ta \
    thh/ta/d91f322ad5a441d5955110eda3272fc0.ta

PRODUCT_COPY_FILES += \
    $(foreach f,$(VENDOR_RAMDISK_FILES),$(LOCAL_PATH)/recovery/root/vendor/$(f):$(TARGET_COPY_OUT_RECOVERY)/root/vendor/$(f))

# Dynamic Partitions & Bootctrl HALs. mke2fs.conf is a TWRP module that is not
# a bootimage dependency by default, so name it here to install the stock config.
PRODUCT_PACKAGES += \
    android.hardware.boot@1.1-impl \
    android.hardware.boot@1.1-impl.recovery \
    android.hardware.boot@1.1-service \
    android.hardware.fastboot@1.1-impl-mock \
    fastbootd \
    mke2fs.conf

# HIDL libraries the Beanpod keymaster/gatekeeper blobs link against
TARGET_RECOVERY_DEVICE_MODULES += \
    android.hardware.keymaster@3.0 \
    android.hardware.keymaster@4.0 \
    android.hardware.gatekeeper@1.0 \
    libhardware \
    libhidlbase \
    libcrypto \
    libbase
RECOVERY_LIBRARY_SOURCE_FILES += \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.keymaster@3.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.keymaster@4.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.gatekeeper@1.0.so
