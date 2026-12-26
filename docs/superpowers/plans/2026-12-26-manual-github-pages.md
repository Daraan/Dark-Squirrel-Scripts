# Manual on GitHub Pages

## Goal

Host `DOC/squirrel_script/DScript0.81.odt` as HTML on GitHub Pages without losing its styles.

## Approach

The ODT stays the source (still produced by `tools/odt_docgen.py`). HTML is a second, never
committed output of the same file.

```
DScript0.81.odt --tools/odt_to_html.py--> _site/ --.github/workflows/pages.yml--> Pages
```

Own converter, Python stdlib only: pandoc drops the custom character styles (`Parameter`,
`Message`, `Example`, `Coded_20_Hard`, …) that carry the manual's meaning, and an office suite
export produces unreadable markup.

| ODT | HTML |
|---|---|
| Named and automatic styles | CSS classes, parent chain kept |
| Headings (`outline-level`) | `h1`–`h6` with ids, sidebar contents regenerated from them |
| Tracked deletions | dropped |
| Code text boxes, the read-only text field | scrollable block, `pre` |
| Tables, lists, links, bookmarks | the same in HTML |
| Embedded PNG | copied into the site |
| Three Dropbox images (17 MB) | stay hotlinked |

## Needed

- Python 3 (CI has it). No new dependency.
- Pages enabled with "GitHub Actions" as source (repo admin).
- The `github-pages` environment must allow the publishing branch.

## Which branch publishes

`kepler/explore-current-project-state` for now: it has the 0.81 manual, `master` does not.
When this work reaches `master`, change `branches:` in `pages.yml` and drop the extra
environment policy. `newdark/v1.29` has a few extra manual lines that are not published.

## Steps

1. `tools/odt_to_html.py`.
2. `tests/test_odt_to_html.py`: no text lost or added, every `#` link resolves, every class has a
   rule, deleted text absent.
3. `.github/workflows/pages.yml`.
4. README and CLAUDE.md pointers.
5. Enable Pages, allow the branch, push, check the live site.
