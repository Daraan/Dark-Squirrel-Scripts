# Demo missions for DScript — research (2026-12-26)

Question: *"Can Claude create some simple NewDark `.gam` files to demonstrate our script demos?"*

**Short answer: partly — and a `.gam` is the wrong target.** A demo mission does not need its own
`.gam`: a `.mis` names its gamesys in the `GAM_FILE` chunk and loads the player's installed
`dark.gam`. Claude cannot produce a playable `.mis` from nothing, because the world geometry must
be portalized and lit, and only DromEd does that. Claude **can** write everything else as text:
objects, positions, scripts, Design Notes, links and quest variables, as a NewDark DML file applied
to a tiny room that a human builds once in DromEd (about 5 minutes). A prototype is in
[`demos/`](../../demos/README.md).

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
| DromEd command file (`.cmd`, `run`) | Partly, unverified | Brush, build and save commands exist, but their argument formats are unverified and no command was found to create an object from an archetype or set a property value. |
| Drive DromEd via the MCP bridge | Partly | `cmd` = `Debug.Command`, so any console command is reachable, and `eval` reaches `Object.Create`/`Property.Set`/`Link.Create`. But edit mode does not tick: every request needs a human to type `script_test <bridge id>`, and brushes can't be made from Squirrel. |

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
  lives in which file type: **not found** **U**.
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

- Thief IP: Embracer since Aug 2022 **S**. **No** rights-holder policy on fan missions, and no
  EULA or DromEd licence text, was found.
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

**One human-built room per game + one DML per demo.**

1. Human builds an empty, portalized room in DromEd once (`dsdemo.mis`, contract in
   [`demos/README.md`](../../demos/README.md)).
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
- Embracer acquisition: https://embracer.com/?p=11625 — S
- Thief Tourism DML devlog: https://jp.itch.io/thief-tourism/devlog/236650/new-build-use-a-dml-instead-of-replacing-darkgam — S
