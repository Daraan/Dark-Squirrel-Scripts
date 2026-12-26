# Assembling the demo FM

How to turn the repo files into a playable FM folder. Nothing here has run in DromEd or the game;
every step marked **VERIFY** is an assumption.

## Target layout

```
DScriptDemo/                       FM folder (zip it for distribution)
  readme.txt                       demos/fm/readme.txt (fill the TODOs)
  miss20.mis                       the template mission, renamed (see below)
  dark.gam.dml                     demos/setups/dml/dark.gam.dml (gamesys archetypes, CreateArch)
  dbmods/miss20.mis/*.dml          the station DMLs (python tools/demo_gen.py --mission miss20.mis)
  strings/missflag.str             demos/fm/strings/
  strings/titles.str
  intrface/miss20/goals.str        demos/fm/intrface/miss20/
  sq_scripts/*.nut                 the DScript files marked "yes" in the root README.md table
```

## Steps

1. **Mission.** Copy the template `.mis` and rename it `miss20.mis`:
   - **local tests:** the Thief 2 Startpack `StartingRoom.mis` (`demos/startpack/README.md`).
     The Startpack has no licence for redistribution: a package built on it is for local
     testing only, never upload it.
   - **shipping:** our own room, `dsdemo.mis` from `demos/cmds/build_room.cmd` +
     `finish_room.cmd` (not built yet). Generate the DMLs with `--template dsdemo` for it;
     its anchors are guesses until the room exists.
   - Alternative room route: a 32x32x12 air cube written straight into an unbuilt template
     `.mis` or as a `.vbr` prefab - see `docs/research/TAGFILE-FORMAT.md` section 9 on branch
     `research/tagfile-format` (not merged here).
2. **DMLs.** `python tools/demo_gen.py --template startpack --mission miss20.mis --out <FM folder>`
   writes `dbmods/miss20.mis/NN-*.dml`, `dark.gam.dml` and `apply_unsafe.json` (delete the json
   from the FM folder; it is input for `tools/demo_apply.py`). **VERIFY:** that NewDark loads
   every `.dml` in `dbmods/<mission>/` and in which order (00-base must come first, D-8).
3. **Strings.** Copy `demos/fm/strings/` and `demos/fm/intrface/`. `missflag.str` skips missions
   1-19 and marks 20 `no_briefing,no_loadout,end`. The goal in `goals.str` shows only when the
   mission sets QVar `goal_visible_0` to 1: TODO (a `DTrapSetQVar` at start, or leave goals out).
4. **Scripts.** Copy into `sq_scripts/` the `.nut` files marked "yes" in the root `README.md`
   install table. **Never** `DScript MCPBridge.nut` in a shipped build (dev tooling); for a local
   test day with the bridge, add it and remember to remove it. `DScript_ModdingTools.nut` is
   editor-only (station helpers like `DSpy`).
5. **In-game log.** `kUseIngameLog` is a `const` (`DSConfigDefault.nut`); it is `true` by default,
   which the stations need (the sinks print to the overlay). For a shipped build set the wanted
   value in `DSConfigMyFM.nut`, and drop the station `Debug=3` to `Debug=10` if the screen floods.
6. **Unsafe notes.** Ten objects carry Design Notes a DML cannot (yet) hold (`apply_unsafe.json`).
   In the game they run with the reduced note or none. For the test day open the mission in
   DromEd, run `tools/demo_apply.py --run`, then bake (`demos/setups/cmds/bake.cmd`) if the probe
   (`probe_dml.cmd`) shows the DML form cannot carry them.

## Test day without packaging

DromEd, edit mode: open the template, `run .\dsdemo\cmds\load_all.cmd`, apply the unsafe notes,
then game mode and play station by station - see `docs/demos/DEMO-PLAN.md` section 9.
