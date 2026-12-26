# Demo missions for DScript — research (2026-12-26)

Question: *"Can Claude create some simple NewDark `.gam` files to demonstrate our script demos?"*

**Short answer: partly — and a `.gam` is the wrong target.** A demo mission does not need its own
`.gam`: a `.mis` names its gamesys in the `GAM_FILE` chunk and loads the player's installed
`dark.gam`. Claude cannot produce a playable `.mis` from nothing, because the world geometry must
be portalized and lit, and only DromEd does that. Claude **can** write everything else as text:
objects, positions, scripts, Design Notes, links and quest variables, as a NewDark DML file applied
to a tiny room built once in DromEd — by hand (about 5 minutes) or by a DromEd command script
that starts from `new_world` (the empty default world) and that Claude can write (round 2, §7).
That room is our template; the object database is extended by a gamesys DML (`dark.gam.dml`),
again without shipping a `.gam`. Prototypes are in [`demos/`](../../demos/README.md).

Nothing in this document has run in DromEd or the game.

Confidence tags: **P** primary (spec, source code, NewDark doc text, a file read byte by byte),
**S** secondary (forum, wiki, tutorial, README, community corpus), **U** unverified or inferred.

---

## 1. Verdict per route

| Route | Verdict | Why |
|---|---|---|
| Write a `.gam` from scratch | **No** | The container is easy, the content is the whole archetype tree plus every property/link definition the engine expects — a copy of `dark.gam`, copyrighted. Not needed either (see `GAM_FILE`). |
| Write a `.mis` from scratch | **No** | Needs `WREXT` worldrep (cells, BSP, portals, lightmaps), `ROOM_DB`, AI pathfinding — all computed by DromEd's build step. No open-source portalizer found. |
| Patch an existing `.mis` binary | Possible, not worth it | KCTools (C#, MIT) round-trips tag files and edits `P$`/`L$` chunks. A DML does the same edits as text, with engine-side validation. |
| **DML on a human-built room** | **Yes — recommended** | DML `Create`, `+ObjProp`, `+Link`, `+QuestVar`, `#script` cover every object-side need of a script demo. Text, diffable, no copyrighted content. |
| DromEd command file (`.cmd`, `run`) | **Yes for box rooms** (round 2, §7) | Brush, medium, build and `save_mission <file>` commands confirmed in real toolkit scripts. Size and rotation only in relative steps; no create-object-from-archetype command. Prototype `demos/cmds/build_room.cmd`. |
| Drive DromEd via the MCP bridge | Partly, can be automated (§7.4) | `cmd` = `Debug.Command`, so every console command incl. brush commands and `run <file>` is reachable; `eval` reaches `Object.Create`/`Property.Set`/`Link.Create`. Squirrel itself has no brush API. Edit mode does not tick, so a trigger per request is needed — a key bind + injected keystroke can supply it. |

## 2. Findings

### 2.1 Tag files (`.gam`, `.mis`, `.sav`)

- **Container** (opde `darkdb.h`, KCTools `DbFile.cs`, kc-specs `TagFile.hexpat` agree) **P**:
  header 0x110 bytes LE — `u32 toc_offset`, `u32 ver_major`, `u32 ver_minor`, 256 zero bytes,
  `DE AD BE EF` at 0x10C. TOC: `u32 count` + `count` × `{char name[12]; u32 offset; u32 size}`.
  Each chunk starts with a 24-byte header `{char name[12]; u32 ver_major; u32 ver_minor; u32 zero}`
  which the TOC `size` does not include.
- **File type and parents** **P** (opde): `FILE_TYPE` mask (GAM 0x040200, MIS 0x031900,
  SAV 0x011900). `.mis` → `GAM_FILE` names the gamesys; `.sav` → `MIS_FILE`. Load order gam → mis
  → sav, later overrides earlier.
- **Records** **P** (KCTools, read via summary): `P$<Prop>` = `{i32 objId; u32 len; data}`;
  `L$<Rel>` = 14 bytes `{u32 linkId; i32 src; i32 dst; u16 rel}`; `LD$<Rel>` link data;
  `BRLIST` = brushes. kc-specs lists 66 chunk names (`BRHEAD`, `BRLIST`, `DARKMISS`, `OBJ_MAP`,
  `WREXT`, `ROOM_DB`, `AI_ROOM_DB`, `AIPATH`, `TXLIST`, `FAMILY`, `Relations`, …). Which chunk
  lives in which file type, record layouts, `.vbr` brush groups and a brush writer: measured on
  real files in [`TAGFILE-FORMAT.md`](TAGFILE-FORMAT.md).
- **Derived data** **P** (`modders_notes.txt`, Build dialog): Portalize (worldrep + lighting),
  Lighting, Rooms, Pathfinding. Shipped "stripped" missions play without brushes, so the engine
  runs from the compiled data, not from `BRLIST` **P/S**.
- **Stock gamesys reference** **P**: the starforge BoundsTrigger demo `Bound.mis` contains
  `GAM_FILE` = `dark.gam`; its zip ships only `.mis` + `.txt`. One sample.

**Tools**

| Tool | Lang | R/W | Notes |
|---|---|---|---|
| KCTools / KeepersCompound.Dark | C# | R+W | MIT, active. Unknown chunks round-trip. Its own `Portalize.cmd` still drives DromEd. Bans LLM-written contributions — use, don't contribute. |
| kc-specs | ImHex patterns | spec | MIT, "incomplete and may have inaccuracies". Same contribution rule. |
| openDarkEngine | C++ | R (+container W) | GPL-2+, inactive since 2018; reads `WR`/`WRRGB`, not NewDark `WREXT`. |
| ss2map | Lua | R | MIT; `mislist`, `misview`. |
| FMEditor / NewDarkLib | Python | claimed R/W | Announced as FOSS, unreleased. |
| dima424658/darkengine | C | — | Built on leaked LGS source. **Do not use.** |

No procedural or automatic Dark Engine mission generator was found.

### 2.2 DML (NewDark dbmod)

Source: official `dbmod-sample.dml` (805 lines, read from a third-party mirror) **P**, NewDark
`modders_notes.txt` / `release_notes.txt` **P**, T2FMDML corpus of 538 real DMLs **S**.

- **Scope:** "A mission dml can only affect concrete objects and mission tag blocks." No
  brushes, terrain or rooms (1.29 `Texture`/`TextureAll` only swap textures) **P/U**.
- **File placement:** `<mission>.mis.dml` next to the `.mis` (FM dir), in a `mod_path`, or
  `dbmods\<mission>.mis\*.dml`; `miss_all.dml` for all missions. Not applied to savegames **P**.
- **Commands** (first line `DML1`) **P**:
  `[+]ObjProp <obj> <prop> { <field> <value> … }` or `= <value>`, `-ObjProp`, `ObjName`,
  `ObjArch` (1.28), `[+|++|-]MetaProp`, `[+|++|-]Link <src> <dst> <rel> { … }`, `Receptron`,
  `StimSource`, `Create <arch or obj> [<name>] { +ObjProp … }` (T2 1.27+), `Destroy`,
  `[+|-]QuestVar <name> <op> <value>`, `TagBlock`. Objects referable by quoted name.
- **Loading OSMs:** `#script "<osm>"` / `#!script`, after any `FINGERPRINT` block **P**.
  `#script "squirrel"` appears in 40 real DMLs **S**.
- **Form of Design Note and Scripts in practice** **S**:
  `+ObjProp 230 "DesignNote" { "" NVRelayTrapCount=1 }`,
  `+ObjProp 116 "Scripts" { "Script 0" TrapSetQVar }`, and `"Don't Inherit" true` as a further
  `Scripts` field (in ~180 corpus files; the one-line form here is condensed).
  Real DMLs use numeric archetype ids; those differ between gamesys — use names.
- **Load phase:** since 1.28 `ObjProp`/`Create` run post-load with notifications; `//@pre`
  switches back **P**.
- **Editor:** DMLs are not applied in DromEd unless `apply_dbmods 1`; `dbmod_load <file>` loads
  one manually. So `dbmod_load` + Save Mission should bake a DML into the `.mis` **U** (inferred).
  The reverse exists: "Export Single as DML" in the hierarchy dialog **P**.
- `Position` `Heading` is written in hex angle units in real DMLs (`4000`, `c000`), not degrees **S**.

### 2.3 DromEd command files

*Superseded by §7.2, which confirms most of this from real toolkit scripts.*

- The repo's `obj/*.cmd` files are **Windows batch files**, not DromEd scripts.
- `run <file>` runs a command file **S**; `ifeq`/`ifneq`/`toggle` **P**; `run_sys` runs OS shell
  commands **P**; `rebuild` = build with the last settings, no dialog **P**; `build_dlg`,
  `rooms_compile` **P**; `cam_marker` makes a Marker at the camera **P**; `load_group_ex` loads a
  `.vbr` prefab (binary, saved from DromEd) **P**.
- Brushes **S**, arguments **U**: `new_world`, `new_brush`, `insert_brush`, `brush_translate`,
  `brush_stretch`, `set_brush_type`, `set_brush_tx`, `portalize`, `relight_level`,
  `save_mission`. Whether `new_world`/`save_mission` take a filename without a dialog: **U**.
- No command found to create an object from an archetype at a position or set a property value.
- `dump_cmds <file>` writes DromEd's full command list (the bridge already uses it for acks) —
  run it once on the user's DromEd before writing any build script.

### 2.4 Squirrel at edit time and the MCP bridge

- API **P** (`DOC/squirrel_script/NewDark-1.29/`): `Object.Create`/`BeginCreate`/`EndCreate`,
  `Object.Teleport`, `Property.Set`/`SetSimple`/`Add`, `Link.Create`, `LinkTools.LinkSetData`,
  `Debug.Command(cmd, arg)`. No brush or worldrep API.
- The repo already creates objects at edit time: `DBasics.constructor` makes the
  `DScriptHandler` marker (`DScript Core.nut:2714-2731`), `DDumpModels` uses
  `BeginCreate`/`SetSimple`/`Teleport`/`EndCreate` **P**.
- The bridge (`DScript MCPBridge.nut`, `docs/DROMED_MCP_PROTOCOL.md`): `cmd` runs any console
  command, `eval` runs one expression. Edit mode does not tick (R13), so each request needs a
  human `script_test <bridge id>`. Shape that works: one `cmd run <file>` request per build, or a
  human loop of `script_test`. Objects created in edit mode should save with the mission;
  game-mode changes are rolled back **S/U**.

### 2.5 Legal and community practice

- Thief IP: Embracer since Aug 2022 **S**. **No** rights-holder policy on fan missions was found.
  The DromEd2 licence text was found in round 2 (§7.1); the game EULA was not.
- Practice **S**: FMs ship the `.mis`, a renamed derived `.gam` when needed, `strings/`,
  `intrface/`, `obj/`, `sq_scripts/`; the player owns the game. Example: the public source repo
  of the FM "Making a Profit" (github.com/vfig/newbridge). thiefmissions.com sets no content rules
  **P**.
- Shipping only a DML is how fix packs (T2FMDML, MIT) avoid redistributing others' files **S**.
  That a DML is "the legally cleanest option" is **our inference**, not a sourced claim.
- For DScript: ship our `.mis` (referencing stock `dark.gam`), the DML, our `.nut` files and a
  readme. No stock models, textures, sounds or gamesys copies. Not legal advice.

### 2.6 Prior art

- starforge Tutorials: BoundsTrigger demo (`.mis` + `.txt`, "you must load it into dromed!") and
  "Multiple Loot and Item Carryover" — the shape a DScript demo can take **P**.
- ShockEd basic tutorial (first room: air brush, portalize, `light_bright`, `script_load`, save)
  **S**. Komag's T2 tutorial — no downloadable starter `.mis` found **S**.
- Search snippets mention a demo with an earlier DScript release, a KDScript demo and a Squirrel
  face-animation demo on GitHub **U** (TTLG returned 403).
- No NVScript / tnhScript / TWScript demo missions found (not the same as "none exist").

## 3. Recommended route

**One template room per game + one DML per demo** (+ an optional gamesys DML for our own archetypes).

1. Build an empty, portalized room in DromEd once (`dsdemo.mis`, contract in
   [`demos/README.md`](../../demos/README.md)) — by hand, or with `demos/cmds/build_room.cmd` +
   `finish_room.cmd` (§7.2), driven by a human `run` or by the agent (§7.4).
2. Claude writes each demo as `<mission>.mis.dml`: `#script "squirrel"`, a `DScriptHandler`
   marker, the demo objects with Design Notes and scripts, and the links.
3. Ship per demo: `.mis` (room) + `.mis.dml` + `sq_scripts/` + readme. Optionally bake the DML
   into the `.mis` (`dbmod_load` + Save Mission) so the objects can be inspected and moved in
   DromEd; then ship the baked `.mis` without the DML.

More demos reuse the same room: copy `dsdemo.mis` to `dsdemo2.mis`, write `dsdemo2.mis.dml`.

### Minimal demo (prototype in `demos/`)

`demos/dsdemo.mis.dml`: button (`DStdButton`, stock script replaced) → `ControlDevice` →
`DRelayTrap` (`Delay=1`, `Debug=1`) → `ControlDevice` → `DHudObject` (`On=TurnOn`,
`DHudObject=DemoButton`): frob, wait 1 s, a small copy of the button appears in front of the camera;
frob again, it goes.

Two code facts shaped it:
- `DScriptHandler` is auto-created **only in the editor** (`DBasics.constructor`, under
  `IsEditor()`). A DML-only mission never runs that, so the DML creates the marker itself, first.
- `DHudObject` defaults to `FrobInvEnd` and the selected inventory item
  (`DScript SFX.nut` `DoOn`), so the DML sets `DHudObjectOn=TurnOn` and names the object.

## 4. What needs a human (in order)

*Round 1 list; the full test-day plan including the command scripts and the bridge is §7.5.*

1. Build the room (`demos/README.md` §1), save `dsdemo.mis` with no `DScriptHandler` object in it.
2. Check that archetype `Button` exists in `dark.gam` (Object Hierarchy); fix the DML if not.
3. Install as an FM (`demos/README.md` §2), start it, frob the button, read `Thief2.log`.
4. Report the result so the `VERIFY` lines can be fixed.

Only for the `.cmd` / bridge routes: run `dump_cmds cmds.txt` in DromEd once (the authoritative
command list), copy the bridge into `sq_scripts/`, `script_reload`, put `DMCPBridge` on a Marker,
and press `script_test <id>` once per request in edit mode.

## 5. Risks

- **Nothing ran.** Every DML line is from docs and a corpus, not tested.
- Archetype names differ per gamesys and per game (T2 vs SS2); only `Marker` is doc-backed.
- `DHudObject=<name>` assumes the engine accepts object names where `CreateHudObj` passes the
  value to `Property.Get`; if not, use the object id.
- Order of creation: the handler must exist before the demo scripts' `BeginScript` uses
  `::DHandler`. DML executes commands top to bottom **U**; check in the log.
- Duplicate handler: if the saved room already has a `DScriptHandler` (the editor creates one as
  soon as any DScript script sits on an object), the DML adds a second one with the same name.
- Button facing and floating position: a `Create`d button is not snapped to the wall.
- Baking via `dbmod_load` is inferred, and shipping a baked `.mis` together with the DML would
  create every object twice.
- Count/Capacitor on runtime-created objects relies on T-37 (`ConstructParameters(true)`); the
  demo avoids them.

## 6. Further possibilities

- **Bridge-driven room build:** after `dump_cmds` gives exact syntax, write a DromEd `.cmd`
  (`new_world`, brush commands, `rebuild`, `save_mission`) that a human runs with one `run` — or
  one bridge `cmd run` request. That would remove the hand-built room.
- **Generate DMLs from a manifest:** a small Python script that turns a YAML/JSON demo
  description into a `.mis.dml` — worth it only after the first DML works.
- **dstest:** the same object/Design Note/link set can be built in `tools/dstest` to unit-test
  each demo's logic before DromEd.
- **Offline patching** with KCTools if a binary `.mis` must be produced without DromEd (e.g. CI);
  not needed for demos.

## 7. Round 2 (2026-12-26): template, command scripts, gamesys, live DromEd

Follow-up questions: start from an empty default world as a template and extend it; extend the
object database; can `.cmd` scripts build brushes; can Claude drive a real DromEd on Windows.
Still nothing run in DromEd.

Sources in this round: the DromEd **Basic Toolkit** files mirrored in
github.com/JarrodDoyle/rogue-patcher (`Resources/Basic Toolkit/`: `Cmds/*.cmd`, `Default.bnd`,
`DromEd.cfg`, `Menus.cfg`, `Docs/.../Command Help.rtf`) — the `.cmd`/`.bnd`/`.cfg` files are
**P** (real working scripts), Command Help.rtf (2000, pre-NewDark) is **S**. One researcher also
read a third-party port built on leaked LGS source; anything found only there is listed as **U**
below, and nothing from it is used in this repo.

### 7.1 Template mission

- **Template found (via the user): Thief 2 Startpack 1.1 by Brethren** (TTLG "Dromed Startpack",
  t=149664; Google Drive zip). `StartingRoom.mis` is a built NewDark mission (`WREXT`, `ROOM_DB`,
  `AIPATH`) naming stock `dark.gam`, with a lit starting room, `StartingPoint` (obj 43 at
  157.46, 37.51, −1.92), inventory, sky, and "blue rooms" of clonable stairs, primitives, liquids
  and items **P** (file read with `tools/mis_info.py`, readme read). Its readme states **no
  licence or distribution terms**: fine for local live tests, ask the author before shipping a
  demo built on it. It also bundles stock LGS `gen.osm`/`convict.osm` — keep those out of the
  repo. Usage: [`demos/startpack/`](../../demos/startpack/README.md).
- Before that: **no downloadable blank/template T2 `.mis` with reuse terms was found** by search. The Basic Toolkit only
  adds an "Open Template" menu entry for `levels\template.mis` and a commented
  `;load_file levels\template.mis` in its `StartUp.cmd` **P** — the file itself is not shipped.
  FM source repos (vfig/newbridge: Thief Gold, WTFPL; JarrodDoyle FMs: no licence) and tutorial
  demos (starforge: no terms or "package kept intact") are not usable as a redistributed base.
- `new_world` is the "empty world with the defaults" (`build_room.cmd` starts with it). Check
  your own install for a `levels\template.mis` on test day — the toolkit expects one there.
- For anything we ship, **our own template is the room we build once** (`demos/README.md` §1, by hand or by
  `build_room.cmd`), saved as `dsdemo.mis` and committed as our own content. Every further demo
  copies it and adds a DML.
- **DromEd2 EULA** (`DromEd2 License.txt`, in the same mirror) **P**: a distributed level must be
  free, name its author with a contact, and its readme must say "This level was not made and is
  not supported by Looking Glass Studios or Eidos Interactive."

### 7.2 Command scripts can build box rooms

Confirmed in toolkit files **P** unless marked:

| Need | Command |
|---|---|
| Run a script | `run .\cmds\File.cmd` (nested `run` used by the toolkit); comments start with `;` |
| Variables | `set <var> [val]`, `unset <var>`, `eval <var> <cmd with %s>`; NewDark `ifeq`/`ifneq`/`toggle` |
| Auto-run | DromEd.cfg `edit_script_StartUp .\cmds\StartUp.cmd` runs on entering edit mode |
| Key binds | `edit bind <key> "<command>"` in `.bnd`, e.g. `edit bind ins "insert_brush"` |
| New brush | `new_brush 1` = "make a cube" (toolkit bind ctrl+ins); Command Help: "identical to the last brush selected but 2,2,2" **S**; `insert_brush` clones |
| Room brush | `brush_to_room 5` = room brush around the current one, 5% bigger (stock bind shift+ins) |
| Light | `ambient 20` (Command Help, **S**), `relight_level 0` (stock bind ctrl+r) |
| Air / solid / water / flood | `set_medium 1` / `0` / `2` / `3` (current brush) |
| Move / resize / rotate | `brush_translate n`, `brush_stretch n`, `brush_rotate n`, relative steps (step size **U**). The numbers differ per command in the binds: translate 3/0 north/south, 1/4 east/west, 5/2 up/down; stretch keypad up/down = 0/3, right/left = 1/4, plus/minus = 5/2; rotate has its own set |
| Exact position | `vm_teleport x,y,z` (camera, **S**) then `brush_to_cam 2` (NewDark, **P**) — chain untested |
| Exact size | **no command found**; count stretch steps or type into the brush dialog |
| Texture | `set_brush_tx`, `set_brush_def_tx` (NewDark), `cycle_face`, `load_a_texture` **S** |
| Prefab | `load_group <file.vbr>` / `save_group` **S**; NewDark `load_group_ex` keeps textures |
| Build | `compress_br_ids`, `clear_surface_cache`, `set_lighting_mode 0`, `portalize` or `optimize`, `rooms_build`, `ai_build_path_database`, `build_ai_room_database` (toolkit `DoOpti.cmd`) |
| Save | `save_mission Done.mis` — with a filename, no dialog (toolkit `DoOpti.cmd`) |
| Load | `load_file <file>` (.mis, .cow or .gam) **S**, `dbmod_load` (NewDark) |
| Objects | `cam_marker` (NewDark), `link_objs`, `destroy_obj`, `find_obj` **S** — **no** create-from-archetype or set-property command |

Consequence: geometry (box rooms, corridors as more boxes, prefabs) and the build/save cycle are
scriptable; objects come from DML or Squirrel (`eval Object.Create(...)` via the bridge).
Prototype: `demos/cmds/build_room.cmd` (geometry, safe to rerun) + `finish_room.cmd` (room
brush, portalize, ambient, relight, rooms, AI databases, `save_mission dsdemo.mis`). The step size
of `brush_stretch` is unknown; the first run calibrates it. The player start is still placed by hand.

Hazards: `save_mission` may ask Yes/No after sim time has run (after game mode) **U**; the
toolkit's `Portalize.cmd`/`Optimize.cmd` call `DoLight.cmd`, which needs `kctools.osm` — our
script uses the plain sequence instead.

### 7.3 Extending the object database without a `.gam`

- Gamesys DML **P** (`dbmod-sample.dml`): "A gamesys dml can only affect abstract objects and
  gamesys tag blocks." Name it `dark.gam.dml` (one gamesys) or `gamesys.dml` (all), or put it in
  a `dbmods\` folder; same location rules as mission DMLs.
- `CreateArch "<parent>" "<name>" { +ObjProp … }` makes archetypes, metaproperties
  (`"MetaProperty"`) and stims (`"Stimulus"`) — T2 **1.27+**. `#schema`, `ObjName`, `ObjArch`,
  `DestroyArch*`, `QuestVar` and the EXIST/ARCH/SCR/CFG fingerprints are **1.28+**, outside our
  1.27 baseline.
- Limits: no command for new property types or link flavours (by absence); archetype ids from
  `CreateArch` are not stable (saracoth's newdark-mods comments, **P**), so instances go in by
  **name** from a mission DML, never placed by hand in a `.mis`; DromEd only sees them with
  `apply_dbmods 1`/`dbmod_load`.
- Models to copy: saracoth/newdark-mods (MIT; `#script "squirrel"` + `CreateArch`, unique name
  prefix), Xanfre/T2FMDML `MTT/` (Squirrel + `gamesys.dml`, needs 1.28), Xanfre/T2Fix
  (`dark.gam.dml`). All are mods, not FMs.
- `dbmod_log 1` (cam.cfg) writes `dbmod.log` with DML warnings/errors **P**.
- Prototype: `demos/setups/dml/dark.gam.dml`, generated from `demos/setups/gamesys.json` (`DS_RelayMarker`, `DS_Handler`, `DS_Target`).

### 7.4 Driving a real DromEd on Windows

Yes, if DromEd runs on the machine where Claude runs: Claude can write files, run PowerShell and
read `monolog.txt` there. What exists and what is missing:

1. **Game mode:** the bridge polls by itself — fully agent-driven today.
2. **Edit mode** needs one trigger per request. Options, most robust first:
   - **Key bind + injected key:** `edit bind f12 "run .\mcp.cmd"` in the `.bnd`; the agent
     rewrites `mcp.cmd` (any console/brush commands, `dbmod_load`, `script_test <bridge id>`),
     sends F12 to the DromEd window (PowerShell `WScript.Shell` `AppActivate`/`SendKeys`, or
     pywinauto), and waits for a completion marker the script writes last (`dump_cmds
     mcp_ack_<n>.txt`, the bridge's existing trick). Whether `run` re-reads a changed file each
     time and whether DromEd accepts synthetic keys (window messages vs DirectInput) are **U**.
     Foreground-lock rules may block `AppActivate` from a background process; an elevated DromEd
     blocks input from a non-elevated one; nothing works on a locked screen.
   - **Menu entry + `WM_COMMAND`:** `Menus.cfg` items run commands; if the menu bar is a native
     Win32 menu (**U**), `PostMessage(WM_COMMAND)` triggers it without focus or keystrokes.
   - **Serve loop:** one `script_test` starts a loop that blocks in
     `Debug.Command("run_sys_wait", "wait_for_request.bat")` (NewDark: "run system commands in
     file and wait for them to finish", **P**) and polls between waits. One human action per
     session, but the editor's message loop freezes ("Not Responding") while waiting — **U**,
     try on a backup.
   - Posted messages and timers in edit mode are not dispatched but saved into the mission as
     ghost messages (**P**, modders notes) — an edit-mode pump must not post messages or set timers.
3. **Startup:** DromEd.cfg `file <mission>` loads a mission at start (**P**, release notes);
   `edit_script_*` runs a command file on entering edit mode (**P**, toolkit).
4. **GUI-only steps** (brush dialog, hierarchy picks): pywinauto/UI Automation if the dialogs are
   standard Win32 (**U**); Claude computer use as last resort — it takes over the user's mouse and
   keyboard, so only on a backup mission and with the user away from the machine.
5. **Reading state back:** `monolog.txt`; `dump_cmds`, `dump_props_full`, `dump_tagblocks*`,
   `list_obj_name`/`list_obj_type`, `list_rooms`, `fpos`, `wr_dump` (worldrep, not brushes)
   (**P**, NewDark); bridge `eval`/`dump` for objects; no brush-list dump found.

### 7.5 Test-day plan (when DromEd is available)

1. `dump_cmds cmds.txt`; keep `default.bnd`/`user.bnd`/`menus.cfg` — confirms every command name
   above for this exact build.
2. `run .\dsdemo\build_room.cmd`; read the brush dialog; calibrate the stretch count (rerun
   is safe, it starts with `new_world`).
3. Place the player start, then `run .\dsdemo\finish_room.cmd` → `dsdemo.mis` (the template).
4. Bridge once: copy `DScript MCPBridge.nut`, `script_reload`, `DMCPBridge` on a Marker, note its id.
5. Trigger test: add `edit bind f12 "run .\mcp.cmd"`, let the agent send F12; if blocked, try
   the menu `WM_COMMAND` route.
6. `dbmod_load dsdemo.mis.dml` in DromEd, check the objects, then play the FM with the DML
   (`dbmod_log 1`) and frob the button.

## Sources

- openDarkEngine: https://github.com/volca02/openDarkEngine (`src/base/file/darkdb.h`,
  `src/services/database/DatabaseCommon.h`, `DatabaseService.cpp`) — P
- KCTools: https://github.com/JarrodDoyle/KCTools (`DbFile.cs`, `WorldRep.cs`, `BrList.cs`,
  `EditorScripts/Cmds/Portalize.cmd`) — P
- kc-specs: https://codeberg.org/keepers-compound/kc-specs (`MainChunks.md`,
  `patterns/tag_file/TagFile.hexpat`) — P (self-described incomplete)
- ss2map: https://github.com/toxicfrog/ss2map — S
- FMEditor devlog: https://thiefguild.com/topics/65280/fmeditor-project-update-devlog-4-object-editing — S
- NewDark `dbmod-sample.dml` via mirror in https://github.com/JarrodDoyle/rogue-patcher — P
- NewDark 1.29 docs: `modders_notes.txt`, `new_commands.txt`, `release_notes.txt` (local copy,
  not in repo) — P
- T2FMDML: https://github.com/Xanfre/T2FMDML — S
- starforge Tutorials: https://thief.starforge.co.uk/wiki/Tutorials:Contents — P
- ShockEd tutorial: https://systemshock.org/shocktut/shockedtut.htm — S
- thiefmissions.com hosting: https://www.thiefmissions.com/hosting.html — P
- FM source example: https://github.com/vfig/newbridge — S
- DromEd Basic Toolkit (cmds, binds, cfg, Command Help.rtf, DromEd2 License.txt), mirrored in
  https://github.com/JarrodDoyle/rogue-patcher (`Resources/Basic Toolkit/`) — P (.cmd/.bnd/.cfg), S (Command Help)
- saracoth/newdark-mods: https://github.com/saracoth/newdark-mods — P (files read)
- Xanfre/T2Fix: https://github.com/Xanfre/T2Fix — S
- Embracer acquisition: https://embracer.com/?p=11625 — S
- Thief Tourism DML devlog: https://jp.itch.io/thief-tourism/devlog/236650/new-build-use-a-dml-instead-of-replacing-darkgam — S
