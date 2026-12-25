# Lane G — expression path (`_` operator)

Branch `lane/expression-path`, based on `b00c449`. Source: the whole-file Core review of
2026-12-24, T-180, T-181, T-185, T-188 and harness gap H-1.

## Commits

| Commit | What |
|---|---|
| `2973513` | Core fix for all four rows + `tools/dstest/tests/test_dscript_expression.nut` |
| `6c0024d` | `KNOWN_ISSUES.md` row, DromEd recipe (now `CHANGES_AND_VERIFICATION.md` §12.7), manual paragraph via `tools/odt_docgen.py` + regenerated `DScript0.81.odt`, this file (also own Group Q rows, dropped again in `b6207ff`) |
| `4fab4f9` | `_call` no longer needs `self` (it broke `DScript.CompileExpressions` from `File&Blob.nut`, which runs with the DScript table as `this`, a regression of `2973513`); a `)_` wrapper never opens an operand (`_(_$q_)_+1`); a throwing operand frees its `_Ref` slots too; 2 more tests (12) |
| `b6207ff` | Lane's own Group Q rows removed: the coordinator added all Core-review rows on integration |
| `13ee6c0` | Merge of `kepler/explore-current-project-state` (`1deb189`, with lanes A and B). Core merged without conflicts; doc conflicts kept both sides; the recipe became §12.7; `DScript0.81.odt` regenerated from the merged generator |
| `28783ae` | Status cells of T-180/T-181/T-185/T-188 in the integration's Group Q |
| `cf5a8f7` | Merge of integration `71cd510` (docs only) |
| `3862cdc` | Review of `28783ae` (`review-lane-g-and-fixes.md`): T-201 / F-G1 nested evaluation, F-G2 `(_X_)` wrapper, F-G3 string literals skipped, F-G4 throw-cleanup test |
| `4e13c15` | T-203: `DTrapSetQVar` `Operation=0` was ignored (found while fixing the manual's `#0` example) |
| docs commit | Group Q: T-180 Fix cell, rows T-201..T-203, H-4 note; `#0` example and manual paragraph in `odt_docgen.py` + ODT; `KNOWN_ISSUES.md`; §12.7 recipes; this file |

Test-first: all 9 initial tests failed on `b00c449` (wrong arity, "expression expected",
"cannot convert the string", 4 of 12 variables left behind). After the fix the full suite passes.

## The token rule (T-181)

The Core review left the rule open ("`__` = literal, or leave `_` alone when the enclosed text does not
start with an operator"). Chosen: the second, because `__` would have broken every existing
expression and the documented forms. In order:

0. Text inside `"…"` string literals is skipped (escaped quotes handled) — review F-G3.
1. An `_` followed by a DScript operator character (`[ ] & * @ $ § / > ^ + ? { } < #`, or `->`)
   opens an operand. It ends at the next `_` not followed by a letter or digit, or at the end
   (with a warning). Only operands go through `DCheckString`. Digits, `.`, `_` and a bare `-` do
   not open: `_1 < 2` and `__…` stay as before.
2. An `_` that opens nothing is a wrapper mark and is dropped when it is the first or last
   character, or touches a parenthesis: `_(`, `)_`, `(_`, `_)`. An `_` right after `)` never opens,
   so `(_$q_)_*2` works; `(_5_)` and `_(_NEW_) > 3` evaluate as before the lane (review F-G2).
3. Every other `_` is kept.

Rule 2's paren case was not in the review. It is needed because existing docs use a wrapper in the
middle of an expression: `CHANGES_AND_VERIFICATION.md` §12.1 has `VAL + _(_[random]1,3_)_`.
Every form documented in the 0.71 manual, `odt_docgen.py` and `CHANGES_AND_VERIFICATION.md` is in
the test file and still evaluates.

Because the leading `_` is now handled by the tokenizer, `DCheckString` `case '_'` and
`DCheckCondition` pass the whole string instead of `slice(1)`. So `Condition=_$qa_ > 3` works: its
leading `_` opens the operand.

Known limit, documented in the test file, `KNOWN_ISSUES.md` and the manual: a name ending in `_`
directly before an operator character (`x_<3`, `{a=x_}`) opens an operand. Put a space after the `_`.

Behaviour changes against `b00c449`, untested in the field (none is used in any repo doc):

- An enclosed non-operator token **not** touching a parenthesis (`POS(x,_name_)`, `1+_NEW_`) is
  no longer unwrapped; the identifier becomes a string through `_get`'s fallback. Inside parentheses
  (`(_NEW_)`, `(_5_)`) it is unwrapped as before (`3862cdc`).
- A Squirrel literal right after the marker now opens an operand: `_[1,2].len()` warns and
  `_{a=1}.a` hits the `{` operator. Before, the marker was simply removed. Write `_ [1,2].len()`.

## Other decisions

- **T-188, `_Ref` slots:** freed by `CheckAndCompileExpression`, exactly the ones its own operands
  returned, after the run and on a throw. The review suggested dropping all of the caller's `_Ref`
  slots at the end of `CompileExpressions`; that would free an outer expression's slot during a
  nested evaluation on the same object (reachable now that T-180 works). `_call` still keeps the
  caller's `_Ref` slots, because they are stored before the clear.
- **Frames:** `CompileExpressions`, `CheckAndCompileExpression` and the `acall` hop are unchanged,
  so `_tempstore._get`'s stack walk still finds the caller. The scanner is inline (no helper frame).
  `try`/`catch` adds no frame.
- **T-201, nesting:** `DScript._exprDepth` counts running `CompileExpressions` calls. Only the
  outermost clears `_tempstore`; a nested one sets `THIS` and restores the outer `THIS` on exit and
  on a throw. Nested evaluations share the variable namespace, so an inner `a <- 1` is visible to the
  outer expression afterwards — accepted, the alternative (saving and restoring the whole store) costs
  a table copy per nested call.
- **Rethrow (review F-G6):** the `catch … throw err` in `CheckAndCompileExpression` and
  `CompileExpressions` makes the engine's stack dump start at the rethrow, not inside the compiled
  chunk. The message is kept. Same house pattern as lane A's T-91 rethrows.
- **`_get`'s `key.tostring()` fallback** (review note on T-185) left alone: unquoted string
  operands depend on it.

## Verification

| Layer | Result |
|---|---|
| dstest (WSL Ubuntu-24.04) | lane alone: 15 files, 203 tests. After the merge with `1deb189`: 21 files, 261 tests. After `4e13c15`: 21 files, all ok, `test_dscript_expression.nut` 17 tests (run in two halves for the 4-minute limit) |
| dstest mutation runs | each of `3862cdc`'s four changes reverted alone fails exactly its new test (depth, string skip, paren wrapper, throw cleanup) |
| dstest `bench.nut` | passes (lane alone); the bench does not exercise `_` expressions, no numbers to compare |
| sqtest | 0 failures, before and after the merge |
| Python `unittest` | OK, before and after the merge |
| `check_files.py` | clean against each commit's parent, and the merge against `1deb189` |
| DromEd | **not run** — recipe in `CHANGES_AND_VERIFICATION.md` §12.7 |

H-1 is gone with the explicit loop; dstest and the engine's older Squirrel now run the same code.

## For the coordinator

- Review of `28783ae` handled: F-G1 fixed as T-201, F-G2/F-G3/F-G4 fixed, F-G5 is row T-202 (fixed on `lane/dhub-rewrite`;
  §12.7 pass criterion softened, restored with the fix), F-G6 noted above, F-G7 done (T-180 Fix cell; `#0` example is
  T-203). H-4 (mock `vector._tostring` overflow) is in the Group Q note.
- T-203 grew a code fix: `{OffOperation}=0` was broken as well, because `Operation=0` arrives as
  integer 0 and `PrepareSetQVar`'s `!_Operation` guard dropped it. The guard now tests `null`/`""`.
  That is in `DTrapSetQVar`, outside the expression path, one line.
- The QVAR `.bindenv` is still unpinned by a test (review: harmless belt-and-braces).
- `DOC/squirrel_script/DScript0.81.odt` is a binary output, regenerated here on the merged
  generator; on a later conflict re-run `python tools/odt_docgen.py`.
- Core touched: `_tempstore._call`, `_exprDepth`, `CheckAndCompileExpression`, `CompileExpressions`,
  `GetQVar`'s first line, the `QVAR` binding, `DCheckString` `case '_'`, one line each of
  `DCheckCondition` and `DTrapSetQVar.PrepareSetQVar`. Nothing in `RepeatForCopies`, `DTrigger`,
  `DHub`, `OnTimer`, `DPrint`, `SetQVar`, `>` or `$`.
