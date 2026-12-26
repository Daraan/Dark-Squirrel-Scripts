# Lane ND-P: NewDark 1.29 persistence, timers and QVar enumeration (T-224, T-226, T-229)

Branch `lane/nd-persist-timers`, forked from `newdark/v1.29` (2026-12-26). The brief: upgrade
existing functionality with API 12/13 calls behind `DScript.HasEngine`, keep API 11 unchanged.

**Result: no code changed.** For each item, the 1.29 docs either leave a semantic open that decides
correctness, or the API 12 call adds nothing that API 10/11 doesn't already offer. This file gives
the evidence, the evals that settle the open questions, and what to build once they are answered.
The evals are in [`CHANGES_AND_VERIFICATION.md` §19.2](../CHANGES_AND_VERIFICATION.md).

Sources: the shipped 1.29 `doc\` tree (`release_notes.txt`, `modders_notes.txt`, `new_commands.txt`,
`script\Engine.txt`, `script\script_notes.txt`, `squirrel_script\API-reference_services.txt`,
`npp\SquirrelOSM.xml`), and `DOC/squirrel_script/NewDark-1.29/` here.

---

## Two facts that change the picture

1. **`Quest.GetAllVars(type)` and the campaign bin store (`Quest.BinSet/BinGet/BinSetTable/
   BinGetTable/BinExists/BinDelete`) are API 10.** They are in `API-reference_services.txt` under
   "Available only in API version 10+"; the release notes list the bin store under v1.26 ("added
   campaign bin data store available to scripts"). DScript's minimum is API 11, so both are usable
   **today without feature detection**. DScript already uses the bin store for `kScalarCampaign` /
   `kNonScalar*` / `kCampaignBlob` QVars (`DScript Core.nut` `SetQVar`/`GetQVar`). It never calls
   `GetAllVars`.
2. **`DPersistentSave*` doesn't do campaign persistence. It does disk persistence.** The manual
   (`tools/odt_docgen.py`, section "DPersistentSave, DPersistentSaveSimple"): "Campaign-persistent state that survives
   *outside* the save game, so a choice made in mission 2 can still be seen in mission 8, or in a
   replay." The data lives in `taglist_vals.txt` / `*.dsav` files next to the installation:
   - It survives **loading an older savegame**: the player can't undo a recorded event by reloading.
   - `cDSaveHandler` keeps 8 fingerprinted slots, so it survives a **new game** and holds records
     for other FMs.
   - `DPersistentSaveSimple` with `ClearAtNewGame=1` ties the file to a playthrough through the
     `DTimestamp` mission QVar.

   A store that the engine writes into the savegame would roll back with the savegame. That is a
   different lifetime, not a better backend.

---

## T-224 — `Engine.SetTagBlock/GetTagBlock(…, kCampaignVar)` as the persistence backend

### What the docs say

| Question | Answer from the docs |
|---|---|
| Signature | `HRESULT SetTagBlock(string name, string field, string value, eWhichVarFile which = kMissionVar, int index = 0)`; `cMultiParm GetTagBlock(name, field, which, index)` (`Engine.txt`, `API-reference_services.txt`). `eWhichVarFile { kMissionVar, kGameSysVar, kCampaignVar }` = 0, 1, 2 (`Engine.txt` enum order). |
| What a tag block name / field is | Not defined. Every tag block named anywhere is an **engine-defined struct** with sdesc fields: `ENVMAPVAR` ("Env Zone N", the editor's Mission Variables → "Environment Maps"), `DARKMISS` ("Mission Game"), `RENDPARAMS` ("Motion DB Res"), `STAROBJVAR`, `SKYMODE`, the HWTL variant's `HWTLPARVAR`. It's unknown whether `name` takes the tag (`ENVMAPVAR`) or the dialog label, and whether `field` takes the sdesc label (`Env Zone 63`). |
| Arbitrary names / fields | Nothing says new blocks or fields can be created. `value` is a string parsed into the field's sdesc type, so a field holds what its struct allows. A string field such as `Env Zone N` is a fixed-size char array, which is why the current hack has 63 characters per slot. |
| Which blocks are campaign vars | Not listed anywhere. `modders_notes.txt` only mentions that "campaign data/vars modification after returning from game mode" was an editor bug. `dump_tagblocks` writes the block list to `taglist.txt` (DromEd); whether that shows the var file is unknown. |
| When the campaign var file is written | Not documented. By analogy with campaign QVars it most likely travels in the savegame and between missions. That would make it roll back with savegames (see "Two facts" above). |
| `index` | Not documented (probably for blocks that are arrays). |

### Verdict

No safe mapping exists on current evidence:

- `SetTagBlock(…, kCampaignVar)` can at best write an **existing** campaign field. No documented
  campaign field holds free text.
- If campaign vars are saved with the game, then using them changes the user-visible lifetime of
  `DPersistentSave` (it survives a reload today).
- The review's "not unlocked: file writing" stands. 1.29 still has no way to write a file from
  Squirrel, so the dump hack remains the only disk channel.

For authors who *want* savegame-consistent cross-mission state, DScript already offers it at API 11:
`DTrapSetQVar` with a campaign type (`kScalarCampaign`, `kNonScalarCampaign`, `kCampaignBlob`)
stores in the campaign bin store. The manual should point to that from the DPersistentSave section
(proposal P-3 below).

### What 1.29 *could* still improve here (after evals E2/E5)

- **P-1 (small, after E2):** in `cDSaveHandler.SaveFile`, read the eight backup values with
  `Engine.GetTagBlock("ENVMAPVAR", "Env Zone " + slot)` instead of the `DumpForBackups` dump +
  `getParamsWithPrefix` parse. That is one `dump_tagblocks_vals` less per write, and the backup
  values no longer depend on the dump's line endings (T-154). The load path still has to parse the
  file, because earlier sessions' data exists only there.
  - **Danger:** a wrong name returns `null` or `""`. `SaveFile` skips empty backups, so the save
    strings would stay in env zones 56-63 in place of the mission's real environment maps until
    the next mission load.
  - **Guard:** only use the result when `typeof == "string"`; fall back to the dump otherwise.
  - Detect with `HasEngine("Engine.GetTagBlock")`.
- **P-2 (only if E5/E6 show a campaign-var string field that survives save/load the way the disk
  file does):** don't replace the file. Instead make a second, savegame-consistent backend
  selectable per script. Today `kCampaignBlob` QVars already do this, so P-2 is likely never needed.
- **P-3 (docs, no engine dependency):** in the manual's DPersistentSave section, add one line:
  "For cross-mission state that should follow the savegame, use `DTrapSetQVar` with a campaign
  type." In `KNOWN_ISSUES.md`, keep the persistence row as is.

### The eval that matters more than all of 1.29: E7

`new_commands.txt` opens with "Most commands are only available in DromEd", and
`dump_tagblocks_vals` is in that list. If `Debug.Command("dump_tagblocks_vals")` does nothing in
`Thief2.exe`, then `cDSaveHandler` can't write anything outside the editor, on 1.27 as well as 1.29.
`DPersistentSaveSimple` uses `dump_cmds`, which has the same question. Check this first.

---

## T-226 — `SetPeriodicTimer` for time-based Repeat / InfRepeat

### Current mechanism (`DScript Core.nut`)

- `DCheckParameters` (Delay branch) arms `SetOneShotTimer(_script+"Delayed", delay,
  "action,source,repeatsLeft,delay")` via `DSetTimerData`. The handle goes into `SetData(_script+"DelayTimer")`;
  `InfRepeat` stores the action for infinite repeats.
- Each `OnTimer` tick parses the payload, re-arms with `repeatsLeft - 1` (or `-1` for infinite), and
  runs `DoOn`/`DoOff`.
- The same re-arm code exists three times: `DBaseTrap.OnTimer`, `DTrigger.OnTimer` (`T` namespace)
  and `DHub.OnTimer` (per entry).
- Killers:
  - `ExclusiveDelay`: `KillTimer(GetData(DelayTimer))`, with the T-38 exception.
  - `DStopInfRepeat`: `KillTimer(ClearData(DelayTimer))`.
  - DHub `<Msg>StopRepeat`.
  - T-123: the inverse message stops an infinite repeat before Count / Capacitor can swallow it.
- One-shot timers and their string payload survive save/load (engine-persisted). Per-frame `nF`
  delays use `DHandler.PerFrame_Register`, a separate path that this change wouldn't touch.

### What is unknown about `SetPeriodicTimer`

Only the signature exists (`SquirrelOSM.xml`):
`timer_handle SetPeriodicTimer([ObjID to,] string name, float period, cMultiParm data = null)`.
Release note v1.28: "added SetPeriodicTimer … for Squirrel scripts". Everything below is unknown:

| Semantic DScript relies on | Known? |
|---|---|
| Cancel with `KillTimer(handle)` | No. Our own reference marks it "presumably", and `KillTimer` is documented as "remove a timer that has not yet fired". |
| Cancel from inside its own `OnTimer` | No |
| Survives save/load, keeps period and data | No. If it doesn't, an infinite repeat silently stops at the first reload, which is a regression. |
| Handle still valid for `KillTimer` after a reload (DScript keeps it in `SetData`) | No |
| First tick after `period` (not immediately) | No |
| Catch-up behaviour after a pause or long frame (bursts?) | No |
| Same `message().name` / `.data` on every tick | Probably, but untested |

### Verdict

Switching can't be shown to preserve semantics, so nothing was switched. Even with good eval
results the gain is small: one `SetOneShotTimer` + one `SetData` per tick, and no drift. Finite
repeats need a per-tick countdown. The periodic payload is fixed, so a finite repeat would need an
extra `SetData` counter per tick, which costs what it saves. **Finite repeats should stay on
one-shot timers regardless.**

### Proposal (only if evals T1–T5 all come back as below)

Required results:
- `KillTimer` cancels the timer, both from outside and inside its own `OnTimer`, and also after a reload.
- Ticks continue after a reload with the same data.
- The first tick comes after one `period`.
- There are no catch-up bursts.

Change, for **infinite** time repeats only:
1. In `DCheckParameters`: when `repeat == kInfiteRepeat` and `DScript.HasEngine("SqRootScript.SetPeriodicTimer")`
   (cached in a class-level slot), arm `SetPeriodicTimer(_script+"Delayed", delay, payload)` and
   store `InfRepeat` as `ScriptAction + "P"`. Today it is the integer action, or `"<action>F<key>"`
   for per-frame repeats.
2. In the three `OnTimer`s: when `ar[2] == kInfiteRepeat` and `InfRepeat` ends in `"P"`, don't re-arm.
   Saves made before the change carry a one-shot chain, and those keep re-arming (old-save compatibility).
3. In `DStopInfRepeat` / `ExclusiveDelay` / `StopRepeat`: leave them unchanged if `KillTimer` works
   on periodic handles. Teach the T-123 `started` decode and `DFrameIsOff` the `"P"` suffix: today
   `typeof started == "string"` means per-frame, so `"1P"` must not be read as per-frame.
4. Tests:
   - An API 12 mock in `tools/dstest/engine/mock_api12_persist.nut` (a `SetPeriodicTimer` that
     re-queues itself in the virtual clock) with the semantics **the evals observed**.
   - One test per site (DBaseTrap, DTrigger, DHub): API 11 vs API 12 produce the same tick count,
     data and stop behaviour, including a mid-run save/load.

   A mock with invented semantics would only test itself, which is why nothing was mocked yet.

---

## T-229 — `Quest.GetFirst/GetNext` for QVar enumeration

### Existing functionality checked

| Candidate | Lists engine QVars? |
|---|---|
| `DScript.Quest` (`Core` `DScript.Quest <-`) | No. It is the trigger *subscription* registry (`Triggers[instance] = [names]`), and `QuestChange` is called by `SetQVar` |
| `MissBinTables` cleanup (`DScriptHandler.OnBeginScript`) and `DeleteQVar` | No. They track and delete **bin** entries (`Quest.Bin*`), which `GetFirst/GetNext` don't enumerate |
| `DTrapDeleteQVar` | Deletes one named variable |
| `DStackToQVar` | Writes one QVar (`Quest.Set`) |
| `DScript_ModdingTools.nut` (`DTestTrap.DumpTable`, `DSpy`, …) | No QVar dump exists (only a commented-out `print(Quest.BinGetTable(kSharedBinTable))`) |

### Verdict

There is no existing functionality to upgrade. For any future enumeration need (a QVar dump in
`DTestTrap`, wildcard delete in `DTrapDeleteQVar`), use **`Quest.GetAllVars(type)`**. It is API 10,
returns a fresh table in one call, and needs no detection. `GetFirst/GetNext` is strictly worse:
- it keeps hidden global iteration state (`GetNext` has no iterator argument, so a nested or
  interleaved walk breaks);
- it needs `string()` / `int_ref()` out-parameters;
- it exists only from API 12.

Neither should be used for "cleanup", because DScript's own non-integer QVars live in the bin store
and in `DHandler` data, not in engine QVars. Eval Q1 only records the calling convention for the reference.

---

## Further possibilities (outside this lane's scope, noted for the coordinator)

- A **QVar inspector** in `DScript_ModdingTools.nut` (editor-only): print `GetAllVars` for mission,
  campaign and unknown types, plus `kSharedBinTable`, `MissBinTables` and the `qvar_*` DHandler
  data. Today nothing shows a DScript author where a `$name` actually lives (T-187 tiers). A new
  script, so not done here.
- `DTrapDeleteQVar` wildcard (`Name=prefix*`) via `GetAllVars` + the shared bin table.
- T-218's eval batch could absorb E1–E4 and Q1 (all one-expression bridge evals).
