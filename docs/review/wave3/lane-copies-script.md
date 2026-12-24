# Review — lane A, `lane/copies-script`

**Reviewed:** `b00c449..d5bc74b` (9 commits; HEAD `d5bc74b` when the review started and when it ended).
**Scope grew past the brief:** besides the two lines of `010a7a1` the range holds round 2 (`d1145a1`: `DTrigger` T handlers for copies, `DeRegisterAll` rewrite, `DTrigger.RepeatForCopies` removed) and round 3 (`5121bb5`: T-side Count/Capacitor slots). All of it was reviewed.

## Verdict: **merge**

No blocking finding. One follow-up worth a row (F-1, not introduced by this lane), three nits.

## Process note — the lane worktree was modified for about a minute

My mutation run was meant to use a copy under WSL `/tmp`. WSL had restarted in between and wiped `/tmp`, the `cd` into the copy failed, and the script went on in the lane worktree itself. For roughly one minute `DScript Core.nut` there held the `b00c449` version and then two single-line mutations. It was restored from a copy taken in the same run.

- Checked afterwards: `git status` clean, `git diff` empty, HEAD still `d5bc74b`.
- If the lane session ran dstest in that minute, it may have seen failures that were mine. Re-run before trusting such a result.

## What I ran

All under dstest (stock Squirrel 3.2, mock engine). Not the engine. sqtest and the Python tests were not run.

| Check | Result |
|---|---|
| Full dstest suite at `d5bc74b` | 17 files, 17 ok |
| Lane tests against the `b00c449` Core | `test_copies_stale_script` 11 of 11 fail; `test_trigger_copy_timer` 9 fail, 4 pass (the two controls, "no registration", "other objects untouched"); `test_trigger_tcounters` 7 of 7 fail. Matches the lane report |
| HEAD without the `_script = name` line (`:1694`) | the 10 T-121/T-122 tests fail, the DHub test passes |
| HEAD without the `_script = classname` line (`:2925`) | only the DHub T-102 test fails |
| True-when-done, `Copies=3` | `OnMessage` runs once from `BeginScript` and once from `ResetCount`, same as at `b00c449` |
| Throw inside copy 2 | `_script` back on the class name |
| `DeRegisterAll`, base + copy registered | 2 entries, 0 left (`b00c449`: 1 left) |
| `DHub`: unknown message, `<x>ResetCount`, `<x>StopRepeat`, `StopRepeat`, `ResetCount`, `TurnOn` | `_script == "DHub"` after each (`b00c449`: `DHubTurnOn`, `DHubTurnOn2`) |
| `DTrigger` subclass whose name ends in `T` | plain `Delay` and `TDelay` both work |
| `DTrigger` copy: delayed T **Off**; exclusive copy 2 with `TDelay`, `Copies=3` | relays the copy's `TOff`; copy 3 silent, base still answers |
| `ScriptNames()` with `Copies=0`, `"3"`, `2.0` | 1, 3, 2 names |

## The points you asked about

**Return paths around the new reset.** The reset sits in `RepeatForCopies` after `func.acall`, so it covers every early return of a callee inside a copy frame. The outermost frame enters with `_script` already on the class name, so an early return there changes nothing. All 15 call sites call it as their last statement, or as the condition of a final `if (RepeatForCopies(…)) base.X()` whose body runs only in the innermost frame (Core `:1653`, `:1725`, `:1747`, `:1845`, `:1896`, `:3117`, `:3142`; `File&Blob` `:967`, `:1254`; `General` `:728`; `SFX` `:238`, `:1246`, `:1293`, `:1764`, `:1791`), so no outer frame reads `_script` after it. Restoring to `name` instead of the value on entry matches what the normal path already left behind at `b00c449`.

**`DHub`.** `OnMessage` has no `return`; `OnBeginScript` and `OnTimer` end in `OnMessage()`. One line covers the three. `RepeatForCopies` inside `DBaseFunction` does not disturb a sub-script name: `DHubCopies` is unset, and if set the non-numeric suffix takes the `catch → return true` exit.

**Exits the reset does not cover.**
- `catch (e) return true` (`:1680`): deliberate, leaves a non-numeric suffix alone. See F-1 for what that means after a throw.
- Throws at the hand-juggled sites. The T-91 row lists them correctly.

**True-when-done.** Unchanged; traced by hand for `Copies=3` and confirmed by the count above.

**Exclusive copy 2 blocks copy 3.** Consistent with a base `ExclusiveMessage` stopping all copies, pinned by a test, documented in `KNOWN_ISSUES.md`. I agree with keeping it. It is still the author's call.

**Rows T-130 … T-134.** Accurate against the code. T-132 is correctly left open. Line references match HEAD.

## Findings

### F-1 — P2 — a throw inside `TriggerMessages` leaves the script in T mode for good
- **Where:** `DScript Core.nut:2358-2374` (`DTrigger.TriggerMessages`). Present at `b00c449` too; not a regression.
- **Cause:** `_TModus = true` and `_script += "T"` are undone on the normal paths only. After a throw, `GetClassName()` returns `<Script>T`, so every later `RepeatForCopies` computes `name = <Script>T` and never puts `_script` back.
- **Failing case:** `TrigProbe` with `TOn=Relayed;TCondition="_nothere.foo"`. The first `TurnOn` throws "the index 'foo' does not exist". Afterwards `_script == "TrigProbeT"`, `_TModus == true`. A second `TurnOn` relays nothing. The script now reads `<Script>TOn` as its **On** list, so it reacts to its own output message `Relayed`.
- **Why it matters here:** the lane report declines try/catch at these sites "without a failing case". This is one, and a Design Note typo is enough to reach it.
- **Fix:** wrap the body between `:2360` and `:2374` in `try` / `catch (err) { _script = typeof this; _TModus = false; throw err }`. The same three lines fit `DTrigger.OnTimer`'s T branches.
- **Suggestion:** add as a sharpening of T-91 with the failing test in `known_bugs/`. Not a merge blocker.

### F-2 — P3 — T-134 changes behaviour for existing Design Notes
- **Where:** `DScript Core.nut:2246-2254`.
- **What:** `TCount`, `TCapacitor`, `TOnCapacitor`, `TOffCapacitor` were ignored on every `DTrigger`-based script and now gate. That is the fix, but a mission that carries one of these keys by accident behaves differently after the update.
- **Fix:** none in code. `KNOWN_ISSUES.md` has the row; say the same in the 0.81 manual's changelog section (`tools/odt_docgen.py`) when the lane is folded in.

### F-3 — P3 — `TOwner` relies on `tointeger` to recognise a copy suffix
- **Where:** `DScript Core.nut:2273-2275`.
- **What:** under Squirrel 3.2 `"2x".tointeger()` is 2, so `TOwner("TrigProbe2xTDelayed", "TDelayed")` returns `"TrigProbe2x"`. No script generates such a timer name, so there is no effect today. The engine's `tointeger` may be stricter or looser; the code works either way for real names.
- **Fix (optional):** test the remainder with `::DScript._IntExp.match(...)` before converting.

### F-4 — P3 — stale comment
- **Where:** `DScript SFX.nut:1764`, "Don't want to call DTrigger repeat here."
- **What:** `DTrigger.RepeatForCopies` no longer exists; the explicit `::DBaseTrap.RepeatForCopies.call(this, …)` is now the same as a plain call.
- **Fix:** drop the comment or the explicit form in a later SFX change. Lane A did not touch SFX, correctly.

### Test gaps (non-blocking)
- No test pins the `DTrigger` class-name-ends-in-`T` case that `TOwner`'s comment promises. My probe passes; a three-line test would keep it.
- No test counts `OnMessage` calls for `Copies=3` (true-when-done). Also passes today.
- The per-frame tests drive `FrameUpdate` by hand because the mock aborts the `DoUpdates` loop. The lane report says so.

## Agreed with, as left
- `DeRegisterAll` still does not clear `PerFrame_Active` or detach the updater. The lane's reason (an `EndScript` on unload must not stop the loop for the next load) is sound until DromEd shows when `EndScript` is sent. Same point as T-190 item 2 in the Core review; the lane's rewrite already fixes items 1 and 3 of that row.
- T-112's mid-frame re-register and T-132 stay open.

## Still unverified
Nothing here has run in DromEd. The copy-timer and T-slot fixes depend on Squirrel semantics only; the `EndScript` timing and the per-frame loop need the engine.
