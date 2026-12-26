# Demo setups: pre-definitions

Machine-readable form of the stations planned in
[`docs/demos/DEMO-PLAN.md`](../../docs/demos/DEMO-PLAN.md). **Draft, nothing has run in DromEd or the
game.** Placeholders are `null` or `TODO(...)`; archetypes other than `Marker` carry
`"archetype_verified": false`.

| Path | What |
|---|---|
| `<id>.json` | One manifest per station: the source of truth (plan decision D-7) |
| `dml/00-base.dml` ... | Hand-written mission DML fragments for the P1 stations whose Design Notes are DML-safe (D-3). One file per station, loaded together from `dbmods\dsdemo.mis\` (D-8) |
| `dark.gam.dml` | Gamesys DML: demo archetype `DS_Target` (operator target set, D-4) |

Present: manifests `00-base` ... `11-trigger`; DML fragments `00-base` ... `06-copies`
(`05-qvar` without its non-DML-safe `DTrigQVar` condition). Stations 12-27 exist only as plan text.
The DML fragments were rendered from the manifests by a one-off local script (not in the repo; the
real generator is a follow-up, plan §10). Until it exists, change a manifest and its DML together.

The DML fragments target the **Thief 2 Startpack** layout (`demos/startpack/README.md`): station
slot `n` on the west wall at `x = 143.8, y = 25 + 3n, z = -1`. Do not load them together with
`demos/startpack/dsdemo.mis.dml` (two handlers, overlapping positions).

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
    "expect": "sink Stage 1 twice; trap prints Stage 4X on the 3rd"
  }],
  "checks": ["T-37"],               // T-nn this station verifies live
  "todo": ["TODO(...)"]
}
```

Positions: the generator (follow-up, plan §10) will add `offset` to the slot anchor of the chosen
template. The hand-written DMLs already contain absolute Startpack numbers.

## Applying a manifest by hand (until the generator exists)

- DML-safe objects: use the matching `dml/<id>.dml`.
- `dml_safe: false` Design Notes: create the object from the DML (or in DromEd), then set the note
  with the bridge and reload:
  `d.call("eval", "Property.SetSimple(Object.Named(\"DS_Ops_trapRadius\"), \"DesignNote\", \"DRelayTrapTarget={<6:@DS_Target\")")`
  then `reload`. TODO(whether `Property.SetSimple` on `DesignNote` is picked up after `script_reload`).
