# Dark Engine tag files (`.mis`, `.gam`, `.cow`, `.sav`, `.vbr`) — format notes (2026-12-26)

The goal is playable DScript demo missions with as little manual DromEd work as possible, plus a
spec for a later tool (an MCP server) that reads and modifies `.mis`/`.gam` files. Companion to
[`DEMO-MISSIONS.md`](DEMO-MISSIONS.md) (§2.1 and §7). Tools: [`tools/mis_info.py`](../../tools/mis_info.py)
(read-only) and [`tools/tagfile_write.py`](../../tools/tagfile_write.py) (byte-exact rewrite and a
box-room writer). Nothing here has run in DromEd yet.

**Tags:**

| Tag | Meaning |
|---|---|
| **V** | Verified: checked against real files with our own code |
| **S** | Open-source code (file named) |
| **D** | NewDark documentation (`modders_notes.txt`, `release_notes.txt`, `new_commands.txt`) |
| **U** | Unverified or inferred |

There is one `[leak-derived]` fact (§4, the `save_group` argument). It is not needed for any
deliverable.

**Samples** (read locally, never committed):

| Sample | What it is |
|---|---|
| Startpack | `StartingRoom.mis`. Brethren's T2 Startpack: a built NewDark mission on stock `dark.gam`, 530 chunks |
| vfig/newbridge (WTFPL, Thief Gold + NewDark) | `neato.mis` and `city_blockout.mis` (both **unportalized**), `maus_test.gam`, and the brush groups `manor_simple.vbr`, `sarcophagus.vbr`, `city_bigblocks.vbr`, `cylinder_nice_corner.vbr` |

There is **no `.cow` or `.sav` sample**, so facts about those come from sources only. The NewDark
version that saved each sample is unknown.

**Sources:**
- openDarkEngine "ODE" (GPL-2+, C++)
- KCTools (MIT, C#)
- kc-specs (MIT, ImHex patterns; "incomplete and may have inaccuracies")
- ss2map "S2M" (MIT, Lua)

KCTools and kc-specs forbid LLM-written contributions. We read them and never post there.

---

## 0. Verdict

| Route | Verdict | Evidence |
|---|---|---|
| **1. Generated `.vbr` + `load_group_ex`** | **Plausible offline, not run in DromEd; most promising.** Prototype written. | A `.vbr` is an ordinary tag file. Its brush records are fully decoded, and our encoder reproduces DromEd's own cube records byte for byte **V**. NewDark's `load_group_ex` restores textures from the group's `TXLIST` **D**. Open: which chunks DromEd *requires* in a `.vbr` (every real one has 493). **All four `.vbr` samples are Thief Gold (newbridge).** The from-scratch writer's chunk versions and `FAMILY` slots come from them, so test the T2-template variant first. |
| **2. Brush-only `.mis` (no worldrep) + `portalize`** | **Plausible offline, not run in DromEd; template-based.** | DromEd itself saves unportalized missions: newbridge `city_blockout.mis` and `neato.mis` have `BRLIST` but no `WREXT` **V**. The prototype replaces `BRLIST`/`TILIST`/`TXLIST` in such a file. A from-scratch `.mis` is *not* recommended: 55 mission chunks with mostly undocumented content. |
| **3. Patching a built `.mis`** | **Feasible for properties and names; geometry needs DromEd.** | The container round trip is byte-exact on all 8 samples **V**. Editing one `P$SymName` record changes only that chunk **V**. Any brush edit leaves `WREXT`/`ROOM_DB`/`AIPATH` stale until DromEd rebuilds them. Adding objects offline is possible in principle but fragile (§7). Keep objects in DML. |

What DromEd must still do in every route: `portalize`, then lighting, rooms and AI paths
(`relight_level 0`, `rooms_build`, `ai_build_path_database`, `build_ai_room_database` — toolkit
`DoOpti.cmd`, see DEMO-MISSIONS §7.2), then `save_mission`. Place the player start and add a room
brush if the generated file has none.

---

## 1. Container

All little-endian.

**File header**, 0x110 bytes **V S**:
- `u32 toc_offset`
- `u32 ver_major = 0`, `u32 ver_minor = 1`. All 8 samples have 0.1.
- 256 zero bytes. Zero in all samples. KCTools and ODE rewrite them as zeros.
- `DE AD BE EF` at 0x10C.

**TOC** at `toc_offset` **V S**:
- `u32 count`, then `count` × `{char name[12]; u32 offset; u32 size}`.
- `offset` points at the chunk header.
- `size` counts only the data after the 24-byte chunk header.
- The TOC is the last thing in the file, with no trailing bytes **V**.

**Chunk header**, 24 bytes **V S**: `{char name[12]; u32 ver_major; u32 ver_minor; u32 zero}`.
- The header name is byte-identical to the TOC name, including garbage **V**.
- `zero` is 0 in every chunk of every sample **V**.

**Layout as DromEd writes it** **V**:
- Chunks follow the header back to back from 0x110, with no gaps and no alignment.
- **The TOC order is not the file order.** It is a stable but unexplained order, probably a hash table **U**.
- In every sample, **13 TOC/header names carry garbage after the NUL**. Examples: `L$arSrc\0\x05\0\0\0`, `LD$Route\0\xcat\0`.
  - It is the same 13 names in every file (`L$`/`LD$` of `arSrc`, `Lock`, `Owns`, `Route`, `TPath`, plus `LD$AIDoor`, `LD$Corpse`, `LD$Weapon`) **V**.
  - The garbage bytes themselves differ from file to file (uninitialised memory **U**).
- A byte-exact writer must keep the raw 12-byte names, the TOC order and the file order.

**Round trip** **V**: `python tools/tagfile_write.py roundtrip FILE` parses the file and re-serialises it:
- header bytes verbatim
- chunks in file order, with raw 24-byte headers
- the TOC in its original order, with offsets recomputed

Results:
- `identical` for all 8 samples, including the Startpack (827 558 bytes, 530 chunks).
- KCTools' writer and ODE's writer are **not** byte-exact (KCTools zeroes padding and re-decodes strings as UTF-8; ODE sorts chunks by name and writes its header to the wrong file), **S**.
- Whether DromEd cares about chunk order is unknown **U**. Our writer keeps the order anyway.

**FILE_TYPE** chunk: one `u32` bit mask.

| File | Value | Status |
|---|---|---|
| `.gam` | 0x040200 | **V** |
| `.mis` | 0x031900 | **V** |
| `.vbr` | 0x000500 | **V** |
| `.sav` | 0x011900 | **S** (ODE `DatabaseCommon.h`) |
| `.cow` | 0x071F00 | **S** (ODE `DatabaseCommon.h`) |

Bit meanings (ODE, from DarkUtils comments; kc-specs agrees) **S**:
- 0x100 concrete objects
- 0x200 abstract objects
- 0x400 brush group / briefcase
- 0x800 terrain (COW only)
- 0x1000 mission partition
- 0x10000 concrete object tree
- 0x20000 mission data
- 0x40000 gamesys

**Parent file:**
- `.mis` and `.vbr` name their gamesys in `GAM_FILE` (`char[256]`, NUL-padded) **V**.
- `.gam` has `MAP_FILE` (`char[256]`; all zeros in the sample) **V**.
- `.sav` names its mission in `MIS_FILE` **S** (ODE).
- Load order: gam → mis → sav. Later files override earlier ones **S**.

## 2. Which chunks live where

Measured on the samples **V**. Every file of every type carries the **same 475 `P$`/`L$`/`LD$` chunks**, even when they are empty. Those are the property and relation types registered with this build. The rest differ:

**`.gam`** (`maus_test.gam`, 492 chunks) — the 475 plus:
- `FILE_TYPE`, `MAP_FILE`
- `DARKCOMBAT`, `AISNDTWK`, `AIHearStat`, `AIACS`, `AICRTSZ`, `AIGPTHVAR`, `GameSysEAX`, `DRKSET`, `BASH`
- `ObjVec`, `Relations`
- `SchSamp`, `Speech_DB`, `ENV_SOUND`, `AMAPANNO`

**`.vbr`** (all four samples, 493 chunks) — the 475 plus:
- `FILE_TYPE`, `GAM_FILE`
- `BRVER`, `BRLIST`, `TILIST`, `TXLIST`, `FAMILY`, `MBHEAD`
- `OBJ_MAP`, `ObjVec`, `Relations`
- `PHYS_SYSTEM`, `PLAYER`, `PLAYERCAM`, `AICONVERSE`, `AMAPANNO`, `CRET_SYSTEM`, `GHOSTREM`

There is no `BRHEAD`, worldrep, rooms or mission settings.

**`.mis`** (529–530 chunks) — the 475 plus the `.vbr` set without `MBHEAD`, plus:
- `MAPISRC`, `DARKMISS`, `AIPATHVAR`, `MissionEAX`, `SONGPARAMS`
- `CELOBJVAR1..3`, `CLOUDOBJVAR`, `DISTOBJVAR`, `WATERBANKS`, `RENDPARAMS`, `ENVMAPVAR`
- `SKYMODE`, `SKYOBJVAR`, `STAROBJVAR`, `WEATHERVAR`, `FOGZONEVAR`
- `SIM_TIME`, `SIM_MAN`, `HotRegions`, `MultiBrush`, `BRHEAD`, `FLOW_TEX`, `LM_PARAM`
- `CELL_MOTION`, `AMBIENT`, `SndScript`, `ScrModules`, `AIPATH`, `SCRIPTSTATE`
- `ROOM_DB`, `AI_ROOM_DB`, `ROOM_EAX`, `WEATHER`, `QUEST_DB`, `TXTPAT_DB`

Optional chunks:
- **`WREXT` only once portalized** (Startpack). Both newbridge `.mis` lack it.
- `FOG` is in `neato.mis` only.

`.cow` = mission + gamesys in one file **S** (mask). It is not measured.

**Chunk versions seen** **V** (`major.minor`):

| Version | Chunks |
|---|---|
| 0.1 | `FILE_TYPE`, `GAM_FILE`, `MAP_FILE`, `PLAYERCAM`, `PHYS_SYSTEM`, `SIM_TIME`, `CRET_SYSTEM`, `LM_PARAM`, `FOG`, `ROOM_EAX`, `QUEST_DB`, `TXTPAT_DB` |
| 0.2 | `ObjVec`, `OBJ_MAP`, `CELL_MOTION` |
| 0.4 | `PLAYER`, `ROOM_DB` |
| 0.5 | `AI_ROOM_DB` |
| 0.30 | `WREXT` (Startpack) |
| 1.0 | `BRVER`, `BRLIST`, `TILIST`, `TXLIST`, `FAMILY`, `Relations`, `MultiBrush`, `HotRegions`, `DARKMISS` |
| 1.1 | `ScrModules`, `AICONVERSE` |
| 1.2 | `AMBIENT`, `SCRIPTSTATE` |
| 1.3 | `WEATHER`, `FLOW_TEX` |
| 1.4 | `MBHEAD` |
| 1.24 | `GHOSTREM` |
| 3.4 | `AIPATH` |
| 9.124 | `BRHEAD` |
| 2.x | `L$`/`LD$`: 2.0, or 2.1 for some relations (`arSrc`, `Receptron`, `FlowContact`, `ScriptContact`, `AIDoor`) |
| 2.\<n\> | `P$`, per property (§3.1) |

`RENDPARAMS` is **1.0 in the Startpack but 2.0 in newbridge**. This matches the NewDark release note that added a "Motion DB Res" field to it **D**. A writer must copy versions from a file saved by the target DromEd, never invent them.

## 3. Record layouts

### 3.1 Properties: `P$<name>`

- No count. Records `{i32 obj_id; u32 len; u8 data[len]}` run to the end of the chunk **V S**.
- `P$` names are cut to 11 characters plus NUL (`P$AI_NCDmRs`) **V**.
- **The `minor` version is per property.** Its low 16 bits are the fixed record size:
  - `minor & 0xFFFF` equals every record's `len` in **198 non-empty `P$` chunks** across the samples **V**.
  - Examples: `P$DonorType` 2.4, `P$Position` 2.65558 = 0x10016 (22 bytes), `P$Scripts` 2.65668 = 0x10084 (132 bytes).
  - Exceptions **V**:
    - **17 = variable-length counted string**: `P$SymName`, `P$Book`, `P$BookArt`, `P$BloodType`, `P$ParticleT`, `P$TerrRep*`, `P$OTxtRepr0`, `P$AI_MotTag`, `P$AI_StandT`.
    - 0x10011 (`P$GameName`, `P$GameDesc`, `P$InvCycleO`): variable length too.
    - **≥ 1000 = an explicit layout version** (physics, doors, particles): `P$PhysType` 0x103EA, `P$PhysAttr` 0x203E9, `P$RotDoor` 0x103EA, `P$ParticleG` 1008, ….
  - KCTools switches the `P$RotDoor`/`P$TransDoor` layout on `minor` ≥ 66538/66539 **S**. ODE has the same built-in values (`ObjectService.cpp`) **S**.
  - The high word looks like a flag **U**.
- **`P$Position`**, 22 bytes **V S**:
  - `f32 x, y, z`
  - `u32 cell hint`: −1 in `neato.mis`; KCTools writes 0
  - `u16 bank, pitch, heading`, where 0x10000 = 360°
- **String properties are counted strings** (`P$SymName`, `P$Book` **V**):
  - Layout: `u32 n; char text[n]`. `n` includes the NUL, so `len = 4 + n`.
  - Example: `P$SymName` of obj 1 in `neato.mis` = `0D 00 00 00 "Default Room\0"`; `P$Book` of obj 98 in the Startpack = `0E 00 00 00 "lcscroll2.str\0"`.
  - The bytes are CP1252.
  - `P$DesignNot` (Design Notes, version 2.17) is the same by its version number. No sample has one, so this is **U**.
  - ODE's string writer gets this wrong (S2M comparison) **S**. Do not copy it.
- **`P$Scripts`**, 132 bytes **V**: `char script[4][32]; u32 dont_inherit`. Example: Startpack obj 43 = `VictoryCheck`.
- **Fixed-size labels** (e.g. `P$ModelName`, 16-byte label) are NUL-padded char arrays **S** (S2M `t2.proplist`).
- **`P$DonorType`** (int) exists on concrete obj 1 in `neato.mis` with value 0 **V**. Its meaning is not established **U**.

### 3.2 Links: `L$<rel>`, `LD$<rel>`, `Relations`

**`Relations`** **V S**:
- `size/32` names, each 32 bytes and NUL-padded.
- Relation (flavor) *n* is entry *n−1*. Example: `MetaProp` is entry 0 = flavor 1.
- 66 relations in every sample.

**`L$<rel>`** **V S**:
- No count. 14-byte records `{u32 link_id; i32 src; i32 dst; u16 flavor}`.
- **`link_id = flavor<<20 | partition<<16 | index`** **V** (all links in all samples):
  - The flavor in the id equals the record's flavor.
  - partition is 1 in missions (the source is concrete) and 0 for gamesys links. 22 concrete leftovers in `maus_test.gam` have partition 1.
  - The index is unique per relation and partition.
  - New links take max index + 1 **S** (ODE `Relation.cpp`).

**`LD$<rel>`** **V S**:
- `u32 data_size`, then one `{u32 link_id; u8 data[data_size]}` per link, **in `L$` order** **V**.
- Exceptions **V** (`maus_test.gam`; kc-specs agrees):
  - The header **lies** for `LD$arSrcDes` (says 2, records are 108 bytes) and `LD$Receptro` (says 2, records are 88 bytes). Derive the size as `(len − 4) / links − 4`.
  - Relations without data (`ControlDevice`, `PlayerFactory`, `Corpse`, `Weapon`, `RenderFlash`, …) have links but an `LD$` holding only the 4-byte header (0 or 4).
- **Name truncation:** both prefixes are cut to 12 bytes including NUL. So `L$StimSenso` pairs with `LD$StimSens`, not `LD$StimSenso` **V**.

**Archetype of a concrete object** **V S**:
- It is the `L$MetaProp` link `src = obj → dst = archetype` whose `LD$MetaProp` priority (`i32`) is **0**.
- Metaproperties use non-zero priorities (`maus_test.gam`: mostly 1024, 1032, 1040, and one 1) **V**.
- Checked on the Startpack: obj 43 → `Marker`, obj 29 → `Base Room` **V**.
- `mis_info.py` prints this per object.

### 3.3 Objects: `ObjVec`, `OBJ_MAP`

**`ObjVec`** **V**:
- `i32 min_id; i32 max_id` (exclusive), then a `(max−min)/8`-byte bitmap.
- Bit for id = `id − min_id`, LSB first.
- Default range −6144..2048 (1032 bytes). The **Startpack grew it to −18192..2400** (NewDark's raised object limits).
- A `.mis` sets **only concrete ids**, a `.gam` **only abstract ids**.
- Every object that has a `P$` record has its bit set.

**`OBJ_MAP`** **V**:
- Records `{i32 id; i32 len; char name[len]}` (`len` includes the NUL; `len = −1` means no name) run to the end.
- It holds the **archetype names of the gamesys at save time**: negative ids only, e.g. −1 `Object`, −2 `MetaProperty`, …. 4582–6764 entries. It is in `.mis` and `.vbr`, not in `.gam`.
- Probably used to re-map archetype ids when the gamesys has changed **U**. ODE and KCTools ignore it **S**.

### 3.4 Brushes: `BRLIST`, `BRVER`, `BRHEAD`, `MBHEAD`, `MultiBrush`

**`BRLIST`**:
- No count. Records run to the end of the chunk.
- Each is a 76-byte header plus 10 bytes per face, **faces only when `media ≥ 0`** (terrain brushes) **V S** (KCTools `BrList.cs`, kc-specs, S2M agree).
- Sum check: the computed sizes add up exactly to the chunk size in all 7 samples **V**.

| Off | Type | Field | Notes |
|---|---|---|---|
| 0 | i16 | id | Not sequential in `.vbr` (ids keep the source mission's numbers) **V** |
| 2 | i16 | time | Edit timestamp / creation counter **V** |
| 4 | u32 | primal | Terrain: `sides:8 \| aligned:1 \| kind:23`. kind 0 special (1 cube, 6 dodecahedron, 7 wedge), 1 cylinder, 2 pyramid, 3 corner pyramid; faces = sides+3 (+2 caps for a cylinder). E.g. 0x305 = 8-sided cylinder, 10 faces **V S**. Object brush: the object id **S** |
| 8 | i16 | tx | Terrain: the brush's texture, an index into the palette. Faces with tx −1 use it **V** (inferred from data). Area: flags; flow: flow group; room: secondary room id **S** |
| 10 | i8 | media | Room −5, flow −4, object −3, area −2, light −1. 0 solid, 1 air, 2 water, 3 flood, 4 evaporate, 5 solid→water, 6 solid→air, 7 air→solid, 8 water→solid, 9 blockable **S**, values seen **V** |
| 11 | i8 | flags | 0 in all samples **V** |
| 12 | 3×f32 | pos | Brush centre |
| 24 | 3×f32 | size | **Half size** (centre to face). Startpack: air brush 21 (z −5, half 8) has its floor at −13; solid brush 23 (z −11.5, half 1.5) spans −13..−10; brush 24 (z −9, half 1) starts at −10. They meet only with this reading **V**. S2M agrees **S**. Light brushes: brightness, hue, saturation **S** |
| 36 | 3×u16 | angle | 0x10000 = 360° **S** |
| 42 | i16 | cur_face | −1 in DromEd's cubes **V** |
| 44 | f32+… | grid | 23 bytes: `f32 line_spacing` (4.0 in the cubes **V**), `vec3 phase`, `3×u16 orientation`, `bool enabled` **S**. Garbage-looking bytes in some brushes **V** |
| 67 | u8 | num_faces | Up to 28 in NewDark (was 12) **D** |
| 68 | 4×i8 | edge, point, use_flag, group_id | `group_id` is 1 in every `.vbr` brush, 0 in missions (2 in `neato.mis`) **V** |
| 72 | 4 bytes | room EAX + 3 unknown | KCTools keeps them raw **S** |
| 76 | 10×n | faces | `{i16 tx; u16 rot; i16 scale; u16 x; u16 y}`. Scale is 16 almost everywhere (17 in `neato.mis`) **V** |

**Encoder check** **V**: the samples hold 67 axis-aligned, uniform-texture air cubes (Startpack, `city_blockout.mis`, `city_bigblocks.vbr`). `pack_brush()` re-encodes **66 of them byte for byte**, leaving aside the brush `tx` field, which the test leaves to the caller. The 67th differs only in `cur_face` = 5 (a face was selected when the file was saved).

Other brush chunks:
- **`BRVER`**: `u32` = 2 in every sample **V**.
- **`BRHEAD`** (`.mis` only), 124 bytes, matching kc-specs **V S**:
  - `char user[16]`, `char creator[16]` (e.g. "UNKNOWN", "MRYAN"), `char fullname[64]`
  - then `i32 ambient, grid_pow2, brush_pos, color_state, vbrush_info`, `bool use_grid, hots_state`, 2 pad bytes, `i32 edit_time`
  - **`brush_pos` (offset 104) is the current brush index**: 195 with 196 brushes (Startpack), 211 with 212 (`city_blockout`) **V**. A brush-list edit must keep it below the brush count. `box()` sets it to 0.
- **`MBHEAD`** (`.vbr` only): `u32 0` **V**.
- **`MultiBrush`** / **`HotRegions`** (`.mis`): name tables `{i32 max; i32 len; char name[len]; …}` **S**, 1043 bytes when empty **V**.

### 3.5 Textures: `TXLIST`, `TILIST`, `FAMILY`

**`TXLIST`** **V**:
- Layout: `i32 chunk_size; i32 tex_count; i32 token_count; char token[token_count][16];` then `tex_count` × `{u8 tokens[4]; char name[16]}`.
- `tokens` are 1-based indices into the token list, forming the directory path. Example: `01 02 00 00` + `Blubrik1` with tokens `fam`, `core_1` gives `fam/core_1/Blubrik1`.
- Entry 0 is always `null`.
- Our `pack_txlist(txlist(x)) == x` holds for all 7 samples **V**.
- ODE instead reads the first two bytes as `{one; family}` **S**. That gives the same result for every sample, because paths are always `fam/<family>`.

**Face/brush `tx`** = an index into the texture palette **V** (Startpack ids < 48 resolve to `core_1` names). Ids are not always inside `TXLIST`:
- 249 appears on sky faces (special id **U**).
- `neato.mis` uses ids 26/91/92 with a `TXLIST` holding only `null`.

So the palette may be more than `TXLIST` **U**. This matters for the `.mis` route; `load_group_ex` re-maps by name **D**.

**`TILIST`** **V**:
- `i32 count`, then one `{i32 align; {i16 frac; i16 int} scale_x; scale_y}` (12 bytes) **per terrain face, in `BRLIST` order**. `count` equals the total face count in all 7 samples.
- **It must be rewritten with every `BRLIST` change.** `scale.int` mirrors the face's scale.

**`FAMILY`** **V**:
- `u32 width = 24; u32 slots = 34;` then 34 names of 24 bytes.
- These are the loaded families, e.g. `miss11, gr, core_1, NULL…` (Startpack) and `bluet, gr, Core, CITY, …` (newbridge). Unused slots read `NULL`.
- Re-encodes byte-exact **V**.
- What the first two slots mean is unknown **U**.

### 3.6 Derived world data

These are rebuilt by DromEd; the layouts are from sources, and only the header was checked against real files.
- **`WREXT`** (NewDark worldrep, replaces `WR`/`WRRGB`) **S**: 7-u32 header `{size, version, flags, lightmap_format, lightmap_scale, data_size, cell_count}`, then cells, BSP, per-cell weather, light table and CSG tables (KCTools `WorldRep.cs`, kc-specs `WREXT.hexpat`). Version 0.30 in the Startpack **V**.
- **`ROOM_DB`** (4 bytes when there are no rooms) **V**, **`AI_ROOM_DB`**, **`AIPATH`** (4 bytes when not built) **V**. Layouts in kc-specs/ODE **S**.

## 4. The `.vbr` brush group

- **An ordinary tag file** **V S** (ODE mask): `FILE_TYPE` 0x500, `GAM_FILE`, 493 chunks (§2).
- It holds:
  - the brushes (`BRLIST`, `TILIST`, `BRVER`, group id 1 in every brush)
  - **the textures by name** (`TXLIST`, `FAMILY`)
  - **objects** with their properties and links: `sarcophagus.vbr` carries obj 439 (a door) with `P$Position`, physics, `L$MetaProp`/`StimSensor`, plus an object brush
  - `OBJ_MAP`, `ObjVec`, `Relations`, and some subsystem state (`PHYS_SYSTEM`, `PLAYERCAM` …)
- `load_group_ex` loads a group "with preserved textures"; it needs a group saved by the new DromEd "so that the vbr file contains texture information", and adds missing families to the palette **D**.
- `load_group` ("loads a vbr") and `save_group` ("saves a vbr") are the old commands **D** (pre-NewDark Command Help, Basic Toolkit).
- Both take a string argument `[leak-derived]`. This was seen in a command table in a local temp folder that also holds copies of the leaked source; it was opened by accident and nothing else was taken from it.
- Whether `save_group <file>` skips the file dialog is **U**.
- The `AutoVBR` property (`P$AutoVBR`, `char[16]` .vbr name) loads a group automatically **S** (ODE `t2-props.pldef`).

## 5. Authored vs derived

| Authored (edit these) | Derived (DromEd rebuilds; stale after a geometry edit) |
|---|---|
| `BRLIST`, `TILIST`, `TXLIST`, `FAMILY`, `BRHEAD`, `MultiBrush`, `HotRegions` | `WREXT` / `WR` / `WRRGB` (portalize; lighting is inside) |
| `P$*`, `L$*`, `LD$*`, `ObjVec`, `Relations`, `OBJ_MAP` | `ROOM_DB`, `ROOM_EAX` (`rooms_build`) |
| Mission settings: `RENDPARAMS`, `SKY*`, `FOG*`, `WEATHERVAR`, `SONGPARAMS`, `DARKMISS`, `AMBIENT`, `MissionEAX`, `QUEST_DB`, `TXTPAT_DB` | `AIPATH`, `AI_ROOM_DB` (`ai_build_path_database`, `build_ai_room_database`) |
| | `CELL_MOTION`, `LM_PARAM` (lighting settings, partly authored) |
| | Runtime state: `SIM_TIME`, `PHYS_SYSTEM`, `SCRIPTSTATE`, `PLAYER`, `PLAYERCAM`, `GHOSTREM`, `CRET_SYSTEM`, `AICONVERSE` — kept, not edited |

## 6. Binary + text: chunk classes

The format is "binary + text": a binary container, with text only inside fixed-size or counted
string fields. No chunk is a text file. All strings are CP1252 bytes.

| Class | Chunks |
|---|---|
| **Text-like** (strings in a thin binary wrapper) | `GAM_FILE`, `MAP_FILE`, `MIS_FILE` (`char[256]`); `Relations` (`char[32]` list); `OBJ_MAP` (counted names); `FAMILY` (`char[24]` slots); `ScrModules` (`char[128]` list); `SONGPARAMS`; string properties: `P$SymName`, `P$DesignNot` (Design Notes), `P$EdComment`, `P$Book`, `P$BookArt`, `P$TrapQVar`, `P$BloodType`, `P$ParticleT`, `P$OTxtRepr*` (version 2.17, counted string); labels: `P$ModelName`, `P$AutoVBR` and others at 2.16 (`char[16]`) |
| **Binary, structured** (layout known, editable) | Container, `FILE_TYPE`, `ObjVec`, `L$*`, `LD$MetaProp`, `P$Position`, `P$DonorType`, scalar `P$*`, `BRLIST`, `BRVER`, `TILIST`, `TXLIST` (mixed: binary indices + `char[16]` names), `MBHEAD`, the small settings chunks kc-specs documents (`AMBIENT`, `SKYMODE`, `WATERBANKS`, …) |
| **Opaque** (copy verbatim, or let DromEd rebuild) | `WREXT`, `ROOM_DB`, `AI_ROOM_DB`, `AIPATH`, `CELL_MOTION`, `PHYS_SYSTEM`, `SCRIPTSTATE`, `Speech_DB`, `SchSamp`, `ENV_SOUND`, `GHOSTREM`, `BRHEAD` tail, `LD$*` records of most relations, `P$*` with complex structs (`P$PhysState`, `P$AI_*`, `P$Scripts` …) unless decoded case by case |

## 7. Requirements for a safe tag-file editor

1. **Byte-exact round trip of untouched data.** Keep:
   - the 0x110-byte header verbatim
   - each chunk's raw 24-byte header (name bytes including post-NUL garbage, `major`, `minor`, `zero`)
   - the file order and the TOC order separately

   Recompute only the offsets and `toc_offset`. Proven on all 8 samples with
   `tools/tagfile_write.py roundtrip` **V**. Never decode a chunk you do not change. Never re-encode
   strings through UTF-8.
2. **Chunk versions:** never invent them. Copy `major.minor` from a file saved by the user's
   DromEd (§2 table). `P$` minors are per property and gate field layouts (§3.1). Refuse to edit a
   property whose `minor` the editor was not written for.
3. **Change one record, not a chunk.** `set_prop()` replaces or appends one `{obj, len, data}`
   record. All other chunks stay identical **V** (Startpack: `P$SymName` of obj 43 changed, 529
   chunks identical, TOC order kept).
4. **Adding an object** (concrete id *n*). Every one of these must stay consistent:
   - `ObjVec`: set bit *n*. If *n* ≥ `max_id`, grow the range and the bitmap.
   - The archetype: an `L$MetaProp` record (`flavor<<20 | 1<<16 | next index`, src *n*, dst archetype) **and** an `LD$MetaProp` record (same link id, priority 0), appended in the same order.
   - The archetype id must exist in the gamesys; check it by name via `OBJ_MAP`. A `CreateArch` id from a DML is not stable (DEMO-MISSIONS §7.3).
   - `P$Position` (22 bytes, cell hint −1 **U**). Optionally `P$SymName`, which must be unique.
   - Properties that DromEd adds when it places an object — physics (`P$PhysType`/`PhysState`/`PhysDims`/…), `PHYS_SYSTEM` entries, room membership — are **not** created by an offline editor. Whether the engine fills them in at load is **U**.

   **Recommendation: create objects with a mission DML** (engine-side, `dbmod_load`/FM load), not by tag-file surgery.
5. **Removing an object:**
   - clear its `ObjVec` bit
   - delete its records from every `P$`
   - delete every link with src or dst = *n* from `L$`, together with the matching `LD$` records (pair them by link id, not by position)
   - remove object brushes (`media −3`, `primal = n`)

   References in opaque chunks (`PHYS_SYSTEM`, `SCRIPTSTATE`, `ROOM_DB` watch lists, `AICONVERSE`) cannot be cleaned, so do it on an unbuilt file and let DromEd rebuild. Treat it as **needs DromEd afterwards**.
6. **Links:**
   - `link_id` = flavor (1-based `Relations` index) << 20 | partition << 16 | index.
   - partition = 1 if either end is concrete.
   - index = max index in that relation + 1.
   - Each `LD$` record follows `L$` order. Relations without data keep a header-only `LD$`.
   - `LD$arSrcDes`/`LD$Receptro` sizes come from the record count, not the header.
   - Chunk names are truncated to 11 characters plus NUL.
7. **Relations / property types:** you cannot add a new relation or property type offline. The set of 475 chunks is fixed by the engine build.
8. **Geometry edits** (`BRLIST`): rewrite `TILIST` (one entry per face), keep `TXLIST` consistent with the face tx ids, and keep `BRHEAD.brush_pos` below the brush count. Remove the worldrep (or work on an unbuilt file) and expect DromEd to run `portalize`, lighting, `rooms_build` and the AI databases (§5). `tagfile_write.box()` refuses portalized templates for this reason.
9. **Strings:** CP1252. Counted strings include the NUL in their count. Labels are fixed `char[16]`.
10. **Never overwrite the input.** Write a new file and keep backups. Test in DromEd before shipping.

## 8. Sketch: operations for a tag-file MCP server

Prose only; nothing is built. "Offline" means safe without DromEd. "DromEd after" means the file
loads, but DromEd must rebuild derived data (§5) before the mission plays correctly.

| Operation | Safety | Notes |
|---|---|---|
| `info` — gamesys, file type, built?, chunk count | Offline, read-only | = `mis_info.py` |
| `list_chunks` — name, version, size, class (§6) | Offline, read-only | `--chunks` |
| `list_objects` — id, name, archetype (resolved via `OBJ_MAP`), position | Offline, read-only | default / `--all` |
| `list_links(obj?)` — relation, src, dst, link data | Offline, read-only | `--links` |
| `list_brushes` — id, shape, medium, pos, size, textures | Offline, read-only | `--brushes` |
| `get_property(obj, prop)` — decoded for known layouts, hex otherwise | Offline, read-only | |
| `set_property(obj, prop, value)` on an existing object, known layout | **Offline** | e.g. rename (`P$SymName`), Design Note, position of a non-physical object. Moving a physical object: **DromEd after** (physics/room state) **U** |
| `add_link` / `remove_link` between existing objects | **Offline** for data-less or known-layout relations | id rules §7.6 |
| `add_object(archetype, pos, props)` | **Risky offline** | Prefer `import_dml` |
| `remove_object` | **DromEd after** | §7.5 |
| `import_dml(changes)` — write a `.dml` next to the mission instead of patching | **Offline** | The engine applies it at load; DromEd sees it with `dbmod_load` |
| `write_brush_group(brushes, textures)` → `.vbr` | **DromEd after** (`load_group_ex`, `portalize`) | Prototype: `tagfile_write.py box` |
| `replace_brushes(file, brushes)` on an unbuilt `.mis` | **DromEd after** (`portalize` …) | Prototype: `box --template` |
| `strip_derived` — drop the worldrep so DromEd must rebuild | **DromEd after** | Not built; whether DromEd accepts a `.mis` with `WREXT` removed is **U** (unbuilt missions simply lack it) |
| `roundtrip_check(file)` | Offline | Run before and after every write |

## 9. Prototype and test-day recipe (route 1, then route 2)

`tools/tagfile_write.py box OUT` writes one air cube, 32×32×12 (half size 16,16,6), at the origin:
- face and brush tx 1 = `fam/core_1/Blubrik1` (a name from the Startpack's palette; pick another with `--texture`)
- a `TILIST` with 6 entries
- a `TXLIST` of `null` + that texture

Variants:
- **From scratch** (`.vbr`): 9 chunks — `FILE_TYPE` 0x500, `GAM_FILE dark.gam`, `BRVER 2`, `MBHEAD`, an empty `ObjVec`, `FAMILY`, `BRLIST`, `TILIST`, `TXLIST`. Real files have 493 chunks; whether DromEd needs the empty ones is the main open question.
- **`--template T`**: copies every chunk of T and replaces `BRLIST`/`TILIST`/`TXLIST`. It refuses a portalized T and a T with non-terrain brushes.

Unit tests (synthetic data): `tests/test_tagfile_write.py`, `tests/test_mis_info.py`.

**Test day** (back up first; watch `monolog.txt`):

1. **Templates from the user's own DromEd** (T2 NewDark):
   - `new_world`
   - make one default cube (`new_brush 1`) and select it
   - `save_group tpl.vbr` (or the Save Group dialog)
   - `save_mission tpl.mis` (unportalized: do not portalize first)
   - Also build a **reference**: a 32×32×12 air cube by hand (brush dialog: position 0,0,0, size 16,16,6), `save_group ref.vbr`.
2. Generate:
   - `python tools/tagfile_write.py box box_tpl.vbr --template tpl.vbr`
   - `python tools/tagfile_write.py box box_new.vbr` (from scratch)
   - `python tools/tagfile_write.py box box.mis --template tpl.mis`
   - Compare: `python tools/mis_info.py ref.vbr --brushes` against the generated files.
3. **Route 1:** `new_world`, then `load_group_ex box_tpl.vbr`. If that works, repeat with `box_new.vbr`. Check the brush dialog (position 0,0,0; size 16,16,6 = a 32×32×12 room) and the face textures.
4. Then `brush_to_room 5`, `portalize`, place the player start, `relight_level 0`, `rooms_build`, `ai_build_path_database`, `build_ai_room_database`, `save_mission dsbox.mis`. Play it.
5. **Route 2:** `load_file box.mis`, check the brush, then the same build sequence as step 4.
6. Record what failed and the monolog lines in this file.

## 10. NewDark differences

- **Worldrep:** `WREXT` (v0.30 in the Startpack) replaces `WR`/`WRRGB`. ODE reads only the old ones; KCTools reads `WREXT` **S V**.
- **Limits:**
  - brush faces 28 (was 12); `num_faces` is a byte, so it still fits **D**
  - brush limit 16384 (was 7068); the i16 id fits **D**
  - the object id range grows (`ObjVec` −18192..2400 in the Startpack) **V**
- **`.vbr`:** the texture information that `load_group_ex` uses is NewDark-specific. Old groups lack it **D**, which suggests `TXLIST`/`FAMILY` in `.vbr` are new **U**.
- **Chunk fields added:** `DARKMISS` "Mission Game", `RENDPARAMS` "Motion DB Res" (v2.0), `STAROBJVAR` "Star Orientation" **D**. Files saved by NewDark 1.23+ are not compatible with older versions **D**.
- **`OBJ_MAP`:** not mentioned by ODE (built for the original engine). Possibly NewDark-specific **U**.

## 11. Open questions for test day

1. Does DromEd load a 9-chunk `.vbr`, or does it need all 475 empty `P$`/`L$` chunks? (Steps 3/4 answer this; if needed, the `--template` route covers it.)
2. Does `load_group_ex` place the brush at its stored position, or at the camera/cursor?
3. Is `group_id` = 1 required in a `.vbr`? Does a loaded group stay a multibrush (`dissolve_group`)?
4. Face tx semantics in a `.mis`: does tx index `TXLIST`, or a palette that also includes `FAMILY`?
5. Is `save_group <file>` dialog-free?
6. Are TOC order and the garbage in chunk names irrelevant to DromEd? This only matters for files we build from scratch.

## Sources

- openDarkEngine: https://github.com/volca02/openDarkEngine (`src/base/file/darkdb.h`, `FileGroup.cpp`, `src/services/database/DatabaseCommon.h`, `DatabaseService.cpp`, `ObjectService.cpp`, `link/Relation.cpp`, `LinkCommon.h`, `InheritService.cpp`, `material/MaterialService.h`, `scripts/thief2/*.pldef`) — S
- KCTools: https://github.com/JarrodDoyle/KCTools (`KeepersCompound.Dark/Database/File.cs`, `Chunk.cs`, `Chunks/BrList.cs`, `TxList.cs`, `Link.cs`, `Property.cs`, `WorldRep.cs`, `ObjectHierarchy.cs`) — S
- kc-specs: https://codeberg.org/keepers-compound/kc-specs (`patterns/tag_file/TagFile.hexpat`, `blocks/*.hexpat`, `MainChunks.md`) — S
- ss2map: https://github.com/toxicfrog/ss2map (`db/tagfile.lua`, `db/loaders/brlist.lua`, `objlink.lua`, `objprop.lua`, `objmap.lua`, `proplists/`) — S
- NewDark 1.29 docs: `modders_notes.txt` ("Loading Textured Group (.vbr)", limits), `release_notes.txt`, `new_commands.txt` — D
- Samples: vfig/newbridge (https://github.com/vfig/newbridge, WTFPL) `.vbr`/`.mis`/`.gam`; T2 Startpack 1.1 by Brethren (no licence; local only) — V
