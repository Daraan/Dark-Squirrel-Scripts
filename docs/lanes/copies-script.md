# Lane A — `_script` restore family (`lane/copies-script`)

Branch `lane/copies-script`, based on `b00c449`. Round 1 fixes T-122 (P1), T-121 and T-102 at the
root, sharpens T-91 and T-112 and logs T-130..T-133. Round 2 (follow-up) fixes T-131 and T-133,
removes the dead code of T-130, half-fixes T-112 and logs T-134. Round 3 fixes T-134. Tracked docs
are updated directly (`OPEN_TASKS.md`, `KNOWN_ISSUES.md`, `CHANGES_AND_VERIFICATION.md`
§5.4/§12.4/§12.5/§12.6/§15/§17.2,
`ROADMAP.md` 1.3, `CLAUDE.md` status list).

## Commits

| Commit | What |
|---|---|
| `010a7a1` | Code + tests: `RepeatForCopies` restores `_script` after the callee returns; `DHub.OnMessage` restores before returning; `test_copies_stale_script.nut` moved to `tests/` and extended |
| `40af989`, `a1105c8` | Docs, T-131 failing test in `known_bugs/`, this report |
| `d1145a1` | Round 2 code + tests: DTrigger T handlers serve copies (T-131), `DeRegisterAll` sweeps by instance (T-133), `DTrigger.RepeatForCopies` removed (T-130); T-134 pinned in `known_bugs/` |
| `7761516`, `943ee18`, `f952254` | Round 2 docs; extra coverage (copy TFalloff, mid-frame slot, other objects), `Copies=0` clamp in `DTrigger.OnBeginScript` |
| `5121bb5` | Round 3 code + tests: DTrigger T-side Count/Capacitor slots (T-134) |
| next commit | Round 3 docs, line references refreshed |

## What changed and why

**`DBaseTrap.RepeatForCopies` (`DScript Core.nut:1694` at HEAD)** — one line, `_script = name` after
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
row asked for a decision here. I kept the current behaviour and documented it. **Confirmed by the
user on 2026-12-24: keep it.**

**`DHub.OnMessage` (`:2941` at HEAD)** — `_script = classname` as the last statement (T-102). It has no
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

## Round 2 — T-131, T-133, T-130 (`d1145a1`)

**T-131, `DTrigger` (`DScript Core.nut:2266-2356` at HEAD).** DTrigger's T handlers matched only the base
name, and the copy pass of `DBaseTrap.OnTimer` / `OnBeginScript` re-enters the DBaseTrap function
(its own `::callee()`), never the DTrigger override. Rather than change how `RepeatForCopies`
dispatches (that would re-run every subclass's whole `OnTimer` per copy), the T handlers now work
out the owner from the name itself:

- `TOwner(name, suffix)` maps `X2TDelayed` → `X2`, `XT` → `X`. It only accepts the class name or the
  class name + an integer > 1, so another script's timer, or a class whose own name ends in `T`, is
  not mistaken for a T name.
- `OnTimer` (TDelayed, TFalloff) and `FrameUpdate` run under that owner and set `_script` back to the
  class name afterwards. The relay reads the owner's own `TOn` / `Target`.
- `OnBeginScript` re-registers `TInfRepeat` for the base and every copy, with the payload test
  pinned to index 0/1 like DBaseTrap's (the T-112 half). Per-mid-frame T repeats are still not
  re-registered; that is the T-112 behaviour change that wants DromEd.

**T-133, `DScriptHandler.DeRegisterAll` (`:2657` at HEAD).** It returned at the first registered key and
looked up by `_script`, so copies' and all DTrigger T-side registrations survived `EndScript`. It
now removes every entry of both databases whose instance slot is this instance; no copy pass,
nil databases skipped. It still deletes raw and does not clear `PerFrame_Active` or the overlay
updater, as before. `EndScript` may also arrive on unload, and clearing the flags there could stop
the loop after a reload.

**T-130.** `DTrigger.RepeatForCopies` removed; its T pass could never call anything. The one
observable difference: `DBaseFunction` on a DTrigger returns the copy-pass result instead of `true`,
and no caller reads it. `DScript SFX.nut:1764` still calls `DBaseTrap.RepeatForCopies` explicitly;
that is now the same function.

**Found: T-134 (P2).** While writing the `TCapacitorFalloff` test: DTrigger's `TCount` /
`TCapacitor` are never initialised (`ConstructParameters` makes no `<Script>TCounter` /
`<Script>TCapacitor` slot), so they are silently ignored, for the base too. That is presumably what
the dead T pass was for. `TCapacitorFalloff` for copies is routed by the T-131 fix but cannot run
until T-134 is fixed, and §5.4's falloff check is marked blocked. Pinned:
`tools/dstest/known_bugs/test_trigger_tcounters.nut` (2/2 fail).

**Not done:** T-132. It does not fall out of these fixes, and both sites (`DPersistentSave.OnSim`,
`DTweqDevice` constructor) need their own rig. The row stands.

## Round 3 — T-134 (`5121bb5`)

DTrigger's `TCount`, `TCapacitor`, `TOnCapacitor` and `TOffCapacitor` were ignored, for the base
and copies alike. `DCheckParameters` only applies a Count/Capacitor gate when its data slot exists,
and nothing ever created `<Script>TCounter` / `<Script>TCapacitor`. So `TCapacitorFalloff` never ran
either, and the §5.4 falloff check could not pass.

- **`DBaseTrap` (`DScript Core.nut:1649-1662`)** — the four slot lines of `ConstructParameters`
  moved unchanged into `ConstructSlots(keepExisting)`; `ConstructParameters` = `ConstructSlots` +
  the copy pass, as before. No behaviour change for any non-DTrigger script.
- **`DTrigger.ConstructParameters` (`:2246`)** runs the base version (base name + copies), then
  `ConstructSlots` once per base/copy name with `_script = <name>T`, and sets `_script` back. It
  uses the same `keepExisting` split as the plain slots: the editor resets, game mode only fills in
  missing slots, so a used-up `TCount` survives save/load. This is the job the T pass removed in
  round 2 (T-130) evidently had. Routing it through `RepeatForCopies` would have meant `<name>T`
  suffixes that the copy parser half-accepts (`"2T".tointeger()` is 2 under Squirrel 3.2), so the
  loop is explicit.
- **`DTrigger.On<ResetCount>` (`:2256`)** zeroes every `<name>TCounter`, then calls the base
  handler. Without it a `TCount` could never be re-armed (mutation-checked: removing the `SetData`
  fails the ResetCount test).
- **`DTrigger.ScriptNames()` (`:2237`)** lists `[X, X2 … Xn]`. `ConstructParameters`, the
  ResetCount handler and `OnBeginScript` share it, and it replaced the `Copies` clamp from round 2.

The T-131 copy-`TCapacitorFalloff` test no longer seeds the slot by hand: it now runs end to end.
§5.4's falloff check is unblocked and §12.6 has the recipe.

## Round 4 — review follow-ups (Fable, `d5bc74b`, verdict merge)

- **F-1 (P2, T-91) `b3a0007`** — a throw inside `DTrigger.TriggerMessages` left `_script` on
  `<Script>T` and `_TModus` set for good (failing case: `TCondition=_nothere.foo`). After that
  `GetClassName()` returned the T name, so `RepeatForCopies` never restored `_script` and the script
  read `<Script>TOn` as its On list. `TriggerMessages` now restores its entry name and `_TModus` and
  rethrows; `OnTimer`'s TDelayed/TFalloff branches restore the class name. Not a regression of this
  lane (present at `b00c449`). The round-1 note that declined try/catch "without a failing case"
  is superseded: this is one.
- **F-3 `4d27977`** — `TOwner` matched `X2x` as copy 2 (`"2x".tointeger()` is 2). It now checks the
  remainder with `DScript._IntExp` first. No script produced such names; tightened anyway.
- **F-4 `c38384e`** — `DDirector.OnBeginScript` (`DScript SFX.nut:1764`) called
  `::DBaseTrap.RepeatForCopies.call(this, …)` with a stale "don't call DTrigger repeat" comment;
  plain `RepeatForCopies(::callee())` now, same function since T-130.
- **F-2 (docs)** — T-134 is a behaviour change for existing missions: `TCount`/`TCapacitor`/
  `TOn`/`TOffCapacitor`/`TCapacitorFalloff` gate where they were ignored. Said in `KNOWN_ISSUES.md`,
  `CHANGES_AND_VERIFICATION.md` §12.6 and the manual's "What changed since 0.71"
  (`tools/odt_docgen.py`, `DScript0.81.odt` regenerated).

Tests: `tests/test_trigger_throw.nut` (4; 3 fail on the old code, the relay-throw case already
restored and guards against a double slice) and 2 new tests in `test_trigger_copy_timer.nut`
(`TOwner` rules, mutation-checked; a `DTrigger` whose class name ends in `T`). A throw that crosses
`acall` reaches the VM error handler even when caught, and its banner fails the runner, so
`test_trigger_throw.nut` installs a quiet handler while a throw is expected.

Runs on `cc1065e` (WSL Ubuntu-24.04): dstest `files: 18 run, 18 ok, 0 failed`; sqtest
`ALL TESTS PASSED`; Python `OK`; `check_files.py` all ok. Core line references in this report and
the lane's `OPEN_TASKS.md` rows refreshed to HEAD. Other T-91 throw sites stay open (see the row).

## New tickets (round 1)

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
- `DTrigger` T-122 and T-121 (it overrode `RepeatForCopies` until round 2).
- `DHub` T-102: `_script == "DHub"` after `OnMessage` and after a delayed entry's `OnTimer`.

Round 2: `tools/dstest/tests/test_trigger_copy_timer.nut`, 13 tests. Run against the
pre-round-2 Core (`40af989`), 9 fail. The 4 that pass are the two controls, "no registration at all"
and "other objects untouched":

- T-131: copy `TDelay`; copy `TDelay` + `TRepeat=2`; copy `TCapacitorFalloff` (slot seeded by hand
  until round 3); a copy's per-frame T repeat relays the copy's `TOn` (old:
  `TurnOn` from `DoOn`); and it is re-registered for the new instance after a reload.
- T-133: base + copy 2 per-frame (`DRelayTrap`, bare `DBaseTrap`), DTrigger T names, the
  per-mid-frame instance slot, another object's entry surviving, no registration at all.

Per-frame tests send without pumping and clear `PerFrame_Active`, because the mock's `Pump` aborts the
self-reposting `DoUpdates` loop as a storm. They then drive frames by hand, the way `OnDoUpdates` does.

Runs on the final round-2 commit (WSL Ubuntu-24.04): dstest `files: 16 run, 16 ok, 0 failed`; sqtest
`ALL TESTS PASSED`; Python `OK`; `check_files.py --base HEAD~1` all ok.

Round 3: `tools/dstest/tests/test_trigger_tcounters.nut` (moved from `known_bugs/`), 7 tests, all
fail on the old code: base `TCapacitor`, `TCount`, `TCapacitorFalloff`; copy `TCapacitor` +
`TCount`; copy `TCapacitorFalloff`; `ResetCount` for base and copy T counters; a used-up `TCount`
across a game-mode reload. Runs on `5121bb5`: dstest `files: 17 run, 17 ok, 0 failed`; sqtest
`ALL TESTS PASSED`; Python `OK`; `check_files.py --base HEAD~1` all ok.

Round 1 runs on `010a7a1`:

- dstest: `files: 15 run, 15 ok, 0 failed`
- sqtest: `ALL TESTS PASSED`
- Python: `Ran 47 tests … OK`
- `check_files.py --base HEAD~1`: all files ok, brackets match.

## Unverified

Nothing has run in DromEd. The recipes are in `CHANGES_AND_VERIFICATION.md` §12.4 (T-121, T-122),
§12.5 (T-131, T-133), §12.6 (T-134) and §15 (T-102, regression check only: the `DGetParamRaw` fallback masks the stale name). dstest
uses a mock `squirrel.osm`. The fixes depend only on Squirrel semantics, not on engine calls, so a
mock artefact is unlikely. The exception is the per-frame loop: the mock cannot run `DoUpdates`, so
frames are driven by hand, and whether the engine sends `EndScript` on save/load (see T-133) is
unverified.
