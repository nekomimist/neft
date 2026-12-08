# Architecture

neft has two parts:

- `neft.el`: Emacs UI, process orchestration, result rendering, and navigation.
- `cmd/neft`: external search executable implemented in Go.

The Emacs package owns the interactive experience.  It opens a dedicated
`*neft*` buffer, keeps the query on the first line, debounces edits, starts the
external executable asynchronously with `make-process`, and ignores stale
process results using a generation counter.  The search buffer disables
completion-at-point and Emacs 30 completion previews because the query row is a
purpose-built input field sitting above an area that is redrawn as search
results arrive.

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

## Query Row Lifecycle

The buffer is two regions: the query row (line 1, up to `neft--query-end`) and
the results area (everything after it).  Only the results area is ever
redrawn.  `neft--render-empty` builds the query row exactly once per buffer --
`neft--query-start` at `point-min`, the query text, `neft--query-end` after it
-- and every later render takes the preserving path guarded by
`neft--query-row-live-p`: it deletes from `neft--query-end` to `point-max`,
reinserts the blank separator line, and leaves line 1 alone.

That distinction exists because line 1 is not only text.  An active input
method keeps un-committed state there -- SKK's henkan markers, Quail's
`quail-overlay`, mozc's preedit -- as overlays, markers, and text properties
attached to the very characters a render used to erase and reinsert every
`neft-debounce-seconds`.  Worse, the erase runs with `inhibit-modification-hooks`
bound, so the input method was never told its text had disappeared.  For the
same reason renders never move point: `neft--render-empty` clears inside
`save-excursion`, `neft--render-results` and `neft--render-message` insert
inside `save-excursion` at `point-max`, and point is repositioned afterwards
only when it was *not* in the query row (back onto the same result via
`neft--goto-result`, or to `neft--query-end`).

The second half of the same problem is timing.  `neft--schedule-search`
re-arms its debounce timer instead of searching whenever
`neft--input-method-composing-p` reports a composition in progress, so neither
a search nor the render that follows it lands while an input method owns part
of the row.  The search is deferred, not dropped; it runs on the first tick
after the composition is committed.  Detection is a list of variable names
(`neft-input-method-composition-variables`, read only when bound) plus a list
of predicates (`neft-input-method-composing-functions`), which keeps neft free
of any dependency on -- and any special case for -- a particular input method.

Keys follow the same rule.  Three of them are bound in `neft-mode-map` through
a `menu-item` `:filter` — a named function, so it byte-compiles — that returns
nil to leave the key genuinely unbound there and let lookup fall through to the
input method and then to the global map.

- `g` and `q` use `neft--yield-in-query`, which steps aside whenever point is
  in the query row, so the letters reach `self-insert-command`.  A command that
  inserted the character itself would bypass both the input method and
  `post-self-insert-hook`.
- `RET` uses `neft--yield-to-input-method`, which steps aside only while point
  is in the query row *and* `neft--input-method-composing-p` is true, so `RET`
  reaches the global `newline`.  A keymap-only view of input methods is not
  enough here: ddskk binds just ASCII 32–126 in `skk-j-mode-map` and implements
  確定, `skk-egg-like-newline` included, as advice on `newline`, so `RET` has to
  actually call `newline` for a henkan to be confirmed.  Outside a composition
  `RET` is `neft-return-dwim` as always.

`DEL`, `C-c C-k`, and `C-c C-s` need no such treatment, since an input method's
own minor-mode or translation keymap already outranks the major mode map.
`C-h` is deliberately left bound: falling through would reach `help-command`,
which is not what anything here wants.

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

## Version and Executable Contract

Three separate version-ish values exist, and each governs a different thing:

- `internal/version.Version`: the Go executable's build stamp, injected at
  link time via `-ldflags -X .../internal/version.Version=...` (`git describe`
  in `make build`, the pushed tag name in the release workflow).  It is purely
  informational, surfaced by `neft version`; nothing compares it to anything
  else.
- `search.ProtocolVersion`: the JSON wire contract between the executable and
  `neft.el`.  This is the value that actually gates compatibility.  See
  "Search Contract" above for the existing rule that `search.ProtocolVersion`
  and `neft--protocol-version` are bumped together whenever the schema or
  field semantics change; that rule is not repeated here.
- `neft.el`'s `;; Version:` header: the package version, read via `lm-header`
  in `neft--package-version`.  It drives which release asset
  `neft-install-binary` downloads (`neft-<tag>-<os>-<arch>.tar.gz`, where
  `<tag>` is `v` followed by this header), so it must be bumped, and a
  matching `vX.Y.Z` tag pushed, on every release — including releases that
  only touch Go code — or the download points at a release that was never
  published.

The runtime flow that ties the executable to a compatible build:

1. `neft--resolve-program` picks a candidate executable: an absolute and
   executable `neft-program`, otherwise `neft/bin/neft` under
   `neft-binary-directory`, otherwise `neft-program` resolved on `PATH`.
   The downloaded path is expanded before it is passed to external programs,
   so user settings such as `~/...` work reliably.  This makes a freshly
   downloaded compatible executable win over an older `neft` on `PATH` while
   preserving an explicit absolute `neft-program` override.
2. `neft--version-probe` runs `PROGRAM version --format=json` and parses the
   result, memoized per program path for the session
   (`neft--version-probe-cache`) so a missing or incompatible executable is
   not reprobed on every call.
3. `neft--probe-compatible-p` compares the probed `protocol` field against
   `neft--protocol-version`.
4. On a mismatch, `neft--ensure-binary` consults `neft-auto-download-binary`:
   `always` downloads without asking, `ask` (the default) prompts with
   `y-or-n-p`, and `never` only warns.  A download runs `neft-install-binary`,
   which fetches the tarball and its `.sha256` file, verifies the checksum,
   extracts the executable into `neft-binary-directory`, and re-probes to
   confirm compatibility.

This check is hooked into `neft-refresh` (called when the neft buffer opens
or the user explicitly refreshes), not into `neft--start-search`, which runs
debounced on every keystroke; probing and possibly prompting to download on
every keystroke would be both wasteful and disruptive.

The download itself (`neft--download-file`) uses `url-retrieve-synchronously`
with an explicit HTTP status-line check, rather than `url-copy-file`, because
`url-copy-file` would happily save a 404 error page as if it were the
tarball; checking the status line lets a bad URL or missing release asset
fail immediately instead of producing a checksum mismatch (or worse, a
corrupt "executable") several steps later.  Every failure in the download and
install path — unreachable URL, bad HTTP status, missing tar program,
checksum mismatch, extraction failure, unsupported platform — signals
`user-error`, so the user sees a plain echo-area message instead of a
backtrace.

## Windows search processes

Native Windows Emacs resolves and installs `neft.exe`. WSL Emacs asks
`wslpath -m` to translate the expanded roots and selects the Windows
backend when every translation is drive-qualified. A Linux or mixed root
set uses one Linux process so ordering, deduplication and truncation
continue to apply across the entire search. An absolute `neft-program`
pins the native backend. WSL Windows searches resolve
`neft-wsl-windows-program` and use a separate install directory on a
Windows drive to reduce executable startup time. In WSL, an interactive
`neft-install-binary` installs the selected backend first. When the Windows
backend is enabled, it offers to install the other build. Each installation
uses its target OS to select the release archive, member and destination.
Automatic installation during refresh requests only the selected backend.

Each interop search process carries its root mapping alongside its generation.
After protocol validation, the sentinel uses those roots to convert result
paths to their WSL spellings before rendering and navigation. This handles
directory roots and individual file roots without spawning a process per
result. Native Windows Emacs sends the search flags as a UTF-8 JSON string array
on stdin to `neft search --args-stdin`. This preserves Unicode paths and
queries across the Windows process boundary. The version probe checks the
additive `args_stdin` capability on native Windows. WSL and Linux continue
to use argv and can still use existing protocol-2 binaries.

## Result Density

Results are sorted by file modification time descending, with path order as the
tie-breaker.

When many files match, the CLI returns one snippet per file by default.  When
the number of matching files drops below `neft-many-results-threshold`, it
returns more snippets per file.  This keeps broad searches scan-friendly while
making narrow searches more informative.
