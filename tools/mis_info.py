"""Read-only summary of a Dark Engine tag file (.mis / .gam / .sav), no DromEd needed.

    python tools/mis_info.py StartingRoom.mis            # chunks, gamesys, named objects
    python tools/mis_info.py StartingRoom.mis --all      # every concrete object with a position

Use it to find object ids, names and coordinates before writing a mission DML.
Layout (header, TOC, 24-byte chunk header, P$ records {i32 obj; u32 len; data}) as in
docs/research/DEMO-MISSIONS.md section 2.1. It never writes the file.
"""
import struct
import sys

MAGIC = b"\xde\xad\xbe\xef"


def chunks(blob):
    """{name: data} for every chunk; data excludes the 24-byte chunk header."""
    if len(blob) < 0x110 or blob[0x10C:0x110] != MAGIC:
        raise ValueError("not a Dark Engine tag file")
    toc, = struct.unpack_from("<I", blob, 0)
    count, = struct.unpack_from("<I", blob, toc)
    out = {}
    for i in range(count):
        name, off, size = struct.unpack_from("<12sII", blob, toc + 4 + 20 * i)
        out[name.split(b"\0")[0].decode("latin-1")] = blob[off + 24: off + 24 + size]
    return out


def records(data):
    """(obj_id, payload) pairs of a P$ property chunk."""
    i = 0
    while i + 8 <= len(data):
        oid, ln = struct.unpack_from("<iI", data, i)
        yield oid, data[i + 8: i + 8 + ln]
        i += 8 + ln


def cstr(b):
    return b.split(b"\0")[0].decode("latin-1")


def pstr(b):
    """String property payload: u32 length + bytes (seen in P$SymName); falls back to a C string."""
    if len(b) >= 4 and struct.unpack_from("<I", b)[0] == len(b) - 4:
        b = b[4:]
    return cstr(b)


def summary(blob):
    ch = chunks(blob)
    names = {o: pstr(d) for o, d in records(ch.get("P$SymName", b""))}
    pos = {o: struct.unpack_from("<fff", d) for o, d in records(ch.get("P$Position", b"")) if len(d) >= 12}
    return {
        "gamesys": cstr(ch["GAM_FILE"]) if "GAM_FILE" in ch else None,
        "file_type": struct.unpack_from("<I", ch["FILE_TYPE"])[0] if "FILE_TYPE" in ch else None,
        "chunks": {k: len(v) for k, v in ch.items()},
        "names": names,
        "positions": pos,
    }


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    s = summary(open(argv[1], "rb").read())
    print("gamesys:", s["gamesys"], " file type:", hex(s["file_type"] or 0), " chunks:", len(s["chunks"]))
    print("worldrep:", "WREXT (NewDark)" if "WREXT" in s["chunks"] else
          "WR/WRRGB" if {"WR", "WRRGB"} & s["chunks"].keys() else "none (not portalized)")
    show_all = "--all" in argv
    for o in sorted(set(s["positions"]) | set(s["names"])):
        if o <= 0 or not (show_all or s["names"].get(o)):
            continue
        p = s["positions"].get(o)
        print(f"{o:>6}  {s['names'].get(o, ''):<24} " + ("(%.2f, %.2f, %.2f)" % p if p else "-"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
