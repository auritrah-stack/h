#
# Copyright (C) 2026 The Android Open Source Project
#
# SPDX-License-Identifier: Apache-2.0
#

$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)
$(call inherit-product, vendor/omni/config/common.mk)
$(call inherit-product, device/symphony/helio_30/device.mk)

PRODUCT_DEVICE := helio_30
PRODUCT_NAME := omni_helio_30
PRODUCT_BRAND := Symphony
PRODUCT_MODEL := Helio 30
PRODUCT_MANUFACTURER := symphony
