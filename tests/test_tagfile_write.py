import struct
import unittest

from tests.test_mis_info import brush, prop, pstring, tagfile
from tools import mis_info, tagfile_write as tw


def scrambled():
    """Tag file whose TOC order differs from file order and whose names carry junk after the NUL."""
    blob = bytearray(tagfile({"P$SymName": prop((5, pstring("Lever"))), "L$arSrc": b"", "BRVER": b"\2\0\0\0"}))
    toc_at, = struct.unpack_from("<I", blob, 0)
    entries = [blob[toc_at + 4 + 20 * i: toc_at + 24 + 20 * i] for i in range(3)]
    blob[toc_at + 4:] = b"".join(reversed(entries))
    junk = b"L$arSrc\0\x05\x00\x00\x00"
    for at in (blob.index(b"L$arSrc\0"), blob.rindex(b"L$arSrc\0")):
        blob[at:at + 12] = junk
    return bytes(blob)


class TestTagFileWrite(unittest.TestCase):
    def test_round_trip_is_byte_exact(self):
        blob = scrambled()
        self.assertNotEqual([t[0] for t in mis_info.toc(blob)], ["P$SymName", "L$arSrc", "BRVER"])
        self.assertEqual(tw.TagFile(blob).to_bytes(), blob)

    def test_set_prop_changes_only_that_chunk(self):
        blob = scrambled()
        tf = tw.TagFile(blob)
        tw.set_prop(tf, "P$SymName", 5, tw.pack_string("Hebel\xe4"))
        tw.set_prop(tf, "P$SymName", 6, tw.pack_string("New"))
        out = tf.to_bytes()
        names = mis_info.summary(out)["names"]
        self.assertEqual(names, {5: "Hebel\xe4", 6: "New"})
        a, b = mis_info.chunks(blob), mis_info.chunks(out)
        self.assertEqual([k for k in a if a[k] != b[k]], ["P$SymName"])
        self.assertIn(b"L$arSrc\0\x05", out)  # raw name bytes kept
        self.assertEqual(tw.TagFile(out).to_bytes(), out)

    def test_pack_string_matches_symname_layout(self):
        self.assertEqual(tw.pack_string("Default Room"), struct.pack("<I", 13) + b"Default Room\0")

    def test_txlist_and_tilist_round_trip(self):
        paths = ["null", "fam/core_1/Blubrik1", "fam/core_1/Cement", "fam/WATERHW/Water1"]
        self.assertEqual(mis_info.txlist(tw.pack_txlist(paths)), paths)
        self.assertEqual(tw.pack_tilist(2), struct.pack("<i", 2) + bytes.fromhex("00000000 0000 1000 0000 1000") * 2)

    def test_pack_brush_is_read_back(self):
        b, = mis_info.brushes(tw.pack_brush(1, (0, 0, 0), (16, 16, 6), 1))
        self.assertEqual((b["media"], b["primal"], b["nfaces"], b["size"]), (1, 1, 6, (16.0, 16.0, 6.0)))
        self.assertEqual({f[0] for f in b["faces"]}, {1})

    def test_box_from_scratch(self):
        out = tw.box()
        ch = mis_info.chunks(out)
        self.assertEqual(struct.unpack_from("<I", ch["FILE_TYPE"])[0], 0x500)
        b, = mis_info.brushes(ch["BRLIST"])
        self.assertEqual(b["size"], (16.0, 16.0, 6.0))  # BRLIST size is the half size
        self.assertEqual(struct.unpack_from("<i", ch["TILIST"])[0], 6)  # one TILIST entry per face
        self.assertEqual(mis_info.txlist(ch["TXLIST"])[b["tx"]], "fam/core_1/Blubrik1")
        self.assertEqual(tw.TagFile(out).to_bytes(), out)

    def test_box_keeps_template_chunks(self):
        brhead = bytearray(124)
        struct.pack_into("<i", brhead, 104, 41)   # brush_pos of a 42-brush mission
        tpl = tagfile({"FILE_TYPE": struct.pack("<I", 0x31900), "BRLIST": brush(9, 0, [2] * 6),
                       "TILIST": tw.pack_tilist(6), "TXLIST": tw.pack_txlist(["null"]), "OTHER": b"keep",
                       "BRHEAD": bytes(brhead)})
        ch = mis_info.chunks(tw.box(tpl, (8, 8, 8), (1, 2, 3)))
        self.assertEqual(ch["OTHER"], b"keep")
        self.assertEqual(struct.unpack_from("<i", ch["BRHEAD"], 104)[0], 0)
        b, = mis_info.brushes(ch["BRLIST"])
        self.assertEqual((b["pos"], b["group"]), ((1.0, 2.0, 3.0), 0))

    def test_box_refuses_built_or_object_templates(self):
        built = tagfile({"BRLIST": b"", "TILIST": b"", "TXLIST": b"", "WREXT": b""})
        with self.assertRaises(ValueError):
            tw.box(built)
        objects = tagfile({"BRLIST": brush(1, -3, []), "TILIST": b"", "TXLIST": b""})
        with self.assertRaises(ValueError):
            tw.box(objects)


if __name__ == "__main__":
    unittest.main()
