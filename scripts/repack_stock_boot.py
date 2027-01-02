#!/usr/bin/env python3
"""Repack the TWRP ramdisk into the stock Helio 30 boot image layout.

The stock boot.img header (first 2048 bytes), the stock kernel and the stock
DTB are kept byte-for-byte, apart from ramdisk_size and the section ID digest.
The ramdisk section changes, so ramdisk_size in the header is updated to the
new gzip ramdisk size, and the header id field is recomputed over the new
sections with the same SHA-1 algorithm that mkbootimg uses. Every other header
field (addresses, cmdline, os_version, dtb_size, ...) stays as in stock.

The output image is padded with zeros to the stock boot_a partition size
(33554432 bytes), like the original firmware boot.img.

The MT6771 LK bootloader copies the ramdisk to 0x55000000 and LK itself runs
at 0x56000000. LK_RAMDISK_MAX_SIZE is therefore 16 MiB (0x1000000). A larger
ramdisk overwrites LK and the phone reboots in a loop. Optional files are
pruned when needed so the gzip ramdisk always fits that window.
"""

import argparse
import base64
import gzip
import hashlib
import os
import struct
import sys
import zlib

PAGE_SIZE = 2048
BOOT_PART_SIZE = 33554432
# MT6771 memory_layout.h: LK_RAMDISK_BASE 0x55000000, LK_RAMDISK_MAX_SIZE 16 MiB.
LK_RAMDISK_MAX_SIZE = 0x1000000

# Stock Symphony Helio 30 firmware boot.img values (from fw/stock/boot.img).
STOCK_HEADER_SHA256 = "40c1ef201c539dda0e434802948e43258a10e92ceb08c0133223afd7bd4adb27"
# zlib-compressed first 2048 bytes of the stock boot.img header.
STOCK_HEADER_Z = (
    "eNpz9HMJ8vd0USyfN5uBgYHDwePjfiDNEMqAACEMHAwMTEBGKSODGAMaSMrPL8kvKLE1Mwk21jE28jPSMTPxM1JIKs3MSSlLLMp"
    "MzCuxLS1OLWIYBcMSqDycyhXHG3zbmnFT4E9G64ufFmXbj4bKKBgFowAd1LAB65BtjJA6ZRQMCgAAuWofkA=="
)
STOCK_KERNEL_SHA256 = "d282ee407470ae84a2f4316476ac125d31429df6157ea4366c7af7305c032014"
STOCK_DTB_SHA256 = "2e86ecc8e017d5e6e2b4a91b3569a5ce4239f2e0b3a1475361dc1571e492358d"
STOCK_KERNEL_SIZE = 10198647
STOCK_DTB_SIZE = 112245
STOCK_HEADER_FIELDS = {
    "kernel_addr": 0x40080000,
    "ramdisk_addr": 0x55000000,
    "second_size": 0,
    "second_addr": 0,
    "tags_addr": 0x54000000,
    "pagesize": PAGE_SIZE,
    "header_version": 2,
    "os_version": 369099125,  # Android 11, security patch 2023-05
    "recovery_dtbo_size": 0,
    "dtb_addr": 0x54000000,
}
STOCK_CMDLINE = b"bootopt=64S3,32N2,64N2 buildvariant=user"

# First-stage files that are copied from the stock boot.img. The fstab keeps
# every stock line except product: product has the nofail flag added because
# product_a is deleted on this phone and a missing product partition must not
# stop a normal boot from reaching Android.
STOCK_FIRST_STAGE_SHA256 = {
    "first_stage_ramdisk/fstab.mt6771": "0cbb16bc1991b89f4fe0ba96c0dc1862335785e3ce989ef1b05612c87a49ef96",
    "first_stage_ramdisk/avb/q-gsi.avbpubkey": "07b37325316fd483765d474aafcaca908b4de4773e16ed87aed415c15f71fb98",
    "first_stage_ramdisk/avb/r-gsi.avbpubkey": "4706b8d2ffd46c5759d9431b8bf95f5c0544f4f6c87bbe35ff591325eb1783f5",
    "first_stage_ramdisk/avb/s-gsi.avbpubkey": "ec60e13d92331e2c2d5d1372a5d7f2131861dc602815fd87c0637d14790b4538",
}
STOCK_E2FSCK_SHA256 = "04194d0fb36447434be6e3eb0f43b2e539a79c9392939f178def38bfed5d843e"
STOCK_E2FSCK_PATH = "first_stage_ramdisk/system/bin/e2fsck"


def align(n, page=PAGE_SIZE):
    return (n + page - 1) // page * page


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def compute_boot_id(kernel, ramdisk, second, recovery_dtbo, dtb):
    """Return the 32-byte boot header v2 id field (SHA-1, zero padded).

    mkbootimg hashes each section followed by its 32-bit little-endian size:
    kernel, ramdisk, second, recovery_dtbo, dtb. The first 20 bytes hold the
    SHA-1 digest and the remaining 12 bytes are zero.
    """
    digest = hashlib.sha1()
    for section in (kernel, ramdisk, second, recovery_dtbo, dtb):
        digest.update(section)
        digest.update(struct.pack("<I", len(section)))
    return digest.digest() + b"\x00" * 12


def die(msg):
    print("ERROR: " + msg, file=sys.stderr)
    raise SystemExit(1)


def parse_boot_header(data):
    if len(data) < PAGE_SIZE or data[:8] != b"ANDROID!":
        die("not an Android boot image")
    vals = struct.unpack("<10I", data[8:48])
    hdr = {
        "kernel_size": vals[0],
        "kernel_addr": vals[1],
        "ramdisk_size": vals[2],
        "ramdisk_addr": vals[3],
        "second_size": vals[4],
        "second_addr": vals[5],
        "tags_addr": vals[6],
        "pagesize": vals[7],
        "header_version": vals[8],
        "os_version": vals[9],
    }
    hdr["name"] = data[48:64].rstrip(b"\0")
    hdr["cmdline"] = data[64:64 + 512].rstrip(b"\0")
    hdr["id"] = data[576:608]
    hdr["extra_cmdline"] = data[608:608 + 1024].rstrip(b"\0")
    hdr["recovery_dtbo_size"] = struct.unpack("<I", data[1632:1636])[0]
    hdr["dtb_size"] = struct.unpack("<I", data[1648:1652])[0]
    hdr["dtb_addr"] = struct.unpack("<Q", data[1652:1660])[0]
    return hdr


def extract_sections(data, hdr):
    page = hdr["pagesize"]
    if page != PAGE_SIZE or hdr["header_version"] != 2:
        die("unexpected boot header page size or version")
    k_off = page
    r_off = k_off + align(hdr["kernel_size"], page)
    s_off = r_off + align(hdr["ramdisk_size"], page)
    d_off = s_off + align(hdr["second_size"], page)
    kernel = data[k_off:k_off + hdr["kernel_size"]]
    ramdisk = data[r_off:r_off + hdr["ramdisk_size"]]
    dtb = data[d_off:d_off + hdr["dtb_size"]]
    return kernel, ramdisk, dtb


def cpio_entries(raw):
    """Yield (name, data) from newc cpio archive(s)."""
    off = 0
    while off + 110 <= len(raw):
        if raw[off:off + 6] not in (b"070701", b"070702"):
            if off == len(raw):
                return
            die("bad cpio magic at offset %d" % off)
        fields = [int(raw[off + 6 + i * 8:off + 6 + (i + 1) * 8], 16) for i in range(13)]
        namesize = fields[11]
        filesize = fields[6]
        name = raw[off + 110:off + 110 + namesize - 1].decode("utf-8", "replace")
        hdr_end = align(off + 110 + namesize, 4)
        fstart = hdr_end
        fend = fstart + filesize
        if fend > len(raw):
            die("truncated cpio entry " + name)
        yield name, raw[fstart:fend]
        off = align(fend, 4)
        if name == "TRAILER!!!":
            if off >= len(raw):
                return
            if raw[off:off + 6] not in (b"070701", b"070702"):
                return


def elf_needed(data):
    """Return DT_NEEDED names from a little-endian ELF64 file, or None."""
    if len(data) < 64 or data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        return None
    e_phoff = struct.unpack_from("<Q", data, 32)[0]
    e_phentsize = struct.unpack_from("<H", data, 54)[0]
    e_phnum = struct.unpack_from("<H", data, 56)[0]
    loads = []
    dynamic = None
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        if off + e_phentsize > len(data):
            return None
        p_type = struct.unpack_from("<I", data, off)[0]
        p_offset, p_vaddr, _paddr, p_filesz, _memsz, _align = struct.unpack_from("<QQQQQQ", data, off + 8)
        if p_type == 1:
            loads.append((p_vaddr, p_offset, p_filesz))
        elif p_type == 2:
            dynamic = (p_offset, p_filesz)
    if not dynamic:
        return []
    strtab = None
    strsz = 0
    needed = []
    doff, dsize = dynamic
    for pos in range(doff, min(doff + dsize, len(data)) - 15, 16):
        tag, val = struct.unpack_from("<QQ", data, pos)
        if tag == 0:
            break
        if tag == 1:
            needed.append(val)
        elif tag == 5:
            strtab = val
        elif tag == 10:
            strsz = val
    if strtab is None:
        return []
    stroff = None
    for vaddr, poff, fsz in loads:
        if vaddr <= strtab < vaddr + fsz:
            stroff = poff + (strtab - vaddr)
            break
    if stroff is None:
        return []
    end = len(data) if strsz == 0 else min(len(data), stroff + strsz)
    names = []
    for val in needed:
        start = stroff + val
        if start >= end:
            continue
        stop = data.find(b"\0", start, end)
        if stop < 0:
            stop = end
        names.append(data[start:stop].decode("utf-8", "replace"))
    return names


def check_elf_dependencies(entries):
    """Fail if a recovery/vendor ELF file needs a library missing from the ramdisk."""
    lib_names = set()
    for name in entries:
        if name.endswith(".so") and any(name.startswith(p) for p in
                                        ("system/lib64/", "vendor/lib64/", "system/lib/", "vendor/lib/")):
            lib_names.add(name.rsplit("/", 1)[-1])
    missing = {}
    checked = 0
    for name, data in entries.items():
        if not name.startswith(("system/bin/", "vendor/bin/", "system/lib64/", "vendor/lib64/")):
            continue
        needed = elf_needed(data)
        if needed is None:
            continue
        checked += 1
        miss = [lib for lib in needed if lib not in lib_names]
        if miss:
            missing[name] = miss
    if missing:
        for name, miss in sorted(missing.items()):
            print("ERROR: %s needs missing libraries: %s" % (name, ", ".join(miss)), file=sys.stderr)
        die("ramdisk has ELF files with missing shared libraries")
    print("ramdisk ELF dependency check OK: %d ELF files, 0 missing libraries" % checked)


def check_ramdisk(ramdisk):
    if ramdisk[:2] != b"\x1f\x8b":
        die("new ramdisk is not gzip compressed")
    try:
        raw = gzip.decompress(ramdisk)
    except Exception as e:
        die("cannot decompress ramdisk: %s" % e)
    if raw[:6] not in (b"070701", b"070702"):
        die("decompressed ramdisk is not a newc cpio archive")
    entries = {}
    for name, data in cpio_entries(raw):
        clean = name[2:] if name.startswith("./") else name
        entries[clean] = data
    for name, expected in STOCK_FIRST_STAGE_SHA256.items():
        if name not in entries:
            die("stock first-stage file missing from ramdisk: " + name)
        actual = sha256(entries[name])
        if actual != expected:
            die("stock first-stage file changed in ramdisk: %s (%s != %s)" % (name, actual, expected))
        print("ramdisk stock file OK: %s (%s)" % (name, actual[:16]))
    if STOCK_E2FSCK_PATH not in entries or not entries[STOCK_E2FSCK_PATH]:
        die("first-stage e2fsck missing from ramdisk")
    e2_hash = sha256(entries[STOCK_E2FSCK_PATH])
    if e2_hash == STOCK_E2FSCK_SHA256:
        print("ramdisk stock file OK: %s (%s)" % (STOCK_E2FSCK_PATH, e2_hash[:16]))
    else:
        print("NOTE: %s comes from the TWRP build (%d bytes, sha256 %s); stock sha256 is %s" % (
            STOCK_E2FSCK_PATH, len(entries[STOCK_E2FSCK_PATH]), e2_hash[:16], STOCK_E2FSCK_SHA256[:16]))
    for marker in (b"prep_helio30_decrypt.sh", b"twrp.decrypt.props_ready", b"ro.build.version.release=11"):
        if marker not in raw:
            die("ramdisk marker missing: " + marker.decode())
        print("ramdisk marker OK: " + marker.decode())
    for extra in ("system/etc/mke2fs.conf", "vendor/bin/teei_daemon",
                  "vendor/thh/ta/c09c9c5daa504b78b0e46eda61556c3a.ta",
                  "vendor/thh/ta/c1882f2d885e4e13a8c8e2622461b2fa.ta",
                  "system/bin/init", "system/bin/recovery", "system/bin/adbd",
                  "system/bin/prep_helio30_decrypt.sh", "system/bin/helio30_bootlog.sh",
                  "system/etc/init/helio30.rc",
                  "system/lib64/hw/android.hardware.boot@1.0-impl-1.1-mtkimpl.so",
                  "vendor/bin/hw/android.hardware.keymaster@4.0-service.beanpod",
                  "vendor/bin/hw/android.hardware.gatekeeper@1.0-service",
                  "vendor/lib64/libTEECommon.so", "vendor/lib64/hw/kmsetkey.beanpod.so"):
        if extra not in entries or not entries[extra]:
            die("required ramdisk file missing: " + extra)
        print("ramdisk file OK: %s (%d bytes)" % (extra, len(entries[extra])))
    if entries.get("init") != b"/system/bin/init":
        die("ramdisk /init is not the /system/bin/init symlink")
    fstab = entries["first_stage_ramdisk/fstab.mt6771"].decode("utf-8", "replace")
    product_lines = [line for line in fstab.splitlines() if line.startswith("product ")]
    if len(product_lines) != 1 or "nofail" not in product_lines[0].split()[4].split(","):
        die("first-stage product entry must have the nofail flag for deleted product_a")
    print("ramdisk first-stage product nofail OK")
    check_elf_dependencies(entries)
    # Shared libraries that recovery, adbd, MTP and decryption load at startup.
    # They must never be pruned or removed from the ramdisk.
    for lib in ("system/lib64/libasyncio.so", "system/lib64/libfusesideload.so",
                "system/lib64/libservices.so", "system/lib64/libsoftkeymasterdevice.so",
                "system/lib64/libgatekeeper.so"):
        if lib not in entries or not entries[lib]:
            die("required TWRP library missing from ramdisk: " + lib)
        print("ramdisk library OK: " + lib)
    print("ramdisk: gzip %d bytes, cpio %d bytes, %d entries" % (len(ramdisk), len(raw), len(entries)))


# Optional files that are not needed to boot TWRP. They are removed only if the
# gzip ramdisk is larger than the MT6771 LK 16 MiB ramdisk window.
PRUNE_TIER1 = {
    "system/bin/bash",
    "system/bin/bash_twrp-timestamp",
    "system/lib64/libncurses.so",
    "system/lib64/libxml2.so",
    "system/lib64/libclang_rt.ubsan_standalone-aarch64-android.so",
    "system/usr/share/zoneinfo/tzdata",
    "system/usr/share/zoneinfo/tzdata_twrp-timestamp",
    "system/bin/zip",
    "system/bin/ziptool",
    "system/bin/unzip",
    "system/bin/zipinfo",
    "system/bin/magiskboot",
    "ramdisk-files.txt",
    "ramdisk-files.sha256sum",
}
PRUNE_TIER2 = {
    "system/bin/exfat-fuse",
    "system/bin/mkexfatfs",
    "system/bin/fsck.exfat",
    "system/bin/fatlabel",
    "system/bin/fsck.fat",
    "system/bin/mkfs.fat",
    "system/lib64/libexfat_twrp.so",
    "system/bin/sgdisk",
    "system/bin/avbctl",
    "system/bin/resize2fs",
    "system/bin/tune2fs",
    "system/bin/e2fsdroid",
    "system/bin/vold_prepare_subdirs",
    "system/bin/watchdogd",
    "system/bin/dump_image",
    "system/bin/flash_image",
    "system/bin/erase_image",
    "system/bin/bu",
    "system/bin/simg2img",
    "system/bin/ozip_decrypt",
    "system/bin/keystore_cli_v2",
    "system/lib64/libnetd_client.so",
    "system/lib64/libutilscallstack.so",
    "system/lib64/libext2_profile.so",
    "system/lib64/libdiskconfig.so",
    "system/lib64/libcppbor.so",
}


def prune_match(name, tier):
    clean = name[2:] if name.startswith("./") else name
    if tier == 1:
        if clean in PRUNE_TIER1:
            return True
        if clean.startswith("twres/languages/") and clean != "twres/languages/en.xml":
            return True
    else:
        if clean in PRUNE_TIER2:
            return True
        base = clean.rsplit("/", 1)[-1]
        if "vibrator" in base:
            return True
    return False


def prune_cpio(raw, tier):
    """Remove matching entries from a newc cpio archive, keeping raw headers."""
    out = []
    removed = 0
    off = 0
    while off + 110 <= len(raw):
        if raw[off:off + 6] not in (b"070701", b"070702"):
            if off == len(raw):
                break
            die("bad cpio magic at offset %d" % off)
        start = off
        fields = [int(raw[off + 6 + i * 8:off + 6 + (i + 1) * 8], 16) for i in range(13)]
        namesize = fields[11]
        filesize = fields[6]
        name = raw[off + 110:off + 110 + namesize - 1].decode("utf-8", "replace")
        hdr_end = align(off + 110 + namesize, 4)
        end = align(hdr_end + filesize, 4)
        if end > len(raw):
            die("truncated cpio entry " + name)
        off = end
        if name != "TRAILER!!!" and prune_match(name, tier):
            removed += 1
            continue
        out.append(raw[start:end])
        if name == "TRAILER!!!":
            break
    return b"".join(out), removed


def fit_ramdisk(ramdisk):
    def report():
        if len(ramdisk) <= LK_RAMDISK_MAX_SIZE:
            print("ramdisk size OK for MT6771 LK: %d <= %d bytes" % (len(ramdisk), LK_RAMDISK_MAX_SIZE))
        else:
            print("WARNING: ramdisk is %d bytes; MT6771 LK limit is %d bytes; pruning optional files" % (
                len(ramdisk), LK_RAMDISK_MAX_SIZE))

    report()
    for tier in (1, 2):
        if len(ramdisk) <= LK_RAMDISK_MAX_SIZE:
            break
        raw = gzip.decompress(ramdisk)
        new_raw, removed = prune_cpio(raw, tier)
        ramdisk = gzip.compress(new_raw, 9, mtime=0)
        print("prune tier %d: removed %d entries; ramdisk now %d bytes" % (tier, removed, len(ramdisk)))
    if len(ramdisk) > LK_RAMDISK_MAX_SIZE:
        die("ramdisk is %d bytes, larger than MT6771 LK limit %d bytes even after pruning" % (
            len(ramdisk), LK_RAMDISK_MAX_SIZE))
    report()
    return ramdisk


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--device-dir", required=True, help="device tree root (contains prebuilt/)")
    ap.add_argument("--built-boot", required=True, help="boot.img built by mka bootimage")
    ap.add_argument("--out", required=True, help="output repacked boot.img")
    args = ap.parse_args()

    pre = os.path.join(args.device_dir, "prebuilt")
    stock_header = zlib.decompress(base64.b64decode(STOCK_HEADER_Z))
    kernel = open(os.path.join(pre, "kernel"), "rb").read()
    dtb = open(os.path.join(pre, "dtb.img"), "rb").read()

    if len(stock_header) != PAGE_SIZE:
        die("embedded stock header must be exactly %d bytes" % PAGE_SIZE)
    if sha256(stock_header) != STOCK_HEADER_SHA256:
        die("embedded stock header does not match the stock boot.img header")
    if sha256(kernel) != STOCK_KERNEL_SHA256 or len(kernel) != STOCK_KERNEL_SIZE:
        die("prebuilt kernel does not match the stock boot.img kernel")
    if sha256(dtb) != STOCK_DTB_SHA256 or len(dtb) != STOCK_DTB_SIZE:
        die("prebuilt dtb.img does not match the stock boot.img dtb")

    stock_hdr = parse_boot_header(stock_header)
    for key, value in STOCK_HEADER_FIELDS.items():
        if stock_hdr[key] != value:
            die("stock header %s = %r, expected %r" % (key, stock_hdr[key], value))
    if stock_hdr["cmdline"] != STOCK_CMDLINE or stock_hdr["name"] != b"" or stock_hdr["extra_cmdline"] != b"":
        die("stock header name/cmdline/extra_cmdline mismatch")
    print("stock header OK: sha256 %s" % STOCK_HEADER_SHA256)
    print("stock kernel OK: %d bytes, sha256 %s" % (len(kernel), STOCK_KERNEL_SHA256))
    print("stock dtb OK: %d bytes, sha256 %s" % (len(dtb), STOCK_DTB_SHA256))

    built = open(args.built_boot, "rb").read()
    built_hdr = parse_boot_header(built)
    built_kernel, ramdisk, built_dtb = extract_sections(built, built_hdr)
    if sha256(built_kernel) != STOCK_KERNEL_SHA256:
        die("built boot.img kernel differs from the stock kernel")
    if sha256(built_dtb) != STOCK_DTB_SHA256:
        die("built boot.img dtb differs from the stock dtb")
    print("TWRP build sanity OK: kernel and dtb are the stock ones")
    check_ramdisk(ramdisk)
    ramdisk = fit_ramdisk(ramdisk)
    # Check the ramdisk again after a possible prune, so stock first-stage files
    # and decrypt markers are still present in the final image.
    check_ramdisk(ramdisk)

    if len(ramdisk) == 0:
        die("empty ramdisk")
    new_header = bytearray(stock_header)
    # Only ramdisk_size and the section ID change in the header. The stock
    # bytes for every other field (including second_addr) stay untouched.
    struct.pack_into("<I", new_header, 16, len(ramdisk))
    expected_id = compute_boot_id(kernel, ramdisk, b"", b"", dtb)
    new_header[576:608] = expected_id

    kernel_off = PAGE_SIZE
    ramdisk_off = kernel_off + align(len(kernel))
    dtb_off = ramdisk_off + align(len(ramdisk))
    total = dtb_off + align(len(dtb))
    if total > BOOT_PART_SIZE:
        die("repacked boot image is too large: %d > %d" % (total, BOOT_PART_SIZE))

    out = bytearray(BOOT_PART_SIZE)
    out[0:PAGE_SIZE] = new_header
    out[kernel_off:kernel_off + len(kernel)] = kernel
    out[ramdisk_off:ramdisk_off + len(ramdisk)] = ramdisk
    out[dtb_off:dtb_off + len(dtb)] = dtb
    with open(args.out, "wb") as f:
        f.write(out)

    # Verification of the written image.
    final = open(args.out, "rb").read()
    if len(final) != BOOT_PART_SIZE:
        die("output size %d != stock partition size %d" % (len(final), BOOT_PART_SIZE))
    final_hdr = parse_boot_header(final)
    header_diff = [i for i in range(PAGE_SIZE) if final[i] != stock_header[i]]
    if any(not ((16 <= i < 20) or (576 <= i < 608)) for i in header_diff):
        die("header changed outside ramdisk_size and id: %r" % header_diff[:20])
    if final_hdr["ramdisk_size"] != len(ramdisk):
        die("ramdisk_size not updated")
    for key in STOCK_HEADER_FIELDS:
        if key == "dtb_addr":
            continue
        if final_hdr[key] != stock_hdr[key]:
            die("header field %s changed" % key)
    if final_hdr["dtb_addr"] != stock_hdr["dtb_addr"] or final_hdr["dtb_size"] != stock_hdr["dtb_size"]:
        die("dtb header fields changed")
    if final_hdr["id"] != expected_id:
        die("boot header id is not updated for the new ramdisk")
    fk_off = PAGE_SIZE
    fr_off = fk_off + align(final_hdr["kernel_size"])
    fd_off = fr_off + align(final_hdr["ramdisk_size"])
    if final[fk_off:fk_off + len(kernel)] != kernel:
        die("final kernel section differs from stock kernel")
    if final[fr_off:fr_off + len(ramdisk)] != ramdisk:
        die("final ramdisk section differs from TWRP ramdisk")
    if final[fd_off:fd_off + len(dtb)] != dtb:
        die("final dtb section differs from stock dtb")
    if any(final[dtb_off + len(dtb):]):
        die("non-zero bytes in trailing padding")
    if any(final[fk_off + len(kernel):fr_off]):
        die("non-zero kernel padding")
    if len(ramdisk) > LK_RAMDISK_MAX_SIZE:
        die("ramdisk %d > MT6771 LK limit %d" % (len(ramdisk), LK_RAMDISK_MAX_SIZE))
    print("repack OK: stock header bytes changed only at offsets %r (ramdisk_size, id)" % header_diff)
    print("LK limit OK: ramdisk %d <= %d bytes" % (len(ramdisk), LK_RAMDISK_MAX_SIZE))
    print("layout: kernel %d..%d, ramdisk %d..%d, dtb %d..%d, image %d bytes" % (
        kernel_off, kernel_off + len(kernel),
        ramdisk_off, ramdisk_off + len(ramdisk),
        dtb_off, dtb_off + len(dtb), len(final)))
    print("output sha256: %s" % sha256(final))


if __name__ == "__main__":
    main()
