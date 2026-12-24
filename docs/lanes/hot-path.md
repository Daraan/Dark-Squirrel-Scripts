# Lane I — hot path (`DScript Core.nut`)

Branch `lane/hot-path`, from integration tip `1deb189` (lane A and lane B merged). Source: the
"Performance of the per-message path" section (P-1..P-5) of
[`review/wave3/core-2026-12-24.md`](../review/wave3/core-2026-12-24.md), ROADMAP 2.2,
[`tools/dstest/BENCH.md`](../../tools/dstest/BENCH.md). All code changes are in `DScript Core.nut`.
Nothing here has run in DromEd.

## Commits

| Commit | Ticket | What |
|---|---|---|
| `4788d2b` | — | bench: `IsDataSet`/`GetData` columns, a no-DN `DBaseTrap` row, a per-frame `FrameUpdate` row |
| `8b5d508` | — | `tests/test_hotpath.nut`: 16 characterization tests for keyless scripts, green on `1deb189` |
| `2a6fbb3` | T-145 | P-3 keyless fast path + 3 pin tests |
| `95c6b55` | — | 5 characterization tests for Count/Capacitor slots (save/load, copies, T side, game-mode script) |
| `277718a` | T-146 | P-2 slot mask + 2 tests |
| `a5e19ab` | — | 8 characterization tests for per-frame repeats (On, Off, restart, save/load, DTrigger T side) |
| `d01cb99` | T-147 | P-1 per-frame action memo + pin |
| `9707a8a` | T-148 | P-5 plain-value early return + characterization and pin |
| `d906679` | T-145 | Fix found in self-review: `DIsKeyless` threw on `_script == null` (a subclass without `base.constructor`), where `1deb189` printed "_script NOT SET!" and still acted; pinned |
| `f7dc7a1`, `4ed3fbc` | — | Docs: `OPEN_TASKS.md` Group L3 (T-145..T-149), `ROADMAP.md` 2.2, `KNOWN_ISSUES.md`, `CHANGES_AND_VERIFICATION.md` §4.8, `BENCH.md`, this report |

After the review (`review-lane-i.md`, verdict merge, all P3):

| Commit | What |
|---|---|
| `4504280` | Merge of integration `83610e9` (lanes G and H). Two Core hunks, both sides kept: in `DCheckString` the P-5 letter return, then lane H's T-196 one-character guard, then the switch; in `DBaseFunction` the ExclusiveMessage line keeps the keyless skip and gets T-196's `DCheckCondition(…, false)` |
| `29b0d1e` | F-1: `keyless` is re-checked before the Off branch too (a `DoOn` may write keys), plus tests for keys written by `DoOn`/`DoOff` (ExclusiveMessage, OffCondition). F-2: test for the `!slots` guard of the Stage-5 early return |
| (this) | F-3/F-4 notes: this report and T-40 in `OPEN_TASKS.md` |

Order as asked: P-3, P-2, P-1, then P-5. P-4 deferred (T-149). The reviewer recommends keeping P-5.

## Decisions

### T-145 (P-3) — keyless fast path

- **What "keyless" means.** `DIsKeyless(DN, name = _script)`: DN holds no key that *starts with*
  the name. A prefix scan errs only on the safe side: `XT…` or `X2…` keys make `X` "keyed", which
  costs speed, never correctness. Every lookup that is skipped is a `name + "…"` lookup.
- **Memo per instance and name, tied to the DN it scanned.** The memo stores `[DN, DN.len(),
  keyless]` and re-scans when DN is another table or its key count changed. That covers the
  run-time writers found in the repo without a "reset by hand" caveat:
  - DDirector (`DScript SFX.nut` ~1809) adds `<Script>Interval`, ~1763 adds `<Script>AutoOff`;
  - the SFX `"On"+msg` relays (~1697) add `On<msg>Target` / `On<msg>TOn` before acting under
    `_script = "On"+msg`, and delete the target afterwards;
  - DHub's constructor merges sub-Design-Note keys (and DHub opts out anyway).
  
  What it misses: between two evaluations, an add of a key with this name prefix combined with
  any removal that leaves the key count unchanged (or the reverse). No code in the repo does
  that.
- **Lazy, not in the constructor.** `_script` takes arbitrary names at run time (`"On"+msg`,
  DTrigger's `XT`), so a constructor-built list would miss them.
- **Where it applies.**
  - `DBaseFunction`: keyless → On/Off are compared with `DGetParam("DefOn"/"DefOff", …, this)`
    only, exactly what the outer `DGetParam` returned for an absent key (an array passes through
    `DCheckString` unchanged). Condition is skipped (its default `true` passed `DCheckCondition`
    unchanged), and so is ExclusiveMessage (default `false`). The ExclusiveMessage check calls
    `DIsKeyless` again after `DoOn`/`DoOff`, because those may write keys.
  - `DCheckParameters`: an early return at Stage 5 when keyless *and* no Count/Capacitor slot is
    set. Nothing below can abort or delay then. A slot without a key (a name `ConstructSlots`
    never saw) takes the full path, which keeps its old "abort" behaviour. It sits as a prefix
    above the FailChance block, so lane H's FailChance lines are untouched.
  - `DRelayMessages`: the defaults `&ControlDevice`, `Turn<On|Off>`, post = `true`.
    `PostMessage` used to be read from `userparams()` rather than DN; every caller passes
    `userparams()` (or nothing), so this is the same.
  - `DRelayTrap.DoOn`/`DoOff` skip `ToQVar`. `RepeatForCopies` skips `Copies` when the class name
    is keyless.
- **DHub opts out** (`DIsKeyless` returns `false`). A `DHub<Msg>` entry falls back to `DHub…`
  keys in DHub's own `DGetParamRaw`, so a prefix scan would call it keyless wrongly. DHub also
  sets `DefOn = msg` on every message.
- **Untested safety nets (review F-3).** Two guards survive mutation on the full suite because
  no caller reaches them:
  - The `e[0] == DN` identity check. Every caller passes `userparams()`; DHub, which builds its
    own tables, has opted out.
  - DHub's opt-out itself. Every `DHub<Msg>` entry stays in DN as `null`, so the prefix scan
    already reports "keyed".

  Both are defensive and kept on purpose.
- **Re-check after an action (review F-1).** `DBaseFunction` re-checks `keyless` before the Off
  branch and before ExclusiveMessage, because `DoOn`/`DoOff` may write keys into DN. Both are
  pinned.
- **Not cached: `DefOn`/`DefOff`.** They come from `this`, may be `null` or a `+` list, and DHub
  rewrites `DefOn`. T-148 makes a single-word default cheap anyway.

### T-146 (P-2) — Count/Capacitor slot mask

- `ConstructSlots` records `DSlots(true)` (four `IsDataSet`, once) right after it set or cleared
  the slots, per effective name. It runs from the constructor for the base, each copy and each
  DTrigger T name, in the editor and in game mode, so after construction the mask equals the
  data.
- Nothing else creates or clears those slots for those names. `ResetCount` and the capacitor
  code only change values. DHub sets and clears slots for its *entry* names, which are not in
  the mask and fall back to `IsDataSet`, as does any name `ConstructSlots` never saw.
- Instance member with a `null` default, created per instance. Save/load and `script_reload`
  rebuild instances, so the mask is rebuilt with the slots.

### T-147 (P-1) — per-frame action

- The review proposed storing the action in the registry entry. That would change the handler
  call shape: `FrameUpdate(script)` is overridden in `DScript SFX.nut` (`:373`, `:609`) and in
  MCPBridge, and `DeRegisterAll` relies on index positions. Instead `DFrameIsOff(name)` memoises
  the action per instance and name, and every `PerFrame_*` / `PerMidFrame_*` Register, ReRegister
  and DeRegister clears that instance's memo (`ForgetFrameAction`, a no-op for instances without
  the slot).
- This keeps the edit out of lane H's per-frame stop lines in `DCheckParameters`. The action can
  only change through a (re)registration: `PerFrame_Register` runs as an argument of the
  `SetData(…InfRepeat…)` that stores the new action, so the memo is cleared before the data
  changes.
- `DTrigger.FrameUpdate` uses the same helper for its T names.

### T-148 (P-5) — plain values

- No `case` in `DCheckString`'s operator switch is a letter, so a value whose first character is
  `a`–`z` / `A`–`Z` returns as it is (or wrapped in an array) before the switch. That is what the
  fall-through returned through `_FormatForReturn`.
- Inserted above the switch, away from lane G's `case '_'`.
- Kept, although the message rows show no gain beyond the noise: 3 lines, and plain
  `DCheckString` is 3x faster in isolation.

### T-149 (P-4) — deferred

- A per-string cache of constant `+` lists would return the same array to every caller. A caller
  that appends to or removes from a returned array would corrupt the cache, and I did not audit
  the SFX/General callers. `'+'` itself copies (`extend`), and `DBaseFunction` only calls `find`.
- After T-148 a constant list costs a `split` plus one early return per entry. A clone-on-return
  cache would save little. Revisit if a DromEd profile names it.

## Bench

Full table in `BENCH.md`, section "After lane I". Interleaved A/B, 5 rounds, medians:

| Scenario | `1deb189` | final | call counts that changed |
|---|---:|---:|---|
| `DRelayTrap`, no DN | 31.0 µs | 24.7 µs | `DGetParam` 12→2, `DGetParamRaw` 6→0, `DCheckString` 12→4, `userparams` 3→2, `IsDataSet` 4→0 |
| `DBaseTrap`, no DN | 14.5 µs | 10–11 µs | `DGetParam` 8→2, `DGetParamRaw` 3→0, `DCheckString` 8→2, `IsDataSet` 4→0 |
| `DBaseTrap`, typical DN | 22.5 µs | 22.4 µs | `IsDataSet` 4→0 |
| `DRelayTrap`, typical DN | 73.7 µs | ~75–86 µs (noise) | `IsDataSet` 4→0 |
| per-frame `FrameUpdate` | 1.5 µs | 0.4–0.5 µs | `IsDataSet` 1→0, `GetData` 1→0 |
| plain `DCheckString` | 0.6 µs | 0.2 µs | — |

"Pays" was decided before measuring: counted calls removed, and no timing worse than the noise.
The machine's speed swung ~2x between runs this session, so only interleaved runs are compared.
A final 10-round paired A/B of `1deb189` against `d906679` (median of per-round ratios new/base):
typical `DBaseTrap` 0.83 and `DRelayTrap` 0.69, no-DN rows 0.62, per-frame 0.32. Rounds ranged
from 0.3 to 1.9, so the keyed rows count as "not slower", not as a measured gain.

**P-5 is kept against the "keep only what pays" rule**, because it gives no gain on the message
rows beyond the noise. It is 3 lines and 3x faster in isolation. Drop `9707a8a` if you disagree;
nothing depends on it.

## Tests

- `tools/dstest/tests/test_hotpath.nut`, 38 tests (one is the `d906679` pin).
  - Characterization, committed green on the unchanged core before each change: keyless (no DN,
    another script's keys, keyless copy and keyless base, class `DefOn` list with `DefOff=null`,
    only `Debug`, DTrigger with only `TDelay`, keys written at run time, ExclusiveMessage,
    save/load); slots; per-frame repeats; `DCheckString` values.
  - The P-5 characterization test landed in the same commit as P-5. It was run against the
    pre-P-5 core before committing and passed there.
  - Pins, each checked to fail with its optimisation switched off:
    - P-3: 8 resp. 12 lookups instead of 2;
    - P-2: 12 `IsDataSet` over 3 messages;
    - P-1: 3 `IsDataSet` over 3 frames, and the memo without invalidation keeps running Off after
      a restart as On;
    - P-5: 2 `_FormatForReturn` calls.
- The per-frame restart test stops through `DStopInfRepeat()`, not through a message, because
  lane H owns the message stop rules.
- After the review: 4 more tests (F-1 ×3, F-2), 42 in all. Each fails under its mutation.
- After the merge and the review fixes (WSL, dstest run per file): dstest 28/28 files (hotpath 42), `--load-only` OK, sqtest all passed, Python unittest OK, `check_files.py --base 83610e9` clean. `known_bugs/` as on integration: `test_hud_compass_lean` 0/1, `test_infrepeat_stop` 0/2.
- **DHub `StopRepeat` (review F-4).** It clears `<entry>InfRepeat` without deregistering a
  per-frame repeat. This is pre-existing, and DHub is non-functional (T-40).
  - Before T-147 the next frame read the missing data and ran On, so an Off repeat flipped to On.
  - With the memo it keeps running Off.
  - Both are wrong. The fix belongs to the DHub rewrite, so the note is under T-40.
- Ran in WSL Ubuntu 24.04 after the last code commit:
  - dstest: 21 files, all ok.
  - `--load-only`: OK.
  - sqtest: all passed.
  - `python -m unittest discover -s tests -t .`: OK.
  - `check_files.py --base 1deb189`: clean.
- `known_bugs/` is unchanged from `1deb189`: `test_hud_compass_lean` (0/1) and
  `test_infrepeat_stop` (0/2) are red, as before.

## Overlap with the parallel lanes

- **Lane H (operator guards):** no edit to the FailChance lines, the per-frame stop block
  (`if (IsDataSet(_script + "InfRepeat"))` … in `DCheckParameters`), `DCheckCondition`,
  `OnDPingBack` or `DTrigQVar`.
  - The P-3 early return sits right above the "Fail Chance before" comment.
  - The P-2 mask replaces the `IsDataSet` calls on the capacitor and counter lines, a few lines
    below FailChance.
  - Expect at most a context conflict there.
- **Lane G (expression path):** the P-5 lines sit above the operator switch; `case '_'` is
  untouched.

## Unverified

- Everything in DromEd. Recipe: `CHANGES_AND_VERIFICATION.md` §4.8.
- That the engine hands the same `userparams()` table to every call of an instance. T-145
  re-scans when it does not, so this only affects speed. In-place writes in SFX rely on it
  already.
- Real engine cost of `IsDataSet`/`GetData`, which T-146/T-147 remove. The mock makes them nearly
  free.
