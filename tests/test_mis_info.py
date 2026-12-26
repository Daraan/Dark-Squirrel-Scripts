import struct
import unittest

from tools import mis_info


def tagfile(chunks):
    """Build a minimal tag file from {name: data} the way DromEd lays it out."""
    body = b""
    toc = []
    off = 0x110
    for name, data in chunks.items():
        header = struct.pack("<12sIII", name.encode(), 1, 0, 0)
        toc.append(struct.pack("<12sII", name.encode(), off, len(data)))
        body += header + data
        off += len(header) + len(data)
    head = struct.pack("<III", off, 0, 1) + b"\0" * 256 + mis_info.MAGIC
    return head + body + struct.pack("<I", len(toc)) + b"".join(toc)


def pstring(text):
    raw = text.encode() + b"\0"
    return struct.pack("<I", len(raw)) + raw


def prop(*recs):
    return b"".join(struct.pack("<iI", o, len(d)) + d for o, d in recs)


def link(lid, src, dst, flavor):
    return struct.pack("<IiiH", lid, src, dst, flavor)


def brush(bid, media, faces, tx=3):
    head = struct.pack("<hhIhbb3f3f3Hh", bid, 1, 1, tx, media, 0, 1, 2, 3, 16, 16, 6, 0, 0, 0, -1)
    head += b"\0" * 23 + bytes([len(faces), 0, 0, 0, 0]) + b"\0" * 4
    if media < 0:
        return head
    return head + b"".join(struct.pack("<hHhHH", t, 0, 16, 0, 0) for t in faces)


class TestMisInfo(unittest.TestCase):
    def test_reads_gamesys_names_and_positions(self):
        blob = tagfile({
            "GAM_FILE": b"dark.gam\0\0\0\0",
            "FILE_TYPE": struct.pack("<I", 0x031900),
            "P$SymName": prop((43, pstring("PlayerStart")), (-7, b"Marker\0")),
            "P$Position": prop((43, struct.pack("<fff", 157.5, 37.5, -1.9) + b"\0" * 10)),
        })
        s = mis_info.summary(blob)
        self.assertEqual(s["gamesys"], "dark.gam")
        self.assertEqual(s["file_type"], 0x031900)
        self.assertEqual(s["names"][43], "PlayerStart")
        self.assertEqual(s["names"][-7], "Marker")
        self.assertAlmostEqual(s["positions"][43][0], 157.5, places=4)

    def test_rejects_non_tag_file(self):
        with self.assertRaises(ValueError):
            mis_info.chunks(b"\0" * 0x200)

    def test_toc_reports_versions(self):
        blob = tagfile({"BRVER": struct.pack("<I", 2)})
        (name, off, size, major, minor), = mis_info.toc(blob)
        self.assertEqual((name, off, size, major, minor), ("BRVER", 0x110, 4, 1, 0))

    def test_archetype_is_the_priority_zero_metaprop_link(self):
        concrete = 1 << 16
        blob = tagfile({
            "L$MetaProp": link((1 << 20) | concrete | 0, 43, -20, 1) + link((1 << 20) | concrete | 1, 43, -99, 1),
            "LD$MetaProp": struct.pack("<I", 4) + struct.pack("<Ii", (1 << 20) | concrete, 0)
            + struct.pack("<Ii", (1 << 20) | concrete | 1, 1024),
            "OBJ_MAP": struct.pack("<ii", -20, 7) + b"Marker\0" + struct.pack("<ii", -99, -1),
        })
        s = mis_info.summary(blob)
        self.assertEqual(s["archetypes"], {43: -20})
        self.assertEqual(s["obj_map"], {-20: "Marker"})

    def test_link_data_size_can_come_from_link_count(self):
        # LD$arSrcDes / LD$Receptro: the header says 2, the records are larger
        data = struct.pack("<I", 2) + struct.pack("<I", 7) + b"x" * 6 + struct.pack("<I", 8) + b"y" * 6
        self.assertEqual(mis_info.link_data(data, 2), {7: b"x" * 6, 8: b"y" * 6})
        self.assertEqual(mis_info.link_data(struct.pack("<I", 4)), {})

    def test_relations_are_32_byte_names(self):
        data = b"MetaProp".ljust(32, b"\0") + b"Contains".ljust(32, b"\0")
        self.assertEqual(mis_info.relations(data), ["MetaProp", "Contains"])

    def test_txlist_paths_use_one_based_tokens(self):
        data = struct.pack("<ii", 2, 2) + b"fam".ljust(16, b"\0") + b"core_1".ljust(16, b"\0")
        data += b"\0\0\0\0" + b"null".ljust(16, b"\0") + b"\1\2\0\0" + b"Blubrik1".ljust(16, b"\0")
        data = struct.pack("<i", len(data) + 4) + data
        self.assertEqual(mis_info.txlist(data), ["null", "fam/core_1/Blubrik1"])

    def test_brushes_skip_faces_of_non_terrain_brushes(self):
        data = brush(1, 1, [3] * 6) + brush(2, -3, []) + brush(3, 0, [3, -1, 3, 3, 3, 3])
        bs = mis_info.brushes(data)
        self.assertEqual([b["id"] for b in bs], [1, 2, 3])
        self.assertEqual([len(b["faces"]) for b in bs], [6, 0, 6])
        self.assertEqual(bs[0]["size"], (16.0, 16.0, 6.0))
        self.assertEqual(mis_info.shape(bs[0]["primal"]), "cube")
        self.assertEqual(mis_info.shape(0x305), "cylinder8")


if __name__ == "__main__":
    unittest.main()
