# Lane J — QVar consistency

Branch `lane/qvar-consistency`, from `kepler/explore-current-project-state` @ `3b188aa`.
Source: [`review/wave3/core-2026-12-24.md`](../review/wave3/core-2026-12-24.md), T-182, T-183,
T-184, T-187, T-192, T-200. Code commits `719677f` and `2b4f7c8` (follow-up after review); test file
`tools/dstest/tests/test_qvar_consistency.nut` (33 tests; the first 25 all red before the fix except the four
that guard unchanged behaviour).

## T-187 — author decision 2026-12-24: A + C

**A — readers.** `$name` (`DCheckString` case `$`) and bare names in `_…_` read the engine QVar
first. That path is unchanged (one engine call). Only when the engine QVar is absent do they ask
`DScript._GetQVarType` / `GetQVar`, which covers the handler slot (`qvar_<name>`),
`SharedBinTable` and named bin tables. For `$` the order after that is unchanged: config var,
`MissionConstants`, the `§` lookup. A string value is run through `DCheckString`, as the `§` lookup
does.

- `_tempstore._get`: the new fallback sits **after** the caller's locals and the root table, just
  before the "unknown name becomes its own string" fallback. It runs for every unresolved
  identifier and costs up to four engine calls, so names that resolve anyway (`VAL`, `Object`,
  locals) do not pay for it. Precedence is therefore: `_tempstore` members, `self`, engine QVar,
  caller locals, globals, other QVar tiers, the name as a string. A local or global with the same
  name as a float QVar wins over it.
- `_GetQVarType` now checks the engine QVar **first** (it was last). Without that `GetQVar` with
  `[auto]` read a stale handler copy while `$name` read the engine, and C's cleanup never ran.
  It also guards `::DHandler`: `$name` may be evaluated before the handler exists.

**C — writers.** In `SetQVar`, when an engine QVar of that name exists:

- integer: stored in the engine, as before;
- float: rounded half away from zero (`(v < 0 ? v - 0.5 : v + 0.5).tointeger()`: 2.5 → 3,
  −2.5 → −3, −0.4 → 0), stored in the engine, one `WARNING` line;
- `true`/`false`: stored as 1/0 with one INFO line per write, monolog + log (author decisions 2026-12-24, after the review round: 1/0, then not silent; INFO because the conversion is lossless);
- string, vector, table, array, blob, null: **refused**, one `ERROR` line (monolog, log, UI),
  nothing written, no `QuestChange`. Rationale: under A a copy in another tier is never read by
  `$name`, so writing it would silently lose the value; deleting the engine QVar to retype it would
  break `DTrigQVar` subscriptions and the engine's own QVar users. The author deletes the QVar first
  if a change of kind is wanted.
- Applies to `[auto]` and the scalar types. An explicit `-1`/`-2` used to fork too; it is replaced
  by `kQuestDataUnknown`, as the `[auto]` path already did, and `GetQVar` with `-1`/`-2` reads the
  engine QVar for such a name — otherwise `DTrapSetQVar`'s `VAL` read the empty tier, fell back to
  `InitValue` and the write lost the old value (`2b4f7c8`). An explicit `0`/`1` is passed to
  `Quest.Set` unchanged.
- **Collision rule:** an explicit table/blob type (`-3`, `-4`, `-5`) on a name that is also an
  engine QVar keeps the old path: the bin table is written, the engine QVar is left alone, and
  `$name` reads the engine QVar. Two different things under one name — the author's call.
- `DTrigQVar` gets the rounded integer through the engine's own QuestChange; a refused write sends
  nothing (tested). The engine branch never called `DScript.Quest.QuestChange`; unchanged.
- Every write that reaches the engine branch deletes a stale `qvar_<name>` handler slot (old saves
  that hold both copies). A stale `SharedBinTable` entry from an explicit `Type=1`/`-2` fork is
  **not** cleaned up: that costs a bin-table read per engine write. Readers never see it except
  `§name`.

Callers: `SetQVar`/`GetQVar`/`_GetQVarType` are only called from `DScript Core.nut` (grep over all
`.nut`); `SetQVar`'s new `null` return on refusal is ignored by every caller.

Not changed: a float QVar that is not in the engine keeps being a float. `_DoQVarChecks` is now
only reached when no engine QVar exists.

## Other tickets

- **T-182** `ePrintTo.kMonolog`. The first float written with `Type=1` to a new name threw.
- **T-183** the `$` case now puts the `§` back before falling through (`str = "\xA7" + str`), so
  `$foo.tbl` looks up `foo`, and the not-found warning names the whole QVar. The test uses the
  `.table` form because A alone makes the plain `$foo` SharedBinTable case pass.
- **T-184** `find("$", replace + 1)`, slices instead of `split`. All three forms work. `$qvar$` in a
  `>` field still reads only `Quest.Get` (engine) — outside A's scope; a float QVar there gives 0.
- **T-192** `<=`; the `kNonScalarMission` name is removed from `MissBinTables.names` in the same
  branch. `DScriptHandler`'s mission-end purge handles an empty list.
- **T-200** `BinExists` before `BinGetTable`. **No red against the stock mock** (it returns null);
  the test wraps `::Quest` with a `BinGetTable` that throws on a missing name — a stand-in, the
  engine behaviour is unknown.

## Found on the way

- `return DPrint(...)` inside a `DScript` library function is a tail call: the caller's frame is
  gone when `DPrint` runs, and `_GetInstance` then lands on a frame without `self`
  ("the index 'self' does not exist"). The new ERROR path calls `DPrint` and returns separately.
  The same pattern exists, untouched, at `DeleteQVar`'s "No QVar name given" — not reproduced.

## Review round (`review-lane-j.md`, fixes `58c780a`)

- **F-1 (P2)** `DTrigQVar` with `Type=-1/-2` subscribed only to `DScript.Quest`, but C now sends
  numbers for an engine QVar to the engine, which never notifies `DScript.Quest`. It now always
  subscribes to the engine QVar (`kQuestDataUnknown` for non-engine types). Each write notifies
  through one channel, so nothing fires twice: five write/trigger combinations tested, each exactly
  once.
- **F-2 (P2)** `"DHandler" in ::getroottable()` is always true (`::DHandler <- null` at load);
  both sites test `::DHandler` itself. `$MissionConstant` threw before the handler existed.
- **F-3** NaN, ±inf and floats outside the int range are refused with an ERROR before rounding.
  Squirrel floats are 32 bit: `2147483647.0` is 2^31 and is refused too.
- **F-4 → T-205** `DeleteQVar(null)` called straight from a handler threw `self` (tail-called
  `DPrint`). Fixed; the only such site in the `DScript` table.
- **F-5 → T-206** (open, DromEd question): `$tbl` on a bin table without a `tbl` key reaches
  `GetQVar`'s `catch(wasblob)` and returns `Quest.BinGet(tbl)`.
- **F-6** behaviour changes documented in KNOWN_ISSUES and the manual changelog: QVar tiers beat
  config vars / MissionConstants in `$name`; bare words in `_…_` read non-engine QVars; null is
  refused onto engine QVars; bools were too, until the author chose 1/0 (2026-12-24); a float slot is dropped silently after a raw `Quest.Set`; a `$` miss costs up to four
  engine calls.
- **F-7** test pins that `$name` resolves a string QVar through `DCheckString` (like `§`) and
  `_name_` returns the raw string. Intended: `_…_` operands are values, not parameters.
- **F-8** line refs: set at the integration merge.

## Verification

| Layer | Result |
|---|---|
| dstest | 29 files ok (two halves of 14 + 15), `--load-only` ok — rerun after `2b4f7c8` |
| sqtest | ALL TESTS PASSED |
| Python | `python -m unittest discover -s tests -t .` OK |
| check_files | all ok vs `HEAD` |
| After the review round + merge of `dacf678` (`168eb92`) | dstest 30/30 files ok (15 + 15), `--load-only` ok, sqtest ok, Python OK, check_files ok vs `dacf678` |
| DromEd | **not run** — recipes in `CHANGES_AND_VERIFICATION.md` §12.9 |

Open engine questions: whether `Quest.Set` keeps an existing QVar's mission/campaign kind when
called with `kQuestDataUnknown` (the `[auto]` path has always done this); what `Quest.BinGetTable`
does for a missing name (T-200).
