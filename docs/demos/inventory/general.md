# Inventory: `DScript General.nut` and `DT2UndercoverWeapons.nut`

For planning in-game demo setups. Source state: commit 59841ae. Read from code only; nothing here was
run in DromEd or dstest. Every Design Note (DN) example is "(derived from code, unverified)".
16 classes: 13 in `DScript General.nut` (G:), 3 in `DT2UndercoverWeapons.nut` (W:).
C: = `DScript Core.nut`.

## Common notes

- "inherits DBaseTrap params" = `On`, `Off`, `Count`, `Capacitor`, `OnCapacitor`, `OffCapacitor`,
  `CapacitorFalloff`, `Delay`, `Repeat`, `FailChance`, `Condition`, `OnCondition`, `OffCondition`,
  `ExclusiveMessage`, `Copies`, `Debug`, `ResetCount` message. "inherits DRelayTrap params" adds
  `TOn`, `TOff`, `Target`, `TDest`, `OnTarget`, `OffTarget`, `OnTDest`, `OffTDest`, `ToQVar`,
  `PostMessage`. "inherits DTrigger params" adds the `T`-prefixed gate namespace (`TCount`,
  `TDelay`, `TRepeat`, `TCapacitor`, `TFailChance`, `TCondition`, ...).
- A class with its own `On<Message>` handler never passes that message to `OnMessage`, so that
  message cannot be used in `<Script>On/Off`.
- `SqRootScript` classes (SafeDevice, DGoMissing, BlackJack, Sword, Arrow) read no DN parameters:
  no On/Off remap, no Count/Delay, no Debug.
- A plain word such as `player` stays the string "player" (C:1209-1211). `[player]` gives the
  object id `::PlayerID` (C:1228).
- Manual sources: `tools/odt_docgen.py` holds text only for DStackToQVar, the undercover suite, a
  DHitScanTrap note and known issues. Other class text in `DOC/squirrel_script/DScript0.81.odt` is
  carried over from 0.71.

---

## SafeDevice  (G:3, parent SqRootScript)

Purpose: the player cannot frob a lever/button again until its joint animation has finished.
Mapper use: levers that must not be flipped back midway. Game: both.

- DN params: none.
- Messages: `FrobWorldEnd` (G:11) adds metaproperty `FrobInert`; `TweqComplete` (G:15) removes it,
  only for `Type == kTweqTypeJoints`.
- Requires: metaproperty `FrobInert` (stock) and a joints tweq that actually completes on frob
  (stock lever / `StdLever` behaviour). Without one the object stays inert for good.
- Example (derived from code, unverified): no DN. Add script `SafeDevice` to a lever that has
  Tweq->Joints, next to its normal lever script.
- Manual: not mentioned. Open T-rows: none. Test recipe: CHANGES_AND_VERIFICATION 9.1.

## DStdButton  (G:22, parent DRelayTrap)

Purpose: replacement for StdButton with DRelayTrap relaying, lock sound, TrapControlFlags.
Mapper use: a button that directly sends messages to `ControlDevice` targets. Game: both
(`DarkGame.FoundObject` skipped on SS2, G:64).

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `RealFrobOnly` | G:46, 96 | false | 0/1. 1 = ignore physical hits (arrows etc.) |
| `LockSound` | G:59 | "noluck" | schema name |
| `OnCondition` / `OffCondition` / `Condition` | G:81, 86 | true | condition string |

Inherits DRelayTrap params. `DefOn` and `DefOff` are null (G:40-41): by default no message turns
it on/off; only a frob or a collision presses it. `DStdButtonOn=TurnOn` makes it relay on a
message, which bypasses the lock and TrapFlags.

- Messages in: `FrobWorldEnd` (G:105), `PhysCollision` with `Submod == 4` from anything that is not
  `Avatar`/`Creature` (G:93). `BeginScript`, `EndScript` chain to base.
- Messages out: `TurnOn` (or `TOn`) to `&ControlDevice`; `TurnOff` only when TrapFlags has Invert.
- Properties: reads `CfgTweqJoints` and adds `JointPos` (G:44); reads `Locked`, `TrapFlags`; writes
  `Locked` for Once (G:74). Schema env event "Event Activate"; ActReact `tweq_control` activates
  the joints tweq. Subscribes collision messages unless `RealFrobOnly`.
- QVars: `ToQVar` only (inherited).
- Caveat TODO(candidate defect): `SourceObj` is set only in `DBaseFunction` (C:2149), which the
  frob/collision handlers bypass. So `[source]`, `[culprit]` and `ToQVar` are null or stale on a
  push. Also `Copies` are not pressed: ButtonPush runs once under the current name.
- Example (derived from code, unverified): button object (archetype with button joints tweq),
  script `DStdButton`, `ControlDevice` link to a door or light.
  `DStdButtonTOn=TurnOn;DStdButtonRealFrobOnly=1;DStdButtonLockSound=noluck`
  Remove the stock `StdButton` script or both will fire.
- Manual: "DStdButton (a DRelayTrap)" covers LockSound and Once; `RealFrobOnly` is not documented.
- Open T-rows: none. Recipe: CHANGES_AND_VERIFICATION 9.2. dstest: test_dscript_traps.nut:60, 80.

## DHitScanTrap  (G:113, parent DTrigger)

Purpose: raycast from A to B; message the hit object and relay On/Off depending on what was hit.
Mapper use: tripwire / laser beam / "is the player looking at X". Game: both
(RenderedOnly flag needs T2 1.27 / SS2 2.48).

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `From` | G:162 | self | object name/id, `[player]` (camera position), vector `<x,y,z` |
| `To` | G:163 | self | same; From and To both `[player]` = 50 units ahead of the view |
| `IgnoreSet` (old `ignore_set`) | G:187 | none | object set; IgnoreSet wins |
| `RenderedOnly` | G:200 | 2 | 2 = only Normal/Unlit objects, 0 = all |
| `IgnoreAI` | G:200 | 0 | 1 = skip mesh objects. Added to RenderedOnly as bit flags |
| `HitMsg` | G:206 | "DHitScan" | message(s), `+` list, `[n]Stim` |
| `TOnResult` | G:209 | "34" | digits: 1 nothing, 2 terrain, 3 object, 4 mesh (AI) |
| `TOffResult` | G:217 | "" (never) | same digits; ignored if TOnResult matched |
| `Triggers` | G:210, 218 | none (any) | object set / names; filters on the hit object, so results 1/2 never pass |
| `AutoOff` | G:213, 221 | false | 1 = stop an infinite Repeat after firing |

Inherits DTrigger and DRelayTrap params.

- Messages: in `TurnOn` (runs one scan), `TurnOff` (stops repeats only, no scan, no relay,
  G:237-256). Out: `HitMsg` to the hit object; `TOn`/`TOff` (default TurnOn/TurnOff) to Target
  (default `&ControlDevice`).
- Properties: temporarily writes `RenderType`=1 on IgnoreSet objects and restores it.
- SetData: `<script>TInfRepeat`, `<script>TDelayTimer` (T side).
- Caveat: `From=player` (plain word) does not take the camera branch (compares a string with
  `::PlayerID`, G:168); use `[player]`. TODO(check whether ObjRaycast accepts the string "player"
  as ignore object). The recipes in CHANGES_AND_VERIFICATION 9.3 use `player`.
- Example (derived from code, unverified): marker A with `DHitScanTrap`, `ControlDevice` link to a
  light; a second marker named `BeamEnd` across a doorway.
  `DHitScanTrapTo=BeamEnd;DHitScanTrapRepeat=-1;DHitScanTrapDelay=0.5;DHitScanTrapTriggers=[player]`
  TODO(verify that Triggers=[player] matches: the player must be hit as object/mesh).
- Manual: heading still says "(a DRelayTrap)" (the 0.81 note below it says DTrigger). Documents
  From, To, HitMsg, TOn/TDest, Triggers. Not documented: TOnResult, TOffResult, RenderedOnly,
  IgnoreAI, IgnoreSet. "By default when any object is hit" is true; walls (result 2) do not count.
- Open T-rows: none specific (T-15, T-116, T-172 done, pending DromEd).

## DWatchMe  (G:261, parent DBaseTrap)

Purpose: creates `AIWatchObj` links from AIs to this object so they perform its watch response.
Mapper use: guards relight torches, react to an object, follow through portals. Game: both
(AI watch system).

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `Target` | G:291 | "@human" | object set: name, id, `@Archetype`, metaproperty set |

Inherits DBaseTrap params. `DefOn="BeginScript"` (G:279), so TurnOn does nothing unless
`DWatchMeOn=TurnOn`. Off = TurnOff.

- Links: On creates `AIWatchObj` target -> self (no data set; engine fills from `AI_WtchPnt`).
  Off destroys ALL `~AIWatchObj` links on self (G:297), also ones it did not create.
- Properties: if the archetype has (or inherits) `AI_WtchPnt`, copies it to self and sets
  `"   Argument 1"` (three leading spaces) to self id (G:283-286). Otherwise the object's own
  `AI_WtchPnt` is used unchanged.
- Requires: an `AI_WtchPnt` (AI->Utility->Watch links default) on the object or archetype.
- Example (derived from code, unverified): an object with AI->Utility->Watch links default filled
  in, a patrolling guard.
  `DWatchMeTarget=@Human;DWatchMeOff=[null]`
  or on demand: `DWatchMeOn=TurnOn;DWatchMeTarget=Guard1`
- Manual: agrees (default @Human, BeginScript). Manual writes `[null]`, code comment "Null".
- Open T-rows: none.

## DCopyPropertyTrap  (G:304, parent DBaseTrap)

Purpose: copy one or more properties from a source object to target objects on TurnOn.
Mapper use: change physics controls, transparency, etc. of many objects at once. Game: both.

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `Property` | G:319 | none (error) | property name, `+A+B` |
| `Source` | G:320 | self | single object |
| `Target` | G:323 | "&ScriptParams" | object set |

Inherits DBaseTrap params. TurnOff does nothing.

- Links read: `ScriptParams` (default target, link data not read). Properties: the named ones via
  `Property.CopyFrom`.
- Example (derived from code, unverified): marker with script, `ScriptParams` links to two
  objects, source object named `GhostTemplate` with Renderer->Transparency set.
  `DCopyPropertyTrapProperty=RenderAlpha;DCopyPropertyTrapSource=GhostTemplate`
- Manual: agrees; the header comment says "Property form the object", code matches.
- Open T-rows: T-231 (to evaluate, indexed property fields). Recipe 9.4.

## DCompileTrap  (G:334, parent DBaseTrap)

Purpose: compile and run a Squirrel expression from the DN. Mapper use: one-off debug commands.

Params: `Code` (G:339, raw DN value, no default).
Inherits DBaseTrap params. TurnOff does nothing. Game: both.

- No messages, links or properties of its own. The code is passed to the `_` operator (C:1568).
- No guard: without `Code` it compiles "_" + null and errors. A `;` ends the DN value unless the
  value is quoted.
- Example (derived from code, unverified): marker plus a button with `ControlDevice` link.
  `DCompileTrapCode="DarkUI.TextMessage(\"hi\")"`
  TODO(check DN quote escaping; a call without string literals is safer, e.g.
  `DCompileTrapCode=DarkGame.KillPlayer()`).
- Manual DISAGREES: says it compiles the Editor Comment, "NOT Design Note", and does not work in
  the game exe. Code reads `DCompileTrapCode` from the DN and has no editor gate.
- Open T-rows: none.

## DAddScript  (G:344, parent DBaseTrap)

Purpose: add a script (slot "Script 3", i.e. the 4th) and/or a DesignNote to objects; TurnOff
clears the slot. Mapper use: give behaviour to objects at runtime. Game: both.

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `Script` | G:371, 390 | none | script class name; unset = only write DN |
| `DN` | G:372 | false | new DesignNote string (quote it) |
| `Target` | G:374, 388 | "&ControlDevice" | object set |

Inherits DBaseTrap params. Helpers `AddScriptToObj`, `DAddScriptFunc`, `DRemoveSciptFunc` (sic).

- Links read: `ControlDevice`. Properties written: `Scripts` / "Script 3", `DesignNote`.
- Slot is taken if empty or equal to the archetype's "Script 3", else a printed message.
- TurnOff clears "Script 3" on every target even if it holds another script (warns in monolog);
  it does not remove the added DN.
- Added DScripts get no Count/Capacitor data outside the editor beyond what the constructor adds
  for missing slots (C:1867). Manual says Count/Capacitor "will not work". TODO(verify which).
- Example (derived from code, unverified): marker with `ControlDevice` link to a lamp, button to
  marker.
  `DAddScriptScript=DRelayTrap;DAddScriptDN="DRelayTrapTarget=player"`
- Manual: agrees on behaviour; says DN change works only for non-squirrel scripts, the header also
  allows never-called squirrel scripts.
- Open T-rows: T-228 (to evaluate, slot collision with other mods and with DImUndercover).

## DStackToQVar  (G:407, parent DBaseTrap)

Purpose: write an item's stack count into a quest variable. Mapper use: objectives or conditions
like "has 5 potions". Game: both. Subclass `DModelByCount` (`DScript SFX.nut`, outside scope).

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `Var` | G:435 | property `TrapQVar` of self | QVar name |

Inherits DBaseTrap params. `DefOn="+Contained+Create+Combine"` (G:411).

- Messages: `Contained`, `Create`, `Combine` (also TurnOff does nothing). `Contained` is also sent
  on removal from a container.
- Links read: `Contains` from the player (on `Create`, G:415).
- Properties: `StackCount`, `TrapQVar`. QVar written with `kQuestDataMission` (G:429).
- Example (derived from code, unverified): a stackable loot/potion item with the script, two
  copies in the room.
  `DStackToQVarVar=MyStack`
- Manual: agrees.
- Open T-rows: T-229 (to evaluate, QVar enumeration). Recipe 9.4.

---

# Undercover suite

Thief 2 is the main target; see game column per class. Required metaproperties are NOT shipped or
defined anywhere in the repo (nothing in `demos/` either): `M-DUndercover1`, `2`, `4`, `8`, `16`,
`32`, `M-DUndercoverPlayer`. The demo gamesys must author them; the only spec is G:617-692.
Signals: `eAlarmSignals` = alarm, alert, endignore, gong_ring, noisemaker (DSConfigDefault.nut:98).

## DImUndercover  (G:543, parent DBaseTrap)

Purpose: targeted AIs partly ignore the player until something breaks the disguise.
Mapper use: disguise / uniform item. Game: both; the player SuspObj part (mode 8) is T2 only
(G:603).

Params:

| Suffix | Line | Default | Forms |
|---|---|---|---|
| `Target` | G:587, 710 | "@Human" | object set |
| `Mode` | G:588 | 9 | bit sum: 1 hearing, 2 vision, 4 no investigate, 8 team 0 + suspicious + watchdog, 16/32 add M-DUndercover16/32 |
| `Sight` | G:589 | 6.5 | range for cones 2/3; below 2 = blind |
| `SelfLit` | G:590 | 5 | 0 disables |
| `End` | G:591 | "" | only 1, 2 or 3 give an existing script (DNotSuspAI1 / "" / 3) |
| `Deaf` | G:627 | 2 | writes value-1 into AI_Hearing |
| `PlayerFactor` | G:607 | `::PlayerID` (player obj id) | value written to SuspObj "Suspicious Type" |
| `UseDif` | G:608 | false | adds QVar `difficulty` to PlayerFactor |
| `UseMetas` | G:617, 712 | false | 1 = metaproperties instead of AI properties |
| `AutoOff` | G:653 | false | add watchdog even without mode 8 |
| `ForgetMe` | G:559 (editor, constructor), 674 | false | 0/1 |

Inherits DBaseTrap params. `DefOn="FrobInvEnd"` (toggles), Off = TurnOff.

- Messages in: `FrobInvEnd`; `Contained` with `kContainRemove` turns off (G:697; so "Contained"
  cannot be used in On/Off). Out: `EndIgnore` to every target (G:732).
- Debug command `clear_weapon` on activation.
- Links: creates `AIWatchObj` target -> item (mode 8 + ForgetMe). On off, destroys
  `AIAwareness` target -> player unless flags & 137 == 137 (G:726-731).
- Properties written. Player: `SelfLit`, `SuspObj` ("Is Suspicious", "Suspicious Type"); both
  removed on off. Targets: `AI_Hearing`, `AI_Vision`, `AI_VisDesc`, `AI_InvKnd`, `AI_Team` = 0,
  `Scripts`/"Script 3"; reads `AI_Alertness`/"Level". Item (ForgetMe, editor): `AI_WtchPnt` with
  Watch kind "Player intrusion", radius 8, response arg "AISuspiciousLink" player.
- SetData: `<script>Active`.
- Behaviour to know before a demo:
  - Without `UseMetas`, EVERYTHING in modes 1/2/4/8 (incl. team change and watchdog) applies only
    to AIs with alertness < 2 (G:619). Modes 16/32 are not gated.
  - With `UseMetas=1` no watchdog script is added (G:679-686). Only M-DUndercover8 could carry it.
    The team then is restored only if that metaproperty handles it.
  - `UseMetas` is read from two DNs: the item's (G:617, 712) and the AI's own
    `DNotSuspAI[1|3]UseMetas` (G:490), which defaults to false and removes AI_* properties.
  - Slot 4 busy: falls back to `M-DUndercover8` and prints (G:665-666).
  - `DImUndercover` removes local AI_Hearing/Vision/VisDesc/InvKnd overrides on off, including
    ones the mapper placed on those AIs.
- Example (derived from code, unverified): frobable inventory item (junk) with `DImUndercover`,
  2-3 human AIs, free script slot 4 on each, `DT2UndercoverWeapons.nut` optional.
  `DImUndercoverMode=9;DImUndercoverTarget=@Human`
- Manual vs code: manual lists PlayerFactor default empty (code: player id); "Modes 1, 2 and 4 are
  applied only to AIs whose alertness is below 2" (code gates mode 8 too); "Deaf = hearing level"
  (code writes value-1); UseMetas "1/2/4/8" does not say the watchdog is lost.
- Open T-rows: T-228 (slot). T-31, T-41, T-42, T-99 fixed, pending DromEd. Recipe 9.5.

## DNotSuspAI / DNotSuspAI3 / DNotSuspAI1  (G:448, 508, 512; parent DBaseTrap, then DNotSuspAI)

Purpose: watchdog on the AI; ends the disguise for this AI. `maxAlert` = 2 / 3 / 1.
Mapper use: normally added by DImUndercover; can be placed by hand. Game: both.

Params: `UseMetas` (G:490, default false; keep AI_* properties when true).
Inherits DBaseTrap params.

- Messages in: `SignalAI` with a signal in eAlarmSignals (G:463) -> DoOff; `Damage` (G:471);
  `Alertness` with `level >= maxAlert` (G:476); `EndIgnore` (G:482) restores `AI_Team` ONLY;
  `TurnOff` -> full DoOff. `TurnOn` does nothing.
  Note: the script message `EndIgnore` (team only) differs from the AI signal "endignore"
  (full DoOff).
- Properties: reads `AI_Team` at construction (SetData `OldTeam`, G:456), restores it; DoOff
  removes `AI_Hearing`, `AI_Vision`, `AI_InvKnd`, `AI_VisDesc` and metaproperties
  M-DUndercover1..32.
- TODO(candidate defect, no T-row): `OnDamage` resolves `[culprit]` via `SourceObj` (C:1221-1227),
  which is only set by `DBaseFunction` (C:2149) and this specific handler bypasses it. Player
  damage probably does not end the disguise.
- TODO(check timing): if the runtime-added script is constructed after DImUndercover sets
  `AI_Team`=0 (G:672), `OldTeam` saves 0 and the team is never restored.
- Example (derived from code, unverified): none needed; to hand-place, add `DNotSuspAI` to an AI;
  it restores the team on alarm signals.
- Manual: agrees on levels; "damage dealt by the player" see TODO above.
- Open T-rows: none specific (T-16, T-99 fixed, pending DromEd).

## DGoMissing  (G:517, parent SqRootScript)

Purpose: on theft, leave a suspicious marker: "blood" for 2 s, then "missingloot".
Mapper use: loot whose theft alerts AIs. Game: T2 intended (SuspObj, MissingLoot); no
GetDarkGame check.

- DN params: none.
- Messages: `FrobWorldEnd` (G:521), `Timer` "NotAware" (2 s).
- Requires: archetype `MissingLoot`. Writes `SuspObj` on the new marker. SetData `OutOfPlace`.
- OPEN DEFECT T-217 (P2): `Object.EndContact` does not exist (G:529); expected to throw in-engine
  before the timer is set. dstest hides it because the mock defines the method. A demo of this
  script is expected to fail until fixed.
- Example (derived from code, unverified): a frobable loot item with script `DGoMissing`, a guard
  with sight of it. No DN.
- Manual: describes intended behaviour; does not mention T-217.

---

# `DT2UndercoverWeapons.nut` (Thief 2 only)

Whole file is inside `if (GetDarkGame() == 2)` (W:12). Raw engine API, no DN params. Header: these
replace the standard weapon scripts; include the file only with DImUndercover.
TODO(verify that a squirrel class named BlackJack/Sword/Arrow takes precedence over the stock
script of the same name; also that no other installed mod defines these generic names).
Manual: agrees ("drawing a weapon breaks the disguise"). Open T-rows: none (T-01 done).
Demo: no placement needed; the stock blackjack, sword and arrows already carry these script names
(TODO verify in gamesys).

## BlackJack  (W:17, parent SqRootScript)

Purpose: blackjack use plus "suspicious" while selected.
- Messages: `FrobInvBegin/End`, `FrobToolBegin/End`, `InvSelect`, `InvDeSelect`.
- On select: `SuspObj` = true / "blood" on the weapon (stays after deselect), `Weapon.Equip`.
- Example (derived from code, unverified): give the player a blackjack.

## Sword  (W:58, parent SqRootScript)

Same as BlackJack plus `DrkInv.AddSpeedControl("SwordEquip", 0.75, 0.8)`, removed on deselect.
- Example (derived from code, unverified): give the player the sword.

## Arrow  (W:104, parent SqRootScript)

Purpose: bow draw makes the player a suspicious object.
- Messages: `BeginScript`, `FrobInvBegin` (incl. Abort), `FrobInvEnd` (Reply), `InvSelect`,
  `InvDeSelect`, `Destroy`.
- Links: `Link.DestroyMany("~AISuspiciousLink", "Player", "@Creature")` on draw (W:132).
- Properties: player `SuspObj` "Suspicious Type" = "blood" while drawn, restored from SetData
  `Selected`. It writes this even when the player had no SuspObj, and AbortAttack (W:125-128) does
  not restore the type. TODO(check in game).
- Example (derived from code, unverified): give the player broadhead arrows.
