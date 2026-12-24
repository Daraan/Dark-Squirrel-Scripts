# Lane A — `_script` restore family (`lane/copies-script`)

Branch `lane/copies-script`, based on `b00c449`. Fixes T-122 (P1), T-121 and T-102 at the root;
sharpens T-91 and T-112; logs T-130..T-133. Tracked docs are updated directly
(`OPEN_TASKS.md`, `KNOWN_ISSUES.md`, `CHANGES_AND_VERIFICATION.md` §12.4/§15/§17.2, `ROADMAP.md`
1.3, `CLAUDE.md` status list).

## Commits

| Commit | What |
|---|---|
| `010a7a1` | Code + tests: `RepeatForCopies` restores `_script` after the callee returns; `DHub.OnMessage` restores before returning; `test_copies_stale_script.nut` moved to `tests/` and extended |
| this commit | Docs, T-131 failing test in `known_bugs/`, this report |

## What changed and why

**`DBaseTrap.RepeatForCopies` (`DScript Core.nut:1689`)** — one line, `_script = name` after
`func.acall(vargv)`. It already restored on throw (T-91). A copy pass that returned early never
reached the innermost "done" branch that resets the name, so `_script` stayed on the copy suffix:

- T-122: `<Script>2ExclusiveMessage=1` returned from `DBaseFunction` before the copy loop
  finished. `BeginScript` takes that path, so the base script was dead from script start.
- T-121: `OnTimer`'s `Delayed` / `Falloff` branches return from inside the copy pass, so one message
  was lost per copy timer.

Restoring to `name`, not to the value on entry: today each outer copy frame already continues
under the base name after the innermost reset, so the true-when-done protocol is unchanged. Every
caller calls `RepeatForCopies` last, so nothing reads `_script` after it in a copy frame. One
mechanism in the shared function; no return site patched.

Behaviour kept and pinned by a test: an exclusive copy stops the later copies (copy 2 blocks copy 3),
just as a base `ExclusiveMessage` stops all copies. Copies emulate later script slots. The T-122
row asked for a decision here. I kept the current behaviour and documented it; the user may
want to confirm.

**`DHub.OnMessage` (`:2870`)** — `_script = classname` as the last statement (T-102). It has no
early return, and `OnBeginScript` / `OnTimer` both end in `OnMessage()`, so one line covers all
three. The `RepeatForCopies` fix does not reach DHub (own do/while loop; `DHubCopies` is unset in
practice, so `RepeatForCopies` returns before touching `_script`). dstest confirmed the bug: after a
`TurnOn`, `_script` was `DHubTurnOn2`. T-40 (the rewrite) stays open.

**Not changed:**

- T-91: the hand-juggled `DTrigger` sites restore on normal paths but not when the code between
  throws (`FrameUpdate`, `OnTimer` T branches, `OnBeginScript`, `TriggerMessages`). The row lists
  them. Wrapping each in try/catch is not cheap enough to justify without a failing case.
- T-112: unrelated to `RepeatForCopies`. The row now says how to split it: tightening the test is a
  one-liner; adding the re-register is the behaviour change that wants DromEd.
- `DPrint`, `SetQVar`, the `>` branch of `DCheckString`: lane B's area, untouched.

## New tickets

- **T-130 (P3)** — `DTrigger.RepeatForCopies`'s second "T parameters" pass is dead: in T mode
  `GetClassName()` is `<Script>T`, so it reads `<Script>TCopies` (unset, returns `true`). If a user
  does set `<Script>TCopies`, `_script` is still `<Script>` and `slice` past the end throws
  ("wrong indexes", checked under Squirrel 3.2), and it returns `true` there instead.
- **T-131 (P2)** — a `DTrigger` copy's T-side timing is lost. `DTrigger.OnTimer` matches only the
  base name, and the copy pass re-enters `DBaseTrap.OnTimer`, not `DTrigger.OnTimer`. Failing test:
  `tools/dstest/known_bugs/test_trigger_copy_timer.nut` (copy `TDelay`; two controls pass).
  `TFalloff`, per-frame T repeat and the `TInfRepeat` re-register follow by reading.
- **T-132 (P3)** — an early `return` in a copy pass skips later copies and the caller's
  `if (RepeatForCopies(…)) base.X()` post-action. Intended for `ExclusiveMessage`; not for
  `DPersistentSave.OnSim`'s `EventID` error branch (`DScript File&Blob.nut:1233`) or the
  `DTweqDevice` constructor's `NoFix` / non-joint `Control` returns (`DScript SFX.nut:1265`, `:1272`).
- **T-133 (P2)** — `DScriptHandler.DeRegisterAll` (`OnEndScript`) does `return delete …` for the
  first registered name, before its `RepeatForCopies` call. Later copies' per-frame registrations
  outlive the script. By reading, not tested. Its `_script` no longer stays on the copy name.

## Tests

`tools/dstest/tests/test_copies_stale_script.nut`, 11 tests:

- the original 6: T-121 delay, T-121 falloff, T-122, each against `DRelayTrap` and a bare `DBaseTrap`
  subclass. All 6 failed before the fix (`_script` = `<cls>2`).
- `Copies=3` with exclusive copy 2, both classes: copy 3 does not see the message, and `_script`
  survives both frames.
- `DTrigger` T-122 and T-121: it overrides `RepeatForCopies`.
- `DHub` T-102: `_script == "DHub"` after `OnMessage` and after a delayed entry's `OnTimer`.

`tools/dstest/known_bugs/test_trigger_copy_timer.nut`: T-131, 1 of 3 fails as expected.

Runs on `010a7a1` (WSL Ubuntu-24.04):

- dstest: `files: 15 run, 15 ok, 0 failed`
- sqtest: `ALL TESTS PASSED`
- Python: `Ran 47 tests … OK`
- `check_files.py --base HEAD~1`: all files ok, brackets match.

## Unverified

Nothing has run in DromEd. The recipes are in `CHANGES_AND_VERIFICATION.md` §12.4 (T-121, T-122)
and §15 (T-102, regression check only: the `DGetParamRaw` fallback masks the stale name). dstest
uses a mock `squirrel.osm`. The fix depends only on Squirrel semantics, not on engine calls, so a
mock artefact is unlikely.
