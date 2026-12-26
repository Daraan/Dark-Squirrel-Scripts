# Inventory: `DScript SFX.nut` (20 classes)

For planning in-game demo setups. Read from source; nothing run in DromEd or dstest.
Every Design Note (DN) example is "(derived from code, unverified)".
`SFX:n` = line n of `DScript SFX.nut`. "docgen:n" = `tools/odt_docgen.py`. "ODT" = text of
`DOC/squirrel_script/DScript0.81.odt` (older sections are inherited 0.71 text).
`TODO(defect?)` = suspected by reading, no T-row, not reproduced.

## Overview

| Class | SFX line | Parent | Game | DHandler / overlay | Open T-rows |
|---|---|---|---|---|---|
| DRay | 2 | DBaseTrap | both | no / no | T-51, T-73 |
| DArmAttachment | 153 | DBaseTrap | no GetDarkGame check; uses `PlyrArm`; TODO SS2 | no / no | T-74 |
| DObjectFaceTarget | 246 | DBaseTrap | both | no / no | - |
| DObjectPanTo | 299 | DTrigger | both | PerFrame (integer Interval) / no | T-165 |
| DHudObject | 454 | DBaseTrap | both | PerMidFrame / YES | T-162, T-164 |
| DHudCompass | 690 | DHudObject | both | as DHudObject | T-162, T-164 |
| DInventoryMaster | 739 | DBaseTrap | not SS2 | extern registry, overlay if `kDInvMasterExtraInfo` | - |
| DSubInventory | 958 | DInventoryMaster | not SS2 | same | T-75 (discontinued) |
| DInventoryDummy | 994 | SqRootScript | not SS2 | extern registry | - |
| DUseInventoryMaster | 1008 | DBasics | not SS2 | extern registry | - |
| LootSounds | 1090 | DBasics | not SS2 + `kDisplayTotalLoot` | no / no | - |
| DRenameItem | 1136 | DTrigger | both | no / no | - |
| DTweqDevice | 1261 | DBaseTrap | both | no / no | T-132 |
| DDrunkPlayerTrap | 1341 | DBaseTrap | both (branch at 1364) | no / no | - |
| DTPBase | 1460 | DBaseTrap | both | no / no | - |
| DTeleportPlayerTrap | 1502 | DTPBase | both | no / no | - |
| DTrapTeleporter | 1524 | DTPBase | both | no / no | T-100 |
| DPortal | 1550 | DTPBase | both | no / no | - |
| DModelByCount | 1608 | DStackToQVar (`DScript General.nut:407`) | both | no / no | T-229 (parent, to evaluate) |
| DDirector | 1639 | DObjectPanTo | both (written for T2; TODO SS2) | PerFrame / no | T-233 |

General open row that touches list parameters here: T-149 (perf, deferred). T-132 is about an
early `return` under `Copies` (DTweqDevice constructor, SFX:1272-1281).

PerFrame note: `PerFrame_Register` posts `DoUpdates` to the handler (Core 2880-2912), so integer
intervals use no overlay; only the PerMidFrame path (DHud*) creates one (Core 2939-2956).
DInventory* use an overlay for labels only.

GetDarkGame checks in this file: DHudObject default item (SFX:670), DInventory* block skipped on
SS2 (735), LootSounds (1088), DDrunkPlayerTrap speed service (1364).

## Conventions

- DN keys are `<ScriptName><Param>`; `_script` is the class name, plus 2..9 under `Copies`.
- "obj" = any DCheckString form (name, id, `[me]`, `&Link`, `@Arch`, `*Arch`, `+a+b`, `^Arch`...).
  "list" = read with `kReturnArray`.
- Vectors: `<x,y,z` (closing `>` optional). Rotations are `<bank, pitch, heading>` in degrees.
- Inherited, not repeated: DBaseTrap `On/Off/Count/Capacitor/Delay/Repeat/FailChance/Condition/
  ExclusiveMessage/Debug/Copies`; DRelayTrap `[On|Off]Target/TDest/TOn/TOff`; DTrigger the
  `T`-prefixed set. Default On/Off is `TurnOn`/`TurnOff` unless stated.
- PerFrame and HUD need the `DScriptHandler` marker (auto-created in the editor).

---

## DRay (SFX:2) - stretch particle effects between objects

Mapper use: lasers, lightning, beams, chains of sparks between any two (sets of) objects.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DRayFrom` | 24, 133 | self | obj list |
| `DRayTo` | 25 | self | obj list; pairs with from == to are skipped |
| `DRaySFX` | 28 | `ParticleBeam` | list of SFX archetypes/concrete objects (cloned) |
| `DRayScaling` | 26 | 0 | 0 = grow spawn box + particle count; non-0 = set particle lifetime `d / vel` |
| `DRayAttach` | 27 | false | read, not implemented (T-73) |

- Messages: TurnOn creates or updates; TurnOff destroys every DRay effect of the From objects.
- Links: creates `ScriptParams` From -> To, data `DRay+<sfx>+<objid>` (66).
- Properties read: `PGLaunchInfo` (`Velocity Max`, `Max time`, `Box Min`, `Box Max`),
  `ParticleGroup` (`number of particles`). Writes `PGLaunchInfo` (`Min time`, `Max time`,
  `Box Min`, `Box Max`), `ParticleGroup` count; teleports the effect.
- Assets: an SFX archetype using Particle Launch Info; only X values of velocity/box are used.
  Header: `ParticleBeam` (-3445) is a template, but inactive on the archetype with a T1-only bitmap
  (so set it up in your gamesys first). Gravity X should be 0.
- Snapshot only: moving endpoints need another TurnOn (e.g. `DRayRepeat`).

```
(derived from code, unverified)  on marker A:
DRayFrom=[me];DRayTo=123;DRaySFX=MyBeam;DRayScaling=1;DRayOn=TurnOn;DRayOff=TurnOff
```
Setup: A, target object id 123 (use the real id), archetype/object MyBeam, a button `ControlDevice` -> A.

TODO(defect?): a target given by NAME stays a string (Core 1210-1211), so `LinkDest(link) == to`
(50) never matches and every further TurnOn/Repeat adds another effect (the self-skip at 39 also
fails). Use ids, `[me]` or an operator.
TODO(defect?): with several `To` objects in Scaling 0, `vfrom` is shifted inside the To loop (98),
so later beams start off-position.
`Scaling=1`: T-50 is fixed by reading but the `Max time` field name still needs DromEd.

Limits: particle count never changes (T-51). Coincident positions give d = 0 (`asin(z/d)`):
TODO(defect?). Manual (ODT) agrees with code. Earlier fixes are in CHANGES 10.1.

## DArmAttachment (SFX:153) - stick a model/object on the player's arm

Mapper use: custom melee weapons on an empty hand, a shield, a lamp on the arm.
`DefOn = "InvSelect"`; acts 0.5 s later (timer `Equip`, 179).

| Param | Line | Default | Forms |
|---|---|---|---|
| `DArmAttachmentUseObject` | 190 | 0 | 0 dummy with model; 1 copy of object/archetype; 2, 3 experimental (T-74) |
| `DArmAttachmentModel` | 191 | self (-> own `ModelName`) | model name (mode 0) or object/archetype (mode 1+) |
| `DArmAttachmentRot` | 212 | `<0,0,0>` | vector or string `h,p,b`-style 3 numbers ("90,0,0") |
| `DArmAttachmentPos` | 220 | `<0.1,-0.6,-0.43>` | same |

- Links: `DetailAttachement` dummy -> object `PlyrArm` (Type 2, joint 10, `rel pos`, `rel rot`).
- Properties: adds/sets `ModelName`, sets `RenderType` 0 (mode 1), `HasRefs` false.
- Assets: model `.bin`; hand models `emptyhan`/`BJACHAND` are mentioned (header, ODT) but not in
  this repo. Inventory -> Limb Object must be set on the weapon.
- State: `SetData("DArmDummy")`; old dummy destroyed on the next equip only. There is no `DoOff`,
  so TurnOff/deselect leaves it to the engine. TODO check what happens to the dummy on unequip.

```
(derived from code, unverified)  on a weapon-type inventory item (CHANGES 10.1):
DArmAttachmentUseObject=0;DArmAttachmentModel=MyModel;DArmAttachmentPos=<0.1,-0.6,-0.43>
```
`Copies` share the single `DArmDummy` key, so only one copy's dummy is tracked: TODO(defect?).

## DObjectFaceTarget (SFX:246) - snap objects to look at a target

Mapper use: turrets, statues, signs, cameras that instantly face something. Was `DFocusObject`.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DObjectFaceTargetTarget` | 285 | self | one obj |
| `DObjectFaceTargetViewer` | 287 | self | obj list |
| `DObjectFaceTargetOffset` | 286 | 0 | number or vector `<b,p,h>`, or `+<..>+<..>` per viewer; one value applies to all; missing = 0 |
| `DObjectFaceTargetExactRotation` | 289 | 0 | 1 = matrix composition in the object's frame (vector offsets only) |

No DoOff. Writes `PhysState/Facing`, or `Position/Heading,Pitch,Bank` for OBB, rotation-controlled
objects and the player (`DScript.SetFacingForced`, Core 338). With both Viewer and Target left at
self nothing useful happens.

```
(derived from code, unverified)  (HUD_ROTATION recipe; on any marker or the viewer)
DObjectFaceTargetViewer=Statue;DObjectFaceTargetTarget=player;DObjectFaceTargetOffset=<0,0,-90
```
Setup: object `Statue`, button/`script_test` sending TurnOn. Manual matches code.

## DObjectPanTo (SFX:299) - turn objects toward a target over time

Mapper use: swivelling turret/searchlight, head-turning statue, tracking camera. Was
`DFocusOverTime`. DTrigger.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DObjectPanToTarget` | 405 | self | one obj |
| `DObjectPanToViewer` | 408 | self | obj list |
| `DObjectPanToOffset` | 406 | 0 | as FaceTarget |
| `DObjectPanToSpeed` | 407 | 3 | number, degrees per step (difference vector length) |
| `DObjectPanToInterval` | 398, 423 | 2 | integer = frames (PerFrame); float = seconds (timer); 0 = one step per On |
| `DObjectPanToExactRotation` | 409 | 0 | as FaceTarget |
| `DObjectPanToAutoOff` | 340 | true | 1 drops a viewer once aligned; 0 tracks until TurnOff |
| `DObjectPanToTSingleOff` | 335 | - | presence of key: message per aligned viewer (`[source]` = viewer); spams with AutoOff=0 |
| `DObjectPanToTOff` | 364 | - | presence of key: message when the queue empties |

TOff relays as Off: targets `DObjectPanToOffTarget`, message = the `TOff` value.
TODO(defect?): `TriggerMessages("SingleOff")` counts as On (Core 2673-2678), so it sends
`DObjectPanToTOn` (else TurnOn) to `DObjectPanToOnTarget`; the `TSingleOff` value is only a
switch. ODT documents `SingleOffTarget` and a `TSingleOff` message.

- Params are cached at TurnOn (and re-read after reload). TurnOff stops.
- Messages: timer `DFaceUpdate`.

```
(derived from code, unverified)
DObjectPanToViewer=[me];DObjectPanToTarget=player;DObjectPanToSpeed=3;DObjectPanToInterval=0.02;DObjectPanToAutoOff=0
```
Discrepancies (ODT): Interval default is stated 3, code 2. Speed "can be a number or a vector":
code compares `difference.Length() < speed` (332), so a vector looks unsupported: TODO(defect?).
Basic-mode offsets beyond +/-180 pan the long way (T-165).

## DHudObject (SFX:454) - 3D item fixed in the player's view

Mapper use: held map/scroll/watch, show-off of the selected item. `DefOn = "FrobInvEnd"`,
`DefOff = null`; a second On toggles it off.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DHudObject` (no suffix) | 670 | selected inventory item (`DarkUI.InvItem` / `ShockGame.GetSelectedObj`) | obj |
| `DHudObjectUseDummy` | 671 | 1 | 1 = Marker with the item's model; 0 = full copy; -1 = the object itself (destroyed on off) |
| `DHudObjectMaxSize` | 672 | 0.2 | largest dimension in engine units (sets `Scale`) |
| `DHudObjectPosition` | 592 | `<0.6,0,-70>` | x = distance in front (units), y/z = percent of screen (-100..100) |
| `DHudObjectRotation` | 651 | `<0,0,0>` | vector; a number is a pitch |
| `DHudObjectSpin` | 661 | none | vector, degrees per FRAME; number = all axes |
| `DHudObjectExactRotation` | 656 | 0 | 1 = matrix composition, about 2-3x cost |

- Messages: posts `CalcLocOffset` to itself (needs the overlay measurement, about 2 frames).
- Links: `DetailAttachement` item -> player (Type 3 submodel, `vhot/sub #` 0); `rel pos`/`rel rot`
  rewritten every frame.
- Properties: `ModelName`, `RenderType`, `Scale`; physics deregistered.
- Handler: `PerMidFrame_Register` -> overlay `cDHandlerFrameUpdater` (`DScript Overlays.nut:110`).
  Needs the in-game overlay API.
- Item needs FrobInfo -> Inv Action: Script (ODT).

```
(derived from code, unverified)  on an inventory item with a readable model (HUD_ROTATION recipe):
DHudObjectOn=FrobInvEnd;DHudObjectMaxSize=0.25;DHudObjectRotation=<0,0,0
```
`DHudObjectOff` is not needed for toggling (648).
Discrepancies: ODT header says `{On} = FrobWorldEnd` (its text says FrobInvEnd; code FrobInvEnd);
ODT says Spin is degrees per second, code adds Spin once per frame (540-545); ODT says "Rotation
is clockwise" - unverified. HUD_ROTATION.md agrees with code on defaults; its T-164 row cites
`Core.nut:2542`, OPEN_TASKS cites `:2812`.
TODO(defect?): `Active`/`Compass`/`CompassLink` data keys are not per copy (639-649, 675), so with
`Copies` the second copy's DoOn toggles instead of adding a second object.
TODO: `pos.y/z` are modified in place (597-598); if userparams hands out a real vector (not a
string) the scaling would compound on each toggle.
TODO: spin counter wraps at 360, so non-integer Spin jumps once per wrap.

## DHudCompass (SFX:690) - HUD object with a fixed world heading

Mapper use: a working compass. Same params as DHudObject under the `DHudCompass` prefix, except:

| Param | Line | Default | Forms |
|---|---|---|---|
| `DHudCompassRotation` | 726 | `<0,0,90>` | vector; a number is a heading |

`Spin` turns the other way (709, 721). Lean behaviour unverified (T-162).

```
(derived from code, unverified)  on the compass inventory item (HUD_ROTATION recipe D):
DHudCompassOn=FrobInvEnd;DHudCompassMaxSize=0.25
```
Manual matches defaults; "Not {CompassObject}": the object key is `DHudCompass=`.

## DInventoryMaster (SFX:739) - 3D visual inventory (not SS2)

Mapper use: an item (bag, book) that, when selected, spreads carried items as floating objects.
`DefOn = "+InvSelect+FrobInvEnd+InvFocus"`, `DefOff = "InvDeSelect"`. FrobInvEnd toggles.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DInventoryMasterItemPosition` | 760 | `<0,0,0>` | vector offset per item |
| `DInventoryMasterItemRotation` | 761 | `<0,0,0>` | vector |
| `DInventoryMasterAnchorPosition` | 762 | `<0.3,0,0>` | vector, relative to the camera |
| `DInventoryMasterAnchorRotation` | 763 | `<0,0,0>` | vector |
| `DInventoryMasterAnchorModel` | 781 | false | model name; integer = own model; unset = invisible anchor |
| `DInventoryMasterAnchorScale` | 787 | `<1,1,1>` | vector |

The offsets are read at BeginScript, not at DoOn. Keys use `_script`, so a DSubInventory reads
`DSubInventory...` keys (see below).

- Sets own object name to `DInventoryMaster` (755); registers as extern `DInventoryMaster`.
- Links read: `Contains` from the player and from itself. Creates `ScriptParams` dummy -> item,
  `ScriptParams` anchor -> master (only with AnchorModel), `DetailAttachement` dummy -> anchor.
- Properties: reads `InvType`, `KeySrc`, `PickSrc`, `Book`, `StackCount`, `ModelName`; anchor gets
  `ExtraLight`, `FrobInfo/World Action`, `PickBias`, `Scripts/Script 0 = DInventoryDummy`.
- Layout: melee (InvType 2 inheriting `Weapon`), arrows, keys, lockpicks, books, other items each
  have their own zone (840-893). Closes when the player is more than 3 units from the anchor.
- Overlay: `cDWorldInvOverlay` (stack counts/names) when `kDInvMasterExtraInfo` (config, default 3;
  0 off, 1 stacks, 2 key names, 3 all but lockpicks, 4 all).

```
(derived from code, unverified)  on a carried inventory item:
DInventoryMasterAnchorModel=1;DInventoryMasterAnchorScale=<0.25,0.25,0.25
```
Setup: the master in the player's inventory plus a few keys, arrows and junk items.

## DSubInventory (SFX:958) - a pouch showing only its own contents

Same as the master but lists only its own `Contains` links.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DSubInventoryName` | 965 | false | string; registers extern `SubInv<Name>` |

Also `DSubInventoryItemPosition/ItemRotation/AnchorPosition/AnchorRotation/AnchorModel/AnchorScale`
(by `_script`). Manual (docgen:474-480) matches; `RemoveIfEmpty` is dead (T-75).
TODO(defect?): CHANGES "Registration order" example mixes `DSubInventoryName` with
`DInventoryMasterAnchor*` keys, which a DSubInventory would not read.

```
(derived from code, unverified)
DSubInventoryName=Keys;DSubInventoryAnchorPosition=<0.3,0,0;DSubInventoryAnchorModel=1
```
Setup: pouch item with `Contains` links to its items (or items with DUseInventoryMaster).

## DInventoryDummy (SFX:994) - internal

Added at run time to the anchor and its clones. No params. `FrobWorldEnd`: follows its
`ScriptParams` link, closes the master (if registered), sends `Selecting` to the real item, adds it
to the player, `DarkUI.InvSelect`. Do not place by hand (docgen:491).

## DUseInventoryMaster (SFX:1008) - item that lives in a (sub)inventory

Mapper use: on keys/arrows so they go into the key ring instead of the main cycle.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DUseSubInventory` (literal key) | 1014 | none -> master | SubInv name, object name/id, or `auto` (first sub whose archetype the item descends from) |

- Messages: `Contained`, `InvDeSelect`, `InvDeFocus`, `DarkGameModeChange`, custom `Selecting`,
  `CheckStatus`. `Contains` links via `Container.Add`.
- DBasics only: no On/Off/Delay etc.
- Needs a master registered for the fallback: otherwise `DHandler.Extern.DInventoryMaster` errors
  (1039).

```
(derived from code, unverified)  on each key:
DUseSubInventory=Keys
```
Setup: master item, sub-inventory item with `DSubInventoryName=Keys`, this key in the world.

## LootSounds (SFX:1090) - pickup sound plus running loot total (not SS2)

Only defined when `kDisplayTotalLoot` (DSConfigDefault.nut:28, true). DBasics.

| Param (literal key) | Line | Default |
|---|---|---|
| `LootSoundsTreasure` | 1123 | schema `pickup_loot` |
| `LootSoundsItem` | 1127 | schema `pickup_power` |

- Message `Contained` (to player, not remove, time > 0.1).
- Objects inheriting `IsLoot` get `GameName` rewritten to "name / total".
- Properties: `Loot` (`Gold`,`Gems`,`Art`) summed over all `IsLoot` descendants, cached in QVar
  `DTotalLoot`.
- Assets: stock schemas; `strings/objnames.str` for names.
- TODO: class name equals the stock `gen.osm` script `LootSounds`; check which one the engine
  binds, and replace (not add to) the archetype's script.

```
(derived from code, unverified)  on IsLoot items: Script = LootSounds; no DN needed
```

## DRenameItem (SFX:1136) - rename an inventory item, optional countdown

Mapper use: relabel a quest item; a bomb with a visible timer that fires a trap at 0. DTrigger.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DRenameItem` (no suffix) | 1177 | self | obj |
| `DRenameItemNewName` | 1178 | item's `ModelName` | `objnames.str` key without `Name_`, or free text |
| `DRenameItemAppend` | 1179 | "" | suffix (operators, e.g. `$QVar`), or `[Timer]<seconds>` (`[Timer]#90`) |
| `DRenameItemNoRestart` | 1174, 1225 | 0 | 1 = no restart while running; 2 = never restart, name not restored |
| `DRenameItemTOn` | 1200 | none | sent only if the key exists |

Countdown end sends TOff to the trigger targets (1229). TurnOff restores the name and cancels.

- Properties: `GameName` (written as `Name_x` or `:"text"` hack). Assets: `strings/objnames.str`.
- Messages: timer `DRenameItem`, `Create` (clears the hack on split stacks).

```
(derived from code, unverified)  on the item:
DRenameItemNewName=Bomb;DRenameItemAppend=[Timer]#90;DRenameItemOn=FrobInvEnd;DRenameItemTOff=TurnOn
```
plus `ControlDevice` item -> explosion trap. One timed item per copy.
The first label shows seconds unpadded ("1:5") until the first tick (1195 vs 1234). Manual agrees.

## DTweqDevice (SFX:1261) - drive tweqs (mainly joints) from a message

Mapper use: levers, gauges, machines with jointed models, run forward or reversed, without
StdController wiring. `DefOn = "FrobWorldEnd"`.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DTweqDeviceTarget` | 1274, 1306 | self | obj list |
| `DTweqDeviceJoints` | 1275, 1307 | `1,2,3,4,5,6` | comma/bracket list; `-n` = reverse |
| `DTweqDeviceControl` | 1276, 1308 | false | eTweqType number (2 = joints); unset = only set joint flags |
| `DTweqDeviceNoFix` | 1272 | false | 1 = do not preset reversed joints' position in constructor |

- Properties: `CfgTweqJoints` (`    rate-low-highN`, four leading spaces), `JointPos`,
  `StTweqJoints/JointNAnimS`; with Control set: `ActReact` `tweq_control` Continue + ONOFF.
- No DoOff: TurnOff does nothing.
- Assets: jointed model, object with Tweq -> Joints property; world frob action Script.

```
(derived from code, unverified)  on a jointed device:
DTweqDeviceControl=2;DTweqDeviceJoints=1,-2
```
Manual (docgen:509-523) matches. TODO: `Control=0` counts as "unset" for the joint guard (1313)
but not for `!= false` (1334).

## DDrunkPlayerTrap (SFX:1341) - drunk camera/movement effect

Mapper use: tavern drink, poison gas, concussion.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DDrunkPlayerTrapStrength` | 1389 | 1 | number, about 0..2 |
| `DDrunkPlayerTrapInterval` | 1384 | 0.2 | seconds |
| `DDrunkPlayerTrapLength` | 1391 | 0 | seconds; 0 = until TurnOff |
| `DDrunkPlayerTrapFadeIn` | 1392 | 0 | seconds |
| `DDrunkPlayerTrapFadeOut` | 1393 | 0 | seconds; needs Length |
| `DDrunkPlayerTrapMode` | 1394 | 3 | 1 shake camera, 2 push player, 3 both |

- Speed control `DDrunk` 0.8 on `DrkInv` (Thief) or `ShockGame` (SS2); writes player
  `PhysState/Rot Velocity`, sets velocity. Timer `DrunkTimer`.

```
(derived from code, unverified)  on a marker, button -> ControlDevice:
DDrunkPlayerTrapLength=20;DDrunkPlayerTrapFadeIn=3;DDrunkPlayerTrapFadeOut=5
```
TODO(defect?): `OnTimer` (1398-1447) never calls `base.OnTimer()`, so inherited `Delay`,
`Repeat` and other timer-based base features should not work on this script. Keep the demo free
of them.
Header says multiple sources stack: the speed control is one shared name, so one trap's TurnOff
removes the slowdown for all.

## DTPBase (SFX:1460) - teleport base, not used directly

`DTeleportation(who, where)`: keeps facing; for AI with `AI_Patrol`, drops `AICurrentPatrol` and
re-enables patrol after 0.2 s. Offset params (read by subclasses, `GetTeleportVector`, 1482):

| Param | Line | Default | Forms |
|---|---|---|---|
| `<Script>XYZ` | 1485 | false | vector, relative offset |
| `DTpX`, `DTpY`, `DTpZ` (literal keys) | 1490-1492 | 0 | numbers; used if XYZ unset and any non-zero |

## DTeleportPlayerTrap (SFX:1502)

Mapper use: seamless relative jump (same-looking corridor) or "send player here".
Offset set: player position + offset. No offset: player to the trap object. TurnOn only.

```
(derived from code, unverified)  on a marker:
DTeleportPlayerTrapXYZ=<0,0,10
```
Manual (ODT) matches.

## DTrapTeleporter (SFX:1524)

Mapper use: move monsters/objects to the trap on a signal.

| Param | Line | Default | Forms |
|---|---|---|---|
| `DTrapTeleporterTarget` | 1537 | `&ControlDevice` | obj list |
| `DTeleportStatic` (literal, T-100) | 1540 | true | 0 = give velocity and activate physics so it falls |

```
(derived from code, unverified)
DTrapTeleporterTarget=^Zombie types;DTeleportStatic=0
```
Setup: trap marker; button -> ControlDevice -> trap; or objects linked trap -> ControlDevice.
(`^` = closest of that archetype.)

## DPortal (SFX:1550) - teleport whatever enters

Mapper use: invisible seamless portals, looping hallways. `DefOn = "PhysEnter"`; subscribes to
Enter/Exit physics messages, so the object needs a physics model (e.g. OBB, not solid-collidable;
TODO exact setup).

| Param | Line | Default | Forms |
|---|---|---|---|
| `DPortalTarget` | 1584 | the entering object (`message().transObj`) | obj list |
| `DPortalXYZ` / `DTpX,Y,Z` | 1485-1492 | - | offset added to each target |
| (link) `ScriptParams` portal -> destination | 1592 | - | used if no offset: offset = dest - portal |

Teleport 0.1 s later (timer `GoPortal`); a new entry within that time replaces the pending one.

```
(derived from code, unverified)
DPortalXYZ=<20,0,0
```
- Manual (ODT) says Target default `[source]`; code uses `transObj`.
- TODO(defect?): the default argument is evaluated even when `DPortalTarget` is set, so
  `DPortalOn=TurnOn` (no `transObj` on the message) should error. Drive it by physics only.
- TODO(defect?): no offset and no `ScriptParams` link -> `LinkDest` of link 0.

## DModelByCount (SFX:1608) - model changes with stack size

Mapper use: coin pile or arrow bundle that looks bigger when you hold more.
Parent DStackToQVar: `DefOn = "+Contained+Create+Combine"`.

| Param | Line | Default | Forms |
|---|---|---|---|
| (property) Tweq -> Models `CfgTweqModels/Model 0..5` | 1617, 1631 | - | model names |
| `DModelByCountVar` | parent, General:435 | `TrapQVar` property | NOT used: see below |

Properties: `StackCount`, `ModelName`. Links: player `Contains`.

```
(derived from code, unverified)  on a stackable item (broadheads): script DModelByCount,
no DN; fill Tweq -> Models 0..5 (TODO: confirm Model 5 exists, see below)
```
- TODO(defect?): `DoOn` (1623) calls `StackToQVar()` with no argument, so no QVar is written,
  although the manual says "Everything DStackToQVar does" (docgen:367).
- TODO(defect?): manual/comment say Models 0-4 for stacks 1..5+, but the clamp is `stack > 5`
  (1615, 1626), so stacks of 6+ use `Model 5`. Fill Model 5 too.
- Manual says both inventory item and dropped object are updated; dropped gets `Model 0` on
  `Create` (1630).

## DDirector (SFX:1639) - camera ride / cutscene

Mapper use: intro fly-through, "look, the gate opened" cutaway. Put on a moving-terrain object
(elevator) with a TPath. `DefOff = null` (TurnOff is ignored unless `DDirectorOff` is set).

| Param | Line | Default | Forms |
|---|---|---|---|
| `DDirectorFreelook` | 1892, 1922 | false | 1 = DynamicAttach, player may look around, no panning |
| `DDirectorFixedTime` | 1929 | true | pan every 1/30 s; 0 = every frame (PerFrame) |
| `DDirectorPanSpeed` | 1659-1668 | 3 | degrees per step, used when link data has none |
| `DDirectorTarget` | 1662, 1679 | none | obj to look at (unset: next path point); ALSO the fallback relay target of every waypoint message |
| `DDirectorViewer`, `Offset`, `ExactRotation` | from PanTo | self, 0, 0 | as DObjectPanTo |
| `DDirectorAllowCancel` | 1891, 1908 | unset | 2 = camera detach ends the ride; other truthy = resume of game mode ends it |
| `DDirectorCycleMode` | 1957 | false | loop if a TPath links last -> first |
| `DDirectorPlayerEndPos` | 1998 | none | vector or obj |
| `DDirectorPlayerEndRot` | 1999 | none | vector or obj to face |
| `On<Msg>Target`, `On<Msg>TDest`, `On<Msg>TOn/TOff`, `On<Msg>TDelay` | 1674-1786 | ScriptParams fallback | per waypoint message |

`DDirectorInterval` is overwritten (FixedTime, 1930) or unused (1936-1938); `Speed` is replaced by
the link/PanSpeed value at each waypoint.

- Links: `TPathInit` self -> first TerrPt; `TPath` chain (data `Speed`, `Pause (ms)`; Speed 0 =
  jump, negative = stop until TurnOn); `TPathNext`; `ScriptParams` waypoint -> look-at (data =
  pan speed); `ScriptParams` self -> target (data = waypoint index, `+`/`-` prefix).
- Sends: `ReachedWaypoint<n>`, `LeavingWaypoint<n>`, `ReachedEndpoint`, `Canceled`.
  Engine: `MovingTerrainWaypoint`, `CameraDetach`, `DarkGameModeChange`; `OnTest`.
- Properties: `MovingTerrain/active`, `CameraOverlay/Alpha`. QVar `HIDE_UI_ELEMENTS`=255; adds an
  invalid `Contains` link to hide inventory (T-233: movement not locked).

```
(derived from code, unverified)  on the elevator:
DDirectorFixedTime=0;DDirectorPanSpeed=3;DDirectorPlayerEndPos=StartMarker
```
Setup: elevator + 3 TerrPts, `TPathInit` -> first, `TPath` chain with Speed, optional
`ScriptParams` from a TerrPt to a statue (data 2); button -> ControlDevice -> elevator.

- TODO(defect?, demo-relevant): in default FixedTime mode the pan timer stores its handle in
  `SetData("Active")` (388), but DDirector keeps the waypoint index under the same key (1813).
  `DoOn` starts the timer (1931) then writes -1; each tick then overwrites the index, so
  `Path[index]` at the next waypoint should be wrong. Use `DDirectorFixedTime=0` or `Freelook=1`
  until verified. (`test_director_*.nut` cover message relaying, not a ride.)
- TODO(defect?): reload tests key presence `!(FixedTime in DN)` (1862) while `DoOn` tests the value
  with default true: `FixedTime=0` is not re-registered per frame after load, and the default is.
- Manual (docgen:532-541): PanSpeed 3 ok; "Interval 3" default is wrong/ineffective; FixedTime is
  described as "fixed duration instead of fixed speed", code only changes the pan tick source.

---

## Suggested demo order (lowest risk first)

1. DObjectFaceTarget, DTeleportPlayerTrap, DTrapTeleporter (marker + button).
2. DObjectPanTo, DRay (needs a prepared particle archetype), DDrunkPlayerTrap, DRenameItem.
3. DHudCompass / DHudObject (overlay; run the HUD_ROTATION recipe).
4. Inventory family and LootSounds (need player items).
5. DPortal, DDirector, DArmAttachment, DTweqDevice (special geometry, models, TPath).
