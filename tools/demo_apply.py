#!/usr/bin/env python3
"""Push the Design Notes a DML cannot carry (apply_unsafe.json from tools/demo_gen.py) into a live
DromEd through the MCP bridge, then reload the scripts.

Dry run by default: prints the bridge calls. With --run it sends them (tools/dromed.py).
  python tools/demo_apply.py demos/setups/dml/apply_unsafe.json
  python tools/demo_apply.py demos/setups/dml/apply_unsafe.json --run --root "<DromEd dir>"
In edit mode each request needs `script_test <bridge objid>` (DROMED_MCP_PROTOCOL.md). NOT YET RUN.
"""
import argparse
import json
import pathlib
import sys


def sq_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def calls(entries):
    # Most of these objects have no DesignNote in the DML. VERIFY: whether SetSimple needs the Add.
    out: list = [("eval", '(function (o) { if (!Property.Possessed(o, "DesignNote")) Property.Add(o, "DesignNote"); '
                  f'return Property.SetSimple(o, "DesignNote", {sq_str(e["design_note"])}) }})(Object.Named({sq_str(e["name"])}))')
                 for e in entries]
    out.append(("reload", None))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description="Apply DML-unsafe Design Notes via the DromEd bridge.")
    ap.add_argument("file", type=pathlib.Path, help="apply_unsafe.json")
    ap.add_argument("--run", action="store_true", help="send the calls (default: dry run)")
    ap.add_argument("--root", help="DromEd install dir (where monolog.txt lives); needed with --run")
    a = ap.parse_args(argv)
    todo = calls(json.loads(a.file.read_text(encoding="utf-8")))
    if not a.run:
        for op, arg in todo:
            print(op, arg or "")
        return 0
    if not a.root:
        ap.error("--run needs --root")
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
    from tools.dromed import Dromed
    d = Dromed(a.root)
    failed = 0
    for op, arg in todo:
        r = d.call(op, arg)
        ok = r.get("status") == "ok"
        failed += not ok
        print(op, r.get("status"), r.get("detail", ""), arg or "")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
