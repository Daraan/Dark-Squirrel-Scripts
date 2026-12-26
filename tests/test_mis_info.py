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


class TestMisInfo(unittest.TestCase):
    def test_reads_gamesys_names_and_positions(self):
        blob = tagfile({
            "GAM_FILE": b"dark.gam\0\0\0\0",
            "FILE_TYPE": struct.pack("<I", 0x031900),
            "P$SymName": prop((43, pstring("PlayerStart")), (-7, b"Marker\0")),
            "P$Position": prop((43, struct.pack("<fff", 157.5, 37.5, -1.9) + b"\0" * 20)),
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


if __name__ == "__main__":
    unittest.main()
