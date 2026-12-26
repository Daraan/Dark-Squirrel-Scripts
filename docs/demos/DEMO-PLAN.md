# DScript demo setups: plan (draft, 2026-12-26)

What this is: the plan for a set of in-game demos ("stations") that show every user-facing DScript
trap and feature, and that double as live regression checks on the DromEd test day. Nothing here
has run in DromEd or the game. Every archetype name except `Marker`, every position and every DML
quoting rule is a placeholder until checked; they are marked `TODO(...)`.

Inputs: [`docs/research/DEMO-MISSIONS.md`](../research/DEMO-MISSIONS.md) (how a demo is built: a
template room + mission DMLs), `demos/` (the prototype), and the per-file inventories in
[`inventory/`](inventory/) (every class, every Design Note key with file:line, written by subagents
from the code at `59841ae` and spot-checked; the parameter tables live there, not here):

| Inventory | Covers |
|---|---|
| [`inventory/core.md`](inventory/core.md) | `DScript Core.nut`: DBasics, DBaseTrap stages, DCheckString operators, DRelayTrap, DTrigger, DScriptHandler, DHub, QVar traps |
| [`inventory/general.md`](inventory/general.md) | `DScript General.nut`, `DT2UndercoverWeapons.nut` |
| [`inventory/sfx.md`](inventory/sfx.md) | `DScript SFX.nut` |
| [`inventory/file-overlay-tools.md`](inventory/file-overlay-tools.md) | `DScript File&Blob.nut`, `DScript Overlays.nut`, `DScript_ModdingTools.nut`, `DSConfigDefault.nut` |

Pre-definitions (machine-readable): [`demos/setups/`](../../demos/setups/README.md).

Contents: 1 Decisions · 2 Inventory · 3 Cross-cutting design · 4 Priority and regression map ·
5 Demos, core · 6 Demos, scripts · 7 Excluded / known-bug checks · 8 Proposed defect rows ·
9 Test-day checklist · 10 Follow-ups.

---

## 1. Decisions (each changes every demo)

**D-1 Debug value.** `[Script]Debug` is a bit set (`ePrintTo`, `DScript Core.nut:82-89`, read in
`DPrint` 1781-1824): 1 = `monolog.txt` (only when `IsEditor()`, i.e. DromEd incl. its game mode),
2 = on-screen `DarkUI.TextMessage`, 4 = skip `Timer` messages, 8 = `Debug.Log` (game log), 16 =
`error()`. Demos use **`Debug=3`** on the test day (monolog + screen) and **`Debug=10`** in a shipped
build (screen + log). The in-game log overlay (`kUseIngameLog`, default true) shows the tail of
`monolog.txt` in DromEd and of `Thief2.log` in the game, so bit 1 feeds it in DromEd and bit 8 in the
game. `demos/README.md` ("`Debug=1` stage prints show on screen") is right only inside DromEd.
TODO(DromEd: does bit 8 in the editor double every line in monolog?).

**D-2 A frob on `DStdButton` prints no stages.** `ButtonPush()` is called from `OnFrobWorldEnd` /
`OnPhysCollision` (`DScript General.nut:93-107`) and does not pass `DBaseFunction`, so
`DStdButtonDebug=1` shows nothing for a press, and `SourceObj` is not set (`[source]`, `ToQVar` stale,
proposed row P-1 in §8). Consequence: the start button of a station is only a trigger; every stage
print comes from the trap behind it. The prototype's `DStdButtonDebug=1` is harmless but useless.

**D-3 DML quoting is unknown.** The DML lexer uses `//` comments and `{ }` blocks; how it treats a
Design Note value with `//`, `{`, `}`, `"`, `#`, `<`, `>` or spaces is not documented in what we
read. So the ready DML fragments (`demos/setups/dml/`) only carry **DML-safe** Design Notes: letters,
digits, `= ; [ ] & + $ - . _ @ * ! ,` and no spaces. Everything else stays a raw string in the JSON
manifest with `"dml_safe": false`, to be applied by the MCP bridge (`eval Property.Set(id,
"DesignNote", "<raw>")`, then `script_reload`) until the probe in §9 step 4 answers it. This hits the
release-blocker demo (`//` ping-back) directly.

**D-4 Station isolation.** Every helper is a `Marker`, so `@Marker`, `*Marker`, `^Marker` and
`DTrigQVar` with `Name=*` would reach every station. Rules: targets are named objects or
`&ControlDevice` links; demos of the set operators (`@ * ^ ? {`) target a demo-only archetype
`DS_Target` from `demos/setups/dml/dark.gam.dml` (gamesys DML generated from `demos/setups/gamesys.json`, `CreateArch "Marker" "DS_Target"`, 1.27+);
QVar names carry the station prefix (`ds_<station>_...`).

**D-5 Two triggers per station.** Each station is started by **TurnOn to `DS_<St>_start`**: (a) a
placeholder button (`Create "Button"`, archetype unverified, `DStdButton`, `ControlDevice` to the
station's first trap) and (b) the bridge: `d.call("msg", "DS_<St>_trap", "TurnOn")` straight to the
trap. A wrong archetype name then costs the button, not the test. Exceptions: scripts that react to
engine messages, not TurnOn (inventory, undercover, `DPortal`, `DStdButton` itself) are started by
the player action and by a bridge `msg` with that engine message; each station in §6 says so.

**D-6 Feedback without unknown archetypes.** Each station ends in a **sink**: a `Marker`
`DS_<St>_sink` running `DRelayTrap` with `DRelayTrapTOn=[null];DRelayTrapTOff=[null];DRelayTrapDebug=3`.
Every message that reaches it prints "Stage 1 - Received a Message: TurnOn from N" (monolog, overlay,
screen) - any message, not only its `On` set, because `OnMessage` calls `DBaseFunction` first
(Core:1970-1973, Stage 1 at 2147). Expect noise from `BeginScript`/`Sim` at mission start. Optional second sink: a light (`ControlDevice` sink -> light; the Startpack torches react to
TurnOn/TurnOff, names TODO via `tools/mis_info.py --all`). Scripts that relay nothing (most of §6)
are verified by their own stage prints plus a state `eval` instead of a sink. The sink's `[null]` relays nothing
(`DRelayTrap` reads `TOn` with `kReturnArray`, `DScript Core.nut:2501`). TODO(DromEd: `[null]` as the
only message sends nothing and does not throw).

**D-7 Format.** One JSON manifest per demo (`demos/setups/<id>.json`) is the source of truth; ready
DML fragments exist for the top demos whose Design Notes are DML-safe. Why JSON: the same object /
Design Note / link description can later generate (a) the mission DML and (b) a dstest smoke test
(`World.NewObj`, `World.SetDN`, `World.AddScript`, `Link.Create` map 1:1, `tools/dstest/USAGE.md`), so
the demo logic is tested offline before DromEd; it can hold placeholders (`null` positions,
`archetype_verified`) and expected results, which a DML cannot. Schema: `demos/setups/README.md`.
`tools/demo_gen.py` renders the DMLs, `apply_unsafe.json` and the dstest smoke tests from the
manifests: edit the manifest and regenerate, never the DML.

**D-8 Several DML files per mission.** NewDark loads `dbmods\<mission>.mis\*.dml` (DEMO-MISSIONS
§2.2, P). So `00-base.dml` (`#script "squirrel"`, the handler, shared helpers) plus one file per
station; dropping a file removes a station. TODO(DromEd: load order of several DMLs in one folder;
the handler must come first - name order is assumed).


**D-9 Links before names.** Whether an object *name* is accepted where the engine expects an object
id (`SendMessage`, `Property.Get`) is unverified (DEMO-MISSIONS §5). A Design Note value starting
with a letter stays a plain string (Core:1209-1211). So the P1 stations reach their targets by links
(`&ControlDevice`, `&ScriptParams`) and archetypes; names appear only where the station tests them
(`08-operators` names-probe variant, `11-trigger` `To=DS_Trip_end`, the prototype's `DHudObject=`).

---

## 2. Inventory: user-facing classes

Parent in brackets; `T` = has the DTrigger T-namespace. Lines are class declarations at `59841ae`.

| Group | Classes (file:line) |
|---|---|
| Framework (no demo of its own, shown through every demo) | `DBasics` (Core:1157), `DBaseTrap` (Core:1836), `DTrigger` (Core:2521, T-params only work in subclasses) |
| Relays & logic | `DRelayTrap` (Core:2433), `DHub` (Core:3056), `DStdButton` (General:22), `DCompileTrap` (General:334), `DMyScript` (ModdingTools:826) |
| Handler / per-frame | `DScriptHandler` (Core:2739, `::DHandler`), `cDHandlerFrameUpdater` (Overlays:110) |
| QVar system | `DTrapSetQVar` (Core:3322), `DTrigQVar` (Core:3459), `DTrapDeleteQVar` (Core:3566), `DStackToQVar` (General:407); `DModelByCount` (SFX:1608, a DStackToQVar that writes no QVar, see §8) |
| Triggers / sensing | `DHitScanTrap` (General:113, T), `DWatchMe` (General:261), `SafeDevice` (General:3) |
| Object manipulation | `DCopyPropertyTrap` (General:304), `DAddScript` (General:344), `DTweqDevice` (SFX:1261) |
| HUD / camera / SFX | `DHudObject` (SFX:454), `DHudCompass` (SFX:690), `DObjectFaceTarget` (SFX:246), `DObjectPanTo` (SFX:299, T), `DDirector` (SFX:1639, T), `DRay` (SFX:2), `DArmAttachment` (SFX:153), `DDrunkPlayerTrap` (SFX:1341) |
| Inventory | `DInventoryMaster` (SFX:739), `DSubInventory` (SFX:958), `DUseInventoryMaster` (SFX:1008), `DInventoryDummy` (SFX:994, internal), `DRenameItem` (SFX:1136, T), `LootSounds` (SFX:1090), `cDWorldInvOverlay` (Overlays:154) |
| Teleport / portal | `DTPBase` (SFX:1460, base), `DTeleportPlayerTrap` (SFX:1502), `DTrapTeleporter` (SFX:1524), `DPortal` (SFX:1550) |
| Undercover suite | `DImUndercover` (General:543), `DNotSuspAI` / `DNotSuspAI3` / `DNotSuspAI1` (General:448/508/512), `DGoMissing` (General:517), `BlackJack` / `Sword` / `Arrow` (DT2UndercoverWeapons:17/58/104, T2 only) |
| File / blob parameter sources | `>` operator (Core:1442) over `dfile` / `dblob` (File&Blob:17/366); `dCSV` (File&Blob:732, script-only, no Design Note route) |
| Persistence | `DPersistentSaveSimple` (File&Blob:944), `DPersistentSave` (File&Blob:1208) + `cDSaveHandler` (File&Blob:1006) |
| Overlays | `cDIngameLogOverlay` (Overlays:13, enabled by `kUseIngameLog`) |
| Editor tools | `DSpy` (ModdingTools:12), `DEditorTrap` (790), `DAutoTxtRepl` (215), `DDumpModels` (605), `DTestTrap` (876), `DPerformanceTest` (1044), `DEditorScripts` (1, base) |

Features (no class of their own): the operators of `DCheckString` (Core:1177; table in
`inventory/core.md` §1), `Condition` (Core:2193), `Count`/`CountOnly`, `Capacitor` (+`On`/`Off`,
`Falloff`), `Delay` (seconds, `nF` frames), `Repeat`, `ExclusiveDelay`, `FailChance`,
`ExclusiveMessage`, `Copies` (Core:1935), `ResetCount`, `/` ping-back (`OnDPingBack`, Core:2038-2084),
`ToQVar`, `PostMessage`, `_` expressions (Core:1568), `MissionConstants` (`DSConfigDefault.nut:72`).

---

## 3. Cross-cutting design

### 3.1 Template and layout

Two templates, same station layout:

- **Local test day: Thief 2 Startpack** (`StartingRoom.mis`, see `demos/startpack/README.md`): lit
  starting room, `StartingPoint` obj 43 at `157.46, 37.51, -1.92`, torches on the west wall at
  x ~ 143.5 (y ~ 22.5 and 52.5). Not redistributable.
- **Shipping: our `dsdemo.mis`** (`demos/README.md` §1, 32 x 32 x 12 air brush at the origin).
  Shipping needs a bigger room (stations need wall space): TODO(grow `build_room.cmd` to e.g.
  64 x 32 x 12, one wall per group).

A **station** = a 3-unit wide wall slot with: the start button (`DS_<St>_start`), a reset button
(`DS_<St>_reset`, only where state accumulates), a sign, and the station's markers behind the wall
line (markers are invisible; their position only matters for distance operators and teleports).
Station `n` of the Startpack layout sits on the west wall at `x = 143.8, y = 25 + 3n, z = -1`
TODO(positions: wall extent, button facing, Startpack has ~10 slots between the torches; the rest go
into a blue room). The JSON manifests keep positions as station-relative offsets with `null` where
unknown; `tools/demo_gen.py` adds them to the anchor of the chosen template (`--template`).

**Signs.** A readable sign needs a book/plaque archetype with `Book` text in `strings/` (our own
ASCII `.str`, no stock assets): TODO(archetype). Until then the sign is the station's
`DS_<St>_start` object name plus the README table; the sink's on-screen print says what happened.

### 3.2 Naming

`DS_<St>_<role>`: `<St>` a short station name (`Relay`, `Count`, `QVar` ...), `<role>` one of
`start`, `reset`, `trap` (the trap under test; `trap2`... for more), `sink`, `light`, `tgt1..n`
(targets), `sign`. QVars: `ds_<st>_<name>` lower case (DScript lower-cases QVar names, Core:848).
Archetypes from our gamesys DML: `DS_<Name>`.

### 3.3 Shared helpers (`00-base`)

| Object | Script | Role |
|---|---|---|
| `DScriptHandler` (`Marker`) | `DScriptHandler` | Required in a DML-only mission (the framework only creates it in the editor, Core:2714). Must be created before every other DScript object (D-8). |
| `DS_Base_sink` | `DRelayTrap` (sink, D-6) | Global sink for helpers |
| `DS_Base_welcome` | via `DScriptHandlerTOn` | The handler relays `TOn` once at mission start (`DefOn=BeginScript`, `InitAlways` unset, Core:2741/2992): proves the handler runs. Link `ControlDevice` `DScriptHandler -> DS_Base_sink`. |
| `DS_Base_spy` | `DSpy` | Optional: `DSpyIgnore=8` (hide collisions only; bitmask, file-overlay-tools.md 4.2) on a station object to show every message it receives (ModdingTools:12). Editor tool; drop it from a shipped build. |

Not toggleable at run time: the in-game log (`kUseIngameLog` is a `const`). Keep it on for the test
day; a shipped build sets it in `DSConfigMyFM.nut`.

QVar display: no in-game QVar viewer exists. Use the bridge (`d.call("eval",
"DScript.GetQVar(\"ds_qvar_count\")")`) or a `DTrigQVar` with `AllowRepeats=1` relaying to a sink
(the sink prints every change). TODO(a HUD text display would need a new overlay - out of scope).

Reset: a station with state has `DS_<St>_reset` (button) -> `DS_<St>_resetter` (`DRelayTrap`,
`DRelayTrapTOn=+ResetCount+TurnOff`, `ControlDevice` to the station's traps). `ResetCount`
(`kResetCountMsg`, Core:2029) zeroes `Count`; QVar stations reset with a `DTrapDeleteQVar`.

### 3.4 Verification instruments

1. Stage prints (`Debug=3`), read in `monolog.txt` or the overlay. Stage numbers: 1 received, 2
   matched, 2X condition fail, 3X capacitor not reached, 4A/4X count, 5 delay, 5/6 action
   (Core:2140-2382, `CHANGES_AND_VERIFICATION.md` §1.4).
2. The sink's "Received a Message" line (what arrived, from whom).
3. Bridge `eval` for state: QVars (`DScript.GetQVar`), `GetData` is not reachable from outside the
   instance - use `edit_scriptdata` in DromEd for `XCounter` etc. TODO(DromEd: does
   `edit_scriptdata` show Squirrel `SetData` keys?).
4. Save/load (`CHANGES_AND_VERIFICATION.md` §1.6) for every station with state: quicksave, load,
   continue.

---

## 4. Priority and regression map

Order follows `docs/ROADMAP.md` (core first). P1 = test day 1, needed for 1.0 core sign-off; P2 =
scripts that are fixed-unverified; P3 = needs assets/AI/geometry or is low value.

| # | ID | Station | Classes / features | Pri | Pre-def | Doubles as live check for |
|---|---|---|---|---|---|---|
| 0 | `00-base` | Base | handler, sink, welcome | P1 | JSON + DML | DML-only mission works; handler created by DML; T-191 order question |
| 1 | `01-relay` | Relay | `DRelayTrap`: TOn lists, Target/TDest priority, PostMessage, stims | P1 | JSON + DML | prototype chain; §5.2 PostMessage default |
| 2 | `02-count` | Count | `Count`, `CountOnly`, `Capacitor`, `On/OffCapacitor`, `CapacitorFalloff`, `ResetCount` | P1 | JSON + DML | **T-37** (Count/Capacitor on DML-created objects), T-123 |
| 3 | `03-timing` | Timing | `Delay` s / `nF`, `Repeat`, `Repeat=-1` + inverse stop, `ExclusiveDelay` | P1 | JSON + DML | **T-189, T-123**, T-38, §6.1 per-frame after save/load |
| 4 | `04-cond` | Cond | `Condition` (`$`, `!`, `\|\|`, `&&`, `==`), `On/OffCondition`, `ExclusiveMessage`, `FailChance` | P1 | JSON + DML | T-21, T-196 (empty condition), T-193 |
| 5 | `05-qvar` | QVar | `DTrapSetQVar`, `DTrigQVar`, `DTrapDeleteQVar`, `ToQVar`, types | P1 | JSON + DML (DTrigQVar condition not DML-safe) | T-30, T-120, T-124, T-187, T-195 |
| 6 | `06-copies` | Copies | `Copies` on `DRelayTrap` and `DTrigQVar` | P1 | JSON + DML | T-121, T-122, T-92 |
| 7 | `07-pingback` | Ping | `/`, `//`, `OnDPingBack`, the two engine evals | **P1, release blocker** | JSON + DML (3 notes via bridge) | **T-186** (CLAUDE.md release blocker), T-10 |
| 8 | `08-operators` | Ops | `[me] [source] [player] [message] [random]`, `&`, `&-`, `&<`, `]`, `*`, `@`, `^`, `?`, `+`/`+-`, `{`, `}`, `<x,y,z>`, `->`, `#n` | P1 | JSON + DML (3 notes via bridge) | T-11, T-20, T-28, T-29, T-94, T-104, T-213 |
| 9 | `09-expr` | Expr | `_` expressions in `Condition` and values, `[\|..\|]`, `MissionConstants` | P1 | JSON + DML (1 note via bridge) | **T-202** eval, T-180..T-188, T-201, T-203 |
| 10 | `10-dhub` | Hub | `DHub` entries, defaults, `StopRepeat`, `ResetCount` | P1 | JSON + DML (note via bridge) | **T-40** (`CHANGES` §15), T-194 |
| 11 | `11-trigger` | Trip | `DHitScanTrap` + DTrigger T-namespace (`TCount`, `TDelay`, `TCapacitor`) | P1 | JSON + DML (positions TODO) | T-15, T-131, T-134 |
| 12 | `12-file` | File | `>strings>file.str>key`, `>[me]>objnames`, `$` in `>` | P2 | plan (+ `strings/dsdemo.str`) | T-67, T-117, T-184 |
| 13 | `13-debug` | Debug | `Debug` bits, `DSpy`, in-game log | P2 | plan | T-142, T-52 |
| 14 | `14-hud` | HUD | `DHudObject`, `DHudCompass` | P2 | plan (prototype DML exists) | T-39, T-160..T-166, `HUD_ROTATION.md` |
| 15 | `15-face` | Face | `DObjectFaceTarget`, `DObjectPanTo` (T) | P2 | plan | T-165, T-212 |
| 16 | `16-teleport` | TP | `DTeleportPlayerTrap`, `DTrapTeleporter`, `DPortal` | P2 | plan | T-100 |
| 17 | `17-objmod` | Mod | `DCopyPropertyTrap`, `DAddScript`, `DCompileTrap` | P2 | plan | T-47, T-228 |
| 18 | `18-rename` | Bomb | `DRenameItem` (T) countdown | P2 | plan | T-91 (copy countdown end) |
| 19 | `19-drunk` | Drunk | `DDrunkPlayerTrap` | P2 | plan | T-170 (SS2 only) |
| 20 | `20-inventory` | Inv | `DInventoryMaster`, `DSubInventory`, `DUseInventoryMaster`, overlay | P3 | plan | T-216 |
| 21 | `21-stack` | Stack | `DStackToQVar`, `DModelByCount`, `LootSounds` | P3 | plan | T-29 (`+Contained` default) |
| 22 | `22-watch` | Watch | `DWatchMe`, `SafeDevice` | P3 | plan | - |
| 23 | `23-undercover` | Spy | `DImUndercover` + `DNotSuspAI*` + T2 weapons | P3 | plan | T-16, T-31, T-41, T-42; T-217 (DGoMissing, known-bug check) |
| 24 | `24-ray` | Ray | `DRay` | P3 | plan | T-51 (known bug) |
| 25 | `25-director` | Cam | `DDirector` | P3 | plan | T-211, T-215, T-233 |
| 26 | `26-tweq-arm` | Tweq | `DTweqDevice`, `DArmAttachment` | P3 | plan | T-74 |
| 27 | `27-editor` | Edit | `DEditorTrap`, `DAutoTxtRepl`, `DDumpModels` (list), `DTestTrap`, `DPerformanceTest`, `DMyScript` | P3 | plan | T-171, T-173 |

Release-blocker coverage (CLAUDE.md): T-186 = station 7 + the two `§12.8` evals; T-202 = station 9's
eval; T-40 = station 10. Run those three on test day 1 even if nothing else gets done.

---

## 5. Demos, core (P1)

Format per demo: **Purpose** - **Demo** (what the player sees) - **Setup** (objects, scripts, Design
Notes, links) - **Showcase / variants** - **Verify** - **TODO**. Design Notes are given without the
`DS_<St>_` object prefix; the manifests hold the exact strings.

### 5.0 `00-base` - handler, sink, welcome

- **Purpose.** Every other station depends on it: the `DScriptHandler` Marker (per-frame registry,
  overlays, QVar storage, mission init), plus the feedback pattern. Mapper lesson: "a DML-only
  mission must create the handler itself".
- **Demo.** Mission starts; the screen shows the welcome sink's "Received a Message: TurnOn from
  <handler id>" once. Load a save: it does not repeat (handler `Locked` after first DoOn,
  Core:2988-2992).
- **Setup.** `DScriptHandler` (`Marker`, script `DScriptHandler`, DN
  `DScriptHandlerTOn=TurnOn;DScriptHandlerDebug=3`, link `ControlDevice` -> `DS_Base_sink`).
  `DS_Base_sink` (`Marker`, `DRelayTrap`, sink DN).
- **Showcase / variants.** `DScriptHandlerInitAlways=1` variant: the welcome repeats after every load
  (worth one manual try, not a station).
- **Verify.** monolog: exactly one `DScriptHandler` object (`list_obj_name` or bridge `dump`); sink
  Stage 1 line at start; no Squirrel error. Bridge: `eval ::DHandler != null`.
- **TODO.** DML order: is the handler's `BeginScript` before the other objects' (T-191)? Whether
  `DScriptHandlerTOn` works at all on the handler (DefOn is `BeginScript`; `Locked` is set after the
  first DoOn) - by reading yes.

### 5.1 `01-relay` - DRelayTrap

- **Purpose.** The workhorse: receive messages, relay others to targets. Replaces chains of stock
  `TrapRelay` / `TrapInverter`; adds message lists, stims, explicit targets.
- **Demo.** Button 1: the sink gets `TurnOn` (default chain). Button 2: the sink gets two messages
  (`+TurnOn+TurnOff`) and a second sink gets them too (`Target=+A+B`). Button 3: `TurnOn` is
  relayed as `TurnOff` (an inverter in one line).
- **Setup.** `trap` (default DN, `ControlDevice` -> `sink`); `trap2`
  (`DRelayTrapTOn=+TurnOn+TurnOff;DRelayTrapTarget=+&ControlDevice+&ScriptParams`, `ControlDevice`
  -> sink, `ScriptParams` -> sink2; links instead of names, see D-9); `trap3`
  (`DRelayTrapTOn=TurnOff;DRelayTrapTOff=TurnOn`, `ControlDevice` -> sink; the button sends only
  TurnOn, so the sink shows TurnOff). All `Debug=3`.
- **Showcase / variants.** Target priority (`OnTarget` > `OnTDest` > `Target` > `TDest` >
  `&ControlDevice`, Core:2496-2499) - one variant with both `Target` and a `ControlDevice` link, the
  link is ignored. `PostMessage=0` (immediate) vs default posted - not visibly different, skip. Stim
  form `[5]FireStim` needs a receptron target: P3 variant. `ToQVar` is in station 5.
- **Verify.** Sink Stage-1 lines with the expected message and sender id; for trap2 four lines.
- **TODO.** `[null]` handling in sinks (D-6).

### 5.2 `02-count` - Count, Capacitor, Falloff, ResetCount

- **Purpose.** Gate how often or after how many messages a trap acts: "door opens after 3 levers"
  (Capacitor), "trap fires only twice" (Count), "press quickly 3 times" (CapacitorFalloff).
- **Demo.** Three buttons, three traps, one sink each.
  A `Count=2`: 1st and 2nd press reach the sink, 3rd prints `Stage 4X`. B `Capacitor=3`: only every
  3rd press reaches the sink (3rd, 6th). C `Capacitor=3;CapacitorFalloff=2`: three presses within
  ~2 s fire; slow presses never do. Reset button: `ResetCount` to A -> A counts again.
- **Setup.** `trapA` `DRelayTrapCount=2;DRelayTrapDebug=3`; `trapB`
  `DRelayTrapCapacitor=3;DRelayTrapDebug=3`; `trapC`
  `DRelayTrapCapacitor=3;DRelayTrapCapacitorFalloff=2;DRelayTrapDebug=3`; `resetter`
  `DRelayTrapTOn=ResetCount`, `ControlDevice` -> `trapA`.
- **Showcase / variants.** `CountOnly=1` (count only On; Off passes) - variant on A with a second
  button sending TurnOff via `DRelayTrapTOn=TurnOff`. `OnCapacitor` with a general `Capacitor`:
  **not** worth a variant except as a documentation check - the general one makes `On/OffCapacitor`
  results ignored (Core:2309-2312; manual example disagrees, proposed row P-2).
- **Verify.** Stage 3X / 4A / 4X lines. **This is the T-37 live check:** the objects are created by
  the DML, not in the editor, so their Count/Capacitor slots come only from the T-37 path
  (`ConstructParameters(true)`, Core:1867-1902). If `Stage 4X` never appears, T-37 failed. Save/load
  after press 1 of A: the 2nd press still passes, the 3rd blocks (counter in `SetData`).
- **TODO.** Whether `script_reload` is needed after DML load to create slots (CLAUDE.md says it is
  the only way in the editor; T-37 says runtime objects get them at construction).

### 5.3 `03-timing` - Delay, Repeat, per-frame, ExclusiveDelay

- **Purpose.** Delayed and repeating actions: "close the door 5 s later", "pulse a light every
  second until switched off", per-frame updates (`3F`) for smooth effects.
- **Demo.** A `Delay=2`: press, 2 s later the sink prints. B `Delay=1;Repeat=3`: four prints, 1 s
  apart (`Repeat=N` runs N+1 times). C `Delay=1;Repeat=-1`: prints every second; press the "stop"
  button (sends TurnOff) - it stops, no TurnOff action (T-123). D `Delay=10F`: prints every 10th
  frame until TurnOff (fast scroll in monolog; Debug=3 floods the screen - use `Debug=1` here).
  E `Delay=3;ExclusiveDelay=1`: press twice within 3 s - only one print, 3 s after the 2nd press.
- **Setup.** One trap per letter, sinks shared (`ControlDevice` -> `DS_Timing_sink`). Start buttons
  send TurnOn; one stop button per repeating trap (`DS_Timing_stop`/`stopC2`/`stopD` ->
  `stopper`/`stopperC2`/`stopperD`, each `DRelayTrapTOn=TurnOff`, `ControlDevice` -> its own trap).
  One shared stopper would be wrong: a TurnOff reaching an *idle* `Delay`+`Repeat=-1` trap starts an
  infinite TurnOff repeat there (Delay and Repeat apply to both actions, Core:2390-2395). Found while
  writing the dstest smoke tests; a demo gotcha, not a defect.
- **Showcase / variants.** Off-started per-frame repeat (T-189): D with a variant that is started by
  TurnOff and stopped by TurnOn - include, it is a fixed bug. Count=1 + Repeat=-1 (T-123: the stop
  must not be swallowed) - include as variant C2 `Delay=1;Repeat=-1;Count=1`.
  `-1F` (every frame) - skip, same path as `1F`.
- **Verify.** Timestamps of sink lines in monolog (TODO: monolog has no timestamps - count with a
  stopwatch, or read `GetSimTime()` via the bridge before and after). After save/load during C and D
  the repeat continues (`CHANGES` §6.1, per-frame chain restart).
- **TODO.** `Delay=10F` unquoted: once it is a string, `DCheckString` keeps it (fails both number
  regexes, Core:1716-1720) for the frame parser (Core:2347). How the engine's `userparams()` parses an
  unquoted `10F` is not documented, and every repo example quotes it (`Delay="3F"`). The manifest holds
  the quoted form; the DML carries the unquoted one as a probe (Stage 5 shows which).

### 5.4 `04-cond` - Condition, ExclusiveMessage, FailChance

- **Purpose.** Make a trap depend on state: "only when the alarm QVar is set", "only if the player
  holds the key", block other messages while active; random failure for unreliable devices.
- **Demo.** A gate QVar `ds_cond_gate` is toggled by a lever-like button (`DTrapSetQVar`,
  `OnOperation=1`, `OffOperation=0`). Trap A `Condition=$ds_cond_gate`: the sink prints only while
  the gate is 1, else `Stage 2X`. Trap B `Condition=!$ds_cond_gate`: the inverse. Trap C
  `FailChance=50`: about half the presses print.
- **Setup.** `gate` (`DTrapSetQVar`, `DTrapSetQVarName=ds_cond_gate;DTrapSetQVarOnOperation=1;
  DTrapSetQVarOffOperation=0`); the gate button toggles via a `DRelayTrap` with
  `DRelayTrapTOn=TurnOn` / second button `TurnOff` (no toggling button archetype known).
- **Showcase / variants.** `Condition=$ds_cond_gate==1` (T-21 `==`) - variant; `||`/`&&` forms take a
  set on the left (`a||b` = any of b in a, Core:2193-2246) - they test set membership, not booleans:
  show one (`Condition=[source]||DS_Cond_start`, only presses from that button pass).
  `ExclusiveMessage` - variant on A. Empty condition (`Condition=`, T-196): **known-error check**:
  ERROR line at load, trap blocks. Not DML-safe? It is (`Condition=;`) - include in the DML as a
  separate trap `trapE`, marked as an expected-error object.
- **Verify.** Stage 2X lines; bridge `eval DScript.GetQVar("ds_cond_gate")`. FailChance: count over
  20 presses (statistical; dstest proves the exact rate).
- **TODO.** `$name` in a `Condition`: read with `DGetParamRaw` then `DCheckCondition` - by reading
  `$` resolves inside (`inventory/core.md` §2 Condition). Verify.

### 5.5 `05-qvar` - DTrapSetQVar, DTrigQVar, DTrapDeleteQVar, ToQVar

- **Purpose.** Quest variables as the glue between traps: counters, flags, objectives; DScript adds
  storage types beyond engine integers (float/string/table, mission or campaign).
- **Demo.** "Three switches": each press adds 1 to `ds_qvar_count` (`OnOperation=VAL+1`). A
  `DTrigQVar` watches it; at 3 it relays `TurnOn` to the sink (one print, not on 4, 5...). Reset
  button deletes the QVar (`DTrapDeleteQVar`) - the trigger relays `TurnOff` (condition now false).
  A fourth button stores a float (`Type=-1`, `OnOperation=VAL+0.5`) into `ds_qvar_float`.
- **Setup.** `adder` (`DTrapSetQVarName=ds_qvar_count;DTrapSetQVarOnOperation=VAL+1`), `watch`
  (`DTrigQVarName=ds_qvar_count;DTrigQVarCondition=_$ds_qvar_count_ >= 3`, `ControlDevice` -> sink;
  condition not DML-safe: `>` and spaces). Underscores in the QVar name are fine: an operand ends
  at the next `_` not followed by a letter or digit (Core:741-747, dstest `dstest_qa`), `deleter` (`DTrapDeleteQVarName=ds_qvar_count`), `floater`
  (`DTrapSetQVarName=ds_qvar_float;DTrapSetQVarType=-1;DTrapSetQVarOnOperation=VAL+0.5`).
- **Showcase / variants.** `AllowRepeats=1` on a second watcher = the QVar display helper (§3.3).
  `ToQVar` on a relay (stores the sender id) - variant, but it is stale for `DStdButton` presses
  (P-1) - use a relay fed by another relay. Integer-stays-integer rule (T-187: a float written onto an
  existing integer QVar is rounded with a WARNING) - variant `floater2` writing `VAL+0.5` into
  `ds_qvar_count`: **behaviour-change check**.
- **Verify.** Bridge `eval DScript.GetQVar("ds_qvar_count")` after each press; `Quest.Get` for the
  engine view; TurnOn sink line exactly once at 3. The first evaluation always fires (Core:3501), but
  `DTrigQVar` evaluates only on a QVar change, not at BeginScript (Core:3529-3557): the first TurnOff
  comes with the first press (count 1), not at mission start (corrected after the dstest smoke run).
  After delete: a TurnOff print only if the engine's `Quest.Delete` sends `QuestChange` - VERIFY
  (P-33). Save/load keeps the count.
- **TODO.** `VAL+1` contains `+`: is `+` safe in DML? By D-3 assumed yes. `DTrigQVar` `Type` default
  0 (engine mission QVar) - subscription to a `Type=-1` QVar goes through `DScript.Quest`
  (Core:3399-3457), verify with the float variant.

### 5.6 `06-copies` - Copies

- **Purpose.** Several independent parameter sets on one object (`Copies=N` -> `X2...`, `XN`), e.g.
  one marker that relays immediately to A and after 3 s to B.
- **Demo.** One trap, one press, two sink prints: copy 1 at once to sink 1, copy 2 after 2 s to sink 2
  with a different message. Second trap: copy 2 has `Count=1`, copy 1 unlimited - the second press
  reaches only sink 1.
- **Setup.** `trap` `DRelayTrapCopies=2;DRelayTrapDebug=3;DRelayTrap2Target=&ScriptParams;
  DRelayTrap2TOn=TurnOff;DRelayTrap2Delay=2;DRelayTrap2Debug=3`; links `ControlDevice` -> sink (copy 1
  default target), `ScriptParams` -> sink2. `trapCount`: the same with `DRelayTrap2Count=1` instead of
  the delay.
- **Showcase / variants.** `ExclusiveMessage` on copy 2 does not silence copy 1 (T-121) - variant.
  Copies > 9 (T-92) - skip (partial, no use case). `DTrigQVar` copies with different names (T-195) -
  in station 5 as a variant.
- **Verify.** Stage prints under `DRelayTrap2` name; sink2 line 2 s after sink1.

### 5.7 `07-pingback` - `/` ping-back operator (release blocker T-186)

- **Purpose.** Ask a set of objects whether they want to be targets: each gets `DPingBack`; a
  DScript object can refuse (`OnDPingBack=[null]`) or answer with other objects (`OnDPingBack=\set`);
  objects without a DScript stay in. A mapper lets the objects decide ("every lamp that is not
  broken") instead of maintaining link lists. Semantics (Core:1394-1441, 2038-2084): a reply of
  `null` (no DScript) or truthy keeps the object, `Reply(FALSE)` drops it.
- **Demo.** The trap pings its `ScriptParams` set: p1 (DScript sink, default reply - stays, prints),
  p2 (DScript sink with `OnDPingBack=[null]` - refuses, silent), p3 (a stock light, no DScript - stays,
  the light turns on). **p3 lighting up is the visible T-186 check**: if `SendMessage` returned 0
  instead of null for a non-replying object, p3 would drop out. Second trap: the `\` reply variant
  from `CHANGES` §12.8: P with `OnDPingBack=\&ControlDevice` -> B: B prints, P gets no TurnOn.
- **Setup.** `07-pingback.json`: trap `DRelayTrapTarget=//&ScriptParams;DRelayTrapDebug=3`
  (Debug dumps the resolved target set via `DTestTrap.DumpTable` when `DScript_ModdingTools.nut` is
  loaded). Not DML-safe (`//`, `\`): objects from DML, Design Notes by bridge.
- **Engine evals (the release check).** `d.call("eval", "typeof SendMessage(<id>, \"DPingBack\")")`
  on (a) a Marker with no scripts and (b) an object whose only script is a non-replying stock script.
  **Pass:** both `null`. **Fail:** `integer` -> revert per §12.8.
- **Verify.** Target dump p1 + p3; p1 prints, p2 silent, light on. Bridge evals as above.
- **TODO.** Which stock script on (b): `TrapRelay`? (needs `gen.osm` loaded - the Startpack has it).
  Torch name for p3 (`tools/mis_info.py --all`).

### 5.8 `08-operators` - target operators

- **Purpose.** Address objects without links: by name, archetype (`*` direct, `@` all descendants),
  nearest (`^`), random (`?`), within a radius or box (`{`), rendered (`}`), linked nets
  (`&`, `&-`, `&<`, `]`), unions (`+`, `+-`), plus value operators (`[random]`, `<x,y,z>`, `->Prop`).
- **Demo.** A row of five `DS_Target` markers (demo archetype, D-4) at different distances; each runs
  a sink. One trap per operator, each start button prints which targets got the message:
  `@DS_Target` (all 5), `^DS_Target` (nearest to the trap), `?@DS_Target` (one random),
  `{<6:@DS_Target` (the ones within 6 units), `+@DS_Target+-&ScriptParams` (all but #3, linked),
  `+&-ScriptParams+-[me]` (a chain tgt1 -> tgt2 -> tgt3 walked).
- **Setup.** `DS_Ops_tgt1..5` (archetype `DS_Target` = Marker child with `DRelayTrap` sink script in
  the gamesys DML); `trapAll` `DRelayTrapTarget=@DS_Target`, `trapNear` `DRelayTrapTarget=^DS_Target`,
  `trapRand` `DRelayTrapTarget=?@DS_Target`, `trapRadius` `DRelayTrapTarget={<6:@DS_Target` (not
  DML-safe), `trapMinus` `DRelayTrapTarget=+@DS_Target+-&ScriptParams` (link -> tgt3; a plain name in `+-`
  stays a string and never matches the ids from `@`, Core:1209-1211/1583 - names-probe variant only),
  `trapChain`
  `DRelayTrapTarget=+&-ScriptParams+-[me]` with `ScriptParams` links trapChain -> tgt1 -> tgt2 -> tgt3.
  **Hazard:** `&-` and `&<` include the anchor (Core:1301), so a relay targeting `&-Flavor` sends its
  own `TOn` to itself and loops forever when `TOn` is in its `On` set; `+-[me]` removes it. Worth a
  line in the manual (proposed row P-4). `*DS_Target` (trapDirect) next to `@DS_Target`.
- **Showcase / variants.** `[random]1,3` as a `Delay` value (random delay); `<0,0,5>` only matters
  for vector params (teleport station). `}` rendered-only needs a visible object: P3. `\xA7` bin
  tables: skip (needs a bin table first; dstest covers it). `$a$b` difficulty: in station 12.
- **Verify.** Sink lines per target. Positions matter for `^` and `{` - TODO(positions).
- **TODO.** `@DS_Target` needs the gamesys DML loaded (`dark.gam.dml` next to the mission); in DromEd
  `apply_dbmods 1`.

### 5.9 `09-expr` - `_` expressions, MissionConstants

- **Purpose.** Compute values and conditions: `Condition=_$a_ + $b_ > 3`, message counts, random
  maths. Expressions see `VAL`, `self`, QVars and helper names (`POS`, `ARCH`, `QVAR`, `CONTAINED`...,
  Core:584-736).
- **Demo.** `DTrapSetQVar` with `OnOperation=VAL*2+1` (1, 3, 7, 15 on successive presses), and a relay
  with `Condition=_$ds_expr_v_>5` that only passes from the 3rd press on.
- **Setup.** manifest only (spaces/`>`).
- **Engine eval (T-202).** `d.call("eval", "DScript.CheckAndCompileExpression(::DHandler,
  \"_[|@Marker|]_.len()\")")` -> pass: integer.
- **Verify.** QVar values via bridge; Stage 2X before press 3.

### 5.10 `10-dhub` - DHub

- **Purpose.** One object with a different relay per incoming message (`DHub<Msg>="TOn=..;Delay=.."`),
  replacing a cluster of relays.
- **Demo.** Hub gets TurnOn from button 1 and TurnOff from button 2. Entry `TurnOn`: relay TurnOn to
  sink at once; `TurnOn2`: TurnOff to sink2 after 2 s; `TurnOff`: `"=="` (all defaults). A third
  button sends `StopRepeat`.
- **Setup.** Reuse `CHANGES_AND_VERIFICATION.md` §15 exactly; manifest only (quoted entries with
  `;` and `=`). `DHubTurnOn="TOn=TurnOn;Target=DS_Hub_sink"`, `DHubTurnOn2="TOn=TurnOff;Target=DS_Hub_sink2;Delay=2"`,
  `DHubTurnOff="=="`.
- **Showcase / variants.** Global default `DHubDelay=1` overridden per entry; known limits
  (KNOWN_ISSUES: no `DHubCopies`, `DelayMax` T-210) are not demoed. The by-reading claim that a
  global `DHubOnTarget` beats an entry's `Target` (`inventory/core.md` §6) - one variant, proposed
  row P-3 if confirmed.
- **Verify.** As §15. T-40 sign-off.

### 5.11 `11-trigger` - DHitScanTrap and the T-namespace

- **Purpose.** A raycast sensor ("laser tripwire", "is the player looking at X") and the DTrigger
  T-namespace: trigger-side `TCount`/`TDelay`/`TCapacitor` separate from the receive side.
- **Demo.** A beam between `DS_Trip_trap` and `DS_Trip_end` across a doorway; the trap rescans every
  0.5 s (`Delay=0.5;Repeat=-1`). Walk through: the sink prints TurnOn, but only once
  (`TCount=1`), and 1 s late (`TDelay=1`).
- **Setup.** `DHitScanTrapTo=DS_Trip_end;DHitScanTrapDelay=0.5;DHitScanTrapRepeat=-1;
  DHitScanTrapTriggers=[player];DHitScanTrapTCount=1;DHitScanTrapTDelay=1;DHitScanTrapDebug=3`.
  Note: a bare `DTrigger` ignores T-params (`inventory/core.md` §4) - the T-namespace is shown here.
  `From=[player]`, not `player` (`inventory/general.md` DHitScanTrap caveat).
- **Verify.** Stage prints under `DHitScanTrapT`; sink line once. Reset (`ResetCount`) re-arms
  `TCount` (Core:2558).
- **TODO.** Whether the player is hit as an object (result 3/4) so `Triggers=[player]` matches;
  placement of the two markers at chest height.

---

## 6. Demos, scripts (P2/P3)

Drafted from the inventories (subagents, then reviewed); plan prose only, no manifests yet.

Common to 12-19: every archetype other than `Marker` is unverified; nothing ran in DromEd. Start =
button `DS_<St>_start` (`ControlDevice` -> trap) or bridge `d.call("msg", <trap>, "TurnOn")` (D-5).
Sink `DS_<St>_sink` as D-6. Only `DObjectPanTo` and `DRenameItem` relay; for the other classes the
proof is the trap's own stage print plus a state eval, so where a sink is linked it hangs on the
button and only proves the press. "bridge only" = Design Note is not DML-safe (D-3).

### 6.12 `12-file` - `>` file operator

- **Purpose.** Keep tunable or translatable values (message names, numbers, names) in a text
  resource instead of every Design Note.
- **Demo.** Three presses, three traps; the sink shows the message name each one read from a file or
  an object name.
- **Setup.** Own asset `strings/dsdemo.str` (ASCII), one `key:"value"` line each: `Msg:"TurnOn"`,
  `Msg0:"TurnOn"`, `Msg1:"TurnOff"`, `Msg2:"TurnOn"`. `Marker` traps, `ControlDevice` -> `sink`, all
  bridge only: `trapA` `DRelayTrapTOn=>strings>dsdemo.str>Msg;DRelayTrapDebug=3`; `trapB`
  `DRelayTrapTOn=>strings>dsdemo.str>Msg$;DRelayTrapDebug=3` (`$` = difficulty digit); `trapC`
  `DRelayTrapTOn=>[me]>objnames;DRelayTrapDebug=3`, with property `GameName` = `:"FromName"`.
- **Showcase / variants.** `Msg$ds_file_n$` with engine QVar `ds_file_n=1` (T-184, engine QVars
  only). `DebugDifficulty=1` also switches `trapB` but has no station prefix: clear it afterwards.
  Missing file: `DRelayTrapTOn=>>nosuchfile.txt>Msg` (T-67, non-`.str` route). `>>objnames` prints
  the format ERROR (T-117). Plain-text files need the `install_path` directory: skip.
- **Verify.** Sink receives `TurnOn` (A), by difficulty (B), `FromName` (C). Missing file: no
  message, no script error. Recipes: CHANGES 3.9, 13.3. T-141 is not reachable here (`.str` returns
  before the file is opened; dstest covers it).
- **TODO.** TODO(DromEd: `GetString` finds `strings/dsdemo.str` with path `strings`, also inside an
  FM); TODO(`Data.GetObjString` reads a `GameName` set on a Marker); TODO(what a missing `.str` key,
  returned as `""`, does when sent).

### 6.13 `13-debug` - Debug bits, DSpy, in-game log

- **Purpose.** Answer "why did my trap not fire" and "what does this object receive".
- **Demo.** One press: the on-screen log shows the stage lines of `trap` and the full message dump of
  `spy`.
- **Setup.** Button `ControlDevice` -> `trap` and `spy`. `trap` (`DRelayTrap`,
  `DRelayTrapDebug=3;DRelayTrapDelay=1`, -> `sink`). `spy` (`Marker`, script `DSpy`,
  `DSpyIgnore=0;DSpyMode=3`). All DML-safe. `DSpy` overrides `OnMessage`: `DSpyOn`/`Count`/`Debug`
  do nothing; it needs no start of its own.
- **Showcase / variants.** `Debug=7` (4 = hide the delayed `Timer` print); `Debug=10` in the game exe
  (`Thief2.log`); `Copies=2` with `Debug` set only on the base prints base lines only (CHANGES 3.16,
  T-142). `kUseIngameLog="20/-200"` in `DSConfigMyFM.nut` (CHANGES 11.2, T-52). `Debug=16` raises
  script errors: not worth a station.
- **Verify.** Stage 1, 2, 5B then 6 for `trap`; `spy` header "Message received: TurnOn" with data lines
  in monolog. `spy` shows no `Timer`, `BeginScript` or `DPingBack` (inherited handlers, P-15).
- **TODO.** TODO(DromEd: data lines go to monolog only, so is the overlay tail enough to read them);
  TODO(overlay behaviour if the log file does not exist).

### 6.14 `14-hud` - DHudObject, DHudCompass

- **Purpose.** A 3D item held in view: map, watch, scroll, working compass.
- **Demo.** Button 1 shows the item in front of the camera; press again, it is gone. Button 2 does the
  same with a compass that keeps a world heading while the player turns.
- **Setup.** `item` (object with an asymmetric model, TODO(model name)). `trap` (`Marker`,
  `DHudObject`, `DHudObjectOn=TurnOn;DHudObject=DS_HUD_item;DHudObjectMaxSize=0.25;DHudObjectDebug=3`).
  `trap2` (`Marker`, `DHudCompass`, same keys with the `DHudCompass` prefix). DML-safe. Prototype:
  `demos/dsdemo.mis.dml`. Do NOT set `...Off` to the same message as `...On`: both run on one message,
  so the object is created and destroyed at once (P-16).
- **Showcase / variants.** `DHudObjectSpin=2` with and without `DHudObjectExactRotation=1` (T-166).
  Vector `Rotation`/`Position` are bridge only. T-162: compass while leaning, default mode is expected
  possibly wrong (may counter-roll), exact should stay level. Frobbed inventory item (default
  `FrobInvEnd`): worth it once an item archetype is known. No `Copies` variant (P-12).
- **Verify.** Look up/down and turn: `DHudObject` stays fixed on screen (T-160, T-164), compass stays
  level and north. A/B recipe: `HUD_ROTATION.md` steps A-E, H with the `...On` caveat above; CHANGES
  10.2, 10.3. Save/load with the object shown (`HUD_ROTATION.md` G).
- **TODO.** TODO(DromEd: is an object NAME accepted for `DHudObject=`; else use the id). Nothing to
  check for T-39 (needs SFX not shipped).

### 6.15 `15-face` - DObjectFaceTarget, DObjectPanTo

- **Purpose.** Turrets, statues, searchlights: snap to look at something, or swivel there over time.
- **Demo.** Button 1: `statue` snaps to face the player. Button 2: `turret` pans to the player and the
  sink reports when it arrives.
- **Setup.** `statue`, `turret`: visible objects with a clear front (TODO(archetype)). `trap`
  (`Marker`, `DObjectFaceTargetViewer=DS_Face_statue;DObjectFaceTargetTarget=[player];DObjectFaceTargetDebug=3`).
  `trap2` (`Marker`, `DObjectPanToViewer=DS_Face_turret;DObjectPanToTarget=[player];DObjectPanToSpeed=3;DObjectPanToInterval=2;DObjectPanToTOff=TurnOn;DObjectPanToDebug=3`,
  `ControlDevice` -> `sink`). DML-safe. `Interval=2` is frames (needs the handler).
- **Showcase / variants.** `Offset=<0,0,-90` (bridge only, like all vector offsets) for a model whose front is +y; `ExactRotation=1`
  (`HUD_ROTATION.md` F). Float `Interval=0.1` with quicksave mid-pan (CHANGES 10.1, T-35).
  T-165 expected wrong: `DObjectPanToOffset=<0,0,270` pans the long way. `AutoOff=0` tracks until
  TurnOff. T-212 per-frame `TDelay=1F`: reuse CHANGES 10.1. `TSingleOff` sends the `TOn`
  message, not an Off one (P-13): do not use it as "done".
- **Verify.** `eval Object.Facing(Object.Named("DS_Face_statue"))` changes; move and press again. Pan:
  visible motion, then one sink `TurnOn`.
- **TODO.** TODO(DromEd: which objects accept the facing write; a Marker without physics may not).

### 6.16 `16-teleport` - DTeleportPlayerTrap, DTrapTeleporter, DPortal

- **Purpose.** Move the player, objects or AIs on a signal; invisible portals for looping corridors.
- **Demo.** Button 1 moves the player onto a marker. Button 2 pulls a target to another spot. Walking
  into the portal volume shifts the player seamlessly.
- **Setup.** `trap` (`Marker`, `DTeleportPlayerTrap`, `DTeleportPlayerTrapDebug=3`; no offset = player
  goes to the trap). `trap2` (`Marker`, `DTrapTeleporter`,
  `DTrapTeleporterTarget=DS_TP_tgt1;DTrapTeleporterDebug=3`); `tgt1` `Marker` (bridge check; swap in a visible crate to see it move). Always set `Target`:
  the default is `&ControlDevice`, so never link the trap to a sink. `portal` (object with an
  enter/exit physics volume, TODO(archetype and setup), script `DPortal`, `DPortalDebug=3`, link
  `ScriptParams` -> `portalDest` `Marker`). DML-safe. `DPortal` exception to D-5: physics only, a
  `TurnOn` has no `transObj` (P-10).
- **Showcase / variants.** Relative jump `DTpX=8` or `DTpZ=4` on `trap` (literal keys; the `XYZ`
  vector form is bridge only). `DTeleportStatic=0` in the `trap2` note with a visible crate as target: it falls (literal key, T-100).
  AI with patrol: needs an AI, P3.
- **Verify.** `eval Object.Position(Object.Named("DS_TP_tgt1"))` equals the trap position; player
  position likewise. Portal: offset = destination minus portal, facing kept. CHANGES 10.5.
- **TODO.** TODO(DromEd: do raw `DTpX`/`DTpZ` arrive as numbers); TODO(portal physics properties); TODO(positions: `trap`, `trap2`, `portalDest` in open room
  space, not behind the wall line; `DTpX=8` must end inside the room).

### 6.17 `17-objmod` - DCopyPropertyTrap, DAddScript, DCompileTrap

- **Purpose.** Change objects at run time: copy properties from a template, give behaviour to an
  object, run a one-line snippet.
- **Demo.** Button 1: two targets take the template's scale. Button 2 adds a script to a dead relay;
  button 3 then makes it relay to the sink. Button 4 prints a number on screen.
- **Setup.** `src`, `tgt1`, `tgt2` (`Marker`; set `Scale` `<2,2,2>` on `src`). `trap` (`Marker`,
  `DCopyPropertyTrapProperty=Scale;DCopyPropertyTrapSource=DS_Mod_src;DCopyPropertyTrapDebug=3`, links
  `ScriptParams` -> `tgt1`, `tgt2`). `addtgt` (`Marker`, no script, DN `DRelayTrapDebug=3`,
  `ControlDevice` -> `sink`). `adder` (`Marker`, `DAddScript`,
  `DAddScriptScript=DRelayTrap;DAddScriptTarget=DS_Mod_addtgt;DAddScriptDebug=3`). Those are DML-safe.
  `compile` (`Marker`, `DCompileTrap`, bridge only:
  `DCompileTrapCode=DarkUI.TextMessage(self.tostring());DCompileTrapDebug=3`).
- **Showcase / variants.** Visible version with `RenderAlpha` on objects (`+RenderAlpha+Scale`, CHANGES
  3.15). Missing `Property` prints a diagnostic (CHANGES 9.4). TurnOff to `adder` clears slot 4. Occupied
  slot 4 refuses with a message (T-228). Count on the added script (CHANGES 4.1, T-37). Archetype
  `Script 3` clause (T-47): reuse CHANGES 9.4, needs a gamesys archetype.
- **Verify.** `eval Property.Get(Object.Named("DS_Mod_tgt1"), "Scale")`. `msg addtgt TurnOn`: nothing
  before the add, sink line after. Compile: screen shows the trap's object id.
- **TODO.** TODO(DromEd: does a `Scripts` write at run time start the script); TODO(is `self` resolved
  in compiled code); TODO(the T-47 row, CHANGES 9.4 and the code describe the slot check differently).

### 6.18 `18-rename` - DRenameItem

- **Purpose.** Relabel a quest item; a bomb whose name counts down and fires a trap at zero.
- **Demo.** Pick up the item, press start: its name reads "Bomb 0:30", ticks down, at zero the sink
  gets `TurnOn` and the old name returns.
- **Setup.** `item` (inventory junk item, TODO(archetype)) carries the script itself:
  `DRenameItemNewName=Bomb;DRenameItemAppend=[Timer]30;DRenameItemTOff=TurnOn;DRenameItemDebug=3`,
  `ControlDevice` -> `sink`; button `ControlDevice` -> `item`. DML-safe. Do not point `DRenameItem=` at
  another object by name: the first tick would fail (P-17). A `Marker` works as `item` for the bridge run.
- **Showcase / variants.** TurnOff stops and restores. `DRenameItemNoRestart=2` never restarts.
  `[Timer]#90` (bridge only) for a longer fuse. Copy countdown (T-91): reuse CHANGES 12.3. Static
  rename without `[Timer]`: same path, not worth a station.
- **Verify.** `eval Property.Get(Object.Named("DS_Bomb_item"), "GameName")` at start, mid-way, after;
  one sink `TurnOn` after about 30 s. CHANGES 10.4. Save/load mid-countdown.
- **TODO.** TODO(DromEd: does the inventory label refresh while the item is selected). The first label
  uses an unpadded seconds format (`0:5` style below 10 s) until the first tick.

### 6.19 `19-drunk` - DDrunkPlayerTrap

- **Purpose.** Tavern drink, poison gas, concussion.
- **Demo.** Press: camera sways and movement slows, fades in, fades out after 20 s.
- **Setup.** `trap` (`Marker`,
  `DDrunkPlayerTrapLength=20;DDrunkPlayerTrapFadeIn=3;DDrunkPlayerTrapFadeOut=5;DDrunkPlayerTrapDebug=3`,
  DML-safe). `reset` button -> `resetter` (`DRelayTrap`, `DRelayTrapTOn=TurnOff`) -> `trap`. No
  `Delay`/`Repeat` on the trap (P-14). Put it away from ledges: it pushes the player.
- **Showcase / variants.** `Mode=1` (camera only), `Mode=2` (push only), `Strength=2`. Several traps
  or `Copies` share one speed control and timer: not demoed.
- **Verify.** Stage 2 and 5 lines; visible effect; normal speed afterwards. CHANGES 10.5 and the
  section "Script defects outside the core" (T-170; the SS2 half needs SS2, Thief 2 only checks no
  regression). Quicksave while drunk, load, effect still ends.
- **TODO.** TODO(DromEd: TurnOff while sober calls `KillTimer(null)`; error or not).

### 6.20 `20-inventory` - 3D inventory (DInventoryMaster, DSubInventory, DUseInventoryMaster)

- **Purpose.** Spread carried items as objects in the world instead of cycling a long list: a bag
  shows everything, a key ring shows only keys. Thief only (the classes do not exist in SS2).
- **Demo.** Take the bag, pouch and keys from the floor. Selecting the bag fans the items out in
  front of the player; frobbing a floating dummy selects the real item; deselect or walking more
  than 3 units closes it. The pouch shows only the keys.
- **Setup.** Archetypes unverified; clone frobable items from the Startpack blue rooms. `bag`
  `DInventoryMaster`, `DInventoryMasterAnchorModel=1;DInventoryMasterAnchorScale=<0.25,0.25,0.25;DInventoryMasterDebug=3`
  (`<` not DML-safe: bridge). `pouch` `DSubInventory`, `DSubInventoryName=Keys;DSubInventoryAnchorModel=1;DSubInventoryDebug=3`.
  `key1`, `key2` `DUseInventoryMaster`, `DUseSubInventory=Keys`; 2 arrows and 1 junk stack.
  Triggers (D-5 exception): pick up, then select (`InvSelect`/`InvFocus`/`FrobInvEnd`); bridge
  `msg DInventoryMaster FrobInvEnd`, not `DS_Inv_bag`: the constructor renames the master (SFX:755,
  the pouch is not renamed). Startpack starting inventory also shows in the bag, TODO(what it holds).
- **Showcase / variants.** `DUseSubInventory=auto` with no matching sub falls back to the master
  (CHANGES 10.4). `kDInvMasterExtraInfo` 0..4 changes the labels (config, not per object).
  `RemoveIfEmpty` is dead (T-75): not shown. No sink: these classes relay nothing.
- **Verify.** Stage prints; stack-count label draws (CHANGES 11.1); no duplicate dummies on refocus
  and registration order (CHANGES 10.4); one pick-up/drop round with no `ECONTAIN`/`eContainType`
  error (CHANGES "T-216 CONTAINED()"). `DUseInventoryMaster` is DBasics: no stage prints.
- **TODO.** TODO(archetypes), TODO(DromEd: several masters in one mission; does the bag stay on the
  player for later stations?). Without any master, `DUseInventoryMaster` errors (SFX:1039).

### 6.21 `21-stack` - stack counts and loot (DStackToQVar, DModelByCount, LootSounds)

- **Purpose.** `DStackToQVar`: "has 3 potions" objectives and conditions. `DModelByCount`: a pile
  that looks bigger when you hold more. `LootSounds`: loot pickup sound and "name / total".
- **Demo.** Pick up potions one by one: the sink fires when the QVar passes 0 and on each change.
  Pick up arrows: the inventory model changes with the count. Pick up gold: sound and total.
- **Setup.** `potion1..3` (stackable, unverified archetype) `DStackToQVar`,
  `DStackToQVarOn=+Contained+Create+Combine+Test;DStackToQVarVar=ds_stack_n;DStackToQVarDebug=3`. `watch` `DTrigQVar`,
  `DTrigQVarName=ds_stack_n;DTrigQVarCondition=_$ds_stack_n_>0;DTrigQVarAllowRepeats=1;DTrigQVarDebug=3`
  (`>`: bridge only), `ControlDevice` -> `DS_Stack_sink`. `arrow1..6` `DModelByCount`, no DN,
  `DModelByCountDebug=3`, Tweq->Models `Model 0..5` filled. `gold1`, `gold2` (IsLoot) script `LootSounds`, no DN.
  Triggers (D-5 exception): pick up (`Contained`); bridge `script_test` (the `+Test` entry).
- **Showcase / variants.** `DStackToQVarCopies=2;DStackToQVar2Var=ds_stack_m` (T-48). `Var` unset
  uses the `TrapQVar` property. `LootSoundsTreasure` / `LootSoundsItem` change the schema.
- **Verify.** `eval DScript.GetQVar("ds_stack_n")` equals the stack. `Contained` is the first entry
  of the default `+` list, so it doubles as T-29 (CHANGES 3.15). Models: T-18 (CHANGES 9.6).
  Expected: `DModelByCount` writes NO QVar (P-24).
- **TODO.** TODO(archetypes). `LootSounds` shares its name with the stock `gen.osm` script: replace
  it on the archetype, and TODO(DromEd: which one binds).

### 6.22 `22-watch` - DWatchMe, SafeDevice

- **Purpose.** `DWatchMe`: make chosen AIs perform a watch response at an object ("guard notices
  the dark torch") without hand-made `AIWatchObj` links. `SafeDevice`: a lever that cannot be
  frobbed again until its animation has finished.
- **Demo.** Button: the guard gets a watch link and reacts when near; second button removes it.
  Lever: frob twice quickly, the second frob is refused until the joint stops.
- **Setup.** `trap` (object with AI->Utility->Watch links default filled in, unverified)
  `DWatchMe`, `DWatchMeOn=TurnOn;DWatchMeOff=TurnOff;DWatchMeTarget=DS_Watch_ai1;DWatchMeDebug=3`.
  `ai1` human AI (unverified archetype). `lever` (joints tweq, unverified) script `SafeDevice` next
  to its lever script, no DN. Set `Target`: the default `@human` would hit every station (D-4).
- **Showcase / variants.** Default `On` is `BeginScript` (no button needed) - one sentence, not a
  second object. `DWatchMeOff=[null]` keeps links on TurnOff. Off removes ALL `AIWatchObj` links to
  the object, also hand-made ones. No sink: neither script relays.
- **Verify.** `eval Link.AnyExist("AIWatchObj", Object.Named("DS_Watch_ai1"), Object.Named("DS_Watch_trap"))`
  true after On, false after Off. `eval Object.HasMetaProperty(Object.Named("DS_Watch_lever"), "FrobInert")`
  true during the animation, false after; an unrelated tweq must not unlock it (CHANGES 9.1).
- **TODO.** TODO(archetype with a usable watch response; AI needs AIPATH, present in Startpack).
  `SafeDevice` without a completing joints tweq stays inert for good.

### 6.23 `23-undercover` - DImUndercover, DNotSuspAI, DGoMissing, T2 weapons

- **Purpose.** Disguise: chosen AIs partly ignore the player until something breaks it.
  `DGoMissing`: stolen loot leaves a suspicious marker. Thief 2 is the target.
- **Demo.** Frob the disguise item while the guards are calm, then walk past: they partly ignore
  the player (no effect on an AI at alertness 2+, G:619). Hit or alarm one: it is normal again.
  Frob the item again: all restored. Steal the loot: expected script error (T-217).
- **Setup.** `item` (frobable junk, unverified) `DImUndercover`,
  `DImUndercoverMode=9;DImUndercoverTarget=+DS_Spy_ai1+DS_Spy_ai2;DImUndercoverDebug=3`.
  `ai1`, `ai2` human AIs with `Scripts` slot "Script 3" free (`DNotSuspAI` is added by the item).
  `loot` script `DGoMissing`, no DN. Include `DT2UndercoverWeapons.nut` in `sq_scripts/`.
  Triggers (D-5 exception): `FrobInvEnd`, bridge `msg DS_Spy_item FrobInvEnd` (toggles);
  `DGoMissing`: frob it (`FrobWorldEnd`). Startpack starting inventory may hold weapons, TODO(which).
- **Showcase / variants.** `Mode=1` / `2` / `4` one effect each (T-41, CHANGES 9.5 "Undercover
  suite"). `DImUndercoverUseMetas=1;DImUndercoverMode=3` (T-42; no watchdog is added then).
  Gamesys metaproperties, spec only, placeholder, fixed names (G:499, 665-691, 707):
  `M-DUndercover1` = AI_Hearing reduced; `2` = AI_Vision/AI_VisDesc reduced; `4` = AI_InvKnd 1;
  `8` = AI_Team 0 + script `DNotSuspAI` (also the slot-busy fallback); `16`, `32` = mapper-defined;
  `M-DUndercoverPlayer` = player-side properties. TODO(author in `dark.gam.dml`).
- **Verify.** `eval Property.Possessed(::PlayerID,"SelfLit")` true when on, false when off. Toggle off
  without hang (T-31). Damage an AI: no exception (T-16). For P-26 put `DNotSuspAIDebug=3` on the AI
  and read the "Culprit for..." line (Core:1223): the hit also raises alertness, which ends the
  disguise anyway (G:476). Drawing a weapon breaks it. `DGoMissing`: monolog error on `Object.EndContact`, no timer (T-217); no error
  means the engine has it: close T-217.
- **TODO.** TODO(archetypes). TODO(DromEd: does the team restore, i.e. is `OldTeam` saved before 0).

### 6.24 `24-ray` - DRay

- **Purpose.** Stretch a particle effect between two objects: lasers, lightning, chains, a beam
  that shows which lever drives which door.
- **Demo.** Button: a beam appears between two markers; second button: it is gone. Press On twice:
  still one beam.
- **Setup.** `trap` (`Marker`) `DRay`,
  `DRayOn=TurnOn;DRayOff=TurnOff;DRayTo=&ControlDevice;DRaySFX=DS_Beam;DRayScaling=1;DRayDebug=3`,
  `ControlDevice` -> `tgt1` (`Marker`, 6-8 units away). `DS_Beam`: SFX archetype with Particle
  Launch Info, gamesys DML (unverified; stock `ParticleBeam` is inactive). Gravity X = 0.
- **Showcase / variants.** Use `&ControlDevice`, ids or `[me]`, not a name string (P-22). Two
  targets: `DRayTo=&ControlDevice` with a second link (check the start point, P-23).
  `Scaling=0` particle count never changes (T-51): not demoed. `DRayAttach` not implemented (T-73).
- **Verify.** TurnOn: one new effect object and a `ScriptParams` link `DRay+...` (`eval` or link
  view). Second TurnOn adds none. TurnOff: effect and link gone. Beam ends at `tgt1` (the
  `Max time` field name, T-50). Recipe: CHANGES 10.1. Endpoints are a snapshot: moving them needs
  another TurnOn.
- **TODO.** TODO(DS_Beam properties). TODO(positions not coincident: d = 0 divides by zero).

### 6.25 `25-director` - DDirector camera ride

- **Purpose.** Intro fly-through or "look, the gate opened" cutaway: the camera rides a TPath and
  waypoints send messages.
- **Demo.** Button: view detaches, rides `pt1`-`pt3` looking at a statue; reaching `pt2` (waypoint
  1) the sink prints TurnOn, leaving it TurnOff; the player is returned at the end marker.
- **Setup.** `trap` = moving terrain / elevator (unverified) `DDirector`,
  `DDirectorFixedTime=0;DDirectorPanSpeed=3;DDirectorPlayerEndPos=DS_Cam_end;OnReachedWaypoint1Target=DS_Cam_sink;OnLeavingWaypoint1Target=DS_Cam_sink;DDirectorDebug=3`.
  Links: `TPathInit` trap -> `pt1`; `TPath` `pt1`->`pt2`->`pt3` with `Speed`; `ScriptParams` `pt2`
  -> `tgt1`, data `2`. `DS_Cam_end` `Marker`, `sink` (D-6). Waypoints count from 0 (`pt1`); the
  last point ends the ride and sends no Leaving (SFX:1816). `FixedTime=0` is required: in the
  default mode the pan timer overwrites the waypoint index (P-20).
- **Showcase / variants.** `DDirectorFreelook=1` (look around, no panning). `DDirectorAllowCancel=2`
  (detach ends the ride, sends `Canceled`). `OnReachedWaypoint1TDelay=1F` (T-211, CHANGES 10.1).
  `CycleMode` not worth it. TurnOff is ignored by design (`DefOff=null`).
- **Verify.** Ride reaches `pt3`, no error; sink lines as above (T-215); inventory hidden then
  restored; player can still walk (known, T-233). Do NOT save/load mid-ride except as an expected
  fail: with `FixedTime=0` the per-frame pan is not re-registered (P-21).
- **TODO.** TODO(archetype, TPath data in DML, positions). TODO(DromEd: no `TPathNext` link is set
  up, but `DoOff` recreates one to `pt2` (SFX:1988): does the first ride differ from later ones).

### 6.26 `26-tweq-arm` - DTweqDevice, DArmAttachment

- **Purpose.** `DTweqDevice`: run chosen joints of a machine or gauge, forward or reversed, from any
  message. `DArmAttachment`: put a model on the player's arm (custom weapon, lamp, shield).
- **Demo.** Button: joint 1 moves forward, joint 2 backward. Select the arm item: a model appears on
  the arm; cycle weapons and it stays single.
- **Setup.** `trap` = jointed object with Tweq->Joints (unverified) `DTweqDevice`,
  `DTweqDeviceOn=TurnOn;DTweqDeviceControl=2;DTweqDeviceJoints=1,-2;DTweqDeviceDebug=3`
  (DML-safe since `,` is in the D-3 set). `arm` = weapon-type item, Inventory->Limb Object set (unverified)
  `DArmAttachment`, `DArmAttachmentUseObject=0;DArmAttachmentModel=<model>;DArmAttachmentPos=<0.1,-0.6,-0.43;DArmAttachmentDebug=3`
  with `<model>` = TODO(a .bin present in stock).
  Triggers (D-5 exception): arm: select it (`InvSelect`, acts 0.5 s later); bridge
  `msg DS_Tweq_arm InvSelect`.
- **Showcase / variants.** `DTweqDeviceTarget=DS_Tweq_dev2` (drive another object). `Control` unset
  only sets joint flags. No TurnOff action exists. `UseObject=1` clones a real object; 2/3 are
  experimental (T-74): not demoed.
- **Verify.** Joint 2 runs reversed with its own state (CHANGES 10.5); object without
  `CfgTweqJoints` warns, no throw. After 10 `InvSelect`s exactly one dummy (CHANGES 10.1).
- **TODO.** TODO(archetypes, joint model). TODO(DromEd: what the dummy does on unequip).

### 6.27 `27-editor` - DromEd tools (DEditorTrap, DDumpModels, DTestTrap, DPerformanceTest, DMyScript, DSpy, DAutoTxtRepl)

- **Purpose.** Help the mapper while building: send messages in edit mode, browse models, see every
  message an object gets, time code, random textures. Not player-facing; drop from shipped missions.
- **Demo (DromEd only, scratch mission).** `script_test` each object (bridge `test`) and read the
  monolog. No buttons.
- **Setup.** `trap` `DEditorTrap`, `DEditorTrapTarget=DS_Edit_sink;DEditorTrapRelay=TurnOn`.
  `dump` `DDumpModels`, `DDumpModelsFilename=DumpModels.txt;DDumpModelsMaxModels=5` (file via
  `resname_base`; creates permanent objects from (-380,-380,0), outside the Startpack room).
  `test` `DTestTrap`; `perf` `DPerformanceTest`; `spy` `DSpy`, `DSpyIgnore=0;DSpyMode=3`.
  `my` `DMyScript`, `DMyScript=Alpha;AlphaOn=Test;Alpha=DemoFunc;AlphaDebug=3`, with
  `getconsttable().MissionConstants.DemoFunc <- function(){print("DemoFunc ran")}` in
  `DSConfigMyFM.nut` (derived, unverified). `tex` `DAutoTxtRepl`, default Mode, on a book or barrel, in its own DML file
  loaded last.
- **Showcase / variants.** `DEditorTrapPending=1` piles up messages: not demoed. Screenshot mode is
  broken (T-173): list mode only, keep `First` unset (P-29). `DPerformanceTest` blocks 2-4 s.
- **Verify.** Sink line plus `Done`; 5 models (T-171, CHANGES "9.5 Script defects outside the
  core"); `DTestTrap` prints the `BeginScript` reply; two timing lines; `DemoFunc ran`; spy lists
  each message. `set deditor` prints no announce (P-32).
- **TODO.** Create `tex` LAST: in DromEd the default Mode runs `DoOn` from the constructor
  (MT:496, 528), which may overwrite the root `type()` until `script_reload` (P-30). TODO(are `DAutoTxtRepl.csv` and its textures shipped). Open: T-79, T-101, T-119.

---

## 7. Excluded, or known-bug checks only

| Item | Why | What the station does instead |
|---|---|---|
| `DGoMissing` | T-217: `Object.EndContact` does not exist (General:529), throws in-engine | Known-bug check in station 23: frob the loot, expect the error line |
| `DPersistentSave*` | Two unconnected stores; `CHANGES` §14 recipe cannot pass (`inventory/file-overlay-tools.md` §2.4); uses env-map zones | Not demoed. Proposed row P-28 (recipe) |
| `DDumpModels` screenshots | T-173 | List mode only, station 27 |
| `DRay` particle count | T-51 (self-cancelling maths) | Station 24 uses `Scaling=1` (lifetime) |
| `>` on a non-`.str` file | No FM-relative lookup (T-72, T-230); only `install_path` | Station 12 uses `>strings>dsdemo.str>key` |
| `DRayAttach`, `DArmAttachmentUseObject` 2/3, `DSubInventory` auto-remove, `set dhelp` | Not implemented (KNOWN_ISSUES "Still broken") | Not demoed |
| `dCSV` | No Design Note route | Not demoed |
| `DHudCompass` leaning, `DObjectPanTo` offset > 180 | T-162, T-165 open | Shown as variants with the expected wrong result |

---

## 8. Proposed defect rows (OPEN_TASKS style, by reading, unverified)

Found while planning; not fixed (no `.nut` changes on this branch). Numbers are placeholders
(`P-n`); assign `T-nn` when filed.

| ID | Pri | Where | Problem | Proposed fix | Status |
|---|---|---|---|---|---|
| P-1 | P3 | `DScript General.nut:93-107` (`DStdButton.OnPhysCollision` / `OnFrobWorldEnd`) | `ButtonPush()` bypasses `DBaseFunction`, so `SourceObj` is never set for a press: `[source]`, `[culprit]` and `ToQVar` are null or stale; no stage prints | Set `SourceObj = message()._dFROM` at the top of both handlers | proposed |
| P-2 | P3 doc | `DScript Core.nut:2309-2312` vs manual (0.71 text "Capacitor=3; OnCapacitor=2") | With a general `Capacitor` set, `On/OffCapacitor` results are ignored; manual example claims both fire | Decide: code or manual; fix the other | proposed |
| P-3 | P3 | `DScript Core.nut:2496-2499` with `DHub` 3092-3103 | A global `DHubOnTarget` / `DHubOnTDest` beats an entry's own `Target` (lookup order) | Entry keys first in DHub | proposed, verify with station 10 variant |

| P-4 | P3 doc | `DScript Core.nut:1301` (`&-` / `&<`) | The anchor is part of the set, so `XTarget=&-Flavor` on a relay whose `TOn` is in its own `On` set sends to itself forever | Document in the manual; or drop the anchor when it is `self` | proposed |
| P-10 | P2 | `DScript SFX.nut:1584` (`DPortal.DoOn`) | The default `message().transObj` is evaluated even when `DPortalTarget` is set, so a non-physics On message should throw | Read `transObj` only if the message has it and no Target is given | proposed |
| P-11 | P3 | `DScript SFX.nut:1592` (`DPortal.OnTimer`) | No offset and no `ScriptParams` link: `LinkDest` of link 0 | Check the link, print an error, return | proposed |
| P-12 | P3 | `DScript SFX.nut:640-648, 675` (`DHudObject`) | `Active`/`Compass`/`CompassLink` are not per copy: copy 2's DoOn toggles copy 1 off. CHANGES 10.3 expects copies to work | Prefix the keys with `_script` (and keep per-copy link), or document no Copies | proposed |
| P-13 | P3 | `DScript SFX.nut:337` with `DScript Core.nut:2674-2678` | `TriggerMessages("SingleOff")` normalises to On: sends `TOn` to `OnTarget`; the `TSingleOff` value is never sent | Decide the intended message; pass "Off" or read `TSingleOff` | proposed |
| P-14 | P2 | `DScript SFX.nut:1398` (`DDrunkPlayerTrap.OnTimer`) | Never calls `base.OnTimer()`: `Delay`, `Repeat`, falloff timers are dead on this script | Call `base.OnTimer()` | proposed |
| P-15 | P3 | `DScript_ModdingTools.nut:153` (`DSpy.OnMessage`), `DScript Core.nut:2038, 2090` | Inherited `OnTimer`/`OnDPingBack` and own `OnBeginScript`/`OnEndScript` hide those messages from the spy, even with `DSpyIgnore=0` | Route those handlers to `OnMessage`, or document | proposed |
| P-16 | P3 doc | `docs/HUD_ROTATION.md` setup and D; `CHANGES` 6.5 | `...On=FrobInvEnd;...Off=FrobInvEnd` runs DoOn then DoOff (`DScript Core.nut:2154-2176`): the object never stays | Drop `...Off` from the recipes (DoOn already toggles) | proposed |
| P-17 | P2 | `DScript SFX.nut:1235` (`DRenameItem.OnTimer`) | `DRenameItem=<object name>` stores the name in the timer data; `tointeger()` throws on the first tick | Resolve to an id in DoOn (`DScript.StringToObjID`) | proposed |
| P-18 | P3 | `DScript General.nut:339` (`DCompileTrap.DoOn`) | No guard: without `DCompileTrapCode` it compiles `"_" + null` and errors | Print an error and return | proposed |
| P-19 | P3 | `DScript Overlays.nut:61` with `DScript File&Blob.nut:33-35` | Missing log file: `dfile` returns with a null stream, `DrawHUD` calls `Logfile.len()` every frame and throws | Skip drawing when the file did not open | proposed |
| P-20 | P2 | `DScript SFX.nut:388` with `1813`, `1932` | In FixedTime mode (default) the pan timer stores its handle in `SetData("Active")`, DDirector's waypoint index; `Path[index]` then breaks | DObjectPanTo: keep the timer handle under its own key | proposed |
| P-21 | P2 | `DScript SFX.nut:1862` vs `1929` | Reload tests key presence, `DoOn` the value: `FixedTime=0` is not re-registered per frame after load; unset (timer mode) is registered | Use `!DGetParam(_script+"FixedTime", true)` | proposed |
| P-22 | P3 | `DScript SFX.nut:39, 50`; `DScript Core.nut:1210-1211` | A `To` given by name stays a string: self-skip and "effect already exists" never match, each TurnOn adds an effect | Resolve sets to object ids first | proposed |
| P-23 | P3 | `DScript SFX.nut:98` | With several `To` objects and `Scaling=0`, `vfrom` is shifted inside the loop; later beams start off-position | Use a local centre per target | proposed |
| P-24 | P3 | `DScript SFX.nut:1623` | `DModelByCount` calls `StackToQVar()` without a name: no QVar written, manual says it does all DStackToQVar does | Pass the same argument as `DStackToQVar.DoOn` | proposed |
| P-25 | P4 | `DScript SFX.nut:1615, 1626` | Clamp `> 5` uses `Model 5` for stacks of 6+; manual (`tools/odt_docgen.py:368`) says Models 0-4 | Clamp to 4, or document Model 5 | proposed |
| P-26 | P2 | `DScript General.nut:471-474`; Core `1221`, `2149` | `OnDamage` resolves `[culprit]` from `SourceObj`, set only by `DBaseFunction`, which this handler bypasses: player damage likely does not end the disguise | Use `message().culprit` | proposed |
| P-28 | P3 doc | `docs/CHANGES_AND_VERIFICATION.md` section 14; `DScript File&Blob.nut:977` vs `1090` | Recipe writes with `DPersistentSaveSimple` (.dsav) and reads with `DPersistentSave` (env map): unconnected stores, and `DataMatch=1` is true for any stored value (FB:1243-1245), so it does not test the chain | Split into two recipes | proposed |
| P-29 | P3 | `DScript_ModdingTools.nut:631, 692, 711` | `First` > 0 with default `MaxModels` runs past the list; a missing list file leaves `MyModels` null and `.len()` throws | Bound the loop by `len()`; return on missing file | proposed |
| P-30 | P2 | `DScript_ModdingTools.nut:536`; `DScript Core.nut:2789` | `type = ...` without `local` and no such member: likely overwrites root `type()`, which Core calls | `local type` (and pass it on) | proposed |
| P-31 | P3 | `DScript_ModdingTools.nut:209, 496`; `DSConfigDefAutoTxt.nut:33` | `Mode=0` + TurnOn uses unparsed tables; documented `kUseInGame=2` leaves the class absent in game | Parse on first `DoOn`; test `kUseInGame` truthiness with per-value rules | proposed |
| P-32 | P4 | `DScript_ModdingTools.nut:5-6` | `deditor` announce never prints: `DPrint` runs before `_script` is set and without `kDoPrint` | Call after `base.constructor()` with `kDoPrint` | proposed |
| P-33 | P3 question | `DScript Core.nut:1058-1093` (`DScript.DeleteQVar`) | Deleting a QVar notifies no `DTrigQVar`: no `DScript.Quest.QuestChange` call (`SetQVar` makes one, Core:1055), so a watcher of a DScript-tier QVar (`Type<0`) never sees the delete; for an engine QVar it depends on whether `Quest.Delete` sends `QuestChange` (unknown). Found by the station 05 smoke test | Decide whether delete should fire triggers; if yes, notify with the old value. Not a known_bugs test until decided | proposed |

P-12 also covers the duplicate found for station 14 (HUD keys not per copy). Gaps in the numbering are deliberate (P-5..P-9 unused).

---

## 9. Test-day checklist (order)

1. **Generate.** `python tools/demo_gen.py --dstest tools/dstest/tests/test_demo_stations.nut`
   (regenerates `demos/setups/dml/` and the smoke tests; `python -m unittest tests.test_demo_gen`
   fails when a committed file is stale). For an FM folder add `--mission miss20.mis --out <dir>`.
2. **Assemble.** `demos/fm/build.md`: Startpack copy renamed `miss20.mis` (local only), the DMLs,
   `dark.gam.dml`, strings, `sq_scripts/` with the bridge for this day. `dbmod_log 1` in `cam.cfg`;
   `dump_cmds cmds.txt` (DEMO-MISSIONS §7.5); `tools/mis_info.py --all StartingRoom.mis`.
3. **Archetypes.** Check the names in the Object Hierarchy: `Button` (and the two-state variants),
   a light, a readable plaque/book, `Lever`, a stackable item, a human AI. Fill
   `archetype_verified`, regenerate.
4. **Load.** DromEd edit mode: `run .\dsdemo\cmds\load_all.cmd` (gamesys first, then 00-base,
   then the stations); bridge once (`DMCPBridge` on a Marker), `bridge_bind.cmd` for edit-mode
   triggers; `python tools/demo_apply.py demos/setups/dml/apply_unsafe.json --run --root <dir>`.
5. **DML quoting probe (D-3).** `run .\dsdemo\cmds\probe_dml.cmd`, read `DS_Probe_1..9` back with
   bridge `eval Property.Get(...)`. Mark the values that survive `dml_safe`, regenerate - fewer
   notes in `apply_unsafe.json`.
6. **Release checks first:** station 7 evals (T-186), station 9 eval (T-202), station 10 (T-40).
7. **Play station by station via the bridge**: for each manifest step send its `bridge` action
   (`d.call("msg", obj, msg)`), compare the monolog with `expect`; the dstest result below says what
   the mock already showed. `00-base` first, then 1-11.
8. Save/load pass over stations 2, 3, 5.
9. **Report:** fill the DromEd column below, flip `VERIFY`/`TODO` in the manifests, move confirmed
   P-rows to `OPEN_TASKS.md`.

### 9.1 Package status

DromEd: nothing has run (all "not run"). dstest = the generated smoke test under the mock engine
(`tools/dstest/tests/test_demo_stations.nut`, 2026-12-26, WSL Ubuntu-24.04, 12/12 pass): it builds the
station from its manifest with the full Design Notes and checks `expect_sink`/`expect_eval`.

| Station | Manifest | DML | dstest smoke | Not checked by dstest | DromEd |
|---|---|---|---|---|---|
| 00-base | yes | full | pass | - | not run |
| 01-relay | yes | full | pass | - | not run |
| 02-count | yes | full | pass | - | not run |
| 03-timing | yes | reduced (`trapD` unquoted `10F`) | pass | per-frame repeat output (mock storm guard) | not run |
| 04-cond | yes | full | pass | - | not run |
| 05-qvar | yes | reduced (`watch` without Condition) | pass | sink on delete (P-33) | not run |
| 06-copies | yes | full | pass | copy 2's 2nd delayed TurnOff | not run |
| 07-pingback | yes | 3 notes via bridge; `p3` light not created | pass | engine evals (T-186); `p3` is a Marker + catcher in dstest | not run |
| 08-operators | yes | 3 notes via bridge | pass | `?@` random pick (smoke only) | not run |
| 09-expr | yes | `gate` note via bridge | pass | - | not run |
| 10-dhub | yes | note via bridge | pass (rows 2, 3, 4, 6) | rows 5, 7-13 | not run |
| 11-trigger | yes | full, positions TODO | smoke only (no raycast in the mock) | the beam | not run |

"full" = every object and Design Note is in the DML; "via bridge" = `apply_unsafe.json` +
`tools/demo_apply.py`. dstest does not press `DStdButton`s (it sends the bridge message to the
trap), does not render, and is not the engine.

---

## 10. Follow-ups

- Readable signs: our own `strings/dsdemo.str` + a plaque archetype once known.
- Bigger shipping room (`build_room.cmd` with one wall per group), then calibrate `DSDEMO_ANCHORS`
  in `tools/demo_gen.py`.
- Goals: set `goal_visible_0` at mission start or drop `goals.str` (`demos/fm/build.md`).
- Manifests for stations 12-27, then their smoke tests come for free.
- SS2 variant: archetype names differ; nothing planned.
