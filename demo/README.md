# demo/

Fictional Denote notes used only to record the README demo GIF for neft.
Nothing under `demo/` is real: no real people, companies, or private
information — just plausible Emacs/programming/hobby notes plus a fake
"Project Nimbus". The whole directory is git-ignored and never committed.

## Regenerating

```
demo/gen-demo-notes.sh
```

Idempotent: it wipes and rewrites `demo/notes/` from the heredocs in the
script, then stamps each file's mtime to match its Denote identifier.

## Layout

- `demo/notes/` — 39 notes (flat)
- `demo/notes/projects/` — 13 notes (Project Nimbus)
- `demo/notes/journal/` — 13 notes

65 notes total: 45 are English, 20 are Japanese (titles in Japanese,
filenames romanized per Denote convention) — about a third of the set, per
directory too. The Japanese notes lean on 検索 / 日本語 / 設定 / 開発 / 読書 so
migemo romaji input (`kensaku`, `nihongo`, `settei`, `kaihatsu`, `dokusho`)
has something to find. The total deliberately sits above
`neft-many-results-threshold` (default 50): typing `note` alone stays in
compact-snippet territory, and narrowing further drops below the
threshold into the richer per-line snippet view — the transition the demo
GIF exists to show.

## Suggested recording sequence

Typed against `--root demo/notes` (or `neft-directories` set to it), this
sequence shows the result list starting in compact mode (over the
50-file threshold), dropping into rich snippets as it narrows, then a tag
filter, a mixed text+tag query, and finally two migemo hits:

1. Type `note` — 65 → 59 files as the word forms (still over 50: compact
   one-line snippets).
2. Continue ` se` — 59 → 19 files; crosses below the 50-file threshold,
   switching to rich per-line snippets.
3. Continue `arch` (completing `search`) — 19 → 5 files; snippets get
   richer still as it narrows.
4. Continue ` index` — 5 → 2 files, full snippets.
5. Clear, then `:emacs:` — tag-only filter, 10 files.
6. Type `search :emacs:` — text + tag mixed, narrows to 3 files.
7. Clear, then `kensaku` — romaji migemo query, 8 Japanese notes on 検索.
8. Clear, then `nihongo` — romaji migemo query, 8 Japanese notes on 日本語.

Intermediate counts while typing steps 1–4 (useful for timing the GIF):
`no` 65, `note` 59, `note se` 19, `note search` 5, `note search index` 2.

## Verified hit counts

```
bin/neft search --query note --root demo/notes --format json             # 59 files
bin/neft search --query "note se" --root demo/notes --format json        # 19 files
bin/neft search --query "note search" --root demo/notes --format json    # 5 files
bin/neft search --query "note search index" --root demo/notes --format json # 2 files
bin/neft search --query ":emacs:" --root demo/notes --format json        # 10 files
bin/neft search --query "search :emacs:" --root demo/notes --format json # 3 files
bin/neft search --query kensaku --root demo/notes --format json          # 8 files
bin/neft search --query nihongo --root demo/notes --format json          # 8 files
```
