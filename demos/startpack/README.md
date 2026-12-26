# DScript demo on the Thief 2 Startpack (template)

Template: **Thief 2 Startpack 1.1 by Brethren** — `StartingRoom.mis`, a lit starting room with
two torches, a `StartingPoint` (with `VictoryCheck`), player inventory, sky settings, and "blue
rooms" below it with stairs, terrain primitives, water/slime/lava setups and common items to
clone (multibrush via the named area brushes). Download:
https://drive.google.com/file/d/1kQm3esS5YaPCYSBDeFgUFxakbfp1ekrb/view (the TTLG thread
"Dromed Startpack", t=149664, per the user; thread itself not read).

Not in this repo: the pack is not ours and its readme states **no licence or distribution
terms**. Use it freely for local live tests; before shipping a demo built on it, ask Brethren.
The pack also contains stock LGS script modules (`gen.osm`, `convict.osm`) — never copy those
into this repo.

What `tools/mis_info.py StartingRoom.mis` shows (read 2026-12-26, nothing run):

- gamesys `dark.gam` (stock, nothing to ship), file type MIS, NewDark worldrep (`WREXT`),
  rooms (`ROOM_DB`), AI paths (`AIPATH`) — already built.
- `StartingPoint` = object 43 at `157.46, 37.51, -1.92`; torches on the west wall at
  x ≈ 143.5, y ≈ 22.5 and 52.5.
- 119 concrete objects with a position; `x 0..206, y -15..130, z -16..3`.

## Use

1. Copy `StartingRoom.mis` to `<FM>/dsdemo.mis` (keep the original as the template).
2. Copy `demos/startpack/dsdemo.mis.dml` next to it, `sq_scripts/` as in `demos/README.md` §2.
3. Its objects sit in the starting room: button on the west wall between the torches
   (`143.8, 37.5, -1`), relay and HUD markers in the room, handler at `150, 37.5, 0`.
   **VERIFY** in DromEd (`dbmod_load dsdemo.mis.dml`, look, move, then fix the numbers here).
4. Startpack missions load NVScript and tnhScript (shipped in the pack); keep them for the
   pack's own objects. The DML adds `squirrel`.

Further demos: clone items from the blue rooms in DromEd, or `Create` stock archetypes by name in
a DML at positions inside the starting room or a blue room.
