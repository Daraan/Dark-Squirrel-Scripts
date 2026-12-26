"""Read-only summary of a Dark Engine tag file (.mis / .gam / .cow / .sav / .vbr), no DromEd needed.

    python tools/mis_info.py StartingRoom.mis            # gamesys, worldrep, named objects
    python tools/mis_info.py StartingRoom.mis --all      # every concrete object with a position
    python tools/mis_info.py StartingRoom.mis --chunks   # chunk table: name, version, size
    python tools/mis_info.py StartingRoom.mis --brushes  # BRLIST: id, shape, medium, position, size, texture
    python tools/mis_info.py StartingRoom.mis --links    # L$ links per object, archetype names resolved

Use it to find object ids, names, archetypes and coordinates before writing a mission DML.
Formats: docs/research/TAGFILE-FORMAT.md. It never writes the file (tools/tagfile_write.py does).
"""
import struct
import sys

MAGIC = b"\xde\xad\xbe\xef"
HEADER_SIZE = 0x110
CHUNK_HEADER = 24
MEDIA = {-5: "room", -4: "flow", -3: "object", -2: "area", -1: "light", 0: "solid", 1: "air",
         2: "water", 3: "flood", 4: "evaporate", 5: "solid>water", 6: "solid>air",
         7: "air>solid", 8: "water>solid", 9: "blockable"}
BRUSH = struct.Struct("<hhIhbb3f3f3Hh")   # first 44 bytes of a 76-byte BRLIST record
FACE = struct.Struct("<hHhHH")            # tx id, rot, scale, x, y


def toc(blob):
    """[(name, chunk offset, data size, ver_major, ver_minor)] in TOC order."""
    if len(blob) < HEADER_SIZE or blob[0x10C:HEADER_SIZE] != MAGIC:
        raise ValueError("not a Dark Engine tag file")
    at, = struct.unpack_from("<I", blob, 0)
    count, = struct.unpack_from("<I", blob, at)
    out = []
    for i in range(count):
        name, off, size = struct.unpack_from("<12sII", blob, at + 4 + 20 * i)
        major, minor = struct.unpack_from("<II", blob, off + 12)
        out.append((cstr(name), off, size, major, minor))
    return out


def chunks(blob):
    """{name: data} for every chunk; data excludes the 24-byte chunk header."""
    return {n: blob[o + CHUNK_HEADER: o + CHUNK_HEADER + s] for n, o, s, _, _ in toc(blob)}


def records(data):
    """(obj_id, payload) pairs of a P$ property chunk."""
    i = 0
    while i + 8 <= len(data):
        oid, ln = struct.unpack_from("<iI", data, i)
        yield oid, data[i + 8: i + 8 + ln]
        i += 8 + ln


def links(data):
    """(link_id, src, dst, flavor) of an L$ chunk; flavor = 1-based index into Relations."""
    return [struct.unpack_from("<IiiH", data, i) for i in range(0, len(data) - 13, 14)]


def link_data(data, nlinks=None):
    """{link_id: payload} of an LD$ chunk: u32 record data size, then {u32 link_id; data}.

    Pass nlinks (records in the matching L$) for LD$arSrcDes / LD$Receptro, whose header size lies.
    """
    if len(data) <= 4:
        return {}
    size, = struct.unpack_from("<I", data)
    if nlinks:
        size = (len(data) - 4) // nlinks - 4
    return {struct.unpack_from("<I", data, i)[0]: data[i + 4: i + 4 + size]
            for i in range(4, len(data) - 3, 4 + size)}


def names16(data, at, count, width=16):
    return [cstr(data[at + width * i: at + width * (i + 1)]) for i in range(count)]


def relations(data):
    """Relation names; flavor n in L$ records is relations(...)[n - 1]."""
    return names16(data, 0, len(data) // 32, 32)


def obj_map(data):
    """{obj_id: name} from OBJ_MAP: {i32 id; i32 len; char name[len]} (len -1 = no name)."""
    out, i = {}, 0
    while i + 8 <= len(data):
        oid, ln = struct.unpack_from("<ii", data, i)
        i += 8
        if ln >= 0:
            out[oid] = cstr(data[i:i + ln])
            i += ln
    return out


def txlist(data):
    """Texture palette: ['fam/core_1/Blubrik1', ...]; a face's tx id indexes this list."""
    _, count, ntok = struct.unpack_from("<iii", data)
    tokens = names16(data, 12, ntok)
    out = []
    for i in range(count):
        at = 12 + 16 * ntok + 20 * i
        path = [tokens[t - 1] for t in data[at:at + 4] if t]
        out.append("/".join(path + [cstr(data[at + 4:at + 20])]))
    return out


def brushes(data):
    """BRLIST records as dicts; faces only for terrain brushes (media >= 0)."""
    out, i = [], 0
    while i + 76 <= len(data):
        bid, time, primal, tx, media, flags, *v = BRUSH.unpack_from(data, i)
        nfaces = data[i + 67]
        b = {"id": bid, "time": time, "primal": primal, "tx": tx, "media": media, "flags": flags,
             "pos": tuple(v[0:3]), "size": tuple(v[3:6]), "angle": tuple(v[6:9]),
             "nfaces": nfaces, "group": struct.unpack_from("<b", data, i + 71)[0], "faces": []}
        i += 76
        if media >= 0:
            b["faces"] = [FACE.unpack_from(data, i + 10 * f) for f in range(nfaces)]
            i += 10 * nfaces
        out.append(b)
    return out


def cstr(b):
    return b.split(b"\0")[0].decode("latin-1")


def pstr(b):
    """String property payload: u32 length + bytes (seen in P$SymName); falls back to a C string."""
    if len(b) >= 4 and struct.unpack_from("<I", b)[0] == len(b) - 4:
        b = b[4:]
    return cstr(b)


def archetypes(ch):
    """{concrete obj: archetype id}: the L$MetaProp link whose LD$MetaProp priority is 0."""
    lk = links(ch.get("L$MetaProp", b""))
    prio = {k: struct.unpack_from("<i", v)[0] for k, v in link_data(ch.get("LD$MetaProp", b""), len(lk)).items()}
    return {src: dst for lid, src, dst, _ in lk if src > 0 and prio.get(lid) == 0}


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
        "archetypes": archetypes(ch),
        "obj_map": obj_map(ch.get("OBJ_MAP", b"")),
    }


def shape(primal):
    """BRLIST primal id -> readable shape (kc-specs bit layout, special names from ss2map)."""
    sides, kind = primal & 0xFF, primal >> 9
    if kind == 0:
        return {1: "cube", 6: "dodecahedron", 7: "wedge"}.get(sides, f"special{sides}")
    return ["", "cylinder", "pyramid", "cornerpyr"][kind & 3] + str(sides + 3)


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    blob = open(argv[1], "rb").read()
    if "--chunks" in argv:
        for n, o, s, ma, mi in sorted(toc(blob), key=lambda t: t[1]):
            print(f"{o:>9}  {n:<12} v{ma}.{mi:<8} {s:>9}")
        return 0
    ch = chunks(blob)
    if "--brushes" in argv:
        tex = txlist(ch["TXLIST"]) if "TXLIST" in ch else []
        for b in brushes(ch.get("BRLIST", b"")):
            faces = sorted({f[0] for f in b["faces"]})
            print(f"{b['id']:>5} {shape(b['primal']) if b['media'] >= 0 else b['primal']:<10} "
                  f"{MEDIA.get(b['media'], b['media']):<11} pos ({', '.join('%.2f' % x for x in b['pos'])}) "
                  f"size ({', '.join('%.2f' % x for x in b['size'])}) tx {b['tx']} faces "
                  + ",".join(tex[t] if 0 <= t < len(tex) else str(t) for t in faces))
        return 0
    s = summary(blob)
    label = {**s["obj_map"], **s["names"]}
    if "--links" in argv:
        rel = relations(ch.get("Relations", b""))
        for n, data in sorted(ch.items()):
            if n.startswith("L$"):
                for lid, src, dst, fl in links(data):
                    r = rel[fl - 1] if 0 < fl <= len(rel) else fl
                    print(f"{src:>6} {label.get(src, ''):<20} -{r}-> {dst:>6} {label.get(dst, '')}  (link {lid:#x})")
        return 0
    print("gamesys:", s["gamesys"], " file type:", hex(s["file_type"] or 0), " chunks:", len(s["chunks"]))
    print("worldrep:", "WREXT (NewDark)" if "WREXT" in s["chunks"] else
          "WR/WRRGB" if {"WR", "WRRGB"} & s["chunks"].keys() else "none (not portalized)")
    show_all = "--all" in argv
    for o in sorted(set(s["positions"]) | set(s["names"])):
        if o <= 0 or not (show_all or s["names"].get(o)):
            continue
        p = s["positions"].get(o)
        arch = label.get(s["archetypes"].get(o), "")
        print(f"{o:>6}  {s['names'].get(o, ''):<24} {arch:<20} " + ("(%.2f, %.2f, %.2f)" % p if p else "-"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
