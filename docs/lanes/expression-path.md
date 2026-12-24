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
| this commit | Status cells of T-180/T-181/T-185/T-188 in the integration's Group Q |

Test-first: all 9 initial tests failed on `b00c449` (wrong arity, "expression expected",
"cannot convert the string", 4 of 12 variables left behind). After the fix the full suite passes.

## The token rule (T-181)

The review left the rule open ("`__` = literal, or leave `_` alone when the enclosed text does not
start with an operator"). Chosen: the second, because `__` would have broken every existing
expression and the documented forms. In order:

1. An `_` followed by a DScript operator character (`[ ] & * @ $ § / > ^ + ? { } < #`, or `->`)
   opens an operand. It ends at the next `_` not followed by a letter or digit, or at the end
   (with a warning). Only operands go through `DCheckString`. Digits, `.`, `_` and a bare `-` do
   not open: `_1 < 2` and `__…` stay as before.
2. An `_` that opens nothing is a wrapper mark and is dropped when it is the first or last
   character, or written `_(` / `)_`. An `_` right after `)` never opens, so `(_$q_)_*2` works.
3. Every other `_` is kept.

Rule 2's paren case was not in the review. It is needed because existing docs use a wrapper in the
middle of an expression: `CHANGES_AND_VERIFICATION.md` §12.1 has `VAL + _(_[random]1,3_)_`.
Every form documented in the 0.71 manual, `odt_docgen.py` and `CHANGES_AND_VERIFICATION.md` is in
the test file and still evaluates.

Because the leading `_` is now handled by the tokenizer, `DCheckString` `case '_'` and
`DCheckCondition` pass the whole string instead of `slice(1)`. So `Condition=_$qa_ > 3` works: its
leading `_` opens the operand.

Known limit, documented in the test file: an `_` directly before an operator character inside a
string literal (`"a_<b"`) still opens an operand. Write a space or `\x5F` there.

Behaviour changes against `b00c449`, untested in the field (none is used in any repo doc):

- An enclosed token that does not start with an operator character, in the middle of an
  expression (`(_NEW_)`, `POS(_name_)`, `(_5_)`), is no longer unwrapped. Its underscores stay,
  and the identifier becomes a string through `_get`'s fallback. Write `NEW`, `5` instead.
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
- **`_get`'s `key.tostring()` fallback** (review note on T-185) left alone: unquoted string
  operands depend on it.

## Verification

| Layer | Result |
|---|---|
| dstest (WSL Ubuntu-24.04) | lane alone: 15 files, 203 tests. After the merge with `1deb189`: 21 files, 261 tests, all ok |
| dstest `bench.nut` | passes (lane alone); the bench does not exercise `_` expressions, no numbers to compare |
| sqtest | 0 failures, before and after the merge |
| Python `unittest` | OK, before and after the merge |
| `check_files.py` | clean against each commit's parent, and the merge against `1deb189` |
| DromEd | **not run** — recipe in `CHANGES_AND_VERIFICATION.md` §12.7 |

H-1 is gone with the explicit loop; dstest and the engine's older Squirrel now run the same code.

## For the coordinator

- **New finding, not fixed, no ID taken:** the manual's `DTrapSetQVar` text (`odt_docgen.py`,
  `{OffOperation}=#0`) cannot work: `#` starts a Squirrel line comment, so the compiled chunk is
  `return (` and throws "expression expected". Confirmed by a scratch dstest probe on this branch
  (no `_` involved, so the same on `b00c449`). Fix the doc example to `0`, or have the QVar traps
  run a leading-operator Operation through `DCheckString` first. Needs a row.
- `DOC/squirrel_script/DScript0.81.odt` is a binary output. It is already regenerated on the
  merged generator here; on a later conflict, re-run `python tools/odt_docgen.py`.
- Touched only the expression path in Core: `_tempstore._call`, `CheckAndCompileExpression`,
  `GetQVar`'s first line, the `QVAR` binding, `DCheckString` `case '_'`, and one line of
  `DCheckCondition`. Nothing in `RepeatForCopies`, `DTrigger`, `DHub`, `OnTimer`, `DPrint`,
  `SetQVar`, `>` or `$`.
