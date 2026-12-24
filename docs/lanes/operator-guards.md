# Lane H — operator guards

Branch `lane/operator-guards` from integration `1deb189`. Source: `docs/review/wave3/core-2026-12-24.md`
(line numbers there are at `b00c449`) and `docs/OPEN_TASKS.md` Group Q. Every fix is test-first: the
new test failed on the code before the fix (counts below), then passed.

## Fixes

| Ticket | Commit | Change | Test (red before) |
|---|---|---|---|
| T-196 | `577dad4`, `c3cae00` | `DCheckCondition("")` no longer throws. After the author decision (review round) an empty value is an author error: the editor reports every empty key once (`ReportEmptyParams`, constructor), an empty condition fails closed, an empty `ExclusiveMessage=` is off | `test_operator_guards.nut` empty-Condition part, 5 of 5 |
| T-196 | `969c4cc` | `DCheckString`: a one-char non-digit string is returned as is. Per-operator guards for `&%x%` (empty set), `->` and `//` (as is), `#x` / `.x` (`try`, as is), `[copy]` with a missing key (null + warning), `>x` (null + error), `/x` outside a `//` chain (no `gSHARED_SET`). `DScript.IsNumber("")` is false | 21 of 21 (19 table rows, `/x` outside a chain, `IsNumber("")`); 4 control rows unchanged |
| T-186 | `cfc2469` | `OnDPingBack` `\` reply: `DCheckString(replywith.slice(1), kReturnArray)`, only inside a chain, no `""`. **Also:** the `/` operator's `reply != false` let `Reply(FALSE)` (= 0) through, because `0 != false` is true under Squirrel 3.2 (checked with `sq`). It now skips a 0/false reply | `test_pingback_reply.nut`, 5 of 7 (plain replier and script-less object are controls) |
| T-189 | `f5f3866` | Per-frame stop compares the message with the action stored in `InfRepeat` (`"0F…"` = Off; legacy `"F…"` = On). Only that condition changed | `test_perframe_stop.nut`, the 2 Off-started tests |
| T-193 | `ad6f95a` | `RandInt(1,100)` / `RandInt(-100,-1)`. Only the two ranges; the double parameter read stays for the hot-path lane | `test_failchance.nut`, 8 of 8 (stubbed `RandInt` walks every value once) |
| T-195 | `5fc01ce` | `CheckQuest` builds the names like `OnBeginScript` (`DGetParam … kReturnArray`) and compares exactly, case-insensitive. **Also:** a non-matching base returned before `RepeatForCopies`, so copies never ran — it now runs the copy pass. A script with no name of its own is not filtered (as before). `OnBeginScript` skips non-string / empty names; its ERROR print is reachable | `test_trigqvar_names.nut`, 4 of 6 on the base Core (the review's count; the reverse substring direction and case-insensitivity already passed) |
| T-197 | `774648f` | `DGetTimerData` KeyValue mode uses `DScript.SplitAny`; config constant unchanged | `test_timer_keyvalue.nut`, 1 of 1 |
| T-198 | `9175974` | `ReRegisterWithKey` deleted — no call site in any `.nut`. `ALPHA_CLEANUP_PLAN.md` updated | — |

Also on this branch: `b3a2499` records the author's decision (2026-12-24) that an exclusive copy keeps
stopping the later copies (T-122).

## Behaviour changes worth knowing

- **Bare operators that did not throw** now also return themselves: `+` and `]` gave `0` / `[]`, `?` and
  `{` gave `""`, `<` gave a zero vector. A bare `_` returned an error before (lane G's `case '_'`); the
  one-char guard runs before the switch and returns `"_"`. A grep found no one-char default or literal
  passed to `DGetParam` / `DCheckString`. In compiled expressions (`CheckAndCompileExpression` runs every
  `_`-separated token through `DCheckString`) one-char tokens like `<`, `+`, `-` now reach the compiler as
  themselves. After the merge with lane G (`ca5651e`, new scanner) this works for `+`:
  `_[me]_ _+_ 0` evaluates to the object's id and `_[me]_ _+_ 1` to id + 1 (probed). Still failing:
  `_[me]_ _-_ 1` throws `expected ')'`, and a lone `_+_` gives "expression expected" — lane G's area.
- `FailChance=N` is exactly N % now (was (N+1)/101).
- `DTrigQVar` names no longer match by substring.
- Empty values are author errors: reported once in DromEd; an empty condition blocks its direction, an
  empty `ExclusiveMessage=` blocks nothing (before: both threw on every message).

## Touched near other lanes

- `DCheckString`: one guard after the empty-string check, and local guards in `&`, `/`, `>`, `[copy]`,
  `#`, `.`, `-`. `case '_'` and `CheckAndCompileExpression` untouched (lane G).
- `DCheckParameters`: the two `RandInt` ranges (T-193) and the per-frame stop condition (T-189). Nothing
  else (lane B).
- `$` operator (T-187) untouched.

## Not done / follow-ups

- `}!` (bare negated render filter) returns an empty set rather than the string; not in the review
  table, left alone.
- `->` with an anchor but no property (`->%x%`) still indexes blindly; not in the table.
- `0 != false` may hide elsewhere: any `x != false` test against a `Reply` / `SendMessage` result is
  suspect. Only the `/` operator site was fixed.
- **Engine assumption (T-186):** the `/` operator now drops a reply of 0. That relies on `SendMessage`
  returning null — not 0 — when no script replies (the author's comment says so; the API docs do not).
  Pinned in the mock (`an object without scripts stays in the chain`); **needs DromEd**.
- The manual's changelog (`tools/odt_docgen.py`) is not touched: the `FailChance`, `DTrigQVar` name and
  `Reply(FALSE)` changes alter behaviour for existing missions and belong there once lanes G and B are in.

## Review round (verdict merge, `review-lane-h.md`)

- **Merge** of integration `e20d712` (lane G) in `ca5651e`. Core merged cleanly; docs resolved by hand
  (CHANGES: lane G keeps §12.7, this lane's recipes are now §12.8).
- **F-1** — the `/` operator's 0-reply skip assumes `SendMessage` returns null when no script replies.
  Two MCP-bridge evals added to CHANGES §12.8; the T-186 row marks it a **release blocker**.
- **F-2** `8481230` — `DTrigQVar.CheckQuest` with no Condition returned before the copy pass. Now it
  prints the error and runs `RepeatForCopies`. Test red before.
- **F-3** `8481230` — the lone-`\` test asserts an empty array; the `obj != ""` mutant now fails it.
- **F-4** — logged as **T-204** (author decision): a copy without its own Name reacts to every QVar
  its siblings subscribe. No code change.
- **Manual** — changelog entries for ping-back chains, `DTrigQVar` names, `FailChance` and empty
  values in `tools/odt_docgen.py`; `DScript0.81.odt` regenerated.
- **F-5** `c3cae00` — author decision 2026-12-24: an empty value is an author error. Editor-only report
  of every empty key at construction (`script_reload`), skipped in the shipped game; at run time an
  empty condition fails closed instead of passing (which let a blank `OnCondition=` override `Condition`).
- **F-6** `c3cae00` — a number-only `DTrigQVar` `Name` is converted back to its string (0 stays "unset").

## Verification

Review round, on the merged branch: dstest 27 files ok (run in two halves); sqtest `ALL TESTS
PASSED`; Python `OK`; `check_files.py --base e20d712` all ok. Before the review: dstest 26/26 at `ef3b41b`. Nothing has run in DromEd; the recipes are in
`CHANGES_AND_VERIFICATION.md` §12.8.
