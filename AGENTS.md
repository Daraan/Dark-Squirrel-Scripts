# Agent instructions

Read [`CLAUDE.md`](CLAUDE.md) — it is the single agent guide for this repo (file map, architecture,
gotchas, how to test). The one rule that has destroyed data here: `DScript Core.nut` is Latin-1;
edit it only with `tools/dsedit.py` or `tools/latin1_patch.py`, never with a UTF-8 text editor tool.
