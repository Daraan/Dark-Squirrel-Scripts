import json
import pathlib
import tempfile
import unittest

from tools import demo_apply, demo_gen as g


def obj(name, **kw):
    o = {"name": name, "archetype": "Marker", "archetype_verified": True, "role": "trap",
         "offset": [1, 2, 3], "scripts": ["DRelayTrap"], "dont_inherit": False,
         "design_note": "DRelayTrapDebug=3", "dml_safe": True}
    o.update(kw)
    return o


def station(objects, links=()):
    return {"id": "99-test", "title": "Synthetic", "slot": 1, "requires": ["00-base"],
            "objects": list(objects), "links": list(links), "steps": []}


class TestStationDml(unittest.TestCase):
    def test_object_link_and_position(self):
        m = station([obj("A"), obj("B", design_note=None)],
                    [{"flavor": "ControlDevice", "from": "A", "to": "B", "data": None}])
        dml = g.render_station(m)
        self.assertTrue(dml.startswith("DML1\n"))
        self.assertIn('Create "Marker" "A"', dml)
        self.assertIn('"Location" 144.8, 30, 2', dml)          # anchor 143.8, 25+3*1, -1 plus offset
        self.assertIn('"" DRelayTrapDebug=3', dml)
        self.assertEqual(dml.count("+ObjProp \"DesignNote\""), 1)  # B has no note
        self.assertIn('+Link "A" "B" "ControlDevice"', dml)
        self.assertNotIn("#script", dml)                        # only 00-base loads squirrel

    def test_unsafe_note_is_reduced_or_left_out(self):
        m = station([obj("R", design_note='X="10F"', dml_safe=False, dml_design_note="X=10F"),
                     obj("N", design_note="X=//&ScriptParams", dml_safe=False)])
        dml = g.render_station(m)
        self.assertIn('"" X=10F', dml)
        self.assertNotIn("//&ScriptParams", dml)
        self.assertIn("NOT in this DML", dml)
        u = g.unsafe_list([m])
        self.assertEqual([(e["name"], e["design_note"], e["in_dml"]) for e in u],
                         [("R", 'X="10F"', "reduced"), ("N", "X=//&ScriptParams", "none")])

    def test_safe_flag_on_unsafe_text_raises(self):
        with self.assertRaises(ValueError):
            g.render_station(station([obj("Bad", design_note="X=a b")]))

    def test_placeholder_archetype_and_unknown_position(self):
        m = station([obj("L", archetype="TODO(light)"), obj("P", offset=None)],
                    [{"flavor": "ScriptParams", "from": "P", "to": "L", "data": None}])
        dml = g.render_station(m)
        self.assertNotIn('Create "TODO', dml)
        self.assertIn("// SKIPPED (object not created): +Link", dml)
        self.assertIn("TODO: position unknown", dml)

    def test_no_scripts_block_when_inheriting(self):
        dml = g.render_station(station([obj("T", archetype="DS_Target", scripts=[], design_note=None)]))
        self.assertNotIn("Scripts", dml)


class TestRepoPackage(unittest.TestCase):
    def test_committed_outputs_are_current_and_ascii(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = pathlib.Path(tmp)
            test = out / "test_demo_stations.nut"
            files = g.generate(out, dstest=test)
            committed = g.SETUPS / "dml"
            for f in files:
                data = f.read_bytes()
                data.decode("ascii")
                ref = (g.REPO / "tools/dstest/tests" / f.name) if f == test else committed / f.name
                # core.autocrlf may check the files out as CRLF
                self.assertEqual(data, ref.read_bytes().replace(b"\r\n", b"\n"), f"{ref} is stale: run tools/demo_gen.py")

    def test_load_all_lists_every_station(self):
        cmd = (g.SETUPS / "cmds" / "load_all.cmd").read_text()
        for m in g.load_manifests():
            self.assertIn("\\" + m["id"] + ".dml", cmd)

    def test_mission_layout(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = pathlib.Path(tmp)
            g.generate(out, template="dsdemo", mission="miss20.mis")
            self.assertTrue((out / "dbmods/miss20.mis/00-base.dml").is_file())
            self.assertTrue((out / "dark.gam.dml").is_file())
            self.assertTrue((out / "apply_unsafe.json").is_file())


class TestApply(unittest.TestCase):
    def test_calls_escape_and_end_with_reload(self):
        c = demo_apply.calls([{"name": "P", "design_note": 'A=\\&B;C="x"'}])
        self.assertIn('Property.SetSimple(o, "DesignNote", "A=\\\\&B;C=\\"x\\"")', c[0][1])
        self.assertIn('Property.Add(o, "DesignNote")', c[0][1])
        self.assertTrue(c[0][1].endswith('(Object.Named("P"))'))
        self.assertEqual(c[-1], ("reload", None))

    def test_dry_run_sends_nothing(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = pathlib.Path(tmp) / "u.json"
            f.write_text(json.dumps([{"name": "P", "design_note": "X=1"}]))
            self.assertEqual(demo_apply.main([str(f)]), 0)


if __name__ == "__main__":
    unittest.main()
