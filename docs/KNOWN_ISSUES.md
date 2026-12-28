# DScript V2 — Known Issues (pre-alpha 0.81)

**Read this before you build a mission on V2.**

V2 is a pre-alpha rewrite. Two static review passes over the framework (2026-08-02…05) confirmed
**141 defects** — 55 in the base classes, 86 in the individual scripts. Most of them now have a fix
on the `worktree-review-fixes` branch, and a status re-verification on 2026-08-18 checked those
fixes against the code rather than against the rollout notes.

**Nothing on that branch has run.** Every fix below is a static edit traced against the failure it
was meant to remove; none has been loaded in DromEd, none has been played. So this file has two
halves, and the difference between them matters:

- **Still broken** — do not build on these.
- **Fixed, unverified** — the bug is gone from the source. Whether the script now *works* is
  unknown. Treat these as "worth trying, report what happens", not as "safe".

The fix list with file:line is [`OPEN_TASKS.md`](OPEN_TASKS.md); the full findings live in
`docs/review/wave1/` and `docs/review/wave2/`; per-change test recipes are in
[`CHANGES_AND_VERIFICATION.md`](CHANGES_AND_VERIFICATION.md).

If your feature is not listed here, that does not mean it works. It means nobody has looked at it
yet, or the review found smaller problems than the ones below.

## Rule of thumb for the alpha

- Treat **TurnOff / cleanup paths** as unverified everywhere. They were systematically worse than
  the TurnOn paths — effects leaked, countdowns survived, timers restarted, `OnEndScript` overrides
  dropped framework registrations — and they are the paths least likely to be exercised by a quick
  test.
- Keep an eye on `monolog.txt` / `Thief2.log`. Set `[ScriptName]Debug=1` in a Design Note to see the
  framework's own stage-by-stage trace for that object.
- **`script_reload` after editing a Design Note.** The engine parses a Design Note once per script
  instance, and the framework now also remembers per object whether a script has any parameters
  of its own and whether `Debug` is on (T-142, T-145). Edits made in DromEd without a reload may
  not be seen. *(Unverified in DromEd.)*
- Report anything that throws. On this branch a stack trace is data, not a surprise.

---

## Still broken

| Script / feature | What happens |
|---|---|
| `DHub` | Rewritten in this release (T-40), but nothing in it has run in DromEd yet. A message named like a parameter (`Delay`, `Count`, …) cannot have an entry; `DHubCopies` is not supported — use numbered entries `DHub<Msg>2=…`; `DelayMax` is not implemented (T-210). Inside an entry string, keys an entry does not read (`To=`, `On=`, typos) are ignored with an editor error. `DHub.DGetStringParam` is stricter since T-194: write `Key=Value` with no space before the `=` (`"On = b"` returns the default). |
| `set dhelp` | Empty stub. So is the hello banner — it is gated behind a version higher than this one. |
| `DRayAttach`, `DArmAttachmentUseObject` modes 2 and 3 | Documented but not implemented / labelled experimental by the author. |
| `DSubInventory` auto-remove-when-empty | Implemented, then deliberately discontinued. |
| `DRay` particle-count scaling | The scaling maths is self-cancelling, so the particle count never changes. The lifetime-scaling path (`Scaling=1`) was repaired separately and is in the unverified list below. |
| `DAutoTxtRepl` subtables | Always overwritten; the `#` → 0 range is not handled, and a cell with two `[`…`]` groups only removes the tokens of the last one. |
| `>` operator | No FM-relative resolution. |
| `Copies` above 9 | Now parses, but nothing has confirmed the higher suffixes behave. `DTeleportStatic` is still read under a hard-coded name (T-100). |
| `DHudCompass` while leaning (T-162) | In the default mode the compass may tilt the wrong way while you lean; `ExactRotation=1` keeps it level instead. Which one is right is unknown until tested in DromEd. |
| `DObjectPanTo` with a large `Offset` (T-165) | In the default (basic) mode an `Offset` beyond ±180 pans the long way round. Use `ExactRotation=1` or keep offsets within ±180. |
| `DTrapDeleteQVar` (T-272) | Deleting a QVar does not fire `DTrigQVar`. |
| `DAutoTxtRepl` CSV rows (T-289, T-290) | A `_`-prefixed file does not replace a category. A plain row for a category that already exists keeps `a,b` as one entry; on a nested category it aborts the import. |
| `DAutoTxtReplType=DBookWithSide` (T-291) | A category with fields cannot be named as the type: script error. |

## Fixed on this branch — unverified, please test

Each of these was confirmed broken by review and has a fix in the source. **None has been run.**

| Script / feature | What was wrong |
|---|---|
| `@` on a meta property, `LootSounds` total (T-242) | An object reached along two inheritance paths (meta property on the object and on its archetype) was returned twice: double relays, double loot total, `?` picked it twice as often. Now each object once, in first-seen order. |
| `DStdButton` press (T-248) | `[source]`, `[culprit]` and `ToQVar` saw the sender of the last message (or nothing), not the presser or the colliding object. |
| `DNotSuspAI` damage (T-254) | The attacker was looked up from the last sender, so player damage could miss and not end the disguise. |
| `DTrigger` `SingleOff` (T-249) | `DObjectPanTo` sent the `TOn` messages when a viewer arrived and never read `TSingleOff`. With `TDelay` (seconds or frames) it did so until T-273. |
| `DCompileTrap` without `DCompileTrapCode` (T-263) | Did nothing and said nothing. Now prints an error. |
| In-game log without its log file (T-264) | Threw a script error on every frame. |
| `set deditor` announce (T-271) | Editor-only scripts never announced themselves. |
| `DPingBack` reply (T-285) | Went to the sender of an earlier message, or nowhere, instead of to the object that pinged. `[source]` in the `OnDPingBack…` parameters resolved to that earlier sender too. |
| `DSpy` (T-261) | Did not print `BeginScript`, `EndScript`, `Timer` or `DPingBack`. With the default `DSpyIgnore` it prints `Timer`; `BeginScript` and `EndScript` are in the hidden set. |
| `DAutoTxtRepl` CSV `{…}` cells (T-286, T-101) | All fields were written to one slot named `key` and lost. |
| `DAutoTxtRepl` with `KeepIndex` (T-288) | Every detected model of such a category threw a script error. |
| `DAutoTxtRepl` in game (T-287) | `kUseInGame` alone did not run it; each object also needed `DAutoTxtReplMode=2`. |
| `DAutoTxtRepl` `Mode=0`, `kUseInGame=2` (T-270) | TurnOn threw on unparsed tables; `kUseInGame=2` left the script out of the game. |
| `delete TexTable["Category:value"]` (T-274) | Threw "the index does not exist". Editor and config use; works in files loading after `DScript_ModdingTools.nut` and at runtime. In `DSConfig*` files the tables are plain Squirrel tables. Before the first `DAutoTxtRepl` TurnOn they hold no CSV values. |
| `DAutoTxtRepl` in the editor (T-255) | Placing it overwrote Squirrel's `type()`, which other DScript code calls. |
| `DHitScanTrap` | Dead in both directions: `DoOff()` had the wrong signature so every TurnOff threw, TurnOn threw unless *both* `TOnResult` and `TOffResult` were set, and a vector `From` never reached the raycast. |
| Persistent save (`DPersistentSave`, `DPersistentSaveSimple`, `DPersistentSaveTrap`) | Four independent fatal faults in the read/parse/relay chain, each sufficient on its own. Still the least-trustworthy area here — do not build campaign-persistent state on it without testing first. |
| `DTrigQVar` | Never subscribed to any QVar, so it never triggered; and the subscription path recursed unboundedly on every QVar change. |
| `DDirector` with `CycleMode` (T-247) | Threw a script error at the last waypoint. It now goes on along the closing `TPath` link into the next round; cancelling such a ride ends it. |
| `DPortal` with `DPortalTarget` or `DPortalDelay` (T-250) | Threw a script error on TurnOn or when the delay ran out. |
| `DDrunkPlayerTrap` (T-251) | `Delay`, `Repeat` and capacitor falloff did nothing. |
| `DRenameItem` with `[Timer]` and an object name (T-252) | Threw on the first tick. |
| `DModelByCount` (T-253) | Wrote no QVar. Its parameter is `DModelByCountVar`, else the Trap->Quest Var property. |
| `DImUndercover` modes | A bitwise `\|` where `&` was meant made every mode always apply, so `DImUndercoverMode` had no effect. Custom metaproperties were applied only to already-alerted AIs, the opposite of the intent. |
| `/` ping-back chain operator | Died on a typo whenever the message carried data. |
| `DTeleportPlayerTrap`, `DTPBase` offsets, `DPortal` | Inverted conditions and mis-assigned locals: `DTpY`/`DTpZ` were dead and the ScriptParams-destination fallback never ran. |
| `DRenameItem.OnCreate`, `DStackToQVar`, `DNotSuspAI.OnDamage` | Each threw on an undefined name or a call on a non-function. `DRenameItem.OnCreate` was reported fixed once and was not — it is fixed now. |
| Design Note parsing | `]objs]links` indexed the wrong parts, `==` in a `Condition` never matched, `&<LinkType` net traversal stopped after one hop, an empty value (`Foo=;`) threw instead of defaulting, and `<x,y,z>` threw on the documented closing `>`. |
| QVar writes | Most `SetQVar` calls for non-default storage types threw instead of writing; the `"` append operator discarded its result; `DTrapDeleteQVar` without an explicit `Type` failed. |
| Mission init / cleanup | A misspelled data key made the mission-init block re-run on every load, and mission-scoped bin tables were never purged between missions. |
| HUD / per-frame updates | After the last consumer deregistered, the per-mid-frame subsystem refused to re-attach until a save/reload. Affected `DHudObject`, `DHudCompass`, and `DObjectPanTo`'s per-frame mode. Core also hard-referenced `DHudObject` even when `DScript SFX.nut` was not shipped. |
| `DObjectPanTo` | Removing a viewer inside its own loop skipped an element (the author's own `#BUG` note). The repair for it then made `DoOn` throw whenever every viewer already faced the target — fixed in turn. A frame delay on its finish messages (`TDelay=1F` with `TOff`/`TSingleOff`) restarted the pan every frame and relayed nothing (T-212). |
| `DTweqDevice` | Non-functional in both directions: the `Joints` list never split, so it built property names like `"Joint1,2,3,4,5,6AnimS"`. |
| `DHitScanTrap` ignore set | Restoring the ignored objects baked a permanent local `RenderType` override onto every object that inherited one from its archetype. |
| `DRenameItem` `NoRestart` | Never blocked a second countdown — the expiry path cleared the very marker it checks. |
| `>` file operator | The documented 5-field form (with an explicit separator) read two fields past the end and killed the whole parameter parse. |
| `DTrapSetQVar` multi-assignment | The `TrapQVar` property never split on `:;`, so the whole raw string was written into one QVar. |
| `DDrunkPlayerTrap` | Fade values were corrupt after the first tick. |
| `DAddScript` | Slot check accepted a slot holding a *different* script. |
| `DDirector` | Crashed on TurnOff-before-TurnOn; link data conversions threw on non-numeric data. A `TDelay` on a waypoint message (`OnReachedWaypoint1TDelay=…`) never relayed — a frame delay even restarted the ride every frame (T-211). A leaving or endpoint relay ignored `DDirectorTOn` and the `On<msg>TOn` you set: it relays as Off, so it now reads `On<msg>TOff` > `DDirectorTOff` > `TurnOff`, and the editor warns about a key for the wrong direction (T-215). A ride saved while running threw at the load unless `DDirectorFixedTime` was in the Design Note, and a `FixedTime=0` ride lost its per-frame updates (T-244). |
| `CONTAINED()` in expressions (T-216) | `CONTAINED(obj, container)` threw on every use. It and the `DInventoryMaster` scripts now read the "not held" constant as `ECONTAIN_NULL`, the spelling in the engine reference. |
| `cDIngameLogOverlay` | Negative-Y positioning used the wrong axis. Whether the background box still resizes is unconfirmed. |
| Counters / capacitors | Were initialised in the editor only, so objects created at runtime never got them. |
| `DRay` | Crashed on the **second** TurnOn in the default configuration and never destroyed the particle object it created on TurnOff. Its `Scaling=1` lifetime path wrote a property field name that did not match the one it read. |
| `Copies` | `DRay` (DoOff), `DDrunkPlayerTrap`, `DHudObject` (Rotation/Spin), `DDirector` (Freelook), `DStackToQVar` / `DModelByCount`, `DNotSuspAI` subclasses, `DPortal` and `DImUndercover` all read hard-coded script names, so the 2nd–9th copy read the 1st copy's parameters. |
| `DAutoTxtRepl` CSV import | Its cell parser never split at all (the separator was matched as one literal substring), and repairing that woke a latent out-of-range bug in the same loop. Editor-only path, entirely unexercised. |
| `&%anchor%LinkKind` re-anchor syntax | Threw a type error — the branch passed a char literal where `DivideAtNext` needs a string, so the whole `&%…%` form was dead (T-28). |
| `+` combine operator | Lost its **first** element: the code removed index 0 expecting a leading empty split token that NewDark's `split()` never produces, so `"+A+B"` applied only `B`. Affected every `+` list, e.g. `DCopyPropertyTrapProperty` and `DStackToQVar`'s `Contained` trigger (T-29). |
| `>` file operator — speed and edge cases (T-150, T-151, T-157) | Every evaluation re-opened and re-scanned its file (up to ~9 ms on a 32 KB file; now ~10–25 µs). The `#0>1,0` line form kept a Windows `\r`, so numbers did not parse. An empty file caused a script error. |
| `DDrunkPlayerTrap` on SS2 (T-170) | Called Thief's `DrkInv` speed functions on SS2, where that service does not exist; now uses `ShockGame`. |
| `DGoMissing` (T-217) | Frobbing the object threw at `Object.EndContact`: the MissingLoot marker was never finished and never calmed down from `blood` to `missingloot`. |
| `DDirector` rides (T-246) | A default ride threw at a waypoint, because the camera timer overwrote the waypoint index, and any ride started over after loading a save. A ride saved mid-way with an older script version does not continue. |
| `DDumpModels` parameters (T-171) | Read without the script-name prefix. `DDumpModelsFirst` etc. now work; the bare names still do. Its `Screenshots` mode is still broken (T-173). |
| `DHitScanTrap` ignore set (T-172) | `DHitScanTrapIgnoreSet` is now accepted next to the old `DHitScanTrapignore_set`. |
| `DTrapDeleteQVar` / `DScript.DeleteQVar` | Every call threw: the QVar trigger registry (`DScript.Quest`) shadows the engine's `Quest` service inside the library, and `DeleteQVar` called it unqualified (T-120). |
| `Copies` with `ExclusiveMessage`, `Delay` or `CapacitorFalloff` on a copy (T-121, T-122) | A copy's `ExclusiveMessage` silenced the base script from script start, and each copy `Delay`/`CapacitorFalloff` timer made the base script drop the next message. An exclusive copy still stops the *later* copies (copy 2 blocks copy 3), as a base `ExclusiveMessage` stops all copies — intended, confirmed 2026-12-24. |
| `Copies` of `DTrigger`-based scripts with T-side timing (T-131) | A copy's `TDelay` never fired, and its per-frame T repeat relayed the wrong message and was lost after a save/load. |
| `DTrigger` T-side `Count` / `Capacitor` (T-134) | `TCount`, `TCapacitor`, `TOnCapacitor`, `TOffCapacitor` and `TCapacitorFalloff` on any `DTrigger`-based script (`DHitScanTrap`, `DObjectPanTo`, `DRenameItem`, …) were silently ignored, for the base script and its copies. **Behaviour change:** they gate now, so a mission whose Design Notes carry one of these keys (by accident or from copy-paste) behaves differently after the update — check such Design Notes. |
| Per-frame registrations at script end (T-133) | When an object with a per-frame repeat was destroyed, only the first registration was removed; copies' and `DTrigger` T-side repeats kept running against the dead script. |
| Campaign-blob QVars (T-124) | `kCampaignBlob` writes fell through into `Quest.Set` as well, and `DTrigQVar` subscribers were never notified. |
| `>` file operator — a failed read (T-141) | A file that was found but could not be read made the offset-key form and `getParam` throw; it now resolves as absent. |
| Empty parameter values (T-196) | `Condition=""` or `OnCondition=;` threw on **every** message, so the script did nothing at all. An empty value is now treated as an author error: in DromEd every empty key of a script (`Key=` or `Key=""`) is reported once with an ERROR line when the script loads, and at run time an empty condition **blocks** its direction (no exception). An empty `ExclusiveMessage=` blocks nothing. Use `[null]`, a value, or remove the key. |
| Bare operators as values (T-196) | A parameter value that is only an operator character (`&`, `/`, `>`, `$`, `#`, `-`, …), or `>x`, `[copy]` with a missing key, `#x`, `->`, `//`, threw. They now come back as the plain string (`[copy]` and `>x`: nothing, with a monolog warning). |
| `OnDPingBack=\…` reply (T-186) | A `\` reply put character codes into the `//` chain's result, used as object ids; outside a chain it threw. A replier whose DScript answers `Reply(FALSE)` (`\` replies, `OnDPingBack=[null]`) was still added to the result. |
| An error inside a copy's or `DTrigger`'s own handling (T-91) | A Design Note error hit while a script ran a copy's per-frame action, a `DTrigger` T-side per-frame relay, a `DTrigger` re-register at load, the end of a `DRenameItem` copy's countdown, or a `DDirector` waypoint relay left the whole object reading the copy's (or T-side) parameters until reload. The error still shows; the next message is read under the right name again. |
| Per-frame repeat started by `TurnOff` (T-189) | `Delay="1F"` started by `TurnOff` ignored `TurnOn` and was stopped by a second `TurnOff`. Now the inverse message stops it. |
| Stopping `Repeat=-1` or a per-frame repeat (T-123) | The stopping (inverse) message went through `Count`, `Capacitor` and `FailChance` first; with `Count=1` it was always swallowed and the repeat never ended. The stop now skips those three and no longer uses up a charge. **Behaviour change:** a `Condition`/`OffCondition` still gates the stop on purpose — a failing condition keeps the repeat running. |
| `FailChance` (T-193) | `FailChance=N` failed N+1 of 101 times (1 % behaved as about 2 %). It is exactly N % now — a small behaviour change. |
| `DTrigQVar` names (T-195) | A name matched any QVar it contained (`alarm` reacted to `a`), and copies of a `DTrigQVar` never ran for a QVar the base did not listen to. Names match exactly now (case-insensitive) — a mission that relied on the substring match behaves differently. Without `Name` and `TrapQVar` it threw at script start. |
| `_` expression operator (T-180, T-181, T-185, T-188, T-201, T-202) | As a parameter value (`DRelayTrapTOn=_1+1`) it always threw. In `Condition` and the QVar traps an operand followed directly by an operator character (`_$q_+1`, `_$q_>3`) was misread, every underscore was removed (so `goal_state_0` and `"a_b"` broke), and `QVAR("name")` threw. Now an `_` only delimits an operand when a DScript operator character follows it; other underscores are kept. Strings in quotes are left alone, and an `_` next to a parenthesis is still a wrapper (`(_5_)` is 5). Variables from one expression no longer leak into the next, `[\|…\|]` operands no longer pile up per evaluation (nor a `[\|…\|]` in a plain parameter, which used to return a placeholder string instead of the set), and an expression that evaluates another object's `_` parameter keeps its own variables and `self`. **Limit:** a name ending in `_` right before an operator character (`x_<3`, `{a=x_}`) opens an operand — put a space after the `_`. Vector operands (`_<1,2,3_`) are probably unusable: the operand's text form is spliced into the code, and a vector has no literal form (untested in DromEd). |
| `DTrapSetQVar` `Operation=0` (T-203) | An `Operation` of plain `0` was taken for a missing one and nothing was written. The manual's example `{OffOperation}=#0` could never work (`#` starts a comment); it now reads `{OffOperation}=0`. |
| Non-integer QVars and `$name` (T-187, T-182, T-183, T-192) | `$name` and `_name_` saw only engine (integer) QVars, so a float, string or vector QVar written by `DTrapSetQVar` was invisible to them, and `$name` then looked up the name without its first letter. Writing a float onto an existing integer QVar (`Operation=VAL + 0.5`) forked a second copy, after which `$name` and the QVar traps disagreed. Now `$name` and `_name_` read every QVar kind (engine QVar first). **Behaviour change:** a number written onto an existing integer QVar stays an integer QVar — a float is rounded half away from zero (5.5 → 6, −2.5 → −3) with a WARNING; a string, vector or table is not written (ERROR). Delete the QVar first to change its kind. An old save that already holds both copies reads the integer one, and the next write removes the other (also when a raw `Quest.Set` — `DStackToQVar`, a stock trap — created the integer QVar after a float one; the float copy is dropped without a message). **Also changed:** a `DTrigQVar` listens to the engine QVar whatever its `Type`. `true`/`false` (e.g. the result of `VAL > 3`) are stored as 1/0 with an INFO line (`INFO: QVar 'x': bool true stored as 1 …`). `null`, NaN, infinity and floats outside the integer range are refused onto an integer QVar too. In `$name` a float/string/table QVar now beats a config variable or a `MissionConstants` entry of the same name; in `_…_` a bare word that is not a local or global (`_"x" + guard_`) now reads a non-integer QVar of that name instead of staying the word. `$name` resolves a string value again (`$a` with `a = "$b"` gives `$b`'s value); `_a_` gives the string as is. A `$name` that is not an engine QVar costs up to four more engine calls (one reads the whole `SharedBinTable`). Also fixed: the first float written with `Type=1` threw, and `DTrapDeleteQVar` with `Type=-3` deleted nothing. |
| `>` file operator with `$` (T-184) | `>strings>lvl$.str>key` (difficulty) and `>strings>$qvar$x.str>key` threw; only `a$qvar$b` worked. All three forms work. |
| Empty fields in `>`, `<x,y,z>` and the `{(x,y,z)` box (T-117, T-104) | `split()` dropped empty fields, so `>strings/>file.txt>Key>>1,0` lost its empty offset field and `<1,,3>` its middle component; the fields after them moved up one place. An empty field now keeps its place: in `>` it skips that field (an empty file or key field is a `wrong format` ERROR; **behaviour change:** `>[me]>>objnames` with a doubled `>` used to read the name and is a `wrong format` ERROR now — write `>[me]>objnames`), in a vector it is 0, in a `{` box it leaves that axis unchecked. `<1,2,>` threw; it is `(1,2,0)` now. The `{` box read the anchor and object positions as `pos[0]`; the engine documents only `.x` `.y` `.z` on a vector (and the test mock throws on `[0]`), so the box form probably never worked. It reads `.x` `.y` `.z` now. **Behaviour change (T-213):** `{>(x,y,z)` (outside the box) dropped an object inside on any one checked axis, so it kept only objects outside on every axis; it now keeps every object outside the box (outside on at least one checked axis). `{<` is unchanged. |
| `DHudObject` / `DHudCompass` rotation | An earlier rewrite (`37d551d`) made `DHudObject` stop following the view. The original behaviour is the default again. `ExactRotation=1` (also for the `Offset` of `DObjectFaceTarget` / `DObjectPanTo`) combines rotations on several axes correctly. DromEd test: [`HUD_ROTATION.md`](HUD_ROTATION.md). |
| `DDirector` pause on the first link or around a jump (T-275) | The ride did not stop there; `LeavingWaypoint<n>` was sent twice at the start and after a jump. |
| `DDirector` jump (`Speed=0`) onto the last waypoint (T-276) | Without `CycleMode` the ride did not end. |
| `DDirector` destroyed mid-ride (T-245) | The camera stayed attached, the HUD hidden and the inventory locked. |
| `DPortal` without offset and without `ScriptParams` link (T-259) | Teleported by a meaningless offset. |
| `DRayTo`/`DRayFrom` given as an object name (T-265) | Every TurnOn added one more effect. An unknown name is skipped, with a monolog warning in the editor. |
| `DRay` with `Scaling=0` (default) (T-266) | With several targets, or on a repeated TurnOn, the effect sat in the wrong place. |
| `DRay` with several targets or a moving target (T-279) | An effect could keep the template's size or an old lifetime. |

## System Shock 2

SS2 support has open gaps the author marked `#HELP ME`: the correct log filename, whether
`taglist_vals.txt` exists, and how `sContainMsg` is generated. Treat V2 on SS2 as untested.

## Editor-only scripts

`DScript_ModdingTools.nut` is editor tooling (`DSpy`, `DAutoTxtRepl`, `DDumpModels`, `DEditorTrap`,
`DTestTrap`, `DPerformanceTest`). If you ship a mission whose objects reference `DTestTrap` while
that file is absent, the framework's debug paths that call `DTestTrap.DumpTable` will throw — in
`DMultiMessage`, in `DDirector`, and in the QVar traps, all under `Debug=1`. Either ship the file or
keep `Debug` off in a release. `set deditor` makes editor-only scripts announce themselves so you
can catch them before shipping.

## What has not been reviewed at all

The undercover suite still has no line-by-line review — only its tracked bugs were fixed.
`DScript_ModdingTools.nut` had none until the 2026-08-18 pass, which covered its CSV-import path
only; the rest of the file is still unreviewed.

## `>` file operator — caching (2026-12-24)

- **A same-length edit shows only after the scripts reload.** Files read by `>` are cached until
  the OSM reloads its scripts: on `script_reload`, on every return from game mode to the editor,
  and on every mission load (`DOC/squirrel_script/ReadMe.txt`). Inside one game-mode session, an
  edit that changes the file's length is picked up on the next evaluation; an edit that keeps the
  length (for example `5` → `7`) is only seen after the next reload. *(Unverified in DromEd.)*
- **An `#offset` at or past the end of the file now resolves as absent**, every time. Before,
  it silently behaved like `#0`. Each such evaluation writes a warning to the editor monolog, not
  to the screen (T-140).
- **The file's location is remembered per file name** (T-155) until the scripts reload. A file
  that is not found is searched for again next time, so adding it later works. If a found file is
  deleted, that evaluation is absent and the next one searches again. A copy placed in a
  higher-priority search folder while the old one still exists is only picked up after a reload.
  *(Unverified in DromEd.)*
- Still open: `print()` / `toblob()` on a `dfile` closes its stream (T-156); `dCSV` never
  normalises smart quotes (T-153).

## `dfile` / `dblob` search — behaviour changes (2026-08-18)

If you use `dfile`, `dblob` or `dCSV` directly, four things changed:

- **`find()` is now raw-byte and no longer treats `\` as an escape character.** A backslash in a
  pattern matches a literal backslash in the data. Escape handling remains in `getParam`,
  `getParam2` and `tostring()`, where it was ever meaningful. No skipping search algorithm can
  honour a byte it jumps over.
- **`find()` no longer stops at a NUL byte in the data.** Searches over binary files that
  previously truncated silently now run to the end.
- **`find()` returns `false` — not `null` — when a `stopString` was hit.** This is what the
  contract always said; the old code collapsed both to `null`.
- **Patterns containing bytes `>= 0x80` now match.** `§`, `°` and smart quotes previously failed to
  match past their first character. If you worked around that by searching for only the first
  character, that workaround now behaves differently.

Also fixed: `dblob("...\\").tostring()` — a blob ending in a lone backslash — used to throw
*index out of range*.

## Reporting

Bugs not listed here are welcome — please include the Design Note of the object, the game (T1/T2/SS2)
and the relevant `monolog.txt` / `Thief2.log` tail.
