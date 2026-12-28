# Changes since `DScript-2`, and how to verify them

Branch: `worktree-review-fixes` (base `DScript-2` → `cleanup-alpha` → this branch).
Scope of this document: every functional change made on top of `origin/DScript-2`, with a concrete
DromEd test recipe for each — which object, which script, which Design Note, what to do, and what
"fixed" looks like versus the old broken behaviour.

**Status of the code: statically fixed, not runtime-verified.** Nothing in this repo can be built,
linted or tested outside DromEd. Every entry below is a bug that was traced in the source and
repaired by reading; this document is the plan for proving it in the engine, not a record of a test
that already ran.

Companion documents:

| File | Purpose |
|---|---|
| `docs/review/ROLLOUT-2026-08-05.md` | Commit-by-commit rollout record and the open follow-ups |
| `docs/review/wave1/`, `docs/review/wave2/` | The full line-by-line review reports the fixes came from |
| `docs/OPEN_TASKS.md` | `T-nn` task list (rows for fixed items still say open until this branch merges) |
| `docs/KNOWN_ISSUES.md` | The user-facing subset — what a mission author must not rely on |

---

## 1. Test bed

### 1.1 Files

Copy into `<game>/sq_scripts/`:

```
DScript Core.nut
DScript General.nut
DScript SFX.nut
DScript Overlays.nut
DScript File&Blob.nut
DSConfigDefault.nut
DSConfigDefAutoTxt.nut
DSConfigFix.nut
DSConfigMyFM.nut
DScript_ModdingTools.nut      # editor only — see 1.5
DT2UndercoverWeapons.nut      # only if testing DImUndercover on Thief 2
```

`squirrel.osm` compiles every `.nut` in filename order and later definitions win, so make sure no
older `DScript.nut` / `DSEditorScripts.nut` is left in the folder — they sort *after* `DScript `
files and would replace the classes under test with v0.42a code.

### 1.2 DromEd commands

| Command | Use |
|---|---|
| `script_load squirrel` | Load the module (once per editor session) |
| `script_reload` | Recompile all `.nut`. Also the only way to refresh `Count` / `Capacitor` data slots |
| `script_test <objId>` | Sends a `Test` message to that object — the universal trigger, see 1.3 |
| `set deditor` | Makes `DEditorScripts` announce themselves |
| `edit_scriptdata` | Inspect an object's `SetData` slots and pending messages |

Errors and `print()` output go to `monolog.txt` (editor) / `Thief2.log` / `Shock2.log` (game).
Keep `monolog.txt` open in a tailing editor for every test below — most "pass" conditions are the
*absence* of a Squirrel exception line.

### 1.3 The universal trigger

Every `DBaseTrap` descendant reacts to whatever `[ScriptName]On` names. So the fastest harness is:

```
DBaseTrapOn=Test           # or DRayOn=Test, DHitScanTrapOn=Test, …
```

then in game mode `script_test <objId>`. That fires the `On` path without building a lever chain.
For the `Off` path add `[ScriptName]Off=Test2` and send it from a second trigger, or use a real
lever (`StdLever` with a `ControlDevice` link to the test object) which sends `TurnOn`/`TurnOff` —
the framework defaults.

Some classes already carry an `OnTest()` (`DTrigQVar`, `DTrapSetQVar`); for those `script_test`
runs the class's own self-check instead.

### 1.4 Debug output

```
[ScriptName]Debug=1
```

prints the numbered `DBaseFunction` stages (1–2 message match, 2X condition fail, 3 capacitor,
4 count, 5 delay, 5/6 DoOn/DoOff) plus every `DPrint` in that class. This is the primary
instrument for the `DBaseTrap` staging tests in section 4.

With `Copies` or `DTrigger` in play the debug flag is looked up under the *effective* script name:
`DRelayTrap2Debug=1` for copy 2, and the trigger side is `DRelayTrapTDebug=1`.

### 1.5 Shipping-build check

`DScript_ModdingTools.nut` is editor-only and is *not* shipped with a mission. Several fixes below
concern exactly that case, so run the whole suite **twice**: once with the file present, once with
it deleted from `sq_scripts/`. A build without it used to throw on `[ScriptName]Debug=1`.

### 1.6 Save/load

Instances are destroyed and rebuilt on load, so a large share of the fixes only show up across a
save/load cycle. Where a recipe says "save and reload", it means: quicksave in game mode, load that
save, continue the test. Do not use `script_reload` as a substitute — it sends no
`BeginScript`/`Sim` messages.

---

## 2. Priority sweep

If there is only an hour, run these — they are the fixes with the widest blast radius or the
highest risk of having broken something that used to work.

| # | Test | Section |
|---|---|---|
| 1 | `[ScriptName]Debug=1` on a build **without** `DScript_ModdingTools.nut` | 5.1 |
| 2 | Any `DRelayTrap` still relays (PostMessage default flipped) | 5.2 |
| 3 | `DTrigger` T-namespace timing — `TDelay`, `TRepeat` | 5.4 |
| 4 | Per-frame delay `[Script]Delay="3F"` On **and** Off | 4.6 |
| 5 | Per-frame registrations still tick after a save/load | 6.1 |
| 6 | `Copies=2` on any trap, and `Copies=12` | 12.2 |
| 7 | `DHudObject` / `DHudCompass` / `DObjectFaceTarget` / `DObjectPanTo` basic and `ExactRotation` rotation modes | 10.2 |
| 8 | Persistent save chain end-to-end | 14 |
| 9 | Vector parameters `<x,y,z>` anywhere | 3.11 |
| 10 | `{` distance filter with radius and box | 3.10 |

Items 3, 4, 5, 7, 8 are the ⚠ high-risk rewrites: they changed control flow, not just a typo.

---

## 3. `DCheckString` — the parameter operators

`DCheckString` is the parser behind every Design Note value. Fastest harness for the whole section:
one Marker with a `DRelayTrap`, whose relay target is the expression under test, plus `Debug=1`.

**Base object for section 3** — a Marker, `Scripts → Script 0 = DRelayTrap`, Design Note:

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=<expression under test>
```

`script_test <objId>` then prints the resolved target set. Anything that used to throw shows up as
a Squirrel error in `monolog.txt` instead of a target list.

### 3.1 Empty parameter value no longer throws

*Was:* `Foo=;` reached the operator `switch` with an empty string and indexed `str[0]`.

```
DRelayTrapOn=Test;DRelayTrapTarget=;DRelayTrapDebug=1
```

**Pass:** no exception; the parameter resolves as empty and the relay falls back to its default.
**Old:** "index out of range" in monolog on every message.

### 3.2 `[copy]` operator

*Was:* the bare literal `[copy]` indexed past the end; `returnInArray` was not propagated.

```
DRelayTrapCopies=2;DRelayTrapOn=Test;DRelayTrap2Target=[copy]DRelayTrapTarget
DRelayTrapTarget=player
```

**Pass:** copy 2 resolves to the player. **Old:** throw, or a single object where an array was
expected downstream.

### 3.3 `[|` objset hack (used inside compiled expressions)

*Was:* a 1-character parameter after `[|` indexed out of range.

```
DRelayTrapOn=Test;DRelayTrapCondition=_(_[|@Human|]_).len() > 0_
```

**Pass:** condition evaluates. **Old:** throw for short inner expressions.

### 3.4 `]` link-set operator (T-20)

*Was:* `split()` drops the leading empty token, so the two halves were indexed one off; the format
guard ran after the indexing.

```
DRelayTrapOn=Test;DRelayTrapTarget=]&ControlDevice]+TPathInit+TPathNext
```

Set up: test object → `ControlDevice` → a TrolPt; that TrolPt → `TPathNext` → a second TrolPt.

**Pass:** the second TrolPt is in the resolved set. Malformed input (`]onlyonehalf`) prints
`ERROR: ']' operator formatting is wrong` and returns an empty set instead of throwing.
**Old:** wrong half parsed, or a throw before the error message could be printed.

### 3.5 `^` closest-object operator (T-11)

*Was:* the anchor and the name were read from the wrong `split()` tokens.

```
DRelayTrapOn=Test;DRelayTrapTarget=^%^TrolPt%Guard
```

**Pass:** resolves the Guard closest to the nearest TrolPt (needs at least two guards at different
distances to be meaningful). **Old:** anchor and name swapped/shifted.

### 3.6 `$` mission constants (T-19)

*Was:* looked up `MissionsConstants` (plural s) in the const table — a name that does not exist.

Add to `DSConfigMyFM.nut`:

```squirrel
MissionConstants.MyTestValue <- 42
```

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=$MyTestValue
```

**Pass:** resolves to `42`. **Old:** fell through to the warning path and returned 0.

### 3.7 `->` property get and `->%%` anchored form (T-12)

```
DRelayTrapOn=Test;DRelayTrapCondition=->%player%AI_Alertness
```

**Pass:** reads the property off the named anchor. **Old:** `->%%` referenced an out-of-scope
variable and threw.

### 3.8 `?` random pick (T-24)

*Was:* `Data.RandInt(low, high)` is inclusive, so `RandInt(0, len())` could index one past the end;
an empty set was not guarded.

```
DRelayTrapOn=Test;DRelayTrapTarget=?@Human
```

**Pass:** fire it 30–50 times (`Repeat=50;Delay=0.1`) — never throws, and a set with no members
resolves to null rather than an index error. **Old:** intermittent "index out of range", roughly
1 in N activations.

### 3.9 `>` file operator (T-67)

*Was:* field numbering was off by one after `split()` dropped the leading token, and a failed
`FindFileInPath` fell through and opened an unvalidated path.

Create `<game>/strings/testfile.txt`:

```
MyKey="hello"
```

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=>strings/>testfile.txt>MyKey
```

**Pass:** resolves `hello`. Then point it at a file that does not exist:

```
DRelayTrapTarget=>strings/>nosuchfile.txt>MyKey
```

**Pass:** returns null quietly, no file is opened. **Old:** wrong field indexing, and a bogus open
attempt on the missing file.

Interior empty fields (`>>`) were still collapsed by `split()` here; fixed by T-117, see 13.3.

### 3.10 `{` distance/box filter — radius, box, anchor (T-94, `dfdfb55`)

*Was:* the header was parsed with `split(str, "><(,%")`. NewDark's `split()` matches the separator
as **one literal substring**, not a character set, so that call never split anything and the whole
header came back as a single token. The rewrite scans the header by hand.

Syntax: `{[<|>]radius[<|>](x,y,z)%anchor%:<objectset>` — everything before the `:` is the header,
`<` keeps what is inside, `>` keeps what is outside.

Four cases to run, each on a Marker with a handful of `@Human` around it at known distances:

```
# 1 radius only, inside
DRelayTrapOn=Test;DRelayTrapTarget={<10:@Human
# 2 radius only, outside
DRelayTrapOn=Test;DRelayTrapTarget={>10:@Human
# 3 box only
DRelayTrapOn=Test;DRelayTrapTarget={<(10,10,4):@Human
# 4 radius + box + foreign anchor
DRelayTrapOn=Test;DRelayTrapTarget={>8<(10,10,4)%player%:@Human
```

**Pass:** each returns the geometrically correct subset; case 3 must not be read as "radius 10";
case 4 measures from the player, not from the script object. A missing `)` is tolerated.
**Old:** every case returned the unfiltered set or threw in `tofloat()`.

Also verify the box no longer aliases one shared inner array: run case 3 twice in a row on
different anchors and confirm the second result is not contaminated by the first.

### 3.11 `<x,y,z>` vector operator (two fixes, same root cause)

*Was, first:* the parser split only on `<` and `,`, so the last token kept the documented closing
`>` and `tofloat()` threw `cannot convert the string`.
*Was, second:* the "fix" widened the separator to `"<,"`, which — per the `split()` semantics above
— split on nothing at all. The final form splits on `,` alone, slices the `<`, strips spaces and
drops an optional `>`.

```
DArmAttachmentPos=<0.1,-0.6,-0.43>
DArmAttachmentRot=<90, 0, 0>
DTPBaseXYZ=<-3.5,0,10
```

**Pass:** all three forms parse — with the closing `>`, without it, and with spaces around the
components. Negative and fractional components must survive.
**Old:** `cannot convert the string` from `DSubInventory.CreateHolder` via `AnchorScale`, and from
any other vector parameter.

The same class of bug was fixed in `DScript_ModdingTools.nut` in the same commit — see 3.12.

### 3.12 `DAutoTxtRepl` CSV parsing — keep-empties split (T-94, editor only)

*Was:* `AnalyzeCell` and `ImportCSVData` split on `",\n"` and `"{=}\n"`, i.e. multi-character
separators that never matched. Both parsers were written for a splitter that splits at **every**
character of the set **and keeps empty tokens** (their loops start at `i = 1` and test `!= ""`), so
the new `DSplitSet` helper does exactly that rather than reusing `split()`. (T-117 moved it into Core
as `DScript.SplitKeepEmpty`; the two call sites use that now.)

Editor-only. Needs `DScript_ModdingTools.nut` loaded and a texture-replacement CSV with

- a cell containing several comma/newline-separated entries (`AnalyzeCell`), and
- a cell starting with `{` holding `{key=value}` sub-fields (`ImportCSVData`).

**Run:** import the CSV in DromEd and dump `gDTexTable` / `gDModTable`.
**Pass:** multi-entry cells produce several entries and `{…}` cells produce a sub-table.
**Old:** each cell came back as one token, so sub-entries were silently lost.

The fourth candidate at `DScript_ModdingTools.nut:722` sits in the dead `/* DImportObj */` comment
block and was intentionally left alone.

### 3.13 `DPrint` honours `_script`

*Was:* the Debug flag was looked up under the class name, so `Copies` and `DTrigger` namespaces
could not be debugged separately.

```
DRelayTrapCopies=2;DRelayTrap2Debug=1;DRelayTrapOn=Test
```

**Pass:** only copy 2 prints. **Old:** the copy-specific flag was ignored.

### 3.14 `&%anchor%LinkKind` re-anchor (T-28, `69d3287`)

*Was:* the branch passed the char literal `'%'` to `DivideAtNext`, whose `str.find()` needs a
string — every `&%…%` value threw a type error.

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=&%OtherAnchor%ControlDevice
```

Set up: a second Marker named `OtherAnchor` with a `ControlDevice` link to object B; give the test
object its own `ControlDevice` link to a different object C.

**Pass:** the resolved target set is B only (not C). **Old:** "parameter 1 has an invalid type
'integer'" in monolog, no relay.

### 3.15 `+` combine operator keeps its first entry (T-29, `d0d2615`)

*Was:* `::split(str, "+")` already drops the leading empty token, and the code then removed index 0
anyway — the first real entry was lost, so `"+A+B"` resolved to `B` only.

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=+player+#<objId of B>
```

**Pass:** the resolved set holds both the player and B; `+player+#B+-player` leaves B alone.
Also: `DCopyPropertyTrapProperty="+RenderAlpha+Scale"` copies **both** properties, and a
`DStackToQVar` item writes its QVar when picked up (`Contained`, the first entry of its default
`DefOn`). **Old:** only the last entries arrived — the player, `RenderAlpha` and `Contained` were
silently skipped. The fix strips index 0 only when it is an empty token, so this recipe passes
whether or not the engine's `split()` keeps empties — that premise is still settled only by T-20's
check (3.4). The leading `+` is required: `#3+#5` is not a list and resolves to `3`.

### 3.16 Debug flag memo and guarded stage prints (T-142, `5028ab5` + `8dbecda`)

*Was:* with Debug off, every activation still looked the flag up through `userparams()` 4–5
times and built the Stage 1/2/4A/5 strings before `DPrint` dropped them. The flag is now looked
up once per instance and script name. Re-run 3.13 unchanged, then on the same object:

```
DRelayTrapCopies=2;DRelayTrapDebug=1;DRelayTrapOn=Test
```

**Pass:** each `script_test` prints Stage 1, 2 and 5 for the base pass only, the same lines as
before the change; with `DRelayTrapDebug` removed (plus `script_reload`) nothing prints. A
`DTrigger` subclass with `<Script>TDebug=1` prints only its T-side Stage 5. Then
`DPerformanceTest` (ROADMAP 2.3) on a Debug-off `DRelayTrap`: expect it no slower than before.
**Old:** the same output — this is a speed change; a difference in the trace is the regression to
look for. *Assumes* `userparams()` is cached per instance as the API reference says. If a DN edit
in DromEd showed up without `script_reload` before this change, it no longer does for `Debug`.
The same goes for writing `userparams()["<Script>Debug"] <- 1` from the MCP bridge: after the
first stage print it has no effect unless you also run `inst._dDebugFlags = null`.

---

### 3.17 Empty vector and box fields (T-104, `4df25a8`)

*Was:* `<x,y,z>` and the `{(x,y,z)` box split on `,` with `split()`, which drops empty fields:
`<1,,3>` lost its middle field (fewer than three left: an empty vector), and `<1,2,>` threw in
`tofloat()`. The box also read positions as `ancpos[i]` / `objpos[i]`; the engine documents only
`.x .y .z` on a vector, so it now reads them by name. Both use `DScript.SplitKeepEmpty`; an empty
field is 0, and in the box a 0 leaves that axis unchecked.

```
DArmAttachmentPos=<1,,3>
DArmAttachmentPos=<1,2,>
```

**Pass:** the first places the attachment at (1, 0, 3), the second at (1, 2, 0); no
`cannot convert the string`. With the MCP bridge: `eval` of
`DScript.SplitKeepEmpty("1,,3", ",").len()` gives 3.

Box: a Marker at the origin, `@Human` A at (1, 100, 1) (far on Y only), B at (10, 0, 10), C at
(1, 1, 1):

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget={<(5,,5):@Human
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget={<(5,5,5):@Human
```

**Pass:** the first targets A and C (y unchecked), the second only C. **Old:** the first checked
x and y (A dropped), and either form may have thrown on `ancpos[0]` — note the error text if so.
`{>(…)` box: see 3.18 (T-213).

### 3.18 `{>` box keeps what is outside on any axis (T-213)

*Was:* `{>(x,y,z)` dropped an object as soon as it was inside on **one** checked axis, so it kept
only objects outside on every axis — an object at (1, 0, 100) next to a `(5,5,5)` box was dropped.
Now `{>` drops an object only when it is inside on every checked axis (inside the box); an axis
written as 0 or left empty is not checked and counts as inside. `{<` is unchanged: inside on every
checked axis. Manual: "`<` and `>` represent the condition that the object is in / outside the
sphere / box", "Values that are 0 will be ignored".

A Marker at the origin; `@Human` A at (1, 0, 100), B at (1, 1, 1), C at (10, 10, 10), D at (1, 100, 1):

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget={>(5,5,5):@Human
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget={>(5,,5):@Human
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget={<(5,5,5):@Human
```

**Pass:** the first targets A, C and D; the second A and C (y unchecked: D is inside the x/z slab);
the third only B. **Old:** the first targeted only C.

### 3.19 `@` returns each object once (T-242, `830ea9c`)

*Was:* `GetAllDescendants` followed every `~MetaProp` path, and those links form a graph, so an
object that has a meta property both itself and through its archetype came back twice.

Archetype `Gem` with the meta property `IsLoot`; one gem object that also has `IsLoot` added
directly, and a second gem without it. A relay with `DRelayTrapTarget=@IsLoot` and a
`[me]Debug=1`-style monolog print on each gem (or `DSpy` on both). TurnOn the relay once.
**Pass:** each gem gets exactly one TurnOn. **Old:** the gem with its own `IsLoot` got two.
The `LootSounds` total (`DTotalLoot`) counts that gem's loot once. dstest: `test_dscript_library.nut`.

### 3.20 `DAutoTxtRepl` leaves `type()` alone (T-255, `06dd306`, editor only)

*Was:* `DoOn` assigned `type` without `local`, which overwrote Squirrel's root `type()`.

Any object with `DAutoTxtRepl`, no Design Note needed. `script_reload`, place it, then evaluate
`typeof ::type` (MCP bridge `eval`, or print it from a `DCompileTrap`).
**Pass:** `function`. **Old:** `bool` (or `string` with `DAutoTxtReplType`). Also check that
`DAutoTxtReplType=<entry>` still sets the texture. dstest: `test_autotxt_type.nut`.

## 4. `DBaseTrap` — staging and parameters

Base object: a Marker with `DRelayTrap`, target = a second Marker carrying a `DRelayTrap` with
`Debug=1` so you can see arrivals.

### 4.1 Runtime-created scripts get their Count/Capacitor slots (T-37)

*Was:* the constructor only initialised the data slots in the editor, so a script added at runtime
(e.g. by `DAddScript`) had no counter.

Object A: `DAddScript`, Design Note

```
DAddScriptOn=Test;DAddScriptTarget=<objB>;DAddScriptScript=DRelayTrap;DAddScriptDN=DRelayTrapCount=2;DRelayTrapOn=TurnOn
```

**Run:** `script_test <objA>`, then send B two `TurnOn`s and a third.
**Pass:** B relays twice, then stops. **Old:** the count never took effect (no data slot).
**Also check:** a save/load in the middle does not reset the counter — the fix only initialises
*missing* slots.

### 4.2 `/` ping-back reply (T-10)

*Was:* an `intern`/`inter` typo in `OnDPingBack` killed the reply path.

Object A (Marker, `DRelayTrap`):

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=//@Human
```

**Pass:** the ping-back chain resolves and the collected set is printed. **Old:** exception in
`OnDPingBack` on the first reply.

### 4.3 Condition operator at string index 0

*Was:* operator detection used truthiness on `find()`, so a condition *starting* with the operator
was treated as having none.

```
DRelayTrapOn=Test;DRelayTrapCondition===[me]
```

(i.e. an `==` at position 0). **Pass:** the comparison is performed. **Old:** treated as a plain
value → always true.

### 4.4 `==` conditions actually compare (T-21)

*Was:* the code compared against the *method* `cond2.len` instead of calling `cond2.len()`, so no
`==` condition ever matched.

```
DRelayTrapOn=Test;DRelayTrapCondition=$difficulty==2;DRelayTrapDebug=1
```

**Pass:** relays only on Expert. Flip the value to `==0` and confirm it does *not* relay on Expert
(stage 2X in the debug output). **Old:** never matched, so the trap never fired.

### 4.5 `Capacitor` vs `OnCapacitor` / `OffCapacitor`

*Was:* the per-action capacitor could override the general capacitor's decision to abort.

```
DRelayTrapOn=TurnOn;DRelayTrapOff=TurnOff;DRelayTrapCapacitor=3;DRelayTrapOnCapacitor=2;DRelayTrapDebug=1
```

**Pass:** the stricter of the two gates wins consistently in both directions — send 1, 2, 3 TurnOns
and watch stage 3 in the debug output. **Old:** the On direction leaked through on the second hit.

### 4.6 ⚠ Per-frame delay `NF` carries the On/Off action (T-70, T-65)

*Was:* the per-frame registration stored no action, so a per-frame `Off` repeat re-ran `DoOn`;
dead code sat after a `return false`.

```
DRelayTrapOn=TurnOn;DRelayTrapOff=TurnOff;DRelayTrapDelay=3F;DRelayTrapRepeat=-1;DRelayTrapDebug=1
```

**Run:** TurnOn → confirm a relay every 3rd frame, stage 5/6 alternating correctly; TurnOff →
confirm the per-frame chain now relays the **Off** message, not On; TurnOff again to stop.
**Pass:** the action that was registered is the action that fires. **Old:** Off repeats fired On.

**Then save and reload mid-repeat** — the chain must resume (see 6.1).

### 4.7 `ExclusiveDelay` no longer cancels a same-action infinite repeat (T-38)

```
DRelayTrapOn=TurnOn;DRelayTrapDelay=2;DRelayTrapRepeat=-1;DRelayTrapExclusiveDelay=1
```

**Run:** TurnOn, wait for two repeats, TurnOn again.
**Pass:** the running infinite repeat survives the second TurnOn. **Old:** the second activation
cancelled the chain it was supposed to continue.

### 4.8 Hot path: keyless scripts, slot mask, per-frame action, plain values (T-145..T-148, `lane/hot-path`)

*Was:* every message resolved every parameter, even for a script with no Design Note keys, asked
the engine four times whether Count/Capacitor slots existed, and every per-frame repeat read its
`InfRepeat` slot each frame. These are speed changes: **the trace must not change.**

1. **Keyless.** A `DRelayTrap` with no Design Note, `ControlDevice`-linked to a target with
   `DRelayTrapDebug=1`: TurnOn and TurnOff arrive; another message (`script_test`) does not. A
   second object whose Design Note holds only another script's keys (`DOtherScriptOn=Foo`) behaves
   the same.
2. **Added key.** Add `DRelayTrapOn=Foo` to the keyless object's Design Note, `script_reload`:
   Foo now triggers and TurnOn no longer does. (dstest covers a key written into `userparams()`
   at run time without a reload.)
3. **Slots.** `DRelayTrapCount=2;DRelayTrapOnCapacitor=2;DRelayTrapCopies=2;DRelayTrap2Capacitor=2`:
   identical to §4.5 and §4.1, before and after a save/load in the middle of a charge.
4. **Per-frame.** §4.6 (`Delay=1F`, On and Off repeats) unchanged, including after a save/load with
   an Off repeat running; a `DTrigger` subclass with `TDelay=1F` relays TurnOff per frame for a
   TurnOff.
5. **Speed.** `DPerformanceTest` (ROADMAP 2.3) on a no-Design-Note `DRelayTrap`: expect it faster
   than at `02f781a`; a keyed one no slower.

**Old:** the same traces. A difference is the regression to look for.

### 4.9 The inverse message always stops an infinite repeat (T-123, `4b683ee`)

```
DRelayTrapOn=TurnOn;DRelayTrapDelay=1;DRelayTrapRepeat=-1;DRelayTrapCount=1;DRelayTrapDebug=1
```

**Run:** TurnOn (uses the only charge, starts the repeat), wait for two repeats, then TurnOff.
**Pass:** "Stage 5X - Infinite Repeat has been stopped." and no more TurnOn; no Stage 4A/4X line
for the TurnOff. **Old:** Stage 4X swallowed the TurnOff and the repeat ran forever.

Repeat with `DRelayTrapCapacitor=2` instead of `Count` (two TurnOns start it; one TurnOff stops
it, no Stage 3 line), with `DRelayTrapDelay=3F` instead of `Delay=1` (per-frame repeat), and with
`DRelayTrapOffCondition=0`: **Pass** for the last one: Stage 2X, the repeat goes on — a Condition
still gates the stop on purpose. `FailChance` is skipped the same way, and a `DTrigger`'s T side
(`TCount`/`TCapacitor`/`TFailChance` with `TRepeat=-1`) too (dstest only: `tests/test_infrepeat_stop.nut`).

Review fix: a `DTrigger` subclass that passes a **bool** to `TriggerMessages` (only `DDirector` does, and
its T repeats do not relay anyway — T-211) no longer treats a repeated same action as the stop, and
no longer throws (`attempt to delete a slot from a null` with `TDelay=1F`, `cannot convert the
string` with `TDelay=1;TRepeat=-1`). dstest only (`BoolTrig` in `test_infrepeat_stop.nut`).

---

## 5. `DRelayTrap` / `DTrigger`

### 5.1 `Debug=1` on a build without the editor tools

*Was:* four call sites in Core and one in SFX called `::DTestTrap.DumpTable` unguarded.

**Run:** delete `DScript_ModdingTools.nut` from `sq_scripts/`, `script_reload`, then set
`DRelayTrapDebug=1` on any relay and trigger it.
**Pass:** debug output prints, no exception. **Old:** `the index 'DTestTrap' does not exist` on
every debug-enabled message — i.e. debugging was impossible in a shipped mission.

### 5.2 ⚠ `PostMessage` default

*Was:* `DGetParam(_script + "PostMessage", true)` was called without the explicit default reaching
the relay, so every relay silently used `SendMessage` instead of `PostMessage`.

```
DRelayTrapOn=Test;DRelayTrapTarget=<objB>;DRelayTrapDebug=1
```

**Pass:** relays arrive as before — the point of this test is that nothing *broke*. The observable
difference is ordering/recursion: with `PostMessage` the message is queued, so a relay chain that
loops back to the sender no longer re-enters within the same call.
**Explicitly test both:** add `DRelayTrapPostMessage=0` and confirm the immediate-send path still
works.

### 5.3 `Copies` + `DTrigger` double dispatch

*Was:* `DTrigger.RepeatForCopies` returned a hard-coded `true`, which made `OnMessage` dispatch
twice for `Copies >= 2`.

```
DHitScanTrapCopies=2;DHitScanTrapOn=Test;DHitScanTrap2On=Test;DHitScanTrapDebug=1;DHitScanTrap2Debug=1
```

**Pass:** each copy fires **once** per message. **Old:** duplicate `DoOn` per copy.

### 5.4 ⚠ `DTrigger` T-namespace timing — the trigger side now has working delays

*Was:* `TriggerMessages` passed the action as a string, which defeated every action-dependent
branch in `DCheckParameters`, and no timer handler matched the `T`-suffixed timer names. Net
effect: `TDelay`, `TCapacitorFalloff` and per-frame `T` repeats had **never** fired.

On a `DHitScanTrap` (or any `DTrigger` descendant):

```
DHitScanTrapOn=Test;DHitScanTrapFrom=[me];DHitScanTrapTo=player
DHitScanTrapTDelay=3;DHitScanTrapTRepeat=2;DHitScanTrapTDebug=1
DHitScanTrapTOn=TurnOn;DHitScanTrapTarget=<objB>
```

**Pass:** on a hit, the TurnOn arrives at B after 3 seconds and repeats twice more. Add
`DHitScanTrapTCapacitor=3;DHitScanTrapTCapacitorFalloff=2` and confirm the falloff timer fires under
the `T` name (with `DHitScanTrapTDebug=1`, the T capacitor count drops back between hits). This
needed the T-134 fix (§12.6): before it, no T capacitor was ever charged.
**Old:** nothing arrived at all — the delayed branch was scheduled under a name no handler matched.

**Save/load during a pending `TDelay`:** the delayed chain must survive (the new `OnBeginScript`
override re-registers per-frame `T` repeats). This is the riskiest single change in the branch.

**Also confirm:** a delayed T action *relays the trigger messages* — it must not call the trap's own
`DoOn`/`DoOff` (that would re-run the raycast).

### 5.5 `TSingleOff` is its own message (T-249, `142aa76`)

*Was:* `TriggerMessages` treated every string but "off" as On.

A Marker with `DObjectPanTo` and a lamp B:

```
DObjectPanToTarget=player;DObjectPanToTSingleOff=TurnOn;DObjectPanToSingleOffTarget=<B>
DObjectPanToTOn=TurnOff;DObjectPanToOnTarget=<B>
```

TurnOn the Marker and wait until it faces the player. **Pass:** B turns on. **Old:** B got TurnOff.
Leave `DObjectPanToTDelay` out here; the delayed case is 5.6.
dstest: `test_trigger_singleoff.nut`.

### 5.6 A delayed `TSingleOff` keeps its name (T-273, `edc51b4`)

*Was:* the delay timer and the per-frame key stored only On/Off, so a delayed `SingleOff` sent `TOn`.

The rig of 5.5 plus `DObjectPanToTDelay=2`: B turns on about 2 s after the Marker faces the player.
Save during the delay, load: B still turns on. **Old:** B got TurnOff. Repeat with
`DObjectPanToTDelay=10F` (a per-frame repeat, B is switched on every 10th frame).
dstest: `test_trigger_singleoff_delay.nut`.

---

## 6. `DScriptHandler` (`::DHandler`)

### 6.1 ⚠ Per-frame chain restarts after a save/load (T-33 area)

*Was:* registrations were rebuilt from `SetData` on load, but the pending `PostMessage` that drives
`OnDoUpdates` does not survive a save — so the registry existed and never ticked again.

```
DRelayTrapOn=TurnOn;DRelayTrapDelay=3F;DRelayTrapRepeat=-1;DRelayTrapDebug=1
```

**Run:** TurnOn, confirm ticking, quicksave, load the save.
**Pass:** ticking resumes. **Old:** silence until the next `script_reload`.

### 6.2 `MissionInitialized` spelling (T-33)

*Was:* written as `MissionInizialzed` at both read sites, so the mission-start init guard never
matched what was stored.

**Run:** start a fresh mission with any `DTrapSetQVar` carrying `InitValue`, note the QVar, then
load a *later* save of the same mission.
**Pass:** the init runs exactly once per mission, not on every load. Check with
`edit_scriptdata` that the flag slot is set. **Old:** the guard was inert.

### 6.3 Hash-key collisions (T-36)

*Was:* `CreateHashKey` concatenated without a separator, so IDs ≥ 10000 or negative archetype IDs
could alias.

**Run:** in a mission with high object IDs (10000+), register two different per-frame consumers —
e.g. two `DHudObject`s on different objects.
**Pass:** both tick independently. **Old:** one silently replaced the other's registry entry.

### 6.4 `PerMidFrame` guards `DHudObject` (T-39)

**Run:** run any per-mid-frame consumer in a mission **without** a `DHudObject`.
**Pass:** no exception per frame. **Old:** a missing reference threw on every frame.

### 6.5 ⚠ Per-mid-frame subsystem survives a toggle-off/on cycle

*Was:* `PerMidFrame_DeRegister` left a detached `FrameUpdater` entry behind, so the next
`PerMidFrame_Register` attached to a dead updater — the whole subsystem froze.

```
DHudObjectOn=FrobInvEnd
```

**Run:** frob the item on, off, on again. Better: toggle it three times.
**Pass:** the HUD object still updates after the second and third activation. **Old:** it froze
after the first off — and took every other per-mid-frame consumer with it.

### 6.6 `DeRegisterAll` under `Copies`

*Was:* self-calls were unqualified, so during the `Copies` recursion `this` was the trap instance
rather than the handler.

```
DHudObjectCopies=3;DHudObjectOn=FrobInvEnd;DHudObjectOff=Test
```

**Run:** activate, then `script_test` to deregister all copies.
**Pass:** clean deregistration. **Old:** throw on the second copy.

### 6.7 Overlay naming and removal

- `NewOverlay` with `multiple=true`: create three overlays with the same base name.
  **Pass:** the names disambiguate without losing a character each time.
- `EndOverlay` by class: end an overlay by class and re-create it.
  **Pass:** it comes back. **Old:** a stale `OverlayHandlers` entry blocked the re-creation.

---

## 7. QVar system

### 7.1 First QVar lookup in a fresh campaign (T-34 area)

*Was:* `_GetQVarType` called `BinGetTable(kSharedBinTable)` without `BinExists`.

**Run:** brand-new game (not a save), first mission, any `DTrapSetQVar`:

```
DTrapSetQVarOn=Test;DTrapSetQVarName=TestVar;DTrapSetQVarOperation=VAL+1;DTrapSetQVarDebug=1
```

**Pass:** `script_test` sets the QVar without an exception. **Old:** threw on the very first lookup
of a fresh campaign.

### 7.2 Mission-Bin cleanup key (T-34)

*Was:* `SetQVar` wrote the mission Bin index under one key and the `OnBeginScript` cleanup looked
for another, so mission-scoped Bin tables were never purged.

**Run:** set a non-scalar QVar with `DTrapSetQVarTableKey=...` in mission 1, finish the mission,
enter mission 2.
**Pass:** the mission-scoped table is gone in mission 2. **Old:** it leaked across missions.

### 7.3 `DeleteQVar` with the default type

*Was:* the default `type = null` was compared relationally (`null < int` throws in Squirrel).

```
DTrapDeleteQVarOn=Test;DTrapDeleteQVarName=TestVar
```

**Pass:** deletes without an exception, with and without an explicit `Type`. **Old:** threw
whenever `Type` was omitted.

### 7.4 `DTrigQVar` actually subscribes (T-30, plus the registration bug)

*Was, registration:* `OnBeginScript` passed `kReturnArray` in the `DN` slot and fell back to a
non-existent `QuestVar` property — the class **never subscribed to anything**.
*Was, recursion:* `CheckQuest` called `RepeatForCopies(::callee(NAME,NEW,OLD))` — invoking the
callee immediately, discarding the arguments, and recursing without bound (T-30).

```
DTrigQVarName=TestVar;DTrigQVarCondition=NEW>5;DTrigQVarTOn=TurnOn;DTrigQVarTarget=<objB>;DTrigQVarDebug=1
```

Drive the QVar from a second object:

```
DTrapSetQVarOn=Test;DTrapSetQVarName=TestVar;DTrapSetQVarOperation=VAL+1
```

**Run:** `script_test` the setter six times.
**Pass:** B receives a TurnOn once the value passes 5, and DromEd does not lock up.
**Old:** either nothing happened (no subscription) or an unbounded recursion on the first change.

Also: `script_test <DTrigQVar obj>` runs the class's own `OnTest`, which calls
`CheckQuest(null, "123", 456)` — a fast smoke test that the name gate accepts a null name.

### 7.5 `DTrigQVar` name gate accepts `*`, `+`lists and mixed case

```
DTrigQVarName=*                      # all QVars
DTrigQVarName=+TestVar+OtherVar      # a list
DTrigQVarName=testVAR                # case-insensitive match
```

**Pass:** all three forms subscribe and fire. **Old:** only a single exact-case name matched, and
in practice not even that (see 7.4).

### 7.6 `DTrapSetQVar` details

| Fix | Design Note | Pass |
|---|---|---|
| Operation fallback stays raw | `DTrapSetQVarOperation=VAL+1` | Compiles once, not twice — the value increments by 1 |
| `doinit == 0` accepted | `DTrapSetQVarInitValue=0` | The QVar initialises to 0, not "unset" |
| Documented empty form assigns | `DTrapSetQVarOperation=""` | Assigns the empty value instead of comparing |
| `TrapQVar` pair loop bounds-checked | `Trap → QVar` property with an odd number of tokens | Warns, does not throw |
| `OnSim` inits once per mission | Any `InitValue`, save+load mid-mission | Init runs at sim start only, once |

### 7.7 `DTrapDeleteQVar` cache sentinel

```
DTrapDeleteQVarOn=Test;DTrapDeleteQVarName=TestVar;DTrapDeleteQVarCache=1
```

**Pass:** a cached-then-restored QVar round-trips; the `[null]` sentinel is written correctly.

### 7.8 Dead notification path removed (T-64)

`SetQVar` had an unreachable `::DHandler.Extern.DQVarHandler.QuestChange` line after a `return`.
Nothing registers a `DQVarHandler`; the live path is `DScript.Quest.QuestChange`.
**Pass:** QVar change notifications still reach `DTrigQVar` (covered by 7.4). Nothing else to test —
the deleted line never ran.

### 7.9 `DeleteQVar` reaches the engine `Quest` service (T-120, `0b6c61a`)

*Was:* inside the `DScript` table a bare `Quest` resolves to `DScript.Quest` — the QVar trigger
registry — so `DeleteQVar` threw "the index 'BinExists' does not exist" on every call, with or
without a `Type`. 7.3 and 7.7 could not pass before this fix.

```
DTrapSetQVarOn=Test;DTrapSetQVarName=TestVar;DTrapSetQVarOperation=VAL+1;DTrapSetQVarDebug=1
DTrapDeleteQVarOn=Test;DTrapDeleteQVarName=TestVar;DTrapDeleteQVarDebug=1
```

Two objects, one Design Note each. **Run:** `script_test` the setter twice (TestVar = 2), the
deleter once, the setter once more.
**Pass:** no exception, and the last set starts from an unset QVar (TestVar = 1, not 3).
**Old:** the throw above, QVar untouched.

### 7.10 Campaign-blob QVars notify and are stored once (T-124, `e87b4e0`)

*Was:* `SetQVar`'s `kCampaignBlob` case had no `break`. It also wrote the blob via
`Quest.Set`, and its `return` skipped `DScript.Quest.QuestChange`.

```
DTrigQVarName=blobvar;DTrigQVarTOn=TurnOn;DTrigQVarTarget=<objB>;DTrigQVarDebug=1
```

Write the blob from the MCP bridge (`d.call("eval", 'DScript.SetQVar("blobvar", blob(4), -5)')`)
or from any test script.
**Pass:** B receives a TurnOn; `Quest.BinExists("blobvar")` is true and `Quest.Exists("blobvar")`
is false. **Old:** no TurnOn, and a plain QVar `blobvar` existed next to the bin.

**First write of a new blob.** Run the write once more under a name that has never been set
(`"blobnew"`, after checking `Quest.BinExists("blobnew")` is false). `SetQVar` first reads the
old value through `GetQVar` → `Quest.BinGet`, without a `BinExists` check. The API reference
says `BinGet` returns null when no data exists. **Pass:** no script error in `monolog.txt`, and
the bin exists afterwards. A script error here means the reference is wrong: guard that
`BinGet` with `BinExists`.

---

## 8. `DScript` library helpers

Exercised through the operators, but each has a direct probe:

| Helper | Fix | Probe (Design Note on a `DRelayTrap`, `On=Test`) | Pass |
|---|---|---|---|
| `ArrayToString` | guard empty array | any operator that resolves to an empty set with `Debug=1` | prints empty, no `ar[-1]` throw |
| `FindClosestObjectInSet` | null-seeded `minDist` instead of an 8000 sentinel | `Target=^@Human` with the nearest human > 8000 units away | still finds it |
| `ObjectsInNet` | `find() == null`, and a precedence bug in the recursion condition (T-22, T-23) | `Target=&<ControlDevice` on a branching link net | full net returned, including the object at index 0 |
| `ObjectsInPath` | same `find()` class of bug | `Target=&-TPathNext` along a patrol path | full path |
| `ObjectsLinkedFromSet` | `onlyfirst` on an empty set returns `[]` (T-25) | `Target=]?@Human]^+TPathInit` where the set is empty | empty result, no throw |
| `DGetStringParamRaw` | null compare instead of `>= 0` | a sub-parameter at index 0 of a value string | found |
| `_tempstore.APPEND` | array/string branches return the appended result | a compiled expression using APPEND | returns the appended value, not null |

**T-216 `CONTAINED()` in expressions** (f020b76). A chest C holding an object I (Contains link), a light L,
and a trap with `DRelayTrapCondition="_CONTAINED(<I>,<C>)";DRelayTrapTarget=<L>` (object ids).
TurnOn. **Pass:** L goes on; after removing the Contains link (and `script_reload`) it stays off.
Then `_CONTAINED(<I>)` (any container). **Pass:** L goes on while I is in any container. This one
rests on `Container.IsHeld` accepting `OBJ_WILDCARD`, which dstest only assumes. **Old:** a script
error on every TurnOn. Also run one `DInventoryMaster` pick-up/drop round: no `ECONTAIN` or
`eContainType` error in `monolog.txt`. dstest: `test_contained.nut`.
With the MCP bridge, also eval `ECONTAIN_NULL` (**Pass:** 2147483647) and
`eContainType.ECONTAIN_NULL` (records whether that enum exists in the engine).

---

## 9. `DScript General.nut`

### 9.1 `SafeDevice`

*Was:* `OnTweqComplete` cleared `FrobInert` for **any** completed tweq.

**Run:** an object with both a joints tweq and another tweq type, `SafeDevice` attached.
**Pass:** `FrobInert` clears only when the *joints* tweq completes. **Old:** an unrelated tweq
unlocked the device early.

### 9.2 `DStdButton`

| Fix | Setup | Pass |
|---|---|---|
| `TRAPF_INVERT` applied before the NOON/NOOFF filter | Button with `Trap Control Flags → Invert` plus `No On` | Both flags now have an effect — inverted then filtered |
| `OnEndScript` chains `base.OnEndScript()` | Destroy the button object while a per-frame registration is live | Registration is removed; no leaked entry in `::DHandler` |
| `ButtonPush` honours Condition | `DStdButtonCondition=$difficulty==2` | The button refuses to act below Expert |
| `OnPhysCollision` tests the button's own Submod | Collide something with the button | Reacts to its own sub-model, not the collider's |
| `DarkGame.FoundObject` gated to Thief | Same button under **SS2** | No exception |

### 9.3 `DHitScanTrap` (T-15)

Setup: object A with `DHitScanTrap`, a wall or crate between A and the target.

```
DHitScanTrapOn=TurnOn;DHitScanTrapOff=TurnOff
DHitScanTrapFrom=[me];DHitScanTrapTo=player
DHitScanTrapHitMsg=TurnOn;DHitScanTrapTarget=<objB>;DHitScanTrapDebug=1
```

| Fix | What to do | Pass | Old |
|---|---|---|---|
| `DoOff(DN)` arity | Send TurnOff | No exception | "wrong number of parameters" on every TurnOff |
| `TOnResult` defaults to `"34"` | Leave `TOnResult` unset, break the beam with an AI, then with a crate | Any hit sends the TurnOn, as documented | The documented default did not work |
| `CameraToWorld` gets a vector | `DHitScanTrapFrom=player` and aim at something | No exception | three floats threw |
| `vrom` → `vfrom` (T-15) | `DHitScanTrapFrom=<1,2,3>` (a vector From) | Works | Threw at the assignment |
| Per-activation `hobj`/`hloc`; `HitMsg` only on a real hit | Fire once into empty space, then at an object | The `HitMsg` goes out only for the real hit | Stale target from the previous cast, or a message to object 0 |
| `ignore_set` restores the original RenderType | `DHitScanTrapignore_set=@Human` then look at those AIs | Their original render type is restored (or the property removed if it was never there) | Forced to 0 |
| `AutoOff` uses `DStopInfRepeat()` | `DHitScanTrapAutoOff=1;DHitScanTrapCount=3;DHitScanTrapFailChance=50` | Auto-off does not consume Count or re-roll FailChance | It burned both |
| `Triggers` resolves names | `DHitScanTrapTriggers=+Guard+Crate` (names, not IDs) | Only those objects trigger the TurnOn | Name strings never matched |

`DHitScanTrapIgnoreSet` is the 0.81 spelling; the old `DHitScanTrapignore_set` still works, and
`IgnoreSet` wins when both are set (T-172).

### 9.4 Utility traps (T-47, T-48)

**`DCopyPropertyTrap` — missing `Property` parameter**

```
DCopyPropertyTrapOn=Test;DCopyPropertyTrapSource=player;DCopyPropertyTrapTarget=[me]
```

(deliberately omitting `Property`.) **Pass:** a clear diagnostic in monolog. **Old:**
`Property.CopyFrom(to, null, source)` with a null property name.

**`DAddScript` archetype clause (T-47)**

```
DAddScriptOn=Test;DAddScriptTarget=<obj>;DAddScriptScript=DRelayTrap
```

on a target whose **archetype** already carries a `Script 3` value.
**Pass:** the script is added only if the object's own `Script 3` differs from the inherited value.
**Old:** any truthy archetype string was accepted and the add was skipped.

**`DStackToQVar` (T-48)**

```
DStackToQVarOn=Test;DStackToQVarVar=MyStack;DStackToQVarCopies=2;DStackToQVar2Var=OtherStack
```

**Pass:** copy 2 writes `OtherStack` — the parameter is read via `_script`, not the hard-coded
`DStackToQVarVar`. Also: with nothing matching on the player, `GetObjOnPlayer` returns 0
(`OBJ_NULL`) instead of an undefined value.

### 9.5 Undercover suite (T-16, T-31, T-41, T-42, and the `_script` bug)

Thief 2, an inventory item with `DImUndercover`, a few `@Human` AIs.

```
DImUndercoverOn=FrobInvEnd;DImUndercoverTarget=@Human;DImUndercoverMode=1;DImUndercoverDebug=1
```

| Fix | Test | Pass | Old |
|---|---|---|---|
| T-41 `&` not `|` | `Mode=1` (hearing only) | **Only** hearing is reduced — vision, investigate and suspicious modes untouched | Every mode always applied, regardless of `Mode` |
| Same, other bits | `Mode=2`, `Mode=4`, `Mode=8` in turn | Each applies exactly one effect; `Mode=9` applies 1+8 | — |
| T-42 meta branch nesting | `DImUndercoverUseMetas=1;Mode=3` | Only `M-DUndercover1` and `M-DUndercover2` are added; modes 16/32 are evaluated per target | The meta branch was nested against the alertness check |
| T-31 `DoOff` recursion | Frob the item a second time to toggle off | Clean toggle-off | `::callee(DN)` — unbounded recursion, DromEd hang |
| `_script + "UseMetas"` | `DImUndercoverCopies=2;DImUndercover2UseMetas=1` | Copy 2 reads its own parameter | It read the hard-coded `DNotSuspAIUseMetas` |
| T-16 `::PlayerID` | Damage an AI carrying `DNotSuspAI` | No exception | `::PlayerID` was *called* as a function |

**Prerequisite check:** modes that add `DNotSuspAI` need a free `Script 3` slot on the AI, otherwise
the script falls back to the `M-DUndercover8` metaproperty and prints a warning. Create the
`M-DUndercover1/2/4/8` metaproperties before testing `UseMetas=1`.

For the weapon side on Thief 2, `DT2UndercoverWeapons.nut` must also be in `sq_scripts/`.

### 9.6 `DModelByCount` (T-18)

*Was:* called `::StackToQVar` through the root table instead of the inherited method.

Stackable item (e.g. broadhead arrows) with `DModelByCount` and `CfgTweqModels` models 0–4.
**Pass:** picking up more of the item changes the model per stack count. **Old:** exception on the
root-table lookup.

### 9.5 Script defects outside the core (T-170..T-172, 2026-12-24)

**T-170 `DDrunkPlayerTrap` on SS2.** In SS2 DromEd, give a marker `DDrunkPlayerTrap` with the
Design Note `DDrunkPlayerTrapLength=5`. Link a button to it with `ControlDevice` and frob the
button in game mode. Expect: the player moves slower and sways for 5 s, then recovers, with no
errors in `Shock2.log`. Old: a script error is expected on TurnOn (not observed; `DrkInv` is the
Thief service). Repeat in Thief 2:
same behaviour, using DrkInv.

| Fix | What to do | Pass | Old |
|---|---|---|---|
| SS2 speed control | SS2: TurnOn, wait, TurnOff | Slower while drunk, normal speed after TurnOff | Script error expected on TurnOn and TurnOff |
| Thief unchanged | T2: same | Same as before | — |

**T-171 `DDumpModels` keys.** In DromEd, put `DumpModels.txt` (one model name per line, e.g.
from `dir /b obj\*.bin`) in the FM or game folder. Give a marker `DDumpModels`.

| Fix | What to do | Pass | Old |
|---|---|---|---|
| Prefixed keys | `DDumpModelsFirst=2;DDumpModelsMaxModels=5`, then `script_test <id>` (`OnTest` calls `DoOn`) | 5 models, starting from the 3rd line | Prefixed keys ignored: every model in the file |
| Bare keys still work | `First=2;MaxModels=5` | Same 5 models | Same |
| Prefixed wins | `MaxModels=50;DDumpModelsMaxModels=5` | 5 models | 50 |

Do not test `Screenshots=1` until T-173 is fixed.

**T-172 `DHitScanTrap` IgnoreSet.** Use the §9.3 setup (`DHitScanTrapFrom=[me];DHitScanTrapTo=player`,
a TurnOn to `<objB>` on a hit) and put a crate between the trap and the player.

| Fix | What to do | Pass | Old |
|---|---|---|---|
| `IgnoreSet` | `DHitScanTrapIgnoreSet=<crate>` and fire | The beam passes the crate; the crate keeps its render type afterwards | The crate blocks the beam |
| `ignore_set` unchanged | `DHitScanTrapignore_set=<crate>` | Same pass | Same |

---

### 9.7 `DGoMissing` marker is finished (T-217, `21d88c6`)

*Was:* `Object.EndContact` right after `Object.BeginCreate`; the `Object` service has no such method.

A frobbable loot object with `DGoMissing`; frob it in game mode, out of sight of any AI.
**Pass:** no script error; a `MissingLoot` marker is at the object's old place with
`SuspObj` type `blood`, and `missingloot` 2 s later. **Old:** a script error at the frob, the type
stayed `blood` and each further frob made another marker. dstest: `test_gomissing.nut`.

### 9.8 `DStdButton` press records its source (T-248, `847db49`)

*Was:* a press bypasses `DBaseFunction`, so `SourceObj` kept the sender of the last message.

A button with `DStdButton` and `DStdButtonToQVar=presser`. Frob it, then evaluate
`Quest.Get("presser")`. Then shoot the button part with an arrow and evaluate again.
**Pass:** the player id after the frob, the arrow id after the shot. **Old:** an unrelated or empty
id. With the arrow also check that `DStdButtonTarget=[culprit]` reaches the player.
dstest: `test_button_source.nut`.

### 9.9 `DNotSuspAI` reads the damage culprit (T-254, `dd2c522`)

*Was:* `[culprit]` was resolved from the sender of the last message.

An AI with `DNotSuspAI` while disguised (its `AI_Team` set to 0 by `DImUndercover` mode 8). Hit it with the
sword; repeat with an arrow. **Pass:** `AI_Team` returns to the old value both times. Damage from
another AI leaves it at 0. **Engine check:** if the arrow case fails, the culprit is the arrow and it
has no `~CulpableFor` link to the player. dstest: `test_notsusp_culprit.nut`.

### 9.10 `DCompileTrap` without code (T-263, `dbaaf4a`)

A Marker with `DCompileTrap`, Design Note `DCompileTrapOn=Test` (no `Code`); `script_test` it.
**Pass:** monolog prints `ERROR: DCompileTrapCode is not set.` **Old:** nothing happened.
dstest: `test_compiletrap_nocode.nut`.

## 10. `DScript SFX.nut`

### 10.1 `DRay`, `DArmAttachment`, `DObjectPanTo`, `DDirector`

**`DRay`** — object A, target B, a `ParticleBeam` archetype:

```
DRayOn=TurnOn;DRayOff=TurnOff;DRayFrom=[me];DRayTo=<objB>;DRaySFX=ParticleBeam
```

| Fix | Test | Pass | Old |
|---|---|---|---|
| Link parse guarded | Give the object an unrelated `ScriptParams` link, or one with empty data | No crash in either direction | Both DoOn and DoOff crashed |
| Already-present check compares a string | TurnOn twice | Second activation is a no-op, no exception | `tointeger()` on `"ParticleBeam"` threw on every re-trigger |
| `DoOff` destroys the effect | TurnOff | The effect object is gone (check the object list) | Its destroy call sat in a comment — one leaked object per activation |
| `_script + "From"` | `DRayCopies=2;DRay2From=player` | Copy 2 uses its own From | Hard-coded `DRayFrom` |

**`DArmAttachment`** — a weapon with

```
DArmAttachmentOn=InvSelect;DArmAttachmentUseObject=0;DArmAttachmentModel=<model>;DArmAttachmentPos=<0.1,-0.6,-0.43>
```

**Pass:** cycling weapons repeatedly leaves exactly one dummy attached. Check the object count
after 10 `InvSelect`s. **Old:** one leaked dummy per selection.

**`DObjectPanTo` (T-35)** — a camera/object panning to a target:

```
DObjectPanToOn=TurnOn;DObjectPanToTarget=player;DObjectPanToSpeed=3;DObjectPanToInterval=0.1;DObjectPanToViewer=[me]
```

| Fix | Test | Pass | Old |
|---|---|---|---|
| T-35 timer handle stored under `"Active"` | Start a pan | The re-armed timer is tracked; the pan continues | The handle was passed as the data *name* |
| Float-interval mode resumes after load | Start a pan, quicksave, load | Pan resumes | A stale `"Active"` slot blocked the re-arm |
| T-49 viewer removal after the loop | Two viewers, one finishing before the other | Both complete; the offset stays in sync | The `foreach` mutation skipped an element |
| Empty queue | TurnOn with no viewers | No timer is armed | A dead timer chain was armed anyway |

**`DDirector`** — camera ride along `TPathInit`/`TPathNext` with `ScriptParams` link data for speed:

| Fix | Test | Pass |
|---|---|---|
| Link-data conversions guarded | Leave one `ScriptParams` link's data empty, another non-numeric | The ride continues, falling back to `DDirectorPanSpeed` |
| Speed-0 jump bounded | `PanSpeed=0` at the last waypoint | No index past the end of `Path` |
| `DoOff` before any `DoOn` | Send TurnOff first | No throw |
| T-66 `FixedTime` reachable | `DDirectorFixedTime=0` | The per-frame path runs; default (unset) behaves exactly as shipped | 

**T-244 ride saved while running (`410d199`).** Default ride (no `DDirectorFixedTime` key), save mid-ride,
load, with no other per-frame script in the mission. **Pass:** no error from
`DDirector.OnBeginScript` at the load. With `DDirectorFixedTime=0` the ride also continues
(per-frame updates re-registered; not for a Freelook ride, which has none). **Old:** "indexing null
with string" at the load; a `FixedTime=0` ride froze. dstest: `test_bridge_director_load.nut`.

**T-246 waypoint index vs. pan timer (`7bf8e11`).** A director with at least three waypoints,
`OnReachedWaypoint1Target=L;OnReachedWaypoint2Target=M`, no `FixedTime` key; repeat with
`DDirectorFixedTime=0`. **Pass:** the camera pans, L and M go on in turn, the ride ends and the
player view returns, with no error. Save between two waypoints and load: the ride goes on from
there (not from the start), the camera still turns, and it ends normally. Save while the ride is
paused at a waypoint: it stays paused after the load. **Old:** "the index '<n>' does not exist" at
a waypoint of a default ride; after a load the ride started over. dstest: `test_director_ride.nut`.

**T-211 waypoint T delays (`ab8878a`).** On a working director with a light L:
`OnReachedWaypoint1Target=L;OnReachedWaypoint1TDelay=1F`. **Pass:** from waypoint 1 on, L gets
TurnOn every frame (switch it off: it comes back on at once); the ride carries on normally.
**Old:** the repeat ran `DoOn` every frame (an error in `monolog.txt`, the ride restarts or
stalls) and L got nothing. Then instead `OnLeavingWaypoint2TDelay=1;OnLeavingWaypoint2TRepeat=2`
with no `Target`, but a `ScriptParams` link from the director to L with data `2`: **Pass:** L gets
TurnOff (leaving is the Off action) 1, 2 and 3 s after leaving waypoint 2. **Old:** nothing.
Review fixes (`263c72f`): with the first setup, save during the ride and load: **Pass:** L
keeps getting TurnOn every frame; at the end of the ride (or on cancel) it stops. **Old:** after the
load it never came back, and without a load it never stopped. Repeats on `ReachedEndpoint`/`Canceled`
themselves run on after the ride and end when the next ride starts. `OnCanceledTDelay=1` with a
`ScriptParams` link whose data is the active waypoint: **Pass:** L gets TurnOn 1 s after the cancel.
**Old:** nothing (the index was lost). A user script `OnHit` (a `DTrigger` named `On…`) on the same
object keeps its own `OnHitTDelay`. dstest: `test_director_trepeat.nut`.

**T-215 waypoint messages per direction** (d549f13). On a working director with lights L and M:
`OnLeavingWaypoint2Target=L;DDirectorTOff=TurnOn;OnReachedWaypoint2Target=M;DDirectorTOn=TurnOff`,
with L off and M on. **Pass:** on leaving waypoint 2, L goes on; on reaching it, M goes off.
**Old:** L got TurnOff (`DDirectorTOff` was never read). Then add `OnLeavingWaypoint2TOn=TurnOff`
`script_reload`, then enter game mode (`script_reload` sends no BeginScript): **Pass:** `monolog.txt`
shows `WARNING: OnLeavingWaypoint2TOn is ignored - OnLeavingWaypoint2 relays as Off; use
OnLeavingWaypoint2TOff` once per game-mode entry (also with `DDirectorCopies=2`), and the ride still turns L on. No warning in the game (`Thief2.log`). dstest: `test_director_messages.nut`.

**T-212 `DObjectPanTo` per-frame T repeat (`11faa45`).** A viewer with `DObjectPanTo`,
`DObjectPanToTarget=<obj>;DObjectPanToTOff=TurnOn;DObjectPanToOffTDest=<light L>;DObjectPanToTDelay=1F`,
TurnOn. **Pass:** the viewer pans once and stops; from then on L gets TurnOn every frame (switch it
off: it comes back on at once). **Old:** the viewer kept re-starting the pan every frame and L got
nothing. dstest: `test_pan_trepeat.nut`.

### 10.2 ⚠ `DHudObject` / `DHudCompass` / `DObjectFaceTarget` / `DObjectPanTo` — basic and `ExactRotation` modes (T-160..T-166)

`[Script]ExactRotation=0` (default) is basic mode: the original Euler sums, exact only for single-axis offsets.
`ExactRotation=1` composes rotation matrices, so multi-axis `Rotation`, `Spin` and `Offset` come out right.
This replaces the `37d551d` behaviour, which made `DHudObject` stop following the view.
Nothing has run in DromEd; the full A/B recipe (probes P1-P3, steps A-F) is in [`HUD_ROTATION.md`](HUD_ROTATION.md#dromed-ab-recipe).

### 10.3 `DHudObject` / `DHudCompass` — other fixes

| Fix | Test | Pass | Old |
|---|---|---|---|
| `DHudCompass.DoOn` keeps the 3-parameter shape | Activate a compass, quicksave, load | Load succeeds | "wrong number of parameters" on **every load** with an active compass |
| Default-item lookup branches on `GetDarkGame()` | Run under **SS2** with no explicit item | Uses the Shock selection API | `DarkUI.InvItem` threw under SS2 |
| `Rotation`/`Spin` read `_script` | `DHudObjectCopies=2;DHudObject2Rotation=<0,0,45>` | Copy 2 uses its own rotation | Read via `GetClassName()`, so copies shared one value |

### 10.4 Inventory classes

**Registration order (`DSubInventory`, `DInventoryMaster`)**

*Was:* `DSubInventory` registered with `::DHandler` *before* `base.OnBeginScript()` ran. `::DHandler`
starts as null and script construction order is arbitrary, so a missing or late `DScriptHandler`
made `OnBeginScript` throw before the offset members were assigned — `DoOn` then died with
`vector + null` at the holder teleport.

**Run:** delete the `DScriptHandler` marker from the mission (or rename it), then open the
sub-inventory.
**Pass:** a `DScript FAILURE: no ::DHandler …` line in monolog, and the inventory still opens with
default offsets — `DoOn` retries the init once and falls back.
**Old:** `vector + null` exception at the holder Teleport (originally reported on obj 530).

Then restore the marker and confirm normal operation:

```
DSubInventoryName=Keys;DInventoryMasterAnchorPosition=<0.3,0,0>;DInventoryMasterAnchorScale=<0.25,0.25,0.25>
```

**Other inventory fixes**

| Fix | Test | Pass | Old |
|---|---|---|---|
| `DInventoryMaster.DoOn` no longer re-runs `Update()` on refocus | Open the display, then `InvSelect`/`InvFocus` while it is open | The dummy set is not rebuilt | A full duplicate dummy set per refocus |
| `DInventoryDummy` guards `Extern.DInventoryMaster` | A mission with **only** `DSubInventory`, no master; frob a dummy | No exception | Threw on every dummy frob |
| `DUseInventoryMaster.GetInventory` "auto" fallback | `DUseSubInventory=auto` with no matching sub-inventory | Falls back to the master | Compared the string against `OBJ_NULL` and threw on pickup |

**`DRenameItem`**

```
DRenameItemOn=TurnOn;DRenameItemOff=TurnOff;DRenameItemNewName=Poisoned;DRenameItemAppend=[Timer]30
```

| Fix | Test | Pass | Old |
|---|---|---|---|
| Original-name backup written once | Trigger the rename 3× | The original name is still restorable | Each re-trigger stored the already-hacked name; the original was lost |
| `DoOff` cancels the timer chain | TurnOn, then TurnOff before the 30 s elapse | The countdown stops | It kept ticking |
| Terminal tick restores `_script` (T-91) | Let a countdown run out | Later parameter lookups on that instance still resolve | `_script` stayed corrupted after the early return |

### 10.5 Tweq, teleport, drunk

| Class | Fix | Design Note | Pass | Old |
|---|---|---|---|---|
| `DPortal` | `OnEndScript` chains base | Destroy a portal object with live registrations | Registrations are removed | They outlived the object |
| `DPortal` | T-45: `dest == false` vs null | `DPortalTarget=+player;DTpX=-3.5;DTpZ=10` and walk in | Teleports | `GetTeleportVector` returns **null**, never `false` — the check never fired |
| `DTweqDevice` | Per-joint `AnimS` read inside the loop | `DTweqDeviceJoints=1,2,3` with joint 2 reversed | Each joint uses its own state | One joint's reversal leaked into the next |
| `DTweqDevice` | `DoOn` mirrors the constructor's `TweqType`/`Possessed` guards | An object without `CfgTweqJoints` | Warning, no throw | Threw |
| `DTeleportPlayerTrap` | T-43: inverted branches | `DTpX=-3.5;DTpZ=10` (relative), then no `DTp*` at all (absolute) | Relative offset moves the player by the offset; with no offset the player lands on the trap object | `Position + null` |
| `DTPBase` | T-44: `DTpY`/`DTpZ` were both assigned to x | `DTPBaseXYZ=<0,0,10>` and the separate `DTpY=`/`DTpZ=` forms | Y and Z offsets actually move the player on those axes | Both were dead — only X had an effect |
| `DDrunkPlayerTrap` | T-46: timer payload order, fade windows, Strength scaling | `DDrunkPlayerTrapStrength=1;Interval=0.2;Length=20;FadeIn=3;FadeOut=5;Mode=3` | Fades in over 3 s, full for 12 s, fades out over the last 5 s | The payload was re-serialized in enum order, so the fields were read shuffled |
| `DDrunkPlayerTrap` | All six parameters read via `_script` | `DDrunkPlayerTrapCopies=2;DDrunkPlayerTrap2Strength=2` | Copy 2 uses its own strength | Copies shared one set |

Multiple sources must still stack, and a second TurnOn from the same source must reset the timer
and fade in again — check both after the payload change.

### 10.6 `DDirector` `CycleMode`, `DPortal`, drunk, rename, model by count (T-247, T-250..T-253)

**T-247** (`test_director_cycle.nut`). A moving-terrain camera object with `TPathInit` to `w1`,
`TPath` `w1`->`w2`->`w3`->`w1` (speed > 0 on each):

```
DDirectorCycleMode=1;DDirectorOff=TurnOff;DDirectorDebug=1
```

Add `OnReachedWaypoint0Target=<lamp A>`, `…1Target=<lamp B>`, `…2Target=<lamp C>` (arrival sends
TurnOn) to see which waypoint is announced. TurnOn and watch three rounds, then TurnOff on the way from `w3` to `w1`. Then repeat with speed -5,
then 0, on the `w3`->`w1` link and TurnOn again at `w3`; and save/load on that leg.

Pass: the camera keeps riding, `ReachedWaypoint0/1/2` arrive in that order each round as the camera
gets to each point, `ReachedEndpoint` at `w3`, TurnOff restores the player. Old: script error
"the index '-1' does not exist" at `w3`. **Only the engine can show** that the terrain takes the
closing link by itself (that `TPathNext` moves on to `w1`); dstest moves no terrain.

| Ticket | Object and Design Note | Do | Pass | Old | dstest |
|---|---|---|---|---|---|
| T-250 | `DPortal`: `DPortalOn=TurnOn;DPortalTarget=<obj>;DPortalXYZ=<0,0,10>`, then `DPortalDelay=1;DPortalXYZ=<0,0,10>` | TurnOn; walk in | The target, resp. the entering object after 1 s, moves up 10 | "the index 'transObj' does not exist" | `test_sfx_defects.nut` |
| T-251 | `DDrunkPlayerTrap`: `DDrunkPlayerTrapDelay=2;DDrunkPlayerTrapRepeat=2;DDrunkPlayerTrapLength=1` | TurnOn | Starts after 2 s, three times in all | Never started | `test_sfx_defects.nut` |
| T-252 | `DRenameItem=<name of an item>;DRenameItemAppend=[Timer]10` | TurnOn | The item's name counts down | Script error on the first tick | `test_sfx_defects.nut` |
| T-253 | A stackable item with `DModelByCount`: `DModelByCountVar=stack` | Pick up a second one | QVar `stack` holds the count, the model changes | QVar not written | `test_sfx_defects.nut` |

T-250 also: `DPortal` **without** `DPortalTarget`, walk in. Pass: the walker is teleported, which
shows that `[source]` on `PhysEnter` is the entering object (it relies on the message's `collType`
and `contactType` being 0).

### 10.7 `DDirector`, `DPortal`, `DRay` (T-245, T-259, T-262, T-265, T-266, T-275, T-276, T-279)

The directors below are the T-247 setup of §10.6 without `DDirectorCycleMode`.

| Ticket | Object and Design Note | Do | Pass | Old | dstest |
|---|---|---|---|---|---|
| T-275 | `TPath` speed -5 on `w1`->`w2`; `OnLeavingWaypoint0Target=<lamp>` | TurnOn; TurnOn again | The camera waits at `w1`; the second TurnOn starts it. With `DDirectorDebug=1`, `monolog.txt` shows one "Stage 1" for each TurnOn and the lamp gets TurnOff once | No wait at `w1`, the lamp gets TurnOff twice | `test_director_pause.nut` |
| T-276 | `TPath` speed 5 on `w1`->`w2`, 0 on `w2`->`w3`; repeat with "Pause (ms)" 1000 on the `w2`->`w3` link | TurnOn; at `w2` TurnOn again | The camera jumps to `w3` and the player view returns, after 1 s in the second run | The camera stays attached at `w3` | `test_director_pause.nut` |
| T-245 | A running T-247 director; a second trap that destroys it (`DestroyTrap`) | Destroy the camera object mid-ride and look around for a few seconds; then, on a new ride, quicksave mid-ride and quickload; on a third ride press Esc, resume, then Esc and load a save | The player view, HUD and inventory return on destroy, and the view **stays** with the player (no jump back to the dying camera). After the quickload the ride goes on with the HUD still hidden (the restore also runs when the old mission state is shut down). Esc and resume is a game-mode suspend, not `EndScript`: only `AllowCancel` may end the ride there; loading a save from the Esc menu behaves like the quickload. Known limitation: if the engine sends `EndScript` and later `BeginScript` on the same data mid-ride (possibly leaving and re-entering game mode, unverified), the player view is restored but `Waypoint` stays set, so the ride carries on unseen. `script_reload` sends neither message (`DOC/squirrel_script/ReadMe.txt`), so the restore does not run there | The camera and the hidden HUD stayed | `test_director_ride.nut` |
| T-259 | `DPortal` with no `DPortalXYZ`/`DTp*` and no `ScriptParams` link | Walk in | Nobody moves; `monolog.txt` shows `ERROR: no destination` | The walker is thrown far off | `test_sfx_defects.nut` |
| T-265 | `DRay`: `DRayTo=<name of an object>;DRayOff=TurnOff` | TurnOn three times, TurnOff | One effect object, removed by TurnOff | Three effects | `test_sfx_defects.nut` |
| T-265 | `DRay`: `DRayTo=NoSuchThing` | TurnOn in DromEd, then in the game exe | DromEd: no effect, `monolog.txt` shows `WARNING: DRayTo: no object 'NoSuchThing', skipped.` once per TurnOn (with `DRayRepeat` it may repeat). Game: no such line (the older `is not an object. Using 0 instead.` line still prints) | No warning from `DRay` | `test_sfx_defects.nut` |
| T-266 | `DRay`: `DRayTo=+<objA>+<objB>`, two targets in different directions | TurnOn twice | Each effect spans its own ray, also after the second TurnOn | The second effect started off the ray; the second TurnOn moved both to `From` | `test_sfx_defects.nut` |
| T-279 | `DRay` with two targets at the same distance | TurnOn | Both rays have the full length | The second ray kept the template's size | `test_sfx_defects.nut` |
| T-262 | `DHudObject`: `DHudObjectOn=FrobInvEnd` (the recipes no longer add `…Off=FrobInvEnd`) | Frob the item twice | First frob shows the object, second removes it | With `…Off` it never stayed | none |

---

## 11. Overlays

### 11.1 Stacked-item label (`cDWorldInvOverlay`)

*Was:* `StackCount` was passed to `DrawString` as an integer.

**Run:** with `kDInvMasterExtraInfo = 3` (the default) in the config, put a **stacked** item into a
displayed inventory and bring its dummy on screen.
**Pass:** the count draws. **Old:** threw as soon as a stacked item's dummy was visible — the
default-on path, so this hit everyone using the inventory display.

### 11.2 In-game log Y offset (T-52)

*Was:* negative custom Y offsets were measured against the canvas **width**.

Set `kUseIngameLog = true` and a negative Y offset in `DSConfigMyFM.nut`, then trigger a log line.
**Pass:** the log sits the expected distance from the bottom edge, at 4:3 and at 16:9.
**Old:** the offset used the width, so it was wrong at any non-square aspect ratio. Check both the
constructor path (mission start) and the `OnUIEnterMode` path (mode change).

---

### 11.3 In-game log without a log file (T-264, `8bf6d69`)

*Was:* `DrawHUD` called `len()` on the missing stream every frame.

With `kUseIngameLog` on, make the log file unreadable or rename it for the run (in the game exe,
start without a `Thief2.log`). **Pass:** no script error, no log text and no background box.
dstest: `test_ingamelog_missing.nut`.

## 12. Cross-cutting design hardening

### 12.1 `_tempstore._get` stack walking (T-90)

*Was:* the library's delegate reached the caller's `self`/`userparams()` through **hard-coded**
stack depths 5 and 7. Any added or removed call frame in that path silently broke variable lookup.
Now it walks the stack for the `CompileExpressions` frame and skips the wrapper frames, and
`_GetInstance` stops at the top of the stack instead of running off it.

**Run:** any compiled expression, at several nesting depths:

```
DRelayTrapOn=Test;DRelayTrapCondition=_(_[random]1,5_) > 2_
DTrapSetQVarOperation=VAL + _(_[random]1,3_)_
```

Nest one inside a `DHub` sub-Design-Note (an extra frame) and inside a `Copies` pass (another).
**Pass:** `self` and `userparams()` resolve correctly at every depth. **Old:** correct only at the
two depths that happened to be hard-coded.

### 12.2 `Copies` > 9 (T-92)

*Was:* the copy suffix was parsed with single-character arithmetic, so `Copies=12` was misread, and
a non-numeric suffix (the `DTrigger` `T` mode) corrupted `_script` — `NameT` became `NameU`.

```
DRelayTrapCopies=12;DRelayTrapOn=Test
DRelayTrap10Target=player;DRelayTrap11Target=[me];DRelayTrap12Target=&ControlDevice
```

**Pass:** copies 10, 11 and 12 each use their own parameters; the pass terminates.
**Old:** double-digit copies were unreachable.

Then combine with a `DTrigger` descendant:

```
DHitScanTrapCopies=3;DHitScanTrapTDelay=2
```

**Pass:** the `T` suffix aborts the copy pass cleanly rather than mangling `_script`.

### 12.3 `_script` restored when a callee throws (T-91)

*Was:* if a function called through `RepeatForCopies` threw, `_script` kept the copy suffix and
every later parameter lookup on that instance was wrong.

**Run:** deliberately break one copy — e.g. `DRelayTrap2Target=->NoSuchProperty` — and trigger.
**Pass:** the exception surfaces, and the *next* message on that object still resolves parameters
under the base name. **Old:** the object stayed poisoned until reload.

**`DTrigger` T side (`c2a6b34`):** on the §5.4 `DHitScanTrap` add
`DHitScanTrapTCondition=_nothere.foo` and send `Test` twice (player in view). **Pass:** both `Test`s log the same
error (`the index 'foo' does not exist`) — the trap still reads its own parameters. **Old:** only
the first logged it; afterwards the trap was stuck in T mode, read `DHitScanTrapTOn` as its On list
and ignored `Test` until reload.

**Remaining hand-juggled sites (`lane/script-throw-paths`):** `DBaseTrap.FrameUpdate`,
`DTrigger.FrameUpdate`, `DTrigger.OnBeginScript`, `DTrigger.ConstructParameters`,
`DHitScanTrap.DoOff`, `DRenameItem.OnTimer`, `DDirector.OnMessage` and `DMyScript.OnMessage`.
dstest: `tests/test_script_throw_paths.nut` (7 cases, all fail on the old code). The `DHub` sites
are left to the T-40 rewrite (section 15).

- **Per-frame copy:** on a `DRelayTrap` set `DRelayTrapCopies=2;DRelayTrap2On=Foo;DRelayTrap2Delay=1F;DRelayTrap2Target=->NoSuchProperty`,
  send `Foo` in game mode, then `TurnOn`. **Pass:** the per-frame error repeats in the log, and `TurnOn`
  still relays to the base `ControlDevice` targets. **Old:** after the first frame the instance read
  `DRelayTrap2…` for everything, so `TurnOn` went nowhere.
- **`DTrigger` load:** start a copy's per-frame T repeat (`DHitScanTrap2TDelay=1F`), save, remove
  `DHitScanTrap2TDelay` from the Design Note, load. **Pass:** one error at load, and the trap still
  answers `Test` under its own parameters. **Old:** it stayed on `DHitScanTrap2T`.
- **`DRenameItem` copy countdown:** `DRenameItemCopies=2;DRenameItem2On=Foo;DRenameItem2Append=[Timer]3;DRenameItem2TCondition=_nothere.foo`,
  send `Foo`, wait 3 s, then `TurnOn`. **Pass:** one error at the countdown end, and `TurnOn` renames
  under the base parameters. **Old:** the trap stayed on `DRenameItem2`.
- **`DDirector` waypoint:** add `OnReachedTCondition=_nothere.foo` to a working director and let the
  camera reach a waypoint twice. **Pass:** the error logs at each waypoint and the director keeps
  moving. **Old:** after the first one it read `OnReached…` keys for everything.

**Design rule that still stands:** any new code that mutates `_script` by hand must restore it on
every exit path, including error paths. T-91 was hardened at the known sites, not eliminated as a
class of bug.

### 12.4 `_script` restored after a copy returns early (T-121, T-122 — `403fdda`)

*Was:* `RepeatForCopies` put `_script` back on the base name only when the callee threw. A copy
pass that *returned* early — `ExclusiveMessage` in `DBaseFunction`, the `Delay` and
`CapacitorFalloff` branches of `OnTimer` — left it on the copy name. Now it is restored after the
callee returns, too. dstest: `tools/dstest/tests/test_copies_stale_script.nut`.

Setup for both recipes: a `DRelayTrap` marker A, `ControlDevice`-linked to a light B; a button C
`ControlDevice`-linked to A (sends `TurnOn`); a second `DRelayTrap` marker D with
`DRelayTrapTOn=Foo`, `ControlDevice`-linked to A, and a button E linked to D (so E sends `Foo` to A).
Copy 2 relays `TurnOff` to B, so each pass is visible on the light. Add `DRelayTrapDebug=1` to A to
see the stages in the monolog.

**T-122 — exclusive copy.** A's Design Note:

```
DRelayTrapCopies=2;DRelayTrap2On=Foo;DRelayTrap2TOn=TurnOff;DRelayTrap2ExclusiveMessage=1
```

**Run:** start game mode, frob C; press E; frob C again. **Pass:** B turns on (base pass), off
(copy 2), on again. **Old:** B never reacted to C at all — the copy's
`ExclusiveMessage` ran on `BeginScript` and left the base script dead from script start.

Change `DRelayTrapCopies=2` to `DRelayTrapCopies=3` and add `DRelayTrap3On=Foo;DRelayTrap3TOn=TurnOn`:
E still only turns B off —
an exclusive copy stops the later copies, the same way a base `ExclusiveMessage` stops all copies.
That is kept on purpose (confirmed by the author, 2026-12-24).

**T-121 — copy timer.** A's Design Note:

```
DRelayTrapCopies=2;DRelayTrap2On=Foo;DRelayTrap2TOn=TurnOff;DRelayTrap2Delay=1
```

**Run:** frob C (B on), press E, wait more than 1 s (B goes off), frob C once. **Pass:** B turns
on at that first frob. **Old:** the first `TurnOn` after the copy's timer was swallowed; only the
second one worked. Repeat with `DRelayTrap2Capacitor=3;DRelayTrap2CapacitorFalloff=1` instead of
the `Delay` (press E once, wait for the falloff tick, frob C): same pass criterion.

### 12.5 `DTrigger` copies keep their T-side timing; script end clears every per-frame entry (T-131, T-133 — `2ec9e0a`)

*Was:* a copy's T timers (`<Script>2TDelayed`) were matched by nobody, a copy's per-frame T repeat
ran the script's own action and relayed the default `TurnOn`, and neither was re-registered after a
load (T-131). At `EndScript` only the first per-frame registration was removed, and a `DTrigger`'s
T-side ones never (T-133). dstest: `tools/dstest/tests/test_trigger_copy_timer.nut`.

On a `DHitScanTrap` that hits the player (as in §5.4), light B as target:

```
DHitScanTrapOn=Test;DHitScanTrapFrom=[me];DHitScanTrapTo=player
DHitScanTrapCopies=2;DHitScanTrap2On=Test2;DHitScanTrap2From=[me];DHitScanTrap2To=player
DHitScanTrap2TDelay=2;DHitScanTrap2TRepeat=1;DHitScanTrap2TOn=TurnOn;DHitScanTrap2Target=<objB>
```

**T-131 delay — run:** send `Test2` (e.g. a button with `DRelayTrapTOn=Test2`). **Pass:** B turns
on after 2 s, and gets a second `TurnOn` 2 s later (`TRepeat=1`). **Old:** nothing arrived.

**T-131 per frame — run:** change `DHitScanTrap2TDelay=2` to `DHitScanTrap2TDelay=10F` and drop
`TRepeat`; set `DHitScanTrap2TOn=TurnOff` and switch B on by hand first. Send `Test2`. **Pass:** B
goes off (the copy's own `TOn`), and with `DHitScanTrapDebug=1` no `DoOn` stage lines repeat every
10 frames. Save and reload while it runs: the relay keeps coming. **Old:** every 10 frames the
script re-ran its hit scan under the name `DHitScanTrap2T` and relayed `TurnOn`; after a load the
repeat stopped.

**T-133 — run:** with the per-frame copy running, destroy the trap object in game mode (e.g. via the
MCP bridge: `eval` `Object.Destroy(<trap id>)`). **Pass:** no monolog errors in the following frames. **Old:** the copy's
(and any T-side) entry stayed in the handler and kept calling `FrameUpdate` on the ended script.

### 12.6 `DTrigger` T-side `Count` / `Capacitor` (T-134 — `41fbe35`)

*Was:* `TCount`, `TCapacitor`, `TOn/TOffCapacitor` were ignored on every `DTrigger`, base and copies,
because their data slots were never created; `TCapacitorFalloff` therefore never ran. dstest:
`tools/dstest/tests/test_trigger_tcounters.nut`. `script_reload` (or re-adding the script) is needed
after changing these parameters, as for the plain `Count` / `Capacitor`.

**Behaviour change for existing missions:** these keys used to do nothing and gate now. A Design
Note that carries one of them by accident (copy-paste from a non-T parameter) behaves differently
after the update; grep the mission's Design Notes for `TCount`, `TCapacitor`, `TOnCapacitor`,
`TOffCapacitor` and `TCapacitorFalloff` on `DTrigger`-based scripts.

On the §5.4 `DHitScanTrap`, without `TDelay`:

```
DHitScanTrapOn=Test;DHitScanTrapFrom=[me];DHitScanTrapTo=player
DHitScanTrapTOn=TurnOn;DHitScanTrapTarget=<objB>;DHitScanTrapTCapacitor=2;DHitScanTrapTCount=1
```

**Run:** switch B off, send `Test` twice (player in view). **Pass:** B turns on at the second
`Test` only (capacitor 2). Switch B off and send `Test` twice more: nothing (count 1 used up).
Send `ResetCount` (e.g. a button with `DRelayTrapTOn=ResetCount` linked to the trap), then `Test`
twice: B turns on again. **Old:** B turned on at the first `Test`
and every later one.

**Copies:** the same with `DHitScanTrapCopies=2`, `DHitScanTrap2On=Test2` and the parameters under
`DHitScanTrap2…` (`DHitScanTrap2TCapacitor=2` etc.) — same pass criterion for `Test2`.

**Falloff:** `DHitScanTrapTCapacitor=3;DHitScanTrapTCapacitorFalloff=1`: two `Test`s, wait > 1 s,
one `Test` — B must stay off (one charge decayed); one more `Test` turns it on.

### 12.7 Expression path — `_` operator (T-180, T-181, T-185, T-188, T-201, T-202, T-203; `8b11385`, `8b72b41`, `9a5a923`, `e693b75`, `057c702`, `lane/expression-path`)

Setup for all four: QVars `qa = 5` and `goal_state_0 = 3` (e.g. `DTrapSetQVar` on a button, or
`quest_create_mis qa 5`). A marker with `DRelayTrap`, `[ScriptName]Debug=1`, a `ControlDevice` link
to a light or anything that shows TurnOn, and `script_test <id>` or a button to fire it.

**T-180 `_` as a parameter value.** `DRelayTrapOn=Test;DRelayTrapCount=_1+1` — fire three times.
**Pass:** it relays twice, then stops (Count 2), no error in `monolog.txt`. **Old:** "wrong number
of parameters (2 passed, 3 required)" on the first fire. Also `DRelayTrapCount=__$qa_-3` (2 again).

**T-181 tokenizer.** One at a time, as `DRelayTrapCondition`, with `DRelayTrapOn=Test`:

| Condition | Pass | Old |
|---|---|---|
| `_$qa_+1 == 6` | relays | `+1` read as the `+` set operator, no relay |
| `_$qa_>3` | relays | script error (`>` file operator) |
| `_$goal_state_0_ == 3` | relays | looked up `goalstate0` |
| `_goal_state_0 == 3` (the leading `_` only marks the expression) | relays | `goalstate0` |
| `VAL + _(_[random]1,3_)_` as a `DTrapSetQVarOperation` | `qa` grows by 1–3 per fire | (worked; must still work) |
| `_(_[\|@Marker\|]_).len() > 0_` (section 1 recipe) | relays | (worked; must still work) |
| `_(_qa_) == 5` (a non-operator token in a wrapper) | relays | (worked before the lane; must still work) |

Then `DTrapSetQVarName=qa;DTrapSetQVarOperation=7` (an integer) — **Pass:** `qa` becomes 7.
**Old:** script error on a non-string.

**T-185 `QVAR()`.** `DRelayTrapCondition=_QVAR("goal_state_0") == 3` — **Pass:** relays.
**Old:** "attempt to call 'string'". If the engine's Design Note parser trips over the inner quotes,
check the binding from the MCP bridge instead: `eval DScript._tempstore.getdelegate().QVAR("goal_state_0")`
returns 3.

**T-188 `_tempstore`.** `DRelayTrapOn=Test;DRelayTrapCondition=_[\|@Marker\|]_.len() > 0` — fire
it 20 times, then print `DScript._tempstore.len()` (MCP bridge `eval`, or a `DCompileTrap`).
**Pass:** 1 (only `THIS`). **Old:** 21 — one `_Ref…` slot more per
evaluation, so a per-frame `Condition` with `[\|…\|]` grew without bound.

**T-201 nested evaluation on another object.** dstest only (`T-201 (F-G1)` in
`test_dscript_expression.nut`). A Design Note reaches it only through an expression that reads
another object's `_` parameter, e.g. via a custom script calling `other.DGetParam(…)` inside a
`Condition`. If such a setup exists: **Pass:** the outer expression keeps its own `[\|…\|]` result
and `self`. **Old:** the inner evaluation wiped the outer slot (read as a string) and left `self`
on the other object.

**T-202 `[\|…\|]` outside an expression.** Two `Marker`s with a `ControlDevice` link from the trap,
`DRelayTrapOn=Test;DRelayTrapTDest=[\|&ControlDevice\|]` (a plain parameter, no `_`). Fire it, then
print `DScript._tempstore.len()` (MCP bridge `eval`). **Pass:** both markers get TurnOn (`TDest` is read as an
array; a single-value read gives one object of the set, like every other set operator) and the
store length is 1. **Old:** no TurnOn (the trap got the string `"_Ref<id>_0"`), and one `_Ref…` slot
more per fire. Inside an expression a set operator now gets the set too: `DRelayTrapCondition=_+[\|@Marker\|]+[me]_`
evaluates (one object, truthy) — **Old:** `parameter 1 has an invalid type 'string'`. dstest: both `T-202` tests in
`test_dscript_expression.nut`. Pre-release engine check: §12.8, next to T-186.

**T-203 `Operation=0`.** `DTrapSetQVarName=qa;DTrapSetQVarOperation=0`, `qa = 5`, TurnOn.
**Pass:** `qa` is 0. **Old:** nothing written — the integer 0 counted as "no Operation".

### 12.8 Operator guards and ping-back (T-196, T-186, T-189, T-193, T-195, T-197, T-198 — `lane/operator-guards`)

dstest: `test_operator_guards.nut`, `test_pingback_reply.nut`, `test_perframe_stop.nut`,
`test_failchance.nut`, `test_trigqvar_names.nut`, `test_timer_keyvalue.nut`. Setup for all: trap A
`ControlDevice`-linked to a light B; a button sends `TurnOn` / `TurnOff` to A.

**Empty values (T-196, `9c32b12`, `19b4d5c`).** A: `DRelayTrap`, `DRelayTrapCondition=$alarm;DRelayTrapOnCondition=`.
**Run:** `script_reload`. **Pass:** one `ERROR: DRelayTrapOnCondition is empty. Write a value, [null], or
remove the key.` line in `monolog.txt` (and on screen), before any message. Press the button: B stays
off, no exception (an empty condition blocks its direction). **Old:** no report; `the index '0' does
not exist` on every message. Then set `DRelayTrapExclusiveMessage=;DRelayTrapDebug=1` instead: **Pass:**
the same ERROR line at reload, and no `ExclusiveMessage: Message has been blocked.` line per message.
In the shipped game (`IsEditor()` false) nothing is reported.

**Bare operators (T-196, `70aa13d`).** A: `DRelayTrapTarget=>x` (also try `[copy]nothere`). **Run:**
press the button. **Pass:** one `ERROR: File operator '>' wrong format` (or `WARNING: [copy] …`)
line, no exception, no relay. **Old:** an exception on every message.

**`\` ping-back reply (T-186, `21b6a1f`).** Object P with `DRelayTrap` and
`OnDPingBack=\&ControlDevice`, `ControlDevice`-linked to B. A: `DRelayTrapTarget=//<P>`. **Run:**
press the button. **Pass:** B turns on; P itself gets no `TurnOn`. **Old:** `TurnOn` went to the
objects 92, 38, 67, … (the characters of the reply) and to P. **Also check (needs DromEd):** A with
`DRelayTrapTarget=//<B>` where B has no scripts — B must still turn on. The fix assumes `SendMessage`
returns null, not 0, when no script replies.

**Release blocker — engine check for T-186 (review F-1).** With the MCP bridge (`tools/dromed.py`):
`d.call("eval", "typeof SendMessage(<id>, \"DPingBack\")")`, once for a Marker with **no scripts**
and once for an object whose only script is a **non-DScript script that does not reply** (e.g. a
stock `StdButton`/`TrapRelay`). **Pass:** both print `null`. **Fail:** `integer` — then every plain
object drops out of `//` sets: revert the `/` operator to keeping all replies and give the blocking
reply a value that cannot be confused with "no reply".

**Engine check for T-202 (review, before a release).** `d.call("eval",
"DScript.CheckAndCompileExpression(::DHandler, \"_[|@Marker|]_.len()\")")`. **Pass:** the number of
Markers in the mission (an integer). **Fail:** a compile error such as `expected ')'` — the scanner's
`kSlotRef` marker (a float constant) did not reach the `[|` branch, and every `_[|…|]_` is broken.

**Per-frame Off repeat (T-189, `a00afe3`).** A: `DRelayTrapDelay="1F"`. **Run:** send `TurnOff` —
B is turned off every frame (turn it on with a second button: it goes off at once). Send `TurnOff`
again: still repeating. Send `TurnOn`. **Pass:** the repeat stops (B stays on when switched on).
**Old:** `TurnOn` was ignored and the second `TurnOff` stopped it.

**`FailChance` (T-193, `24e7a56`).** Statistical; dstest counts it exactly. In DromEd only:
`FailChance=100` still blocks every message, `FailChance=-100` too.

**`DTrigQVar` names (T-195, `3b07487`).** A: `DTrigQVar`, `DTrigQVarName=alarm;DTrigQVarCondition="_NEW > 0"`,
`DTrigQVarCopies=2;DTrigQVar2Name=door;DTrigQVar2Condition="_NEW > 0";DTrigQVar2TOn=TurnOff`.
Set QVar `door` to 1 (a `DTrapSetQVar`). **Pass:** B gets `TurnOff` (copy 2). **Old:** nothing (the
base returned before the copy pass). Set a QVar `a` to 1: **Pass:** nothing. **Old:** B got
`TurnOn` (substring match). Remove `Name` and the `TrapQVar` property: **Pass:** one ERROR line at
script start, no exception.

**`DTrigQVar` copy without a name (T-204, option C).** On A: `DTrigQVarName=alarm;DTrigQVarCondition="_NEW > 0"`,
`DTrigQVarCopies=3;DTrigQVar2Condition="_NEW > 0";DTrigQVar2TOn=TurnOff;DTrigQVar3Name=door;DTrigQVar3Condition="_NEW > 0";DTrigQVar3TOn=TurnOn`,
no `TrapQVar` property. **Pass:** at script start one line `ERROR: DTrigQVar2 has no valid QVar name
and will never fire. …`; setting `door` to 1 sends B only copy 3's `TurnOn`, setting `alarm` to 1
only the base's `TurnOn` — never a `TurnOff`. **Old:** copy 2 also sent `TurnOff` on both.

**T-197 (`91498e5`), T-198 (`187e825`):** no caller; nothing to test in DromEd.

### 12.9 QVar consistency (T-187 A + C, T-182, T-183, T-184, T-192, T-200 — `c762ed2` + follow-up, `lane/qvar-consistency`)

dstest: `test_qvar_consistency.nut`. Setup: trap S `DTrapSetQVar`, a button sends `TurnOn` to S;
trap R `DRelayTrap`, `ControlDevice`-linked to a light B, with `DRelayTrapDebug=1`. Read values with
`d.call("eval", "Quest.Get(\"qmix\")")` or the monolog.

**Float onto an integer QVar (T-187 C).** Set QVar `qmix` to 5 (`DTrapSetQVar` with
`Operation=5` once). S: `DTrapSetQVarName=qmix;DTrapSetQVarOperation=VAL + 0.5`. **Run:** press the
button. **Pass:** `Quest.Get("qmix")` is 6, one `WARNING: QVar 'qmix' is an engine integer QVar. 5.5 is
stored rounded as 6.` line, no `SERIOUS WARNING`;
`d.call("eval", "DHandler.IsDataSet(\"qvar_qmix\")")` → `false`.
**Old:** the engine QVar stayed 5, a second copy 5.5 went to the handler, and `$qmix` read 5.
Then `Operation=hello`: **Pass:** one ERROR line, `qmix` still 6.

**`$name` reads a float or string QVar (T-187 A, T-183).** New name `qf`, S:
`DTrapSetQVarName=qf;DTrapSetQVarOperation=2.5`. R: `DRelayTrapCondition=_$qf_ > 2`. Press S, then
R's button. **Pass:** B turns on; the debug lines show the condition true. **Old:** `$qf` printed
`WARNING f was not found. Returning 0` (first letter lost) and the condition failed.

**Old save with both copies.** Only if a save from before `c762ed2` wrote a float onto an integer
QVar: load it, read `$name` — **Pass:** the integer value. Write the QVar once; the handler copy is
gone (`d.call("eval", "DHandler.IsDataSet(\"qvar_<name>\")")` → `false`).

**Campaign float (T-182).** S: `DTrapSetQVarName=qc;DTrapSetQVarType=1;DTrapSetQVarOperation=1.5`
on a new name. **Pass:** `INFO: Campaign storage type got adjusted to -2` in the monolog, no exception,
`$qc` reads 1.5. **Old:** `the index 'kMonolog' does not exist`.

**`>` with `$` (T-184).** For every difficulty `N` (0–2, or the value of `DebugDifficulty`) create
`<game>/strings/lvlN.txt` with the line `MyKey="hello"` (as in the `>` recipe above). R:
`DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=>strings/>lvl$.txt>MyKey`. **Run:**
`script_test <R>`. **Pass:** the debug trace resolves `hello`, no exception. Then set a QVar
`lvl` to 1, create `strings/x1.txt` likewise and use `>strings/>x$lvl$.txt>MyKey` and
`>strings/>$lvl$x.txt>MyKey` (file `1x.txt`). **Pass:** both resolve `hello`. **Old:**
`the index '2' does not exist` for the first and the last form.

**`DTrapDeleteQVar` with `Type=-3` (T-192).** Write a table QVar (`DTrapSetQVarType=-3`), then
delete it with `DTrapDeleteQVarType=-3`. **Pass:** `Quest.BinExists("<name>")` is `false`.

**T-200:** no DromEd recipe beyond a first campaign float write on a fresh campaign (the
`T-182` recipe above with no `SharedBinTable` yet). **Pass:** no exception.

---

### 12.10 `DMCPBridge` polls in game mode (T-243, `410d199`)

*Was:* `OnBeginScript` read `_script` (only `DBaseTrap` has it) and threw before registering.

`DMCPBridge` on a marker, game mode, `Dromed(root).call("ping")`. **Pass:** `status ok` within a
second, no error from `DMCPBridge.OnBeginScript` in `monolog.txt`. **Old:** "the index '_script'
does not exist" at `BeginScript`, and `ping` timed out (only `script_test` worked).

### 12.11 Modding tools (T-271, T-274, T-270, T-261, T-287, T-286, T-101, T-288)

**`deditor` announce (T-271, `eba6739`).** `set deditor`, place any editor script (`DSpy`,
`DDumpModels`) and `script_reload`. **Pass:** monolog prints `Editor Script here.` once per object, nothing on screen.
**Old:** nothing. dstest: `test_editor_announce.nut`.

**Deleting one table entry (T-274, `22770ef`).** Place a `DAutoTxtRepl` object and `script_reload`
(this reads the tables), then run the MCP bridge `eval`
`delete ::gDTexTable["Pictures:Paint1"]`. **Pass:** no error, and
`eval` of `::gDTexTable["Pictures"].find("Paint1")` returns null: `Paint1` is gone from `Pictures`.
**Old:** "the index does not exist". dstest: `test_autotxt_delete.nut`.

**The same before any parse (T-274, `a62060d`).** A mission with no `DAutoTxtRepl` object,
`script_reload`, then `eval` `delete ::gDModTable["Pictures:QuaintMain"]`. **Pass:** no error, and
`::gDModTable.Pictures.find("QuaintMain")` returns null. **Old:** "the index does not exist".
dstest: `test_autotxt_early.nut`.

**`Mode=0` and `kUseInGame=2` (T-270, `bb194c8`).** `DAutoTxtReplMode=0;DAutoTxtReplType=Pictures`
on a picture, after `script_reload` with no other `DAutoTxtRepl` object: TurnOn it. **Pass:** the
texture changes. **Old:** script error. Then set `kUseInGame=2` in `DSConfigDefAutoTxt.nut`, give
the object `DAutoTxtReplMode=2` and start the mission in the game exe. **Pass:** the texture is set.
**Old:** the script class did not exist. dstest: `test_autotxt_ondemand.nut`.

**`DSpy` handlers (T-261, `41cd8c3`).** A Marker with `DSpy`, `DSpyIgnore=0`: enter game mode, send
it `DPingBack`, let a stim or script start a timer on it, leave game mode. **Pass:** monolog prints
`BeginScript`, `DPingBack`, `Timer` and `EndScript`. **Old:** none of the four.
dstest: `test_dspy_handlers.nut`.

**`kUseInGame` sets `Mode` (T-287, `36fbf9f`).** Set `kUseInGame=2` in `DSConfigDefAutoTxt.nut`; two
pictures with `DAutoTxtRepl` and `DAutoTxtReplType=Pictures`, one also with `DAutoTxtReplMode=1`.
Start the mission in the game exe. **Pass:** the first has a new texture, the second does not.
**Old:** neither. dstest: `test_autotxt_ingame.nut`.

**CSV `{…}` cells and `KeepIndex` (T-286, T-101, T-288, `36fbf9f`).** Add to `DAutoTxtRepl.csv`, below
`_TEXTURES_`: `DBookWithSide;{0=Book#-0,13}{1=Book#-1,13}{KeepIndex=01}`. `script_reload`, place
`DAutoTxtRepl` on an object with model `DBook2`. **Pass:** no error; texture 0 and 1 show the same
book number. **Old:** script error. dstest: `test_autotxt_csv.nut`.

**`DSpy` default (T-261, `36fbf9f`).** A Marker with `DSpy` and no `DSpyIgnore`: let a timer fire on
it, then leave game mode. **Pass:** `Timer` is printed, `EndScript` is not.

### 12.12 The `DPingBack` reply goes to the sender (T-285, `577f9f8`, `7feef04`)

Marker A with any DScript (`DRelayTrap`). Marker B with `DRelayTrap` and `DSpy`, ControlDevice link
B to A, `DRelayTrapTOn=DPingBack;DSpyIgnore=0`. TurnOn B. **Pass:** B's spy prints `DPingingBack`.
**Old:** nothing arrives (or the sender of A's previous message gets it).

**`[source]` in the parameters (`7feef04`).** Marker B: `DRelayTrap`,
`OnDPingBack=PingSeen;OnDPingBackTarget=[source]`. Marker A: `DRelayTrap` and `DSpy`,
`DRelayTrapTOn=DPingBack`, ControlDevice link to B. Marker C: `DRelayTrap` and `DSpy`, ControlDevice
link to B. TurnOn C, then TurnOn A. **Pass:** only A's spy prints `PingSeen`. **Old:** C's prints it.
dstest: `test_pingback_source.nut`.

## 13. `DScript File&Blob.nut` — `dfile` / `dblob` / `dCSV`

These have no Design Note surface of their own; they are exercised through the `>` operator
(section 3.9) and the persistence classes (section 14). To test them directly, use a `DCompileTrap`:

```
DCompileTrapOn=Test;DCompileTrapCode=<squirrel expression>
```

Test data — `<game>/strings/testfile.txt`:

```
MyKey="hello"
Other="world"
```

and `<game>/strings/test.csv`:

```
a;b;c
1;2;3
```

| Fix | Probe | Pass | Old |
|---|---|---|---|
| `dfile.find()` with a 1-char pattern | `>strings/>testfile.txt>MyKey>"` (separator `"`)| Finds it | Returned the comma expression's last operand — null |
| `CheckIfSubstring` reads via `readblob` | Any multi-character `find` on a **file** (not a blob) | Works | Files have no byte indexer — this killed every multi-char find on real files |
| `readNext` returns escaped characters literally | A value containing an escape | The character is kept | It was dropped |
| `getParam2` seeks past the pattern tail | `>strings/>testfile.txt>MyKey>#0>1,0` (begin/end form) | Correct value | It started reading two bytes into its own pattern |
| `dblob(dfile)` closes the stream | Wrap a `dfile` in a `dblob` | No error | `dfile` has no `close` — `_get` threw |
| `dblob + "string"` | The documented concatenation | Works | The string branch of `_add` was missing |
| `dCSV` constructor forwards delimiter and comment string | `dCSV("strings/test.csv", ";", "#")` | The `;` delimiter is used | Both were silently ignored |
| `dCSV.refresh()` clears the matrix | Call `refresh()` twice | Row count stays the same | Rows duplicated per call |
| File ending in a separator | A CSV whose last line ends with `;` | Parses | `readn` at end-of-stream |
| 1-character keys | `csv["a"]` | Works | Crashed the A1-notation probe in `_get` |

`typeof` on these objects reports the **wrapped stream type** on purpose — use `instanceof`.

### 13.1 `>` file cache and string-IO fixes (2026-12-24, `lane/string-io`)

**T-150 `>` file cache.** Put `strings/test.txt` in the FM with the line `Key "v"`. Give a
marker `DRelayTrap` and a Design Note parameter read through `>`, e.g.
`DRelayTrapOnTarget=>strings/>test.txt>Key` (any parameter that reads `>` works). Fire it 100
times (`script_test` or a button). Expect the same value every time and no errors in
`monolog.txt`. Then, without `script_reload`, edit the file so its length changes: the new value
shows on the next fire. Edit it again keeping the length: the old value shows until
`script_reload` or the next return to the editor. Truncate the file to 0 bytes, fire (absent),
then refill it at the original cached length: the refill shows at once.

**Out-of-range `#offset`.** Read `>strings/>test.txt>Key>#9999` three times in a row. Expect the
parameter absent every time; before `0d88e1f` the first evaluation returned the value.

**T-151 CRLF line form.** Save `strings/test.txt` with Windows line endings containing
`Num: 7`. Read it with `>strings/>test.txt>Num:>#0>1,0` (e.g. as a `Count` or `Delay` value) and
print it with `[ScriptName]Debug=1`. Expect the integer `7`, not the string `"7\r"`.

**T-157 empty file.** Make `strings/empty.txt` with zero bytes and read
`>strings/>empty.txt>Key`. Expect the parameter to resolve as absent (`null`) and no script error
in `monolog.txt`.

**T-103.** Not reachable through `>` in normal use: it needs a key that starts with the
separator. Covered by sqtest only.

### 13.2 `>` path cache, read guard, offset warning (T-155, T-141, T-140 — `8133173`)

Same `strings/test.txt` (`Key "v"`) and `DRelayTrap` as 13.1.

**T-155 path cache.**
1. Fire twice: value `v` both times.
2. Delete `strings/test.txt` and fire: the parameter is absent and `monolog.txt` shows "test.txt
   not found" from `dblob.open`, but no script error (T-141).
3. Restore the file and fire: `v` again, without `script_reload`.
4. Start with a missing `strings/late.txt` read through `>`: absent. Create it: the next fire
   finds it.

**Old:** the same values — this is a speed change (one engine path search per evaluation saved).
Step 2 would not reach the guard before, because the path was searched every time.

**T-140 offset warning** (`8133173`, monolog-only and `>=` since `7f4a947`).
`>strings/>test.txt>Key>#9999`: absent as in 13.1, plus a "Warning: Offset #9999 is at or past
the end of file test.txt" line in `monolog.txt` for every evaluation, and **no** text on screen.
`#<file length in bytes>` warns too; `#0` must not warn. `>strings/>test.txt>Key>NoSuchKey`
reads from 0 and prints "Offset NoSuchKey not found …" to the monolog only (it used to be on
screen as well).

---

### 13.3 `>` empty fields skip a field (T-117, `775ae71` + follow-up)

*Was:* `split(str, ">")` dropped every empty field and only the leading one was put back, so
the documented form with an empty offset collapsed: in `>strings/>testfile.txt>Line:>>1,0` the
`1,0` moved into the offset slot, was searched for as an offset key, and the read fell back to the
`"` separator. Now a string with `>>` is split by `DScript.SplitKeepEmpty`, which keeps the empty
field. Strings without `>>` still take native `split()`. A trailing `>` still adds no field.

`strings/testfile.txt`:

```
Line: rest of line
Single 'quoted'
```

```
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=>strings/>testfile.txt>Line:>>1,0
DRelayTrapOn=Test;DRelayTrapDebug=1;DRelayTrapTarget=>strings/>testfile.txt>Single>>'
```

**Pass:** the first resolves `rest of line`, the second `quoted`, and the monolog has no
`Offset … not found` warning. **Old:** `Warning: Offset 1,0 not found`, and null.
Regression check: `>strings/>testfile.txt>Line:>#0>1,0` still resolves `rest of line`.
`>strings/>testfile.txt>>#0` (no key), `>strings/>>Line:` (no file) and
`>strings/>testfile.txt>Line:>#0>1,0>x` (7th field) each give the `File operator '>' wrong format`
ERROR and null.

**Behaviour change:** `>[me]>>objnames` (a doubled `>`) used to read the object name, because
`split()` dropped the empty field. Now it is the `wrong format` ERROR; `>[me]>objnames` still reads the
name, and `>>objnames` (no object) gives the ERROR and null, no script error.

## 14. ⚠ Persistence chain (`DPersistentSave*`, `cDSaveHandler`)

This subsystem had four independently fatal bugs; nothing in it could have worked. Test it as one
end-to-end scenario rather than as isolated fixes.

**Setup** — a Marker in mission 1:

```
DPersistentSaveSimpleOn=Test;DPersistentSaveSimpleEventName=MyEvent;DPersistentSaveSimpleClearAtNewGame=1;DPersistentSaveSimpleDebug=1
```

and a Marker in mission 2 reading it back:

```
DPersistentSaveOn=Sim;DPersistentSaveEventID=1;DPersistentSaveDataMatch=1;DPersistentSaveTarget=<objB>
```

**Run:**
1. New game, mission 1, `script_test` the writer.
2. Finish mission 1, enter mission 2.
3. Confirm the reader relays.
4. Start a **new** game and confirm `ClearAtNewGame` wiped the record.

| Fix | What it unblocks | Old symptom |
|---|---|---|
| Timestamp key `"DTimestamp"` (was `"Timestamp"`) | The record is found at all | Never found |
| `DoOn` uses the same `ClearAtNewGame` default as `OnBeginScript` | Write and read agree | The default configuration wrote a file the read path never looked for |
| `base.DRelayMessages` (was `base.RelayMessages`) | Any relay out of these classes | Nonexistent method — throw |
| `GetSaveRaw` guards both data markers before slicing | Reading a partially written record | Slice past the end |
| Slot scan handles a null `getParam2`, free-slot fallback tests integer keys | Finding a free slot | The `tostring` probe never matched, so no free slot was ever found |
| Fresh missions init `MissData` as a fixed-width `-`-padded string | First write in a new campaign | A raw `::blob()` has no `slice` |
| `SetEvent` writes single hex characters | Events 10–15 | Decimal writing shifted every other event |
| `event_id == 1` no longer duplicates the whole record | Event 1 | Record duplicated |
| `GetEvent` indexes from `len()` | Every read | Negative `[]` on a string throws |
| `DPersistentSave.OnSim` relays a stored `0` as "Off" | The Off arm | Unreachable — the extra truthiness gate |
| `DoOn`'s leftover `event_name` block removed | `AllowNewGame` | Undeclared assignment threw |
| `GetMissionPrint` guards the map-name slice | Short or unset `.mis` names | Slice error |

Diagnostics: set `DMissionDebug` to see the slot-shuffling output (it is now gated behind that flag
rather than printed unconditionally).

---

## 15. `DHub` — rewritten (T-40, `4d33fb4`; T-194, `21f7a3a`)

Design and decisions: [`docs/lanes/dhub-rewrite.md`](lanes/dhub-rewrite.md). dstest:
`tests/test_dhub.nut` (42 tests). Nothing below has run in DromEd.

Setup: a Marker `objA` with `DHub`, ControlDevice-linked to `objB`. `objB` carries a script that
reports what it gets (a `DRelayTrap` with `Debug=1`, or watch the monolog with `set deditor`).
Send messages with `script_test` / a button, or with the MCP bridge (`msg`).

```
DHubBar="TOn=A;Count=2";DHubBar2="TOn=B";DHubQux="TOn=Q;Delay=1;Repeat=-1";
DHubFrame="TOn=F;Delay=5F";DHubCondition="1==1";DHubTOn=TurnOn;DHubCnt="==";DHubCntCount=1
```

| # | Do | Pass | Old |
|---|---|---|---|
| 1 | `script_reload` | No error in the monolog. No "WARNING" or "ERROR" line from `DHub` | — |
| 2 | Send `Bar` three times | `objB` gets `A`, `B`, `A`, `B`, `B` (Bar's Count=2, Bar2 independent) | — |
| 3 | Send `BarResetCount`, then `Bar` | `A`, `B` again | — |
| 4 | Send `Cnt` twice | One `TurnOn` only: the top-level `DHubCntCount=1` applies | Read by accident |
| 5 | `DHubCondition="1==1"` stays a default | Steps 2-4 fire at all | The default was parsed as an entry and became `null`: nothing fired |
| 6 | Send `Qux`, wait 3 s, send `QuxStopRepeat` | `Q` every second, then nothing | — |
| 7 | Send `Frame`, then `StopRepeat` | `F` every 5 frames, then nothing; `DHandler` monolog shows no registration left | The per-frame repeat kept running |
| 8 | Send `Frame`, save, load | `F` keeps arriving after the load; no monolog error | `OnBeginScript` threw ("indexing null") |
| 9 | Add `DHubCopies=2`, `script_reload` | Editor ERROR line "DHubCopies is invalid"; nothing else changes | Silently ignored |
| 10 | Change `DHubBar` to `"TOn=A;Condition=_nothere.foo"`, send `Bar`, then `Qux` | A script error for `Bar`; `Qux` still works | `_script` stayed on `DHubBar` |
| 11 | MCP `eval`: `DHub.DGetStringParam.call(::DHandler, "On", "def", "TOn=a;On=b")` | `"b"` (T-194). Note: `"On = b"` (space before `=`) now gives `"def"`, it gave `" b"` | `"def"` |
| 12 | Change `DHubBar` to `"TOn=A;To=player"`, `script_reload` | Editor ERROR "DHubBar: To is not a DHub entry parameter, ignored." | Silently ignored |
| 13 | `DHubBar="TOn=Qux;Target=[me];PostMessage=0;ExclusiveMessage=1";DHubBar2="TOn=B";DHubQux="TOn=C"`, send `Bar` | `objB` gets `C` only; `Bar2` does not run (review F-1, `b38d207`) | `C`, `B` |

---

## 16. Changes with no runtime behaviour to test

Verify by inspection / absence of regressions only.

| Change | Commit | Check |
|---|---|---|
| Debug prints stripped from Core | `1cb3d71` | Monolog is quiet during normal play. `DCheckString`, the hottest function in the framework, no longer prints unconditionally. `DTrapSetQVar`'s "Setting x to y" now honours `[Script]Debug` instead of writing an on-screen message in the shipped game |
| Debug prints stripped from SFX / File&Blob / ModdingTools | `a44cdd3` | Same. `DPersistentSaveTrap` no longer writes "Event Data is" to the screen. The stray top-level snippet at the end of `DScript_ModdingTools.nut` (which printed "yes"/"nope" on every compile) is gone |
| Config layers deduped | `e51b4c0` | `enum eDAutoTxtRepl` is declared once (was twice in the const table); `gDModTable`/`gDTexTable` are built once per load. `kReplyMessage` lives only in `DSConfigFix.nut`. Texture replacement still works |
| `.gitignore` fixed | `e51b4c0` | `backup/` and `obj/` are ignored (they used backslashes and were not) |
| Comment corrections | `fc9e2aa` | No code touched. Notably: `DBaseTrapBlockMessage=` never existed — the real parameter is `ExclusiveMessage`; and `DHitScanTrap`'s raycast comment now documents the API-11 integer flags the code actually depends on |
| `tools/latin1_patch.py`, `tools/dsedit.py`, `tools/check_files.py` | `7b1d1b5`, `cf96e65` | Run `python3 tools/check_files.py --base <ref>` after any `.nut` edit. The two byte-safe editors were removed on 2026-12-24 when Core became UTF-8 (T-93) |
| `kDegToRad = 0.0174532925` (T-163) | `e9ae424` | Was 0.01745: "90" was 89.983° inside the matrix maths. Invisible in play; HUD recipes in [`HUD_ROTATION.md`](HUD_ROTATION.md) cover it |
| Lost characters restored in `DScript File&Blob.nut` | `7b1d1b5` | 6× U+FFFD repaired from `backup/` (a fold-marker banner and one comment). Comments only, no code |
| Manual: `>` begin,end form written `>>skip,end` (T-214) | `f97acde` (`tools/odt_docgen.py`) | The manual showed `>Path>File>Keyname>>#skip,#end`; a literal `#` reaches `tointeger()` and throws. The ODT now shows `>>skip,end` and says to write plain numbers (`>>3,0`). Open the regenerated `DScript0.81.odt` and search for `skip,end` |

---

## 17. State of this branch

### 17.1 Head of the branch

The newest change is `dfdfb55` — the T-94 sweep for the remaining multi-character `split()`
separator sites: the `{` distance-filter header (section 3.10) and the two `DAutoTxtRepl` CSV
parsers (section 3.12). `check_files.py` reports a raw bracket-census drift on `DScript Core.nut`
from that commit; it is comment and string bytes only, and a comment-and-string-aware balance check
came out even. Verify against the `{` recipes rather than the census.

### 17.2 Not fixed, by design

- **T-94 remainder** — the fourth `split()` site, `DScript_ModdingTools.nut:722`, sits inside the
  dead `/* DImportObj */` comment block and needs no fix.
- **T-91 as a design property** — hardened at the known sites, but any new code mutating `_script`
  must still restore it on every exit path. `RepeatForCopies` and `DHub.OnMessage` now restore on
  every exit (section 12.4); the hand-juggled `DTrigger` sites still restore on normal paths only.
- `DScript_ModdingTools.nut` has never had a line-by-line review (skipped mid-run in wave 2).
- The undercover suite's *tracked* bugs are fixed, but the suite has no line-by-line review either.

### 17.3 After verification

`docs/OPEN_TASKS.md` still marks the fixed `T-nn` rows as open. Flip them — and the matching
entries in `docs/KNOWN_ISSUES.md` — once DromEd confirms each area, not before.

---

## 18. Sign-off sheet

| Area | Section | Result | Notes |
|---|---|---|---|
| Operators (`DCheckString`) | 3 | | |
| `DBaseTrap` staging | 4 | | |
| `DRelayTrap` / `DTrigger` ⚠ | 5 | | |
| `DScriptHandler` ⚠ | 6 | | |
| QVar system | 7 | | |
| Library helpers | 8 | | |
| General — buttons / hitscan | 9.1–9.3 | | |
| General — utility traps | 9.4 | | |
| General — undercover | 9.5–9.6 | | |
| SFX — ray / camera | 10.1 | | |
| SFX — HUD ⚠ | 10.2–10.3 | | |
| SFX — inventory | 10.4 | | |
| SFX — tweq / teleport / drunk | 10.5 | | |
| Overlays | 11 | | |
| Copies / `_script` hardening | 12 | | |
| File & Blob | 13 | | |
| Persistence ⚠ | 14 | | |
| `DHub` (rewrite) | 15 | | |
| Editor tools — `DAutoTxtRepl` CSV | 3.12 | | |
| Shipping build (no ModdingTools) | 1.5, 5.1 | | |
| SS2 pass | 9.2, 10.3 | | |
| NewDark 1.29 (API 12/13) | 19 | | |

---

## 19. NewDark 1.29 (API 12/13, feature-detected)

DScript stays on API 11. API 12/13 calls run only behind `DScript.HasEngine` (T-219), so every
recipe here needs **1.27 and 1.29**: 1.27 proves the old path is unchanged, 1.29 proves the new
one. The evals use the MCP bridge (`d.call("eval", …)`). The expression runs with the bridge script
instance as `this`. Write `::SqRootScript.LinkSource` anyway, because the code calls that static form.

Group R work on `newdark/v1.29`. Evals that only probe new engine behaviour run on **T2 1.29** unless a step says otherwise. "Eval" means
`d.call("eval", "<expression>")` through the MCP bridge (see CLAUDE.md, "Driving DromEd"); the
bridge prints `result: <value>` to `monolog.txt`.

### 19.1 Native queries (T-234 `5acb6b5`; T-225, T-231 evaluated, no code — `lane/nd-queries`)

**T-234 `LinkSource`.** Run in priority order:

1. `"LinkSource" in ::SqRootScript`. **Pass:** `true` on 1.29, `false` on 1.27. On 1.29 also
   `DScript.HasEngine("SqRootScript.LinkSource")`, which should be `true`.
2. Static call, with `<a>` any object that has a `ControlDevice` link (one expression):
   `::SqRootScript.LinkSource(Link.GetOne("ControlDevice", <a>)) == sLink(Link.GetOne("ControlDevice", <a>)).source`. **Pass:** `true` (the object id of
   `<a>`). A throw means the native needs a script instance. Then `_dFROM` throws for every stim
   message on 1.29, so revert 5acb6b5.
3. Stim recipe: an object with `DRelayTrap` and `DRelayTrapOn="WaterStimulus";DRelayTrapTarget="[source]";DRelayTrapDebug=1`
   (or `DSpy`) and a Water receptron with the "Send to scripts" effect, hit by a water arrow. **Pass:** the same `[source]` object on 1.27 and 1.29. With
   `DSpy`, the `source`/`sensor` rows show the same object on both versions.
4. Lower priority: `::SqRootScript.LinkSource(-<l>)` (reverse id) against `sLink(-<l>).source`,
   and `::SqRootScript.LinkSource(999999)` (dead id). The result is information only: the stim
   path never passes either.

**T-225 trait/spatial queries: kept in Squirrel.** These evals decide whether a native path can
ever return the same result (`OPEN_TASKS.md` T-225 explains why). Record the answers in the 1.29
Custom reference.

1. Constants: `"eTraitQueryType" in getconsttable()` and `"kTraitQueryAllDescendents" in getconsttable()`.
   Then print all seven values (`kTraitQueryArchetype`, `…Donors`, `…Descendents`, `…Transitive`,
   `…AllArchetypes`, `…AllDonors`, `…AllDescendents`) in whichever form exists. **Wanted:** whether
   `All* == base | Transitive`.
2. Fixture: metaproperty `DstM`; archetype `DstA` with `DstM`; concrete `o1` (archetype `DstA`);
   `o2` (archetype `DstA`, plus `DstM` directly — the diamond); `o3` (any archetype, `DstM`
   directly). Compare, as strings:
   ```
   (function(){ local a=[], s=""; DScript.GetAllDescendants("DstM", a); foreach (o in a) s += o + " "; return s })()
   (function(){ local s=""; foreach (o in Object.GetAll("DstM", <AllDescendents value>)) s += o + " "; return s })()
   ```
   **Wanted:** whether the native set lists `o2` once or twice, whether it contains `DstA` (negative
   id) or `DstM` itself, and whether the order matches the walk's (for a single-object `@DstM`,
   the walk's last element wins). Repeat with `GetAllDescendants("DstM", a, false)` against
   `<Descendents value>` (the `*` operator).
3. Spatial: three markers of archetype `DstP` at distances 2, 5 and 8 from an anchor that also
   inherits from `DstP`. Run `Object.FindDescendentsSpatial(<anchor>, "DstP", 5.0, 10, true, true, false)`
   as a string like in item 2. **Wanted:** whether 5 is included (the `{` filter keeps
   `dist == r`), whether the anchor itself is included, the order (closest first?), and what
   `number` = 0 or -1 returns ("all"?). Also check that `FindDescendentsSpatial` is the name that
   exists (`DScript.HasEngine("Object.FindDescendentsSpatial")`; the release note spells it
   "Descendants").

**T-231 indexed properties: proposal only.** If the author wants `->Prop:Field[n]`, first check
whether `Property.GetIndexed(obj, prop, field, 0)` or `…, 1)` addresses the first element.

### 19.2 NewDark 1.29 — persistence, timers, QVars (T-224, T-226, T-229 — `lane/nd-persist-timers`)

No code changed. These evals settle the questions that blocked the upgrade. Rationale and the
follow-up designs: [`docs/lanes/nd-persist-timers.md`](lanes/nd-persist-timers.md). Record every
result in that file and in the T-row.

**Priority order:** E7 first (it decides whether the existing persistence works outside the editor
at all, on 1.27 too), then T1–T5, then E1–E6, then Q1.

**E7 — does the persistence chain work in the game exe? (T-224, T-239..T-241; also applies to 1.27)**
1. In the install dir (and the FM dir), delete `taglist_vals.txt`, `*.dsav`, and any files named
   `DumpForBackups` / `NowSave`.
2. In **both** missions, put `DMissionFingerPrint=NDPTEST` into the Design Note of the
   `DScriptHandler` marker. Without it, the `[auto]` fingerprint includes the `.mis` name, so a
   mission 2 reader only looks for mission 2's record (T-241).
3. Mission 1 gets two writer Markers, each fired by a lever (`script_test` crashes the 1.27 game
   exe; levers work on both versions):
   ```
   DPersistentSaveSimpleOn=TurnOn;DPersistentSaveSimpleEventName=MyEvent;DPersistentSaveSimpleClearAtNewGame=1
   DPersistentSaveOn=TurnOn;DPersistentSaveEventID=1;DPersistentSaveData=1
   ```
   Mission 2 gets two reader Markers, each linked (`ControlDevice`) to a light or other visible
   target:
   ```
   DPersistentSaveSimpleEventName=MyEvent;DPersistentSaveSimpleClearAtNewGame=1
   DPersistentSaveOn=Sim;DPersistentSaveEventID=1
   ```
   Mission 2 also gets a third Marker, a lever-fired copy of the `DPersistentSaveSimple` writer
   with `EventName=MyEvent2`.
4. Play the campaign in `Thief2.exe`, not DromEd. Pull both levers in mission 1; in mission 2,
   watch the readers, then pull the `MyEvent2` lever.
5. Check the install dir:
   - `MyEvent_<hex>.dsav` appeared after mission 1. If not, `dump_cmds` doesn't work in the game exe.
   - `taglist_vals.txt` exists and holds a `$NDPTEST…` record in `Env Zone 63`.
   - Files named `DumpForBackups` / `NowSave` appeared. That would mean `dump_tagblocks_vals`, like
     `dump_cmds`, takes its argument as the output file name, so `SaveFile` never updates
     `taglist_vals.txt` (T-239).
   - Compare the `<hex>` of `MyEvent_<hex>.dsav` and `MyEvent2_<hex>.dsav`. It is `DTimestamp`, a
     **mission** QVar. Different values mean that `ClearAtNewGame=1`, the default, can't carry an
     event across missions (T-240). The mission 2 Simple reader not relaying shows the same.
6. Expected if everything works:
   - Both files are there and there are no `DumpForBackups`/`NowSave` files.
   - Both mission 2 readers relay.
   - The two `<hex>` values are equal.

   If no file appears at all, `dump_tagblocks_vals` / `dump_cmds` are DromEd-only and the whole
   persistence chain is editor-only. Record each result in T-224 / T-239..T-241 and in the
   `KNOWN_ISSUES.md` persistence row.

**T1–T5 — `SetPeriodicTimer` semantics (T-226).** Put this throwaway probe into `sq_scripts/` as
`zz_NdpTimerProbe.nut`, add `NdpTimerProbe` to a Marker, and remove both afterwards:

```squirrel
class NdpTimerProbe extends SqRootScript
{
	function Stop(why){
		if (IsDataSet("h")){ KillTimer(ClearData("h")); print("NdpProbe KillTimer " + why) }
	}
	function OnTest(){										// script_test <marker id>
		Stop("on restart")									// a leaked timer from an earlier row would double the ticks
		local g = (IsDataSet("g") ? GetData("g") : 0) + 1
		SetData("g", g)
		SetData("n", 0)
		SetData("h", SetPeriodicTimer("NdpTick", 2.0, g))
		print("NdpProbe start gen=" + g + " t=" + message().time)
	}
	function OnPing(){ OnTest() }							// 1.28+: script_ping <marker id> sends "Ping"
	function OnTimer(){
		local m = message()
		if (m.name != "NdpTick") return
		local n = GetData("n") + 1
		SetData("n", n)
		print("NdpProbe tick " + n + " data=" + m.data + " gen=" + GetData("g") + " t=" + m.time)
		if (n == 10) Stop("from OnTimer")
	}
	function OnTurnOff(){ Stop("from outside") }
}
```

A tick whose `data` differs from the current `gen` comes from a timer that should be dead. That is
a failed kill.

| # | Do | Expected for a safe switch | Record |
|---|---|---|---|
| T1 | Game mode, `script_test` the marker | Ticks every ~2 s (`t` steps ≈ 2000 ms), first tick ≈ 2 s after start (not immediately), `data` = current `gen` on every tick | first-tick delay, step, data |
| T2 | Let it run to tick 10 | `KillTimer from OnTimer` printed, **no tick 11** within 10 s | does a kill from inside its own `OnTimer` work |
| T3 | Restart, at tick ~3 send `TurnOff` (a lever linked to the marker, or bridge `msg <id> TurnOff`) | No further ticks | does a kill from outside work |
| T4 | Restart, quicksave at tick ~3, run to ~6, quickload | Ticks resume at 4 with the same `data`, still 2 s apart; the kill at 10 still stops them, so the handle from `GetData("h")` is still valid after the load | persisted? handle valid? |
| T5 | Optional: cause one long frame hitch while it runs (pausing doesn't count, because the sim clock stops) | No burst of several ticks with the same `t` | burst count |

Expected for a safe switch means T1–T4 hold (and T5 if it was run). If any row fails, T-226 stays
"won't switch" and gets a note saying why. If quicksave/quickload doesn't work in DromEd game mode,
run T4 in `Thief2.exe`: `script_test` works in the game exe from 1.28 on, or add
`function OnTurnOn(){ OnTest() }` and use a lever.

**E1–E6 — tag block semantics (T-224).** DromEd, a mission loaded, edit mode is fine. Save the
mission before this block in case an eval crashes DromEd. **Don't save mission or gamesys after
E5/E6**: they write campaign vars.

| # | Eval / command | Expected | Settles |
|---|---|---|---|
| E1 | `eWhichVarFile.kCampaignVar` | `2` | enum value (from the C++ header order) |
| E2 | Pick a zone N that has a texture in Mission Variables → Environment Maps (set one if none does). `::Engine.GetTagBlock("ENVMAPVAR", "Env Zone N")`, `typeof ::Engine.GetTagBlock("ENVMAPVAR", "Env Zone N")`, and the first with `"Environment Maps"` as name | The tag-name form returns that texture string (`typeof` = `"string"`), the label form `null` | whether `name` is the tag or the dialog label; value type |
| E3 | `cmd dump_tagblocks`, then open `taglist.txt` | A list of tag blocks | whether the list shows which var file each block belongs to; note every **campaign** block |
| E4 | `::Engine.GetTagBlock("ENVMAPVAR", "Env Zone 0", eWhichVarFile.kCampaignVar)` | `null` (ENVMAPVAR is a mission var) | how a wrong var file fails: `null`, `""`, or a throw |
| E5 | `::Engine.SetTagBlock("DSCRIPTNDP", "Foo", "bar", eWhichVarFile.kCampaignVar)`, then `::Engine.GetTagBlock("DSCRIPTNDP", "Foo", eWhichVarFile.kCampaignVar)` | A failure return, then `null` (or a throw) | whether arbitrary blocks or fields can be created (expected: no) |
| E6 | Only if E3 found a campaign block with a string field: set it, then in game mode quicksave, change it, quickload, read it. **Don't save the mission or gamesys afterwards** (editor campaign-var changes were buggy before 1.28, `modders_notes.txt`). If DromEd game mode can't quickload, use `Thief2.exe` | Value rolls back with the load | lifetime: savegame-bound (not a replacement for the disk file) or not |

**Q1 — `Quest.GetFirst/GetNext` calling convention (T-229, informational).** Game mode with a few
mission QVars set:

```
(function(){ local n = string(), v = int_ref(), c = 0; if (::Quest.GetFirst(eQuestDataType.kQuestDataMission, n, v)) do { c++ } while (::Quest.GetNext(n, v)); local t = 0; foreach (k, x in ::Quest.GetAllVars(eQuestDataType.kQuestDataMission)) t++; return c + " / " + t })()
```

Expected `N / N`, the same count both ways. Record the result in the 1.29 Custom reference next to `GetFirst`.

### 19.3 NewDark 1.29 — scripts, paths, UI, bridge (T-228, T-230, T-232, T-233, T-238, T-243, T-244 — `13b722d`, `4b8c134`, `lane/nd-scripts-ui`)

Run on **T2 v1.29** DromEd; the "API 11" lines on **T2 v1.27** (or confirm by reading the log that
nothing new was called). Evals go through the MCP bridge (`eval` op, one expression) — on 1.29 the
bridge itself is the first thing to check (19.3 step 1).

Both new switches are consts in `DSConfigDefault.nut`, **off** by default. Turn one on with a line in
`DSConfigMyFM.nut` (`const kDAddScriptViaLink = true`), then `script_reload`.

**1. Bridge in game mode (T-243) — first, everything below uses it.** `DMCPBridge` on a marker,
game mode, `Dromed(root).call("ping")`.
- **New:** `status ok` within a second; `monolog.txt` has no error from `DMCPBridge.OnBeginScript`.
- **Old:** "the index '_script' does not exist" at `BeginScript`, and `ping` timed out in game mode
  (only `script_test` worked).

**2. `script_ping` as edit-mode trigger (T-238).** `DROMED_MCP_CHECKLIST.md` E5/E6: write a request,
`script_spy_obj <bridge objid>`, `script_ping <bridge objid>` (try `script_ping <bridge objid> MCPPoll`
if the usage takes a message name).
- **Expect:** the request runs (frame on the log, ack file). Record the exact syntax and the message
  name the spy shows. If the name is not `Ping`/`ScriptPing`/`MCPPoll` nothing runs: report it, the
  bridge's `OnMessage` list needs it.
- Also try `script_ping` on the bridge's **archetype** (sends to all descendants): only objects with
  `DMCPBridge` react.

**3. Names exist (evals, 1.29).** One `eval` per line, without the `//` comment (the bridge wraps
the text in `return (…)`):
```
"LockMovement" in Camera                    // true
"GetModPath" in Version                     // true
"BroadcastOnAllLinksMany" in Link           // true (T-228's API 12 stand-in)
linkkind("Script")                          // non-zero
"TextMessageFormatted" in DarkUI            // true
```
On 1.27 all five must be false/0 — then nothing below changes behaviour there.

**4. `DAddScript` via `Script` link (T-228), `kDAddScriptViaLink = true`.** Object `T` (no scripts)
with a `ControlDevice` link to a door; trap `A` with `DAddScript`, Design Note
`DAddScriptScript="DRelayTrap"`, `ControlDevice` link `A → T`.
1. `msg` op `TurnOn` to `A`. Eval `LinkTools.LinkGetData(Link.GetOne("Script", T, T), "")` →
   `"DRelayTrap"`; `Property.Get(T, "Scripts", "Script 3")` → `""` (slot untouched). If the data reads
   empty or errors, the field name is not `""`: try the Link editor's field name and report it.
2. `msg` `TurnOn` to `T`: **the door opens** = a link made at run time starts the script. If not,
   try once more after save + load (instantiation may happen only at load) and report which.
3. `msg` `TurnOn` to `A` again, then `check_scripts`: no duplicate `DRelayTrap` on `T`.
4. `msg` `TurnOff` to `A`: the link is gone; `msg` `TurnOn` to `T` no longer opens the door (does
   removing the link end the script instance? report).
5. Put `ForeignScript` in `T`'s slot 4 beforehand: steps 1–4 leave it alone, also a TurnOff with no
   link present. If `T`'s archetype already lists `DRelayTrap` in a slot, no link is added.
6. `DImUndercover` with mode 8 on an AI whose slot 4 holds a foreign script: it gets a
   `DNotSuspAI` `Script` link instead of the `M-DUndercover8` metaproperty (with another `DNotSuspAI*`
   level in slot 4 or as a link it keeps the metaproperty). `TurnOff` of the undercover object
   removes the link, as it removes the metaproperty.
- **Switch off / 1.27:** the old behaviour — `Script 3` written and cleared (§9.4).
- If step 2 holds, propose flipping the default to `true`.

**5. `>` mod paths (T-230).**
```
(function(){ local s = ::string(); local r = ::Version.GetModPath(s, 0); return r + " '" + s.tostring() + "'" })()
(function(){ local s = ::string(); local r = ::Version.GetModPath(s, -1); return r + " '" + s.tostring() + "'" })()
```
Record both (index 0 path; the `-1` join format; return value 0/1). Then, with a mod path configured.
For a non-`.str` file `>` ignores the path field and looks the name up relative to each search root,
so put the files at the **root** of the directory named and use an empty path field:
1. `ndmod.txt` (`Key "mod"`) **only** in the mod dir: `>>ndmod.txt>Key` → `mod` on 1.29 (absent on
   1.27 *unless* `FindFileInPath("install_path")` already searches mod paths — report which: that
   decides whether T-230 is needed at all).
2. `ndfm.txt` only in the **FM** dir (FM run via the FM selector): does `>>ndfm.txt>Key` find it on
   1.27 and on 1.29? (Not changed here; answers T-72.)
3. A file in both the game dir and a mod dir: the game dir copy wins on both versions (unchanged).

**6. `DDirector` movement lock (T-233), `kDDirectorLockMovement = true`.** A working camera ride (§10.1).
1. Switch **off** first: during the ride hold W; eval `Object.Position(PlayerID)` before/after. If the
   player does not move anyway, the lock is not needed — report and stop here.
2. Switch on: the player cannot walk during the ride; mouse look, inventory and UI as before (the
   `HIDE_UI_ELEMENTS` + `Contains` hack still runs). After the ride: walking works again.
3. Save mid-ride, load: still locked; ride end unlocks. Also end the mission mid-ride (`goto_mission`
   or quit to menu): the next mission is not locked.
4. `DDirectorFreelook=1` and `DDirectorAllowCancel=2`: never locked, and the ride's end releases no
   lock it did not set (data key `MoveLocked` on the DDirector object).
5. If `LockMovement` locks the *camera* (view) instead of the player, report it — the switch stays off.

**7. Ride saved while running (T-244), any version.** Default ride (no `DDirectorFixedTime` key),
save mid-ride, load.
- **New:** the ride continues and ends normally, no error. With `DDirectorFixedTime=0` it also
  continues (per-frame updates re-registered; not for a Freelook ride, which has none).
- **Old:** "indexing null with string" from `DDirector.OnBeginScript` at the load when no other
  per-frame script ran; a `FixedTime=0` ride froze.

**8. `TextMessageFormatted` (T-232, no code change — data for later):**
```
DarkUI.TextMessageFormatted("TL", 0, 4000, null, 10, 10, kMsgAlignLeft | kMsgAlignTop)
kMsgAlignLeft ; kMsgAlignCenter ; kMsgAlignRight ; kMsgAlignTop ; kMsgAlignMid ; kMsgAlignBot ; kMsgTextAlignCenter ; DEFAULT_MARGIN
```
One `eval` per name. Record the values and where "TL" appears.
