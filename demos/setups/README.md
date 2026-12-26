# Demo setups: pre-definitions

Machine-readable form of the stations planned in
[`docs/demos/DEMO-PLAN.md`](../../docs/demos/DEMO-PLAN.md). **Draft, nothing has run in DromEd or the
game.** Placeholders are `null` or `TODO(...)`; archetypes other than `Marker` carry
`"archetype_verified": false`.

| Path | What |
|---|---|
| `<id>.json` | One manifest per station: the source of truth (plan decision D-7) |
| `gamesys.json` | Gamesys archetypes (`DS_RelayMarker`, `DS_Handler`, `DS_Target`) |
| `dml/NN-*.dml` | **Generated** mission DMLs, one per station, loaded together (D-8) |
| `dml/dark.gam.dml` | **Generated** gamesys DML (`CreateArch`); replaces the former `demos/dark.gam.dml` and `demos/setups/dark.gam.dml` |
| `dml/apply_unsafe.json` | **Generated**: objects whose Design Note a DML cannot carry, for `tools/demo_apply.py` |
| `cmds/` | DromEd command files: `load_all.cmd`, `bake.cmd`, `probe_dml.cmd` + `probe.dml`, `bridge_bind.cmd` (hand-written, `;` comments, all NOT YET RUN) |

Present: manifests `00-base` ... `11-trigger`, a DML for each. Stations 12-27 exist only as plan
text. FM skeleton (readme, strings, assembly steps): `demos/fm/`.

## Generator

Edit a manifest, then regenerate - never edit the generated files:

```bash
python tools/demo_gen.py --dstest tools/dstest/tests/test_demo_stations.nut   # repo files
python tools/demo_gen.py --template dsdemo --mission miss20.mis --out <FM folder>   # an FM folder
python tools/demo_apply.py demos/setups/dml/apply_unsafe.json                  # dry run
python tools/demo_apply.py demos/setups/dml/apply_unsafe.json --run --root <DromEd dir>
```

- `--template startpack` (default): slot `n` on the west wall of the Thief 2 Startpack at
  `x = 143.8, y = 25 + 3n, z = -1` (`demos/startpack/README.md`). `--template dsdemo`: our
  32x32x12 room, anchors in `DSDEMO_ANCHORS` (guesses until the room is built; slots 10+ on the east wall with dx mirrored).
- `dml_safe: false`: the DML gets `dml_design_note` if present (marked REDUCED), otherwise no
  Design Note and a comment; either way the full note goes to `apply_unsafe.json`.
- `tools/demo_apply.py` adds the DesignNote property when missing, then `Property.SetSimple`, then
  `reload`. VERIFY: that a note set this way is picked up after `script_reload`.
- Archetype `TODO(...)`: the object and its links are skipped with a comment. `offset: null`: no
  Position block (TODO comment).
- Output is deterministic and ASCII; `python -m unittest tests.test_demo_gen` fails when a
  committed generated file is stale.
- Smoke tests: one `DTest` per station in `tools/dstest/tests/test_demo_stations.nut`, run by
  `bash tools/dstest/run_tests.sh`. Game mode, full Design Notes, a `DemoCatcher` script on every
  `sink`/`tgt`/`light` object; steps run their `run` actions and check `expect_sink`/`expect_eval`.

Do not load the station DMLs together with `demos/startpack/dsdemo.mis.dml` (two handlers,
overlapping positions).

## Manifest schema

```jsonc
{
  "id": "02-count",                 // file name without .json; also the DML file name
  "title": "Count, Capacitor, Falloff, ResetCount",
  "station": "Count",               // <St> in object names DS_<St>_<role>
  "slot": 2,                        // wall slot (null = no wall slot, e.g. 00-base)
  "priority": "P1",                 // P1 core / release, P2 fixed-unverified scripts, P3 needs assets
  "plan": "DEMO-PLAN.md 5.2",       // section with the prose
  "requires": ["00-base"],          // stations that must be loaded first
  "status": "draft, not run",
  "objects": [{
    "name": "DS_Count_trapA",       // unique, referenced by links and Design Notes
    "archetype": "Marker",
    "archetype_verified": true,     // only Marker is confirmed (DEMO-MISSIONS.md)
    "role": "trap",                 // start | reset | trap | sink | tgt | light | sign | helper
    "offset": [4, 0, 1],            // station-relative [dx, dy, dz] from the slot anchor; null = TODO
    "position_startpack": null,     // absolute position, only for objects without a slot (00-base)
    "scripts": ["DRelayTrap"],      // "Script 0".. in order
    "dont_inherit": false,          // Scripts "Don't Inherit"
    "design_note": "DRelayTrapCount=2;DRelayTrapDebug=3",   // raw string, exactly as typed in DromEd
    "dml_safe": true,               // D-3: only letters digits = ; [ ] & + $ - . _ @ * ! , and no spaces
    "dml_design_note": null,        // optional: reduced DML-safe note for the DML when dml_safe is false
    "note": "free text"
  }],
  "links": [{"flavor": "ControlDevice", "from": "DS_Count_startA", "to": "DS_Count_trapA", "data": null}],
  "qvars": [{"name": "ds_count_x", "init": null}],      // QVars the station reads or writes
  "steps": [{                        // the test script: action and expected result
    "do": "press DS_Count_startA three times",
    "bridge": ["msg", "DS_Count_trapA", "TurnOn"],     // same action via tools/dromed.py, or null
    "run": [["msg", "DS_Count_trapA", "TurnOn"]],      // dstest actions: msg | ["reload"] | ["advance", s];
                                                       //   default: the bridge action if it is a msg
    "times": 3,                                        // repeat run (default 1)
    "expect": "sink Stage 1 twice; trap prints Stage 4X on the 3rd",
    "expect_sink": [{"sink": "DS_Count_sink", "msg": "TurnOn", "count": 2}],  // or "min"/"max"; optional "from"
    "expect_eval": [["DScript.GetQVar(\"x\")", 1]]    // Squirrel expression, expected value
  }],                                // the sink log is cleared before every step that has a run
  "checks": ["T-37"],               // T-nn this station verifies live
  "todo": ["TODO(...)"]
}
```
