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

# Stock mke2fs.conf: TWRP ramdisk has mke2fs but not this config file, so formatting
# ext4 partitions (Format Data) used incomplete defaults.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/system/etc/mke2fs.conf:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/mke2fs.conf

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

# Copy extracted Beanpod TEE / Keymaster / Gatekeeper blobs & vintf manifest
PRODUCT_COPY_FILES += $(call find-copy-subdir-files,*,$(LOCAL_PATH)/recovery/root/vendor,$(TARGET_COPY_OUT_RECOVERY)/root/vendor)

# Dynamic Partitions & Bootctrl HALs
PRODUCT_PACKAGES += \
    android.hardware.boot@1.1-impl \
    android.hardware.boot@1.1-impl.recovery \
    android.hardware.boot@1.1-service \
    android.hardware.fastboot@1.1-impl-mock \
    fastbootd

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
