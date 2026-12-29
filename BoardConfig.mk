DEVICE_PATH := device/symphony/helio_30

# Architecture (MT6771V Helio P70)
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := generic
TARGET_CPU_VARIANT_RUNTIME := cortex-a53


# Bootloader & Platform
TARGET_BOOTLOADER_BOARD_NAME := k71v1_64_bsp
TARGET_NO_BOOTLOADER := true
TARGET_BOARD_PLATFORM := mt6771

# Kernel & Boot Image v2 (Exact offsets from stock boot.img)
BOARD_BOOT_HEADER_VERSION := 2
BOARD_KERNEL_BASE := 0x40078000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_KERNEL_OFFSET := 0x00008000
BOARD_RAMDISK_OFFSET := 0x14f88000
BOARD_TAGS_OFFSET := 0x13f88000
BOARD_DTB_OFFSET := 0x13f88000
BOARD_KERNEL_CMDLINE := bootopt=64S3,32N2,64N2 buildvariant=user
BOARD_MKBOOTIMG_ARGS += --header_version $(BOARD_BOOT_HEADER_VERSION)
BOARD_MKBOOTIMG_ARGS += --kernel_offset $(BOARD_KERNEL_OFFSET)
BOARD_MKBOOTIMG_ARGS += --ramdisk_offset $(BOARD_RAMDISK_OFFSET)
BOARD_MKBOOTIMG_ARGS += --tags_offset $(BOARD_TAGS_OFFSET)
BOARD_MKBOOTIMG_ARGS += --dtb $(DEVICE_PATH)/prebuilt/dtb.img
BOARD_MKBOOTIMG_ARGS += --dtb_offset $(BOARD_DTB_OFFSET)

# Prebuilt gzip kernel from the stock boot.img. device.mk must NOT also copy it.
TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/kernel
# The 8 MB padded dtbo.img is not embedded: the A/B device has dtbo_a/dtbo_b and
# the bootloader applies it, and embedding it would eat 8 MB of the 32 MB boot partition.
BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilt/dtbo.img

# Exact Partition Sizes
BOARD_FLASH_BLOCK_SIZE := 131072
BOARD_BOOTIMAGE_PARTITION_SIZE := 33554432
BOARD_DTBOIMG_PARTITION_SIZE := 8388608

# Dynamic / Super Partitions (sdc49)
BOARD_SUPER_PARTITION_SIZE := 6442450944
BOARD_SUPER_PARTITION_GROUPS := main
# Stock super metadata (main_a/main_b groups) reserves 2 MiB for LP metadata
BOARD_MAIN_SIZE := 6440353792
BOARD_MAIN_PARTITION_LIST := system vendor product

# Virtual A/B & Recovery-as-Boot
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS += boot dtbo system vendor product vbmeta vbmeta_system vbmeta_vendor
BOARD_USES_RECOVERY_AS_BOOT := true
TARGET_NO_RECOVERY := true
BOARD_USES_METADATA_PARTITION := true

# File Systems
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
# Prebuilt vendor/MTK ELF blobs are copied with PRODUCT_COPY_FILES (normal for TWRP device trees)
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true

# Required by board_config.mk whenever a vendor/product image type is declared
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_PRODUCT := product
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := f2fs
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4

TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab

# TWRP Display, Touch & Backlight (1080x2400, 480 dpi)
TARGET_SCREEN_WIDTH := 1080
TARGET_SCREEN_HEIGHT := 2400
TW_THEME := portrait_hdpi
RECOVERY_SDCARD_ON_DATA := true
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
# Use the kernel framebuffer stride (line_length) for the display width.
# MT6771 mtkfb pads the stride, so without this the TWRP GUI shows skew lines.
RECOVERY_GRAPHICS_FORCE_USE_LINELENGTH := true
TW_BRIGHTNESS_PATH := "/sys/class/leds/lcd-backlight/brightness"
TW_MAX_BRIGHTNESS := 255
TW_DEFAULT_BRIGHTNESS := 128
TW_NO_SCREEN_BLANK := true
TW_INPUT_BLACKLIST := "hbtp_vm"

# TWRP USB & MTP (musb-hdrc + mtp.gs0 + ffs.adb)
TW_EXCLUDE_DEFAULT_USB_INIT := true
TW_USE_NEW_MINADBD := true
TW_MTP_DEVICE := /dev/mtp_usb

# TWRP Decryption (FBE v2 + Metadata Encryption on Stock A11 Beanpod TEE)
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
TW_USE_FSCRYPT_POLICY := 2
# The boot image base is stock Android 11 (stock kernel, dtb, vendor blobs and
# first-stage ramdisk). These values are the stock A11 defaults. At boot,
# prep_helio30_decrypt.sh reads the installed system/vendor build.prop and sets
# the live version and patch levels before Keymaster starts, so one boot.img
# works with stock Android 11 or any Android GSI (for example Android 13).
PLATFORM_VERSION := 11
PLATFORM_VERSION_LAST_STABLE := $(PLATFORM_VERSION)
PLATFORM_SECURITY_PATCH := 2023-05-05
VENDOR_SECURITY_PATCH := $(PLATFORM_SECURITY_PATCH)

# TWRP Extra Tools
TW_INCLUDE_RESETPROP := true
TW_INCLUDE_LIBRESETPROP := true

# Size reduction: MT6771 LK copies the ramdisk to 0x55000000 and LK itself is
# at 0x56000000 (LK_RAMDISK_MAX_SIZE = 16 MiB). A bigger ramdisk overwrites LK
# and the phone reboots in a loop, so keep optional parts out.
TW_EXCLUDE_TWRPAPP := true
TW_EXCLUDE_PYTHON := true
TW_EXCLUDE_NANO := true
TW_EXCLUDE_BASH := true
TW_EXCLUDE_TZDATA := true
TW_EXCLUDE_LIBXML2 := true
TW_EXCLUDE_ZIP := true
TW_EXCLUDE_LPDUMP := true
TW_EXCLUDE_LPTOOLS := true
TW_INCLUDE_NTFS_3G := false
TW_INCLUDE_FUSE_EXFAT := false
