# Lane F — script defects outside the core: proposed doc text

Branch `lane/script-defects`, based on `c7b5f73`. This file holds text proposed for the tracked
docs. The lane did not edit `OPEN_TASKS.md`, `KNOWN_ISSUES.md`, `ROADMAP.md`,
`CHANGES_AND_VERIFICATION.md` or `CLAUDE.md`. `DScript Core.nut` is untouched.

## Commits

| Commit | What |
|---|---|
| `776b32e` | T-170: `DDrunkPlayerTrap` picks `ShockGame` on SS2; mock `ShockGame` gains `AddSpeedControl`/`RemoveSpeedControl` |
| `7c84ca3` | T-171: `DDumpModels` reads `DDumpModels<Key>`, falls back to the bare key |
| `9765abe` | T-172: `DHitScanTrap` accepts `IgnoreSet` next to `ignore_set` (optional, see below) |

Tests: `tools/dstest/tests/test_dscript_script_defects.nut`, 8 tests. Before the fixes, 4 failed
(SS2 speed control, prefixed DDumpModels keys ×2, `IgnoreSet`) and 3 passed as guards of the old
behaviour. The 8th ("IgnoreSet wins") was written after the fix and never seen red. dstest went from 164 to 172 passed, 0 failed. Python `unittest`: 47 OK.
`check_files.py --base c7b5f73`: no census or bracket drift.

## OPEN_TASKS.md — new rows

| ID | Prio | Script | Location | Problem | Fix | Status |
|---|---|---|---|---|---|---|
| T-170 | P2 | `DDrunkPlayerTrap` | `DScript SFX.nut:1258`, `:1280`, `:1346` | It called `DrkInv.AddSpeedControl` / `RemoveSpeedControl` unconditionally. `DrkInv` is a Thief service, and the class sits outside the Thief-only block, so a script error is expected on SS2 at every TurnOn/TurnOff (inferred from the API reference, not observed) | `SpeedService()` returns `::ShockGame` when `GetDarkGame() == 1`, else `::DrkInv`. The signature is the same (`Custom-API-reference_services.nut:908`) | ☑ `776b32e`, pending DromEd |
| T-171 | P3 | `DDumpModels` | `DScript_ModdingTools.nut:633` | `First`, `Filename`, `MaxModels`, `Screenshots` and `Separator` were read as bare Design Note keys, unlike every other script's `_script + "Key"` | `DumpParam()` reads `DDumpModels<Key>` first and falls back to the bare key. The 0.71 manual documents the bare form ("no DScript Syntax"), so the fallback stays | ☑ `7c84ca3`, pending DromEd |
| T-172 | P3 | `DHitScanTrap` | `DScript General.nut:187` | `ignore_set` is the only snake_case parameter. The docstring, `CHANGES_AND_VERIFICATION.md` §9.3 and `ALPHA_CLEANUP_PLAN.md` all document it as is, and the manual does not mention it | Also accept `DHitScanTrapIgnoreSet`; it wins when both are set. `ignore_set` keeps working | ☑ `9765abe`, pending DromEd |
| T-173 | P3 | `DDumpModels` | `DScript_ModdingTools.nut:719` | In the `Screenshots` branch, `local cam = Object.Create("Marker")` shadows the `cam` member, so `DumpModel(…, true)` teleports `null` and the screenshot path should throw on the first timer. Found while writing T-171; not fixed, not tested | Assign the member: `cam = Object.Create("Marker")` | ☐ |

T-172 is optional. The documented key already worked; the commit only adds the conventional
spelling. Drop `9765abe` if the alias is unwanted; its tests live only in the last section of the
test file.

## KNOWN_ISSUES.md

- `DDrunkPlayerTrap` on SS2: move it to the "fixed, pending DromEd" list if a row is added for it.
  It was never user-facing in KNOWN_ISSUES.

## Manual (`tools/odt_docgen.py`) — proposed notes

- **DDumpModels:** "0.81: the parameters are also read in DScript syntax,
  `DDumpModelsFirst`, `DDumpModelsMaxModels`, `DDumpModelsScreenshots`, `DDumpModelsFilename`,
  `DDumpModelsSeparator`. The bare names still work; when both are set, the prefixed one wins."
  The 0.71 text still says "exactly as written here (no DScript Syntax)".
- **DHitScanTrap:** the manual never mentions the ignore set. Proposed: "Objects the beam should
  pass through: `DHitScanTrapIgnoreSet` (0.81; the old spelling `DHitScanTrapignore_set` still
  works)."

## CLAUDE.md — proposed gotcha

- **A line that starts with `(` continues the previous expression.** `foo()` on one line and
  `(a ? b : c).Bar()` on the next parse as `foo()(a ? b : c)`, a call on foo's result:
  "attempt to call 'float'". dstest caught this in T-170's first draft. Don't start a statement
  with `(`; use a helper or a local.

## CHANGES_AND_VERIFICATION.md — §9.3 edit

If T-172 is kept, the note under the §9.3 table ("Note the parameter spelling
`DHitScanTrapignore_set` … It cannot be renamed without breaking existing Design Notes.") is
stale. Replace it with: "`DHitScanTrapIgnoreSet` is the 0.81 spelling; the old
`DHitScanTrapignore_set` still works, and `IgnoreSet` wins when both are set (T-172)."

## CHANGES_AND_VERIFICATION.md — DromEd recipes

**T-170 `DDrunkPlayerTrap` on SS2.** In SS2 DromEd, give a marker `DDrunkPlayerTrap` with the
Design Note `DDrunkPlayerTrapLength=5`. Link a button to it with `ControlDevice` and frob the
button in game mode. Expect: the player moves slower and sways for 5 s, then recovers, with no
errors in `Shock2.log`. Old: a script error is expected on TurnOn (not observed; `DrkInv` is the
Thief service). Repeat in Thief 2:
same behaviour, using DrkInv.

| Fix | What to do | Pass | Old |
|---|---|---|---|
| SS2 speed control | SS2: TurnOn, wait, TurnOff | Slower while drunk, normal speed after TurnOff | Script error expected on TurnOn and TurnOff |
| Thief unchanged | T2: same | Same as before | — |

**T-171 `DDumpModels` keys.** In DromEd, put `DumpModels.txt` (one model name per line, e.g.
from `dir /b obj\*.bin`) in the FM or game folder. Give a marker `DDumpModels`.

| Fix | What to do | Pass | Old |
|---|---|---|---|
| Prefixed keys | `DDumpModelsFirst=2;DDumpModelsMaxModels=5`, then `script_test <id>` (`OnTest` calls `DoOn`) | 5 models, starting from the 3rd line | Prefixed keys ignored: every model in the file |
| Bare keys still work | `First=2;MaxModels=5` | Same 5 models | Same |
| Prefixed wins | `MaxModels=50;DDumpModelsMaxModels=5` | 5 models | 50 |

Do not test `Screenshots=1` until T-173 is fixed.

**T-172 `DHitScanTrap` IgnoreSet.** Use the §9.3 setup (`DHitScanTrapFrom=[me];DHitScanTrapTo=player`,
a TurnOn to `<objB>` on a hit) and put a crate between the trap and the player.

| Fix | What to do | Pass | Old |
|---|---|---|---|
| `IgnoreSet` | `DHitScanTrapIgnoreSet=<crate>` and fire | The beam passes the crate; the crate keeps its render type afterwards | The crate blocks the beam |
| `ignore_set` unchanged | `DHitScanTrapignore_set=<crate>` | Same pass | Same |

## Not verified

- Nothing ran in DromEd or a game. dstest checks only which service is called (mock trace); it
  does not check SS2's `ShockGame.AddSpeedControl` effect on the player.
- The real engine's `userparams()` key case-sensitivity was not checked. Only exact-case keys were
  tested.
