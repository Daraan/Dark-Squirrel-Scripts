# Lane C — string IO (`DScript File&Blob.nut`): proposed doc text

Branch `lane/string-io`, based on `375fee2`. This file holds the text proposed for the tracked docs;
the lane did not edit `OPEN_TASKS.md`, `KNOWN_ISSUES.md` or `CHANGES_AND_VERIFICATION.md` itself.
Bench numbers: `tools/dstest/BENCH.md`, section "String IO".

## Commits

| Commit | What |
|---|---|
| `d4c9ac3` | bench: `tools/dstest/bench_fileio.nut`; the mock's `FindFileInPath` resolves into `::gMockFileDir` when set |
| `cc3fb25` | test: `tools/dstest/tests/test_dscript_fileop.nut` pins `>` end to end |
| `fac41ba` | perf: native value reads on a warm `dblob`; T-103 fix |
| `b30657c` | perf: `dblob.open` caches each file by full path (T-150) |
| `8510eaf` | perf: `_joinBytes` byte→char table, 16-byte leaves (~1.3x) |
| `a334efc` | fix: T-151, `getParam2` drops a trailing CR |
| `831e8d9` | docs: BENCH.md after-table |
| `371c81d` | fix: T-157, `dblob.open` on an empty file |
| `aed7244` | docs: this file |
| `34cf543` | review fix: out-of-range `find` start misses cold and warm alike; native miss leaves the pointer at EOS |
| `1ea2ebf` | review fix: `open()` drops a truncated file's cache entry; a read failure gives `null` |
| `0bb76c5` | review fix: the shared `open()` string is built from the pristine bytes |

## OPEN_TASKS.md — new rows

| ID | P | Where | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-150 | P2 | perf: `DScript File&Blob.nut` `dblob.open`; caller `DScript Core.nut:1338` | Every `>` evaluation re-opened, re-read and re-scanned its file. The offset-key form (`>p>f>key>OffsetKey`) also built a full string per evaluation and discarded it. 32 KB file: 2.7 ms (key at end) to 8.9 ms (offset key) per evaluation | `open()` caches the bytes and, once a second evaluation builds it, the string form per full path. Every call gets its own `dblob` over a copy, so a caller's mutation cannot reach the cache. Validated by file length on every open. Now ~10–25 µs per evaluation at 1–32 KB | ☑ `b30657c` (+ `fac41ba` native reads), pending DromEd |
| T-151 | P2 | `DScript File&Blob.nut` `dfile.getParam2` | The `>` line form (`>p>f>key>#0>1,0`) read up to `\n` and kept the `\r` of a CRLF file, so `7\r` never parsed as a number | Drop one trailing `\r` from the value, native and byte-loop path alike | ☑ `a334efc`, pending DromEd. May be harness-only if `squirrel.osm` opens files in text mode |
| T-152 | P3 | `DScript File&Blob.nut` `dfile.getParam2` | With `start` past EOS, the blob `seek` fails silently and the read starts one byte after the key's first character, giving a garbage value | Return `def` when the seek would pass EOS | ☐ (the new fast path falls back to the old loop, so behaviour is unchanged) |
| T-153 | P3 | `DScript File&Blob.nut` `dCSV.createCSVMatrix`, `case 108 - 255:` / `109 - 255` / `124 - 255` | The labels evaluate to -147 / -146 / -131, outside `readn('c')`'s range -128..127, so the `„“”` → `"` normalisation never runs | CP1252 bytes are -124 (`„`), -109 (`“`), -108 (`”`). UTF-8 quotes are 3 bytes and not handled at all | ☐ |
| T-154 | P3 | `DScript File&Blob.nut` `getParamsWithPrefix` (persistence, `cDSaveHandler`) | Same trailing-`\r` issue as T-151, if `dump_tagblocks_vals` writes CRLF | Check the dump's line endings in DromEd first; then drop a trailing `\r` like T-151 | ☐ |
| T-155 | P3 | perf: `DScript Core.nut:1312` (`>` operator) | `Engine.FindFileInPath` plus a fresh `string()` on every evaluation (the existing `// TODO cache location`) | See "Optional Core change" below | ☐ |
| T-156 | P3 | `DScript File&Blob.nut` `dfile._tostring` / `toblob` / `todblob` | They build `dblob(file)`, whose constructor closes the stream it reads, so `print(aDfile)` or `aDfile.toblob()` kills the `dfile` | Read via `readblob` and keep the `dfile`'s stream open | ☐ |
| T-157 | P3 | `DScript File&Blob.nut` `dblob.open` | `readblob(0)` throws "no data left to read". Before the cache the throw was swallowed into `null`, and Core's `>` then called `getParam` on `null` — a script error on an empty file | An empty (or truncated-to-empty) file gives an empty `dblob`, so `>` yields `null` | ☑ `371c81d`, pending DromEd |

## OPEN_TASKS.md — changed row

- **T-103:** status → ☑ `fac41ba`, pending DromEd. `getParam` now tests
  `typeof valid == "integer"`, and the separator search compares `!= null`, so a separator at
  index 0 is a hit. Test: `tools/sqtest/test_param.nut` ("separator at index 0"), red before the
  fix.

## KNOWN_ISSUES.md — new entry

> **`>` file operator: a same-length edit shows only after the scripts reload.** Files read by
> `>` are cached until the OSM reloads its scripts: on `script_reload`, on every return from game
> mode to the editor, and on every mission load (`DOC/squirrel_script/ReadMe.txt`). Inside one
> game-mode session, an edit that changes the file's length is picked up on the next evaluation;
> an edit that keeps the length (for example `5` → `7`) is only seen after the next reload.
> *(Reload points taken from the ReadMe; unverified in DromEd.)*

Also: drop T-103 from the open list once its status changes.

## CHANGES_AND_VERIFICATION.md — DromEd recipes

**T-150 `>` file cache.** Put `strings/test.txt` in the FM with the line `Key "v"`. Give a
marker `DRelayTrap` and a Design Note parameter read through `>`, e.g.
`DRelayTrapOnTarget=>strings/>test.txt>Key` (any parameter that reads `>` works). Fire it 100
times (`script_test` or a button). Expect the same value every time and no errors in
`monolog.txt`. Then, without `script_reload`, edit the file so its length changes: the new value
shows on the next fire. Edit it again keeping the length: the old value shows until
`script_reload` or the next return to the editor. Truncate the file to 0 bytes, fire (absent),
then refill it at the original cached length: the refill shows at once.

**Out-of-range `#offset`.** Read `>strings/>test.txt>Key>#9999` three times in a row. Expect the
parameter absent every time; before `34cf543` the first evaluation returned the value.

**T-151 CRLF line form.** Save `strings/test.txt` with Windows line endings containing
`Num: 7`. Read it with `>strings/>test.txt>Num:>#0>1,0` (e.g. as a `Count` or `Delay` value) and
print it with `[ScriptName]Debug=1`. Expect the integer `7`, not the string `"7\r"`.

**T-157 empty file.** Make `strings/empty.txt` with zero bytes and read
`>strings/>empty.txt>Key`. Expect the parameter to resolve as absent (`null`) and no script error
in `monolog.txt`.

**T-103.** Not reachable through `>` in normal use: it needs a key that starts with the
separator. Covered by sqtest only.

## Optional Core change (T-155)

Not needed for any of the above. In the `>` branch of `DCheckString` (`DScript Core.nut`
around `:1311–1338`), cache the resolved path per file name instead of calling
`Engine.FindFileInPath` every time:

```squirrel
// before the FindFileInPath block
if (!("_fileLoc" in ::DScript))
	::DScript._fileLoc <- {}
local sref = null
if (divide[2] in ::DScript._fileLoc)
	sref = ::DScript._fileLoc[divide[2]]
else {
	local found = ::string()
	if (!::Engine.FindFileInPath("install_path", divide[2], found))
		return ::DScript._FormatForReturn(null, returnInArray)	// T-67; misses are not cached
	sref = found.tostring()
	::DScript._fileLoc[divide[2]] <- sref
}
// ... ::dblob.open(sref) unchanged
```

Edit with `tools/dsedit.py` (Core is Latin-1). It saves one engine path search per evaluation. A
file moved during a session is then found only after `script_reload`, which is the same policy as
T-150.

## Unverified — nothing ran in DromEd

- Whether `squirrel.osm`'s `file(…, "r")` is Windows text mode. If it is, CRLF arrives as LF:
  T-151 is then harness-only (the fix is harmless), and T-154 does not exist.
- That the class-static `dblob._openCache` is dropped on every OSM reload (`script_reload`,
  return to the editor, mission load — which includes loading a savegame), as the ReadMe says.
  It is only a cache: the worst case is a stale same-length edit, never a wrong type.
- `open()` returning `null` on a `readblob` failure has no test: the harness cannot make a read
  fail after a successful open.
- The real cost of `open` + `len()` per evaluation and of the one-off string build on a file's
  second evaluation, inside `squirrel.osm`.
- Squirrel version differences: the new code uses only constructs the file already used (static
  members, arrays, `blob.readblob`, `string.find`/`slice`).
