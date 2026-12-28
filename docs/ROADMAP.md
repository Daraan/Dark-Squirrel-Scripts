# DScript V2 — Roadmap to 1.0

Focus: the **base and core** — `DBasics`, `DBaseTrap`, `DRelayTrap`, `DTrigger`, `DScriptHandler`,
the `DScript` library table and the parameter operators in `DCheckString`. Every shipped script
inherits from them, so a core bug is a bug in every script, and a core cost is paid on every
message. Individual scripts (General, SFX, File&Blob, Overlays) come after.

Task IDs (`T-nn`) refer to [`OPEN_TASKS.md`](OPEN_TASKS.md).

## Priorities

| Priority | Meaning |
|---|---|
| **P0** | Blocks working on anything else (process, CI, branch state) |
| **P1** | Core crashes or a core feature is dead |
| **P2** | Core gives wrong results or is measurably slow; a script is dead |
| **P3** | Script-level wrong behaviour, polish, unimplemented extras, docs |

A task is **done** only when it has (a) a fix, (b) a dstest test that fails without the fix, and
(c) for engine-facing behaviour, a DromEd check. "Fixed by reading" is not done.

---

## Phase 0 — Foundation (P0)

| # | Item | Done when |
|---|---|---|
| 0.1 | **Ticket system = `OPEN_TASKS.md`** (decided 2026-12-23). Every new defect gets a `T-nn` row with priority, location, cause, fix, status; this roadmap orders the rows. Perf work gets rows too (prefix the problem with `perf:`) | New findings land as rows, not in commit messages only |
| 0.2 | ~~**CI.**~~ Written 2026-12-23: `.github/workflows/tests.yml` runs unittest, dstest, sqtest and `check_files.py` (census mode — `--base` gives false drift on multi-commit PRs). Steps verified in a fresh WSL clone; first real Actions run pending a push | Every push/PR shows green or red |
| 0.3 | **Branch state.** Land the merged cleanup-alpha + MCP-bridge line on `DScript-2`; retire the superseded branches | `DScript-2` is the one development branch |
| 0.4 | ~~**Green baseline.**~~ Done 2026-12-23: on the merged tree dstest 60/60, sqtest 76/76, Python 47/47; `DScript MCPBridge.nut` now loaded by `tools/dstest/runner.nut` | — |

## Phase 1 — Core works (P1/P2)

| # | Item | Tasks |
|---|---|---|
| 1.1 | ~~Fix the open core P1s, test-first~~ — T-120, T-28, T-29 fixed 2026-12-23 (pending DromEd). T-124 (`SetQVar` blob fallthrough) fixed 2026-12-24 (`e87b4e0`, pending DromEd) | T-124 |
| 1.2 | **One tokenizer that keeps empty fields.** `split()` dropping empty tokens caused T-20, T-29, T-104, T-117. Replace the ad-hoc `split` + index fix-ups in the operator parsers with one helper and test it | T-104, T-117 (+ guards T-20/T-29 regressions). **Progress 2026-12-24:** lane G (`lane/expression-path`) replaced the `_` expression parsing with a scanner that tokenizes operands (T-181, T-201, `CheckAndCompileExpression`); `DScript.SplitAny` serves the single-char separator sets (T-94, T-197). **Done 2026-12-25:** `DScript.SplitKeepEmpty` keeps empty fields; `>` (T-117), `<x,y,z>` and the `{…}` box (T-104) use it, pending DromEd |
| 1.3 | **Stop mutating `_script`.** `RepeatForCopies`, `DTrigger` and `DHub` rewrite `_script` and must restore it; a missed restore corrupts every later parameter lookup. Pass the effective name explicitly instead | T-91, T-112. ~~T-102, T-121, T-122~~ fixed 2026-12-24 (`403fdda`), ~~T-130, T-131, T-133~~ (`2ec9e0a`), ~~T-134~~ (`41fbe35`), all pending DromEd: `RepeatForCopies` and `DHub.OnMessage` restore on every exit, DTrigger's T handlers and T-side Count/Capacitor serve base and copies. Lane A (`lane/copies-script`) also: `c2a6b34` restores `_script`/`_TModus` on a throw in `TriggerMessages` and DTrigger's TDelayed/TFalloff branches; `2ec9e0a` pins DTrigger's re-register test (T-112). Lane K (`lane/script-throw-paths`) closed the rest: every remaining hand-juggled site outside `DHub` restores on a throw (T-91; the `DHub` sites go with T-40); the per-mid-frame T re-register (T-112) has no producer. Passing the effective name explicitly is not started |
| 1.4 | **Coverage of the universal parameters.** dstest cases for `Count`, `Capacitor`(+`Falloff`), `Delay`, `Repeat`, `ExclusiveDelay`, `FailChance`, `Condition`, `ExclusiveMessage`, `Copies` — On and Off paths, and across `World.Reload()` | ~~Done~~ 2026-12-23: 94 tests in `tests/test_dscript_params*.nut`; found T-121, T-122, T-123 (stop message for `Repeat=-1` can be swallowed — design decision). Not covered yet: per-frame `Delay=nF`, `DTrigger`'s T-namespace |
| 1.5 | **DromEd verification of the core fix wave.** Walk the core rows of `CHANGES_AND_VERIFICATION.md`, scripted through the MCP bridge where possible; flip `☑ pending DromEd` to verified. Start with the four ⚠ commits in `review/ROLLOUT-2026-08-05.md` | All core `☑` rows verified or reopened |

Turn-off and cleanup paths get the same attention as turn-on — the review found them
systematically worse.

### Remaining Core work (as of 2026-12-24, integration `2833f3f`)

The 2026-12-24 Core review ([`review/wave3/core-2026-12-24.md`](review/wave3/core-2026-12-24.md))
was worked through by lanes A, B, G, H and I. Still open in `DScript Core.nut`:

| Area | Tasks | Blocked on |
|---|---|---|
| QVar storage semantics | T-187: `$name` and expressions read only the engine QVar table | **user decision** (which store is authoritative) |
| QVar read/write consistency | T-182 (`_DoQVarChecks` bare `kMonolog`), T-183 (`$` shared-bin fallback), T-184 (`$` in `>` paths), T-192 (`DeleteQVar` of `kNonScalarCampaign`), T-200 (`SetQVar` scalar-campaign `BinGetTable` without `BinExists`) | nothing; one lane, test-first. T-187 first if it changes the model |
| Handler lifecycle | T-191 (overlays registered before the handler), T-199 (per-frame bookkeeping) | **DromEd answers**: are all constructors run before the first `BeginScript` (T-191); the per-frame questions in the review (T-199) |
| `DHub` | T-40 rewrite done (`lane/dhub-rewrite`, pending DromEd); T-210 `DelayMax` deferred | DromEd |
| `[\|…\|]` outside expressions | ~~T-202~~ done (`057c702`, pending DromEd) | — |
| `DTrigQVar` copies without `Name` | ~~T-204~~ done (option C: never fires, pending DromEd) | — |
| Release check | T-186: `SendMessage` must return null without a reply (CHANGES §12.8) | **DromEd**, release blocker |
| Older open core rows | T-149 (deferred) | — |

## Phase 2 — Core is efficient (P2)

Measure first; optimise only what the numbers name.

| # | Item |
|---|---|
| 2.1 | **Benchmark harness.** A dstest bench mode: N messages through `DBaseTrap` / `DRelayTrap` with typical Design Notes, reporting wall time under `sq` plus call counts of `userparams()`, `DGetParam`, `DCheckString` per message. Commit the baseline — **done**, see `tools/dstest/BENCH.md` (top finding: `DPrint` resolves its Debug flag via `userparams()` 4–5× per message even with debug off — fixed as T-142, `userparams`/msg 6→2) |
| 2.2 | **Hot-path candidates**, in expected order of payoff: re-parsing the same parameter strings in `DCheckString` on every message (cache the parsed form per Design Note string); repeated `userparams()` calls in one dispatch (pass `DN` down — `DBaseFunction` already receives it); `DGetParam` lookups for parameters a Design Note does not contain; per-frame handler overhead in `DScriptHandler`. **Progress 2026-12-24 (`lane/hot-path`, merged `0fbe1a5`, pending DromEd):** keyless Design Notes skip their default lookups (T-145, ~20–25 % on the no-DN rows), Count/Capacitor slots are a per-instance mask (T-146, no `IsDataSet` per message), per-frame repeats read their action once (T-147), plain values skip the operator switch (T-148). Left: the parse cache (T-149, deferred), per-key lookups of a Design Note that has *some* keys (the typical-DN rows are unchanged), `userparams()` 2–3 per message |
| 2.3 | **Confirm in-engine.** `sq` timing is a proxy; re-measure each accepted optimisation with `DPerformanceTest` in DromEd |

## Phase 3 — Scripts on top (P2/P3)

| # | Item | Tasks |
|---|---|---|
| 3.1 | `DHub`: rewritten (T-40); verify in DromEd (`CHANGES_AND_VERIFICATION.md` §15) before 1.0 | T-40 |
| 3.2 | File&Blob and persistence leftovers | T-76, T-77, T-103, T-118 |
| 3.3 | Decide implement-or-drop for documented-but-missing features | T-71, T-72, T-73, T-74, T-51 |
| 3.4 | Modding tools | T-79, T-119, T-100, T-289, T-290, T-291 |
| 3.5 | System Shock 2 gaps — needs an SS2 tester | T-78 |
| 3.6 | Hygiene | T-04, T-67, T-93 |

## Phase 4 — 1.0 release

- No open P0/P1; no open P2 in `area:core`.
- Core verified in DromEd on Thief 2, plus a smoke test on Thief 1/Gold and SS2.
- `KNOWN_ISSUES.md` lists no core class.
- Manual regenerated with `tools/odt_docgen.py`; `DScriptVersion` bumped.

## After 1.0 — NewDark API 12/13

DScript stays on API 11 (T2 v1.27 / SS2 v2.48) until the API-11 version is done (user, 2026-12-26).
NewDark 1.28/1.29 features and changes are Group R in `OPEN_TASKS.md` (T-218..T-238), all *to evaluate*:
each becomes a scheduled ticket or is parked. Impact review: `docs/review/NEWDARK-1.29.md`.
