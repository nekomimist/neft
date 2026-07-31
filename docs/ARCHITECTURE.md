# Architecture

neft has two parts:

- `neft.el`: Emacs UI, process orchestration, result rendering, and navigation.
- `cmd/neft`: external search executable implemented in Go.

The Emacs package owns the interactive experience.  It opens a dedicated
`*neft*` buffer, keeps the query on the first line, debounces edits, starts the
external executable asynchronously with `make-process`, and ignores stale
process results using a generation counter.  The search buffer disables
completion-at-point and Emacs 30 completion previews because the query row is a
purpose-built input field that is redrawn as search results arrive.

The case-mode search label (`Search[i]: ` / `Search[S]: `) is never buffer
text.  It is drawn as the `before-string` of a zero-length, display-only
overlay pinned to `point-min`, so `point-min` always equals the start of the
editable query (`neft--query-start`).  Because the prompt occupies no buffer
positions, there is no "before the prompt" coordinate for point to land on:
no motion command, mouse click, or edit can put point in front of the query.
Rendered results use read-only text properties and sticky boundaries so
normal editing commands cannot insert text outside the query marker range.
Query-row commands that would otherwise cross the newline, such as `kill-line`,
are remapped to operate only within the query marker range.

Rendered file headings show the modified date, display title, and tags, and
carry dedicated text properties for navigation.  File paths stay out of the
visible result list and are exposed through `help-echo` for standard hover
help.  `neft-mode` also uses a buffer-local `post-command-hook` to show the
file path in the echo area when point moves over a result, so path visibility
does not depend on global idle help settings.  File-result spacing is
controlled by the Emacs UI; `neft-compact-result-spacing` omits the blank line
between file results without changing snippets within a file.
`forward-paragraph` and `backward-paragraph`, commonly bound to `C-<down>` and
`C-<up>`, are remapped to move by file result instead of by visual paragraph.

By default, `M-x neft` treats the search buffer as a temporary full-window
session.  It saves the current window configuration before displaying `*neft*`,
deletes other windows, and restores the saved configuration once when neft is
quit or when the neft buffer is killed.

The Go executable owns file discovery, migemo expansion, matching, snippet
selection, and JSON serialization.  It does not keep a daemon, index, cache, or
file watcher in the initial design.  Each search recursively scans configured
roots for files with configured extensions.

## Search Contract

Emacs calls:

```sh
neft search --query=QUERY --root=DIR --extension=EXT --case-sensitive=BOOL --use-org-title=BOOL --max-files=N --format=json
```

Multiple `--root` and `--extension` flags are accepted.  When no extension is
specified, the CLI searches `org` files.  JSON results include file path,
display title, tags, modified time, total matching line count, snippet lines,
line numbers, and character ranges for highlighting.  `tags` and `snippets`
are always JSON arrays (`[]` rather than `null` when empty), so the Emacs
side never has to distinguish "no tags" from "absent tags".

Roots that cannot be read are skipped rather than failing the search; each
skipped root is reported in a top-level `warnings` array that the Emacs UI
renders above the results.

`--max-files` caps how many files a single response carries; the cap is
applied after sorting, so the files kept are always the most relevant ones
(the same "sorted then capped" rule applies to both the empty-query listing
and query matches).  Responses also carry `total_files` (the pre-cap count)
and `truncated` (whether the cap actually dropped anything).  When
`truncated` is true, the Emacs UI shows "Showing N of M files. Narrow the
query or raise `neft-max-files'." above the results, right after any
warnings.  `--max-files=0` means unlimited — this is deliberately the
opposite convention from `--snippets-when-many`/`--snippets-when-few`, where
`0` means literally zero snippets.  The two knobs answer different
questions (how many snippets *inside* a file vs. how many files at all), so
sharing one sentinel semantics did not seem worth the confusion of forcing
"unlimited" and "zero" onto the same value in both places.  A negative value
for any of `--many-threshold`, `--snippets-when-many`, `--snippets-when-few`,
or `--max-files` is invalid input, not a creative way to request the
default; it is clamped to that flag's compiled-in default and reported as a
message in the `warnings` array.

There used to be a top-level `query` field echoing the request's query back
in the response.  It was dead weight: `neft.el` always renders from its own
buffer-local `neft--query`, and staleness is handled by a generation
counter, not by anything read from the JSON.  It has been removed from the
schema.

Every response carries a top-level `protocol` field so the two halves can
detect drift.  `neft.el` rejects responses whose `protocol` is missing or
differs from its own `neft--protocol-version` and asks the user to rebuild
the executable.  Bump `search.ProtocolVersion` and `neft--protocol-version`
together whenever the JSON schema or field semantics change.

Metadata keywords are recognized only within the first 64 lines of a file,
so listing recent notes does not read large notes in full.  This cap, and
the separate cap that skips lines longer than 1 MiB, both stay silent by
design: they are rare edge cases, and the free-form `warnings` array is
forward-compatible, so a warning for either can be added later without
another protocol bump.

Display titles prefer the first non-empty `#+title:` metadata line by default.
The metadata keyword is matched case-insensitively with leading whitespace
allowed, and the value preserves case and punctuation after trimming surrounding
whitespace.  When `--use-org-title=false` is specified, or no title metadata is
present, titles are derived from filenames using the Denote-style suffix after
`--` with hyphens rendered as spaces.  Tags prefer the first non-empty
`#+filetags:` metadata line in `:tag1:tag2:` form.  When no filetags metadata is
present, tags are derived from the Denote-style filename suffix after `__`.

Queries are split on whitespace.  Tag-looking tokens in `:tag1:tag2:` form are
parsed as file tag filters and match case-insensitively.  Remaining text terms
must match the same line for that line to become a snippet.  Text matching is
case-insensitive by default and can be made case-sensitive through
`--case-sensitive`; each text term is expanded through gomigemo before matching,
so romanized Japanese queries can match Japanese text.  Every occurrence of
every term on a matching line is reported as a highlight range.  Text and tag filters
are combined with AND.  A backslash escapes tag syntax for text searches, so
`\:tag:` searches for literal `:tag:` and `\\:tag:` searches for literal
`\:tag:`.

## Result Density

Results are sorted by file modification time descending, with path order as the
tie-breaker.

When many files match, the CLI returns one snippet per file by default.  When
the number of matching files drops below `neft-many-results-threshold`, it
returns more snippets per file.  This keeps broad searches scan-friendly while
making narrow searches more informative.
