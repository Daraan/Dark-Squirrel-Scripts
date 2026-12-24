# Lane K — `_script` throw paths (`lane/script-throw-paths`)

Branch `lane/script-throw-paths`, based on `dd43b21`. Closes the rest of T-91 and T-112.
Tracked docs updated directly: `OPEN_TASKS.md` (T-91, T-112), `KNOWN_ISSUES.md` (fixed list),
`CHANGES_AND_VERIFICATION.md` §12.3, `ROADMAP.md` 1.3.

## What changed

The sites below point `_script` (and `_TModus`) at a copy or T name by hand and restored it only
on the normal path. A throw in between left the instance on that name for good, so every later
parameter lookup read the wrong namespace. Each now uses the house pattern of
`RepeatForCopies` / `DTrigger.TriggerMessages`: catch, restore, rethrow.

| Site | Realistic trigger |
|---|---|
| `DBaseTrap.FrameUpdate` | a Design Note error in a copy's per-frame action (`2Delay=1F`) |
| `DTrigger.FrameUpdate` (T branch) | a relay error in a copy's per-frame T repeat |
| `DTrigger.OnBeginScript` | a `TDelay` removed from the Design Note between save and load |
| `DTrigger.ConstructParameters` | only called from the constructor, so a throw there kills the instance anyway; guarded for consistency |
| `DHitScanTrap.DoOff` (`DScript General.nut`) | defensive: `PerFrame_DeRegister` does not throw today |
| `DRenameItem.OnTimer` (SFX, review F-1) | a copy's bad `TCondition` at the end of its `[Timer]` countdown (`TriggerMessages` restores only its entry name, the copy's) |
| `DDirector.OnMessage` (SFX, review F-1) | a bad `OnReachedTCondition`; also puts the cached `On<msg>Target` back, since `userparams()` is cached per instance |
| `DMyScript.OnMessage` (ModdingTools, review F-2) | never restored, even without a throw; now restores on both paths. Untested: its `DoOn()` takes no `DN`, so it looks unusable regardless (not logged as a row yet) |

The error is still rethrown; only the name is put back. A throw in `DTrigger.OnBeginScript` still
skips `base.OnBeginScript()` (the base per-frame re-register and the `BeginScript` relay). That is
unchanged behaviour, not in scope.

**Left out, by coordinator decision:** the `DHub` sites (`OnMessage`'s do/while, `OnTimer`,
`OnBeginScript`). Lane L rewrites `DHub` (T-40); the T-91 row says so.

## T-112 open half: void

The row asked for a per-mid-frame re-register of T repeats after load. Nothing registers one:
`DCheckParameters` writes `InfRepeat` only through `PerFrame_Register` (an `F` key), and
`PerMidFrame_Register` is called only by `DHudObject`, which re-registers itself and has no T side.
So no `TInfRepeat` can hold a mid-frame key. Adding the branch would be dead code. I put a one-line
note in `DTrigger.OnBeginScript` and closed the row.

## Review note: copies in T mode

`DTrigger.FrameUpdate` matches through `TOwner(whichscript, "T")`. That function accepts the class
name or the class name plus a copy number, so `<Script>2T` takes the T branch. Lane A's T-131 test
"a copy's per-frame T repeat relays the copy's TOn" already pins it, so I added no new code.

## Tests

`tools/dstest/tests/test_script_throw_paths.nut`: 7 cases, one per site except `DMyScript`, all failing on `dd43b21`. Each asserts the exact rethrown error (review F-3).
They silence the VM error handler while a throw is expected, as `test_trigger_throw.nut` does.
`DHitScanTrap.DoOff` is driven by swapping `::DHandler` for a stub that throws.

## Hot path

`DBaseTrap.FrameUpdate` now has a `try`. bench.nut per-frame row: 0.5–0.8 µs over three runs, against
the BENCH.md baseline of 0.4 (0.3–0.8). That is within noise. The `DFrameIsOff` / `DIsKeyless` memos
are keyed by name and read before the throw point, so restoring the name does not touch them.

## Verification

dstest full run in halves, load-only, sqtest, Python unittest, `check_files.py`. `known_bugs/`:
the same two pre-existing failures as before (`test_hud_compass_lean`, `test_infrepeat_stop`).
Not run in DromEd. Recipes are in CHANGES §12.3.
