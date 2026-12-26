# DScript — Squirrel scripting framework for Thief 1/2 & System Shock 2

Author: Daraan. Runs inside **NewDark T2 v1.27 / SS2 v2.48 or newer** (`squirrel.osm`, `GetAPIVersion() >= 11`) and the
**DromEd** editor. This line is a **pre-alpha V2 rewrite** (`DScriptVersion = 0.81`) that split the
old monolith into layers.

No build system, no package manager. The `.nut` files are dropped into `<game>/sq_scripts/` and
compiled by the engine at load. Logic can be tested offline (see [Verification](#verification));
engine behaviour only in DromEd.

---

## Where to find what

### V2 code — edit these

| File | Contents |
|---|---|
| `DScript Core.nut` | **The framework.** `DScript` library table, `DBasics`, `DBaseTrap`, `DRelayTrap`, `DTrigger`, `DScriptHandler`, `DHub`, QVar system (`DTrapSetQVar`, `DTrigQVar`, `DTrapDeleteQVar`) |
| `DScript General.nut` | Gameplay traps: `DStdButton`, `DHitScanTrap`, `DWatchMe`, `DCopyPropertyTrap`, `DAddScript`, `DCompileTrap`, `DStackToQVar`, undercover scripts (`DImUndercover`, `DNotSuspAI*`, `DGoMissing`) |
| `DScript SFX.nut` | Visual/inventory/camera: `DRay`, `DArmAttachment`, `DObjectFaceTarget`, `DObjectPanTo`, `DDirector`, `DHudObject`, `DHudCompass`, `DInventoryMaster`/`DSubInventory`/`DUseInventoryMaster`, `LootSounds`, `DRenameItem`, `DTweqDevice`, `DDrunkPlayerTrap`, teleporters (`DTPBase`, `DPortal`, …) |
| `DScript File&Blob.nut` | `dfile` / `dblob` / `dCSV` — read params out of files and `.str` resources (backs the `>` operator) — plus the persistence classes |
| `DScript Overlays.nut` | `cDIngameLogOverlay` (in-game log), `cDHandlerFrameUpdater` (per-mid-frame updates), `cDWorldInvOverlay`. Picks Dark vs Shock overlay API |
| `DScript_ModdingTools.nut` | Editor-only: `DSpy`, `DAutoTxtRepl`, `DDumpModels`, `DEditorTrap`, `DTestTrap` (`DumpTable`), `DPerformanceTest` |
| `DScript MCPBridge.nut` | **Dev tooling, never shipped.** `DMCPBridge` lets an agent drive DromEd over flat files — see [Driving DromEd](#driving-dromed-from-an-agent) |
| `DSConfigDefault.nut` | **Read this first when changing behaviour.** All tunable consts, `eSeparator`, `eDQVarType` inputs, `MissionConstants`, and the `_dFROM` message-class patches |
| `DSConfigDefAutoTxt.nut` | Texture-replacement tables (`enum eDAutoTxtRepl`, `gDModTable`, `gDTexTable`) — sole owner |
| `DSConfigFix.nut` / `DSConfigMyFM.nut` | Per-mod / per-FM override layers. `const kReplyMessage` lives only in the Fix layer |

`DT2UndercoverWeapons.nut` (`BlackJack`/`Sword`/`Arrow`) is the opt-in Thief 2 companion to
`DImUndercover`. It is written against the raw engine API, not the V2 framework — keep it working,
but model new scripts on the V2 classes above.

### Task and status docs

- [`docs/OPEN_TASKS.md`](docs/OPEN_TASKS.md) — every known defect, ID'd `T-nn`, with file:line,
  cause, fix and status — **the ticket system**. Start here rather than re-auditing; log every new
  defect as a row.
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — priorities and work order (core first). Pick the next
  task from here.
- [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md) — the user-facing subset. Keep it in sync when a
  `T-nn` changes status.
- [`docs/CHANGES_AND_VERIFICATION.md`](docs/CHANGES_AND_VERIFICATION.md) — per-fix DromEd recipe
  (which object, script and Design Note reproduce each bug).
- `docs/review/` — the review findings behind the task list; `docs/superpowers/` — design specs
  and implementation plans of past work.

### Reference

- `DOC/squirrel_script/DScript0.81.odt` — **the current user manual.** Generated from the 0.71 ODT
  by [`tools/odt_docgen.py`](tools/odt_docgen.py): edit the section text in that script and
  regenerate; the `.odt` itself is output. `DScript0.71.odt` is the generator's input — keep it as
  is. Where manual and code disagree, the code wins.
  [`tools/odt_to_html.py`](tools/odt_to_html.py) turns it into the GitHub Pages site
  (`.github/workflows/pages.yml`; output `_site/`, never committed).
- `DOC/squirrel_script/` — the **`squirrel.osm` engine API** everything here is built on. Check it
  before assuming a primitive is DScript's rather than the engine's:
  - `Custom-API-reference*.nut` — **prefer these**: hand-improved supersets of the
    `API-reference*.txt` originals (numeric enum values, cross-references). Reference text with a
    `.nut` extension for syntax highlighting, not runnable scripts.
  - `ReadMe.txt` — how `squirrel.osm` works: `extends SqRootScript`, `On<Message>` handler naming,
    `PreFilterMessage`, `SetData`/`GetData` persistence, overlay handlers.
  - `samples/` — raw-API example scripts (no DScript).
  - `NewDark-1.29/` — the same reference for NewDark 1.28/1.29 (API 12/13), side by side. DScript
    targets API 11: use an API 12+ entry only behind feature detection (Group R in `OPEN_TASKS.md`).
- `docs/DScript Documentation.pdf` — the old v0.28a manual, superseded by the ODT.
- `docs/userDefineLang_Squirrel DScript.xml` — Notepad++ syntax + fold definition.
- `backup/`, `obj/`, `strings/` — snapshots and DromEd assets, not build inputs. `backup/` holds
  old CP1252 copies.

---

## Architecture

### `DScript` — the library table (not a class)

Stateless helpers usable from anywhere: `GetAllDescendants`, `FindClosestObjectInSet`,
`ObjectsInPath`/`ObjectsInNet`, `GetModelDims`, `ScaleToMaxSize`, `SetFacingForced`,
`PolarCoordinates`/`RelativeAngles`, `DivideAtNext`, `GetQVar`/`SetQVar`/`DeleteQVar`,
`CompileExpressions`.

Its delegate uses `getstackinfos()` (`_GetInstance`, `_tempstore._get`) so library functions can
reach the caller's `self` and locals. `_tempstore._get` finds the caller **by function name** — it
walks up to the `CompileExpressions` frame and skips `acall` / `CheckAndCompileExpression`.
Renaming any of those three silently breaks variable lookup in compiled expressions.

### Class hierarchy

```
SqRootScript                        engine base
└── DBasics                         DCheckString, DGetParam[Raw], DPrint, D*TimerData
    │                               ↳ use directly for lightweight scripts (LootSounds, DUseInventoryMaster, DMCPBridge)
    └── DBaseTrap                   message routing + Count/Capacitor/Delay/Repeat/FailChance/Condition
        ├── DRelayTrap              DSendMessage, DMultiMessage, DRelayMessages
        │   ├── DTrigger            adds a second, parallel "T"-prefixed parameter namespace
        │   │   └── DHitScanTrap, DObjectPanTo, DDirector, DRenameItem, …
        │   ├── DScriptHandler      singleton, reachable as ::DHandler
        │   ├── DHub                per-message dispatcher: DHub<Msg>="Param=Value;…" entries (T-40 rewrite)
        │   └── DStdButton
        ├── DEditorScripts          parent of everything in DScript_ModdingTools.nut
        └── DWatchMe, DCopyPropertyTrap, DAddScript, DTPBase, DHudObject, DTweqDevice, …
```

**To write a new script:** extend `DBaseTrap` (or `DRelayTrap` if it sends messages, `DTrigger` if
it needs independent trigger-side timing) and override `DoOn(DN)` / `DoOff(DN)`. Message matching,
delays, counters and conditions are inherited.

### Message flow (`DBaseTrap.DBaseFunction`)

```
OnMessage → DBaseFunction → is msg in [Script]On/Off?   … Stage 1–2
                          → DCheckCondition             … Stage 2X on fail
                          → DCheckParameters            … Stage 3 capacitor, 4 count, 5 delay
                          → DoOn(DN) / DoOff(DN)        … Stage 5/6
```

`[ScriptName]Debug=1` in an object's Design Note prints those numbered stages to the monolog —
the fastest way to diagnose "my trap didn't fire".

### `::DHandler` — the singleton

A `Marker` named `DScriptHandler` is auto-created in the editor. It owns:
- `PerFrame_Register/DeRegister/ReRegister` — throttled updates (`Delay="3F"` = every 3 frames)
- `PerMidFrame_*` — every-frame updates, piggybacking the overlay `DrawHUD` callback
- `NewOverlay` / `EndOverlay`, `RegisterExternHandler`

Registries are rebuilt on load from `SetData` keys, so they survive save/reload.

### Globals

`::DScript` (library table) · `::DHandler` (handler instance) · `::PlayerID` (cached, set on
`BeginScript`) · `::gGameOverlay` (Dark or Shock overlay) · `::gSHARED_SET` (scratch, `/` operator) ·
`::GetPlayerArm` · `gDModTable` / `gDTexTable` · `getconsttable().MissionConstants`

`DScript.Quest` is the QVar-trigger registry and shadows the engine's `Quest` service inside
`DScript` functions — always write `::Quest` there (T-120).

### Parameter convention

Everything is read from the object's **Design Note** as `[ScriptName][On|Off]<Param>=value;…`.
`_script` on the instance holds the *effective* name — the class name, or `ClassName2…9` when the
`Copies` parameter is used, or the name with `T` appended while `DTrigger` is in trigger mode.
Build parameter names as `_script + "Foo"`.

### Load order

`squirrel.osm` compiles **every** `.nut` in `sq_scripts/` in case-insensitive filename order; later
definitions win, and `<-` on the root table overwrites silently. A file that `extend`s DScript
classes must sort after the core files. `tools/dstest/runner.nut` mirrors this order.

---

## Squirrel & NewDark gotchas

- **`#` is a line comment.** The `##  /-- §# … --\` banners are Notepad++ **fold markers** — keep
  them intact.
- **`split()` drops empty tokens.** `split("]a]b", "]")` → `["a","b"]`, *not* `["","a","b"]`.
- **`split()` matches the separator as ONE literal substring, not a char set.** `split(str, "<,")`
  only splits on the exact sequence `<,` (confirmed in-game 2026-08-13). Use single-char separators.
- **`find()` returns `null` when absent but `0` is a valid index.** Test `== null`, never `if (!x)`.
- **`Data.RandInt(low, high)` is inclusive** — `RandInt(0, arr.len())` overruns.
- **`<-` creates or silently overwrites a table slot**; `=` requires it to exist.
- **Class member defaults that are tables/arrays are shared between instances.** Sometimes
  deliberate (`LootSounds.TotalLoot`), usually a trap — create them in the constructor.
- **`::callee()` must be passed, not called.** `RepeatForCopies(::callee(), args…)`.
- **Instances are destroyed and recreated on save/load.** Persistent state lives only in
  `SetData/GetData`, QVars, and timer payloads. Carry values across a delay with
  `DSetTimerData(name, delay, …)` + `DGetTimerData(message().data)`.
- **A specific handler suppresses `OnMessage()`.** A subclass that adds `OnTimer` /
  `OnBeginScript` must call `base.OnTimer()` / `base.OnBeginScript()` or the framework goes deaf.
- **Mutating an array inside its own `foreach` skips an element** — collect, then remove after.
- **A line starting with `(` continues the previous expression** when that line ended without `;`:
  `local l = f()` then `(a ? b : c).len()` parses as `f()(a ? b : c)` — "attempt to call 'float'"
  at runtime. End the previous line with `;` or use a local. (A leading `[` is a compile error.)
- `blob[i]` and `readn('b')` are **unsigned** 0..255; `readn('c')` and `string[i]` are **signed**.
  Native `string.find` is NUL-truncating and ignores a negative start.
- `GetDarkGame()` → `0` = Thief 1/G, `1` = SS2, `2` = Thief 2. `IsEditor()` gates editor-only
  code — several classes and `DBasics.constructor` itself only exist in the editor.

---

## Working in this repo

### Encoding: UTF-8 source, CP1252 engine data

Every `.nut` file is UTF-8 (`DScript Core.nut` was Latin-1 until 2026-12-24); edit them with any
tool. Line endings: the code is stored LF, the `DOC/squirrel_script/` references CRLF — keep
them (`.gitattributes` only pins `*.sh` to LF).

The engine hands scripts **CP1252 bytes** (Design Notes, `.str` files, monolog). A non-ASCII
character that code compares against that data must be a byte escape, never a literal: the `§`
operator in `DCheckString` is `case '\xA7'` and `"\xA7"`. A literal `'§'` in UTF-8 is two bytes
and fails to compile (`constant too long`); a literal `"§"` compiles and never matches. Literal
`§`/`°` are fine in comments and fold markers.

### Check every `.nut` edit

```bash
python tools/check_files.py --base HEAD     # uncommitted edits vs the last commit
python tools/check_files.py --base HEAD~1   # the commit you just made
```

Flags encoding damage (not UTF-8, U+FFFD) and structural damage (bracket balance
drifting from the base — what deleting the sole `print()` body of an `if` looks like). Compare
against the commit right before your edit: bracket counts include brackets in strings and
comments, so a distant base reports drift from legitimate fixes. It is not a syntax check.

### Git history

History was rewritten on 2026-12-26 (author identity); every commit hash from before that date is
obsolete. The old-to-new map is kept outside the repo on purpose (attached to the Kepler task; ask
the user). Branch from, merge and push only the current `origin/*` heads — never an old hash, a
pre-rewrite clone or `refs/kepler/sync/*` (those bring the old history back).

### Searching

Filenames contain spaces and `&` — always quote: `"DScript File&Blob.nut"`.

---

## Verification

Three layers, cheapest first. Report which ones actually ran; neither harness is the engine.

| Layer | Command | Covers |
|---|---|---|
| Python | `python -m unittest discover -s tests -t .` | MCP bridge protocol + agent client against a fake bridge |
| dstest | `bash tools/dstest/run_tests.sh` (`--load-only`: do all files still compile+load?) | Real `.nut` files under stock Squirrel 3.2 against a mock `squirrel.osm`: objects, Design Notes, links, message pump, virtual-clock timers, save/load |
| sqtest | `bash tools/sqtest/run.sh` | `dfile`/`dblob`/`dCSV` byte logic only, no engine mock. See [`tools/sqtest/README.md`](tools/sqtest/README.md) |

- CI (`.github/workflows/tests.yml`) runs all three plus the `tools/check_files.py` census on every
  push and PR.
- Performance: `bash tools/dstest/run_tests.sh bench.nut`, baseline in
  [`tools/dstest/BENCH.md`](tools/dstest/BENCH.md).
- After any behavioural change: add a test in `tools/dstest/tests/` for the behaviour you touched
  (how: [`tools/dstest/USAGE.md`](tools/dstest/USAGE.md)).
- dstest loads the files listed in `tools/dstest/runner.nut`. `DScript MCPBridge.nut` is loaded
  (proves it compiles); `test_bridge_director_load.nut` covers its per-frame registration, not the file protocol.
- `python` here means Python 3; stock Ubuntu/WSL calls it `python3`.
- Both Squirrel harnesses build `sq` on first run and need `git`, `make` and `g++` — on Windows run
  them inside WSL. Without a toolchain, say "dstest not run".
- `sq` exits 0 even on an uncaught error; the runners judge by the summary line, never trust a bare
  `sq` exit code.
- pytest may die on unrelated plugins in a conda environment; `unittest` has no plugins.

Final verification is DromEd:

| Command | Purpose |
|---|---|
| `script_load squirrel` | Load the Squirrel module |
| `script_reload` | Recompile all `.nut` files — **also the only way to refresh Count/Capacitor data**; put it in `GameMode.cmd` |
| `script_test <objId>` | Fire an `OnTest()` handler |
| `set deditor` | Makes `DEditorScripts` announce themselves, to catch editor-only scripts before shipping |

Errors surface in `monolog.txt` (editor) or `Thief2.log` / `Shock2.log` (game). With
`kUseIngameLog = true` the log tail is drawn on screen in-game.

### Driving DromEd from an agent

`DScript MCPBridge.nut` + [`tools/dromed.py`](tools/dromed.py) let an agent run commands in a live
DromEd: `ping`, `cmd`, `eval` (one Squirrel expression), `msg`, `test`, `reload`, `dump`.

```python
from tools.dromed import Dromed
d = Dromed(r"<DromEd install dir>")      # where monolog.txt lives
d.call("eval", "GetDarkGame()")          # -> {"seq", "status", "detail", "output"}
d.log_tail(50, grep="ERROR")             # works even when the bridge is dead
```

Offline, without DromEd: `python tools/mis_info.py <file.mis> [--all]` lists the gamesys, whether
the worldrep is built, and object ids, names and positions — use it before writing a mission DML
(demo missions: [`docs/research/DEMO-MISSIONS.md`](docs/research/DEMO-MISSIONS.md), `demos/`).
`--chunks`, `--brushes`, `--links` show more; `tools/tagfile_write.py` rewrites tag files
byte-exactly and writes a box-room `.vbr`. Format spec:
[`docs/research/TAGFILE-FORMAT.md`](docs/research/TAGFILE-FORMAT.md).

Needs a human once: copy the bridge into `sq_scripts/`, `script_reload`, add `DMCPBridge` to a
Marker. In **game mode** it polls by itself; in **edit mode** nothing ticks, so each request needs
`script_test <bridge objid>` — drive `reload` that way, since `script_reload` from game mode is
unreliable. Wire format: [`docs/DROMED_MCP_PROTOCOL.md`](docs/DROMED_MCP_PROTOCOL.md); manual
check-list: [`docs/DROMED_MCP_CHECKLIST.md`](docs/DROMED_MCP_CHECKLIST.md).

---

## Status at 0.81

Most review findings have a fix on this line, but **nothing has run in DromEd yet**: a `☑` in
`OPEN_TASKS.md` means "fixed by reading (and dstest where a test exists)", not "verified". Still
open P1s — don't build on these:

- None. **T-40** (`DHub`) was rewritten — see [`docs/lanes/dhub-rewrite.md`](docs/lanes/dhub-rewrite.md);
  like everything else, it has not run in DromEd.


**Release blocker:** T-186's fix assumes `SendMessage` returns null, not 0, when no script replies.
Run the two MCP-bridge evals in `docs/CHANGES_AND_VERIFICATION.md` §12.8 before any release.

Failing tests for open defects live in `tools/dstest/known_bugs/` (outside the default run); move
a test into `tools/dstest/tests/` together with its fix.

When you fix one, update its row in `docs/OPEN_TASKS.md` (commit hash, "pending DromEd"), adjust
`docs/KNOWN_ISSUES.md`, and add the DromEd recipe to `docs/CHANGES_AND_VERIFICATION.md`.
