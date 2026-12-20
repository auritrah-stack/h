$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)
$(call inherit-product, vendor/twrp/config/common.mk)
$(call inherit-product, device/symphony/helio_30/device.mk)

PRODUCT_DEVICE := helio_30
PRODUCT_NAME := twrp_helio_30
PRODUCT_BRAND := Symphony
PRODUCT_MODEL := helio 30
PRODUCT_MANUFACTURER := Symphony

PRODUCT_GMS_CLIENTID_BASE := android-symphony
