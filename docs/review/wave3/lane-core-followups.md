# Review — lane B, `lane/core-followups`

**Reviewed:** `b00c449..fcf4af1` (8 commits; HEAD `fcf4af1` at start and end).
**Read-only:** all mutation runs used a copy under the WSL home directory. `git status` in the lane worktree is clean.

## Verdict: **merge**

No blocking finding. Six P3 points, of which F-1 is the one I would fix before or right after the merge.

## What I ran

dstest only (stock Squirrel 3.2, mock engine). sqtest and the Python tests were not run.

| Check | Result |
|---|---|
| Full dstest suite at `fcf4af1` | 16 files, 16 ok |
| Lane tests against the `b00c449` Core | `test_setqvar_blob` 2 of 2 fail; `test_hud_rotation` 2 fail (grid round trip, T-163 quarter turn); `test_dscript_fileop` 3 fail (`#offset` warning, path cache, vanished file); `test_dscript_dprint` 11 pass |
| HEAD without the T-124 `break` | both T-124 tests fail |
| HEAD with `kDegToRad = 0.01745` | the same 2 HUD tests fail |
| HEAD without the `ofile` guard | "vanished file" test fails |
| HEAD without the `#offset` warning | "`#offset` … warns" test fails |
| HEAD with the `DPrint` memo switched off | `test_dscript_dprint` still 11 of 11 (see F-2) |
| Debug output, `b00c449` vs HEAD | identical, 20 lines (see below) |
| Trial merge with lane A (`git merge-tree`) | `DScript Core.nut` merges cleanly; one conflict, in `docs/KNOWN_ISSUES.md` |

So every fix has a test that fails without it, except the memo, which has characterization tests only. The fourth new file-operator test ("a missing file is not cached") passes on the old code too, as expected: the old code never cached.

## The points you asked about

### 1. T-142 — `DPrint` memo and guards

**Correct across the cases you listed.**

- **Copies.** The key is `_script`, so `X`, `X2`, `X3` each get their own entry. Scenario with base `Debug=1`, copy 2 off, copy 3 `Debug=5`: output identical to `b00c449`.
- **DTrigger T mode.** `_script` is `<Script>T` while the T side runs, so the key and the `<Script>TDebug` lookup are the ones the old code used. Checked with `TDebug=1` plus `TDelay`, and with plain `Debug=1`.
- **Save/load.** The memo is an instance member with a `null` default, created on first use. Instances are rebuilt on load, so it starts empty. Probe: flag correct after `World.Reload()`, and a changed Design Note is picked up after a reload.
- **Two instances do not share it.** Probe: one on, one off.
- **DHub.** The lookup still goes through the virtual `DGetParamRaw`, so a sub-entry falls back to `DHubDebug`. Probe: entry with its own `Debug=1` on, entry without off, `DHubDebug=1` reaches an entry without its own.
- **Editor Design Note edits.** `Custom-API-reference.nut:312-313` says: "The parsed object property is cached the first time userparams() is called, if the property is subsequently changed then those changes won't be reflected by userparams()." The memo is therefore no staler than `userparams()` itself. The mock behaves the same way: `SetDN` without a reload changes nothing at either commit. The reference does not say how long the engine keeps that cache; the lane lists this under "Unverified", correctly.

**The claim about the reference is accurate.** One behaviour does change, see F-3.

**Guards.** `DPrint()` with no message returns the memoised flag and nothing else, so `if (DPrint()) DPrint(msg)` prints exactly when `DPrint(msg)` did. None of the five guarded calls uses `kDoPrint`. The `kIgnoreTimers` filter still runs inside the second call. The comparison scenario (Count, Capacitor, Delay, three copies with mixed flags, `Debug=5`, T mode) gave byte-identical output at both commits, 18 debug lines.

### 2. T-155 — `DScript._FileLocCache`

- **Found-only caching:** yes. A miss returns before the cache is written. Test "a missing file is not cached" covers it.
- **Eviction on a failed open:** yes, and the guard sits before the first use of `ofile` (the offset-key form's `find`). That evaluation returns absent; the next one searches again. Test covers both forms.
- **Key:** `divide[2]` after the `$` substitution. The other arguments of `FindFileInPath` are constant, so the key is sufficient.
- **Side effect, good:** `dblob.open` now gets a real string (`found.tostring()`). Before, it got the `string()` reference object and relied on `path + filename` converting it.
- **Lifetime:** the slot is part of the `DScript` table literal, so it lives as long as the compiled scripts do. It goes with `script_reload`. Whether a mission change or a save-load recompiles the scripts is an engine question I cannot answer from the repo; if they do not, the cache simply lives longer. Paths do not move at run time, so that is harmless.
- **Staleness:** the one case is the documented one. A copy placed in a higher-priority search folder while the old file still exists is not seen until a reload. The byte cache (T-150) is keyed by full path, so it stays consistent with whatever path is cached.

### 3. T-140 / T-141
Correct as described. See F-1 and F-5 for the warning.

### 4. T-124, T-163, HUD tolerances
- **T-124:** the `break` is right; `QuestChange` now runs with the lowercased name. See F-6 for a neighbouring call.
- **T-163:** `0.0174532925` is π/180 to float precision. The other uses of `kDegToRad` (`DScript Core.nut:423`, `DScript SFX.nut:81-113`, `:496-535`, `:1426`) are plain conversions; none compensates for the old value. No other file carries its own `0.01745` or `57.29`.
- **Tolerances:** 0.2° → 0.01° on the wrap test and 90.001 / 180.001 on the ranges are consistent with single-precision floats at 720°. `TOL = 2e-3` staying for the gimbal snap is right.

## Findings

### F-1 — P3 — the new `#offset` warning is an on-screen message on every evaluation
- **Where:** `DScript Core.nut:1356`; pinned by `test_dscript_fileop.nut` ("one warning per evaluation", counted through `DarkUI.TextMessage`).
- **Cause:** `DPrint(msg, kDoPrint)` uses the default mode 3, monolog plus in-game UI text.
- **Effect:** a parameter with a bad `#offset` that is read per message puts a text message on the player's screen each time, in the shipped game.
- **Fix:** `DPrint(msg, kDoPrint, ePrintTo.kMonolog)`, the convention `docs/ALPHA_CLEANUP_PLAN.md` sets for such prints. The older sibling at `:1362` ("Offset … not found") has the same default and should change with it. Adjust the test to count the monolog line.

### F-2 — P3 — no test fails when the memo is removed
- **Where:** `tools/dstest/tests/test_dscript_dprint.nut`.
- **What:** the 11 tests are characterization tests and pass with the memo switched off. Only the bench call counts show the memo.
- **Fix:** one test that wraps `DGetParamRaw` on the instance, sends three messages and asserts a single `…Debug` lookup per effective name.

### F-3 — P3 — a `Debug` key written into `userparams()` at run time is no longer seen
- **Where:** `DScript Core.nut:1600-1606`.
- **What:** probe: `inst.userparams()["DRelayTrapDebug"] <- 1` after the first `DPrint` turned debug on at `b00c449` and does nothing at HEAD.
- **Effect:** no code in the repo does this after the first lookup (the lane checked DHub and DDirector; I agree). It does remove a handy trick when driving DromEd through the MCP bridge.
- **Fix:** none needed. One line in the lane report or `CLAUDE.md`: reset with `inst._dDebugFlags = null`.

### F-4 — P3 — a failed open on a cached path gives up for that evaluation
- **Where:** `DScript Core.nut:1344-1348`.
- **What:** after evicting, the code returns absent. It could search once more in the same evaluation.
- **Fix (optional):** leave. The next evaluation heals, and the test pins that.

### F-5 — P3 — `#offset` equal to the file length does not warn
- **Where:** `DScript Core.nut:1355`.
- **What:** the condition mirrors `dblob.find`'s `start > n` rule. At `offset == len` nothing can match either, and no warning is printed.
- **Fix (optional):** `>=`.

### F-6 — P3 — not from this lane: `GetQVar` reads a campaign blob without `BinExists`
- **Where:** `DScript.GetQVar`, `case eDQVarType.kCampaignBlob: return ::Quest.BinGet(name)`; reached from `SetQVar` for `old_value` before the first write.
- **What:** the mock returns `null` for a missing bin. The engine's behaviour is not in the reference.
- **Fix:** add "first write of a new blob QVar" to the T-124 DromEd recipe (§3.16); guard with `BinExists` if it throws.

## Rows and docs
T-140, T-141, T-142 and the updated T-124 / T-155 / T-163 rows match the code. The `KNOWN_ISSUES.md` additions are accurate. Expect the one conflict there when lane A is merged as well.

## Still unverified
Nothing has run in DromEd. Open engine questions, all listed by the lane too: how long `squirrel.osm` keeps the `userparams()` cache, when the `DScript` table is rebuilt, the real cost of `FindFileInPath`, and `Quest.BinSet` / `BinGet` on a real save.
