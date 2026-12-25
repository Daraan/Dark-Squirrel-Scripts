# Lane L — DHub rewrite (T-40), design

Branch `lane/dhub-rewrite`, from `kepler/explore-current-project-state` @ `dd43b21`.
Phase 1: design and probes, **no Core edit yet**. Probes: `tools/dstest/known_bugs/test_dhub.nut`
(23 tests: 11 pass on the current code, 12 fail — 10 defects, 1 manual-vs-code question, T-194).

## 1. What DHub is for

The manual (0.71 ODT, DHub section) describes "multiple DRelayTraps in one object":

- An **entry** is `DHub<Msg>="Param=Value;Param=Value"`. Receiving `<Msg>` runs that entry. Even
  with only the defaults, an entry must be written, at minimum as `DHub<Msg>="=="`.
- **Numbered entries** `DHub<Msg>2=…`, `DHub<Msg>3=…` run in order on the same message. A gap ends
  the chain. They are DHub's form of copies.
- **Parameters** have no prefix inside the string. They are the DBaseTrap/DRelayTrap ones "beside
  [T]On/Off": `TOn`, `Target`/`TDest`, `Delay`, `ExclusiveDelay`, `Repeat`, `Count`, `Capacitor`,
  `CapacitorFalloff`, `FailChance`, plus `Condition`, `ExclusiveMessage` and `Debug`, which the code
  supports. All operators work in values. Values have no quotes and should have no spaces.
- **Defaults**: `DHub<Param>=value` applies to every entry that does not set `<Param>`.
- **Control messages**: `ResetCount` resets every entry's Count, `<Msg>[n]ResetCount` resets one.
  `StopRepeat` stops every infinite repeat. `<Msg>[n]StopRepeat` stops one entry's repeat, whether
  it is finite or infinite.
- Default action: `TurnOn` to `&ControlDevice`.

Reading the manual's intent: an entry reacts to its message only. It has no `On`/`Off` list and no
Off direction, and it relays `TOn`.

## 2. State of the code (`DScript Core.nut:2954-3162`)

Already fixed on this line: T-13 / T-14 (`52652a7`), T-102 `_script` restore (`010a7a1`), the
`find(k) < 0` compare (now `== null`, `:3132`), the missing `base.constructor()` (`:3010`), the
On/OffCapacitor slots (`:3053-3060`, editor only), the `!find("=")` 0-vs-null test (`:3019`), and
the odd-token crash (`:3021-3024`: `SplitAny` plus a warning, and the loop stops at `i + 1 < len`).
The line numbers in `review/wave1/dhub.md` and in the T-13/T-14 rows are from before these changes.

Open. "Probe" names the failing test in `known_bugs/test_dhub.nut`:

| # | Where | Defect | Probe |
|---|---|---|---|
| D1 | constructor `:3016-3019` | Any `DHub<x>` whose value contains `=` is taken as an entry. `DHubCondition="1==1"` is parsed as a sub-Design-Note and becomes `null`, and the `null` condition then blocks every entry | default DHubCondition … swallowed |
| D2 | constructor `:3021` | `SplitAny(str, "=;")` cuts at every `=`, so `Condition=1==2` turns into `Condition=1` (true) followed by a stray token | '=' inside a sub-entry value |
| D3 | `OnMessage :3142` | `(classname + msg) in userparams()` also matches defaults: a message `Delay` "fires" the `DHubDelay` default as an entry | message named like a default |
| D4 | constructor `:3040` | Entry Count/Capacitor slots are set up in the editor only. A DHub created in game mode ignores Count (the T-37 case for DHub) | entry Count … game mode |
| D5 | `OnMessage :3123-3138` | `<Msg>StopRepeat` and `StopRepeat` kill `DelayTimer` only. A per-frame repeat (`Delay=nF`) has no timer and stays registered (the T-40 note) | both StopRepeat probes |
| D6 | `OnBeginScript :3077` | Tests `data[0] == 'F'`. Since T-70 the data is `<action>F<key>`, so after a load a per-frame entry goes to `PerMidFrame_ReRegister`, whose database is `null`: **`OnBeginScript` throws** ("indexing null with string"). The same setup on a `DRelayTrap` survives the load | per-frame … after a load |
| D7 | `OnTimer :3098` | After handling its own `…Delayed`/`…Falloff` timer it still runs `OnMessage()`, so a `DHubTimer` entry fires on every internal delay | internal Delayed timer |
| D8 | `DGetParamRaw :2988-2991` | Every `<entry><Key>` lookup falls back to `DHub<Key>`, `On`/`Off` included. A default `DHubOn=Other` changes which message every entry reacts to (DBaseFunction asks `<entry>On` before `DefOn`) | default DHubOn |
| D9 | `OnMessage :3148-3153` | A throw in the entry loop (`Condition=_nothere.foo`) skips the restore at `:3155`, so `_script` stays on `DHubBar` (T-91 row; lane K leaves it to this lane) | throwing entry condition |
| D10 | constructor `:3038`, `:3063` | Writes into the table `userparams()` returns: `DN[entry] = null` and adds `<entry><Key>` slots. This rests on the engine handing out one mutable cached table per instance. If the engine caches per object, other scripts on the object see the change | (not testable in the mock) |
| D11 | `DGetParamRaw` / constructor | Flattening `<entry><Key>` into the Design Note namespace collides with real keys. An entry for the message `BarCount` and entry `Bar`'s `Count` are the same key | — |
| D12 | `:2982` `DHubParameters` | Incomplete: it lacks `CountOnly`, `ToQVar`, `PostMessage`, the On/Off variants and `Copies`. Its only user is the StopRepeat filter | — |
| T-194 | `:532` `DGetStringParamRaw` | Checks the first hit only: `("On","def","TOn=a;On=b")` returns `"def"`. Its only caller is `DHub.DGetStringParam`, which the 0.71 manual documents as public API | T-194 |

Baselines that pass today and must keep passing: single entry, `"=="`, defaults, numbered chain
with a gap, per-entry Count and both ResetCount forms (`Bar2ResetCount` too), Capacitor, timer
repeats with both StopRepeat forms (finite and `Bar2StopRepeat` too), ExclusiveMessage, and Count,
Capacitor and a pending Delay across a game-mode load. The T-102 test in
`tests/test_copies_stale_script.nut` also stays green.

## 3. Proposed design

### 3.1 Entry registry, built once per instance

`_hub = {}` is created in the constructor (instances are rebuilt on load, so the constructor
runs again; nothing about the registry needs persisting). It maps entry name to parsed
sub-parameters: `{ DHubBar = {TOn="A", Count=1}, DHubBar2 = {…} }`.

Classification of a Design Note key `DHub<x>`:
1. `<x>` is a **reserved parameter name**: always a default, never an entry. The list, a static
   on the class that replaces `DHubParameters`, holds every name the framework reads for an entry:
   `On Off TOn TOff Relay Target TDest OnTarget OffTarget OnTDest OffTDest Count CountOnly Capacitor
   OnCapacitor OffCapacitor CapacitorFalloff OnCapacitorFalloff OffCapacitorFalloff FailChance
   Delay DelayMax Repeat ExclusiveDelay ExclusiveMessage Condition OnCondition OffCondition Debug
   PostMessage ToQVar Copies`.
2. Otherwise, a string value containing `=` makes it an entry. Exception (Q9): `<entry>Condition`
   and `<entry>ExclusiveMessage` are that entry's parameter even with `=` in the value
   (`DHubBarCondition="1==2"`), with an editor warning. Any other `<entry><Param>="…=…"`
   stays an entry for the message `<Msg><Param>` (`DHubGateOff`).
3. Anything else is ignored, as today. An empty value is already reported by `ReportEmptyParams`.

This fixes D1, D3 and D12. Every "is this an entry?" question asks `_hub`: dispatch,
ResetCount/StopRepeat loops, OnBeginScript, OnTimer.

### 3.2 Sub-entry parser

Split on `;`, then split each field at its **first** `=` (`DScript.DivideAtNext`), and strip
both sides:
- empty key (`"=="`, a stray `=`): skipped. This is what makes `"=="` a valid empty entry.
- field without `=` (the docstring's bare `Delay`): editor warning, skipped.
- `Relay` → `TOn` (legacy, as today).
- empty value (`Delay=`): kept as `""`, so the T-196 rules apply (an empty condition blocks).
  It gets the editor-only `ReportEmptyParams` message, because `ReportEmptyParams` never sees
  sub-values.
- numeric strings → integer/float, as today and as the engine does for top-level values.

This fixes D2. `;` still cannot occur inside a value, a limit the manual already states.

### 3.3 Lookup: no write into `userparams()`

`DHub.DGetParamRaw` / `DGetParam` keep their override role, but resolve through `_hub` instead
of the Design Note:

```
par starts with _script and _script is an entry:
    key = par.slice(_script.len())
    1. key in _hub[_script]          -> entry's own value
    2. "DHub" + key in DN            -> default   (DHubRelay accepted for TOn, see Q2)
    3. defaultValue
otherwise: plain DN lookup (base behaviour)
```

Every framework site that reads a parameter for the current `_script` goes through
`DGetParam`/`DGetParamRaw`, with or without a DN: `DCheckParameters`, `DCapacitorCheck`,
`DRelayMessages` (`PostMessage` without DN at `:2421`), `DoOn` (`ToQVar`), `DPrint`'s memo
(`:1711`), `ConstructSlots`, and `OnTimer`'s falloff (`:2037`). The ones that pass `userparams()`
fresh (`FrameUpdate :1923-1925`, `OnTimer :2025-2026`) are covered too, because the override
routes by name, not by table. That makes it safe to leave `userparams()` untouched, which fixes
D10 and D11. Q9: a top-level `DHub<Msg><Param>` key is read first, unless it is itself an entry.
`Relay` is only mapped inside the string and as the `DHubRelay` default, not as `DHub<Msg>Relay`.

`DIsKeyless` stays `false` (lane I opt-out).

### 3.4 Dispatch: call the checks directly, not `DBaseFunction`

`DBaseFunction` brings along On/Off lists, `DefOn`, `RepeatForCopies` and Stage 2's On/Off
branching, none of which an entry has. The entry loop calls the pieces directly:

```
OnMessage:
    msg = message().message
    control messages (3.6)
    name = "DHub" + msg; n = 1
    if (name in _hub):
        SourceObj = message()._dFROM
        try {
            do {
                _script = name
                if (DCheckCondition(DGetParamRaw(name + "Condition", true, DN))) {
                    if (DCheckParameters(DN, kScriptTurnOn)) DoOn(DN)     // DRelayTrap.DoOn -> TOn
                } else DPrint("Stage 2X …")
                if (DCheckCondition(DGetParamRaw(name + "ExclusiveMessage", false, DN))) { BlockMessage(); break }
                n++; name = "DHub" + msg + n
            } while (name in _hub)
        } catch (e) { _script = classname; throw e }                     // D9 / T-91
    _script = classname
```

This fixes D8, since `On`/`Off` are never asked, and drops `DefOn`/`DefOff`. The Stage 1/2 debug
lines come back as one `DPrint` per entry. Delay, Repeat, Count, Capacitor, FailChance and
ExclusiveDelay keep running through the unchanged `DCheckParameters`, with `_script` set to the
entry name.

### 3.5 Count/Capacitor slots and persistence

*As built:* `ConstructParameters` is overridden. `DBaseTrap.constructor` calls it with keep-existing
in game, and it builds `_hub`, then runs `ConstructSlots`
once per entry with `_script` set to the entry, and restores `_script`. That is what DTrigger does
for its T names (T-134). It replaces the editor-only block `:3040-3060`, which fixes D4, and in
game mode it keeps the persisted values.

All runtime state already lives under the entry name: SetData `<entry>Counter`, `…Capacitor`,
`…On/OffCapacitor`, `…InfRepeat`, `…DelayTimer`, `…FalloffTimer`; timers `<entry>Delayed`,
`<entry>Falloff`; per-frame registrations keyed `<id>_<entry>` (`CreateHashKey` reads `_script`).
Entry names come from the Design Note, so they are stable across a load. Nothing new needs
persisting.

### 3.6 Control messages, timers, BeginScript

- **ResetCount**: override `["On" + kResetCountMsg]` to just call `OnMessage()`. Without the
  override, the base handler runs its copy pass. In `OnMessage`, `msg` ending in `ResetCount`
  takes the prefix: empty means every entry in `_hub`, otherwise `"DHub" + prefix`. Set the
  `Counter` to 0 where it is set. Then fall through to the entry dispatch, as today.
- **StopRepeat**: prefix empty means for each entry, with `_script` set to it, `DStopInfRepeat()`.
  That deregisters per-frame repeats and kills infinite timers (D5). A specific
  `<Msg>[n]StopRepeat` does `DStopInfRepeat()` and also kills a pending `DelayTimer`, so it keeps
  ending finite repeats, as today and per the manual.
- **OnTimer**: a timer named `<entry>Delayed` / `<entry>Falloff` with `<entry>` in `_hub` gets
  `_script = entry`, `base.OnTimer()` (guarded), restore, **return**. Only other timers go on to
  `OnMessage()` (D7).
- **OnBeginScript**: for each entry with `InfRepeat` string data, re-register as
  `DBaseTrap.OnBeginScript` does, with the same `find("F") == 0 || == 1` test. This is about 8
  lines copied, because extracting them from DBaseTrap would be a Core edit outside DHub. Then
  restore `_script` and call `OnMessage()` (D6). This makes per-frame entries survive a load,
  which the manual says they do not (Q4).
- `FrameUpdate` and `OnEndScript` (`DeRegisterAll`) are inherited unchanged and work, because they
  take or match the entry name.

### 3.7 `DGetStringParam` / T-194

The new parser does not use `DGetStringParamRaw`. `DHub.DGetStringParam` stays as the documented
helper. Fixing T-194 means editing `DScript.DGetStringParamRaw` (`:532`), which is **outside
DHub**: loop `find(param, from)` until a hit is at index 0 or right after `;` **and** is followed
by `=`. It is about 10 lines and has no other caller. Needs your go (Q6).

### 3.8 Header and manual

Phase 2 drops the "should not work" line at `:21`, rewrites the class docstring (no `To=`, no bare
`Delay`, no `DelayMax`), replaces the 0.81 warning in `tools/odt_docgen.py`
(`AFTER_HEADING_NOTES`, DHub) with a short note on what changed, and updates the T-40 / T-194 rows,
`KNOWN_ISSUES.md` and `CHANGES_AND_VERIFICATION.md`.

## 4. Test plan

Phase 2 is test-first. `known_bugs/test_dhub.nut` moves to `tests/test_dhub.nut` with the fixes,
in small commits, each moving the tests it turns green:

1. Registry, classification and parser: D1, D2, D3, D11, plus an empty-sub-value test (stored
   `""`, the condition blocks, an editor message).
2. Lookup and dispatch: D8, D9 (throw test modelled on `test_trigger_throw.nut`), plus `Debug=1`
   per entry printing for that entry only.
3. Slots: D4, plus Count/Capacitor across a load (baseline).
4. StopRepeat, timers, BeginScript: D5, D6, D7, plus a pending `Delay` across a load (baseline)
   and a per-frame entry across a load that still relays after it.
5. T-194, if approved.
6. Answers to the questions below, each as a test.

Each step runs `known_bugs/test_dhub.nut` or `tests/test_dhub.nut`, then
`tests/test_copies_stale_script.nut` and the whole suite in halves (no call over 4 minutes),
then `check_files.py --base HEAD~1`. DromEd recipes go to `CHANGES_AND_VERIFICATION.md`.

## 5. Open questions for the user

**Decided by the user, 2026-12-24:**
- Q2: accept `DHubRelay` as the `TOn` default.
- Q3: numbered entries are independent.
- Q4: per-frame entries are re-registered after a load ("try to preserve").
- Q5: `DHubCopies` is invalid. It gets an editor-only error, like `ReportEmptyParams`.
- Q7: reserved names are accepted.

- Q1: no change. Only `StopRepeat` ends a repeat, as the manual says.
- Q8: deferred. `DelayMax` stays reserved and is not built. The docstring marks it "not
  implemented".

- Q6: fix `DScript.DGetStringParamRaw` itself (option a). Only callers of `DGetStringParam` pay for
  it, and nothing in the framework calls it.
- Q9: both forms. A top-level `DHub<Msg><Param>` wins over the entry string, with an editor
  warning when both are set. A key `<entry>Condition` or `<entry>ExclusiveMessage` whose value
  contains `=` is read as that entry's parameter, with an editor warning. Any other
  `<entry><Param>` with an entry value stays an entry (`DHubGateOff`, `DHubBarCount="TOn=D"`).

## Status

Implemented: `c9ce8a0` (DHub), `8a67ddd` (T-194), plus docs. dstest: `tests/test_dhub.nut` has 33
tests, and the whole suite and `--load-only` pass. DromEd: not run; recipe in
`CHANGES_AND_VERIFICATION.md` §15. Deviation from 3.5: `ConstructParameters` is overridden
instead of the constructor, so `DBaseTrap.constructor` builds the registry and the slots
(keep-existing in game) without a DHub constructor. Empty `Delay=` in an entry aborts with "no
valid format", exactly as a top-level empty `Delay` does.

Original question list:

Each has a recommendation; Phase 2 follows the recommendation unless told otherwise.

- **Q1 — same message on `Repeat=-1`.** The class docstring says "-1 until the message is
  received again". The manual says only `StopRepeat` ends it. The code does nothing, because a
  same-action message is ignored while the repeat runs. *Recommend: the manual (StopRepeat only,
  no change).*
- **Q2 — `DHubRelay` as a default.** The manual's example sets the script default as
  `DHubRelay="TurnOn"`, while its table says `TOn` "formerly Relay … no way to make this downward
  compatible". The code maps `Relay` inside entries only. *Recommend: accept `DHubRelay` as the
  `TOn` default too (one line), keep `TOn` canonical.*
- **Q3 — numbered entries and defaults.** Does `DHubBar2` fall back to `DHubBar`'s values before
  the `DHub<Param>` defaults? The manual gives defaults only. *Recommend: independent (`DHubBar2`
  → `DHub<Param>` → built-in).*
- **Q4 — per-frame entries across save/load.** The manual says per-frame delays are not save-game
  compatible. The base framework re-registers them now. *Recommend: re-register (3.6), and drop
  the manual's warning.*
- **Q5 — `DHubCopies`.** Numbered entries are DHub's copies. *Recommend: unsupported, ignored,
  documented. It is reserved, so it is never an entry.*
- **Q6 — T-194 outside DHub.** Edit `DScript.DGetStringParamRaw` (`:532`) in this lane?
  *Recommend: yes, small and isolated, with a test.*
- **Q7 — reserved names.** A message whose name is a parameter (`Delay`, `Count`, `Target`, …)
  cannot have an entry. *Recommend: accept, with the list in 3.1 and a sentence in the manual.*
- **Q8 — `DelayMax`.** It is listed in the DHub docstring but not implemented anywhere in the
  framework. *Recommend: drop it from the DHub docs, leave it reserved, and do not build it here.*
- **Q9 — flat keys.** `DHubBarCount=1` at the top level was read by accident before. *Recommend:
  not supported (in-string form only, per manual).*

## 6. Out of scope

`DBaseTrap`/`DTrigger` throw paths (lane K), QVar paths (lane J), `DelayMax`, and T-123 (inverse
message vs exhausted Count). An entry has no inverse message, so T-123 does not apply to DHub. (T-123 was fixed later on this
branch, `4c86f98`.)
