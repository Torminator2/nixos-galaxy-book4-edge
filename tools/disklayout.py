"""Print the MBR and GPT layout of a disk image or ISO (read-only)."""
import struct
import sys
import uuid

GPT_TYPES = {
    "c12a7328-f81f-11d2-ba4b-00a0c93ec93b": "EFI System",
    "b921b045-1df0-41c3-af44-4c6f280d3fae": "Linux root (arm64)",
    "0fc63daf-8483-4772-8e79-3d69d8477de4": "Linux data",
    "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7": "Microsoft basic data",
    "21686148-6449-6e6f-744e-656564454649": "BIOS boot",
}


def main(path):
    with open(path, "rb") as f:
        head = f.read(64 * 1024)
        f.seek(0, 2)
        size = f.tell()
    print(f"file: {path}\nsize: {size} bytes ({size / 2**30:.2f} GiB)")
    print(f"MBR signature: {head[510]:02X}{head[511]:02X}")
    print(f"MBR boot code present: {any(head[:440])}")
    for i in range(4):
        e = head[446 + 16 * i: 462 + 16 * i]
        boot, ptype = e[0], e[4]
        start, count = struct.unpack_from("<II", e, 8)
        if ptype:
            print(f"  MBR part {i + 1}: type=0x{ptype:02X} boot=0x{boot:02X} "
                  f"start={start} sectors={count} ({count * 512 / 2**20:.1f} MiB)")
    for sector in (512, 2048, 4096):
        hdr = head[sector: sector + 92]
        if hdr[:8] != b"EFI PART":
            continue
        (rev, hsize, _crc, _r, cur, backup, first, last) = struct.unpack_from("<IIIIQQQQ", hdr, 8)
        disk_guid = uuid.UUID(bytes_le=hdr[56:72])
        entries_lba, n, esize = struct.unpack_from("<QII", hdr, 72)
        print(f"GPT header at byte {sector} (sector size {sector}): cur={cur} backup={backup} "
              f"usable={first}-{last} entries@LBA{entries_lba} n={n} esize={esize} disk={disk_guid}")
        base = entries_lba * sector
        with open(path, "rb") as f:
            f.seek(base)
            table = f.read(n * esize)
        for k in range(n):
            ent = table[k * esize:(k + 1) * esize]
            if not any(ent[:16]):
                continue
            t = str(uuid.UUID(bytes_le=ent[:16]))
            s, e_, attrs = struct.unpack_from("<QQQ", ent, 32)
            name = ent[56:128].decode("utf-16-le").rstrip("\x00")
            print(f"  GPT part {k + 1}: {GPT_TYPES.get(t, t)} LBA {s}-{e_} "
                  f"({(e_ - s + 1) * sector / 2**20:.1f} MiB) attrs=0x{attrs:X} name={name!r}")
    # ISO9660 primary volume descriptor / El Torito
    with open(path, "rb") as f:
        f.seek(16 * 2048)
        vd = f.read(2048 * 4)
    for i in range(4):
        d = vd[i * 2048:(i + 1) * 2048]
        if d[1:6] == b"CD001":
            kind = {0: "boot record", 1: "primary", 255: "terminator"}.get(d[0], d[0])
            extra = ""
            if d[0] == 0:
                extra = " system=" + d[7:39].decode("ascii", "replace").strip("\x00 ")
            if d[0] == 1:
                extra = " label=" + d[40:72].decode("ascii", "replace").strip()
            print(f"ISO9660 descriptor {i}: {kind}{extra}")


if __name__ == "__main__":
    for p in sys.argv[1:]:
        main(p)
        print()
