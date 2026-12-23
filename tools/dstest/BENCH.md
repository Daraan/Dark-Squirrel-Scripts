# dstest bench baseline

ROADMAP 2.1. Measure-only baseline for the per-message cost of the DScript core.
Re-run after any change to the hot path and compare against this.

```bash
bash tools/dstest/run_tests.sh bench.nut
```

- **Date:** 2026-12-23, commit `bb24237` + this bench (DScript code identical to `5004c93`).
- **Machine:** WSL2 Ubuntu 24.04 on an Intel Core Ultra 7 258V laptop; `sq` = Squirrel 3.2
  (tag `v3.2`, built by `get_sq.sh`).
- **Method:** [`bench.nut`](bench.nut) sends N = 10 000 `TurnOn` messages per scenario
  (`World.Send` + `World.Pump`), timed with `clock()` (CPU time). It then wraps
  `userparams`, `DGetParam`, `DGetParamRaw` and `DCheckString` on the script classes at runtime
  and counts calls over 100 more messages. Counts include recursive `DCheckString` calls.
  "effects/msg" = `DoOn`/`DoOff` calls or messages that reached the relay target.

## Current baseline — after the T-29 fix (commit `39386f5`, 3 runs)

Same machine and method. The relay now applies every `+` entry, so its effects and
`DCheckString` count went up — a behaviour change, not a regression. **Compare optimisations
against this table.**

| Scenario | µs/msg run 1 / 2 / 3 | `userparams` | `DGetParam` | `DGetParamRaw` | `DCheckString` | effects/msg |
|---|---|---:|---:|---:|---:|---:|
| `DBaseTrap` subclass, typical DN | 97.4 / 85.9 / 87.8 | 6 | 10 | 7 | 13 | 1 |
| `DRelayTrap`, typical DN | 281.9 / 248.1 / 266.3 | 8 | 14 | 11 | 18 | 4 |
| `DRelayTrap`, no Design Note | 113.2 / 104.1 / 106.2 | 7 | 12 | 10 | 12 | 1 |

## First baseline — before the T-29 fix (3 runs)

µs per message:

| Scenario | run 1 | run 2 | run 3 |
|---|---:|---:|---:|
| mock dispatch only (`BenchNoop`, no DScript) | 10.8 | 9.7 | 11.1 |
| `DBaseTrap` subclass, typical DN | 63.0 | 82.1 | 54.1 |
| `DRelayTrap`, typical DN | 156.3 | 154.5 | 119.2 |
| `DRelayTrap`, no Design Note | 97.0 | 94.4 | 79.9 |

Calls per message (identical in all 3 runs):

| Scenario | `userparams` | `DGetParam` | `DGetParamRaw` | `DCheckString` | effects/msg |
|---|---:|---:|---:|---:|---:|
| `DBaseTrap` subclass, typical DN | 6 | 10 | 7 | 12 | 1 |
| `DRelayTrap`, typical DN | 8 | 14 | 11 | 16 | 1 |
| `DRelayTrap`, no Design Note | 7 | 12 | 10 | 12 | 1 |

Design Notes used:

- `BenchTrap` (a `DBaseTrap` subclass): `BenchTrapOn="+FrobWorldEnd+TurnOn+[message]";BenchTrapCount=1000000;BenchTrapCountOnly=1;BenchTrapExclusiveMessage=0`
- `DRelayTrap`: `DRelayTrapTOn="+TurnOn+BenchPing";DRelayTrapOnTarget="+&ControlDevice+@BenchTarget";DRelayTrapCount=1000000;DRelayTrapPostMessage=1`
- `DRelayTrap` with no Design Note, one `ControlDevice` link.

Reading the numbers:

- Timings vary ±25 % between runs on this laptop. Trust differences well beyond that.
  The call counts are deterministic, so they are the metric to compare.
- `sq` is a proxy for `squirrel.osm`. Confirm any accepted optimisation in DromEd with
  `DPerformanceTest` (ROADMAP 2.3).
- The relay effect count is 1, not 2, because of T-29: `+` drops the first entry, so only
  `BenchPing` to `@BenchTarget` is sent. Once T-29 is fixed the relay row will show more
  `DCheckString` calls and effects. That is a behaviour change, not a regression.

## Hot-path candidates (from the call sites, ROADMAP 2.2)

The call sites were traced with `getstackinfos` in a throwaway variant of `bench.nut`.

1. **`DPrint` looks up its debug flag on every call, even with debug off.** In the base path
   `DPrint` runs 4–5 times per message (Stage 1/2/4A/5 …). Each call runs
   `DGetParamRaw(_script+"Debug")` without a DN, which calls `userparams()`
   (`DScript Core.nut:1583`). That is 4 of the 6 `userparams` and 4 of the 7 `DGetParamRaw`
   per message on the DBaseTrap row, and 5 of 8 / 5 of 11 on the relay row. The callers also
   build their message strings before `DPrint` decides not to print.
2. **Absent parameters and eagerly built defaults still go through `DCheckString`.** With no
   Design Note at all, a `DRelayTrap` makes 12 `DGetParam` → 12 `DCheckString` calls per
   message. They resolve defaults:
   - `DBaseFunction:1858/1869` call `DGetParam` twice each. The inner
     `DGetParam("DefOn"/"DefOff", …, this)` runs on every message, even when the DN sets `On`.
   - `DCheckParameters` reads `FailChance` twice (`:1985`, `:2019`), plus `Delay`, `Count`
     and `CountOnly`.
   - `DRelayMessages:2194` evaluates three nested `DGetParamRaw` defaults eagerly.

   This matches ROADMAP 2.2 items 1 and 3: parse each DN value once and skip
   `DCheckString` for plain defaults. The ranking above is by call count, and a count is not
   time. The strongest timing signal: the relay with a typical DN costs 40–60 µs/msg more than
   with no DN in every run, for only 4 extra `DCheckString` calls. Those calls re-evaluate the
   `+`/`&`/`@` operator strings, which is ROADMAP 2.2 item 1. Part of that gap is the mock's
   link and archetype scans for `&`/`@`.
3. **`userparams()` and `Copies` lookups that ignore the DN already in hand.**
   - `RepeatForCopies:1668` calls `DGetParam(name+"Copies", false, userparams())` on every
     message.
   - `DRelayMessages:2200` calls `DGetParam(_script+"PostMessage", true)` without a DN, so it
     costs one more `userparams()` (`:1547`).
   - `DBaseFunction` already receives `DN`. Passing it down, together with item 1, would bring
     `userparams` to 1 per message (ROADMAP 2.2 item 2).

   The mock caches the parsed DN like the engine does, so here the cost is the call and the
   lookup, not a re-parse.
