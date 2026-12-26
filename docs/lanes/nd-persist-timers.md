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
   - `DPersistentSaveSimple` with `ClearAtNewGame=1` (the default) stamps the file name with
     `DTimestamp`. The manual says this ties the file to a playthrough, but `DTimestamp` is a
     **mission** QVar (`Quest.Set` default `kQuestDataMission`, `File&Blob.nut` `OnBeginScript` and
     `cDSaveHandler` constructor). If mission QVars reset at a mission change, mission 2 gets a new
     stamp and never finds mission 1's file, so the default setup carries nothing across missions.
     That is unverified and logged as **T-240** (E7 step 5). Proposed fix after E7: store
     `DTimestamp` as `kQuestDataCampaign`.
   - `cDSaveHandler`'s `[auto]` fingerprint includes the `.mis` name, so `DPersistentSave` only
     reads the current mission's record. Cross-mission use needs the same `DMissionFingerPrint` in
     every mission (**T-241**, confirmed by reading).

   A store that the engine writes into the savegame would roll back with the savegame. That is a
   different lifetime, not a better backend.

---

## T-224 — `Engine.SetTagBlock/GetTagBlock(…, kCampaignVar)` as the persistence backend

### What the docs say

| Question | Answer from the docs |
|---|---|
| Signature | `HRESULT SetTagBlock(string name, string field, string value, eWhichVarFile which = kMissionVar, int index = 0)`; `cMultiParm GetTagBlock(name, field, which, index)` (`Engine.txt`, `API-reference_services.txt`). `eWhichVarFile { kMissionVar, kGameSysVar, kCampaignVar }` = 0, 1, 2 (`Engine.txt` enum order). |
| What a tag block name / field is | Not defined in the API docs, but the release notes point to name = tag and field = sdesc label: 'added "Mission Game" field to the "DARKMISS" tag block' (likewise `RENDPARAMS` "Motion DB Res", `STAROBJVAR` "Star Orientation"). Every tag block named anywhere is an **engine-defined struct** with sdesc fields; the HWTL variant adds `HWTLPARVAR`. `ENVMAPVAR` / `SKYMODE` and the field label "Env Zone N" don't appear in the docs; they come from DScript's own `eDLoad` (`DSConfigDefault.nut`), i.e. from a `taglist_vals.txt` dump. E2 confirms the convention. |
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
  - **Danger:** with a wrong name, `GetTagBlock` returns `null` or `""`.
    - `SaveFile` skips only `""` (`data != ""`). A `null` would be passed to `SetEnvMapZone`.
    - An `""` result can't be told apart from a really empty zone, so the save strings would stay
      in place of the mission's real environment maps. ENVMAPVAR is a mission var, so they may
      also end up in any savegame made meanwhile (unverified).
    - The save strings already stay in slots that were empty before; that is current behaviour.
  - **Guard:** a `typeof == "string"` check isn't enough, because `""` passes it. Validate the
    name/field once per session by read-back: after `SetEnvMapZone(slot, Saves[slot])`,
    `GetTagBlock("ENVMAPVAR", "Env Zone " + slot)` must equal `Saves[slot]`. Only after that
    check passes, take the backups from `GetTagBlock`; otherwise keep the dump.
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

A second, cheaper explanation is possible as well. `SaveFile` passes an argument:
`Debug.Command("dump_tagblocks_vals", "DumpForBackups")` / `"NowSave"`. If that command treats its
argument as the output file name, as `dump_cmds` does with `event_name + ".dsav"`, then `SaveFile`
writes files called `DumpForBackups` / `NowSave` and never updates `taglist_vals.txt`. That would be
a plain code bug (**T-239**). E7 step 5 checks for those files.

---

## T-226 — `SetPeriodicTimer` for time-based Repeat / InfRepeat

### Current mechanism (`DScript Core.nut`)

- `DCheckParameters` (Delay branch) arms `SetOneShotTimer(_script+"Delayed", delay,
  "action,source,repeatsLeft,delay")` via `DSetTimerData`. The handle goes into `SetData(_script+"DelayTimer")`;
  `InfRepeat` stores the action for infinite repeats.
- Each `OnTimer` tick parses the payload, re-arms with `repeatsLeft - 1` (or `-1` for infinite), and
  runs `DoOn`/`DoOff`.
- The re-arm code exists twice: `DBaseTrap.OnTimer` and `DTrigger.OnTimer` (`T` namespace).
  `DHub.OnTimer` sets `_script` to the entry and calls `DBaseTrap`'s.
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

### Proposal (only if evals T1–T4, and T5 if run, come back as below)

Required results:
- `KillTimer` cancels the timer, both from outside and inside its own `OnTimer`, and also after a reload.
- Ticks continue after a reload with the same data.
- The first tick comes after one `period`.
- There are no catch-up bursts (if T5 was run).

Change, for **infinite** time repeats only:
1. In `DCheckParameters`: when `repeat == kInfiteRepeat` and `DScript.HasEngine("SqRootScript.SetPeriodicTimer")`
   (cached in a class-level slot), arm `SetPeriodicTimer(_script+"Delayed", delay, payload)` and
   mark it in a **separate** data key, `SetData(_script+"PeriodicRepeat")`.
   - Keep `InfRepeat` the integer action, as for timer repeats today.
   - Don't encode the marker in `InfRepeat`. A string `InfRepeat` means a frame registration in
     several places:
     - `DBaseTrap.OnBeginScript` and `DHub.OnBeginScript` would `PerMidFrame_ReRegister` a `"1P"`
       after every load, so the action would run every frame.
     - The T-38 guard (`GetData(InfRepeat) == ScriptAction`) would never match. `ExclusiveDelay`
       would then kill the timer while `InfRepeat` stays set, which wedges the trap.
     - `DStopInfRepeat` has a string branch for every-frame registrations.
2. In the two re-arm sites (`DBaseTrap.OnTimer`, `DTrigger.OnTimer`; DHub delegates): when
   `ar[2] == kInfiteRepeat` and `PeriodicRepeat` is set, don't re-arm. Saves made before the change
   carry a one-shot chain without the key, and those keep re-arming (old-save compatibility).
3. Clear `PeriodicRepeat` in each place that ends the repeat: `DStopInfRepeat`, `ExclusiveDelay`,
   and DHub `StopRepeat`. If `KillTimer` works on periodic handles, the kills themselves stay
   unchanged.
4. Tests:
   - An API 12 mock in `tools/dstest/engine/mock_api12_persist.nut` (a `SetPeriodicTimer` that
     re-queues itself in the virtual clock) with the semantics **the evals observed**.
   - One test each for DBaseTrap, DTrigger and DHub: API 11 vs API 12 produce the same tick count,
     data and stop behaviour, including a mid-run save/load and `ExclusiveDelay` with the same
     action (T-38).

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

## Inferred, not documented

These statements in this file are inference. Treat them as such until an eval confirms them:
- `Env Zone N` is a fixed-size char array (inferred from the hack's 63-character record).
- Campaign vars travel with the savegame (by analogy with campaign QVars; E6).
- `GetNext` keeps hidden global iteration state (inferred from the signature, which has no
  iterator argument; Q1 only checks the convention).
- Mission QVars reset at a mission change (T-240, E7).

## Further possibilities (outside this lane's scope, noted for the coordinator)

These use `Quest.GetAllVars` (API 10), so they belong on the **API-11 line**, not on
`newdark/v1.29`:

- A **QVar inspector** in `DScript_ModdingTools.nut` (editor-only): print `GetAllVars` for mission,
  campaign and unknown types, plus `kSharedBinTable`, `MissBinTables` and the `qvar_*` DHandler
  data. Today nothing shows a DScript author where a `$name` actually lives (T-187 tiers). A new
  script, so not done here.
- `DTrapDeleteQVar` wildcard (`Name=prefix*`) via `GetAllVars` + the shared bin table.
- T-218's eval batch could absorb E1–E4 and Q1 (all one-expression bridge evals).
