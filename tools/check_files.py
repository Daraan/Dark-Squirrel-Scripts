#!/usr/bin/env python3
"""Post-edit sanity check for the .nut files. Run it after ANY edit.

It catches the two failure modes that have actually happened here (behaviour
is tested separately by tools/dstest/):

1. **Encoding damage.** Every .nut is UTF-8 (`DScript Core.nut` was Latin-1 until
   2026-12-24). A file that no longer decodes as UTF-8, or that contains U+FFFD
   from a wrong-encoding round trip, fails. Bytes the engine must see raw (the
   CP1252 `§` = 0xA7 operator in `DCheckString`) are written as `\xA7` escapes.
2. **Structural damage.** Deleting a debug `print()` that was the entire body of
   a loop or an `if` silently re-parents the next statement. Reported as a
   changed bracket balance versus a git baseline.

It does NOT check Squirrel syntax - a balanced-but-wrong edit still needs
`script_reload` in DromEd.

Usage
-----
    python3 tools/check_files.py                  # census of every .nut in the root
    python3 tools/check_files.py --base HEAD      # uncommitted edits: diff brackets vs last commit
    python3 tools/check_files.py --base HEAD~1    # the commit you just made
    python3 tools/check_files.py --base 40a9e0a "DScript Core.nut"
"""

import argparse
import collections
import glob
import subprocess
import sys

def brackets(data):
    return (
        data.count(b"{") - data.count(b"}"),
        data.count(b"(") - data.count(b")"),
        data.count(b"[") - data.count(b"]"),
    )


def census(data):
    return dict(collections.Counter(c for c in data if c > 127))


def show(path, data, base=None):
    problems = []
    try:
        text = data.decode("utf-8")
        enc = "utf-8"
        if "�" in text:
            problems.append("%d U+FFFD replacement char(s) - this file was decoded as the wrong encoding and rewritten" % text.count("�"))
    except UnicodeDecodeError:
        enc = "latin-1"
        problems.append("not valid UTF-8 - save it as UTF-8; write raw engine bytes as \\xNN escapes")

    high = census(data)

    crlf, lf = data.count(b"\r\n"), data.count(b"\n")
    endings = "LF" if not crlf else ("CRLF" if crlf == lf else "MIXED %d CRLF / %d LF" % (crlf, lf))

    bal = brackets(data)
    note = ""
    if base:
        try:
            old = subprocess.run(["git", "show", "%s:%s" % (base, path)], capture_output=True, check=True).stdout
        except subprocess.CalledProcessError:
            note = "  (not in %s)" % base
        else:
            oldbal = brackets(old)
            if oldbal != bal:
                problems.append("bracket balance changed vs %s: {}()[] %r -> %r - an edit probably removed or orphaned a block" % (base, oldbal, bal))
            else:
                note = "  brackets match %s" % base

    status = "FAIL" if problems else "ok"
    print("%-28s %-8s %-5s high=%-18s %s%s" % (path, enc, endings, high or "-", status, note))
    for p in problems:
        print("      !! %s" % p)
    return not problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="*", help="default: every .nut in the repo root")
    ap.add_argument("--base", help="git ref to compare bracket balance against, e.g. HEAD~1")
    args = ap.parse_args()

    files = args.files or sorted(glob.glob("*.nut"))
    ok = True
    for path in files:
        ok &= show(path, open(path, "rb").read(), args.base)
    if not ok:
        print("\nAt least one file failed. Do not commit; restore from git and redo the edit.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
