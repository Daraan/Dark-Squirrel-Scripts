# NewDark 1.29 `squirrel.osm` reference

Engine API reference for NewDark 1.29, kept next to the API-11 one. **DScript targets API 11**; the references
one level up (`../`) remain authoritative for the code.

Source: the RoguePatcher redistribution, codeberg.org/keepers-compound/kc-roguepatcher, commit `0e355105dd`.

| Files | Kind |
|---|---|
| `API-reference*.txt`, `ReadMe.txt`, `squirrel-copyright.txt`, `SquirrelOSM.xml` | originals, unchanged apart from line endings (LF in the source, CRLF here like `../`) |
| `Custom-API-reference*.nut` | hand-improved: our API-11 versions plus the 1.29 additions, marked `[new in API 12/13]` |
| `script-changes-1.28-1.29.txt` | verbatim scripting excerpts of the release and modders notes |

The samples are not copied: they match `../samples/` apart from line endings.

API numbers are **inferred** from the "Available only in API version N+" markers; the original's
`GetAPIVersion` list still stops at 11 (the `[API 12+]`/`[API 13+]` tags in `SquirrelOSM.xml` agree):

- 12 = NewDark T2 v1.28 / SS2 v2.49
- 13 = NewDark T2 v1.29 (SS2 number unknown)

Impact review: [`docs/review/NEWDARK-1.29.md`](../../../docs/review/NEWDARK-1.29.md).
