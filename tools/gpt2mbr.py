"""Copy a GPT disk image to a new file and convert its partition table to plain MBR.

Each GPT partition becomes an MBR entry with the given type byte (EFI System -> 0xEF,
anything else -> 0x83). The primary and backup GPT structures are zeroed so nothing
treats the result as GPT. Partition contents are copied byte for byte.

usage: gpt2mbr.py <in.raw> <out.raw>
"""
import os
import shutil
import struct
import sys
import uuid

ESP = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
SECTOR = 512


def read_gpt(f):
    f.seek(SECTOR)
    hdr = f.read(92)
    if hdr[:8] != b"EFI PART":
        sys.exit("input has no GPT header at LBA 1")
    backup_lba = struct.unpack_from("<Q", hdr, 32)[0]
    entries_lba, n, esize = struct.unpack_from("<QII", hdr, 72)
    f.seek(entries_lba * SECTOR)
    table = f.read(n * esize)
    parts = []
    for k in range(n):
        ent = table[k * esize:(k + 1) * esize]
        if not any(ent[:16]):
            continue
        t = str(uuid.UUID(bytes_le=ent[:16]))
        first, last = struct.unpack_from("<QQ", ent, 32)
        parts.append((t, first, last))
    return parts, backup_lba


def mbr_entry(active, ptype, start, count):
    if start > 0xFFFFFFFF or count > 0xFFFFFFFF:
        sys.exit("partition beyond 2 TiB cannot be described in MBR")
    chs = b"\xfe\xff\xff"  # LBA-only addressing, as modern tools write
    return bytes([0x80 if active else 0x00]) + chs + bytes([ptype]) + chs + struct.pack("<II", start, count)


def main(src, dst):
    if os.path.abspath(src) == os.path.abspath(dst):
        sys.exit("output must be a different file")
    with open(src, "rb") as f:
        parts, backup_lba = read_gpt(f)
    if not 1 <= len(parts) <= 4:
        sys.exit(f"need 1-4 partitions for MBR, found {len(parts)}")

    print(f"copying {src} -> {dst}")
    shutil.copyfile(src, dst)
    size = os.path.getsize(dst)

    mbr = bytearray(SECTOR)
    mbr[440:444] = os.urandom(4)  # disk signature
    for i, (t, first, last) in enumerate(parts):
        is_esp = t == ESP
        entry = mbr_entry(is_esp, 0xEF if is_esp else 0x83, first, last - first + 1)
        mbr[446 + 16 * i: 462 + 16 * i] = entry
        print(f"  MBR part {i + 1}: type=0x{entry[4]:02X} active={is_esp} start={first} sectors={last - first + 1}")
    mbr[510:512] = b"\x55\xaa"

    with open(dst, "r+b") as f:
        f.seek(0)
        f.write(mbr)
        # primary GPT: header (LBA 1) + entry array (LBA 2..33)
        f.write(b"\x00" * (33 * SECTOR))
        # backup GPT: entries (32 sectors) before the backup header, and the header
        backup_start = (backup_lba - 32) * SECTOR
        if backup_start + 33 * SECTOR <= size:
            f.seek(backup_start)
            f.write(b"\x00" * (33 * SECTOR))
    print("done")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
