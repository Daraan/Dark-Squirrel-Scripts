# HUD rotation: review, the two modes, and the DromEd A/B recipe

Scope: `DHudObject` and `DHudCompass` (`DScript SFX.nut`) attach a 3D object to the player's view.
The same Euler-sum pattern was reviewed in `DArmAttachment`, `DObjectFaceTarget`, `DObjectPanTo`
and the `DScript` helpers they call (`SetFacingForced`, `RelativeAngles`, `PolarCoordinates`).

Branch `lane/hud-math`. Commits:

- `481f897` restores the basic mode and adds the exact mode.
- `85c895c` adds the tests and the bench.
- `68ced66` fixes a number `Spin` in exact mode.
- `2d2d79b` adds this document; `7e80624` corrects the recipe and adds tests; `d6f017f` folds
  the result into the tracker docs and the manual.
- A review follow-up makes exact `DHudCompass` cancel the heading only (T-162), caches
  `R(Offset)` in `DObjectPanTo`, and tightens tests and recipe.

**Nothing here has run in DromEd.** The offline tests prove the algebra. Whether the engine
works the way the algebra assumes is what the [recipe](#dromed-ab-recipe) checks.

---

## Summary

- `37d551d` did not just fix the maths. It also changed what `DHudObject` composes:
  - The old code **adds** the camera's bank and pitch. The object stays fixed in your view.
  - `37d551d` **subtracts** the camera heading. Under the parent frame the old code assumes, the
    object then stays fixed in the *world*: it no longer follows the view at all.
  - `DHudCompass` kept its meaning (fixed world heading) but not its details: `37d551d` flipped
    its spin direction and moved the bank cancel into the matrix.
- The old Euler arithmetic is now back as the default **basic** mode.
- The correct composition is opt-in as the **exact** mode: `[Script]ExactRotation=1`. For each
  class it is the matrix version of that class's own old formula, so the two modes agree
  wherever the Euler sum was already exact. One deliberate exception: exact `DHudCompass` does not
  subtract the camera bank, so both exact modes assume the same heading-only parent (T-162).

---

## Convention and evidence

| Assumption | Evidence | Status |
|---|---|---|
| Angles are degrees, vector `x`=bank, `y`=pitch, `z`=heading | `DScript Core.nut` §Geometry comment: "H=Z, P=Y and B=X"; `SetFacingForced` writes `z`→Heading, `y`→Pitch, `x`→Bank | strong |
| `R = Rz(heading)·Ry(pitch)·Rx(bank)` on column vectors, with +x forward and positive pitch looking down | `RelativeAngles` builds `<0, θ−90, atan2(y,x)>`, i.e. "pitch 90 = below". The test *convention* shows that `AnglesToMatrix` of its result points +x exactly at the target for four directions. `Overlays.nut` uses `CameraToWorld(<0.6, i, 0>)`, so +x is in front of the camera. This is also the standard heading-pitch-bank order. | strong for pitch and heading; **order versus bank unproven** |
| `rel rot` of a `DetailAttachement` composes `child = parent · R(rel)` | Standard attachment semantics. `rel pos` is in the parent's frame (`WorldToObject`). | assumed |
| The parent frame (physics submodel 0 = head of the player) has the **player object's** rotation, which is heading only | (1) `rel pos = WorldToObject(PlayerID, …) + pos_vector` is only right if the head and the player object share a rotation. (2) The old `DHudObject` `v.z = 0` is then *exactly* `P^T·C = Ry(p)·Rx(b)`. (3) The old `DHudCompass` `rot_offset − <b,0,h>` then holds a fixed world heading. Author-tested code is consistent with this. | plausible, **unproven** (T-164) |
| The camera banks only while leaning | — | unknown (T-162) |

## Review findings

1. **The `37d551d` semantics regression in `DHudObject`** (T-160, fixed by `481f897`).
   - The old code returns `<b, p, 0> + Rotation`. `37d551d` returns
     `Rz(h)^T · R(Rotation)`, "cancel heading".
   - Example: level camera, heading 90, no offset. The old code gives `<0,0,0>`, `37d551d` gives
     `<0,0,−90>`. The commit's "single-axis byte-identical" claim holds only for `DHudCompass`.
   - With the parent being the player object (heading only), `37d551d`'s object has world
     orientation `R(Rotation)`, fixed in the world.
   - With the parent being the full camera, it is `C·Rz(−h)·R(Rotation)`, a tilt whose axis
     turns with the heading.
   - Neither is "fixed in view", which is what the old code did. The root cause: the class doc
     comments were swapped. `DHudObject`'s said "its right will always point north", which is
     the compass behaviour, and `37d551d` implemented that doc.
2. **The Euler sum is inexact for multi-axis offsets** (T-161, mitigated by the opt-in mode).
   With the parent assumed heading-only, basic mode is exact in these cases:

   | Class | Basic = exact when | Wrong when |
   |---|---|---|
   | `DHudObject` | `Rotation`/`Spin` only bank; only pitch while the camera does not bank; only heading while the camera is level | a heading offset or spin with the camera pitched. The offset turns around the player's vertical, not the object's own axis. |
   | `DHudCompass` | any `Rotation` without `Spin` and without camera bank. The heading is the outermost Euler rotation, so subtracting it is exact. Also a `Spin` on the same single axis as a single-axis `Rotation`. | `Spin` combined with a multi-axis `Rotation`; leaning |
   | `DObjectFaceTarget`/`PanTo` `{Offset}` | a bank-only or pitch-only offset; a heading offset with the target level | a heading offset with the target above or below. The model's +y front stays level and the model rolls instead. |

3. **`MatrixToAngles` is correct**, including gimbal lock.
   - Away from the poles: bank `atan2(m21, m22)`, pitch `asin(−m20)`, heading
     `atan2(m10, m00)`. This picks the branch with pitch in [−90, 90].
   - At pitch +90: `Ry(90)·Rx(b) = Rz(−b)·Ry(90)`, so it returns `<0, 90, h−b>`. At −90 it
     returns `<0, −90, h+b>`. Both are verified by derivation and by test.
   - The threshold `|m20| ≥ 0.999999` fires within about 0.08° of the pole. The snap to exactly
     ±90 costs at most about 0.08°, which is invisible.
4. **Angle wrapping is fine.**
   - Outputs are in about [−180.03, 180.03].
   - Negative values were already fed to `rel rot` by the old `DHudCompass` code (`rot_offset − v`),
     so the engine accepts them.
   - The spin counter wraps at 360 frames. That is only seamless when `SpinBase` divides 360,
     and the same holds in both modes.
5. **Spin composition order.**
   - Exact `DHudObject` spins in the object's own frame: `C'·R(Rotation)·R(Spin)`.
   - Exact `DHudCompass` uses `R(−Spin)`, keeping the old "minus spin" direction. On a single
     axis that matches basic, so `37d551d`'s spin-direction flip is gone.
6. **`rel pos` is consistent with the rotation.**
   - `WorldToObject(PlayerID, CameraToWorld(loc)) + pos_vector` is exactly the target position
     in the head frame **if** the head has the player object's rotation.
   - That is the same assumption both rotation modes make, so position and rotation agree.
   - If T-164 turns out false, both are off together.
   - The mock does not rotate in `CameraToWorld`/`WorldToObject`, so this cannot be checked
     offline.
7. **`kDegToRad = 0.01745` is truncated** (`DScript Core.nut:71`, T-163).
   - The true value is 0.0174533, so "90" becomes 89.983° inside the matrix maths and
     `cos(90)` = 3e-4.
   - Round trips are self-consistent because the same constant is used both ways. But an angle
     that wraps comes back 0.068° off per 360°, and the engine converts degrees exactly.
   - The effect is invisible, but the wrap checks needed a 0.2° tolerance. Fixed in Core
     (`e9ae424`, `lane/core-followups`): `const kDegToRad = 0.0174532925`. The wrap tolerance in
     `test_hud_rotation.nut` is now 0.01°; `TOL = 2e-3` stays for the gimbal snap.
8. **`DArmAttachment`** writes a static `rel rot` from the Design Note. No script-side
   composition, so it needs no mode.
   - Doc defect: its comment says the three numbers are "HPB", but they go into
     `vector(x, y, z)` = **B, P, H**.
   - Not changed here; listed for the docs pass.
9. **`DInventoryMaster`** (`SFX :874`): `rel rot = rot + rot_offset`.
   - `rot` is `<0, 0|90, 90 + k·36>` per item; `rot_offset` is `{ItemRotation}`, default
     `<0,0,0>`.
   - The sum is exact for every unpitched item, because the heading is outermost. It is also
     exact for pitched items (`rot.y = 90`, `:836`) unless `ItemRotation` has a heading part.
   - It is static and correct by default, so no mode was added.
10. **The `DObjectPanTo` wrap fix is one-sided** (T-165).
    - `if (abs(full.z − facing.z) > 180) full.z += 360` only ever adds.
    - That is correct for the ranges `RelativeAngles` (−180, 180] and `Object.Facing` [0, 360)
      produce.
    - A basic-mode `{Offset}` that pushes `full_change` out of range, for example a heading
      correction of 270, makes the difference grow to about 700°: the object pans the long way
      round.
    - Exact mode normalises through `MatrixToAngles`, so it is not affected.
    - Fix: normalise each difference to (−180, 180].
11. **`DObjectPanTo` interpolates Euler angles linearly.**
    - That is not a great-circle path, but the end point is snapped exactly.
    - For heading plus pitch with no bank, it is the natural turret motion. Left as is.
12. **`SetFacingForced` / `RelativeAngles` / `PolarCoordinates` (Core)** need no change for this
    work.
    - `RelativeAngles` matches the matrix convention, as the convention test shows.
    - `SetFacingForced` writes HPB = `z, y, x` × 182, consistent with it.
13. **Bank handling is inconsistent between the two HUD classes** (T-162).
    - Basic `DHudObject` *adds* the camera bank; basic `DHudCompass` *subtracts* it. Both are the
      original code.
    - If the parent has no bank, the compass counter-rolls while leaning. If it has, `DHudObject`
      doubles the roll.
    - Exact mode now picks one side consistently: both classes assume the heading-only parent the
      `rel pos` maths uses, so exact `DHudCompass` cancels the heading only
      (`Rz(h)^T·R(Rotation)·R(−Spin)`). Both class comments say the bank term is unverified.
    - Basic keeps the original `−bank`. `tools/dstest/known_bugs/test_hud_compass_lean.nut` pins
      it as a failing world-fixed assertion until recipe step D decides; delete that test if D
      shows the parent does bank.
14. **A number `Spin` crashed exact mode** (fixed `68ced66`).
    - `SpinBase * spin` was then a float, and `AnglesToMatrix` needs `.x`.
    - `DoOn` now turns a number into `vector(n)`. That is the same "all three axes" meaning that
      basic mode already gets from the engine's `vector + float`.
15. **Doc comments.**
    - The `DHudObject` and `DHudCompass` descriptions were swapped.
    - The compass doc named a non-existent `{Offset}` with a wrong default; the parameter is
      `{Position}`, default `<0.6,0,-70`.
    - Fixed in `481f897`.

### `OPEN_TASKS.md` rows (Group M)

| ID | Priority | Location | Problem | Fix | Status |
|---|---|---|---|---|---|
| T-160 | P1 | `DScript SFX.nut` `DHudObject.GetRotation` | `37d551d` turned "camera bank+pitch added" into "camera heading subtracted". The HUD object stopped following the view (fixed in world instead). Its commit claimed single-axis-identical. | Restore the old arithmetic as basic mode; exact mode = matrix analogue `R(b,p,0)·R(Rotation)·R(Spin)` | ☑ fixed `481f897` — pending DromEd (recipe A) |
| T-161 | P2 | `DHudObject`/`DHudCompass` `BasicRotation`, `DObjectFaceTarget.FacingTo`, `DObjectPanTo` | Euler triples added component-wise are only exact for single-axis offsets. A heading offset or spin breaks when the camera or target is pitched. | Opt-in `ExactRotation=1` composes matrices; basic stays the default (cheaper, old behaviour) | ☑ mitigated `481f897` — pending DromEd (recipes B, C, E, F) |
| T-162 | P3 | `DHudObject.BasicRotation` (+bank) vs `DHudCompass.BasicRotation` (−bank) | The two classes treat the camera bank oppositely; one is wrong while leaning, depending on whether the head submodel banks | Exact mode now cancels the heading only (consistent with `DHudObject`); run recipe D: if basic counter-rolls, drop `v.x` from the basic compass cancel too, if exact rolls along with the lean, the parent banks and exact needs the bank back | open — needs DromEd; `known_bugs/test_hud_compass_lean.nut` |
| T-163 | P3 | `DScript Core.nut:71` | `kDegToRad = 0.01745` is truncated (−0.019%): "90" = 89.983° in matrix maths, 0.068° drift per 360° wrap through `MatrixToAngles` | `const kDegToRad = 0.0174532925` (Core lane) | fixed `e9ae424` (`lane/core-followups`) — pending DromEd |
| T-164 | P2 | `DScript Core.nut:2542` `PerMidFrame_DoUpdates`, `DHudObject` | The rotation and `rel pos` assume the head submodel has the player object's rotation. `CalcRelTransform(…, vector(), 4, 0)` discards its `rel_facing` output, which is the actual head-versus-object rotation. | Probe P1 of the recipe. If it fails, keep `rel_facing` in a `DHudObject.pos_facing` and have exact mode use `R(parent)^T·W` | open — needs DromEd |
| T-165 | P3 | `DScript SFX.nut` `DObjectPanTo.PanToTarget` wrap fix | The one-sided `±360` fix only works for in-range angles; a basic-mode `{Offset}` beyond ±180 pans the long way (≈700°) | Normalise each component of `difference` to (−180, 180] | open |
| T-166 | P3 | `DScript SFX.nut` `DHudObject.DoOn` | A number `Spin` crashed exact mode: `SpinBase * spin` was a float and `AnglesToMatrix` needs `.x` | `DoOn` turns a number into `vector(n)`, the "all three axes" meaning basic mode already has | ☑ fixed `68ced66` — pending DromEd |

---

## The modes

| Design Note | Default | Meaning |
|---|---|---|
| `[DHudObject]ExactRotation` | `0` | `0` = basic: the original Euler sums. `1` = exact: matrix composition. Read once in `DoOn` (also on reload), never per frame. |
| `[DHudCompass]ExactRotation` | `0` | same |
| `[DObjectFaceTarget]ExactRotation` | `0` | `1`: `{Offset}` is composed in the object's own frame, `R(face)·R(Offset)` |
| `[DObjectPanTo]ExactRotation` | `0` | same for the pan end point; the per-frame interpolation stays Euler |

The parameter takes the script name as its prefix (`_script`), so `Copies` and `DTrigger` names
work as for every other parameter.

What each mode computes:

| | Basic (default) | Exact |
|---|---|---|
| `DHudObject` | `<b,p,0> + Rotation + Spin·n` | `R(b,p,0) · R(Rotation) · R(Spin·n)` |
| `DHudCompass` | `Rotation − <b,0,h> − Spin·n` | `Rz(h)^T · R(Rotation) · R(−Spin·n)` |
| `DObjectFaceTarget` | `RelativeAngles + Offset` | `R(RelativeAngles) · R(Offset)` |

A plain-number `Offset` is added to all three axes in both modes; exact needs a vector.

Here `<b,p,h>` = `Camera.GetFacing()`, `n` = the frame counter (0..359), and `R()` =
`AnglesToMatrix`.

Implementation notes:

- Matrices are flat row-major `array(9)`.
- `R(Rotation)` is built once in `DoOn`. Two scratch matrices per instance are reused every
  frame, so the only per-frame allocations are the vectors that `Camera.GetFacing` and
  `MatrixToAngles` return, plus `SpinBase * n` when `Spin` is set.
- `DObjectPanTo` likewise turns each vector `Offset` into `R(Offset)` once in `DoOn` and reuses
  two scratch matrices per update. `DObjectFaceTarget` fires once per `TurnOn` and allocates.
- `MatMul(a, b, m)` may write into `a`, never into `b`. `MatMulT(a, b, m)` may write into
  neither.
- The helpers live on `DHudObject` and are called as `::DHudObject.AnglesToMatrix(…)` by
  `DObjectFaceTarget`. If they are wanted more widely, the natural home is the `DScript`
  library table in Core.

## Bench

`bash tools/dstest/run_tests.sh bench_hud.nut`

- Setup: N = 20 000 `GetRotation()` calls per row. Camera `<5,30,120>`, `Rotation <20,35,90>`,
  `Spin <0,0,1>`.
- The "`37d551d` nested" row re-creates the previous matrix code: nested arrays, with the offset
  matrix rebuilt every frame.
- Platform: WSL2 Ubuntu 24.04, stock `sq` 3.2, mock engine (`Camera.GetFacing` = a table lookup).
  Compare ratios only.

µs per frame, runs 1 / 2 / 3:

| Scenario | basic | exact | `37d551d` nested |
|---|---|---|---|
| `DHudObject` | 1.11 / 0.93 / 1.11 | 3.20 / 2.48 / 3.07 | 5.10 / 6.11 / 5.11 |
| `DHudCompass` | 1.05 / 1.42 / 1.73 | 3.97 / 3.54 / 2.11 | 6.19 / 6.09 / 5.08 |
| `DHudObject` + Spin | 2.88 / 2.80 / 2.13 | 5.81 / 6.87 / 4.47 | 9.44 / 9.64 / 8.97 |
| `DHudCompass` + Spin | 3.06 / 2.54 / 2.09 | 5.57 / 5.13 / 5.56 | 9.88 / 10.14 / 8.93 |

- Exact costs about 2–3× basic and about half of `37d551d`.
- Either is a few µs per HUD object per frame, which is negligible next to the engine call that
  writes the link.
- The compass's exact heading cancel is now a pure Rz, but it still goes through
  `AnglesToMatrix` with zero bank and pitch. A dedicated Rz path would save about 1 µs; not worth
  the extra code. The table above predates that change; the cost is the same.

## Offline proof

`tools/dstest/tests/test_hud_rotation.nut`, 17 tests. Suite: **172 passed, 0 failed** (baseline
155). Python `unittest`: 47 OK. `known_bugs/test_hud_compass_lean.nut` fails on purpose (T-162).

- `AnglesToMatrix` against hand-built `Rz·Ry·Rx` (each single axis and three axes).
- Convention cross-check with `DScript.RelativeAngles` (+x points at the target).
- `MatrixToAngles` round trip over 11×11×10 angles, including pitch ±90, ±89.95, 120, 270 and
  angles up to 720. Matrices are compared, not triples; triples are compared only away from the
  pole.
- Gimbal folding at ±90.
- Hand-computed two-axis products: `Rz90·Rx90`, `Rx90·Rz90`, `Rz90·Ry90`. Their Euler sums are
  identical, their rotations are not.
- `MatMulT` as the inverse, and `MatMul` aliasing.
- Basic = exact on every single-axis case listed in finding 2, for both classes, including spin
  over several frames.
- The multi-axis cases where they differ, checked against the reference product.
- `DoOn` reads the mode, caches the matrix, writes the exact `rel rot` in `FrameUpdate`, and
  survives `World.Reload()`. A number `Spin` works in exact mode.
- Formula-independent checks under the heading-only parent: exact `DHudCompass` keeps the world
  orientation fixed (also with bank ≠ 0), exact `DHudObject` stays fixed in the camera frame.
- `DoOn`: number `Spin` in basic mode, explicit `ExactRotation=0`.
- `DHudCompass.DoOn` in exact mode: the default `Rotation` is cached.
- `DObjectFaceTarget` exact `Offset <0,0,-90>`: the model's +y points at a target 45° above.
- `DObjectPanTo` exact: reaches the same composed end facing, in one update and over a multi-step
  pan (the mock's `Object.Facing` now follows the `PhysState` `Facing` that `SetFacingForced`
  writes), with `R(Offset)` cached.

Not provable offline: the engine's angle convention, the `rel rot` semantics, the parent frame,
and `CameraToWorld`/`WorldToObject` (the mock does not rotate).

---

## DromEd A/B recipe

### Setup

- Load the branch's `.nut` files and run `script_reload`.
- Use an inventory item with an **asymmetric, easy-to-read model** (clear front, top and side —
  for example a key or a scroll). Give it:

```
Scripts: DHudObject
Design Note: DHudObjectOn=FrobInvEnd;DHudObjectMaxSize=0.25;DHudObjectRotation=<0,0,0
```

- Toggle the HUD object by using the item from the inventory.
- For each A/B pair, run once with the Design Note as given (basic) and once with
  `;DHudObjectExactRotation=1` appended (exact). `script_reload` (or re-select the item) between
  runs.
- To read engine values, use the MCP bridge (`tools/dromed.py`, `d.call("eval", …)`) or the
  in-game log.

### P — convention probes (mode independent, do these first)

| Step | Do | Expect | If not |
|---|---|---|---|
| P1 parent frame | Look ~60° down. Eval `(function(){ local p = vector(), f = vector(); local ok = Object.CalcRelTransform(::PlayerID, ::PlayerID, p, f, 4, 0); return [ok, p, f] })()`. `f` is the player object's facing relative to physics submodel 0, the actual link parent. | `ok` true **and** `p` non-zero (otherwise the call did nothing and `f` is just its initial zero), then `f` ≈ `<0,0,0>`. Also `Object.Facing(::PlayerID).y` ≈ 0 while `Camera.GetFacing().y` ≈ 60. Supporting evidence only: step A row 2 is the decisive test of the parent frame. | T-164: the parent frame carries pitch or bank. Both modes then tilt the object twice as far as the camera, and `rel pos` drifts with pitch. The fix: compose with `R(f)` (see T-164). |
| P2 pitch sign | Look down 30°, then up 30° | `Camera.GetFacing().y` ≈ 30, then ≈ 330 | the pitch sign is reversed against `AnglesToMatrix`; report it |
| P3 lean bank | Lean left/right; eval `Camera.GetFacing().x` | Note the value. If it stays 0, step D is moot and T-162 can be closed. | — |

Do every "look up/down" step below at **two headings 90° apart** (e.g. facing north, then east).
At heading 0, `parent·R(rel)` and `R(rel)·parent` look the same, so one heading cannot catch a
wrong composition order.

### A — `DHudObject`, `Rotation=<0,0,0>` (regression guard for T-160; both modes identical)

| Do | Expect (both modes) | `37d551d` would have shown |
|---|---|---|
| Turn 360° with a level view | the object stays fixed on screen, always the same side towards you | the object turning on screen, showing all its sides |
| Look up 60°, then down 60° (at both headings) | still fixed on screen. **This is the key test of the parent frame (T-164).** | the object tilting on screen opposite to the view |

### B — `DHudObject`, `Rotation=<0,0,90>` (heading offset; the main A/B)

| Do | Basic | Exact |
|---|---|---|
| Level view | turned 90° about the screen's vertical axis | the same |
| Look down 60° | it seems to tip over: the 90° turn is now about an axis tilted 60° towards you. Looking straight down, the object looks rolled 90° in the screen plane. | identical to the level view: nothing changes on screen |
| Look up 60° | tips the other way | unchanged on screen |

Second exact check, `Rotation=<0,0,45>`, look down 60°: the object must not move on screen
compared with the level view, and the exact `rel rot` (read the `DetailAttachement` link data) is
about `<50.8, 37.8, 63.4>` (basic writes `<0, 60, 45>`).

Controls, where both modes must look the same at any pitch:

- `Rotation=<0,50,0>` (pitch only, no leaning).
- `Rotation=<35,0,0>` (bank only).

If **exact** changes on screen while you look down in B, the order or the parent assumption is
wrong. Record what you see.

### C — `DHudObject`, `Spin=<0,0,3>`, `Rotation=<0,0,0>`

| Do | Basic | Exact |
|---|---|---|
| Level view | a steady turntable about the screen's vertical axis | the same |
| Look down 60° | a steady spin about the player's (world) vertical axis, which on screen is tilted 60° towards you. The object's own up axis sweeps a cone, so it tumbles rather than turning on a turntable. | still a steady turntable about the screen's vertical axis |

### D — `DHudCompass`, defaults (`Rotation <0,0,90>`), lean test (T-162)

Defaults (no Design Note entry needed): `DHudCompassOn=FrobInvEnd` toggles (there is no Off message),
`DHudCompassMaxSize=0.2`, `DHudCompassPosition=<0.6,0,-70>`.

| Do | Basic | Exact |
|---|---|---|
| Turn 360° | the compass keeps a fixed world heading: its right points north whichever way you face | the same |
| Look down / up | it stays level in the world: you see its top when looking down | the same |
| Lean left/right (only if P3 showed a bank) | heading-only parent: counter-rolls (tilts opposite to your lean, about twice the lean on screen) | heading-only parent: stays level in the world |

**This decides T-162.** If exact stays level and basic counter-rolls, the parent is heading-only:
drop the bank from the basic compass cancel too. If exact rolls along with your lean and basic
stays level, the parent banks: put the bank back into exact (`R(b,0,h)^T`) and `DHudObject`
should stop adding it.

### E — `DHudCompass`, `Rotation=<20,0,90>`, `Spin=<0,0,3>` (tilted, spinning compass)

| Do | Basic | Exact |
|---|---|---|
| Any view | the tilted compass precesses: the tilt direction itself goes round | spins in its own tilted plane, and the tilt direction stays put |
| `Rotation=<0,0,90>` with the same spin | the same in both modes (same-axis spin): a control |

### F — `DObjectFaceTarget`, `{Offset}` with a target above

Set up two objects: a viewer with any physical or OBB model, and a target 4 units in front of it
(+x) and 4 units up. Viewer Design Note:

```
DObjectFaceTargetTarget=<target name>;DObjectFaceTargetOffset=<0,0,-90
```

Send `TurnOn` (for example with `script_test`, or a button and a `ControlDevice` link). Then read
the viewer's facing (`Object.Facing`).

| | Basic | Exact (`;DObjectFaceTargetExactRotation=1`) |
|---|---|---|
| Facing `<x,y,z>` | `<0, 315, 270>`: pitched **up** 45° (pitch −45) | `<45, 0, 270>`: banked 45° |
| Visual | the model's +y side faces the target's heading but stays level | the model's +y side points straight at the target |

Only the **Visual** row discriminates: the facing numbers are computed with the same convention
this recipe is trying to confirm, so matching them proves nothing on their own.

The same applies to `DObjectPanTo` (end facing).

### G — save/load with exact mode active

`DHudObject` with `Rotation=<0,0,45>;DHudObjectExactRotation=1`, displayed. Save, reload the save,
then look down 60°: the object must still not move on screen (the mode and the cached matrix are
rebuilt on `BeginScript`). Repeat with a `DObjectPanTo` mid-pan (`Interval` float): after loading
it must finish at the same end facing.

### H — number `Spin`

`DHudObjectSpin=2` (a plain number), once basic, once with `ExactRotation=1`: both must spin about
all three axes at once, look the same at a level view, and log no script error.

## Unverified

- Everything in DromEd. The engine angle convention, the bank sign, the `rel rot` composition
  order and the parent frame are assumptions until recipes P, A, B and D pass.
- `rel pos` consistency (finding 6) can only be seen in-engine.
- The bench is stock `sq` against a mock. `squirrel.osm` timings will differ in absolute terms.
