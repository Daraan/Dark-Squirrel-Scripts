# DScript V2 — Open Tasks

**Snapshot:** branch `DScript-2`, working tree at commit `d00d10f` (Initial V2 Pre-Alpha) · reviewed 2026-08-02
**Re-verified:** 2026-08-04, after merging `origin/DScript-2` (commit `155c111`), which brought in 76
commits of previously-diverged `Scripts-in-progress` history. That merge only touched
`DSConfigDefault.nut`, `DScript File&Blob.nut`, `DScript Overlays.nut`, `DScript SFX.nut`,
`DScript_ModdingTools.nut`, `obj/DumpAllModels.cmd`, `strings/SuspParm.str`, and deleted `DScript.nut`
/ `DSEditorScripts.nut`; it added `DSConfigFix Example.nut` / `DSConfigMyFM Example.nut` and a
`DOC/squirrel_script/` reference dump. `DScript Core.nut` and `DScript General.nut` are byte-for-byte
unchanged, so every finding below that cites those two files is still accurate as originally written.
Rows touching the changed files have been re-checked and updated in place; see each row's note.
**Scope:** active V2 files only. Nothing in `backup/`, and nothing in the legacy files (see T-01).
**Status re-verified:** 2026-08-18 on branch `worktree-review-fixes`. Every row was re-checked against
the code rather than against the rollout report: 40 rows that were fixed on this branch but still read
`☐` now carry their commit, and one row that *claimed* to be fixed (T-17) was not. New findings from
that pass — including one regression the T-94 fix woke up — are in **Group J**. Nothing on this branch
has run in DromEd; every `☑` there means "fixed by reading", not "verified".

> Read [`../CLAUDE.md`](../CLAUDE.md) first — it has the file map, the class hierarchy, and the
> repo gotchas (`grep -a`, mixed encodings, load order). This file is only the task list.

## Status legend

| Mark | Meaning |
|---|---|
| ☐ | Open, not started |
| ◐ | In progress |
| ☑ | Done — move the row to the bottom of its table and note the commit |
| ⊘ | Won't fix / accepted — say why |

**Priority:** **P0** blocks all testing · **P1** crash or feature is dead · **P2** wrong behaviour,
feature still usable · **P3** polish, cleanup, docs

## Head-start for a new session

1. `git log --oneline -3` — confirm nothing landed since the snapshot above; if it did, re-verify
   line numbers before trusting them.
2. Line numbers here are from the snapshot. Confirm with `grep -an "<symbol>" "DScript Core.nut"`
   (the `-a` is mandatory — see CLAUDE.md).
3. Logic can be tested offline with `tools/dstest/` (see CLAUDE.md → Verification); add a test for
   the fix there. Engine behaviour is verified only in DromEd via `script_reload` — never report a
   change as "verified" before that.
4. Work groups top-down. T-01 (legacy files shadowing V2) is **resolved** as of the 2026-08-04
   merge — start with Group B instead.

---

## Group A — Packaging & repo hygiene (P0)

Blocks everything else.

| ID | Priority | Location | Problem | Suggested fix | Status |
|---|---|---|---|---|---|
| T-02 | P1 | `DSConfigDefAutoTxt.nut` vs `DSConfigDefault.nut:117-231` | `enum eDAutoTxtRepl`, `gDModTable`, `gDTexTable` declared verbatim in both. Duplicate `enum` may be a hard compile error; duplicate `<-` silently overwrites. *(Line range shifted from 119-228 by the 2026-08-04 merge; `DSConfigDefAutoTxt.nut` itself is untouched, block content unchanged.)* | Keep one. Recommend: strip the AutoTxt block out of `DSConfigDefault.nut`, keep the dedicated file | ☑ done `2ca17b2` |
| T-03 | P2 | `DSConfigFix.nut:6`, `DSConfigMyFM.nut:1` | `const kReplyMessage` declared in both files — still true, both files unchanged by the 2026-08-04 merge. That merge did add sibling `DSConfigFix Example.nut` / `DSConfigMyFM Example.nut` files that gesture at a fix (the Fix example shows overriding via a *different*, commented-out constant name; the MyFM example uses `kOverwriteConstant` instead of colliding on `kReplyMessage`), but the two real config files were not updated to match their own examples | Decide which layer owns it; the other should demonstrate override syntax in a comment — the new Example files are a template for this, not yet applied | ☑ done `2ca17b2` — Fix layer owns it, MyFM shows the syntax in a comment |
| T-04 | P3 | `DScript Core.nut:3` | `#include DConfigDefault.nut` — file is actually `DSConfigDefault.nut`. The comment block in that file proposes `DConfigDefault`/`DConfigMod`/`DConfigThisFM` while reality is `DSConfig*` | Settle the naming scheme, update both | ◐ the comment in `Core.nut:3` now names the real file; the `DConfig*` vs `DSConfig*` scheme itself is still undecided — renaming files is packaging, not a comment fix |
| T-05 | P3 | `.gitignore` | `backup\` and `obj\` use backslashes; git does not treat `\` as a separator, so neither directory is actually ignored | Change to `backup/` and `obj/` | ☑ done `2ca17b2` (both dirs are already tracked, so this only affects new files) |
| T-01 | P0 | repo root | ~~`DScript.nut` (v0.42a monolith), `DSEditorScripts.nut`, `DT2UndercoverWeapons.nut` redefine **~29 V2 class names**~~ — **resolved 2026-08-04.** The upstream merge (commit `155c111`) deleted `DScript.nut` and `DSEditorScripts.nut` outright. A repo-wide scan of every root `.nut` file's top-level `class` names after the merge found **zero duplicates**. `DT2UndercoverWeapons.nut` is still present but only ever defined `BlackJack`/`Sword`/`Arrow` — it never collided with a V2 class name, so it was miscounted in the original "~29" figure | None needed for the shadowing bug. `DT2UndercoverWeapons.nut` **stays** in the root: its own header says it is the companion file for `DImUndercover` ("INCLUDE it in your map if you do"), so it is opt-in, not legacy. Documented as such in the README file-set table instead of being moved | ☑ |

---

## Group B — Undefined variables (P1, throws at runtime)

Each is a one-word edit. Every row here kills a feature outright.

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-10 | P1 | `DScript Core.nut:1707,1709` | `local inter = …` then `if (!intern)` / `Reply(intern)`. Kills `OnDPingBack` whenever `msg.data` is set — i.e. the entire `/` chain operator | `intern` → `inter` | ☑ fixed `9c28ae0` — pending DromEd |
| T-11 | P1 | `DScript Core.nut:1344` | `^%anchor%name` branch: locals are `str2`, code reads `div_str[1]` (out of scope) | `str = str2[2]` — check the intended split semantics | ☑ fixed `a2bfd3f` — pending DromEd |
| T-12 | P1 | `DScript Core.nut:1473` | Same bug in the `->%anchor%Prop:Field` branch | as above | ☑ fixed `a2bfd3f` — pending DromEd |
| T-13 | P1 | `DScript Core.nut:2645` | `DGetParam(_entry + "Delay")` — loop variable is `entry` | `_entry` → `entry` | ☑ fixed `52652a7` — pending DromEd |
| T-14 | P1 | `DScript Core.nut:2639, 2671` | `if (!val && …)` — `DHub.OnBeginScript` / `OnResetCount` iterate `foreach (k, v …)`; `val` undefined | rename loop var or use `v` | ☑ fixed `52652a7` — pending DromEd |
| T-15 | P1 | `DScript General.nut:161` | `vrom = from` — typo for `vfrom`, creates a global instead of setting the raycast origin. `DHitScanTrap` with a vector `From` is dead | `vrom` → `vfrom` | ☑ fixed `3275138` — pending DromEd |
| T-16 | P1 | `DScript General.nut:441` | `::PlayerID()` — `PlayerID` is an integer, called as a function. `DNotSuspAI.OnDamage` throws | drop the `()` | ☑ fixed `58d8028` — pending DromEd |
| T-17 | P1 | `DScript SFX.nut:1055` | `DRenameItem.OnCreate` references `DN`, not a parameter of `OnCreate` | use `userparams()` | ☑ fixed `ce09f01` — the earlier pass renamed the class but left the bare `DN`; pending DromEd |
| T-18 | P1 | `DScript SFX.nut:1409` | `::StackToQVar()` — root-table lookup of an instance method | drop the `::` | ☑ fixed `58d8028` — pending DromEd |
| T-19 | P1 | `DScript Core.nut:1165-1166` | reads `getconsttable().MissionsConstants`; `DSConfigDefault.nut:72` (was `:71` before the 2026-08-04 merge) defines `MissionConstants`. `$`-operator fallback never resolves. `DScript_ModdingTools.nut:818` (was `:821`) spells it correctly | fix Core to `MissionConstants` | ☑ fixed `a2bfd3f` — pending DromEd |

---

## Group C — Parsing & operator logic (P1/P2)

Bugs in `DCheckString` and friends. These affect *every* script, because all Design Note parameters
flow through here.

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-20 | P1 | `DScript Core.nut:1123-1132` | `]objs]links` operator: `::split(str,"]")` — Squirrel `split` **drops empty tokens**, so parts land at `s[0]`/`s[1]`, but code uses `s[1]`/`s[2]`. Worse, `s[2]` is dereferenced at :1125 *before* the `s.len() != 3` guard | reindex to `s[0]`/`s[1]`; move the length guard above the deref | ☑ fixed `a2bfd3f` — pending DromEd |
| T-21 | P1 | `DScript Core.nut:1879` | `if (cond1.len() != cond2.len)` — missing `()`, compares int to closure, always true. `DCheckCondition` with `==` always takes the not-equal path | `cond2.len()` | ☑ fixed `9c28ae0` — pending DromEd |
| T-22 | P2 | `DScript Core.nut:459` | `if ( !objset.len() == cur_idx )` parses as `(!objset.len()) == cur_idx` → true only at `cur_idx == 0`. `&<LinkType` net traversal stops after one hop | intended test is `objset.len() != cur_idx + 1` | ☑ fixed `e346875` — pending DromEd |
| T-23 | P2 | `DScript Core.nut:453, 485` | `if (!objset.find(x))` — index `0` is falsy, so the first set member is never seen as already-present (duplicate append / infinite path). `ObjectsInPath:467` does it right with `== null` | use `== null` | ☑ fixed `e346875` — pending DromEd |
| T-24 | P2 | `DScript Core.nut:1379` | `objset[Data.RandInt(0, objset.len())]` — `RandInt` is inclusive → can overrun by one | `objset.len() - 1`; guard empty set | ☑ fixed `a2bfd3f` — pending DromEd |
| T-25 | P2 | `DScript Core.nut:492` | `ObjectsLinkedFromSet(onlyfirst)` returns `[foundobjs[0]]` without an empty check | return `[]` when empty | ☑ fixed `e346875` — pending DromEd |
| T-26 | P3 | `DScript Core.nut:1083` | `if (str[1] == '|')` can index past the end for a 1-char `"["` parameter | length guard | ☑ fixed `a2bfd3f` — pending DromEd |
| T-27 | P3 | `DScript Core.nut:1370` | `+-` subset removal is O(n·m) and leaves a `.map` TODO; duplicates from `+` are deliberately not removed (documented decision) | optional | ⊘ |
| T-28 | P1 | `DScript Core.nut:1103` | `&%anchor%LinkKind` branch: `DivideAtNext(str.slice(1), '%')` passes a **char literal** (integer), but `DivideAtNext` calls `str.find(char)`, which requires a string → runtime type error, the whole `&%…%` re-anchor syntax throws. `DivideAtNext`'s own doc comment warns "for strings it must be \"char\"". Found by `tools/dstest/tests/test_dscript_operators.nut` | `'%'` → `"%"` (dstest: `&%anchor%LinkKind follows links from another anchor`) | ☑ fixed `dd41a1a` — pending DromEd |
| T-120 | P1 | `DScript Core.nut:924,926,929,939` | `DScript.DeleteQVar` calls `Quest.BinGetTable` / `BinGet` / `BinExists` / `Get` **without `::`** — inside a DScript-table function the bare name resolves to `this.Quest`, which since `DScript.Quest <-` (Core:2956, the trigger registry) shadows the engine service. Line 929 runs unconditionally, so **every `DeleteQVar` call throws** "the index 'BinExists' does not exist" — `DTrapDeleteQVar` is dead. The sibling `GetQVar`/`SetQVar` already use `::Quest` throughout. Found by `tools/dstest/tests/test_dscript_qvar.nut` | prefix the four calls with `::` (dstest: `DTrapDeleteQVar deletes the QVar`, `DScript.DeleteQVar returns the deleted value`) | ☑ fixed `e3104a2` — pending DromEd |
| T-29 | P1 | `DScript Core.nut:1381-1382` | `+` combine operator: `::split(str,"+")` then `ar.remove(0)` — written for a split that keeps the leading empty token, but NewDark `split()` **drops** empty tokens (the same premise T-20's fix reindexed for), so `remove(0)` deletes the **first real entry**: `"+A+B"` applies only `B`. Hits every `+` user, e.g. `DCopyPropertyTrapProperty="+P1+P2"` silently skips `P1`. Found by `tools/dstest` after aligning its `split()` shim with the engine's drop-empties behavior. NOTE: T-20's fix and this row share the drop-empties premise — one DromEd check of `split("]a]b","]")` settles both; if the engine in fact keeps empties, revert T-20's reindex instead and drop this row | `ar.remove(0)` → `if (ar.len() && ar[0] == "") ar.remove(0)`: strips index 0 only when it is the empty token, so `"+A+B"` → `[A…, B…]` whichever way the engine's `split()` behaves (T-20 still needs that DromEd check). A value without the leading `+` (`"A+B"`) never reaches this branch and is unchanged (dstest: `+A+B combines every entry`, `+- removes a subset`, `DStackToQVar fires on Contained`, `DCopyPropertyTrap: Source/[me] redirect`) | ☑ fixed `5a54e52` — pending DromEd |
| T-94 | P2 | `DScript Core.nut:1414` (`{` distance op), `DScript_ModdingTools.nut:266, 330` | NewDark `split()` matches multi-char separators as one literal substring, not a char set — these calls never split, the whole string came back as one token. Found in-game 2026-08-13 via the `<x,y,z>` vector operator (fixed same day) | `{` header now scanned by hand; ModdingTools sites use a new keep-empties `DSplitSet` helper (their `i=1` loop starts expect the leading empty token). The fourth candidate at `:722` is inside the dead `/* DImportObj */` comment block — no fix needed. Raw bracket census of `check_files.py` shifted on Core (comment/string bytes); comment-and-string-aware balance verified 0/0/0. **Reopened and re-closed 2026-08-18** — the sweep missed four more sites: `Core:2712` (`"=;"`, DHub sub-DesignNotes), `Core:2894` (`":;"`, `InitQVarFromProp`) and `SFX:1169, 1201` (`"[,]"`, `DTweqDevice` joints, see T-113). All four now use the new `::DScript.SplitAny` helper | ☑ pending DromEd verification |

---

## Group D — State, persistence & framework (P1/P2)

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-30 | P1 | `DScript Core.nut:2887` | `RepeatForCopies(::callee(NAME, NEW, OLD))` **invokes** `CheckQuest` instead of passing it → unbounded recursion on any subscribed QVar change | `RepeatForCopies(::callee(), NAME, NEW, OLD)` | ☑ fixed `499306d` — pending DromEd |
| T-31 | P1 | `DScript General.nut:703` | Same shape: `RepeatForCopies(::callee(DN))` in `DImUndercover.DoOff` | `(::callee(), DN)` | ☑ fixed `58d8028` — pending DromEd |
| T-32 | P2 | `DScript SFX.nut:228` | `RepeatForCopies(OnTimer)` passes the bound method; framework comment explicitly warns to use `::callee()` | `::callee()` | ☑ fixed `58d8028` — pending DromEd |
| T-33 | P2 | `DScript Core.nut:2318 / 2332` | Mission-init reads `"MissionInizialzed"`, writes `"MissionInitialized"` → block re-runs on every load. `DScript Core.nut:2802` reads the same misspelling | pick one spelling, use a const | ☑ fixed `47878c4` — pending DromEd |
| T-34 | P2 | `DScript Core.nut:2320` vs `864-876` | Cleanup reads bin table `"MissBinTables"`; `SetQVar` writes `"MisBinTables"`. Mission-scoped bin tables are never purged between missions | one name, ideally a const in `DSConfigDefault.nut` | ☑ fixed `9f47b50` — pending DromEd |
| T-35 | P2 | `DScript SFX.nut:339` | `SetData(SetOneShotTimer(…))` — one argument; the timer handle is passed as the data *name* | `SetData("Active", SetOneShotTimer(…))` | ☑ fixed `d2419a0` — pending DromEd |
| T-36 | P3 | `DScript Core.nut:2340` | `CreateHashKey` = `format("%04u%s", self, _script)`; `%u` on a negative archetype ID, and IDs >9999 break the fixed width → collisions (`obj 1234`+`"5X"` vs `obj 12345`+`"X"`) | use a separator, e.g. `"%d|%s"` | ☑ fixed `47878c4` — now `"%d_%s"`; pending DromEd |
| T-37 | P3 | `DScript Core.nut:1607` | Known limitation: Count/Capacitor data is initialised in the editor only, so runtime-created objects never get counters | needs a design decision — a lazy init on `BeginScript` with a one-shot lock was sketched but rejected on memory grounds | ☑ fixed `9c28ae0` — `ConstructParameters` re-inits at runtime; pending DromEd |
| T-38 | P3 | `DScript Core.nut:2260` (`DCheckParameters`) | Author's own TODO: does `ExclusiveDelay` + infinite repeat cancel without restarting? | verify in DromEd | ☐ still a DromEd question, not a code defect — nothing to change until it is answered |
| T-39 | P3 | `DScript Core.nut:2410` | `PerMidFrame_DoUpdates` hard-references `DHudObject.pos_vector`, coupling Core to `DScript SFX.nut`; throws every frame if SFX isn't shipped | move the vector to `DScriptHandler`, or guard | ☑ fixed `47878c4` — guarded by `"DHudObject" in ::getroottable()`; pending DromEd |

---

## Group E — Individual scripts (P1/P2)

| ID | Priority | Script | Location | Problem | Fix | Status |
|---|---|---|---|---|---|---|
| T-40 | P1 | `DHub` | `DScript Core.nut:3018+` | Declared non-functional in the file header; confirmed by T-13/T-14 plus `DGetParamRaw` name-mangling that assumes `_script` is always a prefix of `par` | fix T-13/T-14 first, then re-review the whole class. For the rewrite: `StopRepeat` (`OnMessage`, `…StopRepeat` branch) clears `<entry>InfRepeat` without deregistering a per-frame repeat — pre-existing; before T-147 the next frame then ran On, since T-147 an Off repeat keeps running Off. Deregister there (or call `DStopInfRepeat`) | ☑ `c9ce8a0`, pending DromEd — `tests/test_dhub.nut` (42 tests; review fixes `0121cca`, `7b46116`, `d5c20e8`). Rewrite per [design](lanes/dhub-rewrite.md) D1-D12: entry registry `_hub` built in `ConstructParameters` (a `DHub<x>` key is an entry when its value contains `=` and `<x>` is not a parameter name), entry strings split at `;` then at the first `=`, `userparams()` no longer written, lookups top-level `DHub<Msg><Param>` → entry string → `DHub<Param>` (`DHubRelay` for `TOn`) → built-in; direct dispatch without On/Off; `ConstructSlots` per entry (game mode keeps values); `StopRepeat` via `DStopInfRepeat` (the F-4 note); `OnBeginScript` re-registers per-frame repeats (T-70 format; threw after a load); `OnTimer` returns after its own timers; `_script` restored on a throw. `DHubCopies` is invalid (editor error). `DelayMax` deferred (T-210) |
| T-41 | P1 | `DImUndercover` | `DScript General.nut:569, 593, 598, 616, 622, 638, 650-658` | `if (modes | N)` — bitwise OR, non-zero for any `modes`. **Every mode always applies**; `DImUndercoverMode` has no effect | `|` → `&` throughout | ☑ fixed `58d8028` — pending DromEd |
| T-42 | P1 | `DImUndercover` | `DScript General.nut:588 / 647` | The `else // Use Custom Metas only` is attached to `if (alertness < 2)`, not to the `UseMetas` check → metas only apply to *already-alerted* AIs, the opposite of intent | re-nest against `DGetParam(_script+"UseMetas")` | ☑ fixed `58d8028` — pending DromEd |
| T-43 | P1 | `DTeleportPlayerTrap` | `DScript SFX.nut:1300-1303` | `if (!dest)` branches inverted → computes `Object.Position(victim) + null` when no offset is set | swap the branches | ☑ fixed `58d8028` — pending DromEd |
| T-44 | P1 | `DTPBase` | `DScript SFX.nut:1277-1279` | `local x = ("DTpX" in DN)? x = DN.DTpX : 0;` — `y` and `z` also assign to `x`, each reads its own uninitialised local. `DTpY`/`DTpZ` are dead | rewrite the three lines properly | ☑ fixed `58d8028` — pending DromEd |
| T-45 | P1 | `DPortal` | `DScript SFX.nut:1377` | `if (dest == false)` but `GetTeleportVector()` returns `null` → the ScriptParams-destination fallback never runs | `if (dest == null)`, or return `false` consistently | ☑ fixed `58d8028` — pending DromEd |
| T-46 | P2 | `DDrunkPlayerTrap` | `DScript SFX.nut:1205` | Re-serialises the timer payload in the wrong order: writes `(…, Length, Length, FadeInTime, …)` into slots read as `(…, Length, FadeInTime, FadeOutTime, …)`. After tick 1 the fade values are corrupt. `:1212` also reads `Length` where `FadeInTime` is meant | rewrite using the `eDrunkData` enum for both read and write | ☑ fixed `58d8028` — read and write both use `eDrunkData`; pending DromEd |
| T-47 | P2 | `DAddScript` | `DScript General.nut:331` | Slot check accepts the slot if the archetype has *any* `Script 3`, rather than checking it matches `newscript` | compare against `newscript` | ☑ fixed `3eb95f6` — pending DromEd |
| T-48 | P2 | `DStackToQVar` | `DScript General.nut:404` | Hard-codes `"DStackToQVarVar"` instead of `_script + "Var"` → breaks under `Copies` and in subclass `DModelByCount` | use `_script` | ☑ fixed `3eb95f6` — pending DromEd |
| T-49 | P2 | `DObjectPanTo` (renamed from `DFocusOverTime` by the 2026-08-04 merge; same class) | `DScript SFX.nut:276, 308, 362` | Author's acknowledged `#BUG`: removing a viewer inside its own `foreach` skips an element, and desyncs the parallel `offset` array | collect removals in a second array, apply after the loop | ☑ fixed `58d8028` — removals collected, applied after the loop; pending DromEd |
| T-50 | P2 | `DRay` | `DScript SFX.nut:74` | Property field name `" Max time"` has a leading space (`"Min time"` does not) | verify against the real property name in DromEd | ☑ fixed `ce09f01` — `Set` now uses the same `"Max time"` the `Get` reads. **Confirm the real field name in DromEd** — if the engine wants the leading space, the `Get` is the wrong one |
| T-51 | P3 | `DRay` | `DScript SFX.nut:99-103` | Author's "important TODO": particle-count scaling maths is self-cancelling (`extra + d - extra = d`, so `d/n == 1`). Needs old-vs-new value comparison | per the inline note | ☐ |
| T-52 | P3 | `cDIngameLogOverlay` | `DScript Overlays.nut:41, 70` (2nd occurrence was `:73` before the 2026-08-04 merge) | `Y = SizeX.tointeger() + Y` — should be `SizeY`. Negative-Y log positioning is wrong (duplicated in constructor and `OnUIEnterMode`). *Also new since that merge:* the `kIngameLogAlpha` constant was renamed to `kGameLogAlpha` (cosmetic, all call sites updated together), and the `UpdateTOverlaySize` call inside `DrawTOverlay` (`:87`) is now commented out — worth confirming in DromEd whether the background box still resizes correctly, since nothing else appears to size it after creation | `SizeY`; also de-duplicate the two identical blocks | ☑ fixed `43de2e6` — pending DromEd |

---

## Group F — Debug leftovers & dead code (P2/P3)

Do this before any performance work — `DCheckString` is the hottest function in the framework.

| ID | Priority | Location | Problem | Status |
|---|---|---|---|---|
| T-60 | P2 | `DScript Core.nut:1222, 1242, 1289, 1294, 1426` | Unconditional `print()` inside `DCheckString`, called for every parameter of every script | ☑ done `29f3bb7` |
| T-61 | P3 | `DScript Core.nut:1596-1597` | `if (this.getclass().getbase() == "DTrigger") print("yohoho")` — class-vs-string compare, never true | ☑ done `29f3bb7` — the `if` went with the print |
| T-62 | P3 | `DScript Core.nut:2218, 2333, 2770, 2805, 2864` | Stray `print()` / `"DID BEGIN"` / `"DID SIM"` | ☑ done `29f3bb7` — also the InitQVarFromProp traces and two `kDoPrint` DPrints that wrote on-screen text in game |
| T-63 | P3 | `DScript SFX.nut` (`DDirector`), `DScript_ModdingTools.nut` (`DPerformanceTest`) | Several development `print()` calls | ☑ done `f284495` — DDirector's seven prints removed. `DPerformanceTest`'s prints are the tool's own output and were kept; a leftover top-level scratch snippet that printed on every compile was removed instead |
| T-64 | P3 | `DScript Core.nut:891` | Unreachable statement after `return` in `SetQVar` — was it meant to replace the line above? | ☑ done `dfbd83a` — no: the reachable `DScript.Quest.QuestChange` line is the live notify path; the dead `::DHandler.Extern.DQVarHandler` line (nothing registers that handler) was deleted |
| T-65 | P3 | `DScript Core.nut:2018-2019` | Unreachable block after `return false` — carries a real TODO about per-frame `{Off}` support (see T-70) | ☑ fixed `9c28ae0` — folded into the T-70 per-frame `{Off}` work; pending DromEd |
| T-66 | P3 | `DScript SFX.nut:1603` | `if (true || DGetParam(_script + "FixedTime"))` — forced branch, `DDirector` non-fixed-time path is unreachable | ☑ done `dfbd83a` — reads `FixedTime` with default `true` (shipped behavior unchanged; per-frame path opt-in via `FixedTime=0`, still needs DromEd verification) |
| T-67 | P3 | `DScript Core.nut:1418-1426` (`DCheckString` `case '>'`) | `>` file operator: `Engine.FindFileInPath` result is printed (`"yes in "` / `"nope try again"`) but never used — `dblob.open(sref)` runs with an unvalidated path | ☑ prints removed `29f3bb7`; `a2bfd3f`: a file `FindFileInPath` does not find returns absent instead of opening an unvalidated path (since T-155 the found path is cached), pending DromEd |

---

## Group G — Incomplete features (P3)

Author's own markers, worth knowing before designing anything nearby.

| ID | Location | Feature | State | Status |
|---|---|---|---|---|
| T-70 | `DScript Core.nut:2015` | Per-frame delay `{Off}` support | Sketched in a dead code path; needs the action flag stored in the registry key | ☑ fixed `9c28ae0` — action stored as the leading character of the `InfRepeat` data; pending DromEd |
| T-71 | `DScript Core.nut:162-177` | `set dhelp` console help | Both branches are empty stubs; the hello banner at `:152` is also gated behind `DScriptVersion > 0.90` so it never fires at 0.81 | ☐ |
| T-72 | `DScript Core.nut:1424` | `>` operator file lookup | No path caching, no FM-relative resolution (`// TODO cache location, check FM`) | ☐ |
| T-73 | `DScript SFX.nut:17, 113` | `DRayAttach` | Documented but not implemented | ☐ |
| T-74 | `DScript SFX.nut:158-159, 200` | `DArmAttachmentUseObject` modes 2 and 3 | Author labels them "experimental and not really working" / "little working" | ☐ |
| T-75 | `DScript SFX.nut:794-808` | `DSubInventory` auto-remove-when-empty | Implemented then commented out, marked `#NOTE Discontinued` | ⊘ |
| T-76 | `DScript File&Blob.nut:48` | CRLF handling in `dfile.getParam` | `+1` char per line on Windows line endings; author unsure whether it was fixed | ☐ |
| T-77 | `DScript File&Blob.nut:797, 814` | Backup blob; hex-string→int conversion | Both flagged TODO | ☐ |
| T-78 | `DScript Overlays.nut:28`, `DSConfigDefault.nut:110, 289` (was `:112, 290` before the 2026-08-04 merge) | Shock 2 support gaps | `#HELP ME`: correct SS2 log filename, `taglist_vals.txt` compatibility, how `sContainMsg` is generated | ☐ |
| T-79 | `DScript_ModdingTools.nut:229, 552` (was `:232, 554` before the 2026-08-04 merge) | `DAutoTxtRepl` | Subtables always overwritten; `# → 0` range not handled | ☐ |

---

## Group H — Documentation (P2/P3)

| ID | Priority | Item | Notes | Status |
|---|---|---|---|---|
| T-80 | P2 | `docs/DScript Documentation.pdf` is at **v0.28a**, code is at 0.81 | ☑ done 2026-08-13 — new `DOC/squirrel_script/DScript0.81.odt`, derived from the 0.71 ODT by `tools/odt_docgen.py`. Review notes: `docs/review/DOCUMENTATION-0.81.md`. The v0.28a PDF is now two revisions behind and should be replaced or removed | ☑ |
| T-81 | P2 | Document the new operators | ☑ carried over — the operator tables were already complete in the 0.71 ODT (the v0.28a PDF was the stale copy). One gap left: the now-accepted closing `>` on `<x,y,z>` is only in the 0.81 changelog section, not in the table row | ☑ |
| T-82 | P2 | Document the new universal parameters | ☑ carried over from the 0.71 ODT; `Copies` corrected in 0.81 (the parameter is `Copies`, not `Instances`, and it is no longer capped at 9) | ☑ |
| T-83 | P2 | Document the QVar system | ☑ done 2026-08-13 — "The QVar system" section lists all seven `eDQVarType` tiers, plus `DTrapSetQVar`, `DTrigQVar` and `DTrapDeleteQVar` sections | ☑ |
| T-84 | P3 | Document the new scripts | ☑ done 2026-08-13 — `DTrigger`, `DStackToQVar`, `DModelByCount`, the undercover suite, the `DInventoryMaster` family, `LootSounds`, `DTweqDevice`, `DDirector`, the File & Blob library, the persistence scripts and the remaining editor tools all have sections; the two renames are noted under their headings | ☑ |
| T-85 | P3 | Document the `_dFROM` / `[source]` fix | ☑ done 2026-08-13 — "The _dFROM source fix" section under Configuration files | ☑ |
| T-87 | P2 | `docs/KNOWN_ISSUES.md` — user-facing list of what is known-broken in the alpha | Generated from the two wave SUMMARYs: non-functional scripts, works-but-wrong scripts, `Copies` breakage, SS2 gaps, the editor-only/`DTestTrap` packaging trap. Keep it in sync when Group B/E rows get fixed | ☑ done — new file |
| T-86 | P3 | README | Still advertises "v1.0 is coming" and the `scripts-in-progress` branch; should point at V2, the config-file layering, and the Notepad++ language file | ☑ done — rewritten for the alpha, incl. the intended shipped file set and a link to `KNOWN_ISSUES.md` |

---

## Group I — Design risks (no action yet, decide before refactoring)

| ID | Location | Risk | Status |
|---|---|---|---|
| T-90 | `DScript Core.nut:1039` (`_GetInstance`), `:656` (`_tempstore._get` stack walk) | `_GetInstance()` / `_tempstore._get` walk the call stack with **hard-coded depths (4, 5, 7)**. Any added or removed call frame silently breaks variable resolution inside `_` expressions. No test can catch this | ◐ hardened 2026-08-13 (pending DromEd): `_get` now searches for the `CompileExpressions` frame and skips the `acall`/`CheckAndCompileExpression` wrappers; `_GetInstance` stops at the stack top |
| T-91 | framework-wide | `RepeatForCopies` mutates `_script` on the live instance and re-enters the caller; `DTrigger` also appends/slices `"T"`. Several sites juggle `_script` by hand and must restore it — a missed restore corrupts every later parameter lookup on that instance | ☑ hardened 2026-08-13 (pending DromEd): `RepeatForCopies` restores the base name if the callee throws; concrete DRenameItem/DTrigger manifestations fixed earlier. 2026-12-24 `010a7a1`: `RepeatForCopies` now restores on **every** exit of the callee (early returns too, T-121/T-122), and `DHub.OnMessage` restores before returning (T-102). 2026-12-24 `b3a0007` (review F-1): `DTrigger.TriggerMessages` (`:2596`) restores its entry name and `_TModus` on a throw, and `DTrigger.OnTimer`'s TDelayed/TFalloff branches (`:2508-2552`) the class name. Failing case: a bad `TCondition` (`_nothere.foo`) left the script on `<Script>T` with `_TModus` set for good, so it read `<Script>TOn` as its On list and a second `TurnOn` did nothing — `tests/test_trigger_throw.nut` (3 of 4 fail on the old code). 2026-12-24 `lane/script-throw-paths`: the remaining hand-juggled sites restore on a throw too — `DBaseTrap.FrameUpdate` (`DScript Core.nut:1918`), `DTrigger.FrameUpdate` (`:2554`), `DTrigger.OnBeginScript` (`:2572`), `DTrigger.ConstructParameters` (`:2467`), `DHitScanTrap.DoOff` (`DScript General.nut:237`); review F-1/F-2: `DRenameItem.OnTimer` (`DScript SFX.nut:1212`, a copy's countdown end), `DDirector.OnMessage` (`DScript SFX.nut:1672`, also puts the cached `On<msg>Target` back), `DMyScript.OnMessage` (`DScript_ModdingTools.nut:841`, never restored, even without a throw) — `tests/test_script_throw_paths.nut` (7 cases, all fail on the old code; `DMyScript` untested: its `DoOn()` takes no `DN` while `DBaseFunction` calls `DoOn(DN)`, so it looks unusable regardless — not logged as a row yet). `lane/dhub-rewrite` (`c9ce8a0`, `4f065ce`): the `DHub` sites restore on a throw too — `OnMessage`'s entry loop, `OnTimer`'s Delayed/Falloff branch, `OnBeginScript`'s re-register loop (`tests/test_dhub.nut` D9 pins `OnMessage`) A copy in T mode (`<Script>2T`) reaches `DTrigger.FrameUpdate`'s T branch via `TOwner` (lane A, pinned by the T-131 per-frame test). The design property remains: new code that mutates `_script` must restore it on every exit path |
| T-92 | `DScript Core.nut:1854-1887` (`RepeatForCopies`) | `Copies` is limited to 2–9 by single-character arithmetic (`_script[-1]`, `+ '0'`) | ◐ hardened 2026-08-13 (pending DromEd): `RepeatForCopies` parses the whole numeric suffix, so `Copies` > 9 work; a non-numeric suffix (e.g. a stray `"T"`) aborts the copy pass instead of corrupting `_script` |
| T-93 | repo-wide | Encodings have drifted. Re-checked 2026-08-05 by byte histogram: **only `DScript Core.nut`** is still ANSI/Latin-1 (45× `0xA7` `§`, 37× `0xB0` `°`); `DScript File&Blob.nut` and everything else already decode as UTF-8, so the older "two Latin-1 files" note was wrong. `§` is a literal `case` label at `Core:1172`, so that file cannot be converted without changing the label. Whether NewDark tolerates the UTF-8 files is still unverified. **Editing hazard:** ordinary UTF-8 editors/tools silently turn Core's high bytes into U+FFFD — patch that file byte-safely, see CLAUDE.md | ☑ 2026-12-24: Core converted to UTF-8; the three code uses of `§` became `'\xA7'` / `"\xA7"` (same bytes at runtime, dstest `\xA7 operator…`). `check_files.py` now fails any non-UTF-8 `.nut`; the byte-safe editors are removed. Pending DromEd (other UTF-8 files with `§` in comments already load there) |

---

## Group J — Found re-reviewing this branch (2026-08-18)

A gap pass over `worktree-review-fixes` looking for tracked bugs that were never actually fixed,
bugs the fixes themselves introduced, and sites of an already-fixed *class* of bug that the
original sweep missed. Everything below was traced by reading; nothing has run in DromEd.

Two findings are worth calling out because of how they arose:

- **T-17 was marked fixed but was not.** The earlier pass renamed things around
  `DRenameItem.OnCreate` and left the bare `DN` reference in place, so the handler still threw
  on every Create. Do not trust a "closed" row without re-grepping the line.
- **T-95 is a fix-induced regression.** `AnalyzeCell` had a latent remove-then-index bug whose own
  comment asked *"why this never gives oor error?"* — the answer was that the broken multi-char
  `split()` never produced an empty token. The T-94 fix (`e102993`) made empty tokens real and
  woke the bug up. Fixing a parser can activate dead code downstream of it.

A second, independent review pass over the same branch produced T-111…T-119. Its most useful
finding was against the T-95 fix in this very table: removing the empty tokens *inside* the scan
loop shifted the array under the absolute indices that loop had already recorded for deferred
removal, so the removal then ran one past the end. The empties are now dropped in a pass before the
scan. A fix landing is not the same as a fix being right — re-read the repaired code, not the
ticket describing it.

**ID ranges:** T-105…T-110 belong to the `dfile`/`dblob` search work in Group K, which was landing
in parallel. Check the whole file before claiming a new number.

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-95 | P1 | `DScript_ModdingTools.nut:280` | `AnalyzeCell`: `if (sub[i] == ""){sub.remove(i)}` then falls straight through to `sub[i][kGetFirstChar]` — after the removal that index holds the element that shifted down, or is past the end. The `[`…`]` scan below it (`while(!::endswith(sub[j],"]"))`) is likewise unbounded and runs off the array on an unclosed bracket. Latent until `e102993` (T-94) made `DSplitSet` return the empty tokens the loop was written for | re-test the same index after removing; bound the `j` scan and only consume a real closing `]` | ☑ fixed `ce09f01` — pending DromEd |
| T-96 | P2 | `DScript_ModdingTools.nut:346` | `ImportCSVData` reads `subcells[i+1]` without checking it exists (a trailing key with no value overruns) and indexes `AnalyzeCell(subcells[i+1])[0]`, which is `null` for an empty value | bounds-check before the read; null-check the parse before `[0]` | ☑ fixed `ce09f01` — pending DromEd |
| T-97 | P2 | `DScript Core.nut:1476` | `<x,y,z>` vector operator indexes `ar[2]` unconditionally — a short (`<1,2`) or malformed vector throws out of `DCheckString` instead of degrading. An empty third component also makes `z[z.len()-1]` throw | return a zero vector when fewer than three components; treat an empty component as `0` | ☑ fixed `ce09f01` — pending DromEd |
| T-98 | P3 | `DScript Core.nut:1436` | `{` distance operator reads `head[1]` unconditionally; a bare `{` parameter is one character long | length guard | ☑ fixed `ce09f01` — pending DromEd |
| T-99 | P2 | `DScript General.nut:484, 553`, `DScript SFX.nut:1474` | Same class of bug as T-48: parameters built from a hard-coded class name instead of `_script`. `DNotSuspAI.DoOff` reads `"DNotSuspAIUseMetas"`, so the `DNotSuspAI1` / `DNotSuspAI3` subclasses never see their own `UseMetas`; `DImUndercover.constructor` reads `"DImUndercoverForgetMe"` and `DPortal` reads `"DPortalTarget"`, both dead under `Copies` | `_script + "<Suffix>"` — identical string for the base class, so no Design Note breaks | ☑ fixed — pending DromEd |
| T-100 | P3 | `DScript SFX.nut:1430` | `DTrapTeleporter.DoOn` reads `DGetParam("DTeleportStatic", …)`. Unlike T-99 this name is not the class name either, so it cannot be mechanically rewritten to `_script + "Static"` without changing the Design Note key mission authors already write | decide whether the documented key is `DTeleportStatic` or `DTrapTeleporterStatic`, then make code and docs agree | ☐ |
| T-101 | P3 | `DScript_ModdingTools.nut:343, 355` | `ImportCSVData` builds `local subtable = {}`, never writes to it (the parsed values go to `currentTable`), then assigns the empty table over the cell with `line[idx] = subtable` | decide whether the cell should keep the parsed subtable or be removed like the other branches do | ☐ |
| T-102 | P2 | `DScript Core.nut:3069` (`DHub.OnBeginScript`), `:3090` (`OnTimer`), `:3111-3155` (`OnMessage`) | `DHub` mutates `_script` in `OnBeginScript`, `OnTimer` and `OnMessage` and never restores it — the copy loop in `OnMessage` exits with `_script` set to a suffix that is not in the Design Note (`DHubTurnOn2` after a `TurnOn`, confirmed in dstest). A later message that matches none of the branches then does every parameter lookup under a stale name. This is the T-91 design property, unapplied to `DHub` | `_script = classname` as the last statement of `DHub.OnMessage` (`:3155`); it has no early return, and `OnBeginScript` and `OnTimer` both end in `OnMessage()`, so one line covers all three. T-40 (the rewrite) stays open | ☑ `010a7a1`, pending DromEd — `tests/test_copies_stale_script.nut` (DHub test) |
| T-103 | P3 | `DScript File&Blob.nut:50-51` | `dfile.getParam` guards with `if (valid >= 0)`, but `find()` returns `null` (EOS) or `false` (stopString hit), never a negative number — the guard leans on Squirrel's cross-type comparison, and `false >= 0` is true. The next line, `if (find(separator, valid))`, treats a separator at index 0 as not-found | test `typeof valid == "integer"`, and `!= null` on the separator search. **Coordinate first** — another session is reworking this file's search core | ☑ fixed `fac41ba` (lane/string-io) — pending DromEd. Test: `tools/sqtest/test_param.nut` "separator at index 0" |
| T-104 | P3 | `DScript Core.nut:1635` (`{` header, was `:1561`), `:1689` (`<x,y,z>`, was `:1613`) | Both vector-ish parsers use `split(…, ",")`, which drops empty tokens, so interior empty fields collapse and shift the remaining components onto the wrong axis: `<1,,3>` parses as `(1,3,0)`. Same known limitation already recorded for the `>` operator | a keep-empties splitter (`DSplitSet` in `DScript_ModdingTools.nut` is the pattern) if per-axis omission should be supported at all | ☑ `83e7716`, pending DromEd. Both use `DScript.SplitKeepEmpty` (T-117); an empty field is 0 — in the box, an unchecked axis. `<` keeps native `split()` and re-splits only when a field was dropped (`,,`, leading `,`, fewer than three tokens): no cost on plain vectors (2.8 → 3.0 / 2.6 → 2.5 µs, noise). `<1,2,>` threw before and is `(1,2,0)` now. **Also fixed:** the box indexed vectors as `ancpos[i]`/`objpos[i]`; the engine API documents only `.x .y .z` and the dstest mock throws on `[0]`, so the box form likely never worked. It indexes by axis name now. Test: `test_split_keep_empty.nut` |
| T-111 | P1 | `DScript Core.nut:1356` | `>` file operator: the begin/end branch is guarded by `divide.len() > 5`, but after the leading-empty-token restore at `:1255` the documented 6-field separator form (`>path>file>key>offset>"`) is already length 6. It takes the branch and reads `divide[6]`/`divide[7]` — out of range, killing the whole parameter parse. Only the `begin,end` form appends those two fields (length 8) | `divide.len() > 6` | ☑ fixed — pending DromEd |
| T-112 | P2 | `DScript Core.nut:2315` (`DStopInfRepeat`), `:2572` (`DTrigger.OnBeginScript`) | `DStopInfRepeat` detected a per-frame registration with `data.find("F") != null` — an `F` *anywhere* in the payload. `CreateHashKey` now embeds the script name (T-36), so a per-mid-frame payload naming a script with an `F` in it took the per-frame branch, and per-mid-frame registrations were never deregistered at all. `DBaseTrap.OnBeginScript` (`:1903`) already pins the test to index 0 or 1 | mirror the `== 0 \|\| == 1` test and add the `PerMidFrame_DeRegister` branch. **Still open:** `DTrigger.OnBeginScript` (`DScript Core.nut:2560`) has the same loose test and no per-mid-frame re-register — left alone because adding one changes T-mode restore behaviour and wants DromEd first. The two halves can be split: pinning the test to `== 0 \|\| == 1` alone is a one-liner that only stops a mid-frame payload with an `F` in its class name from taking the per-frame branch (where `delay.find("F")` on a frame-less `Delay` breaks); the re-register is the behaviour change. 2026-12-24 `d1145a1` (T-131 rewrite of `DTrigger.OnBeginScript`): the test is pinned to index 0/1 and covers every copy. 2026-12-24 (`lane/script-throw-paths`): the mid-frame half has no producer — `DCheckParameters` only ever registers per-frame repeats (`PerFrame_Register`, `:2296`); `PerMidFrame_Register` is called only by `DHudObject` (`DScript SFX.nut`), which re-registers itself and has no T side. No `TInfRepeat` can hold a mid-frame key, so there is nothing to re-register; noted in `DTrigger.OnBeginScript` (`:2572`) | ☑ `DStopInfRepeat` fixed; `DTrigger` test pinned (`d1145a1`); mid-frame half void (no producer) |
| T-113 | P2 | `DScript SFX.nut:1169, 1201` | Two more T-94 survivors: `DTweqDevice` splits its `Joints` list on `"[,]"`, so the default `"1,2,3,4,5,6"` stays one token and the loops build property names like `"Joint1,2,3,4,5,6AnimS"`. The class is non-functional in both the constructor and `DoOn` | `::DScript.SplitAny` (new in Core) | ☑ fixed — pending DromEd |
| T-114 | P1 | `DScript SFX.nut:386` | `DObjectPanTo.DoOn` calls `UpdateAll()` and then `Viewers.len()`. When every viewer already faces the target within `Speed`, `UpdateAll()` finishes the queue and calls `DoOff()`, which sets `Viewers = null` — so the next line throws. Reachable with a high `Speed` or a pre-aimed camera | `if (!Viewers \|\| !Viewers.len()) return` | ☑ fixed — pending DromEd |
| T-115 | P2 | `DScript SFX.nut:1105` | `DRenameItem.DoOff` clears `Ticks` unconditionally, but `Ticks` is exactly the marker `DoOn` tests to honour `NoRestart`, and `OnTimer` deliberately keeps it when `NoRestart > 1`. `OnTimer` calls `DoOff` right after that decision, so `NoRestart` never blocks a second countdown | decide the keep in `OnTimer`, restore the marker after `DoOff` | ☑ fixed — pending DromEd |
| T-116 | P2 | `DScript General.nut:191` | `DHitScanTrap`'s ignore-set backup uses `Property.Possessed`, which reports **inherited** properties too. For the normal case — an object inheriting `RenderType` from its archetype — the restore path then calls `SetSimple` with the inherited value and bakes a permanent local override onto every ignored object, which is the exact leak the fix's own comment claims to avoid | `PossessedSimple` (`API-reference_services.txt:131`) | ☑ fixed — pending DromEd |
| T-117 | P3 | `DScript Core.nut:1446` (was `:1377`) | `>` operator: `divide.insert(0,"")` restores only the *leading* empty token. `split()` drops interior ones too, so the documented skip-a-field form (`>strings/testfile.txt>MyVal>>1,0`, the comment at `:1373`) still collapses — the empty offset field vanishes and `1,0` lands in the parameter-name slot. Field numbering is only correct for inputs with no empty interior fields | a keep-empties split for this operator, or drop the skip-a-field syntax from the docs | ☑ `a5e5eef` + `8051c68` + F-1 fix, pending DromEd. New `DScript.SplitKeepEmpty` (`DScript Core.nut:532`) keeps empty tokens; `>` takes it when the string holds `>>` and keeps native `split()` otherwise (no cost on the hot path). A trailing `>` still adds no field. An empty file or key field, or a 7th field, is the `wrong format` ERROR (an empty key matched the first value; 7 fields threw). So is `>>objnames` with no object (review F-1: it threw `the index '0' does not exist`, undoing T-196). `DSplitSet` (`DScript_ModdingTools.nut`) is replaced by the same helper. The skip-a-field example in the code comment fused path and file; the working form is `>strings/>testfile.txt>MyVal>>1,0`. Tests: `test_dscript_fileop.nut`, `test_split_keep_empty.nut` |
| T-118 | P3 | `DScript File&Blob.nut:916` | `GetSaveRaw`: `if (!MissData)` has no braces, so only the assignment is conditional and the 63-char padding loop below it runs on every call — including when `MissData` came from an existing save slot, silently rewriting short or legacy records | add braces. **Coordinate first** — another session is reworking this file | ☐ |
| T-119 | P3 | `DScript_ModdingTools.nut:294` | `AnalyzeCell` resets `removethese = []` inside each `[`…`]` group, so with two groups in one cell only the last group's tokens are removed. The scan also re-visits the tokens *inside* a group as ordinary cells before they are removed | accumulate across groups; skip past `j` after a group | ☐ |

---

## Group K — `dfile`/`dblob` search core (2026-08-18)

Optimisation pass over the text search in `DScript File&Blob.nut`, plus the correctness bugs it
turned up. Unlike every other group here, **these were verified by running them** — the pure-Squirrel
half of that file depends only on the Squirrel stdlib, so `tools/sqtest/` builds a stock Squirrel 3.2
interpreter and exercises it (76 assertions). That still is not `squirrel.osm`: it proves the
algorithms, not the engine. DromEd `script_reload` is still required.

**ID collision.** These six were committed while another session was concurrently adding its own
T-100…T-104 rows to this file, so the commit messages carry provisional IDs that clash. The commit
SHA is the unambiguous reference; the table below is canonical for the numbering.

Measured on stock sq 3.2, original code vs this branch, same run:

| workload | before | after | |
|---|---|---|---|
| `dblob.find` m=9, fresh blob, x200 | 0.337 s | 0.265 s | 1.3x |
| `dblob.find` m=9, same blob, x2000 | 2.531 s | 0.009 s | ~280x |
| `dfile.find` m=9 in 4000 bytes, x200 | 1.754 s | 0.657 s | 2.7x |
| 8x `getParam2` over the `Env Zone` shape, x500 | 0.144 s | 0.033 s | 4.4x |

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-105 | P1 | `DScript File&Blob.nut` `CheckIfSubstring`, `find` | `blob[i]` and `readn('b')` return **unsigned** 0..255; `readn('c')` and `string[i]` return **signed** -128..127. `CheckIfSubstring` compared a blob byte against a string byte, so no pattern byte `>= 0x80` ever matched past index 0 — i.e. any pattern containing `§`, `°` or the smart quotes `createCSVMatrix` already special-cases. Reproduced: `dblob("caf\xE9 latte").find("caf\xE9")` returned `null` | normalise every comparison to unsigned (`str[i] & 0xFF`); add `readRaw()` and make `find` raw-byte | ☑ fixed `3000f29` — pending DromEd |
| T-106 | P3 | `DScript File&Blob.nut` `cDSaveHandler.GetSaveRaw`, `SaveFile` | Eight full scans of the same ~1.5 KB blob for eight keys sharing the prefix `"Env Zone "` | `getParamsWithPrefix` collects them in one pass. **Assumes `:` terminates the key** — verify against a real `taglist_vals.txt` | ☑ fixed `f43cdb2` — pending DromEd |
| T-107 | P2 | `DScript Overlays.nut` `cDIngameLogOverlay.DrawHUD` | Rescanned 770 bytes and rebuilt the string **every frame** for a log that changes only on print. Also passed `find`'s `null` straight into `slice` when the tail held no newline | cache on `Logfile.len()`; guard the no-newline case | ☑ fixed `8c9ff47` — pending DromEd |
| T-108 | P2 | `DScript File&Blob.nut` `dblob._tostring` | `dblob("ab\\").tostring()` threw *index out of range* — the escape branch read `myblob[i+1]` past the end. Separately the `str += c.tochar()` build was superlinear above ~4 KB | bounds-guard the escape branch; balanced binary concat (`_joinBytes`) | ☑ fixed `bede33e` — pending DromEd |
| T-109 | P3 | `DScript File&Blob.nut` `dblob.find` | No use made of the native C `string.find` | cache a raw string form and delegate; fall back on NUL data/pattern, `stopString`, or an integer pattern. First search stays on the byte scan so a one-shot search does not pay for the cache | ☑ fixed `44612a1` — pending DromEd |
| T-110 | P3 | `DScript File&Blob.nut` `dfile.find` | Naive shift-by-1 scan with one `readn` call per byte | Sunday (Quick Search) skip scan over a 4 KB chunk buffer, for the paths the native fast path cannot serve | ☑ fixed `5d164b1` — pending DromEd |

**Behaviour changes shipped with these** — see `KNOWN_ISSUES.md`: `find()` is raw-byte and no
longer honours `\` escapes; a NUL no longer truncates a scan; `stopString` returns `false` rather
than collapsing to `null`.

**Not fixed here:** T-103 (`getParam`'s `if (valid >= 0)` guard) is untouched — it is the other
session's row and the miss path happens to behave, since `find` returns `null` on a miss and the
default is returned. It should still be tightened to `typeof valid == "integer"`.

---

## Group L — found by parameter coverage (2026-12-23)

Found by the dstest coverage of the universal `DBaseTrap` parameters (ROADMAP 1.4,
`tools/dstest/tests/test_dscript_params*.nut`). Each open row has a failing test in
`tools/dstest/known_bugs/`; move it into `tests/` with the fix (T-121/T-122 have moved). All three reproduce against both
`DRelayTrap` and a bare `DBaseTrap` subclass and follow from the code as read, with no engine call
involved, so a mock artefact is unlikely. T-124 was found reading the code during the T-120 fix.

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-121 | P2 | `DBaseTrap.OnTimer` (`DScript Core.nut:2025-2026` delayed `return DoOn/DoOff`, `:2045` falloff `return`); root cause `DBaseTrap.RepeatForCopies` (`:1854`) | When the timer belongs to a copy (`<Script>2Delayed`, `<Script>2Falloff`), `OnTimer` returns from inside the copy pass, so `_script` stays on the copy name (`RepeatForCopies` only restored it when the callee threw, T-91). The next message is then handled for the copy only and the base script ignores it; that pass's `RepeatForCopies` resets the name, so exactly one message is lost per copy timer. Same property as T-102 | `RepeatForCopies` sets `_script = name` after `func.acall` returns as well as on throw (`:1882`) — fixes every early-return site at once; the true-when-done protocol is unaffected because the innermost pass already reset the name | ☑ `010a7a1`, pending DromEd — `tests/test_copies_stale_script.nut` (DRelayTrap, bare DBaseTrap, DTrigger) |
| T-122 | P1 | `DBaseTrap.DBaseFunction` (`DScript Core.nut:2091-2095`, ExclusiveMessage `return`); same root cause as T-121 | `<Script>2ExclusiveMessage=1` (any copy with ExclusiveMessage) returned before `RepeatForCopies` reset `_script`. `BeginScript` already takes that path (`OnBeginScript` → `OnMessage`), so `_script` was stuck on the copy name from script start and every later message re-entered the copy pass and returned at the same spot: **the base script was permanently dead**. Related: a *base* `ExclusiveMessage` returns before the copy pass, so no copy sees the message | same fix as T-121. Kept as is and pinned by a test: an exclusive copy stops the later copies (copy 2 blocks copy 3), and a base `ExclusiveMessage` stops all copies — copies emulate later script slots, and `ExclusiveMessage` blocks later slots. Documented in `KNOWN_ISSUES.md`; behaviour confirmed by the user 2026-12-24 | ☑ `010a7a1`, pending DromEd — `tests/test_copies_stale_script.nut` (incl. `Copies=3`, DTrigger) |
| T-123 | P3 | `DBaseTrap.DCheckParameters` (`DScript Core.nut:2219-2232` Count gate before the `:2263` infinite-repeat stop branch) | **Design question.** The inverse message that stops `Repeat=-1` runs the full gate first, so with `Count=1` the TurnOff that should stop the repeat is swallowed at Stage 4X and the repeat never ends. A positive `FailChance`, a Capacitor or an `OffCondition` can swallow the stop the same way. `DStopInfRepeat`'s own comment calls burning charges and re-rolling FailChance on a stop undesirable | check `InfRepeat` (with the inverse action) before the Capacitor/Count/FailChance gates and route it to `DStopInfRepeat`; keep `[On/Off]Condition` as a deliberate gate or not — decide and document | ☐ `known_bugs/test_infrepeat_stop.nut` |
| T-124 | P2 | `DScript.SetQVar` (`DScript Core.nut:996-998`) | `case eDQVarType.kCampaignBlob:` calls `::Quest.BinSet(name, value)` and has no `break`, so it falls into `default: return ::Quest.Set(name, value, type)` — a blob passed to `Quest.Set`, and the `return` skips the `DScript.Quest` change notification below the switch, so `DTrigQVar` subscribers never fire for campaign blobs | add `break` after `BinSet`; dstest test that a kCampaignBlob write stores the blob and notifies a subscribed `DTrigQVar` | ☑ `3daabfa`, pending DromEd — `tools/dstest/tests/test_setqvar_blob.nut` (2/2 failed before) |

---

## Group L2 — core follow-ups (`lane/core-followups`, 2026-12-24)

Lane report with bench numbers: [`lanes/core-followups.md`](lanes/core-followups.md). Same lane
fixed T-124 (Group L), T-163 (Group M) and T-155 (Group N).

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-140 | P3 | `DScript Core.nut` `DCheckString`, `>` branch (`#offset`) | An `#offset` past the end of the file resolves as absent without a word (since `34cf543`; before it silently acted as `#0`) | Still absent, but warns with `kDoPrint` to the monolog only (`Offset #n is at or past the end of file …`; the neighbouring "offset key not found" warning moved off the screen too). Condition `offset >= len`: from EOS on nothing can match; a negative offset counts from the end and does not warn | ☑ `42a6eb8` + `0927344` (review F-1/F-5), pending DromEd — `test_dscript_fileop.nut` |
| T-141 | P2 | `DScript Core.nut` `DCheckString`, `>` branch after `dblob.open` | No null guard on `ofile`: a read failure made `ofile.find` (offset-key form) or `getParam` throw. With T-155 a cached path whose file was deleted takes the same path | Guard right after `open`, before the first dereference: return absent and evict the T-155 cache entry | ☑ `42a6eb8`, pending DromEd — `test_dscript_fileop.nut` |
| T-142 | P2 | perf: `DBasics.DPrint`; callers in `DBaseFunction` / `DCheckParameters` | ROADMAP 2.1 top finding: with Debug off, `DPrint` still ran `DGetParamRaw(_script+"Debug")` → `userparams()` 4–5× per message, and its callers built the message strings first | `DPrint` memoises the flag per instance and effective name (`_dDebugFlags`; `userparams()` itself is fixed for the instance's lifetime, API reference). Stage 1/2/4A/5 guarded with a same-line `if (DPrint())`. bench: `userparams`/msg 6→2, 8→3, 7→3; DBaseTrap row ~60 → ~46 µs | ☑ `cd34c6f` + `325f943`, pending DromEd — `test_dscript_dprint.nut` (green before and after; the lookup-count test from `399db15` fails without the memo). A `<Script>Debug` key written into `userparams()` at run time needs `inst._dDebugFlags = null` as well |

## Group L3 — hot path (`lane/hot-path`, 2026-12-24)

The performance findings P-1..P-5 of the [core review](review/wave3/core-2026-12-24.md) (ROADMAP 2.2).
Lane report with the A/B numbers: [`lanes/hot-path.md`](lanes/hot-path.md); bench: [`../tools/dstest/BENCH.md`](../tools/dstest/BENCH.md). Tests: `tools/dstest/tests/test_hotpath.nut` (characterization committed green before each change, plus one pin per change that fails without it).

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-145 | P2 | perf (review P-3): `DBaseTrap.DBaseFunction`, `DCheckParameters`, `RepeatForCopies`; `DRelayTrap.DRelayMessages`, `DoOn`/`DoOff` | A script whose Design Note holds no `[Script]…` key still resolved every parameter through `DGetParam` → `DCheckString` of its default: 12 `DGetParam` / 12 `DCheckString` per message for a `DRelayTrap` without a Design Note | `DIsKeyless(DN, name = _script)` memoises per instance and name whether DN has any key starting with the name; re-scans when DN is another table or its key count changed (run-time writers: DDirector, the SFX `"On"+msg` relays, DHub's constructor). Keyless: compare with the class `DefOn`/`DefOff` only, skip Condition, ExclusiveMessage, ToQVar, Copies; `DCheckParameters` returns at Stage 5 when no Count/Capacitor slot is set; `DRelayMessages` sends the defaults. `DHub` opts out (its entries fall back to `DHub…` keys; `DefOn` changes per message). bench, no DN: `DRelayTrap` `DGetParam` 12→2, `DGetParamRaw` 6→0, `DCheckString` 12→4, ~20 % faster; `DBaseTrap` 8→2, ~25 % | ☑ `2a6fbb3` + `d906679` (null `_script` guard), pending DromEd. Limit: between two evaluations, a run-time add of a key with the name's prefix combined with a removal that keeps the key count is not noticed (no writer in the repo does that) |
| T-146 | P3 | perf (review P-2): `DBaseTrap.ConstructSlots` / `DCheckParameters` | Four `IsDataSet` engine calls per message (`Capacitor`, `OnCapacitor`, `OffCapacitor`, `Counter`), each with a string concatenation, the `&&` evaluating the engine call before the cheap action test | `ConstructSlots` records which slots exist after it set or cleared them (`_dSlots`, `DSlots()`); `DCheckParameters` tests the bit mask. A name `ConstructSlots` never saw (DHub entries, SFX `"On"+msg`, a subclass without `base.constructor`) still asks the engine. bench: `IsDataSet` 4→0 per message on every row | ☑ `277718a`, pending DromEd |
| T-147 | P3 | perf (review P-1): `DBaseTrap.FrameUpdate`, `DTrigger.FrameUpdate`; `DScriptHandler.PerFrame_*` / `PerMidFrame_*` | Every per-frame repeat read `IsDataSet` + `GetData` of its `InfRepeat` slot on every frame to pick DoOn or DoOff (T-70) | `DFrameIsOff(name)` memoises the action per instance and name; every handler Register / ReRegister / DeRegister clears the instance's memo (`ForgetFrameAction`), so a restart with the other action or a re-registration after load reads the data again. Handler call shape unchanged (SFX, MCPBridge override `FrameUpdate(script)`). bench, per-frame row: `IsDataSet`/`GetData` 1→0 per frame, 1.5 → 0.4 µs | ☑ `d01cb99`, pending DromEd |
| T-148 | P3 | perf (review P-5): `DBasics.DCheckString` | A plain value such as `TurnOn` fell through ~25 `case` comparisons and `_FormatForReturn` | Return before the switch when the first character is a letter (no operator starts with one). Plain `DCheckString` 0.6 → 0.2 µs; the message rows do not move beyond the noise | ☑ `9707a8a`, pending DromEd |
| T-149 | P3 | perf (review P-4): `DBasics.DCheckString` | Constant `+` lists (`+TurnOn+BenchPing`) are re-split and re-built on every message | Proposed: cache the parsed array per string. **Deferred**: after T-148 a constant list costs a `split` and one early return per entry, and a cache would hand the same array to every caller — any caller that appends to a returned array would corrupt it, and the SFX/General callers were not audited. Revisit with a clone-on-return design if a DromEd profile names it | ☐ deferred |

---

## Group M — HUD / facing rotation (2026-12-24)

Review findings, the `ExactRotation` modes and the DromEd recipes are in [`HUD_ROTATION.md`](HUD_ROTATION.md).

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-160 | P1 | `DScript SFX.nut` `DHudObject.GetRotation` | `866bf63` turned "camera bank+pitch added" into "camera heading subtracted". The HUD object stopped following the view (fixed in world instead). Its commit claimed single-axis-identical. | Restore the old arithmetic as basic mode; exact mode = matrix analogue `R(b,p,0)·R(Rotation)·R(Spin)` | ☑ fixed `cd73d24` — pending DromEd (recipe A) |
| T-161 | P2 | `DHudObject`/`DHudCompass` `BasicRotation`, `DObjectFaceTarget.FacingTo`, `DObjectPanTo` | Euler triples added component-wise are only exact for single-axis offsets. A heading offset or spin breaks when the camera or target is pitched. | Opt-in `ExactRotation=1` composes matrices; basic stays the default (cheaper, old behaviour) | ☑ mitigated `cd73d24` — pending DromEd (recipes B, C, E, F) |
| T-162 | P3 | `DHudObject.BasicRotation` (+bank) vs `DHudCompass.BasicRotation` (−bank) | The two classes treat the camera bank oppositely; one is wrong while leaning, depending on whether the head submodel banks | Exact mode now cancels the heading only, consistent with `DHudObject`. Run recipe D: if basic counter-rolls, drop `v.x` from the basic compass cancel too; if exact rolls along with the lean, the parent banks and exact needs the bank back | ☐ needs DromEd — `known_bugs/test_hud_compass_lean.nut` |
| T-163 | P3 | `DScript Core.nut:71` | `kDegToRad = 0.01745` is truncated (−0.019%): "90" = 89.983° in matrix maths, 0.068° drift per 360° wrap through `MatrixToAngles` | `const kDegToRad = 0.0174532925` (Core lane) | ☑ `08c9311`, pending DromEd — wrap tolerance in `test_hud_rotation.nut` 0.2° → 0.01° |
| T-164 | P2 | `DScript Core.nut:2812` `PerMidFrame_DoUpdates`, `DHudObject` | The rotation and `rel pos` assume the head submodel has the player object's rotation. `CalcRelTransform(…, vector(), 4, 0)` discards its `rel_facing` output, which is the actual head-versus-object rotation. | Probe P1 of the recipe. If it fails, keep `rel_facing` in a `DHudObject.pos_facing` and have exact mode use `R(parent)^T·W` | ☐ needs DromEd |
| T-165 | P3 | `DScript SFX.nut` `DObjectPanTo.PanToTarget` wrap fix | The one-sided `±360` fix only works for in-range angles; a basic-mode `{Offset}` beyond ±180 pans the long way (≈700°) | Normalise each component of `difference` to (−180, 180] | ☐ |
| T-166 | P3 | `DScript SFX.nut` `DHudObject.DoOn` | A number `Spin` crashed exact mode: `SpinBase * spin` was a float and `AnglesToMatrix` needs `.x` | `DoOn` turns a number into `vector(n)`, the "all three axes" meaning basic mode already has | ☑ fixed `ea4e468` — pending DromEd |

---

## Group N — string IO (`lane/string-io`, merged 2026-12-24)

Bench before/after: [`tools/dstest/BENCH.md`](../tools/dstest/BENCH.md) "String IO". Lane notes,
DromEd recipes and the optional Core patch for T-155: [`lanes/string-io.md`](lanes/string-io.md).
Review follow-ups: an out-of-range `#offset` now resolves as absent on every evaluation (it
silently acted as `#0` before), and Core's `>` branch had no null guard on `ofile` if a read fails
— both done in `lane/core-followups` as T-140 / T-141 (Group L2).

| ID | P | Where | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-150 | P2 | perf: `DScript File&Blob.nut` `dblob.open`; caller `DScript Core.nut:1338` | Every `>` evaluation re-opened, re-read and re-scanned its file. The offset-key form (`>p>f>key>OffsetKey`) also built a full string per evaluation and discarded it. 32 KB file: 2.7 ms (key at end) to 8.9 ms (offset key) per evaluation | `open()` caches the bytes and, once a second evaluation builds it, the string form per full path. Every call gets its own `dblob` over a copy, so a caller's mutation cannot reach the cache. Validated by file length on every open. Now ~10–25 µs per evaluation at 1–32 KB | ☑ `b30657c` (+ `fac41ba` native reads), pending DromEd |
| T-151 | P2 | `DScript File&Blob.nut` `dfile.getParam2` | The `>` line form (`>p>f>key>#0>1,0`) read up to `\n` and kept the `\r` of a CRLF file, so `7\r` never parsed as a number | Drop one trailing `\r` from the value, native and byte-loop path alike | ☑ `a334efc`, pending DromEd. May be harness-only if `squirrel.osm` opens files in text mode |
| T-152 | P3 | `DScript File&Blob.nut` `dfile.getParam2` | With `start` past EOS, the blob `seek` fails silently and the read starts one byte after the key's first character, giving a garbage value | Return `def` when the seek would pass EOS | ☐ (the new fast path falls back to the old loop, so behaviour is unchanged) |
| T-153 | P3 | `DScript File&Blob.nut` `dCSV.createCSVMatrix`, `case 108 - 255:` / `109 - 255` / `124 - 255` | The labels evaluate to -147 / -146 / -131, outside `readn('c')`'s range -128..127, so the `„“”` → `"` normalisation never runs | CP1252 bytes are -124 (`„`), -109 (`“`), -108 (`”`). UTF-8 quotes are 3 bytes and not handled at all | ☐ |
| T-154 | P3 | `DScript File&Blob.nut` `getParamsWithPrefix` (persistence, `cDSaveHandler`) | Same trailing-`\r` issue as T-151, if `dump_tagblocks_vals` writes CRLF | Check the dump's line endings in DromEd first; then drop a trailing `\r` like T-151 | ☐ |
| T-155 | P3 | perf: `DScript Core.nut:1312` (`>` operator) | `Engine.FindFileInPath` plus a fresh `string()` on every evaluation (the existing `// TODO cache location`) | `DScript._FileLocCache`: file name → resolved path. Hits only (a file added later is found); a hit lives until the VM reloads, and a cached path whose open fails is evicted and searched again | ☑ `42a6eb8`, pending DromEd — `test_dscript_fileop.nut` |
| T-156 | P3 | `DScript File&Blob.nut` `dfile._tostring` / `toblob` / `todblob` | They build `dblob(file)`, whose constructor closes the stream it reads, so `print(aDfile)` or `aDfile.toblob()` kills the `dfile` | Read via `readblob` and keep the `dfile`'s stream open | ☐ |
| T-157 | P3 | `DScript File&Blob.nut` `dblob.open` | `readblob(0)` throws "no data left to read". Before the cache the throw was swallowed into `null`, and Core's `>` then called `getParam` on `null` — a script error on an empty file | An empty (or truncated-to-empty) file gives an empty `dblob`, so `>` yields `null` | ☑ `371c81d`, pending DromEd |

## Group O — script defects outside the core (`lane/script-defects`, merged 2026-12-24)

Found by the creative review (`docs/IDEAS.md` on `ideas/creative-review`), reviewed before merge.
Lane notes and manual-text proposals: [`lanes/script-defects.md`](lanes/script-defects.md).

| ID | Prio | Script | Location | Problem | Fix | Status |
|---|---|---|---|---|---|---|
| T-170 | P2 | `DDrunkPlayerTrap` | `DScript SFX.nut:1258`, `:1280`, `:1346` | It called `DrkInv.AddSpeedControl` / `RemoveSpeedControl` unconditionally. `DrkInv` is a Thief service, and the class sits outside the Thief-only block, so a script error is expected on SS2 at every TurnOn/TurnOff (inferred from the API reference, not observed) | `SpeedService()` returns `::ShockGame` when `GetDarkGame() == 1`, else `::DrkInv`. The signature is the same (`Custom-API-reference_services.nut:908`) | ☑ `776b32e`, pending DromEd |
| T-171 | P3 | `DDumpModels` | `DScript_ModdingTools.nut:633` | `First`, `Filename`, `MaxModels`, `Screenshots` and `Separator` were read as bare Design Note keys, unlike every other script's `_script + "Key"` | `DumpParam()` reads `DDumpModels<Key>` first and falls back to the bare key. The 0.71 manual documents the bare form ("no DScript Syntax"), so the fallback stays | ☑ `7c84ca3`, pending DromEd |
| T-172 | P3 | `DHitScanTrap` | `DScript General.nut:187` | `ignore_set` is the only snake_case parameter. The docstring, `CHANGES_AND_VERIFICATION.md` §9.3 and `ALPHA_CLEANUP_PLAN.md` all document it as is, and the manual does not mention it | Also accept `DHitScanTrapIgnoreSet`; it wins when both are set. `ignore_set` keeps working | ☑ `9765abe`, pending DromEd |
| T-173 | P3 | `DDumpModels` | `DScript_ModdingTools.nut:719` | In the `Screenshots` branch, `local cam = Object.Create("Marker")` shadows the `cam` member, so `DumpModel(…, true)` teleports `null` and the screenshot path should throw on the first timer. Found while writing T-171; not fixed, not tested | Assign the member: `cam = Object.Create("Marker")` | ⏸ deferred, no priority (user, 2026-12-24) |

---

## Group P — `_script` / Copies (`lane/copies-script`, 2026-12-24)

Found while fixing T-121/T-122 at their root. Lane report: [`lanes/copies-script.md`](lanes/copies-script.md).

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-130 | P3 | `DTrigger.RepeatForCopies` (was `DScript Core.nut:2231-2241`) | The second, "repeat with TParameters" pass was dead code. With `_TModus` set, `GetClassName()` is `<Script>T`, so `DBaseTrap.RepeatForCopies` first read `<Script>TCopies` (`DBasics.DGetParamRaw` has no fallback) and returned `true` when it was unset, the normal case. With `<Script>TCopies` set, `_script` was still the plain `<Script>`, so `_script.slice(name.len())` threw "wrong indexes" (checked under Squirrel 3.2) and it returned `true` there. Its evident purpose — running `ConstructParameters` / `ResetCount` under T names — is T-134 | removed the override; `DBaseTrap.RepeatForCopies` serves DTrigger directly. Only observable difference: `DBaseFunction` on a DTrigger returns the copy pass result instead of a constant `true`, and no caller reads it | ☑ `d1145a1`, pending DromEd (no behaviour change expected) |
| T-131 | P2 | `DTrigger.TOwner` / `OnTimer` / `FrameUpdate` / `OnBeginScript` (`DScript Core.nut:2481-2569`); `DBaseTrap.OnTimer` / `OnBeginScript` re-enter themselves via `::callee()` | A copy's T-side timing was lost. `TriggerMessages` inside a copy pass schedules `<Script>2TDelayed` / `<Script>2TFalloff` and per-frame `<Script>2T`, but DTrigger only matched the base name, and the copy pass runs `DBaseTrap.OnTimer` (its own `::callee()`), never `DTrigger.OnTimer`. So a copy's delayed T relay never fired, its per-frame T repeat ran the trap's own `DoOn` under `<Script>2T` (relaying the default `TurnOn`), and its `TInfRepeat` was not re-registered after load | `TOwner(name, suffix)` maps a T-suffixed timer name or per-frame key to the base or copy name it belongs to (base name, or base name + integer > 1). `OnTimer` (TDelayed, TFalloff) and `FrameUpdate` act under that name and restore `_script` to the class name; `OnBeginScript` re-registers `TInfRepeat` for the base and every copy. `TFalloff` is routed the same way (tested end to end since T-134). `4d27977` (review F-3): `TOwner` accepts only a digit suffix (`X2x` is not copy 2; `"2x".tointeger()` is 2) | ☑ `d1145a1`, `4d27977`, pending DromEd — `tests/test_trigger_copy_timer.nut` (TDelay, TDelay+TRepeat, TCapacitorFalloff, per-frame relay, re-register after load; all 5 fail on the old code) |
| T-132 | P3 | `DScript File&Blob.nut:1233-1236` (`DPersistentSave.OnSim`, `EventID` check); `DScript SFX.nut:1265`, `:1272` (`DTweqDevice` constructor, `NoFix` and non-joint `Control` returns); pattern in any `RepeatForCopies` caller with a `return` above the call | An early `return` inside the base or a copy pass ends the whole pass: later copies are skipped and the caller's post-action (`if (RepeatForCopies(…)) base.X()`) never runs, because only the innermost pass returns `true`. For `ExclusiveMessage` that is the intent (T-122). For `DPersistentSave.OnSim` a copy with a missing or out-of-range `EventID` silences every later copy and the base `OnMessage`. For `DTweqDevice` a base `NoFix=1` (or a non-joint `Control`) skips the joint set-up of every copy. Since `010a7a1` `_script` is restored, so nothing stays corrupt | Skip the pass's own work instead of returning — fall through to the `RepeatForCopies` call. Check new `RepeatForCopies` users for the same pattern | ☐ |
| T-133 | P2 | `DScriptHandler.DeRegisterAll` (`DScript Core.nut:2867`), called from `DBaseTrap.OnEndScript` (`:2334`) | `case 'F': return delete …` / `case 'M': return delete …` returned as soon as the current name was registered, before the `RepeatForCopies` call below, so later copies' registrations survived `EndScript`. It also looked up by `_script`, so a DTrigger's T-name registrations (`<Script>T`, `<Script>2T`) were never removed, even for the base. The handler kept calling `FrameUpdate` on an instance whose script had ended | remove every entry of both databases whose instance slot is this instance (index 1 in `PerFrame_database`, 0 in `PerMidFrame_database`); no copy pass needed, nil databases skipped. Like before, it deletes raw and does not clear `PerFrame_Active` / the overlay updater — `EndScript` may also arrive on unload, and clearing the flags there would stop the loop after a reload | ☑ `d1145a1`, pending DromEd — `tests/test_trigger_copy_timer.nut` (base + copy, DTrigger T names, per-mid-frame slot, other objects untouched, no registration; 4 fail on the old code) |
| T-134 | P2 | `DBaseTrap.ConstructParameters` / `ConstructSlots` (`DScript Core.nut:1796-1813`), `DTrigger.ScriptNames` / `ConstructParameters` / `On<ResetCount>` (`:2452-2479`) | DTrigger's T-side `Count` and `Capacitor` (`TCount`, `TCapacitor`, `TOnCapacitor`, `TOffCapacitor`) were silently ignored, base and copies alike: `ConstructParameters` created `<Script>Counter` / `<Script>Capacitor` slots (and the copies') but never `<Script>TCounter` / `<Script>TCapacitor`, and `DCheckParameters` skips a gate whose data slot is unset. So `TCapacitorFalloff` never ran either (`CHANGES_AND_VERIFICATION.md` §5.4). The removed T pass of `DTrigger.RepeatForCopies` (T-130) was presumably meant to do this | the four slot lines of `DBaseTrap.ConstructParameters` moved unchanged into `ConstructSlots(keepExisting)`; `DTrigger.ConstructParameters` runs the base version (base + copies), then `ConstructSlots` once per `ScriptNames()` entry with `_script = <name>T`, and restores `_script`. Same editor/game split (`keepExisting`) as the plain slots. `DTrigger`'s `ResetCount` handler zeroes every `<name>TCounter`, then calls the base handler | ☑ `5121bb5`, pending DromEd — `tests/test_trigger_tcounters.nut` (7, all fail on the old code: base TCapacitor/TCount/TCapacitorFalloff, copy TCapacitor+TCount, copy TCapacitorFalloff, ResetCount, TCount across save/load) |

---

## Suggested order

Work order and priorities live in [`ROADMAP.md`](ROADMAP.md) (core first: the core P1s
T-120/T-28/T-29 — now fixed, pending DromEd — then the `_script` and tokenizer refactors, then
performance). This file stays
the tracker: every new defect gets a `T-nn` row here, and a fix updates its row with the commit
and "pending DromEd" until verified.

## Group Q — Core review 2026-12-24 (Fable, whole file)

Source: [review](review/wave3/core-2026-12-24.md) — read it for cause, effect and probe per row. Line numbers were refreshed to `3b188aa` (2026-12-24); the review itself cites `b00c449`.
Also there: performance findings P-1..P-5 (ROADMAP 2.2), harness gaps H-1..H-3 (dstest), and notes on T-40/T-112.
H-4 (lane G review): the mock `vector._tostring` (`tools/dstest/engine/`) overflows the native stack — `"" + vector(1,2,3)` reproduces it — so every `_<x,y,z_` operand dies in dstest as "Native stack overflow". In the engine a vector spliced into the expression text cannot compile either, so vector operands are unusable in `_` expressions (pre-existing).

| ID | P | Where | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-180 | P1 | `:1492` `DCheckString` `case '_'` | `_` operator as a parameter value always throws: `CheckAndCompileExpression.call(this, …)` passes one argument to a two-argument function | Call it directly with `(this, str)`: the whole string, the scanner handles the leading `_` (T-181). `DCheckCondition` passes the whole string too | ☑ `2973513` + `4fab4f9` (`lane/expression-path`, see [`lanes/expression-path.md`](lanes/expression-path.md)), pending DromEd |
| T-181 | P2 | `:708-784` `CheckAndCompileExpression` | Tokenizer runs every token through `DCheckString`, eats every `_` (`goal_state_0`), inverted parity warning, numeric input fails; `_$qa_+1` = 51 | Hand scan keeping empty tokens; only enclosed tokens through `DCheckString`; explicit loop (also H-1) | ☑ `2973513` + `4fab4f9` (`lane/expression-path`, see [`lanes/expression-path.md`](lanes/expression-path.md)), pending DromEd |
| T-182 | P2 | `:918` `_DoQVarChecks` | Bare `kMonolog` throws on the first non-integer campaign write | `ePrintTo.kMonolog` | ☑ `719677f`, pending DromEd — `tests/test_qvar_consistency.nut` |
| T-183 | P2 | `:1304`, `:1334` `$` operator (falls through into `\xA7`) | Fallback to the shared bin table slices twice, looks up `ame` for `$name` | Give the § case its operator back before the fallthrough | ☑ `719677f`, pending DromEd — `tests/test_qvar_consistency.nut` |
| T-184 | P2 | `:1432-1443` `>` operator | `$` replacement in path/file fields throws for two of three forms | `find("$", replace + 1)`, slices instead of `split` | ☑ `719677f`, pending DromEd — `tests/test_qvar_consistency.nut`. `$qvar$` there still reads only the engine QVar |
| T-185 | P2 | `:1079` (`QVAR` binding), `:638` (`_tempstore._get`) | `QVAR()` expression helper always throws (unbound `GetQVar`, `_tempstore._get` turns `_GetQVarType` into a string) | `GetQVar.bindenv(::DScript)`; `::DScript._GetQVarType` | ☑ `2973513` + `4fab4f9` (`lane/expression-path`, see [`lanes/expression-path.md`](lanes/expression-path.md)), pending DromEd |
| T-186 | P2 | `:1982` `OnDPingBack` | `\` reply appends character codes to `gSHARED_SET`; assumes `gSHARED_SET` exists | `DCheckString(replywith.slice(1), kReturnArray)` + existence guard | ☑ `cfc2469`, pending DromEd — `tests/test_pingback_reply.nut` (`:1982`). Also fixed: the `/` operator kept a replier that answered `Reply(FALSE)` — `FALSE` is 0 and `0 != false` under Squirrel 3.2 (`:1361`), so `\` replies and `OnDPingBack=[null]` never kept it out. **Release blocker (review F-1):** the 0-reply skip assumes `SendMessage` returns null when no script replies — run the two MCP evals in CHANGES §12.8 before release |
| T-187 | P2 | `:1311-1320` (`$`), `:669-671` (`_get`), `:818` (`_GetQVarType`), `:943-957` (`SetQVar`), `:3449` (`DTrigQVar` subscribe) | `$name` / expressions read only the engine QVar table; non-integer QVars stored by `SetQVar` are invisible or stale | **User decision 2026-12-24: A + C.** A: `$name`, `_name_` and `GetQVar` read the engine QVar first, then the other tiers. C: a number onto an engine integer QVar stays there (float rounded half away from zero, WARNING); strings/vectors/tables are refused (ERROR); an engine write deletes a stale `qvar_<name>` slot. Review fixes `58c780a`: `DTrigQVar` subscribes to the engine QVar whatever its `Type` (F-1); null-handler guard (F-2); NaN/inf/out-of-range floats refused (F-3). Author 2026-12-24: `true`/`false` onto an engine QVar are stored as 1/0, with an INFO line | ☑ `719677f` + `2b4f7c8` + `58c780a` + `096b19c` + `211a72a`, pending DromEd — `tests/test_qvar_consistency.nut`, see [`lanes/qvar-consistency.md`](lanes/qvar-consistency.md) |
| T-188 | P3 | `:688-704` (`_tempstore._call`), `:1205-1213` (`[|` slots) | `_tempstore` clear skips entries; `_Ref` slots accumulate. Same pattern latent in `EndOverlay` | Collect keys, then delete | ☑ `2973513` + `4fab4f9` (`lane/expression-path`, see [`lanes/expression-path.md`](lanes/expression-path.md)), pending DromEd |
| T-189 | P3 | `:2268-2275` | Per-frame Off repeat is stopped by the same message, not the inverse (sharpens T-70) | Compare against the stored action in `InfRepeat` | ☑ `f5f3866`, pending DromEd — `tests/test_perframe_stop.nut` (`:2269`) |
| T-190 | P3 | `:2867` `DeRegisterAll` | Leaks copy and T-mode registrations | Duplicate of T-133 | ☑ via T-133 (lane A), pending DromEd |
| T-191 | P3 | `:2705` handler `OnBeginScript` | Drops or doubles overlays registered before it | Needs DromEd: are all constructors run before the first `BeginScript`? | ☐ |
| T-192 | P3 | `:1034`, `:1040-1047` `DeleteQVar` | Type `kNonScalarCampaign` deletes nothing | `<=`; also drop the name from `MissBinTables.names` | ☑ `719677f`, pending DromEd — `tests/test_qvar_consistency.nut` |
| T-193 | P3 | `:2203-2205`, `:2237-2238` | `FailChance` off by one (1 % behaves as ~2 %) | See [review](review/wave3/core-2026-12-24.md) | ☑ `ad6f95a`, pending DromEd — `tests/test_failchance.nut` (`:2205`, `:2238`). Double parameter read left to the hot-path lane |
| T-194 | P3 | `:532` `DGetStringParamRaw` | First-hit and prefix errors (same rewrite as T-40) | See [review](review/wave3/core-2026-12-24.md) | ☑ `8a67ddd`, pending DromEd — `tests/test_dhub.nut` (T-194). Loops over the hits until one sits at the start or after `;` and is followed by `=`. Stricter than before: the `=` must follow the key directly, so `"On = b"` now returns the default (was `" b"`); no in-repo caller (review F-6) |
| T-195 | P3 | `:3312` (`CheckQuest`), `:3373` (`OnBeginScript`) `DTrigQVar` | Name filter is a substring test; a missing name throws | Exact match; guard | ☑ `5fc01ce`, pending DromEd — `tests/test_trigqvar_names.nut` (`CheckQuest` `:3312`, `OnBeginScript` `:3373`). Also fixed: a non-matching base returned before the copy pass, so its copies never ran; `8481230`: a missing Condition no longer ends the copy chain (review F-2); `c3cae00`: a number-only `Name=5` is watched as QVar `"5"` (review F-6), an empty `Condition` is handled like a missing one |
| T-196 | P3 | several | Bare operator strings (`>`, `/`, one-char) and `Condition=""` throw — an empty Condition kills every message | One-char guard after the empty check; `if (Condition == "") return true`; `try` around conversions | ☑ `577dad4` (empty Condition), `969c4cc` (DCheckString), pending DromEd — `tests/test_operator_guards.nut`. HEAD: `DCheckCondition` `:2110`, one-char guard `:1151`, `[copy]` `:1180`, `&%x%` `:1228`, `//` `:1329`, `/x` `:1361`, `>x` `:1389`, `#`/`.` `:1622-1628`, `->` `:1630`, `IsNumber` `:195`. An empty `ExclusiveMessage=` stays off (`ifEmpty`). Bare `+`, `]`, `?`, `{`, `<`, `_` now return themselves (were 0/[], "", a zero vector, a throw); `c3cae00` (author decision 2026-12-24, review F-5): an empty value is an author error — `DBaseTrap.ReportEmptyParams` reports every empty key of the script once in the editor (constructor), `DCheckCondition("")` is false (fails closed, no throw), an empty `ExclusiveMessage=` is off |
| T-197 | P3 | `:1689-1693` (`DGetTimerData`), config `:140` | `kTimerKeyValue = "+="` never splits (T-94 survivor) | Single-char separator | ☑ `774648f`, pending DromEd — `tests/test_timer_keyvalue.nut` (`:1693`). No caller uses the mode |
| T-198 | P3 | `ReRegisterWithKey` (deleted; was `:2474-2487` at `b00c449`) | Registers the handler, not the instance; dead code | Fix or delete | ☑ `9175974` deleted (no call site) |
| T-199 | P3 | `:2759-2810` (`PerFrame_*`, `OnDoUpdates`), `:1895-1915` (`DBaseTrap.OnBeginScript`) | Per-frame bookkeeping risks (five items) | See [review](review/wave3/core-2026-12-24.md); needs DromEd | ☐ |
| T-200 | P3 | `:970` `SetQVar` | Scalar-campaign branch calls `BinGetTable` without `BinExists` | `BinExists` first | ☑ `719677f` — `tests/test_qvar_consistency.nut` (red only with a stand-in `Quest` that throws on a missing bin; the engine behaviour is unknown) |
| T-201 | P3 | `CompileExpressions`, `_tempstore._call` | A nested evaluation on **another** object (e.g. `::other.DGetParam("X")` inside an expression, with an `_` value on `other`) cleared the shared `_tempstore`: the outer expression lost its variables and `[\|…\|]` slots (`…*10 + _[\|@B\|]_.len()` gave 27, not 22) and `THIS`/`self` stayed on the inner object. Pre-existing; reachable since T-180. Lane G review F-G1 | `DScript._exprDepth`: only the outermost evaluation clears the store; a nested one sets `THIS` and restores the outer one on exit and on a throw. Nested evaluations share the variable namespace (an inner `a <- 1` is visible outside) | ☑ `3862cdc` (`lane/expression-path`), pending DromEd |
| T-202 | P3 | `DCheckString` `[\|` branch (`:1205-1213`) | `[\|…\|]` read through plain `DGetParam` (not inside an `_` expression) returns the slot name `"_Ref<id>_0"` and leaves the slot in `_tempstore`; only another object's clear removes it. Lane G review F-G5 | Return the array itself when not called from the scanner (the scanner is the only consumer of the slot name) | ☐ |
| T-203 | P3 | manual (`tools/odt_docgen.py`), `DTrapSetQVar.PrepareSetQVar` | The 0.81 example `{OffOperation}=#0` cannot work: `Operation` is read raw and compiled, `#` starts a Squirrel comment, the chunk becomes `return (` → "expression expected" (dstest probe). Not in the 0.71 manual; added by the 0.81 docs | Example text changed to `{OffOperation}=0`, ODT regenerated. That form was broken too: `Operation=0` arrives as integer 0 and the `!_Operation` guard in `PrepareSetQVar` treated it as missing, so nothing was written — the guard now tests `null` / `""` (dstest `T-203: Operation=0 resets the QVar`) | ☑ `4e13c15` (`lane/expression-path`), pending DromEd |
| T-204 | P3 | `DTrigQVar.CheckQuest` (name filter), `OnBeginScript` | A copy without its own `Name` (and no `TrapQVar`) is not filtered: it reacts to every QVar its base and sibling copies subscribe on the same instance (base `Name=alarm`, copy 2 no Name, copy 3 `Name=door` — `door` fires copy 2). Before lane H such a copy threw in `OnBeginScript`, so no mission relies on either behaviour. Pinned as "not filtered" in `tests/test_trigqvar_names.nut` | **Author decision:** keep, or let a no-Name copy inherit the base's names. Then document it in the manual's `DTrigQVar` section | ☐ author decision (review F-4, lane H) |
| T-205 | P3 | `DeleteQVar` ("No QVar name given") | `return DPrint(...)` is a tail call: the `DeleteQVar` frame is gone, `_GetInstance(4)` skips the direct caller and throws `the index 'self' does not exist` when called straight from a message handler (lane J review F-4) | `DPrint(...); return null`. The only such site in the `DScript` table; the other `return DPrint` sites are instance methods | ☑ `58c780a`, pending DromEd — `tests/test_qvar_consistency.nut` |
| T-206 | P3 | `GetQVar` `catch(wasblob)` (kNonScalar branch), reachable through `$name` / `_name_` since T-187 A | `$tbl` for a bin table without a key `tbl` reads `BinGetTable(tbl)[tbl]`; the missing key throws, the `catch` takes it for a blob and returns `Quest.BinGet(tbl)`. The mock returns the whole table; the engine may return a blob or throw (lane J review F-5) | **DromEd question:** `d.call("eval", "Quest.BinGet(\"<table qvar>\")")`. Then catch only "not a table", or document `$tbl` as `tbl[tbl]` with null for a missing key | ☐ |
| T-207 | P3 | `DScript_ModdingTools.nut` `DMyScript.DoOn()` | `DoOn()` takes no `DN`, but `DBaseFunction` calls `DoOn(DN)` — Squirrel throws "wrong number of parameters", so the editor-only `DMyScript` cannot fire (found by lane K, 2026-12-24) | Declare `DoOn(DN)` and read the key from that `DN` | ☑ (coordinator, 2026-12-24), pending DromEd — editor-only, no test |
| T-210 | P3 | `DHub` (docstring, `DHubParams`) | `DelayMax` (random delay between `Delay` and `DelayMax`) was listed in the old DHub docstring and parameter list but is implemented nowhere in the framework. Not in either manual | Implement in `DCheckParameters` for every script, or drop the name | ☐ deferred (user, 2026-12-24); the name stays reserved in `DHubParams` |
| T-211 | P3 | `DScript Core.nut:1671` (`{` box filter, `{>` mode) | `{>(x,y,z)` is meant to keep what lies outside the box, but the per-axis loop drops an object as soon as it is inside on **any** checked axis: an object at (1, 0, 100) next to a `(5,5,5)` box is dropped because x is inside. So `{>` keeps only objects outside on every axis. Pre-existing (found while testing T-104, CHANGES_AND_VERIFICATION 3.17) | drop only when inside on all checked axes (count the inside axes, or invert the loop); decide with the author whether the current meaning is intended | ☐ |
| T-212 | P3 | manual (`DOC/squirrel_script/DScript0.71.odt` text carried into 0.81, `>` file operator) | The manual writes the begin,end form as `>Path>File>Keyname>>#skip,#end`. Taken literally, `"#3".tointeger()` throws in the `>` operator; the code expects plain numbers (`>>3,0`, as the worked example shows). Wording only | write `>>skip,end` (plain numbers) in the manual via `tools/odt_docgen.py`; no code change | ☐ |
