"""Byte-exact read-modify-write of Dark Engine tag files, and a box-room brush writer (prototype).

    python tools/tagfile_write.py roundtrip FILE                 # parse + rewrite in memory, compare bytes
    python tools/tagfile_write.py box OUT.vbr                    # one 32x32x12 air brush at the origin
    python tools/tagfile_write.py box OUT.vbr --template T.vbr   # same, other chunks copied from T
    python tools/tagfile_write.py box OUT.mis --template empty.mis
    python tools/tagfile_write.py symname IN OUT OBJ NAME        # set one P$SymName record

Options for box: --size X,Y,Z (full size, default 32,32,12), --pos X,Y,Z, --texture fam/core_1/Blubrik1.
Writes only OUT, never the input. Formats and the DromEd test recipe: docs/research/TAGFILE-FORMAT.md.
"""
import struct
import sys

try:
    from tools import mis_info
except ImportError:  # run as a script: tools/ is on sys.path
    import mis_info

VBR_FILE_TYPE = 0x500      # concrete | briefcase, as DromEd's save_group writes it
CUBE = 1                   # BRLIST primal id of a cube (special shape 1)
AIR = 1


class TagFile:
    """Chunks kept as raw bytes; untouched chunks, names, versions and padding survive verbatim."""

    def __init__(self, blob=None):
        self.header = bytearray(blob[:mis_info.HEADER_SIZE]) if blob else bytearray(
            struct.pack("<III", 0, 0, 1) + b"\0" * 256 + mis_info.MAGIC)
        self.heads, self.datas, self.order, self.toc = {}, {}, [], []
        if not blob:
            return
        offs = {}
        for name, off, size, _, _ in mis_info.toc(blob):
            if name in offs:
                raise ValueError(f"duplicate chunk {name}")
            offs[name] = off
            self.heads[name] = blob[off:off + mis_info.CHUNK_HEADER]
            self.datas[name] = blob[off + mis_info.CHUNK_HEADER: off + mis_info.CHUNK_HEADER + size]
            self.toc.append(name)
        self.order = sorted(self.toc, key=lambda n: offs[n])   # file order differs from TOC order

    def __contains__(self, name):
        return name in self.datas

    def __getitem__(self, name):
        return self.datas[name]

    def __setitem__(self, name, data):
        if name not in self.datas:
            raise KeyError(f"{name}: use add() for a new chunk")
        self.datas[name] = bytes(data)

    def add(self, name, major, minor, data):
        """New chunk at the end of the file and the TOC; name padded with zeros."""
        if name in self.datas:
            raise KeyError(f"{name} exists")
        self.heads[name] = struct.pack("<12sIII", name.encode("latin-1"), major, minor, 0)
        self.datas[name] = bytes(data)
        self.order.append(name)
        self.toc.append(name)

    def to_bytes(self):
        out = bytearray(self.header)
        offs = {}
        for name in self.order:
            offs[name] = len(out)
            out += self.heads[name] + self.datas[name]
        toc_at = len(out)
        out += struct.pack("<I", len(self.toc))
        for name in self.toc:
            out += self.heads[name][:12] + struct.pack("<II", offs[name], len(self.datas[name]))
        struct.pack_into("<I", out, 0, toc_at)
        return bytes(out)


def pack_records(recs):
    """P$ chunk body from (obj_id, payload) pairs."""
    return b"".join(struct.pack("<iI", o, len(d)) + d for o, d in recs)


def pack_string(text):
    """String property payload: u32 length (incl. NUL) + CP1252 bytes + NUL, as in P$SymName."""
    raw = text.encode("cp1252") + b"\0"
    return struct.pack("<I", len(raw)) + raw


def set_prop(tf, chunk, obj, payload):
    """Replace obj's record in a P$ chunk, or append it. The object must already exist (ObjVec)."""
    recs = list(mis_info.records(tf[chunk]))
    if any(o == obj for o, _ in recs):
        recs = [(o, payload if o == obj else d) for o, d in recs]
    else:
        recs.append((obj, payload))
    tf[chunk] = pack_records(recs)


def pack_brush(bid, pos, half, tx, media=AIR, primal=CUBE, group=0, time=1):
    """76-byte BRLIST header + 6 faces (tx id, rot 0, scale 16, offset 0,0). half = half size.

    Byte-identical to DromEd's own axis-aligned air cubes (Startpack, newbridge) except the brush tx.
    """
    head = mis_info.BRUSH.pack(bid, time, primal, tx, media, 0, *pos, *half, 0, 0, 0, -1)  # no face selected
    head += struct.pack("<f", 4.0) + b"\0" * 19 + bytes([6, 0, 0, 0, group & 0xFF]) + b"\0" * 4  # grid 4.0, 6 faces
    return head + mis_info.FACE.pack(tx, 0, 16, 0, 0) * 6


def pack_tilist(nfaces, scale=16):
    """One {i32 align; TiScale x; TiScale y} per terrain face, BRLIST order; TiScale = {i16 frac; i16 int}."""
    return struct.pack("<i", nfaces) + struct.pack("<ihhhh", 0, 0, scale, 0, scale) * nfaces


def pack_txlist(paths):
    """TXLIST from ['null', 'fam/core_1/Blubrik1', ...]; directory tokens are shared, 1-based."""
    tokens, items = [], []
    for p in paths:
        *dirs, name = p.split("/")
        idx = []
        for d in dirs:
            if d not in tokens:
                tokens.append(d)
            idx.append(tokens.index(d) + 1)
        items.append(bytes(idx).ljust(4, b"\0") + name.encode("latin-1").ljust(16, b"\0")[:16])
    body = struct.pack("<ii", len(paths), len(tokens)) + b"".join(
        t.encode("latin-1").ljust(16, b"\0") for t in tokens) + b"".join(items)
    return struct.pack("<i", 4 + len(body)) + body


def empty_objvec(lo=-6144, hi=2048):
    return struct.pack("<ii", lo, hi) + b"\0" * ((hi - lo) // 8)


def pack_family(families, slots=34):
    """FAMILY: u32 slot width 24, u32 slot count 34, names; unused slots read 'NULL' (all samples)."""
    names = (families + ["NULL"] * slots)[:slots]
    return struct.pack("<II", 24, slots) + b"".join(n.encode("latin-1").ljust(24, b"\0") for n in names)


def box(template=None, size=(32, 32, 12), pos=(0, 0, 0), texture="fam/core_1/Blubrik1"):
    """Tag file with one air cube brush; brushes, faces and textures of the template are replaced."""
    tf = TagFile(template)
    if template is not None:
        if "WREXT" in tf or "WR" in tf or "WRRGB" in tf:
            raise ValueError("template is portalized: its worldrep would go stale; use an unbuilt file")
        if any(b["media"] < 0 for b in mis_info.brushes(tf["BRLIST"])):
            raise ValueError("template has room/light/area/object/flow brushes; save it with terrain brushes only")
    group = 1 if template is None or VBR_FILE_TYPE == _file_type(tf) else 0
    chunks = {
        "BRLIST": pack_brush(1, pos, [s / 2 for s in size], 1, group=group),
        "TILIST": pack_tilist(6),
        "TXLIST": pack_txlist(["null", texture]),
    }
    if template is None:
        tf.add("FILE_TYPE", 0, 1, struct.pack("<I", VBR_FILE_TYPE))
        tf.add("GAM_FILE", 0, 1, b"dark.gam".ljust(256, b"\0"))
        tf.add("BRVER", 1, 0, struct.pack("<I", 2))
        tf.add("MBHEAD", 1, 4, struct.pack("<I", 0))
        tf.add("ObjVec", 0, 2, empty_objvec())
        # shortcut: the first two slots copy the newbridge samples ("bluet", "gr"); meaning unverified
        tf.add("FAMILY", 1, 0, pack_family(["bluet", "gr"] + texture.split("/")[1:-1]))
        for name in chunks:
            tf.add(name, 1, 0, b"")
    for name, data in chunks.items():
        tf[name] = data
    if "BRHEAD" in tf and len(tf["BRHEAD"]) >= 108:   # .mis: brush_pos (current brush index) must fit
        head = bytearray(tf["BRHEAD"])
        struct.pack_into("<i", head, 104, 0)
        tf["BRHEAD"] = head
    return tf.to_bytes()


def _file_type(tf):
    return struct.unpack_from("<I", tf["FILE_TYPE"])[0] if "FILE_TYPE" in tf else None


def _vec(text):
    return tuple(float(x) for x in text.split(","))


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    cmd, path = argv[1], argv[2]
    opts = dict(zip(argv[3::2], argv[4::2]))
    if cmd == "roundtrip":
        blob = open(path, "rb").read()
        same = TagFile(blob).to_bytes() == blob
        print(f"{path}: {len(mis_info.toc(blob))} chunks, round trip {'identical' if same else 'DIFFERENT'}")
        return 0 if same else 1
    if cmd == "box":
        tpl = open(opts["--template"], "rb").read() if "--template" in opts else None
        out = box(tpl, _vec(opts.get("--size", "32,32,12")), _vec(opts.get("--pos", "0,0,0")),
                  opts.get("--texture", "fam/core_1/Blubrik1"))
        open(path, "wb").write(out)
        print(f"wrote {path} ({len(out)} bytes)")
        return 0
    if cmd == "symname" and len(argv) == 6:
        tf = TagFile(open(path, "rb").read())
        set_prop(tf, "P$SymName", int(argv[4]), pack_string(argv[5]))
        open(argv[3], "wb").write(tf.to_bytes())
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
