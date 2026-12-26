# NewDark 1.28 / 1.29 — impact on DScript (2026-12-26)

DScript 0.81 targets `GetAPIVersion() >= 11` = T2 v1.27 / SS2 v2.48 (`DScript Core.nut:132`). The
README/CLAUDE.md wording "NewDark ≥ 1.25" is wrong: 1.27 is the real minimum (README and manual fixed in e30169b).

Sources: NewDark 1.29 `doc\` tree as redistributed in the RoguePatcher repo
(codeberg.org/keepers-compound/kc-roguepatcher, commit `0e355105dd`, 1.28 docs in its parent
`11cb7e244b`), diffed against our `DOC/squirrel_script/` copies. TTLG was not readable (403).
"New in 1.28/1.29" below comes from `release_notes.txt` and the API diff only — `modders_notes.txt`
is cumulative. **Nothing here has run in an engine.**

## Versions

| Release | Date | `GetAPIVersion()` |
|---|---|---|
| T2 1.27 / SS2 2.48 | — | 11 (our target) |
| T2 1.28 / SS2 2.49 | ≤ 2025-05 ("maintenance patch") | 12 — inferred from the `12+` markers |
| T2 1.29 (SS2 number unknown) | 2026-09-14 (hotfix for 1.28 + features, HWTL variant) | 13 — inferred, only `AnimTexture.ChangeAll/SingleTexture` carry `13+` |

The 1.29 `API-reference.txt` version list still ends at 11. Use feature detection
(`"Listener" in getroottable()`, `"SetPeriodicTimer" in this`) rather than `GetAPIVersion() >= 12`.

Squirrel runtime: most likely **3.1**, not upgraded (1.29 ships the 2003-2016 copyright = upstream 3.1;
DScript already calls 3.1's `::startswith`). Upstream has released nothing after 3.2 (2022).

## Necessary changes

None forced. Checked:

- **Name collisions** with the new `SqRootScript` members (`GetProperty`, `SetProperty`, `LinkSource`,
  `SetPeriodicTimer`), the new `Listener` service, `objset` class and the new enums/consts: the only
  hit is `objset` as a local/parameter name in `DScript Core.nut` (238, 438-489, 1285-1328) — locals
  shadow the root class, no conflict.
- **3.2-only syntax in shipped code**: none (`.filter` calls are array filters, present in 3.1).
- ReadMe (load order, `script_reload`) is byte-identical; overlay API unchanged.

Watch items:

| Item | Effect on DScript |
|---|---|
| New RNG (1.28) | `Data.RandInt` sequences differ; inclusive bounds not documented as changed |
| UTF-8 text when an FM uses TTF/OTF fonts (1.29) | `DPrint`/`TextMessage`/overlay strings holding CP1252 bytes (`\xA7`, umlauts in `.str`) may render wrong under such fonts. Design Note encoding: unknown |
| `LinkNotify` binding fixed in 1.29 | Listener link subscriptions only trustworthy from API 13 |
| T1 parity (1.28): "all previously unavailable script service routines" now work in T1 | `^name` (`Object.FindClosestObjectNamed`, `Core:1564`) was T1-unavailable before 1.28. `Core:2466` drops the `source` argument of `ActReact.Stimulate` on T1 — 1.28 adds the 4-arg T1 form, so the branch can go once 1.28 is the minimum |
| Doc typos in new names | `GetPlayerMode)()`, `Save` vs release-note "SaveGame", `FindDescendentsSpatial` vs "Descendants", `objset` comment says `os.Link()` for `Obj()` — check names in DromEd before use |

## What 1.28/1.29 unlock (mapped to current workarounds)

Ranked by payoff. File:line from the 0.81 inventory.

1. **`Engine.SetTagBlock/GetTagBlock(name, field, value, eWhichVarFile.kCampaignVar)`** (12+) —
   could replace `cDSaveHandler` (`DScript File&Blob.nut:1089-1178`): EnvMapZone slots 56-63 +
   `Debug.Command("dump_tagblocks_vals")` + re-parsing `taglist_vals.txt`. Real cross-mission
   persistence; retires T-78/T-154 fragility. Also `Quest.GetFirst/GetNext` (12+) for QVar enumeration.
2. **`Listener` service + `PropNotify`/`ObjNotify`/`LinkNotify`/`TraitNotify` messages** (12+,
   LinkNotify 13+) — event-driven property/link/object watching. Candidate for new trigger scripts
   (`DTrigProp`, `DTrigLink`) and for replacing polling (`DWatchMe`-style checks, `SFX:1065`
   one-frame `CheckStatus` re-post).
3. **`SetPeriodicTimer(name, period, data)`** (12+, signature only in the Notepad++ XML) — native
   repeat timer. Fits `Repeat`/`InfRepeat` with time delays (today: re-armed `SetOneShotTimer` chains).
   Time-based, so it does **not** replace the per-frame `PostMessage("DoUpdates")` chain
   (`Core:2896-2912`). Cancel semantics (`KillTimer`?) undocumented.
4. **`Object.GetAll/AnyExist/GetOne(obj, eTraitQueryType)`** (12+) — native descendant walk; replaces
   recursive `GetAllDescendants` (`Core:238-252`, `@`/`*` operators). `Object.FindDescendentsSpatial(obj,
   arch, radius, n, closest, inside, cylindrical)` replaces `FindClosestObjectInSet` + distance
   filters for the `{` operator and `^`.
5. **"Script" link flavor** (1.28) — unlimited extra scripts per object; replaces `DAddScript`'s
   "Script 3" slot write (`General:356-367, 655-667`) that collides with other mods. Only processed on
   objects that already have a `Scripts` property; whether a link added at runtime starts the script
   is unknown.
6. **`Property.GetIndexed/SetIndexed/SetLocalIndexed`, `SqRootScript.GetProperty/SetProperty`** —
   indexed property fields (arrays in properties) without the string hacks.
7. **`Version.GetModPath(result, which)`** — FM/mod-relative paths for the `>` operator (T-72, the
   `// TODO check FM` at `Core:1500`).
8. **`DarkUI.TextMessageFormatted(msg, color, timeout, font, xmargin, ymargin, align)`** — positioned,
   font-selectable on-screen text for `DPrint`/`kUI` output and HUD text.
9. **`Camera.LockMovement`, `DarkGame.NoMove/PlayerMode/GetPlayerMode/Frob/Save`** — cutscene and
   control locking for `DDirector`/camera scripts; replaces `Quest HIDE_UI_ELEMENTS` + invalid
   `Contains` link trick (`SFX:1941-1990`) at least partly. `Object.SetArchetype`.
10. **`LinkSource(id)`** — cheap source lookup (today `sLink(id).source`).
11. **`AnimTexture.ChangeAllTextures/ChangeSingleTexture/ChangeTextureLoc`** — runtime retexturing;
    relevant to `DAutoTxtRepl` (editor-only today).
12. **`Link.BroadcastOnAllLinksMany`, `AI.SetFaceVisage`, `Sound.SongChange/SongSetTheme`** — new
    trap material.
13. **Tooling:** `script_ping` (works in game *and* DromEd, with 3 data params) eases MCP-bridge edit-mode
    driving, which today needs `script_test`; `script_test` no longer crashes the game exe;
    `check_scripts`, `script_spy_obj`; `sq_include`/`sq_exclude` config vars (syntax undocumented) to
    ship optional DScript files; DML `[!]SCR` fingerprint.
14. **"FromSelf" trap flag** — a DScript `DBaseTrap` could honour it for self-triggers.

Not unlocked: no change to `split`, `string.find`, `SendMessage`'s no-reply return value (T-186), file
writing, overlay API, or a per-frame script callback.

## Decisions for the maintainer

- Keep API 11 as the minimum and feature-detect 12/13 features, or raise the gate to 12 (1.28)?
- Update `DOC/squirrel_script/API-reference*.txt` to the 1.29 copies (the hand-improved
  `Custom-API-reference*.nut` need a manual merge, not a replace)?
- Which unlocks to ticket first (suggest 1, 4, 3).

## DromEd evals to run (MCP bridge, one batch)

```
_version_ ; _versionnumber_ ; GetAPIVersion()
split("a<b,c","<,").len()                // 3 = char-set split, 2 = literal-substring (CLAUDE.md claim)
(function(){ local s=[]; [7].apply(function(v,i="none"){ s.append(i); return v }); return s[0] })()  // "none" = <3.2
"Listener" in getroottable() ; "SetPeriodicTimer" in ::DHandler ; "GetPlayerMode" in ::DarkGame
typeof SendMessage(<scriptless marker>, "DPingBack")   // T-186
```
