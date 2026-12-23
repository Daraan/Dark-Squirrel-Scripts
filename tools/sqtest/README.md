# sqtest — offline harness for `dfile` / `dblob` / `dCSV`

The pure-Squirrel half of `DScript File&Blob.nut` depends only on the Squirrel stdlib, so it can be
exercised with a stock interpreter and no engine mock. For anything touching engine behaviour use
`tools/dstest/` instead.

```bash
bash tools/sqtest/build_sq.sh     # once: clones and builds stock Squirrel v3.2 (needs git, make, g++)
bash tools/sqtest/run.sh          # runs every tools/sqtest/test_*.nut
cd tools/sqtest && ./build/sq bench.nut
```

`stubs.nut` defines the engine globals (`SqRootScript`, `DRelayTrap`, `Quest`, `Engine`, `Debug`, …)
that the file's game-related classes need at load time — Squirrel resolves `extends` when the class
statement executes, so every base class must exist even though no test instantiates them.

- **This is not `squirrel.osm`.** It validates algorithm logic — byte handling, search results,
  string building — and nothing about message dispatch or the services.
- **`sq` exits 0 even on an uncaught Squirrel error**, so `run.sh` greps each test's
  `RESULT: 0 failures` line. A test that crashes early prints no `RESULT:` and counts as a failure.

Byte-level facts this harness established: `blob[i]` and `readn('b')` are **unsigned** 0..255, while
`readn('c')` and `string[i]` are **signed** -128..127 — mixing them was a real bug (T-105). Native
`string.find` is NUL-truncating and ignores a negative start. `array(256, fill)` is one native call,
so a 256-entry skip table is cheap.
