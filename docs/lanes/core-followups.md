# Lane B — core follow-ups (`DScript Core.nut`)

Branch `lane/core-followups`, from integration tip `b00c449`. All code changes are in
`DScript Core.nut`. Nothing here has run in DromEd.

## Commits

| Commit | Ticket | What |
|---|---|---|
| `3daabfa` | T-124 | `SetQVar` `kCampaignBlob`: `break` after `BinSet`. The blob is no longer also written via `Quest.Set`, and `DScript.Quest.QuestChange` runs, so `DTrigQVar` sees it. `known_bugs/test_setqvar_blob.nut` moved to `tests/` (it failed 2/2 before) |
| `08c9311` | T-163 | `kDegToRad = 0.0174532925` (was 0.01745). `test_hud_rotation.nut`: wrap tolerance 0.2° → 0.01°, range bounds 90.02/180.04 → 90.001/180.001, new quarter-turn test. `TOL = 2e-3` stays, because the gimbal snap in `MatrixToAngles` still needs it |
| `42a6eb8` | T-155, T-140, T-141 | `>` operator: `DScript._FileLocCache` (path per file name), null guard on `dblob.open` with eviction, warning for an out-of-range `#offset` |
| `0d969c7` | — | `test_dscript_dprint.nut`: 11 characterization tests, committed green against the **unchanged** `DPrint` |
| `cd34c6f` | T-142 | `DPrint` memoises `[Script]Debug` per instance and effective name |
| `325f943` | T-142 | Same-line `if (DPrint())` guard on the Stage 1 / 2 (On, Off) / 4A / 5 prints |
| `edcfec9` | — | Docs: `OPEN_TASKS.md` (T-124/155/163 rows, new Group L2 with T-140..T-142), `KNOWN_ISSUES.md`, `CHANGES_AND_VERIFICATION.md` §3.16, §7.10, §13.2, §16, `ROADMAP.md`, `HUD_ROTATION.md`, `BENCH.md` |
| `fcf4af1` | — | Moves the `_dDebugFlags` declaration from under `DBasics`' `</ … />` attribute block to just above `DPrint`. An attribute block binds to the next member, so the earlier position took the attributes away from `DCheckString`. Nothing reads them (`getattributes` has no callers), so this is cosmetic. Plus these report corrections |
| `0927344` | T-140 | Review F-1/F-5: both `#offset` warnings go to `ePrintTo.kMonolog` only (they were also on-screen text, per evaluation, in the shipped game); the T-140 check is `>=` |
| `399db15` | T-142 | Review F-2/F-3: test counting `<Script>Debug` lookups (fails without the memo); `DPrint` comment on resetting `_dDebugFlags` |
| (this) | — | Review F-3/F-6 docs: §3.16 MCP note, §7.10 first-write step, §13.2, `OPEN_TASKS`, `KNOWN_ISSUES`, this report |

## Decisions

### T-155 cache semantics

- **Hits only.** A miss is not cached, so a file added during a session is found on its next
  evaluation.
- **A hit lives until the VM reloads** (`script_reload`, return to the editor, mission load).
  The slot is a plain member of the `DScript` table literal, so a recompile drops it. This is the
  same policy as T-150's file cache.
- **Self-healing.** If a cached path's file is gone, `dblob.open` returns null. The new guard
  then returns absent and evicts the entry, so the next evaluation searches again.
- **The one stale case:** a copy placed in a higher-priority search folder while the old one
  still exists is only picked up after a reload. That is acceptable for an FM author: they reload
  anyway.
- The cache is keyed on `divide[2]` after the `$` QVar substitution, so a difficulty-dependent
  file name gets one entry per resolved name.
- The patch from `lanes/string-io.md` used a lazy `"_fileLoc" in ::DScript` plus `<-`. I declared
  a real slot instead. The DScript delegate has a stack-walking `_get`, and its own delegate is
  `_tempstore`'s (`DScript Core.nut:992`), whose `_newslot` routes QVar-looking names to
  `SetQVar`. A literal slot avoids both.

### T-140 / T-141

- The warning fires on `offset >= len`: `dblob.find` misses for `offset > len`, and at
  `offset == len` nothing can match either (review F-5). A negative `#offset` counts from the end
  of the file and does not warn. The result stays absent; only a `kDoPrint` line is added, and
  it goes to the monolog only (review F-1), like the older "offset key not found" warning next
  to it, which moved off the screen in the same commit. The monolog print is editor-only, so in
  the game the warning is silent.
- The guard sits before the first dereference of `ofile`, which is the offset-key form's
  `ofile.find`, not `getParam`.

### T-142 DPrint

- **Memo.** `_dDebugFlags` (a `DBasics` member, `null` default, so the table is created per
  instance) maps the effective name to its raw `Debug` value. The effective name is `_script`
  when present, else `GetClassName()`.
  - Copies, DTrigger's `T` namespace and DHub entries each get their own key, so nothing leaks
    between them.
  - Why that is safe: the API reference says `userparams()` is parsed once and cached, and later
    DN changes are not reflected. A per-instance memo is therefore no staler than the engine.
  - Instances are rebuilt on save/load and reload, and the memo goes with them.
  - Two places mutate the `userparams()` table. `DScript SFX.nut` 1697–1809 never writes a
    `…Debug` key. DHub's constructor does: a sub-Design-Note `Debug=1` becomes
    `DHub<Msg>Debug`. That merge finishes inside the constructor, and the key is first looked up
    at dispatch, so the memo still reads the merged value.
- **Foreign `this`.** The `DScript.DPrint` delegate can call `DPrint` on a non-`DBasics`
  instance, and the `_` operator calls it on an environment table. Those have no memo slot, so
  they keep the old uncached path.
- **Runtime writes to `userparams()`.** Writing `inst.userparams()["<Script>Debug"] <- 1` after
  the first stage print (an MCP-bridge trick) no longer turns Debug on; also run
  `inst._dDebugFlags = null`. No code in the repo writes a `…Debug` key after the first lookup.
- **Guards.** Only the per-activation prints got one: Stage 1, 2, 4A, 5. `DPrint()` with no
  message returns the flag without the `kIgnoreTimers` filter, so `if (DPrint()) DPrint(msg)`
  behaves exactly like `DPrint(msg)`. The ExclusiveMessage print (lane A's region) and the
  `OnTimer` body were not touched.

## Bench (`tools/dstest/BENCH.md`, section "After T-142")

| Scenario | before µs/msg | memo + guards µs/msg | `userparams`/msg | `DGetParamRaw`/msg |
|---|---|---|---:|---:|
| `DBaseTrap` subclass, typical DN | 59–65 | 44–48 | 6 → 2 | 7 → 3 |
| `DRelayTrap`, typical DN | 163–187 | 148–153 | 8 → 3 | 11 → 6 |
| `DRelayTrap`, no DN | 70–81 | 57–64 | 7 → 3 | 10 → 6 |

- The memo alone gave ~15 %.
- The guards gave another ~10 % on the `DBaseTrap` row; on the relay rows that gain is inside
  the noise.
- T-155 is not measurable under `sq`: the mock's path search is one `fopen`, and the runs were
  noisy.

## Tests

- New: `tests/test_dscript_dprint.nut` (11 characterization tests + 2 memo tests), five
  T-155/T-140/T-141 tests in `tests/test_dscript_fileop.nut`, and the T-163 test in
  `tests/test_hud_rotation.nut`.
- Mutation checks after the review fixes: memo switched off fails the memo test; `>` instead of
  `>=` fails the offset test; the default print mode fails both offset-warning tests.
- Moved: `tests/test_setqvar_blob.nut` (from `known_bugs/`).
- Ran (WSL Ubuntu 24.04):
  - dstest: 16 files, 0 failed.
  - `--load-only`: OK.
  - sqtest: all passed.
  - `python -m unittest discover -s tests -t .`: 47 OK.
  - `check_files.py --base HEAD~1` after each code commit: clean.
- Still red, unchanged: `known_bugs/test_copies_stale_script.nut` (lane A), `test_hud_compass_lean.nut`,
  `test_infrepeat_stop.nut`.

## Review follow-ups (`review-lane-b.md`, verdict merge)

| Finding | Done |
|---|---|
| F-1 offset warnings on screen | `0927344`: `ePrintTo.kMonolog`, both warnings; tests count monolog lines and assert no `TextMessage` |
| F-2 no test fails without the memo | `399db15`: `DGetParamRaw` override counts `…Debug` lookups, 3 messages, `Copies=2`: one per name |
| F-3 runtime `userparams()` Debug writes ignored | `DPrint` comment, §3.16, `OPEN_TASKS` T-142, this report: reset with `inst._dDebugFlags = null`; a test runs that reset |
| F-4 retry after eviction | Left as is: the next evaluation heals, and a test pins that |
| F-5 `#offset == len` silent | `0927344`: `>=`, tested with `#<file length>` |
| F-6 `GetQVar` → `BinGet` without `BinExists` | Not a defect by the reference (`Custom-API-reference_services.nut:530-531`: `BinGet` "returns null if no data with that name was found"), so no T-143. §7.10 gets a first-write step that would catch it if the engine disagrees |

## Unverified

- Everything in DromEd. Recipes: `CHANGES_AND_VERIFICATION.md` §3.16, §7.10, §13.2.
- That `squirrel.osm` really caches `userparams()` per instance for the instance's lifetime.
  T-142's equivalence depends on it, and the API reference is the only source. If DromEd turned
  out to refresh it after a DN edit, `Debug` would now need a `script_reload` to change.
- That the `DScript` table, and with it `_FileLocCache`, is rebuilt on every OSM reload.
- The real cost of `Engine.FindFileInPath`, which T-155 saves.
- T-124 against the real `Quest.BinSet` / `BinGet` (the mock's versions were used).
