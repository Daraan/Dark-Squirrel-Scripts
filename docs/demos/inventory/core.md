# Inventory: `DScript Core.nut`

For planning in-game demo setups. Everything here comes from reading the code; nothing was run.
`file:line` without a file name means `DScript Core.nut`. `X` stands for the effective script name
(`_script`): the class name, `Class2`... for copies, or with a `T` suffix in DTrigger's trigger mode.
Manual sources: "docgen" = `tools/odt_docgen.py`; "0.71 text" = body inherited from the old manual,
read from `DOC/squirrel_script/DScript0.81.odt`.

9 classes (the `DScript` and `DScript.Quest` tables are not counted):

| Class | Parent | Line | User-facing |
|---|---|---|---|
| DBasics | SqRootScript | 1157 | no |
| DBaseTrap | DBasics | 1836 | no (base) |
| DRelayTrap | DBaseTrap | 2433 | yes |
| DTrigger | DRelayTrap | 2521 | base only |
| DScriptHandler | DRelayTrap | 2739 | yes (auto-created) |
| DHub | DRelayTrap | 3056 | yes |
| DTrapSetQVar | DBaseTrap | 3322 | yes |
| DTrigQVar | DRelayTrap | 3459 | yes |
| DTrapDeleteQVar | DBaseTrap | 3566 | yes |

Constants: `kResetCountMsg="ResetCount"`, `kSharedBinTable="SharedBinTable"`,
`kReplaceQVarOperatorWith="DebugDifficulty"` (`DSConfigDefault.nut:94,68,65`);
`kInfiteRepeat=-1`, `kScriptTurnOn=1`, `kScriptTurnOff=0` (113-115). DSConfigFix / DSConfigMyFM
override none of these.

---

## 1. DBasics (1157)

Parameter reading, the DCheckString operator language, data timers, DPrint. No handlers, no links.
`DCheckString(str, returnInArray)` 1177; `DGetParamRaw` 1734; `DGetParam` 1742 (Raw + DCheckString);
`DSetTimerData[To]` 1760/1765 (args joined with `+`); `DGetTimerData` 1770.

Design Note parameters read: only `XDebug` (1792/1796).

In the editor, constructing any DScript creates the `DScriptHandler` Marker if missing (2714-2733).

### Debug (DPrint, 1781-1824)
`XDebug` default false (off). Bit flags (enum at 82-89): 1 monolog (editor only), 2 on-screen text,
4 skip Timer messages, 8 `Debug.Log`, 16 `error()`. So `XDebug=1` is monolog only, `3` adds screen
text. 0.71 text says "The default is {Debug}=3"; in code the default is off (the `mode=3` argument
only applies to forced prints). TODO(DromEd: does `XDebug=true` arrive as a bool and break the bit test?)

### DCheckString: value handling (1186-1213)
- Non-strings (null, bool, vector, int, float, array) are returned unchanged.
- A string starting with a letter is literal. A single non-digit character is literal.
- Single-value context: an array result yields its LAST element, an empty one yields 0
  (`_FormatForReturn`, 217-231).

### DCheckString operators (first character)

| Form | Line | Meaning |
|---|---|---|
| `[me]` | 1219 | the script object |
| `[culprit]` | 1220 | `~CulpableFor` of the source; falls back to `[source]` |
| `[source]` | 1227 | corrected sender (`_dFROM`, DSConfigDefault.nut:161-216) |
| `[player]` | 1228 | the player |
| `[message]` | 1229 | name of the current message |
| `[null]` | 1230 | null (no message / no entry) |
| `[item]`, `[weapon]` | 1231-1232 | selected inventory item / weapon (Dark or SS2 API) |
| `[message]field` | 1237 | `message().field`, then re-parsed |
| `[copy]Key` / `[copy]{Suffix}` | 1239 | value of another DN key; `{..}` form prefixes the class name; missing = null + warning |
| `[random]a,b` | 1246 | `RandInt(a,b)` inclusive |
| `[archetype]obj`, `[name]obj`, `[position]obj`, `[rotation]obj` | 1249-1264 | of obj; empty = self |
| `[\|set\|]` | 1266 | nested object set, for use inside `_` expressions |
| `&Flavor` | 1282 | destinations of that link from self (`&~Flavor` = engine reverse flavour) |
| `&%anchor%Flavor` | 1287 | same, from another object |
| `&-Flavor` | 1302 | walk one path (lowest link id), anchor included |
| `&<Flavor` | 1304 | walk the whole branching net, anchor included |
| `]set]links` / `]set]^links` | 1309 | all / first object linked from a set over one or more flavours |
| `*Name` | 1325 | concrete objects with that archetype/metaprop directly |
| `@Name` | 1331 | all concrete descendants |
| `$name` | 1337 | engine QVar, else DScript QVar, else config var, else `MissionConstants`, else SharedBinTable, else 0 |
| `$a$b` | 1340 | second `$` is replaced by DebugDifficulty / difficulty |
| `\xA7name[.Table]` | 1369 | key in a binary quest table (default SharedBinTable); 0 + warning if absent. `\xA7` is the CP1252 paragraph sign |
| `/set`, `//set`, `//%origin%set.Reply` | 1394 | ping-back: `DPingBack` is sent along the chain, the replying objects form the result; `/` separates chain steps. In a Design Note start with `//`: a single leading `/` is the internal continuation form and returns false (1416-1437) |
| `>path>file>key[>offset[>sep \| begin,end]]` | 1442 | value from a file. Offset is text or `#n`; separator default `"`. An empty field is skipped |
| `>obj>objnames` / `>obj>objdescs` | 1459 | name / description string of an object |
| `^set`, `^%anchor%set` | 1554 | closest object of the set; if the text is an existing object/archetype name, closest of those |
| `_expr` | 1568 | compiled Squirrel expression; operands enclosed as `_$q_` (rules 738-748) |
| `+a+b+-c` | 1572 | union; `+-` removes a subset; duplicates are kept |
| `?set` | 1594 | one random member |
| `}set` / `}!set` | 1601 | rendered / not rendered this frame |
| `{<r:set`, `{>r:set` | 1610 | within / beyond radius r of self |
| `{<(x,y,z):set`, `{>(x,y,z):set` | 1632 | inside / outside a box of half-extents; 0 or empty axis is ignored |
| `{<r>(x,y,z)%anchor%:set` | 1621-1659 | radius, box and anchor combined |
| `<x,y,z>` | 1692 | vector; empty component = 0 |
| `#n`, `.f`, digits, `-n` | 1703-1726 | number |
| `->Prop:Field`, `->%anchor%Prop:Field` | 1711 | property value |

There is no `a-b` range form; for a random value use `[random]a,b` (1246).

`.files`: for a `str` file the path field is passed to `Data.GetString` (1488); for any other file
the path field is ignored, the file name is searched with `FindFileInPath("install_path")`
(1492-1504) and cached.

`kEnableDistanceOperator` is not checked by `{` (1610); it only gates the `vector[0]` patch
(`DSConfigDefault.nut:221`). Docgen says the constant turns the filter off.

### Names usable inside `_` expressions (584-736)
`POS ROT ARCH QVAR INT APPEND OBJSET DESCENDED HASPROP CONTAINED CODE COMPARE print round fround`,
`self`, then engine QVar, caller locals (e.g. `VAL`), globals, DScript QVar, else the word as a string.

Open rows: T-27 (`+-` cost, status "parked"), T-72 (`>` path lookup; the row still says "no path
caching" but a cache exists at 1492-1504), T-149 (perf, `+` lists), T-222 (`^name` throws on T1,
to evaluate), T-225, T-230 (to evaluate), T-220 and T-232 (DPrint text, to evaluate). Most were
found by feature, not by class name.

Library-level open rows (the `DScript` table): T-90 (stack walk, partial), T-206 (`$table` read),
T-229 (QVar enumeration, to evaluate). File-level: T-04 (partial), T-71 (`set dhelp` empty).

---

## 2. DBaseTrap (1836)

Framework: message matching, conditions, counters, timing; calls `DoOn(DN)` / `DoOff(DN)` (empty
here, 2408-2413).

### Parameters (all with `X` prefix unless noted)

| Suffix | Read at | Default | Forms / notes |
|---|---|---|---|
| `On` | 2154 | `TurnOn` (class member `DefOn`) | message, `+A+B`, `[null]` |
| `Off` | 2166 | `TurnOff` (`DefOff`) | same |
| `Condition` | 2157/2168 | true | see Condition |
| `OnCondition`, `OffCondition` | 2157/2168 | `Condition` | |
| `ExclusiveMessage` | 2178 | false | condition syntax |
| `Count` | 1887, 2327 | 0 = unlimited | integer |
| `CountOnly` | 2321 | 0 | 1 = count On only, 2 = Off only |
| `Capacitor`, `OnCapacitor`, `OffCapacitor` | 1888-1890, 2251 | 1 | integer > 1 |
| `CapacitorFalloff`, `On..`, `Off..` | 2124, 2258-2269 | off | seconds (float) |
| `Delay` | 2292, 2343 | off | seconds, or `"<n>F..."` frames |
| `ExclusiveDelay` | 2358 | false | (there is no `ExDelay`) |
| `Repeat` | 2376 | 0 | integer, -1 infinite |
| `FailChance` | 2303, 2337 | 0 | 1..100, or -1..-100 |
| `Copies` (class name only) | 1942 | none | integer |
| `Debug` | 1792 | off | see DBasics |
| `OnDPingBack` (NO prefix) | 2049 | false | message(s), `[null]`, `\set` |
| `OnDPingBackTarget` (NO prefix) | 2064 | data3, else source | objects |

`DefOn` / `DefOff` are class members read from `this` (2154, 2166), not Design Note keys.

Messages: listens to `On`/`Off` sets, `ResetCount` (2029), `DPingBack` (2038), `Timer`,
`BeginScript`, `EndScript`. Default ping-back reply `DPingingBack` (2084).
Links: none of its own. SetData keys: `XCounter`, `XCapacitor`, `XOnCapacitor`, `XOffCapacitor`,
`X[On|Off]FalloffTimer`, `XDelayTimer`, `XInfRepeat`. Timers: `XDelayed`, `XFalloff`.

**A specific handler suppresses `OnMessage`.** `OnTimer` (2090-2135) never calls it, so
`XOn=Timer` cannot trigger a plain DBaseTrap script. `BeginScript` and `ResetCount` are forwarded
(1995, 2035); `DPingBack` and `EndScript` are not.

### Stages
1. Message received; source = `_dFROM` (2144-2149).
2. Match against `On` set, then independently against `Off` set (2154, 2166). A message in both
   runs both.
2X. `Condition` false: stop (2163, 2173).
3. Inside `DCheckParameters` (2276), in this order: stop an infinite repeat (2292), positive
   FailChance (2303), Capacitors (2309), Count (2320), negative FailChance (2337), Delay (2343).
5. Run `DoOn`/`DoOff`. 6: delayed activation arrives (2095-2114).
- Then `ExclusiveMessage` (2178), then the copy pass (2187).

### Condition (DCheckCondition 2193-2246)
Non-string: its own truth value. Empty string: false. Leading `_`: compiled expression. Otherwise,
tested in this order: `a||b` (any of b in a), `a&&b` (all of b in a), `a==b` (same length, all
contained), single operand (truthiness). Leading `!` negates.

### Capacitor / CapacitorFalloff (2249-2273, 2116-2133)
Fires on the Nth message and resets. Each non-final message restarts the falloff timer; each expiry
removes one charge. **If the general `Capacitor` is set, the result of `OnCapacitor` /
`OffCapacitor` is ignored** (2309-2312): they still count but cannot fire or block. 0.71 text says
`Capacitor=3; OnCapacitor=2` with Off, Off, On, On relays both Ons; by the code the second On is
blocked.

### Count / CountOnly (2320-2334)
Counter increments after the capacitor passes; above `Count` the action is blocked.
`ResetCount` sets it to 0. Count/Capacitor slots are created at editor construction
(run `script_reload` before game mode).

### FailChance
Positive N: fails N % before capacitor and count. Negative: same odds, after them.

### Delay / Repeat / ExclusiveDelay (2343-2382)
- `Delay=2.5`: seconds. `Delay=3F` or `3Frames`: every 3rd frame, registered with DHandler. The `F`
  must be upper case and not first.
- A frame delay is always an endless per-frame repeat; `Repeat` is ignored. It works for Off too
  (0.71 text says On only). `-1F` also registers PerFrame (modulo -1 = every tick); 0.71 text
  says it uses PerMidFrame.
- `Repeat` is only read when `Delay` is set. `Repeat=N` runs the action N+1 times.
- Infinite repeat (frames, or `Repeat=-1`): the opposite message only stops it, with no action; a
  further one performs the opposite action. The same message again is ignored (0.71 text says with
  ExclusiveDelay it stops the repeat).
- `ExclusiveDelay=1`: a new activation kills the pending timer.
- There is no other "Reset" parameter; only the `ResetCount` message.

### Copies (1935-1967)
`XCopies=N` re-runs the same message for `X2`...`XN`, each with its own full parameter set
(`DRelayTrap2On`). Values above 9 work. `Copies=1` passes harmlessly by reading (0.71 text warns of
a "horrible error"). A passing `ExclusiveMessage` returns early and stops the remaining copies
(2181).

Example (derived from code, unverified), on any trap built on it:
`DRelayTrapOn="TurnOn"; DRelayTrapCount=3; DRelayTrapDelay=2; DRelayTrapDebug=3`

Open rows: T-38 (ExclusiveDelay + infinite repeat, DromEd question), T-92 (Copies > 9, partial),
T-132 (early return ends the copy pass), T-199 (per-frame bookkeeping), T-221 (RandInt on 1.29),
T-226, T-234, T-237 (to evaluate).

---

## 3. DRelayTrap (2433)

Relays messages or stims to targets. All DBaseTrap parameters apply.

| Suffix | Read at | Default | Notes |
|---|---|---|---|
| `TOn`, `TOff` | 2501 | `TurnOn` / `TurnOff` | `+` list; `[intensity]StimName`; `[null]` sends nothing |
| `OnTarget`, `OffTarget` | 2496 | next in chain | |
| `OnTDest`, `OffTDest` | 2497 | next | |
| `Target` | 2498 | next | |
| `TDest` | 2499 | `&ControlDevice` | |
| `PostMessage` | 2502 | true | 0 = SendMessage (immediate) |
| `ToQVar` | 2508, 2514 | off | QVar name; stores the source ObjID as mission QVar |

Target priority: `[On/Off]Target` > `[On/Off]TDest` > `Target` > `TDest` > `&ControlDevice`.
`DSendMessage` (2450): a leading `[` means stimulus; on T1 the stim is sent without a source
(2466-2468). `DMultiMessage` (2472): every non-null message to every target, with data, data2,
data3. `DRelayMessages(OnOff, DN, ...)` (2490) is the entry for subclasses.

Links: `ControlDevice` (default target).

Example (derived from code, unverified):
`DRelayTrapOn="+TurnOn+BashStimStimulus"; DRelayTrapTOn="+TurnOn+[5]FireStim"; DRelayTrapOnTarget="+player+^@ZombieTypes"`

The class comment (2442) still uses `NVRelayTrap...` and `^ZombieTypes`.

Open rows: T-222 (T1 stim branch, to evaluate); plus DBaseTrap's.

---

## 4. DTrigger (2521)

DRelayTrap with a second parameter namespace `XT...` that gates only the outgoing relay, via
`TriggerMessages(action, DN, data, data2, data3)` (2671).

**On a bare `DTrigger` object all T parameters do nothing**: nothing in the class calls
`TriggerMessages`; it behaves like DRelayTrap. In Core only subclasses elsewhere use it
(DHitScanTrap, DObjectPanTo and DDirector, DRenameItem).

| Suffix | Read at | Default |
|---|---|---|
| `TCondition`, `TOnCondition`, `TOffCondition` | 2686 | `T[On/Off]Condition` falls back to `TCondition`, then true |
| `TCount`, `TCountOnly` | ConstructSlots 2545-2547, 2321 | as DBaseTrap |
| `TCapacitor`, `TOnCapacitor`, `TOffCapacitor`, `T..CapacitorFalloff` | same | as DBaseTrap |
| `TDelay`, `TRepeat`, `TExclusiveDelay`, `TFailChance` | DCheckParameters under `XT` | as DBaseTrap |
| `TDebug` | DPrint under `XT` | off |
| `TOn`, `TOff`, `Target`... | plain namespace | as DRelayTrap |

Docgen says `TCondition` falls back to the plain `Condition`; by 2686 it does not.
`ResetCount` also resets T counters (2558). T timers and frame repeats are handled at 2583-2669.

Example on a subclass, T parameters only (DHitScanTrap's own parameters not read; derived from
code, unverified):
`DHitScanTrapTOn="TurnOn"; DHitScanTrapTDelay=2; DHitScanTrapTCount=1`

Open rows: none found specific to the class.

---

## 5. DScriptHandler (2739), `::DHandler`

Singleton Marker named `DScriptHandler`, created automatically in the editor (2714-2733). Runs the
frame-update registry, overlays, player id, QVar storage, mission-start cleanup.

| Suffix (X = `DScriptHandler`) | Read at | Default | Notes |
|---|---|---|---|
| `On` | DefOn 2741 | `BeginScript` | |
| `InitAlways` | 2992 | false | otherwise the object sets `Locked` after its first DoOn |
| DRelayTrap / DBaseTrap set | inherited | | `DScriptHandlerTOn`, `...Target` etc. |

While `Locked`, DoOn does nothing (2988). Mission start: deletes `MissionOnly` bin tables of the
previous mission (2830-2845). SetData: `PerFrame_Active`, `PerMidFrame_Active`,
`MissionInitialized`, `qvar_<name>`. Messages: `BeginScript`, `DoUpdates` (self-posted), `Delete`.
Property: `Locked`.

Registry: `PerFrame_Register(inst, n)` 2880 / `ReRegister` 2874 / `DeRegister` 2861;
`PerMidFrame_*` 2922-2957; `IsRegistered` 2960; `DeRegisterAll` 2969; `NewOverlay` 2997;
`EndOverlay` 3017; `RegisterExternHandler` 2779. 0.71 text names `ReRegisterWithKey` and
`AmIRegistered`, which do not exist in the .nut files.

A mapper uses the registry only indirectly, through a frame `Delay` on any script
(`DRelayTrapDelay=10F`).

Example, on the auto-created object (derived from code, unverified):
`DScriptHandlerTOn="TurnOn"` plus ControlDevice links: fires once at mission start.

Open rows: T-164 (mid-frame head rotation), T-191 (overlay registration order), T-199.

---

## 6. DHub (3056)

One object, many relays: each received message gets its own entry.

Syntax: `DHub<Msg>="Param=Value;..."`; `DHub<Msg>2`, `3`... run in order, a gap ends the chain
(3292-3309). `"=="` = all defaults. `DHub<Param>=v` is the default for all entries;
`DHub<Msg><Param>=v` overrides the string (3088-3105). String values must not contain `;`.

Accepted entry parameters (3080-3083 minus 3085-3086): `TOn` (old `Relay`), `Target`, `TDest`,
`OnTarget`, `OnTDest`, `Delay`, `ExclusiveDelay`, `Repeat`, `Count`, `CountOnly`, `Capacitor`,
`OnCapacitor`, `CapacitorFalloff`, `OnCapacitorFalloff`, `FailChance`, `Condition`,
`ExclusiveMessage`, `Debug`, `PostMessage`, `ToQVar`. Unknown keys: editor error, ignored.
`DelayMax` is reserved and not implemented. `DHubCopies` is an error.

Defaults: `TOn`=`TurnOn` (also `DHubRelay`), target `&ControlDevice`. Every entry runs as an On
action (3296).

By reading 2496 with 3092-3103: a global `DHubOnTarget` / `DHubOnTDest` beats an entry's own
`Target`, because `OnTarget` is looked up first and falls back to the global. TODO(verify).

Control messages (3272-3286): `ResetCount` / `<Msg>[n]ResetCount`; `StopRepeat` (all infinite
repeats) / `<Msg>[n]StopRepeat` (also pending delay). A message named like a parameter cannot have
an entry. `OnTimer` forwards foreign timers to the entries (3230-3247).

Example (derived from code, unverified):
`DHubTurnOn="TOn=TurnOff;Target=player;Delay=5;Repeat=3"; DHubTurnOn2="TOn=[5]FireStim"; DHubTurnOff="=="`

0.71 text (below the docgen note) still says per-frame delays are not save compatible; the docgen
note says they are.

Open rows: T-210 (`DelayMax`).

---

## QVar storage (used by the next three)

`eDQVarType` is declared in Core (98-110), not in DSConfigDefault.nut.

| Value | Name | Storage |
|---|---|---|
| `[auto]` | kTypeAuto | detect |
| 0 | kIntegerMission (kDoesNotExist is also 0) | engine mission QVar |
| 1 / 2 | kIntegerCampaign / Unknown | engine QVar |
| -1 | kScalarMission | `qvar_<name>` on DHandler |
| -2 | kScalarCampaign | SharedBinTable |
| -3 | kNonScalarCampaign | own bin table |
| -4 | kNonScalarMission | own bin table, purged next mission |
| -5 | kCampaignBlob | `Quest.BinSet` |

Names are lower-cased. Auto read order: engine, own bin table, SharedBinTable, DHandler (842-862).
An existing engine integer QVar stays integer: bool -> 1/0, float rounded, others refused
(970-988). Auto for a new array or blob picks -2, table -3, other non-integer -1 (908-921).

---

## 7. DTrapSetQVar (3322)

On/Off evaluates an expression and writes it to a QVar. All DBaseTrap parameters apply.

| Suffix | Read at | Default | Notes |
|---|---|---|---|
| `Name`, `OnName`, `OffName` | 3329 | none | required |
| `Operation`, `OnOperation`, `OffOperation` | 3330 | none | expression; `VAL` = current value; none = nothing written |
| `InitValue`, `OnInitValue`, `OffInitValue` | 3341 | 0 | `VAL` when the QVar does not exist |
| `Type` | 3334 | `[auto]` | table above |
| `TableKey` | 3335 | QVar name | non-scalar types |

**`Name` has no TrapQVar-property fallback** (docgen says it has).
The `TrapQVar` property is applied once on `Sim` start (3359-3387): a single value is written to
`DTrapSetQVarName`; in `a:b;c:d` pairs, `a` is passed as the action prefix, so it reads
`DTrapSetQVaraName`, not QVar `a` (3377, 3329). TODO(verify; docgen describes Name:Value pairs).
`OnTest` = DoOn (3395). SetData `DQVarInitDone`. `Sim` and `test` cannot be used as On messages.

Example (derived from code, unverified):
`DTrapSetQVarName="alarms"; DTrapSetQVarOnOperation="VAL+1"; DTrapSetQVarOffOperation="0"`

Open rows: T-206, T-229.

---

## 8. DTrigQVar (3459)

Watches QVars; when a condition's result changes it relays On or Off (DRelayTrap).

| Suffix | Read at | Default | Notes |
|---|---|---|---|
| `Name` | 3472, 3530 | TrapQVar property | `+` list, `*` = all |
| `Condition` | 3487 | TrapQVar property | always compiled; required |
| `Type` | 3541 | 0 (mission) | used for the engine subscription |
| `AllowRepeats` | 3506 | false | fire on every change |
| `AllowOnRepeats`, `AllowOffRepeats` | 3507-3508 | false | one direction |

`DefOn`/`DefOff` are null (3461): no message drives it unless `DTrigQVarOn` is set.
`Count`, `Capacitor`, `Delay`, `FailChance` apply (3510); `OnCondition`/`OffCondition` do not, and
`Condition` has the meaning above. First evaluation always fires (3501).
Messages: `QuestChange`, `BeginScript`, `EndScript`, `DarkGameModeChange`; `test` evaluates.
SetData `XWasSatisfied`. Writes made by DScript to non-engine tiers reach it through `DScript.Quest`
(3399-3457).

Example (derived from code, unverified), plus ControlDevice link:
`DTrigQVarName="alarms"; DTrigQVarCondition="_$alarms_ >= 3"`

Open rows: T-206, T-229.

---

## 9. DTrapDeleteQVar (3566)

TurnOn deletes a QVar. No DoOff.

| Suffix | Read at | Default | Notes |
|---|---|---|---|
| `Name` | 3569 | none | required |
| `Type` | 3569 | null = delete from every tier | docgen says default `[auto]` |
| `Cache` | 3570 | off | keeps a scalar as `qvar_deleted` on DHandler |

`DeleteQVar` 1058-1094.

Example (derived from code, unverified):
`DTrapDeleteQVarName="alarms"`

Open rows: T-229 (to evaluate).
