# Inventory: File&Blob, Overlays, ModdingTools, DSConfigDefault

For planning in-game demos. All statements are from reading the source; nothing ran in DromEd.
File shorthands: FB = `DScript File&Blob.nut`, OV = `DScript Overlays.nut`,
MT = `DScript_ModdingTools.nut`, CFG = `DSConfigDefault.nut`, CORE = `DScript Core.nut`,
DOCGEN = `tools/odt_docgen.py`. The section sign operator is written `\xA7`.

## 0. Demo planning summary

| Candidate | Demo-ready? | Note |
|---|---|---|
| `>` file operator | yes (harness-tested in dstest) | best File&Blob demo |
| `>Obj>objnames` | likely | no test seen: TODO(verify) |
| dCSV | no Design Note route | script code only |
| Persistent saves | no | see 2.4 |
| In-game log | on by default | decide whether demos want it on screen |
| Inventory overlay | yes | needs DInventoryMaster (DScript SFX.nut) |
| DSpy, DEditorTrap | yes | good explanatory tools |
| DDumpModels | list mode only, `First`=0 | screenshot mode broken (T-173) |
| DAutoTxtRepl | risky | see 4.3 |

## 1. The `>` operator (CORE:1442-1551)

### 1.1 Syntax

```
>Path>File>Key[>Offset][>Separator | >Begin,Length]
>Object>objnames        (or >Object>objdescs)
```

A Design Note value starting with `>` is parsed by `DCheckString` wherever the parameter is read
through `DGetParam`. Parameters read raw (`DGetParamRaw`) do not evaluate it.

| Field | Meaning | Source |
|---|---|---|
| Path | Used ONLY for str files (as `relpath`). Ignored for every other file. May be empty (`>>file>key`) | CORE:1487-1504, 1522 |
| File | Required. A name ending in `str` takes the string-resource route | CORE:1487 |
| Key | Required. Raw substring search, first hit, no word boundary: `Gold` also matches `GoldMax` | FB:46, 278 |
| Offset | Empty = none. `#n` = start at byte n. Other text = start just behind the first hit of that text | CORE:1528-1547 |
| Separator | One char, default `"`. Value is the text between the next two separators after the key starts | CORE:1513-1520, FB:46 |
| Begin,Length | Line form: skip `Begin` chars after the key, read `Length` chars (0 = to end of line) | CORE:1515-1518, FB:71 |

- 4 to 6 fields counting the empty one before the first `>`, or exactly the 3-field objnames form.
  Anything else prints `ERROR: File operator '>' wrong format` (CORE:1464-1470).
- `$` in the File or Key field: `a$QVar$b` inserts the QVar, `a$b` inserts the difficulty
  (`DebugDifficulty` wins) (CORE:1473-1483). Not applied to Path or Offset.
- File result: run through `DCheckString` again, so `42` becomes a number and `&ControlDevice`
  resolves to linked objects (CORE:1549-1551). `\` escapes the next char.
- Missing file, key or failed read gives null.
- str result: `Data.GetString(file, key, "", path)` (CORE:1488). NOT re-evaluated. Missing key
  gives `""`. Offset and separator are ignored. The API default `relpath` is `"strings"`, but an
  empty Path field passes `""`, so write `>strings>file.str>key`.
  TODO(verify what `""` does).

### 1.2 Where files are searched

`Engine.FindFileInPath("install_path", File, ...)` (CORE:1500): only the directories in the
`install_path` config variable. No FM / mod folder lookup (T-72, T-230).
TODO(check which directory `install_path` names on the demo install; it decides where a demo
ships its text files). The resolved path is cached per file name (CORE:1494-1504).
`dblob.open` (FB:457) re-reads only when the file LENGTH changes: a same-length edit is not seen
until `script_reload` or mission load.

### 1.3 Examples (derived from code, unverified)

Forms follow `tools/dstest/tests/test_dscript_fileop.nut` (mock engine, not NewDark).

A. Quoted value, message name from a file.

```
dsdemo.txt   (in an install_path directory)
    DemoOnMsg "TurnOn"

Design Note on a lever-linked Marker:
    DRelayTrapTOn=">>dsdemo.txt>DemoOnMsg"
```

B. Line form, target list from a file (the value is evaluated as an operator).

```
dsdemo.txt
    DemoTarget: &ControlDevice

Design Note:
    DRelayTrapTarget=">>dsdemo.txt>DemoTarget:>#0>1,0"
```

`1,0` skips the space after the colon and reads to end of line. One trailing CR is dropped (T-151).

C. String resource.

```
strings/dsdemo.str
    DemoStrMsg:"TurnOn"

Design Note:
    DRelayTrapTOn=">strings>dsdemo.str>DemoStrMsg"
```

D. Object names: `>[me]>objnames` (or `objdescs`) gives the object's string.
TODO(pick a parameter that visibly shows it).

Section lookup: `>>dsdemo.txt>A>Section2` reads the first `A` after `Section2`.
Custom separator: `>>dsdemo.txt>Single>>'`.

## 2. FB classes

### 2.1 dfile (FB:17), no parent

Read-only wrapper over an open file (streams the live file). Script authors only.
`dfile(filename, path="")`. Methods: `getParam(key, def, sep='"', offset)` (FB:46),
`getParam2(key, def, start, length, offset)` (FB:71), `getParamsWithPrefix(prefix, start, keyEnd)`
(FB:91), `find` (FB:278), `slice` (FB:175), `len/tell/seek`. No Design Note params, messages or
links. A missing file logs `error()` and leaves the object unusable. Runs in game and editor.
Open: T-152, T-156 (`print`/`toblob` close the stream).

### 2.2 dblob (FB:366), extends dfile

In-memory byte blob with string operations; backs `>`. `dblob(string|blob|file|int)`,
`dblob.open(filename, path)` (FB:457). `+` and `*` both MUTATE the left object (FB:645-659).

### 2.3 dCSV (FB:732), extends dblob

CSV table parser. Used by DAutoTxtRepl and DDumpModels only. **No Design Note route** (the `>`
operator uses dblob, not dCSV).

- `dCSV(source, useFirstColumnAsKey=true, separator='\t', delimiter='\'', comment="//",
  streamFile=false)` (FB:740); `dCSV.open(filename, {path, useRowKey, separator, delimiter,
  commentstring, streamFile})` (FB:763). The path is used as given (no search).
- Addressing from script code (FB:775-797): `csv[0]` = row by index; `csv["RowKey"]` = row by
  first column; `csv["B3"]` = spreadsheet style, single column letter A-Z, 1-based row, returns the
  cell; `csv("RowKey", 2)` or `csv("RowKey", "HeaderName")` = cell (header taken from line 0).
- A single quote `'` is the default cell quote, so apostrophes in data are swallowed.
- Also `dump(unformatted)` to monolog, `GetMatrix()`, `refresh()` (stream only).
- Open: T-153 (curly quote normalisation never runs).

### 2.4 Persistence

Two unrelated mechanisms. Both extend DRelayTrap, `DefOff=null`, activate on `TurnOn` (default).
Relays go to `<Script>TOn` / `<Script>Target` (default `&ControlDevice`).

**DPersistentSaveSimple** (FB:944): one boolean per event, stored as a file.

| Design Note param | Default | Line | Meaning |
|---|---|---|---|
| `DPersistentSaveSimpleEventName` | none (required) | FB:957,959,972 | marker file name |
| `DPersistentSaveSimpleClearAtNewGame` | true | FB:950,956,973 | append a timestamp (QVar `DTimestamp`) |

- TurnOn: `Debug.Command("dump_cmds", name[_XXXX].dsav)` (FB:977).
- BeginScript: if `FindFileInPath("install_path", file)` hits, relays `TOn` (FB:962-965).
- `Copies` handled via `RepeatForCopies`.
- TODO(verify `dump_cmds` works in game.exe and where the file lands; API doc does not say).

**DPersistentSave** (FB:1208) + handler **cDSaveHandler** (FB:1006, parent cDCustomHandler FB:982):
numbered hex values (0-15) in EnvMapZone slots 56-63, read back from a `taglist_vals.txt` dump.

| Param | Default | Line | Meaning |
|---|---|---|---|
| `DPersistentSaveEventID` | none; rejects > 57 | FB:1232,1259 | slot |
| `DPersistentSaveData` | 1 | FB:1263 | value written on TurnOn (assert 0..15) |
| `DPersistentSaveDataMatch` | none | FB:1243 | format string evaluated as expression, e.g. `%d == 4` |
| `DPersistentSaveAllowNewGame` | - | FB:1260 | read, does nothing |
| `DMissionFingerPrint` (bare key on the DScriptHandler object) | `[auto]` | FB:1026 | <= 9 chars |
| `DMissionDebug` (bare key, same object) | off | FB:1044,1124,1134 | slot shuffle prints |

- At Sim start (`OnSim`, not filtered by `On`): with DataMatch relays `On` if the test passes,
  without it relays `On` for value > 0 and `Off` for 0.
- By reading: the record is 63 chars minus a print of up to 10 chars, so high EventIDs (54-57 with
  a 10-char print) write into the fingerprint.
- By reading: the handler reads `taglist_vals.txt`, but `SaveFile` dumps with args
  `DumpForBackups` / `NowSave` (FB:1164,1174). TODO(verify what the arg does; whether anything
  persists across sessions).
- `eDLoad.kKeyName` and `kDataLength` are unused.
- The test recipe in `docs/CHANGES_AND_VERIFICATION.md` section 14 writes with
  DPersistentSaveSimple (a .dsav file) and reads with DPersistentSave (env map slots). These two
  stores are not connected, so the recipe cannot pass as written.
- Uses env map zones 56-63 of the mission. Not for a demo.
- Open: T-77, T-118 (code now about FB:1153), T-132, T-154, T-224. `docs/KNOWN_ISSUES.md`
  calls this "the least-trustworthy area" (it also lists a `DPersistentSaveTrap`, which is not
  a class in FB).

## 3. Overlays (OV)

`::gGameOverlay` = DarkOverlay or ShockOverlay (OV:3-9). All are registered by `::DHandler`
(CORE:2814-2830, 2997). No Design Note params, messages or links on any of them. Editor and game.

### 3.1 cDIngameLogOverlay (OV:13), parent IDarkOverlayHandler / IShockOverlayHandler

- Enabled by `const kUseIngameLog` (CFG:51, default **true**). Override in `DSConfigMyFM.nut`:
  `const kUseIngameLog = false`, or a position string `"20/30"` (negative = from right/bottom).
  Default position: x = width - 480, y = 0.
- Background alpha `kGameLogAlpha` (CFG:54): true = 63, int 0-255, 0/false = none.
- Shows `LOG OUTPUT:` plus roughly the last 770 bytes of the log (OV:56-71).
- File: `monolog.txt` (editor), `Thief.log` / `Thief2.log` / `Shock2.log` (game) (OV:24-32; SS2
  name unconfirmed, T-78).
- What a mapper sees in game.exe: only what reaches the .log (`ePrintTo.kLog`);
  `kMonolog` prints are editor only (CORE:1808).
- TODO(verify): if the log file does not exist, `dfile` leaves a null stream and `DrawHUD` would
  throw every frame.
- Demo use: live view of `[Script]Debug=` output; `Debug=9` (monolog + log) for game.exe.

### 3.2 cDHandlerFrameUpdater (OV:110), same parent

Invisible. Its `DrawHUD` drives `::DHandler.PerMidFrame_DoUpdates()` every frame and measures
screen extents. Registered by `PerMidFrame_Register` (only caller: DScript SFX.nut:674, the HUD
object scripts). A mapper sees it only through those scripts. Nothing to configure.

### 3.3 cDWorldInvOverlay (OV:154), same parent

Exists only if `kDInvMasterExtraInfo` > 0 (OV:151). Created by DInventoryMaster / DSubInventory
on open and removed on close (DScript SFX.nut:942-951); draws on the in-world item dummies.

| Level | Shows |
|---|---|
| 0 | overlay off |
| 1 | stack counts |
| 2 | + key names |
| 3 (default) | + names of all items except lockpicks |
| 4 | + lockpick names |

Names of containers (objects with `Contains` links) are `[bracketed]` and drawn cyan. The text is
carried in the dummy's `DesignNote` property.

## 4. ModdingTools (MT)

Only `DDumpModels` (MT:602-720), `NewDarkStuff` and `::DumpTable` are behind `IsEditor()`.
DSpy, DEditorTrap, DMyScript, DTestTrap, DPerformanceTest compile in game.exe too.
Fire with `script_test <objid>` (sends `Test`).
"monolog" below = `monolog.txt`, editor only.

### 4.1 DEditorScripts (MT:1), extends DBaseTrap

Base class. With config var `deditor` set it is meant to announce "Editor Script here."
By reading it prints nothing: `DPrint` is called without `kDoPrint` while `_script` is still null
(MT:6, CORE:1781-1800). TODO(verify).

### 4.2 DSpy (MT:12), extends DEditorScripts

Dumps every message the object receives, with all data fields decoded to enum names and object
names. Best tool to show "what does this object actually get".

| Param | Default | Line |
|---|---|---|
| `DSpyIgnore` | 22 | MT:155 |
| `DSpyMode` | monolog (editor) / log (game) | MT:187 |

- `DSpyIgnore`: bitmask 1 Timer, 2 BeginScript/Sim/DarkGameModeChange, 4 phys sleep/wake/make,
  8 collisions/contact/enter/exit, 16 ObjRoomTransit; or message names (`+` list). 0 = show all.
- `DSpyMode`: ePrintTo bits (1 monolog, 2 on-screen message, 8 log) for the header line. The data
  lines always go to monolog (editor) or log (game).
- On BeginScript subscribes the object to physics messages `kDSpyPhysRegister` (MT:70). Its own
  `OnBeginScript`/`OnEndScript` mean those two are not dumped.
- Reads `source`/`sensor` stim links. Literal param names: no `Copies`.
- Example: `DSpyIgnore=0;DSpyMode=3`.

### 4.3 DAutoTxtRepl (MT:215), extends DEditorScripts

Retextures ITS OWN object by setting `OTxtRepr0..` from tables keyed on `ModelName`. A mapper puts
it on an archetype (all books, barrels, leaves) for random variety.

| Param | Default | Line | Meaning |
|---|---|---|---|
| `DAutoTxtReplMode` | 1 | MT:491 | 0 only on message; 1 also at construction in DromEd (not game.exe); 2 also in game.exe |
| `DAutoTxtReplType` | false (detect from model) | MT:536 | force a texture table name |
| `DAutoTxtReplField` | 0 | MT:580 | which `OTxtRepr` slot, manual mode only |
| `DAutoTxtReplLock` | false | MT:481 | keep an already set texture |

- Messages: `DefOn="+TurnOn+test"`.
- Requires `DSConfigDefAutoTxt.nut` (tables, `eDAutoTxtRepl`), `DAutoTxtRepl.csv` (`;` separated)
  found via `resname_base`, and textures under `obj\txt16\` (or `fam\...`). TODO(which of these
  textures and the CSV ship with the repo).
- Compiled when `IsEditor()` or `kUseInGame == 1` (MT:209), so the documented `kUseInGame = 2`
  leaves it absent in game.exe.
- By reading: table parsing only happens in the constructor when the Mode condition passes
  (MT:496-527), so `Mode=0` + TurnOn uses unparsed tables.
- TODO(verify): `type = DGetParam(...)` without `local` (MT:536) may overwrite the root `type()`
  function, which CORE uses.
- Open: T-79, T-101, T-119, T-235.

### 4.4 DDumpModels (MT:605), extends DEditorScripts, editor only

Creates one Marker per model name in a grid, for browsing or screenshotting all models.

| Param (bare key also accepted) | Default | Line |
|---|---|---|
| `DDumpModelsFirst` | 0 (index or model name) | MT:686 |
| `DDumpModelsFilename` | `DumpModels.txt` | MT:689 |
| `DDumpModelsMaxModels` | all | MT:692 |
| `DDumpModelsScreenshots` | false | MT:703 |
| `DDumpModelsSeparator` | newline | MT:632 |

- Messages: `TurnOn`, `Test`; `Timer` in screenshot mode.
- List file found via `resname_base`; make it with `obj/DumpAllModels.cmd`.
- Output: objects from (-380,-380,0) upward in x (needs a large open area), names printed to
  monolog; screenshots via `screen_dump` (bmp).
- Screenshot mode should throw (T-173). By reading: with `First` > 0 and default `MaxModels` the
  loop runs past the end of the list (MT:711).
- Creates permanent objects: use a scratch mission.

### 4.5 DEditorTrap (MT:790), extends DEditorScripts

Sends messages in edit mode, so NVLinkBuilder / NVMetaTrap style scripts run while building.

| Param | Default | Line |
|---|---|---|
| `DEditorTrapTarget` | 0 | MT:813 |
| `DEditorTrapRelay` | `"null"` | MT:814 |
| `DEditorTrapPending` | false (true = PostMessage, delivered in game mode) | MT:811 |

- Triggers: `Create` (also when cloned) and `Test` only. No stim syntax. Literal names, no
  `Copies`. Changes are permanent in the .mis; pending messages pile up (`edit_scriptdata`).
- Prints `Done`.
- Example: `DEditorTrapTarget=&ControlDevice;DEditorTrapRelay=TurnOn`.

### 4.6 DMyScript (MT:826), extends DBaseTrap

Runs the DBaseTrap routine once per name in `DMyScript`; each name has its own params
(`<name>On`, `<name>Delay`, ...). Its `DoOn` calls `MissionConstants[<value of param <name>>]()`
(MT:844). Needs a function defined in the `MissionConstants` table. No Off action.

```
DMyScript="Alpha";AlphaOn=TurnOn;Alpha="DemoFunc"
```
(derived from code, unverified; `DemoFunc` must exist in MissionConstants)

### 4.7 DTestTrap (MT:876), extends DEditorScripts

Scratch trap. `DefOn="Test"`: prints the reply to a self `BeginScript` (monolog). TurnOff prints
milliseconds of message time. Also prints `CREATED`, and changes physics flags on
PhysCollision/PhysEnter. No params. Statics: `DumpTable(t)` (also `::DumpTable`, editor),
`PrintAllConstants()`. CORE's Debug path uses `DumpTable` when the file is present (CORE:2475).

### 4.8 DPerformanceTest (MT:1044), extends DEditorScripts

On `Test`: counts executions of two hard-coded expressions in 1 s each (blocks about 2-4 s),
prints to monolog. No params; edit the source to change what is measured.

## 5. DSConfigDefault.nut

Override by re-declaring in `DSConfigMyFM.nut` (compiles later). Do not edit the default file.

| Const (line) | Value | Meaning | Demo toggle? |
|---|---|---|---|
| `kDisplayTotalLoot` (28) | true | Thief: show total loot next to current (SFX:1088) | maybe |
| `kDInvMasterExtraInfo` (35) | 3 | inventory overlay labels, see 3.3 | yes |
| `dHelloMessage` (39) | true | editor greeting; dead at 0.81 because also gated on version > 0.90 (CORE:153) | no |
| `dRequiredVersion` (44) | 0 | warn if DScript older than this | no |
| `kDSpyPhysRegister` (48) | 7 | DSpy physics subscription: 1 collision, 2 contact, 4 enter/exit | with DSpy |
| `kUseIngameLog` (51) | true | on-screen log tail | **yes** |
| `kGameLogAlpha` (54) | true (=63) | log background | yes |
| `kEnableDistanceOperator` (60) | true | adds `vector[0..2]` access for the `{` operator | no |
| `kReplaceQVarOperatorWith` (65) | `"DebugDifficulty"` | QVar used for `$`/`\xA7` difficulty substitution | maybe (difficulty demo) |
| `kSharedBinTable` (68) | `"SharedBinTable"` | bin table for `\xA7` and campaign scalars | no |
| `kResetCountMsg` (94) | `"ResetCount"` | message that resets Count | no |

Enums:

- `eAlarmSignals` (98): `kOnAlarm="alarm"`, `kOnAlert="alert"`, `kOnEndIgnore="endignore"`,
  `kOnGong="gong_ring"`, `kOnNoisemaker="noisemaker"` (undercover AI signals).
- `eDLoad` (108): `kFile="taglist_vals.txt"`, `kStart="ENVMAPVAR"`, `kEnd="SKYMODE"`,
  `kKeyName="Env Zone 63"` (unused), `kDataLength=63` (unused).
- `eSeparator` (137): `kTimerSimple="+"`, `kTimerKeyValue="+="`, `kStringData=";="`.
- `eDQVarType` is NOT in this file; it is CORE:98: kDoesNotExist 0, kTypeAuto "[auto]",
  kCampaignBlob -5, kNonScalarMission -4, kNonScalarCampaign -3, kScalarCampaign -2,
  kScalarMission -1, kIntegerMission 0, kIntegerCampaign 1, kIntegerUnknown 2.

`MissionConstants` (72-88): empty table in `getconsttable()`. `$Name` falls back to it when no
QVar or config var has that name; values may be functions (CORE:1360-1366). Demo toggle: yes, add
slots from a config file: `getconsttable().MissionConstants.DemoValue <- 3` (derived, unverified).

`_dFROM` patches (164-216), not toggleable: every `sScrMsg` subclass gets `_dFROM` = `from`,
overridden by: Frob=Frobber, Container=containee, Contained=container, Combine=combiner,
Damage=culprit, Slay=culprit, Attack=weapon, MovingTerrain=waypoint, Waypoint=moving_terrain,
AIPatrolPoint=patrolObj, AIObjActResult=target, Stim=source link's object, Phys=collObj /
contactObj / transObj, Room=room (for ObjRoomTransit; a `Route` or `~Population` link picks it)
else the moving object. Demo: visible through `[source]` and DSpy. Open: T-234.

Also: `vector._get` patch (221-242) when `kEnableDistanceOperator`.

## 6. Disagreements with the manual text (DOCGEN) and other docs

The main `>` and overlay descriptions are inherited from the 0.71 ODT, which was NOT checked.

1. :644 says both persistence classes write a .dsav file. Only the Simple one does.
2. :657-661 omits that `Data` defaults to 1; `DataMatch` is a format expression, not a plain
   "matches"; `AllowNewGame` does nothing.
3. :623-625 CRLF limitation: `getParam2` now strips the CR (T-151); `getParam` only spans lines
   if the value does.
4. :634 says dblob `+` makes a new blob; it mutates the left one.
5. :637-640 omits the default `'` cell delimiter.
6. :564-568 `DAutoTxtReplMode` "which pass, see the enum": it is activation 0/1/2. `Lock` is not
   documented. :559 "across a mission": each script changes only its own object.
7. :601-605 DMyScript as a template: its DoOn needs a MissionConstants function.
8. :672 (and CLAUDE.md) put `eDQVarType` in DSConfigDefault.nut; it is in CORE.
9. :685 DSpy phys register: matches. :469 inventory levels: matches.
10. :695 `dHelloMessage`: :722 itself notes the greeting never appears.

## 7. Open T rows (docs/OPEN_TASKS.md) for these files

T-04 (partial, config naming), T-72, T-76 (likely stale after T-151), T-77, T-78, T-79, T-101,
T-118, T-119, T-132, T-152, T-153, T-154, T-156, T-173 (deferred), T-224, T-230, T-234, T-235,
T-238. T-numbers cite older line numbers.

Not logged yet, found here by reading (verify before filing): persistence recipe section 14
mismatch; SaveFile dump args; EventID vs fingerprint overlap; DDumpModels `First` overrun;
DAutoTxtRepl `Mode=0` unparsed tables, `type` assignment and `kUseInGame=2`; DEditorScripts
announce never printing.
