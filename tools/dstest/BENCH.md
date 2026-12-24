# dstest bench baseline

ROADMAP 2.1. Measure-only baseline for the per-message cost of the DScript core.
Re-run after any change to the hot path and compare against this.

```bash
bash tools/dstest/run_tests.sh bench.nut
```

- **Date:** 2026-12-23, commit `bb24237` + this bench (DScript code identical to `5004c93`).
- **Machine:** WSL2 Ubuntu 24.04 on an Intel Core Ultra 7 258V laptop; `sq` = Squirrel 3.2
  (tag `v3.2`, built by `get_sq.sh`).
- **Method:** [`bench.nut`](bench.nut) sends N = 10 000 `TurnOn` messages per scenario
  (`World.Send` + `World.Pump`), timed with `clock()` (CPU time). It then wraps
  `userparams`, `DGetParam`, `DGetParamRaw` and `DCheckString` on the script classes at runtime
  and counts calls over 100 more messages. Counts include recursive `DCheckString` calls.
  "effects/msg" = `DoOn`/`DoOff` calls or messages that reached the relay target.

## After lane I — hot path T-145..T-148 (`lane/hot-path`)

2026-12-24, same machine. The bench gained `IsDataSet`/`GetData` columns and two rows (`4788d2b`):
a `DBaseTrap` subclass with no Design Note, and a per-frame repeat (`Delay=1F`) driven through
`FrameUpdate` the way `DScriptHandler.OnDoUpdates` does it (one call per row "message").

This session's machine speed swung ~2x between runs, so the timings below are **interleaved A/B**:
5 rounds, each running the `1deb189` core, the P-1 commit `d01cb99` and the P-5 commit `9707a8a`
back to back; medians with min–max. A second 8-round A/B of `d01cb99` vs `9707a8a` gave the same
picture. **Compare later optimisations against the last column, A/B in one session.**

| Scenario | `1deb189` µs | `d01cb99` (P-3+P-2+P-1) µs | `9707a8a` (+P-5) µs | `userparams` | `DGetParam` | `DGetParamRaw` | `DCheckString` | `IsDataSet` | `GetData` |
|---|---|---|---|---:|---:|---:|---:|---:|---:|
| `DBaseTrap` subclass, typical DN | 22.5 (21.3–27.2) | 25.2 (20.6–30.3) | 22.4 (19.0–24.4) | 2 | 10 | 3 | 13 | 4 → **0** | 1 |
| `DRelayTrap`, typical DN | 73.7 (69.4–84.1) | 75.0 (69.6–110.9) | 85.8 (74.9–131.5) | 3 | 14 | 6 | 18 | 4 → **0** | 1 |
| `DRelayTrap`, no Design Note | 31.0 (28.6–33.9) | 24.7 (19.7–29.6) | 24.7 (17.9–49.6) | 3 → **2** | 12 → **2** | 6 → **0** | 12 → **4** | 4 → **0** | 0 |
| `DBaseTrap` subclass, no Design Note | 14.5 (11.6–16.8) | 10.1 (8.4–17.4) | 11.2 (10.5–18.1) | 2 | 8 → **2** | 3 → **0** | 8 → **2** | 4 → **0** | 0 |
| per-frame repeat, `FrameUpdate` | 1.5 (1.1–1.8) | 0.4 (0.3–0.8) | 0.5 (0.4–1.7) | 1 | 0 | 0 | 0 | 1 → **0** | 1 → **0** |
| `DCheckString` plain string (`bench_fileio.nut`) | 0.6 (0.5–1.3) | 0.5 (0.5–2.3) | 0.2 (0.2–0.4) | | | | | | |

- **Base against final, paired.** A third run, 10 interleaved rounds of `1deb189` against the
  final core (`d906679`), on an even noisier machine. Median of the per-round ratio new/base:
  `DBaseTrap` typical 0.83, `DRelayTrap` typical 0.69, `DBaseTrap` no DN 0.62, `DRelayTrap` no DN
  0.62, per-frame 0.32. Single rounds ranged from 0.3 to 1.9, so read the keyed rows as "not
  slower", not as a measured gain.
- **T-145 (P-3, keyless fast path):** the no-DN rows lose 10 of 12 `DGetParam` lookups and get
  ~20–25 % faster in the 5-round table. The typical-DN rows have keys, so their lookup counts do not
  change. They pay up to five `DIsKeyless` memo hits per message, and were not slower in either A/B.
  The `DRelayTrap` typical median in the last column is one noisy run; the 8-round A/B of
  `d01cb99` against `9707a8a` gave 86.0 against 85.8.
- **T-146 (P-2, slot mask):** `IsDataSet` 4 → 0 per message on every row. Under `sq` the mock's
  `IsDataSet` is a table lookup, so the gain hides in the noise; in the engine each is a call into
  the data service.
- **T-147 (P-1):** the per-frame row loses its two engine calls per frame, 1.5 → 0.4 µs.
- **T-148 (P-5):** plain `DCheckString` 0.6 → 0.2 µs. Call counts do not change (the early return
  is inside the call); the message rows do not move beyond the noise.
- **Not done:** P-4, the parse cache (T-149, deferred — see `docs/lanes/hot-path.md`). What is left
  on the typical-DN rows is lookups of absent keys in a Design Note that has *some* keys, and the
  re-evaluation of `+`/`&`/`@` strings.

## After T-142 — DPrint debug-flag memo + guarded stage prints (`lane/core-followups`)

Same machine and method, 2026-12-24. This session's machine ran ~30 % faster than the table
below, so compare against the "before" column measured in the same session (`b00c449`, no
DScript change yet), not against the older table. **Compare later optimisations against the
last column.**

| Scenario | before µs/msg (3 runs) | memo only `cd34c6f` (3 runs) | memo + guards `325f943` (5 runs) | `userparams` | `DGetParam` | `DGetParamRaw` | `DCheckString` | effects/msg |
|---|---|---|---|---:|---:|---:|---:|---:|
| `DBaseTrap` subclass, typical DN | 61.8 / 65.2 / 59.0 | 51.0 / 52.5 / 52.4 | 46.6 / 48.1 / 44.2 / 46.1 / 44.6 | 6 → **2** | 10 | 7 → **3** | 13 | 1 |
| `DRelayTrap`, typical DN | 175.4 / 186.6 / 162.8 | 146.9 / 151.5 / 157.8 | 148.5 / 148.2 / 153.0 / 152.6 / 151.7 | 8 → **3** | 14 | 11 → **6** | 18 | 4 |
| `DRelayTrap`, no Design Note | 70.2 / 81.2 / 71.4 | 63.7 / 67.6 / 68.3 | 57.4 / 62.0 / 61.1 / 63.5 / 63.5 | 7 → **3** | 12 | 10 → **6** | 12 | 1 |

- The call counts are the firm result: `DPrint` no longer reaches `userparams()` at all after
  its first call per instance and script name. The remaining calls are hot-path items 2 and 3.
- Memo: ~15 % on the `DBaseTrap` row, ~10–15 % on the relay rows — beyond the noise.
- Guards (`if (DPrint()) DPrint("Stage …" + …)` at Stage 1/2/4A/5): another ~10 % on the
  `DBaseTrap` row. On the relay rows the gain is inside the noise.
- The memo rests on `userparams()` being fixed for an instance's lifetime, as the API reference
  states. Confirm in DromEd with `DPerformanceTest` (ROADMAP 2.3).

## Current baseline — after the T-29 fix (commit `39386f5`, 3 runs)

Same machine and method. The relay now applies every `+` entry, so its effects and
`DCheckString` count went up — a behaviour change, not a regression. **Compare optimisations
against this table.**

| Scenario | µs/msg run 1 / 2 / 3 | `userparams` | `DGetParam` | `DGetParamRaw` | `DCheckString` | effects/msg |
|---|---|---:|---:|---:|---:|---:|
| `DBaseTrap` subclass, typical DN | 97.4 / 85.9 / 87.8 | 6 | 10 | 7 | 13 | 1 |
| `DRelayTrap`, typical DN | 281.9 / 248.1 / 266.3 | 8 | 14 | 11 | 18 | 4 |
| `DRelayTrap`, no Design Note | 113.2 / 104.1 / 106.2 | 7 | 12 | 10 | 12 | 1 |

## First baseline — before the T-29 fix (3 runs)

µs per message:

| Scenario | run 1 | run 2 | run 3 |
|---|---:|---:|---:|
| mock dispatch only (`BenchNoop`, no DScript) | 10.8 | 9.7 | 11.1 |
| `DBaseTrap` subclass, typical DN | 63.0 | 82.1 | 54.1 |
| `DRelayTrap`, typical DN | 156.3 | 154.5 | 119.2 |
| `DRelayTrap`, no Design Note | 97.0 | 94.4 | 79.9 |

Calls per message (identical in all 3 runs):

| Scenario | `userparams` | `DGetParam` | `DGetParamRaw` | `DCheckString` | effects/msg |
|---|---:|---:|---:|---:|---:|
| `DBaseTrap` subclass, typical DN | 6 | 10 | 7 | 12 | 1 |
| `DRelayTrap`, typical DN | 8 | 14 | 11 | 16 | 1 |
| `DRelayTrap`, no Design Note | 7 | 12 | 10 | 12 | 1 |

Design Notes used:

- `BenchTrap` (a `DBaseTrap` subclass): `BenchTrapOn="+FrobWorldEnd+TurnOn+[message]";BenchTrapCount=1000000;BenchTrapCountOnly=1;BenchTrapExclusiveMessage=0`
- `DRelayTrap`: `DRelayTrapTOn="+TurnOn+BenchPing";DRelayTrapOnTarget="+&ControlDevice+@BenchTarget";DRelayTrapCount=1000000;DRelayTrapPostMessage=1`
- `DRelayTrap` with no Design Note, one `ControlDevice` link.

Reading the numbers:

- Timings vary ±25 % between runs on this laptop. Trust differences well beyond that.
  The call counts are deterministic, so they are the metric to compare.
- `sq` is a proxy for `squirrel.osm`. Confirm any accepted optimisation in DromEd with
  `DPerformanceTest` (ROADMAP 2.3).
- The relay effect count is 1, not 2, because of T-29: `+` drops the first entry, so only
  `BenchPing` to `@BenchTarget` is sent. Once T-29 is fixed the relay row will show more
  `DCheckString` calls and effects. That is a behaviour change, not a regression.

## Hot-path candidates (from the call sites, ROADMAP 2.2)

The call sites were traced with `getstackinfos` in a throwaway variant of `bench.nut`.

1. **Done — T-142, see the section at the top.** **`DPrint` looks up its debug flag on every call, even with debug off.** In the base path
   `DPrint` runs 4–5 times per message (Stage 1/2/4A/5 …). Each call runs
   `DGetParamRaw(_script+"Debug")` without a DN, which calls `userparams()`
   (`DScript Core.nut:1583`). That is 4 of the 6 `userparams` and 4 of the 7 `DGetParamRaw`
   per message on the DBaseTrap row, and 5 of 8 / 5 of 11 on the relay row. The callers also
   build their message strings before `DPrint` decides not to print.
2. **Partly done — T-145 (keyless Design Notes), see the lane I section.** **Absent parameters and eagerly built defaults still go through `DCheckString`.** With no
   Design Note at all, a `DRelayTrap` makes 12 `DGetParam` → 12 `DCheckString` calls per
   message. They resolve defaults:
   - `DBaseFunction:1858/1869` call `DGetParam` twice each. The inner
     `DGetParam("DefOn"/"DefOff", …, this)` runs on every message, even when the DN sets `On`.
   - `DCheckParameters` reads `FailChance` twice (`:1985`, `:2019`), plus `Delay`, `Count`
     and `CountOnly`.
   - `DRelayMessages:2194` evaluates three nested `DGetParamRaw` defaults eagerly.

   This matches ROADMAP 2.2 items 1 and 3: parse each DN value once and skip
   `DCheckString` for plain defaults. The ranking above is by call count, and a count is not
   time. The strongest timing signal: the relay with a typical DN costs 40–60 µs/msg more than
   with no DN in every run, for only 4 extra `DCheckString` calls. Those calls re-evaluate the
   `+`/`&`/`@` operator strings, which is ROADMAP 2.2 item 1. Part of that gap is the mock's
   link and archetype scans for `&`/`@`.
3. **`userparams()` and `Copies` lookups that ignore the DN already in hand.**
   - `RepeatForCopies:1668` calls `DGetParam(name+"Copies", false, userparams())` on every
     message.
   - `DRelayMessages:2200` calls `DGetParam(_script+"PostMessage", true)` without a DN, so it
     costs one more `userparams()` (`:1547`).
   - `DBaseFunction` already receives `DN`. Passing it down, together with item 1, would bring
     `userparams` to 1 per message (ROADMAP 2.2 item 2).

   The mock caches the parsed DN like the engine does, so here the cost is the call and the
   lookup, not a re-parse.

## String IO — `>` operator, `dfile` / `dblob` / `dCSV`

```bash
bash tools/dstest/run_tests.sh bench_fileio.nut
```

- **Method:** [`bench_fileio.nut`](bench_fileio.nut) writes parameter files of 1, 8 and 32 KB
  (`Key0001 "value 1"` lines, `LastKey` at the end) to `/tmp` and times `DCheckString` on `>`
  strings, plus `dblob`/`dCSV` calls directly. The mock's `FindFileInPath` resolves into that
  directory when `::gMockFileDir` is set. "opens/eval" counts `::file()` calls.
- **Caveats:** same machine as above, `clock()` CPU time, ±25 % between runs. Fixtures sit in
  `/tmp` because `/mnt/c` (WSL 9P) makes a file open ~5x dearer. Real file IO under Windows is
  cheaper still, so the interpreted scan matters even more in-game than here.
- `.str` resources never reach `File&Blob`: `>…>name.str>key` goes straight to the engine's
  `Data.GetString`. Its row is DScript's own overhead only.

### Before — commit `375fee2` (lane C baseline)

| Path | µs/eval | opens/eval |
|---|---:|---:|
| `>` getParam, key at end, 1 KB | 145.7 | 1 |
| `>` getParam, key at start, 1 KB | 26.0 | 1 |
| `>` getParam2 line form, 1 KB | 109.6 | 1 |
| `>` getParam after offset key, 1 KB | 372.6 | 1 |
| `>` getParam, key at end, 8 KB | 810.6 | 1 |
| `>` getParam, key at start, 8 KB | 26.5 | 1 |
| `>` getParam2 line form, 8 KB | 768.8 | 1 |
| `>` getParam after offset key, 8 KB | 2438.2 | 1 |
| `>` getParam, key at end, 32 KB | 2686.3 | 1 |
| `>` getParam, key at start, 32 KB | 19.8 | 1 |
| `>` getParam2 line form, 32 KB | 2787.6 | 1 |
| `>` getParam after offset key, 32 KB | 8885.0 | 1 |
| `DCheckString` plain string (floor) | 0.5 | 0 |
| `>` `.str` lookup (engine `Data.GetString`) | 2.1 | 0 |
| `dblob(str).getParam`, 1 / 8 / 32 KB | 165.8 / 1237.2 / 4871.3 | 0 |
| same `dblob` reused, `getParam`, 1 / 8 / 32 KB | 5.5 / 8.3 / 21.2 | 0 |
| `dblob(str).find`, 1 / 8 / 32 KB | 203.4 / 1061.8 / 5373.5 | 0 |
| `dblob(str).tostring()`, 1 / 8 / 32 KB | 415.4 / 3059.3 / 12247.0 | 0 |
| `dblob.open(f).getParam`, 1 / 8 / 32 KB | 179.3 / 691.3 / 2902.9 | 1 |
| `dCSV.open` parse, 1 / 8 KB | 286.5 / 2748.2 | 1 |

What the numbers say:

- **Every `>` evaluation re-opens, re-reads and re-scans the file.** Core builds a fresh
  `dblob.open()` each time, so nothing survives between messages: the key-at-end cost grows
  linearly with file size, while a reused `dblob` answers the same lookup in 5–21 µs.
- **The offset-key form is the worst case.** Its second search on the throwaway blob trips
  the "build the string cache from the 2nd search" heuristic, so each evaluation pays a full
  O(n log n) string build that is then discarded — ~3x a plain scan.
- `dblob("…")` built from a string pays an interpreted per-byte `writen` and then scans
  again, although the constructor already held the string.

### After — commit `a334efc` (lane C), 3 runs

Steady state: `bench_fileio.nut` now runs each path twice before timing (see "one-off costs").
The machine was busier than for the baseline: in interleaved old/new runs the unchanged cold
rows (`dblob(str)…`, `dCSV`) came out equal, both ~20 % above the baseline table.

| Path | µs/eval run 1 / 2 / 3 | before | opens/eval |
|---|---:|---:|---:|
| `>` getParam, key at end, 1 KB | 10.0 / 12.1 / 10.3 | 145.7 | 1 |
| `>` getParam, key at start, 1 KB | 10.5 / 13.8 / 11.9 | 26.0 | 1 |
| `>` getParam2 line form, 1 KB | 15.9 / 19.4 / 14.2 | 109.6 | 1 |
| `>` getParam after offset key, 1 KB | 19.0 / 22.5 / 13.2 | 372.6 | 1 |
| `>` getParam, key at end, 8 KB | 10.0 / 21.1 / 13.0 | 810.6 | 1 |
| `>` getParam, key at start, 8 KB | 10.4 / 14.9 / 26.2 | 26.5 | 1 |
| `>` getParam2 line form, 8 KB | 15.4 / 11.7 / 12.0 | 768.8 | 1 |
| `>` getParam after offset key, 8 KB | 11.6 / 14.5 / 11.7 | 2438.2 | 1 |
| `>` getParam, key at end, 32 KB | 17.6 / 18.9 / 14.6 | 2686.3 | 1 |
| `>` getParam, key at start, 32 KB | 14.2 / 14.3 / 14.5 | 19.8 | 1 |
| `>` getParam2 line form, 32 KB | 24.6 / 19.3 / 11.7 | 2787.6 | 1 |
| `>` getParam after offset key, 32 KB | 15.5 / 16.4 / 12.1 | 8885.0 | 1 |
| `dblob.open(f).getParam`, 32 KB | 8.9 / 17.8 / 15.1 | 2902.9 | 1 |
| string build alone (`_joinBytes`), 32 KB | 6110.8 / 5454.7 / 5758.6 | ~7400–8400 (A/B) | 0 |
| `dblob(str).tostring()`, 32 KB | 11098.1 / 11119.7 / 10639.0 | 12247.0 | 0 |

The other rows (`DCheckString` floor 0.4–0.5, `.str` 2.2–2.5, fresh `dblob(str)` find/getParam,
`dCSV`) did not change beyond noise; `dCSV` is editor-only and was left alone.

What changed:

- **`dblob.open` caches each file by full path** (`b30657c`). A `>` evaluation is now one
  `open`+`len` check, a native copy of the bytes, and native `string.find`/`slice` — flat
  ~10–25 µs whatever the file size. One-off costs per file: the 1st evaluation scans as before,
  the 2nd builds the string form once (the `_joinBytes` row), every later one is the table.
- **Native value reads on a warm blob** (`fac41ba`): `getParam`/`getParam2` take the value with
  one `find`+`slice` when the range holds no `\`, integer `find` and `tostring()` answer from
  the cached string.
- **`_joinBytes` ~1.3x** (`8510eaf`): byte→char table, 16-byte leaves, iterative merge.
- **Invalidation:** file length, checked on every open. A same-length edit is only seen after
  `script_reload` (pinned in `tools/sqtest/test_open.nut`).

### T-155 — path cache (`42a6eb8`, `lane/core-followups`)

`>` now remembers `Engine.FindFileInPath`'s answer per file name. Under `sq` the saving is the
mock's existence check (one `fopen`), and this run was too noisy to show it: 1 KB `>` rows went
from 11.5–12.5 µs (one run before) to a best of 8.6–10.6 µs over three runs after, but single runs
spiked to 60–70 µs on both sides. The engine's own path search is not modelled, so the real
saving is unmeasured — confirm with `DPerformanceTest`.
