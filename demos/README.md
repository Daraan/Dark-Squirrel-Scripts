# DScript demo missions (prototype)

Text-only prototype for the route recommended in
[`docs/research/DEMO-MISSIONS.md`](../docs/research/DEMO-MISSIONS.md): a human builds one empty
room in DromEd once; every DScript object, Design Note, script and link comes from a DML file.

**Status: not run in DromEd or the game yet.** Lines marked `VERIFY` in the DML are guesses.

| File | What it is |
|---|---|
| `cmds/build_room.cmd` (+ `grow_*10.cmd`) | DromEd command script, step 1: `new_world`, one air cube at the origin, stretched to the room size. No save; rerun while calibrating. |
| `cmds/finish_room.cmd` | Step 2: room brush, portalize, `ambient 20`, relight, rooms + AI databases, `save_mission dsdemo.mis`. |
| `setups/dml/dark.gam.dml` | Gamesys extension (generated from `setups/gamesys.json` by `tools/demo_gen.py`): archetypes `DS_RelayMarker`, `DS_Handler`, `DS_Target` via `CreateArch`, no `.gam` shipped. |
| `startpack/` | The same demo placed in Brethren's Thief 2 Startpack `StartingRoom.mis` (template for local live tests, not redistributable without asking). |
| `dsdemo.mis.dml` | Adds the demo to `dsdemo.mis`: `DScriptHandler` marker, a button (`DStdButton`), a `DRelayTrap` with a 1 s delay, a `DHudObject`, and the `ControlDevice` links between them. Loads `squirrel.osm` itself (`#script "squirrel"`). |

What the player sees: frob the button, one second later a small copy of the button appears in
front of the camera; frob again and it disappears. With `kUseIngameLog = true`
(`DSConfigDefault.nut`) the `Debug=1` stage prints show on screen.

Needs Thief 2 NewDark **1.27+** (`Create` in DML). Untested on SS2 (archetype names differ).

## 1. Build the room (human, DromEd, once)

The DML hard-codes positions, so the room must match:

1. New mission. One **air** brush centred on `0, 0, 0`, size **32 × 32 × 12** (inside spans
   x and y −16..16, floor at z = −6). Any texture.
2. A player starting point inside the room, e.g. at `-10, 0, -4`, as in any DromEd tutorial.
3. Light: a light object, or `light_bright` for a fully lit test room.
4. Portalize / build, then **Save Mission** as `dsdemo.mis`.

Or by script: copy `cmds/*.cmd` to `<DromEd dir>\dsdemo\`, then in edit mode
`run .\dsdemo\build_room.cmd`, check size and centre in the brush dialog (adjust the number of
`grow_*` lines, rerun), place the player start by hand, then `run .\dsdemo\finish_room.cmd`.
Light comes from `ambient 20`.

Do not add the DScript objects by hand; the DML creates them. **Before saving, make sure no
object named `DScriptHandler` exists** (DScript creates one in the editor as soon as any DScript
script is on an object, e.g. the MCP bridge marker). If one is there, delete it or delete block 1
from the DML, or the mission gets two handlers. The room `.mis` names the stock
gamesys (`dark.gam`), so no `.gam` is shipped.

## 2. Install

FM folder layout (e.g. `<Thief2>/FMs/dsdemo/`):

```
dsdemo.mis
dsdemo.mis.dml          <- from this folder
dark.gam.dml            <- optional, only if the mission DML uses DS_ archetypes
readme.txt              <- must carry the DromEd EULA sentence, see below
sq_scripts/             <- the repo's .nut files marked "yes" in the root README.md install table
```

Not `DScript MCPBridge.nut` (dev tooling, never shipped).

The DromEd2 licence requires a distributed level to be free, name its author with a contact,
and carry the sentence "This level was not made and is not supported by Looking Glass Studios
or Eidos Interactive." in its readme.

Start the FM. Mission DMLs are applied at mission load (not to savegames).

## 3. Optional: bake the DML into the .mis

DromEd does not apply DMLs by default. In DromEd with `dsdemo.mis` loaded:

```
dbmod_load dsdemo.mis.dml
```

then check the objects exist (and that there is exactly one `DScriptHandler` — the editor may
have created its own) and **Save Mission** under a new name. Then do not ship the DML
next to the baked file, or the objects get created twice. (Inferred from the NewDark DML
docs, not tested.)

## 4. Check list (first run)

1. Archetype `Button` exists in the Object Hierarchy; otherwise edit `Create "Button"` in the DML.
2. Put `dbmod_log 1` in `cam.cfg`; `dbmod.log` in the game dir lists DML warnings and errors.
   `monolog.txt` / `Thief2.log`: no DML parse error, no Squirrel error.
3. Objects `DScriptHandler`, `DemoButton`, `DemoRelay`, `DemoHud` exist (`dump` via the MCP bridge,
   or the object list).
4. Frob the button: relay prints Stage 5B then 5, the HUD copy appears.
5. If the HUD copy never appears: try `DHudObject=<DemoButton object id>` instead of the name.
